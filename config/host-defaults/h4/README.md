# Referenzkonto h4 — Auslieferungszustand turbopress

Diese Dateien dokumentieren den unveraenderten Auslieferungszustand eines
turbopress-Hostingpakets. Sie sind der Beleg dafuer, dass die im Benchmark
gemessene Konfiguration dem entspricht, was ein Kunde nach der Bestellung
tatsaechlich erhaelt -  und nicht einer nachtraeglich optimierten Variante.

## Herkunft

| | |
|---|---|
| Paket | WP BiTurbo Trial |
| Bestellweg | regulaerer Bestellprozess, automatische Provisionierung |
| Konto angelegt | 27.08.2026 |
| Export erstellt | 27.08.2026 |
| Serverumgebung | Liveserver -  Trial-Konten laufen auf denselben Knoten und mit derselben Konfiguration wie bezahlte Pakete |

Zwischen Anlage und Export wurde nichts veraendert: kein Login ins
WordPress-Backend, keine manuelle Konfiguration, keine Plugin-Installation.
Alle Werte wurden per WP-CLI ueber SSH ausgelesen. Einzige Ausnahme ist
`wp litespeed-purge all` unmittelbar vor der Header-Erhebung - ein Purge
leert den Cache, veraendert aber keine Einstellung.

Der Export bildet ausschliesslich diesen Zustand vor dem ersten Eingriff ab.
Ein spaeter erhobener Export wuerde die eigenen Provisionierungen abbilden
statt den Auslieferungszustand - siehe "Hinweis zur Weiterverwendung des
Kontos" am Ende dieser Datei.

## Dateien

| Datei | Inhalt |
|---|---|
| `litespeed-options.txt` | LiteSpeed-Cache-Einstellungen, Export per `wp litespeed-option export` |
| `environment.csv` | WordPress- und PHP-Version, Cache-Typ, vorhandene Drop-ins |
| `plugins.csv` | installierte Plugins mit Status und Version |
| `headers.txt` | HTTP-Antwortheader: Startseite kalt und warm, dazu ein cache-ausgenommener Pfad |
| `php-settings.csv` | PHP-Limits, OPcache und LSAPI-Laufzeit - Plan- und Serverebene (siehe eigenen Abschnitt) |

## Ersetzte Werte

Folgende Werte wurden vor dem Commit durch Platzhalter ersetzt:

| Platzhalter | ersetzt |
|---|---|
| `__SITE_URL__` | Hostname des Referenzkontos |
| `__OBJECT_CACHE_SOCKET__` | Pfad des Redis/Valkey-Sockets |

Datenbankzugangsdaten, Auth-Keys und Salts wurden nicht exportiert und sind in
keiner dieser Dateien enthalten.

## Was der Zustand zeigt

- **Page-Cache** ueber den LiteSpeed-Webserver, nicht ueber ein Drop-in:
  `advanced-cache.php` existiert nicht, `x-litespeed-cache-control` und
  `x-litespeed-tag` werden gesetzt. Der Nachweis in `headers.txt` erfolgt per
  GET - LiteSpeed cached HEAD-Antworten nicht und liefert dort nie `hit`.
- **Objektcache** aktiv: `wp-content/object-cache.php` vorhanden, Anbindung
  ueber Unix-Socket.
- **`/wp-admin/`** ist vom Page-Cache ausgenommen (`x-litespeed-cache-control:
  no-cache`).
- **Abweichende Defaults**, die bei den Vergleichshostern so nicht vorliegen
  duerften und in der Auswertung als Konfigurationsunterschied zu benennen
  sind: `DISABLE_WP_CRON=1` (WP-Cron laeuft nicht bei jedem Request mit),
  `WP_ALLOW_MULTISITE=1`, zufaelliges Tabellenpraefix.

## `php-settings.csv` — die PHP- und Serverebene

**Erhoben am 20.09.2026. Diese Datei zeigt den Stand NACH den Korrekturen vom
20.09.2026**, nicht den Zustand vom 27.08.2026 wie die vier uebrigen Dateien.

### Warum es sie gibt

Der urspruengliche Export dokumentierte WordPress und LSCWP - aber nicht die
Schicht darunter. Das erwies sich als Luecke: von vier Korrekturen am
Auslieferungsstandard vom 20.09.2026 war **keine einzige** in den vier
bestehenden Dateien sichtbar, weil sie alle auf PHP- oder Serverebene liegen.

### Quelle je Wert

Die Spalte `source` sagt, wo der Wert herkommt und wo er zu aendern waere:

| `source` | Bedeutung |
|---|---|
| `plan` | Service-Plan *turbopress WP BiTurbo*, `plesk bin service_plan --show-php-settings` |
| `php-default` | compiled-in Default des Plesk-PHP-8.5-Builds |
| `httpd_config.xml` | globaler `<phpConfig>`-Block der LiteSpeed-Konfiguration |
| `server` | Serverfakt (Version, Webserver) |

**Die Werte stammen aus der Plan- und Serverebene, nicht vom Messziel.**
Dasselbe Prinzip wie bei `environment.csv` und `headers.txt`: das Konto
das Messkonto traegt Benchmark-Spuren (gepinnter Core, ersetzter Seiteninhalt,
Provisionierungsartefakte) und taugt nicht mehr als Quelle fuer den
Auslieferungszustand.

### Ein Befund aus der Erhebung

Saemtliche OPcache-Werte tragen `php-default` - und das ist woertlich zu
nehmen. In `php.ini` und `php.d/` steht **keine einzige** `opcache.`-Direktive
ausser `revalidate_path` und `validate_permission`; verglichen wurde jeder
Wert zusaetzlich gegen einen Lauf ganz ohne ini (`php -n`), und alle sind
identisch. OPcache ist in diesen Build statisch einkompiliert. turbopress
stimmt OPcache also **gar nicht ab** - `memory_consumption=128`,
`max_accelerated_files=10000`, `interned_strings_buffer=8` sind schlicht das,
was PHP mitbringt.

### Platzhalter

Keine. Die Datei enthaelt weder Pfade noch Hostnamen noch Konto- oder
Knotenspezifisches, und kein Wert traegt einen Pfad. `disable_functions` nennt
bewusst den tatsaechlichen Wert `opcache_get_status`: das ist keine sensible
Information, erklaert aber, warum sich die OPcache-Auslastung im Web-Kontext
nicht auslesen laesst.

## Abgleich mit apply_host_defaults.sh

`apply_host_defaults.sh --scenario=default --target=h4` rekonstruiert diesen
Zustand auf dem Messziel, da `provision.sh` alle Plugins deinstalliert. Der
Abgleich zwischen rekonstruiertem und hier dokumentiertem Zustand ist der
Abnahmetest fuer das Skript.

Stand des Abgleichs: <offen - nach dem ersten h4-Durchlauf eintragen: Datum,
verglichene Dateien, Ergebnis des diff>

## Hinweis zur Weiterverwendung des Kontos

Dieses Konto wurde nach dem Export als Messziel h4 weiterverwendet. Die
Installation wurde dabei mehrfach neu provisioniert; der oben dokumentierte
Auslieferungszustand ist auf dem Konto selbst deshalb nicht mehr abrufbar.
Die hier abgelegten Dateien wurden vor dem ersten Eingriff erhoben.

Damit sind diese Dateien der einzige Beleg fuer den Auslieferungszustand: er
laesst sich nicht erneut erheben, auch nicht durch ein Zuruecksetzen des
Kontos. Sie duerfen deshalb nicht nachtraeglich bearbeitet werden - eine
Korrektur waere nicht mehr gegen die Quelle pruefbar.

### Eine dokumentierte Ausnahme: `cache-rest`, 20.09.2026

Von dieser Regel gibt es genau eine bewusste Abweichung. In
`litespeed-options.txt` steht seit dem 20.09.2026

```
["cache-rest",false]      # erhoben am 27.08.2026 als: ["cache-rest",true]
```

**Grund.** `cache-rest=true` ist LSCWPs Werksdefault und liess LiteSpeed auch
`/wp-json/`-Antworten cachen, einschliesslich der WooCommerce Store API
(`/wp-json/wc/store/v1/cart`). Die mitgecachte Nonce war beim naechsten Aufruf
abgelaufen, `add-item` quittierte mit `403 woocommerce_rest_invalid_nonce`, der
Warenkorb blieb leer. Am 20.09.2026 hat genau das auf diesem Konto den Checkout
komplett ausfallen lassen. Derselbe Defekt wurde im August an Patchstack
gemeldet. Seit dem 05.11.2026 ist er als CVE-2026-93389 oeffentlich und ab
LiteSpeed Cache 7.9.2 behoben.

**Warum die Datei trotzdem geaendert wurde.** Diese Dateien sollen belegen, was
ein Kunde *heute* bei einer Bestellung erhaelt. `cache-rest=0` ist seit dem
20.09.2026 turbopress-Auslieferungsstandard und in der Provisionierung
verankert (Hook beim Anlegen einer WordPress-Installation). Belegt an einer
frisch erzeugten Testinstallation auf dem Plan *turbopress WP BiTurbo*: sie
trug `cache-rest = 0` ohne manuellen Schritt. Bliebe hier `true` stehen, wuerde
die Datei einen Zustand dokumentieren, den niemand mehr bekommt.

**Pruefbarkeit.** Der Vorwert steht oben im Klartext. Es ist die
einzige geaenderte Zeile; `plugins.csv`, `environment.csv` und `headers.txt`
sind unveraendert.

**Nicht mitdokumentiert.** Am selben Tag wurden weitere Korrekturen am
Auslieferungsstandard vorgenommen, die in keiner dieser vier Dateien sichtbar
sind, weil der Export die PHP- und Plan-Ebene nicht erfasst, darunter
`post_max_size` und `upload_max_filesize` von 64M auf 512M (Plan-Ebene) sowie
`extMaxIdleTime` von 60 auf 300 Sekunden (LiteSpeed `httpd_config.xml`). Eine
`php-settings.csv` mit den Plan-Werten waere die naheliegende Ergaenzung
dieses Exports.

### Zweite dokumentierte Ausnahme: `imunify-security`, 24.09.2026

In `plugins.csv` steht seit dem 24.09.2026 zusaetzlich

```
imunify-security,active,4.1.2      # am 27.08.2026 noch nicht vorhanden
```

**Was passiert ist.** Imunify360 spielt sein WordPress-Plugin per Design
naechtlich in **alle** WordPress-Installationen des Knotens ein; gesteuert wird
das ueber die Agent-Einstellung `WORDPRESS.security_plugin_enabled`. Am
24.09.2026 um 04:17 Uhr lief dieser Rollout: die WordPress-Installationen
auf dem Knoten bekamen `imunify-security` innerhalb weniger Sekunden, darunter das
Referenzkonto. Ein Kunde bekommt das Plugin also ebenso — es ist echter
Auslieferungszustand, kein Messartefakt.

**Was es kostet.** In der laufenden blog-Messreihe ist der Effekt als saubere
Stufe sichtbar: der `admin`-Median (der einzige ungecachte Pfad der Phase) lag
am 21.–23.09. bei 134–135 ms und ab dem 24.09. bei 147–148 ms, danach wieder
flach. Rund **+13 ms, etwa 10 %**. Die gecachten Pfade sind unberuehrt.

Abgegrenzt gegen die zweite Aenderung desselben Zeitraums: WordPress hat sich
am 23.09. auf 7.1.2 aktualisiert, auf h1, h3 **und** h4. h1 und h3 zeigen an
diesem Tag keine Stufe. Das Core-Update scheidet damit als Ursache aus.

**Warum der Nachteil bleibt.** Der Geschwindigkeitsverlust wird fuer den
Sicherheitsgewinn bewusst in Kauf genommen. Das Plugin gehoert damit in den
dokumentierten Auslieferungszustand und wird mitgemessen.

**Warum `apply_host_defaults` es selbst installiert.** Der naechtliche Job
deployt nur, wenn sich die `wp-rules` geaendert haben — im Agent-Log steht
sonst `wp-rules not updated, skipping deployment`. Nach einer
Neuprovisionierung, die alle Plugins abraeumt, kaeme das Plugin also **nicht
verlaesslich in der naechsten Nacht** zurueck, sondern irgendwann. Damit haette
h4 einen nicht-deterministischen Zustand, und ein Teil einer Messwoche liefe
ohne das Plugin. `apply_host_defaults.sh` installiert es deshalb selbst, aus
der lokalen Quelle des Hosters:

```
/usr/share/imunify360/wp-plugins/imunify-security.zip   (RPM imunify-wp-security-4.1.2)
```

Das Archiv ist im CageFS auch fuer den Site-User sichtbar. Weil
`wp plugin install <zip>` kein `--version` kennt und das Archiv dem Hoster
gehoert, prueft `install_plugins` nach der Installation die tatsaechliche
Version gegen die erwartete und bricht bei Abweichung ab — sonst wuerde ein
Paket-Update des Hosters stillschweigend mitgemessen.

**Auswirkung auf die Vier-Wege-Identitaet: keine.** `provision.sh` zieht die
`db_sha256` **vor** `apply_host_defaults`; zu diesem Zeitpunkt hat h4 wie die
uebrigen drei Ziele keine aktiven Plugins. `f8213e32…` und `06259349…` gelten
unveraendert.
