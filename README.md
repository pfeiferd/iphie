# IPHIE

Website of the International Partnership in Health Informatics Education, a rebuild of the
WordPress site www.iphie.org (as of 2026-12-17) based on the engine
[site-gen](https://github.com/pfeiferd/site-gen). This project contains only the content
(`content/`); templates, assets and build tools come from `site-gen`.

## Guides

- [EDITING.md](EDITING.md) – edit texts and pictures directly in the browser on GitHub (for
  collaborators without programming experience, including how to sign up for GitHub)
- [INTELLIJ.md](INTELLIJ.md) – larger changes with IntelliJ IDEA: installation, cloning, local
  build, viewing the result, committing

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

### Deployment to www.iphie.org (pull)

The production site runs on its own Ubuntu VM. Nothing is pushed to that VM: the VM fetches each
new build from GitHub itself. Nobody, including GitHub Actions, needs SSH access for a deployment.

1. **Build:** the workflow `live.yml` builds the site and checks the result. It then uploads
   the result as the artifact `iphie-site`, a zip of the static pages. Only the two newest
   artifacts of that name are kept, so the storage quota does not fill up.
2. **Notify:** the job `notify` sends a `POST` to a secret URL on the VM (secret
   `IPHIE_NOTIFY_URL`, optionally with Basic Auth from `IPHIE_NOTIFY_AUTH`). Behind that URL, a
   tiny CGI script only writes a timestamp; a systemd path unit then starts the fetch. If the
   secret is not set or the call fails, the workflow still succeeds.
3. **Fetch:** `iph-pull` runs as the unprivileged account `iph-pull`, never as root. It works
   in four steps:
   - It asks the GitHub API for the newest artifact of `master`, using a token that can only
     read Actions results.
   - It downloads the zip and checks it: the archive must be intact, without absolute paths,
     `..` or symlinks, and must contain `index.html`, `en/index.html`, `css/site.css` and at
     least 20 files.
   - It unpacks the zip into a new folder `/var/www/iphie/releases/<date>-run<no>-<commit>/`.
   - It switches the symlink `/var/www/iphie/current` (Apache's DocumentRoot) to that folder
     with a single `mv`, so visitors never see a half-updated site.

   A rejected artifact leaves the live site unchanged.
4. **Fallback:** a systemd timer checks GitHub every 15 minutes anyway, in case a notification
   was lost.

The last five versions are kept on the VM. To manage them there:

```bash
sudo iph-pull --status     # which version is live
sudo iph-pull --now        # check GitHub and fetch now
sudo iph-pull --rollback   # back to the previous version (stays until the next new build)
sudo iph-pull --force      # fetch the newest build again
```

Setting up the VM (`sudo ./install.sh`) and the details are described in
[`vm-install/README.md`](vm-install/README.md). Secrets (GitHub token, secret path, password)
never go into this repository. Only the template `vm-install/config/iph-vm.conf.template` is
checked in. The filled copy `vm-install/config/iph-vm.conf` exists only on the VM and is listed
in `.gitignore`. Changes inside `vm-install/` do not trigger a new site build.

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
