-- UI/Hyperlinks.lua
-- Hyperlink clicks and tooltips in the addon's frames.
-- Clicks go to Blizzard's standard flow (SetItemRef), which handles item,
-- player (menu on right-click, whisper on left), quest,
-- achievement, channel etc. We pass DEFAULT_CHAT_FRAME as chatFrame because
-- the player menu and "reply" depend on it.
--
-- In combat, a plain click on an item/spell opens ItemRefTooltip directly
-- (idea from WhisperMessenger, MIT): avoids going through SetItemRef from
-- addon code during lockdown.

local _, ns = ...
local Compat = ns.Compat

local Hyperlinks = {}
ns.Hyperlinks = Hyperlinks

------------------------------------------------------------------------
-- Web addresses: messages show them as links of our own type
-- (|Haddon:<addon>:url:<address>|h). The game cannot open a browser, so a
-- click shows a box with the address selected, ready for Ctrl+C.
-- The click reaches us through Blizzard's flow: SetItemRef forwards "addon"
-- links to the EventRegistry "SetItemRef" callback; a hook on SetItemRef
-- covers clients without that.
------------------------------------------------------------------------
Hyperlinks.URL_TYPE = "addon:" .. ns.name .. ":" .. ns.Message.URL_PREFIX

function Hyperlinks.Linkify(text)
    if Compat.IsSecret(text) then return text end
    return ns.Message.LinkifyURLs(text, Hyperlinks.URL_TYPE)
end

local function urlOf(link)
    if Compat.IsSecret(link) then return nil end
    return ns.Message.URLFromLink(link, Hyperlinks.URL_TYPE)
end

local copy

local function createCopy()
    local Rows, C, L = ns.Rows, ns.Config.COLORS, ns.L
    local main = ns.MainFrame.Get()
    copy = CreateFrame("Frame", nil, main)
    copy:SetFrameStrata("DIALOG")
    copy:SetPoint("BOTTOMLEFT", main.footer, "TOPLEFT", 0, 4)
    copy:SetPoint("BOTTOMRIGHT", main.footer, "TOPRIGHT", 0, 4)
    copy:SetHeight(58)
    copy:EnableMouse(true)
    copy.bg = Rows.Themed(copy, "box")
    copy.bg:SetAllPoints()
    copy.border = Rows.Themed(copy, "boxBorder", "BORDER")
    copy.border:SetAllPoints()

    copy.label = copy:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(copy.label, -2)
    copy.label:SetPoint("TOPLEFT", 10, -8)
    copy.label:SetPoint("RIGHT", -10, 0)
    copy.label:SetJustifyH("LEFT")
    copy.label:SetTextColor(1, 1, 1, 0.65)
    copy.key = (type(IsMacClient) == "function" and IsMacClient()) and "Cmd+C" or "Ctrl+C"

    local field = CreateFrame("Frame", nil, copy)
    field:SetPoint("TOPLEFT", copy.label, "BOTTOMLEFT", -4, -4)
    field:SetPoint("RIGHT", -6, 0)
    field:SetHeight(22)
    field.bg = Rows.Themed(field, "pill")
    field.bg:SetAllPoints()
    Rows.Paint(field.bg, { 0, 0, 0, 0.35 })

    local edit = CreateFrame("EditBox", nil, field)
    edit:SetPoint("TOPLEFT", 6, 0)
    edit:SetPoint("BOTTOMRIGHT", -6, 0)
    edit:SetAutoFocus(false)
    edit:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlight)
    -- Read-only: any edit goes back to the address, selected.
    edit:SetScript("OnTextChanged", function(e, userInput)
        if userInput then
            e:SetText(copy.url or "")
            e:HighlightText()
        end
    end)
    edit:SetScript("OnEditFocusLost", function() copy:Hide() end)
    edit:SetScript("OnEscapePressed", function(e) e:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    copy.edit = edit
    copy:Hide()
end

-- Shows text in the copy box, already selected. hint: locale key of the
-- line above it (default: the link one).
function Hyperlinks.ShowCopy(url, hint)
    if type(url) ~= "string" or url == "" then return end
    if not copy then createCopy() end
    copy.label:SetText(ns.L[hint or "URL_COPY_HINT"]:format(copy.key))
    local C = ns.Config.COLORS
    ns.Rows.Paint(copy.bg, C.dateBg)
    if C.frameBorder then
        ns.Rows.Paint(copy.border, C.frameBorder)
        copy.border:Show()
    else
        copy.border:Hide()
    end
    copy.url = url
    copy.edit:SetText(url)
    copy:Show()
    copy.edit:SetFocus()
    copy.edit:HighlightText()
    copy.edit:SetCursorPosition(0)
    copy.edit:HighlightText()
end

local function onItemRef(link)
    local url = urlOf(link)
    if url then Hyperlinks.ShowCopy(url) end
end

if ns.On then
    ns.On("ENABLE", function()
        local registry = _G.EventRegistry
        if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
            pcall(registry.RegisterCallback, registry, "SetItemRef", function(_, link) onItemRef(link) end, Hyperlinks)
        end
        if type(_G.SetItemRef) == "function" then
            hooksecurefunc("SetItemRef", function(link) onItemRef(link) end)
        end
    end)
end

-- Types GameTooltip:SetHyperlink can show on hover.
local TOOLTIP_TYPES = {
    item = true, spell = true, enchant = true, quest = true, achievement = true,
    talent = true, currency = true, battlepet = true, instancelock = true,
    keystone = true, mount = true, conduit = true, azessence = true,
    transmogillusion = true, transmogappearance = true, toy = true, unit = true,
}

local COMBAT_PIN_TYPES = { item = true, spell = true }

local function chatFrame()
    return _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1
end

local function linkType(link)
    return string.match(link, "^([^:]+)")
end

local function tryCombatPin(link)
    if not Compat.InCombat() then return false end
    if type(IsModifiedClick) == "function" and IsModifiedClick() then return false end
    if not COMBAT_PIN_TYPES[linkType(link) or ""] then return false end
    local tip = _G.ItemRefTooltip
    if not tip or type(tip.SetOwner) ~= "function" then return false end
    local set = tip.ItemRefSetHyperlink or tip.SetHyperlink
    if type(set) ~= "function" then return false end
    if not tip:IsShown() then tip:SetOwner(UIParent, "ANCHOR_PRESERVE") end
    set(tip, link)
    return true
end

------------------------------------------------------------------------
-- Context menu (right-click). Uses the modern client's MenuUtil; without
-- it, the old EasyMenu; without either, runs the first option.
-- entries: { { text = "...", fn = function() end }, ... }
------------------------------------------------------------------------
local Menu = {}
ns.Menu = Menu
local easyMenuFrame

function Menu.Open(owner, title, entries)
    if MenuUtil and type(MenuUtil.CreateContextMenu) == "function" then
        local ok = pcall(MenuUtil.CreateContextMenu, owner, function(_, root)
            if title then root:CreateTitle(title) end
            for _, e in ipairs(entries) do
                root:CreateButton(e.text, function() e.fn() end)
            end
        end)
        if ok then return end
    end
    if type(EasyMenu) == "function" then
        local menu = {}
        if title then menu[#menu + 1] = { text = title, isTitle = true, notCheckable = true } end
        for _, e in ipairs(entries) do
            menu[#menu + 1] = { text = e.text, func = e.fn, notCheckable = true }
        end
        easyMenuFrame = easyMenuFrame
            or CreateFrame("Frame", ns.GlobalName("Menu"), UIParent, "UIDropDownMenuTemplate")
        EasyMenu(menu, easyMenuFrame, "cursor", 0, 0, "MENU")
        return
    end
    if entries[1] then entries[1].fn() end
end

------------------------------------------------------------------------
-- Player menu (right-click on the name): the same as in Blizzard's chat
-- (Interact, Invite, Whisper, Ignore, Report...). We call the
-- menu function directly, with the main chat window as context
-- ("Whisper" uses its input box, which is ours).
------------------------------------------------------------------------
local function playerMenu(link)
    local kind = linkType(link)
    local cf = chatFrame()
    if kind == "player" then
        local name, lineID, chatType, target = string.match(link, "^player:([^:]*):?([^:]*):?([^:]*):?(.*)$")
        if not name or name == "" then return false end
        lineID = tonumber(lineID)
        local show = Compat.Resolve("FriendsFrame_ShowDropdown")
        if show then
            return (pcall(show, name, true, lineID, chatType, cf))
        end
        local open = Compat.Resolve("UnitPopup_OpenMenu")
        if open then
            return (pcall(open, "FRIEND", { name = name, lineID = lineID, chatType = chatType,
                chatTarget = target, chatFrame = cf }))
        end
    elseif kind == "BNplayer" then
        local name, bnID, lineID, chatType, target =
            string.match(link, "^BNplayer:([^:]*):([^:]*):?([^:]*):?([^:]*):?(.*)$")
        bnID, lineID = tonumber(bnID), tonumber(lineID)
        if not name or not bnID then return false end
        local show = Compat.Resolve("FriendsFrame_ShowBNDropdown")
        if show then
            return (pcall(show, name, true, lineID, chatType, cf, nil, bnID))
        end
        local open = Compat.Resolve("UnitPopup_OpenMenu")
        if open then
            return (pcall(open, "BN_FRIEND", { name = name, bnetIDAccount = bnID, lineID = lineID,
                chatType = chatType, chatTarget = target, chatFrame = cf }))
        end
    end
    return false
end

function Hyperlinks.OnClick(_, link, text, button)
    if Compat.AnySecret(link, text) or type(link) ~= "string" then return end
    local url = urlOf(link)
    if url then Hyperlinks.ShowCopy(url) return end
    if button == "RightButton" and playerMenu(link) then return end
    if tryCombatPin(link) then return end
    local setItemRef = Compat.Resolve("SetItemRef")
    if setItemRef then
        setItemRef(link, text, button, chatFrame())
        return
    end
    local show = Compat.Resolve("ChatFrameUtil.OnHyperlinkShow", "ChatFrame_OnHyperlinkShow")
    if show then show(chatFrame(), link, text, button) end
end

function Hyperlinks.OnEnter(owner, link)
    if Compat.IsSecret(link) or type(link) ~= "string" then return end
    if urlOf(link) then
        GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(ns.L.URL_TOOLTIP)
        GameTooltip:Show()
        return
    end
    if not TOOLTIP_TYPES[linkType(link) or ""] then return end
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT")
    if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

function Hyperlinks.OnLeave()
    GameTooltip:Hide()
end

-- Hooks the three scripts on a frame whose FontStrings have links.
-- (Links only work in FontStrings that are regions of the frame itself.)
function Hyperlinks.Enable(frame)
    if frame.SetHyperlinksEnabled then frame:SetHyperlinksEnabled(true) end
    frame:SetScript("OnHyperlinkClick", Hyperlinks.OnClick)
    frame:SetScript("OnHyperlinkEnter", Hyperlinks.OnEnter)
    frame:SetScript("OnHyperlinkLeave", Hyperlinks.OnLeave)
end

-- Child frame ready to hold FontStrings with links.
--
-- We use Blizzard's InlineHyperlinkFrameTemplate when it exists: the link
-- click stays with ITS handler (it calls SetItemRef from secure
-- code), as in a Blizzard chat. That way right-clicking a name opens the
-- player menu and that menu's "Whisper" opens the box without taint. With an
-- OnHyperlinkClick of our own, the click comes from addon code and, on WoW
-- Forever, the menu does not open. (Finding documented and tested on Forever by
-- EllesmereUI_FriendsList.lua; only the idea, no code copied.)
-- We only replace the hover (tooltip), which runs nothing protected.
local INLINE_TEMPLATE = "InlineHyperlinkFrameTemplate"

function Hyperlinks.CreateLinkFrame(parent)
    if Compat.HasTemplate(INLINE_TEMPLATE) then
        local ok, f = pcall(CreateFrame, "Frame", nil, parent, INLINE_TEMPLATE)
        if ok and f then
            if f.SetHyperlinksEnabled then f:SetHyperlinksEnabled(true) end
            f:SetScript("OnHyperlinkEnter", Hyperlinks.OnEnter)
            f:SetScript("OnHyperlinkLeave", Hyperlinks.OnLeave)
            return f
        end
    end
    local f = CreateFrame("Frame", nil, parent)
    Hyperlinks.Enable(f)
    return f
end
