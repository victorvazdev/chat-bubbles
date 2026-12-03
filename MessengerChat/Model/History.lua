-- Model/History.lua
-- History between sessions (optional, ON by default; MessengerChatDB
-- is stored on disk as text). On logout we keep the last
-- `persistCount` messages; on login they go back into the list before the
-- new messages, without counting as unread.
--
-- What is NOT stored:
--   * secret messages (their content cannot be read);
--   * /mc debug and /mc test lines;
--   * the |K...|k name of Battle.net whispers (a code that is only valid in
--     the session it arrived in): we store the BattleTag and the readable
--     name instead. In the next session the message comes back with the readable
--     name and, once the Battle.net friend list loads, is relinked to the friend
--     (History.Relink) so clicks and filters work again.
-- Only the fields needed for drawing are stored; not lineID (it changes
-- every session). Serialize/Restore are pure Lua.

local _, ns = ...
local Config = ns.Config

local History = {}
ns.History = History

local FIELDS = {
    "time", "event", "chatType", "kind", "tab", "text", "sender", "senderGUID",
    "target", "isSelf", "isOutgoing", "isNPC", "channelIndex", "channelName",
    "r", "g", "b", "prefiltered",
}

local BN_EVENTS = { CHAT_MSG_BN_WHISPER = true, CHAT_MSG_BN_WHISPER_INFORM = true }

local function isBattleNet(msg)
    return msg.bnSenderID ~= nil or BN_EVENTS[msg.event] == true or msg.bnTag ~= nil
end

local function keep(msg)
    if msg.secret or msg.debug or msg.test or msg.deleted then return false end
    if type(msg.text) ~= "string" then return false end
    return true
end

-- History row for a Battle.net message, or nil if there is no way
-- to know who it is (without a BattleTag it cannot be relinked later).
local function battleNetRow(msg, row, bnResolve)
    local tag, name = msg.bnTag, msg.bnName
    if not tag and bnResolve and msg.bnSenderID then tag, name = bnResolve(msg.bnSenderID) end
    if type(tag) ~= "string" or tag == "" then return nil end
    row.bnTag = tag
    row.bnName = (type(name) == "string" and name ~= "") and name or (string.match(tag, "^(.-)#") or tag)
    -- the |K...|k name is useless in the next session
    if msg.isOutgoing or msg.isSelf then row.target = row.bnName else row.sender = row.bnName end
    return row
end

-- Last `count` storable messages in the store, oldest to newest.
function History.Serialize(store, count, bnResolve)
    local picked = {}
    for i = store:Count("GERAL"), 1, -1 do
        if #picked >= count then break end
        local msg = store:Get("GERAL", i)
        if msg and keep(msg) then
            local row = {}
            for _, f in ipairs(FIELDS) do row[f] = msg[f] end
            if isBattleNet(msg) then row = battleNetRow(msg, row, bnResolve) end
            if row then picked[#picked + 1] = row end
        end
    end
    -- reverse: oldest first
    local out = {}
    for i = #picked, 1, -1 do out[#out + 1] = picked[i] end
    return out
end

-- Records back, validated (SavedVariables may have been edited).
function History.Restore(rows)
    local out = {}
    if type(rows) ~= "table" then return out end
    for _, row in ipairs(rows) do
        if type(row) == "table" and type(row.text) == "string" and type(row.time) == "number"
            and Config.KIND[row.kind] and row.kind ~= Config.KIND.SECRET then
            local msg = {}
            for _, f in ipairs(FIELDS) do msg[f] = row[f] end
            msg.secret = false
            msg.restored = true
            msg.noUnread = true
            if type(row.bnTag) == "string" then
                -- Battle.net: readable name until relinked to the friend
                msg.bnTag, msg.bnName = row.bnTag, row.bnName
                msg.noLink = true
            end
            out[#out + 1] = msg
        end
    end
    return out
end

-- Relinks restored Battle.net messages to the friend in the current session.
-- lookup(battleTag) -> bnID, kName. Returns how many were relinked.
function History.Relink(store, lookup)
    local n = 0
    for _, msg in store:Iterate("GERAL") do
        if msg.noLink and msg.bnTag then
            local id, kname = lookup(msg.bnTag)
            if id then
                msg.bnSenderID = id
                if kname then
                    if msg.isOutgoing or msg.isSelf then msg.target = kname else msg.sender = kname end
                end
                msg.noLink = nil
                n = n + 1
            end
        end
    end
    return n
end

------------------------------------------------------------------------
-- In game
------------------------------------------------------------------------
if ns.On and ns.RegisterEvent then
    -- After the store exists (MessageStore registers DB_READY earlier, by
    -- .toc order) and before the login backfill (ENABLE).
    ns.On("DB_READY", function(db)
        if not db.persistHistory then
            db.history = nil
            return
        end
        for _, msg in ipairs(History.Restore(db.history)) do ns.store:Add(msg) end
    end)

    -- BattleTag -> (bnID, |K name) of this session's friends.
    local function friendLookup()
        local map = {}
        local count = type(BNGetNumFriends) == "function" and (BNGetNumFriends()) or 0
        local get = C_BattleNet and C_BattleNet.GetFriendAccountInfo
        if type(count) ~= "number" or not get then return nil end
        for i = 1, count do
            local ok, info = pcall(get, i)
            if ok and type(info) == "table" and type(info.battleTag) == "string"
                and not ns.Compat.IsSecret(info.battleTag) then
                map[info.battleTag] = { info.bnetAccountID, info.accountName }
            end
        end
        return function(tag)
            local e = map[tag]
            if e then return e[1], e[2] end
        end
    end

    -- The Battle.net friend list arrives after login: try relinking
    -- whenever it changes, until nothing is left pending.
    local pending = true
    local function relink()
        if not pending or not ns.store then return end
        local lookup = friendLookup()
        if not lookup then return end
        local n = History.Relink(ns.store, lookup)
        if n > 0 then ns.Fire("MESSAGES_UPDATED") end
        local left = false
        for _, msg in ns.store:Iterate("GERAL") do
            if msg.noLink and msg.bnTag then left = true break end
        end
        pending = left
    end
    for _, ev in ipairs({ "PLAYER_LOGIN", "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_CONNECTED" }) do
        ns.RegisterEvent(ev, function() pcall(relink) end)
    end

    ns.RegisterEvent("PLAYER_LOGOUT", function()
        local db = ns.db
        if not db or not ns.store then return end
        if db.persistHistory then
            db.history = History.Serialize(ns.store, db.persistCount, function(bnID)
                return ns.Rows.BattleNetTag(bnID), ns.Rows.BattleNetName(bnID)
            end)
        else
            db.history = nil
        end
    end)
end
