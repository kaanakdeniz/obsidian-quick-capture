#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/.build/Quick Capture.app"
codesign --verify --deep --strict "$app"
architectures=$(lipo -archs "$app/Contents/MacOS/QuickCapture")
[[ " $architectures " == *" arm64 "* && " $architectures " == *" x86_64 "* ]]
mkdir -p .build/release-package/"Quick Capture" .build/release-assets
ditto "$app" ".build/release-package/Quick Capture/Quick Capture.app"
cp README.md ".build/release-package/Quick Capture/README.md"
ditto -c -k --sequesterRsrc --keepParent ".build/release-package/Quick Capture" \
    .build/release-assets/Quick-Capture-macOS.zip
(
    cd .build/release-assets
    shasum -a 256 Quick-Capture-macOS.zip > SHA256SUMS
)
