import QtQuick
import QtQuick.Shapes

import "icons.js" as Icons

// One icon, drawn from its own path so it takes the theme's color and the
// rounding of the desktop without shipping a font or a set of files.
Item {
    id: root

    property string name: ""
    property color color: theme.foreground
    property real size: 18
    property real opacity_: 1

    implicitWidth: size
    implicitHeight: size
    opacity: opacity_

    readonly property var glyph: Icons.paths[name] || Icons.paths.more

    Shape {
        width: 24
        height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        opacity: root.opacity_

        ShapePath {
            fillColor: root.color
            strokeColor: "transparent"
            strokeWidth: 0
            fillRule: root.glyph.rule === "evenodd" ? ShapePath.OddEvenFill : ShapePath.WindingFill
            PathSvg { path: root.glyph.path }
        }
    }
}
