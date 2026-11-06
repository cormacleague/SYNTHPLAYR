# SYNTHPLAYR 0.8.5

## Instrument-driven scenery

Paint adds one blob and its droplets per enabled voice. Kelp Forest adds a three-frond cluster per enabled voice. Code Rain adds three symbol streams per enabled voice. With no enabled voices, only the base background remains. Adding, removing or enabling/disabling instruments updates the scenery, including while stopped. Muting keeps an instrument's scenery but suppresses its note reaction, matching the distinction between mute and power.

Placement and Paint/Kelp smoothing belong to the voice UUID, so deleting a different voice does not shuffle the remaining artwork or transfer its swell. Musical note messages still animate both software and MIDI voices. Paint retains constant brightness and slow lava-lamp movement; Kelp retains gentle currents. Reduce Motion and background-only mode still apply. No audio or MIDI scheduling changes.

## Control colors

Aurora uses muted silver/chrome accents; Dark uses soft teal; Light uses deep teal for contrast; Paint keeps bright teal; Code Rain uses muted green; Kelp Forest uses greenish amber. Semantic Play/Panic colors and instrument identity colors remain distinct.

## Dock icon limitation

The running app explicitly sets `NSApplication.applicationIconImage` from the ICNS artwork. Once the app quits, the Dock returns to macOS's rendering of the bundled legacy icon, which can have a gray compatibility frame. The runtime override cannot change that closed-app rendering. The current build environment has Command Line Tools but no `actool`/full Xcode icon compiler, so this release does not claim a permanent closed-app icon fix. A future build should package a compiled modern app icon alongside the legacy ICNS, then verify the pinned Dock icon both before launch and after quit.

## Checks

Build with `./build.sh`. In each of Paint, Kelp Forest and Code Rain, begin with all voices disabled: no objects should appear. Add/enable a software voice, then another; disable/remove either and verify the other stays put. Repeat with a MIDI profile (objects do not require a connected output; note reactions require successful generated notes). Check the same operations while stopped and playing. Compare theme control colors in Configuration, Edit and Visualize. Hardware audio behavior is unchanged.
