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

-- now: epoch; ctx: { playerName, playerGUID }; color(chatType) -> r, g, b
function TestMessages.Build(now, ctx, color)
    color = color or function() return 1, 1, 1 end
    local out = {}
    local t = now - 600   -- ~20 messages 10–20 s apart, ending before now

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

    local me = ctx.playerName or "Eu"
    local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Trovão Furioso]|h|r"

    event("CHAT_MSG_GUILD", "Alguém pra raid hoje às 21h? Falta healer.", "Thalyria Ventoleste")
    event("CHAT_MSG_GUILD", "Eu vou! Levo meu paladino.", me, { [12] = ctx.playerGUID })
    event("CHAT_MSG_GUILD", "Olha o que caiu agora: " .. link, "Brokkar Pedraferro")
    event("CHAT_MSG_GUILD", "Ainda nem acredito.", "Brokkar Pedraferro", nil, 15)  -- grouped
    -- Forever legacies are achievement links with IDs from 62000 (the GUID is
    -- whose progress the tooltip shows)
    local legacy = "|cffffff00|Hachievement:62000:" .. (ctx.playerGUID or "Player-0-00000000")
        .. ":0:0:0:-1:0:0:0:0|h[Sacerdote novato]|h|r"
    plain("Brokkar Pedraferro conquistou o legado " .. legacy .. "!", 1, 1, 0, "CHAT_MSG_GUILD_ACHIEVEMENT")
    event("CHAT_MSG_GUILD", "Finalmente! " .. legacy, "Brokkar Pedraferro", nil, 8)
    plain("|cff4fc3f7[MeuAddon]|r Configurações carregadas.", 1, 1, 1, nil)
    event("CHAT_MSG_WHISPER", "Me passa o invite quando abrir o grupo?", "Sylvenna Luar")
    event("CHAT_MSG_WHISPER_INFORM", "Claro, já te chamo", "Sylvenna Luar", { [12] = ctx.playerGUID })
    event("CHAT_MSG_SAY", "Bom dia, pessoal!", "Aldren Vale")
    event("CHAT_MSG_YELL", "ALGUÉM VENDE MINÉRIO DE TÓRIO?", "Torvak Brasaforte")
    event("CHAT_MSG_CHANNEL", "WTS " .. link .. " PM", "Vito Ferreira", { [4] = "2. Comércio - Cidade", [8] = 2, [9] = "Comércio - Cidade" })
    event("CHAT_MSG_TEXT_EMOTE", "Brokkar Pedraferro dança com você.", "Brokkar Pedraferro")
    event("CHAT_MSG_EMOTE", "acena para todos.", "Aldren Vale")
    event("CHAT_MSG_MONSTER_SAY", "Ouçam-me! Trago notícias de além das nossas fronteiras!", "Pregoeiro de Ventobravo")
    event("CHAT_MSG_MONSTER_SAY", "Ventobravo precisa de heróis!", "Pregoeiro de Ventobravo", nil, 10)
    event("CHAT_MSG_MONSTER_YELL", "Às armas! Defendam os portões!", "Capitão da Guarda")
    event("CHAT_MSG_MONSTER_WHISPER", "Psiu... tenho um trabalho para você.", "Informante")
    event("CHAT_MSG_RAID_BOSS_EMOTE", "%s respira fundo...", "Onyxia")
    event("CHAT_MSG_RAID_WARNING", "Todos fora do fogo!", "Kael Ardente")
    event("CHAT_MSG_PARTY", "Puxo em 3.", "Kael Ardente")

    -- Secret value simulation (combat)
    t = t + 15
    out[#out + 1] = {
        test = true, secret = true, kind = KIND.SECRET,
        event = "CHAT_MSG_PARTY", chatType = "PARTY", tab = Config.TabForEvent("CHAT_MSG_PARTY"),
        time = t, raw = "[Grupo] [Kael Ardente]: foco no add da esquerda!",
    }
    plain("Você recebe o saque: |cffffffff|Hitem:2589::::::::60:::::|h[Linho]|h|rx2.", 0, 0.67, 0, "CHAT_MSG_LOOT", 5)
    return out
end

-- Injects into the game's store.
function TestMessages.Inject()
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
    local list = TestMessages.Build(time(), ctx, color)
    for _, msg in ipairs(list) do ns.store:Add(msg) end
    return #list
end
