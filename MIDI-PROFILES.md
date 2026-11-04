# Vibes hardware controls

Vibes sends MIDI Control Change messages on the track's chosen output and channel. Controls start with an unknown value (a dash). Moving a knob or choosing a switch value sends that parameter. Values shown afterward are the last successful submissions by SYNTHPLAYR, and can differ from hardware knobs edited independently. MIDI provides no acknowledgement here.

Opening the app, selecting a profile, pressing Play, and restoring a Capture send no Vibes values. Output/channel/profile changes clear the displayed values. Capture retains composition settings, while Return clears Vibes readouts to avoid implying that hardware settings were restored. Preview sound does not implement hardware Vibes controls.

## Moog Matriarch

13 controls across Modulation, Delay, and Oscillators. Continuous controls use documented 14-bit MSB/LSB CC pairs. Switches use 0 and 127. Set the instrument's MIDI receive channel and enable reception of MIDI CCs.

Noise cutoff controls the noise source's filter. The main analogue filter cutoff/resonance and delay mix/feedback remain hardware patch controls. The delay sync switch needs an external clock source for synchronization. SYNTHPLAYR 0.4 does not generate MIDI clock.

Sources checked November 3, 2026:
- [Matriarch manual, MIDI documentation](https://cdn.inmusicbrands.com/Moog/Matriarch/Matriarch_Manual_012023.pdf)
- [Matriarch Dark manual, CC table](https://api.moogmusic.com/sites/default/files/2020-09/Matriarch%20Dark%20Manual.pdf)
- [Matriarch firmware 1.2.0 MIDI mapping](https://api.moogmusic.com/sites/default/files/2020-09/Matriarch_V1.2.0_Firmware_Notes.pdf)

## Moog Sirin

22 controls across Filter, Modulation, Envelopes, and Oscillators. Continuous controls send the documented 7-bit MSB CC, and switches send 0 or 127. The modulation wheel controls the overall depth of the LFO after the first received mod-wheel message. Decay and release share the corresponding envelope control when Release is enabled. LFO MIDI sync requires an external MIDI clock.

Source:
- [Sirin manual, MIDI implementation and cheat sheet](https://api.moogmusic.com/sites/default/files/2019-02/Sirin_Manual_2_1.pdf)

## Korg Phase8

13 controls covering modulation, Air, Shift, and the eight envelopes. Enable MIDI CC RX in Global Parameters and match the receive channel. Mod Type sends the exact discrete values 0, 64, or 127. Shift changes trigger delay on the instrument and may affect perceived timing.

Source:
- [Phase8 MIDI implementation rev. 1.01, received channel messages](https://www.korg.com/us/support/download/manual/0/1008/5659/)

## Hardware checks

With a quiet patch and low monitoring level, move one control at a time and check its effect. Verify Matriarch noise cutoff using an audible noise source, delay settings with delay audible, and Sirin LFO depth with the mod wheel raised. Check each Phase8 envelope on its corresponding slot. Turn the physical knob to compare behavior.

The MIDI byte mappings and routing have automated tests. Audible behavior and firmware differences require testing on the physical synths.
