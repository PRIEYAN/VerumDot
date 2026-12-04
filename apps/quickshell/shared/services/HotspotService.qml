import QtQuick
import Quickshell.Io

QtObject {
    id: service
    required property string script
    property bool active: false
    property var state: ({})
    property string error: ""
    property string message: ""
    property string password: ""
    property string qr: ""
    property string credentialSsid: ""
    readonly property bool enabled: state.enabled === true
    readonly property bool busy: _write.running
    readonly property string action: _write.action
    signal changed()

    onActiveChanged: {
        if (active) refresh();
        else hideCredentials();
    }

    function hideCredentials() {
        password = "";
        qr = "";
        credentialSsid = "";
    }

    function acceptState(next) {
        if (next.error && next.enabled === undefined) {
            service.error = next.error;
            service.state = ({});
            return;
        }
        if (next.uuid !== service.state.uuid || next.enabled !== service.state.enabled
            || next.ssid !== service.state.ssid)
            service.hideCredentials();
        const changed = next.enabled !== service.state.enabled;
        service.state = next;
        if (changed) service.changed();
    }

    readonly property Process _read: Process {
        command: ["luajit", service.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (service.busy) return;
                try { service.acceptState(JSON.parse(text)); }
                catch (e) { service.error = "Could not read hotspot status."; }
            }
        }
    }

    readonly property Process _write: Process {
        property string action: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (result.error) service.error = result.error;
                    else if (service.action === "credentials") {
                        if (service.active && result.uuid === service.state.uuid) {
                            service.password = result.password;
                            service.qr = result.qr || "";
                            service.credentialSsid = result.ssid;
                            service.message = result.message || "";
                        }
                    } else if (result.message) service.message = result.message;
                    else service.acceptState(result);
                } catch (e) { service.error = "The hotspot action did not finish."; }
            }
        }
        onExited: (exitCode) => {
            if (exitCode !== 0 && !service.error)
                service.error = "The hotspot action failed. Try again.";
            service.changed();
            service.refresh();
        }
    }

    readonly property Timer _poll: Timer {
        interval: 4000
        repeat: true
        running: service.active && !service.busy
        onTriggered: service.refresh()
    }

    function refresh() {
        if (!_read.running && !busy) _read.running = true;
    }

    function run(action) {
        if (busy) return;
        service.error = "";
        service.message = "";
        service.hideCredentials();
        _write.action = action;
        _write.command = ["luajit", script, action].concat(
            action === "start" ? [] : [String(state.uuid || "")]);
        _write.running = true;
    }
}
