#include "archives.h"

#include "library.h"

#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>

namespace {

const QRegularExpression &partRarRe() {
    static const QRegularExpression re(QStringLiteral("^(.+)\\.part(\\d+)\\.rar$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &legacyRarPartRe() {
    static const QRegularExpression re(QStringLiteral("^(.+)\\.[rs](\\d{2})$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &numericSplitRe() {
    static const QRegularExpression re(QStringLiteral("^(.+\\.(?:7z|zip|tar|rar))\\.(\\d{3})$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &zipSplitRe() {
    static const QRegularExpression re(QStringLiteral("^(.+)\\.z(\\d{2})$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &compoundTarRe() {
    static const QRegularExpression re(QStringLiteral("^(.+)\\.tar\\.(gz|xz|bz2|zst|lz4|lzma)$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

QString find7z() {
    QString exe = QStandardPaths::findExecutable(QStringLiteral("7z"));
    if (exe.isEmpty())
        exe = QStandardPaths::findExecutable(QStringLiteral("7zz"));
    return exe;
}

} // namespace

bool isArchiveFile(const QString &path) {
    const QFileInfo info(path);
    if (info.isDir())
        return false;
    const QString name = info.fileName();
    if (partRarRe().match(name).hasMatch() || legacyRarPartRe().match(name).hasMatch()
        || numericSplitRe().match(name).hasMatch() || zipSplitRe().match(name).hasMatch()
        || compoundTarRe().match(name).hasMatch())
        return true;
    static const QSet<QString> exts{
        "zip", "rar", "7z", "tar", "tgz", "tbz", "tbz2", "txz", "tzst", "gz", "bz2", "xz", "zst", "iso", "cab", "lzma", "cpio"};
    return exts.contains(info.suffix().toLower());
}

ArchiveMeta inspectArchiveVolumes(const QString &path) {
    ArchiveMeta meta;
    const QFileInfo info(path);
    if (!isArchiveFile(path))
        return meta;

    meta.isArchive = true;
    meta.primaryPath = info.absoluteFilePath();
    const QDir dir = info.absoluteDir();
    const QString name = info.fileName();

    // 1. Modern multi-part RAR: foo.part1.rar, foo.part01.rar, foo.part001.rar
    if (const auto m = partRarRe().match(name); m.hasMatch()) {
        const QString stem = m.captured(1);
        meta.baseName = stem;
        meta.format = QStringLiteral("RAR");
        const QFileInfoList siblings = dir.entryInfoList({stem + QStringLiteral(".part*.rar")}, QDir::Files, QDir::Name);
        for (const QFileInfo &s : siblings)
            meta.volumes.append(s.absoluteFilePath());
        if (!meta.volumes.isEmpty())
            meta.primaryPath = meta.volumes.first();
        return meta;
    }

    // 2. Legacy multi-part RAR: foo.rar + foo.r00, foo.r01, …, foo.s00…
    if (const auto m = legacyRarPartRe().match(name); m.hasMatch()) {
        const QString stem = m.captured(1);
        meta.baseName = stem;
        meta.format = QStringLiteral("RAR");
        const QString masterRar = dir.filePath(stem + QStringLiteral(".rar"));
        if (QFileInfo::exists(masterRar))
            meta.volumes.append(masterRar);
        const QFileInfoList rParts = dir.entryInfoList({stem + QStringLiteral(".r[0-9][0-9]"), stem + QStringLiteral(".s[0-9][0-9]")}, QDir::Files, QDir::Name);
        for (const QFileInfo &s : rParts)
            meta.volumes.append(s.absoluteFilePath());
        if (!meta.volumes.isEmpty())
            meta.primaryPath = meta.volumes.first();
        return meta;
    }

    // 2b. Master .rar file that may have legacy .r00/.r01 siblings beside it.
    if (info.suffix().compare(QLatin1String("rar"), Qt::CaseInsensitive) == 0) {
        const QString stem = info.completeBaseName();
        meta.baseName = stem;
        meta.format = QStringLiteral("RAR");
        meta.volumes.append(info.absoluteFilePath());
        const QFileInfoList rParts = dir.entryInfoList({stem + QStringLiteral(".r[0-9][0-9]"), stem + QStringLiteral(".s[0-9][0-9]")}, QDir::Files, QDir::Name);
        for (const QFileInfo &s : rParts)
            meta.volumes.append(s.absoluteFilePath());
        return meta;
    }

    // 3. Split numeric archives: foo.7z.001, foo.zip.001, foo.tar.001
    if (const auto m = numericSplitRe().match(name); m.hasMatch()) {
        const QString fullBase = m.captured(1);
        meta.baseName = QFileInfo(fullBase).completeBaseName();
        meta.format = QFileInfo(fullBase).suffix().toUpper();
        const QFileInfoList parts = dir.entryInfoList({fullBase + QStringLiteral(".[0-9][0-9][0-9]")}, QDir::Files, QDir::Name);
        for (const QFileInfo &s : parts)
            meta.volumes.append(s.absoluteFilePath());
        if (!meta.volumes.isEmpty())
            meta.primaryPath = meta.volumes.first();
        return meta;
    }

    // 4. Split ZIP: foo.z01 + foo.zip
    if (const auto m = zipSplitRe().match(name); m.hasMatch()) {
        const QString stem = m.captured(1);
        meta.baseName = stem;
        meta.format = QStringLiteral("ZIP");
        const QString masterZip = dir.filePath(stem + QStringLiteral(".zip"));
        if (QFileInfo::exists(masterZip))
            meta.volumes.append(masterZip);
        const QFileInfoList zParts = dir.entryInfoList({stem + QStringLiteral(".z[0-9][0-9]")}, QDir::Files, QDir::Name);
        for (const QFileInfo &s : zParts)
            meta.volumes.append(s.absoluteFilePath());
        if (!meta.volumes.isEmpty())
            meta.primaryPath = meta.volumes.first();
        return meta;
    }

    // 5. Compound tarballs: foo.tar.gz, foo.tar.zst, foo.tar.xz, foo.tar.bz2
    if (const auto m = compoundTarRe().match(name); m.hasMatch()) {
        meta.baseName = m.captured(1);
        meta.format = QStringLiteral("TAR.") + m.captured(2).toUpper();
        meta.volumes.append(info.absoluteFilePath());
        return meta;
    }

    meta.baseName = info.completeBaseName();
    meta.format = info.suffix().toUpper();
    meta.volumes.append(info.absoluteFilePath());
    return meta;
}

QVariantMap listArchiveContents(const QString &path, const QString &password) {
    const ArchiveMeta meta = inspectArchiveVolumes(path);
    QVariantMap result;
    if (!meta.isArchive) {
        result[QStringLiteral("error")] = QStringLiteral("Not a supported archive");
        return result;
    }

    qint64 physicalTotal = 0;
    for (const QString &vol : meta.volumes)
        physicalTotal += QFileInfo(vol).size();

    result[QStringLiteral("primaryPath")] = meta.primaryPath;
    result[QStringLiteral("name")] = QFileInfo(meta.primaryPath).fileName();
    result[QStringLiteral("baseName")] = meta.baseName;
    result[QStringLiteral("format")] = meta.format;
    result[QStringLiteral("volumeCount")] = int(meta.volumes.size());
    result[QStringLiteral("packedBytes")] = physicalTotal;
    result[QStringLiteral("packedText")] = humanSize(physicalTotal);

    QVariantList entries;
    qint64 unpackedTotal = 0;
    int fileCount = 0;
    int folderCount = 0;
    bool encrypted = false;

    const QString sevenZip = find7z();
    const bool isCompoundTar = meta.format.startsWith(QLatin1String("TAR."))
        || meta.format == QLatin1String("TGZ") || meta.format == QLatin1String("TXZ")
        || meta.format == QLatin1String("TBZ") || meta.format == QLatin1String("TZST");

    // bsdtar handles compound tarballs (tar.gz/tar.xz/tar.zst) in one step
    // (7z only sees the outer .tar inside a .tar.gz). For RAR, split RAR, 7z,
    // ZIP, ISO and CAB, 7z is king.
    if (!isCompoundTar && !sevenZip.isEmpty()) {
        QStringList args{QStringLiteral("l"), QStringLiteral("-slt"), QStringLiteral("-ba")};
        if (!password.isEmpty())
            args << (QStringLiteral("-p") + password);
        else
            args << QStringLiteral("-p");
        args << meta.primaryPath;

        QProcess proc;
        proc.start(sevenZip, args);
        if (proc.waitForFinished(15000)) {
            const QString out = QString::fromUtf8(proc.readAllStandardOutput());
            const QString err = QString::fromUtf8(proc.readAllStandardError());
            if (err.contains(QStringLiteral("Wrong password"), Qt::CaseInsensitive)
                || err.contains(QStringLiteral("encrypted"), Qt::CaseInsensitive))
                encrypted = true;

            QString curPath;
            qint64 curSize = 0;
            bool curDir = false;
            bool curEnc = false;
            auto commit = [&] {
                if (curPath.isEmpty())
                    return;
                if (curEnc)
                    encrypted = true;
                if (curDir)
                    ++folderCount;
                else {
                    ++fileCount;
                    unpackedTotal += curSize;
                }
                if (entries.size() < 1500) {
                    const QString clean = curPath.endsWith(QLatin1Char('/')) ? curPath.chopped(1) : curPath;
                    const QString base = clean.section(QLatin1Char('/'), -1);
                    const QString folder = clean.contains(QLatin1Char('/')) ? clean.section(QLatin1Char('/'), 0, -2) : QString();
                    entries.append(QVariantMap{
                        {QStringLiteral("path"), clean},
                        {QStringLiteral("name"), base},
                        {QStringLiteral("folder"), folder},
                        {QStringLiteral("isDir"), curDir},
                        {QStringLiteral("size"), curSize},
                        {QStringLiteral("sizeText"), curDir ? QString() : humanSize(curSize)},
                        {QStringLiteral("encrypted"), curEnc},
                    });
                }
                curPath.clear();
                curSize = 0;
                curDir = false;
                curEnc = false;
            };

            for (const QString &rawLine : out.split(QLatin1Char('\n'))) {
                const QString line = rawLine.trimmed();
                if (line.isEmpty()) {
                    commit();
                    continue;
                }
                if (line.startsWith(QLatin1String("Path = ")))
                    curPath = line.mid(7);
                else if (line.startsWith(QLatin1String("Size = ")))
                    curSize = line.mid(7).toLongLong();
                else if (line.startsWith(QLatin1String("Folder = ")))
                    curDir = line.mid(9) == QLatin1String("+");
                else if (line.startsWith(QLatin1String("Encrypted = ")))
                    curEnc = line.mid(12) == QLatin1String("+");
            }
            commit();
        }
    }

    // Fallback (and primary for tar.*): bsdtar -tf / -tvf
    if (entries.isEmpty() && !encrypted) {
        const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
        if (!bsdtar.isEmpty()) {
            QProcess proc;
            proc.start(bsdtar, {QStringLiteral("-tf"), meta.primaryPath});
            if (proc.waitForFinished(15000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0) {
                for (const QString &raw : QString::fromUtf8(proc.readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
                    const bool isDir = raw.endsWith(QLatin1Char('/'));
                    const QString clean = isDir ? raw.chopped(1) : raw;
                    if (clean.isEmpty())
                        continue;
                    if (isDir)
                        ++folderCount;
                    else
                        ++fileCount;
                    if (entries.size() < 1500) {
                        const QString base = clean.section(QLatin1Char('/'), -1);
                        const QString folder = clean.contains(QLatin1Char('/')) ? clean.section(QLatin1Char('/'), 0, -2) : QString();
                        entries.append(QVariantMap{
                            {QStringLiteral("path"), clean},
                            {QStringLiteral("name"), base},
                            {QStringLiteral("folder"), folder},
                            {QStringLiteral("isDir"), isDir},
                            {QStringLiteral("size"), qint64(0)},
                            {QStringLiteral("sizeText"), QString()},
                            {QStringLiteral("encrypted"), false},
                        });
                    }
                }
            }
        }
    }

    result[QStringLiteral("entries")] = entries;
    result[QStringLiteral("fileCount")] = fileCount;
    result[QStringLiteral("folderCount")] = folderCount;
    result[QStringLiteral("unpackedBytes")] = unpackedTotal;
    result[QStringLiteral("unpackedText")] = unpackedTotal > 0 ? humanSize(unpackedTotal) : QString();
    result[QStringLiteral("encrypted")] = encrypted;
    return result;
}

bool extractArchiveTo(const QString &path, const QString &destination, const QString &password, QString *errorOut) {
    const ArchiveMeta meta = inspectArchiveVolumes(path);
    if (!meta.isArchive) {
        if (errorOut)
            *errorOut = QStringLiteral("Unsupported archive format");
        return false;
    }

    QDir().mkpath(destination);

    const bool isCompoundTar = meta.format.startsWith(QLatin1String("TAR."))
        || meta.format == QLatin1String("TGZ") || meta.format == QLatin1String("TXZ")
        || meta.format == QLatin1String("TBZ") || meta.format == QLatin1String("TZST")
        || meta.format == QLatin1String("TAR");

    const QString sevenZip = find7z();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    const QString unrar = QStandardPaths::findExecutable(QStringLiteral("unrar"));

    // Compound tarballs extract cleanly in one pass with bsdtar.
    if (isCompoundTar && !bsdtar.isEmpty()) {
        QProcess proc;
        proc.start(bsdtar, {QStringLiteral("-xf"), meta.primaryPath, QStringLiteral("-C"), destination});
        if (proc.waitForFinished(180000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0)
            return true;
        if (errorOut)
            *errorOut = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        return false;
    }

    // For RAR (including legacy .r00/.r01 and modern .part1.rar), 7z, ZIP, ISO,
    // CAB, split .001 archives: prefer 7z, falling back to unrar / bsdtar.
    if (!sevenZip.isEmpty()) {
        QStringList args{QStringLiteral("x"), QStringLiteral("-y"), QStringLiteral("-o") + destination};
        if (!password.isEmpty())
            args << (QStringLiteral("-p") + password);
        else
            args << QStringLiteral("-p");
        args << meta.primaryPath;
        QProcess proc;
        proc.start(sevenZip, args);
        if (proc.waitForFinished(180000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0)
            return true;
        const QString err = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        if (err.contains(QStringLiteral("Wrong password"), Qt::CaseInsensitive)) {
            if (errorOut)
                *errorOut = QStringLiteral("Wrong password");
            return false;
        }
        // If 7z couldn't handle a legacy/proprietary RAR feature, try unrar if installed.
        if (meta.format == QLatin1String("RAR") && !unrar.isEmpty()) {
            QStringList uargs{QStringLiteral("x"), QStringLiteral("-y")};
            if (!password.isEmpty())
                uargs << (QStringLiteral("-p") + password);
            else
                uargs << QStringLiteral("-p-");
            uargs << meta.primaryPath << (destination + QLatin1Char('/'));
            QProcess uproc;
            uproc.start(unrar, uargs);
            if (uproc.waitForFinished(180000) && uproc.exitStatus() == QProcess::NormalExit && uproc.exitCode() == 0)
                return true;
        }
        if (errorOut)
            *errorOut = err;
        return false;
    }

    if (!bsdtar.isEmpty()) {
        QProcess proc;
        proc.start(bsdtar, {QStringLiteral("-xf"), meta.primaryPath, QStringLiteral("-C"), destination});
        if (proc.waitForFinished(180000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0)
            return true;
        if (errorOut)
            *errorOut = QString::fromUtf8(proc.readAllStandardError()).trimmed();
        return false;
    }

    if (errorOut)
        *errorOut = QStringLiteral("No archive extractor (7z or bsdtar) found");
    return false;
}
