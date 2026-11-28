describe("Locale", function()
    local ns

    before_each(function()
        ns = WowEnv.load({ "Core/Locale.lua" })
    end)

    it("usa pt-BR quando disponível", function()
        assert.are.equal("Pressione Enter para digitar", ns.BuildLocale("ptBR").TYPE_HINT)
    end)

    it("cai para en-US em idioma desconhecido", function()
        assert.are.equal("Press Enter to type", ns.BuildLocale("xxXX").TYPE_HINT)
    end)

    it("chave ausente devolve a própria chave", function()
        assert.are.equal("NAO_EXISTE", ns.BuildLocale("ptBR").NAO_EXISTE)
    end)

    it("todos os idiomas do WoW têm todas as chaves do en-US (e nenhuma a mais)", function()
        local files = { "Core/Locale.lua" }
        for _, code in ipairs({ "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ruRU", "zhCN", "zhTW" }) do
            files[#files + 1] = "Locales/" .. code .. ".lua"
        end
        local all = WowEnv.load(files)
        local en = all.LocaleStrings.enUS
        for _, code in ipairs({ "ptBR", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ruRU", "zhCN", "zhTW" }) do
            local t = all.LocaleStrings[code]
            assert.is_table(t, code)
            for k in pairs(en) do assert.is_not_nil(t[k], code .. " sem " .. k) end
            for k in pairs(t) do assert.is_not_nil(en[k], code .. " com chave extra " .. k) end
            -- os mesmos %s / %d do en-US
            for k, v in pairs(en) do
                local function marks(s) return (select(2, string.gsub(s, "%%[sd]", ""))) end
                assert.are.equal(marks(v), marks(t[k]), code .. "." .. k)
            end
        end
        -- carregados depois do Locale.lua, os idiomas valem no L
        assert.are.equal("Heute", all.BuildLocale("deDE").TODAY)
        assert.are.equal("Today", all.BuildLocale("enGB").TODAY)
    end)

    it("pt-BR e en-US têm as mesmas chaves", function()
        for k in pairs(ns.LocaleStrings.enUS) do
            assert.is_not_nil(ns.LocaleStrings.ptBR[k], "falta em ptBR: " .. k)
        end
        for k in pairs(ns.LocaleStrings.ptBR) do
            assert.is_not_nil(ns.LocaleStrings.enUS[k], "falta em enUS: " .. k)
        end
    end)
end)
