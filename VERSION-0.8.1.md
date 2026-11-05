# SYNTHPLAYR 0.8.1

- Internal tracks use the selected voice name throughout track headers, configuration, performance, chance sources, Waves destinations and ensemble roles. Profile preview voices are named Saw lead, Square bass and Resonator bells. Generic external routing is labeled Generic MIDI. Existing saved sessions retain compatibility.
- Track headers offer Software / MIDI. Software shows the voice selector; MIDI shows the hardware profile, destination and channel. Turn a playing track off before switching its routing. Switching to MIDI clears the destination so you can explicitly select it; the previous sound and profile settings are retained.
- Sound & Noise starts expanded and has a disclosure button. Collapsing it hides the musical controls without changing playback or settings; add-instrument buttons remain available.
- Turn Sequencer also collapses, retaining the live turn counter and follow/page controls; scheduled events continue normally.
- Main panels use the same Liquid Glass surface as track headers on macOS 26+, with material fallback on older supported Macs. Recessed readouts and turn boxes retain dark backgrounds for legibility.

## Checks

Build with `./build.sh`, run `./test.sh`. Open the app, switch an idle track to Software, select Soft pad and check its name in Source and Waves menus. Collapse and expand Sound & Noise and confirm its settings remain. Switch to MIDI and choose the profile, output and channel before enabling. Verify routing stays locked while that track is playing, and other tracks continue when it is disabled for editing.
