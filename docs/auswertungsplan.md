<!--
Geschwaerzte Fassung des Auswertungsplans fuer die Veroeffentlichung.
Erstellt am 2026-12-14 aus der Fassung mit Nachtrag 5 (2026-10-06).
Geschwaerzt sind ausschliesslich Angaben, die einen der drei anderen
Anbieter erkennbar machen (Name, Tarif, Preis, Quelle, Panel-Bezeichnungen,
Tarifausstattung), sowie eine PHP-Einstellung des eigenen Standards. Jede
Schwaerzung ist als [geschwärzt: …] markiert. Alles andere ist woertlich.
Zum Abgleich mit den per OpenTimestamps verankerten Originalen siehe
docs/timestamps/README.md.
-->

# Auswertungsplan wp-hosting-benchmark

Status: **Freigegeben am 2026-09-28.** Ab hier keine Bearbeitung mehr —
Aenderungen nur als datierter Nachtrag am Ende des Dokuments (Abschnitt 12).

Festgelegt am: 2026-09-28, vor Vorliegen der Ergebnisse der woo-Phase. Die
woo-Reihe startete am 2026-09-28 18:25:46 UTC; das Auswertungsfenster beginnt
am 2026-09-29 00:00 UTC (Abschnitt 2).

## 1. Zweck und Einschraenkung

Dieses Dokument legt fest, welche Kennzahlen, Schnitte und Vergleiche in die
Veroeffentlichung eingehen — bevor die Ergebnisse der woo-Phase vorliegen.
Damit ist ausgeschlossen, dass guenstige Zahlen nachtraeglich ausgewaehlt
werden.

**Einschraenkung, offen benannt:** Die blog-Phase (21.-27.09.2026) war zum
Zeitpunkt der Festlegung bereits abgeschlossen und ausgewertet. Fuer die
blog-Phase ist dieser Plan daher keine Praeregistrierung, sondern eine
nachtraegliche Festlegung derselben Methode. Praeregistriert ist die
woo-Phase (29.09.-05.10.2026).

## 2. Datengrundlage

| Phase | Auswertungsfenster (UTC) | URLs | Taktung |
|---|---|---|---|
| blog | 2026-09-21 00:00 bis 2026-09-27 23:59 | 5 | alle 15 min |
| woo  | 2026-09-29 00:00 bis 2026-10-05 23:59 | 11 | alle 15 min |

Je Runde, Ziel und URL werden 5 Requests gemessen. Messstation: dedizierte
VM (AlmaLinux 10, Hetzner, Deutschland), kein Teilnehmer-Netz.

Teiltage vor und nach dem Fenster (Anschnitt am Starttag, Nachlauf nach dem
Ende) gehen nicht in die Auswertung ein.

### Ziele

| Kuerzel | Anbieter | Tarif | Preis (Verlaengerung) | Preis erhoben am |
|---|---|---|---|---|
| h1 | [geschwärzt: Anbieter] | noch einzutragen | noch einzutragen | noch einzutragen |
| h2 | [geschwärzt: Anbieter] | [geschwärzt: Tarif] | noch einzutragen | noch einzutragen |
| h3 | [geschwärzt: Anbieter] | [geschwärzt: Tarif] | noch einzutragen | noch einzutragen |
| h4 | turbopress | WP BiTurbo | 19,90 EUR (brutto) | noch einzutragen |

Preise werden als Verlaengerungspreis angegeben, nicht als Aktionspreis
(siehe Abschnitt 9).

**Zu den offenen Feldern.** Tarifnamen, Verlaengerungspreise und Erhebungsdaten
fuer h1-h3 sowie das Erhebungsdatum fuer h4 lagen bei der Freigabe nicht vor.
Sie werden als datierter Nachtrag ergaenzt (Abschnitt 12), nicht durch
Bearbeiten dieser Tabelle. Sie beruehren keine Mess- oder
Auswertungsentscheidung: der praeregistrierte Teil dieses Plans — Kennzahlen,
Gruppen, Hauptaussagen, Schwelle, Filter — ist davon unabhaengig und
vollstaendig. Geschaetzt wird nichts.

## 3. Filter und Ausschluesse

Angewandt in dieser Reihenfolge, jeweils mit Zaehlung der entfernten Zeilen
im Manifest:

1. Zeilen ausserhalb des Auswertungsfensters.
2. Zeilen mit `commit` auf `-dirty` oder `nocommit`.
3. Runs aus `config/excluded-runs.txt`. Jeder Eintrag braucht eine
   Begruendung mit belegtem Vorfall. Stand bei Festlegung: leer.
4. Zeilen mit `http_status != 200` gehen nicht in die Zeitkennzahlen ein,
   werden aber als eigene Kennzahl berichtet (Abschnitt 4.3).

**Keine Ausreisserentfernung.** Langsame, aber erfolgreiche Requests bleiben
in den Daten. Sie sind Teil dessen, was ein Besucher erlebt.

## 4. Kennzahlen

### 4.1 Primaere Messgroesse

`ttfb_ms` (Time to First Byte). Sie bildet die Serververarbeitung ab und ist
von der Seitengroesse weitgehend unabhaengig.

`total_ms` erscheint **ausschliesslich in den Detailtabellen**, nie in einer
Kernaussage. Die Differenz zu `ttfb_ms` enthaelt die Uebertragung und waechst
mit der Seitengroesse; sie misst damit auch das Theme und die Zahl der
Assets, nicht nur den Hoster. Saemtliche Aussagen in Abschnitt 6 beruhen auf
`ttfb_ms`.

### 4.2 Lage und Streuung

- p50, p95, p99, Maximum, n
- Anzahl Requests ueber 1000 ms, absolut und je 10.000 Requests

Kein arithmetisches Mittel, keine Standardabweichung (Invariante 2 in
CLAUDE.md). Die Perzentile werden ueber alle einzelnen Requests im Fenster
berechnet, mit der in `report.py` dokumentierten Methode.

### 4.3 Verfuegbarkeit

- Anteil Requests mit `http_status != 200`, je Ziel und Phase
- Anzahl fehlender Runden je Ziel (Soll: 96 je voller Tag)

## 5. URL-Gruppen

Die Gruppierung folgt der Anwendung, nicht dem Hoster: Eine URL ist
**cachebar**, wenn ein Seitencache sie ohne Sitzungsbezug ausliefern darf.
Ob ein Ziel tatsaechlich einen Seitencache hat, ist ein Ergebnis und kein
Kriterium der Gruppe. (h2 hat im Auslieferungszustand keinen Seitencache.)

| Phase | cachebar | nicht cachebar |
|---|---|---|
| blog | home, single, archive, feed | admin |
| woo  | home, single, archive, feed, shop, product, product_cat | cart, checkout, my_account, admin |

`cart`, `checkout` und `my_account` bilden zusammen den **Kauf-Funnel**.

## 6. Hauptaussagen

Vorab festgelegt. Nur diese Vergleiche gehen als Kernaussagen in den Artikel.

| Nr. | Aussage | Grundlage |
|---|---|---|
| A1 | Auslieferung cachebarer Seiten | ttfb p50 je Ziel, Gruppe cachebar, je Phase |
| A2 | Kauf-Funnel und eingeloggter Bereich | ttfb p50 je Ziel, Gruppe nicht cachebar, woo-Phase |
| A3 | Stabilitaet | p95, p99, Maximum, Anzahl > 1 s je Ziel und Phase |
| A4 | Tageszeitverhalten | ttfb p50 und p95 je Stunde, Abend- gegen Nachtfenster |
| A5 | Verfuegbarkeit | Abschnitt 4.3 |

Alle Kernaussagen beruhen auf `ttfb_ms` (Abschnitt 4.1). `total_ms` gehoert in
die Detailtabellen und begruendet keine Kernaussage.

Alle weiteren Auswertungen (einzelne URLs, einzelne Tage) werden als
Detailtabellen veroeffentlicht, aber nicht als eigene Kernaussage formuliert.

### Zeitfenster fuer A4 (festgelegt; in UTC, entspricht MESZ minus 2 Stunden)

- Abendfenster: 16:00-20:00 UTC (18-22 Uhr MESZ)
- Nachtfenster: 00:00-04:00 UTC (02-06 Uhr MESZ)

## 7. Wann ein Unterschied als Unterschied gilt

Ein Ziel gilt nur dann als schneller als ein anderes, wenn **beide**
Bedingungen erfuellt sind:

1. Die relative Differenz der Mediane betraegt mindestens 10 %.
2. Das 95-%-Konfidenzintervall der Mediandifferenz schliesst 0 aus.

Sonst lautet die Formulierung „gleichauf".

Das Konfidenzintervall wird per Bootstrap ueber **Runden** bestimmt, nicht
ueber einzelne Requests: Die 5 Requests einer Runde sind nicht unabhaengig
(gleicher Zeitpunkt, gleiche Last). Ein Bootstrap ueber Einzelrequests wuerde
die Unsicherheit unterschaetzen. 10.000 Wiederholungen, fester Seed,
dokumentiert in `report.py`.

Differenzen werden immer als absolute Millisekunden **und** als Faktor
angegeben.

## 8. Regime-Wechsel und Sonderfaelle

### 8.1 Drift waehrend der Messung

Jede von der Drift-Erkennung gemeldete Aenderung am Auslieferungszustand
(Core, PHP, Locale, Plugin-Version, kritische LSCWP-Optionen) teilt die Reihe
des betroffenen Ziels in Segmente. Berichtet werden:

- das volle Fenster (Hauptwert)
- jedes Segment einzeln, mit dem gemessenen Effekt

Bekannt fuer die blog-Phase: h4, Imunify-Security-Plugin ab 2026-09-24
04:17 UTC (automatisch durch Imunify360 ausgerollt). Segmente 21.-23.09.
und 24.-27.09.

### 8.2 Wartungsfenster

Regelmaessige, vom Hoster verursachte Langsamkeit wird nicht entfernt. Sie
ist Teil des Produkts.

Bekannt: h3 zeigt in der blog-Phase zwischen 02:00 und 03:00 UTC ein
wiederkehrendes Muster. Fuer beide Phasen werden die Stabilitaetswerte (A3)
fuer h3 **mit und ohne** dieses Fenster ausgewiesen. Der Hauptwert ist der
mit Fenster.

### 8.3 Konfigurationsunterschiede, die nicht auf den Hoster zurueckgehen

| Ziel | Punkt | Herkunft |
|---|---|---|
| h1, h2 | WP-Cron abgeschaltet | durch den Testaufbau (`harden_config`), Abweichung vom Auslieferungszustand zugunsten der Wettbewerber |
| h3 | WP-Cron aktiv | von [geschwärzt: Anbieter] erzwungen, `wp-config.php` nicht beschreibbar |
| h4 | WP-Cron abgeschaltet | turbopress-Auslieferungszustand |

Diese Tabelle erscheint im Artikel.

## 9. Preis

- Verlaengerungspreis pro Monat, nicht Aktionspreis.
- **Brutto**, einheitlich fuer alle vier. Begruendung: der Vergleich richtet
  sich an Betreiber kleiner Shops und Websites, von denen viele nicht
  vorsteuerabzugsberechtigt sind; brutto ist der Betrag, den sie tatsaechlich
  zahlen. Der Steuersatz wird genannt.
- Erhebungsdatum je Anbieter.
- Einrichtungsgebuehren werden getrennt genannt.

**Kein zusammengesetzter Score** (etwa „Millisekunden pro Euro" oder eine
Gesamtnote). Jede Gewichtung waere willkuerlich. Preis und Messwerte stehen
nebeneinander, die Abwaegung trifft der Leser.

## 10. Kontextdaten

Diese Angaben erklaeren Messwerte, sie sind selbst keine Leistungsaussage:

- CPU-Modell, sichtbare vCPUs, Virtualisierung, openssl-sha256-Durchsatz je
  **gemessener Instanz**
- PHP-Version (Web), Webserver, Objektcache, Seitencache
- Sicherheitsschichten, soweit erkennbar
- Konfigurationsvergleich (OPcache, realpath, Limits)

Formulierungsregeln:

- „Die gemessene Instanz lief auf CPU X", nicht „Anbieter X nutzt CPU X".
- Wo ein Wert nicht ermittelbar war (h2: CPU, Worker-Modell), steht
  „nicht ermittelbar" — keine Schaetzung.
- Bei Sicherheitsschichten: „bei h4 aktiv, bei den anderen von aussen nicht
  erkennbar", nicht „die anderen haben keine". Root-Zugriff bestand nur auf h4.

## 11. Offenlegung

Im Artikel, nicht in einer Fussnote:

- Der Test wurde von turbopress durchgefuehrt, turbopress ist Teilnehmer.
- Waehrend der Vorbereitung wurden im turbopress-Standard vier
  Konfigurationen korrigiert und auf dem Messknoten ausgerollt, mit Datum:
  [geschwärzt: PHP-Einstellung] (2026-09-20), `cache-rest=0` (2026-09-20, in der
  Provisionierung verankert), `post_max_size`/`upload_max_filesize` 512M,
  `extMaxIdleTime` 300 s. Gemessen wurde der korrigierte Zustand.
- Imunify360 Proactive Defense ist auf h4 aktiv. Gemessener Aufwand: 23 ms
  von 173 ms auf `/my-account/`, 58 ms von 398 ms auf der ungecachten
  Startseite (Messung 2026-09-20, Extension entladen gegen geladen,
  symmetrischer Kontrollarm).
- Alle Ziele wurden als regulaere Kundenkonten gebucht bzw. als Trial auf
  Liveservern betrieben.

Nicht im Artikel, bis zur oeffentlichen Offenlegung durch den Hersteller:
Details zum Caching-Defekt der WooCommerce-Store-API. Zulaessig ist nur der
Hinweis, dass ein Caching-Defekt im eigenen Standard gefunden und behoben
wurde.

## 12. Reproduzierbarkeit und Aenderungen am Plan

- Jede Zahl im Artikel wird von `report.py` aus `data/raw/` erzeugt. Der
  Artikel nennt den Commit (bzw. ein Tag), mit dem die Zahlen erzeugt wurden.
- Die Zuordnung h1-h4 zu den Anbietern kommt mit der Veroeffentlichung ins
  Repo.
- Aenderungen an diesem Plan nach dem Commit nur als datierter Nachtrag am
  Ende dieses Dokuments, mit Begruendung. Der urspruengliche Text bleibt
  unveraendert.

## Nachtraege

### 2026-09-28 — Tarife und Preise (Abschnitt 2 und 9)

Bei der Freigabe standen die Tarif- und Preisangaben fuer h1-h3 noch aus. Sie
werden hier nachgetragen, die Tabelle in Abschnitt 2 bleibt unveraendert.
Erhebungsdatum aller Werte: **2026-09-28**, jeweils von der Preisseite des
Anbieters.

Alle Angaben als **Verlaengerungspreis pro Monat in Euro brutto**, also der
Betrag nach Ablauf jeder Einfuehrungsaktion, einschliesslich 19 % Umsatzsteuer.

| Kuerzel | Anbieter | Tarif | Verlaengerung brutto | Listenpreis lt. Anbieter | Einrichtung |
|---|---|---|---|---|---|
| h1 | [geschwärzt: Anbieter] | [geschwärzt: Tarif] | [geschwärzt: Preis] | [geschwärzt: Preisangabe] | [geschwärzt: Einrichtung] |
| h2 | [geschwärzt: Anbieter] | [geschwärzt: Tarif] | [geschwärzt: Preis] | [geschwärzt: Preisangabe] | [geschwärzt: Einrichtung] |
| h3 | [geschwärzt: Anbieter] | [geschwärzt: Tarif] | [geschwärzt: Preis] | [geschwärzt: Preisangabe] | [geschwärzt: Einrichtung] |
| h4 | turbopress | WP BiTurbo | **19,90 EUR** | 19,90 EUR, „alle Preise inkl. 19% MwSt." | keine genannt |

Quellen: [geschwärzt: drei Preisseiten der Anbieter],
`panel.turbopress.de/store/wordpress-hosting`.

**Aktionspreise, die NICHT verwendet wurden.** Abschnitt 9 verlangt den
Verlaengerungspreis. Zum Erhebungszeitpunkt warben drei der vier Anbieter mit
einem niedrigeren Einstieg:

- h1: [geschwärzt: Aktion und Preise]
- h2: [geschwärzt: Aktion und Preise]
- h3: [geschwärzt: Aktion und Preise]
- turbopress: keine Aktion, 19,90 EUR ist der regulaere Preis.

**Zwei Einschraenkungen, die in den Artikel gehoeren.**

1. [geschwärzt: Einschraenkung zum Tarif von h2]
2. *Der Leistungsumfang ist nicht deckungsgleich.* [geschwärzt: Inklusivleistungen
   je Ziel] Ein reiner Preisvergleich
   Zahl gegen Zahl waere dadurch schief. Abschnitt 9 bleibt unberuehrt: es wird
   weiterhin kein zusammengesetzter Score gebildet, Preis und Messwerte stehen
   nebeneinander, und diese Ungleichheit wird beim Preis genannt.

Keine Aenderung an Kennzahlen, Gruppen, Hauptaussagen, Schwelle oder Filtern.

### 2026-09-28 — Nachtrag 2: Nenner der 10-%-Schwelle (Abschnitt 7)

Abschnitt 7 verlangt eine relative Differenz der Mediane von mindestens 10 %,
laesst aber offen, worauf sie sich bezieht. Das wird hiermit festgelegt:

> Ein Ziel gilt als schneller, wenn der **Faktor** (Median des langsameren
> geteilt durch Median des schnelleren) mindestens **1,10** betraegt UND das
> 95-%-Konfidenzintervall der Mediandifferenz die 0 ausschliesst.

Begruendung: gleiche Einheit wie die ohnehin berichteten Faktoren. Rechnerisch
entspricht das einer relativen Differenz von 10 % bezogen auf den **kleineren**
der beiden Mediane.

**Offenlegung.** Diese Festlegung erfolgt nach Kenntnis der blog-Ergebnisse und
vor der Auswertung der woo-Phase. Das ist der Grund, warum sie hier als
datierter Nachtrag steht und nicht im Plantext: wer die Reihenfolge pruefen
will, soll sie sehen.

Die blog-Einstufungen aendern sich dadurch nicht. Nachgerechnet wurden alle 24
paarweisen Vergleiche der blog-Phase (A1, A2, A4 Abend, A4 Nacht): **null**
Urteilsaenderungen. Der knappste Fall ist A2 h3 gegen h4 mit Faktor 1,095
beziehungsweise 8,66 % — "gleichauf" unter beiden Lesarten.

### 2026-09-28 — Nachtrag 3: Soll-Rundenzahl (Abschnitt 4.3)

Abschnitt 4.3 nennt als Soll 96 Runden je vollem Tag (24 h geteilt durch
15 min). Das ist falsch. Der Timer laeuft mit `OnUnitActiveSec=15min`, der
Abstand zaehlt also ab dem ENDE des vorigen Laufs; die Laufzeit einer Runde
summiert sich ueber den Tag auf. Tatsaechlich entstehen systematisch **95**
Runden je Tag.

Belegt an der blog-Woche: an jedem der sieben Tage exakt 95 Runden, ohne
Ausnahme. Das betrifft alle vier Ziele gleichermassen und ist eine Eigenschaft
der Messstation, kein Ausfall eines Hosters.

Soll fuer die Verfuegbarkeit (Abschnitt 4.3) ist damit **95 je Tag**. Die
bisherige Angabe hatte in der blog-Auswertung sieben "fehlende" Runden je Ziel
ausgewiesen, die es nie gegeben hat; nach der Korrektur sind es null.

Die Taktung wird waehrend der woo-Reihe **nicht** umgestellt — eine Aenderung
mitten in der laufenden Messung waere ein Regime-Wechsel im Sinne von
Abschnitt 8.1 und schwerer zu vertreten als die krumme Zahl.

### 2026-09-28 — Nachtrag 4: WP-Cron je Ziel, Korrektur zu Abschnitt 8.3

#### Korrektur: WP-Cron auf h3 war nicht erzwungen

Abschnitt 8.3 fuehrt h3 mit "WP-Cron aktiv — von [geschwärzt: Anbieter] erzwungen,
`wp-config.php` nicht beschreibbar". **Der zweite Teil ist falsch.** Die Datei
ist fuer uns tatsaechlich nicht schreibbar, aber sie wird aus den
Panel-Einstellungen erzeugt, und WP-Cron ist dort ein Schalter. Aktiv war der
Standard des Anbieters, keine Zwangslage.

Belegt am **2026-09-28 um 19:54:18 UTC**: nach dem Umlegen beider Schalter im
Panel des Anbieters ([geschwärzt: Bezeichnung der Schalter])
stand in Zeile 30 `define('DISABLE_WP_CRON', true);` — waehrend die Datei
weiterhin schreibgeschuetzt blieb. Der urspruengliche Fehlschluss kam daher,
dass aus "read-only" auf "nicht aenderbar" geschlossen wurde, ohne nach einer
Bedienung ausserhalb der Datei zu suchen.

Fuer die Phasen bedeutet das:

- **blog-Phase (21.-27.09.):** h3 lief mit besuchergesteuertem WP-Cron, dem
  Standard des Anbieters. Daran aendert sich nichts, die Daten bleiben wie sie sind.
- **woo-Phase (ab 29.09. 00:00 UTC):** h3 wurde am 28.09. um 19:54:18 UTC und
  damit **vor** Beginn des Auswertungsfensters umgestellt, identisch zu h1 und
  h2. Ab dem Fensterbeginn ist der besuchergesteuerte WP-Cron auf allen vier
  Zielen abgeschaltet.

#### Cron-Zustand je Ziel in der woo-Phase

| Ziel | Besucher-Cron | Zeitgesteuerter Cron | Beleg |
|---|---|---|---|
| h1 | aus (`harden_config`) | **keiner** | 18 ueberfaellige Ereignisse, aeltester Rueckstand 150 min |
| h2 | aus (`harden_config`) | **keiner** | 18 ueberfaellige Ereignisse, aeltester Rueckstand 145 min |
| h3 | aus (Panel, ab 19:54:18 UTC) | **keiner** | 6 ueberfaellige Ereignisse, Rueckstand 32 min bei 39 min seit der Umstellung — der Stau setzt genau dort ein |
| h4 | aus (Auslieferungszustand) | **System-Cron alle 5 Minuten** | Plesk-geplante Aufgabe, Minuten 1,6,11,…,56 jeder Stunde, 288 Laeufe am Tag |

Erhoben am 2026-09-28 gegen 20:33 UTC.

**Wie der Beleg zustande kommt.** Auf h1 und h2 [geschwärzt: Ausstattungsmerkmal],
und in die Panels der Wettbewerber haben wir keinen Zugang.
Ob dort serverseitig ein Cron laeuft, ist deshalb nur an der Wirkung zu
erkennen: laeuft keiner, stauen sich faellige `wp_cron`-Ereignisse auf. Genau
das ist der Fall. Bei h4 ist der Rueckstand dauerhaft unter fuenf Minuten, was
zum Intervall passt.

**Einordnung.** Auf **keinem** der vier Ziele loesen Besucher-Requests noch
einen Cron-Lauf aus. Nur h4 hat zusaetzlich zeitgesteuerte Hintergrundlast, und
die faellt gelegentlich mit einer Messrunde zusammen. Wenn das die Messung
beeinflusst, dann **zu Lasten von h4**.

**Fuer den Artikel festzuhalten:** Im Auslieferungszustand laufen h1, h2 und h3
mit besuchergesteuertem WP-Cron. Dass der Testaufbau ihn abschaltet, beguenstigt
die Wettbewerber — sie messen ohne eine Hintergrundlast, die ein echter Kunde
haette. Bei h4 aendert der Testaufbau nichts.

#### Explorative Zusatzauswertung: faellt h4s Cron in die Messung?

**Ausdruecklich keine Kernaussage.** Sie wird berichtet, weil die Frage sich
aus der Tabelle oben aufdraengt, und nicht, weil sie eine der Aussagen A1-A5
stuetzt oder schwaecht.

Verglichen werden h4-Requests danach, ob ihr Zeitstempel in eine **Cron-Minute**
faellt — die Minuten 1, 6, 11, 16, 21, 26, 31, 36, 41, 46, 51, 56 sowie jeweils
die Folgeminute, weil ein Cron-Lauf ueber die Minutengrenze reichen kann — gegen
alle uebrigen h4-Requests. Berichtet werden p50 und p95 beider Gruppen,
Methodik wie Abschnitt 7 einschliesslich Bootstrap ueber Runden.

Die Aussagekraft ist begrenzt: die Zuordnung erfolgt ueber den Zeitstempel der
Messstation, nicht ueber einen beobachteten Cron-Lauf. Ein Ergebnis ohne
Unterschied schliesst einen Einfluss nicht aus, ein Unterschied belegt keine
Ursache.

#### Offenlegung (Abschnitt 11)

Die vier Korrekturen am eigenen Standard werden im Artikel **zusammengefasst**
genannt, in der Form: "PHP- und Cache-Konfiguration vor Messbeginn ueberarbeitet,
gemessen wurde der aktuelle Auslieferungszustand." Die Einzelheiten mit Datum
stehen im Repo und bleiben dort nachlesbar. Abschnitt 11 verlangt die Offenlegung
im Text und nicht in einer Fussnote; das bleibt so, nur die Aufzaehlung der vier
Einzelposten wandert aus dem Artikel ins Repo.

### 2026-10-06 — Nachtrag 5: WP-Cron auf h3, Korrektur zu Nachtrag 4

Erstellt nach Ende der woo-Phase (Fenster bis 2026-10-05T23:59:59Z) und nach
der Auswertung. Er aendert keine Kernaussage und keine Methode aus Abschnitt
1-12, sondern berichtigt eine Tatsachenangabe aus Nachtrag 4 und ergaenzt drei
Auswertungen, die als solche gekennzeichnet sind.

#### Korrektur: auf h3 lief in der woo-Phase ein serverseitiger Cron

Nachtrag 4 fuehrt h3 fuer die woo-Phase mit "Zeitgesteuerter Cron: keiner".
**Das ist falsch.** Auf der gemessenen h3-Instanz wurde WP-Cron waehrend der
gesamten woo-Phase serverseitig ausgefuehrt, im Abstand von einer Stunde zur
vollen Stunde — obwohl im Panel des Anbieters seit dem 2026-09-28 um 19:54:18 UTC
beide Schalter ([geschwärzt: Bezeichnung der Schalter])
auf Aus standen. Abgeschaltet war auf dieser Instanz nur der
besuchergesteuerte Cron (`DISABLE_WP_CRON = true`).

Belegt am 2026-10-06, rein lesend:

- Das Action-Scheduler-Log der Instanz verzeichnet nach der Umstellung 15
  Starts "via WP Cron", alle zwischen hh:00:19 und hh:00:46 (erster
  2026-09-29 03:00:30 UTC). Eingetragen wird nur, wenn gerade eine
  Scheduler-Aktion faellig ist; die 15 sind also eine Untergrenze, nicht die
  Zahl der Laeufe.
- Die stuendlichen WordPress-Ereignisse standen am 2026-10-06 gegen 05:20 UTC
  auf 05:11-05:15 als naechstem Termin, waren also in der vorangegangenen
  Stunde gelaufen; der aelteste Rueckstand betrug 16 Minuten nach sieben Tagen.
- Zum Vergleich im selben Log: h1 und h2 null Starts "via WP Cron", deren
  Rueckstand ist ueber die Reihe auf 7,5 Tage gewachsen.

Ob die Plattform den Panel-Schalter fuer den serverseitigen Cron nicht
umsetzt oder ein anderer Plattformprozess `wp-cron.php` aufruft, ist von
aussen nicht zu unterscheiden. Festgestellt ist nur die Wirkung auf dieser
Instanz in diesem Zeitraum.

**Ursache des Fehlschlusses.** Die Probe, auf die sich Nachtrag 4 stuetzt,
lag 39 Minuten nach der Umstellung (gegen 20:33 UTC) und damit innerhalb eines
einzigen Cron-Intervalls von 60 Minuten. Der dort gemessene Rueckstand von 32
Minuten passt genau zu einem Lauf um 20:00 UTC; dass er "genau mit der
Umstellung einsetzt", war ein Zufall der sechs Minuten zwischen 19:54 und
20:00. Eine einzelne Probe, die kuerzer ist als das gesuchte Intervall, kann
ein Intervall weder belegen noch ausschliessen.

#### Korrigierte Cron-Tabelle fuer die woo-Phase

| Ziel | Besucher-Cron | Zeitgesteuerter Cron |
|---|---|---|
| h1 | aus (`harden_config`) | keiner |
| h2 | aus (`harden_config`) | keiner |
| h3 | aus (Panel, ab 2026-09-28 19:54:18 UTC) | **serverseitig stuendlich zur vollen Stunde (Plattform)** |
| h4 | aus (Auslieferungszustand) | System-Cron alle 5 Minuten (Minuten 1, 6, ..., 56) |

Besuchergesteuerter Cron lief auf keinem Ziel. Die Einordnung in Nachtrag 4
("Nur h4 hat zusaetzlich zeitgesteuerte Hintergrundlast") ist entsprechend zu
lesen: zeitgesteuerte Hintergrundlast hatten h3 (stuendlich) und h4 (alle 5
Minuten), h1 und h2 hatten keine.

#### Explorative Cron-Auswertung, fuer h3 nachtraeglich erweitert

Die in Nachtrag 4 fuer h4 festgelegte explorative Auswertung wird **nach
Kenntnis der Daten** auf h3 ausgedehnt: h3-Requests, deren Messblock in Minute
00 oder 01 beginnt, gegen die uebrigen h3-Requests. Die Erweiterung ist
nachtraeglich und damit nicht praeregistriert; sie bleibt wie die h4-Auswertung
ausdruecklich ohne Kernaussage.

Zur Zuordnung: `collect.sh` setzt den Zeitstempel einmal je Ziel und Runde, zu
Beginn des Messblocks, der rund eine Minute dauert. Zugeordnet wird also der
Block, nicht der einzelne Request.

Ergebnis (Median `ttfb_ms`, Cron-Minuten gegen uebrige, Bootstrap ueber
Runden wie Abschnitt 7; Differenz = Cron-Minuten minus uebrige, positiv heisst
in den Cron-Minuten langsamer):

| Ziel | Gruppe | Cron-Minuten | uebrige | Differenz | 95-%-KI | Urteil |
|---|---|---|---|---|---|---|
| h3 | cachebar | 95,9 | 96,3 | −0,4 ms | −0,9 bis −0,1 | gleichauf |
| h3 | nicht cachebar | 221,0 | 215,9 | +5,1 ms (2,3 %) | 0,7 bis 9,4 | gleichauf |
| h3 | Kauf-Funnel | 216,2 | 214,3 | +1,9 ms | −1,9 bis 6,8 | gleichauf |
| h4 | cachebar | 39,4 | 39,4 | 0,0 ms | −0,2 bis 0,1 | gleichauf |
| h4 | nicht cachebar | 227,0 | 227,6 | −0,6 ms | −1,5 bis 0,1 | gleichauf |
| h4 | Kauf-Funnel | 219,1 | 219,8 | −0,7 ms | −1,3 bis 0,0 | gleichauf |

Auf h3 ist der nicht cachebare Median in den Cron-Minuten um rund 5 ms (2 %)
hoeher; das Intervall schliesst die 0 knapp aus, die 10-%-Schwelle wird bei
weitem nicht erreicht. Bei h4 ist kein Unterschied zu sehen. **Kein Urteil aus
A1-A5 aendert sich**, auch nicht unter der Annahme, der gesamte Unterschied
gehe auf den Cron zurueck: die Cron-Minuten machen bei h3 rund 3 % der
Requests aus.

#### Weitere Ergaenzungen der Auswertung

- **h3-Nachtfenster.** Abschnitt 8.2 nennt fuer das wiederkehrende Muster
  bei h3 das Fenster 02:00-03:00 UTC. In der woo-Phase reicht es bis 04:00 UTC
  (Stundenprofil A4: Stunde 02 und 03 erhoeht). Die Stabilitaetswerte werden
  deshalb ohne 02-03 UTC (Plan) **und** ohne 02-04 UTC (beobachtet)
  ausgewiesen. Hauptwert bleibt der MIT Fenster.
- **Segmente.** Zusaetzlich zu den Kennzahlen je Segment (Abschnitt 8.1)
  wird je Segment der paarweise Vergleich nach Abschnitt 7 berichtet, ueber
  alle Ziele im Zeitraum des Segments. In der woo-Phase betrifft das nur h4
  (Grenze 2026-09-29T01:35:49Z, PHP 8.5.10 -> 8.5.11). Das erste Segment
  umfasst 7 Runden zwischen 00:00 und 01:35 UTC; seine Urteile haben
  entsprechend wenig Gewicht.
- **Drift-Liste.** Die Auswertung fuehrt die Drift-Ereignisse im Fenster
  (aus `config/segments.txt`) und die taeglichen Drift-Pruefungen mit
  Zeitpunkt und Befund auf. Einziges Ereignis der woo-Woche ist der
  PHP-Wechsel auf h4. Die Pruefungen vom 30.09. bis 05.10. sind ohne Befund;
  die Pruefdatei vom 29.09. wurde nach dem Nachziehen der Referenz neu
  geschrieben und zeigt den PHP-Befund nicht mehr (Herleitung in
  `docs/mess-notizen-woo.md`). Fuer die Zeit nach der letzten Pruefung
  (2026-10-05T06:31Z) bis zum Fensterende liegt keine Pruefung vor.

Alle Ergaenzungen betreffen nur die woo-Phase; die blog-Ausgabe von
`report.py --plan` ist vorher und nachher byte-gleich.
