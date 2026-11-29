import QtQuick
import Quickshell

// Linux adaptation: one compositor-blurred material, not Apple's native glass.
Rectangle {
    id: material
    property string appearance: Quickshell.env("VERUMDOT_VOICE_APPEARANCE") || "system"
    property bool blurAvailable: true
    property bool compositorMotion: true
    readonly property var accessibilityHints: Qt.styleHints["accessibility"] || null
    // Numeric fallbacks keep older Qt versions loadable when hints are absent.
    readonly property bool highContrast: Quickshell.env("VERUMDOT_VOICE_HIGH_CONTRAST") === "1"
        || !!(accessibilityHints && accessibilityHints["contrastPreference"] === 1)
    readonly property bool reducedMotion: !compositorMotion
        || Quickshell.env("VERUMDOT_VOICE_REDUCE_MOTION") === "1"
        || !!(accessibilityHints && accessibilityHints["motionPreference"] === 1)
    readonly property bool reduceTransparency: highContrast || !blurAvailable
        || Quickshell.env("VERUMDOT_VOICE_REDUCE_TRANSPARENCY") === "1"
    readonly property bool dark: appearance === "dark" || (appearance !== "light"
        && (Qt.styleHints.colorScheme === Qt.Dark || (Qt.styleHints.colorScheme === Qt.Unknown
            && palette.window.hslLightness < 0.5)))
    readonly property color foreground: "#ffffff"
    readonly property color controlHover: dark ? "#20ffffff" : "#15000000"
    readonly property color controlPressed: dark ? "#35ffffff" : "#25000000"
    SystemPalette { id: palette; colorGroup: SystemPalette.Active }

    radius: height / 2
    color: highContrast || Quickshell.env("VERUMDOT_VOICE_REDUCE_TRANSPARENCY") === "1" ? "#000000" : "#f20a0a0a"
    border.width: highContrast ? 2 : 0.5
    border.pixelAligned: false
    border.color: "#888888"
    // A single bounded material; no decorative nested glass or custom shaders.
}
