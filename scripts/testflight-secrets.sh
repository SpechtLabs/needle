#!/usr/bin/env bash
# Puts the App Store Connect key into the GitHub secrets that the job "testflight"
# in release.yml needs: ASC_KEY, ASC_KEY_ID and ASC_ISSUER_ID.
#
#   scripts/testflight-secrets.sh AuthKey_XXXXXXXXXX.p8 [owner/repo]
#
# The key comes from App Store Connect, Users and Access, Integrations. It needs the
# access "Admin", because it also signs. The Issuer ID stands above the list there.
# Before GitHub gets anything, the key has to show that it can do what a release
# does: see the app and the group, and sign a build. Nothing is uploaded, and the
# key isn't copied anywhere on this Mac.
set -euo pipefail

[ $# -ge 1 ] || { sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 1; }
p8="$1" repo="${2:-SpechtLabs/needle}"
[ -r "$p8" ] || { echo "Can't read $p8" >&2; exit 1; }
grep -q "BEGIN PRIVATE KEY" "$p8" || { echo "$p8 isn't a .p8 key" >&2; exit 1; }
# Only the name of the curve is looked at, and nothing of the key is shown.
about="$(openssl pkey -in "$p8" -noout -text_pub 2> /dev/null || true)"
grep -qiE "prime256v1|P-256|256 bit" <<< "$about" || { echo "$p8 isn't the kind of key Apple makes, or it's damaged" >&2; exit 1; }

# Apple puts the key's ID into the name of the file.
key_id="$(basename "$p8" .p8)"; key_id="${key_id#AuthKey_}"
[[ "$key_id" =~ ^[A-Z0-9]{10}$ ]] || read -rp "Key ID: " key_id
issuer="${ASC_ISSUER_ID:-}"
[ -n "$issuer" ] || read -rp "Issuer ID: " issuer

echo "Asking Apple whether the key works and the group is right…"
ASC_KEY_PATH="$p8" ASC_KEY_ID="$key_id" ASC_ISSUER_ID="$issuer" "$(dirname "$0")/testflight-group.py" check
echo "Signing a build with it, which takes a few minutes the first time. Nothing is uploaded…"
ASC_KEY_PATH="$(cd "$(dirname "$p8")" && pwd)/$(basename "$p8")" ASC_KEY_ID="$key_id" ASC_ISSUER_ID="$issuer" "$(dirname "$0")/testflight.sh" sign

gh secret set ASC_KEY -R "$repo" < "$p8"
printf '%s' "$key_id" | gh secret set ASC_KEY_ID -R "$repo"
printf '%s' "$issuer" | gh secret set ASC_ISSUER_ID -R "$repo"
echo "All three are set on $repo. The file isn't needed there any more; keep it somewhere safe."
