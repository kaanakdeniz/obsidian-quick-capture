# Quick Capture

Save a thought as Markdown from anywhere on your Mac.
A menu-bar app that writes plain Markdown files to a folder you choose. Use it
on its own or with any notes app that reads Markdown, such as Obsidian.

> [!NOTE]
> No other app is required. The repository is still named
> `obsidian-quick-capture`, so download and install links use that name.

[Download for macOS](https://github.com/kaanakdeniz/obsidian-quick-capture/releases/latest)
· [Install script](#install)
· [Usage and troubleshooting](docs/USAGE.md)

![Illustrated capture flow: open with Control-Option-Space, write a Markdown note, then save locally](docs/images/capture-flow.gif)

## Features

- Capture from the menu bar or a customizable global shortcut, without opening
  another app.
- Choose any existing folder as the inbox; settings persist between launches.
- Write Markdown with toolbar actions and keyboard shortcuts, including
  formatting, links, lists, and code. Paste a URL over selected text to make a
  Markdown link.
- Attach images from files or the clipboard.
- Save timestamped notes in dated folders with numbered filenames; existing
  notes are never overwritten.
- Keep drafts when closing the capture window, and get a warning before
  quitting with unsaved content.
- Check for updates daily (optional) and install approved updates in the
  background with a progress window. Updates are verified before installation.
- Native macOS app for macOS 13 or later, on Apple silicon and Intel.

## Install

Requires macOS 13 or later, Apple silicon or Intel, and the
[GitHub CLI](https://cli.github.com). If `gh` isn’t installed yet:

```sh
brew install gh
```

Then install Quick Capture:

```sh
curl -fsSL https://raw.githubusercontent.com/kaanakdeniz/obsidian-quick-capture/main/install.sh | sh
```

The [installer](install.sh) verifies release provenance, checksum, and app
signature before installing `~/Applications/Quick Capture.app`. No administrator
access is needed. GitHub may require `gh auth login` for verification.

Prefer a download? Get `Quick-Capture-macOS.zip` from the
[latest release](https://github.com/kaanakdeniz/obsidian-quick-capture/releases/latest),
extract it, and move `Quick Capture.app` to Applications.

> [!IMPORTANT]
> The app is ad-hoc signed, not notarized by Apple. macOS may block a downloaded
> copy. If macOS blocks the app, do not override the warning or change
> Gatekeeper settings; ask your IT or security team and follow your
> organization’s software policy. Only install a trusted release. The installer
> does not remove quarantine attributes or disable macOS security checks.

[Installer options and inspecting the script](docs/USAGE.md#installation-options)

## Choose your inbox

On first launch, click **Choose…**, select any existing folder to use as your
inbox, then click **Start capturing**. There is no default notes path.
The selected folder itself is the inbox; the app never creates it for you.
Saving stays disabled until you apply a folder.

![Illustrated first launch: choose an existing folder, confirm the inbox, then start capturing](docs/images/first-launch.gif)

The application’s install location and your notes inbox are separate.
Change the inbox or global shortcut later in **Settings…**.

## Capture

1. Press **Control-Option-Space**, or choose **Capture** from the menu-bar pencil.
2. Write a Markdown note. Use the toolbar to format it, add images, or paste an
   image with **Command-V**.
3. Press **Command-Return** or click **Save to Inbox**.

Use **Command-B** for bold, **Command-I** for italic, or **Command-K** for a
link. Paste a web URL over selected text to turn it into a Markdown link.
[All formatting shortcuts](docs/USAGE.md#editing)

Each note starts with its local capture time and is saved inside your inbox as
`YYYY-MM-DD/001.md`, `002.md`, and so on. Images are copied beside the note.
Existing files are never overwritten.

A successful save closes the capture window; the app stays in the menu bar.
Closing without saving retains the draft while the app runs. Quitting with an
unsaved draft or images asks before discarding them. A save confirmation means
the local write succeeded, not that cloud storage has synced.

## Updates

Quick Capture checks for updates at launch and once a day while it is running.
Turn this off in Settings with **Automatically check for updates**. You can also
check from the menu bar or Settings. When a new version is available, choose
**Install Update** in Settings. Quick Capture downloads and verifies the update
in the background, shows its progress, then restarts. Updates are never
installed without your approval.

Save your drafts and quit the app before rerunning the install command or
replacing it with a downloaded release. Your inbox and settings are kept.

## Build and contribute

With the Swift command-line tools installed:

```sh
bash build.sh
open ".build/Quick Capture.app"
```

Building does not install the app or enable launch at login.
See [development](docs/DEVELOPING.md) for checks, release packaging, and
regenerating the GIFs.
