#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--loopback" ) ]]; then
    echo "Usage: $0 [--loopback]" >&2
    exit 2
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -module-cache-path "${SYNTHPLAYR_MODULE_CACHE:-$tmp/cache}" Mixer.swift Atmosphere.swift Chance.swift Harmony.swift Generative.swift Turns.swift Engine.swift Preview.swift EngineTests.swift -o "$tmp/engine-tests"
"$tmp/engine-tests"
swiftc -module-cache-path "${SYNTHPLAYR_MODULE_CACHE:-$tmp/cache}" WaveShader.swift ShaderTests.swift -o "$tmp/shader-tests"
"$tmp/shader-tests"
swiftc -module-cache-path "${SYNTHPLAYR_MODULE_CACHE:-$tmp/cache}" -target "$(uname -m)-apple-macosx13.0" -D SYNTHPLAYR_TESTING Beat.swift Mixer.swift MixerUI.swift Atmosphere.swift Chance.swift Harmony.swift Generative.swift Turns.swift Engine.swift MIDI.swift Preview.swift Theme.swift Visualizer.swift Vibes.swift GenerativeUI.swift HarmonyUI.swift Persistence.swift Algorhythm.swift Composition.swift AlgorhythmUI.swift PerformanceUI.swift Diagnostics.swift Controls.swift WaveShader.swift Waves.swift Modules.swift ModulesUI.swift App.swift GenerativeTests.swift StabilityTests.swift LiveTrackTests.swift AlgorhythmTests.swift HarmonyTests.swift ChanceTests.swift BeatMixerTests.swift ModuleTests.swift SessionTests.swift -o "$tmp/session-tests"
"$tmp/session-tests"
if [[ "${1:-}" == "--loopback" ]]; then
    swiftc -module-cache-path "${SYNTHPLAYR_MODULE_CACHE:-$tmp/cache}" Atmosphere.swift Chance.swift Harmony.swift Generative.swift Turns.swift Engine.swift MIDI.swift MIDITests.swift -o "$tmp/midi-tests"
    "$tmp/midi-tests"
fi
