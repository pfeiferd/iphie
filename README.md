# IPHIE

Website der International Partnership in Health Informatics Education, Nachbau der
WordPress-Site www.iphie.org (Stand 2026-12-17) auf Basis der Engine [site-gen](https://github.com/pfeiferd/site-gen). Dieses Projekt
enthält nur die Inhalte (`content/`); Templates, Assets und Build-Werkzeuge kommen aus `site-gen`.

## Bauen und ansehen

Voraussetzung: JDK 17 oder neuer, Maven und `site-gen` als Ordner neben diesem Projekt
(sonst `-Dengine.dir=/pfad/zu/site-gen`).

```bash
mvn package
cd target/website && python3 -m http.server 8000   # http://localhost:8000
```

Nicht gleichzeitig mit einem anderen site-gen-Projekt bauen: Die Zwischenstände liegen im
gemeinsamen Ordner `site-gen/target`.

## Veröffentlichen

Ein Push auf `master` baut die Site und veröffentlicht sie auf GitHub Pages:
<https://pfeiferd.github.io/iphie/> (Workflow `.github/workflows/live.yml`, Engine ist der
Stand `main` von `site-gen`). Einmalig nötig: im Repository unter *Settings > Pages* als
Quelle *GitHub Actions* wählen. Von Hand starten: *Actions > Live (GitHub Pages) > Run workflow*.

## Aufbau

| Pfad | Inhalt |
|---|---|
| `content/en/` | die Seiten (nur Englisch), Dateinamen wie die früheren Adressen; `index.md` ist die Startseite |
| `content/style.css` | das gesamte Aussehen |
| `content/images/` | alle verwendeten Bilder |
| `content/files/fonts/` | lokal ausgelieferte Schriften |
| `content/meta.properties` | Name, Logo, Fußzeile und Bedienelemente der ganzen Site |
| `original-wordpress/` | Archiv des Originals (HTML, alle Medien, Bildschirmfotos); wird nicht ausgeliefert |

## Seiten bearbeiten

Der Text ist normales Markdown. Farbige Bänder und Spalten sind `<div>`-Rahmen mit je einer
Leerzeile davor und danach: `band` (volle Breite), `cols` mit `col` (Spalten), `button` (Link als
Knopf), `plain` (schlichte Textseite).

Menüseiten haben im Kopf `topnav=NN` (Platz) und `navlabel`. `style.css` zählt die Menüpunkte ab:
Nr. 1 (Home) liegt unsichtbar über dem Logo, Nr. 3 und 4 (History, Mission) klappen unter Nr. 2
auf. Beim Einfügen neuer Menüpunkte dort nachziehen.
Seiten ohne Menüpunkt tragen `navgroup=none`.
