#pragma once

#include <QString>
#include <QStringList>

#include <functional>

// The text inside a picture: a screenshot, a photographed note, a scan. Read
// on this machine with tesseract, and kept in a cache directory, so the words
// in an image are part of what a search finds.
QString ocrCacheDirectory();

// What was read out of this file the last time, if it has been read at all.
QString cachedOcrText(const QString &path);

// Reads the text out of one picture, saves it, and returns it. Empty when the
// file isn't a picture, or tesseract isn't installed.
QString readTextInImage(const QString &path);

// Reads every picture that hasn't been read yet, in the background, reporting
// the path and text as it goes. The folder is a list of images; `done` is
// called once for each, and `progress` with how many are left.
void indexImageText(const QStringList &paths, const std::function<void(const QString &, const QString &)> &done,
                    const std::function<bool()> &cancelled);

bool canReadImageText();
