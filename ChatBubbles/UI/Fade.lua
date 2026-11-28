-- UI/Fade.lua
-- Idle fade (optional, off by default): with no interaction for
-- `fadeDelay` seconds, the frame goes to `fadeAlpha`. It goes back to 100% with the
-- mouse over it, the input box open or a new message.
--
-- We use our own OnUpdate, not UIFrameFadeIn/Out: those Blizzard
-- functions keep frames in a shared global table, and touching it
-- from an addon is a known source of taint.
-- Fade.Target is pure Lua (tested); the rest only runs in game.

local _, ns = ...

local Fade = {}
ns.Fade = Fade

-- Desired alpha right now.
-- opts: { enabled, alpha, delay }; engaged: mouse over it / typing.
function Fade.Target(now, lastActive, opts, engaged)
    if not opts.enabled or engaged then return 1 end
    if now - lastActive < opts.delay then return 1 end
    return opts.alpha
end

-- One animation step toward the target (speed = alpha per second).
function Fade.Step(current, target, elapsed, speed)
    local delta = speed * elapsed
    if current < target then return math.min(target, current + delta) end
    if current > target then return math.max(target, current - delta) end
    return current
end

------------------------------------------------------------------------
-- In game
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
        -- Off and already opaque: stops running until the option changes.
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
