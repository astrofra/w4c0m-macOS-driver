#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
./scripts/build-icon.sh
bin_dir="$PWD/.build/native"
app_path="$PWD/dist/W4c0m.app"
mkdir -p "$app_path/Contents/MacOS"
cp "$bin_dir/w4c0m" "$app_path/Contents/MacOS/w4c0m"
cat > "$app_path/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>W4c0m</string>
  <key>CFBundleDisplayName</key><string>W4c0m</string>
  <key>CFBundleIdentifier</key><string>org.w4c0m.CTH680</string>
  <key>CFBundleExecutable</key><string>w4c0m</string>
  <key>CFBundleIconFile</key><string>W4c0m.icns</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.3.0</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSInputMonitoringUsageDescription</key><string>Read pen position, pressure and buttons from the Wacom CTH-680.</string>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0-or-later. See LICENSE.</string>
</dict></plist>
PLIST
mkdir -p "$app_path/Contents/Resources"
cp LICENSE "$app_path/Contents/Resources/LICENSE"
cp "$bin_dir/W4c0m.icns" "$app_path/Contents/Resources/W4c0m.icns"
signing_identity="${W4C0M_SIGN_IDENTITY:-}"
if [ -z "$signing_identity" ]; then
  signing_identity="$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2; exit}')"
fi
if [ -z "$signing_identity" ]; then
  signing_identity="-"
  printf 'Aucun certificat Developer ID : signature ad hoc (les autorisations peuvent expirer après reconstruction).\n'
fi
# Local build: use an existing identity for a stable designated requirement, with no
# timestamp/notarization network request. Never fall back silently if signing fails.
codesign --force --sign "$signing_identity" --timestamp=none --identifier org.w4c0m.CTH680 "$app_path"
codesign --verify --strict "$app_path"
printf '\nApplication créée : %s\nLancer : open "%s"\n' "$app_path" "$app_path"
