# Usage and troubleshooting

## Installation options

The installer uses `~/Applications` by default. Set
`QUICK_CAPTURE_INSTALL_DIR` to an absolute directory to choose another location,
or `QUICK_CAPTURE_NO_OPEN=1` to skip launching after installation.
The app does not automatically start at login.

To inspect the installer before running it:

```sh
curl -fsSLo install.sh https://raw.githubusercontent.com/kaanakdeniz/obsidian-quick-capture/main/install.sh
less install.sh
sh install.sh
```

The installer verifies the GitHub build-provenance attestation against this
repository’s release workflow, then the checksum and app signature. It may
require `gh auth login`. It does not remove quarantine attributes or disable
macOS security checks. Releases are ad-hoc signed, not notarized by Apple.
Only open a trusted copy and follow your organization’s software policies.

## Inbox and shortcut

First launch opens **Choose your inbox**. Select an existing folder and click
**Start capturing**. No default vault or notes folder is assumed. The selected
folder is the inbox itself, not a parent to which `00 - INBOX` is appended.
Later, open **Settings…**, choose a folder or record a shortcut, and click
**Apply**. Settings persist between launches.

The shortcut recorder needs a regular key with Control, Option, or Command.
Command without another modifier and special editing keys are not accepted.
A conflicting or invalid shortcut leaves the previous shortcut and settings
unchanged. If another app owns the shortcut, an error is shown; Capture from
the menu bar remains available.

The folder must remain accessible and is not recreated if it disappears.
Choosing a folder retains a security-scoped bookmark for later access. If that
permission becomes stale or access is denied, choose the inbox again and apply
it. macOS may also require file access under Privacy & Security.
The app never silently switches to another destination.

## Editing

The editor uses plain Markdown. The grouped toolbar inserts bold, italic,
H2 or other heading levels, bulleted and numbered lists, checklists, quotes,
inline code, fenced code blocks, and links.

Select text to format it; line controls apply to all selected lines. With no
selection, markers are inserted at the caret. For a selected link label, the
`url` placeholder is selected.

The usual Command shortcuts work for select all, copy, cut, paste, undo, and
redo (Command-Shift-Z). **Command-Return** saves.

Formatting shortcuts work while the capture editor has focus:

| Action | Shortcut |
|---|---|
| Bold | Command-B |
| Italic | Command-I |
| Link | Command-K |
| Heading 1 through 6 | Command-Option-1 through 6 |
| Numbered list | Command-Shift-7 |
| Bulleted list | Command-Shift-8 |
| Checklist | Command-Shift-9 |
| Quote | Command-Shift-B |
| Inline code | Command-E |
| Code block | Command-Shift-E |

These insert the same Markdown as the toolbar, with undo and redo support.
Hover over a formatting button to see its shortcut.

Select text and paste an HTTP or HTTPS URL with **Command-V** to make a
Markdown link, such as `[the guide](https://example.com)`. With no selection,
an invalid URL, or a selection spanning multiple lines, paste works as usual.

Use **Add images** to attach image files, or **Command-V** when the clipboard
contains an image. Images are copied beside the note and embedded after its
text. Remove an image from the attachment list before saving to leave it out.
Text paste works as usual.

## Files and unsaved drafts

Inside your inbox, each local day gets a `YYYY-MM-DD` folder. Filenames follow
the highest existing numbered Markdown file for that day: `001.md`, `002.md`,
and so on. Each note starts with `HH:mm`, a blank line, then the original text.
The time and day use the same moment. Existing files are never overwritten.
The inbox and day folders must be directories, not symbolic links.

After saving, the window closes and its previous success message is cleared
when reopened. Errors and unsaved drafts remain visible. Closing the window
keeps a draft while the app runs; quitting with text or images asks before
discarding them.

If saving fails, the draft and attachments remain. A failure after file
creation may leave a partial numbered file. Check the destination before
retrying. A successful local write does not confirm cloud synchronization.

## Update checks

Quick Capture checks the public GitHub releases API at launch if it has not
checked in the past 24 hours, then checks again every 24 hours while it stays
open. It does not run while the app is quit. You can check manually from the
menu bar or Settings. Notes, images, and inbox paths are not sent, and the
check needs no GitHub token.

Settings shows whether an update is available. Save any draft or attached image
before choosing **Install Update**. Quick Capture opens Terminal, quits, and
runs the same verified installer used for manual updates. The installer checks
release provenance, checksum, app signature, and version, then replaces and
relaunches the app. It requires the GitHub CLI. Updates are not downloaded or
installed without clicking the button. After confirmation, Terminal shows the
download, verification, installation, and relaunch stages. If verification or
installation fails, it reports the error and keeps the existing app.
