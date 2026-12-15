#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QFutureWatcher>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QSettings>
#include <QTimer>
#include <QSharedPointer>

#include <atomic>
#include <QStringList>
#include <QVariantList>
#include <QUrl>
#include <QVariantMap>
#include <QVector>

#include "library.h"

// One group of files that are the same file twice, or the same photo at two
// sizes; `kind` is "identical" or "similar".
struct DuplicateFile {
    QString path;
    QString name;
    qint64 size = 0;
};

struct DuplicateGroup {
    QString kind;
    QVector<DuplicateFile> files;
};

// The app's state and work: the library it has read, what the window is
// showing, the search that narrows it, and the actions that open, copy, trash
// and pin the user's files.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QAbstractListModel *files READ files CONSTANT)
    Q_PROPERTY(QString view READ view NOTIFY viewChanged)
    Q_PROPERTY(QString section READ section NOTIFY viewChanged)
    Q_PROPERTY(QString title READ title NOTIFY viewChanged)
    Q_PROPERTY(QString subtitle READ subtitle NOTIFY viewChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY viewChanged)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY viewChanged)
    Q_PROPERTY(bool folderLoading READ folderLoading NOTIFY viewChanged)
    Q_PROPERTY(QString downloadsPath READ downloadsPath CONSTANT)
    Q_PROPERTY(QString homePath READ homePath CONSTANT)
    Q_PROPERTY(QString query READ query NOTIFY queryChanged)
    Q_PROPERTY(QVariantList chips READ chips NOTIFY queryChanged)
    Q_PROPERTY(QString layout READ layout NOTIFY layoutChanged)
    Q_PROPERTY(int cardSize READ cardSize NOTIFY layoutChanged)
    Q_PROPERTY(QString sortKey READ sortKey NOTIFY layoutChanged)
    Q_PROPERTY(bool sortDescending READ sortDescending NOTIFY layoutChanged)
    Q_PROPERTY(QString sortLabel READ sortLabel NOTIFY layoutChanged)
    Q_PROPERTY(bool inspector READ inspector NOTIFY inspectorChanged)
    Q_PROPERTY(int selectedIndex READ selectedIndex NOTIFY selectedChanged)
    Q_PROPERTY(int fileCount READ fileCount NOTIFY indexChanged)
    Q_PROPERTY(QVariantMap current READ current NOTIFY selectedChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanChanged)
    Q_PROPERTY(int scanned READ scanned NOTIFY scanChanged)
    Q_PROPERTY(int totalFiles READ totalFiles NOTIFY indexChanged)
    Q_PROPERTY(QVariantList shelves READ shelves NOTIFY indexChanged)
    Q_PROPERTY(QVariantList recentFiles READ recentFiles NOTIFY indexChanged)
    Q_PROPERTY(QVariantList cleanup READ cleanup NOTIFY indexChanged)
    Q_PROPERTY(qint64 reclaimable READ reclaimable NOTIFY indexChanged)
    Q_PROPERTY(QString reclaimableText READ reclaimableText NOTIFY indexChanged)
    Q_PROPERTY(QVariantList duplicateGroups READ duplicateGroups NOTIFY duplicatesChanged)
    Q_PROPERTY(bool duplicateBusy READ duplicateBusy NOTIFY duplicatesChanged)
    Q_PROPERTY(QString duplicatesTotalText READ duplicatesTotalText NOTIFY duplicatesChanged)
    Q_PROPERTY(QVariantList pins READ pins NOTIFY pinsChanged)
    Q_PROPERTY(QString folder READ folder NOTIFY viewChanged)
    Q_PROPERTY(QString playingPath READ playingPath NOTIFY playingChanged)
    Q_PROPERTY(QString playingName READ playingName NOTIFY playingChanged)
    Q_PROPERTY(QString message READ message NOTIFY messageChanged)
    Q_PROPERTY(bool duplicatesScanned READ duplicatesScanned NOTIFY duplicatesChanged)
    Q_PROPERTY(bool readingImageText READ readingImageText NOTIFY textIndexChanged)
    Q_PROPERTY(qint64 libraryBytes READ libraryBytes NOTIFY indexChanged)
    Q_PROPERTY(QVariantList storageShelves READ storageShelves NOTIFY indexChanged)
    Q_PROPERTY(QVariantList largestFiles READ largestFiles NOTIFY indexChanged)
    Q_PROPERTY(qint64 lastFreedBytes READ lastFreedBytes NOTIFY lastFreedChanged)
    Q_PROPERTY(QString lastFreedText READ lastFreedText NOTIFY lastFreedChanged)
    Q_PROPERTY(int appCount READ appCount NOTIFY indexChanged)
    Q_PROPERTY(int trashCount READ trashCount NOTIFY indexChanged)
    Q_PROPERTY(QVariantList searches READ searches NOTIFY searchesChanged)
    Q_PROPERTY(bool welcome READ welcome NOTIFY welcomeChanged)
    Q_PROPERTY(QVariantList places READ places NOTIFY placesChanged)
    Q_PROPERTY(bool showHidden READ showHidden NOTIFY showHiddenChanged)
    Q_PROPERTY(QStringList clipboardPaths READ clipboardPaths NOTIFY clipboardChanged)
    Q_PROPERTY(bool clipboardCut READ clipboardCut NOTIFY clipboardChanged)
    Q_PROPERTY(QString undoLabel READ undoLabel NOTIFY undoChanged)
    Q_PROPERTY(bool searchEverywhere READ searchEverywhere NOTIFY searchScopeChanged)
    Q_PROPERTY(bool taskRunning READ taskRunning NOTIFY taskChanged)
    Q_PROPERTY(int taskProgress READ taskProgress NOTIFY taskChanged)
    Q_PROPERTY(QString taskLabel READ taskLabel NOTIFY taskChanged)
    Q_PROPERTY(QVariantMap columnWidths READ columnWidths NOTIFY columnsChanged)
    Q_PROPERTY(QStringList hiddenColumns READ hiddenColumns NOTIFY columnsChanged)
    Q_PROPERTY(bool inTrash READ inTrash NOTIFY viewChanged)
    Q_PROPERTY(qint64 diskTotal READ diskTotal NOTIFY indexChanged)
    Q_PROPERTY(qint64 diskFree READ diskFree NOTIFY indexChanged)
    // Opt-in Network shares (SMB/SFTP/WebDAV/FTP), Tailnet, and Cloud services.
    Q_PROPERTY(bool networkEnabled READ networkEnabled NOTIFY networkChanged)
    Q_PROPERTY(bool tailnetEnabled READ tailnetEnabled NOTIFY networkChanged)
    Q_PROPERTY(bool cloudEnabled READ cloudEnabled NOTIFY networkChanged)
    Q_PROPERTY(QVariantList networkLocations READ networkLocations NOTIFY networkChanged)
    Q_PROPERTY(QVariantList tailnetPeers READ tailnetPeers NOTIFY networkChanged)
    Q_PROPERTY(QVariantList cloudServices READ cloudServices NOTIFY networkChanged)
    Q_PROPERTY(bool networkBusy READ networkBusy NOTIFY networkChanged)
    Q_PROPERTY(bool rcloneAvailable READ rcloneAvailable NOTIFY networkChanged)
    Q_PROPERTY(bool cloudAuthRunning READ cloudAuthRunning NOTIFY cloudAuthChanged)
    Q_PROPERTY(QString cloudAuthStatus READ cloudAuthStatus NOTIFY cloudAuthChanged)
    // User UI preferences exposed in Settings.
    Q_PROPERTY(bool showPathBar READ showPathBar NOTIFY preferencesChanged)
    Q_PROPERTY(bool springLoaded READ springLoaded NOTIFY preferencesChanged)
    Q_PROPERTY(bool showSidebarCounts READ showSidebarCounts NOTIFY preferencesChanged)
    Q_PROPERTY(bool hollywoodMode READ hollywoodMode NOTIFY preferencesChanged)
    Q_PROPERTY(bool hollywoodSound READ hollywoodSound NOTIFY preferencesChanged)
    Q_PROPERTY(bool hideOfflineTailnet READ hideOfflineTailnet NOTIFY preferencesChanged)
    Q_PROPERTY(QStringList sidebarOrder READ sidebarOrder NOTIFY preferencesChanged)
    Q_PROPERTY(QStringList hiddenSidebarSections READ hiddenSidebarSections NOTIFY preferencesChanged)
    Q_PROPERTY(QVariantList remotePlaces READ remotePlaces NOTIFY placesChanged)
    // Universal Archive browser & saved Workspaces.
    Q_PROPERTY(QVariantMap archiveInfo READ archiveInfo NOTIFY archiveChanged)
    Q_PROPERTY(bool archiveBusy READ archiveBusy NOTIFY archiveChanged)
    Q_PROPERTY(QVariantList workspaces READ workspaces NOTIFY workspacesChanged)

public:
    // A test passes its own settings file and the folders it wants scanned, so
    // it never reads the machine's own library.
    explicit Backend(QObject *parent = nullptr, const QString &settingsFile = {}, const QStringList &roots = {},
                     bool applications = true, const QStringList &appDirectories = {});
    ~Backend() override;

    QAbstractListModel *files() const;
    QString view() const { return m_view; }
    QString section() const { return m_section; }
    QString title() const { return m_title; }
    QString subtitle() const { return m_subtitle; }
    bool canGoBack() const { return !m_history.isEmpty(); }
    bool canGoForward() const { return m_section == QLatin1String("folder") && !m_forward.isEmpty(); }
    bool folderLoading() const { return m_folderLoading; }
    QString downloadsPath() const;
    QString homePath() const;
    QString query() const { return m_query; }
    QVariantList chips() const { return m_chips; }
    QString layout() const { return m_layout; }
    int cardSize() const { return m_cardSize; }
    QString sortKey() const { return m_sortKey; }
    bool sortDescending() const { return m_descending; }
    QString sortLabel() const;
    bool inspector() const { return m_inspector; }
    int selectedIndex() const { return m_selected; }
    int fileCount() const;
    QVariantMap current() const { return m_current; }
    bool scanning() const { return m_scanning; }
    int scanned() const { return m_scanned; }
    int totalFiles() const { return int(m_all.size()); }
    QVariantList shelves() const { return m_shelves; }
    QVariantList recentFiles() const { return m_recent; }
    QVariantList cleanup() const { return m_cleanup; }
    qint64 reclaimable() const { return m_reclaimable; }
    QString reclaimableText() const;
    QVariantList duplicateGroups() const { return m_dupGroups; }
    bool duplicateBusy() const { return m_dupBusy; }
    bool duplicatesScanned() const { return m_duplicatesScanned; }
    bool readingImageText() const { return m_readingText; }
    qint64 libraryBytes() const { return m_libraryBytes; }
    QVariantList storageShelves() const { return m_storageShelves; }
    QVariantList largestFiles() const { return m_largest; }
    qint64 lastFreedBytes() const { return m_lastFreed; }
    QString lastFreedText() const;
    int appCount() const { return m_appCount; }
    int trashCount() const { return m_trashCount; }
    QVariantList searches() const { return m_searches; }
    bool welcome() const { return m_welcome; }
    QVariantList places() const { return m_places; }
    bool showHidden() const { return m_showHidden; }
    QStringList clipboardPaths() const { return m_clipboard; }
    bool clipboardCut() const { return m_clipboardCut; }
    QString undoLabel() const { return m_undoLabel; }
    bool searchEverywhere() const { return m_searchEverywhere; }
    bool taskRunning() const { return m_taskRunning; }
    int taskProgress() const { return m_taskProgress; }
    QString taskLabel() const { return m_taskLabel; }
    QVariantMap columnWidths() const { return m_columnWidths; }
    QStringList hiddenColumns() const { return m_hiddenColumns; }
    bool inTrash() const { return m_section == QLatin1String("trash"); }
    qint64 diskTotal() const { return m_diskTotal; }
    qint64 diskFree() const { return m_diskFree; }
    bool networkEnabled() const { return m_networkEnabled; }
    bool tailnetEnabled() const { return m_tailnetEnabled; }
    bool cloudEnabled() const { return m_cloudEnabled; }
    QVariantList networkLocations() const { return m_networkLocations; }
    QVariantList tailnetPeers() const { return m_tailnetPeers; }
    QVariantList cloudServices() const { return m_cloudServices; }
    bool networkBusy() const { return m_networkBusy; }
    bool rcloneAvailable() const;
    bool cloudAuthRunning() const { return m_cloudAuthRunning; }
    QString cloudAuthStatus() const { return m_cloudAuthStatus; }
    bool showPathBar() const { return m_showPathBar; }
    bool springLoaded() const { return m_springLoaded; }
    bool showSidebarCounts() const { return m_showSidebarCounts; }
    bool hollywoodMode() const { return m_hollywoodMode; }
    bool hollywoodSound() const { return m_hollywoodSound; }
    bool hideOfflineTailnet() const { return m_hideOfflineTailnet; }
    QStringList sidebarOrder() const { return m_sidebarOrder; }
    QStringList hiddenSidebarSections() const { return m_hiddenSidebarSections; }
    QVariantList remotePlaces() const { return m_remotePlaces; }
    QVariantMap archiveInfo() const { return m_archiveInfo; }
    bool archiveBusy() const { return m_archiveBusy; }
    QVariantList workspaces() const { return m_workspaces; }
    QString duplicatesTotalText() const;
    QVariantList pins() const { return m_pins; }
    QString folder() const { return m_folder; }
    QString playingPath() const { return m_playingPath; }
    QString playingName() const { return m_playingName; }
    QString message() const { return m_message; }

    // The library.
    Q_INVOKABLE void startScan();
    Q_INVOKABLE QString libraryRootsText() const;

    // What the window shows.
    Q_INVOKABLE void setSection(const QString &section);
    Q_INVOKABLE void goHome();
    Q_INVOKABLE void goBack();
    Q_INVOKABLE void goUp();
    Q_INVOKABLE void goForward();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE int childCount(const QString &path) const;
    Q_INVOKABLE void navigate(const QString &path);
    Q_INVOKABLE void navigateAndSelect(const QString &folderPath, const QString &itemPath);
    Q_INVOKABLE bool isRemotePath(const QString &path) const;
    Q_INVOKABLE bool isPathLoading(const QString &path) const;
    Q_INVOKABLE QVariantList pathBreadcrumbs(const QString &path) const;
    void openFolder(const QString &path, bool remember);
    Q_INVOKABLE void setQuery(const QString &query);
    Q_INVOKABLE void removeChip(int index);
    Q_INVOKABLE void clearQuery();
    Q_INVOKABLE void setLayout(const QString &layout);
    Q_INVOKABLE void cycleLayout();
    Q_INVOKABLE void zoom(int delta);
    Q_INVOKABLE void setCardSize(int size);
    Q_INVOKABLE void setShowPathBar(bool on);
    Q_INVOKABLE void setSpringLoaded(bool on);
    Q_INVOKABLE void setShowSidebarCounts(bool on);
    Q_INVOKABLE void setHollywoodMode(bool on);
    Q_INVOKABLE void setHollywoodSound(bool on);
    Q_INVOKABLE void setHideOfflineTailnet(bool on);
    Q_INVOKABLE void moveSidebarSection(int from, int to);
    Q_INVOKABLE void toggleSidebarSection(const QString &key);
    Q_INVOKABLE void resetSidebarOrder();
    Q_INVOKABLE void playHackerSfx(const QString &kind);
    Q_INVOKABLE void copyEmail(const QString &address);
    Q_INVOKABLE void cycleSort();
    Q_INVOKABLE void setSort(const QString &key);
    Q_INVOKABLE void setSortDescending(bool descending);
    Q_INVOKABLE void select(int row);
    Q_INVOKABLE void toggleInspector();
    Q_INVOKABLE void setInspector(bool on);
    Q_INVOKABLE void selectNext(int delta);

    // What the user does with a file.
    Q_INVOKABLE void open(int row);
    Q_INVOKABLE void openPath(const QString &path);
    Q_INVOKABLE void reveal(int row);
    Q_INVOKABLE void revealPath(const QString &path);
    Q_INVOKABLE void copyPaths(const QStringList &paths);
    // The clipboard a file manager needs: copy or cut here, paste there.
    Q_INVOKABLE void copyToClipboard(const QStringList &paths);
    Q_INVOKABLE void cutToClipboard(const QStringList &paths);
    Q_INVOKABLE void clearClipboard();
    Q_INVOKABLE void undo();
    Q_INVOKABLE void setSearchEverywhere(bool everywhere);
    Q_INVOKABLE void cancelTask();
    Q_INVOKABLE void setColumnWidth(const QString &key, int width);
    Q_INVOKABLE void toggleColumn(const QString &key);
    // A folder's size on request, counted in the background.
    Q_INVOKABLE void calculateSize(const QString &path);
    // "Open with": the programs that can take a file, and starting one with it.
    Q_INVOKABLE QVariantList appsForOpening() const;
    Q_INVOKABLE void openWith(const QString &desktopPath, const QString &filePath);
    Q_INVOKABLE void revealInFileManager(int row);
    Q_INVOKABLE void copyPath(const QString &path);
    Q_INVOKABLE void trashPaths(const QStringList &paths);
    Q_INVOKABLE void trashCurrent();
    Q_INVOKABLE void clearMessage();
    Q_INVOKABLE void pinPath(const QString &path);
    Q_INVOKABLE void unpin(const QString &path);
    Q_INVOKABLE void movePin(int from, int to);
    Q_INVOKABLE void pinSelected();
    // Starts a native Wayland/OS drag so files can be dropped into other apps
    // (browser, mail, chat, another file manager).
    Q_INVOKABLE void startExternalDrag(QObject *window, const QStringList &paths);
    // Snapshot and restore the active view state for browser-style tabs.
    Q_INVOKABLE QVariantMap snapshotState() const;
    Q_INVOKABLE void restoreState(const QVariantMap &state);

    // Duplicates and clean up.
    Q_INVOKABLE void scanDuplicates();
    // The library as rectangles: each file's area is its share of the whole,
    // laid out to be as square as a mosaic allows.
    Q_INVOKABLE QVariantList treemap(qreal width, qreal height) const;
    Q_INVOKABLE void zoomBy(qreal factor);
    Q_INVOKABLE void newFolder();
    Q_INVOKABLE bool createFolderIn(const QString &parentPath, const QString &name);
    Q_INVOKABLE QVariantList subfolders(const QString &path) const;
    Q_INVOKABLE bool renamePath(const QString &path, const QString &newName);
    Q_INVOKABLE void pasteInto(const QString &folder);
    // Dropping files on a folder: the move or the copy a file manager is
    // expected to do, with nothing overwritten by surprise.
    Q_INVOKABLE void movePaths(const QStringList &sources, const QString &destination);
    Q_INVOKABLE void copyPathsTo(const QStringList &sources, const QString &destination);
    Q_INVOKABLE void addFavorite();
    // A folder dropped on the favorites pins itself; a file pins the folder it
    // lives in.
    Q_INVOKABLE void pinDropped(const QStringList &paths);
    Q_INVOKABLE bool isFolder(const QString &path) const;
    // What a drop carries, as paths: a drag from this app or from any other.
    Q_INVOKABLE QStringList localPaths(const QVariantList &urls) const;
    // Which drop target is under a point in the window: found by where things
    // are, not by trusting the platform's drag delivery.
    Q_INVOKABLE QString dropTargetAt(QObject *window, qreal x, qreal y) const;
    // What a drop carries. An internal drag does not always hand its URLs over
    // with the drop, so the paths are remembered when the drag starts and used
    // when the drop has none.
    Q_INVOKABLE void setDragPaths(const QStringList &paths);
    Q_INVOKABLE QStringList dropSources(const QVariantList &urls) const;
    // A folder's own contents as plain maps, for the columns view: one column
    // per folder in the chain.
    Q_INVOKABLE QVariantList listing(const QString &path) const;
    Q_INVOKABLE QVariantList folderChain() const;
    // Groups and entries for the columns view when looking at a shelf or
    // search rather than a single folder on disk.
    Q_INVOKABLE QVariantList columnGroups() const;
    Q_INVOKABLE QVariantList columnEntries(const QString &folderFilter) const;
    // A terminal in a folder, packed archives, unpacked archives, and the
    // trash: the things a file manager is expected to do with a right click.
    Q_INVOKABLE void openTerminal(const QString &folder);
    Q_INVOKABLE void compressPaths(const QStringList &paths);
    Q_INVOKABLE void extractArchive(const QString &path);
    Q_INVOKABLE bool isArchive(const QString &path) const;
    Q_INVOKABLE void inspectArchive(const QString &path, const QString &password = {});
    Q_INVOKABLE void extractArchiveWithOptions(const QString &path, bool intoSubfolder, const QString &password = {});
    Q_INVOKABLE void installArchiveToolsInTerminal();
    // Batch rename with live preview (replace, affix, sequence).
    Q_INVOKABLE QVariantList previewBatchRename(const QStringList &paths, const QString &mode, const QString &a,
                                                const QString &b, int startNumber = 1, int padWidth = 3,
                                                bool useRegex = false) const;
    Q_INVOKABLE int applyBatchRename(const QStringList &paths, const QString &mode, const QString &a,
                                     const QString &b, int startNumber = 1, int padWidth = 3,
                                     bool useRegex = false);
    // Saved Workspaces (tabs + split pane + layout presets).
    Q_INVOKABLE void saveWorkspace(const QString &name, const QVariantMap &state);
    Q_INVOKABLE void removeWorkspace(const QString &name);
    // Non-destructive Image Quick Actions (saved atomically beside original).
    Q_INVOKABLE void convertImage(const QString &path, const QString &format);
    Q_INVOKABLE void rotateImage(const QString &path, int degrees = 90);
    // Chooser mode (`hylla --chooser` / `--chooser-save`).
    Q_INVOKABLE void finishChooser(const QString &path);
    Q_INVOKABLE void cancelChooser();
    Q_INVOKABLE void restorePaths(const QStringList &paths);
    // What an outside model said a sentence means, applied locally.
    Q_INVOKABLE void applyAssistantFilter(const QVariantMap &filter, const QString &explanation);
    Q_INVOKABLE void clearAssistant();
    Q_INVOKABLE void showMessage(const QString &message) { setMessage(message); }

    // Searches kept for next time, by the name they were given.
    Q_INVOKABLE void saveSearch(const QString &name);
    Q_INVOKABLE void removeSearch(const QString &name);
    Q_INVOKABLE void openSearch(const QString &query);
    Q_INVOKABLE void refreshPlaces();
    Q_INVOKABLE void mountDevice(const QString &device);
    Q_INVOKABLE void ejectDevice(const QString &device);
    // Opt-in Network shares, Tailnet peers, and Cloud services.
    Q_INVOKABLE void setNetworkEnabled(bool on);
    Q_INVOKABLE void setTailnetEnabled(bool on);
    Q_INVOKABLE void setCloudEnabled(bool on);
    Q_INVOKABLE void refreshNetwork();
    Q_INVOKABLE void connectServer(const QString &uri, const QString &label = {});
    Q_INVOKABLE void removeServer(const QString &uri);
    Q_INVOKABLE void unmountLocation(const QString &target);
    Q_INVOKABLE void openNetworkLocation(const QString &uri, const QString &localPath = {});
    Q_INVOKABLE void openCloudService(const QString &kind, const QString &target);
    // One-click Cloud Drive setup via rclone (browser OAuth or credentials).
    Q_INVOKABLE void connectCloudOAuth(const QString &label, const QString &provider);
    Q_INVOKABLE void connectCloudCredentials(const QString &label, const QString &provider, const QString &url,
                                             const QString &user, const QString &password, const QString &otp = {});
    Q_INVOKABLE void cancelCloudAuth();
    Q_INVOKABLE void unmountCloudService(const QString &name);
    Q_INVOKABLE void removeCloudService(const QString &target);
    Q_INVOKABLE void installRcloneInTerminal();
    Q_INVOKABLE void checkRclone();
    Q_INVOKABLE void goToPath(const QString &path);
    Q_INVOKABLE void setShowHidden(bool show);
    Q_INVOKABLE void dismissWelcome();
    Q_INVOKABLE void showWelcome();
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void chooseKeep(int group, int file);
    Q_INVOKABLE void trashGroup(int group);
    Q_INVOKABLE void openCleanup(const QString &id);
    Q_INVOKABLE void trashCleanup(const QString &id);

    // Playback: the window owns the player, which starts only when a song is
    // first asked for, and the backend keeps the queue around it.
    Q_INVOKABLE void play(int row);
    Q_INVOKABLE void playNext(int delta);
    Q_INVOKABLE void setPlaying(const QString &path);

    Q_INVOKABLE QVariantMap detailsFor(int row) const;
    Q_INVOKABLE QString pathAt(int row) const;
    Q_INVOKABLE QVariantList rowsForPaths(const QStringList &paths) const;
    Q_INVOKABLE int rowForPath(const QString &path) const;
    Q_INVOKABLE QString sizeForPaths(const QStringList &paths) const;
    Q_INVOKABLE QString sizeText(qint64 bytes) const { return humanSize(bytes); }
    Q_INVOKABLE QString dateText(qint64 milliseconds) const { return humanDate(milliseconds); }
    Q_INVOKABLE QString fileName(const QString &path) const;
    Q_INVOKABLE QString parentFolder(const QString &path) const;
    Q_INVOKABLE QString urlFor(const QString &path) const { return QUrl::fromLocalFile(path).toString(); }

    // Rebuilds every string it made after the Omarchy language changed.
    void relanguage();

signals:
    void viewChanged();
    void queryChanged();
    void layoutChanged();
    void inspectorChanged();
    void selectedChanged();
    void scanChanged();
    void indexChanged();
    void duplicatesChanged();
    void pinsChanged();
    void playingChanged();
    void messageChanged();
    void textIndexChanged();
    void lastFreedChanged();
    void searchesChanged();
    void welcomeChanged();
    void placesChanged();
    void showHiddenChanged();
    void clipboardChanged();
    void undoChanged();
    void searchScopeChanged();
    void taskChanged();
    void columnsChanged();
    void networkChanged();
    void cloudAuthChanged();
    void cloudAuthSucceeded(const QString &name);
    void preferencesChanged();
    void archiveChanged();
    void workspacesChanged();
    void listingReady(const QString &path);
    void noDefaultApp(const QString &path, const QString &suffix);

private slots:
    void onUdisksChanged();

private:
    // One step back for the last thing done to the files, the way every file
    // manager has a Ctrl+Z.
    struct UndoOp {
        QString kind; // move, copy, rename, folder, compress, trash
        QStringList paths;
        QString destination;
        QString extra;
    };

    void applyView();
    void launchApp(const Entry &entry);
    void rememberUndo(const UndoOp &op, const QString &label);
    void indexImageTexts();
    void pruneDuplicates();
    void setEntryText(const QString &path, const QString &text);
    void rebuildPathIndex();
    void invalidateModelSource() { ++m_sourceRevision; }
    void refreshIndex();
    void recomputeDuplicates();
    void setMessage(const QString &message);
    void trash(const QStringList &paths);
    void removeFromLibrary(const QStringList &paths);
    void gotoCleanupAfterTrash();
    QString sectionTitle(const QString &section) const;
    Filter baseFilter() const;
    FileModel *model() const { return m_model; }

    FileModel *m_model = nullptr;
    enum class ModelSource { None, Library, Folder, Trash, Cleanup };
    ModelSource m_modelSource = ModelSource::None;
    quint64 m_sourceRevision = 1;
    quint64 m_loadedRevision = 0;
    QVector<Entry> m_all;
    QHash<QString, int> m_pathIndex;
    QVector<Entry> m_folderEntries;
    QVector<Entry> m_trashEntries;
    qint64 m_diskTotal = 0;
    qint64 m_diskFree = 0;
    QString m_view = QStringLiteral("home");
    QString m_section = QStringLiteral("home");
    bool m_folderLoading = false;
    quint64 m_folderLoadSeq = 0;
    QString m_pendingSelectPath;
    mutable QHash<QString, QPair<qint64, QVariantList>> m_listingCache;
    mutable QSet<QString> m_listingPending;
    QString m_folder;
    QStringList m_history; // the folders before this one, for Backspace
    // The section a folder was opened from, so Back returns there instead of
    // jumping to the home screen.
    QString m_cameFrom;
    QString m_query;
    QVariantList m_chips;
    QString m_title;
    QString m_subtitle;
    QString m_layout = QStringLiteral("columns");
    int m_cardSize = 220;
    QString m_sortKey = QStringLiteral("date");
    bool m_descending = true;
    bool m_inspector = true;
    int m_selected = 0;
    QVariantMap m_current;
    bool m_scanning = false;
    int m_scanned = 0;
    QVariantList m_shelves;
    QVariantList m_recent;
    QVariantList m_storageShelves;
    QVariantList m_largest;
    qint64 m_libraryBytes = 0;
    qint64 m_lastFreed = 0;
    int m_appCount = 0;
    int m_trashCount = 0;
    QVariantList m_searches;
    bool m_welcome = false;
    QVariantList m_places;
    QVariantList m_remotePlaces;
    bool m_networkEnabled = false;
    bool m_tailnetEnabled = false;
    bool m_cloudEnabled = false;
    bool m_networkBusy = false;
    bool m_cloudAuthRunning = false;
    QString m_cloudAuthStatus;
    QPointer<QProcess> m_cloudAuthProcess;
    QVariantList m_savedServers;
    QVariantList m_networkLocations;
    QVariantList m_tailnetPeers;
    QVariantList m_cloudServices;
    bool m_showPathBar = true;
    bool m_springLoaded = true;
    bool m_showSidebarCounts = true;
    bool m_hollywoodMode = false;
    bool m_hollywoodSound = true;
    bool m_hideOfflineTailnet = true;
    QStringList m_sidebarOrder;
    QStringList m_hiddenSidebarSections;
    QVariantMap m_archiveInfo;
    bool m_archiveBusy = false;
    QVariantList m_workspaces;
    bool m_showHidden = false;
    QStringList m_clipboard;
    bool m_clipboardCut = false;
    QStringList m_forward;

    QVector<UndoOp> m_undo;
    QString m_undoLabel;
    bool m_searchEverywhere = true;

    // A copy or a move that reports how far along it is, and can be stopped.
    struct TaskState {
        std::atomic_bool cancel{false};
    };
    void startTransfer(const QStringList &sources, const QString &destination, bool moveThem);
    bool m_taskRunning = false;
    int m_taskProgress = 0;
    QString m_taskLabel;
    QVariantMap m_columnWidths;
    QStringList m_dragPaths;
    QStringList m_hiddenColumns;
    QSharedPointer<TaskState> m_task;
    QVariantList m_cleanup;
    qint64 m_reclaimable = 0;
    struct CleanupList {
        QString id;
        QVector<Entry> entries;
    };
    QVector<CleanupList> m_cleanupLists;
    QVariantList m_dupGroups;
    QVector<DuplicateGroup> m_duplicates;
    QVector<int> m_keep;
    qint64 m_duplicatesBytes = 0;
    bool m_duplicatesScanned = false;
    bool m_dupBusy = false;
    QString m_cleanupTitle;
    QVariantMap m_assistant;
    QString m_assistantExplanation;
    QSharedPointer<QVector<Entry>> m_scanResult;
    QSharedPointer<QVector<DuplicateGroup>> m_dupResult;
    QVariantList m_pins;
    QString m_playingPath;
    QString m_playingName;
    QString m_message;
    QSettings m_settings;
    QStringList m_roots;
    bool m_applications = true;
    QStringList m_appDirectories;
    QFutureWatcher<void> m_scanWatcher;
    QFutureWatcher<void> m_dupWatcher;
    QFutureWatcher<void> m_textWatcher;
    bool m_readingText = false;
    QTimer *m_refilter = nullptr;
    QTimer *m_placesDebounce = nullptr;
};
