-- Ingest/LineCache.lua
-- Memória curta usada na ingestão. Lua pura, com tamanho limitado (anéis).
--
--  * pending: argumentos JÁ FILTRADOS que o filtro observador viu, por
--    lineID. O hook de AddMessage retira daqui ao exibir a linha. Se um filtro
--    descartar a mensagem, o AddMessage nunca chega e a entrada sai do anel.
--  * seen: lineIDs já transformados em mensagem. A mesma linha passa pelo
--    AddMessage de cada janela que a exibe; só a primeira conta.
--  * recentText: linhas sem lineID (print de addons) vistas há pouco, para
--    descartar a cópia da mesma linha em outra janela.

local _, ns = ...

local LineCache = {}
LineCache.__index = LineCache
ns.LineCache = LineCache

-- Anel de chaves: ao passar do tamanho, a chave mais antiga sai de `map`.
local function newRing(size)
    return { size = size, pos = 0, keys = {} }
end

local function ringPush(ring, map, key)
    ring.pos = ring.pos % ring.size + 1
    local old = ring.keys[ring.pos]
    if old ~= nil and old ~= key then map[old] = nil end
    ring.keys[ring.pos] = key
end

function LineCache.New(size)
    size = size or 512
    return setmetatable({
        pending = {}, pendingRing = newRing(size),
        seen = {}, seenRing = newRing(size),
        recentText = {}, textRing = newRing(size),
    }, LineCache)
end

-- Guarda os argumentos filtrados de um lineID. O mesmo lineID pode chegar
-- uma vez por janela que tem o evento registrado: sobrescreve sem duplicar
-- no anel.
function LineCache:PutArgs(lineID, event, args)
    if self.pending[lineID] == nil then ringPush(self.pendingRing, self.pending, lineID) end
    self.pending[lineID] = { event = event, args = args }
end

-- Retira os argumentos (uma vez só). Confere o evento por segurança.
function LineCache:TakeArgs(lineID, event)
    local entry = self.pending[lineID]
    if not entry or entry.event ~= event then return nil end
    self.pending[lineID] = nil
    return entry.args
end

-- true na primeira vez que o lineID aparece; false nas repetições.
function LineCache:MarkSeen(lineID)
    if self.seen[lineID] then return false end
    self.seen[lineID] = true
    ringPush(self.seenRing, self.seen, lineID)
    return true
end

-- true se o mesmo texto veio de OUTRA janela há no máximo `window` segundos.
-- A mesma janela repetindo o texto é intencional (ex.: addon que imprime
-- duas vezes) e não é descartada.
function LineCache:IsTextDuplicate(text, frameKey, now, window)
    local entry = self.recentText[text]
    if entry and entry.frame ~= frameKey and now - entry.time <= window then
        return true
    end
    if not entry then ringPush(self.textRing, self.recentText, text) end
    self.recentText[text] = { frame = frameKey, time = now }
    return false
end
