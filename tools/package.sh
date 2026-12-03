#!/usr/bin/env bash
# Builds dist/MessengerChat-<version>.zip, ready to extract into the game's
# _forever_ or _retail_ Interface/AddOns folder (one package for both). Tests and development files
# stay out of the package.
set -euo pipefail
cd "$(dirname "$0")/.."

ADDON="MessengerChat"
TOC="$ADDON/$ADDON.toc"
VERSION="$(sed -n 's/^## Version: *//p' "$TOC" | tr -d '\r')"
OUT="dist/$ADDON-$VERSION.zip"

mkdir -p dist
rm -f "$OUT"
zip -qr "$OUT" "$ADDON" -x "*.DS_Store" "$ADDON/tests/*" "$ADDON/.busted"
echo "$OUT"
