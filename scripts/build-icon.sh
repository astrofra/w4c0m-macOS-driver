#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
iconset="$PWD/.build/W4c0m.iconset"
mkdir -p "$iconset" .build/native
# Native macOS packaging: every representation comes from the same square master.
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Resources/AppIcon.png \
    --out "$iconset/icon_${size}x${size}.png" >/dev/null
  retina_size=$((size * 2))
  sips -z "$retina_size" "$retina_size" Resources/AppIcon.png \
    --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o .build/native/W4c0m.icns
printf 'Icon: %s/.build/native/W4c0m.icns\n' "$PWD"
