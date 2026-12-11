#include "assistant.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTimer>
#include <QStandardPaths>
#include <QUrl>

namespace {

QString openRouterUrl() {
    return QStringLiteral("https://openrouter.ai/api/v1/chat/completions");
}

QString localUrl() {
    return QStringLiteral("http://127.0.0.1:11434/v1/chat/completions");
}

// What the model is told: the grammar of the filter, and the sentence. Never
// a file, a path, or anything read out of one.
QString instructions() {
    return QStringLiteral(
        "You turn one sentence into a JSON object for a file manager's filter over the user's own files. "
        "Answer with JSON only, no prose, using any of these keys that the sentence means:\n"
        "  categories: array of images, videos, music, documents, archives, apps\n"
        "  extensions: array of lowercase file extensions without a dot\n"
        "  words: array of words to find in a file name or its text\n"
        "  notWords: array of words a match must not contain\n"
        "  minBytes, maxBytes: integers\n"
        "  modifiedAfterDays, modifiedBeforeDays: integers, counted back from today\n"
        "  sources: array of host names a download came from\n"
        "  screenshotsOnly: boolean\n"
        "  sort: size, date or name; sortDescending: boolean\n"
        "  explanation: one short sentence, in the language of the sentence\n"
        "Today is %1. Leave out every key the sentence does not name. The sentence follows.\n");
}

} // namespace

SearchAssistant::SearchAssistant(QSettings *settings, QObject *parent) : QObject(parent) {
    m_settings = settings ? settings
                          : new QSettings(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation)
                                              + QStringLiteral("/settings.ini"),
                                          QSettings::IniFormat, this);
    m_provider = m_settings->value(QStringLiteral("searchAssistant/provider"), QStringLiteral("off")).toString();
    if (m_provider != QLatin1String("openrouter") && m_provider != QLatin1String("local"))
        m_provider = QStringLiteral("off");
    m_model = m_settings->value(QStringLiteral("searchAssistant/model")).toString();
    m_endpoint = m_settings->value(QStringLiteral("searchAssistant/endpoint")).toString();
    m_apiKey = m_settings->value(QStringLiteral("searchAssistant/apiKey")).toString();
    if (m_model.isEmpty())
        m_model = m_provider == QLatin1String("local") ? QStringLiteral("llama3.1") : QStringLiteral("openai/gpt-4o-mini");
    if (m_provider == QLatin1String("local") && m_model == QLatin1String("openai/gpt-4o-mini"))
        m_model = QStringLiteral("llama3.1");
    m_timeout = new QTimer(this);
    m_timeout->setSingleShot(true);
    m_timeout->setInterval(25000);
    connect(m_timeout, &QTimer::timeout, this, [this] {
        if (m_reply)
            m_reply->abort();
    });
}

void SearchAssistant::setProvider(const QString &provider) {
    if (provider != QLatin1String("off") && provider != QLatin1String("openrouter") && provider != QLatin1String("local"))
        return;
    if (m_provider == provider)
        return;
    m_provider = provider;
    if (m_model.isEmpty() || m_model == QLatin1String("llama3.1") || m_model == QLatin1String("openai/gpt-4o-mini"))
        m_model = provider == QLatin1String("local") ? QStringLiteral("llama3.1") : QStringLiteral("openai/gpt-4o-mini");
    m_settings->setValue(QStringLiteral("searchAssistant/provider"), m_provider);
    m_settings->setValue(QStringLiteral("searchAssistant/model"), m_model);
    emit changed();
}

void SearchAssistant::setModel(const QString &model) {
    if (m_model == model)
        return;
    m_model = model;
    m_settings->setValue(QStringLiteral("searchAssistant/model"), m_model);
    emit changed();
}

void SearchAssistant::setEndpoint(const QString &endpoint) {
    if (m_endpoint == endpoint)
        return;
    m_endpoint = endpoint;
    m_settings->setValue(QStringLiteral("searchAssistant/endpoint"), m_endpoint);
    emit changed();
}

void SearchAssistant::setApiKey(const QString &key) {
    m_apiKey = key.trimmed();
    m_settings->setValue(QStringLiteral("searchAssistant/apiKey"), m_apiKey);
    emit changed();
}

void SearchAssistant::clearApiKey() {
    setApiKey({});
}

void SearchAssistant::cancel() {
    if (m_reply) {
        m_reply->abort();
        m_reply = nullptr;
    }
    m_timeout->stop();
    if (m_busy) {
        m_busy = false;
        emit changed();
    }
}

void SearchAssistant::interpret(const QString &sentence) {
    if (!enabled() || sentence.trimmed().isEmpty() || m_busy)
        return;
    if (m_provider == QLatin1String("openrouter") && m_apiKey.isEmpty()) {
        emit failed(tr("Smart search needs an OpenRouter key"));
        return;
    }

    QJsonArray messages;
    messages.append(QJsonObject{{QStringLiteral("role"), QStringLiteral("system")},
                                {QStringLiteral("content"), instructions().arg(QDate::currentDate().toString(Qt::ISODate))}});
    messages.append(QJsonObject{{QStringLiteral("role"), QStringLiteral("user")}, {QStringLiteral("content"), sentence}});
    const QJsonObject body{
        {QStringLiteral("model"), m_model},
        {QStringLiteral("messages"), messages},
        {QStringLiteral("temperature"), 0},
        {QStringLiteral("max_tokens"), 400},
        {QStringLiteral("response_format"), QJsonObject{{QStringLiteral("type"), QStringLiteral("json_object")}}},
        {QStringLiteral("stream"), false},
    };

    QNetworkRequest request(QUrl(m_endpoint.isEmpty()
                                     ? (m_provider == QLatin1String("local") ? localUrl() : openRouterUrl())
                                     : m_endpoint));
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    request.setTransferTimeout(25000);
    if (!m_apiKey.isEmpty())
        request.setRawHeader("Authorization", "Bearer " + m_apiKey.toUtf8());
    if (m_provider == QLatin1String("openrouter")) {
        request.setRawHeader("HTTP-Referer", "https://github.com/trollieske/hylla");
        request.setRawHeader("X-Title", "Hylla");
    }

    m_busy = true;
    emit changed();
    m_timeout->start();
    m_reply = m_network.post(request, QJsonDocument(body).toJson(QJsonDocument::Compact));
    connect(m_reply, &QNetworkReply::finished, this, [this] {
        auto *reply = m_reply;
        m_reply = nullptr;
        m_timeout->stop();
        const QByteArray body = reply->readAll();
        const QString error = reply->error() == QNetworkReply::NoError ? QString() : reply->errorString();
        reply->deleteLater();
        finish(error.isEmpty(), body, error);
    });
}

void SearchAssistant::finish(bool ok, const QByteArray &body, const QString &error) {
    m_busy = false;
    emit changed();
    if (!ok) {
        emit failed(error.isEmpty() ? tr("The model didn't answer") : error);
        return;
    }

    // The answer is a chat completion whose message holds the JSON.
    QString content = QString::fromUtf8(body);
    const QJsonObject root = QJsonDocument::fromJson(body).object();
    if (root.contains(QStringLiteral("choices"))) {
        const QJsonArray choices = root.value(QStringLiteral("choices")).toArray();
        if (choices.isEmpty()) {
            emit failed(tr("The model didn't answer"));
            return;
        }
        content = choices.first()
                      .toObject()
                      .value(QStringLiteral("message"))
                      .toObject()
                      .value(QStringLiteral("content"))
                      .toString();
    }

    QString explanation;
    const QVariantMap filter = filterFromAnswer(content.toUtf8(), &explanation);
    if (filter.isEmpty()) {
        emit failed(tr("The model didn't say anything this could use"));
        return;
    }
    emit understood(filter, explanation);
}

QVariantMap SearchAssistant::filterFromAnswer(const QByteArray &answer, QString *explanation) {
    // Models like to wrap JSON in a sentence or a code fence; the object is
    // what matters, so it is dug out rather than trusted to be the whole.
    const QString text = QString::fromUtf8(answer);
    const int start = text.indexOf(QLatin1Char('{'));
    const int end = text.lastIndexOf(QLatin1Char('}'));
    if (start < 0 || end <= start)
        return {};
    QJsonParseError error;
    const QJsonObject object = QJsonDocument::fromJson(text.mid(start, end - start + 1).toUtf8(), &error).object();
    if (error.error != QJsonParseError::NoError)
        return {};

    QVariantMap filter;
    const auto strings = [](const QJsonValue &value) {
        QStringList list;
        for (const QJsonValue &item : value.toArray())
            if (item.isString() && !item.toString().trimmed().isEmpty())
                list.append(item.toString().trimmed());
        return list;
    };

    QStringList categories;
    for (const QString &name : strings(object.value(QStringLiteral("categories")))) {
        const QString key = name.toLower();
        if (QStringList{"images", "videos", "music", "documents", "archives", "apps", "other"}.contains(key))
            categories.append(key);
    }
    if (!categories.isEmpty())
        filter.insert(QStringLiteral("categories"), categories);
    if (const QStringList extensions = strings(object.value(QStringLiteral("extensions"))); !extensions.isEmpty())
        filter.insert(QStringLiteral("extensions"), extensions);
    if (const QStringList words = strings(object.value(QStringLiteral("words"))); !words.isEmpty())
        filter.insert(QStringLiteral("words"), words);
    if (const QStringList notWords = strings(object.value(QStringLiteral("notWords"))); !notWords.isEmpty())
        filter.insert(QStringLiteral("notWords"), notWords);
    if (const QStringList sources = strings(object.value(QStringLiteral("sources"))); !sources.isEmpty())
        filter.insert(QStringLiteral("sources"), sources);
    if (object.value(QStringLiteral("screenshotsOnly")).toBool())
        filter.insert(QStringLiteral("screenshotsOnly"), true);
    if (object.contains(QStringLiteral("minBytes")) && object.value(QStringLiteral("minBytes")).toDouble() > 0)
        filter.insert(QStringLiteral("minBytes"), qint64(object.value(QStringLiteral("minBytes")).toDouble()));
    if (object.contains(QStringLiteral("maxBytes")) && object.value(QStringLiteral("maxBytes")).toDouble() > 0)
        filter.insert(QStringLiteral("maxBytes"), qint64(object.value(QStringLiteral("maxBytes")).toDouble()));
    if (object.contains(QStringLiteral("modifiedAfterDays")))
        filter.insert(QStringLiteral("afterDays"), object.value(QStringLiteral("modifiedAfterDays")).toInt());
    if (object.contains(QStringLiteral("modifiedBeforeDays")))
        filter.insert(QStringLiteral("beforeDays"), object.value(QStringLiteral("modifiedBeforeDays")).toInt());
    const QString sort = object.value(QStringLiteral("sort")).toString();
    if (QStringList{"size", "date", "name"}.contains(sort)) {
        filter.insert(QStringLiteral("sort"), sort);
        filter.insert(QStringLiteral("sortDescending"), object.value(QStringLiteral("sortDescending")).toBool(true));
    }
    if (explanation)
        *explanation = object.value(QStringLiteral("explanation")).toString().trimmed();
    return filter;
}
