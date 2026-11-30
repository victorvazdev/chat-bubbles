-- UI/FallbackList.lua
-- Fallback list: the MessageStore as plain text in a
-- ScrollingMessageFrame, with a diagnostic prefix (time, tab, kind).
-- Used only if the client has no ScrollBox (see UI/MessageList.lua).

local _, ns = ...
local Config = ns.Config
local L = ns.L
local KIND = Config.KIND

local MessageList = {}
ns.FallbackList = MessageList

local smf

local function label(msg)
    if msg.isNPC then
        if ns.Config.IsYell(msg) then return L.LABEL_NPC .. " · " .. L.LABEL_YELL end
        return L.LABEL_NPC
    end
    if msg.chatType == "CHANNEL" then
        if msg.channelIndex and msg.channelName then
            return msg.channelIndex .. ". " .. msg.channelName
        end
        return msg.channelName or "?"
    end
    return msg.chatType and L["LABEL_" .. msg.chatType] or "?"
end

-- Diagnostic text of a non-secret message.
function MessageList.Describe(msg)
    local hhmm = date("%H:%M", msg.time)
    local tag = "|cff888888" .. hhmm .. " " .. (msg.tab or "GERAL") .. "|r "
    if msg.kind == KIND.PLAIN then
        return tag .. msg.text
    end
    local who = msg.sender or "?"
    if msg.isSelf and msg.target then who = who .. " " .. L.TO_PREFIX .. " " .. msg.target end
    if msg.isSelf then who = who .. " (eu)" end
    local flags = msg.prefiltered and " |cffff8800[sem filtro]|r" or ""
    if msg.kind == KIND.EMOTE then
        return tag .. "|cffff9933* " .. (msg.chatType == "EMOTE" and (who .. " ") or "") .. msg.text .. "|r" .. flags
    end
    if msg.kind == KIND.BOSS then
        return tag .. "|cffff3333[!] " .. msg.text .. "|r" .. flags
    end
    return tag .. "[" .. label(msg) .. "] " .. who .. ": " .. msg.text .. flags
end

local function render(msg)
    if not smf then return end
    if msg.secret then
        -- The full secret path (SetText on a FontString) came in
        -- Phase 5; the SMF cannot receive the secret value from our code.
        smf:AddMessage(L.SECRET_PLACEHOLDER, 0.6, 0.6, 0.6)
        return
    end
    smf:AddMessage(MessageList.Describe(msg), msg.r or 1, msg.g or 1, msg.b or 1)
end

local function create(body)
    smf = CreateFrame("ScrollingMessageFrame", nil, body)
    smf:SetAllPoints(body)
    smf:SetFontObject(ChatFontNormal)
    smf:SetJustifyH("LEFT")
    smf:SetFading(false)
    smf:SetMaxLines(ns.db.historyLimit or 2000)
    ns.Hyperlinks.Enable(smf)

    smf:EnableMouseWheel(true)
    smf:SetScript("OnMouseWheel", function(self, delta)
        local steps = IsShiftKeyDown() and 10 or 3
        if delta > 0 then
            if IsControlKeyDown() then self:ScrollToTop() else
                for _ = 1, steps do self:ScrollUp() end
            end
        else
            if IsControlKeyDown() then self:ScrollToBottom() else
                for _ = 1, steps do self:ScrollDown() end
            end
        end
    end)
end

-- Called by MessageList when the ScrollBox does not exist.
function MessageList.Start(body)
    create(body)
    for _, msg in ns.store:Iterate("GERAL") do render(msg) end
    ns.On("MESSAGE_ADDED", render)
end
