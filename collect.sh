#!/usr/bin/env bash
#
# collect.sh — die eigentliche Messung.
#
#   ./collect.sh --phase=blog|woo --target=<env-key> \
#                --scenario=default|optimized [--run-id=<id>] [--dry-run]
#
# Dieses Skript misst und schreibt. Es veraendert nie eine Installation: kein
# Plugin, kein Cache-Flush, kein wp-Aufruf gegen das Ziel. Es spricht
# ausschliesslich HTTP.
#
# Das ist keine Kosmetik. Ein Messskript, das nebenbei etwas umstellt, misst
# beim zweiten Lauf etwas anderes als beim ersten. Und weil es nur HTTP
# braucht, laeuft es spaeter unveraendert von einem Mess-VPS aus — auch gegen
# Ziele, zu denen es keinen SSH-Zugang gibt.
#
# Einzige Ausnahme vom Nur-HTTP: es liest lokal die host-state-JSON des Ziels.
# Ohne dokumentierten Cache-Zustand ist eine Messung nicht auswertbar — man
# wuesste hinterher nicht, was man gemessen hat.
#
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT

# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
wpb_install_err_trap

# Feste Zeitgrenzen: ein haengendes Ziel darf den Lauf nicht blockieren.

usage() {
  cat <<'USAGE'
collect.sh — Messung durchfuehren und Rohdaten schreiben

  ./collect.sh --phase=blog|woo --target=<env-key> \
               --scenario=default|optimized [--run-id=<id>] [--dry-run]

Pflicht:
  --phase=blog|woo        waehlt config/urls-<phase>.txt
  --target=<env-key>      Schluessel aus .env
  --scenario=default|optimized   muss zu einer vorhandenen host-state-JSON passen

Optionen:
  --run-id=<id>           Kennung des Laufs (Default: UTC-Zeitstempel kompakt)
  --dry-run               nichts messen, nichts schreiben, nur zeigen
  -h, --help              diese Hilfe

Ergebnis: Anhang an data/raw/<phase>-<scenario>.csv
USAGE
}

# --- Argumente --------------------------------------------------------------
PHASE=""; TARGET=""; SCENARIO=""; RUN_ID=""; DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase=*)    PHASE="${1#*=}" ;;
    --target=*)   TARGET="${1#*=}" ;;
    --scenario=*) SCENARIO="${1#*=}" ;;
    --run-id=*)   RUN_ID="${1#*=}" ;;
    --phase|--target|--scenario|--run-id) die "Bitte --${1#--}=WERT schreiben (mit Gleichheitszeichen)" ;;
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
[[ "$TARGET" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]] || die "--target darf nur Buchstaben, Ziffern und _ enthalten"
[[ -z "$RUN_ID" || "$RUN_ID" =~ ^[A-Za-z0-9_-]+$ ]] || die "--run-id darf nur Buchstaben, Ziffern, - und _ enthalten"

TARGET_KEY="$(printf '%s' "$TARGET" | tr '[:lower:]' '[:upper:]')"
HOST_KEY="$(printf '%s' "$TARGET" | tr '[:upper:]' '[:lower:]')"

wpb_load_env
wpb_resolve_target_vars
# wpb_define_wp wird bewusst NICHT aufgerufen: dieses Skript spricht kein wp.

env_default WPB_REPEATS '5';            REPEATS="$ENV_VAL"
env_default WPB_REQUEST_PAUSE '0.25';   REQUEST_PAUSE="$ENV_VAL"

[[ "$REPEATS" =~ ^[0-9]+$ && "$REPEATS" -ge 1 ]] || die "WPB_REPEATS muss eine Zahl >= 1 sein"

COMMIT="$(script_commit)"
TS_ISO="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
[[ -n "$RUN_ID" ]] || RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"

URL_FILE="$REPO_ROOT/config/urls-${PHASE}.txt"
[[ -f "$URL_FILE" ]] || die "URL-Liste fehlt: config/urls-${PHASE}.txt"

HOST_STATE="$REPO_ROOT/data/derived/host-state/${HOST_KEY}-${PHASE}-${SCENARIO}.json"
OUT_CSV="$REPO_ROOT/data/raw/${PHASE}-${SCENARIO}.csv"
readonly CSV_HEADER='ts_iso,host_key,phase,commit,run_id,metric,url_key,value_ms,http_status'

# --- Cookie-Jars ------------------------------------------------------------
# Session, Anmeldung und Warenkorb kommen aus lib/common.sh und werden mit
# apply_host_defaults.sh geteilt: die Verifikation dort soll genau die
# Bedingungen herstellen, unter denen hier gemessen wird.
wpb_session_init
trap 'wpb_session_cleanup; cleanup' EXIT

# --- Vorbedingungen ---------------------------------------------------------
# Abbruch nur bei Fehlern, die den GANZEN Lauf entwerten. Ein einzelner
# fehlgeschlagener Request gehoert dagegen in die CSV, nicht in ein die.
check_preconditions() {
  [[ -f "$HOST_STATE" ]] || die \
    "Keine host-state-JSON fuer '$HOST_KEY' / '$PHASE' / '$SCENARIO'.
     Erwartet: ${HOST_STATE#$REPO_ROOT/}
     Ohne dokumentierten Cache-Zustand ist die Messung nicht auswertbar — man
     wuesste hinterher nicht, was gemessen wurde.
     Erst ./apply_host_defaults.sh --phase=$PHASE --target=$HOST_KEY --scenario=$SCENARIO"

  local code
  code="$(wpb_curl -o /dev/null -w '%{http_code}' "$TARGET_URL/" 2>/dev/null || true)"
  [[ "$code" =~ ^[23] ]] || die \
    "Ziel '$TARGET_URL' antwortet mit '${code:-nichts}'.
     Ein nicht erreichbares Ziel liefert nur Fehlerzeilen — der Lauf hat
     keinen Wert."
  ok "Ziel erreichbar (HTTP $code), host-state vorhanden"
}



# --- Messung ----------------------------------------------------------------
csv_line() {
  # ts_iso,host_key,phase,commit,run_id,metric,url_key,value_ms,http_status
  printf '%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
    "$TS_ISO" "$HOST_KEY" "$PHASE" "$COMMIT" "$RUN_ID" "$1" "$2" "$3" "$4" >> "$OUT_CSV"
}

# Ein Request. Schreibt zwei Zeilen (ttfb_ms, total_ms) und gibt niemals einen
# Fehler zurueck — ein einzelner Ausfall darf den Lauf nicht beenden. Er landet
# mit seinem http_status und leerem value_ms in der CSV und wird spaeter in der
# Auswertung gefiltert, nicht hier (Invariante 3).
measure_one() {
  local url_key="$1" path="$2" jar="$3" count_it="$4"
  local out rc code ttfb total

  # Kein leeres Array: `"${arr[@]}"` mit leerem Array bricht unter `set -u` in
  # bash 3.2 — der Version, die macOS mitbringt — mit "unbound variable" ab.
  # Der curl-Aufruf kam dadurch fuer alle anonymen URLs nie zustande, und in
  # der CSV standen lauter 000-Zeilen. Das saehe aus wie ein nicht erreichbarer
  # Hoster, war aber ein Skriptfehler.
  # `-b /dev/null` sendet keine Cookies und braucht keine Fallunterscheidung.
  [[ -n "$jar" ]] || jar=/dev/null

  out="$(wpb_curl -b "$jar" -o /dev/null \
         -w '%{http_code} %{time_starttransfer} %{time_total} %{size_download}' \
         "$TARGET_URL$path" 2>/dev/null)" && rc=0 || rc=$?

  [[ "$count_it" == "yes" ]] || return 0

  if [[ $rc -ne 0 || -z "$out" ]]; then
    # curl selbst gescheitert (Timeout, DNS, Verbindung). Zeile trotzdem
    # schreiben, damit der Ausfall in den Rohdaten sichtbar bleibt.
    csv_line ttfb_ms  "$url_key" "" "000"
    csv_line total_ms "$url_key" "" "000"
    return 0
  fi

  code="$(printf '%s' "$out" | awk '{print $1}')"
  ttfb="$(printf '%s' "$out" | awk '{printf "%.1f", $2 * 1000}')"
  total="$(printf '%s' "$out" | awk '{printf "%.1f", $3 * 1000}')"
  csv_line ttfb_ms  "$url_key" "$ttfb"  "$code"
  csv_line total_ms "$url_key" "$total" "$code"
}

run_measurements() {
  local need_admin=0 need_cart=0 url_key path auth cart

  # Sessions nur aufbauen, wenn die Liste sie ueberhaupt braucht.
  while IFS=$'\t' read -r url_key path auth cart _; do
    [[ -z "$url_key" || "$url_key" == \#* ]] && continue
    [[ "$auth" == "admin" ]] && need_admin=1
    [[ "$cart" == "yes"  ]] && need_cart=1
  done < "$URL_FILE"

  [[ "$need_admin" -eq 1 ]] && wpb_login_admin
  [[ "$need_cart"  -eq 1 ]] && wpb_fill_cart

  [[ -f "$OUT_CSV" ]] || { mkdir -p "$(dirname "$OUT_CSV")"; printf '%s\n' "$CSV_HEADER" > "$OUT_CSV"; }

  log "Messung: $REPEATS Requests je URL, davor je ein Warmlauf + ${WPB_CACHE_WARM_PAUSE}s Pause"
  local i jar n_urls=0
  while IFS=$'\t' read -r url_key path auth cart _; do
    [[ -z "$url_key" || "$url_key" == \#* ]] && continue
    n_urls=$((n_urls + 1))

    jar=""
    [[ "$auth" == "admin" ]] && jar="$JAR_ADMIN"
    [[ "$cart" == "yes"  ]] && jar="$JAR_CART"

    # Warmlauf, nicht gezaehlt: der erste Request auf eine URL faellt oft aus
    # dem Rahmen (Opcache, Cache-Aufbau) und wuerde den p95 verzerren.
    measure_one "$url_key" "$path" "$jar" "no"

    # Der ungezaehlte Warmlauf allein reicht nicht: LiteSpeed schreibt den
    # Cache-Eintrag asynchron, die ersten gezaehlten Requests liefen sonst noch
    # uncached und zoegen den p50 nach oben — bei jedem Anbieter unterschiedlich
    # stark, also genau entlang der Achse, die verglichen werden soll.
    # Einheitlich fuer alle URLs, auch die nicht cachebaren: eine Ausnahme pro
    # url_key waere eine Annahme darueber, was der Hoster cacht, und diese
    # Annahme unterscheidet sich zwischen den Anbietern.
    sleep "$WPB_CACHE_WARM_PAUSE"

    for ((i = 1; i <= REPEATS; i++)); do
      # Sequenziell, nicht parallel: gleichzeitige Requests messen die eigene
      # Leitung, nicht den Hoster.
      measure_one "$url_key" "$path" "$jar" "yes"
      sleep "$REQUEST_PAUSE"
    done
    printf '    %-14s %s\n' "$url_key" "$path" >&2
  done < "$URL_FILE"

  ok "$n_urls URLs gemessen, $((n_urls * REPEATS * 2)) Zeilen angehaengt"
}

# --- Ablauf -----------------------------------------------------------------
log "Ziel=$HOST_KEY  Phase=$PHASE  Szenario=$SCENARIO  run_id=$RUN_ID  Commit=$COMMIT"
[[ "$COMMIT" == *-dirty || "$COMMIT" == nocommit ]] \
  && warn "Skriptstand ist nicht rekonstruierbar ($COMMIT) — nicht publikationsfaehig"

if [[ "$DRY_RUN" -eq 1 ]]; then
  log "[dry-run] URL-Liste: config/urls-${PHASE}.txt"
  awk -F'\t' '!/^#/ && NF>=4 {printf "    %-14s %-38s auth=%-6s cart=%s\n", $1,$2,$3,$4}' "$URL_FILE" >&2
  log "[dry-run] Ziel: $TARGET_URL"
  log "[dry-run] host-state erwartet: ${HOST_STATE#$REPO_ROOT/}"
  log "[dry-run] Anhang an: ${OUT_CSV#$REPO_ROOT/}"
  log "[dry-run] es wird nichts gemessen und nichts geschrieben"
  exit 0
fi

check_preconditions
run_measurements

printf '\n'
printf 'run_id    %s\n' "$RUN_ID"
printf 'ziel      %s (%s)\n' "$HOST_KEY" "$TARGET_URL"
printf 'phase     %s / %s\n' "$PHASE" "$SCENARIO"
printf 'rohdaten  %s\n' "${OUT_CSV#$REPO_ROOT/}"
printf 'zeilen    %s\n' "$(($(wc -l < "$OUT_CSV") - 1))"
printf '\n'
log "Rohdaten sind append-only: nie sortieren, nie bearbeiten, nie Zeilen entfernen."

# Erreicht nur ein Lauf, der bis hierher gekommen ist. Der EXIT-Trap in
# lib/common.sh wertet das aus: ohne dieses Flag gilt der Lauf als abgestuerzt.
WPB_DONE=1
