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
    readonly property int radius: theme.radius
    readonly property int smallRadius: Math.min(6, theme.radius)
}
