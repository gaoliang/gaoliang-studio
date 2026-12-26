#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
APP="RainPlayer.app/Contents"
[[ -f assets/rain.wav ]] || node native/rain-audio.js
mkdir -p "$APP/MacOS" "$APP/Resources"
swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" native/Rain.swift native/DemoExport.swift native/Water.swift native/Runoff.swift native/StreetRain.swift -o "$APP/MacOS/RainPlayer"
cp assets/kamakura.png assets/kamakura-night.svg assets/rain.wav "$APP/Resources/"
cat > "$APP/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>RainPlayer</string>
<key>CFBundleDisplayName</key><string>镰仓夜雨</string>
<key>CFBundleExecutable</key><string>RainPlayer</string>
<key>CFBundleIdentifier</key><string>studio.oddui.rainplayer</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST
codesign --force --sign - RainPlayer.app
