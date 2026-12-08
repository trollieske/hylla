# Shelf

Everything you have, on shelves you can see, found by saying what it is.

![Shelf at home: what you can get back, a shelf for every kind of file, and what came in last](docs/home.png)

Shelf reads the folders you actually keep files in — Downloads, Documents,
Pictures, Videos, Music, Desktop, and anything you pin — and lays them out by
what they are instead of where they were filed. The files stay where they are;
Shelf is another way to look at them.

## What it does

- **A shelf for every kind of file.** Images, Videos, Music, Documents,
  Archives and Apps, each with how many and how much space.
- **Apps are the applications this machine can launch**, read from the same
  `.desktop` entries the launcher uses (your own, the system's and flatpak's),
  with their own icons. Opening one starts it; it is never moved to the trash,
  because it isn't the user's file.

![Installed applications on the Apps shelf, with the icons their own entries carry](docs/apps.png)
- **Search the way you would say it.** `pdfs from last week over 5 mb`,
  `screenshots from i går`, `store videoer`, `from github`. Shelf reads type,
  age, size and where a download came from, shows what it understood as chips,
  and lets you take a chip back out.
- **The words inside a picture.** Screenshots and photos are read on this
  machine with tesseract, so searching for a word you saw once in an image
  finds the image.
- **Where a download came from.** Read from the file's own metadata, grouped by
  site: github.com, mail.google.com, slack.com.
- **Duplicates.** The same file twice, by its contents (SHA-256), and
  look-alike photos, by what they look like. One copy is kept; you choose which.
- **Clean Up.** Old installers, forgotten downloads, old screenshots, big old
  videos and huge files, each reviewed in a list with what it weighs before
  anything moves.
- **Storage, as a mosaic.** Every file a rectangle whose area is its share of
  the disk, colored by kind, with the biggest files listed and weighed beside
  it. The file that is eating your disk is impossible to miss.
- **A library bar on Home**: what the whole thing weighs, split by kind, one
  click from the section it stands for.
- **Quick look, an inspector and a music player**, in the window, with the
  keyboard.

Nothing is ever deleted outright: everything goes to the trash, so it can come
back. Nothing leaves the machine: no account, no uploads, no network at all.

![A search understood as chips: over 2 MB, this week, PDFs](docs/search.png)

## Search

| You type | Shelf reads |
| --- | --- |
| `pdfs from last week over 5 mb` | PDFs, this week, over 5 MB |
| `screenshots over 2 mb` | Screenshots, over 2 MB |
| `bilder fra i fjor` | Images, this year (or last) |
| `store videoer` | Videos over 100 MB |
| `glemte nedlastinger` | Files in Downloads |
| `from github` | Downloads from github.com |
| `writing apps` | Applications that write: Write, WordCraft, Hype |
| `nettleser` | A browser, whatever language the entry speaks |
| `invoice .pdf` | A name, and a kind of file |
| `notater eldre enn 30 dager` | Older than 30 days |

![Shelf's small search window, over whatever you are doing](docs/quick.png)

The same search works from the command line, for an agent or a keybinding:

```bash
shelf --query "pdfs from last week over 5 mb"
shelf ~/Downloads          # open a folder, the way a file manager does
shelf --quick              # the small search window, over whatever you are doing
```

For the small window, one line in `~/.config/hypr/bindings.lua` and one window
rule in `~/.config/hypr/hyprland.lua`:

```lua
o.bind("SUPER + SLASH", "Quick search", "shelf --quick")
hl.window_rule({ match = { class = "^(shelf)$", title = "^(Quick Search)$" }, float = true, center = true })
```

![Storage as a mosaic: every file's area is its size, in its kind's color](docs/storage.png)

![Every kind of file on its own shelf](docs/images.png)

## Shortcuts

| Key | What it does |
| --- | --- |
| `↑` `↓` `←` `→` | Move through the shelf |
| `Space` | Quick look at the file |
| `Return` | Open it |
| `Shift+Return` | Show it in its folder |
| `Delete` | Move it (or everything picked) to the trash |
| `/` or `Ctrl+F` | Search |
| `Ctrl+A` | Pick every file in the section |
| `Ctrl` click / `Shift` click | Pick one / a run of them |
| `G` / `L` | Grid or list |
| `+` / `−`, Ctrl+wheel, pinch | Bigger or smaller cards |
| `S` | Change what it is sorted by |
| `I` | Show or hide the inspector |
| `H` | Home |
| `1` … `6` | Images, Videos, Music, Documents, Archives, Apps |
| `R` | Recents |
| `D` | Duplicates |
| `C` | Clean Up |
| `T` | Storage |
| `Ctrl+C` / `Ctrl+V` | Copy files, and paste them into a folder |
| `Ctrl+Shift+N` | New folder |
| `F2` | Rename |
| `Backspace` | Back |
| `?` | Every shortcut |
| `Q` | Quit |

## Where the library comes from

Applications come from `$XDG_DATA_DIRS/applications` (your own entries first),
plus flatpak's exported entries; an entry with `NoDisplay=true`, one whose
`Type` isn't `Application`, and one whose `TryExec` isn't installed are left
out.

Files come from the XDG folders — `Downloads`, `Documents`, `Pictures`, `Videos`, `Music`,
`Desktop` — and any folder you pin from the sidebar. A folder that is pointed at
your home directory is skipped, so pointing Desktop at `~` does not mean
indexing all of it. Folders that belong to a program (`.cache`, `node_modules`,
`steamapps`, `Snap`, `target`, `build`) are not walked into.

Drop a file on the sidebar to pin its folder; right-click a pin to remove it.

## Building

```bash
bin/build     # cmake into build/
bin/test      # builds, then the tests offscreen
cmake --install build --prefix ~/.local   # put it in the launcher
```

Everything it needs is part of an Omarchy install: Qt 6 (base, declarative,
SVG, Wayland, multimedia), plus `ffmpeg` and `ffmpegthumbnailer` for video
thumbnails, `poppler` for PDFs' first page, `tesseract` for the text in
images, and `glib2`'s `gio` to move a file to the trash. A missing tool shows
as a card without a picture, never as a crash.

## Translations

`src/i18n/en.json` lists every string the app translates; `no.json` is
Norwegian. A language is picked under Omarchy's Setup > Region > Language and
followed live. After changing a string in the sources:

```bash
scripts/i18n-sync.py        # updates en.json and fills new keys in every catalog
scripts/i18n-sync.py --check
```

## Licence

MIT. See [LICENSE](LICENSE).
