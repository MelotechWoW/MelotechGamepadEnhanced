-- Optional host-only workloads. Timings include the Lua frame mocks.
return function(mock, set, writeClean, writeHide, writeQuiet, get)
    local function time(label, callback)
        collectgarbage("collect")
        local start = os.clock()
        for i = 1, 100000 do callback() end
        print(label, "100000 calls seconds", os.clock() - start)
    end
    set(false)
    time("disabled shoulder callback", mock.swap)
    set(true)
    time("unchanged shoulder callback", mock.swap)
    time("settings getter", get)

    local page=mock.bar.PageUnit
    local seed=page.actionBars[1].actionButtons[1]
    local function copy(t)
        local c={}
        for k,v in pairs(t) do c[k]=v end
        return c
    end
    set(false)
    local function button(square)
        local b={activeButtonShape=square and "Square" or "Circle",GetFrameLevel=seed.GetFrameLevel}
        for _,k in ipairs({"Border","NormalTexture","SlotArt"}) do b[k]=copy(seed[k]) end
        return b
    end
    page.actionBars={}
    for i=1,9 do
        local buttons={}
        for j=1,8 do buttons[j]=button(j<=4) end
        page.actionBars[i]={actionButtons=buttons}
    end
    set(true)
    local function measure(label, fn)
        for i=1,10 do fn() end
        collectgarbage("collect")
        local before=collectgarbage("count")
        collectgarbage("stop")
        for i=1,10 do fn() end
        print(label,"KiB growth/pair",(collectgarbage("count")-before)/10)
        collectgarbage("restart")
        collectgarbage("collect")
        local t=os.clock()
        for i=1,500 do fn() end
        print(label,"500 pairs seconds",os.clock()-t)
    end
    measure("unchanged",function() writeHide(false) writeHide(false) end)
    measure("quiet",function() writeQuiet(true) writeQuiet(false) end)
    measure("hide",function() writeHide(true) writeHide(false) end)
    measure("clean",function() writeClean(false) writeClean(true) end)

end
