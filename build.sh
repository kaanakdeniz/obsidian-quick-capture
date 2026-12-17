#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/tmp
export TMPDIR="$PWD/.build/tmp"
swift build -c release --arch arm64 --arch x86_64
bin=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)
app="$PWD/.build/Quick Capture.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp "$bin/QuickCapture" "$app/Contents/MacOS/QuickCapture"
cp install.sh "$app/Contents/Resources/install.sh"
cp scripts/install-update.sh "$app/Contents/Resources/install-update.sh"
codesign --force --sign - "$app"
echo "Built $app"
