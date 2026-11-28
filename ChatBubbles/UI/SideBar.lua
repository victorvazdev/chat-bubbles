-- UI/SideBar.lua
-- Barra lateral à esquerda da janela com os botões que o chat da Blizzard
-- tem na lateral: Social (amigos online / convites rápidos), Canais e voz
-- (com surdo/mudo quando se está num canal de voz), texto-para-fala e o
-- menu do chat (emotes, idiomas, comandos).
--
-- Mesma técnica da caixa de digitação: os botões ORIGINAIS são
-- reparentados para a barra (SetParent/SetPoint, sem substituir scripts),
-- então contadores, menus e voz continuam com o código da Blizzard. Ao
-- voltar para o chat nativo (/cb native) ou desligar a opção, tudo volta
-- para o pai e a posição originais.

local _, ns = ...
local Compat, Config = ns.Compat, ns.Config

local SideBar = {}
ns.SideBar = SideBar

local WIDTH, PAD, GAP, OFFSET = 40, 6, 4, 4

-- De cima para baixo; o menu do chat fica embaixo, como no original.
local TOP_BUTTONS = {
    "QuickJoinToastButton",
    "ChatFrameChannelButton",
    "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton",
    "TextToSpeechButtonFrame",
}
local BOTTOM_BUTTONS = { "ChatFrameMenuButton" }

local bar
local owned = {}     -- botão -> { parent, points, strata, level } (na barra agora)
local originals = {} -- botão -> lugar original, capturado na primeira adoção
local hooked = {}
local attached = false
-- > 0 enquanto nós mesmos mexemos nos botões (os hooks ignoram). Contador
-- e não booleano: SetParent dispara OnShow, que pode reentrar no Layout.
local laying = 0

local function quietly(fn, ...)
    laying = laying + 1
    local ok, err = pcall(fn, ...)
    laying = laying - 1
    if not ok then ns.ReportError(err) end
end

function SideBar.Owns(frame)
    return attached and owned[frame] ~= nil
end

function SideBar.IsMouseOver()
    return bar ~= nil and bar:IsVisible() and bar:IsMouseOver()
end

function SideBar.Width()
    return WIDTH + OFFSET
end

local function each(fn)
    for _, list in ipairs({ TOP_BUTTONS, BOTTOM_BUTTONS }) do
        for _, name in ipairs(list) do
            local b = _G[name]
            if b then fn(b, name) end
        end
    end
end

-- Empilha os botões visíveis. Os de voz só aparecem num canal de voz
-- (a Blizzard faz Show/Hide neles), por isso o layout é refeito no OnShow.
function SideBar.Layout()
    if not attached or not bar then return end
    if Compat.InCombat() then
        Compat.RunOutOfCombat("sidebar-layout", SideBar.Layout)
        return
    end
    quietly(function()
    local y = -PAD
    for _, name in ipairs(TOP_BUTTONS) do
        local b = _G[name]
        if b and owned[b] then
            b:ClearAllPoints()
            b:SetPoint("TOP", bar, "TOP", 0, y)
            if b:IsShown() and (b:GetHeight() or 0) > 0 then
                y = y - b:GetHeight() - GAP
            end
        end
    end
    y = PAD
    for i = #BOTTOM_BUTTONS, 1, -1 do
        local b = _G[BOTTOM_BUTTONS[i]]
        if b and owned[b] then
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", bar, "BOTTOM", 0, y)
            if b:IsShown() then y = y + (b:GetHeight() or 0) + GAP end
        end
    end
    end)
end

local function installHooks(b)
    if hooked[b] then return end
    hooked[b] = true
    -- A Blizzard reposiciona/reparenta alguns desses botões (ex.: ao entrar
    -- num canal de voz); devolvemos à barra.
    hooksecurefunc(b, "SetParent", function(f, parent)
        if not attached or not owned[f] or laying > 0 or parent == bar then return end
        owned[f].parent = parent
        if not (Compat.IsProtected(f) and Compat.InCombat()) then
            quietly(f.SetParent, f, bar)
            SideBar.Layout()
        end
    end)
    local function reanchor(f)
        if attached and owned[f] and laying == 0 then SideBar.Layout() end
    end
    hooksecurefunc(b, "SetPoint", reanchor)
    hooksecurefunc(b, "SetAllPoints", reanchor)
    -- Enquanto o botão está na barra, ele fica visível e clicável mesmo que
    -- outro addon de chat tente apagá-lo (o EllesmereUI Chat faz SetAlpha(0)
    -- e EnableMouse(false) nesses botões).
    hooksecurefunc(b, "SetAlpha", function(f, a)
        if attached and owned[f] and laying == 0 and type(a) == "number" and a < 1 then
            quietly(f.SetAlpha, f, 1)
        end
    end)
    hooksecurefunc(b, "EnableMouse", function(f, on)
        if attached and owned[f] and laying == 0 and not on then
            quietly(f.EnableMouse, f, true)
        end
    end)
    b:HookScript("OnShow", function() if laying == 0 then SideBar.Layout() end end)
    b:HookScript("OnHide", function() if laying == 0 then SideBar.Layout() end end)
end

local function adopt(b)
    if owned[b] then return end
    if Compat.IsProtected(b) and Compat.InCombat() then
        Compat.RunOutOfCombat("sidebar-attach", SideBar.Attach)
        return
    end
    -- Se o chat nativo já tinha escondido o botão, o pai original está lá.
    local info = ns.NativeChat.Unstash(b)
    -- O lugar original é guardado só na primeira vez da sessão: nas
    -- seguintes o botão pode estar vindo de um ciclo anterior da barra.
    if not originals[b] then
        local points = {}
        for i = 1, b:GetNumPoints() do points[i] = { b:GetPoint(i) } end
        originals[b] = {
            parent = info and info.parent or b:GetParent(),
            strata = info and info.strata or b:GetFrameStrata(),
            level = info and info.level or b:GetFrameLevel(),
            points = points,
            alpha = b:GetAlpha(),
            mouse = b.IsMouseEnabled and b:IsMouseEnabled(),
            fixedStrata = b.HasFixedFrameStrata and b:HasFixedFrameStrata(),
            fixedLevel = b.HasFixedFrameLevel and b:HasFixedFrameLevel(),
        }
    end
    owned[b] = originals[b]
    installHooks(b)
    quietly(function()
        -- Outro addon de chat (ex.: EllesmereUI Chat) pode ter travado o
        -- estrato/nível, deixado o botão transparente ou sem clique.
        if b.SetFixedFrameStrata then b:SetFixedFrameStrata(false) end
        if b.SetFixedFrameLevel then b:SetFixedFrameLevel(false) end
        b:SetParent(bar)
        b:SetFrameStrata(bar:GetFrameStrata())
        b:SetFrameLevel(bar:GetFrameLevel() + 2)
        b:SetAlpha(1)
        b:EnableMouse(true)
    end)
end

local function release(b, info)
    if Compat.IsProtected(b) and Compat.InCombat() then
        Compat.RunOutOfCombat("sidebar-detach", SideBar.Detach)
        return false
    end
    quietly(function()
        b:SetParent(info.parent or UIParent)
        if info.strata then b:SetFrameStrata(info.strata) end
        if info.level then b:SetFrameLevel(info.level) end
        b:ClearAllPoints()
        for _, p in ipairs(info.points) do pcall(b.SetPoint, b, unpack(p)) end
        if info.alpha then b:SetAlpha(info.alpha) end
        if info.mouse ~= nil then b:EnableMouse(info.mouse) end
        if info.fixedStrata and b.SetFixedFrameStrata then b:SetFixedFrameStrata(true) end
        if info.fixedLevel and b.SetFixedFrameLevel then b:SetFixedFrameLevel(true) end
    end)
    return true
end

local function create()
    local main = ns.MainFrame.Get()
    local C = Config.COLORS
    bar = CreateFrame("Frame", ns.GlobalName("SideBar"), main)
    bar:SetWidth(WIDTH)
    -- da borda de cima da janela (abaixo das abas) até a base
    bar:SetPoint("TOPRIGHT", main, "TOPLEFT", -OFFSET, ns.MainFrame.PanelTop())
    bar:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -OFFSET, 0)
    ns.MainFrame.RoundedBox(bar,
        { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha },
        C.frameBorder)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", ns.MainFrame.StartMove)
    bar:SetScript("OnDragStop", ns.MainFrame.StopMove)
    bar:Hide()
end

function SideBar.ApplyAppearance()
    if not bar then return end
    local C = Config.COLORS
    ns.Rows.Paint(bar.cbFill, { C.frameBg[1], C.frameBg[2], C.frameBg[3], ns.db.appearance.bgAlpha })
    ns.Rows.Paint(bar.cbBorder, C.frameBorder)
    -- alinhada ao topo do fundo da janela (muda com o tema)
    local main = ns.MainFrame.Get()
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", main, "TOPLEFT", -OFFSET, ns.MainFrame.PanelTop())
    bar:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -OFFSET, 0)
end

ns.On("THEME_CHANGED", function() SideBar.ApplyAppearance() end)

function SideBar.Attach()
    if not ns.db.sideBar then return end
    if not bar then create() end
    attached = true
    each(adopt)
    bar:Show()
    ns.MainFrame.SetLeftClamp(SideBar.Width())
    SideBar.Layout()
end

function SideBar.Detach()
    if not attached and not next(owned) then return end
    -- Desliga antes de devolver: devolver um botão dispara OnShow/SetPoint,
    -- e com a barra ainda "ativa" os hooks o prenderiam de volta nela.
    attached = false
    if bar then bar:Hide() end
    ns.MainFrame.SetLeftClamp(0)
    local list = {}
    for b, info in pairs(owned) do list[#list + 1] = { b, info } end
    for _, e in ipairs(list) do
        if release(e[1], e[2]) then owned[e[1]] = nil end
    end
    -- algum protegido em combate fica em `owned`; release já agendou outro
    -- Detach para depois do combate
end

-- Opção ligada/desligada na janela de opções.
function SideBar.Apply()
    if not ns.NativeChat.IsHidden() then return end
    if ns.db.sideBar then
        SideBar.Attach()
    else
        SideBar.Detach()
        ns.NativeChat.Apply()   -- os botões voltam a ficar escondidos
    end
end

-- Só existe no modo do addon: com o chat nativo à mostra, os botões ficam
-- no lugar deles.
ns.On("NATIVE_TOGGLED", function(nativeShown)
    if nativeShown then SideBar.Detach() else SideBar.Attach() end
end)
