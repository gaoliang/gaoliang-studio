#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p eclipse/qa exports/eclipse
node eclipse/sound.js
clang -O3 -c eclipse/Finish.c -o eclipse/qa/Finish.o
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" eclipse/Encode.swift eclipse/qa/Finish.o -o eclipse/qa/encode
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" eclipse/Verify.swift -o eclipse/qa/verify
