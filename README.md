# Hylla

**Your files, on shelves you can see.**

Hylla is a file manager for Omarchy that starts from what you *have* rather
than where you put it. One shelf per kind of file, a search that understands
plain English, a mosaic of the disk that makes the big files impossible to
miss, and a clean up that only ever moves things to the trash.

![Hylla at home: what the library weighs, what is free on the disk, and a shelf for every kind of file](docs/home.png)

## Why another file manager

Folders answer "where did I put it". Most of the time you don't remember — you
remember *what* it was: a PDF from last week, the screenshot with the Wi-Fi
password in it, the .dmg you already installed, the file that is eating 30 GB.
Hylla is built around those questions, and stays out of the way of the files
themselves: nothing is moved, renamed or uploaded unless you say so.

It follows the desktop: the theme's whole palette (light or dark), Hyprland's
window rounding, the Omarchy language, the same `.desktop` entries the launcher
uses, and the same trash.

![The welcome, once: what it is for, in four sentences](docs/welcome.png)

## What it does

- **A shelf for every kind of file.** Images, Videos, Music, Documents,
  Archives and Apps, each with how many and how much space.
- **Storage, as a mosaic.** Every file a rectangle whose area is its share of
  the disk, colored by kind, with the biggest files listed and weighed beside
  it. The file that is eating your disk is impossible to miss. Click to pick
  one, Ctrl-click to pick several, right-click for the full menu, and pack or
  trash a whole selection from the bar that appears.
- **Search the way you would say it.** `pdfs from last week over 5 mb`,
  `screenshots from i går`, `store videoer`, `writing apps`, `from github`.
  Hylla reads type, age, size, where a download came from and what word means
  what, shows what it understood as chips, and lets you take a chip back out.
- **The words inside a picture.** Screenshots and photos are read on this
  machine with tesseract, so searching for a word you saw once in an image
  finds the image. A PDF or an office document is read the same way, through
  its own text.
- **Apps are the applications this machine can launch**, read from the same
  `.desktop` entries the launcher uses (your own, the system's and flatpak's),
  with their own icons. Opening one starts it; it is never moved to the trash,
  because it isn't the user's file.
- **Duplicates.** The same file twice, by its contents (SHA-256), and
  look-alike photos, by what they look like. One copy is kept; you choose which.
- **Clean Up.** Old installers, forgotten downloads, old screenshots, big old
  videos and huge files, each reviewed in a list with what it weighs before
  anything moves.
- **A real file manager, and the whole machine.** `Ctrl+E` opens Computer:
  every mounted volume with its free space, and a field for any path. Folders
  outside the library open in the same window, with the same search, quick
  look and menu, and `Ctrl+H` shows hidden files. Backspace goes back to where
  you were; `Alt+Up` walks up the tree; right-clicking the empty space of a
  folder gives new folder, paste, a terminal and hidden files.
- **Favorites, and things you can drop on them.** Drag a folder onto the
  sidebar to keep it there (or press `+`). Drag one file or fifty onto a
  favorite, onto a folder card, onto a breadcrumb or onto a volume in Computer
  and they move there — from this app or from any other, one at a time or all
  at once. A name that is already there stops the move instead of overwriting.
- **Three ways to look at a folder** — a grid of cards, a list with columns you
  can size, and **columns** that step through the tree the way the Finder does:
  the folders above, this one, and what is picked inside it.
- **A real file manager's habits.** Grid or list, click-to-sort columns,
  breadcrumbs that navigate and take drops, back / forward / up, `F5` to read a
  folder again, multi-select with a count of what is picked, `Ctrl+X` / `Ctrl+C`
  / `Ctrl+V` for moving and copying (cut files show dimmed until pasted),
  `Ctrl+Z` to undo the last move, copy, rename, folder or trash, rename, new
  folder, compress and extract, a terminal here, quick look, an inspector and a
  music player. Renaming happens in the row (`F2`), columns can be dragged
  wider and hidden from the header's menu, and a folder has no size of its own
  until you ask for one (*Calculate size*); the inspector says how many things
  are in it meanwhile. Big copies and moves show a progress bar with a stop
  button.
- **A small window over everything else.** `hylla --quick` is one field, the
  matches, and gone.

![Storage as a mosaic: every file's area is its size, in its kind's color](docs/storage.png)

![Computer: every volume, its free space, and any path you type](docs/computer.png)

Nothing is ever deleted outright: everything goes to the trash, and the trash
can be looked through and put back from inside Hylla. Nothing leaves the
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
| `Ctrl+D` | Save this search to the sidebar |
| `Ctrl+,` | Smart search settings |
| `Ctrl+E` | Computer: every volume and folder |
| `Ctrl+H` | Show hidden files |
| `Shift+F10` | The menu for the selection |
| `Ctrl+C` / `Ctrl+X` | Copy or cut what is picked |
| `Ctrl+V` | Paste into this folder |
| `Ctrl+Z` | Undo the last thing done to a file |
| `F5` | Read the folder and the library again |
| `F2` | Rename in place |
| `Ctrl+Right` / `Alt+Right` | Forward again |
| `Ctrl+Shift+N` | New folder |
| `Ctrl+Alt+T` | Open a terminal here |
| `Backspace` | Back, to where you were |
| `Alt+Up` | The folder above |
| `?` | Every shortcut |
| `Q` | Quit |

Right-click anything for the rest: quick look, open, show in folder, open a
terminal here, compress to a .zip, extract here, copy, copy path, pin the
folder, paste, new folder, put back (in the trash), empty the trash, rename,
move to the trash.

## Search

| You type | Hylla reads |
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
| `3 days ago` | That day |
| `pdfs not screenshots` | PDFs, never screenshots |
| `"board deck"` | Those two words together |
| `largest videos in downloads` | Videos in Downloads, biggest first |

### What the words match

Names, folders, what an entry says about itself (an app's keywords and comment,
a download's source) and the text inside the file — read once and cached, for
PDFs, Office documents, plain text and screenshots. Words are matched in
English, Norwegian and Danish with stemming (`writing` finds `Write`) and
without caring about accents (`cafe` finds *Café*); names come first in the
order. If nothing matches as spelled, the search tries once more allowing one
letter to be wrong, added or missing, so `invoce` still finds *invoice*.

This is all local: no model, no network, nothing uploaded. It is not semantic
search — a sentence that means "budget" without saying it will not find
*budsjett* — and that is what the optional model below is for.

![A search understood as chips: over 2 MB, this week, PDFs](docs/search.png)

![With the field empty, a few sentences the search understands](docs/suggestions.png)

### Smart search, if you want one

The grammar and the local text index cover the everyday cases without any
model. For the sentences they don't — synonyms, moods, "the thing I sent to the
landlord" — there is an optional model, **off by default**, that turns a
sentence into those same filters. It
is given **the words you type and nothing else**: no file names, no paths, no
text out of any file. It answers with a filter, and Hylla does the matching
itself. Point it at OpenRouter (your key is kept in
`~/.config/hylla/settings.ini`, readable by you alone) or at a model running on
this machine (Ollama, LM Studio, anything with an OpenAI-compatible endpoint).
The sparkle in the search field opens the settings; while it is on, a sentence
the grammar found nothing for is offered to the model after a moment.

The same search works from the command line, for an agent or a keybinding:

```bash
hylla --query "pdfs from last week over 5 mb"
hylla ~/Downloads          # open a folder, the way a file manager does
hylla --section storage    # or any section: trash, duplicates, cleanup, apps…
hylla --quick              # the small search window, over whatever you are doing
```

For the small window, one line in `~/.config/hypr/bindings.lua` and one window
rule in `~/.config/hypr/hyprland.lua`:

```lua
o.bind("SUPER + SLASH", "Quick search", "hylla --quick")
hl.window_rule({ match = { class = "^(hylla)$", title = "^(Quick Search)$" }, float = true, center = true })
```

![Hylla's small search window, over whatever you are doing](docs/quick.png)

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

Drag a folder onto **Favorites** in the sidebar to keep it, or press the `+`
beside the heading to pin the folder you are in. Right-click a favorite to
unpin it, open a terminal there, or copy its path.

## Install

On Omarchy, once the package is in `omarchy-pkgs`:

```bash
omarchy-pkg-add hylla
```

On Arch (or Omarchy, meanwhile), from the AUR recipe in this repository:

```bash
yay -S hylla
```

Or from source, which needs nothing that a stock Omarchy install doesn't
already have:

```bash
git clone https://github.com/trollieske/hylla && cd hylla
bin/build
sudo cmake --install build --prefix /usr     # or: cmake --install build --prefix ~/.local
```

### What it uses

Everything Hylla calls is a tool Omarchy already carries, and a missing one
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

## Working on it

`docs/HANDOVER.md` is the map: the architecture, the traps this app already paid
for, how a release is cut and packaged, and what is next.

## Licence

MIT. See [LICENSE](LICENSE).
