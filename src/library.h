#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QHash>
#include <QRegularExpression>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVector>

// What a file is, by its suffix: the shelves on the home screen, and the
// filter the search chips produce.
enum class Category { Images, Videos, Music, Documents, Archives, Apps, Other, Count };

Category categoryForSuffix(const QString &suffix);
QString categoryKey(Category category);
QString categoryLabel(Category category);
QString suffixList(Category category);

// One file in the library. Everything the grid, the inspector and the clean up
// cards show comes from here, so a scan reads each file once.
struct Entry {
    QString path;
    QString name;
    QString folder;
    QString suffix;
    Category category = Category::Other;
    qint64 size = 0;
    qint64 modified = 0;
    qint64 added = 0;
    bool isDir = false;
    // A folder's size is only known once someone asked for it.
    bool sizeKnown = false;
    // An installed application from a .desktop entry, rather than a file the
    // user has: it is opened, never moved, and it has an icon instead of a
    // picture.
    bool isApp = false;
    QString command;
    QString iconName;
    QString comment;
    // What the entry says about itself — its generic name, keywords and
    // categories — so a search for what an app is can find it.
    QString keywords;
    // Where a file in the trash came from, so it can be put back.
    QString trashedFrom;
    // Where a download came from, read from the file's own xdg.origin.url.
    QString source;
    // The words inside a picture, read once and kept in a cache; empty for
    // everything else.
    QString text;
};

bool isScreenshot(const Entry &entry);

// Shared with QML, so a size reads the same in a card, the inspector and a
// clean up total.
QString humanSize(qint64 bytes);
QString humanDate(qint64 milliseconds);

// What the list shows: a section, the search chips, or a review list from a
// clean up card. Empty categories mean every category.
struct Filter {
    QSet<int> categories;
    QString folder;      // browse one folder, not everything under it
    QString folderContains; // "Downloads", for the section of the same name
    QStringList suffixes;   // one kind of file, when the search names an extension
    QStringList paths;   // an explicit list, in this order
    qint64 minSize = -1;
    qint64 maxSize = -1;
    qint64 after = 0;
    qint64 before = 0;
    QString text;        // every word looked for in the name, the entry's own
                         // words, where it came from, and its picture's text
    // Words understood as concepts ("writing") rather than as names: the files
    // they stand for say write, text, note or skriv somewhere.
    QVector<QRegularExpression> hints;
    // "quoted phrase": found as typed.
    QStringList phrases;
    // "not screenshots", "-draft": what must not be in the answer.
    QStringList textNot;
    QSet<int> categoriesNot;
    QStringList sources; // host substrings, for downloads
    bool screenshotsOnly = false;
    bool installersOnly = false;
    // When nothing matched as spelled, the same search is tried once more
    // allowing a letter to be wrong, added or missing.
    bool fuzzy = false;

    bool operator==(const Filter &other) const;
    QStringList hintPatterns() const;
    bool matches(const Entry &entry) const;
    bool isEmpty() const;
};

// The whole library, filtered and sorted for the view that asks for it. The
// entries are replaced after a scan; the filter changes far more often, so it
// keeps a list of visible rows rather than a copy of the files.
class FileModel : public QAbstractListModel {
    Q_OBJECT

public:
    enum Roles {
        PathRole = Qt::UserRole + 1,
        NameRole,
        FolderRole,
        FolderNameRole,
        SuffixRole,
        KindRole,
        SizeRole,
        SizeTextRole,
        DateRole,
        DateTextRole,
        CategoryRole,
        IsDirRole,
        PreviewRole,
        ThumbRole,
        SourceRole,
        IsAppRole,
        RowRole,
    };

    explicit FileModel(QObject *parent = nullptr) : QAbstractListModel(parent) {}

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    void setEntries(QVector<Entry> entries);
    void setEntriesAndFilter(QVector<Entry> entries, const Filter &filter, const QString &sortKey = {}, int descending = -1);
    void setFilterAndSort(const Filter &filter, const QString &sortKey, bool descending);
    void setFilter(const Filter &filter);
    const Filter &filter() const { return m_filter; }

    void setSort(const QString &key, bool descending);
    QString sortKey() const { return m_sortKey; }
    bool sortDescending() const { return m_descending; }

    const Entry *entryAt(int row) const;
    QString pathAt(int row) const;
    qint64 bytes() const { return m_bytes; }
    int count() const { return int(m_visible.size()); }
    const QVector<Entry> &entries() const { return m_entries; }

    // Updates one row's cached thumbnails after a file is trashed, so the grid
    // doesn't have to be rescanned to drop it.
    void removePaths(const QStringList &paths);

signals:
    void changed();

private:
    void rebuild();

    QVector<Entry> m_entries;
    mutable QVector<QString> m_folded;
    QVector<int> m_visible;
    Filter m_filter;
    QString m_sortKey = QStringLiteral("date");
    bool m_descending = true;
    qint64 m_bytes = 0;
};
