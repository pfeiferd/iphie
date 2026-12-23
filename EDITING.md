# Editing the IPHIE website in your browser

This guide is for everyone who wants to change texts or pictures on the IPHIE website without
installing anything. All you need is a web browser and a free GitHub account. Larger changes
(new pages, the menu, the layout) are still handled by the project administrator.

**In a nutshell**

1. Each page of the website is a text file in this project on GitHub. You edit the file in your
   browser and save it ("commit").
2. GitHub then rebuilds the website automatically. A few minutes later your change is online at
   <https://pfeiferd.github.io/iphie/>, and later on also at **www.iphie.org**.
3. If the build fails, the website simply stays as it was. Nothing broken goes online.

You cannot break anything permanently: GitHub keeps every earlier version of every file.

---

## 1. Create a GitHub account (once)

1. Go to <https://github.com/signup>.
2. Enter your **email address**, choose a **password** and a **username** (for example
   `firstname-lastname`). Your username is publicly visible.
3. Solve the short puzzle ("Verify your account").
4. GitHub sends you a **code by email**. Enter it on the page.
5. You can skip any questions about your work, your team or a paid plan. The free plan is all
   you need.

**Send your username to the project administrator.** You will then be invited to the project.

### Two-factor authentication

After a while, GitHub asks you to set up **two-factor authentication**: besides your password,
you confirm each sign-in with your phone. You can also set it up right away:

1. Click your **profile picture** (top right), then **Settings**.
2. In the left menu, choose **Password and authentication**, then **Enable two-factor
   authentication**.
3. The easiest way is an authenticator app on your phone (for example "Microsoft
   Authenticator", "Google Authenticator" or the **GitHub Mobile** app). Scan the QR code with
   the app and enter the code it shows.
4. GitHub then shows you **recovery codes**. **Download or print them** and keep them in a safe
   place. Without them, you cannot get back into your account if you lose your phone.

## 2. Accept the invitation (once)

You will receive an email from GitHub, with a subject like *"… invited you to pfeiferd/iphie"*.

1. Sign in to GitHub, then click **View invitation** in the email.
2. Click **Accept invitation**.

The invitation is valid for **7 days**. If it has expired, ask for a new one. You can also find
it at <https://github.com/pfeiferd/iphie/invitations>.

## 3. Sign in

Later on, just sign in at <https://github.com/login> with your username (or email address),
your password and, if set up, the code from your authenticator app.

## 4. Edit a page

### Find the right file

All pages are in the folder `content/en`:

**<https://github.com/pfeiferd/iphie/tree/master/content/en>**

| Page on the website | File |
|---|---|
| Home | `index.md` |
| About IPHIE | `about-iphie-new.md` |
| History | `history.md` |
| Mission | `mission-statement.md` |
| Publication | `references.md` |
| Partnership | `partnership.md` |
| Gallery | `gallery.md` |
| Contact | `contact.md` |
| Master Class | `master-class.md` |
| Joint International Course | `joint-international-course.md` |
| Student and Faculty Exchange | `student-faculty-exchanges.md` |
| Student Workshops | `student-workshops.md` |
| Honorary Fellows | `honorary-fellows.md` |

If you are unsure which file belongs to a page, take the last part of the page's web address:
`…/en/history.html` is the file `history.md`.

### Edit and save

1. Click the file name, for example `history.md`.
2. Click the **pencil icon** ("Edit this file") at the top right.
3. Change the text. **Leave the lines at the very top between `<!--` and `-->` unchanged**:
   they are the page's data (title, place in the menu), not visible content (more in section
   6). The same goes for the `<div …>` lines. The **Preview** tab shows a simple preview. The
   website's layout is missing there, but you can check headings, links and lists.
4. Click the green **Commit changes…** button at the top right.
5. In the dialog that opens:
   - Under **Commit message**, briefly describe your change, for example
     `Master Class: dates for 2027`.
   - Keep **Commit directly to the `master` branch** selected.
   - Click **Commit changes**.

Done. After about **3–5 minutes** your change is online. Reload the page in your browser if
necessary (Mac: `Cmd`+`Shift`+`R`, Windows: `Ctrl`+`F5`).

> **Why does it take a few minutes?** After you save, GitHub rebuilds the *entire* website: all
> pages, the menu and the search. This usually takes 1–2 minutes. Sometimes the job has to
> wait for a free GitHub machine first, and then it can take 5–10 minutes. The result then
> goes to two places:
>
> - **GitHub Pages:** GitHub publishes it, and its servers may keep showing the old version
>   for up to about 10 minutes.
> - **The server of www.iphie.org:** it is told right away and fetches the new version within
>   a minute or two. If that message gets lost, it checks on its own every 15 minutes.
>
> Your browser may also show a page you just visited from its cache, hence the reload. If you
> save several changes in a row, each one is built separately; the last version wins. The next
> section shows where the build currently stands.

Your change goes online without any further step. Read through the preview carefully before
committing. For larger changes, it is better to ask the project administrator first.

### Did it work?

At <https://github.com/pfeiferd/iphie/actions> you can see every build of the website:

- **yellow dot:** still running;
- **green check mark:** done, the website is up to date;
- **red cross:** something went wrong. The website still shows the previous version. Let the
  project administrator know, or undo your last change (section 7).

### For advanced users: the github.dev editor

The way described above is all you need. If you edit often, or several pages at once, you can
use **github.dev** instead: a full editor (Visual Studio Code) right in your browser. Nothing to
install; it works in any current browser.

**Advantages:** a file list on the left like in Explorer or Finder; a preview *next to* the
text that updates as you type; change several files and send them all with **one** save. The
website is then built only once.

**How it works:**

1. Open <https://github.dev/pfeiferd/iphie>. (Or press the `.` key on the project's GitHub
   page.) Sign in if asked.
2. In the file list on the left, open the folder `content`, then the file.
3. Edit the text. Open the **preview** with the icon at the top right (page with a magnifying
   glass, "Open Preview to the Side") or with `Cmd`+`K`, then `V` (Windows: `Ctrl`+`K`, then
   `V`). The website's design is missing here too; the coloured bands (`<div …>`) and the page
   header in `<!-- … -->` are not shown as on the website. Leave the header unchanged anyway
   (see "Edit and save" above).
4. Changed files are marked in the list (**M**). Nothing is **saved** yet.
5. Click the **Source Control** icon on the left (dots joined by lines; a small number shows how
   many files have changed).
6. Type what you changed into the **Message** box at the top and click **Commit & Push**. Only
   now is your change saved, and the build starts as above. It goes online directly.

Do not close the browser tab before step 6, or your changes are lost. To upload pictures, drag
them from Explorer/Finder onto the folder `content/images` in the file list.

## 5. Upload pictures and PDF files

| What | Folder |
|---|---|
| Pictures (`.jpg`, `.png`) | [`content/images`](https://github.com/pfeiferd/iphie/tree/master/content/images) |
| Files for download (`.pdf`) | [`content/files`](https://github.com/pfeiferd/iphie/tree/master/content/files) |

1. Open the folder using the link above.
2. At the top right, click **Add file**, then **Upload files**.
3. Drag the file into the window.
4. Enter a short description at the bottom and click **Commit changes**.

**File names:** lower-case letters, digits and hyphens only, no spaces. Good:
`master-class-2027-group.jpg`. Bad: `Group Photo Taipei (final).JPG`. Keep pictures below
about 500 KB where possible.

Then add the file to a page (see the next section):

```markdown
![Master Class 2027 in Taipei](master-class-2027-group.jpg)

The [programme of the Master Class 2027](files/master-class-2027-programme.pdf) is online.
```

## 6. A short writing guide (Markdown)

The pages are written in **Markdown**: plain text with a few characters for formatting. The
table below covers most changes.

**More detail, with live examples:** the website is generated with the tool *site-gen*, which
comes with a tutorial that is itself published as a website:
**[Tutorial: Authoring a Lecture](https://pfeiferd.github.io/site-gen/en/)**. It is written for lecture notes, but the way of
writing is the same as on the IPHIE website. The pages most useful for you are
[Markdown](https://pfeiferd.github.io/site-gen/en/markdown.html) and [Images](https://pfeiferd.github.io/site-gen/en/bilder.html); you can skip the rest
(slides, quizzes, formulas, diagrams). The coloured bands and columns (`<div …>`, see below) are
specific to the IPHIE website and are not covered there.

| What you type | What you get |
|---|---|
| `## Heading` | a section heading |
| `### Sub-heading` | a smaller heading |
| `**bold**` | **bold** |
| `*italic*` | *italic* |
| `- item` (one per line) | a bulleted list |
| `1. item` | a numbered list |
| `[text](https://example.org)` | a link to another website |
| `[Master Class](master-class.md)` | a link to another page of this website |
| `[Programme](files/programme.pdf)` | a link to an uploaded PDF file |
| `![Description](picture.jpg)` | a picture from `content/images` |

Separate **paragraphs** with an **empty line**. A single line break without an empty line is
ignored.

**Please do not change:**

- **the header at the top of each file**, between `<!--` and `-->`, for example:
  ```
  <!--
  title=Partnership
  navlabel=PARTNERSHIP
  navorder=06
  topnav=05
  publish=true
  -->
  ```
  This data controls the page title, its place in the menu and how it is shown. A single wrong
  character can make the page disappear from the menu. If you want to rename a menu entry, ask
  the project administrator.
- **the `<div …>` and `</div>` lines.** They create the coloured bands and columns of the
  layout. Text goes *between* them. Always keep the **empty line** after each `<div …>` line
  and before each `</div>` line, otherwise the text inside is not formatted.
- **file names of pages.** Please leave renaming, adding or deleting pages to the project administrator.

To add something similar to what is already there (another partner, another picture in the
gallery), the safest way is to copy an existing block completely and change only the text.

## 7. Undo a change

- **While editing:** click **Cancel changes**; nothing is saved.
- **After saving:** open the file and click **History**. It lists every earlier version. Click
  a version, then the `<>` icon ("Browse repository at this point") to see the old text. Copy
  it, then edit and save the file as in section 4.
- **When in doubt:** let the project administrator know. Every version can be restored.

---

*Questions? The project administrator is happy to help.*
