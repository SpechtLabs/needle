#!/usr/bin/env bash
# Builds needle.app for Apple silicon and Intel and puts it into a disk image.
#
#   scripts/package.sh [version]        writes dist/needle-<version>.dmg
#
# Without a Developer ID the app is signed for nobody ("ad hoc"), and macOS asks
# people to allow it in System Settings. For a disk image that opens without a
# question, set:
#
#   SIGN_IDENTITY    "Developer ID Application: Name (TEAMID)", from the keychain
#   SIGN_TEAM        only if the identity's name doesn't end with the team
#   NOTARY_KEY_PATH  App Store Connect API key, a .p8 file
#   NOTARY_KEY_ID, NOTARY_ISSUER_ID
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

version="${1:-0.0.0}"
version="${version#v}"
identity="${SIGN_IDENTITY:--}"
app="dist/stage/needle.app"
widgets="$app/Contents/PlugIns/NeedleWidgets.appex"
dmg="dist/needle-$version.dmg"
group="de.specht-labs.needle.shared"

step() { printf '==> %s\n' "$*"; }

work="$(mktemp -d)"
mount=""
clean() {
  if [ -n "$mount" ]; then hdiutil detach -quiet "$mount" || true; fi
  rm -rf "$work"
}
trap clean EXIT

step "Building needle $version"
xcodebuild -project App/needle.xcodeproj -scheme needle -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath DerivedData/release -quiet build \
  ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- \
  MARKETING_VERSION="${version%%-*}" CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)"

rm -rf dist/stage "$dmg" "$dmg.sha256"
mkdir -p dist/stage
ditto DerivedData/release/Build/Products/Release/needle.app "$app"

cp App/Support/needle.entitlements "$work/app.entitlements"
cp App/Support/Widgets-mac.entitlements "$work/widgets.entitlements"
sign=(codesign --force --options runtime --sign "$identity")
if [ "$identity" != "-" ]; then
  sign+=(--timestamp)
  # The app and its widgets share a folder. Without the team in front of its name
  # macOS asks whether needle may read other apps' data.
  team="${SIGN_TEAM:-$(sed -n 's/.*(\([A-Z0-9]\{10\}\))$/\1/p' <<<"$identity")}"
  [ -n "$team" ] || { echo "No team in \"$identity\"" >&2; exit 1; }
  group="$team.$group"
  for f in "$work"/*.entitlements; do
    plutil -replace 'com\.apple\.security\.application-groups' -json "[\"$group\"]" "$f"
  done
  for b in "$app" "$widgets"; do plutil -replace SharedGroup -string "$group" "$b/Contents/Info.plist"; done
fi

step "Signing"
# From the inside out: the app's signature covers the widgets.
"${sign[@]}" --entitlements "$work/widgets.entitlements" "$widgets"
"${sign[@]}" --entitlements "$work/app.entitlements" "$app"
codesign --verify --deep --strict --verbose=1 "$app"

step "Making $dmg"
ln -s /Applications dist/stage/Applications
hdiutil create -quiet -volname "needle $version" -srcfolder dist/stage -fs APFS -format ULFO "$dmg"
if [ "$identity" != "-" ]; then codesign --sign "$identity" --timestamp "$dmg"; fi

if [ -n "${NOTARY_KEY_PATH:-}" ]; then
  step "Notarizing"
  xcrun notarytool submit "$dmg" --wait --timeout 30m \
    --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID"
  xcrun stapler staple "$dmg"
  spctl --assess --type open --context context:primary-signature --verbose "$dmg"
fi

step "Checking the disk image"
mkdir "$work/image"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/image" "$dmg"
mount="$work/image"
codesign --verify --deep --strict "$mount/needle.app"
[ "$(plutil -extract CFBundleShortVersionString raw "$mount/needle.app/Contents/Info.plist")" = "${version%%-*}" ]
[ "$(readlink "$mount/Applications")" = /Applications ]
for b in needle.app/Contents/MacOS/needle needle.app/Contents/PlugIns/NeedleWidgets.appex/Contents/MacOS/NeedleWidgets; do
  archs="$(lipo -archs "$mount/$b")"
  [[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
done
# The debugger's door must not be open in a release.
entitlements="$(codesign -d --entitlements - --xml "$mount/needle.app" 2>/dev/null)"
if grep -q get-task-allow <<<"$entitlements"; then
  echo "The app still allows a debugger" >&2
  exit 1
fi
grep -q "$group" <<<"$entitlements"

(cd dist && shasum -a 256 "needle-$version.dmg" | tee "needle-$version.dmg.sha256")
