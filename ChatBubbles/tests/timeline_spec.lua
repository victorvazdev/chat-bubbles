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
end)
