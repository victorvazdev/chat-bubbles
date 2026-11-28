#!/usr/bin/env bash
# Gera o pacote (tools/package.sh) e instala no jogo: apaga a pasta antiga
# do addon em Interface/AddOns e extrai o zip novo no lugar.
# Depois é só /reload no jogo. Se o .toc mudou (arquivo novo), feche e
# abra o jogo: o .toc só é lido quando o cliente abre.
#
# A pasta AddOns vem de CB_ADDONS_DIR ou do arquivo tools/.addons-dir
# (uma linha, fora do git), por exemplo:
#   .../World of Warcraft/_forever_/Interface/AddOns
set -euo pipefail
cd "$(dirname "$0")/.."

ADDON="ChatBubbles"
DIR="${CB_ADDONS_DIR:-}"
if [ -z "$DIR" ] && [ -f tools/.addons-dir ]; then
  DIR="$(head -n 1 tools/.addons-dir | tr -d '\r')"
fi
if [ -z "$DIR" ]; then
  echo "Defina CB_ADDONS_DIR ou crie tools/.addons-dir com a pasta Interface/AddOns do jogo." >&2
  exit 1
fi
if [ ! -d "$DIR" ] || [ "$(basename "$DIR")" != "AddOns" ]; then
  echo "Pasta AddOns não encontrada: $DIR" >&2
  exit 1
fi

ZIP="$(tools/package.sh)"
# O zip precisa ter só a pasta do addon na raiz.
if unzip -Z1 "$ZIP" | grep -qv "^$ADDON/"; then
  echo "O pacote $ZIP tem arquivos fora de $ADDON/." >&2
  exit 1
fi

rm -rf "${DIR:?}/$ADDON"
unzip -q "$ZIP" -d "$DIR"
echo "$ZIP instalado em $DIR/$ADDON"
