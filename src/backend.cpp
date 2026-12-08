#include "backend.h"

#include "ocr.h"
#include "scanner.h"
#include "searchquery.h"

#include <QCollator>
#include <QCryptographicHash>
#include <QDesktopServices>
#include <QDir>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QtConcurrent>

#include <algorithm>
#include <functional>

namespace {

constexpr qint64 kDay = 24 * 60 * 60 * 1000;

// Named one by one, so every title is a string a catalog can carry.
QString cardTitle(const char *id) {
    const QString key = QString::fromLatin1(id);
    if (key == QLatin1String("installers"))
        return Backend::tr("Old installers");
    if (key == QLatin1String("downloads"))
        return Backend::tr("Forgotten downloads");
    if (key == QLatin1String("screenshots"))
        return Backend::tr("Old screenshots");
    if (key == QLatin1String("videos"))
        return Backend::tr("Big old videos");
    return Backend::tr("Huge files");
}

QString defaultSettingsFile() {
    return QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation) + QStringLiteral("/settings.ini");
}

QString percentEncoded(const QString &path) {
    return QString::fromLatin1(QUrl::toPercentEncoding(path));
}

QString thumbOf(const Entry &entry) {
    if (entry.isApp)
        return entry.iconName.isEmpty() ? QString()
                                        : QStringLiteral("image://app/") + QString::fromLatin1(QUrl::toPercentEncoding(entry.iconName));
    switch (entry.category) {
    case Category::Images:
    case Category::Videos:
    case Category::Music:
        break;
    case Category::Documents:
        if (entry.suffix != "pdf")
            return {};
        break;
    default:
        return {};
    }
    return QStringLiteral("image://thumb/") + percentEncoded(entry.path);
}

QVariantMap fileMap(const Entry &entry, bool keep = false) {
    return {
        {QStringLiteral("path"), entry.path},
        {QStringLiteral("name"), entry.name},
        {QStringLiteral("folder"), entry.folder},
        {QStringLiteral("kind"), entry.isApp ? Backend::tr("App")
                                : entry.suffix.isEmpty() ? QStringLiteral("FILE") : entry.suffix.toUpper()},
        {QStringLiteral("sizeText"), entry.isApp ? QString() : humanSize(entry.size)},
        {QStringLiteral("dateText"), humanDate(entry.modified)},
        {QStringLiteral("thumb"), thumbOf(entry)},
        {QStringLiteral("keep"), keep},
    };
}

// Reads a media file's own header for what the inspector shows: pixels for a
// picture, and seconds for a video or a song.
QVariantMap mediaDetails(const QString &path, const QString &suffix) {
    QVariantMap details;
    if (QStringList{"mp4", "mkv", "mov", "webm", "avi", "m4v", "mpg", "mpeg", "ts", "wmv", "flv", "mp3", "flac", "ogg",
                    "opus", "m4a", "wav", "aac"}
            .contains(suffix)) {
        QProcess probe;
        probe.start(QStringLiteral("ffprobe"),
                    {"-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", path});
        if (probe.waitForFinished(4000) && probe.exitCode() == 0) {
            const QJsonObject root = QJsonDocument::fromJson(probe.readAllStandardOutput()).object();
            const QJsonObject format = root.value("format").toObject();
            bool ok = false;
            const double seconds = format.value("duration").toString().toDouble(&ok);
            if (ok && seconds > 0) {
                const int total = int(seconds + 0.5);
                details.insert(QStringLiteral("duration"),
                               QStringLiteral("%1:%2").arg(total / 60).arg(total % 60, 2, 10, QLatin1Char('0')));
            }
            const QString codec = format.value("format_long_name").toString();
            if (!codec.isEmpty())
                details.insert(QStringLiteral("format"), codec);
            const QJsonArray streams = root.value("streams").toArray();
            for (const QJsonValue &value : streams) {
                const QJsonObject stream = value.toObject();
                if (stream.value("codec_type").toString() != QLatin1String("video"))
                    continue;
                const int width = stream.value("width").toInt();
                const int height = stream.value("height").toInt();
                if (width > 0 && height > 0) {
                    details.insert(QStringLiteral("dimensions"),
                                   QStringLiteral("%1 × %2").arg(width).arg(height));
                }
                break;
            }
        }
        return details;
    }
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize size = reader.size();
    if (size.isValid() && !size.isEmpty())
        details.insert(QStringLiteral("dimensions"), QStringLiteral("%1 × %2").arg(size.width()).arg(size.height()));
    return details;
}

QString readTextPreview(const QString &path) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const QByteArray data = file.read(24 * 1024);
    return QString::fromUtf8(data);
}

quint64 differenceHash(const QString &path) {
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize size = reader.size();
    if (!size.isValid() || size.width() < 32 || size.height() < 32)
        return 0;
    reader.setScaledSize(QSize(9, 8));
    const QImage image = reader.read().convertToFormat(QImage::Format_Grayscale8);
    if (image.isNull())
        return 0;
    quint64 hash = 0;
    int bit = 0;
    for (int y = 0; y < 8; ++y) {
        for (int x = 0; x < 8; ++x) {
            if (qGray(image.pixel(x, y)) > qGray(image.pixel(x + 1, y)))
                hash |= quint64(1) << bit;
            ++bit;
        }
    }
    return hash;
}

int hamming(quint64 left, quint64 right) {
    return __builtin_popcountll(left ^ right);
}

} // namespace

Backend::Backend(QObject *parent, const QString &settingsFile, const QStringList &roots, bool applications,
                 const QStringList &appDirectories)
    : QObject(parent), m_model(new FileModel(this)),
      m_settings(settingsFile.isEmpty() ? defaultSettingsFile() : settingsFile, QSettings::IniFormat), m_roots(roots),
      m_applications(applications), m_appDirectories(appDirectories) {
    m_pins = m_settings.value(QStringLiteral("pins")).toList();
    m_layout = m_settings.value(QStringLiteral("layout"), QStringLiteral("grid")).toString();
    m_cardSize = m_settings.value(QStringLiteral("cardSize"), 220).toInt();
    m_sortKey = m_settings.value(QStringLiteral("sort"), QStringLiteral("date")).toString();
    m_descending = m_settings.value(QStringLiteral("descending"), true).toBool();
    m_inspector = m_settings.value(QStringLiteral("inspector"), true).toBool();
    if (m_layout != QLatin1String("list"))
        m_layout = QStringLiteral("grid");
    m_cardSize = qBound(140, m_cardSize, 360);

    connect(m_model, &FileModel::changed, this, &Backend::indexChanged);
    // While the text inside pictures is being read, a search redraws at most
    // every half second rather than once per picture.
    m_refilter = new QTimer(this);
    m_refilter->setSingleShot(true);
    m_refilter->setInterval(500);
    connect(m_refilter, &QTimer::timeout, this, [this] {
        if (!m_query.isEmpty())
            applyView();
    });
    startScan();
}

Backend::~Backend() {
    m_scanWatcher.waitForFinished();
    m_dupWatcher.waitForFinished();
    m_textWatcher.waitForFinished();
}

QAbstractListModel *Backend::files() const {
    return m_model;
}

int Backend::fileCount() const {
    return m_model->count();
}

QString Backend::reclaimableText() const {
    return humanSize(m_reclaimable);
}

QString Backend::duplicatesTotalText() const {
    return humanSize(m_duplicatesBytes);
}

QString Backend::sortLabel() const {
    if (m_sortKey == QLatin1String("name"))
        return m_descending ? tr("Name, Z to A") : tr("Name, A to Z");
    if (m_sortKey == QLatin1String("size"))
        return m_descending ? tr("Size, biggest first") : tr("Size, smallest first");
    if (m_sortKey == QLatin1String("kind"))
        return m_descending ? tr("Kind, Z to A") : tr("Kind, A to Z");
    return m_descending ? tr("Date, newest first") : tr("Date, oldest first");
}

QString Backend::libraryRootsText() const {
    QStringList pinned;
    for (const QVariant &pin : m_pins) {
        const QVariantMap map = pin.toMap();
        pinned.append(map.value(QStringLiteral("path")).toString());
    }
    return libraryRoots(pinned).join(QStringLiteral(", "));
}

void Backend::startScan() {
    if (m_scanning)
        return;
    QStringList pinned;
    for (const QVariant &pin : m_pins) {
        const QVariantMap map = pin.toMap();
        pinned.append(map.value(QStringLiteral("path")).toString());
    }
    const QStringList roots = m_roots.isEmpty() ? libraryRoots(pinned) : m_roots;
    m_scanning = true;
    m_scanned = 0;
    emit scanChanged();

    auto entries = QSharedPointer<QVector<Entry>>::create();
    m_scanResult = entries;
    QPointer<Backend> self(this);
    const bool withApplications = m_applications;
    const QStringList appDirectories = m_appDirectories;
    const QFuture<void> future = QtConcurrent::run([self, roots, entries, withApplications, appDirectories] {
        // Closing the window while the scan runs must not end the scan; the
        // app stays alive, windowless, until it is done.
        QEventLoopLocker locker;
        QVector<Entry> scanned = scanLibrary(roots, [self](int count) {
            if (!self)
                return;
            QMetaObject::invokeMethod(
                self,
                [self, count] {
                    if (!self)
                        return;
                    self->m_scanned = count;
                    emit self->scanChanged();
                },
                Qt::QueuedConnection);
        });
        // The applications this machine can launch are part of what it has,
        // and they come from the same .desktop entries the launcher reads.
        if (withApplications)
            scanned += scanApplications(QLocale().name(), appDirectories);
        *entries = scanned;
    });
    m_scanWatcher.setFuture(future);
    disconnect(&m_scanWatcher, nullptr, this, nullptr);
    connect(&m_scanWatcher, &QFutureWatcher<void>::finished, this, [this] {
        m_all = *m_scanResult;
        m_scanning = false;
        emit scanChanged();
        applyView();
        refreshIndex();
        indexImageTexts();
    });
}

// What the section alone shows, before the search narrows it further.
Filter Backend::baseFilter() const {
    Filter filter;
    if (m_section == QLatin1String("images"))
        filter.categories = {int(Category::Images)};
    else if (m_section == QLatin1String("videos"))
        filter.categories = {int(Category::Videos)};
    else if (m_section == QLatin1String("music"))
        filter.categories = {int(Category::Music)};
    else if (m_section == QLatin1String("documents"))
        filter.categories = {int(Category::Documents)};
    else if (m_section == QLatin1String("archives"))
        filter.categories = {int(Category::Archives)};
    else if (m_section == QLatin1String("apps"))
        filter.categories = {int(Category::Apps)};
    else if (m_section == QLatin1String("downloads"))
        filter.folderContains = QStringLiteral("Download");
    else if (m_section == QLatin1String("screenshots"))
        filter.screenshotsOnly = true;
    else if (m_section == QLatin1String("large"))
        filter.minSize = 100LL * 1000 * 1000;
    else if (m_section == QLatin1String("installers")) {
        filter.categories = {int(Category::Apps)};
        filter.installersOnly = true;
    }
    if (m_section == QLatin1String("folder"))
        filter.folder = QString(); // browsing is the folder's own listing
    return filter;
}

QString Backend::sectionTitle(const QString &section) const {
    if (section == QLatin1String("home"))
        return {};
    if (section == QLatin1String("images"))
        return tr("Images");
    if (section == QLatin1String("videos"))
        return tr("Videos");
    if (section == QLatin1String("music"))
        return tr("Music");
    if (section == QLatin1String("documents"))
        return tr("Documents");
    if (section == QLatin1String("archives"))
        return tr("Archives");
    if (section == QLatin1String("apps"))
        return tr("Apps");
    if (section == QLatin1String("downloads"))
        return tr("Downloads");
    if (section == QLatin1String("screenshots"))
        return tr("Screenshots");
    if (section == QLatin1String("large"))
        return tr("Large files");
    if (section == QLatin1String("installers"))
        return tr("Installers");
    if (section == QLatin1String("duplicates"))
        return tr("Duplicates");
    if (section == QLatin1String("cleanup"))
        return tr("Clean Up");
    if (section == QLatin1String("search"))
        return tr("Results");
    if (section == QLatin1String("folder"))
        return m_folder.section(QLatin1Char('/'), -1);
    if (section.startsWith(QStringLiteral("cleanup:")))
        return m_cleanupTitle.isEmpty() ? tr("Clean Up") : m_cleanupTitle;
    return tr("Recent");
}

void Backend::applyView() {
    m_chips.clear();
    FileModel *list = m_model;
    Filter filter = baseFilter();

    if (m_section == QLatin1String("folder")) {
        list->setEntries(m_folderEntries);
    } else if (m_section.startsWith(QStringLiteral("cleanup:"))) {
        // The card's own review list is already in the model.
    } else {
        list->setEntries(m_all);
    }

    if (!m_query.trimmed().isEmpty()) {
        const ParsedQuery parsed = parseSearchQuery(m_query);
        m_chips = parsed.chips;
        const Filter &search = parsed.filter;
        if (!search.categories.isEmpty())
            filter.categories = search.categories;
        if (!search.suffixes.isEmpty())
            filter.suffixes = search.suffixes;
        if (search.minSize >= 0)
            filter.minSize = search.minSize;
        if (search.maxSize >= 0)
            filter.maxSize = search.maxSize;
        if (search.after)
            filter.after = search.after;
        if (search.before)
            filter.before = search.before;
        if (!search.text.isEmpty())
            filter.text = search.text;
        if (!search.sources.isEmpty())
            filter.sources = search.sources;
        if (!search.hints.isEmpty())
            filter.hints = search.hints;
        if (search.screenshotsOnly)
            filter.screenshotsOnly = true;
    }

    list->setFilter(filter);
    // Applications read best by name; everything else by when it changed,
    // unless the user has picked a sort of their own.
    if (m_section == QLatin1String("apps") && m_sortKey == QLatin1String("date"))
        list->setSort(QStringLiteral("name"), false);
    else
        list->setSort(m_sortKey, m_descending);

    m_title = sectionTitle(m_section);
    if (m_view == QLatin1String("library") && m_section == QLatin1String("folder"))
        m_subtitle = m_folder;
    else if (m_section == QLatin1String("apps"))
        m_subtitle = tr("%n applications", "", list->count());
    else
        m_subtitle = tr("%n files", "", list->count()) + QStringLiteral(" · ") + humanSize(list->bytes());

    if (m_selected >= list->count())
        m_selected = qMax(0, list->count() - 1);
    emit viewChanged();
    emit queryChanged();
    emit layoutChanged();
    select(m_selected);
}

void Backend::refreshIndex() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    m_shelves.clear();
    m_recent.clear();
    m_cleanup.clear();
    m_cleanupLists.clear();
    m_reclaimable = 0;
    // A rescan invalidates what was found, so the next look starts over
    // rather than showing groups whose files may be gone.
    m_duplicates.clear();
    m_dupGroups.clear();
    m_duplicatesBytes = 0;
    m_duplicatesScanned = false;

    const Category categories[] = {Category::Images, Category::Videos, Category::Music,
                                   Category::Documents, Category::Archives, Category::Apps};
    for (Category category : categories) {
        int count = 0;
        qint64 bytes = 0;
        for (const Entry &entry : std::as_const(m_all)) {
            if (entry.category != category)
                continue;
            ++count;
            bytes += entry.size;
        }
        // Applications are counted, not weighed: a launcher entry has no size
        // of its own to add up.
        m_shelves.append(QVariantMap{
            {QStringLiteral("key"), categoryKey(category)},
            {QStringLiteral("label"), categoryLabel(category)},
            {QStringLiteral("count"), count},
            {QStringLiteral("countText"), category == Category::Apps ? tr("%n apps", "", count) : tr("%n files", "", count)},
            {QStringLiteral("sizeText"), category == Category::Apps ? QString() : humanSize(bytes)},
            {QStringLiteral("bytes"), bytes},
            {QStringLiteral("category"), int(category)},
        });
    }

    QVector<Entry> recent;
    recent.reserve(m_all.size());
    for (const Entry &entry : std::as_const(m_all))
        if (!entry.isApp && !thumbOf(entry).isEmpty())
            recent.append(entry);
    std::sort(recent.begin(), recent.end(), [](const Entry &a, const Entry &b) { return a.added > b.added; });
    if (recent.size() > 14)
        recent.resize(14);
    for (const Entry &entry : std::as_const(recent))
        m_recent.append(fileMap(entry));

    struct Card {
        const char *id;
        const char *icon;
        std::function<bool(const Entry &)> match;
    };
    const Card cards[] = {
        {"installers", "app",
         [now](const Entry &entry) {
             static const QSet<QString> installers{"appimage", "deb", "rpm", "exe", "msi", "dmg", "pkg", "run", "snap",
                                                   "flatpakref"};
             return installers.contains(entry.suffix) && entry.modified < now - 30 * kDay;
         }},
        {"downloads", "download",
         [now](const Entry &entry) {
             return entry.folder.contains(QStringLiteral("Download"), Qt::CaseInsensitive) && entry.size > 500 * 1000
                 && entry.modified < now - 60 * kDay;
         }},
        {"screenshots", "screenshot",
         [now](const Entry &entry) { return isScreenshot(entry) && entry.modified < now - 30 * kDay; }},
        {"videos", "video",
         [now](const Entry &entry) {
             return entry.category == Category::Videos && entry.size > 100LL * 1000 * 1000 && entry.modified < now - 180 * kDay;
         }},
        {"large", "archive",
         [](const Entry &entry) { return entry.size > 500LL * 1000 * 1000; }},
    };
    for (const Card &card : cards) {
        QVector<Entry> entries;
        qint64 bytes = 0;
        for (const Entry &entry : std::as_const(m_all)) {
            if (!card.match(entry))
                continue;
            entries.append(entry);
            bytes += entry.size;
        }
        if (entries.isEmpty())
            continue;
        std::sort(entries.begin(), entries.end(), [](const Entry &a, const Entry &b) { return a.size > b.size; });
        m_cleanupLists.append({QString::fromLatin1(card.id), entries});
        m_cleanup.append(QVariantMap{
            {QStringLiteral("id"), QString::fromLatin1(card.id)},
            {QStringLiteral("title"), cardTitle(card.id)},
            {QStringLiteral("icon"), QString::fromLatin1(card.icon)},
            {QStringLiteral("count"), int(entries.size())},
            {QStringLiteral("countText"), tr("%n files", "", int(entries.size()))},
            {QStringLiteral("bytes"), bytes},
            {QStringLiteral("sizeText"), humanSize(bytes)},
        });
    }

    for (const QVariant &card : std::as_const(m_cleanup))
        m_reclaimable += card.toMap().value(QStringLiteral("bytes")).toLongLong();
    recomputeDuplicates();
    emit indexChanged();
}

void Backend::setSection(const QString &section) {
    if (section == m_section && m_query.isEmpty() && !section.startsWith(QStringLiteral("cleanup")))
        return;
    m_section = section;
    m_query.clear();
    m_folder.clear();
    m_cleanupTitle.clear();
    m_selected = 0;
    if (section == QLatin1String("home")) {
        m_view = QStringLiteral("home");
        m_title.clear();
        m_subtitle.clear();
        emit viewChanged();
        emit queryChanged();
        return;
    }
    if (section == QLatin1String("cleanup")) {
        m_view = QStringLiteral("cleanup");
        m_title = tr("Clean Up");
        m_subtitle = tr("What you can get back, and where it is");
        emit viewChanged();
        return;
    }
    if (section == QLatin1String("duplicates")) {
        m_view = QStringLiteral("duplicates");
        m_title = tr("Duplicates");
        m_subtitle = tr("The same file twice, and look-alike photos");
        emit viewChanged();
        if (m_duplicates.isEmpty())
            scanDuplicates();
        return;
    }
    m_view = QStringLiteral("library");
    applyView();
}

void Backend::goHome() {
    setSection(QStringLiteral("home"));
}

void Backend::goBack() {
    // The back arrow means one thing: whatever is one step up from here. A
    // folder goes to the folder it was opened from, then to its parent; the
    // cards of a clean up review go back to the cards; everything else goes
    // home. A back arrow that does nothing is worse than no arrow at all.
    if (m_section == QLatin1String("folder")) {
        if (!m_history.isEmpty()) {
            openFolder(m_history.takeLast(), false);
            return;
        }
        const QString parent = QFileInfo(m_folder).absolutePath();
        if (!m_folder.isEmpty() && parent != m_folder && QFileInfo(parent).isDir() && parent != QDir::homePath())
            openFolder(parent, false);
        else
            goHome();
        return;
    }
    if (m_section.startsWith(QStringLiteral("cleanup:"))) {
        setSection(QStringLiteral("cleanup"));
        return;
    }
    if (m_view != QLatin1String("home"))
        goHome();
}

void Backend::navigate(const QString &path) {
    const QFileInfo info(path);
    if (!info.isDir()) {
        openPath(path);
        return;
    }
    openFolder(info.absoluteFilePath(), true);
}

void Backend::openFolder(const QString &clean, bool remember) {
    m_folderEntries = readFolder(clean);
    if (remember && !m_folder.isEmpty() && m_folder != clean) {
        m_history.append(m_folder);
        if (m_history.size() > 64)
            m_history.removeFirst();
    }
    m_folder = clean;
    m_section = QStringLiteral("folder");
    m_view = QStringLiteral("library");
    m_cleanupTitle.clear();
    m_query.clear();
    m_selected = 0;
    m_model->setEntries(m_folderEntries);
    applyView();
}

void Backend::setQuery(const QString &query) {
    if (m_query == query)
        return;
    m_query = query;
    if (!query.trimmed().isEmpty() && m_view == QLatin1String("home")) {
        m_view = QStringLiteral("library");
        m_section = QStringLiteral("search");
    } else if (!query.trimmed().isEmpty() && m_view == QLatin1String("duplicates")) {
        m_view = QStringLiteral("library");
        m_section = QStringLiteral("search");
    }
    if (m_view == QLatin1String("library"))
        applyView();
    else
        emit queryChanged();
}

void Backend::removeChip(int index) {
    if (index < 0 || index >= m_chips.size())
        return;
    const QVariantMap chip = m_chips[index].toMap();
    const QString kind = chip.value(QStringLiteral("kind")).toString();
    // Taking a chip back out takes the words that made it out too, so the
    // search field and the window still say the same thing. Every chip carries
    // the words it was read from, which is what gets removed.
    const QString words = chip.value(QStringLiteral("words")).toString();
    if (kind == QLatin1String("text")) {
        m_query.clear();
    } else if (!words.isEmpty()) {
        QString query = m_query;
        query.remove(words, Qt::CaseInsensitive);
        m_query = query.simplified();
    } else {
        m_query.clear();
    }
    applyView();
}

void Backend::clearQuery() {
    if (m_query.isEmpty())
        return;
    m_query.clear();
    applyView();
}

void Backend::setLayout(const QString &layout) {
    if (layout != QLatin1String("grid") && layout != QLatin1String("list"))
        return;
    if (m_layout == layout)
        return;
    m_layout = layout;
    m_settings.setValue(QStringLiteral("layout"), m_layout);
    emit layoutChanged();
}

void Backend::zoom(int delta) {
    const int size = qBound(140, m_cardSize + delta, 360);
    if (size == m_cardSize)
        return;
    m_cardSize = size;
    m_settings.setValue(QStringLiteral("cardSize"), m_cardSize);
    emit layoutChanged();
}

void Backend::cycleSort() {
    const QStringList keys{"date", "name", "size", "kind"};
    int index = keys.indexOf(m_sortKey);
    if (m_descending && index >= 0) {
        m_descending = false;
    } else {
        m_descending = true;
        index = (index + 1) % keys.size();
        m_sortKey = keys[index];
    }
    m_settings.setValue(QStringLiteral("sort"), m_sortKey);
    m_settings.setValue(QStringLiteral("descending"), m_descending);
    m_model->setSort(m_sortKey, m_descending);
    emit layoutChanged();
    emit indexChanged();
}

void Backend::setSort(const QString &key) {
    if (key == m_sortKey)
        m_descending = !m_descending;
    else
        m_sortKey = key;
    m_settings.setValue(QStringLiteral("sort"), m_sortKey);
    m_settings.setValue(QStringLiteral("descending"), m_descending);
    m_model->setSort(m_sortKey, m_descending);
    emit layoutChanged();
    emit indexChanged();
}

QString Backend::fileName(const QString &path) const {
    return QFileInfo(path).fileName();
}

QString Backend::parentFolder(const QString &path) const {
    return QFileInfo(path).absolutePath();
}

QString Backend::pathAt(int row) const {
    return m_model->pathAt(row);
}

QVariantMap Backend::detailsFor(int row) const {
    const Entry *entry = m_model->entryAt(row);
    if (!entry)
        return {};
    QVariantMap map = fileMap(*entry);
    map.insert(QStringLiteral("isApp"), entry->isApp);
    if (entry->isApp) {
        map.insert(QStringLiteral("preview"), QStringLiteral("app"));
        map.insert(QStringLiteral("command"), entry->command);
        map.insert(QStringLiteral("comment"), entry->comment);
        map.insert(QStringLiteral("sizeText"), QString());
        map.insert(QStringLiteral("bytes"), qint64(0));
    }
    map.insert(QStringLiteral("modifiedText"), humanDate(entry->modified));
    map.insert(QStringLiteral("addedText"), humanDate(entry->added));
    if (!entry->isApp) {
        map.insert(QStringLiteral("sizeText"), humanSize(entry->size));
        map.insert(QStringLiteral("bytes"), entry->size);
    }
    map.insert(QStringLiteral("source"), entry->source);
    map.insert(QStringLiteral("isDir"), entry->isDir);
    map.insert(QStringLiteral("category"), categoryKey(entry->category));
    if (!entry->isApp)
        map.insert(QStringLiteral("preview"),
               entry->category == Category::Images ? QStringLiteral("image")
               : entry->category == Category::Videos ? QStringLiteral("video")
               : entry->category == Category::Music ? QStringLiteral("audio")
               : entry->suffix == QLatin1String("pdf") ? QStringLiteral("pdf")
               : QStringList{"txt", "md", "markdown", "json", "yaml", "yml", "toml", "ini", "conf", "log", "csv", "html",
                             "xml", "org", "rst", "tex"}
                       .contains(entry->suffix)
                   ? QStringLiteral("text")
                   : QStringLiteral("none"));
    const QVariantMap media = mediaDetails(entry->path, entry->suffix);
    for (auto it = media.begin(); it != media.end(); ++it)
        map.insert(it.key(), it.value());
    if (map.value(QStringLiteral("preview")).toString() == QLatin1String("text"))
        map.insert(QStringLiteral("text"), readTextPreview(entry->path));
    if (entry->category == Category::Images && !entry->text.isEmpty())
        map.insert(QStringLiteral("imageText"), entry->text.left(4000));
    return map;
}

QVariantList Backend::rowsForPaths(const QStringList &paths) const {
    QVariantList rows;
    for (int row = 0; row < m_model->count(); ++row) {
        const QString path = m_model->pathAt(row);
        if (paths.contains(path))
            rows.append(row);
    }
    return rows;
}

void Backend::select(int row) {
    const int count = m_model->count();
    if (count == 0) {
        m_selected = 0;
        m_current.clear();
        emit selectedChanged();
        return;
    }
    m_selected = qBound(0, row, count - 1);
    m_current = detailsFor(m_selected);
    emit selectedChanged();
}

void Backend::selectNext(int delta) {
    if (m_model->count() == 0)
        return;
    select(m_selected + delta);
}

void Backend::toggleInspector() {
    m_inspector = !m_inspector;
    m_settings.setValue(QStringLiteral("inspector"), m_inspector);
    emit inspectorChanged();
}

void Backend::setInspector(bool on) {
    if (m_inspector == on)
        return;
    m_inspector = on;
    m_settings.setValue(QStringLiteral("inspector"), m_inspector);
    emit inspectorChanged();
}

void Backend::setMessage(const QString &message) {
    m_message = message;
    emit messageChanged();
}

void Backend::clearMessage() {
    setMessage({});
}

void Backend::open(int row) {
    const Entry *entry = m_model->entryAt(row);
    if (entry && entry->isApp) {
        launchApp(*entry);
        return;
    }
    openPath(m_model->pathAt(row));
}

void Backend::launchApp(const Entry &entry) {
    // `gio launch` is what the launcher itself does with a .desktop file: it
    // reads it, honours its own keys, and starts what it names. An entry that
    // wants a terminal gets one from the desktop's own terminal command.
    const bool terminal = entry.suffix == QLatin1String("terminal");
    const QStringList program = terminal ? QStringList{QStringLiteral("xdg-terminal-exec")}
                                         : QStringList{QStringLiteral("gio"), QStringLiteral("launch")};
    QStringList arguments = terminal ? QStringList{} : QStringList{entry.path};
    if (terminal) {
        for (const QString &token : entry.command.split(QLatin1Char(' '), Qt::SkipEmptyParts))
            if (!token.startsWith(QLatin1Char('%')))
                arguments.append(token);
    }
    if (!QProcess::startDetached(program.first(), arguments))
        setMessage(tr("Couldn't start %1").arg(entry.name));
}

void Backend::openPath(const QString &path) {
    const QFileInfo info(path);
    if (info.isDir()) {
        navigate(path);
        return;
    }
    if (!info.exists()) {
        setMessage(tr("That file is gone"));
        return;
    }
    if (!QDesktopServices::openUrl(QUrl::fromLocalFile(path)))
        setMessage(tr("Nothing is set up to open %1").arg(info.fileName()));
}

void Backend::reveal(int row) {
    revealPath(m_model->pathAt(row));
}

void Backend::revealPath(const QString &path) {
    if (path.isEmpty())
        return;
    const QString folder = QFileInfo(path).absolutePath();
    if (!QProcess::startDetached(QStringLiteral("omarchy-launch-files"), {folder}))
        QDesktopServices::openUrl(QUrl::fromLocalFile(folder));
}

void Backend::copyPaths(const QStringList &paths) {
    if (paths.isEmpty())
        return;
    QStringList urls;
    for (const QString &path : paths)
        urls.append(QUrl::fromLocalFile(path).toString());
    QProcess copy;
    copy.start(QStringLiteral("wl-copy"), {"--type", "text/uri-list"});
    if (!copy.waitForStarted(2000))
        return;
    copy.write(urls.join(QLatin1Char('\n')).toUtf8());
    copy.closeWriteChannel();
    copy.waitForFinished(2000);
    setMessage(paths.size() == 1 ? tr("Copied the file") : tr("Copied %n files", "", int(paths.size())));
}

void Backend::copyPath(const QString &path) {
    if (path.isEmpty())
        return;
    QProcess copy;
    copy.start(QStringLiteral("wl-copy"));
    if (!copy.waitForStarted(2000))
        return;
    copy.write(path.toUtf8());
    copy.closeWriteChannel();
    copy.waitForFinished(2000);
    setMessage(tr("Copied the path"));
}

void Backend::trashPaths(const QStringList &paths) {
    trash(paths);
}

void Backend::trashCurrent() {
    const QString path = m_model->pathAt(m_selected);
    if (!path.isEmpty())
        trash({path});
}

void Backend::trash(const QStringList &paths) {
    QStringList existing;
    for (const QString &path : paths) {
        bool app = false;
        for (const Entry &entry : std::as_const(m_all))
            if (entry.path == path && entry.isApp)
                app = true;
        if (!app && QFileInfo::exists(path))
            existing.append(path);
    }
    if (existing.isEmpty())
        return;
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, existing](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            setMessage(tr("Couldn't move %n files to the trash", "", int(existing.size())));
            return;
        }
        removeFromLibrary(existing);
        setMessage(tr("Moved %n files to the trash", "", int(existing.size())));
    });
    process->start(QStringLiteral("gio"), QStringList{"trash", "--"} + existing);
}

void Backend::removeFromLibrary(const QStringList &paths) {
    const QSet<QString> gone(paths.begin(), paths.end());
    QVector<Entry> kept;
    kept.reserve(m_all.size());
    for (const Entry &entry : std::as_const(m_all))
        if (!gone.contains(entry.path))
            kept.append(entry);
    m_all = std::move(kept);

    // The folder being browsed is a live listing, and a clean up review list is
    // a copy, so both drop the trashed files themselves.
    QVector<Entry> folderKept;
    for (const Entry &entry : std::as_const(m_folderEntries))
        if (!gone.contains(entry.path))
            folderKept.append(entry);
    m_folderEntries = std::move(folderKept);
    for (CleanupList &list : m_cleanupLists) {
        QVector<Entry> listKept;
        for (const Entry &entry : std::as_const(list.entries))
            if (!gone.contains(entry.path))
                listKept.append(entry);
        list.entries = std::move(listKept);
    }

    m_model->removePaths(paths);
    refreshIndex();
    if (m_section.startsWith(QStringLiteral("cleanup:")))
        gotoCleanupAfterTrash();
    else
        applyView();
}

void Backend::gotoCleanupAfterTrash() {
    // The review list a clean up card opened may now be empty; go back to the
    // cards rather than show a pane with nothing in it.
    if (m_model->count() == 0)
        setSection(QStringLiteral("cleanup"));
}

void Backend::pinPath(const QString &path) {
    const QFileInfo info(path);
    const QString folder = info.isDir() ? info.absoluteFilePath() : info.absolutePath();
    for (const QVariant &pin : std::as_const(m_pins))
        if (pin.toMap().value(QStringLiteral("path")).toString() == folder)
            return;
    m_pins.append(QVariantMap{{QStringLiteral("path"), folder},
                              {QStringLiteral("name"), folder.section(QLatin1Char('/'), -1)}});
    m_settings.setValue(QStringLiteral("pins"), m_pins);
    emit pinsChanged();
    setMessage(tr("Pinned to the sidebar"));
    startScan();
}

void Backend::unpin(const QString &path) {
    for (int i = 0; i < m_pins.size(); ++i) {
        if (m_pins[i].toMap().value(QStringLiteral("path")).toString() != path)
            continue;
        m_pins.removeAt(i);
        m_settings.setValue(QStringLiteral("pins"), m_pins);
        emit pinsChanged();
        startScan();
        return;
    }
}

void Backend::pinSelected() {
    const QString path = m_model->pathAt(m_selected);
    if (path.isEmpty())
        pinPath(m_section == QLatin1String("folder") ? m_folder : QDir::homePath());
    else
        pinPath(QFileInfo(path).absolutePath());
}

// The words inside pictures, read in the background once per file and kept in
// a cache, so searching for what a screenshot says finds it.
void Backend::indexImageTexts() {
    if (m_readingText || !canReadImageText())
        return;
    QStringList images;
    for (const Entry &entry : std::as_const(m_all)) {
        if (entry.category != Category::Images)
            continue;
        if (!QStringList{"png", "jpg", "jpeg", "webp", "bmp", "tif", "tiff"}.contains(entry.suffix))
            continue;
        if (entry.size == 0 || entry.size > 25LL * 1000 * 1000)
            continue;
        images.append(entry.path);
        if (images.size() >= 4000)
            break;
    }
    if (images.isEmpty())
        return;

    m_readingText = true;
    emit textIndexChanged();
    QPointer<Backend> self(this);
    m_textWatcher.setFuture(QtConcurrent::run([self, images] {
        QEventLoopLocker locker;
        indexImageText(
            images,
            [self](const QString &path, const QString &text) {
                if (!self)
                    return;
                QMetaObject::invokeMethod(
                    self,
                    [self, path, text] {
                        if (self)
                            self->setEntryText(path, text);
                    },
                    Qt::QueuedConnection);
            },
            [self] { return self.isNull(); });
    }));
    disconnect(&m_textWatcher, nullptr, this, nullptr);
    connect(&m_textWatcher, &QFutureWatcher<void>::finished, this, [this] {
        m_readingText = false;
        emit textIndexChanged();
        if (!m_query.isEmpty())
            applyView();
    });
}

void Backend::setEntryText(const QString &path, const QString &text) {
    bool found = false;
    for (Entry &entry : m_all) {
        if (entry.path != path)
            continue;
        entry.text = text.left(40000);
        found = true;
        break;
    }
    if (!found)
        return;
    // A picture that now has words in it may belong in the results on screen,
    // but redrawing once per picture would be worse than a moment's wait.
    if (!m_query.isEmpty() && !m_refilter->isActive())
        m_refilter->start();
}

// ---------------------------------------------------------------- duplicates

void Backend::scanDuplicates() {
    if (m_dupBusy)
        return;
    m_dupBusy = true;
    emit duplicatesChanged();

    const QVector<Entry> entries = m_all;
    auto groups = QSharedPointer<QVector<DuplicateGroup>>::create();
    m_dupResult = groups;
    QFuture<void> future = QtConcurrent::run([entries, groups] {
        QEventLoopLocker locker;
        QHash<qint64, QVector<const Entry *>> bySize;
        for (const Entry &entry : entries)
            if (!entry.isDir && entry.size > 0)
                bySize[entry.size].append(&entry);

        // Identical files: same size, then the same SHA-256 of the contents.
        QHash<QString, QVector<DuplicateFile>> byHash;
        for (auto it = bySize.begin(); it != bySize.end(); ++it) {
            if (it.value().size() < 2)
                continue;
            for (const Entry *entry : std::as_const(it.value())) {
                QFile file(entry->path);
                if (!file.open(QIODevice::ReadOnly))
                    continue;
                QCryptographicHash hash(QCryptographicHash::Sha256);
                if (!hash.addData(&file))
                    continue;
                byHash[QString::fromLatin1(hash.result().toHex())].append({entry->path, entry->name, entry->size});
            }
        }
        for (auto it = byHash.begin(); it != byHash.end(); ++it) {
            if (it.value().size() < 2)
                continue;
            DuplicateGroup group{QStringLiteral("identical"), it.value()};
            groups->append(group);
        }

        // Look-alike photos: the same picture at two sizes, or a burst. A
        // difference hash survives a resize, so a handful of bits of distance
        // is the same photograph.
        struct Hashed {
            quint64 hash;
            DuplicateFile file;
        };
        QVector<Hashed> photos;
        for (const Entry &entry : entries) {
            if (entry.category != Category::Images || entry.size < 20 * 1000 || entry.size > 40LL * 1000 * 1000)
                continue;
            const quint64 hash = differenceHash(entry.path);
            if (!hash)
                continue;
            photos.append({hash, {entry.path, entry.name, entry.size}});
            if (photos.size() >= 4000)
                break;
        }
        QHash<quint64, QVector<int>> buckets;
        for (int i = 0; i < photos.size(); ++i)
            buckets[photos[i].hash >> 52].append(i);
        QSet<int> used;
        for (int i = 0; i < photos.size(); ++i) {
            if (used.contains(i))
                continue;
            QVector<DuplicateFile> alike{photos[i].file};
            const quint64 bucket = photos[i].hash >> 52;
            for (quint64 near = bucket > 1 ? bucket - 1 : 0; near <= bucket + 1 && near <= 0xfff; ++near) {
                const auto found = buckets.constFind(near);
                if (found == buckets.constEnd())
                    continue;
                for (int j : *found) {
                    if (j <= i || used.contains(j))
                        continue;
                    if (hamming(photos[i].hash, photos[j].hash) <= 6) {
                        alike.append(photos[j].file);
                        used.insert(j);
                    }
                }
            }
            if (alike.size() > 1) {
                used.insert(i);
                groups->append({QStringLiteral("similar"), alike});
            }
        }
    });
    m_dupWatcher.setFuture(future);
    disconnect(&m_dupWatcher, nullptr, this, nullptr);
    connect(&m_dupWatcher, &QFutureWatcher<void>::finished, this, [this] {
        m_duplicates = *m_dupResult;
        m_duplicatesScanned = true;
        m_dupBusy = false;
        recomputeDuplicates();
    });
}

void Backend::recomputeDuplicates() {
    m_keep.resize(m_duplicates.size());
    std::fill(m_keep.begin(), m_keep.end(), 0);
    m_dupGroups.clear();
    m_duplicatesBytes = 0;
    for (int i = 0; i < m_duplicates.size(); ++i) {
        const DuplicateGroup &group = m_duplicates[i];
        if (group.files.size() < 2)
            continue;
        QVariantList files;
        qint64 freeable = 0;
        for (int j = 0; j < group.files.size(); ++j) {
            const DuplicateFile &file = group.files[j];
            if (j != m_keep[i])
                freeable += file.size;
            files.append(QVariantMap{
                {QStringLiteral("path"), file.path},
                {QStringLiteral("name"), file.name},
                {QStringLiteral("sizeText"), humanSize(file.size)},
                {QStringLiteral("thumb"), QStringLiteral("image://thumb/") + percentEncoded(file.path)},
                {QStringLiteral("keep"), j == m_keep[i]},
                {QStringLiteral("index"), j},
            });
        }
        m_duplicatesBytes += freeable;
        m_dupGroups.append(QVariantMap{
            {QStringLiteral("group"), i},
            {QStringLiteral("kind"), group.kind},
            {QStringLiteral("kindLabel"), group.kind == QLatin1String("similar") ? tr("Look-alike photos") : tr("Identical files")},
            {QStringLiteral("count"), int(group.files.size())},
            {QStringLiteral("files"), files},
            {QStringLiteral("sizeText"), humanSize(freeable)},
        });
    }
    m_reclaimable = m_duplicatesBytes;
    for (const QVariant &card : std::as_const(m_cleanup))
        m_reclaimable += card.toMap().value(QStringLiteral("bytes")).toLongLong();
    emit duplicatesChanged();
    emit indexChanged();
}

void Backend::chooseKeep(int group, int file) {
    if (group < 0 || group >= m_keep.size() || group >= m_duplicates.size())
        return;
    if (file < 0 || file >= m_duplicates[group].files.size())
        return;
    m_keep[group] = file;
    recomputeDuplicates();
}

void Backend::trashGroup(int group) {
    if (group < 0 || group >= m_duplicates.size())
        return;
    const DuplicateGroup &duplicates = m_duplicates[group];
    QStringList paths;
    for (int i = 0; i < duplicates.files.size(); ++i)
        if (i != m_keep[group])
            paths.append(duplicates.files[i].path);
    if (paths.isEmpty())
        return;
    trash(paths);
    m_duplicates.removeAt(group);
    recomputeDuplicates();
}

void Backend::openCleanup(const QString &id) {
    for (const CleanupList &list : std::as_const(m_cleanupLists)) {
        if (list.id != id)
            continue;
        m_view = QStringLiteral("library");
        m_section = QStringLiteral("cleanup:") + id;
        m_query.clear();
        m_cleanupTitle.clear();
        for (const QVariant &card : std::as_const(m_cleanup)) {
            const QVariantMap map = card.toMap();
            if (map.value(QStringLiteral("id")).toString() == id)
                m_cleanupTitle = map.value(QStringLiteral("title")).toString();
        }
        m_model->setEntries(list.entries);
        m_selected = 0;
        applyView();
        return;
    }
}

void Backend::trashCleanup(const QString &id) {
    for (const CleanupList &list : std::as_const(m_cleanupLists)) {
        if (list.id != id)
            continue;
        QStringList paths;
        for (const Entry &entry : list.entries)
            paths.append(entry.path);
        trash(paths);
        return;
    }
}

// ---------------------------------------------------------------- playback

void Backend::play(int row) {
    const Entry *entry = m_model->entryAt(row);
    if (entry)
        setPlaying(entry->path);
}

void Backend::playNext(int delta) {
    QVector<int> songs;
    for (int row = 0; row < m_model->count(); ++row) {
        const Entry *entry = m_model->entryAt(row);
        if (entry && entry->category == Category::Music)
            songs.append(row);
    }
    if (songs.isEmpty())
        return;
    int position = 0;
    for (int i = 0; i < songs.size(); ++i)
        if (m_model->pathAt(songs[i]) == m_playingPath)
            position = i;
    position = (position + delta + songs.size()) % songs.size();
    setPlaying(m_model->pathAt(songs[position]));
}

void Backend::setPlaying(const QString &path) {
    m_playingPath = path;
    m_playingName = QFileInfo(path).fileName();
    emit playingChanged();
}

void Backend::relanguage() {
    refreshIndex();
    applyView();
}
