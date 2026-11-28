#!/usr/bin/env bash
# Verificações fora do jogo: sintaxe Lua 5.1 (via LuaJIT), construções
# proibidas em 5.1 e testes busted dos módulos puros.
set -euo pipefail
cd "$(dirname "$0")/../ChatBubbles"

status=0
while IFS= read -r f; do
  if ! luajit -b "$f" /dev/null 2>/tmp/cb_check_err; then
    cat /tmp/cb_check_err; status=1
  fi
done < <(find . -name '*.lua' -not -path './tests/*')

# LuaJIT aceita goto e alguns operadores que o Lua 5.1 do WoW não aceita.
if grep -rnE '\bgoto\b|::[A-Za-z_]+::|[^/]//[^/]|<<|>>' --include='*.lua' Core Ingest Model UI 2>/dev/null; then
  echo "construção não suportada em Lua 5.1 encontrada"; status=1
fi

export PATH="$HOME/.luarocks/bin:$PATH"
eval "$(luarocks path --local)"
busted || status=1
exit $status
