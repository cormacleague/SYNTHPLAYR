#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
app="$tmp/SYNTHPLAYR.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.synthplayr.player</string>
<key>CFBundleName</key><string>SYNTHPLAYR</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleExecutable</key><string>SYNTHPLAYR</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.9.0</string>
<key>CFBundleVersion</key><string>18</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
for arch in arm64 x86_64; do
    swiftc -module-cache-path "${SYNTHPLAYR_MODULE_CACHE:-$tmp/cache}" -O -target "$arch-apple-macosx13.0" Beat.swift Mixer.swift MixerUI.swift Atmosphere.swift Chance.swift Harmony.swift Generative.swift Turns.swift Engine.swift MIDI.swift Preview.swift Theme.swift Visualizer.swift Vibes.swift GenerativeUI.swift HarmonyUI.swift Persistence.swift Algorhythm.swift Composition.swift AlgorhythmUI.swift PerformanceUI.swift Diagnostics.swift Controls.swift WaveShader.swift Waves.swift Modules.swift ModulesUI.swift App.swift -o "$tmp/$arch"
done
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$app/Contents/MacOS/SYNTHPLAYR"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
mkdir -p outputs
ditto -c -k --norsrc --noextattr --keepParent "$app" outputs/SYNTHPLAYR-v0.9.0.zip
ditto --norsrc --noextattr "$app" SYNTHPLAYR.app
