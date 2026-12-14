# Mess-Station — systemd-user-Units

Die scharfe Messreihe laeuft unbeaufsichtigt als **systemd-user-Timer** auf der
Mess-Station. Diese vier Units bilden die Station vollstaendig ab; ohne sie im
Repo waere sie nicht reproduzierbar.

| Unit | Zweck | Takt |
|---|---|---|
| `wpb-collect.timer` → `wpb-collect.service` | Messung aller vier Ziele (`collect.sh`, aktive Phase, scenario default) | alle 15 min |
| `wpb-report.timer` → `wpb-report.service` | taeglicher Mailreport des Vortags (`report_daily.sh`, nur lokale CSVs) | taeglich 06:30 UTC |

Der `collect.service` misst die vier Ziele **sequenziell** unter einer
gemeinsamen `run-id` je Runde (siehe CLAUDE.md, Abschnitt „Messung"). Ein
haengendes Ziel bricht die Runde nicht ab.

## Portabilitaet

Alle Units nutzen `WorkingDirectory=%h/wp-hosting-benchmark` und rufen die
Skripte ueber `%h/wp-hosting-benchmark/…` auf. `%h` ist das Home des
ausfuehrenden Users — die Units funktionieren fuer jeden User, der das Repo
unter `~/wp-hosting-benchmark` ausgecheckt hat, ohne Pfadanpassung. Liegt das
Repo woanders, sind die vier Pfad-Vorkommen anzupassen.

## Installation

Als der Mess-User (nicht root):

```sh
# 1. Units an den user-Ort kopieren
mkdir -p ~/.config/systemd/user
cp ~/wp-hosting-benchmark/systemd/wpb-*.{service,timer} ~/.config/systemd/user/
systemctl --user daemon-reload

# 2. Lingering aktivieren, damit die Timer ohne Login und ueber Reboots laufen
#    (einmalig, braucht root)
sudo loginctl enable-linger "$USER"

# 3. Report-Konfiguration anlegen (Mailversand via msmtp)
cp ~/wp-hosting-benchmark/wpb-report.conf.example ~/.config/wpb-report.conf   # dann ausfuellen
#    erwartet: MAIL_TO, MAIL_FROM, MSMTP_ACCOUNT

# 4. Beide Timer scharf stellen
systemctl --user enable --now wpb-collect.timer wpb-report.timer

# 5. Kontrolle
systemctl --user list-timers 'wpb-*'
```

Ein einzelner Lauf laesst sich jederzeit von Hand ausloesen, ohne den Takt zu
stoeren:

```sh
systemctl --user start wpb-collect.service   # eine Messrunde jetzt
systemctl --user start wpb-report.service     # Report jetzt (statt 06:30)
```

## Wichtig

- **Kein `-dirty` in den Rohdaten.** `collect.sh` schreibt den Repo-Commit in
  jede Zeile; ist der Working Tree schmutzig, steht dort `<hash>-dirty` und die
  Zeilen sind nicht publikationsfaehig. Vor dem ersten scharfen Lauf muss der
  Working Tree der Station sauber sein (`git status --porcelain` leer).
- Die installierten Kopien unter `~/.config/systemd/user/` liegen **ausserhalb**
  des Repos; sie zu bearbeiten macht den Working Tree nicht schmutzig, weicht
  aber von der versionierten Fassung ab. Aenderungen gehoeren nach `systemd/`
  im Repo und werden von dort neu kopiert.
