#include "library.h"

#include <QCollator>
#include <QCoreApplication>
#include <QFileInfo>
#include <QLocale>
#include <QRegularExpression>
#include <QUrl>
#include <algorithm>

namespace {

// A class only to borrow QObject's tr(), so every string this file makes is a
// literal a catalog can find and carry.
class LibraryStrings {
    Q_DECLARE_TR_FUNCTIONS(Library)
};

struct SuffixGroup {
    Category category;
    const char *suffixes;
};

// One list next to its category, so adding a type is one word. The suffixes
// also drive the search: "pdf" finds documents, "zip" finds archives.
const SuffixGroup groups[] = {
    {Category::Images, "png jpg jpeg webp gif bmp tif tiff heic heif avif svg ico jxl raw cr2 nef dng arw"},
    {Category::Videos, "mp4 mkv mov webm avi m4v mpg mpeg ts flv wmv mts ogv"},
    {Category::Music, "mp3 flac ogg opus wav m4a aac wma aiff alac mid midi"},
    {Category::Documents,
     "pdf doc docx odt rtf txt md markdown org typ rst tex csv tsv xls xlsx ods ppt pptx odp epub mobi azw3 json yaml yml toml "
     "ini conf log html htm xml"},
    {Category::Archives, "zip tar gz tgz bz2 tbz xz txz zst 7z rar iso cab lz4 lzma"},
    {Category::Apps, "appimage deb rpm snap flatpakref exe msi dmg pkg desktop run"},
};

QHash<QString, Category> &suffixMap() {
    static QHash<QString, Category> map = [] {
        QHash<QString, Category> made;
        for (const auto &group : groups)
            for (const QString &suffix : QString::fromLatin1(group.suffixes).split(' '))
                made.insert(suffix, group.category);
        return made;
    }();
    return map;
}

const char *suffixesFor(Category category) {
    for (const auto &group : groups)
        if (group.category == category)
            return group.suffixes;
    return "";
}

// Case, accents and the kind of space don't count: "cafe" finds "Café",
// "pa" finds "på", so a search written without the right keys still works.
QString fold(const QString &text) {
    QString out = text.normalized(QString::NormalizationForm_D);
    QString stripped;
    stripped.reserve(out.size());
    for (const QChar character : out)
        if (character.category() != QChar::Mark_NonSpacing)
            stripped.append(character);
    return stripped.toLower().replace(QChar(0x00a0), QChar(' '));
}

// Where a search looks: the name, what the entry says about itself, where a
// download came from, and the words inside the picture.
QString searchable(const Entry &entry) {
    QString haystack = entry.name;
    if (!entry.folder.isEmpty())
        haystack += QLatin1Char(' ') + entry.folder;
    if (!entry.keywords.isEmpty())
        haystack += QLatin1Char(' ') + entry.keywords;
    if (!entry.source.isEmpty())
        haystack += QLatin1Char(' ') + entry.source;
    if (!entry.text.isEmpty()) {
        haystack += QLatin1Char(' ');
        haystack += entry.text.left(20000);
    }
    return fold(haystack);
}

// One letter wrong, added or missing still finds the word. Only tried when the
// search as spelled found nothing at all, so it never widens a good answer.
bool fuzzyWord(const QString &haystack, const QString &word) {
    if (word.size() < 4)
        return false;
    for (int i = 0; i < word.size(); ++i) {
        QString shorter = word;
        shorter.remove(i, 1);
        if (shorter.size() >= 3 && haystack.contains(shorter))
            return true;
    }
    // A letter wrong: left, any one character, right.
    for (int i = 0; i < word.size(); ++i) {
        const QString left = word.left(i);
        const QString right = word.mid(i + 1);
        int from = 0;
        while (true) {
            const int at = haystack.indexOf(left, from);
            if (at < 0)
                break;
            if (haystack.mid(at + left.size() + 1, right.size()) == right)
                return true;
            from = at + 1;
        }
    }
    // A letter missing: left, one character in the haystack, right.
    for (int i = 0; i <= word.size(); ++i) {
        const QString left = word.left(i);
        const QString right = word.mid(i);
        int from = 0;
        while (true) {
            const int at = haystack.indexOf(left, from);
            if (at < 0)
                break;
            if (haystack.mid(at + left.size() + 1, right.size()) == right)
                return true;
            from = at + 1;
        }
    }
    return false;
}

// "writing" should find Write, Writer and skriving: a word matches when it is
// there, or when what is left of it after its ending is gone is there.
bool containsWord(const QString &haystack, const QString &word, bool fuzzy = false) {
    if (haystack.contains(word))
        return true;
    QString stem = word;
    for (const char *ending : {"ing", "ene", "er", "ed", "es", "s"}) {
        const QString suffix = QString::fromLatin1(ending);
        if (stem.endsWith(suffix) && stem.size() - suffix.size() >= 3) {
            stem.chop(suffix.size());
            break;
        }
    }
    if (stem != word && haystack.contains(stem))
        return true;
    return fuzzy && fuzzyWord(haystack, word);
}

} // namespace

Category categoryForSuffix(const QString &suffix) {
    const QString lower = suffix.toLower();
    if (lower.isEmpty())
        return Category::Other;
    if (lower == "appimage")
        return Category::Apps;
    return suffixMap().value(lower, Category::Other);
}

QString categoryKey(Category category) {
    switch (category) {
    case Category::Images: return QStringLiteral("images");
    case Category::Videos: return QStringLiteral("videos");
    case Category::Music: return QStringLiteral("music");
    case Category::Documents: return QStringLiteral("documents");
    case Category::Archives: return QStringLiteral("archives");
    case Category::Apps: return QStringLiteral("apps");
    default: return QStringLiteral("other");
    }
}

QString categoryLabel(Category category) {
    switch (category) {
    case Category::Images: return LibraryStrings::tr("Images");
    case Category::Videos: return LibraryStrings::tr("Videos");
    case Category::Music: return LibraryStrings::tr("Music");
    case Category::Documents: return LibraryStrings::tr("Documents");
    case Category::Archives: return LibraryStrings::tr("Archives");
    case Category::Apps: return LibraryStrings::tr("Apps");
    default: return LibraryStrings::tr("Other");
    }
}

QString suffixList(Category category) {
    return QString::fromLatin1(suffixesFor(category));
}

bool isScreenshot(const Entry &entry) {
    if (entry.category != Category::Images)
        return false;
    static const QRegularExpression pattern(
        QStringLiteral("screenshot|skjermbilde|sk[äa]rmbild|bildschirmfoto|captura|schermata|kopi av skjerm|screen shot"),
        QRegularExpression::CaseInsensitiveOption);
    return entry.name.contains(pattern) || entry.folder.endsWith(QStringLiteral("/Screenshots"));
}

QStringList Filter::hintPatterns() const {
    QStringList patterns;
    patterns.reserve(hints.size());
    for (const QRegularExpression &hint : hints)
        patterns.append(hint.pattern());
    return patterns;
}

bool Filter::operator==(const Filter &other) const {
    return categories == other.categories && folder == other.folder && folderContains == other.folderContains
        && suffixes == other.suffixes && paths == other.paths && minSize == other.minSize
        && maxSize == other.maxSize && after == other.after && before == other.before && text == other.text
        && hintPatterns() == other.hintPatterns()
        && sources == other.sources && screenshotsOnly == other.screenshotsOnly && installersOnly == other.installersOnly;
}

bool Filter::isEmpty() const {
    return categories.isEmpty() && folder.isEmpty() && folderContains.isEmpty() && suffixes.isEmpty() && paths.isEmpty()
        && minSize < 0 && maxSize < 0 && !after && !before
        && text.isEmpty() && hints.isEmpty() && sources.isEmpty() && !screenshotsOnly && !installersOnly;
}

bool Filter::matches(const Entry &entry) const {
    if (!categories.isEmpty() && !categories.contains(int(entry.category)))
        return false;
    if (!folder.isEmpty() && entry.folder != folder)
        return false;
    if (!folderContains.isEmpty() && !entry.folder.contains(folderContains, Qt::CaseInsensitive))
        return false;
    if (!suffixes.isEmpty() && !suffixes.contains(entry.suffix))
        return false;
    if (minSize >= 0 && entry.size < minSize)
        return false;
    if (maxSize >= 0 && entry.size > maxSize)
        return false;
    if (after && entry.modified < after && entry.added < after)
        return false;
    if (before && entry.modified >= before && entry.added >= before)
        return false;
    if (screenshotsOnly && !isScreenshot(entry))
        return false;
    if (installersOnly) {
        static const QSet<QString> installers{"appimage", "deb", "rpm", "exe", "msi", "dmg", "pkg", "run", "snap", "flatpakref"};
        if (!installers.contains(entry.suffix))
            return false;
    }
    if (!text.isEmpty() || !hints.isEmpty() || !phrases.isEmpty() || !textNot.isEmpty()) {
        const QString haystack = searchable(entry);
        const QStringList words = text.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        for (const QString &word : words)
            if (!containsWord(haystack, word, fuzzy))
                return false;
        for (const QRegularExpression &hint : hints)
            if (!hint.match(haystack).hasMatch())
                return false;
        for (const QString &phrase : phrases)
            if (!haystack.contains(fold(phrase)))
                return false;
        for (const QString &word : textNot)
            if (containsWord(haystack, fold(word)))
                return false;
    }
    if (!categoriesNot.isEmpty() && categoriesNot.contains(int(entry.category)))
        return false;
    if (!sources.isEmpty()) {
        bool found = false;
        for (const QString &source : sources)
            if (entry.source.contains(source, Qt::CaseInsensitive))
                found = true;
        if (!found)
            return false;
    }
    return true;
}

int FileModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : int(m_visible.size());
}

QString humanSize(qint64 bytes) {
    const QLocale locale;
    if (bytes < 1000)
        return LibraryStrings::tr("%1 B").arg(locale.toString(bytes));
    const char *units[] = {"kB", "MB", "GB", "TB"};
    double value = double(bytes) / 1000.0;
    int unit = 0;
    while (value >= 1000.0 && unit < 3) {
        value /= 1000.0;
        ++unit;
    }
    const int decimals = value < 10.0 && unit > 0 ? 1 : 0;
    return QStringLiteral("%1 %2").arg(locale.toString(value, 'f', decimals), QString::fromLatin1(units[unit]));
}

QString humanDate(qint64 milliseconds) {
    return QLocale().toString(QDateTime::fromMSecsSinceEpoch(milliseconds), QLocale::ShortFormat);
}

QVariant FileModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_visible.size())
        return {};
    const int row = m_visible[index.row()];
    const Entry &entry = m_entries[row];
    switch (role) {
    case PathRole: return entry.path;
    case NameRole: return entry.name;
    case FolderRole: return entry.folder;
    case FolderNameRole: return entry.folder.section('/', -1);
    case SuffixRole: return entry.suffix;
    case KindRole:
        if (entry.isDir)
            return LibraryStrings::tr("Folder");
        if (entry.isApp)
            return LibraryStrings::tr("App");
        return entry.suffix.isEmpty() ? LibraryStrings::tr("File") : entry.suffix.toUpper();
    case SizeRole: return entry.size;
    // A folder has no size of its own: it is a place, not a file. Saying "0 B"
    // about one is what makes a file manager look like it doesn't know.
    case SizeTextRole:
        if (entry.isApp)
            return QString();
        if (entry.isDir)
            return entry.sizeKnown ? humanSize(entry.size) : QString();
        return humanSize(entry.size);
    case DateRole: return entry.modified;
    case DateTextRole: return humanDate(entry.modified);
    case CategoryRole: return int(entry.category);
    case IsDirRole: return entry.isDir;
    case PreviewRole: {
        if (entry.isApp)
            return QStringLiteral("app");
        switch (entry.category) {
        case Category::Images: return QStringLiteral("image");
        case Category::Videos: return QStringLiteral("video");
        case Category::Music: return QStringLiteral("audio");
        case Category::Documents:
            if (entry.suffix == "pdf")
                return QStringLiteral("pdf");
            if (QStringList{"txt", "md", "markdown", "json", "yaml", "yml", "toml", "ini", "conf", "log", "csv", "html", "xml", "org", "rst", "tex"}
                    .contains(entry.suffix))
                return QStringLiteral("text");
            return QStringLiteral("none");
        default: return QStringLiteral("none");
        }
    }
    case ThumbRole: {
        if (entry.isApp && !entry.iconName.isEmpty())
            return QStringLiteral("image://app/") + QString::fromLatin1(QUrl::toPercentEncoding(entry.iconName));
        // Only what can make a picture asks for one; everything else shows its
        // suffix on a card, which is quicker and reads better than a generic icon.
        const bool wanted = entry.category == Category::Images || entry.category == Category::Videos
            || entry.category == Category::Music || entry.suffix == "pdf";
        if (!wanted)
            return QString();
        return QStringLiteral("image://thumb/") + QString::fromLatin1(QUrl::toPercentEncoding(entry.path));
    }
    case SourceRole: return entry.source;
    case IsAppRole: return entry.isApp;
    case RowRole: return int(index.row()); // the row the view shows, not the entry's place in the index
    default: return {};
    }
}

QHash<int, QByteArray> FileModel::roleNames() const {
    return {
        {PathRole, "path"},
        {NameRole, "name"},
        {FolderRole, "folder"},
        {FolderNameRole, "folderName"},
        {SuffixRole, "suffix"},
        {KindRole, "kind"},
        {SizeRole, "size"},
        {SizeTextRole, "sizeText"},
        {DateRole, "date"},
        {DateTextRole, "dateText"},
        {CategoryRole, "category"},
        {IsDirRole, "isDir"},
        {PreviewRole, "preview"},
        {ThumbRole, "thumb"},
        {SourceRole, "source"},
        {IsAppRole, "isApp"},
        {RowRole, "entryRow"},
    };
}

void FileModel::setEntries(QVector<Entry> entries) {
    beginResetModel();
    m_entries = std::move(entries);
    m_visible.clear();
    m_bytes = 0;
    endResetModel();
    rebuild();
}

void FileModel::setFilter(const Filter &filter) {
    if (m_filter == filter)
        return;
    m_filter = filter;
    rebuild();
}

void FileModel::setSort(const QString &key, bool descending) {
    m_sortKey = key;
    m_descending = descending;
    rebuild();
}

void FileModel::rebuild() {
    QVector<int> visible;
    visible.reserve(m_entries.size());
    qint64 bytes = 0;
    auto collect = [&](const Filter &filter) {
        visible.clear();
        bytes = 0;
        for (int i = 0; i < m_entries.size(); ++i) {
            if (filter.matches(m_entries[i])) {
                visible.append(i);
                bytes += m_entries[i].size;
            }
        }
    };
    collect(m_filter);

    // As spelled, nothing matched. Try once more allowing one letter to be
    // wrong, added or missing, which is how a hurried search usually is.
    if (visible.isEmpty() && !m_filter.fuzzy && (!m_filter.text.isEmpty() || !m_filter.hints.isEmpty())) {
        Filter forgiving = m_filter;
        forgiving.fuzzy = true;
        collect(forgiving);
    }

    // With a search on, what matches the name itself comes before what only
    // matches a description: searching "writing" should put Write at the top,
    // not the fifth entry that mentions the word.
    const bool ranked = !m_filter.text.isEmpty() || !m_filter.hints.isEmpty();
    QVector<int> scores;
    if (ranked) {
        scores.resize(m_entries.size());
        const QStringList words = m_filter.text.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        for (int i = 0; i < m_entries.size(); ++i) {
            const QString name = m_entries[i].name.toLower();
            int score = 0;
            for (const QRegularExpression &hint : m_filter.hints)
                if (hint.match(name).hasMatch())
                    score += 4;
            for (const QString &word : words)
                if (containsWord(name, word))
                    score += 2;
            scores[i] = score;
        }
    }

    const bool byName = m_sortKey == "name";
    QCollator collator;
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    const QString key = m_sortKey;
    const bool descending = m_descending;
    auto before = [&](int left, int right) {
        if (ranked && scores[left] != scores[right])
            return scores[left] > scores[right];
        const Entry &a = m_entries[left];
        const Entry &b = m_entries[right];
        if (byName) {
            const int order = collator.compare(a.name, b.name);
            return descending ? order > 0 : order < 0;
        }
        if (key == "size") {
            if (a.size != b.size)
                return descending ? a.size > b.size : a.size < b.size;
        } else if (key == "kind") {
            const int order = QString::compare(a.suffix, b.suffix, Qt::CaseInsensitive);
            if (order != 0)
                return descending ? order > 0 : order < 0;
        } else if (a.modified != b.modified) {
            return descending ? a.modified > b.modified : a.modified < b.modified;
        }
        return collator.compare(a.name, b.name) < 0;
    };

    std::stable_sort(visible.begin(), visible.end(), before);

    beginResetModel();
    m_visible = std::move(visible);
    m_bytes = bytes;
    endResetModel();
    emit changed();
}

const Entry *FileModel::entryAt(int row) const {
    if (row < 0 || row >= m_visible.size())
        return nullptr;
    return &m_entries.at(m_visible.at(row));
}

QString FileModel::pathAt(int row) const {
    const Entry *entry = entryAt(row);
    return entry ? entry->path : QString();
}

void FileModel::removePaths(const QStringList &paths) {
    if (paths.isEmpty())
        return;
    const QSet<QString> gone(paths.begin(), paths.end());
    QVector<Entry> kept;
    kept.reserve(m_entries.size());
    for (const Entry &entry : std::as_const(m_entries))
        if (!gone.contains(entry.path))
            kept.append(entry);
    setEntries(std::move(kept));
}
