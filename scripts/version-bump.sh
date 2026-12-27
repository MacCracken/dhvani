#!/usr/bin/env bash
# Write a new version to VERSION, the only place that holds it: cyrius.cyml reads it
# through ${file:VERSION}.
set -euo pipefail

if [ $# -ne 1 ]; then
    echo "Usage: $0 <MAJOR.MINOR.PATCH>" >&2
    exit 1
fi

NEW_VERSION="$1"
if ! [[ "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "ERROR: '$NEW_VERSION' is not MAJOR.MINOR.PATCH; VERSION is unchanged" >&2
    exit 1
fi

VERSION_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/VERSION"
echo "$NEW_VERSION" > "$VERSION_FILE"

if [ "$(cat "$VERSION_FILE")" != "$NEW_VERSION" ]; then
    echo "ERROR: VERSION does not read back as $NEW_VERSION" >&2
    exit 1
fi
echo "VERSION is now $NEW_VERSION"
