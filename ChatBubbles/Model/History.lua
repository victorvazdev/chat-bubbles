-- Model/History.lua
-- Histórico entre sessões (opcional, DESLIGADO por padrão: ChatBubblesDB
-- fica no disco, em texto). Ao sair do jogo guardamos as últimas
-- `persistCount` mensagens; ao entrar, elas voltam para a lista antes das
-- mensagens novas, sem contar como não lidas.
--
-- O que NÃO é guardado:
--   * mensagens secretas (não dá para ler o conteúdo);
--   * linhas de /cb debug e de /cb test;
--   * o nome |K...|k dos sussurros de Battle.net (um código que só vale na
--     sessão em que chegou): no lugar dele guardamos a BattleTag e o nome
--     legível. Na sessão seguinte a mensagem volta com o nome legível e,
--     quando a lista de amigos do Battle.net carrega, é religada ao amigo
--     (History.Relink) para o clique e os filtros funcionarem de novo.
-- Só os campos necessários para desenhar são guardados; lineID não (muda a
-- cada sessão). Serialize/Restore são Lua pura.

local _, ns = ...
local Config = ns.Config

local History = {}
ns.History = History

local FIELDS = {
    "time", "event", "chatType", "kind", "tab", "text", "sender", "senderGUID",
    "target", "isSelf", "isOutgoing", "isNPC", "channelIndex", "channelName",
    "r", "g", "b", "prefiltered",
}

local BN_EVENTS = { CHAT_MSG_BN_WHISPER = true, CHAT_MSG_BN_WHISPER_INFORM = true }

local function isBattleNet(msg)
    return msg.bnSenderID ~= nil or BN_EVENTS[msg.event] == true or msg.bnTag ~= nil
end

local function keep(msg)
    if msg.secret or msg.debug or msg.test then return false end
    if type(msg.text) ~= "string" then return false end
    return true
end

-- Linha do histórico para uma mensagem de Battle.net, ou nil se não der
-- para saber quem é (sem BattleTag não há como religar depois).
local function battleNetRow(msg, row, bnResolve)
    local tag, name = msg.bnTag, msg.bnName
    if not tag and bnResolve and msg.bnSenderID then tag, name = bnResolve(msg.bnSenderID) end
    if type(tag) ~= "string" or tag == "" then return nil end
    row.bnTag = tag
    row.bnName = (type(name) == "string" and name ~= "") and name or (string.match(tag, "^(.-)#") or tag)
    -- o nome |K...|k não serve na próxima sessão
    if msg.isOutgoing or msg.isSelf then row.target = row.bnName else row.sender = row.bnName end
    return row
end

-- Últimas `count` mensagens guardáveis do store, da mais antiga para a mais nova.
function History.Serialize(store, count, bnResolve)
    local picked = {}
    for i = store:Count("GERAL"), 1, -1 do
        if #picked >= count then break end
        local msg = store:Get("GERAL", i)
        if msg and keep(msg) then
            local row = {}
            for _, f in ipairs(FIELDS) do row[f] = msg[f] end
            if isBattleNet(msg) then row = battleNetRow(msg, row, bnResolve) end
            if row then picked[#picked + 1] = row end
        end
    end
    -- inverte: mais antiga primeiro
    local out = {}
    for i = #picked, 1, -1 do out[#out + 1] = picked[i] end
    return out
end

-- Registros de volta, validados (SavedVariables podem ter sido editadas).
function History.Restore(rows)
    local out = {}
    if type(rows) ~= "table" then return out end
    for _, row in ipairs(rows) do
        if type(row) == "table" and type(row.text) == "string" and type(row.time) == "number"
            and Config.KIND[row.kind] and row.kind ~= Config.KIND.SECRET then
            local msg = {}
            for _, f in ipairs(FIELDS) do msg[f] = row[f] end
            msg.secret = false
            msg.restored = true
            msg.noUnread = true
            if type(row.bnTag) == "string" then
                -- Battle.net: nome legível até religar ao amigo
                msg.bnTag, msg.bnName = row.bnTag, row.bnName
                msg.noLink = true
            end
            out[#out + 1] = msg
        end
    end
    return out
end

-- Religa mensagens de Battle.net restauradas ao amigo da sessão atual.
-- lookup(battleTag) -> bnID, nomeK. Devolve quantas foram religadas.
function History.Relink(store, lookup)
    local n = 0
    for _, msg in store:Iterate("GERAL") do
        if msg.noLink and msg.bnTag then
            local id, kname = lookup(msg.bnTag)
            if id then
                msg.bnSenderID = id
                if kname then
                    if msg.isOutgoing or msg.isSelf then msg.target = kname else msg.sender = kname end
                end
                msg.noLink = nil
                n = n + 1
            end
        end
    end
    return n
end

------------------------------------------------------------------------
-- No jogo
------------------------------------------------------------------------
if ns.On and ns.RegisterEvent then
    -- Depois que o store existe (MessageStore registra DB_READY antes, pela
    -- ordem do .toc) e antes do backfill do login (ENABLE).
    ns.On("DB_READY", function(db)
        if not db.persistHistory then
            db.history = nil
            return
        end
        for _, msg in ipairs(History.Restore(db.history)) do ns.store:Add(msg) end
    end)

    -- BattleTag -> (bnID, nome |K) dos amigos desta sessão.
    local function friendLookup()
        local map = {}
        local count = type(BNGetNumFriends) == "function" and (BNGetNumFriends()) or 0
        local get = C_BattleNet and C_BattleNet.GetFriendAccountInfo
        if type(count) ~= "number" or not get then return nil end
        for i = 1, count do
            local ok, info = pcall(get, i)
            if ok and type(info) == "table" and type(info.battleTag) == "string"
                and not ns.Compat.IsSecret(info.battleTag) then
                map[info.battleTag] = { info.bnetAccountID, info.accountName }
            end
        end
        return function(tag)
            local e = map[tag]
            if e then return e[1], e[2] end
        end
    end

    -- A lista de amigos do Battle.net chega depois do login: tenta religar
    -- quando ela muda, até não sobrar nada pendente.
    local pending = true
    local function relink()
        if not pending or not ns.store then return end
        local lookup = friendLookup()
        if not lookup then return end
        local n = History.Relink(ns.store, lookup)
        if n > 0 then ns.Fire("MESSAGES_UPDATED") end
        local left = false
        for _, msg in ns.store:Iterate("GERAL") do
            if msg.noLink and msg.bnTag then left = true break end
        end
        pending = left
    end
    for _, ev in ipairs({ "PLAYER_LOGIN", "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_CONNECTED" }) do
        ns.RegisterEvent(ev, function() pcall(relink) end)
    end

    ns.RegisterEvent("PLAYER_LOGOUT", function()
        local db = ns.db
        if not db or not ns.store then return end
        if db.persistHistory then
            db.history = History.Serialize(ns.store, db.persistCount, function(bnID)
                return ns.Rows.BattleNetTag(bnID), ns.Rows.BattleNetName(bnID)
            end)
        else
            db.history = nil
        end
    end)
end
