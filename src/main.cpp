// hylla — find, see and clear out the files you lost track of.

#include <QEvent>
#include <QGuiApplication>

#include <cstdio>
#include <QNativeGestureEvent>
#include <QIcon>
#include <QKeySequence>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

#include "assistant.h"
#include "backend.h"
#include "theme.h"
#include "thumbnails.h"
#include "translator.h"

namespace {

// A touchpad pinch arrives as a native zoom gesture. It changes the size of
// the cards, the same way Ctrl and the wheel do, on whatever surface is under
// the fingers.
class PinchWatcher : public QObject {
public:
    explicit PinchWatcher(Backend *backend) : m_backend(backend) {}

protected:
    bool eventFilter(QObject *watched, QEvent *event) override {
        if (event->type() == QEvent::NativeGesture) {
            auto *gesture = static_cast<QNativeGestureEvent *>(event);
            if (gesture->gestureType() == Qt::ZoomNativeGesture) {
                m_backend->zoomBy(qBound(0.85, 1.0 + gesture->value(), 1.18));
                return true;
            }
        }
        return QObject::eventFilter(watched, event);
    }

private:
    Backend *m_backend;
};

} // namespace

int main(int argc, char *argv[]) {
    // A terminal asking what this is needs no display, and must not need one.
    for (int i = 1; i < argc; ++i) {
        const QString argument = QString::fromLocal8Bit(argv[i]);
        if (argument == QLatin1String("--version") || argument == QLatin1String("-v")) {
            std::printf("hylla 1.9.0\n");
            return 0;
        }
        if (argument == QLatin1String("--help") || argument == QLatin1String("-h")) {
            std::printf("hylla — the files you have, on shelves you can see\n\n"
                        "Usage: hylla [folder] [--query <words>] [--section <name>] [--quick]\n\n"
                        "  folder            open a folder the way a file manager does\n"
                        "  --query <words>    start on a search: hylla --query \"pdfs from last week\"\n"
                        "  --section <name>   home, recents, images, videos, music, documents,\n"
                        "                     archives, apps, downloads, screenshots, large,\n"
                        "                     storage, trash, duplicates, cleanup\n"
                        "  --quick            the small search window, over what you are doing\n"
                        "  --chooser          open a file picker and print the chosen path\n"
                        "  --chooser-save <f> save-file picker with default filename\n"
                        "  --version, --help  this\n");
            return 0;
        }
    }

    QGuiApplication app(argc, argv);
    app.setApplicationName("hylla");
    app.setApplicationVersion(QStringLiteral("1.9.0"));

    // Matches the window to hylla.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon. The compiled-in copy covers
    // a run from build/, and needs qt6-svg's icon engine.
    app.setDesktopFileName("hylla");
    app.setWindowIcon(QIcon::fromTheme("hylla", QIcon(":/hylla.svg")));

    QQuickStyle::setStyle("Material");

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend;
    // Optional, and off unless someone turns it on: a model that reads a
    // sentence and says what it means, never a file name and never a file.
    SearchAssistant assistant;

    QQmlApplicationEngine engine;
    // The cards ask for a picture through this provider, which decodes it off
    // the GUI thread and keeps what it made.
    engine.addImageProvider(QStringLiteral("thumb"), new ThumbnailProvider);
    engine.addImageProvider(QStringLiteral("app"), new AppIconProvider);
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    // Strings the backend made itself (titles, chips, sizes in a status line)
    // are rebuilt when the language changes.
    QObject::connect(&translator, &Translator::changed, &backend, &Backend::relanguage);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("assistant", &assistant);
    // `hylla --quick` is the small window that drops in over what you are
    // doing: one field, the matches, gone again.
    const QStringList arguments = app.arguments().mid(1);
    const bool quickSearch = arguments.contains(QStringLiteral("--quick"));
    const int saveIdx = arguments.indexOf(QStringLiteral("--chooser-save"));
    const bool chooserMode = arguments.contains(QStringLiteral("--chooser")) || saveIdx >= 0;
    const QString chooserDefaultName = (saveIdx >= 0 && saveIdx + 1 < arguments.size()) ? arguments.at(saveIdx + 1) : QString();
    engine.rootContext()->setContextProperty("chooserSaveMode", saveIdx >= 0);
    engine.rootContext()->setContextProperty("chooserDefaultName", chooserDefaultName);
    engine.load(chooserMode ? QUrl("qrc:/ChooserWindow.qml")
                            : quickSearch ? QUrl("qrc:/QuickWindow.qml") : QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst())) {
        window->installEventFilter(new PinchWatcher(&backend));
    }

    // `hylla ~/Downloads` opens that folder, the way a file manager called
    // from a terminal is expected to, and `hylla --query "pdf over 5 mb"`
    // starts on a search.
    for (int i = 0; i < arguments.size(); ++i) {
        if (arguments[i] == QLatin1String("--query") && i + 1 < arguments.size()) {
            backend.setQuery(arguments[++i]);
            continue;
        }
        if (arguments[i] == QLatin1String("--section") && i + 1 < arguments.size()) {
            const QString section = arguments[++i];
            QTimer::singleShot(0, &backend, [&backend, section] { backend.setSection(section); });
            continue;
        }
        if (arguments[i].startsWith(QLatin1Char('-')))
            continue;
        const QString path = arguments[i];
        QTimer::singleShot(0, &backend, [&backend, path] { backend.navigate(path); });
    }

    // `omarchy agent look app` runs the app offscreen with these set, to see
    // the window without a display: size it to OMARCHY_LOOK_SIZE when given,
    // press the keys in OMARCHY_LOOK_KEYS through the window's Shortcuts,
    // save it once it has settled, and quit.
    if (const QString shot = qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT"); !shot.isEmpty()) {
        const QStringList size = qEnvironmentVariable("OMARCHY_LOOK_SIZE").split('x');
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()); window && size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        const QStringList keys = qEnvironmentVariable("OMARCHY_LOOK_KEYS").split(' ', Qt::SkipEmptyParts);
        for (int i = 0; i < keys.size(); ++i) {
            QTimer::singleShot(800 + i * 300, &app, [&engine, key = QKeySequence(keys[i])] {
                for (QObject *shortcut : engine.rootObjects().constFirst()->findChildren<QObject *>()) {
                    if (qstrcmp(shortcut->metaObject()->className(), "QQuickShortcut") == 0
                        && shortcut->property("enabled").toBool()
                        && QKeySequence(shortcut->property("sequence").toString()) == key) {
                        QMetaObject::invokeMethod(shortcut, "activated");
                        break;
                    }
                }
            });
        }
        const int delay = qEnvironmentVariableIsSet("OMARCHY_LOOK_DELAY_MS") ? qEnvironmentVariableIntValue("OMARCHY_LOOK_DELAY_MS") : 1500;
        QTimer::singleShot(800 + keys.size() * 300 + delay, &app, [&engine, shot] {
            if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
                window->grabWindow().save(shot);
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
