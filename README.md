# Shelf

**Your files, on shelves you can see.**

Shelf is a file manager for Omarchy that starts from what you *have* rather
than where you put it. One shelf per kind of file, a search that understands
plain English, a mosaic of the disk that makes the big files impossible to
miss, and a clean up that only ever moves things to the trash.

![Shelf at home: what you can get back, one stacked bar for the whole library, and a shelf for every kind of file](docs/home.png)

## Why another file manager

Folders answer "where did I put it". Most of the time you don't remember — you
remember *what* it was: a PDF from last week, the screenshot with the Wi-Fi
password in it, the .dmg you already installed, the file that is eating 30 GB.
Shelf is built around those questions, and stays out of the way of the files
themselves: nothing is moved, renamed or uploaded unless you say so.

It follows the desktop: the theme's whole palette (light or dark), Hyprland's
window rounding, the Omarchy language, the same `.desktop` entries the launcher
uses, and the same trash.

## What it does

- **A shelf for every kind of file.** Images, Videos, Music, Documents,
  Archives and Apps, each with how many and how much space.
- **Storage, as a mosaic.** Every file a rectangle whose area is its share of
  the disk, colored by kind, with the biggest files listed and weighed beside
  it. The file that is eating your disk is impossible to miss.
- **Search the way you would say it.** `pdfs from last week over 5 mb`,
  `screenshots from i går`, `store videoer`, `writing apps`, `from github`.
  Shelf reads type, age, size, where a download came from and what word means
  what, shows what it understood as chips, and lets you take a chip back out.
- **The words inside a picture.** Screenshots and photos are read on this
  machine with tesseract, so searching for a word you saw once in an image
  finds the image.
- **Apps are the applications this machine can launch**, read from the same
  `.desktop` entries the launcher uses (your own, the system's and flatpak's),
  with their own icons. Opening one starts it; it is never moved to the trash,
  because it isn't the user's file.
- **Duplicates.** The same file twice, by its contents (SHA-256), and
  look-alike photos, by what they look like. One copy is kept; you choose which.
- **Clean Up.** Old installers, forgotten downloads, old screenshots, big old
  videos and huge files, each reviewed in a list with what it weighs before
  anything moves.
- **A real file manager.** Grid or list, click-to-sort columns, breadcrumbs,
  multi-select, rename, new folder, copy and paste, compress and extract,
  open a terminal here, quick look, an inspector and a music player.
- **A small window over everything else.** `shelf --quick` is one field, the
  matches, and gone.

![Storage as a mosaic: every file's area is its size, in its kind's color](docs/storage.png)

Nothing is ever deleted outright: everything goes to the trash, and the trash
can be looked through and put back from inside Shelf. Nothing leaves the
machine: no account, no uploads, no network at all.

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
| `+` / `−`, `Ctrl`+wheel, pinch | Bigger or smaller cards |
| `S` | Change what it is sorted by |
| `I` | Show or hide the inspector |
| `H` | Home |
| `1` … `6` | Images, Videos, Music, Documents, Archives, Apps |
| `R` | Recents |
| `T` | Storage |
| `D` | Duplicates |
| `C` | Clean Up |
| `F2` | Rename |
| `Ctrl+C` / `Ctrl+V` | Copy files, and paste them into a folder |
| `Ctrl+Shift+N` | New folder |
| `Ctrl+Alt+T` | Open a terminal here |
| `Backspace` | Back |
| `?` | Every shortcut |
| `Q` | Quit |

Right-click anything for the rest: quick look, open, show in folder, open a
terminal here, compress to a .zip, extract here, copy, copy path, pin the
folder, paste, new folder, put back (in the trash), empty the trash, rename,
move to the trash.

## Search

| You type | Shelf reads |
| --- | --- |
| `pdfs from last week over 5 mb` | PDFs, this week, over 5 MB |
| `screenshots over 2 mb` | Screenshots, over 2 MB |
| `bilder fra i fjor` | Images, this year (or last) |
| `store videoer` | Videos over 100 MB |
| `from github` | Downloads from github.com |
| `writing apps` | Applications that write: Write, WordCraft, Hype |
| `nettleser` | A browser, whatever language the entry speaks |
| `invoice .pdf` | A name, and a kind of file |
| `notater eldre enn 30 dager` | Older than 30 days |

Words match what an entry says about itself as well as its name, in English,
Norwegian and Danish, with stemming (`writing` finds `Write`), and the names it
matched come first.

![A search understood as chips: over 2 MB, this week, PDFs](docs/search.png)

The same search works from the command line, for an agent or a keybinding:

```bash
shelf --query "pdfs from last week over 5 mb"
shelf ~/Downloads          # open a folder, the way a file manager does
shelf --section storage    # or any section: trash, duplicates, cleanup, apps…
shelf --quick              # the small search window, over whatever you are doing
```

For the small window, one line in `~/.config/hypr/bindings.lua` and one window
rule in `~/.config/hypr/hyprland.lua`:

```lua
o.bind("SUPER + SLASH", "Quick search", "shelf --quick")
hl.window_rule({ match = { class = "^(shelf)$", title = "^(Quick Search)$" }, float = true, center = true })
```

![Shelf's small search window, over whatever you are doing](docs/quick.png)

## Where the library comes from

Files come from the XDG folders — `Downloads`, `Documents`, `Pictures`,
`Videos`, `Music`, `Desktop` — and any folder you pin from the sidebar. A
folder pointed at your home directory is skipped, so pointing Desktop at `~`
does not mean indexing all of it. Folders that belong to a program (`.cache`,
`node_modules`, `steamapps`, `Snap`, `target`, `build`) are not walked into.

Applications come from `$XDG_DATA_DIRS/applications` (your own entries first),
plus flatpak's exported entries; an entry with `NoDisplay=true`, one whose
`Type` isn't `Application`, and one whose `TryExec` isn't installed are left
out.

Drop a file on the sidebar to pin its folder; right-click a pin to remove it.

## Install

On Omarchy, once the package is in `omarchy-pkgs`:

```bash
omarchy-pkg-add shelf
```

Or from source, which needs nothing that a stock Omarchy install doesn't
already have:

```bash
git clone https://github.com/trollieske/shelf && cd shelf
bin/build
sudo cmake --install build --prefix /usr     # or: cmake --install build --prefix ~/.local
```

### What it uses

Everything Shelf calls is a tool Omarchy already carries, and a missing one
shows up as a card without a picture rather than as a crash.

| Tool | Package | For |
| --- | --- | --- |
| Qt 6 (base, declarative, svg, wayland, multimedia) | `qt6-base` `qt6-declarative` `qt6-svg` `qt6-wayland` `qt6-multimedia` | the window itself |
| `gio` | `glib2` | the trash: moving, restoring, emptying |
| `ffmpegthumbnailer` | `ffmpegthumbnailer` | video thumbnails |
| `ffprobe` | `ffmpeg` | duration and dimensions |
| `pdftoppm` | `poppler` | a PDF's first page |
| `tesseract` | `tesseract` | the words inside pictures |
| `zip`, `unzip` | `zip`, `unzip` | compressing and unpacking |
| `bsdtar` | `libarchive` | unpacking tar and zip |
| `7z` | `p7zip` | unpacking 7z and rar |
| `xdg-terminal-exec` | `xdg-terminal-exec` | a terminal in the folder you asked for |

## Building and testing

```bash
bin/build     # cmake into build/
bin/test      # builds, then the tests offscreen
```

The tests cover the index, the search grammar, the treemap, the trash, the
duplicates, rename, compress/unpack, the theme and translator, and the real
window loaded offscreen in the Omarchy language and theme — 32 of them, no
network and no user files.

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
