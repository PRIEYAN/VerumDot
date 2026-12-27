-- Hyprland groups mice and touchpads together as pointers. Use the kernel
-- device list and udev classification even before the compositor starts.
local function read(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local data = file:read("*a")
    file:close()
    return data
end

return function(read_file)
    read_file = read_file or read
    local devices = read_file("/proc/bus/input/devices") or ""
    local names, counts = {}, {}
    for block in (devices .. "\n\n"):gmatch("(.-)\n\n") do
        local name = block:match('N: Name="([^\n]+)"')
        local event = block:match("H: Handlers=[^\n]-(event%d+)")
        if name and event then
            local dev = read_file("/sys/class/input/" .. event .. "/dev")
            local id = dev and dev:match("^(%d+:%d+)")
            local props = id and read_file("/run/udev/data/c" .. id)
            local pad = props and props:find("E:ID_INPUT_TOUCHPAD=1\n", 1, true)
            -- Fall back to explicit names only if udev data is unavailable.
            name = name:lower():gsub("[ ,]", "-")
            if pad or (not props and (name:match("touchpad$") or name:match("trackpad$"))) then
                -- Hyprland appends -1, -2, ... for identical device names.
                local count = counts[name] or 0
                names[#names + 1] = count == 0 and name or name .. "-" .. count
                counts[name] = count + 1
            end
        end
    end
    return names
end
