-- Ingest/AddMessageHook.lua
-- Fonte única das mensagens: hooksecurefunc no AddMessage de cada janela de
-- chat (menos o combat log). Nada é substituído; rodamos depois da Blizzard.
--
-- Argumentos recebidos (validados no cliente 16001):
--   self, text, r, g, b, chatTypeID, accessID, typeID, event, eventArgs, formatter
--   eventArgs = { n = 18, [1] texto, [2] remetente, ..., [11] lineID, [12] GUID, ... }
--   print/AddMessage de addons chegam só com (self, text[, r, g, b]).
--
-- Decisão por linha (Process, Lua pura e testada):
--   1. Deduplicação entre janelas
--      - com lineID legível: só a primeira janela conta (LineCache:MarkSeen);
--      - sem lineID e texto legível: descarta se o mesmo texto veio de OUTRA
--        janela há menos de Config.TEXT_DEDUP_WINDOW segundos;
--      - sem lineID e texto secreto: aceita só da janela principal.
--   2. Evento estruturado (Config.EVENT_KIND): usa os argumentos filtrados
--      que o observador guardou para o lineID; se não houver, cai para o
--      eventArgs (antes dos filtros) e marca prefiltered.
--   3. Qualquer outra coisa vira linha simples, na aba do evento ou em Log.
--
-- Casos-limite documentados:
--   * Canal/tipo que o jogador tirou de TODAS as janelas nativas não aparece
--     (a Blizzard não chama AddMessage). É o mesmo que o chat nativo mostraria.
--   * Mensagem descartada por filtro de terceiro: não há AddMessage, não
--     aparece. Os argumentos guardados saem do anel do LineCache sozinhos.
--   * Janela temporária de sussurro: mesma linha (mesmo lineID) que já veio
--     pelo ChatFrame1; descartada pela deduplicação.

local _, ns = ...
local Compat, Config, Message = ns.Compat, ns.Config, ns.Message

local Hook = {}
ns.AddMessageHook = Hook

local LINE_ID = Message.ARG.LINE_ID

-- Lua pura. clock = segundos monotônicos (GetTime), now = epoch (time()).
-- Retorna (registro, motivo, evento, lineID). Registro nil = linha ignorada;
-- o motivo (para /cb debug) diz por quê, ou de onde vieram os argumentos.
function Hook.Process(cache, frameKey, isPrimary, clock, now, ctx,
                      text, r, g, b, _chatTypeID, _accessID, _typeID, event, eventArgs)
    if Compat.IsSecret(event) or type(event) ~= "string" then event = nil end
    if Compat.IsSecret(eventArgs) or type(eventArgs) ~= "table" then eventArgs = nil end

    local lineID = eventArgs and eventArgs[LINE_ID]
    if Compat.IsSecret(lineID) or type(lineID) ~= "number" then lineID = nil end

    -- 1. Deduplicação
    local textSecret = Compat.IsSecret(text)
    if lineID then
        if not cache:MarkSeen(lineID) then return nil, "lineID repetido", event, lineID end
    elseif textSecret then
        if not isPrimary then return nil, "secreto fora da janela principal", event, lineID end
    elseif type(text) ~= "string" then
        return nil, "sem texto", event, lineID
    elseif cache:IsTextDuplicate(text, frameKey, clock, Config.TEXT_DEDUP_WINDOW) then
        return nil, "texto repetido de outra janela", event, lineID
    end

    -- 2. Estruturado
    if event and Config.IsStructured(event) then
        local args = lineID and cache:TakeArgs(lineID, event)
        local prefiltered = false
        if not args then
            args, prefiltered = eventArgs, true
        end
        if args then
            local msg = Message.FromEvent(event, args, text, r, g, b, now, ctx)
            msg.prefiltered = prefiltered
            return msg, prefiltered and "args sem filtro" or "args do observador", event, lineID
        end
    end

    -- 3. Linha simples
    return Message.FromPlain(text, r, g, b, event, now, lineID), "linha simples", event, lineID
end

------------------------------------------------------------------------
-- Parte que só roda no jogo
------------------------------------------------------------------------
local cache
local ctx = {}
local hooked = {}
local busy = false   -- reentrância: um print nosso durante o processamento

local function emit(msg)
    if not msg then return end
    ns.store:Add(msg)   -- o store dispara MESSAGE_ADDED (ver Core/Init)
end

-- Linha de /cb debug. Só usa campos já sanitizados (nada secreto).
local function debugLine(frame, msg, reason, event, lineID)
    local name = frame.GetName and frame:GetName() or "?"
    local id = lineID and tostring(lineID) or "-"
    if not msg then
        return ("%s %s #%s descartada: %s"):format(name, event or "print", id, reason or "?")
    end
    return ("%s %s #%s -> %s/%s (%s)%s"):format(name, event or "print", id, msg.kind,
        msg.tab or "GERAL", reason or "?", msg.secret and " [secreto]" or "")
end

local function onAddMessage(frame, ...)
    if busy then return end
    busy = true
    local ok, msgOrErr, reason, event, lineID = pcall(Hook.Process, cache, frame,
        frame == DEFAULT_CHAT_FRAME, GetTime(), time(), ctx, ...)
    busy = false
    if ok then
        local ok2, err = pcall(emit, msgOrErr)
        if not ok2 then ns.ReportError(err) end
        if ns.db.debug then
            pcall(ns.Debug, debugLine(frame, msgOrErr, reason, event, lineID))
        end
    else
        ns.ReportError(msgOrErr)
    end
end

local function isCombatLog(frame)
    local check = Compat.Resolve("IsCombatLog")
    if check then
        local ok, result = pcall(check, frame)
        if ok then return result == true end
    end
    return frame == _G.ChatFrame2
end

local function hookFrame(frame)
    if not frame or hooked[frame] or type(frame.AddMessage) ~= "function" then return end
    if isCombatLog(frame) then return end
    hooked[frame] = true
    hooksecurefunc(frame, "AddMessage", onAddMessage)
end

function Hook.HookAllWindows()
    local n = tonumber(NUM_CHAT_WINDOWS) or 10
    for i = 1, n do hookFrame(_G["ChatFrame" .. i]) end
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do
            if type(name) == "string" then hookFrame(_G[name]) end
        end
    end
end

-- Linhas que já estavam no ChatFrame1 antes do login terminar.
function Hook.Backfill(source)
    if type(source.GetNumMessages) ~= "function" or type(source.GetMessageInfo) ~= "function" then
        return
    end
    local ok, n = pcall(source.GetNumMessages, source)
    if not ok or Compat.IsSecret(n) or type(n) ~= "number" then return end
    local now = time()
    for i = 1, n do
        local ok2, text, r, g, b = pcall(source.GetMessageInfo, source, i)
        if ok2 then emit(Message.FromPlain(text, r, g, b, nil, now, nil)) end
    end
end

function Hook.Install(lineCache)
    cache = lineCache
    ctx.playerGUID = Compat.Readable(UnitGUID("player"), nil)
    ctx.playerName = Compat.Readable(UnitName("player"), nil)
    if _G.DEFAULT_CHAT_FRAME then Hook.Backfill(_G.DEFAULT_CHAT_FRAME) end
    Hook.HookAllWindows()
    -- Janelas novas (sussurro temporário, "Nova janela").
    for _, fname in ipairs({ "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow" }) do
        if type(_G[fname]) == "function" then
            hooksecurefunc(fname, Hook.HookAllWindows)
        end
    end
end

-- Liga a ingestão. Ordem: observador primeiro (precisa estar na fila de
-- filtros antes da primeira mensagem), depois os hooks.
if ns.On then
    ns.On("ENABLE", function()
        local lineCache = ns.LineCache.New(Config.LINE_CACHE_SIZE)
        ns.IngestEvents.Install(lineCache)
        Hook.Install(lineCache)
    end)
end
