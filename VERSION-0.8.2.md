# SYNTHPLAYR 0.8.2

- Track bars now use explicit Software and MIDI buttons with a clear selected state. This removes the squeezed Sound source label and native segmented-picker layout problem. Switching keeps the same track, profile, channel, musical settings and internal voice. MIDI mode starts with no output selected; choosing MIDI again leaves an already selected output intact.
- As before, disable an actively playing track to edit routing, then enable it again. Other tracks continue playing. Fault recovery still takes priority over routing edits.
- Internal synth, Drum kit and Add synth now share one set of large glass buttons, including the shortcuts in Sound & Noise.
- Configuration starts with a View block: Algorhythm, Sound & Noise, Note Chance, Harmony, Turn Sequencer, Turns and Waves. Show all restores their visibility. These choices apply to the current window; they are not musical session settings. Hidden sections keep their musical behavior. Revealing one recreates its editor with the default expanded/collapsed state. Edit/Perform and Algorhythm's harmony-editor restrictions still apply.

## Validation

Run `./test.sh` and `./build.sh`. The session tests cover repeated same-track mode changes, retained voice/profile/channel/identity, independent preview channel routing, and repeated MIDI selection preserving the output.

In the app: switch an idle track to Software, choose a voice, switch to MIDI and back; confirm the same track and voice remain. Open Configuration → View, hide and show each section. All three add buttons should match, respect the track limit and remain available at the bottom when Sound & Noise is hidden. Hardware playback still requires a real MIDI destination and instrument.

## Beat and Blur

Algorhythm now has separate Beat (rhythm) and Blur (the original ambient composer) switches. Either or both can run. With Beat enabled, open controls → beat and choose Reggaeton/dembow, Trap, Son clave 3–2, Son clave 2–3, Tresillo, Backbeat or Four on the floor. Add a drum kit there if needed. Suggested tempo is an explicit button, so changing the pattern does not unexpectedly change the tempo. Auto assigns internal kick, snare/clap, and hats/shaker; other voices and hardware need explicit Beat roles. Manual, Lock and Freeze protect a track. Beat takes timing priority over Blur for assigned tracks, while Blur can continue pitch and sound development. Hit chance thins the pattern. Existing Waves/Turns can still alter hit chance and other supported musical parameters.

The son clave is a two-bar pattern; accompanying bass/kick and hat parts are simplified interpretations. The trap preset combines straight eighths with a final-beat sixteenth-triplet roll, using twelve clock positions per quarter note. It bypasses swing to preserve its mixed straight/triplet grid. Other presets use sixteenth-note grids and optional swing. These are starting arrangements, not full stylistic models or arbitrary note-grid editors. Switching presets joins the transport grid live.

Rhythm references: [Native Instruments' dembow tutorial](https://www.native-instruments.com/blogs/blog/reggaeton) informed the quarter-note kick and syncopated snare foundation. [Berklee PULSE's clave lesson](https://pulse.berklee.edu/content/public/pub_unit_assets/lessons/lesson5_banded/BANDED_Lesson_5_Clave.pdf) documents son-clave direction and its two-bar role. [LANDR's trap-hat tutorial](https://blog.landr.com/trap-hats/) explains straight/triplet combinations and rolls; SYNTHPLAYR's trap pattern is an original simplified example.

## Mixer and effects

Configuration starts with a collapsible Mixer above the collapsible View block. Internal voices have independent level and solo; all tracks have MIDI-note mute. Master controls internal audio only. Internal tracks also have a mixer beneath their sound controls, with equal-power stereo pan and a Filters & effects disclosure. Hardware audio remains on the instrument/interface: these effects cannot process it, and solo affects only internal voices.

The internal chain is grain cloud → low-pass/high-pass → drive → flanger → bitcrusher → reverb/delay → track level and stereo pan → master space effects and level. Per-track reverb and delay are wet amounts, with bounded feedback and a fixed 0.6-second delay. The existing master effects retain adjustable delay time, feedback, damping and chorus. Flanger has wet mix, depth, and 0.05–2.05 Hz rate. Crusher has wet mix, 2–16-bit resolution and sample holding from 1–64 samples. Effects operate on lightweight internal synthesis, not external audio or plugins.

Granular is a live two-second rolling buffer per track, with up to eight overlapping windowed grains: size 20–400 ms, overlap density, pitch ±12 semitones, pitch spread, position and wet mix. Let sound fill the buffer before freezing. Freeze holds the recorded material while grains keep playing; unfreeze resumes recording. No file import, microphone or hardware-input capture is included. Stop/Panic clears grain and effect memory; removal clears the departed voice's processor. Silent unfrozen per-track tails are bounded to three seconds. Internal note-release envelopes can still decay briefly after Stop.

Waves and Turns can control mixer level, pan, both filters, drive, reverb/delay/flanger/crusher wet amounts, and granular mix/size/pitch/position. Waves override the base value during playback without writing it back; Turns update base values for targeted unlocked internal tracks. Wave modulation remains at the existing 20 Hz control rate. Other effect settings are manual controls. Mixer, Beat and FX settings save with sessions; missing fields in older sessions receive compatible defaults.

### Additional validation

Automated tests cover exact mixed straight/triplet onsets over repeated bars, two-bar clave reversal, Beat/Blur independence, session round-trip and missing-field migration, invalid mixer values, left/right separation, master attenuation, finite bounded effect output, frozen grain audio and clearing it. Physical MIDI and hardware audio still need hands-on checks. Try a noise voice with granular wet around 50%, let it play for two seconds, then freeze and automate grain position with a Wave. Try soloing it while a drum kit runs, then Panic.
