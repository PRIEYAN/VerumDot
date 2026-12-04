# Shared Lua runtime

Rice-owned helpers use LuaJIT. Each executable resolves its own real path, loads
`lib/bootstrap.lua`, and dispatches to `rice.commands`. Logic lives in
`lib/lua/rice/`; there are no embedded Bash implementations or Python helpers.
The Hyprland config itself uses Hyprland's Lua interpreter, and the cheat-sheet
recorder runs with the installed `lua` interpreter for matching syntax support.

| Module | Responsibility |
| --- | --- |
| `posix`, `system`, `json`, `paths` | Native argv processes, sockets, locks, files, JSON and XDG paths |
| `hypr`, `desktop`, `session` | Compositor IPC, panels, session supervision and screenshots |
| `bar`, `appicons`, `rofi`, `media`, `profile` | Bar output, fallback menus, todos, stopwatch and calendar |
| `hardware`, `battery`, `network`, `wallpaper` | Hardware controls and persisted desktop choices |
| `hotspot`, `forwarding`, `privacy` | NetworkManager APs, narrow Docker forwarding, MAC rollback and Tor Browser checks |
| `memory` | Conservative idle reclaim, exclusive-zram checks and cgroup membership guards |
| `voice`, `voice_install` | Native local dictation and pinned engine/model installation |
| `keybinds`, `theme`, `installer`, `admin` | Configuration readers, theme links, deployment and explicit admin helpers |

Pass commands as argv arrays to `posix.run`/`exec`, not interpolated shell source.
JSON stdout is a protocol; diagnostics go to stderr. Persistent writes use atomic
replacement and restrictive permissions. Release locks explicitly when calling a
locked operation repeatedly in the same process. Never rely on garbage collection
for timely unlocks.

Watchers read Hyprland sockets directly. External event sources remain children
of their Lua module and receive a parent-death signal. Hidden panels keep their Qt
objects warm; idle memory reclaim runs only after its eligibility checks.

Run `luajit tests/run.lua`. Tests isolate user data in temporary directories and
mock network/hardware writes. Integration fixtures exercise real Qt scheduling,
child cleanup, voice shortcut races and application scope placement.
