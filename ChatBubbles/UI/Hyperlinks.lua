-- UI/Hyperlinks.lua
-- Clique e tooltip de hyperlinks nos frames do addon.
-- O clique vai para o fluxo padrão da Blizzard (SetItemRef), que trata item,
-- jogador (menu com botão direito, sussurro com o esquerdo), missão,
-- conquista, canal etc. Passamos o DEFAULT_CHAT_FRAME como chatFrame porque
-- o menu de jogador e o "responder" dependem dele.
--
-- Em combate, clique simples em item/feitiço abre o ItemRefTooltip direto
-- (ideia do WhisperMessenger, MIT): evita passar pelo SetItemRef a partir de
-- código de addon durante o lockdown.

local _, ns = ...
local Compat = ns.Compat

local Hyperlinks = {}
ns.Hyperlinks = Hyperlinks

-- Tipos que GameTooltip:SetHyperlink sabe mostrar no hover.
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
-- Menu de contexto (botão direito). Usa o MenuUtil do cliente moderno; sem
-- ele, o EasyMenu antigo; sem nenhum, executa a primeira opção.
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
-- Menu de jogador (botão direito no nome): o mesmo do chat da Blizzard
-- (Interagir, Convidar, Sussurrar, Ignorar, Denunciar...). Chamamos a
-- função do menu direto, com a janela de chat principal como contexto
-- (o "Sussurrar" usa a caixa de digitação dela, que é a nossa).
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

-- Liga os três scripts num frame cujas FontStrings têm links.
-- (Os links só funcionam em FontStrings que são regiões do próprio frame.)
function Hyperlinks.Enable(frame)
    if frame.SetHyperlinksEnabled then frame:SetHyperlinksEnabled(true) end
    frame:SetScript("OnHyperlinkClick", Hyperlinks.OnClick)
    frame:SetScript("OnHyperlinkEnter", Hyperlinks.OnEnter)
    frame:SetScript("OnHyperlinkLeave", Hyperlinks.OnLeave)
end

-- Frame filho pronto para receber FontStrings com links.
--
-- Usamos o InlineHyperlinkFrameTemplate da Blizzard quando existe: o clique
-- no link fica com o handler DELA (chama SetItemRef a partir de código
-- seguro), como num chat da Blizzard. Assim o botão direito no nome abre o
-- menu de jogador e o "Sussurrar" desse menu abre a caixa sem taint. Com um
-- OnHyperlinkClick nosso, o clique vem de código de addon e, no WoW
-- Forever, o menu não abre. (Achado documentado e testado no Forever pelo
-- EllesmereUI_FriendsList.lua; só a ideia, sem código copiado.)
-- Só trocamos o hover (tooltip), que não executa nada protegido.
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
