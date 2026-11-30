-- Ingest/AddMessageHook.lua
-- Single source of messages: hooksecurefunc on the AddMessage of each chat
-- window (except the combat log). Nothing is replaced; we run after Blizzard.
--
-- Arguments received (validated on client 16001):
--   self, text, r, g, b, chatTypeID, accessID, typeID, event, eventArgs, formatter
--   eventArgs = { n = 18, [1] text, [2] sender, ..., [11] lineID, [12] GUID, ... }
--   addon print/AddMessage calls arrive with only (self, text[, r, g, b]).
--
-- Per-line decision (Process, pure Lua and tested):
--   1. Deduplication across windows
--      - with a readable lineID: only the first window counts (LineCache:MarkSeen);
--      - no lineID and readable text: dropped if the same text came from ANOTHER
--        window less than Config.TEXT_DEDUP_WINDOW seconds ago;
--      - no lineID and secret text: accepted only from the main window.
--   2. Structured event (Config.EVENT_KIND): uses the filtered arguments
--      the observer kept for the lineID; if there are none, falls back to the
--      eventArgs (before the filters) and marks it prefiltered.
--   3. Anything else becomes a plain line, in the event's tab or in Log.
--
-- Documented edge cases:
--   * A channel/type the player removed from ALL native windows does not show
--     (Blizzard never calls AddMessage). Same as what the native chat would show.
--   * A message dropped by a third-party filter: there is no AddMessage, so it
--     does not show. The stored arguments fall out of the LineCache ring on their own.
--   * Temporary whisper window: same line (same lineID) that already came
--     through ChatFrame1; dropped by deduplication.

local _, ns = ...
local Compat, Config, Message = ns.Compat, ns.Config, ns.Message

local Hook = {}
ns.AddMessageHook = Hook

local LINE_ID = Message.ARG.LINE_ID

-- Pure Lua. clock = monotonic seconds (GetTime), now = epoch (time()).
-- Returns (record, reason, event, lineID). A nil record = line ignored;
-- the reason (for /mc debug) says why, or where the arguments came from.
function Hook.Process(cache, frameKey, isPrimary, clock, now, ctx,
                      text, r, g, b, _chatTypeID, _accessID, _typeID, event, eventArgs)
    if Compat.IsSecret(event) or type(event) ~= "string" then event = nil end
    if Compat.IsSecret(eventArgs) or type(eventArgs) ~= "table" then eventArgs = nil end

    local lineID = eventArgs and eventArgs[LINE_ID]
    if Compat.IsSecret(lineID) or type(lineID) ~= "number" then lineID = nil end

    -- 1. Deduplication
    local textSecret = Compat.IsSecret(text)
    if lineID then
        if not cache:MarkSeen(lineID) then return nil, "lineID repetido", event, lineID end
    elseif textSecret then
        if not isPrimary then return nil, "secreto fora da janela principal", event, lineID end
    elseif type(text) ~= "string" then
        return nil, "sem texto", event, lineID
    elseif cache:IsTextDuplicate(text, frameKey, clock, Config.TEXT_DEDUP_WINDOW) then
        return nil, "texto repetido de outra janela", event, lineID
    end

    -- 2. Structured
    if event and Config.IsStructured(event) then
        local args = lineID and cache:TakeArgs(lineID, event)
        local prefiltered = false
        if not args then
            args, prefiltered = eventArgs, true
        end
        if args then
            local msg = Message.FromEvent(event, args, text, r, g, b, now, ctx)
            msg.prefiltered = prefiltered
            return msg, prefiltered and "args sem filtro" or "args do observador", event, lineID
        end
    end

    -- 3. Plain line
    return Message.FromPlain(text, r, g, b, event, now, lineID), "linha simples", event, lineID
end

------------------------------------------------------------------------
-- In-game only
------------------------------------------------------------------------
local cache
local ctx = {}
local hooked = {}
local busy = false   -- reentrancy: one of our own prints during processing

local function emit(msg)
    if not msg then return end
    ns.store:Add(msg)   -- the store fires MESSAGE_ADDED (see Core/Init)
end

-- /mc debug line. Only uses already sanitized fields (nothing secret).
local function debugLine(frame, msg, reason, event, lineID)
    local name = frame.GetName and frame:GetName() or "?"
    local id = lineID and tostring(lineID) or "-"
    if not msg then
        return ("%s %s #%s descartada: %s"):format(name, event or "print", id, reason or "?")
    end
    return ("%s %s #%s -> %s/%s (%s)%s"):format(name, event or "print", id, msg.kind,
        msg.tab or "GERAL", reason or "?", msg.secret and " [secreto]" or "")
end

local function onAddMessage(frame, ...)
    if busy then return end
    busy = true
    local ok, msgOrErr, reason, event, lineID = pcall(Hook.Process, cache, frame,
        frame == DEFAULT_CHAT_FRAME, GetTime(), time(), ctx, ...)
    busy = false
    if ok then
        local ok2, err = pcall(emit, msgOrErr)
        if not ok2 then ns.ReportError(err) end
        if ns.db.debug then
            pcall(ns.Debug, debugLine(frame, msgOrErr, reason, event, lineID))
        end
    else
        ns.ReportError(msgOrErr)
    end
end

local function isCombatLog(frame)
    local check = Compat.Resolve("IsCombatLog")
    if check then
        local ok, result = pcall(check, frame)
        if ok then return result == true end
    end
    return frame == _G.ChatFrame2
end

local function hookFrame(frame)
    if not frame or hooked[frame] or type(frame.AddMessage) ~= "function" then return end
    if isCombatLog(frame) then return end
    hooked[frame] = true
    hooksecurefunc(frame, "AddMessage", onAddMessage)
end

function Hook.HookAllWindows()
    local n = tonumber(NUM_CHAT_WINDOWS) or 10
    for i = 1, n do hookFrame(_G["ChatFrame" .. i]) end
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do
            if type(name) == "string" then hookFrame(_G[name]) end
        end
    end
end

-- Lines that were already in ChatFrame1 before login finished.
function Hook.Backfill(source)
    if type(source.GetNumMessages) ~= "function" or type(source.GetMessageInfo) ~= "function" then
        return
    end
    local ok, n = pcall(source.GetNumMessages, source)
    if not ok or Compat.IsSecret(n) or type(n) ~= "number" then return end
    local now = time()
    for i = 1, n do
        local ok2, text, r, g, b = pcall(source.GetMessageInfo, source, i)
        if ok2 then emit(Message.FromPlain(text, r, g, b, nil, now, nil)) end
    end
end

function Hook.Install(lineCache)
    cache = lineCache
    ctx.playerGUID = Compat.Readable(UnitGUID("player"), nil)
    ctx.playerName = Compat.Readable(UnitName("player"), nil)
    if _G.DEFAULT_CHAT_FRAME then Hook.Backfill(_G.DEFAULT_CHAT_FRAME) end
    Hook.HookAllWindows()
    -- New windows (temporary whisper, "New Window").
    for _, fname in ipairs({ "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow" }) do
        if type(_G[fname]) == "function" then
            hooksecurefunc(fname, Hook.HookAllWindows)
        end
    end
end

-- Turns ingestion on. Order: observer first (it must be in the filter
-- queue before the first message), then the hooks.
if ns.On then
    ns.On("ENABLE", function()
        local lineCache = ns.LineCache.New(Config.LINE_CACHE_SIZE)
        ns.IngestEvents.Install(lineCache)
        Hook.Install(lineCache)
    end)
end
