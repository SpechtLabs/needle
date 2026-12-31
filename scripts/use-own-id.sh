#!/usr/bin/env bash
# Gives the app an identifier of your own, so that Xcode can sign it with your
# account. Apple lets every identifier belong to one team only.
#
#   scripts/use-own-id.sh com.example.needle
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

id="${1:-}"
if [[ ! "$id" =~ ^[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z0-9-]+)+$ ]]; then
  echo "usage: scripts/use-own-id.sh com.example.needle" >&2
  exit 2
fi

grep -rlF "de.specht-labs.needle" App --include='*.swift' --include='*.plist' --include='*.entitlements' --include='*.pbxproj' |
  while IFS= read -r file; do
    ID="$id" perl -pi -e 's/de\.specht-labs\.needle/$ENV{ID}/g' "$file"
  done
# Our team is written down for devices, and would win over the one you choose.
perl -ni -e 'print unless /DEVELOPMENT_TEAM\[sdk=/' App/needle.xcodeproj/project.pbxproj

echo "needle is $id now. Open App/needle.xcodeproj and choose your team."
