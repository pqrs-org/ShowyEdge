#!/bin/bash

set -u # forbid undefined variables
set -e # forbid command failure

readonly PATH=/bin:/sbin:/usr/bin:/usr/sbin
export PATH

identity_name=$(bash "$(dirname "$0")/get-codesign-identity.sh" --name)

if [[ -z "$identity_name" ]]; then
    echo "Skip codesign"
    exit 0
fi

timestamp=--timestamp=none
if [[ "$identity_name" == "Developer ID Application: "* ]]; then
    timestamp=--timestamp
fi

target_path="$1"
if [[ -n "${2:-}" ]]; then
    set -- --entitlements "$2"
else
    set --
fi

exec codesign --force --options runtime "$timestamp" --sign "$PQRS_ORG_CODE_SIGN_IDENTITY" "$@" "$target_path"
