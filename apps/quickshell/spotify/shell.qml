//@ pragma UseQApplication

// Reuse the lock-screen renderer, including its artwork, type and controls.
// Only the transparent interactive targets live here. Rendering runs in a
// child process while open, never on the Qt thread or in the background.
import QtQuick
import Quickshell
import "shared"
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Mpris

ShellRoot {
    id: root

    readonly property int cardWidth: 400
    readonly property int cardHeight: 180
    readonly property int leftOffset: 330
    property bool shown: false
    property real reveal: shown ? 1 : 0
    property string cardSource: ""
    property bool refreshPending: false
    property int revision: 0
    Behavior on reveal { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }

    readonly property var player: {
        const players = Mpris.players.values;
        for (let i = 0; i < players.length; i++) {
            const p = players[i];
            if ((p.dbusName || "").toLowerCase().indexOf("spotify") !== -1
                    || (p.identity || "").toLowerCase().indexOf("spotify") !== -1) return p;
        }
        return null;
    }
    readonly property real trackLength: player && player.lengthSupported && player.length > 0
        ? player.length : 0

    function refresh() {
        if (!shown) return;
        if (renderer.running) refreshPending = true;
        else renderer.running = true;
    }
    onShownChanged: {
        if (shown) {
            cardSource = "";
            refresh();
        } else refreshPending = false;
    }
    onPlayerChanged: refresh()

    Process {
        id: renderer
        command: ["luajit", Quickshell.shellPath("../../../scripts/lockscreen-spotify.lua"), "render"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path && root.shown) {
                    root.revision++;
                    root.cardSource = "file://" + path + "?revision=" + root.revision;
                }
            }
        }
        onExited: {
            if (root.refreshPending && root.shown) {
                root.refreshPending = false;
                refreshSoon.restart();
            }
        }
    }
    Timer {
        id: refreshSoon
        interval: 30
        onTriggered: root.refresh()
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.shown
        onTriggered: root.refresh()
    }
    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onTrackChanged() { root.refresh() }
        function onIsPlayingChanged() { root.refresh() }
        function onShuffleChanged() { root.refresh() }
        function onLoopStateChanged() { root.refresh() }
    }

    IpcHandler {
        target: "spotify"
        function toggle(): void { root.shown = !root.shown }
        function open(): void { root.shown = true }
        function close(): void { root.shown = false }
        function isOpen(): bool { return root.shown }
    }

    PanelWindow {
        id: panel
        visible: root.shown || root.reveal > 0
        color: "transparent"
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "hypr-spotify"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        onVisibleChanged: if (visible) keys.forceActiveFocus()

        MouseArea {
            anchors.fill: parent
            onClicked: root.shown = false
        }
        Item {
            id: keys
            focus: true
            Keys.onEscapePressed: root.shown = false
        }
        Item {
            anchors.fill: parent
            anchors.topMargin: Theme.barHeight
            clip: true
            Item {
                id: card
                x: Math.max(0, Math.min(root.leftOffset, parent.width - width))
                y: -(1 - root.reveal) * height
                width: root.cardWidth
                height: root.cardHeight
                enabled: root.shown
                MouseArea { anchors.fill: parent }

                Rectangle {
                    anchors.fill: parent
                    radius: 28 * 2 / 3
                    topLeftRadius: 0
                    topRightRadius: 0
                    color: "#15121a"
                    visible: !root.player || artwork.status !== Image.Ready
                    Text {
                        anchors.centerIn: parent
                        text: root.player ? "Loading Spotify…" : "Spotify is not running"
                        color: "#efdcff"
                        font.family: "Noto Sans"
                        font.pixelSize: 14
                    }
                }
                Image {
                    id: artwork
                    anchors.fill: parent
                    source: root.cardSource
                    cache: false
                    asynchronous: true
                    retainWhileLoading: true
                    smooth: true
                }
                Item {
                    width: 600
                    height: 270
                    // Match the popup content translation in the shared SVG.
                    y: -80 * root.cardWidth / 600
                    scale: root.cardWidth / 600
                    transformOrigin: Item.TopLeft
                    MouseArea {
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        x: 501; y: 142; width: 60; height: 60
                        enabled: root.player !== null && root.player.canTogglePlaying
                        onClicked: root.player.togglePlaying()
                    }
                    MouseArea {
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        x: 16; y: 255; width: 48; height: 44
                        enabled: root.player !== null && root.player.canGoPrevious
                        onClicked: root.player.previous()
                    }
                    MouseArea {
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        x: 392; y: 255; width: 48; height: 44
                        enabled: root.player !== null && root.player.canGoNext
                        onClicked: root.player.next()
                    }
                    MouseArea {
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        x: 465; y: 255; width: 44; height: 44
                        enabled: root.player !== null && root.player.shuffleSupported
                        onClicked: root.player.shuffle = !root.player.shuffle
                    }
                    MouseArea {
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        x: 532; y: 255; width: 44; height: 44
                        enabled: root.player !== null && root.player.loopSupported
                        onClicked: root.player.loopState = root.player.loopState === MprisLoopState.Track
                            ? MprisLoopState.None : MprisLoopState.Track
                    }
                    MouseArea {
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        x: 102; y: 262; width: 250; height: 30
                        enabled: root.player !== null && root.player.canSeek && root.trackLength > 0
                        onPressed: mouse => seekTo(mouse.x)
                        onPositionChanged: mouse => { if (pressed) seekTo(mouse.x) }
                        onReleased: root.refresh()
                        function seekTo(x) {
                            root.player.position = Math.min(1, Math.max(0, x / width)) * root.trackLength;
                        }
                    }
                }
            }
        }
    }
}
