#!/usr/bin/env bash
#
# apply_host_defaults.sh — Cache-Zustand eines Ziels herstellen und belegen.
#
#   ./apply_host_defaults.sh --phase=blog|woo --target=<env-key> \
#                            --scenario=default|optimized [--dry-run]
#
# Laeuft NACH provision.sh. Die Trennung ist Absicht:
#
#   provision.sh  stellt den *Inhalt* her — bei allen vier Zielen denselben.
#                 Die db_sha256 belegt genau das und nichts anderes.
#   dieses Skript stellt die *Konfiguration* her — bei den vier Zielen
#                 absichtlich verschieden, denn der Cache-Layer ist Teil des
#                 Messgegenstands, kein Defekt.
#
# Deshalb fasst dieses Skript keine Inhalte an.
#
# Die db_sha256 aus provision.sh aendert sich durch einen Lauf hier trotzdem —
# frueher stand an dieser Stelle die Zusage, sie duerfe es nicht, und die war
# falsch. Auf h4 ergab der Vergleich am 28.09.2026 237 zusaetzliche Zeilen:
# 197 litespeed.*-Optionen, die Imunify-Optionen, active_plugins,
# uninstall_plugins, woocommerce_gateway_order sowie die drei Tabellen, die
# LiteSpeed und Imunify mitbringen. Das ist genau die Konfigurationsschicht,
# die dieses Skript herstellen SOLL, und sie steht nun einmal mit in der
# Datenbank.
#
# Pruefbar ist die Zusage ueber die INHALTS-Checksumme:
#
#   ./provision.sh --phase=X --target=Y --content-checksum
#
# Sie normalisiert wie gewohnt und laesst danach die Konfigurationsschicht weg.
# Dieser Wert muss vor und nach einem Lauf dieses Skripts gleich sein — das ist
# die Aussage, die hier wirklich gilt.
#
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT

# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
wpb_install_err_trap

# --- Gepinnte Versionen -----------------------------------------------------
# Wie in provision.sh: nie "latest". Eine Aenderung hier veraendert den
# Messgegenstand und gehoert in einen eigenen Commit mit Begruendung.
readonly LSCACHE_VERSION="7.9"

usage() {
  cat <<'USAGE'
apply_host_defaults.sh — Cache-Zustand herstellen und belegen

  ./apply_host_defaults.sh --phase=blog|woo --target=<env-key> \
                           --scenario=default|optimized [--dry-run]

Pflicht:
  --phase=blog|woo        muss zur vorher provisionierten Phase passen
  --target=<env-key>      Schluessel aus .env, z.B. local, h1..h4
  --scenario=default      Auslieferungszustand: was der Kunde nach dem
                          Bestellen vorfindet. Plugins und Einstellungen aus
                          config/host-defaults/<host_key>/, sofern das Ziel
                          welche mitbringt; sonst wird nur erfasst.
  --scenario=optimized    Bestmoegliches Caching, das der Anbieter zulaesst.
                          Plugins und Einstellungen aus
                          config/optimized/<host_key>/.

Optionen:
  --dry-run               Kommandos nur ausgeben, nichts ausfuehren
  -h, --help              diese Hilfe

Das Ergebnis landet in
  data/derived/host-state/<host_key>-<phase>-<scenario>.json
und ist der Beleg dafuer, was beim Messen tatsaechlich aktiv war.
USAGE
}

# --- Argumente --------------------------------------------------------------
PHASE=""; TARGET=""; SCENARIO=""; DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase=*)    PHASE="${1#*=}" ;;
    --target=*)   TARGET="${1#*=}" ;;
    --scenario=*) SCENARIO="${1#*=}" ;;
    --phase|--target|--scenario) die "Bitte --${1#--}=WERT schreiben (mit Gleichheitszeichen)" ;;
    --dry-run)    DRY_RUN=1 ;;
    -h|--help)    usage; exit 0 ;;
    *)            usage >&2; die "unbekanntes Argument: $1" ;;
  esac
  shift
done

[[ -n "$PHASE"    ]] || { usage >&2; die "--phase fehlt"; }
[[ -n "$TARGET"   ]] || { usage >&2; die "--target fehlt"; }
[[ -n "$SCENARIO" ]] || { usage >&2; die "--scenario fehlt"; }

case "$PHASE"    in blog|woo) ;; *) die "--phase muss blog oder woo sein, war: '$PHASE'" ;; esac
case "$SCENARIO" in default|optimized) ;; *) die "--scenario muss default oder optimized sein, war: '$SCENARIO'" ;; esac
[[ "$TARGET" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]] \
  || die "--target darf nur Buchstaben, Ziffern und _ enthalten, war: '$TARGET'"

TARGET_KEY="$(printf '%s' "$TARGET" | tr '[:lower:]' '[:upper:]')"
HOST_KEY="$(printf '%s' "$TARGET" | tr '[:upper:]' '[:lower:]')"

wpb_load_env
wpb_resolve_target_vars

env_default "TARGET_${TARGET_KEY}_OBJECT_CACHE_SOCKET" ''; OC_SOCKET="$ENV_VAL"
env_default "TARGET_${TARGET_KEY}_OBJECT_CACHE_DB"     '0'; OC_DB="$ENV_VAL"
env_default "TARGET_${TARGET_KEY}_HOST_DEFAULT_PLUGINS" ''; HOST_DEFAULT_PLUGINS="$ENV_VAL"

COMMIT="$(script_commit)"
TS_ISO="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

wpb_define_wp
trap 'wpb_session_cleanup; cleanup' EXIT

# Die Fixture laeuft unter Apache, nicht unter LiteSpeed. Header-Pruefungen
# koennen dort nicht bestehen; sie werden trotzdem ausgefuehrt und erfasst,
# fuehren aber nicht zum Abbruch. Auf ssh-Zielen gilt keine Ausnahme.
IS_FIXTURE=0
[[ "$TARGET_KIND" == "docker" ]] && IS_FIXTURE=1

# --- Konfigurationsquelle ---------------------------------------------------
case "$SCENARIO" in
  default)   CONF_DIR="$REPO_ROOT/config/host-defaults/$HOST_KEY" ;;
  optimized) CONF_DIR="$REPO_ROOT/config/optimized/$HOST_KEY" ;;
esac

# --- Plugin-Liste bestimmen -------------------------------------------------
# Rueckgabe ueber die globale PLUGIN_LIST (Leerzeichenliste <slug>:<version>).
PLUGIN_LIST=""
resolve_plugin_list() {
  PLUGIN_LIST=""
  if [[ "$SCENARIO" == "default" ]]; then
    # Auslieferungszustand: nur Ziele, die laut .env etwas mitbringen.
    PLUGIN_LIST="$HOST_DEFAULT_PLUGINS"
    [[ -n "$PLUGIN_LIST" ]] \
      || log "Ziel '$HOST_KEY' bringt laut .env keine Plugins mit — es wird nur erfasst"
    return 0
  fi
  # optimized: Liste kommt aus der Datei, nichts hartkodiert.
  local f="$CONF_DIR/plugins"
  [[ -f "$f" ]] || die \
    "Fuer Szenario 'optimized' fehlt config/optimized/$HOST_KEY/plugins.
     Ohne Liste waere nicht nachvollziehbar, was gemessen wurde."
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"; line="${line//[[:space:]]/}"
    [[ -z "$line" ]] && continue
    PLUGIN_LIST="$PLUGIN_LIST $line"
  done < "$f"
}

# --- Plugins installieren ---------------------------------------------------
# provision.sh raeumt mit `wp plugin deactivate --all --uninstall` restlos auf.
# Der Auslieferungszustand ist danach weg und wird hier vollstaendig neu
# hergestellt — Aktivieren allein genuegt nicht, die Dateien fehlen.
# Eintragsform: <slug>:<version> oder <slug>:<version>:<quelle>
#
# Die dritte, optionale Spalte ist ein Pfad oder eine URL zum Plugin-Archiv.
# Sie wird gebraucht fuer Plugins, die es nicht auf wordpress.org gibt — bei h4
# ist das `imunify-security`, das Imunify360 aus einem lokalen Zip in jede
# WordPress-Installation einspielt (siehe config/host-defaults/h4/README.md).
#
# Nach jeder Installation wird die TATSAECHLICH installierte Version gegen die
# erwartete geprueft. Das ist bei der Zip-Quelle kein Luxus: das Archiv gehoert
# dem Hoster, sein Inhalt kann sich mit einem Paket-Update aendern, und
# `wp plugin install <zip>` kennt kein --version. Ohne diese Pruefung wuerde
# eine neue Plugin-Version stillschweigend mitgemessen.
install_plugins() {
  local entry slug version source rest have
  for entry in $PLUGIN_LIST; do
    slug="${entry%%:*}"; rest="${entry#*:}"
    version="${rest%%:*}"
    source=""
    [[ "$rest" == *:* ]] && source="${rest#*:}"
    [[ -n "$slug" && -n "$version" && "$slug" != "$version" ]] \
      || die "Plugin-Eintrag '$entry' muss die Form <slug>:<version>[:<quelle>] haben"
    [[ "$version" != "latest" ]] \
      || die "Plugin '$slug' ist auf 'latest' gesetzt — das veraendert den Messgegenstand unbemerkt"

    if [[ -n "$source" ]]; then
      log "Plugin $slug $version aus '$source' installieren und aktivieren"
      wp plugin install "$source" --activate --force
    else
      log "Plugin $slug $version installieren und aktivieren"
      wp plugin install "$slug" --version="$version" --activate --force
    fi

    have="$(wp plugin get "$slug" --field=version 2>/dev/null | tr -d '[:space:]' || true)"
    [[ "$have" == "$version" ]] || die \
      "Plugin '$slug' ist in Version '${have:-<nicht installiert>}' installiert, erwartet war '$version'.
     Der Messgegenstand waere ein anderer als der dokumentierte Auslieferungszustand.
     Quelle: ${source:-wordpress.org}"
  done
}

# --- LiteSpeed-Einstellungen ------------------------------------------------
import_lscwp_options() {
  local f="$CONF_DIR/litespeed-options.txt"

  if [[ ! -f "$f" ]]; then
    # Fehlt die Datei fuer ein Ziel, das laut .env LSCWP mitbringt, ist das
    # ein Abbruchgrund und kein Ueberspringen. LSCWP liefe dann mit seinen
    # eigenen Defaults, und alle Verifikationen koennten trotzdem bestehen:
    # drop-in da, Verbindung steht, Header liefert hit. Erfasst waere ein
    # "Auslieferungszustand", den kein Kunde je bekommt.
    # optimized: die Datei ist fuer jedes Ziel Pflicht, unabhaengig von
    # HOST_DEFAULT_PLUGINS. Der Unterschied zu default ist beabsichtigt: hier
    # wird aktiv konfiguriert, waehrend default bei Zielen ohne
    # HOST_DEFAULT_PLUGINS nur erfasst. Ein uebersprungener Import hiesse, dass
    # ein Ziel mit den Plugin-Defaults statt mit der vorgesehenen Optimierung
    # antritt — genau das soll dieser Lauf ausschliessen.
    if [[ "$SCENARIO" == "optimized" ]]; then
      die "Fuer Ziel '$HOST_KEY' fehlt ${CONF_DIR#$REPO_ROOT/}/litespeed-options.txt.
     Im Szenario 'optimized' ist der Export fuer jedes Ziel Pflicht: ohne ihn
     traete das Ziel mit den Plugin-Defaults an statt mit der vorgesehenen
     Optimierung, und der Vergleich waere keiner."
    fi
    if [[ "$SCENARIO" == "default" && -n "$HOST_DEFAULT_PLUGINS" ]]; then
      die "Fuer Ziel '$HOST_KEY' fehlt ${CONF_DIR#$REPO_ROOT/}/litespeed-options.txt.
     Das Ziel bringt laut TARGET_${TARGET_KEY}_HOST_DEFAULT_PLUGINS Plugins mit,
     also muss der Einstellungs-Export dazu vorliegen. Ohne ihn liefe LSCWP mit
     eigenen Defaults, und der erfasste Zustand waere keiner, den ein Kunde
     erhaelt."
    fi
    # Ohne HOST_DEFAULT_PLUGINS ist die Abwesenheit der Normalfall: das Ziel
    # bringt nichts mit, was einzuspielen waere.
    log "Kein Einstellungs-Export unter ${CONF_DIR#$REPO_ROOT/} — nur die Pflichtwerte werden gesetzt"
    return 0
  fi

  # Platzhalter auf die Zielwerte zuruecksetzen. OC_SOCKET darf hier leer sein;
  # dann bleibt __OBJECT_CACHE_SOCKET__ stehen und wpb_fill_placeholders
  # bricht mit der Angabe ab, welcher Wert fehlt.
  local tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/wpb-lscwp.XXXXXX")"
  wpb_fill_placeholders "$f" "$tmp" \
    "__SITE_URL__=$TARGET_URL" \
    "__OBJECT_CACHE_SOCKET__=$OC_SOCKET"

  log "LiteSpeed-Einstellungen aus ${f#$REPO_ROOT/} einspielen"
  push_conf "$tmp" "litespeed-options.txt"
  wp litespeed-option import "$(remote_conf_path "litespeed-options.txt")"
  drop_conf "litespeed-options.txt"
  rm -f "$tmp"
  LSCWP_IMPORTED=1
}

# Objektcache und Page-Cache. Die Schluessel sind am Plugin-Quelltext
# verifiziert (src/object-cache.cls.php, src/base.cls.php), nicht geraten:
#   object       1 = Objektcache an
#   object-kind  1 = Redis (falsy waere Memcached, siehe _oc_driver)
#   object-host  bei Unix-Socket steht hier der Socket-Pfad
#   object-port  0 — nur dann ruft LSCWP pconnect($host) ohne Port auf,
#                also den Socket-Zweig
#   object-db_id Redis-Datenbank
#   cache        1 = Page-Cache an
configure_object_cache() {
  [[ -n "$OC_SOCKET" ]] || die \
    "TARGET_${TARGET_KEY}_OBJECT_CACHE_SOCKET ist nicht gesetzt.
     Ohne Socket-Pfad laesst sich der Objektcache nicht konfigurieren, und ein
     stiller Betrieb ohne Objektcache waere genau der Fehler, den dieses
     Skript verhindern soll."
  log "Objektcache konfigurieren (Redis ueber $OC_SOCKET, DB $OC_DB)"
  wp litespeed-option set object 1
  wp litespeed-option set object-kind 1
  wp litespeed-option set object-host "$OC_SOCKET"
  wp litespeed-option set object-port 0
  wp litespeed-option set object-db_id "$OC_DB"
  wp litespeed-option set object-persistent 1
  log "Page-Cache einschalten"
  wp litespeed-option set cache 1

  # Zwingend: der Objektcache wird hier eingeschaltet, das Backend kann aber
  # noch Eintraege eines frueheren Zustands enthalten. Beim Testen stand im
  # Redis ein altes `active_plugins` aus einem Lauf ohne WooCommerce — die
  # Datenbank sagte "beide Plugins aktiv", WordPress las den alten Wert, das
  # Shop-Plugin wurde nie geladen und die Store-API antwortete mit 404.
  # Gemessen worden waere ein Shop ohne Shop.
  log "Objektcache leeren (Backend kann Reste eines frueheren Zustands halten)"
  wp cache flush
}

# --- Erfassung --------------------------------------------------------------
# Werte werden ueber Globale zurueckgegeben; `die` in einer Subshell wuerde
# der ERR-Trap doppelt melden (siehe lib/common.sh).
CAPTURED=""
capture() {
  CAPTURED="$(eval "$1" 2>/dev/null | tr -d '\r' || true)"
}

# GET, Body verworfen — nicht HEAD. Am Referenzkonto belegt: LiteSpeed cacht
# HEAD-Antworten nicht und setzt dort nie den x-litespeed-cache-Header. Eine
# HEAD-Anfrage liefert nur x-litespeed-cache-control, also die Angabe, ob die
# Seite cachebar WAERE — nie hit oder miss. Mit -I war der Cache-Zustand
# prinzipiell nicht feststellbar.
http_headers() {
  # Auch ein GET kann auf einer WordPress-Seite schreiben — genau deswegen gibt
  # es das Aufwaermen in provision.sh. Im Trockenlauf wird deshalb nur
  # aufgelistet. Bei den Fremdhostern ist der Trockenlauf das Werkzeug, mit dem
  # geprueft wird, bevor ein fremder Account ueberhaupt angefasst wird; er darf
  # dort unter keinen Umstaenden Zustand hinterlassen.
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '    [dry-run] GET %s/ (Header, nicht gesendet)\n' "$TARGET_URL" >&2
    CAPTURED=""
    return 0
  fi
  CAPTURED="$(curl -sSD - -o /dev/null -m 20 "$TARGET_URL/" 2>/dev/null | tr -d '\r' || true)"
}

# Statuszeile der letzten Antwort. Cache-Header duerfen nur an einer 200er
# Antwort gewertet werden: ein 301/302 traegt regelmaessig
# `x-litespeed-cache-control: no-cache` und nie `x-litespeed-cache`, weil ein
# Redirect nicht gecacht wird. Wer nur die Cache-Header greppt und die
# Statuszeile weglaesst, liest daraus "cacht nicht", obwohl er bloss die
# Startseite verfehlt hat. Genau so ist mir das beim Pruefen von Hand
# passiert — in Code gegossen faellt derselbe Fehler nicht mehr auf.
http_status_of() {
  printf '%s' "${1-}" | grep -iE '^HTTP/' | tail -1 | awk '{print $2}' || true
}

# Der Doppelpunkt ist bedeutungstragend: `x-litespeed-cache:` traegt hit/miss,
# `x-litespeed-cache-control:` nur die Cachebarkeit. Ohne ihn matcht das
# Praefix beide, und die Pruefung bestuende an der Cachebarkeits-Angabe.
ls_cache_state() {
  printf '%s' "${1-}" | grep -i '^x-litespeed-cache:' | head -1 \
    | sed 's/^[^:]*: *//' | tr -d '\r' || true
}

json_escape() { python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))' ; }
json_str() { printf '%s' "${1-}" | json_escape; }

# Stellt sicher, dass der erfasste Zustand wirklich der Auslieferungszustand
# ist und nicht der Rest eines vorangegangenen optimized-Laufs.
assert_clean_baseline() {
  local dropin cacheplugins
  capture 'wp eval "echo file_exists(WP_CONTENT_DIR . \"/object-cache.php\") ? \"yes\" : \"no\";"'
  dropin="$CAPTURED"
  capture 'wp plugin list --status=active --field=name'
  cacheplugins="$(printf '%s' "$CAPTURED" | grep -iE 'cache|redis|memcach' | tr '\n' ' ' || true)"

  if [[ "$dropin" == "yes" || -n "$cacheplugins" ]]; then
    die "Ziel '$HOST_KEY' bringt laut .env keine Plugins mit, hat aber einen
     Cache-Zustand: drop-in=${dropin:-?} aktive Cache-Plugins=${cacheplugins:-keine}.
     Das ist der Rest eines frueheren Laufs und waere als
     'Auslieferungszustand' eine Falschaussage.
     Erst provision.sh ausfuehren, dann dieses Skript. Entfernt wird hier
     bewusst nichts — auf einem fremden Ziel koennte das etwas loeschen, das
     der Anbieter absichtlich mitliefert."
  fi
  ok "Ausgangszustand ist sauber: kein Cache-drop-in, keine Cache-Plugins"
}

# --- Harte Verifikation -----------------------------------------------------
# Das groesste Risiko ist ein stiller Fallback: laeuft der Socket nicht,
# arbeitet WordPress ohne Objektcache einfach weiter. Die Messreihe erfasste
# dann wochenlang das falsche Produkt, ohne dass irgendetwas auffiele.
# Deshalb wird jede Bedingung einzeln geprueft, einzeln in die JSON
# geschrieben und auf ssh-Zielen mit `die` quittiert.
CHK_DROPIN="null"; CHK_CACHE_TYPE="null"; CHK_LSCWP_CONN="null"; CHK_LS_HEADER="null"
CHK_PHASE_URLS="null"; PHASE_URLS_DETAIL=""
CACHE_TYPE_VALUE=""; LSCWP_CONN_VALUE=""; LS_HEADER_VALUE=""
# Beide Aufrufe der Header-Pruefung werden einzeln festgehalten. Nur das
# Endergebnis zu speichern verbirgt den haeufigsten Fall: erster Aufruf miss,
# zweiter hit — genau so soll es aussehen. Bleibt der zweite ebenfalls miss,
# ist an der Pause oder am Cache etwas faul, und das steht dann in der JSON.
LS_FIRST_VALUE=""; LS_SECOND_VALUE=""; LS_STATUS=""; LS_PURGED="null"
CHK_OBJECT_HOST="null"; OBJECT_HOST_VALUE=""; LSCWP_IMPORTED=0
DROPIN_ORIGIN=""; MEASURED_URLS_CHECKED=0; HTACCESS_SOURCE="unbekannt"

fail_check() {
  local what="$1" detail="$2"
  if [[ "$IS_FIXTURE" -eq 1 ]]; then
    warn "Fixture: $what nicht bestanden — kein Abbruch ($detail)"
    return 0
  fi
  die "$what nicht bestanden: $detail
     Ohne diese Bedingung misst die Reihe nicht das, was sie zu messen vorgibt."
}

verify_state() {
  log "Zustand verifizieren"

  # 1) drop-in vorhanden
  capture 'wp eval "echo file_exists(WP_CONTENT_DIR . \"/object-cache.php\") ? \"yes\" : \"no\";"'
  if [[ "$CAPTURED" == "yes" ]]; then CHK_DROPIN="true"; ok "object-cache.php vorhanden"
  else CHK_DROPIN="false"; fail_check "object-cache.php" "Datei fehlt in wp-content/"; fi

  # 2) persistentes Backend — Positivliste, nicht "alles ausser Default".
  #
  # Die fruehere Pruefung liess alles durch, was nicht 'Default' war. Ein
  # kaputtes Drop-in ist ebenfalls nicht 'Default': WP-CLI meldet dann
  # 'Unknown', und das bestand. 'Unknown' heisst nur "ein Drop-in ist da, ich
  # erkenne es nicht" — bei LSCWP ist das der Normalfall, bei einer defekten
  # Datei aber auch.
  #
  # Deshalb: bekannte Backends bestehen direkt. 'Unknown' besteht nur, wenn der
  # Drop-in seine Herkunft nennt; den Wert lesen wir ohnehin aus dem Dateikopf.
  capture 'wp cache type'
  CACHE_TYPE_VALUE="$CAPTURED"
  capture 'wp eval "\$f = WP_CONTENT_DIR . \"/object-cache.php\"; if (!file_exists(\$f)) { echo \"\"; } else { \$h = implode(\"\\n\", array_slice(file(\$f), 0, 40)); preg_match(\"/(LiteSpeed[^\\n]*|Redis Object Cache[^\\n]*|Memcached[^\\n]*|W3 Total Cache[^\\n]*)/i\", \$h, \$m); echo isset(\$m[1]) ? trim(\$m[1]) : \"unbekannte Herkunft\"; }"'
  DROPIN_ORIGIN="$CAPTURED"
  case "$CACHE_TYPE_VALUE" in
    Memcached|Memcache|Redis|APCu|APC|WinCache|"Object Cache Pro"|"SQLite Object Cache")
      CHK_CACHE_TYPE="true"; ok "wp cache type meldet '$CACHE_TYPE_VALUE'" ;;
    Unknown)
      if [[ -n "$DROPIN_ORIGIN" && "$DROPIN_ORIGIN" != "unbekannte Herkunft" ]]; then
        CHK_CACHE_TYPE="true"
        ok "wp cache type meldet 'Unknown', Drop-in nennt sich '$DROPIN_ORIGIN'"
      else
        CHK_CACHE_TYPE="false"
        fail_check "wp cache type" \
          "meldet 'Unknown' und der Drop-in nennt keine bekannte Herkunft ('${DROPIN_ORIGIN:-kein Drop-in}') — das meldet auch eine defekte Datei"
      fi ;;
    *)
      CHK_CACHE_TYPE="false"
      fail_check "wp cache type" "meldet '${CACHE_TYPE_VALUE:-nichts}', kein bekanntes persistentes Backend" ;;
  esac

  # 3) LSCWP meldet die Objektcache-Verbindung als hergestellt.
  #    Abgefragt ueber die Plugin-eigene Klasse, nicht ueber Vermutung.
  capture 'wp eval "\$o = \\LiteSpeed\\Object_Cache::cls(); echo \$o->test_connection() ? \"connected\" : \"failed\";"'
  LSCWP_CONN_VALUE="$CAPTURED"
  if [[ "$LSCWP_CONN_VALUE" == "connected" ]]; then
    CHK_LSCWP_CONN="true"; ok "LSCWP meldet die Objektcache-Verbindung als hergestellt"
  else
    CHK_LSCWP_CONN="false"
    fail_check "LSCWP-Objektcache-Verbindung" "meldet '${LSCWP_CONN_VALUE:-nichts}'"
  fi

  # 5) Liefern ALLE spaeter gemessenen URLs 200?
  #
  # Diese Pruefung steht nicht in der urspruenglichen Vorgabe. Sie ist dazu
  # gekommen, weil die anderen vier bestanden, waehrend WooCommerce wegen
  # eines veralteten Objektcache-Eintrags gar nicht geladen wurde: drop-in da,
  # Verbindung steht, Backend persistent — und der Shop trotzdem tot.
  #
  # Gelesen wird config/urls-<phase>.txt, also genau die Liste, die collect.sh
  # spaeter misst — nicht mehr warmup-urls.<phase>. Die enthielt nur "/", und
  # die Pruefung meldete daraufhin "Alle URLs der Phase liefern weiterhin 200",
  # waehrend drei von fuenf Mess-URLs 404 lieferten. Eine Pruefung, die "alle"
  # meldet und eine prueft, ist genau der Fehler, den sie verhindern soll.
  # Warmlaufen und Verifizieren bleiben getrennt: der Warmlauf in provision.sh
  # behaelt seine eigene Liste, er hat einen anderen Zweck.
  local list="$REPO_ROOT/config/urls-$PHASE.txt" url_key path auth cart code bad=""
  if [[ -f "$list" ]]; then
    # Vorab pruefen, was die Liste braucht — genau wie collect.sh es tut.
    # Warenkorb und Anmeldung werden einmal hergestellt, nicht je URL.
    local need_admin=0 need_cart=0
    while IFS=$'\t' read -r url_key path auth cart _; do
      [[ -z "$url_key" || "$url_key" == \#* ]] && continue
      [[ "$auth" == "admin" ]] && need_admin=1
      [[ "$cart" == "yes"  ]] && need_cart=1
    done < "$list"
    if [[ "$DRY_RUN" -ne 1 ]]; then
      [[ "$need_admin" -eq 1 ]] && wpb_login_admin
      # Kein Sonderfall fuer 302: /checkout/ leitet ohne Warenkorb auf den
      # Warenkorb um. Die Umleitung als "normal" zu erlauben verdeckte genau
      # den Fall, den diese Pruefung fangen soll — dass /checkout/ AUCH mit
      # gefuelltem Warenkorb umleitet, weil etwas kaputt ist.
      [[ "$need_cart"  -eq 1 ]] && wpb_fill_cart
    fi

    while IFS=$'\t' read -r url_key path auth cart _; do
      [[ -z "$url_key" || "$url_key" == \#* ]] && continue
      if [[ "$DRY_RUN" -eq 1 ]]; then
        printf '    [dry-run] GET %s%s (%s, nicht gesendet)\n' "$TARGET_URL" "$path" "$auth" >&2
        continue
      fi
      # auth=admin-URLs brauchen eine Session, sonst antwortet /wp-admin/ mit
      # 302 auf die Anmeldeseite — das waere sonst als bestandene Pruefung
      # durchgegangen bzw. hier faelschlich als Fehler.
      # Dieselbe Jar-Wahl wie in collect.sh: admin-URLs mit Admin-Session,
      # cart=yes mit der Warenkorb-Session, sonst anonym.
      local jar=""
      [[ "$auth" == "admin" ]] && jar="$JAR_ADMIN"
      [[ "$cart" == "yes"  ]] && jar="$JAR_CART"
      [[ -n "$jar" ]] || jar=/dev/null
      code="$(wpb_curl -b "$jar" -o /dev/null -w '%{http_code}' "$TARGET_URL$path" 2>/dev/null || true)"
      MEASURED_URLS_CHECKED=$((MEASURED_URLS_CHECKED+1))
      [[ "$code" == "200" ]] || bad="$bad $path=${code:-keine}"
    done < "$list"
    PHASE_URLS_DETAIL="$bad"
    if [[ -z "$bad" ]]; then
      CHK_PHASE_URLS="true"
      ok "Alle $MEASURED_URLS_CHECKED Mess-URLs der Phase liefern 200"
    else
      CHK_PHASE_URLS="false"
      fail_check "Auslieferung der Mess-URLs" \
        "von $MEASURED_URLS_CHECKED geprueften URLs liefern nicht 200:$bad"
    fi
  fi

  # 3b) Der tatsaechlich gesetzte object-host.
  #
  # Nicht annehmen, dass der Import gegriffen hat, sondern nachsehen. Ein
  # woertlich uebernommener Platzhalter oder ein stillschweigend
  # uebersprungener Import faellt sonst nirgends auf: LSCWP verbindet sich
  # nicht, WordPress arbeitet ohne Objektcache weiter, und gemessen wuerde ein
  # anderes Produkt als dokumentiert.
  if [[ -n "$OC_SOCKET" ]] && wp plugin is-active litespeed-cache 2>/dev/null; then
    capture 'wp litespeed-option get object-host'
    OBJECT_HOST_VALUE="$CAPTURED"
    if [[ "$OBJECT_HOST_VALUE" == "$OC_SOCKET" ]]; then
      CHK_OBJECT_HOST="true"; ok "object-host entspricht dem Wert aus .env"
    else
      CHK_OBJECT_HOST="false"
      fail_check "object-host" \
        "gesetzt ist '$OBJECT_HOST_VALUE', erwartet der Wert aus TARGET_${TARGET_KEY}_OBJECT_CACHE_SOCKET"
    fi
  fi

  # 4) Cache-Zustand der Startseite: liefert LiteSpeed einen `hit`?
  #
  # Zwei Anfragen, nicht eine. Der Cache-Write ist asynchron; ein einzelner
  # Aufruf direkt nach dem Anwenden der Konfiguration trifft auf einen
  # geleerten Cache und liefert `miss`. Gewertet wird deshalb erst der zweite.
  # Vor der Probe purgen, damit der Uebergang miss -> hit belegt ist und nicht
  # nur irgendein hit. Ohne Purge kann der Eintrag von der Phasen-URL-Pruefung
  # weiter oben stammen — dann belegt die Probe "ein Cache ist aktiv", aber
  # nicht "dieser Inhalt wird gecacht". Bei den Fremdhostern ist das der
  # entscheidende Unterschied.
  if [[ "$DRY_RUN" -ne 1 ]] && wp plugin is-active litespeed-cache 2>/dev/null \
     && wp litespeed-purge all >/dev/null 2>&1; then
    LS_PURGED="true"
    log "Page-Cache vor der Probe geleert"
  else
    LS_PURGED="false"
    warn "Page-Cache vor der Probe nicht leerbar — die Probe belegt dann nur, dass ein Cache aktiv ist"
  fi

  http_headers
  LS_FIRST_VALUE="$(ls_cache_state "$CAPTURED")"
  sleep "$WPB_CACHE_WARM_PAUSE"
  http_headers
  LS_SECOND_VALUE="$(ls_cache_state "$CAPTURED")"
  LS_HEADER_VALUE="$LS_SECOND_VALUE"
  LS_STATUS="$(http_status_of "$CAPTURED")"

  # Erst der Status, dann der Cache. Sonst meldet die Pruefung "kein hit", wo
  # in Wahrheit gar nicht die Startseite geantwortet hat.
  if [[ -n "$LS_STATUS" && "$LS_STATUS" != "200" ]]; then
    CHK_LS_HEADER="false"
    fail_check "Cache-Pruefung der Startseite" \
      "$TARGET_URL/ antwortet mit $LS_STATUS, nicht 200 — an einer Weiterleitung ist der Cache-Zustand nicht ablesbar"
  fi

  # Bestanden nur bei `hit`. Ein blosses Vorhandensein des Headers reicht
  # nicht: `miss` belegt, dass LSCWP antwortet, aber nicht, dass gecacht wird.
  if [[ "$LS_SECOND_VALUE" == *hit* ]]; then
    CHK_LS_HEADER="true"
    ok "x-litespeed-cache: hit (erster Aufruf: ${LS_FIRST_VALUE:-kein Header})"
  else
    CHK_LS_HEADER="false"
    if [[ "$IS_FIXTURE" -eq 1 ]]; then
      warn "Fixture: Cache-Pruefung uebersprungen — die Fixture laeuft unter Apache, nicht unter LiteSpeed"
    else
      fail_check "x-litespeed-cache" \
        "zweiter Aufruf liefert '${LS_SECOND_VALUE:-keinen Header}' statt hit (erster: '${LS_FIRST_VALUE:-kein Header}')"
    fi
  fi
}

# --- Zustandserfassung ------------------------------------------------------
# Was nicht ermittelbar ist, wird als null geschrieben, nicht weggelassen —
# ein fehlendes Feld liesse sich spaeter nicht von "nicht geprueft"
# unterscheiden.
write_host_state() {
  local dir="$REPO_ROOT/data/derived/host-state"
  mkdir -p "$dir"
  local out="$dir/${HOST_KEY}-${PHASE}-${SCENARIO}.json"

  local plugins php_version wp_version dropin_oc dropin_ac server_hdr xcache_hdr
  capture 'wp plugin list --status=active --fields=name,version,status --format=json'; plugins="${CAPTURED:-null}"
  capture 'wp eval "echo PHP_VERSION;"';                                             php_version="$CAPTURED"
  capture 'wp core version';                                                          wp_version="$CAPTURED"
  # Herkunft, nicht bloss Existenz: gesucht wird eine Zeile im Kopf der Datei,
  # die das erzeugende Plugin benennt. "<?php" allein sagt nichts darueber aus,
  # wer den drop-in abgelegt hat.
  capture 'wp eval "\$f = WP_CONTENT_DIR . \"/object-cache.php\"; if (!file_exists(\$f)) { echo \"\"; } else { \$h = implode(\"\\n\", array_slice(file(\$f), 0, 40)); preg_match(\"/(LiteSpeed[^\\n]*|Redis Object Cache[^\\n]*|Memcached[^\\n]*|W3 Total Cache[^\\n]*)/i\", \$h, \$m); echo isset(\$m[1]) ? trim(\$m[1]) : \"unbekannte Herkunft\"; }"'
  dropin_oc="$CAPTURED"
  capture 'wp eval "\$f = WP_CONTENT_DIR . \"/advanced-cache.php\"; echo file_exists(\$f) ? trim(implode(\" \", array_slice(file(\$f), 0, 3))) : \"\";"'
  dropin_ac="$CAPTURED"

  capture 'wp eval "echo PHP_VERSION;"'
  cli_php="$CAPTURED"

  # WP-Cron-/Auto-Update-Konstanten und wp-config-Schreibbarkeit. Auf
  # manchen Managed-Zielen ist wp-config read-only, sodass provision.sh
  # DISABLE_WP_CRON/AUTOMATIC_UPDATER_DISABLED nicht setzen kann; der
  # tatsaechliche Zustand gehoert damit in den host-state. WP-Cron aktiv ist
  # ausserdem MESS-relevant: ein Request kann einen Cron-Lauf mittriggern und
  # als Ausreisser in den Frontend-Zahlen erscheinen (siehe CLAUDE.md).
  capture 'wp eval "echo defined(\"DISABLE_WP_CRON\") ? var_export(DISABLE_WP_CRON, true) : \"undef\";"'
  disable_wp_cron_val="$CAPTURED"
  capture 'wp eval "echo defined(\"AUTOMATIC_UPDATER_DISABLED\") ? var_export(AUTOMATIC_UPDATER_DISABLED, true) : \"undef\";"'
  auto_updater_val="$CAPTURED"
  capture 'wp eval "\$p = ABSPATH . \"wp-config.php\"; if (!file_exists(\$p)) { \$p = dirname(ABSPATH) . \"/wp-config.php\"; } echo is_writable(\$p) ? \"yes\" : \"no\";"'
  wp_config_writable_val="$CAPTURED"
  if [[ "$disable_wp_cron_val" == "true" ]]; then wp_cron_active_val="false"; else wp_cron_active_val="true"; fi

  # Herkunft des Rewrite-Blocks: provision.sh hinterlegt sie, weil nur dort
  # bekannt ist, ob der Flush oder der Fallback sie geschrieben hat.
  local hf="$REPO_ROOT/data/derived/host-state/${HOST_KEY}-htaccess-source.txt"
  HTACCESS_SOURCE="$( [[ -f "$hf" ]] && tr -d '[:space:]' < "$hf" || printf 'unbekannt')"

  http_headers
  server_hdr="$(printf '%s' "$CAPTURED" | grep -i '^server:' | head -1 || true)"
  xcache_hdr="$(printf '%s' "$CAPTURED" | grep -iE '^(x-cache|x-litespeed-cache):' | tr '\n' ';' || true)"
  # x-litespeed-cache-control und x-litespeed-tag getrennt erfassen: sie
  # belegen, dass LSCWP ueberhaupt arbeitet und die Seite als cachebar
  # ausweist — auch dann, wenn kein hit zustande kommt. Ohne sie waere ein
  # ausbleibender hit nicht davon zu unterscheiden, dass LSCWP gar nicht laeuft.
  lscc_hdr="$(printf '%s' "$CAPTURED" | grep -i '^x-litespeed-cache-control:' | head -1 || true)"
  lstag_hdr="$(printf '%s' "$CAPTURED" | grep -i '^x-litespeed-tag:' | head -1 || true)"
  # Server-seitiger Cache aeussert sich nicht nur ueber x-cache/x-litespeed,
  # sondern auch ueber Standard-HTTP-Caching (cache-control/expires/age). Liefert ein Ziel die Startseite
  # aus einem Server-Cache, kommt die gemessene / nicht aus einem PHP-Render,
  # dieselbe Trennschaerfe-Frage wie bei h4/LiteSpeed. Ohne diese Erfassung
  # wuerden solche Frontend-Zahlen falsch als reine PHP-Zeit gedeutet.
  cachectl_hdr="$(printf '%s' "$CAPTURED" | grep -iE '^(cache-control|expires|age):' | tr '\n' ';' || true)"

  # Verbindungsart: Socket und TCP sind ein relevanter Unterschied und gehoeren
  # erfasst, nicht bloss "Redis".
  #
  # Nur belegte Werte werden geschrieben. Ein frueherer Entwurf fragte die
  # Optionen auch dann ab, wenn LSCWP gar nicht installiert war — die leere
  # Antwort landete im else-Zweig und erzeugte ein erfundenes "memcached".
  # Was nicht ermittelbar ist, ist null.
  local oc_backend="null" oc_transport="null"
  if wp plugin is-active litespeed-cache 2>/dev/null; then
    capture 'wp litespeed-option get object-kind'
    case "$CAPTURED" in
      1) oc_backend='"redis"' ;;
      0) oc_backend='"memcached"' ;;
      *) oc_backend="null" ;;
    esac
    capture 'wp litespeed-option get object-port'
    case "$CAPTURED" in
      # LSCWP gibt leere Werte als zwei Apostrophe aus. Leerer Port heisst laut
      # src/object-cache.cls.php pconnect($host) ohne Port — also Unix-Socket.
      ""|"0"|"''") oc_transport='"unix-socket"' ;;
      *[!0-9]*) oc_transport="null" ;;
      *) oc_transport='"tcp"' ;;
    esac
  fi

  {
    printf '{\n'
    printf '  "ts_iso": %s,\n'   "$(json_str "$TS_ISO")"
    printf '  "host_key": %s,\n' "$(json_str "$HOST_KEY")"
    printf '  "phase": %s,\n'    "$(json_str "$PHASE")"
    printf '  "scenario": %s,\n' "$(json_str "$SCENARIO")"
    printf '  "commit": %s,\n'   "$(json_str "$COMMIT")"
    printf '  "target_kind": %s,\n' "$(json_str "$TARGET_KIND")"
    printf '  "active_plugins": %s,\n' "$plugins"
    printf '  "wp_version": %s,\n'  "$(json_str "$wp_version")"
    printf '  "php_version": %s,\n' "$(json_str "$php_version")"
    # WPBIN und die damit erreichte CLI-PHP-Version gehoeren in den Beleg:
    # stimmen CLI-PHP und Web-PHP nicht ueberein, laufen Verifikation und
    # Messung gegen verschiedene PHP-Versionen, und der Zustand belegt etwas
    # anderes als das Gemessene.
    printf '  "wpbin": %s,\n' "$(json_str "${TARGET_WPBIN:-wp}")"
    printf '  "cli_php_version": %s,\n' "$(json_str "$cli_php")"
    printf '  "wp_config_writable": %s,\n' "$(case "$wp_config_writable_val" in yes) printf true;; no) printf false;; *) printf null;; esac)"
    printf '  "disable_wp_cron": %s,\n' "$([[ -n "$disable_wp_cron_val" && "$disable_wp_cron_val" != "undef" ]] && json_str "$disable_wp_cron_val" || printf null)"
    printf '  "automatic_updater_disabled": %s,\n' "$([[ -n "$auto_updater_val" && "$auto_updater_val" != "undef" ]] && json_str "$auto_updater_val" || printf null)"
    printf '  "wp_cron_active": %s,\n' "$wp_cron_active_val"
    printf '  "dropin_object_cache": %s,\n'  "$([[ -n "$dropin_oc" ]] && json_str "$dropin_oc" || printf null)"
    printf '  "dropin_advanced_cache": %s,\n' "$([[ -n "$dropin_ac" ]] && json_str "$dropin_ac" || printf null)"
    printf '  "object_cache_backend": %s,\n'   "$oc_backend"
    printf '  "object_cache_transport": %s,\n' "$oc_transport"
    printf '  "wp_cache_type": %s,\n' "$([[ -n "$CACHE_TYPE_VALUE" ]] && json_str "$CACHE_TYPE_VALUE" || printf null)"
    printf '  "header_server": %s,\n' "$([[ -n "$server_hdr" ]] && json_str "$server_hdr" || printf null)"
    printf '  "header_cache": %s,\n'  "$([[ -n "$xcache_hdr" ]] && json_str "$xcache_hdr" || printf null)"
    printf '  "header_cache_control": %s,\n' "$([[ -n "$cachectl_hdr" ]] && json_str "$cachectl_hdr" || printf null)"
    printf '  "header_litespeed_cache_control": %s,\n' "$([[ -n "$lscc_hdr" ]] && json_str "$lscc_hdr" || printf null)"
    printf '  "header_litespeed_tag": %s,\n' "$([[ -n "$lstag_hdr" ]] && json_str "$lstag_hdr" || printf null)"
    printf '  "measured_urls_checked": %s,\n' "$MEASURED_URLS_CHECKED"
    printf '  "htaccess_rewrite_block_source": %s,\n' "$(json_str "$HTACCESS_SOURCE")"
    printf '  "lscwp_options_imported": %s,\n' "$([[ "$LSCWP_IMPORTED" -eq 1 ]] && printf true || printf false)"
    printf '  "cache_probe": {\n'
    printf '    "purged_before": %s,\n' "$LS_PURGED"
    printf '    "pause_s": %s,\n' "$WPB_CACHE_WARM_PAUSE"
    printf '    "first": %s,\n'  "$([[ -n "$LS_FIRST_VALUE" ]]  && json_str "$LS_FIRST_VALUE"  || printf null)"
    printf '    "second": %s,\n'  "$([[ -n "$LS_SECOND_VALUE" ]] && json_str "$LS_SECOND_VALUE" || printf null)"
    printf '    "http_status": %s\n' "$([[ -n "$LS_STATUS" ]] && json_str "$LS_STATUS" || printf null)"
    printf '  },\n'
    printf '  "checks": {\n'
    printf '    "object_cache_dropin_present": %s,\n' "$CHK_DROPIN"
    printf '    "wp_cache_type_persistent": %s,\n'   "$CHK_CACHE_TYPE"
    printf '    "lscwp_object_cache_connected": %s,\n' "$CHK_LSCWP_CONN"
    printf '    "object_host_matches_env": %s,\n'   "$CHK_OBJECT_HOST"
    printf '    "x_litespeed_cache_header": %s,\n'   "$CHK_LS_HEADER"
    printf '    "measured_urls_serve_200": %s\n'     "$CHK_PHASE_URLS"
    printf '  }\n'
    printf '}\n'
  } > "$out"

  ok "Zustand erfasst: ${out#$REPO_ROOT/}"
  HOST_STATE_FILE="$out"
}

# --- Ablauf -----------------------------------------------------------------
log "Ziel=$HOST_KEY  Phase=$PHASE  Szenario=$SCENARIO  Commit=$COMMIT  URL=$TARGET_URL"
[[ "$COMMIT" == *-dirty || "$COMMIT" == nocommit ]] \
  && warn "Skriptstand ist nicht rekonstruierbar ($COMMIT) — nicht publikationsfaehig"

resolve_plugin_list

if [[ "$DRY_RUN" -eq 1 ]]; then
  log "[dry-run] Plugins:${PLUGIN_LIST:- keine}"
fi

if [[ -n "$PLUGIN_LIST" ]]; then
  install_plugins
  # Objektcache und Einstellungen nur, wenn LSCWP tatsaechlich dabei ist.
  if [[ "$PLUGIN_LIST" == *litespeed-cache* ]]; then
    import_lscwp_options
    configure_object_cache
    verify_state
  else
    log "Kein litespeed-cache in der Liste — Objektcache-Konfiguration entfaellt"
  fi
else
  # "Nur erfassen" heisst nicht "alles hinnehmen". Findet sich hier ein
  # Cache-Zustand, obwohl das Ziel laut .env nichts mitbringt, dann stammt er
  # aus einem frueheren optimized-Lauf — und wuerde faelschlich als
  # Auslieferungszustand protokolliert.
  #
  # Entfernt wird nichts: auf einem fremden Hoster koennte das etwas
  # loeschen, das der Anbieter absichtlich mitliefert. Stattdessen bricht das
  # Skript ab und verlangt einen sauberen Ausgangszustand.
  assert_clean_baseline
  log "Nichts zu installieren — es wird nur erfasst"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  log "[dry-run] host-state-JSON wird nicht geschrieben"
  exit 0
fi

write_host_state
printf '\n'
cat "$HOST_STATE_FILE"

# Erreicht nur ein Lauf, der bis hierher gekommen ist. Der EXIT-Trap in
# lib/common.sh wertet das aus: ohne dieses Flag gilt der Lauf als abgestuerzt.
WPB_DONE=1
