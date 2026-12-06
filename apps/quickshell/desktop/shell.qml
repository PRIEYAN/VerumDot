//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io

// One Qt engine for the regular panels. They stay instantiated when hidden,
// preserving instant reopening and UI state. Voice keeps its own process.
ShellRoot {
    id: desktop
    LauncherPanel { id: launcher }
    SpotifyPanel { id: spotify }
    ControlCenterPanel { id: controlcenter }
    KeybindsPanel { id: keybinds }
    CalendarPanel { id: calendar }
    ProcessesPanel { id: processes }

    readonly property bool anyVisible: launcher.shown || spotify.shown
        || controlcenter.shown || keybinds.shown || calendar.shown || processes.shown
    property double idleSince: Date.now()
    property bool backgroundPending: false
    property bool reclaimPending: false
    onAnyVisibleChanged: {
        idleSince = Date.now();
        if (anyVisible) { backgroundPending = false; reclaimPending = false; }
    }

    IpcHandler {
        target: "desktop"
        function isReady(): bool { return true }
        function memoryIdle(): bool {
            return !desktop.anyVisible && !controlcenter.memoryBusy
                && Date.now() - desktop.idleSince >= 300000;
        }
        function isOpen(): bool { return desktop.anyVisible }
    }

    Process {
        id: reclaim
        command: ["luajit", Quickshell.shellPath("../../../scripts/quickshell-memory.lua"),
                  String(Quickshell.processId)]
        onExited: {
            if (desktop.backgroundPending) {
                desktop.backgroundPending = false;
                if (!desktop.anyVisible && !controlcenter.memoryBusy) backgroundMemory.running = true;
            }
        }
    }
    Timer {
        interval: 300000
        repeat: true
        running: !desktop.anyVisible
        onTriggered: if (!reclaim.running) {
            if (backgroundMemory.running) desktop.reclaimPending = true;
            else reclaim.running = true;
        }
    }

    Process {
        id: backgroundMemory
        command: ["luajit", Quickshell.shellPath("../../../scripts/background-memory.lua")]
        onExited: {
            if (desktop.reclaimPending) {
                desktop.reclaimPending = false;
                if (!desktop.anyVisible && !controlcenter.memoryBusy) reclaim.running = true;
            }
        }
    }
    Timer {
        interval: 60000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!desktop.anyVisible && !controlcenter.memoryBusy && !backgroundMemory.running) {
            if (reclaim.running) desktop.backgroundPending = true;
            else backgroundMemory.running = true;
        }
    }
}
