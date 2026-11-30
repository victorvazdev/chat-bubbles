-- Ingest/Debug.lua
-- /mc debug: logs in the Log tab what ingestion received and decided (window,
-- event, lineID, kind, tab, where the arguments came from, drops).
--
-- Debug lines go STRAIGHT into the store, without going through the chat's
-- AddMessage: otherwise each debug line would produce another debug line.
-- They do not count as unread.

local _, ns = ...
local L = ns.L

function ns.Debug(text)
    if not (ns.db and ns.db.debug and ns.store) then return end
    local msg = ns.Message.FromPlain("|cff7f7f7f[debug]|r " .. text, 0.6, 0.6, 0.6, nil, time())
    msg.noUnread = true
    msg.debug = true
    ns.store:Add(msg)
end

function ns.ToggleDebug()
    ns.db.debug = not ns.db.debug
    ns.Print(ns.db.debug and L.DEBUG_ON or L.DEBUG_OFF)
end
