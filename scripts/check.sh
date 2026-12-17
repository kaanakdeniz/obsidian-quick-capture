#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/tmp .build/markdown-checks
export TMPDIR="$PWD/.build/tmp"
sh -n install.sh
bash -n build.sh scripts/package.sh Tests/InstallerChecks/check.sh
swift run CaptureCoreChecks
swift run UpdateChecks
swiftc Sources/QuickCapture/CaptureWindow.swift Sources/QuickCapture/EditorFactory.swift \
    Tests/ShortcutChecks/main.swift -o .build/ShortcutChecks
.build/ShortcutChecks
swiftc -emit-library -emit-module -module-name CaptureCore Sources/CaptureCore/*.swift \
    -emit-module-path .build/markdown-checks/CaptureCore.swiftmodule \
    -o .build/markdown-checks/libCaptureCore.dylib
swiftc -I .build/markdown-checks -L .build/markdown-checks -lCaptureCore \
    Sources/QuickCapture/CaptureWindow.swift Sources/QuickCapture/EditorFactory.swift \
    Sources/QuickCapture/MarkdownEditor.swift Tests/MarkdownEditorChecks/main.swift \
    -o .build/markdown-checks/MarkdownEditorChecks
DYLD_LIBRARY_PATH="$PWD/.build/markdown-checks" .build/markdown-checks/MarkdownEditorChecks
swiftc -I .build/markdown-checks -L .build/markdown-checks -lCaptureCore \
    Sources/QuickCapture/RecorderButton.swift Tests/RecorderChecks/main.swift \
    -o .build/markdown-checks/RecorderChecks
DYLD_LIBRARY_PATH="$PWD/.build/markdown-checks" .build/markdown-checks/RecorderChecks
swiftc -I .build/markdown-checks -L .build/markdown-checks -lCaptureCore \
    Sources/QuickCapture/CaptureStyle.swift Sources/QuickCapture/RecorderButton.swift \
    Sources/QuickCapture/SettingsView.swift Sources/QuickCapture/UpdateCheckView.swift \
    Tests/UpdateViewChecks/main.swift -o .build/markdown-checks/UpdateViewChecks
DYLD_LIBRARY_PATH="$PWD/.build/markdown-checks" .build/markdown-checks/UpdateViewChecks
