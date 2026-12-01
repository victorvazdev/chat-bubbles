describe("Valores secretos: recuperação e caminho completo", function()
    local ns, KIND
    local ctx = { playerGUID = "Player-1-ME", playerName = "Victor Vaz" }

    before_each(function()
        WowEnv.install_secret_stub()
        ns = WowEnv.load_pure()
        KIND = ns.Config.KIND
    end)
    after_each(WowEnv.remove_secret_stub)

    local function secretMsg(event, lineID)
        local a = WowEnv.args({ lineID = lineID })
        a[1] = WowEnv.secret("texto")
        a[2] = WowEnv.secret("nome")
        return ns.Message.FromEvent(event, a, WowEnv.secret("fmt"), 1, 1, 1, 100, ctx)
    end

    -- Fake C_ChatInfo API: lines[lineID] = { text, sender, guid }
    local function api(lines)
        return {
            GetChatLineText = function(id) return lines[id] and lines[id][1] end,
            GetChatLineSenderName = function(id) return lines[id] and lines[id][2] end,
            GetChatLineSenderGUID = function(id) return lines[id] and lines[id][3] end,
        }
    end

    describe("Message.Upgrade", function()
        it("vira balão normal com os valores legíveis", function()
            local m = secretMsg("CHAT_MSG_PARTY", 7)
            assert.is_true(ns.Message.Upgrade(m, "foco no add", "Kael", "Player-1-K", ctx))
            assert.is_false(m.secret)
            assert.are.equal(KIND.BUBBLE, m.kind)
            assert.are.equal("Kael", m.sender)
            assert.are.equal("foco no add", m.text)
            assert.is_true(m.recovered)
            assert.is_false(m.isSelf)
        end)

        it("reconhece a minha mensagem recuperada", function()
            local m = secretMsg("CHAT_MSG_PARTY", 8)
            ns.Message.Upgrade(m, "oi", "Victor Vaz", "Player-1-ME", ctx)
            assert.is_true(m.isSelf)
        end)

        it("não atualiza enquanto ainda for secreto", function()
            local m = secretMsg("CHAT_MSG_PARTY", 9)
            assert.is_false(ns.Message.Upgrade(m, WowEnv.secret("t"), "Kael", nil, ctx))
            assert.is_true(m.secret)
        end)

        it("estruturada precisa do remetente", function()
            local m = secretMsg("CHAT_MSG_PARTY", 10)
            assert.is_false(ns.Message.Upgrade(m, "oi", nil, nil, ctx))
        end)

        it("linha simples só precisa do texto", function()
            local m = ns.Message.FromPlain(WowEnv.secret("sys"), 1, 1, 0, "CHAT_MSG_SYSTEM", 0, 11)
            assert.is_true(ns.Message.Upgrade(m, "Fulano se conectou.", nil, nil, ctx))
            assert.are.equal(KIND.PLAIN, m.kind)
            assert.are.equal("Fulano se conectou.", m.text)
        end)

        it("emote de chefe recuperado troca o %s", function()
            local m = secretMsg("CHAT_MSG_RAID_BOSS_EMOTE", 12)
            ns.Message.Upgrade(m, "%s respira fundo...", "Onyxia", nil, ctx)
            assert.are.equal(KIND.BOSS, m.kind)
            assert.are.equal("Onyxia respira fundo...", m.text)
        end)
    end)

    describe("Recovery", function()
        it("só acompanha mensagens secretas com lineID", function()
            local r = ns.Recovery.New(api({}), ctx)
            assert.is_true(r:Track(secretMsg("CHAT_MSG_PARTY", 1)))
            assert.is_false(r:Track(secretMsg("CHAT_MSG_PARTY", nil)))
            assert.is_false(r:Track({ secret = false, lineID = 3 }))
        end)

        it("não tenta em combate; recupera depois", function()
            local lines = {}
            local r = ns.Recovery.New(api(lines), ctx)
            local m = secretMsg("CHAT_MSG_PARTY", 5)
            r:Track(m)
            lines[5] = { "foco", "Kael", nil }
            assert.are.equal(0, r:Tick(true))
            assert.is_true(m.secret)
            assert.are.equal(1, r:Tick(false))
            assert.is_false(m.secret)
            assert.are.equal(0, r:Pending())
        end)

        it("enquanto a API devolve secreto, a tentativa não conta", function()
            local lines = { [5] = { WowEnv.secret("t"), WowEnv.secret("n") } }
            local r = ns.Recovery.New(api(lines), ctx)
            r:Track(secretMsg("CHAT_MSG_PARTY", 5))
            for _ = 1, ns.Recovery.MAX_TRIES + 5 do r:Tick(false) end
            assert.are.equal(1, r:Pending())
        end)

        it("linha esquecida pelo jogo sai da fila depois de MAX_TRIES", function()
            local r = ns.Recovery.New(api({}), ctx)
            r:Track(secretMsg("CHAT_MSG_PARTY", 6))
            for _ = 1, ns.Recovery.MAX_TRIES do r:Tick(false) end
            assert.are.equal(0, r:Pending())
        end)

        it("fila limitada", function()
            local r = ns.Recovery.New(api({}), ctx)
            for i = 1, ns.Recovery.CAP + 10 do r:Track(secretMsg("CHAT_MSG_PARTY", i)) end
            assert.are.equal(ns.Recovery.CAP, r:Pending())
        end)

        it("sussurro recuperado entra no filtro da conversa, na ordem", function()
            local TabState = ns.TabState
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            local spec = { key = "WH:kael", chatType = "WHISPER", person = "kael" }
            store:AddView(spec.key, TabState.Predicate(spec))
            local before = WowEnv.args({ text = "oi", sender = "Kael", lineID = 1 })
            store:Add(ns.Message.FromEvent("CHAT_MSG_WHISPER", before, "oi", 1, 1, 1, 90, ctx))
            local sent = store:Add(secretMsg("CHAT_MSG_WHISPER_INFORM", 2))
            local got = store:Add(secretMsg("CHAT_MSG_WHISPER", 3))
            local after = WowEnv.args({ text = "e aí", sender = "Kael", lineID = 4 })
            store:Add(ns.Message.FromEvent("CHAT_MSG_WHISPER", after, "e aí", 1, 1, 1, 110, ctx))
            assert.are.equal(2, store:Count(spec.key))

            local lines = { [2] = { "vou", "Kael", nil }, [3] = { "beleza", "Kael", "Player-1-K" } }
            local r = ns.Recovery.New(api(lines), ctx)
            r:Track(sent); r:Track(got)
            local n, list = r:Tick(false)
            assert.are.equal(2, n)
            for _, m in ipairs(list) do store:Reindex(m) end
            assert.are.equal(4, store:Count(spec.key))
            assert.are.equal("vou", store:Get(spec.key, 2).text)
            assert.are.equal("beleza", store:Get(spec.key, 3).text)
            -- de novo não duplica
            assert.are.equal(0, store:Reindex(got))
            assert.are.equal(4, store:Count(spec.key))
        end)

        it("sussurro Battle.net recuperado guarda o amigo (ID legível ou pelo nome)", function()
            local a = WowEnv.args({ lineID = 8, bnSenderID = 42 })
            a[1] = WowEnv.secret("t"); a[2] = WowEnv.secret("n")
            local m = ns.Message.FromEvent("CHAT_MSG_BN_WHISPER", a, WowEnv.secret("f"), 1, 1, 1, 100, ctx)
            assert.are.equal(42, m.bnSenderID)

            local b = WowEnv.args({ lineID = 9 })
            b[1] = WowEnv.secret("t"); b[2] = WowEnv.secret("n")
            local m2 = ns.Message.FromEvent("CHAT_MSG_BN_WHISPER_INFORM", b, WowEnv.secret("f"), 1, 1, 1, 100, ctx)
            assert.is_nil(m2.bnSenderID)
            local bctx = { playerName = "Victor Vaz", bnIDFor = function(name)
                return name == "|Kq7|k" and 7 or nil
            end }
            assert.is_true(ns.Message.Upgrade(m2, "oi", "|Kq7|k", nil, bctx))
            assert.are.equal(7, m2.bnSenderID)
            assert.is_true(m2.isSelf)

            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            local spec = { key = "BN:ana#1", chatType = "BN_WHISPER", person = "ana#1" }
            store:AddView(spec.key, ns.TabState.Predicate(spec, function(id)
                return id == 7 and "Ana#1" or nil
            end))
            store:Add(m2)
            assert.are.equal(1, store:Count(spec.key))
        end)

        it("erro na API não derruba", function()
            local r = ns.Recovery.New({ GetChatLineText = function() error("x") end }, ctx)
            r:Track(secretMsg("CHAT_MSG_PARTY", 1))
            assert.has_no.errors(function() r:Tick(false) end)
        end)
    end)

    describe("motivos de /mc debug", function()
        it("explica descartes e origem dos argumentos", function()
            local cache = ns.LineCache.New(16)
            local P = ns.AddMessageHook.Process
            local a = WowEnv.args({ text = "oi", sender = "A", lineID = 1 })
            local m, why = P(cache, "F1", true, 0, 0, ctx, "fmt", 1, 1, 1, 1, 1, 1, "CHAT_MSG_SAY", a)
            assert.is_not_nil(m); assert.are.equal("args sem filtro", why)
            local m2, why2, ev, id = P(cache, "F3", false, 0, 0, ctx, "fmt", 1, 1, 1, 1, 1, 1, "CHAT_MSG_SAY", a)
            assert.is_nil(m2); assert.are.equal("lineID repetido", why2)
            assert.are.equal("CHAT_MSG_SAY", ev); assert.are.equal(1, id)
        end)
    end)

    describe("/mc test", function()
        it("tem todos os tipos, inclusive secreto simulado", function()
            local list = ns.TestMessages.Build(100000, ctx)
            local kinds, tabs = {}, {}
            for _, m in ipairs(list) do
                kinds[m.kind] = true
                tabs[m.tab or "GERAL"] = true
                assert.is_true(m.test)
            end
            for _, k in ipairs({ "BUBBLE", "EMOTE", "BOSS", "PLAIN", "SECRET" }) do
                assert.is_true(kinds[k], "faltou " .. k)
            end
            for _, t in ipairs({ "LOCAL", "GUILDA", "GRUPO", "SUSSURROS", "CANAIS", "LOG" }) do
                assert.is_true(tabs[t], "faltou aba " .. t)
            end
        end)

        it("mensagens minhas e agrupamento aparecem", function()
            local list = ns.TestMessages.Build(100000, ctx)
            local self_, outgoing = false, false
            for _, m in ipairs(list) do
                if m.isSelf and m.event == "CHAT_MSG_GUILD" then self_ = true end
                if m.isSelf and m.target == "Sylvenna Moonbrook" then outgoing = true end
            end
            assert.is_true(self_); assert.is_true(outgoing)
            local store = ns.MessageStore.New()
            for _, m in ipairs(list) do store:Add(m) end
            local items = ns.Timeline.Build(store, "GUILDA")
            local grouped = false
            for _, it in ipairs(items) do if it.continued then grouped = true end end
            assert.is_true(grouped)
        end)

        it("conversas Battle.net caem nos filtros pela BattleTag, sem anúncio de legado", function()
            local list = ns.TestMessages.Build(100000, ctx)
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            local keys = {}
            for i, f in ipairs(ns.TestMessages.FRIENDS) do
                local spec = ns.TabState.FilterFor({ chatType = "BN_WHISPER", bnTag = f.tag })
                keys[i] = spec.key
                store:AddView(spec.key, ns.TabState.Predicate(spec))
            end
            for _, m in ipairs(list) do
                assert.are_not.equal("CHAT_MSG_GUILD_ACHIEVEMENT", m.event)
                store:Add(m)
            end
            assert.are.equal(8, store:Count(keys[1]))
            assert.are.equal(1, store:Count(keys[2]))
            assert.are.equal(1, store:Unread(keys[2]))
            local sent = store:Get(keys[1], 4)
            assert.is_true(sent.isSelf)
            assert.are.equal("Aurora", sent.target)
            assert.is_true(#sent.text > 80)
        end)

        it("horários terminam antes de agora", function()
            for _, m in ipairs(ns.TestMessages.Build(100000, ctx)) do
                assert.is_true(m.time <= 100000)
            end
        end)
    end)
end)
