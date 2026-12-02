describe("TabState", function()
    local ns, TabState

    before_each(function()
        ns = WowEnv.load_pure()
        TabState = ns.TabState
    end)

    describe("rolagem por aba", function()
        it("aba nunca visitada abre no fim", function()
            assert.are.equal(TabState.END, TabState.New():Enter("GUILDA", false))
        end)

        it("estando no fim, a próxima aba abre no fim", function()
            local st = TabState.New()
            st:Leave("GUILDA", false, 0.3)
            st:Leave("GERAL", true, 1)
            assert.are.equal(TabState.END, st:Enter("GUILDA", true))
        end)

        it("fora do fim, restaura a posição guardada da aba", function()
            local st = TabState.New()
            st:Leave("GUILDA", false, 0.3)
            assert.are.equal(0.3, st:Enter("GUILDA", false))
        end)

        it("sair no fim guarda END", function()
            local st = TabState.New()
            st:Leave("LOG", true, 0.5)
            assert.are.equal(TabState.END, st:Enter("LOG", false))
        end)
    end)

    describe("selo de não lidas", function()
        it("conta e destaca sussurros", function()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            store:Add({ tab = "SUSSURROS" })
            store:Add({ tab = "GUILDA" })
            local n, hl = TabState.Badge(store, "SUSSURROS")
            assert.are.equal(1, n); assert.is_true(hl)
            n, hl = TabState.Badge(store, "GUILDA")
            assert.are.equal(1, n); assert.is_false(hl)
        end)

        it("aba ativa e Geral não têm selo", function()
            local store = ns.MessageStore.New({ activeTab = "SUSSURROS" })
            store:Add({ tab = "SUSSURROS" })
            assert.are.equal(0, (TabState.Badge(store, "SUSSURROS")))
            assert.are.equal(0, (TabState.Badge(store, "GERAL")))
        end)

        it("trocar de aba zera a nova e passa a contar a antiga", function()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            store:Add({ tab = "LOG" })
            store:SetActiveTab("LOG")
            assert.are.equal(0, (TabState.Badge(store, "LOG")))
            store:SetActiveTab("GUILDA")
            store:Add({ tab = "LOG" })
            assert.are.equal(1, (TabState.Badge(store, "LOG")))
        end)
    end)

    describe("Overflow", function()
        local function join(t) return table.concat(t, ",") end

        it("tudo cabe: nenhuma aba vai para o menu", function()
            local bar, menu = TabState.Overflow({ 30, 30, 30 }, { 0, 0, 0 }, 200, 4, 2, 30, 1)
            assert.are.equal("1,2,3", join(bar))
            assert.are.equal(0, #menu)
        end)

        it("não cabe: as últimas vão para o menu, em ordem, reservando o botão", function()
            -- each tab = 38; 5 tabs = 198 > 150; budget = 150 - 30 - 2 = 118 -> 3 tabs (118)
            local bar, menu = TabState.Overflow({ 30, 30, 30, 30, 30 }, { 0, 0, 0, 0, 0 }, 150, 4, 2, 30, 1)
            assert.are.equal("1,2,3", join(bar))
            assert.are.equal("4,5", join(menu))
        end)

        it("aba ativa no menu fica na barra no lugar das últimas", function()
            local bar, menu = TabState.Overflow({ 30, 30, 30, 30, 30 }, { 0, 0, 0, 0, 0 }, 150, 4, 2, 30, 5)
            assert.are.equal("1,2,5", join(bar))
            assert.are.equal("3,4", join(menu))
        end)

        it("a Geral fica mesmo sem espaço; a contagem entra na largura", function()
            local bar, menu = TabState.Overflow({ 100, 30 }, { 0, 0 }, 60, 4, 2, 20, 1)
            assert.are.equal("1", join(bar))
            assert.are.equal("2", join(menu))
            bar = TabState.Overflow({ 30, 30, 30 }, { 0, 20, 0 }, 130, 4, 2, 30, 1)
            assert.are.equal("1,2", join(bar))
        end)
    end)

    describe("Fit", function()
        local function sum(t, extra)
            local s = extra or 0
            for _, v in ipairs(t) do s = s + v end
            return s
        end

        it("usa o espaçamento máximo quando cabe", function()
            local w, tw = TabState.Fit({ 20, 30 }, { 0, 0 }, 200, 8, 4, 2)
            assert.are.same({ 36, 46 }, w)
            assert.are.same({ 20, 30 }, tw)
        end)

        it("reduz o espaçamento antes de encurtar nomes", function()
            local w, tw = TabState.Fit({ 40, 40, 40 }, { 0, 0, 0 }, 140, 8, 2, 2)
            assert.is_true(sum(w, 4) <= 140)
            assert.are.same({ 40, 40, 40 }, tw)
        end)

        it("encurta primeiro os nomes mais longos e preserva os contadores", function()
            -- General, Party/Raid (with counter), Whispers, Log
            local texts = { 30, 80, 70, 20 }
            local badges = { 0, 18, 0, 0 }
            local w, tw = TabState.Fit(texts, badges, 220, 10, 4, 2, 16)
            assert.is_true(sum(w, 6) <= 220)
            assert.are.equal(30, tw[1])     -- short: untouched
            assert.are.equal(20, tw[4])
            assert.is_true(tw[2] < 80 and tw[3] < 70)
            assert.are.equal(tw[2], tw[3])  -- same cap for the long ones
            assert.are.equal(tw[2] + 18 + 8, w[2]) -- full counter
        end)

        it("respeita o mínimo do nome mesmo sem espaço", function()
            local _, tw = TabState.Fit({ 100, 100 }, { 0, 0 }, 30, 8, 4, 0, 12)
            assert.are.same({ 12, 12 }, tw)
        end)
    end)

    describe("abas visíveis e não lidas", function()
        local store
        before_each(function()
            store = ns.MessageStore.New({ activeTab = "GERAL" })
        end)

        it("filtro vazio fica oculto; Geral e a aba ativa sempre aparecem", function()
            assert.is_true(TabState.Visible(store, "GERAL"))
            assert.is_true(TabState.Visible(store, "COMBATE"))   -- not a filter
            assert.is_false(TabState.Visible(store, "GUILDA"))
            store:Add({ tab = "GUILDA" })
            assert.is_true(TabState.Visible(store, "GUILDA"))
            store:SetActiveTab("SUSSURROS")
            assert.is_true(TabState.Visible(store, "SUSSURROS"))
        end)

        it("não lidas só zeram ao abrir a aba", function()
            store:Add({ tab = "GUILDA" })
            store:Add({ tab = "GUILDA", isSelf = true })
            assert.are.equal(1, store:Unread("GUILDA"))
            store:SetActiveTab("GUILDA")
            assert.are.equal(0, store:Unread("GUILDA"))
        end)
    end)

    it("aba salva inválida volta para Geral", function()
        assert.are.equal("GERAL", TabState.Valid("NAO_EXISTE"))
        assert.are.equal("LOG", TabState.Valid("LOG"))
    end)
end)
