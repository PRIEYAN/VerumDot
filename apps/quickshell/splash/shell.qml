//@ pragma UseQApplication

// A bounded, silent login overlay. Run through scripts/splash.lua so an
// unresponsive Qt decoder cannot keep a window or process alive indefinitely.
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // Start the display budget with decoded video, not decoder initialization.
    readonly property int holdMs: 12000
    readonly property int enterMs: 180
    readonly property int fadeMs: 280
    readonly property int minShowMs: 600
    readonly property int pollMs: 150
    readonly property url video: "file://" + Quickshell.shellPath("../../../assets/splash.mp4")
        .split("/").map(encodeURIComponent).join("/")

    property bool showing: false
    property bool finished: false
    property bool dismissing: false
    property bool presented: false
    property int readyScreens: 0
    property real overlayOpacity: 0
    property double startedAt: 0
    property int exitCode: 0

    IpcHandler {
        target: "splash"
        function isCovered(): bool { return root.presented && root.overlayOpacity >= 0.99 && !root.dismissing }
        function dismiss(): void { root.finish(0) }
    }

    function present() {
        if (finished || presented || readyScreens < Quickshell.screens.length) return;
        presented = true;
        startupDeadline.stop();
        startedAt = Date.now();
        console.info("splash: first frames ready");
        entrance.start();
        poll.start();
        fadeDeadline.start();
        hardDeadline.start();
    }

    function dismiss(reason) {
        if (finished || dismissing || !presented) return;
        console.info("splash: dismiss", reason);
        dismissing = true;
        poll.stop();
        entrance.stop();
        reveal.start();
    }

    function finish(code) {
        if (finished) return;
        finished = true;
        // Unmap FIRST. Stopping/clearing a MediaPlayer can block while FFmpeg
        // drains its decoder. Never put that operation before hiding windows.
        showing = false;
        exitCode = code;
        poll.stop();
        startupDeadline.stop();
        fadeDeadline.stop();
        hardDeadline.stop();
        entrance.stop();
        reveal.stop();
        unmapDelay.stop();
        console.info("splash: hidden");
        exitDelay.start();
    }

    Component.onCompleted: {
        if (finished) return;
        // Map transparent surfaces so video can render without a black flash.
        showing = true;
        startupDeadline.start();
    }

    // One overlay per connected output, all governed by the same deadline.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: panel
            required property var modelData
            property bool hasFrame: false

            function frameReady() {
                if (hasFrame || output.sourceRect.width <= 0 || root.finished) return;
                hasFrame = true;
                root.readyScreens += 1;
                root.present();
            }
            screen: modelData
            visible: root.showing
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "hypr-splash"
            WlrLayershell.keyboardFocus: root.showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: event => {
                    event.accepted = true;
                    root.finish(0);
                }
            }

            // Fade both the black background and video to reveal the desktop.
            // Fading the video alone would leave an opaque black window.
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: root.overlayOpacity
                // Composite video and backdrop once, then fade them together.
                layer.enabled: true
                MouseArea { anchors.fill: parent; enabled: root.presented }
                VideoOutput {
                    id: output
                    anchors.centerIn: parent
                    height: Math.round(Math.min(parent.width, parent.height) * 0.55)
                    width: height
                    fillMode: VideoOutput.PreserveAspectFit

                    // sourceRect is updated alongside the sink; defer until both
                    // signals have settled before revealing any output.
                    Connections {
                        target: output.videoSink
                        function onVideoFrameChanged() { Qt.callLater(panel.frameReady); }
                    }
                }
            }

            MediaPlayer {
                id: player
                source: root.video
                videoOutput: output
                loops: MediaPlayer.Infinite
                // No AudioOutput: the login animation is always silent.
                Component.onCompleted: play()
                onErrorOccurred: function(error, message) {
                    console.warn("splash: cannot play video:", message);
                    root.exitCode = 1;
                    if (root.presented) root.dismiss("video error");
                    else root.finish(1);
                }
            }
        }
    }

    // Never overlap probes; splash-ready.lua also limits its IPC call.
    Process {
        id: ready
        command: [Quickshell.shellPath("../../../scripts/splash-ready.lua")]
        onExited: function(code) {
            if (code === 0 && Date.now() - root.startedAt >= root.minShowMs)
                root.dismiss("desktop ready");
        }
    }
    Timer {
        id: startupDeadline
        interval: 1200
        onTriggered: root.finish(1)
    }
    NumberAnimation {
        id: entrance
        target: root
        property: "overlayOpacity"
        to: 1
        duration: root.enterMs
        easing.type: Easing.InOutQuad
    }
    Timer {
        id: poll
        interval: root.pollMs
        repeat: true
        onTriggered: if (!ready.running) ready.running = true
    }
    Timer {
        id: fadeDeadline
        interval: root.holdMs - root.fadeMs
        onTriggered: root.dismiss("deadline")
    }
    Timer {
        id: hardDeadline
        // Emergency only: normal cleanup follows the completed fade. A timer
        // at exactly holdMs can race the animation's final rendered frame.
        interval: root.holdMs + 250
        onTriggered: root.finish(root.exitCode)
    }
    NumberAnimation {
        id: reveal
        target: root
        property: "overlayOpacity"
        to: 0
        duration: root.fadeMs
        easing.type: Easing.InOutQuad
        onFinished: unmapDelay.start()
    }
    Timer {
        id: unmapDelay
        interval: 34
        onTriggered: root.finish(root.exitCode)
    }
    Timer {
        id: exitDelay
        interval: 25
        // Allow the unmap requests to reach Wayland before decoder teardown.
        onTriggered: Qt.exit(root.exitCode)
    }
}
