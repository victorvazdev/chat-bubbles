-- UI/Tabs.lua
-- Barra de abas no cabeçalho. As abas não são janelas: só trocam o filtro
-- da lista única (MessageList.SetTab). Cada aba mostra um selo com as não
-- lidas (menos a ativa e Geral); sussurro novo também destaca o botão.
-- Arrastar uma aba move o frame, como o resto do cabeçalho.
-- Formato de aba: topo arredondado e base reta, apoiada na borda de cima
-- da janela (o cabeçalho não tem fundo).
--
-- Quais abas aparecem: Geral sempre; as fixas conforme as opções
-- (db.tabsEnabled); e os filtros criados pelo botão direito na etiqueta de
-- um canal (db.customTabs), que viram visões do store.

local _, ns = ...
local Config, Rows, TabState = ns.Config, ns.Rows, ns.TabState
local L = ns.L

local Tabs = {}
ns.Tabs = Tabs

-- MARGIN tira a primeira aba de cima da curva do canto da janela (raio 16)
local PAD_MAX, PAD_MIN, SPACING, MARGIN = 10, 4, 2, 12
local TAB_H, BADGE_H, BADGE_GAP = 24, 14, 4
local TAB_SLICE = 7   -- margem do 9-slice de Tab.png (raio 6)
-- Abas um pouco menores que as mensagens; nomes têm pelo menos MIN_TEXT
-- antes de virar "..."
local FONT, BADGE_FONT = -2, -4
local MIN_TEXT = 18

-- Cores das abas vêm do tema (Config.COLORS.tab*, Core/Themes.lua).
local C = Config.COLORS

local header
local buttons = {}       -- na ordem da barra
local byKey = {}         -- chave da aba -> botão (inclusive ocultos)

-- Definição de um filtro criado pelo usuário, ou nil.
local function customSpec(key)
    for _, f in ipairs(ns.db.customTabs or {}) do
        if f.key == key then return f end
    end
    return nil
end

-- Nome mostrado na aba / no menu.
function Tabs.Label(key)
    local spec = type(key) == "table" and key or customSpec(key)
    if spec then
        if spec.label then return spec.label end
        if spec.channel then return spec.channel end
        local l = L["LABEL_" .. spec.chatType]
        if l == "LABEL_" .. spec.chatType then return spec.chatType end
        return l
    end
    return L["TAB_" .. key]
end

local function isVisible(b)
    if customSpec(b.tab) then return true end   -- filtro criado: sempre na barra
    return TabState.Visible(ns.store, b.tab)
        and (b.tab ~= ns.CombatLog.TAB or ns.CombatLog.Available())
end

local function badgeWidth(count)
    if count <= 0 then return 0 end
    return BADGE_GAP + math.max(BADGE_H, Rows.TextWidth(tostring(count), BADGE_FONT) + 6)
end

local function paint(b)
    local active = b.tab == ns.store.activeTab
    local count, highlight = TabState.Badge(ns.store, b.tab)
    local bg, text
    if active then
        bg, text = C.tabActiveBg, C.tabActiveText
    elseif highlight then
        bg, text = C.tabHighlightBg, C.tabHighlightText
    elseif b:IsMouseOver() then
        bg, text = C.tabHoverBg, C.tabActiveText
    else
        bg, text = C.tabIdleBg, C.tabIdleText   -- tabIdleBg false = sem fundo
    end
    if bg then
        Rows.Paint(b.bg, bg)
        b.bg:Show()
    else
        b.bg:Hide()
    end
    b.text:SetTextColor(text[1], text[2], text[3], text[4] or 1)
    -- Sublinhado na aba ativa (tema EllesmereUI)
    local ul = C.tabUnderline
    if active and ul then
        b.underline:SetColorTexture(ul[1], ul[2], ul[3], ul[4] or 1)
        b.underline:Show()
    else
        b.underline:Hide()
    end
    Rows.Paint(b.badge.bg, C.badgeBg)
    if count > 0 then
        b.badgeText:SetText(count > 99 and "99+" or tostring(count))
        b.badge:Show()
    else
        b.badge:Hide()
    end
    b.count = count
end

-- Posiciona os botões no espaço do cabeçalho.
function Tabs.Layout()
    if not header then return end
    -- Só as abas visíveis (filtros sem mensagem ficam ocultos).
    local shown = {}
    for _, b in ipairs(buttons) do
        b.visible = isVisible(b)
        b:SetShown(b.visible)
        if b.visible then shown[#shown + 1] = b end
    end
    local texts, badges = {}, {}
    for i, b in ipairs(shown) do
        -- medido a cada layout: a fonte (Lato) pode terminar de carregar
        -- depois da primeira medida
        b.textW = Rows.TextWidth(Tabs.Label(b.tab), FONT)
        texts[i] = b.textW
        badges[i] = badgeWidth(b.count or 0)
    end
    local widths, textWidths = TabState.Fit(texts, badges, header:GetWidth() - 2 * MARGIN,
        PAD_MAX, PAD_MIN, SPACING, MIN_TEXT)
    local x = MARGIN
    for i, b in ipairs(shown) do
        local w = widths[i]
        b:ClearAllPoints()
        -- apoiadas na borda de cima da janela (Tab.png tem a base reta)
        b:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", x, 0)
        b:SetSize(w, TAB_H)
        -- nome + contador centralizados juntos no botão; o nome tem largura
        -- fixa, então um nome encurtado termina em "..."
        local bw = badges[i]
        local tw = textWidths[i]
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b, "LEFT", math.floor((w - tw - bw) / 2), 0)
        b.text:SetWidth(tw)
        b.badge:ClearAllPoints()
        b.badge:SetPoint("LEFT", b.text, "RIGHT", BADGE_GAP, 0)
        b.badge:SetSize(math.max(0, bw - BADGE_GAP), BADGE_H)
        x = x + w + SPACING
    end
end

function Tabs.Refresh()
    local relayout = false
    for _, b in ipairs(buttons) do
        local before = b.count or 0
        paint(b)
        if badgeWidth(before) ~= badgeWidth(b.count) then relayout = true end
        if (b.visible == true) ~= isVisible(b) then relayout = true end
    end
    if relayout then Tabs.Layout() end
end

-- Tamanho de fonte mudou nas opções.
function Tabs.ApplyFonts()
    for _, b in ipairs(buttons) do
        Rows.SetFont(b.text, FONT)
        Rows.StrongShadow(b.text)
        Rows.SetFont(b.badgeText, BADGE_FONT)
        b.textW = Rows.TextWidth(Tabs.Label(b.tab), FONT)
    end
    Tabs.Layout()
end

local function currentList()
    return TabState.List(ns.db, ns.store)
end

function Tabs.Select(tab)
    tab = TabState.Valid(tab, currentList())
    ns.store:SetActiveTab(tab)
    ns.db.activeTab = tab
    ns.MessageList.SetTab(tab)
    ns.CombatLog.OnTab(tab)
    Tabs.Refresh()
    Tabs.Layout()
end

local function createButton(tab)
    local b = CreateFrame("Button", nil, header)
    b.tab = tab
    b.bg = Rows.Themed(b, "tab")
    b.bg:SetAllPoints()
    b.underline = b:CreateTexture(nil, "ARTWORK")
    b.underline:SetPoint("BOTTOMLEFT", 0, 0)
    b.underline:SetPoint("BOTTOMRIGHT", 0, 0)
    b.underline:SetHeight(2)
    b.underline:Hide()
    b.text = b:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(b.text, FONT)
    Rows.StrongShadow(b.text)
    b.text:SetWordWrap(false)
    b.text:SetJustifyH("LEFT")
    b.text:SetText(Tabs.Label(tab))
    b.textW = Rows.TextWidth(Tabs.Label(tab), FONT)

    b.badge = CreateFrame("Frame", nil, b)
    b.badge.bg = Rows.Themed(b.badge, "pill")
    b.badge.bg:SetAllPoints()
    Rows.Paint(b.badge.bg, C.badgeBg)
    b.badgeText = b.badge:CreateFontString(nil, "OVERLAY")
    Rows.SetFont(b.badgeText, BADGE_FONT)
    b.badgeText:SetPoint("CENTER", 0, 0)
    b.badgeText:SetTextColor(1, 1, 1)
    b.badge:Hide()

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if customSpec(tab) then
                ns.Menu.Open(self, Tabs.Label(tab), {
                    { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(tab) end },
                })
            end
            return
        end
        Tabs.Select(tab)
    end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", ns.MainFrame.StartMove)
    b:SetScript("OnDragStop", ns.MainFrame.StopMove)
    b:SetScript("OnEnter", function() paint(b) end)
    b:SetScript("OnLeave", function() paint(b) end)
    return b
end

-- Refaz a barra a partir das opções e dos filtros criados.
function Tabs.Rebuild()
    if not header then return end
    local list = currentList()
    local inList = {}
    buttons = {}
    for i, key in ipairs(list) do
        local b = byKey[key] or createButton(key)
        byKey[key] = b
        b.text:SetText(Tabs.Label(key))
        buttons[i] = b
        inList[key] = true
    end
    for key, b in pairs(byKey) do
        if not inList[key] then b.visible = false; b:Hide() end
    end
    -- aba ativa desligada/removida: volta para Geral
    if not inList[ns.store.activeTab] then
        Tabs.Select("GERAL")
        return
    end
    Tabs.Refresh()
    Tabs.Layout()
end

local function create(frame)
    header = frame.header
    if header.title then header.title:Hide() end   -- as abas ocupam o lugar do título
    header:HookScript("OnSizeChanged", Tabs.Layout)
    Tabs.Rebuild()
end

------------------------------------------------------------------------
-- Filtros criados pelo usuário
------------------------------------------------------------------------
local function addView(spec)
    ns.store:AddView(spec.key, TabState.Predicate(spec, Rows.BattleNetTag))
end

-- Filtro sugerido para uma mensagem (sussurro: só aquela conversa).
function Tabs.FilterFor(msg)
    return TabState.FilterFor(msg, Rows.BattleNetTag)
end

-- Cria (ou abre, se já existe) o filtro de um canal e seleciona a aba.
-- quiet: criado automaticamente (sussurro novo): sem aviso no chat e sem
-- trocar de aba.
function Tabs.AddFilter(spec, quiet)
    if not spec then return end
    if not customSpec(spec.key) then
        local list = ns.db.customTabs
        list[#list + 1] = { key = spec.key, chatType = spec.chatType, channel = spec.channel,
            person = spec.person, label = spec.label }
        addView(spec)
        if not quiet then ns.Print(L.FILTER_ADDED:format(Tabs.Label(spec))) end
    end
    Tabs.Rebuild()
    if not quiet then Tabs.Select(spec.key) end
end

-- Sussurro (recebido ou enviado) de uma conversa que ainda não tem aba:
-- cria a aba daquela pessoa (opção autoWhisperTabs). A mensagem que abriu
-- a conversa entra na aba e, se foi recebida, conta como não lida.
local function autoWhisperTab(msg)
    if not ns.db.autoWhisperTabs or msg.test or msg.restored or msg.secret then return end
    local spec = Tabs.FilterFor(msg)
    if not spec or not TabState.IsConversation(spec.key) or customSpec(spec.key) then return end
    Tabs.AddFilter(spec, true)
    if not msg.isSelf and ns.store.activeTab ~= spec.key and ns.store.unread[spec.key] then
        ns.store.unread[spec.key] = 1
    end
end

function Tabs.RemoveFilter(key)
    local list = ns.db.customTabs
    for i = #list, 1, -1 do
        if list[i].key == key then
            local label = Tabs.Label(list[i])
            table.remove(list, i)
            ns.store:RemoveView(key)
            ns.Print(L.FILTER_REMOVED:format(label))
        end
    end
    Tabs.Rebuild()
end

function Tabs.HasFilter(key)
    return customSpec(key) ~= nil
end

-- Menu do botão direito na etiqueta de um balão (UI/Rows/Bubble.lua).
function Tabs.ShowFilterMenu(owner, msg)
    local spec = Tabs.FilterFor(msg)
    if not spec then return end
    local label = Tabs.Label(spec)
    local entries
    if customSpec(spec.key) then
        entries = {
            { text = L.MENU_OPEN_FILTER:format(label), fn = function() Tabs.Select(spec.key) end },
            { text = L.MENU_REMOVE_FILTER, fn = function() Tabs.RemoveFilter(spec.key) end },
        }
    else
        entries = {
            { text = L.MENU_ADD_FILTER:format(label), fn = function() Tabs.AddFilter(spec) end },
        }
    end
    ns.Menu.Open(owner, label, entries)
end

-- As visões existem antes do histórico restaurado e das mensagens do login
-- (AddView também indexa o que já estiver no store).
ns.On("DB_READY", function(db)
    db.customTabs = type(db.customTabs) == "table" and db.customTabs or {}
    for i = #db.customTabs, 1, -1 do
        local f = db.customTabs[i]
        if type(f) == "table" and type(f.key) == "string" and type(f.chatType) == "string" then
            addView(f)
        else
            table.remove(db.customTabs, i)
        end
    end
end)

-- Zera os contadores de todas as abas: chamado ao rolar a aba Geral (ver
-- MessageList) e quando eu envio uma mensagem.
function Tabs.ClearUnread()
    if not header then return end
    ns.store:ClearUnread()
    Tabs.Refresh()
end

ns.On("MESSAGE_ADDED", function(msg)
    if not header then return end
    -- Minha mensagem (sai pelo chat e volta como evento): já li o resto.
    -- As de /cb test não contam, para o exemplo mostrar os contadores.
    if msg.isSelf and not msg.test and not msg.restored then
        ns.store:ClearUnread()
    end
    local ok, err = pcall(autoWhisperTab, msg)
    if not ok then ns.ReportError(err) end
    Tabs.Refresh()
end)

ns.On("THEME_CHANGED", function()
    if header then
        Tabs.Refresh()
        Tabs.Layout()
    end
end)

-- Histórico cortado pode esvaziar uma aba.
ns.On("MESSAGES_TRIMMED", function()
    if header then Tabs.Refresh() end
end)

ns.On("ENABLE", function()
    ns.store:SetActiveTab(TabState.Valid(ns.db.activeTab, currentList()))
    ns.db.activeTab = ns.store.activeTab
    create(ns.MainFrame.Get())
    -- Uma fonte de addon (Lato) pode carregar depois das primeiras medidas;
    -- mede tudo de novo pouco depois do login.
    C_Timer.After(1, function()
        Rows.BumpFonts()
        Tabs.ApplyFonts()
        if ns.MessageList.Rebuild then ns.MessageList.Rebuild() end
    end)
end)
