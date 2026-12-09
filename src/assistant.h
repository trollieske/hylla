#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QSettings>
#include <QVariantMap>

class QNetworkReply;
class QTimer;

// Optional: an outside model that reads a sentence and says what it means, for
// the searches the grammar doesn't cover. It is given the sentence and nothing
// else — no file names, no paths, no text from any file — and answers with a
// filter this app applies itself. Off unless someone turns it on, and pointed
// at whatever they use: OpenRouter, or a model running on this machine.
class SearchAssistant : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled NOTIFY changed)
    Q_PROPERTY(QString provider READ provider NOTIFY changed)
    Q_PROPERTY(QString model READ model NOTIFY changed)
    Q_PROPERTY(QString endpoint READ endpoint NOTIFY changed)
    Q_PROPERTY(bool hasApiKey READ hasApiKey NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)

public:
    explicit SearchAssistant(QSettings *settings = nullptr, QObject *parent = nullptr);

    bool enabled() const { return m_provider != QLatin1String("off"); }
    QString provider() const { return m_provider; }
    QString model() const { return m_model; }
    QString endpoint() const { return m_endpoint; }
    bool hasApiKey() const { return !m_apiKey.isEmpty(); }
    bool busy() const { return m_busy; }

    // Tells the model the sentence, and nowhere else.
    Q_INVOKABLE void interpret(const QString &sentence);
    Q_INVOKABLE void cancel();

    Q_INVOKABLE void setProvider(const QString &provider);
    Q_INVOKABLE void setModel(const QString &model);
    Q_INVOKABLE void setEndpoint(const QString &endpoint);
    Q_INVOKABLE void setApiKey(const QString &key);
    Q_INVOKABLE void clearApiKey();

    // The filter a JSON answer means. Static so it can be tested without a
    // network, a key or a model: the answer is the only thing that matters.
    static QVariantMap filterFromAnswer(const QByteArray &answer, QString *explanation);

signals:
    void changed();
    void understood(const QVariantMap &filter, const QString &explanation);
    void failed(const QString &message);

private:
    void finish(bool ok, const QByteArray &body, const QString &error);

    QSettings *m_settings;
    QNetworkAccessManager m_network;
    QNetworkReply *m_reply = nullptr;
    QTimer *m_timeout = nullptr;
    QString m_provider = QStringLiteral("off");
    QString m_model;
    QString m_endpoint;
    QString m_apiKey;
    bool m_busy = false;
};
