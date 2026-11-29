#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/repo/scripts" "$work/repo/config" "$work/bin" "$work/runtime"
cp "$root/scripts/voice-agent.sh" "$work/repo/scripts/"
cp "$root/config/settings.lua" "$work/repo/config/"
export XDG_RUNTIME_DIR="$work/runtime" XDG_STATE_HOME="$work/state"
export PATH="$work/bin:$PATH"
cat > "$work/bin/hyprctl" <<'MOCK'
#!/usr/bin/env bash
if [[ $* == '-j binds' ]]; then printf '[{"key":"T","modmask":64}]'; else echo ok; fi
MOCK
printf '#!/bin/sh\nexit 3\n' > "$work/bin/systemctl"
printf '#!/bin/sh\nexit 0\n' > "$work/bin/notify-send"
chmod +x "$work/bin/"*
agent=$work/repo/scripts/voice-agent.sh
"$agent" bind-key 'SUPER+V'
grep -q 'voice_key = "SUPER + V"' "$work/repo/config/settings.lua"
jq -e '.key == "SUPER + V"' "$work/runtime/verumdot-voice/state.json" >/dev/null
"$agent" mode toggle
"$agent" init
jq -e '.key == "SUPER + V" and .mode == "toggle"' "$work/runtime/verumdot-voice/state.json" >/dev/null
if "$agent" bind-key 'SUPER + T' 2>/dev/null; then exit 1; fi
if "$agent" bind-key 'V"; os.execute("false")' 2>/dev/null; then exit 1; fi
grep -q 'voice_key = "SUPER + V"' "$work/repo/config/settings.lua"
"$agent" bind-key Control_R
"$agent" init
jq -e '.key == "Control_R"' "$work/runtime/verumdot-voice/state.json" >/dev/null
printf 'PASS: save, normalization, persistence, conflict rejection, injection rejection, modifier key\n'
