-- Core/Compat.lua
-- Client detection, defensive wrappers, secret values and the combat queue.
-- The pure functions (IsSecret, AnySecret, Resolve) never touch frames and are
-- tested with busted; the rest only runs inside the game.

local _, ns = ...
local Compat = {}
ns.Compat = Compat

------------------------------------------------------------------------
-- Client
------------------------------------------------------------------------
Compat.FOREVER_MIN = 16000
Compat.FOREVER_MAX = 16999

function Compat.GetBuild()
    if type(GetBuildInfo) ~= "function" then return nil end
    local build = select(4, GetBuildInfo())
    if type(build) == "number" then return build end
    return nil
end

function Compat.IsForever()
    local build = Compat.GetBuild()
    return build ~= nil and build >= Compat.FOREVER_MIN and build <= Compat.FOREVER_MAX
end

------------------------------------------------------------------------
-- Secret values
-- issecretvalue is looked up on every call (not cached) so tests can swap
-- the stub, and so nothing breaks if the client lacks the function.
------------------------------------------------------------------------
function Compat.IsSecret(v)
    local check = _G.issecretvalue
    if type(check) ~= "function" then return false end
    return check(v) == true
end

-- true if any argument is secret. Uses select("#") so it does not
-- stop at the first nil.
function Compat.AnySecret(...)
    local n = select("#", ...)
    for i = 1, n do
        if Compat.IsSecret((select(i, ...))) then return true end
    end
    return false
end

-- Returns the value if it is not secret; otherwise returns fallback.
function Compat.Readable(v, fallback)
    if Compat.IsSecret(v) then return fallback end
    return v
end

------------------------------------------------------------------------
-- Defensive lookup of APIs that moved between versions
-- (e.g. ChatFrame_AddMessageEventFilter -> ChatFrameUtil.AddMessageEventFilter).
-- Resolve("ChatFrameUtil.OnHyperlinkShow", "ChatFrame_OnHyperlinkShow")
-- returns the first function that exists, or nil.
------------------------------------------------------------------------
local function lookup(path)
    local node = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(node) ~= "table" then return nil end
        node = node[part]
    end
    return node
end

function Compat.Resolve(...)
    for i = 1, select("#", ...) do
        local fn = lookup((select(i, ...)))
        if type(fn) == "function" then return fn end
    end
    return nil
end

------------------------------------------------------------------------
-- Combat: changes to protected frames wait in a queue until
-- PLAYER_REGEN_ENABLED. The key avoids queueing the same action twice.
------------------------------------------------------------------------
local queue, queueOrder = {}, {}

function Compat.InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

-- Runs now if possible; otherwise keeps it for after combat.
-- Returns true if it ran now.
function Compat.RunOutOfCombat(key, fn)
    if not Compat.InCombat() then
        fn()
        return true
    end
    if not queue[key] then queueOrder[#queueOrder + 1] = key end
    queue[key] = fn
    return false
end

function Compat.FlushCombatQueue()
    local order = queueOrder
    local pending = queue
    queue, queueOrder = {}, {}
    for i = 1, #order do
        local fn = pending[order[i]]
        if fn then
            local ok, err = pcall(fn)
            if not ok and ns.ReportError then ns.ReportError(err) end
        end
    end
end

if ns.RegisterEvent then
    ns.RegisterEvent("PLAYER_REGEN_ENABLED", Compat.FlushCombatQueue)
end

-- Does this XML template exist in this client?
function Compat.HasTemplate(name)
    local xml = _G.C_XMLUtil
    if type(xml) ~= "table" or type(xml.GetTemplateInfo) ~= "function" then return false end
    local ok, info = pcall(xml.GetTemplateInfo, name)
    return ok and info ~= nil
end

-- Protected frame? (regular chat frames are not, but we always check)
function Compat.IsProtected(frame)
    if not frame or type(frame.IsProtected) ~= "function" then return false end
    local protected = frame:IsProtected()
    return protected == true
end

-- Is another addon loaded? (C_AddOns on the modern client, a global on the old one)
function Compat.IsAddOnLoaded(name)
    local fn = Compat.Resolve("C_AddOns.IsAddOnLoaded", "IsAddOnLoaded")
    if not fn then return false end
    local ok, loaded = pcall(fn, name)
    return ok and loaded == true
end
