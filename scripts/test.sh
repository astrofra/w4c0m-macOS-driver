#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
xcrun swiftc -target "$(uname -m)-apple-macosx13.0" -module-cache-path .build/module-cache \
  -I .build/native -L .build/native -lTabletCore Tests/main.swift -o .build/native/core-tests
.build/native/core-tests
xcrun swiftc -target "$(uname -m)-apple-macosx13.0" -module-cache-path .build/module-cache \
  -I .build/native -L .build/native -lTabletCore -framework AppKit \
  Sources/W4c0m/MouseOutput.swift Tests/Output/main.swift -o .build/native/output-tests
.build/native/output-tests
