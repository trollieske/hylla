pragma Singleton

import QtQuick

// The few colors the app derives from the theme rather than takes from it:
// text that is quieter than the foreground but still readable on a light
// theme as well as a dark one, because it fades toward the background instead
// of being a fixed gray.
QtObject {
    // Secondary text: a size, a date, a folder name.
    readonly property color secondary: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.66)
    // Hints, captions and the smaller of two details.
    readonly property color muted: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.48)
    // A filled surface: a shelf card, the sidebar, the search field. A theme
    // that names no such color gets a surface lifted a little off the
    // background, rather than the background itself, which would make the
    // card invisible.
    readonly property color panel: theme.colors.lighter_background || Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.07)
    readonly property color sunken: theme.colors.dark_background || Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.035)
    // One pixel of separation that is visible on either kind of theme.
    readonly property color hairline: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.09)
    // What a row or a card under the pointer becomes.
    readonly property color hover: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.07)
    // The accent, at the strength a badge or a hero card wants.
    readonly property color accentSoft: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
    readonly property color accentHairline: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.38)
    // The desktop's own rounding, but never less than a soft corner: the app
    // reads as a set of cards rather than a spreadsheet, and a theme that
    // rounds more rounds more.
    readonly property int radius: Math.max(12, theme.radius)
    readonly property int smallRadius: Math.max(8, theme.radius)
    readonly property int chipRadius: 999

    // The color a kind of file wears, on a shelf card, in the storage mosaic
    // and in the legend: the theme's own colors, so it follows a theme switch
    // like everything else.
    function categoryColor(key) {
        if (key === "images")
            return theme.colors.blue || theme.accent;
        if (key === "videos")
            return theme.colors.magenta || theme.accent;
        if (key === "music")
            return theme.colors.cyan || theme.accent;
        if (key === "documents")
            return theme.colors.green || theme.accent;
        if (key === "archives")
            return theme.colors.orange || theme.accent;
        if (key === "apps")
            return theme.colors.red || theme.accent;
        if (key === "other")
            return theme.colors.brown || theme.colors.selection || theme.accent;
        return theme.colors.brown || theme.accent;
    }

    // Text that sits on one of those colors, dark on a light one and light on
    // a dark one, so a tile label is readable whatever the theme does.
    function onColor(color) {
        return (0.299 * color.r + 0.587 * color.g + 0.114 * color.b) > 0.55 ? "#12121a" : "#f4f2ef";
    }
}
