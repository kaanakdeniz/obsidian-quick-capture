#!/bin/sh
set -eu

REPO=kaanakdeniz/obsidian-quick-capture
ARCHIVE=Quick-Capture-macOS.zip
APP="Quick Capture.app"

say() { printf '==> %s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

validate_version() {
    case "$1" in
        ''|*[!0-9.]*) fail "Invalid release version." ;;
    esac
    printf '%s\n' "$1" |
        awk -F. 'NF == 3 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ { found = 1 } END { exit !found }' ||
        fail "Invalid release version."
}

check_running() {
    if running=$(pgrep -f '/Quick Capture[.]app/Contents/MacOS/QuickCapture([[:space:]]|$)'); then
        # The in-app updater may replace only the app process that requested it.
        if [ -z "${QUICK_CAPTURE_UPDATING_PID:-}" ] || [ "$running" != "$QUICK_CAPTURE_UPDATING_PID" ]; then
            fail "Quit Quick Capture from its menu bar before installing. Unsaved drafts must be saved first."
        fi
    elif [ "$?" -ne 1 ]; then
        fail "Could not check whether Quick Capture is running."
    fi
}

cleanup() {
    result=$?
    trap - EXIT
    if [ -n "$work" ]; then
        if [ -d "$work/previous.app" ] && [ ! -e "$dest/$APP" ]; then
            if ! mv "$work/previous.app" "$dest/$APP"; then
                printf 'Error: Restore the previous app from %s/previous.app.\n' "$work" >&2
                rmdir "$lock" || printf 'Error: Could not remove installer lock %s.\n' "$lock" >&2
                exit 1
            fi
        fi
        rm -rf "${work:?}"
    fi
    rmdir "$lock" || {
        printf 'Error: Could not remove installer lock %s.\n' "$lock" >&2
        exit 1
    }
    exit "$result"
}

main() {
    [ "$(uname -s)" = Darwin ] || fail "Quick Capture runs on macOS only."
    major=$(sw_vers -productVersion | cut -d . -f 1)
    [ "$major" -ge 13 ] || fail "Quick Capture requires macOS 13 or later."
    command -v gh >/dev/null 2>&1 ||
        fail "Install the GitHub CLI first: brew install gh"

    release_version=${QUICK_CAPTURE_RELEASE_VERSION:-}
    if [ -n "$release_version" ]; then
        validate_version "$release_version"
    fi

    dest=${QUICK_CAPTURE_INSTALL_DIR:-"$HOME/Applications"}
    case "$dest" in
        /*) ;;
        *) fail "QUICK_CAPTURE_INSTALL_DIR must be an absolute path." ;;
    esac
    [ ! -L "$dest/$APP" ] || fail "The existing app is a symbolic link. Move it manually before installing."
    [ ! -e "$dest/$APP" ] || [ -d "$dest/$APP" ] ||
        fail "The installation path exists but is not an app folder."
    check_running

    mkdir -p "$dest"
    lock="$dest/.quick-capture-install.lock"
    (umask 077; mkdir "$lock") 2>/dev/null ||
        fail "Another installer may be running. If none is running, remove the empty lock folder $lock and retry."
    work=
    trap cleanup EXIT
    trap 'exit 1' HUP INT TERM
    work=$(mktemp -d "$dest/.quick-capture-install.XXXXXX")

    if [ -z "$release_version" ]; then
        release_tag=$(gh release view --repo "$REPO" --json tagName --jq .tagName) ||
            fail "Could not find the latest release. If GitHub requires authentication, run: gh auth login"
        case "$release_tag" in
            v*) release_version=${release_tag#v} ;;
            *) fail "Invalid release version." ;;
        esac
        validate_version "$release_version"
    fi
    say "Downloading Quick Capture v$release_version"
    gh release download "v$release_version" --repo "$REPO" \
        --pattern "$ARCHIVE" --pattern SHA256SUMS --dir "$work" ||
        fail "Could not download release v$release_version."

    say "Verifying release provenance"
    gh attestation verify "$work/$ARCHIVE" --repo "$REPO" \
        --signer-workflow "$REPO/.github/workflows/release.yml" \
        --source-ref "refs/tags/v$release_version" --deny-self-hosted-runners >/dev/null ||
        fail "Provenance verification failed. Nothing was installed."
    say "Verifying archive checksum"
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
    say "Verifying app signature and version"
    codesign --verify --deep --strict "$app" ||
        fail "App signature verification failed. Nothing was installed."
    identifier=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
    [ "$identifier" = local.kaan.obsidian-quick-capture ] || fail "Unexpected app identifier."
    downloaded_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
    [ "$downloaded_version" = "$release_version" ] ||
        fail "The downloaded app version does not match v$release_version."
    [ -x "$app/Contents/MacOS/QuickCapture" ] || fail "The app executable is missing."

    # Downloads and verification can take long enough for an app to start.
    check_running
    [ ! -L "$dest/$APP" ] || fail "The existing app is a symbolic link. Move it manually before installing."
    [ ! -e "$dest/$APP" ] || [ -d "$dest/$APP" ] ||
        fail "The installation path exists but is not an app folder."

    # Keep the previous app until the replacement has been moved successfully.
    if [ -e "$dest/$APP" ]; then
        mv "$dest/$APP" "$work/previous.app"
    fi
    say "Installing Quick Capture"
    if ! mv "$app" "$dest/$APP"; then
        fail "Installation failed."
    fi
    say "Installed $dest/$APP"
    if [ "${QUICK_CAPTURE_NO_OPEN:-0}" != 1 ]; then
        say "Relaunching Quick Capture"
        open "$dest/$APP"
        say "Update complete. Your settings and inbox are unchanged."
    fi
}

main "$@"
