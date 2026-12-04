# Lua runtime boundaries

The shared runtime is documented in [README.md](README.md). Executables under
`scripts/` and `apps/waybar/scripts/` contain discovery and dispatch only;
`lib/lua/rice/commands.lua` maps their CLI verbs to reusable modules.

Important contracts:

- NetworkManager owns hotspot credentials. The rice stores the chosen profile
  UUID, never a password cache. QR generation passes credentials over stdin.
- MAC randomisation remembers the original profile before modifying it, verifies
  the reconnect and actual MAC change, and rolls back on failure. Restoring the
  original removes its backup only after successful verification.
- Process actions require an owned PID and matching start time, and protect
  desktop/session infrastructure.
- Idle reclaim requires exclusive zram swap, an owned isolated cgroup, no nested
  applications, an anonymous-memory floor and a swap target budget. These are
  policy guards; kernel reclaim amounts remain best effort.
- All regular Quickshell panels share one Qt engine. Application launches get
  separate systemd scopes. Voice keeps its own independently controlled engine.
- Installer manifests are parsed data, never sourced or evaluated. Updates
  preserve matching machine settings and retain newly introduced defaults.
  Retired packages/services require their own removal choice.

Validation uses Lua fixtures and real offscreen QML scheduling. Tests do not
reconnect the host network, alter hardware, install packages, or reclaim live
application memory. Fresh installs and GPU-specific suspend behavior still need
machine-level validation.
