#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export XDG_RUNTIME_DIR="$work/run" XDG_STATE_HOME="$work/state" HOLD_TEST="$work"
mkdir -p "$work/bin" "$work/run/verumdot-voice" "$work/state/verumdot"
export PATH="$work/bin:$PATH"
printf '{"mode":"hold"}' > "$work/state/verumdot/voice.json"
# Present this test's live process as an already-loaded engine.
stat=$(cat /proc/$$/stat); stat=${stat##*) }; read -ra fields <<< "$stat"
printf '%s %s\n' "$$" "${fields[19]}" > "$work/run/verumdot-voice/engine.pid"
cat > "$work/bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
[[ $* == *is-active* && $* == *verumdot-voice.service* ]]
MOCK
cat > "$work/bin/systemd-run" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$HOLD_TEST/starts"
MOCK
printf '#!/bin/sh\nexit 0\n' > "$work/bin/gdbus"
printf '#!/bin/sh\necho "Volume: 0.7"\n' > "$work/bin/wpctl"
printf '#!/bin/sh\nprintf '\''{"address":"0x123"}'\''\n' > "$work/bin/hyprctl"
chmod +x "$work/bin/"*
agent=$root/scripts/voice-agent.sh
"$agent" key-down & press=$!
sleep 0.25
"$agent" key-up
wait "$press"
[[ ! -e $work/starts ]]
jq -e '.holdReleased == true' "$work/run/verumdot-voice/state.json" >/dev/null
"$agent" key-down & press=$!
sleep 0.4
[[ ! -e $work/starts ]]
wait "$press"
[[ $(wc -l < "$work/starts") == 1 ]]
jq -e '.holdReleased == false' "$work/run/verumdot-voice/state.json" >/dev/null
"$agent" key-up
rm "$work/starts"
# A new press must not inherit the old press's elapsed time.
"$agent" key-down & first=$!
sleep 0.3
"$agent" key-up
"$agent" key-down & second=$!
sleep 0.3
"$agent" key-up
wait "$first"; wait "$second"
[[ ! -e $work/starts ]]
"$agent" key-down & press=$!
sleep 0.2
"$agent" cancel
wait "$press"
[[ ! -e $work/starts ]]
"$agent" mode toggle
"$agent" key-down
[[ $(wc -l < "$work/starts") == 1 ]]
printf 'PASS: short press ignored, 0.7s threshold, release/repress isolation, cancellation, immediate toggle\n'
