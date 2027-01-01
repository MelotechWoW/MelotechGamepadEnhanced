return function(loader, guard, benchmark)
    local locked, handler, count, shown = false, nil, 0, false
    local registered = {}
    local listener = setmetatable({
        RegisterEvent = function(_, event) registered[event] = true end,
        UnregisterEvent = function(_, event) registered[event] = nil end,
        SetScript = function(_, script, fn)
            assert(script == "OnEvent" and not handler)
            handler = fn
        end,
    }, guard)
    local ui = {GetWidth = function() return 1600 end, GetEffectiveScale = function() return .75 end}
    local writes = 0
    local function texture()
        return {
            alpha = 1, color = {1, 1, 1}, size = {32, 32},
            points = {{"TOP", loader, "TOP", 2, 3}, {"BOTTOM", loader, "BOTTOM", 0, 0}},
            GetNumPoints = function(t) return #t.points end,
            GetPoint = function(t, i) return unpack(t.points[i or 1]) end,
            ClearAllPoints = function(t) assert(not locked) t.points = {} end,
            SetPoint = function(t, ...) t.points[#t.points + 1] = {...} end,
            GetSize = function(t) return unpack(t.size) end,
            SetSize = function(t, ...) assert(not locked) t.size = {...} end,
            GetVertexColor = function(t) return unpack(t.color) end,
            SetVertexColor = function(t, ...) assert(not locked) t.color = {...} end,
            GetAlpha = function(t) return t.alpha end,
            SetAlpha = function(t, v) assert(not locked) writes = writes + 1 t.alpha = v end,
        }
    end
    local square = {Border = texture(), NormalTexture = texture(), SlotArt = texture(),
        GetFrameLevel = function() return 3 end}
    local round = {activeButtonShape = "Circle", Border = texture()}
    local page = {
        actionBars = {{actionButtons = {square, round}}},
        LeftIcon = texture(), RightIcon = texture(), CenteredIcons = texture(),
        LeftClassAction = texture(), LeftInputPrompt = texture(),
        TopCenteredAnchor = {}, RightShoulderBackground = texture(), LeftShoulderHighlight = texture(),
        LeftShoulderIcon = texture(), RightShoulderIcon = texture(),
        LeftShoulderBackground = texture(), RightShoulderHighlight = texture(),
    }
    -- Native shoulder artwork owns its dimensions and asymmetric anchors.
    for _, side in ipairs({"Left", "Right"}) do
        local bg = page[side .. "ShoulderBackground"]
        local left = side == "Left"
        bg.points = {{left and "BOTTOMRIGHT" or "BOTTOMLEFT", page.TopCenteredAnchor,
            "CENTER", left and -108 or 108, 42}}
        bg.size = {44, 36}
        local function rejectLayout() error("native shoulder layout modified") end
        bg.SetSize, bg.ClearAllPoints, bg.SetPoint = rejectLayout, rejectLayout, rejectLayout
    end
    local shortcut = page.LeftClassAction
    page.BottomCenteredAnchor = {}
    function page:RefreshCompactLayout(compact) self.compact = compact end
    local function setup(shortcut, prompt, x)
        -- Secure click handling reads these fields. Reject replacement and in-place edits.
        local function denyAnchorWrite() error("native class anchor modified") end
        local nativeAnchor = setmetatable({}, {
            __index = {relativeTo = page.BottomCenteredAnchor, x = x, y = -50},
            __newindex = denyAnchorWrite,
        })
        setmetatable(shortcut, {
            __index = {anchorInfo = nativeAnchor},
            __newindex = function(t, key, value)
                if key == "anchorInfo" then denyAnchorWrite() end
                rawset(t, key, value)
            end,
        })
        shortcut.points = {{"CENTER", page.BottomCenteredAnchor, "CENTER", x, -50}}
        prompt.points = {{"CENTER", page.BottomCenteredAnchor, "CENTER", x, -80}}
        shortcut.Arrow = texture()
        shortcut.activeButtonShape = "Circle"
        shortcut.Border, shortcut.NormalTexture, shortcut.SlotArt = texture(), texture(), texture()
        shortcut.shown = true
        shortcut.known = true
        shortcut.parent = page
        local clamped, insets = false, {0, 0, 0, 0}
        function shortcut:GetEffectiveScale() return 1 end
        function shortcut:IsClampedToScreen() return clamped end
        function shortcut:GetClampRectInsets() return unpack(insets) end
        function shortcut:SetClampedToScreen(v) assert(not locked) clamped = v end
        function shortcut:SetClampRectInsets(...) assert(not locked) insets = {...} end
        function shortcut:GetRect()
            local _, anchor, _, dx, dy = self:GetPoint()
            local x = 600 + dx - 19
            local y = (anchor == page.TopCenteredAnchor and not page.compact and 200 or anchor == page and 450 or 84) + dy - 19
            if clamped then
                x = math.min(1200 - 38 - insets[2], math.max(-insets[1], x))
                y = math.max(-insets[4], y)
            end
            return x, y, 38, 38
        end
        function shortcut:GetParent() return self.parent end
        function shortcut:IsShown() return self.shown end
        local handlers = {}
        function shortcut:HookScript(id, fn) assert(not handlers[id]) handlers[id] = fn end
        function shortcut:SetShown(value)
            if self.shown == value then return end
            self.shown = value
            local changed = handlers[value and "OnShow" or "OnHide"]
            if changed and not self.parent.hidden then changed(self) end
        end
        function shortcut:IsVisible() return self.shown and not self.parent.hidden end
        function shortcut:SetParent(parent)
            assert(not locked)
            self.parent = parent
            prompt.shown = self:IsVisible()
        end
        function shortcut:IsPopupOpen() return self.open end
        function shortcut:Hide()
            assert(not locked)
            self.shown = false
            self.open = false
            prompt.shown = false
        end
        function shortcut:UpdateVisibility()
            self.shown = self.known
            prompt.shown = self:IsVisible()
        end
        function shortcut:ApplyExtraButtonStylesForState(state)
            -- Native code can redraw a protected button during lockdown.
            -- Keep the mock's combat assertions on addon positioning methods.
            local info = self.anchorInfo
            local target, dx, dy = info.relativeTo, info.x, info.y
            if self.open then target, dx, dy = page, 0, 0 end
            self.points = {{"CENTER", target, "CENTER", dx, dy - (state == "PUSHED" and 2 or 0)}}
        end
    end
    page.RightClassAction, page.RightInputPrompt = texture(), texture()
    setup(shortcut, page.LeftInputPrompt, -138)
    setup(page.RightClassAction, page.RightInputPrompt, 138)
    local bar = {PageUnit = page, SetShoulderIcons = function() end}
    local afterIcons
    local hooked = {}
    local party, legend = {}, texture()
    legend.alpha, legend.parent = .65, party
    function legend:GetParent() return self.parent end
    local targeting = {raidTargetingFooter = {inputLegend = legend}}
    function targeting:UpdateVisibility(parent) legend.parent = parent end
    local function hook(target, method, fn)
        if target == page then
            assert(method == "RefreshCompactLayout" and not hooked[target])
            hooked[target] = true
            local original = target[method]
            target[method] = function(self, compact) original(self, compact) fn(self) end
            return
        end
        if target == targeting then
            assert(method == "UpdateVisibility" and not hooked[target])
            hooked[target] = true
            local original = target[method]
            target[method] = function(self, parent)
                original(self, parent)
                fn(self)
            end
            return
        end
        if target == shortcut or target == page.RightClassAction then
            assert(not hooked[target] and (method == "UpdateVisibility" or method == "ApplyExtraButtonStylesForState"))
            hooked[target] = true
            local original = target[method]
            target[method] = function(...)
                original(...)
                fn(...)
            end
            return
        end
        assert(target == bar and method == "SetShoulderIcons" and not afterIcons)
        afterIcons = fn
    end
    local panels = {}
    local loaded, holder
    local function create(kind, _, parent, template)
        assert(kind == "Frame" and not locked)
        if not handler then return listener end
        if parent == ui then
            assert(not holder)
            holder = {Hide = function(self) self.hidden = true end}
            return holder
        end
        assert(parent or not loaded)
        if not parent then loaded = true return loader end
        if parent == page then
            local panel = texture()
            panel.visible = false
            function panel:SetPoint(point, relative, to, x, y)
                assert(point == "CENTER" and relative == page.TopCenteredAnchor and to == "CENTER")
                assert((x == -185 or x == 185) and y == 10)
                local anchor = x < 0 and page.LeftShoulderBackground or page.RightShoulderBackground
                assert(not panels[anchor])
                panels[anchor] = self
            end
            function panel:EnableMouse(value) assert(not value) end
            function panel:SetBackdrop(edge) assert(edge.edgeSize == 8 and edge.bgFile) end
            function panel:SetBackdropColor(_, _, _, a) assert(a == .65) end
            function panel:SetBackdropBorderColor(r,g,b,a)
                assert(r == .37 and g == .29 and b == .18 and a == .85)
            end
            function panel:Show() self.visible = true end
            function panel:Hide() self.visible = false end
            return setmetatable(panel, guard)
        end
        count = count + 1
        assert(template == "BackdropTemplate" and (benchmark or (count == 1 and parent == square)))
        return setmetatable({
            EnableMouse = function(_, value) assert(value == false) end,
            SetAllPoints = function(_, target) assert(target == parent) end,
            SetFrameLevel = function(_, level) assert(level == 11) end,
            SetBackdrop = function(_, edge) assert(edge.edgeSize == 8) end,
            SetBackdropBorderColor = function(_, r,g,b,a)
                assert(r == .37 and g == .29 and b == .18 and a == .85)
            end,
            Show = function() assert(not locked) shown = true end,
            Hide = function() assert(not locked) shown = false end,
        }, guard)
    end
    local function check(on)
        assert(shown == on and square.Border.alpha == (on and 0 or 1))
        assert(square.NormalTexture.alpha == (on and 0 or 1))
        assert(square.SlotArt.alpha == (on and .25 or 1))
        assert(round.Border.color[1] == (on and .55 or 1))
        assert(page.LeftShoulderIcon.size[1] == (on and 16 or 32))
        assert(page.RightShoulderIcon.size[2] == (on and 16 or 32))
        for _, side in ipairs({"Left", "Right"}) do
            local bg = page[side .. "ShoulderBackground"]
            local icon = page[side .. "ShoulderIcon"]
            local highlight = page[side .. "ShoulderHighlight"]
            assert(bg.alpha == (on and 0 or 1))
            local point, relative, _, x, y = bg:GetPoint(1)
            assert(point == (side == "Left" and "BOTTOMRIGHT" or "BOTTOMLEFT"))
            assert(relative == page.TopCenteredAnchor and x == (side == "Left" and -108 or 108) and y == 42)
            assert(bg.size[1] == 44 and bg.size[2] == 36)
            if on then
                assert(panels[bg].visible and panels[bg].size[1] == 28 and panels[bg].size[2] == 20)
                assert(icon.points[1][2] == panels[bg] and highlight.points[1][2] == panels[bg])
                assert(highlight.size[1] == 22 and highlight.size[2] == 14)
            else
                assert(not panels[bg] or not panels[bg].visible)
                for _, region in ipairs({icon, highlight}) do
                    assert(#region.points == 2 and region.points[2][1] == "BOTTOM")
                end
            end
        end
        if not on and not locked then assert(not registered.ADDON_LOADED and not registered.PLAYER_REGEN_ENABLED) end
    end
    local function combatToggle(toggle)
        locked = true
        toggle(true)
        assert(shortcut:IsVisible() and registered.PLAYER_REGEN_ENABLED)
        locked = false
        handler(listener, "PLAYER_REGEN_ENABLED")
        assert(not shortcut:IsVisible() and not registered.PLAYER_REGEN_ENABLED)
        assert(holder.hidden and shortcut:GetParent() == holder)
        locked = true
        shortcut:UpdateVisibility()
        assert(shortcut.shown and not shortcut:IsVisible() and not page.LeftInputPrompt.shown)
        locked = false
        toggle(false)
        assert(shortcut:IsVisible() and shortcut:GetParent() == page)
    end
    local function exercise(enable, toggle, read)
        enable(false)
        toggle(false)
        toggle("invalid")
        assert(not read())
        toggle(true)
        check(false)
        bar.PageUnit = nil
        enable(true)
        assert(registered.ADDON_LOADED)
        bar.PageUnit = page
        handler(listener, "ADDON_LOADED", "Blizzard_GamepadActionBars")
        assert(not registered.ADDON_LOADED and registered.PLAYER_ENTERING_WORLD)
        check(true)
        handler(listener, "PLAYER_ENTERING_WORLD")
        check(true)
        -- Fractional UI scaling can return a slightly different size after SetSize.
        page.LeftShoulderIcon.size = {15.99998, 16.00001}
        page.RightShoulderIcon.size = {16.00001, 15.99998}
        afterIcons()
        enable(false)
        check(false)
        enable(true)
        page.RightShoulderIcon.size = {16.00001, 15.99998}
        page.LeftShoulderIcon.size = {40, 40}
        afterIcons()
        toggle(false)
        assert(page.RightShoulderIcon.size[2] == 32)
        assert(page.LeftShoulderIcon.size[1] == 40)
        page.LeftShoulderIcon.size = {32, 32}
        afterIcons()
        check(false)
        toggle(true)
        locked = true
        toggle(false)
        assert(registered.PLAYER_REGEN_ENABLED and not read())
        check(true)
        locked = false
        handler(listener, "PLAYER_REGEN_ENABLED")
        check(false)
        toggle(true)
        page.LeftShoulderIcon.size = {24, 24}
        square.Border.alpha = .6
        toggle(false)
        assert(square.Border.alpha == .6)
        assert(page.LeftShoulderIcon.size[1] == 24)
        page.LeftShoulderIcon.size = {32, 32}
        square.Border.alpha = 1
        toggle(true)
        check(true)
    end
    local function fire(_, event, addon)
        assert(registered[event], event)
        handler(listener, event, addon)
    end
    return {ui = ui, lock = function(v) locked = v end, events = registered, fire = fire,
        writes = function() return writes end, swap = function() afterIcons() end,
        party = party, targeting = targeting, legend = legend,
        combatToggle = combatToggle, hook = hook, bar = bar, create = create, combat = function() return locked end,
        check = check, exercise = exercise}
end
