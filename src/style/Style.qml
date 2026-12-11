pragma Singleton

import QtQuick

// Derived palette and geometry for Hylla: every surface, border and tint comes
// from Omarchy's active theme so switching between dark and light themes works
// live while keeping a calm, tactile macOS-inspired hierarchy.
QtObject {
    // Text hierarchy: secondary for sizes/dates/paths, muted for captions.
    readonly property color secondary: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.68 : 0.66)
    readonly property color muted: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.50 : 0.48)

    // Layered surfaces: sidebar, cards, toolbar controls and hover fills.
    readonly property color panel: theme.colors.lighter_background || Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.045 : 0.065)
    readonly property color sunken: theme.colors.dark_background || Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.032 : 0.035)
    readonly property color control: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.055 : 0.07)
    readonly property color controlHover: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.095 : 0.115)
    readonly property color hover: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.055 : 0.065)
    readonly property color selection: theme.colors.selection || Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.16 : 0.22)

    // Crisp 1px hairlines, card borders, and subtle inner top sheen on dark themes.
    readonly property color hairline: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.10 : 0.085)
    readonly property color border: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.11 : 0.10)
    readonly property color topHighlight: theme.light ? Qt.rgba(1, 1, 1, 0.65) : Qt.rgba(1, 1, 1, 0.055)

    // Accent tints for focus rings, badges and drop targets.
    readonly property color accentSoft: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.14 : 0.18)
    readonly property color accentHairline: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.42)
    readonly property color dropFill: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.16 : 0.22)
    readonly property color danger: theme.colors.red || theme.accent
    readonly property color dangerSoft: Qt.rgba(danger.r, danger.g, danger.b, theme.light ? 0.13 : 0.18)

    // Consistent corner scale: soft even when Hyprland's rounding is 0, and
    // scales smoothly when a theme rounds windows further.
    readonly property int radius: Math.max(12, theme.radius)
    readonly property int controlRadius: Math.max(8, Math.min(12, theme.radius || 8))
    readonly property int smallRadius: Math.max(6, Math.min(10, theme.radius || 6))
    readonly property int chipRadius: 999

    // Category accent colors pulled straight from the active Omarchy theme.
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

    // Readable text color over any category swatch.
    function onColor(color) {
        return (0.299 * color.r + 0.587 * color.g + 0.114 * color.b) > 0.55 ? "#12121a" : "#f4f2ef";
    }
}
