#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
take="${1:?Supply a raw take in exports/}"
target="${2:-exports}"
mkdir -p "$target"
temp=$(mktemp -d "${TMPDIR:-/tmp}/kamakura.XXXXXX")
node native/loop-sound.js "$temp/loop.wav"
swiftc -O -suppress-warnings -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" native/Loop.swift native/WindowMatte.swift -o "$temp/Loop"
"$temp/Loop" "$take" "$temp/loop.wav" "$target"
