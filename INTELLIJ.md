# Larger changes to the IPHIE website with IntelliJ IDEA

Small text changes can be made directly in the browser, see [EDITING.md](EDITING.md). This
guide is for larger work: new pages, the menu, the layout (`content/style.css`), many files at
once, or whenever you want to look at the website locally before uploading it.

**In a nutshell:** install and clone once (sections 1 and 2). After that, the routine is:

1. Fetch the latest version.
2. Make your changes.
3. Build and view the site locally.
4. Commit and push. The push to `master` publishes the website (sections 3 to 6).

Keyboard shortcuts are given for macOS, with Windows/Linux in parentheses.

---

## 1. Installation (once)

### IntelliJ IDEA

1. Go to <https://www.jetbrains.com/idea/download/>.
2. Download **IntelliJ IDEA** for your system (button *Download Free*). On macOS, choose your
   processor: *Apple Silicon* (Macs from late 2020 with an M chip) or *Intel*.

   Since version 2025.3 there is no separate **Community Edition** any more. JetBrains ships a
   single IntelliJ IDEA in which all former Community Edition features remain free, including
   everything this guide needs. For the first 30 days the download also includes the paid
   *Ultimate* features as a trial. After that, IntelliJ simply keeps running without a
   subscription; only those extra features are switched off. No subscription or payment
   details are required.
3. Install it:
   - **macOS:** open the `.dmg` file and drag IntelliJ IDEA into the *Applications* folder.
   - **Windows:** run the installer; the defaults are fine.
4. Start IntelliJ IDEA. You can skip the questions about colour scheme and plugins.

**Maven** is already built into IntelliJ. You will install a **JDK** (Java 17 or later) from
within IntelliJ in section 2.

### Git

IntelliJ needs the program `git`:

- **macOS:** open the *Terminal* app and type `git --version`. If Git is missing, macOS offers
  to install the "Command Line Developer Tools". Confirm with *Install*.
- **Windows:** if Git is missing, IntelliJ offers *Download and Install* when you clone for the
  first time. Alternatively, install it from <https://git-scm.com/download/win>.

### Connect to GitHub

1. In IntelliJ, open **Settings**: on macOS `Cmd`+`,`, on Windows *File > Settings* or
   `Ctrl`+`Alt`+`S`.
2. Go to **Version Control > GitHub**, click **+** and then **Log In via GitHub…**.
3. GitHub opens in your browser. Sign in and click **Authorize**.

IntelliJ can now push without asking for passwords.

## 2. Clone the project (once)

The website consists of **two repositories**, which must sit **side by side** in one folder:

```
Projects/
  iphie/      the content of the website (this repository)
  site-gen/   the engine: templates, layout, build tool
```

The build looks for the engine in `../site-gen`, that is, in the neighbouring folder.

1. In IntelliJ's welcome screen, choose **Clone Repository**. If a project is already open,
   use *File > New > Project from Version Control…* instead.
2. Enter:
   - **URL:** `https://github.com/pfeiferd/iphie.git`
   - **Directory:** for example `…/Projects/iphie`
3. Click **Clone**. When asked *Trust project?*, answer **Trust Project**.
4. Clone the engine the same way:
   - *File > New > Project from Version Control…*
   - URL `https://github.com/pfeiferd/site-gen.git`
   - Directory `…/Projects/site-gen`. Use exactly this name, in the same folder as `iphie`.

   When asked whether to open it in a new or the current window, choose **New Window**; you can
   close that window afterwards. You will not work on the engine itself.
5. In the `iphie` window, set up a **JDK**: *File > Project Structure…* (`Cmd`+`;`),
   **Project > SDK**.
   - If none is listed yet: **Download JDK…**, version **17** or later, vendor for example
     *Eclipse Temurin*, then **Download**.
   - Confirm with **OK**.

IntelliJ recognises the `pom.xml` and sets up the Maven project by itself. If *Maven build
scripts found* appears at the bottom right, click **Load**.

## 3. Before each session: fetch the latest version

Others may have edited pages in the browser in the meantime. Fetch their changes before you
start, so you avoid conflicts:

- *Git > Update Project…* (`Cmd`+`T`, Windows `Ctrl`+`T`), then **OK**.

The branch shown at the top left of the title bar must be **`master`**. This project has no
other branch.

Update the engine occasionally as well: open the `site-gen` project and press `Cmd`+`T`, or
run `git -C ../site-gen pull` in the terminal.

## 4. Make your changes

The content lives in `content/`. [README.md](README.md) describes the structure; the main
places are:

| What | Where |
|---|---|
| Pages | `content/en/*.md` |
| Pictures | `content/images/` |
| Files for download | `content/files/` |
| Layout (colours, fonts, menu) | `content/style.css` |
| Site name, logo, footer | `content/meta.properties` |

**To add a new page**, copy an existing one: right-click the file > *Copy*, then right-click the
folder > *Paste*. Then adjust the header at the top of the file (between `<!--` and `-->`):

- `title=`
- for a menu item: `navlabel=` and `topnav=` (position)
- for a page without a menu item: `navgroup=none`

**Note:** `style.css` addresses the menu items by counting them. If you add a menu item, adjust
those rules (see README.md, *Editing pages*).

What site-gen can do in Markdown (images, tables, page headers such as `title=` and
`topnav=`) is shown with live examples in the engine's tutorial:
[Tutorial: Authoring a Lecture](https://pfeiferd.github.io/site-gen/en/). The technical settings are described in site-gen's
`README.md`.

IntelliJ shows Markdown files with a preview. The icons at the top right of the editor switch
between text, text with preview and preview only.

## 5. Build and view locally

1. Open the **Maven** tool window on the right edge of the window (icon *m*).
2. Double-click **iphie-website > Lifecycle > package**.

   The first build takes longer because Maven downloads libraries. Later builds are faster. At
   the end, the *Run* window at the bottom must show **BUILD SUCCESS**.

The finished website is in the folder **`target/website/`** inside the project. Its entry page
is **`target/website/index.html`**; it forwards to `en/index.html`.

**Open the result in your browser.** By default, IntelliJ does not show the `target` folder in
the **Project** tool window, because it counts as *excluded*. The easiest way is therefore via
the Finder:

1. In the **Project** tool window on the left (`Cmd`+`1`, Windows `Alt`+`1`), right-click the
   top folder `iphie` > **Open In > Finder** (Windows: *Explorer*).
2. Open `target` > `website` there and **double-click `index.html`** (or drag it into an open
   browser window).

If you prefer to see `target` in IntelliJ: click the three dots (⋮) at the top of the
**Project** window and turn on **Show Excluded Files** (under *Appearance* or *View Options*,
depending on the version). `target` then appears, and right-click `target/website/index.html` >
**Open In > Browser** opens the page as well.

The address bar then shows something like `file:///…/Projects/iphie/target/website/en/index.html`.
Pages, pictures, links and the menu work this way. Only the **search** does not work locally;
check it online after publishing.

**After further changes,** build again (double-click *package*) and reload the page in your
browser (`Cmd`+`Shift`+`R`, Windows `Ctrl`+`F5`).

If the build reports *Engine site-gen nicht gefunden* ("engine not found"), `site-gen` is not in
the folder next to `iphie` (see section 2).

Do not build another site-gen project at the same time: the engine keeps its intermediate files
in its own folder `site-gen/target`.

## 6. Commit and push

1. *Git > Commit…* (`Cmd`+`K`, Windows `Ctrl`+`K`). The **Commit** tool window on the left lists
   all changed files.
2. Check the list:
   - Double-click a file to see what changed since the last version.
   - Tick only the files that should go in.
   - New files appear under *Unversioned Files* and must be ticked.
3. Enter a short **commit message** at the bottom, for example
   `New page for the Master Class 2027`.
4. Click **Commit and Push…** (`Cmd`+`Alt`+`K`), then **Push** in the next dialog.

**A push to `master` publishes the website.** GitHub builds it and puts it online:

- on GitHub Pages, <https://pfeiferd.github.io/iphie/>, after 3–5 minutes;
- on the server of www.iphie.org shortly after (it fetches each new build itself, see
  [vm-install/README.md](vm-install/README.md)).

You can follow the progress at <https://github.com/pfeiferd/iphie/actions>; a green check mark
means it is done. If the build fails, the website stays as it was.

**Push rejected** (*Push was rejected*)? Someone else has uploaded something in the meantime.
Click **Merge** in the dialog (or use *Git > Update Project*), then push again
(*Git > Push…*, `Cmd`+`Shift`+`K`).

**Conflict** (*Conflicts*)? Two people changed the same spot. IntelliJ opens a window with three
columns:

- your version on the left,
- the server's version on the right,
- the result in the middle.

Use the `>>` and `<<` arrows to take the right parts, then click **Apply**. Then commit and push
as above.

## 7. Managing collaborators

To invite people who should edit in the browser:

1. Open <https://github.com/pfeiferd/iphie/settings/access> (*Settings > Collaborators*).
2. Click **Add people**, enter their GitHub username, then **Add … to this repository**.
3. They receive an email and must accept the invitation within 7 days.

Collaborators can change all files, but not the repository's settings. You can remove them on
the same page (*Remove*).
