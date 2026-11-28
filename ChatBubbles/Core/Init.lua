-- Core/Init.lua
-- Namespace do addon, despachante de eventos e ciclo de vida.
-- Único arquivo que conhece o nome das globais (SavedVariables, frames, slash).
-- Para renomear o addon: troque PREFIX/DB_NAME aqui, o nome da pasta,
-- o .toc (## SavedVariables) e os SLASH_* em Core/Slash.lua.

local addonName, ns = ...

ns.name = addonName
ns.PREFIX = "ChatBubbles"      -- prefixo de frames globais e SlashCmdList
ns.DB_NAME = "ChatBubblesDB"   -- precisa bater com "## SavedVariables" do .toc
ns.VERSION = "1.0.0"

-- Nome global prefixado, para frames que precisam de nome (ex.: "ChatBubblesFrame").
function ns.GlobalName(suffix)
    return ns.PREFIX .. (suffix or "")
end

------------------------------------------------------------------------
-- Despachante de eventos do jogo: vários módulos podem ouvir o mesmo evento.
------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}   -- evento -> lista de funções

function ns.RegisterEvent(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        eventFrame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

function ns.UnregisterEvent(event, fn)
    local list = handlers[event]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == fn then table.remove(list, i) end
    end
    if #list == 0 then
        handlers[event] = nil
        eventFrame:UnregisterEvent(event)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        -- Um módulo com erro não pode derrubar os outros ouvintes do evento.
        local ok, err = pcall(list[i], event, ...)
        if not ok and ns.ReportError then ns.ReportError(err) end
    end
end)

------------------------------------------------------------------------
-- Callbacks internos (eventos do próprio addon, ex.: "ENABLE", "NATIVE_TOGGLED").
------------------------------------------------------------------------
local callbacks = {}

function ns.On(name, fn)
    callbacks[name] = callbacks[name] or {}
    table.insert(callbacks[name], fn)
end

function ns.Fire(name, ...)
    local list = callbacks[name]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then ns.ReportError(err) end
    end
end

------------------------------------------------------------------------
-- Saída de texto do próprio addon.
------------------------------------------------------------------------
function ns.Print(msg)
    local out = DEFAULT_CHAT_FRAME or ChatFrame1
    if out then
        out:AddMessage("|cff4fc3f7[Chat Bubbles]|r " .. tostring(msg))
    end
end

-- Erros de módulos: mostra uma vez por mensagem, sem spam.
local seenErrors = {}
function ns.ReportError(err)
    err = tostring(err)
    if seenErrors[err] then return end
    seenErrors[err] = true
    if geterrorhandler then
        geterrorhandler()(err)
    else
        ns.Print("|cffff5555" .. err .. "|r")
    end
end

------------------------------------------------------------------------
-- Ciclo de vida
------------------------------------------------------------------------
ns.RegisterEvent("ADDON_LOADED", function(_, loaded)
    if loaded ~= addonName then return end
    -- SavedVariables já estão disponíveis aqui.
    local db = _G[ns.DB_NAME]
    if type(db) ~= "table" then db = {} end
    ns.Config.ApplyDefaults(db, ns.Config.defaults)
    ns.Config.Migrate(db)
    ns.Config.Sanitize(db)
    _G[ns.DB_NAME] = db
    ns.db = db
    ns.Fire("DB_READY", db)
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
    -- Nesse ponto ChatFrame1, a EditBox e o dock já foram criados pela Blizzard.
    ns.Fire("ENABLE")
end)
