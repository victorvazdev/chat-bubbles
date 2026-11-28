describe("Filtros e abas ligadas", function()
    local ns, TabState, Timeline

    before_each(function()
        ns = WowEnv.load_pure()
        TabState, Timeline = ns.TabState, ns.Timeline
    end)

    local function channel(name, extra)
        local m = { kind = "BUBBLE", chatType = "CHANNEL", tab = "CANAIS", channelName = name, time = 1000 }
        for k, v in pairs(extra or {}) do m[k] = v end
        return m
    end

    describe("FilterFor / Predicate", function()
        it("canal numerado vira filtro pelo nome sem a zona", function()
            local spec = TabState.FilterFor(channel("Comércio - Cidade"))
            assert.are.equal("CH:comércio", spec.key)
            assert.are.equal("Comércio", spec.channel)
            local accepts = TabState.Predicate(spec)
            assert.is_true(accepts(channel("Comércio - Ventobravo")))
            assert.is_false(accepts(channel("Geral - Ventobravo")))
            assert.is_false(accepts({ chatType = "GUILD" }))
        end)

        it("outros tipos filtram pelo tipo", function()
            local spec = TabState.FilterFor({ chatType = "GUILD" })
            assert.are.equal("CT:GUILD", spec.key)
            local accepts = TabState.Predicate(spec)
            assert.is_true(accepts({ chatType = "GUILD" }))
            assert.is_false(accepts({ chatType = "OFFICER" }))
        end)

        it("sussurro vira filtro só daquela conversa (recebidos e enviados)", function()
            local spec = TabState.FilterFor({ chatType = "WHISPER", sender = "Sanner-Azralon" })
            assert.are.equal("WH:sanner", spec.key)
            assert.are.equal("Sanner", spec.label)
            local accepts = TabState.Predicate(spec)
            assert.is_true(accepts({ chatType = "WHISPER", sender = "Sanner-Azralon" }))
            assert.is_true(accepts({ chatType = "WHISPER_INFORM", isOutgoing = true, target = "Sanner" }))
            assert.is_false(accepts({ chatType = "WHISPER", sender = "Outro" }))
            assert.is_false(accepts({ chatType = "WHISPER_INFORM", isOutgoing = true, target = "Outro" }))
            assert.is_false(accepts({ chatType = "GUILD", sender = "Sanner" }))
            -- a partir de uma mensagem minha, o filtro é do destinatário
            local mine = TabState.FilterFor({ chatType = "WHISPER_INFORM", isOutgoing = true, target = "Sanner" })
            assert.are.equal("WH:sanner", mine.key)
        end)

        it("sussurro de Battle.net filtra pela BattleTag", function()
            local tags = { [7] = "Reiver#1234", [8] = "Outro#99" }
            local bnTag = function(id) return tags[id] end
            local spec = TabState.FilterFor({ chatType = "BN_WHISPER", bnSenderID = 7 }, bnTag)
            assert.are.equal("BN:reiver#1234", spec.key)
            assert.are.equal("Reiver", spec.label)
            local accepts = TabState.Predicate(spec, bnTag)
            assert.is_true(accepts({ chatType = "BN_WHISPER_INFORM", bnSenderID = 7 }))
            assert.is_false(accepts({ chatType = "BN_WHISPER", bnSenderID = 8 }))
            -- sem como saber a BattleTag, não oferece filtro
            assert.is_nil(TabState.FilterFor({ chatType = "BN_WHISPER", bnSenderID = 7 }))
        end)

        it("mensagem secreta ou sem tipo não gera filtro", function()
            assert.is_nil(TabState.FilterFor({ secret = true, chatType = "PARTY" }))
            assert.is_nil(TabState.FilterFor({}))
        end)
    end)

    describe("visões no store", function()
        it("indexa as mensagens antigas e as novas, com não lidas só das novas", function()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            store:Add(channel("Comércio"))
            store:Add(channel("Geral"))
            local spec = TabState.FilterFor(channel("Comércio"))
            store:AddView(spec.key, TabState.Predicate(spec))
            assert.are.equal(1, store:Count(spec.key))
            assert.are.equal(0, store:Unread(spec.key))
            store:Add(channel("Comércio"))
            assert.are.equal(2, store:Count(spec.key))
            assert.are.equal(1, store:Unread(spec.key))
            -- a mensagem continua na aba fixa também
            assert.are.equal(3, store:Count("CANAIS"))
        end)

        it("Timeline da visão aceita só o que o filtro aceita", function()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            local spec = TabState.FilterFor(channel("Comércio"))
            store:AddView(spec.key, TabState.Predicate(spec))
            store:Add(channel("Comércio"))
            local items, state = Timeline.Build(store, spec.key)
            assert.are.equal(2, #items)   -- data + mensagem
            assert.are.equal(0, #Timeline.Append(state, channel("Geral")))
            assert.are.equal(1, #Timeline.Append(state, channel("Comércio")))
        end)

        it("RemoveView apaga o índice e devolve a aba ativa para Geral", function()
            local store = ns.MessageStore.New({ activeTab = "GERAL" })
            store:AddView("CT:PARTY", TabState.Predicate({ chatType = "PARTY" }))
            store:SetActiveTab("CT:PARTY")
            store:RemoveView("CT:PARTY")
            assert.are.equal("GERAL", store.activeTab)
            assert.are.equal(0, store:Count("CT:PARTY"))
        end)

        it("o limite do histórico corta as visões também", function()
            local store = ns.MessageStore.New({ limit = 2 })
            local spec = TabState.FilterFor(channel("Comércio"))
            store:AddView(spec.key, TabState.Predicate(spec))
            for _ = 1, 5 do store:Add(channel("Comércio")) end
            assert.are.equal(2, store:Count(spec.key))
        end)
    end)

    describe("abas na barra", function()
        it("padrão: Geral, Registro de combate e Sussurros", function()
            local db = ns.Config.ApplyDefaults({}, ns.Config.defaults)
            assert.are.same({ "GERAL", "COMBATE", "SUSSURROS" }, TabState.List(db))
        end)

        it("filtros criados entram no fim, se existirem no store", function()
            local db = ns.Config.ApplyDefaults({}, ns.Config.defaults)
            db.customTabs = { { key = "CH:comércio", chatType = "CHANNEL", channel = "Comércio" } }
            local store = ns.MessageStore.New({})
            assert.are.same({ "GERAL", "COMBATE", "SUSSURROS" }, TabState.List(db, store))
            store:AddView("CH:comércio", function() return true end)
            assert.are.same({ "GERAL", "COMBATE", "SUSSURROS", "CH:comércio" }, TabState.List(db, store))
        end)

        it("aba desligada deixa de ser válida", function()
            local db = ns.Config.ApplyDefaults({}, ns.Config.defaults)
            local list = TabState.List(db)
            assert.are.equal("GERAL", TabState.Valid("GUILDA", list))
            assert.are.equal("SUSSURROS", TabState.Valid("SUSSURROS", list))
        end)

        it("histórico entre sessões vem ligado e a migração liga para quem tinha o padrão antigo", function()
            local db = ns.Config.ApplyDefaults({}, ns.Config.defaults)
            assert.is_true(db.persistHistory)
            local old = ns.Config.ApplyDefaults({ styleVersion = 5, persistHistory = false }, ns.Config.defaults)
            ns.Config.Migrate(old)
            assert.is_true(old.persistHistory)
        end)
    end)
end)
