# SYNTHPLAYR 0.7.2 — live tracks

- Add hardware tracks, internal instruments or a drum kit while playing (up to 16 tracks).
- Enable/disable in Edit mode; Perform mode now has an on switch as well as mute.
- Turning off or removing a track releases its notes within the 50 ms control update, without restarting other tracks. Removal releases immediately.
- Turn a track off to edit its profile/output/channel, then turn it back on. Enabled tracks retain protected routing. Duplicate routes or invalid outputs leave the new track off with a message.
- Newly enabled tracks begin their motif/ring at its first step on the next division boundary of the shared clock. Existing tracks retain scheduler positions, held notes and random streams.
- All tracks off is a silent running transport. Re-enabling a track joins it; Stop and Panic remain available.
- The master turn length still follows the selected master track, or the first enabled track when no explicit master is set. Removing the master falls back to the remaining tracks.
- Harmony demo still requires Stop because it changes the complete progression and master track. Wave creation also remains stopped-only.
- MIDI cleanup failures and output disconnects retain the existing global Stop/Panic safety behavior. Hardware and Intel runtime testing remain necessary.

Validation: automated live membership, survivor timing, duplicate rejection, silent transport, rerouting, failed-release cleanup, plus the full existing playback/audio/session suite. Metal shader checks skip without a Metal device.
