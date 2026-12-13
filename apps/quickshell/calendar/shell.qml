//@ pragma UseQApplication
import QtQuick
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
    Behavior on reveal { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
    property date today: new Date()
    property date month: new Date(today.getFullYear(), today.getMonth(), 1)
    property var activeScreen: Quickshell.screens[0]
    readonly property int leading: (month.getDay() + 6) % 7
    function open() {
        today = new Date(); month = new Date(today.getFullYear(), today.getMonth(), 1);
        const monitor = Hyprland.focusedMonitor;
        activeScreen = Quickshell.screens.find(s => monitor && s.name === monitor.name) || Quickshell.screens[0];
        shown = true;
    }
    function move(amount) { month = new Date(month.getFullYear(), month.getMonth() + amount, 1) }
    function goToday() { today = new Date(); month = new Date(today.getFullYear(), today.getMonth(), 1) }
    IpcHandler {
        target: "calendar"
        function isOpen(): bool { return root.shown }
        function open(): void { root.open() }
        function toggle(): void { if (root.shown) root.shown = false; else root.open() }
        function close(): void { root.shown = false }
    }
    component Button: Rectangle {
        property string label
        signal clicked()
        implicitWidth: 30; implicitHeight: 28
        radius: 2; color: mouse.containsMouse ? Theme.hover : "transparent"
        Text { anchors.centerIn: parent; text: label; color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 16 }
        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }
    PanelWindow {
        id: panel
        screen: root.activeScreen
        visible: root.shown || root.reveal > 0
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "hypr-calendar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        onVisibleChanged: if (visible) keys.forceActiveFocus()
        MouseArea { anchors.fill: parent; onClicked: root.shown = false }
        Item {
            id: keys
            focus: true
            Keys.onPressed: event => {
                switch(event.key) {
                case Qt.Key_Escape: root.shown = false; break;
                case Qt.Key_Left: case Qt.Key_H: root.move(-1); break;
                case Qt.Key_Right: case Qt.Key_L: root.move(1); break;
                case Qt.Key_Up: case Qt.Key_K: root.move(-12); break;
                case Qt.Key_Down: case Qt.Key_J: root.move(12); break;
                case Qt.Key_Return: case Qt.Key_Enter: root.goToday(); break;
                default: return;
                }
                event.accepted = true;
            }
        }
        Item {
            anchors.fill: parent; anchors.topMargin: Theme.barHeight
            clip: true
            Rectangle {
                width: 304; height: 346
                y: -(1 - root.reveal) * height
                enabled: root.shown
                color: Theme.glass; border.color: Theme.edge
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 14; spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Button { label: "‹"; onClicked: root.move(-1) }
                        Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: Qt.formatDate(root.month, "MMMM yyyy"); color: Theme.fg; font.family: Theme.uiFont; font.pixelSize: 15 }
                        Button { label: "›"; onClicked: root.move(1) }
                    }
                    GridLayout {
                        columns: 7; rowSpacing: 3; columnSpacing: 3
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Repeater {
                            model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                            Text { required property string modelData; text: modelData; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; color: Theme.faint; font.family: Theme.uiFont; font.pixelSize: 11 }
                        }
                        Repeater {
                            model: 42
                            Rectangle {
                                required property int index
                                readonly property date date: new Date(root.month.getFullYear(), root.month.getMonth(), index - root.leading + 1)
                                readonly property bool current: date.getMonth() === root.month.getMonth()
                                readonly property bool isToday: date.toDateString() === root.today.toDateString()
                                Layout.fillWidth: true; Layout.fillHeight: true
                                implicitWidth: 32; implicitHeight: 28
                                radius: 9
                                color: isToday ? Theme.accent : dayMouse.containsMouse ? Theme.hover : "transparent"
                                Text { anchors.centerIn: parent; text: parent.date.getDate(); color: parent.isToday ? Theme.accentFg : parent.current ? Theme.fg : Theme.faint; font.family: Theme.uiFont; font.pixelSize: 12 }
                                MouseArea { id: dayMouse; anchors.fill: parent; hoverEnabled: true; onClicked: root.shown = false }
                            }
                        }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.edge }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: "↔ month   ↕ year   ↵ today"; color: Theme.faint; font.family: Theme.uiFont; font.pixelSize: 11 }
                }
            }
        }
    }
}
