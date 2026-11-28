-- UI/EditBox.lua
-- Reaproveita a ChatFrame1EditBox da Blizzard dentro do rodapé do nosso frame.
-- Só ela executa comandos protegidos (/cast, /target) e todos os slash
-- commands; por isso não criamos uma caixa própria.
--
-- O que fazemos: SetParent + SetPoint (não protegidos), alpha 0 nas texturas
-- de borda da Blizzard e um fundo nosso por trás. Nenhum script da caixa é
-- substituído (só HookScript/hooksecurefunc), então o envio de texto continua
-- rodando com o código seguro da Blizzard.

local _, ns = ...
local Compat = ns.Compat
local Config = ns.Config
local L = ns.L

local EditBox = {}
ns.EditBox = EditBox

local editBox            -- ChatFrame1EditBox
local original           -- { parent, points = { {GetPoint(i)}... }, strata, level }
local hiddenTextures = {} -- textura -> alpha original
local attached = false
local anchoring = false   -- evita recursão no hook de SetPoint
local bg, hint
local originalFonts = {}  -- FontString/EditBox -> { path, size, flags }

-- Texturas de borda conhecidas (variam entre versões; todas opcionais).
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

    -- No estilo "IM" a Blizzard esconde a caixa quando ela perde o foco;
    -- mostramos uma dica no lugar para o rodapé não ficar vazio.
    hint = bg:CreateFontString(nil, "ARTWORK")
    ns.Rows.SetFont(hint, -1)
    hint:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 0.8)
    hint:SetPoint("LEFT", 12, 0)
    hint:SetText(L.TYPE_HINT)
end

-- Borda azul de destaque enquanto se digita.
local function paintFocus()
    if not bg then return end
    local C = Config.COLORS
    local focused = attached and editBox:IsShown() and editBox:HasFocus()
    ns.Rows.Paint(bg.cbBorder, focused and C.editBorderFocus or C.editBorder)
end

-- Fonte da caixa e do prefixo ("Guilda:") na mesma fonte das mensagens.
-- A fonte original é guardada para o Detach devolver.
-- A caixa e o prefixo ("Guilda:") são frames da Blizzard e ficam com a
-- fonte dela (família com todos os alfabetos: dá para digitar em coreano
-- ou chinês). Trocar a fonte deles pela nossa entrou na suspeita do crash
-- do /cb native; só a dica "Pressione Enter" usa a fonte do addon.
local function fontTargets()
    return {}
end

function EditBox.ApplyFonts()
    if not editBox or not attached then return end
    if hint then ns.Rows.SetFont(hint, -1) end
    for _, obj in ipairs(fontTargets()) do
        if obj and obj.GetFont and obj.SetFont then
            if not originalFonts[obj] then
                -- guarda o objeto de fonte (família da Blizzard, com todos
                -- os alfabetos) e também o arquivo, como reserva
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
local function installHooks()
    if hooksInstalled then return end
    hooksInstalled = true
    -- Se a Blizzard reposicionar ou reparentar a caixa (dock, troca de
    -- estilo de chat, etc.), devolvemos ao nosso rodapé.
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
    editBox:HookScript("OnEditFocusLost", paintFocus)
end

-- Seleciona ChatFrame1 no dock para que Enter abra a ChatFrame1EditBox (a
-- Blizzard escolhe a caixa da janela selecionada/última ativa).
local function selectPrimaryWindow()
    local selectWindow = Compat.Resolve("FCFDock_SelectWindow")
    if selectWindow and _G.GENERAL_CHAT_DOCK and _G.ChatFrame1 then
        pcall(selectWindow, _G.GENERAL_CHAT_DOCK, _G.ChatFrame1)
    end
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

-- Tema mudou: fundo e borda da caixa com as cores novas.
ns.On("THEME_CHANGED", function()
    if not bg then return end
    ns.Rows.Paint(bg.cbFill, Config.COLORS.editBg)
    paintFocus()
end)
