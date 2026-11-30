-- Ingest/LineCache.lua
-- Short-term memory used by ingestion. Pure Lua, bounded in size (rings).
--
--  * pending: ALREADY FILTERED arguments the observer filter saw, by
--    lineID. The AddMessage hook takes them out when showing the line. If a filter
--    drops the message, AddMessage never comes and the entry leaves the ring.
--  * seen: lineIDs already turned into messages. The same line goes through the
--    AddMessage of each window that shows it; only the first one counts.
--  * recentText: lines without lineID (addon prints) seen recently, to
--    drop the copy of the same line in another window.

local _, ns = ...

local LineCache = {}
LineCache.__index = LineCache
ns.LineCache = LineCache

-- Key ring: past its size, the oldest key leaves `map`.
local function newRing(size)
    return { size = size, pos = 0, keys = {} }
end

local function ringPush(ring, map, key)
    ring.pos = ring.pos % ring.size + 1
    local old = ring.keys[ring.pos]
    if old ~= nil and old ~= key then map[old] = nil end
    ring.keys[ring.pos] = key
end

function LineCache.New(size)
    size = size or 512
    return setmetatable({
        pending = {}, pendingRing = newRing(size),
        seen = {}, seenRing = newRing(size),
        recentText = {}, textRing = newRing(size),
    }, LineCache)
end

-- Stores the filtered arguments of a lineID. The same lineID may arrive
-- once per window with the event registered: overwrites without duplicating
-- in the ring.
function LineCache:PutArgs(lineID, event, args)
    if self.pending[lineID] == nil then ringPush(self.pendingRing, self.pending, lineID) end
    self.pending[lineID] = { event = event, args = args }
end

-- Takes the arguments out (only once). Checks the event for safety.
function LineCache:TakeArgs(lineID, event)
    local entry = self.pending[lineID]
    if not entry or entry.event ~= event then return nil end
    self.pending[lineID] = nil
    return entry.args
end

-- true the first time the lineID shows up; false on repeats.
function LineCache:MarkSeen(lineID)
    if self.seen[lineID] then return false end
    self.seen[lineID] = true
    ringPush(self.seenRing, self.seen, lineID)
    return true
end

-- true if the same text came from ANOTHER window at most `window` seconds ago.
-- The same window repeating the text is intentional (e.g. an addon that prints
-- twice) and is not dropped.
function LineCache:IsTextDuplicate(text, frameKey, now, window)
    local entry = self.recentText[text]
    if entry and entry.frame ~= frameKey and now - entry.time <= window then
        return true
    end
    if not entry then ringPush(self.textRing, self.recentText, text) end
    self.recentText[text] = { frame = frameKey, time = now }
    return false
end
