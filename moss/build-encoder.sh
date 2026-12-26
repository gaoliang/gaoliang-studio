#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p exports/dew moss/qa
node moss/sound.js
clang -O3 -c moss/Finish.c -o moss/qa/Finish.o
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" moss/Master.swift moss/qa/Finish.o -o moss/qa/master
