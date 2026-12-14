#!/usr/bin/env bash
#
# provision.sh — setzt eine WordPress-Installation per WP-CLI auf.
#
#   ./provision.sh --phase=blog|woo --target=<env-key> [optionen]
#
# Dieses Skript erzeugt ausschliesslich den INHALT und zieht die db_sha256
# ueber genau diesen Zustand. Es aktiviert keine Cache-Plugins und nimmt keine
# hosterspezifische Konfiguration vor — das ist Sache von
# apply_host_defaults.sh. Die Checksumme belegt gleichen Inhalt, nicht gleiche
# Konfiguration: die vier Ziele sollen sich im Cache-Layer unterscheiden
# duerfen, denn der ist Teil des Messgegenstands.
#
# Ein Skript fuer beide Phasen (Invariante 1): die Phase ist ein Parameter,
# kein Codepfad fuer Messlogik. Am Ende steht eine SHA-256-Checksumme ueber den
# normalisierten DB-Dump — vier Installationen derselben Phase muessen dieselbe
# Checksumme liefern, sonst vergleicht die Messung Datensaetze statt Hosting.
#
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT

# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
wpb_install_err_trap

# --- Gepinnte Versionen -----------------------------------------------------
# Nie "latest". Eine Aenderung hier invalidiert alle bisherigen Checksummen und
# gehoert in einen eigenen Commit mit Begruendung.
readonly WP_VERSION="7.1"
readonly WOO_VERSION="11.0.1"
readonly THEME="twentytwentyfive"
readonly THEME_VERSION="1.5"
readonly IMPORTER_VERSION="0.9.5"

# Das erwartete Tabellen-Praefix. Es steht in jeder INSERT-Zeile des Dumps,
# eine Abweichung erzeugt also selbst bei identischem Inhalt eine andere
# Checksumme — deshalb wird es geprueft und bei Abweichung abgebrochen.
#
# Je Ziel aus .env (TARGET_<KEY>_TABLE_PREFIX), Default wp_. Noetig, weil
# Panel-Installer zufaellige Praefixe vergeben: das h4-Konto kam mit
# 'ljFNwVU_' aus dem WP-Toolkit. Das Praefix zu erzwingen hiesse, die
# Installation des Anbieters zu verwerfen — gemessen werden soll aber, was der
# Anbieter liefert. Geprueft wird weiterhin hart, nur eben gegen den je Ziel
# erwarteten Wert statt gegen einen festen.
EXPECTED_PREFIX=""

# Fester Zeitstempel fuer alle Seed-Inhalte. Ohne den waeren Post-Daten
# lauf- und zeitzonenabhaengig und die Checksumme wertlos.
readonly SEED_DATE="2026-01-01 00:00:00"

readonly SEED_PHP_NAME="seed-woo.php"
readonly MU_INSTALLER_NAME="install-mu-plugins.php"
readonly MU_PLUGIN_NAME="mu-disable-mail.php"
readonly MU_GATE_NAME="mu-nav-fallback-gate.php"
readonly MU_OEMBED_NAME="mu-disable-oembed-fetch.php"
readonly FIXTURE_XML_NAME="themeunittestdata.wordpress.xml"
readonly FIXTURE_XML_URL="https://raw.githubusercontent.com/WPTT/theme-unit-test/master/themeunittestdata.wordpress.xml"

# --- Ausgabe ----------------------------------------------------------------
usage() {
  cat <<'USAGE'
provision.sh — WordPress-Installation per WP-CLI aufsetzen

  ./provision.sh --phase=blog|woo --target=<env-key> [optionen]

Pflicht:
  --phase=blog|woo     blog: Theme Unit Test Data
                       woo:  Theme Unit Test Data + WooCommerce + Seed
  --target=<env-key>   Schluessel aus .env, z.B. local, h1, h2, h3, h4

Optionen:
  --yes                    Bestaetigung fuer nicht-lokale Ziele (die Tabellen
                           der Datenbank werden geleert — bei h1..h4 zwingend
                           erforderlich)
  --dry-run                Kommandos nur ausgeben, nichts ausfuehren
  --allow-fixture-download Fixture-XML holen, falls sie lokal fehlt
  --checksum-only          Nichts aufsetzen, nur Checksumme des Ist-Zustands.
  --content-checksum       Wie --checksum-only, aber ohne die Konfigurations-
                           schicht (LSCWP-/Imunify-Optionen, active_plugins,
                           Plugin-Tabellen). Belegt, dass apply_host_defaults
                           die Konfiguration aendert und nicht den Inhalt.
                           Nur VOR dem ersten Seitenaufruf mit den Werten aus
                           der Provisionierung vergleichbar: schon ein einzelner
                           Frontend-Request legt Eintraege an (Block-Themes ein
                           wp_navigation-Post, WP-Cron weitere Options).
  -h, --help               diese Hilfe

Beispiele:
  docker compose up -d
  ./provision.sh --phase=blog --target=local
  ./provision.sh --phase=woo  --target=h2 --yes
USAGE
}

# --- Argumente --------------------------------------------------------------
PHASE=""
TARGET=""
ASSUME_YES=0
DRY_RUN=0
ALLOW_DOWNLOAD=0
CHECKSUM_ONLY=0
CONTENT_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase=*)               PHASE="${1#*=}" ;;
    --target=*)              TARGET="${1#*=}" ;;
    --phase|--target)        die "Bitte --${1#--}=WERT schreiben (mit Gleichheitszeichen)" ;;
    --yes|-y)                ASSUME_YES=1 ;;
    --dry-run)               DRY_RUN=1 ;;
    --allow-fixture-download) ALLOW_DOWNLOAD=1 ;;
    --checksum-only)         CHECKSUM_ONLY=1 ;;
    --content-checksum)      CHECKSUM_ONLY=1; CONTENT_ONLY=1 ;;
    -h|--help)               usage; exit 0 ;;
    *)                       usage >&2; die "unbekanntes Argument: $1" ;;
  esac
  shift
done

[[ -n "$PHASE"  ]] || { usage >&2; die "--phase fehlt"; }
[[ -n "$TARGET" ]] || { usage >&2; die "--target fehlt"; }

case "$PHASE" in
  blog|woo) ;;
  *) die "--phase muss blog oder woo sein, war: '$PHASE'" ;;
esac

# Target-Key wird zum Variablennamen — nur unverfaengliche Zeichen zulassen.
[[ "$TARGET" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]] \
  || die "--target darf nur Buchstaben, Ziffern und _ enthalten, war: '$TARGET'"

TARGET_KEY="$(printf '%s' "$TARGET" | tr '[:lower:]' '[:upper:]')"
HOST_KEY="$(printf '%s' "$TARGET" | tr '[:upper:]' '[:lower:]')"

# --- .env -------------------------------------------------------------------
wpb_load_env
wpb_resolve_target_vars
env_default "TARGET_${TARGET_KEY}_PAGE_CACHE_DIR" ''; PAGE_CACHE_DIR="$ENV_VAL"
env_default "TARGET_${TARGET_KEY}_TABLE_PREFIX" 'wp_'; EXPECTED_PREFIX="$ENV_VAL"
readonly EXPECTED_PREFIX
[[ "$EXPECTED_PREFIX" =~ ^[A-Za-z0-9_]+$ ]] \
  || die "TARGET_${TARGET_KEY}_TABLE_PREFIX='$EXPECTED_PREFIX' enthaelt unerlaubte Zeichen"

env_default WPB_SITE_TITLE  'wp-hosting-benchmark';       SITE_TITLE="$ENV_VAL"
env_default WPB_ADMIN_USER  'benchmark';                  ADMIN_USER="$ENV_VAL"
env_default WPB_ADMIN_EMAIL 'benchmark@example.invalid';  ADMIN_EMAIL="$ENV_VAL"
env_require WPB_ADMIN_PASSWORD;                           ADMIN_PASSWORD="$ENV_VAL"
env_default WPB_WOO_PRODUCTS '1000';                      WOO_PRODUCTS="$ENV_VAL"
env_default WPB_WOO_ORDERS   '200';                       WOO_ORDERS="$ENV_VAL"

[[ "$WOO_PRODUCTS" =~ ^[0-9]+$ ]] || die "WPB_WOO_PRODUCTS muss eine Zahl sein"
[[ "$WOO_ORDERS"   =~ ^[0-9]+$ ]] || die "WPB_WOO_ORDERS muss eine Zahl sein"
# --- Skriptstand (Invariante 4) ---------------------------------------------
COMMIT="$(script_commit)"
TS_ISO="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# --- WP-CLI-Wrapper ---------------------------------------------------------
wpb_define_wp

# --- Navigations-Fallback-Gate ---------------------------------------------
# Der wp_navigation-Fallback von WordPress-Core ist nicht-deterministisch (siehe
# fixtures/mu-nav-fallback-gate.php). Das mu-Plugin laesst ihn nur zu, wenn der
# Marker WP_CONTENT_DIR/.wpb-allow-nav-fallback existiert. provision oeffnet ihn
# ausschliesslich um den warmup. Der Marker ist eine Datei, kein DB-Eintrag, und
# beeinflusst die db_sha256 nicht.
readonly NAV_GATE_MARKER='.wpb-allow-nav-fallback'
nav_gate_open() {
  wp eval "file_put_contents(WP_CONTENT_DIR . '/$NAV_GATE_MARKER', '1');" >/dev/null \
    || die "Navigations-Gate liess sich nicht oeffnen (Marker nicht schreibbar)"
}
nav_gate_close() {
  # Best-effort und idempotent: auch fuer den Trap-Pfad geeignet, darf nie den
  # Exit-Status verfaelschen.
  wp eval "\$f = WP_CONTENT_DIR . '/$NAV_GATE_MARKER'; clearstatcache(true, \$f); if (file_exists(\$f)) { @unlink(\$f); }" >/dev/null 2>&1 || true
}

# Nach dem warmup, vor dem Schliessen des Gates: der Nav-Zustand MUSS kanonisch
# sein (genau ein wp_navigation-Post, post_name "social-menu" aus dem
# Classic-Menue) — nicht der generische page-list-Fallback. Sonst ist der Race
# nicht geschlossen, und das darf nicht still in den Dump wandern.
verify_navigation_state() {
  local n names
  n="$(wp post list --post_type=wp_navigation --post_status=any --format=count 2>/dev/null | tr -d '[:space:]')"
  names="$(wp post list --post_type=wp_navigation --post_status=any --field=post_name 2>/dev/null | tr -d '\r' | paste -sd, - )"
  local out="$REPO_ROOT/data/derived/host-state/${HOST_KEY}-nav-check.txt"
  mkdir -p "$(dirname "$out")"
  printf 'phase=%s count=%s post_name=%s\n' "$PHASE" "${n:-?}" "${names:-}" > "$out"
  [[ "$n" == "1" ]] || die "Nach dem warmup existieren '${n:-0}' wp_navigation-Posts, erwartet genau 1.
     Der Navigations-Fallback-Race ist nicht sauber geschlossen."
  [[ "$names" == "social-menu" ]] || die "wp_navigation-Post hat post_name '$names', erwartet 'social-menu'.
     Der warmup hat den generischen page-list-Fallback statt der
     Classic-Menue-Konvertierung erzeugt — der Nav-Zustand ist nicht kanonisch."
  ok "Navigation-Zustand kanonisch: genau 1 wp_navigation (post_name 'social-menu')"
}

# Marker-Entfernung MUSS auch bei Abbruch laufen, sonst steht das Gate beim
# naechsten Lauf faelschlich offen. Deshalb im EXIT-Trap, der den cleanup aus
# lib/common.sh weiter ausfuehrt und dessen Exit-Status erhaelt.
provision_exit() {
  local rc=$?
  nav_gate_close
  ( exit "$rc" )   # Original-Exit-Status fuer cleanup wiederherstellen
  cleanup
}
trap provision_exit EXIT
# --- Fixture ----------------------------------------------------------------
# Identitaet der Installationen: dieselbe Datei geht auf alle vier Ziele.
# Wuerde jedes Ziel selbst herunterladen, koennte eine geaenderte
# Upstream-Datei die Installationen unbemerkt auseinanderlaufen lassen.
ensure_fixture() {
  local file="$REPO_ROOT/fixtures/$FIXTURE_XML_NAME"
  local sums="$REPO_ROOT/fixtures/$FIXTURE_XML_NAME.sha256"

  if [[ ! -f "$file" ]]; then
    if [[ "$ALLOW_DOWNLOAD" -ne 1 ]]; then
      die "fixtures/$FIXTURE_XML_NAME fehlt.
     Einmalig holen mit --allow-fixture-download, danach die erzeugte
     Datei fixtures/$FIXTURE_XML_NAME.sha256 committen.
     Quelle: $FIXTURE_XML_URL"
    fi
    log "Fixture wird geholt: $FIXTURE_XML_URL"
    run_cmd curl -fsSL --proto '=https' --tlsv1.2 -o "$file" "$FIXTURE_XML_URL"
  fi

  local actual
  actual="$(sha256_of_file "$file")"
  if [[ -f "$sums" ]]; then
    local expected
    expected="$(awk '{print $1; exit}' "$sums")"
    [[ "$actual" == "$expected" ]] || die "Fixture-Checksumme weicht ab.
     erwartet: $expected
     ist:      $actual
     Die Fixture hat sich geaendert — Installationen waeren nicht mehr identisch."
    ok "Fixture verifiziert ($actual)"
  else
    printf '%s  %s\n' "$actual" "$FIXTURE_XML_NAME" > "$sums"
    warn "fixtures/$FIXTURE_XML_NAME.sha256 neu angelegt — bitte committen"
  fi
}

# --- Provisionierung --------------------------------------------------------
confirm_reset() {
  [[ "$CHECKSUM_ONLY" -eq 1 ]] && return 0
  [[ "$DRY_RUN" -eq 1 ]] && return 0
  [[ "$HOST_KEY" == "local" ]] && return 0
  [[ "$ASSUME_YES" -eq 1 ]] && return 0
  die "Auf Ziel '$HOST_KEY' ($TARGET_URL) werden alle Tabellen mit dem Praefix
     '$EXPECTED_PREFIX' geleert (wp db clean). Das loescht die dortigen Inhalte.
     Zum Bestaetigen --yes anhaengen."
}

# Raeumt den Cache-Zustand ab, bevor die Datenbank angefasst wird.
#
# Ein persistenter Objektcache ueberlebt `wp db clean`: die Eintraege der
# geloeschten Datenbank bleiben im Backend stehen, und die naechste
# Installation liest Werte zu Tabellen, die es nicht mehr gibt. Beim Testen
# brach `wp site empty` daran ab ("Table 'wordpress.wp_posts' doesn't exist"),
# nachdem apply_host_defaults.sh zuvor einen Objektcache eingerichtet hatte.
#
# Zugleich ist das die saubere Arbeitsteilung: Cache-Konfiguration gehoert
# apply_host_defaults.sh. provision.sh stellt den Grundzustand her und laesst
# nichts stehen, was den naechsten Lauf beeinflussen koennte.
#
# Reihenfolge ist wichtig — erst leeren, solange das drop-in noch aktiv ist,
# dann entfernen. Andersherum bliebe der Inhalt im Backend liegen.
reset_cache_dropins() {
  wp core is-installed 2>/dev/null || return 0
  log "Objektcache leeren und Cache-drop-ins entfernen"
  wp cache flush 2>/dev/null || true
  wp eval 'foreach (array("object-cache.php", "advanced-cache.php") as $f) { $p = WP_CONTENT_DIR . "/" . $f; if (file_exists($p)) { @unlink($p); } }' 2>/dev/null || true
}

clean_prefixed_tables() {
  if wp core is-installed 2>/dev/null; then
    log "Tabellen mit Praefix $TABLE_PREFIX leeren"
    wp db clean --yes
    return 0
  fi

  # Ohne installierte Seite funktioniert von den db-Kommandos nur `db query`
  # (es braucht bloss die wp-config.php). Reste einer abgebrochenen
  # Provisionierung wuerden sonst stehenbleiben, weil `core install` bestehende
  # Tabellen weiterverwendet.
  local like_prefix="${TABLE_PREFIX//_/\\_}"
  local existing
  existing="$(wp db query "SELECT COUNT(*) FROM information_schema.TABLES
                            WHERE TABLE_SCHEMA = DATABASE()
                              AND TABLE_NAME LIKE '${like_prefix}%';" 2>/dev/null \
              | tr -dc '0-9' || true)"

  if [[ -z "$existing" || "$existing" == "0" ]]; then
    log "Keine Tabellen mit Praefix $TABLE_PREFIX vorhanden — nichts zu leeren"
    return 0
  fi

  log "Reste einer frueheren Installation entfernen ($existing Tabellen, Praefix $TABLE_PREFIX)"
  wp db query "
    SET SESSION group_concat_max_len = 1048576;
    SET FOREIGN_KEY_CHECKS = 0;
    SET @stmt = (SELECT CONCAT('DROP TABLE IF EXISTS ',
                               GROUP_CONCAT(CONCAT('\`', TABLE_NAME, '\`')))
                   FROM information_schema.TABLES
                  WHERE TABLE_SCHEMA = DATABASE()
                    AND TABLE_NAME LIKE '${like_prefix}%');
    PREPARE drop_stmt FROM @stmt;
    EXECUTE drop_stmt;
    DEALLOCATE PREPARE drop_stmt;
    SET FOREIGN_KEY_CHECKS = 1;
  "
}

wp_core_install() {
  # Reihenfolge: erst die Core-Dateien (ohne sie kennt WP-CLI kein
  # `config create`), dann die Konfiguration, dann leeren, dann installieren.
  # Manche Managed-WP-Hoster halten die Core-Dateien schreibgeschuetzt;
  # `wp core download --force` bricht dort mit "error overwriting existing files"
  # ab. Ist die gepinnte Version bereits installiert, ist der erzwungene
  # Re-Download ohnehin redundant: die Core-PHP-Dateien stehen NICHT im DB-Dump,
  # die Identitaet ist ueber die db_sha256 (Inhalt) definiert, nicht ueber
  # Core-Bytes. Auf solchen Zielen wird dann der host-eigene Core der gepinnten
  # Version verwendet; dass er datenbank-neutral ist, belegt die Checksumme
  # selbst (liefert das Ziel die kanonische db_sha256, ist der Core-Unterschied
  # ohne Wirkung auf den Inhalt). Siehe CLAUDE.md, Abschnitt zur
  # Identitaetsdefinition.
  local have; have="$(wp core version 2>/dev/null | tr -d '[:space:]' || true)"
  # Manche Managed-Hoster spielen Security-/Patch-Releases der laufenden
  # Minor-Linie auch bei aktivem Version-Freeze ein (7.1 -> 7.1.1) und halten die
  # Core-Dateien schreibgeschuetzt, sodass `wp core download --force` mit
  # "error overwriting existing files" abbricht. Ein Patch-Release DERSELBEN
  # Minor-Linie ist datenbank-neutral (belegt: h3 auf 7.1.1 liefert unveraendert
  # die kanonische woo-db_sha256 5de69b76). Deshalb: ist bereits ein Core der
  # GLEICHEN Minor-Linie wie WP_VERSION installiert (7.1.x bei WP_VERSION=7.1),
  # Download ueberspringen und den Host-Core verwenden. Ein Sprung auf eine
  # ANDERE Minor/Major (7.2.x, 8.x) koennte db-relevant sein und bricht weiterhin
  # ab, statt ungeprueft durchzulaufen. "$WP_VERSION".* verankert die Minor-Linie
  # am Punkt (7.1.x ja, 7.10/7.2 nein), weil WP_VERSION major.minor ist.
  # Paketsprache des installierten Cores. Lokalisierte WordPress-Pakete setzen
  # $wp_local_package in wp-includes/version.php; `core version --extra` gibt
  # das als "Package language" aus. Am 22.09.2026 hat ein Hoster beim Auto-Update
  # das deutsche Paket gezogen — danach hiess die Default-Kategorie "Allgemein"
  # statt "Uncategorized", und der Dump wich um 5121 Zeilen ab (verschobene
  # Term-IDs ueber terms, term_taxonomy und 2266 term_relationships).
  local pkg_lang
  pkg_lang="$(wp core version --extra 2>/dev/null \
                | awk -F': *' '/^Package language/{print $2}' | tr -d '[:space:]' || true)"

  # Der Skip greift nur, wenn Version UND Paketsprache passen. Sonst liefe
  # `--locale=en_US` auf einem Ziel, das schon in der richtigen Minor-Linie
  # steht, nie — genau die Luecke, durch die h1 deutsch wurde.
  if [[ ( "$have" == "$WP_VERSION" || "$have" == "$WP_VERSION".* ) \
        && ( -z "$pkg_lang" || "$pkg_lang" == "en_US" ) ]]; then
    log "WordPress $have bereits installiert (gepinnt $WP_VERSION, gleiche Minor-Linie, Paket en_US) — Core-Download uebersprungen (managed/read-only Core)"
  else
    if [[ -n "$pkg_lang" && "$pkg_lang" != "en_US" ]]; then
      log "Core ist ein lokalisiertes Paket ($pkg_lang) — Neu-Download auf en_US erzwingen"
    else
      log "WordPress $WP_VERSION herunterladen"
    fi
    # Schlaegt der Download auf einem read-only Core fehl, laeuft das Skript
    # weiter: verify_locale unten entscheidet. Ein stiller Durchlauf mit
    # falscher Sprache ist ausgeschlossen, ein unnoetiger Abbruch bei einem
    # Hoster mit en_US-Core aber auch.
    wp core download --version="$WP_VERSION" --locale=en_US --force --skip-content \
      || warn "Core-Download fehlgeschlagen (read-only Core?) — verify_locale entscheidet"
  fi

  ensure_wp_config
  # Vor allem anderen: sonst kann schon `core install` einen Cron-Lauf ausloesen.
  harden_config

  reset_cache_dropins

  # `wp db reset` macht DROP DATABASE + CREATE DATABASE — dazu fehlt dem
  # MySQL-User auf Shared Hosting das Recht, weil die Datenbank dort im Panel
  # angelegt wird. `wp db clean` entfernt stattdessen die Tabellen mit dem
  # konfigurierten Praefix und kommt mit Rechten innerhalb der DB aus. Das gilt
  # fuer alle Ziele einschliesslich local — kein Sonderfall pro Target-Kind.
  clean_prefixed_tables

  log "WordPress installieren"
  # Das echte Admin-Passwort geht NIE ueber die Kommandozeile: auf einem
  # Shared-Server stuende es sonst waehrend der Ausfuehrung in der Prozessliste
  # (ps/argv), und die CageFS-Isolation kennen wir nur bei turbopress, nicht
  # bei den drei anderen Anbietern. `wp core install` laeuft deshalb OHNE
  # --admin_password; WP-CLI vergibt dann ein zufaelliges Wegwerf-Passwort. Das
  # wird ueber /dev/null verworfen (es landet sonst im Log), und unmittelbar
  # danach setzt set_admin_password das echte Passwort ueber STDIN.
  wp core install \
    --url="$TARGET_URL" \
    --title="$SITE_TITLE" \
    --admin_user="$ADMIN_USER" \
    --admin_email="$ADMIN_EMAIL" \
    --skip-email >/dev/null
  set_admin_password

  # Direkt nach der Installation pruefen, nicht erst ueber die Checksumme: eine
  # falsche Sprache soll laut scheitern, bevor Import und Seeding 20 Minuten
  # laufen, und nicht als 5121-Zeilen-Abweichung am Ende auffallen.
  verify_locale

  # Kernursache abweichender Checksummen: `wp db reset` leert die Datenbank,
  # laesst `wp-content/uploads/` aber stehen. WordPress haengt an kollidierende
  # Dateinamen -1, -2, -3 an, wodurch jede Installation andere Attachment-Pfade
  # bekaeme. `site empty --uploads` raeumt Inhalte *und* Uploads ab und
  # entfernt zugleich die WP-Default-Inhalte (Hello world!, Sample Page,
  # Datenschutzerklaerung, Default-Kommentar), deren Datum die Installationszeit
  # ist.
  log "Inhalte und Uploads leeren"
  wp site empty --uploads --yes

  # `wp site empty --uploads` ist auf manchen Managed-Hostern ein
  # No-Op fuer die physischen Dateien: die DB-Attachments verschwinden, die
  # Dateien unter wp-content/uploads bleiben liegen. Ueber mehrere Laeufe sammeln
  # sie sich, WordPress haengt beim Re-Import kollidierende Namen mit -1/-2/-N an,
  # und _wp_attached_file/_wp_attachment_metadata driften pro Lauf → nicht
  # deterministische db_sha256 (h3: 4 Laeufe, 4 Hashes). Deshalb hier explizit
  # rekursiv leeren. Zwei Absicherungen (Freigabe): (1) VOR dem Loeschen den
  # aufgeloesten Pfad auf Plausibilitaet pruefen — nicht leer, nicht "/", enthaelt
  # "uploads", liegt echt UNTERHALB von wp-content bzw. ABSPATH und ist nicht
  # gleich einem davon; sonst Abbruch statt Loeschen (Schutz vor einem
  # fehlaufgeloesten Pfad auf ungewohnter Verzeichnisstruktur). (2) NACH dem
  # Loeschen zaehlen, dass 0 Reste bleiben; unlink/rmdir OHNE @-Silencing, jeder
  # Loeschfehler wird gesammelt — bei Resten oder Fehlern lauter Abbruch, damit
  # die Suffix-Drift nicht durch die Hintertuer zurueckkommt. Existiert das
  # Verzeichnis gar nicht (wohlerzogene Ziele h1/h2/h4, deren site empty die
  # Uploads schon entfernt hat; /tmp-Ziele), meldet der Schritt NODIR und ist ein
  # No-Op — er darf diese Ziele nicht veraendern.
  log "Uploads-Verzeichnis explizit rekursiv leeren (Suffix-Drift verhindern)"
  local uploads_clear_out
  uploads_clear_out="$(wp eval '
    $u = wp_get_upload_dir();
    $base = isset($u["basedir"]) ? $u["basedir"] : "";
    if ($base === "" || $base === "/") { fwrite(STDERR, "FEHLER: upload basedir leer oder root: [" . $base . "]\n"); exit(3); }
    $real = realpath($base);
    if ($real === false) { echo "NODIR"; exit(0); }
    $real = rtrim($real, "/");
    $content = realpath(WP_CONTENT_DIR); $content = ($content === false) ? rtrim(WP_CONTENT_DIR, "/") : rtrim($content, "/");
    $abs = realpath(ABSPATH); $abs = ($abs === false) ? rtrim(ABSPATH, "/") : rtrim($abs, "/");
    if (strpos($real, "uploads") === false) { fwrite(STDERR, "FEHLER: basedir enthaelt kein \"uploads\": " . $real . "\n"); exit(3); }
    $underContent = ($content !== "" && strpos($real . "/", $content . "/") === 0 && $real !== $content);
    $underAbs = ($abs !== "" && strpos($real . "/", $abs . "/") === 0 && $real !== $abs);
    if (!($underContent || $underAbs)) { fwrite(STDERR, "FEHLER: basedir liegt nicht unterhalb wp-content/ABSPATH: " . $real . "\n"); exit(3); }
    $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($real, FilesystemIterator::SKIP_DOTS), RecursiveIteratorIterator::CHILD_FIRST);
    $fail = [];
    foreach ($it as $f) { $p = $f->getPathname(); $ok = $f->isDir() ? rmdir($p) : unlink($p); if (!$ok) { $fail[] = $p; } }
    $left = 0;
    if (is_dir($real)) { $it2 = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($real, FilesystemIterator::SKIP_DOTS), RecursiveIteratorIterator::CHILD_FIRST); foreach ($it2 as $f2) { $left++; } }
    if ($left > 0 || count($fail) > 0) { fwrite(STDERR, "FEHLER: Uploads-Clear unvollstaendig: " . $left . " Reste, " . count($fail) . " Loeschfehler\n"); foreach (array_slice($fail, 0, 10) as $pf) { fwrite(STDERR, "  Rest/Fehler: " . $pf . "\n"); } exit(4); }
    echo "CLEARED " . $real;
  ')" || die "Uploads-Clear fehlgeschlagen (Meldung oben). Abbruch statt Weiterlauf mit moeglicher Suffix-Drift."
  log "Uploads-Clear: $uploads_clear_out"

  # site empty --uploads entfernt wp-content/uploads. Auf Zielen, deren
  # get_temp_dir() dorthin zeigt (ein Hoster setzt das ueber die eigene wp-config
  # statt /tmp), scheitert danach JEDER Download mit "Destination directory for
  # file streaming does not exist": Theme (unten), wordpress-importer
  # (import_unit_test_data) und WooCommerce (install_woocommerce, woo-Phase).
  # EIN mkdir hier genuegt fuer beide Phasen: uploads wird danach nirgends mehr
  # entfernt (site empty ist die einzige Stelle und liegt davor; plugin
  # --uninstall und purge_page_cache fassen uploads nicht an), und provision
  # aendert WP_TEMP_DIR/upload_tmp_dir/upload_path nie — get_temp_dir() bleibt
  # bis zum letzten Download konstant. Inhaltsneutral (Dateisystem, nicht DB);
  # auf /tmp-Zielen ein No-op. upgrade/ legt WP beim Entpacken selbst an.
  wp eval 'wp_mkdir_p( get_temp_dir() );'

  # Vor allem, was Inhalte anlegt: ab hier kann nichts mehr Mails verschicken.
  log "mu-plugins installieren (Mailversand aus)"
  push_fixture "$MU_PLUGIN_NAME"
  push_fixture "$MU_GATE_NAME"
  push_fixture "$MU_OEMBED_NAME"
  push_fixture "$MU_INSTALLER_NAME"
  wp eval-file "$(remote_fixture_path "$MU_INSTALLER_NAME")"
  # Defensiv: ein Marker aus einem abgebrochenen frueheren Lauf koennte hier noch
  # liegen und das Gate faelschlich offen halten. Vor dem Import schliessen —
  # damit ist das Gate waehrend des gesamten Imports garantiert zu.
  nav_gate_close

  log "Basiskonfiguration"
  # Alles, was zwischen Laeufen driften koennte, wird explizit festgenagelt.
  set_option timezone_string 'UTC'
  set_option date_format 'Y-m-d'
  set_option time_format 'H:i'
  set_option blog_public 0
  set_option default_ping_status 'closed'
  set_option default_pingback_flag 0
  wp rewrite structure '/%postname%/' --hard
  set_option posts_per_page 10

  wp theme install "$THEME" --version="$THEME_VERSION" --activate --force
  purge_page_cache
  wp plugin deactivate --all --uninstall 2>/dev/null || true
}

import_unit_test_data() {
  log "Theme Unit Test Data importieren"
  wp plugin install wordpress-importer --version="$IMPORTER_VERSION" --activate --force
  push_fixture "$FIXTURE_XML_NAME"
  # Attachments werden bewusst mitimportiert (inkl. Thumbnails): ein
  # Hosting-Vergleich ohne Bilder misst am realen Lastprofil vorbei.
  wp import "$(remote_fixture_path "$FIXTURE_XML_NAME")" --authors=create
  # Der Importer bleibt nicht aktiv: er wuerde die Messung beeinflussen und
  # taucht sonst als Unterschied im Dump auf.
  wp plugin deactivate wordpress-importer
}

install_woocommerce() {
  log "WooCommerce $WOO_VERSION installieren"
  wp plugin install woocommerce --version="$WOO_VERSION" --activate --force

  # HPOS explizit setzen statt Woo-Default uebernehmen: der Default haengt an
  # der Woo-Version und wuerde die Installationen bei einem Upgrade
  # auseinanderlaufen lassen.
  set_option woocommerce_custom_orders_table_enabled 'yes'
  set_option woocommerce_feature_custom_order_tables_enabled 'yes'

  # Setup-Assistent und Telemetrie aus — beides erzeugt Netzwerkverkehr und
  # nichtdeterministische Options.
  set_option woocommerce_onboarding_profile '{"skipped":true}' --format=json
  set_option woocommerce_task_list_hidden 'yes'
  set_option woocommerce_allow_tracking 'no'
  set_option woocommerce_show_marketplace_suggestions 'no'
  set_option woocommerce_store_address 'Teststrasse 1'
  set_option woocommerce_store_city 'Berlin'
  set_option woocommerce_default_country 'DE:BE'
  set_option woocommerce_store_postcode '10115'
  set_option woocommerce_currency 'EUR'
  set_option woocommerce_calc_taxes 'no'
  set_option woocommerce_enable_reviews 'no'

  # Coming-Soon-Modus aus. WooCommerce liefert neue Installationen
  # standardmaessig darin aus: /shop/, /product/, /product-category/ und
  # /cart/ rendern dann eine Platzhalterseite — mit Status 200, korrektem
  # <title> und ohne ein einziges Produkt. Genau das hat die woo-Messreihe vom
  # 20.09.2026 gemessen: elf URLs, vier Ziele, alles gruen, und trotzdem
  # wertlos. verify_store_content faengt den Fall seitdem ab.
  set_option woocommerce_coming_soon 'no'
  # woocommerce_store_pages_only ist mit coming_soon=no wirkungslos — es legt
  # nur fest, ob der Platzhalter alle Seiten oder nur die Store-Seiten
  # betrifft. Der Wert steht aber weiter in der Options-Tabelle und damit im
  # Dump; explizit gesetzt haengt er nicht mehr am Woo-Default und kann die
  # Installationen bei einem Woo-Upgrade nicht auseinanderlaufen lassen —
  # dieselbe Begruendung wie bei HPOS oben.
  set_option woocommerce_store_pages_only 'yes'

  wp wc --user="$ADMIN_USER" tool run install_pages 2>/dev/null \
    || wp wc tool run install_pages --user="$ADMIN_USER" 2>/dev/null \
    || warn "install_pages meldete einen Fehler — die folgende Pruefung entscheidet"

  verify_shop_pages
}

# /cart/, /checkout/ und /my-account/ sind die URLs, wegen denen die woo-Phase
# ueberhaupt existiert. Fehlt eine davon, liefe das Skript sonst gruen durch und
# der Defekt fiele erst beim Auswerten auf — dann sind die Messreihen wertlos.
# Geprueft wird beides: dass die Seite veroeffentlicht existiert und dass
# WooCommerce auch auf sie zeigt (eine verwaiste Option genuegt nicht).
verify_shop_pages() {
  log "Shop-Seiten pruefen"
  local slugs="shop cart checkout my-account"
  local opts="woocommerce_shop_page_id woocommerce_cart_page_id woocommerce_checkout_page_id woocommerce_myaccount_page_id"
  local i=1 slug opt page_id opt_id
  for slug in $slugs; do
    opt="$(printf '%s' "$opts" | cut -d' ' -f$i)"
    i=$((i + 1))

    page_id="$(wp post list --post_type=page --post_status=publish \
                 --name="$slug" --format=ids 2>/dev/null | tr -d '[:space:]' || true)"
    [[ -n "$page_id" ]] || die \
      "WooCommerce-Seite '/$slug/' fehlt oder ist nicht veroeffentlicht.
     install_pages ist nicht durchgelaufen; ohne diese Seite misst die
     woo-Phase nicht, wofuer sie existiert."

    opt_id="$(wp option get "$opt" 2>/dev/null | tr -d '[:space:]' || true)"
    [[ "$opt_id" == "$page_id" ]] || die \
      "Option '$opt' zeigt auf '${opt_id:-<leer>}', die Seite '/$slug/' hat
     aber ID '$page_id'. WooCommerce wuerde die Seite nicht ausliefern."
  done
  ok "Shop-Seiten verifiziert: /shop/ /cart/ /checkout/ /my-account/"
}

seed_woocommerce() {
  log "Seed: $WOO_PRODUCTS Produkte, $WOO_ORDERS Bestellungen"
  push_fixture "$SEED_PHP_NAME"
  # Ein einziger Aufruf statt einer Schleife: die WooCommerce-CLI kennt bei
  # `product create` kein --date_created (der Seed waere nicht auf ein festes
  # Datum festzulegen), und pro Artikel ein eigener Aufruf hiesse 160
  # Container-Starts bzw. 160 SSH-Verbindungen.
  wp eval-file "$(remote_fixture_path "$SEED_PHP_NAME")" \
    "$WOO_PRODUCTS" "$WOO_ORDERS" "$SEED_DATE"
}

# WooCommerce fuehrt seine Erstinstallations-Kette nur an admin_init aus:
#   wp-content/plugins/woocommerce/includes/class-wc-install.php:395
#   add_action( 'admin_init', array( __CLASS__, 'newly_installed' ) );
# Weder ein Frontend-Aufruf noch WP-CLI loesen sie aus. Auf h1/h2/h4 lief sie
# trotzdem — aus einem Grund, der mit dem Shop nichts zu tun hat: dort schaltet
# harden_config WP-Cron ab, deshalb schiebt der ActionScheduler seine Queue ueber
# einen Loopback-POST auf wp-admin/admin-ajax.php an
# (?action=as_async_request_queue_runner, im Zugriffslog von h4 belegt), und
# admin-ajax.php feuert admin_init mit. Auf h3 lief in der blog-Phase WP-Cron
# (Standard des Anbieters; die wp-config.php ist fuer uns nicht schreibbar, der
# Schalter liegt im Panel und wurde am 28.09.2026 umgelegt), auf
# der lokalen Fixture scheitert der Loopback (siteurl ist localhost:8080, im
# Container lauscht dort nichts). Dort blieb die Kette aus. Ergebnis waren 23
# abweichende Zeilen im woo-Dump zwischen {h1,h2,h4} und {h3,Fixture}: fuenf
# zusaetzliche Optionen und neun mit abweichendem Wert.
#
# Klasse A — Ursache beseitigen statt Symptom normalisieren: die Kette gehoert zu
# jeder echten Installation, sie laeuft spaetestens beim ersten Admin-Besuch des
# Shopbetreibers. Sie wird deshalb auf allen Zielen einschliesslich Fixture
# explizit ausgefuehrt, und zwar direkt ueber WC_Install::newly_installed() und
# NICHT ueber do_action('admin_init'). Letzteres zoege jeden weiteren an
# admin_init haengenden Hook nach sich, und die sind pro Hoster verschieden — ein
# Ziel bringt eigene Plugins des Hosters mit. Der Aufbau waere damit
# nicht mehr vergleichbar, und der Testaufbau wuerde Hoster-Plugins ausfuehren,
# die im echten Betrieb erst ein Admin-Besuch startet.
#
# Das ist nicht kosmetisch: die Kette schaltet unter anderem
# woocommerce_feature_product_instance_caching_enabled ein. Steht dieses Caching
# nicht auf allen Zielen gleich, misst die Reihe das Caching statt die Hoster.
#
# Es sind ZWEI voneinander unabhaengige admin_init-Haken. Der zweite ist
#   src/Blocks/Installer.php:15  add_action( 'admin_init', array( $this, 'install' ) )
# er haengt NICHT an woocommerce_newly_installed und setzt
# wc_blocks_db_schema_version. Beim ersten Anlauf blieb genau diese eine Option
# aus — die Abbruchpruefung unten hat es gemeldet. Ein dritter solcher Haken
# wuerde sich genauso zeigen: als Abweichung der db_sha256 zwischen Fixture und
# den Zielen, auf denen admin_init tatsaechlich gelaufen ist.
#
# Idempotent: newly_installed() prueft selbst auf woocommerce_newly_installed ==
# 'yes' und setzt die Option danach auf 'no'; Installer::install() steigt bei
# erreichter Schema-Version aus (Installer.php:56). Ein zweiter Aufruf tut nichts.
run_wc_newly_installed() {
  log "WooCommerce-Erstinstallations-Kette ausfuehren (laeuft sonst nur an admin_init)"
  # stderr NICHT mitnehmen: der docker-Wrapper der Fixture schreibt seine
  # Container-Zeilen dorthin, die landeten sonst im Ergebnis. Fehler von wp eval
  # bleiben trotzdem sichtbar — sie gehen auf das Terminal, und pipefail laesst
  # den Lauf ueber den ERR-Trap auffliegen.
  local out
  out="$(wp eval '
    if ( ! class_exists( "WC_Install" ) ) { echo "KEIN_WC_INSTALL"; return; }
    WC_Install::newly_installed();
    if ( class_exists( Automattic\WooCommerce\Blocks\Installer::class ) ) {
      ( new Automattic\WooCommerce\Blocks\Installer() )->install();
    }
    echo "ausgefuehrt";
  ' | tr -d "[:space:]")"
  [[ "$out" == "ausgefuehrt" ]] \
    || die "WC_Install::newly_installed() nicht ausfuehrbar (Antwort: '$out')"
  verify_wc_newly_installed
}

# Abbruch statt Warnung: bleibt die Kette aus, weicht der Dump um 23 Zeilen ab
# und die Identitaetspruefung der Reihe waere wertlos. Geprueft werden das Flag
# und die fuenf Optionen, die ausschliesslich diese Kette schreibt und die die
# Normalisierung NICHT entfernt — ihre uebrigen Schreibvorgaenge fallen unter
# bestehende Ausschluesse (woocommerce_admin_*, woocommerce_email_improvements_*).
verify_wc_newly_installed() {
  local out flag missing
  out="$(wp eval '
    $want = array(
      "wc_blocks_db_schema_version",
      "woocommerce_analytics_scheduled_import",
      "woocommerce_back_in_stock_allow_signups",
      "woocommerce_hooked_blocks_version",
      "woocommerce_initial_installed_version",
    );
    $miss = array();
    foreach ( $want as $o ) { if ( false === get_option( $o, false ) ) { $miss[] = $o; } }
    echo get_option( "woocommerce_newly_installed", "?" ) . "|" . ( $miss ? implode( ",", $miss ) : "-" );
  ' 2>/dev/null | tr -d "[:space:]")"
  flag="${out%%|*}"
  missing="${out#*|}"
  [[ "$flag" == "no" ]] \
    || die "woocommerce_newly_installed ist '$flag' statt 'no' — die Erstinstallations-Kette
     ist nicht gelaufen. Der woo-Dump weicht damit um 23 Zeilen von den uebrigen
     Zielen ab, und zwar in einer messrelevanten Option
     (woocommerce_feature_product_instance_caching_enabled)."
  [[ "$missing" == "-" ]] \
    || die "Nach der Erstinstallations-Kette fehlen Optionen: $missing
     WC_Install::newly_installed() lief, hat aber nicht alles geschrieben —
     vermutlich haengt einer der Listener an einer Bedingung, die unter WP-CLI
     nicht gilt. Nicht weiterlaufen lassen: der Dump waere uneinheitlich."
  ok "Erstinstallations-Kette gelaufen (newly_installed=no, alle fuenf Optionen gesetzt)"
}

# Der WXR-Import liefert fuer Menue-Eintraege kein Datum, also setzt der
# Importer die aktuelle Uhrzeit — zwei Installationen unterscheiden sich damit
# in 70 Zeilen. Ebenso ist post_modified in einer Fixture ohne Aussage.
# Beides wird auf feste Werte gezogen, statt es spaeter in der Normalisierung
# zu verstecken: die Installationen sollen wirklich gleich sein, nicht nur
# gleich aussehen.
freeze_dates() {
  log "Provisionierungs-Zeitstempel festnageln"
  resolve_table_prefix
  local prefix="$TABLE_PREFIX"

  # Inhalte, die *waehrend* der Provisionierung entstehen, tragen die aktuelle
  # Uhrzeit und liefen zwischen zwei Installationen auseinander. Sie werden
  # bewusst per Typ und Slug benannt statt ueber "alles nach Startzeit":
  # die Theme Unit Test Data enthaelt einen absichtlich zukunftsdatierten Post
  # (2030), der eine Zeitgrenze mitgerissen haette.
  #   nav_menu_item          — der WXR-Import liefert fuer Menues kein Datum
  #   shop_order_placehold   — HPOS-Platzhalter je Bestellung
  #   shop/cart/...          — die von WooCommerce angelegten Shop-Seiten
  #   woocommerce-placeholder — Platzhalterbild aus der Woo-Aktivierung
  wp db query "
    UPDATE ${prefix}posts
       SET post_date = '$SEED_DATE', post_date_gmt = '$SEED_DATE'
     WHERE post_type IN ('nav_menu_item', 'shop_order_placehold', 'wp_navigation')
        OR post_name IN ('shop', 'cart', 'checkout', 'my-account', 'refund_returns')
        OR post_name LIKE 'woocommerce-placeholder%';
    UPDATE ${prefix}posts
       SET post_modified = post_date, post_modified_gmt = post_date_gmt;
  "

  if [[ "$PHASE" == "woo" ]]; then
    # Bestellnotizen ('Stock levels reduced ...') legt WooCommerce als
    # Kommentare mit aktueller Uhrzeit an.
    wp db query "
      UPDATE ${prefix}comments
         SET comment_date = '$SEED_DATE', comment_date_gmt = '$SEED_DATE'
       WHERE comment_type = 'order_note';
      UPDATE ${prefix}wc_orders
         SET date_updated_gmt = date_created_gmt
       WHERE date_created_gmt IS NOT NULL;
      UPDATE ${prefix}wc_order_operational_data
         SET date_paid_gmt      = '$SEED_DATE',
             date_completed_gmt = '$SEED_DATE'
       WHERE date_paid_gmt IS NOT NULL OR date_completed_gmt IS NOT NULL;
    "
  fi
}

# Der allererste Frontend-Request einer frischen Installation schreibt in die
# Datenbank: Block-Themes legen dabei ihren wp_navigation-Post an, WooCommerce
# setzt current_theme_supports_woocommerce. Gegen das Testziel nachgemessen —
# ein einziger GET aenderte die Checksumme von a6abc06a auf ce42ca6a, vier
# weitere Abrufe danach aenderten nichts mehr.
#
# Daraus folgten zwei Probleme, die dieselbe Ursache haben:
#   1. Identitaet: auf einem oeffentlich erreichbaren Ziel entscheidet der
#      Zufall, ob waehrend des Provisionierens ein Request eintrifft. Genau das
#      passierte hier — von drei Woo-Laeufen wichen zwei ab, weil einer einen
#      Loopback-Aufruf abbekam.
#   2. Messung: der erste Aufruf je URL zahlt diesen Schreibaufwand einmalig.
#      Wessen Messreihe zuerst laeuft, saehe langsamer aus.
# Beides faellt weg, wenn die Seiten einmal definiert aufgerufen werden. Die
# Liste steht als Datei unter config/ — Invariante 1: phasenspezifische
# URL-Listen sind Daten, kein Codepfad.
#
# Aufgerufen wird VOR freeze_dates, damit die dabei entstehenden Inhalte
# mit eingefroren werden.
# Leert den serverseitigen Page-Cache.
#
# Am h4-Konto nachgewiesen: nach der Neuprovisionierung lieferte LiteSpeed die
# Startseite weiter aus dem Cache — Titel der ALTEN Website, waehrend die
# Datenbank schon die neue trug. Der Warmlauf bekam ein 200 und lief ins Leere,
# WordPress renderte nie, und der wp_navigation-Post fehlte. Genau eine Zeile
# Unterschied im Dump, und eine Messung haette eine Website vermessen, die es
# nicht mehr gibt.
#
# Aufgerufen VOR `wp plugin deactivate --all`: danach ist LSCWP weg und mit ihm
# `wp litespeed-purge`.
PURGE_METHOD="keine"
purge_page_cache() {
  if wp plugin is-active litespeed-cache 2>/dev/null; then
    log "Page-Cache leeren (wp litespeed-purge all)"
    if wp litespeed-purge all >/dev/null 2>&1; then
      PURGE_METHOD="wp litespeed-purge all"
      return 0
    fi
  fi

  # Fallback: Cache-Verzeichnis leeren. Der Pfad kommt aus .env, nie
  # hartkodiert — er unterscheidet sich je Hoster und hat im Repo nichts zu
  # suchen (Invariante 5).
  if [[ -n "$PAGE_CACHE_DIR" ]]; then
    log "Page-Cache leeren (Verzeichnis aus .env)"
    if wp eval "\$d = '$PAGE_CACHE_DIR'; if (!is_dir(\$d)) { echo 'missing'; exit; } \$it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator(\$d, FilesystemIterator::SKIP_DOTS), RecursiveIteratorIterator::CHILD_FIRST); foreach (\$it as \$f) { \$f->isDir() ? @rmdir(\$f->getPathname()) : @unlink(\$f->getPathname()); } echo 'ok';" --skip-plugins --skip-themes >/dev/null 2>&1; then
      PURGE_METHOD="Verzeichnis aus TARGET_${TARGET_KEY}_PAGE_CACHE_DIR"
      return 0
    fi
  fi

  # Bei den Fremdhostern ist genau das zu erwarten: Varnish und plattformeigene
  # Caches lassen sich per WP-CLI womoeglich gar nicht leeren.
  # Kein Abbruch — verify_public_state faengt den Fall unabhaengig davon ab,
  # welcher Layer im Weg steht.
  PURGE_METHOD="keine"
  warn "Kein Page-Cache-Purge moeglich (weder LSCWP noch TARGET_${TARGET_KEY}_PAGE_CACHE_DIR)."
  warn "Steht ein Cache-Layer davor, faellt das in der Schlussverifikation auf."
}

# Belegt, dass WordPress die Antwort wirklich gerendert hat.
#
# Ein 200 genuegt nicht: es kommt auch aus dem Page-Cache. Geprueft wird
# deshalb zusaetzlich inhaltlich — steht der Site-Titel dieser Provisionierung
# in der Antwort? Der Header allein traegt bei den Fremdhostern nicht, weil
# Varnish und andere Layer eigene Header setzen oder gar keine.
RENDER_STATE=""
fetch_and_check_render() {
  local url="$1" tmp headers body code
  tmp="$(mktemp "${TMPDIR:-/tmp}/wpb-body.XXXXXX")"
  headers="$(curl -sSD - -o "$tmp" -m 30 "$url" 2>/dev/null | tr -d '\r' || true)"
  body="$(cat "$tmp" 2>/dev/null || true)"; rm -f "$tmp"
  code="$(printf '%s' "$headers" | grep -aiE '^HTTP/' | tail -1 | awk '{print $2}')"
  if [[ "$code" != "200" ]]; then
    RENDER_STATE="fehlerhaft: HTTP ${code:-keine Antwort}"; return 1
  fi
  # Bash-eigener Mustervergleich statt `printf | grep -q`. Grund, teuer
  # gelernt: `grep -q` beendet sich beim ersten Treffer, `printf` bekommt
  # SIGPIPE, und unter `set -o pipefail` ist der Status der Pipeline damit 141
  # — ein Treffer sah aus wie ein Fehlschlag. Bei 233 KB Body reproduzierbar,
  # bei kurzen Eingaben nicht: der schlimmste Fehlertyp, weil er erst unter
  # Last auftritt.
  # tr statt ${x,,}: das gibt es erst ab bash 4, macOS liefert 3.2. tr liest
  # die Eingabe vollstaendig und ist damit auch nicht SIGPIPE-anfaellig.
  local hdr_lc
  hdr_lc="$(printf '%s' "$headers" | tr 'A-Z' 'a-z')"
  if [[ "$hdr_lc" == *"x-litespeed-cache: hit"* || "$hdr_lc" == *"x-litespeed-cache:hit"* ]]; then
    RENDER_STATE="aus dem Cache: x-litespeed-cache hit"; return 1
  fi
  if [[ "$body" != *"$SITE_TITLE"* ]]; then
    # Den empfangenen Titel mitmelden: ohne ihn ist nicht zu unterscheiden, ob
    # ein Cache alten Inhalt liefert oder die Antwort ganz anders aussieht.
      # Kein Pipe: JEDER frueh beendende Konsument bricht hier. `head -1` tut es,
    # `grep -m1` genauso — beide steigen nach dem ersten Treffer aus, der
    # printf mit 240 KB bekommt SIGPIPE, und unter pipefail ist die Pipeline
    # damit fehlgeschlagen. Bash-eigener Mustervergleich kommt ohne Subprozess
    # aus und kann das nicht.
    local got="" re='<title>([^<]*)</title>'
    [[ "$body" =~ $re ]] && got="${BASH_REMATCH[1]}"
    RENDER_STATE="aus dem Cache: Site-Titel '$SITE_TITLE' fehlt (empfangen: '${got:-kein <title>}', ${#body} Byte)"
    return 1
  fi
  RENDER_STATE="gerendert"; return 0
}

warmup() {
  local list="$REPO_ROOT/config/warmup-urls.$PHASE"
  [[ -f "$list" ]] || die "Aufwaerm-Liste fehlt: config/warmup-urls.$PHASE"
  command -v curl >/dev/null 2>&1 || die "curl nicht gefunden — fuer das Aufwaermen noetig"

  # Im Trockenlauf wird nur aufgelistet. Der Aufruf ist hier kein Nebeneffekt,
  # sondern der Zweck: der erste Frontend-Request schreibt in die Datenbank
  # (Block-Themes legen ihren wp_navigation-Post an). Ein --dry-run wuerde das
  # Ziel damit tatsaechlich veraendern.
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "Aufwaermen (dry-run: nur Auflistung, keine Requests)"
    local p2
    while IFS= read -r p2 || [[ -n "$p2" ]]; do
      [[ -z "$p2" || "$p2" == \#* ]] && continue
      printf '    [dry-run] GET %s%s\n' "$TARGET_URL" "$p2" >&2
    done < "$list"
    return 0
  fi

  log "Aufwaermen (erster Seitenaufruf je URL)"
  local path code
  while IFS= read -r path || [[ -n "$path" ]]; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    # Ein 200 belegt nicht, dass WordPress gerendert hat — es kommt auch aus
    # dem Page-Cache. Bei erkanntem Treffer wird einmal gepurgt und wiederholt;
    # klappt es dann nicht, ist Abbruch die einzige ehrliche Reaktion: ein
    # Warmlauf ins Leere hinterlaesst eine Installation, die von den anderen
    # abweicht, ohne dass es der Checksumme anzusehen waere, woran es lag.
    if ! fetch_and_check_render "$TARGET_URL$path"; then
      warn "Aufwaermen von '$path': $RENDER_STATE — Page-Cache leeren und einmal wiederholen"
      purge_page_cache
      fetch_and_check_render "$TARGET_URL$path" || die \
        "Aufwaermen von '$TARGET_URL$path' erreicht WordPress nicht: $RENDER_STATE
     Ein Page-Cache liefert weiterhin alten Inhalt aus. Ohne echten Warmlauf
     weicht diese Installation von den anderen ab, und eine Messung dagegen
     bewertet eine Website, die es so nicht mehr gibt."
    fi
    printf '    %-16s %s\n' "$path" "$RENDER_STATE" >&2
  done < "$list"
}

# Stellt sicher, dass der WordPress-Rewrite-Block wirklich in der .htaccess
# steht.
#
# Am h4-Konto aufgedeckt: `wp rewrite flush --hard` schreibt die Regeln nicht,
# wenn WordPress `got_mod_rewrite()` als falsch bewertet — unter LiteSpeed der
# Normalfall. WP-CLI quittiert das mit der leicht zu ueberlesenden Warnung
# "Regenerating a .htaccess file requires special configuration".
# permalink_structure stand korrekt in der Datenbank, die .htaccess enthielt
# aber nur die LiteSpeed-Bloecke, und drei von fuenf Mess-URLs lieferten 404 —
# bei exakt uebereinstimmender db_sha256. Inhaltsgleichheit und Auslieferbarkeit
# sind zwei verschiedene Dinge.
#
# insert_with_markers() haengt den Block an und laesst vorhandene Bloecke
# stehen; die LiteSpeed-Abschnitte werden nicht ueberschrieben.
HTACCESS_SOURCE="unbekannt"
htaccess_has_wp_block() {
  local out
  out="$(wp eval 'require_once ABSPATH . "wp-admin/includes/misc.php"; $f = get_home_path() . ".htaccess"; $c = @file_get_contents($f); echo (is_string($c) && strpos($c, "# BEGIN WordPress") !== false) ? "present" : "missing";' 2>/dev/null | tr -d "[:space:]" || true)"
  [[ "$out" == "present" ]]
}

ensure_rewrite_rules() {
  [[ "$DRY_RUN" -eq 1 ]] && { HTACCESS_SOURCE="dry-run"; return 0; }

  if htaccess_has_wp_block; then
    HTACCESS_SOURCE="flush"
    ok "Rewrite-Block steht in der .htaccess (vom Flush)"
    return 0
  fi

  warn "Kein WordPress-Rewrite-Block in der .htaccess — wird selbst geschrieben"
  wp eval 'require_once ABSPATH . "wp-admin/includes/misc.php"; global $wp_rewrite; $f = get_home_path() . ".htaccess"; $rules = explode("\n", $wp_rewrite->mod_rewrite_rules()); echo insert_with_markers($f, "WordPress", $rules) ? "written" : "failed";' >/dev/null 2>&1 || true

  if htaccess_has_wp_block; then
    HTACCESS_SOURCE="fallback"
    ok "Rewrite-Block per Fallback geschrieben"
    return 0
  fi

  HTACCESS_SOURCE="fehlt"
  die "Der WordPress-Rewrite-Block laesst sich nicht in die .htaccess schreiben.
     Ohne ihn liefern alle Permalinks 404, waehrend die Startseite und die
     db_sha256 unauffaellig bleiben — eine Messung wuerde drei von fuenf URLs
     als Fehlerzeilen erfassen."
}

# Setzt das Admin-Passwort ueber STDIN statt ueber argv.
#
# `wp user update <user> --prompt=user_pass` liest den Wert des Feldes von der
# Standardeingabe, nicht aus der Kommandozeile — damit taucht das Passwort in
# keiner Prozessliste auf. Der Wert wird per printf durch die Pipe gereicht;
# run_cmd fuehrt das Kommando mit unveraendertem STDIN aus, und sowohl der
# docker- als auch der ssh-Wrapper reichen STDIN durch (ssh ohne -n/-t, docker
# compose run -T). Kein Sonderfall pro Zielart.
#
# Die run_cmd-Maskierung bleibt als zweiter Schutz bestehen, falls doch einmal
# ein Wert in einer Ausgabe landet.
set_admin_password() {
  log "Admin-Passwort setzen (ueber STDIN, nicht ueber die Kommandozeile)"
  printf '%s' "$ADMIN_PASSWORD" | wp user update "$ADMIN_USER" --prompt=user_pass >/dev/null

  # `core install` ohne --admin_password vergibt ein Zufallspasswort und setzt
  # dabei die usermeta `default_password_nag` (die Aufforderung, das generierte
  # Passwort zu aendern). Der fruehere Weg mit gesetztem Passwort legte sie nie
  # an. Ohne diese Zeile enthielte der Dump eine zusaetzliche usermeta-Zeile und
  # die db_sha256 waeche ab — belegt: mit Loeschen d3db4555, ohne 9533e277.
  # Entfernen macht die Installation wieder byte-identisch zum alten Weg, statt
  # den Unterschied nur aus dem Dump zu filtern.
  wp user meta delete "$ADMIN_USER" default_password_nag >/dev/null 2>&1 || true
}

# Baut die WooCommerce-Analytics-Lookup-Tabellen (wc_order_product_lookup,
# wc_order_stats, wc_customer_lookup) synchron und vollstaendig aus den
# Bestellungen auf — nur woo.
#
# Warum ueberhaupt: diese Tabellen sind abgeleitete Analytics, die WooCommerce
# sonst ASYNCHRON ueber den Action Scheduler fuellt (Hook
# wc-admin_process_pending_orders_batch), angestossen erst durch einen
# wc-admin-Request. Ob das vor dem Dump lief, war ein Rennen: mal 0 Zeilen
# (haeufig), mal Teilmengen, mal voll — drei bis fuenf wiederkehrende
# Checksummen. Der Mac traf zufaellig immer den leeren Zustand, die VM nicht.
#
# Klasse-A-Fix analog zum wp_navigation-Warmlauf: den Zustand WIRKLICH
# herstellen (voll synchronisiert), nicht filtern. Der volle Zustand ist
# deterministisch — date_created/date_last_active tragen die eingefrorene
# Bestellzeit, keinen Sync-Zeitstempel (ueber 4 Laeufe auf Mac und VM belegt,
# 200/200/1) — und idempotent (zweiter Aufruf aendert nichts).
#
# OrdersScheduler::import() ist genau der Aufruf, den der asynchrone Batch je
# Bestellung ausfuehrt; hier synchron ueber alle Bestellungen gezogen. Laeuft
# NACH freeze_dates, damit die Lookups die eingefrorenen Datumswerte sehen.
sync_wc_analytics() {
  [[ "$PHASE" == "woo" ]] || return 0
  log "WooCommerce-Analytics synchron aufbauen (Lookup-Tabellen aus den Bestellungen)"
  wp eval '$c="Automattic\WooCommerce\Internal\Admin\Schedulers\OrdersScheduler"; foreach(wc_get_orders(["limit"=>-1,"return"=>"ids","status"=>"any","orderby"=>"ID","order"=>"ASC"]) as $id){$c::import($id);}'
}

finalize() {
  log "Caches leeren, Permalinks neu schreiben"
  wp rewrite flush --hard
  ensure_rewrite_rules
  wp transient delete --all 2>/dev/null || true
  wp cache flush 2>/dev/null || true
}

# Belegt, dass die OEFFENTLICH ausgelieferte Seite dem provisionierten Zustand
# entspricht. Das ist der eigentliche Schutz: er greift unabhaengig davon,
# welcher Cache-Layer beim jeweiligen Hoster im Weg steht — LiteSpeed, Varnish
# oder ein plattformeigener Cache. Verglichen wird der Titel der
# ausgelieferten Seite mit blogname aus der Datenbank.
# Alle installierten Sprachpakete ausser en_US entfernen (Core, Plugins, Themes).
remove_language_packs() {
  local l
  for l in $(wp language core list --status=installed --field=language 2>/dev/null || true); do
    [[ "$l" == "en_US" || -z "$l" ]] && continue
    log "Sprachpaket (Core) entfernen: $l"
    wp language core uninstall "$l" >/dev/null 2>&1 \
      || warn "Sprachpaket '$l' (Core) liess sich nicht entfernen"
  done
  # Plugin-/Theme-Sprachpakete: nicht jede WP-CLI-Fassung kennt die Subcommands,
  # deshalb tolerant — der Kern oben ist der entscheidende Teil.
  local scope
  for scope in plugin theme; do
    for l in $(wp language "$scope" list --all --status=installed --field=language 2>/dev/null | sort -u || true); do
      [[ "$l" == "en_US" || -z "$l" ]] && continue
      log "Sprachpaket ($scope) entfernen: $l"
      wp language "$scope" uninstall --all "$l" >/dev/null 2>&1 || true
    done
  done

  # Verwaiste Uebersetzungsdateien direkt entfernen. `wp language ... uninstall`
  # findet sie nicht: auf h1 lagen Dateien fuer twentytwentythree,
  # twentytwentyfour und akismet — Themes und Plugins, die die Provisionierung
  # laengst entfernt hat, weshalb `language theme list --status=installed` eine
  # leere Liste liefert und nichts zu deinstallieren findet.
  #
  # Geloescht wird ausschliesslich unterhalb von WP_LANG_DIR und nur, was
  # eindeutig eine Uebersetzungsdatei ist (.mo, .po, .l10n.php, .json) und
  # nicht en_US im Namen traegt.
  wp eval '
    $d = WP_LANG_DIR;
    if ( ! is_dir( $d ) ) { echo 0; return; }
    $n = 0;
    $it = new RecursiveIteratorIterator( new RecursiveDirectoryIterator( $d, FilesystemIterator::SKIP_DOTS ) );
    foreach ( $it as $f ) {
      if ( ! $f->isFile() ) { continue; }
      $name = $f->getFilename();
      if ( strpos( $name, "en_US" ) !== false ) { continue; }
      if ( ! preg_match( "/\\.(mo|po|json)$|\\.l10n\\.php$/", $name ) ) { continue; }
      if ( @unlink( $f->getPathname() ) ) { $n++; }
    }
    echo $n;
  ' >/dev/null 2>&1 || warn "Aufraeumen verwaister Sprachdateien fehlgeschlagen"

  # Gegenprobe auf Dateiebene. Bewusst nur eine Warnung und kein Abbruch —
  # diese Dateien stehen nicht im Dump und gefaehrden die Identitaet der
  # Installationen nicht, wohl aber die Darstellung.
  local left
  left="$(wp eval '
    $d = WP_LANG_DIR; $n = 0;
    if ( is_dir( $d ) ) {
      $it = new RecursiveIteratorIterator( new RecursiveDirectoryIterator( $d, FilesystemIterator::SKIP_DOTS ) );
      foreach ( $it as $f ) { if ( $f->isFile() && strpos( $f->getFilename(), "en_US" ) === false ) { $n++; } }
    }
    echo $n;
  ' 2>/dev/null | tr -d '"'"'[:space:]'"'"' || true)"
  if [[ -n "$left" && "$left" != "0" ]]; then
    warn "Es liegen noch $left fremdsprachige Dateien unter wp-content/languages — Darstellung kann abweichen"
  else
    ok "Keine fremdsprachigen Sprachdateien mehr vorhanden"
  fi
}

# Harte Sprachpruefung. Fehlschlag = Abbruch.
verify_locale() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '    [dry-run] Sprachpruefung (nicht ausgefuehrt)\n' >&2
    return 0
  fi
  log "Verifikation: Sprache"
  local loc pkg cat
  loc="$(wp eval 'echo get_locale();' 2>/dev/null | tr -d '[:space:]' || true)"
  pkg="$(wp core version --extra 2>/dev/null \
           | awk -F': *' '/^Package language/{print $2}' | tr -d '[:space:]' || true)"
  cat="$(wp term get category 1 --field=name 2>/dev/null || true)"

  [[ "$loc" == "en_US" ]] || die \
    "get_locale() liefert '${loc:-<leer>}', erwartet 'en_US'.
     Der Hoster stellt die Sprache um. Die Default-Kategorie und alle
     Term-Slugs haengen daran — der Dump wiche um Tausende Zeilen ab, ohne
     dass am Inhalt etwas anders waere."
  [[ -z "$pkg" || "$pkg" == "en_US" ]] || die \
    "Der installierte Core ist ein lokalisiertes Paket ('$pkg').
     \$wp_local_package in wp-includes/version.php setzt die Sprache, auch wenn
     die Option WPLANG en_US sagt. Der Neu-Download auf en_US ist nicht
     durchgekommen — vermutlich ein read-only Core beim Hoster."
  [[ "$cat" == "Uncategorized" ]] || die \
    "Die Default-Kategorie heisst '${cat:-<leer>}', erwartet 'Uncategorized'.
     Ein anderer Name bedeutet einen anderen Slug und verschiebt saemtliche
     Term-IDs."
  ok "Sprache en_US, Paket en_US, Default-Kategorie 'Uncategorized'"
}

PUBLIC_STATE=""
verify_public_state() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '    [dry-run] GET %s/ (Titelabgleich, nicht gesendet)\n' "$TARGET_URL" >&2
    return 0
  fi
  log "Verifikation: liefert die oeffentliche Seite den provisionierten Stand?"
  local blogname body title
  blogname="$(wp option get blogname 2>/dev/null | tr -d '\r' || true)"
  [[ -n "$blogname" ]] || die "blogname nicht auslesbar — Verifikation nicht moeglich"

  body="$(curl -sS -m 30 "$TARGET_URL/" 2>/dev/null || true)"
  # Bash-eigener Mustervergleich, kein Pipe — siehe fetch_and_check_render.
  local re='<title>([^<]*)</title>'
  title=""
  [[ "$body" =~ $re ]] && title="${BASH_REMATCH[1]}"

  if [[ "$title" == *"$blogname"* ]]; then
    PUBLIC_STATE="ok: '$title'"
    ok "Ausgelieferter Titel enthaelt blogname ('$blogname')"
    return 0
  fi
  PUBLIC_STATE="ABWEICHUNG: ausgeliefert '$title', erwartet '$blogname'"
  die "Die oeffentlich ausgelieferte Seite entspricht nicht dem provisionierten Stand.
     ausgeliefert: '$title'
     erwartet:     enthaelt blogname '$blogname'
     Ein Cache-Layer liefert noch alten Inhalt aus. Jede Messung dagegen waere
     wertlos: sie ergaebe schnelle Werte fuer eine Website, die es nicht mehr
     gibt. Purge-Methode dieses Laufs: $PURGE_METHOD"
}

# --- Inhaltsverifikation der Store-URLs (nur Phase woo) ----------------------
# HTTP 200 belegt nicht, dass die Seite den erwarteten Inhalt liefert. Im
# Coming-Soon-Modus liefert WooCommerce eine Platzhalterseite mit Status 200
# und korrektem <title> — verify_public_state greift dort nicht, weil der
# Titel stimmt. Die woo-Messreihe vom 20.09.2026 lief genau so durch: elf
# URLs, vier Ziele, alle gruen, gemessen wurde der Platzhalter.
#
# Geprueft wird deshalb der ausgelieferte Inhalt:
#   /shop/                     fuehrt mindestens ein Seed-Produkt
#   /product-category/<slug>/  fuehrt mindestens ein Seed-Produkt der Kategorie
#   /product/<slug>/           nennt die SKU genau dieses Produkts
#   alle Mess-URLs             tragen die Coming-Soon-Kennung NICHT
#
# /cart/ und /checkout/ sind Block-Seiten: ihre Inhalte holt JavaScript aus der
# Store API, die HTML-Huelle traegt keine Produktdaten. Dort wird nur die
# Coming-Soon-Kennung ausgeschlossen. Dass der Warenkorb beim Messen wirklich
# zwei Positionen fuehrt, prueft wpb_fill_cart in lib/common.sh ueber die
# Store API und bricht sonst ab.
#
# Die Erwartungswerte kommen aus der Datenbank und die Pfade aus
# config/urls-woo.txt — nicht hart kodiert. Damit prueft die Verifikation
# immer genau die URLs, die auch gemessen werden, und bleibt gueltig, wenn
# sich der Seed aendert.
readonly COMING_SOON_MARKER='woo-coming-soon-page'

verify_store_content() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '    [dry-run] Inhaltsverifikation der Store-URLs (nicht gesendet)\n' >&2
    return 0
  fi
  log "Verifikation: liefern die Store-URLs echte Produkte?"

  local urls_file="$REPO_ROOT/config/urls-woo.txt"
  [[ -r "$urls_file" ]] || die "Mess-URL-Liste '$urls_file' nicht lesbar —
     ohne sie laesst sich nicht pruefen, was tatsaechlich gemessen wird."

  # Globale Parallel-Arrays statt Namerefs oder assoziativer Arrays: beides
  # gibt es erst ab bash 4.3 bzw. 4, macOS liefert 3.2 (siehe tr-Hinweis oben).
  WSC_KEYS=(); WSC_PATHS=(); WSC_BODIES=()
  local key path rest
  while read -r key path rest; do
    [[ -z "${key:-}" || "$key" == \#* ]] && continue
    WSC_KEYS+=("$key"); WSC_PATHS+=("$path")
  done < "$urls_file"
  [[ "${#WSC_KEYS[@]}" -gt 0 ]] || die "Keine Mess-URLs in '$urls_file' gefunden."

  local i n="${#WSC_KEYS[@]}" body
  # 1) Coming-Soon-Kennung darf auf KEINER Mess-URL vorkommen.
  for ((i = 0; i < n; i++)); do
    body="$(curl -sSL -m 30 "${TARGET_URL}${WSC_PATHS[$i]}" 2>/dev/null || true)"
    WSC_BODIES+=("$body")
    if [[ "$body" == *"$COMING_SOON_MARKER"* ]]; then
      die "Coming-Soon-Platzhalter auf '${WSC_PATHS[$i]}' (Mess-URL '${WSC_KEYS[$i]}').
     WooCommerce liefert dort eine Platzhalterseite statt des Shops — mit
     Status 200, weshalb eine reine Statuspruefung das nicht bemerkt.
     Erwartet: woocommerce_coming_soon=no. Jede Messung dagegen waere wertlos."
    fi
  done

  # 2) Erwartungswerte aus der Datenbank ziehen.
  local prod_path prod_slug prod_sku cat_path cat_slug
  prod_path="$(wsc_path_for product)"
  cat_path="$(wsc_path_for product_cat)"
  [[ -n "$prod_path" && -n "$cat_path" ]] || die \
    "Mess-URLs 'product' und/oder 'product_cat' fehlen in '$urls_file'."
  prod_slug="${prod_path%/}"; prod_slug="${prod_slug##*/}"
  cat_slug="${cat_path%/}";   cat_slug="${cat_slug##*/}"
  # Die Slugs werden unten in PHP-Code eingesetzt. Vorher hart auf das
  # Slug-Alphabet festnageln: damit kann kein Zeichen aus der URL-Liste den
  # String verlassen. (Kein Durchreichen als wp-eval-Argument — ob die in
  # $args oder $argv landen, unterscheidet sich zwischen eval und eval-file.)
  local sre='^[a-z0-9-]+$'
  [[ "$prod_slug" =~ $sre ]] || die "Produkt-Slug '$prod_slug' aus '$prod_path' ist kein gueltiger Slug."
  [[ "$cat_slug"  =~ $sre ]] || die "Kategorie-Slug '$cat_slug' aus '$cat_path' ist kein gueltiger Slug."

  prod_sku="$(wp eval '
    $p = get_page_by_path( "'"$prod_slug"'", OBJECT, "product" );
    if ( ! $p ) { exit( 3 ); }
    $o = wc_get_product( $p->ID );
    echo $o ? (string) $o->get_sku() : "";
  ' 2>/dev/null | tr -d '[:space:]' || true)"
  [[ -n "$prod_sku" ]] || die \
    "Produkt '$prod_slug' (Mess-URL '$prod_path') existiert nicht oder hat keine SKU.
     Der Seed und die Mess-URL-Liste passen nicht zusammen."

  # 3) Produktseite muss die SKU genau dieses Produkts nennen.
  body="$(wsc_body_for product)"
  [[ "$body" == *"$prod_sku"* ]] || die \
    "Produktseite '$prod_path' nennt die SKU '$prod_sku' nicht.
     Ausgeliefert wurden ${#body} Zeichen. Die Seite antwortet, zeigt aber
     nicht das Produkt, das gemessen werden soll."

  # 4) /shop/ und die Kategorieseite muessen mindestens ein Seed-Produkt fuehren.
  local names_shop names_cat
  names_shop="$(wp eval '
    foreach ( wc_get_products( array( "limit" => 200, "status" => "publish" ) ) as $p ) {
      echo $p->get_name(), "\n";
    }
  ' 2>/dev/null || true)"
  names_cat="$(wp eval '
    foreach ( wc_get_products( array( "limit" => 200, "status" => "publish",
                                      "category" => array( "'"$cat_slug"'" ) ) ) as $p ) {
      echo $p->get_name(), "\n";
    }
  ' 2>/dev/null || true)"
  [[ -n "$names_shop" ]] || die "Keine veroeffentlichten Produkte in der Datenbank."
  [[ -n "$names_cat" ]] || die \
    "Keine veroeffentlichten Produkte in Kategorie '$cat_slug' (Mess-URL '$cat_path')."

  wsc_assert_any_name shop        "$(wsc_body_for shop)"        "$names_shop"
  wsc_assert_any_name product_cat "$(wsc_body_for product_cat)" "$names_cat"

  ok "Store-URLs liefern echte Produkte (SKU '$prod_sku'), keine Coming-Soon-Kennung"
}

# Pfad bzw. Body zu einem Mess-URL-Schluessel, gelesen aus den von
# verify_store_content gefuellten Parallel-Arrays.
wsc_path_for() {
  local want="$1" j
  for ((j = 0; j < ${#WSC_KEYS[@]}; j++)); do
    [[ "${WSC_KEYS[$j]}" == "$want" ]] && { printf '%s' "${WSC_PATHS[$j]}"; return 0; }
  done
  return 0
}
wsc_body_for() {
  local want="$1" j
  for ((j = 0; j < ${#WSC_KEYS[@]}; j++)); do
    [[ "${WSC_KEYS[$j]}" == "$want" ]] && { printf '%s' "${WSC_BODIES[$j]}"; return 0; }
  done
  return 0
}
wsc_assert_any_name() {
  local what="$1" body="$2" names="$3" name count
  while IFS= read -r name; do
    [[ -z "$name" ]] && continue
    [[ "$body" == *"$name"* ]] && return 0
  done <<< "$names"
  count="$(printf '%s\n' "$names" | grep -c . || true)"
  die "Seite '$what' fuehrt kein einziges Seed-Produkt.
     Ausgeliefert wurden ${#body} Zeichen, geprueft gegen $count Produktnamen
     aus der Datenbank. Die Seite antwortet, zeigt aber keinen Shop."
}

# --- Checksumme -------------------------------------------------------------
# Ein roher Dump unterscheidet sich zwischen Installationen auch bei
# identischem Inhalt (Dump-Datum, AUTO_INCREMENT, Hostnamen, Transients,
# Session-Tokens, Passwort-Hashes). Diese Filterliste ist Teil der Messmethode:
# aendert sie sich, sind alte Checksummen nicht mehr vergleichbar.
#
# Alle Muster beziehen das Tabellen-Praefix aus TABLE_PREFIX statt es hart als
# 'wp_' zu setzen: Panel-Installer der Hoster vergeben oft zufaellige Praefixe
# (wp_a1b2c3_). Mit hart kodiertem 'wp_' griffe dann kein einziger Filter mehr,
# der Dump kaeme ungefiltert durch und die Checksumme waere wertlos — ohne dass
# das irgendwo auffiele.
#
# resolve_table_prefix stellt sicher, dass TABLE_PREFIX nur [A-Za-z0-9_]
# enthaelt; damit kann das Praefix kein Muster aufbrechen. In den
# perl-Ausdruecken steht es zusaetzlich in \Q...\E.
normalize_dump() {
  local p="$TABLE_PREFIX"
  [[ -n "$p" ]] || die "normalize_dump ohne aufgeloestes Tabellen-Praefix aufgerufen"

  # Praefixtragende Schluessel in option_name und usermeta.meta_key. WordPress
  # bildet sie als $wpdb->prefix . "name", sie heissen also auf jedem Host
  # anders und muessen auf __PREFIX__<rest> gezogen werden. Frueher stand hier
  # eine feste Liste aus capabilities|user_level|user_roles. Die war zu kurz:
  # ein Dashboard-Aufruf legt <praefix>dashboard_quick_press_last_post_id an,
  # und der blieb stehen.
  #
  # usermeta wird generell behandelt. Belegt auf h4: dort gibt es NULL
  # meta_keys, die mit wp_ beginnen, ohne Praefix zu sein — die Regel kann dort
  # also nichts Falsches treffen.
  #
  # option_name geht NICHT generell, sobald das Praefix wp_ ist. WordPress
  # selbst kennt Optionen, die mit wp_ beginnen und kein Praefix tragen; auf h4
  # sind es fuenf: wp_attachment_pages_enabled,
  # wp_calendar_block_has_published_posts, wp_force_deactivated_plugins,
  # wp_notes_notify, wp_page_for_privacy_policy. Auf einer Installation mit
  # Praefix wp_ (Fixture und h2) sind sie von einem echten Praefixschluessel
  # nicht zu unterscheiden. Eine generelle Regel wuerde sie dort zu
  # __PREFIX__page_for_privacy_policy ziehen, auf h1/h3/h4 aber nicht — die
  # Installationen waeren danach dauerhaft verschieden, und zwar durch die
  # Normalisierung selbst.
  #
  # Deshalb: bei Praefix wp_ bleibt es bei der festen Liste, sonst gilt die
  # generelle Regel. Beides erzeugt fuer die echten Praefixschluessel dieselbe
  # Ausgabe. Taucht auf einem wp_-Host ein weiterer Praefixschluessel auf, faellt
  # das im Vier-Wege-Abgleich auf, und auf den anderen Zielen schlaegt vorher
  # assert_no_raw_prefix_left an. Sauber zu loesen waere das nur dadurch, dass
  # keine Installation mehr wp_ als Praefix benutzt.
  local opt_prefix_rule
  if [[ "$p" == "wp_" ]]; then
    opt_prefix_rule='s/\x27\Q$ENV{WPB_PREFIX}\E(capabilities|user_level|user_roles)\x27/\x27__PREFIX__${1}\x27/g'
  else
    opt_prefix_rule='s/(`__PREFIX__options` \([^)]*\) VALUES \(__ID__,\x27)\Q$ENV{WPB_PREFIX}\E/${1}__PREFIX__/'
  fi

  # 1) Tabellen, die reine Laufzeit-Nebenwirkungen enthalten
  grep -avE "INSERT INTO \`${p}(actionscheduler_[a-z_]+|wc_admin_note[a-z_]*|woocommerce_sessions|wc_download_log|wc_rate_limits|wc_webhooks)\`" \
  | grep -avE "INSERT INTO \`${p}usermeta\` \([^)]*\) VALUES \([0-9]+,[0-9]+,'(session_tokens|${p}user_level|[a-z_]*dismissed[a-z_]*|wc_last_active|_woocommerce_tracks_anon_id)'" \
  | \
  # 2) volatile Options
  #
  # jetpack_options: der Jetpack-Autoloader, den WooCommerce mitbringt,
  # schreibt dort einen Unix-Zeitstempel (last_heartbeat). Auf der Fixture
  # taucht die Option nie auf, weil der Container keine ausgehenden
  # Verbindungen hat — auf den vier echten Zielen haette jedes einen anderen
  # Wert, und die Identitaetspruefung der Woo-Phase koennte zwischen ihnen nie
  # bestehen. Ein Fehler, den nur ein echtes Ziel zeigen konnte.
  #
  # woocommerce_(un)force_ssl_checkout: WooCommerce schreibt beide nur, wenn
  # die Site NICHT ueber HTTPS laeuft. Das ist aus dem URL-Schema abgeleitet,
  # nicht aus dem Inhalt — dieselbe Klasse wie siteurl und home.
  #
  # as_[a-z_]*: ActionScheduler-eigener Options-Namespace (zweiter neben
  # action_scheduler[a-z_]* weiter unten). Laufzeit-Bookkeeping, das je nach
  # Umgebung gesetzt wird — auf h3 (MySQL 8.0) steht as_has_wp_comment_logs='no'
  # (Cache des einmaligen Legacy-Comment-Log-Probes), auf der Fixture gar nicht.
  # Inhaltsneutral, gleiche Klasse wie die schon ausgeschlossenen AS-Optionen.
  # Namespace-Form wie action_scheduler[a-z_]*; as_ ist in WP kein Kern- oder
  # Fremdplugin-Praefix.
  #
  # action_scheduler_lock_[a-z0-9_-]*: Laufzeit-Locks des ActionSchedulers.
  # Ihr Wert ist ein uniqid plus Unix-Zeitstempel
  # ('6ab00b1b44e888.13346174|1789922135') und damit bei jedem Lauf anders.
  # Die bestehende Regel action_scheduler[a-z_]* griff hier nicht: der
  # Schluessel heisst action_scheduler_lock_async-request-runner und die
  # Zeichenklasse bricht am Bindestrich ab. Aufgefallen ist das erst, als die
  # Store-Seiten nach dem Coming-Soon-Fix echte WooCommerce-Seiten wurden und
  # verify_store_content elf URLs abruft — davor stiess nichts den
  # Async-Runner an, und der Lock entstand nie.
  # BEWUSST eng: die deterministischen AS-Schluessel bleiben im Hash, auch die
  # beiden, die dem Filter ebenfalls entkommen (action_scheduler/migration_hook
  # und action-scheduler-migration). Sie tragen echten Installationszustand.
  grep -avE "INSERT INTO \`${p}options\` \([^)]*\) VALUES \([0-9]+,'(as_[a-z_]*|siteurl|home|cron|recently_edited|db_upgraded|can_compress_scripts|auto_updater\.lock|auto_core_update[a-z_]*|_site_transient_[^']*|_transient_[^']*|action_scheduler_lock_[a-z0-9_-]*|action_scheduler[a-z_]*|woocommerce_(store_id|inbox_variant_assignment|meta_box_errors|admin_[a-z_]*|onboarding_[a-z_]*|task_list[a-z_]*|remote_variant[a-z_]*)|wc_[a-z_]*(_hash|_version_[a-z_]*)|wp_calendar_block_has_published_posts|finished_updating_comment_type|fresh_site|recently_activated|admin_email_lifespan|_wp_session_[^']*|schema-ActionScheduler_[A-Za-z]+|woocommerce_email_improvements_[a-z_]*|woocommerce_maxmind_geolocation_settings|recovery_keys|jetpack_options|woocommerce_force_ssl_checkout|woocommerce_unforce_ssl_checkout)'" \
  | \
  # 3) Kommentare, Dump-Datum, Session-Variablen des Dumps
  `# Der Dump-Client schreibt je nach Version eigene Praeambel- und` \
  `# Transaktionsanweisungen (mariadb-dump 11.4 etwa SET @OLD_AUTOCOMMIT,` \
  `# COMMIT und /*M!...*/-Bloecke, andere Versionen nicht). Bliebe das drin,` \
  `# haetten zwei Hoster schon wegen unterschiedlicher mysqldump-Versionen` \
  `# verschiedene Checksummen.` \
  grep -avE '^(--|/\*!|/\*M!|SET @OLD_|SET AUTOCOMMIT|SET @@|START TRANSACTION;|COMMIT;|$)' \
  | \
  # 4) host- und laufabhaengige Werte vereinheitlichen
  perl -pe 's/ AUTO_INCREMENT=\d+//g' \
  `# MySQL 8.0 rendert CREATE-TABLE anders als MariaDB. Drei engine-uniforme` \
  `# Angleichungen, zielgenau NUR auf Spaltendefinitionen (fuehrender` \
  `# Whitespace + Backtick, als \x60 geschrieben, damit die Shell keine` \
  `# Kommandosubstitution sieht); INSERT-Datenzeilen bleiben unberuehrt.` \
  `# #1 Integer-Display-Widths: MySQL 8.0 entfernt sie (bigint(20) -> bigint),` \
  `# MariaDB behaelt sie. NUR Integer-Typen, damit varchar(20)/decimal(10,2)` \
  `# unberuehrt bleiben (dort ist die Breite bedeutungstragend).` \
  | perl -pe 's/\b(bigint|int|smallint|tinyint|mediumint)\(\d+\)/$1/g if /^\s+\x60/' \
  `# #2 Per-Spalten-COLLATE: MySQL 8.0 schreibt sie je Spalte aus, MariaDB` \
  `# erbt die Tabellen-Default-Collation (die CREATE-TABLE-Schlusszeile ist auf` \
  `# beiden gleich, steht nicht im Diff).` \
  | perl -pe 's/ COLLATE [A-Za-z0-9_]+//g if /^\s+\x60/' \
  `# #3 Numerische DEFAULTs: MySQL 8.0 quotet sie, MariaDB nicht. NUR auf` \
  `# numerischen Spaltentypen (Guard: Typname direkt nach dem Spaltennamen),` \
  `# damit ein String-Default auf varchar (z.B. comment_approved DEFAULT '1')` \
  `# NICHT entquotet wird. Zahlen inkl. Dezimal/Vorzeichen; leere und echte` \
  `# String-Defaults bleiben.` \
  | perl -pe 's/ DEFAULT \x27(-?\d+(?:\.\d+)?)\x27/ DEFAULT $1/g if /^\s+\x60[^\x60]*\x60\s+(?:bigint|int|smallint|tinyint|mediumint|decimal|numeric|float|double)\b/' \
  `# #4 Nullable TEXT/BLOB: MariaDB schreibt DEFAULT NULL aus, MySQL 8.0 laesst` \
  `# es weg (TEXT/BLOB koennen historisch keinen Literal-Default tragen).` \
  | perl -pe 's/\b(longtext|mediumtext|tinytext|text|longblob|mediumblob|tinyblob|blob) DEFAULT NULL/$1/g if /^\s+\x60/' \
  `# #5 Funktions-DEFAULTs (current_timestamp): MariaDB rendert sie als` \
  `# Funktionsschreibweise "current_timestamp()", MySQL 8.0 als bareword` \
  `# "CURRENT_TIMESTAMP". Nur auf Spaltendefinitionen (gleicher Anker wie oben);` \
  `# INSERT-Datenzeilen beginnen mit "INSERT" (kein fuehrender Whitespace) und` \
  `# bleiben unberuehrt. Case-insensitive, weil nur die Schreibweise angeglichen` \
  `# wird. Deckt DEFAULT- wie (kuenftige) ON-UPDATE-Vorkommen ab.` \
  | perl -pe 's/\bcurrent_timestamp\(\)/CURRENT_TIMESTAMP/gi if /^\s+\x60/' \
  | perl -pe "s#\Q${TARGET_URL}\E#__SITE_URL__#g" \
  | perl -pe "s#https?://[^'\"[:space:]]*/wp-content/#__CONTENT_URL__/#g" \
  `# WooCommerce legt in wc_product_download_directories den absoluten` \
  `# Docroot-Pfad ab (file:///var/www/...). Vier Hoster haben vier` \
  `# verschiedene Pfade — ohne diese Regel koennte die Identitaetspruefung` \
  `# dort nie bestehen, obwohl der Inhalt gleich ist.` \
  | perl -pe "s#file://[^']*/wp-content/#file://__WP_PATH__/wp-content/#g" \
  `# Der woocommerce-placeholder ist das EINZIGE zur Provisionierungszeit` \
  `# erzeugte Attachment mit datumsbasiertem Upload-Ordner (uploads/JJJJ/MM/,` \
  `# der Wall-Clock-Monat des Provisionierens). Er steht nur im guid, nicht` \
  `# serialisiert. Eng auf den Dateinamen verankert, damit die 271 historischen` \
  `# Fixture-Uploads (2008/06, 2013/03, ...) unberuehrt bleiben — die sind` \
  `# deterministischer Inhalt und duerfen nicht mitgefiltert werden.` \
  | perl -pe "s#/uploads/[0-9]{4}/[0-9]{2}/woocommerce-placeholder#/uploads/__YM__/woocommerce-placeholder#g" \
  `# wc_customer_lookup.date_last_active ist ein abgeleitetes Analytics-Feld,` \
  `# das WooCommerce beim Analytics-Aufbau aus der Server-Umgebung (PHP/OS-TZ)` \
  `# berechnet — nicht aus der WP-Zeitzone (die ist auf allen Zielen UTC). Auf` \
  `# h4 (Server-TZ Europe/Berlin) steht dort 2025-12-31 23:00:00, auf der` \
  `# UTC-Fixture 2026-01-01 00:00:00 — dieselbe Bestellung, eine Stunde` \
  `# Versatz. Per Provisionierung nicht kontrollierbar (php.ini/OS der` \
  `# Fremdhoster), deshalb normalisiert. Die eigentlichen Bestelldaten` \
  `# (wc_order_stats.date_created) sind unberuehrt und cross-target identisch.` \
  `# Positionsverankert: 6 Felder ueberspringen (customer_id, user_id,` \
  `# username, first_name, last_name, email), dann NUR das 7. Feld` \
  `# (date_last_active); date_registered und alles danach bleiben.` \
  | WPB_PREFIX="$p" perl -pe 's#(`\Q$ENV{WPB_PREFIX}\Ewc_customer_lookup` \([^)]*\) VALUES \((?:[^,]*,){6})\x27[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:]+\x27#${1}\x27__LAST_ACTIVE__\x27#g' \
  | perl -pe "s/'\\\$(P|wp)\\\$[^']*'/'__PASSWORD_HASH__'/g" \
  | perl -pe "s/'[a-f0-9]{32}:[^']*'/'__ACTIVATION_KEY__'/g" \
  | perl -pe "s/'_edit_lock','[0-9]+:[0-9]+'/'_edit_lock','__EDIT_LOCK__'/g" \
  `# Installationszeit in serialisierten Werten (z.B. theme_mods_*)` \
  | perl -pe 's/(\\"time\\";i:)\d{9,}/${1}0/g' \
  `# Die users-Tabelle hat genau eine Datumsspalte: user_registered.` \
  `# Sie traegt die Installationszeit und sagt inhaltlich nichts aus.` \
  | perl -pe "s/(INSERT INTO \`\Q${p}\Eusers\`.*)'\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}'/\$1'__REGISTERED__'/g" \
  `# WordPress speichert in _wp_attachment_metadata die Byte-Groesse jedes` \
  `# erzeugten Thumbnails. Die haengt am JPEG-Encoder des Servers: dieselbe` \
  `# Quelldatei ergab auf der Fixture 3655 und auf einem Plesk-Host 2669 Byte,` \
  `# bei identischen Abmessungen, Dateinamen und MIME-Typen. Ohne diese Regel` \
  `# koennten vier Hoster die Identitaetspruefung nie bestehen.` \
  `# Preis der Regel: die Byte-Groesse der Originaldateien wird ebenfalls nicht` \
  `# mehr verglichen. Abmessungen, Dateinamen und MIME-Typen bleiben es.` \
  | perl -pe 's/(s:8:\\"filesize\\";i:)\d+/${1}0/g' \
  `# option_id/meta_id sind reine Surrogatschluessel, auf die nichts verweist.` \
  `# Sie verschieben sich, wenn vorher unterschiedlich viele Transients den` \
  `# Auto-Increment verbraucht haben — inhaltlich sagt das nichts aus.` \
  | perl -pe "s/(INSERT INTO \`\Q${p}\E(options|postmeta|usermeta|termmeta|commentmeta)\` \([^)]*\) VALUES \()\d+,/\${1}__ID__,/" \
  | \
  # 5) Tabellen-Praefix. Muss NACH allen Filtern stehen: die oben brauchen das
  # echte Praefix zum Verankern.
  #
  # Zielgenau, nicht global. Im Fixture-Dump kommt "wp_" 2403 mal vor, davon
  # 2248 als Backtick-Bezeichner und 7 als praefixtragender Schluessel — die
  # restlichen 148 sind WordPress-Kernnamen im Inhalt (wp_get_icon,
  # wp_template, wp_inactive_widgets, Cron-Hooks). Die heissen auf jedem Host
  # gleich. Ein globales Ersetzen wuerde sie auf der Fixture veraendern,
  # waehrend sie auf einem Ziel mit zufaelligem Praefix stehen blieben — die
  # Checksummen waeren danach immer noch verschieden, nur aus einem neuen
  # Grund.
  WPB_PREFIX="$p" perl -pe 's/`\Q$ENV{WPB_PREFIX}\E([A-Za-z0-9_]*)`/`__PREFIX__$1`/g' \
  | WPB_PREFIX="$p" perl -pe 's/(`__PREFIX__usermeta` \([^)]*\) VALUES \(__ID__,\d+,\x27)\Q$ENV{WPB_PREFIX}\E/${1}__PREFIX__/' \
  | WPB_PREFIX="$p" perl -pe "$opt_prefix_rule" \
  | LC_ALL=C sort
}

# Die drei praefixtragenden Schluessel duerfen nicht serialisiert auftreten.
# Serialisiert stuende dort s:NN:"<praefix>capabilities" — dann muesste
# zusaetzlich die Laengenangabe korrigiert werden, sonst normalisieren zwei
# Hoster mit verschieden langen Praefixen auf verschiedene Bytes. Aktuell
# kommt das nirgends vor; diese Pruefung sorgt dafuer, dass eine kuenftige
# WordPress- oder Plugin-Version die Normalisierung nicht still unterlaeuft.
assert_no_serialized_prefix_keys() {
  local dump="$1" p="$TABLE_PREFIX" hit
  hit="$(grep -aoE "s:[0-9]+:.?\"\\?${p}(capabilities|user_level|user_roles)" "$dump" | sort -u | tr '\n' ' ' || true)"
  [[ -z "$hit" ]] || die \
    "Im Dump stehen praefixtragende Schluessel in serialisierter Form: $hit
     Die Normalisierung ersetzt nur den Schluesselnamen, nicht die Laenge
     davor. Zwei Hoster mit verschieden langen Praefixen normalisierten damit
     auf verschiedene Bytes, und die Identitaetspruefung waere wertlos, ohne
     dass es auffiele."
}

# Nach der Normalisierung darf das Rohpraefix nirgends mehr im Dump stehen —
# weder als Tabellenname noch als Schluessel noch in einem serialisierten Wert.
# Bleibt es stehen, tragen zwei Hoster an dieser Stelle verschiedene Bytes und
# die Identitaetspruefung waere wertlos, ohne dass es auffiele. Genau so ist
# <praefix>dashboard_quick_press_last_post_id durchgerutscht.
#
# Bei Praefix wp_ ist die Pruefung nicht moeglich: wp_ kommt im INHALT vor
# (wp_template, wp_navigation, Cron-Hooks, wp_get_icon), rund 150 mal. Fuer
# Fixture und h2 gilt die Aussage also nicht — sie gilt fuer h1, h3 und h4, und
# ein praefixtragender Schluessel entsteht auf allen Hosts gleichermassen.
assert_no_raw_prefix_left() {
  local f="$1" p="$TABLE_PREFIX" n sample
  if [[ "$p" == "wp_" ]]; then
    return 0
  fi
  n="$(grep -acF -- "$p" "$f" 2>/dev/null || true)"
  [[ "${n:-0}" -eq 0 ]] && return 0
  sample="$(grep -aF -- "$p" "$f" | head -3 | cut -c1-200)"
  die "Nach der Normalisierung steht das Rohpraefix '$p' noch in $n Zeile(n).
     Damit traegt der Dump eine hostabhaengige Zeichenkette, und zwei Ziele mit
     verschieden langen Praefixen koennen die Identitaetspruefung nicht mehr
     bestehen — auch wenn die Installationen inhaltlich gleich sind.
     Die Normalisierung muss um diesen Fall erweitert werden, statt ihn zu
     dulden. Betroffene Zeilen (bis zu drei, gekuerzt):
$sample"
}

# Die Konfigurationsschicht, die apply_host_defaults herstellt: LSCWP- und
# Imunify-Optionen, die Plugin-Liste und die Tabellen, die diese Plugins
# mitbringen. Sie ist bei den vier Zielen absichtlich verschieden — der
# Cache-Layer ist Teil des Messgegenstands, kein Defekt. Was gleich bleiben
# MUSS, ist der Inhalt; genau den laesst dieser Filter uebrig.
#
# Nur INSERT-Zeilen: Schemaunterschiede sind damit konstruktionsbedingt
# draussen. Die Plugin-Tabellen bringen mehrzeilige CREATE TABLE mit, die
# zeilenweise ohnehin nicht sauber zu greifen waeren — und eine Tabelle, die
# ein Plugin anlegt, IST Konfiguration.
#
# Zwei Zeilen kommen nicht von apply_host_defaults, sondern vom Rendern des
# Dashboards: WordPress legt beim Aufruf von /wp-admin/ einen auto-draft-Post
# und die usermeta <praefix>dashboard_quick_press_last_post_id an (das
# Quick-Draft-Widget). Auf h4 passiert das schon waehrend apply_host_defaults,
# weil dort die LiteSpeed-Verifikation das Dashboard braucht; auf h1, h2 und h3
# erst durch die Messung, weil /wp-admin/ eine gemessene URL ist. Am Ende haben
# alle vier je einen auto-draft — nur zu verschiedenen Zeitpunkten. Fuer die
# Frage "hat apply den Inhalt angefasst" ist das kein Inhalt, sondern eine
# Render-Nebenwirkung, deshalb bleibt es draussen. In der db_sha256 taucht es
# ohnehin nicht auf: die wird vor jedem Admin-Aufruf gebildet.
#
# Die Optionsliste ist eine Negativliste, gewonnen aus dem tatsaechlichen
# Unterschied zwischen h1 und h4 (197 litespeed.*, die Imunify-Optionen,
# active_plugins, uninstall_plugins, woocommerce_gateway_order). Bringt ein
# kuenftiges Plugin weitere Optionen mit, erscheinen sie hier als
# Inhaltsaenderung. Das ist der richtige Weg herum: lieber ein falscher Alarm
# als eine uebersehene Inhaltsaenderung.
strip_config_layer() {
  grep -a '^INSERT INTO `__PREFIX__' \
  | grep -avE "^INSERT INTO \`__PREFIX__(litespeed_url|litespeed_url_file|imunify_bot_rl)\`" \
  | grep -avE "^INSERT INTO \`__PREFIX__options\` \([^)]*\) VALUES \(__ID__,'(litespeed\.[^']*|imunify[a-z_]*|active_plugins|uninstall_plugins|woocommerce_gateway_order)'" \
  | grep -avE "^INSERT INTO \`__PREFIX__posts\` .*,'auto-draft'," \
  | grep -avE "^INSERT INTO \`__PREFIX__usermeta\` \([^)]*\) VALUES \(__ID__,[0-9]+,'__PREFIX__dashboard_quick_press_last_post_id'"
}

db_checksum() {
  log "DB-Dump erzeugen und normalisieren"
  resolve_table_prefix
  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '    [dry-run] wp db export - | normalize_dump | sha256\n' >&2
    printf 'dry-run-no-checksum'
    return 0
  fi
  local raw
  raw="$(mktemp "${TMPDIR:-/tmp}/wpb-dump.XXXXXX")"
  wp db export - \
      --skip-comments \
      --skip-dump-date \
      --skip-extended-insert \
      --complete-insert \
      --order-by-primary \
      --single-transaction \
      --skip-set-charset > "$raw"
  assert_no_serialized_prefix_keys "$raw"
  # Die normalisierte Ausgabe geht durch eine Datei statt direkt in die Pipe:
  # assert_no_raw_prefix_left muss sie lesen, bevor daraus eine Checksumme wird.
  local norm
  norm="$(mktemp "${TMPDIR:-/tmp}/wpb-norm.XXXXXX")"
  normalize_dump < "$raw" > "$norm"
  assert_no_raw_prefix_left "$norm"
  if [[ "$CONTENT_ONLY" -eq 1 ]]; then
    strip_config_layer < "$norm" | sha256_of_stdin
  else
    sha256_of_stdin < "$norm"
  fi
  rm -f "$raw" "$norm"
}

content_manifest() {
  [[ "$DRY_RUN" -eq 1 ]] && return 0
  printf '    posts:      %s\n' "$(wp post list --post_type=post --post_status=publish --format=count 2>/dev/null || echo '?')" >&2
  printf '    pages:      %s\n' "$(wp post list --post_type=page --post_status=publish --format=count 2>/dev/null || echo '?')" >&2
  printf '    attachments:%s\n' "$(wp post list --post_type=attachment --post_status=inherit --format=count 2>/dev/null || echo '?')" >&2
  printf '    comments:   %s\n' "$(wp comment list --format=count 2>/dev/null || echo '?')" >&2
  if [[ "$PHASE" == "woo" ]]; then
    printf '    products:   %s\n' "$(wp post list --post_type=product --post_status=publish --format=count 2>/dev/null || echo '?')" >&2
  fi
}

# --- Ablauf -----------------------------------------------------------------
log "Ziel=$HOST_KEY  Phase=$PHASE  Commit=$COMMIT  URL=$TARGET_URL"
if [[ "$DRY_RUN" -eq 1 ]]; then
  warn "Trockenlauf: es wird nichts ausgefuehrt und nichts am Ziel veraendert."
  warn "Die [dry-run]-Zeilen zeigen den tatsaechlich uebertragenen String, sind"
  warn "aber nicht als Kommando kopierbar."
  warn "Das Tabellen-Praefix wird NICHT vom Ziel gelesen, sondern mit dem"
  warn "erwarteten Wert '$EXPECTED_PREFIX' angenommen. Ein Praefix-Konflikt"
  warn "kann hier also nicht auffallen — er zeigt sich erst im echten Lauf."
  warn "Die Kommandoliste ist unvollstaendig: run_cmd liefert im Trockenlauf"
  warn "immer 0, also gelten zustandsabhaengige Vorabpruefungen als bereits"
  warn "erledigt. Betroffen sind ensure_wp_config (wp config create),"
  warn "harden_config (DISABLE_WP_CRON, AUTOMATIC_UPDATER_DISABLED) und"
  warn "reset_cache_dropins — deren Zeilen koennen im echten Lauf zusaetzlich"
  warn "erscheinen."
fi
[[ "$COMMIT" == *-dirty || "$COMMIT" == nocommit ]] \
  && warn "Skriptstand ist nicht rekonstruierbar ($COMMIT) — nicht publikationsfaehig"

if [[ "$CHECKSUM_ONLY" -ne 1 ]]; then
  confirm_reset
  ensure_fixture

  wp_core_install
  import_unit_test_data          # in beiden Phasen identisch

  if [[ "$PHASE" == "woo" ]]; then
    install_woocommerce
    seed_woocommerce
    # Nach dem Seed, damit die Kette den fertigen Shop vorfindet (sie schaltet
    # den Analytics-Import scharf), und vor freeze_dates und der Checksumme.
    run_wc_newly_installed
  fi

  finalize
  # Der kanonische wp_navigation-Post entsteht deterministisch PER CLI aus dem
  # importierten Classic-Menue "Social menu" — cache-unabhaengig, VOR dem warmup.
  # Ein HTTP-Render (warmup) kann auf server-gecachten Zielen aus dem Cache bedient werden und PHP nicht
  # ausfuehren; dann entstuende gar kein Nav. Das Gate blockiert waehrend des
  # Imports jeden verfruehten Fallback; hier, im offenen Gate, wird der Nav genau
  # einmal kontrolliert angelegt und sofort verifiziert (genau ein "Social menu",
  # kein page-list). Der warmup danach findet ihn vor und legt nichts Neues an.
  nav_gate_open
  wp eval 'WP_Navigation_Fallback::get_fallback();' >/dev/null
  # Zweiter Render-Seiteneffekt derselben Cache-Wurzel: WordPress setzt beim
  # ersten Front-End-Render theme_mods_<theme>[custom_css_post_id] (hier -1, kein
  # Custom-CSS-Post). Auf server-gecachten Zielen wird der
  # warmup-Render aus dem Cache bedient und PHP nicht ausgefuehrt -> die Option
  # fehlt und die db_sha256 kippt (62a77842 statt d3db4555). Deshalb auch das per
  # CLI setzen, cache-unabhaengig. Idempotent: ist der Wert schon gesetzt (kein
  # Cache), aendert der warmup-Render nichts mehr.
  wp eval 'wp_get_custom_css_post();' >/dev/null
  verify_navigation_state
  warmup
  # freeze_dates MUSS nach warmup laufen. Der erste Seitenaufruf legt selbst
  # Inhalte an — Block-Themes einen wp_navigation-Post — und die tragen die
  # Uhrzeit des Aufrufs. Liefe das Einfrieren davor, waere genau dieser Post
  # bei jedem Lauf anders datiert und die Checksumme nie zweimal gleich.
  freeze_dates
  # Analytics-Lookup-Tabellen deterministisch aufbauen (woo). Nach freeze_dates,
  # damit die Lookups die eingefrorenen Bestelldaten uebernehmen; vor der
  # Checksumme, damit der Dump immer den voll synchronisierten Zustand zeigt.
  sync_wc_analytics
  # Herkunft des Rewrite-Blocks fuer die Zustandserfassung hinterlegen. Nicht
  # in der Datenbank ablegen — das veraenderte die Checksumme.
  mkdir -p "$REPO_ROOT/data/derived/host-state"
  printf '%s\n' "$HTACCESS_SOURCE" > "$REPO_ROOT/data/derived/host-state/${HOST_KEY}-htaccess-source.txt"
  # Sprachpakete erst HIER entfernen, nicht direkt nach core install: Themes und
  # Plugins werden spaeter installiert und ziehen ihre eigenen Uebersetzungen
  # nach. Auf h1 lagen danach 6 de_DE-Dateien unter wp-content/languages/themes,
  # angelegt waehrend des Laufs. Sie stehen nicht im Dump — aber "identische
  # Installationen" heisst auch identische Dateien fuer die Darstellung.
  remove_language_packs
  verify_public_state
  # Inhaltsverifikation der Store-URLs — erst hier, nach dem Seeding und nach
  # verify_public_state: der Titelabgleich dort greift beim Coming-Soon-Modus
  # nicht, weil der Titel stimmt und nur der Inhalt fehlt.
  if [[ "$PHASE" == "woo" ]]; then
    verify_store_content
  fi
  # Gate erst hier schliessen: der Nav ist laengst angelegt und verifiziert, ein
  # bis hier offenes Gate legt nichts Neues an (get_fallback liefert den
  # existierenden Post). EXIT-Trap und der defensive Reset beim mu-Install
  # schliessen es zusaetzlich, falls ein Lauf vorher abbricht.
  nav_gate_close
  ok "Provisionierung abgeschlossen"
fi

CHECKSUM="$(db_checksum)"
content_manifest

printf '\n'
printf 'htaccess       %s\n' "$HTACCESS_SOURCE"
printf 'purge_method   %s\n' "$PURGE_METHOD"
printf 'public_state   %s\n' "${PUBLIC_STATE:-nicht geprueft}"
printf 'ts_iso   %s\n'  "$TS_ISO"
printf 'host_key %s\n'  "$HOST_KEY"
printf 'phase    %s\n'  "$PHASE"
printf 'commit   %s\n'  "$COMMIT"
if [[ "$CONTENT_ONLY" -eq 1 ]]; then
  printf 'content_sha256 %s\n' "$CHECKSUM"
else
  printf 'db_sha256 %s\n' "$CHECKSUM"
fi
printf '\n'
log "Fixture UND alle vier Ziele der Phase '$PHASE' muessen dieselbe db_sha256 liefern."

# Erreicht nur ein Lauf, der bis hierher gekommen ist. Der EXIT-Trap in
# lib/common.sh wertet das aus: ohne dieses Flag gilt der Lauf als abgestuerzt.
WPB_DONE=1
