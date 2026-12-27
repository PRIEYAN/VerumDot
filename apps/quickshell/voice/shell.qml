//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "shared"
import "shared/services"

ShellRoot {
    id: root
    property bool shown: false
    property real reveal: shown ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
    property var activeScreen: Quickshell.screens[0]
    property var usage: ({cpu: 0, ramKiB: 0, swapKiB: 0, gpu: 0})
    readonly property bool recording: voice.state.phase === "recording" || voice.state.phase === "starting"
    readonly property bool working: recording || voice.state.phase === "loading" || voice.state.phase === "transcribing"
    readonly property bool waveWanted: voice.state.phase === "copied" || (!voice.state.holdReleased && (recording || voice.state.phase === "transcribing" || voice.state.phase === "done"))
    WaveMotion {
        id: waveMotion
        expanded: root.waveWanted
        reducedMotion: waveSurface.reducedMotion
    }
    property var levels: Array(32).fill(0)
    property bool editingKey: false
    onWaveWantedChanged: if (waveWanted && !appearanceProbe.running) appearanceProbe.running = true
    Process {
        id: appearanceProbe
        running: true
        command: ["luajit", Quickshell.env("HOME") + "/.config/hypr/scripts/voice-appearance.lua"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const settings = JSON.parse(text);
                    waveSurface.blurAvailable = settings.blur;
                    waveSurface.compositorMotion = settings.motion;
                } catch (e) { waveSurface.blurAvailable = false }
            }
        }
    }
    onRecordingChanged: if (recording) { levels = Array(32).fill(0); root.shown = false }
    function open() {
        const m = Hyprland.focusedMonitor;
        activeScreen = Quickshell.screens.find(s => m && s.name === m.name) || Quickshell.screens[0];
        shown = true; if (!metrics.running) metrics.running = true;
    }
    function memory(kib) { return (Number(kib || 0) / 1024).toFixed(1) + " MiB" }
    VoiceService { id: voice }
    Process {
        command: [voice.script, "meter"]
        running: root.recording
        stdout: SplitParser {
            onRead: data => {
                const value = Number(data);
                if (isFinite(value)) root.levels = root.levels.slice(1).concat([Math.max(0, Math.min(1, value))]);
            }
        }
    }
    IpcHandler {
        target: "voice"
        function isReady(): bool { return true }
        function open(): void { root.open() }
        function close(): void { root.shown = false }
        function toggle(): void { if (root.shown) root.shown = false; else root.open() }
    }
    Process {
        id: metrics
        command: [voice.script, "metrics"]
        stdout: StdioCollector { onStreamFinished: { try { root.usage = JSON.parse(text) } catch(e) {} } }
    }
    Timer { interval: 2000; running: root.shown; repeat: true; onTriggered: if (!metrics.running) metrics.running = true }
    component Button: Rectangle {
        id: button
        property string label
        property bool selected: false
        signal clicked()
        implicitWidth: text.implicitWidth + 20; implicitHeight: 30
        radius: 2; color: selected ? Theme.accent : mouse.containsMouse ? Theme.hover : Theme.tileOff
        Text { id: text; anchors.centerIn: parent; text: button.label; color: button.selected ? Theme.accentFg : Theme.fg; font.family: Theme.uiFont; font.pixelSize: 12 }
        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: button.clicked() }
    }
    component Metric: Rectangle {
        property string label
        property string value
        property bool high: false
        Layout.fillWidth: true; implicitHeight: 34
        color: Theme.tileOff
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
            Text { text: label; color: Theme.muted; Layout.fillWidth: true; font.family: Theme.uiFont; font.pixelSize: 11 }
            Text { text: value; color: high ? "#ff0000" : "#ffffff"; font.family: Theme.uiFont; font.pixelSize: 16 }
        }
    }
    PanelWindow {
        id: panel
        screen: root.activeScreen
        visible: root.shown || root.reveal > 0
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "hypr-voice"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        onVisibleChanged: if (visible) keys.forceActiveFocus()
        MouseArea { anchors.fill: parent; onClicked: root.shown = false }
        Item { id: keys; focus: true; Keys.onEscapePressed: root.shown = false }
        Item {
            anchors.fill: parent; anchors.topMargin: Theme.barHeight; clip: true
            Rectangle {
                anchors.right: parent.right
                width: 380; height: Math.min(content.implicitHeight + 28, panel.height - Theme.barHeight)
                y: -(1 - root.reveal) * height
                color: Theme.glass; border.color: Theme.edge
                enabled: root.shown
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: content
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "VoiceMog"; color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 17; font.bold: true; Layout.fillWidth: true }
                        Button { label: voice.state.enabled ? "Turn off" : "Enable"; onClicked: voice.run("toggle-session") }
                        Button { label: "×"; onClicked: root.shown = false }
                    }
                    Text { text: voice.label; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 12 }
                    Text { text: "Whisper Tiny · English · local · CPU only"; color: Theme.faint; font.family: Theme.uiFont; font.pixelSize: 11 }
                    RowLayout {
                        Button { label: "Hold 0.3s to talk"; selected: voice.state.mode !== "toggle"; onClicked: voice.run("mode", "hold") }
                        Button { label: "Press to toggle"; selected: voice.state.mode === "toggle"; onClicked: voice.run("mode", "toggle") }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "Shortcut: " + (voice.state.key || "XF86Launch2"); Layout.fillWidth: true; elide: Text.ElideRight; color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 12 }
                        Button {
                            label: root.editingKey ? "Cancel" : "Set keybinding"
                            onClicked: {
                                root.editingKey = !root.editingKey;
                                if (root.editingKey) { shortcut.text = voice.state.key || "XF86Launch2"; shortcut.forceActiveFocus(); shortcut.selectAll() }
                            }
                        }
                    }
                    RowLayout {
                        visible: root.editingKey
                        Layout.fillWidth: true
                        TextField {
                            id: shortcut
                            Layout.fillWidth: true
                            placeholderText: "SUPER + V"
                            color: Theme.fg; selectionColor: "#ffffff"; selectedTextColor: "#000000"
                            font.family: Theme.uiFont; font.pixelSize: 12
                            background: Rectangle { color: Theme.tileOff; border.color: Theme.edge }
                            onAccepted: if (!root.working && !voice.busy) voice.run("bind-key", text)
                        }
                        Button { label: voice.busy ? "Saving…" : "Save"; enabled: !root.working && !voice.busy; onClicked: voice.run("bind-key", shortcut.text) }
                    }
                    Text {
                        visible: root.editingKey || (voice.state.mode === "hold" && voice.state.key === "XF86Launch2")
                        Layout.fillWidth: true
                        text: root.editingKey ? "Type a shortcut: SUPER + V, F8, or Control_R.\nSave applies it immediately and remembers it." : "OMEN sends an immediate release. Choose another key for hold-to-talk."
                        wrapMode: Text.Wrap; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 11
                    }
                    Text { Layout.fillWidth: true; text: "Focus any text field, then use your voice key.\n" + (voice.state.mode === "toggle" ? "Press Esc or the voice key again to finish.\n" : "") + "Keep the cursor in the field while dictating."; wrapMode: Text.Wrap; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 12 }
                    Button { visible: root.working; label: "Cancel dictation"; onClicked: voice.run("cancel") }
                    Metric { label: "CPU · 100% = one core"; value: Number(root.usage.cpu || 0).toFixed(1) + "%"; high: root.usage.cpu > 95 }
                    Metric { label: "RAM"; value: root.memory(root.usage.ramKiB) }
                    Metric { label: "Swap"; value: root.memory(root.usage.swapKiB) }
                    Metric { label: "GPU"; value: "Not used" }
                    Text { Layout.fillWidth: true; text: "Off unloads the engine. Tiny stays on disk."; wrapMode: Text.Wrap; color: Theme.faint; font.family: Theme.uiFont; font.pixelSize: 11 }
                    Text { visible: !!voice.state.error; Layout.fillWidth: true; text: voice.state.error || ""; wrapMode: Text.Wrap; color: Theme.danger; textFormat: Text.PlainText; font.family: Theme.uiFont; font.pixelSize: 11 }
                }
            }
        }
    }
    // A small non-focusing layer; input continues to reach the original app.
    PanelWindow {
        id: wavePanel
        visible: waveMotion.active
        screen: {
            const m = Hyprland.focusedMonitor;
            return Quickshell.screens.find(s => m && s.name === m.name) || Quickshell.screens[0];
        }
        anchors { top: true }
        margins.top: Theme.barHeight
        implicitWidth: 212; implicitHeight: 52
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "hypr-voice-indicator"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        Item {
            anchors.fill: parent; clip: true
            WaveGlass {
                id: waveSurface
                width: reducedMotion ? 210 : 210 * waveMotion.extent
                height: reducedMotion ? 50 : 50 * waveMotion.extent
                anchors.horizontalCenter: parent.horizontalCenter
                y: reducedMotion ? -3 * (1 - waveMotion.extent) : 0
                transformOrigin: Item.Top
                opacity: waveMotion.surfaceOpacity
                enabled: root.waveWanted
                clip: true
                RowLayout {
                    width: 196; height: 36
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 7; spacing: 8
                    opacity: waveMotion.contentOpacity * Math.max(0, Math.min(1, (waveMotion.extent - 0.45) / 0.4))
                    enabled: root.waveWanted && opacity > 0.9
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Row {
                            height: 32
                            visible: root.recording || voice.state.phase === "transcribing"
                            anchors.centerIn: parent; spacing: 3
                            Repeater {
                                model: 24
                                Rectangle {
                                    required property int index
                                    width: 3
                                    height: waveSurface.reducedMotion ? 8 : 2 + (root.levels[index + 8] || 0) * 30
                                    y: (32 - height) / 2
                                    radius: 2; color: waveSurface.foreground
                                    border.width: waveSurface.reduceTransparency ? 0 : 0.5
                                    border.color: waveSurface.dark ? "#70000000" : "#70ffffff"
                                    Behavior on height { enabled: !waveSurface.reducedMotion; NumberAnimation { duration: 85 } }
                                }
                            }
                        }
                        Text {
                            visible: voice.state.phase === "copied" || voice.state.phase === "done"
                            anchors.centerIn: parent
                            text: voice.state.notice || voice.label
                            color: waveSurface.foreground; font.family: Theme.uiFont; font.pixelSize: 12
                        }
                    }
                    Controls.ToolButton {
                        id: finishButton
                        visible: root.recording; text: "×"
                        implicitWidth: 32; implicitHeight: 32
                        hoverEnabled: true
                        Accessible.name: "Finish dictation"
                        Accessible.description: "Stop recording and finish entering the dictated text"
                        contentItem: Text {
                            text: finishButton.text; color: waveSurface.foreground
                            font.pixelSize: 18
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            radius: height / 2
                            color: finishButton.down ? waveSurface.controlPressed : finishButton.hovered ? waveSurface.controlHover : "transparent"
                            border.width: finishButton.activeFocus || waveSurface.highContrast ? 1 : 0
                            border.color: waveSurface.foreground
                        }
                        onClicked: voice.run("stop")
                    }
                }
            }
        }
    }
}
