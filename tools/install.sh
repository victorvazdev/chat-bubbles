#!/usr/bin/env bash
# Builds the package (tools/package.sh) and installs it in the game: deletes the old
# addon folder in each Interface/AddOns and extracts the new zip in its place.
# Then just /reload in game. If the .toc changed (new file), close and
# reopen the game: the .toc is only read when the client starts.
#
# The AddOns folders (one per client: Forever, Retail) come from CB_ADDONS_DIR
# (several separated by ":") or from the tools/.addons-dir file (one per line,
# outside git), for example:
#   .../World of Warcraft/_forever_/Interface/AddOns
#   .../World of Warcraft/_retail_/Interface/AddOns
# A folder that does not exist (client not installed, drive unplugged) is skipped.
set -euo pipefail
cd "$(dirname "$0")/.."

ADDON="MessengerChat"
DIRS=()
if [ -n "${CB_ADDONS_DIR:-}" ]; then
  IFS=':' read -r -a DIRS <<< "$CB_ADDONS_DIR"
elif [ -f tools/.addons-dir ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    line="$(printf '%s' "$line" | tr -d '\r')"
    [ -n "$line" ] && [ "${line:0:1}" != "#" ] && DIRS+=("$line")
  done < tools/.addons-dir
fi
if [ "${#DIRS[@]}" -eq 0 ]; then
  echo "Defina CB_ADDONS_DIR ou crie tools/.addons-dir com as pastas Interface/AddOns do jogo." >&2
  exit 1
fi

ZIP="$(tools/package.sh)"
# The zip must have only the addon folder at its root.
if unzip -Z1 "$ZIP" | grep -qv "^$ADDON/"; then
  echo "O pacote $ZIP tem arquivos fora de $ADDON/." >&2
  exit 1
fi

installed=0
for DIR in "${DIRS[@]}"; do
  if [ ! -d "$DIR" ] || [ "$(basename "$DIR")" != "AddOns" ]; then
    echo "Pasta AddOns não encontrada, pulando: $DIR" >&2
    continue
  fi
  rm -rf "${DIR:?}/$ADDON"
  unzip -q "$ZIP" -d "$DIR"
  echo "$ZIP instalado em $DIR/$ADDON"
  installed=$((installed + 1))
done
if [ "$installed" -eq 0 ]; then
  echo "Nenhuma pasta AddOns encontrada." >&2
  exit 1
fi
