# Development

Requires macOS 13 or later and the Swift command-line tools.

## Build

From the repository root:

```sh
bash build.sh
open ".build/Quick Capture.app"
```

The build is universal (Apple silicon and Intel) and ad-hoc signed. It does not
install the app or set it to start at login.

## Checks

Run the core, update-check, AppKit editor, and shortcut checks:

```sh
bash scripts/check.sh
```

Core tests use isolated inboxes, editor tests use private pasteboards, and
update tests stub the HTTP transport without contacting GitHub.
To run just the core or update checks:

```sh
mkdir -p .build/tmp
TMPDIR="$PWD/.build/tmp" swift run CaptureCoreChecks
TMPDIR="$PWD/.build/tmp" swift run UpdateChecks
```

The isolated AppKit shortcut check:

```sh
TMPDIR="$PWD/.build/tmp" swiftc Sources/QuickCapture/CaptureWindow.swift \
  Sources/QuickCapture/EditorFactory.swift Tests/ShortcutChecks/main.swift -o .build/ShortcutChecks
.build/ShortcutChecks
```

The Markdown editor checks exercise formatting, undo, and image paste:

```sh
mkdir -p .build/markdown-checks
TMPDIR="$PWD/.build/tmp" swiftc -emit-library -emit-module -module-name CaptureCore \
  Sources/CaptureCore/*.swift -emit-module-path .build/markdown-checks/CaptureCore.swiftmodule \
  -o .build/markdown-checks/libCaptureCore.dylib
TMPDIR="$PWD/.build/tmp" swiftc -I .build/markdown-checks -L .build/markdown-checks -lCaptureCore \
  Sources/QuickCapture/CaptureWindow.swift Sources/QuickCapture/EditorFactory.swift \
  Sources/QuickCapture/MarkdownEditor.swift Tests/MarkdownEditorChecks/main.swift \
  -o .build/markdown-checks/MarkdownEditorChecks
DYLD_LIBRARY_PATH="$PWD/.build/markdown-checks" .build/markdown-checks/MarkdownEditorChecks
```

## README animations

Regenerate both GIFs with macOS frameworks; no packages or screen recording
permission are needed:

```sh
swift scripts/render-demos.swift
```

These are drawn workflow illustrations with example paths and dates, not
recordings of the native app. The output is in `docs/images/`.

## Release

Build the app, then produce the release ZIP and checksums:

```sh
bash build.sh
bash scripts/package.sh
bash Tests/InstallerChecks/check.sh
```

Installer checks cover fresh installs, updates, and rejection of invalid
downloads with a mock GitHub CLI and an isolated installation folder.

Publishing a GitHub release with a tag matching the version in `Info.plist`
(for example `v1.0.0`) runs the checks, builds both architectures, and uploads
attested assets to that release. No Apple signing credentials are required.

`build.sh` embeds the verified installer in the app bundle. The Settings update
control runs it in the background, pinned to the version shown by the release
check, and maps its `==>` stage lines to the progress bar.
