#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
target="${1:-exports/$(date +%Y%m%d-%H%M%S)}"
fps="${2:-60}"
if [[ "$fps" != 60 && "$fps" != 120 ]]; then
    echo '用法 bash native/render.sh [输出目录] [60|120]' >&2
    exit 2
fi
plate="exports/GlassPlate.png"
name=Kamakura
app=RainPlayer
sources=(native/Rain.swift)
if [[ "${WEATHER:-0}" == 1 ]]; then
    plate="exports/weather/GlassPlate.png"
    name=Victoria
    if [[ "${WINDOWED:-0}" == 1 ]]; then
        name=Victoria-Mac
        for i in 0 1 2; do
            if [[ ! -f "exports/weather/control-$i.png" ]]; then
                echo "请先在天气之窗按 ⌘⇧B 导出窗口按钮。" >&2
                exit 1
            fi
        done
    fi
    app=WeatherWindow
    sources+=(-D WEATHER native/Weather.swift)
fi
if [[ ! -f "$plate" ]]; then
    echo "请先在项目中的 $app.app 按 ⌘⇧E 生成玻璃底图。" >&2
    exit 1
fi
for ratio in 3x4 1x1; do
    if [[ -e "$target/$name-$ratio-${fps}fps.mp4" ]]; then
        echo "成片已存在，请另选输出目录。$target" >&2
        exit 1
    fi
done
temp=$(mktemp -d "${TMPDIR:-/tmp}/rain-movie.XXXXXX")
build=(swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/kol-swift-modules")
"${build[@]}" -D MOVIE "${sources[@]}" native/Water.swift native/Runoff.swift native/StreetRain.swift native/Render.swift -o "$temp/Render"
"${build[@]}" native/tests/MovieCheck.swift -o "$temp/Check"
"$temp/Render" "$plate" "$temp/take.mov" "$fps"
bash native/loop.sh "$temp/take.mov" "$target"
"$temp/Check" "$target/$name-3x4-${fps}fps.mp4" "$target/$name-1x1-${fps}fps.mp4"
unlink "$temp/take.mov"
