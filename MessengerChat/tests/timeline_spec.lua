describe("Timeline", function()
    local ns, Timeline, KIND
    -- 2026-11-27 12:00 (local time of the test machine, does not matter: we only
    -- compare relative days)
    local base = os.time({ year = 2026, month = 11, day = 27, hour = 12 })

    before_each(function()
        ns = WowEnv.load_pure()
        Timeline, KIND = ns.Timeline, ns.Config.KIND
    end)

    local function bubble(sender, t, extra)
        local m = { kind = KIND.BUBBLE, event = "CHAT_MSG_GUILD", tab = "GUILDA",
            sender = sender, time = t, isSelf = false }
        for k, v in pairs(extra or {}) do m[k] = v end
        return m
    end

    it("primeiro item do dia ganha separador de data", function()
        local st = Timeline.New("GERAL")
        local out = Timeline.Append(st, bubble("A", base))
        assert.are.equal(2, #out)
        assert.are.equal("DATE", out[1].kind)
        assert.are.equal(KIND.BUBBLE, out[2].kind)
        assert.is_false(out[2].continued)
    end)

    it("cada item sabe o tipo do item acima (espaçamento)", function()
        local st = Timeline.New("GERAL")
        local first = Timeline.Append(st, bubble("A", base))
        assert.are.equal("DATE", first[2].prevKind)
        local plain = Timeline.Append(st, { kind = KIND.PLAIN, tab = "LOG", time = base + 5 })
        assert.are.equal(KIND.BUBBLE, plain[1].prevKind)
        local again = Timeline.Append(st, { kind = KIND.PLAIN, tab = "LOG", time = base + 6 })
        assert.are.equal(KIND.PLAIN, again[1].prevKind)
    end)

    it("agrupa mensagens seguidas do mesmo remetente", function()
        local st = Timeline.New("GERAL")
        Timeline.Append(st, bubble("A", base))
        local out = Timeline.Append(st, bubble("A", base + 30))
        assert.are.equal(1, #out)
        assert.is_true(out[1].continued)
    end)

    it("outro remetente no meio quebra o grupo", function()
        local st = Timeline.New("GERAL")
        Timeline.Append(st, bubble("A", base))
        Timeline.Append(st, bubble("B", base + 10))
        assert.is_false(Timeline.Append(st, bubble("A", base + 20))[1].continued)
    end)

    it("virada do dia: separador novo e grupo quebrado", function()
        local st = Timeline.New("GERAL")
        Timeline.Append(st, bubble("A", base + 11 * 3600 + 59 * 60)) -- 23:59
        local out = Timeline.Append(st, bubble("A", base + 12 * 3600 + 30)) -- 00:00:30
        assert.are.equal(2, #out)
        assert.are.equal("DATE", out[1].kind)
        assert.is_false(out[2].continued)
    end)

    it("filtra pela aba", function()
        local st = Timeline.New("GUILDA")
        assert.are.equal(0, #Timeline.Append(st, bubble("A", base, { tab = "LOCAL" })))
        assert.are.equal(2, #Timeline.Append(st, bubble("A", base)))
    end)

    it("o agrupamento numa aba ignora mensagens de outras abas", function()
        local s = ns.MessageStore.New()
        s:Add(bubble("A", base))
        s:Add(bubble("X", base + 5, { tab = "LOCAL", event = "CHAT_MSG_SAY" }))
        s:Add(bubble("A", base + 10))
        local geral = Timeline.Build(s, "GERAL")
        assert.is_false(geral[4].continued)          -- in General, X sat in the middle
        local guilda = Timeline.Build(s, "GUILDA")
        assert.are.equal(3, #guilda)
        assert.is_true(guilda[3].continued)          -- in the Guild tab, they stick together
    end)

    it("mensagem secreta nunca agrupa", function()
        local st = Timeline.New("GERAL")
        Timeline.Append(st, bubble("A", base))
        local out = Timeline.Append(st, { kind = KIND.SECRET, secret = true, tab = "GUILDA", time = base + 1 })
        assert.is_false(out[1].continued)
    end)

    it("rótulos de dia", function()
        local labels = { today = "Hoje", yesterday = "Ontem", fmt = "%d/%m/%Y" }
        assert.are.equal("Hoje", Timeline.DayLabel(base, base, labels))
        assert.are.equal("Ontem", Timeline.DayLabel(base - 86400, base, labels))
        assert.are.equal("25/11/2026", Timeline.DayLabel(base - 2 * 86400, base, labels))
    end)
    describe("filtros exclusivos", function()
        local function storeWithTrade()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            store:AddView("CH:Comércio", function(m) return m.channelName == "Comércio" end)
            store:Add(bubble("A", base, { event = "CHAT_MSG_CHANNEL", tab = "CANAIS", channelName = "Comércio" }))
            store:Add(bubble("B", base + 1))
            return store
        end

        local function senders(items)
            local out = {}
            for _, it in ipairs(items) do if it.msg then out[#out + 1] = it.msg.sender end end
            return table.concat(out, ",")
        end

        it("desligado: a Geral mostra tudo", function()
            local items = Timeline.Build(storeWithTrade(), "GERAL", { exclusiveFilters = false })
            assert.are.equal("A,B", senders(items))
        end)

        it("ligado: a mensagem do filtro sai da Geral e fica na aba do filtro", function()
            local store = storeWithTrade()
            assert.are.equal("B", senders(Timeline.Build(store, "GERAL", { exclusiveFilters = true })))
            assert.are.equal("A", senders(Timeline.Build(store, "CH:Comércio", { exclusiveFilters = true })))
        end)

        it("filtro removido: a mensagem volta para a Geral", function()
            local store = storeWithTrade()
            store:RemoveView("CH:Comércio")
            assert.are.equal("A,B", senders(Timeline.Build(store, "GERAL", { exclusiveFilters = true })))
        end)

        it("mensagem nova de um filtro não entra na Geral", function()
            local store = storeWithTrade()
            local _, st = Timeline.Build(store, "GERAL", { exclusiveFilters = true })
            local msg = bubble("C", base + 2, { event = "CHAT_MSG_CHANNEL", tab = "CANAIS", channelName = "Comércio" })
            store:Add(msg)
            assert.are.equal(0, #Timeline.Append(st, msg))
        end)

        it("abas fixas ligadas: as mensagens delas saem da Geral", function()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            store:Add(bubble("A", base, { event = "CHAT_MSG_CHANNEL", tab = "CANAIS", channelName = "Comércio" }))
            store:Add(bubble("B", base + 1, { event = "CHAT_MSG_SAY", tab = "LOCAL" }))
            store:Add(bubble("G", base + 2, { event = "CHAT_MSG_GUILD", tab = "GUILDA" }))
            local db = { exclusiveTabs = true, tabsEnabled = { GUILDA = true, COMBATE = true } }
            local fixed = ns.TabState.ExclusiveTabs(db)
            assert.is_nil(fixed.COMBATE)
            assert.are.equal("A,B", senders(Timeline.Build(store, "GERAL", { exclusiveTabs = fixed })))
            assert.are.equal("G", senders(Timeline.Build(store, "GUILDA", { exclusiveTabs = fixed })))
            local _, st = Timeline.Build(store, "GERAL", { exclusiveTabs = fixed })
            local msg = store:Add(bubble("H", base + 3, { event = "CHAT_MSG_GUILD", tab = "GUILDA" }))
            assert.are.equal(0, #Timeline.Append(st, msg))
            -- opção desligada ou aba desligada: tudo na Geral
            db.exclusiveTabs = false
            assert.is_nil(next(ns.TabState.ExclusiveTabs(db)))
            db.exclusiveTabs, db.tabsEnabled.GUILDA = true, false
            assert.are.equal("A,B,G,H", senders(Timeline.Build(store, "GERAL",
                { exclusiveTabs = ns.TabState.ExclusiveTabs(db) })))
            assert.is_true(ns.Config.defaults.exclusiveTabs)
        end)

        it("filtro personalizado (vários canais) também tira as mensagens da Geral", function()
            local TabState = ns.TabState
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            local spec = TabState.MultiSpec("MF:1", "Social", { "GUILD" }, { "Comércio" })
            store:AddView(spec.key, TabState.Predicate(spec))
            store:Add(bubble("A", base, { chatType = "CHANNEL", event = "CHAT_MSG_CHANNEL", tab = "CANAIS",
                channelName = "Comércio - Cidade" }))
            store:Add(bubble("B", base + 1, { chatType = "SAY", event = "CHAT_MSG_SAY", tab = "LOCAL" }))
            store:Add(bubble("G", base + 2, { chatType = "GUILD" }))
            assert.are.equal("B", senders(Timeline.Build(store, "GERAL", { exclusiveFilters = true })))
            assert.are.equal("A,G", senders(Timeline.Build(store, "MF:1", { exclusiveFilters = true })))
            assert.are.equal("A,B,G", senders(Timeline.Build(store, "GERAL", { exclusiveFilters = false })))
        end)
    end)
    it("não repete a mensagem já incluída ao reconstruir a lista", function()
        local store = ns.MessageStore.New({ activeTab = "GERAL" })
        local msg = store:Add(bubble("A", base))
        local _, st = Timeline.Build(store, "GERAL")
        assert.are.equal(0, #Timeline.Append(st, msg))
        local nextMsg = store:Add(bubble("B", base + 1))
        assert.are.equal(1, #Timeline.Append(st, nextMsg))
    end)
end)
