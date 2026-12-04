-- Wayland and optional NVIDIA environment helpers.
local settings = require("config.settings")

hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("QT_QPA_PLATFORM", "wayland")
-- Expose editable Qt fields to native voice dictation's AT-SPI probe.
hl.env("QT_LINUX_ACCESSIBILITY_ALWAYS_ON", "1")
hl.env("MOZ_ENABLE_WAYLAND", "1")
if settings.nvidia then
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end

-- Route Qt apps (Dolphin, etc.) through qt6ct so the pure-black PureBlack
-- color scheme + translucent Kvantum theme (PureBlackGlass) apply.
-- NOTE: AnyDesk inherits these and renders broken widgets (blank checkboxes/
-- radios/buttons) since it doesn't expect Kvantum styling hooks. It has a
-- ~/.local/share/applications/anydesk.desktop override that launches it via
-- scripts/anydesk-launch.lua, which unsets these two vars just for AnyDesk.
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_STYLE_OVERRIDE", "kvantum")

-- No GTK_THEME here. Exported globally it forces GTK's built-in theme onto
-- libadwaita apps too, which then ignore libadwaita's stylesheet — and with it
-- every variable in apps/theme/gtk-4.0/gtk.css. That is what left Nautilus
-- with raised header tiles and a Preferences dialog whose toggle groups and
-- radio rows fell apart. GTK3 apps (nm-connection-editor, blueman, the portal
-- file chooser) get dark Adwaita from gsettings + settings.ini instead
-- (scripts/theme-install.lua sets both).

-- Custom wallpaper folder, for scripts launched by Hyprland.
if settings.wallpaper_dir then
    hl.env("HYPR_WALLPAPER_DIR", settings.wallpaper_dir)
end
