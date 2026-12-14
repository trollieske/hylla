# HYLLA ·

**The file manager Linux deserved — Finder's calm, Windows Explorer's muscle, zero bloat, and a secret Hollywood Hacker Mode.**

Hylla (*Norwegian for "the shelf"*) is a native C++ / Qt 6 file manager built for **Omarchy** and **Arch Linux**. It starts from a radical premise: you shouldn't need three different apps, a terminal window, and a PhD in `find` flags just to locate *"that PDF from last week over 2 MB"*, unpack a 1998 split `.r00` RAR archive, see what is eating 40 GB of your NVMe, or browse your Google Drive without freezing your desktop.

No Electron. No accounts. No cloud tracking. No permanent deletes. Live Omarchy themes (dark & light), live language switching, and sub-millisecond local search.

![Hylla My Computer: hardware-aware M.2 NVMe & SSD drive cards, sculpted Cloud volumes, and live storage overview](docs/home.png)

---

## Why switch to Hylla?

Most Linux file managers make you choose between **"pretty but missing half the features"** and **"looks like a cockpit from 1997"**. Hylla refuses that trade-off:

- **Columns by default — done properly.** macOS Finder-style Miller columns with two-tier selection (quiet trail in parent columns, vibrant accent on the active file), resizable dividers, full arrow-key navigation across every layout, mini thumbnails, and zero clipped panes.
- **Tabs, Split Panes & Editable Path Bar.** `Ctrl+T` for tabs (hidden when you only need one), `Ctrl+Alt+N` for a side-by-side Split Pane with two-way drag & drop, and `Ctrl+L` to turn the bottom Finder Path Bar into a Windows Explorer-style address bar on the spot.
- **Real lasso selection & real drag-and-drop.** Drag a marquee box across files in Columns, List, or Grid; click outside to deselect cleanly. Drag onto Favorites, Trash, Downloads, Tabs, Path Bar segments, or Split Panes with crisp glowing drop targets, spring-loaded folders, and seamless `Alt+Drag` (or edge-drag) straight out to browsers, mail, and chat apps.
- **Hardware-aware Volumes & sculpted Cloud Cards.** Hylla inspects `/sys/block` (even through LUKS/dm-crypt) and renders your actual hardware — M.2 NVMe blades with gold M-key pins and model numbers, 2.5" SATA SSDs, spinning HDD platters, USB sticks, and SD cards — while mounted cloud drives get their own atmospheric Cloud Volume cards so Google Drive never pretends to be a physical SSD.
- **1-click Cloud, Tailnet & Network (100% opt-in).** Nothing clutters your sidebar until you turn it on. Sign in via browser OAuth to **Google Drive**, **OneDrive**, **Dropbox**, **pCloud**, and **Box**, or connect **Nextcloud / WebDAV**, **Proton Drive**, **Mega**, **iCloud**, **rclone**, **Tailscale Tailnet** peers (offline devices hidden cleanly by default), and **SMB / SFTP / FTP** shares (`Ctrl+K`). Cloud browsing runs asynchronously off the GUI thread with stale-while-revalidate caching — no frozen windows.
- **Search the way a human talks — locally, in under a millisecond.** Type `pdfs from last week over 2 mb`, `screenshots from i går`, `store videoer`, `faktura`, `from github`, or `"board deck" -draft`. Hylla indexes words **inside** PDFs (`pdftotext`), Office documents (`.docx`, `.odt`, `.pptx`, `.xlsx`), plain text/code, and **screenshots via local Tesseract OCR**, with bilingual English/Norwegian concepts and automatic typo tolerance.
- **A real Universal Archive Browser & Extractor.** Double-click any archive to peek inside, filter files, unlock passwords, and unpack cleanly into a subfolder. Speaks **ZIP, 7Z, TAR (gz/xz/zst/bz2), ISO, CAB**, modern split **`.part1.rar`**, and even ancient multi-part **`.rar` + `.r00`/`.r01`** archives from the golden era of LAN parties.
- **Power tools without toolbar clutter.** Press **`Ctrl+Shift+P`** for the Command Palette: **Batch Rename** (Find & Replace, Regex, Prefix/Suffix, Number Sequences with live diff preview), **Saved Workspaces** (tabs + split pane + layout), **non-destructive Image Quick Actions** (Rotate 90°, convert to WebP/PNG/JPG beside the original), and a `--chooser` file-picker mode.
- **Storage Mosaic, Smart Duplicates & Trash-Safe Clean Up.** Every file drawn as a rectangle sized by its real disk share, SHA-256 + 128-bit perceptual duplicate detection that **never** false-matches your terminal screenshots as "look-alike photos", and a Clean Up view that only ever moves things to the system Trash.
- **Customizable Sidebar.** Reorder or hide any sidebar section in **Settings → Sidebar** (`Ctrl+,`). Want Cloud & Network right at the top? Two clicks.
- **🎬 Hollywood Mode (`Ctrl+Shift+H`).** Strictly optional, 0% CPU when off, 1000% unnecessary when on: CRT scanlines, falling Matrix hex rain, sweeping neon laser beam, absurd live mainframe logs (*"ROUTING PACKETS: OSLO → TOKYO → ORBITAL-7"*), `ACCESS GRANTED` flash banners, and synthesized retro PipeWire hacker sound effects. Because organizing spreadsheets should feel like hacking the Gibson.

![Finder-style columns with Inspector and Quick Actions](docs/columns.png)

![Storage as a treemap mosaic — the 30 GB culprit has nowhere to hide](docs/storage.png)

![Hollywood Mode: completely unnecessary, deeply satisfying](docs/hollywood.png)

---

## How Hylla compares

| Capability | **Hylla** | macOS Finder | Windows Explorer | Omarchy Folio | Bloom |
| --- | :---: | :---: | :---: | :---: | :---: |
| Finder Columns + Tabs + Split Pane | **Yes** | Columns/Tabs | Tabs | Columns/Split | Yes |
| Natural-language search + PDF/Office/OCR | **Yes** | Spotlight | Slow | No | No |
| Hardware-aware Disk + Cloud Volume cards | **Yes** | No | No | No | No |
| 1-click Browser OAuth Cloud + Tailnet + SMB/SFTP | **Yes (opt-in)** | Partial | OneDrive | Partial | Partial |
| Universal Archive Browser (incl. split `.r00` RAR) | **Yes** | No | Basic | Preview | ZIP |
| Batch Rename (Regex/Sequence) & Workspaces | **Yes** | Basic | No | No | Yes |
| Storage Treemap + Screenshot-safe Duplicates | **Yes** | No | No | No | Treemap |
| Command Palette (`Ctrl+Shift+P`) | **Yes** | No | No | No | No |
| Native C++ / Qt 6 + Live Omarchy Themes | **Yes** | macOS only | Windows only | Yes | macOS only |
| Synthesized Retro Hacker Hollywood Mode | **Obviously** | No | No | No | No |

---

## Install

### Arch Linux & Omarchy (3-second prebuilt package — no compiling)

```bash
sudo pacman -U https://github.com/trollieske/hylla/releases/download/v2.0.0/hylla-2.0.0-1-x86_64.pkg.tar.zst
```

### Build from PKGBUILD (x86_64 & aarch64)

```bash
git clone --depth 1 https://github.com/trollieske/hylla /tmp/hylla && cd /tmp/hylla/packaging/aur && makepkg -si && rm -rf /tmp/hylla
```

### Build directly from source

Everything Hylla needs is already on a standard Omarchy install:

```bash
git clone https://github.com/trollieske/hylla && cd hylla
bin/build
cmake --install build --prefix ~/.local   # or: sudo cmake --install build --prefix /usr
```

### Quick Search Popup (`hylla --quick`) & File Chooser (`hylla --chooser`)

```bash
hylla ~/Documents                                    # open a folder
hylla --query "pdfs from last week over 2 mb"        # jump straight to a search
hylla --section storage                              # open the disk mosaic
hylla --quick                                        # Spotlight-style floating search
hylla --chooser                                      # print selected path to stdout
```

![Quick Search popup over whatever you are doing](docs/quick.png)

---

## Keyboard shortcuts

Press **`?`** anywhere in Hylla for the full cheat sheet, or **`Ctrl+Shift+P`** to run any command by name.

| Shortcut | Action |
| --- | --- |
| `↑` `↓` `←` `→` | Navigate seamlessly across Columns, List, or Grid |
| `Space` | Quick Look (images, video, audio, PDFs, text) |
| `Return` | Open file, enter folder, or browse archive |
| `/` or `Ctrl+F` | Plain-English / Norwegian search |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+3` | Grid / List / Columns view |
| `Ctrl+T` / `Ctrl+W` / `Ctrl+Tab` | New tab / Close tab / Next tab |
| `Ctrl+Alt+N` | Toggle side-by-side Split Pane |
| `Ctrl+L` | Edit path inline in the bottom Path Bar |
| `Ctrl+K` | Connect to server (SMB, SFTP, WebDAV, FTP) |
| `Ctrl+Shift+P` | Command Palette (batch rename, workspaces, actions) |
| `Ctrl+,` | Settings (General, Network & Cloud, Search, Sidebar, Library) |
| `F2` | Inline rename (1 file) or Batch Rename (2+ selected) |
| `Ctrl+C` / `Ctrl+X` / `Ctrl+V` | Copy / Cut / Paste |
| `Ctrl+Z` | Undo last move, copy, rename, new folder, or trash |
| `Delete` | Move selection to Trash (never permanently deletes) |
| `Ctrl+H` | Toggle hidden dotfiles |
| `Ctrl+P` | Pin current folder to Favorites |
| `I` | Toggle Inspector & Quick Actions |
| `T` / `D` / `C` | Storage Map / Duplicates / Clean Up |
| `Ctrl+Shift+H` | Toggle **Hollywood Mode** 🎬 |
| `?` / `Q` | Shortcuts overlay / Quit |

---

## Plain-English & Norwegian Search

| Query | What Hylla understands |
| --- | --- |
| `pdfs from last week over 2 mb` | PDFs modified in the last 7 days, > 2 MB |
| `screenshots over 1 mb` | Screenshots only, > 1 MB |
| `bilder fra i fjor` | Images from the last year |
| `faktura` / `leiekontrakt` / `budsjett` | Bilingual concept search (matches invoices, leases, budgets, etc.) |
| `from github` | Downloads with `user.xdg.origin.url` from `github.com` |
| `pdfs not screenshots` / `"board deck" -draft` | Quoted exact phrases & exclusions |
| `oldest pdfs` / `largest videos in downloads` | Filters + automatic sort order |

![Search understood as removable chips](docs/search.png)

---

## Building & Testing

```bash
bin/build     # CMake release build into build/
bin/test      # Builds and runs all 45 automated tests offscreen (zero network, zero user files)
```

---

## Feedback & Contact

Thank you for trying **Hylla**! If you enjoy it — or have ideas, bug reports, or praise — feel free to send a note to **tomerik@larsendatasupport.no** or open an issue on GitHub.

## License

MIT — see [LICENSE](LICENSE).
