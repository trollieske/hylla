import QtQuick
import QtQuick.Controls

import "style"

// A menu row that shows the pointer: the desktop's own menu highlight is not
// visible against a themed popup, so the row draws its own.
MenuItem {
    id: control

    implicitHeight: 30
    padding: 0

    // A menu row's own `hovered` is not set by the popup, so the pointer is
    // followed here instead, and the row shows it whether the keyboard or the
    // mouse is driving the menu.
    HoverHandler { id: pointer }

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
        color: control.enabled && (control.highlighted || pointer.hovered || control.down)
               ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.11)
               : "transparent"
        Behavior on color { ColorAnimation { duration: 90 } }
    }
}
