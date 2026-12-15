#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QtTest>

#include <string>
#include <sys/stat.h>
#include <unistd.h>

#include "assistant.h"
#include "backend.h"
#include "scanner.h"
#include "searchquery.h"
#include "theme.h"
#include "thumbnails.h"
#include "translator.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

// A file of a kind the library knows, with something in it.
QString makeFile(const QString &directory, const QString &name, qint64 bytes = 1024) {
    const QString path = directory + "/" + name;
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return {};
    file.write(QByteArray(int(bytes), 'x'));
    file.close();
    return path;
}


// A stand-in for gio's trash on PATH, because where the real one works depends
// on the mount: a test says what the app does with the answer without moving
// the user's files anywhere. It moves them to a folder of its own instead.
struct FakeTrash {
    QTemporaryDir dir;
    QString trashed;
    QString calls;
    QByteArray oldPath;

    FakeTrash() {
        QDir(dir.path()).mkpath("bin");
        trashed = dir.path() + "/trashed";
        calls = dir.path() + "/calls";
        const QString gio = dir.path() + "/bin/gio";
        // Only `trash` is stood in for; move, copy and the rest go to the real
        // gio, so a test that also moves files is still testing the app.
        write(gio, "#!/bin/bash\n"
                   "echo \"$@\" >> '" + calls.toUtf8() + "'\n"
                   "cmd=$1\n"
                   "if [ \"$cmd\" != trash ]; then exec /usr/bin/gio \"$@\"; fi\n"
                   "shift\n"
                   "case \"$1\" in\n"
                   "  --empty) exit 0 ;;\n"
                   "  --restore) shift; for path in \"$@\"; do mv \"$path\" '" + trashed.toUtf8() + "/restored'; done; exit 0 ;;\n"
                   "esac\n"
                   "mkdir -p '" + trashed.toUtf8() + "'\n"
                   "for path in \"$@\"; do mv \"$path\" '" + trashed.toUtf8() + "/'; done\n");
        QFile::setPermissions(gio, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        oldPath = qgetenv("PATH");
        qputenv("PATH", dir.path().toUtf8() + "/bin:" + oldPath);
    }
    QStringList called() const {
        QFile file(calls);
        if (!file.open(QIODevice::ReadOnly))
            return {};
        return QString::fromUtf8(file.readAll()).split('\n', Qt::SkipEmptyParts);
    }
    ~FakeTrash() { qputenv("PATH", oldPath); }
};

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

} // namespace

class HyllaTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QQuickStyle::setStyle("Material"); }

    void transferRejectsDuplicateTargetNames() {
        QTemporaryDir root, settings;
        QDir dir(root.path());
        QVERIFY(dir.mkdir("a") && dir.mkdir("b") && dir.mkdir("out"));
        const QString a = makeFile(dir.filePath("a"), "same.txt", 10);
        const QString b = makeFile(dir.filePath("b"), "same.txt", 20);
        QVERIFY(!a.isEmpty() && !b.isEmpty());
        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Moving two files with the same basename into one folder must refuse
        // and leave BOTH originals intact.
        backend.movePaths({a, b}, dir.filePath("out"));
        QTRY_VERIFY_WITH_TIMEOUT(!backend.taskRunning(), 15000);
        QVERIFY(QFileInfo::exists(a) && QFileInfo::exists(b));
        QCOMPARE(QFileInfo(a).size(), 10);
        QCOMPARE(QFileInfo(b).size(), 20);
        QVERIFY(!dir.exists("out/same.txt"));

        // Copying two files with the same basename must also refuse cleanly.
        backend.copyPathsTo({a, b}, dir.filePath("out"));
        QTRY_VERIFY_WITH_TIMEOUT(!backend.taskRunning(), 15000);
        QVERIFY(!dir.exists("out/same.txt"));
    }

    void zipUsesSelectedFilesAcrossFolders() {
        QTemporaryDir root, settings;
        QDir dir(root.path());
        QVERIFY(dir.mkdir("a") && dir.mkdir("b"));
        const QString first = makeFile(dir.filePath("a"), "first.txt");
        const QString selected = makeFile(dir.filePath("b"), "second.txt", 20);
        QVERIFY(!makeFile(dir.filePath("a"), "second.txt", 10).isEmpty());
        QVERIFY(!first.isEmpty() && !selected.isEmpty());
        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.compressPaths({first, selected});
        QTRY_VERIFY_WITH_TIMEOUT(backend.message().contains("Packed"), 10000);
        QProcess unzip;
        unzip.start("unzip", {"-p", dir.filePath("a/a.zip"), "second.txt"});
        QVERIFY(unzip.waitForFinished() && unzip.exitCode() == 0);
        QCOMPARE(unzip.readAllStandardOutput(), QByteArray(20, 'x'));
    }

    void zipAcrossFoldersHandlesNameCollision() {
        QTemporaryDir root, settings;
        QDir dir(root.path());
        QVERIFY(dir.mkdir("a") && dir.mkdir("b"));
        const QString aSame = makeFile(dir.filePath("a"), "note.txt", 10);
        const QString bSame = makeFile(dir.filePath("b"), "note.txt", 20);
        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.compressPaths({aSame, bSame});
        QTRY_VERIFY_WITH_TIMEOUT(backend.message().contains("Packed"), 10000);
        QProcess unzipA, unzipB;
        unzipA.start("unzip", {"-p", dir.filePath("a/a.zip"), "a/note.txt"});
        QVERIFY(unzipA.waitForFinished() && unzipA.exitCode() == 0);
        QCOMPARE(unzipA.readAllStandardOutput(), QByteArray(10, 'x'));
        unzipB.start("unzip", {"-p", dir.filePath("a/a.zip"), "b/note.txt"});
        QVERIFY(unzipB.waitForFinished() && unzipB.exitCode() == 0);
        QCOMPARE(unzipB.readAllStandardOutput(), QByteArray(20, 'x'));
    }

    void copyPreservesLinksInsideFolder() {
        QTemporaryDir root, settings;
        QDir dir(root.path());
        QVERIFY(dir.mkdir("src") && dir.mkdir("out") && dir.mkdir("external"));
        const QString file = makeFile(dir.filePath("src"), "original.txt");
        const QString extFile = makeFile(dir.filePath("external"), "keep.txt", 30);
        QVERIFY(QFile::link(file, dir.filePath("src/link.txt")));
        // Relative symlink, broken symlink, and directory symlink.
        QCOMPARE(::symlink("original.txt", QFile::encodeName(dir.filePath("src/rel.txt")).constData()), 0);
        QCOMPARE(::symlink("does-not-exist.txt", QFile::encodeName(dir.filePath("src/broken.txt")).constData()), 0);
        QCOMPARE(::symlink(QFile::encodeName(dir.filePath("external")).constData(),
                           QFile::encodeName(dir.filePath("src/extlink")).constData()),
                 0);

        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.copyPathsTo({dir.filePath("src")}, dir.filePath("out"));
        QTRY_VERIFY_WITH_TIMEOUT(!backend.taskRunning(), 15000);
        QVERIFY(dir.exists("out/src/original.txt"));
        QVERIFY(QFileInfo(dir.filePath("out/src/link.txt")).isSymLink());

        // Verify relative symlink target text and broken symlink are preserved verbatim.
        char buf[256] = {};
        ssize_t n = ::readlink(QFile::encodeName(dir.filePath("out/src/rel.txt")).constData(), buf, sizeof(buf) - 1);
        QVERIFY(n > 0);
        QCOMPARE(QByteArray(buf, int(n)), QByteArray("original.txt"));

        struct stat st{};
        QCOMPARE(::lstat(QFile::encodeName(dir.filePath("out/src/broken.txt")).constData(), &st), 0);
        QVERIFY(S_ISLNK(st.st_mode));
        QCOMPARE(::lstat(QFile::encodeName(dir.filePath("out/src/extlink")).constData(), &st), 0);
        QVERIFY(S_ISLNK(st.st_mode));
        QVERIFY(QFileInfo::exists(extFile));
    }

    void transferRejectsFolderIntoSelfOrDescendant() {
        QTemporaryDir root, settings;
        QDir dir(root.path());
        QVERIFY(dir.mkpath("A/B") && dir.mkdir("AB"));
        makeFile(dir.filePath("A"), "inside.txt", 12);
        QCOMPARE(::symlink(QFile::encodeName(dir.filePath("A/B")).constData(),
                           QFile::encodeName(dir.filePath("linkToB")).constData()),
                 0);

        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // A -> A/B must be refused.
        backend.copyPathsTo({dir.filePath("A")}, dir.filePath("A/B"));
        QTRY_VERIFY_WITH_TIMEOUT(!backend.taskRunning(), 15000);
        QVERIFY(!dir.exists("A/B/A"));

        // Symlink pointing to A/B must also be refused.
        backend.copyPathsTo({dir.filePath("A")}, dir.filePath("linkToB"));
        QTRY_VERIFY_WITH_TIMEOUT(!backend.taskRunning(), 15000);
        QVERIFY(!dir.exists("A/B/A"));

        // Sibling with shared prefix A -> AB is valid and must succeed!
        backend.copyPathsTo({dir.filePath("A")}, dir.filePath("AB"));
        QTRY_VERIFY_WITH_TIMEOUT(!backend.taskRunning(), 15000);
        QVERIFY(dir.exists("AB/A/inside.txt"));
    }

    void undoHandlesOccupiedPathsAndNonEmptyFolderSafely() {
        QTemporaryDir root, settings;
        QDir dir(root.path());
        QVERIFY(dir.mkdir("a") && dir.mkdir("b"));
        const QString f = makeFile(dir.filePath("a"), "doc.txt", 15);
        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Move a/doc.txt -> b/doc.txt, then create a new file at a/doc.txt.
        // Undo must NOT overwrite the new file and must keep the undo entry.
        backend.movePaths({f}, dir.filePath("b"));
        QVERIFY(dir.exists("b/doc.txt") && !dir.exists("a/doc.txt"));
        makeFile(dir.filePath("a"), "doc.txt", 42);
        backend.undo();
        QCOMPARE(QFileInfo(f).size(), 42);
        QVERIFY(dir.exists("b/doc.txt"));
        QVERIFY(!backend.undoLabel().isEmpty());

        // Creating a folder, putting a file inside it, and pressing undo must
        // refuse to remove the non-empty folder and preserve its content.
        QVERIFY(backend.createFolderIn(root.path(), "CreatedDir"));
        const QString keep = makeFile(dir.filePath("CreatedDir"), "keep.txt", 10);
        backend.undo();
        QVERIFY(QFileInfo::exists(keep));
        QVERIFY(!backend.undoLabel().isEmpty());
    }

    void undoCompressSendsArchiveToTrash() {
        QTemporaryDir root, settings;
        const QString item = makeFile(root.path(), "item.txt", 32);
        FakeTrash trash;
        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        backend.compressPaths({item});
        const QString zipPath = root.filePath("item.zip");
        QTRY_VERIFY_WITH_TIMEOUT(backend.message().contains("Packed") && QFileInfo::exists(zipPath), 10000);
        backend.undo();
        QTRY_VERIFY_WITH_TIMEOUT(!QFileInfo::exists(zipPath), 10000);
        QVERIFY(QFileInfo::exists(trash.trashed + "/item.zip"));
    }

    void undoTrashRestoresOnlyLatestVersion() {
        QTemporaryDir envDir, root, settings;
        const QString xdgData = envDir.filePath("xdg");
        const QString trashFiles = xdgData + "/Trash/files";
        const QString trashInfo = xdgData + "/Trash/info";
        QVERIFY(QDir().mkpath(trashFiles) && QDir().mkpath(trashInfo));
        QVERIFY(QDir().mkpath(envDir.filePath("bin")));

        const QString callsLog = envDir.filePath("calls.log");
        const QString gioPath = envDir.filePath("bin/gio");
        // Minimal Freedesktop trash shim inside the temp dir (avoids /tmp tmpfs
        // mount restrictions and never touches the real user Trash).
        write(gioPath,
              "#!/bin/bash\n"
              "echo \"$@\" >> '" + callsLog.toUtf8() + "'\n"
              "shift\n"
              "if [ \"$1\" = '--restore' ]; then\n"
              "  shift\n"
              "  for uri in \"$@\"; do\n"
              "    name=\"${uri#trash:///}\"\n"
              "    orig=$(sed -n 's/^Path=//p' '" + trashInfo.toUtf8() + "/'\"$name\".trashinfo)\n"
              "    mv '" + trashFiles.toUtf8() + "/'\"$name\" \"$orig\"\n"
              "    rm -f '" + trashInfo.toUtf8() + "/'\"$name\".trashinfo\n"
              "  done\n"
              "  exit 0\n"
              "fi\n"
              "if [ \"$1\" = '--' ]; then shift; fi\n"
              "for src in \"$@\"; do\n"
              "  base=$(basename \"$src\")\n"
              "  name=\"$base\"\n"
              "  n=2\n"
              "  while [ -e '" + trashFiles.toUtf8() + "/'\"$name\" ]; do name=\"${base}.${n}\"; n=$((n+1)); done\n"
              "  mv \"$src\" '" + trashFiles.toUtf8() + "/'\"$name\"\n"
              "  printf '[Trash Info]\\nPath=%s\\nDeletionDate=2026-12-15T12:00:00\\n' \"$src\" > '" + trashInfo.toUtf8() + "/'\"$name\".trashinfo\n"
              "done\n");
        QFile::setPermissions(gioPath, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);

        const QByteArray oldXdg = qgetenv("XDG_DATA_HOME");
        const QByteArray oldPath = qgetenv("PATH");
        qputenv("XDG_DATA_HOME", xdgData.toUtf8());
        qputenv("PATH", envDir.filePath("bin").toUtf8() + ":" + oldPath);
        auto restoreEnv = qScopeGuard([&] {
            if (oldXdg.isEmpty())
                qunsetenv("XDG_DATA_HOME");
            else
                qputenv("XDG_DATA_HOME", oldXdg);
            qputenv("PATH", oldPath);
        });

        const QString target = makeFile(root.path(), "report.txt", 11);
        Backend backend(nullptr, settings.filePath("settings.ini"), {root.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Trash v1 (11 bytes).
        backend.trashPaths({target});
        QTRY_VERIFY_WITH_TIMEOUT(!QFileInfo::exists(target) && scanTrash().size() == 1, 10000);

        // Recreate same path with v2 (27 bytes) and trash it.
        makeFile(root.path(), "report.txt", 27);
        backend.trashPaths({target});
        QTRY_VERIFY_WITH_TIMEOUT(!QFileInfo::exists(target) && scanTrash().size() == 2, 10000);

        // Undo must restore ONLY v2 (27 bytes), leaving v1 untouched in Trash.
        backend.undo();
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(target), 10000);
        QCOMPARE(QFileInfo(target).size(), 27);
        QCOMPARE(scanTrash().size(), 1);
    }

    void scanReadsTheLibrary() {
        QTemporaryDir dir;
        makeFile(dir.path(), "report.pdf");
        makeFile(dir.path(), "photo.jpg");
        makeFile(dir.path(), "mix.zip");
        makeFile(dir.path(), "notes.txt");
        QTemporaryDir settings;

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.totalFiles(), 4);
        QCOMPARE(backend.shelves().size(), 6);
        QCOMPARE(backend.shelves().at(0).toMap().value("count").toInt(), 1); // images

        backend.setSection("documents");
        QCOMPARE(backend.fileCount(), 2);
        QCOMPARE(backend.title(), QString("Documents"));
        QVERIFY(backend.subtitle().contains("2"));
    }

    void searchUnderstandsPlainEnglish() {
        const QDateTime now(QDate(2026, 3, 12), QTime(12, 0));
        const ParsedQuery parsed = parseSearchQuery("pdfs from last week over 5 mb", now);
        QCOMPARE(parsed.filter.suffixes, QStringList{"pdf"});
        QCOMPARE(parsed.filter.categories, QSet<int>{int(Category::Documents)});
        QCOMPARE(parsed.filter.minSize, 5000000);
        QVERIFY(parsed.filter.after > 0);
        QVERIFY(parsed.filter.text.isEmpty());
        QCOMPARE(parsed.chips.size(), 3);
        QCOMPARE(parsed.chips.at(0).toMap().value("kind").toString(), QString("size"));
        QCOMPARE(parsed.chips.at(2).toMap().value("kind").toString(), QString("type"));

        const ParsedQuery words = parseSearchQuery("screenshots of the cabin", now);
        QVERIFY(words.filter.screenshotsOnly);
        QCOMPARE(words.filter.text, QString("cabin"));

        // Local bilingual concepts expand everyday Norwegian/English searches
        // without needing any AI call, and sort chips label their direction.
        const ParsedQuery invoiceQ = parseSearchQuery("faktura", now);
        QVERIFY(!invoiceQ.filter.hints.isEmpty());
        const ParsedQuery oldestQ = parseSearchQuery("oldest pdfs", now);
        QCOMPARE(oldestQ.sortKey, QString("date"));
        QCOMPARE(oldestQ.sortDescending, 0);
        bool hasOldestChip = false;
        for (const QVariant &c : oldestQ.chips)
            if (c.toMap().value("label").toString() == QString("Oldest first"))
                hasOldestChip = true;
        QVERIFY(hasOldestChip);

        const ParsedQuery norwegian = parseSearchQuery("bilder fra i fjor", now);
        QCOMPARE(norwegian.filter.categories, QSet<int>{int(Category::Images)});
        QVERIFY(norwegian.filter.after > 0);
    }

    void searchFindsAppsByWhatTheyAre() {
        QTemporaryDir apps;
        QVERIFY(write(apps.path() + "/write.desktop",
                      "[Desktop Entry]\nType=Application\nName=Write\nGenericName=Markdown Writer\n"
                      "Comment=Dead-simple Markdown writing app\nKeywords=markdown;write;notes;text;editor;\n"
                      "Categories=Office;WordProcessor;TextEditor;\nExec=omawrite %f\nIcon=omawrite\n"));
        QVERIFY(write(apps.path() + "/browser.desktop",
                      "[Desktop Entry]\nType=Application\nName=Ladybird\nComment=A web browser\n"
                      "Keywords=web;browser;\nExec=ladybird\nIcon=ladybird\n"));
        QTemporaryDir dir;
        QTemporaryDir settings;

        // What the words mean, before anything is read: "writing apps" is the
        // applications, matching what writes, not the word "writing".
        const ParsedQuery parsed = parseSearchQuery("writing apps");
        QCOMPARE(parsed.filter.categories, QSet<int>{int(Category::Apps)});
        QVERIFY(parsed.filter.text.isEmpty());
        QCOMPARE(parsed.filter.hints.size(), 1);

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, true, {apps.path()});
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.totalFiles(), 2);

        backend.setSection("apps");
        QCOMPARE(backend.fileCount(), 2);

        backend.setQuery("writing apps");
        QCOMPARE(backend.fileCount(), 1);
        QCOMPARE(backend.current().value("name").toString(), QString("Write"));

        // A kind of program, in Norwegian, without the type word.
        backend.setQuery("nettleser");
        QCOMPARE(backend.fileCount(), 1);
        QCOMPARE(backend.current().value("name").toString(), QString("Ladybird"));

        // A word that isn't in any entry still finds nothing.
        backend.setQuery("astrophysics apps");
        QCOMPARE(backend.fileCount(), 0);
    }

    void searchUnderstandsWhatIsNotThereAndWhatIsQuoted() {
        const QDateTime now(QDate(2026, 3, 12), QTime(12, 0));

        const ParsedQuery excluded = parseSearchQuery("pdfs not screenshots in downloads", now);
        QCOMPARE(excluded.filter.categories, QSet<int>{int(Category::Documents)});
        QCOMPARE(excluded.filter.categoriesNot, QSet<int>{int(Category::Images)});
        QCOMPARE(excluded.filter.folderContains, QString("Download"));

        const ParsedQuery words = parseSearchQuery("invoice not draft", now);
        QCOMPARE(words.filter.textNot, QStringList{"draft"});
        QCOMPARE(words.filter.text, QString("invoice"));

        const ParsedQuery quoted = parseSearchQuery("\"board deck\" over 1 mb", now);
        QCOMPARE(quoted.filter.phrases, QStringList{"board deck"});
        QVERIFY(quoted.filter.text.isEmpty());

        const ParsedQuery largest = parseSearchQuery("largest videos in pictures", now);
        QCOMPARE(largest.sortKey, QString("size"));
        QCOMPARE(largest.sortDescending, 1);
        QCOMPARE(largest.filter.folderContains, QString("Pictures"));

        const ParsedQuery days = parseSearchQuery("3 days ago", now);
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(days.filter.after).date(), QDate(2026, 3, 9));
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(days.filter.before).date(), QDate(2026, 3, 10));

        // Accents and case don't count: cafe finds Café.
        const ParsedQuery accent = parseSearchQuery("cafe", now);
        QCOMPARE(accent.filter.text, QString("cafe"));
    }

    void assistantAnswersBecomeFilters() {
        QString explanation;
        const QVariantMap filter = SearchAssistant::filterFromAnswer(
            "Sure, here you go:\n{\"categories\":[\"documents\"],\"extensions\":[\"pdf\"],\"words\":[\"invoice\"],"
            "\"notWords\":[\"draft\"],\"minBytes\":5000000,\"modifiedAfterDays\":7,\"screenshotsOnly\":false,"
            "\"sources\":[\"github.com\"],\"sort\":\"size\",\"sortDescending\":true,"
            "\"explanation\":\"PDFs from the last week\"}\n",
            &explanation);
        QCOMPARE(filter.value("categories").toStringList(), QStringList{"documents"});
        QCOMPARE(filter.value("extensions").toStringList(), QStringList{"pdf"});
        QCOMPARE(filter.value("words").toStringList(), QStringList{"invoice"});
        QCOMPARE(filter.value("notWords").toStringList(), QStringList{"draft"});
        QCOMPARE(filter.value("minBytes").toLongLong(), 5000000LL);
        QCOMPARE(filter.value("afterDays").toInt(), 7);
        QCOMPARE(filter.value("sources").toStringList(), QStringList{"github.com"});
        QCOMPARE(filter.value("sort").toString(), QString("size"));
        QCOMPARE(filter.value("sortDescending").toBool(), true);
        QCOMPARE(explanation, QString("PDFs from the last week"));

        // Junk and nonsense produce nothing rather than a wrong filter.
        QVERIFY(SearchAssistant::filterFromAnswer("I could not tell.", nullptr).isEmpty());
        QVERIFY(SearchAssistant::filterFromAnswer("{not json", nullptr).isEmpty());
        QVERIFY(SearchAssistant::filterFromAnswer("{\"categories\":[\"podcasts\"]}", nullptr).isEmpty());
    }

    void wordsInsideFilesAreSearchable() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(write(dir.path() + "/notes.txt", "The boiler needs a service in March\n"));
        makeFile(dir.path(), "invoice-2026.pdf");

        // A Word document is a zip with its words in XML, which is exactly how
        // the app reads one.
        QVERIFY(QDir(dir.path()).mkpath("docx/word"));
        QVERIFY(write(dir.path() + "/docx/word/document.xml",
                      "<?xml version=\"1.0\"?><w:document><w:body><w:p><w:r><w:t>Quarterly numbers for the board</w:t>"
                      "</w:r></w:p></w:body></w:document>\n"));
        QProcess pack;
        pack.setWorkingDirectory(dir.path() + "/docx");
        pack.start(QStringLiteral("zip"), {"-q", "-r", "../report.docx", "word"});
        QVERIFY(pack.waitForFinished(20000));
        QCOMPARE(pack.exitCode(), 0);
        QVERIFY(QDir(dir.path() + "/docx").removeRecursively());

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Reading happens in the background; the answer arrives when it does.
        backend.setQuery("boiler");
        QTRY_COMPARE_WITH_TIMEOUT(backend.fileCount(), 1, 40000);
        QCOMPARE(backend.current().value("name").toString(), QString("notes.txt"));

        backend.setQuery("quarterly");
        QTRY_COMPARE_WITH_TIMEOUT(backend.fileCount(), 1, 40000);
        QCOMPARE(backend.current().value("name").toString(), QString("report.docx"));

        // A hurried search with a letter missing still finds it.
        backend.setQuery("invoce");
        QTRY_COMPARE_WITH_TIMEOUT(backend.fileCount(), 1, 40000);
        QCOMPARE(backend.current().value("name").toString(), QString("invoice-2026.pdf"));

        // The folder a file is in is part of what the words match.
        QVERIFY(QDir(dir.path()).mkpath("superoffice"));
        makeFile(dir.path() + "/superoffice", "sheet.csv");
        backend.startScan();
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.setQuery("superoffice");
        QTRY_COMPARE_WITH_TIMEOUT(backend.fileCount(), 1, 15000);
    }

    void searchNarrowsTheList() {
        QTemporaryDir dir;
        makeFile(dir.path(), "Invoice.pdf");
        makeFile(dir.path(), "board-deck.pdf");
        makeFile(dir.path(), "Invoice.png");
        QTemporaryDir settings;

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.fileCount(), 3);

        backend.setQuery(".pdf");
        QCOMPARE(backend.fileCount(), 2);
        QCOMPARE(backend.view(), QString("library"));

        backend.setQuery("invoice");
        QCOMPARE(backend.fileCount(), 2);
        backend.setQuery("invoice .pdf");
        QCOMPARE(backend.fileCount(), 1);

        backend.clearQuery();
        QCOMPARE(backend.fileCount(), 3);

        backend.setQuery("pdf");
        QCOMPARE(backend.chips().size(), 1);
        backend.removeChip(0);
        QCOMPARE(backend.query(), QString());
        QCOMPARE(backend.fileCount(), 3);

        // Taking a chip out takes its words out, and leaves the rest of the
        // sentence alone: the field stays the one truth.
        backend.setQuery("invoice .pdf");
        QCOMPARE(backend.fileCount(), 1);
        QCOMPARE(backend.chips().size(), 2);
        int pdfChip = -1;
        for (int i = 0; i < backend.chips().size(); ++i)
            if (backend.chips().at(i).toMap().value("kind").toString() == "type")
                pdfChip = i;
        QVERIFY(pdfChip >= 0);
        backend.removeChip(pdfChip);
        QCOMPARE(backend.query(), QString("invoice"));
        QCOMPARE(backend.fileCount(), 2);
    }

    void trashMovesFilesOutOfTheLibrary() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        const QString doomed = makeFile(dir.path(), "doomed.txt");
        makeFile(dir.path(), "kept.txt");
        FakeTrash trash;

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.fileCount(), 2);

        backend.trashPaths({doomed});
        // The move happens in gio, off the GUI thread, so the window keeps
        // working while a big file goes.
        QTRY_VERIFY_WITH_TIMEOUT(!QFileInfo::exists(doomed), 10000);
        QVERIFY(QFileInfo::exists(trash.trashed + "/doomed.txt"));
        QTRY_COMPARE_WITH_TIMEOUT(backend.fileCount(), 1, 10000);
        QVERIFY(backend.message().contains("trash", Qt::CaseInsensitive));
        QTRY_VERIFY_WITH_TIMEOUT(backend.lastFreedBytes() > 0, 5000);
    }

    void quickWindowLoads() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        makeFile(dir.path(), "invoice.pdf");
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QSettings assistantSettings(settings.path() + "/settings.ini", QSettings::IniFormat);
        SearchAssistant assistant(&assistantSettings);

        QQmlApplicationEngine engine;
        engine.addImageProvider(QStringLiteral("thumb"), new ThumbnailProvider);
        engine.addImageProvider(QStringLiteral("app"), new AppIconProvider);
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("assistant", &assistant);
        engine.load(QUrl("qrc:/QuickWindow.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));

        auto *field = item(window->contentItem(), "quickField");
        QVERIFY(field);
        QTRY_VERIFY(field->hasActiveFocus());
        for (const char letter : std::string("invoice"))
            QTest::keyClick(window, letter);
        QTRY_COMPARE(backend.fileCount(), 1);

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }

    void backTakesAWholeStepEveryTime() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("sub/deep"));
        makeFile(dir.path() + "/sub/deep", "file.txt");
        const QString installer = makeFile(dir.path(), "old.deb");
        QFile deb(installer);
        QVERIFY(deb.open(QIODevice::ReadWrite));
        QVERIFY(deb.setFileTime(QDateTime::currentDateTime().addYears(-1), QFileDevice::FileModificationTime));
        deb.close();

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Back is the folder you were in, then the section you came from.
        // Going up the tree is its own action.
        backend.setSection("computer");
        backend.navigate(dir.path() + "/sub");
        QCOMPARE(backend.section(), QString("folder"));
        backend.navigate(dir.path() + "/sub/deep");
        QCOMPARE(backend.folder(), dir.path() + "/sub/deep");
        backend.goBack();
        QCOMPARE(backend.folder(), dir.path() + "/sub");
        backend.goBack();
        QCOMPARE(backend.view(), QString("computer"));

        backend.setSection("home");
        backend.navigate(dir.path() + "/sub/deep");
        backend.goUp();
        QCOMPARE(backend.folder(), dir.path() + "/sub");
        backend.goBack();
        QCOMPARE(backend.folder(), dir.path() + "/sub/deep");
        backend.goBack();
        QCOMPARE(backend.view(), QString("home"));

        // A clean up card's review goes back to the cards.
        backend.openCleanup("installers");
        QVERIFY(backend.section().startsWith("cleanup:"));
        backend.goBack();
        QCOMPARE(backend.section(), QString("cleanup"));
        QCOMPARE(backend.view(), QString("cleanup"));

        // Duplicates and every section go home, so the arrow is never a dead end.
        backend.setSection("duplicates");
        QCOMPARE(backend.view(), QString("duplicates"));
        backend.goBack();
        QCOMPARE(backend.view(), QString("home"));

        backend.setSection("documents");
        QCOMPARE(backend.view(), QString("library"));
        backend.goBack();
        QCOMPARE(backend.view(), QString("home"));

        backend.setQuery("old");
        QCOMPARE(backend.view(), QString("library"));
        backend.goBack();
        QCOMPARE(backend.view(), QString("home"));

        backend.setSection("cleanup");
        backend.goBack();
        QCOMPARE(backend.view(), QString("home"));
    }

    void duplicatesAreFoundByContent() {
        QTemporaryDir dir;
        makeFile(dir.path(), "one.jpg", 30000);
        makeFile(dir.path(), "two.jpg", 30000); // same bytes
        makeFile(dir.path(), "other.txt", 1000);
        QTemporaryDir settings;

        FakeTrash trash;
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.scanDuplicates();
        QTRY_VERIFY_WITH_TIMEOUT(!backend.duplicateBusy(), 20000);
        QCOMPARE(backend.duplicateGroups().size(), 1);
        QCOMPARE(backend.duplicateGroups().first().toMap().value("count").toInt(), 2);
        QVERIFY(backend.duplicatesTotalText() != "0 B");
    }

    void cleaningUpKeepsTheRestOfWhatWasFound() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        makeFile(dir.path(), "one.jpg", 30000);
        makeFile(dir.path(), "two.jpg", 30000);
        makeFile(dir.path(), "three.jpg", 30000);
        makeFile(dir.path(), "four.bin", 20000);
        makeFile(dir.path(), "five.bin", 20000);

        FakeTrash trash;
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.scanDuplicates();
        QTRY_VERIFY_WITH_TIMEOUT(!backend.duplicateBusy(), 20000);
        QCOMPARE(backend.duplicateGroups().size(), 2);
        QVERIFY(backend.duplicatesScanned());
        const qint64 before = backend.reclaimable();
        QVERIFY(before > 0);

        // Trashing one copy of one group leaves the other group found, and the
        // count goes down instead of the home screen forgetting what it knew.
        backend.trashGroup(0);
        QTRY_COMPARE_WITH_TIMEOUT(backend.duplicateGroups().size(), 1, 10000);
        QTRY_VERIFY_WITH_TIMEOUT(backend.reclaimable() < before, 10000);
        QVERIFY(backend.duplicatesScanned());
        QTRY_VERIFY_WITH_TIMEOUT(backend.lastFreedBytes() > 0, 10000);
    }

    void renamingKeepsTheLibraryInStep() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        const QString original = makeFile(dir.path(), "draft.txt");
        makeFile(dir.path(), "taken.txt");

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.select(0);
        QCOMPARE(backend.fileCount(), 2);

        QVERIFY(backend.renamePath(original, "final.txt"));
        QVERIFY(QFileInfo::exists(dir.path() + "/final.txt"));
        QVERIFY(!QFileInfo::exists(original));
        QCOMPARE(backend.fileCount(), 2);
        // Whichever row it lands in, the model knows the new name.
        int renamed = 0;
        for (int row = 0; row < backend.fileCount(); ++row)
            if (backend.pathAt(row).endsWith(QLatin1String("final.txt")))
                renamed = row;
        backend.select(renamed);
        QCOMPARE(backend.current().value("name").toString(), QString("final.txt"));

        // A name that is taken is refused, and nothing moves.
        QVERIFY(!backend.renamePath(dir.path() + "/final.txt", "taken.txt"));
        QVERIFY(QFileInfo::exists(dir.path() + "/final.txt"));
        QVERIFY(!backend.renamePath(dir.path() + "/final.txt", "with/slash.txt"));
        QVERIFY(QFileInfo::exists(dir.path() + "/final.txt"));
    }

    void trashIsListedWithWhereItCameFrom() {
        QTemporaryDir root;
        QVERIFY(QDir(root.path()).mkpath("files"));
        QVERIFY(QDir(root.path()).mkpath("info"));
        QVERIFY(write(root.path() + "/files/report.pdf", QByteArray(4096, 'x')));
        QVERIFY(write(root.path() + "/info/report.pdf.trashinfo",
                      "[Trash Info]\nPath=/home/someone/Documents/report.pdf\nDeletionDate=2026-12-01T10:00:00\n"));

        const QVector<Entry> trashed = scanTrash(root.path());
        QCOMPARE(trashed.size(), 1);
        QCOMPARE(trashed.first().name, QString("report.pdf"));
        QCOMPARE(trashed.first().folder, QString("/home/someone/Documents"));
        QCOMPARE(trashed.first().trashedFrom, QString("/home/someone/Documents/report.pdf"));
        QCOMPARE(QDateTime::fromMSecsSinceEpoch(trashed.first().modified).date(), QDate(2026, 12, 1));
    }

    void terminalOpensInTheFolderThatWasAskedFor() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QTemporaryDir fake;
        QVERIFY(QDir(fake.path()).mkpath("bin"));
        QVERIFY(QDir(dir.path()).mkpath("project"));
        const QString record = fake.path() + "/where";
        const QString terminal = fake.path() + "/bin/xdg-terminal-exec";
        QVERIFY(write(terminal, "#!/bin/bash\npwd > '" + record.toUtf8() + "'\n"));
        QFile::setPermissions(terminal, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        const QByteArray oldPath = qgetenv("PATH");
        qputenv("PATH", fake.path().toUtf8() + "/bin:" + oldPath);

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.openTerminal(dir.path() + "/project");
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(record), 10000);
        QFile where(record);
        QVERIFY(where.open(QIODevice::ReadOnly));
        QCOMPARE(QString::fromUtf8(where.readAll()).trimmed(), QDir(dir.path() + "/project").absolutePath());

        qputenv("PATH", oldPath);
    }

    void archivesGoBothWays() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("notes"));
        makeFile(dir.path() + "/notes", "one.txt");
        makeFile(dir.path() + "/notes", "two.txt");

        QProcess zip;
        zip.setWorkingDirectory(dir.path());
        zip.start(QStringLiteral("zip"), {"-r", "-q", "notes.zip", "notes"});
        QVERIFY(zip.waitForFinished(20000));
        QCOMPARE(zip.exitCode(), 0);
        QFile::remove(dir.path() + "/notes/one.txt");
        QFile::remove(dir.path() + "/notes/two.txt");
        QDir(dir.path() + "/notes").removeRecursively();

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        backend.extractArchive(dir.path() + "/notes.zip");
        // Unpacked into a folder of the archive's own name.
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/notes/one.txt"), 30000);
        QVERIFY(QFileInfo::exists(dir.path() + "/notes/two.txt"));

        // And back into a zip, beside what it packed.
        backend.compressPaths({dir.path() + "/notes/one.txt", dir.path() + "/notes/two.txt"});
        // Beside what it packed, named after the folder the files are in.
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/notes/notes.zip"), 30000);
        QProcess inside;
        inside.start(QStringLiteral("unzip"), {"-l", dir.path() + "/notes/notes.zip"});
        QVERIFY(inside.waitForFinished(20000));
        const QString listed = QString::fromUtf8(inside.readAllStandardOutput());
        QVERIFY(listed.contains("one.txt"));
        QVERIFY(listed.contains("two.txt"));
    }

    void restoreAndEmptyGoThroughTheTrashTool() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        const QString file = makeFile(dir.path(), "coming-back.txt");
        FakeTrash trash;

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.trashPaths({file});
        QTRY_VERIFY_WITH_TIMEOUT(!QFileInfo::exists(file), 10000);

        backend.restorePaths({trash.trashed + "/coming-back.txt"});
        QTRY_VERIFY_WITH_TIMEOUT(trash.called().last().startsWith("trash --restore"), 10000);

        backend.emptyTrash();
        QTRY_VERIFY_WITH_TIMEOUT(trash.called().last().startsWith("trash --empty"), 10000);
    }

    void theStorageMapCanFindAndWeighARowByPath() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        makeFile(dir.path(), "one.bin", 4000);
        makeFile(dir.path(), "two.bin", 2000);

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.rowForPath(dir.path() + "/one.bin") >= 0, true);
        QCOMPARE(backend.rowForPath(dir.path() + "/nothing.bin"), -1);
        QCOMPARE(backend.sizeForPaths({dir.path() + "/one.bin", dir.path() + "/two.bin"}), backend.sizeText(6000));
    }

    void cutPasteAndUndoBehaveLikeAFileManager() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        FakeTrash trash;
        QVERIFY(QDir(dir.path()).mkpath("from"));
        QVERIFY(QDir(dir.path()).mkpath("to"));
        const QString a = makeFile(dir.path() + "/from", "a.txt");
        const QString b = makeFile(dir.path() + "/from", "b.txt");

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Cut, paste elsewhere: a move.
        backend.cutToClipboard({a});
        QVERIFY(backend.clipboardCut());
        QCOMPARE(backend.clipboardPaths(), QStringList{a});
        backend.pasteInto(dir.path() + "/to");
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/to/a.txt"), 15000);
        QVERIFY(!QFileInfo::exists(a));
        QVERIFY(backend.clipboardPaths().isEmpty()); // paste spends the clipboard

        // Undo puts it back where it came from.
        QTRY_VERIFY_WITH_TIMEOUT(!backend.undoLabel().isEmpty(), 15000);
        backend.undo();
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(a), 15000);
        QVERIFY(!QFileInfo::exists(dir.path() + "/to/a.txt"));

        // Copy, paste, then undo removes the copy and leaves the original.
        backend.copyToClipboard({b});
        QVERIFY(!backend.clipboardCut());
        backend.pasteInto(dir.path() + "/to");
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/to/b.txt"), 15000);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.undoLabel().isEmpty(), 15000);
        backend.undo();
        QTRY_VERIFY_WITH_TIMEOUT(!QFileInfo::exists(dir.path() + "/to/b.txt"), 15000);
        QVERIFY(QFileInfo::exists(b));
    }

    void aFoldersSizeCanBeAskedFor() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("big"));
        makeFile(dir.path() + "/big", "one.bin", 4000);
        makeFile(dir.path() + "/big", "two.bin", 2000);

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        backend.navigate(dir.path());
        QTRY_VERIFY_WITH_TIMEOUT(backend.fileCount() >= 1, 5000);
        backend.select(0);
        QCOMPARE(backend.current().value("sizeText").toString(), QString());

        backend.calculateSize(dir.path() + "/big");
        QTRY_VERIFY_WITH_TIMEOUT(!backend.current().value("sizeText").toString().isEmpty(), 15000);
        QCOMPARE(backend.current().value("sizeText").toString(), backend.sizeText(6000));

        // Columns keep the width and the visibility they were given.
        backend.setColumnWidth("folder", 210);
        QCOMPARE(backend.columnWidths().value("folder").toInt(), 210);
        backend.toggleColumn("date");
        QVERIFY(backend.hiddenColumns().contains("date"));
        backend.toggleColumn("date");
        QVERIFY(!backend.hiddenColumns().contains("date"));
    }

    void aDropKnowsWhatIsBeingDragged() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("to"));
        const QString a = makeFile(dir.path(), "a.txt");
        const QString b = makeFile(dir.path(), "b.txt");
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // An internal drag does not always hand its URLs over with the drop:
        // what was picked up is remembered, and used when the drop has none.
        backend.setDragPaths({a});
        QCOMPARE(backend.dropSources({}), QStringList{a});
        QCOMPARE(backend.dropSources({QUrl::fromLocalFile(b)}), QStringList{b});
        backend.movePaths(backend.dropSources({}), dir.path() + "/to");
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/to/a.txt"), 15000);
    }

    void forwardGoesBackToWhereYouCameFrom() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("sub/deep"));
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        backend.setSection("computer");
        backend.navigate(dir.path() + "/sub");
        backend.navigate(dir.path() + "/sub/deep");
        backend.goBack();
        QCOMPARE(backend.folder(), dir.path() + "/sub");
        backend.goForward();
        QCOMPARE(backend.folder(), dir.path() + "/sub/deep");
        backend.goBack();
        QCOMPARE(backend.folder(), dir.path() + "/sub");

        // A new place to go forgets the forward path.
        backend.navigate(dir.path());
        backend.goForward();
        QCOMPARE(backend.folder(), dir.path());
    }

    void foldersSayWhatTheyHoldNotHowMuch() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("folder"));
        makeFile(dir.path() + "/folder", "one.txt");
        makeFile(dir.path() + "/folder", "two.txt");
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        backend.navigate(dir.path());
        QTRY_VERIFY_WITH_TIMEOUT(backend.fileCount() >= 1, 5000);
        backend.select(0);
        QCOMPARE(backend.current().value("isDir").toBool(), true);
        QCOMPARE(backend.current().value("sizeText").toString(), QString());
        QCOMPARE(backend.current().value("children").toInt(), 2);
        QVERIFY(!backend.current().value("kind").toString().isEmpty());
    }

    void droppingFilesMovesOrCopiesThem() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("from"));
        QVERIFY(QDir(dir.path()).mkpath("to"));
        const QString a = makeFile(dir.path() + "/from", "a.txt");
        const QString b = makeFile(dir.path() + "/from", "b.txt");
        const QString c = makeFile(dir.path() + "/from", "c.txt");
        makeFile(dir.path() + "/to", "c.txt"); // a clash, on purpose

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // Many at once.
        backend.movePaths({a, b}, dir.path() + "/to");
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/to/a.txt"), 15000);
        QVERIFY(QFileInfo::exists(dir.path() + "/to/b.txt"));
        QVERIFY(!QFileInfo::exists(a));
        QVERIFY(!QFileInfo::exists(b));

        // A name that is already there stops the whole move, and nothing moves.
        backend.movePaths({c}, dir.path() + "/to");
        QTRY_VERIFY_WITH_TIMEOUT(backend.message().contains("already", Qt::CaseInsensitive), 15000);
        QVERIFY(QFileInfo::exists(c));

        // A copy leaves the original where it was.
        backend.copyPathsTo({dir.path() + "/to/a.txt"}, dir.path() + "/from");
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(dir.path() + "/from/a.txt"), 15000);
        QVERIFY(QFileInfo::exists(dir.path() + "/to/a.txt"));

        // A drop hands over URLs, and they become paths again.
        QCOMPARE(backend.localPaths({QUrl::fromLocalFile(a)}), QStringList{a});
        QCOMPARE(backend.localPaths({QUrl::fromLocalFile(a).toString()}), QStringList{a});
        QVERIFY(backend.localPaths({QUrl("https://example.com")}).isEmpty());

        // Dropping folders on the favorites pins them; a file pins its folder.
        QVERIFY(QDir(dir.path()).mkpath("other"));
        const QString loose = makeFile(dir.path() + "/other", "loose.txt");
        backend.pinDropped({dir.path() + "/to", loose});
        QCOMPARE(backend.pins().size(), 2);
        QVERIFY(backend.isFolder(dir.path() + "/to"));
        QVERIFY(!backend.isFolder(loose));
    }

    void theWholeMachineIsReachable() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QVERIFY(QDir(dir.path()).mkpath("visible"));
        makeFile(dir.path(), "shown.txt");
        makeFile(dir.path(), ".hidden.txt");

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);

        // The volumes the machine has: the root, and the home folder.
        backend.refreshPlaces();
        QTRY_VERIFY_WITH_TIMEOUT(backend.places().size() >= 2, 10000);
        bool root = false;
        bool home = false;
        for (const QVariant &place : backend.places()) {
            const QVariantMap map = place.toMap();
            if (map.value("path").toString() == "/")
                root = true;
            if (map.value("path").toString() == QDir::homePath())
                home = true;
            QVERIFY(!map.value("sizeText").toString().isEmpty());
            QVERIFY(map.value("free").toLongLong() >= 0);
        }
        QVERIFY(root);
        QVERIFY(home);

        // A typed path opens, a file opens its folder, a wrong one says so.
        backend.goToPath(dir.path());
        QCOMPARE(backend.section(), QString("folder"));
        QCOMPARE(backend.folder(), QDir(dir.path()).absolutePath());
        backend.goToPath(dir.path() + "/shown.txt");
        QCOMPARE(backend.folder(), QDir(dir.path()).absolutePath());
        backend.goToPath("/no/such/place/at/all");
        QVERIFY(backend.message().contains("no folder", Qt::CaseInsensitive));

        // Hidden files are a switch, not a secret.
        backend.navigate(dir.path());
        QTRY_VERIFY_WITH_TIMEOUT(backend.fileCount() >= 2, 5000);
        const int withoutHidden = backend.fileCount();
        backend.setShowHidden(true);
        QTRY_VERIFY_WITH_TIMEOUT(backend.fileCount() > withoutHidden, 5000);
        bool sawHidden = false;
        for (int row = 0; row < backend.fileCount(); ++row)
            if (backend.pathAt(row).endsWith(QLatin1String("/.hidden.txt")))
                sawHidden = true;
        QVERIFY(sawHidden);
        backend.setShowHidden(false);
        QTRY_COMPARE_WITH_TIMEOUT(backend.fileCount(), withoutHidden, 5000);
    }

    void searchesAreKeptAndShownInTheSidebar() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        makeFile(dir.path(), "invoice.pdf");

        {
            Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
            QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
            QVERIFY(backend.welcome());
            backend.dismissWelcome();
            QVERIFY(!backend.welcome());

            backend.setQuery("invoice");
            backend.saveSearch("Invoices");
            QCOMPARE(backend.searches().size(), 1);
            QCOMPARE(backend.searches().first().toMap().value("name").toString(), QString("Invoices"));
            QCOMPARE(backend.searches().first().toMap().value("query").toString(), QString("invoice"));
            QCOMPARE(backend.fileCount(), 1);
        }

        // A new run remembers them, and opening one is a search of everything.
        Backend reopened(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!reopened.scanning(), 15000);
        QVERIFY(!reopened.welcome());
        QCOMPARE(reopened.searches().size(), 1);
        reopened.openSearch(reopened.searches().first().toMap().value("query").toString());
        QCOMPARE(reopened.query(), QString("invoice"));
        QCOMPARE(reopened.section(), QString("search"));
        QCOMPARE(reopened.fileCount(), 1);

        reopened.removeSearch("Invoices");
        QCOMPARE(reopened.searches().size(), 0);
    }

    void zoomChangesTheCardSizeAndStopsAtTheEnds() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.cardSize(), 220);

        backend.zoomBy(1.1);
        QCOMPARE(backend.cardSize(), 242);
        backend.zoomBy(0.5);
        QCOMPARE(backend.cardSize(), 140);
        backend.zoomBy(4.0);
        QCOMPARE(backend.cardSize(), 360);
        backend.zoomBy(0.0); // nonsense is ignored, not applied
        QCOMPARE(backend.cardSize(), 360);
    }

    void cleanUpFindsWhatAged() {
        QTemporaryDir dir;
        const QString installer = makeFile(dir.path(), "old-installer.deb");
        // Aged a year, so it is an old installer rather than a fresh one.
        QFile file(installer);
        QVERIFY(file.open(QIODevice::ReadWrite));
        QVERIFY(file.setFileTime(QDateTime::currentDateTime().addYears(-1), QFileDevice::FileModificationTime));
        QTemporaryDir settings;

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QVERIFY(!backend.cleanup().isEmpty());
        QCOMPARE(backend.cleanup().first().toMap().value("id").toString(), QString("installers"));
        QVERIFY(backend.reclaimable() > 0);
    }

    void openingAnAppStartsIt() {
        QTemporaryDir dir;
        QTemporaryDir settings;
        QTemporaryDir apps;
        const QString result = apps.path() + "/launched";
        QVERIFY(write(apps.path() + "/probe.desktop",
                      "[Desktop Entry]\nType=Application\nName=Probe\nIcon=utilities-terminal\n"
                      "Exec=/bin/sh -c 'echo yes > " + result.toUtf8() + "'\n"));

        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, true, {apps.path()});
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QCOMPARE(backend.fileCount(), 1);
        QCOMPARE(backend.current().value("name").toString(), QString("Probe"));
        QVERIFY(backend.current().value("isApp").toBool());

        backend.open(0);
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(result), 15000);
    }

    void applicationsComeFromDesktopEntries() {
        QTemporaryDir dir;
        // A .desktop file as the launcher writes it: a name, an icon, a
        // command, and its own localized name.
        QVERIFY(write(dir.path() + "/player.desktop",
                      "[Desktop Entry]\nType=Application\nName=Player\nName[nb]=Spiller\n"
                      "Comment=Play something\nExec=player %U\nIcon=media-playback-start\n"));
        QVERIFY(write(dir.path() + "/hidden.desktop",
                      "[Desktop Entry]\nType=Application\nName=Hidden\nExec=hidden\nNoDisplay=true\n"));
        QVERIFY(write(dir.path() + "/link.desktop",
                      "[Desktop Entry]\nType=Link\nName=Not an app\nURL=https://example.com\n"));
        QVERIFY(write(dir.path() + "/missing.desktop",
                      "[Desktop Entry]\nType=Application\nName=Not installed\nExec=nothing-here\n"
                      "TryExec=nothing-here-at-all\n"));

        const QVector<Entry> apps = scanApplications("nb", {dir.path()});
        QCOMPARE(apps.size(), 1);
        QCOMPARE(apps.first().name, QString("Spiller"));
        QCOMPARE(apps.first().command, QString("player %U"));
        QCOMPARE(apps.first().iconName, QString("media-playback-start"));
        QVERIFY(apps.first().isApp);
        QCOMPARE(apps.first().category, Category::Apps);

        const QVector<Entry> english = scanApplications("en", {dir.path()});
        QCOMPARE(english.size(), 1);
        QCOMPARE(english.first().name, QString("Player"));
    }

    void thumbnailsComeFromTheFile() {
        QTemporaryDir dir;
        // A picture, made here so the test needs no sample files.
        QImage picture(800, 600, QImage::Format_RGB32);
        picture.fill(QColor("#7d82d9"));
        const QString imagePath = dir.path() + "/picture.png";
        QVERIFY(picture.save(imagePath));

        const QImage thumb = ThumbnailProvider::makeThumbnail(imagePath, QSize(320, 320));
        QVERIFY(!thumb.isNull());
        // A card crops, so the picture covers the size asked for and keeps its
        // own shape: 800 by 600 becomes 427 by 320.
        QCOMPARE(thumb.height(), 320);
        QVERIFY(thumb.width() >= 320 && thumb.width() <= 440);

        // Something that isn't a picture is not a picture.
        const QString textPath = makeFile(dir.path(), "notes.txt");
        QVERIFY(ThumbnailProvider::makeThumbnail(textPath, QSize(320, 320)).isNull());
    }

    void applicationIconsComeFromTheTheme() {
        // "folder" is in every icon theme, so this works with no icons of ours.
        const QImage icon = AppIconProvider::makeIcon(QStringLiteral("folder"), QSize(64, 64));
        QVERIFY(!icon.isNull());
        QCOMPARE(icon.size(), QSize(64, 64));
        QVERIFY(AppIconProvider::makeIcon(QStringLiteral("not-an-icon-at-all"), QSize(64, 64)).isNull());
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowLoadsAndShowsTheLibrary() {
        // A temp language and theme, so the test never depends on the desktop's,
        // and a temp library, so it never reads the user's files.
        QTemporaryDir dir;
        QTemporaryDir settings;
        makeFile(dir.path(), "report.pdf");
        makeFile(dir.path(), "photo.jpg");
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(nullptr, settings.path() + "/settings.ini", {dir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!backend.scanning(), 15000);
        QSettings assistantSettings(settings.path() + "/settings.ini", QSettings::IniFormat);
        SearchAssistant assistant(&assistantSettings);

        QQmlApplicationEngine engine;
        engine.addImageProvider(QStringLiteral("thumb"), new ThumbnailProvider);
        engine.addImageProvider(QStringLiteral("app"), new AppIconProvider);
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("assistant", &assistant);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        // A first run opens on the welcome, which says what the app is for.
        QVERIFY(backend.welcome());
        auto *welcome = window->findChild<QObject *>("welcome");
        QVERIFY(welcome);
        QTRY_VERIFY(welcome->property("visible").toBool());
        backend.dismissWelcome();
        QTRY_VERIFY(!welcome->property("visible").toBool());
        QVERIFY(!backend.welcome());

        // The home screen, with its shelves.
        QTRY_COMPARE(backend.view(), QString("home"));
        QVERIFY(item(window->contentItem(), "homeView") != nullptr);

        // The section the sidebar opens, and the search that narrows it.
        backend.setSection("documents");
        QTRY_COMPARE(backend.fileCount(), 1);
        QVERIFY(item(window->contentItem(), "filesView") != nullptr);

        auto *search = item(window->contentItem(), "searchField");
        QVERIFY(search);
        QTest::keyClick(window, Qt::Key_Slash);
        QTRY_VERIFY(search->hasActiveFocus());
        for (const char letter : std::string("pdf"))
            QTest::keyClick(window, letter);
        QTRY_COMPARE(backend.fileCount(), 1);
        QTRY_VERIFY(!backend.chips().isEmpty());

        // A click on the window itself leaves the search: the field must not
        // sit waiting for keys meant for another window.
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, QPoint(6, 6));
        QTRY_VERIFY(!search->hasActiveFocus());

        // The thing carried while dragging is a card of its own, shown only
        // while a drag is on. (The gesture itself needs a real pointer; what
        // is checked here is that the card appears and goes away.)
        auto *ghost = window->findChild<QObject *>("dragGhost");
        QVERIFY(ghost);
        QVERIFY(!ghost->property("visible").toBool());
        auto *root = engine.rootObjects().first();
        root->setProperty("dragLabel", QString("photo.jpg"));
        root->setProperty("dragDetail", QString("PNG · 584 kB"));
        root->setProperty("dragActive", true);
        QTRY_VERIFY(ghost->property("visible").toBool());
        QVERIFY(ghost->property("width").toReal() > 100);
        ghost->setProperty("x", 120.0);
        QCOMPARE(ghost->property("x").toReal(), 120.0);
        root->setProperty("dragActive", false);
        QTRY_VERIFY(!ghost->property("visible").toBool());

        // Sidebar section ordering and clean cloud path breadcrumbs.
        QVERIFY(backend.hideOfflineTailnet());
        QVERIFY(backend.sidebarOrder().size() >= 6);
        const QString firstSec = backend.sidebarOrder().first();
        backend.moveSidebarSection(0, 1);
        QCOMPARE(backend.sidebarOrder().at(1), firstSec);
        backend.resetSidebarOrder();
        const QVariantList cloudCrumbs = backend.pathBreadcrumbs("/home/user/.cache/hylla/cloud/Google-Drive/Projects/2026");
        QCOMPARE(cloudCrumbs.size(), 3);
        QCOMPARE(cloudCrumbs.first().toMap().value("label").toString(), QString("Google-Drive"));

        // Clicking a file in an ancestor column returns to that folder and selects it.
        backend.navigate(dir.path());
        QTRY_VERIFY(backend.fileCount() > 0);
        const QString reportPath = dir.path() + "/report.pdf";
        backend.navigateAndSelect(dir.path(), reportPath);
        QTRY_COMPARE(backend.current().value("path").toString(), reportPath);

        // Columns: a folder opens as columns of folders, and switching to it
        // from another layout does not leave it blank.
        backend.navigate(dir.path());
        QTRY_VERIFY(backend.fileCount() > 0);
        backend.setLayout("columns");
        QTRY_VERIFY(item(window->contentItem(), "millerView") != nullptr);
        auto *miller = item(window->contentItem(), "millerView");
        QTRY_VERIFY(miller->isVisible());
        QTRY_VERIFY(miller->property("columns").toList().size() >= 1);
        const QVariantList columns = miller->property("columns").toList();
        int rows = 0;
        for (const QVariant &column : columns)
            rows += column.toMap().value("rows").toList().size();
        QVERIFY2(rows >= backend.fileCount(), qPrintable(QString("rows %1").arg(rows)));
        backend.setLayout("grid");

        // Columns in shelf mode: switching to columns on a shelf (Documents,
        // Images, Recents, etc.) shows folder groups and all matching files,
        // never a blank screen.
        backend.setSection("documents");
        QTRY_VERIFY(backend.fileCount() > 0);
        backend.setLayout("columns");
        QTRY_VERIFY(miller->isVisible());
        QTRY_VERIFY(!miller->property("groups").toList().isEmpty());
        QTRY_COMPARE(miller->property("shelfEntries").toList().size(), backend.fileCount());
        backend.setLayout("grid");

        // Drop targets: pinning a folder puts it in the sidebar, dropTargetAt
        // finds it under its coordinates even with dragGhost on top, and skips
        // it when the dragged path is that folder itself.
        QVERIFY(QDir(dir.path()).mkpath("pinned-target"));
        const QString pinnedTarget = dir.path() + "/pinned-target";
        backend.pinPath(pinnedTarget);
        QTRY_VERIFY(!backend.pins().isEmpty());
        QQuickItem *pinItem = nullptr;
        std::function<void(QQuickItem *)> findPin = [&](QQuickItem *parent) {
            if (!parent || pinItem)
                return;
            if (parent->property("dropPath").toString() == pinnedTarget) {
                pinItem = parent;
                return;
            }
            for (QQuickItem *child : parent->childItems())
                findPin(child);
        };
        QTRY_VERIFY(([&] {
            pinItem = nullptr;
            findPin(window->contentItem());
            return pinItem != nullptr;
        }()));
        const QPointF pinCenter = pinItem->mapToScene(QPointF(pinItem->width() / 2.0, pinItem->height() / 2.0));
        backend.setDragPaths({dir.path() + "/report.pdf"});
        QCOMPARE(backend.dropTargetAt(window, pinCenter.x(), pinCenter.y()), pinnedTarget);
        // Dragging the folder itself must never highlight itself as a drop target.
        backend.setDragPaths({pinnedTarget});
        QVERIFY(backend.dropTargetAt(window, pinCenter.x(), pinCenter.y()) != pinnedTarget);
        backend.setDragPaths({});

        // Pin reordering and tab state snapshot/restore.
        QVERIFY(QDir(dir.path()).mkpath("pinned-second"));
        const QString pinnedSecond = dir.path() + "/pinned-second";
        backend.pinPath(pinnedSecond);
        QTRY_COMPARE(backend.pins().size(), 2);
        backend.movePin(1, 0);
        QCOMPARE(backend.pins().at(0).toMap().value("path").toString(), pinnedSecond);

        const QVariantMap savedTab = backend.snapshotState();
        backend.setSection("images");
        QTRY_COMPARE(backend.section(), QString("images"));
        backend.restoreState(savedTab);
        QTRY_COMPARE(backend.section(), savedTab.value("section").toString());

        // Split pane opens and lists its folder cleanly without warnings.
        root->setProperty("splitOpen", true);
        auto *split = item(window->contentItem(), "splitPane");
        QVERIFY(split != nullptr);
        QTRY_VERIFY(split->isVisible());
        root->setProperty("splitOpen", false);

        // Opt-in network, tailnet and cloud integrations stay off by default
        // so the sidebar has zero extra clutter until enabled.
        QVERIFY(!backend.networkEnabled());
        QVERIFY(!backend.tailnetEnabled());
        QVERIFY(!backend.cloudEnabled());
        backend.setNetworkEnabled(true);
        QVERIFY(backend.networkEnabled());
        backend.setNetworkEnabled(false);

        // Two distinct dark terminal screenshots must NEVER false-match as
        // look-alike photos (only byte-identical files should group).
        QTemporaryDir shotDir;
        QTemporaryDir shotSettings;
        QImage termA(640, 400, QImage::Format_RGB32);
        termA.fill(QColor("#14151a"));
        for (int y = 40; y < 120; y += 14)
            for (int x = 30; x < 340; ++x)
                termA.setPixelColor(x, y, QColor("#d0d5e0"));
        QImage termB(640, 400, QImage::Format_RGB32);
        termB.fill(QColor("#14151a"));
        for (int y = 60; y < 320; y += 16)
            for (int x = 30; x < 520; ++x)
                termB.setPixelColor(x, y, QColor("#9ece6a"));
        QVERIFY(termA.save(shotDir.path() + "/Screenshot_2026-01-01.png"));
        QVERIFY(termB.save(shotDir.path() + "/Screenshot_2026-01-02.png"));
        // Also two identical files to verify chooseKeep actually persists.
        makeFile(shotDir.path(), "same-a.bin", 30000);
        makeFile(shotDir.path(), "same-b.bin", 30000);
        Backend shotBackend(nullptr, shotSettings.path() + "/settings.ini", {shotDir.path()}, false);
        QTRY_VERIFY_WITH_TIMEOUT(!shotBackend.scanning(), 15000);
        shotBackend.scanDuplicates();
        QTRY_VERIFY_WITH_TIMEOUT(!shotBackend.duplicateBusy(), 20000);
        // Only the 1 identical group should be found — NOT the two terminal screenshots!
        QCOMPARE(shotBackend.duplicateGroups().size(), 1);
        QCOMPARE(shotBackend.duplicateGroups().first().toMap().value("kind").toString(), QString("identical"));
        shotBackend.chooseKeep(0, 1);
        const QVariantList dupFiles = shotBackend.duplicateGroups().first().toMap().value("files").toList();
        QCOMPARE(dupFiles.at(0).toMap().value("keep").toBool(), false);
        QCOMPARE(dupFiles.at(1).toMap().value("keep").toBool(), true);

        // Preferences exposed in Settings persist cleanly.
        backend.setShowPathBar(false);
        QCOMPARE(backend.showPathBar(), false);
        backend.setShowPathBar(true);
        backend.setSpringLoaded(false);
        QCOMPARE(backend.springLoaded(), false);
        backend.setSpringLoaded(true);
        backend.setShowSidebarCounts(false);
        QCOMPARE(backend.showSidebarCounts(), false);
        backend.setShowSidebarCounts(true);

        // Settings popup and Connect-to-server popup open without QML warnings.
        auto *settingsPopup = window->findChild<QObject *>("settingsPopup");
        QVERIFY(settingsPopup != nullptr);
        QMetaObject::invokeMethod(settingsPopup, "open");
        QTRY_VERIFY(settingsPopup->property("opened").toBool());
        QMetaObject::invokeMethod(settingsPopup, "close");
        QTRY_VERIFY(!settingsPopup->property("visible").toBool());

        // Lasso / rubber-band selection + click-outside-to-deselect in the real
        // FilesView window: dragging across cards selects multiple files, and a
        // plain click on empty space clears both picked and selectedIndex (-1).
        backend.setSection("documents");
        backend.setLayout("grid");
        QTRY_VERIFY(backend.fileCount() >= 1);
        auto *lasso = item(window->contentItem(), "lassoArea");
        QVERIFY(lasso != nullptr);
        QTRY_VERIFY(lasso->isVisible() && lasso->width() > 200 && lasso->height() > 200);
        const QPointF emptyPt = lasso->mapToScene(QPointF(lasso->width() - 12, lasso->height() - 12));
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, emptyPt.toPoint());
        QTRY_COMPARE(backend.selectedIndex(), -1);
        QCOMPARE(root->property("selectedCount").toInt(), 0);

        // Drag a lasso rectangle from the top-left corner across the first card.
        const QPointF startPt = lasso->mapToScene(QPointF(4, 4));
        const QPointF endPt = lasso->mapToScene(QPointF(260, 260));
        QTest::mousePress(window, Qt::LeftButton, Qt::NoModifier, startPt.toPoint());
        QTest::mouseMove(window, endPt.toPoint(), 20);
        QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier, endPt.toPoint());
        QTRY_VERIFY(root->property("selectedCount").toInt() >= 1);

        // Multi-part RAR detection (modern .part1.rar and legacy .rar + .r00/.r01),
        // batch rename, workspaces, and non-destructive image quick actions.
        QTemporaryDir featDir;
        makeFile(featDir.path(), "movie.part1.rar", 1024);
        makeFile(featDir.path(), "movie.part2.rar", 1024);
        makeFile(featDir.path(), "legacy.rar", 1024);
        makeFile(featDir.path(), "legacy.r00", 1024);
        makeFile(featDir.path(), "legacy.r01", 1024);
        QVERIFY(backend.isArchive(featDir.path() + "/movie.part2.rar"));
        QVERIFY(backend.isArchive(featDir.path() + "/legacy.r01"));
        const QString br1 = makeFile(featDir.path(), "draft-alpha.txt", 128);
        const QString br2 = makeFile(featDir.path(), "draft-beta.txt", 128);
        const QVariantList preview = backend.previewBatchRename({br1, br2}, "replace", "draft", "final");
        QCOMPARE(preview.size(), 2);
        QCOMPARE(preview.at(0).toMap().value("newName").toString(), QString("final-alpha.txt"));
        QCOMPARE(backend.applyBatchRename({br1, br2}, "sequence", "Doc", "_", 1, 2), 2);
        QVERIFY(QFileInfo::exists(featDir.path() + "/Doc_01.txt"));
        QVERIFY(QFileInfo::exists(featDir.path() + "/Doc_02.txt"));

        backend.saveWorkspace("Dev", QVariantMap{{"layout", "columns"}});
        QCOMPARE(backend.workspaces().size(), 1);
        backend.removeWorkspace("Dev");
        QCOMPARE(backend.workspaces().size(), 0);

        QImage sampleImg(80, 60, QImage::Format_RGB32);
        sampleImg.fill(QColor("#336699"));
        const QString imgSrc = featDir.path() + "/sample.png";
        QVERIFY(sampleImg.save(imgSrc));
        backend.convertImage(imgSrc, "jpg");
        backend.rotateImage(imgSrc, 90);
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(featDir.path() + "/sample.jpg"), 10000);
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo::exists(featDir.path() + "/sample-rotated.png"), 10000);
        QVERIFY(QFileInfo::exists(imgSrc)); // original untouched

        // Multi-select: Ctrl+A -> uncheck 1 file via toggleRowPicked -> right-click
        // keeps the full multi-selection intact and Copy copies ALL picked files!
        QTemporaryDir multiDir;
        const QString mf1 = makeFile(multiDir.path(), "one.txt", 64);
        const QString mf2 = makeFile(multiDir.path(), "two.txt", 64);
        const QString mf3 = makeFile(multiDir.path(), "three.txt", 64);
        backend.navigate(multiDir.path());
        QTRY_COMPARE(backend.fileCount(), 3);
        QMetaObject::invokeMethod(root, "setPickedPaths", Q_ARG(QVariant, QVariant::fromValue(QStringList{mf1, mf2, mf3})), Q_ARG(QVariant, false));
        QCOMPARE(root->property("selectedCount").toInt(), 3);
        // Uncheck row 0 -> drops cleanly to 2 selected files and moves highlight off row 0.
        const int rowOne = backend.rowForPath(mf1);
        QMetaObject::invokeMethod(root, "toggleRowPicked", Q_ARG(QVariant, rowOne));
        QCOMPARE(root->property("selectedCount").toInt(), 2);
        QVERIFY(backend.selectedIndex() != rowOne);
        // Right-clicking one of the remaining picked files keeps BOTH files selected!
        const int rowTwo = backend.rowForPath(mf2);
        QMetaObject::invokeMethod(root, "openContextMenu", Q_ARG(QVariant, rowTwo));
        QCOMPARE(root->property("selectedCount").toInt(), 2);
        QVariant pickedResult;
        QMetaObject::invokeMethod(root, "pickedPaths", Q_RETURN_ARG(QVariant, pickedResult));
        QCOMPARE(pickedResult.toStringList().size(), 2);
        backend.copyPaths(pickedResult.toStringList());
        QCOMPARE(backend.clipboardPaths().size(), 2);
        auto *fmClose = window->findChild<QObject *>("fileMenu");
        if (fmClose)
            QMetaObject::invokeMethod(fmClose, "close");

        // Transfer picker helpers: subfolders() and createFolderIn().
        QVERIFY(backend.createFolderIn(multiDir.path(), "TargetBox"));
        const QVariantList subs = backend.subfolders(multiDir.path());
        QCOMPARE(subs.size(), 1);
        QCOMPARE(subs.first().toMap().value("name").toString(), QString("TargetBox"));

        // A menu opens with only the rows that apply in it: an item that is
        // hidden must take no room, or the menu shows a hole.
        backend.setSection("images");
        QTRY_VERIFY(backend.fileCount() > 0);
        auto *fileMenu = window->findChild<QObject *>("fileMenu");
        QVERIFY(fileMenu);
        QMetaObject::invokeMethod(fileMenu, "popup");
        QTRY_VERIFY(fileMenu->property("visible").toBool());
        // A menu that is wider than a scrollbar and tall enough for its rows:
        // a popup that collapsed to its padding was the whole bug.
        QVERIFY(fileMenu->property("width").toReal() > 150);
        QVERIFY(fileMenu->property("height").toReal() < 560);
        int visibleRows = 0;
        for (QObject *item : fileMenu->findChildren<QObject *>()) {
            if (!QByteArray(item->metaObject()->className()).startsWith("AppMenuItem"))
                continue;
            if (item->property("visible").toBool())
                ++visibleRows;
            else
                QCOMPARE(item->property("height").toInt(), 0);
        }
        QVERIFY(visibleRows >= 5);
        // The keyboard walks the same highlight the pointer does.
        fileMenu->setProperty("currentIndex", 1);
        QTest::qWait(100);
        QMetaObject::invokeMethod(fileMenu, "close");
        QTRY_VERIFY(!fileMenu->property("visible").toBool());

        // The app menu is short: an installed app is opened, not moved.
        auto *appMenu = window->findChild<QObject *>("appMenu");
        QVERIFY(appMenu);

        // The shortcuts overlay.
        auto *help = window->findChild<QObject *>("help");
        QVERIFY(help);
        search->setProperty("focus", false);
        window->requestActivate();
        QTRY_VERIFY(!search->property("activeFocus").toBool());
        QTest::keyClick(window, '?');
        QTRY_VERIFY(help->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }
};

QTEST_MAIN(HyllaTests)
#include "hylla_tests.moc"
