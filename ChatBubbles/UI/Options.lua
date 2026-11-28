-- UI/Options.lua
-- Options built from Config.OPTIONS inside the game's native panel
-- (Options > AddOns > Chat Bubbles); /cb config opens it directly. Only
-- on a client without the Settings API do the options open in their own window.
-- Every change applies immediately and is stored in ChatBubblesDB.
--
-- Our own controls (slider and plain checkbox) so we do not depend
-- on option templates that change between client versions; only
-- UICheckButtonTemplate, UIPanelButtonTemplate and UIPanelCloseButton, which
-- have existed for many versions (with checks).

local _, ns = ...
local Compat, Config, Rows = ns.Compat, ns.Config, ns.Rows
local L = ns.L

local Options = {}
ns.Options = Options

local WIDTH, PAD, ROW_SLIDER, ROW_CHECK = 380, 16, 42, 26
local controls = {}

------------------------------------------------------------------------
-- Applying changes
------------------------------------------------------------------------
local pendingApply = {}
local applyScheduled = false

local APPLIERS = {
    fonts = function()
        Rows.BumpFonts()
        if ns.Tabs.ApplyFonts then ns.Tabs.ApplyFonts() end
        if ns.EditBox.ApplyFonts then ns.EditBox.ApplyFonts() end
        ns.MessageList.Rebuild()
    end,
    background = function()
        ns.MainFrame.ApplyAppearance()
        ns.SideBar.ApplyAppearance()
    end,
    sidebar = function() ns.SideBar.Apply() end,
    tabs = function() ns.Tabs.Rebuild() end,
    theme = function()
        ns.Themes.Apply()      -- also suggests the theme's opacity
        Options.Refresh()
    end,
    list = function() ns.MessageList.Rebuild() end,
    fade = function() ns.Fade.Apply() end,
    history = function() ns.store:SetLimit(ns.db.historyLimit) end,
    none = function() end,
}

-- Merges the changes of a slider drag: rebuilding the list on every slider
-- step would be heavy.
local function scheduleApply(kind)
    pendingApply[kind] = true
    if applyScheduled then return end
    applyScheduled = true
    C_Timer.After(0.15, function()
        applyScheduled = false
        local todo = pendingApply
        pendingApply = {}
        for k in pairs(todo) do
            local ok, err = pcall(APPLIERS[k])
            if not ok then ns.ReportError(err) end
        end
    end)
end

local function formatValue(opt, v)
    if opt.percent then return math.floor(v * 100 + 0.5) .. "%" end
    if opt.suffix then return v .. opt.suffix end
    return tostring(v)
end

------------------------------------------------------------------------
-- Controls
------------------------------------------------------------------------
local function label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetText(text)
    fs:SetJustifyH("LEFT")
    return fs
end

local function makeSlider(parent, opt)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(WIDTH - 2 * PAD, ROW_SLIDER)
    row.title = label(row, L["OPT_" .. opt.key])
    row.title:SetPoint("TOPLEFT", 0, 0)
    row.value = label(row, "")
    row.value:SetPoint("TOPRIGHT", 0, 0)

    local s = CreateFrame("Slider", nil, row, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(14)
    s:SetPoint("BOTTOMLEFT", 0, 6)
    s:SetPoint("BOTTOMRIGHT", 0, 6)
    s:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", insets = { left = 0, right = 0, top = 5, bottom = 5 } })
    s:SetBackdropColor(0.25, 0.27, 0.30, 1)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(opt.min, opt.max)
    s:SetValueStep(opt.step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    -- No mouse wheel: inside the scroll area, turning the wheel with the
    -- cursor over a slider changed the value by accident instead of scrolling.
    if s.EnableMouseWheel then s:EnableMouseWheel(false) end
    s:SetScript("OnValueChanged", function(_, value)
        if row.updating then return end
        local v = Config.SetOption(ns.db, opt, value)
        row.value:SetText(formatValue(opt, v))
        scheduleApply(opt.apply)
    end)

    function row.Refresh()
        local v = Config.GetOption(ns.db, opt)
        row.updating = true
        s:SetValue(v)
        row.updating = false
        row.value:SetText(formatValue(opt, v))
    end
    return row
end

local function makeCheck(parent, opt)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(WIDTH - 2 * PAD, ROW_CHECK)
    local template = Compat.HasTemplate("UICheckButtonTemplate") and "UICheckButtonTemplate" or nil
    local cb = CreateFrame("CheckButton", nil, row, template)
    cb:SetSize(24, 24)
    cb:SetPoint("LEFT", -4, 0)
    if not template then
        cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    row.title = label(row, L["OPT_" .. opt.key])
    row.title:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    row.title:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.title:SetWordWrap(false)   -- narrow column: truncates with "..." instead of wrapping
    cb:SetScript("OnClick", function(self)
        Config.SetOption(ns.db, opt, self:GetChecked() == true)
        scheduleApply(opt.apply)
    end)
    function row.Refresh()
        cb:SetChecked(Config.GetOption(ns.db, opt) == true)
    end
    return row
end

local function makeButton(parent, text, onClick)
    local template = Compat.HasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil
    local b = CreateFrame("Button", nil, parent, template)
    b:SetSize(110, 22)
    b:SetText(text)
    if not template then
        b:SetNormalFontObject("GameFontHighlightSmall")
        ns.MainFrame.SolidBackdrop(b, { 0.2, 0.22, 0.25, 1 }, { 0.4, 0.42, 0.45, 1 })
    end
    b:SetScript("OnClick", onClick)
    return b
end

-- Selector with one button per option (themes). The chosen option's button keeps
-- its highlight locked.
-- Theme selector: one card per option, with the theme preview (image in
-- Media/Themes) and the button with the name below. Clicking the image or the button
-- picks it; the chosen card gets a light frame.
local PREVIEW_W, PREVIEW_H = 176, 88      -- 512x256 images (2:1)
local CHOICE_H = 18 + PREVIEW_H + 6 + 22 + 8

local function makeChoice(parent, opt)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(WIDTH - 2 * PAD, CHOICE_H)
    row.title = label(row, L["OPT_" .. opt.key])
    row.title:SetPoint("TOPLEFT", 0, 0)
    local cards = {}
    local function choose(value)
        if Config.GetOption(ns.db, opt) == value then return end
        Config.SetOption(ns.db, opt, value)
        row.Refresh()
        scheduleApply(opt.apply)
    end
    for i, value in ipairs(opt.choices) do
        local theme = ns.Themes.Get(value)
        local card = CreateFrame("Button", nil, row, "BackdropTemplate")
        card:SetSize(PREVIEW_W + 6, PREVIEW_H + 6)
        card:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (PREVIEW_W + 18), -18)
        if card.SetBackdrop then
            card:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
        end
        card.img = card:CreateTexture(nil, "ARTWORK")
        card.img:SetPoint("TOPLEFT", 3, -3)
        card.img:SetPoint("BOTTOMRIGHT", -3, 3)
        if theme.preview then
            card.img:SetTexture(Rows.MEDIA .. "Themes\\" .. theme.preview .. ".png")
        else
            card.img:SetColorTexture(0.1, 0.1, 0.1, 1)
        end
        card:SetScript("OnClick", function() choose(value) end)
        card:SetScript("OnEnter", function() card.hover = true; row.Refresh() end)
        card:SetScript("OnLeave", function() card.hover = false; row.Refresh() end)

        local b = makeButton(row, ns.Themes.Label(value), function() choose(value) end)
        b:SetWidth(PREVIEW_W + 6)
        b:SetPoint("TOP", card, "BOTTOM", 0, -6)
        card.button = b
        card.value = value
        cards[i] = card
    end
    function row.Refresh()
        local current = Config.GetOption(ns.db, opt)
        for _, card in ipairs(cards) do
            local selected = card.value == current
            if card.SetBackdropBorderColor then
                if selected then
                    card:SetBackdropBorderColor(1, 0.82, 0, 1)        -- gold, like the titles
                elseif card.hover then
                    card:SetBackdropBorderColor(1, 1, 1, 0.5)
                else
                    card:SetBackdropBorderColor(1, 1, 1, 0.12)
                end
            end
            card.img:SetAlpha(selected and 1 or 0.7)
            local b = card.button
            if selected then b:LockHighlight() else b:UnlockHighlight() end
            local fs = b.GetFontString and b:GetFontString()
            if fs then
                if selected then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(1, 0.82, 0) end
            end
        end
    end
    return row
end


------------------------------------------------------------------------
-- Content (built in the native panel; in its own window only if the client
-- lacks the Settings API)
------------------------------------------------------------------------
-- Layout of the sections:
-- a single column (sections one below the other); the panel scrolls if
-- height runs out.
local SECTIONS = {
    { title = "SECTION_LOOK", keys = { "theme", "fontSize", "modernFont", "bgAlpha", "bubbleWidth", "sideBar" } },
    { title = "SECTION_TABS", keys = { "tab_COMBATE", "tab_LOCAL", "tab_GUILDA", "tab_GRUPO",
        "tab_SUSSURROS", "autoWhisperTabs", "tab_CANAIS", "tab_LOG" } },
    { title = "SECTION_FADE", keys = { "fadeWhenIdle", "fadeAlpha", "fadeDelay" } },
    { title = "SECTION_HISTORY", keys = { "historyLimit", "persistHistory", "persistCount" } },
}

function Options.Refresh()
    for _, c in ipairs(controls) do c.Refresh() end
end

local function restoreDefaults()
    for _, opt in ipairs(Config.OPTIONS) do
        local node = Config.defaults
        for _, k in ipairs(opt.path) do node = node[k] end
        Config.SetOption(ns.db, opt, node)
        scheduleApply(opt.apply)
    end
    Options.Refresh()
end

local COL_MIN, COL_MAX = 260, 520
local BOX_PAD_X, BOX_PAD_Y = 14, 10   -- inner padding of each section box
local HEAD_H, SECTION_GAP = 20, 16

-- Section box in the style of Questie's options (AceGUI "inline"
-- group): translucent dark background with Blizzard's tooltip border.
local function makeBox(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if box.SetBackdrop then
        box:SetBackdrop({
            bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 3, right = 3, top = 5, bottom = 3 },
        })
        box:SetBackdropColor(0.1, 0.1, 0.1, 0.5)
        box:SetBackdropBorderColor(0.4, 0.4, 0.4)
    end
    return box
end

-- Box and control widths follow the available space (Blizzard's
-- panel changes with the resolution and the UI scale).
local function layoutBoxes(parent, boxes, left)
    local boxW = math.floor((parent:GetWidth() or 0) - 2 * left)
    local colW = boxW - 2 * BOX_PAD_X
    if colW > COL_MAX then colW = COL_MAX end
    if colW < COL_MIN then colW = COL_MIN end
    for _, box in ipairs(boxes) do
        box:SetWidth(colW + 2 * BOX_PAD_X)
        for _, row in ipairs(box.rows) do row:SetWidth(colW) end
    end
end

local function rowHeight(opt)
    if opt.kind == "check" then return ROW_CHECK end
    if opt.kind == "choice" then return CHOICE_H end
    return ROW_SLIDER
end

-- Section title + box with background. Returns the box and the y right below.
local function section(parent, title, left, y)
    local head = label(parent, title, "GameFontNormal")
    head:SetPoint("TOPLEFT", left + 4, y)
    local box = makeBox(parent)
    box:SetPoint("TOPLEFT", left, y - HEAD_H)
    box.rows = {}
    return box, y - HEAD_H
end

-- Builds everything in `parent` starting at (left, top). Returns width and height.
local function buildContent(parent, left, top)
    local boxes = {}
    local y = top
    for _, sec in ipairs(SECTIONS) do
        local box, boxTop = section(parent, L[sec.title], left, y)
        local inner = -BOX_PAD_Y
        for _, key in ipairs(sec.keys) do
            local opt = Config.Option(key)
            local row
            if opt.kind == "check" then
                row = makeCheck(box, opt)
            elseif opt.kind == "choice" then
                row = makeChoice(box, opt)
            else
                row = makeSlider(box, opt)
            end
            row:SetPoint("TOPLEFT", box, "TOPLEFT", BOX_PAD_X, inner)
            box.rows[#box.rows + 1] = row
            controls[#controls + 1] = row
            inner = inner - rowHeight(opt)
        end
        local h = -inner + BOX_PAD_Y - 4
        box:SetHeight(h)
        boxes[#boxes + 1] = box
        y = boxTop - h - SECTION_GAP
    end

    -- Chat buttons, also in a box.
    local box, boxTop = section(parent, L.SECTION_CHAT, left, y)
    local actions = {
        { L.BTN_NATIVE, function() ns.NativeChat.Toggle() end },
        { L.BTN_RESET, function()
            ns.MainFrame.ResetLayout()
            ns.Print(L.RESET_DONE)
        end },
        { L.BTN_DEFAULTS, restoreDefaults },
    }
    local prev
    for _, a in ipairs(actions) do
        local b = makeButton(box, a[1], a[2])
        b:SetWidth(160)
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", 8, 0)
        else
            b:SetPoint("TOPLEFT", box, "TOPLEFT", BOX_PAD_X, -BOX_PAD_Y - 2)
        end
        prev = b
    end
    local h = 22 + 2 * BOX_PAD_Y + 4
    box:SetHeight(h)
    boxes[#boxes + 1] = box
    y = boxTop - h

    local function relayout() layoutBoxes(parent, boxes, left) end
    relayout()
    parent:HookScript("OnSizeChanged", relayout)
    return COL_MAX + 2 * BOX_PAD_X, top - y
end

------------------------------------------------------------------------
-- Panel in Options > AddOns
------------------------------------------------------------------------
local category, panel, window

local function createPanel()
    if type(Settings) ~= "table" or type(Settings.RegisterCanvasLayoutCategory) ~= "function"
        or type(Settings.RegisterAddOnCategory) ~= "function" then
        return false
    end
    panel = CreateFrame("Frame")
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(Rows.MEDIA .. "Logo.png")
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", 14, -8)
    local title = label(panel, L.TITLE, "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, -6)
    local desc = label(panel, L.OPTIONS_DESC)
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)

    -- Content in a scroll area (the panel height varies with the
    -- resolution; in a single column the options may not fit).
    local template = (Compat.HasTemplate("ScrollFrameTemplate") and "ScrollFrameTemplate")
        or (Compat.HasTemplate("UIPanelScrollFrameTemplate") and "UIPanelScrollFrameTemplate") or nil
    local scroll = CreateFrame("ScrollFrame", nil, panel, template)
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -64)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(COL_MAX + 32, 10)
    scroll:SetScrollChild(content)
    local _, height = buildContent(content, 16, -8)
    content:SetHeight(height + 16)
    scroll:HookScript("OnSizeChanged", function(_, w) content:SetWidth(w or 0) end)
    if not template then
        -- no template: scrolls only with the mouse wheel
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local max = self:GetVerticalScrollRange() or 0
            local v = math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40))
            self:SetVerticalScroll(v)
        end)
    end
    panel:SetScript("OnShow", Options.Refresh)
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, L.TITLE)
    if not ok or not cat then return false end
    pcall(Settings.RegisterAddOnCategory, cat)
    category = cat
    return true
end

-- Fallback: own window (client without Settings).
local function createWindow()
    local C = Config.COLORS
    window = CreateFrame("Frame", ns.GlobalName("Options"), UIParent, "BackdropTemplate")
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    if window.SetDontSavePosition then window:SetDontSavePosition(true) end
    ns.MainFrame.SolidBackdrop(window, { 0.08, 0.08, 0.08, 0.97 }, C.editBorder)
    window:SetPoint("CENTER")
    if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, window:GetName()) end
    local title = label(window, L.OPTIONS_TITLE, "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD, -12)
    if Compat.HasTemplate("UIPanelCloseButton") then
        local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
    end
    local w, h = buildContent(window, PAD, -40)
    window:SetSize(w + 2 * PAD, h + 40 + PAD)
    window:SetScript("OnShow", Options.Refresh)
    window:Hide()
end

-- /cb config: opens the native panel on the addon's page.
function Options.Show()
    if category then
        local id = (category.GetID and category:GetID()) or category.ID
        local ok = Settings.OpenToCategory and pcall(Settings.OpenToCategory, id)
        if ok then
            Options.Refresh()
            return
        end
    end
    if not window then createWindow() end
    window:Show()
    Options.Refresh()
end

function Options.Toggle()
    local sp = _G.SettingsPanel
    if category and sp and sp:IsShown() then
        if type(HideUIPanel) == "function" then pcall(HideUIPanel, sp) else sp:Hide() end
        return
    end
    if window and window:IsShown() then window:Hide() else Options.Show() end
end

ns.On("ENABLE", function()
    local ok, res = pcall(createPanel)
    if not ok then ns.ReportError(res) end
end)
