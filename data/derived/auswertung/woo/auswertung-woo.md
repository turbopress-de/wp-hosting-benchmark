# Auswertung woo (default)

Erzeugt nach `docs/auswertungsplan.md`, praeregistriert als Tag `praereg-woo-2026-09-28`.

| Angabe | Wert |
|---|---|
| Phase | woo |
| Auswertungsfenster (UTC) | 2026-09-29T00:00:00Z bis 2026-10-05T23:59:59Z |
| Rohdatei | `data/raw/woo-default.csv` |
| sha256 der Rohdatei | `e67a0098b158a9d68043829cda3bc0350773f58f94b0adb0bbe078baeddb02cf` |
| Skriptstand | `f890485` |
| Perzentilmethode | lineare Interpolation zwischen benachbarten Raengen |
| Bootstrap | 10000 Wiederholungen ueber Runden, Seed 20260928 |
| Schwelle "schneller" | Faktor mindestens 1.10 UND 95-%-KI der Mediandifferenz ohne 0 (Plan Abschnitt 7, Nachtrag 2) |

Primaere Messgroesse ist `ttfb_ms`. `total_ms` erscheint ausschliesslich in den Detailtabellen am Ende und begruendet keine Kernaussage (Plan, Abschnitt 4.1).

## Filter (Plan, Abschnitt 3)

| filter | entfernte_zeilen |
|---|---|
| ausserhalb_auswertungsfenster | 18920 |
| commit_nicht_rekonstruierbar | 0 |
| run_id_in_excluded_runs | 0 |
| http_status_nicht_200 | 32 |
| value_ms_leer_oder_nicht_numerisch | 0 |
| verbleibend_fuer_zeitkennzahlen | 292128 |
| zeilen_in_datei_gesamt | 311080 |

Nicht-200 wird gezaehlt, aber nicht entfernt-und-vergessen: die Zeilen gehen nicht in die Zeitkennzahlen und erscheinen als Verfuegbarkeit unter A5. Keine Ausreisserentfernung — langsame, aber erfolgreiche Requests bleiben drin.

## A1 Auslieferung cachebarer Seiten (ttfb_ms)

Gruppe cachebar: archive, feed, home, product, product_cat, shop, single.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 71.90 | 149.71 | 206.73 | 846.10 | 23240 | 0 | 0.00 |
| h2 | 261.50 | 357.70 | 395.20 | 1738.40 | 23159 | 12 | 5.18 |
| h3 | 96.30 | 400.22 | 471.93 | 1720.90 | 23275 | 11 | 4.73 |
| h4 | 39.40 | 61.80 | 69.50 | 227.30 | 23275 | 0 | 0.00 |

## A1 Paarweiser Vergleich cachebar

Bootstrap ueber 665 Runden. `diff_ms` ist p50(b) minus p50(a); negativ heisst b schneller.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 71.90 | 261.50 | 189.60 | 263.70 | 3.64 | 188.90 | 190.30 | h1 schneller |
| h1 | h3 | 71.90 | 96.30 | 24.40 | 33.94 | 1.34 | 24.20 | 24.60 | h1 schneller |
| h1 | h4 | 71.90 | 39.40 | -32.50 | 82.49 | 1.82 | -32.60 | -32.30 | h4 schneller |
| h2 | h3 | 261.50 | 96.30 | -165.20 | 171.55 | 2.72 | -165.90 | -164.50 | h3 schneller |
| h2 | h4 | 261.50 | 39.40 | -222.10 | 563.71 | 6.64 | -222.80 | -221.40 | h4 schneller |
| h3 | h4 | 96.30 | 39.40 | -56.90 | 144.42 | 2.44 | -57.00 | -56.80 | h4 schneller |

## A2 nicht cachebar (ttfb_ms)

Gruppe nicht cachebar: admin, cart, checkout, my_account.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 148.10 | 187.60 | 236.52 | 1342.00 | 13280 | 1 | 0.75 |
| h2 | 234.90 | 271.40 | 295.67 | 1225.20 | 13235 | 1 | 0.76 |
| h3 | 216.10 | 456.70 | 598.21 | 3009.70 | 13300 | 29 | 21.80 |
| h4 | 227.40 | 281.40 | 287.30 | 5265.80 | 13300 | 5 | 3.76 |

## A2 Paarweiser Vergleich nicht cachebar

Bootstrap ueber 665 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 148.10 | 234.90 | 86.80 | 58.61 | 1.59 | 86.10 | 87.50 | h1 schneller |
| h1 | h3 | 148.10 | 216.10 | 68.00 | 45.91 | 1.46 | 66.90 | 69.10 | h1 schneller |
| h1 | h4 | 148.10 | 227.40 | 79.30 | 53.54 | 1.54 | 78.80 | 79.85 | h1 schneller |
| h2 | h3 | 234.90 | 216.10 | -18.80 | 8.70 | 1.09 | -20.00 | -17.60 | gleichauf |
| h2 | h4 | 234.90 | 227.40 | -7.50 | 3.30 | 1.03 | -8.10 | -6.80 | gleichauf |
| h3 | h4 | 216.10 | 227.40 | 11.30 | 5.23 | 1.05 | 10.20 | 12.40 | gleichauf |

## A2 Kauf-Funnel (ttfb_ms)

Gruppe Kauf-Funnel: cart, checkout, my_account.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 144.20 | 181.90 | 229.38 | 1342.00 | 9960 | 1 | 1.00 |
| h2 | 230.30 | 264.60 | 287.70 | 859.40 | 9926 | 0 | 0.00 |
| h3 | 214.40 | 457.53 | 596.83 | 3009.70 | 9975 | 21 | 21.05 |
| h4 | 219.50 | 277.03 | 286.43 | 1251.70 | 9975 | 1 | 1.00 |

## A2 Paarweiser Vergleich Kauf-Funnel

Bootstrap ueber 665 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 144.20 | 230.30 | 86.10 | 59.71 | 1.60 | 85.40 | 86.70 | h1 schneller |
| h1 | h3 | 144.20 | 214.40 | 70.20 | 48.68 | 1.49 | 69.00 | 71.40 | h1 schneller |
| h1 | h4 | 144.20 | 219.50 | 75.30 | 52.22 | 1.52 | 74.70 | 75.80 | h1 schneller |
| h2 | h3 | 230.30 | 214.40 | -15.90 | 7.42 | 1.07 | -17.10 | -14.60 | gleichauf |
| h2 | h4 | 230.30 | 219.50 | -10.80 | 4.92 | 1.05 | -11.40 | -10.20 | gleichauf |
| h3 | h4 | 214.40 | 219.50 | 5.10 | 2.38 | 1.02 | 3.90 | 6.20 | gleichauf |

## A3 Stabilitaet cachebar (ttfb_ms)

p95, p99, Maximum und Anzahl ueber 1 s. Ohne Ausreisserentfernung. Ein paarweiser Vergleich steht hier nicht: die Regel aus Abschnitt 7 ist fuer Mediandifferenzen definiert, und fuer genau diese Gruppen steht er bereits unter A1 beziehungsweise A2.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 71.90 | 149.71 | 206.73 | 846.10 | 23240 | 0 | 0.00 |
| h2 | 261.50 | 357.70 | 395.20 | 1738.40 | 23159 | 12 | 5.18 |
| h3 | 96.30 | 400.22 | 471.93 | 1720.90 | 23275 | 11 | 4.73 |
| h4 | 39.40 | 61.80 | 69.50 | 227.30 | 23275 | 0 | 0.00 |

## A3 Stabilitaet nicht cachebar (ttfb_ms)

p95, p99, Maximum und Anzahl ueber 1 s. Ohne Ausreisserentfernung. Ein paarweiser Vergleich steht hier nicht: die Regel aus Abschnitt 7 ist fuer Mediandifferenzen definiert, und fuer genau diese Gruppen steht er bereits unter A1 beziehungsweise A2.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 148.10 | 187.60 | 236.52 | 1342.00 | 13280 | 1 | 0.75 |
| h2 | 234.90 | 271.40 | 295.67 | 1225.20 | 13235 | 1 | 0.76 |
| h3 | 216.10 | 456.70 | 598.21 | 3009.70 | 13300 | 29 | 21.80 |
| h4 | 227.40 | 281.40 | 287.30 | 5265.80 | 13300 | 5 | 3.76 |

## A3 Stabilitaet Kauf-Funnel (ttfb_ms)

p95, p99, Maximum und Anzahl ueber 1 s. Ohne Ausreisserentfernung. Ein paarweiser Vergleich steht hier nicht: die Regel aus Abschnitt 7 ist fuer Mediandifferenzen definiert, und fuer genau diese Gruppen steht er bereits unter A1 beziehungsweise A2.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 144.20 | 181.90 | 229.38 | 1342.00 | 9960 | 1 | 1.00 |
| h2 | 230.30 | 264.60 | 287.70 | 859.40 | 9926 | 0 | 0.00 |
| h3 | 214.40 | 457.53 | 596.83 | 3009.70 | 9975 | 21 | 21.05 |
| h4 | 219.50 | 277.03 | 286.43 | 1251.70 | 9975 | 1 | 1.00 |

## A3 h3: Stabilitaet mit und ohne Nachtfenster

Regelmaessige, vom Hoster verursachte Langsamkeit wird nicht entfernt (Plan, Abschnitt 8.2). Der Hauptwert ist der MIT Fenster; die Variante ohne Fenster zeigt nur, wie gross der Anteil ist. Der Plan nennt 02:00-03:00 UTC. Beobachtet ist das Muster in der woo-Phase von 02:00 bis 04:00 UTC (Stundenprofil unter A4); Nachtrag 5 weist deshalb beide Varianten aus. Die Planvariante ist unveraendert.

| gruppe | variante | host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|---|---|
| cachebar | mit Fenster (Hauptwert) | h3 | 96.30 | 400.22 | 471.93 | 1720.90 | 23275 | 11 | 4.73 |
| cachebar | ohne 02-03 UTC (Plan) | h3 | 96.20 | 297.40 | 455.41 | 1619.00 | 22295 | 9 | 4.04 |
| cachebar | ohne 02-04 UTC (beobachtet, Nachtrag 5) | h3 | 96.10 | 281.13 | 340.37 | 1619.00 | 21315 | 6 | 2.81 |
| nicht cachebar | mit Fenster (Hauptwert) | h3 | 216.10 | 456.70 | 598.21 | 3009.70 | 13300 | 29 | 21.80 |
| nicht cachebar | ohne 02-03 UTC (Plan) | h3 | 214.90 | 301.50 | 564.57 | 3009.70 | 12740 | 25 | 19.62 |
| nicht cachebar | ohne 02-04 UTC (beobachtet, Nachtrag 5) | h3 | 214.40 | 280.00 | 376.06 | 3009.70 | 12180 | 23 | 18.88 |
| Kauf-Funnel | mit Fenster (Hauptwert) | h3 | 214.40 | 457.53 | 596.83 | 3009.70 | 9975 | 21 | 21.05 |
| Kauf-Funnel | ohne 02-03 UTC (Plan) | h3 | 213.30 | 301.50 | 566.07 | 3009.70 | 9555 | 19 | 19.88 |
| Kauf-Funnel | ohne 02-04 UTC (beobachtet, Nachtrag 5) | h3 | 212.90 | 278.20 | 396.91 | 3009.70 | 9135 | 18 | 19.70 |

## A4 Stundenprofil (ttfb_ms, p50 und p95)

Je Gruppe, UTC-Stunde und Ziel.

| gruppe | stunde_utc | host_key | p50_ms | p95_ms | n |
|---|---|---|---|---|---|
| cachebar | 00 | h1 | 71.90 | 177.16 | 945 |
| cachebar | 00 | h2 | 260.90 | 364.02 | 980 |
| cachebar | 00 | h3 | 96.00 | 276.44 | 980 |
| cachebar | 00 | h4 | 39.70 | 59.90 | 980 |
| cachebar | 01 | h1 | 71.90 | 121.70 | 945 |
| cachebar | 01 | h2 | 264.65 | 356.02 | 980 |
| cachebar | 01 | h3 | 95.90 | 270.81 | 980 |
| cachebar | 01 | h4 | 39.70 | 61.10 | 980 |
| cachebar | 02 | h1 | 71.75 | 138.18 | 980 |
| cachebar | 02 | h2 | 263.60 | 351.80 | 945 |
| cachebar | 02 | h3 | 428.00 | 582.97 | 980 |
| cachebar | 02 | h4 | 39.60 | 61.00 | 980 |
| cachebar | 03 | h1 | 71.10 | 118.63 | 980 |
| cachebar | 03 | h2 | 265.50 | 361.51 | 979 |
| cachebar | 03 | h3 | 287.95 | 542.92 | 980 |
| cachebar | 03 | h4 | 39.90 | 61.40 | 980 |
| cachebar | 04 | h1 | 71.70 | 177.65 | 980 |
| cachebar | 04 | h2 | 263.35 | 365.47 | 980 |
| cachebar | 04 | h3 | 96.10 | 284.12 | 980 |
| cachebar | 04 | h4 | 39.70 | 60.71 | 980 |
| cachebar | 05 | h1 | 72.25 | 177.13 | 980 |
| cachebar | 05 | h2 | 262.50 | 364.22 | 977 |
| cachebar | 05 | h3 | 96.00 | 278.12 | 980 |
| cachebar | 05 | h4 | 39.40 | 60.80 | 980 |
| cachebar | 06 | h1 | 72.90 | 180.20 | 980 |
| cachebar | 06 | h2 | 261.70 | 356.03 | 980 |
| cachebar | 06 | h3 | 96.00 | 280.91 | 980 |
| cachebar | 06 | h4 | 39.40 | 61.90 | 980 |
| cachebar | 07 | h1 | 72.40 | 180.01 | 980 |
| cachebar | 07 | h2 | 262.40 | 355.20 | 979 |
| cachebar | 07 | h3 | 96.05 | 281.72 | 980 |
| cachebar | 07 | h4 | 39.25 | 62.00 | 980 |
| cachebar | 08 | h1 | 72.85 | 182.61 | 980 |
| cachebar | 08 | h2 | 260.60 | 359.57 | 979 |
| cachebar | 08 | h3 | 96.20 | 284.23 | 980 |
| cachebar | 08 | h4 | 39.40 | 62.10 | 980 |
| cachebar | 09 | h1 | 72.85 | 184.22 | 980 |
| cachebar | 09 | h2 | 261.40 | 357.41 | 979 |
| cachebar | 09 | h3 | 96.20 | 294.33 | 980 |
| cachebar | 09 | h4 | 39.50 | 64.41 | 980 |
| cachebar | 10 | h1 | 73.15 | 180.21 | 980 |
| cachebar | 10 | h2 | 263.10 | 362.80 | 980 |
| cachebar | 10 | h3 | 96.30 | 280.33 | 980 |
| cachebar | 10 | h4 | 39.20 | 62.20 | 980 |
| cachebar | 11 | h1 | 72.30 | 179.34 | 980 |
| cachebar | 11 | h2 | 261.80 | 359.91 | 980 |
| cachebar | 11 | h3 | 95.90 | 283.21 | 980 |
| cachebar | 11 | h4 | 39.20 | 62.22 | 980 |
| cachebar | 12 | h1 | 71.75 | 126.01 | 980 |
| cachebar | 12 | h2 | 264.05 | 360.41 | 980 |
| cachebar | 12 | h3 | 96.20 | 286.50 | 980 |
| cachebar | 12 | h4 | 39.50 | 60.80 | 945 |
| cachebar | 13 | h1 | 71.90 | 130.03 | 980 |
| cachebar | 13 | h2 | 262.40 | 358.12 | 945 |
| cachebar | 13 | h3 | 96.10 | 287.21 | 980 |
| cachebar | 13 | h4 | 39.50 | 63.04 | 945 |
| cachebar | 14 | h1 | 71.60 | 122.22 | 980 |
| cachebar | 14 | h2 | 260.60 | 355.31 | 980 |
| cachebar | 14 | h3 | 96.20 | 294.28 | 945 |
| cachebar | 14 | h4 | 39.10 | 62.64 | 945 |
| cachebar | 15 | h1 | 72.15 | 118.02 | 980 |
| cachebar | 15 | h2 | 260.05 | 352.72 | 980 |
| cachebar | 15 | h3 | 96.20 | 282.78 | 945 |
| cachebar | 15 | h4 | 39.00 | 62.60 | 980 |
| cachebar | 16 | h1 | 71.70 | 124.91 | 980 |
| cachebar | 16 | h2 | 260.25 | 353.60 | 910 |
| cachebar | 16 | h3 | 96.10 | 274.98 | 945 |
| cachebar | 16 | h4 | 39.20 | 61.76 | 945 |
| cachebar | 17 | h1 | 71.20 | 124.28 | 945 |
| cachebar | 17 | h2 | 258.50 | 357.12 | 944 |
| cachebar | 17 | h3 | 96.00 | 282.50 | 945 |
| cachebar | 17 | h4 | 39.20 | 63.86 | 945 |
| cachebar | 18 | h1 | 71.40 | 120.26 | 945 |
| cachebar | 18 | h2 | 260.80 | 351.13 | 943 |
| cachebar | 18 | h3 | 96.00 | 279.70 | 945 |
| cachebar | 18 | h4 | 38.90 | 61.50 | 945 |
| cachebar | 19 | h1 | 71.90 | 115.92 | 945 |
| cachebar | 19 | h2 | 259.20 | 352.96 | 945 |
| cachebar | 19 | h3 | 96.20 | 277.86 | 945 |
| cachebar | 19 | h4 | 39.20 | 62.74 | 945 |
| cachebar | 20 | h1 | 71.80 | 122.76 | 980 |
| cachebar | 20 | h2 | 259.10 | 354.16 | 945 |
| cachebar | 20 | h3 | 95.80 | 280.76 | 945 |
| cachebar | 20 | h4 | 38.95 | 63.20 | 980 |
| cachebar | 21 | h1 | 71.30 | 122.60 | 945 |
| cachebar | 21 | h2 | 259.70 | 349.40 | 945 |
| cachebar | 21 | h3 | 96.20 | 273.52 | 980 |
| cachebar | 21 | h4 | 39.70 | 62.70 | 980 |
| cachebar | 22 | h1 | 71.70 | 121.36 | 945 |
| cachebar | 22 | h2 | 257.50 | 353.34 | 945 |
| cachebar | 22 | h3 | 96.20 | 279.65 | 980 |
| cachebar | 22 | h4 | 39.60 | 57.51 | 980 |
| cachebar | 23 | h1 | 72.00 | 182.54 | 945 |
| cachebar | 23 | h2 | 261.00 | 366.01 | 979 |
| cachebar | 23 | h3 | 96.25 | 278.74 | 980 |
| cachebar | 23 | h4 | 39.70 | 60.70 | 980 |
| nicht cachebar | 00 | h1 | 144.00 | 177.66 | 540 |
| nicht cachebar | 00 | h2 | 235.95 | 271.70 | 560 |
| nicht cachebar | 00 | h3 | 212.70 | 275.85 | 560 |
| nicht cachebar | 00 | h4 | 226.90 | 281.00 | 560 |
| nicht cachebar | 01 | h1 | 144.45 | 178.63 | 540 |
| nicht cachebar | 01 | h2 | 234.65 | 276.70 | 560 |
| nicht cachebar | 01 | h3 | 210.40 | 267.71 | 560 |
| nicht cachebar | 01 | h4 | 227.55 | 278.93 | 560 |
| nicht cachebar | 02 | h1 | 145.40 | 182.70 | 560 |
| nicht cachebar | 02 | h2 | 235.05 | 280.68 | 540 |
| nicht cachebar | 02 | h3 | 467.50 | 605.01 | 560 |
| nicht cachebar | 02 | h4 | 225.60 | 281.81 | 560 |
| nicht cachebar | 03 | h1 | 144.10 | 184.21 | 560 |
| nicht cachebar | 03 | h2 | 237.30 | 273.61 | 560 |
| nicht cachebar | 03 | h3 | 419.65 | 619.84 | 560 |
| nicht cachebar | 03 | h4 | 229.40 | 283.00 | 560 |
| nicht cachebar | 04 | h1 | 145.20 | 177.77 | 560 |
| nicht cachebar | 04 | h2 | 235.50 | 270.16 | 559 |
| nicht cachebar | 04 | h3 | 216.95 | 284.31 | 560 |
| nicht cachebar | 04 | h4 | 226.50 | 281.01 | 560 |
| nicht cachebar | 05 | h1 | 147.40 | 179.16 | 560 |
| nicht cachebar | 05 | h2 | 236.60 | 274.05 | 559 |
| nicht cachebar | 05 | h3 | 212.35 | 270.45 | 560 |
| nicht cachebar | 05 | h4 | 228.45 | 282.50 | 560 |
| nicht cachebar | 06 | h1 | 149.00 | 197.60 | 560 |
| nicht cachebar | 06 | h2 | 234.55 | 267.11 | 560 |
| nicht cachebar | 06 | h3 | 214.00 | 274.11 | 560 |
| nicht cachebar | 06 | h4 | 226.50 | 284.41 | 560 |
| nicht cachebar | 07 | h1 | 148.75 | 185.60 | 560 |
| nicht cachebar | 07 | h2 | 235.00 | 262.46 | 559 |
| nicht cachebar | 07 | h3 | 214.40 | 270.52 | 560 |
| nicht cachebar | 07 | h4 | 230.75 | 281.70 | 560 |
| nicht cachebar | 08 | h1 | 150.80 | 183.52 | 560 |
| nicht cachebar | 08 | h2 | 234.45 | 269.50 | 560 |
| nicht cachebar | 08 | h3 | 215.75 | 280.12 | 560 |
| nicht cachebar | 08 | h4 | 226.15 | 281.40 | 560 |
| nicht cachebar | 09 | h1 | 151.10 | 196.97 | 560 |
| nicht cachebar | 09 | h2 | 234.55 | 268.15 | 560 |
| nicht cachebar | 09 | h3 | 218.50 | 305.43 | 560 |
| nicht cachebar | 09 | h4 | 225.85 | 280.30 | 560 |
| nicht cachebar | 10 | h1 | 150.60 | 191.74 | 560 |
| nicht cachebar | 10 | h2 | 236.55 | 267.40 | 560 |
| nicht cachebar | 10 | h3 | 217.70 | 298.75 | 560 |
| nicht cachebar | 10 | h4 | 229.15 | 280.30 | 560 |
| nicht cachebar | 11 | h1 | 150.20 | 194.00 | 560 |
| nicht cachebar | 11 | h2 | 235.40 | 272.50 | 560 |
| nicht cachebar | 11 | h3 | 214.60 | 263.81 | 560 |
| nicht cachebar | 11 | h4 | 227.65 | 283.20 | 560 |
| nicht cachebar | 12 | h1 | 150.90 | 197.77 | 560 |
| nicht cachebar | 12 | h2 | 238.10 | 277.91 | 560 |
| nicht cachebar | 12 | h3 | 216.30 | 277.74 | 560 |
| nicht cachebar | 12 | h4 | 229.15 | 281.11 | 540 |
| nicht cachebar | 13 | h1 | 151.05 | 193.80 | 560 |
| nicht cachebar | 13 | h2 | 235.90 | 274.34 | 539 |
| nicht cachebar | 13 | h3 | 215.80 | 286.53 | 560 |
| nicht cachebar | 13 | h4 | 228.45 | 281.90 | 540 |
| nicht cachebar | 14 | h1 | 150.90 | 193.20 | 560 |
| nicht cachebar | 14 | h2 | 234.20 | 272.83 | 560 |
| nicht cachebar | 14 | h3 | 218.00 | 285.12 | 540 |
| nicht cachebar | 14 | h4 | 228.40 | 279.91 | 540 |
| nicht cachebar | 15 | h1 | 148.55 | 194.70 | 560 |
| nicht cachebar | 15 | h2 | 233.55 | 268.90 | 560 |
| nicht cachebar | 15 | h3 | 215.95 | 290.13 | 540 |
| nicht cachebar | 15 | h4 | 228.90 | 281.70 | 560 |
| nicht cachebar | 16 | h1 | 148.70 | 185.43 | 560 |
| nicht cachebar | 16 | h2 | 234.10 | 267.61 | 520 |
| nicht cachebar | 16 | h3 | 213.45 | 278.79 | 540 |
| nicht cachebar | 16 | h4 | 227.30 | 281.61 | 540 |
| nicht cachebar | 17 | h1 | 149.00 | 186.61 | 540 |
| nicht cachebar | 17 | h2 | 232.75 | 269.63 | 540 |
| nicht cachebar | 17 | h3 | 213.15 | 277.63 | 540 |
| nicht cachebar | 17 | h4 | 226.35 | 279.91 | 540 |
| nicht cachebar | 18 | h1 | 147.90 | 180.00 | 540 |
| nicht cachebar | 18 | h2 | 232.55 | 267.00 | 540 |
| nicht cachebar | 18 | h3 | 213.90 | 282.02 | 540 |
| nicht cachebar | 18 | h4 | 225.40 | 281.51 | 540 |
| nicht cachebar | 19 | h1 | 147.60 | 183.01 | 540 |
| nicht cachebar | 19 | h2 | 232.30 | 267.71 | 540 |
| nicht cachebar | 19 | h3 | 213.05 | 279.99 | 540 |
| nicht cachebar | 19 | h4 | 228.15 | 281.00 | 540 |
| nicht cachebar | 20 | h1 | 147.10 | 191.81 | 560 |
| nicht cachebar | 20 | h2 | 234.00 | 270.07 | 539 |
| nicht cachebar | 20 | h3 | 212.15 | 268.51 | 540 |
| nicht cachebar | 20 | h4 | 225.75 | 280.90 | 560 |
| nicht cachebar | 21 | h1 | 147.30 | 184.71 | 540 |
| nicht cachebar | 21 | h2 | 232.25 | 276.24 | 540 |
| nicht cachebar | 21 | h3 | 210.90 | 259.44 | 560 |
| nicht cachebar | 21 | h4 | 226.10 | 278.30 | 560 |
| nicht cachebar | 22 | h1 | 148.20 | 187.91 | 540 |
| nicht cachebar | 22 | h2 | 235.70 | 270.61 | 540 |
| nicht cachebar | 22 | h3 | 215.70 | 270.12 | 560 |
| nicht cachebar | 22 | h4 | 226.60 | 280.30 | 560 |
| nicht cachebar | 23 | h1 | 146.20 | 180.93 | 540 |
| nicht cachebar | 23 | h2 | 235.40 | 268.20 | 560 |
| nicht cachebar | 23 | h3 | 212.70 | 281.88 | 560 |
| nicht cachebar | 23 | h4 | 228.05 | 280.70 | 560 |
| Kauf-Funnel | 00 | h1 | 140.30 | 175.36 | 405 |
| Kauf-Funnel | 00 | h2 | 231.15 | 265.05 | 420 |
| Kauf-Funnel | 00 | h3 | 210.95 | 272.74 | 420 |
| Kauf-Funnel | 00 | h4 | 218.80 | 275.06 | 420 |
| Kauf-Funnel | 01 | h1 | 140.60 | 173.26 | 405 |
| Kauf-Funnel | 01 | h2 | 230.00 | 272.77 | 420 |
| Kauf-Funnel | 01 | h3 | 209.30 | 260.12 | 420 |
| Kauf-Funnel | 01 | h4 | 220.15 | 278.23 | 420 |
| Kauf-Funnel | 02 | h1 | 141.60 | 177.33 | 420 |
| Kauf-Funnel | 02 | h2 | 230.20 | 266.26 | 405 |
| Kauf-Funnel | 02 | h3 | 465.95 | 604.62 | 420 |
| Kauf-Funnel | 02 | h4 | 218.15 | 279.92 | 420 |
| Kauf-Funnel | 03 | h1 | 140.95 | 173.41 | 420 |
| Kauf-Funnel | 03 | h2 | 232.50 | 264.41 | 420 |
| Kauf-Funnel | 03 | h3 | 419.65 | 608.53 | 420 |
| Kauf-Funnel | 03 | h4 | 220.60 | 276.50 | 420 |
| Kauf-Funnel | 04 | h1 | 141.65 | 175.70 | 420 |
| Kauf-Funnel | 04 | h2 | 231.00 | 261.74 | 419 |
| Kauf-Funnel | 04 | h3 | 214.70 | 284.46 | 420 |
| Kauf-Funnel | 04 | h4 | 219.20 | 271.25 | 420 |
| Kauf-Funnel | 05 | h1 | 143.85 | 176.43 | 420 |
| Kauf-Funnel | 05 | h2 | 232.20 | 263.45 | 419 |
| Kauf-Funnel | 05 | h3 | 210.40 | 274.96 | 420 |
| Kauf-Funnel | 05 | h4 | 220.80 | 280.13 | 420 |
| Kauf-Funnel | 06 | h1 | 144.70 | 191.56 | 420 |
| Kauf-Funnel | 06 | h2 | 229.50 | 261.11 | 420 |
| Kauf-Funnel | 06 | h3 | 212.70 | 266.09 | 420 |
| Kauf-Funnel | 06 | h4 | 218.15 | 281.17 | 420 |
| Kauf-Funnel | 07 | h1 | 145.10 | 179.04 | 420 |
| Kauf-Funnel | 07 | h2 | 230.10 | 259.83 | 419 |
| Kauf-Funnel | 07 | h3 | 214.05 | 270.31 | 420 |
| Kauf-Funnel | 07 | h4 | 220.40 | 279.34 | 420 |
| Kauf-Funnel | 08 | h1 | 146.10 | 179.53 | 420 |
| Kauf-Funnel | 08 | h2 | 230.80 | 268.07 | 420 |
| Kauf-Funnel | 08 | h3 | 213.80 | 274.00 | 420 |
| Kauf-Funnel | 08 | h4 | 218.50 | 280.03 | 420 |
| Kauf-Funnel | 09 | h1 | 147.85 | 195.82 | 420 |
| Kauf-Funnel | 09 | h2 | 229.65 | 264.10 | 420 |
| Kauf-Funnel | 09 | h3 | 217.20 | 306.64 | 420 |
| Kauf-Funnel | 09 | h4 | 219.00 | 272.27 | 420 |
| Kauf-Funnel | 10 | h1 | 147.35 | 185.83 | 420 |
| Kauf-Funnel | 10 | h2 | 232.05 | 261.00 | 420 |
| Kauf-Funnel | 10 | h3 | 216.25 | 300.81 | 420 |
| Kauf-Funnel | 10 | h4 | 219.35 | 270.82 | 420 |
| Kauf-Funnel | 11 | h1 | 147.20 | 179.77 | 420 |
| Kauf-Funnel | 11 | h2 | 231.35 | 263.34 | 420 |
| Kauf-Funnel | 11 | h3 | 213.95 | 262.01 | 420 |
| Kauf-Funnel | 11 | h4 | 218.70 | 281.11 | 420 |
| Kauf-Funnel | 12 | h1 | 147.90 | 196.75 | 420 |
| Kauf-Funnel | 12 | h2 | 232.75 | 270.47 | 420 |
| Kauf-Funnel | 12 | h3 | 214.10 | 274.63 | 420 |
| Kauf-Funnel | 12 | h4 | 219.90 | 275.06 | 405 |
| Kauf-Funnel | 13 | h1 | 148.20 | 191.46 | 420 |
| Kauf-Funnel | 13 | h2 | 232.30 | 271.76 | 405 |
| Kauf-Funnel | 13 | h3 | 214.15 | 285.48 | 420 |
| Kauf-Funnel | 13 | h4 | 220.80 | 279.88 | 405 |
| Kauf-Funnel | 14 | h1 | 146.45 | 184.83 | 420 |
| Kauf-Funnel | 14 | h2 | 230.10 | 266.20 | 420 |
| Kauf-Funnel | 14 | h3 | 215.80 | 285.02 | 405 |
| Kauf-Funnel | 14 | h4 | 219.40 | 276.78 | 405 |
| Kauf-Funnel | 15 | h1 | 144.85 | 192.23 | 420 |
| Kauf-Funnel | 15 | h2 | 229.10 | 261.89 | 420 |
| Kauf-Funnel | 15 | h3 | 213.70 | 297.54 | 405 |
| Kauf-Funnel | 15 | h4 | 221.90 | 278.31 | 420 |
| Kauf-Funnel | 16 | h1 | 145.90 | 183.88 | 420 |
| Kauf-Funnel | 16 | h2 | 229.85 | 263.31 | 390 |
| Kauf-Funnel | 16 | h3 | 213.10 | 277.14 | 405 |
| Kauf-Funnel | 16 | h4 | 219.80 | 273.34 | 405 |
| Kauf-Funnel | 17 | h1 | 145.50 | 180.72 | 405 |
| Kauf-Funnel | 17 | h2 | 229.40 | 264.28 | 405 |
| Kauf-Funnel | 17 | h3 | 211.00 | 267.34 | 405 |
| Kauf-Funnel | 17 | h4 | 219.00 | 271.90 | 405 |
| Kauf-Funnel | 18 | h1 | 143.60 | 177.08 | 405 |
| Kauf-Funnel | 18 | h2 | 228.20 | 262.58 | 405 |
| Kauf-Funnel | 18 | h3 | 211.60 | 281.98 | 405 |
| Kauf-Funnel | 18 | h4 | 218.80 | 271.98 | 405 |
| Kauf-Funnel | 19 | h1 | 144.20 | 179.08 | 405 |
| Kauf-Funnel | 19 | h2 | 227.90 | 267.42 | 405 |
| Kauf-Funnel | 19 | h3 | 211.30 | 278.22 | 405 |
| Kauf-Funnel | 19 | h4 | 219.10 | 278.74 | 405 |
| Kauf-Funnel | 20 | h1 | 142.90 | 176.49 | 420 |
| Kauf-Funnel | 20 | h2 | 229.10 | 261.17 | 404 |
| Kauf-Funnel | 20 | h3 | 210.70 | 258.04 | 405 |
| Kauf-Funnel | 20 | h4 | 218.20 | 279.46 | 420 |
| Kauf-Funnel | 21 | h1 | 144.10 | 184.26 | 405 |
| Kauf-Funnel | 21 | h2 | 227.30 | 263.36 | 405 |
| Kauf-Funnel | 21 | h3 | 209.95 | 253.42 | 420 |
| Kauf-Funnel | 21 | h4 | 218.90 | 273.73 | 420 |
| Kauf-Funnel | 22 | h1 | 143.80 | 181.54 | 405 |
| Kauf-Funnel | 22 | h2 | 230.00 | 265.60 | 405 |
| Kauf-Funnel | 22 | h3 | 214.05 | 266.76 | 420 |
| Kauf-Funnel | 22 | h4 | 219.35 | 274.81 | 420 |
| Kauf-Funnel | 23 | h1 | 142.40 | 173.32 | 405 |
| Kauf-Funnel | 23 | h2 | 231.55 | 261.81 | 420 |
| Kauf-Funnel | 23 | h3 | 210.50 | 287.53 | 420 |
| Kauf-Funnel | 23 | h4 | 219.35 | 278.31 | 420 |

## A4 Abendfenster 16-20 UTC, cachebar (ttfb_ms)

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 71.60 | 121.30 | 203.76 | 668.90 | 3815 | 0 | 0.00 |
| h2 | 259.90 | 354.60 | 386.87 | 1216.40 | 3742 | 2 | 5.34 |
| h3 | 96.10 | 279.00 | 346.86 | 678.70 | 3780 | 0 | 0.00 |
| h4 | 39.10 | 62.50 | 70.10 | 137.10 | 3780 | 0 | 0.00 |

## A4 Abendfenster 16-20 UTC, paarweiser Vergleich

Bootstrap ueber 112 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 71.60 | 259.90 | 188.30 | 262.99 | 3.63 | 186.70 | 189.90 | h1 schneller |
| h1 | h3 | 71.60 | 96.10 | 24.50 | 34.22 | 1.34 | 24.20 | 24.80 | h1 schneller |
| h1 | h4 | 71.60 | 39.10 | -32.50 | 83.12 | 1.83 | -32.80 | -32.10 | h4 schneller |
| h2 | h3 | 259.90 | 96.10 | -163.80 | 170.45 | 2.70 | -165.35 | -162.20 | h3 schneller |
| h2 | h4 | 259.90 | 39.10 | -220.80 | 564.71 | 6.65 | -222.30 | -219.15 | h4 schneller |
| h3 | h4 | 96.10 | 39.10 | -57.00 | 145.78 | 2.46 | -57.10 | -56.70 | h4 schneller |

## A4 Nachtfenster 00-04 UTC, cachebar (ttfb_ms)

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 71.60 | 130.35 | 203.66 | 701.40 | 3850 | 0 | 0.00 |
| h2 | 263.40 | 358.07 | 397.83 | 974.00 | 3884 | 0 | 0.00 |
| h3 | 99.60 | 473.63 | 642.13 | 1720.90 | 3920 | 5 | 12.76 |
| h4 | 39.70 | 61.00 | 65.98 | 82.10 | 3920 | 0 | 0.00 |

## A4 Nachtfenster 00-04 UTC, paarweiser Vergleich

Bootstrap ueber 112 Runden.

| a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|
| h1 | h2 | 71.60 | 263.40 | 191.80 | 267.88 | 3.68 | 189.90 | 193.90 | h1 schneller |
| h1 | h3 | 71.60 | 99.60 | 28.00 | 39.11 | 1.39 | 25.90 | 175.10 | h1 schneller |
| h1 | h4 | 71.60 | 39.70 | -31.90 | 80.35 | 1.80 | -32.20 | -31.50 | h4 schneller |
| h2 | h3 | 263.40 | 99.60 | -163.80 | 164.46 | 2.64 | -166.90 | -16.60 | h3 schneller |
| h2 | h4 | 263.40 | 39.70 | -223.70 | 563.48 | 6.63 | -225.80 | -221.80 | h4 schneller |
| h3 | h4 | 99.60 | 39.70 | -59.90 | 150.88 | 2.51 | -206.90 | -57.80 | h4 schneller |

## A5 Verfuegbarkeit

Soll sind 95 Runden je vollem Tag, 7 Tage im Fenster. Im Fenster wurden insgesamt 665 verschiedene Runden gesehen. Kein paarweiser Vergleich: Abschnitt 7 regelt Mediandifferenzen von Antwortzeiten, nicht Anteile.

| host_key | requests_gesamt | nicht_200 | nicht_200_prozent | runden_beobachtet | runden_soll | runden_fehlend |
|---|---|---|---|---|---|---|
| h1 | 73040 | 0 | 0.00 | 664 | 665 | 1 |
| h2 | 72820 | 32 | 0.04 | 662 | 665 | 3 |
| h3 | 73150 | 0 | 0.00 | 665 | 665 | 0 |
| h4 | 73150 | 0 | 0.00 | 665 | 665 | 0 |

## Segmente (Plan, Abschnitt 8.1)

Jede von der Drift-Erkennung gemeldete Aenderung teilt die Reihe des betroffenen Ziels. Berichtet werden das volle Fenster als Hauptwert und jedes Segment einzeln. Grenzen stehen in `config/segments.txt`.

| host_key | segment | gruppe | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k | grund |
|---|---|---|---|---|---|---|---|---|---|---|
| h1 | volles Fenster | cachebar | 71.90 | 149.71 | 206.73 | 846.10 | 23240 | 0 | 0.00 |  |
| h1 | volles Fenster | nicht cachebar | 148.10 | 187.60 | 236.52 | 1342.00 | 13280 | 1 | 0.75 |  |
| h1 | volles Fenster | Kauf-Funnel | 144.20 | 181.90 | 229.38 | 1342.00 | 9960 | 1 | 1.00 |  |
| h2 | volles Fenster | cachebar | 261.50 | 357.70 | 395.20 | 1738.40 | 23159 | 12 | 5.18 |  |
| h2 | volles Fenster | nicht cachebar | 234.90 | 271.40 | 295.67 | 1225.20 | 13235 | 1 | 0.76 |  |
| h2 | volles Fenster | Kauf-Funnel | 230.30 | 264.60 | 287.70 | 859.40 | 9926 | 0 | 0.00 |  |
| h3 | volles Fenster | cachebar | 96.30 | 400.22 | 471.93 | 1720.90 | 23275 | 11 | 4.73 |  |
| h3 | volles Fenster | nicht cachebar | 216.10 | 456.70 | 598.21 | 3009.70 | 13300 | 29 | 21.80 |  |
| h3 | volles Fenster | Kauf-Funnel | 214.40 | 457.53 | 596.83 | 3009.70 | 9975 | 21 | 21.05 |  |
| h4 | volles Fenster | cachebar | 39.40 | 61.80 | 69.50 | 227.30 | 23275 | 0 | 0.00 |  |
| h4 | volles Fenster | nicht cachebar | 227.40 | 281.40 | 287.30 | 5265.80 | 13300 | 5 | 3.76 |  |
| h4 | volles Fenster | Kauf-Funnel | 219.50 | 277.03 | 286.43 | 1251.70 | 9975 | 1 | 1.00 |  |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 39.60 | 57.84 | 63.84 | 65.70 | 245 | 0 | 0.00 |  |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 227.30 | 280.53 | 286.16 | 1329.20 | 140 | 1 | 71.43 |  |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 221.60 | 265.30 | 283.81 | 287.60 | 105 | 0 | 0.00 |  |
| h4 | ab 2026-09-29T01:35 | cachebar | 39.40 | 61.80 | 69.50 | 227.30 | 23030 | 0 | 0.00 | PHP 8.5.10 -> 8.5.11 (plesk-php85, naechtliches Paket-Update des Knotens). Zeitpunkt ist der Start des neuen lsphp-Web-Prozesses, nicht der des Paket-Upgrades (01:35:45Z) — gemessen wird der Web-Pfad |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 227.40 | 281.50 | 287.30 | 5265.80 | 13160 | 4 | 3.04 | PHP 8.5.10 -> 8.5.11 (plesk-php85, naechtliches Paket-Update des Knotens). Zeitpunkt ist der Start des neuen lsphp-Web-Prozesses, nicht der des Paket-Upgrades (01:35:45Z) — gemessen wird der Web-Pfad |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 219.40 | 277.05 | 286.43 | 1251.70 | 9870 | 1 | 1.01 | PHP 8.5.10 -> 8.5.11 (plesk-php85, naechtliches Paket-Update des Knotens). Zeitpunkt ist der Start des neuen lsphp-Web-Prozesses, nicht der des Paket-Upgrades (01:35:45Z) — gemessen wird der Web-Pfad |

## Segmente paarweiser Vergleich je Segment

Alle Ziele im Zeitraum des jeweiligen Segments, Regel wie Abschnitt 7. `segment_von` ist das Ziel, dessen Aenderung die Grenze setzt. Ein kurzes Segment hat wenige Runden und damit ein breites Intervall.

| segment_von | segment | gruppe | runden | a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 7 | h1 | h2 | 72.55 | 258.50 | 185.95 | 256.31 | 3.56 | 178.80 | 192.60 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 7 | h1 | h3 | 72.55 | 95.80 | 23.25 | 32.05 | 1.32 | 22.30 | 25.20 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 7 | h1 | h4 | 72.55 | 39.60 | -32.95 | 83.21 | 1.83 | -34.30 | -30.65 | h4 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 7 | h2 | h3 | 258.50 | 95.80 | -162.70 | 169.83 | 2.70 | -170.40 | -155.50 | h3 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 7 | h2 | h4 | 258.50 | 39.60 | -218.90 | 552.78 | 6.53 | -226.70 | -211.60 | h4 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | cachebar | 7 | h3 | h4 | 95.80 | 39.60 | -56.20 | 141.92 | 2.42 | -57.00 | -55.80 | h4 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 7 | h1 | h2 | 141.60 | 232.00 | 90.40 | 63.84 | 1.64 | 86.60 | 97.95 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 7 | h1 | h3 | 141.60 | 205.95 | 64.35 | 45.44 | 1.45 | 59.65 | 70.45 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 7 | h1 | h4 | 141.60 | 227.30 | 85.70 | 60.52 | 1.61 | 82.90 | 89.60 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 7 | h2 | h3 | 232.00 | 205.95 | -26.05 | 12.65 | 1.13 | -35.85 | -19.30 | h3 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 7 | h2 | h4 | 232.00 | 227.30 | -4.70 | 2.07 | 1.02 | -11.90 | -0.90 | gleichauf |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | nicht cachebar | 7 | h3 | h4 | 205.95 | 227.30 | 21.35 | 10.37 | 1.10 | 17.60 | 25.70 | h3 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 7 | h1 | h2 | 137.90 | 228.40 | 90.50 | 65.63 | 1.66 | 87.20 | 93.10 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 7 | h1 | h3 | 137.90 | 204.30 | 66.40 | 48.15 | 1.48 | 61.40 | 71.45 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 7 | h1 | h4 | 137.90 | 221.60 | 83.70 | 60.70 | 1.61 | 79.60 | 86.90 | h1 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 7 | h2 | h3 | 228.40 | 204.30 | -24.10 | 11.80 | 1.12 | -29.00 | -18.10 | h3 schneller |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 7 | h2 | h4 | 228.40 | 221.60 | -6.80 | 3.07 | 1.03 | -10.30 | -3.10 | gleichauf |
| h4 | 2026-09-29T00:00 bis 2026-09-29T01:35 | Kauf-Funnel | 7 | h3 | h4 | 204.30 | 221.60 | 17.30 | 8.47 | 1.08 | 12.30 | 22.20 | gleichauf |
| h4 | ab 2026-09-29T01:35 | cachebar | 658 | h1 | h2 | 71.90 | 261.60 | 189.70 | 263.84 | 3.64 | 189.00 | 190.40 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | cachebar | 658 | h1 | h3 | 71.90 | 96.30 | 24.40 | 33.94 | 1.34 | 24.30 | 24.60 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | cachebar | 658 | h1 | h4 | 71.90 | 39.40 | -32.50 | 82.49 | 1.82 | -32.60 | -32.30 | h4 schneller |
| h4 | ab 2026-09-29T01:35 | cachebar | 658 | h2 | h3 | 261.60 | 96.30 | -165.30 | 171.65 | 2.72 | -165.90 | -164.60 | h3 schneller |
| h4 | ab 2026-09-29T01:35 | cachebar | 658 | h2 | h4 | 261.60 | 39.40 | -222.20 | 563.96 | 6.64 | -222.80 | -221.40 | h4 schneller |
| h4 | ab 2026-09-29T01:35 | cachebar | 658 | h3 | h4 | 96.30 | 39.40 | -56.90 | 144.42 | 2.44 | -57.00 | -56.80 | h4 schneller |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 658 | h1 | h2 | 148.20 | 234.90 | 86.70 | 58.50 | 1.59 | 86.00 | 87.50 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 658 | h1 | h3 | 148.20 | 216.20 | 68.00 | 45.88 | 1.46 | 67.00 | 69.20 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 658 | h1 | h4 | 148.20 | 227.40 | 79.20 | 53.44 | 1.53 | 78.70 | 79.80 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 658 | h2 | h3 | 234.90 | 216.20 | -18.70 | 8.65 | 1.09 | -19.80 | -17.50 | gleichauf |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 658 | h2 | h4 | 234.90 | 227.40 | -7.50 | 3.30 | 1.03 | -8.20 | -6.80 | gleichauf |
| h4 | ab 2026-09-29T01:35 | nicht cachebar | 658 | h3 | h4 | 216.20 | 227.40 | 11.20 | 5.18 | 1.05 | 10.10 | 12.30 | gleichauf |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 658 | h1 | h2 | 144.20 | 230.30 | 86.10 | 59.71 | 1.60 | 85.30 | 86.70 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 658 | h1 | h3 | 144.20 | 214.50 | 70.30 | 48.75 | 1.49 | 69.10 | 71.55 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 658 | h1 | h4 | 144.20 | 219.40 | 75.20 | 52.15 | 1.52 | 74.70 | 75.80 | h1 schneller |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 658 | h2 | h3 | 230.30 | 214.50 | -15.80 | 7.37 | 1.07 | -16.95 | -14.40 | gleichauf |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 658 | h2 | h4 | 230.30 | 219.40 | -10.90 | 4.97 | 1.05 | -11.40 | -10.20 | gleichauf |
| h4 | ab 2026-09-29T01:35 | Kauf-Funnel | 658 | h3 | h4 | 214.50 | 219.40 | 4.90 | 2.28 | 1.02 | 3.70 | 6.00 | gleichauf |

## Drift Ereignisse im Fenster (aus config/segments.txt)

| ts_iso | host_key | grund |
|---|---|---|
| 2026-09-29T01:35:49Z | h4 | PHP 8.5.10 -> 8.5.11 (plesk-php85, naechtliches Paket-Update des Knotens). Zeitpunkt ist der Start des neuen lsphp-Web-Prozesses, nicht der des Paket-Upgrades (01:35:45Z) — gemessen wird der Web-Pfad |

## Drift taegliche Pruefungen (data/derived/drift/)

Die Pruefung laeuft einmal taeglich gegen die host-state-Referenz vom Reihenstart; die Aufloesung ist also ein Tag, nicht eine Runde. Wurde eine Abweichung als Segment erfasst und die Referenz danach nachgezogen, melden spaetere Pruefungen sie nicht mehr.

| datei | ts_iso | im_fenster | geprueft | nicht_pruefbar | befunde |
|---|---|---|---|---|---|
| 2026-09-28.json | 2026-09-28T18:25:21Z | nein | h1 h2 h3 h4 |  | keine |
| 2026-09-29.json | 2026-09-29T07:42:35Z | ja | h1 h2 h3 h4 |  | keine |
| 2026-09-30.json | 2026-09-30T06:30:57Z | ja | h1 h2 h3 h4 |  | keine |
| 2026-10-01.json | 2026-10-01T06:31:01Z | ja | h1 h2 h3 h4 |  | keine |
| 2026-10-02.json | 2026-10-02T06:31:06Z | ja | h1 h2 h3 h4 |  | keine |
| 2026-10-03.json | 2026-10-03T06:30:59Z | ja | h1 h2 h3 h4 |  | keine |
| 2026-10-04.json | 2026-10-04T06:30:59Z | ja | h1 h2 h3 h4 |  | keine |
| 2026-10-05.json | 2026-10-05T06:31:07Z | ja | h1 h2 h3 h4 |  | keine |

## Explorativ Cron-Minuten gegen uebrige (ttfb_ms)

**Explorativ, keine Kernaussage** (Nachtrag 4, fuer h3 nachtraeglich erweitert durch Nachtrag 5). Cron-Minuten: h3 Minuten 00,01; h4 Minuten 01,02,06,07,11,12,16,17,21,22,26,27,31,32,36,37,41,42,46,47,51,52,56,57. Zugeordnet wird ueber den Zeitstempel des Messblocks — collect.sh setzt ihn einmal je Ziel und Runde, ein Block dauert rund eine Minute. Ein Ergebnis ohne Unterschied schliesst einen Einfluss nicht aus, ein Unterschied belegt keine Ursache.

| ziel | gruppe | minuten | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k | grundlage |
|---|---|---|---|---|---|---|---|---|---|---|
| h3 | cachebar | cron | 95.90 | 307.79 | 355.67 | 678.70 | 770 | 0 | 0.00 | Nachtrag 5, nachtraegliche Erweiterung |
| h3 | cachebar | uebrige | 96.30 | 407.00 | 473.58 | 1720.90 | 22505 | 11 | 4.89 | Nachtrag 5, nachtraegliche Erweiterung |
| h3 | nicht cachebar | cron | 220.95 | 284.50 | 322.21 | 1192.30 | 440 | 1 | 22.73 | Nachtrag 5, nachtraegliche Erweiterung |
| h3 | nicht cachebar | uebrige | 215.90 | 460.02 | 599.04 | 3009.70 | 12860 | 28 | 21.77 | Nachtrag 5, nachtraegliche Erweiterung |
| h3 | Kauf-Funnel | cron | 216.20 | 263.74 | 301.59 | 431.60 | 330 | 0 | 0.00 | Nachtrag 5, nachtraegliche Erweiterung |
| h3 | Kauf-Funnel | uebrige | 214.30 | 460.70 | 599.00 | 3009.70 | 9645 | 21 | 21.77 | Nachtrag 5, nachtraegliche Erweiterung |
| h4 | cachebar | cron | 39.40 | 61.80 | 69.50 | 227.30 | 9275 | 0 | 0.00 | Nachtrag 4 |
| h4 | cachebar | uebrige | 39.40 | 61.70 | 69.50 | 137.10 | 14000 | 0 | 0.00 | Nachtrag 4 |
| h4 | nicht cachebar | cron | 227.00 | 281.60 | 287.30 | 1324.20 | 5300 | 2 | 3.77 | Nachtrag 4 |
| h4 | nicht cachebar | uebrige | 227.60 | 281.30 | 287.40 | 5265.80 | 8000 | 3 | 3.75 | Nachtrag 4 |
| h4 | Kauf-Funnel | cron | 219.10 | 277.63 | 286.70 | 445.40 | 3975 | 0 | 0.00 | Nachtrag 4 |
| h4 | Kauf-Funnel | uebrige | 219.75 | 276.70 | 286.30 | 1251.70 | 6000 | 1 | 1.67 | Nachtrag 4 |

## Explorativ Cron-Minuten, paarweiser Vergleich

a = Cron-Minuten, b = uebrige. Bootstrap ueber Runden wie Abschnitt 7; jede Runde liegt fuer ein Ziel ganz in einer der beiden Gruppen.

| ziel | gruppe | runden | a | b | p50_a_ms | p50_b_ms | diff_ms | rel_prozent | faktor | ki_lo_ms | ki_hi_ms | urteil |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| h3 | cachebar | 665 | cron | uebrige | 95.90 | 96.30 | 0.40 | 0.42 | 1.00 | 0.10 | 0.90 | gleichauf |
| h3 | nicht cachebar | 665 | cron | uebrige | 220.95 | 215.90 | -5.05 | 2.34 | 1.02 | -9.40 | -0.70 | gleichauf |
| h3 | Kauf-Funnel | 665 | cron | uebrige | 216.20 | 214.30 | -1.90 | 0.89 | 1.01 | -6.80 | 1.90 | gleichauf |
| h4 | cachebar | 665 | cron | uebrige | 39.40 | 39.40 | 0.00 | 0.00 | 1.00 | -0.10 | 0.20 | gleichauf |
| h4 | nicht cachebar | 665 | cron | uebrige | 227.00 | 227.60 | 0.60 | 0.26 | 1.00 | -0.10 | 1.50 | gleichauf |
| h4 | Kauf-Funnel | 665 | cron | uebrige | 219.10 | 219.75 | 0.65 | 0.30 | 1.00 | 0.00 | 1.30 | gleichauf |

## Plausibilitaetspruefung (keine Kernaussage)

p50 ueber ALLE URLs je Ziel, `ttfb_ms`, im Auswertungsfenster. Diese Groesse ist im Plan nicht vorgesehen — sie dient nur dem Abgleich mit der Wochenauswertung vom 28.09.2026.

| host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|
| h1 | 95.80 | 179.40 | 218.02 | 1342.00 | 36520 | 1 | 0.27 |
| h2 | 246.00 | 346.60 | 386.40 | 1738.40 | 36394 | 13 | 3.57 |
| h3 | 104.00 | 416.83 | 548.15 | 3009.70 | 36575 | 40 | 10.94 |
| h4 | 42.30 | 263.30 | 284.23 | 5265.80 | 36575 | 5 | 1.37 |

## Detailtabellen (keine Kernaussage)

Hier steht auch `total_ms`. Die Differenz zu `ttfb_ms` enthaelt die Uebertragung und waechst mit der Seitengroesse — sie misst damit auch Theme und Assets, nicht nur den Hoster.

| metric | url_key | host_key | p50_ms | p95_ms | p99_ms | max_ms | n | ueber_1s | ueber_1s_je_10k |
|---|---|---|---|---|---|---|---|---|---|
| ttfb_ms | admin | h1 | 157.10 | 198.80 | 256.66 | 519.20 | 3320 | 0 | 0.00 |
| ttfb_ms | admin | h2 | 247.90 | 284.60 | 304.27 | 1225.20 | 3309 | 1 | 3.02 |
| ttfb_ms | admin | h3 | 221.30 | 455.30 | 608.39 | 2577.00 | 3325 | 8 | 24.06 |
| ttfb_ms | admin | h4 | 258.50 | 283.90 | 289.45 | 5265.80 | 3325 | 4 | 12.03 |
| ttfb_ms | archive | h1 | 70.50 | 106.50 | 200.60 | 604.80 | 3320 | 0 | 0.00 |
| ttfb_ms | archive | h2 | 246.10 | 282.83 | 300.29 | 1081.40 | 3308 | 1 | 3.02 |
| ttfb_ms | archive | h3 | 95.90 | 354.76 | 461.28 | 1238.80 | 3325 | 1 | 3.01 |
| ttfb_ms | archive | h4 | 39.50 | 61.48 | 68.70 | 144.40 | 3325 | 0 | 0.00 |
| ttfb_ms | cart | h1 | 150.90 | 189.11 | 234.51 | 1342.00 | 3320 | 1 | 3.01 |
| ttfb_ms | cart | h2 | 228.40 | 262.56 | 283.60 | 746.10 | 3308 | 0 | 0.00 |
| ttfb_ms | cart | h3 | 223.70 | 463.40 | 598.88 | 3009.70 | 3325 | 6 | 18.05 |
| ttfb_ms | cart | h4 | 238.40 | 285.20 | 289.28 | 445.40 | 3325 | 0 | 0.00 |
| ttfb_ms | checkout | h1 | 141.20 | 177.40 | 210.46 | 941.20 | 3320 | 0 | 0.00 |
| ttfb_ms | checkout | h2 | 229.90 | 264.86 | 299.14 | 820.70 | 3309 | 0 | 0.00 |
| ttfb_ms | checkout | h3 | 210.30 | 452.28 | 579.83 | 2072.90 | 3325 | 7 | 21.05 |
| ttfb_ms | checkout | h4 | 203.40 | 234.40 | 252.78 | 263.40 | 3325 | 0 | 0.00 |
| ttfb_ms | feed | h1 | 105.70 | 140.51 | 225.40 | 696.20 | 3320 | 0 | 0.00 |
| ttfb_ms | feed | h2 | 187.60 | 224.06 | 239.00 | 1738.40 | 3309 | 4 | 12.09 |
| ttfb_ms | feed | h3 | 95.80 | 333.58 | 454.15 | 473.60 | 3325 | 0 | 0.00 |
| ttfb_ms | feed | h4 | 39.30 | 48.28 | 67.88 | 108.60 | 3325 | 0 | 0.00 |
| ttfb_ms | home | h1 | 75.75 | 196.20 | 237.69 | 691.00 | 3320 | 0 | 0.00 |
| ttfb_ms | home | h2 | 345.70 | 393.75 | 445.28 | 1216.40 | 3306 | 2 | 6.05 |
| ttfb_ms | home | h3 | 95.70 | 373.84 | 457.65 | 607.10 | 3325 | 0 | 0.00 |
| ttfb_ms | home | h4 | 40.80 | 67.80 | 74.60 | 137.10 | 3325 | 0 | 0.00 |
| ttfb_ms | my_account | h1 | 140.40 | 178.12 | 241.06 | 444.20 | 3320 | 0 | 0.00 |
| ttfb_ms | my_account | h2 | 232.00 | 266.20 | 283.44 | 859.40 | 3309 | 0 | 0.00 |
| ttfb_ms | my_account | h3 | 208.10 | 457.76 | 604.04 | 2439.90 | 3325 | 8 | 24.06 |
| ttfb_ms | my_account | h4 | 218.70 | 230.86 | 268.30 | 1251.70 | 3325 | 1 | 3.01 |
| ttfb_ms | product | h1 | 69.90 | 88.10 | 120.84 | 656.20 | 3320 | 0 | 0.00 |
| ttfb_ms | product | h2 | 249.00 | 287.20 | 330.88 | 1053.00 | 3308 | 1 | 3.02 |
| ttfb_ms | product | h3 | 95.80 | 364.86 | 457.38 | 507.30 | 3325 | 0 | 0.00 |
| ttfb_ms | product | h4 | 38.90 | 44.90 | 49.20 | 91.30 | 3325 | 0 | 0.00 |
| ttfb_ms | product_cat | h1 | 69.90 | 86.10 | 117.68 | 684.30 | 3320 | 0 | 0.00 |
| ttfb_ms | product_cat | h2 | 284.20 | 324.76 | 368.04 | 1313.00 | 3310 | 1 | 3.02 |
| ttfb_ms | product_cat | h3 | 95.80 | 347.94 | 456.86 | 1254.10 | 3325 | 1 | 3.01 |
| ttfb_ms | product_cat | h4 | 39.10 | 44.90 | 49.05 | 227.30 | 3325 | 0 | 0.00 |
| ttfb_ms | shop | h1 | 70.20 | 88.20 | 149.41 | 846.10 | 3320 | 0 | 0.00 |
| ttfb_ms | shop | h2 | 279.20 | 319.80 | 351.47 | 1305.40 | 3308 | 1 | 3.02 |
| ttfb_ms | shop | h3 | 274.00 | 527.60 | 655.43 | 1720.90 | 3325 | 9 | 27.07 |
| ttfb_ms | shop | h4 | 39.00 | 44.88 | 60.27 | 83.90 | 3325 | 0 | 0.00 |
| ttfb_ms | single | h1 | 70.80 | 125.50 | 213.38 | 701.40 | 3320 | 0 | 0.00 |
| ttfb_ms | single | h2 | 238.70 | 276.65 | 304.56 | 1302.00 | 3310 | 2 | 6.04 |
| ttfb_ms | single | h3 | 95.90 | 370.16 | 453.60 | 476.10 | 3325 | 0 | 0.00 |
| ttfb_ms | single | h4 | 39.80 | 64.80 | 71.38 | 88.50 | 3325 | 0 | 0.00 |
| total_ms | admin | h1 | 196.80 | 239.42 | 306.50 | 599.80 | 3320 | 0 | 0.00 |
| total_ms | admin | h2 | 291.60 | 328.76 | 353.70 | 1268.20 | 3309 | 1 | 3.02 |
| total_ms | admin | h3 | 296.60 | 800.46 | 973.24 | 2664.20 | 3325 | 26 | 78.20 |
| total_ms | admin | h4 | 275.80 | 301.48 | 306.80 | 5283.20 | 3325 | 4 | 12.03 |
| total_ms | archive | h1 | 97.30 | 136.41 | 225.26 | 634.60 | 3320 | 0 | 0.00 |
| total_ms | archive | h2 | 274.90 | 311.76 | 330.37 | 1110.40 | 3308 | 1 | 3.02 |
| total_ms | archive | h3 | 137.00 | 523.92 | 683.46 | 2230.60 | 3325 | 2 | 6.02 |
| total_ms | archive | h4 | 56.60 | 78.60 | 85.95 | 161.90 | 3325 | 0 | 0.00 |
| total_ms | cart | h1 | 190.10 | 228.50 | 278.99 | 1382.10 | 3320 | 1 | 3.01 |
| total_ms | cart | h2 | 285.00 | 319.66 | 349.99 | 812.20 | 3308 | 0 | 0.00 |
| total_ms | cart | h3 | 286.50 | 790.16 | 944.94 | 3088.50 | 3325 | 13 | 39.10 |
| total_ms | cart | h4 | 255.40 | 302.10 | 306.10 | 462.50 | 3325 | 0 | 0.00 |
| total_ms | checkout | h1 | 175.80 | 212.90 | 248.22 | 975.90 | 3320 | 0 | 0.00 |
| total_ms | checkout | h2 | 261.20 | 296.76 | 333.53 | 850.20 | 3309 | 0 | 0.00 |
| total_ms | checkout | h3 | 263.10 | 746.92 | 866.86 | 2151.20 | 3325 | 12 | 36.09 |
| total_ms | checkout | h4 | 217.90 | 248.64 | 268.05 | 280.30 | 3325 | 0 | 0.00 |
| total_ms | feed | h1 | 139.40 | 173.21 | 262.20 | 727.50 | 3320 | 0 | 0.00 |
| total_ms | feed | h2 | 311.20 | 349.46 | 379.29 | 1934.80 | 3309 | 4 | 12.09 |
| total_ms | feed | h3 | 137.20 | 510.00 | 673.56 | 1014.30 | 3325 | 1 | 3.01 |
| total_ms | feed | h4 | 56.40 | 65.30 | 85.35 | 125.80 | 3325 | 0 | 0.00 |
| total_ms | home | h1 | 114.40 | 235.20 | 276.05 | 735.80 | 3320 | 0 | 0.00 |
| total_ms | home | h2 | 404.90 | 456.28 | 506.96 | 1273.20 | 3306 | 2 | 6.05 |
| total_ms | home | h3 | 156.90 | 639.58 | 792.96 | 2115.80 | 3325 | 1 | 3.01 |
| total_ms | home | h4 | 63.60 | 90.68 | 97.30 | 159.70 | 3325 | 0 | 0.00 |
| total_ms | my_account | h1 | 166.50 | 205.80 | 271.76 | 469.80 | 3320 | 0 | 0.00 |
| total_ms | my_account | h2 | 260.60 | 294.96 | 314.44 | 887.70 | 3309 | 0 | 0.00 |
| total_ms | my_account | h3 | 250.50 | 728.00 | 829.19 | 2521.40 | 3325 | 12 | 36.09 |
| total_ms | my_account | h4 | 229.90 | 242.08 | 279.58 | 1268.90 | 3325 | 1 | 3.01 |
| total_ms | product | h1 | 97.20 | 120.10 | 159.26 | 687.80 | 3320 | 0 | 0.00 |
| total_ms | product | h2 | 291.80 | 330.00 | 374.09 | 1096.10 | 3308 | 1 | 3.02 |
| total_ms | product | h3 | 137.80 | 538.76 | 680.60 | 1472.30 | 3325 | 1 | 3.01 |
| total_ms | product | h4 | 56.00 | 62.00 | 66.40 | 107.90 | 3325 | 0 | 0.00 |
| total_ms | product_cat | h1 | 101.30 | 121.40 | 153.00 | 720.20 | 3320 | 0 | 0.00 |
| total_ms | product_cat | h2 | 330.60 | 371.85 | 418.81 | 1370.20 | 3310 | 2 | 6.04 |
| total_ms | product_cat | h3 | 154.50 | 548.44 | 751.81 | 2635.20 | 3325 | 2 | 6.02 |
| total_ms | product_cat | h4 | 60.10 | 67.18 | 71.48 | 249.50 | 3325 | 0 | 0.00 |
| total_ms | shop | h1 | 101.60 | 124.61 | 184.68 | 881.50 | 3320 | 0 | 0.00 |
| total_ms | shop | h2 | 325.50 | 366.99 | 400.89 | 1363.50 | 3308 | 1 | 3.02 |
| total_ms | shop | h3 | 328.70 | 809.96 | 985.41 | 1878.90 | 3325 | 26 | 78.20 |
| total_ms | shop | h4 | 59.30 | 66.80 | 80.43 | 106.30 | 3325 | 0 | 0.00 |
| total_ms | single | h1 | 94.60 | 151.21 | 236.65 | 726.80 | 3320 | 0 | 0.00 |
| total_ms | single | h2 | 267.35 | 305.80 | 335.81 | 1330.50 | 3310 | 2 | 6.04 |
| total_ms | single | h3 | 136.60 | 545.24 | 676.73 | 1557.60 | 3325 | 1 | 3.01 |
| total_ms | single | h4 | 56.80 | 81.80 | 88.25 | 105.40 | 3325 | 0 | 0.00 |

## Erzeugte CSV-Dateien

- `00-filter.csv`
- `a1-cachebar.csv`
- `a1-cachebar-vergleich.csv`
- `a2-nicht-cachebar.csv`
- `a2-nicht-cachebar-vergleich.csv`
- `a2-kauf-funnel.csv`
- `a2-kauf-funnel-vergleich.csv`
- `a3-stabilitaet-cachebar.csv`
- `a3-stabilitaet-nicht-cachebar.csv`
- `a3-stabilitaet-kauf-funnel.csv`
- `a3-h3-wartungsfenster.csv`
- `a4-stundenprofil.csv`
- `a4-abend.csv`
- `a4-abend-vergleich.csv`
- `a4-nacht.csv`
- `a4-nacht-vergleich.csv`
- `a5-verfuegbarkeit.csv`
- `08-segmente.csv`
- `08-segmente-vergleich.csv`
- `10-drift-ereignisse.csv`
- `10-drift-pruefungen.csv`
- `11-cron-minuten.csv`
- `11-cron-minuten-vergleich.csv`
- `07-plausibilitaet.csv`
- `09-detail-je-url.csv`

