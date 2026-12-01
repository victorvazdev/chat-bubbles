-- UI/Fade.lua
-- Idle fade (optional, off by default): with no interaction for
-- `fadeDelay` seconds, the frame goes to `fadeAlpha`. It goes back to 100% with the
-- mouse over it, the input box open or a new message.
--
-- Return to General (optional, off by default): after `returnDelay` minutes
-- without the user touching the chat (mouse over it, typing, sending a
-- message), another tab goes back to General. Incoming messages do not
-- count as activity, so a busy chat still returns.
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

-- Should the chat go back to General now?
-- opts: { enabled, delay (minutes) }; lastUser: time of the last interaction.
function Fade.ShouldReturn(now, lastUser, opts, activeTab, engaged)
    if not opts.enabled or engaged then return false end
    if activeTab == nil or activeTab == "GERAL" then return false end
    return now - lastUser >= (tonumber(opts.delay) or 5) * 60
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
    local RETURN_CHECK = 1
    local frame, driver, returnTicker
    local lastActive = 0
    local lastUser = 0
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

    local function checkReturn()
        local db = ns.db
        local isEngaged = engaged()
        if isEngaged then lastUser = GetTime() end
        local opts = { enabled = db.returnToGeneral, delay = db.returnDelay }
        if Fade.ShouldReturn(GetTime(), lastUser, opts, ns.store and ns.store.activeTab, isEngaged)
            and db.hideNative ~= false and ns.Tabs and ns.Tabs.Select then
            lastUser = GetTime()
            ns.Tabs.Select("GERAL")
        end
    end

    function Fade.Apply()
        if not frame then return end
        Fade.Touch()
        lastUser = GetTime()
        driver:SetScript("OnUpdate", onUpdate)
        -- The return check runs once per second, only with the option on.
        if ns.db.returnToGeneral and not returnTicker and C_Timer and C_Timer.NewTicker then
            returnTicker = C_Timer.NewTicker(RETURN_CHECK, checkReturn)
        elseif not ns.db.returnToGeneral and returnTicker then
            returnTicker:Cancel()
            returnTicker = nil
        end
    end

    ns.On("ENABLE", function()
        frame = ns.MainFrame.Get()
        driver = CreateFrame("Frame", nil, frame)
        lastActive = GetTime()
        Fade.Apply()
    end)

    ns.On("MESSAGE_ADDED", function(msg)
        if frame and not msg.debug then Fade.Touch() end
        -- Sending a message is activity for the return to General.
        if msg.isSelf and not msg.test and not msg.restored then lastUser = GetTime() end
    end)
end
