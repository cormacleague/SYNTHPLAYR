# SYNTHPLAYR 0.5 — Waves, Sound & Noise, internal instruments

Native SwiftUI macOS app, Apple Silicon and Intel; macOS 13+. Build with `./build.sh`; run checks with `./test.sh` (`--loopback` adds a virtual MIDI port test). Requires Apple's Swift toolchain. The app is locally signed, not notarized for public distribution.

## Play without hardware

Open the app, click **+ Internal synth**, then **+ Drum kit** in SOUND & NOISE, and press Play. The initial unconfigured hardware track can remain disabled or be removed. Each internal track has a separate voice and level. Use separate tracks for overlapping percussion; a track itself is monophonic.

Internal instruments: soft keys, warm bass, pluck, soft pad, kick, noise snare, closed/open hats, noise clap, shaker, tom, and filtered noise. Choose the internal output and then an Instrument in the right-hand panel. Profile preview retains the older fixed sound. These are original synthesized sounds, not emulations of the named hardware.

Brightness is a low-pass filter; attack, decay, release and level shape melodic instruments. Percussion uses a fixed fast attack and a one-shot decay, so a short sequencer gate does not cut off a drum. Stop releases all internal voices; Panic silences them quickly. Noise mix controls noise-based sounds and the noise transient in kick/tom; it has no effect on keys/bass/pluck/pad. The noise source is white noise, with filtering/differencing for percussion. Melodic and percussion velocity now affect level. Audio remains internal preview/output only: no external audio capture or processing, plugin hosting, or DAW recording integration.

## SOUND & NOISE

SOUND selects a global key and scale; each synth retains its own note range. The eight-step motif stores indices into that track's allowed note pool (displayed one-based, wrapping if necessary). Phase8 continues to address resonator slots; its hardware tuning is not changed by scale selection.

ORDER ↔ CHAOS controls how much probability changes the motif. Each track has Pitch, Rhythm, Velocity and Vibes-roll amounts. At zero, the motif and rhythmic decisions repeat. Rhythm retains the Euclidean mask and varies the probability of its allowed hits; it does not add notes outside the mask. Outside notes is an explicit separate probability, within the selected range, disabled for Phase8.

Pitch generators:
- Uniform: every allowed note equally likely.
- Weighted: an eight-weight palette repeats across the available note pool.
- Bell curve: choices cluster around Center; Spread controls width (an approximate bell distribution).
- Random walk: gradual steps, with Spread controlling step size.
- Shuffle bag: exhaust the random candidate pool before refilling. Motif blending may still cause repeats in the heard sequence; set Chaos and Pitch to 100% to hear the pure bag.
- Markov: local transition weights favor nearby notes and repetitions; Spread changes reach.

Freeze repeats a track's motif and rhythmic decisions and protects it from dice/spins. Waves remain independent of Freeze. Lock protects a track from rolls/You Choose but does not stop automation. Center applies to Bell curve. Spread applies to Bell curve, Walk and Markov. Session seed, per-track pitch seeds and wave seeds replay from the start with Play. Capture/Return retains these settings and Waves for this running app session; it is not disk project saving.

## Dice & weighted wheel

Choose Pitch, Rhythm, Vibes, or All; Roll uses D2–D20, Spin uses eight editable weights from the first unlocked/unfrozen track. All-zero weights fall back to uniform. The colored wheel highlights the selected outcome; the text names it. A common result affects all unlocked/unfrozen tracks:
- Pitch writes a new motif starting with that outcome (wrapped to eight palette entries).
- Rhythm rotates the existing ring.
- Vibes nudges one already-set continuous hardware control per track, by up to 25% × Chaos × Vibes amount. Unknown values and switches are left alone. These hardware nudges are separate from internal sound controls.

Spin on hit accepts a source synth and is limited to four rolls per second. Results depend on the source's generated hits. Manual rolls during playback intentionally change the composition.

## Waves

Up to eight waves, four destinations each. Sine, triangle, ramp, square, stepped random, smooth random and hit envelope. Tempo sync cycles from a quarter beat to 64 beats, or free rates from 0.01–4 Hz. Phase sets an offset (50% is opposite for symmetric shapes); Slope adjusts rise/fall symmetry, ramp curvature or square duty cycle. Smoothing softens changes. Hit envelopes run once at Play and restart when the selected source plays a note. Their phase is ignored; use slope for attack/decay balance.

Destinations: hit chance, gate, pitch position within the allowed pool, randomness, velocity, documented continuous hardware Vibes controls, or internal brightness/attack/decay/release/level/noise mix. Internal sound destinations require an internal instrument other than Profile preview. Hardware switches are excluded from continuous automation. Each destination has Min/Max, Depth, and Invert. Depth zero holds the range midpoint. Reverse motion with Invert; crossed Min/Max values are sorted. Phase8 pitch position selects a slot, not an arbitrary new hardware tuning.

Multiple destinations on the same wave move together; Invert makes one move oppositely. Separate waves can run at different rates or share a phase. Restart on hit lets a synth trigger another synth's movement. Later waves take priority when they target the same destination. Profile changes invalidate old hardware CC destinations until the CC is reselected.

The graph spans eight beats. Colored curves show the raw shape, the vertical line marks now, and colored dots show the actual smoothed signal. Curves and dots can differ when smoothing is enabled. Values update while running. Editing a rate or phase can reposition the cycle; use smoothing to soften jumps. Wave edits do not emit MIDI while stopped. Play restarts phases; Stop/Panic stops automation. Hardware keeps its last sent setting. Manual hardware knob edits are not read back.

MIDI automation is limited globally to 16 CC messages per 50 ms, with 14-bit pairs kept together. Crowded routes update less often through round-robin scheduling. Notes/releases are scheduled separately. This is control-rate modulation, not audio-rate synthesis or sample-accurate DAW automation. Tempo sync follows SYNTHPLAYR's internal tempo; it does not transmit MIDI clock.

## Acceptance checks

1. Add an internal synth and drum kit; Play, Stop, Play, Panic. Confirm no lingering or stuck sound.
2. Set Chaos/Pitch to 100%, choose Shuffle bag and a small note range. Confirm no repeats until the candidate pool is exhausted. Freeze and confirm a repeating motif.
3. Add a sine wave targeting internal Brightness on Soft keys. Set an eight-beat cycle and hear movement; change slope/smoothing and watch the plot.
4. Add a second destination on another internal synth; enable Invert. Set Restart on hit to the kick and try Hit envelope.
5. Capture, change motifs/waves, Return. Verify replay begins at the start with captured settings.
6. On hardware, enable CC receive, verify the channel, choose a small modulation range, and test one Vibes destination. Compare against the parameter's physical knob. Stop/Panic must halt all future CC output.
7. Remove a playing track; playback should stop before removal. Disconnect USB during playback and verify cleanup/retry handling.

Automated tests cover generator repeatability/ranges, weighted choices, shuffle bags, frozen motifs, waveform bounds and phase, smoothing, CC scheduling, cross-track triggers, capture, note cleanup, and rendered audio for every internal instrument. Physical hardware behavior and firmware differences still need user testing.
