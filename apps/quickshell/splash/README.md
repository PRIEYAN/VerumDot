# Login splash and startup

`config/autostart.lua` invokes `scripts/session-start.lua start` once at login.
Super+Ctrl+Shift+R invokes `session-start.lua reload`. The coordinator starts the
splash first, waits at most 1.8 seconds for its opaque-frame acknowledgement,
then starts the desktop components in parallel. Reload also rereads Hyprland's
configuration and replaces the existing startup services. Applications and
workspaces are preserved. Plain `hyprctl reload` does not replay startup.

The shared component list lives in `lib/lua/rice/startup.lua`. Readiness checks
include wallpaper and Waybar layers on every active monitor, Quickshell desktop
and voice IPC, all six panel endpoints, Mako and applet D-Bus ownership, and
stable watcher processes. A final parallel verification, within the same startup
deadline, catches components that died after their first acknowledgement.
Hyprland configuration errors prevent a successful ready result too.
Eww is skipped when absent; battery alerts are skipped without a battery; Polkit
follows `config/settings.lua`'s `session_env` setting. Installed components that
fail stay marked failed, rather than being mistaken for ready.

Each transaction writes a unique token and component results to a per-session
JSON file under `$XDG_RUNTIME_DIR/hypr-rice`. The splash inherits that token and
only accepts its transaction's ready state. The coordinator's lock serializes
repeat requests through the splash fade or fallback. Restart targets use exact
argv, user ownership, session identity, and process start-time checks; no broad
`pkill -f` is used. The systemd Quickshell unit is stopped before replacing it.
Old standalone panel engines and surviving Waybar module readers are stopped
as well. Quickshell launch requests are serialized, and an active systemd unit
with unresponsive IPC is recovered instead of being treated as healthy.

The overlay maps transparent surfaces and waits for video frames on every output
before its 180ms entrance fade. It remains for at least 600ms and fades out over
280ms after readiness. Video and background are composited together; Hyprland's
separate animation is disabled for `hypr-splash`. A 34ms delay lets the transparent
frame render before unmapping and decoder teardown.

Escape hides the overlay immediately, including before its first video frame.
The overlay receives keyboard input while visible. A non-consuming, locked,
universal Hyprland Escape binding also invokes `splash.lua dismiss`: it gives
IPC 200ms to hide the window, then stops only this session's splash process,
escalating to SIGKILL if needed. This works even with a frozen Qt event loop.
Startup workers keep running, and Escape passes through normally without a
splash. Binding flags follow the [Hyprland documentation](https://wiki.hypr.land/configuring/core/binds/flags/).

There are independent failure bounds:

- Startup workers are stopped at the coordinator's 10-second deadline.
- A decoder producing no frames is abandoned after 1.2 seconds while transparent.
- The visible overlay fades out at 12 seconds even without readiness; an emergency
  timer unmaps it at 12.25 seconds if normal fade completion fails.
- The Lua splash launcher kills its process group at 15 seconds if Qt is stuck.

These are scheduler deadlines, not hard real-time guarantees. Failure never blocks
login. The video loops silently while waiting. Logs are `~/.cache/hypr/startup.log`,
`~/.cache/hypr/splash.log`, and `~/.cache/hypr/waybar-start.log`.

```sh
luajit tests/run.lua
Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
~/.config/hypr/scripts/session-start.lua reload
```

For a standalone splash preview use `scripts/splash.lua` so the watchdog remains
active. A live reload test is separate from a full logout/reboot test.
