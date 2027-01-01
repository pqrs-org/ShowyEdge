#!/bin/bash

set -euo pipefail

readonly PATH=/bin:/sbin:/usr/bin:/usr/sbin
export PATH

identity=${PQRS_ORG_CODE_SIGN_IDENTITY:-}
if [[ -n "$identity" ]] &&
    entry=$(security find-identity -p codesigning -v | grep -F ") $identity \""); then
    if [[ ${1:-} == --name ]]; then
        entry=${entry%%$'\n'*}
        name=${entry#*\"}
        printf '%s\n' "${name%\"}"
    else
        printf '%s\n' "$identity"
    fi
fi
