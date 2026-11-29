import QtQuick

// Only animation state: the material's bounds morph, never its text or controls.
Item {
    id: motion
    property bool expanded: false
    property bool reducedMotion: false
    property real progress: expanded ? 1 : 0
    readonly property real extent: Math.max(0, progress)
    readonly property real tail: Math.min(1, extent / 0.1)
    readonly property real surfaceOpacity: reducedMotion ? Math.min(1, extent) : tail * tail * (3 - 2 * tail)
    readonly property bool animating: spring.running || fade.running
    readonly property bool active: expanded || spring.running || fade.running || progress > 0.001
    property real contentOpacity: expanded ? 1 : 0
    Behavior on progress { animation: motion.reducedMotion ? fade : spring }
    SpringAnimation {
        id: spring
        spring: 5; damping: 0.45
        mass: 1
        epsilon: 0.003
    }
    NumberAnimation { id: fade; duration: 100; easing.type: Easing.OutCubic }
    Behavior on contentOpacity {
        SequentialAnimation {
            PauseAnimation { duration: motion.expanded && !motion.reducedMotion ? 70 : 0 }
            NumberAnimation { duration: motion.expanded ? 120 : 60; easing.type: Easing.OutCubic }
        }
    }
}
