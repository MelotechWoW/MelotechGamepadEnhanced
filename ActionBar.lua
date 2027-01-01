local _, ns = ...
local events = CreateFrame("Frame")
local active, manageShortcuts, hideLeft, hideRight = false, false, false, false
local borders, changes = {}, {}

-- Native textures carry the action glyphs and targeting state. Only change
-- their presentation, and restore a property only while it still matches.
local function matches(values, ...)
    for i = 1, #values do
        if values[i] ~= select(i, ...) then return false end
    end
    return true
end

local function style(region, property, ...)
    if not region or (region.IsForbidden and region:IsForbidden()) then return end
    local get, set = region["Get" .. property], region["Set" .. property]
    if matches({...}, get(region)) then return end
    local before = {get(region)}
    set(region, ...)
    changes[#changes + 1] = {region, get, set, before, {get(region)}}
end

local function resetPoints(region, points)
    region:ClearAllPoints()
    for _, point in ipairs(points) do region:SetPoint(unpack(point)) end
end

local function center(region, target, x, y, records)
    local original = {}
    for i = 1, region:GetNumPoints() do original[i] = {region:GetPoint(i)} end
    region:ClearAllPoints()
    region:SetPoint("CENTER", target, "CENTER", x, y)
    local function current(r)
        if r:GetNumPoints() == 1 then return r:GetPoint(1) end
    end
    records = records or changes
    local entry = {region, current, resetPoints, {original}, {current(region)}}
    records[#records + 1] = entry
    return entry
end

local function undo(records)
    for i = #records, 1, -1 do
        local region, get, set, before, applied = unpack(records[i])
        if not (region.IsForbidden and region:IsForbidden()) and matches(applied, get(region)) then
            set(region, unpack(before))
        end
        records[i] = nil
    end
end

local function restore()
    undo(changes)
    for _, border in pairs(borders) do border:Hide() end
end

local edge = {edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]], edgeSize = 8}
-- SetShoulderIcons reapplies atlas dimensions when targeting changes.
-- Only resize decorative textures here, including during combat. Track
-- the latest native dimensions without appending a change on every swap.
local sizes, hooked = {}, {}
-- Normalize only subpixel rounding around our compact dimensions, both
-- when capturing a native update and when checking ownership on disable.
local function shoulderSize(icon)
    local w, h = icon:GetSize()
    if w > 15.99 and w < 16.01 and h > 15.99 and h < 16.01 then
        return 16, 16
    end
    return w, h
end

local function compact(icon)
    if not icon or (icon.IsForbidden and icon:IsForbidden()) then return end
    local w, h = shoulderSize(icon)
    if w <= 0 or h <= 0 or (w == 16 and h == 16) then return end
    local saved = sizes[icon]
    if not saved then
        saved = {}
        sizes[icon] = saved
        changes[#changes + 1] = {icon, shoulderSize, icon.SetSize, saved, {16, 16}}
    end
    saved[1], saved[2] = w, h
    icon:SetSize(16, 16)
end

local function watch(bar)
    if hooked[bar] or not bar.SetShoulderIcons then return end
    hooksecurefunc(bar, "SetShoulderIcons", function()
        if not active then return end
        local page = bar.PageUnit
        if not page then return end
        if borders[page.LeftShoulderBackground] then compact(page.LeftShoulderIcon) end
        if borders[page.RightShoulderBackground] then compact(page.RightShoulderIcon) end
    end)
    hooked[bar] = true
end

-- Leave the atlas-sized shoulder backgrounds in their native layout.
-- Only the compact panels and their foreground textures need new anchors.
local panel = {
    bgFile = [[Interface\DialogFrame\UI-DialogBox-Background]],
    edgeFile = edge.edgeFile, edgeSize = 8,
    insets = {left = 3, right = 3, top = 3, bottom = 3},
}
local function shoulder(page, side, offset)
    local background = page[side .. "ShoulderBackground"]
    local icon = page[side .. "ShoulderIcon"]
    local highlight = page[side .. "ShoulderHighlight"]
    if not background or not icon or not highlight then return end
    for _, region in ipairs({background, icon, highlight}) do
        if region.IsForbidden and region:IsForbidden() then return end
    end
    style(background, "Alpha", 0)
    local border = borders[background]
    if not border then
        border = CreateFrame("Frame", nil, page, "BackdropTemplate")
        borders[background] = border
        border:SetPoint("CENTER", page.TopCenteredAnchor or page, "CENTER", offset, 10)
        border:SetSize(28, 20)
        border:EnableMouse(false)
        border:SetBackdrop(panel)
        border:SetBackdropColor(.08, .075, .065, .65)
        border:SetBackdropBorderColor(.37, .29, .18, .85)
    end
    border:Show()
    center(icon, border, 0, 0)
    compact(icon)
    style(icon, "Alpha", 1)
    center(highlight, border, 0, 0)
    style(highlight, "Size", 22, 14)
    style(highlight, "VertexColor", .90, .75, .46)
    style(highlight, "Alpha", .25)
end

local function buttonStyle(button)
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    if button.activeButtonShape == "Circle" then
        style(button.Border, "Alpha", .85)
        style(button.Border, "VertexColor", .55, .46, .32)
    else
        -- Square buttons have a baked-in rim. Draw a thin noninteractive edge.
        local border = borders[button]
        if not border then
            border = CreateFrame("Frame", nil, button, "BackdropTemplate")
            borders[button] = border
            border:EnableMouse(false)
            border:SetAllPoints(button)
            border:SetFrameLevel(button:GetFrameLevel() + 8)
            border:SetBackdrop(edge)
            border:SetBackdropBorderColor(.37, .29, .18, .85)
        end
        border:Show()
        style(button.Border, "Alpha", 0)
    end
    style(button.NormalTexture, "Alpha", 0)
    style(button.SlotArt, "Alpha", .25)
end

-- Blizzard uses the left slot for forms, auras and pet commands, and
-- the right slot for stances and pet spells. Both frames exist in XML.
local settings, needsLayout, needsBars
local class = UnitClassBase("player")
local pets = class == "HUNTER" or class == "WARLOCK"
local slots = {}
local function addSlot(side, sign)
    slots[#slots + 1] = {key = side .. "ClassAction", prompt = side .. "InputPrompt", sign = sign}
end
if pets or class == "DRUID" or class == "PALADIN" then addSlot("Left", -1) end
if pets or class == "WARRIOR" then addSlot("Right", 1) end

-- Native combo detection runs in each button's OnUpdate. Keep native shown
-- state intact while a hidden ancestor prevents both updates and input.
local holder
local watched, positions = {}, {}
local function release(slot)
    local button = slot.parked
    if button and button:GetParent() == holder then button:SetParent(slot.home) end
    slot.parked, slot.home = nil, nil
end

local function park(slot, button, page)
    if button:GetParent() ~= page or button:IsPopupOpen() then return end
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        holder:Hide()
    end
    slot.parked, slot.home = button, page
    button:SetParent(holder)
end

-- Blizzard rewrites the secure anchor on press and release. Let the client
-- constrain that fallback from below and, for a centered button, from its
-- native side. Leave room above for the radial menu. Never edit anchorInfo.
local function bounds(button)
    return button:IsClampedToScreen(), button:GetClampRectInsets()
end

local function setBounds(button, enabled, ...)
    button:SetClampRectInsets(...)
    button:SetClampedToScreen(enabled)
end

local function constrain(slot, button)
    if button:IsClampedToScreen() then return end
    local x, y, width = button:GetRect()
    if not x or not y or y <= 0 then return end
    local left, right = 0, 0
    if slot.x == 0 then
        if slot.sign < 0 then
            left = -x
        else
            right = UIParent:GetWidth() * UIParent:GetEffectiveScale() / button:GetEffectiveScale() - x - width
        end
    end
    local before = {bounds(button)}
    setBounds(button, true, left, right, 0, -y)
    positions[#positions + 1] = {button, bounds, setBounds, before, {bounds(button)}}
end

local function place(slot, button, page, state)
    if button:IsPopupOpen() or button:GetParent() ~= page then return end
    local target = page.TopCenteredAnchor
    if not target then return end
    local y = state == "PUSHED" and slot.y - 2 or slot.y
    if not slot.point then
        slot.point = center(button, target, slot.x, y, positions)
        constrain(slot, button)
    else
        button:ClearAllPoints()
        button:SetPoint("CENTER", target, "CENTER", slot.x, y)
        local applied = slot.point[5]
        applied[1], applied[2], applied[3], applied[4], applied[5] = button:GetPoint(1)
    end
end

local layoutShortcuts
local layingOut, leftShown, rightShown, centerSingle
local function petVisibilityChanged()
    if layingOut or not centerSingle then return end
    local page = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
    if not page or not page.LeftClassAction or not page.RightClassAction then return end
    if leftShown == page.LeftClassAction:IsShown() and rightShown == page.RightClassAction:IsShown() then return end
    if InCombatLockdown() then
        needsLayout = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        layoutShortcuts(page)
    end
end

local function watchShortcut(slot, button)
    if watched[button] then return end
    hooksecurefunc(button, "ApplyExtraButtonStylesForState", function(self, state)
        if layingOut or not manageShortcuts or self:IsPopupOpen() then return end
        local page = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
        if not page or page[slot.key] ~= self or self:GetParent() ~= page then return end
        if InCombatLockdown() then
            needsLayout = true
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        elseif slot.hidden then
            park(slot, self, page)
        else
            if active then place(slot, self, page, state) end
        end
    end)
    -- Pet commands and spells appear independently. No per-frame checks.
    if pets then
        button:HookScript("OnShow", petVisibilityChanged)
        button:HookScript("OnHide", petVisibilityChanged)
    end
    watched[button] = true
end

local function compactChanged(page)
    if layingOut or not active or not GamepadMainActionBarFrame or GamepadMainActionBarFrame.PageUnit ~= page then return end
    if InCombatLockdown() then
        needsLayout = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        layoutShortcuts(page)
    end
end

layoutShortcuts = function(page)
    layingOut = true
    undo(positions)
    if active and page and page.RefreshCompactLayout and not watched[page] then
        hooksecurefunc(page, "RefreshCompactLayout", compactChanged)
        watched[page] = true
    end
    leftShown = page and page.LeftClassAction and page.LeftClassAction:IsShown()
    rightShown = page and page.RightClassAction and page.RightClassAction:IsShown()
    for _, slot in ipairs(slots) do
        slot.point = nil
        local button = page and page[slot.key]
        slot.hidden = (slot.sign < 0 and hideLeft) or (slot.sign > 0 and hideRight)
        if not slot.hidden or slot.parked ~= button then release(slot) end
        if (active or slot.hidden) and button then
            watchShortcut(slot, button)
            if slot.hidden then
                park(slot, button, page)
            elseif page.TopCenteredAnchor then
                -- Keep paired slots at Blizzard's horizontal offsets. Reserve
                -- the absent slot's native X if it appears during lockdown.
                local single = not pets or hideLeft or hideRight or (leftShown ~= rightShown and button:IsShown())
                local nativeX = button.anchorInfo and button.anchorInfo.x or slot.sign * 138
                slot.x = centerSingle and single and 0 or nativeX
                slot.y = 62
                place(slot, button, page)
                local prompt = page[slot.prompt]
                if prompt then center(prompt, page.TopCenteredAnchor, slot.x, slot.y - 30, positions) end
            end
        end
    end
    layingOut = false
end

local function refreshBars(page, bar)
    restore()
    sizes = {}
    if not active or not page or not page.actionBars then return end
    watch(bar)
    shoulder(page, "Left", -185)
    shoulder(page, "Right", 185)
    for _, group in pairs(page.actionBars) do
        if group.actionButtons then
            for _, button in ipairs(group.actionButtons) do buttonStyle(button) end
        end
    end
    for _, slot in ipairs(slots) do
        local button = page[slot.key]
        if button then
            buttonStyle(button)
            style(button.Arrow, "Alpha", 0)
        end
    end
end

-- Leave visibility and prompted bindings under native control. The targeting
-- footer moves the same legend between party and raid frames.
local quiet, observed, partyLegend
local hintAlpha = {}
local hintKeys = {"LeftIcon", "RightIcon", "CenteredIcons", "LeftInputPrompt", "RightInputPrompt"}
local function restoreHint(region)
    local alpha = hintAlpha[region]
    if alpha == nil then return end
    hintAlpha[region] = nil
    if not (region.IsForbidden and region:IsForbidden()) and region:GetAlpha() == 0 then
        region:SetAlpha(alpha)
    end
end

local function quietHint(region)
    if not region or (region.IsForbidden and region:IsForbidden()) then return end
    local alpha = region:GetAlpha()
    if alpha ~= 0 then
        hintAlpha[region] = alpha
        region:SetAlpha(0)
    end
end

local function updatePartyLegend(targeting)
    if not quiet or targeting ~= observed then return end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local footer = targeting.raidTargetingFooter
    local legend = footer and footer.inputLegend
    if legend and ((legend.IsForbidden and legend:IsForbidden()) or
        not CompactPartyFrame or legend:GetParent() ~= CompactPartyFrame) then
        legend = nil
    end
    if partyLegend and partyLegend ~= legend then restoreHint(partyLegend) end
    partyLegend = legend
    quietHint(legend)
end

local function refreshHints(page)
    if not quiet then
        for region in pairs(hintAlpha) do restoreHint(region) end
        partyLegend = nil
        return
    end
    if page then
        for _, key in ipairs(hintKeys) do quietHint(page[key]) end
    end
    local targeting = RaidTargetingFreeSelection
    if targeting and targeting.UpdateVisibility then
        if observed ~= targeting then
            observed = targeting
            hooksecurefunc(targeting, "UpdateVisibility", updatePartyLegend)
        end
        updatePartyLegend(targeting)
    end
end

-- Reconcile only the affected feature. During lockdown retain the applied
-- state until the last requested settings can be applied together.
local function refresh(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "Blizzard_GamepadActionBars"
        and addon ~= "Blizzard_GamepadTargeting" then return end
    local world = event == "PLAYER_ENTERING_WORLD" or addon == "Blizzard_GamepadActionBars"
    local clean = settings.enabled and settings.cleanActionBars
    -- Leave native placement alone unless centering or hiding the shortcut.
    local left = settings.enabled and settings.hideLeftClassAction
    local right = settings.enabled and settings.hideRightClassAction
    local manage = #slots > 0 and (clean or left or right)
    local hints = settings.enabled and settings.quietHints
    if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then needsLayout = true end
    if world then needsLayout, needsBars = true, true end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local bar = GamepadMainActionBarFrame
    local page = bar and bar.PageUnit
    local centerEnabled = clean and manage and settings.centerSingleClassAction
    local layout = (manage and active ~= clean) or centerEnabled ~= centerSingle or needsLayout or manage ~= manageShortcuts or left ~= hideLeft or right ~= hideRight
    local bars = needsBars or active ~= clean
    local updateHints = hints ~= quiet or (hints and event)
    centerSingle = centerEnabled
    active, manageShortcuts, hideLeft, hideRight, quiet = clean, manage, left, right, hints
    needsLayout, needsBars = false, false
    if layout then layoutShortcuts(page) end
    if active and manage then
        events:RegisterEvent("UI_SCALE_CHANGED")
        events:RegisterEvent("DISPLAY_SIZE_CHANGED")
    else
        events:UnregisterEvent("UI_SCALE_CHANGED")
        events:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    end
    if bars then refreshBars(page, bar) end
    if updateHints then refreshHints(page) end
    if active or manageShortcuts or quiet then
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        events:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
    local missing = false
    if manage then
        for _, slot in ipairs(slots) do
            if not page or not page[slot.key] then missing = true end
        end
    end
    if (active and not (page and page.actionBars)) or missing
        or (quiet and not (page and observed)) then
        events:RegisterEvent("ADDON_LOADED")
    else
        events:UnregisterEvent("ADDON_LOADED")
    end
end

events:SetScript("OnEvent", refresh)
function ns.SetBarOptions(db)
    settings = db
    refresh()
end
