--[[ Jdru Campsite: Options.lua

The page under Options > AddOns > Jdru Campsite: what the addon does and its
settings. Uses the Settings API when the client has it, else the old Interface
Options.
]]

local addonName, ns = ...

local category -- Settings category, for ns.OpenOptions

local function Text(parent, font, anchor, y, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

-- A tick box or radio button. get and set read and write the saved value.
local function Check(parent, template, anchor, y, text, get, set)
    local b = CreateFrame("CheckButton", nil, parent, template)
    b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", b, "RIGHT", 6, 0)
    label:SetText(text)
    b:SetHitRectInsets(0, -label:GetStringWidth() - 6, 0, 0)
    b.Update = function() b:SetChecked(get()) end
    b:SetScript("OnClick", function() set(b:GetChecked() and true or false) end)
    return b
end

local function Build()
    local f = CreateFrame("Frame")
    f.name = ns.TITLE

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(40, 40)
    icon:SetPoint("TOPLEFT", 16, -16)
    icon:SetTexture(ns.ADDON_ICON)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = get and get(addonName, "Version")
    -- the release tag, e.g. "v0.1.0"; a local copy still has the packager's placeholder
    version = version and (version:find("@") and "dev" or "v" .. version:gsub("^v", ""))
    title:SetText(ns.TITLE .. (version and ("  |cff999999" .. version .. "|r") or ""))
    Text(f, "GameFontDisableSmall", title, -4, ns.TAGLINE)

    local desc = Text(f, "GameFontHighlight", icon, -14, ns.DESCRIPTION)
    desc:SetPoint("RIGHT", f, "RIGHT", -24, 0)

    local controls = {}
    local function UpdateAll()
        for _, c in ipairs(controls) do c.Update() end
    end
    local function Mode(anchor, value, text)
        local c = Check(f, "UIRadioButtonTemplate", anchor, -8, text,
            function() return ns.db.mode == value end,
            function() ns.db.mode = value; UpdateAll(); ns.Refresh() end)
        controls[#controls + 1] = c
        return c
    end
    local function Setting(anchor, y, key, text, after)
        local c = Check(f, "UICheckButtonTemplate", anchor, y, text,
            function() return ns.db[key] end,
            function(on) ns.db[key] = on; if after then after() end end)
        controls[#controls + 1] = c
        return c
    end

    local heading = Text(f, "GameFontNormal", desc, -18, "When to show the icon")
    local nearby = Mode(heading, "nearby", "Nearby: only when a campfire is near")
    local reminder = Mode(nearby, "reminder", "Reminder: whenever Camp Benefits is missing, grey until a campfire is near")
    local sound = Setting(reminder, -12, "sound", "Play a sound when a campfire is near")
    local minimap = Setting(sound, 0, "minimap", "Show the minimap button", ns.UpdateMinimap)

    local test = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    test:SetSize(120, 24)
    test:SetPoint("TOPLEFT", minimap, "BOTTOMLEFT", 0, -10)
    test:SetText("Test")
    test:SetScript("OnClick", function() ns.Test() end)
    Text(f, "GameFontDisableSmall", test, -12, "Move the icon in Edit Mode. It hides in combat.")

    f:SetScript("OnShow", UpdateAll)
    UpdateAll()
    return f
end

local function Register()
    local panel = Build()
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, ns.TITLE)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        category = panel
    end
end

function ns.OpenOptions()
    if not category then return end
    if InCombatLockdown() then -- opening the panel is restricted in combat
        ns.Print("the options can't open in combat.")
        return
    end
    if Settings and Settings.OpenToCategory and category.GetID then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(category)
        InterfaceOptionsFrame_OpenToCategory(category) -- the old panel needs it twice
    end
end

local ev = CreateFrame("Frame")
ns.RegisterEvents(ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local ok, err = pcall(Register)
    if not ok then ns.Print("couldn't add the options page: " .. tostring(err)) end
end)
