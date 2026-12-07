#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/native .build/module-cache
target="$(uname -m)-apple-macosx13.0"
xcrun swiftc -O -target "$target" -module-cache-path .build/module-cache \
  -emit-library -static -emit-module -module-name TabletCore \
  -emit-module-path .build/native/TabletCore.swiftmodule \
  Sources/TabletCore/*.swift -o .build/native/libTabletCore.a
xcrun swiftc -O -target "$target" -module-cache-path .build/module-cache \
  -I .build/native -L .build/native -lTabletCore \
  -framework AppKit -framework IOKit -framework ApplicationServices \
  Sources/W4c0m/*.swift -o .build/native/w4c0m
printf 'Binaire : %s/.build/native/w4c0m\n' "$PWD"
