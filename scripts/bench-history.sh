#!/usr/bin/env bash
# Run every .bcyr benchmark in the repo (`cyrius bench`) and append what it prints to a
# history file, under a line with the UTC date and the VERSION.
#
# Usage: ./scripts/bench-history.sh [history-file]    # default: bench-history.txt at the root
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HISTORY_FILE="$(realpath -m "${1:-$ROOT/bench-history.txt}")"
OUTPUT="$(mktemp)"
trap 'rm -f "$OUTPUT"' EXIT

# A failed run stops here, and leaves the history as it was.
cd "$ROOT"
cyrius bench 2>&1 | tee "$OUTPUT"

{
    echo "=== $(date -u +%Y-%m-%dT%H:%M:%SZ) dhvani $(cat VERSION) ==="
    cat "$OUTPUT"
    echo
} >> "$HISTORY_FILE"
echo "Appended to $HISTORY_FILE"
