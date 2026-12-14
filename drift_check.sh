#!/usr/bin/env bash
#
# drift_check.sh — hat sich der Auslieferungszustand seit Reihenstart geaendert?
#
#   ./drift_check.sh [--phase=blog|woo] [--scenario=default] [--no-wait]
#                    [--targets="h1 h2 h3 h4"] [--out=FILE]
#                    [--state-dir=DIR]
#
# Hintergrund: am 24.09.2026 hat Imunify360 sein WordPress-Plugin flottenweit
# ausgerollt und damit h4s ungecachten Pfad um ~10 % verlangsamt — mitten in
# einer laufenden Messwoche. Aufgefallen ist das erst bei der Auswertung am
# Ende. Dieses Skript meldet so etwas am naechsten Morgen.
#
# Geprueft wird je Ziel gegen die host-state-JSON vom Reihenstart:
#   - WordPress-Core-Version
#   - PHP-Version
#   - aktive Plugins mit Version
# Dazu gegen den FESTEN Sollwert en_US (nicht gegen die Referenzdatei, damit
# ein versehentlich falsch erfasster Reihenstart ihn nicht legalisiert):
#   - get_locale()
#   - Paketsprache des Cores ($wp_local_package). Am 22.09.2026 hat ein Hoster beim
#     Auto-Update das deutsche Paket gezogen; die Default-Kategorie hiess danach
#     "Allgemein" und der Dump wich um 5121 Zeilen ab.
# Auf h4 zusaetzlich gegen den committeten Auslieferungsstandard:
#   - cache-rest        (cache-rest=1 war die Ursache des Totalausfalls 20.09.)
#   - Objektcache an    und Socket-Pfad gegen die .env
#
# Die Referenz ist die host-state-JSON, die apply_host_defaults.sh bei jedem
# Reihenstart neu schreibt. Eine Neuprovisionierung setzt den Vergleichspunkt
# damit automatisch nach und meldet keine Schein-Drift.
#
# EINSCHRAENKUNG PHP-Version: verglichen wird, was `wp eval PHP_VERSION` und
# die CLI melden — dieselbe Quelle, aus der die Referenz stammt. Ein echter
# Web-Wert waere read-only nur ueber eine Datei im Webroot zu bekommen. Ein
# Versionswechsel des Hosters bewegt beide Werte, der Zweck ist damit erfuellt;
# eine Abweichung ausschliesslich im Web-SAPI saehe dieses Skript nicht.
#
# Schreibt das Ergebnis als JSON. report_daily.py liest nur diese Datei und
# spricht weiterhin selbst kein Ziel an — ein nicht erreichbares Ziel darf den
# Tagesreport nicht kippen.
#
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT
# shellcheck source=lib/common.sh
source "$REPO_ROOT/lib/common.sh"
wpb_install_err_trap

PHASE=""; SCENARIO="default"; OUT=""; NO_WAIT=0
TARGETS="h1 h2 h3 h4"
STATE_DIR="$REPO_ROOT/data/derived/host-state"
WAIT_MAX=420          # s — eine Messrunde dauert ~110 s, das ist reichlich Luft
WAIT_STEP=15

for a in "$@"; do
  case "$a" in
    --phase=*)     PHASE="${a#*=}" ;;
    --scenario=*)  SCENARIO="${a#*=}" ;;
    --targets=*)   TARGETS="${a#*=}" ;;
    --out=*)       OUT="${a#*=}" ;;
    --state-dir=*) STATE_DIR="${a#*=}" ;;
    --no-wait)     NO_WAIT=1 ;;
    -h|--help)     sed -n '2,36p' "$0"; exit 0 ;;
    *) die "Unbekanntes Argument '$a'" ;;
  esac
done

# Phase aus der juengsten nicht-leeren Rohdatei ableiten, wenn nicht gesetzt.
# So muss der Aufrufer nicht wissen, welche Phase gerade laeuft.
if [[ -z "$PHASE" ]]; then
  newest=""
  for f in "$REPO_ROOT"/data/raw/*.csv; do
    [[ -f "$f" ]] || continue
    [[ "$(wc -l < "$f")" -gt 1 ]] || continue
    [[ -z "$newest" || "$f" -nt "$newest" ]] && newest="$f"
  done
  [[ -n "$newest" ]] || die "Keine Rohdaten in data/raw — Phase nicht ableitbar, --phase= setzen."
  base="$(basename "$newest" .csv)"
  PHASE="${base%%-*}"; SCENARIO="${base#*-}"
fi
[[ "$PHASE" == "blog" || "$PHASE" == "woo" ]] || die "Phase '$PHASE' unbekannt"
OUT="${OUT:-$REPO_ROOT/data/derived/drift/$(date -u +%F).json}"

# Nicht waehrend einer Messrunde pruefen: die wp-cli-Aufrufe kosten auf dem Ziel
# CPU und koennten eine laufende Messung verzerren.
if [[ "$NO_WAIT" -eq 0 ]] && command -v systemctl >/dev/null 2>&1; then
  waited=0
  while [[ "$(systemctl --user is-active wpb-collect.service 2>/dev/null || echo unknown)" == "activating" ]] \
     || [[ "$(systemctl --user is-active wpb-collect.service 2>/dev/null || echo unknown)" == "active" ]]; do
    if (( waited >= WAIT_MAX )); then
      warn "Messrunde laeuft seit ${WAIT_MAX}s noch — Drift-Pruefung wird trotzdem gestartet"
      break
    fi
    sleep "$WAIT_STEP"; waited=$((waited + WAIT_STEP))
  done
fi

# lib/common.sh setzt DRY_RUN voraus (run_cmd). Ohne die Zuweisung scheitert
# jeder wp()-Aufruf an "unbound variable" — und die |&& true|-Absicherungen
# unten wuerden das als "Ziel nicht erreichbar" ausgeben statt als Fehler.
DRY_RUN=0

PROBE="$(mktemp "${TMPDIR:-/tmp}/wpb-drift.XXXXXX")"
trap 'rm -f "$PROBE"' EXIT

log "Drift-Pruefung, Phase '$PHASE', Szenario '$SCENARIO'"
for t in $TARGETS; do
  TARGET_KEY="$(printf '%s' "$t" | tr '[:lower:]' '[:upper:]')"
  HOST_KEY="$(printf '%s' "$t" | tr '[:upper:]' '[:lower:]')"
  wpb_load_env
  wpb_resolve_target_vars
  wpb_define_wp

  # Jeder Aufruf einzeln abgesichert: ein nicht erreichbares Ziel soll als
  # "nicht pruefbar" im Bericht stehen und nicht die Pruefung der anderen
  # abbrechen.
  v="$(wp core version 2>/dev/null | tr -d '[:space:]' || true)"
  printf '%s|wp_version|%s\n' "$HOST_KEY" "$v" >> "$PROBE"
  v="$(wp eval 'echo PHP_VERSION;' 2>/dev/null | tr -d '[:space:]' || true)"
  printf '%s|php_version|%s\n' "$HOST_KEY" "$v" >> "$PROBE"
  v="$(wp eval 'echo get_locale();' 2>/dev/null | tr -d '[:space:]' || true)"
  printf '%s|locale|%s\n' "$HOST_KEY" "$v" >> "$PROBE"
  v="$(wp core version --extra 2>/dev/null \
         | awk -F': *' '/^Package language/{print $2}' | tr -d '[:space:]' || true)"
  printf '%s|pkg_lang|%s\n' "$HOST_KEY" "$v" >> "$PROBE"
  while IFS=, read -r name version; do
    [[ -z "$name" || "$name" == "name" ]] && continue
    printf '%s|plugin|%s=%s\n' "$HOST_KEY" "$name" "$version" >> "$PROBE"
  done < <(wp plugin list --status=active --fields=name,version --format=csv 2>/dev/null || true)

  if [[ "$HOST_KEY" == "h4" ]]; then
    for o in cache-rest object object-host; do
      v="$(wp litespeed-option get "$o" 2>/dev/null | tr -d '[:space:]' || true)"
      printf '%s|lscwp|%s=%s\n' "$HOST_KEY" "$o" "$v" >> "$PROBE"
    done
  fi
done

mkdir -p "$(dirname "$OUT")"
PHASE="$PHASE" SCENARIO="$SCENARIO" STATE_DIR="$STATE_DIR" WPB_ROOT="$REPO_ROOT" \
PROBE="$PROBE" OUT="$OUT" TARGETS="$TARGETS" python3 - <<'PY'
import json, os, re, datetime

probe, out = os.environ["PROBE"], os.environ["OUT"]
phase, scen = os.environ["PHASE"], os.environ["SCENARIO"]
state_dir, root = os.environ["STATE_DIR"], os.environ["WPB_ROOT"]

cur = {}
for line in open(probe):
    host, field, val = line.rstrip("\n").split("|", 2)
    d = cur.setdefault(host, {"plugins": {}, "lscwp": {}})
    if field == "plugin":
        k, _, v = val.partition("="); d["plugins"][k] = v
    elif field == "lscwp":
        k, _, v = val.partition("="); d["lscwp"][k] = v
    else:
        d[field] = val

def env_value(key):
    try:
        for line in open(os.path.join(root, ".env")):
            m = re.match(r'\s*%s\s*=\s*"?([^"\n]*)"?' % re.escape(key), line)
            if m: return m.group(1)
    except OSError:
        pass
    return None

def lscwp_expected(name):
    """Sollwert aus dem committeten Auslieferungsexport, nicht aus dem Ziel."""
    p = os.path.join(root, "config", "host-defaults", "h4", "litespeed-options.txt")
    try:
        for line in open(p):
            m = re.match(r'\["%s",(.*)\]' % re.escape(name), line.strip())
            if m:
                raw = m.group(1).strip()
                return {"true": "1", "false": "0"}.get(raw, raw.strip('"'))
    except OSError:
        pass
    return None

report = {"ts_iso": datetime.datetime.now(datetime.timezone.utc)
                        .strftime("%Y-%m-%dT%H:%M:%SZ"),
          "phase": phase, "scenario": scen, "targets": {}}

for host in os.environ["TARGETS"].split():
    c = cur.get(host, {})
    entry = {"checked": False, "findings": [], "note": None}
    ref_path = os.path.join(state_dir, f"{host}-{phase}-{scen}.json")
    if not os.path.exists(ref_path):
        entry["note"] = f"keine Referenz {os.path.basename(ref_path)} — Reihenstart fehlt"
        report["targets"][host] = entry; continue
    if not c.get("wp_version"):
        entry["note"] = "Ziel nicht erreichbar oder wp-cli lieferte nichts"
        report["targets"][host] = entry; continue

    ref = json.load(open(ref_path))
    entry["checked"] = True
    entry["reference_ts"] = ref.get("ts_iso")

    def cmp(field, old, new):
        if old is None or new is None or str(old) != str(new):
            entry["findings"].append({"feld": field, "alt": old, "neu": new})

    cmp("wp_version", ref.get("wp_version"), c.get("wp_version"))
    cmp("php_version", ref.get("php_version"), c.get("php_version"))

    # Fester Sollwert, nicht aus der Referenzdatei.
    if c.get("locale") and c["locale"] != "en_US":
        entry["findings"].append({"feld": "locale", "alt": "en_US", "neu": c["locale"]})
    if c.get("pkg_lang") and c["pkg_lang"] != "en_US":
        entry["findings"].append({"feld": "core-Paketsprache", "alt": "en_US", "neu": c["pkg_lang"]})

    old_pl = {p["name"]: p.get("version") for p in ref.get("active_plugins") or []}
    new_pl = c.get("plugins", {})
    for name in sorted(set(old_pl) | set(new_pl)):
        if name not in new_pl:
            entry["findings"].append({"feld": f"plugin:{name}", "alt": old_pl[name], "neu": "(nicht mehr aktiv)"})
        elif name not in old_pl:
            entry["findings"].append({"feld": f"plugin:{name}", "alt": "(war nicht aktiv)", "neu": new_pl[name]})
        elif old_pl[name] != new_pl[name]:
            entry["findings"].append({"feld": f"plugin:{name}", "alt": old_pl[name], "neu": new_pl[name]})

    if host == "h4":
        for opt in ("cache-rest", "object"):
            exp = lscwp_expected(opt)
            got = c.get("lscwp", {}).get(opt)
            if exp is not None and got is not None and exp != got:
                entry["findings"].append({"feld": f"lscwp:{opt}", "alt": exp, "neu": got})
        exp_host = env_value("TARGET_H4_OBJECT_CACHE_SOCKET")
        got_host = c.get("lscwp", {}).get("object-host")
        if exp_host and got_host and exp_host != got_host:
            entry["findings"].append({"feld": "lscwp:object-host", "alt": exp_host, "neu": got_host})

    report["targets"][host] = entry

report["drift"] = any(t["findings"] for t in report["targets"].values())
report["unchecked"] = [h for h, t in report["targets"].items() if not t["checked"]]
with open(out, "w") as f:
    json.dump(report, f, indent=2, ensure_ascii=False)
    f.write("\n")
print(out)
PY

# Zusammenfassung. Ein Ziel, das nicht geprueft werden konnte, ist ausdruecklich
# KEIN gruenes Ergebnis — sonst meldet die Pruefung "keine Drift", nachdem sie
# nichts geprueft hat.
read -r n u < <(python3 -c "
import json; d=json.load(open('$OUT'))
print(sum(len(t['findings']) for t in d['targets'].values()), len(d['unchecked']))")
if [[ "$u" != "0" ]]; then
  warn "$u von $(echo $TARGETS | wc -w) Zielen NICHT pruefbar — siehe $OUT"
  [[ "$n" != "0" ]] && warn "zusaetzlich $n Abweichung(en)"
  exit 2
elif [[ "$n" != "0" ]]; then
  warn "$n Abweichung(en) — siehe $OUT"
  exit 1
else
  ok "Keine Drift, alle $(echo $TARGETS | wc -w) Ziele geprueft"
fi
