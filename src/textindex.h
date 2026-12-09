#pragma once

#include <QString>
#include <QStringList>

#include <functional>

// The words inside a file, whatever kind of file it is: read out of a
// screenshot with tesseract, out of a PDF with pdftotext, out of an office
// document through its own XML, and out of a text file directly. Kept in a
// cache directory keyed by path, size and date, so each file is read once.
QString textCacheDirectory();

// What was read out of this file the last time, if it was read at all.
QString cachedFileText(const QString &path);

// Reads one file's words and caches them. Empty when the file has none, when
// its kind isn't one this knows how to read, or when the tool for it isn't
// installed.
QString readTextInFile(const QString &path);

// Reads every file that hasn't been read yet, off the GUI thread, handing back
// each file's words as they are found.
void indexFileTexts(const QStringList &paths, const std::function<void(const QString &, const QString &)> &done,
                    const std::function<bool()> &cancelled);

// Whether a tool for a kind of file is installed, so the window can say what
// it can and cannot read rather than quietly reading less.
bool canReadImageText();
bool canReadPdfText();
