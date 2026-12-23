# IPHIE

Website of the International Partnership in Health Informatics Education, a rebuild of the
WordPress site www.iphie.org (as of 2026-12-17) based on the engine
[site-gen](https://github.com/pfeiferd/site-gen). This project contains only the content
(`content/`); templates, assets and build tools come from `site-gen`.

## Building and viewing

Requirements: JDK 17 or later, Maven, and `site-gen` as a folder next to this project
(otherwise use `-Dengine.dir=/path/to/site-gen`).

```bash
mvn package
cd target/website && python3 -m http.server 8000   # http://localhost:8000
```

Do not build at the same time as another site-gen project: the intermediate files are kept in the
shared folder `site-gen/target`.

## Publishing

A push to `master` builds the site and publishes it on GitHub Pages:
<https://pfeiferd.github.io/iphie/> (workflow `.github/workflows/live.yml`; the engine is the
current `main` branch of `site-gen`). Required once: in the repository, under *Settings > Pages*,
select *GitHub Actions* as the source. To start it manually:
*Actions > Live (GitHub Pages) > Run workflow*.

The same workflow also stores the built site as the artifact `iphie-site`. The VM for
www.iphie.org fetches this artifact itself (pull), see [`vm-install/README.md`](vm-install/README.md).
Only the template `vm-install/config/iph-vm.conf.template` is checked in; the filled
configuration with secrets exists only on the VM.

## Structure

| Path | Content |
|---|---|
| `content/en/` | the pages (English only), with file names matching the former addresses; `index.md` is the home page |
| `content/style.css` | the entire look of the site |
| `content/images/` | all images in use |
| `content/files/fonts/` | locally served fonts |
| `content/meta.properties` | name, logo, footer and controls for the whole site |
| `original-wordpress/` | archive of the original site (HTML, all media, screenshots); not published on the website |

## Editing pages

The text is plain Markdown. Coloured bands and columns are `<div>` wrappers, with a blank line
after each opening tag and before each closing tag: `band` (full width), `cols` with `col`
(columns), `button` (link shown as a button), `plain` (simple text page).

Pages in the menu have `topnav=NN` (position) and `navlabel` in their header. `style.css` addresses
the menu items by counting them: no. 1 (Home) lies invisibly on top of the logo, and nos. 3 and 4
(History, Mission) fold out below no. 2. Adjust these rules when you add new menu items.
Pages without a menu item have `navgroup=none`.
