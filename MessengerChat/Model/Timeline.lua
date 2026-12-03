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
-- exclude: GERAL only; messages it accepts stay out (filtersExclusive option:
-- a message that has a filter tab shows only there).
function Timeline.New(tab, filter, exclude)
    return { tab = tab or "GERAL", filter = filter, exclude = exclude, lastMsg = nil, lastDay = nil, count = 0 }
end

-- Does the message show in this tab?
function Timeline.Accepts(state, msg)
    if msg.deleted then return false end   -- "delete for me"
    if state.tab == "GERAL" then
        if state.exclude then
            local ok, yes = pcall(state.exclude, msg)
            return not (ok and yes == true)
        end
        return true
    end
    if state.filter then
        local ok, yes = pcall(state.filter, msg)
        return ok and yes == true
    end
    return msg.tab == state.tab
end

-- New items for a message (0, 1 or 2: date + message).
-- A message already in the list (e.g. the list was rebuilt from the store
-- while this message was being announced) is not added again.
function Timeline.Append(state, msg)
    if msg.id and state.lastId and msg.id <= state.lastId then return {} end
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
    state.lastId = msg.id or state.lastId
    state.lastDay = day
    state.count = state.count + #out
    return out
end

-- Full list of a tab from the store. In GERAL:
--   opts.exclusiveFilters: leaves out the messages that are in some created filter;
--   opts.exclusiveTabs: set { [tab] = true } of fixed tabs (Guild, Party...)
--     whose messages are left out.
function Timeline.Build(store, tab, opts)
    local exclude
    if tab == "GERAL" and opts then
        local views = opts.exclusiveFilters and store.InAnyView
        local fixed = type(opts.exclusiveTabs) == "table" and next(opts.exclusiveTabs) ~= nil
            and opts.exclusiveTabs or nil
        if views or fixed then
            exclude = function(msg)
                if fixed and msg.tab and fixed[msg.tab] then return true end
                return views and store:InAnyView(msg) or false
            end
        end
    end
    local state = Timeline.New(tab, store.Filter and store:Filter(tab) or nil, exclude)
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
