-- Ingest/Events.lua
-- OBSERVER filter: registered with ChatFrameUtil.AddMessageEventFilter on
-- every structured event (Config.EVENT_KIND), always in the LAST position
-- of the filter queue.
--
-- Why (validated on client 16001):
--   * The eventArgs that reach AddMessage carry the arguments from BEFORE the
--     third-party filters; only the formatted text reflects the filters.
--   * Running the filters again ourselves would make filters with side
--     effects (antispam that drops repeats, counters, sounds) act
--     twice, and the second call could drop the message.
--   * Being last, the observer gets the arguments already modified by
--     every other filter; if one drops the message, it is not even
--     called. It changes nothing (returns false) and only stores the arguments
--     by lineID in LineCache. The AddMessage hook matches by lineID.
--   * We do not register CHAT_MSG_* on a frame of our own.
--
-- To stay last, a hook on AddMessageEventFilter re-registers the
-- observer whenever another addon adds a filter after it.

local _, ns = ...
local Compat, Config = ns.Compat, ns.Config

local Events = {}
ns.IngestEvents = Events

local cache            -- LineCache shared with the hook
local installed = false
local moving = false   -- we are re-registering the observer

local function filterApi(name)
    return Compat.Resolve("ChatFrameUtil." .. name, "ChatFrame_" .. name)
end

-- Calls the filter API through securecall, as Blizzard recommends for
-- addon calls into shared functions.
local function callApi(fn, ...)
    if type(securecall) == "function" then return securecall(fn, ...) end
    return fn(...)
end

-- The observer itself. It must never raise: an error here would break
-- Blizzard's filter loop and the message would vanish for everyone.
local function capture(event, ...)
    local lineID = select(11, ...)
    if Compat.IsSecret(lineID) or type(lineID) ~= "number" then return end
    -- Storing secret values in a table is allowed; we read nothing here.
    cache:PutArgs(lineID, event, { n = select("#", ...), ... })
    if ns.db and ns.db.debug and ns.Debug then
        ns.Debug(("observador %s #%d"):format(event, lineID))
    end
end

local function observer(_, event, ...)
    pcall(capture, event, ...)
    return false
end
Events.observer = observer

local function isLast(event)
    local get = filterApi("GetMessageEventFilters")
    if not get then return true end   -- no way to check: trust it
    local ok, list = pcall(get, event)
    if not ok or type(list) ~= "table" then return true end
    return list[#list] == observer
end

local function moveToEnd(event)
    local add, remove = filterApi("AddMessageEventFilter"), filterApi("RemoveMessageEventFilter")
    if not add or not remove then return end
    moving = true
    callApi(remove, event, observer)
    callApi(add, event, observer)
    moving = false
end

function Events.EnsureLast(event)
    if not isLast(event) then moveToEnd(event) end
end

function Events.Install(lineCache)
    if installed then return true end
    cache = lineCache
    local add = filterApi("AddMessageEventFilter")
    if not add then
        ns.ReportError("Messenger Chat: AddMessageEventFilter não encontrado; balões usarão os argumentos sem filtro.")
        return false
    end
    installed = true
    for event in pairs(Config.EVENT_KIND) do
        callApi(add, event, observer)
    end

    -- Another addon added a filter after us? Move back to the end.
    local function onAdd(event, fn)
        if moving or fn == observer then return end
        if Compat.IsSecret(event) or type(event) ~= "string" then return end
        if Config.EVENT_KIND[event] then Events.EnsureLast(event) end
    end
    if type(_G.ChatFrameUtil) == "table" and type(_G.ChatFrameUtil.AddMessageEventFilter) == "function" then
        hooksecurefunc(_G.ChatFrameUtil, "AddMessageEventFilter", onAdd)
    end
    if type(_G.ChatFrame_AddMessageEventFilter) == "function" then
        hooksecurefunc("ChatFrame_AddMessageEventFilter", onAdd)
    end
    return true
end
