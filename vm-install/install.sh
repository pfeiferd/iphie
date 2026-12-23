#!/bin/bash
# ---------------------------------------------------------------------------
# Installation der VM fuer www.iphie.org
#
#   Grundlage: Ubuntu 26.04 LTS (oder neuer), frisch aufgesetzt.
#   Ergebnis:  ein gehaerteter Apache, der die statische Site unter https
#              ausliefert. Die Site holt sich die VM selbst von GitHub
#              (Artifact der GitHub Action, Pull) - ausgeloest per
#              Benachrichtigung ueber einen geheimen Pfad oder regelmaessig
#              per Timer. Offen sind nur SSH, 80 und 443.
#
#   Aufbau wie vm-install von dpfeifer.de, ohne /hhn/, Statistik, Vorschau
#   und Backup - und mit Pull statt Push.
#
# Aufruf auf der VM:
#
#     sudo ./install.sh                     alle Schritte
#     sudo ./install.sh --list              Schritte anzeigen
#     sudo ./install.sh --only tls,site     nur diese Schritte
#     sudo ./install.sh --skip base         alles ausser diesem Schritt
#     sudo ./install.sh --dry-run           nur zeigen, was laufen wuerde
#
# Jeder Schritt ist wiederholbar: ein zweiter Durchlauf aendert nur, was sich
# tatsaechlich unterscheidet, und sichert jede ersetzte Datei vorher weg.
#
# Angepasst wird ausschliesslich config/iph-vm.conf. Im Repository liegt nur
# die Vorlage config/iph-vm.conf.template - auf der VM einmal kopieren und
# fuellen (die Kopie enthaelt Geheimnisse und wird nie eingecheckt):
#
#     cp config/iph-vm.conf.template config/iph-vm.conf
#     chmod 600 config/iph-vm.conf
#
# Einzelne Werte lassen sich auch von aussen ueberschreiben, ohne die Datei
# zu aendern:
#
#     sudo TLS_MODE=letsencrypt ./install.sh --only tls,site
#
# Die Konfigurationsvorlagen liegen unter files/ und spiegeln den Pfad auf der
# VM: files/etc/apache2/... landet unter /etc/apache2/...
# ---------------------------------------------------------------------------

set -euo pipefail

VM_INSTALL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${CONFIG_FILE:-$VM_INSTALL_DIR/config/iph-vm.conf}"

# shellcheck source=scripts/lib.sh
. "$VM_INSTALL_DIR/scripts/lib.sh"


# --- Schritte --------------------------------------------------------------
#
# Die Reihenfolge ist nicht beliebig:
#   ssh vor firewall   - die Firewall muss den neuen SSH-Port kennen
#   firewall vor f2ban - fail2ban setzt seine Sperren ueber ufw
#   apache vor tls     - der Nachweis von Let's Encrypt laeuft ueber Port 80
#   tls vor site       - Apache startet nicht ohne die Zertifikatsdateien
#   site vor pull      - Konto iph-pull und Verzeichnisse entstehen in "site"
#   verify zuletzt     - prueft nur

STEP_NAMES=(base       ssh        firewall      fail2ban      apache        tls        site        pull        verify)
STEP_FILES=(10-base.sh 20-ssh.sh  30-firewall.sh 40-fail2ban.sh 50-apache.sh 60-tls.sh  70-site.sh  90-pull.sh  80-verify.sh)
STEP_DESCS=(
	"Paketstand, Zeitzone, Sprachumgebung, automatische Sicherheitsaktualisierungen"
	"SSH-Daemon haerten, Port setzen"
	"ufw: nur SSH, 80 und 443 herein"
	"fail2ban: Fehlversuche bei SSH und Apache aussperren"
	"Apache installieren, Module, Grundhaertung, http-VirtualHost"
	"Zertifikat von Let's Encrypt (oder selbst ausgestellt)"
	"https-VirtualHost, Verzeichnisse der Fassungen, Protokollfristen"
	"Abholung von GitHub: iph-pull, Timer, Benachrichtigungspfad"
	"Abschlusspruefung - aendert nichts"
)


# --- Aufrufparameter -------------------------------------------------------

ONLY=""
SKIP=""
DRY_RUN=no

usage() {
	sed -n '2,/^# ---/p' "$VM_INSTALL_DIR/install.sh" | sed 's/^# \?//'
	exit "${1:-0}"
}

list_steps() {
	printf 'Schritte in dieser Reihenfolge:\n\n'
	local i
	for i in "${!STEP_NAMES[@]}"; do
		printf '  %-10s %-14s %s\n' "${STEP_NAMES[$i]}" "${STEP_FILES[$i]}" "${STEP_DESCS[$i]}"
	done
	printf '\nKonfiguration: %s\n' "$CONFIG_FILE"
	exit 0
}

while [ $# -gt 0 ]; do
	case "$1" in
		--only)    ONLY="${2:?--only braucht eine Liste von Schritten}"; shift 2 ;;
		--only=*)  ONLY="${1#*=}"; shift ;;
		--skip)    SKIP="${2:?--skip braucht eine Liste von Schritten}"; shift 2 ;;
		--skip=*)  SKIP="${1#*=}"; shift ;;
		--config)  CONFIG_FILE="${2:?--config braucht einen Dateinamen}"; shift 2 ;;
		--config=*) CONFIG_FILE="${1#*=}"; shift ;;
		--dry-run) DRY_RUN=yes; shift ;;
		--list)    list_steps ;;
		-h|--help) usage 0 ;;
		*)         printf 'Unbekannter Parameter: %s\n\n' "$1" >&2; usage 1 ;;
	esac
done


# --- Konfiguration einlesen ------------------------------------------------

if [ ! -r "$CONFIG_FILE" ]; then
	printf 'Konfigurationsdatei nicht lesbar: %s\n' "$CONFIG_FILE" >&2
	if [ -r "$VM_INSTALL_DIR/config/iph-vm.conf.template" ] && [ ! -e "$CONFIG_FILE" ]; then
		printf '\nIm Repository liegt nur die Vorlage. Einmal anlegen und fuellen:\n\n' >&2
		printf '    cp %s/config/iph-vm.conf.template %s\n' "$VM_INSTALL_DIR" "$CONFIG_FILE" >&2
		printf '    chmod 600 %s\n\n' "$CONFIG_FILE" >&2
	fi
	exit 1
fi

# Werte, die bereits in der Umgebung stehen, sollen gewinnen - deshalb werden
# sie vor dem Einlesen gemerkt und danach wieder gesetzt.
declare -A OVERRIDES=()
for var in SITE_NAME SITE_ALIASES REDIRECT_DOMAINS ADMIN_EMAIL SITE_ROOT TLS_MODE HSTS_MAX_AGE \
	HSTS_PRELOAD SSH_PORT SSH_PERMIT_ROOT_LOGIN SSH_DISABLE_PASSWORD_AUTH \
	SSH_ALLOW_USERS FIREWALL_EXTRA_ALLOW FIREWALL_IPV6 FAIL2BAN_BANTIME \
	FAIL2BAN_FINDTIME FAIL2BAN_MAXRETRY FAIL2BAN_IGNOREIP TIMEZONE \
	SYSTEM_LOCALE ENABLE_UNATTENDED_UPGRADES RUN_FULL_UPGRADE ENABLE_CSP \
	CSP_IMG_HOSTS CSP_FORM_HOSTS \
	PULL_GITHUB_REPO PULL_GITHUB_TOKEN PULL_ARTIFACT_NAME PULL_BRANCH PULL_POLL_INTERVAL \
	ENABLE_PULL_NOTIFY PULL_NOTIFY_PATH PULL_NOTIFY_AUTH PULL_KEEP_RELEASES \
	PULL_MIN_FILES PULL_REQUIRED_FILES PULL_MAX_ZIP_MB; do
	if [ -n "${!var+x}" ]; then
		OVERRIDES[$var]="${!var}"
	fi
done

# set -a sorgt dafuer, dass alle Werte aus der Konfiguration auch an die
# Schrittskripte und an untergeordnete Programme weitergegeben werden.
set -a
# Der Pfad steht erst zur Laufzeit fest, shellcheck kann ihm nicht folgen.
# shellcheck source=/dev/null
. "$CONFIG_FILE"
set +a

for var in "${!OVERRIDES[@]}"; do
	declare -g "$var=${OVERRIDES[$var]}"
	# Die Fragezeichen-Schreibweise sagt shellcheck, dass hier absichtlich die
	# Variable mit DEM NAMEN aus $var exportiert wird, nicht "var" selbst.
	export "${var?}"
done


# --- Abgeleitete Werte -----------------------------------------------------
#
# Alle Platzhalter, die render() ersetzt, muessen gesetzt sein - auch wenn der
# Schritt, der sie fuellt, in diesem Durchlauf nicht laeuft.

# Bewusst ohne ":" bei PULL_POLL_INTERVAL: leer heisst "kein Timer".
: "${SITE_ALIASES:=}"
: "${REDIRECT_DOMAINS:=}"
: "${SSH_ALLOW_USERS:=}"
: "${FIREWALL_EXTRA_ALLOW:=}"
: "${FAIL2BAN_IGNOREIP:=}"
: "${CSP_IMG_HOSTS:=}"
: "${CSP_FORM_HOSTS:=}"
: "${SITE_ROOT:=/var/www/iphie}"
: "${PULL_GITHUB_REPO:=pfeiferd/iphie}"
: "${PULL_GITHUB_TOKEN:=}"
: "${PULL_ARTIFACT_NAME:=iphie-site}"
: "${PULL_BRANCH:=master}"
: "${PULL_POLL_INTERVAL=*:0/15}"
: "${ENABLE_PULL_NOTIFY:=yes}"
: "${PULL_NOTIFY_PATH:=}"
: "${PULL_NOTIFY_AUTH:=}"
: "${PULL_KEEP_RELEASES:=5}"
: "${PULL_MIN_FILES:=20}"
: "${PULL_REQUIRED_FILES:=index.html en/index.html css/site.css}"
: "${PULL_MAX_ZIP_MB:=300}"

# Jede abgeholte Fassung liegt in einem eigenen Verzeichnis unter
# RELEASES_DIR; DocumentRoot ist der Verweis "current" auf die aktuelle.
SITE_ROOT="${SITE_ROOT%/}"
RELEASES_DIR="$SITE_ROOT/releases"
DOC_ROOT="$SITE_ROOT/current"
PULL_CONF="/etc/iph-pull.conf"

# Nachweisverzeichnis fuer Let's Encrypt. Bewusst ausserhalb des DocumentRoot,
# damit ein Neuausrollen des Site-Inhalts die Nachweise nicht loescht.
ACME_WEBROOT="${ACME_WEBROOT:-/var/www/acme}"

# Die folgenden *_DIRECTIVE-Werte liest placeholder_value() in scripts/lib.sh.
# Da die Dateien einzeln geprueft werden, gelten sie dort als unbenutzt.
# shellcheck disable=SC2034
if [ -n "$SITE_ALIASES" ]; then
	SERVER_ALIAS_DIRECTIVE="ServerAlias $SITE_ALIASES"
else
	SERVER_ALIAS_DIRECTIVE="# ServerAlias - keine weiteren Namen (SITE_ALIASES ist leer)"
fi

# Weiterleitungsdomains: der erste Name ist ServerName des eigenen
# https-vHosts und Name seines Zertifikats, die uebrigen sind ServerAlias.
# Im http-vHost stehen alle als ServerAlias - dort leitet ohnehin alles auf
# https://SITE_NAME/ weiter, nur der Nachweispfad fuer Let's Encrypt nicht.
# shellcheck disable=SC2034
REDIRECT_NAME="${REDIRECT_DOMAINS%% *}"
# shellcheck disable=SC2034
if [ -n "$REDIRECT_DOMAINS" ]; then
	_rest="${REDIRECT_DOMAINS#"$REDIRECT_NAME"}"; _rest="${_rest# }"
	REDIRECT_ALIAS_DIRECTIVE="${_rest:+ServerAlias $_rest}"
	REDIRECT_ALIAS_DIRECTIVE="${REDIRECT_ALIAS_DIRECTIVE:-# ServerAlias - keine weiteren Namen}"
	HTTP_REDIRECT_ALIAS_DIRECTIVE="ServerAlias $REDIRECT_DOMAINS"
else
	REDIRECT_ALIAS_DIRECTIVE="# ServerAlias - keine Weiterleitungsdomains"
	HTTP_REDIRECT_ALIAS_DIRECTIVE="# ServerAlias - keine Weiterleitungsdomains (REDIRECT_DOMAINS ist leer)"
fi

# Werden in den jeweiligen Schritten gefuellt.
SSH_PASSWORD_AUTH_EFFECTIVE="${SSH_PASSWORD_AUTH_EFFECTIVE:-yes}"
SSH_ALLOW_USERS_DIRECTIVE="${SSH_ALLOW_USERS_DIRECTIVE:-# AllowUsers - keine Beschraenkung}"
SSL_CERTIFICATE_FILE="${SSL_CERTIFICATE_FILE:-}"
SSL_CERTIFICATE_KEY_FILE="${SSL_CERTIFICATE_KEY_FILE:-}"
SSL_STAPLING_DIRECTIVE="${SSL_STAPLING_DIRECTIVE:-}"
REDIRECT_CERTIFICATE_FILE="${REDIRECT_CERTIFICATE_FILE:-}"
REDIRECT_CERTIFICATE_KEY_FILE="${REDIRECT_CERTIFICATE_KEY_FILE:-}"
# HSTS nur mit einem Zertifikat, dem der Browser traut. Mit diesem Kopf darf
# der Browser die Site fuer die angegebene Dauer nur noch per https aufrufen -
# bei einem ungueltigen Zertifikat gaebe es dann keinen Weg mehr hinein, und
# zuruecknehmen laesst sich die Zusage nicht. Der Wert haengt allein an der
# Konfiguration, steht also schon hier fest - so schreibt jeder Schritt
# dieselbe Datei und ein zweiter Durchlauf aendert nichts.
# shellcheck disable=SC2034
if [ "$TLS_MODE" = letsencrypt ] && [ -n "${HSTS_MAX_AGE:-}" ] && [ "${HSTS_MAX_AGE}" != 0 ]; then
	_hsts="max-age=${HSTS_MAX_AGE}; includeSubDomains"
	[ "${HSTS_PRELOAD:-no}" = yes ] && _hsts="${_hsts}; preload"
	HSTS_HEADER_DIRECTIVE="Header always set Strict-Transport-Security \"${_hsts}\""
else
	HSTS_HEADER_DIRECTIVE="# Strict-Transport-Security - nicht gesetzt (TLS_MODE=$TLS_MODE)"
fi
FAIL2BAN_IGNOREIP_EFFECTIVE="${FAIL2BAN_IGNOREIP_EFFECTIVE:-127.0.0.1/8 ::1}"

# Hierhin wird jede Datei gesichert, die ersetzt wird.
BACKUP_DIR="/var/backups/iph-vm-install/$(date +%Y%m%d-%H%M%S)"


# --- Konfiguration pruefen -------------------------------------------------

validate_config() {
	local problems=0

	[ -n "${SITE_NAME:-}" ]   || { printf 'SITE_NAME ist nicht gesetzt.\n' >&2; problems=1; }
	[ -n "${ADMIN_EMAIL:-}" ] || { printf 'ADMIN_EMAIL ist nicht gesetzt.\n' >&2; problems=1; }
	[ -n "${SITE_ROOT:-}" ]   || { printf 'SITE_ROOT ist nicht gesetzt.\n' >&2; problems=1; }

	case "${TLS_MODE:-}" in
		letsencrypt|staging|selfsigned) ;;
		*) printf 'TLS_MODE muss letsencrypt, staging oder selfsigned sein (ist: %s).\n' "${TLS_MODE:-}" >&2; problems=1 ;;
	esac

	case "${SSH_PORT:-}" in
		''|*[!0-9]*) printf 'SSH_PORT muss eine Zahl sein (ist: %s).\n' "${SSH_PORT:-}" >&2; problems=1 ;;
		*) if [ "$SSH_PORT" -lt 1 ] || [ "$SSH_PORT" -gt 65535 ]; then
			printf 'SSH_PORT liegt ausserhalb 1-65535 (ist: %s).\n' "$SSH_PORT" >&2; problems=1
		   fi
		   case "$SSH_PORT" in
			80|443) printf 'SSH_PORT darf nicht 80 oder 443 sein - die braucht der Webserver.\n' >&2; problems=1 ;;
		   esac ;;
	esac

	case "$SITE_ROOT" in
		/?*) ;;
		*) printf 'SITE_ROOT muss ein absoluter Pfad sein (ist: %s).\n' "$SITE_ROOT" >&2; problems=1 ;;
	esac

	# --- Abholung von GitHub ---
	case "$PULL_GITHUB_REPO" in
		[A-Za-z0-9]*/[A-Za-z0-9._-]*) ;;
		*) printf 'PULL_GITHUB_REPO muss "besitzer/repository" sein (ist: %s).\n' "$PULL_GITHUB_REPO" >&2; problems=1 ;;
	esac
	if [ -z "$PULL_GITHUB_TOKEN" ]; then
		printf 'PULL_GITHUB_TOKEN ist leer - Artifacts laedt GitHub nur mit Token herunter, auch bei oeffentlichen\n' >&2
		printf 'Repositories. Fine-grained Token, nur %s, Berechtigung "Actions: Read-only" (siehe Vorlage).\n' "$PULL_GITHUB_REPO" >&2
		problems=1
	fi
	case "$PULL_ARTIFACT_NAME" in ''|*[!A-Za-z0-9._-]*) printf 'PULL_ARTIFACT_NAME: nur A-Z, a-z, 0-9, ".", "_", "-" (ist: %s).\n' "$PULL_ARTIFACT_NAME" >&2; problems=1 ;; esac
	case "$PULL_BRANCH" in ''|*[!A-Za-z0-9._/-]*) printf 'PULL_BRANCH ist kein gueltiger Zweigname (ist: %s).\n' "$PULL_BRANCH" >&2; problems=1 ;; esac
	for v in PULL_KEEP_RELEASES PULL_MIN_FILES PULL_MAX_ZIP_MB; do
		case "${!v}" in ''|*[!0-9]*|0) printf '%s muss eine Zahl > 0 sein (ist: %s).\n' "$v" "${!v}" >&2; problems=1 ;; esac
	done
	if [ -n "$PULL_POLL_INTERVAL" ] && command -v systemd-analyze >/dev/null 2>&1 \
		&& ! systemd-analyze calendar "$PULL_POLL_INTERVAL" >/dev/null 2>&1; then
		printf 'PULL_POLL_INTERVAL ist kein gueltiger systemd-Kalenderausdruck (ist: %s).\n' "$PULL_POLL_INTERVAL" >&2; problems=1
	fi
	if [ "$ENABLE_PULL_NOTIFY" = yes ]; then
		# Der Pfad IST das Geheimnis (gegebenenfalls zusammen mit
		# PULL_NOTIFY_AUTH): mindestens 24 Zeichen, nur URL-sichere Zeichen.
		case "$PULL_NOTIFY_PATH" in
			/*) ;;
			*) printf 'PULL_NOTIFY_PATH muss mit "/" beginnen (ist: "%s").\n' "$PULL_NOTIFY_PATH" >&2; problems=1 ;;
		esac
		case "$PULL_NOTIFY_PATH" in
			*[!A-Za-z0-9/_-]*) printf 'PULL_NOTIFY_PATH: nur A-Z, a-z, 0-9, "/", "_", "-".\n' >&2; problems=1 ;;
		esac
		if [ "${#PULL_NOTIFY_PATH}" -lt 24 ]; then
			printf 'PULL_NOTIFY_PATH ist zu kurz (%s Zeichen, mindestens 24) - er ist das Geheimnis. Vorschlag:\n' "${#PULL_NOTIFY_PATH}" >&2
			printf '    PULL_NOTIFY_PATH="/hook-%s"\n' "$(openssl rand -hex 16 2>/dev/null || head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')" >&2
			problems=1
		fi
		case "$PULL_NOTIFY_PATH" in
			/.well-known*|/index.html|/en|/en/*|/css*|/js*|/images*|/files*)
				printf 'PULL_NOTIFY_PATH ueberdeckt einen Pfad der Site (ist: %s).\n' "$PULL_NOTIFY_PATH" >&2; problems=1 ;;
		esac
		if [ -n "$PULL_NOTIFY_AUTH" ] && ! printf '%s' "$PULL_NOTIFY_AUTH" | grep -Eq '^[^:[:space:]]+:.+$'; then
			printf 'PULL_NOTIFY_AUTH muss "benutzer:passwort" sein oder leer.\n' >&2; problems=1
		fi
	elif [ -z "$PULL_POLL_INTERVAL" ]; then
		printf 'Weder Benachrichtigung (ENABLE_PULL_NOTIFY) noch Timer (PULL_POLL_INTERVAL) - die Site kaeme nie an.\n' >&2; problems=1
	fi

	[ "$problems" -eq 0 ] || { printf '\nBitte %s korrigieren.\n' "$CONFIG_FILE" >&2; exit 1; }
}


# --- Auswahl der Schritte --------------------------------------------------

step_known() {
	local name="$1" s
	for s in "${STEP_NAMES[@]}"; do [ "$s" = "$name" ] && return 0; done
	return 1
}

for name in ${ONLY//,/ } ${SKIP//,/ }; do
	step_known "$name" || { printf 'Unbekannter Schritt: %s\n\n' "$name" >&2; list_steps; }
done

selected() {
	local name="$1" s
	if [ -n "$ONLY" ]; then
		for s in ${ONLY//,/ }; do [ "$s" = "$name" ] && return 0; done
		return 1
	fi
	for s in ${SKIP//,/ }; do [ "$s" = "$name" ] && return 1; done
	return 0
}


# --- Los gehts -------------------------------------------------------------

printf '%s' "$C_HEAD"
cat <<'KOPF'
  _       _     _
 (_)_ __ | |__ (_) ___        www.iphie.org
 | | '_ \| '_ \| |/ _ \       Installation der Website-VM
 | | |_) | | | | |  __/       (Pull von GitHub)
 |_| .__/|_| |_|_|\___|
   |_|
KOPF
printf '%s\n' "$C_OFF"

validate_config

# Eine Kopie der gepruefte Konfiguration fuer root aufheben: geht die Datei im
# Arbeitsverzeichnis verloren (neu entpacktes Paket, geloeschter Ordner), stehen
# alle Werte samt Passwoertern noch hier. Nur root darf sie lesen.
if [ "$DRY_RUN" != yes ] 2>/dev/null; then
	install -m 0600 -o root -g root "$CONFIG_FILE" /root/iph-vm.conf.last 2>/dev/null \
		&& info "Kopie der Konfiguration: /root/iph-vm.conf.last (nur root)"
fi

info "Konfiguration:   $CONFIG_FILE"
info "Site:            $SITE_NAME${SITE_ALIASES:+  (auch: $SITE_ALIASES)}"
if [ -n "$REDIRECT_DOMAINS" ]; then
	info "Weiterleitung:   $REDIRECT_DOMAINS  ->  https://$SITE_NAME/"
fi
info "DocumentRoot:    $DOC_ROOT  (Verweis auf eine Fassung unter $RELEASES_DIR)"
info "Zertifikat:      $TLS_MODE"
info "Abholung:        Artifact '$PULL_ARTIFACT_NAME' aus $PULL_GITHUB_REPO (Zweig $PULL_BRANCH)"
if [ -n "$PULL_POLL_INTERVAL" ]; then
	info "                 regelmaessig: $PULL_POLL_INTERVAL"
fi
if [ "$ENABLE_PULL_NOTIFY" = yes ]; then
	info "                 auf Benachrichtigung: POST https://${SITE_NAME}/<geheimer Pfad>${PULL_NOTIFY_AUTH:+ (mit Anmeldung)}"
fi
info "SSH-Port:        $SSH_PORT"
info "Sicherungen in:  $BACKUP_DIR"
info "Protokoll:       ${INSTALL_LOG}  (ausfuehrliche Paketausgaben)"

if [ "$DRY_RUN" = yes ]; then
	printf '\n%sProbelauf - es wird nichts geaendert.%s\n' "$C_WARN" "$C_OFF"
	for i in "${!STEP_NAMES[@]}"; do
		if selected "${STEP_NAMES[$i]}"; then
			printf '  wuerde laufen:    %-10s %s\n' "${STEP_NAMES[$i]}" "${STEP_DESCS[$i]}"
		else
			printf '  uebersprungen:    %-10s\n' "${STEP_NAMES[$i]}"
		fi
	done
	exit 0
fi

require_root
log_start "$*"
step "System pruefen"
check_ubuntu

mkdir -p "$BACKUP_DIR"

START_TIME=$SECONDS

for i in "${!STEP_NAMES[@]}"; do
	name="${STEP_NAMES[$i]}"
	file="$VM_INSTALL_DIR/scripts/${STEP_FILES[$i]}"

	if ! selected "$name"; then
		continue
	fi

	[ -r "$file" ] || fail "Schrittdatei fehlt: $file"

	# shellcheck disable=SC1090
	. "$file"
done

# Sicherungsverzeichnis wieder wegraeumen, wenn nichts gesichert wurde.
rmdir "$BACKUP_DIR" 2>/dev/null && BACKUP_DIR="(nichts zu sichern)" || true

step "Fertig"
info "Dauer: $((SECONDS - START_TIME)) Sekunden"

if [ "$WARNINGS" -gt 0 ]; then
	warn "$WARNINGS Hinweis(e) oben beachten."
fi

cat <<ENDE

Naechste Schritte
-----------------

1) Aufrufen:  https://${SITE_NAME}/

2) Die Site kommt von selbst: nach jedem Checkin auf "${PULL_BRANCH}" baut die
   GitHub Action, benachrichtigt die VM, und iph-pull holt ab. Von Hand:

       sudo iph-pull --now        jetzt nachsehen und gegebenenfalls holen
       sudo iph-pull --status     welche Fassung ist live?
       sudo iph-pull --rollback   zurueck auf die vorherige Fassung
ENDE

if [ "$TLS_MODE" != letsencrypt ]; then
	cat <<ENDE

3) Sobald der DNS-Eintrag von ${SITE_NAME} auf diese VM zeigt, auf ein
   gueltiges Zertifikat umstellen: in config/iph-vm.conf
   TLS_MODE="letsencrypt" setzen und

       sudo ./install.sh --only tls,site
ENDE
fi

if [ "$SSH_PORT" != 22 ]; then
	cat <<ENDE

WICHTIG: Der SSH-Port ist jetzt ${SSH_PORT}. Diese Sitzung offen halten und in
einem zweiten Terminal pruefen, dass die Anmeldung funktioniert:

       ssh -p ${SSH_PORT} \$USER@${SITE_NAME}
ENDE
fi

printf '\n'
