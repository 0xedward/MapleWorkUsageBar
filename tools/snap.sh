#!/bin/zsh
# Renders deterministic sample, error, and loading popovers in light and dark
# mode from a debug build, without calling Maple Agent or reading account data.
# Diagnostic flags are compiled out of the installed release app.
set -euo pipefail
here=${0:A:h}
root=${here:h}
scratch="$HOME/Library/Developer/MapleWorkUsage/build"
binary="$scratch/debug/MapleWorkUsage"
shots="${1:-/tmp/MapleWorkUsage-shots}"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! swift build --package-path "$root" --scratch-path "$scratch" >"$log" 2>&1; then
  cat "$log"
  exit 1
fi
rm -rf "$shots"
"$binary" --snapshot "$shots"
