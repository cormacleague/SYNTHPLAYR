# SYNTHPLAYR 0.8.4

The subtitle now reads **generative sound playground**, covering MIDI hardware, internal instruments, composition and visual play.

## Appearance

Configuration → Appearance selects Aurora (the original default), Dark (teal ink with subtle amber shading), Light (amber paper with teal details), Paint (original procedural ink splashes), Code Rain (vertical teal Unicode streams with occasional amber columns), or Kelp Forest (amber fronds in a deep teal sea). No franchise artwork, fonts or assets are bundled. The choice persists locally on this Mac, independently of musical sessions. Configuration is now accessible in Visualize as well as Edit/Perform.

Aurora retains the original reactive background and Liquid Glass. Other themes use matching solid-tinted panels to keep controls legible. All themes respond to successful generated note messages, including external MIDI. Dark/Light add subtle soft teal/amber glows, Paint slowly drifts and swells like a lava lamp with constant brightness, and Code Rain brightens the columns assigned to active voices. Mute and internal Solo are respected. Kelp Forest uses layered amber fronds that bend with a slow current; smoothed note activity gently strengthens the swell without changing brightness. Paint and Kelp Forest use 2.5-second rise / 4.5-second fall smoothing, rounded morphing blobs and small movements instead of note flashes. Attack/release shaping softens the other themes. New themes use bounded 15 fps drawing while playing and pause when stopped. Reduce Motion removes decorative movement and paint scaling with Paint staying still and the other themes retaining gentle note-driven brightness. Theme animation never consumes musical randomness or changes MIDI/audio settings.

## Configuration

View, Mixer, Session, Routing, MIDI diagnostics and Appearance can all collapse, in that order. Theme names are short; the saved preference identifiers remain compatible. Routing contains separate collapsible voice entries. Session/Routing begin collapsed; existing routing safety remains: turn a voice off before editing its destination while other voices play.

## Visualizer

Rings and Wave ribbons now have stronger contrast and thicker strokes; Visual controls → Line weight adjusts them from 1–6 points. The opaque dark rectangle and outline are removed: rings, Wave ribbons, dice and labels now sit directly over the selected app background. **Background only** hides all of that artwork, including the star field and inner labels, without changing individual element settings. Toggle it off to restore them. Hide visual controls and close Configuration for a clear background view. The app header and transport remain available for playback and Panic.

## Checking the build

Run `./build.sh` on macOS 13+ with the Apple Swift toolchain. In Configuration, choose each theme and try collapsing Session and Routing. Switch to Visualize, turn Background only on/off, and verify the original overlay options return intact. Restart the app to check the theme preference. Check Light with both internal and MIDI track controls. Musical scheduling, session format and DSP are unchanged.
