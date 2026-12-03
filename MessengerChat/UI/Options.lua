-- UI/Options.lua
-- Options built from Config.OPTIONS inside the game's native panel
-- (Options > AddOns > Messenger Chat); /mc config opens it directly.
-- Every change applies immediately and is stored in MessengerChatDB.
--
-- Normally the pages use Blizzard's own settings list (section headers,
-- checkboxes, sliders, buttons and scroll bar): a main page (theme,
-- appearance, chat buttons) and the "Tabs" and "Behavior" subpages. If the
-- client lacks part of that API, a single canvas with our own controls is
-- used instead, and without the Settings API at all, a window of its own.

local _, ns = ...
local Compat, Config, Rows = ns.Compat, ns.Config, ns.Rows
local L = ns.L

local Options = {}
ns.Options = Options

local WIDTH, PAD, ROW_SLIDER, ROW_CHECK = 380, 16, 42, 26
local controls = {}
local settings = {}      -- opt.key -> setting (native pages)
local pages = {}         -- native pages
local themeRows = setmetatable({}, { __mode = "k" })   -- theme row frame -> repaint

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
    minimap = function() ns.MinimapButton.Apply() end,
    tabs = function()
        ns.Tabs.Rebuild()
        -- a fixed tab turned on/off moves its messages out of / back to General
        if ns.db.exclusiveTabs then ns.MessageList.Rebuild() end
    end,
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

-- Theme selector: one card per option, with the theme preview (image in
-- Media/Themes) and the button with the name below. Clicking the image or the
-- button picks it; the chosen card gets a gold frame.
local PREVIEW_W, PREVIEW_H = 176, 88      -- 512x256 images (2:1)
local CARDS_H = PREVIEW_H + 6 + 6 + 22
local CHOICE_H = 18 + CARDS_H + 8

-- Builds the cards in `parent` with the top-left corner at (x, y). Returns
-- the function that repaints them from the saved value.
local function themeCards(parent, opt, x, y)
    local cards = {}
    local refresh
    local function choose(value)
        if Config.GetOption(ns.db, opt) == value then return end
        Config.SetOption(ns.db, opt, value)
        refresh()
        scheduleApply(opt.apply)
    end
    for i, value in ipairs(opt.choices) do
        local theme = ns.Themes.Get(value)
        local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
        card:SetSize(PREVIEW_W + 6, PREVIEW_H + 6)
        card:SetPoint("TOPLEFT", parent, "TOPLEFT", x + (i - 1) * (PREVIEW_W + 18), y)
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
        card:SetScript("OnEnter", function() card.hover = true; refresh() end)
        card:SetScript("OnLeave", function() card.hover = false; refresh() end)

        local b = makeButton(parent, ns.Themes.Label(value), function() choose(value) end)
        b:SetWidth(PREVIEW_W + 6)
        b:SetPoint("TOP", card, "BOTTOM", 0, -6)
        card.button = b
        card.value = value
        cards[i] = card
    end
    refresh = function()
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
    return refresh
end

local function makeChoice(parent, opt)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(WIDTH - 2 * PAD, CHOICE_H)
    row.title = label(row, L["OPT_" .. opt.key])
    row.title:SetPoint("TOPLEFT", 0, 0)
    row.Refresh = themeCards(row, opt, 0, -18)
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
    { title = "SECTION_LOOK", keys = { "theme", "fontSize", "bgAlpha", "bubbleWidth", "sideBar", "minimapButton", "smoothMessages" } },
    { title = "SECTION_TABS", keys = { "tab_COMBATE", "tab_LOCAL", "tab_GUILDA", "tab_GRUPO",
        "tab_SUSSURROS", "autoWhisperTabs", "whisperSound", "tab_CANAIS", "tab_LOG", "exclusiveTabs" } },
    { title = "SECTION_FADE", keys = { "fadeWhenIdle", "fadeAlpha", "fadeDelay",
        "returnToGeneral", "returnDelay" } },
    { title = "SECTION_HISTORY", keys = { "historyLimit", "persistHistory", "persistCount" } },
}

function Options.Refresh()
    for _, c in ipairs(controls) do c.Refresh() end
    for _, repaint in pairs(themeRows) do repaint() end
    for _, setting in pairs(settings) do
        if setting.NotifyUpdate then pcall(setting.NotifyUpdate, setting) end
    end
    for _, page in ipairs(pages) do pcall(page.Redisplay) end
end

function Options.RestoreDefaults()
    for _, opt in ipairs(Config.OPTIONS) do
        local node = Config.defaults
        for _, k in ipairs(opt.path) do node = node[k] end
        Config.SetOption(ns.db, opt, node)
        scheduleApply(opt.apply)
    end
    Options.Refresh()
end
local restoreDefaults = Options.RestoreDefaults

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

------------------------------------------------------------------------
-- Native pages: Blizzard's own settings list (section headers, checkboxes,
-- sliders with steppers, buttons, scroll bar) inside canvas categories.
--
-- Each page is a canvas holding its own SettingsListTemplate instead of a
-- vertical layout category: Blizzard's settings search reads the rows of
-- vertical layout categories, and addon rows read that way taint the
-- keybinding rows (SetBinding then fails in combat). Search skips canvases.
-- The settings are proxies made straight from ProxySettingMixin, outside
-- Blizzard's registry, so "Defaults > All Settings" leaves them alone; our
-- "Restore defaults" button resets them.
------------------------------------------------------------------------

local function nativeAvailable()
    return type(Settings) == "table"
        and type(Settings.RegisterCanvasLayoutCategory) == "function"
        and type(Settings.RegisterCanvasLayoutSubcategory) == "function"
        and type(Settings.RegisterAddOnCategory) == "function"
        and type(Settings.CreateCheckboxInitializer) == "function"
        and type(Settings.CreateSliderInitializer) == "function"
        and type(Settings.CreateSliderOptions) == "function"
        and type(Settings.VarType) == "table"
        and type(CreateSettingsListSectionHeaderInitializer) == "function"
        and type(CreateSettingsButtonInitializer) == "function"
        and type(CreateVerticalLayout) == "function"
        and type(CreateFromMixins) == "function"
        and type(SettingsListElementInitializer) == "table"
        and type(MinimalSliderWithSteppersMixin) == "table"
        and ((type(ProxySettingMixin) == "table" and type(CreateAndInitFromMixin) == "function")
            or type(Settings.RegisterProxySetting) == "function")
        and Compat.HasTemplate("SettingsListTemplate")
        and Compat.HasTemplate("MessengerChatSettingsRowTemplate")
end

local function defaultOf(opt)
    local node = Config.defaults
    for _, k in ipairs(opt.path) do node = node[k] end
    return node
end

local function makeSetting(cat, opt)
    local variable = ns.PREFIX .. "_" .. opt.key
    local varType = opt.kind == "check" and Settings.VarType.Boolean or Settings.VarType.Number
    local name = L["OPT_" .. opt.key]
    local function get() return Config.GetOption(ns.db, opt) end
    local function set(value)
        Config.SetOption(ns.db, opt, value)
        scheduleApply(opt.apply)
    end
    local setting
    if type(ProxySettingMixin) == "table" and type(CreateAndInitFromMixin) == "function" then
        setting = CreateAndInitFromMixin(ProxySettingMixin, name, variable, varType, defaultOf(opt), get, set)
    else
        setting = Settings.RegisterProxySetting(cat, variable, varType, name, defaultOf(opt), get, set)
    end
    settings[opt.key] = setting
    return setting
end

local function newPage(name, parentCategory)
    local page = CreateFrame("Frame")
    page:Hide()
    page.layout = CreateVerticalLayout()
    page.onPage = {}
    -- Blizzard's version looks at SettingsPanel's current layout, which has
    -- no rows for a canvas category.
    local function parentInLayout(init)
        local parent = init:GetParentInitializer()
        return parent ~= nil and page.onPage[parent] == true
    end
    page.List = CreateFrame("Frame", nil, page, "SettingsListTemplate")
    page.List:SetAllPoints()
    page.List.Header.Title:SetText(name)
    if page.List.Header.DefaultsButton then page.List.Header.DefaultsButton:Hide() end

    function page.Add(init)
        page.layout:AddInitializer(init)
        page.onPage[init] = true
        init.IsParentInitializerInLayout = parentInLayout
        return init
    end
    -- Rows are made again so values and enabled states are current.
    function page.Redisplay()
        if page:IsShown() then page.List:Display(page.layout:GetInitializers()) end
    end
    page.OnRefresh = page.Redisplay
    page:SetScript("OnShow", page.Redisplay)

    if parentCategory then
        page.category = Settings.RegisterCanvasLayoutSubcategory(parentCategory, page, name)
    else
        page.category = Settings.RegisterCanvasLayoutCategory(page, name)
    end
    pages[#pages + 1] = page
    return page
end

local function header(page, text)
    page.Add(CreateSettingsListSectionHeaderInitializer(text))
end

-- Adds the row for option `key`; `parentKey` indents it under a checkbox and
-- disables it while that checkbox is off.
local function addOption(page, key, parentInit, parentKey)
    local opt = Config.Option(key)
    local setting = makeSetting(page.category, opt)
    local init
    if opt.kind == "check" then
        init = Settings.CreateCheckboxInitializer(setting)
    else
        local options = Settings.CreateSliderOptions(opt.min, opt.max, opt.step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v)
            return formatValue(opt, Config.Clamp(opt, v))
        end)
        init = Settings.CreateSliderInitializer(setting, options)
    end
    page.Add(init)
    if parentInit then
        local parentSetting = settings[parentKey]
        init:SetParentInitializer(parentInit, function() return parentSetting:GetValue() == true end)
    end
    return init
end

local function addButton(page, text, onClick)
    page.Add(CreateSettingsButtonInitializer("", text, onClick, nil, false))
end

-- Custom row with the theme cards. The frame comes from the list's pool of
-- MessengerChatSettingsRowTemplate (only this row uses it); the cards are built
-- once per frame.
local THEME_LEFT = 37   -- the list's own rows start their labels here
local function addThemeRow(page)
    local opt = Config.Option("theme")
    local init = CreateFromMixins(SettingsListElementInitializer)
    init:Init("MessengerChatSettingsRowTemplate", {})
    function init.GetExtent() return CARDS_H + 12 end
    init.cbInitFrame = function(_, frame)
        if not frame.cbThemeRefresh then
            frame.cbThemeRefresh = themeCards(frame, opt, THEME_LEFT, -4)
        end
        frame.cbThemeRefresh()
        themeRows[frame] = frame.cbThemeRefresh
    end
    page.Add(init)
end

------------------------------------------------------------------------
-- "Personalized tabs" page: the player's personalized tabs (Edit / + New
-- tab). The form (name, chat types, channels, Save / Cancel / Delete) only
-- shows after "+ New tab" or "Edit", as one row of our own: a bordered box
-- with the checkboxes in two columns, like the grouped options of other
-- addons. The rows are made again whenever the page shows or the form
-- changes, so the channel list and the tab names are always current.
------------------------------------------------------------------------
local SOURCE_LABEL = {
    SAY = "LABEL_SAY", YELL = "LABEL_YELL", EMOTE = "SRC_EMOTE", GUILD = "LABEL_GUILD",
    OFFICER = "LABEL_OFFICER", PARTY = "LABEL_PARTY", RAID = "LABEL_RAID",
    INSTANCE_CHAT = "LABEL_INSTANCE_CHAT", WHISPER = "LABEL_WHISPER",
    BN_WHISPER = "LABEL_BN_WHISPER", NPC = "LABEL_NPC",
}
local customPage
local draft                 -- nil = form closed; channels: lower -> name
local draftStatus           -- { text, ok } inside the form (invalid input)
local savedNotice           -- "Tab saved" under the list, after the form closes

local function openDraft(key)
    local spec = key and ns.Tabs.FilterSpec(key)
    if spec and not ns.TabState.IsMulti(spec) then spec = nil end
    draft = { key = spec and spec.key, name = spec and spec.label or "", types = {}, channels = {} }
    for _, k in ipairs(spec and spec.types or {}) do draft.types[k] = true end
    for _, c in ipairs(spec and spec.channels or {}) do draft.channels[string.lower(c)] = c end
    draftStatus, savedNotice = nil, nil
end

local function closeDraft()
    draft, draftStatus = nil, nil
end

-- Channels to offer: joined now, seen in chat and already in the tab, by name
-- without the zone ("Trade - City" -> "Trade").
local function channelNames()
    local seen, out = {}, {}
    local function add(name)
        if type(name) ~= "string" or Compat.IsSecret(name) or name == "" then return end
        local base = ns.TabState.ChannelBase(name)
        if not base or base == "" then return end
        local k = string.lower(base)
        if not seen[k] then
            seen[k] = true
            out[#out + 1] = base
        end
    end
    if type(GetChannelList) == "function" then
        local ok, list = pcall(function() return { GetChannelList() } end)
        if ok then
            for i = 2, #list, 3 do add(list[i]) end
        end
    end
    if ns.store then
        for _, m in ns.store:Iterate("GERAL") do
            if m.chatType == "CHANNEL" and not m.secret then add(m.channelName) end
        end
    end
    for _, c in pairs(draft and draft.channels or {}) do add(c) end
    table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
    return out
end

local function customRow(page, template, extent, fill)
    local init = CreateFromMixins(SettingsListElementInitializer)
    init:Init(template, {})
    function init.GetExtent() return extent end
    init.cbInitFrame = function(_, frame) fill(frame) end
    page.Add(init)
end

-- Rows of our own in the list: a line of text, or a personalized tab with
-- Edit and Delete (Delete asks for a second click). Frames come from one
-- pool, so each kind hides the other's parts.
local function rowParts(frame)
    if frame.cbText then return end
    frame.cbText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.cbText:SetJustifyH("LEFT")
    frame.cbText:SetPoint("LEFT", frame, "LEFT", 37, 0)
    frame.cbText:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
    frame.cbTabName = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.cbTabName:SetJustifyH("LEFT")
    frame.cbTabName:SetWordWrap(false)
    frame.cbTabName:SetPoint("LEFT", frame, "LEFT", 37, 0)
    frame.cbTabName:SetPoint("RIGHT", frame, "CENTER", -50, 0)
    local template = Compat.HasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil
    frame.cbEditBtn = CreateFrame("Button", nil, frame, template)
    frame.cbEditBtn:SetSize(140, 26)
    frame.cbEditBtn:SetPoint("LEFT", frame, "CENTER", -40, 0)
    frame.cbEditBtn:SetText(L.EDITOR_EDIT)
    frame.cbDeleteBtn = CreateFrame("Button", nil, frame, template)
    frame.cbDeleteBtn:SetSize(140, 26)
    frame.cbDeleteBtn:SetPoint("LEFT", frame.cbEditBtn, "RIGHT", 8, 0)
    if not template then
        frame.cbEditBtn:SetNormalFontObject("GameFontNormal")
        frame.cbDeleteBtn:SetNormalFontObject("GameFontNormal")
    end
    frame.cbRelease = function(f)
        f.cbConfirm = nil
        if f.cbConfirmTimer then f.cbConfirmTimer:Cancel() end
        f.cbConfirmTimer = nil
    end
end

local function textRow(page, text, r, g, b)
    customRow(page, "MessengerChatSettingsRowTemplate", 26, function(frame)
        rowParts(frame)
        frame.cbTabName:Hide()
        frame.cbEditBtn:Hide()
        frame.cbDeleteBtn:Hide()
        frame.cbText:SetText(text)
        frame.cbText:SetTextColor(r or 0.7, g or 0.7, b or 0.7)
        frame.cbText:Show()
    end)
end

local function tabRow(page, f, onEdit, onDelete)
    customRow(page, "MessengerChatSettingsRowTemplate", 34, function(frame)
        rowParts(frame)
        frame.cbText:Hide()
        frame.cbTabName:SetText(f.label or f.key)
        frame.cbTabName:Show()
        frame.cbEditBtn:SetScript("OnClick", onEdit)
        frame.cbEditBtn:Show()
        frame.cbConfirm = nil
        frame.cbDeleteBtn:SetText(L.EDITOR_REMOVE)
        frame.cbDeleteBtn:SetScript("OnClick", function(btn)
            if frame.cbConfirm then
                frame.cbRelease(frame)
                onDelete()
                return
            end
            -- first click: ask to confirm for a few seconds
            frame.cbConfirm = true
            btn:SetText(L.EDITOR_CONFIRM)
            if C_Timer and C_Timer.NewTimer then
                frame.cbConfirmTimer = C_Timer.NewTimer(4, function()
                    frame.cbConfirm, frame.cbConfirmTimer = nil, nil
                    btn:SetText(L.EDITOR_REMOVE)
                end)
            end
        end)
        frame.cbDeleteBtn:Show()
    end)
end

-- Form geometry
local BOX_LEFT, BOX_RIGHT, IN = 30, 20, 14
local CHECK_ROW, LABEL_H, BUTTON_H = 30, 20, 22

local function box(parent, alpha)
    local f = CreateFrame("Frame", nil, parent, Compat.HasTemplate("BackdropTemplate") and "BackdropTemplate" or nil)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        f:SetBackdropColor(0.1, 0.1, 0.1, alpha)
        f:SetBackdropBorderColor(0.4, 0.4, 0.4)
    end
    return f
end

local function fontString(parent, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetJustifyH("LEFT")
    return fs
end

local function panelButton(parent, text, onClick)
    local template = Compat.HasTemplate("UIPanelButtonTemplate") and "UIPanelButtonTemplate" or nil
    local b = CreateFrame("Button", nil, parent, template)
    b:SetSize(130, BUTTON_H)
    b:SetText(text)
    if not template then b:SetNormalFontObject("GameFontNormal") end
    b:SetScript("OnClick", onClick)
    return b
end

local function check(parent, onClick)
    local template = Compat.HasTemplate("UICheckButtonTemplate") and "UICheckButtonTemplate" or nil
    local cb = CreateFrame("CheckButton", nil, parent, template)
    cb:SetSize(26, 26)
    if not template then
        cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    cb.label = fontString(cb, "GameFontNormal")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cb.label:SetWordWrap(false)
    cb:SetScript("OnClick", onClick)
    return cb
end

-- Lays checks out in two columns inside `inner`, from its top.
local function grid(inner, checks)
    for i, cb in ipairs(checks) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        cb:ClearAllPoints()
        if col == 0 then
            cb:SetPoint("TOPLEFT", inner, "TOPLEFT", 10, -8 - row * CHECK_ROW)
        else
            cb:SetPoint("TOPLEFT", inner, "TOP", 4, -8 - row * CHECK_ROW)
        end
        cb.label:SetPoint("RIGHT", inner, col == 0 and "CENTER" or "RIGHT", -6, 0)
        cb:Show()
    end
end

local function gridHeight(n)
    return math.max(1, math.ceil(n / 2)) * CHECK_ROW + 12
end

local rebuildCustomPage

local function saveDraft()
    local TabState = ns.TabState
    local types, channels = {}, {}
    for _, src in ipairs(TabState.SOURCES) do
        if draft.types[src.key] then types[#types + 1] = src.key end
    end
    for _, name in pairs(draft.channels) do channels[#channels + 1] = name end
    table.sort(channels)
    local spec = TabState.MultiSpec(draft.key or TabState.NewMultiKey(ns.db.customTabs), draft.name, types, channels)
    if not spec then
        draftStatus = { L.EDITOR_INVALID, false }
    else
        if draft.key then ns.Tabs.UpdateFilter(spec) else ns.Tabs.AddFilter(spec, true) end
        closeDraft()
        savedNotice = L.EDITOR_SAVED
    end
    rebuildCustomPage()
end

-- Builds the form's widgets once per row frame.
local function formParts(frame)
    if frame.cbBox then return end
    local outer = box(frame, 0.5)
    outer:SetPoint("TOPLEFT", frame, "TOPLEFT", BOX_LEFT, -4)
    outer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BOX_RIGHT, 4)
    frame.cbBox = outer

    frame.cbNameLabel = fontString(outer)
    frame.cbNameLabel:SetText(L.EDITOR_NAME)
    frame.cbNameLabel:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, -IN)
    local template = Compat.HasTemplate("InputBoxTemplate") and "InputBoxTemplate" or nil
    local eb = CreateFrame("EditBox", nil, outer, template)
    eb:SetSize(260, 22)
    eb:SetPoint("TOPLEFT", frame.cbNameLabel, "BOTTOMLEFT", 6, -4)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(32)
    if not template then eb:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlight) end
    eb:SetScript("OnEscapePressed", function(e) e:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    eb:SetScript("OnTextChanged", function(e, user)
        if user and draft then draft.name = e:GetText() end
    end)
    frame.cbName = eb

    frame.cbTypesLabel = fontString(outer)
    frame.cbTypesLabel:SetText(L.EDITOR_TYPES)
    frame.cbTypes = box(outer, 0.35)
    frame.cbTypeChecks = {}
    for _, src in ipairs(ns.TabState.SOURCES) do
        local k = src.key
        local cb = check(frame.cbTypes, function(self)
            if draft then draft.types[k] = self:GetChecked() and true or nil end
        end)
        cb.label:SetText(L[SOURCE_LABEL[k]] or k)
        frame.cbTypeChecks[#frame.cbTypeChecks + 1] = cb
        cb.key = k
    end
    grid(frame.cbTypes, frame.cbTypeChecks)

    frame.cbChannelsLabel = fontString(outer)
    frame.cbChannelsLabel:SetText(L.EDITOR_CHANNELS)
    frame.cbChannels = box(outer, 0.35)
    frame.cbChannelChecks = {}
    frame.cbNoChannels = fontString(frame.cbChannels, "GameFontHighlight")
    frame.cbNoChannels:SetText(L.EDITOR_NO_CHANNELS)
    frame.cbNoChannels:SetTextColor(0.7, 0.7, 0.7)
    frame.cbNoChannels:SetPoint("TOPLEFT", frame.cbChannels, "TOPLEFT", 14, -14)

    frame.cbStatus = fontString(outer, "GameFontHighlight")
    frame.cbSave = panelButton(outer, L.EDITOR_SAVE, saveDraft)
    frame.cbCancel = panelButton(outer, L.EDITOR_CANCEL, function()
        closeDraft()
        savedNotice = nil
        rebuildCustomPage()
    end)
    frame.cbDelete = panelButton(outer, L.EDITOR_DELETE, function()
        if draft and draft.key then ns.Tabs.RemoveFilter(draft.key) end
        closeDraft()
        rebuildCustomPage()
    end)
    frame.cbRelease = function(f) f.cbName:ClearFocus() end
end

-- Height of the form row for `nChannels` channels.
local function formExtent(nChannels)
    local h = 4 + IN + LABEL_H + 26 + 12
    h = h + LABEL_H + gridHeight(#ns.TabState.SOURCES) + 12
    h = h + LABEL_H + gridHeight(nChannels) + 12
    if draftStatus then h = h + 20 end
    return h + BUTTON_H + IN + 4
end

local function fillForm(frame, names)
    formParts(frame)
    frame.cbName:SetText(draft.name or "")
    for _, cb in ipairs(frame.cbTypeChecks) do cb:SetChecked(draft.types[cb.key] == true) end

    -- channel checks (pooled)
    local checks = {}
    for i, name in ipairs(names) do
        local cb = frame.cbChannelChecks[i]
        if not cb then
            cb = check(frame.cbChannels, function(self)
                if draft then
                    draft.channels[string.lower(self.channel)] = self:GetChecked() and self.channel or nil
                end
            end)
            frame.cbChannelChecks[i] = cb
        end
        cb.channel = name
        cb.label:SetText(name)
        cb:SetChecked(draft.channels[string.lower(name)] ~= nil)
        checks[i] = cb
    end
    for i = #names + 1, #frame.cbChannelChecks do frame.cbChannelChecks[i]:Hide() end
    grid(frame.cbChannels, checks)
    frame.cbNoChannels:SetShown(#names == 0)

    -- vertical layout below the name box
    local outer = frame.cbBox
    local y = -(IN + LABEL_H + 26 + 12)
    frame.cbTypesLabel:ClearAllPoints()
    frame.cbTypesLabel:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, y)
    y = y - LABEL_H
    local th = gridHeight(#frame.cbTypeChecks)
    frame.cbTypes:ClearAllPoints()
    frame.cbTypes:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, y)
    frame.cbTypes:SetPoint("RIGHT", outer, "RIGHT", -IN, 0)
    frame.cbTypes:SetHeight(th)
    y = y - th - 12
    frame.cbChannelsLabel:ClearAllPoints()
    frame.cbChannelsLabel:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, y)
    y = y - LABEL_H
    local ch = gridHeight(#names)
    frame.cbChannels:ClearAllPoints()
    frame.cbChannels:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, y)
    frame.cbChannels:SetPoint("RIGHT", outer, "RIGHT", -IN, 0)
    frame.cbChannels:SetHeight(ch)
    y = y - ch - 12
    frame.cbStatus:ClearAllPoints()
    if draftStatus then
        frame.cbStatus:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, y)
        frame.cbStatus:SetText(draftStatus[1])
        if draftStatus[2] then
            frame.cbStatus:SetTextColor(0.5, 0.9, 0.5)
        else
            frame.cbStatus:SetTextColor(1, 0.45, 0.4)
        end
        frame.cbStatus:Show()
        y = y - 20
    else
        frame.cbStatus:Hide()
    end
    frame.cbSave:ClearAllPoints()
    frame.cbSave:SetPoint("TOPLEFT", outer, "TOPLEFT", IN, y)
    frame.cbCancel:ClearAllPoints()
    frame.cbCancel:SetPoint("LEFT", frame.cbSave, "RIGHT", 8, 0)
    frame.cbDelete:ClearAllPoints()
    frame.cbDelete:SetPoint("TOPRIGHT", outer, "TOPRIGHT", -IN, y)
    frame.cbDelete:SetShown(draft.key ~= nil)
end

rebuildCustomPage = function()
    local page = customPage
    if not page then return end
    if draft and draft.key and not ns.Tabs.FilterSpec(draft.key) then closeDraft() end   -- removed elsewhere
    page.layout = CreateVerticalLayout()
    page.onPage = {}

    header(page, L.EDITOR_YOUR_TABS)
    local list = ns.Tabs.MultiFilters()
    if #list == 0 then textRow(page, L.EDITOR_NONE) end
    for _, f in ipairs(list) do
        local key = f.key
        tabRow(page, f, function()
            openDraft(key)
            rebuildCustomPage()
        end, function()
            ns.Tabs.RemoveFilter(key)
            if draft and draft.key == key then closeDraft() end
            savedNotice = nil
            rebuildCustomPage()
        end)
    end
    page.Add(CreateSettingsButtonInitializer("", L.EDITOR_NEW, function()
        openDraft(nil)
        rebuildCustomPage()
    end, nil, false))
    if savedNotice then textRow(page, savedNotice, 0.5, 0.9, 0.5) end

    if draft then
        header(page, draft.key and L.EDITOR_EDITING:format(draft.name) or L.EDITOR_NEW_HEADER)
        local names = channelNames()
        customRow(page, "MessengerChatSettingsFormTemplate", formExtent(#names), function(frame)
            fillForm(frame, names)
        end)
    end
    page.Redisplay()
end

local function addCustomTabsPage(parentCategory)
    if not Compat.HasTemplate("MessengerChatSettingsFormTemplate") then return end
    customPage = newPage(L.EDITOR_TITLE, parentCategory)
    customPage:SetScript("OnShow", function()
        savedNotice = nil
        rebuildCustomPage()
    end)
    customPage.OnRefresh = rebuildCustomPage
    rebuildCustomPage()
end

-- Opens the "Personalized tabs" page, with the form on tab `key` if given.
-- False when the page does not exist (client without the settings list).
function Options.EditCustomTab(key)
    if not customPage then return false end
    if key then openDraft(key) end
    local cat = customPage.category
    local id = cat and ((cat.GetID and cat:GetID()) or cat.ID)
    if not (id and Settings.OpenToCategory and pcall(Settings.OpenToCategory, id)) then return false end
    rebuildCustomPage()
    return true
end

function Options.HasCustomTabsPage()
    return customPage ~= nil
end

local function createNativePages()
    local main = newPage(L.TITLE)
    category = main.category

    header(main, L.OPT_theme)
    addThemeRow(main)
    header(main, L.SECTION_LOOK)
    for _, key in ipairs({ "fontSize", "bgAlpha", "bubbleWidth", "sideBar", "minimapButton", "smoothMessages" }) do
        addOption(main, key)
    end
    header(main, L.SECTION_CHAT)
    addButton(main, L.BTN_NATIVE, function() ns.NativeChat.Toggle() end)
    addButton(main, L.BTN_RESET, function()
        ns.MainFrame.ResetLayout()
        ns.Print(L.RESET_DONE)
    end)
    addButton(main, L.BTN_DEFAULTS, function() Options.RestoreDefaults() end)

    local tabs = newPage(L.SECTION_TABS, category)
    header(tabs, L.SECTION_TAB_BAR)
    for _, key in ipairs({ "tab_LOCAL", "tab_GUILDA", "tab_GRUPO", "tab_SUSSURROS", "tab_CANAIS", "tab_LOG", "tab_COMBATE" }) do
        addOption(tabs, key)
    end
    addOption(tabs, "exclusiveTabs")
    header(tabs, L.TAB_SUSSURROS)
    addOption(tabs, "autoWhisperTabs")
    addOption(tabs, "whisperSound")
    header(tabs, L.SECTION_FILTERS)
    addButton(tabs, L.BTN_CUSTOM_FILTERS, function() Options.EditCustomTab() end)

    addCustomTabsPage(category)

    local behavior = newPage(L.PAGE_BEHAVIOR, category)
    header(behavior, L.SECTION_FADE)
    local fade = addOption(behavior, "fadeWhenIdle")
    addOption(behavior, "fadeAlpha", fade, "fadeWhenIdle")
    addOption(behavior, "fadeDelay", fade, "fadeWhenIdle")
    local back = addOption(behavior, "returnToGeneral")
    addOption(behavior, "returnDelay", back, "returnToGeneral")
    header(behavior, L.SECTION_HISTORY)
    addOption(behavior, "historyLimit")
    local persist = addOption(behavior, "persistHistory")
    addOption(behavior, "persistCount", persist, "persistHistory")

    pcall(Settings.RegisterAddOnCategory, category)
    return true
end

-- Old panel (one scrolling canvas with our own controls): only when the
-- client lacks part of the settings list API.
local function createCanvasPanel()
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

-- /mc config: opens the native panel on the addon's page.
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

local function createPanel()
    if nativeAvailable() then
        local ok, res = pcall(createNativePages)
        if ok and res then return true end
        ns.ReportError(res)
        category = nil
    end
    return createCanvasPanel()
end

ns.On("ENABLE", function()
    local ok, res = pcall(createPanel)
    if not ok then ns.ReportError(res) end
end)
