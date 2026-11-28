-- Ingest/Recovery.lua
-- Recupera mensagens que chegaram com valores secretos (combate, instância,
-- encontro de chefe). Durante a restrição elas aparecem como vieram (balão
-- tracejado); depois, C_ChatInfo.GetChatLineText / GetChatLineSenderName /
-- GetChatLineSenderGUID devolvem os valores legíveis pelo lineID, e a
-- mensagem vira um balão normal. Ideia do WhisperMessenger (MIT), que faz o
-- mesmo para sussurros (LockdownReplay).
--
-- A fila é limitada. Em combate não tentamos nada. Enquanto a API ainda
-- devolver valores secretos (restrição ativa, ex.: dentro de uma instância),
-- a tentativa não conta; só contam as respostas vazias (linha que o jogo já
-- esqueceu), até MAX_TRIES.
-- O núcleo (New/Track/Tick) é Lua pura; o relógio (C_Timer) é do jogo.

local _, ns = ...
local Compat, Message = ns.Compat, ns.Message

local Recovery = {}
Recovery.__index = Recovery
ns.Recovery = Recovery

Recovery.CAP = 200          -- mensagens esperando recuperação
Recovery.MAX_TRIES = 40     -- tentativas fora de combate (1 por segundo)
Recovery.TICK = 1

-- api: tabela com GetChatLineText/SenderName/SenderGUID (C_ChatInfo).
function Recovery.New(api, ctx)
    return setmetatable({ api = api, ctx = ctx or {}, queue = {} }, Recovery)
end

function Recovery:Track(msg)
    if not msg.secret or not msg.lineID then return false end
    if #self.queue >= Recovery.CAP then return false end
    self.queue[#self.queue + 1] = { msg = msg, tries = 0 }
    return true
end

function Recovery:Pending()
    return #self.queue
end

local function call(fn, lineID)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, lineID)
    if ok then return value end
    return nil
end

function Recovery:TryOne(msg)
    local api = self.api
    local text = call(api.GetChatLineText, msg.lineID)
    local sender = call(api.GetChatLineSenderName, msg.lineID)
    local guid = call(api.GetChatLineSenderGUID, msg.lineID)
    if Message.Upgrade(msg, text, sender, guid, self.ctx) then return true, false end
    local restricted = Compat.IsSecret(text) or Compat.IsSecret(sender)
    return false, restricted
end

-- Uma rodada. Retorna quantas mensagens foram recuperadas.
function Recovery:Tick(inCombat)
    if inCombat or #self.queue == 0 then return 0 end
    local keep, upgraded = {}, 0
    for _, entry in ipairs(self.queue) do
        if not entry.msg.secret then
            -- já resolvida por outro caminho
        else
            local ok, restricted = self:TryOne(entry.msg)
            if ok then
                upgraded = upgraded + 1
            else
                if not restricted then entry.tries = entry.tries + 1 end
                if entry.tries < Recovery.MAX_TRIES then keep[#keep + 1] = entry end
            end
        end
    end
    self.queue = keep
    return upgraded
end

------------------------------------------------------------------------
-- No jogo
------------------------------------------------------------------------
if ns.On then
    local recovery, ticker

    local function stop()
        if ticker then ticker:Cancel() end
        ticker = nil
    end

    local function tick()
        local n = recovery:Tick(Compat.InCombat())
        if n > 0 then
            if ns.Debug then ns.Debug(("recuperadas %d mensagens protegidas"):format(n)) end
            ns.Fire("MESSAGES_UPDATED")
        end
        if recovery:Pending() == 0 then stop() end
    end

    ns.On("ENABLE", function()
        local api = _G.C_ChatInfo
        if type(api) ~= "table" or type(api.GetChatLineText) ~= "function" then return end
        recovery = Recovery.New(api, {
            playerGUID = Compat.Readable(UnitGUID("player"), nil),
            playerName = Compat.Readable(UnitName("player"), nil),
        })
        ns.recovery = recovery
    end)

    ns.On("MESSAGE_ADDED", function(msg)
        if recovery and recovery:Track(msg) and not ticker and C_Timer and C_Timer.NewTicker then
            ticker = C_Timer.NewTicker(Recovery.TICK, tick)
        end
    end)
end
