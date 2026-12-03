-- UI/Rows/Bubble.lua
-- Conversation bubble (players and NPCs) and neutral bubble for secret values.
--
--  ┌────────────────────────────────────┐
--  │ Name [Tag]                         │  header: only on the group's 1st bubble
--  │ Text wrapped at the bubble's       │
--  │ maximum width (78% of list)  14:02 │  time in the corner, space reserved
--  └────────────────────────────────────┘
--
-- My messages: on the right, no name (only the tag).
-- NPC: parchment background, fixed name color, "NPC" tag.
-- Secret: neutral bubble with a dashed border, a lock and "in combat". The text
-- is the formatted line as it came (msg.raw, possibly secret), with no separate
-- name, no grouping, no class color. If it cannot be measured, the height
-- is fixed at SECRET_LINES lines. After combat, Ingest/Recovery.lua
-- turns the message into a regular bubble.

local _, ns = ...
local Config, Rows, Hyperlinks = ns.Config, ns.Rows, ns.Hyperlinks
local L = ns.L
local KIND, LAYOUT, C = Config.KIND, Config.LAYOUT, Config.COLORS

local INCOMING_WHISPER = { CHAT_MSG_WHISPER = true, CHAT_MSG_BN_WHISPER = true }
local OUTGOING_WHISPER = { CHAT_MSG_WHISPER_INFORM = true, CHAT_MSG_BN_WHISPER_INFORM = true }
local LOCK = "|TInterface\\PetBattles\\PetBattle-LockIcon:12:12:0:0|t "
local SECRET_LINES = 3

local function bodyText(msg)
    if msg.secret then
        -- IsSecret before comparing: comparing a secret value raises an error.
        if not ns.Compat.IsSecret(msg.raw) and msg.raw == nil then return L.SECRET_PLACEHOLDER end
        return msg.raw
    end
    return ns.Themes.ReadableColors(ns.Message.KeepLinksWhole(ns.Hyperlinks.Linkify(msg.text)))
end

local function textDelta(msg)
    return Config.IsYell(msg) and LAYOUT.fontYell or 0
end

local tinted = {}

local function bgColor(msg)
    if msg.secret then return C.bubbleSecret end
    if msg.isNPC then return C.bubbleNPC end
    -- themes with tint: the gray leans slightly toward the channel color
    local tint = ns.Themes.BubbleStyle().tint
    if tint then
        local base = msg.isSelf and C.bubbleSelf or C.bubbleOther
        return ns.Themes.Tint(base, Rows.TypeColor(msg), tint, tinted)
    end
    if msg.isSelf then
        -- themes where your bubbles match the received ones (Minimal):
        -- a whisper you send is the whisper color, the rest the neutral one
        if ns.Themes.BubbleStyle().selfLikeOthers then
            return OUTGOING_WHISPER[msg.event] and C.bubbleWhisper or C.bubbleOther
        end
        return C.bubbleSelf
    end
    if INCOMING_WHISPER[msg.event] then return C.bubbleWhisper end
    return C.bubbleOther
end

-- Outline (themes with an outline): same logic as the background.
local function borderColor(msg)
    if msg.isSelf and ns.Themes.BubbleStyle().selfLikeOthers then
        return OUTGOING_WHISPER[msg.event] and C.bubbleBorderWhisper or C.bubbleBorder
    end
    if msg.isSelf then return C.bubbleBorderSelf end
    if msg.isNPC then return C.bubbleBorderNPC end
    if INCOMING_WHISPER[msg.event] then return C.bubbleBorderWhisper end
    return C.bubbleBorder
end

local function nameColor(msg)
    if msg.isNPC then return C.npcName end
    return Rows.ClassColor(msg.senderGUID) or Rows.TypeColor(msg)
end

-- An NPC yell keeps the NPC name color but uses the yell color for the
-- tag and the stripe, like a player's yell.
local function labelColor(msg)
    if msg.isNPC and not Config.IsYell(msg) then return C.npcName end
    return Rows.TypeColor(msg)
end

-- Bubble header, or nil.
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
        -- dark class colors (shaman blue...) are lightened like links
        h.name = ns.Themes.ReadableColors(Rows.SenderMarkup(msg, nameColor(msg)))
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

-- Dark rounded background behind each link: link colors (item quality,
-- spells) fade into the tinted bubble; on a dark chip they stand out.
local LINK_BG = { 0, 0, 0, 0.45 }
-- the font leaves more room above the letters than below: pad the bottom more
local LINK_PAD_X, LINK_PAD_Y, LINK_PAD_BOTTOM = 4, 0, 2

local function showLinkBackgrounds(b, msg, lay)
    local areas
    if not msg.secret then
        if lay.linkAreas == nil then
            lay.linkAreas = Rows.LinkAreas(bodyText(msg), textDelta(msg), lay.textW) or false
        end
        areas = lay.linkAreas or nil
    end
    local n = areas and #areas or 0
    for i = 1, n do
        local tex = b.linkBgs[i]
        if not tex then
            -- small fixed radius: a theme's round pill left the brackets outside
            tex = Rows.Background(b, "PillSm", 3, "BORDER")
            tex:SetDrawLayer("BORDER", 1)
            b.linkBgs[i] = tex
        end
        local r = areas[i]
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", b.text, "TOPLEFT", r[1] - LINK_PAD_X, -r[2] + LINK_PAD_Y)
        tex:SetSize(r[3] + 2 * LINK_PAD_X, r[4] + LINK_PAD_Y + LINK_PAD_BOTTOM)
        tex:SetVertexColor(LINK_BG[1], LINK_BG[2], LINK_BG[3], LINK_BG[4])
        tex:Show()
    end
    for i = n + 1, #b.linkBgs do b.linkBgs[i]:Hide() end
end

-- Right-click on the bubble or its tag (outside names and links): a single
-- menu with the group invite (whispers), the filter items, copying the
-- message and deleting it for me (it leaves the chat and the history).
local function messageMenu(owner, msg)
    local title, entries = ns.Tabs.MenuEntries(msg)
    if not msg.secret then
        local text = ns.Message.PlainText(msg.text)
        if text ~= "" then
            entries[#entries + 1] = { text = L.MENU_COPY_MESSAGE,
                fn = function() Hyperlinks.ShowCopy(text, "COPY_HINT") end }
        end
    end
    entries[#entries + 1] = { text = L.MENU_DELETE_FOR_ME, fn = function()
        if ns.store:Delete(msg) then
            ns.Fire("MESSAGES_UPDATED")
            if ns.Tabs.Refresh then ns.Tabs.Refresh() end
        end
    end }
    ns.Menu.Open(owner, title, entries)
end

local function build(frame)
    local b = Hyperlinks.CreateLinkFrame(frame)
    b:EnableMouse(true)
    -- Over a link (name, item...) the right-click belongs to the link.
    b:HookScript("OnHyperlinkEnter", function() b.overLink = true end)
    b:HookScript("OnHyperlinkLeave", function() b.overLink = false end)
    b:HookScript("OnMouseUp", function(self, button)
        if button == "RightButton" and not self.overLink and self.msg then
            messageMenu(self, self.msg)
        end
    end)
    -- Three backgrounds, one visible at a time: all corners equal (grouped
    -- message) or, on the sender's first message, the top corner on the
    -- speaker's side tighter (left for others, right
    -- for mine), as in the prototype.
    -- Each shape has its own style layers (Themes.BubbleStyle):
    -- shadow underneath, fill, depth sheen, outline and channel stripe.
    b.shadow = Rows.Themed(b, "shadow", "BACKGROUND", -8)
    -- the shadow shape sits 8 px inside the texture: here it ends up
    -- 2 px inside the bubble and 1 px below it, so only the blur shows
    b.shadow:SetPoint("TOPLEFT", b, "TOPLEFT", -6, 5)
    b.shadow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -7)
    b.shapes = {}
    for _, shape in ipairs({
        { key = "round", fill = "bubble", sheen = "sheen", outline = "outline",
          stripeLeft = "stripeLeft", stripeRight = "stripeRight" },
        { key = "tailLeft", fill = "tailLeft", sheen = "sheenTailLeft", outline = "outlineTailLeft",
          stripeLeft = "stripeLeftTail" },
        { key = "tailRight", fill = "tailRight", sheen = "sheenTailRight", outline = "outlineTailRight",
          stripeRight = "stripeRightTail" },
    }) do
        local set = {}
        for _, part in ipairs({ { "fill", 0 }, { "sheen", 1 }, { "outline", 2 }, { "stripeLeft", 3 }, { "stripeRight", 3 } }) do
            local role = shape[part[1]]
            if role then
                local tex = Rows.Themed(b, role, "BACKGROUND", part[2])
                tex:SetAllPoints()
                set[part[1]] = tex
            end
        end
        b.shapes[shape.key] = set
    end
    -- old names (fill of each shape)
    b.round, b.tailLeft, b.tailRight = b.shapes.round.fill, b.shapes.tailLeft.fill, b.shapes.tailRight.fill
    b.linkBgs = {}   -- backgrounds behind links (made on demand)
    b.dash = Rows.Themed(b, "dashed", "BORDER")
    b.dash:SetAllPoints()
    b.pill = Rows.Themed(b, "pill", "BORDER")
    b.name = Rows.FontString(b, LAYOUT.fontName)
    b.name:SetWordWrap(false)
    -- Clickable area over the tag (channel/type): left-click opens the chat
    -- on that channel ("/p", "/1"...); right-click opens the filter menu.
    b.labelHit = CreateFrame("Button", nil, b)
    b.labelHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.labelHit:SetScript("OnClick", function(self, button)
        local msg = b.msg
        if not msg then return end
        if button == "RightButton" then
            messageMenu(self, msg)
        else
            local slash = ns.Message.SlashFor(msg)
            if slash then
                ns.EditBox.OpenWith(slash)
            elseif msg.bnSenderID and (msg.chatType == "BN_WHISPER" or msg.chatType == "BN_WHISPER_INFORM") then
                ns.EditBox.OpenBattleNet(msg.bnSenderID)
            end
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
    -- A secret bubble keeps all corners equal: the dashed outline
    -- (BubbleDashed.png) only exists in that shape.
    local key = "round"
    if not item.continued and not msg.secret then
        key = msg.isSelf and "tailRight" or "tailLeft"
    end
    local style = ns.Themes.BubbleStyle()
    for k, set in pairs(b.shapes) do
        for _, tex in pairs(set) do tex:Hide() end
        if k == key then
            set.fill:Show()
            Rows.Paint(set.fill, bgColor(msg))
            if style.sheen then
                set.sheen:SetVertexColor(1, 1, 1, 1)
                set.sheen:Show()
            end
            if style.outline and not msg.secret then
                Rows.Paint(set.outline, borderColor(msg))
                set.outline:Show()
            end
            -- channel-colored stripe: on the speaker's side
            local stripe = msg.isSelf and set.stripeRight or set.stripeLeft
            if style.stripe and stripe and not msg.secret then
                local tc = labelColor(msg)
                stripe:SetVertexColor(tc[1], tc[2], tc[3], C.stripeAlpha[4])
                stripe:Show()
            end
        end
    end
    if style.shadow then
        Rows.Paint(b.shadow, C.bubbleShadow)
        b.shadow:Show()
    else
        b.shadow:Hide()
    end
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
            if not msg.secret and (ns.Tabs.FilterFor(msg) or ns.Message.SlashFor(msg)) then
                b.labelHit:ClearAllPoints()
                b.labelHit:SetAllPoints(b.pill)
                b.labelHit:Show()
            end
        end
        top = top - lay.headerH - LAYOUT.nameGap
    end

    Rows.SetFont(b.text, textDelta(msg), bodyText(msg))
    -- a yell is only larger; the text color is the bubble's normal one
    local tc = msg.secret and C.muted or C.bubbleText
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
    showLinkBackgrounds(b, msg, lay)

    b.time:ClearAllPoints()
    b.time:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -LAYOUT.padX, LAYOUT.padY - 1)
    b.time:SetTextColor(C.time[1], C.time[2], C.time[3])
    b.time:SetText(lay.timeText)
end

local def = { template = "MessengerChatRowBubbleTemplate", Measure = measure, Init = init }
Rows.Register(KIND.BUBBLE, def)
Rows.Register(KIND.SECRET, def)
