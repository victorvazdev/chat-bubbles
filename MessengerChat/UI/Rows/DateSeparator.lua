-- UI/Rows/DateSeparator.lua
-- Date separator ("Today", "Yesterday", dd/mm/yyyy) when the day changes.
-- The label is computed at draw time, so it stays right after midnight.

local _, ns = ...
local Rows, Timeline = ns.Rows, ns.Timeline
local L = ns.L
local LAYOUT, C = ns.Config.LAYOUT, ns.Config.COLORS

local ROW_H, PILL_H, PILL_PAD = 28, 18, 10

local function measure()
    return ROW_H
end

local function init(frame, item)
    if not frame.date then
        local f = CreateFrame("Frame", nil, frame)
        f.bg = Rows.Themed(f, "pill")
        f.bg:SetAllPoints()
        f.text = Rows.FontString(f, LAYOUT.fontDate, "CENTER")
        f.text:SetWordWrap(false)
        f.text:SetPoint("CENTER")
        f:SetPoint("CENTER", frame, "CENTER", 0, 0)
        frame.date = f
    end
    local label = Timeline.DayLabel(item.time, time(),
        { today = L.TODAY, yesterday = L.YESTERDAY, fmt = L.DATE_FMT })
    local f = frame.date
    Rows.EnsureFonts(f)
    f:SetSize(Rows.TextWidth(label, LAYOUT.fontDate) + 2 * PILL_PAD, PILL_H)
    Rows.Paint(f.bg, C.dateBg)
    f.text:SetTextColor(C.dateText[1], C.dateText[2], C.dateText[3])
    f.text:SetText(label)
end

Rows.Register(ns.Timeline.DATE, { template = "MessengerChatRowDateTemplate", Measure = measure, Init = init })
