#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
fixture=$(mktemp -d "$PWD/.build/installer-checks.XXXXXX")
trap 'rm -rf "${fixture:?}"' EXIT
mkdir -p "$fixture/bin" "$fixture/home" "$fixture/releases"
cp .build/release-assets/* "$fixture/releases/"
export INSTALLER_FIXTURE="$fixture"
export HOME="$fixture/home"
export QUICK_CAPTURE_INSTALL_DIR="$HOME/Applications"
export QUICK_CAPTURE_NO_OPEN=1
export PATH="$fixture/bin:$PATH"

cat > "$fixture/bin/gh" <<'SH'
#!/bin/sh
set -eu
case "$1 $2" in
    "release view")
        printf '%s\n' "${LATEST_RELEASE_TAG:?}"
        ;;
    "release download")
        shift 2
        tag=
        destination=
        while [ "$#" -gt 0 ]; do
            case "$1" in
                --repo|--pattern) shift 2 ;;
                --dir) destination=$2; shift 2 ;;
                -*) printf 'unknown flag: %s\n' "$1" >&2; exit 1 ;;
                *) [ -z "$tag" ]; tag=$1; shift ;;
            esac
        done
        [ -n "$destination" ]
        [ "$tag" = "${EXPECTED_RELEASE_TAG:-$LATEST_RELEASE_TAG}" ]
        cp "$INSTALLER_FIXTURE/releases/"* "$destination/"
        if [ "${SIMULATE_LATE_RUNNING:-0}" = 1 ]; then
            touch "$INSTALLER_FIXTURE/started-during-download"
        fi
        ;;
    "attestation verify")
        [ "${REJECT_PROVENANCE:-0}" != 1 ]
        shift 3
        source_ref=
        hosted_only=0
        while [ "$#" -gt 0 ]; do
            case "$1" in
                --repo|--signer-workflow) shift 2 ;;
                --source-ref) source_ref=$2; shift 2 ;;
                --deny-self-hosted-runners) hosted_only=1; shift ;;
                *) exit 1 ;;
            esac
        done
        [ "$hosted_only" = 1 ]
        [ "$source_ref" = "refs/tags/${EXPECTED_RELEASE_TAG:-$LATEST_RELEASE_TAG}" ]
        [ "$source_ref" = "${ATTESTATION_REF:-$source_ref}" ]
        ;;
    *) exit 1 ;;
esac
SH
cat > "$fixture/bin/pgrep" <<'SH'
#!/bin/sh
[ "${SIMULATE_RUNNING:-0}" = 1 ] ||
    [ -e "$INSTALLER_FIXTURE/started-during-download" ] || exit 1
printf '%s\n' "${SIMULATE_RUNNING_PID:-4242}"
SH
cat > "$fixture/bin/mv" <<'SH'
#!/bin/sh
if [ "${SIMULATE_REPLACE_FAILURE:-0}" = 1 ]; then
    case "$1" in */unpacked/*) exit 1 ;; esac
fi
if [ "${SIMULATE_RESTORE_FAILURE:-0}" = 1 ]; then
    case "$1" in */previous.app) exit 1 ;; esac
fi
exec /bin/mv "$@"
SH
chmod +x "$fixture/bin/gh" "$fixture/bin/pgrep" "$fixture/bin/mv"
export LATEST_RELEASE_TAG="v$(/usr/libexec/PlistBuddy -c \
    'Print :CFBundleShortVersionString' ".build/Quick Capture.app/Contents/Info.plist")"

expect_failure() {
    if sh install.sh >"$fixture/output" 2>&1; then
        echo "FAIL: installation unexpectedly succeeded" >&2
        exit 1
    fi
    grep -F "$1" "$fixture/output"
}

export REJECT_PROVENANCE=1
expect_failure "Provenance verification failed"
test ! -e "$QUICK_CAPTURE_INSTALL_DIR/Quick Capture.app"
unset REJECT_PROVENANCE
sh install.sh
app="$QUICK_CAPTURE_INSTALL_DIR/Quick Capture.app"
codesign --verify --deep --strict "$app"
touch "$app/previous-install-marker"

export REJECT_PROVENANCE=1
expect_failure "Provenance verification failed"
test -f "$app/previous-install-marker"
unset REJECT_PROVENANCE

export ATTESTATION_REF=refs/heads/not-a-release
expect_failure "Provenance verification failed"
test -f "$app/previous-install-marker"
unset ATTESTATION_REF

for invalid_version in $'1.2.3\n9.9.9' $'junk\n1.2.3' '1.2.3;exit 0' '-1.2.3' '1.2.3.4'; do
    export QUICK_CAPTURE_RELEASE_VERSION="$invalid_version"
    expect_failure "Invalid release version."
    test -f "$app/previous-install-marker"
done
unset QUICK_CAPTURE_RELEASE_VERSION

printf '%064d  Quick-Capture-macOS.zip\n' 0 > "$fixture/releases/SHA256SUMS"
expect_failure "Checksum verification failed"
test -f "$app/previous-install-marker"
cp .build/release-assets/SHA256SUMS "$fixture/releases/"

export SIMULATE_RUNNING=1
expect_failure "Quit Quick Capture"
test -f "$app/previous-install-marker"
export QUICK_CAPTURE_UPDATING_PID=9999
expect_failure "Quit Quick Capture"
test -f "$app/previous-install-marker"
unset SIMULATE_RUNNING QUICK_CAPTURE_UPDATING_PID

export SIMULATE_LATE_RUNNING=1
expect_failure "Quit Quick Capture"
test -f "$app/previous-install-marker"
unset SIMULATE_LATE_RUNNING
rm "$fixture/started-during-download"

mkdir "$QUICK_CAPTURE_INSTALL_DIR/.quick-capture-install.lock"
expect_failure "Another installer may be running"
test -f "$app/previous-install-marker"
test -d "$QUICK_CAPTURE_INSTALL_DIR/.quick-capture-install.lock"
rmdir "$QUICK_CAPTURE_INSTALL_DIR/.quick-capture-install.lock"

export SIMULATE_REPLACE_FAILURE=1
expect_failure "Installation failed."
test -f "$app/previous-install-marker"
unset SIMULATE_REPLACE_FAILURE

export SIMULATE_REPLACE_FAILURE=1 SIMULATE_RESTORE_FAILURE=1
expect_failure "Restore the previous app from"
test ! -e "$app"
test ! -e "$QUICK_CAPTURE_INSTALL_DIR/.quick-capture-install.lock"
backup=$(find "$QUICK_CAPTURE_INSTALL_DIR" -name previous.app -type d -print)
test -f "$backup/previous-install-marker"
# Follow the recovery instruction inside the isolated fixture.
/bin/mv "$backup" "$app"
recovery_work=$(dirname "$backup")
rm -rf "${recovery_work:?}"
unset SIMULATE_REPLACE_FAILURE SIMULATE_RESTORE_FAILURE

published_tag=$LATEST_RELEASE_TAG
export LATEST_RELEASE_TAG=v9.9.9
expect_failure "does not match v9.9.9"
test -f "$app/previous-install-marker"
export LATEST_RELEASE_TAG="$published_tag"

export QUICK_CAPTURE_RELEASE_VERSION=9.9.9
export EXPECTED_RELEASE_TAG=v9.9.9
expect_failure "does not match v9.9.9"
test -f "$app/previous-install-marker"

export QUICK_CAPTURE_RELEASE_VERSION=$(/usr/libexec/PlistBuddy -c \
    'Print :CFBundleShortVersionString' ".build/Quick Capture.app/Contents/Info.plist")
export EXPECTED_RELEASE_TAG="v$QUICK_CAPTURE_RELEASE_VERSION"
# The in-app updater runs while the requesting app process is still open.
export SIMULATE_RUNNING=1 SIMULATE_RUNNING_PID=4242 QUICK_CAPTURE_UPDATING_PID=4242
sh install.sh
unset SIMULATE_RUNNING SIMULATE_RUNNING_PID QUICK_CAPTURE_UPDATING_PID
test ! -e "$app/previous-install-marker"
codesign --verify --deep --strict "$app"
test -z "$(find "$QUICK_CAPTURE_INSTALL_DIR" -name '.quick-capture-install.*' -print)"
unset EXPECTED_RELEASE_TAG QUICK_CAPTURE_RELEASE_VERSION
echo "Installer checks passed."
