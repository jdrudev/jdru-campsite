--[[ Jdru Campsite: Icon.lua

Reads the campfire auras and shows the icon: a secure button that sits you down.
It's protected, so it's only changed out of combat. A second, plain frame stands
in for it in Edit Mode and for the test in the options.
]]

local _, ns = ...

local CAMPFIRE_NEARBY = 1283391
local CAMP_BENEFITS = 1229741
local WELCOMING_CAMPFIRE = { 1229739, 1289723 } -- a player's fire, an NPC's fire

local SIZE = 48
local TEST_SECONDS = 10
local SOUND_GAP = 30 -- seconds away from a fire before the sound can play again

local button, mover
local editing, testing = false, false
local wanted, lastWanted = false, nil
local shownExpiry

---------------------------------------------------------------------------
-- Auras
---------------------------------------------------------------------------
local function Aura(id)
    local aura = C_UnitAuras and ns.Call(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if type(aura) ~= "table" then return nil end
    if canaccesstable and not canaccesstable(aura) then return nil end
    return aura
end

local function AurasAreSecret()
    return C_Secrets ~= nil and ns.Call(C_Secrets.ShouldAurasBeSecret) == true
end

-- Near a fire, has Camp Benefits, and the sitting buff's start and length (nil
-- if it isn't running)
local function Read()
    local near = Aura(CAMPFIRE_NEARBY) ~= nil
    local benefits = Aura(CAMP_BENEFITS) ~= nil
    for _, id in ipairs(WELCOMING_CAMPFIRE) do
        local aura = Aura(id)
        if aura then
            near = true
            local expiry, length = ns.Plain(aura.expirationTime), ns.Plain(aura.duration)
            if expiry and length and length > 0 then
                return near, benefits, expiry - length, length
            end
        end
    end
    return near, benefits
end

-- Places and moments where the icon is of no use
local function IsAway()
    return ns.Call(IsInInstance) == true
        or ns.Call(UnitIsDeadOrGhost, "player") == true
        or ns.Call(UnitOnTaxi, "player") == true
end

---------------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------------
local function PlayAlert()
    PlaySound((SOUNDKIT and SOUNDKIT.MAP_PING) or 3175, "Master")
end

local function SetSweep(start, length)
    if not start then
        if shownExpiry then
            shownExpiry = nil
            button.cooldown:Clear()
        end
    elseif shownExpiry ~= start + length then
        shownExpiry = start + length
        button.cooldown:SetCooldown(start, length)
    end
end

-- A grey icon is only a reminder, so clicking it does nothing
local function SetLit(lit)
    button.texture:SetDesaturated(not lit)
    button.texture:SetAlpha(lit and 1 or 0.6)
    button:SetAttribute("type", lit and "macro" or nil)
    button.lit = lit
end

local function HideIcon()
    SetSweep(nil)
    button:Hide()
end

function ns.Refresh()
    if not button or InCombatLockdown() then return end
    mover:SetShown(editing or testing)
    mover.label:SetShown(editing)
    mover.selection:SetShown(editing)
    mover:EnableMouse(editing)

    -- Edit Mode swaps in made-up auras, so nothing is read while it's open
    if editing or AurasAreSecret() then return HideIcon() end

    local near, benefits, start, length = Read()
    local away = IsAway()
    local now = GetTime()
    local was = wanted
    wanted = near and not benefits and not away
    if wanted and not was and ns.db.sound and (not lastWanted or now - lastWanted > SOUND_GAP) then
        PlayAlert()
    end
    if wanted or was then lastWanted = now end

    if testing or away or benefits or not (near or ns.db.mode == "reminder") then return HideIcon() end
    SetLit(near)
    SetSweep(start, length)
    button:Show()
end

-- Aura updates come in bursts and for every unit, so look once per burst. The
-- unit they name can be secret: don't read it.
local queued = false
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.1, function()
        queued = false
        ns.Refresh()
    end)
end

---------------------------------------------------------------------------
-- Moving it in Edit Mode, and the test
---------------------------------------------------------------------------
local function Place()
    mover:ClearAllPoints()
    mover:SetPoint("CENTER", UIParent, "CENTER", ns.db.x, ns.db.y)
    if InCombatLockdown() then return end
    button:ClearAllPoints()
    button:SetPoint("CENTER", UIParent, "CENTER", ns.db.x, ns.db.y)
end

local function StopMoving()
    if not mover.moving then return end
    mover.moving = false
    mover:StopMovingOrSizing()
    local x, y = mover:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if x and ux then
        ns.db.x, ns.db.y = math.floor(x - ux + 0.5), math.floor(y - uy + 0.5)
    end
    Place()
end

local function SetEditing(on)
    StopMoving()
    editing = on
    if on then
        testing = false
        mover.cooldown:Clear()
    end
    mover:SetShown(on or testing) -- a plain frame, so this is safe in combat too
    mover.selection:SetShown(on)
    ns.Refresh()
end

local testCount = 0
function ns.Test()
    if not button or editing or InCombatLockdown() then return end
    testing = true
    testCount = testCount + 1
    local this = testCount
    if ns.db.sound then PlayAlert() end
    mover.cooldown:SetCooldown(GetTime(), TEST_SECONDS)
    ns.Refresh()
    C_Timer.After(TEST_SECONDS, function()
        if this ~= testCount then return end
        testing = false
        mover:SetShown(editing)
        ns.Refresh()
    end)
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function HasAtlas(name)
    return C_Texture ~= nil and type(ns.Call(C_Texture.GetAtlasInfo, name)) == "table"
end

-- The action bar's frame when the game has it, else the older square slot art
local MODERN = HasAtlas("UI-HUD-ActionBar-IconFrame")
-- Laid out as ActionButtonTemplate.xml lays out its 45 px button, scaled to SIZE:
-- the frame is 46 by 45 from the top left, the mask its own atlas size round the icon's middle
local K = SIZE / 45

local function AtlasSize(name)
    local info = C_Texture and ns.Call(C_Texture.GetAtlasInfo, name)
    if type(info) == "table" and info.width and info.height then return info.width * K, info.height * K end
end

local function Decorate(frame)
    frame:SetSize(SIZE, SIZE)
    frame:SetClampedToScreen(true)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetTexture(ns.ADDON_ICON)
    frame.texture = texture

    local edge = frame:CreateTexture(nil, "OVERLAY")
    if MODERN then
        edge:SetAtlas("UI-HUD-ActionBar-IconFrame")
        edge:SetPoint("TOPLEFT")
        edge:SetSize(46 * K, 45 * K)
        local mw, mh = AtlasSize("UI-HUD-ActionBar-IconFrame-Mask")
        if frame.CreateMaskTexture and mw then
            local mask = frame:CreateMaskTexture()
            mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask", false)
            mask:SetPoint("CENTER", texture)
            mask:SetSize(mw, mh)
            texture:AddMaskTexture(mask)
        else
            texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
    else
        texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        edge:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        edge:SetPoint("CENTER")
        edge:SetSize(SIZE * 64 / 36, SIZE * 64 / 36) -- the slot art is 64 to a 36 button
    end
    frame.edge = edge
    local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    cooldown:SetDrawEdge(true)
    cooldown:SetHideCountdownNumbers(false)
    cooldown:EnableMouse(false)
    frame.cooldown = cooldown
end

-- The blue box Edit Mode draws round the game's own frames, shown while editing.
-- Blizzard's layout when the game has it, else a plain blue edge.
local function Selection(frame)
    local made, sel = pcall(CreateFrame, "Frame", nil, frame, "NineSliceCodeTemplate")
    if not made then sel = CreateFrame("Frame", nil, frame) end
    sel:SetPoint("TOPLEFT", -6, 6)
    sel:SetPoint("BOTTOMRIGHT", 6, -6)
    sel:SetFrameLevel(frame:GetFrameLevel() + 5)
    sel:EnableMouse(false)
    local ok = NineSliceUtil and EditModeSystemSelectionLayout
        and pcall(NineSliceUtil.ApplyLayout, sel, EditModeSystemSelectionLayout, "editmode-actionbar-highlight")
    if not ok then
        local function Edge(a1, a2, w, h)
            local t = sel:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(0.25, 0.6, 1, 0.9)
            t:SetPoint(a1); t:SetPoint(a2)
            if w then t:SetWidth(w) else t:SetHeight(h) end
        end
        Edge("TOPLEFT", "TOPRIGHT", nil, 2)
        Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
        Edge("TOPLEFT", "BOTTOMLEFT", 2)
        Edge("TOPRIGHT", "BOTTOMRIGHT", 2)
    end
    sel:Hide()
    return sel
end

local function Build()
    button = CreateFrame("Button", "JdruCampsiteButton", UIParent, "SecureActionButtonTemplate")
    Decorate(button)
    button:Hide()
    button:RegisterForClicks("LeftButtonUp")
    button:SetAttribute("useOnKeyDown", false) -- act on release whatever the player's key setting
    button:SetAttribute("macrotext", (EMOTE87_TOKEN == "SIT" and EMOTE87_CMD1) or "/sit")
    if MODERN and button.SetHighlightAtlas and HasAtlas("UI-HUD-ActionBar-IconFrame-Mouseover") then
        button:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", "ADD")
        button:GetHighlightTexture():ClearAllPoints()
        button:GetHighlightTexture():SetPoint("TOPLEFT")
        button:GetHighlightTexture():SetSize(46 * K, 45 * K)
    else
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    end
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.TITLE)
        GameTooltip:AddLine(self.lit and "A campfire is near. Click to sit." or "Camp Benefits is missing.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)

    mover = CreateFrame("Frame", "JdruCampsiteMover", UIParent)
    Decorate(mover)
    mover:Hide()
    mover:SetFrameStrata("HIGH")
    mover:SetMovable(true)
    mover:SetDontSavePosition(true)
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function(self)
        self.moving = true
        self:StartMoving()
    end)
    mover:SetScript("OnDragStop", StopMoving)
    mover.label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mover.label:SetPoint("TOP", mover, "BOTTOM", 0, -4)
    mover.label:SetText("Campsite: drag to move")
    mover.selection = Selection(mover)
    Place()

    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Enter", function() SetEditing(true) end, mover)
        EventRegistry:RegisterCallback("EditMode.Exit", function() SetEditing(false) end, mover)
    end
end

local ev = CreateFrame("Frame")
ns.RegisterEvents(ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        Build()
        ns.RegisterUnitEvents(self, "player", "UNIT_AURA") -- only yours: other units' never reach Lua
        ns.RegisterEvents(self, "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
            "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
            "ADDON_RESTRICTION_STATE_CHANGED")
    elseif event == "UNIT_AURA" then
        Queue()
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- The last moment the button can be changed before combat locks it
        StopMoving()
        if not InCombatLockdown() then HideIcon() end
    else
        if event == "PLAYER_REGEN_ENABLED" then Place() end
        C_Timer.After(0.5, ns.Refresh) -- what these change can settle a moment later
    end
end)
