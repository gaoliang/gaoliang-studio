#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="TokenPress.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" press/*.swift -o "$app/MacOS/TokenPress"
cp press/Press.metal "$app/Resources/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Token Press</string>
<key>CFBundleExecutable</key><string>TokenPress</string>
<key>CFBundleIdentifier</key><string>studio.oddui.tokenpress</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - TokenPress.app
