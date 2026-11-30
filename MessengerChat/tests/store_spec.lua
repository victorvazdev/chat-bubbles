describe("MessageStore", function()
    local ns, Store

    before_each(function()
        ns = WowEnv.load_pure()
        Store = ns.MessageStore
    end)

    local function msg(tab, extra)
        local m = { tab = tab, text = "x" }
        for k, v in pairs(extra or {}) do m[k] = v end
        return m
    end

    it("Geral tem tudo, cada aba só o dela", function()
        local s = Store.New()
        s:Add(msg("GUILDA")); s:Add(msg("LOCAL")); s:Add(msg("GUILDA")); s:Add(msg(nil))
        assert.are.equal(4, s:Count("GERAL"))
        assert.are.equal(2, s:Count("GUILDA"))
        assert.are.equal(1, s:Count("LOCAL"))
        assert.are.equal(0, s:Count("CANAIS"))
        assert.are.equal(3, s:Get("GUILDA", 2).id)
    end)

    describe("limite de histórico", function()
        it("remove as mais antigas e mantém os índices coerentes", function()
            local trimmed = 0
            local s = Store.New({ limit = 3, onTrim = function(n) trimmed = trimmed + n end })
            s:Add(msg("GUILDA")) -- 1
            s:Add(msg("LOCAL"))  -- 2
            s:Add(msg("GUILDA")) -- 3
            s:Add(msg("LOCAL"))  -- 4
            s:Add(msg("LOG"))    -- 5
            assert.are.equal(3, s:Count("GERAL"))
            assert.are.equal(3, s:Get("GERAL", 1).id)
            assert.are.equal(1, s:Count("GUILDA"))
            assert.are.equal(3, s:Get("GUILDA", 1).id)
            assert.are.equal(1, s:Count("LOCAL"))
            assert.are.equal(4, s:Last("LOCAL").id)
            assert.are.equal(2, trimmed)
            assert.is_nil(s.items[1])
        end)

        it("aguenta muitas mensagens", function()
            local s = Store.New({ limit = 2000 })
            for i = 1, 10000 do s:Add(msg(i % 2 == 0 and "GUILDA" or "LOG")) end
            assert.are.equal(2000, s:Count("GERAL"))
            assert.are.equal(1000, s:Count("GUILDA"))
            assert.are.equal(8001, s:Get("GERAL", 1).id)
            local n = 0
            for _ in pairs(s.items) do n = n + 1 end
            assert.are.equal(2000, n)
        end)

        it("SetLimit menor corta na hora", function()
            local s = Store.New({ limit = 10 })
            for _ = 1, 10 do s:Add(msg("LOG")) end
            s:SetLimit(4)
            assert.are.equal(4, s:Count("LOG"))
        end)
    end)

    describe("não lidas", function()
        it("conta fora da aba ativa, nunca em Geral", function()
            local s = Store.New({ activeTab = "GERAL" })
            s:Add(msg("SUSSURROS")); s:Add(msg("SUSSURROS")); s:Add(msg("GUILDA"))
            assert.are.equal(2, s:Unread("SUSSURROS"))
            assert.are.equal(1, s:Unread("GUILDA"))
            assert.are.equal(0, s:Unread("GERAL"))
        end)

        it("aba ativa não acumula e zera ao abrir", function()
            local s = Store.New({ activeTab = "GUILDA" })
            s:Add(msg("GUILDA")); s:Add(msg("LOG"))
            assert.are.equal(0, s:Unread("GUILDA"))
            s:SetActiveTab("LOG")
            assert.are.equal(0, s:Unread("LOG"))
            s:Add(msg("GUILDA"))
            assert.are.equal(1, s:Unread("GUILDA"))
        end)

        it("minhas mensagens não contam", function()
            local s = Store.New()
            s:Add(msg("SUSSURROS", { isSelf = true }))
            assert.are.equal(0, s:Unread("SUSSURROS"))
        end)

        it("não passa do que restou depois do corte", function()
            local s = Store.New({ limit = 2 })
            for _ = 1, 5 do s:Add(msg("LOG")) end
            assert.are.equal(2, s:Unread("LOG"))
        end)
    end)

    it("Iterate percorre em ordem", function()
        local s = Store.New()
        s:Add(msg("LOG")); s:Add(msg("GUILDA")); s:Add(msg("LOG"))
        local ids = {}
        for _, m in s:Iterate("LOG") do ids[#ids + 1] = m.id end
        assert.are.same({ 1, 3 }, ids)
    end)

    it("onAdd recebe a mensagem com id", function()
        local got
        local s = Store.New({ onAdd = function(m) got = m end })
        s:Add(msg("LOG"))
        assert.are.equal(1, got.id)
    end)
end)

describe("MessageStore com folga", function()
    it("só corta ao passar de limit + slack, e volta ao limite", function()
        local ns = WowEnv.load_pure()
        local trims = {}
        local s = ns.MessageStore.New({ limit = 10, trimSlack = 5, onTrim = function(n) trims[#trims + 1] = n end })
        for _ = 1, 15 do s:Add({ tab = "LOG" }) end
        assert.are.equal(15, s:Count("GERAL"))
        s:Add({ tab = "LOG" })
        assert.are.equal(10, s:Count("GERAL"))
        assert.are.same({ 6 }, trims)
    end)
end)
