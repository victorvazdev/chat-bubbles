describe("Temas", function()
    local ns, Themes, Config

    before_each(function()
        ns = WowEnv.load_pure()
        Themes, Config = ns.Themes, ns.Config
    end)

    it("Moderno é o padrão e o primeiro da lista", function()
        assert.are.equal("MESSENGERCHAT", Config.defaults.theme)
        assert.are.equal("MESSENGERCHAT", Themes.ORDER[1])
        assert.are.equal("Moderno", Themes.Get("MESSENGERCHAT").label)
        assert.are.equal("Moderno", Themes.Get("MESSENGERCHAT").preview)
        assert.are.equal("Minimal", Themes.Get("MINIMAL").label)
    end)

    it("quem tinha o tema EllesmereUI passa para Minimal", function()
        local db = Config.ApplyDefaults({ styleVersion = 7, theme = "ELLESMEREUI" }, Config.defaults)
        Config.Migrate(db)
        assert.are.equal("MINIMAL", db.theme)
    end)

    it("Minimal: fundo 45% e borda preta; migração só mexe no valor antigo", function()
        local t = Themes.Get("MINIMAL")
        assert.are.equal(0.45, t.bgAlpha)
        assert.are.same({ 0, 0, 0, 1 }, t.colors.frameBorder)
        local db = Config.ApplyDefaults({ styleVersion = 9, theme = "MINIMAL", appearance = { bgAlpha = 0.65 } }, Config.defaults)
        Config.Migrate(db)
        assert.are.equal(0.45, db.appearance.bgAlpha)
        local mine = Config.ApplyDefaults({ styleVersion = 9, theme = "MINIMAL", appearance = { bgAlpha = 0.8 } }, Config.defaults)
        Config.Migrate(mine)
        assert.are.equal(0.8, mine.appearance.bgAlpha)
    end)

    it("tema desconhecido cai no padrão", function()
        assert.are.equal(Themes.LIST.MESSENGERCHAT, Themes.Get("NAO_EXISTE"))
        local opt = Config.Option("theme")
        assert.are.equal("MESSENGERCHAT", Config.Clamp(opt, "NAO_EXISTE"))
        assert.are.equal("MINIMAL", Config.Clamp(opt, "MINIMAL"))
    end)

    it("Use troca as cores na mesma tabela Config.COLORS", function()
        local C = Config.COLORS
        local before = C.accent[1]
        Themes.Use("MINIMAL")
        assert.are.equal(C, Config.COLORS)
        assert.are_not.equal(before, C.accent[1])
        assert.are.same({ 0.05, 0.82, 0.61, 1 }, C.accent)
        Themes.Use("MESSENGERCHAT")
        assert.are.equal(before, C.accent[1])
        assert.is_false(C.tabUnderline)
    end)

    it("todo tema define todas as texturas e cores do padrão", function()
        local base = Themes.LIST.MESSENGERCHAT
        for _, key in ipairs(Themes.ORDER) do
            local theme = Themes.LIST[key]
            for role in pairs(base.textures) do
                assert.is_table(theme.textures[role], key .. "." .. role)
            end
            Themes.Use(key)
            for k in pairs(base.colors) do
                assert.is_not_nil(Config.COLORS[k], key .. "." .. k)
            end
        end
    end)

    it("estilo dos balões: Moderno com cor do canal e faixa, Minimal com vidro e faixa", function()
        Themes.Use("MESSENGERCHAT")
        local m = Themes.BubbleStyle()
        assert.is_true(m.stripe)
        assert.is_false(m.sheen or m.shadow or m.outline)   -- no depth effect
        assert.is_true(m.tint > 0 and m.tint < 0.5)        -- just a touch of the channel color
        local c = Themes.Tint({ 0.2, 0.2, 0.2, 0.98 }, { 0.2, 1, 0.2, 1 }, 0.25)
        assert.are.same({ 0.2, 0.4, 0.2, 0.98 }, c)
        assert.is_false(Config.COLORS.bubbleBorder)
        Themes.Use("MINIMAL")
        local v = Themes.BubbleStyle()
        assert.is_true(v.stripe and v.outline)
        assert.is_false(v.sheen or v.shadow)
        assert.is_nil(v.tint)
        assert.is_true(Config.COLORS.bubbleOther[4] < 0.9)   -- translucent
        assert.are.equal("StripeSmLeftTail", (Themes.Texture("stripeLeftTail")))
        Themes.Use("MESSENGERCHAT")
    end)

    it("Texture devolve arquivo, margem e tiled do tema atual", function()
        Themes.Use("MINIMAL")
        local file, margin, tiled = Themes.Texture("window")
        assert.are.equal("Square", file)
        assert.are.equal(2, margin)
        assert.is_false(tiled)
        Themes.Use("MESSENGERCHAT")
        file, margin, tiled = Themes.Texture("dashed")
        assert.are.equal("BubbleDashed", file)
        assert.is_true(tiled)
    end)
    describe("cores legíveis nos balões", function()
        it("clareia o roxo épico e o azul raro, mantendo o link", function()
            local T = WowEnv.load_pure().Themes
            local out = T.ReadableColors("Olha: |cffa335ee|Hitem:19019|h[Trovão]|h|r!")
            assert.are.equal("Olha: |cffbf73f3|Hitem:19019|h[Trovão]|h|r!", out)
            assert.are_not.equal("|cff0070dd", (T.ReadableColors("|cff0070ddx|r"):sub(1, 10)))
        end)
        it("não mexe em cores claras nem em texto sem cor", function()
            local T = WowEnv.load_pure().Themes
            assert.are.equal("|cffffd100ouro|r", T.ReadableColors("|cffffd100ouro|r"))
            assert.are.equal("texto", T.ReadableColors("texto"))
        end)
    end)
end)
