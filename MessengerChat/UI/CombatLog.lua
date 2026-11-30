-- UI/CombatLog.lua
-- "Combat" tab: shows Blizzard's combat log window
-- (ChatFrame2, with the CombatLogQuickButtonFrame_Custom filter bar)
-- inside our frame's body.
--
-- The combat log does not go through our list (the volume is huge and it
-- has its own filters): the ORIGINAL frames are reparented here
-- while the tab is open, like the input box and the side bar.
-- When leaving the tab (or with /mc native) everything goes back and the native
-- chat hides them again.

local _, ns = ...
local Compat = ns.Compat

local CombatLog = {}
ns.CombatLog = CombatLog

CombatLog.TAB = "COMBATE"

local QUICK_H = 24
local container
local owned = {}        -- frame -> { parent, points, strata, level, shown }
local hooked = {}
local active = false
local busy = 0          -- > 0 while we ourselves are changing things (hooks ignore it)

local function quietly(fn, ...)
    busy = busy + 1
    local ok, err = pcall(fn, ...)
    busy = busy - 1
    if not ok then ns.ReportError(err) end
end

local function logFrame() return _G.ChatFrame2 end
local function quickBar() return _G.CombatLogQuickButtonFrame_Custom end

function CombatLog.Owns(frame)
    return active and owned[frame] ~= nil
end

function CombatLog.Available()
    return logFrame() ~= nil
end

-- The combat log is a Blizzard addon loaded on demand.
local function ensureLoaded()
    if quickBar() then return end
    local load = Compat.Resolve("C_AddOns.LoadAddOn", "LoadAddOn")
    if load then pcall(load, "Blizzard_CombatLog") end
end

local function layout()
    if not active then return end
    local log, bar = logFrame(), quickBar()
    quietly(function()
        local top = container
        if bar and owned[bar] then
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
            bar:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
            bar:SetHeight(QUICK_H)
            top = bar
        end
        if log and owned[log] then
            log:ClearAllPoints()
            log:SetPoint("TOPLEFT", top, top == container and "TOPLEFT" or "BOTTOMLEFT", 0, -2)
            log:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
        end
    end)
end

local function installHooks(f)
    if hooked[f] then return end
    hooked[f] = true
    -- Blizzard's dock repositions/hides the window (it is not the dock's
    -- selected window); while the tab is open, we put it back.
    hooksecurefunc(f, "SetPoint", function()
        if active and owned[f] and busy == 0 then layout() end
    end)
    hooksecurefunc(f, "SetParent", function(_, parent)
        if not active or not owned[f] or busy > 0 or parent == container then return end
        owned[f].parent = parent
        quietly(f.SetParent, f, container)
        layout()
    end)
    hooksecurefunc(f, "Hide", function()
        if active and owned[f] and busy == 0 then
            C_Timer.After(0, function()
                if active and owned[f] then quietly(f.Show, f) end
            end)
        end
    end)
end

local function adopt(f)
    if not f or owned[f] then return end
    -- hidden by the native chat: the original parent is stored there
    local info = ns.NativeChat.Unstash(f)
    local points = {}
    for i = 1, f:GetNumPoints() do points[i] = { f:GetPoint(i) } end
    owned[f] = {
        parent = info and info.parent or f:GetParent(),
        strata = info and info.strata or f:GetFrameStrata(),
        level = info and info.level or f:GetFrameLevel(),
        points = points,
        shown = f:IsShown(),
    }
    installHooks(f)
    quietly(function()
        f:SetParent(container)
        f:SetFrameStrata(container:GetFrameStrata())
        f:SetFrameLevel(container:GetFrameLevel() + 2)
        f:Show()
    end)
end

local function release(f, info)
    quietly(function()
        f:SetParent(info.parent or UIParent)
        if info.strata then f:SetFrameStrata(info.strata) end
        if info.level then f:SetFrameLevel(info.level) end
        f:ClearAllPoints()
        for _, p in ipairs(info.points) do pcall(f.SetPoint, f, unpack(p)) end
        if not info.shown then f:Hide() end
    end)
end

local function create()
    local main = ns.MainFrame.Get()
    container = CreateFrame("Frame", ns.GlobalName("CombatLog"), main.body)
    container:SetAllPoints(main.body)
    container:SetFrameLevel(main.body:GetFrameLevel() + 10)
    container:Hide()
    -- dragging and the mouse wheel stay with Blizzard's window
end

function CombatLog.Show()
    if active or not ns.NativeChat.IsHidden() then return end
    ensureLoaded()
    if not logFrame() then return end
    if not container then create() end
    active = true
    container:Show()
    adopt(logFrame())
    adopt(quickBar())
    layout()
end

function CombatLog.Hide()
    if not active then return end
    active = false
    local list = {}
    for f, info in pairs(owned) do list[#list + 1] = { f, info } end
    for _, e in ipairs(list) do
        release(e[1], e[2])
        owned[e[1]] = nil
    end
    if container then container:Hide() end
    -- back into the native chat's hiding place
    if ns.NativeChat.IsHidden() then ns.NativeChat.Apply() end
end

-- Called by the tabs on every switch.
function CombatLog.OnTab(tab)
    if tab == CombatLog.TAB then CombatLog.Show() else CombatLog.Hide() end
end

ns.On("NATIVE_TOGGLED", function(nativeShown)
    if nativeShown then
        CombatLog.Hide()
    elseif ns.store and ns.store.activeTab == CombatLog.TAB then
        CombatLog.Show()
    end
end)

-- Saved tab was Combat: open it once everything is built.
ns.On("ENABLE", function()
    if ns.store.activeTab == CombatLog.TAB then
        C_Timer.After(0, function() CombatLog.OnTab(ns.store.activeTab) end)
    end
end)
