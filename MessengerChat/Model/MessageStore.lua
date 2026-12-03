-- Model/MessageStore.lua
-- Single message list, with a per-tab index, a history limit and
-- unread counts. Pure Lua.
--
-- Messages live in items[id], with increasing ids. Removing the oldest
-- ones just advances `first` (O(1) per message, no table.remove).
-- Each tab keeps its ids in a queue with explicit head/tail (the #
-- operator is unreliable on tables with holes at the start).
-- GERAL has no index: it is the whole list.
--
-- Views (user-created filters, e.g. only the Trade channel) are
-- indexes like the tabs', but messages enter through the view's predicate,
-- not through msg.tab. A message can be in one tab and in several
-- views at the same time.

local _, ns = ...
local Config = ns.Config

local MessageStore = {}
MessageStore.__index = MessageStore
ns.MessageStore = MessageStore

local ALL = "GERAL"

function MessageStore.New(opts)
    opts = opts or {}
    local self = setmetatable({
        items = {},
        first = 1,
        nextId = 1,
        limit = opts.limit or 2000,
        -- Slack: only trims after exceeding limit + trimSlack, then goes back to
        -- limit at once. That way the on-screen list is rebuilt every
        -- `trimSlack` messages, not on every message.
        trimSlack = opts.trimSlack or 0,
        activeTab = opts.activeTab or ALL,
        tabs = {},
        unread = {},
        views = {},              -- key -> predicate(msg)
        onAdd = opts.onAdd,      -- function(msg)
        onTrim = opts.onTrim,    -- function(removedCount)
    }, MessageStore)
    for _, tab in ipairs(Config.TABS) do
        if tab ~= ALL then
            self.tabs[tab] = { ids = {}, head = 1, tail = 0 }
            self.unread[tab] = 0
        end
    end
    return self
end

function MessageStore:Add(msg)
    local id = self.nextId
    self.nextId = id + 1
    msg.id = id
    self.items[id] = msg

    local index = msg.tab and not self.views[msg.tab] and self.tabs[msg.tab]
    if index then self:Push(msg.tab, msg) end
    for key, accepts in pairs(self.views) do
        local ok, yes = pcall(accepts, msg)
        if ok and yes then self:Push(key, msg) end
    end

    local removed = self:Trim()
    if self.onAdd then self.onAdd(msg) end
    if removed > 0 and self.onTrim then self.onTrim(removed) end
    return msg
end

-- Puts the message in the tab/view index and counts it as unread.
function MessageStore:Push(tab, msg)
    local index = self.tabs[tab]
    index.tail = index.tail + 1
    index.ids[index.tail] = msg.id
    -- Unread: outside the active tab; never my own messages nor debug ones.
    if tab ~= self.activeTab and not msg.isSelf and not msg.noUnread then
        self.unread[tab] = self.unread[tab] + 1
    end
end

-- Creates a view and indexes the existing messages right away (without
-- counting them as unread). Recreating with the same key swaps the predicate.
function MessageStore:AddView(key, accepts)
    self.views[key] = accepts
    local index = { ids = {}, head = 1, tail = 0 }
    self.tabs[key] = index
    self.unread[key] = 0
    for id = self.first, self.nextId - 1 do
        local msg = self.items[id]
        if msg then
            local ok, yes = pcall(accepts, msg)
            if ok and yes then
                index.tail = index.tail + 1
                index.ids[index.tail] = id
            end
        end
    end
end

function MessageStore:RemoveView(key)
    self.views[key] = nil
    self.tabs[key] = nil
    self.unread[key] = nil
    if self.activeTab == key then self.activeTab = ALL end
end

-- Puts an existing message into the views that accept it now (a protected
-- message recovered after combat: its sender was unknown when it arrived).
-- Keeps each index in id order and counts it as unread. Returns how many
-- views received it.
function MessageStore:Reindex(msg)
    local id = msg and msg.id
    if not id or self.items[id] ~= msg or msg.deleted then return 0 end
    local added = 0
    for key, accepts in pairs(self.views) do
        local index = self.tabs[key]
        local ok, yes = pcall(accepts, msg)
        if index and ok and yes then
            -- position: after the last id smaller than this one
            local pos = index.tail + 1
            while pos > index.head and index.ids[pos - 1] >= id do pos = pos - 1 end
            if index.ids[pos] ~= id then
                for i = index.tail, pos, -1 do index.ids[i + 1] = index.ids[i] end
                index.ids[pos] = id
                index.tail = index.tail + 1
                if key ~= self.activeTab and not msg.isSelf and not msg.noUnread then
                    self.unread[key] = self.unread[key] + 1
                end
                added = added + 1
            end
        end
    end
    return added
end

-- "Delete for me": the message leaves every tab and view and is marked
-- deleted (General skips it in Timeline; History does not save it).
-- The General list keeps its slot, so ids stay contiguous. Returns true
-- when the message was in the store.
function MessageStore:Delete(msg)
    local id = msg and msg.id
    if not id or self.items[id] ~= msg or msg.deleted then return false end
    msg.deleted = true
    for tab, index in pairs(self.tabs) do
        for i = index.head, index.tail do
            if index.ids[i] == id then
                for j = i, index.tail - 1 do index.ids[j] = index.ids[j + 1] end
                index.ids[index.tail] = nil
                index.tail = index.tail - 1
                local count = index.tail - index.head + 1
                if self.unread[tab] and self.unread[tab] > count then self.unread[tab] = count end
                break
            end
        end
    end
    return true
end

-- Is the message in any view (user-created filter)?
function MessageStore:InAnyView(msg)
    for _, accepts in pairs(self.views) do
        local ok, yes = pcall(accepts, msg)
        if ok and yes then return true end
    end
    return false
end

-- View predicate (nil for regular tabs).
function MessageStore:Filter(tab)
    return self.views[tab]
end

-- Applies the history limit. Returns how many messages were removed.
function MessageStore:Trim()
    local removed = 0
    if (self.nextId - self.first) <= self.limit + self.trimSlack then return 0 end
    while (self.nextId - self.first) > self.limit do
        self.items[self.first] = nil
        self.first = self.first + 1
        removed = removed + 1
    end
    if removed > 0 then
        for tab, index in pairs(self.tabs) do
            while index.head <= index.tail and index.ids[index.head] < self.first do
                index.ids[index.head] = nil
                index.head = index.head + 1
            end
            -- Unread never exceeds what still exists in the tab.
            local count = index.tail - index.head + 1
            if self.unread[tab] > count then self.unread[tab] = count end
        end
    end
    return removed
end

function MessageStore:SetLimit(limit)
    self.limit = limit
    local removed = self:Trim()
    if removed > 0 and self.onTrim then self.onTrim(removed) end
end

function MessageStore:Count(tab)
    if tab == nil or tab == ALL then return self.nextId - self.first end
    local index = self.tabs[tab]
    if not index then return 0 end
    return index.tail - index.head + 1
end

-- i-th visible message in the tab (1 = oldest).
function MessageStore:Get(tab, i)
    if tab == nil or tab == ALL then
        return self.items[self.first + i - 1]
    end
    local index = self.tabs[tab]
    if not index then return nil end
    local id = index.ids[index.head + i - 1]
    return id and self.items[id] or nil
end

function MessageStore:Last(tab)
    return self:Get(tab, self:Count(tab))
end

-- Iterator in arrival order: for i, msg in store:Iterate("GUILDA") do
function MessageStore:Iterate(tab)
    local i, n = 0, self:Count(tab)
    return function()
        i = i + 1
        if i <= n then return i, self:Get(tab, i) end
    end
end

function MessageStore:SetActiveTab(tab)
    self.activeTab = tab
    if self.unread[tab] then self.unread[tab] = 0 end
end

function MessageStore:Unread(tab)
    if tab == ALL or tab == self.activeTab then return 0 end
    return self.unread[tab] or 0
end

function MessageStore:Clear()
    self.items = {}
    self.first = self.nextId
    for tab, index in pairs(self.tabs) do
        index.ids, index.head, index.tail = {}, 1, 0
        self.unread[tab] = 0
    end
end

-- In game: a single store, created when the SavedVariables are ready.
-- Other modules listen to MESSAGE_ADDED / MESSAGES_TRIMMED.
if ns.On then
    ns.On("DB_READY", function(db)
        ns.store = MessageStore.New({
            limit = db.historyLimit,
            trimSlack = 100,
            activeTab = db.activeTab,
            onAdd = function(msg) ns.Fire("MESSAGE_ADDED", msg) end,
            onTrim = function(n) ns.Fire("MESSAGES_TRIMMED", n) end,
        })
    end)
end
