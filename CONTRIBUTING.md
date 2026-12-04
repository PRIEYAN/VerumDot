# Contributing to VerumDot

VerumDot is one person's daily driver that grew into a rice other people
install. Contributions are welcome — but the design is opinionated, so read
this first.

## The grammar

Every change should hold the line the rest of the config holds:

- **Pure black `#000000` panels.** Not `#0a0a0a`, not "very dark grey."
- **White type, white icons.** Selection inverts to black-on-white.
- **No accent colors.** No purple, no catppuccin, no rainbow workspace dots.
- **Glass over gloss.** Depth comes from blur and opacity, not borders and shadows.
- **Rofi, not eww,** for popups and menus. The eww panels are legacy and on
  their way out; new menus go through `apps/rofi/*.rasi`.

A PR that adds a color is not a small PR. Open an issue first.

## Practical rules

- **Portable paths.** Never hardcode `/home/prieyan`. Source
  `lib/lua/rice/paths.lua`. A grep for your own username before
  you push is a good habit.
- **Runtime scripts** use `#!/usr/bin/env luajit` and shared Lua modules.
  Run `luajit tests/run.lua`. Fail gracefully when a binary is missing — not everyone has
  `cpupower` or `hyprsunset`.
- **New dependency?** Add it to `packages.txt` *and* to the matching
  package groups in `lib/lua/rice/installer.lua`. The installer is the source of
  truth; `packages.txt` is the human-readable mirror.
- **Comment the non-obvious.** The existing scripts explain *why*
  (see the redshift-vs-hyprsunset note in `eye-comfort-toggle.lua`). Match that.

## Testing a change

```bash
./setup.lua --dry-run     # prints the plan, touches nothing
Hyprland --verify-config -c ~/.config/hypr/hyprland.lua   # check Lua config edits
hyprctl reload           # reload the compositor after config edits
```

For installer changes, test in a VM or container if you can. `setup.lua` backs
up everything it replaces as `<path>.bak.<timestamp>`, but a fresh machine is
the only honest test.

## Screenshots

If your change is visual, put a screenshot in the PR. This is a rice — "looks
right" is a functional requirement.

## Commits

Plain, lowercase, descriptive. Look at `git log` and match it.
