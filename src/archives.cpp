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
    static const QRegularExpression re(QStringLiteral("^(.+)\\.[r-z](\\d{2})$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &numericSplitRe() {
    static const QRegularExpression re(QStringLiteral("^(.+\\.(?:7z|zip|tar|rar))\\.(\\d{3})$"), QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &plainNumericSplitRe() {
    static const QRegularExpression re(QStringLiteral("^(.+)\\.(\\d{3})$"));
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

QString findUnrar() {
    return QStandardPaths::findExecutable(QStringLiteral("unrar"));
}

} // namespace

bool isArchiveFile(const QString &path) {
    const QFileInfo info(path);
    if (info.isDir())
        return false;
    const QString name = info.fileName();
    if (partRarRe().match(name).hasMatch() || legacyRarPartRe().match(name).hasMatch()
        || numericSplitRe().match(name).hasMatch() || plainNumericSplitRe().match(name).hasMatch()
        || zipSplitRe().match(name).hasMatch() || compoundTarRe().match(name).hasMatch())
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

    // 2. Legacy multi-part RAR: foo.rar + foo.r00..r99, foo.s00..z99
    if (const auto m = legacyRarPartRe().match(name); m.hasMatch()) {
        const QString stem = m.captured(1);
        meta.baseName = stem;
        meta.format = QStringLiteral("RAR");
        const QString masterRar = dir.filePath(stem + QStringLiteral(".rar"));
        if (QFileInfo::exists(masterRar))
            meta.volumes.append(masterRar);
        const QFileInfoList rParts = dir.entryInfoList(
            {stem + QStringLiteral(".[r-zR-Z][0-9][0-9]")}, QDir::Files, QDir::Name);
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
        const QFileInfoList rParts = dir.entryInfoList(
            {stem + QStringLiteral(".[r-zR-Z][0-9][0-9]")}, QDir::Files, QDir::Name);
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

    // 3b. Plain numeric split archives: foo.001, foo.002, ...
    if (const auto m = plainNumericSplitRe().match(name); m.hasMatch()) {
        const QString stem = m.captured(1);
        meta.baseName = stem;
        meta.format = QStringLiteral("SPLIT");
        const QFileInfoList parts = dir.entryInfoList({stem + QStringLiteral(".[0-9][0-9][0-9]")}, QDir::Files, QDir::Name);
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
    const QString unrar = findUnrar();
    const bool isRar = meta.format == QLatin1String("RAR");
    const bool isMultiPart = meta.volumes.size() > 1;
    const bool isCompoundTar = meta.format.startsWith(QLatin1String("TAR."))
        || meta.format == QLatin1String("TGZ") || meta.format == QLatin1String("TXZ")
        || meta.format == QLatin1String("TBZ") || meta.format == QLatin1String("TZST");

    // 1. Official RARLAB `unrar` is the gold standard for ALL RAR formats
    // (RAR3/RAR4/RAR5, solid, encrypted headers, .part1.rar and legacy .r00/.r01).
    if (isRar && !unrar.isEmpty()) {
        QStringList args{QStringLiteral("vt")};
        if (!password.isEmpty())
            args << (QStringLiteral("-p") + password);
        else
            args << QStringLiteral("-p-");
        args << meta.primaryPath;

        QProcess proc;
        proc.start(unrar, args);
        if (proc.waitForFinished(15000)) {
            const QString out = QString::fromUtf8(proc.readAllStandardOutput());
            const QString err = QString::fromUtf8(proc.readAllStandardError());
            if (err.contains(QStringLiteral("password"), Qt::CaseInsensitive)
                || out.contains(QStringLiteral("encrypted"), Qt::CaseInsensitive))
                encrypted = true;

            QString curName;
            qint64 curSize = 0;
            bool curDir = false;
            bool curEnc = false;
            auto commit = [&] {
                if (curName.isEmpty())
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
                    const QString clean = curName.endsWith(QLatin1Char('/')) ? curName.chopped(1) : curName;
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
                curName.clear();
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
                if (line.startsWith(QLatin1String("Name: ")))
                    curName = line.mid(6).trimmed();
                else if (line.startsWith(QLatin1String("Size: ")))
                    curSize = line.mid(6).trimmed().toLongLong();
                else if (line.startsWith(QLatin1String("Type: ")))
                    curDir = line.mid(6).trimmed().compare(QLatin1String("Directory"), Qt::CaseInsensitive) == 0;
                else if (line.startsWith(QLatin1String("Flags: ")) && line.contains(QStringLiteral("encrypted"), Qt::CaseInsensitive))
                    curEnc = true;
            }
            commit();
        }
    }

    // 2. 7-Zip for 7z, ZIP, ISO, CAB, split .001, and RAR fallback when unrar is absent.
    if (entries.isEmpty() && !encrypted && !isCompoundTar && !sevenZip.isEmpty()) {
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

    // 3. Fallback (and primary for tar.*): bsdtar (skip for multi-part RAR/split,
    // which libarchive cannot decode).
    if (entries.isEmpty() && !encrypted && !(isRar && isMultiPart) && meta.format != QLatin1String("SPLIT")) {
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

    // Flag cleanly when unrar / 7zip is needed so the UI offers a 1-click install!
    if (entries.isEmpty() && !encrypted) {
        if (isRar && unrar.isEmpty()) {
            result[QStringLiteral("missingTool")] = QStringLiteral("unrar");
            result[QStringLiteral("error")] = QStringLiteral("Install unrar to browse and unpack RAR / multi-part RAR archives");
        } else if ((meta.format == QLatin1String("7Z") || meta.format == QLatin1String("SPLIT") || isMultiPart) && sevenZip.isEmpty()) {
            result[QStringLiteral("missingTool")] = QStringLiteral("7zip");
            result[QStringLiteral("error")] = QStringLiteral("Install 7zip to browse and unpack 7Z / multi-part archives");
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

namespace {

// Runs an archive extractor while streaming live 0..100% progress from stdout
// (unrar and `7z -bsp1` both print `NN%`) and honoring cooperative cancellation
// with no artificial short timeout on multi-GB archives.
bool runWithProgress(const QString &program, const QStringList &args,
                     const std::function<void(int)> &onProgress, std::atomic_bool *cancel,
                     QString *stderrOut) {
    QProcess proc;
    proc.start(program, args);
    if (!proc.waitForStarted(5000)) {
        if (stderrOut)
            *stderrOut = QStringLiteral("Couldn't start ") + program;
        return false;
    }
    static const QRegularExpression pctRe(QStringLiteral("(\\d{1,3})%"));
    int lastPct = -1;
    QByteArray errBuf;
    auto drain = [&] {
        const QByteArray out = proc.readAllStandardOutput();
        if (!out.isEmpty() && onProgress) {
            const QString chunk = QString::fromUtf8(out);
            auto it = pctRe.globalMatch(chunk);
            int latest = -1;
            while (it.hasNext()) {
                const int val = it.next().captured(1).toInt();
                if (val >= 0 && val <= 100)
                    latest = val;
            }
            if (latest >= 0 && latest != lastPct) {
                lastPct = latest;
                onProgress(latest);
            }
        }
        errBuf += proc.readAllStandardError();
    };

    while (proc.state() != QProcess::NotRunning) {
        if (cancel && cancel->load()) {
            proc.kill();
            proc.waitForFinished(3000);
            if (stderrOut)
                *stderrOut = QStringLiteral("Stopped");
            return false;
        }
        proc.waitForReadyRead(150);
        drain();
    }
    drain();
    if (stderrOut)
        *stderrOut = QString::fromUtf8(errBuf).trimmed();
    const bool ok = proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
    if (ok && onProgress)
        onProgress(100);
    return ok;
}

} // namespace

bool extractArchiveTo(const QString &path, const QString &destination, const QString &password, QString *errorOut,
                      const std::function<void(int)> &onProgress, std::atomic_bool *cancel) {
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
        QString err;
        if (runWithProgress(bsdtar, {QStringLiteral("-xf"), meta.primaryPath, QStringLiteral("-C"), destination},
                            onProgress, cancel, &err))
            return true;
        if (errorOut)
            *errorOut = err;
        return false;
    }

    // 1. Official `unrar` FIRST for all RAR archives (RAR3/4/5, .part1.rar, legacy .r00/.r01).
    if (meta.format == QLatin1String("RAR") && !unrar.isEmpty()) {
        QStringList uargs{QStringLiteral("x"), QStringLiteral("-o+"), QStringLiteral("-y")};
        if (!password.isEmpty())
            uargs << (QStringLiteral("-p") + password);
        else
            uargs << QStringLiteral("-p-");
        uargs << meta.primaryPath << (destination + QLatin1Char('/'));
        QString uerr;
        if (runWithProgress(unrar, uargs, onProgress, cancel, &uerr))
            return true;
        if (uerr.contains(QStringLiteral("password"), Qt::CaseInsensitive)) {
            if (errorOut)
                *errorOut = QStringLiteral("Wrong password");
            return false;
        }
        if (errorOut)
            *errorOut = uerr;
        return false;
    }

    // 2. If it's a multi-part RAR and neither unrar nor 7z is installed, say so clearly!
    if (meta.format == QLatin1String("RAR") && meta.volumes.size() > 1 && unrar.isEmpty() && sevenZip.isEmpty()) {
        if (errorOut)
            *errorOut = QStringLiteral("Install unrar to extract multi-part RAR archives");
        return false;
    }

    // 3. 7-Zip (`-bsp1` emits live percentage on stdout) for 7z, ZIP, ISO, CAB, split .001.
    if (!sevenZip.isEmpty()) {
        QStringList args{QStringLiteral("x"), QStringLiteral("-y"), QStringLiteral("-bsp1"), QStringLiteral("-o") + destination};
        if (!password.isEmpty())
            args << (QStringLiteral("-p") + password);
        else
            args << QStringLiteral("-p");
        args << meta.primaryPath;
        QString err;
        if (runWithProgress(sevenZip, args, onProgress, cancel, &err))
            return true;
        if (err.contains(QStringLiteral("Wrong password"), Qt::CaseInsensitive)) {
            if (errorOut)
                *errorOut = QStringLiteral("Wrong password");
            return false;
        }
        if (errorOut)
            *errorOut = err;
        return false;
    }

    if (!bsdtar.isEmpty()) {
        QString err;
        if (runWithProgress(bsdtar, {QStringLiteral("-xf"), meta.primaryPath, QStringLiteral("-C"), destination},
                            onProgress, cancel, &err))
            return true;
        if (errorOut)
            *errorOut = err;
        return false;
    }

    if (errorOut)
        *errorOut = QStringLiteral("No archive extractor (unrar, 7z or bsdtar) found");
    return false;
}
