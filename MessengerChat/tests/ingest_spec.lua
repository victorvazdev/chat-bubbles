describe("Ingestão", function()
    local ns, Hook, KIND, cache
    local ctx = { playerGUID = "Player-1-ME", playerName = "Victor Vaz" }
    local F1, F3 = "ChatFrame1", "ChatFrame3"

    before_each(function()
        WowEnv.install_secret_stub()
        ns = WowEnv.load_pure()
        Hook, KIND = ns.AddMessageHook, ns.Config.KIND
        cache = ns.LineCache.New(64)
    end)
    after_each(WowEnv.remove_secret_stub)

    -- Simulates the hook call: (self already removed) text, r, g, b, id, access, type, event, eventArgs
    local function process(frame, primary, clock, text, event, eventArgs)
        return Hook.Process(cache, frame, primary, clock, 1000, ctx,
            text, 1, 1, 1, 1, 1, 1, event, eventArgs)
    end

    describe("deduplicação entre janelas", function()
        it("mesmo lineID em duas janelas vira uma mensagem só", function()
            local a = WowEnv.args({ text = "oi", sender = "A", lineID = 10 })
            assert.is_not_nil(process(F1, true, 0, "fmt", "CHAT_MSG_GUILD", a))
            assert.is_nil(process(F3, false, 0, "fmt", "CHAT_MSG_GUILD", a))
        end)

        it("a janela que chega primeiro vence, mesmo não sendo a principal", function()
            local a = WowEnv.args({ text = "loot", lineID = 11 })
            assert.is_not_nil(process(F3, false, 0, "Você recebe...", "CHAT_MSG_LOOT", a))
            assert.is_nil(process(F1, true, 0, "Você recebe...", "CHAT_MSG_LOOT", a))
        end)

        it("print sem lineID repetido em outra janela é descartado", function()
            assert.is_not_nil(process(F1, true, 5.0, "[Addon] oi"))
            assert.is_nil(process(F3, false, 5.1, "[Addon] oi"))
        end)

        it("print repetido na mesma janela é mantido", function()
            assert.is_not_nil(process(F1, true, 5.0, "[Addon] oi"))
            assert.is_not_nil(process(F1, true, 5.1, "[Addon] oi"))
        end)

        it("print igual em outra janela depois da janela de tempo é mantido", function()
            assert.is_not_nil(process(F1, true, 5.0, "[Addon] oi"))
            assert.is_not_nil(process(F3, false, 9.0, "[Addon] oi"))
        end)

        it("linha secreta sem lineID só vale na janela principal", function()
            assert.is_nil(process(F3, false, 0, WowEnv.secret("t")))
            local m = process(F1, true, 0, WowEnv.secret("t"))
            assert.is_true(m.secret)
        end)

        it("anel limita a memória de lineIDs", function()
            local small = ns.LineCache.New(4)
            for id = 1, 10 do assert.is_true(small:MarkSeen(id)) end
            local n = 0
            for _ in pairs(small.seen) do n = n + 1 end
            assert.are.equal(4, n)
            assert.is_false(small:MarkSeen(10))
            assert.is_true(small:MarkSeen(1)) -- already left the ring
        end)
    end)

    describe("argumentos filtrados (observador)", function()
        it("usa os argumentos que o observador guardou", function()
            local pre = WowEnv.args({ text = "filtro", sender = "A", lineID = 20 })
            local post = WowEnv.args({ text = "FILTRADO", sender = "A", lineID = 20 })
            cache:PutArgs(20, "CHAT_MSG_SAY", post)
            local m = process(F1, true, 0, "A diz: FILTRADO", "CHAT_MSG_SAY", pre)
            assert.are.equal("FILTRADO", m.text)
            assert.is_false(m.prefiltered)
            assert.is_nil(cache.pending[20]) -- taken out only once
        end)

        it("sem observador, cai para o eventArgs e marca prefiltered", function()
            local pre = WowEnv.args({ text = "filtro", sender = "A", lineID = 21 })
            local m = process(F1, true, 0, "fmt", "CHAT_MSG_SAY", pre)
            assert.are.equal("filtro", m.text)
            assert.is_true(m.prefiltered)
        end)

        it("argumentos de outro evento com o mesmo lineID são ignorados", function()
            cache:PutArgs(22, "CHAT_MSG_GUILD", WowEnv.args({ text = "errado", lineID = 22 }))
            local m = process(F1, true, 0, "fmt", "CHAT_MSG_SAY",
                WowEnv.args({ text = "certo", sender = "A", lineID = 22 }))
            assert.are.equal("certo", m.text)
        end)
    end)

    describe("classificação", function()
        it("evento de sistema vira linha simples em Log com texto formatado", function()
            local m = process(F1, true, 0, "Você ganhou 10 XP.", "CHAT_MSG_COMBAT_XP_GAIN",
                WowEnv.args({ text = "10 XP", lineID = 30 }))
            assert.are.equal(KIND.PLAIN, m.kind)
            assert.are.equal("LOG", m.tab)
            assert.are.equal("Você ganhou 10 XP.", m.text)
        end)

        it("print de addon vira linha simples em Log", function()
            local m = process(F1, true, 0, "[MeuAddon] Configurações carregadas.")
            assert.are.equal(KIND.PLAIN, m.kind)
            assert.are.equal("LOG", m.tab)
        end)

        it("emote de jogador", function()
            local m = process(F1, true, 0, "fmt", "CHAT_MSG_TEXT_EMOTE",
                WowEnv.args({ text = "Brokkar dança com você.", sender = "Brokkar", lineID = 31 }))
            assert.are.equal(KIND.EMOTE, m.kind)
            assert.are.equal("LOCAL", m.tab)
        end)

        it("evento estruturado sem nenhum argumento vira linha simples", function()
            local m = process(F1, true, 0, "texto", "CHAT_MSG_SAY", nil)
            assert.are.equal(KIND.PLAIN, m.kind)
        end)

        it("texto secreto em evento estruturado segue o caminho secreto", function()
            local a = WowEnv.args({ sender = "Kael", lineID = 40 })
            a[1] = WowEnv.secret("t")
            local raw = WowEnv.secret("fmt")
            local m = process(F1, true, 0, raw, "CHAT_MSG_PARTY", a)
            assert.are.equal(KIND.SECRET, m.kind)
            assert.are.equal(raw, m.raw)
        end)

        it("nome de evento secreto é tratado como ausente", function()
            local m = process(F1, true, 0, "linha", WowEnv.secret("ev"), nil)
            assert.are.equal(KIND.PLAIN, m.kind)
            assert.is_nil(m.event)
        end)

        it("eventArgs secreto não quebra", function()
            local m = process(F1, true, 0, "linha", "CHAT_MSG_SAY", WowEnv.secret("args"))
            assert.are.equal(KIND.PLAIN, m.kind)
        end)
    end)

    describe("filtro observador", function()
        local filters, Events

        before_each(function()
            filters = {}
            _G.ChatFrameUtil = {
                AddMessageEventFilter = function(ev, fn)
                    filters[ev] = filters[ev] or {}
                    table.insert(filters[ev], fn)
                end,
                RemoveMessageEventFilter = function(ev, fn)
                    for i, f in ipairs(filters[ev] or {}) do
                        if f == fn then table.remove(filters[ev], i) break end
                    end
                end,
                GetMessageEventFilters = function(ev) return filters[ev] end,
            }
            _G.hooksecurefunc = function(tbl, name, hook)
                local orig = tbl[name]
                tbl[name] = function(...) orig(...); hook(...) end
            end
            Events = ns.IngestEvents
            Events.Install(cache)
        end)

        after_each(function()
            _G.ChatFrameUtil, _G.hooksecurefunc = nil, nil
        end)

        it("registra em todos os eventos estruturados", function()
            for ev in pairs(ns.Config.EVENT_KIND) do
                assert.are.equal(Events.observer, filters[ev][#filters[ev]])
            end
            assert.is_nil(filters.CHAT_MSG_SYSTEM)
        end)

        it("volta para o fim quando outro addon adiciona filtro depois", function()
            local other = function() end
            _G.ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_SAY", other)
            local list = filters.CHAT_MSG_SAY
            assert.are.equal(Events.observer, list[#list])
            assert.are.equal(other, list[#list - 1])
            assert.are.equal(2, #list)
        end)

        it("guarda os argumentos e não altera a mensagem", function()
            local a = WowEnv.args({ text = "oi", sender = "A", lineID = 50 })
            local discard, newArg = Events.observer(nil, "CHAT_MSG_SAY", unpack(a, 1, a.n))
            assert.is_false(discard)
            assert.is_nil(newArg)
            local stored = cache:TakeArgs(50, "CHAT_MSG_SAY")
            assert.are.equal("oi", stored[1])
            assert.are.equal(18, stored.n)
        end)

        it("argumentos secretos são guardados sem erro", function()
            local a = WowEnv.args({ lineID = 51 })
            a[1] = WowEnv.secret("t")
            assert.has_no.errors(function()
                Events.observer(nil, "CHAT_MSG_SAY", unpack(a, 1, a.n))
            end)
            assert.is_not_nil(cache:TakeArgs(51, "CHAT_MSG_SAY"))
        end)

        it("lineID secreto: não guarda e não lança erro", function()
            local a = WowEnv.args({ text = "x" })
            a[11] = WowEnv.secret("id")
            assert.has_no.errors(function()
                Events.observer(nil, "CHAT_MSG_SAY", unpack(a, 1, a.n))
            end)
        end)
    end)
end)
