local name, ns = ...
ns.version = C_AddOns.GetAddOnMetadata(name, "Version")

local loader = CreateFrame("Frame")
-- Smart Navigation owns selection, anchors and animations. Only scale its
-- artwork child. Wait for the native module or combat end only when needed.
local cursor, original, applied, waiting
local function resizeCursor(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "Blizzard_GamepadSmartNavigation" then return end
    if waiting then
        loader:UnregisterEvent(waiting)
        waiting = nil
    end
    local db = MelotechGamepadEnhancedDB
    local percent = db.enabled and db.cursorSize or 100
    if percent == 100 and not cursor then return end
    if InCombatLockdown() then
        waiting = "PLAYER_REGEN_ENABLED"
    else
        local pointer = SmartNavigation and SmartNavigation.Pointer
        local icon = pointer and pointer.Icon
        if cursor and (cursor ~= icon or percent == 100) then
            if not cursor:IsForbidden() and cursor:GetScale() == applied then
                cursor:SetScale(original)
            end
            cursor, original, applied = nil, nil, nil
        end
        if percent == 100 then return end
        if icon then
            if icon:IsForbidden() then return end
            local scale = icon:GetScale()
            if cursor ~= icon or scale ~= applied then
                cursor, original = icon, scale
            end
            icon:SetScale(original * percent / 100)
            applied = icon:GetScale()
            return
        end
        if event ~= "ADDON_LOADED" then waiting = "ADDON_LOADED" end
    end
    if waiting then loader:RegisterEvent(waiting) end
end

loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, loaded)
    if loaded ~= name then return end
    self:UnregisterEvent("ADDON_LOADED")

    if type(MelotechGamepadEnhancedDB) ~= "table" then
        MelotechGamepadEnhancedDB = {}
    end
    local db = MelotechGamepadEnhancedDB
    self:SetScript("OnEvent", resizeCursor)
    local function validSize(value)
        return type(value) == "number" and value >= 40 and value <= 100 and value % 1 == 0
    end
    if not validSize(db.cursorSize) then db.cursorSize = 100 end
    if type(db.enabled) ~= "boolean" then db.enabled = true end

    if type(db.cleanActionBars) ~= "boolean" then db.cleanActionBars = true end

    local previous = db.hideClassAction
    if type(previous) ~= "boolean" then previous = db.hideDruidShortcut == true end
    if type(db.hideLeftClassAction) ~= "boolean" then db.hideLeftClassAction = previous end
    if type(db.hideRightClassAction) ~= "boolean" then db.hideRightClassAction = previous end
    db.hideClassAction, db.hideDruidShortcut = nil, nil
    if type(db.centerSingleClassAction) ~= "boolean" then db.centerSingleClassAction = true end

    if type(db.quietHints) ~= "boolean" then db.quietHints = false end

    local function apply()
        ns.SetBarOptions(db)
    end

    function ns.IsEnabled()
        return db.enabled
    end

    local function setEnabled(value)
        if type(value) ~= "boolean" or value == db.enabled then return end
        db.enabled = value
        resizeCursor()
        apply()
    end

    local category = Settings.RegisterVerticalLayoutCategory("Melotech Gamepad Enhanced")
    local enabled = Settings.RegisterProxySetting(category, name .. "_Enabled",
        Settings.VarType.Boolean, "Enabled", true, ns.IsEnabled, setEnabled)
    Settings.CreateCheckbox(category, enabled)
    local button = CreateSecureDelegate and CreateSecureDelegate(CreateSettingsButtonInitializer)
        or CreateSettingsButtonInitializer
    local function section(title)
        local page = Settings.RegisterVerticalLayoutSubcategory(category, title)
        local function openPage()
            if InCombatLockdown() then return end
            if C_SettingsUtil and C_SettingsUtil.OpenSettingsPanel and securecallfunction then
                securecallfunction(C_SettingsUtil.OpenSettingsPanel, page:GetID())
            else
                Settings.OpenToCategory(page:GetID())
            end
        end
        Settings.RegisterInitializer(category, button(title, OPEN or "Open", openPage, nil, false))
        return page
    end

    local core = section("Core Enhancements")
    local size = Settings.RegisterProxySetting(core, name .. "_CursorSize",
        Settings.VarType.Number, "Smart Navigation Cursor Size", 100,
        function() return db.cursorSize end,
        function(value)
            if not validSize(value) or value == db.cursorSize then return end
            db.cursorSize = value
            resizeCursor()
        end)
    local options = Settings.CreateSliderOptions(40, 100, 1)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return value .. "%"
    end)
    Settings.CreateSlider(core, size, options, "Resize the yellow arrow that marks the selected gamepad control. 100% is the original size.")

    local page = section("Gamepad Action Bar")
    local clean = Settings.RegisterProxySetting(page, name .. "_CleanActionBars",
        Settings.VarType.Boolean, "Clean Action Bars", true,
        function() return db.cleanActionBars end,
        function(value)
            if type(value) ~= "boolean" or value == db.cleanActionBars then return end
            db.cleanActionBars = value
            apply()
        end)
    Settings.CreateCheckbox(page, clean, "Bronze borders and smaller shoulder icons.")
    local quiet = Settings.RegisterProxySetting(page, name .. "_QuietControllerHints",
        Settings.VarType.Boolean, "Quiet Gamepad Button Hints", false,
        function() return db.quietHints end,
        function(value)
            if type(value) ~= "boolean" or value == db.quietHints then return end
            db.quietHints = value
            apply()
        end)
    Settings.CreateCheckbox(page, quiet, "Hide extra action-bar and party targeting legends.")
    local function classButton(side, key, tip)
        local setting = Settings.RegisterProxySetting(page, name .. "_Hide" .. side .. "ClassAction",
            Settings.VarType.Boolean, "Hide " .. side .. " Class Action Button", false,
            function() return db[key] end,
            function(value)
                if type(value) ~= "boolean" or value == db[key] then return end
                db[key] = value
                apply()
            end)
        Settings.CreateCheckbox(page, setting, tip)
    end
    classButton("Left", "hideLeftClassAction", "Hide the left class action button and disable its left shoulder + left trigger combo.")
    classButton("Right", "hideRightClassAction", "Hide the right class action button and disable its right shoulder + right trigger combo.")
    local center = Settings.RegisterProxySetting(page, name .. "_CenterSingleClassAction",
        Settings.VarType.Boolean, "Center Single Class Button", true,
        function() return db.centerSingleClassAction end,
        function(value)
            if type(value) ~= "boolean" or value == db.centerSingleClassAction then return end
            db.centerSingleClassAction = value
            apply()
        end)
    Settings.CreateCheckbox(page, center, "With Clean Action Bars on, center a lone class action button. Two buttons stay on their original sides.")
    Settings.RegisterAddOnCategory(category)
    resizeCursor()
    apply()
end)
