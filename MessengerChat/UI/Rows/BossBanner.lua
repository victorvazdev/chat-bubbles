-- UI/Rows/BossBanner.lua
-- Boss emote (CHAT_MSG_RAID_BOSS_EMOTE): highlighted banner across the full
-- width of the list.

local _, ns = ...
local Config, Rows, Hyperlinks = ns.Config, ns.Rows, ns.Hyperlinks
local KIND, LAYOUT, C = Config.KIND, Config.LAYOUT, Config.COLORS

local PAD_X, PAD_Y, GAP = 12, 7, 6

local function measure(item, width)
    if item._w == width and item._layout then return item._layout.rowH end
    local textW = width - 2 * PAD_X
    local _, h = Rows.Measure(item.msg.text, LAYOUT.fontBoss, textW)
    item._layout = { textW = textW, bandH = h + 2 * PAD_Y, rowH = h + 2 * PAD_Y + 2 * GAP }
    item._w = width
    return item._layout.rowH
end

local function init(frame, item)
    if not frame.band then
        local f = Hyperlinks.CreateLinkFrame(frame)
        f.bg = Rows.Themed(f, "banner")
        f.bg:SetAllPoints()
        f.text = Rows.FontString(f, LAYOUT.fontBoss, "CENTER")
        f.text:SetPoint("TOP", f, "TOP", 0, -PAD_Y)
        frame.band = f
    end
    local lay = item._layout
    if not lay then
        measure(item, frame:GetWidth())
        lay = item._layout
    end
    local f = frame.band
    Rows.EnsureFonts(f)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -GAP)
    f:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -GAP)
    f:SetHeight(lay.bandH)
    Rows.Paint(f.bg, C.bossBg)
    f.text:SetWidth(lay.textW)
    Rows.SetFont(f.text, LAYOUT.fontBoss, item.msg.text)
    f.text:SetTextColor(C.bossText[1], C.bossText[2], C.bossText[3])
    f.text:SetText(item.msg.text)
end

Rows.Register(KIND.BOSS, { template = "MessengerChatRowBossTemplate", Measure = measure, Init = init })
