-- UI/Tabs.lua
-- Tab bar in the header. Tabs are not windows: they only switch the filter
-- of the single list (MessageList.SetTab). Each tab shows a badge with its
-- unread count (except the active one and General); a new whisper also highlights the button.
-- Dragging a tab moves the frame, like the rest of the header.
-- Tab shape: rounded top and flat bottom, resting on the window's top
-- edge (the header has no background).
--
-- Tabs that do not fit with their full names go to an overflow button at the
-- end of the bar (chevron + their unread total), which opens a menu upward
-- with each tab's name and unread count.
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

-- Overflow button and menu
local MORE_ICON, MORE_PAD = 12, 8
local MORE_W = MORE_ICON + 2 * MORE_PAD
local ROW_H, ROW_PAD, POP_PAD, POP_MIN_W, POP_MAX_W = 22, 8, 4, 120, 260

local header
local buttons = {}       -- in bar order
local byKey = {}         -- tab key -> button (hidden ones included)
local more, popup        -- overflow button and its menu
local overflow = {}      -- buttons that went to the menu, in bar order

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
        -- NPC speech (MONSTER_SAY, RAID_BOSS_EMOTE...): same name as the bubble tag
        local t = spec.chatType
        if string.find(t, "^MONSTER_") or string.find(t, "^RAID_BOSS_") then
            if t == "MONSTER_YELL" then return L.LABEL_NPC .. " · " .. L.LABEL_YELL end
            return L.LABEL_NPC
        end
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

------------------------------------------------------------------------
-- Overflow button and menu
------------------------------------------------------------------------
-- Unread total and highlight of the tabs in the menu.
local function overflowBadge()
    local total, highlight = 0, false
    for _, b in ipairs(overflow) do
        local count, hl = TabState.Badge(ns.store, b.tab)
        total = total + count
        highlight = highlight or hl
    end
    return total, highlight
end

local function paintBadge(badge, textFs, count)
    Rows.Paint(badge.bg, C.badgeBg)
    if count > 0 then
        textFs:SetText(count > 99 and "99+" or tostring(count))
        badge:Show()
    else
        badge:Hide()
    end
end

local function paintMore()
    if not more or not more:IsShown() then return end
    local count, highlight = overflowBadge()
    local bg, text
    if popup and popup:IsShown() then
        bg, text = C.tabActiveBg, C.tabActiveText
    elseif highlight then
        bg, text = C.tabHighlightBg, C.tabHighlightText
    elseif more:IsMouseOver() then
        bg, text = C.tabHoverBg, C.tabActiveText
    else
        bg, text = C.tabIdleBg, C.tabIdleText
    end
    if bg then
        Rows.Paint(more.bg, bg)
        more.bg:Show()
    else
        more.bg:Hide()
    end
    more.icon:SetVertexColor(text[1], text[2], text[3], text[4] or 1)
    paintBadge(more.badge, more.badgeText, count)
    more.count = count
end

local function paintRow(r)
    if r:IsMouseOver() then
        Rows.Paint(r.hl, C.tabHoverBg)
        r.hl:Show()
    else
        r.hl:Hide()
    end
    local text = r.highlight and C.tabHighlightText or C.tabActiveText
    r.text:SetTextColor(text[1], text[2], text[3], text[4] or 1)
end

local function popupRow(i)
    local r = popup.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, popup)
    r:SetHeight(ROW_H)
    r.hl = Rows.Themed(r, "pill")
    r.hl:SetAllPoints()
    r.hl:Hide()
    r.text = r:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(r.text, FONT)
    Rows.StrongShadow(r.text)
    r.text:SetWordWrap(false)
    r.text:SetJustifyH("LEFT")
    r.text:SetPoint("LEFT", r, "LEFT", ROW_PAD, 0)
    r.badge = CreateFrame("Frame", nil, r)
    r.badge.bg = Rows.Themed(r.badge, "pill")
    r.badge.bg:SetAllPoints()
    r.badge:SetPoint("RIGHT", r, "RIGHT", -ROW_PAD, 0)
    r.badgeText = r.badge:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(r.badgeText, BADGE_FONT)
    r.badgeText:SetPoint("CENTER", 0, 0)
    r.badgeText:SetTextColor(1, 1, 1)
    r.badge:Hide()
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if customSpec(self.tab) then
                local tab = self.tab
                ns.Menu.Open(self, Tabs.Label(tab), {
                    { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(tab) end },
                })
            end
            return
        end
        popup:Hide()
        Tabs.Select(self.tab)
    end)
    r:SetScript("OnEnter", paintRow)
    r:SetScript("OnLeave", paintRow)
    popup.rows[i] = r
    return r
end

-- Fills the menu with the overflowed tabs: name on the left, unread on the right.
local function fillPopup()
    if not popup or not popup:IsShown() then return end
    if #overflow == 0 then popup:Hide() return end
    local width = POP_MIN_W
    for _, b in ipairs(overflow) do
        local count = TabState.Badge(ns.store, b.tab)
        local need = Rows.TextWidth(Tabs.Label(b.tab), FONT) + badgeWidth(count) + 2 * ROW_PAD + 2 * POP_PAD + 8
        width = math.max(width, need)
    end
    width = math.min(width, POP_MAX_W)
    for i, b in ipairs(overflow) do
        local r = popupRow(i)
        local count, highlight = TabState.Badge(ns.store, b.tab)
        local bw = badgeWidth(count)
        r.tab, r.highlight = b.tab, highlight
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", popup, "TOPLEFT", POP_PAD, -(POP_PAD + (i - 1) * ROW_H))
        r:SetWidth(width - 2 * POP_PAD)
        r.text:SetText(Tabs.Label(b.tab))
        r.text:SetWidth(width - 2 * POP_PAD - 2 * ROW_PAD - bw - (bw > 0 and 4 or 0))
        r.badge:SetSize(math.max(0, bw - BADGE_GAP), BADGE_H)
        paintBadge(r.badge, r.badgeText, count)
        paintRow(r)
        r:Show()
    end
    for i = #overflow + 1, #popup.rows do popup.rows[i]:Hide() end
    popup:SetSize(width, #overflow * ROW_H + 2 * POP_PAD)
    Rows.Paint(popup.bg, C.dateBg)
    if C.frameBorder then
        Rows.Paint(popup.border, C.frameBorder)
        popup.border:Show()
    else
        popup.border:Hide()
    end
    popup:ClearAllPoints()
    popup:SetPoint("BOTTOMRIGHT", more, "TOPRIGHT", 0, 2)
end

local function createOverflow()
    more = CreateFrame("Button", nil, header)
    more.bg = Rows.Themed(more, "tab")
    more.bg:SetAllPoints()
    more.icon = more:CreateTexture(nil, "ARTWORK")
    more.icon:SetTexture(Rows.MEDIA .. "Chevron.png")
    more.icon:SetSize(MORE_ICON, MORE_ICON)
    more.icon:SetPoint("LEFT", more, "LEFT", MORE_PAD, 0)
    more.badge = CreateFrame("Frame", nil, more)
    more.badge.bg = Rows.Themed(more.badge, "pill")
    more.badge.bg:SetAllPoints()
    more.badge:SetPoint("LEFT", more.icon, "RIGHT", BADGE_GAP, 0)
    more.badgeText = more.badge:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(more.badgeText, BADGE_FONT)
    more.badgeText:SetPoint("CENTER", 0, 0)
    more.badgeText:SetTextColor(1, 1, 1)
    more.badge:Hide()
    more:Hide()

    popup = CreateFrame("Frame", nil, header)
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup.bg = Rows.Themed(popup, "box")
    popup.bg:SetAllPoints()
    popup.border = Rows.Themed(popup, "boxBorder", "BORDER")
    popup.border:SetAllPoints()
    popup.rows = {}
    popup:Hide()
    -- A click outside the menu (and outside the button) closes it.
    popup:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
        paintMore()
    end)
    popup:SetScript("OnHide", function(self)
        pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
        paintMore()
    end)
    popup:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not more:IsMouseOver() then self:Hide() end
    end)

    more:SetScript("OnClick", function()
        if popup:IsShown() then
            popup:Hide()
        else
            popup:Show()
            fillPopup()
        end
    end)
    more:RegisterForDrag("LeftButton")
    more:SetScript("OnDragStart", ns.MainFrame.StartMove)
    more:SetScript("OnDragStop", ns.MainFrame.StopMove)
    more:SetScript("OnEnter", paintMore)
    more:SetScript("OnLeave", paintMore)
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
    local allTexts, allBadges, active, unread = {}, {}, nil, 0
    for i, b in ipairs(shown) do
        -- measured on every layout: the font (Lato) may finish loading
        -- after the first measurement
        b.textW = Rows.TextWidth(Tabs.Label(b.tab), FONT)
        allTexts[i] = b.textW
        allBadges[i] = badgeWidth(b.count or 0)
        if b.tab == ns.store.activeTab then active = i end
        unread = unread + (b.count or 0)
    end
    local available = header:GetWidth() - 2 * MARGIN
    -- Tabs that do not fit with the full name go to the overflow menu.
    local barIdx, menuIdx = TabState.Overflow(allTexts, allBadges, available, PAD_MIN, SPACING,
        MORE_W + badgeWidth(unread), active)
    overflow = {}
    for _, i in ipairs(menuIdx) do
        overflow[#overflow + 1] = shown[i]
        shown[i]:Hide()
    end
    local bar, texts, badges = {}, {}, {}
    for k, i in ipairs(barIdx) do
        bar[k], texts[k], badges[k] = shown[i], allTexts[i], allBadges[i]
    end
    local moreW = MORE_W + badgeWidth((overflowBadge()))
    if #overflow > 0 then available = available - moreW - SPACING end
    shown = bar

    local widths, textWidths = TabState.Fit(texts, badges, available,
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

    if more then
        if #overflow > 0 then
            more:ClearAllPoints()
            more:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", x, 0)
            more:SetSize(moreW, TAB_H)
            more.badge:SetSize(math.max(0, moreW - MORE_W - BADGE_GAP), BADGE_H)
            more:Show()
            paintMore()
            fillPopup()
        else
            more:Hide()
            popup:Hide()
        end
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
    -- the overflow button's total changed width
    if more and more:IsShown() and badgeWidth(more.count or 0) ~= badgeWidth((overflowBadge())) then
        relayout = true
    end
    if relayout then
        Tabs.Layout()
    else
        paintMore()
        fillPopup()
    end
end

-- Font size changed in the options.
function Tabs.ApplyFonts()
    for _, b in ipairs(buttons) do
        Rows.SetFont(b.text, FONT)
        Rows.StrongShadow(b.text)
        Rows.SetFont(b.badgeText, BADGE_FONT)
        b.textW = Rows.TextWidth(Tabs.Label(b.tab), FONT)
    end
    if more then
        Rows.SetFont(more.badgeText, BADGE_FONT)
        for _, r in ipairs(popup.rows) do
            Rows.SetFont(r.text, FONT)
            Rows.StrongShadow(r.text)
            Rows.SetFont(r.badgeText, BADGE_FONT)
        end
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
            local spec = customSpec(tab)
            if spec then
                local entries = {}
                if TabState.IsMulti(spec) and ns.Options.HasCustomTabsPage() then
                    entries[1] = { text = L.MENU_EDIT_FILTER, fn = function() ns.Options.EditCustomTab(tab) end }
                end
                entries[#entries + 1] = { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(tab) end }
                ns.Menu.Open(self, Tabs.Label(tab), entries)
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
    createOverflow()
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
            person = spec.person, label = spec.label, types = spec.types, channels = spec.channels }
        addView(spec)
        if not quiet then ns.Print(L.FILTER_ADDED:format(Tabs.Label(spec))) end
    end
    Tabs.Rebuild()
    -- exclusiveTabs: the filter's messages leave the General list
    if ns.db.exclusiveTabs and ns.MessageList.Rebuild then ns.MessageList.Rebuild() end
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

-- Saves an edited personalized filter (same key): new name and sources.
function Tabs.UpdateFilter(spec)
    local f = customSpec(spec.key)
    if not f then return Tabs.AddFilter(spec) end
    f.label, f.types, f.channels = spec.label, spec.types, spec.channels
    addView(f)   -- same key: swaps the predicate and indexes again
    Tabs.Rebuild()
    if ns.MessageList.Rebuild then ns.MessageList.Rebuild() end
end

-- Personalized filters, in bar order.
function Tabs.MultiFilters()
    local out = {}
    for _, f in ipairs(ns.db.customTabs or {}) do
        if TabState.IsMulti(f) then out[#out + 1] = f end
    end
    return out
end

function Tabs.FilterSpec(key)
    return customSpec(key)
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
    elseif ns.db.exclusiveTabs and ns.MessageList.Rebuild then
        -- the filter's messages come back to General
        ns.MessageList.Rebuild()
    end
end

function Tabs.HasFilter(key)
    return customSpec(key) ~= nil
end

-- Right-click menu on a bubble's tag (UI/Rows/Bubble.lua).
------------------------------------------------------------------------
-- Group invite from a player message's menu. Which action shows follows the
-- game's own rule (GetDisplayedInviteType, the same as Blizzard's player
-- menu): invite, suggest the invite to the leader (in a group without being
-- leader or assistant) or request to join (without a group, when the person
-- is in one). Without that function, or with a secret value: invite.
------------------------------------------------------------------------
local INVITE_TYPES = { INVITE = true, SUGGEST_INVITE = true, REQUEST_INVITE = true }

local function inviteType(guid)
    local fn = _G.GetDisplayedInviteType
    if type(fn) ~= "function" or type(guid) ~= "string" or ns.Compat.IsSecret(guid) then return "INVITE" end
    local ok, kind = pcall(fn, guid)
    if not ok or ns.Compat.IsSecret(kind) or not INVITE_TYPES[kind] then return "INVITE" end
    return kind
end

local function inGroupWith(name)
    local ok, party, raid = pcall(function() return UnitInParty(name), UnitInRaid(name) end)
    if not ok or ns.Compat.AnySecret(party, raid) then return false end
    return (party and true or false) or raid ~= nil
end

-- GUID of the person: the message's, else the latest message from them.
local function partnerGUID(name, guid)
    if guid then return guid end
    local want = string.lower(string.match(name, "^([^%-]+)") or name)
    for i = ns.store:Count("GERAL"), 1, -1 do
        local m = ns.store:Get("GERAL", i)
        if m and not m.secret and not m.isSelf and not m.isNPC and type(m.sender) == "string"
            and string.lower(string.match(m.sender, "^([^%-]+)") or m.sender) == want and m.senderGUID then
            return m.senderGUID
        end
    end
    return nil
end

-- Battle.net friend playing WoW (this same game) right now: the character's
-- name, GUID and game account, or nil.
local BN_WHISPERS = { BN_WHISPER = true, BN_WHISPER_INFORM = true }
local function battleNetCharacter(bnID)
    local api = _G.C_BattleNet
    if type(bnID) ~= "number" or not (api and type(api.GetAccountInfoByID) == "function") then return nil end
    local ok, info = pcall(api.GetAccountInfoByID, bnID)
    local game = ok and type(info) == "table" and info.gameAccountInfo
    if type(game) ~= "table" or ns.Compat.AnySecret(game.isOnline, game.clientProgram, game.characterName) then return nil end
    if not game.isOnline or game.clientProgram ~= (_G.BNET_CLIENT_WOW or "WoW") then return nil end
    if game.wowProjectID and _G.WOW_PROJECT_ID and game.wowProjectID ~= _G.WOW_PROJECT_ID then return nil end
    if type(game.characterName) ~= "string" or game.characterName == "" or type(game.gameAccountID) ~= "number" then
        return nil
    end
    local name = game.characterName
    if type(game.realmName) == "string" and game.realmName ~= "" and not ns.Compat.IsSecret(game.realmName) then
        name = name .. "-" .. string.gsub(game.realmName, "%s", "")
    end
    local guid = type(game.playerGuid) == "string" and not ns.Compat.IsSecret(game.playerGuid) and game.playerGuid or nil
    return name, guid, game.gameAccountID
end

-- Battle.net whisper: invite (or ask to join) through the game account,
-- as Blizzard's friends list does (BNInviteFriend / BNRequestInviteFriend).
local function battleNetGroupEntry(msg)
    if msg.test or msg.secret or not BN_WHISPERS[msg.chatType] then return nil end
    local name, guid, gameID = battleNetCharacter(msg.bnSenderID)
    if not name or inGroupWith(name) then return nil end
    local kind = inviteType(guid)
    if kind == "REQUEST_INVITE" then
        local request = _G.BNRequestInviteFriend
        if type(request) ~= "function" then return nil end
        return { text = L.MENU_REQUEST_INVITE, fn = function() request(gameID) end }
    end
    local invite = _G.BNInviteFriend
    if type(invite) ~= "function" then return nil end
    return { text = kind == "SUGGEST_INVITE" and L.MENU_SUGGEST_INVITE or L.MENU_INVITE,
        fn = function() invite(gameID) end }
end

local function groupEntry(msg)
    if BN_WHISPERS[msg.chatType] then return battleNetGroupEntry(msg) end
    local name, guid = ns.Message.GroupPartner(msg)
    if not name or msg.test or inGroupWith(name) then return nil end
    local kind = inviteType(partnerGUID(name, guid))
    local api = _G.C_PartyInfo
    if kind == "REQUEST_INVITE" then
        if not (api and type(api.RequestInviteFromUnit) == "function") then return nil end
        return { text = L.MENU_REQUEST_INVITE, fn = function() api.RequestInviteFromUnit(name) end }
    end
    local invite = (api and type(api.InviteUnit) == "function" and api.InviteUnit)
        or (type(_G.InviteUnit) == "function" and _G.InviteUnit)
    if not invite then return nil end
    return { text = kind == "SUGGEST_INVITE" and L.MENU_SUGGEST_INVITE or L.MENU_INVITE,
        fn = function() invite(name) end }
end

-- Group and filter items for a message's menu: (title, entries). The title is
-- the filter's name (nil when the message has no filter).
function Tabs.MenuEntries(msg)
    local entries = {}
    local ok, group = pcall(groupEntry, msg)
    if ok and group then entries[1] = group end
    local spec = Tabs.FilterFor(msg)
    if not spec then return nil, entries end
    local label = Tabs.Label(spec)
    if customSpec(spec.key) then
        entries[#entries + 1] = { text = L.MENU_OPEN_FILTER:format(label), fn = function() Tabs.Select(spec.key) end }
        entries[#entries + 1] = { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(spec.key) end }
    else
        entries[#entries + 1] = { text = L.MENU_ADD_FILTER:format(label), fn = function() Tabs.AddFilter(spec) end }
    end
    return label, entries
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

ns.On("MESSAGE_ADDED", function(msg)
    if not header then return end
    -- Unread counters clear only when their tab is opened (SetActiveTab),
    -- never when sending a message or scrolling General.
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
