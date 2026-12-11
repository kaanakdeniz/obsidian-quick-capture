#!/bin/sh
set -eu

REPO=kaanakdeniz/obsidian-quick-capture
ARCHIVE=Quick-Capture-macOS.zip
APP="Quick Capture.app"

say() { printf '==> %s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

cleanup() {
    result=$?
    trap - EXIT
    if [ -d "$work/previous.app" ] && [ ! -e "$dest/$APP" ]; then
        if ! mv "$work/previous.app" "$dest/$APP"; then
            printf 'Error: Restore the previous app from %s/previous.app.\n' "$work" >&2
            exit 1
        fi
    fi
    rm -rf "${work:?}"
    exit "$result"
}

main() {
    [ "$(uname -s)" = Darwin ] || fail "Quick Capture runs on macOS only."
    major=$(sw_vers -productVersion | cut -d . -f 1)
    [ "$major" -ge 13 ] || fail "Quick Capture requires macOS 13 or later."
    command -v gh >/dev/null 2>&1 ||
        fail "Install the GitHub CLI first: brew install gh"

    dest=${QUICK_CAPTURE_INSTALL_DIR:-"$HOME/Applications"}
    case "$dest" in
        /*) ;;
        *) fail "QUICK_CAPTURE_INSTALL_DIR must be an absolute path." ;;
    esac
    [ ! -L "$dest/$APP" ] || fail "The existing app is a symbolic link. Move it manually before installing."
    [ ! -e "$dest/$APP" ] || [ -d "$dest/$APP" ] ||
        fail "The installation path exists but is not an app folder."
    if pgrep -f '/Quick Capture[.]app/Contents/MacOS/QuickCapture([[:space:]]|$)' >/dev/null; then
        fail "Quit Quick Capture from its menu bar before installing. Unsaved drafts must be saved first."
    elif [ "$?" -ne 1 ]; then
        fail "Could not check whether Quick Capture is running."
    fi

    mkdir -p "$dest"
    work=$(mktemp -d "$dest/.quick-capture-install.XXXXXX")
    trap cleanup EXIT
    trap 'exit 1' HUP INT TERM

    say "Downloading the latest release"
    gh release download --repo "$REPO" --pattern "$ARCHIVE" --pattern SHA256SUMS --dir "$work" ||
        fail "Download failed. If GitHub requires authentication, run: gh auth login"

    say "Verifying release provenance"
    gh attestation verify "$work/$ARCHIVE" --repo "$REPO" \
        --signer-workflow "$REPO/.github/workflows/release.yml" >/dev/null ||
        fail "Provenance verification failed. Nothing was installed."
    (
        cd "$work"
        # Check only the expected archive, never paths supplied by the checksum file.
        expected=$(awk '$2 == "Quick-Capture-macOS.zip" { print $1 }' SHA256SUMS)
        [ "${#expected}" -eq 64 ] || fail "Invalid release checksum."
        case "$expected" in *[!0-9a-fA-F]*) fail "Invalid release checksum." ;; esac
        actual=$(shasum -a 256 "$ARCHIVE")
        [ "$expected" = "${actual%% *}" ] || fail "Checksum verification failed."
    )

    ditto -x -k "$work/$ARCHIVE" "$work/unpacked"
    app="$work/unpacked/Quick Capture/$APP"
    [ -d "$app" ] || fail "The release does not contain $APP."
    codesign --verify --deep --strict "$app" ||
        fail "App signature verification failed. Nothing was installed."
    identifier=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
    [ "$identifier" = local.kaan.obsidian-quick-capture ] || fail "Unexpected app identifier."
    [ -x "$app/Contents/MacOS/QuickCapture" ] || fail "The app executable is missing."

    # Keep the previous app until the replacement has been moved successfully.
    if [ -e "$dest/$APP" ]; then
        mv "$dest/$APP" "$work/previous.app"
    fi
    if ! mv "$app" "$dest/$APP"; then
        fail "Installation failed."
    fi
    say "Installed $dest/$APP"
    if [ "${QUICK_CAPTURE_NO_OPEN:-0}" != 1 ]; then
        open "$dest/$APP"
        say "Choose an inbox folder in Settings. Look for the pencil icon in the menu bar."
    fi
}

main "$@"
