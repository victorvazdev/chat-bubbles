-- Ingest/TestMessages.lua
-- /mc test: sample messages of every kind, including NPC, boss
-- emote and a SIMULATED secret value. They go straight into the store (not
-- to the native chat nor to other addons). Build is pure Lua.
--
-- The secret value simulation does not use a real secret value (addons
-- cannot create one): it is a record marked secret = true with the
-- formatted line in raw, which follows the same drawing path as the real case.

local _, ns = ...
local Config, Message = ns.Config, ns.Message
local KIND = Config.KIND

local TestMessages = {}
ns.TestMessages = TestMessages

local function args(text, sender, extra)
    local a = { n = 18, text, sender or "", "", "", sender or "", "", 0, 0, "", 0, nil, "", 0 }
    for k, v in pairs(extra or {}) do a[k] = v end
    return a
end

-- Battle.net friends of the sample: conversation tabs (filters) that
-- /mc test opens. One is long (scroll bar, long message), the other ends
-- with an unread whisper.
TestMessages.FRIENDS = {
    { name = "Aurora", tag = "Aurora#1842" },
    { name = "Dante", tag = "Dante#3307" },
}

-- now: epoch; ctx: { playerName, playerGUID }; color(chatType) -> r, g, b
function TestMessages.Build(now, ctx, color)
    color = color or function() return 1, 1, 1 end
    local out = {}
    local t = now - 900   -- ~30 messages 10–20 s apart, ending before now

    local function event(ev, text, sender, extra, dt)
        t = t + (dt or 20)
        local chatType = Message.ChatType(ev)
        local r, g, b = color(chatType, extra and extra[8])
        local m = Message.FromEvent(ev, args(text, sender, extra), nil, r, g, b, t, ctx)
        m.test = true
        out[#out + 1] = m
    end

    local function plain(text, r, g, b, ev, dt)
        t = t + (dt or 10)
        local m = Message.FromPlain(text, r, g, b, ev, t)
        m.test = true
        out[#out + 1] = m
    end

    -- Battle.net whisper with a sample friend (no real bnSenderID: the
    -- conversation is found by the BattleTag and the name is not a link).
    local function bnet(friend, text, outgoing, dt)
        event(outgoing and "CHAT_MSG_BN_WHISPER_INFORM" or "CHAT_MSG_BN_WHISPER", text, friend.name,
            outgoing and { [12] = ctx.playerGUID } or nil, dt)
        local m = out[#out]
        m.bnTag, m.noLink = friend.tag, true
    end

    local me = ctx.playerName or "Me"
    local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r"

    event("CHAT_MSG_GUILD", "Anyone up for a raid tonight at 9? We need a healer.", "Thalyria Windcrest")
    event("CHAT_MSG_GUILD", "I'm in! Bringing my paladin.", me, { [12] = ctx.playerGUID })
    event("CHAT_MSG_GUILD", "Look what just dropped: " .. link, "Brokkar Stonehammer")
    event("CHAT_MSG_GUILD", "I still can't believe it.", "Brokkar Stonehammer", nil, 15)  -- grouped
    event("CHAT_MSG_GUILD", "Raid guide here: https://www.example.com/raid-guide", "Thalyria Windcrest", nil, 12)
    -- Forever legacies are achievement links with IDs from 62000 (the GUID is
    -- whose progress the tooltip shows). The game does not announce them in
    -- chat; players link them.
    local legacy = "|cffffff00|Hachievement:62000:" .. (ctx.playerGUID or "Player-0-00000000")
        .. ":0:0:0:-1:0:0:0:0|h[Novice Priest]|h|r"
    event("CHAT_MSG_GUILD", "Finally got it! " .. legacy, "Brokkar Stonehammer", nil, 8)
    plain("|cff4fc3f7[MyAddon]|r Settings loaded.", 1, 1, 1, nil)
    event("CHAT_MSG_WHISPER", "Can you invite me when the group opens?", "Sylvenna Moonbrook")
    event("CHAT_MSG_WHISPER_INFORM", "Sure, inviting you in a sec", "Sylvenna Moonbrook", { [12] = ctx.playerGUID })
    event("CHAT_MSG_SAY", "Good morning, everyone!", "Aldren Vale")
    event("CHAT_MSG_YELL", "ANYONE SELLING THORIUM ORE?", "Torvak Emberforge")
    event("CHAT_MSG_CHANNEL", "WTS " .. link .. " PM", "Rowan Ashford", { [4] = "2. Trade - City", [8] = 2, [9] = "Trade - City" })
    event("CHAT_MSG_TEXT_EMOTE", "Brokkar Stonehammer dances with you.", "Brokkar Stonehammer")
    event("CHAT_MSG_EMOTE", "waves at everyone.", "Aldren Vale")
    event("CHAT_MSG_MONSTER_SAY", "Hear me! I bring news from beyond our borders!", "Stormwind Town Crier")
    event("CHAT_MSG_MONSTER_SAY", "Stormwind needs heroes!", "Stormwind Town Crier", nil, 10)
    event("CHAT_MSG_MONSTER_YELL", "To arms! Defend the gates!", "Captain of the Guard")
    event("CHAT_MSG_MONSTER_WHISPER", "Psst... I have a job for you.", "Informant")
    event("CHAT_MSG_RAID_BOSS_EMOTE", "%s takes in a deep breath...", "Onyxia")
    event("CHAT_MSG_RAID_WARNING", "Everyone out of the fire!", "Kael Brightflame")
    event("CHAT_MSG_PARTY", "Pulling in 3.", "Kael Brightflame")

    -- Secret value simulation (combat)
    t = t + 15
    out[#out + 1] = {
        test = true, secret = true, kind = KIND.SECRET,
        event = "CHAT_MSG_PARTY", chatType = "PARTY", tab = Config.TabForEvent("CHAT_MSG_PARTY"),
        time = t, raw = "[Party] [Kael Brightflame]: focus the add on the left!",
    }
    plain("You receive loot: |cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|rx2.", 0, 0.67, 0, "CHAT_MSG_LOOT", 5)

    -- Battle.net conversations
    local aurora, dante = TestMessages.FRIENDS[1], TestMessages.FRIENDS[2]
    bnet(aurora, "Did you finish the valley quest?", false)
    bnet(aurora, "I'm stuck on the last boss", false, 6)
    bnet(aurora, "finished it last night", true, 25)
    bnet(aurora, "the trick is to pull the adds out of the room before you attack the boss, otherwise he heals everyone and the fight never ends", true, 30)
    bnet(aurora, "makes sense, I'll try again", false, 40)
    bnet(aurora, "thanks for the tip!", false, 5)
    bnet(aurora, "good luck, ping me if you need help", true, 20)
    bnet(aurora, "will do", false, 15)
    bnet(dante, "Up for a dungeon later?", false, 10)
    return out
end

-- Seconds between messages in the slow mode (/mc test, for filming).
TestMessages.INTERVAL = 1.5
local ticker

-- Injects into the game's store. slow: one message every INTERVAL seconds,
-- stamped with the real time and without switching tabs (a new /mc test
-- restarts it); otherwise all at once, opening the long conversation.
function TestMessages.Inject(slow)
    local ctx = {
        playerName = UnitName("player"),
        playerGUID = UnitGUID("player"),
    }
    local function color(chatType, channelIndex)
        local key = chatType
        if chatType == "CHANNEL" and channelIndex then key = "CHANNEL" .. channelIndex end
        local info = ChatTypeInfo and ChatTypeInfo[key]
        if info then return info.r, info.g, info.b end
        return 1, 1, 1
    end
    -- Conversation tabs before the messages, so they are indexed and the
    -- one not opened counts its whisper as unread.
    local Tabs = ns.Tabs
    local specs = {}
    if Tabs and Tabs.AddFilter then
        for i, friend in ipairs(TestMessages.FRIENDS) do
            specs[i] = ns.TabState.FilterFor({ chatType = "BN_WHISPER", bnTag = friend.tag })
            if specs[i] then Tabs.AddFilter(specs[i], true) end
        end
    end
    local list = TestMessages.Build(time(), ctx, color)
    if slow and C_Timer and C_Timer.NewTicker then
        if ticker then ticker:Cancel() end
        local i = 0
        ticker = C_Timer.NewTicker(TestMessages.INTERVAL, function()
            i = i + 1
            local msg = list[i]
            if not msg then return end
            msg.time = time()
            ns.store:Add(msg)
            if i >= #list then ticker = nil end
        end, #list)
        return #list
    end
    for _, msg in ipairs(list) do ns.store:Add(msg) end
    -- Opens the long conversation (scroll bar, long message, Battle.net bubbles).
    if specs[1] and Tabs.Select then Tabs.Select(specs[1].key) end
    return #list
end
