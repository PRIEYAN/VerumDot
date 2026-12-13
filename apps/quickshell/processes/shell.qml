//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "shared"

ShellRoot {
    id: root
    property bool shown: false
    property real reveal: shown ? 1 : 0
    Behavior on reveal {
        NumberAnimation { duration: 200; easing.type: Easing.InOutCubic }
    }
    property var rows: []
    property var selected: null
    property string query: ""
    property string message: ""
    property var resources: null
    function fraction(value, total) {
        if (value === null || !total) return null;
        return value * 100 / total;
    }
    function usagePercent(metric) {
        const sample = resources;
        if (!sample) return null;
        switch (metric) {
        case "cpu": return sample.cpu;
        case "ram": return fraction(sample.ramKiB, sample.ramTotalKiB);
        case "swap": return fraction(sample.swapKiB, sample.swapTotalKiB);
        case "gpu": return sample.gpu;
        case "vram": return fraction(sample.vramMiB, sample.vramTotalMiB);
        }
        return null;
    }
    property string resourceError: ""
    property bool detailsShown: false
    property bool confirmEnd: false
    property var activeScreen: Quickshell.screens[0]
    property real popupX: 0
    readonly property string backend: Quickshell.env("HOME") + "/.config/hypr/scripts/process-tray.lua"
    readonly property var filtered: rows.filter(p => (p.name + " " + p.pid).toLowerCase().includes(query.toLowerCase()))
    function refresh() { if (!snapshot.running) snapshot.running = true }
    function open() {
        const monitor = Hyprland.focusedMonitor;
        activeScreen = Quickshell.screens.find(s => monitor && s.name === monitor.name) || Quickshell.screens[0];
        selected = null; confirmEnd = false; message = "";
        grid.currentIndex = -1;
        detailsShown = false; shown = true; refresh(); position.running = true;
    }
    function action(kind) {
        if (!selected || control.running) return;
        control.command = ["luajit", backend, kind, selected.pid, selected.token];
        message = ""; confirmEnd = false; control.running = true;
    }
    function details() {
        if (!selected || detail.running) return;
        resources = null; resourceError = ""; detailsShown = true;
        refreshDetails();
    }
    function refreshDetails() {
        if (!selected || detail.running) return;
        detail.command = ["luajit", backend, "details", selected.pid, selected.token]; detail.running = true;
    }
    function memory(kib) {
        if (kib === null || kib === undefined) return "—";
        return kib >= 1048576 ? (kib / 1048576).toFixed(2) + " GiB" : (kib / 1024).toFixed(1) + " MiB";
    }
    function icon(name) {
        const entry = DesktopEntries.applications.values.find(e => e.id.toLowerCase().includes(name.toLowerCase()) || e.name.toLowerCase() === name.toLowerCase());
        return Quickshell.iconPath(entry ? entry.icon : "application-x-executable", true);
    }
    IpcHandler {
        target: "processes"
        function isOpen(): bool { return root.shown }
        function toggle(): void { if (root.shown) root.shown = false; else root.open() }
        function open(): void { root.open() }
        function close(): void { root.shown = false }
    }
    Process {
        id: position
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const p = JSON.parse(text);
                    const m = Hyprland.focusedMonitor;
                    root.popupX = p.x - (m ? m.x : 0);
                } catch(e) { root.popupX = root.activeScreen.width - 400 }
            }
        }
    }
    Process {
        id: snapshot
        command: ["luajit", root.backend, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const incoming = JSON.parse(text);
                    // Don't replace delegates during a drag or kinetic scroll.
                    // The next periodic snapshot will catch up once it settles.
                    if (grid.moving || grid.dragging) return;
                    const offset = grid.contentY - grid.originY;
                    const byIdentity = new Map(incoming.map(p => [p.pid + ":" + p.token, p]));
                    const stable = [];
                    // Keep existing icons in order as their memory usage changes.
                    for (const previous of root.rows) {
                        const key = previous.pid + ":" + previous.token;
                        if (byIdentity.has(key)) {
                            stable.push(byIdentity.get(key));
                            byIdentity.delete(key);
                        }
                    }
                    root.rows = stable.concat(Array.from(byIdentity.values()));
                    grid.forceLayout();
                    grid.contentY = grid.originY + Math.max(0, Math.min(offset, grid.contentHeight - grid.height));
                    if (root.selected) {
                        root.selected = root.rows.find(p => p.pid === root.selected.pid && p.token === root.selected.token) || null;
                    }
                } catch(e) { root.message = "Could not read processes." }
            }
        }
    }
    Process {
        id: control
        stdout: StdioCollector { onStreamFinished: if (text.trim()) root.message = text.trim() }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) root.message = text.trim() }
        onExited: root.refresh()
    }
    Process {
        id: detail
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.resources = JSON.parse(text); root.resourceError = "" }
                catch(e) { root.resources = null; root.resourceError = "Process unavailable" }
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) { root.resources = null; root.resourceError = text.trim() } }
    }
    Timer { interval: 4000; repeat: true; running: root.shown && !root.detailsShown; onTriggered: root.refresh() }
    Timer { interval: 3000; repeat: true; running: root.shown && root.detailsShown; onTriggered: root.refreshDetails() }

    component ResourceCard: Rectangle {
        id: resourceCard
        property string label
        property string value
        property string note
        property string metric
        readonly property var usage: root.usagePercent(metric)
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: 32
        radius: 2
        color: Theme.tileOff
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
            Text { text: resourceCard.label; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 11; Layout.fillWidth: true }
            Text {
                text: resourceCard.value
                color: resourceCard.usage !== null && resourceCard.usage > 95 ? "#ff0000" : "#ffffff"
                font.family: Theme.uiFont; font.pixelSize: 18; font.weight: Font.DemiBold
            }
        }
        HoverHandler { id: resourceHover }
        ToolTip.visible: resourceHover.hovered
        ToolTip.text: note
    }
    component ActionButton: Rectangle {
        id: button
        property string label
        property bool danger: false
        signal clicked()
        implicitWidth: caption.implicitWidth + 24
        implicitHeight: 32
        radius: 2
        color: mouse.containsMouse ? Theme.hover : Theme.tileOff
        Text { id: caption; anchors.centerIn: parent; text: button.label; color: button.danger ? Theme.danger : Theme.fg; font.family: Theme.uiFont; font.pixelSize: 12 }
        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: button.clicked() }
    }
    PanelWindow {
        id: overlay
        screen: root.activeScreen
        visible: root.shown || root.reveal > 0
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "hypr-processes"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        onVisibleChanged: if (visible) search.forceActiveFocus()
        MouseArea { anchors.fill: parent; onClicked: root.shown = false }
        // Clip at the bar edge so the card slides out from beneath Waybar.
        Item {
            anchors.fill: parent
            anchors.topMargin: Theme.barHeight
            clip: true
        Rectangle {
            x: Math.max(8, Math.min(root.popupX - width / 2, overlay.width - width - 8))
            y: -(1 - root.reveal) * height
            enabled: root.shown
            width: root.detailsShown ? Math.min(360, overlay.width - 16) : 380
            height: Math.min(root.detailsShown ? 330 : 536, overlay.height - 60)
            radius: 0
            color: Theme.glass
            border.color: Theme.edge
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                visible: !root.detailsShown
                anchors.fill: parent; anchors.margins: 16; spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Running processes"; color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 16; font.bold: true; Layout.fillWidth: true }
                    ActionButton { label: "↻"; onClicked: root.refresh() }
                    ActionButton { label: "×"; onClicked: root.shown = false }
                }
                Text { text: "Your processes · " + root.rows.length + " running"; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 12 }
                TextField {
                    id: search
                    Layout.fillWidth: true
                    placeholderText: "Search name or PID"
                    color: "white"; placeholderTextColor: Theme.faint
                    onTextChanged: root.query = text
                    Keys.onEscapePressed: root.shown = false
                    background: Rectangle { radius: 2; color: Theme.tileOff; border.color: Theme.edge }
                }
                GridView {
                    id: grid
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; cellWidth: 86; cellHeight: 80
                    model: root.filtered
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool selectedTile: root.selected !== null && root.selected.pid === modelData.pid && root.selected.token === modelData.token
                        width: 84; height: 76; radius: 2
                        color: root.selected && root.selected.pid === modelData.pid && root.selected.token === modelData.token ? Theme.accent : tileMouse.containsMouse ? Theme.hover : "transparent"
                        Column {
                            anchors.centerIn: parent; spacing: 3; width: parent.width - 6
                            Image { anchors.horizontalCenter: parent.horizontalCenter; width: 28; height: 28; sourceSize.width: 56; sourceSize.height: 56; source: root.icon(modelData.name) }
                            Text { width: parent.width; text: modelData.name; color: selectedTile ? Theme.accentFg : Theme.fg; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; font.family: Theme.uiFont; font.pixelSize: 11; textFormat: Text.PlainText }
                            Text { width: parent.width; text: modelData.pid + (modelData.state.startsWith("T") ? " · paused" : ""); color: selectedTile ? Theme.accentFgMuted : Theme.muted; horizontalAlignment: Text.AlignHCenter; font.family: Theme.uiFont; font.pixelSize: 10 }
                        }
                        MouseArea { id: tileMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { root.selected = modelData; root.confirmEnd = false; root.message = "" } }
                    }
                    Text { anchors.centerIn: parent; visible: grid.count === 0; text: snapshot.running ? "Loading…" : "No matching processes"; color: Theme.muted }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.edge }
                Text {
                    Layout.fillWidth: true
                    text: root.selected ? root.selected.name + " · PID " + root.selected.pid : "Select a process to manage it"
                    color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 12; elide: Text.ElideRight; textFormat: Text.PlainText
                }
                RowLayout {
                    visible: root.selected !== null
                    ActionButton { label: "View details"; onClicked: root.details() }
                    ActionButton {
                        readonly property bool stopped: root.selected && (root.rows.find(p => p.pid === root.selected.pid && p.token === root.selected.token) || root.selected).state.startsWith("T")
                        label: stopped ? "Resume" : "Suspend"
                        onClicked: root.action(stopped ? "resume" : "suspend")
                    }
                    ActionButton { label: root.confirmEnd ? "Confirm end" : "Terminate"; danger: true; onClicked: { if (root.confirmEnd) root.action("terminate"); else root.confirmEnd = true } }
                }
                Text { visible: root.message !== "" || root.confirmEnd; Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.confirmEnd ? "End this process? Unsaved work may be lost." : root.message; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 11; textFormat: Text.PlainText }
            }
        ColumnLayout {
            visible: root.detailsShown
            anchors.fill: parent; anchors.margins: 12; spacing: 8
            RowLayout {
                Layout.fillWidth: true
                ActionButton { label: "‹ Back"; onClicked: { root.detailsShown = false; search.forceActiveFocus() } }
                Text { Layout.fillWidth: true; text: "Process details"; color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 16; font.bold: true }
                ActionButton { label: "×"; onClicked: root.shown = false }
            }
            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: root.selected ? root.selected.name + " · PID " + root.selected.pid : "Process details"; color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 18; textFormat: Text.PlainText }
            Text { Layout.fillWidth: true; text: "Live usage · selected process only"; color: Theme.muted; font.family: Theme.uiFont; font.pixelSize: 12 }
            GridLayout {
                columns: 1; columnSpacing: 0; rowSpacing: 6
                Layout.fillWidth: true; Layout.fillHeight: true
                ResourceCard {
                    label: "CPU"
                    metric: "cpu"
                    value: root.resources ? root.resources.cpu.toFixed(1) + "%" : "—"
                    note: "100% = one CPU core"
                }
                ResourceCard {
                    label: "RAM"
                    metric: "ram"
                    value: root.memory(root.resources ? root.resources.ramKiB : null)
                    note: "Red above 95% of total RAM"
                }
                ResourceCard {
                    label: "SWAP"
                    metric: "swap"
                    value: root.memory(root.resources ? root.resources.swapKiB : null)
                    note: "Red above 95% of total swap"
                }
                ResourceCard {
                    label: "GPU"
                    metric: "gpu"
                    value: root.resources && root.resources.gpu !== null ? root.resources.gpu + "%" : "—"
                    note: root.resources ? root.resources.gpuNote : "Waiting for GPU metrics"
                }
                ResourceCard {
                    label: "GPU MEMORY"
                    metric: "vram"
                    value: root.memory(root.resources && root.resources.vramMiB !== null ? root.resources.vramMiB * 1024 : null)
                    note: "Red above 95% of total GPU memory"
                }
            }
            Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.resourceError || (detail.running ? "Updating…" : "Refreshes every 3 seconds"); color: Theme.faint; font.family: Theme.uiFont; font.pixelSize: 11 }
        }
        }
        }
        }
    }
