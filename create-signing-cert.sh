#!/bin/bash
# One-time: creates a local self-signed code-signing certificate named "Doorway Local" in your login keychain.
# build.sh then signs with it automatically, so macOS stops re-asking for permissions after every rebuild.
set -euo pipefail
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
KC="$HOME/Library/Keychains/login.keychain-db"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=Doorway Local" \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" \
  -keyout "$T/k.pem" -out "$T/c.pem"
/usr/bin/openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -out "$T/c.p12" -passout pass:doorway
security import "$T/c.p12" -k "$KC" -P doorway -T /usr/bin/codesign
security add-trusted-cert -d -r trustRoot -p codeSign -k "$KC" "$T/c.pem"
security find-identity -v -p codesigning | grep "Doorway Local" && echo "Done. Run ./build.sh install"
