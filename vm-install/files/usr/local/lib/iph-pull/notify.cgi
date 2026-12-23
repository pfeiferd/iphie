#!/bin/sh
# ---------------------------------------------------------------------------
# Benachrichtigung "neue Site gebaut" - aufgerufen von der GitHub Action per
#     curl -X POST https://<site>/<geheimer-pfad>
#
# Tut absichtlich fast nichts: es schreibt nur einen Zeitstempel nach
# /run/iph-pull/trigger. Darauf wartet iph-pull-notify.path und startet die
# Abholung als Systemkonto iph-pull. Der Webserver selbst laedt nichts herunter
# und schreibt nichts in die Site; wer den Pfad kennt, kann hoechstens ein
# Nachsehen bei GitHub ausloesen - geholt wird immer nur das, was die Action
# im Repository gebaut hat.
# ---------------------------------------------------------------------------

if [ "${REQUEST_METHOD:-}" != "POST" ]; then
	printf 'Status: 405 Method Not Allowed\r\nAllow: POST\r\nContent-Type: text/plain\r\n\r\nPOST only\n'
	exit 0
fi

if date +%s > /run/iph-pull/trigger 2>/dev/null; then
	printf 'Status: 202 Accepted\r\nContent-Type: text/plain\r\n\r\nok\n'
else
	printf 'Status: 503 Service Unavailable\r\nContent-Type: text/plain\r\n\r\nnot ready\n'
fi
