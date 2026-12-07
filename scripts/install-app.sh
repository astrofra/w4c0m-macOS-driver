#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh
install_path="$HOME/Applications/W4c0m.app"
if pgrep -f "^${install_path}/Contents/MacOS/w4c0m$" >/dev/null; then
  printf 'Quitte W4c0m avant de remplacer son application.\n' >&2
  exit 1
fi
mkdir -p "$HOME/Applications"
stage_path="$(mktemp -d "$HOME/Applications/.w4c0m-install.XXXXXX")"
trap 'rm -rf "$stage_path"' EXIT
ditto dist/W4c0m.app "$stage_path/W4c0m.app"
codesign --verify --strict "$stage_path/W4c0m.app"
if [ -e "$install_path" ]; then
  # Keep the previous app outside Launch Services' usual application search paths.
  previous="$HOME/Library/Application Support/W4c0m/Previous Build"
  mkdir -p "$previous"
  backup_path="$(mktemp -d "$previous/build.XXXXXX")"
  mv "$install_path" "$backup_path/W4c0m.app"
fi
mv "$stage_path/W4c0m.app" "$install_path"
printf '\nApplication installée : %s\nLancer : open "%s"\n' "$install_path" "$install_path"
