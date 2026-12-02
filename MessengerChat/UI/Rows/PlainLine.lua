-- UI/Rows/PlainLine.lua
-- Plain line, no bubble: system, loot, money, XP, reputation,
-- achievements and addon prints. Smaller text, in the line's original color.

local _, ns = ...
local Config, Rows, Hyperlinks = ns.Config, ns.Rows, ns.Hyperlinks
local L = ns.L
local KIND, LAYOUT, C = Config.KIND, Config.LAYOUT, Config.COLORS

local PAD_X, PAD_Y = 2, 3   -- PAD_Y above and below: space between plain lines
-- Right below a bubble (or boss banner), the plain line moves down a little.
local function topPad(item)
    return PAD_Y + Rows.ExtraTop(item)
end

local SECRET_LINES = 2

-- Secret line: shown as it came (msg.raw), like the native chat.
local function bodyText(msg)
    if msg.secret then
        -- IsSecret before comparing: comparing a secret value raises an error.
        if not ns.Compat.IsSecret(msg.raw) and msg.raw == nil then return L.SECRET_PLACEHOLDER end
        return msg.raw
    end
    return ns.Hyperlinks.Linkify(msg.text)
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
    Rows.StrongShadow(fs)   -- outside a bubble: straight over the scenery
    fs:SetTextColor(msg.r or 1, msg.g or 1, msg.b or 1)
    if msg.secret then
        Rows.SafeSetText(fs, bodyText(msg), L.SECRET_PLACEHOLDER)
    else
        fs:SetText(bodyText(msg))
    end
end

Rows.Register(KIND.PLAIN, { template = "MessengerChatRowPlainTemplate", Measure = measure, Init = init })
