# Auswertung blog (default)

Erzeugt nach `docs/auswertungsplan.md`, praeregistriert als Tag `praereg-woo-2026-09-28`.

| Angabe | Wert |
|---|---|
| Phase | blog |
| Auswertungsfenster (UTC) | 2026-09-21T00:00:00Z bis 2026-09-27T23:59:59Z |
| Rohdatei | `data/raw/blog-default.csv` |
| sha256 der Rohdatei | `c041869f1bae4b54da6fefbffbfdf2e2e205839b66cce35fe2db6c92f5376f5a` |
| Skriptstand | `f890485` |
| Perzentilmethode | lineare Interpolation zwischen benachbarten Raengen |
| Bootstrap | 10000 Wiederholungen ueber Runden, Seed 20260928 |
| Schwelle "schneller" | Faktor mindestens 1.10 UND 95-%-KI der Mediandifferenz ohne 0 (Plan Abschnitt 7, Nachtrag 2) |

Primaere Messgroesse ist `ttfb_ms`. `total_ms` erscheint ausschliesslich in den Detailtabellen am Ende und begruendet keine Kernaussage (Plan, Abschnitt 4.1).

## Filter (Plan, Abschnitt 3)

| filter | entfernte_zeilen |
|---|---|
| ausserhalb_auswertungsfenster | 11000 |
| commit_nicht_rekonstruierbar | 0 |
| run_id_in_excluded_runs | 0 |
| http_status_nicht_200 | 14 |
| value_ms_leer_oder_nicht_numerisch | 0 |
| verbleibend_fuer_zeitkennzahlen | 132986 |
| zeilen_in_datei_gesamt | 144000 |

Nicht-200 wird gezaehlt, aber nicht entfernt-und-vergessen: die Zeilen gehen nicht in die Zeitkennzahlen und erscheinen als Verfuegbarkeit unter A5. Keine Ausreisserentfernung — langsame, aber erfolgreiche Requests bleiben drin.

## A1 Auslieferung cachebarer Seiten (ttfb_ms)

Gruppe cachebar: archive, feed, home, single.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 81.50 | 194.30 | 282.90 | 3960.00 | 13300 | 8 | 6.02 |
| h2 | 161.40 | 269.70 | 293.70 | 1711.00 | 13295 | 2 | 1.50 |
| h3 | 95.70 | 309.31 | 456.00 | 5387.70 | 13298 | 9 | 6.77 |
| h4 | 40.20 | 67.20 | 73.20 | 250.70 | 13300 | 0 | 0.00 |

## A1 Paarweiser Vergleich cachebar

Bootstrap ueber 665 Runden. `diff_ms` ist p50(b) minus p50(a); negativ heisst b schneller.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 81.50 | 161.40 | 79.90 | 98.04 | 1.98 | 79.40 | 80.60 | h1 schneller |
| h1 | h3 | 81.50 | 95.70 | 14.20 | 17.42 | 1.17 | 13.90 | 14.70 | h1 schneller |
| h1 | h4 | 81.50 | 40.20 | -41.30 | 102.74 | 2.03 | -41.60 | -40.80 | h4 schneller |
| h2 | h3 | 161.40 | 95.70 | -65.70 | 68.65 | 1.69 | -66.20 | -65.30 | h3 schneller |
| h2 | h4 | 161.40 | 40.20 | -121.20 | 301.49 | 4.01 | -121.60 | -120.80 | h4 schneller |
| h3 | h4 | 95.70 | 40.20 | -55.50 | 138.06 | 2.38 | -55.60 | -55.40 | h4 schneller |

## A2 nicht cachebar (ttfb_ms)

Gruppe nicht cachebar: admin.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 96.10 | 136.64 | 236.22 | 1075.60 | 3325 | 1 | 3.01 |
| h2 | 140.20 | 177.60 | 190.45 | 5146.80 | 3325 | 1 | 3.01 |
| h3 | 131.90 | 315.02 | 453.58 | 681.00 | 3325 | 0 | 0.00 |
| h4 | 144.40 | 165.20 | 176.30 | 731.70 | 3325 | 0 | 0.00 |

## A2 Paarweiser Vergleich nicht cachebar

Bootstrap ueber 665 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 96.10 | 140.20 | 44.10 | 45.89 | 1.46 | 43.50 | 44.50 | h1 schneller |
| h1 | h3 | 96.10 | 131.90 | 35.80 | 37.25 | 1.37 | 35.20 | 36.40 | h1 schneller |
| h1 | h4 | 96.10 | 144.40 | 48.30 | 50.26 | 1.50 | 47.10 | 49.10 | h1 schneller |
| h2 | h3 | 140.20 | 131.90 | -8.30 | 6.29 | 1.06 | -8.80 | -7.70 | gleichauf |
| h2 | h4 | 140.20 | 144.40 | 4.20 | 3.00 | 1.03 | 3.20 | 4.90 | gleichauf |
| h3 | h4 | 131.90 | 144.40 | 12.50 | 9.48 | 1.09 | 11.20 | 13.40 | gleichauf |

## A3 Stabilitaet cachebar (ttfb_ms)

p95, p99, Maximum und Anzahl ueber 1 s. Ohne Ausreisserentfernung. Ein paarweiser Vergleich steht hier nicht: die Regel aus Abschnitt 7 ist fuer Mediandifferenzen definiert, und fuer genau diese Gruppen steht er bereits unter A1 beziehungsweise A2.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 81.50 | 194.30 | 282.90 | 3960.00 | 13300 | 8 | 6.02 |
| h2 | 161.40 | 269.70 | 293.70 | 1711.00 | 13295 | 2 | 1.50 |
| h3 | 95.70 | 309.31 | 456.00 | 5387.70 | 13298 | 9 | 6.77 |
| h4 | 40.20 | 67.20 | 73.20 | 250.70 | 13300 | 0 | 0.00 |

## A3 Stabilitaet nicht cachebar (ttfb_ms)

p95, p99, Maximum und Anzahl ueber 1 s. Ohne Ausreisserentfernung. Ein paarweiser Vergleich steht hier nicht: die Regel aus Abschnitt 7 ist fuer Mediandifferenzen definiert, und fuer genau diese Gruppen steht er bereits unter A1 beziehungsweise A2.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 96.10 | 136.64 | 236.22 | 1075.60 | 3325 | 1 | 3.01 |
| h2 | 140.20 | 177.60 | 190.45 | 5146.80 | 3325 | 1 | 3.01 |
| h3 | 131.90 | 315.02 | 453.58 | 681.00 | 3325 | 0 | 0.00 |
| h4 | 144.40 | 165.20 | 176.30 | 731.70 | 3325 | 0 | 0.00 |

## A3 h3: Stabilitaet mit und ohne 02:00-03:00 UTC

Regelmaessige, vom Hoster verursachte Langsamkeit wird nicht entfernt (Plan, Abschnitt 8.2). Der Hauptwert ist der MIT Fenster; die Variante ohne Fenster zeigt nur, wie gross der Anteil ist.

| gruppe | variante | host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|---|---|
| cachebar | mit Fenster (Hauptwert) | h3 | 95.70 | 309.31 | 456.00 | 5387.70 | 13298 | 9 | 6.77 |
| cachebar | ohne Fenster | h3 | 95.60 | 103.70 | 433.36 | 5387.70 | 12738 | 9 | 7.07 |
| nicht cachebar | mit Fenster (Hauptwert) | h3 | 131.90 | 315.02 | 453.58 | 681.00 | 3325 | 0 | 0.00 |
| nicht cachebar | ohne Fenster | h3 | 131.40 | 160.48 | 436.33 | 681.00 | 3185 | 0 | 0.00 |

## A4 Stundenprofil (ttfb_ms, p50 und p95)

Je Gruppe, UTC-Stunde und Ziel.

| gruppe | stunde_utc | host_key | p50_ms | p95_ms | n |
|---|---|---|---|---|---|
| cachebar | 00 | h1 | 82.50 | 194.20 | 560 |
| cachebar | 00 | h2 | 160.30 | 276.41 | 560 |
| cachebar | 00 | h3 | 95.10 | 100.30 | 560 |
| cachebar | 00 | h4 | 39.90 | 63.71 | 560 |
| cachebar | 01 | h1 | 80.45 | 200.53 | 560 |
| cachebar | 01 | h2 | 163.60 | 276.21 | 560 |
| cachebar | 01 | h3 | 95.20 | 100.51 | 560 |
| cachebar | 01 | h4 | 39.80 | 63.50 | 560 |
| cachebar | 02 | h1 | 81.10 | 193.41 | 560 |
| cachebar | 02 | h2 | 161.40 | 272.81 | 560 |
| cachebar | 02 | h3 | 414.95 | 464.81 | 560 |
| cachebar | 02 | h4 | 40.30 | 64.50 | 560 |
| cachebar | 03 | h1 | 81.80 | 197.03 | 560 |
| cachebar | 03 | h2 | 163.40 | 274.00 | 560 |
| cachebar | 03 | h3 | 173.40 | 458.62 | 560 |
| cachebar | 03 | h4 | 40.05 | 65.00 | 560 |
| cachebar | 04 | h1 | 81.30 | 193.93 | 560 |
| cachebar | 04 | h2 | 160.60 | 266.31 | 559 |
| cachebar | 04 | h3 | 95.40 | 99.80 | 560 |
| cachebar | 04 | h4 | 40.10 | 64.30 | 560 |
| cachebar | 05 | h1 | 82.25 | 220.61 | 560 |
| cachebar | 05 | h2 | 160.40 | 268.62 | 558 |
| cachebar | 05 | h3 | 95.25 | 100.20 | 560 |
| cachebar | 05 | h4 | 40.00 | 66.20 | 560 |
| cachebar | 06 | h1 | 83.80 | 202.21 | 560 |
| cachebar | 06 | h2 | 161.85 | 268.31 | 560 |
| cachebar | 06 | h3 | 94.90 | 101.11 | 560 |
| cachebar | 06 | h4 | 39.80 | 65.71 | 560 |
| cachebar | 07 | h1 | 82.35 | 192.01 | 560 |
| cachebar | 07 | h2 | 161.85 | 269.92 | 560 |
| cachebar | 07 | h3 | 95.50 | 100.70 | 560 |
| cachebar | 07 | h4 | 39.80 | 67.20 | 560 |
| cachebar | 08 | h1 | 83.60 | 191.61 | 560 |
| cachebar | 08 | h2 | 162.50 | 271.94 | 560 |
| cachebar | 08 | h3 | 95.45 | 101.70 | 560 |
| cachebar | 08 | h4 | 40.30 | 68.11 | 560 |
| cachebar | 09 | h1 | 81.70 | 186.44 | 560 |
| cachebar | 09 | h2 | 161.35 | 270.70 | 560 |
| cachebar | 09 | h3 | 95.80 | 101.91 | 560 |
| cachebar | 09 | h4 | 40.00 | 67.00 | 560 |
| cachebar | 10 | h1 | 85.25 | 389.20 | 560 |
| cachebar | 10 | h2 | 160.85 | 266.71 | 560 |
| cachebar | 10 | h3 | 95.80 | 101.80 | 560 |
| cachebar | 10 | h4 | 40.40 | 68.52 | 560 |
| cachebar | 11 | h1 | 81.45 | 190.27 | 560 |
| cachebar | 11 | h2 | 159.50 | 266.58 | 559 |
| cachebar | 11 | h3 | 95.50 | 101.00 | 560 |
| cachebar | 11 | h4 | 40.00 | 67.90 | 540 |
| cachebar | 12 | h1 | 81.60 | 190.85 | 560 |
| cachebar | 12 | h2 | 161.35 | 266.02 | 540 |
| cachebar | 12 | h3 | 95.60 | 100.60 | 540 |
| cachebar | 12 | h4 | 40.30 | 66.70 | 540 |
| cachebar | 13 | h1 | 80.55 | 193.76 | 540 |
| cachebar | 13 | h2 | 161.25 | 272.95 | 540 |
| cachebar | 13 | h3 | 95.70 | 101.30 | 540 |
| cachebar | 13 | h4 | 40.80 | 69.10 | 540 |
| cachebar | 14 | h1 | 81.40 | 184.84 | 540 |
| cachebar | 14 | h2 | 161.35 | 268.56 | 560 |
| cachebar | 14 | h3 | 95.65 | 101.00 | 540 |
| cachebar | 14 | h4 | 40.30 | 69.10 | 560 |
| cachebar | 15 | h1 | 81.65 | 189.61 | 540 |
| cachebar | 15 | h2 | 162.60 | 262.31 | 540 |
| cachebar | 15 | h3 | 95.70 | 102.30 | 540 |
| cachebar | 15 | h4 | 40.50 | 68.01 | 540 |
| cachebar | 16 | h1 | 80.75 | 189.50 | 560 |
| cachebar | 16 | h2 | 160.10 | 264.42 | 539 |
| cachebar | 16 | h3 | 95.60 | 100.80 | 540 |
| cachebar | 16 | h4 | 40.60 | 68.41 | 540 |
| cachebar | 17 | h1 | 80.25 | 196.71 | 540 |
| cachebar | 17 | h2 | 161.95 | 268.30 | 540 |
| cachebar | 17 | h3 | 95.50 | 101.30 | 560 |
| cachebar | 17 | h4 | 40.20 | 70.80 | 540 |
| cachebar | 18 | h1 | 80.10 | 204.01 | 540 |
| cachebar | 18 | h2 | 162.70 | 271.74 | 540 |
| cachebar | 18 | h3 | 95.60 | 103.00 | 540 |
| cachebar | 18 | h4 | 40.30 | 69.21 | 540 |
| cachebar | 19 | h1 | 80.35 | 190.20 | 540 |
| cachebar | 19 | h2 | 162.15 | 268.20 | 540 |
| cachebar | 19 | h3 | 95.80 | 113.69 | 540 |
| cachebar | 19 | h4 | 40.30 | 68.10 | 560 |
| cachebar | 20 | h1 | 80.00 | 193.88 | 540 |
| cachebar | 20 | h2 | 160.45 | 272.10 | 560 |
| cachebar | 20 | h3 | 95.80 | 124.74 | 558 |
| cachebar | 20 | h4 | 40.40 | 67.50 | 560 |
| cachebar | 21 | h1 | 80.80 | 190.69 | 560 |
| cachebar | 21 | h2 | 160.05 | 261.12 | 560 |
| cachebar | 21 | h3 | 95.80 | 105.75 | 560 |
| cachebar | 21 | h4 | 40.40 | 66.81 | 560 |
| cachebar | 22 | h1 | 80.00 | 187.60 | 560 |
| cachebar | 22 | h2 | 160.90 | 266.41 | 560 |
| cachebar | 22 | h3 | 95.45 | 102.20 | 560 |
| cachebar | 22 | h4 | 40.40 | 66.10 | 560 |
| cachebar | 23 | h1 | 80.95 | 189.98 | 560 |
| cachebar | 23 | h2 | 161.90 | 271.67 | 560 |
| cachebar | 23 | h3 | 95.60 | 101.60 | 560 |
| cachebar | 23 | h4 | 40.40 | 65.20 | 560 |
| nicht cachebar | 00 | h1 | 95.20 | 132.51 | 140 |
| nicht cachebar | 00 | h2 | 138.40 | 170.46 | 140 |
| nicht cachebar | 00 | h3 | 128.25 | 148.37 | 140 |
| nicht cachebar | 00 | h4 | 139.75 | 166.81 | 140 |
| nicht cachebar | 01 | h1 | 93.85 | 117.86 | 140 |
| nicht cachebar | 01 | h2 | 140.45 | 168.44 | 140 |
| nicht cachebar | 01 | h3 | 128.20 | 140.78 | 140 |
| nicht cachebar | 01 | h4 | 140.20 | 164.04 | 140 |
| nicht cachebar | 02 | h1 | 95.65 | 123.23 | 140 |
| nicht cachebar | 02 | h2 | 141.10 | 179.00 | 140 |
| nicht cachebar | 02 | h3 | 380.85 | 463.30 | 140 |
| nicht cachebar | 02 | h4 | 143.05 | 164.44 | 140 |
| nicht cachebar | 03 | h1 | 96.00 | 145.40 | 140 |
| nicht cachebar | 03 | h2 | 142.15 | 187.91 | 140 |
| nicht cachebar | 03 | h3 | 274.10 | 463.39 | 140 |
| nicht cachebar | 03 | h4 | 143.95 | 163.52 | 140 |
| nicht cachebar | 04 | h1 | 95.20 | 128.61 | 140 |
| nicht cachebar | 04 | h2 | 138.80 | 170.03 | 140 |
| nicht cachebar | 04 | h3 | 129.05 | 160.56 | 140 |
| nicht cachebar | 04 | h4 | 145.15 | 165.65 | 140 |
| nicht cachebar | 05 | h1 | 96.45 | 204.41 | 140 |
| nicht cachebar | 05 | h2 | 139.70 | 174.27 | 140 |
| nicht cachebar | 05 | h3 | 130.45 | 141.16 | 140 |
| nicht cachebar | 05 | h4 | 140.15 | 165.03 | 140 |
| nicht cachebar | 06 | h1 | 96.25 | 127.42 | 140 |
| nicht cachebar | 06 | h2 | 140.05 | 174.16 | 140 |
| nicht cachebar | 06 | h3 | 128.70 | 141.03 | 140 |
| nicht cachebar | 06 | h4 | 143.85 | 164.92 | 140 |
| nicht cachebar | 07 | h1 | 96.05 | 178.99 | 140 |
| nicht cachebar | 07 | h2 | 139.65 | 166.04 | 140 |
| nicht cachebar | 07 | h3 | 127.70 | 143.56 | 140 |
| nicht cachebar | 07 | h4 | 144.65 | 168.98 | 140 |
| nicht cachebar | 08 | h1 | 97.10 | 136.47 | 140 |
| nicht cachebar | 08 | h2 | 140.35 | 180.31 | 140 |
| nicht cachebar | 08 | h3 | 131.70 | 150.48 | 140 |
| nicht cachebar | 08 | h4 | 144.80 | 163.33 | 140 |
| nicht cachebar | 09 | h1 | 96.30 | 154.64 | 140 |
| nicht cachebar | 09 | h2 | 141.30 | 182.42 | 140 |
| nicht cachebar | 09 | h3 | 132.70 | 158.11 | 140 |
| nicht cachebar | 09 | h4 | 144.55 | 165.21 | 140 |
| nicht cachebar | 10 | h1 | 97.40 | 306.47 | 140 |
| nicht cachebar | 10 | h2 | 139.85 | 176.60 | 140 |
| nicht cachebar | 10 | h3 | 133.80 | 159.89 | 140 |
| nicht cachebar | 10 | h4 | 145.25 | 164.52 | 140 |
| nicht cachebar | 11 | h1 | 96.50 | 127.61 | 140 |
| nicht cachebar | 11 | h2 | 140.30 | 179.05 | 140 |
| nicht cachebar | 11 | h3 | 131.75 | 157.85 | 140 |
| nicht cachebar | 11 | h4 | 145.10 | 165.82 | 135 |
| nicht cachebar | 12 | h1 | 97.95 | 152.44 | 140 |
| nicht cachebar | 12 | h2 | 140.20 | 175.36 | 135 |
| nicht cachebar | 12 | h3 | 133.00 | 155.40 | 135 |
| nicht cachebar | 12 | h4 | 144.10 | 165.19 | 135 |
| nicht cachebar | 13 | h1 | 96.90 | 176.20 | 135 |
| nicht cachebar | 13 | h2 | 139.90 | 181.53 | 135 |
| nicht cachebar | 13 | h3 | 131.10 | 145.82 | 135 |
| nicht cachebar | 13 | h4 | 146.00 | 165.46 | 135 |
| nicht cachebar | 14 | h1 | 97.30 | 133.95 | 135 |
| nicht cachebar | 14 | h2 | 139.45 | 163.98 | 140 |
| nicht cachebar | 14 | h3 | 132.80 | 144.82 | 135 |
| nicht cachebar | 14 | h4 | 145.55 | 164.51 | 140 |
| nicht cachebar | 15 | h1 | 96.60 | 121.32 | 135 |
| nicht cachebar | 15 | h2 | 140.00 | 180.72 | 135 |
| nicht cachebar | 15 | h3 | 131.20 | 143.12 | 135 |
| nicht cachebar | 15 | h4 | 144.70 | 164.09 | 135 |
| nicht cachebar | 16 | h1 | 97.80 | 134.42 | 140 |
| nicht cachebar | 16 | h2 | 140.00 | 172.31 | 135 |
| nicht cachebar | 16 | h3 | 123.60 | 143.86 | 135 |
| nicht cachebar | 16 | h4 | 145.60 | 167.48 | 135 |
| nicht cachebar | 17 | h1 | 96.20 | 130.68 | 135 |
| nicht cachebar | 17 | h2 | 140.70 | 180.08 | 135 |
| nicht cachebar | 17 | h3 | 131.75 | 146.86 | 140 |
| nicht cachebar | 17 | h4 | 146.40 | 166.42 | 135 |
| nicht cachebar | 18 | h1 | 96.10 | 123.92 | 135 |
| nicht cachebar | 18 | h2 | 140.60 | 180.44 | 135 |
| nicht cachebar | 18 | h3 | 129.70 | 154.72 | 135 |
| nicht cachebar | 18 | h4 | 143.70 | 162.26 | 135 |
| nicht cachebar | 19 | h1 | 95.90 | 121.56 | 135 |
| nicht cachebar | 19 | h2 | 141.00 | 165.20 | 135 |
| nicht cachebar | 19 | h3 | 131.90 | 224.94 | 135 |
| nicht cachebar | 19 | h4 | 145.15 | 165.11 | 140 |
| nicht cachebar | 20 | h1 | 96.40 | 124.90 | 135 |
| nicht cachebar | 20 | h2 | 141.20 | 181.14 | 140 |
| nicht cachebar | 20 | h3 | 132.80 | 181.33 | 140 |
| nicht cachebar | 20 | h4 | 144.90 | 163.18 | 140 |
| nicht cachebar | 21 | h1 | 95.70 | 158.44 | 140 |
| nicht cachebar | 21 | h2 | 139.20 | 179.82 | 140 |
| nicht cachebar | 21 | h3 | 132.20 | 145.92 | 140 |
| nicht cachebar | 21 | h4 | 143.90 | 167.25 | 140 |
| nicht cachebar | 22 | h1 | 95.30 | 129.36 | 140 |
| nicht cachebar | 22 | h2 | 140.65 | 170.66 | 140 |
| nicht cachebar | 22 | h3 | 126.30 | 141.60 | 140 |
| nicht cachebar | 22 | h4 | 142.20 | 163.52 | 140 |
| nicht cachebar | 23 | h1 | 93.45 | 131.39 | 140 |
| nicht cachebar | 23 | h2 | 139.45 | 172.11 | 140 |
| nicht cachebar | 23 | h3 | 131.85 | 142.04 | 140 |
| nicht cachebar | 23 | h4 | 145.00 | 164.42 | 140 |

## A4 Abendfenster 16-20 UTC, cachebar (ttfb_ms)

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 80.40 | 196.03 | 252.35 | 363.40 | 2180 | 0 | 0.00 |
| h2 | 161.60 | 268.11 | 288.10 | 604.30 | 2159 | 0 | 0.00 |
| h3 | 95.60 | 102.41 | 137.82 | 5387.70 | 2180 | 4 | 18.35 |
| h4 | 40.30 | 69.20 | 75.52 | 250.70 | 2180 | 0 | 0.00 |

## A4 Abendfenster 16-20 UTC, paarweiser Vergleich

Bootstrap ueber 110 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 80.40 | 161.60 | 81.20 | 101.00 | 2.01 | 80.20 | 82.40 | h1 schneller |
| h1 | h3 | 80.40 | 95.60 | 15.20 | 18.91 | 1.19 | 14.50 | 16.00 | h1 schneller |
| h1 | h4 | 80.40 | 40.30 | -40.10 | 99.50 | 2.00 | -40.80 | -39.30 | h4 schneller |
| h2 | h3 | 161.60 | 95.60 | -66.00 | 69.04 | 1.69 | -66.95 | -65.10 | h3 schneller |
| h2 | h4 | 161.60 | 40.30 | -121.30 | 300.99 | 4.01 | -122.25 | -120.40 | h4 schneller |
| h3 | h4 | 95.60 | 40.30 | -55.30 | 137.22 | 2.37 | -55.50 | -55.10 | h4 schneller |

## A4 Nachtfenster 00-04 UTC, cachebar (ttfb_ms)

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 81.30 | 196.10 | 266.95 | 700.50 | 2240 | 0 | 0.00 |
| h2 | 162.35 | 275.00 | 296.96 | 444.40 | 2240 | 0 | 0.00 |
| h3 | 96.90 | 456.00 | 466.86 | 680.00 | 2240 | 0 | 0.00 |
| h4 | 40.00 | 64.10 | 69.62 | 150.10 | 2240 | 0 | 0.00 |

## A4 Nachtfenster 00-04 UTC, paarweiser Vergleich

Bootstrap ueber 112 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 81.30 | 162.35 | 81.05 | 99.69 | 2.00 | 79.30 | 82.10 | h1 schneller |
| h1 | h3 | 81.30 | 96.90 | 15.60 | 19.19 | 1.19 | 14.50 | 17.80 | h1 schneller |
| h1 | h4 | 81.30 | 40.00 | -41.30 | 103.25 | 2.03 | -42.10 | -40.60 | h4 schneller |
| h2 | h3 | 162.35 | 96.90 | -65.45 | 67.54 | 1.68 | -66.50 | -62.95 | h3 schneller |
| h2 | h4 | 162.35 | 40.00 | -122.35 | 305.88 | 4.06 | -123.10 | -120.85 | h4 schneller |
| h3 | h4 | 96.90 | 40.00 | -56.90 | 142.25 | 2.42 | -58.90 | -56.20 | h4 schneller |

## A5 Verfuegbarkeit

Soll sind 95 Runden je vollem Tag, 7 Tage im Fenster. Im Fenster wurden insgesamt 665 verschiedene Runden gesehen. Kein paarweiser Vergleich: Abschnitt 7 regelt Mediandifferenzen von Antwortzeiten, nicht Anteile.

| host_key | requests_gesamt | nicht_200 | nicht_200_prozent | runden_beobachtet | runden_soll | runden_fehlend |
|---|---|---|---|---|---|---|
| h1 | 33250 | 0 | 0.00 | 665 | 665 | 0 |
| h2 | 33250 | 10 | 0.03 | 665 | 665 | 0 |
| h3 | 33250 | 4 | 0.01 | 665 | 665 | 0 |
| h4 | 33250 | 0 | 0.00 | 665 | 665 | 0 |

## Segmente (Plan, Abschnitt 8.1)

Jede von der Drift-Erkennung gemeldete Aenderung teilt die Reihe des betroffenen Ziels. Berichtet werden das volle Fenster als Hauptwert und jedes Segment einzeln. Grenzen stehen in `config/segments.txt`.

| host_key | segment | gruppe | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k | grund |
|---|---|---|---|---|---|---|---|---|---|---|
| h1 | volles Fenster | cachebar | 81.50 | 194.30 | 282.90 | 3960.00 | 13300 | 8 | 6.02 |  |
| h1 | volles Fenster | nicht cachebar | 96.10 | 136.64 | 236.22 | 1075.60 | 3325 | 1 | 3.01 |  |
| h2 | volles Fenster | cachebar | 161.40 | 269.70 | 293.70 | 1711.00 | 13295 | 2 | 1.50 |  |
| h2 | volles Fenster | nicht cachebar | 140.20 | 177.60 | 190.45 | 5146.80 | 3325 | 1 | 3.01 |  |
| h3 | volles Fenster | cachebar | 95.70 | 309.31 | 456.00 | 5387.70 | 13298 | 9 | 6.77 |  |
| h3 | volles Fenster | nicht cachebar | 131.90 | 315.02 | 453.58 | 681.00 | 3325 | 0 | 0.00 |  |
| h4 | volles Fenster | cachebar | 40.20 | 67.20 | 73.20 | 250.70 | 13300 | 0 | 0.00 |  |
| h4 | volles Fenster | nicht cachebar | 144.40 | 165.20 | 176.30 | 731.70 | 3325 | 0 | 0.00 |  |
| h4 | 2026-09-21T00:00 bis 2026-09-24T04:17 | cachebar | 39.80 | 66.70 | 72.56 | 150.10 | 6040 | 0 | 0.00 |  |
| h4 | 2026-09-21T00:00 bis 2026-09-24T04:17 | nicht cachebar | 134.70 | 158.56 | 169.75 | 731.70 | 1510 | 0 | 0.00 |  |
| h4 | ab 2026-09-24T04:17 | cachebar | 40.50 | 67.70 | 73.90 | 250.70 | 7260 | 0 | 0.00 | Imunify-Security-Plugin flottenweit automatisch ausgerollt (Imunify360), erkannt durch die Drift-Pruefung |
| h4 | ab 2026-09-24T04:17 | nicht cachebar | 147.80 | 166.90 | 178.72 | 258.40 | 1815 | 0 | 0.00 | Imunify-Security-Plugin flottenweit automatisch ausgerollt (Imunify360), erkannt durch die Drift-Pruefung |

## Plausibilitaetspruefung (keine Kernaussage)

p50 ueber ALLE URLs je Ziel, `ttfb_ms`, im Auswertungsfenster. Diese Groesse ist im Plan nicht vorgesehen — sie dient nur dem Abgleich mit der Wochenauswertung vom 28.09.2026.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 86.80 | 191.78 | 280.00 | 3960.00 | 16625 | 9 | 5.41 |
| h2 | 156.50 | 265.10 | 290.56 | 5146.80 | 16620 | 3 | 1.81 |
| h3 | 96.40 | 310.19 | 455.50 | 5387.70 | 16623 | 9 | 5.41 |
| h4 | 41.80 | 151.00 | 165.28 | 731.70 | 16625 | 0 | 0.00 |

## Detailtabellen (keine Kernaussage)

Hier steht auch `total_ms`. Die Differenz zu `ttfb_ms` enthaelt die Uebertragung und waechst mit der Seitengroesse — sie misst damit auch Theme und Assets, nicht nur den Hoster.

| metric | url_key | host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|---|---|
| ttfb_ms | admin | h1 | 96.10 | 136.64 | 236.22 | 1075.60 | 3325 | 1 | 3.01 |
| ttfb_ms | admin | h2 | 140.20 | 177.60 | 190.45 | 5146.80 | 3325 | 1 | 3.01 |
| ttfb_ms | admin | h3 | 131.90 | 315.02 | 453.58 | 681.00 | 3325 | 0 | 0.00 |
| ttfb_ms | admin | h4 | 144.40 | 165.20 | 176.30 | 731.70 | 3325 | 0 | 0.00 |
| ttfb_ms | archive | h1 | 71.00 | 175.28 | 235.30 | 894.60 | 3325 | 0 | 0.00 |
| ttfb_ms | archive | h2 | 163.80 | 199.38 | 212.20 | 1173.70 | 3325 | 1 | 3.01 |
| ttfb_ms | archive | h3 | 95.70 | 307.57 | 452.45 | 5387.70 | 3324 | 3 | 9.03 |
| ttfb_ms | archive | h4 | 39.60 | 64.80 | 69.75 | 114.20 | 3325 | 0 | 0.00 |
| ttfb_ms | feed | h1 | 88.20 | 138.84 | 231.06 | 772.50 | 3325 | 0 | 0.00 |
| ttfb_ms | feed | h2 | 126.80 | 165.09 | 175.36 | 1711.00 | 3322 | 1 | 3.01 |
| ttfb_ms | feed | h3 | 95.60 | 308.28 | 456.18 | 3006.80 | 3325 | 3 | 9.02 |
| ttfb_ms | feed | h4 | 39.20 | 62.10 | 69.00 | 205.30 | 3325 | 0 | 0.00 |
| ttfb_ms | home | h1 | 90.50 | 207.68 | 337.48 | 3701.70 | 3325 | 5 | 15.04 |
| ttfb_ms | home | h2 | 247.70 | 289.38 | 312.03 | 826.40 | 3324 | 0 | 0.00 |
| ttfb_ms | home | h3 | 95.70 | 308.37 | 456.92 | 825.50 | 3324 | 0 | 0.00 |
| ttfb_ms | home | h4 | 49.10 | 69.80 | 75.98 | 250.70 | 3325 | 0 | 0.00 |
| ttfb_ms | single | h1 | 72.60 | 194.90 | 278.81 | 3960.00 | 3325 | 3 | 9.02 |
| ttfb_ms | single | h2 | 156.30 | 194.58 | 208.53 | 594.80 | 3324 | 0 | 0.00 |
| ttfb_ms | single | h3 | 95.70 | 305.44 | 457.24 | 3968.70 | 3325 | 3 | 9.02 |
| ttfb_ms | single | h4 | 40.30 | 67.50 | 73.63 | 150.10 | 3325 | 0 | 0.00 |
| total_ms | admin | h1 | 137.30 | 178.38 | 280.88 | 1230.80 | 3325 | 1 | 3.01 |
| total_ms | admin | h2 | 169.00 | 207.66 | 222.05 | 5175.00 | 3325 | 1 | 3.01 |
| total_ms | admin | h3 | 182.10 | 497.44 | 721.79 | 945.00 | 3325 | 0 | 0.00 |
| total_ms | admin | h4 | 156.10 | 177.10 | 188.40 | 743.40 | 3325 | 0 | 0.00 |
| total_ms | archive | h1 | 93.80 | 196.56 | 256.19 | 1038.80 | 3325 | 1 | 3.01 |
| total_ms | archive | h2 | 192.40 | 228.08 | 240.70 | 1201.90 | 3325 | 1 | 3.01 |
| total_ms | archive | h3 | 135.90 | 427.90 | 671.10 | 6441.80 | 3324 | 4 | 12.03 |
| total_ms | archive | h4 | 56.60 | 81.80 | 86.78 | 131.40 | 3325 | 0 | 0.00 |
| total_ms | feed | h1 | 121.10 | 171.86 | 266.59 | 855.50 | 3325 | 0 | 0.00 |
| total_ms | feed | h2 | 229.30 | 268.00 | 297.70 | 1823.10 | 3322 | 1 | 3.01 |
| total_ms | feed | h3 | 137.40 | 433.06 | 676.01 | 3231.70 | 3325 | 6 | 18.05 |
| total_ms | feed | h4 | 56.30 | 79.10 | 86.10 | 222.10 | 3325 | 0 | 0.00 |
| total_ms | home | h1 | 125.50 | 244.88 | 370.64 | 3885.10 | 3325 | 5 | 15.04 |
| total_ms | home | h2 | 305.50 | 347.68 | 372.56 | 884.30 | 3324 | 0 | 0.00 |
| total_ms | home | h3 | 155.10 | 531.46 | 785.18 | 1244.60 | 3324 | 1 | 3.01 |
| total_ms | home | h4 | 71.60 | 92.70 | 99.00 | 273.40 | 3325 | 0 | 0.00 |
| total_ms | single | h1 | 91.40 | 213.58 | 297.31 | 4085.80 | 3325 | 3 | 9.02 |
| total_ms | single | h2 | 171.10 | 209.60 | 225.61 | 609.70 | 3324 | 0 | 0.00 |
| total_ms | single | h3 | 117.00 | 378.50 | 573.06 | 4383.00 | 3325 | 3 | 9.02 |
| total_ms | single | h4 | 51.70 | 78.98 | 85.28 | 161.30 | 3325 | 0 | 0.00 |

## Erzeugte CSV-Dateien

- `00-filter.csv`
- `a1-cachebar.csv`
- `a1-cachebar-vergleich.csv`
- `a2-nicht-cachebar.csv`
- `a2-nicht-cachebar-vergleich.csv`
- `a3-stabilitaet-cachebar.csv`
- `a3-stabilitaet-nicht-cachebar.csv`
- `a3-h3-wartungsfenster.csv`
- `a4-stundenprofil.csv`
- `a4-abend.csv`
- `a4-abend-vergleich.csv`
- `a4-nacht.csv`
- `a4-nacht-vergleich.csv`
- `a5-verfuegbarkeit.csv`
- `08-segmente.csv`
- `07-plausibilitaet.csv`
- `09-detail-je-url.csv`

