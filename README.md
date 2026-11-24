# SYNTHPLAYR

A native SwiftUI macOS playground for generative USB MIDI, internal synths, rhythm, chance, and modulation. Hardware synthesizers produce their own audio. Internal instruments let you play without hardware.

## Current milestone: 0.9.0

Open **Modules**, add an instrument and press **Play**. Rhythm Rings starts with three software drum voices. Chord Journey and Ambient Waves share the session key and scale, with independent progressions. Use **Outputs** to mirror a part or assign individual chord voices to software instruments and MIDI channels. For a four-note Matriarch drone, select the Matriarch profile, leave **Voice** on **All**, and set the synth to four-note paraphony.

### Previous milestone: 0.8.7

**Essence** adds game-inspired cosmic whimsy, aquatic dream, jungle clockwork, starlit lullaby and modal drone alongside acid and modal dance. Includes five new internal instruments, seven selectable demos, context-aware next chords, moving essence rings, and teal 8-bit / amber 16-bit pixel themes. See [0.8.7 setup and limits](VERSION-0.8.7.md).

### Previous milestone: 0.8.6

Adds hardware-first harmonic styles, Matriarch common-tone sustain, acid bass and five modal dance generators, also available to internal instruments. See [0.8.6 setup, limits and testing](VERSION-0.8.6.md).

### Previous milestone: 0.8.5

0.8.5 makes Paint, Kelp Forest and Code Rain grow with enabled instruments, with stable per-voice objects and theme-matched control colors. See [0.8.5 notes](VERSION-0.8.5.md), including the remaining closed-app icon limitation.

### Previous milestone: 0.8.4

0.8.4 adds six visual themes in Configuration → Appearance, collapsible session/routing sections, and a transparent visualizer with Background only mode. Teal remains dominant, with amber accents; Light uses warm amber paper with teal details. See [0.8.4 notes](VERSION-0.8.4.md).

### Previous milestone: 0.8.3

0.8.3 refills partially deleted drum kits without requiring three free slots, displays Beat patterns and their playheads on the circular sequencers, adds weather-linked Blur effects/Waves, adds **Autodice** to the turn sequencer, and introduces the customizable MIDI-aware **Visualize** view. See [0.8.3 notes and testing guide](VERSION-0.8.3.md).

### Previous milestone: 0.8.2

0.8.2 adds separate Beat/Blur controls, seven rhythm presets (including triplet rolls), a stereo internal mixer, filters, flanging, bitcrushing and live granular processing with Waves/Turns control. It also fixes same-track Software/MIDI switching, unifies the add buttons, and adds collapsible Mixer/View blocks in Configuration. See [0.8.2 notes](VERSION-0.8.2.md). Voice names, glass panels and collapsible sections remain from [0.8.1](VERSION-0.8.1.md).

**Algorhythm** adds coordinated ensemble roles, musical weather, Blur, slow evolution, weighted action wheels, multi-dice/coin choices, scene journeys, internal space effects and color-derived seeds. Start with **reading → Play**, then open **controls**. See the [0.8 guide and implementation limits](VERSION-0.8.md).

Live track controls: add instruments/drum kits, switch tracks on/off and remove them without restarting playback. See [0.7.2 notes](VERSION-0.7.2.md).

Layout fixes: configuration has its own sidebar space, the Edit/Perform switch no longer wraps its label, and narrow windows allow horizontal scrolling to reach every control.

- One initial synth; add/remove up to 16 independently routed tracks.
- Moog Matriarch, Moog Sirin and Korg Phase8 hardware profiles, documented Vibes controls and MIDI cleanup.
- Euclidean rings, motifs, 16 scale collections, seeded pitch generation and per-track randomness amounts.
- Uniform, weighted, bell-curve, random-walk, shuffle-bag and Markov pitch choices.
- Graphical d4/d6/d8/d10/d12/d20 chooser, dice rolls and a weighted wheel.
- Eight Waves with phase, slope, smoothing, multiple destinations and cross-track hit triggers.
- Internal keys, bass, pluck, pad, kick, snare, hats, clap, shaker, tom and filtered noise.
- A dedicated note-scheduling queue, with live tempo, scale, pitch-range, density, gate, ring and internal-instrument changes. Musical changes affect upcoming notes without resetting the sequence.
- Master-ring turns and ordered probabilistic turn events for motif, rhythm rotation, hit chance, scale, randomness and wave phase.
- Harmony/progression editor with chord symbols, Roman numerals, inversions, voice leading and four-note scheduling.
- Visual turn sequencer with chord labels, dice markers, direct event insertion and per-face scale rolls.
- Weighted coin → die → musical-action chains, explicit face mappings, sustain/rest and per-track Wave control.
- Versioned JSON session saving/loading, safe hardware output matching, plus in-memory Capture/Return.
- Generic software MIDI profile, four-voice internal sounds, chip pulse/triangle/digital pluck, edit/perform layouts and configuration/MIDI diagnostics drawer.

## Build and run

Requires macOS 13 or later and an Apple Swift toolchain, installed through Xcode or its Command Line Tools. No third-party dependencies.

```sh
./build.sh
open SYNTHPLAYR.app
```

The build produces a universal Apple Silicon/Intel app with an ad-hoc signature. It is not notarized for public distribution. Build from source if macOS blocks a downloaded app; do not disable system security protections.

```sh
./test.sh             # engine, audio, session, timing, turns and shader checks
./test.sh --loopback  # also checks a virtual Core MIDI port
```

Shader validation needs a Metal-capable session. The test prints SKIP when no device is accessible. Physical MIDI hardware is not required by the automated tests.

## Quick start without hardware

Click **reading** for an ambient setup, or **groove** and **+ drum kit** for coordinated rhythm, then **Play**. The original **harmony demo** remains available with Algorhythm off. Internal tracks support up to four voices; separate drum tracks provide independent rhythms and controls. Select an internal instrument in the right-hand sound panel and adjust brightness, envelope, level, and noise mix.

## Hardware setup

Connect USB MIDI, refresh outputs, choose a profile/output/channel, and enable the track. Each enabled track needs a unique output/channel. Enable MIDI CC reception on your instrument for Vibes. Connect the synth's own audio to your monitoring system. Phase8 addresses physical resonator slots; selecting a scale does not retune them.

See [hardware profiles and sources](MIDI-PROFILES.md), [the Waves, randomness and internal sound guide](VERSION-0.5.md), and [0.7 guide and limits](VERSION-0.7.md).

## Repository and history

Development lives in [cormacleague/SYNTHPLAYR](https://github.com/cormacleague/SYNTHPLAYR), on `feature/generative-composition`. `main` preserves the imported v0.5 baseline. The UI and original native application came from [bradenleague/SYNTHPLAYR](https://github.com/bradenleague/SYNTHPLAYR); its original history remains there. The source baseline was imported from commit `312d97971bd561f99a9d486c510918c96511fb92` without changing that repository's main branch.

## Known limits / next milestones

Tracks can be added, enabled, disabled and removed during playback. Turn a track off to change its output, profile or channel, then enable it again; other tracks keep playing. Waves and turn-event application use a 20 Hz control loop; note scheduling runs independently, but this is not sample-accurate DAW automation. Turn catch-up after a long sleep is bounded. Internal audio is lightweight four-voice-per-track synthesis, not an emulation of the hardware.

0.8 adds lightweight theory-weighted harmony and tension controls. Neural music models, polyphonic microtonal output, Phase8 tuning-aware harmony, independent local turns and arbitrary nested chance graphs remain future work. Per-note face mappings are separate from the legacy global Roll/Spin palette behavior. See [0.7 notes](VERSION-0.7.md) for precise behavior and limitations.
