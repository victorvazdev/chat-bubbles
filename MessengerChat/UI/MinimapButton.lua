-- UI/MinimapButton.lua
-- Round button on the minimap edge (classic minimap button look): click opens
-- the options, right-click hides it, drag moves it around the edge. The position is an angle in
-- MessengerChatDB.minimap.angle; the "minimapButton" option shows or hides it.

local _, ns = ...
local L = ns.L

local MinimapButton = {}
ns.MinimapButton = MinimapButton

-- Offset from the minimap center for an angle (degrees, 0 = right, counter-
-- clockwise). On square minimaps the button follows the square's edge.
function MinimapButton.Offset(angle, radius, square)
    local a = math.rad(angle)
    local x, y = math.cos(a), math.sin(a)
    if square then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
        -- corners slightly inside, like the round case
        local len = math.sqrt(x * x + y * y)
        if len > 1.3 then x, y = x * 1.3 / len, y * 1.3 / len end
    end
    return x * radius, y * radius
end

if not ns.On then return end

local button

local function isSquare()
    return type(GetMinimapShape) == "function" and GetMinimapShape() == "SQUARE"
end

local function place()
    if not button then return end
    local radius = (Minimap:GetWidth() or 140) / 2 + 5
    local x, y = MinimapButton.Offset(ns.db.minimap.angle or 225, radius, isSquare())
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- Angle from the minimap center to the cursor.
local function cursorAngle()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    return math.deg(math.atan2(cy - my, cx - mx)) % 360
end

local function showTooltip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L.TITLE, 1, 1, 1)
    GameTooltip:AddLine(L.MINIMAP_CLICK, 0.9, 0.9, 0.9)
    GameTooltip:AddLine(L.MINIMAP_RIGHT, 0.9, 0.9, 0.9)
    GameTooltip:AddLine(L.MINIMAP_DRAG, 0.9, 0.9, 0.9)
    GameTooltip:Show()
end

local function create()
    if button or not Minimap then return end
    button = CreateFrame("Button", ns.GlobalName("MinimapButton"), Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.Rows.MEDIA .. "Logo.png")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            -- hides it; the option in /mc config brings it back
            ns.db.minimap.show = false
            MinimapButton.Apply()
            if GameTooltip then GameTooltip:Hide() end
            if ns.Options.Refresh then pcall(ns.Options.Refresh) end
            ns.Print(L.MINIMAP_HIDDEN)
            return
        end
        ns.Options.Toggle()
    end)
    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    button:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 8, -7) end)
    button:SetScript("OnMouseUp", function() icon:SetPoint("TOPLEFT", 7, -6) end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        if GameTooltip then GameTooltip:Hide() end
        self:SetScript("OnUpdate", function()
            ns.db.minimap.angle = cursorAngle()
            place()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
        icon:SetPoint("TOPLEFT", 7, -6)
    end)
    place()
end

-- Shows or hides it according to the option.
function MinimapButton.Apply()
    if ns.db.minimap.show then
        create()
        if button then
            place()
            button:Show()
        end
    elseif button then
        button:Hide()
    end
end

ns.On("ENABLE", function()
    local ok, err = pcall(MinimapButton.Apply)
    if not ok then ns.ReportError(err) end
end)
