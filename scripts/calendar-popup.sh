#!/usr/bin/env bash
# Calendar dropdown: native Quickshell surface, attached to Waybar.
_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)
exec "$_dir/qs-toggle.sh" calendar calendar
