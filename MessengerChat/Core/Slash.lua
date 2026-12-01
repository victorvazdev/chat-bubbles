-- Core/Slash.lua
-- /mc commands. Kept out of Init so the lifecycle stays short and the
-- command routing stays isolated.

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

-- Ingestion diagnostics: messages per tab, unread counts and whether the
-- observer filter is last in the CHAT_MSG_SAY queue.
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

-- /mc test: one message at a time (to film); /mc test fast: all at once.
commands.test = function(arg)
    if arg == "fast" or arg == "rapido" then
        ns.Print(L.TEST_DONE:format(ns.TestMessages.Inject(false)))
    else
        ns.TestMessages.Inject(true)
    end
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
_G["SLASH_" .. key .. "1"] = "/mc"
_G["SLASH_" .. key .. "2"] = "/messengerchat"
SlashCmdList[key] = function(msg)
    local cmd, arg = string.match(msg or "", "^%s*(%S*)%s*(%S*)")
    local fn = commands[string.lower(cmd or "")]
    if fn then fn(string.lower(arg or "")) else help() end
end
