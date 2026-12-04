import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: service
    property var state: ({enabled: false, phase: "off", mode: "hold", error: "", transcript: ""})
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/voice-agent.lua"
    readonly property bool busy: writer.running
    property var pending: null
    readonly property string label: {
        switch (state.phase) {
        case "loading": return "Loading Tiny…";
        case "starting": return "Opening mic…";
        case "recording": return "Listening…";
        case "transcribing": return "Transcribing…";
        case "copied": return "Text copied";
        case "done": return state.notice || "Done";
        case "ready": return "Ready · " + (state.mode === "toggle" ? "Toggle" : "Hold");
        default: return "Off · unloaded";
        }
    }
    function run(action, argument) {
        if (writer.running) { pending = [action, argument]; return; }
        writer.command = argument === undefined ? [script, action] : [script, action, argument];
        writer.running = true;
    }
    readonly property Process init: Process {
        command: [service.script, "init"]
        running: true
        onExited: stateFile.reload()
    }
    readonly property Process writer: Process {
        onExited: {
            stateFile.reload();
            if (service.pending) {
                const next = service.pending; service.pending = null;
                service.run(next[0], next[1]);
            }
        }
    }
    readonly property FileView stateFile: FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/verumdot-voice/state.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { service.state = JSON.parse(text()) } catch(e) {}
        }
    }
}
