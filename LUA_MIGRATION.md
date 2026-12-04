# Lua configuration and helpers

`hyprland.lua` loads the modules in `config/`. Per-machine choices remain in
`config/settings.lua`; the previous hyprlang configuration is under `legacy/`.

Rice helpers, installers, test tools and NetworkManager's installed forwarding
hook now use LuaJIT. Install `luajit` before running `setup.lua` or `install.lua`.
There are no rice-owned Python helpers, including the MAC controls, whose saved
profile format and rollback behavior are retained in `rice.privacy`.

```sh
./scripts/hyprland-lua-update.lua --check
./scripts/hyprland-lua-update.lua --no-upgrade
./scripts/hyprland-lua-update.lua --rollback
```

The updater verifies the compositor configuration and recorded bindings before
switching the session. Its default mode performs a full Arch package upgrade.
Rollback restores parked legacy files without overwriting existing files.

`lib/lua/rice/hypr.lua` detects the compositor configuration engine and uses its
native IPC syntax. `scripts/keybinds-dump.lua` runs `lib/lua/hl-recorder.lua` to
resolve Lua bindings without executing their applications or session startup.
It also supports the legacy config reader; current bindings can deliberately
differ from the archived configuration.

Run `luajit tests/run.lua` for runtime and migration checks. The installer offers
`--dry-run` and `--list-packages` without performing deployment.
