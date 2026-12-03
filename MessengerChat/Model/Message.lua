-- Model/Message.lua
-- Normalizes the chat payload into a single record, used by the store and
-- by the list rows. Pure Lua (depends only on Compat and Config).
--
-- Golden rule for secret values: every field coming from the game goes through
-- Compat.IsSecret BEFORE any type(), comparison, concatenation or
-- string.*. A secret record keeps the formatted text (raw) as it came and
-- nothing else is extracted from it.
--
-- Record fields:
--   id, time (epoch), event, chatType ("SAY", "CHANNEL"...), kind (Config.KIND),
--   tab, text, sender, senderGUID, target (sent whisper), isSelf,
--   isOutgoing, isNPC, channelIndex, channelName, bnSenderID, lineID,
--   r, g, b (the line's original color), raw (Blizzard's formatted text),
--   secret (bool), prefiltered (bool: args from before third-party filters)

local _, ns = ...
local Compat, Config = ns.Compat, ns.Config
local KIND = Config.KIND

local Message = {}
ns.Message = Message

-- Position of the CHAT_MSG_* arguments (checked in a client 16001 dump).
Message.ARG = {
    TEXT = 1, SENDER = 2, LANGUAGE = 3, CHANNEL_STRING = 4, TARGET = 5,
    FLAGS = 6, ZONE_CHANNEL_ID = 7, CHANNEL_INDEX = 8, CHANNEL_BASE = 9,
    LANGUAGE_ID = 10, LINE_ID = 11, GUID = 12, BN_SENDER_ID = 13,
}
local A = Message.ARG

-- Readable value of the requested type, or nil (secret or wrong type).
local function readable(v, wanted)
    if Compat.IsSecret(v) then return nil end
    if type(v) ~= wanted then return nil end
    return v
end
Message.Readable = readable

function Message.ChatType(event)
    if Compat.IsSecret(event) or type(event) ~= "string" then return nil end
    return (string.gsub(event, "^CHAT_MSG_", ""))
end

-- Keeps each link on one line when wrapping: spaces inside the link's visible
-- text become non-breaking (the client still breaks a link that is wider
-- than a whole line), and links glued together ("][") get a space between
-- them so the line can break there.
local NBSP = "\194\160"

local function noBreaks(head, shown, tail)
    return head .. (string.gsub(shown, " ", NBSP)) .. tail
end

function Message.KeepLinksWhole(text)
    if type(text) ~= "string" or not string.find(text, "|H", 1, true) then return text end
    text = string.gsub(text, "(|H.-|h)(.-)(|h)", noBreaks)
    text = string.gsub(text, "(|h|r)(|c[^|]*|H)", "%1 %2")
    text = string.gsub(text, "(|h|r)(|H)", "%1 %2")
    return text
end

-- Web addresses in a message become clickable links of our own (the click
-- opens a box to copy them; UI/Hyperlinks.lua). Accepts http://, https://
-- and www.; trailing punctuation ("site.com.") is not part of the address.
-- The game's escape sequences are kept untouched: hyperlinks (|H...|h...|h),
-- colors (|c...), textures (|T...|t, |A...|a) and Battle.net names (|K...|k).
Message.URL_PREFIX = "url:"
Message.URL_COLOR = "|cff66bbff"
local URL_PATTERNS = { "[Hh][Tt][Tt][Pp][Ss]?://[^%s|<>\"]+", "[Ww][Ww][Ww]%.[^%s|<>\"]+" }

-- Addresses in a plain run of text (no escape sequences): { { url, first, last } }.
function Message.FindURLs(s)
    local out, pos = {}, 1
    while true do
        local first, last
        for _, pattern in ipairs(URL_PATTERNS) do
            local a, b = string.find(s, pattern, pos)
            if a and (not first or a < first) then first, last = a, b end
        end
        if not first then break end
        local url = string.gsub(string.sub(s, first, last), "[%.,;:!%?%)%]}'\"]+$", "")
        last = first + #url - 1
        if #url > 4 and not string.find(url, "^[Ww][Ww][Ww]%.$") then
            out[#out + 1] = { url = url, first = first, last = last }
        end
        pos = math.max(last, first) + 1
    end
    return out
end

local function linkifyRun(run, linkType)
    local urls = Message.FindURLs(run)
    if #urls == 0 then return run end
    local parts, pos = {}, 1
    for _, u in ipairs(urls) do
        parts[#parts + 1] = string.sub(run, pos, u.first - 1)
        parts[#parts + 1] = Message.URL_COLOR .. "|H" .. linkType .. u.url .. "|h" .. u.url .. "|h|r"
        pos = u.last + 1
    end
    parts[#parts + 1] = string.sub(run, pos)
    return table.concat(parts)
end

-- Escape sequence starting at `i` (text[i] == "|"): returns its end, or nil.
local function escapeEnd(text, i)
    local c = string.sub(text, i + 1, i + 1)
    if c == "H" then
        local _, e = string.find(text, "|h.-|h", i + 2)
        return e
    elseif c == "c" then
        return i + 9
    elseif c == "T" or c == "A" or c == "K" then
        local _, e = string.find(text, "|" .. string.lower(c), i + 2, true)
        return e
    end
    return i + 1   -- |r, ||, |n...
end

-- text with its addresses turned into links. linkType: "addon:<addon>:url:".
function Message.LinkifyURLs(text, linkType)
    if type(text) ~= "string" then return text end
    if not (string.find(text, "://", 1, true) or string.find(string.lower(text), "www.", 1, true)) then
        return text
    end
    local parts, pos, len = {}, 1, #text
    while pos <= len do
        local bar = string.find(text, "|", pos, true)
        if not bar then
            parts[#parts + 1] = linkifyRun(string.sub(text, pos), linkType)
            break
        end
        if bar > pos then parts[#parts + 1] = linkifyRun(string.sub(text, pos, bar - 1), linkType) end
        local e = escapeEnd(text, bar) or len
        parts[#parts + 1] = string.sub(text, bar, e)
        pos = e + 1
    end
    return table.concat(parts)
end

-- Address inside one of our links ("addon:<addon>:url:<address>"), or nil.
function Message.URLFromLink(link, linkType)
    if type(link) ~= "string" then return nil end
    local n = #linkType
    if string.sub(link, 1, n) ~= linkType then return nil end
    local url = string.sub(link, n + 1)
    return url ~= "" and url or nil
end

-- Message text as the reader sees it, for copying: game links keep their
-- visible text ("[Item]"), colors, textures and Battle.net name codes go away.
function Message.PlainText(text)
    if type(text) ~= "string" then return "" end
    text = string.gsub(text, "|H.-|h(.-)|h", "%1")
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    text = string.gsub(text, "|T.-|t", "")
    text = string.gsub(text, "|A.-|a", "")
    text = string.gsub(text, "|K.-|k", "")
    text = string.gsub(text, "||", "|")
    return text
end

-- Player to invite to the group (or ask to join) from a message: the author
-- of any player message, or the recipient of a whisper I sent. Returns the
-- name (with realm, as it came) and the GUID when known. nil for Battle.net,
-- NPC, system lines, secret messages and my own messages in other chats.
local BATTLE_NET = { BN_WHISPER = true, BN_WHISPER_INFORM = true, BN_INLINE_TOAST_BROADCAST = true }
function Message.GroupPartner(msg)
    if type(msg) ~= "table" or msg.secret or msg.isNPC or msg.bnSenderID or msg.bnTag then return nil end
    if not msg.chatType or BATTLE_NET[msg.chatType] then return nil end
    if msg.chatType == "WHISPER_INFORM" then
        if type(msg.target) ~= "string" or msg.target == "" then return nil end
        return msg.target, msg.targetGUID
    end
    if msg.isSelf or type(msg.sender) ~= "string" or msg.sender == "" then return nil end
    return msg.sender, msg.senderGUID
end

-- Slash command that opens the chat on a message's channel ("/p ", "/1 ",
-- "/w Name "), or nil when there is none (NPC, system, Battle.net, secret).
local SLASH = {
    SAY = "/s", YELL = "/y", EMOTE = "/e", TEXT_EMOTE = "/e",
    PARTY = "/p", PARTY_LEADER = "/p",
    RAID = "/ra", RAID_LEADER = "/ra", RAID_WARNING = "/rw",
    INSTANCE_CHAT = "/i", INSTANCE_CHAT_LEADER = "/i",
    GUILD = "/g", OFFICER = "/o",
}

function Message.SlashFor(msg)
    if not msg or msg.secret or msg.isNPC then return nil end
    local t = msg.chatType
    if t == "CHANNEL" then
        return type(msg.channelIndex) == "number" and msg.channelIndex > 0
            and ("/" .. msg.channelIndex .. " ") or nil
    end
    if t == "WHISPER" or t == "WHISPER_INFORM" then
        local who = msg.isOutgoing and msg.target or msg.sender
        return type(who) == "string" and who ~= "" and ("/w " .. who .. " ") or nil
    end
    return SLASH[t] and (SLASH[t] .. " ") or nil
end

-- Text as it shows on screen (no color or link codes) and the byte span of
-- each link's visible text in it: { plain, { {first, last}, ... } }. Codes
-- take no room, so the plain text wraps exactly like the original. nil when
-- there is no link or the text has something with a width of its own
-- (icons |T |A, protected names |K, escaped pipes ||).
function Message.LinkSpans(text)
    if Compat.IsSecret(text) or type(text) ~= "string" or not string.find(text, "|H", 1, true) then
        return nil
    end
    if string.find(text, "||", 1, true) or string.find(text, "|[TAK]") then return nil end
    local out, spans = {}, {}
    local len, i, n = 0, 1, #text
    local function put(s)
        out[#out + 1] = s
        len = len + #s
    end
    while i <= n do
        local c = string.sub(text, i, i)
        if c ~= "|" then
            local j = string.find(text, "|", i, true) or (n + 1)
            put(string.sub(text, i, j - 1))
            i = j
        else
            local code = string.sub(text, i + 1, i + 1)
            if code == "c" then
                local hex = string.match(text, "^|c%x%x%x%x%x%x%x%x", i)
                if hex then
                    i = i + #hex
                else
                    local named = string.match(text, "^|cn[^:|]*:", i)   -- |cnIQ4: color names
                    if not named then return nil end
                    i = i + #named
                end
            elseif code == "r" then
                i = i + 2
            elseif code == "H" then
                local _, dataEnd = string.find(text, "|h", i + 2, true)
                if not dataEnd then return nil end
                local closeStart, closeEnd = string.find(text, "|h", dataEnd + 1, true)
                if not closeStart then return nil end
                local shown = string.sub(text, dataEnd + 1, closeStart - 1)
                if string.find(shown, "|", 1, true) then
                    -- color codes inside the link text: keep only the letters
                    shown = string.gsub(shown, "|c%x%x%x%x%x%x%x%x", "")
                    shown = string.gsub(shown, "|r", "")
                    if string.find(shown, "|", 1, true) then return nil end
                end
                if #shown > 0 then
                    spans[#spans + 1] = { len + 1, len + #shown }
                    put(shown)
                end
                i = closeEnd + 1
            else
                return nil
            end
        end
    end
    if #spans == 0 then return nil end
    return table.concat(out), spans
end

-- Greedy word wrap like the FontString's: breaks only at ASCII spaces (the
-- NBSP inside links never breaks) and at "\n". widthOf(s) is the unwrapped
-- width of s. Returns { {first, last}, ... } byte ranges per line (the space
-- at a break belongs to no line), or nil when a single word is wider than
-- maxW (the client would then cut it somewhere we cannot predict).
function Message.WrapLines(text, maxW, widthOf)
    local lines = {}
    local pos, n = 1, #text
    while pos <= n + 1 do
        local nl = string.find(text, "\n", pos, true)
        local stop = nl and (nl - 1) or n
        local lineStart, lineEnd = pos, pos - 1
        local i = pos
        while i <= stop + 1 do
            local sp = string.find(text, " ", i, true)
            local wordEnd = (sp and sp <= stop) and (sp - 1) or stop
            if lineEnd < lineStart then
                lineEnd = wordEnd
                if widthOf(string.sub(text, lineStart, lineEnd)) > maxW then return nil end
            elseif widthOf(string.sub(text, lineStart, wordEnd)) <= maxW then
                lineEnd = wordEnd
            else
                lines[#lines + 1] = { lineStart, lineEnd }
                lineStart, lineEnd = i, wordEnd
                if widthOf(string.sub(text, lineStart, lineEnd)) > maxW then return nil end
            end
            i = wordEnd + 2
        end
        lines[#lines + 1] = { lineStart, lineEnd }
        if not nl then break end
        pos = nl + 1
    end
    return lines
end

-- Rectangles of each span inside the wrapped text: { {x, line, w}, ... }
-- (line counts from 1). Spans are byte ranges of text (Message.LinkSpans).
function Message.SpanRects(text, spans, maxW, widthOf)
    local lines = Message.WrapLines(text, maxW, widthOf)
    if not lines then return nil end
    local out = {}
    for _, span in ipairs(spans) do
        for li, line in ipairs(lines) do
            if span[1] >= line[1] and span[1] <= line[2] then
                local last = math.min(span[2], line[2])
                out[#out + 1] = {
                    span[1] > line[1] and widthOf(string.sub(text, line[1], span[1] - 1)) or 0,
                    li,
                    widthOf(string.sub(text, span[1], last)),
                }
                break
            end
        end
    end
    return out, #lines
end

-- Same character? Accepts "Name" and "Name-Realm".
local function sameName(a, b)
    if not a or not b then return false end
    if a == b then return true end
    local shortA = string.match(a, "^([^%-]+)") or a
    local shortB = string.match(b, "^([^%-]+)") or b
    -- Only compares without the realm if one of them came without a realm.
    if (shortA == a or shortB == b) and shortA == shortB then return true end
    return false
end

local function color(msg, r, g, b)
    msg.r = readable(r, "number")
    msg.g = readable(g, "number")
    msg.b = readable(b, "number")
    if not (msg.r and msg.g and msg.b) then msg.r, msg.g, msg.b = nil, nil, nil end
end

-- Final part shared by FromEvent and Upgrade: NPC "%s" and who the author is.
local function finishStructured(msg, ctx)
    -- NPC/boss lines carry "%s" in place of the name.
    if msg.isNPC and msg.sender and string.find(msg.text, "%s", 1, true) then
        local name = msg.sender
        msg.text = string.gsub(msg.text, "%%s", function() return name end)
    end

    if msg.isOutgoing then
        -- In *_INFORM, arg2 is the recipient; the speaker is the player.
        msg.isSelf = true
        msg.target = msg.sender
        msg.targetGUID = msg.senderGUID   -- in *_INFORM, arg12 is the recipient's
        msg.sender = ctx.playerName
        msg.senderGUID = ctx.playerGUID
    elseif msg.senderGUID and ctx.playerGUID then
        msg.isSelf = msg.senderGUID == ctx.playerGUID
    else
        msg.isSelf = (not msg.isNPC) and sameName(msg.sender, ctx.playerName)
    end
end

-- Structured event line (bubble, emote, boss banner).
-- args: table {n=?, ...} with the event arguments (already filtered, if
-- they came from the observer filter). formatted: text Blizzard would show.
-- ctx: { playerGUID, playerName }
function Message.FromEvent(event, args, formatted, r, g, b, now, ctx)
    args = args or {}
    ctx = ctx or {}
    local msg = {
        event = event,
        chatType = Message.ChatType(event),
        kind = Config.KindForEvent(event) or KIND.PLAIN,
        tab = Config.TabForEvent(event),
        time = now,
        isNPC = Config.NPC_EVENTS[event] == true,
        isOutgoing = Config.OUTGOING_EVENTS[event] == true,
        lineID = readable(args[A.LINE_ID], "number"),
        raw = formatted,
        secret = false,
    }
    color(msg, r, g, b)

    local text, sender = args[A.TEXT], args[A.SENDER]
    if Compat.AnySecret(text, sender) then
        -- Secret path: no separate name, no grouping, no class
        -- color. The renderer shows msg.raw (FontString:SetText accepts it).
        msg.secret = true
        msg.kind = KIND.SECRET
        -- The Battle.net friend ID is often still readable: keep it, so a
        -- recovered Battle.net whisper finds its conversation filter.
        msg.bnSenderID = readable(args[A.BN_SENDER_ID], "number")
        if msg.bnSenderID == 0 then msg.bnSenderID = nil end
        return msg
    end

    msg.text = type(text) == "string" and text or ""
    msg.sender = readable(sender, "string")
    if msg.sender == "" then msg.sender = nil end
    msg.senderGUID = readable(args[A.GUID], "string")
    if msg.senderGUID == "" then msg.senderGUID = nil end
    msg.bnSenderID = readable(args[A.BN_SENDER_ID], "number")
    if msg.bnSenderID == 0 then msg.bnSenderID = nil end

    if msg.chatType == "CHANNEL" then
        msg.channelIndex = readable(args[A.CHANNEL_INDEX], "number")
        msg.channelName = readable(args[A.CHANNEL_BASE], "string")
        if not msg.channelName or msg.channelName == "" then
            msg.channelName = readable(args[A.CHANNEL_STRING], "string")
        end
    end

    finishStructured(msg, ctx)
    return msg
end

-- Plain line: system, loot, addon prints. event may be nil.
function Message.FromPlain(text, r, g, b, event, now, lineID)
    local msg = {
        event = event,
        chatType = Message.ChatType(event),
        kind = KIND.PLAIN,
        tab = (event and Config.TabForEvent(event)) or Config.ADDMESSAGE_TAB,
        time = now,
        lineID = readable(lineID, "number"),
        raw = text,
        secret = Compat.IsSecret(text),
    }
    color(msg, r, g, b)
    if not msg.secret then msg.text = type(text) == "string" and text or "" end
    return msg
end

-- Recovery after combat: with the readable values C_ChatInfo returns
-- (GetChatLineText / SenderName / SenderGUID), the secret message
-- becomes a regular message. Returns true if it updated.
-- The recovered text is the original (before third-party filters).
function Message.Upgrade(msg, text, sender, guid, ctx)
    if not msg.secret then return false end
    if Compat.IsSecret(text) or type(text) ~= "string" or text == "" then return false end
    local structured = msg.event and Config.IsStructured(msg.event)
    if structured then
        if Compat.IsSecret(sender) or type(sender) ~= "string" or sender == "" then return false end
    end
    msg.secret = false
    msg.recovered = true
    msg.text = text
    if not structured then
        msg.kind = KIND.PLAIN
        return true
    end
    msg.kind = Config.KindForEvent(msg.event)
    msg.prefiltered = true
    msg.sender = sender
    msg.senderGUID = readable(guid, "string")
    if msg.senderGUID == "" then msg.senderGUID = nil end
    ctx = ctx or {}
    -- Battle.net whisper without the friend ID: resolve it from the name
    -- (in *_INFORM the name is the recipient, who is also the friend).
    if not msg.bnSenderID and ctx.bnIDFor and msg.chatType
        and string.sub(msg.chatType, 1, 3) == "BN_" then
        local ok, id = pcall(ctx.bnIDFor, sender)
        if ok and type(id) == "number" and id ~= 0 then msg.bnSenderID = id end
    end
    finishStructured(msg, ctx)
    return true
end

-- Name hyperlink, in Blizzard's format, so a click opens the player /
-- whisper menu (SetItemRef). nil for NPC, secret or no sender.
--   player:Name:lineID:CHATTYPE:target     (target = channel number in CHANNEL)
--   BNplayer:Name:bnSenderID:lineID:CHATTYPE:Name
function Message.PlayerLink(msg, display)
    if msg.secret or msg.isNPC or msg.noLink or not msg.sender or not msg.chatType then return nil end
    local lineID = msg.lineID or 0
    if msg.bnSenderID then
        return ("|HBNplayer:%s:%d:%d:%s:%s|h%s|h"):format(
            msg.sender, msg.bnSenderID, lineID, msg.chatType, msg.sender, display)
    end
    local target = msg.chatType == "CHANNEL" and tostring(msg.channelIndex or "") or ""
    return ("|Hplayer:%s:%d:%s:%s|h%s|h"):format(msg.sender, lineID, msg.chatType, target, display)
end

-- Should two consecutive bubbles stick together (name only on the first)?
-- Never compares fields of secret messages.
function Message.CanGroup(prev, cur, window)
    if not prev or not cur then return false end
    if prev.secret or cur.secret then return false end
    if prev.kind ~= KIND.BUBBLE or cur.kind ~= KIND.BUBBLE then return false end
    if prev.event ~= cur.event then return false end
    if (prev.isSelf == true) ~= (cur.isSelf == true) then return false end
    if prev.channelIndex ~= cur.channelIndex then return false end
    if cur.isSelf then
        -- My messages: in whispers, only groups if sent to the same person.
        if prev.target ~= cur.target then return false end
    else
        if not prev.sender or prev.sender ~= cur.sender then return false end
    end
    local dt = (cur.time or 0) - (prev.time or 0)
    return dt >= 0 and dt < (window or Config.GROUP_WINDOW)
end
