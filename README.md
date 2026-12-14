# wp-hosting-benchmark

Messvergleich von vier Managed-WordPress-Angeboten: Code, Rohdaten,
Auswertung und Auswertungsplan.

Den Artikel zu den Ergebnissen gibt es auf
[turbopress.de/wordpress-hosting-vergleich/](https://turbopress.de/wordpress-hosting-vergleich/).

**Offenlegung:** Den Test hat turbopress durchgeführt, und turbopress ist
selbst einer der vier Teilnehmer (`h4`). Die drei anderen Angebote sind
anonymisiert (siehe unten).

## Was gemessen wurde

- Vier Managed-WordPress-Angebote deutscher Anbieter, regulär gebucht, mit
  identischer WordPress-Installation (gleicher Inhalt, geprüft über eine
  Prüfsumme des Datenbank-Dumps).
- Zwei Phasen zu je sieben Tagen: ein Blog (21. bis 27.09.2026) und ein
  WooCommerce-Shop auf derselben Installation (29.09. bis 05.10.2026).
- Alle 15 Minuten eine Messrunde von einer eigenen VM in Deutschland, die zu
  keinem der Angebote gehört. Je Runde, Angebot und Seite ein Aufwärmaufruf,
  dann fünf gemessene Aufrufe.
- Kennzahl ist die Zeit bis zum ersten Byte (`ttfb_ms`). Ausgewiesen werden
  Median, p95, p99, Höchstwert und n, nie ein Mittelwert.
- Methode, Hauptaussagen und Schwelle für „schneller“ standen vor der
  Shop-Woche fest: [docs/auswertungsplan.md](docs/auswertungsplan.md).

## Kürzel

| Repo | Artikel |
|---|---|
| `h1` | A |
| `h2` | B |
| `h3` | C |
| `h4` | turbopress |

## Nachrechnen

Python 3, keine weiteren Pakete:

    python3 report.py --plan --phase=blog
    python3 report.py --plan --phase=woo

Ergebnis unter `data/derived/auswertung/<phase>/`, mit `auswertung-<phase>.md`
als Übersicht und je einer CSV pro Kennzahl. Die mitgelieferten Dateien in
`data/derived/auswertung/` sind genau so entstanden. Zwei Läufe ergeben
byte-gleiche Dateien, auch auf anderen Rechnern und mit anderen
Python-Versionen (geprüft mit 3.12 und 3.14). Einzige Abweichung ist die
Zeile „Skriptstand“, sie nennt den Commit, mit dem gerechnet wurde.

Diagramme (optional, braucht matplotlib):

    pip install -r requirements.txt
    python3 plots.py --phase=woo

## Inhalt

| Pfad | Inhalt |
|---|---|
| `data/raw/` | Rohdaten beider Phasen, eine Zeile je Anfrage und Kennzahl |
| `data/derived/auswertung/` | Ergebnis von `report.py --plan` |
| `docs/auswertungsplan.md` | Auswertungsplan mit allen Nachträgen, geschwärzt |
| `docs/timestamps/` | OpenTimestamps-Nachweise der Plan-Fassungen, Prüfskript |
| `docs/evidence/drift/` | tägliche Drift-Prüfungen der Shop-Woche |
| `config/` | Mess-URLs, Segmentgrenzen, ausgeschlossene Läufe (keine) |
| `config/host-defaults/h4/` | Auslieferungszustand von turbopress zum Messbeginn |
| `provision.sh`, `fixtures/` | Aufbau der identischen Installation |
| `collect.sh`, `systemd/` | Messung auf der Station |
| `drift_check.sh`, `apply_host_defaults.sh` | Prüfung des Auslieferungszustands |
| `report.py`, `plots.py` | Auswertung |

## Regeln, nach denen gemessen wurde

Code-Kommentare verweisen an einigen Stellen auf „Invarianten“ und auf eine
interne Arbeitsanweisung (`CLAUDE.md`), die nicht im Repo liegt. Das sind die
Regeln:

1. **Zwei Phasen, identische Skripte.** Blog und Shop laufen über dieselben
   Skripte, unterschieden nur durch Parameter und Datendateien.
2. **Nur Perzentile mit n.** Kein Mittelwert, keine Standardabweichung.
3. **Rohdaten nur anhängen.** Dateien unter `data/raw/` werden nie bearbeitet,
   sortiert oder bereinigt. Ausschlüsse laufen nur über Filter in
   `report.py` und über `config/excluded-runs.txt` (leer).
4. **Pflichtfelder je Zeile:** `ts_iso`, `host_key`, `phase`, `commit`.
5. **Keine Zugangsdaten und Hostnamen im Repo.** Alles Ziel-Spezifische steht
   in einer `.env`, Vorlage `.env.example`.

## Anonymisierung und Abweichung vom Plan

Abschnitt 12 des Auswertungsplans sah vor, die Zuordnung der Kürzel zu den
Anbietern mit der Veröffentlichung ins Repo zu legen. Davon weichen wir ab:
Wir nennen die drei anderen Anbieter nicht, weder im Artikel noch hier. Die
Messwerte, die Methode und der vollständige Plantext bleiben davon unberührt.

Geschwärzt sind im Plan nur Angaben, die einen Anbieter erkennbar machen
(Name, Tarif, Preis, Preisquelle, Panel-Bezeichnungen, Tarifausstattung),
dazu eine PHP-Einstellung aus dem eigenen Standard. Jede Stelle ist als
`[geschwärzt: …]` markiert. In Code-Kommentaren sind Anbieternamen durch
neutrale Formulierungen ersetzt, am Code selbst ist nichts geändert.

Die per OpenTimestamps verankerten Fassungen sind die ungeschwärzten. Ihre
Hashes und Nachweise liegen in `docs/timestamps/`; dort steht auch, wie man
sie prüft und wie man die Originale einsehen kann.

## Was nicht im Repo liegt

- die Zuordnung der Kürzel zu den Anbietern
- die ungeschwärzten Plan-Fassungen (auf Anfrage, siehe `docs/timestamps/`)
- Zugangsdaten, Hostnamen und Pfade der Messziele
- Erhebungen zum Serverzustand der anderen Angebote, interne Arbeitsnotizen
- die Testdaten von wordpress.org (`fixtures/themeunittestdata.wordpress.xml`),
  `provision.sh` lädt sie selbst und prüft die Prüfsumme in
  `fixtures/themeunittestdata.wordpress.xml.sha256`

Die Spalte `commit` in den Rohdaten nennt den Skriptstand zur Messzeit im
internen Verlauf. Dieses Repo enthält den Endstand der Skripte, nicht den
Verlauf. Ebenso verweist die Kopfzeile von `auswertung-<phase>.md` auf das
interne Tag `praereg-woo-2026-09-28`; öffentlich prüfbar ist die
Präregistrierung über die Nachweise in `docs/timestamps/`.

## Bekannte Fehler

- `a5-verfuegbarkeit.csv`: Die Spalten `requests_gesamt` und `nicht_200`
  zählen beide Kennzahl-Zeilen einer Anfrage (`ttfb_ms` und `total_ms`) und
  sind damit doppelt so hoch wie die Zahl der Anfragen. Die Anteile in Prozent
  stimmen. Richtig sind je Angebot 16.625 Anfragen im Blog und 36.575 im Shop.
  Im Code ist der Fehler noch nicht behoben.

Wer einen weiteren Fehler findet, meldet ihn bitte als Issue. Korrekturen
vermerken wir mit Datum im Artikel und hier.

## Lizenz

Code: MIT, siehe [LICENSE](LICENSE). Daten (`data/`, `docs/evidence/`):
CC BY 4.0, siehe [data/LIZENZ.md](data/LIZENZ.md).
