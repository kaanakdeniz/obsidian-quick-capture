# Obsidian Quick Capture

A local macOS menu-bar app for saving quick Markdown notes to an inbox folder
you choose. Obsidian does not need to be running.

## Install

Requires macOS 13 or later on Apple silicon or Intel and the
[GitHub CLI](https://cli.github.com):

```sh
brew install gh
curl -fsSL https://raw.githubusercontent.com/kaanakdeniz/obsidian-quick-capture/main/install.sh | sh
```

The [installer](install.sh) downloads the latest release, verifies its GitHub
build-provenance attestation against this repository's release workflow, checks
the checksum and app signature, then installs into `~/Applications`. GitHub may
require `gh auth login` for verification. No administrator access is needed.
Quit the app before rerunning the command to update; existing settings are kept.
Set `QUICK_CAPTURE_INSTALL_DIR` to an absolute directory to choose another
location, or `QUICK_CAPTURE_NO_OPEN=1` to skip launching after installation.

To inspect the installer before running it:

```sh
curl -fsSLo install.sh https://raw.githubusercontent.com/kaanakdeniz/obsidian-quick-capture/main/install.sh
less install.sh
sh install.sh
```

Alternatively, download `Quick-Capture-macOS.zip` from the
[releases page](https://github.com/kaanakdeniz/obsidian-quick-capture/releases),
extract it, move `Quick Capture.app` to Applications, and open it.
On first launch, choose your existing inbox folder
in Settings and click **Apply**. The chosen folder itself is the inbox; it can
be a folder inside your Obsidian vault.

The app is ad-hoc signed, not notarized by Apple, so macOS may block it or show
a security warning. Only open a copy from a source you trust, and follow your
organization's software-installation policies. If permitted, macOS may offer
**Open Anyway** under System Settings > Privacy & Security after a blocked
launch. The installer does not remove quarantine attributes or disable macOS
security checks. The app does not automatically start at login.

## Build from source

Requires the Swift command-line tools. From this directory:

```sh
bash build.sh
open ".build/Quick Capture.app"
```

The build is universal and ad-hoc signed. Building it does not install it or
set it to start at login.

## Use

Press **Control–Option–Space** to open or focus the capture window, or choose
Capture from the menu-bar pencil icon. Enter multiple lines and press
**Command–Return** (or click Save to Inbox). Notes are saved as
`00 - INBOX/YYYY-MM-DD/001.md`, `002.md`, and so on, using the local date.
Each new number follows the highest existing numbered Markdown file for that
day; existing files are never overwritten. The confirmation means the local
write succeeded; it does not indicate your cloud storage has synced.
Each new note starts with its local capture time as `HH:mm`, followed by a
blank line and the original text. The time and day folder use the same moment.
After a successful save, the capture window closes while the app stays in the
menu bar; use the shortcut or menu to open it again. The previous success
message is cleared on reopening; errors and unsaved drafts are retained.

Choose **Settings…** from the menu bar to record a different global shortcut
and select an inbox folder, then click **Apply**. The chosen folder itself is
the inbox; dated folders are created inside it. Settings persist between
launches. A conflicting or invalid shortcut leaves the previous shortcut and
settings unchanged. The recorder requires a regular key with Control, Option,
or Command; Command without another modifier and special editing keys are not
accepted. The selected folder must remain accessible and is not recreated if
it disappears.
Choosing a folder retains a security-scoped bookmark for later access. If access
is denied or a saved permission becomes
stale, choose the inbox again in Settings and apply it. macOS may also require
permission for Capture under Privacy & Security. The app does not silently
switch to a different folder.

The editor works directly with Markdown. The toolbar inserts bold, italic,
H2 or other heading levels, bulleted and numbered lists, checklists, quotes,
inline code, fenced code blocks, and links. Select text to format it; line
controls apply to all selected lines. With no selection, markers are inserted
at the caret. For a selected link label, the `url` placeholder is selected.
The editor supports the usual Command shortcuts for select all, copy, cut,
paste, undo, and redo (Command–Shift–Z).

Closing the window retains an unsaved draft while the app runs. Quitting with a
draft asks before discarding it. If saving fails, the draft remains in the
window. The app creates the day folder inside the existing selected inbox; it
never creates or selects a vault. If a write fails after file creation, a
partial numbered file may remain and the draft stays open. The inbox and day
folders must be directories rather than symbolic links. Grant macOS file
access if prompted. If another app owns the shortcut, an error is shown and
the menu-bar Capture command remains available.

## Developer checks

Run all core and AppKit editor checks with `bash scripts/check.sh`.
To produce the release ZIP and checksums, run `bash build.sh` followed by
`bash scripts/package.sh`. Run `bash Tests/InstallerChecks/check.sh` to exercise
fresh installs, updates, and rejection of invalid downloads using a mock GitHub
CLI and an isolated installation folder.

Publishing a GitHub release with a tag matching the version in `Info.plist`
(for example `v1.0.0`) runs these checks, builds both architectures, and uploads
attested assets to that release. No Apple signing credentials are required.

To run the tests without touching the vault:

```sh
mkdir -p .build/tmp
TMPDIR="$PWD/.build/tmp" swift run CaptureCoreChecks
```

The isolated AppKit shortcut check uses a private pasteboard:

```sh
TMPDIR="$PWD/.build/tmp" swiftc Sources/QuickCapture/CaptureWindow.swift \
  Sources/QuickCapture/EditorFactory.swift Tests/ShortcutChecks/main.swift -o .build/ShortcutChecks
.build/ShortcutChecks
```

The Markdown editor checks exercise AppKit formatting and undo in an isolated process:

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
