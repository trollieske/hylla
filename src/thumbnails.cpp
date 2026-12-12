#include "thumbnails.h"

#include <QCache>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QPainter>
#include <QPointer>
#include <QTimer>
#include <QDir>
#include <QFileInfo>
#include <QIcon>
#include <QImage>
#include <QImageReader>
#include <QMutex>
#include <QMutexLocker>
#include <QProcess>
#include <QRunnable>
#include <QStandardPaths>
#include <QThreadPool>
#include <QUrl>

#include <atomic>

namespace {

// A few hundred pictures is a screenful or two of scrolling back and forth;
// past that the disk cache is just as quick and costs nothing.
QCache<QString, QImage> &memoryCache() {
    static QCache<QString, QImage> cache(96 * 1024); // kilobytes
    return cache;
}

QMutex &memoryMutex() {
    static QMutex mutex;
    return mutex;
}

QString cacheKey(const QString &path, const QSize &size) {
    const QFileInfo info(path);
    const QString stamp =
        QStringLiteral("%1:%2:%3:%4").arg(path).arg(info.size()).arg(info.lastModified().toMSecsSinceEpoch()).arg(size.width());
    return QString::fromLatin1(QCryptographicHash::hash(stamp.toUtf8(), QCryptographicHash::Sha1).toHex());
}

bool isRemoteFilesystemPath(const QString &path) {
    return path.contains(QStringLiteral("/.cache/hylla/cloud/"))
        || path.contains(QStringLiteral("/gvfs/"));
}

bool runTool(const QString &program, const QStringList &arguments) {
    QProcess process;
    process.setProcessChannelMode(QProcess::MergedChannels);
    process.start(program, arguments);
    if (!process.waitForStarted(5000)) {
        process.kill();
        process.waitForFinished(1000);
        return false;
    }
    if (!process.waitForFinished(15000)) {
        process.kill();
        process.waitForFinished(1000);
        return false;
    }
    return process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0;
}

// Videos and PDFs get their thumbnail from a command line tool, which knows how
// to decode them. `target` is the cache file to write, extension included: a
// PDF's first page comes out of pdftoppm as a PNG beside the name it is given.
bool makeFromTool(const QString &path, const QString &suffix, const QString &target, const QSize &size) {
    const int edge = qMax(256, qMin(1024, qMax(size.width(), size.height())));
    if (suffix == QLatin1String("pdf")) {
        const QString prefix = target.chopped(4); // pdftoppm adds ".png" itself
        return runTool(QStringLiteral("pdftoppm"),
                       {"-f", "1", "-l", "1", "-singlefile", "-scale-to", QString::number(edge), "-png", path, prefix})
            && QFileInfo::exists(target);
    }
    // Covers the first frame of a video, and the cover art inside an audio file.
    return runTool(QStringLiteral("ffmpegthumbnailer"),
                   {"-i", path, "-o", target, "-s", QString::number(edge), "-q", "8", "-t", "10%"})
        && QFileInfo::exists(target);
}

} // namespace

QString ThumbnailProvider::cacheDirectory() {
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/thumbs");
    QDir().mkpath(directory);
    return directory;
}

QImage ThumbnailProvider::makeThumbnail(const QString &path, const QSize &requestedSize) {
    // Never pull entire cloud/network files just to generate preview thumbnails.
    if (isRemoteFilesystemPath(path))
        return {};
    const QFileInfo info(path);
    if (!info.isFile() || !info.isReadable())
        return {};

    const QSize size = requestedSize.isValid() && requestedSize.width() > 0 ? requestedSize : QSize(512, 512);
    const QString key = cacheKey(path, size);

    {
        QMutexLocker locker(&memoryMutex());
        if (QImage *cached = memoryCache().object(key))
            return *cached;
    }

    const QString suffix = info.suffix().toLower();
    const bool needsTool = QStringList{"mp4", "mkv", "mov", "webm", "avi", "m4v", "mpg", "mpeg", "ts", "wmv", "flv",
                                       "pdf", "mp3", "flac", "ogg", "opus", "m4a", "wav", "aac"}
                                .contains(suffix);
    // A PDF's first page is written as a PNG; everything else as a JPEG.
    const QString cached = cacheDirectory() + QLatin1Char('/') + key + (suffix == QLatin1String("pdf") ? QStringLiteral(".png")
                                                                                                        : QStringLiteral(".jpg"));

    QImage image;
    if (needsTool) {
        if (!QFileInfo::exists(cached) && !makeFromTool(path, suffix, cached, size))
            return {};
        image.load(cached);
        if (!image.isNull() && qMax(image.width(), image.height()) > qMax(size.width(), size.height()))
            image = image.scaled(size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    } else {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        if (!reader.canRead())
            return {};
        const QSize original = reader.size();
        if (original.isValid() && !original.isEmpty()) {
            // Ask the reader to decode at the size the card needs. Some formats
            // (16-bit PNG, for one) ignore the request, so what comes back is
            // scaled here rather than left at the size of the original.
            const QSize target = original.scaled(size, Qt::KeepAspectRatioByExpanding);
            reader.setScaledSize(target);
            image = reader.read();
            if (image.isNull()) {
                QImageReader plain(path);
                plain.setAutoTransform(true);
                image = plain.read();
            }
            if (!image.isNull() && (image.width() > target.width() || image.height() > target.height()))
                image = image.scaled(target, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
        } else {
            image = reader.read();
        }
    }

    if (image.isNull())
        return {};
    image.setDevicePixelRatio(1.0);

    QMutexLocker locker(&memoryMutex());
    memoryCache().insert(key, new QImage(image));
    return image;
}

namespace {

class AppIconResponse : public QQuickImageResponse {
public:
    AppIconResponse(QString iconName, const QSize &size) {
        // requestImageResponse() runs on Qt Quick's pixmap-reader thread, while
        // QIcon::fromTheme() and QPixmap belong to the GUI thread. Hop to the
        // main thread cleanly so Qt never creates platform objects off-thread.
        QPointer<AppIconResponse> guard(this);
        QMetaObject::invokeMethod(
            QCoreApplication::instance(),
            [guard, iconName = std::move(iconName), size] {
                if (!guard)
                    return;
                if (!guard->m_cancelled.load())
                    guard->m_image = AppIconProvider::makeIcon(iconName, size);
                emit guard->finished();
            },
            Qt::QueuedConnection);
    }

    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    void cancel() override { m_cancelled.store(true); }

private:
    QImage m_image;
    std::atomic_bool m_cancelled{false};
};

class ThumbnailResponse : public QQuickImageResponse, public QRunnable {
public:
    ThumbnailResponse(QString path, const QSize &size, bool appIcon = false)
        : m_path(std::move(path)), m_size(size), m_appIcon(appIcon) {
        setAutoDelete(false);
    }

    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }

    void run() override {
        if (!m_cancelled.load())
            m_image = m_appIcon ? AppIconProvider::makeIcon(m_path, m_size) : ThumbnailProvider::makeThumbnail(m_path, m_size);
        emit finished();
    }

    void cancel() override { m_cancelled.store(true); }

private:
    QString m_path;
    QSize m_size;
    bool m_appIcon = false;
    QImage m_image;
    std::atomic_bool m_cancelled{false};
};

} // namespace

QImage AppIconProvider::makeIcon(const QString &iconName, const QSize &requestedSize) {
    if (iconName.isEmpty())
        return {};
    const QString key = QStringLiteral("app:%1:%2").arg(iconName).arg(requestedSize.width());
    {
        QMutexLocker locker(&memoryMutex());
        if (QImage *cached = memoryCache().object(key))
            return *cached;
    }
    const int edge = qMax(32, requestedSize.isValid() ? qMax(requestedSize.width(), requestedSize.height()) : 128);
    // A themed name first, because that is what follows the theme; an absolute
    // path is what some entries carry instead.
    QIcon icon = QIcon::fromTheme(iconName);
    if (icon.isNull() && QFileInfo::exists(iconName))
        icon = QIcon(iconName);
    if (icon.isNull())
        return {};
    const int scaled = int(edge * 0.78); // a little air around it on the card
    const QPixmap pixmap = icon.pixmap(QSize(scaled, scaled), qreal(1.0));
    if (pixmap.isNull())
        return {};
    QImage image(edge, edge, QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QPainter painter(&image);
    painter.setRenderHint(QPainter::SmoothPixmapTransform);
    painter.setRenderHint(QPainter::Antialiasing);
    const QPixmap fitted = pixmap.scaled(scaled, scaled, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    painter.drawPixmap((edge - fitted.width()) / 2, (edge - fitted.height()) / 2, fitted);
    painter.end();
    {
        QMutexLocker locker(&memoryMutex());
        memoryCache().insert(key, new QImage(image));
    }
    return image;
}

QQuickImageResponse *AppIconProvider::requestImageResponse(const QString &id, const QSize &requestedSize) {
    // An icon is drawn where it is asked for, on the GUI thread: Qt's icon
    // theme loader is not something to call from a worker, and a themed icon
    // is a cache hit away from a repaint. The answer still arrives on the next
    // turn of the event loop, the way an image response must.
    return new AppIconResponse(QUrl::fromPercentEncoding(id.toUtf8()), requestedSize);
}

QQuickImageResponse *ThumbnailProvider::requestImageResponse(const QString &id, const QSize &requestedSize) {
    // The id is the file's path, percent-encoded, so a name with a '#' or a
    // space survives the round trip through a QML image source.
    const QString path = QUrl::fromPercentEncoding(id.toUtf8());
    auto *response = new ThumbnailResponse(path, requestedSize);
    QThreadPool::globalInstance()->start(response);
    return response;
}
