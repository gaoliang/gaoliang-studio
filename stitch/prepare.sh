#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p stitch/qa exports/stitch
node stitch/foley.js
clang -O3 -c stitch/Finish.c -o stitch/qa/Finish.o
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" stitch/Encode.swift stitch/qa/Finish.o -o stitch/qa/encode
swiftc -suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" stitch/Verify.swift -o stitch/qa/verify
