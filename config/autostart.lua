-- Login and SUPER+CTRL+SHIFT+R use the same startup coordinator. Plain
-- hyprctl reload only rereads configuration and cannot duplicate services.
local scripts = os.getenv("HOME") .. "/.config/hypr/scripts"
hl.on("hyprland.start", function()
    hl.exec_cmd("luajit " .. scripts .. "/session-start.lua start")
end)
