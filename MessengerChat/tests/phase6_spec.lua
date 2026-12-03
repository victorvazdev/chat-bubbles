describe("Fase 6", function()
    local ns, Config

    before_each(function()
        ns = WowEnv.load_pure()
        Config = ns.Config
    end)

    describe("opções", function()
        it("limita, arredonda ao passo e corrige o tipo", function()
            local font = Config.Option("fontSize")
            assert.are.equal(11, Config.Clamp(font, 3))
            assert.are.equal(20, Config.Clamp(font, 99))
            assert.are.equal(14, Config.Clamp(font, 13.6))
            assert.are.equal(11, Config.Clamp(font, "lixo"))
            local alpha = Config.Option("bgAlpha")
            assert.are.equal(0.91, Config.Clamp(alpha, 0.913))
            assert.is_true(Config.Clamp(Config.Option("fadeWhenIdle"), true))
            assert.is_false(Config.Clamp(Config.Option("fadeWhenIdle"), "sim"))
        end)

        it("Get/Set seguem o caminho no db", function()
            local db = Config.ApplyDefaults({}, Config.defaults)
            local opt = Config.Option("bubbleWidth")
            assert.are.equal(0.78, Config.GetOption(db, opt))
            Config.SetOption(db, opt, 0.85)
            assert.are.equal(0.86, db.appearance.bubbleWidth) -- step 0.02 starting at 0.6
        end)

        it("Sanitize corrige SavedVariables fora dos limites", function()
            local db = Config.ApplyDefaults({ historyLimit = 999999, appearance = { fontSize = 2 } }, Config.defaults)
            Config.Sanitize(db)
            assert.are.equal(5000, db.historyLimit)
            assert.are.equal(11, db.appearance.fontSize)
        end)

        it("Migrate leva o padrão antigo para o visual novo, sem mexer em escolhas", function()
            local old = Config.ApplyDefaults({ appearance = { fontSize = 13, bgAlpha = 0.9 } }, Config.defaults)
            Config.Migrate(old)
            assert.are.equal(15, old.appearance.fontSize)
            assert.are.equal(0.25, old.appearance.bgAlpha)
            assert.are.equal(14, old.styleVersion)

            local v2 = { styleVersion = 2, appearance = { fontSize = 15, bgAlpha = 0.92 } }
            Config.Migrate(v2)
            assert.are.equal(0.25, v2.appearance.bgAlpha)

            local chosen = Config.ApplyDefaults({ appearance = { fontSize = 12 } }, Config.defaults)
            Config.Migrate(chosen)
            assert.are.equal(12, chosen.appearance.fontSize)

            local again = { styleVersion = 13, appearance = { fontSize = 13, bgAlpha = 0.9 } }
            Config.Migrate(again)
            assert.are.equal(13, again.appearance.fontSize)
        end)

        it("Migrate remove a opção antiga de fonte moderna (Lato sempre)", function()
            local db = { styleVersion = 10, appearance = { fontSize = 15, modernFont = false } }
            Config.Migrate(db)
            assert.is_nil(db.appearance.modernFont)
            assert.are.equal(14, db.styleVersion)
            assert.is_nil(Config.Option("modernFont"))
        end)

        it("Migrate troca a chave do tema padrão antigo pela nova", function()
            local db = { styleVersion = 12, theme = "CHAT" .. "BUBBLES" }
            Config.Migrate(db)
            assert.are.equal("MESSENGERCHAT", db.theme)
            local other = { styleVersion = 12, theme = "MINIMAL" }
            Config.Migrate(other)
            assert.are.equal("MINIMAL", other.theme)
        end)

        it("Migrate liga os filtros exclusivos (antigo padrão) e junta na opção única", function()
            assert.is_true(Config.defaults.exclusiveTabs)
            assert.is_nil(Config.defaults.exclusiveFilters)
            local db = { styleVersion = 11, exclusiveFilters = false, exclusiveTabs = true }
            Config.Migrate(db)
            assert.is_true(db.exclusiveTabs)
            assert.is_nil(db.exclusiveFilters)
        end)

        it("Migrate desliga a opção única se o jogador tinha desligado uma das duas", function()
            local filters = { styleVersion = 13, exclusiveFilters = false, exclusiveTabs = true }
            Config.Migrate(filters)
            assert.is_false(filters.exclusiveTabs)
            assert.is_nil(filters.exclusiveFilters)
            local tabs = { styleVersion = 13, exclusiveFilters = true, exclusiveTabs = false }
            Config.Migrate(tabs)
            assert.is_false(tabs.exclusiveTabs)
            local both = { styleVersion = 13, exclusiveFilters = true, exclusiveTabs = true }
            Config.Migrate(both)
            assert.is_true(both.exclusiveTabs)
            local again = { styleVersion = 14, exclusiveTabs = false }
            Config.Migrate(again)
            assert.is_false(again.exclusiveTabs)
        end)

        it("os padrões já são válidos", function()
            local db = Config.ApplyDefaults({}, Config.defaults)
            for _, opt in ipairs(Config.OPTIONS) do
                local v = Config.GetOption(db, opt)
                assert.are.equal(Config.Clamp(opt, v), v, opt.key)
            end
        end)

        it("toda opção tem texto nos dois idiomas", function()
            local loc = WowEnv.load({ "Core/Locale.lua" })
            for _, opt in ipairs(Config.OPTIONS) do
                assert.is_not_nil(loc.LocaleStrings.ptBR["OPT_" .. opt.key], opt.key)
                assert.is_not_nil(loc.LocaleStrings.enUS["OPT_" .. opt.key], opt.key)
            end
        end)
    end)

    describe("fade de inatividade", function()
        local Fade
        before_each(function() Fade = ns.Fade end)
        local opts = { enabled = true, alpha = 0.3, delay = 10 }

        it("desligado: sempre opaco", function()
            assert.are.equal(1, Fade.Target(100, 0, { enabled = false, alpha = 0.3, delay = 10 }, false))
        end)
        it("esmaece só depois do atraso", function()
            assert.are.equal(1, Fade.Target(9, 0, opts, false))
            assert.are.equal(0.3, Fade.Target(10, 0, opts, false))
        end)
        it("mouse em cima ou digitando: opaco", function()
            assert.are.equal(1, Fade.Target(100, 0, opts, true))
        end)
        it("Step anda até o alvo sem passar", function()
            assert.are.equal(0.8, Fade.Step(1, 0.3, 0.1, 2))
            assert.are.equal(0.3, Fade.Step(0.35, 0.3, 1, 2))
            assert.are.equal(1, Fade.Step(0.9, 1, 1, 6))
        end)
        it("volta para a Geral só depois do tempo, ligado e fora da Geral", function()
            assert.is_false(ns.Config.defaults.returnToGeneral)
            assert.are.equal(5, ns.Config.defaults.returnDelay)
            local on = { enabled = true, delay = 5 }
            assert.is_false(Fade.ShouldReturn(299, 0, on, "GUILDA", false))
            assert.is_true(Fade.ShouldReturn(300, 0, on, "GUILDA", false))
            assert.is_false(Fade.ShouldReturn(300, 0, on, "GERAL", false))
            assert.is_false(Fade.ShouldReturn(300, 0, on, "GUILDA", true))
            assert.is_false(Fade.ShouldReturn(1000, 0, { enabled = false, delay = 5 }, "GUILDA", false))
        end)
    end)

    describe("histórico entre sessões", function()
        local History
        before_each(function() History = ns.History end)

        local function fill(store)
            local K = Config.KIND
            store:Add({ kind = K.BUBBLE, tab = "GUILDA", text = "a", sender = "A", time = 1, event = "CHAT_MSG_GUILD", lineID = 9 })
            store:Add({ kind = K.SECRET, secret = true, tab = "GRUPO", time = 2 })
            store:Add({ kind = K.PLAIN, tab = "LOG", text = "dbg", time = 3, debug = true })
            store:Add({ kind = K.BUBBLE, tab = "SUSSURROS", text = "bn", sender = "|Kq1|k", bnSenderID = 4, time = 4, event = "CHAT_MSG_BN_WHISPER", chatType = "BN_WHISPER" })
            store:Add({ kind = K.PLAIN, tab = "LOG", text = "teste", time = 5, test = true })
            store:Add({ kind = K.PLAIN, tab = "LOG", text = "sys", time = 6, r = 1, g = 1, b = 0 })
            store:Add({ kind = K.BUBBLE, tab = "LOCAL", text = "b", sender = "Eu", isSelf = true, time = 7, event = "CHAT_MSG_SAY" })
        end

        it("guarda só o que dá para restaurar, em ordem, sem lineID", function()
            local store = ns.MessageStore.New()
            fill(store)
            local rows = History.Serialize(store, 10)
            assert.are.equal(3, #rows)   -- with no way to know the BattleTag, the BN whisper is left out
            assert.are.same({ "a", "sys", "b" }, { rows[1].text, rows[2].text, rows[3].text })
            assert.is_nil(rows[1].lineID)
        end)

        it("respeita a quantidade (as mais novas)", function()
            local store = ns.MessageStore.New()
            fill(store)
            local rows = History.Serialize(store, 2)
            assert.are.same({ "sys", "b" }, { rows[1].text, rows[2].text })
        end)

        it("restaura sem contar como não lida e mantém o agrupamento possível", function()
            local store = ns.MessageStore.New()
            fill(store)
            local restored = History.Restore(History.Serialize(store, 10))
            local s2 = ns.MessageStore.New({ activeTab = "GERAL" })
            for _, m in ipairs(restored) do s2:Add(m) end
            assert.are.equal(3, s2:Count("GERAL"))
            assert.are.equal(0, s2:Unread("GUILDA"))
            assert.is_true(s2:Get("GERAL", 3).isSelf)
            assert.is_true(s2:Get("GERAL", 1).restored)
        end)

        it("Battle.net: guarda BattleTag e nome legível, e religa na sessão seguinte", function()
            local store = ns.MessageStore.New()
            fill(store)
            local K = Config.KIND
            store:Add({ kind = K.BUBBLE, tab = "SUSSURROS", text = "resposta", sender = "Eu", target = "|Kq1|k",
                isSelf = true, isOutgoing = true, bnSenderID = 4, time = 8, event = "CHAT_MSG_BN_WHISPER_INFORM",
                chatType = "BN_WHISPER_INFORM" })
            local resolve = function(id) if id == 4 then return "Reiver#1234", "Reiver" end end
            local rows = History.Serialize(store, 10, resolve)
            assert.are.equal(5, #rows)
            local incoming, outgoing = rows[2], rows[5]
            assert.are.equal("bn", incoming.text)
            assert.are.equal("Reiver", incoming.sender)      -- without the |K code
            assert.are.equal("Reiver#1234", incoming.bnTag)
            assert.are.equal("Reiver", outgoing.target)
            assert.is_nil(incoming.bnSenderID)

            local restored = History.Restore(rows)
            local s2 = ns.MessageStore.New({ activeTab = "GERAL" })
            for _, m in ipairs(restored) do s2:Add(m) end
            local m = s2:Get("GERAL", 2)
            assert.is_true(m.noLink)
            assert.is_nil(ns.Message.PlayerLink(m, "x"))       -- no link until relinked

            local n = History.Relink(s2, function(tag)
                if tag == "Reiver#1234" then return 77, "|Knovo|k" end
            end)
            assert.are.equal(2, n)
            assert.are.equal(77, m.bnSenderID)
            assert.are.equal("|Knovo|k", m.sender)
            assert.is_nil(m.noLink)
            assert.are.equal("|Knovo|k", s2:Get("GERAL", 5).target)
            assert.is_not_nil(ns.Message.PlayerLink(m, "x"))
        end)

        it("ignora lixo nas SavedVariables", function()
            local rows = History.Restore({ "x", { text = 1 }, { text = "ok", time = 1, kind = "PLAIN", tab = "LOG" },
                { text = "s", time = 1, kind = "SECRET" }, { text = "k", time = 1, kind = "NAO_EXISTE" } })
            assert.are.equal(1, #rows)
            assert.are.equal(0, #History.Restore(nil))
        end)
    end)
end)
