<div align="center">

# VerumDot

**Truth in black. Nothing else.**

*A pure-black **Hyprland rice** for Arch Linux — ink-void panels, frosted glass, white type.
No accent rainbow. No noise. Just signal.*

<br/>

[![Stars](https://img.shields.io/github/stars/PRIEYAN/VerumDot?style=for-the-badge&logo=github&logoColor=white&color=white&labelColor=000000)](https://github.com/PRIEYAN/VerumDot/stargazers)
[![License](https://img.shields.io/badge/license-MIT-white?style=for-the-badge&labelColor=000000)](LICENSE)
[![Hyprland](https://img.shields.io/badge/Hyprland-wayland-white?style=for-the-badge&logo=hyprland&logoColor=white&labelColor=000000)](https://hyprland.org)
[![Arch](https://img.shields.io/badge/Arch_Linux-000000?style=for-the-badge&logo=archlinux&logoColor=white)](https://archlinux.org)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-white?style=for-the-badge&labelColor=000000)](CONTRIBUTING.md)

`Hyprland` · `Waybar` · `Rofi` · `Kitty` · `hyprlock` · `mako` · `PureBlackGlass`

**One command installs the whole desktop.**

```bash
luajit <(curl -fsSL https://github.com/PRIEYAN/VerumDot/raw/main/install.lua)
```

<sub>⭐ If VerumDot makes your desktop better, a star helps other people find it.</sub>

</div>

---

## Desktop screenshots

![VerumDot workspace with the calendar, Spotify, background app monitor, Control Centre, wallpaper selector, and app launcher open together](docs/screenshots/all-popups.jpg)

*All six popups arranged on one Hyprland workspace.*

| Spotify popup | Calendar |
| :---: | :---: |
| <img src="docs/screenshots/spotify.jpg" width="380" alt="Spotify popup with album art and playback controls"> | <img src="docs/screenshots/calendar.jpg" width="300" alt="Calendar popup with a monthly grid and navigation controls"> |

| Control Centre | Background app monitor |
| :---: | :---: |
| <img src="docs/screenshots/control-center.jpg" width="380" alt="Side Control Centre with brightness and volume sliders and quick settings"> | <img src="docs/screenshots/background-app-monitor.jpg" width="380" alt="Background app monitor with searchable running processes"> |

| App launcher | Wallpaper selector |
| :---: | :---: |
| <img src="docs/screenshots/app-launcher.jpg" width="420" alt="Spotlight app launcher showing a Firefox search result"> | <img src="docs/screenshots/wallpaper-selector.jpg" width="300" alt="Wallpaper selector with a stack of desktop wallpaper previews"> |

---

## Philosophy

VerumDot strips the desktop down to what actually matters: **readability, speed, and presence**.

Black is the canvas. White is the ink. Glass is the depth — wallpaper bleeding through translucent bars, menus, and windows so the machine feels like one surface instead of a stack of chrome boxes. Every dropdown, lock screen, and tile follows the same grammar: sharp edges of meaning, soft edges of light.

Portable by design. One command and VerumDot is yours — no username baked in, no scavenger hunt across `~/.config`.

---

## Why VerumDot

Most rices hand you a color scheme. VerumDot hands you a finished laptop.

- 🖤 **Actually pure black** — `#000000`, not "very dark grey." Perfect on OLED, honest on IPS.
- 🧙 **An installer that asks first** — reads your distro, GPU, battery and monitors, then shows the full plan and waits for a yes. Backs up everything it touches.
- 🔀 **Swap your stack at install time** — pick your terminal, browser, file manager and editor; the wizard rewrites the keybinds for you.
- 🪟 **No username baked in** — every path resolves through `lib/lua/rice/paths.lua`. Clone it anywhere, as anyone.
- 🌡️ **Eye comfort mode** — one click for a 3000K warm tint, through the compositor (`hyprsunset`), so it actually sticks on Wayland.
- ⚡ **Three-way performance toggle** — `SUPER + P` cycles performance → battery → normal across the CPU governor.
- 🔆 **Shader brightness boost** — push the panel past 100% with a GLSL shader when the sun wins.
- 👆 **Gesture-driven** — 3-finger swipe for workspaces, 4-finger up for a hidden scratchpad workspace.
- 🔋 **Laptop-literate** — battery alerts at 20/15%; lid-close pauses MPRIS media (including compatible browser playback), locks and blanks without suspending; NVIDIA suspend fix included.
- 🔕 **Do-not-disturb** — `SUPER + CTRL + N`, straight into mako.
- 🎵 **Spotify, glassed** — a translucent now-playing card in the bar and a live quickshell dropdown on click.
- 🎛️ **Control centre** — throw the pointer at the top-right corner and a frosted panel slides in: brightness and volume sliders, power mode, mic, stay-awake. The Wi-Fi and Bluetooth tiles toggle from their icon and open network/device lists in place.
- 🎙️ **Local voice typing** — the OpenWhispr tile enables Whisper Tiny without Electron. Use the OMEN key (`XF86Launch2`) or choose your own during setup; switch hold/toggle mode and inspect resource usage in its Quickshell popup. [Voice setup and controls](docs/VOICE.md).
- 🖼️ **Two wallpaper pickers** — one for the desktop, one for the lock screen, both Rofi.

---

## Overview

VerumDot is a complete Arch + Hyprland environment: dark glass UI, white typography, zero decorative clutter. One folder. One installer. Everything speaks the same language.

| Layer | What you get |
|-------|----------------|
| **Compositor** | Hyprland — blur, rounding, opacity, gestures, lid/suspend tuned |
| **Bar** | Waybar — clock, Spotify, workspaces, mic/vol/brightness, battery, power |
| **Menus** | Quickshell — app launcher, control centre (Wi-Fi, Bluetooth), Spotify card · Rofi — power, volume, brightness, calendar, wallpapers |
| **Notifications** | mako — with do-not-disturb and low-battery alerts |
| **Lock / idle** | hyprlock + hypridle |
| **Editor** | Neovim — VS Code layout: explorer rail, tabs, docked terminal, glass panes |
| **Theme** | PureBlackGlass (Kvantum) + matching GTK / Qt / portal |
| **Apps** | Kitty, awww, Firefox, Nautilus |

> **Note:** the `apps/eww` panels are legacy — Rofi versions replaced them. They ship for reference and are off by default.

---

## Quick start

**Requirements:** a working Arch Linux (or compatible derivative) installation,
a normal user with `sudo` access, `curl`, `luajit`, and an internet connection. Install your
GPU driver first. Run setup as your normal user, never with `sudo ./setup.lua`.
The desktop currently requires the standard `~/.config` location; a custom
`XDG_CONFIG_HOME` is rejected because the shipped desktop configs use that path.

Package installation runs a **full system upgrade** with `pacman -Syu` to keep
Quickshell and Qt compatible. Resolve any existing pacman conflicts first.

### One command, fresh machine

```bash
luajit <(curl -fsSL https://github.com/PRIEYAN/VerumDot/raw/main/install.lua)
```

This clones `main` into `~/.local/share/VerumDot`, installs the selected packages,
and copies the desktop into `~/.config/hypr`. The source checkout stays separate
from the deployed configuration. An existing source directory is never deleted;
a dirty checkout, another branch, or a failed update stops the bootstrap.
Already have VerumDot installed? Update it with:

```bash
luajit <(curl -fsSL https://github.com/PRIEYAN/VerumDot/raw/main/install.lua) --update
```

You can also rerun the original command and choose **Update existing rice**.
See [Updating an existing installation](#updating-an-existing-installation) for
backups, dependency checks, and optional package/service removal.

### From a clone

```bash
git clone https://github.com/PRIEYAN/VerumDot.git
cd VerumDot && ./setup.lua
```

### The installer

Install the `luajit` package before running either Lua installer. `setup.lua`
detects outputs, battery and existing configuration, then offers numbered choices
and text prompts. Press Enter to accept the displayed default.

| It asks | It does |
|---------|---------|
| Full / update / config-only / packages-only | scopes the run |
| Which package groups | audio, capture, network, power, theming, fonts, apps, AUR |
| Terminal · browser · file manager · editor | installs your picks and writes them into `config/settings.lua` |
| Which output, which scale | writes the real `monitor =` line — no more editing `eDP-1` by hand |
| Wallpaper folder | creates it, seeds an image if empty, saves the choice and links both wallpapers under `assets/` |
| Theme · services · lid policy | PureBlackGlass, pipewire, lock-don't-suspend |

Then it prints the full plan and waits for a yes before touching anything.
Replaced config entries are backed up as `<path>.bak.<timestamp>-<pid>`;
theme links use `.prehypr` for the first backup. GTK/Qt settings are edited by key,
preserving unrelated keys. Setup reports progress and errors in its terminal.
Package, copy, and Quickshell runtime failures stop with a nonzero exit status;
fix the reported error and rerun the same command. Dry runs and help do not
create logs or change files.

### Flags

```bash
./setup.lua              # interactive wizard
./setup.lua --auto       # zero questions, everything, sane defaults
./setup.lua --packages   # dependencies only
./setup.lua --config     # config + theme only
./setup.lua --dry-run    # print the plan, change nothing
./setup.lua --list-packages # current default repo/AUR package list
./setup.lua --no-aur     # skip AUR apps/themes, including Spotify and VS Code
./setup.lua --no-nvim    # do not bootstrap or modify a Neovim config
./setup.lua --no-services # do not enable or start system/user services
./setup.lua --no-lid     # leave the system lid policy alone
./setup.lua --no-theme   # skip GTK/Qt theme setup
./setup.lua --no-anim    # accepted for compatibility; output is static
./setup.lua --help
```

Skip flags can be combined with `--auto`, `--config` or `--packages`.
`--packages` leaves desktop configuration and services alone. `--config` requires
Quickshell and LuaJIT to be installed already and still configures services/lid
policy unless those actions are skipped. Without a terminal, select an explicit
mode; the wizard will not silently accept defaults.

Flags pass through the bootstrap too (use `--list-packages` in the local clone):

```bash
luajit <(curl -fsSL https://github.com/PRIEYAN/VerumDot/raw/main/install.lua) --auto
```

### Updating an existing installation

Run the same bootstrap command and choose **Update existing rice**, or select it directly:

```bash
luajit <(curl -fsSL https://github.com/PRIEYAN/VerumDot/raw/main/install.lua) --update
```

The bootstrap fetches GitHub `main` into `~/.local/share/VerumDot` and fast-forwards
that clean source checkout. Update mode then:

- Checks every dependency in the selected groups. Installed packages are skipped;
  missing repo/AUR packages are installed. Adding dependencies includes a full Arch
  system upgrade to keep Qt and Quickshell compatible. Pacman/AUR transaction
  questions remain visible, including package replacements.
- Backs up `~/.config/hypr` before deploying the latest rice and repairing links.
  Existing single-line values in `config/settings.lua` are merged into the new
  settings file; newly introduced settings keep the release defaults. Other rice
  customizations are retained in the timestamped backup, rather than merged.
- Reapplies the selected theme, editor overlay, lid policy and current services.
  Retired services are offered for disabling before the current services start.
- Asks separately before disabling each retired service or removing each retired
  package. Enter means **keep**. Package removal uses `pacman -R`, preserving
  dependencies and allowing pacman to refuse removal if another package needs it.
  Declined or failed removals stay in the record for the next update.

Choices and manifests are saved at `~/.local/state/verumdot/install.json`
(or `$XDG_STATE_HOME/verumdot/install.json`) after a successful full install/update.
An older installation without a record uses the default dependency groups on its
first update, preserves its machine settings, and establishes a baseline without
suggesting package/service removals. Later updates compare against that record.
`--no-services`, `--no-theme`, `--no-lid`, `--no-nvim` and `--no-aur` are supported.
Log out and back in afterward to start the refreshed desktop session.

From the separate source checkout, use `git pull --ff-only && ./setup.lua --update`.
Preview its local plan with `./setup.lua --update --dry-run`; the bootstrap's own
`--dry-run` previews fetching only and does not contact GitHub.

For release changes, maintain package groups and service requirements in
`lib/lua/rice/installer.lua`. Removing an entry from
those catalogues makes it eligible for the next update's optional retirement prompt.

### After install

1. Drop wallpapers into `~/Pictures/Wallpapers/`
2. Log out, pick the **Hyprland** session, log back in
3. Reload anytime: `hyprctl reload` (the config is Lua — see [LUA_MIGRATION.md](LUA_MIGRATION.md))

When no output is detected, setup leaves `monitor_output = ""` (any display) so a desktop
or another laptop is not tied to `eDP-1`. Adjust `~/.config/hypr/config/settings.lua` if needed
(`hyprctl monitors` lists outputs). A changed lid policy takes effect after reboot;
setup does not restart logind in the middle of your session.

### Quickshell and dependencies

The launcher, control centre, Spotify card and keybind viewer live under
`~/.config/hypr/apps/quickshell/`. Setup repairs their `shared -> ../shared` imports,
links the named configs under `~/.config/quickshell/`, and checks the required Qt
and Quickshell modules with a short offscreen process before deploying anything.
The native networking service needs a current Quickshell build; the audited
version is [Quickshell 0.3.2](https://quickshell.org/docs/v0.3.2/types/Quickshell.Networking/Networking/).

The six regular panels share one Qt engine in `desktop`; voice stays independent.
Hidden panels remain loaded to preserve their state and fast reopening. The user
service `verum-quickshell.service` starts through `scripts/quickshell-start.lua`.
After five minutes with every panel closed, it can request up to 16 MiB of idle
anonymous memory be moved to zram, keeping at least 96 MiB of anonymous memory
resident and allowing at most 64 MiB in swap. These are best-effort reclaim
targets, not memory limits. Reclaim skips active dictation, hotspot operations,
other apps in the service's cgroup, and systems with disk swap. Zram stores
compressed pages in RAM; reopening may bring those pages back into normal RAM.
On a zram-only system, targeted reclaim bypasses the additional zswap cache for
that app's cgroup. Existing zswap entries are allowed to drain normally.

`scripts/background-memory.lua` also checks Spotify once a minute without a
resident helper daemon. It requests at most 16 MiB every five minutes only after
Spotify has been paused/stopped, unseen on every monitor, and below 2% of one
CPU core for five minutes of consecutive observations. It keeps a 128 MiB warm
anonymous-memory target and a 128 MiB swap target cap. It only touches a separate
application scope containing Spotify processes; processes in the shared login
scope are excluded. These are best-effort targets, and memory may return as soon
as the application needs it. Firefox, audio, networking, VPN/container services
and the compositor remain under normal kernel memory management. The policy
does not freeze, close or restart applications. Its observations are stored in
`$XDG_RUNTIME_DIR/verum-memory/background.json`; remove the `backgroundMemory`
process and its timer from `apps/quickshell/desktop/shell.qml` to disable it.

The desktop service stops with `graphical-session.target`, and its starter
refreshes stale compositor environment after a new login. Waybar event readers use native LuaJIT sockets and owned child processes, which exit when their module exits or the bar reloads.

The installer includes LuaJIT for native helpers and Unix-socket event readers, `libnotify`, the Qt QML/SVG/Wayland/image/multimedia packages,
`hyprpolkitagent`, and the networking/audio/power services used by the control
centre. Fonts include Inter and Nerd Fonts; sensor statistics use `lm_sensors`.
`qt5ct` and `kvantum-qt5` are repository packages, not AUR extras.
`./setup.lua --list-packages` is the authoritative default list; `packages.txt` is
an older reference and should not be piped into a package manager.

Setup also links Hypridle and Hyprlock configs into their standard search paths,
creates GTK and Qt settings on fresh homes, and seeds
`assets/current-wallpaper` and `assets/lock-wallpaper`. Existing valid wallpaper
choices are retained. The default overlay also installs Neovim, ripgrep, fd and
unzip; `--no-nvim` skips these overlay dependencies and deployment (selecting
Neovim as your editor still installs the editor itself). A fresh Neovim config
uses the LazyVim starter; its plugins download on first launch.
Legacy eww and the manually invoked AnyDesk helper are not part of the default
desktop. AnyDesk requires its own separately installed package.

If setup reports a module error, inspect the terminal output. Avoid mixing
an old Quickshell binary with newly upgraded Qt libraries. Reinstall matching
packages through `./setup.lua --packages`, then retry config deployment. To debug
a panel from inside a Hyprland session:

```bash
qs -p ~/.config/hypr/apps/quickshell/controlcenter --no-color
```

### Login splash and full desktop reload

Login runs `scripts/session-start.lua start`. **Super+Ctrl+Shift+R** runs the same
coordinator in `reload` mode: it shows the splash, reloads Hyprland's configuration,
and restarts the wallpaper, Waybar, shared panels, voice UI, battery watchers,
hypridle, Mako, and network/Bluetooth applets. Installed Eww and enabled session
Polkit support are included. Open applications and workspaces stay running.
Plain `hyprctl reload` remains a configuration-only reload.

Startup workers run in parallel. The splash waits for all installed, enabled
components to report ready: mapped wallpaper/Waybar on every active output,
responding panel IPC and notification/applet D-Bus endpoints, and stable watcher
processes. Every Quickshell panel endpoint is checked, and all services are
checked again before the splash closes. Reload also removes old standalone
panel instances and surviving Waybar module processes. Each startup has a unique
token, so an earlier successful run cannot release a later splash. Repeated
reload requests are ignored while one is active.

The silent video fades in only after decoding frames, loops while startup runs,
and fades out over 280ms after readiness. Failed or stalled components never trap
the desktop: the overlay fades away after 12 seconds, with a separate 15-second
process watchdog. **Escape dismisses the splash immediately** while the reload
continues. A Hyprland binding also stops a frozen splash if Qt cannot respond;
Escape keeps its normal behavior when there is no splash. Missing or invalid
media does not block service startup.

```bash
# Preview only the splash against the live desktop:
~/.config/hypr/scripts/splash.lua
# Reload configuration and all startup components:
~/.config/hypr/scripts/session-start.lua reload
```

Diagnostics are in `~/.cache/hypr/startup.log`, `~/.cache/hypr/splash.log`, and
`~/.cache/hypr/waybar-start.log`. Replace `assets/splash.mp4` to change the video.
See [startup and splash implementation notes](apps/quickshell/splash/README.md).

### Safe preview and config repair

```bash
./setup.lua --auto --dry-run
./setup.lua --config --no-services --no-lid --no-nvim
```

The bootstrap's `--dry-run` prints only its fetch/handoff plan without cloning;
run the local `setup.lua --dry-run` to inspect the full dependency/config plan.

### Installer validation

Run the Lua suite and preview the installer locally:

```sh
luajit tests/run.lua
./setup.lua --auto --dry-run
./install.lua --update --dry-run
```

The suite covers JSON/process boundaries, hotspot profile persistence and QR encoding,
MAC rollback, memory eligibility, voice hold/toggle behavior, saved user data,
installer manifests/backups, real QML job serialization and application cgroup isolation.
Hardware/network mutations are mocked. A full fresh-machine installation still needs
validation in a disposable Arch environment.

### Migrate

```bash
./setup.lua          # full
./setup.lua --config # if packages are already installed
```

Live config always lands at `~/.config/hypr`.

---

## Keybinds

### Launch

| Bind | Action |
|------|--------|
| `SUPER` + `Return` / `T` | Terminal (Kitty) |
| `SUPER` + `Space` / `R` | App launcher |
| `SUPER` + `W` | Browser (Firefox) |
| `SUPER` + `E` | Files (Nautilus) |
| `SUPER` + `C` | Editor (VS Code) |
| `SUPER` + `L` | Lock screen |
| `XF86PowerOff` | Power menu |

### Windows

| Bind | Action |
|------|--------|
| `SUPER` + `Q` | Kill window |
| `SUPER` + `F` | Fullscreen |
| `SUPER` + `Tab` / `Shift` + `Tab` | Focus next / previous |
| `SUPER` + drag `LMB` / `RMB` | Move / resize |

### Workspaces

| Bind | Action |
|------|--------|
| `SUPER` + `1`–`0` | Switch workspace |
| `SUPER` + `CTRL` + `SHIFT` + `1`–`0` | Move window to workspace |
| `SUPER` + `CTRL` + `←` / `→` | Previous / next workspace |
| `SUPER` + scroll | Cycle workspaces |
| `SUPER` + `CTRL` + `SHIFT` + `↑` / `↓` | Open / close hidden workspace |
| `SUPER` + `CTRL` + `SHIFT` + `R` | Reload config and all desktop startup services, with splash |

### System

| Bind | Action |
|------|--------|
| `SUPER` + `P` | Performance mode (performance → battery → normal) |
| `SUPER` + `SHIFT` + `W` | Wallpaper picker |
| `SUPER` + `CTRL` + `SHIFT` + `W` | Lock-screen wallpaper picker |
| `SUPER` + `N` | Dismiss notification |
| `SUPER` + `SHIFT` + `N` | Dismiss all |
| `SUPER` + `CTRL` + `N` | Toggle do-not-disturb |
| `Print` | Full screenshot |
| `SHIFT` + `Print` | Region screenshot |
| Brightness / volume keys | Adjust (volume boosts to 150%) |

### Editor (Neovim)

Applies inside Neovim once the overlay is deployed — see [`apps/nvim/`](apps/nvim/).

| Bind | Action |
|------|--------|
| `CTRL` + `SHIFT` + `` ` `` | Toggle the terminal dock (also `CTRL` + `` ` ``) |
| `CTRL` + `B` | Toggle the explorer rail |
| `SPACE` + `e` | Focus the explorer |
| `SPACE` + `tt` | Toggle the terminal dock |
| `Esc` `Esc` | Leave terminal mode |

### Cursor and gestures

VerumDot prefers hardware cursor rendering by default. Check the active path
for each display with `hyprctl -j monitors | jq '.[] | {name, hardwareCursorsInUse}'`.

VerumDot detects touchpads at startup and on config reload. Adjust
`touchpad_sensitivity` in `config/settings.lua` from `-1.0` to `1.0` for slower
or faster flat tracking. Run `hyprctl reload` after connecting a new trackpad.

| Gesture | Action |
|---------|--------|
| 3-finger swipe ←→ | Change workspace |
| 4-finger swipe ↑ | Open hidden workspace (from workspace 1) |
| 4-finger swipe ↓ | Close hidden workspace |

Screenshots → `~/Pictures/Screenshots` (+ clipboard).

---

## Tree

```
VerumDot/
├── install.lua            # one-command bootstrap (clone + setup)
├── setup.lua              # interactive installer
├── packages.txt          # historical reference; setup.lua --list-packages is current
├── hyprland.lua          # entry — requires config/*
├── config/               # Lua config: settings, env, monitors, look, input, rules, binds, autostart
├── LUA_MIGRATION.md      # hyprlang → Lua: what changed, update/rollback command
├── shaders/              # GLSL brightness boost
├── scripts/
│   ├── hyprland-lua-update.lua   # upgrade Hyprland + switch to the Lua config
│   ├── wallpaper.lua
│   ├── screenshot.lua
│   ├── battery-alert.lua
│   └── theme-install.lua
└── apps/
    ├── waybar/           # bar + module scripts
    ├── quickshell/       # launcher, control centre, Spotify, keybinds
    ├── rofi/             # fallback launcher & menus
    ├── hyprlock/
    ├── hypridle/
    ├── kitty/
    ├── nvim/             # VS Code layout overlay (glass panes)
    ├── mako/
    ├── eww/              # legacy panels
    └── theme/            # PureBlackGlass
```

---

## Details

- **Wallpapers** — `~/Pictures/Wallpapers/`; desktop/lock images are linked as `assets/current-wallpaper` and `assets/lock-wallpaper`
- **Theme refresh** — `~/.config/hypr/scripts/theme-install.lua`
- **Legacy GTK glass** — GTK3 panels use `apps/theme/gtk-3.0/gtk.css`. The Lua PlayOnLinux launcher applies the dark GTK palette and existing compositor glass rules. The former Python monkeypatch is removed; application-owned wxPython painting follows the application itself.
- **Neovim glass** — the panes are painted by `apps/nvim/lua/verum/palette.lua` and made see-through by `transparent_background_colors` in `apps/kitty/kitty.conf`; the two lists must match, or a pane goes opaque. `setup.lua --no-nvim` skips the overlay entirely
- **Glass Spotify** — window opacity rule in `config/rules.lua`; quickshell dropdown via Waybar click
- **NVIDIA / lid** — comments in `config/env.lua`, `config/binds.lua` and `apps/hypridle/hypridle.conf`
- **Eye comfort** — needs `hyprsunset`; the toggle manages the daemon directly (see the note in `apps/waybar/scripts/eye-comfort-toggle.lua` for why not redshift)
- **Performance mode** — needs `cpupower` for governor switching; degrades quietly without it

---

## Contributing

Issues and PRs welcome — read [CONTRIBUTING.md](CONTRIBUTING.md) first. The
short version: pure black, white type, no accent colors, portable paths, and
new menus go through Rofi.

Running VerumDot? Post a screenshot in
[Discussions](https://github.com/PRIEYAN/VerumDot/discussions) — I want to see
what you did with it.

## License

[MIT](LICENSE) — take it, fork it, make it yours.

---

<div align="center">

**VerumDot** — where the desktop stops arguing with itself.

<sub>If this saved you a weekend of config editing, leave a ⭐</sub>

</div>

### Lua runtime and hotspot indicator

Rice-owned runtime scripts and installers use LuaJIT; tests are Lua too.
The active hotspot indicator uses a pure white icon, transparent background,
and a small white dot beneath the icon. It covers either the Wi-Fi or
Ethernet glyph while sharing is active.

New launcher applications enter separate systemd scopes, so their processes do
not inherit the Quickshell memory policy. The regular panels remain loaded for
fast reopening. No application is forced entirely into swap.
