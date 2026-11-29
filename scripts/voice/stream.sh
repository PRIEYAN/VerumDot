#!/usr/bin/env bash
# Sourced by voice-agent.sh _record. Capture is continuous; bounded rolling
# hypotheses are decoded while recording, and only their agreed prefix is typed.
recorder=''
cleanup_stream() {
    escape_binding false
    [[ -z $recorder ]] || { kill -INT "$recorder" 2>/dev/null || true; wait "$recorder" 2>/dev/null || true; }
    rm -f "$RUN/recording.pcm" "$RUN/chunk.pcm" "$RUN/chunk.wav" "$RUN/recorder.pid" "$RUN/stop-request"
}
trap cleanup_stream EXIT
trap 'exit 0' TERM HUP

terminal_input_ready() {
    # Detect a live foreground pseudo-terminal below the focused app's PID.
    # This covers terminal emulators and CLI programs without app-name lists.
    ps -eo pid=,ppid=,tty=,tpgid= | awk -v app="$1" '
        {parent[$1]=$2; if ($3 ~ /^pts\// && $4 > 0) candidates[$1]=1}
        END {
            for (child in candidates) {
                pid=child; depth=0
                while (pid > 1 && depth++ < 128) {
                    if (pid == app) exit 0
                    pid=parent[pid]
                }
            }
            exit 1
        }'
}
input_ready() {
    local window app_pid verdict
    window=$(hyprctl -j activewindow 2>/dev/null) || return 1
    [[ -n $target && $target != 0x0 && $(jq -r '.address // ""' <<< "$window") == "$target" ]] || return 1
    app_pid=$(jq -r '.pid // 0' <<< "$window")
    [[ $app_pid =~ ^[0-9]+$ && $app_pid -gt 0 && -x $DATA/bin/text-probe ]] || return 1
    verdict=$(timeout 1.5s "$DATA/bin/text-probe" --probe-editable "$app_pid" "$(jq -r '.title // ""' <<< "$window")" 2>/dev/null) || verdict=${verdict:-NO_ELEMENT}
    case $verdict in
        EDITABLE|TERMINAL) return 0 ;;
        NO_ELEMENT) terminal_input_ready "$app_pid" ;;
        *) return 1 ;;
    esac
}
# One-way fallback: never resume typing halfway into an unrelated field.
route=copy
input_ready && route=type
full_text=''; committed=''; previous=''
emit_text() {
    local addition=$1
    [[ -n $addition ]] || return 0
    local separator=''
    [[ -z $full_text ]] || separator=' '
    full_text+="$separator$addition"
    if [[ $route == type ]]; then
        if input_ready; then
            printf '%s' "$separator$addition" | wtype - || route=copy
        else route=copy; fi
    fi
}
# Compare words, not bytes: wait for agreement between successive hypotheses.
stable_prefix() {
    jq -nr --arg previous "$1" --arg current "$2" '
        ($previous | split(" ")) as $a | ($current | split(" ")) as $b |
        [range(0; ([($a|length), ($b|length)] | min)) | select($a[.] != $b[.])] as $diff |
        $b[0:($diff[0] // ([($a|length), ($b|length)] | min))] | join(" ")'
}
# Already typed text is never erased. Only append the uncommitted word suffix.
append_hypothesis() {
    local hypothesis=$1 suffix
    [[ -n $hypothesis ]] || return 0
    if [[ -z $committed ]]; then suffix=$hypothesis
    elif [[ $hypothesis == "$committed" ]]; then return 0
    elif [[ $hypothesis == "$committed "* ]]; then suffix=${hypothesis#"$committed "}
    else
        # A revised earlier word cannot safely be backspaced in arbitrary apps.
        # Keep the committed prefix, appending only words beyond its count.
        suffix=$(jq -nr --arg a "$committed" --arg b "$hypothesis" '$b | split(" ") | .[($a | split(" ") | length):] | join(" ")')
    fi
    [[ -n $suffix ]] || return 0
    emit_text "$suffix"
    committed=${committed:+$committed }$suffix
}
# Signed 16-bit PCM RMS. The same real samples drive the waveform popup.
rms_file() {
    od -An -v -td2 "$1" | awk '{for(i=1;i<=NF;i++){s+=$i*$i;n++}} END {printf "%.0f", n ? sqrt(s/n) : 0}'
}
: > "$RUN/recording.pcm"
pw-record --target "${VERUMDOT_VOICE_SOURCE:-auto}" --rate 16000 --channels 1 \
    --format s16 --raw --sample-count 1920000 "$RUN/recording.pcm" &
recorder=$!; save_pid recorder "$recorder"; phase recording
if [[ -f $RUN/stop-request ]]; then kill -INT "$recorder" 2>/dev/null || true; fi
segment_start=0; last_decode=0; final=0
while :; do
    load_pid recorder && alive=1 || alive=0
    total=$(stat -c %s "$RUN/recording.pcm")
    # A single snapshot boundary is used for both the WAV and the next offset.
    total=$((total / 2 * 2)); count=$((total - segment_start))
    if (( ! alive )); then
        wait "$recorder" 2>/dev/null || true; recorder=''
        phase transcribing; final=1
    fi
    if (( count < 9600 )); then
        (( final )) && break
        sleep 0.12; continue
    fi
    if (( ! final && total - last_decode < 40000 )); then sleep 0.12; continue; fi
    dd if="$RUN/recording.pcm" of="$RUN/chunk.pcm" iflag=skip_bytes,count_bytes \
        skip="$segment_start" count="$count" status=none
    last_decode=$total
    rms=$(rms_file "$RUN/chunk.pcm")
    if (( rms < 100 )); then
        segment_start=$total; previous=''; committed=''
        (( final )) && break
        continue
    fi
    # End a phrase after quiet trailing audio, or after eight seconds to bound
    # decoding work and avoid re-decoding an entire long recording.
    tail_rms=$(tail -c 25600 "$RUN/chunk.pcm" | od -An -v -td2 | awk '{for(i=1;i<=NF;i++){s+=$i*$i;n++}} END {printf "%.0f", n ? sqrt(s/n) : 0}')
    flush=$final
    (( count >= 256000 || (count >= 48000 && tail_rms < 180) )) && flush=1
    ffmpeg -nostdin -loglevel error -y -f s16le -ar 16000 -ac 1 -i "$RUN/chunk.pcm" "$RUN/chunk.wav"
    if ! result=$(curl -fsS --max-time 30 "http://127.0.0.1:$PORT/inference" \
        -F "file=@$RUN/chunk.wav" -F response_format=json -F language=en -F temperature=0); then
        phase ready; fail 'Live transcription failed; try again.'
    fi
    hypothesis=$(jq -er '.text | strings | gsub("\\s+"; " ") | sub("^ +"; "") | sub(" +$"; "")' <<< "$result") || hypothesis=''
    if (( flush )); then
        append_hypothesis "$hypothesis"
        segment_start=$total; previous=''; committed=''
    else
        if [[ -n $previous && -n $hypothesis ]]; then
            append_hypothesis "$(stable_prefix "$previous" "$hypothesis")"
        fi
        # Bootstrap a phrase without waiting for its full sentence. Keep the
        # newest two words pending because the decoder often revises them.
        if [[ -z $committed && $count -ge 64000 && -n $hypothesis ]]; then
            append_hypothesis "$(jq -nr --arg text "$hypothesis" '$text | split(" ") | if length > 2 then .[0:-2] | join(" ") else "" end')"
        fi
        previous=$hypothesis
    fi
    (( final )) && break
    active verumdot-voice || exit 0
 done
if [[ -n $full_text && $route == copy ]]; then
    clipboard_file=$(mktemp "$RUN/clipboard.XXXXXX")
    printf '%s' "$full_text" > "$clipboard_file"
    systemctl --user stop verumdot-voice-clipboard.service 2>/dev/null || true
    if ! unit_run verumdot-voice-clipboard _clipboard "$clipboard_file"; then
        rm -f "$clipboard_file"
        phase ready; fail 'Could not start the clipboard owner.'
    fi
    # Confirm ownership before showing success; the owner survives this unit.
    expected=$(printf '%s' "$full_text" | sha256sum)
    copied=0
    for ((attempt=0; attempt<30; attempt++)); do
        if [[ $(timeout 1s wl-paste --no-newline 2>/dev/null | sha256sum) == "$expected" ]]; then copied=1; break; fi
        sleep 0.05
    done
    rm -f "$clipboard_file"
    if (( ! copied )); then phase ready; fail 'Could not verify the dictated text on the clipboard.'; fi
    state '.phase="copied" | .notice="Text copied" | .transcript=""'
elif [[ -n $full_text ]]; then
    # Successful direct typing closes quietly; only clipboard output needs
    # a success confirmation in the waveform popup.
    phase ready
    exit 0
else
    state '.phase="done" | .notice="No speech detected" | .transcript=""'
fi
sleep 1.2
phase ready
