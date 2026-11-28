-- Model/MessageStore.lua
-- Lista única de mensagens, com índice por aba, limite de histórico e
-- contagem de não lidas. Lua pura.
--
-- As mensagens ficam em items[id], com ids crescentes. Remover as mais
-- antigas é só avançar `first` (O(1) por mensagem, sem table.remove).
-- Cada aba guarda os ids dela numa fila com head/tail explícitos (o operador
-- # não é confiável em tabelas com buracos no começo).
-- GERAL não tem índice: é a lista inteira.
--
-- Visões (filtros criados pelo usuário, ex.: só o canal Comércio) são
-- índices como os das abas, mas a mensagem entra pelo predicado da visão,
-- não pelo campo msg.tab. Uma mensagem pode estar numa aba e em várias
-- visões ao mesmo tempo.

local _, ns = ...
local Config = ns.Config

local MessageStore = {}
MessageStore.__index = MessageStore
ns.MessageStore = MessageStore

local ALL = "GERAL"

function MessageStore.New(opts)
    opts = opts or {}
    local self = setmetatable({
        items = {},
        first = 1,
        nextId = 1,
        limit = opts.limit or 2000,
        -- Folga: só corta quando passa de limit + trimSlack, e aí volta a
        -- limit de uma vez. Assim a lista na tela é refeita a cada
        -- `trimSlack` mensagens, não a cada mensagem.
        trimSlack = opts.trimSlack or 0,
        activeTab = opts.activeTab or ALL,
        tabs = {},
        unread = {},
        views = {},              -- chave -> predicado(msg)
        onAdd = opts.onAdd,      -- function(msg)
        onTrim = opts.onTrim,    -- function(removedCount)
    }, MessageStore)
    for _, tab in ipairs(Config.TABS) do
        if tab ~= ALL then
            self.tabs[tab] = { ids = {}, head = 1, tail = 0 }
            self.unread[tab] = 0
        end
    end
    return self
end

function MessageStore:Add(msg)
    local id = self.nextId
    self.nextId = id + 1
    msg.id = id
    self.items[id] = msg

    local index = msg.tab and not self.views[msg.tab] and self.tabs[msg.tab]
    if index then self:Push(msg.tab, msg) end
    for key, accepts in pairs(self.views) do
        local ok, yes = pcall(accepts, msg)
        if ok and yes then self:Push(key, msg) end
    end

    local removed = self:Trim()
    if self.onAdd then self.onAdd(msg) end
    if removed > 0 and self.onTrim then self.onTrim(removed) end
    return msg
end

-- Põe a mensagem no índice da aba/visão e conta como não lida.
function MessageStore:Push(tab, msg)
    local index = self.tabs[tab]
    index.tail = index.tail + 1
    index.ids[index.tail] = msg.id
    -- Não lida: fora da aba ativa; nunca as minhas mensagens nem as de debug.
    if tab ~= self.activeTab and not msg.isSelf and not msg.noUnread then
        self.unread[tab] = self.unread[tab] + 1
    end
end

-- Cria uma visão e já indexa as mensagens existentes (sem contar como não
-- lidas). Recriar com a mesma chave troca o predicado.
function MessageStore:AddView(key, accepts)
    self.views[key] = accepts
    local index = { ids = {}, head = 1, tail = 0 }
    self.tabs[key] = index
    self.unread[key] = 0
    for id = self.first, self.nextId - 1 do
        local msg = self.items[id]
        if msg then
            local ok, yes = pcall(accepts, msg)
            if ok and yes then
                index.tail = index.tail + 1
                index.ids[index.tail] = id
            end
        end
    end
end

function MessageStore:RemoveView(key)
    self.views[key] = nil
    self.tabs[key] = nil
    self.unread[key] = nil
    if self.activeTab == key then self.activeTab = ALL end
end

-- Predicado da visão (nil para abas comuns).
function MessageStore:Filter(tab)
    return self.views[tab]
end

-- Aplica o limite de histórico. Retorna quantas mensagens saíram.
function MessageStore:Trim()
    local removed = 0
    if (self.nextId - self.first) <= self.limit + self.trimSlack then return 0 end
    while (self.nextId - self.first) > self.limit do
        self.items[self.first] = nil
        self.first = self.first + 1
        removed = removed + 1
    end
    if removed > 0 then
        for tab, index in pairs(self.tabs) do
            while index.head <= index.tail and index.ids[index.head] < self.first do
                index.ids[index.head] = nil
                index.head = index.head + 1
            end
            -- Não lidas nunca passam do que ainda existe na aba.
            local count = index.tail - index.head + 1
            if self.unread[tab] > count then self.unread[tab] = count end
        end
    end
    return removed
end

function MessageStore:SetLimit(limit)
    self.limit = limit
    local removed = self:Trim()
    if removed > 0 and self.onTrim then self.onTrim(removed) end
end

function MessageStore:Count(tab)
    if tab == nil or tab == ALL then return self.nextId - self.first end
    local index = self.tabs[tab]
    if not index then return 0 end
    return index.tail - index.head + 1
end

-- i-ésima mensagem visível na aba (1 = mais antiga).
function MessageStore:Get(tab, i)
    if tab == nil or tab == ALL then
        return self.items[self.first + i - 1]
    end
    local index = self.tabs[tab]
    if not index then return nil end
    local id = index.ids[index.head + i - 1]
    return id and self.items[id] or nil
end

function MessageStore:Last(tab)
    return self:Get(tab, self:Count(tab))
end

-- Iterador na ordem de chegada: for i, msg in store:Iterate("GUILDA") do
function MessageStore:Iterate(tab)
    local i, n = 0, self:Count(tab)
    return function()
        i = i + 1
        if i <= n then return i, self:Get(tab, i) end
    end
end

function MessageStore:SetActiveTab(tab)
    self.activeTab = tab
    if self.unread[tab] then self.unread[tab] = 0 end
end

-- Zera as não lidas de todas as abas (rolou a Geral ou enviou mensagem).
function MessageStore:ClearUnread()
    for tab in pairs(self.unread) do self.unread[tab] = 0 end
end

function MessageStore:Unread(tab)
    if tab == ALL or tab == self.activeTab then return 0 end
    return self.unread[tab] or 0
end

function MessageStore:Clear()
    self.items = {}
    self.first = self.nextId
    for tab, index in pairs(self.tabs) do
        index.ids, index.head, index.tail = {}, 1, 0
        self.unread[tab] = 0
    end
end

-- No jogo: um store só, criado quando as SavedVariables ficam prontas.
-- Os outros módulos ouvem MESSAGE_ADDED / MESSAGES_TRIMMED.
if ns.On then
    ns.On("DB_READY", function(db)
        ns.store = MessageStore.New({
            limit = db.historyLimit,
            trimSlack = 100,
            activeTab = db.activeTab,
            onAdd = function(msg) ns.Fire("MESSAGE_ADDED", msg) end,
            onTrim = function(n) ns.Fire("MESSAGES_TRIMMED", n) end,
        })
    end)
end
