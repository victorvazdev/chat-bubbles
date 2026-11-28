-- Model/Timeline.lua
-- Turns a tab's message sequence into the list of displayed ITEMS:
-- date separators + messages, with the grouping mark ("continued":
-- bubble stuck to the previous one, no name). Pure Lua.
--
-- Date item:    { kind = "DATE", time = epoch, day = "YYYYMMDD" }
-- Message item: { kind = msg.kind, msg = msg, continued = bool }
--
-- The label ("Today", "Yesterday", date) is NOT stored in the item: it is computed
-- at draw time, so it stays right after midnight.

local _, ns = ...
local Config, Message = ns.Config, ns.Message

local Timeline = {}
ns.Timeline = Timeline

Timeline.DATE = "DATE"

-- `date` exists in WoW (alias of os.date); tests use os.date.
local dateFn = _G.date or (os and os.date)

function Timeline.DayKey(t)
    return dateFn("%Y%m%d", t)
end

-- filter: predicate of a view (user-created filter), or nil.
function Timeline.New(tab, filter)
    return { tab = tab or "GERAL", filter = filter, lastMsg = nil, lastDay = nil, count = 0 }
end

-- Does the message show in this tab?
function Timeline.Accepts(state, msg)
    if state.tab == "GERAL" then return true end
    if state.filter then
        local ok, yes = pcall(state.filter, msg)
        return ok and yes == true
    end
    return msg.tab == state.tab
end

-- New items for a message (0, 1 or 2: date + message).
function Timeline.Append(state, msg)
    if not Timeline.Accepts(state, msg) then return {} end
    local out = {}
    local day = msg.time and Timeline.DayKey(msg.time) or state.lastDay
    local newDay = day ~= state.lastDay
    if newDay and day then
        out[#out + 1] = { kind = Timeline.DATE, time = msg.time, day = day }
    end
    out[#out + 1] = {
        kind = msg.kind,
        msg = msg,
        continued = (not newDay) and Message.CanGroup(state.lastMsg, msg, Config.GROUP_WINDOW),
        -- kind of the item right above (for spacing between different kinds)
        prevKind = (newDay and day) and Timeline.DATE or (state.lastMsg and state.lastMsg.kind) or nil,
    }
    state.lastMsg = msg
    state.lastDay = day
    state.count = state.count + #out
    return out
end

-- Full list of a tab from the store.
function Timeline.Build(store, tab)
    local state = Timeline.New(tab, store.Filter and store:Filter(tab) or nil)
    local items = {}
    local iterTab = (tab == "GERAL") and "GERAL" or tab
    for _, msg in store:Iterate(iterTab) do
        local new = Timeline.Append(state, msg)
        for i = 1, #new do items[#items + 1] = new[i] end
    end
    return items, state
end

-- Separator label. now = current epoch; labels = { today, yesterday, fmt }.
function Timeline.DayLabel(t, now, labels)
    local key = Timeline.DayKey(t)
    if key == Timeline.DayKey(now) then return labels.today end
    if key == Timeline.DayKey(now - 86400) then return labels.yesterday end
    return dateFn(labels.fmt, t)
end
