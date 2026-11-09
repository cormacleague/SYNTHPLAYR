# SYNTHPLAYR 0.8.7 · essence / playful worlds

Continues the existing app and includes the previously local-only 0.8.6 harmonic, Matriarch, acid and modal dance work. Hardware output is still MIDI; the internal synth is optional.

## Try it

Build with `./build.sh`, or extract `outputs/SYNTHPLAYR-v0.8.7.zip` into a local Applications folder. The ZIP is created from the clean, verified signed staging app; cloud-backed Documents folders can reattach Finder metadata to the copied app bundle.

In **sound & noise → demos**, choose one of seven arrangements while stopped: functional ensemble, modal dance, ambient modal drone, cosmic whimsy, aquatic dream, jungle clockwork, or starlit lullaby. Each adds three enabled software tracks and retains existing tracks; disable any existing voices you do not want to hear. Demos turn Algorhythm off so it cannot replace their harmony. They need three free track slots, configure tempo/key, and wait for Play. Parts can then be switched to MIDI, individually routed, and assigned to the appropriate hardware profile. Demos never automatically claim a hardware output or enable bends.

The advanced track editor now calls its generator section **essence**. Choose acid or modal dance there, or one of the new essences. Choose a part (lead, response, heterophony, drone, ostinato or percussion) and adjust its controls. For game essences, **pitch color** selects the collection, independently of the global scale; key and pitch-range bounds still apply. Modal dance retains its five distinct rhythm sketches and maqam-inspired colors. Existing 0.8.6 sessions remain readable: the internal `dance` settings key and original enum values were retained.

## New essences

| essence | rhythm and phrase behavior | default color |
|---|---|---|
| cosmic whimsy | 16-step offbeat questions, angular motif, octave answers | whole tone |
| aquatic dream | sparse 32-step cycle, slow melodic arch, longer notes | dorian |
| jungle clockwork | 16-step syncopation, mallet-like ostinatos and pickups | mixolydian |
| starlit lullaby | 24-step/six-beat cycle, small music-box phrases | major pentatonic |
| modal drone | 64-step/16-beat cycle, tonic/fifth pedals and sparse color notes | selected modal color |

The ambient modal drone demo layers a tonic choir, a fifth pad, and occasional bell color. The modal dance demo has lead, bass ostinato and responding mallet. Other demos pair their lead with a pedal/bass and a related companion phrase. Game essences have their own note timing and motif grammar; they are not renamed modal dance scales. Their short recurring motifs can vary through the improvisation control. Sparse families retain their space instead of filling every rest when complexity rises. A fifth-pedal checkbox is available for drone parts. Drone intensity zero silences new pedal articulations.

Essence rings now display the active cycle and advance on sixteenth steps, including rests and mute. The amber marker follows the generator clock rather than the stored Euclidean ring. Edit and Visualize use the latched pattern during playback, so a pending style change does not prematurely replace the playing ring. The dots show the base pattern; generated fills, ornaments, call/response and rests can differ. Generator edits latch at cycle boundaries; off/mute and routing cleanup remain immediate.

## New internal instruments

All are original lightweight synthesis patches, with up to four voices per software track:

- **console bass**: stepped triangle plus a quiet sub sine.
- **velvet pulse**: softened band-limited pulse and sine; pulse width remains adjustable.
- **fm glass bell**: decaying phase-modulated bell attack with a zero-sustain envelope.
- **pixel marimba**: sine body and a quickly decaying fourth partial.
- **cloud choir**: slow, gently beating sine layers with a restrained upper partial.

Choose them from any software track's instrument picker or the add-instrument menu. Existing brightness, envelope, level, mixer and effects controls apply. These are game-inspired voices, not SNES/NES emulators, sampled game assets, or recreations of a game's exact instrument bank. External instruments supply their own sound; choosing an internal sound does not change a hardware patch.

## Smarter new chords

The **＋ chord** button previews the proposed symbol and appends a fresh editable step. A deterministic rule-based scorer builds seventh-chord candidates from the seven-note key/scale, evaluates shared tones and recent repetitions, and applies style-specific preferences. Functional harmony recognizes ii–V and dominant–tonic direction (Dm7 → G7 suggests Cmaj7; B7 in E minor suggests Em7). Modal scoring favors continuity without forcing a dominant cadence. Plateau extends an existing short loop; drone repeats the current chord. Duration is inherited from the preceding step. Collections shorter than seven notes use a major-key harmonic fallback. This is a transparent musical heuristic, not a trained model or a guarantee of the one correct chord. Existing chords and hand edits remain untouched. Transpose still applies at playback, not by rewriting the suggested symbol.

## Pixel themes

Configuration → Appearance now offers **8-bit · teal quest** and **16-bit · amber dream**. Teal uses a coarser limited-palette grid and sparse platforms. Amber uses finer pixels, four layers of scenery and shaded crystal sprites. Both use stepped panel corners, monospaced inherited text, distinct control tints and original per-voice pixel sprites. Note activity gently affects sprite brightness; positions are stable per track UUID. Timelines pause while stopped; Reduce Motion disables bobbing. Appearance persists through the existing app preference. Existing themes and background-only mode remain available. These are visual treatments, not a reduction in audio resolution.

## Inspiration and practical limits

The requested references were “Buzz Buzz's Prophecy” and the broader EarthBound music, plus “Aquatic Ambience” and Donkey Kong's music. The new patterns use broad ideas—strange small motifs, playful register shifts, roomy ambient layers and syncopated mallets—rather than copying those compositions. Research included [David Wise discussing evolving wave sequences for Aquatic Ambience](https://vgmonline.net/davidwiseinterview/) and [Hirokazu Tanaka discussing his approach to game music and rhythm](https://www.redbullmusicacademy.com/lectures/hip-tanaka/). Their remarks informed the design direction, not a claim that this generator recreates either soundtrack.

See [0.8.6 hardware and tuning limits](VERSION-0.8.6.md) and [MIDI profiles](MIDI-PROFILES.md). Microtonal color remains approximate fixed monophonic bends with explicit receiver-range opt-in. Software preview uses 12-TET; phase8 uses physical slots without retuning/bending. Matriarch shares envelopes and must be in four-note mode for four-note chords. Full maqam practice, sample-accurate automation, hardware patch programming, exact game emulation and per-note polyphonic tuning are not implemented.

## Verification

`./test.sh` checks new chord context examples, all seven demo setups and session round-trips, capacity protection, deterministic distinct essence output, correct cycle lengths and playheads through rests/mute. The existing loop over every internal sound renders samples and checks finite/bounded output, audibility and Panic silence; it now includes all five new synth voices. Existing MIDI safety, held-note continuity, routing, live changes, old-session compatibility, mixer and synthesis checks remain. `./build.sh` creates both Intel and Apple Silicon binaries and verifies the staged signature. Physical MIDI listening tests are still needed; a missing Metal device is reported as a skipped shader check.
