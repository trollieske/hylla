#include "backend.h"

#include "archives.h"
#include "textindex.h"
#include "scanner.h"
#include "searchquery.h"

#include <QClipboard>
#include <QCollator>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QDrag>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QMimeDatabase>
#include <QProcess>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QQuickItem>
#include <QQuickWindow>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <QThreadPool>
#include <QTimer>
#include <QTransform>
#include <QUrl>
#include <QtConcurrent>

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <cstdio>
#include <functional>
#include <sys/stat.h>
#include <unistd.h>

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
        {QStringLiteral("kind"), entry.isDir ? Backend::tr("Folder")
                                : entry.isApp ? Backend::tr("App")
                                : entry.suffix.isEmpty() ? QStringLiteral("FILE") : entry.suffix.toUpper()},
        {QStringLiteral("sizeText"), entry.isApp || (entry.isDir && !entry.sizeKnown) ? QString() : humanSize(entry.size)},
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

// Perceptual photo signature for look-alike detection: dual-axis (horizontal +
// vertical) 64-bit difference hashes plus a 32x32 RGB thumbnail and luminance
// variance check. Flat UI / terminal screenshots are rejected so only real
// burst or resized photographs match as look-alikes.
struct ImageSignature {
    bool valid = false;
    qreal aspect = 1.0;
    quint64 hHash = 0;
    quint64 vHash = 0;
    QImage rgb32;
};

int hamming(quint64 left, quint64 right) {
    return __builtin_popcountll(left ^ right);
}

ImageSignature computePhotoSignature(const QString &path) {
    ImageSignature sig;
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize size = reader.size();
    if (!size.isValid() || size.width() < 64 || size.height() < 64)
        return sig;
    sig.aspect = qreal(size.width()) / qreal(size.height());

    reader.setScaledSize(QSize(32, 32));
    const QImage rgb = reader.read().convertToFormat(QImage::Format_RGB32);
    if (rgb.isNull() || rgb.width() < 16 || rgb.height() < 16)
        return sig;
    sig.rgb32 = rgb.scaled(32, 32, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);

    // Reject mostly-uniform dark/light canvases (like terminal windows or slides):
    // require real photographic tonal variation and avoid single-color dominance.
    double sum = 0.0, sumSq = 0.0;
    QHash<int, int> buckets;
    const int total = 32 * 32;
    for (int y = 0; y < 32; ++y) {
        for (int x = 0; x < 32; ++x) {
            const QRgb p = sig.rgb32.pixel(x, y);
            const int luma = qGray(p);
            sum += luma;
            sumSq += luma * luma;
            const int key = ((qRed(p) >> 4) << 8) | ((qGreen(p) >> 4) << 4) | (qBlue(p) >> 4);
            buckets[key] += 1;
        }
    }
    const double mean = sum / total;
    const double variance = qMax(0.0, (sumSq / total) - mean * mean);
    if (std::sqrt(variance) < 15.0)
        return sig;
    int maxBucket = 0;
    for (auto it = buckets.constBegin(); it != buckets.constEnd(); ++it)
        maxBucket = qMax(maxBucket, it.value());
    if (maxBucket > total * 0.62)
        return sig;

    const QImage hImg = sig.rgb32.scaled(9, 8, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    int bit = 0;
    for (int y = 0; y < 8; ++y)
        for (int x = 0; x < 8; ++x, ++bit)
            if (qGray(hImg.pixel(x, y)) > qGray(hImg.pixel(x + 1, y)))
                sig.hHash |= quint64(1) << bit;

    const QImage vImg = sig.rgb32.scaled(8, 9, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    bit = 0;
    for (int y = 0; y < 8; ++y)
        for (int x = 0; x < 8; ++x, ++bit)
            if (qGray(vImg.pixel(x, y)) > qGray(vImg.pixel(x, y + 1)))
                sig.vHash |= quint64(1) << bit;

    sig.valid = true;
    return sig;
}

bool areSimilarPhotos(const ImageSignature &a, const ImageSignature &b) {
    if (!a.valid || !b.valid)
        return false;
    if (qAbs(a.aspect - b.aspect) > 0.08)
        return false;
    if (hamming(a.hHash, b.hHash) > 4 || hamming(a.vHash, b.vHash) > 4)
        return false;
    double totalDiff = 0.0;
    int outliers = 0;
    const int pixels = 32 * 32;
    for (int y = 0; y < 32; ++y) {
        for (int x = 0; x < 32; ++x) {
            const QRgb pa = a.rgb32.pixel(x, y);
            const QRgb pb = b.rgb32.pixel(x, y);
            const int dr = qAbs(qRed(pa) - qRed(pb));
            const int dg = qAbs(qGreen(pa) - qGreen(pb));
            const int db = qAbs(qBlue(pa) - qBlue(pb));
            totalDiff += (dr + dg + db) / 3.0;
            if (qAbs(qGray(pa) - qGray(pb)) > 30)
                ++outliers;
        }
    }
    return (totalDiff / pixels) <= 12.0 && outliers < int(pixels * 0.08);
}

// ------------------------------------------------------------------ treemap
// The squarified treemap: take the biggest item, grow a row along the short
// side of what is left while the row stays as square as possible, then start
// the next row in the space that remains. It is what makes a folder of mixed
// sizes read as a mosaic instead of a set of slivers.
qreal worstAspect(const QVector<qreal> &row, qreal side) {
    qreal sum = 0, largest = 0, smallest = 1e30;
    for (qreal area : row) {
        sum += area;
        largest = qMax(largest, area);
        smallest = qMin(smallest, area);
    }
    if (sum <= 0 || smallest <= 0)
        return 1e30;
    return qMax((side * side * largest) / (sum * sum), (sum * sum) / (side * side * smallest));
}

// Lays `areas` out in `area`, returning one rectangle per area, in order.
QVector<QRectF> squarify(const QVector<qreal> &areas, const QRectF &area) {
    QVector<QRectF> tiles;
    tiles.reserve(areas.size());
    qreal total = 0;
    for (qreal a : areas)
        total += a;
    if (total <= 0 || area.width() <= 0 || area.height() <= 0)
        return tiles;

    // Areas as a share of the rectangle, biggest first.
    QVector<QPair<qreal, int>> items;
    items.reserve(areas.size());
    qreal scale = (area.width() * area.height()) / total;
    for (int i = 0; i < areas.size(); ++i)
        items.append({areas[i] * scale, i});
    std::sort(items.begin(), items.end(), [](const auto &a, const auto &b) { return a.first > b.first; });

    QVector<QRectF> placed(areas.size());
    QRectF left = area;
    int next = 0;
    while (next < items.size()) {
        const qreal side = qMin(left.width(), left.height());
        QVector<qreal> row;
        QVector<int> rowIndex;
        qreal rowSum = 0;
        while (next < items.size()) {
            row.append(items[next].first);
            rowSum += items[next].first;
            if (row.size() > 1 && worstAspect(row, side) > worstAspect(row.mid(0, row.size() - 1), side)) {
                row.removeLast();
                rowSum -= items[next].first;
                break;
            }
            rowIndex.append(items[next].second);
            ++next;
        }
        if (row.isEmpty())
            break;

        if (left.width() >= left.height()) {
            // A column down the left side.
            const qreal columnWidth = rowSum / left.height();
            qreal y = left.top();
            for (int i = 0; i < row.size(); ++i) {
                const qreal height = row[i] / columnWidth;
                placed[rowIndex[i]] = QRectF(left.left(), y, columnWidth, height);
                y += height;
            }
            left.setLeft(left.left() + columnWidth);
        } else {
            // A row across the top.
            const qreal rowHeight = rowSum / left.width();
            qreal x = left.left();
            for (int i = 0; i < row.size(); ++i) {
                const qreal width = row[i] / rowHeight;
                placed[rowIndex[i]] = QRectF(x, left.top(), width, rowHeight);
                x += width;
            }
            left.setTop(left.top() + rowHeight);
        }
        left = left.normalized();
        if (left.width() <= 0.5 || left.height() <= 0.5)
            break;
    }
    return placed;
}

} // namespace

Backend::Backend(QObject *parent, const QString &settingsFile, const QStringList &roots, bool applications,
                 const QStringList &appDirectories)
    : QObject(parent), m_model(new FileModel(this)),
      m_settings(settingsFile.isEmpty() ? defaultSettingsFile() : settingsFile, QSettings::IniFormat), m_roots(roots),
      m_applications(applications), m_appDirectories(appDirectories) {
    m_pins = m_settings.value(QStringLiteral("pins")).toList();
    m_searches = m_settings.value(QStringLiteral("searches")).toList();
    m_workspaces = m_settings.value(QStringLiteral("workspaces")).toList();
    m_welcome = !m_settings.value(QStringLiteral("welcome/done"), false).toBool();
    m_networkEnabled = m_settings.value(QStringLiteral("network/enabled"), false).toBool();
    m_tailnetEnabled = m_settings.value(QStringLiteral("network/tailnet"), false).toBool();
    m_cloudEnabled = m_settings.value(QStringLiteral("network/cloud"), false).toBool();
    m_savedServers = m_settings.value(QStringLiteral("network/servers")).toList();
    m_showPathBar = m_settings.value(QStringLiteral("ui/showPathBar"), true).toBool();
    m_springLoaded = m_settings.value(QStringLiteral("ui/springLoaded"), true).toBool();
    m_showSidebarCounts = m_settings.value(QStringLiteral("ui/showSidebarCounts"), true).toBool();
    m_hollywoodMode = m_settings.value(QStringLiteral("ui/hollywoodMode"), false).toBool();
    m_hollywoodSound = m_settings.value(QStringLiteral("ui/hollywoodSound"), true).toBool();
    m_hideOfflineTailnet = m_settings.value(QStringLiteral("ui/hideOfflineTailnet"), true).toBool();
    static const QStringList kDefaultSidebarOrder{
        QStringLiteral("favorites"), QStringLiteral("network"), QStringLiteral("library"),
        QStringLiteral("tools"), QStringLiteral("workspaces"), QStringLiteral("searches")};
    m_sidebarOrder = m_settings.value(QStringLiteral("ui/sidebarOrder"), kDefaultSidebarOrder).toStringList();
    for (const QString &key : kDefaultSidebarOrder)
        if (!m_sidebarOrder.contains(key))
            m_sidebarOrder.append(key);
    m_hiddenSidebarSections = m_settings.value(QStringLiteral("ui/hiddenSidebarSections")).toStringList();
    m_layout = m_settings.value(QStringLiteral("layout"), QStringLiteral("columns")).toString();
    m_cardSize = m_settings.value(QStringLiteral("cardSize"), 220).toInt();
    m_sortKey = m_settings.value(QStringLiteral("sort"), QStringLiteral("date")).toString();
    m_descending = m_settings.value(QStringLiteral("descending"), true).toBool();
    m_inspector = m_settings.value(QStringLiteral("inspector"), true).toBool();
    m_showHidden = m_settings.value(QStringLiteral("showHidden"), false).toBool();
    m_searchEverywhere = m_settings.value(QStringLiteral("searchEverywhere"), true).toBool();
    m_columnWidths = m_settings.value(QStringLiteral("columnWidths")).toMap();
    if (m_columnWidths.isEmpty())
        m_columnWidths = QVariantMap{{QStringLiteral("folder"), 140}, {QStringLiteral("kind"), 64},
                                     {QStringLiteral("size"), 76}, {QStringLiteral("date"), 96}};
    m_hiddenColumns = m_settings.value(QStringLiteral("hiddenColumns")).toStringList();
    if (m_layout != QLatin1String("grid") && m_layout != QLatin1String("list") && m_layout != QLatin1String("columns"))
        m_layout = QStringLiteral("columns");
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

    // Event-driven USB / SD / external drive hot-plug watching via UDisks2
    // on the system D-Bus (zero polling).
    m_placesDebounce = new QTimer(this);
    m_placesDebounce->setSingleShot(true);
    m_placesDebounce->setInterval(250);
    connect(m_placesDebounce, &QTimer::timeout, this, &Backend::refreshPlaces);
    if (QGuiApplication::platformName() != QLatin1String("offscreen")) {
        auto bus = QDBusConnection::systemBus();
        bus.connect(QStringLiteral("org.freedesktop.UDisks2"), QStringLiteral("/org/freedesktop/UDisks2"),
                    QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesAdded"),
                    this, SLOT(onUdisksChanged()));
        bus.connect(QStringLiteral("org.freedesktop.UDisks2"), QStringLiteral("/org/freedesktop/UDisks2"),
                    QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesRemoved"),
                    this, SLOT(onUdisksChanged()));
        bus.connect(QStringLiteral("org.freedesktop.UDisks2"), QString(),
                    QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"),
                    this, SLOT(onUdisksChanged()));
    }

    const QStorageInfo storage(QDir::homePath());
    if (storage.isValid()) {
        m_diskTotal = storage.bytesTotal();
        m_diskFree = storage.bytesAvailable();
    }
    // Kick off volume probing, network/cloud discovery, and library scan
    // asynchronously on the next event-loop tick so the window opens immediately
    // even if a cloud or network FUSE mount is sleeping or slow to respond.
    QTimer::singleShot(0, this, [this] {
        refreshPlaces();
        if (m_networkEnabled || m_tailnetEnabled || m_cloudEnabled)
            refreshNetwork();
    });
    startScan();
}

Backend::~Backend() {
    if (m_cloudAuthProcess) {
        m_cloudAuthProcess->kill();
        m_cloudAuthProcess->waitForFinished(1000);
    }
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

QString Backend::lastFreedText() const {
    return m_lastFreed > 0 ? humanSize(m_lastFreed) : QString();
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
        rebuildPathIndex();
        invalidateModelSource();
        m_scanning = false;
        m_duplicates.clear();
        m_dupGroups.clear();
        m_duplicatesBytes = 0;
        m_duplicatesScanned = false;
        m_lastFreed = 0;
        emit lastFreedChanged();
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
    if (section == QLatin1String("storage"))
        return tr("Storage");
    if (section == QLatin1String("trash"))
        return tr("Trash");
    if (section == QLatin1String("computer"))
        return tr("Computer");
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

    // A search in a folder can stay in the folder or go through the whole
    // library; the switch says which, and the title says what you are seeing.
    const bool searchingAll = !m_query.trimmed().isEmpty() && m_searchEverywhere;
    ModelSource targetSource = ModelSource::Library;
    if (m_section == QLatin1String("folder") && !searchingAll)
        targetSource = ModelSource::Folder;
    else if (m_section == QLatin1String("trash"))
        targetSource = ModelSource::Trash;
    else if (m_section.startsWith(QStringLiteral("cleanup:")))
        targetSource = ModelSource::Cleanup;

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
        if (!search.phrases.isEmpty())
            filter.phrases = search.phrases;
        if (!search.textNot.isEmpty())
            filter.textNot = search.textNot;
        if (!search.categoriesNot.isEmpty())
            filter.categoriesNot = search.categoriesNot;

        // A sentence can choose the order as well as the filter: "largest
        // videos in downloads" should list the big ones first.
        if (!parsed.sortKey.isEmpty()) {
            m_sortKey = parsed.sortKey;
            m_descending = parsed.sortDescending > 0;
            m_settings.setValue(QStringLiteral("sort"), m_sortKey);
            m_settings.setValue(QStringLiteral("descending"), m_descending);
            emit layoutChanged();
        }
        if (search.screenshotsOnly)
            filter.screenshotsOnly = true;
    }

    // What an outside model said the sentence means, applied on top of the
    // local reading: the model read words, this app still does the matching.
    if (!m_assistant.isEmpty()) {
        const auto strings = [](const QVariant &value) {
            QStringList list;
            for (const QString &item : value.toStringList())
                if (!item.trimmed().isEmpty())
                    list.append(item.trimmed());
            return list;
        };
        const QStringList categories = strings(m_assistant.value(QStringLiteral("categories")));
        if (!categories.isEmpty()) {
            QSet<int> mapped;
            for (const QString &key : categories) {
                for (Category category : {Category::Images, Category::Videos, Category::Music, Category::Documents,
                                          Category::Archives, Category::Apps, Category::Other})
                    if (categoryKey(category) == key)
                        mapped.insert(int(category));
            }
            if (!mapped.isEmpty())
                filter.categories = mapped;
        }
        const QStringList extensions = strings(m_assistant.value(QStringLiteral("extensions")));
        if (!extensions.isEmpty())
            filter.suffixes = extensions;
        const QStringList words = strings(m_assistant.value(QStringLiteral("words")));
        if (!words.isEmpty())
            filter.text = (filter.text.isEmpty() ? QString() : filter.text + QLatin1Char(' ')) + words.join(QLatin1Char(' '));
        const QStringList notWords = strings(m_assistant.value(QStringLiteral("notWords")));
        if (!notWords.isEmpty())
            filter.textNot = notWords;
        const QStringList sources = strings(m_assistant.value(QStringLiteral("sources")));
        if (!sources.isEmpty())
            filter.sources = sources;
        if (m_assistant.value(QStringLiteral("screenshotsOnly")).toBool())
            filter.screenshotsOnly = true;
        if (m_assistant.value(QStringLiteral("minBytes")).toLongLong() > 0)
            filter.minSize = m_assistant.value(QStringLiteral("minBytes")).toLongLong();
        if (m_assistant.value(QStringLiteral("maxBytes")).toLongLong() > 0)
            filter.maxSize = m_assistant.value(QStringLiteral("maxBytes")).toLongLong();
        const QDateTime now = QDateTime::currentDateTime();
        if (m_assistant.value(QStringLiteral("afterDays")).toInt() > 0)
            filter.after = now.addDays(-m_assistant.value(QStringLiteral("afterDays")).toInt()).toMSecsSinceEpoch();
        if (m_assistant.value(QStringLiteral("beforeDays")).toInt() > 0)
            filter.before = now.addDays(-m_assistant.value(QStringLiteral("beforeDays")).toInt()).toMSecsSinceEpoch();
        const QString sort = m_assistant.value(QStringLiteral("sort")).toString();
        if (!sort.isEmpty()) {
            m_sortKey = sort;
            m_descending = m_assistant.value(QStringLiteral("sortDescending")).toBool();
            emit layoutChanged();
        }
        m_chips.append(QVariantMap{{QStringLiteral("kind"), QStringLiteral("assistant")},
                                   {QStringLiteral("label"), m_assistantExplanation.isEmpty() ? tr("Smart search") : m_assistantExplanation},
                                   {QStringLiteral("words"), QString()}});
    }

    // Applications read best by name; everything else by when it changed,
    // unless the user has picked a sort of their own.
    const QString effectiveSort = (m_section == QLatin1String("apps") && m_sortKey == QLatin1String("date"))
        ? QStringLiteral("name") : m_sortKey;
    const bool effectiveDesc = (m_section == QLatin1String("apps") && m_sortKey == QLatin1String("date"))
        ? false : m_descending;

    // Reload entries into the model only when the backing dataset changed;
    // typing in the search field reuses the cached folded search index in place.
    const bool sourceChanged = (targetSource != ModelSource::Cleanup)
        && (targetSource != m_modelSource || m_loadedRevision != m_sourceRevision);
    if (sourceChanged) {
        const QVector<Entry> &backing = targetSource == ModelSource::Folder ? m_folderEntries
            : targetSource == ModelSource::Trash ? m_trashEntries : m_all;
        list->setEntriesAndFilter(backing, filter, effectiveSort, effectiveDesc ? 1 : 0);
        m_modelSource = targetSource;
        m_loadedRevision = m_sourceRevision;
    } else {
        list->setFilterAndSort(filter, effectiveSort, effectiveDesc);
    }

    m_title = searchingAll ? tr("Results") : sectionTitle(m_section);
    if (m_view == QLatin1String("library") && m_section == QLatin1String("folder") && !searchingAll)
        m_subtitle = m_folder;
    else if (m_section == QLatin1String("apps"))
        m_subtitle = tr("%n applications", "", list->count());
    else
        m_subtitle = tr("%n files", "", list->count()) + QStringLiteral(" · ") + humanSize(list->bytes());

    if (!m_pendingSelectPath.isEmpty()) {
        const int idx = rowForPath(m_pendingSelectPath);
        m_pendingSelectPath.clear();
        if (idx >= 0)
            m_selected = idx;
    }
    if (m_selected < 0 && list->count() > 0)
        m_selected = 0;
    else if (m_selected >= list->count())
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
    m_storageShelves.clear();
    m_largest.clear();
    m_cleanupLists.clear();
    m_reclaimable = 0;
    // A file that is gone leaves a group; a file that is still there keeps it,
    // so cleaning up one copy doesn't throw away the rest of what was found.
    pruneDuplicates();

    // Single pass over m_all for category counts/sizes, library totals, recent
    // previews, and largest files — avoids 15+ repeated scans and Entry copies.
    constexpr int kCatCount = int(Category::Count);
    int catCounts[kCatCount] = {};
    qint64 catBytes[kCatCount] = {};
    int storageCounts[kCatCount] = {};
    qint64 storageBytes[kCatCount] = {};
    m_libraryBytes = 0;
    m_appCount = 0;

    QVector<const Entry *> recentPtrs;
    QVector<const Entry *> bigPtrs;
    recentPtrs.reserve(m_all.size());
    bigPtrs.reserve(m_all.size());

    for (const Entry &entry : std::as_const(m_all)) {
        const int ci = int(entry.category);
        if (ci >= 0 && ci < kCatCount) {
            ++catCounts[ci];
            catBytes[ci] += entry.size;
        }
        if (entry.isApp) {
            ++m_appCount;
            continue;
        }
        m_libraryBytes += entry.size;
        if (ci >= 0 && ci < kCatCount) {
            ++storageCounts[ci];
            storageBytes[ci] += entry.size;
        }
        if (entry.size > 0)
            bigPtrs.append(&entry);
        if (!thumbOf(entry).isEmpty())
            recentPtrs.append(&entry);
    }

    const Category categories[] = {Category::Images, Category::Videos, Category::Music,
                                   Category::Documents, Category::Archives, Category::Apps};
    for (Category category : categories) {
        const int ci = int(category);
        const int count = catCounts[ci];
        const qint64 bytes = catBytes[ci];
        m_shelves.append(QVariantMap{
            {QStringLiteral("key"), categoryKey(category)},
            {QStringLiteral("label"), categoryLabel(category)},
            {QStringLiteral("count"), count},
            {QStringLiteral("countText"), category == Category::Apps ? tr("%n apps", "", count) : tr("%n files", "", count)},
            {QStringLiteral("sizeText"), category == Category::Apps ? QString() : humanSize(bytes)},
            {QStringLiteral("bytes"), bytes},
            {QStringLiteral("category"), ci},
        });
    }

    const int recentLimit = qMin(14, int(recentPtrs.size()));
    std::partial_sort(recentPtrs.begin(), recentPtrs.begin() + recentLimit, recentPtrs.end(),
                      [](const Entry *a, const Entry *b) { return a->added > b->added; });
    for (int i = 0; i < recentLimit; ++i)
        m_recent.append(fileMap(*recentPtrs[i]));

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

    for (Category category : {Category::Images, Category::Videos, Category::Music, Category::Documents,
                              Category::Archives, Category::Apps, Category::Other}) {
        const int ci = int(category);
        if (storageCounts[ci] == 0)
            continue;
        m_storageShelves.append(QVariantMap{
            {QStringLiteral("key"), categoryKey(category)},
            {QStringLiteral("label"), categoryLabel(category)},
            {QStringLiteral("bytes"), storageBytes[ci]},
            {QStringLiteral("sizeText"), humanSize(storageBytes[ci])},
            {QStringLiteral("count"), storageCounts[ci]},
            {QStringLiteral("share"), m_libraryBytes > 0 ? double(storageBytes[ci]) / double(m_libraryBytes) : 0.0},
        });
    }

    const int bigLimit = qMin(40, int(bigPtrs.size()));
    std::partial_sort(bigPtrs.begin(), bigPtrs.begin() + bigLimit, bigPtrs.end(),
                      [](const Entry *a, const Entry *b) { return a->size > b->size; });
    for (int i = 0; i < bigLimit; ++i) {
        const Entry &entry = *bigPtrs[i];
        m_largest.append(QVariantMap{
            {QStringLiteral("path"), entry.path},
            {QStringLiteral("name"), entry.name},
            {QStringLiteral("folder"), entry.folder},
            {QStringLiteral("bytes"), entry.size},
            {QStringLiteral("sizeText"), humanSize(entry.size)},
            {QStringLiteral("share"), m_libraryBytes > 0 ? double(entry.size) / double(m_libraryBytes) : 0.0},
            {QStringLiteral("category"), categoryKey(entry.category)},
            {QStringLiteral("thumb"), thumbOf(entry)},
        });
    }

    const QString trashFiles = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
        + QStringLiteral("/Trash/files");
    m_trashCount = QDir(trashFiles).entryList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden).size();

    recomputeDuplicates();
    emit indexChanged();
}

namespace {

struct DriveHardware {
    QString type;  // "nvme", "sata", "hdd", "usb", "sd"
    QString badge; // "M.2 NVMe", "2.5\" SSD", "SATA HDD", "USB Drive", "SD Card"
    QString model;
};

QString stripPartition(const QString &devName) {
    static const QRegularExpression nvmePart(QStringLiteral("^(nvme\\d+n\\d+)p\\d+$"));
    if (const auto m = nvmePart.match(devName); m.hasMatch())
        return m.captured(1);
    static const QRegularExpression mmcPart(QStringLiteral("^(mmcblk\\d+)p\\d+$"));
    if (const auto m = mmcPart.match(devName); m.hasMatch())
        return m.captured(1);
    static const QRegularExpression sdPart(QStringLiteral("^([a-z]+)\\d+$"));
    if (const auto m = sdPart.match(devName); m.hasMatch())
        return m.captured(1);
    return devName;
}

QString readSysText(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
}

DriveHardware detectDriveHardware(const QStorageInfo &storage, const QString &kind) {
    DriveHardware hw;
    if (kind == QLatin1String("external")) {
        hw.type = QStringLiteral("usb");
        hw.badge = QStringLiteral("USB");
    } else {
        hw.type = QStringLiteral("sata");
        hw.badge = QStringLiteral("SSD");
    }
    if (!storage.isValid())
        return hw;

    QString devPath = QString::fromLatin1(storage.device());
    const QString canonical = QFileInfo(devPath).canonicalFilePath();
    if (!canonical.isEmpty())
        devPath = canonical;
    QString block = stripPartition(QFileInfo(devPath).fileName());

    // Follow dm-crypt / LVM / mdraid slaves down to the real physical disk.
    for (int hop = 0; hop < 4 && (block.startsWith(QLatin1String("dm-")) || block.startsWith(QLatin1String("md"))); ++hop) {
        const QDir slavesDir(QStringLiteral("/sys/block/") + block + QStringLiteral("/slaves"));
        const QStringList entries = slavesDir.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        if (entries.isEmpty())
            break;
        block = stripPartition(entries.first());
    }

    const QString sysBase = QStringLiteral("/sys/block/") + block;
    if (!QDir(sysBase).exists())
        return hw;

    hw.model = readSysText(sysBase + QStringLiteral("/device/model"));
    const QString devReal = QFileInfo(sysBase).canonicalFilePath();
    const bool isUsb = devReal.contains(QStringLiteral("/usb"));
    const bool removable = readSysText(sysBase + QStringLiteral("/removable")) == QLatin1String("1");
    const bool rotational = readSysText(sysBase + QStringLiteral("/queue/rotational")) == QLatin1String("1");

    if (block.startsWith(QLatin1String("nvme"))) {
        hw.type = QStringLiteral("nvme");
        hw.badge = QStringLiteral("M.2 NVMe");
    } else if (block.startsWith(QLatin1String("mmcblk"))) {
        hw.type = QStringLiteral("sd");
        hw.badge = QStringLiteral("SD Card");
    } else if (isUsb || removable || kind == QLatin1String("external")) {
        hw.type = QStringLiteral("usb");
        hw.badge = QStringLiteral("USB Drive");
    } else if (rotational) {
        hw.type = QStringLiteral("hdd");
        hw.badge = QStringLiteral("SATA HDD");
    } else {
        hw.type = QStringLiteral("sata");
        hw.badge = QStringLiteral("2.5\" SSD");
    }
    return hw;
}

} // namespace

void Backend::onUdisksChanged() {
    if (m_placesDebounce)
        m_placesDebounce->start();
}

void Backend::mountDevice(const QString &device) {
    if (device.isEmpty())
        return;
    const QString udisks = QStandardPaths::findExecutable(QStringLiteral("udisksctl"));
    if (udisks.isEmpty()) {
        setMessage(tr("udisksctl is not installed"));
        return;
    }
    setMessage(tr("Mounting %1…").arg(QFileInfo(device).fileName()));
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, udisks, device] {
        QEventLoopLocker locker;
        QProcess proc;
        proc.start(udisks, {QStringLiteral("mount"), QStringLiteral("-b"), device, QStringLiteral("--no-user-interaction")});
        const bool ok = proc.waitForFinished(15000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
        const QString out = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
        const QString err = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        QString mountPoint;
        if (ok) {
            const int atIdx = out.indexOf(QStringLiteral(" at "));
            if (atIdx > 0) {
                mountPoint = out.mid(atIdx + 4).trimmed();
                if (mountPoint.endsWith(QLatin1Char('.')))
                    mountPoint.chop(1);
            }
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, mountPoint, err] {
                if (!self)
                    return;
                self->refreshPlaces();
                if (ok && !mountPoint.isEmpty() && QFileInfo(mountPoint).isDir()) {
                    self->navigate(mountPoint);
                } else if (ok) {
                    self->setMessage(tr("Drive mounted"));
                } else {
                    self->setMessage(err.isEmpty() ? tr("Couldn't mount drive") : err);
                }
            },
            Qt::QueuedConnection);
    });
}

void Backend::ejectDevice(const QString &device) {
    if (device.isEmpty())
        return;
    const QString udisks = QStandardPaths::findExecutable(QStringLiteral("udisksctl"));
    if (udisks.isEmpty()) {
        setMessage(tr("udisksctl is not installed"));
        return;
    }
    const QString baseDev = stripPartition(QFileInfo(device).fileName());
    const QString parentDisk = QStringLiteral("/dev/") + baseDev;
    setMessage(tr("Ejecting %1…").arg(QFileInfo(device).fileName()));
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, udisks, device, parentDisk] {
        QEventLoopLocker locker;
        QProcess proc;
        proc.start(udisks, {QStringLiteral("unmount"), QStringLiteral("-b"), device, QStringLiteral("--no-user-interaction")});
        const bool ok = proc.waitForFinished(15000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
        const QString err = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        if (ok && QFileInfo::exists(parentDisk)) {
            QProcess pwr;
            pwr.start(udisks, {QStringLiteral("power-off"), QStringLiteral("-b"), parentDisk, QStringLiteral("--no-user-interaction")});
            pwr.waitForFinished(8000);
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, err] {
                if (!self)
                    return;
                self->refreshPlaces();
                if (ok)
                    self->setMessage(tr("Safe to remove drive"));
                else
                    self->setMessage(err.isEmpty() ? tr("Couldn't eject drive") : err);
            },
            Qt::QueuedConnection);
    });
}

void Backend::refreshPlaces() {
    // Run QStorageInfo::mountedVolumes() off the GUI thread: statvfs() on an
    // idle or offline rclone / SMB / GVfs FUSE mount can block for several
    // seconds, which must never stall window startup or navigation.
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self] {
        QEventLoopLocker locker;
        QVariantList places;
        QVariantList remotePlaces;
        QSet<QString> seen;
        QSet<QString> seenDevices;

        const auto makePlace = [](const QString &name, const QString &path, const QString &kind,
                                  const QStorageInfo &storage, const DriveHardware &hw) {
            const qint64 total = storage.isValid() ? storage.bytesTotal() : 0;
            const qint64 free = storage.isValid() ? storage.bytesAvailable() : 0;
            return QVariantMap{
                {QStringLiteral("name"), name},
                {QStringLiteral("path"), path},
                {QStringLiteral("kind"), kind},
                {QStringLiteral("mounted"), true},
                {QStringLiteral("ejectable"), kind == QLatin1String("external")},
                {QStringLiteral("driveType"), hw.type},
                {QStringLiteral("driveBadge"), hw.badge},
                {QStringLiteral("driveModel"), hw.model},
                {QStringLiteral("device"), storage.isValid() ? QString::fromLatin1(storage.device()) : QString()},
                {QStringLiteral("type"), storage.isValid() ? QString::fromLatin1(storage.fileSystemType()) : QString()},
                {QStringLiteral("total"), total},
                {QStringLiteral("free"), free},
                {QStringLiteral("sizeText"), humanSize(total)},
                {QStringLiteral("freeText"), humanSize(free)},
                {QStringLiteral("usedShare"), total > 0 ? 1.0 - double(free) / double(total) : 0.0},
            };
        };

        const auto add = [&](const QString &name, const QString &path, const QString &kind,
                             const QStorageInfo &storage) {
            if (path.isEmpty() || seen.contains(path))
                return;
            seen.insert(path);
            const QString fsType = storage.isValid() ? QString::fromLatin1(storage.fileSystemType()).toLower() : QString();
            const bool isCloud = fsType == QLatin1String("fuse.rclone")
                || path.contains(QStringLiteral("/.cache/hylla/cloud/"));
            const bool isNet = fsType == QLatin1String("cifs") || fsType == QLatin1String("smb3")
                || fsType == QLatin1String("nfs") || fsType == QLatin1String("nfs4")
                || fsType == QLatin1String("fuse.sshfs") || path.contains(QStringLiteral("/gvfs/"));
            if (isCloud) {
                const QString cleanName = path.section(QLatin1Char('/'), -1);
                DriveHardware hw{QStringLiteral("cloud"), QStringLiteral("Cloud Drive"),
                                 storage.isValid() ? QString::fromLatin1(storage.device()) : QString()};
                remotePlaces.append(makePlace(cleanName.isEmpty() ? name : cleanName, path, QStringLiteral("cloud"), storage, hw));
                return;
            }
            if (isNet) {
                DriveHardware hw{QStringLiteral("network"), QStringLiteral("Network"), fsType.toUpper()};
                remotePlaces.append(makePlace(name, path, QStringLiteral("network"), storage, hw));
                return;
            }
            const DriveHardware hw = detectDriveHardware(storage, kind);
            places.append(makePlace(name, path, kind, storage, hw));
        };

        const QStorageInfo home(QDir::homePath());
        add(tr("Home"), QDir::homePath(), QStringLiteral("home"), home);

        static const QSet<QString> pretend{
            "tmpfs", "devtmpfs", "proc", "sysfs", "cgroup", "cgroup2", "devpts", "mqueue", "securityfs", "debugfs",
            "tracefs", "fusectl", "configfs", "pstore", "bpf", "autofs", "overlay", "squashfs", "ramfs", "efivarfs",
            "binfmt_misc", "rpc_pipefs", "nsfs", "fuse.gvfsd-fuse", "fuse.portal", "hugetlbfs", "zfs",
        };
        QVector<QStorageInfo> volumes = QStorageInfo::mountedVolumes();
        std::sort(volumes.begin(), volumes.end(), [](const QStorageInfo &a, const QStorageInfo &b) {
            if (a.rootPath() == QLatin1String("/"))
                return true;
            if (b.rootPath() == QLatin1String("/"))
                return false;
            return a.rootPath() < b.rootPath();
        });
        for (const QStorageInfo &storage : std::as_const(volumes)) {
            if (!storage.isValid() || !storage.isReady() || storage.bytesTotal() == 0)
                continue;
            const QString type = QString::fromLatin1(storage.fileSystemType()).toLower();
            if (pretend.contains(type))
                continue;
            const QString path = storage.rootPath();
            const QString device = QString::fromLatin1(storage.device());
            if (!device.isEmpty() && seenDevices.contains(device))
                continue;
            if (path.startsWith(QLatin1String("/proc")) || path.startsWith(QLatin1String("/sys"))
                || path.startsWith(QLatin1String("/dev")) || path.startsWith(QLatin1String("/snap"))
                || path == QLatin1String("/boot") || path.startsWith(QLatin1String("/boot/"))
                || path == QLatin1String("/efi") || path.startsWith(QLatin1String("/efi/"))
                || path.startsWith(QLatin1String("/recovery"))
                || (path.startsWith(QLatin1String("/run")) && !path.startsWith(QLatin1String("/run/media")))
                || path.startsWith(QLatin1String("/var/lib/docker")) || path.startsWith(QLatin1String("/var/lib/flatpak")))
                continue;
            QString name;
            if (path == QLatin1String("/"))
                name = tr("File system");
            else if (path == QDir::homePath())
                name = tr("Home");
            else if (!storage.displayName().isEmpty())
                name = storage.displayName();
            else
                name = path.section(QLatin1Char('/'), -1);
            const bool external = path.startsWith(QLatin1String("/run/media")) || path.startsWith(QLatin1String("/media"))
                || path.startsWith(QLatin1String("/mnt"));
            add(name, path, external ? QStringLiteral("external") : QStringLiteral("system"), storage);
            if (!device.isEmpty())
                seenDevices.insert(device);
        }

        // Also detect unmounted removable USB / SD partitions via `lsblk -J`
        // so plugged-in drives appear right away with a 1-click Mount button.
        const QString lsblk = QStandardPaths::findExecutable(QStringLiteral("lsblk"));
        if (!lsblk.isEmpty()) {
            QProcess proc;
            proc.start(lsblk, {QStringLiteral("-J"), QStringLiteral("-b"), QStringLiteral("-o"),
                               QStringLiteral("NAME,PATH,SIZE,FSTYPE,LABEL,MOUNTPOINT,RM,HOTPLUG,TRAN,MODEL")});
            if (proc.waitForFinished(3000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0) {
                const QJsonArray devices = QJsonDocument::fromJson(proc.readAllStandardOutput()).object()
                                               .value(QStringLiteral("blockdevices")).toArray();
                static const QSet<QString> skipFs{"swap", "crypto_LUKS", "LVM2_member", "linux_raid_member"};
                std::function<void(const QJsonObject &, bool, const QString &, const QString &)> inspectNode =
                    [&](const QJsonObject &obj, bool parentRemovable, const QString &parentTran, const QString &parentModel) {
                        const QString tran = !obj.value(QStringLiteral("tran")).toString().isEmpty()
                            ? obj.value(QStringLiteral("tran")).toString().toLower() : parentTran;
                        const QString model = !obj.value(QStringLiteral("model")).toString().trimmed().isEmpty()
                            ? obj.value(QStringLiteral("model")).toString().trimmed() : parentModel;
                        const bool rm = parentRemovable || obj.value(QStringLiteral("rm")).toBool()
                            || obj.value(QStringLiteral("hotplug")).toBool()
                            || tran == QLatin1String("usb") || tran == QLatin1String("mmc");
                        const QJsonArray children = obj.value(QStringLiteral("children")).toArray();
                        if (!children.isEmpty()) {
                            for (const QJsonValue &child : children)
                                inspectNode(child.toObject(), rm, tran, model);
                            return;
                        }
                        const QString devPath = obj.value(QStringLiteral("path")).toString();
                        const QString fs = obj.value(QStringLiteral("fstype")).toString();
                        const QString mp = obj.value(QStringLiteral("mountpoint")).toString();
                        const qint64 bytes = qint64(obj.value(QStringLiteral("size")).toDouble());
                        if (!rm || devPath.isEmpty() || fs.isEmpty() || skipFs.contains(fs) || !mp.isEmpty()
                            || seenDevices.contains(devPath) || bytes <= 0)
                            return;
                        seenDevices.insert(devPath);
                        const QString label = obj.value(QStringLiteral("label")).toString().trimmed();
                        const QString displayName = !label.isEmpty() ? label : (!model.isEmpty() ? model : obj.value(QStringLiteral("name")).toString());
                        const bool isSd = tran == QLatin1String("mmc") || obj.value(QStringLiteral("name")).toString().startsWith(QLatin1String("mmcblk"));
                        places.append(QVariantMap{
                            {QStringLiteral("name"), displayName},
                            {QStringLiteral("path"), QString()},
                            {QStringLiteral("kind"), QStringLiteral("external")},
                            {QStringLiteral("mounted"), false},
                            {QStringLiteral("ejectable"), true},
                            {QStringLiteral("driveType"), isSd ? QStringLiteral("sd") : QStringLiteral("usb")},
                            {QStringLiteral("driveBadge"), isSd ? QStringLiteral("SD Card") : QStringLiteral("USB Drive")},
                            {QStringLiteral("driveModel"), model},
                            {QStringLiteral("device"), devPath},
                            {QStringLiteral("type"), fs},
                            {QStringLiteral("total"), bytes},
                            {QStringLiteral("free"), qint64(0)},
                            {QStringLiteral("sizeText"), humanSize(bytes)},
                            {QStringLiteral("freeText"), QString()},
                            {QStringLiteral("usedShare"), 0.0},
                        });
                    };
                for (const QJsonValue &dev : devices)
                    inspectNode(dev.toObject(), false, {}, {});
            }
        }

        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, places = std::move(places), remotePlaces = std::move(remotePlaces)]() mutable {
                if (!self)
                    return;
                self->m_places = std::move(places);
                self->m_remotePlaces = std::move(remotePlaces);
                emit self->placesChanged();
            },
            Qt::QueuedConnection);
    });
}

void Backend::goToPath(const QString &path) {
    QString target = path.trimmed();
    if (target.isEmpty())
        return;
    if (target == QLatin1String("~") || target.startsWith(QLatin1String("~/")))
        target = QDir::homePath() + target.mid(1);
    const QFileInfo info(target);
    if (info.isDir()) {
        navigate(info.absoluteFilePath());
        return;
    }
    if (info.isFile()) {
        navigate(info.absolutePath());
        return;
    }
    setMessage(tr("There is no folder called %1").arg(target));
}

void Backend::setShowHidden(bool show) {
    if (m_showHidden == show)
        return;
    m_showHidden = show;
    m_settings.setValue(QStringLiteral("showHidden"), show);
    emit showHiddenChanged();
    if (m_section == QLatin1String("folder") && !m_folder.isEmpty())
        openFolder(m_folder, false);
}

void Backend::setSection(const QString &section) {
    if (section == m_section && m_query.isEmpty() && !section.startsWith(QStringLiteral("cleanup")))
        return;
    if (section != QLatin1String("folder"))
        m_cameFrom.clear();
    m_section = section;
    m_query.clear();
    m_folder.clear();
    m_cleanupTitle.clear();
    m_selected = 0;
    if (section == QLatin1String("home")) {
        m_view = QStringLiteral("home");
        m_title.clear();
        m_subtitle.clear();
        refreshPlaces();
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
    if (section == QLatin1String("trash")) {
        m_view = QStringLiteral("library");
        m_section = QStringLiteral("trash");
        m_folder.clear();
        m_query.clear();
        m_trashEntries = scanTrash();
        invalidateModelSource();
        m_title = tr("Trash");
        qint64 bytes = 0;
        for (const Entry &entry : std::as_const(m_trashEntries))
            bytes += entry.size;
        m_subtitle = tr("%n files", "", int(m_trashEntries.size())) + QStringLiteral(" · ") + humanSize(bytes)
            + QStringLiteral(" · ") + tr("put back what you still want");
        m_selected = 0;
        m_model->setEntriesAndFilter(m_trashEntries, Filter{});
        m_modelSource = ModelSource::Trash;
        m_loadedRevision = m_sourceRevision;
        emit viewChanged();
        select(0);
        return;
    }
    if (section == QLatin1String("computer")) {
        m_view = QStringLiteral("computer");
        m_title = tr("Computer");
        m_subtitle = tr("Every volume and folder on this machine");
        refreshPlaces();
        emit viewChanged();
        return;
    }
    if (section == QLatin1String("storage")) {
        m_view = QStringLiteral("storage");
        m_title = tr("Storage");
        m_subtitle = tr("What the disk is full of");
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
    // Back means the place you were, not the folder above: the history of
    // visited folders first, then the section the folder was opened from.
    // Going up the tree is its own action (Alt+Up), as it is everywhere else.
    if (m_section == QLatin1String("folder")) {
        if (!m_history.isEmpty()) {
            m_forward.append(m_folder);
            if (m_forward.size() > 64)
                m_forward.removeFirst();
            openFolder(m_history.takeLast(), false);
            return;
        }
        if (!m_cameFrom.isEmpty() && m_cameFrom != QLatin1String("folder")) {
            const QString section = m_cameFrom;
            m_cameFrom.clear();
            m_folder.clear();
            m_folderEntries.clear();
            if (section == QLatin1String("search"))
                setSection(QStringLiteral("home"));
            else
                setSection(section);
            return;
        }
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

void Backend::goForward() {
    if (m_section == QLatin1String("folder") && !m_forward.isEmpty()) {
        m_history.append(m_folder);
        openFolder(m_forward.takeLast(), false);
    }
}

namespace {

// Returns the mount root if `path` lives inside a cloud (rclone) or GVfs
// network mount so Hylla roots breadcrumbs/columns at the mount itself and
// avoids blocking the GUI thread on network FUSE calls.
QString remoteMountRoot(const QString &rawPath) {
    const QString path = QDir::cleanPath(rawPath);
    const QString cloudBase = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/cloud/");
    if (path.startsWith(cloudBase)) {
        const QString rest = path.mid(cloudBase.size());
        const QString name = rest.section(QLatin1Char('/'), 0, 0);
        if (!name.isEmpty())
            return cloudBase + name;
    }
    const int altCloud = path.indexOf(QStringLiteral("/.cache/hylla/cloud/"));
    if (altCloud >= 0) {
        const QString prefix = path.left(altCloud + 20);
        const QString rest = path.mid(altCloud + 20);
        const QString name = rest.section(QLatin1Char('/'), 0, 0);
        if (!name.isEmpty())
            return prefix + name;
    }
    const int gvfsIdx = path.indexOf(QStringLiteral("/gvfs/"));
    if (gvfsIdx >= 0) {
        const QString prefix = path.left(gvfsIdx + 6);
        const QString rest = path.mid(gvfsIdx + 6);
        const QString share = rest.section(QLatin1Char('/'), 0, 0);
        if (!share.isEmpty())
            return prefix + share;
    }
    return {};
}

QVariantList buildListingRows(const QString &path, bool showHidden, bool remote) {
    QVariantList rows;
    const QFileInfo folder(path);
    if (!folder.isDir())
        return rows;
    QDir::Filters filters = QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks;
    if (showHidden)
        filters |= QDir::Hidden;
    QFileInfoList items = QDir(folder.absoluteFilePath()).entryInfoList(filters, QDir::DirsFirst | QDir::Name);
    if (items.size() > 400)
        items = items.mid(0, 400);
    for (const QFileInfo &info : items) {
        Entry entry;
        entry.path = info.filePath();
        entry.name = info.fileName();
        entry.folder = info.absolutePath();
        entry.suffix = info.suffix().toLower();
        entry.category = categoryForSuffix(entry.suffix);
        entry.isDir = info.isDir();
        entry.size = entry.isDir ? 0 : info.size();
        entry.modified = info.lastModified().toMSecsSinceEpoch();
        rows.append(QVariantMap{
            {QStringLiteral("path"), entry.path},
            {QStringLiteral("name"), entry.name},
            {QStringLiteral("isDir"), entry.isDir},
            {QStringLiteral("isApp"), false},
            {QStringLiteral("kind"), entry.isDir ? Backend::tr("Folder") : entry.suffix.toUpper()},
            {QStringLiteral("sizeText"), entry.isDir ? QString() : humanSize(entry.size)},
            {QStringLiteral("dateText"), humanDate(entry.modified)},
            {QStringLiteral("preview"), entry.isDir ? QStringLiteral("folder")
                : entry.category == Category::Images ? QStringLiteral("image")
                : entry.category == Category::Videos ? QStringLiteral("video")
                : entry.category == Category::Music ? QStringLiteral("audio")
                : QStringLiteral("none")},
            {QStringLiteral("thumb"), remote ? QString() : thumbOf(entry)},
        });
    }
    return rows;
}

} // namespace

void Backend::refresh() {
    m_listingCache.clear();
    if (m_section == QLatin1String("folder") && !m_folder.isEmpty())
        openFolder(m_folder, false);
    startScan();
}

int Backend::childCount(const QString &path) const {
    return QDir(path).entryList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden).size();
}

void Backend::goUp() {
    if (m_section != QLatin1String("folder") || m_folder.isEmpty())
        return;
    const QString mountRoot = remoteMountRoot(m_folder);
    if (!mountRoot.isEmpty() && QDir::cleanPath(m_folder) == QDir::cleanPath(mountRoot)) {
        goBack();
        return;
    }
    const QString parent = QFileInfo(m_folder).absolutePath();
    if (parent == m_folder || !QFileInfo(parent).isDir())
        return;
    openFolder(parent, true);
}

bool Backend::isRemotePath(const QString &path) const {
    return !remoteMountRoot(path).isEmpty();
}

bool Backend::isPathLoading(const QString &path) const {
    const QString clean = QDir::cleanPath(path);
    return m_listingPending.contains(clean) || (m_folderLoading && QDir::cleanPath(m_folder) == clean);
}

QVariantList Backend::pathBreadcrumbs(const QString &rawPath) const {
    QVariantList out;
    if (rawPath.trimmed().isEmpty())
        return out;
    const QString clean = QDir::cleanPath(rawPath);
    const QString mountRoot = remoteMountRoot(clean);
    if (!mountRoot.isEmpty()) {
        out.append(QVariantMap{
            {QStringLiteral("label"), mountRoot.section(QLatin1Char('/'), -1)},
            {QStringLiteral("path"), mountRoot},
            {QStringLiteral("icon"), mountRoot.contains(QStringLiteral("/cloud/")) ? QStringLiteral("cloud") : QStringLiteral("server")},
        });
        const QString rel = clean.mid(mountRoot.size());
        QString cur = mountRoot;
        for (const QString &seg : rel.split(QLatin1Char('/'), Qt::SkipEmptyParts)) {
            cur += QLatin1Char('/') + seg;
            out.append(QVariantMap{{QStringLiteral("label"), seg}, {QStringLiteral("path"), cur}, {QStringLiteral("icon"), QStringLiteral("folder")}});
        }
        return out;
    }
    const QStringList parts = clean.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    QString cur;
    for (int i = 0; i < parts.size(); ++i) {
        cur += QLatin1Char('/') + parts[i];
        out.append(QVariantMap{
            {QStringLiteral("label"), parts[i]},
            {QStringLiteral("path"), cur},
            {QStringLiteral("icon"), i == 0 ? QStringLiteral("disk") : QStringLiteral("folder")},
        });
    }
    return out;
}

void Backend::navigateAndSelect(const QString &folderPath, const QString &itemPath) {
    const QString cleanFolder = QDir::cleanPath(folderPath);
    m_pendingSelectPath = itemPath;
    if (m_section == QLatin1String("folder") && QDir::cleanPath(m_folder) == cleanFolder) {
        const int idx = rowForPath(itemPath);
        if (idx >= 0) {
            select(idx);
            m_pendingSelectPath.clear();
        }
        return;
    }
    if (m_section != QLatin1String("folder"))
        m_cameFrom = m_section;
    m_forward.clear();
    openFolder(cleanFolder, true);
}

void Backend::navigate(const QString &path) {
    m_pendingSelectPath.clear();
    const QString clean = QDir::cleanPath(path);
    if (remoteMountRoot(clean) != clean) {
        const QFileInfo info(clean);
        if (!info.isDir()) {
            openPath(clean);
            return;
        }
    }
    if (m_section != QLatin1String("folder"))
        m_cameFrom = m_section;
    m_forward.clear();
    openFolder(clean, true);
}

void Backend::openFolder(const QString &clean, bool remember) {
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

    // Cloud/network FUSE mounts read asynchronously off the GUI thread so the
    // window never freezes ("Application Not Responding") on slow network I/O.
    if (!remoteMountRoot(clean).isEmpty()) {
        const quint64 seq = ++m_folderLoadSeq;
        m_folderLoading = true;
        m_folderEntries.clear();
        invalidateModelSource();
        m_title = QFileInfo(clean).fileName();
        if (m_title.isEmpty())
            m_title = clean;
        m_subtitle = tr("Loading…");
        emit viewChanged();

        const bool showHidden = m_showHidden;
        QPointer<Backend> self(this);
        QThreadPool::globalInstance()->start([self, clean, showHidden, seq] {
            QEventLoopLocker locker;
            QVector<Entry> entries = readFolder(clean, showHidden);
            QVariantList cachedRows;
            cachedRows.reserve(entries.size());
            for (const Entry &entry : entries) {
                cachedRows.append(QVariantMap{
                    {QStringLiteral("path"), entry.path},
                    {QStringLiteral("name"), entry.name},
                    {QStringLiteral("isDir"), entry.isDir},
                    {QStringLiteral("isApp"), false},
                    {QStringLiteral("kind"), entry.isDir ? Backend::tr("Folder") : entry.suffix.toUpper()},
                    {QStringLiteral("sizeText"), entry.isDir ? QString() : humanSize(entry.size)},
                    {QStringLiteral("dateText"), humanDate(entry.modified)},
                    {QStringLiteral("preview"), entry.isDir ? QStringLiteral("folder")
                        : entry.category == Category::Images ? QStringLiteral("image")
                        : entry.category == Category::Videos ? QStringLiteral("video")
                        : entry.category == Category::Music ? QStringLiteral("audio")
                        : QStringLiteral("none")},
                    {QStringLiteral("thumb"), QString()},
                });
            }
            if (!self)
                return;
            QMetaObject::invokeMethod(
                self,
                [self, clean, seq, entries = std::move(entries), cachedRows = std::move(cachedRows)]() mutable {
                    if (!self || self->m_folderLoadSeq != seq)
                        return;
                    self->m_folderLoading = false;
                    self->m_folderEntries = std::move(entries);
                    self->m_listingCache.insert(clean, {QDateTime::currentMSecsSinceEpoch(), std::move(cachedRows)});
                    self->invalidateModelSource();
                    self->applyView();
                    emit self->listingReady(clean);
                },
                Qt::QueuedConnection);
        });
        return;
    }

    ++m_folderLoadSeq;
    m_folderLoading = false;
    m_folderEntries = readFolder(clean, m_showHidden);
    invalidateModelSource();
    applyView();
}

void Backend::setQuery(const QString &query) {
    if (m_query == query)
        return;
    m_query = query;
    // A new sentence makes what the model said about the old one stale.
    m_assistant.clear();
    m_assistantExplanation.clear();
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
    // Every chip carries the words it was read from, and removing it removes
    // exactly those words from the field. The field stays the one truth: the
    // chips are what was read, never a second copy of the query.
    const QString words = chip.value(QStringLiteral("words")).toString();
    if (!words.isEmpty()) {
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
    if (layout != QLatin1String("grid") && layout != QLatin1String("list") && layout != QLatin1String("columns"))
        return;
    if (m_layout == layout)
        return;
    m_layout = layout;
    m_settings.setValue(QStringLiteral("layout"), m_layout);
    emit layoutChanged();
}

void Backend::cycleLayout() {
    if (m_layout == QLatin1String("grid"))
        setLayout(QStringLiteral("list"));
    else if (m_layout == QLatin1String("list"))
        setLayout(QStringLiteral("columns"));
    else
        setLayout(QStringLiteral("grid"));
}

void Backend::zoom(int delta) {
    setCardSize(m_cardSize + delta);
}

void Backend::setCardSize(int size) {
    const int bounded = qBound(140, size, 360);
    if (bounded == m_cardSize)
        return;
    m_cardSize = bounded;
    m_settings.setValue(QStringLiteral("cardSize"), m_cardSize);
    emit layoutChanged();
}

void Backend::setShowPathBar(bool on) {
    if (m_showPathBar == on)
        return;
    m_showPathBar = on;
    m_settings.setValue(QStringLiteral("ui/showPathBar"), on);
    emit preferencesChanged();
}

void Backend::setSpringLoaded(bool on) {
    if (m_springLoaded == on)
        return;
    m_springLoaded = on;
    m_settings.setValue(QStringLiteral("ui/springLoaded"), on);
    emit preferencesChanged();
}

void Backend::setShowSidebarCounts(bool on) {
    if (m_showSidebarCounts == on)
        return;
    m_showSidebarCounts = on;
    m_settings.setValue(QStringLiteral("ui/showSidebarCounts"), on);
    emit preferencesChanged();
}

void Backend::setHollywoodMode(bool on) {
    if (m_hollywoodMode == on)
        return;
    m_hollywoodMode = on;
    m_settings.setValue(QStringLiteral("ui/hollywoodMode"), on);
    emit preferencesChanged();
    if (on) {
        setMessage(tr("HOLLYWOOD MODE ENGAGED // ACCESS GRANTED"));
        playHackerSfx(QStringLiteral("engage"));
    } else {
        setMessage(tr("Hollywood Mode off"));
    }
}

void Backend::setHollywoodSound(bool on) {
    if (m_hollywoodSound == on)
        return;
    m_hollywoodSound = on;
    m_settings.setValue(QStringLiteral("ui/hollywoodSound"), on);
    emit preferencesChanged();
}

void Backend::setHideOfflineTailnet(bool on) {
    if (m_hideOfflineTailnet == on)
        return;
    m_hideOfflineTailnet = on;
    m_settings.setValue(QStringLiteral("ui/hideOfflineTailnet"), on);
    emit preferencesChanged();
}

void Backend::moveSidebarSection(int from, int to) {
    if (from < 0 || to < 0 || from >= m_sidebarOrder.size() || to >= m_sidebarOrder.size() || from == to)
        return;
    m_sidebarOrder.move(from, to);
    m_settings.setValue(QStringLiteral("ui/sidebarOrder"), m_sidebarOrder);
    emit preferencesChanged();
}

void Backend::toggleSidebarSection(const QString &key) {
    if (m_hiddenSidebarSections.contains(key))
        m_hiddenSidebarSections.removeAll(key);
    else
        m_hiddenSidebarSections.append(key);
    m_settings.setValue(QStringLiteral("ui/hiddenSidebarSections"), m_hiddenSidebarSections);
    emit preferencesChanged();
}

void Backend::resetSidebarOrder() {
    m_sidebarOrder = {QStringLiteral("favorites"), QStringLiteral("network"), QStringLiteral("library"),
                      QStringLiteral("tools"), QStringLiteral("workspaces"), QStringLiteral("searches")};
    m_hiddenSidebarSections.clear();
    m_settings.setValue(QStringLiteral("ui/sidebarOrder"), m_sidebarOrder);
    m_settings.setValue(QStringLiteral("ui/hiddenSidebarSections"), m_hiddenSidebarSections);
    emit preferencesChanged();
}

namespace {

// Synthesizes crisp 16-bit mono PCM WAV retro movie-hacker SFX once into the
// user's cache directory (zero external assets, zero overhead when off).
QString ensureHackerWav(const QString &kind) {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/sfx");
    QDir().mkpath(dir);
    const QString filePath = dir + QLatin1Char('/') + kind + QStringLiteral(".wav");
    if (QFileInfo::exists(filePath))
        return filePath;

    constexpr int sampleRate = 22050;
    QVector<qint16> pcm;
    auto appendTone = [&](double fStart, double fEnd, double secs, double amp, bool square = false) {
        const int n = int(secs * sampleRate);
        double phase = 0.0;
        for (int i = 0; i < n; ++i) {
            const double t = double(i) / double(qMax(1, n - 1));
            const double freq = fStart + (fEnd - fStart) * t;
            const double env = (t < 0.08 ? t / 0.08 : 1.0) * (1.0 - t * 0.85);
            phase += 2.0 * 3.14159265358979323846 * freq / sampleRate;
            const double wave = square ? (std::sin(phase) >= 0.0 ? 0.65 : -0.65) : std::sin(phase);
            pcm.append(qint16(qBound(-32000.0, wave * env * amp * 32000.0, 32000.0)));
        }
    };

    if (kind == QLatin1String("engage")) {
        appendTone(220, 220, 0.06, 0.28, true);
        appendTone(330, 330, 0.06, 0.28, true);
        appendTone(440, 440, 0.06, 0.30, true);
        appendTone(660, 880, 0.16, 0.32, false);
    } else if (kind == QLatin1String("breach")) {
        appendTone(523.25, 523.25, 0.055, 0.25, true);
        appendTone(783.99, 1046.5, 0.11, 0.28, false);
    } else if (kind == QLatin1String("scan")) {
        appendTone(420, 1480, 0.09, 0.22, false);
    } else if (kind == QLatin1String("transfer")) {
        appendTone(900, 1400, 0.04, 0.22, true);
        appendTone(1400, 700, 0.04, 0.22, true);
        appendTone(1100, 1760, 0.08, 0.24, false);
    } else {
        // Crisp key/cursor chirp.
        appendTone(1280, 980, 0.028, 0.16, true);
    }

    const quint32 dataBytes = quint32(pcm.size() * 2);
    const quint32 riffSize = 36 + dataBytes;
    QByteArray wav;
    wav.reserve(44 + int(dataBytes));
    auto put32 = [&](quint32 v) {
        char b[4] = {char(v & 0xff), char((v >> 8) & 0xff), char((v >> 16) & 0xff), char((v >> 24) & 0xff)};
        wav.append(b, 4);
    };
    auto put16 = [&](quint16 v) {
        char b[2] = {char(v & 0xff), char((v >> 8) & 0xff)};
        wav.append(b, 2);
    };
    wav.append("RIFF", 4); put32(riffSize); wav.append("WAVEfmt ", 8);
    put32(16); put16(1); put16(1); put32(sampleRate); put32(sampleRate * 2); put16(2); put16(16);
    wav.append("data", 4); put32(dataBytes);
    wav.append(reinterpret_cast<const char *>(pcm.constData()), int(dataBytes));

    QFile out(filePath);
    if (out.open(QIODevice::WriteOnly))
        out.write(wav);
    return filePath;
}

} // namespace

void Backend::playHackerSfx(const QString &kind) {
    if (!m_hollywoodMode || !m_hollywoodSound)
        return;
    if (QGuiApplication::platformName() == QLatin1String("offscreen"))
        return;
    static const QString player = [] {
        for (const char *cmd : {"pw-play", "paplay", "aplay"}) {
            const QString found = QStandardPaths::findExecutable(QString::fromLatin1(cmd));
            if (!found.isEmpty())
                return found;
        }
        return QString();
    }();
    if (player.isEmpty())
        return;
    const QString wav = ensureHackerWav(kind);
    QProcess::startDetached(player, {wav});
}

void Backend::copyEmail(const QString &address) {
    if (address.isEmpty())
        return;
    if (auto *clipboard = QGuiApplication::clipboard())
        clipboard->setText(address);
    setMessage(tr("Copied %1").arg(address));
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

void Backend::setSortDescending(bool descending) {
    if (m_descending == descending)
        return;
    m_descending = descending;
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
    const bool remote = !remoteMountRoot(entry->path).isEmpty();
    if (entry->isDir) {
        map.insert(QStringLiteral("sizeText"), entry->sizeKnown ? humanSize(entry->size) : QString());
        if (!remote)
            map.insert(QStringLiteral("children"), childCount(entry->path));
    } else if (!entry->isApp) {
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
    if (!remote) {
        const QVariantMap media = mediaDetails(entry->path, entry->suffix);
        for (auto it = media.begin(); it != media.end(); ++it)
            map.insert(it.key(), it.value());
        if (map.value(QStringLiteral("preview")).toString() == QLatin1String("text"))
            map.insert(QStringLiteral("text"), readTextPreview(entry->path));
    }
    if (!entry->text.isEmpty() && !entry->isApp)
        map.insert(QStringLiteral("fileText"), entry->text.left(4000));
    return map;
}

int Backend::rowForPath(const QString &path) const {
    for (int row = 0; row < m_model->count(); ++row)
        if (m_model->pathAt(row) == path)
            return row;
    return -1;
}

QString Backend::sizeForPaths(const QStringList &paths) const {
    qint64 bytes = 0;
    for (const QString &path : paths) {
        bool found = false;
        for (const Entry &entry : std::as_const(m_all)) {
            if (entry.path == path) {
                bytes += entry.size;
                found = true;
                break;
            }
        }
        if (!found) {
            const QFileInfo info(path);
            if (info.isFile())
                bytes += info.size();
        }
    }
    return humanSize(bytes);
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
    if (count == 0 || row < 0) {
        m_selected = -1;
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
    if (m_selected < 0)
        select(delta >= 0 ? 0 : m_model->count() - 1);
    else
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
    const QString program = terminal ? QStringLiteral("xdg-terminal-exec") : QStringLiteral("gio");
    QStringList arguments;
    if (terminal) {
        for (const QString &token : entry.command.split(QLatin1Char(' '), Qt::SkipEmptyParts))
            if (!token.startsWith(QLatin1Char('%')))
                arguments.append(token);
    } else {
        arguments << QStringLiteral("launch") << entry.path;
    }
    if (!QProcess::startDetached(program, arguments))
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

    // Never call blocking QDesktopServices::openUrl() on the GUI thread: when
    // no handler exists for a file (e.g. .torrent), xdg-desktop-portal-gtk pops
    // up a modal "Open With / Find in gnome-software" dialog that freezes the
    // app on Arch/Omarchy. Instead, check the MIME handler asynchronously and
    // either launch detached via gio/xdg-open or open Hylla's own Open With UI.
    const QString filePath = info.absoluteFilePath();
    const QString suffix = info.suffix().toLower();
    const QString fileName = info.fileName();
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, filePath, suffix, fileName] {
        QEventLoopLocker locker;
        const QString mime = QMimeDatabase().mimeTypeForFile(filePath).name();
        QString handler;
        const QString xdgMime = QStandardPaths::findExecutable(QStringLiteral("xdg-mime"));
        if (!xdgMime.isEmpty() && !mime.isEmpty()) {
            QProcess proc;
            proc.start(xdgMime, {QStringLiteral("query"), QStringLiteral("default"), mime});
            if (proc.waitForFinished(3000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0)
                handler = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
        }
        if (!self)
            return;
        if (!handler.isEmpty()) {
            const QString gio = QStandardPaths::findExecutable(QStringLiteral("gio"));
            const QString xdgOpen = QStandardPaths::findExecutable(QStringLiteral("xdg-open"));
            bool started = false;
            if (!gio.isEmpty())
                started = QProcess::startDetached(gio, {QStringLiteral("open"), filePath});
            else if (!xdgOpen.isEmpty())
                started = QProcess::startDetached(xdgOpen, {filePath});
            if (!started) {
                QMetaObject::invokeMethod(
                    self,
                    [self, fileName] {
                        if (self)
                            self->setMessage(tr("Couldn't open %1").arg(fileName));
                    },
                    Qt::QueuedConnection);
            }
            return;
        }
        QMetaObject::invokeMethod(
            self,
            [self, filePath, suffix, fileName] {
                if (!self)
                    return;
                self->setMessage(suffix.isEmpty()
                                     ? tr("No app installed to open %1").arg(fileName)
                                     : tr("No app installed for .%1 files").arg(suffix));
                emit self->noDefaultApp(filePath, suffix);
            },
            Qt::QueuedConnection);
    });
}

void Backend::reveal(int row) {
    revealPath(m_model->pathAt(row));
}

void Backend::revealPath(const QString &path) {
    if (path.isEmpty())
        return;
    const QString folder = QFileInfo(path).absolutePath();
    // Show it here first: the folder opens in this window with the file
    // picked, which is what "Show in folder" means in a file manager.
    if (m_section != QLatin1String("folder") || m_folder != folder)
        openFolder(folder, true);
    const int row = rowForPath(path);
    if (row >= 0)
        select(row);
}

void Backend::copyToClipboard(const QStringList &paths) {
    QStringList existing;
    for (const QString &path : paths)
        if (QFileInfo::exists(path))
            existing.append(path);
    if (existing.isEmpty())
        return;
    m_clipboard = existing;
    m_clipboardCut = false;
    emit clipboardChanged();
    // On the desktop's clipboard too, so another program can take it.
    QStringList urls;
    for (const QString &path : std::as_const(existing))
        urls.append(QUrl::fromLocalFile(path).toString());
    QProcess copy;
    copy.start(QStringLiteral("wl-copy"), {"--type", "text/uri-list"});
    if (copy.waitForStarted(2000)) {
        copy.write(urls.join(QLatin1Char('\n')).toUtf8());
        copy.closeWriteChannel();
        copy.waitForFinished(2000);
    }
    setMessage(existing.size() == 1 ? tr("Copied %1").arg(QFileInfo(existing.first()).fileName())
                                    : tr("Copied %n files", "", int(existing.size())));
}

void Backend::cutToClipboard(const QStringList &paths) {
    QStringList existing;
    for (const QString &path : paths)
        if (QFileInfo::exists(path))
            existing.append(path);
    if (existing.isEmpty())
        return;
    m_clipboard = existing;
    m_clipboardCut = true;
    emit clipboardChanged();
    setMessage(existing.size() == 1 ? tr("Cut %1").arg(QFileInfo(existing.first()).fileName())
                                    : tr("Cut %n files", "", int(existing.size())));
}

void Backend::clearClipboard() {
    if (m_clipboard.isEmpty() && !m_clipboardCut)
        return;
    m_clipboard.clear();
    m_clipboardCut = false;
    emit clipboardChanged();
}

void Backend::copyPaths(const QStringList &paths) {
    copyToClipboard(paths);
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
    qint64 freed = 0;
    for (const QString &path : std::as_const(existing))
        for (const Entry &entry : std::as_const(m_all))
            if (entry.path == path)
                freed += entry.size;

    // Snapshot existing trash entries so Ctrl+Z only restores what THIS trash
    // call just moved (not older deleted versions that happened to share the
    // same original path).
    QSet<QString> trashBefore;
    for (const Entry &entry : scanTrash())
        trashBefore.insert(entry.path);
    const QSet<QString> existingSet(existing.begin(), existing.end());

    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, existing, existingSet, trashBefore, freed](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            setMessage(tr("Couldn't move %n files to the trash", "", int(existing.size())));
            return;
        }
        // What went to the trash can be put back, so that is what undo holds.
        QStringList trashed;
        for (const Entry &entry : scanTrash()) {
            if (!trashBefore.contains(entry.path) && existingSet.contains(entry.trashedFrom))
                trashed.append(entry.path);
        }
        if (!trashed.isEmpty())
            rememberUndo({QStringLiteral("trash"), trashed, {}, {}}, tr("Moved to the trash"));

        removeFromLibrary(existing);
        m_lastFreed = freed;
        emit lastFreedChanged();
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
    rebuildPathIndex();

    // The folder being browsed is a live listing, and a clean up review list is
    // a copy, so both drop the trashed files themselves.
    QVector<Entry> folderKept;
    for (const Entry &entry : std::as_const(m_folderEntries))
        if (!gone.contains(entry.path))
            folderKept.append(entry);
    m_folderEntries = std::move(folderKept);
    invalidateModelSource();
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
    const QStorageInfo storage(QDir::homePath());
    if (storage.isValid()) {
        m_diskTotal = storage.bytesTotal();
        m_diskFree = storage.bytesAvailable();
    }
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

void Backend::movePin(int from, int to) {
    if (from < 0 || to < 0 || from >= m_pins.size() || to >= m_pins.size() || from == to)
        return;
    m_pins.move(from, to);
    m_settings.setValue(QStringLiteral("pins"), m_pins);
    emit pinsChanged();
}

void Backend::startExternalDrag(QObject *window, const QStringList &paths) {
    if (paths.isEmpty() || QGuiApplication::platformName() == QLatin1String("offscreen"))
        return;
    QList<QUrl> urls;
    for (const QString &path : paths) {
        if (!path.isEmpty() && QFileInfo::exists(path))
            urls.append(QUrl::fromLocalFile(path));
    }
    if (urls.isEmpty())
        return;
    auto *drag = new QDrag(window ? window : this);
    auto *mime = new QMimeData;
    mime->setUrls(urls);
    drag->setMimeData(mime);
    drag->exec(Qt::CopyAction | Qt::MoveAction, Qt::CopyAction);
}

QVariantMap Backend::snapshotState() const {
    return {
        {QStringLiteral("section"), m_section},
        {QStringLiteral("folder"), m_folder},
        {QStringLiteral("query"), m_query},
        {QStringLiteral("title"), m_title.isEmpty() ? tr("Home") : m_title},
    };
}

void Backend::restoreState(const QVariantMap &state) {
    const QString sec = state.value(QStringLiteral("section")).toString();
    const QString folderPath = state.value(QStringLiteral("folder")).toString();
    const QString q = state.value(QStringLiteral("query")).toString();
    if (sec == QLatin1String("folder") && !folderPath.isEmpty()) {
        openFolder(folderPath, false);
        if (!q.isEmpty())
            setQuery(q);
        return;
    }
    if (!q.isEmpty() && sec == QLatin1String("search")) {
        openSearch(q);
        return;
    }
    setSection(sec.isEmpty() ? QStringLiteral("home") : sec);
    if (!q.isEmpty())
        setQuery(q);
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
// The words inside files — screenshots, PDFs, office documents, text — read
// once each, in the background, so a search for a word you saw in a document
// finds the document.
void Backend::rebuildPathIndex() {
    m_pathIndex.clear();
    m_pathIndex.reserve(m_all.size());
    for (int i = 0; i < m_all.size(); ++i)
        m_pathIndex.insert(m_all[i].path, i);
}

void Backend::indexImageTexts() {
    if (m_readingText)
        return;
    // Prioritize documents, text files and screenshots before regular photos
    // so the most searchable content is ready first.
    QStringList priority;
    QStringList photos;
    static const QSet<QString> imageSuffixes{"png", "jpg", "jpeg", "webp", "bmp", "tif", "tiff", "gif"};
    static const QSet<QString> docSuffixes{
        "pdf", "docx", "odt", "pptx", "xlsx", "txt", "md", "markdown", "org", "rst", "tex", "csv", "tsv", "json",
        "yaml", "yml", "toml", "ini", "conf", "log", "srt", "vtt", "html", "htm", "xml", "svg", "js", "ts", "py",
        "c", "cc", "cpp", "h", "hpp", "rs", "go", "lua", "sh", "bash", "zsh", "fish", "css", "scss", "sql",
        "desktop", "service"};
    for (const Entry &entry : std::as_const(m_all)) {
        if (entry.isApp || entry.size == 0 || entry.size > 40LL * 1000 * 1000)
            continue;
        if (docSuffixes.contains(entry.suffix) || isScreenshot(entry))
            priority.append(entry.path);
        else if (imageSuffixes.contains(entry.suffix))
            photos.append(entry.path);
    }
    QStringList readable = std::move(priority);
    readable.append(photos);
    if (readable.isEmpty())
        return;

    m_readingText = true;
    emit textIndexChanged();
    QPointer<Backend> self(this);
    m_textWatcher.setFuture(QtConcurrent::run([self, readable] {
        QEventLoopLocker locker;
        QVector<QPair<QString, QString>> batch;
        batch.reserve(48);
        auto flush = [&] {
            if (batch.isEmpty() || !self)
                return;
            auto chunk = std::move(batch);
            batch.clear();
            batch.reserve(48);
            QMetaObject::invokeMethod(
                self,
                [self, chunk = std::move(chunk)] {
                    if (!self)
                        return;
                    for (const auto &pair : chunk)
                        self->setEntryText(pair.first, pair.second);
                },
                Qt::QueuedConnection);
        };
        indexFileTexts(
            readable,
            [&](const QString &path, const QString &text) {
                batch.append({path, text});
                if (batch.size() >= 48)
                    flush();
            },
            [self] { return self.isNull(); });
        flush();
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
    const auto it = m_pathIndex.constFind(path);
    if (it == m_pathIndex.constEnd())
        return;
    const int idx = it.value();
    if (idx < 0 || idx >= m_all.size() || m_all[idx].path != path)
        return;
    const QString clipped = text.left(40000);
    if (m_all[idx].text == clipped)
        return;
    m_all[idx].text = clipped;
    invalidateModelSource();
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
        QSet<QString> identicalPaths;
        for (auto it = byHash.begin(); it != byHash.end(); ++it) {
            if (it.value().size() < 2)
                continue;
            for (const DuplicateFile &file : std::as_const(it.value()))
                identicalPaths.insert(file.path);
            DuplicateGroup group{QStringLiteral("identical"), it.value()};
            groups->append(group);
        }

        // Look-alike photos: real burst or resized photographs only.
        // Screenshots (terminal captures, UI windows, etc.) are excluded so
        // they only ever match as byte-identical SHA-256 duplicates.
        struct Hashed {
            ImageSignature sig;
            DuplicateFile file;
        };
        QVector<Hashed> photos;
        for (const Entry &entry : entries) {
            if (entry.category != Category::Images || entry.size < 20 * 1000 || entry.size > 40LL * 1000 * 1000)
                continue;
            if (isScreenshot(entry) || identicalPaths.contains(entry.path))
                continue;
            const ImageSignature sig = computePhotoSignature(entry.path);
            if (!sig.valid)
                continue;
            photos.append({sig, {entry.path, entry.name, entry.size}});
            if (photos.size() >= 4000)
                break;
        }
        QHash<quint64, QVector<int>> buckets;
        for (int i = 0; i < photos.size(); ++i)
            buckets[photos[i].sig.hHash >> 54].append(i);
        QSet<int> used;
        for (int i = 0; i < photos.size(); ++i) {
            if (used.contains(i))
                continue;
            QVector<DuplicateFile> alike{photos[i].file};
            const quint64 bucket = photos[i].sig.hHash >> 54;
            for (quint64 near = bucket > 1 ? bucket - 1 : 0; near <= bucket + 1 && near <= 0x3ff; ++near) {
                const auto found = buckets.constFind(near);
                if (found == buckets.constEnd())
                    continue;
                for (int j : *found) {
                    if (j <= i || used.contains(j))
                        continue;
                    if (areSimilarPhotos(photos[i].sig, photos[j].sig)) {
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
        m_keep.assign(m_duplicates.size(), 0);
        m_duplicatesScanned = true;
        m_dupBusy = false;
        recomputeDuplicates();
    });
}

void Backend::recomputeDuplicates() {
    if (m_keep.size() != m_duplicates.size())
        m_keep.resize(m_duplicates.size());
    m_dupGroups.clear();
    m_duplicatesBytes = 0;
    for (int i = 0; i < m_duplicates.size(); ++i) {
        const DuplicateGroup &group = m_duplicates[i];
        if (group.files.size() < 2)
            continue;
        if (m_keep[i] < 0 || m_keep[i] >= group.files.size())
            m_keep[i] = 0;
        QVariantList files;
        qint64 freeable = 0;
        for (int j = 0; j < group.files.size(); ++j) {
            const DuplicateFile &file = group.files[j];
            if (j != m_keep[i])
                freeable += file.size;
            const QString folderPath = QFileInfo(file.path).absolutePath();
            const QString folderLabel = QFileInfo(folderPath).fileName();
            files.append(QVariantMap{
                {QStringLiteral("path"), file.path},
                {QStringLiteral("name"), file.name},
                {QStringLiteral("folderName"), folderLabel.isEmpty() ? folderPath : folderLabel},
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
        m_modelSource = ModelSource::Cleanup;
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

// ------------------------------------------------------------- the library

void Backend::applyAssistantFilter(const QVariantMap &filter, const QString &explanation) {
    if (filter.isEmpty())
        return;
    m_assistant = filter;
    m_assistantExplanation = explanation;
    applyView();
}

void Backend::setSearchEverywhere(bool everywhere) {
    if (m_searchEverywhere == everywhere)
        return;
    m_searchEverywhere = everywhere;
    m_settings.setValue(QStringLiteral("searchEverywhere"), everywhere);
    emit searchScopeChanged();
    if (!m_query.isEmpty())
        applyView();
}

QVariantList Backend::appsForOpening() const {
    QVariantList apps;
    for (const Entry &entry : std::as_const(m_all)) {
        if (!entry.isApp || entry.suffix == QLatin1String("terminal"))
            continue;
        apps.append(QVariantMap{
            {QStringLiteral("name"), entry.name},
            {QStringLiteral("path"), entry.path},
            {QStringLiteral("icon"), QStringLiteral("image://app/") + QString::fromLatin1(QUrl::toPercentEncoding(entry.iconName))},
            {QStringLiteral("comment"), entry.comment},
        });
    }
    std::sort(apps.begin(), apps.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("name")).toString().compare(b.toMap().value(QStringLiteral("name")).toString(),
                                                                        Qt::CaseInsensitive) < 0;
    });
    return apps;
}

void Backend::openWith(const QString &desktopPath, const QString &filePath) {
    QFile file(desktopPath);
    if (!file.open(QIODevice::ReadOnly) || !QFileInfo::exists(filePath)) {
        setMessage(tr("Couldn't start %1").arg(QFileInfo(desktopPath).completeBaseName()));
        return;
    }
    QString exec;
    bool terminal = false;
    bool inside = false;
    while (!file.atEnd()) {
        const QString line = QString::fromUtf8(file.readLine()).trimmed();
        if (line.startsWith(QLatin1Char('['))) {
            inside = line == QLatin1String("[Desktop Entry]");
            continue;
        }
        if (!inside)
            continue;
        if (line.startsWith(QLatin1String("Exec=")))
            exec = line.mid(5).trimmed();
        else if (line == QLatin1String("Terminal=true"))
            terminal = true;
    }
    if (exec.isEmpty()) {
        setMessage(tr("Couldn't start %1").arg(QFileInfo(desktopPath).completeBaseName()));
        return;
    }

    // %f and %u are this file; the rest of the field codes are not ours to fill.
    bool tookTheFile = false;
    QStringList tokens = QProcess::splitCommand(exec);
    QStringList arguments;
    for (const QString &token : std::as_const(tokens)) {
        if (token == QLatin1String("%f") || token == QLatin1String("%u") || token == QLatin1String("%F")
            || token == QLatin1String("%U")) {
            arguments.append(filePath);
            tookTheFile = true;
        } else if (token.startsWith(QLatin1Char('%'))) {
            continue;
        } else {
            arguments.append(token);
        }
    }
    if (!tookTheFile)
        arguments.append(filePath);
    if (arguments.isEmpty())
        return;

    const QString program = arguments.takeFirst();
    const QStringList full = terminal ? QStringList{QStringLiteral("xdg-terminal-exec"), program} + arguments
                                      : QStringList{program} + arguments;
    if (!QProcess::startDetached(full.first(), full.mid(1)))
        setMessage(tr("Couldn't start %1").arg(QFileInfo(desktopPath).completeBaseName()));
}

void Backend::revealInFileManager(int row) {
    const QString path = m_model->pathAt(row);
    if (path.isEmpty())
        return;
    const QString folder = QFileInfo(path).absolutePath();
    if (!QProcess::startDetached(QStringLiteral("omarchy-launch-files"), {folder}))
        QDesktopServices::openUrl(QUrl::fromLocalFile(folder));
}

void Backend::clearAssistant() {
    m_assistant.clear();
    m_assistantExplanation.clear();
    applyView();
}

void Backend::saveSearch(const QString &name) {
    const QString query = m_query.trimmed();
    if (query.isEmpty())
        return;
    const QString label = name.trimmed().isEmpty() ? query : name.trimmed();
    for (QVariant &entry : m_searches) {
        QVariantMap map = entry.toMap();
        if (map.value(QStringLiteral("name")).toString() == label) {
            map.insert(QStringLiteral("query"), query);
            entry = map;
            m_settings.setValue(QStringLiteral("searches"), m_searches);
            emit searchesChanged();
            setMessage(tr("Saved “%1”").arg(label));
            return;
        }
    }
    m_searches.append(QVariantMap{{QStringLiteral("name"), label}, {QStringLiteral("query"), query}});
    m_settings.setValue(QStringLiteral("searches"), m_searches);
    emit searchesChanged();
    setMessage(tr("Saved “%1”").arg(label));
}

void Backend::removeSearch(const QString &name) {
    for (int i = 0; i < m_searches.size(); ++i) {
        if (m_searches.at(i).toMap().value(QStringLiteral("name")).toString() != name)
            continue;
        m_searches.removeAt(i);
        m_settings.setValue(QStringLiteral("searches"), m_searches);
        emit searchesChanged();
        return;
    }
}

void Backend::openSearch(const QString &query) {
    m_view = QStringLiteral("library");
    m_section = QStringLiteral("search");
    m_folder.clear();
    m_cleanupTitle.clear();
    m_assistant.clear();
    m_query = query;
    m_selected = 0;
    if (m_section == QLatin1String("folder"))
        m_folderEntries.clear();
    applyView();
}

void Backend::dismissWelcome() {
    if (!m_welcome)
        return;
    m_welcome = false;
    m_settings.setValue(QStringLiteral("welcome/done"), true);
    emit welcomeChanged();
}

void Backend::showWelcome() {
    if (m_welcome)
        return;
    m_welcome = true;
    emit welcomeChanged();
}

QVariantList Backend::treemap(qreal width, qreal height) const {
    QVariantList tiles;
    if (width <= 0 || height <= 0)
        return tiles;

    QVector<Entry> files;
    for (const Entry &entry : std::as_const(m_all))
        if (!entry.isApp && entry.size > 0)
            files.append(entry);
    if (files.isEmpty())
        return tiles;
    std::sort(files.begin(), files.end(), [](const Entry &a, const Entry &b) { return a.size > b.size; });

    // A few hundred rectangles is already more than an eye can pick apart, so
    // the smallest are summed into one tile rather than drawn as dust.
    const int limit = 220;
    qint64 rest = 0;
    if (files.size() > limit) {
        for (int i = limit; i < files.size(); ++i)
            rest += files[i].size;
        files.resize(limit);
    }

    QVector<qreal> areas;
    areas.reserve(files.size() + 1);
    for (const Entry &entry : std::as_const(files))
        areas.append(qreal(entry.size));
    if (rest > 0)
        areas.append(qreal(rest));

    const QVector<QRectF> rects = squarify(areas, QRectF(0, 0, width, height));
    for (int i = 0; i < files.size() && i < rects.size(); ++i) {
        const Entry &entry = files[i];
        const QRectF rect = rects[i];
        tiles.append(QVariantMap{
            {QStringLiteral("x"), rect.x()},
            {QStringLiteral("y"), rect.y()},
            {QStringLiteral("w"), rect.width()},
            {QStringLiteral("h"), rect.height()},
            {QStringLiteral("path"), entry.path},
            {QStringLiteral("name"), entry.name},
            {QStringLiteral("kind"), entry.suffix.toUpper()},
            {QStringLiteral("bytes"), entry.size},
            {QStringLiteral("sizeText"), humanSize(entry.size)},
            {QStringLiteral("category"), categoryKey(entry.category)},
            {QStringLiteral("thumb"), thumbOf(entry)},
            {QStringLiteral("rest"), false},
        });
    }
    if (rest > 0 && rects.size() > files.size()) {
        const QRectF rect = rects[files.size()];
        tiles.append(QVariantMap{
            {QStringLiteral("x"), rect.x()},
            {QStringLiteral("y"), rect.y()},
            {QStringLiteral("w"), rect.width()},
            {QStringLiteral("h"), rect.height()},
            {QStringLiteral("path"), QString()},
            {QStringLiteral("name"), tr("%n more files", "", int(m_all.size() - int(files.size())))},
            {QStringLiteral("kind"), QString()},
            {QStringLiteral("bytes"), rest},
            {QStringLiteral("sizeText"), humanSize(rest)},
            {QStringLiteral("category"), QStringLiteral("other")},
            {QStringLiteral("thumb"), QString()},
            {QStringLiteral("rest"), true},
        });
    }
    return tiles;
}

void Backend::zoomBy(qreal factor) {
    if (factor <= 0 || qFuzzyCompare(factor, 1.0))
        return;
    const int next = qBound(140, int(std::lround(double(m_cardSize) * factor)), 360);
    if (next == m_cardSize)
        return;
    m_cardSize = next;
    m_settings.setValue(QStringLiteral("cardSize"), m_cardSize);
    emit layoutChanged();
}

void Backend::newFolder() {
    const QString base = m_section == QLatin1String("folder") && !m_folder.isEmpty() ? m_folder : QDir::homePath();
    QString name = tr("New folder");
    for (int i = 2; QFileInfo::exists(base + QLatin1Char('/') + name); ++i)
        name = tr("New folder %1").arg(i);
    if (!QDir().mkpath(base + QLatin1Char('/') + name)) {
        setMessage(tr("Couldn't make a folder in %1").arg(base));
        return;
    }
    rememberUndo({QStringLiteral("folder"), {base + QLatin1Char('/') + name}, {}, {}},
                 tr("Made %1").arg(name));
    setMessage(tr("Made %1").arg(name));
    if (m_section == QLatin1String("folder"))
        openFolder(base, false);
}

bool Backend::renamePath(const QString &path, const QString &newName) {
    const QFileInfo info(path);
    const QString name = newName.trimmed();
    if (!info.exists() || name.isEmpty() || name.contains(QLatin1Char('/'))) {
        setMessage(tr("That name can't be used"));
        return false;
    }
    if (name == info.fileName())
        return true;
    const QString target = info.absolutePath() + QLatin1Char('/') + name;
    if (QFileInfo::exists(target)) {
        setMessage(tr("There is already something called %1").arg(name));
        return false;
    }
    if (!QFile::rename(path, target)) {
        setMessage(tr("Couldn't rename it"));
        return false;
    }
    rememberUndo({QStringLiteral("rename"), {path}, target, {}},
                 tr("Renamed to %1").arg(name));

    // The index holds the old name until it is patched, and a filter that
    // matched the old name would hide the renamed file until the next scan.
    for (Entry &entry : m_all) {
        if (entry.path != path)
            continue;
        entry.path = target;
        entry.name = name;
        entry.suffix = QFileInfo(target).suffix().toLower();
        entry.category = categoryForSuffix(entry.suffix);
        entry.modified = QFileInfo(target).lastModified().toMSecsSinceEpoch();
        break;
    }
    setMessage(tr("Renamed to %1").arg(name));
    rebuildPathIndex();
    invalidateModelSource();
    applyView();
    refreshIndex();
    return true;
}

void Backend::openTerminal(const QString &folder) {
    const QString directory = !folder.isEmpty() ? folder
        : (m_section == QLatin1String("folder") && !m_folder.isEmpty() ? m_folder
                                                                      : QFileInfo(m_model->pathAt(m_selected)).absolutePath());
    const QString place = QFileInfo(directory).isDir() ? directory : QDir::homePath();
    // The desktop's own terminal, in the folder the pointer asked about.
    if (!QProcess::startDetached(QStringLiteral("xdg-terminal-exec"), {}, place))
        setMessage(tr("Couldn't open a terminal in %1").arg(place.section(QLatin1Char('/'), -1)));
}

void Backend::compressPaths(const QStringList &paths) {
    auto existsOnDisk = [](const QString &p) {
        struct stat st{};
        return ::lstat(QFile::encodeName(p).constData(), &st) == 0;
    };
    QStringList sources;
    for (const QString &path : paths)
        if (existsOnDisk(path))
            sources.append(QFileInfo(path).absoluteFilePath());
    if (sources.isEmpty())
        return;

    const QFileInfo first(sources.first());
    const QString parent = first.absolutePath();
    QString name = sources.size() == 1 ? first.completeBaseName() : QFileInfo(parent).fileName();
    if (name.isEmpty())
        name = tr("Archive");
    QString target = parent + QLatin1Char('/') + name + QStringLiteral(".zip");
    for (int i = 2; existsOnDisk(target); ++i)
        target = parent + QLatin1Char('/') + name + QStringLiteral(" %1.zip").arg(i);

    bool sameParent = true;
    for (const QString &source : std::as_const(sources)) {
        if (QFileInfo(source).absolutePath() != parent) {
            sameParent = false;
            break;
        }
    }

    QString workDir = parent;
    QStringList arguments{QStringLiteral("-r"), QStringLiteral("-q"), target};
    QSharedPointer<QTemporaryDir> staging;

    if (sameParent) {
        for (const QString &source : std::as_const(sources))
            arguments.append(QFileInfo(source).fileName());
    } else {
        // Files span multiple folders: stage explicit symlinks to ONLY the
        // selected sources so zip never picks up an unselected sibling file
        // with the same name in another folder. Preserve relative parent names
        // when two selected sources share the same basename.
        staging = QSharedPointer<QTemporaryDir>::create();
        if (!staging->isValid()) {
            setMessage(tr("Couldn't pack %n files", "", int(sources.size())));
            return;
        }
        QHash<QString, int> nameCounts;
        for (const QString &source : std::as_const(sources))
            nameCounts[QFileInfo(source).fileName()] += 1;

        QStringList entries;
        for (const QString &source : std::as_const(sources)) {
            const QFileInfo fi(source);
            const QString base = fi.fileName();
            QString relEntry = base;
            if (nameCounts.value(base) > 1) {
                QString folderTag = QFileInfo(fi.absolutePath()).fileName();
                if (folderTag.isEmpty())
                    folderTag = QStringLiteral("folder");
                QString dirName = folderTag;
                QString candidate = staging->filePath(dirName + QLatin1Char('/') + base);
                for (int n = 2; existsOnDisk(candidate); ++n) {
                    dirName = folderTag + QStringLiteral("_%1").arg(n);
                    candidate = staging->filePath(dirName + QLatin1Char('/') + base);
                }
                if (!QDir().mkpath(staging->filePath(dirName))) {
                    setMessage(tr("Couldn't pack %n files", "", int(sources.size())));
                    return;
                }
                relEntry = dirName + QLatin1Char('/') + base;
            }
            const QString linkPath = staging->filePath(relEntry);
            if (::symlink(QFile::encodeName(source).constData(), QFile::encodeName(linkPath).constData()) != 0) {
                setMessage(tr("Couldn't pack %n files", "", int(sources.size())));
                return;
            }
            entries.append(relEntry);
        }
        workDir = staging->path();
        arguments.append(entries);
    }

    auto *process = new QProcess(this);
    process->setWorkingDirectory(workDir);
    connect(process, &QProcess::finished, this, [this, process, sources, target, staging](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        struct stat st{};
        const bool produced = ::lstat(QFile::encodeName(target).constData(), &st) == 0;
        if (status != QProcess::NormalExit || code != 0 || !produced) {
            if (produced)
                QFile::remove(target);
            setMessage(tr("Couldn't pack %n files", "", int(sources.size())));
            return;
        }
        rememberUndo({QStringLiteral("compress"), {target}, {}, {}}, tr("Compressed"));
        setMessage(sources.size() == 1 ? tr("Packed %1").arg(QFileInfo(sources.first()).fileName())
                                       : tr("Packed %n files", "", int(sources.size())));
        startScan();
    });
    connect(process, &QProcess::errorOccurred, this, [this, process, sources, staging](QProcess::ProcessError) {
        process->deleteLater();
        setMessage(tr("Couldn't pack %n files", "", int(sources.size())));
    });
    process->start(QStringLiteral("zip"), arguments);
}

bool Backend::isArchive(const QString &path) const {
    return isArchiveFile(path);
}

void Backend::inspectArchive(const QString &path, const QString &password) {
    if (!isArchiveFile(path)) {
        m_archiveInfo.clear();
        m_archiveBusy = false;
        emit archiveChanged();
        return;
    }
    m_archiveBusy = true;
    emit archiveChanged();
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, path, password] {
        QEventLoopLocker locker;
        const QVariantMap info = listArchiveContents(path, password);
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, info] {
                if (!self)
                    return;
                self->m_archiveInfo = info;
                self->m_archiveBusy = false;
                emit self->archiveChanged();
            },
            Qt::QueuedConnection);
    });
}

void Backend::extractArchiveWithOptions(const QString &path, bool intoSubfolder, const QString &password) {
    if (m_taskRunning) {
        setMessage(tr("Another task is already running"));
        return;
    }
    const ArchiveMeta meta = inspectArchiveVolumes(path);
    if (!meta.isArchive)
        return;
    const QFileInfo primary(meta.primaryPath);
    QString destination = intoSubfolder ? primary.absolutePath() + QLatin1Char('/') + meta.baseName : primary.absolutePath();
    if (intoSubfolder && QFileInfo::exists(destination)) {
        for (int n = 2; n < 1000; ++n) {
            const QString candidate = destination + QStringLiteral(" %1").arg(n);
            if (!QFileInfo::exists(candidate)) {
                destination = candidate;
                break;
            }
        }
    }
    auto state = QSharedPointer<TaskState>::create();
    m_task = state;
    m_taskRunning = true;
    m_taskProgress = 0;
    m_taskLabel = tr("Unpacking %1…").arg(primary.fileName());
    emit taskChanged();

    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, primaryPath = meta.primaryPath, destination, password, state] {
        QEventLoopLocker locker;
        QString err;
        auto onProgress = [self, state](int pct) {
            if (!self)
                return;
            QMetaObject::invokeMethod(
                self,
                [self, state, pct] {
                    if (!self || self->m_task != state)
                        return;
                    if (self->m_taskProgress != pct) {
                        self->m_taskProgress = pct;
                        emit self->taskChanged();
                    }
                },
                Qt::QueuedConnection);
        };
        const bool ok = extractArchiveTo(primaryPath, destination, password, &err, onProgress, &state->cancel);
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, destination, err, state] {
                if (!self)
                    return;
                if (self->m_task == state) {
                    self->m_taskRunning = false;
                    self->m_taskProgress = ok ? 100 : 0;
                    self->m_task.clear();
                    emit self->taskChanged();
                }
                if (!ok) {
                    self->setMessage(state->cancel.load() ? tr("Stopped")
                                     : (err.isEmpty() ? tr("Couldn't unpack it") : err));
                    return;
                }
                const QString folderName = QFileInfo(destination).fileName();
                self->setMessage(tr("Unpacked into %1").arg(folderName) + QStringLiteral(" ✓"));
                if (self->m_section == QLatin1String("folder")) {
                    self->m_listingCache.clear();
                    self->openFolder(self->m_folder, false);
                    const int row = self->rowForPath(destination);
                    if (row >= 0)
                        self->select(row);
                }
                self->startScan();
            },
            Qt::QueuedConnection);
    });
}

void Backend::extractArchive(const QString &path) {
    const ArchiveMeta meta = inspectArchiveVolumes(path);
    if (!meta.isArchive)
        return;
    const QFileInfo archive(meta.primaryPath);
    if (!archive.isFile())
        return;

    const QVariantMap listed = listArchiveContents(meta.primaryPath);
    QSet<QString> tops;
    for (const QVariant &v : listed.value(QStringLiteral("entries")).toList()) {
        const QString p = v.toMap().value(QStringLiteral("path")).toString();
        const QString top = p.section(QLatin1Char('/'), 0, 0);
        if (!top.isEmpty())
            tops.insert(top);
    }
    const QString destination = tops.size() == 1
        ? archive.absolutePath()
        : archive.absolutePath() + QLatin1Char('/') + meta.baseName;

    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, primaryPath = meta.primaryPath, destination] {
        QEventLoopLocker locker;
        QString err;
        const bool ok = extractArchiveTo(primaryPath, destination, {}, &err);
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, destination, err] {
                if (!self)
                    return;
                if (!ok) {
                    self->setMessage(err.isEmpty() ? tr("Couldn't unpack it") : err);
                    return;
                }
                self->setMessage(tr("Unpacked into %1").arg(destination.section(QLatin1Char('/'), -1)));
                if (self->m_section == QLatin1String("folder"))
                    self->openFolder(self->m_folder, false);
                self->startScan();
            },
            Qt::QueuedConnection);
    });
}

QVariantList Backend::previewBatchRename(const QStringList &paths, const QString &mode, const QString &a,
                                         const QString &b, int startNumber, int padWidth, bool useRegex) const {
    QVariantList rows;
    QSet<QString> plannedTargets;
    int seq = startNumber;
    const int pad = qBound(1, padWidth, 6);
    const QRegularExpression rx(useRegex ? a : QString());

    for (const QString &path : paths) {
        const QFileInfo info(path);
        if (!info.exists())
            continue;
        const QString oldName = info.fileName();
        const QString ext = info.isDir() || info.suffix().isEmpty() ? QString() : QLatin1Char('.') + info.suffix();
        const QString stem = ext.isEmpty() ? oldName : oldName.chopped(ext.size());
        QString nextName = oldName;

        if (mode == QLatin1String("replace")) {
            if (!a.isEmpty()) {
                if (useRegex && rx.isValid()) {
                    QString copy = oldName;
                    copy.replace(rx, b);
                    nextName = copy;
                } else {
                    QString copy = oldName;
                    copy.replace(a, b);
                    nextName = copy;
                }
            }
        } else if (mode == QLatin1String("affix")) {
            nextName = a + stem + b + ext;
        } else if (mode == QLatin1String("sequence")) {
            const QString base = a.trimmed().isEmpty() ? QStringLiteral("File") : a.trimmed();
            const QString num = QString::number(seq++).rightJustified(pad, QLatin1Char('0'));
            nextName = base + b + num + ext;
        }

        nextName = nextName.trimmed();
        const bool invalid = nextName.isEmpty() || nextName.contains(QLatin1Char('/'));
        const QString targetPath = info.absolutePath() + QLatin1Char('/') + nextName;
        const bool unchanged = nextName == oldName;
        const bool clash = !unchanged && !invalid && (QFileInfo::exists(targetPath) || plannedTargets.contains(targetPath));
        if (!invalid && !clash)
            plannedTargets.insert(targetPath);

        rows.append(QVariantMap{
            {QStringLiteral("path"), path},
            {QStringLiteral("oldName"), oldName},
            {QStringLiteral("newName"), nextName},
            {QStringLiteral("changed"), !unchanged && !invalid && !clash},
            {QStringLiteral("clash"), clash || invalid},
        });
    }
    return rows;
}

int Backend::applyBatchRename(const QStringList &paths, const QString &mode, const QString &a,
                              const QString &b, int startNumber, int padWidth, bool useRegex) {
    const QVariantList plan = previewBatchRename(paths, mode, a, b, startNumber, padWidth, useRegex);
    int renamed = 0;
    for (const QVariant &item : plan) {
        const QVariantMap row = item.toMap();
        if (!row.value(QStringLiteral("changed")).toBool())
            continue;
        if (renamePath(row.value(QStringLiteral("path")).toString(), row.value(QStringLiteral("newName")).toString()))
            ++renamed;
    }
    if (renamed > 0)
        setMessage(tr("Renamed %n files", "", renamed));
    else
        setMessage(tr("Nothing to rename"));
    return renamed;
}

void Backend::saveWorkspace(const QString &name, const QVariantMap &state) {
    const QString label = name.trimmed();
    if (label.isEmpty())
        return;
    QVariantMap entry = state;
    entry[QStringLiteral("name")] = label;
    for (int i = 0; i < m_workspaces.size(); ++i) {
        if (m_workspaces[i].toMap().value(QStringLiteral("name")).toString() == label) {
            m_workspaces[i] = entry;
            m_settings.setValue(QStringLiteral("workspaces"), m_workspaces);
            emit workspacesChanged();
            setMessage(tr("Saved workspace “%1”").arg(label));
            return;
        }
    }
    m_workspaces.append(entry);
    m_settings.setValue(QStringLiteral("workspaces"), m_workspaces);
    emit workspacesChanged();
    setMessage(tr("Saved workspace “%1”").arg(label));
}

void Backend::removeWorkspace(const QString &name) {
    for (int i = 0; i < m_workspaces.size(); ++i) {
        if (m_workspaces[i].toMap().value(QStringLiteral("name")).toString() == name) {
            m_workspaces.removeAt(i);
            m_settings.setValue(QStringLiteral("workspaces"), m_workspaces);
            emit workspacesChanged();
            return;
        }
    }
}

void Backend::convertImage(const QString &path, const QString &format) {
    const QFileInfo info(path);
    const QString fmt = format.toLower();
    if (!info.isFile() || !QStringList{"webp", "png", "jpg"}.contains(fmt))
        return;
    QString outPath = info.absolutePath() + QLatin1Char('/') + info.completeBaseName() + QLatin1Char('.') + fmt;
    if (QFileInfo::exists(outPath)) {
        for (int n = 2; n < 1000; ++n) {
            const QString candidate = info.absolutePath() + QLatin1Char('/') + info.completeBaseName()
                + QStringLiteral("-%1.").arg(n) + fmt;
            if (!QFileInfo::exists(candidate)) {
                outPath = candidate;
                break;
            }
        }
    }
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, path, outPath, fmt] {
        QEventLoopLocker locker;
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QImage img = reader.read();
        bool ok = false;
        if (!img.isNull()) {
            QSaveFile out(outPath);
            out.setDirectWriteFallback(false);
            const char *qtFmt = fmt == QLatin1String("jpg") ? "JPEG" : fmt == QLatin1String("webp") ? "WEBP" : "PNG";
            if (out.open(QIODevice::WriteOnly) && img.save(&out, qtFmt, 92))
                ok = out.commit();
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, outPath] {
                if (!self)
                    return;
                if (!ok) {
                    self->setMessage(tr("Couldn't convert image"));
                    return;
                }
                self->setMessage(tr("Saved %1").arg(QFileInfo(outPath).fileName()));
                if (self->m_section == QLatin1String("folder"))
                    self->openFolder(self->m_folder, false);
                self->startScan();
            },
            Qt::QueuedConnection);
    });
}

void Backend::rotateImage(const QString &path, int degrees) {
    const QFileInfo info(path);
    if (!info.isFile())
        return;
    const QString ext = info.suffix().isEmpty() ? QStringLiteral("png") : info.suffix().toLower();
    QString outPath = info.absolutePath() + QLatin1Char('/') + info.completeBaseName() + QStringLiteral("-rotated.") + ext;
    if (QFileInfo::exists(outPath)) {
        for (int n = 2; n < 1000; ++n) {
            const QString candidate = info.absolutePath() + QLatin1Char('/') + info.completeBaseName()
                + QStringLiteral("-rotated-%1.").arg(n) + ext;
            if (!QFileInfo::exists(candidate)) {
                outPath = candidate;
                break;
            }
        }
    }
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, path, outPath, degrees] {
        QEventLoopLocker locker;
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QImage img = reader.read();
        bool ok = false;
        if (!img.isNull()) {
            const QImage rotated = img.transformed(QTransform().rotate(degrees), Qt::SmoothTransformation);
            QSaveFile out(outPath);
            out.setDirectWriteFallback(false);
            if (out.open(QIODevice::WriteOnly) && rotated.save(&out))
                ok = out.commit();
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, outPath] {
                if (!self)
                    return;
                if (!ok) {
                    self->setMessage(tr("Couldn't rotate image"));
                    return;
                }
                self->setMessage(tr("Saved %1").arg(QFileInfo(outPath).fileName()));
                if (self->m_section == QLatin1String("folder"))
                    self->openFolder(self->m_folder, false);
                self->startScan();
            },
            Qt::QueuedConnection);
    });
}

void Backend::finishChooser(const QString &path) {
    std::fprintf(stdout, "%s\n", path.toUtf8().constData());
    std::fflush(stdout);
    QCoreApplication::exit(0);
}

void Backend::cancelChooser() {
    QCoreApplication::exit(1);
}

void Backend::restorePaths(const QStringList &paths) {
    if (paths.isEmpty())
        return;
    // Real `gio trash --restore` requires `trash:///<encoded-name>` URIs rather
    // than raw ~/.local/share/Trash/files/<name> filesystem paths.
    QStringList locations;
    locations.reserve(paths.size());
    for (const QString &path : paths) {
        if (path.startsWith(QLatin1String("trash:///"))) {
            locations.append(path);
        } else if (path.contains(QLatin1String("/Trash/files/"))) {
            const QString fileName = QFileInfo(path).fileName();
            locations.append(QStringLiteral("trash:///") + QString::fromUtf8(QUrl::toPercentEncoding(fileName)));
        } else {
            locations.append(path);
        }
    }
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, paths](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            setMessage(tr("Couldn't put back %n files", "", int(paths.size())));
            return;
        }
        setMessage(tr("Put back %n files", "", int(paths.size())));
        m_trashEntries = scanTrash();
        invalidateModelSource();
        applyView();
        startScan();
        if (m_section == QLatin1String("trash"))
            setSection(QStringLiteral("trash"));
    });
    process->start(QStringLiteral("gio"), QStringList{QStringLiteral("trash"), QStringLiteral("--restore")} + locations);
}

void Backend::emptyTrash() {
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            setMessage(tr("Couldn't empty the trash"));
            return;
        }
        setMessage(tr("The trash is empty"));
        m_trashEntries.clear();
        if (m_section == QLatin1String("trash"))
            setSection(QStringLiteral("trash"));
    });
    process->start(QStringLiteral("gio"), {QStringLiteral("trash"), QStringLiteral("--empty")});
}

void Backend::pasteInto(const QString &folder) {
    const QString destination = !folder.isEmpty() ? folder
        : (m_section == QLatin1String("folder") ? m_folder : QFileInfo(m_model->pathAt(m_selected)).absolutePath());
    // What this app copied or cut goes first; the desktop's clipboard is for
    // what came from another program.
    if (!m_clipboard.isEmpty()) {
        const QStringList paths = m_clipboard;
        const bool cut = m_clipboardCut;
        clearClipboard();
        if (cut)
            movePaths(paths, destination.isEmpty() ? QDir::homePath() : destination);
        else
            copyPathsTo(paths, destination.isEmpty() ? QDir::homePath() : destination);
        return;
    }

    QProcess clipboard;
    clipboard.start(QStringLiteral("wl-paste"), {QStringLiteral("--type"), QStringLiteral("text/uri-list")});
    if (!clipboard.waitForFinished(1500)) {
        setMessage(tr("Nothing to paste"));
        return;
    }
    QStringList sources;
    for (const QString &line : QString::fromUtf8(clipboard.readAllStandardOutput()).split(QLatin1Char('\n'))) {
        const QString path = QUrl(line.trimmed()).toLocalFile();
        if (!path.isEmpty() && QFileInfo::exists(path))
            sources.append(path);
    }
    if (sources.isEmpty()) {
        setMessage(tr("Nothing to paste"));
        return;
    }
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, sources, destination](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        if (status != QProcess::NormalExit || code != 0) {
            setMessage(tr("Couldn't paste into %1").arg(destination.section(QLatin1Char('/'), -1)));
            return;
        }
        setMessage(tr("Pasted %n files", "", int(sources.size())));
        if (m_section == QLatin1String("folder") && m_folder == destination)
            openFolder(destination, false);
        startScan();
    });
    connect(process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError) {
        setMessage(tr("Couldn't paste here"));
    });
    process->start(QStringLiteral("gio"), QStringList{QStringLiteral("copy"), QStringLiteral("--")} + sources
                                                 + QStringList{destination});
}

namespace {

bool pathExistsOnDisk(const QString &path) {
    struct stat st{};
    return ::lstat(QFile::encodeName(path).constData(), &st) == 0;
}

bool isSymlinkOnDisk(const QString &path) {
    struct stat st{};
    return ::lstat(QFile::encodeName(path).constData(), &st) == 0 && S_ISLNK(st.st_mode);
}

bool readSymlinkRawTarget(const QString &path, QByteArray *targetOut) {
    const QByteArray encoded = QFile::encodeName(path);
    QByteArray buf(4096, '\0');
    for (int attempt = 0; attempt < 4; ++attempt) {
        const ssize_t n = ::readlink(encoded.constData(), buf.data(), size_t(buf.size()));
        if (n < 0)
            return false;
        if (n < buf.size()) {
            buf.resize(int(n));
            *targetOut = buf;
            return true;
        }
        buf.resize(buf.size() * 2);
    }
    return false;
}

bool isSelfOrDescendantDir(const QString &srcDir, const QString &destDir) {
    const QString srcCanon = QFileInfo(srcDir).canonicalFilePath();
    const QString destCanon = QFileInfo(destDir).canonicalFilePath();
    if (srcCanon.isEmpty() || destCanon.isEmpty())
        return false;
    if (destCanon == srcCanon)
        return true;
    const QString prefix = srcCanon.endsWith(QLatin1Char('/')) ? srcCanon : (srcCanon + QLatin1Char('/'));
    return destCanon.startsWith(prefix);
}

// A move or a copy that refuses to land on top of something: both names that
// already exist in the destination AND duplicate target names among the
// selected sources are reported before anything is touched.
QStringList clashesIn(const QStringList &sources, const QString &destination) {
    QStringList clashes;
    QSet<QString> seenNames;
    for (const QString &source : sources) {
        const QString name = QFileInfo(source).fileName();
        if (name.isEmpty())
            continue;
        if (seenNames.contains(name) || pathExistsOnDisk(destination + QLatin1Char('/') + name))
            clashes.append(name);
        seenNames.insert(name);
    }
    return clashes;
}

} // namespace

void Backend::rememberUndo(const UndoOp &op, const QString &label) {
    m_undo.append(op);
    if (m_undo.size() > 20)
        m_undo.removeFirst();
    m_undoLabel = label;
    emit undoChanged();
}

void Backend::undo() {
    if (m_undo.isEmpty())
        return;
    const UndoOp op = m_undo.last();
    auto popUndo = [&] {
        if (!m_undo.isEmpty())
            m_undo.removeLast();
        m_undoLabel = m_undo.isEmpty() ? QString() : m_undo.last().kind;
        emit undoChanged();
    };
    auto trashWithoutUndo = [this](const QStringList &targets) {
        auto *process = new QProcess(this);
        connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
            process->deleteLater();
            if (status != QProcess::NormalExit || code != 0) {
                setMessage(tr("Couldn't undo that"));
                return;
            }
            setMessage(tr("Undone"));
            if (m_section == QLatin1String("folder") && !m_folder.isEmpty())
                openFolder(m_folder, false);
            startScan();
        });
        process->start(QStringLiteral("gio"), QStringList{QStringLiteral("trash"), QStringLiteral("--")} + targets);
    };

    if (op.kind == QLatin1String("copy")) {
        QStringList existingCopies;
        for (const QString &original : op.paths) {
            const QString current = op.destination + QLatin1Char('/') + QFileInfo(original).fileName();
            if (pathExistsOnDisk(current))
                existingCopies.append(current);
        }
        if (existingCopies.isEmpty()) {
            popUndo();
            setMessage(tr("Nothing left to undo"));
            return;
        }
        popUndo();
        trashWithoutUndo(existingCopies);
        return;
    }
    if (op.kind == QLatin1String("move")) {
        int restored = 0;
        int conflicts = 0;
        QList<QPair<QString, QString>> crossFsBack;
        for (const QString &original : op.paths) {
            const QString current = op.destination + QLatin1Char('/') + QFileInfo(original).fileName();
            if (!pathExistsOnDisk(current))
                continue;
            if (pathExistsOnDisk(original)) {
                ++conflicts;
                continue;
            }
            if (::rename(QFile::encodeName(current).constData(), QFile::encodeName(original).constData()) == 0) {
                ++restored;
            } else if (errno == EXDEV) {
                crossFsBack.append({current, original});
            } else {
                ++conflicts;
            }
        }
        if (restored == 0 && crossFsBack.isEmpty()) {
            if (conflicts > 0)
                setMessage(tr("Couldn't undo — original path is occupied"));
            else {
                popUndo();
                setMessage(tr("Nothing left to undo"));
            }
            return;
        }
        popUndo();
        if (!crossFsBack.isEmpty()) {
            const auto pairs = crossFsBack;
            QPointer<Backend> self(this);
            QThreadPool::globalInstance()->start([self, pairs, restored, conflicts] {
                QEventLoopLocker locker;
                int movedBack = restored;
                int failedBack = conflicts;
                for (const auto &pair : pairs) {
                    if (pathExistsOnDisk(pair.second)) {
                        ++failedBack;
                        continue;
                    }
                    QProcess gio;
                    gio.start(QStringLiteral("gio"), {QStringLiteral("move"), QStringLiteral("--"), pair.first, pair.second});
                    if (gio.waitForFinished(120000) && gio.exitStatus() == QProcess::NormalExit && gio.exitCode() == 0)
                        ++movedBack;
                    else
                        ++failedBack;
                }
                if (!self)
                    return;
                QMetaObject::invokeMethod(
                    self,
                    [self, movedBack, failedBack] {
                        if (!self)
                            return;
                        self->setMessage(failedBack > 0 && movedBack == 0 ? tr("Couldn't undo that") : tr("Undone"));
                        if (self->m_section == QLatin1String("folder") && !self->m_folder.isEmpty())
                            self->openFolder(self->m_folder, false);
                        self->startScan();
                    },
                    Qt::QueuedConnection);
            });
            return;
        }
        setMessage(conflicts > 0 ? tr("Partially undone — some original paths were occupied") : tr("Undone"));
        if (m_section == QLatin1String("folder") && !m_folder.isEmpty())
            openFolder(m_folder, false);
        startScan();
        return;
    }
    if (op.kind == QLatin1String("rename")) {
        if (op.paths.isEmpty() || !pathExistsOnDisk(op.destination)) {
            popUndo();
            setMessage(tr("Nothing left to undo"));
            return;
        }
        if (pathExistsOnDisk(op.paths.first())) {
            setMessage(tr("Couldn't undo — original path is occupied"));
            return;
        }
        if (::rename(QFile::encodeName(op.destination).constData(), QFile::encodeName(op.paths.first()).constData()) != 0) {
            setMessage(tr("Couldn't undo that"));
            return;
        }
        popUndo();
        setMessage(tr("Undone"));
        refresh();
        return;
    }
    if (op.kind == QLatin1String("folder")) {
        if (op.paths.isEmpty() || !pathExistsOnDisk(op.paths.first())) {
            popUndo();
            setMessage(tr("Nothing left to undo"));
            return;
        }
        if (!QDir().rmdir(op.paths.first())) {
            setMessage(tr("Couldn't remove folder — it is not empty"));
            return;
        }
        popUndo();
        setMessage(tr("Undone"));
        refresh();
        return;
    }
    if (op.kind == QLatin1String("compress")) {
        if (op.paths.isEmpty() || !pathExistsOnDisk(op.paths.first())) {
            popUndo();
            setMessage(tr("Nothing left to undo"));
            return;
        }
        popUndo();
        trashWithoutUndo({op.paths.first()});
        return;
    }
    if (op.kind == QLatin1String("trash")) {
        popUndo();
        restorePaths(op.paths);
        setMessage(tr("Undone"));
        return;
    }
}

namespace {

qint64 sizeOfTree(const QString &path, const std::atomic_bool *cancel = nullptr) {
    if (cancel && cancel->load())
        return 0;
    if (isSymlinkOnDisk(path))
        return 0;
    const QFileInfo info(path);
    if (!info.isDir())
        return info.size();
    qint64 total = 0;
    QDirIterator walk(path, QDir::Files | QDir::NoSymLinks | QDir::Hidden, QDirIterator::Subdirectories);
    while (walk.hasNext()) {
        if (cancel && cancel->load())
            return total;
        walk.next();
        total += walk.fileInfo().size();
    }
    return total;
}

bool copyTree(const QString &source, const QString &target, qint64 *done, const std::atomic_bool *cancel,
              const std::function<void()> &tick) {
    if (cancel->load())
        return false;
    // Handle symlinks BEFORE isDir/exists so symlinks to files, symlinks to
    // directories, relative symlinks and broken symlinks are all preserved as
    // links instead of silently dropped or dereferenced.
    if (isSymlinkOnDisk(source)) {
        if (pathExistsOnDisk(target))
            return false;
        QByteArray rawTarget;
        if (!readSymlinkRawTarget(source, &rawTarget))
            return false;
        return ::symlink(rawTarget.constData(), QFile::encodeName(target).constData()) == 0;
    }
    const QFileInfo info(source);
    if (info.isDir()) {
        if (pathExistsOnDisk(target))
            return false;
        if (!QDir().mkpath(target))
            return false;
        const QFileInfoList items =
            QDir(source).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
        for (const QFileInfo &item : items)
            if (!copyTree(item.filePath(), target + QLatin1Char('/') + item.fileName(), done, cancel, tick))
                return false;
        return true;
    }
    if (!info.exists())
        return false;
    QFile in(source);
    QFile out(target);
    // NewOnly guarantees we can never overwrite an existing file at target.
    if (!in.open(QIODevice::ReadOnly) || !out.open(QIODevice::WriteOnly | QIODevice::NewOnly))
        return false;
    const qint64 expectedSize = in.size();
    qint64 written = 0;
    QByteArray buffer(1 << 20, 0);
    while (true) {
        if (cancel->load()) {
            out.close();
            QFile::remove(target);
            return false;
        }
        const qint64 read = in.read(buffer.data(), buffer.size());
        if (read < 0) {
            out.close();
            QFile::remove(target);
            return false;
        }
        if (read == 0) {
            if (in.error() != QFileDevice::NoError) {
                out.close();
                QFile::remove(target);
                return false;
            }
            break;
        }
        if (out.write(buffer.constData(), read) != read) {
            out.close();
            QFile::remove(target);
            return false;
        }
        written += read;
        *done += read;
        tick();
    }
    if (!out.flush() || out.error() != QFileDevice::NoError || in.error() != QFileDevice::NoError
        || (expectedSize >= 0 && written != expectedSize)) {
        out.close();
        QFile::remove(target);
        return false;
    }
    out.close();
    if (out.error() != QFileDevice::NoError) {
        QFile::remove(target);
        return false;
    }
    QFile::setPermissions(target, in.permissions());
    return true;
}

} // namespace

void Backend::setColumnWidth(const QString &key, int width) {
    if (width < 40)
        width = 40;
    if (m_columnWidths.value(key).toInt() == width)
        return;
    m_columnWidths.insert(key, width);
    m_settings.setValue(QStringLiteral("columnWidths"), m_columnWidths);
    emit columnsChanged();
}

void Backend::toggleColumn(const QString &key) {
    if (m_hiddenColumns.contains(key))
        m_hiddenColumns.removeAll(key);
    else
        m_hiddenColumns.append(key);
    m_settings.setValue(QStringLiteral("hiddenColumns"), m_hiddenColumns);
    emit columnsChanged();
}

void Backend::calculateSize(const QString &path) {
    const QFileInfo info(path);
    if (!info.isDir()) {
        setMessage(tr("%1 is not a folder").arg(info.fileName()));
        return;
    }
    setMessage(tr("Counting what is in %1…").arg(info.fileName()));
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, path] {
        qint64 total = 0;
        QDirIterator walk(path, QDir::Files | QDir::NoSymLinks | QDir::Hidden, QDirIterator::Subdirectories);
        while (walk.hasNext()) {
            walk.next();
            total += walk.fileInfo().size();
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, path, total] {
                if (!self)
                    return;
                // The folder is in the library and, when it is the one being
                // looked at, in the folder's own listing as well.
                for (QVector<Entry> *entries : {&self->m_all, &self->m_folderEntries}) {
                    for (Entry &entry : *entries) {
                        if (entry.path != path)
                            continue;
                        entry.size = total;
                        entry.sizeKnown = true;
                    }
                }
                self->setMessage(tr("%1 holds %2").arg(QFileInfo(path).fileName()).arg(humanSize(total)));
                self->invalidateModelSource();
                self->applyView();
            },
            Qt::QueuedConnection);
    });
}

void Backend::cancelTask() {
    if (m_task)
        m_task->cancel.store(true);
}

void Backend::startTransfer(const QStringList &sources, const QString &destination, bool moveThem) {
    if (m_taskRunning) {
        setMessage(tr("Another task is already running"));
        return;
    }
    const QFileInfo target(destination);
    if (!target.isDir()) {
        setMessage(tr("There is no folder called %1").arg(destination));
        return;
    }
    const QString destPath = target.absoluteFilePath();
    QStringList work;
    for (const QString &source : sources) {
        if (!pathExistsOnDisk(source))
            continue;
        const QFileInfo info(source);
        if (info.absolutePath() == destPath || info.absoluteFilePath() == destPath)
            continue;
        if (!isSymlinkOnDisk(source) && info.isDir() && isSelfOrDescendantDir(source, destPath)) {
            setMessage(tr("Cannot transfer a folder into itself"));
            return;
        }
        work.append(source);
    }
    if (work.isEmpty())
        return;
    if (const QStringList clashes = clashesIn(work, destPath); !clashes.isEmpty()) {
        setMessage(tr("%1 is already there").arg(clashes.first()));
        return;
    }

    // A move within one filesystem is a rename: instant, no bar needed.
    // Only fall back to copyTree on genuine cross-filesystem EXDEV errors —
    // never on permission or name-collision errors.
    QStringList renamed;
    QStringList failed;
    if (moveThem) {
        QStringList crossFs;
        for (const QString &source : std::as_const(work)) {
            const QString to = destPath + QLatin1Char('/') + QFileInfo(source).fileName();
            if (pathExistsOnDisk(to)) {
                failed.append(source);
                continue;
            }
            if (::rename(QFile::encodeName(source).constData(), QFile::encodeName(to).constData()) == 0) {
                renamed.append(source);
            } else if (errno == EXDEV) {
                crossFs.append(source);
            } else {
                failed.append(source);
            }
        }
        if (crossFs.isEmpty()) {
            if (!renamed.isEmpty()) {
                rememberUndo({QStringLiteral("move"), renamed, destPath, {}},
                             renamed.size() == 1 ? tr("Moved %1").arg(QFileInfo(renamed.first()).fileName())
                                                 : tr("Moved %n files", "", int(renamed.size())));
                if (m_section == QLatin1String("folder"))
                    openFolder(m_folder, false);
                startScan();
            }
            if (failed.isEmpty()) {
                setMessage(renamed.size() == 1 ? tr("Moved %1 · Ctrl+Z to undo").arg(QFileInfo(renamed.first()).fileName())
                                               : tr("Moved %n files · Ctrl+Z to undo", "", int(renamed.size())));
            } else if (renamed.isEmpty()) {
                setMessage(tr("Couldn't finish that"));
            } else {
                setMessage(tr("Moved %1, %2 failed").arg(renamed.size()).arg(failed.size()));
            }
            return;
        }
        work = crossFs;
    }

    auto state = QSharedPointer<TaskState>::create();
    m_task = state;
    m_taskRunning = true;
    m_taskProgress = 0;
    m_taskLabel = moveThem ? tr("Moving %n files", "", int(work.size())) : tr("Copying %n files", "", int(work.size()));
    emit taskChanged();

    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, work, renamed, failed, destPath, moveThem, state] {
        QEventLoopLocker locker;
        // Count total bytes off the UI thread so large folders never freeze the window.
        qint64 total = 0;
        for (const QString &source : work) {
            if (state->cancel.load())
                break;
            total += sizeOfTree(source, &state->cancel);
        }

        qint64 done = 0;
        qint64 lastReport = 0;
        auto report = [&] {
            if (!self)
                return;
            const qint64 now = QDateTime::currentMSecsSinceEpoch();
            if (now - lastReport < 60 && done < total)
                return;
            lastReport = now;
            const int percent = total > 0 ? int((done * 100) / total) : 0;
            QMetaObject::invokeMethod(
                self,
                [self, state, percent] {
                    if (!self || self->m_task != state)
                        return;
                    self->m_taskProgress = percent;
                    emit self->taskChanged();
                },
                Qt::QueuedConnection);
        };

        QStringList succeeded = renamed;
        QStringList failedAll = failed;
        bool cancelled = false;
        for (const QString &source : work) {
            if (state->cancel.load()) {
                cancelled = true;
                break;
            }
            const QString to = destPath + QLatin1Char('/') + QFileInfo(source).fileName();
            if (!copyTree(source, to, &done, &state->cancel, report)) {
                if (state->cancel.load()) {
                    cancelled = true;
                    break;
                }
                failedAll.append(source);
                continue;
            }
            if (moveThem) {
                const bool removed = (!isSymlinkOnDisk(source) && QFileInfo(source).isDir())
                    ? QDir(source).removeRecursively()
                    : QFile::remove(source);
                if (!removed) {
                    failedAll.append(source);
                    continue;
                }
            }
            succeeded.append(source);
            report();
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, cancelled, moveThem, succeeded, failedAll, destPath, state] {
                if (!self)
                    return;
                const bool allOk = !cancelled && failedAll.isEmpty() && !succeeded.isEmpty();
                if (self->m_task == state) {
                    self->m_taskRunning = false;
                    self->m_taskProgress = allOk ? 100 : self->m_taskProgress;
                    self->m_task.clear();
                    emit self->taskChanged();
                }
                if (!succeeded.isEmpty()) {
                    self->rememberUndo({moveThem ? QStringLiteral("move") : QStringLiteral("copy"), succeeded, destPath, {}},
                                       moveThem ? tr("Moved %n files", "", int(succeeded.size()))
                                                : tr("Copied %n files", "", int(succeeded.size())));
                    if (self->m_section == QLatin1String("folder"))
                        self->openFolder(self->m_folder, false);
                    self->startScan();
                }
                if (cancelled) {
                    self->setMessage(succeeded.isEmpty() ? tr("Stopped")
                                                         : tr("Stopped after %n files", "", int(succeeded.size())));
                    return;
                }
                if (!failedAll.isEmpty()) {
                    self->setMessage(succeeded.isEmpty()
                                         ? tr("Couldn't finish that")
                                         : (moveThem ? tr("Moved %1, %2 failed").arg(succeeded.size()).arg(failedAll.size())
                                                     : tr("Copied %1, %2 failed").arg(succeeded.size()).arg(failedAll.size())));
                    return;
                }
                self->setMessage(moveThem ? tr("Moved %n files · Ctrl+Z to undo", "", int(succeeded.size()))
                                          : tr("Copied %n files", "", int(succeeded.size())));
            },
            Qt::QueuedConnection);
    });
}

void Backend::movePaths(const QStringList &sources, const QString &destination) {
    startTransfer(sources, destination, true);
}

void Backend::copyPathsTo(const QStringList &sources, const QString &destination) {
    startTransfer(sources, destination, false);
}

bool Backend::isFolder(const QString &path) const {
    return QFileInfo(path).isDir();
}

void Backend::pinDropped(const QStringList &paths) {
    int pinned = 0;
    for (const QString &path : paths) {
        const QFileInfo info(path);
        if (!info.exists())
            continue;
        pinPath(info.isDir() ? info.absoluteFilePath() : info.absolutePath());
        ++pinned;
    }
    if (pinned == 0)
        setMessage(tr("Nothing to pin"));
}

namespace {

bool isInvalidDropTarget(const QString &target, const QStringList &dragPaths) {
    if (target.isEmpty() || target.startsWith(QLatin1Char(':')))
        return false;
    const QString cleanTarget = QDir::cleanPath(target);
    for (const QString &source : dragPaths) {
        const QString cleanSource = QDir::cleanPath(source);
        if (cleanSource == cleanTarget)
            return true;
        if (cleanTarget.startsWith(cleanSource + QLatin1Char('/')))
            return true;
    }
    return false;
}

QString findDropTarget(QQuickItem *parent, const QPointF &point, const QStringList &dragPaths) {
    if (!parent || !parent->isVisible() || parent->opacity() <= 0)
        return {};
    if (parent->objectName() == QLatin1String("dragGhost"))
        return {};

    const bool inside = parent->contains(point);
    if (!inside && parent->clip())
        return {};

    QList<QQuickItem *> children = parent->childItems();
    std::stable_sort(children.begin(), children.end(), [](const QQuickItem *a, const QQuickItem *b) {
        return a->z() < b->z();
    });
    for (int i = children.size() - 1; i >= 0; --i) {
        QQuickItem *child = children.at(i);
        const QPointF local = child->mapFromItem(parent, point);
        if (!child->contains(local) && child->clip())
            continue;
        const QString found = findDropTarget(child, local, dragPaths);
        if (!found.isEmpty())
            return found;
    }

    if (inside) {
        const QVariant path = parent->property("dropPath");
        if (path.isValid()) {
            const QString target = path.toString();
            if (!target.isEmpty() && !isInvalidDropTarget(target, dragPaths))
                return target;
        }
    }
    return {};
}

} // namespace

QString Backend::downloadsPath() const {
    return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
}

QString Backend::homePath() const {
    return QDir::homePath();
}

QVariantList Backend::subfolders(const QString &path) const {
    QVariantList rows;
    QString clean = path.trimmed();
    if (clean == QLatin1String("~") || clean.startsWith(QLatin1String("~/")))
        clean = QDir::homePath() + clean.mid(1);
    const QFileInfo folder(clean);
    if (!folder.isDir())
        return rows;
    QDir::Filters filters = QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks;
    if (m_showHidden)
        filters |= QDir::Hidden;
    QFileInfoList items = QDir(folder.absoluteFilePath()).entryInfoList(filters, QDir::Name | QDir::IgnoreCase);
    if (items.size() > 500)
        items = items.mid(0, 500);
    for (const QFileInfo &info : items) {
        if (!info.isReadable())
            continue;
        rows.append(QVariantMap{
            {QStringLiteral("name"), info.fileName()},
            {QStringLiteral("path"), info.absoluteFilePath()},
        });
    }
    return rows;
}

bool Backend::createFolderIn(const QString &parentPath, const QString &name) {
    const QString cleanName = name.trimmed();
    if (cleanName.isEmpty() || cleanName.contains(QLatin1Char('/')) || !QFileInfo(parentPath).isDir())
        return false;
    const QString full = QDir::cleanPath(parentPath) + QLatin1Char('/') + cleanName;
    if (QFileInfo::exists(full))
        return false;
    if (!QDir().mkdir(full))
        return false;
    m_listingCache.clear();
    rememberUndo({QStringLiteral("folder"), {full}, {}, {}}, tr("New folder"));
    setMessage(tr("Created %1").arg(cleanName));
    return true;
}

QVariantList Backend::listing(const QString &path) const {
    const QString clean = QDir::cleanPath(path);
    const bool remote = !remoteMountRoot(clean).isEmpty();
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const qint64 ttl = remote ? 300000 : 1500;
    const auto it = m_listingCache.constFind(clean);
    const bool hasCached = (it != m_listingCache.constEnd());
    if (hasCached && (now - it.value().first) < ttl)
        return it.value().second;

    if (remote) {
        if (!m_listingPending.contains(clean)) {
            m_listingPending.insert(clean);
            const bool showHidden = m_showHidden;
            QPointer<Backend> self(const_cast<Backend *>(this));
            QThreadPool::globalInstance()->start([self, clean, showHidden] {
                QEventLoopLocker locker;
                QVariantList rows = buildListingRows(clean, showHidden, true);
                if (!self)
                    return;
                QMetaObject::invokeMethod(
                    self,
                    [self, clean, rows = std::move(rows)]() mutable {
                        if (!self)
                            return;
                        self->m_listingPending.remove(clean);
                        self->m_listingCache.insert(clean, {QDateTime::currentMSecsSinceEpoch(), std::move(rows)});
                        emit self->listingReady(clean);
                    },
                    Qt::QueuedConnection);
            });
        }
        // Stale-while-revalidate: keep showing last known rows while refreshing
        // in the background so ancestor cloud columns NEVER flash "Empty"!
        return hasCached ? it.value().second : QVariantList{};
    }

    QVariantList rows = buildListingRows(clean, m_showHidden, false);
    m_listingCache.insert(clean, {now, rows});
    return rows;
}

QVariantList Backend::folderChain() const {
    QVariantList chain;
    QStringList parts;
    const QString here = QDir::cleanPath(m_section == QLatin1String("folder") && !m_folder.isEmpty() ? m_folder : QDir::homePath());
    const QString mountRoot = remoteMountRoot(here);

    if (!mountRoot.isEmpty()) {
        // Root cloud/GVfs mounts at the drive itself — never expose ~/.cache/hylla/cloud!
        parts.append(mountRoot);
        const QString rel = here.mid(mountRoot.size());
        QString cur = mountRoot;
        for (const QString &seg : rel.split(QLatin1Char('/'), Qt::SkipEmptyParts)) {
            cur += QLatin1Char('/') + seg;
            parts.append(cur);
        }
    } else {
        const QStringList all = here.split(QLatin1Char('/'), Qt::SkipEmptyParts);
        QString path;
        for (const QString &part : all) {
            path += QLatin1Char('/') + part;
            parts.append(path);
        }
        if (parts.isEmpty() || parts.first() != QLatin1String("/"))
            parts.prepend(QStringLiteral("/"));
    }

    for (int i = qMax(0, parts.size() - 3); i < parts.size(); ++i) {
        const QString &segment = parts.at(i);
        const QString label = segment == QLatin1String("/") ? QStringLiteral("/") : segment.section(QLatin1Char('/'), -1);
        chain.append(QVariantMap{{QStringLiteral("name"), label},
                                 {QStringLiteral("path"), segment}});
    }
    return chain;
}

QVariantList Backend::columnGroups() const {
    QVariantList groups;
    const int total = m_model->count();
    if (total == 0)
        return groups;

    groups.append(QVariantMap{
        {QStringLiteral("key"), QString()},
        {QStringLiteral("name"), tr("All")},
        {QStringLiteral("path"), QString()},
        {QStringLiteral("count"), total},
    });

    QHash<QString, int> counts;
    QHash<QString, QString> labels;
    const QString home = QDir::homePath();
    for (int i = 0; i < total; ++i) {
        const Entry *entry = m_model->entryAt(i);
        if (!entry)
            continue;
        const QString folder = entry->isApp ? tr("Applications") : entry->folder;
        counts[folder] += 1;
        if (!labels.contains(folder)) {
            if (entry->isApp)
                labels[folder] = tr("Applications");
            else if (folder == home)
                labels[folder] = tr("Home");
            else {
                const QString base = QFileInfo(folder).fileName();
                labels[folder] = base.isEmpty() ? folder : base;
            }
        }
    }

    QStringList keys = counts.keys();
    std::sort(keys.begin(), keys.end(), [&](const QString &a, const QString &b) {
        if (counts.value(a) != counts.value(b))
            return counts.value(a) > counts.value(b);
        return labels.value(a).compare(labels.value(b), Qt::CaseInsensitive) < 0;
    });

    for (const QString &key : keys) {
        groups.append(QVariantMap{
            {QStringLiteral("key"), key},
            {QStringLiteral("name"), labels.value(key)},
            {QStringLiteral("path"), key.startsWith(QLatin1Char('/')) ? key : QString()},
            {QStringLiteral("count"), counts.value(key)},
        });
    }
    return groups;
}

QVariantList Backend::columnEntries(const QString &folderFilter) const {
    QVariantList rows;
    const int total = qMin(m_model->count(), 600);
    for (int i = 0; i < total; ++i) {
        const Entry *entry = m_model->entryAt(i);
        if (!entry)
            continue;
        const QString groupKey = entry->isApp ? tr("Applications") : entry->folder;
        if (!folderFilter.isEmpty() && groupKey != folderFilter)
            continue;
        rows.append(QVariantMap{
            {QStringLiteral("row"), i},
            {QStringLiteral("path"), entry->path},
            {QStringLiteral("name"), entry->name},
            {QStringLiteral("isDir"), entry->isDir},
            {QStringLiteral("isApp"), entry->isApp},
            {QStringLiteral("kind"), entry->isDir ? tr("Folder") : entry->isApp ? tr("App") : entry->suffix.toUpper()},
            {QStringLiteral("sizeText"), entry->isDir && !entry->sizeKnown ? QString() : humanSize(entry->size)},
            {QStringLiteral("dateText"), humanDate(entry->modified)},
            {QStringLiteral("preview"), entry->isDir ? QStringLiteral("folder")
                : entry->isApp ? QStringLiteral("app")
                : entry->category == Category::Images ? QStringLiteral("image")
                : entry->category == Category::Videos ? QStringLiteral("video")
                : entry->category == Category::Music ? QStringLiteral("audio")
                : QStringLiteral("none")},
            {QStringLiteral("thumb"), thumbOf(*entry)},
        });
    }
    return rows;
}

void Backend::setDragPaths(const QStringList &paths) {
    m_dragPaths = paths;
}

QStringList Backend::dropSources(const QVariantList &urls) const {
    const QStringList fromDrop = localPaths(urls);
    return fromDrop.isEmpty() ? m_dragPaths : fromDrop;
}

QString Backend::dropTargetAt(QObject *window, qreal x, qreal y) const {
    auto *quickWindow = qobject_cast<QQuickWindow *>(window);
    if (!quickWindow)
        return {};
    return findDropTarget(quickWindow->contentItem(), QPointF(x, y), m_dragPaths);
}

QStringList Backend::localPaths(const QVariantList &urls) const {
    QStringList paths;
    for (const QVariant &value : urls) {
        if (value.canConvert<QUrl>()) {
            const QString path = value.toUrl().toLocalFile();
            if (!path.isEmpty())
                paths.append(path);
            continue;
        }
        const QString text = value.toString();
        if (text.startsWith(QLatin1String("file://")))
            paths.append(QUrl(text).toLocalFile());
        else if (!text.isEmpty())
            paths.append(text);
    }
    return paths;
}

void Backend::addFavorite() {
    // The folder in front of you, or the one the selected file lives in.
    const QString folder = m_section == QLatin1String("folder") && !m_folder.isEmpty()
        ? m_folder
        : QFileInfo(m_model->pathAt(m_selected)).absolutePath();
    pinPath(folder.isEmpty() ? QDir::homePath() : folder);
}

void Backend::pruneDuplicates() {
    if (m_duplicates.isEmpty()) {
        m_dupGroups.clear();
        m_duplicatesBytes = 0;
        return;
    }
    QSet<QString> present;
    for (const Entry &entry : std::as_const(m_all))
        present.insert(entry.path);
    QVector<DuplicateGroup> kept;
    for (DuplicateGroup group : std::as_const(m_duplicates)) {
        QVector<DuplicateFile> files;
        for (const DuplicateFile &file : std::as_const(group.files))
            if (present.contains(file.path))
                files.append(file);
        if (files.size() < 2)
            continue;
        group.files = files;
        kept.append(group);
    }
    m_duplicates = kept;
    recomputeDuplicates();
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

// --------------------------------------------------- network, tailnet & cloud

namespace {

QString gvfsRoot() {
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    return runtime.isEmpty() ? QString() : runtime + QStringLiteral("/gvfs");
}

QString prettyMountName(const QString &name) {
    // Turn GVfs directory names like "smb-share:server=nas.local,share=media"
    // or "sftp:host=macbook" into clean human labels.
    QString clean = name;
    QString host, share;
    const QStringList parts = name.section(QLatin1Char(':'), 1).split(QLatin1Char(','), Qt::SkipEmptyParts);
    for (const QString &part : parts) {
        if (part.startsWith(QLatin1String("server=")) || part.startsWith(QLatin1String("host=")))
            host = part.section(QLatin1Char('='), 1);
        else if (part.startsWith(QLatin1String("share=")))
            share = part.section(QLatin1Char('='), 1);
    }
    if (!host.isEmpty() && !share.isEmpty())
        return share + QStringLiteral(" (") + host + QLatin1Char(')');
    if (!host.isEmpty())
        return host;
    return clean;
}

QString gvfsMountPathForUri(const QString &uri) {
    const QString root = gvfsRoot();
    if (root.isEmpty() || !QDir(root).exists())
        return {};
    const QUrl parsed(uri);
    const QString host = parsed.host().toLower();
    const QString scheme = parsed.scheme().toLower();
    const QFileInfoList mounts = QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QFileInfo &info : mounts) {
        const QString name = info.fileName().toLower();
        if (!host.isEmpty() && name.contains(host)) {
            if (scheme.isEmpty() || name.startsWith(scheme) || (scheme == QLatin1String("smb") && name.startsWith(QLatin1String("smb-share"))))
                return info.absoluteFilePath();
        }
    }
    return {};
}

} // namespace

void Backend::setNetworkEnabled(bool on) {
    if (m_networkEnabled == on)
        return;
    m_networkEnabled = on;
    m_settings.setValue(QStringLiteral("network/enabled"), on);
    if (!on)
        m_networkLocations.clear();
    emit networkChanged();
    if (on)
        refreshNetwork();
}

void Backend::setTailnetEnabled(bool on) {
    if (m_tailnetEnabled == on)
        return;
    m_tailnetEnabled = on;
    m_settings.setValue(QStringLiteral("network/tailnet"), on);
    if (!on)
        m_tailnetPeers.clear();
    emit networkChanged();
    if (on)
        refreshNetwork();
}

void Backend::setCloudEnabled(bool on) {
    if (m_cloudEnabled == on)
        return;
    m_cloudEnabled = on;
    m_settings.setValue(QStringLiteral("network/cloud"), on);
    if (!on)
        m_cloudServices.clear();
    emit networkChanged();
    if (on)
        refreshNetwork();
}

void Backend::refreshNetwork() {
    if (!m_networkEnabled && !m_tailnetEnabled && !m_cloudEnabled) {
        m_networkLocations.clear();
        m_tailnetPeers.clear();
        m_cloudServices.clear();
        m_networkBusy = false;
        emit networkChanged();
        return;
    }

    m_networkBusy = true;
    emit networkChanged();

    const bool wantNet = m_networkEnabled;
    const bool wantTailnet = m_tailnetEnabled;
    const bool wantCloud = m_cloudEnabled;
    const QVariantList savedServers = m_savedServers;
    QPointer<Backend> self(this);

    QThreadPool::globalInstance()->start([self, wantNet, wantTailnet, wantCloud, savedServers] {
        QEventLoopLocker locker;
        QVariantList locations;
        QVariantList peers;
        QVariantList clouds;

        const QString gvfs = gvfsRoot();

        // 1. Network shares: live GVfs mounts + user's saved SMB/SFTP/WebDAV/FTP bookmarks.
        if (wantNet) {
            QSet<QString> seenPaths;
            if (!gvfs.isEmpty() && QDir(gvfs).exists()) {
                for (const QFileInfo &info : QDir(gvfs).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
                    const QString lower = info.fileName().toLower();
                    if (lower.startsWith(QLatin1String("google-drive:")) || lower.startsWith(QLatin1String("onedrive:")))
                        continue;
                    seenPaths.insert(info.absoluteFilePath());
                    locations.append(QVariantMap{
                        {QStringLiteral("name"), prettyMountName(info.fileName())},
                        {QStringLiteral("uri"), info.fileName()},
                        {QStringLiteral("path"), info.absoluteFilePath()},
                        {QStringLiteral("mounted"), true},
                        {QStringLiteral("saved"), false},
                    });
                }
            }
            for (const QVariant &item : savedServers) {
                const QVariantMap map = item.toMap();
                const QString uri = map.value(QStringLiteral("uri")).toString();
                if (uri.isEmpty())
                    continue;
                const QString mountedPath = gvfsMountPathForUri(uri);
                if (!mountedPath.isEmpty() && seenPaths.contains(mountedPath)) {
                    // Enrich existing mounted entry with saved flag & URI.
                    for (QVariant &existing : locations) {
                        QVariantMap em = existing.toMap();
                        if (em.value(QStringLiteral("path")).toString() == mountedPath) {
                            em[QStringLiteral("uri")] = uri;
                            em[QStringLiteral("saved")] = true;
                            if (!map.value(QStringLiteral("name")).toString().isEmpty())
                                em[QStringLiteral("name")] = map.value(QStringLiteral("name")).toString();
                            existing = em;
                            break;
                        }
                    }
                    continue;
                }
                const QUrl parsed(uri);
                const QString label = map.value(QStringLiteral("name")).toString().isEmpty()
                    ? (parsed.host().isEmpty() ? uri : parsed.host())
                    : map.value(QStringLiteral("name")).toString();
                locations.append(QVariantMap{
                    {QStringLiteral("name"), label},
                    {QStringLiteral("uri"), uri},
                    {QStringLiteral("path"), mountedPath},
                    {QStringLiteral("mounted"), !mountedPath.isEmpty()},
                    {QStringLiteral("saved"), true},
                });
            }
        }

        // 2. Tailnet peers via `tailscale status --json`.
        if (wantTailnet) {
            const QString tailscale = QStandardPaths::findExecutable(QStringLiteral("tailscale"));
            if (!tailscale.isEmpty()) {
                QProcess proc;
                proc.start(tailscale, {QStringLiteral("status"), QStringLiteral("--json")});
                if (proc.waitForFinished(4000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0) {
                    const QJsonObject root = QJsonDocument::fromJson(proc.readAllStandardOutput()).object();
                    const QJsonObject peerMap = root.value(QStringLiteral("Peer")).toObject();
                    for (auto it = peerMap.begin(); it != peerMap.end(); ++it) {
                        const QJsonObject peer = it.value().toObject();
                        const QString host = peer.value(QStringLiteral("HostName")).toString();
                        const QString dns = peer.value(QStringLiteral("DNSName")).toString().section(QLatin1Char('.'), 0, 0);
                        const QString name = !dns.isEmpty() ? dns : host;
                        if (name.isEmpty())
                            continue;
                        const bool online = peer.value(QStringLiteral("Online")).toBool();
                        const QJsonArray ips = peer.value(QStringLiteral("TailscaleIPs")).toArray();
                        const QString ip = ips.isEmpty() ? QString() : ips.first().toString();
                        const QString os = peer.value(QStringLiteral("OS")).toString();
                        const QString uri = QStringLiteral("sftp://") + (ip.isEmpty() ? name : ip);
                        const QString mountedPath = gvfsMountPathForUri(uri);
                        peers.append(QVariantMap{
                            {QStringLiteral("name"), name},
                            {QStringLiteral("ip"), ip},
                            {QStringLiteral("os"), os},
                            {QStringLiteral("online"), online},
                            {QStringLiteral("uri"), uri},
                            {QStringLiteral("path"), mountedPath},
                            {QStringLiteral("mounted"), !mountedPath.isEmpty()},
                        });
                    }
                    std::sort(peers.begin(), peers.end(), [](const QVariant &a, const QVariant &b) {
                        const QVariantMap ma = a.toMap(), mb = b.toMap();
                        if (ma.value(QStringLiteral("online")).toBool() != mb.value(QStringLiteral("online")).toBool())
                            return ma.value(QStringLiteral("online")).toBool();
                        return ma.value(QStringLiteral("name")).toString().compare(mb.value(QStringLiteral("name")).toString(), Qt::CaseInsensitive) < 0;
                    });
                }
            }
        }

        // 3. Cloud storage: local sync folders + rclone remotes + GVfs cloud drives.
        if (wantCloud) {
            const QString home = QDir::homePath();
            const QList<QPair<QString, QString>> candidates{
                {QStringLiteral("Dropbox"), home + QStringLiteral("/Dropbox")},
                {QStringLiteral("Nextcloud"), home + QStringLiteral("/Nextcloud")},
                {QStringLiteral("OneDrive"), home + QStringLiteral("/OneDrive")},
                {QStringLiteral("Google Drive"), home + QStringLiteral("/Google Drive")},
                {QStringLiteral("Google Drive"), home + QStringLiteral("/GoogleDrive")},
                {QStringLiteral("Proton Drive"), home + QStringLiteral("/Proton Drive")},
                {QStringLiteral("pCloud"), home + QStringLiteral("/pCloudDrive")},
                {QStringLiteral("iCloud"), home + QStringLiteral("/iCloud")},
                {QStringLiteral("Syncthing"), home + QStringLiteral("/Sync")},
            };
            QSet<QString> seenCloud;
            for (const auto &pair : candidates) {
                if (QFileInfo(pair.second).isDir() && !seenCloud.contains(pair.second)) {
                    seenCloud.insert(pair.second);
                    clouds.append(QVariantMap{
                        {QStringLiteral("name"), pair.first},
                        {QStringLiteral("kind"), QStringLiteral("local")},
                        {QStringLiteral("target"), pair.second},
                        {QStringLiteral("detail"), pair.second},
                        {QStringLiteral("mounted"), true},
                    });
                }
            }
            if (!gvfs.isEmpty() && QDir(gvfs).exists()) {
                for (const QFileInfo &info : QDir(gvfs).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
                    const QString lower = info.fileName().toLower();
                    if (!lower.startsWith(QLatin1String("google-drive:")) && !lower.startsWith(QLatin1String("onedrive:")))
                        continue;
                    const QString label = lower.startsWith(QLatin1String("google-drive:"))
                        ? QStringLiteral("Google Drive") : QStringLiteral("OneDrive");
                    clouds.append(QVariantMap{
                        {QStringLiteral("name"), label},
                        {QStringLiteral("kind"), QStringLiteral("local")},
                        {QStringLiteral("target"), info.absoluteFilePath()},
                        {QStringLiteral("detail"), prettyMountName(info.fileName())},
                        {QStringLiteral("mounted"), true},
                    });
                }
            }
            const QString rclone = QStandardPaths::findExecutable(QStringLiteral("rclone"));
            if (!rclone.isEmpty()) {
                QProcess proc;
                proc.start(rclone, {QStringLiteral("listremotes")});
                if (proc.waitForFinished(3000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0) {
                    const QStringList lines = QString::fromUtf8(proc.readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
                    for (const QString &line : lines) {
                        const QString remote = line.trimmed();
                        if (remote.isEmpty())
                            continue;
                        const QString name = remote.endsWith(QLatin1Char(':')) ? remote.chopped(1) : remote;
                        const QString mountPoint = QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
                            + QStringLiteral("/cloud/") + name;
                        const bool mounted = QFileInfo(mountPoint).isDir() && !QDir(mountPoint).isEmpty();
                        clouds.append(QVariantMap{
                            {QStringLiteral("name"), name},
                            {QStringLiteral("kind"), QStringLiteral("rclone")},
                            {QStringLiteral("target"), remote},
                            {QStringLiteral("detail"), mounted ? mountPoint : QStringLiteral("rclone · ") + remote},
                            {QStringLiteral("mounted"), mounted},
                        });
                    }
                }
            }
        }

        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, locations, peers, clouds] {
                if (!self)
                    return;
                self->m_networkLocations = locations;
                self->m_tailnetPeers = peers;
                self->m_cloudServices = clouds;
                self->m_networkBusy = false;
                emit self->networkChanged();
            },
            Qt::QueuedConnection);
    });
}

void Backend::connectServer(const QString &uri, const QString &label) {
    const QString cleaned = uri.trimmed();
    if (cleaned.isEmpty())
        return;
    if (!m_networkEnabled) {
        m_networkEnabled = true;
        m_settings.setValue(QStringLiteral("network/enabled"), true);
    }
    bool exists = false;
    for (const QVariant &item : std::as_const(m_savedServers)) {
        if (item.toMap().value(QStringLiteral("uri")).toString() == cleaned) {
            exists = true;
            break;
        }
    }
    if (!exists) {
        const QUrl parsed(cleaned);
        const QString name = label.trimmed().isEmpty()
            ? (parsed.host().isEmpty() ? cleaned : parsed.host())
            : label.trimmed();
        m_savedServers.append(QVariantMap{{QStringLiteral("uri"), cleaned}, {QStringLiteral("name"), name}});
        m_settings.setValue(QStringLiteral("network/servers"), m_savedServers);
    }
    openNetworkLocation(cleaned);
}

void Backend::removeServer(const QString &uri) {
    for (int i = 0; i < m_savedServers.size(); ++i) {
        if (m_savedServers[i].toMap().value(QStringLiteral("uri")).toString() == uri) {
            m_savedServers.removeAt(i);
            m_settings.setValue(QStringLiteral("network/servers"), m_savedServers);
            break;
        }
    }
    refreshNetwork();
}

void Backend::unmountLocation(const QString &target) {
    if (target.isEmpty())
        return;
    const QString gio = QStandardPaths::findExecutable(QStringLiteral("gio"));
    if (gio.isEmpty()) {
        setMessage(tr("gio is not installed"));
        return;
    }
    setMessage(tr("Disconnecting…"));
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, gio, target] {
        QEventLoopLocker locker;
        QProcess proc;
        proc.start(gio, {QStringLiteral("mount"), QStringLiteral("-u"), target});
        const bool ok = proc.waitForFinished(8000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok] {
                if (!self)
                    return;
                self->setMessage(ok ? tr("Disconnected") : tr("Couldn't disconnect"));
                self->refreshNetwork();
            },
            Qt::QueuedConnection);
    });
}

void Backend::openNetworkLocation(const QString &uri, const QString &localPath) {
    if (!localPath.isEmpty() && QFileInfo(localPath).isDir()) {
        navigate(localPath);
        return;
    }
    const QString existing = gvfsMountPathForUri(uri);
    if (!existing.isEmpty() && QFileInfo(existing).isDir()) {
        navigate(existing);
        return;
    }
    const QString gio = QStandardPaths::findExecutable(QStringLiteral("gio"));
    if (gio.isEmpty()) {
        setMessage(tr("gio is not installed"));
        return;
    }
    setMessage(tr("Connecting to %1…").arg(uri));
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, gio, uri] {
        QEventLoopLocker locker;
        QProcess proc;
        proc.start(gio, {QStringLiteral("mount"), uri});
        const bool ok = proc.waitForFinished(15000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
        const QString mounted = gvfsMountPathForUri(uri);
        const QString err = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok, mounted, err] {
                if (!self)
                    return;
                self->refreshNetwork();
                if (!mounted.isEmpty() && QFileInfo(mounted).isDir()) {
                    self->navigate(mounted);
                } else if (ok) {
                    self->setMessage(tr("Connected — check Network in the sidebar"));
                } else {
                    self->setMessage(err.isEmpty() ? tr("Couldn't connect to server") : err);
                }
            },
            Qt::QueuedConnection);
    });
}

void Backend::openCloudService(const QString &kind, const QString &target) {
    if (kind == QLatin1String("local")) {
        if (QFileInfo(target).isDir())
            navigate(target);
        return;
    }
    if (kind == QLatin1String("rclone")) {
        const QString name = target.endsWith(QLatin1Char(':')) ? target.chopped(1) : target;
        const QString mountPoint = QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
            + QStringLiteral("/cloud/") + name;
        if (QFileInfo(mountPoint).isDir() && !QDir(mountPoint).isEmpty()) {
            navigate(mountPoint);
            return;
        }
        const QString rclone = QStandardPaths::findExecutable(QStringLiteral("rclone"));
        if (rclone.isEmpty()) {
            setMessage(tr("rclone is not installed"));
            return;
        }
        QDir().mkpath(mountPoint);
        setMessage(tr("Mounting %1…").arg(name));
        QPointer<Backend> self(this);
        QThreadPool::globalInstance()->start([self, rclone, target, mountPoint] {
            QEventLoopLocker locker;
            QProcess proc;
            proc.start(rclone, {QStringLiteral("mount"), target, mountPoint, QStringLiteral("--vfs-cache-mode"),
                                QStringLiteral("writes"), QStringLiteral("--dir-cache-time"), QStringLiteral("5m"),
                                QStringLiteral("--attr-timeout"), QStringLiteral("1m"), QStringLiteral("--daemon")});
            const bool ok = proc.waitForFinished(12000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
            if (!self)
                return;
            QMetaObject::invokeMethod(
                self,
                [self, ok, mountPoint] {
                    if (!self)
                        return;
                self->refreshNetwork();
                if (ok)
                    self->navigate(mountPoint);
                else
                    self->setMessage(tr("Couldn't mount cloud remote"));
            },
            Qt::QueuedConnection);
        });
    }
}

bool Backend::rcloneAvailable() const {
    return !QStandardPaths::findExecutable(QStringLiteral("rclone")).isEmpty();
}

namespace {

QString sanitizeRemoteName(const QString &label, const QString &fallback) {
    QString out;
    for (const QChar ch : label.trimmed()) {
        if (ch.isLetterOrNumber() || ch == QLatin1Char('-') || ch == QLatin1Char('_'))
            out.append(ch);
        else if (ch.isSpace() && !out.isEmpty() && !out.endsWith(QLatin1Char('-')))
            out.append(QLatin1Char('-'));
    }
    while (out.endsWith(QLatin1Char('-')))
        out.chop(1);
    return out.isEmpty() ? fallback : out;
}

} // namespace

void Backend::connectCloudOAuth(const QString &label, const QString &provider) {
    const QString rclone = QStandardPaths::findExecutable(QStringLiteral("rclone"));
    if (rclone.isEmpty()) {
        setMessage(tr("rclone is not installed"));
        emit networkChanged();
        return;
    }
    cancelCloudAuth();

    const QString remoteName = sanitizeRemoteName(label, provider);
    QStringList args{QStringLiteral("config"), QStringLiteral("create"), remoteName, provider,
                     QStringLiteral("config_is_local=true")};
    if (provider == QLatin1String("onedrive"))
        args << QStringLiteral("config_type=onedrive");

    auto *proc = new QProcess(this);
    m_cloudAuthProcess = proc;
    m_cloudAuthRunning = true;
    m_cloudAuthStatus = tr("Complete sign-in in your browser, then return to Hylla…");
    emit cloudAuthChanged();

    connect(proc, &QProcess::finished, this, [this, proc, remoteName](int code, QProcess::ExitStatus status) {
        const QString err = QString::fromUtf8(proc->readAllStandardError()).trimmed();
        const bool wasCancelled = (m_cloudAuthProcess != proc);
        if (m_cloudAuthProcess == proc)
            m_cloudAuthProcess = nullptr;
        proc->deleteLater();
        m_cloudAuthRunning = false;
        if (wasCancelled) {
            m_cloudAuthStatus.clear();
            emit cloudAuthChanged();
            return;
        }
        if (status != QProcess::NormalExit || code != 0) {
            m_cloudAuthStatus = err.isEmpty() ? tr("Sign-in didn't finish") : err.section(QLatin1Char('\n'), -1);
            emit cloudAuthChanged();
            setMessage(m_cloudAuthStatus);
            return;
        }
        m_cloudAuthStatus.clear();
        emit cloudAuthChanged();
        if (!m_cloudEnabled) {
            m_cloudEnabled = true;
            m_settings.setValue(QStringLiteral("network/cloud"), true);
            emit networkChanged();
        }
        setMessage(tr("Connected %1 — mounting…").arg(remoteName));
        emit cloudAuthSucceeded(remoteName);
        openCloudService(QStringLiteral("rclone"), remoteName + QLatin1Char(':'));
    });

    proc->start(rclone, args);
    proc->closeWriteChannel();
}

void Backend::connectCloudCredentials(const QString &label, const QString &provider, const QString &url,
                                      const QString &user, const QString &password, const QString &otp) {
    const QString rclone = QStandardPaths::findExecutable(QStringLiteral("rclone"));
    if (rclone.isEmpty()) {
        setMessage(tr("rclone is not installed"));
        emit networkChanged();
        return;
    }
    cancelCloudAuth();

    const QString remoteName = sanitizeRemoteName(label, provider);
    QStringList args{QStringLiteral("config"), QStringLiteral("create"), remoteName, provider};
    if (provider == QLatin1String("webdav")) {
        if (!url.trimmed().isEmpty())
            args << (QStringLiteral("url=") + url.trimmed());
        args << QStringLiteral("vendor=nextcloud");
        if (!user.trimmed().isEmpty())
            args << (QStringLiteral("user=") + user.trimmed());
        if (!password.isEmpty())
            args << (QStringLiteral("pass=") + password);
    } else if (provider == QLatin1String("protondrive")) {
        if (!user.trimmed().isEmpty())
            args << (QStringLiteral("username=") + user.trimmed());
        if (!password.isEmpty())
            args << (QStringLiteral("password=") + password);
        if (!otp.trimmed().isEmpty())
            args << (QStringLiteral("2fa=") + otp.trimmed());
    } else if (provider == QLatin1String("mega")) {
        if (!user.trimmed().isEmpty())
            args << (QStringLiteral("user=") + user.trimmed());
        if (!password.isEmpty())
            args << (QStringLiteral("pass=") + password);
    }

    auto *proc = new QProcess(this);
    m_cloudAuthProcess = proc;
    m_cloudAuthRunning = true;
    m_cloudAuthStatus = tr("Connecting %1…").arg(remoteName);
    emit cloudAuthChanged();

    connect(proc, &QProcess::finished, this, [this, proc, remoteName](int code, QProcess::ExitStatus status) {
        const QString err = QString::fromUtf8(proc->readAllStandardError()).trimmed();
        const bool wasCancelled = (m_cloudAuthProcess != proc);
        if (m_cloudAuthProcess == proc)
            m_cloudAuthProcess = nullptr;
        proc->deleteLater();
        m_cloudAuthRunning = false;
        if (wasCancelled) {
            m_cloudAuthStatus.clear();
            emit cloudAuthChanged();
            return;
        }
        if (status != QProcess::NormalExit || code != 0) {
            m_cloudAuthStatus = err.isEmpty() ? tr("Couldn't connect cloud drive") : err.section(QLatin1Char('\n'), -1);
            emit cloudAuthChanged();
            setMessage(m_cloudAuthStatus);
            return;
        }
        m_cloudAuthStatus.clear();
        emit cloudAuthChanged();
        if (!m_cloudEnabled) {
            m_cloudEnabled = true;
            m_settings.setValue(QStringLiteral("network/cloud"), true);
            emit networkChanged();
        }
        setMessage(tr("Connected %1 — mounting…").arg(remoteName));
        emit cloudAuthSucceeded(remoteName);
        openCloudService(QStringLiteral("rclone"), remoteName + QLatin1Char(':'));
    });

    proc->start(rclone, args);
    proc->closeWriteChannel();
}

void Backend::cancelCloudAuth() {
    if (m_cloudAuthProcess) {
        QProcess *proc = m_cloudAuthProcess;
        m_cloudAuthProcess = nullptr;
        proc->kill();
    }
    if (m_cloudAuthRunning || !m_cloudAuthStatus.isEmpty()) {
        m_cloudAuthRunning = false;
        m_cloudAuthStatus.clear();
        emit cloudAuthChanged();
    }
}

void Backend::unmountCloudService(const QString &name) {
    const QString cleanName = name.endsWith(QLatin1Char(':')) ? name.chopped(1) : name;
    const QString mountPoint = QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
        + QStringLiteral("/cloud/") + cleanName;
    QString fusermount = QStandardPaths::findExecutable(QStringLiteral("fusermount3"));
    if (fusermount.isEmpty())
        fusermount = QStandardPaths::findExecutable(QStringLiteral("fusermount"));
    if (fusermount.isEmpty()) {
        setMessage(tr("Couldn't disconnect"));
        return;
    }
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, fusermount, mountPoint] {
        QEventLoopLocker locker;
        QProcess proc;
        proc.start(fusermount, {QStringLiteral("-u"), mountPoint});
        const bool ok = proc.waitForFinished(8000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, ok] {
                if (!self)
                    return;
                self->setMessage(ok ? tr("Disconnected") : tr("Couldn't disconnect"));
                self->refreshNetwork();
            },
            Qt::QueuedConnection);
    });
}

void Backend::removeCloudService(const QString &target) {
    const QString cleanName = target.endsWith(QLatin1Char(':')) ? target.chopped(1) : target;
    const QString rclone = QStandardPaths::findExecutable(QStringLiteral("rclone"));
    if (rclone.isEmpty() || cleanName.isEmpty())
        return;
    unmountCloudService(cleanName);
    QPointer<Backend> self(this);
    QThreadPool::globalInstance()->start([self, rclone, cleanName] {
        QEventLoopLocker locker;
        QProcess proc;
        proc.start(rclone, {QStringLiteral("config"), QStringLiteral("delete"), cleanName});
        proc.waitForFinished(8000);
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, cleanName] {
                if (!self)
                    return;
                self->setMessage(tr("Removed %1").arg(cleanName));
                self->refreshNetwork();
            },
            Qt::QueuedConnection);
    });
}

void Backend::installRcloneInTerminal() {
    const QString term = QStandardPaths::findExecutable(QStringLiteral("xdg-terminal-exec"));
    const QString cmd = QStringLiteral(
        "echo 'Installing rclone for Hylla cloud drives…'; "
        "if (command -v omarchy-pkg-add >/dev/null && omarchy-pkg-add rclone) || sudo pacman -Sy --needed rclone; then "
        "  echo ''; echo 'Done! Return to Hylla and click Check again.'; "
        "else "
        "  echo ''; echo 'Install failed. Try running: sudo pacman -Syu rclone'; "
        "fi; "
        "read -n 1 -s -r -p 'Press any key to close…'");
    if (!term.isEmpty()) {
        QProcess::startDetached(term, {QStringLiteral("bash"), QStringLiteral("-c"), cmd});
        setMessage(tr("Opening terminal to install rclone…"));
        return;
    }
    setMessage(tr("Run: sudo pacman -Sy rclone"));
}

void Backend::installArchiveToolsInTerminal() {
    const QString term = QStandardPaths::findExecutable(QStringLiteral("xdg-terminal-exec"));
    const QString cmd = QStringLiteral(
        "echo 'Installing unrar and 7zip for Hylla archive support…'; "
        "if (command -v omarchy-pkg-add >/dev/null && omarchy-pkg-add unrar 7zip) || sudo pacman -Sy --needed unrar 7zip; then "
        "  echo ''; echo 'Done! Return to Hylla and click Retry.'; "
        "else "
        "  echo ''; echo 'Install failed. Try running: sudo pacman -Syu unrar 7zip'; "
        "fi; "
        "read -n 1 -s -r -p 'Press any key to close…'");
    if (!term.isEmpty()) {
        QProcess::startDetached(term, {QStringLiteral("bash"), QStringLiteral("-c"), cmd});
        setMessage(tr("Opening terminal to install unrar & 7zip…"));
        return;
    }
    setMessage(tr("Run: sudo pacman -Sy unrar 7zip"));
}

void Backend::checkRclone() {
    emit networkChanged();
    if (rcloneAvailable()) {
        m_cloudAuthStatus.clear();
        emit cloudAuthChanged();
        setMessage(tr("rclone is ready — pick a cloud drive to sign in"));
        refreshNetwork();
    } else {
        m_cloudAuthStatus = tr("rclone is still not installed");
        emit cloudAuthChanged();
        setMessage(m_cloudAuthStatus);
    }
}
