# SYNTHPLAYR 0.8.3

## Drum kits

Drum kit now adds missing Kick, Noise snare and Closed hat voices if a partial kit remains. If all three are present, it adds a complete additional kit. The button needs only as many free slots as the voices it will add. All add controls share the same capacity rule, and the main add row shows available slots. Deleting tracks releases their slots and live ownership. The 16-track limit remains; disabled tracks still occupy slots. Panic recovery is still required after a genuine cleanup failure.

## Beat rings

With Beat enabled and a role assigned, each circle displays the actual rhythm mask rather than its stored Euclidean pattern: 16 positions for ordinary grooves, 32 for two-bar son clave, and 48 for trap's mixed straight/triplet grid. Its playhead follows the engine's pattern index, including late joins. Bright dots are scheduled pattern opportunities, not a guarantee of a sound (chance/mute can skip them). Switching Beat off restores the stored ring. Locked/frozen/manual tracks retain their own patterns. Stored ring editing is disabled while Beat owns the pattern.

## Blur effects and Waves

Under Algorhythm → controls → weather & color, **Blur effects movement** sets how much weather influences internal low-pass, pan, reverb, delay, flanger and gentle granular wet/position. Zero disables this extra layer. Percussion gets a smaller effect amount and no added granular layer, preserving its attack and rhythm. Grain pitch, freeze and master gain are not changed. Locked, frozen and Manual-role voices are protected; hardware audio is untouched. Changes are transient: the saved mixer remains the base. Manual Waves take priority over this layer.

**＋ Blur Waves** adds up to two editable tempo-synced Waves (64-beat pan, 32-beat low-pass), targeting unlocked, unfrozen internal melodic voices. Alternate voices move in opposite directions. These respect the eight-Wave limit and can be added during playback. Each Wave has **Follow Blur weather**: when Blur is enabled, weather Motion controls excursion around the midpoint. The existing curve shows the waveform; its dot shows actual smoothed/weather-scaled output. When Blur is off, the Wave runs normally. Pause evolution holds weather but does not stop independent Waves. Disable/delete the Waves to remove them.

## Autodice

The turn-sequencer header has **Autodice**. A click appends up to six targeted d4/d6/d8 events, one per eligible voice, without deleting existing events (32 total maximum). They repeat over 4/8/16 turns at 65% probability, with staggered offsets. Edit or delete them under Turns. Repeated clicks intentionally add more events.

Musical dice faces repeat this six-outcome palette: stay; vary alternate motif notes by one scale degree; gentle reverb; gentle low-pass; grain position; clear reverb/open low-pass. Percussion skips motif and grain changes, hardware only receives motif changes, and unsupported outcomes stay put. They preserve key, scale, rhythm masks and tempo. Scale-degree motifs follow the current scale/chord/slot pool. Locks and Freeze protect targeted tracks. Blur may develop motifs further at later phrase boundaries; Waves may override effect values. Dice use the existing seeded turn random stream. Turn timing follows the master-ring setting (four beats when Blur is enabled).

## Visualize · Signal Garden

The third layout, **visualize**, is a composition-driven visualizer with Orbits/Bloom scenes, a color picker, Motion and Glow sliders, and Rings/Waves/Dice/Labels switches. Hide visual controls for an uncluttered view; Play/Stop/Panic stay accessible. Switching layouts keeps music running and retains visual settings for the current window; these cosmetic settings are not stored in musical session files.

Rings show active Beat/Blur masks or stored Euclidean patterns, with scheduler playheads. Successful MIDI and internal note messages brighten active positions, so external audio capture is unnecessary. Enabled Waves form animated ribbons driven by their actual values. The central die shows the last manual/turn musical/scale roll (not the engine's per-note coin-chain dice). Background stars depend on the session seed without consuming the musical random generator. Motion changes only visual orbit drift; it cannot alter playback. Stop holds the composition image and removes live activity; Reduce Motion disables decorative orbit drift. Rendering is capped at 30 fps with at most 16 rings and eight ribbons and is created only in the Visualize view.

## Validation and tryout

Run `./test.sh`, then `./build.sh` (macOS 13+, Apple Swift toolchain). Tests cover repeated kit add/delete cycles, partial-kit replacement at the track limit, unique slot reuse, Beat triplet/clave timing, lock/freeze protections, Blur amount zero, and session round-trip/validation. Existing Stop/Panic and DSP tests remain included.

Try a drum kit, enable Beat, select Trap and play: the hat ring should show 48 positions. Delete one drum, add it back, then delete all kit voices and add a fresh kit. Add a pad and enable Blur; try the effects amount and Blur Waves. Click Autodice, inspect its markers and target/chance/repeat settings in Turns, and test Lock/Freeze. Stop/Panic clears internal effect/grain memory as before. Physical MIDI testing still requires the connected instruments.

## Dock icon

The app assigns its original artwork to the running Dock icon through AppKit's applicationIconImage. This avoids relying solely on the legacy bundle-icon presentation. Finder and the icon shown when the app is closed may still receive the operating system's grey compatibility background; full modern Icon Composer assets require the additional Xcode asset tools, which are not installed here. The original artwork is unchanged.
