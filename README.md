# SYNTHPLAYR 0.5

See [the new-version guide](VERSION-0.5.md) for Waves automation, SOUND & NOISE, internal synths, drums, setup and acceptance checks.

# SYNTHPLAYR 0.5

A native generative MIDI prototype for macOS 13 or later. The build script produces a universal app for Apple silicon and Intel. It uses macOS Core MIDI, and your synths provide the real sound. A small built-in preview synth lets you hear a track without hardware.

## Development setup

Use a Mac with macOS 13 or later and Apple's Command Line Tools (`xcode-select --install`), or full Xcode with its command-line toolchain selected. No third-party dependencies, package installation, or API keys are required.

From the repository folder:

```sh
make check     # Run engine and shader tests and build the app
make run       # Rebuild and launch SYNTHPLAYR.app
```

The build compiles both `arm64` and `x86_64`, combines them into `SYNTHPLAYR.app`, and signs it locally with an ad hoc signature. The generated app is ignored by Git. This repository contains source, not a notarized app release.

Useful commands:

| Command | Purpose |
| --- | --- |
| `make build` | Build the universal app without launching it |
| `make test` | Run deterministic engine and shader tests without MIDI hardware |
| `make test-midi` | Also test a temporary virtual Core MIDI destination |
| `make check` | Run the same tests and build used by GitHub CI |
| `make clean` | Remove the generated app |

You can also run `./build.sh`, `./test.sh`, and `./test.sh --loopback` directly. Edit the Swift files in your preferred editor, then rebuild. There is no Xcode project or Swift package to generate or maintain.

### Source layout

- `App.swift`: main SwiftUI window, session state, playback timer, and application lifecycle.
- `Vibes.swift`: verified hardware CC controls and the Vibes panel.
- `Controls.swift`: track strip, knob, note LED, and Euclidean ring controls.
- `Waves.swift`: Metal wave background that reacts to the notes each track sends.
- `WaveShader.swift`: Metal source for the wave background, compiled when the app launches.
- `Theme.swift`: colors, type, and the Liquid Glass surface with its fallback for older systems.
- `Engine.swift`: note generation, routing, scheduling, note cleanup, and note activity for meters.
- `MIDI.swift`: Core MIDI destination discovery and packet delivery.
- `Preview.swift`: built-in preview synth and its audio output.
- `EngineTests.swift`: deterministic engine checks using simulated MIDI sends.
- `SessionTests.swift`: checks preview route isolation, track locks, captured settings/seeds, and live rotation.
- `ShaderTests.swift`: compiles the wave shader, which would otherwise only fail at launch. Skipped if the machine has no Metal device.
- `MIDITests.swift`: optional integration check using a virtual MIDI destination.
- `.github/workflows/ci.yml`: macOS tests, universal build, and signature verification on pushes and pull requests.

Run `make check` before pushing changes. Run `make test-midi` when changing Core MIDI code; it needs access to the macOS MIDI service. Physical instrument behavior still needs the hardware acceptance checks below. Keep app bundles, credentials, and local editor state out of commits. No license has been selected; the original author's rights are retained.

## Quick start

1. Build from source with `make build`, then open **SYNTHPLAYR.app** (or use `make run`). This local prototype uses an ad hoc signature. If macOS blocks the first launch, use **System Settings → Privacy & Security → Open Anyway** if available for this app.
2. Power on the synths and connect them with USB data cables. Leave their audio connected to your usual monitoring setup. Stop any onboard sequences for the first test.
3. Click **Refresh Outputs**. If a synth is missing, check that it appears in Audio MIDI Setup → Window → Show MIDI Studio and try another cable or USB port.
4. Enable a track, choose its hardware profile, select the matching USB MIDI output, and set **Ch** to the synth’s MIDI receive channel. Each enabled track needs its own output/channel pair. Separate USB outputs can all use channel 1.
5. Use **+ Add synth** below the track to build your setup (up to 16). Select a profile for each new track. Use the minus button in its header to remove it. Removing during playback stops all tracks and releases held notes first.
6. Press **Play**. Add more tracks by pressing **Stop**, enabling and routing them, then pressing **Play** again. Routing and composition settings are locked during playback, except ring rotation and Capture/Return.

Each track generates a monophonic line with its own density, step subdivision, and gate length. The Moog tracks share the global key and scale and have separate pitch ranges. The generator favors nearby notes. Use short release envelopes for the first stop test.

## Preview synth

To hear a track without hardware, choose **Preview (built-in synth)** in its output menu and press **Play**. Preview and USB tracks can play together. It uses the Mac's current sound output, and the track's MIDI channel doesn't apply.

Each profile has a simple sound for checking notes and rhythm, not an emulation of the instrument. The Matriarch uses a saw lead and the Sirin a square bass. On the Phase8 profile, the eight slots play a bell sound in the session's key and scale because real pitches depend on the installed resonators. Preview timing follows the same playback timer as MIDI, so it can be slightly loose.

## Hardware profiles

| Profile | Starting MIDI notes | Setup |
| --- | --- | --- |
| Moog Matriarch | 48–72 | Use its USB MIDI destination. Match the MIDI In channel in Global Settings. The app sends one note at a time. |
| Moog Sirin | 36–60 | Use its USB MIDI destination. Match its receive channel, which defaults to 1. |
| Korg Phase8 | 36–43 or 60–67 | Set MIDI Note Assignment to Static. Match the transpose switch in the app to the hardware setting. |

### Phase8

- The USB-C data connection carries MIDI. On the Phase8, hold **QUANTIZE** during power-on, use **SHIFT** to select the MIDI channel, then press **START** to save and continue.
- Hold **RECORD** during power-on to access Global Parameters. In the middle MOD TYPE position, key 1 selects MIDI Note Assignment. Set it to **Static**. In the right position, key 5 controls **MIDI Transpose +2 octave**. Leave it disabled for MIDI 36–43, or enable it and check **Static +2 octaves** in SYNTHPLAYR for MIDI 60–67. Press **START** to continue.
- The eight MIDI numbers are triggers for resonator slots 1–8. Installed resonators determine the sound and pitch. The Phase8 track bypasses the scale filter. Frequency Based assignment varies with calibration and is outside this profile.
- Korg’s detailed MIDI specification rev. 1.01 lists both 8n Note Off and 9n with velocity zero as recognized. The app uses the latter for Phase8. For Panic, enable MIDI CC RX in Global Parameters if you want the CC fallback. Note releases use note messages regardless of that filter.
- The app does not send clock, sequencer transport, program changes, or device configuration messages.

References: [Korg Phase8 documentation](https://www.korg.com/us/support/download/product/0/1008/) · [Korg MIDI Implementation](https://www.korg.com/us/support/download/manual/0/1008/5659/) · [Matriarch manual](https://cdn.inmusicbrands.com/Moog/Matriarch/Matriarch_Manual_012023.pdf) · [Sirin manual](https://back.moogmusic.com/sites/default/files/2019-01/Sirin_Manual_Web.pdf)

## Stop, Panic and recovery

- **Stop** or **Esc** cancels scheduling and releases every tracked note. The synth’s envelope, delay, or physical resonator may continue ringing after release.
- **Panic** or **Shift–Command–P** also sends All Notes Off (CC123) and All Sound Off (CC120) on the last played routes. On Moog profiles it first sends sustain off (CC64). These messages can affect other playing sources on those same channels. The app attempts cleanup on each route even when another output fails.
- Closing the last window or quitting attempts cleanup. If an output vanishes during playback, scheduling stops for all tracks and the app attempts Panic. Unsent releases are retained and playback is blocked when cleanup fails. Reconnect and retry **Panic**. If macOS assigns a new endpoint or the hardware still sounds, silence or power-cycle the affected synth and then use **Clear After Hardware Reset**. Refresh and reselect the outputs.
- Core MIDI confirms submission to the destination, while the instrument’s response is audible at the hardware. USB loss, force quit, or power loss can prevent delivery of release messages. Use the affected synth’s controls or power-cycle it if needed.

## Tests

With Apple Command Line Tools installed, open Terminal in the extracted folder and run:

```sh
./test.sh
./test.sh --loopback
```

The first suite uses simulated MIDI outputs and verifies independent destinations and channels, duplicate-route rejection, note pools, gate releases, Stop, Panic, and retries after failed sends. The optional second suite creates a temporary Core MIDI destination and verifies that a note reaches it byte-for-byte. Run `./build.sh` to rebuild the universal app from source.

### Hardware acceptance checklist

1. Enable one synth at a time. Set density to 100%, step to Quarter, and test Play, Stop, and Panic. Verify that only the selected synth plays.
2. Test Phase8 with both Static mappings. The matching switch setting should trigger installed resonators. To audition each slot manually with a MIDI utility, send 36 through 43 (or 60 through 67) followed by a matching Note Off for each.
3. Enable all three outputs, use different subdivisions, and verify simultaneous playback. Try two enabled tracks with the same output/channel and confirm Play is rejected.
4. While playing, press Stop, then wait several beats. Repeat with Panic and then with Command–Q. Confirm each synth releases its generated notes and no new notes arrive.
5. At low monitoring volume, disconnect one USB cable during a held note. Confirm scheduling stops and the other tracks release. Reconnect, retry Panic, and confirm playback can resume. If cleanup remains incomplete, follow the hardware reset procedure above.

## What's new in 0.3

- **Euclidean Rings** spread hits across 1–32 steps. Set Hits to zero for silence or to Steps for a hit at every position. **Rotate** shifts the ring live. **Hit chance** thins the pattern, and the orange marker follows playback. Switch **Ring** off for the original per-step density mode.
- **Scale Library** adds ten pitch collections, including Hirajōshi, In Sen, and labeled 12-tone approximations inspired by Hijaz, Bhairav, and Tōḍi. These are pitch collections for equal-tempered MIDI notes. Phase8 still uses the configured Static slots.
- **You Choose** sets tempo, key, scale and generates complementary rhythm settings. It leaves outputs and channels as selected. **Lock** preserves that track's ring settings and pitch seed when you use You Choose. Shared tempo, key and scale can still change.
- **Reroll Pitch** changes a track's pitch choices while retaining its rhythm settings and chance sequence. **Rhythm seed** sets the repeatable sequence of hit decisions.
- **Capture** stores one in-memory snapshot of the settings and seeds. **Return** restores it. During playback, Return releases current notes and restarts the captured setup from step one. Capture records the recipe, while playback regenerates the phrase from its seeds. A system scheduling stall can skip overdue steps.

Try **You Choose**, set the hit chance to 100% for each ring, and start playback. Rotate the Phase8 ring until it lands in the gaps you want. Capture the setup, then stop and reroll a track's pitch. Return restores the earlier setup.


## Version 0.5 — build your rig and shape the sound

The app opens with one Matriarch track. Use its profile menu to choose any supported synth, then add tracks as needed. Tracks have independent preview voices even after removal and replacement. The window scrolls through larger setups and keeps transport controls visible.

**Vibes** sits to the right of each track's rhythm and pitch controls. Choose a category to find the hardware controls for that synth. The panel is available when a hardware output is selected, including while playing. Parameters show a dash until you send a value. Main patch settings are not read back from the synth.

See [MIDI-PROFILES.md](MIDI-PROFILES.md) for the supported controls, source documents, receive settings, and hardware checks. Selecting Preview disables Vibes because preview sounds do not model the hardware's sound engine.

Additional acceptance checks:
- Start with one track, add several, remove a middle track, and verify surviving routes and preview voices remain distinct.
- Try removing a sounding track and verify playback stops with a note release. Failed cleanup must keep the track visible for recovery.
- Restore a captured composition containing a different number of tracks.
- Select a hardware output and move a Vibes control. Verify only its selected destination and channel receives the CC.
- Change the profile or channel and check that Vibes returns to unknown values.
