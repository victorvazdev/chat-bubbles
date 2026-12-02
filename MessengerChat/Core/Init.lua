-- Core/Init.lua
-- Addon namespace, event dispatcher and lifecycle.
-- The only file that knows the global names (SavedVariables, frames, slash).
-- To rename the addon: change PREFIX/DB_NAME here, the folder name,
-- the .toc (## SavedVariables) and the SLASH_* in Core/Slash.lua.

local addonName, ns = ...

ns.name = addonName
ns.PREFIX = "MessengerChat"      -- prefix for global frames and SlashCmdList
ns.DB_NAME = "MessengerChatDB"   -- must match "## SavedVariables" in the .toc
ns.VERSION = "1.3.0"

-- Prefixed global name, for frames that need a name (e.g. "MessengerChatFrame").
function ns.GlobalName(suffix)
    return ns.PREFIX .. (suffix or "")
end

------------------------------------------------------------------------
-- Game event dispatcher: several modules can listen to the same event.
------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}   -- event -> list of functions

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
        -- A failing module must not take down the event's other listeners.
        local ok, err = pcall(list[i], event, ...)
        if not ok and ns.ReportError then ns.ReportError(err) end
    end
end)

------------------------------------------------------------------------
-- Internal callbacks (the addon's own events, e.g. "ENABLE", "NATIVE_TOGGLED").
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
-- The addon's own text output.
------------------------------------------------------------------------
function ns.Print(msg)
    local out = DEFAULT_CHAT_FRAME or ChatFrame1
    if out then
        out:AddMessage("|cff4fc3f7[Messenger Chat]|r " .. tostring(msg))
    end
end

-- Module errors: shown once per message, without spam.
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
-- Lifecycle
------------------------------------------------------------------------
ns.RegisterEvent("ADDON_LOADED", function(_, loaded)
    if loaded ~= addonName then return end
    -- SavedVariables are already available here.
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
    -- By now Blizzard has created ChatFrame1, the EditBox and the dock.
    ns.Fire("ENABLE")
end)
