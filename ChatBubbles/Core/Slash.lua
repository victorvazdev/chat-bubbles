-- Core/Slash.lua
-- Comandos /cb. Arquivo extra em relação à estrutura proposta: manter os
-- comandos fora do Init deixa o ciclo de vida curto e o roteamento isolado.

local _, ns = ...
local L = ns.L

local commands = {}

commands.native = function()
    ns.NativeChat.Toggle()
end

commands.reset = function()
    ns.MainFrame.ResetLayout()
    ns.Print(L.RESET_DONE)
end

commands.version = function()
    local build = ns.Compat.GetBuild()
    ns.Print(("v%s | build %s | Forever: %s | issecretvalue: %s"):format(
        ns.VERSION, tostring(build), tostring(ns.Compat.IsForever()),
        type(_G.issecretvalue)))
end

-- Diagnóstico da ingestão: mensagens por aba, não lidas e se o filtro
-- observador está em último na fila de CHAT_MSG_SAY.
commands.stats = function()
    local store = ns.store
    local parts = {}
    for _, tab in ipairs(ns.Config.TABS) do
        parts[#parts + 1] = ("%s=%d(%d)"):format(tab, store:Count(tab), store:Unread(tab))
    end
    ns.Print(table.concat(parts, " "))
    local get = ns.Compat.Resolve("ChatFrameUtil.GetMessageEventFilters", "ChatFrame_GetMessageEventFilters")
    local list = get and get("CHAT_MSG_SAY")
    local last = type(list) == "table" and list[#list] == ns.IngestEvents.observer
    ns.Print(("observador em último (SAY): %s | filtros em SAY: %s"):format(
        tostring(last), type(list) == "table" and #list or "?"))
end

commands.test = function()
    ns.Print(L.TEST_DONE:format(ns.TestMessages.Inject()))
end

commands.config = function()
    ns.Options.Toggle()
end
commands.options = commands.config
commands.opcoes = commands.config

commands.debug = function()
    ns.ToggleDebug()
end

local function help()
    ns.Print(L.HELP_HEADER)
    ns.Print(L.HELP_NATIVE)
    ns.Print(L.HELP_RESET)
    ns.Print(L.HELP_TEST)
    ns.Print(L.HELP_DEBUG)
    ns.Print(L.HELP_VERSION)
    ns.Print(L.HELP_STATS)
    ns.Print(L.HELP_CONFIG)
end

local key = string.upper(ns.PREFIX)
_G["SLASH_" .. key .. "1"] = "/cb"
_G["SLASH_" .. key .. "2"] = "/chatbubbles"
SlashCmdList[key] = function(msg)
    local cmd = string.lower(string.match(msg or "", "^%s*(%S*)") or "")
    local fn = commands[cmd]
    if fn then fn() else help() end
end
