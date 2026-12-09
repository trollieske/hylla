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

    // A popup whose background is ours has no width of its own: the style's
    // background was what used to give the menu a width. Measure the rows
    // instead, so the menu fits what is in it.
    implicitWidth: {
        let widest = 0;
        for (let i = 0; i < count; ++i) {
            const row = itemAt(i);
            if (row && row.visible)
                widest = Math.max(widest, row.implicitWidth);
        }
        return Math.max(190, widest + leftPadding + rightPadding);
    }

    background: Rectangle {
        color: theme.background
        border.width: 1
        border.color: Style.hairline
        radius: Style.radius
    }
}
