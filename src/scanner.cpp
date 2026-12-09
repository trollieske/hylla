#include "scanner.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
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

namespace {

QString unescapeDesktop(const QString &value) {
    QString text;
    for (int i = 0; i < value.size(); ++i) {
        if (value[i] != QLatin1Char('\\') || i + 1 >= value.size()) {
            text.append(value[i]);
            continue;
        }
        const QChar escaped = value[++i];
        text.append(escaped == QLatin1Char('s') ? QChar(' ')
                    : escaped == QLatin1Char('n') ? QChar('\n')
                    : escaped == QLatin1Char('t') ? QChar('\t')
                    : escaped == QLatin1Char('r') ? QChar('\r')
                                                 : escaped);
    }
    return text;
}

// The keys a launcher needs, read straight from the [Desktop Entry] group: a
// .desktop file is simple enough that a full parser would be more to trust
// than to write.
QHash<QString, QString> readDesktopEntry(const QString &path) {
    QHash<QString, QString> entry;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return entry;
    bool inside = false;
    while (!file.atEnd()) {
        const QString line = QString::fromUtf8(file.readLine()).trimmed();
        if (line.isEmpty() || line.startsWith(QLatin1Char('#')))
            continue;
        if (line.startsWith(QLatin1Char('['))) {
            inside = line == QLatin1String("[Desktop Entry]");
            continue;
        }
        if (!inside)
            continue;
        const qsizetype equals = line.indexOf(QLatin1Char('='));
        if (equals <= 0)
            continue;
        entry.insert(line.left(equals).trimmed(), unescapeDesktop(line.mid(equals + 1).trimmed()));
    }
    return entry;
}

// Name[pt-BR], Name[pt], Name[no]: the first one this desktop's language names,
// and then the plain Name.
QString localizedName(const QHash<QString, QString> &entry, const QString &language) {
    QStringList codes{language};
    const QString base = language.section(QLatin1Char('-'), 0, 0);
    if (!base.isEmpty() && base != language)
        codes.append(base);
    for (const QString &code : std::as_const(codes)) {
        const QString value = entry.value(QStringLiteral("Name[") + code + QLatin1Char(']'));
        if (!value.isEmpty())
            return value;
    }
    return entry.value(QStringLiteral("Name"));
}

} // namespace

QVector<Entry> scanApplications(const QString &language, const QStringList &directories) {
    QStringList places;
    if (directories.isEmpty()) {
        // The user's own entries come first, and win over a system entry with
        // the same file name.
        for (const QString &directory : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation))
            if (!places.contains(directory))
                places.append(directory);
        places.append(QStringLiteral("/var/lib/flatpak/exports/share/applications"));
        places.append(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                      + QStringLiteral("/flatpak/exports/share/applications"));
    } else {
        places = directories;
    }

    QHash<QString, Entry> byId;
    QStringList order;
    const QString localeName = language.isEmpty() ? QLocale().name() : language;
    for (const QString &directory : std::as_const(places)) {
        const QFileInfoList files = QDir(directory).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files);
        for (const QFileInfo &info : files) {
            const QString id = info.fileName();
            if (byId.contains(id))
                continue;
            const QHash<QString, QString> desktop = readDesktopEntry(info.filePath());
            if (desktop.value(QStringLiteral("Type")) != QLatin1String("Application"))
                continue;
            if (desktop.value(QStringLiteral("NoDisplay")) == QLatin1String("true")
                || desktop.value(QStringLiteral("Hidden")) == QLatin1String("true"))
                continue;
            const QString name = localizedName(desktop, localeName);
            if (name.isEmpty())
                continue;
            const QString tryExec = desktop.value(QStringLiteral("TryExec"));
            if (!tryExec.isEmpty() && QStandardPaths::findExecutable(tryExec).isEmpty())
                continue;

            Entry entry;
            entry.path = info.filePath();
            entry.name = name;
            entry.folder = directory;
            entry.category = Category::Apps;
            entry.isApp = true;
            entry.command = desktop.value(QStringLiteral("Exec"));
            entry.iconName = desktop.value(QStringLiteral("Icon"));
            entry.comment = desktop.value(QStringLiteral("Comment"));
            // What the entry says it is, in its own words, so a search for
            // "writing" finds the app whose keywords say write.
            entry.keywords = QStringList{desktop.value(QStringLiteral("GenericName")),
                                         desktop.value(QStringLiteral("Keywords")),
                                         desktop.value(QStringLiteral("Comment")),
                                         desktop.value(QStringLiteral("Categories"))}
                                 .join(QLatin1Char(' '))
                                 .replace(QLatin1Char(';'), QLatin1Char(' '));
            entry.modified = info.lastModified().toMSecsSinceEpoch();
            entry.added = entry.modified;
            if (desktop.value(QStringLiteral("Terminal")) == QLatin1String("true"))
                entry.suffix = QStringLiteral("terminal");
            byId.insert(id, entry);
            order.append(id);
        }
    }

    QVector<Entry> apps;
    apps.reserve(order.size());
    for (const QString &id : std::as_const(order)) {
        const Entry entry = byId.value(id);
        if (!entry.name.isEmpty())
            apps.append(entry);
    }
    return apps;
}

QVector<Entry> scanTrash(const QString &rootPath) {
    const QString root = rootPath.isEmpty()
        ? QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash")
        : rootPath;
    const QString files = root + QStringLiteral("/files");
    const QString info = root + QStringLiteral("/info");
    QVector<Entry> entries;
    const QFileInfoList items =
        QDir(files).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden, QDir::Time);
    for (const QFileInfo &item : items) {
        Entry entry = entryFor(item, false);
        entry.name = item.fileName();
        entry.folder = QString();
        entry.trashedFrom = QString();
        // The .trashinfo file beside it says where it lived and when it went.
        QFile infoFile(info + QLatin1Char('/') + item.fileName() + QStringLiteral(".trashinfo"));
        if (infoFile.open(QIODevice::ReadOnly)) {
            for (const QByteArray &line : infoFile.readAll().split('\n')) {
                const QString text = QString::fromUtf8(line).trimmed();
                if (text.startsWith(QLatin1String("Path="))) {
                    entry.trashedFrom = QUrl::fromPercentEncoding(text.mid(5).toUtf8());
                    const int slash = entry.trashedFrom.lastIndexOf(QLatin1Char('/'));
                    if (slash > 0) {
                        entry.folder = entry.trashedFrom.left(slash);
                        entry.name = entry.trashedFrom.mid(slash + 1);
                    }
                } else if (text.startsWith(QLatin1String("DeletionDate="))) {
                    const QDateTime deleted = QDateTime::fromString(text.mid(13), Qt::ISODate);
                    if (deleted.isValid())
                        entry.modified = deleted.toMSecsSinceEpoch();
                }
            }
        }
        entries.append(entry);
    }
    return entries;
}

QVector<Entry> readFolder(const QString &path, bool showHidden) {
    QVector<Entry> entries;
    QDir::Filters filters = QDir::Files | QDir::Dirs | QDir::NoSymLinks | QDir::NoDotAndDotDot;
    if (showHidden)
        filters |= QDir::Hidden;
    const QFileInfoList items = QDir(path).entryInfoList(filters, QDir::DirsFirst);
    for (const QFileInfo &info : items) {
        if (!showHidden && info.fileName().startsWith(QLatin1Char('.')))
            continue;
        if (!info.isReadable())
            continue;
        entries.append(entryFor(info, false));
    }
    return entries;
}
