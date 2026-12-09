import QtQuick
import QtQuick.Controls

import "style"

// A menu row that shows the pointer: the desktop's own menu highlight is not
// visible against a themed popup, so the row draws its own.
MenuItem {
    id: control

    implicitHeight: 30
    padding: 0

    contentItem: Text {
        leftPadding: 14
        rightPadding: 14
        text: control.text
        font.pixelSize: 12
        font.weight: control.highlighted ? Font.DemiBold : Font.Normal
        color: control.enabled ? theme.foreground : Style.muted
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        x: 4
        y: 1
        width: control.width - 8
        height: control.height - 2
        radius: Math.min(7, theme.radius)
        color: (control.highlighted || control.hovered) && control.enabled ? Style.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 90 } }
    }
}
