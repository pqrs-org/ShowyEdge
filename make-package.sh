#!/bin/bash

set -u # forbid undefined variables
set -e # forbid command failure

#
# Execute make command
#

cd "$(dirname "$0")"

version=$(cat version)

echo "make build"
make build

#
# Create dmg
#

bash scripts/build-dmg.sh src/build/Release/ShowyEdge.app "ShowyEdge-$version.dmg"
