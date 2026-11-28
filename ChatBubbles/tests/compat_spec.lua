describe("Compat", function()
    local Compat

    before_each(function()
        WowEnv.install_secret_stub()
        Compat = WowEnv.load({ "Core/Compat.lua" }).Compat
    end)

    after_each(function()
        WowEnv.remove_secret_stub()
        _G.GetBuildInfo = nil
        _G.InCombatLockdown = nil
    end)

    describe("valores secretos", function()
        it("detecta valor secreto", function()
            assert.is_true(Compat.IsSecret(WowEnv.secret("x")))
            assert.is_false(Compat.IsSecret("texto"))
            assert.is_false(Compat.IsSecret(nil))
        end)

        it("AnySecret atravessa nils", function()
            assert.is_true(Compat.AnySecret("a", nil, nil, WowEnv.secret("x")))
            assert.is_false(Compat.AnySecret("a", nil, 3))
        end)

        it("Readable devolve o fallback sem tocar no valor", function()
            assert.are.equal("?", Compat.Readable(WowEnv.secret("x"), "?"))
            assert.are.equal("ok", Compat.Readable("ok", "?"))
        end)

        it("sem issecretvalue nada é secreto", function()
            WowEnv.remove_secret_stub()
            assert.is_false(Compat.IsSecret(WowEnv.secret("x")))
        end)
    end)

    describe("cliente", function()
        it("reconhece build do Forever", function()
            _G.GetBuildInfo = function() return "x", "y", "z", 16001 end
            assert.is_true(Compat.IsForever())
            _G.GetBuildInfo = function() return "x", "y", "z", 110200 end
            assert.is_false(Compat.IsForever())
        end)
    end)

    describe("Resolve", function()
        it("acha a primeira função existente, inclusive em tabela", function()
            _G.TestUtil = { Fn = function() return 1 end }
            _G.Test_Fn = function() return 2 end
            assert.are.equal(1, Compat.Resolve("TestUtil.Fn", "Test_Fn")())
            assert.are.equal(2, Compat.Resolve("Nada.Fn", "Test_Fn")())
            assert.is_nil(Compat.Resolve("Nada.Fn", "Nada_Fn"))
            _G.TestUtil, _G.Test_Fn = nil, nil
        end)
    end)

    describe("fila de combate", function()
        it("executa já fora de combate", function()
            local ran = 0
            assert.is_true(Compat.RunOutOfCombat("k", function() ran = ran + 1 end))
            assert.are.equal(1, ran)
        end)

        it("enfileira em combate, deduplica por chave e roda na saída", function()
            local combat = true
            _G.InCombatLockdown = function() return combat end
            local log = {}
            Compat.RunOutOfCombat("a", function() log[#log + 1] = "a1" end)
            Compat.RunOutOfCombat("b", function() log[#log + 1] = "b" end)
            Compat.RunOutOfCombat("a", function() log[#log + 1] = "a2" end)
            assert.are.equal(0, #log)
            combat = false
            Compat.FlushCombatQueue()
            assert.are.same({ "a2", "b" }, log)
        end)
    end)
end)
