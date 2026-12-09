import QtQuick
import QtQuick.Controls

import "style"

// A hairline, not a groove: enough to group, quiet enough to ignore.
MenuSeparator {
    id: control

    topPadding: 3
    bottomPadding: 3

    contentItem: Rectangle {
        implicitHeight: 1
        color: Style.hairline
    }
}
