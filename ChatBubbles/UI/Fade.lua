-- UI/Fade.lua
-- Fade de inatividade (opcional, desligado por padrão): sem interação por
-- `fadeDelay` segundos, o frame vai para `fadeAlpha`. Volta a 100% com o
-- mouse em cima, a caixa de digitação aberta ou uma mensagem nova.
--
-- Usamos um OnUpdate próprio, não UIFrameFadeIn/Out: essas funções da
-- Blizzard guardam os frames numa tabela global compartilhada, e mexer nela
-- a partir de addon é uma fonte conhecida de taint.
-- Fade.Target é Lua pura (testada); o resto só roda no jogo.

local _, ns = ...

local Fade = {}
ns.Fade = Fade

-- Alpha desejado agora.
-- opts: { enabled, alpha, delay }; engaged: mouse em cima / digitando.
function Fade.Target(now, lastActive, opts, engaged)
    if not opts.enabled or engaged then return 1 end
    if now - lastActive < opts.delay then return 1 end
    return opts.alpha
end

-- Um passo da animação em direção ao alvo (velocidade = alpha por segundo).
function Fade.Step(current, target, elapsed, speed)
    local delta = speed * elapsed
    if current < target then return math.min(target, current + delta) end
    if current > target then return math.max(target, current - delta) end
    return current
end

------------------------------------------------------------------------
-- No jogo
------------------------------------------------------------------------
if ns.On then
    local FADE_OUT_SPEED, FADE_IN_SPEED = 1.5, 6
    local CHECK_EVERY = 0.1
    local frame, driver
    local lastActive = 0
    local acc = 0

    function Fade.Touch()
        lastActive = GetTime()
    end

    local function engaged()
        if frame:IsMouseOver() then return true end
        if ns.SideBar.IsMouseOver() then return true end
        local eb = _G.ChatFrame1EditBox
        return eb ~= nil and eb:IsVisible() and eb:HasFocus()
    end

    local function onUpdate(_, elapsed)
        acc = acc + elapsed
        if acc < CHECK_EVERY then return end
        local db = ns.db
        local opts = { enabled = db.fadeWhenIdle, alpha = db.fadeAlpha, delay = db.fadeDelay }
        local isEngaged = engaged()
        if isEngaged then lastActive = GetTime() end
        local target = Fade.Target(GetTime(), lastActive, opts, isEngaged)
        local current = frame:GetAlpha()
        local speed = target > current and FADE_IN_SPEED or FADE_OUT_SPEED
        local new = Fade.Step(current, target, acc, speed)
        if new ~= current then frame:SetAlpha(new) end
        acc = 0
        -- Desligado e já opaco: para de rodar até a opção mudar.
        if not db.fadeWhenIdle and new >= 1 then driver:SetScript("OnUpdate", nil) end
    end

    function Fade.Apply()
        if not frame then return end
        Fade.Touch()
        driver:SetScript("OnUpdate", onUpdate)
    end

    ns.On("ENABLE", function()
        frame = ns.MainFrame.Get()
        driver = CreateFrame("Frame", nil, frame)
        lastActive = GetTime()
        Fade.Apply()
    end)

    ns.On("MESSAGE_ADDED", function(msg)
        if frame and not msg.debug then Fade.Touch() end
    end)
end
