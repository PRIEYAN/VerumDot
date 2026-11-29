#!/usr/bin/env bash
# Read compositor capabilities only when the popup opens; no idle polling.
set -u
blur=$(hyprctl -j getoption decoration:blur:enabled 2>/dev/null) || blur='{}'
motion=$(hyprctl -j getoption animations:enabled 2>/dev/null) || motion='{}'
jq -n --argjson blur "$blur" --argjson motion "$motion" \
    '{blur: ($blur.bool // (($blur.int // 0) != 0)), motion: ($motion.bool // (($motion.int // 0) != 0))}'
