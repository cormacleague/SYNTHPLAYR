# SYNTHPLAYR icon

Created with OpenAI’s built-in image-generation tool for SYNTHPLAYR. Native macOS sips resized the artwork; PNG representations were packaged into the standard ICNS container, converting the artwork into the multi-resolution AppIcon.icns used by build.sh.

## Final generation prompt

Use case: stylized-concept. Asset type: finished macOS application icon for SYNTHPLAYR, a generative synthesizer and rhythm playground. Create one square 1024 by 1024 icon, front-facing and centered. A beautifully crafted near-black translucent glass rounded-square tile with subtle beveled rim, occupying 88 percent of the canvas, genuinely transparent outside the tile. Within the tile a single bold sculptural mint-turquoise waveform curves into a flowing abstract S, crossing an amber-gold circular rhythm ring with five tiny luminous beat nodes. Two simple interlocking musical elements, clear strong silhouette at 32 pixels. Premium restrained 3D glass and enamel, soft top-left highlight, deep ink interior, mint and warm amber matching an ambient synth console. Symmetric visual balance, generous breathing room, no text, no letters as typography, no numbers, no keyboard, no musical-note glyph, no extra objects, no mockup scene, no exterior shadow beyond the tile. Produce the actual standalone app icon artwork, not a presentation.

## Running versus closed Dock appearance

The runtime `applicationIconImage` override only controls the running Dock tile. The closed/pinned tile uses the bundled icon and macOS compatibility rendering. The current ICNS-only build can therefore regain a gray frame after quit. A compiled modern icon asset needs the full Xcode icon toolchain, not just the installed Command Line Tools; this remains a packaging follow-up, not a fixed issue in 0.8.5.
