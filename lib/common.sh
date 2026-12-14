#!/usr/bin/env bash
# lib/common.sh — gemeinsame Bausteine von provision.sh und
# apply_host_defaults.sh.
#
# Wird per `source` eingebunden und definiert nur Funktionen; ausgefuehrt wird
# hier nichts. Voraussetzung: REPO_ROOT ist gesetzt.
#
# Ausgelagert ist, was beide Skripte gleichermassen brauchen: Ausgabe,
# Fehlerbehandlung, .env-Auswertung, Zielaufloesung samt wp-Wrapper,
# Commit-Ermittlung und die kleinen WP-Helfer. Doppelt gepflegter Code waere
# hier besonders gefaehrlich — laufen die beiden Skripte auseinander,
# provisioniert das eine anders, als das andere annimmt.

# Pause zwischen dem Aufruf, der den Cache fuellt, und dem Aufruf, der
# gewertet bzw. gemessen wird. LiteSpeed schreibt den Cache-Eintrag asynchron:
# ein Request direkt nach einem Purge oder Warmlauf liefert noch `miss`, obwohl
# alles richtig konfiguriert ist. Geteilt zwischen apply_host_defaults.sh
# (Verifikation) und collect.sh (Warmlauf), damit Pruefung und Messung dieselbe
# Annahme ueber den Cache-Aufbau treffen.
: "${WPB_CACHE_WARM_PAUSE:=3}"

log()  { printf '\033[0;34m==>\033[0m %s\n' "$*" >&2; }
ok()   { printf '\033[0;32m  ✓\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[0;33m  !\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[0;31mFEHLER:\033[0m %s\n' "$*" >&2; exit 1; }

# Der Trap muss ueber Subshells hinweg genau einmal melden. Eine Shell-Variable
# reicht dafuer nicht: `$(...)` laeuft in einer Subshell, deren Zuweisung die
# Elternshell nie erreicht — die Meldung erschiene pro Ebene erneut.
# Wird am Ende jedes Skripts auf 1 gesetzt. Alles andere gilt als Absturz.
WPB_DONE=0

wpb_install_err_trap() {
  ERR_FLAG="$(mktemp "${TMPDIR:-/tmp}/wpb-err.XXXXXX")"
  # Der Status muss ueber ein Abschluss-Flag laufen, nicht ueber $?.
  # Nachgestellt an bash 3.2: stirbt das Skript an einem Syntax- oder
  # Expansionsfehler, sieht der EXIT-Trap rc=0 — bash setzt $? dabei gar nicht.
  # Ohne Flag gewann dann der Status des letzten Trap-Kommandos (`rm -f`), und
  # ein abgestuerzter Lauf meldete `exit 0`. Ein Wrapper, der $? auswertet,
  # haette ihn fuer erfolgreich gehalten.
  # Der die-Pfad war nie betroffen: `exit 1` setzt den Status selbst.
  cleanup() {
    local rc=$?
    rm -f "$ERR_FLAG"
    [[ "${WPB_DONE:-0}" -eq 1 || "$rc" -ne 0 ]] || rc=1
    exit "$rc"
  }
  trap cleanup EXIT
  trap 'if [[ ! -s "$ERR_FLAG" ]]; then printf x > "$ERR_FLAG"; die "abgebrochen in Zeile $LINENO"; fi; exit 1' ERR
}

# Gegen einen dash-Host getestet: `printf %q` erzeugt bash-eigenes ANSI-C-
# Quoting ($'...\n...'). Ein POSIX-Shell liest daraus ein literales `$` gefolgt
# von einer einfach gequoteten Zeichenkette — aus mehrzeiligem SQL wird stiller
# Unsinn. Einfachquotierung versteht dagegen jede Shell; ein enthaltenes
# Apostroph wird als '\'' ausgeleitet.
shell_quote() {
  local arg out="" apos="'\\''"
  for arg in "$@"; do
    out="$out'${arg//\'/$apos}' "
  done
  printf '%s' "$out"
}

sha256_of_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}
sha256_of_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{print $1}'
  else
    shasum -a 256 | awk '{print $1}'
  fi
}

wpb_load_env() {
  # WPB_ENV_FILE erlaubt es, gegen eine abweichende .env zu fahren. Gebraucht
  # wird das fuer Tests, die das Verhalten bei fehlenden Schluesseln pruefen,
  # ohne die echte .env anzufassen.
  ENV_FILE="${WPB_ENV_FILE:-$REPO_ROOT/.env}"
  [[ -f "$ENV_FILE" ]] || die ".env fehlt. Anlegen mit: cp .env.example .env (und ausfuellen)"

  # Nur KEY=VALUE-Zeilen zulassen — eine .env darf keinen Code ausfuehren.
  if grep -nvE '^[[:space:]]*(#.*)?$|^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=' "$ENV_FILE" >/dev/null; then
    grep -nvE '^[[:space:]]*(#.*)?$|^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=' "$ENV_FILE" >&2
    die ".env enthaelt Zeilen, die keine einfachen KEY=VALUE-Zuweisungen sind (siehe oben)"
  fi

  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
}

# Werte werden ueber die globale ENV_VAL zurueckgegeben statt ueber
# Kommandosubstitution: sonst liefe `die` in einer Subshell und der ERR-Trap
# haengte eine zweite, irrefuehrende Fehlermeldung an.
ENV_VAL=""
env_require() {
  local name="$1"
  eval "ENV_VAL=\${$name-}"
  [[ -n "$ENV_VAL" ]] || die "$name ist in .env nicht gesetzt (Ziel '$HOST_KEY')"
}
env_default() {
  local name="$1" fallback="$2"
  eval "ENV_VAL=\${$name-}"
  [[ -n "$ENV_VAL" ]] || ENV_VAL="$fallback"
}

# Loest die TARGET_*-Variablen des gewaehlten Ziels auf.
# Voraussetzung: TARGET_KEY und HOST_KEY sind gesetzt, wpb_load_env lief bereits.
wpb_resolve_target_vars() {
  env_require "TARGET_${TARGET_KEY}_KIND"; TARGET_KIND="$ENV_VAL"
  env_require "TARGET_${TARGET_KEY}_URL";  TARGET_URL="$ENV_VAL"
  TARGET_URL="${TARGET_URL%/}"

  # Nur noetig, wenn das Ziel noch keine wp-config.php hat. Wo der Hoster (oder
  # das Fixture-Image) bereits eine angelegt hat, bleiben sie leer.
  env_default "TARGET_${TARGET_KEY}_DBNAME" ''; TARGET_DBNAME="$ENV_VAL"
  env_default "TARGET_${TARGET_KEY}_DBUSER" ''; TARGET_DBUSER="$ENV_VAL"
  env_default "TARGET_${TARGET_KEY}_DBPASS" ''; TARGET_DBPASS="$ENV_VAL"
  env_default "TARGET_${TARGET_KEY}_DBHOST" 'localhost'; TARGET_DBHOST="$ENV_VAL"
}

script_commit() {
  local hash
  # `|| true` ist noetig, nicht bloss defensiv: wegen `set -E` erbt auch die
  # Kommandosubstitution den ERR-Trap, und das umgebende `if !` schuetzt nur
  # die aeussere Shell — im commit-losen Repo feuerte sonst der Trap.
  hash="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || true)"
  if [[ -z "$hash" ]]; then
    printf 'nocommit'
    return
  fi
  # data/raw/ ist ausgenommen, und zwar zwingend: die Roh-CSVs werden
  # committet (Invariante 3), also macht schon der erste Messlauf den Baum
  # schmutzig und jeder folgende stempelte sich als `-dirty` — report.py wirft
  # solche Zeilen vollstaendig weg, es waere also nur je der erste Lauf einer
  # Reihe auswertbar. Belegt werden soll der Stand der SKRIPTE, nicht der Stand
  # der Messdaten.
  if ! git -C "$REPO_ROOT" diff --quiet HEAD -- . ':(exclude)data/raw' 2>/dev/null \
     || [[ -n "$(git -C "$REPO_ROOT" ls-files --others --exclude-standard \
                     -- . ':(exclude)data/raw')" ]]; then
    printf '%s-dirty' "$hash"
  else
    printf '%s' "$hash"
  fi
}
# Maskiert Geheimnisse in einer zur Anzeige bestimmten Kommandozeile.
#
# Muss auf dem fertigen Anzeigestring arbeiten, nicht je Argument: bei
# ssh-Zielen steckt die gesamte wp-Kommandozeile als EIN Argument in der
# von shell_quote gequoteten Zeichenkette. Eine argumentweise Pruefung saehe
# dort nur einen langen String und liesse das Passwort stehen.
#
# Erfasst beide Formate (--opt=wert und --opt wert), jeweils auch in
# einfache Anfuehrungszeichen gefasst.
#
# 'pass' steht zusaetzlich in der Liste: WP-CLI nutzt --user_pass, und das
# endet weder auf 'password' noch auf 'passwd'.
WPB_SECRET_OPT='[A-Za-z0-9_-]*(?:password|passwd|pass|secret|token|key)|admin_password|dbpass|dbpassword|prompt'
wpb_mask_secrets() {
  perl -pe "
    s/(--(?:$WPB_SECRET_OPT))=[^'\\s]*/\$1=***/g;
    s/(--(?:$WPB_SECRET_OPT))(\s+)(?:'[^']*'|\S+)/\$1\$2***/g;
  "
}

run_cmd() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    # %s, nicht %q: die ssh-Zeilen enthalten bereits eine von shell_quote
    # gequotete Zeichenkette. %q escapte die ein zweites Mal, und die Ausgabe
    # war unlesbar — womit der Trockenlauf genau das nicht mehr zeigen konnte,
    # wofuer es ihn gibt. Preis: die Zeilen sind nicht mehr als Kommando
    # kopierbar, sie zeigen den uebertragenen String.
    # Maskiert wird unabhaengig vom Dry-Run — der Defekt lag nie an der
    # Formatierung: auch %q gab den Wert vollstaendig aus, nur schlechter
    # lesbar. Wo eine Kommandozeile ausgegeben wird, gehoert sie maskiert.
    printf '    [dry-run] %s\n' "$(printf '%s ' "$@" | wpb_mask_secrets)" >&2
    return 0
  fi
  "$@"
}

# Setzt Platzhalter in einer Exportdatei auf die Zielwerte.
#
# Gegenstueck zu normalize_dump in provision.sh, das die Hinrichtung macht
# (echter Wert -> __PLATZHALTER__). Hier die Rueckrichtung beim Einspielen.
#
# Aufruf: wpb_fill_placeholders <quelle> <ziel> __NAME__=wert ...
#
# Der Wert wird ueber die Umgebung an perl gereicht, nicht in den Ausdruck
# interpoliert: Socket-Pfade und URLs enthalten Zeichen, die in einem regulaeren
# Ausdruck oder in der Ersetzung eine Bedeutung haetten.
wpb_fill_placeholders() {
  local src="$1" dst="$2"; shift 2
  cp "$src" "$dst"
  local pair name value
  for pair in "$@"; do
    name="${pair%%=*}"; value="${pair#*=}"
    # Leerer Wert heisst: der Schluessel fehlt in .env. Dann wird NICHT
    # ersetzt, damit der Platzhalter stehen bleibt und die Pruefung unten
    # anschlaegt. Wuerde hier ein Leerstring eingesetzt, waere die Datei
    # unauffaellig kaputt und der Fehler fiele erst viel spaeter auf, an
    # einer Stelle, die nicht mehr auf die fehlende .env-Zeile zeigt.
    [[ -n "$value" ]] || continue
    WPB_SUBST_VALUE="$value" perl -i -pe 's/\Q'"$name"'\E/$ENV{WPB_SUBST_VALUE}/g' "$dst"
  done

  # Bleibt ein Platzhalter stehen, fehlt ein Wert in .env. Woertlich importiert
  # landete "__OBJECT_CACHE_SOCKET__" als Socket-Pfad in der Konfiguration:
  # LSCWP koennte sich nicht verbinden und liefe still ohne Objektcache
  # weiter — also genau der Fehler, den dieses Skript verhindern soll.
  local left
  left="$(grep -oE '__[A-Z][A-Z0-9_]*__' "$dst" | sort -u | tr '\n' ' ' || true)"
  if [[ -n "$left" ]]; then
    rm -f "$dst"
    die "In ${src#$REPO_ROOT/} sind nach der Ersetzung Platzhalter uebrig: $left
     Der zugehoerige Wert fehlt in .env. Woertlich importiert waere die
     Einstellung unbrauchbar, ohne dass es auffiele."
  fi
}

# Definiert wp(), remote_fixture_path() und push_fixture() passend zur Zielart.
# Voraussetzung: TARGET_KEY, HOST_KEY, TARGET_KIND und DRY_RUN sind gesetzt.
wpb_define_wp() {
  case "$TARGET_KIND" in
    docker)
      command -v docker >/dev/null 2>&1 \
        || die "docker nicht gefunden — die lokale Fixture braucht Docker"
      wp() {
        run_cmd docker compose --project-directory "$REPO_ROOT" \
          run --rm -T wpcli "$@"
      }
      # Datei ins Ziel bringen: fixtures/ ist bereits als /fixtures gemountet.
      remote_fixture_path() { printf '/fixtures/%s' "$1"; }
      push_fixture() { :; }
      # Einzuspielende Konfiguration entsteht erst zur Laufzeit (Platzhalter
      # sind ersetzt) und liegt daher nicht in fixtures/. Sie geht durch ein
      # Unterverzeichnis des gemounteten fixtures/, das gitignoriert ist.
      remote_conf_path() { printf '/fixtures/.wpb-tmp/%s' "$1"; }
      push_conf() {
        mkdir -p "$REPO_ROOT/fixtures/.wpb-tmp"
        cp "$1" "$REPO_ROOT/fixtures/.wpb-tmp/$2"
      }
      drop_conf() { rm -f "$REPO_ROOT/fixtures/.wpb-tmp/$1"; }
      ;;
    ssh)
      env_require "TARGET_${TARGET_KEY}_SSH";  TARGET_SSH="$ENV_VAL"
      env_default "TARGET_${TARGET_KEY}_PORT" '22'; TARGET_PORT="$ENV_VAL"
      env_require "TARGET_${TARGET_KEY}_PATH"; TARGET_PATH="$ENV_VAL"
      env_default "TARGET_${TARGET_KEY}_WPBIN" 'wp'; TARGET_WPBIN="$ENV_VAL"
      # WPBIN darf mehrere Woerter enthalten, damit WP-CLI mit einem bestimmten
      # PHP gestartet werden kann:
      #   TARGET_X_WPBIN="/path/to/php8.x /usr/local/bin/wp"
      # Noetig, wo dem Standard-PHP eine von WP-CLI gebrauchte Erweiterung fehlt
      # (etwa ZipArchive) und `wp` per Shebang startet, also WP_CLI_PHP ignoriert.
      # Pfade mit Leerzeichen werden dadurch nicht unterstuetzt.
      read -r -a TARGET_WPBIN_ARR <<< "$TARGET_WPBIN"
      [[ ${#TARGET_WPBIN_ARR[@]} -gt 0 ]] || die "TARGET_${TARGET_KEY}_WPBIN ist leer"
      command -v ssh >/dev/null 2>&1 || die "ssh nicht gefunden"
      # TMPDIR ins Home statt nach /tmp. Grund: auf Shared-Hosting kann /tmp
      # ein sehr kleines tmpfs mit knappen Inodes sein. WordPress hat rund 2000
      # Dateien, WooCommerce ein Vielfaches — beim Entpacken eines Archivs
      # gehen dort die Inodes aus. Der Kernel meldet das als
      # "No space left on device", obwohl Platz frei ist; WP-CLI zeigt die
      # Warnung und schreibt danach trotzdem "Success". Aufgefallen ist das
      # am 28.09.2026 beim erzwungenen Core-Neu-Download auf en_US: der Core
      # blieb halb entpackt und deutsch, ohne dass ein Kommando fehlschlug.
      wp() {
        run_cmd ssh -p "$TARGET_PORT" -o BatchMode=yes "$TARGET_SSH" -- \
          "mkdir -p \"\$HOME/.wpb-tmp\" && TMPDIR=\"\$HOME/.wpb-tmp\" $(shell_quote "${TARGET_WPBIN_ARR[@]}" "--path=$TARGET_PATH" "$@")"
      }

      # Die Fixtures duerfen NICHT unter $TARGET_PATH liegen: das ist der
      # Webroot. seed-woo.php waere dort oeffentlich abrufbar und wuerde vom
      # Webserver als PHP ausgefuehrt — und weil dieses Repo publiziert wird,
      # ist der Pfad auch noch allgemein bekannt. Sie gehen deshalb ins
      # Home-Verzeichnis des SSH-Users, das der Webserver nicht ausliefert.
      REMOTE_FIXTURE_DIR=""
      # Absoluter Pfad fuer die SSH-Shell (mkdir, wp import, wp eval-file);
      # home-relativer Pfad fuer scp. Ist die SFTP-Wurzel auf $HOME gechrootet,
      # sodass ein absoluter Shell-Pfad im scp ins Leere trifft ("No such file
      # or directory"); home-relativ loest auf jedem Standard-SFTP gegen $HOME
      # auf. Fuer h1-h4 belegt: der SFTP-Start ist ueberall $HOME, eine
      # home-relative .wpb-fixtures/-Angabe landet in $HOME/.wpb-fixtures — also
      # genau da, wohin REMOTE_FIXTURE_DIR zeigt. Der relative Teil ist konstant,
      # weil REMOTE_FIXTURE_DIR immer auf /.wpb-fixtures endet.
      REMOTE_FIXTURE_REL=".wpb-fixtures"
      resolve_remote_fixture_dir() {
        [[ -n "$REMOTE_FIXTURE_DIR" ]] && return 0
        if [[ "$DRY_RUN" -eq 1 ]]; then
          REMOTE_FIXTURE_DIR='$HOME/.wpb-fixtures'
          return 0
        fi
        local home
        home="$(ssh -p "$TARGET_PORT" -o BatchMode=yes "$TARGET_SSH" -- \
                  'printf %s "$HOME"' 2>/dev/null | tr -d '\r' || true)"
        [[ -n "$home" ]] || die "Home-Verzeichnis auf '$HOST_KEY' nicht ermittelbar"
        REMOTE_FIXTURE_DIR="$home/.wpb-fixtures"
      }

      remote_fixture_path() {
        resolve_remote_fixture_dir
        printf '%s/%s' "$REMOTE_FIXTURE_DIR" "$1"
      }
      # Die eingespielte Datei enthaelt nach der Ersetzung den echten
      # Socket-Pfad. Sie geht deshalb in dasselbe Verzeichnis wie die Fixtures
      # (chmod 700, ausserhalb des Webroots) und wird danach entfernt.
      remote_conf_path() {
        resolve_remote_fixture_dir
        printf '%s/%s' "$REMOTE_FIXTURE_DIR" "$1"
      }
      # Nach jedem scp: der Transfer geht home-relativ ueber SFTP, genutzt wird
      # die Datei aber ueber den absoluten Shell-Pfad (wp import, wp eval-file).
      # Beide muessen auf dieselbe Datei zeigen. Liegt der SFTP-Start eines
      # Ziels wider Erwarten nicht in $HOME, landet der Transfer woanders und
      # der absolute Pfad ist leer — das soll hier hart abbrechen und nicht
      # spaeter als halber Import auffallen.
      assert_remote_fixture_present() {
        local name="$1"
        if ! run_cmd ssh -p "$TARGET_PORT" -o BatchMode=yes "$TARGET_SSH" -- \
             "test -f $(shell_quote "$REMOTE_FIXTURE_DIR/$name")"; then
          die "Uebertragene Datei '$name' liegt nicht unter $REMOTE_FIXTURE_DIR auf '$HOST_KEY'.
     Der home-relative scp-Zielpfad ($REMOTE_FIXTURE_REL/$name) und der absolute
     Shell-Pfad zeigen nicht auf dieselbe Stelle — der SFTP-Start dieses Ziels
     ist offenbar nicht \$HOME. Abbruch, bevor wp import/eval-file eine fehlende
     Datei benutzt."
        fi
      }
      push_conf() {
        local local_file="$1" name="$2"
        resolve_remote_fixture_dir
        run_cmd ssh -p "$TARGET_PORT" -o BatchMode=yes "$TARGET_SSH" -- \
          "mkdir -p $(shell_quote "$REMOTE_FIXTURE_DIR") && chmod 700 $(shell_quote "$REMOTE_FIXTURE_DIR")"
        run_cmd scp -P "$TARGET_PORT" -q "$local_file" \
          "$TARGET_SSH:$REMOTE_FIXTURE_REL/$name"
        assert_remote_fixture_present "$name"
      }
      drop_conf() {
        resolve_remote_fixture_dir
        run_cmd ssh -p "$TARGET_PORT" -o BatchMode=yes "$TARGET_SSH" -- \
          "rm -f $(shell_quote "$REMOTE_FIXTURE_DIR/$1")"
      }

      push_fixture() {
        local file="$1"
        resolve_remote_fixture_dir
        run_cmd ssh -p "$TARGET_PORT" -o BatchMode=yes "$TARGET_SSH" -- \
          "mkdir -p $(shell_quote "$REMOTE_FIXTURE_DIR") && chmod 700 $(shell_quote "$REMOTE_FIXTURE_DIR")"
        run_cmd scp -P "$TARGET_PORT" -q "$REPO_ROOT/fixtures/$file" \
          "$TARGET_SSH:$REMOTE_FIXTURE_REL/$file"
        assert_remote_fixture_present "$file"
      }
      ;;
    *)
      die "TARGET_${TARGET_KEY}_KIND='$TARGET_KIND' ist unbekannt (erlaubt: docker, ssh)"
      ;;
esac
}

TABLE_PREFIX=""
resolve_table_prefix() {
  [[ -n "$TABLE_PREFIX" ]] && return 0

  # Im Trockenlauf fuehrt run_cmd nichts aus und liefert keine Ausgabe; das
  # Praefix ist deshalb nicht ermittelbar. Statt abzubrechen wird der erwartete
  # Wert ANGENOMMEN — und ausdruecklich so benannt. Der Abgleich zwischen
  # tatsaechlichem und erwartetem Praefix findet im Trockenlauf nicht statt.
  if [[ "$DRY_RUN" -eq 1 ]]; then
    TABLE_PREFIX="$EXPECTED_PREFIX"
    warn "Praefix (dry-run, angenommen): $TABLE_PREFIX — nicht vom Ziel gelesen"
    return 0
  fi

  TABLE_PREFIX="$(wp config get table_prefix 2>/dev/null | tr -d '[:space:]' || true)"
  [[ -n "$TABLE_PREFIX" ]] \
    || die "Tabellen-Praefix nicht ermittelbar — existiert eine lesbare wp-config.php?"
  # WordPress laesst fuer das Praefix nur [A-Za-z0-9_] zu. Die Pruefung ist
  # zugleich die Absicherung fuer die Regex-Verwendung weiter unten: was diesen
  # Test besteht, enthaelt keine Metazeichen, die ein Muster aufbrechen koennten.
  [[ "$TABLE_PREFIX" =~ ^[A-Za-z0-9_]+$ ]] \
    || die "Tabellen-Praefix '$TABLE_PREFIX' enthaelt unerlaubte Zeichen"
}

# wp-config.php schreibbar? Auf manchen Managed-Zielen ist sie read-only.
# Ueber wp ermittelt, damit es fuer docker (Container) und ssh (Remote) gleich
# funktioniert.
wpb_wp_config_writable() {
  local p
  p="$(wp config path 2>/dev/null | tr -d '[:space:]\r' || true)"
  [[ -n "$p" ]] || return 1
  [[ "$(wp eval "echo is_writable('$p') ? '1' : '0';" 2>/dev/null | tr -d '[:space:]\r')" == "1" ]]
}

# Setzt eine Konstante in der wp-config.php auf den GEWUENSCHTEN Wert. Frueher
# wurde nur die Existenz geprueft — dann galt ein bereits vorbelegtes, aber
# ABWEICHENDES define() (ein Managed-Hoster liefert z.B. DISABLE_WP_CRON=false) still als
# erledigt. Jetzt zaehlt der Wert:
#   - Wert stimmt schon                          -> nichts tun (kein zweites
#     define(), das eine PHP-Notice gaebe; die Fixture bringt die Konstanten
#     ueber WORDPRESS_CONFIG_EXTRA mit).
#   - fehlt/abweichend, wp-config schreibbar     -> setzen.
#   - fehlt/abweichend, wp-config READ-ONLY      -> NICHT still uebergehen:
#     mit dem tatsaechlichen Wert warnen und weiterlaufen. Die Abweichung wird
#     ueber apply_host_defaults im host-state-JSON sichtbar (disable_wp_cron,
#     automatic_updater_disabled). Diese Konstanten sind Absicherungen gegen
#     Laufzeit-Seiteneffekte, deren fluechtige Ausgaben normalize_dump ohnehin
#     herausfiltert; die db_sha256 belegt die Neutralitaet.
# Auf schreibbarer wp-config bleibt ein Setzfehler ein echter Abbruch.
set_config_constant() {
  local name="$1" want="$2" cur
  cur="$(wp eval "echo defined('$name') ? var_export(constant('$name'), true) : '__UNDEF__';" 2>/dev/null | tr -d '[:space:]\r' || true)"
  [[ "$cur" == "$want" ]] && return 0
  if wp config set "$name" "$want" --raw --type=constant 2>/dev/null; then
    return 0
  fi
  if wpb_wp_config_writable; then
    die "Konstante $name konnte nicht auf '$want' gesetzt werden, obwohl wp-config.php schreibbar ist."
  fi
  local actual="$cur"; [[ "$actual" == "__UNDEF__" ]] && actual="undefiniert"
  warn "Konstante $name ist '$actual' (erwartet '$want') und nicht korrigierbar: wp-config.php read-only (Managed-Host). Weiter — die Abweichung erscheint im host-state. ACHTUNG: sie ist NICHT dump-neutral. Auf h3 hat genau dieser Fall (DISABLE_WP_CRON=false) dafuer gesorgt, dass der ActionScheduler seine Queue ueber wp-cron.php statt ueber admin-ajax.php abarbeitet; damit blieb admin_init und mit ihm WooCommerces Erstinstallations-Kette aus, und der woo-Dump wich um 23 Zeilen ab. Eine Abweichung hier kann den Inhalt veraendern — sie ist zu pruefen, nicht abzuhaken."
  return 0
}

# `wp option update` liefert einen Fehler, wenn der neue Wert dem bestehenden
# entspricht. Das ist kein Fehlerfall fuer uns — ein echtes Scheitern schon,
# deshalb wird der Ist-Wert geprueft statt den Fehler pauschal zu schlucken.
# Das Praefix wird einmal ermittelt und global gehalten: normalize_dump,
# freeze_dates und die Seitenpruefung brauchen es alle. `wp config get` ist ein
# eigener Aufruf (Container-Start bzw. SSH-Verbindung), deshalb gemerkt.
# Auf Shared Hosting legt das Panel die Datenbank an; der MySQL-User hat dort
# kein CREATE-DATABASE-Recht, wohl aber Rechte innerhalb der DB. Eine
# wp-config.php ist daher entweder schon da oder wird hier mit den Zugangsdaten
# aus .env erzeugt.
ensure_wp_config() {
  if wp config path >/dev/null 2>&1; then
    resolve_table_prefix
    [[ "$TABLE_PREFIX" == "$EXPECTED_PREFIX" ]] || die \
      "Vorhandene wp-config.php nutzt das Praefix '$TABLE_PREFIX', erwartet wird
     '$EXPECTED_PREFIX'. Das Praefix steht in jeder Zeile des DB-Dumps — mit
     abweichendem Praefix ist die Checksumme dieses Ziels nicht mit den
     uebrigen vergleichbar. Installation mit Praefix '$EXPECTED_PREFIX' neu
     anlegen oder wp-config.php entsprechend aendern."
    return 0
  fi

  log "wp-config.php anlegen (Praefix $EXPECTED_PREFIX)"
  [[ -n "$TARGET_DBNAME" && -n "$TARGET_DBUSER" ]] || die \
    "Ziel '$HOST_KEY' hat keine wp-config.php und in .env fehlen
     TARGET_${TARGET_KEY}_DBNAME / TARGET_${TARGET_KEY}_DBUSER."

  # Das DB-Passwort geht ueber STDIN, nie ueber argv: auf einem Shared-Host
  # stuende `--dbpass=...` sonst waehrend der Ausfuehrung in der Prozessliste
  # (dieselbe Gefahr wie beim Admin-Passwort, siehe set_admin_password).
  # `wp config create --prompt=dbpass` liest den Wert von der Standardeingabe;
  # docker- wie ssh-Wrapper reichen STDIN durch. run_cmd-Maskierung bleibt als
  # zweiter Schutz.
  printf '%s' "$TARGET_DBPASS" | wp config create \
    --dbname="$TARGET_DBNAME" \
    --dbuser="$TARGET_DBUSER" \
    --dbhost="$TARGET_DBHOST" \
    --dbprefix="$EXPECTED_PREFIX" \
    --skip-check \
    --prompt=dbpass
  TABLE_PREFIX=""
  resolve_table_prefix
}

# Ohne das laeuft WP-Cron per Loopback-Request. Nachgewiesen auf einem
# Testziel: WordPress rief sich selbst auf (User-Agent "WordPress/7.1",
# POST /wp-cron.php), was zweierlei kaputt macht.
#   1. Messung: WP-Cron haengt sich an einen zufaelligen HTTP-Request. Dessen
#      Laufzeit landet in der Auswertung und verschiebt ausgerechnet den p95 —
#      ein Ziel saehe langsamer aus, ohne langsamer zu sein.
#   2. Identitaet: die Loopback-Aufrufe rendern das Frontend und schreiben
#      dabei in die Datenbank (Block-Themes legen einen wp_navigation-Post an,
#      theme_mods_* bekommt custom_css_post_id). Die Checksumme driftet.
# Auto-Updates sind aus demselben Grund aus: ein Core-Update mitten in der
# Messreihe wuerde verschiedene WordPress-Versionen vergleichen.
harden_config() {
  log "Laufzeitverhalten festnageln (WP-Cron und Auto-Updates aus)"
  set_config_constant DISABLE_WP_CRON true
  set_config_constant AUTOMATIC_UPDATER_DISABLED true
}

set_option() {
  local name="$1" value="$2"
  shift 2
  if wp option update "$name" "$value" "$@" 2>/dev/null; then
    return 0
  fi
  local current want
  current="$(wp option get "$name" "$@" 2>/dev/null | tr -d '[:space:]' || true)"
  want="$(printf '%s' "$value" | tr -d '[:space:]')"
  [[ "$current" == "$want" ]] \
    || die "Option '$name' konnte nicht auf '$value' gesetzt werden (ist: '$current')"
}

# `wp db clean` bootet WordPress vollstaendig und scheitert auf einer noch
# nicht installierten Seite mit "The site you have requested is not installed"
# — genau der Zustand einer frisch im Panel angelegten Datenbank. Deshalb wird
# der Fall explizit unterschieden, statt den Fehler zu schlucken: ein echtes
# Rechteproblem soll weiterhin laut scheitern.

# --- HTTP-Sessions und Warenkorb --------------------------------------------
# Gemeinsam genutzt von collect.sh (Messung) und apply_host_defaults.sh
# (Verifikation). Bewusst hier und nicht doppelt: die Verifikation soll
# belegen, dass die Mess-URLs UNTER MESSBEDINGUNGEN ausliefern. Liefen beide
# mit eigener Anmelde- oder Warenkorb-Logik, pruefte die eine etwas anderes,
# als die andere misst — und der Beleg waere keiner.
WPB_CURL_CONNECT_TIMEOUT=10
WPB_CURL_MAX_TIME=30

# Zwei feste Produkte. Fest, damit alle vier Ziele denselben Warenkorb messen.
WPB_CART_SKU_1="BM-0001"
WPB_CART_SKU_2="BM-0002"

JAR_DIR=""; JAR_ADMIN=""; JAR_CART=""; CART_NONCE=""
ADMIN_USER=""; ADMIN_PASSWORD=""

wpb_curl() {
  curl -sS --connect-timeout "$WPB_CURL_CONNECT_TIMEOUT" \
       --max-time "$WPB_CURL_MAX_TIME" "$@"
}

wpb_session_init() {
  [[ -n "$JAR_DIR" ]] && return 0
  JAR_DIR="$(mktemp -d "${TMPDIR:-/tmp}/wpb-session.XXXXXX")"
  JAR_ADMIN="$JAR_DIR/admin.txt"
  JAR_CART="$JAR_DIR/cart.txt"
  env_default WPB_ADMIN_USER 'benchmark'; ADMIN_USER="$ENV_VAL"
  env_require WPB_ADMIN_PASSWORD;         ADMIN_PASSWORD="$ENV_VAL"
}

wpb_session_cleanup() { [[ -n "$JAR_DIR" ]] && rm -rf "$JAR_DIR"; return 0; }

# Einmal anmelden, Cookie-Jar fuer alle auth=admin-URLs wiederverwenden.
wpb_login_admin() {
  wpb_session_init
  log "Admin-Session aufbauen"
  wpb_curl -c "$JAR_ADMIN" -b "$JAR_ADMIN" -o /dev/null \
    --data-urlencode "log=$ADMIN_USER" \
    --data-urlencode "pwd=$ADMIN_PASSWORD" \
    --data-urlencode "rememberme=forever" \
    --data-urlencode "wp-submit=Log In" \
    --data-urlencode "redirect_to=$TARGET_URL/wp-admin/" \
    "$TARGET_URL/wp-login.php" 2>/dev/null || true

  # Beweis ist nicht das Cookie, sondern dass /wp-admin/ wirklich 200 liefert.
  # Anonym antwortet es mit 302 auf die Anmeldeseite — genau das waere sonst
  # als "Admin-Seite" gemessen worden.
  local code
  code="$(wpb_curl -b "$JAR_ADMIN" -o /dev/null -w '%{http_code}' "$TARGET_URL/wp-admin/" 2>/dev/null || true)"
  [[ "$code" == "200" ]] || die \
    "Anmeldung fehlgeschlagen: /wp-admin/ antwortet mit '${code:-nichts}' statt 200.
     Ohne Session waeren alle auth=admin-Zeilen Weiterleitungen."
  ok "Admin-Session steht (/wp-admin/ liefert 200)"
}

wpb_fill_cart() {
  wpb_session_init
  log "Warenkorb fuellen (2 Positionen)"
  # Erst den Warenkorb lesen: die Store-API liefert den benoetigten Nonce als
  # Antwort-Header, und dabei entsteht die Session im Cookie-Jar.
  local headers
  headers="$(wpb_curl -c "$JAR_CART" -b "$JAR_CART" -D - -o /dev/null \
             "$TARGET_URL/wp-json/wc/store/v1/cart" 2>/dev/null || true)"
  CART_NONCE="$(printf '%s' "$headers" | grep -i '^nonce:' | head -1 | awk '{print $2}' | tr -d '\r' || true)"
  [[ -n "$CART_NONCE" ]] || die \
    "Store-API liefert keinen Nonce-Header.
     Ohne ihn nimmt WooCommerce keine Warenkorb-Aenderung an, und cart/checkout
     waeren leere Hinweisseiten."

  local sku pid
  for sku in "$WPB_CART_SKU_1" "$WPB_CART_SKU_2"; do
    pid="$(wpb_curl -b "$JAR_CART" "$TARGET_URL/wp-json/wc/store/v1/products?sku=$sku" 2>/dev/null \
           | python3 -c 'import json,sys
try:
    d = json.load(sys.stdin)
    print(d[0]["id"] if d else "")
except Exception:
    print("")' || true)"
    [[ -n "$pid" ]] || die "Produkt mit SKU '$sku' nicht gefunden — stammt der Seed aus fixtures/seed-woo.php?"
    wpb_curl -c "$JAR_CART" -b "$JAR_CART" -o /dev/null \
      -H "Nonce: $CART_NONCE" -H 'Content-Type: application/json' \
      --data "{\"id\":$pid,\"quantity\":1}" \
      "$TARGET_URL/wp-json/wc/store/v1/cart/add-item" 2>/dev/null || true
  done

  # Nachweisen, dass wirklich zwei Positionen drin sind. Ein leerer Warenkorb,
  # der als /cart/ durchgemessen wird, produziert stillschweigend Unsinn.
  #
  # Mit Cache-Umgehung (?_=<lauf-id>). Am h4-Konto belegt: LiteSpeed cacht
  # /wp-json/wc/store/v1/cart, obwohl die Antwort selbst `cache-control:
  # no-store` traegt. Die Kontrollabfrage bekam dadurch eine gespeicherte
  # leere Antwort und meldete "0 Positionen statt 2", waehrend der Warenkorb
  # tatsaechlich gefuellt war — derselbe Aufruf mit Umgehung lieferte 2.
  #
  # Geprueft wird hier der SITZUNGSZUSTAND, nicht die Auslieferung. collect.sh
  # bleibt unveraendert und misst weiterhin die blanken URLs, also genau das,
  # was ein Besucher bekommt.
  local count
  count="$(wpb_curl -b "$JAR_CART" "$TARGET_URL/wp-json/wc/store/v1/cart?_=$$" 2>/dev/null \
           | python3 -c 'import json,sys
try:
    print(len(json.load(sys.stdin).get("items", [])))
except Exception:
    print(0)' || echo 0)"
  [[ "$count" == "2" ]] || die \
    "Warenkorb enthaelt $count Positionen statt 2.
     cart und checkout wuerden dann eine Hinweisseite messen statt des Shops."
  ok "Warenkorb steht ($count Positionen)"
}
