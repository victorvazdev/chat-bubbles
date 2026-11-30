#!/usr/bin/env bash
# Builds the package (tools/package.sh) and installs it in the game: deletes the old
# addon folder in Interface/AddOns and extracts the new zip in its place.
# Then just /reload in game. If the .toc changed (new file), close and
# reopen the game: the .toc is only read when the client starts.
#
# The AddOns folder comes from CB_ADDONS_DIR or the tools/.addons-dir file
# (one line, outside git), for example:
#   .../World of Warcraft/_forever_/Interface/AddOns
set -euo pipefail
cd "$(dirname "$0")/.."

ADDON="MessengerChat"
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
# The zip must have only the addon folder at its root.
if unzip -Z1 "$ZIP" | grep -qv "^$ADDON/"; then
  echo "O pacote $ZIP tem arquivos fora de $ADDON/." >&2
  exit 1
fi

rm -rf "${DIR:?}/$ADDON"
unzip -q "$ZIP" -d "$DIR"
echo "$ZIP instalado em $DIR/$ADDON"
