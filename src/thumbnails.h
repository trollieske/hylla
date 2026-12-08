#pragma once

#include <QQuickAsyncImageProvider>

// Makes the picture on a card: an image straight from Qt's own readers, and a
// video or a PDF's first page from the tools Omarchy already installs. Runs
// off the GUI thread, and keeps what it made in a cache directory, so a big
// folder of videos doesn't decode them again on every visit.
class ThumbnailProvider : public QQuickAsyncImageProvider {
public:
    ThumbnailProvider() = default;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;

    static QString cacheDirectory();
    static QImage makeThumbnail(const QString &path, const QSize &requestedSize);
};

// An installed application's icon, from the desktop's own icon theme, on a
// transparent square so it sits on a card the way a picture does.
class AppIconProvider : public QQuickAsyncImageProvider {
public:
    AppIconProvider() = default;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;

    static QImage makeIcon(const QString &iconName, const QSize &requestedSize);
};
