-- UI/MainFrame.lua
-- Main frame: takes the chat's place, movable by the header and
-- resizable by the grip in the bottom right corner. Position and size
-- live in MessengerChatDB.frame (we do not use Blizzard's layout cache).
--
-- Inner areas (other modules anchor to them):
--   frame.header  - top bar (tabs since Phase 4)
--   frame.body    - message list area
--   frame.footer  - input box area

local _, ns = ...
local Config = ns.Config
local L = ns.L

local MainFrame = {}
ns.MainFrame = MainFrame

local HEADER_HEIGHT = 30
MainFrame.HEADER_HEIGHT = HEADER_HEIGHT
local FOOTER_HEIGHT = 40
local PADDING = 6

local frame

local function savePosition()
    local db = ns.db.frame
    -- Normalizes to BOTTOMLEFT relative to UIParent, regardless of
    -- where the frame was dropped (GetPoint after StartMoving is unstable).
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if not left or not bottom then return end
    -- Coordinates stay in the frame's own units (they already account for its
    -- scale), which are the same ones SetPoint uses in applyLayout.
    db.point, db.relativePoint = "BOTTOMLEFT", "BOTTOMLEFT"
    db.x, db.y = left, bottom
    db.width, db.height = frame:GetWidth(), frame:GetHeight()
end

local leftClamp = 0   -- space reserved on the left (side bar)

local function applyLayout()
    local db = ns.db.frame
    frame:SetScale(db.scale or 1)
    frame:ClearAllPoints()
    local x = db.x
    -- The screen clamp only acts while moving; when positioning from the saved value, the
    -- side bar (outside the window, on the left) could end up off screen.
    if db.point == "BOTTOMLEFT" and db.relativePoint == "BOTTOMLEFT" then
        x = math.max(x, leftClamp)
    end
    frame:SetPoint(db.point, UIParent, db.relativePoint, x, db.y)
    frame:SetSize(db.width, db.height)
end

local function setResizeBounds(f)
    if type(f.SetResizeBounds) == "function" then
        f:SetResizeBounds(Config.FRAME_MIN_WIDTH, Config.FRAME_MIN_HEIGHT,
            Config.FRAME_MAX_WIDTH, Config.FRAME_MAX_HEIGHT)
    else
        -- Old APIs, just in case.
        if f.SetMinResize then f:SetMinResize(Config.FRAME_MIN_WIDTH, Config.FRAME_MIN_HEIGHT) end
        if f.SetMaxResize then f:SetMaxResize(Config.FRAME_MAX_WIDTH, Config.FRAME_MAX_HEIGHT) end
    end
end

local function solidBackdrop(f, bg, border)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end
MainFrame.SolidBackdrop = solidBackdrop

-- Background with outline: fill + border, both 9-slice with the theme's
-- shape (Core/Themes.lua). shape "window" is the window; "small" the input
-- box and the side bar. Without 9-slice in the client, the outline goes away and the
-- background becomes a rectangle.
local SHAPES = {
    window = { fill = "window", border = "windowBorder" },
    small = { fill = "box", border = "boxBorder" },
}

function MainFrame.RoundedBox(f, fill, border, shape)
    local Rows = ns.Rows
    local sh = SHAPES[shape or "small"]
    f.cbFill = Rows.Themed(f, sh.fill, "BACKGROUND")
    f.cbFill:SetAllPoints()
    Rows.Paint(f.cbFill, fill)
    f.cbBorder = Rows.Themed(f, sh.border, "BORDER")
    f.cbBorder:SetAllPoints()
    Rows.Paint(f.cbBorder, border)
end

-- Where the window background starts: below the tabs, or behind them (theme).
local function anchorPanel()
    local top = (ns.theme and ns.theme.panelBehindTabs) and 0 or -(HEADER_HEIGHT + 1)
    for _, tex in ipairs({ frame.cbFill, frame.cbBorder }) do
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, top)
        tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    end
end
MainFrame.PanelTop = function()
    return (ns.theme and ns.theme.panelBehindTabs) and 0 or -(HEADER_HEIGHT + 1)
end

-- Drag by the header (and by the tabs, which pass the drag along).
function MainFrame.StartMove()
    frame:StartMoving()
end

function MainFrame.StopMove()
    frame:StopMovingOrSizing()
    savePosition()
    applyLayout()   -- re-anchors at the normalized point
end

local function create()
    local C = Config.COLORS
    frame = CreateFrame("Frame", ns.GlobalName("Frame"), UIParent)
    frame:SetFrameStrata("LOW")       -- same strata as the native chat
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    setResizeBounds(frame)
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    MainFrame.RoundedBox(frame,
        { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha },
        C.frameBorder, "window")

    -- Header (drag handle)
    -- No background of its own. In the Moderno theme the window background starts right
    -- below it ("floating" tabs on top); in Minimal it goes behind.
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT)
    anchorPanel()
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", MainFrame.StartMove)
    header:SetScript("OnDragStop", MainFrame.StopMove)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 10, 0)
    title:SetText(L.TITLE)
    header.title = title

    -- Footer (EditBox)
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", PADDING, PADDING)
    footer:SetPoint("BOTTOMRIGHT", -PADDING - 14, PADDING) -- room for the grip
    footer:SetHeight(FOOTER_HEIGHT - PADDING)

    -- Body (list)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", PADDING, -PADDING)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, FOOTER_HEIGHT + PADDING)

    -- Resize grip
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -5, 5)
    -- Two subtle strokes (Media/Grip.png) in place of Blizzard's grip.
    grip.tex = grip:CreateTexture(nil, "ARTWORK")
    grip.tex:SetAllPoints()
    grip.tex:SetTexture(ns.Rows.MEDIA .. "Grip.png")
    local function paintGrip(hover)
        local c = hover and C.accent or C.muted
        grip.tex:SetVertexColor(c[1], c[2], c[3], hover and 1 or 0.6)
    end
    paintGrip(false)
    grip.Paint = paintGrip
    grip:SetScript("OnEnter", function() paintGrip(true) end)
    grip:SetScript("OnLeave", function() paintGrip(false) end)
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        savePosition()
        applyLayout()
    end)
    -- While resizing, the list needs to know the new width.
    frame:SetScript("OnSizeChanged", function(_, w, h)
        ns.Fire("FRAME_RESIZED", w, h)
    end)

    frame.header, frame.body, frame.footer, frame.grip = header, body, footer, grip
    MainFrame.frame = frame
    applyLayout()
    frame:Hide()
    ns.Fire("FRAME_CREATED", frame)
end

function MainFrame.Get()
    if not frame then create() end
    return frame
end

function MainFrame.Show() MainFrame.Get():Show() end
function MainFrame.Hide() if frame then frame:Hide() end end

-- Reapplies the frame's appearance options (background opacity).
function MainFrame.ApplyAppearance()
    if not frame then return end
    local C = Config.COLORS
    ns.Rows.Paint(frame.cbFill, { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha })
    ns.Rows.Paint(frame.cbBorder, C.frameBorder)
    anchorPanel()
    if frame.grip and frame.grip.Paint then frame.grip.Paint(false) end
end

ns.On("THEME_CHANGED", function() MainFrame.ApplyAppearance() end)

-- The side bar sits outside the window, on the left: the screen limit
-- takes it into account so it does not go past the edge.
function MainFrame.SetLeftClamp(width)
    leftClamp = width or 0
    if not frame then return end
    if frame.SetClampRectInsets then frame:SetClampRectInsets(-leftClamp, 0, 0, 0) end
    applyLayout()
end

function MainFrame.ResetLayout()
    local d = Config.defaults.frame
    local db = ns.db.frame
    for k, v in pairs(d) do db[k] = v end
    if frame then applyLayout() end
end

-- Creates the frame before NativeChat.SetEnabled (which also runs on ENABLE),
-- since the EditBox needs something to anchor to.
ns.On("DB_READY", function() MainFrame.Get() end)
