-- Core/Config.lua
-- SavedVariables defaults, event -> tab mapping and colors.
-- Pure Lua: nothing here touches frames, so it can be tested with busted.

local _, ns = ...
local Config = {}
ns.Config = Config

------------------------------------------------------------------------
-- MessengerChatDB defaults
------------------------------------------------------------------------
Config.DB_VERSION = 1

Config.defaults = {
    version = 1,
    hideNative = true,        -- false = native chat visible (/mc native)
    frame = {
        point = "BOTTOMLEFT",
        relativePoint = "BOTTOMLEFT",
        x = 64,   -- leaves room for the side bar on the left
        y = 60,
        width = 520,   -- fits the tabs without squeezing
        height = 320,
        scale = 1,
    },
    activeTab = "GERAL",
    historyLimit = 2000,      -- messages kept in memory
    persistHistory = true,    -- keep the last N messages between sessions
    persistCount = 200,
    -- Fixed tabs that are on (General always shows). The filters start off
    -- (each whisper conversation gets its own tab, see autoWhisperTabs);
    -- the Combat Log starts on.
    tabsEnabled = {
        COMBATE = true, LOCAL = false, GUILDA = false, GRUPO = false,
        SUSSURROS = false, CANAIS = false, LOG = false,
    },
    -- Filters created by right-clicking a channel tag:
    -- { key, chatType, channel? }
    customTabs = {},
    autoWhisperTabs = true,   -- a new whisper creates a tab for that conversation
    whisperSound = true,      -- whisper sound for other conversations, even in the game's 5-minute silence
    -- messages of an enabled fixed tab (Guild, Party...), a created filter or
    -- a personalized filter show only in their tab, not in General
    exclusiveTabs = true,
    sideBar = true,           -- side bar with Social, Channels/voice and the chat menu
    minimap = { show = true, angle = 225 },   -- minimap button (angle in degrees)
    smoothMessages = true,    -- new messages fade in and the list scrolls to them with an animation
    fadeWhenIdle = false,
    fadeAlpha = 0.35,
    fadeDelay = 15,           -- seconds without interaction
    returnToGeneral = false,  -- go back to General after `returnDelay` minutes without interaction
    returnDelay = 5,          -- minutes
    appearance = {
        bgAlpha = 0.25,       -- same default transparency as Blizzard's chat
        fontSize = 15,
        bubbleWidth = 0.78,   -- maximum bubble width (fraction of the list)
    },
    theme = "MESSENGERCHAT",    -- Core/Themes.lua
    debug = false,
    -- styleVersion is not in the defaults: missing = old SavedVariables
}

-- Adjustments for users with SavedVariables from earlier versions. Only
-- touches values still at the old default (never overwrites choices).
function Config.Migrate(db)
    local v = db.styleVersion or 1
    if v < 2 then
        -- new look: larger font and a slightly more opaque background
        if db.appearance.fontSize == 13 then db.appearance.fontSize = 15 end
        if db.appearance.bgAlpha == 0.9 then db.appearance.bgAlpha = 0.92 end
    end
    if v < 3 then
        -- background like Blizzard's chat (black, 25%)
        local a = db.appearance.bgAlpha
        if a == 0.9 or a == 0.92 then db.appearance.bgAlpha = 0.25 end
    end
    if v < 4 then
        -- wider default window (only if still at the old width)
        if db.frame and db.frame.width == 520 then db.frame.width = 600 end
    end
    if v < 5 then
        -- halfway between 520 and 600
        if db.frame and db.frame.width == 600 then db.frame.width = 560 end
    end
    if v < 6 then
        -- history between sessions now starts on
        if db.persistHistory == false then db.persistHistory = true end
    end
    if v < 7 then
        -- default width back to 520
        if db.frame and (db.frame.width == 560 or db.frame.width == 600) then db.frame.width = 520 end
    end
    if v < 8 then
        -- the "EllesmereUI" theme was renamed "Minimal"
        if db.theme == "ELLESMEREUI" then db.theme = "MINIMAL" end
    end
    if v < 9 then
        -- Whispers now starts off (conversations get their own tabs)
        if db.tabsEnabled and db.tabsEnabled.SUSSURROS == true then db.tabsEnabled.SUSSURROS = false end
    end
    if v < 10 then
        -- Minimal became more transparent (like the empty action bar slots)
        if db.theme == "MINIMAL" and db.appearance and db.appearance.bgAlpha == 0.65 then
            db.appearance.bgAlpha = 0.45
        end
    end
    if v < 11 then
        -- the "Modern font" option was removed: Lato is always used
        if db.appearance then db.appearance.modernFont = nil end
    end
    if v < 12 then
        -- created filters became exclusive by default (was off)
        if db.exclusiveFilters == false then db.exclusiveFilters = true end
    end
    if v < 13 then
        -- the addon was renamed (Chat Bubbles -> Messenger Chat) and so was
        -- its default theme's key
        if db.theme == "CHAT" .. "BUBBLES" then db.theme = "MESSENGERCHAT" end
    end
    if v < 14 then
        -- "only in its tab" for fixed tabs and for created filters became one
        -- option (exclusiveTabs): off if the player had turned either one off
        if db.exclusiveFilters == false then db.exclusiveTabs = false end
        db.exclusiveFilters = nil
    end
    db.styleVersion = 14
    return db
end

Config.FRAME_MIN_WIDTH = 300
Config.FRAME_MIN_HEIGHT = 180
Config.FRAME_MAX_WIDTH = 1400
Config.FRAME_MAX_HEIGHT = 1000

-- Recursively copies missing defaults into db (never overwrites existing values).
-- Default tables are copied, never shared with db.
function Config.ApplyDefaults(db, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(db[key]) ~= "table" then db[key] = {} end
            Config.ApplyDefaults(db[key], value)
        elseif db[key] == nil then
            db[key] = value
        end
    end
    return db
end

------------------------------------------------------------------------
-- Options adjustable in the options panel (/mc config). `path` is the path
-- in MessengerChatDB. Sliders have min/max/step; checkboxes only the type.
-- `apply` says what must be redone when the option changes.
------------------------------------------------------------------------
Config.OPTIONS = {
    { key = "theme", path = { "theme" }, kind = "choice",
      choices = { "MESSENGERCHAT", "MINIMAL" }, apply = "theme" },
    { key = "fontSize", path = { "appearance", "fontSize" }, kind = "slider",
      min = 11, max = 20, step = 1, apply = "fonts" },
    { key = "bgAlpha", path = { "appearance", "bgAlpha" }, kind = "slider",
      min = 0, max = 1, step = 0.01, apply = "background", percent = true },
    { key = "bubbleWidth", path = { "appearance", "bubbleWidth" }, kind = "slider",
      min = 0.6, max = 0.9, step = 0.02, apply = "list", percent = true },
    { key = "sideBar", path = { "sideBar" }, kind = "check", apply = "sidebar" },
    { key = "minimapButton", path = { "minimap", "show" }, kind = "check", apply = "minimap" },
    { key = "smoothMessages", path = { "smoothMessages" }, kind = "check", apply = "none" },
    { key = "fadeWhenIdle", path = { "fadeWhenIdle" }, kind = "check", apply = "fade" },
    { key = "fadeAlpha", path = { "fadeAlpha" }, kind = "slider",
      min = 0.1, max = 0.8, step = 0.05, apply = "fade", percent = true },
    { key = "fadeDelay", path = { "fadeDelay" }, kind = "slider",
      min = 5, max = 60, step = 5, apply = "fade", suffix = "s" },
    { key = "returnToGeneral", path = { "returnToGeneral" }, kind = "check", apply = "fade" },
    { key = "returnDelay", path = { "returnDelay" }, kind = "slider",
      min = 1, max = 30, step = 1, apply = "fade", suffix = " min" },
    { key = "tab_COMBATE", path = { "tabsEnabled", "COMBATE" }, kind = "check", apply = "tabs" },
    { key = "tab_LOCAL", path = { "tabsEnabled", "LOCAL" }, kind = "check", apply = "tabs" },
    { key = "tab_GUILDA", path = { "tabsEnabled", "GUILDA" }, kind = "check", apply = "tabs" },
    { key = "tab_GRUPO", path = { "tabsEnabled", "GRUPO" }, kind = "check", apply = "tabs" },
    { key = "tab_SUSSURROS", path = { "tabsEnabled", "SUSSURROS" }, kind = "check", apply = "tabs" },
    { key = "autoWhisperTabs", path = { "autoWhisperTabs" }, kind = "check", apply = "none" },
    { key = "whisperSound", path = { "whisperSound" }, kind = "check", apply = "none" },
    { key = "exclusiveTabs", path = { "exclusiveTabs" }, kind = "check", apply = "list" },
    { key = "tab_CANAIS", path = { "tabsEnabled", "CANAIS" }, kind = "check", apply = "tabs" },
    { key = "tab_LOG", path = { "tabsEnabled", "LOG" }, kind = "check", apply = "tabs" },
    { key = "historyLimit", path = { "historyLimit" }, kind = "slider",
      min = 500, max = 5000, step = 250, apply = "history" },
    { key = "persistHistory", path = { "persistHistory" }, kind = "check", apply = "none" },
    { key = "persistCount", path = { "persistCount" }, kind = "slider",
      min = 50, max = 500, step = 50, apply = "none" },
}

function Config.Option(key)
    for _, opt in ipairs(Config.OPTIONS) do
        if opt.key == key then return opt end
    end
    return nil
end

-- Valid value for the option: right type, within limits, on the step.
function Config.Clamp(opt, value)
    if opt.kind == "check" then return value == true end
    if opt.kind == "choice" then
        for _, c in ipairs(opt.choices) do
            if c == value then return value end
        end
        return opt.choices[1]
    end
    value = tonumber(value) or opt.min
    if value < opt.min then value = opt.min end
    if value > opt.max then value = opt.max end
    local steps = math.floor((value - opt.min) / opt.step + 0.5)
    value = opt.min + steps * opt.step
    -- avoids 0.30000000000000004 in fractional values
    return math.floor(value * 1000 + 0.5) / 1000
end

function Config.GetOption(db, opt)
    local node = db
    for i = 1, #opt.path - 1 do node = node[opt.path[i]] end
    return node[opt.path[#opt.path]]
end

function Config.SetOption(db, opt, value)
    local node = db
    for i = 1, #opt.path - 1 do node = node[opt.path[i]] end
    value = Config.Clamp(opt, value)
    node[opt.path[#opt.path]] = value
    return value
end

-- Fixes out-of-range values (hand-edited SavedVariables, old versions).
function Config.Sanitize(db)
    for _, opt in ipairs(Config.OPTIONS) do
        Config.SetOption(db, opt, Config.GetOption(db, opt))
    end
    return db
end

------------------------------------------------------------------------
-- Tabs (the order of this list is the order in the bar)
------------------------------------------------------------------------
-- COMBATE is not a filter: it shows Blizzard's combat log
-- (UI/CombatLog.lua) and never gets messages from our list.
Config.TABS = { "GERAL", "COMBATE", "LOCAL", "GUILDA", "GRUPO", "SUSSURROS", "CANAIS", "LOG" }

-- Event -> tab mapping. GERAL shows everything and is not listed here.
-- To change where something shows up, edit only this table.
Config.EVENT_TAB = {
    -- Local
    CHAT_MSG_SAY = "LOCAL",
    CHAT_MSG_YELL = "LOCAL",
    CHAT_MSG_EMOTE = "LOCAL",
    CHAT_MSG_TEXT_EMOTE = "LOCAL",
    CHAT_MSG_MONSTER_SAY = "LOCAL",
    CHAT_MSG_MONSTER_YELL = "LOCAL",
    CHAT_MSG_MONSTER_EMOTE = "LOCAL",
    CHAT_MSG_MONSTER_WHISPER = "LOCAL",   -- NPC whispers go to Local
    CHAT_MSG_RAID_BOSS_EMOTE = "LOCAL",
    CHAT_MSG_RAID_BOSS_WHISPER = "LOCAL",

    -- Guild
    CHAT_MSG_GUILD = "GUILDA",
    CHAT_MSG_OFFICER = "GUILDA",

    -- Party/Raid
    CHAT_MSG_PARTY = "GRUPO",
    CHAT_MSG_PARTY_LEADER = "GRUPO",
    CHAT_MSG_RAID = "GRUPO",
    CHAT_MSG_RAID_LEADER = "GRUPO",
    CHAT_MSG_RAID_WARNING = "GRUPO",
    CHAT_MSG_INSTANCE_CHAT = "GRUPO",
    CHAT_MSG_INSTANCE_CHAT_LEADER = "GRUPO",

    -- Whispers (players and Battle.net, sent and received)
    CHAT_MSG_WHISPER = "SUSSURROS",
    CHAT_MSG_WHISPER_INFORM = "SUSSURROS",
    CHAT_MSG_BN_WHISPER = "SUSSURROS",
    CHAT_MSG_BN_WHISPER_INFORM = "SUSSURROS",

    -- Numbered channels
    CHAT_MSG_CHANNEL = "CANAIS",

    -- Log
    CHAT_MSG_SYSTEM = "LOG",
    CHAT_MSG_LOOT = "LOG",
    CHAT_MSG_MONEY = "LOG",
    CHAT_MSG_CURRENCY = "LOG",
    CHAT_MSG_COMBAT_XP_GAIN = "LOG",
    CHAT_MSG_COMBAT_FACTION_CHANGE = "LOG",
    CHAT_MSG_SKILL = "LOG",
    CHAT_MSG_ACHIEVEMENT = "LOG",
    CHAT_MSG_GUILD_ACHIEVEMENT = "LOG",
    CHAT_MSG_TRADESKILLS = "LOG",
    CHAT_MSG_OPENING = "LOG",
}

-- Lines from the AddMessage hook (addon prints, etc.) go here.
Config.ADDMESSAGE_TAB = "LOG"

-- Tab of an event; nil = shows only in GERAL.
function Config.TabForEvent(event)
    return Config.EVENT_TAB[event]
end

-- Does the message show in the tab? GERAL accepts everything.
function Config.EventInTab(event, tab)
    if tab == "GERAL" then return true end
    return Config.EVENT_TAB[event] == tab
end

------------------------------------------------------------------------
-- Row type per event. Only the events listed here are "structured":
-- the observer filter keeps their arguments and the line becomes a bubble,
-- an emote or a boss banner. Any other event (system, loot...) and
-- AddMessage without an event (addon prints) become plain lines.
------------------------------------------------------------------------
Config.KIND = {
    BUBBLE = "BUBBLE",
    EMOTE = "EMOTE",
    BOSS = "BOSS",
    PLAIN = "PLAIN",
    SECRET = "SECRET",
}

local K = Config.KIND
Config.EVENT_KIND = {
    CHAT_MSG_SAY = K.BUBBLE,
    CHAT_MSG_YELL = K.BUBBLE,
    CHAT_MSG_GUILD = K.BUBBLE,
    CHAT_MSG_OFFICER = K.BUBBLE,
    CHAT_MSG_PARTY = K.BUBBLE,
    CHAT_MSG_PARTY_LEADER = K.BUBBLE,
    CHAT_MSG_RAID = K.BUBBLE,
    CHAT_MSG_RAID_LEADER = K.BUBBLE,
    CHAT_MSG_RAID_WARNING = K.BUBBLE,
    CHAT_MSG_INSTANCE_CHAT = K.BUBBLE,
    CHAT_MSG_INSTANCE_CHAT_LEADER = K.BUBBLE,
    CHAT_MSG_WHISPER = K.BUBBLE,
    CHAT_MSG_WHISPER_INFORM = K.BUBBLE,
    CHAT_MSG_BN_WHISPER = K.BUBBLE,
    CHAT_MSG_BN_WHISPER_INFORM = K.BUBBLE,
    CHAT_MSG_CHANNEL = K.BUBBLE,
    CHAT_MSG_MONSTER_SAY = K.BUBBLE,
    CHAT_MSG_MONSTER_YELL = K.BUBBLE,
    CHAT_MSG_MONSTER_WHISPER = K.BUBBLE,
    CHAT_MSG_RAID_BOSS_WHISPER = K.BUBBLE,
    CHAT_MSG_EMOTE = K.EMOTE,
    CHAT_MSG_TEXT_EMOTE = K.EMOTE,
    CHAT_MSG_MONSTER_EMOTE = K.EMOTE,
    CHAT_MSG_RAID_BOSS_EMOTE = K.BOSS,
}

-- NPC events (fixed color, "NPC" tag, never a class color).
Config.NPC_EVENTS = {
    CHAT_MSG_MONSTER_SAY = true,
    CHAT_MSG_MONSTER_YELL = true,
    CHAT_MSG_MONSTER_WHISPER = true,
    CHAT_MSG_MONSTER_EMOTE = true,
    CHAT_MSG_RAID_BOSS_EMOTE = true,
    CHAT_MSG_RAID_BOSS_WHISPER = true,
}

-- Yells (player or NPC): larger text, "Yell" tag and yell-colored stripe.
Config.YELL_EVENTS = {
    CHAT_MSG_YELL = true,
    CHAT_MSG_MONSTER_YELL = true,
    CHAT_MSG_RAID_WARNING = true,
}

function Config.IsYell(msg)
    return msg ~= nil and Config.YELL_EVENTS[msg.event] == true
end

-- Events where the sender is the player and arg2 is the recipient.
Config.OUTGOING_EVENTS = {
    CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_BN_WHISPER_INFORM = true,
}

function Config.KindForEvent(event)
    return Config.EVENT_KIND[event]
end

function Config.IsStructured(event)
    return Config.EVENT_KIND[event] ~= nil
end

Config.GROUP_WINDOW = 120        -- seconds to group consecutive bubbles
Config.LINE_CACHE_SIZE = 512     -- lineIDs remembered for deduplication
Config.TEXT_DEDUP_WINDOW = 0.5   -- seconds (lines without lineID in different windows)

------------------------------------------------------------------------
-- Interface colors (r, g, b, a from 0 to 1)
------------------------------------------------------------------------
-- Palette inspired by the Claude app's dark mode: warm grays,
-- cream text and clay orange (#D97757) as the accent.
Config.COLORS = {
    -- Window background like Blizzard's chat: translucent black (the
    -- opacity comes from appearance.bgAlpha, default 25%), nearly invisible border.
    frameBg = { 0, 0, 0 },
    frameBorder = { 1, 1, 1, 0.08 },
    editBg = { 0, 0, 0, 0.45 },
    editBorder = { 0.290, 0.290, 0.271, 1 },      -- #4A4A45
    editBorderFocus = { 1, 1, 1, 0.85 },          -- white while typing
    accent = { 0.851, 0.467, 0.341, 1 },          -- #D97757
    muted = { 0.604, 0.596, 0.573, 1 },           -- #9A9892

    -- Bubbles
    -- dark base: in Moderno the channel color is mixed in (tint)
    bubbleOther = { 0.149, 0.149, 0.141, 0.98 },  -- #262624
    bubbleSelf = { 0.118, 0.118, 0.110, 0.98 },   -- #1E1E1C (a little darker than the others)
    bubbleWhisper = { 0.26, 0.20, 0.29, 0.98 },   -- received whisper
    bubbleNPC = { 0.26, 0.22, 0.16, 0.98 },       -- parchment
    bubbleSecret = { 0.165, 0.165, 0.157, 0.90 },
    -- bubble outline (only in themes with an outline; false = none)
    bubbleBorder = false, bubbleBorderSelf = false, bubbleBorderWhisper = false, bubbleBorderNPC = false,
    bubbleShadow = { 0, 0, 0, 0.45 },
    stripeAlpha = { 1, 1, 1, 0.95 },              -- opacity of the channel stripe
    bubbleText = { 0.980, 0.976, 0.961, 1 },      -- #FAF9F5
    npcName = { 1.00, 0.82, 0.45, 1 },
    time = { 0.604, 0.596, 0.573, 1 },
    emote = { 0.92, 0.58, 0.40, 1 },
    bossBg = { 0.40, 0.12, 0.10, 0.92 },
    bossText = { 1.00, 0.86, 0.45, 1 },
    dateBg = { 0.188, 0.188, 0.180, 0.95 },
    dateText = { 0.761, 0.753, 0.714, 1 },        -- #C2C0B6

    -- Tabs
    tabIdleBg = false,                            -- false: inactive tab without background
    tabActiveBg = { 0.188, 0.188, 0.180, 1 },     -- same color as the bubbles
    tabHoverBg = { 1, 1, 1, 0.05 },
    tabActiveText = { 0.980, 0.976, 0.961, 1 },
    tabIdleText = { 0.604, 0.596, 0.573, 1 },
    tabHighlightBg = { 0.40, 0.30, 0.48, 0.35 },
    tabHighlightText = { 0.88, 0.78, 0.96, 1 },
    tabUnderline = false,                         -- false: no underline on the active tab
    badgeBg = { 0.851, 0.467, 0.341, 1 },         -- clay
}
-- These are the colors of the default theme; Core/Themes.lua swaps the
-- values in this same table when the theme changes (anyone holding the
-- reference sees the new colors).

------------------------------------------------------------------------
-- Row measurements (UI units)
------------------------------------------------------------------------
Config.LAYOUT = {
    listPadLeft = 6, listPadRight = 6, listPadTop = 4, listPadBottom = 4,
    bubbleMaxRatio = 0.78,   -- maximum bubble width relative to the list
    padX = 12, padY = 7,     -- bubble inner padding
    nameGap = 2,             -- between the header (name) and the text
    gap = 8,                 -- between bubbles
    gapGrouped = 2,          -- between grouped bubbles
    timeGap = 8,             -- space reserved to the left of the time
    pillPadX = 5, pillHeight = 14,
    sliceMargin = 10,        -- radius of Bubble.png
    pillSliceMargin = 7,     -- radius of Pill.png
    -- font size offset relative to appearance.fontSize
    fontName = -1, fontLabel = -3, fontTime = -3, fontPlain = -1,
    fontYell = 2, fontBoss = 1, fontDate = -2,
}
