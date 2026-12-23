#!/bin/bash
# ---------------------------------------------------------------------------
# Schritt "site": https-VirtualHost einschalten, Inhalt ablegen, Protokolle
# mit den richtigen Fristen versehen.
#
# Laeuft nach "tls", weil Apache mit einem SSLCertificateFile, das es nicht
# gibt, nicht startet.
# ---------------------------------------------------------------------------

step "Website einrichten"

# --- Wo liegt das Zertifikat? ----------------------------------------------

# Die hier gesetzten Werte liest placeholder_value() in scripts/lib.sh ein.
# shellcheck disable=SC2034
case "$TLS_MODE" in
	letsencrypt|staging)
		SSL_CERTIFICATE_FILE="/etc/letsencrypt/live/${SITE_NAME}/fullchain.pem"
		SSL_CERTIFICATE_KEY_FILE="/etc/letsencrypt/live/${SITE_NAME}/privkey.pem"
		# OCSP-Stapling verlangt eine Zertifikatskette, die der Browser
		# pruefen kann - bei einem selbst ausgestellten Zertifikat gaebe es
		# dafuer nur Warnungen im Fehlerprotokoll.
		SSL_STAPLING_DIRECTIVE="SSLUseStapling on"
		;;
	selfsigned)
		SSL_CERTIFICATE_FILE="/etc/ssl/iph/fullchain.pem"
		SSL_CERTIFICATE_KEY_FILE="/etc/ssl/iph/privkey.pem"
		SSL_STAPLING_DIRECTIVE="# SSLUseStapling - bei selbst ausgestelltem Zertifikat ohne Nutzen"
		;;
esac

for f in "$SSL_CERTIFICATE_FILE" "$SSL_CERTIFICATE_KEY_FILE"; do
	[ -s "$f" ] || fail "$f fehlt. Erst den Schritt 'tls' laufen lassen: sudo ./install.sh --only tls"
done
ok "Zertifikat: $SSL_CERTIFICATE_FILE"

# Zweites Zertifikat fuer die Weiterleitungsdomains (REDIRECT_DOMAINS).
# shellcheck disable=SC2034
if [ -n "$REDIRECT_DOMAINS" ]; then
	case "$TLS_MODE" in
		letsencrypt|staging)
			REDIRECT_CERTIFICATE_FILE="/etc/letsencrypt/live/${REDIRECT_NAME}/fullchain.pem"
			REDIRECT_CERTIFICATE_KEY_FILE="/etc/letsencrypt/live/${REDIRECT_NAME}/privkey.pem"
			;;
		selfsigned)
			REDIRECT_CERTIFICATE_FILE="/etc/ssl/iph-redirect/fullchain.pem"
			REDIRECT_CERTIFICATE_KEY_FILE="/etc/ssl/iph-redirect/privkey.pem"
			;;
	esac
	for f in "$REDIRECT_CERTIFICATE_FILE" "$REDIRECT_CERTIFICATE_KEY_FILE"; do
		[ -s "$f" ] || fail "$f fehlt. Erst den Schritt 'tls' laufen lassen: sudo ./install.sh --only tls"
	done
	ok "Zertifikat der Weiterleitung: $REDIRECT_CERTIFICATE_FILE"
fi

# HSTS steht schon in install.sh fest (es haengt allein an TLS_MODE und
# HSTS_MAX_AGE) und ist damit bereits in iph-hardening.conf eingetragen - hier
# nur noch die Ausgabe, damit man sieht, was gilt.
case "$HSTS_HEADER_DIRECTIVE" in
	Header*) ok "HSTS: ${HSTS_HEADER_DIRECTIVE#*Strict-Transport-Security }" ;;
	*)       info "HSTS bleibt aus, solange kein gueltiges Zertifikat von Let's Encrypt vorliegt" ;;
esac


# --- DocumentRoot ----------------------------------------------------------
#
# Anders als bei dpfeifer.de wird die Site nicht hineingeschoben, sondern von
# iph-pull abgeholt (Schritt "pull"). Jede Fassung liegt in einem eigenen
# Verzeichnis unter RELEASES_DIR; DOC_ROOT ist nur ein Verweis auf die
# aktuelle. Umschalten (und Zuruecknehmen) ist damit ein einziges "mv" -
# ein Besucher sieht nie eine halb ausgepackte Site.
#
# Eigentuemer ist das Systemkonto iph-pull, nicht www-data: der Webserver kann
# ausliefern, aber nichts veraendern. Die Site ist oeffentlich, die Dateien
# sind deshalb fuer alle lesbar (0644/0755).

if ! id iph-pull >/dev/null 2>&1; then
	useradd --system --home-dir /var/lib/iph-pull --create-home --shell /usr/sbin/nologin iph-pull
	ok "Systemkonto iph-pull angelegt"
fi

install -d -m 0755 -o iph-pull -g iph-pull "$SITE_ROOT" "$RELEASES_DIR"

# Platzhalter, solange noch nichts abgeholt ist. Wird beim ersten iph-pull
# durch die echte Site ersetzt.
if [ ! -e "$DOC_ROOT" ]; then
	platz="$RELEASES_DIR/00000000-000000-platzhalter"
	install -d -m 0755 -o iph-pull -g iph-pull "$platz" "$platz/en"
	for f in index.html en/index.html; do
		cat > "$platz/$f" <<-'PLATZ'
			<!doctype html>
			<html lang="en">
			<head><meta charset="utf-8"><title>IPHIE</title></head>
			<body>
			<h1>IPHIE</h1>
			<p>The website is being set up. Please come back soon.</p>
			</body>
			</html>
		PLATZ
		chown iph-pull:iph-pull "$platz/$f"; chmod 0644 "$platz/$f"
	done
	ln -sfn "releases/$(basename "$platz")" "$DOC_ROOT"
	chown -h iph-pull:iph-pull "$DOC_ROOT"
	info "Platzhalterseite angelegt (noch keine Site abgeholt)"
elif [ ! -L "$DOC_ROOT" ]; then
	fail "$DOC_ROOT ist ein echtes Verzeichnis, kein Verweis. Bitte beiseite raeumen (mv $DOC_ROOT $DOC_ROOT.alt) und den Schritt wiederholen."
fi
ok "DocumentRoot: $DOC_ROOT -> $(readlink "$DOC_ROOT")"


# --- Protokollfristen ------------------------------------------------------

# Die mitgelieferte Regel fuer /var/log/apache2/*.log steht auf "daily" und
# "rotate 14" - und erfasst damit auch das Fehlerprotokoll, in dem ebenfalls
# vollstaendige IP-Adressen stehen. Die Datenschutzerklaerung nennt 7 Tage.
logrotate_set_retention /etc/logrotate.d/apache2 7


# --- https-VirtualHost ----------------------------------------------------

render etc/apache2/sites-available/iph-ssl.conf /etc/apache2/sites-available/iph-ssl.conf
a2ensite -q iph-ssl
ok "iph-ssl eingeschaltet (Port 443)"

# Weiterleitungsdomains: eigener https-vHost mit eigenem Zertifikat.
# Der Dateiname steht alphabetisch NACH iph-ssl.conf ("w" > "s") - so bleibt iph-ssl der erste vHost
# fuer *:443 und damit der, den Apache fuer unbekannte Namen nimmt.
if [ -n "$REDIRECT_DOMAINS" ]; then
	render etc/apache2/sites-available/iph-weiterleitung.conf /etc/apache2/sites-available/iph-weiterleitung.conf
	a2ensite -q iph-weiterleitung
	ok "iph-weiterleitung eingeschaltet: $REDIRECT_DOMAINS -> https://$SITE_NAME/"
else
	a2dissite -q iph-weiterleitung 2>/dev/null || true
	info "Keine Weiterleitungsdomains (REDIRECT_DOMAINS ist leer)"
fi

if ! apache_configtest; then
	fail "Die Apache-Konfiguration ist fehlerhaft - es wird nicht neu gestartet."
fi
ok "Konfiguration geprueft (apache2ctl configtest)"

service_restart apache2

sleep 1
service_is_active apache2 || warn "Apache laeuft nicht - nachsehen mit: journalctl -u apache2 -n 50"

# Nur ein Name darf fuer *:443 zustaendig sein. Bleibt eine Sicherungskopie in
# sites-enabled/ liegen, waehlt Apache unter Umstaenden die falsche Datei aus -
# genau dieser Fehler ist in den dev-vm-Projekten schon einmal aufgetreten.
# In der Uebersicht von apache2ctl -S steht je Zeile "*:443  name (datei:zeile)".
# Mehr als eine Zeile fuer *:443 mit unserem Namen heisst: zwei Dateien streiten
# sich um denselben vHost.
dup="$(apache2ctl -S 2>/dev/null | grep -c "^\*:443.*${SITE_NAME}" || true)"
if [ "${dup:-0}" -gt 1 ]; then
	warn "Fuer *:443 und ${SITE_NAME} gibt es $dup Eintraege - eine davon gewinnt, womoeglich die falsche."
	warn "Nachsehen mit: apache2ctl -S   und in /etc/apache2/sites-enabled/ aufraeumen."
fi
