#!/usr/bin/env bash
# Gera dist/ChatBubbles-<versão>.zip, pronto para extrair na pasta
# _forever_/Interface/AddOns do jogo. Testes e arquivos de desenvolvimento
# ficam fora do pacote.
set -euo pipefail
cd "$(dirname "$0")/.."

ADDON="ChatBubbles"
TOC="$ADDON/$ADDON.toc"
VERSION="$(sed -n 's/^## Version: *//p' "$TOC" | tr -d '\r')"
OUT="dist/$ADDON-$VERSION.zip"

mkdir -p dist
rm -f "$OUT"
zip -qr "$OUT" "$ADDON" -x "*.DS_Store" "$ADDON/tests/*" "$ADDON/.busted"
echo "$OUT"
