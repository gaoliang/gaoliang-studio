#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-build}" == window ]]; then
    export WINDOWED=1
    shift
    set -- render "$@"
fi
if [[ "${1:-build}" == render ]]; then
    WEATHER=1 bash native/render.sh "${2:-exports/weather/$(date +%Y%m%d-%H%M%S)}" "${3:-120}"
    exit
fi
app=WeatherWindow.app/Contents
[[ -f assets/rain.wav ]] || node native/rain-audio.js
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -D WEATHER -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" native/{Rain,Weather,Season,WindowControls,DemoExport,Water,Runoff,StreetRain}.swift -o "$app/MacOS/WeatherWindow"
cp assets/{victoria,mist,tokyo,rime}.png native/Season.metal assets/rain.wav "$app/Resources/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>WeatherWindow</string>
<key>CFBundleDisplayName</key><string>天气之窗</string>
<key>CFBundleExecutable</key><string>WeatherWindow</string>
<key>CFBundleIdentifier</key><string>studio.oddui.weatherwindow</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST
codesign --force --sign - WeatherWindow.app
