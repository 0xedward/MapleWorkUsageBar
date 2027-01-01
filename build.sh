#!/bin/zsh
# Build MapleWorkUsage and install it to ~/Applications/Maple Work Usage.app.
# Build products live outside the repo in ~/Library/Developer/MapleWorkUsage.
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then restart and open the app
set -euo pipefail
here=${0:A:h}
name="MapleWorkUsage"
display="Maple Work Usage"
scratch="$HOME/Library/Developer/$name/build"
config=release
[[ " $* " == *" --debug "* ]] && config=debug

# Prefer an Apple Development identity when one exists; otherwise ad-hoc is
# sufficient for this local, non-sandboxed menu bar utility.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi
[[ -n "$identity" ]] || identity=-

build_log=$(mktemp)
build_ok=1
swift build -c "$config" --package-path "$here" --scratch-path "$scratch" > "$build_log" 2>&1 || build_ok=0
grep -E "error|warning|Build complete" "$build_log" | grep -v "^\[" || true
rm -f "$build_log"
[[ "$build_ok" == 1 ]] || { echo "build failed"; exit 1; }

bin="$scratch/$config/$name"
[[ -x "$bin" ]] || { echo "build failed: binary missing"; exit 1; }
stale=$(find "$here/Sources" "$here/Package.swift" -newer "$bin" | head -1)
if [[ -n "$stale" ]]; then
  echo "build failed: binary is older than $stale"
  exit 1
fi

app="$HOME/Applications/$display.app"
if [[ " $* " == *" --open "* ]]; then
  pkill -x "$name" 2>/dev/null || true
  sleep 0.3
fi

mkdir -p "$HOME/Applications"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
cp "$here/LICENSE" "$app/Contents/Resources/LICENSE"
sed -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
xattr -cr "$app"

codesign --force --sign "$identity" --options runtime "$app" >/dev/null 2>&1
codesign --verify --strict "$app"
echo "installed $app (signed: ${identity})"

if [[ " $* " == *" --open "* ]]; then
  open "$app"
  echo "opened $app"
fi
