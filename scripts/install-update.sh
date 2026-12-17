#!/bin/sh
set -eu

app=$1
process_id=$2
version=$3
command_file=$4

cleanup() {
    rm -f "$command_file"
}
trap cleanup EXIT HUP INT TERM

while kill -0 "$process_id" 2>/dev/null; do
    sleep 0.25
done

resources="$app/Contents/Resources"
QUICK_CAPTURE_INSTALL_DIR=$(dirname "$app") \
QUICK_CAPTURE_RELEASE_VERSION="$version" \
    sh "$resources/install.sh"
