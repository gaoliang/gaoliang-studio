#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-exports/seasons/$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$target"
work=$(mktemp -d "${TMPDIR:-/tmp}/seasons.XXXXXX")
echo "$work"
build=(swiftc -suppress-warnings -O -target "$(uname -m)-apple-macosx26.0" -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules" -parse-as-library)
"${build[@]}" -D SEASON_MOVIE native/Season.swift native/SeasonMovie.swift -o "$work/Draw"
"${build[@]}" native/Loop.swift native/WindowMatte.swift -o "$work/Loop"
"${build[@]}" native/tests/MovieCheck.swift -o "$work/Check"
for city in Tokyo Paris; do
  if [[ ! -f "exports/seasons/$city-Glass.png" ]]; then
    echo "请先在天气之窗切换到 $city 并按 ⌘⇧E";exit 1
  fi
  for ratio in 1x1 3x4; do
    if [[ -f "$target/$city-Mac-$ratio-60fps.mp4" ]]; then
      echo "目标文件已存在，请另选目录";exit 1
    fi
  done
  node native/season-sound.js "$city" "$work/$city.wav"
  "$work/Draw" "$city" "$work/$city.mov"
  WEATHER=1 WINDOWED=1 GLASS_SCENE="$city" "$work/Loop" "$work/$city.mov" "$work/$city.wav" "$target"
  "$work/Check" "$target/$city-Mac-3x4-60fps.mp4" "$target/$city-Mac-1x1-60fps.mp4"
  unlink "$work/$city.mov"
done
