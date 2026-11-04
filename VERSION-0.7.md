# SYNTHPLAYR 0.7 — harmony, chance, turn sequencer and sessions

## Try the musical demo

In edit mode, click **harmony demo**, optionally add a drum kit, then Play. The demo adds a four-note pad, a monophonic root bass and a chip arpeggio, following Em7 → Cmaj7 → Gmaj7 → D7. Each chord lasts two master-ring turns. Existing tracks remain in the setup; disable unwanted ones while stopped.

## Harmony

Expand harmony to enter chord symbols (Em7, Cmaj7, D7, F#m7b5, C/E) or Roman numerals (ii7, V7, Imaj7, i, bVII). Major/minor, diminished/augmented, suspended triads and the common seventh qualities are supported. Upper/lower Roman case selects major/minor quality. Unaltered Roman roots use the current seven-note mode; explicitly altered roots such as bVII use major-scale degree positions. Non-seven-note scales use major degree positions for Roman roots. Absolute symbols retain their named roots. Transpose moves the complete progression.

Add, remove or reorder up to 32 chords, set durations and inversions, choose close/open/smooth voicing, and advance by beats, turns, or manually. A turn event can advance the chord; use manual progression timing to avoid also advancing automatically. Smooth voicing minimizes movement with ascending voices, register constraints and complete chord coverage when the range permits. Voicings are computed off the scheduling queue. Invalid edits keep the last valid live progression; Play rejects an invalid progression.

Per-track roles: independent, bass roots, favor chord tones (adjustable probability), arpeggio, and chord voicing. Valid chord tones outside the selected scale are retained. Harmony overrides pitch choice for the explicit harmonic roles. Narrow note ranges can produce fewer chord voices or rests. Chord gates extend toward the next Euclidean hit, allowing pads to sustain across empty steps. Sirin is always monophonic; Matriarch and generic software MIDI are capped at four simultaneous notes. Phase8 and internal percussion keep their existing slot/rhythm behavior.

For Matriarch, manually select VOICE MODE 4. Its voices share filter/envelope behavior; SYNTHPLAYR does not turn it into a conventional four-voice polysynth or change its voice-mode setting automatically. This follows the [official Moog manual](https://api.moogmusic.com/sites/default/files/2019-09/Moog_Matriarch_Manual.pdf). Physical instrument/firmware testing is still required.

## Visual turn sequencer

Sixteen boxes show a page of turns, the current turn, planned chord labels and scheduled event markers. Select a box to inspect its end-of-turn events. “+ d6 here” schedules a roll at that turn, repeating every sixteen turns; edit its interval, offset, die and chance in the turns editor. The shortcut supports turns 1–127; later pages still display repeating events. Multiple events are counted; the first scheduled die is pictured in a box.

“roll scale” maps each face explicitly to a user-selected scale. A d6 every eight turns can therefore select six chosen scales. A probability below 100% means the shown event may not execute. Chord labels are a forecast; live edits and scheduled scale/progression changes may alter the performance. The existing “roll dice” turn action uses the global Pitch/Rhythm/Vibes/All roll scope, distinct from the per-note chain below.

## Coin → die → musical action

Expand note chance, enable it, and enable “use coin / dice chain” on participating tracks. A weighted coin chooses heads/tails actions; either can roll a d4/d6/d8/d10/d12/d20. Each face has an explicit action: motif, repeat, up/down a degree, octave up, rest, sustain, chord tone, mapped degree, random walk or weighted wheel. Mapped degrees clamp to the available pool rather than wrapping. A direct die mode skips the coin.

The chain has a separately seeded stream for each track. Decisions are prepared one step ahead so Sustain can bridge a note's gate without retriggering; Rest releases. Changing the chain may therefore take one step to apply. A sustain with no held note is silent. Chord tracks honor Rest/Sustain and keep their voicing for pitch-transform actions. Freeze bypasses the chain and restores the repeating motif behavior. Waves can modulate heads probability and chord-tone probability per track.

The one-shot global Roll/Spin buttons retain their older eight-entry motif-palette behavior; they are not the per-note face-mapping editor. General nested graphs, coin-based turn-event routing and arbitrary action composition remain future work.

## Internal and software instruments

Software instrument is now a distinct profile that can target an existing virtual MIDI port/DAW or the internal synth. It sends notes and velocity, without invented device-specific CCs. SYNTHPLAYR does not create a virtual port or host plugins; configure an IAC/DAW MIDI input separately.

Internal instruments support four simultaneous notes per track. New sounds include chip pulse with adjustable pulse width, triangle bass and a quantized digital pluck, alongside keys, bass, pads and synthesized noise drums. These are chiptune-inspired synthesis, not console emulation. Waves can animate pulse width. Mute releases held notes and suppresses new notes, including during sustain decisions.

## Sessions, performance and diagnostics

Save/open versioned JSON sessions containing tracks, seeds, harmony, chance mappings, Waves, turns and internal sounds. Writes are atomic. Loading validates limits before changing the setup, stops playback safely, clears stale hardware-value readouts, and never auto-plays. Hardware outputs are matched by Core MIDI unique ID; missing or ambiguous outputs are disabled for manual reselection. Raw transient endpoint numbers are not reused. The JSON format begins at version 1; versions before 0.7 had no disk session format to migrate. Capture/Return remains available in memory.

Edit mode exposes detailed composition controls. Perform mode uses compact expressive controls and the same engine/state, so switching layouts does not interrupt playback. The collapsible configuration drawer holds routing, session files and diagnostics. Routing/profile/channel changes still require Stop.

Diagnostics offers a short test note, documented continuous CC tests, and the most recent outgoing MIDI bytes. A successful send is not a hardware acknowledgement. Manual Vibes changes pause matching Wave destinations; re-arm their checkbox to resume automation. Global Vibes rolls also count as manual overrides. CC rate limits and pair encoding remain in effect for Waves.

## Validation and remaining limits

Automated tests cover chord construction, Roman roots, inversions/voicing limits, exact harmonic boundaries, partial-chord failure cleanup, Sirin's mono limit, deterministic coin/dice outcomes, sustain/rest/mute, audio rendering, JSON round-trips and malformed values, plus all prior engine/clock/Waves tests. Hardware sound/firmware behavior and Intel execution need testing.

The broader plan still includes theory-weighted progression generation/substitutions, a harmonic-tension model, microtonal output, Phase8 tuning-aware harmony, independent local turns, deeper chance graphs and fully live routing migration. Control-rate Waves and turn-event application remain at 20 Hz; notes/chord choices run on the independent scheduling queue. No MIDI clock output, audio recording, plugin hosting or DAW transport sync is added here.
