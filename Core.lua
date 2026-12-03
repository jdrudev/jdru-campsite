--[[ Jdru Campsite: Core.lua

The shared table (ns), safe helpers and saved data. Every file gets ns as the
second value of "...".
]]

local addonName, ns = ...

ns.TITLE = "Jdru Campsite"
ns.TAGLINE = "Spots a nearby campfire and helps you rest at it."
ns.DESCRIPTION = "Shows when a campfire is near and sits you down with a click. The icon counts down to your camp buff."
ns.ADDON_ICON = "Interface\\Icons\\Spell_Fire_Fire" -- keep in step with the .toc IconTexture
ns.CHAT_PREFIX = "|cffffd100" .. ns.TITLE .. ":|r "

-- Saved per account. New settings go here; don't rename old ones, or players lose them.
local DEFAULTS = {
    mode = "nearby", -- "nearby": only near a campfire. "reminder": whenever Camp Benefits is missing
    sound = true,
    minimap = true,
    minimapAngle = 225, -- degrees around the minimap: bottom-left, the usual spot for addon buttons
    x = 0, y = -140, -- the icon, from the middle of the screen
}

---------------------------------------------------------------------------
-- Safe helpers
---------------------------------------------------------------------------
-- Register events safely. Registering an event Forever doesn't have is an error,
-- so unknown ones are skipped. Returns how many were registered. The combat log
-- is protected and that error can't be caught: never pass it.
function ns.RegisterEvents(frame, ...)
    local valid = C_EventUtils and C_EventUtils.IsEventValid
    local n = 0
    for i = 1, select("#", ...) do
        local e = select(i, ...)
        if valid then
            if valid(e) then frame:RegisterEvent(e); n = n + 1 end
        elseif pcall(frame.RegisterEvent, frame, e) then
            n = n + 1
        end
    end
    return n
end

-- The same for one unit's events: the game drops other units' events before they
-- reach Lua, which is far cheaper than filtering them.
-- (Reference copies: the new-wow-addon skill's template/Core.lua.)
function ns.RegisterUnitEvents(frame, unit, ...)
    local valid = C_EventUtils and C_EventUtils.IsEventValid
    local n = 0
    for i = 1, select("#", ...) do
        local e = select(i, ...)
        if (not valid or valid(e)) and pcall(frame.RegisterUnitEvent, frame, e, unit) then n = n + 1 end
    end
    return n
end

-- A value that's safe to compare or print: nil if the game keeps it secret
function ns.Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- Calls a game function that may be missing, fail or return a secret value.
-- Returns its first result, or nil.
function ns.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return ns.Plain(v)
end

function ns.Print(text) print(ns.CHAT_PREFIX .. text) end

---------------------------------------------------------------------------
-- Saved data. ns.db is nil until ADDON_LOADED: don't read it when a file loads.
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.RegisterEvents(ev, "ADDON_LOADED")
ev:SetScript("OnEvent", function(self, _, name)
    if name ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    JdruCampsiteDB = JdruCampsiteDB or {}
    ns.db = JdruCampsiteDB
    for k, v in pairs(DEFAULTS) do
        if ns.db[k] == nil then ns.db[k] = v end
    end
end)
