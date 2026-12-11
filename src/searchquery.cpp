#include "searchquery.h"

#include <QCoreApplication>
#include <QRegularExpression>
#include <QSet>

namespace {

// A class only to borrow QObject's tr(), so each label is a literal a catalog
// can find, counted strings included.
class SearchStrings {
    Q_DECLARE_TR_FUNCTIONS(SearchQuery)
};

// `words` is the part of the query this chip was read from, so taking the chip
// back out can take those words out of the field too.
QVariantMap chip(const QString &kind, const QString &label, const QString &words) {
    return {{QStringLiteral("kind"), kind}, {QStringLiteral("label"), label}, {QStringLiteral("words"), words}};
}

const QSet<QString> &fillerWords() {
    static const QSet<QString> words{
        "files", "file", "filer", "fil", "the", "a", "an", "all", "alle", "any", "show", "vis", "meg", "me", "my", "mine",
        "of", "type", "kind", "sort", "with", "med", "that", "som", "is", "are", "er", "and", "og", "or", "eller",
        "saved", "lagret", "those", "these", "disse", "last", "seen", "from", "fra", "since", "siden", "in", "i",
        "der", "som", "vis", "meg", "mine", "mitt", "min",
    };
    return words;
}

bool isFiller(const QString &word) {
    return word.size() <= 1 || fillerWords().contains(word);
}

qint64 parseSize(qint64 number, const QString &unit) {
    const QString u = unit.toLower();
    if (u.startsWith(QLatin1Char('k')))
        return number * 1000;
    if (u.startsWith(QLatin1Char('g')))
        return number * 1000 * 1000 * 1000;
    if (u.startsWith(QLatin1Char('t')))
        return number * 1000 * 1000 * 1000 * 1000;
    if (u == QLatin1String("b"))
        return number;
    return number * 1000 * 1000; // "over 5" on its own means megabytes
}

QString dateLabel(const char *key) {
    const QString name = QString::fromLatin1(key);
    if (name == QLatin1String("today"))
        return SearchStrings::tr("Today");
    if (name == QLatin1String("yesterday"))
        return SearchStrings::tr("Yesterday");
    if (name == QLatin1String("week"))
        return SearchStrings::tr("This week");
    if (name == QLatin1String("month"))
        return SearchStrings::tr("This month");
    return SearchStrings::tr("This year");
}

QString sizeLabel(bool atLeast, qint64 bytes) {
    return (atLeast ? SearchStrings::tr("Over %1") : SearchStrings::tr("Under %1")).arg(humanSize(bytes));
}

// The one word a person types for a kind, in the languages this packs
// translations for, and the category it stands for.
struct TypeWord {
    const char *word;
    Category category;
    const char *suffixes; // empty: the whole category
};

const TypeWord typeWords[] = {
    {"image", Category::Images, ""},
    {"images", Category::Images, ""},
    {"photo", Category::Images, ""},
    {"photos", Category::Images, ""},
    {"picture", Category::Images, ""},
    {"pictures", Category::Images, ""},
    {"bilder", Category::Images, ""},
    {"bilde", Category::Images, ""},
    {"foto", Category::Images, ""},
    {"fotos", Category::Images, ""},
    {"billeder", Category::Images, ""},
    {"video", Category::Videos, ""},
    {"videos", Category::Videos, ""},
    {"videoer", Category::Videos, ""},
    {"filmer", Category::Videos, ""},
    {"film", Category::Videos, ""},
    {"movie", Category::Videos, ""},
    {"movies", Category::Videos, ""},
    {"music", Category::Music, ""},
    {"musikk", Category::Music, ""},
    {"song", Category::Music, ""},
    {"songs", Category::Music, ""},
    {"sanger", Category::Music, ""},
    {"sang", Category::Music, ""},
    {"audio", Category::Music, ""},
    {"lyd", Category::Music, ""},
    {"lydfiler", Category::Music, ""},
    {"document", Category::Documents, ""},
    {"documents", Category::Documents, ""},
    {"docs", Category::Documents, ""},
    {"dokument", Category::Documents, ""},
    {"dokumenter", Category::Documents, ""},
    {"archive", Category::Archives, ""},
    {"archives", Category::Archives, ""},
    {"arkiv", Category::Archives, ""},
    {"arkiver", Category::Archives, ""},
    {"zip", Category::Archives, "zip"},
    {"app", Category::Apps, ""},
    {"apps", Category::Apps, ""},
    {"apper", Category::Apps, ""},
    {"program", Category::Apps, ""},
    {"programs", Category::Apps, ""},
    {"programmer", Category::Apps, ""},
    {"installer", Category::Apps, "appimage deb rpm exe msi dmg pkg run"},
    {"installers", Category::Apps, "appimage deb rpm exe msi dmg pkg run"},
    {"installasjon", Category::Apps, "appimage deb rpm exe msi dmg pkg run"},
    {"screenshot", Category::Images, ""},
    {"screenshots", Category::Images, ""},
    {"skjermbilde", Category::Images, ""},
    {"skjermbilder", Category::Images, ""},
    {"skjermdump", Category::Images, ""},
    {"spreadsheet", Category::Documents, "csv xls xlsx ods"},
    {"spreadsheets", Category::Documents, "csv xls xlsx ods"},
    {"presentation", Category::Documents, "ppt pptx odp"},
    {"presentations", Category::Documents, "ppt pptx odp"},
    {"text", Category::Documents, "txt md markdown org rst log"},
};

// Words that stand for a kind of program or file rather than for a name. A
// search for "writing" is a search for what writes, in whatever words the
// entries and file names use — English, Norwegian or Danish.
struct Concept {
    const char *words;
    const char *pattern;
};

const Concept conceptWords[] = {
    {"writing write writes wrote skrive skriver skrev skriving skrevet notat notes note notater journal dagbok",
     "\\bwrit|\\bskriv|\\bskrevet|\\bskrift|\\btekst|\\btext\\b|\\bnotat|\\bnotes?\\b|\\bjournal|\\bmarkdown|\\bword\\b"},
    {"browser browsing nettleser internett web",
     "\\bbrowser|\\bweb\\b|\\bnett|\\bchrom|\\bfirefox|\\bladybird|\\bsafari|\\bedge\\b"},
    {"terminal shell console kommando kommandolinje",
     "\\bterminal|\\bshell\\b|\\bconsole\\b|\\bkommando"},
    {"code coding kode koding programmering programmere utvikling",
     "\\bcode\\b|\\bkode\\b|\\bcoding\\b|\\bprogrammer|\\bdevelop|\\bvim\\b|\\bemacs\\b"},
    {"chat melding meldinger message messages samtale",
     "\\bchat|\\bmessage|\\bmelding|\\bslack|\\bdiscord|\\btelegram|\\bwhatsapp|\\bsignal\\b|\\bmatrix\\b"},
    {"mail email epost e-post brev",
     "\\bmail|\\bepost|\\be-post|\\boutlook|\\bthunderbird"},
    {"calendar kalender avtale avtaler",
     "\\bcalendar|\\bkalender|\\bavtale"},
    {"game games spill spillmaskin steam arcade",
     "\\bgame|\\bspill|\\bsteam\\b|\\barcade"},
    {"photo photos bilde bilder fotografi fotos redigere redigering",
     "\\bphoto|\\bfoto|\\bbilde|\\bimage\\b|\\bpaint|\\bpinta\\b|\\bgimp\\b|\\brediger"},
    {"music musikk lyd audio song sang sanger",
     "\\bmusic|\\bmusikk|\\bsong|\\bsang\\b|\\blyd\\b|\\baudio\\b|\\bplayer"},
    {"video videos film filmer klipp",
     "\\bvideo|\\bfilm|\\bklipp|\\bclip\\b|\\brecord|\\bopptak"},
    {"invoices receipt receipts bill bills faktura kvittering regning regninger",
     "\\binvoice|\\breceipt|\\bbill\\b|\\bfaktura|\\bkvittering|\\bregning|\\bbetaling|\\border"},
    {"contract contracts lease agreement avtale avtaler kontrakt leiekontrakt",
     "\\bcontract|\\blease|\\bagreement|\\bavtale|\\bkontrakt|\\bleie"},
    {"tax taxes skatt skattemelding selvangivelse mva",
     "\\btax|\\bskatt|\\bmva\\b|\\bvat\\b|\\bskatteetaten"},
    {"budget accounting regnskap budsjett økonomi okonomi expenses utgifter",
     "\\bbudget|\\bbudsjett|\\bregnskap|\\bexpense|\\butgift|\\baccount|\\bøkonomi|\\bokonomi"},
    {"resume cv søknad soknad job jobb",
     "\\bresume|\\bcv\\b|\\bsøknad|\\bsoknad|\\bcurriculum|\\bcover.?letter"},
    {"travel reise ticket tickets billett billetter flight fly hotel hotell",
     "\\btravel|\\breise|\\bticket|\\bbillett|\\bflight|\\bfly\\b|\\bhotel|\\bhotell|\\bboarding"},
    {"recipe recipes oppskrift oppskrifter mat middag",
     "\\brecipe|\\boppskrift|\\bmat\\b|\\bmiddag|\\bcook"},
};

QString categorySuffixLabel(const QStringList &suffixes, Category category) {
    if (suffixes.size() == 1)
        return suffixes.first().toUpper() + QLatin1Char('s');
    return categoryLabel(category);
}

// A bare extension, ".pdf" or "pdf", means exactly that kind of file.
bool looksLikeSuffix(const QString &word) {
    static const QRegularExpression suffixPattern(QStringLiteral("^[a-z0-9]{1,5}$"));
    return suffixPattern.match(word).hasMatch() && categoryForSuffix(word) != Category::Other;
}

} // namespace

ParsedQuery parseSearchQuery(const QString &text, const QDateTime &now) {
    ParsedQuery parsed;
    QString work = text.toLower().simplified();
    if (work.isEmpty())
        return parsed;

    // A match is cut out of the query as it is understood, so the words left
    // over are the ones that belong in the name.
    auto cut = [&work](const QRegularExpression &pattern) {
        QRegularExpressionMatch match = pattern.match(work);
        if (!match.hasMatch())
            return QRegularExpressionMatch();
        work.remove(match.capturedStart(), match.capturedLength());
        work = work.simplified();
        return match;
    };

    // "quoted words": kept together, as typed.
    static const QRegularExpression quoted(QStringLiteral("\"([^\"]+)\"|\u201c([^\u201d]+)\u201d"));
    for (int i = 0; i < 4; ++i) {
        const QRegularExpressionMatch match = quoted.match(work);
        if (!match.hasMatch())
            break;
        const QString phrase = (match.captured(1).isEmpty() ? match.captured(2) : match.captured(1)).trimmed();
        work.remove(match.capturedStart(), match.capturedLength());
        work = work.simplified();
        if (!phrase.isEmpty()) {
            parsed.filter.phrases.append(phrase);
            parsed.chips.append(chip("phrase", QStringLiteral("\u201c%1\u201d").arg(phrase), QString()));
        }
    }

    // Sizes: "over 5 mb", "større enn 10 MB", "> 1gb", "under 200 kb".
    static const QRegularExpression atLeast(
        QStringLiteral("(?:over|above|more than|bigger than|larger than|st[øo]rre enn|mer enn|over)\\s*(\\d+(?:[.,]\\d+)?)\\s*(b|kb|mb|gb|tb|k|m|g|t)?|>\\s*(\\d+(?:[.,]\\d+)?)\\s*(b|kb|mb|gb|tb|k|m|g|t)?"));
    static const QRegularExpression atMost(
        QStringLiteral("(?:under|below|less than|smaller than|mindre enn|max|maximalt)\\s*(\\d+(?:[.,]\\d+)?)\\s*(b|kb|mb|gb|tb|k|m|g|t)?|<\\s*(\\d+(?:[.,]\\d+)?)\\s*(b|kb|mb|gb|tb|k|m|g|t)?"));
    if (auto match = cut(atLeast); match.hasMatch()) {
        QString number = match.captured(1).isEmpty() ? match.captured(3) : match.captured(1);
        const QString unit = match.captured(1).isEmpty() ? match.captured(4) : match.captured(2);
        parsed.filter.minSize = parseSize(qint64(number.replace(',', '.').toDouble()), unit);
        parsed.chips.append(chip("size", sizeLabel(true, parsed.filter.minSize), match.captured(0)));
    }
    if (auto match = cut(atMost); match.hasMatch()) {
        QString number = match.captured(1).isEmpty() ? match.captured(3) : match.captured(1);
        const QString unit = match.captured(1).isEmpty() ? match.captured(4) : match.captured(2);
        parsed.filter.maxSize = parseSize(qint64(number.replace(',', '.').toDouble()), unit);
        parsed.chips.append(chip("size", sizeLabel(false, parsed.filter.maxSize), match.captured(0)));
    }
    static const QRegularExpression bigWord(QStringLiteral("\\b(big|large|huge|stor|store|stort|sv[æa]r)\\b"));
    static const QRegularExpression smallWord(QStringLiteral("\\b(small|tiny|liten|lite|sm[åa])\\b"));
    if (auto match = cut(bigWord); match.hasMatch()) {
        parsed.filter.minSize = qMax(parsed.filter.minSize, qint64(100) * 1000 * 1000);
        parsed.chips.append(chip("size", sizeLabel(true, parsed.filter.minSize), match.captured(0)));
    }
    if (auto match = cut(smallWord); match.hasMatch()) {
        parsed.filter.maxSize = parsed.filter.maxSize < 0 ? qint64(1000) * 1000 : qMin(parsed.filter.maxSize, qint64(1000) * 1000);
        parsed.chips.append(chip("size", sizeLabel(false, parsed.filter.maxSize), match.captured(0)));
    }

    // What must not be in the answer. A word that names a kind excludes that
    // kind; anything else must not appear in the name or the text.
    static const QRegularExpression excluded(
        QStringLiteral("(?:^|\\s)(?:not|no|without|ikke|uten)\\s+([\\w\u00e6\u00f8\u00e5-]+)|(?:^|\\s)-([\\w\u00e6\u00f8\u00e5-]+)"));
    for (int i = 0; i < 4; ++i) {
        const QRegularExpressionMatch match = excluded.match(work);
        if (!match.hasMatch())
            break;
        const QString word = (match.captured(1).isEmpty() ? match.captured(2) : match.captured(1)).toLower();
        work.remove(match.capturedStart(), match.capturedLength());
        work = work.simplified();
        if (word.isEmpty())
            continue;
        bool kind = false;
        for (const TypeWord &type : typeWords) {
            if (word != QLatin1String(type.word))
                continue;
            parsed.filter.categoriesNot.insert(int(type.category));
            kind = true;
            parsed.chips.append(chip("not", SearchStrings::tr("Not %1").arg(categoryLabel(type.category)), word));
            break;
        }
        if (!kind) {
            parsed.filter.textNot.append(word);
            parsed.chips.append(chip("not", SearchStrings::tr("Not %1").arg(word), word));
        }
    }

    // Ages, from a word to the range of times it means. `now` is a parameter so
    // a test can pin it.
    const QDate today = now.date();
    const QDateTime startOfToday(today, QTime(0, 0));
    auto setRange = [&parsed](const QDateTime &from, const QDateTime &to = {}) {
        parsed.filter.after = from.toMSecsSinceEpoch();
        parsed.filter.before = to.isValid() ? to.toMSecsSinceEpoch() : 0;
    };
    struct DateWord {
        const char *pattern;
        const char *words;
        int days;      // how far back the range starts, 0 for a fixed range
        bool wholeDay; // today, yesterday: clamped to the day
    };
    const DateWord dateWords[] = {
        {"\\b(today|i dag|idag|i\\s?dags?)\\b", "today", 0, true},
        {"\\b(yesterday|i g[åa]r|ig[åa]r)\\b", "yesterday", 1, true},
        {"\\b(this week|denne (uka|uken)|denne ugen|siste uke|forrige uke|last week|past week)\\b", "week", 7, false},
        {"\\b(this month|denne m[åa]neden|denne m[åa]ned|last month|forrige m[åa]ned|siste m[åa]ned|past month)\\b",
         "month", 31, false},
        {"\\b(this year|i [åa]r|siste [åa]r|last year|i fjor|forrige [åa]r|past year)\\b", "year", 365, false},
    };
    static const QVector<QRegularExpression> dateRegexes = [&] {
        QVector<QRegularExpression> list;
        for (const DateWord &word : dateWords)
            list.append(QRegularExpression(QString::fromUtf8(word.pattern), QRegularExpression::CaseInsensitiveOption));
        return list;
    }();
    for (int i = 0; i < dateRegexes.size(); ++i) {
        const DateWord &word = dateWords[i];
        const QRegularExpressionMatch match = cut(dateRegexes[i]);
        if (!match.hasMatch())
            continue;
        if (word.wholeDay) {
            const QDateTime from = startOfToday.addDays(-word.days);
            setRange(from, from.addDays(1));
        } else {
            setRange(now.addDays(-word.days));
        }
        parsed.chips.append(chip("date", dateLabel(word.words), match.captured(0)));
        break;
    }
    static const QRegularExpression olderThanRe(QStringLiteral("(?:older than|eldre enn|mer enn)\\s*(\\d+)\\s*(day|days|dager|dagar|week|weeks|uke|uker|month|months|m[åa]ned|m[åa]neder|year|years|[åa]r)"));
    if (auto match = cut(olderThanRe); match.hasMatch()) {
        const int count = match.captured(1).toInt();
        const QString unit = match.captured(2);
        int days = count;
        if (unit.startsWith(QLatin1Char('w')) || unit.startsWith(QStringLiteral("uke")))
            days = count * 7;
        else if (unit.startsWith(QStringLiteral("m")))
            days = count * 31;
        else if (unit.startsWith(QStringLiteral("y")) || unit == QStringLiteral("år") || unit.startsWith(QStringLiteral("år"))
                 || unit.startsWith(QStringLiteral("aar")))
            days = count * 365;
        parsed.filter.before = now.addDays(-days).toMSecsSinceEpoch();
        parsed.chips.append(chip("date", SearchStrings::tr("Older than %n days", "", days), match.captured(0)));
    }
    static const QRegularExpression agoRe(QStringLiteral("\\b(\\d+)\\s*(day|days|dager|dag|week|weeks|uke|uker|month|months|m\u00e5ned|m\u00e5neder)\\s+(?:ago|siden)\\b"));
    if (auto match = cut(agoRe); match.hasMatch()) {
        int days = match.captured(1).toInt();
        const QString unit = match.captured(2);
        if (unit.startsWith(QLatin1Char('w')) || unit.startsWith(QStringLiteral("uke")))
            days *= 7;
        else if (unit.startsWith(QLatin1Char('m')))
            days *= 31;
        setRange(now.addDays(-days), now.addDays(-days).addDays(1));
        parsed.chips.append(chip("date", SearchStrings::tr("%n days ago", "", days), match.captured(0)));
    }
    static const QRegularExpression yearRe(QStringLiteral("\\b(?:in|from|fra|i|siden|since)\\s+(20\\d\\d)\\b"));
    if (auto match = cut(yearRe); match.hasMatch()) {
        const int year = match.captured(1).toInt();
        setRange(QDateTime(QDate(year, 1, 1), QTime(0, 0)), QDateTime(QDate(year + 1, 1, 1), QTime(0, 0)));
        parsed.chips.append(chip("date", QString::number(year), match.captured(0)));
    }
    static const QRegularExpression fromSourceRe(QStringLiteral("\\bfrom\\s+([a-z0-9][a-z0-9.-]*\\.[a-z]{2,}|gmail|slack|github|chatgpt|drive|dropbox|whatsapp|telegram|x|twitter|figma|canva)\\b"));
    if (auto match = cut(fromSourceRe); match.hasMatch()) {
        parsed.filter.sources = {match.captured(1)};
        parsed.chips.append(chip("source", SearchStrings::tr("From %1").arg(match.captured(1)), match.captured(0)));
    }

    // "in Downloads", "på skrivebordet": a folder by the name people call it.
    static const QRegularExpression inFolder(
        QStringLiteral("(?:^|\\s)(?:in|inside|from the|i|p\u00e5|fra)\\s+(downloads?|nedlastinger|documents?|dokumenter|pictures?|bilder|photos?|videos?|videoer|music|musikk|desktop|skrivebord(?:et)?)(?:\\s|$)"));
    if (auto match = cut(inFolder); match.hasMatch()) {
        static const QHash<QString, QString> folders{
            {"download", "Download"}, {"downloads", "Download"}, {"nedlastinger", "Download"},
            {"document", "Documents"}, {"documents", "Documents"}, {"dokumenter", "Documents"},
            {"picture", "Pictures"}, {"pictures", "Pictures"}, {"bilder", "Pictures"}, {"photo", "Pictures"}, {"photos", "Pictures"},
            {"video", "Videos"}, {"videos", "Videos"}, {"videoer", "Videos"},
            {"music", "Music"}, {"musikk", "Music"},
            {"desktop", "Desktop"}, {"skrivebord", "Desktop"}, {"skrivebordet", "Desktop"},
        };
        const QString word = match.captured(1).toLower();
        if (folders.contains(word)) {
            parsed.filter.folderContains = folders.value(word);
            parsed.chips.append(chip("folder", SearchStrings::tr("In %1").arg(folders.value(word)), match.captured(0)));
        }
    }

    // Kinds: a word per category, or an extension on its own.
    QStringList words = work.split(QLatin1Char(' '), Qt::SkipEmptyParts);
    for (int i = 0; i < words.size(); ++i) {
        QString word = words[i];
        if (word.startsWith(QLatin1Char('.')))
            word.remove(0, 1);
        // "pdfs" and "bilder" are the words people type for a kind, so a
        // trailing s is tried as well as the word itself.
        QString candidate = word;
        bool matched = false;
        for (int attempt = 0; attempt < 2 && !matched; ++attempt) {
            for (const TypeWord &type : typeWords) {
                if (candidate != QLatin1String(type.word))
                    continue;
                const bool screenshotWord = type.category == Category::Images
                    && (candidate == "screenshot" || candidate == "screenshots" || candidate == "skjermbilde"
                        || candidate == "skjermbilder" || candidate == "skjermdump");
                if (parsed.filter.categories.isEmpty()) {
                    parsed.filter.categories = {int(type.category)};
                    if (screenshotWord)
                        parsed.filter.screenshotsOnly = true;
                    if (const QStringList suffixes = QString::fromLatin1(type.suffixes).split(' ', Qt::SkipEmptyParts);
                        !suffixes.isEmpty())
                        parsed.filter.suffixes = suffixes;
                    parsed.chips.append(chip("type", categorySuffixLabel(parsed.filter.suffixes, type.category), words[i]));
                }
                matched = true;
                words[i].clear();
                break;
            }
            if (!matched && looksLikeSuffix(candidate)) {
                if (parsed.filter.categories.isEmpty()) {
                    parsed.filter.suffixes = {candidate};
                    parsed.filter.categories = {int(categoryForSuffix(candidate))};
                    parsed.chips.append(chip("type", candidate.toUpper(), words[i]));
                }
                matched = true;
                words[i].clear();
            }
            if (!matched && candidate.endsWith(QLatin1Char('s')) && candidate.size() > 3)
                candidate.chop(1);
            else
                break;
        }
    }

    // Pre-parsed concept lookup table (compiled once).
    static const QHash<QString, QRegularExpression> conceptMap = [] {
        QHash<QString, QRegularExpression> map;
        for (const Concept &item : conceptWords) {
            const QRegularExpression rx(QString::fromUtf8(item.pattern));
            for (const QString &w : QString::fromUtf8(item.words).split(QLatin1Char(' '), Qt::SkipEmptyParts))
                map.insert(w, rx);
        }
        return map;
    }();
    for (int i = 0; i < words.size(); ++i) {
        const QString word = words[i];
        if (word.isEmpty())
            continue;
        const auto it = conceptMap.constFind(word);
        if (it == conceptMap.constEnd())
            continue;
        parsed.filter.hints.append(it.value());
        parsed.chips.append(chip("concept", word, word));
        words[i].clear();
    }

    // "largest", "oldest": how the answer should be ordered.
    static const struct {
        const char *word;
        const char *key;
        int descending;
    } sorts[] = {
        {"largest", "size", 1}, {"biggest", "size", 1}, {"største", "size", 1}, {"størst", "size", 1},
        {"smallest", "size", 0}, {"minste", "size", 0},
        {"oldest", "date", 0}, {"eldste", "date", 0},
        {"newest", "date", 1}, {"nyeste", "date", 1}, {"latest", "date", 1},
    };
    for (int i = 0; i < words.size(); ++i) {
        if (words[i].isEmpty())
            continue;
        for (const auto &sort : sorts) {
            if (words[i] != QString::fromUtf8(sort.word))
                continue;
            parsed.sortKey = QString::fromLatin1(sort.key);
            parsed.sortDescending = sort.descending;
            const QString label = parsed.sortKey == QLatin1String("size")
                ? (sort.descending ? SearchStrings::tr("Largest first") : SearchStrings::tr("Smallest first"))
                : (sort.descending ? SearchStrings::tr("Newest first") : SearchStrings::tr("Oldest first"));
            parsed.chips.append(chip("sort", label, words[i]));
            words[i].clear();
            break;
        }
    }

    QStringList names;
    for (const QString &word : words)
        if (!word.isEmpty() && !isFiller(word))
            names.append(word);
    if (!names.isEmpty()) {
        parsed.filter.text = names.join(QLatin1Char(' '));
        parsed.chips.append(chip("text", names.join(QLatin1Char(' ')), names.join(QLatin1Char(' '))));
    }
    return parsed;
}
