-- UI/NativeChat.lua
-- Esconde e restaura o chat nativo sem destruí-lo.
--
-- Técnica: reparentar os frames para um "hider" (frame sempre oculto).
--   * Não chamamos Hide(): a Blizzard chama Show() nos chat frames e abas em
--     vários pontos (dock, abas, janelas temporárias de sussurro); brigar com
--     isso exige hook em Show e gera loops Show/Hide.
--   * Não usamos só alpha 0: o frame continua recebendo mouse (hyperlinks
--     invisíveis clicáveis) e o fade das abas da Blizzard mexe no alpha.
--   * Com o pai oculto, IsShown() continua true para o código da Blizzard,
--     IsVisible() fica false, nada é desenhado nem recebe clique. Eventos e
--     AddMessage continuam funcionando normalmente (o histórico fica no frame).
--   * SetParent não substitui nenhuma função da Blizzard, então não espalha
--     taint em código seguro. Frames protegidos (se houver) vão pela fila de
--     combate. Restaurar é só devolver o pai original: funciona sem /reload.

local _, ns = ...
local Compat = ns.Compat
local L = ns.L

local NativeChat = {}
ns.NativeChat = NativeChat

local hider = CreateFrame("Frame", nil, UIParent)
hider:Hide()

local saved = {}        -- frame -> { parent, strata, level }
local hooked = {}       -- frame -> true (hook de SetParent já instalado)
local active = false    -- chat nativo escondido?
local restoring = false

-- Frames fixos, fora dos ChatFrameN.
local STATIC_FRAMES = {
    "GeneralDockManager",
    "GeneralDockManagerOverflowButton",
    "ChatFrameMenuButton",
    "ChatFrameChannelButton",
    "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton",
    "QuickJoinToastButton",
    "TextToSpeechButtonFrame",
    "CombatLogQuickButtonFrame_Custom",
}

-- Frames de cada janela de chat. A EditBox é tratada por UI/EditBox.lua.
local PER_WINDOW_SUFFIXES = { "", "Tab", "ButtonFrame" }

local function stash(frame)
    if not frame or saved[frame] or frame == hider then return end
    if ns.EditBox and ns.EditBox.IsManaged(frame) then return end
    if ns.SideBar and ns.SideBar.Owns(frame) then return end
    if ns.CombatLog and ns.CombatLog.Owns(frame) then return end
    if Compat.IsProtected(frame) and Compat.InCombat() then
        Compat.RunOutOfCombat("native-hide", NativeChat.Apply)
        return
    end
    saved[frame] = {
        parent = frame:GetParent(),
        strata = frame:GetFrameStrata(),
        level = frame:GetFrameLevel(),
    }
    frame:SetParent(hider)

    -- Se alguém (Blizzard ou addon) reparentar o frame enquanto estamos
    -- ativos, guardamos o novo pai e devolvemos o frame ao hider.
    if not hooked[frame] then
        hooked[frame] = true
        hooksecurefunc(frame, "SetParent", function(f, parent)
            if not active or restoring or parent == hider then return end
            if ns.SideBar and ns.SideBar.Owns(f) then return end
            if ns.CombatLog and ns.CombatLog.Owns(f) then return end
            if saved[f] then saved[f].parent = parent end
            if not (Compat.IsProtected(f) and Compat.InCombat()) then
                f:SetParent(hider)
            end
        end)
    end
end

-- Lista dos nomes de janelas de chat existentes agora (inclui as temporárias
-- de sussurro, que ficam além de NUM_CHAT_WINDOWS).
local function chatFrameNames()
    local names, seen = {}, {}
    local n = tonumber(NUM_CHAT_WINDOWS) or 10
    for i = 1, n do
        local name = "ChatFrame" .. i
        names[#names + 1] = name
        seen[name] = true
    end
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do
            if type(name) == "string" and not seen[name] then
                names[#names + 1] = name
                seen[name] = true
            end
        end
    end
    return names
end

-- Esconde tudo o que existe agora. Pode ser chamado várias vezes.
function NativeChat.Apply()
    if not active then return end
    for _, name in ipairs(STATIC_FRAMES) do
        stash(_G[name])
    end
    for _, base in ipairs(chatFrameNames()) do
        for _, suffix in ipairs(PER_WINDOW_SUFFIXES) do
            stash(_G[base .. suffix])
        end
    end
end

function NativeChat.Hide()
    active = true
    NativeChat.Apply()
end

function NativeChat.Restore()
    active = false
    if Compat.InCombat() then
        -- Restaurar não depende do hider estar ativo; tentamos agora e
        -- deixamos os protegidos para depois.
        Compat.RunOutOfCombat("native-restore", function()
            if not active then NativeChat.Restore() end
        end)
    end
    restoring = true
    for frame, info in pairs(saved) do
        if not (Compat.IsProtected(frame) and Compat.InCombat()) then
            frame:SetParent(info.parent or UIParent)
            if info.strata then frame:SetFrameStrata(info.strata) end
            if info.level then frame:SetFrameLevel(info.level) end
            saved[frame] = nil
        end
    end
    restoring = false
    -- Pede ao dock para refazer o layout das abas, se a função existir.
    local dockUpdate = Compat.Resolve("FCF_DockUpdate")
    if dockUpdate then pcall(dockUpdate) end
end

-- Entrega um frame escondido para outro módulo (a barra lateral): devolve
-- o pai/estrato originais e esquece o frame, sem reparentar.
function NativeChat.Unstash(frame)
    local info = saved[frame]
    saved[frame] = nil
    return info
end

function NativeChat.IsHidden()
    return active
end

-- /cb native: alterna e persiste a escolha.
function NativeChat.Toggle()
    local db = ns.db
    db.hideNative = not db.hideNative
    NativeChat.SetEnabled(db.hideNative)
    ns.Print(db.hideNative and L.NATIVE_HIDDEN or L.NATIVE_SHOWN)
end

-- Liga/desliga o addon inteiro (nosso frame + EditBox + chat nativo).
function NativeChat.SetEnabled(enabled)
    if enabled then
        ns.EditBox.Attach()
        NativeChat.Hide()
        ns.MainFrame.Show()
    else
        ns.EditBox.Detach()
        NativeChat.Restore()
        ns.MainFrame.Hide()
    end
    ns.Fire("NATIVE_TOGGLED", not enabled)
end

-- Janelas novas (sussurro temporário, "Nova janela") são criadas depois do
-- login: escondemos assim que a Blizzard termina de montá-las.
local function hookWindowCreation()
    for _, fname in ipairs({ "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow", "FCF_DockFrame" }) do
        if type(_G[fname]) == "function" then
            hooksecurefunc(fname, function()
                if active then NativeChat.Apply() end
            end)
        end
    end
end

-- Outros addons que também substituem o chat. Com dois ativos, os dois
-- aparecem; avisamos uma vez (por SavedVariables) como ficar com um só.
local OTHER_CHATS = {
    { addon = "EllesmereUIChat", key = "NOTICE_ELLESMERE" },
}

local function noticeOtherChats()
    if not ns.db.hideNative then return end
    ns.db.notices = ns.db.notices or {}
    for _, other in ipairs(OTHER_CHATS) do
        if not ns.db.notices[other.addon] and Compat.IsAddOnLoaded(other.addon) then
            ns.db.notices[other.addon] = true
            ns.Print(L[other.key])
        end
    end
end

ns.On("ENABLE", function()
    hookWindowCreation()
    NativeChat.SetEnabled(ns.db.hideNative)
    C_Timer.After(3, noticeOtherChats)
end)
