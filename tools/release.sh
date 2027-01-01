#!/bin/zsh
# Builds, verifies, and packages the current release into dist/.
# Requires a clean working tree. Dist artifacts are ignored by git.
set -euo pipefail
here=${0:A:h}
root=${here:h}
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$root/Info.plist.in")
app="$HOME/Applications/Maple Work Usage.app"
dist="$root/dist"
zip="$dist/MapleWorkUsage-$version.zip"

if [[ -n "$(git -C "$root" status --porcelain)" ]]; then
  echo "release refused: working tree is not clean" >&2
  exit 1
fi

echo "== tests =="
swift test --package-path "$root" --scratch-path "$HOME/Library/Developer/MapleWorkUsage/test-build"
echo "== live self-test =="
"$here/selftest.sh"
echo "== release build =="
"$root/build.sh"
codesign --verify --strict "$app"

if strings "$app/Contents/MacOS/MapleWorkUsage" | grep -qE -- '--snapshot|--selftest|SELFTEST|SNAPSHOT|GridProbes|APP_GRID'; then
  echo "release refused: diagnostic symbols found" >&2
  exit 1
fi

mkdir -p "$dist"
rm -f "$zip" "$zip.sha256"
ditto -c -k --keepParent "$app" "$zip"
(
  cd "$dist"
  shasum -a 256 "$(basename "$zip")" > "$(basename "$zip").sha256"
)

echo "artifact: $zip"
echo "checksum: $zip.sha256"
if [[ "${SIGN_IDENTITY:-}" == Developer\ ID\ Application:* ]]; then
  echo "signing: Developer ID"
else
  echo "signing: ad-hoc/local (set SIGN_IDENTITY for public distribution)"
fi
