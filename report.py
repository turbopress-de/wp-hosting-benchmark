#!/usr/bin/env python3
"""Auswertung der Rohdaten.

  ./report.py [--phase=blog|woo] [--scenario=default|optimized]
              [--bucket=none|hour|day] [--out=<pfad>]

Liest ausschliesslich data/raw/, schreibt ausschliesslich nach data/derived/.
Eine Rohdatei wird nie veraendert (Invariante 3).

Nur Standardbibliothek: das Repo soll ohne Setup laufen. Wer die Zahlen
nachrechnen will, braucht nichts zu installieren.

PERZENTILMETHODE
================
p50 und p95 werden per **linearer Interpolation zwischen den benachbarten
Raengen** berechnet — dieselbe Methode wie `numpy.percentile` in der
Voreinstellung und `statistics.quantiles(method="inclusive")`:

    k = (n - 1) * p / 100
    liegt k zwischen zwei Raengen, wird zwischen deren Werten gewichtet

Die Methode ist Teil der Messmethode, nicht eine Implementierungslaune. Wer sie
aendert, macht alle frueher publizierten Aggregate unvergleichbar; das gehoert
in einen eigenen Commit mit Begruendung.

Bewusst NICHT nearest-rank: bei kleinem n springt nearest-rank in groben
Stufen, und gerade der p95 wuerde je nach Stichprobenzahl auf einen anderen
Einzelwert zeigen.

WAS HIER NICHT BERECHNET WIRD
=============================
Kein Mittelwert, keine Standardabweichung — weder berechnet noch gespeichert
noch ausgegeben (Invariante 2). Response-Zeiten sind rechtsschief; ein
Mittelwert zeigt nichts, was p50 und p95 nicht besser zeigen, verleitet aber
zu falschen Aussagen. Wer eine weitere Kennzahl braucht, bekommt ein weiteres
Perzentil.

Das MAXIMUM ist seit docs/auswertungsplan.md eine Ausnahme: Abschnitt 4.2
verlangt es ausdruecklich, und A3 stuetzt sich darauf. Frueher stand hier
"kein min, kein max"; das galt fuer die Aggregatausgabe und gilt dort weiter.
Der Unterschied ist begruendet: ein Maximum ist ein tatsaechlich gemessener
Request, den ein Besucher so erlebt hat — anders als ein Mittelwert, der in
den Daten gar nicht vorkommt. Ein Minimum wird weiterhin nirgends berichtet.

`--selftest` prueft den Quelltext genau darauf, damit die Invariante nicht
davon abhaengt, dass beim naechsten Bearbeiten jemand daran denkt.
"""

import argparse
import csv
import hashlib
import json
import math
import random
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent
RAW_DIR = REPO_ROOT / "data" / "raw"
DERIVED_DIR = REPO_ROOT / "data" / "derived"
EXCLUDED_RUNS_FILE = REPO_ROOT / "config" / "excluded-runs.txt"

# --- Filterliste ------------------------------------------------------------
# Wie normalize_dump in provision.sh ist diese Liste Teil der Messmethode. Sie
# steht hier als benannte Konstanten und nicht verstreut im Code, damit eine
# Aenderung sichtbar ist. Aendert sie sich, sind alte Aggregate nicht mehr
# vergleichbar.
FILTER_DIRTY_COMMIT = "commit_nicht_rekonstruierbar"
FILTER_HTTP_STATUS = "http_status_nicht_200"
FILTER_VALUE_MISSING = "value_ms_leer_oder_nicht_numerisch"
FILTER_EXCLUDED_RUN = "run_id_in_excluded_runs"

FILTER_ORDER = (
    FILTER_DIRTY_COMMIT,
    FILTER_HTTP_STATUS,
    FILTER_VALUE_MISSING,
    FILTER_EXCLUDED_RUN,
)

# --- Schwellen --------------------------------------------------------------
# Unter dieser Stichprobenzahl wird eine Zeile ausgegeben, aber als low_n
# markiert. Weglassen waere schlechter: eine fehlende Zeile faellt niemandem
# auf, eine markierte schon.
MIN_N = 3

# Ziele, die keine Hoster sind. Fuer sie gilt die Plausibilitaetsgrenze nicht:
# die Fixture antwortet ueber die Loopback-Schnittstelle und darf schnell sein.
LOCAL_HOST_KEYS = ("local",)

# Ein p50 darunter ist auf einem echten Ziel kein Hosting-Ergebnis, sondern ein
# Messfehler — etwa eine Antwort aus einem Proxy davor.
MIN_PLAUSIBLE_P50_MS = 5.0

# Wird von einem host_key mehr als dieser Anteil gefiltert, ist die Messreihe
# fuer ihn nicht brauchbar.
MAX_FILTERED_SHARE = 0.5

CSV_HEADER = (
    "host_key,phase,scenario,url_key,metric,bucket,p50_ms,p95_ms,n,low_n"
).split(",")

PERCENTILE_METHOD = "lineare Interpolation zwischen benachbarten Raengen"


def die(msg):
    print("FEHLER: " + msg, file=sys.stderr)
    raise SystemExit(1)


def log(msg):
    print("==> " + msg, file=sys.stderr)


def percentile(values_sorted, p):
    """p-tes Perzentil, lineare Interpolation zwischen benachbarten Raengen."""
    if not values_sorted:
        return None
    if len(values_sorted) == 1:
        return values_sorted[0]
    k = (len(values_sorted) - 1) * (p / 100.0)
    lo = math.floor(k)
    hi = math.ceil(k)
    if lo == hi:
        return values_sorted[int(k)]
    # Gewichtung nach Abstand zu den beiden Raengen — keine Mittelwertbildung
    # ueber die Stichprobe, sondern Interpolation zwischen zwei Ordnungswerten.
    return values_sorted[lo] * (hi - k) + values_sorted[hi] * (k - lo)


def script_commit():
    try:
        out = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "rev-parse", "--short", "HEAD"],
            capture_output=True, text=True, timeout=10)
        h = out.stdout.strip()
        if not h:
            return "nocommit"
    except Exception:
        return "nocommit"
    try:
        # data/raw/ ausgenommen, gleiche Begruendung wie in lib/common.sh:
        # die Roh-CSVs werden committet und wachsen mit jedem Messlauf. Belegt
        # werden soll der Stand der Skripte, nicht der der Messdaten.
        dirty = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "status", "--porcelain",
             "--", ".", ":(exclude)data/raw"],
            capture_output=True, text=True, timeout=10).stdout.strip()
    except Exception:
        dirty = ""
    return h + "-dirty" if dirty else h


def load_excluded_runs():
    """run_ids aus config/excluded-runs.txt.

    Der einzige zulaessige Weg, einen Lauf nachtraeglich auszuschliessen.
    Rohdaten werden nie angefasst (Invariante 3).
    """
    excluded = {}
    if not EXCLUDED_RUNS_FILE.exists():
        return excluded
    for line in EXCLUDED_RUNS_FILE.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t", 1)
        excluded[parts[0].strip()] = parts[1].strip() if len(parts) > 1 else ""
    return excluded


def bucket_of(ts_iso, mode):
    """Zeitachse gemaess --bucket.

    Das Stundenprofil ist die wichtigste Auswertung der Reihe: Shared Hosting
    bricht abends ein, und genau das soll sichtbar werden. Deshalb ist die
    Zeitachse hier eine Gruppierungsachse wie jede andere und kein Anhaengsel.
    """
    if mode == "none":
        return ""
    dt = datetime.strptime(ts_iso, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    if mode == "hour":
        return "%02d" % dt.hour          # UTC-Stunde des Tages, Tagesprofil
    if mode == "day":
        return dt.strftime("%Y-%m-%d")   # Kalendertag, Drift ueber die Reihe
    die("unbekannter bucket: " + mode)


def read_raw(phase_filter, scenario_filter, excluded_runs):
    """Liest data/raw/ und zaehlt mit, was jeder Filter entfernt."""
    files = sorted(RAW_DIR.glob("*.csv"))
    if not files:
        die("Keine Rohdaten in data/raw/. Erst ./collect.sh ausfuehren.")

    inputs = []
    rows = []
    counts = {k: 0 for k in FILTER_ORDER}
    total = 0
    per_host_total = {}
    per_host_filtered = {}

    for path in files:
        raw_bytes = path.read_bytes()
        with path.open(newline="", encoding="utf-8") as fh:
            reader = csv.DictReader(fh)
            file_rows = 0
            for row in reader:
                file_rows += 1
                total += 1
                host = (row.get("host_key") or "").strip()
                per_host_total[host] = per_host_total.get(host, 0) + 1

                if phase_filter and row.get("phase") != phase_filter:
                    continue
                if scenario_filter:
                    # Das Szenario steckt im Dateinamen, nicht in der Zeile:
                    # der kanonische Header kennt es nicht.
                    if not path.stem.endswith("-" + scenario_filter):
                        continue

                dropped = None
                commit = (row.get("commit") or "").strip()
                if commit.endswith("-dirty") or commit == "nocommit":
                    dropped = FILTER_DIRTY_COMMIT
                elif (row.get("http_status") or "").strip() != "200":
                    dropped = FILTER_HTTP_STATUS
                else:
                    value = (row.get("value_ms") or "").strip()
                    try:
                        row["_value"] = float(value)
                    except ValueError:
                        dropped = FILTER_VALUE_MISSING
                    else:
                        if (row.get("run_id") or "").strip() in excluded_runs:
                            dropped = FILTER_EXCLUDED_RUN

                if dropped:
                    counts[dropped] += 1
                    per_host_filtered[host] = per_host_filtered.get(host, 0) + 1
                    continue

                # Szenario aus dem Dateinamen: <phase>-<scenario>.csv
                row["_scenario"] = path.stem.split("-", 1)[1] if "-" in path.stem else ""
                rows.append(row)

        inputs.append({
            "file": str(path.relative_to(REPO_ROOT)),
            "rows": file_rows,
            "sha256": hashlib.sha256(raw_bytes).hexdigest(),
        })

    return rows, inputs, counts, total, per_host_total, per_host_filtered


def aggregate(rows, bucket_mode):
    groups = {}
    for row in rows:
        key = (
            row["host_key"], row["phase"], row["_scenario"],
            row["url_key"], row["metric"], bucket_of(row["ts_iso"], bucket_mode),
        )
        groups.setdefault(key, []).append(row["_value"])

    out = []
    for key in sorted(groups):
        values = sorted(groups[key])
        n = len(values)
        out.append({
            "host_key": key[0], "phase": key[1], "scenario": key[2],
            "url_key": key[3], "metric": key[4], "bucket": key[5],
            "p50_ms": round(percentile(values, 50), 1),
            "p95_ms": round(percentile(values, 95), 1),
            "n": n,
            "low_n": "true" if n < MIN_N else "false",
        })
    return out


def check_plausibility(agg, per_host_total, per_host_filtered):
    """Abbruch statt Warnung.

    Aus den bisherigen Funden gelernt: ein stiller Fallback sieht in den
    Rohdaten aus wie ein Messergebnis. Eine unbrauchbare Auswertung soll nicht
    wie eine brauchbare aussehen.
    """
    # 1) Ein host_key, von dem mehr als die Haelfte gefiltert wurde
    for host, total in sorted(per_host_total.items()):
        filtered = per_host_filtered.get(host, 0)
        if total and filtered / total > MAX_FILTERED_SHARE:
            die(
                "Von host_key '%s' wurden %d von %d Zeilen gefiltert (%.0f%%).\n"
                "     Ueber %.0f%% bedeutet, dass die Messreihe fuer dieses Ziel nicht\n"
                "     brauchbar ist — die verbleibenden Zeilen waeren eine Auswahl,\n"
                "     kein Messergebnis." % (
                    host, filtered, total, 100.0 * filtered / total,
                    100.0 * MAX_FILTERED_SHARE)
            )

    # 2) Asymmetrische Messung: einem Ziel fehlt eine url_key, die andere haben
    per_combo = {}
    for r in agg:
        per_combo.setdefault((r["phase"], r["scenario"]), {}) \
                 .setdefault(r["host_key"], set()).add(r["url_key"])
    for (phase, scenario), by_host in sorted(per_combo.items()):
        if len(by_host) < 2:
            continue
        union = set()
        for keys in by_host.values():
            union |= keys
        for host, keys in sorted(by_host.items()):
            missing = union - keys
            if missing:
                die(
                    "In %s/%s fehlen bei host_key '%s' die url_keys: %s\n"
                    "     Andere Ziele derselben Kombination haben sie. Damit waeren die\n"
                    "     Hoster nicht vergleichbar — verglichen wuerden verschiedene\n"
                    "     Seitenmengen." % (phase, scenario, host, ", ".join(sorted(missing)))
                )

    # 3) Unplausibel schnelle Antworten auf einem echten Ziel
    for r in agg:
        if r["host_key"] in LOCAL_HOST_KEYS:
            continue
        if r["p50_ms"] < MIN_PLAUSIBLE_P50_MS:
            die(
                "p50 von %.1f ms bei %s / %s / %s / %s liegt unter %.1f ms.\n"
                "     Das ist kein Hosting-Ergebnis, sondern ein Messfehler — etwa eine\n"
                "     Antwort aus einem Proxy vor dem Ziel." % (
                    r["p50_ms"], r["host_key"], r["phase"], r["url_key"],
                    r["metric"], MIN_PLAUSIBLE_P50_MS)
            )


def write_csv(agg, path):
    with path.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=CSV_HEADER)
        writer.writeheader()
        for r in agg:
            writer.writerow({k: r[k] for k in CSV_HEADER})


def write_markdown(agg, path, bucket_mode):
    """Lesbare Tabelle je Phase, Szenario, Metrik und Bucket.

    url_key als Zeilen, host_key als Spalten, Zellen "p50 / p95 (n)".
    Das ist die Vorlage fuer den Artikel.
    """
    combos = {}
    hosts = sorted({r["host_key"] for r in agg})
    for r in agg:
        combos.setdefault((r["phase"], r["scenario"], r["metric"], r["bucket"]), []).append(r)

    lines = [
        "# Aggregat (bucket=%s)" % bucket_mode,
        "",
        "Ausgewiesen sind ausschliesslich p50, p95 und n (Invariante 2).",
        "Zellen: `p50 / p95 (n)` in Millisekunden. `!` markiert n < %d." % MIN_N,
        "",
        "Perzentilmethode: %s." % PERCENTILE_METHOD,
        "",
    ]
    for key in sorted(combos):
        phase, scenario, metric, bucket = key
        title = "## %s / %s / %s" % (phase, scenario, metric)
        if bucket:
            title += " / %s" % bucket
        lines += [title, ""]
        lines.append("| url_key | " + " | ".join(hosts) + " |")
        lines.append("|---" * (len(hosts) + 1) + "|")
        by_url = {}
        for r in combos[key]:
            by_url.setdefault(r["url_key"], {})[r["host_key"]] = r
        for url_key in sorted(by_url):
            cells = []
            for host in hosts:
                r = by_url[url_key].get(host)
                if r is None:
                    cells.append("—")
                else:
                    mark = " !" if r["low_n"] == "true" else ""
                    cells.append("%.1f / %.1f (%d)%s" % (r["p50_ms"], r["p95_ms"], r["n"], mark))
            lines.append("| " + url_key + " | " + " | ".join(cells) + " |")
        lines.append("")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_manifest(path, inputs, counts, total, kept, agg, bucket_mode, excluded_runs):
    """Ohne dieses Manifest ist eine publizierte Zahl nicht auf ihre Rohdaten
    zurueckfuehrbar."""
    low_n_groups = sum(1 for r in agg if r["low_n"] == "true")
    manifest = {
        "ts_iso": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "report_commit": script_commit(),
        "inputs": inputs,
        "rows_total": total,
        "rows_filtered": {k: counts[k] for k in FILTER_ORDER},
        "rows_kept": kept,
        "groups": len(agg),
        "groups_low_n": low_n_groups,
        "percentile_method": PERCENTILE_METHOD,
        "min_n": MIN_N,
        "bucket": bucket_mode,
        "excluded_runs": excluded_runs,
    }
    path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
                    encoding="utf-8")
    return manifest


# --- Selbsttest -------------------------------------------------------------
# Invariante 2 soll nicht davon abhaengen, dass beim naechsten Bearbeiten
# jemand daran denkt. Zeilen mit dem Marker NOSCAN werden uebersprungen —
# sonst faende die Pruefung ihre eigenen Muster. Der Marker ist ein
# Leitplanken-Ausweis, keine Sicherheitsgrenze.
def selftest():
    source = Path(__file__).read_text(encoding="utf-8").splitlines()
    patterns = [
        (r"statistics\s*\.\s*mean", "statistics.mean"),                    # NOSCAN
        (r"\bmean\s*\(", "mean(")   ,                                      # NOSCAN
        (r"sum\s*\([^\n]*\)\s*/\s*len\s*\(", "sum(...)/len(...)"),         # NOSCAN
        (r"\bavg\b", "avg"),                                               # NOSCAN
        (r"\bfmean\b", "fmean"),                                           # NOSCAN
    ]
    findings = []
    for lineno, line in enumerate(source, 1):
        if "NOSCAN" in line:
            continue
        for rx, label in patterns:
            if re.search(rx, line):
                findings.append("  Zeile %d: %s  ->  %s" % (lineno, label, line.strip()))
    if findings:
        die("Selbsttest fehlgeschlagen — Invariante 2 verlangt p50/p95/n, "
            "keinen Mittelwert:\n" + "\n".join(findings))
    print("Selbsttest bestanden: kein Mittelwert im Quelltext "
          "(%d Zeilen geprueft, %d Muster)." % (len(source), len(patterns)))


# ============================================================================
# Auswertung nach docs/auswertungsplan.md (praeregistriert, Tag
# praereg-woo-2026-09-28). Die Konstanten hier sind der Plan in Code; wer sie
# aendert, aendert die praeregistrierte Methode und braucht dafuer einen
# datierten Nachtrag im Plan.
# ============================================================================

SEGMENTS_FILE = REPO_ROOT / "config" / "segments.txt"

# Abschnitt 2: Auswertungsfenster. Teiltage davor und danach gehen nicht ein.
PLAN_WINDOWS = {
    "blog": ("2026-09-21T00:00:00Z", "2026-09-27T23:59:59Z"),
    "woo":  ("2026-09-29T00:00:00Z", "2026-10-05T23:59:59Z"),
}

# Abschnitt 5: Gruppierung nach der Anwendung, nicht nach dem Hoster. Cachebar
# heisst: ein Seitencache DUERFTE die URL ohne Sitzungsbezug ausliefern. Ob ein
# Ziel einen hat, ist Ergebnis und nicht Kriterium.
PLAN_GROUPS = {
    "blog": {
        "cachebar":       ("archive", "feed", "home", "single"),
        "nicht cachebar": ("admin",),
    },
    "woo": {
        "cachebar":       ("archive", "feed", "home", "product", "product_cat",
                           "shop", "single"),
        "nicht cachebar": ("admin", "cart", "checkout", "my_account"),
        "Kauf-Funnel":    ("cart", "checkout", "my_account"),
    },
}
PLAN_GROUP_ORDER = {
    "blog": ("cachebar", "nicht cachebar"),
    "woo":  ("cachebar", "nicht cachebar", "Kauf-Funnel"),
}

PLAN_SLOW_MS = 1000.0          # Abschnitt 4.2: Anzahl Requests ueber 1000 ms
# Abschnitt 4.3 plus Nachtrag 3 vom 2026-09-28. Der Plan nannte urspruenglich
# 96 Runden je Tag (24 h / 15 min). Tatsaechlich liefert OnUnitActiveSec=15min
# systematisch 95: der Abstand zaehlt ab dem ENDE des vorigen Laufs, die
# Laufzeit einer Runde summiert sich also auf. In der blog-Woche waren es an
# jedem der sieben Tage genau 95 — das ist eine Eigenschaft der Messstation und
# kein Ausfall. Die Taktung wird waehrend der woo-Reihe nicht umgestellt.
PLAN_ROUNDS_PER_DAY = 95
PLAN_BOOTSTRAP_REPS = 10000    # Abschnitt 7
PLAN_BOOTSTRAP_SEED = 20260928 # fest, damit zwei Laeufe dasselbe liefern
# Abschnitt 7 plus Nachtrag 2 vom 2026-09-28: der Plan liess offen, worauf sich
# die "relative Differenz von mindestens 10 %" bezieht. Festgelegt ist jetzt der
# Faktor (Median des langsameren / Median des schnelleren) >= 1,10. Das ist
# dieselbe Einheit wie die berichteten Faktoren und entspricht rechnerisch einer
# relativen Differenz von 10 % bezogen auf den KLEINEREN der beiden Mediane.
PLAN_MIN_FACTOR = 1.10

# Abschnitt 6, A4. Halboffene Intervalle [von, bis) in UTC-Stunden.
PLAN_EVENING_UTC = (16, 20)    # 18-22 Uhr MESZ
PLAN_NIGHT_UTC = (0, 4)        # 02-06 Uhr MESZ

# Abschnitt 8.2: wiederkehrendes Muster bei h3. Stabilitaetswerte werden mit
# UND ohne dieses Fenster ausgewiesen, Hauptwert ist der MIT Fenster.
PLAN_MAINT_HOST = "h3"
PLAN_MAINT_HOUR_UTC = 2        # 02:00-03:00 UTC
# Nachtrag 5: in der woo-Phase reicht das Muster bei h3 bis 04:00 UTC (das
# Stundenprofil zeigt 02 und 03 erhoeht). Ausgewiesen wird beides, die
# Planvariante bleibt unveraendert, die beobachtete kommt als zusaetzliche
# Zeile dazu.
PLAN_MAINT_OBSERVED_UTC = (2, 4)

# Explorative Cron-Auswertung, ausdruecklich keine Kernaussage. h4 nach
# Nachtrag 4: System-Cron in den Minuten 1, 6, ..., 56 plus jeweils die
# Folgeminute. h3 nach Nachtrag 5 (nachtraegliche Erweiterung): serverseitiger
# Cron zur vollen Stunde, Minuten 00 und 01.
PLAN_CRON_MINUTES = {
    "h3": ("Nachtrag 5, nachtraegliche Erweiterung", frozenset((0, 1))),
    "h4": ("Nachtrag 4", frozenset(m for m in range(60) if m % 5 in (1, 2))),
}

# Taegliche Drift-Pruefungen. Sie entstehen auf der Messstation unter
# data/derived/drift/ (gitignored). Die Fassungen der woo-Reihe liegen als
# Beleg zusaetzlich unter docs/evidence/drift/, damit ein frischer Klon die
# Auswertung byte-gleich reproduziert. Der erste Ordner mit JSON-Dateien gilt.
DRIFT_DIRS = (REPO_ROOT / "data" / "derived" / "drift",
              REPO_ROOT / "docs" / "evidence" / "drift")


def drift_dir():
    for d in DRIFT_DIRS:
        if d.is_dir() and any(d.glob("*.json")):
            return d
    return None

# Abschnitt 3, Reihenfolge der Filter. Sie ist Teil der Methode: excluded-runs
# wird VOR der Statuspruefung angewandt, damit ein ausgeschlossener Lauf nicht
# zusaetzlich die Verfuegbarkeitszahl verzerrt.
PLAN_F_WINDOW = "ausserhalb_auswertungsfenster"
PLAN_F_DIRTY = "commit_nicht_rekonstruierbar"
PLAN_F_EXCLUDED = "run_id_in_excluded_runs"
PLAN_F_STATUS = "http_status_nicht_200"
PLAN_F_VALUE = "value_ms_leer_oder_nicht_numerisch"
PLAN_FILTER_ORDER = (PLAN_F_WINDOW, PLAN_F_DIRTY, PLAN_F_EXCLUDED,
                     PLAN_F_STATUS, PLAN_F_VALUE)


def load_segments():
    """Segmentgrenzen aus config/segments.txt (Abschnitt 8.1).

    Format wie excluded-runs.txt: <host>\t<ts_iso>\t<grund>. Der Zeitpunkt ist
    der Beginn des neuen Segments.
    """
    segs = {}
    if not SEGMENTS_FILE.exists():
        return segs
    for line in SEGMENTS_FILE.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) < 2:
            die("config/segments.txt: Zeile ohne Zeitpunkt: " + line)
        host = parts[0].strip()
        ts = parts[1].strip()
        grund = parts[2].strip() if len(parts) > 2 else ""
        try:
            datetime.strptime(ts, "%Y-%m-%dT%H:%M:%SZ")
        except ValueError:
            die("config/segments.txt: '%s' ist kein Zeitpunkt im Format "
                "YYYY-MM-DDTHH:MM:SSZ" % ts)
        segs.setdefault(host, []).append((ts, grund))
    for host in segs:
        segs[host].sort()
    return segs


def plan_read(phase, scenario, excluded_runs):
    """Rohdaten fuer die Planauswertung, Filter in der Reihenfolge Abschnitt 3.

    Liefert die behaltenen Zeilen, die Nicht-200-Zeilen getrennt (sie gehen
    nicht in die Zeitkennzahlen, werden aber als Verfuegbarkeit berichtet) und
    je Filter die entfernte Zeilenzahl.
    """
    w_von, w_bis = PLAN_WINDOWS[phase]
    path = RAW_DIR / ("%s-%s.csv" % (phase, scenario))
    if not path.exists():
        die("Rohdatei fehlt: %s" % path.relative_to(REPO_ROOT))

    raw_bytes = path.read_bytes()
    counts = {k: 0 for k in PLAN_FILTER_ORDER}
    kept = []
    nicht200 = []
    gesamt = 0

    with path.open(newline="", encoding="utf-8") as fh:
        for row in csv.DictReader(fh):
            gesamt += 1
            ts = (row.get("ts_iso") or "").strip()
            if not (w_von <= ts <= w_bis):
                counts[PLAN_F_WINDOW] += 1
                continue
            commit = (row.get("commit") or "").strip()
            if commit.endswith("-dirty") or commit == "nocommit":
                counts[PLAN_F_DIRTY] += 1
                continue
            if (row.get("run_id") or "").strip() in excluded_runs:
                counts[PLAN_F_EXCLUDED] += 1
                continue
            if (row.get("http_status") or "").strip() != "200":
                counts[PLAN_F_STATUS] += 1
                nicht200.append(row)
                continue
            try:
                row["_value"] = float((row.get("value_ms") or "").strip())
            except ValueError:
                counts[PLAN_F_VALUE] += 1
                continue
            kept.append(row)

    quelle = {
        "file": str(path.relative_to(REPO_ROOT)),
        "rows": gesamt,
        "sha256": hashlib.sha256(raw_bytes).hexdigest(),
    }
    return kept, nicht200, counts, gesamt, quelle


def plan_stats(values):
    """Kennzahlenblock nach Abschnitt 4.2. Kein Mittelwert, keine Streuung."""
    vs = sorted(values)
    n = len(vs)
    if n == 0:
        return None
    langsam = 0
    for v in vs:
        if v > PLAN_SLOW_MS:
            langsam += 1
    return {
        "p50_ms": percentile(vs, 50),
        "p95_ms": percentile(vs, 95),
        "p99_ms": percentile(vs, 99),
        "max_ms": vs[-1],
        "n": n,
        "ueber_1s": langsam,
        "ueber_1s_je_10k": langsam * 10000.0 / n,
    }


def plan_hour(ts_iso):
    return int(ts_iso[11:13])


def plan_day(ts_iso):
    return ts_iso[0:10]


def plan_index_runs(rows):
    """Bereitet je Ziel die Werte rundenweise auf.

    Rueckgabe: (werte_sortiert, {run_id: [(index, anzahl), ...]}). Der Index
    zeigt in die sortierte Werteliste — damit kostet ein Bootstrap-Zug nur noch
    Additionen auf einem Zaehlfeld statt ein Neusortieren der Stichprobe.
    """
    proben = {}
    for row in rows:
        proben.setdefault(row["run_id"], []).append(row["_value"])
    werte = sorted({v for vs in proben.values() for v in vs})
    idx = {v: i for i, v in enumerate(werte)}
    je_runde = {}
    for rid in sorted(proben):
        zaehler = {}
        for v in proben[rid]:
            i = idx[v]
            zaehler[i] = zaehler.get(i, 0) + 1
        je_runde[rid] = sorted(zaehler.items())
    return werte, je_runde


def plan_weighted_median(werte, je_runde, mult):
    """Median der Stichprobe, in der jede Runde `mult`-fach vorkommt.

    Dieselbe Interpolation wie percentile(..., 50) — der Bootstrap-Median muss
    nach derselben Methode gebildet werden wie der berichtete Punktwert, sonst
    liegt das Intervall systematisch neben dem Schaetzer.
    """
    acc = [0] * len(werte)
    gesamt = 0
    for rid, m in mult:
        rc = je_runde.get(rid)
        if not rc:
            continue
        for i, c in rc:
            add = c * m
            acc[i] += add
            gesamt += add
    if gesamt == 0:
        return None
    k = (gesamt - 1) * 0.5
    r_lo = math.floor(k)
    r_hi = math.ceil(k)
    lauf = 0
    v_lo = None
    v_hi = None
    for i, c in enumerate(acc):
        if c == 0:
            continue
        lauf += c
        if v_lo is None and lauf > r_lo:
            v_lo = werte[i]
        if lauf > r_hi:
            v_hi = werte[i]
            break
    if v_lo is None:
        v_lo = werte[-1]
    if v_hi is None:
        v_hi = werte[-1]
    if r_lo == r_hi:
        return v_lo
    return v_lo * (r_hi - k) + v_hi * (k - r_lo)


def plan_bootstrap(per_host_rows, reps=PLAN_BOOTSTRAP_REPS,
                   seed=PLAN_BOOTSTRAP_SEED):
    """Bootstrap-Mediane je Ziel, gezogen ueber RUNDEN (Abschnitt 7).

    Gezogen wird EIN Satz run_ids je Wiederholung, der fuer alle Ziele gilt.
    Das ist Absicht: dieselbe Runde misst alle vier Ziele nacheinander unter
    denselben Bedingungen. Ein unabhaengiger Zug je Ziel wuerde diese Paarung
    aufloesen und das Intervall der Differenz zu breit machen.

    Nicht ueber Einzelrequests: die 5 Requests einer Runde teilen Zeitpunkt und
    Last, sind also nicht unabhaengig. Ein Bootstrap darueber unterschaetzt die
    Unsicherheit.
    """
    aufbereitet = {}
    for host in sorted(per_host_rows):
        aufbereitet[host] = plan_index_runs(per_host_rows[host])
    alle_runden = sorted({rid for _, jr in aufbereitet.values() for rid in jr})
    k = len(alle_runden)
    if k == 0:
        return {}, 0
    rnd = random.Random(seed)
    out = {host: [] for host in aufbereitet}
    for _ in range(reps):
        zaehler = {}
        for _ in range(k):
            rid = alle_runden[rnd.randrange(k)]
            zaehler[rid] = zaehler.get(rid, 0) + 1
        mult = sorted(zaehler.items())
        for host, (werte, je_runde) in aufbereitet.items():
            out[host].append(plan_weighted_median(werte, je_runde, mult))
    return out, k


def plan_compare(p50_a, p50_b, boot_a, boot_b, name_a, name_b):
    """Vergleichsregel Abschnitt 7.

    "schneller" nur, wenn die relative Differenz mindestens 10 % betraegt UND
    das 95-%-Konfidenzintervall der Mediandifferenz die 0 ausschliesst. Sonst
    "gleichauf".

    Nachtrag 2 zum Plan legt den Nenner fest: massgeblich ist der Faktor
    (Median des langsameren / Median des schnelleren) >= 1,10. Das ist dieselbe
    Einheit wie die Spalte `faktor` und entspricht einer relativen Differenz von
    10 % bezogen auf den kleineren Median. `rel_prozent` wird deshalb ebenfalls
    auf den kleineren Median bezogen, damit Spalte und Regel zusammenpassen.
    """
    diffs = sorted(b - a for a, b in zip(boot_a, boot_b))
    ki_lo = percentile(diffs, 2.5)
    ki_hi = percentile(diffs, 97.5)
    diff = p50_b - p50_a
    langsam = p50_a if p50_a > p50_b else p50_b
    schnell = p50_b if p50_a > p50_b else p50_a
    faktor = (langsam / schnell) if schnell else float("inf")
    rel = abs(diff) / schnell if schnell else 0.0
    ki_ohne_null = (ki_lo > 0 and ki_hi > 0) or (ki_lo < 0 and ki_hi < 0)
    if faktor >= PLAN_MIN_FACTOR and ki_ohne_null:
        schneller = name_a if p50_a < p50_b else name_b
        urteil = "%s schneller" % schneller
    else:
        urteil = "gleichauf"
    return {
        "a": name_a, "b": name_b,
        "p50_a_ms": p50_a, "p50_b_ms": p50_b,
        "diff_ms": diff,
        "rel_prozent": 100.0 * rel,
        "faktor": faktor,
        "ki_lo_ms": ki_lo, "ki_hi_ms": ki_hi,
        "urteil": urteil,
    }


def plan_availability(kept, nicht200, phase):
    """Abschnitt 4.3: Anteil Nicht-200 und fehlende Runden je Ziel."""
    w_von, w_bis = PLAN_WINDOWS[phase]
    tage = sorted({plan_day(r["ts_iso"]) for r in kept})
    soll_runden = len(tage) * PLAN_ROUNDS_PER_DAY
    hosts = sorted({r["host_key"] for r in kept} | {r["host_key"] for r in nicht200})
    runden_gesamt = sorted({r["run_id"] for r in kept})
    out = []
    for host in hosts:
        ok = 0
        for r in kept:
            if r["host_key"] == host:
                ok += 1
        fehl = 0
        for r in nicht200:
            if r["host_key"] == host:
                fehl += 1
        gesamt = ok + fehl
        runden_host = {r["run_id"] for r in kept if r["host_key"] == host}
        out.append({
            "host_key": host,
            "requests_gesamt": gesamt,
            "nicht_200": fehl,
            "nicht_200_prozent": (100.0 * fehl / gesamt) if gesamt else 0.0,
            "runden_beobachtet": len(runden_host),
            "runden_soll": soll_runden,
            "runden_fehlend": soll_runden - len(runden_host),
            "tage": len(tage),
        })
    return out, tage, len(runden_gesamt)


def plan_segments_for(host, segs, w_von, w_bis):
    """Segmente eines Ziels als (name, von, bis_exklusiv, grund).

    Das volle Fenster steht IMMER an erster Stelle — der Plan nennt es den
    Hauptwert, die Segmente sind die Aufschluesselung dazu. Grenzen sind
    halboffen [von, bis): der Zeitpunkt der Aenderung gehoert in das NEUE
    Segment, sonst laege die Runde, in der die Aenderung greift, in beiden.
    """
    grenzen = [(ts, g) for ts, g in segs.get(host, []) if w_von < ts <= w_bis]
    out = [("volles Fenster", None, None, "")]
    if not grenzen:
        return out
    start = w_von
    grund = ""
    for ts, g in grenzen:
        out.append(("%s bis %s" % (start[:16], ts[:16]), start, ts, grund))
        start = ts
        grund = g
    out.append(("ab %s" % start[:16], start, None, grund))
    return out


# --- Ausgabe ----------------------------------------------------------------
# Deterministisch: keine Zeitstempel, keine Mengen-Iteration ohne sort. Zwei
# Laeufe muessen byte-gleiche Dateien erzeugen, sonst ist "reproduzierbar" in
# Abschnitt 12 nur eine Behauptung.

def _fmt(v):
    if v is None:
        return ""
    if isinstance(v, float):
        # Feste Stellenzahl statt gekuerzter Darstellung: eine Tabelle, in der
        # mal 1.5 und mal 6.02 steht, liest sich in einem Artikel schlecht, und
        # byte-gleiche Wiederholbarkeit ist so leichter zu pruefen.
        return "%.2f" % v
    return str(v)


def md_table(spalten, zeilen):
    out = ["| " + " | ".join(spalten) + " |",
           "|" + "|".join(["---"] * len(spalten)) + "|"]
    for z in zeilen:
        out.append("| " + " | ".join(_fmt(z.get(s, "")) for s in spalten) + " |")
    return "\n".join(out)


def plan_write_csv(pfad, spalten, zeilen):
    pfad.parent.mkdir(parents=True, exist_ok=True)
    with pfad.open("w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=spalten, extrasaction="ignore",
                           lineterminator="\n")
        w.writeheader()
        for z in zeilen:
            w.writerow({s: _fmt(z.get(s, "")) for s in spalten})


STAT_SPALTEN = ["host_key", "p50_ms", "p95_ms", "p99_ms", "max_ms", "n",
                "ueber_1s", "ueber_1s_je_10k"]
VGL_SPALTEN = ["a", "b", "p50_a_ms", "p50_b_ms", "diff_ms", "rel_prozent",
               "faktor", "ki_lo_ms", "ki_hi_ms", "urteil"]


def plan_group_rows(kept, phase, gruppe, metric="ttfb_ms",
                    stunden=None, host=None, von=None, bis=None,
                    stunde_aus=None):
    urls = PLAN_GROUPS[phase][gruppe]
    out = {}
    for r in kept:
        if r["metric"] != metric:
            continue
        if r["url_key"] not in urls:
            continue
        if host and r["host_key"] != host:
            continue
        if von and r["ts_iso"] < von:
            continue
        if bis and r["ts_iso"] >= bis:
            continue
        h = plan_hour(r["ts_iso"])
        if stunden and not (stunden[0] <= h < stunden[1]):
            continue
        if stunde_aus is not None:
            # Eine einzelne Stunde oder ein halboffenes Intervall [von, bis).
            if isinstance(stunde_aus, tuple):
                aus_von, aus_bis = stunde_aus
            else:
                aus_von, aus_bis = stunde_aus, stunde_aus + 1
            if aus_von <= h < aus_bis:
                continue
        out.setdefault(r["host_key"], []).append(r)
    return out


def plan_stats_table(per_host_rows):
    zeilen = []
    for host in sorted(per_host_rows):
        s = plan_stats([r["_value"] for r in per_host_rows[host]])
        if s is None:
            continue
        s["host_key"] = host
        zeilen.append(s)
    return zeilen


def plan_pairs(per_host_rows, reps, seed):
    """Alle Paare, paarweise Bootstrap-Vergleiche nach Abschnitt 7."""
    boot, n_runden = plan_bootstrap(per_host_rows, reps=reps, seed=seed)
    p50 = {}
    for host in sorted(per_host_rows):
        p50[host] = percentile(sorted(r["_value"] for r in per_host_rows[host]), 50)
    hosts = sorted(per_host_rows)
    out = []
    for i in range(len(hosts)):
        for j in range(i + 1, len(hosts)):
            a, b = hosts[i], hosts[j]
            out.append(plan_compare(p50[a], p50[b], boot[a], boot[b], a, b))
    return out, n_runden


def run_plan(phase, scenario, reps, seed, outdir):
    """Auswertung nach docs/auswertungsplan.md. Schreibt Markdown plus CSV."""
    w_von, w_bis = PLAN_WINDOWS[phase]
    excluded = load_excluded_runs()
    segs = load_segments()
    kept, nicht200, counts, gesamt, quelle = plan_read(phase, scenario, excluded)
    if not kept:
        die("Nach den Filtern bleibt keine Zeile uebrig — Fenster %s bis %s, "
            "Datei %s." % (w_von, w_bis, quelle["file"]))

    outdir.mkdir(parents=True, exist_ok=True)
    commit = script_commit()
    md = []
    add = md.append

    add("# Auswertung %s (%s)\n" % (phase, scenario))
    add("Erzeugt nach `docs/auswertungsplan.md`, praeregistriert als Tag "
        "`praereg-woo-2026-09-28`.\n")
    add("| Angabe | Wert |")
    add("|---|---|")
    add("| Phase | %s |" % phase)
    add("| Auswertungsfenster (UTC) | %s bis %s |" % (w_von, w_bis))
    add("| Rohdatei | `%s` |" % quelle["file"])
    add("| sha256 der Rohdatei | `%s` |" % quelle["sha256"])
    add("| Skriptstand | `%s` |" % commit)
    add("| Perzentilmethode | %s |" % PERCENTILE_METHOD)
    add("| Bootstrap | %d Wiederholungen ueber Runden, Seed %d |" % (reps, seed))
    add("| Schwelle \"schneller\" | Faktor mindestens %.2f UND 95-%%-KI der "
        "Mediandifferenz ohne 0 (Plan Abschnitt 7, Nachtrag 2) |"
        % PLAN_MIN_FACTOR)
    add("")
    add("Primaere Messgroesse ist `ttfb_ms`. `total_ms` erscheint "
        "ausschliesslich in den Detailtabellen am Ende und begruendet keine "
        "Kernaussage (Plan, Abschnitt 4.1).\n")

    # --- Filtermanifest -----------------------------------------------------
    add("## Filter (Plan, Abschnitt 3)\n")
    fz = [{"filter": k, "entfernte_zeilen": counts[k]} for k in PLAN_FILTER_ORDER]
    fz.append({"filter": "verbleibend_fuer_zeitkennzahlen", "entfernte_zeilen": len(kept)})
    fz.append({"filter": "zeilen_in_datei_gesamt", "entfernte_zeilen": gesamt})
    add(md_table(["filter", "entfernte_zeilen"], fz))
    add("")
    add("Nicht-200 wird gezaehlt, aber nicht entfernt-und-vergessen: die Zeilen "
        "gehen nicht in die Zeitkennzahlen und erscheinen als Verfuegbarkeit "
        "unter A5. Keine Ausreisserentfernung — langsame, aber erfolgreiche "
        "Requests bleiben drin.\n")
    plan_write_csv(outdir / "00-filter.csv", ["filter", "entfernte_zeilen"], fz)

    csv_index = []

    def tabelle(nr, titel, spalten, zeilen, datei, text=None):
        add("## %s %s\n" % (nr, titel))
        if text:
            add(text + "\n")
        if zeilen:
            add(md_table(spalten, zeilen))
        else:
            add("_keine Daten_")
        add("")
        plan_write_csv(outdir / datei, spalten, zeilen)
        csv_index.append(datei)

    # --- A1 -----------------------------------------------------------------
    g = plan_group_rows(kept, phase, "cachebar")
    tabelle("A1", "Auslieferung cachebarer Seiten (ttfb_ms)",
            STAT_SPALTEN, plan_stats_table(g), "a1-cachebar.csv",
            "Gruppe cachebar: %s." % ", ".join(PLAN_GROUPS[phase]["cachebar"]))
    paare, n_runden = plan_pairs(g, reps, seed)
    tabelle("A1", "Paarweiser Vergleich cachebar", VGL_SPALTEN, paare,
            "a1-cachebar-vergleich.csv",
            "Bootstrap ueber %d Runden. `diff_ms` ist p50(b) minus p50(a); "
            "negativ heisst b schneller." % n_runden)

    # --- A2 -----------------------------------------------------------------
    gruppen_a2 = ["nicht cachebar"]
    if "Kauf-Funnel" in PLAN_GROUPS[phase]:
        gruppen_a2.append("Kauf-Funnel")
    for gname in gruppen_a2:
        gr = plan_group_rows(kept, phase, gname)
        slug = gname.replace(" ", "-").replace("Kauf-Funnel", "kauf-funnel").lower()
        tabelle("A2", "%s (ttfb_ms)" % gname, STAT_SPALTEN,
                plan_stats_table(gr), "a2-%s.csv" % slug,
                "Gruppe %s: %s." % (gname, ", ".join(PLAN_GROUPS[phase][gname])))
        p2, n2 = plan_pairs(gr, reps, seed)
        tabelle("A2", "Paarweiser Vergleich %s" % gname, VGL_SPALTEN, p2,
                "a2-%s-vergleich.csv" % slug,
                "Bootstrap ueber %d Runden." % n2)

    # --- A3 -----------------------------------------------------------------
    for gname in PLAN_GROUP_ORDER[phase]:
        gr = plan_group_rows(kept, phase, gname)
        slug = gname.replace(" ", "-").lower()
        tabelle("A3", "Stabilitaet %s (ttfb_ms)" % gname, STAT_SPALTEN,
                plan_stats_table(gr), "a3-stabilitaet-%s.csv" % slug,
                "p95, p99, Maximum und Anzahl ueber 1 s. Ohne "
                "Ausreisserentfernung. Ein paarweiser Vergleich steht hier "
                "nicht: die Regel aus Abschnitt 7 ist fuer Mediandifferenzen "
                "definiert, und fuer genau diese Gruppen steht er bereits "
                "unter A1 beziehungsweise A2.")
    # h3 mit und ohne Wartungsfenster (Plan, Abschnitt 8.2)
    h3z = []
    for gname in PLAN_GROUP_ORDER[phase]:
        mit = plan_group_rows(kept, phase, gname, host=PLAN_MAINT_HOST)
        ohne = plan_group_rows(kept, phase, gname, host=PLAN_MAINT_HOST,
                               stunde_aus=PLAN_MAINT_HOUR_UTC)
        varianten = [("mit Fenster (Hauptwert)", mit)]
        if phase == "woo":
            # Nachtrag 5 gilt fuer die woo-Phase; die blog-Ausgabe bleibt
            # byte-gleich zum Stand vor dem Nachtrag.
            ohne_beob = plan_group_rows(kept, phase, gname, host=PLAN_MAINT_HOST,
                                        stunde_aus=PLAN_MAINT_OBSERVED_UTC)
            varianten += [("ohne %02d-%02d UTC (Plan)"
                           % (PLAN_MAINT_HOUR_UTC, PLAN_MAINT_HOUR_UTC + 1), ohne),
                          ("ohne %02d-%02d UTC (beobachtet, Nachtrag 5)"
                           % PLAN_MAINT_OBSERVED_UTC, ohne_beob)]
        else:
            varianten.append(("ohne Fenster", ohne))
        for label, d in varianten:
            for z in plan_stats_table(d):
                z["gruppe"] = gname
                z["variante"] = label
                h3z.append(z)
    a3_text = ("Regelmaessige, vom Hoster verursachte Langsamkeit wird nicht "
               "entfernt (Plan, Abschnitt 8.2). Der Hauptwert ist der MIT "
               "Fenster; die Variante ohne Fenster zeigt nur, wie gross der "
               "Anteil ist.")
    if phase == "woo":
        a3_titel = "%s: Stabilitaet mit und ohne Nachtfenster" % PLAN_MAINT_HOST
        a3_text += (" Der Plan nennt %02d:00-%02d:00 UTC. Beobachtet ist das "
                    "Muster in der woo-Phase von %02d:00 bis %02d:00 UTC "
                    "(Stundenprofil unter A4); Nachtrag 5 weist deshalb beide "
                    "Varianten aus. Die Planvariante ist unveraendert."
                    % ((PLAN_MAINT_HOUR_UTC, PLAN_MAINT_HOUR_UTC + 1)
                       + PLAN_MAINT_OBSERVED_UTC))
    else:
        a3_titel = ("%s: Stabilitaet mit und ohne %02d:00-%02d:00 UTC"
                    % (PLAN_MAINT_HOST, PLAN_MAINT_HOUR_UTC,
                       PLAN_MAINT_HOUR_UTC + 1))
    tabelle("A3", a3_titel, ["gruppe", "variante"] + STAT_SPALTEN, h3z,
            "a3-h3-wartungsfenster.csv", a3_text)

    # --- A4 -----------------------------------------------------------------
    stunden = []
    for gname in PLAN_GROUP_ORDER[phase]:
        for h in range(24):
            gr = plan_group_rows(kept, phase, gname, stunden=(h, h + 1))
            for z in plan_stats_table(gr):
                stunden.append({"gruppe": gname, "stunde_utc": "%02d" % h,
                                "host_key": z["host_key"],
                                "p50_ms": z["p50_ms"], "p95_ms": z["p95_ms"],
                                "n": z["n"]})
    tabelle("A4", "Stundenprofil (ttfb_ms, p50 und p95)",
            ["gruppe", "stunde_utc", "host_key", "p50_ms", "p95_ms", "n"],
            stunden, "a4-stundenprofil.csv",
            "Je Gruppe, UTC-Stunde und Ziel.")
    for label, fenster, datei in (
            ("Abendfenster %02d-%02d UTC" % PLAN_EVENING_UTC, PLAN_EVENING_UTC,
             "a4-abend"),
            ("Nachtfenster %02d-%02d UTC" % PLAN_NIGHT_UTC, PLAN_NIGHT_UTC,
             "a4-nacht")):
        gr = plan_group_rows(kept, phase, "cachebar", stunden=fenster)
        tabelle("A4", "%s, cachebar (ttfb_ms)" % label, STAT_SPALTEN,
                plan_stats_table(gr), "%s.csv" % datei)
        p4, n4 = plan_pairs(gr, reps, seed)
        tabelle("A4", "%s, paarweiser Vergleich" % label, VGL_SPALTEN, p4,
                "%s-vergleich.csv" % datei,
                "Bootstrap ueber %d Runden." % n4)

    # --- A5 -----------------------------------------------------------------
    verf, tage, runden_gesamt = plan_availability(kept, nicht200, phase)
    tabelle("A5", "Verfuegbarkeit",
            ["host_key", "requests_gesamt", "nicht_200", "nicht_200_prozent",
             "runden_beobachtet", "runden_soll", "runden_fehlend"],
            verf, "a5-verfuegbarkeit.csv",
            "Soll sind %d Runden je vollem Tag, %d Tage im Fenster. "
            "Im Fenster wurden insgesamt %d verschiedene Runden gesehen. "
            "Kein paarweiser Vergleich: Abschnitt 7 regelt Mediandifferenzen "
            "von Antwortzeiten, nicht Anteile."
            % (PLAN_ROUNDS_PER_DAY, len(tage), runden_gesamt))

    # --- Segmente -----------------------------------------------------------
    segz = []
    for host in sorted({r["host_key"] for r in kept}):
        for name, von, bis, grund in plan_segments_for(host, segs, w_von, w_bis):
            for gname in PLAN_GROUP_ORDER[phase]:
                gr = plan_group_rows(kept, phase, gname, host=host,
                                     von=von, bis=bis)
                for z in plan_stats_table(gr):
                    z["segment"] = name
                    z["gruppe"] = gname
                    z["grund"] = grund
                    segz.append(z)
    add("## Segmente (Plan, Abschnitt 8.1)\n")
    add("Jede von der Drift-Erkennung gemeldete Aenderung teilt die Reihe des "
        "betroffenen Ziels. Berichtet werden das volle Fenster als Hauptwert "
        "und jedes Segment einzeln. Grenzen stehen in `config/segments.txt`.\n")
    add(md_table(["host_key", "segment", "gruppe"] + STAT_SPALTEN[1:] + ["grund"],
                 segz) if segz else "_keine Daten_")
    add("")
    plan_write_csv(outdir / "08-segmente.csv",
              ["host_key", "segment", "gruppe"] + STAT_SPALTEN[1:] + ["grund"], segz)
    csv_index.append("08-segmente.csv")

    # Segmentvergleich, Drift-Liste und Cron-Auswertung kamen mit Nachtrag 5
    # fuer die woo-Phase dazu. Die blog-Ausgabe bleibt byte-gleich.
    if phase == "woo":
        # Paarweiser Vergleich je Segment: alle Ziele, beschraenkt auf den
        # Zeitraum des Segments. Nur so ist das Urteil aus A1/A2 fuer jeden
        # Abschnitt der Reihe einzeln nachpruefbar — ein Segment gegen das volle
        # Fenster der anderen zu stellen, wuerde verschiedene Zeitraeume mischen.
        segvgl = []
        for host in sorted({r["host_key"] for r in kept}):
            for name, von, bis, _ in plan_segments_for(host, segs, w_von, w_bis):
                if von is None:
                    continue        # volles Fenster steht schon unter A1/A2
                for gname in PLAN_GROUP_ORDER[phase]:
                    gr = plan_group_rows(kept, phase, gname, von=von, bis=bis)
                    pz, nz = plan_pairs(gr, reps, seed)
                    for z in pz:
                        z["segment_von"] = host
                        z["segment"] = name
                        z["gruppe"] = gname
                        z["runden"] = nz
                        segvgl.append(z)
        seg_sp = ["segment_von", "segment", "gruppe", "runden"] + VGL_SPALTEN
        tabelle("Segmente", "paarweiser Vergleich je Segment", seg_sp, segvgl,
                "08-segmente-vergleich.csv",
                "Alle Ziele im Zeitraum des jeweiligen Segments, Regel wie "
                "Abschnitt 7. `segment_von` ist das Ziel, dessen Aenderung die "
                "Grenze setzt. Ein kurzes Segment hat wenige Runden und damit ein "
                "breites Intervall.")

        # --- Drift-Ereignisse ---------------------------------------------------
        # Zwei Quellen. Die Segmentgrenzen sind die gemeldeten und festgehaltenen
        # Ereignisse. Die taeglichen Pruefungen (data/derived/drift/, von der
        # Messstation kopiert) belegen, wann geprueft wurde und was dabei auffiel.
        # Fehlen sie lokal, steht das im Dokument, statt still zu fehlen.
        ereig = []
        for host in sorted(segs):
            for ts, grund in segs[host]:
                if w_von <= ts <= w_bis:
                    ereig.append({"ts_iso": ts, "host_key": host, "grund": grund})
        tabelle("Drift", "Ereignisse im Fenster (aus config/segments.txt)",
                ["ts_iso", "host_key", "grund"], ereig, "10-drift-ereignisse.csv")
        pruef = []
        ddir = drift_dir()
        if ddir is not None:
            for p in sorted(ddir.glob("*.json")):
                try:
                    d = json.loads(p.read_text(encoding="utf-8"))
                except ValueError:
                    die("%s ist kein gueltiges JSON" % p)
                if d.get("phase") != phase:
                    continue
                ziele = d.get("targets", {})
                befunde = []
                for h in sorted(ziele):
                    for f in ziele[h].get("findings") or []:
                        befunde.append("%s: %s" % (h, f if isinstance(f, str)
                                                   else json.dumps(f, sort_keys=True)))
                pruef.append({
                    "datei": p.name,
                    "ts_iso": d.get("ts_iso", ""),
                    "im_fenster": "ja" if w_von <= d.get("ts_iso", "") <= w_bis else "nein",
                    "geprueft": " ".join(h for h in sorted(ziele) if ziele[h].get("checked")),
                    "nicht_pruefbar": " ".join(d.get("unchecked") or []),
                    "befunde": "; ".join(befunde) or "keine",
                })
        tabelle("Drift", "taegliche Pruefungen (data/derived/drift/)",
                ["datei", "ts_iso", "im_fenster", "geprueft", "nicht_pruefbar",
                 "befunde"], pruef, "10-drift-pruefungen.csv",
                "Die Pruefung laeuft einmal taeglich gegen die host-state-Referenz "
                "vom Reihenstart; die Aufloesung ist also ein Tag, nicht eine "
                "Runde. Wurde eine Abweichung als Segment erfasst und die Referenz "
                "danach nachgezogen, melden spaetere Pruefungen sie nicht mehr."
                if pruef else
                "Keine Pruefdateien fuer diese Phase unter `data/derived/drift/`. "
                "Sie entstehen auf der Messstation und muessen fuer diese "
                "Tabelle lesend kopiert werden.")

        # --- Explorativ: Cron-Minuten ------------------------------------------
        # Keine Kernaussage. Verglichen werden die Requests eines Ziels, deren
        # Zeitstempel in eine Cron-Minute faellt, mit den uebrigen desselben
        # Ziels. Der Zeitstempel ist der Start des Messblocks (collect.sh setzt
        # TS_ISO einmal je Ziel und Runde), nicht der des einzelnen Requests.
        cronz = []
        cronvgl = []
        for host in sorted(PLAN_CRON_MINUTES):
            quelle_n, minuten = PLAN_CRON_MINUTES[host]
            for gname in PLAN_GROUP_ORDER[phase]:
                gr = plan_group_rows(kept, phase, gname, host=host).get(host, [])
                geteilt = {"cron": [], "uebrige": []}
                for r in gr:
                    m = int(r["ts_iso"][14:16])
                    geteilt["cron" if m in minuten else "uebrige"].append(r)
                for z in plan_stats_table(geteilt):
                    z["ziel"] = host
                    z["gruppe"] = gname
                    z["minuten"] = "cron" if z["host_key"] == "cron" else "uebrige"
                    z["grundlage"] = quelle_n
                    cronz.append(z)
                pz, nz = plan_pairs(geteilt, reps, seed)
                for z in pz:
                    z["ziel"] = host
                    z["gruppe"] = gname
                    z["runden"] = nz
                    cronvgl.append(z)
        cron_text = ("**Explorativ, keine Kernaussage** (Nachtrag 4, fuer h3 "
                     "nachtraeglich erweitert durch Nachtrag 5). Cron-Minuten: %s. "
                     "Zugeordnet wird ueber den Zeitstempel des Messblocks — "
                     "collect.sh setzt ihn einmal je Ziel und Runde, ein Block "
                     "dauert rund eine Minute. Ein Ergebnis ohne Unterschied "
                     "schliesst einen Einfluss nicht aus, ein Unterschied belegt "
                     "keine Ursache."
                     % "; ".join("%s Minuten %s" % (h, ",".join(
                         "%02d" % m for m in sorted(PLAN_CRON_MINUTES[h][1])))
                         for h in sorted(PLAN_CRON_MINUTES)))
        tabelle("Explorativ", "Cron-Minuten gegen uebrige (ttfb_ms)",
                ["ziel", "gruppe", "minuten"] + STAT_SPALTEN[1:] + ["grundlage"],
                cronz, "11-cron-minuten.csv", cron_text)
        tabelle("Explorativ", "Cron-Minuten, paarweiser Vergleich",
                ["ziel", "gruppe", "runden"] + VGL_SPALTEN, cronvgl,
                "11-cron-minuten-vergleich.csv",
                "a = Cron-Minuten, b = uebrige. Bootstrap ueber Runden wie "
                "Abschnitt 7; jede Runde liegt fuer ein Ziel ganz in einer der "
                "beiden Gruppen.")

    # --- Plausibilitaetspruefung -------------------------------------------
    # Keine Kernaussage des Plans, sondern eine Bruecke zu den frueher von Hand
    # ermittelten Wochenzahlen. Sie steht im Dokument, damit die Reproduktion
    # nachvollziehbar ist und nicht nur behauptet wird.
    add("## Plausibilitaetspruefung (keine Kernaussage)\n")
    add("p50 ueber ALLE URLs je Ziel, `ttfb_ms`, im Auswertungsfenster. Diese "
        "Groesse ist im Plan nicht vorgesehen — sie dient nur dem Abgleich mit "
        "der Wochenauswertung vom 28.09.2026.\n")
    alle = {}
    for r in kept:
        if r["metric"] == "ttfb_ms":
            alle.setdefault(r["host_key"], []).append(r)
    pz = plan_stats_table(alle)
    add(md_table(STAT_SPALTEN, pz))
    add("")
    plan_write_csv(outdir / "07-plausibilitaet.csv", STAT_SPALTEN, pz)
    csv_index.append("07-plausibilitaet.csv")

    # --- Detailtabellen -----------------------------------------------------
    add("## Detailtabellen (keine Kernaussage)\n")
    add("Hier steht auch `total_ms`. Die Differenz zu `ttfb_ms` enthaelt die "
        "Uebertragung und waechst mit der Seitengroesse — sie misst damit auch "
        "Theme und Assets, nicht nur den Hoster.\n")
    det = []
    for metric in ("ttfb_ms", "total_ms"):
        for url in sorted({r["url_key"] for r in kept}):
            for host in sorted({r["host_key"] for r in kept}):
                vals = [r["_value"] for r in kept
                        if r["metric"] == metric and r["url_key"] == url
                        and r["host_key"] == host]
                s = plan_stats(vals)
                if s is None:
                    continue
                s["metric"] = metric
                s["url_key"] = url
                s["host_key"] = host
                det.append(s)
    det_sp = ["metric", "url_key"] + STAT_SPALTEN
    add(md_table(det_sp, det))
    add("")
    plan_write_csv(outdir / "09-detail-je-url.csv", det_sp, det)
    csv_index.append("09-detail-je-url.csv")

    add("## Erzeugte CSV-Dateien\n")
    for d in ["00-filter.csv"] + csv_index:
        add("- `%s`" % d)
    add("")

    ziel = outdir / ("auswertung-%s.md" % phase)
    ziel.write_text("\n".join(md) + "\n", encoding="utf-8")
    try:
        gezeigt = ziel.relative_to(REPO_ROOT)
    except ValueError:
        gezeigt = ziel          # --out kann ausserhalb des Repos liegen
    log("Auswertung geschrieben: %s" % gezeigt)
    return ziel


def main():
    ap = argparse.ArgumentParser(description="Auswertung der Rohdaten (p50/p95/n)")
    ap.add_argument("--phase", choices=["blog", "woo"])
    ap.add_argument("--scenario", choices=["default", "optimized"])
    ap.add_argument("--bucket", choices=["none", "hour", "day"], default="none")
    ap.add_argument("--out", help="Zielverzeichnis (Default: data/derived/)")
    ap.add_argument("--selftest", action="store_true",
                    help="prueft den Quelltext auf verbotene Kennzahlen und endet")
    ap.add_argument("--plan", action="store_true",
                    help="Auswertung nach docs/auswertungsplan.md (A1-A5)")
    ap.add_argument("--bootstrap-reps", type=int, default=PLAN_BOOTSTRAP_REPS,
                    help="Bootstrap-Wiederholungen (Plan: %d)" % PLAN_BOOTSTRAP_REPS)
    ap.add_argument("--seed", type=int, default=PLAN_BOOTSTRAP_SEED,
                    help="Bootstrap-Seed (fest, damit zwei Laeufe gleich sind)")
    args = ap.parse_args()

    if args.selftest:
        selftest()
        return

    if args.plan:
        if not args.phase:
            die("--plan braucht --phase=blog oder --phase=woo.")
        scenario = args.scenario or "default"
        out_dir = (Path(args.out).resolve() if args.out
                   else DERIVED_DIR / "auswertung" / args.phase)
        run_plan(args.phase, scenario, args.bootstrap_reps, args.seed, out_dir)
        return

    out_dir = Path(args.out).resolve() if args.out else DERIVED_DIR
    out_dir.mkdir(parents=True, exist_ok=True)

    excluded_runs = load_excluded_runs()
    rows, inputs, counts, total, per_host_total, per_host_filtered = read_raw(
        args.phase, args.scenario, excluded_runs)

    log("Rohdaten: %d Zeilen aus %d Datei(en)" % (total, len(inputs)))
    for k in FILTER_ORDER:
        log("  gefiltert %-38s %d" % (k, counts[k]))
    log("verbleibend: %d Zeilen" % len(rows))
    if not rows:
        die("Nach der Filterung ist nichts uebrig. Siehe die Zaehler oben.")

    agg = aggregate(rows, args.bucket)
    check_plausibility(agg, per_host_total, per_host_filtered)

    csv_path = out_dir / ("aggregate-%s.csv" % args.bucket)
    md_path = out_dir / ("aggregate-%s.md" % args.bucket)
    manifest_path = out_dir / "report-manifest.json"
    write_csv(agg, csv_path)
    write_markdown(agg, md_path, args.bucket)
    manifest = write_manifest(manifest_path, inputs, counts, total, len(rows),
                              agg, args.bucket, excluded_runs)

    log("%d Gruppen, davon %d mit low_n" % (manifest["groups"], manifest["groups_low_n"]))
    for p in (csv_path, md_path, manifest_path):
        log("geschrieben: %s" % p.relative_to(REPO_ROOT) if REPO_ROOT in p.parents or p.parent == REPO_ROOT or str(p).startswith(str(REPO_ROOT)) else p)


if __name__ == "__main__":
    main()
