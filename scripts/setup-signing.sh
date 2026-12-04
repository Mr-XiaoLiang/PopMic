#!/bin/zsh
# Creates and installs a self-signed code signing certificate for PopMic.
# Run this once, in your own terminal (it needs Keychain access).
#
# Afterwards `scripts/package.sh` signs with "PopMic Self Signed" so that
# rebuilding does not invalidate the TCC permissions (Input Monitoring,
# Accessibility, Bluetooth).
set -euo pipefail

DIR="$HOME/.popmic-signing"
IDENTITY="PopMic Self Signed"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

mkdir -p "$DIR"
cd "$DIR"

if [[ ! -f popmic.p12 ]]; then
    echo "Generating self-signed certificate…"
    openssl req -x509 -newkey rsa:2048 \
        -keyout popmic.key -out popmic.crt -days 3650 -nodes \
        -subj "/CN=$IDENTITY" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=critical,codeSigning"
    openssl pkcs12 -export -out popmic.p12 \
        -inkey popmic.key -in popmic.crt -passout pass:popmic
fi

echo "Importing into login Keychain…"
security import "$DIR/popmic.p12" \
    -k "$KEYCHAIN" -P popmic \
    -T /usr/bin/codesign

# Let codesign use the key without prompting on every build.
# If your login keychain has a password, replace "" with it.
security set-key-partition-list -S apple-tool:,apple:,codesign: \
    -s -k "" "$KEYCHAIN" >/dev/null 2>&1 || \
    echo "Note: could not set key partition list; codesign may ask for Keychain access once."

echo
echo "Certificate in Keychain:"
# Self-signed certs do not appear in `find-identity -v` (valid only), so look
# the certificate up by name instead.
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    security find-certificate -c "$IDENTITY" -Z 2>/dev/null | head -4
else
    echo "ERROR: certificate not found. Import failed." >&2
    exit 1
fi

echo
echo "Done. Rebuild with ./scripts/package.sh"
echo
echo "Optional: trust the certificate so Gatekeeper stops warning on launch:"
echo "  sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain \"$DIR/popmic.crt\""
