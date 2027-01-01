local name = "MelotechGamepadEnhanced"
local key = name .. "DB"
local toc = assert(io.open(name .. ".toc"))
local manifest = toc:read("*a"):gsub("\r", "")
toc:close()
assert(manifest:find("## SavedVariables: " .. key .. "\n", 1, true))
assert(manifest:find("## Title: Melotech: Gamepad Enhanced\n", 1, true))
local version = assert(manifest:match("## Version: ([%d.]+)"))

-- The packager consumes exactly the latest player-facing changelog entry.
local function readText(path)
    local file = assert(io.open(path))
    local content = file:read("*a"):gsub("\r", ""):gsub("%s+$", "")
    file:close()
    return content
end
local notes = readText("RELEASE.md")
local history = readText("CHANGELOG.md")
local current = (history .. "\n## "):match("^# Changelog%s+(## .-)\n## ")
assert(current and current:gsub("%s+$", "") == notes)
assert(notes:match("^## ([%d.]+)\n") == version)
local packaging = readText(".pkgmeta")
assert(packaging:find("package-as: " .. name .. "\n", 1, true))
assert(packaging:find("manual-changelog: RELEASE.md\n", 1, true))

-- Deny unlisted APIs, including timers, focus, bindings and key capture.
local function simulate(saved, probe, class, benchmark)
    local expected = saved == nil or saved.enabled ~= false
    local violation
    local focus, binding = "Options", "native"
    local function deny(_, field)
        violation = "unexpected access " .. field
        error(violation)
    end
    local guard = {__index = deny, __newindex = deny}
    local event, callback, get, set, registered
    local frame = setmetatable({
        SetFocus = function()
            deny(nil, "SetFocus")
            focus = "addon"
        end,
        RegisterEvent = function(_, id)
            assert(not event and (id == "ADDON_LOADED" or id == "PLAYER_REGEN_ENABLED"))
            event = id
        end,
        UnregisterEvent = function(_, id)
            assert(id == event)
            event = nil
        end,
        SetScript = function(_, id, fn)
            assert(id == "OnEvent" and (not callback or not event))
            callback = fn
        end,
    }, guard)
    local sectionRows = 0
    local centerBox, readCenter, writeCenter = {}
    local quietBox, readQuiet, writeQuiet = {}
    local rightBox, readRight, writeRight = {}
    local hideBox, readHide, writeHide = {}
    local sub, cleanBox, readClean, writeClean = {}, {}
    local category, checkbox = setmetatable({}, guard), {}
    local core, slider, readSize, writeSize, openCore = {}, {}
    function core:GetID() return 43 end
    local openPage, opens, coreOpens = nil, 0, 0
    function sub:GetID() return 42 end
    local function navigate(id)
        if id == 43 then coreOpens = coreOpens + 1 return end
        assert(id == 42)
        opens = opens + 1
    end
    local settings = setmetatable({
        VarType = {Boolean = "boolean", Number = "number"},
        CreateSliderOptions = function(low, high, step)
            assert(low == 40 and high == 100 and step == 1)
            return {SetLabelFormatter = function(t, side, fn)
                assert(side == "right")
                t.format = fn
            end}
        end,
        CreateSlider = function(page, setting, options, tip)
            assert(page == core and setting == slider and options.format(51) == "51%" and tip:find("yellow arrow"))
        end,
        RegisterVerticalLayoutCategory = function(title)
            assert(title == "Melotech Gamepad Enhanced" and not registered)
            return category
        end,
        RegisterVerticalLayoutSubcategory = function(root, title)
            if root == category and title == "Core Enhancements" then return core end
            assert(root == category and title == "Gamepad Action Bar")
            return sub
        end,
        RegisterInitializer = function(root, action)
            assert(root == category and registered == "checkbox" and not openPage)
            if not openCore then openCore = action else openPage = action end
        end,
        OpenToCategory = navigate,
        RegisterProxySetting = function(page, id, kind, label, default, read, write)
            if page == core then
                assert(id == name .. "_CursorSize" and kind == "number" and default == 100)
                assert(label == "Smart Navigation Cursor Size")
                readSize, writeSize = read, write
                return slider
            end
            if page == sub and id == name .. "_CenterSingleClassAction" then
                assert(label == "Center Single Class Button" and kind == "boolean" and default == true)
                readCenter, writeCenter = read, write
                return centerBox
            end
            if page == sub and id == name .. "_QuietControllerHints" then
                assert(label == "Quiet Gamepad Button Hints" and kind == "boolean" and default == false)
                readQuiet, writeQuiet = read, write
                return quietBox
            end
            if page == sub and id == name .. "_HideRightClassAction" then
                assert(label == "Hide Right Class Action Button" and kind == "boolean" and default == false)
                readRight, writeRight = read, write
                return rightBox
            end
            if page == sub and id == name .. "_HideLeftClassAction" then
                assert(label == "Hide Left Class Action Button" and kind == "boolean" and default == false)
                readHide, writeHide = read, write
                return hideBox
            end
            if page == sub then
                assert(id == name .. "_CleanActionBars" and kind == "boolean")
                assert(label == "Clean Action Bars" and default == true)
                readClean, writeClean = read, write
                return cleanBox
            end
            assert(page == category and id == name .. "_Enabled")
            assert(kind == "boolean" and label == "Enabled" and default == true)
            get, set = read, write
            return checkbox
        end,
        CreateCheckbox = function(page, setting, tip)
            if page == sub then
                sectionRows = sectionRows + 1
                assert(setting == ({cleanBox, quietBox, hideBox, rightBox, centerBox})[sectionRows], "Unexpected setting order")
            end
            if setting == centerBox then
                assert(page == sub and tip:find("Clean Action Bars"))
                return
            end
            if setting == quietBox then
                assert(page == sub and tip == "Hide extra action-bar and party targeting legends.")
                return
            end
            if setting == hideBox or setting == rightBox then
                assert(page == sub and tip:find(setting == hideBox and "left shoulder" or "right shoulder"))
                return
            end
            if page == sub then
                assert(setting == cleanBox and tip == "Bronze borders and smaller shoulder icons.")
                return
            end
            assert(page == category and setting == checkbox)
            registered = "checkbox"
        end,
        RegisterAddOnCategory = function(page)
            assert(page == category and registered == "checkbox" and sectionRows == 5)
            registered = true
        end,
    }, guard)
    local reads = 0
    local mock = dofile(".tools/bar.lua")(frame, guard, benchmark)
    local scale, writes = 1.25, 0
    local nav = setmetatable({Pointer = {Icon = setmetatable({
        IsForbidden = function() return false end,
        GetScale = function() return scale end,
        SetScale = function(_, v) assert(not mock.combat()) scale, writes = v, writes + 1 end,
    }, guard)}}, guard)
    local env = {
        SmartNavigation = nav,
        MinimalSliderWithSteppersMixin = {Label = {Right = "right"}},
        type = type, Settings = settings, pcall = pcall,
        UnitClassBase = function(unit) assert(unit == "player") return class or "DRUID" end,
        OPEN = "Open",
        GetBindingKey = function() deny(nil, "GetBindingKey") return binding end,
        SetOverrideBinding = function(_, _, _, action)
            deny(nil, "SetOverrideBinding")
            binding = action
        end,
        CreateSecureDelegate = function(fn) return fn end,
        CreateSettingsButtonInitializer = function(title, label, action)
            assert((title == "Gamepad Action Bar" or title == "Core Enhancements") and label == "Open")
            return action
        end,
        C_SettingsUtil = {OpenSettingsPanel = navigate},
        securecallfunction = function(fn, id) assert(fn == navigate) fn(id) end,
        CreateFrame = mock.create, InCombatLockdown = mock.combat,
        UIParent = mock.ui,
        CompactPartyFrame = mock.party, RaidTargetingFreeSelection = mock.targeting,
        GamepadMainActionBarFrame = mock.bar, hooksecurefunc = mock.hook,
        unpack = unpack, pairs = pairs, ipairs = ipairs, select = select,
        C_AddOns = {GetAddOnMetadata = function(addon, field)
            assert(addon == name and field == "Version")
            reads = reads + 1
            return version
        end},
    }
    env._G = env
    setmetatable(env, {
        __index = function(t, k) if k ~= key then deny(t, k) end end,
        __newindex = function(t, k, v)
            if k ~= key then deny(t, k) end
            rawset(t, k, v)
        end,
    })
    local ns = {}
    for file in manifest:gmatch("([%w]+%.lua)") do
        setfenv(assert(loadfile(file)), env)(name, ns)
    end
    callback(frame, event, "Other")
    assert(event and not registered)
    local preference = not saved or saved.cleanActionBars ~= false
    local quiet = saved and saved.quietHints == true or false
    local hidden = saved and (saved.hideClassAction == true or (saved.hideClassAction == nil and saved.hideDruidShortcut == true)) or false
    local rightHidden = hidden
    if saved and saved.hideLeftClassAction ~= nil then hidden = saved.hideLeftClassAction end
    if saved and saved.hideRightClassAction ~= nil then rightHidden = saved.hideRightClassAction end
    local centeredByDefault = not saved or saved.centerSingleClassAction ~= false
    local initialSize = saved and saved.cursorSize == 51 and 51 or 100
    env[key] = saved
    callback(frame, event, name)
    assert(not event and registered and reads == 1 and ns.version == version)
    local db = env[key]
    local function check(value)
        assert(get() == value and ns.IsEnabled() == value and db.enabled == value)
        assert(registered and not event and not violation, violation)
    end
    check(expected)
    assert(readClean() == preference)
    assert(readHide() == hidden and db.hideDruidShortcut == nil)
    assert(readRight() == rightHidden and db.hideClassAction == nil)
    assert(readCenter() == centeredByDefault)
    if not centeredByDefault and expected and preference and not hidden then
        assert(mock.bar.PageUnit.LeftClassAction.points[1][4] == -138)
    end
    writeCenter(true)
    if class == "HUNTER" or class == "WARLOCK" or class == "WARRIOR" then
        local page = mock.bar.PageUnit
        local left, right = page.LeftClassAction, page.RightClassAction
        local dual = class ~= "WARRIOR"
        local function position(button, prompt, x)
            for _, item in ipairs({button, prompt}) do
                local _, anchor, _, dx, dy = item:GetPoint(1)
                assert(anchor == page.TopCenteredAnchor and dx == x and dy == (item == button and 62 or 32))
            end
            assert(button.Arrow.alpha == 0 and button.Border.alpha == .85)
        end
        local function verify()
            position(right, page.RightInputPrompt, dual and 138 or 0)
            if dual then position(left, page.LeftInputPrompt, -138) end
        end
        verify()
        writeCenter(false)
        position(right, page.RightInputPrompt, 138)
        writeCenter(true)
        mock.lock(true)
        local rx, ry = right:GetRect()
        right:ApplyExtraButtonStylesForState("PUSHED")
        assert(right:GetRect() == rx and select(2, right:GetRect()) == ry)
        assert(mock.events.PLAYER_REGEN_ENABLED and right.points[1][2] == page.BottomCenteredAnchor)
        right:ApplyExtraButtonStylesForState("NORMAL")
        if dual then left:ApplyExtraButtonStylesForState("NORMAL") end
        mock.lock(false)
        mock.fire(nil, "PLAYER_REGEN_ENABLED")
        verify()
        if dual then
            right:SetShown(false)
            position(left, page.LeftInputPrompt, 0)
            writeCenter(false)
            position(left, page.LeftInputPrompt, -138)
            writeCenter(true)
            right:SetShown(true)
            verify()
            left:SetShown(false)
            position(right, page.RightInputPrompt, 0)
            left:SetShown(true)
            verify()
        end
        writeQuiet(true)
        assert(page.RightInputPrompt.alpha == 0)
        writeQuiet(false)
        assert(page.RightInputPrompt.alpha == 1)
        writeHide(true)
        assert(right:IsVisible() and left:IsVisible() == not dual)
        position(right, page.RightInputPrompt, 0)
        writeRight(true)
        assert(not right:IsVisible() and left:IsVisible() == not dual)
        mock.lock(true)
        right:UpdateVisibility()
        left:UpdateVisibility()
        assert(not right:IsVisible() and left:IsVisible() == not dual)
        mock.lock(false)
        writeHide(false)
        assert(not right:IsVisible() and left:IsVisible())
        if dual then position(left, page.LeftInputPrompt, 0) end
        writeRight(false)
        verify()
        writeClean(false)
        assert(right.points[1][5] == -50 and right.Arrow.alpha == 1)
        assert(left.points[1][5] == -50 and left.Arrow.alpha == 1)
        writeHide(true)
        assert(right:IsVisible() and right.points[1][5] == -50)
        writeRight(true)
        assert(not right:IsVisible() and left:IsVisible() == not dual)
        set(false)
        assert(left:IsVisible() and right:IsVisible() and not next(mock.events) and not violation)
        return
    end
    if benchmark then
        return dofile(".tools/benchmark.lua")(mock, set, writeClean, writeHide, writeQuiet, get)
    end
    assert(readSize() == initialSize and scale == (expected and 1.25 * initialSize / 100 or 1.25))
    local initialWrites = writes
    writeSize(39)
    writeSize(101)
    writeSize(51.5)
    writeSize("50")
    writeSize(initialSize)
    assert(writes == initialWrites and readSize() == initialSize)
    set(true)
    writeSize(51)
    assert(scale == 1.25 * 51 / 100)
    set(false)
    assert(scale == 1.25)
    writeSize(40)
    assert(scale == 1.25)
    set(true)
    assert(scale == .5)
    mock.lock(true)
    writeSize(60)
    writeSize(80)
    assert(event == "PLAYER_REGEN_ENABLED" and scale == .5)
    mock.lock(false)
    callback(frame, event)
    assert(not event and scale == 1)
    writeSize(100)
    assert(scale == 1.25)
    env.SmartNavigation = false
    writeSize(40)
    callback(frame, event, "Other")
    assert(event == "ADDON_LOADED")
    env.SmartNavigation = nav
    callback(frame, event, "Blizzard_GamepadSmartNavigation")
    assert(not event and scale == .5)
    scale = 1.1
    writeSize(100)
    assert(scale == 1.1)
    set(expected)
    assert(opens == 0)
    openCore()
    assert(coreOpens == 1 and opens == 0)
    openPage()
    assert(opens == 1)
    env.InCombatLockdown = function() return true end
    openPage()
    assert(opens == 1)
    env.InCombatLockdown = mock.combat
    env.C_SettingsUtil = false
    openPage()
    assert(opens == 2 and readClean() == preference)
    check(expected)
    local hints = mock.bar.PageUnit
    local function checkHints(on)
        for _, key in ipairs({"LeftIcon", "RightIcon", "CenteredIcons", "LeftInputPrompt"}) do
            assert(hints[key].alpha == (on and 0 or 1))
        end
        assert(mock.legend.alpha == (on and 0 or .65))
    end
    assert(readQuiet() == quiet)
    checkHints(expected and quiet)
    set(true)
    writeQuiet(true)
    writeQuiet(true)
    writeQuiet("invalid")
    assert(readQuiet())
    checkHints(true)
    mock.targeting:UpdateVisibility({})
    assert(mock.legend.alpha == .65)
    mock.targeting:UpdateVisibility(mock.party)
    checkHints(true)
    set(false)
    checkHints(false)
    assert(readQuiet())
    set(true)
    checkHints(true)
    hints.LeftIcon.alpha = .45
    writeQuiet(false)
    assert(hints.LeftIcon.alpha == .45)
    hints.LeftIcon.alpha = 1
    mock.targeting:UpdateVisibility(mock.party)
    checkHints(false)
    mock.lock(true)
    writeQuiet(true)
    writeQuiet(false)
    writeQuiet(true)
    checkHints(false)
    assert(mock.events.PLAYER_REGEN_ENABLED)
    mock.lock(false)
    mock.fire(nil, "PLAYER_REGEN_ENABLED")
    checkHints(true)
    mock.lock(true)
    mock.targeting:UpdateVisibility({})
    writeQuiet(false)
    mock.lock(false)
    mock.fire(nil, "PLAYER_REGEN_ENABLED")
    checkHints(false)
    set(expected)
    local shortcut = mock.bar.PageUnit.LeftClassAction
    local leftClass = class == nil or class == "DRUID" or class == "PALADIN"
    assert(readHide() == hidden)
    assert(shortcut:IsVisible() == not (expected and hidden and leftClass))
    writeHide(false)
    mock.check(expected and preference)
    set(true)
    writeClean(false)
    local page = mock.bar.PageUnit
    local function centered()
        for _, item in ipairs({shortcut, page.LeftInputPrompt}) do
            local point, anchor, _, x, y = item:GetPoint(1)
            assert(point == "CENTER" and anchor == page.TopCenteredAnchor and x == 0 and y == (item == shortcut and 62 or 32))
        end
    end
    local function nativeLayout()
        assert(not shortcut:IsClampedToScreen())
        for _, item in ipairs({shortcut, page.LeftInputPrompt}) do
            local point, anchor, relative, x, y = item:GetPoint(1)
            assert(point == "CENTER" and relative == "CENTER" and anchor == page.BottomCenteredAnchor)
            assert(x == -138 and y == (item == shortcut and -50 or -80))
        end
    end
    nativeLayout()
    mock.targeting:UpdateVisibility(mock.party)
    writeQuiet(true)
    writeClean(true)
    if leftClass then
        centered()
        writeCenter(false)
        assert(shortcut.points[1][4] == -138 and shortcut.points[1][5] == 62)
        writeCenter(true)
        centered()
    end
    writeClean(false)
    nativeLayout()
    checkHints(true)
    shortcut:ApplyExtraButtonStylesForState("NORMAL")
    nativeLayout()
    writeQuiet(false)
    writeClean(true)
    assert(shortcut.Arrow.alpha == (leftClass and 0 or 1))
    assert(shortcut.Border.alpha == (leftClass and .85 or 1))
    assert(shortcut.NormalTexture.alpha == (leftClass and 0 or 1))
    writeHide(true)
    writeHide("invalid")
    assert(readHide() and shortcut:IsVisible() == not leftClass)
    if leftClass then
        shortcut:UpdateVisibility()
        assert(not shortcut:IsVisible() and not page.LeftInputPrompt.shown)
    end
    set(false)
    assert(shortcut:IsVisible() and readHide())
    nativeLayout()
    set(true)
    assert(shortcut:IsVisible() == not leftClass)
    writeHide(false)
    assert(shortcut:IsVisible() and not readHide())
    if leftClass then
        centered()
        page:RefreshCompactLayout(true)
        assert(select(2, shortcut:GetRect()) == 84 + 62 - 19)
        page:RefreshCompactLayout(false)
        assert(select(2, shortcut:GetRect()) == 200 + 62 - 19)
        mock.lock(true)
        local bx, by = shortcut:GetRect()
        shortcut:ApplyExtraButtonStylesForState("PUSHED")
        assert(shortcut:GetRect() == bx and select(2, shortcut:GetRect()) == by)
        assert(mock.events.PLAYER_REGEN_ENABLED and shortcut.points[1][2] == page.BottomCenteredAnchor)
        shortcut.open = true
        shortcut:ApplyExtraButtonStylesForState("NORMAL")
        assert(shortcut.points[1][2] == page)
        assert(select(2, shortcut:GetRect()) > by)
        shortcut.open = false
        shortcut:ApplyExtraButtonStylesForState("NORMAL")
        assert(shortcut:GetRect() == bx and select(2, shortcut:GetRect()) == by)
        mock.lock(false)
        mock.fire(nil, "PLAYER_REGEN_ENABLED")
        centered()
        shortcut.open = true
        shortcut.parent = {}
        shortcut:ApplyExtraButtonStylesForState("PUSHED")
        assert(shortcut.points[1][2] == page)
        writeClean(false)
        writeClean(true)
        shortcut.open = false
        shortcut.parent = page
        shortcut:ApplyExtraButtonStylesForState("NORMAL")
        centered()
        set(false)
        nativeLayout()
        shortcut:ApplyExtraButtonStylesForState("NORMAL")
        nativeLayout()
        set(true)
        shortcut:ApplyExtraButtonStylesForState("PUSHED")
        set(false)
        nativeLayout()
        set(true)
        shortcut:ClearAllPoints()
        shortcut:SetPoint("CENTER", mock.bar, "CENTER", 0, 400)
        set(false)
        assert(shortcut.points[1][5] == 400)
        assert(shortcut.anchorInfo.relativeTo == page.BottomCenteredAnchor)
        shortcut:ApplyExtraButtonStylesForState("NORMAL")
        set(true)
        local before = mock.writes()
        writeHide(true)
        writeHide(false)
        assert(mock.writes() == before)
        page.LeftClassAction = nil
        mock.fire(nil, "PLAYER_ENTERING_WORLD")
        assert(mock.events.ADDON_LOADED)
        before = mock.writes()
        for i = 1, 100 do mock.fire(nil, "ADDON_LOADED", "Other") end
        assert(mock.writes() == before)
        page.LeftClassAction = shortcut
        mock.fire(nil, "ADDON_LOADED", "Blizzard_GamepadActionBars")
        assert(not mock.events.ADDON_LOADED)
        assert(shortcut.Arrow.alpha == 0)
        assert(shortcut.Border.color[1] == .55 and shortcut.SlotArt.alpha == .25)
        writeClean(false)
        assert(shortcut.Arrow.alpha == 1)
        assert(shortcut.Border.alpha == 1 and shortcut.Border.color[1] == 1)
        assert(shortcut.NormalTexture.alpha == 1 and shortcut.SlotArt.alpha == 1)
        nativeLayout()
        mock.combatToggle(writeHide)
        nativeLayout()
        shortcut.known = false
        shortcut:UpdateVisibility()
        writeHide(true)
        writeHide(false)
        assert(not shortcut:IsVisible())
        shortcut.known = true
        shortcut:UpdateVisibility()
    else
        nativeLayout()
    end
    -- Both optional Blizzard modules can arrive after settings are loaded.
    set(false)
    mock.targeting:UpdateVisibility(mock.party)
    env.GamepadMainActionBarFrame = false
    env.RaidTargetingFreeSelection = false
    writeQuiet(true)
    writeClean(true)
    set(true)
    assert(mock.events.ADDON_LOADED)
    env.RaidTargetingFreeSelection = mock.targeting
    mock.fire(nil, "ADDON_LOADED", "Blizzard_GamepadTargeting")
    assert(mock.legend.alpha == 0)
    env.GamepadMainActionBarFrame = mock.bar
    mock.fire(nil, "ADDON_LOADED", "Blizzard_GamepadActionBars")
    checkHints(true)
    writeQuiet(false)
    mock.exercise(set, writeClean, readClean)
    set(expected)
    check(expected)
    if probe then pcall(probe, env, frame) end

    -- Count even redundant writes through the actual proxy setter.
    local current, writes = db.enabled, 0
    db.enabled = nil
    setmetatable(db, {
        __index = function(_, k) assert(k == "enabled") return current end,
        __newindex = function(_, k, v)
            assert(k == "enabled")
            current, writes = v, writes + 1
        end,
    })
    -- Simulate another window changing focus while the settings page refreshes.
    for cycle = 1, 3 do
        focus, binding = "Options", "native"
        local before, prior = current, writes
        check(before)
        local owner = ({"Bags", "Other", "Options"})[cycle]
        focus, binding = owner, owner .. " action"
        set("invalid")
        set(before)
        check(before)
        assert(writes == prior, cycle)
        local count = writes
        set(false)
        set(false)
        check(false)
        mock.check(false)
        assert(not next(mock.events))
        mock.swap()
        mock.targeting:UpdateVisibility(mock.party)
        mock.check(false)
        set(true)
        set(true)
        check(true)
        mock.check(true)
        assert(focus == owner and binding == owner .. " action")
        assert(opens == 2)
        assert(writes == count + (before and 2 or 1), cycle)
    end
end

if arg and arg[1] == "--benchmark" then
    simulate(nil, nil, nil, true)
    return
end
simulate()
simulate({cursorSize = 51})
simulate({enabled = false, cursorSize = 51})
simulate({cursorSize = -2})
simulate(nil, nil, "WARRIOR")
simulate(nil, nil, "HUNTER")
simulate(nil, nil, "WARLOCK")
simulate(nil, nil, "MAGE")
simulate({hideClassAction = false, hideDruidShortcut = true})
simulate({enabled = true, hideDruidShortcut = true}, nil, "PALADIN")
simulate({hideClassAction = true, hideLeftClassAction = false})
for flags = 0, 63 do
    simulate({
        enabled = flags % 2 == 1,
        cleanActionBars = flags % 4 >= 2,
        hideLeftClassAction = flags % 8 >= 4,
        quietHints = flags % 16 >= 8,
        centerSingleClassAction = flags % 32 >= 16,
        hideRightClassAction = flags >= 32,
    })
end
local function reject(field, probe)
    local ok, err = pcall(simulate, nil, probe)
    assert(not ok and tostring(err):find("unexpected access " .. field, 1, true), field)
end
reject("SetFocus", function(_, frame) frame:SetFocus() end)
reject("GetBindingKey", function(env) env.GetBindingKey("JUMP") end)
reject("SetOverrideBinding", function(env, frame)
    env.SetOverrideBinding(frame, true, "PAD1", "JUMP")
end)
reject("EnableKeyboard", function(_, frame) frame:EnableKeyboard(true) end)
print("Passed cursor size, class layouts, migration, 64 saved combinations, combat, popup, cleanup, redraw and input guards")
