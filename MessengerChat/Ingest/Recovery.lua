-- Ingest/Recovery.lua
-- Recovers messages that arrived with secret values (combat, instance,
-- boss encounter). During the restriction they show as they came (dashed
-- bubble); afterwards, C_ChatInfo.GetChatLineText / GetChatLineSenderName /
-- GetChatLineSenderGUID return the readable values by lineID, and the
-- message becomes a regular bubble. Idea from WhisperMessenger (MIT), which does
-- the same for whispers (LockdownReplay).
--
-- The queue is bounded. Nothing is tried in combat. While the API still
-- returns secret values (restriction active, e.g. inside an instance),
-- the attempt does not count; only empty answers count (a line the game has
-- already forgotten), up to MAX_TRIES.
-- The core (New/Track/Tick) is pure Lua; the clock (C_Timer) comes from the game.

local _, ns = ...
local Compat, Message = ns.Compat, ns.Message

local Recovery = {}
Recovery.__index = Recovery
ns.Recovery = Recovery

Recovery.CAP = 200          -- messages waiting for recovery
Recovery.MAX_TRIES = 40     -- attempts out of combat (1 per second)
Recovery.TICK = 1

-- api: table with GetChatLineText/SenderName/SenderGUID (C_ChatInfo).
function Recovery.New(api, ctx)
    return setmetatable({ api = api, ctx = ctx or {}, queue = {} }, Recovery)
end

function Recovery:Track(msg)
    if not msg.secret or not msg.lineID then return false end
    if #self.queue >= Recovery.CAP then return false end
    self.queue[#self.queue + 1] = { msg = msg, tries = 0 }
    return true
end

function Recovery:Pending()
    return #self.queue
end

local function call(fn, lineID)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, lineID)
    if ok then return value end
    return nil
end

function Recovery:TryOne(msg)
    local api = self.api
    local text = call(api.GetChatLineText, msg.lineID)
    local sender = call(api.GetChatLineSenderName, msg.lineID)
    local guid = call(api.GetChatLineSenderGUID, msg.lineID)
    if Message.Upgrade(msg, text, sender, guid, self.ctx) then return true, false end
    local restricted = Compat.IsSecret(text) or Compat.IsSecret(sender)
    return false, restricted
end

-- One round. Returns how many messages were recovered and the list of them.
function Recovery:Tick(inCombat)
    if inCombat or #self.queue == 0 then return 0, {} end
    local keep, upgraded, list = {}, 0, {}
    for _, entry in ipairs(self.queue) do
        if not entry.msg.secret then
            -- already resolved another way
        else
            local ok, restricted = self:TryOne(entry.msg)
            if ok then
                upgraded = upgraded + 1
                list[#list + 1] = entry.msg
            else
                if not restricted then entry.tries = entry.tries + 1 end
                if entry.tries < Recovery.MAX_TRIES then keep[#keep + 1] = entry end
            end
        end
    end
    self.queue = keep
    return upgraded, list
end

------------------------------------------------------------------------
-- In game
------------------------------------------------------------------------
if ns.On then
    local recovery, ticker

    local function stop()
        if ticker then ticker:Cancel() end
        ticker = nil
    end

    local function tick()
        local n, list = recovery:Tick(Compat.InCombat())
        if n > 0 then
            if ns.Debug then ns.Debug(("recuperadas %d mensagens protegidas"):format(n)) end
            -- Now that the sender is known, the message enters the created
            -- filters (and opens its whisper conversation tab).
            for _, msg in ipairs(list) do
                if ns.store then ns.store:Reindex(msg) end
                ns.Fire("MESSAGE_RECOVERED", msg)
            end
            ns.Fire("MESSAGES_UPDATED")
        end
        if recovery:Pending() == 0 then stop() end
    end

    ns.On("ENABLE", function()
        local api = _G.C_ChatInfo
        if type(api) ~= "table" or type(api.GetChatLineText) ~= "function" then return end
        local bnID = _G.BNet_GetBNetIDAccount
        recovery = Recovery.New(api, {
            playerGUID = Compat.Readable(UnitGUID("player"), nil),
            playerName = Compat.Readable(UnitName("player"), nil),
            bnIDFor = type(bnID) == "function" and bnID or nil,
        })
        ns.recovery = recovery
    end)

    ns.On("MESSAGE_ADDED", function(msg)
        if recovery and recovery:Track(msg) and not ticker and C_Timer and C_Timer.NewTicker then
            ticker = C_Timer.NewTicker(Recovery.TICK, tick)
        end
    end)
end
