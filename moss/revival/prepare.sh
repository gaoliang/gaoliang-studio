#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
rev=moss/revival
mkdir -p "$rev/qa" exports/dew/01 exports/dew/02 exports/dew/pair "$rev/pair/qa"
for mode in 01 02; do
    blender -b "$rev/$mode/Dew.blend" --python-exit-code 1 -P "$rev/check.py"
    node "$rev/sound.js" "$mode"
done
node "$rev/mix.js"
clang -O3 -c "$rev/Finish.c" -o "$rev/qa/Finish.o"
flags=(-suppress-warnings -parse-as-library -O -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules")
swiftc "${flags[@]}" "$rev/Master.swift" "$rev/qa/Finish.o" -o "$rev/qa/master"
swiftc "${flags[@]}" "$rev/Verify.swift" -o "$rev/qa/verify"
