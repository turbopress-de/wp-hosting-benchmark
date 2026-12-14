#!/usr/bin/env python3
"""Diagramme zur Auswertung — getrennt von report.py.

  ./plots.py --phase=blog [--scenario=default] [--out=<pfad>]

report.py bleibt bei der Standardbibliothek, damit jeder die Zahlen ohne
Installation nachrechnen kann. Die Diagramme sind Darstellung und keine
Kennzahl; deshalb darf hier matplotlib dazukommen (gepinnt in
requirements.txt).

Die Filterung wird NICHT nachgebaut, sondern aus report.py importiert. Zwei
Implementierungen derselben Filterkette waeren die naheliegendste Stelle, an
der Bild und Tabelle auseinanderlaufen, ohne dass es jemandem auffaellt.

Erzeugt je Gruppe:
  - Stundenprofil (p50 und p95 ueber die UTC-Stunde, je Ziel)
  - Verteilung als ECDF (je Ziel)

Deterministisch: feste Sortierung, feste Bildgroesse, keine Zeitstempel in den
Dateien. Zwei Laeufe erzeugen byte-gleiche PNGs.
"""

import argparse
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")          # kein Fenster, kein DISPLAY noetig
import matplotlib.pyplot as plt

import report

# Feste Zuordnung Ziel -> Farbe, damit dasselbe Ziel in jedem Bild gleich
# aussieht. Ohne das wechselt die Farbe mit der Zahl der Ziele im Bild.
FARBEN = {
    "h1": "#1f77b4",
    "h2": "#d62728",
    "h3": "#2ca02c",
    "h4": "#9467bd",
}
MARKER = {"h1": "o", "h2": "s", "h3": "^", "h4": "D"}


def stil():
    plt.rcParams.update({
        "figure.figsize": (10, 5),
        "figure.dpi": 130,
        "savefig.dpi": 130,
        "font.size": 10,
        "axes.grid": True,
        "grid.alpha": 0.3,
        "svg.hashsalt": "wp-hosting-benchmark",
    })


def speichern(fig, pfad):
    pfad.parent.mkdir(parents=True, exist_ok=True)
    # metadata: matplotlib schreibt sonst seine Version in den PNG-Header, und
    # zwei Rechner erzeugten verschiedene Bytes.
    fig.savefig(pfad, format="png", bbox_inches="tight",
                metadata={"Software": None})
    plt.close(fig)
    print("==> %s" % pfad, file=sys.stderr)


def stundenprofil(kept, phase, gruppe, pfad):
    fig, (ax50, ax95) = plt.subplots(2, 1, sharex=True, figsize=(10, 7))
    for host in sorted(FARBEN):
        p50 = []
        p95 = []
        stunden = []
        for h in range(24):
            gr = report.plan_group_rows(kept, phase, gruppe, stunden=(h, h + 1))
            werte = sorted(r["_value"] for r in gr.get(host, []))
            if not werte:
                continue
            stunden.append(h)
            p50.append(report.percentile(werte, 50))
            p95.append(report.percentile(werte, 95))
        if not stunden:
            continue
        ax50.plot(stunden, p50, color=FARBEN[host], marker=MARKER[host],
                  markersize=4, label=host)
        ax95.plot(stunden, p95, color=FARBEN[host], marker=MARKER[host],
                  markersize=4, label=host)
    for ax, titel in ((ax50, "p50"), (ax95, "p95")):
        ax.set_ylabel("%s ttfb (ms)" % titel)
        ax.set_xticks(range(0, 24, 2))
    # Abend- und Nachtfenster einzeichnen — A4 vergleicht genau diese beiden.
    for ax in (ax50, ax95):
        ax.axvspan(report.PLAN_EVENING_UTC[0], report.PLAN_EVENING_UTC[1],
                   color="#666666", alpha=0.10)
        ax.axvspan(report.PLAN_NIGHT_UTC[0], report.PLAN_NIGHT_UTC[1],
                   color="#666666", alpha=0.10)
    ax95.set_xlabel("Stunde (UTC); graue Felder: Nacht 00-04, Abend 16-20")
    ax50.set_title("Stundenprofil %s — Gruppe %s" % (phase, gruppe))
    ax50.legend(ncol=4, loc="upper left")
    speichern(fig, pfad)


def ecdf(kept, phase, gruppe, pfad):
    fig, ax = plt.subplots()
    gr = report.plan_group_rows(kept, phase, gruppe)
    grenze = 0.0
    for host in sorted(FARBEN):
        werte = sorted(r["_value"] for r in gr.get(host, []))
        if not werte:
            continue
        n = len(werte)
        y = [(i + 1) / n for i in range(n)]
        ax.step(werte, y, where="post", color=FARBEN[host], label=host)
        p99 = report.percentile(werte, 99)
        if p99 > grenze:
            grenze = p99
    ax.set_xlim(0, grenze * 1.05 if grenze else 1)
    ax.set_ylim(0, 1)
    ax.set_xlabel("ttfb (ms)")
    ax.set_ylabel("Anteil der Requests <= x")
    ax.set_title("Verteilung %s — Gruppe %s (Achse bis p99)" % (phase, gruppe))
    ax.legend(loc="lower right")
    speichern(fig, pfad)


def main():
    ap = argparse.ArgumentParser(description="Diagramme zur Auswertung")
    ap.add_argument("--phase", choices=["blog", "woo"], required=True)
    ap.add_argument("--scenario", default="default")
    ap.add_argument("--out", help="Zielverzeichnis")
    args = ap.parse_args()

    excluded = report.load_excluded_runs()
    kept, _n200, _counts, _gesamt, quelle = report.plan_read(
        args.phase, args.scenario, excluded)
    if not kept:
        report.die("Keine Daten nach der Filterung.")
    print("==> Datengrundlage: %s" % quelle["file"], file=sys.stderr)

    out = (Path(args.out).resolve() if args.out
           else report.DERIVED_DIR / "auswertung" / args.phase / "plots")
    stil()
    for gruppe in report.PLAN_GROUP_ORDER[args.phase]:
        slug = gruppe.replace(" ", "-").lower()
        stundenprofil(kept, args.phase, gruppe, out / ("stundenprofil-%s.png" % slug))
        ecdf(kept, args.phase, gruppe, out / ("ecdf-%s.png" % slug))


if __name__ == "__main__":
    main()
