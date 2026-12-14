#!/usr/bin/env python3
"""Prueft die OpenTimestamps-Nachweise in diesem Verzeichnis ohne Bitcoin-Knoten.

Fuer jeden Nachweis *.md.ots:
  1. liegt die Plan-Fassung *.md daneben: sha256 der Datei == Datei-Hash im
     Nachweis. Die Originale nennen die Anbieter und liegen deshalb nicht im
     Repo (siehe README.md); ohne sie wird Schritt 1 uebersprungen und der
     Hash aus dem Nachweis gezeigt, zum Abgleich mit der Tabelle in README.md
  2. aus Nachweis und Hash den Merkle-Root jeder Bitcoin-Attestierung berechnen
  3. mit dem Merkle-Root des Blockheaders bei zwei unabhaengigen
     Block-Explorern vergleichen (blockstream.info, mempool.space)

Das ist dieselbe Rechnung wie `ots verify`, nur dass der Blockheader von
oeffentlichen Explorern statt aus einem eigenen Knoten kommt.

Voraussetzung: pip install opentimestamps
"""
import datetime, glob, hashlib, json, os, sys, urllib.request
from opentimestamps.core.notary import BitcoinBlockHeaderAttestation
from opentimestamps.core.serialize import StreamDeserializationContext
from opentimestamps.core.timestamp import DetachedTimestampFile

def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "ots-pruefen"})
    return urllib.request.urlopen(req, timeout=30).read().decode()

os.chdir(os.path.dirname(os.path.abspath(__file__)))
fehler = 0
for o in sorted(glob.glob("auswertungsplan-*.md.ots")):
    f = o[:-4]
    with open(o, "rb") as fh:
        d = DetachedTimestampFile.deserialize(StreamDeserializationContext(fh))
    if os.path.exists(f):
        digest = hashlib.sha256(open(f, "rb").read()).digest()
        if d.file_digest != digest:
            print(f"{f}: sha256 passt NICHT zum Nachweis"); fehler += 1; continue
        print(f"{f}\n  sha256 {digest.hex()}  passt zum Nachweis")
    else:
        print(f"{f} (Original nicht vorhanden)\n  sha256 im Nachweis {d.file_digest.hex()}")
    gefunden = False
    for msg, att in d.timestamp.all_attestations():
        if not isinstance(att, BitcoinBlockHeaderAttestation):
            continue
        gefunden = True
        root = msg[::-1].hex()
        bh = get(f"https://blockstream.info/api/block-height/{att.height}").strip()
        a = json.loads(get(f"https://blockstream.info/api/block/{bh}"))
        b = json.loads(get(f"https://mempool.space/api/block/{bh}"))
        zeit = datetime.datetime.fromtimestamp(a["timestamp"], datetime.timezone.utc)
        ok = a["merkle_root"] == root == b["merkle_root"]
        fehler += 0 if ok else 1
        print(f"  Block {att.height}, {zeit:%Y-%m-%d %H:%M} UTC: "
              f"{'bestaetigt' if ok else 'ABWEICHUNG'}")
    if not gefunden:
        print("  noch keine Bitcoin-Attestierung (ots upgrade noetig)"); fehler += 1
sys.exit(1 if fehler else 0)
