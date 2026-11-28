-- Ambiente mínimo para carregar os módulos puros fora do jogo.
-- Cada arquivo do addon é um chunk que recebe (addonName, ns), igual ao WoW.

local M = {}

-- Valores marcados como secretos pelo stub de issecretvalue.
-- Use M.secret("texto") para criar um valor "secreto" de teste.
local secrets = setmetatable({}, { __mode = "k" })

function M.secret(label)
    local v = setmetatable({ label = label }, {
        __tostring = function() error("tentou ler valor secreto") end,
        __concat = function() error("tentou concatenar valor secreto") end,
        __eq = function() error("tentou comparar valor secreto") end,
    })
    secrets[v] = true
    return v
end

function M.install_secret_stub()
    _G.issecretvalue = function(v) return secrets[v] == true end
end

function M.remove_secret_stub()
    _G.issecretvalue = nil
end

-- Carrega uma lista de arquivos do addon num namespace novo.
function M.load(files, ns)
    ns = ns or {}
    for _, path in ipairs(files) do
        local chunk = assert(loadfile(path))
        chunk("ChatBubbles", ns)
    end
    return ns
end


-- Módulos puros na ordem do .toc.
M.PURE = {
    "Core/Compat.lua", "Core/Config.lua", "Core/Themes.lua", "Model/Message.lua",
    "Model/MessageStore.lua", "Model/Timeline.lua", "Model/TabState.lua", "Model/History.lua", "UI/Fade.lua", "Ingest/LineCache.lua",
    "Ingest/AddMessageHook.lua", "Ingest/Events.lua", "Ingest/Recovery.lua", "Ingest/TestMessages.lua",
}

function M.load_pure()
    return M.load(M.PURE, { ReportError = function(e) error(e) end })
end

-- eventArgs no formato do cliente 16001 (n = 18).
function M.args(t)
    local a = { n = 18 }
    a[1] = t.text or ""
    a[2] = t.sender or ""
    a[3] = ""
    a[4] = t.channelString or ""
    a[5] = t.sender or ""
    a[6] = ""
    a[7] = 0
    a[8] = t.channelIndex or 0
    a[9] = t.channelBase or ""
    a[10] = 0
    a[11] = t.lineID
    a[12] = t.guid or ""
    a[13] = t.bnSenderID or 0
    for i = 14, 17 do a[i] = false end
    a[18] = {}
    return a
end

_G.WowEnv = M
_G.unpack = _G.unpack or table.unpack
return M
