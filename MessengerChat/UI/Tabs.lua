-- UI/Tabs.lua
-- Tab bar in the header. Tabs are not windows: they only switch the filter
-- of the single list (MessageList.SetTab). Each tab shows a badge with its
-- unread count (except the active one and General); a new whisper also highlights the button.
-- Dragging a tab moves the frame, like the rest of the header.
-- Tab shape: rounded top and flat bottom, resting on the window's top
-- edge (the header has no background).
--
-- Which tabs show: General always; the fixed ones per the options
-- (db.tabsEnabled); and the filters created by right-clicking a channel's
-- tag (db.customTabs), which become store views.

local _, ns = ...
local Config, Rows, TabState = ns.Config, ns.Rows, ns.TabState
local L = ns.L

local Tabs = {}
ns.Tabs = Tabs

-- MARGIN keeps the first tab clear of the window's corner curve (radius 16)
local PAD_MAX, PAD_MIN, SPACING, MARGIN = 10, 4, 2, 12
local TAB_H, BADGE_H, BADGE_GAP = 24, 14, 4
local TAB_SLICE = 7   -- 9-slice margin of Tab.png (radius 6)
-- Tabs slightly smaller than the messages; names keep at least MIN_TEXT
-- before turning into "..."
local FONT, BADGE_FONT = -2, -4
local MIN_TEXT = 18

-- Tab colors come from the theme (Config.COLORS.tab*, Core/Themes.lua).
local C = Config.COLORS

local header
local buttons = {}       -- in bar order
local byKey = {}         -- tab key -> button (hidden ones included)

-- Definition of a user-created filter, or nil.
local function customSpec(key)
    for _, f in ipairs(ns.db.customTabs or {}) do
        if f.key == key then return f end
    end
    return nil
end

-- Name shown on the tab / in the menu.
function Tabs.Label(key)
    local spec = type(key) == "table" and key or customSpec(key)
    if spec then
        if spec.label then return spec.label end
        if spec.channel then return spec.channel end
        local l = L["LABEL_" .. spec.chatType]
        if l == "LABEL_" .. spec.chatType then return spec.chatType end
        return l
    end
    return L["TAB_" .. key]
end

local function isVisible(b)
    if customSpec(b.tab) then return true end   -- created filter: always in the bar
    return TabState.Visible(ns.store, b.tab)
        and (b.tab ~= ns.CombatLog.TAB or ns.CombatLog.Available())
end

local function badgeWidth(count)
    if count <= 0 then return 0 end
    return BADGE_GAP + math.max(BADGE_H, Rows.TextWidth(tostring(count), BADGE_FONT) + 6)
end

local function paint(b)
    local active = b.tab == ns.store.activeTab
    local count, highlight = TabState.Badge(ns.store, b.tab)
    local bg, text
    if active then
        bg, text = C.tabActiveBg, C.tabActiveText
    elseif highlight then
        bg, text = C.tabHighlightBg, C.tabHighlightText
    elseif b:IsMouseOver() then
        bg, text = C.tabHoverBg, C.tabActiveText
    else
        bg, text = C.tabIdleBg, C.tabIdleText   -- tabIdleBg false = no background
    end
    if bg then
        Rows.Paint(b.bg, bg)
        b.bg:Show()
    else
        b.bg:Hide()
    end
    b.text:SetTextColor(text[1], text[2], text[3], text[4] or 1)
    -- Underline on the active tab (Minimal theme)
    local ul = C.tabUnderline
    if active and ul then
        b.underline:SetColorTexture(ul[1], ul[2], ul[3], ul[4] or 1)
        b.underline:Show()
    else
        b.underline:Hide()
    end
    Rows.Paint(b.badge.bg, C.badgeBg)
    if count > 0 then
        b.badgeText:SetText(count > 99 and "99+" or tostring(count))
        b.badge:Show()
    else
        b.badge:Hide()
    end
    b.count = count
end

-- Positions the buttons in the header space.
function Tabs.Layout()
    if not header then return end
    -- Only visible tabs (filters without messages stay hidden).
    local shown = {}
    for _, b in ipairs(buttons) do
        b.visible = isVisible(b)
        b:SetShown(b.visible)
        if b.visible then shown[#shown + 1] = b end
    end
    local texts, badges = {}, {}
    for i, b in ipairs(shown) do
        -- measured on every layout: the font (Lato) may finish loading
        -- after the first measurement
        b.textW = Rows.TextWidth(Tabs.Label(b.tab), FONT)
        texts[i] = b.textW
        badges[i] = badgeWidth(b.count or 0)
    end
    local widths, textWidths = TabState.Fit(texts, badges, header:GetWidth() - 2 * MARGIN,
        PAD_MAX, PAD_MIN, SPACING, MIN_TEXT)
    local x = MARGIN
    for i, b in ipairs(shown) do
        local w = widths[i]
        b:ClearAllPoints()
        -- resting on the window's top edge (Tab.png has a flat bottom)
        b:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", x, 0)
        b:SetSize(w, TAB_H)
        -- name + counter centered together in the button; the name has a fixed
        -- width, so a shortened name ends in "..."
        local bw = badges[i]
        local tw = textWidths[i]
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b, "LEFT", math.floor((w - tw - bw) / 2), 0)
        b.text:SetWidth(tw)
        b.badge:ClearAllPoints()
        b.badge:SetPoint("LEFT", b.text, "RIGHT", BADGE_GAP, 0)
        b.badge:SetSize(math.max(0, bw - BADGE_GAP), BADGE_H)
        x = x + w + SPACING
    end
end

function Tabs.Refresh()
    local relayout = false
    for _, b in ipairs(buttons) do
        local before = b.count or 0
        paint(b)
        if badgeWidth(before) ~= badgeWidth(b.count) then relayout = true end
        if (b.visible == true) ~= isVisible(b) then relayout = true end
    end
    if relayout then Tabs.Layout() end
end

-- Font size changed in the options.
function Tabs.ApplyFonts()
    for _, b in ipairs(buttons) do
        Rows.SetFont(b.text, FONT)
        Rows.StrongShadow(b.text)
        Rows.SetFont(b.badgeText, BADGE_FONT)
        b.textW = Rows.TextWidth(Tabs.Label(b.tab), FONT)
    end
    Tabs.Layout()
end

local function currentList()
    return TabState.List(ns.db, ns.store)
end

function Tabs.Select(tab)
    tab = TabState.Valid(tab, currentList())
    ns.store:SetActiveTab(tab)
    ns.db.activeTab = tab
    ns.MessageList.SetTab(tab)
    ns.CombatLog.OnTab(tab)
    Tabs.Refresh()
    Tabs.Layout()
end

local function createButton(tab)
    local b = CreateFrame("Button", nil, header)
    b.tab = tab
    b.bg = Rows.Themed(b, "tab")
    b.bg:SetAllPoints()
    b.underline = b:CreateTexture(nil, "ARTWORK")
    b.underline:SetPoint("BOTTOMLEFT", 0, 0)
    b.underline:SetPoint("BOTTOMRIGHT", 0, 0)
    b.underline:SetHeight(2)
    b.underline:Hide()
    b.text = b:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(b.text, FONT)
    Rows.StrongShadow(b.text)
    b.text:SetWordWrap(false)
    b.text:SetJustifyH("LEFT")
    b.text:SetText(Tabs.Label(tab))
    b.textW = Rows.TextWidth(Tabs.Label(tab), FONT)

    b.badge = CreateFrame("Frame", nil, b)
    b.badge.bg = Rows.Themed(b.badge, "pill")
    b.badge.bg:SetAllPoints()
    Rows.Paint(b.badge.bg, C.badgeBg)
    b.badgeText = b.badge:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(b.badgeText, BADGE_FONT)
    b.badgeText:SetPoint("CENTER", 0, 0)
    b.badgeText:SetTextColor(1, 1, 1)
    b.badge:Hide()

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if customSpec(tab) then
                ns.Menu.Open(self, Tabs.Label(tab), {
                    { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(tab) end },
                })
            end
            return
        end
        Tabs.Select(tab)
    end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", ns.MainFrame.StartMove)
    b:SetScript("OnDragStop", ns.MainFrame.StopMove)
    b:SetScript("OnEnter", function() paint(b) end)
    b:SetScript("OnLeave", function() paint(b) end)
    return b
end

-- Rebuilds the bar from the options and the created filters.
function Tabs.Rebuild()
    if not header then return end
    local list = currentList()
    local inList = {}
    buttons = {}
    for i, key in ipairs(list) do
        local b = byKey[key] or createButton(key)
        byKey[key] = b
        b.text:SetText(Tabs.Label(key))
        buttons[i] = b
        inList[key] = true
    end
    for key, b in pairs(byKey) do
        if not inList[key] then b.visible = false; b:Hide() end
    end
    -- active tab turned off/removed: back to General
    if not inList[ns.store.activeTab] then
        Tabs.Select("GERAL")
        return
    end
    Tabs.Refresh()
    Tabs.Layout()
end

local function create(frame)
    header = frame.header
    if header.title then header.title:Hide() end   -- the tabs take the title's place
    header:HookScript("OnSizeChanged", Tabs.Layout)
    Tabs.Rebuild()
end

------------------------------------------------------------------------
-- User-created filters
------------------------------------------------------------------------
local function addView(spec)
    ns.store:AddView(spec.key, TabState.Predicate(spec, Rows.BattleNetTag))
end

-- Suggested filter for a message (whisper: only that conversation).
function Tabs.FilterFor(msg)
    return TabState.FilterFor(msg, Rows.BattleNetTag)
end

-- Creates (or opens, if it exists) a channel filter and selects the tab.
-- quiet: created automatically (new whisper): no chat notice and no
-- tab switch.
function Tabs.AddFilter(spec, quiet)
    if not spec then return end
    if not customSpec(spec.key) then
        local list = ns.db.customTabs
        list[#list + 1] = { key = spec.key, chatType = spec.chatType, channel = spec.channel,
            person = spec.person, label = spec.label }
        addView(spec)
        if not quiet then ns.Print(L.FILTER_ADDED:format(Tabs.Label(spec))) end
    end
    Tabs.Rebuild()
    -- exclusiveFilters: the filter's messages leave the General list
    if ns.db.exclusiveFilters and ns.MessageList.Rebuild then ns.MessageList.Rebuild() end
    if not quiet then Tabs.Select(spec.key) end
end

-- Whisper (received or sent) from a conversation that has no tab yet:
-- creates that person's tab (autoWhisperTabs option). The message that opened
-- the conversation goes into the tab and, if received, counts as unread.
-- A whisper I send also takes me to that conversation's tab, if it exists.
-- Whisper sound. Blizzard plays SOUNDKIT.TELL_MESSAGE only when no whisper
-- arrived in the last CHAT_TELL_ALERT_TIME (5 min, ChatFrame.tellTimer), so a
-- second person whispering during a conversation was silent. We play it
-- when Blizzard will not, the whisper is from a conversation other than the
-- open tab, and that conversation has not sounded in the same window.
-- Runs from AddMessage, before Blizzard updates tellTimer.
local lastWhisperSound = {}

local function whisperSound(msg, spec)
    if not ns.db.whisperSound then return end
    if msg.test or msg.restored or msg.isOutgoing or msg.isSelf then return end
    if msg.chatType ~= "WHISPER" and msg.chatType ~= "BN_WHISPER" then return end
    local now = GetTime()
    local window = tonumber(_G.CHAT_TELL_ALERT_TIME) or 300
    local key = (spec and spec.key) or "?"
    local frame = _G.ChatFrame1
    local timer = frame and frame.tellTimer
    local blizzardPlays = type(timer) ~= "number" or now > timer
    local last = lastWhisperSound[key]
    lastWhisperSound[key] = now
    if blizzardPlays or ns.store.activeTab == key then return end
    if last and now - last <= window then return end
    local kit = _G.SOUNDKIT and _G.SOUNDKIT.TELL_MESSAGE
    if kit and type(PlaySound) == "function" then pcall(PlaySound, kit) end
end

local function autoWhisperTab(msg)
    if msg.test or msg.restored or msg.secret then return end
    local spec = Tabs.FilterFor(msg)
    if not spec or not TabState.IsConversation(spec.key) then return end
    if ns.db.autoWhisperTabs and not customSpec(spec.key) then
        Tabs.AddFilter(spec, true)
        if not msg.isSelf and ns.store.activeTab ~= spec.key and ns.store.unread[spec.key] then
            ns.store.unread[spec.key] = 1
        end
    end
    if msg.isOutgoing and customSpec(spec.key) and ns.store.activeTab ~= spec.key then
        Tabs.Select(spec.key)
    end
end

function Tabs.RemoveFilter(key)
    local wasActive = ns.db.activeTab == key or ns.store.activeTab == key
    local list = ns.db.customTabs
    for i = #list, 1, -1 do
        if list[i].key == key then
            local label = Tabs.Label(list[i])
            table.remove(list, i)
            ns.store:RemoveView(key)
            ns.Print(L.FILTER_REMOVED:format(label))
        end
    end
    Tabs.Rebuild()
    if wasActive then
        -- closed the tab being viewed: back to General
        Tabs.Select("GERAL")
    elseif ns.db.exclusiveFilters and ns.MessageList.Rebuild then
        -- the filter's messages come back to General
        ns.MessageList.Rebuild()
    end
end

function Tabs.HasFilter(key)
    return customSpec(key) ~= nil
end

-- Right-click menu on a bubble's tag (UI/Rows/Bubble.lua).
function Tabs.ShowFilterMenu(owner, msg)
    local spec = Tabs.FilterFor(msg)
    if not spec then return end
    local label = Tabs.Label(spec)
    local entries
    if customSpec(spec.key) then
        entries = {
            { text = L.MENU_OPEN_FILTER:format(label), fn = function() Tabs.Select(spec.key) end },
            { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(spec.key) end },
        }
    else
        entries = {
            { text = L.MENU_ADD_FILTER:format(label), fn = function() Tabs.AddFilter(spec) end },
        }
    end
    ns.Menu.Open(owner, label, entries)
end

-- The views exist before the restored history and the login messages
-- (AddView also indexes whatever is already in the store).
ns.On("DB_READY", function(db)
    db.customTabs = type(db.customTabs) == "table" and db.customTabs or {}
    for i = #db.customTabs, 1, -1 do
        local f = db.customTabs[i]
        if type(f) == "table" and type(f.key) == "string" and type(f.chatType) == "string" then
            addView(f)
        else
            table.remove(db.customTabs, i)
        end
    end
end)

-- Clears the counters of every tab: called when scrolling the General tab (see
-- MessageList) and when I send a message. Whisper conversation tabs keep
-- theirs: they clear only when the conversation is opened.
function Tabs.ClearUnread()
    if not header then return end
    ns.store:ClearUnread(TabState.IsConversation)
    Tabs.Refresh()
end

ns.On("MESSAGE_ADDED", function(msg)
    if not header then return end
    -- My message (goes out through the chat and comes back as an event): I read the rest.
    -- The /mc test ones do not count, so the sample shows the counters.
    if msg.isSelf and not msg.test and not msg.restored then
        ns.store:ClearUnread(TabState.IsConversation)
    end
    local okSound, errSound = pcall(whisperSound, msg, (not msg.secret) and Tabs.FilterFor(msg) or nil)
    if not okSound then ns.ReportError(errSound) end
    local ok, err = pcall(autoWhisperTab, msg)
    if not ok then ns.ReportError(err) end
    Tabs.Refresh()
end)

-- A protected whisper recovered after combat: same tab rules as a new one
-- (the conversation tab opens if it does not exist yet).
ns.On("MESSAGE_RECOVERED", function(msg)
    if not header then return end
    local ok, err = pcall(autoWhisperTab, msg)
    if not ok then ns.ReportError(err) end
    Tabs.Refresh()
end)

ns.On("THEME_CHANGED", function()
    if header then
        Tabs.Refresh()
        Tabs.Layout()
    end
end)

-- A trimmed history can empty a tab.
ns.On("MESSAGES_TRIMMED", function()
    if header then Tabs.Refresh() end
end)

ns.On("ENABLE", function()
    ns.store:SetActiveTab(TabState.Valid(ns.db.activeTab, currentList()))
    ns.db.activeTab = ns.store.activeTab
    create(ns.MainFrame.Get())
    -- An addon font (Lato) may load after the first measurements;
    -- measures everything again shortly after login.
    C_Timer.After(1, function()
        Rows.BumpFonts()
        Tabs.ApplyFonts()
        if ns.MessageList.Rebuild then ns.MessageList.Rebuild() end
    end)
end)
