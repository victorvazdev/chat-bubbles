#!/usr/bin/env bash
# Checks outside the game: Lua 5.1 syntax (via LuaJIT), constructs
# forbidden in 5.1 and busted tests of the pure modules.
set -euo pipefail
cd "$(dirname "$0")/../MessengerChat"

status=0
while IFS= read -r f; do
  if ! luajit -b "$f" /dev/null 2>/tmp/cb_check_err; then
    cat /tmp/cb_check_err; status=1
  fi
done < <(find . -name '*.lua' -not -path './tests/*')

# LuaJIT accepts goto and some operators that WoW's Lua 5.1 does not.
if grep -rnE '\bgoto\b|::[A-Za-z_]+::|[^:/]//[^/]|<<|>>' --include='*.lua' Core Ingest Model UI 2>/dev/null; then
  echo "construção não suportada em Lua 5.1 encontrada"; status=1
fi

export PATH="$HOME/.luarocks/bin:$PATH"
eval "$(luarocks path --local)"
busted || status=1
exit $status
