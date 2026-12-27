-- Per-machine choices. setup.lua rewrites the values in this file (one
-- `key = value` per line, so a sed can find each one); everything else in
-- config/ reads from here instead of hard-coding them.

return {
    -- Apps bound to SUPER+T / SUPER+Return, SUPER+W, SUPER+E, SUPER+C.
    terminal = "kitty",
    browser  = "firefox",
    files    = "nautilus",
    editor   = "code",
    -- Dictation key. Mode can also be changed in the OpenWhispr popup.
    voice_key = "f12",
    voice_mode = "hold",

    -- Flat pointer speed for detected touchpads only (-1.0 to 1.0).
    touchpad_sensitivity = 1,

    -- Primary output. Replace `eDP-1` with yours if different
    -- (`hyprctl -j monitors`); an empty output applies to any display.
    monitor_output   = "eDP-1",
    monitor_mode     = "preferred",
    monitor_position = "auto",
    monitor_scale    = "1.0",

    -- Exports __GLX_VENDOR_LIBRARY_NAME=nvidia. setup.lua turns this off on
    -- Intel/AMD machines.
    nvidia = true,

    -- setup.lua turns this on: pushes the session environment into systemd
    -- and starts hyprpolkitagent at login.
    session_env = false,

    -- Custom wallpaper folder for the wallpaper scripts; nil keeps their
    -- default.
    wallpaper_dir = nil,
}
