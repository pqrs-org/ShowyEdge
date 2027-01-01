#!/bin/bash

set -euo pipefail

if [[ $# -ne 2 || ! -d "$1" ]]; then
    echo "Usage: bash scripts/build-dmg.sh <ShowyEdge.app> <output.dmg>" >&2
    exit 1
fi

assets_dir="$(cd "$(dirname "$0")/../files/dmg" && pwd)"
output_dir="$(cd "$(dirname "$2")" && pwd)"
work_dir="$(mktemp -d "$output_dir/.dmg.XXXXXX")"
template="$assets_dir/layout-template.udif"
mount_point="$work_dir/mount"
writable_dmg="$work_dir/writable.dmg"
finished_dmg="$work_dir/ShowyEdge.dmg"
mounted=false
modern_diskutil=false

detach() {
    if [[ "$modern_diskutil" == true ]]; then
        /usr/sbin/diskutil eject "$mount_point" >/dev/null
    else
        /usr/bin/hdiutil detach "$mount_point" >/dev/null
    fi
}

cleanup() {
    if [[ "$mounted" == true ]] && ! detach; then
        echo "Could not eject the temporary disk image at $mount_point." >&2
        return
    fi
    rm -rf "$work_dir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir "$mount_point"
app_size_kib="$(/usr/bin/du -sk "$1" | cut -f 1)"
image_size_kib=$((app_size_kib * 2 + 65536))

# Copy the image as a whole to keep Finder's background alias on the same volume.
# diskutil image is available starting in macOS 27.
macos_version="$(/usr/bin/sw_vers -productVersion)"
if [[ "${macos_version%%.*}" -ge 27 ]]; then
    modern_diskutil=true
    /usr/sbin/diskutil image create from --format RAW "$template" "$writable_dmg"
    /usr/sbin/diskutil image resize --size "${image_size_kib}KiB" "$writable_dmg"
    /usr/sbin/diskutil image attach --mountPoint "$mount_point" --nobrowse "$writable_dmg"
else
    /usr/bin/hdiutil convert "$template" -format UDRW -o "$writable_dmg"
    /usr/bin/hdiutil resize -size "${image_size_kib}k" "$writable_dmg"
    /usr/bin/hdiutil attach -mountpoint "$mount_point" -nobrowse -noautoopen "$writable_dmg"
fi
mounted=true

/usr/bin/ditto "$1" "$mount_point/ShowyEdge.app"

detach
mounted=false

if [[ "$modern_diskutil" == true ]]; then
    /usr/sbin/diskutil image create from --format ULFO "$writable_dmg" "$finished_dmg"
else
    /usr/bin/hdiutil convert "$writable_dmg" -format ULFO -o "$finished_dmg"
fi

if [[ -n "${PQRS_ORG_CODE_SIGN_IDENTITY:-}" ]]; then
    identity_name=$(bash "$(dirname "$0")/get-codesign-identity.sh" --name)
    if [[ -z "$identity_name" ]]; then
        echo "The configured code signing identity is unavailable." >&2
        exit 1
    fi
    if [[ "$identity_name" == "Developer ID Application: "* ]]; then
        /usr/bin/codesign --timestamp --sign "$PQRS_ORG_CODE_SIGN_IDENTITY" "$finished_dmg"
    fi
fi

mv -f "$finished_dmg" "$2"
