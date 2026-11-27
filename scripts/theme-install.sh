#!/usr/bin/env bash
# Installs the hypr-owned theme by symlinking it into the XDG paths that
# GTK, Qt, KDE and xdg-desktop-portal insist on reading.
#
# All real content stays in apps/theme so it remains part of this repo; only
# links are placed outside it.
#
#   theme-install.sh            install (backing up anything it replaces, once)
#   theme-install.sh uninstall  remove the links and restore the backups
#
# The set of links is declared once, in THEME_LINKS, and both install and
# uninstall walk it. They used to carry separate hand-maintained lists, so
# adding a link meant remembering to add its removal too.

# --- library bootstrap -----------------------------------------------------
# Identical in every executable regardless of its depth: walk up until lib/
# is found, then hand over. See lib/bootstrap.sh.
_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)
while [ "$_dir" != "/" ] && [ ! -f "$_dir/lib/bootstrap.sh" ]; do _dir=$(dirname "$_dir"); done
# shellcheck source=/dev/null
source "$_dir/lib/bootstrap.sh"
unset _dir
set -e
hypr::use core/cli core/guard core/log core/paths os/proc os/ini os/symlink

HYPR_LOG_LEVEL=${HYPR_LOG_LEVEL:-info}   # this command narrates by design

readonly CONFIG="${XDG_CONFIG_HOME}"
readonly SHARE="${XDG_DATA_HOME}"
readonly WHITE_ICONS="${HYPR_THEME}/icons/kora-white"

# "source-under-apps/theme : absolute target"
readonly -a THEME_LINKS=(
  "gtk-3.0/gtk.css                 : ${CONFIG}/gtk-3.0/gtk.css"
  "gtk-4.0/gtk.css                 : ${CONFIG}/gtk-4.0/gtk.css"
  "wxgtk/playonlinux4              : ${HOME}/.local/bin/playonlinux4"
  "wxgtk/playonlinux4.desktop      : ${SHARE}/applications/playonlinux4.desktop"
  "portal/portals.conf             : ${CONFIG}/xdg-desktop-portal/portals.conf"
  "qt/PureBlack.conf               : ${CONFIG}/qt5ct/colors/PureBlack.conf"
  "qt/PureBlack.conf               : ${CONFIG}/qt6ct/colors/PureBlack.conf"
  "kvantum/PureBlackGlass          : ${CONFIG}/Kvantum/PureBlackGlass"
  "color-schemes/PureBlack.colors  : ${SHARE}/color-schemes/PureBlack.colors"
  "icons/kora-white                : ${SHARE}/icons/kora-white"
  # Kate: Nautilus-style glass (Kvantum theme, window colours, editor theme)
  "kvantum/NautilusGlass               : ${CONFIG}/Kvantum/NautilusGlass"
  "color-schemes/NautilusGlass.colors  : ${SHARE}/color-schemes/NautilusGlass.colors"
  "kate/nautilus-glass.theme           : ${SHARE}/org.kde.syntax-highlighting/themes/nautilus-glass.theme"
)

# Qt UI fonts, matching what GTK/libadwaita (Nautilus) render with. qt6ct's
# own font beats kdeglobals for every Qt app, so without this Kate drew its
# whole interface in whatever qt6ct last held. Qt5 and Qt6 serialise QFont
# differently, hence two spellings of the same fonts.
readonly QT6_FONT_UI='"Google Sans Flex,11,-1,5,500,0,0,0,0,0,0,0,0,0,0,1,Medium"'
readonly QT6_FONT_MONO='"JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"'
readonly QT5_FONT_UI='"Google Sans Flex,11,-1,5,57,0,0,0,0,0,Medium"'
readonly QT5_FONT_MONO='"JetBrainsMono Nerd Font,11,-1,5,50,0,0,0,0,0,Regular"'

# link_parts <entry> — split an entry into SOURCE and TARGET, trimmed.
link_parts() {
  local entry=$1
  SOURCE="${HYPR_THEME}/$(printf '%s' "${entry%%:*}" | xargs)"
  TARGET=$(printf '%s' "${entry#*:}" | xargs)
}

# ---------------------------------------------------------------------------
# White folder icons, derived from an installed grey theme
# ---------------------------------------------------------------------------
build_white_icons() {
  # The bundled white icons already work on a fresh machine. Rebuilding them
  # is optional and must not mutate the tracked theme during every setup.
  [[ -f "$WHITE_ICONS/index.theme" ]] && return 0
  local source="${SHARE}/icons/kora-pgrey" file count
  [[ -d "$source" ]] || source=/usr/share/icons/kora-pgrey
  if [[ ! -d $source ]]; then
    log::warn 'kora-pgrey is not installed; skipping the white icon theme'
    return 1
  fi

  rm -rf -- "$WHITE_ICONS"
  mkdir -p -- "${WHITE_ICONS}/places/scalable"
  cp "$source"/places/scalable/*.svg "${WHITE_ICONS}/places/scalable/" 2>/dev/null

  # Every fill becomes white, in all three spellings these SVGs use.
  for file in "${WHITE_ICONS}"/places/scalable/*.svg; do
    sed -i -E 's/fill:rgb\([0-9]+, ?[0-9]+, ?[0-9]+\)/fill:rgb(255,255,255)/g;
               s/fill:#[0-9a-fA-F]{3,8}/fill:#ffffff/g;
               s/fill="#[0-9a-fA-F]{3,8}"/fill="#ffffff"/g' "$file"
  done

  cat >"${WHITE_ICONS}/index.theme" <<'ICON'
[Icon Theme]
Name=kora-white
Comment=kora-pgrey with pure white folder icons
Inherits=kora-pgrey,breeze-dark,Adwaita,hicolor
Directories=places/scalable

[places/scalable]
Size=48
MinSize=8
MaxSize=512
Context=Places
Type=Scalable
ICON

  guard::has gtk-update-icon-cache && proc::quiet gtk-update-icon-cache -f -t "$WHITE_ICONS"
  count=$(find "${WHITE_ICONS}/places/scalable" -name '*.svg' | wc -l)
  log::info "built the white icon theme (${count} icons)"
}

# ---------------------------------------------------------------------------
# Kate, styled after Nautilus
# ---------------------------------------------------------------------------
# Kate gets its own Kvantum theme (the rest of Qt keeps PureBlackGlass), its
# own window colour scheme — Kate applies one itself and would otherwise
# keep whatever it last had — and a matching editor theme. The menubar folds
# into the ☰ button and the toolbar goes icon-only, like a GNOME header bar.
configure_kate() {
  local katerc="${CONFIG}/katerc"
  ini::set "${CONFIG}/Kvantum/kvantum.kvconfig" Applications NautilusGlass kate
  ini::set "$katerc" UiSettings ColorScheme NautilusGlass
  ini::set "$katerc" 'KTextEditor Renderer' 'Auto Color Theme Selection' false
  ini::set "$katerc" 'KTextEditor Renderer' 'Color Theme' 'Nautilus Glass'
  ini::set "$katerc" 'Toolbar style' ToolButtonStyle NoText
  # Breeze's monochrome icons, which Kate's icon engine paints white; the
  # global kora-white set gives Kate's sidebar mixed colour/dark glyphs.
  ini::set "$katerc" Icons Theme breeze-dark
  ini::set "$katerc" General 'Show Menu Bar' false
  # A restored session carries its own copy of this ([MainWindow0 Settings]
  # in the .katesession); Ctrl+M once in Kate updates that one.
  ini::set "$katerc" MainWindow MenuBar Disabled
  log::info 'Kate: NautilusGlass (Kvantum, colours, editor theme)'
}

# ---------------------------------------------------------------------------
cmd_install() {
  log::info 'installing the hypr theme'

  build_white_icons || true

  local entry SOURCE TARGET
  for entry in "${THEME_LINKS[@]}"; do
    link_parts "$entry"
    # This compatibility launcher is optional, just like PlayOnLinux itself.
    [[ $SOURCE == "${HYPR_THEME}/wxgtk/"* && ! -x /usr/bin/playonlinux4 ]] && continue
    # The icon theme is only linked when it was actually built.
    [[ -e $SOURCE ]] || { log::warn "skipping absent source ${SOURCE}"; continue; }
    if [[ -L "$TARGET" && "$(readlink -- "$TARGET")" == "$SOURCE" ]]; then
      continue
    fi
    # Preserve every pre-existing entry, including links and later edits.
    if [[ -e "$TARGET" || -L "$TARGET" ]]; then
      local backup="${TARGET}.prehypr"
      if [[ -e "$backup" || -L "$backup" ]]; then
        backup="${TARGET}.bak.$(date +%Y%m%d-%H%M%S)-$$"
        [[ ! -e "$backup" && ! -L "$backup" ]] || return 1
      fi
      mv -- "$TARGET" "$backup"
    fi
    symlink::install "$SOURCE" "$TARGET"
  done

  # These files hold the user's own settings, so individual keys are edited
  # rather than the files being replaced.
  mkdir -p -- "${CONFIG}/Kvantum"
  ini::set "${CONFIG}/Kvantum/kvantum.kvconfig" General theme PureBlackGlass
  log::info 'Kvantum theme = PureBlackGlass'

  local toolkit file
  for toolkit in qt5ct qt6ct; do
    file="${CONFIG}/${toolkit}/${toolkit}.conf"
    ini::set "$file" Appearance color_scheme_path "${CONFIG}/${toolkit}/colors/PureBlack.conf"
    ini::set "$file" Appearance custom_palette true
    ini::set "$file" Appearance style kvantum
    [[ -d $WHITE_ICONS ]] && ini::set "$file" Appearance icon_theme kora-white
    if [[ $toolkit == qt6ct ]]; then
      ini::set "$file" Fonts general "$QT6_FONT_UI"
      ini::set "$file" Fonts fixed "$QT6_FONT_MONO"
    else
      ini::set "$file" Fonts general "$QT5_FONT_UI"
      ini::set "$file" Fonts fixed "$QT5_FONT_MONO"
    fi
    log::info "configured ${toolkit}"
  done

  configure_kate

  for toolkit in gtk-3.0 gtk-4.0; do
    file="${CONFIG}/${toolkit}/settings.ini"
    ini::set "$file" Settings gtk-application-prefer-dark-theme 1
    ini::set "$file" Settings gtk-theme-name Adwaita-dark
    ini::set "$file" Settings gtk-icon-theme-name kora-white
    ini::set "$file" Settings gtk-font-name 'Iosevka Term 10'
  done

  # On Wayland GTK3 takes its theme from gsettings, not settings.ini. This is
  # what keeps GTK3 apps (the portal file chooser included) dark now that
  # GTK_THEME is no longer exported — see config/env.lua for why it can't be.
  if guard::has gsettings; then
    proc::quiet gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'
    proc::quiet gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
  fi

  ini::set "${CONFIG}/kdeglobals" Icons Theme kora-white
  ini::set "${CONFIG}/kdeglobals" General ColorScheme PureBlack
  ini::set "${CONFIG}/dolphinrc" UiSettings ColorScheme PureBlack
  log::info 'configured kdeglobals and dolphinrc'
  log::info 'restart Kate to pick up its theme (Ctrl+M hides the menubar)'

  cat <<'NOTE'

Done. Restart the portal and any open apps:
  systemctl --user restart xdg-desktop-portal-gtk xdg-desktop-portal

Icon and font sizes are yours to set in ~/.config/dolphinrc ([IconsMode] IconSize).
NOTE
}

cmd_uninstall() {
  log::info 'removing the hypr theme links'
  local entry SOURCE TARGET
  for entry in "${THEME_LINKS[@]}"; do
    link_parts "$entry"
    symlink::remove "$TARGET"
  done
  log::info 'key edits in qt5ct/qt6ct/kdeglobals/dolphinrc/katerc were left as they are'
}

declare -A COMMANDS=(
  [install]="cmd_install|symlink the theme into the XDG paths (the default)"
  [uninstall]="cmd_uninstall|remove the links and restore backups"
)

cli::dispatch "${1:-install}" "${@:2}"
