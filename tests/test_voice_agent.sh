#!/usr/bin/env bash
# Hermetic streaming tests: no microphone, compositor, clipboard or services.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TEST_VOICE_ROOT=$work
export XDG_RUNTIME_DIR=$work/runtime XDG_STATE_HOME=$work/state XDG_DATA_HOME=$work/data
mkdir -p "$work/bin" "$XDG_RUNTIME_DIR" "$XDG_STATE_HOME" "$XDG_DATA_HOME/verumdot/voice/bin"
ffmpeg -nostdin -loglevel error -f lavfi -i 'sine=frequency=440:duration=1:sample_rate=16000' -f s16le "$work/sample.pcm"
export PATH="$work/bin:$PATH"
cat > "$work/bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
if [[ $* == *is-active* ]]; then
    [[ $* == *verumdot-voice.service* ]] && exit 0
    [[ -e $TEST_VOICE_ROOT/dictation-active ]] && exit 0
    exit 3
fi
printf '%s\n' "$*" >> "$TEST_VOICE_ROOT/systemctl-calls"
MOCK
cat > "$work/bin/pw-record" <<'MOCK'
#!/usr/bin/env bash
if [[ ${TEST_VOICE_STREAM:-0} == 1 ]]; then
    for i in {1..6}; do cat "$TEST_VOICE_ROOT/sample.pcm" >> "${!#}"; sleep 0.4; done
else cat "$TEST_VOICE_ROOT/sample.pcm" > "${!#}"; fi
MOCK
cat > "$work/bin/curl" <<'MOCK'
#!/usr/bin/env bash
[[ " $* " == *' language=en '* && " $* " != *' language=auto '* ]] || exit 1
printf '%s' '{"text":"  Hello\nworld.  "}'
MOCK
cat > "$work/bin/hyprctl" <<'MOCK'
#!/usr/bin/env bash
printf '{"address":"%s","pid":1234}' "${TEST_VOICE_FOCUS:-0x123}"
MOCK
cat > "$work/bin/ps" <<'MOCK'
#!/usr/bin/env bash
if [[ ${TEST_VOICE_TERMINAL:-0} == 1 ]]; then
    printf '1234 1 ? -1\n2222 1234 pts/4 2222\n3333 2222 pts/4 2222\n'
else printf '1234 1 ? -1\n'; fi
MOCK
cat > "$work/bin/wtype" <<'MOCK'
#!/usr/bin/env bash
cat >> "$TEST_VOICE_ROOT/typed"
# Prove a commit happened while capture was still running.
read -r pid _ < "$XDG_RUNTIME_DIR/verumdot-voice/recorder.pid"
kill -0 "$pid" 2>/dev/null && touch "$TEST_VOICE_ROOT/live-commit"
exit 0
MOCK
cat > "$work/bin/wl-copy" <<'MOCK'
#!/usr/bin/env bash
cat > "$TEST_VOICE_ROOT/clipboard"
MOCK
cat > "$work/bin/wl-paste" <<'MOCK'
#!/usr/bin/env bash
cat "$TEST_VOICE_ROOT/clipboard"
MOCK
cat > "$work/bin/systemd-run" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TEST_VOICE_ROOT/service-calls"
while [[ $1 == --* ]]; do shift; done
exec "$@"
MOCK
cat > "$XDG_DATA_HOME/verumdot/voice/bin/text-probe" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "${TEST_VOICE_EDITABLE:-EDITABLE}"
MOCK
printf '#!/usr/bin/env bash\nexit 0\n' > "$work/bin/notify-send"
chmod +x "$work/bin/"* "$XDG_DATA_HOME/verumdot/voice/bin/text-probe"
agent=$root/scripts/voice-agent.sh
"$agent" init
jq -e '.enabled == false and .phase == "off" and .mode == "hold"' "$XDG_RUNTIME_DIR/verumdot-voice/state.json" >/dev/null
"$agent" mode toggle
[[ $(jq -r .mode "$XDG_STATE_HOME/verumdot/voice.json") == toggle ]]
"$agent" key-up
[[ ! -e $XDG_RUNTIME_DIR/verumdot-voice/stop-request ]]
touch "$work/dictation-active"
"$agent" escape
[[ -e $XDG_RUNTIME_DIR/verumdot-voice/stop-request ]]
jq -e '.holdReleased == true' "$XDG_RUNTIME_DIR/verumdot-voice/state.json" >/dev/null
rm "$work/dictation-active" "$XDG_RUNTIME_DIR/verumdot-voice/stop-request"
"$agent" mode hold
"$agent" escape
[[ ! -e $XDG_RUNTIME_DIR/verumdot-voice/stop-request ]]
touch "$work/dictation-active"
"$agent" key-up
[[ -e $XDG_RUNTIME_DIR/verumdot-voice/stop-request ]]
if "$agent" mode toggle 2>/dev/null; then echo 'Mode changed during recording' >&2; exit 1; fi
rm "$work/dictation-active" "$XDG_RUNTIME_DIR/verumdot-voice/stop-request"
TEST_VOICE_STREAM=1 "$agent" _record 0x123
[[ $(cat "$work/typed") == 'Hello world.' ]]
[[ $(wc -l < "$work/typed") == 0 ]]
[[ -e $work/live-commit && ! -e $work/clipboard ]]
[[ ! -e $XDG_RUNTIME_DIR/verumdot-voice/recording.pcm ]]
rm "$work/typed"
TEST_VOICE_EDITABLE=NO_ELEMENT TEST_VOICE_TERMINAL=1 "$agent" _record 0x123
[[ $(cat "$work/typed") == 'Hello world.' && ! -e $work/clipboard ]]
[[ $(wc -l < "$work/typed") == 0 ]]
rm "$work/typed"
TEST_VOICE_EDITABLE=NO_ELEMENT "$agent" _record 0x123
[[ ! -e $work/typed && $(cat "$work/clipboard") == 'Hello world.' ]]
rm "$work/clipboard"
TEST_VOICE_EDITABLE=NOT_EDITABLE "$agent" _record 0x123
[[ ! -e $work/typed && $(cat "$work/clipboard") == 'Hello world.' ]]
grep -q -- '--unit=verumdot-voice-clipboard' "$work/service-calls"
[[ -z $(find "$XDG_RUNTIME_DIR/verumdot-voice" -name 'clipboard.*' -print -quit) ]]
[[ $(jq -r .transcript "$XDG_RUNTIME_DIR/verumdot-voice/state.json") == '' ]]
rm "$work/clipboard"
TEST_VOICE_FOCUS=0x456 "$agent" _record 0x123
[[ ! -e $work/typed && $(cat "$work/clipboard") == 'Hello world.' ]]
[[ ! -e $XDG_RUNTIME_DIR/verumdot-voice/recording.pcm ]]
"$agent" disable
jq -e '.enabled == false and .phase == "off" and .transcript == ""' "$XDG_RUNTIME_DIR/verumdot-voice/state.json" >/dev/null
printf 'PASS: modes, hold release, live incremental commit, no duplicate prefix, no Enter, editable field avoids clipboard, non-input/focus change copies, no menu transcript, cleanup\n'
