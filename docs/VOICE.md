# Native OpenWhispr dictation

The side menu's **OpenWhispr** tile controls a local voice-to-text session.
Click its body to enable/unload the engine; click its microphone icon for
hold/toggle settings and live CPU/RAM/swap measurements. Dictated text does not
appear in this settings popup.

The default key is **XF86Launch2** (the OMEN key). Focus a text field, then hold
the key for 0.7 seconds to start speaking and release to finish. Shorter presses
do nothing: they do not open the microphone or load the engine. In toggle mode, press once to start and
again to finish, or press Escape. Escape is consumed only while toggle dictation
is running; it finishes capture and collapses the popup without stealing keyboard
focus. The conditional Escape binding uses the active Hyprland Lua config.
Change modes in the side-menu popup. Preferences persist in
`~/.local/state/verumdot/voice.json`; initial defaults are `voice_key` and
`voice_mode` in `config/settings.lua`.

In the same popup, choose **Set keybinding**, enter a shortcut such as
`SUPER + V`, `F8`, or `Control_R`, then **Save**. The change is saved to
`config/settings.lua` and applied immediately through a Hyprland reload.
Existing shortcut conflicts are rejected. On HP laptops whose OMEN key sends
an immediate release, use another key for hold mode; OMEN works in toggle mode.

A sound-reactive white waveform slides down from the center of Waybar while
recording. It does not take keyboard focus. Its × button finishes dictation,
as does releasing the hold key or pressing the toggle key again. After final
recognition it slides up. Speech is typed in short increments during capture,
with a brief recognition delay, rather than waiting for the whole recording.
In hold mode, releasing the key starts collapsing the waveform immediately while the final
recognition finishes in the background. Clipboard fallback alone reopens it
briefly to confirm **Text copied**.
Already inserted words are never backspaced; Tiny can revise earlier words, so
check the result for recognition mistakes.

The native OpenWhispr accessibility probe checks for a writable field before
typing. When no supported field is found, the complete dictation is copied to
the clipboard and the waveform popup says **Text copied** before closing.
If focus moves away during dictation, remaining output also falls back to the
clipboard. Apps must expose their focused field through AT-SPI accessibility.
Terminal widgets and focused applications with a live foreground pseudo-terminal
also accept dictation, including CLI prompts such as Codex. Detection follows the
process tree rather than a list of terminal or browser names. Terminal programs
receive ordinary text; their current mode determines how they handle it (for
example, an editor must be in insert mode). Other unexposed fields and password
fields fall back to copying. Keep the destination focused until recognition finishes.
Line breaks are flattened; dictation never sends Enter. Microphone mute is
respected. Recording is capped at two minutes.

## Engine and resource behavior

The engine is OpenWhispr's pinned **whisper.cpp 0.0.11 CPU build** with
**Tiny multilingual**, 77,691,713 bytes, the smallest model in its Whisper
registry. No OpenWhispr Electron GUI, Node, or Python runtime is started.
Both the engine and each inference request use `language=en` for English
dictation, with automatic language detection disabled. This is a recognition
language setting, not a reliable filter that rejects all non-English speech.
Bash controls PipeWire capture, FFmpeg audio conversion, local inference and
Wayland typing. Quickshell/QML draws the UI. The upstream native
accessibility probe (adapted for Chromium Wayland) is vendored with its MIT license under `vendor/openwhispr`.

The engine uses at most four CPU threads, with GPU offload disabled. Off cancels
capture and unloads the engine, releasing RAM; downloaded weights stay on disk.
Linux controls swapping, so disabling does not promise to force weights into
swap. A voice-key press can also load the engine on demand.

Model/engine files: `~/.local/share/verumdot/voice/`.
Private transient state and audio: `$XDG_RUNTIME_DIR/verumdot-voice/`.
Raw PCM and temporary WAV files are removed on completion/cancel. No transcript
is stored in UI state. Clipboard fallback replaces the clipboard contents.
Its separate `verumdot-voice-clipboard` user service keeps the Wayland clipboard
available after recording ends; it exits when clipboard ownership is replaced.
The temporary handoff file is unlinked as soon as the clipboard owner opens it.
Audio is sent only to the local server at `127.0.0.1:17863`; upstream diagnostic
output in the user systemd journal may include recognition output.

Resource sampling runs only while settings are visible. Audio-level sampling
runs only while recording. The lightweight UI starts at login; the model loads
only when enabled or used. The voice session enables the desktop accessibility
bus for field detection.

## Installation and diagnostics

Interactive `setup.sh` and interactive `--config` ask for a voice key and
hold/toggle behavior. `--auto` uses XF86Launch2 + hold. Updates preserve existing
preferences. Dependencies include `wtype`, `wl-clipboard`, FFmpeg, PipeWire,
curl, jq, systemd, util-linux, procps/iproute2, Quickshell, unzip, GCC, pkgconf and
at-spi2-core. The pinned engine supports x86_64 Linux.

`bash scripts/voice/install.sh` compiles the accessibility probe and downloads
checksum-verified engine/model files. **Install model** retries installation.
Installation itself does not start recording or load the model.

```sh
scripts/voice-agent.sh enable
scripts/voice-agent.sh disable
scripts/voice-agent.sh mode hold      # or toggle
scripts/voice-agent.sh panel
scripts/voice-agent.sh status
scripts/voice-agent.sh metrics
journalctl --user -u verumdot-voice -u verumdot-dictation
bash tests/test_voice_agent.sh
```

`VERUMDOT_VOICE_SOURCE` selects a PipeWire source, including a virtual source
for isolated tests. The controller does not unmute the microphone.

Upstream references in `~/weeb/openwhispr` (1.12.2):
`model-registry/registry/whisper.json`, `src/helpers/whisperCppRelease.js`,
`src/helpers/whisperServer.js`, and `resources/linux-text-monitor.c`.

For installed Chrome/Chromium launchers, installation preserves existing flags
and adds `--force-renderer-accessibility` to the corresponding flags file.
Relaunch an already-running browser once after installation. This enables
reliable browser-field detection; inaccessible/custom text controls still use
clipboard fallback. Selected text in an identified editable field is replaced
by dictation, like ordinary typing.

## Waveform glass appearance

The waveform uses a single capsule material backed by Hyprland's native layer
blur. It is an adaptation of Apple's material guidance, **not native macOS
Liquid Glass**: no SwiftUI/AppKit material or optical refraction is available
in this Linux/Quickshell application. The waveform is non-interactive; only the
standard Qt Quick finish button exposes a button role and hover/press states.

The material follows Qt's system Light/Dark appearance and palette. Optional
startup environment overrides apply only to this waveform:

- `VERUMDOT_VOICE_APPEARANCE=system|light|dark` (default `system`).
- `VERUMDOT_VOICE_HIGH_CONTRAST=1` enables an opaque contrasting backing.
- `VERUMDOT_VOICE_REDUCE_TRANSPARENCY=1` disables transparent material.
- `VERUMDOT_VOICE_REDUCE_MOTION=1` replaces the morph with a short fade and disables moving wave bars.

Qt accessibility hints are followed when the platform exposes them (contrast
on Qt 6.10+, motion on Qt 6.12+). Older versions safely use palette defaults and
these explicit overrides. Disabling compositor animations also reduces motion;
disabling compositor blur selects the solid fallback. Settings are checked at
startup and whenever the waveform opens, without idle polling.

The single-flow visual audit covered System, Light, Dark and high-contrast
previews. Light-on-dark background contrast required a stronger light backing.
Clear Dark material can still lose contrast over very bright or busy content;
use high contrast or reduced transparency in that situation. Unlike native
macOS materials, this approximation cannot adapt to sampled backdrop luminance.

Design references: [Apple materials](https://developer.apple.com/design/human-interface-guidelines/materials)
and [Qt accessibility hints](https://doc.qt.io/qt-6.12/qaccessibilityhints.html).

### Bubble transition audit

Only the waveform popup uses `WaveMotion.qml`: a near-zero-size top-anchored capsule
morphs to 210×50, driven by Qt SpringAnimation. Content retains its final layout
size and fades in after 70 ms; it is never scaled with the material. Dismissal
reverses the bounds before the layer hides, without waiting for recognition.
The surface keeps its earlier compositor-blurred glass styling without added
inner reflections or shadow contours. It never takes keyboard focus.

Three isolated open/close cycles measured approximately 426–468 ms opening,
420–446 ms closing, 7.0–7.1 ms median frame intervals, up to 16.7 ms at the 95th
percentile, and a 23.3 ms maximum. These are animation-update measurements on
this desktop, not a guarantee under speech-engine load. Initial spring settings
were unstable and then too bouncy; the audited tuning uses spring 5, damping
0.45, mass 1 and epsilon 0.003 (Qt parameters, not SwiftUI damping fractions).
Opacity eases to zero only during the final tenth of the size reduction, so
the layer does not disappear while a recognizable compact pill remains.
Reduced-motion previews settled in 109–118 ms with no geometry morph. Rapid
open/close/reopen previews returned to the correct final geometry and hidden
state. macOS-native materials and a true AppKit squircle remain unavailable.
