-- UI/Rows/Bubble.lua
-- Balão de conversa (jogadores e NPCs) e balão neutro de valor secreto.
--
--  ┌────────────────────────────────────┐
--  │ Nome [Etiqueta]                    │  cabeçalho: só no 1º balão do grupo
--  │ Texto quebrado na largura máxima   │
--  │ do balão (78% da lista)      14:02 │  horário no canto, espaço reservado
--  └────────────────────────────────────┘
--
-- Minhas mensagens: à direita, verde-escuro, sem nome (só a etiqueta).
-- NPC: fundo pergaminho, nome em cor fixa, etiqueta "NPC".
-- Secreto: balão neutro com borda tracejada, cadeado e "em combate". O texto
-- é a linha formatada como chegou (msg.raw, possivelmente secreta), sem nome
-- separado, sem agrupar, sem cor de classe. Se não der para medir, a altura
-- é fixa em SECRET_LINES linhas. Depois do combate, Ingest/Recovery.lua
-- transforma a mensagem em balão normal.

local _, ns = ...
local Config, Rows, Hyperlinks = ns.Config, ns.Rows, ns.Hyperlinks
local L = ns.L
local KIND, LAYOUT, C = Config.KIND, Config.LAYOUT, Config.COLORS

local YELL = {
    CHAT_MSG_YELL = true, CHAT_MSG_MONSTER_YELL = true, CHAT_MSG_RAID_WARNING = true,
}
local INCOMING_WHISPER = { CHAT_MSG_WHISPER = true, CHAT_MSG_BN_WHISPER = true }
local LOCK = "|TInterface\\PetBattles\\PetBattle-LockIcon:12:12:0:0|t "
local SECRET_LINES = 3

local function bodyText(msg)
    if msg.secret then
        -- IsSecret antes de comparar: comparar um valor secreto dá erro.
        if not ns.Compat.IsSecret(msg.raw) and msg.raw == nil then return L.SECRET_PLACEHOLDER end
        return msg.raw
    end
    return msg.text
end

local function textDelta(msg)
    return YELL[msg.event] and LAYOUT.fontYell or 0
end

local function bgColor(msg)
    if msg.secret then return C.bubbleSecret end
    if msg.isSelf then return C.bubbleSelf end
    if msg.isNPC then return C.bubbleNPC end
    if INCOMING_WHISPER[msg.event] then return C.bubbleWhisper end
    return C.bubbleOther
end

local function nameColor(msg)
    if msg.isNPC then return C.npcName end
    return Rows.ClassColor(msg.senderGUID) or Rows.TypeColor(msg)
end

local function labelColor(msg)
    if msg.isNPC then return C.npcName end
    return Rows.TypeColor(msg)
end

-- Cabeçalho do balão, ou nil.
local function header(item)
    local msg = item.msg
    if msg.secret then
        return { label = LOCK .. L.IN_COMBAT, labelColor = C.muted }
    end
    if item.continued then return nil end
    local h = { label = Rows.Label(msg), labelColor = labelColor(msg) }
    if msg.isSelf then
        if msg.isOutgoing and msg.target then
            h.label = (h.label or "") .. " " .. L.TO_PREFIX .. " " .. Rows.DisplayName(msg.target, msg.bnSenderID)
        end
    elseif msg.sender then
        h.name = Rows.SenderMarkup(msg, nameColor(msg))
    end
    if not h.name and not h.label then return nil end
    return h
end

local function measure(item, width)
    if item._w == width and item._layout then return item._layout.rowH end
    local msg = item.msg
    local maxW = math.floor(width * Rows.BubbleRatio())
    local timeText = Rows.TimeText(msg)
    local timeW = Rows.TextWidth(timeText, LAYOUT.fontTime) + LAYOUT.timeGap
    local textMaxW = math.max(40, maxW - 2 * LAYOUT.padX - timeW)
    local textW, textH, maxLines
    if msg.secret then
        textW, textH = Rows.SafeMeasure(bodyText(msg), 0, textMaxW)
        if not textW then
            textW = textMaxW
            textH = SECRET_LINES * Rows.LineHeight(0)
            maxLines = SECRET_LINES
        end
    else
        textW, textH = Rows.Measure(bodyText(msg), textDelta(msg), textMaxW)
    end

    local h = header(item)
    local nameW, labelW, headerW, headerH = 0, 0, 0, 0
    if h then
        if h.name then nameW = Rows.TextWidth(h.name, LAYOUT.fontName) end
        if h.label then labelW = Rows.TextWidth(h.label, LAYOUT.fontLabel) + 2 * LAYOUT.pillPadX end
        headerW = nameW + labelW + ((nameW > 0 and labelW > 0) and 6 or 0)
        headerH = math.max(h.name and Rows.LineHeight(LAYOUT.fontName) or 0,
            h.label and LAYOUT.pillHeight or 0)
    end

    local innerW = math.max(textW + timeW, headerW)
    local bubbleW = math.min(innerW + 2 * LAYOUT.padX, maxW)
    local bubbleH = 2 * LAYOUT.padY + textH + (h and (headerH + LAYOUT.nameGap) or 0)
    local gap = item.continued and LAYOUT.gapGrouped or LAYOUT.gap

    item._layout = {
        header = h, timeText = timeText, textW = textW, textH = textH, maxLines = maxLines,
        nameW = nameW, labelW = labelW, headerH = headerH,
        bubbleW = bubbleW, bubbleH = bubbleH, gap = gap, rowH = bubbleH + gap,
    }
    item._w = width
    return item._layout.rowH
end

local function build(frame)
    local b = Hyperlinks.CreateLinkFrame(frame)
    -- Três fundos, um visível por vez: todos os cantos iguais (mensagem
    -- agrupada) ou, na primeira mensagem do remetente, o canto superior do
    -- lado de quem fala mais fechado (esquerdo para os outros, direito
    -- para as minhas), como no protótipo.
    b.round = Rows.Themed(b, "bubble")
    b.round:SetAllPoints()
    b.tailLeft = Rows.Themed(b, "tailLeft")
    b.tailLeft:SetAllPoints()
    b.tailRight = Rows.Themed(b, "tailRight")
    b.tailRight:SetAllPoints()
    b.dash = Rows.Themed(b, "dashed", "BORDER")
    b.dash:SetAllPoints()
    b.pill = Rows.Themed(b, "pill", "BORDER")
    b.name = Rows.FontString(b, LAYOUT.fontName)
    b.name:SetWordWrap(false)
    -- Área clicável sobre a etiqueta (canal/tipo): botão direito abre o
    -- menu de filtro; esquerdo abre o filtro, se já existir.
    b.labelHit = CreateFrame("Button", nil, b)
    b.labelHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.labelHit:SetScript("OnClick", function(self, button)
        local msg = b.msg
        if not msg then return end
        if button == "RightButton" then
            ns.Tabs.ShowFilterMenu(self, msg)
        else
            local spec = ns.Tabs.FilterFor(msg)
            if spec and ns.Tabs.HasFilter(spec.key) then ns.Tabs.Select(spec.key) end
        end
    end)
    b.labelHit:Hide()
    b.label = Rows.FontString(b, LAYOUT.fontLabel, "CENTER")
    b.label:SetWordWrap(false)
    b.text = Rows.FontString(b, 0)
    b.time = Rows.FontString(b, LAYOUT.fontTime, "RIGHT")
    b.time:SetWordWrap(false)
    frame.bubble = b
end

local function init(frame, item)
    if not frame.bubble then build(frame) end
    local b, msg = frame.bubble, item.msg
    Rows.EnsureFonts(b)
    local lay = item._layout
    if not lay then
        measure(item, Rows.ContentWidth(frame:GetParent():GetWidth()))
        lay = item._layout
    end

    b:ClearAllPoints()
    b:SetSize(lay.bubbleW, lay.bubbleH)
    if msg.isSelf then
        b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -lay.gap)
    else
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -lay.gap)
    end
    -- Balão secreto fica com todos os cantos iguais: o contorno tracejado
    -- (BubbleDashed.png) só existe nesse formato.
    local bg = b.round
    if not item.continued and not msg.secret then
        bg = msg.isSelf and b.tailRight or b.tailLeft
    end
    b.round:SetShown(bg == b.round)
    b.tailLeft:SetShown(bg == b.tailLeft)
    b.tailRight:SetShown(bg == b.tailRight)
    Rows.Paint(bg, bgColor(msg))
    if msg.secret then
        Rows.Paint(b.dash, C.muted)
        b.dash:Show()
    else
        b.dash:Hide()
    end

    local top = -LAYOUT.padY
    local h = lay.header
    b.name:Hide()
    b.pill:Hide()
    b.label:Hide()
    b.labelHit:Hide()
    b.msg = msg
    if h then
        local x = LAYOUT.padX
        if h.name then
            b.name:ClearAllPoints()
            b.name:SetPoint("TOPLEFT", b, "TOPLEFT", x, top)
            Rows.SetFont(b.name, LAYOUT.fontName, h.name)
            b.name:SetText(h.name)
            b.name:Show()
            x = x + lay.nameW + 6
        end
        if h.label then
            local lc = h.labelColor
            local pillTop = top - math.floor((lay.headerH - LAYOUT.pillHeight) / 2)
            b.pill:ClearAllPoints()
            b.pill:SetPoint("TOPLEFT", b, "TOPLEFT", x, pillTop)
            b.pill:SetSize(lay.labelW, LAYOUT.pillHeight)
            b.pill:SetVertexColor(lc[1], lc[2], lc[3], 0.20)
            b.pill:Show()
            b.label:ClearAllPoints()
            b.label:SetPoint("CENTER", b.pill, "CENTER", 0, 0)
            b.label:SetText(h.label)
            b.label:SetTextColor(lc[1], lc[2], lc[3])
            b.label:Show()
            if not msg.secret and ns.Tabs.FilterFor(msg) then
                b.labelHit:ClearAllPoints()
                b.labelHit:SetAllPoints(b.pill)
                b.labelHit:Show()
            end
        end
        top = top - lay.headerH - LAYOUT.nameGap
    end

    Rows.SetFont(b.text, textDelta(msg), bodyText(msg))
    local tc = (YELL[msg.event] and not msg.secret) and Rows.TypeColor(msg) or C.bubbleText
    if msg.secret then tc = C.muted end
    b.text:SetTextColor(tc[1], tc[2], tc[3])
    b.text:ClearAllPoints()
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", LAYOUT.padX, top)
    b.text:SetWidth(lay.textW)
    if b.text.SetMaxLines then b.text:SetMaxLines(lay.maxLines or 0) end
    if msg.secret then
        Rows.SafeSetText(b.text, bodyText(msg), L.SECRET_PLACEHOLDER)
    else
        b.text:SetText(bodyText(msg))
    end

    b.time:ClearAllPoints()
    b.time:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -LAYOUT.padX, LAYOUT.padY - 1)
    b.time:SetTextColor(C.time[1], C.time[2], C.time[3])
    b.time:SetText(lay.timeText)
end

local def = { template = "ChatBubblesRowBubbleTemplate", Measure = measure, Init = init }
Rows.Register(KIND.BUBBLE, def)
Rows.Register(KIND.SECRET, def)
