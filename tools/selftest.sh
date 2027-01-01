#!/bin/zsh
# Runs core checks plus one real, read-only Maple usage query. Diagnostic
# flags exist only in debug builds, so this builds and runs the debug binary.
# Prints only percentages and countdowns, never account identifiers or raw CLI output.
set -euo pipefail
here=${0:A:h}
root=${here:h}
scratch="$HOME/Library/Developer/MapleWorkUsage/build"
binary="$scratch/debug/MapleWorkUsage"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! swift build --package-path "$root" --scratch-path "$scratch" >"$log" 2>&1; then
  cat "$log"
  exit 1
fi
"$binary" --selftest
