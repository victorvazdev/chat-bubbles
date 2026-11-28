-- Core/Compat.lua
-- Detecção do cliente, wrappers defensivos, valores secretos e fila de combate.
-- As funções puras (IsSecret, AnySecret, Resolve) não tocam em frames e são
-- testadas com busted; o restante só roda dentro do jogo.

local _, ns = ...
local Compat = {}
ns.Compat = Compat

------------------------------------------------------------------------
-- Cliente
------------------------------------------------------------------------
Compat.FOREVER_MIN = 16000
Compat.FOREVER_MAX = 16999

function Compat.GetBuild()
    if type(GetBuildInfo) ~= "function" then return nil end
    local build = select(4, GetBuildInfo())
    if type(build) == "number" then return build end
    return nil
end

function Compat.IsForever()
    local build = Compat.GetBuild()
    return build ~= nil and build >= Compat.FOREVER_MIN and build <= Compat.FOREVER_MAX
end

------------------------------------------------------------------------
-- Valores secretos
-- issecretvalue é lido a cada chamada (não em cache) para os testes poderem
-- trocar o stub, e para não quebrar se a função não existir no cliente.
------------------------------------------------------------------------
function Compat.IsSecret(v)
    local check = _G.issecretvalue
    if type(check) ~= "function" then return false end
    return check(v) == true
end

-- true se qualquer um dos argumentos for secreto. Usa select("#") para não
-- parar no primeiro nil.
function Compat.AnySecret(...)
    local n = select("#", ...)
    for i = 1, n do
        if Compat.IsSecret((select(i, ...))) then return true end
    end
    return false
end

-- Devolve o valor se ele não for secreto; caso contrário, devolve fallback.
function Compat.Readable(v, fallback)
    if Compat.IsSecret(v) then return fallback end
    return v
end

------------------------------------------------------------------------
-- Resolução defensiva de APIs que mudaram de lugar entre versões
-- (ex.: ChatFrame_AddMessageEventFilter -> ChatFrameUtil.AddMessageEventFilter).
-- Resolve("ChatFrameUtil.OnHyperlinkShow", "ChatFrame_OnHyperlinkShow")
-- devolve a primeira função que existir, ou nil.
------------------------------------------------------------------------
local function lookup(path)
    local node = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(node) ~= "table" then return nil end
        node = node[part]
    end
    return node
end

function Compat.Resolve(...)
    for i = 1, select("#", ...) do
        local fn = lookup((select(i, ...)))
        if type(fn) == "function" then return fn end
    end
    return nil
end

------------------------------------------------------------------------
-- Combate: alterações em frames protegidos ficam numa fila até
-- PLAYER_REGEN_ENABLED. A chave evita enfileirar a mesma ação várias vezes.
------------------------------------------------------------------------
local queue, queueOrder = {}, {}

function Compat.InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

-- Executa já se puder; senão, guarda para depois do combate.
-- Retorna true se executou agora.
function Compat.RunOutOfCombat(key, fn)
    if not Compat.InCombat() then
        fn()
        return true
    end
    if not queue[key] then queueOrder[#queueOrder + 1] = key end
    queue[key] = fn
    return false
end

function Compat.FlushCombatQueue()
    local order = queueOrder
    local pending = queue
    queue, queueOrder = {}, {}
    for i = 1, #order do
        local fn = pending[order[i]]
        if fn then
            local ok, err = pcall(fn)
            if not ok and ns.ReportError then ns.ReportError(err) end
        end
    end
end

if ns.RegisterEvent then
    ns.RegisterEvent("PLAYER_REGEN_ENABLED", Compat.FlushCombatQueue)
end

-- Template XML existe neste cliente?
function Compat.HasTemplate(name)
    local xml = _G.C_XMLUtil
    if type(xml) ~= "table" or type(xml.GetTemplateInfo) ~= "function" then return false end
    local ok, info = pcall(xml.GetTemplateInfo, name)
    return ok and info ~= nil
end

-- Frame protegido? (frames comuns do chat não são; mas checamos sempre)
function Compat.IsProtected(frame)
    if not frame or type(frame.IsProtected) ~= "function" then return false end
    local protected = frame:IsProtected()
    return protected == true
end

-- Outro addon carregado? (C_AddOns no cliente moderno, global no antigo)
function Compat.IsAddOnLoaded(name)
    local fn = Compat.Resolve("C_AddOns.IsAddOnLoaded", "IsAddOnLoaded")
    if not fn then return false end
    local ok, loaded = pcall(fn, name)
    return ok and loaded == true
end
