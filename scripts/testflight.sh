#!/usr/bin/env bash
# Builds needle for iPhone, iPad and Apple TV and uploads it to TestFlight.
#
#   scripts/testflight.sh dev            a build for the developer, from this commit
#   scripts/testflight.sh release v1.2.3 a release, which the group "Distribution" gets
#   scripts/testflight.sh build          only the archives, nothing is uploaded
#   scripts/testflight.sh sign           whether the key may sign, nothing is uploaded
#
# "dev" never touches a group: App Store Connect gives new builds to groups with
# automatic distribution by itself. "Distribution" has that turned off, and only
# "release" adds a build to it. release.yml does that for every GitHub release.
#
# On a Mac where Xcode is signed in nothing else is needed for "dev". "release"
# needs an App Store Connect API key with the role Admin:
#
#   ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

mode="${1:-}"
case "$mode" in
  dev | build) ;;
  sign) : "${ASC_KEY_PATH:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" ;;
  release) [ $# -eq 2 ] || { sed -n '2,9s/^# \{0,1\}//p' "$0"; exit 1; } ;;
  *) sed -n '2,9s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
team=KY9PJFKQ58
version="$(sed -n 's/^MARKETING_VERSION *= *\([0-9.]*\).*/\1/p' App/Version.xcconfig)"
[ -n "$version" ] || { echo "No version in App/Version.xcconfig" >&2; exit 1; }
if [ "$mode" = release ]; then
  [ "${2#v}" = "$version" ] || { echo "This commit is $version, not $2" >&2; exit 1; }
  : "${ASC_KEY_PATH:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"
  # Better now than after half an hour of building.
  scripts/testflight-group.py check
fi
# Each commit has a higher number than the one before, whoever builds it.
build="$(git rev-list --count HEAD)"
[ -z "$(git status --porcelain)" ] || [ "$mode" = build ] || [ "$mode" = sign ] || { echo "There are changes that aren't committed" >&2; exit 1; }

out="$PWD/dist/testflight"
# To try a key, any archive will do.
[ "$mode" = sign ] && [ -d "$out/ios.xcarchive" ] || rm -rf "$out"
mkdir -p "$out"
auth=()
if [ -n "${ASC_KEY_PATH:-}" ]; then
  auth=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

# Archived without a signature, so that no machine needs a certificate of its
# own: Apple signs during the export. The entitlements have to be in there before.
archive() { # name, scheme, platform
  local app="$out/$1.xcarchive/Products/Applications/needle.app" log="$out/$1.log" bundle
  xcodebuild archive -project App/needle.xcodeproj -scheme "$2" -destination "generic/platform=$3" \
    -archivePath "$out/$1.xcarchive" -derivedDataPath "DerivedData/testflight-$1" \
    CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$build" > "$log" 2>&1 \
    || { grep -E "error:" "$log" | sort -u | head -20 >&2; return 1; }
  for bundle in "$app"/PlugIns/*.appex "$app"; do
    codesign --force --sign - --entitlements App/Support/needle-ios.entitlements "$bundle" 2>> "$log"
  done
  echo "Built $1 $version ($build)"
}
upload() { # name
  local log="$out/$1-upload.log"
  xcodebuild -exportArchive -archivePath "$out/$1.xcarchive" -exportPath "$out/$1" \
    -exportOptionsPlist "$out/export.plist" -allowProvisioningUpdates ${auth[@]+"${auth[@]}"} > "$log" 2>&1 || {
    # A job that's run again after the upload only has the rest left to do.
    if grep -qiE "already been (used|uploaded)|redundant binary" "$log"; then echo "$1 $version ($build) is there already"; return; fi
    grep -E "error:" "$log" | sort -u | head -20 >&2
    return 1
  }
  grep -q "Upload succeeded" "$log" || { echo "Apple didn't confirm the upload of $1" >&2; return 1; }
  echo "Uploaded $1 $version ($build)"
}

[ -d "$out/ios.xcarchive" ] || archive ios needle iOS
[ "$mode" = sign ] || archive tv needleTV tvOS
[ "$mode" != build ] || exit 0

where="upload"
[ "$mode" != sign ] || where="export"
plutil -create xml1 "$out/export.plist"
for pair in method=app-store-connect destination=$where teamID=$team signingStyle=automatic; do
  plutil -insert "${pair%%=*}" -string "${pair#*=}" "$out/export.plist"
done
# Otherwise Xcode may choose another number than the one that's looked for below.
plutil -insert manageAppVersionAndBuildNumber -bool false "$out/export.plist"
if [ "$mode" = sign ]; then
  # The same step as in a release, except that the result stays here. The role of
  # a key can't be asked for, so this is the only way to know.
  rm -rf "$out/signed"
  if ! xcodebuild -exportArchive -archivePath "$out/ios.xcarchive" -exportPath "$out/signed" \
    -exportOptionsPlist "$out/export.plist" -allowProvisioningUpdates "${auth[@]}" > "$out/sign.log" 2>&1; then
    grep -E "error:" "$out/sign.log" | sort -u | head -5 >&2
    ! grep -q "Cloud signing permission" "$out/sign.log" || echo 'The key may not sign. It needs the access "Admin", and a key keeps the access it was made with: make a new one' >&2
    exit 1
  fi
  rm -rf "$out/signed"
  echo "The key may sign for TestFlight"
  exit 0
fi
upload ios
upload tv

[ "$mode" != release ] || scripts/testflight-group.py add "$version" "$build"
