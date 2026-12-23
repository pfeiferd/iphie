#!/bin/bash
# ---------------------------------------------------------------------------
# Schritt "verify": nachsehen, ob tatsaechlich alles laeuft.
#
# Aendert nichts. Dieser Schritt laesst sich jederzeit einzeln aufrufen:
#     sudo ./install.sh --only verify
# ---------------------------------------------------------------------------

step "Abschlusspruefung"

CHECKS_FAILED=0

check() {
	local label="$1"; shift
	if "$@" >/dev/null 2>&1; then
		ok "$label"
	else
		warn "$label  -- FEHLGESCHLAGEN: $*"
		CHECKS_FAILED=$((CHECKS_FAILED + 1))
	fi
}

# --- Dienste ---------------------------------------------------------------

info "Dienste:"
for svc in ssh apache2 fail2ban; do
	if systemctl is-active --quiet "$svc" || systemctl is-active --quiet "${svc}.socket"; then
		ok "  $svc laeuft"
	else
		warn "  $svc laeuft nicht"
		CHECKS_FAILED=$((CHECKS_FAILED + 1))
	fi
done

# Bei ufw sagt die systemd-Unit nichts darueber aus, ob tatsaechlich gefiltert
# wird - ufw fuehrt darueber selbst Buch.
if ufw status 2>/dev/null | grep -q '^Status: active'; then
	ok "  ufw filtert"
else
	warn "  ufw filtert NICHT - die Maschine ist ungefiltert erreichbar"
	CHECKS_FAILED=$((CHECKS_FAILED + 1))
fi

# --- Offene Ports ----------------------------------------------------------

info ""
info "Von aussen erreichbare Ports (sollten genau $SSH_PORT, 80 und 443 sein):"
ss -H -tlnp 2>/dev/null \
	| awk '{print $4}' \
	| grep -vE '^(127\.0\.0\.1|\[::1\])' \
	| sed 's/.*[:.]\([0-9]\+\)$/\1/' \
	| sort -un \
	| while read -r port; do
		case "$port" in
			"$SSH_PORT"|80|443) printf '    %s (erwartet)\n' "$port" ;;
			*)                  printf '    %s  <-- nicht erwartet, pruefen mit: ss -tlnp | grep ":%s"\n' "$port" "$port" ;;
		esac
	done

info ""
info "Firewall:"
ufw status verbose 2>/dev/null | sed 's/^/    /' || true

# --- fail2ban --------------------------------------------------------------

info ""
info "fail2ban:"
fail2ban-client status 2>/dev/null | sed 's/^/    /' || warn "fail2ban-client antwortet nicht"

# --- Apache ----------------------------------------------------------------

info ""
check "Apache-Konfiguration ist gueltig" apache2ctl configtest

info ""
info "Zustaendige VirtualHosts:"
# Bis zur Zeile "ServerRoot:" steht die Zuordnung Port -> vHost -> Datei.
# Auf Ubuntu 24.04 lautet eine Zeile "*:443  name (datei:zeile)"; das Wort
# "namevhost" erscheint nur, wenn mehrere Namen denselben Port teilen.
apache2ctl -S 2>/dev/null | sed -n '/VirtualHost configuration/,/^ServerRoot/p' \
	| grep -v '^ServerRoot' | sed 's/^/    /' || true

# --- Die Site selbst -------------------------------------------------------

info ""
info "Abruf ueber die Loopback-Schnittstelle (unabhaengig von DNS und Firewall):"

http_code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
	-H "Host: ${SITE_NAME}" "http://127.0.0.1/" 2>/dev/null)" || true
[ -n "$http_code" ] || http_code=000
case "$http_code" in
	301|302) ok "  http liefert $http_code (Weiterleitung auf https) - richtig" ;;
	*)       warn "  http liefert $http_code, erwartet war 301"; CHECKS_FAILED=$((CHECKS_FAILED + 1)) ;;
esac

# -k, weil bei TLS_MODE=selfsigned das Zertifikat erwartungsgemaess nicht
# geprueft werden kann; --resolve, damit der ServerName trotzdem passt.
https_code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 \
	--resolve "${SITE_NAME}:443:127.0.0.1" "https://${SITE_NAME}/" 2>/dev/null)" || true
[ -n "$https_code" ] || https_code=000
case "$https_code" in
	200) ok "  https liefert 200" ;;
	*)   warn "  https liefert $https_code, erwartet war 200"; CHECKS_FAILED=$((CHECKS_FAILED + 1)) ;;
esac

# Weiterleitungsdomains: 301 auf die Hauptsite, mit passendem Zertifikat.
for name in $REDIRECT_DOMAINS; do
	redirect_out="$(curl -sk -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 10 \
		--resolve "${name}:443:127.0.0.1" "https://${name}/" 2>/dev/null)" || true
	case "$redirect_out" in
		"301 https://${SITE_NAME}/") ok "  https://${name}/ leitet weiter auf https://${SITE_NAME}/" ;;
		*) warn "  https://${name}/ liefert '${redirect_out:-000}', erwartet war 301 auf https://${SITE_NAME}/"
		   CHECKS_FAILED=$((CHECKS_FAILED + 1)) ;;
	esac
done

# Ist der Inhalt schon da, oder noch die Platzhalterseite?
if [ -f "$DOC_ROOT/en/index.html" ]; then
	ok "  Inhalt ist ausgerollt ($DOC_ROOT -> $(readlink "$DOC_ROOT" 2>/dev/null || echo '?'))"
	info "  Dateien: $(find -L "$DOC_ROOT/" -type f | wc -l), Groesse: $(du -shL "$DOC_ROOT/" | cut -f1)"
else
	warn "  Noch kein Inhalt ausgerollt - sudo iph-pull --now ausfuehren."
fi

info ""
info "Antwortkopfzeilen:"
curl -sk -I --max-time 10 --resolve "${SITE_NAME}:443:127.0.0.1" "https://${SITE_NAME}/" 2>/dev/null \
	| grep -iE '^(HTTP/|strict-transport|content-security|x-content-type|x-frame|referrer-policy|permissions-policy|cache-control|content-type)' \
	| sed 's/^/    /' || true

# --- Protokollfristen gegen die Datenschutzerklaerung -----------------------
#
# Vollstaendige Protokolle mit IP-Adresse werden 7 Tage aufgehoben (so auch bei
# dpfeifer.de; fuer eine kuenftige Datenschutzerklaerung von iphie.org). Hier
# wird nachgesehen, ob die Regeln das auch hergeben.

info ""
info "Aufbewahrung der Protokolle:"

pruefe_frist() {
	local datei="$1" erwartet="$2" was="$3" ist
	if [ ! -f "$datei" ]; then
		warn "  $datei fehlt"
		CHECKS_FAILED=$((CHECKS_FAILED + 1))
		return
	fi
	ist="$(awk '/^[[:space:]]*rotate[[:space:]]+[0-9]+[[:space:]]*$/{print $2; exit}' "$datei")"
	if [ "$ist" = "$erwartet" ]; then
		ok "  $was: rotate $ist  ($datei)"
	else
		warn "  $was: rotate ${ist:-?} statt $erwartet  ($datei)"
		CHECKS_FAILED=$((CHECKS_FAILED + 1))
	fi
}

# Vollstaendige IP-Adresse -> 7 Tage. Betrifft die Zugriffsprotokolle UND das
# Fehlerprotokoll von Apache sowie /var/log/fail2ban.log (gesperrte Adressen).
pruefe_frist /etc/logrotate.d/apache2  7 "Apache, vollstaendig (7 Tage)"
pruefe_frist /etc/logrotate.d/fail2ban 7 "fail2ban, gesperrte Adressen (7 Tage)"

if logrotate -d /etc/logrotate.conf 2>&1 | grep -q '^error:'; then
	warn "  logrotate meldet Fehler - pruefen mit: logrotate -d /etc/logrotate.conf"
	CHECKS_FAILED=$((CHECKS_FAILED + 1))
else
	ok "  logrotate laeuft ohne Fehler durch"
fi


# --- Zertifikat ------------------------------------------------------------

info ""
info "Zertifikat:"
if [ "$TLS_MODE" = selfsigned ]; then
	openssl x509 -in /etc/ssl/iph/fullchain.pem -noout -subject -enddate 2>/dev/null | sed 's/^/    /' || true
	if [ -n "$REDIRECT_DOMAINS" ]; then
		openssl x509 -in /etc/ssl/iph-redirect/fullchain.pem -noout -subject -enddate 2>/dev/null | sed 's/^/    /' || true
	fi
	warn "  selbst ausgestellt - fuer den Betrieb TLS_MODE=letsencrypt setzen"
else
	certbot certificates 2>/dev/null | grep -E 'Certificate Name|Domains|Expiry' | sed 's/^/    /' || true
	# Nicht "list-timers | grep -q": grep -q hoert beim ersten Treffer auf, und
	# unter pipefail gilt die Zeile dann als gescheitert, sobald systemctl
	# danach noch schreibt (SIGPIPE) - der Timer wuerde faelschlich vermisst.
	if systemctl is-active --quiet certbot.timer 2>/dev/null; then
		ok "  certbot.timer laeuft (automatische Erneuerung)"
	elif systemctl is-enabled --quiet certbot.timer 2>/dev/null; then
		warn "  certbot.timer ist eingeschaltet, laeuft aber nicht - sudo systemctl start certbot.timer"
		CHECKS_FAILED=$((CHECKS_FAILED + 1))
	else
		warn "  certbot.timer fehlt - die Erneuerung laeuft nicht automatisch"
		CHECKS_FAILED=$((CHECKS_FAILED + 1))
	fi
fi

# --- Abholung aus GitHub (Pull) --------------------------------------------

info ""
info "Abholung der Site aus GitHub (iph-pull):"
check "  iph-pull ist ausfuehrbar" test -x /usr/local/sbin/iph-pull
if [ -f "$PULL_CONF" ]; then
	perm="$(stat -c '%a %U:%G' "$PULL_CONF")"
	if [ "$perm" = "640 root:iph-pull" ]; then ok "  $PULL_CONF: $perm"
	else warn "  $PULL_CONF hat $perm (erwartet 640 root:iph-pull)"; CHECKS_FAILED=$((CHECKS_FAILED + 1)); fi
else
	warn "  $PULL_CONF fehlt"; CHECKS_FAILED=$((CHECKS_FAILED + 1))
fi
if [ -L "$DOC_ROOT" ]; then
	ok "  $DOC_ROOT ist ein Verweis auf $(readlink "$DOC_ROOT")"
else
	warn "  $DOC_ROOT ist kein Verweis - die Abholung kann nicht umschalten"; CHECKS_FAILED=$((CHECKS_FAILED + 1))
fi
# Ein Lauf nur zum Nachsehen: fragt GitHub, aendert nichts.
if pull_status="$(runuser -u iph-pull -- /usr/local/sbin/iph-pull --check 2>&1)"; then
	ok "  GitHub erreichbar, Token gueltig: $(printf '%s\n' "$pull_status" | tail -1)"
else
	warn "  iph-pull --check schlaegt fehl: $(printf '%s\n' "$pull_status" | tail -1)"; CHECKS_FAILED=$((CHECKS_FAILED + 1))
fi
if [ -n "${PULL_POLL_INTERVAL:-}" ]; then
	if systemctl is-active --quiet iph-pull.timer; then
		ok "  iph-pull.timer laeuft (${PULL_POLL_INTERVAL})"
	else
		warn "  iph-pull.timer laeuft nicht"; CHECKS_FAILED=$((CHECKS_FAILED + 1))
	fi
else
	info "  kein regelmaessiges Nachsehen (PULL_POLL_INTERVAL ist leer)"
fi
if [ "${ENABLE_PULL_NOTIFY:-no}" = yes ]; then
	if systemctl is-active --quiet iph-pull-notify.path; then
		ok "  iph-pull-notify.path wartet auf Benachrichtigungen"
	else
		warn "  iph-pull-notify.path laeuft nicht"; CHECKS_FAILED=$((CHECKS_FAILED + 1))
	fi
	# GET muss abgewiesen werden (405) - oder 401, wenn eine Anmeldung davor sitzt.
	notify_code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 \
		--resolve "${SITE_NAME}:443:127.0.0.1" "https://${SITE_NAME}${PULL_NOTIFY_PATH}" 2>/dev/null)" || true
	case "${notify_code:-000}" in
		405) ok "  Benachrichtigungspfad antwortet auf GET mit 405 (nur POST) - richtig" ;;
		401) ok "  Benachrichtigungspfad verlangt eine Anmeldung (401) - richtig" ;;
		*)   warn "  Benachrichtigungspfad antwortet auf GET mit ${notify_code:-000}, erwartet 405 oder 401"; CHECKS_FAILED=$((CHECKS_FAILED + 1)) ;;
	esac
fi
info "  Stand im Einzelnen: sudo iph-pull --status    Protokoll: journalctl -u iph-pull -u iph-pull-notify"


# --- SSH -------------------------------------------------------------------

info ""
info "SSH:"
info "    Port:                   $(sshd -T 2>/dev/null | awk '/^port /{print $2}' | paste -sd, -)"
info "    PermitRootLogin:        $(sshd -T 2>/dev/null | awk '/^permitrootlogin /{print $2}')"
info "    PasswordAuthentication: $(sshd -T 2>/dev/null | awk '/^passwordauthentication /{print $2}')"

info ""
if [ "$CHECKS_FAILED" -eq 0 ]; then
	ok "Alle Pruefungen bestanden."
else
	warn "$CHECKS_FAILED Pruefung(en) fehlgeschlagen - siehe oben."
fi
