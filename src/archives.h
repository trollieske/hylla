#pragma once

#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>
#include <functional>

// Universal archive inspection and extraction — handles ZIP, 7Z, TAR (gz/xz/zst/bz2),
// ISO, CAB, and both modern (.part1.rar) and legacy (.rar + .r00/.r01) multi-part RARs.

struct ArchiveMeta {
    QString primaryPath;  // First volume (e.g. movie.part1.rar or archive.rar)
    QString baseName;     // Clean folder name without multi-part/compound extensions
    QString format;       // Display label: "RAR", "7Z", "ZIP", "TAR.ZST", …
    QStringList volumes;  // All detected volume files belonging to this archive
    bool isArchive = false;
};

bool isArchiveFile(const QString &path);
ArchiveMeta inspectArchiveVolumes(const QString &path);
QVariantMap listArchiveContents(const QString &path, const QString &password = {});
bool extractArchiveTo(const QString &path, const QString &destination, const QString &password, QString *errorOut,
                      const std::function<void(int)> &onProgress = {}, std::atomic_bool *cancel = nullptr);
