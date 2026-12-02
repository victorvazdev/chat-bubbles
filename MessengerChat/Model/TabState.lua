-- Model/TabState.lua
-- Tab rules that do not depend on frames (pure Lua):
--   * scroll memory per tab: on leaving, stores "at the end" or the position;
--     on returning, restores it. A tab never visited opens at the end.
--   * unread badge and highlight (a new whisper highlights the tab).
--   * splitting the bar width among the tabs.

local _, ns = ...
local Config = ns.Config

local TabState = {}
TabState.__index = TabState
ns.TabState = TabState

TabState.END = "END"

-- Tabs whose new messages highlight the button, besides the counter.
TabState.HIGHLIGHT = { SUSSURROS = true }

function TabState.New()
    return setmetatable({ scroll = {} }, TabState)
end

-- Leaving the tab: atEnd (bool) and pct (0..1) come from the ScrollBox.
function TabState:Leave(tab, atEnd, pct)
    if atEnd or type(pct) ~= "number" then
        self.scroll[tab] = TabState.END
    else
        self.scroll[tab] = pct
    end
end

-- Entering the tab: TabState.END or the stored percentage.
-- `wasAtEnd` is the state of the tab being left: if it was at the end,
-- the new tab also opens at the end (Phase 4 requirement).
function TabState:Enter(tab, wasAtEnd)
    if wasAtEnd then return TabState.END end
    return self.scroll[tab] or TabState.END
end

-- Tab badge: (counter, highlight?). Nothing on the active tab or on General.
function TabState.Badge(store, tab)
    local n = store:Unread(tab)
    return n, n > 0 and (TabState.HIGHLIGHT[tab] == true or TabState.IsConversation(tab))
end

-- Tab of a whisper conversation (filter for one person)?
function TabState.IsConversation(tab)
    return type(tab) == "string" and (string.sub(tab, 1, 3) == "WH:" or string.sub(tab, 1, 3) == "BN:")
end

-- Does the tab show in the bar? General always; filter tabs only when they have
-- a message (or are selected, so they do not vanish under the user).
function TabState.Visible(store, tab)
    if tab == "GERAL" or tab == "COMBATE" or tab == store.activeTab then return true end
    return store:Count(tab) > 0
end

-- Tab widths to fit in `available`.
--   texts   natural width of each tab name
--   badges  width of each tab's counter (0 without a counter)
-- Cutting order: first the inner padding (padMax -> padMin); if it
-- still does not fit, the longest names are shortened evenly (the game
-- adds "..." at the end) down to `minText` at least. Counters never shrink.
-- Returns the button widths and the name widths.
function TabState.Fit(texts, badges, available, padMax, padMin, spacing, minText)
    local n = #texts
    if n == 0 then return {}, {} end
    minText = minText or 0
    local sumText, sumBadge = 0, 0
    for i = 1, n do
        sumText = sumText + texts[i]
        sumBadge = sumBadge + (badges[i] or 0)
    end
    local gaps = spacing * (n - 1)
    local pad = padMax
    if sumText + sumBadge + 2 * pad * n + gaps > available then
        pad = math.max(padMin, math.floor((available - gaps - sumBadge - sumText) / (2 * n)))
    end

    -- Common cap for the names: the largest L for which the sum of min(text, L)
    -- fits in what is left.
    local budget = available - gaps - sumBadge - 2 * pad * n
    local longest = 0
    for i = 1, n do longest = math.max(longest, texts[i]) end
    local function used(cap)
        local total = 0
        for i = 1, n do total = total + math.min(texts[i], cap) end
        return total
    end
    local cap = longest
    if used(cap) > budget then
        local lo, hi = minText, longest
        while lo < hi do
            local mid = math.floor((lo + hi + 1) / 2)
            if used(mid) <= budget then lo = mid else hi = mid - 1 end
        end
        cap = lo
    end

    local widths, textWidths = {}, {}
    for i = 1, n do
        textWidths[i] = math.min(texts[i], cap)
        widths[i] = textWidths[i] + (badges[i] or 0) + 2 * pad
    end
    return widths, textWidths
end

-- Which tabs stay in the bar when they do not all fit with their full names.
--   texts, badges  as in Fit; pad = smallest padding (names are never cut here)
--   moreW          width of the overflow button (reserved only when needed)
--   active         index of the active tab: it always stays in the bar
-- Tabs stay in order while they fit (the first, General, always stays); the
-- rest go to the overflow menu. An overflowed active tab takes the place of
-- the last ones that fit. Returns the bar indices (in order) and the menu
-- indices (in order); the menu list is empty when everything fits.
function TabState.Overflow(texts, badges, available, pad, spacing, moreW, active)
    local n = #texts
    local function w(i) return texts[i] + (badges[i] or 0) + 2 * pad end
    local all, total = {}, 0
    for i = 1, n do
        all[i] = i
        total = total + w(i) + (i > 1 and spacing or 0)
    end
    if total <= available then return all, {} end

    local budget = available - moreW - spacing
    local keep, used = {}, 0
    for i = 1, n do
        local need = w(i) + (#keep > 0 and spacing or 0)
        if i > 1 and used + need > budget then break end
        keep[#keep + 1] = i
        used = used + need
    end
    if active and active > #keep and active <= n then
        while #keep > 1 and used + spacing + w(active) > budget do
            local last = table.remove(keep)
            used = used - w(last) - spacing
        end
        keep[#keep + 1] = active
    end
    local inBar, menu = {}, {}
    for _, i in ipairs(keep) do inBar[i] = true end
    for i = 1, n do
        if not inBar[i] then menu[#menu + 1] = i end
    end
    return keep, menu
end

-- Valid saved tab, or GERAL. With `list` (TabState.List), only what is in
-- the bar now counts (tabs turned off and removed filters go back to General).
function TabState.Valid(tab, list)
    for _, t in ipairs(list or Config.TABS) do
        if t == tab then return tab end
    end
    return "GERAL"
end

------------------------------------------------------------------------
-- Enabled tabs and user-created filters
------------------------------------------------------------------------
-- Fixed tab turned on in the options? (General always.)
function TabState.Enabled(db, tab)
    if tab == "GERAL" then return true end
    local t = db and db.tabsEnabled
    return type(t) == "table" and t[tab] == true
end

-- Fixed filter tabs whose messages leave General (exclusiveTabs option):
-- the enabled ones, except General and the Combat Log (not chat messages).
-- Returns a set { [tab] = true }, empty with the option off.
function TabState.ExclusiveTabs(db)
    local out = {}
    if not (db and db.exclusiveTabs) then return out end
    for _, tab in ipairs(Config.TABS) do
        if tab ~= "GERAL" and tab ~= "COMBATE" and TabState.Enabled(db, tab) then out[tab] = true end
    end
    return out
end

-- Tabs in bar order: General, Combat Log, enabled fixed filters
-- and, last, the user-created filters.
function TabState.List(db, store)
    local out = { "GERAL" }
    for _, tab in ipairs(Config.TABS) do
        if tab ~= "GERAL" and TabState.Enabled(db, tab) then out[#out + 1] = tab end
    end
    for _, f in ipairs((db and db.customTabs) or {}) do
        if type(f) == "table" and f.key and (not store or store.tabs[f.key]) then
            out[#out + 1] = f.key
        end
    end
    return out
end

-- "Geral - Ventobravo" -> "Geral" (the channel name without the zone).
function TabState.ChannelBase(name)
    if type(name) ~= "string" then return nil end
    return string.match(name, "^(.-) %- ") or name
end

-- Chat type without the sending variant (WHISPER_INFORM -> WHISPER), so the
-- filter joins what I receive and what I send.
local function baseType(chatType)
    if type(chatType) ~= "string" then return nil end
    return (string.gsub(chatType, "_INFORM$", ""))
end

-- Name without the realm, lowercase ("Sanner-Azralon" -> "sanner").
local function personKey(name)
    if type(name) ~= "string" or name == "" then return nil end
    return string.lower(string.match(name, "^([^%-]+)") or name)
end

local WHISPER = { WHISPER = true, WHISPER_INFORM = true }
local BN_WHISPER = { BN_WHISPER = true, BN_WHISPER_INFORM = true }

-- Who the conversation is with: the sender (received) or the recipient (sent).
local function partner(msg)
    if msg.isOutgoing or (msg.chatType and string.find(msg.chatType, "_INFORM$")) then
        return msg.target
    end
    return msg.sender
end

-- Filter for "this channel", from a message. Returns the definition
-- stored in db.customTabs: { key, chatType, channel?, person?, label? },
-- or nil.
--
-- A whisper becomes a filter for THAT conversation (only that person, received and
-- sent). On Battle.net the name comes as a code that is only valid in the session; the
-- filter uses the BattleTag, which `bnTag(bnID)` returns (game side).
function TabState.FilterFor(msg, bnTag)
    if type(msg) ~= "table" or msg.secret then return nil end
    if WHISPER[msg.chatType] then
        local who = partner(msg)
        local key = personKey(who)
        if not key then return nil end
        local label = string.match(who, "^([^%-]+)") or who
        return { key = "WH:" .. key, chatType = "WHISPER", person = key, label = label }
    end
    if BN_WHISPER[msg.chatType] then
        local tag = msg.bnTag or (bnTag and msg.bnSenderID and bnTag(msg.bnSenderID))
        if type(tag) ~= "string" or tag == "" then return nil end
        local label = string.match(tag, "^(.-)#") or tag
        return { key = "BN:" .. string.lower(tag), chatType = "BN_WHISPER", person = string.lower(tag), label = label }
    end
    if msg.chatType == "CHANNEL" then
        local base = TabState.ChannelBase(msg.channelName)
        if not base or base == "" then return nil end
        return { key = "CH:" .. string.lower(base), chatType = "CHANNEL", channel = base }
    end
    local t = baseType(msg.chatType)
    if not t then return nil end
    return { key = "CT:" .. t, chatType = t }
end

-- Predicate of a user-created filter.
function TabState.Predicate(spec, bnTag)
    if spec.chatType == "WHISPER" and spec.person then
        return function(msg)
            return WHISPER[msg.chatType] == true and personKey(partner(msg)) == spec.person
        end
    end
    if spec.chatType == "BN_WHISPER" and spec.person then
        return function(msg)
            if not BN_WHISPER[msg.chatType] then return false end
            local tag = msg.bnTag or (bnTag and msg.bnSenderID and bnTag(msg.bnSenderID))
            return type(tag) == "string" and string.lower(tag) == spec.person
        end
    end
    if spec.chatType == "CHANNEL" then
        local want = string.lower(spec.channel or "")
        return function(msg)
            local base = msg.chatType == "CHANNEL" and TabState.ChannelBase(msg.channelName)
            return base ~= nil and base ~= false and string.lower(base) == want
        end
    end
    return function(msg)
        return baseType(msg.chatType) == spec.chatType
    end
end

-- Battle.net friend (bnID, valid this session) of a created filter tab: the
-- one from the tab's latest Battle.net whisper, or nil.
function TabState.ReplyBattleNet(store, tab)
    if not store or not store.Filter or not store:Filter(tab) then return nil end
    local last = store:Last(tab)
    if type(last) ~= "table" or last.secret then return nil end
    if last.chatType ~= "BN_WHISPER" and last.chatType ~= "BN_WHISPER_INFORM" then return nil end
    return type(last.bnSenderID) == "number" and last.bnSenderID or nil
end

-- Chat destination for typing in a created filter tab: the slash of the
-- tab's latest message ("/w Ana ", "/2 ", "/g "), so the box opens on the
-- same conversation or channel. nil for fixed tabs, an empty filter or one
-- with no destination (Battle.net, NPC). A raid warning goes back to /ra.
function TabState.ReplySlash(store, tab)
    if not store or not store.Filter or not store:Filter(tab) then return nil end
    local last = store:Last(tab)
    local slash = last and ns.Message.SlashFor(last)
    if slash == "/rw " then slash = "/ra " end
    return slash
end
