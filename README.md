# SYNTHPLAYR

A native SwiftUI macOS playground for generative USB MIDI, internal synths, rhythm, chance, and modulation. Hardware synthesizers produce their own audio. Internal instruments let you play without hardware.

## Current milestone: 0.6

- One initial synth; add/remove up to 16 independently routed tracks.
- Moog Matriarch, Moog Sirin and Korg Phase8 hardware profiles, documented Vibes controls and MIDI cleanup.
- Euclidean rings, motifs, 16 scale collections, seeded pitch generation and per-track randomness amounts.
- Uniform, weighted, bell-curve, random-walk, shuffle-bag and Markov pitch choices.
- Graphical d4/d6/d8/d10/d12/d20 chooser, dice rolls and a weighted wheel.
- Eight Waves with phase, slope, smoothing, multiple destinations and cross-track hit triggers.
- Internal keys, bass, pluck, pad, kick, snare, hats, clap, shaker, tom and filtered noise.
- A dedicated note-scheduling queue, with live tempo, scale, pitch-range, density, gate, ring and internal-instrument changes. Musical changes affect upcoming notes without resetting the sequence.
- Master-ring turns and ordered probabilistic turn events for motif, rhythm rotation, hit chance, scale, randomness and wave phase.
- In-memory Capture/Return includes Waves and turns. It does not yet save projects to disk.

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

Click **+ internal synth**, **+ drum kit**, then **Play**. Internal outputs use independent voices. A track is monophonic; separate drum tracks allow overlapping percussion. Select an internal instrument in the right-hand sound panel and adjust brightness, envelope, level, and noise mix.

## Hardware setup

Connect USB MIDI, refresh outputs, choose a profile/output/channel, and enable the track. Each enabled track needs a unique output/channel. Enable MIDI CC reception on your instrument for Vibes. Connect the synth's own audio to your monitoring system. Phase8 addresses physical resonator slots; selecting a scale does not retune them.

See [hardware profiles and sources](MIDI-PROFILES.md), [the Waves, randomness and internal sound guide](VERSION-0.5.md), and [0.6 milestone notes and limits](VERSION-0.6.md).

## Repository and history

Development lives in [cormacleague/SYNTHPLAYR](https://github.com/cormacleague/SYNTHPLAYR), on `feature/generative-composition`. `main` preserves the imported v0.5 baseline. The UI and original native application came from [bradenleague/SYNTHPLAYR](https://github.com/bradenleague/SYNTHPLAYR); its original history remains there. The source baseline was imported from commit `312d97971bd561f99a9d486c510918c96511fb92` without changing that repository's main branch.

## Known limits / next milestones

Routing, hardware profile/channel changes and track additions still require stopping. Waves and turn-event application use a 20 Hz control loop; note scheduling runs independently, but this is not sample-accurate DAW automation. Turn catch-up after a long sleep is bounded. Internal audio is a lightweight monophonic-per-track synth, not an emulation of the hardware.

Harmony/chord progressions, Matriarch four-note scheduling, coin routers, custom per-face chance mappings, full chance chains, chiptune presets, disk sessions, a configuration sidebar and edit/perform layouts are not implemented yet. Existing dice actions use the eight-entry motif palette; the new die graphics do not imply the planned general chance-chain engine is complete.
