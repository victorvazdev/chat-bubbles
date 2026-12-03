describe("Message", function()
    local ns, Message, KIND
    local ctx = { playerGUID = "Player-1-ME", playerName = "Victor Vaz" }

    before_each(function()
        WowEnv.install_secret_stub()
        ns = WowEnv.load_pure()
        Message, KIND = ns.Message, ns.Config.KIND
    end)
    after_each(WowEnv.remove_secret_stub)

    it("normaliza fala de guilda", function()
        local a = WowEnv.args({ text = "raid hoje?", sender = "Thalyria", lineID = 5, guid = "Player-1-X" })
        local m = Message.FromEvent("CHAT_MSG_GUILD", a, "fmt", 0.25, 1, 0.25, 1000, ctx)
        assert.are.equal(KIND.BUBBLE, m.kind)
        assert.are.equal("GUILDA", m.tab)
        assert.are.equal("GUILD", m.chatType)
        assert.are.equal("Thalyria", m.sender)
        assert.are.equal("raid hoje?", m.text)
        assert.are.equal(5, m.lineID)
        assert.is_false(m.isSelf)
        assert.is_false(m.secret)
    end)

    it("reconhece minha mensagem pelo GUID", function()
        local a = WowEnv.args({ text = "eu vou", sender = "Victor Vaz", lineID = 1, guid = "Player-1-ME" })
        assert.is_true(Message.FromEvent("CHAT_MSG_SAY", a, "", 1, 1, 1, 0, ctx).isSelf)
    end)

    it("reconhece minha mensagem pelo nome quando não há GUID", function()
        local a = WowEnv.args({ text = "x", sender = "Victor Vaz-Azralon", lineID = 1 })
        assert.is_true(Message.FromEvent("CHAT_MSG_SAY", a, "", 1, 1, 1, 0, ctx).isSelf)
    end)

    it("sussurro enviado: remetente sou eu, arg2 é o destino", function()
        local a = WowEnv.args({ text = "já te chamo", sender = "Sylvenna", lineID = 9 })
        local m = Message.FromEvent("CHAT_MSG_WHISPER_INFORM", a, "", 1, 0.5, 1, 0, ctx)
        assert.is_true(m.isSelf)
        assert.are.equal("Sylvenna", m.target)
        assert.are.equal("Victor Vaz", m.sender)
        assert.are.equal("SUSSURROS", m.tab)
    end)

    it("jogador para o convite de grupo: autor da mensagem ou destino do sussurro", function()
        local sent = Message.FromEvent("CHAT_MSG_WHISPER_INFORM",
            WowEnv.args({ text = "oi", sender = "Diivx Forever-Azralon", lineID = 3, guid = "Player-1-D" }), "", 1, 1, 1, 0, ctx)
        local name, guid = Message.GroupPartner(sent)
        assert.are.equal("Diivx Forever-Azralon", name)
        assert.are.equal("Player-1-D", guid)
        local got = Message.FromEvent("CHAT_MSG_WHISPER",
            WowEnv.args({ text = "oi", sender = "Diivx Forever", lineID = 4, guid = "Player-1-D" }), "", 1, 1, 1, 0, ctx)
        assert.are.equal("Diivx Forever", (Message.GroupPartner(got)))
        local say = Message.FromEvent("CHAT_MSG_SAY", WowEnv.args({ text = "oi", sender = "Ana", lineID = 5 }), "", 1, 1, 1, 0, ctx)
        assert.are.equal("Ana", (Message.GroupPartner(say)))
        local mine = Message.FromEvent("CHAT_MSG_SAY", WowEnv.args({ text = "oi", sender = "Victor Vaz", lineID = 6 }), "", 1, 1, 1, 0, ctx)
        assert.is_nil(Message.GroupPartner(mine))
        assert.is_nil(Message.GroupPartner({ chatType = "MONSTER_SAY", sender = "Pregoeiro", isNPC = true }))
        assert.is_nil(Message.GroupPartner({ chatType = "SYSTEM" }))
        assert.is_nil(Message.GroupPartner({ chatType = "BN_WHISPER", sender = "Ana" }))
    end)

    it("texto puro para copiar: links mostram o texto, sem cores nem ícones", function()
        local t = "olha |cffa335ee|Hitem:19019::::|h[Trovão]|h|r |TInterface\\x:12|tagora |cff00ff00verde|r ||"
        assert.are.equal("olha [Trovão] agora verde |", Message.PlainText(t))
        assert.are.equal("", Message.PlainText(nil))
    end)

    it("canal numerado guarda índice e nome", function()
        local a = WowEnv.args({ text = "vendo", sender = "Vin", lineID = 2,
            channelIndex = 2, channelBase = "Comércio", channelString = "2. Comércio - Ventobravo" })
        local m = Message.FromEvent("CHAT_MSG_CHANNEL", a, "", 1, 1, 1, 0, ctx)
        assert.are.equal(2, m.channelIndex)
        assert.are.equal("Comércio", m.channelName)
        assert.are.equal("CANAIS", m.tab)
    end)

    it("NPC: substitui %s pelo nome e nunca é 'eu'", function()
        local a = WowEnv.args({ text = "%s ruge!", sender = "Onyxia", lineID = 3 })
        local m = Message.FromEvent("CHAT_MSG_RAID_BOSS_EMOTE", a, "", 1, 1, 1, 0, ctx)
        assert.are.equal("Onyxia ruge!", m.text)
        assert.are.equal(KIND.BOSS, m.kind)
        assert.is_true(m.isNPC)
        assert.is_false(m.isSelf)
        assert.are.equal("LOCAL", m.tab)
    end)

    it("sussurro de NPC vai para Local", function()
        local a = WowEnv.args({ text = "psst", sender = "Guarda", lineID = 4 })
        assert.are.equal("LOCAL", Message.FromEvent("CHAT_MSG_MONSTER_WHISPER", a, "", 1, 1, 1, 0, ctx).tab)
    end)

    describe("valor secreto", function()
        it("texto secreto: registro neutro, nada extraído", function()
            local a = WowEnv.args({ sender = "Kael", lineID = 7 })
            a[1] = WowEnv.secret("texto")
            local raw = WowEnv.secret("linha formatada")
            local m = Message.FromEvent("CHAT_MSG_PARTY", a, raw, 1, 1, 1, 0, ctx)
            assert.is_true(m.secret)
            assert.are.equal(KIND.SECRET, m.kind)
            assert.is_nil(m.sender)
            assert.is_nil(m.text)
            assert.are.equal(raw, m.raw) -- passes it on without reading
            assert.are.equal("GRUPO", m.tab)
            assert.are.equal(7, m.lineID)
        end)

        it("só o nome secreto já basta para o caminho secreto", function()
            local a = WowEnv.args({ text = "oi", lineID = 7 })
            a[2] = WowEnv.secret("nome")
            assert.is_true(Message.FromEvent("CHAT_MSG_SAY", a, "", 1, 1, 1, 0, ctx).secret)
        end)

        it("GUID, lineID e cores secretos viram nil", function()
            local a = WowEnv.args({ text = "oi", sender = "A" })
            a[11] = WowEnv.secret("id")
            a[12] = WowEnv.secret("guid")
            local m = Message.FromEvent("CHAT_MSG_SAY", a, "", WowEnv.secret("r"), 1, 1, 0, ctx)
            assert.is_nil(m.lineID)
            assert.is_nil(m.senderGUID)
            assert.is_nil(m.r)
        end)

        it("linha simples secreta", function()
            local s = WowEnv.secret("sys")
            local m = Message.FromPlain(s, 1, 1, 0, "CHAT_MSG_SYSTEM", 0, 1)
            assert.is_true(m.secret)
            assert.are.equal(s, m.raw)
            assert.is_nil(m.text)
        end)
    end)

    describe("FromPlain", function()
        it("print de addon vai para Log", function()
            local m = Message.FromPlain("[MeuAddon] ok", 0.5, 0.5, 1, nil, 0)
            assert.are.equal(KIND.PLAIN, m.kind)
            assert.are.equal("LOG", m.tab)
            assert.are.equal("[MeuAddon] ok", m.text)
        end)

        it("evento desconhecido também vai para Log", function()
            assert.are.equal("LOG", Message.FromPlain("x", 1, 1, 1, "CHAT_MSG_BG_SYSTEM_NEUTRAL", 0).tab)
        end)
    end)

    describe("CanGroup", function()
        local function bubble(sender, t, extra)
            local m = { kind = KIND.BUBBLE, event = "CHAT_MSG_GUILD", sender = sender, time = t, isSelf = false }
            for k, v in pairs(extra or {}) do m[k] = v end
            return m
        end

        it("mesmo remetente e canal, menos de 2 min", function()
            assert.is_true(Message.CanGroup(bubble("A", 0), bubble("A", 119)))
        end)
        it("passou da janela", function()
            assert.is_false(Message.CanGroup(bubble("A", 0), bubble("A", 120)))
        end)
        it("remetente diferente", function()
            assert.is_false(Message.CanGroup(bubble("A", 0), bubble("B", 1)))
        end)
        it("canal diferente", function()
            assert.is_false(Message.CanGroup(bubble("A", 0), bubble("A", 1, { event = "CHAT_MSG_SAY" })))
            assert.is_false(Message.CanGroup(
                bubble("A", 0, { event = "CHAT_MSG_CHANNEL", channelIndex = 1 }),
                bubble("A", 1, { event = "CHAT_MSG_CHANNEL", channelIndex = 2 })))
        end)
        it("nunca agrupa secreto nem emote", function()
            assert.is_false(Message.CanGroup(bubble("A", 0), bubble("A", 1, { secret = true })))
            assert.is_false(Message.CanGroup(bubble("A", 0, { kind = KIND.EMOTE }), bubble("A", 1)))
        end)
        it("minhas mensagens agrupam por destinatário", function()
            local me = { isSelf = true, event = "CHAT_MSG_WHISPER_INFORM" }
            assert.is_true(Message.CanGroup(bubble("Eu", 0, me), bubble("Eu", 1, me)))
            assert.is_false(Message.CanGroup(
                bubble("Eu", 0, { isSelf = true, event = "CHAT_MSG_WHISPER_INFORM", target = "X" }),
                bubble("Eu", 1, { isSelf = true, event = "CHAT_MSG_WHISPER_INFORM", target = "Y" })))
        end)
        it("NPC agrupa falas seguidas", function()
            local npc = { event = "CHAT_MSG_MONSTER_SAY", isNPC = true }
            assert.is_true(Message.CanGroup(bubble("Guarda", 0, npc), bubble("Guarda", 5, npc)))
        end)
    end)

    describe("PlayerLink", function()
        it("jogador em canal leva o número do canal", function()
            local m = { sender = "Vin", lineID = 351, chatType = "CHANNEL", channelIndex = 1 }
            assert.are.equal("|Hplayer:Vin:351:CHANNEL:1|hVin|h", Message.PlayerLink(m, "Vin"))
        end)
        it("guilda sem alvo", function()
            local m = { sender = "A", lineID = 5, chatType = "GUILD" }
            assert.are.equal("|Hplayer:A:5:GUILD:|hX|h", Message.PlayerLink(m, "X"))
        end)
        it("Battle.net usa BNplayer", function()
            local m = { sender = "|Kq1|k", lineID = 9, chatType = "BN_WHISPER", bnSenderID = 42 }
            assert.are.equal("|HBNplayer:|Kq1|k:42:9:BN_WHISPER:|Kq1|k|hN|h", Message.PlayerLink(m, "N"))
        end)
        it("NPC e secreto não têm link", function()
            assert.is_nil(Message.PlayerLink({ sender = "Guarda", chatType = "MONSTER_SAY", isNPC = true }, "G"))
            assert.is_nil(Message.PlayerLink({ secret = true }, "G"))
        end)
    end)
    describe("KeepLinksWhole", function()
        local M
        before_each(function() M = WowEnv.load_pure().Message end)
        local NB = "\194\160"

        it("troca espaços do texto do link por espaço inseparável", function()
            local out = M.KeepLinksWhole("crafting |cffffd000|Henchant:1|h[Blacksmithing: Lionheart Helm]|h|r free")
            assert.are.equal("crafting |cffffd000|Henchant:1|h[Blacksmithing:" .. NB .. "Lionheart" .. NB .. "Helm]|h|r free", out)
        end)

        it("separa links colados para a linha poder quebrar entre eles", function()
            local out = M.KeepLinksWhole("|cffffd000|Ha:1|h[A]|h|r|cffffd000|Hb:2|h[B]|h|r")
            assert.are.equal("|cffffd000|Ha:1|h[A]|h|r |cffffd000|Hb:2|h[B]|h|r", out)
        end)

        it("não mexe em texto sem link nem nos dados do link", function()
            assert.are.equal("olá mundo", M.KeepLinksWhole("olá mundo"))
            local out = M.KeepLinksWhole("|Hplayer:Ana Maria|h[Ana]|h")
            assert.are.equal("|Hplayer:Ana Maria|h[Ana]|h", out)
        end)
    end)
    describe("SlashFor", function()
        local M
        before_each(function() M = WowEnv.load_pure().Message end)

        it("grupo e líder do grupo abrem /p; guilda /g; raide /ra", function()
            assert.are.equal("/p ", M.SlashFor({ chatType = "PARTY" }))
            assert.are.equal("/p ", M.SlashFor({ chatType = "PARTY_LEADER" }))
            assert.are.equal("/g ", M.SlashFor({ chatType = "GUILD" }))
            assert.are.equal("/ra ", M.SlashFor({ chatType = "RAID_LEADER" }))
        end)

        it("canal numerado abre pelo número", function()
            assert.are.equal("/1 ", M.SlashFor({ chatType = "CHANNEL", channelIndex = 1 }))
            assert.is_nil(M.SlashFor({ chatType = "CHANNEL" }))
        end)

        it("sussurro responde a quem falou ou a quem recebeu", function()
            assert.are.equal("/w Ana ", M.SlashFor({ chatType = "WHISPER", sender = "Ana" }))
            assert.are.equal("/w Bia ", M.SlashFor({ chatType = "WHISPER_INFORM", isOutgoing = true, sender = "Eu", target = "Bia" }))
        end)

        it("NPC, segredo e sistema não abrem nada", function()
            assert.is_nil(M.SlashFor({ chatType = "MONSTER_YELL", isNPC = true }))
            assert.is_nil(M.SlashFor({ chatType = "GUILD", secret = true }))
            assert.is_nil(M.SlashFor({ chatType = "SYSTEM" }))
            assert.is_nil(M.SlashFor(nil))
        end)
    end)
    describe("LinkSpans", function()
        local M
        before_each(function() M = WowEnv.load_pure().Message end)

        it("texto visível sem códigos e a posição de cada link", function()
            local plain, spans = M.LinkSpans("Olha: |cffa335ee|Hitem:19019|h[Trovão]|h|r e |cff71d5ff|Hspell:1|h[Bola]|h|r!")
            assert.are.equal("Olha: [Trovão] e [Bola]!", plain)
            assert.are.equal(2, #spans)
            assert.are.equal("[Trovão]", plain:sub(spans[1][1], spans[1][2]))
            assert.are.equal("[Bola]", plain:sub(spans[2][1], spans[2][2]))
        end)

        it("aceita cor por nome (|cnIQ4:)", function()
            local plain, spans = M.LinkSpans("|cnIQ4:|Hitem:1|h[Espada]|h|r")
            assert.are.equal("[Espada]", plain)
            assert.are.same({ { 1, 8 } }, spans)
        end)

        it("sem link, com ícone ou segredo: nada", function()
            assert.is_nil(M.LinkSpans("oi"))
            assert.is_nil(M.LinkSpans("|TInterface\\x:12|t |Hitem:1|h[A]|h"))
            assert.is_nil(M.LinkSpans(WowEnv.secret("x")))
        end)
    end)

    describe("WrapLines e SpanRects", function()
        local M
        -- each byte is 1 px wide
        local function w(s) return #s end
        before_each(function() M = WowEnv.load_pure().Message end)

        it("quebra nos espaços, como a FontString", function()
            assert.are.same({ { 1, 5 }, { 7, 11 } }, M.WrapLines("aa bb cc dd", 5, w))
        end)

        it("respeita quebra de linha e palavra maior que a linha dá nil", function()
            assert.are.same({ { 1, 2 }, { 4, 5 } }, M.WrapLines("ab\ncd", 10, w))
            assert.is_nil(M.WrapLines("abcdefgh", 5, w))
        end)

        it("vários links seguidos: cada um na sua linha e posição", function()
            local text = "LFW [Arma] [Escudo] [Peito]"
            local rects, count = M.SpanRects(text, { { 5, 10 }, { 12, 19 }, { 21, 27 } }, 12, w)
            assert.are.equal(3, count)
            assert.are.same({ { 4, 1, 6 }, { 0, 2, 8 }, { 0, 3, 7 } }, rects)
        end)
    end)

    describe("links da internet", function()
        local T = "addon:MessengerChat:url:"
        local M

        before_each(function() M = ns.Message end)

        it("vira link clicável, sem a pontuação do fim", function()
            local out = M.LinkifyURLs("veja https://exemplo.com/a?b=1. ok", T)
            assert.are.equal("veja " .. M.URL_COLOR .. "|H" .. T .. "https://exemplo.com/a?b=1|hhttps://exemplo.com/a?b=1|h|r. ok", out)
            assert.are.equal("https://exemplo.com/a?b=1", M.URLFromLink(T .. "https://exemplo.com/a?b=1", T))
            assert.is_nil(M.URLFromLink("item:123", T))
        end)

        it("aceita www. e vários links", function()
            local urls = M.FindURLs("www.site.com.br e http://a.b, fim")
            assert.are.equal(2, #urls)
            assert.are.equal("www.site.com.br", urls[1].url)
            assert.are.equal("http://a.b", urls[2].url)
            assert.are.equal(0, #M.FindURLs("www. sozinho"))
        end)

        it("não mexe em links do jogo, cores e texturas", function()
            local item = "|cffa335ee|Hitem:19019::::|h[https://nao.mexe]|h|r"
            local color = "|cff00ff00https://verde.com|r"
            local out = M.LinkifyURLs(item .. " " .. color, T)
            assert.is_truthy(string.find(out, item, 1, true))
            assert.is_truthy(string.find(out, "|cff00ff00" .. M.URL_COLOR .. "|H" .. T .. "https://verde.com|h", 1, true))
            assert.are.equal("sem link nenhum", M.LinkifyURLs("sem link nenhum", T))
            local tex = "|TInterface\\Icons\\x.png:12|t www.a.com"
            assert.is_truthy(string.find(M.LinkifyURLs(tex, T), "|TInterface\\Icons\\x.png:12|t ", 1, true))
        end)
    end)
end)
