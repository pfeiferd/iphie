#!/bin/bash
# ---------------------------------------------------------------------------
# Schritt "pull": die VM holt sich die gebaute Site selbst von GitHub.
#
# Der wichtige Unterschied zu dpfeifer.de: dort schiebt die GitHub Action die
# Site per SSH auf die VM (Push, mit eigenem Benutzer und Schluessel). Hier
# laeuft es umgekehrt - die Action legt die Site als Artifact ab, die VM holt
# sie mit einem nur lesenden GitHub-Token ab:
#
#   iph-pull                 Abholskript (/usr/local/sbin), laeuft als
#                            Systemkonto iph-pull, nie als root
#   /etc/iph-pull.conf       Repository, Token, Grenzen (root:iph-pull 0640)
#   iph-pull.timer           regelmaessiges Nachsehen (PULL_POLL_INTERVAL)
#   notify.cgi + Apache      geheimer Pfad PULL_NOTIFY_PATH: ein POST der
#                            Action loest sofort eine Abholung aus
#   iph-pull-notify.path     verbindet beides: das CGI legt nur einen
#                            Zeitstempel ab, systemd startet die Abholung
#
# Kein zusaetzlicher Port, kein Benutzer mit SSH-Zugang, kein Schluessel bei
# GitHub. Laeuft nach "site", weil DocumentRoot und Konto dort entstehen.
# ---------------------------------------------------------------------------

step "Abholung der Site aus GitHub (Pull)"

apt_install curl jq unzip

id iph-pull >/dev/null 2>&1 || fail "Systemkonto iph-pull fehlt - erst den Schritt 'site' laufen lassen."
install -d -m 0750 -o iph-pull -g iph-pull /var/lib/iph-pull


# --- Konfiguration des Abholskripts -----------------------------------------
#
# Direkt hier geschrieben statt per render(): der Token darf beliebige Zeichen
# enthalten, printf %q setzt ihn sicher in Anfuehrungszeichen.

tmp_conf="$(mktemp)"
{
	printf '# /etc/iph-pull.conf - geschrieben von vm-install (Schritt "pull").\n'
	printf '# Nicht von Hand aendern: Werte stehen in config/iph-vm.conf.\n'
	printf '# Enthaelt den GitHub-Token - nur root und iph-pull duerfen lesen.\n'
	printf 'GITHUB_REPO=%q\n'    "$PULL_GITHUB_REPO"
	printf 'GITHUB_TOKEN=%q\n'   "$PULL_GITHUB_TOKEN"
	printf 'ARTIFACT_NAME=%q\n'  "$PULL_ARTIFACT_NAME"
	printf 'BRANCH=%q\n'         "$PULL_BRANCH"
	printf 'SITE_ROOT=%q\n'      "$SITE_ROOT"
	printf 'KEEP_RELEASES=%q\n'  "$PULL_KEEP_RELEASES"
	printf 'MIN_FILES=%q\n'      "$PULL_MIN_FILES"
	printf 'REQUIRED_FILES=%q\n' "$PULL_REQUIRED_FILES"
	printf 'MAX_ZIP_MB=%q\n'     "$PULL_MAX_ZIP_MB"
} > "$tmp_conf"
install_file "$tmp_conf" "$PULL_CONF" 0640
chown root:iph-pull "$PULL_CONF"
rm -f "$tmp_conf"
ok "$PULL_CONF (root:iph-pull 0640)"

copy_file usr/local/sbin/iph-pull /usr/local/sbin/iph-pull 0755


# --- systemd ------------------------------------------------------------------

render    etc/systemd/system/iph-pull.service        /etc/systemd/system/iph-pull.service
render    etc/systemd/system/iph-pull-notify.service /etc/systemd/system/iph-pull-notify.service
copy_file etc/systemd/system/iph-pull-notify.path    /etc/systemd/system/iph-pull-notify.path
copy_file etc/tmpfiles.d/iph-pull.conf               /etc/tmpfiles.d/iph-pull.conf

if [ -n "$PULL_POLL_INTERVAL" ]; then
	render etc/systemd/system/iph-pull.timer /etc/systemd/system/iph-pull.timer
fi

systemctl daemon-reload
systemd-tmpfiles --create /etc/tmpfiles.d/iph-pull.conf

if [ -n "$PULL_POLL_INTERVAL" ]; then
	systemctl enable -q --now iph-pull.timer
	systemctl restart iph-pull.timer
	ok "iph-pull.timer: sieht nach um ${PULL_POLL_INTERVAL}"
else
	systemctl disable -q --now iph-pull.timer 2>/dev/null || true
	rm -f /etc/systemd/system/iph-pull.timer
	systemctl daemon-reload
	info "Kein regelmaessiges Nachsehen (PULL_POLL_INTERVAL ist leer)"
fi


# --- Benachrichtigung per HTTP --------------------------------------------------

if [ "$ENABLE_PULL_NOTIFY" = yes ]; then
	install -d -m 0755 /usr/local/lib/iph-pull
	copy_file usr/local/lib/iph-pull/notify.cgi /usr/local/lib/iph-pull/notify.cgi 0755

	a2enmod -q cgid 2>/dev/null || true
	render etc/apache2/conf-available/iph-pull.conf /etc/apache2/conf-available/iph-pull.conf
	a2enconf -q iph-pull

	if [ -n "$PULL_NOTIFY_AUTH" ]; then
		apt_install apache2-utils
		tmp_htpasswd="$(mktemp)"
		htpasswd -b -B "$tmp_htpasswd" "${PULL_NOTIFY_AUTH%%:*}" "${PULL_NOTIFY_AUTH#*:}" >/dev/null 2>&1
		install_file "$tmp_htpasswd" /etc/apache2/iph-pull.htpasswd 0640
		chown root:www-data /etc/apache2/iph-pull.htpasswd
		rm -f "$tmp_htpasswd"
		a2enmod -q auth_basic authn_file authz_user 2>/dev/null || true
		render etc/apache2/conf-available/iph-pull-auth.conf /etc/apache2/conf-available/iph-pull-auth.conf
		a2enconf -q iph-pull-auth
		ok "Benachrichtigungspfad mit Anmeldung (Benutzer ${PULL_NOTIFY_AUTH%%:*})"
	else
		a2disconf -q iph-pull-auth 2>/dev/null || true
		rm -f /etc/apache2/iph-pull.htpasswd
		info "Benachrichtigungspfad ohne Anmeldung - das Geheimnis ist allein der Pfad"
	fi

	systemctl enable -q --now iph-pull-notify.path
	ok "iph-pull-notify.path wartet auf Benachrichtigungen"
else
	systemctl disable -q --now iph-pull-notify.path 2>/dev/null || true
	a2disconf -q iph-pull iph-pull-auth 2>/dev/null || true
	info "Keine Benachrichtigung per HTTP (ENABLE_PULL_NOTIFY=$ENABLE_PULL_NOTIFY) - nur der Timer holt ab"
fi

if ! apache_configtest; then
	fail "Apache-Konfiguration fehlerhaft - siehe oben."
fi
service_restart apache2


# --- Erste Abholung -------------------------------------------------------------

info ""
info "Erste Abholung:"
if systemctl start iph-pull.service; then
	journalctl -u iph-pull.service -n 5 --no-pager -o cat 2>/dev/null | sed 's/^/    /' || true
	ok "Abholung gelaufen - live: $(readlink "$DOC_ROOT")"
else
	journalctl -u iph-pull.service -n 15 --no-pager -o cat 2>/dev/null | sed 's/^/    /' >&2 || true
	warn "Die erste Abholung ist fehlgeschlagen (siehe oben). Token und Repository pruefen, dann: sudo iph-pull --now"
fi


# --- Werte fuer GitHub ------------------------------------------------------------

if [ "$ENABLE_PULL_NOTIFY" = yes ]; then
	info ""
	info "Bei GitHub im Repository ${PULL_GITHUB_REPO} unter"
	info "Settings > Secrets and variables > Actions eintragen:"
	# shellcheck disable=SC2153
	info "    IPHIE_NOTIFY_URL   = https://${SITE_NAME}${PULL_NOTIFY_PATH}"
	if [ -n "$PULL_NOTIFY_AUTH" ]; then
		info "    IPHIE_NOTIFY_AUTH  = ${PULL_NOTIFY_AUTH%%:*}:<passwort aus PULL_NOTIFY_AUTH>"
	fi
	info "Ohne diese Secrets laeuft alles weiter - dann holt nur der Timer ab."
fi
