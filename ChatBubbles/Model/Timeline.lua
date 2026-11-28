-- Model/Timeline.lua
-- Transforma a sequência de mensagens de uma aba na lista de ITENS exibidos:
-- separadores de data + mensagens, com a marca de agrupamento ("continued":
-- balão colado no anterior, sem nome). Lua pura.
--
-- Item de data:     { kind = "DATE", time = epoch, day = "AAAAMMDD" }
-- Item de mensagem: { kind = msg.kind, msg = msg, continued = bool }
--
-- O rótulo ("Hoje", "Ontem", data) NÃO é guardado no item: é calculado na
-- hora de desenhar, para continuar certo depois da meia-noite.

local _, ns = ...
local Config, Message = ns.Config, ns.Message

local Timeline = {}
ns.Timeline = Timeline

Timeline.DATE = "DATE"

-- `date` existe no WoW (alias de os.date); nos testes usamos os.date.
local dateFn = _G.date or (os and os.date)

function Timeline.DayKey(t)
    return dateFn("%Y%m%d", t)
end

-- filter: predicado de uma visão (filtro criado pelo usuário), ou nil.
function Timeline.New(tab, filter)
    return { tab = tab or "GERAL", filter = filter, lastMsg = nil, lastDay = nil, count = 0 }
end

-- A mensagem aparece nesta aba?
function Timeline.Accepts(state, msg)
    if state.tab == "GERAL" then return true end
    if state.filter then
        local ok, yes = pcall(state.filter, msg)
        return ok and yes == true
    end
    return msg.tab == state.tab
end

-- Itens novos para uma mensagem (0, 1 ou 2: data + mensagem).
function Timeline.Append(state, msg)
    if not Timeline.Accepts(state, msg) then return {} end
    local out = {}
    local day = msg.time and Timeline.DayKey(msg.time) or state.lastDay
    local newDay = day ~= state.lastDay
    if newDay and day then
        out[#out + 1] = { kind = Timeline.DATE, time = msg.time, day = day }
    end
    out[#out + 1] = {
        kind = msg.kind,
        msg = msg,
        continued = (not newDay) and Message.CanGroup(state.lastMsg, msg, Config.GROUP_WINDOW),
        -- tipo do item logo acima (para o espaçamento entre tipos diferentes)
        prevKind = (newDay and day) and Timeline.DATE or (state.lastMsg and state.lastMsg.kind) or nil,
    }
    state.lastMsg = msg
    state.lastDay = day
    state.count = state.count + #out
    return out
end

-- Lista completa de uma aba a partir do store.
function Timeline.Build(store, tab)
    local state = Timeline.New(tab, store.Filter and store:Filter(tab) or nil)
    local items = {}
    local iterTab = (tab == "GERAL") and "GERAL" or tab
    for _, msg in store:Iterate(iterTab) do
        local new = Timeline.Append(state, msg)
        for i = 1, #new do items[#items + 1] = new[i] end
    end
    return items, state
end

-- Rótulo do separador. now = epoch atual; labels = { today, yesterday, fmt }.
function Timeline.DayLabel(t, now, labels)
    local key = Timeline.DayKey(t)
    if key == Timeline.DayKey(now) then return labels.today end
    if key == Timeline.DayKey(now - 86400) then return labels.yesterday end
    return dateFn(labels.fmt, t)
end
