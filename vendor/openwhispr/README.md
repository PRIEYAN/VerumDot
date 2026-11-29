# OpenWhispr native text-field probe

`linux-text-monitor.c` and `LICENSE` are based on OpenWhispr commit
`6d4a7d3679903df5a95fbb961d0dbfb87a2caf38` (MIT), originally at
`resources/linux-text-monitor.c`.

The Bash voice controller uses `--probe-editable PID` to check the focused
accessible field in the compositor's active application. No Electron or Python
runtime is needed. Build/install is handled by `scripts/voice/install.sh`.
Local changes accept a unique visible window matching Hyprland’s focused title
when Chromium omits ACTIVE, and allow intentional replacement of selected text
when the compositor-title argument is supplied. PID and focused-field checks
remain required; ambiguous window titles fall back to copying.
The dictation probe also reports focused terminal widgets as `TERMINAL`.
For terminals without accessibility support, the Bash controller checks for
a foreground pseudo-terminal in the focused application's process tree.
