#include "ocr.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QThread>

namespace {

QString keyFor(const QString &path) {
    const QFileInfo info(path);
    const QString stamp = QStringLiteral("%1:%2:%3").arg(path).arg(info.size()).arg(info.lastModified().toMSecsSinceEpoch());
    return QString::fromLatin1(QCryptographicHash::hash(stamp.toUtf8(), QCryptographicHash::Sha1).toHex());
}

QString cachePath(const QString &path) {
    return ocrCacheDirectory() + QLatin1Char('/') + keyFor(path) + QStringLiteral(".txt");
}

} // namespace

QString ocrCacheDirectory() {
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/text");
    QDir().mkpath(directory);
    return directory;
}

bool canReadImageText() {
    static const bool available = !QStandardPaths::findExecutable(QStringLiteral("tesseract")).isEmpty();
    return available;
}

QString cachedOcrText(const QString &path) {
    QFile file(cachePath(path));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    // A file that had no words in it is cached as a single newline, so it is
    // not read again on every start.
    const QString text = QString::fromUtf8(file.readAll()).trimmed();
    return text == QLatin1String(".") ? QString() : text;
}

QString readTextInImage(const QString &path) {
    if (!canReadImageText())
        return {};
    const QFileInfo info(path);
    if (!info.isFile() || info.size() == 0 || info.size() > 25LL * 1000 * 1000)
        return {};

    QProcess tesseract;
    // No language file means tesseract reads English, which is enough for the
    // words in a screenshot and needs no download.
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
    tesseract.start(QStringLiteral("tesseract"), arguments);
    if (!tesseract.waitForStarted(5000))
        return {};
    if (!tesseract.waitForFinished(45000)) {
        tesseract.kill();
        tesseract.waitForFinished(2000);
        return {};
    }
    if (tesseract.exitStatus() != QProcess::NormalExit || tesseract.exitCode() != 0)
        return {};
    const QString text = QString::fromUtf8(tesseract.readAllStandardOutput()).simplified().trimmed();

    QFile cache(cachePath(path));
    if (cache.open(QIODevice::WriteOnly))
        cache.write(text.isEmpty() ? QByteArray("\n") : text.toUtf8());
    return text;
}

void indexImageText(const QStringList &paths, const std::function<void(const QString &, const QString &)> &done,
                    const std::function<bool()> &cancelled) {
    if (!canReadImageText())
        return;
    int sinceRest = 0;
    for (const QString &path : paths) {
        if (cancelled && cancelled())
            return;
        const QString cached = cachedOcrText(path);
        if (!cached.isEmpty()) {
            // Already read: hand it back so the index has it, without the file
            // having to be read again.
            if (!cached.isEmpty())
                done(path, cached);
            continue;
        }
        const QString text = readTextInImage(path);
        if (!text.isEmpty())
            done(path, text);
        // Reading a picture is a few seconds of work; let the machine breathe
        // so the window stays quick while a library is being read.
        if (++sinceRest >= 3) {
            sinceRest = 0;
            QThread::msleep(120);
        }
    }
}
