#pragma once

#include <QDateTime>
#include <QFileInfo>
#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QVector>

#include "library.h"

// Reads a folder tree into the library. Runs on a worker thread; `progress`
// is called with the count so far, and the return value is the whole index.
QVector<Entry> scanLibrary(const QStringList &roots, const std::function<void(int)> &progress);

// The folders the library covers: the XDG user folders that are folders of
// their own (many machines point Desktop and friends at the home directory,
// and scanning that would be scanning everything), plus anything pinned.
QStringList libraryRoots(const QStringList &pinned);

// Where a download came from, from the file's own metadata: Chromium and the
// other browsers write its origin URL, and GVFS writes the same thing under
// another name. Empty when the file didn't arrive from the web.
QString originUrl(const QString &path);

// Every application this machine can launch, from the .desktop entries the
// desktop itself uses: the user's own, the system's, and flatpak's, one entry
// per desktop file id, the user's own winning. `language` picks Name[xx] out
// of the entry when it exists.
QVector<Entry> scanApplications(const QString &language, const QStringList &directories = {});

// What is in the desktop's trash, with where each file came from and when it
// was thrown away, so it can be looked through and put back.
QVector<Entry> scanTrash(const QString &root = {});

// One folder's own contents, for browsing rather than filtering: the files and
// the subfolders in it, no recursion.
QVector<Entry> readFolder(const QString &path, bool showHidden = false);
