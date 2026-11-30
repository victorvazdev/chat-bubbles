-- Core/Themes.lua
-- Themes: colors (Config.COLORS), shapes (9-slice textures for each role) and
-- style details. Pure Lua; the in-game part only tells the modules
-- (THEME_CHANGED) to repaint.
--
--   MESSENGERCHAT  "Moderno", the addon's default look: warm grays, well
--                rounded corners, tab-shaped tabs, background like
--                Blizzard's chat (black 25%).
--   MINIMAL      inspired by EllesmereUI's default look (visual traits
--                only, none of its code): near-black panel with a hint of
--                petrol blue, thin black borders, square
--                corners, teal accent (#0CD29F), tabs inside the panel
--                with an underline on the active one.

local _, ns = ...
local Config = ns.Config

local Themes = {}
ns.Themes = Themes

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

-- Texture roles: { file in Media/, 9-slice margin, tiled? }
local ROUND = {
    window = { "Window", 16 }, windowBorder = { "WindowOutline", 16, true },
    box = { "Bubble", 10 }, boxBorder = { "Outline", 10, true },
    bubble = { "Bubble", 10 }, tailLeft = { "BubbleTailLeft", 10 }, tailRight = { "BubbleTailRight", 10 },
    dashed = { "BubbleDashed", 10, true },
    banner = { "Bubble", 10 },
    tab = { "Tab", 7 },
    pill = { "Pill", 7 },
    -- bubble style (each shape has its own: equal corners or "tail")
    sheen = { "Sheen", 10 }, sheenTailLeft = { "SheenTailLeft", 10 }, sheenTailRight = { "SheenTailRight", 10 },
    outline = { "Outline", 10 }, outlineTailLeft = { "OutlineTailLeft", 10 }, outlineTailRight = { "OutlineTailRight", 10 },
    stripeLeft = { "StripeLeft", 10 }, stripeLeftTail = { "StripeLeftTail", 10 },
    stripeRight = { "StripeRight", 10 }, stripeRightTail = { "StripeRightTail", 10 },
    shadow = { "BubbleShadow", 16 },
}

local SQUARE = {
    window = { "Square", 2 }, windowBorder = { "SquareOutline", 2, true },
    box = { "Square", 2 }, boxBorder = { "SquareOutline", 2, true },
    bubble = { "BubbleSm", 5 }, tailLeft = { "BubbleSmTailLeft", 5 }, tailRight = { "BubbleSmTailRight", 5 },
    dashed = { "BubbleSmDashed", 5, true },
    banner = { "Square", 2 },
    tab = { "Square", 2 },
    pill = { "PillSm", 4 },
    sheen = { "SheenSm", 5 }, sheenTailLeft = { "SheenSmTailLeft", 5 }, sheenTailRight = { "SheenSmTailRight", 5 },
    outline = { "BubbleSmOutline", 5 }, outlineTailLeft = { "BubbleSmOutlineTailLeft", 5 },
    outlineTailRight = { "BubbleSmOutlineTailRight", 5 },
    stripeLeft = { "StripeSmLeft", 5 }, stripeLeftTail = { "StripeSmLeftTail", 5 },
    stripeRight = { "StripeSmRight", 5 }, stripeRightTail = { "StripeSmRightTail", 5 },
    shadow = { "BubbleShadow", 16 },
}

local ACCENT_EUI = { 0.05, 0.82, 0.61, 1 }   -- #0CD29F

Themes.ORDER = { "MESSENGERCHAT", "MINIMAL" }

Themes.LIST = {
    MESSENGERCHAT = {
        label = "Moderno",
        preview = "Moderno",      -- Media/Themes/Moderno.png
        textures = ROUND,
        bgAlpha = 0.25,           -- opacity suggested when picking the theme
        panelBehindTabs = false,  -- window background starts below the tabs
        -- flat bubbles lightly tinted with the channel color (tint = how much
        -- of the channel color goes into the gray) + side stripe in the channel color.
        -- sheen/shadow (depth) are available but turned off.
        bubble = { stripe = true, sheen = false, shadow = false, outline = false, tint = 0.20 },
        colors = copy(Config.COLORS),
    },
    MINIMAL = {
        label = "Minimal",
        preview = "Minimal",      -- Media/Themes/Minimal.png
        textures = SQUARE,
        bgAlpha = 0.45,           -- like the empty action bar slots
        panelBehindTabs = true,   -- tabs inside the panel, like EllesmereUI on Forever
        -- "dark glass" bubbles + channel stripe: translucent, thin light
        -- outline and a side stripe in the channel color
        -- your own bubbles look like the received ones of the same channel
        -- (neutral glass; purple for whispers)
        bubble = { stripe = true, sheen = false, shadow = false, outline = true, selfLikeOthers = true },
        colors = {
            frameBg = { 0.03, 0.045, 0.05 },
            frameBorder = { 0, 0, 0, 1 },          -- thin black border (1 px)
            editBg = { 0.05, 0.065, 0.08, 0.65 },   -- slightly transparent
            editBorder = { 0, 0, 0, 1 },
            editBorderFocus = ACCENT_EUI,
            accent = ACCENT_EUI,
            muted = { 0.56, 0.61, 0.63, 1 },

            -- dark glass: the scenery shows through the bubbles
            bubbleOther = { 0.063, 0.063, 0.071, 0.82 },
            bubbleWhisper = { 0.27, 0.17, 0.34, 0.82 },
            bubbleNPC = { 0.28, 0.22, 0.12, 0.82 },
            bubbleSecret = { 0.05, 0.065, 0.08, 0.80 },
            bubbleBorder = { 1, 1, 1, 0.14 },
            bubbleBorderWhisper = { 0.78, 0.55, 0.90, 0.45 },
            bubbleBorderNPC = { 1.00, 0.82, 0.45, 0.35 },
            bubbleText = { 1, 1, 1, 1 },
            npcName = { 1.00, 0.82, 0.45, 1 },
            time = { 0.60, 0.66, 0.68, 1 },
            emote = { 0.95, 0.60, 0.35, 1 },
            bossBg = { 0.40, 0.10, 0.10, 0.92 },
            bossText = { 1.00, 0.86, 0.45, 1 },
            dateBg = { 0.05, 0.065, 0.08, 0.92 },
            dateText = { 0.75, 0.80, 0.82, 1 },

            tabIdleBg = { 0.03, 0.045, 0.05, 0.44 },
            tabActiveBg = { 0.03, 0.045, 0.05, 0.65 },
            tabHoverBg = { 1, 1, 1, 0.06 },
            tabActiveText = { 1, 1, 1, 1 },
            tabIdleText = { 1, 1, 1, 0.65 },
            tabHighlightBg = { 0.40, 0.25, 0.55, 0.40 },
            tabHighlightText = { 0.88, 0.76, 1, 1 },
            tabUnderline = ACCENT_EUI,
            badgeBg = ACCENT_EUI,
        },
    },
}

function Themes.Get(key)
    return Themes.LIST[key] or Themes.LIST.MESSENGERCHAT
end

-- Theme name in the game language (THEME_<key> in Locale), else the label.
function Themes.Label(key)
    local L = ns.L
    local k = "THEME_" .. tostring(key)
    if L and L[k] and L[k] ~= k then return L[k] end
    return Themes.Get(key).label
end

-- Switches the theme: copies the colors into Config.COLORS (same table, for
-- anyone holding the reference) and returns the theme. Keys the theme does not
-- define keep the default theme's value.
function Themes.Use(key)
    local theme = Themes.Get(key)
    local base = Themes.LIST.MESSENGERCHAT.colors
    local C = Config.COLORS
    for k in pairs(C) do C[k] = nil end
    for k, v in pairs(base) do C[k] = copy(v) end
    for k, v in pairs(theme.colors) do C[k] = copy(v) end
    ns.theme = theme
    return theme
end

-- Bubble style of the current theme (stripe, sheen, shadow, outline).
function Themes.BubbleStyle()
    local theme = ns.theme or Themes.LIST.MESSENGERCHAT
    return theme.bubble or Themes.LIST.MESSENGERCHAT.bubble
end

-- Dark inline colors (epic purple, rare blue links) are hard to read on
-- tinted bubbles: any |cAARRGGBB code darker than MIN_LUMA is mixed toward
-- white until it reaches it. Results are cached by text.
local MIN_LUMA = 0.55
local readableByText = {}
local readableCount = 0

local function lighten(alpha, hex)
    local r = tonumber(string.sub(hex, 1, 2), 16) / 255
    local g = tonumber(string.sub(hex, 3, 4), 16) / 255
    local b = tonumber(string.sub(hex, 5, 6), 16) / 255
    local luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    if luma >= MIN_LUMA then return nil end
    local t = (MIN_LUMA - luma) / (1 - luma)
    local function mix(c) return math.floor((c + (1 - c) * t) * 255 + 0.5) end
    return ("|c%s%02x%02x%02x"):format(alpha, mix(r), mix(g), mix(b))
end

function Themes.ReadableColors(text)
    if type(text) ~= "string" or not string.find(text, "|c", 1, true) then return text end
    local cached = readableByText[text]
    if cached then return cached end
    local out = string.gsub(text, "|c(%x%x)(%x%x%x%x%x%x)", lighten)
    if readableCount > 500 then readableByText, readableCount = {}, 0 end
    readableByText[text] = out
    readableCount = readableCount + 1
    return out
end

-- Mixes the channel color into the bubble's base color (amount 0..1), keeping
-- the base alpha. `out` is reused to avoid creating a table per row.
function Themes.Tint(base, channel, amount, out)
    out = out or {}
    for i = 1, 3 do out[i] = base[i] + (channel[i] - base[i]) * amount end
    out[4] = base[4] or 1
    return out
end

-- Texture for a role in the current theme: file, margin, tiled.
function Themes.Texture(role)
    local theme = ns.theme or Themes.LIST.MESSENGERCHAT
    local t = theme.textures[role] or ROUND[role]
    return t[1], t[2], t[3] == true
end

------------------------------------------------------------------------
-- In game
------------------------------------------------------------------------
if ns.On then
    -- Before any frame is created (MainFrame also listens to DB_READY,
    -- but loads later in the .toc).
    ns.On("DB_READY", function(db)
        Themes.Use(db.theme)
    end)

    -- Option changed: applies the theme, suggests its opacity and repaints everything.
    function Themes.Apply()
        local theme = Themes.Use(ns.db.theme)
        ns.db.appearance.bgAlpha = theme.bgAlpha
        ns.Fire("THEME_CHANGED", theme)
    end
end
