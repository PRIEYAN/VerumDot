#!/usr/bin/env bash
# Opt in a legacy wxPython application to the shared GTK glass palette.
# The Python hook is scoped to this process tree; other Python tools retain
# their normal startup and colours. Usage: wxgtk-glass-launch.sh command ...
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)
export HYPR_WXGTK_GLASS=1
export PYTHONPATH="${script_dir}/../apps/theme/wxgtk${PYTHONPATH:+:${PYTHONPATH}}"
exec "$@"
