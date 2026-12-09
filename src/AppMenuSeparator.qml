import QtQuick
import QtQuick.Controls

import "style"

// A hairline, not a groove: enough to group, quiet enough to ignore.
MenuSeparator {
    id: control

    topPadding: 4
    bottomPadding: 4

    contentItem: Rectangle {
        implicitHeight: 1
        color: Style.hairline
    }
}
