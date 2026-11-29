describe("Config", function()
    local Config

    before_each(function()
        Config = WowEnv.load({ "Core/Config.lua" }).Config
    end)

    it("grito de NPC conta como grito; fala de NPC não", function()
        assert.is_true(Config.IsYell({ event = "CHAT_MSG_YELL" }))
        assert.is_true(Config.IsYell({ event = "CHAT_MSG_MONSTER_YELL" }))
        assert.is_true(Config.IsYell({ event = "CHAT_MSG_RAID_WARNING" }))
        assert.is_false(Config.IsYell({ event = "CHAT_MSG_MONSTER_SAY" }))
        assert.is_false(Config.IsYell({ event = "CHAT_MSG_SAY" }))
        assert.is_false(Config.IsYell(nil))
    end)

    describe("TabForEvent", function()
        local cases = {
            CHAT_MSG_SAY = "LOCAL", CHAT_MSG_YELL = "LOCAL",
            CHAT_MSG_EMOTE = "LOCAL", CHAT_MSG_TEXT_EMOTE = "LOCAL",
            CHAT_MSG_MONSTER_SAY = "LOCAL", CHAT_MSG_MONSTER_WHISPER = "LOCAL",
            CHAT_MSG_RAID_BOSS_EMOTE = "LOCAL",
            CHAT_MSG_GUILD = "GUILDA", CHAT_MSG_OFFICER = "GUILDA",
            CHAT_MSG_PARTY = "GRUPO", CHAT_MSG_RAID_WARNING = "GRUPO",
            CHAT_MSG_INSTANCE_CHAT_LEADER = "GRUPO",
            CHAT_MSG_WHISPER = "SUSSURROS", CHAT_MSG_WHISPER_INFORM = "SUSSURROS",
            CHAT_MSG_BN_WHISPER = "SUSSURROS", CHAT_MSG_BN_WHISPER_INFORM = "SUSSURROS",
            CHAT_MSG_CHANNEL = "CANAIS",
            CHAT_MSG_SYSTEM = "LOG", CHAT_MSG_LOOT = "LOG", CHAT_MSG_ACHIEVEMENT = "LOG",
        }
        for event, tab in pairs(cases) do
            it(event .. " -> " .. tab, function()
                assert.are.equal(tab, Config.TabForEvent(event))
            end)
        end

        it("sussurro de NPC não vai para Sussurros", function()
            assert.are_not.equal("SUSSURROS", Config.TabForEvent("CHAT_MSG_MONSTER_WHISPER"))
        end)

        it("evento desconhecido só aparece em Geral", function()
            assert.is_nil(Config.TabForEvent("CHAT_MSG_FOO"))
            assert.is_true(Config.EventInTab("CHAT_MSG_FOO", "GERAL"))
            assert.is_false(Config.EventInTab("CHAT_MSG_FOO", "LOG"))
        end)

        it("Geral aceita tudo", function()
            for event in pairs(Config.EVENT_TAB) do
                assert.is_true(Config.EventInTab(event, "GERAL"))
            end
        end)

        it("toda aba do mapeamento existe na barra", function()
            local tabs = {}
            for _, t in ipairs(Config.TABS) do tabs[t] = true end
            for event, tab in pairs(Config.EVENT_TAB) do
                assert.is_true(tabs[tab], event .. " aponta para aba inexistente " .. tab)
            end
            assert.is_true(tabs[Config.ADDMESSAGE_TAB])
        end)
    end)

    describe("ApplyDefaults", function()
        it("preenche o que falta sem sobrescrever", function()
            local db = { hideNative = false, frame = { x = 99 } }
            Config.ApplyDefaults(db, Config.defaults)
            assert.is_false(db.hideNative)
            assert.are.equal(99, db.frame.x)
            assert.are.equal(Config.defaults.frame.width, db.frame.width)
            assert.are.equal(2000, db.historyLimit)
        end)

        it("não compartilha tabelas com os padrões", function()
            local db = Config.ApplyDefaults({}, Config.defaults)
            db.frame.x = 1
            assert.are_not.equal(1, Config.defaults.frame.x)
        end)

        it("troca valor de tipo errado por tabela", function()
            local db = Config.ApplyDefaults({ frame = "lixo" }, Config.defaults)
            assert.are.equal("table", type(db.frame))
        end)
    end)
end)
