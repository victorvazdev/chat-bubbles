-- UI/Rows/PlainLine.lua
-- Linha simples, sem balão: sistema, saque, dinheiro, XP, reputação,
-- conquistas e print de addons. Texto menor, na cor original da linha.

local _, ns = ...
local Config, Rows, Hyperlinks = ns.Config, ns.Rows, ns.Hyperlinks
local L = ns.L
local KIND, LAYOUT, C = Config.KIND, Config.LAYOUT, Config.COLORS

local PAD_X, PAD_Y = 2, 3   -- PAD_Y acima e abaixo: espaço entre linhas simples
-- Logo abaixo de um balão (ou faixa de chefe), a linha simples desce um pouco.
local function topPad(item)
    return PAD_Y + Rows.ExtraTop(item)
end

local SECRET_LINES = 2

-- Linha secreta: mostrada como chegou (msg.raw), igual ao chat nativo.
local function bodyText(msg)
    if msg.secret then
        -- IsSecret antes de comparar: comparar um valor secreto dá erro.
        if not ns.Compat.IsSecret(msg.raw) and msg.raw == nil then return L.SECRET_PLACEHOLDER end
        return msg.raw
    end
    return msg.text
end

local function measure(item, width)
    if item._w == width and item._layout then return item._layout.rowH end
    local msg, maxLines = item.msg, nil
    local h
    if msg.secret then
        local _, sh = Rows.SafeMeasure(bodyText(msg), LAYOUT.fontPlain, width - 2 * PAD_X)
        h = sh
        if not h then
            maxLines = SECRET_LINES
            h = SECRET_LINES * Rows.LineHeight(LAYOUT.fontPlain)
        end
    else
        local _, mh = Rows.Measure(bodyText(msg), LAYOUT.fontPlain, width - 2 * PAD_X)
        h = mh
    end
    local top = topPad(item)
    item._layout = { textW = width - 2 * PAD_X, rowH = h + top + PAD_Y + 1, maxLines = maxLines, top = top }
    item._w = width
    return item._layout.rowH
end

local function init(frame, item)
    if not frame.line then
        local f = Hyperlinks.CreateLinkFrame(frame)
        f:SetAllPoints(frame)
        f.text = Rows.FontString(f, LAYOUT.fontPlain)
        frame.line = f
    end
    local msg, lay = item.msg, item._layout
    if not lay then
        measure(item, frame:GetWidth())
        lay = item._layout
    end
    frame.line.text:ClearAllPoints()
    frame.line.text:SetPoint("TOPLEFT", frame.line, "TOPLEFT", PAD_X, -(lay.top or PAD_Y))
    Rows.EnsureFonts(frame.line)
    local fs = frame.line.text
    fs:SetWidth(lay.textW)
    if fs.SetMaxLines then fs:SetMaxLines(lay.maxLines or 0) end
    Rows.SetFont(fs, LAYOUT.fontPlain, bodyText(msg))
    Rows.StrongShadow(fs)   -- fora do balão: direto sobre o cenário
    fs:SetTextColor(msg.r or 1, msg.g or 1, msg.b or 1)
    if msg.secret then
        Rows.SafeSetText(fs, bodyText(msg), L.SECRET_PLACEHOLDER)
    else
        fs:SetText(bodyText(msg))
    end
end

Rows.Register(KIND.PLAIN, { template = "ChatBubblesRowPlainTemplate", Measure = measure, Init = init })
