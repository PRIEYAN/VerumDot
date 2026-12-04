# Login splash

`config/autostart.lua` starts `scripts/splash.lua` independently of the desktop.
The overlay stays hidden during initialization, waits at least 320 ms, fades
when wallpaper and bar layers are mapped, and unmaps within its 850 ms visible
budget. Each connected output gets a surface. These are scheduler deadlines,
not hard real-time guarantees.

The Lua launcher uses a per-session lock, disables portal activation and GPU
video-decoder probing for this short clip, and enforces a four-second process
deadline. Diagnostics are written to `~/.cache/hypr/splash.log`. Failure does not
block login. The readiness probe checks mapped wallpaper and Waybar layers on
every output; it does not inspect their pixels.

```sh
luajit tests/run.lua
~/.config/hypr/scripts/splash.lua
```

The Lua suite exercises native process cleanup and real QML scheduling. A live
splash preview is optional; it is separate from a full logout/reboot test.
