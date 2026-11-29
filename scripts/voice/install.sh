#!/usr/bin/env bash
# OpenWhispr's pinned CPU engine and smallest registered Whisper model.
set -euo pipefail
umask 077
for tool in curl jq unzip sha256sum gcc pkg-config; do command -v "$tool" >/dev/null || { echo "Missing dependency: $tool" >&2; exit 1; }; done
[[ $(uname -m) == x86_64 ]] || { echo 'The pinned OpenWhispr CPU build currently supports x86_64 Linux only.' >&2; exit 1; }
data=${XDG_DATA_HOME:-$HOME/.local/share}/verumdot/voice
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
mkdir -p "$data"
exec 9>"$data/install.lock"
flock 9
work=$(mktemp -d "$data/.install.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
# Build the vendored OpenWhispr accessibility probe; Bash controls dictation.
read -ra atspi_flags <<< "$(pkg-config --cflags --libs atspi-2)"
gcc -O2 "$root/vendor/openwhispr/linux-text-monitor.c" -o "$work/text-probe" "${atspi_flags[@]}" -lgobject-2.0 -ldl
mkdir -p "$data/bin"
install -m 755 "$work/text-probe" "$data/bin/text-probe"
# Chromium does not reliably expose editable fields until renderer accessibility
# is enabled. Preserve existing launcher flags; this applies on the next launch.
for browser in google-chrome-stable chromium; do
    command -v "$browser" >/dev/null || continue
    flags_name=chromium-flags.conf
    [[ $browser != google-chrome-stable ]] || flags_name=chrome-flags.conf
    flags_file=${XDG_CONFIG_HOME:-$HOME/.config}/$flags_name
    mkdir -p "$(dirname "$flags_file")"
    if ! grep -qxF -- '--force-renderer-accessibility' "$flags_file" 2>/dev/null; then
        printf '\n--force-renderer-accessibility\n' >> "$flags_file"
    fi
done
verify() { printf '%s  %s\n' "$1" "$2" | sha256sum --check --status; }
engine_sha=d184b6037f33d15f639cf3363c583148a6b2cb8d0ae7b73aafb8e71950f9fbe7
model_sha=be07e048e1e599ad46341c8d2a135645097a538221678b7acdd1b1919c6e1b21
if [[ ! -x $data/bin/whisper-server-linux-x64-cpu ]]; then
    curl -fL --retry 3 --connect-timeout 15 --max-time 300 \
        https://github.com/OpenWhispr/whisper.cpp/releases/download/0.0.11/whisper-server-linux-x64-cpu.zip -o "$work/engine.zip"
    verify "$engine_sha" "$work/engine.zip" || { echo 'Engine checksum mismatch' >&2; exit 1; }
    unzip -q "$work/engine.zip" -d "$work/bin"
    binary=$(find "$work/bin" -name whisper-server-linux-x64-cpu -type f -print -quit)
    [[ -n $binary ]] || { echo 'Engine missing in release' >&2; exit 1; }
    mkdir -p "$data/bin"
    cp -a "$(dirname "$binary")/." "$data/bin/"
    chmod +x "$data/bin/whisper-server-linux-x64-cpu"
fi
if ! verify "$model_sha" "$data/ggml-tiny.bin" 2>/dev/null; then
    curl -fL --retry 3 --connect-timeout 15 --max-time 600 \
        https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-tiny.bin -o "$work/model.bin"
    verify "$model_sha" "$work/model.bin" || { echo 'Model checksum mismatch' >&2; exit 1; }
    mv "$work/model.bin" "$data/ggml-tiny.bin"
fi
printf 'Installed OpenWhispr whisper.cpp 0.0.11 + Tiny (multilingual).\n'
