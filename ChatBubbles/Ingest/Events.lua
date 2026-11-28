-- Ingest/Events.lua
-- Filtro OBSERVADOR: registrado com ChatFrameUtil.AddMessageEventFilter em
-- todos os eventos estruturados (Config.EVENT_KIND), sempre na ÚLTIMA posição
-- da fila de filtros.
--
-- Por que assim (validado no cliente 16001):
--   * O eventArgs que chega no AddMessage traz os argumentos de ANTES dos
--     filtros de terceiros; só o texto formatado reflete o filtro.
--   * Rodar os filtros de novo por conta própria faria filtros com efeito
--     colateral (antispam que descarta repetição, contadores, sons) agirem
--     duas vezes, e a segunda chamada poderia descartar a mensagem.
--   * Sendo o último, o observador recebe os argumentos já modificados por
--     todos os outros filtros; se algum descartar a mensagem, ele nem é
--     chamado. Ele não altera nada (retorna false) e só guarda os argumentos
--     por lineID no LineCache. O hook de AddMessage casa pelo lineID.
--   * Não registramos CHAT_MSG_* num frame próprio.
--
-- Para continuar em último, um hook em AddMessageEventFilter re-registra o
-- observador sempre que outro addon adiciona um filtro depois dele.

local _, ns = ...
local Compat, Config = ns.Compat, ns.Config

local Events = {}
ns.IngestEvents = Events

local cache            -- LineCache compartilhado com o hook
local installed = false
local moving = false   -- estamos re-registrando o observador

local function filterApi(name)
    return Compat.Resolve("ChatFrameUtil." .. name, "ChatFrame_" .. name)
end

-- Chama a API de filtros pelo securecall, como a Blizzard recomenda para
-- chamadas de addon em funções compartilhadas.
local function callApi(fn, ...)
    if type(securecall) == "function" then return securecall(fn, ...) end
    return fn(...)
end

-- O observador em si. Nunca pode lançar erro: um erro aqui quebraria o laço
-- de filtros da Blizzard e a mensagem sumiria para todo mundo.
local function capture(event, ...)
    local lineID = select(11, ...)
    if Compat.IsSecret(lineID) or type(lineID) ~= "number" then return end
    -- Guardar valores secretos numa tabela é permitido; não lemos nada aqui.
    cache:PutArgs(lineID, event, { n = select("#", ...), ... })
    if ns.db and ns.db.debug and ns.Debug then
        ns.Debug(("observador %s #%d"):format(event, lineID))
    end
end

local function observer(_, event, ...)
    pcall(capture, event, ...)
    return false
end
Events.observer = observer

local function isLast(event)
    local get = filterApi("GetMessageEventFilters")
    if not get then return true end   -- sem como verificar: confia
    local ok, list = pcall(get, event)
    if not ok or type(list) ~= "table" then return true end
    return list[#list] == observer
end

local function moveToEnd(event)
    local add, remove = filterApi("AddMessageEventFilter"), filterApi("RemoveMessageEventFilter")
    if not add or not remove then return end
    moving = true
    callApi(remove, event, observer)
    callApi(add, event, observer)
    moving = false
end

function Events.EnsureLast(event)
    if not isLast(event) then moveToEnd(event) end
end

function Events.Install(lineCache)
    if installed then return true end
    cache = lineCache
    local add = filterApi("AddMessageEventFilter")
    if not add then
        ns.ReportError("Chat Bubbles: AddMessageEventFilter não encontrado; balões usarão os argumentos sem filtro.")
        return false
    end
    installed = true
    for event in pairs(Config.EVENT_KIND) do
        callApi(add, event, observer)
    end

    -- Outro addon adicionou filtro depois de nós? Voltamos para o fim.
    local function onAdd(event, fn)
        if moving or fn == observer then return end
        if Compat.IsSecret(event) or type(event) ~= "string" then return end
        if Config.EVENT_KIND[event] then Events.EnsureLast(event) end
    end
    if type(_G.ChatFrameUtil) == "table" and type(_G.ChatFrameUtil.AddMessageEventFilter) == "function" then
        hooksecurefunc(_G.ChatFrameUtil, "AddMessageEventFilter", onAdd)
    end
    if type(_G.ChatFrame_AddMessageEventFilter) == "function" then
        hooksecurefunc("ChatFrame_AddMessageEventFilter", onAdd)
    end
    return true
end
