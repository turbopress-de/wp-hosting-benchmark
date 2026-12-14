#!/usr/bin/env bash
# Taeglicher Mailreport-Wrapper. Ruft zuerst drift_check.sh (liest die Ziele
# read-only aus und legt das Ergebnis als JSON ab), danach report_daily.py, das
# selbst nur lokale Dateien auswertet. Versand via msmtp.
#
# Die Trennung ist Absicht: scheitert die Drift-Pruefung — Ziel nicht
# erreichbar, SSH klemmt —, faellt der Tagesreport nicht aus. report_daily.py
# meldet dann "kein Ergebnis vorhanden" und schaltet auf GELB.
# Robust: Skriptfehler und Sendeausfaelle werden beim naechsten Lauf sichtbar.
set -uo pipefail
cd "$(dirname "$0")"
CONF="${WPB_REPORT_CONF:-$HOME/.config/wpb-report.conf}"
LOG="$HOME/wpb-report.log"
FAILMARK="$HOME/.wpb-report-lastfail"
ts(){ date -u +%Y-%m-%dT%H:%M:%SZ; }
log(){ printf '%s %s\n' "$(ts)" "$*" >> "$LOG"; }

if [ ! -f "$CONF" ]; then
  log "ABBRUCH: Konfiguration $CONF fehlt (aus wpb-report.conf.example anlegen)."
  echo "wpb-report.conf fehlt" >&2; exit 1
fi
# shellcheck disable=SC1090
. "$CONF"   # erwartet: MAIL_TO, MAIL_FROM, MSMTP_ACCOUNT
: "${MAIL_TO:?MAIL_TO fehlt in $CONF}"; : "${MAIL_FROM:?MAIL_FROM fehlt}"; : "${MSMTP_ACCOUNT:?MSMTP_ACCOUNT fehlt}"

# Drift-Pruefung vor dem Report. Wartet selbst, bis keine Messrunde laeuft.
# Fehler hier duerfen den Report nicht abbrechen — sie werden sichtbar, weil
# report_daily.py dann kein oder ein altes Ergebnis vorfindet.
if [ -x ./drift_check.sh ]; then
  if ./drift_check.sh >>"$LOG" 2>&1; then
    log "drift_check: keine Drift"
  else
    log "drift_check: Abweichungen oder nicht pruefbare Ziele (rc=$?)"
  fi
else
  log "WARN: drift_check.sh fehlt oder ist nicht ausfuehrbar"
fi

ERR="$(mktemp "${TMPDIR:-/tmp}/wpb-rep.XXXXXX")"
if body="$(python3 report_daily.py "$@" 2>"$ERR")"; then
  subject="$(printf '%s' "$body" | head -1)"
else
  subject="AMPEL ROT $(date -u +%F) — REPORT-SKRIPT FEHLGESCHLAGEN"
  body="$subject"$'\n\n'"report_daily.py ist gescheitert:"$'\n'"$(cat "$ERR")"
fi
rm -f "$ERR"

prepend=""
if [ -f "$FAILMARK" ]; then
  prepend="!! Der vorige Reportlauf konnte KEINE Mail senden ($(cat "$FAILMARK")). Diese Mail kam als erste wieder durch."$'\n\n'
  subject="$subject [nach Sendeausfall]"
fi

msg="To: ${MAIL_TO}
From: ${MAIL_FROM}
Subject: ${subject}
Content-Type: text/plain; charset=UTF-8

${prepend}${body}"

if printf '%s' "$msg" | msmtp -a "$MSMTP_ACCOUNT" -- "$MAIL_TO"; then
  log "OK gesendet: $subject"
  rm -f "$FAILMARK"
else
  rc=$?
  log "FEHLER msmtp rc=$rc: $subject"
  printf '%s (msmtp rc=%s)\n' "$(ts)" "$rc" > "$FAILMARK"
  exit "$rc"
fi
