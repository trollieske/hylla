#include "textindex.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThread>

namespace {

QString keyFor(const QString &path) {
    const QFileInfo info(path);
    const QString stamp = QStringLiteral("%1:%2:%3").arg(path).arg(info.size()).arg(info.lastModified().toMSecsSinceEpoch());
    return QString::fromLatin1(QCryptographicHash::hash(stamp.toUtf8(), QCryptographicHash::Sha1).toHex());
}

QString cachePath(const QString &path) {
    return textCacheDirectory() + QLatin1Char('/') + keyFor(path) + QStringLiteral(".txt");
}

QString runAndTake(const QString &program, const QStringList &arguments, int timeout = 30000) {
    QProcess process;
    process.setProcessChannelMode(QProcess::SeparateChannels);
    process.start(program, arguments);
    if (!process.waitForStarted(5000))
        return {};
    if (!process.waitForFinished(timeout)) {
        process.kill();
        process.waitForFinished(2000);
        return {};
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0)
        return {};
    return QString::fromUtf8(process.readAllStandardOutput());
}

// The text of an XML part: the tags are not words, so they go, and the
// entities that matter are put back.
QString textFromXml(const QString &xml) {
    QString text = xml;
    text.replace(QRegularExpression(QStringLiteral("<w:p[ >]")), QStringLiteral("\n<w:p "));
    text.replace(QRegularExpression(QStringLiteral("</w:p>")), QStringLiteral("\n"));
    text.replace(QRegularExpression(QStringLiteral("<[^>]*>")), QStringLiteral(" "));
    text.replace(QLatin1String("&amp;"), QLatin1String("&"));
    text.replace(QLatin1String("&lt;"), QLatin1String("<"));
    text.replace(QLatin1String("&gt;"), QLatin1String(">"));
    text.replace(QLatin1String("&quot;"), QLatin1String("\""));
    text.replace(QLatin1String("&apos;"), QLatin1String("'"));
    return text.simplified();
}

QString readPlainText(const QString &path, qint64 limit = 262144) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const QByteArray data = file.read(limit);
    // A binary file that happens to have a text suffix is not text.
    if (data.contains('\0'))
        return {};
    return QString::fromUtf8(data);
}

QString readOfficePart(const QString &path, const QString &part) {
    const QString xml = runAndTake(QStringLiteral("bsdtar"), {QStringLiteral("-xOf"), path, part});
    return xml.isEmpty() ? QString() : textFromXml(xml);
}

} // namespace

QString textCacheDirectory() {
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/text");
    QDir().mkpath(directory);
    return directory;
}

bool canReadImageText() {
    static const bool available = !QStandardPaths::findExecutable(QStringLiteral("tesseract")).isEmpty();
    return available;
}

bool canReadPdfText() {
    static const bool available = !QStandardPaths::findExecutable(QStringLiteral("pdftotext")).isEmpty();
    return available;
}

QString cachedFileText(const QString &path) {
    QFile file(cachePath(path));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    // A file that had no words in it is cached as a single newline, so it is
    // not read again on every start.
    const QString text = QString::fromUtf8(file.readAll()).trimmed();
    return text == QLatin1String(".") ? QString() : text;
}

QString readTextInFile(const QString &path) {
    const QFileInfo info(path);
    if (!info.isFile() || info.size() == 0 || info.size() > 40LL * 1000 * 1000)
        return {};
    const QString suffix = info.suffix().toLower();

    QString text;
    if (QStringList{"png", "jpg", "jpeg", "webp", "bmp", "tif", "tiff", "gif"}.contains(suffix)) {
        if (!canReadImageText())
            return {};
        // Every language tesseract has installed, so a Norwegian screenshot is
        // read as Norwegian.
        QStringList languages;
        const QString trained = QLatin1String("/usr/share/tesseract-ocr/5/tessdata/");
        for (const QString &candidate : QDir(trained).entryList({QStringLiteral("*.traineddata")}, QDir::Files)) {
            const QString code = QFileInfo(candidate).completeBaseName();
            if (code != QLatin1String("osd") && code != QLatin1String("equ"))
                languages.append(code);
        }
        QStringList arguments{path, QStringLiteral("stdout"), QStringLiteral("--psm"), QStringLiteral("3")};
        if (!languages.isEmpty())
            arguments << QStringLiteral("-l") << languages.join(QLatin1Char('+'));
        text = runAndTake(QStringLiteral("tesseract"), arguments, 45000).simplified();
    } else if (suffix == QLatin1String("pdf")) {
        if (!canReadPdfText())
            return {};
        // The first forty pages are what a search needs; a 400-page manual
        // would take a minute and answer nothing more.
        text = runAndTake(QStringLiteral("pdftotext"),
                          {QStringLiteral("-q"), QStringLiteral("-f"), QStringLiteral("1"), QStringLiteral("-l"),
                           QStringLiteral("40"), QStringLiteral("-layout"), path, QStringLiteral("-")},
                          45000)
                   .simplified();
    } else if (suffix == QLatin1String("docx")) {
        text = readOfficePart(path, QStringLiteral("word/document.xml"));
    } else if (suffix == QLatin1String("odt")) {
        text = readOfficePart(path, QStringLiteral("content.xml"));
    } else if (suffix == QLatin1String("pptx")) {
        text = textFromXml(runAndTake(QStringLiteral("bsdtar"), {QStringLiteral("-xOf"), path, QStringLiteral("ppt/slides/*.xml")}));
    } else if (suffix == QLatin1String("xlsx")) {
        text = readOfficePart(path, QStringLiteral("xl/sharedStrings.xml"));
    } else if (QStringList{"txt", "md", "markdown", "org", "rst", "tex", "csv", "tsv", "json", "yaml", "yml", "toml",
                           "ini", "conf", "log", "srt", "vtt", "html", "htm", "xml", "svg", "js", "ts", "py", "c",
                           "cc", "cpp", "h", "hpp", "rs", "go", "lua", "sh", "bash", "zsh", "fish", "css", "scss",
                           "sql", "desktop", "service", "conf"}
                              .contains(suffix)) {
        text = readPlainText(path);
        if (suffix == QLatin1String("html") || suffix == QLatin1String("htm") || suffix == QLatin1String("xml")
            || suffix == QLatin1String("svg"))
            text = textFromXml(text);
        text = text.simplified();
    }

    text = text.left(40000);
    QFile cache(cachePath(path));
    if (cache.open(QIODevice::WriteOnly))
        cache.write(text.isEmpty() ? QByteArray("\n") : text.toUtf8());
    return text;
}

void indexFileTexts(const QStringList &paths, const std::function<void(const QString &, const QString &)> &done,
                    const std::function<bool()> &cancelled) {
    int sinceRest = 0;
    for (const QString &path : paths) {
        if (cancelled && cancelled())
            return;
        const QString cached = cachedFileText(path);
        if (!cached.isEmpty()) {
            done(path, cached);
            continue;
        }
        const QString text = readTextInFile(path);
        if (!text.isEmpty())
            done(path, text);
        // Reading is work; let the machine breathe so the window stays quick
        // while a library is being read.
        if (++sinceRest >= 3) {
            sinceRest = 0;
            QThread::msleep(80);
        }
    }
}
