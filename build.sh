#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/tmp
export TMPDIR="$PWD/.build/tmp"
swift build -c release --arch arm64 --arch x86_64
app="$PWD/.build/Quick Capture.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
cp .build/release/QuickCapture "$app/Contents/MacOS/QuickCapture"
codesign --force --sign - "$app"
echo "Built $app"
