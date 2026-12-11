# Handover

Everything a next agent needs to keep working on Hylla. Read the
`omarchy-make-app` skill first (and `templates.md`, `patterns.md`) — this app is
built to it: C++ and Qt Quick, one window, keyboard first, following the
desktop's theme, language and rounding, tested offscreen on every change.

## What it is and where it is

- **Hylla**, a file manager for Omarchy: shelves for every kind of file, a
  plain-English search that reads inside documents and screenshots, a disk
  mosaic, duplicates and clean up that only ever use the trash, and the habits
  a file manager needs (cut/copy/paste, undo, drag and drop, favorites,
  Computer with every volume, columns).
- Source: `~/Work/shelf` (the directory is still called *shelf*; the app, the
  binary, the package and the `.desktop` id are all **hylla**). GitHub:
  `trollieske/hylla`, MIT.
- Current state: **1.9.0**, **45 tests** in `bin/test`, released on GitHub,
  installed for this user with `cmake --install build --prefix ~/.local`.

## The loop

```bash
bin/build                                  # cmake into build/
bin/test                                   # builds, then ctest offscreen
omarchy agent look app -- ./build/hylla    # draws the window offscreen, prints the PNG
omarchy agent look app --keys "1 Space" -- ./build/hylla    # press keys first
omarchy agent look app -- ./build/hylla /etc                # open a folder
omarchy agent look app -- ./build/hylla --query "pdfs over 2 mb"
/usr/lib/qt6/bin/qmllint --unqualified disable src/*.qml    # before every build
cmake --install build --prefix ~/.local    # put it in the launcher
```

Never run the window from a shell without the look harness; it never returns.

Useful flags for the app itself: `hylla <folder>`, `--query "<words>"`,
`--section <name>` (home, recents, images, videos, music, documents, archives,
apps, downloads, screenshots, large, storage, trash, duplicates, cleanup,
computer), `--quick`, `--version`, `--help`.

## Repo map

```text
src/main.cpp            window setup, image providers, pinch filter, CLI, look hook
src/backend.{h,cpp}     everything: index, sections, filters, actions, tasks   (the big one)
src/library.{h,cpp}     Entry, Category, Filter, FileModel (roles, sorting, fuzzy retry)
src/scanner.{h,cpp}     library walk, .desktop applications, trash, folder listing
src/searchquery.{h,cpp} the search grammar: chips, concepts, dates, sizes, folders
src/textindex.{h,cpp}   the words inside files (pdf/docx/odt/…/screenshots) + cache
src/thumbnails.{h,cpp}  async image/ffmpeg/pdf thumbnails, app icons
src/assistant.{h,cpp}   optional model that turns a sentence into a Filter
src/theme.{h,cpp}       Omarchy palette + Hyprland rounding        (template, unchanged)
src/translator.{h,cpp}  Omarchy language, JSON catalogs            (template, unchanged)
src/style/Style.qml     derived colors, radius (min 12), category colors, onColor()
src/*.qml               Main, Sidebar, HomeView, FilesView, FileCard, FileRow,
                        MillerView (columns), StorageView, ComputerView,
                        DuplicatesView, CleanupView, Inspector, QuickLook, Player,
                        WelcomeView, QuickWindow, AppMenu/AppMenuItem/AppMenuSeparator,
                        Glyph (path icons), icons.js
src/i18n/{en,no}.json   every string; scripts/i18n-sync.py keeps them in step
tests/hylla_tests.cpp   the 44 tests
docs/                   screenshots used by the README (regenerate, never hand-edit)
packaging/aur/          AUR PKGBUILD + .SRCINFO + how to push it
ci/                     the GitHub workflow, kept aside (the publishing token had no
                        workflow scope); move it to .github/workflows/ when possible
```

## How it works

- **One `Backend` QObject** is the whole app: it owns a `FileModel`, scans the
  library on a worker thread (`QtConcurrent` + `QEventLoopLocker`), keeps the
  entries, builds sections and filters, runs the file operations, and exposes
  state as `Q_PROPERTY … NOTIFY` plus `Q_INVOKABLE` actions. QML never does
  file work.
- **Sections** (`setSection`) pick a base `Filter` (category, folder, trash,
  large, …). A search adds constraints on top: type, size, dates, folder,
  source, exclusions, quoted phrases, concepts (`writing` → writ|text|note|…),
  and remembered hints. `FileModel` filters, sorts and ranks (name matches
  first). If nothing matches as spelled, it retries once with one letter
  wrong/added/missing (`Filter::fuzzy`).
- **The text index** (`textindex.cpp`) reads the words inside files once each —
  pdf via `pdftotext`, office via `bsdtar` + XML, screenshots via `tesseract` —
  caches them in `~/.cache/hylla/text/`, and the backend merges them into
  entries so search finds them.
- **Browsing** is separate from the library: `navigate()`/`openFolder()` list a
  folder live. `m_history` + `m_forward` + `m_cameFrom` drive Back, Forward and
  the return to the section a folder was opened from; `goUp()` is Alt+Up.
- **File operations** go through our own transfer engine (`startTransfer`):
  a move on one filesystem is a rename, anything else copies with a byte
  counter, a progress signal, a cancel flag, and a clash check that refuses to
  overwrite. `gio trash` moves things to the trash; `gio trash --restore` brings
  them back. Every operation records one undo step (`Ctrl+Z`).
- **Drag and drop** is `Drag.Internal` (platform drags stop QML from drawing a
  visual): the card carries the drag, a tiny invisible proxy keeps
  `drag.active`, and the ghost chip is positioned by hand in
  `onPositionChanged`. Every drop target carries `dropPath`; the target under
  the pointer is found by walking the window's items
  (`Backend::dropTargetAt`), not by trusting `DropArea.containsDrag`. What is
  dragged is remembered (`setDragPaths`) because an internal drop does not
  always carry URLs.
- **Settings** live in `~/.config/hylla/settings.ini` through `QSettings`:
  pins, searches, layout, card size, sort, columns, hidden columns, inspector,
  show hidden, search scope, search assistant provider/model/key.

## Extending it

- **A new kind of file**: add the suffix to `groups[]` in `library.cpp`.
- **A new search word or concept**: `typeWords[]` / `conceptWords[]` in
  `searchquery.cpp` (word → category or regex), then `scripts/i18n-sync.py`.
- **A new section**: a branch in `setSection()` + `sectionTitle()` + a base
  filter in `baseFilter()` + a `NavRow` in `Sidebar.qml`.
- **A new view**: a page in the `StackLayout` in `Main.qml` (index order:
  home 0, files 1, duplicates 2, cleanup 3, storage 4, computer 5) and a
  `m_view` value in `setSection()`.
- **A new action**: a `Q_INVOKABLE` on Backend that does the work off the GUI
  thread, a row in `fileMenu`/`backgroundMenu`, a test, a key in `Main.qml` and
  in the help list.
- **Every string** goes through `qsTr()`/`tr()`; the catalog test fails on any
  string that is not in `en.json`.

## Traps this app already paid for

Read these before touching QML; each one cost an hour at least once.

- **A function call inside a binding is evaluated once.** `property var x:
  backend.someInvokable()` never updates. Build the value when a NOTIFY signal
  fires (`Connections { function onViewChanged() { view.rebuild() } }`), as
  `MillerView` does.
- **A popup with its own background has no width.** Menu/Qt's Material style
  takes its implicit width from the background; replace the background and the
  menu collapses to its padding (a thin scrollbar). `AppMenu` measures its rows
  itself.
- **A menu row's `hovered` is never set by the popup.** Follow the pointer with
  a `HoverHandler` inside the row.
- **`Menu` items that are hidden still take space** — holes in the menu. Split
  into menus that only contain what applies instead.
- **`Drag.Automatic` hands the gesture to the platform**, after which QML gets
  no more mouse moves: the dragged item freezes. Use `Drag.Internal` and place
  the visual by hand. Any item under the pointer (the drag ghost!) stops the
  drop area underneath from seeing the drag — keep the ghost beside the
  pointer.
- **A `MouseArea` inside a `Flickable`/`ListView` loses its drag** unless it
  sets `preventStealing: true`.
- **`drop.urls` can be empty for an internal drag** — remember the paths.
- **Anchors inside a `Row`/`Column` (a positioner) do nothing**; the row gets
  zero height and the breadcrumbs become invisible. Use a RowLayout or a
  container Item.
- **`font.pixelSize` is an int**, so `11.5` fails to load the file.
- **`anchors.fill` inside a layout logs "undefined behaviour"** — wrap the
  overlay in an Item and anchor to that.
- **`kdialog`-free: dialogs are QML `Dialog`s**, and a field in a reusable
  dialog must take focus in `onOpened`.
- **Single-key shortcuts must be off while a text field has focus** —
  `win.typing` covers the search field and inline rename.
- **A folder has no size.** `sizeText` is empty for directories unless
  `sizeKnown` (Calculate size); the inspector says "Contains N items".
- **Theme radius is 0 on Omarchy's default** — `Style.radius` is
  `Math.max(12, theme.radius)` on purpose; small elements use
  `Style.smallRadius`.
- **qmlRegisterSingleton** via `src/style/qmldir` works at runtime; lint it with
  `qmllint src/*.qml` (not the singleton file itself).

## Publishing (where it stands)

- **GitHub releases**: `git tag vX.Y.Z && git push origin main && git push
  origin vX.Y.Z`, then `gh release create vX.Y.Z --title "Hylla X.Y"
  --notes "…"`. The README's screenshots must be regenerated from the demo
  home before a release that changes the UI (see below).
- **omarchy-pkgs**: the recipe is `pkgbuilds/hylla/` in a fork
  (`trollieske/omarchy-pkgs`, branch `hylla-recipe`, **one commit**, force-pushed
  on every release with the new `pkgver` and sha256). The PR (#5232) was
  **closed without a reason**; issue **#5466** asks how packages from outside
  the Omarchy team should be submitted, and whether a second file manager is
  wanted next to Folio. Until that is answered, nothing else can be done there.
- **AUR**: `packaging/aur/` holds the recipe and `.SRCINFO`; it builds with
  `makepkg` and passes the tests. Pushing needs the owner's SSH key:
  `git clone ssh://aur@aur.archlinux.org/hylla.git`, copy both files,
  `git commit && git push` (README in that folder).
- After every release: update the sha256 in `packaging/aur/PKGBUILD` **and**
  `.SRCINFO` (`makepkg --printsrcinfo > .SRCINFO`), and in the omarchy-pkgs
  recipe; verify with `makepkg -f` in both.

### Screenshots for the README

The demo home is `/tmp/shelf-demo/home` (fake pictures, PDFs, videos, download
sources). It is disposable: regenerate it if `/tmp` was cleaned — the
commands are the ones used to build it (ImageMagick gradients, ffmpeg test
clips, `user.xdg.origin.url` xattrs). Then:

```bash
DEMO=/tmp/shelf-demo/home
export HOME=$DEMO XDG_CONFIG_HOME=$DEMO/.config XDG_CACHE_HOME=$DEMO/.cache \
       XDG_DATA_HOME=$DEMO/.local/share XDG_STATE_HOME=$DEMO/.local/state
rm -rf $DEMO/.config/hylla
omarchy agent look app --size 1280x820 --after 6 --out docs/welcome.png -- ./build/hylla
mkdir -p $DEMO/.config/hylla && printf '[welcome]\ndone=true\n' > $DEMO/.config/hylla/settings.ini
omarchy agent look app --size 1280x820 --after 7 --out docs/home.png -- ./build/hylla
omarchy agent look app --after 7 --out docs/storage.png -- ./build/hylla --section storage
omarchy agent look app --after 6 --out docs/computer.png -- ./build/hylla --section computer
omarchy agent look app --keys "1" --after 7 --out docs/images.png -- ./build/hylla
omarchy agent look app --keys "6" --after 8 --out docs/apps.png -- ./build/hylla
omarchy agent look app --after 9 --out docs/search.png -- ./build/hylla --query "pdfs from last week over 2 mb"
omarchy agent look app --keys "/" --after 6 --out docs/suggestions.png -- ./build/hylla
omarchy agent look app --size 680x460 --after 7 --out docs/quick.png -- ./build/hylla --quick
printf '[General]\nlayout=columns\n[welcome]\ndone=true\n' > $DEMO/.config/hylla/settings.ini
omarchy agent look app --after 7 --out docs/columns.png -- ./build/hylla $DEMO/Documents
```

Never put the user's own files in a screenshot; check the result before
committing (`home.png`, `images.png` and `columns.png` are the ones that would
show them).

## Where the user's taste is

- Rounded, but not bubbly: `Style.radius` ≥ 12, cards and rows share it.
- No billboard on the home screen: one status line, then the library bar, then
  the shelves.
- Hover is a fade, never a colour swap (an opaque colour turning translucent
  blinks).
- The columns view, the drop ring and the drag ghost are the three things that
  made it feel like a real file manager — keep them working.

## Roadmap, in the user's order

1. **Drag out to other programs** (Alt-drag, an `Drag.Automatic` variant), since
   the internal drag cannot leave the window.
2. **AUR push** and following up issue #5466.
3. Column widths remembered per folder, new folder inside the columns view.
4. Anything else the user asks for; they test on the real machine and report
   precisely, and they care about polish over features.
