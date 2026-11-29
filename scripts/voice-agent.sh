#!/usr/bin/env bash
# Native local dictation: PipeWire -> OpenWhispr whisper.cpp -> Wayland typing.
set -euo pipefail
umask 077
SELF=$(readlink -f "${BASH_SOURCE[0]}")
ROOT=$(dirname "$(dirname "$SELF")")
DATA=${XDG_DATA_HOME:-$HOME/.local/share}/verumdot/voice
RUN=${XDG_RUNTIME_DIR:?A desktop user session is required}/verumdot-voice
ENGINE=$DATA/bin/whisper-server-linux-x64-cpu
PORT=17863
PREFS=${XDG_STATE_HOME:-$HOME/.local/state}/verumdot/voice.json
mkdir -p "$RUN"
# No transcripts or recordings are written outside this private runtime folder.
state() (
    exec 8>"$RUN/state.lock"; flock 8
    local tmp; tmp=$(mktemp "$RUN/state.XXXXXX")
    if [[ -s $RUN/state.json ]]; then cat "$RUN/state.json"; else
        printf '{"enabled":false,"phase":"off","error":"","transcript":"","model":"Whisper Tiny · CPU"}'
    fi | jq "$@" > "$tmp"
    mv "$tmp" "$RUN/state.json"
)
fail() {
    state --arg error "$*" '.error=$error'
    command -v notify-send >/dev/null && notify-send -a VoiceMog "Voice to text" "$*" || true
    printf '%s\n' "$*" >&2; exit 1
}
phase() { state --arg phase "$1" '.phase=$phase | .error="" | .notice=""'; }
active() { systemctl --user is-active --quiet "$1.service"; }
escape_binding() {
    hyprctl eval "if verumdot_voice_escape then verumdot_voice_escape:set_enabled($1) end" >/dev/null 2>&1 || true
}
unit_run() {
    local unit=$1; shift
    local env_args=() key
    for key in WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP VERUMDOT_VOICE_SOURCE; do
        [[ -z ${!key:-} ]] || env_args+=("--setenv=$key=${!key}")
    done
    systemd-run --user --quiet --collect --unit="$unit" \
        --property=TimeoutStopSec=5 --property=KillMode=control-group \
        --property=UMask=0077 "${env_args[@]}" "$SELF" "$@"
}
save_pid() {
    local stat; IFS= read -r stat < "/proc/$2/stat"
    stat=${stat##*) }; read -ra fields <<< "$stat"
    printf '%s %s\n' "$2" "${fields[19]}" > "$RUN/$1.pid"
}
load_pid() {
    local stat token
    [[ -r $RUN/$1.pid ]] || return 1
    read -r pid token < "$RUN/$1.pid" 2>/dev/null || return 1
    [[ $pid =~ ^[0-9]+$ && -O /proc/$pid ]] || return 1
    IFS= read -r stat < "/proc/$pid/stat" 2>/dev/null || return 1
    stat=${stat##*) }; read -ra fields <<< "$stat"
    [[ ${fields[19]} == "$token" && ${fields[0]} != Z ]]
}
get_mode() {
    local mode
    mode=$(jq -r '.mode // empty' "$PREFS" 2>/dev/null) || mode=''
    if [[ $mode != hold && $mode != toggle ]]; then
        mode=$(sed -n 's/^[[:space:]]*voice_mode[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$ROOT/config/settings.lua")
    fi
    [[ $mode == toggle ]] && printf toggle || printf hold
}
init() {
    local key
    key=$(sed -n 's/^[[:space:]]*voice_key[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$ROOT/config/settings.lua")
    state --arg mode "$(get_mode)" --arg key "$key" '.mode=$mode | .key=$key'
}
enable() {
    # Make toolkit accessibility available for editable-field detection.
    gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus \
        --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled '<true>' >/dev/null 2>&1 || true
    if active verumdot-voice && load_pid engine; then return; fi
    [[ -x $ENGINE && -s $DATA/ggml-tiny.bin ]] || fail 'Install the Tiny engine and model first (Install model in the popup).'
    ss -Hlt 'sport = :17863' | read -r _ && fail 'Voice port 17863 is already in use.'
    state '.enabled=true | .phase="loading" | .error=""'
    unit_run verumdot-voice _engine || fail 'Could not start the local voice engine.'
    for ((i=0; i<100; i++)); do
        if load_pid engine && curl -fsS --max-time 1 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
            phase ready; return
        fi
        sleep 0.1
    done
    systemctl --user stop verumdot-voice.service || true
    fail 'Voice engine failed to start. See journalctl --user -u verumdot-voice.'
}
start_recording() {
    active verumdot-dictation && return 0
    if [[ -z ${VERUMDOT_VOICE_SOURCE:-} ]] && wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | grep -q MUTED; then
        fail 'Microphone is muted. Unmute it in the side menu before dictating.'
    fi
    state '.holdReleased=false'
    enable
    # Capture the intended destination before showing the non-focusing indicator.
    local target
    target=$(hyprctl -j activewindow | jq -r '.address // ""')
    state '.phase="starting" | .error="" | .transcript=""'
    if [[ $(get_mode) == toggle ]]; then escape_binding true; fi
    if ! unit_run verumdot-dictation _record "$target"; then
        escape_binding false
        fail 'Could not start microphone capture.'
    fi
}
stop_recording() {
    escape_binding false
    if active verumdot-dictation; then
        # Serialize the release with recorder startup; early key-up must not be lost.
        touch "$RUN/stop-request"
        if load_pid recorder; then kill -INT "$pid" 2>/dev/null || true; fi
    fi
}
case ${1:-status} in
escape)
    [[ $(get_mode) == toggle ]] || exit 0
    exec 9>"$RUN/action.lock"; flock -w 20 9
    if active verumdot-dictation; then
        state '.holdReleased=true'
        stop_recording
    else escape_binding false; fi
    ;;
_clipboard)
    # Keep the Wayland selection owner outside the short-lived recording unit.
    # Open first, then unlink: no transcript file remains on disk.
    [[ ${2:-} == "$RUN"/clipboard.* && -f $2 && -O $2 ]] || exit 1
    exec 3< "$2"
    rm -f -- "$2"
    exec wl-copy --foreground --type 'text/plain;charset=utf-8' <&3
    ;;
bind-key)
    exec 9>"$RUN/action.lock"; flock -w 20 9
    active verumdot-dictation && fail 'Finish dictation before changing its shortcut.'
    rm -f "$RUN/hold-pending"
    key=${2:-}
    key=$(sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s/[[:space:]]*+[[:space:]]*/ + /g' <<< "$key")
    [[ $key =~ ^((SUPER|CTRL|ALT|SHIFT)[[:space:]]\+[[:space:]])*[A-Za-z][A-Za-z0-9_]*$ ]] || fail 'Use a key such as F8, Control_R, or SUPER + V.'
    symbol=${key##* + }; modifiers=${key%"$symbol"}; mask=0
    [[ $modifiers != *SUPER* ]] || mask=$((mask | 64))
    [[ $modifiers != *CTRL* ]] || mask=$((mask | 4))
    [[ $modifiers != *ALT* ]] || mask=$((mask | 8))
    [[ $modifiers != *SHIFT* ]] || mask=$((mask | 1))
    oldkey=$(sed -n 's/^[[:space:]]*voice_key[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$ROOT/config/settings.lua")
    if [[ ${key^^} != "${oldkey^^}" ]]; then
        bindings=$(hyprctl -j binds) || fail 'Could not check existing shortcuts.'
        if jq -e --arg key "$symbol" --argjson mask "$mask" 'any(.[]; (.key | ascii_downcase) == ($key | ascii_downcase) and .modmask == $mask)' <<< "$bindings" >/dev/null; then
            fail 'That shortcut is already assigned. Choose another key.'
        fi
    fi
    tmp=$(mktemp "$ROOT/config/.voice-settings.XXXXXX")
    sed "s/^[[:space:]]*voice_key[[:space:]]*=.*/    voice_key = \"$key\",/" "$ROOT/config/settings.lua" > "$tmp"
    chmod --reference="$ROOT/config/settings.lua" "$tmp"
    mv "$tmp" "$ROOT/config/settings.lua"
    hyprctl reload >/dev/null || fail 'Shortcut saved, but Hyprland could not reload.'
    state --arg key "$key" '.key=$key | .error=""'
    ;;
key-down)
    if [[ $(get_mode) == toggle ]]; then exec "$SELF" toggle-record; fi
    exec 9>"$RUN/action.lock"; flock -w 20 9
    [[ ! -f $RUN/hold-pending ]] || exit 0
    token=$BASHPID
    printf '%s\n' "$token" > "$RUN/hold-pending"
    flock -u 9
    sleep 0.7
    flock -w 20 9
    # Release, mode changes and cancellation invalidate this exact press.
    [[ -f $RUN/hold-pending && $(cat "$RUN/hold-pending") == "$token" && $(get_mode) == hold ]] || exit 0
    rm -f "$RUN/stop-request"
    start_recording
    ;;
key-up)
    release_mode=$(get_mode)
    # Dismiss immediately, even if startup currently holds the action lock.
    if [[ $release_mode == hold ]]; then state '.holdReleased=true'; fi
    exec 9>"$RUN/action.lock"; flock -w 20 9
    rm -f "$RUN/hold-pending"
    if [[ $release_mode == hold ]]; then
        state '.holdReleased=true'
        stop_recording
    fi
    ;;
mode)
    [[ ${2:-} == hold || ${2:-} == toggle ]] || fail 'Choose hold or toggle.'
    exec 9>"$RUN/action.lock"; flock -w 20 9
    active verumdot-dictation && fail 'Finish or cancel dictation before changing the key mode.'
    rm -f "$RUN/hold-pending"
    mkdir -p "$(dirname "$PREFS")"
    jq -n --arg mode "$2" '{mode:$mode}' > "$PREFS.tmp"
    mv "$PREFS.tmp" "$PREFS"
    state --arg mode "$2" '.mode=$mode | .error=""'
    ;;
init) init ;;
meter)
    # Read the most recent microphone samples only while the waveform is open.
    while :; do
        if [[ -s $RUN/recording.pcm ]]; then
            tail -c 3200 "$RUN/recording.pcm" | od -An -v -td2 | awk '
                {for(i=1;i<=NF;i++){s+=$i*$i;n++}}
                END {r=n?sqrt(s/n)/32768:0; v=3*sqrt(r); printf "%.4f\n", (v>1?1:v)}'
        else printf '0\n'; fi
        sleep 0.1
    done
    ;;
status)
    init
    cat "$RUN/state.json"
    ;;
metrics)
    cpu=0; ram=0; swap=0
    if load_pid engine; then
        ram=$(awk '/^VmRSS:/ {print $2}' "/proc/$pid/status"); ram=${ram:-0}
        swap=$(awk '/^VmSwap:/ {print $2}' "/proc/$pid/status"); swap=${swap:-0}
        ticks=$((fields[11]+fields[12])); read -r uptime _ < /proc/uptime
        if [[ -r $RUN/metrics ]] && read -r oldpid oldticks oldtime < "$RUN/metrics" && [[ $oldpid == "$pid" ]]; then
            cpu=$(awk -v a="$oldticks" -v b="$ticks" -v t1="$oldtime" -v t2="$uptime" -v hz="$(getconf CLK_TCK)" 'BEGIN {printf "%.1f", (t2>t1 ? 100*(b-a)/hz/(t2-t1) : 0)}')
        fi
        printf '%s %s %s\n' "$pid" "$ticks" "$uptime" > "$RUN/metrics"
    fi
    jq -n --argjson cpu "$cpu" --argjson ram "$ram" --argjson swap "$swap" '{cpu:$cpu,ramKiB:$ram,swapKiB:$swap,gpu:0}'
    ;;
_engine)
    child=''
    cleanup_engine() {
        [[ -z $child ]] || { kill "$child" 2>/dev/null || true; wait "$child" 2>/dev/null || true; }
        state '.enabled=false | .phase="off"'
        rm -f "$RUN/engine.pid" "$RUN/metrics"
    }
    trap cleanup_engine EXIT
    trap 'exit 0' TERM INT HUP
    threads=$(getconf _NPROCESSORS_ONLN); ((threads>4)) && threads=4
    "$ENGINE" --model "$DATA/ggml-tiny.bin" --host 127.0.0.1 --port "$PORT" \
        --threads "$threads" --language en --max-len 4096 --no-gpu --suppress-nst &
    child=$!; save_pid engine "$child"
    wait "$child"
    ;;
_record)
    target=${2:-}
    source "$ROOT/scripts/voice/stream.sh"
    ;;
panel)
    exec "$ROOT/scripts/qs-toggle.sh" voice voice
    ;;
install)
    "$ROOT/scripts/voice/install.sh"
    init; state '.error=""'
    ;;
enable|disable|toggle-session|start|stop|toggle-record|cancel)
    init
    exec 9>"$RUN/action.lock"; flock -w 20 9 || fail 'Voice action is still running.'
    case $1 in
        enable) enable ;;
        disable)
            rm -f "$RUN/hold-pending"
            systemctl --user stop verumdot-dictation.service 2>/dev/null || true
            systemctl --user stop verumdot-voice.service 2>/dev/null || true
            state '.enabled=false | .phase="off" | .error="" | .transcript=""'
            ;;
        toggle-session)
            rm -f "$RUN/hold-pending"
            if active verumdot-voice; then
                systemctl --user stop verumdot-dictation.service 2>/dev/null || true
                systemctl --user stop verumdot-voice.service 2>/dev/null || true
                state '.enabled=false | .phase="off" | .error="" | .transcript=""'
            else enable; fi
            ;;
        start) rm -f "$RUN/stop-request"; start_recording ;;
        stop) rm -f "$RUN/hold-pending"; stop_recording ;;
        toggle-record)
            if active verumdot-dictation; then stop_recording
            else rm -f "$RUN/stop-request"; start_recording; fi
            ;;
        cancel)
            rm -f "$RUN/hold-pending"
            systemctl --user stop verumdot-dictation.service 2>/dev/null || true
            if active verumdot-voice; then phase ready; else phase off; fi
            ;;
    esac
    ;;
*) echo 'Usage: voice-agent.sh enable|disable|toggle-session|start|stop|toggle-record|cancel|panel|status|metrics|install|bind-key SHORTCUT' >&2; exit 2 ;;
esac
