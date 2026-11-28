-- Model/Message.lua
-- Normalização do payload de chat num registro único, usado pelo store e
-- pelas linhas da lista. Lua pura (depende só de Compat e Config).
--
-- Regra de ouro dos valores secretos: todo campo vindo do jogo passa por
-- Compat.IsSecret ANTES de qualquer type(), comparação, concatenação ou
-- string.*. Um registro secreto guarda o texto formatado (raw) como veio e
-- nada mais é extraído dele.
--
-- Campos do registro:
--   id, time (epoch), event, chatType ("SAY", "CHANNEL"...), kind (Config.KIND),
--   tab, text, sender, senderGUID, target (sussurro enviado), isSelf,
--   isOutgoing, isNPC, channelIndex, channelName, bnSenderID, lineID,
--   r, g, b (cor original da linha), raw (texto formatado da Blizzard),
--   secret (bool), prefiltered (bool: args de antes dos filtros de terceiros)

local _, ns = ...
local Compat, Config = ns.Compat, ns.Config
local KIND = Config.KIND

local Message = {}
ns.Message = Message

-- Posição dos argumentos de CHAT_MSG_* (conferido no dump do cliente 16001).
Message.ARG = {
    TEXT = 1, SENDER = 2, LANGUAGE = 3, CHANNEL_STRING = 4, TARGET = 5,
    FLAGS = 6, ZONE_CHANNEL_ID = 7, CHANNEL_INDEX = 8, CHANNEL_BASE = 9,
    LANGUAGE_ID = 10, LINE_ID = 11, GUID = 12, BN_SENDER_ID = 13,
}
local A = Message.ARG

-- Valor legível do tipo pedido, ou nil (secreto ou tipo errado).
local function readable(v, wanted)
    if Compat.IsSecret(v) then return nil end
    if type(v) ~= wanted then return nil end
    return v
end
Message.Readable = readable

function Message.ChatType(event)
    if Compat.IsSecret(event) or type(event) ~= "string" then return nil end
    return (string.gsub(event, "^CHAT_MSG_", ""))
end

-- Mesmo personagem? Aceita "Nome" e "Nome-Reino".
local function sameName(a, b)
    if not a or not b then return false end
    if a == b then return true end
    local shortA = string.match(a, "^([^%-]+)") or a
    local shortB = string.match(b, "^([^%-]+)") or b
    -- Só compara sem reino se um dos dois veio sem reino.
    if (shortA == a or shortB == b) and shortA == shortB then return true end
    return false
end

local function color(msg, r, g, b)
    msg.r = readable(r, "number")
    msg.g = readable(g, "number")
    msg.b = readable(b, "number")
    if not (msg.r and msg.g and msg.b) then msg.r, msg.g, msg.b = nil, nil, nil end
end

-- Parte final comum a FromEvent e Upgrade: "%s" de NPC e quem é o autor.
local function finishStructured(msg, ctx)
    -- Falas de NPC/chefe trazem "%s" no lugar do nome.
    if msg.isNPC and msg.sender and string.find(msg.text, "%s", 1, true) then
        local name = msg.sender
        msg.text = string.gsub(msg.text, "%%s", function() return name end)
    end

    if msg.isOutgoing then
        -- Em *_INFORM, arg2 é o destinatário; quem fala é o jogador.
        msg.isSelf = true
        msg.target = msg.sender
        msg.sender = ctx.playerName
        msg.senderGUID = ctx.playerGUID
    elseif msg.senderGUID and ctx.playerGUID then
        msg.isSelf = msg.senderGUID == ctx.playerGUID
    else
        msg.isSelf = (not msg.isNPC) and sameName(msg.sender, ctx.playerName)
    end
end

-- Linha de evento estruturado (balão, emote, faixa de chefe).
-- args: tabela {n=?, ...} com os argumentos do evento (já filtrados, se
-- vieram do filtro observador). formatted: texto que a Blizzard exibiria.
-- ctx: { playerGUID, playerName }
function Message.FromEvent(event, args, formatted, r, g, b, now, ctx)
    args = args or {}
    ctx = ctx or {}
    local msg = {
        event = event,
        chatType = Message.ChatType(event),
        kind = Config.KindForEvent(event) or KIND.PLAIN,
        tab = Config.TabForEvent(event),
        time = now,
        isNPC = Config.NPC_EVENTS[event] == true,
        isOutgoing = Config.OUTGOING_EVENTS[event] == true,
        lineID = readable(args[A.LINE_ID], "number"),
        raw = formatted,
        secret = false,
    }
    color(msg, r, g, b)

    local text, sender = args[A.TEXT], args[A.SENDER]
    if Compat.AnySecret(text, sender) then
        -- Caminho secreto: sem nome separado, sem agrupamento, sem cor de
        -- classe. O renderer mostra msg.raw (FontString:SetText aceita).
        msg.secret = true
        msg.kind = KIND.SECRET
        return msg
    end

    msg.text = type(text) == "string" and text or ""
    msg.sender = readable(sender, "string")
    if msg.sender == "" then msg.sender = nil end
    msg.senderGUID = readable(args[A.GUID], "string")
    if msg.senderGUID == "" then msg.senderGUID = nil end
    msg.bnSenderID = readable(args[A.BN_SENDER_ID], "number")
    if msg.bnSenderID == 0 then msg.bnSenderID = nil end

    if msg.chatType == "CHANNEL" then
        msg.channelIndex = readable(args[A.CHANNEL_INDEX], "number")
        msg.channelName = readable(args[A.CHANNEL_BASE], "string")
        if not msg.channelName or msg.channelName == "" then
            msg.channelName = readable(args[A.CHANNEL_STRING], "string")
        end
    end

    finishStructured(msg, ctx)
    return msg
end

-- Linha simples: sistema, saque, print de addons. event pode ser nil.
function Message.FromPlain(text, r, g, b, event, now, lineID)
    local msg = {
        event = event,
        chatType = Message.ChatType(event),
        kind = KIND.PLAIN,
        tab = (event and Config.TabForEvent(event)) or Config.ADDMESSAGE_TAB,
        time = now,
        lineID = readable(lineID, "number"),
        raw = text,
        secret = Compat.IsSecret(text),
    }
    color(msg, r, g, b)
    if not msg.secret then msg.text = type(text) == "string" and text or "" end
    return msg
end

-- Recuperação depois do combate: com os valores que C_ChatInfo devolve
-- legíveis (GetChatLineText / SenderName / SenderGUID), a mensagem secreta
-- vira uma mensagem normal. Retorna true se atualizou.
-- O texto recuperado é o original (antes de filtros de terceiros).
function Message.Upgrade(msg, text, sender, guid, ctx)
    if not msg.secret then return false end
    if Compat.IsSecret(text) or type(text) ~= "string" or text == "" then return false end
    local structured = msg.event and Config.IsStructured(msg.event)
    if structured then
        if Compat.IsSecret(sender) or type(sender) ~= "string" or sender == "" then return false end
    end
    msg.secret = false
    msg.recovered = true
    msg.text = text
    if not structured then
        msg.kind = KIND.PLAIN
        return true
    end
    msg.kind = Config.KindForEvent(msg.event)
    msg.prefiltered = true
    msg.sender = sender
    msg.senderGUID = readable(guid, "string")
    if msg.senderGUID == "" then msg.senderGUID = nil end
    finishStructured(msg, ctx or {})
    return true
end

-- Hyperlink do nome, no formato da Blizzard, para o clique abrir o menu de
-- jogador / sussurro (SetItemRef). nil para NPC, secreto ou sem remetente.
--   player:Nome:lineID:CHATTYPE:alvo       (alvo = nº do canal em CHANNEL)
--   BNplayer:Nome:bnSenderID:lineID:CHATTYPE:Nome
function Message.PlayerLink(msg, display)
    if msg.secret or msg.isNPC or msg.noLink or not msg.sender or not msg.chatType then return nil end
    local lineID = msg.lineID or 0
    if msg.bnSenderID then
        return ("|HBNplayer:%s:%d:%d:%s:%s|h%s|h"):format(
            msg.sender, msg.bnSenderID, lineID, msg.chatType, msg.sender, display)
    end
    local target = msg.chatType == "CHANNEL" and tostring(msg.channelIndex or "") or ""
    return ("|Hplayer:%s:%d:%s:%s|h%s|h"):format(msg.sender, lineID, msg.chatType, target, display)
end

-- Dois balões seguidos devem ficar colados (nome só no primeiro)?
-- Nunca compara campos de mensagens secretas.
function Message.CanGroup(prev, cur, window)
    if not prev or not cur then return false end
    if prev.secret or cur.secret then return false end
    if prev.kind ~= KIND.BUBBLE or cur.kind ~= KIND.BUBBLE then return false end
    if prev.event ~= cur.event then return false end
    if (prev.isSelf == true) ~= (cur.isSelf == true) then return false end
    if prev.channelIndex ~= cur.channelIndex then return false end
    if cur.isSelf then
        -- Minhas mensagens: em sussurro, só agrupa se for para a mesma pessoa.
        if prev.target ~= cur.target then return false end
    else
        if not prev.sender or prev.sender ~= cur.sender then return false end
    end
    local dt = (cur.time or 0) - (prev.time or 0)
    return dt >= 0 and dt < (window or Config.GROUP_WINDOW)
end
