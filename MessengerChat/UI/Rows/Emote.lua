-- UI/Rows/Emote.lua
-- Emotes (/e, text emotes and NPC emotes): centered orange line,
-- no bubble. The client has no italic font by default; the emphasis comes from
-- the color and the centering.
--   CHAT_MSG_EMOTE: the text comes without the name ("dances."), so the
--   (clickable) name goes in front. TEXT_EMOTE and MONSTER_EMOTE come complete.

local _, ns = ...
local Config, Rows, Hyperlinks = ns.Config, ns.Rows, ns.Hyperlinks
local KIND, LAYOUT, C = Config.KIND, Config.LAYOUT, Config.COLORS

local PAD_Y = 3
local WIDTH_RATIO = 0.9

local function bodyText(msg)
    if msg.event == "CHAT_MSG_EMOTE" and msg.sender then
        return Rows.SenderMarkup(msg, C.emote) .. " " .. ns.Hyperlinks.Linkify(msg.text)
    end
    return ns.Hyperlinks.Linkify(msg.text)
end

local function measure(item, width)
    if item._w == width and item._layout then return item._layout.rowH end
    local textW = math.floor(width * WIDTH_RATIO)
    local _, h = Rows.Measure(bodyText(item.msg), 0, textW)
    -- right below a bubble, moves down a little (like plain lines)
    local top = PAD_Y + Rows.ExtraTop(item)
    item._layout = { textW = textW, rowH = h + top + PAD_Y, top = top }
    item._w = width
    return item._layout.rowH
end

local function init(frame, item)
    if not frame.emote then
        local f = Hyperlinks.CreateLinkFrame(frame)
        f:SetAllPoints(frame)
        f.text = Rows.FontString(f, 0, "CENTER")
        frame.emote = f
    end
    local lay = item._layout
    if not lay then
        measure(item, frame:GetWidth())
        lay = item._layout
    end
    frame.emote.text:ClearAllPoints()
    frame.emote.text:SetPoint("TOP", frame.emote, "TOP", 0, -(lay.top or PAD_Y))
    Rows.EnsureFonts(frame.emote)
    local fs = frame.emote.text
    fs:SetWidth(lay.textW)
    Rows.SetFont(fs, 0, bodyText(item.msg))
    Rows.StrongShadow(fs)   -- outside a bubble: straight over the scenery
    fs:SetTextColor(C.emote[1], C.emote[2], C.emote[3])
    fs:SetText(bodyText(item.msg))
end

Rows.Register(KIND.EMOTE, { template = "MessengerChatRowEmoteTemplate", Measure = measure, Init = init })
