# Zeitstempel des Auswertungsplans

Jede Fassung des Auswertungsplans wurde mit OpenTimestamps gestempelt. Ein
Nachweis (`.ots`) belegt, dass eine Datei in genau dieser Fassung spätestens
zu dem Zeitpunkt existiert hat, zu dem der Bitcoin-Block mit ihrem Hash
entstanden ist. Später lässt sie sich nicht mehr unbemerkt ändern: Schon ein
geändertes Zeichen ergibt einen anderen Hash.

So ist nachprüfbar, dass Methode und Hauptaussagen der Auswertung feststanden,
bevor die Daten der Shop-Woche (Auswertungsfenster ab 2026-09-29, 00:00 UTC)
vorlagen.

## Warum die Plan-Fassungen selbst fehlen

Die gestempelten Fassungen nennen die drei anderen Anbieter mit Namen, Tarif
und Preis. Weil wir die Anbieter nicht veröffentlichen, liegen hier nur die
Nachweise und die Hashes. Veröffentlicht ist eine geschwärzte Fassung der
neuesten Plan-Fassung (`../auswertungsplan.md`). Ihr Hash stimmt naturgemäß
nicht mit dem gestempelten überein.

Was ohne die Originale prüfbar ist: dass genau diese Hashes zu den genannten
Zeiten in der Bitcoin-Blockchain verankert wurden. Was erst mit den Originalen
prüfbar ist: dass die geschwärzte Fassung bis auf die markierten Stellen
wörtlich dem Original entspricht, und dass das Original den Hash hat.

**Die Originale zeigen wir auf Anfrage**, etwa einer Redaktion oder
Fachleuten, die den Zeitstempel selbst prüfen möchten. Anfragen über
https://turbopress.de/kontakt/. Mit den Originalen in diesem Verzeichnis
prüft `pruefen.py` zusätzlich deren Hash.

## Die Fassungen

| Nachweis | Stand | sha256 des Originals | früheste Bitcoin-Bestätigung |
|---|---|---|---|
| `auswertungsplan-2026-09-28-praereg.md.ots` | Freigabe des Plans, vor allen Nachträgen | `f9fd4f2273fe4df9aeb3222100a7f1f3f52d56a77bef961752b4f1ad4e9fa541` | Block 969044, 2026-09-28 20:13 UTC |
| `auswertungsplan-2026-09-28-nachtraege-1-3.md.ots` | nach den Nachträgen 1 bis 3 (Tarife und Preise, Nenner der 10-%-Schwelle, Soll-Rundenzahl) | `07bfc6e039a7c5220ec5bf860f6c522f1364d8a91b2440be98fc4eaa4ebd4f54` | Block 969044, 2026-09-28 20:13 UTC |
| `auswertungsplan-2026-09-28-nachtrag-4.md.ots` | nach Nachtrag 4 (WP-Cron je Ziel) | `539a2750a2994f7c7cb8c4fc96a08c41349ab11d02f97ef15c654ca84e64ecd6` | Block 969050, 2026-09-28 20:54 UTC |
| `auswertungsplan-2026-10-06-nachtrag-5.md.ots` | nach Nachtrag 5 (serverseitiger Cron auf h3, Korrektur zu Nachtrag 4) | `4f3e44ba2f3a7034db0ba1d8efd7a1480a1ab9e3c4249a08eb94ecb684f7e045` | Block 970158, 2026-10-06 10:06 UTC |

Die ersten drei Fassungen sind vor Beginn des Auswertungsfensters der
Shop-Woche bestätigt. Die vierte entstand **nach** dem Ende der Messreihe und
nach der Auswertung. Nachtrag 5 ändert keine Methode: Er berichtigt eine
Tatsachenangabe aus Nachtrag 4 und kennzeichnet seine Ergänzungen ausdrücklich
als nachträglich. Sein Stempel belegt nur, ab wann diese Fassung existiert
hat, nicht, dass sie vor den Daten feststand.

Die geschwärzte Fassung in `../auswertungsplan.md` entspricht der vierten
Fassung (Nachtrag 5). Jeder Nachtrag nennt Datum und Begründung im Plantext
selbst.

Einige Nachweise tragen mehrere Bitcoin-Bestätigungen, weil mehrere
Kalenderserver den Hash unabhängig voneinander verankert haben. Maßgeblich
ist die früheste. Die Reihenfolge der Blöcke sagt nichts über die Reihenfolge
der Dateien aus, die Kalender bündeln Anfragen und liefern sie unterschiedlich
schnell aus.

## Prüfen

### 1. Hash der Datei (nur mit Original)

    sha256sum auswertungsplan-2026-09-28-praereg.md

Das Ergebnis muss mit der Spalte `sha256` oben übereinstimmen. Unter macOS
heißt der Befehl `shasum -a 256`.

### 2. Nachweis gegen die Blockchain

Mit dem offiziellen Client (`pip install opentimestamps-client`):

    ots verify auswertungsplan-2026-09-28-praereg.md.ots

`ots verify` braucht einen laufenden, eigenen Bitcoin-Knoten. Ohne ihn bricht
es mit „Could not connect to Bitcoin node" ab. Das ist Absicht: Der Client
verlässt sich auf keinen Dritten und prüft den Blockheader selbst.

Ohne eigenen Knoten gibt es zwei Wege:

- **`pruefen.py` in diesem Verzeichnis** (`pip install opentimestamps`, dann
  `python3 pruefen.py`). Das Skript rechnet für jeden Nachweis aus dem Hash
  den Merkle-Root jeder Bitcoin-Bestätigung aus und vergleicht ihn mit
  dem Blockheader bei zwei unabhängigen Block-Explorern (blockstream.info und
  mempool.space). Das ist dieselbe Rechnung wie bei `ots verify`, nur kommt der
  Blockheader von öffentlichen Explorern statt aus dem eigenen Knoten. Ist alles
  bestätigt, endet das Skript mit Exit-Code 0.
- **`ots info <datei>.ots`** zeigt den Rechenweg vom Datei-Hash bis zur
  Blockhöhe, ganz ohne Netzzugriff. Den Merkle-Root des genannten Blocks kann
  man in jedem Block-Explorer nachsehen.

Ohne Original prüft der offizielle Client den Hash direkt:

    ots verify -d f9fd4f2273fe4df9aeb3222100a7f1f3f52d56a77bef961752b4f1ad4e9fa541 \
      auswertungsplan-2026-09-28-praereg.md.ots

Auch dieser Weg braucht einen Bitcoin-Knoten.

## Stand der Prüfung

Geprüft am 2026-12-14 mit `pruefen.py`, einmal ohne und einmal mit den
Originalen. Für alle vier Fassungen passt der Hash des Originals zum
Nachweis, und alle Bitcoin-Bestätigungen stimmen mit dem Blockheader beider
Explorer überein. Alle vier Nachweise sind vollständig, sie hängen also nicht
mehr an den Kalenderservern, sondern an der Blockchain selbst.
