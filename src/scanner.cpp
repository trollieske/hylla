#include "scanner.h"

#include <QDir>
#include <QFileInfo>
#include <QSet>
#include <QStandardPaths>

#include <functional>

#ifdef Q_OS_LINUX
#include <sys/xattr.h>
#endif

namespace {

// Folders whose contents belong to a program, not to the user: walking into
// them makes the scan slower by an order of magnitude and fills the library
// with files nobody opens.
const QSet<QString> skippedFolders{
    "node_modules", "__pycache__", ".venv", "venv", "env", ".git", ".cache", ".npm", ".cargo", ".rustup", ".gradle",
    ".android", ".mozilla", ".thunderbird", ".config", ".local", ".var", ".steam", "steamapps", "Snap", "snap",
    ".wine", "Trash", ".Trash-1000", ".thumbnails", "site-packages", ".pnpm-store", ".next", ".nuxt", "target",
    "build", "dist", ".direnv", ".terraform", "DerivedData",
};

constexpr int kMaxDepth = 12;
constexpr int kMaxFiles = 200000;

Entry entryFor(const QFileInfo &info, bool withSource) {
    Entry entry;
    entry.path = info.filePath();
    entry.name = info.fileName();
    entry.folder = info.absolutePath();
    entry.suffix = info.suffix().toLower();
    entry.category = categoryForSuffix(entry.suffix);
    entry.isDir = info.isDir();
    entry.size = info.isDir() ? 0 : info.size();
    entry.modified = info.lastModified().toMSecsSinceEpoch();
    const QDateTime born = info.birthTime();
    entry.added = born.isValid() ? born.toMSecsSinceEpoch() : entry.modified;
    if (withSource)
        entry.source = originUrl(entry.path);
    return entry;
}

void walk(const QString &directory, int depth, int *count, QVector<Entry> *entries,
          const std::function<void(int)> &progress) {
    if (depth > kMaxDepth || *count >= kMaxFiles)
        return;
    QDir dir(directory);
    const QFileInfoList items = dir.entryInfoList(QDir::Files | QDir::Dirs | QDir::NoSymLinks | QDir::NoDotAndDotDot);
    const bool downloads = directory.contains(QStringLiteral("Download"), Qt::CaseInsensitive);
    QStringList subfolders;
    for (const QFileInfo &info : items) {
        if (*count >= kMaxFiles)
            break;
        if (info.fileName().startsWith(QLatin1Char('.')))
            continue;
        if (info.isDir()) {
            if (!skippedFolders.contains(info.fileName()))
                subfolders.append(info.filePath());
            continue;
        }
        if (info.isSymbolicLink() || !info.isReadable())
            continue;
        entries->append(entryFor(info, downloads));
        ++*count;
        if (*count % 250 == 0 && progress)
            progress(*count);
    }
    for (const QString &subfolder : std::as_const(subfolders))
        walk(subfolder, depth + 1, count, entries, progress);
}

} // namespace

QString originUrl(const QString &path) {
#ifdef Q_OS_LINUX
    char buffer[1024];
    for (const char *name : {"user.xdg.origin.url", "metadata::download-uri"}) {
        const ssize_t length = getxattr(path.toUtf8().constData(), name, buffer, sizeof buffer - 1);
        if (length > 0) {
            const QString url = QString::fromUtf8(buffer, int(length)).trimmed();
            const QUrl parsed(url);
            QString host = parsed.host();
            if (host.startsWith(QStringLiteral("www.")))
                host.remove(0, 4);
            if (!host.isEmpty())
                return host;
            if (!url.isEmpty())
                return url;
        }
    }
#else
    Q_UNUSED(path);
#endif
    return {};
}

QStringList libraryRoots(const QStringList &pinned) {
    const QString home = QDir::homePath();
    QStringList roots;
    const auto locations = {QStandardPaths::DownloadLocation, QStandardPaths::PicturesLocation,
                            QStandardPaths::DocumentsLocation, QStandardPaths::MusicLocation,
                            QStandardPaths::MoviesLocation, QStandardPaths::DesktopLocation};
    for (auto location : locations) {
        const QString path = QStandardPaths::writableLocation(location);
        if (path.isEmpty() || path == home || roots.contains(path) || !QFileInfo(path).isDir())
            continue;
        roots.append(path);
    }
    for (const QString &pin : pinned) {
        const QString path = QDir::cleanPath(pin);
        if (path != home && !roots.contains(path) && QFileInfo(path).isDir())
            roots.append(path);
    }
    return roots;
}

QVector<Entry> scanLibrary(const QStringList &roots, const std::function<void(int)> &progress) {
    QVector<Entry> entries;
    int count = 0;
    for (const QString &root : roots)
        walk(root, 0, &count, &entries, progress);
    if (progress)
        progress(count);
    return entries;
}

QVector<Entry> readFolder(const QString &path) {
    QVector<Entry> entries;
    const QFileInfoList items =
        QDir(path).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoSymLinks | QDir::NoDotAndDotDot, QDir::DirsFirst);
    for (const QFileInfo &info : items) {
        if (info.fileName().startsWith(QLatin1Char('.')))
            continue;
        if (!info.isReadable())
            continue;
        entries.append(entryFor(info, false));
    }
    return entries;
}
