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
        [ "$tag" = "${EXPECTED_RELEASE_TAG:-}" ]
        cp "$INSTALLER_FIXTURE/releases/"* "$destination/"
        ;;
    "attestation verify")
        [ "${REJECT_PROVENANCE:-0}" != 1 ]
        ;;
    *) exit 1 ;;
esac
SH
cat > "$fixture/bin/pgrep" <<'SH'
#!/bin/sh
[ "${SIMULATE_RUNNING:-0}" = 1 ] || exit 1
printf '%s\n' "${SIMULATE_RUNNING_PID:-4242}"
SH
cat > "$fixture/bin/mv" <<'SH'
#!/bin/sh
if [ "${SIMULATE_REPLACE_FAILURE:-0}" = 1 ]; then
    case "$1" in */unpacked/*) exit 1 ;; esac
fi
exec /bin/mv "$@"
SH
chmod +x "$fixture/bin/gh" "$fixture/bin/pgrep" "$fixture/bin/mv"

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

export SIMULATE_REPLACE_FAILURE=1
expect_failure "Installation failed."
test -f "$app/previous-install-marker"
unset SIMULATE_REPLACE_FAILURE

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
