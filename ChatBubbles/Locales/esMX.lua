-- Locales/esMX.lua - Español (Latinoamérica): parte de esES, con los términos
-- del cliente latinoamericano.
local _, ns = ...
local t = {}
for k, v in pairs(ns.LocaleStrings.esES) do t[k] = v end
t.TYPE_HINT = "Presiona Enter para escribir"
t.LABEL_INSTANCE_CHAT = "Instancia"
t.LABEL_INSTANCE_CHAT_LEADER = "Líder de instancia"
t.LABEL_NPC = "PNJ"
t.SCROLLBOX_MISSING = "ScrollBox no disponible en este cliente: se usa la lista simple."
t.BTN_DEFAULTS = "Valores predeterminados"
ns.LocaleStrings.esMX = t
