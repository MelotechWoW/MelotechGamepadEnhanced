local name = "MelotechGamepadEnhanced"
local key = name .. "DB"
local toc = assert(io.open(name .. ".toc"))
local manifest = toc:read("*a"):gsub("\r", "")
toc:close()
assert(manifest:find("## SavedVariables: " .. key .. "\n", 1, true))
assert(manifest:find("## Title: Melotech: Gamepad Enhanced\n", 1, true))
local version = assert(manifest:match("## Version: ([%d.]+)"))

-- Deny unlisted APIs, including timers, focus, bindings and key capture.
local function simulate(saved, probe)
    local expected = saved == nil or saved.enabled ~= false
    local violation
    local function deny(_, field)
        violation = "unexpected access " .. field
        error(violation)
    end
    local guard = {__index = deny, __newindex = deny}
    local event, callback, get, set, registered
    local frame = setmetatable({
        RegisterEvent = function(_, id)
            assert(not event and id == "ADDON_LOADED")
            event = id
        end,
        UnregisterEvent = function(_, id)
            assert(id == event)
            event = nil
        end,
        SetScript = function(_, id, fn)
            assert(id == "OnEvent" and not callback)
            callback = fn
        end,
    }, guard)
    local category, checkbox = setmetatable({}, guard), {}
    local settings = setmetatable({
        VarType = {Boolean = "boolean"},
        RegisterVerticalLayoutCategory = function(title)
            assert(title == "Melotech Gamepad Enhanced" and not registered)
            return category
        end,
        RegisterProxySetting = function(page, id, kind, label, default, read, write)
            assert(page == category and id == name .. "_Enabled")
            assert(kind == "boolean" and label == "Enabled" and default == true)
            get, set = read, write
            return checkbox
        end,
        CreateCheckbox = function(page, setting)
            assert(page == category and setting == checkbox)
            registered = "checkbox"
        end,
        RegisterAddOnCategory = function(page)
            assert(page == category and registered == "checkbox")
            registered = true
        end,
    }, guard)
    local reads = 0
    local env = {
        type = type, Settings = settings, pcall = pcall,
        CreateFrame = function(kind) assert(kind == "Frame") return frame end,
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
    setfenv(assert(loadfile(name .. ".lua")), env)(name, ns)
    callback(frame, event, "Other")
    assert(event and not registered)
    env[key] = saved
    callback(frame, event, name)
    assert(not event and registered and reads == 1 and ns.version == version)
    local db = env[key]
    local function check(value)
        assert(get() == value and ns.IsEnabled() == value and db.enabled == value)
        assert(registered and not event and not violation, violation)
    end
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
    -- Back and passive refresh only read. No rows, owned input or delayed work.
    for _, owner in ipairs({"Options", "Bags", "Other"}) do
        local before, prior = current, writes
        check(before)
        set("invalid")
        set(before)
        check(before)
        assert(writes == prior, owner)
        local count = writes
        set(false)
        set(false)
        check(false)
        set(true)
        set(true)
        check(true)
        assert(writes == count + (before and 2 or 1), owner)
    end
end

simulate()
simulate({enabled = false})
simulate({enabled = true})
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
print("Passed settings, saved states and input guards")
