# 0.8.6 · harmonic spaces / acid / modal dance

This microbuild extends the existing SwiftUI app and its locked MIDI scheduling queue. Hardware output remains MIDI only; the pre-existing internal synth remains available and now uses the same pattern generators. No recorded audio, synth emulation, extra dependencies or hardware configuration messages were added.

## Try it

Build with `./build.sh`, then open `SYNTHPLAYR.app`. The build also creates `outputs/SYNTHPLAYR-v0.8.6.zip` from the verified signed staging bundle. If a cloud-backed Documents folder adds Finder metadata to the local app bundle and invalidates strict signature verification, extract that ZIP in a local Applications folder instead. In configuration, keep each enabled hardware track on its own output/channel. Select Software for an internal instrument instead. Existing simple/advanced views remain; detailed generator controls are in the expanded track editor.

- In harmony, choose functional, modal, plateau or drone. Selecting a style installs an editable progression: I–IV–V7–I; i–IV–i–bVII; i–bVI–bIII–bVII; or a static suspended tonic. These are starting points, not a replacement theory engine. Modal colors still use the existing major/minor chord parser. Movement scales traversal speed from 1/8 to full speed; zero freezes the cursor. Duration edits and movement apply to the current musical clock, so changing movement can select another chord at the next scheduled hit. It does not wait for a phrase boundary. Use chord durations for predictable transition placement.
- For Matriarch chord voicing, select **hold shared notes across chords**, then **1**, **1–2**, or **1–3** new notes per transition. Use a slow ring or long subdivision to hear it. Shared exact MIDI pitches receive neither off nor on. Non-shared voices approach the target with at most the selected random number of additions per hit. Other old voices can remain temporarily as pedals, so the full target chord can take several hits to arrive. At most four notes are held; departing voices are released before additions. When the target already matches, no new articulation is forced. Turning this option off restores gate releases.
- Open **acid / modal dance** on a track, choose acid, set a bass range (e.g. 36–60), and adjust complexity, accent, slide probability and improvisation. The MVP uses a seeded 16-step motif with rests, velocity accents and within-note bend slides. It does not automate filter/resonance or emulate a TB-303 envelope/portamento circuit.
- Choose modal dance and a style, then Hijaz, Bayati, Rast or Kurd. Start with Sirin as lead, Matriarch as drone or ostinato, and phase8 as percussion. Use another separately routed monophonic instrument for response/heterophony; one Sirin cannot play independent simultaneous parts. Electronic dabke is broadly synthesizer-led, including the requested Omar Souleyman association; it does not reproduce an artist's phrases.

## What differs between presets

| style | cycle (sixteenth steps) | grammar |
|---|---:|---|
| gulf mizmar-inspired | 12 | tonic returns, short neighboring figures, spaced accents |
| kurdish zurna-inspired | 14 | high repeated opening, descending response, uneven grouping |
| levantine dabke | 16 | compact arch, repeated cadence notes, paired pickups |
| electronic dabke | 16 | dense repeated tonic, fourth/fifth leaps, persistent subdivisions |
| afro house / middle eastern crossover | 16 | sparse offbeats, fifth ostinato, syncopated fills |

These are deliberately differentiated synthetic sketches, not transcriptions or authoritative representations of the diverse traditions. They use a shared ornament engine: grace notes, alternating trills, repeated articulation and short chromatic approach runs. Increasing complexity fills rhythmic gaps; intensity increases velocity and adds an upper register burst near a phrase end. Improvisation varies motif degrees. Call/response gates lead and response halves over a configurable number of cycles. Corresponding tracks share the transport grid; heterophony follows the style motif with occasional neighboring-degree substitutions. Use the same style/mode/phrase on collaborating tracks. Drone is a monophonic tonic and drone intensity controls its duty duration; ostinato alternates tonic/fifth. Separate tracks are needed for simultaneous lead and drone.

## Tuning and hardware limits

Microtonal color is off by default. **receiver bend range matched** must be explicitly enabled before any bend is sent. Set both upward and downward hardware bend ranges to the displayed semitone range; the app does not send RPN or change hardware global settings. Bayati lowers degree 2 by 50 cents; Rast lowers degrees 3 and 7 by 50 cents. Hijaz/Kurd use their 12-TET collections. These are approximate fixed colors, not authentic maqam intonation, modulation, regional tuning or seyir. Turning bends off uses the documented nearest 12-TET collection.

Only the dedicated monophonic generator sends bends. Notes are released before a differently tuned note starts, and bend is reset between notes, on mute, generator-off, route retirement, stop and panic. No per-note bends are attempted on a chord. Independent external keyboard/DAW notes on the same channel are outside the app's ownership and would share its bend; reserve that channel for this track. Internal preview does not implement pitch bend and uses 12-TET. The new generators override that track's ring, density, gate, coin/die and ensemble note selection; use their own controls. Existing transport, route safety and mute still apply.

Matriarch must be set physically to four-note mode. Shared filters/amplifier/envelopes mean MIDI common-tone continuity cannot guarantee independently sustained amplitude envelopes or retriggering of selected oscillator envelopes. Patch and multi-trigger settings determine audible articulation. See the [Moog manual](https://api.moogmusic.com/sites/default/files/2023-03/Matriarch_Manual_012023.pdf).

Sirin uses one note at a time. Match its bend settings manually; consult the [Sirin manual](https://back.moogmusic.com/sites/default/files/2019-02/Sirin_Manual_2_1.pdf). Phase8 always uses its existing eight physical slot addresses (36–43 or static 60–67); no scale retuning or bend is sent. Tune resonators physically to the desired tonal center, and pick percussion for rhythmic slots. See the [Korg MIDI implementation](https://www.korg.com/us/support/download/manual/0/1008/5659/). Tuning-aware slot selection remains future work.

## Synchronization / persistence / verification

Generator edits latch at the next style cycle; mute, off and route removal release immediately. Tempo follows beat time, including queued ornaments. Missed steps after sleep are skipped rather than replayed in a burst. A failed off or bend reset preserves cleanup ownership for panic retry. Session additions are optional so old version-1 JSON files remain readable; Capture/Return includes them. Settings are validated before file load/save.

Run `./test.sh`. Added checks cover monophonic output/bend generation, phase8 bend exclusion and slot bounds, generator-off cleanup, failed-off recovery, shared-note continuity beyond gate expiry, four-note ceiling, articulation limit, differentiated rhythm arrays, settings round-trip and invalid values. Existing routing, live tracks, harmony, chance, software switching, mixer and persistence tests remain. Hardware listening and timing jitter need physical testing; no claim of hardware certification. Metal tests can skip without a device.
