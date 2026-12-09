#pragma once

#include <QDateTime>
#include <QString>
#include <QVariantList>

#include "library.h"

// A search written the way someone would say it — "pdfs from last week over
// 5 mb" — as the filter it means, plus one chip per thing it understood, so
// the window can show how it read the query and take a part back out.
struct ParsedQuery {
    Filter filter;
    QVariantList chips;
    // "largest", "oldest": a sort the sentence asked for, empty when it
    // didn't ask for one.
    QString sortKey;
    int sortDescending = -1;
};

ParsedQuery parseSearchQuery(const QString &text, const QDateTime &now = QDateTime::currentDateTime());
