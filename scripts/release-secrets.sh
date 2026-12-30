#!/usr/bin/env bash
# Sets the six secrets release.yml signs and notarizes with. Run it yourself, in
# a terminal: it asks for the certificate's password.
#
#   scripts/release-secrets.sh <certificate.p12> <AuthKey_….p8> [owner/repository]
#
# The certificate is a "Developer ID Application" with its key, exported from
# Keychain Access. The key comes from App Store Connect, Users and Access,
# Integrations; the Issuer ID stands above the list there. Apple is asked whether
# the key works before GitHub gets anything, and nothing is written to disk.
set -euo pipefail

[ $# -ge 2 ] || { sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 1; }
p12="$1" p8="$2" repo="${3:-SpechtLabs/needle}"
for f in "$p12" "$p8"; do [ -r "$f" ] || { echo "Can't read $f" >&2; exit 1; }; done
grep -q "BEGIN PRIVATE KEY" "$p8" || { echo "$p8 isn't a .p8 key" >&2; exit 1; }

# Apple puts the key's ID into the name of the file.
key_id="$(basename "$p8" .p8)"; key_id="${key_id#AuthKey_}"
[[ "$key_id" =~ ^[A-Z0-9]{10}$ ]] || read -rp "Key ID: " key_id
issuer="${NOTARY_ISSUER_ID:-}"
[ -n "$issuer" ] || read -rp "Issuer ID: " issuer
read -rsp "Password of the certificate: " P12_PASSWORD; echo
export P12_PASSWORD

# The system's own openssl reads what Keychain Access writes.
name="$(/usr/bin/openssl pkcs12 -in "$p12" -passin env:P12_PASSWORD -clcerts -nokeys 2>/dev/null \
  | /usr/bin/openssl x509 -noout -subject -nameopt multiline,utf8,-esc_msb 2>/dev/null | sed -n 's/^ *commonName *= //p')" || true
case "$name" in
  "Developer ID Application: "*) echo "Certificate: $name" ;;
  "") echo "The password doesn't fit, or $p12 doesn't hold a certificate with its key" >&2; exit 1 ;;
  *) echo "This is \"$name\". It has to be a \"Developer ID Application\"" >&2; exit 1 ;;
esac
grep -q "PRIVATE KEY" < <(/usr/bin/openssl pkcs12 -in "$p12" -passin env:P12_PASSWORD -nocerts -nodes 2>/dev/null) \
  || { echo "The private key is missing. Export the certificate together with its key" >&2; exit 1; }

echo "Asking Apple whether the key works…"
xcrun notarytool history --key "$p8" --key-id "$key_id" --issuer "$issuer" > /dev/null

base64 -i "$p12" | gh secret set DEVELOPER_ID_P12 -R "$repo"
printf '%s' "$P12_PASSWORD" | gh secret set DEVELOPER_ID_P12_PASSWORD -R "$repo"
printf '%s' "$name" | gh secret set DEVELOPER_ID_NAME -R "$repo"
gh secret set NOTARY_KEY -R "$repo" < "$p8"
printf '%s' "$key_id" | gh secret set NOTARY_KEY_ID -R "$repo"
printf '%s' "$issuer" | gh secret set NOTARY_ISSUER_ID -R "$repo"
echo "All six are set on $repo. The two files aren't needed there any more; keep them somewhere safe."
