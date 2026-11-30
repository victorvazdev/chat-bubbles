-- UI/SideBar.lua
-- Side bar to the left of the window with the buttons Blizzard's chat
-- has on its side: Social (online friends / quick join), Channels and voice
-- (with deafen/mute while in a voice channel), text-to-speech and the
-- chat menu (emotes, languages, commands).
--
-- Same technique as the input box: the ORIGINAL buttons are
-- reparented to the bar (SetParent/SetPoint, no script replaced),
-- so counters, menus and voice keep running Blizzard's code. When
-- going back to the native chat (/mc native) or turning the option off, everything goes
-- back to its original parent and position.

local _, ns = ...
local Compat, Config = ns.Compat, ns.Config

local SideBar = {}
ns.SideBar = SideBar

local WIDTH, PAD, GAP, OFFSET = 40, 6, 4, 4

-- Top to bottom; the chat menu stays at the bottom, as in the original.
local TOP_BUTTONS = {
    "QuickJoinToastButton",
    "ChatFrameChannelButton",
    "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton",
    "TextToSpeechButtonFrame",
}
local BOTTOM_BUTTONS = { "ChatFrameMenuButton" }

local bar
local owned = {}     -- button -> { parent, points, strata, level } (in the bar now)
local originals = {} -- button -> original place, captured on first adoption
local hooked = {}
local attached = false
-- > 0 while we ourselves move the buttons (hooks ignore it). A counter
-- and not a boolean: SetParent fires OnShow, which can re-enter Layout.
local laying = 0

local function quietly(fn, ...)
    laying = laying + 1
    local ok, err = pcall(fn, ...)
    laying = laying - 1
    if not ok then ns.ReportError(err) end
end

function SideBar.Owns(frame)
    return attached and owned[frame] ~= nil
end

function SideBar.IsMouseOver()
    return bar ~= nil and bar:IsVisible() and bar:IsMouseOver()
end

function SideBar.Width()
    return WIDTH + OFFSET
end

local function each(fn)
    for _, list in ipairs({ TOP_BUTTONS, BOTTOM_BUTTONS }) do
        for _, name in ipairs(list) do
            local b = _G[name]
            if b then fn(b, name) end
        end
    end
end

-- Stacks the visible buttons. The voice ones only show in a voice channel
-- (Blizzard calls Show/Hide on them), so the layout is redone in OnShow.
function SideBar.Layout()
    if not attached or not bar then return end
    if Compat.InCombat() then
        Compat.RunOutOfCombat("sidebar-layout", SideBar.Layout)
        return
    end
    quietly(function()
    local y = -PAD
    for _, name in ipairs(TOP_BUTTONS) do
        local b = _G[name]
        if b and owned[b] then
            b:ClearAllPoints()
            b:SetPoint("TOP", bar, "TOP", 0, y)
            if b:IsShown() and (b:GetHeight() or 0) > 0 then
                y = y - b:GetHeight() - GAP
            end
        end
    end
    y = PAD
    for i = #BOTTOM_BUTTONS, 1, -1 do
        local b = _G[BOTTOM_BUTTONS[i]]
        if b and owned[b] then
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", bar, "BOTTOM", 0, y)
            if b:IsShown() then y = y + (b:GetHeight() or 0) + GAP end
        end
    end
    end)
end

local function installHooks(b)
    if hooked[b] then return end
    hooked[b] = true
    -- Blizzard repositions/reparents some of these buttons (e.g. when joining
    -- a voice channel); we put them back in the bar.
    hooksecurefunc(b, "SetParent", function(f, parent)
        if not attached or not owned[f] or laying > 0 or parent == bar then return end
        owned[f].parent = parent
        if not (Compat.IsProtected(f) and Compat.InCombat()) then
            quietly(f.SetParent, f, bar)
            SideBar.Layout()
        end
    end)
    local function reanchor(f)
        if attached and owned[f] and laying == 0 then SideBar.Layout() end
    end
    hooksecurefunc(b, "SetPoint", reanchor)
    hooksecurefunc(b, "SetAllPoints", reanchor)
    -- While the button is in the bar, it stays visible and clickable even if
    -- another chat addon tries to blank it (EllesmereUI Chat calls SetAlpha(0)
    -- and EnableMouse(false) on these buttons).
    hooksecurefunc(b, "SetAlpha", function(f, a)
        if attached and owned[f] and laying == 0 and type(a) == "number" and a < 1 then
            quietly(f.SetAlpha, f, 1)
        end
    end)
    hooksecurefunc(b, "EnableMouse", function(f, on)
        if attached and owned[f] and laying == 0 and not on then
            quietly(f.EnableMouse, f, true)
        end
    end)
    b:HookScript("OnShow", function() if laying == 0 then SideBar.Layout() end end)
    b:HookScript("OnHide", function() if laying == 0 then SideBar.Layout() end end)
end

local function adopt(b)
    if owned[b] then return end
    if Compat.IsProtected(b) and Compat.InCombat() then
        Compat.RunOutOfCombat("sidebar-attach", SideBar.Attach)
        return
    end
    -- If the native chat had already hidden the button, the original parent is stored there.
    local info = ns.NativeChat.Unstash(b)
    -- The original place is stored only the first time in the session: on
    -- later times the button may be coming from an earlier cycle of the bar.
    if not originals[b] then
        local points = {}
        for i = 1, b:GetNumPoints() do points[i] = { b:GetPoint(i) } end
        originals[b] = {
            parent = info and info.parent or b:GetParent(),
            strata = info and info.strata or b:GetFrameStrata(),
            level = info and info.level or b:GetFrameLevel(),
            points = points,
            alpha = b:GetAlpha(),
            mouse = b.IsMouseEnabled and b:IsMouseEnabled(),
            fixedStrata = b.HasFixedFrameStrata and b:HasFixedFrameStrata(),
            fixedLevel = b.HasFixedFrameLevel and b:HasFixedFrameLevel(),
        }
    end
    owned[b] = originals[b]
    installHooks(b)
    quietly(function()
        -- Another chat addon (e.g. EllesmereUI Chat) may have locked the
        -- strata/level, or left the button transparent or unclickable.
        if b.SetFixedFrameStrata then b:SetFixedFrameStrata(false) end
        if b.SetFixedFrameLevel then b:SetFixedFrameLevel(false) end
        b:SetParent(bar)
        b:SetFrameStrata(bar:GetFrameStrata())
        b:SetFrameLevel(bar:GetFrameLevel() + 2)
        b:SetAlpha(1)
        b:EnableMouse(true)
    end)
end

local function release(b, info)
    if Compat.IsProtected(b) and Compat.InCombat() then
        Compat.RunOutOfCombat("sidebar-detach", SideBar.Detach)
        return false
    end
    quietly(function()
        b:SetParent(info.parent or UIParent)
        if info.strata then b:SetFrameStrata(info.strata) end
        if info.level then b:SetFrameLevel(info.level) end
        b:ClearAllPoints()
        for _, p in ipairs(info.points) do pcall(b.SetPoint, b, unpack(p)) end
        if info.alpha then b:SetAlpha(info.alpha) end
        if info.mouse ~= nil then b:EnableMouse(info.mouse) end
        if info.fixedStrata and b.SetFixedFrameStrata then b:SetFixedFrameStrata(true) end
        if info.fixedLevel and b.SetFixedFrameLevel then b:SetFixedFrameLevel(true) end
    end)
    return true
end

local function create()
    local main = ns.MainFrame.Get()
    local C = Config.COLORS
    bar = CreateFrame("Frame", ns.GlobalName("SideBar"), main)
    bar:SetWidth(WIDTH)
    -- from the window's top edge (below the tabs) to the bottom
    bar:SetPoint("TOPRIGHT", main, "TOPLEFT", -OFFSET, ns.MainFrame.PanelTop())
    bar:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -OFFSET, 0)
    ns.MainFrame.RoundedBox(bar,
        { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha },
        C.frameBorder)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", ns.MainFrame.StartMove)
    bar:SetScript("OnDragStop", ns.MainFrame.StopMove)
    bar:Hide()
end

function SideBar.ApplyAppearance()
    if not bar then return end
    local C = Config.COLORS
    ns.Rows.Paint(bar.cbFill, { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha })
    ns.Rows.Paint(bar.cbBorder, C.frameBorder)
    -- aligned to the top of the window background (changes with the theme)
    local main = ns.MainFrame.Get()
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", main, "TOPLEFT", -OFFSET, ns.MainFrame.PanelTop())
    bar:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -OFFSET, 0)
end

ns.On("THEME_CHANGED", function() SideBar.ApplyAppearance() end)

function SideBar.Attach()
    if not ns.db.sideBar then return end
    if not bar then create() end
    attached = true
    each(adopt)
    bar:Show()
    ns.MainFrame.SetLeftClamp(SideBar.Width())
    SideBar.Layout()
end

function SideBar.Detach()
    if not attached and not next(owned) then return end
    -- Turns off before giving back: giving a button back fires OnShow/SetPoint,
    -- and with the bar still "active" the hooks would pull it back in.
    attached = false
    if bar then bar:Hide() end
    ns.MainFrame.SetLeftClamp(0)
    local list = {}
    for b, info in pairs(owned) do list[#list + 1] = { b, info } end
    for _, e in ipairs(list) do
        if release(e[1], e[2]) then owned[e[1]] = nil end
    end
    -- a protected one in combat stays in `owned`; release already scheduled another
    -- Detach for after combat
end

-- Option turned on/off in the options panel.
function SideBar.Apply()
    if not ns.NativeChat.IsHidden() then return end
    if ns.db.sideBar then
        SideBar.Attach()
    else
        SideBar.Detach()
        ns.NativeChat.Apply()   -- the buttons go back to being hidden
    end
end

-- Only exists in the addon's mode: with the native chat shown, the buttons stay
-- in their own place.
ns.On("NATIVE_TOGGLED", function(nativeShown)
    if nativeShown then SideBar.Detach() else SideBar.Attach() end
end)
