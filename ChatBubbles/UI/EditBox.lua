-- UI/EditBox.lua
-- Reuses Blizzard's ChatFrame1EditBox inside our frame's footer.
-- Only it runs protected commands (/cast, /target) and every slash
-- command; that is why we do not create a box of our own.
--
-- What we do: SetParent + SetPoint (not protected), alpha 0 on Blizzard's
-- border textures and a background of ours behind it. No script of the box is
-- replaced (only HookScript/hooksecurefunc), so sending text keeps
-- running through Blizzard's secure code.

local _, ns = ...
local Compat = ns.Compat
local Config = ns.Config
local L = ns.L

local EditBox = {}
ns.EditBox = EditBox

local editBox            -- ChatFrame1EditBox
local original           -- { parent, points = { {GetPoint(i)}... }, strata, level }
local hiddenTextures = {} -- texture -> original alpha
local attached = false
local anchoring = false   -- avoids recursion in the SetPoint hook
local bg, hint
local originalFonts = {}  -- FontString/EditBox -> { path, size, flags }

-- Known border textures (they vary between versions; all optional).
local TEXTURE_SUFFIXES = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }
local TEXTURE_KEYS = { "Left", "Mid", "Right", "focusLeft", "focusMid", "focusRight" }

function EditBox.IsManaged(frame)
    return frame ~= nil and frame == editBox
end

local function getEditBox()
    local cf = _G.ChatFrame1
    return _G.ChatFrame1EditBox or (cf and cf.editBox)
end

local function captureOriginal()
    if original then return end
    local points = {}
    for i = 1, editBox:GetNumPoints() do
        points[i] = { editBox:GetPoint(i) }
    end
    original = {
        parent = editBox:GetParent(),
        points = points,
        strata = editBox:GetFrameStrata(),
        level = editBox:GetFrameLevel(),
    }
end

local function hideBlizzardTextures()
    local name = editBox:GetName()
    local seen = {}
    local function hide(tex)
        if tex and not seen[tex] and type(tex.SetAlpha) == "function" then
            seen[tex] = true
            if hiddenTextures[tex] == nil then hiddenTextures[tex] = tex:GetAlpha() end
            tex:SetAlpha(0)
        end
    end
    for i, suffix in ipairs(TEXTURE_SUFFIXES) do
        if name then hide(_G[name .. suffix]) end
        hide(editBox[TEXTURE_KEYS[i]])
    end
end

local function restoreBlizzardTextures()
    for tex, alpha in pairs(hiddenTextures) do
        tex:SetAlpha(alpha)
    end
    hiddenTextures = {}
end

local function ensureBackground(footer)
    if bg then return end
    local C = Config.COLORS
    bg = CreateFrame("Frame", nil, footer)
    bg:SetAllPoints(footer)
    ns.MainFrame.RoundedBox(bg, C.editBg, C.editBorder)

    -- In the "IM" style Blizzard hides the box when it loses focus;
    -- we show a hint in its place so the footer is not empty.
    hint = bg:CreateFontString(nil, "ARTWORK")
    ns.Rows.SetFont(hint, -1)
    hint:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 0.8)
    hint:SetPoint("LEFT", 12, 0)
    hint:SetText(L.TYPE_HINT)
end

-- Highlight border while typing.
local function paintFocus()
    if not bg then return end
    local C = Config.COLORS
    local focused = attached and editBox:IsShown() and editBox:HasFocus()
    ns.Rows.Paint(bg.cbBorder, focused and C.editBorderFocus or C.editBorder)
end

-- Font of the box and of the prefix ("Guild:") in the same font as the messages.
-- The original font is stored so Detach can give it back.
-- The box and the prefix ("Guild:") are Blizzard frames and keep
-- Blizzard's font (a family with every alphabet: you can type in Korean
-- or Chinese). Swapping their font for ours was a suspect in the
-- /cb native crash; only the "Press Enter" hint uses the addon's font.
local function fontTargets()
    return {}
end

function EditBox.ApplyFonts()
    if not editBox or not attached then return end
    if hint then ns.Rows.SetFont(hint, -1) end
    for _, obj in ipairs(fontTargets()) do
        if obj and obj.GetFont and obj.SetFont then
            if not originalFonts[obj] then
                -- stores the font object (Blizzard family, with every
                -- alphabet) and also the file, as a fallback
                local fontObject = obj.GetFontObject and obj:GetFontObject() or nil
                local path, size, flags = obj:GetFont()
                if fontObject or path then
                    originalFonts[obj] = { path, size, flags, object = fontObject }
                end
            end
            pcall(ns.Rows.SetFont, obj, 0)
        end
    end
end

local function restoreFonts()
    for obj, f in pairs(originalFonts) do
        if f.object and obj.SetFontObject then
            pcall(obj.SetFontObject, obj, f.object)
        elseif f[1] then
            pcall(obj.SetFont, obj, f[1], f[2], f[3] or "")
        end
    end
    originalFonts = {}
end

local function updateHint()
    if hint then hint:SetShown(not (attached and editBox:IsShown())) end
end

local function anchor()
    if not attached then return end
    if Compat.IsProtected(editBox) and Compat.InCombat() then
        Compat.RunOutOfCombat("editbox-anchor", anchor)
        return
    end
    local footer = ns.MainFrame.Get().footer
    anchoring = true
    if editBox:GetParent() ~= footer then editBox:SetParent(footer) end
    editBox:ClearAllPoints()
    editBox:SetPoint("TOPLEFT", footer, "TOPLEFT", 2, 0)
    editBox:SetPoint("BOTTOMRIGHT", footer, "BOTTOMRIGHT", -2, 0)
    editBox:SetFrameLevel(bg:GetFrameLevel() + 2)
    anchoring = false
end

local hooksInstalled = false
local presetting = false   -- the box is being opened on a filter's channel
-- Set when Blizzard (or another addon) opens the box on a chosen target:
-- Whisper in the friends list, reply, /w from a link... The filter preset
-- must not override that choice.
local explicitTarget = false

local EXPLICIT_OPENERS = {
    { "ChatFrameUtil", "SendTell" }, { "ChatFrameUtil", "SendBNetTell" },
    { "ChatFrameUtil", "ReplyTell" }, { "ChatFrameUtil", "ReplyTell2" },
    { nil, "ChatFrame_SendTell" }, { nil, "ChatFrame_SendBNetTell" },
    { nil, "ChatFrame_ReplyTell" }, { nil, "ChatFrame_ReplyTell2" },
}

local function markExplicit() explicitTarget = true end

-- Opening with text (e.g. "/w Name ") is also a chosen target.
local function markExplicitOpen(text)
    if type(text) == "string" and text ~= "" then explicitTarget = true end
end

local function hookOpeners()
    for _, ref in ipairs(EXPLICIT_OPENERS) do
        local owner = ref[1] and _G[ref[1]] or _G
        if type(owner) == "table" and type(owner[ref[2]]) == "function" then
            hooksecurefunc(owner, ref[2], markExplicit)
        end
    end
    if type(_G.ChatFrameUtil) == "table" and type(_G.ChatFrameUtil.OpenChat) == "function" then
        hooksecurefunc(_G.ChatFrameUtil, "OpenChat", markExplicitOpen)
    end
    if type(_G.ChatFrame_OpenChat) == "function" then
        hooksecurefunc("ChatFrame_OpenChat", markExplicitOpen)
    end
end
local function installHooks()
    if hooksInstalled then return end
    hooksInstalled = true
    -- If Blizzard repositions or reparents the box (dock, chat style
    -- change, etc.), we put it back in our footer.
    hooksecurefunc(editBox, "SetPoint", function()
        if attached and not anchoring then anchor() end
    end)
    hooksecurefunc(editBox, "SetParent", function()
        if attached and not anchoring then anchor() end
    end)
    editBox:HookScript("OnShow", function()
        if attached then
            hideBlizzardTextures()
            EditBox.ApplyFonts()
        end
        updateHint()
        paintFocus()
    end)
    editBox:HookScript("OnHide", function()
        updateHint()
        paintFocus()
    end)
    editBox:HookScript("OnEditFocusGained", paintFocus)
    -- In a created filter tab, an empty box opens on that filter's
    -- conversation or channel (on the next frame, after Blizzard's own setup).
    pcall(hookOpeners)
    editBox:HookScript("OnEditFocusGained", function(box)
        -- the opener's post-hook runs after this, before the timer below
        explicitTarget = false
        if not attached or presetting then return end
        C_Timer.After(0, function()
            if explicitTarget then
                explicitTarget = false
                return
            end
            if presetting or not box:HasFocus() or box:GetText() ~= "" then return end
            local tab = ns.store and ns.store.activeTab
            local slash = ns.TabState.ReplySlash(ns.store, tab)
            local bnID = not slash and ns.TabState.ReplyBattleNet(ns.store, tab)
            if not slash and not bnID then return end
            presetting = true
            if slash then EditBox.OpenWith(slash) else EditBox.OpenBattleNet(bnID) end
            presetting = false
        end)
    end)
    editBox:HookScript("OnEditFocusLost", paintFocus)
end

-- Selects ChatFrame1 in the dock so Enter opens ChatFrame1EditBox (Blizzard
-- picks the box of the selected/last active window).
local function selectPrimaryWindow()
    local selectWindow = Compat.Resolve("FCFDock_SelectWindow")
    if selectWindow and _G.GENERAL_CHAT_DOCK and _G.ChatFrame1 then
        pcall(selectWindow, _G.GENERAL_CHAT_DOCK, _G.ChatFrame1)
    end
end

-- Opens the chat box with `text` (e.g. "/p "); Blizzard turns the slash
-- into the channel as soon as the space is typed.
function EditBox.OpenWith(text)
    local open = Compat.Resolve("ChatFrameUtil.OpenChat", "ChatFrame_OpenChat")
    if open then
        selectPrimaryWindow()
        pcall(open, text, _G.ChatFrame1)
        return
    end
    local box = editBox or getEditBox()
    if not box then return end
    local activate = Compat.Resolve("ChatFrameUtil.ActivateChat", "ChatEdit_ActivateChat")
    if activate then pcall(activate, box) else box:Show(); box:SetFocus() end
    box:SetText(text)
end

-- Opens the chat box as a Battle.net whisper to that friend (bnID). Blizzard
-- needs the friend's |K account name, which only it can read.
function EditBox.OpenBattleNet(bnID)
    local send = Compat.Resolve("ChatFrameUtil.SendBNetTell", "ChatFrame_SendBNetTell")
    local get = C_BattleNet and C_BattleNet.GetAccountInfoByID
    if not send or not get or type(bnID) ~= "number" then return false end
    local ok, info = pcall(get, bnID)
    if not ok or type(info) ~= "table" or not info.accountName then return false end
    selectPrimaryWindow()
    return (pcall(send, info.accountName))
end

function EditBox.Attach()
    editBox = editBox or getEditBox()
    if not editBox then return end
    local footer = ns.MainFrame.Get().footer
    captureOriginal()
    ensureBackground(footer)
    installHooks()
    attached = true
    selectPrimaryWindow()
    anchor()
    hideBlizzardTextures()
    EditBox.ApplyFonts()
    bg:Show()
    updateHint()
    paintFocus()
end

function EditBox.Detach()
    if not editBox or not attached then return end
    if Compat.IsProtected(editBox) and Compat.InCombat() then
        Compat.RunOutOfCombat("editbox-detach", EditBox.Detach)
        return
    end
    attached = false
    anchoring = true
    editBox:SetParent(original.parent or _G.ChatFrame1 or UIParent)
    editBox:ClearAllPoints()
    for _, p in ipairs(original.points) do
        editBox:SetPoint(unpack(p))
    end
    if original.strata then editBox:SetFrameStrata(original.strata) end
    if original.level then editBox:SetFrameLevel(original.level) end
    anchoring = false
    restoreBlizzardTextures()
    restoreFonts()
    if bg then bg:Hide() end
end

-- Theme changed: box background and border with the new colors.
ns.On("THEME_CHANGED", function()
    if not bg then return end
    ns.Rows.Paint(bg.cbFill, Config.COLORS.editBg)
    paintFocus()
end)
