import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

import "style"

// The popup every menu in the app uses: the theme's surface, the desktop's
// rounding, and room for the rows to sit in.
Menu {
    id: menu

    padding: 5
    Material.roundedScale: theme.radius

    background: Rectangle {
        color: theme.background
        border.width: 1
        border.color: Style.hairline
        radius: Style.radius
    }
}
