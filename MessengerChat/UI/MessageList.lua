-- UI/MessageList.lua
-- Virtualized list: ScrollBox (WowScrollBoxList) + DataProvider + a
-- MinimalScrollBar. Only visible frames exist; the ScrollBox reuses
-- frames by template (one pool per row type, UI/Templates.xml).
--
-- Flow:
--   * Timeline.Build builds the tab's items (dates + messages + grouping).
--   * New message: Timeline.Append -> DataProvider:Insert; if the list
--     was at the end, it stays at the end.
--   * History trim (MESSAGES_TRIMMED, every ~100 messages thanks to the
--     store's slack) or a width change: the list is rebuilt.
--   * Height of each item: Rows.<kind>.Measure, cached per width.
--
-- Without ScrollBox in the client, falls back to UI/FallbackList.lua (plain text).

local _, ns = ...
local Compat, Config, Rows, Timeline, TabState = ns.Compat, ns.Config, ns.Rows, ns.Timeline, ns.TabState
local L = ns.L
local LAYOUT = Config.LAYOUT

local MessageList = {}
ns.MessageList = MessageList

local scrollBox, scrollBar, view, provider, state
local currentTab = "GERAL"
local tabState = TabState.New()   -- scroll position stored per tab
local lastWidth = 0
local rebuildPending = false
local followUntil = 0   -- GetTime() until which to follow the end (animated scrolling)

local SCROLLBAR_W = 10

------------------------------------------------------------------------
-- Thin scroll bar: hides the arrows and textures of the
-- MinimalScrollBar and draws only a rounded stroke in place of the thumb.
-- All optional (child names change between versions); if something is missing,
-- Blizzard's bar stays as it is.
------------------------------------------------------------------------
local THUMB_W = 4

local function hideRegions(f)
    for _, r in ipairs({ f:GetRegions() }) do
        if r.SetAlpha then r:SetAlpha(0) end
    end
end

local function styleScrollBar(bar)
    local track = bar.Track
    local thumb = track and (track.Thumb or (track.GetThumb and track:GetThumb()))
    if not thumb then return end
    for _, b in ipairs({ bar.Back, bar.Forward }) do
        b:SetAlpha(0)
        b:EnableMouse(false)
    end
    hideRegions(bar)
    hideRegions(track)
    hideRegions(thumb)
    track:ClearAllPoints()
    track:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)

    local C = Config.COLORS
    local dot = Rows.MEDIA .. "Dot.png"
    local top = thumb:CreateTexture(nil, "OVERLAY")
    top:SetTexture(dot)
    top:SetTexCoord(0, 1, 0, 0.5)
    top:SetSize(THUMB_W, THUMB_W / 2)
    top:SetPoint("TOP", thumb, "TOP", 0, 0)
    local bottom = thumb:CreateTexture(nil, "OVERLAY")
    bottom:SetTexture(dot)
    bottom:SetTexCoord(0, 1, 0.5, 1)
    bottom:SetSize(THUMB_W, THUMB_W / 2)
    bottom:SetPoint("BOTTOM", thumb, "BOTTOM", 0, 0)
    local mid = thumb:CreateTexture(nil, "OVERLAY")
    mid:SetTexture(Rows.MEDIA .. "Bubble.png")   -- only the white core
    mid:SetTexCoord(0.4, 0.6, 0.4, 0.6)
    mid:SetWidth(THUMB_W)
    mid:SetPoint("TOP", top, "BOTTOM")
    mid:SetPoint("BOTTOM", bottom, "TOP")
    local parts = { top, mid, bottom }
    local function paint(hover)
        local c = hover and C.accent or C.muted
        for _, t in ipairs(parts) do t:SetVertexColor(c[1], c[2], c[3], hover and 0.9 or 1) end
    end
    paint(false)
    bar.cbPaint = paint
    thumb:HookScript("OnEnter", function() paint(true) end)
    thumb:HookScript("OnLeave", function() paint(false) end)
end

local function available()
    return type(CreateScrollBoxListLinearView) == "function"
        and type(CreateDataProvider) == "function"
        and type(ScrollUtil) == "table" and type(ScrollUtil.InitScrollBoxListWithScrollBar) == "function"
        and Compat.HasTemplate("WowScrollBoxList")
        and Compat.HasTemplate("MinimalScrollBar")
        and Compat.HasTemplate("MessengerChatRowBubbleTemplate")
end

local function contentWidth()
    return Rows.ContentWidth(scrollBox:GetWidth())
end

-- Is the list at the end (or has nothing to scroll)?
local function isAtEnd()
    if not scrollBox then return true end
    if scrollBox.HasScrollableExtent and not scrollBox:HasScrollableExtent() then return true end
    if scrollBox.GetScrollPercentage then
        return scrollBox:GetScrollPercentage() >= 0.995
    end
    return true
end

-- smooth = animated scrolling (new message); otherwise jumps straight there (tab
-- switch, list rebuild).
local function scrollToEnd(smooth)
    if scrollBox.ScrollToEnd then
        local noInterp = ScrollBoxConstants and ScrollBoxConstants.NoScrollInterpolation
        if noInterp == nil then noInterp = true end
        scrollBox:ScrollToEnd(not smooth and noInterp or false)
    end
end

------------------------------------------------------------------------
-- Smooth entry: the new row fades in.
-- The item gets _newAt on arrival; the animation only plays if the row is
-- drawn right after (not when scrolling to an old message).
--
-- Alpha only, no Translation: in a burst of messages (dungeon loot)
-- the list recycles frames mid-animation, and an offset that got
-- stuck left bubbles out of place, on top of neighboring rows. Every
-- recycle (Init and frame release) stops the animation and restores the alpha.
------------------------------------------------------------------------
local ENTRY_TIME, ENTRY_WINDOW = 0.25, 1

local function entryAnimation(frame)
    if frame.cbEntry ~= nil then return frame.cbEntry end
    frame.cbEntry = false
    if not frame.CreateAnimationGroup then return false end
    local ok, ag = pcall(function()
        local g = frame:CreateAnimationGroup()
        local show = g:CreateAnimation("Alpha")
        show:SetFromAlpha(0)
        show:SetToAlpha(1)
        show:SetDuration(ENTRY_TIME)
        if show.SetSmoothing then show:SetSmoothing("OUT") end
        if g.SetToFinalAlpha then g:SetToFinalAlpha(true) end
        return g
    end)
    if ok then frame.cbEntry = ag end
    return frame.cbEntry
end

-- Frame back to normal: no animation (playing or paused) and opaque.
local function resetEntry(frame)
    local anim = frame.cbEntry
    if anim then anim:Stop() end
    frame:SetAlpha(1)
end

local function applyEntry(frame, item)
    resetEntry(frame)
    local anim = entryAnimation(frame)
    if not anim then return end
    local at = item._newAt
    if at and ns.db and ns.db.smoothMessages == false then
        item._newAt = nil
        return
    end
    if at then
        item._newAt = nil
        if GetTime() - at <= ENTRY_WINDOW then anim:Play() end
    end
end

function MessageList.Rebuild(keepEnd)
    if not scrollBox then return end
    if keepEnd == nil then keepEnd = isAtEnd() end
    local items
    items, state = Timeline.Build(ns.store, currentTab,
        { exclusiveFilters = ns.db and ns.db.exclusiveFilters == true,
          exclusiveTabs = ns.TabState.ExclusiveTabs(ns.db) })
    provider = CreateDataProvider(items)
    local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
    scrollBox:SetDataProvider(provider, retain)
    if keepEnd then scrollToEnd() end
end

-- Rebuilds on the next frame, merging several requests (resizing makes many).
local function scheduleRebuild()
    if rebuildPending then return end
    rebuildPending = true
    local wasEnd = isAtEnd()
    C_Timer.After(0.05, function()
        rebuildPending = false
        MessageList.Rebuild(wasEnd)
    end)
end

-- Switches the list filter. If the tab being left was at the end, the new one opens at the
-- end; otherwise it returns to where the new tab was left (or to the end).
function MessageList.SetTab(tab)
    if tab == currentTab then return end
    if not scrollBox then
        currentTab = tab
        return
    end
    local atEnd = isAtEnd()
    local pct = scrollBox.GetScrollPercentage and scrollBox:GetScrollPercentage() or 1
    tabState:Leave(currentTab, atEnd, pct)
    currentTab = tab
    local target = tabState:Enter(tab, atEnd)
    MessageList.Rebuild(target == TabState.END)
    if target ~= TabState.END and scrollBox.SetScrollPercentage then
        scrollBox:SetScrollPercentage(target)
    end
end

local function onMessage(msg)
    if not provider then return end
    local new = Timeline.Append(state, msg)
    if #new == 0 then return end
    -- During animated scrolling the position has not reached the end yet; whoever
    -- was following keeps following (burst of messages).
    local now = GetTime()
    local wasEnd = isAtEnd() or now < followUntil
    for _, item in ipairs(new) do item._newAt = now end
    provider:Insert(unpack(new))
    if wasEnd then
        local smooth = not (ns.db and ns.db.smoothMessages == false)
        followUntil = smooth and (now + 0.6) or 0
        scrollToEnd(smooth)
    end
end

local function create(body)
    currentTab = ns.store.activeTab or "GERAL"   -- already validated by the tabs (ENABLE)
    scrollBox = CreateFrame("Frame", nil, body, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    scrollBox:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -(SCROLLBAR_W + 4), 0)

    scrollBar = CreateFrame("EventFrame", nil, body, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)
    local okStyle, errStyle = pcall(styleScrollBar, scrollBar)
    if not okStyle then ns.Debug("barra de rolagem sem estilo: " .. tostring(errStyle)) end

    view = CreateScrollBoxListLinearView(LAYOUT.listPadTop, LAYOUT.listPadBottom,
        LAYOUT.listPadLeft, LAYOUT.listPadRight, 0)

    -- Drawing and measuring run in pcall: a problematic item (e.g. an
    -- unexpected secret value) becomes an empty row without breaking the list.
    -- Frame released by the list (left the screen): no stuck animation.
    if view.SetElementResetter then
        view:SetElementResetter(function(frame)
            pcall(resetEntry, frame)
        end)
    end

    view:SetElementFactory(function(factory, item)
        local def = Rows.Get(item.kind)
        factory(def.template, function(frame, data)
            local ok, err = pcall(def.Init, frame, data)
            if not ok then ns.ReportError(err) end
            pcall(applyEntry, frame, data)
        end)
    end)

    view:SetElementExtentCalculator(function(_, item)
        local width = contentWidth()
        if width <= 0 then return 20 end   -- no layout yet; rebuilt in OnSizeChanged
        local ok, h = pcall(Rows.Get(item.kind).Measure, item, width)
        if ok and type(h) == "number" then return h end
        if not ok then ns.ReportError(h) end
        return 20
    end)

    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
    -- animated scrolling for the mouse wheel too
    if scrollBox.SetInterpolateScroll then pcall(scrollBox.SetInterpolateScroll, scrollBox, true) end
    if scrollBar.SetInterpolateScroll then pcall(scrollBar.SetInterpolateScroll, scrollBar, true) end

    -- Scrolling the General tab = read everything: clears the tab counters.
    local function touched()
        if currentTab == "GERAL" and ns.Tabs.ClearUnread then ns.Tabs.ClearUnread() end
    end
    scrollBox:HookScript("OnMouseWheel", touched)
    local track = scrollBar.Track
    local thumb = track and (track.Thumb or (track.GetThumb and track:GetThumb()))
    for _, f in ipairs({ scrollBar, track, thumb }) do
        if f and f.HookScript then pcall(f.HookScript, f, "OnMouseDown", touched) end
    end

    -- Width changed: heights change; rebuilds the list (debounced).
    lastWidth = scrollBox:GetWidth() or 0
    scrollBox:HookScript("OnSizeChanged", function(_, w)
        if math.abs((w or 0) - lastWidth) >= 1 then
            lastWidth = w or 0
            scheduleRebuild()
        end
    end)

    MessageList.Rebuild(true)
end

function MessageList.GetScrollBox()
    return scrollBox
end

ns.On("MESSAGE_ADDED", onMessage)
ns.On("MESSAGES_TRIMMED", function() MessageList.Rebuild() end)
-- Theme changed: rows repaint when drawn again.
ns.On("THEME_CHANGED", function()
    if scrollBar and scrollBar.cbPaint then scrollBar.cbPaint(false) end
    MessageList.Rebuild()
end)

-- Protected messages recovered after combat change kind and height.
ns.On("MESSAGES_UPDATED", function() MessageList.Rebuild() end)

-- Runs after ingestion (.toc order): the backfill is already in the store.
ns.On("ENABLE", function()
    local body = ns.MainFrame.Get().body
    if available() then
        local ok, err = pcall(create, body)
        if ok then return end
        ns.ReportError(err)
        if scrollBox then scrollBox:Hide() end
        if scrollBar then scrollBar:Hide() end
        scrollBox, provider = nil, nil
    end
    ns.Print(L.SCROLLBOX_MISSING)
    ns.FallbackList.Start(body)
end)
