#!/usr/bin/env python3
"""Taeglicher Mailreport der Messreihe — wertet NUR lokale Dateien aus,
spricht nie ein Ziel an. stdlib only (wie report.py).

Neben data/raw/ liest er data/derived/drift/: das Ergebnis von drift_check.sh,
das als einziges die Ziele anspricht. Die Trennung ist Absicht — ein nicht
erreichbares Ziel darf den Tagesreport nicht kippen.

Ausgabe: Zeile 1 = "AMPEL <FARBE> <datum> <kurz>" (der Wrapper nimmt sie als
Betreff), danach der Klartext-Body.

Aufruf: report_daily.py [--day=YYYY-MM-DD] [--expected=96] [--raw=DIR]
Default-Tag: gestern (UTC).
"""
import csv, sys, os, glob, json
from datetime import datetime, timezone, timedelta

EXPECTED_DEFAULT = 96                 # 15-Min-Takt: 4/h * 24
MIN_N = 3
TARGETS = ("h1", "h2", "h3", "h4")    # erwartete Ziele der Reihe
LOW_SHARE_YELLOW = 0.90               # < 90% erwarteter Laeufe -> mind. GELB
NON200_YELLOW = 0.0                   # jeder Nicht-200 -> mind. GELB
NON200_RED = 0.10                     # > 10% Nicht-200 -> ROT

def parse_args(argv):
    day=None; expected=EXPECTED_DEFAULT; raw="data/raw"; drift="data/derived/drift"
    for a in argv:
        if a.startswith("--day="): day=a.split("=",1)[1]
        elif a.startswith("--expected="): expected=int(a.split("=",1)[1])
        elif a.startswith("--raw="): raw=a.split("=",1)[1]
        elif a.startswith("--drift="): drift=a.split("=",1)[1]
    return day, expected, raw, drift

def load_drift(drift_dir):
    """Juengstes Ergebnis von drift_check.sh. Bewusst nicht nach Tag gesucht:
    Drift ist eine Aussage ueber den JETZIGEN Zustand, kein Tagesaggregat."""
    try:
        files = sorted(glob.glob(os.path.join(drift_dir, "*.json")))
        if not files: return None
        with open(files[-1]) as f: return json.load(f)
    except Exception as e:
        return {"_error": str(e)}

def pct(vals, p):
    if not vals: return None
    v=sorted(vals); k=(len(v)-1)*p/100.0; lo=int(k); hi=min(lo+1,len(v)-1)
    return v[lo]*(hi-k)+v[hi]*(k-lo)

def main():
    day, expected, raw, drift_dir = parse_args(sys.argv[1:])
    if day is None:
        day = (datetime.now(timezone.utc).date() - timedelta(days=1)).isoformat()

    files = sorted(glob.glob(os.path.join(raw, "*.csv")))
    rows=[]
    for f in files:
        try:
            with open(f, newline="") as fh:
                for r in csv.DictReader(fh):
                    if (r.get("ts_iso") or "").startswith(day):
                        rows.append(r)
        except Exception as e:
            rows=rows  # defekte Datei ueberspringen, unten sichtbar via Gesamtzahl

    lines=[]
    def out(s=""): lines.append(s)

    # Keine Daten ueberhaupt (vor Messbeginn oder leeres data/raw)
    total_files = len(files)
    if total_files == 0 or not rows:
        subject = f"AMPEL GRAU {day} — noch keine Daten"
        out(subject)
        out("")
        out(f"Messreihe-Report fuer {day} (UTC).")
        out("")
        if total_files == 0:
            out("data/raw/ enthaelt keine CSV-Dateien — die Messreihe hat noch")
            out("nicht begonnen. Das ist vor dem Start erwartet, kein Fehler.")
        else:
            out(f"Keine Messzeilen mit Datum {day} in {total_files} CSV-Datei(en).")
            out("Entweder lief an dem Tag nichts, oder der Tag ist falsch gewaehlt.")
        print("\n".join(lines)); return

    # Gruppieren nach (host, phase, scenario)
    groups={}
    for r in rows:
        key=(r["host_key"], r["phase"], r.get("scenario") or "?")
        groups.setdefault(key, []).append(r)

    hosts_seen = sorted({r["host_key"] for r in rows})
    dirty_any = sorted({r["commit"] for r in rows if r["commit"].endswith("-dirty") or r["commit"]=="nocommit"})

    # Bewertung sammeln
    worst = "GRUEN"
    def escalate(level):
        nonlocal worst
        order=["GRUEN","GELB","ROT"]
        if order.index(level) > order.index(worst): worst=level

    detail=[]
    # Fehlende Ziele ganz?
    missing_targets = [t for t in TARGETS if t not in hosts_seen]
    if missing_targets:
        escalate("ROT")

    for key in sorted(groups):
        host, phase, scen = key
        grp = groups[key]
        run_ids = sorted({r["run_id"] for r in grp})
        nruns = len(run_ids)
        # http_status
        non200 = [r for r in grp if r["http_status"] != "200"]
        n_all = len(grp)
        non200_share = (len(non200)/n_all) if n_all else 0.0
        bad_urls = sorted({r["url_key"] for r in non200})
        # ttfb p50/p95 (nur 200, numerisch)
        ttfb=[]
        for r in grp:
            if r["metric"]=="ttfb_ms" and r["http_status"]=="200":
                try: ttfb.append(float(r["value_ms"]))
                except: pass
        p50=pct(ttfb,50); p95=pct(ttfb,95)
        # Stundenluecken
        hours={}
        for r in run_ids:
            # run_id Format 20260901T105300Z
            try: hours.setdefault(r[9:11], 0); hours[r[9:11]]+=1
            except: pass
        covered=sorted(hours.keys())
        gaps=[f"{h:02d}" for h in range(24) if f"{h:02d}" not in covered]

        # Bewertung je Gruppe
        if nruns < expected*LOW_SHARE_YELLOW: escalate("GELB")
        if nruns == 0: escalate("ROT")
        if non200_share > NON200_RED: escalate("ROT")
        elif len(non200) > 0: escalate("GELB")
        if len(gaps) >= 4: escalate("GELB")   # >=4h ohne Lauf

        p50s = f"{p50:.0f}" if p50 is not None else "-"
        p95s = f"{p95:.0f}" if p95 is not None else "-"
        lown = " (n<%d!)"%MIN_N if len(ttfb)<MIN_N else ""
        detail.append((key, nruns, non200_share, bad_urls, p50s, p95s, lown, gaps))

    if dirty_any: escalate("ROT")

    # --- Drift des Auslieferungszustands ------------------------------------
    # Am 24.09.2026 hat Imunify360 sein WordPress-Plugin flottenweit ausgerollt
    # und h4s ungecachten Pfad um ~10 % verlangsamt — mitten in der Messwoche,
    # bemerkt erst bei der Auswertung. Seitdem meldet der Report so etwas am
    # naechsten Morgen.
    drift = load_drift(drift_dir)
    drift_lines=[]
    if drift is None:
        drift_lines.append("Drift-Pruefung: KEIN ERGEBNIS vorhanden (drift_check.sh lief nicht).")
        escalate("GELB")
    elif "_error" in drift:
        drift_lines.append(f"Drift-Pruefung: Ergebnis nicht lesbar ({drift['_error']}).")
        escalate("GELB")
    else:
        n_find = sum(len(t.get("findings") or []) for t in drift["targets"].values())
        unchecked = drift.get("unchecked") or []
        drift_lines.append(f"Drift-Pruefung vom {drift.get('ts_iso','?')} "
                           f"(Phase {drift.get('phase','?')}): "
                           f"{n_find} Abweichung(en), {len(unchecked)} Ziel(e) nicht pruefbar.")
        for host in sorted(drift["targets"]):
            t = drift["targets"][host]
            if not t.get("checked"):
                drift_lines.append(f"  {host}: NICHT PRUEFBAR — {t.get('note','?')}")
                continue
            for f in t.get("findings") or []:
                drift_lines.append(f"  {host}: {f['feld']}: {f['alt']} -> {f['neu']}")
        # Nicht pruefbar ist ausdruecklich kein Gruen: eine Pruefung, die nichts
        # geprueft hat, darf nicht wie ein bestandener Test aussehen.
        if n_find or unchecked: escalate("GELB")

    subj_extra=[]
    if missing_targets: subj_extra.append("fehlt:"+",".join(missing_targets))
    if dirty_any: subj_extra.append("-dirty!")
    if drift and "_error" not in drift and drift.get("drift"): subj_extra.append("Drift!")
    subject = f"AMPEL {worst} {day}" + (" — "+"; ".join(subj_extra) if subj_extra else "")

    out(subject)
    out("")
    out(f"Messreihe-Report fuer {day} (UTC). Erwartet je Ziel/Phase: {expected} Laeufe (15-Min-Takt).")
    out("")
    if missing_targets:
        out(f"!! ZIELE OHNE DATEN: {', '.join(missing_targets)} — an dem Tag kein einziger Lauf.")
        out("")
    if dirty_any:
        out(f"!! NICHT PUBLIKATIONSFAEHIG: commit-Stand {', '.join(dirty_any)} in den Daten.")
        out("")
    out(f"{'Ziel/Phase/Szenario':32s} {'Laeufe':>7s} {'Abw':>5s} {'!=200':>7s}  ttfb p50/p95   Luecken")
    out("-"*92)
    for key, nruns, non200_share, bad_urls, p50s, p95s, lown, gaps in detail:
        name=f"{key[0]}/{key[1]}/{key[2]}"
        dev=nruns-expected
        gapinfo = ("keine" if not gaps else f"{len(gaps)}h: {','.join(gaps[:6])}"+("…" if len(gaps)>6 else ""))
        out(f"{name:32s} {nruns:>7d} {dev:>+5d} {non200_share*100:>6.1f}%  {p50s:>4s}/{p95s:<5s}{lown:9s} {gapinfo}")
        if bad_urls:
            out(f"{'':32s} betroffene url_keys (!=200): {', '.join(bad_urls)}")
    out("")
    out("Auslieferungszustand (Vergleich gegen host-state vom Reihenstart):")
    for l in drift_lines: out("  "+l)
    out("")
    out("Hinweis: p50/p95 sind grobe Tageswerte zur Frueherkennung, NICHT die")
    out("finale Auswertung (die macht report.py mit --bucket=hour ueber die Reihe).")
    print("\n".join(lines))

if __name__=="__main__":
    main()
