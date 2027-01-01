local name, ns = ...
ns.version = C_AddOns.GetAddOnMetadata(name, "Version")

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, loaded)
    if loaded ~= name then return end
    self:UnregisterEvent("ADDON_LOADED")

    if type(MelotechGamepadEnhancedDB) ~= "table" then
        MelotechGamepadEnhancedDB = {}
    end
    local db = MelotechGamepadEnhancedDB
    if type(db.enabled) ~= "boolean" then db.enabled = true end

    function ns.IsEnabled()
        return db.enabled
    end

    local function setEnabled(value)
        if type(value) ~= "boolean" or value == db.enabled then return end
        db.enabled = value
    end

    local category = Settings.RegisterVerticalLayoutCategory("Melotech Gamepad Enhanced")
    local enabled = Settings.RegisterProxySetting(category, name .. "_Enabled",
        Settings.VarType.Boolean, "Enabled", true, ns.IsEnabled, setEnabled)
    Settings.CreateCheckbox(category, enabled)
    Settings.RegisterAddOnCategory(category)
end)
