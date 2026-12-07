#!/bin/sh
# Keep only saved pads that contain text, then show those pads. Xpad's --quit
# closes its current process first so empty windows cannot remain on screen.
config_dir=${XDG_CONFIG_HOME:-"$HOME/.config"}
pad_dir="$config_dir/xpad"

# Quit first so Xpad has finished writing its saved pad metadata.
xpad --quit

for info in "$pad_dir"/info-*; do
    [ -f "$info" ] || continue
    content_name=$(sed -n 's/^content //p' "$info" | head -n 1)
    if [ -z "$content_name" ] || [ ! -s "$pad_dir/$content_name" ]; then
        rm -f "$info"
        [ -z "$content_name" ] || rm -f "$pad_dir/$content_name"
    fi
done

# Reopen only the remaining nonempty pads.
exec xpad --no-new --show
