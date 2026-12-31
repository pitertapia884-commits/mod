#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OUT="${1:-"$ROOT/dist/glitched-crown-5-seconds.zip"}"

if ! command -v zip >/dev/null 2>&1; then
    printf 'Error: zip is required. Install it with your system package manager.\n' >&2
    exit 1
fi

mkdir -p "$(dirname -- "$OUT")"
rm -f "$OUT"

(
    cd "$ROOT"
    zip -9 -q -j "$OUT" metadata.xml main.lua cycle_controller.lua
)

printf 'Created %s\n' "$OUT"
