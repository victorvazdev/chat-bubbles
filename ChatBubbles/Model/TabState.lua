-- Model/TabState.lua
-- Regras das abas que não dependem de frames (Lua pura):
--   * memória de rolagem por aba: ao sair, guarda "no fim" ou a posição;
--     ao voltar, restaura. Aba nunca visitada abre no fim.
--   * selo de não lidas e destaque (sussurro novo destaca a aba).
--   * distribuição da largura da barra entre as abas.

local _, ns = ...
local Config = ns.Config

local TabState = {}
TabState.__index = TabState
ns.TabState = TabState

TabState.END = "END"

-- Abas cujas mensagens novas destacam o botão, além do contador.
TabState.HIGHLIGHT = { SUSSURROS = true }

function TabState.New()
    return setmetatable({ scroll = {} }, TabState)
end

-- Saindo da aba: atEnd (bool) e pct (0..1) vêm do ScrollBox.
function TabState:Leave(tab, atEnd, pct)
    if atEnd or type(pct) ~= "number" then
        self.scroll[tab] = TabState.END
    else
        self.scroll[tab] = pct
    end
end

-- Entrando na aba: TabState.END ou a porcentagem guardada.
-- `wasAtEnd` é o estado da aba que está sendo deixada: estando no fim,
-- a nova aba também abre no fim (requisito da Fase 4).
function TabState:Enter(tab, wasAtEnd)
    if wasAtEnd then return TabState.END end
    return self.scroll[tab] or TabState.END
end

-- Selo da aba: (contador, destacar?). Nada na aba ativa nem em Geral.
function TabState.Badge(store, tab)
    local n = store:Unread(tab)
    return n, n > 0 and (TabState.HIGHLIGHT[tab] == true or TabState.IsConversation(tab))
end

-- Aba de uma conversa de sussurro (filtro de uma pessoa)?
function TabState.IsConversation(tab)
    return type(tab) == "string" and (string.sub(tab, 1, 3) == "WH:" or string.sub(tab, 1, 3) == "BN:")
end

-- Aba aparece na barra? Geral sempre; as de filtro só quando têm alguma
-- mensagem (ou estão selecionadas, para não sumir debaixo do usuário).
function TabState.Visible(store, tab)
    if tab == "GERAL" or tab == "COMBATE" or tab == store.activeTab then return true end
    return store:Count(tab) > 0
end

-- Larguras das abas para caber em `available`.
--   texts   largura natural do nome de cada aba
--   badges  largura do contador de cada aba (0 sem contador)
-- Ordem de corte: primeiro o espaçamento interno (padMax -> padMin); se
-- ainda não couber, os nomes mais longos são encurtados por igual (o jogo
-- põe "..." no fim) até no mínimo `minText`. Os contadores nunca encolhem.
-- Devolve as larguras dos botões e as larguras dos nomes.
function TabState.Fit(texts, badges, available, padMax, padMin, spacing, minText)
    local n = #texts
    if n == 0 then return {}, {} end
    minText = minText or 0
    local sumText, sumBadge = 0, 0
    for i = 1, n do
        sumText = sumText + texts[i]
        sumBadge = sumBadge + (badges[i] or 0)
    end
    local gaps = spacing * (n - 1)
    local pad = padMax
    if sumText + sumBadge + 2 * pad * n + gaps > available then
        pad = math.max(padMin, math.floor((available - gaps - sumBadge - sumText) / (2 * n)))
    end

    -- Teto comum para os nomes: o maior L em que a soma de min(texto, L)
    -- cabe no que sobrou.
    local budget = available - gaps - sumBadge - 2 * pad * n
    local longest = 0
    for i = 1, n do longest = math.max(longest, texts[i]) end
    local function used(cap)
        local total = 0
        for i = 1, n do total = total + math.min(texts[i], cap) end
        return total
    end
    local cap = longest
    if used(cap) > budget then
        local lo, hi = minText, longest
        while lo < hi do
            local mid = math.floor((lo + hi + 1) / 2)
            if used(mid) <= budget then lo = mid else hi = mid - 1 end
        end
        cap = lo
    end

    local widths, textWidths = {}, {}
    for i = 1, n do
        textWidths[i] = math.min(texts[i], cap)
        widths[i] = textWidths[i] + (badges[i] or 0) + 2 * pad
    end
    return widths, textWidths
end

-- Aba salva válida, ou GERAL. Com `list` (TabState.List), só vale o que
-- está na barra agora (abas desligadas e filtros removidos voltam a Geral).
function TabState.Valid(tab, list)
    for _, t in ipairs(list or Config.TABS) do
        if t == tab then return tab end
    end
    return "GERAL"
end

------------------------------------------------------------------------
-- Abas ligadas e filtros criados pelo usuário
------------------------------------------------------------------------
-- Aba fixa ligada nas opções? (Geral sempre.)
function TabState.Enabled(db, tab)
    if tab == "GERAL" then return true end
    local t = db and db.tabsEnabled
    return type(t) == "table" and t[tab] == true
end

-- Abas na ordem da barra: Geral, Registro de combate, filtros fixos
-- ligados e, por último, os filtros criados pelo usuário.
function TabState.List(db, store)
    local out = { "GERAL" }
    for _, tab in ipairs(Config.TABS) do
        if tab ~= "GERAL" and TabState.Enabled(db, tab) then out[#out + 1] = tab end
    end
    for _, f in ipairs((db and db.customTabs) or {}) do
        if type(f) == "table" and f.key and (not store or store.tabs[f.key]) then
            out[#out + 1] = f.key
        end
    end
    return out
end

-- "Geral - Ventobravo" -> "Geral" (o nome do canal sem a zona).
function TabState.ChannelBase(name)
    if type(name) ~= "string" then return nil end
    return string.match(name, "^(.-) %- ") or name
end

-- Tipo de chat sem a variante de envio (WHISPER_INFORM -> WHISPER), para o
-- filtro juntar o que recebo e o que mando.
local function baseType(chatType)
    if type(chatType) ~= "string" then return nil end
    return (string.gsub(chatType, "_INFORM$", ""))
end

-- Nome sem o reino, em minúsculas ("Sanner-Azralon" -> "sanner").
local function personKey(name)
    if type(name) ~= "string" or name == "" then return nil end
    return string.lower(string.match(name, "^([^%-]+)") or name)
end

local WHISPER = { WHISPER = true, WHISPER_INFORM = true }
local BN_WHISPER = { BN_WHISPER = true, BN_WHISPER_INFORM = true }

-- Com quem é a conversa: quem mandou (recebido) ou o destinatário (enviado).
local function partner(msg)
    if msg.isOutgoing or (msg.chatType and string.find(msg.chatType, "_INFORM$")) then
        return msg.target
    end
    return msg.sender
end

-- Filtro para "este canal", a partir de uma mensagem. Devolve a definição
-- guardada em db.customTabs: { key, chatType, channel?, person?, label? },
-- ou nil.
--
-- Sussurro vira filtro DAQUELA conversa (só aquela pessoa, recebidos e
-- enviados). No Battle.net o nome vem num código que só vale na sessão; o
-- filtro usa a BattleTag, que `bnTag(bnID)` devolve (lado do jogo).
function TabState.FilterFor(msg, bnTag)
    if type(msg) ~= "table" or msg.secret then return nil end
    if WHISPER[msg.chatType] then
        local who = partner(msg)
        local key = personKey(who)
        if not key then return nil end
        local label = string.match(who, "^([^%-]+)") or who
        return { key = "WH:" .. key, chatType = "WHISPER", person = key, label = label }
    end
    if BN_WHISPER[msg.chatType] then
        local tag = msg.bnTag or (bnTag and msg.bnSenderID and bnTag(msg.bnSenderID))
        if type(tag) ~= "string" or tag == "" then return nil end
        local label = string.match(tag, "^(.-)#") or tag
        return { key = "BN:" .. string.lower(tag), chatType = "BN_WHISPER", person = string.lower(tag), label = label }
    end
    if msg.chatType == "CHANNEL" then
        local base = TabState.ChannelBase(msg.channelName)
        if not base or base == "" then return nil end
        return { key = "CH:" .. string.lower(base), chatType = "CHANNEL", channel = base }
    end
    local t = baseType(msg.chatType)
    if not t then return nil end
    return { key = "CT:" .. t, chatType = t }
end

-- Predicado de um filtro criado pelo usuário.
function TabState.Predicate(spec, bnTag)
    if spec.chatType == "WHISPER" and spec.person then
        return function(msg)
            return WHISPER[msg.chatType] == true and personKey(partner(msg)) == spec.person
        end
    end
    if spec.chatType == "BN_WHISPER" and spec.person then
        return function(msg)
            if not BN_WHISPER[msg.chatType] then return false end
            local tag = msg.bnTag or (bnTag and msg.bnSenderID and bnTag(msg.bnSenderID))
            return type(tag) == "string" and string.lower(tag) == spec.person
        end
    end
    if spec.chatType == "CHANNEL" then
        local want = string.lower(spec.channel or "")
        return function(msg)
            local base = msg.chatType == "CHANNEL" and TabState.ChannelBase(msg.channelName)
            return base ~= nil and base ~= false and string.lower(base) == want
        end
    end
    return function(msg)
        return baseType(msg.chatType) == spec.chatType
    end
end
