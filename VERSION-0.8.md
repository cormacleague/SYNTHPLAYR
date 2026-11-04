# SYNTHPLAYR 0.8 — Algorhythm and ambient composition

## Try it

Open the 0.8 app. Click **reading** in the Algorhythm panel, then **Play**. This adds three internal tracks (pad, keys, pink-noise texture), enables the composer and internal effects, and preserves existing tracks. Turn off any existing tracks you do not want. The preset needs three free track slots. Click **controls** for the five editing sections. **groove** creates pad/keys/bass; add a drum kit to hear coordinated bass/kick rhythms.

You can still add/remove/enable tracks during playback. The composer derives temporary musical settings; switching it off restores each track's underlying settings. It does not overwrite hardware routing or send undocumented hardware controls. Manual role, Lock and Freeze protect a track from derived settings, although the ensemble's global harmony still applies to existing harmonic roles.

## Musical Weather and Blur

Space reduces event probability; Warmth darkens internal tone; Motion selects slower/faster ambient phrase grids; Tension shapes motif movement, chord-tone preference and harmonic transition weights; Memory keeps more of the previous motif; Density increases activity and expressive level. Blur lengthens internal attacks/releases and gates, broadens Cloud pitch distributions, and adds a little reverb when internal effects are enabled. These are explicit mappings, not a learned model of emotion or a guarantee of a particular musical style.

Blur is envelope/texture softening, not granular audio processing, microtonal pitch smearing or a spectral blur effect. External synths get notes/velocity; their own envelopes/effects control their sound. Hardware CC automation remains in Waves.

The standard macOS color picker has two independent uses:
- **Use color as seed**, while stopped, hashes 8-bit sRGB into the session seed. A saved setup with the same seeds is repeatable; a color alone does not encode every track setting.
- **Color influence** blends a documented color-derived weather state into the performance. Red versus blue controls Warmth, saturation increases Tension and reduces Space, brightness increases Motion and Density. Zero influence leaves weather unchanged. This is an artistic mapping, not a scientific color/music correspondence.

## Algorhythm

Styles: Ambient, Groove, Interlock, Sound art. Roles: Drone, Cloud, Bloom, Drift, Dust, Visitor, Bass, Kick, Snare, Hats, Auto and Manual. Auto uses an internal instrument's type where possible; manually select roles for hardware.

A shared phrase clock coordinates all participating tracks. Composer bars contain four quarter-note beats. Phrase lengths are 1, 2, 4, 8 or 16 bars. Bass and kick share rhythmic anchors; snare and hats occupy complementary positions; other roles use rotated Euclidean-style masks and sparse visitor phrases. Swing uses an absolute shared grid and does not accumulate timing drift. Ambient roles use slower note grids, and Bloom has a gentle level envelope on internal sounds.

Tonal/modal modes build four-chord progressions from supported triads/sevenths whose notes all belong to the selected scale, weighting root movement and returning toward the key. Tonal mode favors fourth/fifth motion; modal mode emphasizes the home pitch and nearby harmonic relationships. Existing bounded voice-leading minimizes movement with instrument voice-count limits. If a scale offers no supported chord, the composer remains scale-based. These are lightweight rules, not a full constraint solver or a culturally specific harmonic model.

Melodies use seeded motif variations, short-step transition weights, phrase landings and proximity-based chord-tone mapping. Scale-aware/Free modes omit automatic harmony; Free retains the track's explicit outside-note amount rather than silently introducing chromatic notes. Phase8 remains resonator-slot based, and Sirin remains monophonic. Matriarch still requires its physical four-voice mode for chords.

## Ensemble chance

The ensemble wheel is separate from the older global Roll/Spin and per-note chance panel. Each wheel segment has an action, a weight and a minimum-tension condition. Repetition avoidance reduces the previous segment's weight. The diagram and percentages display the resulting conditional odds; the selected segment is highlighted. If all eligible weights are zero, it stays put. Weights are edited with sliders; there is no drag-to-resize wedge editor.

Actions: Stay, Vary motif, New harmony, Brighten, Darken, Thicken, Thin, Return home, Make space and Next scene. Changes apply at phrase boundaries; Chance now explicitly requests a decision. Macro changes are bounded. Scene changes blend over time; motif/harmony changes occur as discrete musical decisions.

An optional biased coin gates decisions. Its streak cap can override even 0% or 100% bias; cooldown limits how often a change can occur. Dice can replace the wheel: 1–4 dice, d4/d6/d8/d10/d12/d20, editable face weights, Sum/Keep highest/Keep lowest, and explicit aggregate-result-to-action mappings. All-zero face weights fall back to an ordinary uniform die. Chance now bypasses coin/cooldown and uses the selected wheel/dice source.

## Evolve and scenes

Evolve uses Smooth random, Bounded walk, Home-seeking drift, Multi-scale noise or Sparse impulses. Choose time scale, depth, affected macros (Tone/Density/Tension), and independent-versus-shared track motion. Values remain bounded. Multi-scale modulation is a weighted blend of slow random signals, not a claim of an exact 1/f spectrum.

Pause evolution holds development and scene time while notes and the harmonic progression keep playing. Return home queues the home weather and resets motif variation; paused changes wait for resume. Scenes loop in order, with editable weather and duration, and a highlighted scene strip. Scene weather transitions take up to a minute. Sleep does not jump through hours of missed changes. Optional fade-out uses internal mix gain and stops all MIDI notes at its end; it cannot smoothly fade an external synth's audio without that instrument's own controls.

## Internal sound

White/filtered, pink and brown noise instruments join the existing synths and drums. Pad/noise envelopes now allow slow attacks and longer releases. Internal effects process the mono synth mix: bounded filtered delay, a small feedback reverb and modulated-delay chorus, with output level control. They are lightweight DSP effects, not convolution or hardware emulations. Stop/Panic clears existing effect buffers; voice releases retain their normal brief cleanup behavior. No external audio capture, recording or DAW audio processing is added.

## Sessions and checks

Save/open includes composer roles, weather, color, wheel/dice mappings, scene definitions, evolution and effects. Older 0.7.x JSON files load with Algorhythm disabled. Sessions save settings/seeds rather than exact mid-performance runtime history. Invalid ranges, oversized collections and missing track references are rejected before applying.

The test suite covers seeded choices, conditional/repeat-weighted wheels, multi-dice mappings, scale-contained chords, motif bounds, coordinated masks, absolute swing timing, pause/sleep handling, bounded modulation, color mappings, protected base settings, save/load and old-format compatibility, impulse-response stability and cleared effect tails, plus the existing engine/audio/MIDI cleanup tests. Metal validation skips when no Metal device is accessible. Physical hardware and Intel runtime testing are still needed.

## Research and implementation boundaries

The native implementation uses these ideas as references; it does not embed the papers' neural models or copy their training data:
- [Toussaint: rhythm, melody and voice-leading research](https://cgm.cs.mcgill.ca/~godfried/rhythm.html): Euclidean spacing and interlocking rhythm ideas.
- [Finite-Length Markov Processes with Constraints](https://ijcai.org/proceedings/2011/113): the value of combining probabilistic transitions with musical restrictions. This build uses bounded local rules, not that paper's full solver.
- [Expressing Musical Ideas with Constraint Programming Using a Model of Tonal Harmony](https://ijcai.org/proceedings/2024/858): separate harmony, voice movement and ornament decisions.
- [GrooVAE](https://magenta.tensorflow.org/groovae): distinction between drum events and groove. SYNTHPLAYR's templates/swing are hand-authored rules, not learned GrooVAE output.
- [SuperCollider pattern vocabulary](https://doc.sccode.org/Tutorials/A-Practical-Guide/PG_02_Basic_Vocabulary.html): weighted random choice and bounded Brownian-style movement.

Not included: GrooVAE/Music Transformer/LM Studio integration, arbitrary nested chance graphs, arbitrary wheel script actions, culture-specific theory engines, microtonal output, audio recording, and external-audio effects. Existing per-note dice mappings, Waves and global Roll/Spin remain separate systems alongside the ensemble composer.
