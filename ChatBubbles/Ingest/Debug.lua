-- Ingest/Debug.lua
-- /cb debug: registra na aba Log o que a ingestão recebeu e decidiu (janela,
-- evento, lineID, tipo, aba, de onde vieram os argumentos, descartes).
--
-- As linhas de debug entram DIRETO no store, sem passar pelo AddMessage do
-- chat: se passassem, cada linha de debug geraria outra linha de debug.
-- Não contam como não lidas.

local _, ns = ...
local L = ns.L

function ns.Debug(text)
    if not (ns.db and ns.db.debug and ns.store) then return end
    local msg = ns.Message.FromPlain("|cff7f7f7f[debug]|r " .. text, 0.6, 0.6, 0.6, nil, time())
    msg.noUnread = true
    msg.debug = true
    ns.store:Add(msg)
end

function ns.ToggleDebug()
    ns.db.debug = not ns.db.debug
    ns.Print(ns.db.debug and L.DEBUG_ON or L.DEBUG_OFF)
end
