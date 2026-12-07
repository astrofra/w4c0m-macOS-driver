#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
xcrun swiftc -target "$(uname -m)-apple-macosx13.0" -module-cache-path .build/module-cache \
  -I .build/native -L .build/native -lTabletCore Tests/main.swift -o .build/native/core-tests
.build/native/core-tests
