# vm-install – VM für www.iphie.org

Richtet eine frische Ubuntu-VM (26.04 LTS oder neuer) als Webserver für die statische
IPHIE-Site ein. Aufbau wie `vm-install` von dpfeifer.de (gleiche Schritte, gleiche Härtung),
aber mit **Pull statt Push**: Die VM holt die gebaute Site selbst von GitHub, niemand braucht
einen Zugang zur VM.

```
Checkin auf master
  └─ GitHub Action (.github/workflows/live.yml)
       ├─ baut die Site, legt sie als Artifact "iphie-site" ab (Zip, die neuesten 2 bleiben)
       └─ Job "notify": POST https://www.iphie.org/<geheimer Pfad>
                          └─ notify.cgi legt nur einen Zeitstempel ab
                               └─ iph-pull-notify.path startet iph-pull
VM, iph-pull (Konto iph-pull, nie root)
  ├─ fragt die GitHub-API nach dem neuesten Artifact (Token: nur "Actions: Read-only")
  ├─ lädt, prüft, packt aus nach /var/www/iphie/releases/<datum>-run<nr>-<commit>/
  └─ setzt /var/www/iphie/current (= DocumentRoot) um – ein einziges mv
Rückfallebene: iph-pull.timer sieht alle 15 Minuten selbst nach.
```

## Einrichten

1. VM mit Ubuntu 26.04 LTS aufsetzen, eigenen SSH-Schlüssel hinterlegen, diesen Ordner auf die
   VM kopieren (etwa als Zip).
2. Konfiguration anlegen. **Im Repository liegt nur die Vorlage.** Die gefüllte Datei enthält
   Geheimnisse und wird nie eingecheckt (`.gitignore`):
   ```bash
   cp config/iph-vm.conf.template config/iph-vm.conf
   chmod 600 config/iph-vm.conf
   ```
   Auszufüllen sind:
   * `ADMIN_EMAIL`
   * `PULL_GITHUB_TOKEN`: Fine-grained Token, nur für `pfeiferd/iphie`, nur „Actions: Read-only“.
   * `PULL_NOTIFY_PATH`: zum Beispiel `echo "/hook-$(openssl rand -hex 16)"`.
   * optional `PULL_NOTIFY_AUTH` (`benutzer:passwort`).
3. `sudo ./install.sh`. Probelauf: `--dry-run`, Schritte anzeigen: `--list`.
4. Bei GitHub unter *Settings > Secrets and variables > Actions* eintragen (`install.sh` zeigt
   die Werte am Ende an):
   * `IPHIE_NOTIFY_URL` = `https://www.iphie.org<PULL_NOTIFY_PATH>`
   * `IPHIE_NOTIFY_AUTH` = `benutzer:passwort`, nur wenn `PULL_NOTIFY_AUTH` gesetzt ist

   Ohne diese Secrets läuft alles weiter, nur kommt eine neue Fassung dann erst mit dem Timer.
5. DNS von `www.iphie.org` und `iphie.org` auf die VM zeigen lassen, dann
   `TLS_MODE="letsencrypt"` setzen und `sudo ./install.sh --only tls,site` aufrufen. Bis dahin
   läuft die Site mit einem selbst ausgestellten Zertifikat.

Eine Kopie der geprüften Konfiguration legt `install.sh` unter `/root/iph-vm.conf.last` ab
(nur root).

## Schritte

| Schritt | Datei | Inhalt |
|---|---|---|
| base | `10-base.sh` | Pakete, Zeitzone, automatische Sicherheitsupdates |
| ssh | `20-ssh.sh` | SSH-Härtung, Port |
| firewall | `30-firewall.sh` | ufw: nur SSH, 80, 443 |
| fail2ban | `40-fail2ban.sh` | SSH und Apache, auch Fehlversuche am Benachrichtigungspfad |
| apache | `50-apache.sh` | Apache, Module, Härtung, http-vHost (nur Weiterleitung und Let's Encrypt) |
| tls | `60-tls.sh` | Let's Encrypt oder selbst ausgestellt |
| site | `70-site.sh` | https-vHost, Konto `iph-pull`, `/var/www/iphie/{releases,current}` |
| pull | `90-pull.sh` | `iph-pull`, `/etc/iph-pull.conf`, Timer, Benachrichtigungspfad, erste Abholung |
| verify | `80-verify.sh` | prüft alles und ändert nichts: `sudo ./install.sh --only verify` |

Jeder Schritt lässt sich wiederholen. Nach einer Änderung an `config/iph-vm.conf` (etwa einem
neuen Token) genügt `sudo ./install.sh --only pull`.

## Betrieb

```bash
sudo iph-pull --now        # jetzt bei GitHub nachsehen und gegebenenfalls holen
sudo iph-pull --status     # welche Fassung ist live, welche liegen bereit?
sudo iph-pull --rollback   # zurück auf die vorherige Fassung
sudo iph-pull --force      # neueste Fassung erneut holen (auch nach einem Rollback)
journalctl -u iph-pull -u iph-pull-notify    # Protokoll der Abholungen
```

* **Prüfung vor dem Umschalten:** Archiv intakt, keine absoluten Pfade, kein `..`, keine
  Symlinks, `index.html`, `en/index.html` und `css/site.css` vorhanden, mindestens 20 Dateien.
  Ein abgewiesenes Artifact wird vermerkt und nicht bei jedem Timer-Lauf erneut geladen; die Site
  bleibt auf dem bisherigen Stand.
* **Rollback:** Nach `--rollback` bleibt die ältere Fassung live, bis ein *neues* Build kommt.
* **Token abgelaufen:** Die Site bleibt auf dem letzten Stand, `verify` meldet es. Dann einen
  neuen Token in `config/iph-vm.conf` eintragen und `sudo ./install.sh --only pull` aufrufen.

## Sicherheit

* Der Benachrichtigungspfad ist das Geheimnis, wahlweise zusätzlich mit Basic Auth. Wer ihn
  kennt, kann nur ein Nachsehen bei GitHub auslösen. Geholt wird immer nur, was die Action im
  Repository gebaut hat. Der Pfad steht nicht im Zugriffsprotokoll und nur über https zur
  Verfügung. Auf GET antwortet er mit 405.
* `notify.cgi` (läuft als www-data) schreibt nur einen Zeitstempel. Herunterladen und Auspacken
  übernimmt das Konto `iph-pull` mit systemd-Abschottung (`ProtectSystem=strict`, schreiben darf
  es nur `/var/www/iphie` und `/var/lib/iph-pull`).
* Der Token steht nur in `/etc/iph-pull.conf` (root:iph-pull 0640). An curl geht er über stdin
  und erscheint deshalb nicht in der Prozessliste. Er wird nur an api.github.com geschickt, nicht
  an die Speicher-URL des Downloads.
* Geheimnisse gibt es nur auf der VM (`config/iph-vm.conf`, `/etc/iph-pull.conf`,
  `/root/iph-vm.conf.last`) und als GitHub-Secrets.

## Gegenüber dpfeifer.de weggelassen

Push-Zugang per SSH (`dpf-deploy`, `dpf-receive-site`), der Bereich /hhn/ mit site-auth und
Tomcat, Zugriffsstatistik, Vorschau `/staging` und Backup. Die Site lässt sich jederzeit aus
GitHub neu holen; zu sichern wäre nur `config/iph-vm.conf`. Bei Bedarf lassen sich die Schritte
aus `dpfeifer/vm-install` übernehmen.
