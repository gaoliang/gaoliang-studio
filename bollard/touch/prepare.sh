#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p bollard/touch/qa exports/bollard/touch
node bollard/touch/sound.js
clang -O3 -c bollard/touch/Finish.c -o bollard/touch/qa/Finish.o
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" bollard/touch/Encode.swift bollard/touch/Gesture.swift bollard/touch/qa/Finish.o -o bollard/touch/qa/encode
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" bollard/touch/Verify.swift -o bollard/touch/qa/verify

swiftc -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" bollard/touch/Demo.swift -o bollard/touch/qa/demo
