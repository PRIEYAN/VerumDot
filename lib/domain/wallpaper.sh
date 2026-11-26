#!/usr/bin/env bash
# domain/wallpaper.sh — desktop and lock-screen wallpapers (separate, independent choices).

hypr::use core/guard core/log core/paths os/proc os/state os/hypr

readonly WALLPAPER_KEY=wallpaper
readonly WALLPAPER_LOCK_KEY=wallpaper-lock
readonly -a WALLPAPER_EXTENSIONS=(jpg jpeg png webp)

# wallpaper::_resolve <path> — the path if it is a usable image, else the
# configured default. Hyprland's own stock wallpaper is explicitly rejected:
# restoring it is never what the user meant, and it is what a stale cache
# from a fresh install points at.
wallpaper::_resolve() {
  local image=$1
  [[ -f $image && $image != /usr/share/hypr/* ]] || image=$HYPR_WALLPAPER_DEFAULT
  printf '%s' "$image"
}

wallpaper::current() {
  wallpaper::_resolve "$(state::get "$WALLPAPER_KEY" "$HYPR_WALLPAPER_DEFAULT")"
}

wallpaper::lock_current() {
  local image
  image=$(state::get "$WALLPAPER_LOCK_KEY" "")
  [[ -n $image && -f $image ]] || image=$(wallpaper::current)
  printf '%s' "$image"
}

# wallpaper::list — every image in the wallpaper directory, sorted.
wallpaper::list() {
  [[ -d $HYPR_WALLPAPER_DIR ]] || return 0
  local -a predicate=()
  local ext
  for ext in "${WALLPAPER_EXTENSIONS[@]}"; do
    (( ${#predicate[@]} )) && predicate+=(-o)
    predicate+=(-iname "*.${ext}")
  done
  find "$HYPR_WALLPAPER_DIR" -maxdepth 1 -type f \( "${predicate[@]}" \) | sort
}

# wallpaper::set <path> — make it the desktop wallpaper.
wallpaper::set() {
  local image; image=$(wallpaper::_resolve "$1")

  state::set "$WALLPAPER_KEY" "$image"
  ln -sfn -- "$image" "$HYPR_WALLPAPER_LINK"

  # The lock screen follows the desktop only until a lock-specific wallpaper
  # has been chosen. Without this test, changing the desktop wallpaper also
  # silently changed a lock screen the user had deliberately pinned.
  state::exists "$WALLPAPER_LOCK_KEY" || ln -sfn -- "$image" "$HYPR_LOCK_WALLPAPER_LINK"

  wallpaper::_push "$image"
}

wallpaper::set_lock() {
  local image; image=$(wallpaper::_resolve "$1")
  # hyprlock reads the file at lock time, so there is no daemon to poke:
  # recording the choice and repointing the symlink is the whole job.
  state::set "$WALLPAPER_LOCK_KEY" "$image"
  ln -sfn -- "$image" "$HYPR_LOCK_WALLPAPER_LINK"
}

# wallpaper::_push <image> [transition] — hand it to awww on every output.
#
# awww keeps the old image on screen and cross-fades into the new one, so a
# change never exposes the compositor background underneath. (hyprpaper tore
# its surface down per change, which is what flashed Hyprland's stock
# wallpaper, and it depends on the hyprtoolkit/hyprgraphics stack, which broke
# hyprpaper outright when libjxl was bumped.)
readonly WALLPAPER_TRANSITION_DURATION=0.7
wallpaper::_push() {
  # `random` picks a different effect (fade, wipe, wave, grow, outer, …) per change.
  local image=$1 transition=${2:-random}
  proc::quiet awww img "$image" \
    --resize crop \
    --transition-type "$transition" \
    --transition-duration "$WALLPAPER_TRANSITION_DURATION" \
    --transition-fps 60 \
    --transition-bezier .22,1,.36,1 \
    || log::warn "awww could not set $image"
}

# wallpaper::init — called once at session start.
wallpaper::init() {
  wallpaper::_ensure_daemon
  local image; image=$(wallpaper::current)
  state::set "$WALLPAPER_KEY" "$image"
  ln -sfn -- "$image" "$HYPR_WALLPAPER_LINK"
  # No transition at login: the splash is covering the screen, and fading in
  # from black would only delay the moment the desktop looks finished.
  wallpaper::_push "$image" none
  # Restore the lock screen's own choice, or point it at the desktop
  # wallpaper, so hyprlock never falls back to a flat colour.
  ln -sfn -- "$(wallpaper::lock_current)" "$HYPR_LOCK_WALLPAPER_LINK"
}

wallpaper::_daemon_ready() { awww query >/dev/null 2>&1; }

wallpaper::_ensure_daemon() {
  wallpaper::_daemon_ready && return 0
  pgrep -x awww-daemon >/dev/null 2>&1 || setsid -f awww-daemon >/dev/null 2>&1
  # Poll the daemon's IPC rather than sleeping blindly, so the first `img`
  # call cannot race its startup.
  local attempts=50
  while (( attempts-- > 0 )); do
    wallpaper::_daemon_ready && return 0
    sleep 0.1
  done
  log::warn "awww-daemon did not come up in time"
  return 1
}
