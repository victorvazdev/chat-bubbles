-- UI/Rows/Common.lua
-- Pieces shared by the list rows: row type registry,
-- fonts, text measuring, 9-slice backgrounds, colors (class and chat type),
-- labels and time. Kept in its own file to avoid
-- repeating this in every UI/Rows/*.lua.
--
-- Contract of a row type (Rows.Register):
--   template            XML template name (ScrollBox pool)
--   Measure(item, w)    row height for width w; stores the computed
--                       layout in item._layout (cached per width)
--   Init(frame, item)   draws the item in the frame (reused frame)
-- Measuring is the only heavy work, and only happens when the ScrollBox asks for
-- the item's height; the result is cached until the width changes.

local _, ns = ...
local Compat, Config, Message = ns.Compat, ns.Config, ns.Message
local L = ns.L
local LAYOUT, C = Config.LAYOUT, Config.COLORS

local Rows = { kinds = {} }
ns.Rows = Rows

Rows.MEDIA = "Interface\\AddOns\\" .. ns.name .. "\\Media\\"

function Rows.Register(kind, def)
    Rows.kinds[kind] = def
end

function Rows.Get(kind)
    return Rows.kinds[kind] or Rows.kinds[Config.KIND.PLAIN]
end

------------------------------------------------------------------------
-- Fonts
------------------------------------------------------------------------
local gameFont
local MODERN_FONT = "Interface\\AddOns\\" .. ns.name .. "\\Media\\Fonts\\Lato-Regular.ttf"

-- Game font (fallback): the chat's, or the client's default.
local function gameFontPath()
    if not gameFont then
        local path = ChatFontNormal and ChatFontNormal:GetFont()
        gameFont = path or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    end
    return gameFont
end

-- Lato (OFL, Media/Fonts) covers the Latin alphabet with accents (other
-- alphabets use the game's font family, below). Languages whose alphabet Lato lacks (Cyrillic, Korean, Chinese): there the
-- interface and the messages always use the game font.
local NO_LATO = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
local clientLocale = type(GetLocale) == "function" and GetLocale() or "enUS"

function Rows.FontPath()
    if NO_LATO[clientLocale] then return gameFontPath() end
    return MODERN_FONT
end

function Rows.FontSize(delta)
    local base = (ns.db and ns.db.appearance.fontSize) or 15
    return math.max(8, base + (delta or 0))
end

------------------------------------------------------------------------
-- Other alphabets (Korean, Chinese, Cyrillic)
--
-- A FontString with a fixed file (SetFont) does not switch fonts per
-- alphabet: letters the file lacks become squares. Blizzard's chat
-- uses a "family" (CreateFontFamily): one file per alphabet, and
-- the game picks per letter.
--
-- Lato NEVER goes into a family: with it inside a family the WoW Forever
-- client closed on its own (native crash on /mc native, with the Lato
-- path in the registers). So:
--   * text with Latin letters only -> Lato (or the game font), plain font object;
--   * text with Korean, Chinese or Cyrillic (or secret, which cannot be
--     inspected) -> a family built only from the game's own fonts.
------------------------------------------------------------------------
local ALPHABETS = {
    -- alphabet -> fallback file, if Blizzard's family does not report one
    korean = "Fonts\\2002.TTF",
    simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\blei00d.TTF",
    russian = "Fonts\\FRIZQT___CYR.TTF",
}

-- File Blizzard's chat uses for an alphabet, on this client.
local blizzardFiles = {}
local function blizzardFile(alphabet)
    if blizzardFiles[alphabet] == nil then
        local path
        local base = ChatFontNormal
        if base and base.GetFontObjectForAlphabet then
            local ok, obj = pcall(base.GetFontObjectForAlphabet, base, alphabet)
            if ok and obj and obj.GetFont then path = obj:GetFont() end
        end
        blizzardFiles[alphabet] = path or ALPHABETS[alphabet] or false
    end
    return blizzardFiles[alphabet] or nil
end

-- UTF-8 lead bytes of Cyrillic (D0-D3), jamo/hangul and CJK (E1, E3-ED).
-- E2 (punctuation such as “ ” …) is left out: Lato has it.
local OTHER_SCRIPT = "[\208-\211\225\227-\237]"

function Rows.NeedsGameFamily(text)
    if Compat.IsSecret(text) then return true end
    if type(text) ~= "string" then return false end
    return string.find(text, OTHER_SCRIPT) ~= nil
end

local families = {}

-- Family with only the game's fonts, for one size; nil without the API.
local function gameFamily(size)
    if families[size] ~= nil then return families[size] or nil end
    families[size] = false
    if type(CreateFontFamily) ~= "function" then return nil end
    local members = { { alphabet = "roman", file = gameFontPath(), height = size, flags = "" } }
    for alphabet in pairs(ALPHABETS) do
        local file = blizzardFile(alphabet)
        if file then
            members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = "" }
        end
    end
    local ok, obj = pcall(CreateFontFamily, ns.GlobalName("GameFont" .. size), members)
    if ok and obj then families[size] = obj end
    return families[size] or nil
end

-- Did Lato load? (addon installed without the Fonts folder -> no)
local latoOK
local function latoLoads()
    if latoOK == nil then
        local probe = UIParent:CreateFontString(nil, "BACKGROUND")
        latoOK = probe:SetFont(MODERN_FONT, 12, "") ~= false
        probe:Hide()
    end
    return latoOK
end

-- Plain font object (a single file) per file and size: the usual
-- way for an addon to use its own font. Lato only goes in this way.
local plainFonts = {}
local function plainFont(size)
    local path = Rows.FontPath()
    if path == MODERN_FONT and not latoLoads() then path = gameFontPath() end
    local key = size .. "|" .. path
    local f = plainFonts[key]
    if f == nil then
        f = false
        if type(CreateFont) == "function" then
            local tag = (path == MODERN_FONT) and "Lato" or "Game"
            local ok, obj = pcall(CreateFont, ns.GlobalName("Plain" .. tag .. size))
            if ok and obj then
                obj:SetFont(path, size, "")
                f = obj
            end
        end
        plainFonts[key] = f
    end
    return f or nil, path
end

-- Applies the addon font, ALWAYS through a font object (SetFontObject):
-- a font applied directly with SetFont takes priority over any
-- object applied later and would prevent switching to the game family.
-- With `text`, picks by content: another alphabet -> game family;
-- otherwise Lato (or the game font, if the option is off).
function Rows.SetFont(fs, delta, text)
    local size = Rows.FontSize(delta)
    local obj = text ~= nil and Rows.NeedsGameFamily(text) and gameFamily(size) or nil
    local path
    if not obj then obj, path = plainFont(size) end
    if obj and fs.SetFontObject then
        fs:SetFontObject(obj)
    else
        -- client without CreateFont: the file directly, as before
        local ok = fs:SetFont(path or Rows.FontPath(), size, "")
        if ok == false then fs:SetFont(gameFontPath(), size, "") end
    end
    fs:SetShadowOffset(0, -1)
    fs:SetShadowColor(0, 0, 0, 0.5)
end

-- Strong shadow, like Blizzard's chat, for text drawn straight
-- over the scenery (plain lines, emotes, tabs): with the translucent background
-- of the Moderno theme, a light shadow disappears on bright scenery. Call after
-- Rows.SetFont (which restores the light shadow).
function Rows.StrongShadow(fs)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
end

-- Font version: goes up when the size changes in the options. Each container
-- keeps the FontStrings it created and reapplies the fonts when reused
-- (Rows.EnsureFonts), without recreating the frames.
Rows.fontVersion = 1

function Rows.BumpFonts()
    Rows.fontVersion = Rows.fontVersion + 1
end

function Rows.EnsureFonts(container)
    if container._cbFontVersion == Rows.fontVersion then return end
    for _, entry in ipairs(container._cbFonts or {}) do
        Rows.SetFont(entry[1], entry[2])
    end
    container._cbFontVersion = Rows.fontVersion
end

-- Creates an already configured FontString (registered in the container).
function Rows.FontString(parent, delta, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK")
    Rows.SetFont(fs, delta)
    parent._cbFonts = parent._cbFonts or {}
    parent._cbFonts[#parent._cbFonts + 1] = { fs, delta }
    parent._cbFontVersion = Rows.fontVersion
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    return fs
end

------------------------------------------------------------------------
-- Text measuring: a hidden FontString (alpha 0, off screen).
------------------------------------------------------------------------
-- Two measuring FontStrings: one only ever sees readable text, the other
-- takes secret text (combat/instance). Once a FontString has shown a secret
-- value its sizes can come back secret too, and a secret (or failed) height
-- made the list fall back to 20px rows, so bubbles overlapped their neighbors
-- in dungeons. The secret one is thrown away after each use; the readable one
-- is replaced if it ever answers with a secret.
local measureFS, measureKey
local secretFS

local function newMeasureFS()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(1, 1)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -5000, 5000)
    f:SetAlpha(0)
    local fs = Rows.FontString(f, 0)
    fs:SetPoint("TOPLEFT")
    return fs
end

-- GetUnboundedStringWidth = text width without wrapping (modern retail).
local function unbounded(fs)
    if fs.GetUnboundedStringWidth then return fs:GetUnboundedStringWidth() end
    return fs:GetStringWidth()
end

local function fontKey(delta, text)
    local other = text ~= nil and Rows.NeedsGameFamily(text)
    return delta .. "/" .. Rows.fontVersion .. (other and "/g" or ""), other
end

local function measurer(delta, text)
    if not measureFS then
        measureFS = newMeasureFS()
        measureKey = nil
    end
    local key, other = fontKey(delta, text)
    if measureKey ~= key then
        Rows.SetFont(measureFS, delta, other and text or nil)
        measureKey = key
    end
    return measureFS
end

local function valid(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if Compat.IsSecret(v) or type(v) ~= "number" or v ~= v then return false end
    end
    return true
end

-- Runs fn(fs) on the readable measurer; if the answer is secret or not a
-- number, starts over once with a fresh FontString.
local function readable(delta, text, fn, count)
    local a, b = fn(measurer(delta, text))
    if (count == 1 and valid(a)) or valid(a, b) then return a, b end
    measureFS = nil
    a, b = fn(measurer(delta, text))
    if (count == 1 and valid(a)) or valid(a, b) then return a, b end
    error("MessengerChat: text measuring returned no size")
end

-- Width and height of the text wrapped at maxWidth.
function Rows.Measure(text, delta, maxWidth)
    if Compat.IsSecret(text) then
        local w, h = Rows.SafeMeasure(text, delta, maxWidth)
        if not w then error("MessengerChat: secret text cannot be measured") end
        return w, h
    end
    local w, h = readable(delta, text, function(fs)
        fs:SetWidth(maxWidth)
        fs:SetText(text)
        return math.ceil(unbounded(fs)) + 1, math.ceil(fs:GetStringHeight())
    end, 2)
    return math.min(w, maxWidth), h
end

-- Secret-proof measuring: the text may be secret (shown as it
-- came) and so may the returned sizes. Returns w, h or nil if it could not
-- measure; the caller uses a fixed height and limits the lines.
function Rows.SafeMeasure(text, delta, maxWidth)
    if not Compat.IsSecret(text) then
        local ok, w, h = pcall(Rows.Measure, text, delta, maxWidth)
        if ok then return w, h end
        return nil
    end
    local ok, w, h = pcall(function()
        secretFS = secretFS or newMeasureFS()
        Rows.SetFont(secretFS, delta, text)
        secretFS:SetWidth(maxWidth)
        secretFS:SetText(text)
        return unbounded(secretFS), secretFS:GetStringHeight()
    end)
    -- never reused: it may keep answering with secrets
    if secretFS then
        pcall(secretFS.SetText, secretFS, "")
        if secretFS.Hide then pcall(secretFS.Hide, secretFS) end
        secretFS = nil
    end
    if not ok or not valid(w, h) then return nil end
    return math.min(math.ceil(w) + 1, maxWidth), math.ceil(h)
end

-- SetText that never breaks the row: if the (secret) value cannot be
-- shown, shows the fallback text.
function Rows.SafeSetText(fs, text, fallback)
    if not pcall(fs.SetText, fs, text) then fs:SetText(fallback or "") end
end

-- Width of a single-line text (name, tag, time).
function Rows.TextWidth(text, delta)
    return (readable(delta, text, function(fs)
        fs:SetWidth(2000)
        fs:SetText(text)
        return math.ceil(unbounded(fs)) + 1
    end, 1))
end

-- Height of one line of text at the given size.
function Rows.LineHeight(delta)
    return (readable(delta, nil, function(fs)
        fs:SetWidth(2000)
        fs:SetText("Ág")
        return math.ceil(fs:GetStringHeight())
    end, 1))
end

------------------------------------------------------------------------
-- Where each link sits inside a wrapped text, so a background can be drawn
-- behind it. The wrap is simulated in Lua (Message.SpanRects) with widths
-- from the readable measurer, then checked against the client's own line
-- count; on any mismatch there is no background (never a misplaced one).
-- Returns { {x, y, w, h}, ... } relative to the text's top-left (y downward).
------------------------------------------------------------------------
function Rows.LinkAreas(text, delta, width)
    local plain, spans = ns.Message.LinkSpans(text)
    if not plain then return nil end
    local ok, result = pcall(function()
        local fs = measurer(delta, plain)
        fs:SetWidth(2000)
        local function widthOf(s)
            fs:SetText(s)
            local w = unbounded(fs)
            if not valid(w) then error("unreadable width") end
            return w
        end
        local rects, count = ns.Message.SpanRects(plain, spans, width, widthOf)
        if not rects then return nil end
        fs:SetText("Ág")
        local lineH = fs:GetStringHeight()
        fs:SetWidth(width)
        fs:SetText(plain)
        local fullH = fs:GetStringHeight()
        if not valid(fullH, lineH) or lineH <= 0 then return nil end
        local real
        if fs.GetNumLines then real = fs:GetNumLines() end
        if not valid(real) then real = math.floor(fullH / lineH + 0.5) end
        if real ~= count then return nil end
        local pitch = count > 1 and (fullH - lineH) / (count - 1) or lineH
        local out = {}
        for i, r in ipairs(rects) do
            out[i] = { r[1], (r[2] - 1) * pitch, r[3], lineH }
        end
        return out
    end)
    if not ok or type(result) ~= "table" or #result == 0 then return nil end
    return result
end

------------------------------------------------------------------------
-- Rounded background (9-slice). Without SetTextureSliceMargins in the client,
-- falls back to a plain rectangle.
------------------------------------------------------------------------
-- tiled = true repeats the edges instead of stretching (dashed border).
function Rows.Background(parent, file, margin, layer, tiled)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    if tex.SetTextureSliceMargins then
        -- The extension is required: without it the game only looks for .blp/.tga.
        tex:SetTexture(Rows.MEDIA .. file .. ".png")
        tex:SetTextureSliceMargins(margin, margin, margin, margin)
        if tex.SetTextureSliceMode then
            local modes = Enum and Enum.UITextureSliceMode
            local mode = tiled and (modes and modes.Tiled or 1) or (modes and modes.Stretched or 0)
            tex:SetTextureSliceMode(mode)
        end
    elseif tiled then
        tex:SetColorTexture(0, 0, 0, 0)   -- no 9-slice, no dashed border
    else
        tex:SetColorTexture(1, 1, 1, 1)
    end
    return tex
end

-- Texture of a ROLE (bubble, window, tab, pill...): the file and the shape
-- come from the current theme (Core/Themes.lua) and are swapped right away on a theme
-- change (Rows.ApplyTheme). Use it instead of Rows.Background for everything the
-- theme draws.
local themed = setmetatable({}, { __mode = "k" })

local function applyRole(tex)
    local file, margin, tiled = ns.Themes.Texture(tex.cbRole)
    if tex.SetTextureSliceMargins then
        tex:SetTexture(Rows.MEDIA .. file .. ".png")
        tex:SetTextureSliceMargins(margin, margin, margin, margin)
        if tex.SetTextureSliceMode then
            local modes = Enum and Enum.UITextureSliceMode
            local mode = tiled and (modes and modes.Tiled or 1) or (modes and modes.Stretched or 0)
            tex:SetTextureSliceMode(mode)
        end
    elseif tiled then
        tex:SetColorTexture(0, 0, 0, 0)
    else
        tex:SetColorTexture(1, 1, 1, 1)
    end
end

function Rows.Themed(parent, role, layer, sublevel)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
    tex.cbRole = role
    themed[tex] = true
    applyRole(tex)
    return tex
end

function Rows.ApplyTheme()
    for tex in pairs(themed) do applyRole(tex) end
end

function Rows.Paint(tex, color, alphaMul)
    if not color then tex:SetVertexColor(1, 1, 1, 0) return end
    tex:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * (alphaMul or 1))
end

------------------------------------------------------------------------
-- Colors
------------------------------------------------------------------------
local classCache, classCacheSize = {}, 0

-- Class color from the GUID, or nil if it cannot be known yet.
-- We only cache hits: GetPlayerInfoByGUID may answer nil before the
-- game has the character's data, and a later retry works.
function Rows.ClassColor(guid)
    if not guid then return nil end
    local cached = classCache[guid]
    if cached then return cached end
    if type(GetPlayerInfoByGUID) ~= "function" then return nil end
    local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
    if not ok or Compat.IsSecret(class) or type(class) ~= "string" then return nil end
    local color
    if C_ClassColor and C_ClassColor.GetClassColor then
        color = C_ClassColor.GetClassColor(class)
    end
    color = color or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if not color then return nil end
    if classCacheSize > 2000 then classCache, classCacheSize = {}, 0 end
    cached = { color.r, color.g, color.b, 1 }
    classCache[guid] = cached
    classCacheSize = classCacheSize + 1
    return cached
end

-- Chat type color: the line's own (from AddMessage) or ChatTypeInfo.
function Rows.TypeColor(msg)
    if msg.r then return { msg.r, msg.g, msg.b, 1 } end
    local key = msg.chatType
    if key == "CHANNEL" and msg.channelIndex then key = "CHANNEL" .. msg.channelIndex end
    local info = key and ChatTypeInfo and ChatTypeInfo[key]
    if info then return { info.r or 1, info.g or 1, info.b or 1, 1 } end
    return { 1, 1, 1, 1 }
end

function Rows.Hex(color)
    return ("|cff%02x%02x%02x"):format(
        math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end

------------------------------------------------------------------------
-- Texts
------------------------------------------------------------------------
function Rows.Label(msg)
    if msg.isNPC then
        if ns.Config.IsYell(msg) then return L.LABEL_NPC .. " · " .. L.LABEL_YELL end
        return L.LABEL_NPC
    end
    if msg.chatType == "CHANNEL" then
        -- The game sends "Geral - Ventobravo": the tag keeps only "Geral".
        local name = msg.channelName and (string.match(msg.channelName, "^(.-) %- ") or msg.channelName)
        if msg.channelIndex and name then
            return msg.channelIndex .. ". " .. name
        end
        return name
    end
    return msg.chatType and L["LABEL_" .. msg.chatType] or nil
end

function Rows.TimeText(msg)
    return msg.time and date("%H:%M", msg.time) or ""
end

-- Name without the realm when the realm is ours (Ambiguate does that).
function Rows.ShortName(name)
    if type(Ambiguate) == "function" then
        local ok, short = pcall(Ambiguate, name, "none")
        if ok and type(short) == "string" then return short end
    end
    return name
end

-- Battle.net friend name as plain text. The event carries the name as a
-- protected code (|K...|k) that the game draws as the real name, but that
-- cannot be measured: the bubble computed the wrong width and the name and tag
-- overlapped. We use the friend's current WoW character, else the
-- BattleTag without the "#1234", else "Battle.net".
local function plain(v)
    return type(v) == "string" and not Compat.IsSecret(v) and v ~= "" and v or nil
end

local function battleNetName(bnID)
    if C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnID)
        if ok and type(info) == "table" then
            local game = info.gameAccountInfo
            local char = game and plain(game.characterName)
            if char then return char end
            local tag = plain(info.battleTag)
            if tag then return (string.match(tag, "^(.-)#") or tag) end
        end
    end
    if type(BNGetFriendInfoByID) == "function" then
        local ok, _, _, tag, _, char = pcall(BNGetFriendInfoByID, bnID)
        if ok then
            if plain(char) then return char end
            if plain(tag) then return (string.match(tag, "^(.-)#") or tag) end
        end
    end
    return nil
end

-- BattleTag of a Battle.net friend (stable across sessions, unlike the
-- |K...|k name and the id). Used in the conversation filters.
function Rows.BattleNetTag(bnID)
    if not bnID then return nil end
    if C_BattleNet and C_BattleNet.GetAccountInfoByID then
        local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnID)
        if ok and type(info) == "table" then
            local tag = plain(info.battleTag)
            if tag then return tag end
        end
    end
    if type(BNGetFriendInfoByID) == "function" then
        local ok, _, _, tag = pcall(BNGetFriendInfoByID, bnID)
        if ok and plain(tag) then return tag end
    end
    return nil
end

function Rows.BattleNetName(bnID)
    return bnID and battleNetName(bnID) or nil
end

-- Display name (no realm when it is ours; Battle.net as plain text).
function Rows.DisplayName(name, bnID)
    if type(name) == "string" and not Compat.IsSecret(name) and string.find(name, "|K", 1, true) then
        return (bnID and battleNetName(bnID)) or L.LABEL_BN_WHISPER or "Battle.net"
    end
    return Rows.ShortName(name)
end

-- Colored, clickable name (player menu / whisper). The link keeps
-- the original name (the |K code) so the click works.
function Rows.SenderMarkup(msg, color)
    local display = Rows.Hex(color) .. Rows.DisplayName(msg.sender, msg.bnSenderID) .. "|r"
    return Message.PlayerLink(msg, display) or display
end

-- Extra space above a row without a bubble (plain line, emote) that
-- comes right after a bubble or a boss banner; Timeline marks the kind
-- of the item above in item.prevKind.
local BLOCK_KINDS = { BUBBLE = true, SECRET = true, BOSS = true }
local AFTER_BLOCK = 4

function Rows.ExtraTop(item)
    return BLOCK_KINDS[item.prevKind or ""] and AFTER_BLOCK or 0
end

-- Maximum bubble width (fraction of the list), from the options.
function Rows.BubbleRatio()
    return (ns.db and ns.db.appearance.bubbleWidth) or LAYOUT.bubbleMaxRatio
end

-- List width available to the rows.
function Rows.ContentWidth(listWidth)
    return listWidth - LAYOUT.listPadLeft - LAYOUT.listPadRight
end

Rows.C = C
Rows.LAYOUT = LAYOUT

if ns.On then
    ns.On("THEME_CHANGED", function() Rows.ApplyTheme() end)
end
