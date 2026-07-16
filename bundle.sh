#!/bin/bash
# Bundles the swift-build release executable into a menu-bar-only .app.
set -euo pipefail
cd "$(dirname "$0")"

echo ">> swift build -c release"
swift build -c release

BIN=".build/release/MusicInfoBar"
APP="build/MusicInfoBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/MusicInfoBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"

echo "Built: $(pwd)/$APP"
echo "Open with: open \"$APP\""