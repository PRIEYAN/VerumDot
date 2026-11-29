#!/usr/bin/env bash
# On-demand process snapshots and single-PID actions. No resident watcher.
set -euo pipefail
export LC_ALL=C
fail() { printf '%s\n' "$*" >&2; exit 1; }
identity() {
    local stat rest
    [[ $pid =~ ^[0-9]+$ && $pid -gt 1 && -O /proc/$pid ]] || fail 'Process exited or is not owned by you.'
    IFS= read -r stat < "/proc/$pid/stat" || fail 'Process exited.'
    rest=${stat##*) }
    read -ra fields <<< "$rest"
    [[ ${fields[19]} == "$token" ]] || fail 'Process changed; refresh the list.'
}
protected() {
    local name
    name=$(cat "/proc/$pid/comm")
    case "$name" in
        waybar|quickshell|qs|Hyprland|hyprland|systemd|dbus-daemon|dbus-broker|pipewire*|wireplumber|sshd*|login*|uwsm*) return 0 ;;
    esac
    return 1
}
case ${1:-list} in
list)
    # ps reads /proc once; JSON encoding preserves unusual process names safely.
    ps -u "$(id -u)" -o pid=,ppid=,stat=,pcpu=,rss=,comm= --sort=-rss |
    while read -r pid ppid state cpu rss name; do
        [[ $pid != $$ && $pid != "$PPID" ]] || continue
        [[ -r /proc/$pid/stat ]] || continue
        IFS= read -r stat < "/proc/$pid/stat" 2>/dev/null || continue
        rest=${stat##*) }; read -ra fields <<< "$rest"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$pid" "$ppid" "$state" "$cpu" "$rss" "${fields[19]}" "$name"
    done | jq -Rn '[inputs | split("\t") | {pid:.[0],ppid:.[1],state:.[2],cpu:.[3],rss:.[4],token:.[5],name:.[6]}]'
    ;;
details)
    pid=${2:-}; token=${3:-}; identity
    ticks_before=$(( ${fields[11]} + ${fields[12]} ))
    read -r time_before _ < /proc/uptime
    sleep 0.3
    identity
    ticks_after=$(( ${fields[11]} + ${fields[12]} ))
    read -r time_after _ < /proc/uptime
    cpu=$(awk -v a="$ticks_before" -v b="$ticks_after" -v t1="$time_before" -v t2="$time_after" -v hz="$(getconf CLK_TCK)" 'BEGIN {printf "%.1f", (t2>t1 ? 100*(b-a)/hz/(t2-t1) : 0)}')
    ram=null; swap=null
    while read -r key value _; do
        case $key in VmRSS:) ram=$value ;; VmSwap:) swap=$value ;; esac
    done < "/proc/$pid/status"
    ram_total=0; swap_total=0; vram_total=null
    while read -r key value _; do
        case $key in MemTotal:) ram_total=$value ;; SwapTotal:) swap_total=$value ;; esac
    done < /proc/meminfo
    gpu=null; vram=null; gpu_note='Per-process GPU metrics unavailable'
    if command -v nvidia-smi >/dev/null 2>&1; then
        if report=$(timeout 3s nvidia-smi pmon -s um -c 1 2>/dev/null); then
            vram_total=$(timeout 2s nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | awk '/^[0-9]+$/ {sum+=$1} END {print (sum>0 ? sum : "null")}') || vram_total=null
            metrics=$(awk -v pid="$pid" '
                /^# gpu/ {for(i=2;i<=NF;i++) {if($i=="sm") sm=i-1; if($i=="fb") fb=i-1} }
                $1 !~ /^#/ && $2==pid {
                    found=1
                    if(sm && $sm ~ /^[0-9]+$/) {g+=$sm; hasg=1}
                    if(fb && $fb ~ /^[0-9]+$/) {v+=$fb; hasv=1}
                }
                END {print (hasg ? g : "null"), (hasv ? v : "null"), (found ? "reported" : "absent")}
            ' <<< "$report")
            read -r gpu vram status <<< "$metrics"
            if [[ $status == reported ]]; then
                gpu_note='NVIDIA · selected process'
            else
                gpu_note='Not reported on NVIDIA GPU'
            fi
        fi
    fi
    identity
    jq -n --argjson cpu "$cpu" --argjson ram "$ram" --argjson swap "$swap" \
        --argjson gpu "$gpu" --argjson vram "$vram" --arg gpuNote "$gpu_note" \
        --argjson ramTotal "$ram_total" --argjson swapTotal "$swap_total" --argjson vramTotal "$vram_total" \
        '{cpu:$cpu,ramKiB:$ram,swapKiB:$swap,gpu:$gpu,vramMiB:$vram,gpuNote:$gpuNote,ramTotalKiB:$ramTotal,swapTotalKiB:$swapTotal,vramTotalMiB:$vramTotal}'
    ;;
terminate|suspend|resume)
    action=$1; pid=${2:-}; token=${3:-}; identity
    protected && fail 'Desktop/session infrastructure is protected.'
    case $action in terminate) signal=TERM ;; suspend) signal=STOP ;; resume) signal=CONT ;; esac
    identity
    kill -s "$signal" -- "$pid" || fail 'Unable to signal process.'
    # A stopped process must run to handle graceful termination.
    if [[ $action == terminate && ${fields[0]} == T* ]]; then kill -s CONT -- "$pid" 2>/dev/null || true; fi
    printf '%s sent to PID %s.\n' "$signal" "$pid"
    ;;
*) fail 'Usage: process-tray.sh list|details|terminate|suspend|resume [PID STARTTIME]' ;;
esac
