return function(sim, ns, expect)
    local cmd
    for key, value in pairs(_G) do
        if value == "/skycast" then
            local id = key:match("^SLASH_(.-)%d+$")
            if id then cmd = SlashCmdList[id] end
        end
    end
    expect(type(cmd) == "function", "slash command missing")
    expect(ns.db.cast and ns.db.flight, "default modules not enabled")
    local tick = sim.tick
    local function checkFlow(strength)
        for _, key in ipairs({"cast", "flight"}) do
            local flow = ns[key].flow
            expect(flow:IsVisible() == (strength > 0), key .. " flow visibility")
            if strength > 0 and ns.db.models and not sim.noModels then
                local seen = {}
                for _, slot in ipairs(flow.children) do
                    local m = slot.model
                    if m and m:IsVisible() then
                        seen[m.props.Model[1]] = m.props.ModelAlpha[1]
                    end
                end
                expect(seen[328500] and math.abs(seen[328500] - strength * 0.60) < 1e-6, key .. " mist ID/alpha")
                expect(seen[2006342] and math.abs(seen[2006342] - strength) < 1e-6, key .. " flow ID/alpha")
                for id in pairs(seen) do
                    expect(id == 328500 or id == 2006342, key .. " unexpected flow model")
                end
            elseif strength > 0 then
                expect(flow.fallback and flow.fallback:IsVisible() and flow.fallback:GetAlpha() == strength,
                    key .. " fallback intensity")
            end
        end
    end
    cmd("test")
    tick(0.25)
    expect(ns.preview, "preview not enabled")
    checkFlow(1)
    local view = sim.StartCastDriver
    if view.body then expect(view.body:IsVisible(), "test cast hidden") end
    expect(ns.cast.kind == "cast", "demo cast")
    tick(3)
    expect(ns.cast.kind == "channel", "demo channel")
    tick(3)
    expect(ns.cast.kind == "empower", "demo empower")
    tick(3)
    cmd("test")
    tick(0.1)
    expect(not ns.preview, "preview not toggled off")

    cmd("unlock")
    tick(0.1)
    expect(ns.unlocked, "unlock failed")
    local dragCount = 0
    for _, frame in ipairs(sim.frames) do
        local scripts = frame.scripts
        if scripts.OnDragStart and scripts.OnDragStop and frame:IsVisible() then
            local dx, dy = 52 + dragCount, -68 - dragCount
            scripts.OnDragStart(frame, "LeftButton")
            sim.mx, sim.my = 960 + dx, 540 + dy
            for _, target in ipairs(sim.frames) do
                if target.moving then
                    target:ClearAllPoints()
                    target:SetPoint("CENTER", UIParent, "CENTER", dx, dy)
                end
            end
            tick(0.05)
            scripts.OnDragStop(frame, "LeftButton")
            dragCount = dragCount + 1
        end
    end
    expect(dragCount >= 2, "cannot drag both modules")
    expect(ns.db.castX == 52 and ns.db.castY == -68 and ns.db.flightX == 53 and ns.db.flightY == -69,
        "saved drag positions")
    cmd("lock")
    expect(not ns.unlocked, "lock failed")
    cmd("cast")
    expect(not ns.db.cast and ns.db.flight, "cast toggle disabled wrong module")
    cmd("cast")
    cmd("flight")
    expect(ns.db.cast and not ns.db.flight, "flight toggle disabled wrong module")
    cmd("flight")
    expect(ns.db.cast and ns.db.flight, "modules did not re-enable")
    cmd("scale 1.1")
    expect(ns.db.castScale == 1.1 and ns.db.flightScale == 1.1, "scale did not affect both modules")
    cmd("flow 0.8")
    expect(ns.db.flow == 0.8, "flow intensity")
    local current = ns.db.models
    cmd("models")
    expect(ns.db.models ~= current, "model toggle")
    cmd("style")
    expect(ns.db.models ~= current, "retired command changed model settings")
    cmd("test")
    tick(1.5)
    checkFlow(0.8)
    cmd("models")
    expect(ns.db.models == current, "model restore")
    checkFlow(0.8)
    cmd("flow 0")
    tick(0.1)
    expect(ns.db.flow == 0, "flow did not turn off")
    checkFlow(0)
    local hidden = ns.db.hide
    cmd("hide")
    expect(ns.db.hide ~= hidden, "hide did not toggle")
    cmd("hide")
    expect(ns.db.hide == hidden, "hide did not restore")
    local hasGCD, hasLatency = ns.db.gcd, ns.db.latency
    cmd("gcd")
    cmd("latency")
    expect(ns.db.gcd ~= hasGCD and ns.db.latency ~= hasLatency, "gcd/latency toggle")
    cmd("reset")
    expect(ns.db.cast and ns.db.flight, "reset lost defaults")
    expect(ns.db.castScale == 1 and ns.db.flightScale == 1, "reset did not restore scales")
    print("PASS preview, drag, lock, toggles, scale, flow, model fallback, hide and reset")
    cmd("quick")
    local panel = SkyCastOptions
    expect(panel and panel:IsVisible(), "options panel")
    expect(panel:GetHeight() < 400, "quick panel has an empty row")
    expect(UISpecialFrames[1] == "SkyCastOptions", "escape key registration")
    panel.scripts.OnDragStart(panel)
    expect(panel.moving, "options panel drag")
    panel.scripts.OnDragStop(panel)
    expect(not panel.moving, "options panel drag stop")
    local buttons, mintValues = {}, 0
    for _, b in ipairs(panel.children) do
        if b.kind == "Button" then
            local _, _, _, x, y = b:GetPoint()
            expect(x >= 0 and y <= 0 and x + b:GetWidth() <= panel:GetWidth()
                and -y + b:GetHeight() <= panel:GetHeight(), "quick button outside panel")
            buttons[#buttons + 1] = b
        elseif b.kind == "FontString" and b:GetText():match("%%$") then
            local rgb = b.props.TextColor
            expect(rgb[1] == 12/255 and rgb[2] == 210/255 and rgb[3] == 159/255, "quick value color")
            mintValues = mintValues + 1
        end
    end
    expect(mintValues == 5 and #buttons == 20, "expected five values and 20 quick buttons")
    local function click(index)
        local b = buttons[index]
        expect(b:IsVisible() and b.label:GetText() ~= "", "invisible/unlabeled button " .. index)
        b.scripts.OnEnter(b)
        b.scripts.OnLeave(b)
        b.scripts.OnClick(b, "LeftButton")
    end
    for index, key in ipairs({"cast", "flight", "gcd", "latency", "models", "hide"}) do
        click(index + 1)
        expect(not ns.db[key], key .. " UI toggle off")
        click(index + 1)
        expect(ns.db[key], key .. " UI toggle on")
    end
    for index, key in ipairs({"flow", "proc", "glow", "castScale", "flightScale"}) do
        local default = key == "glow" and 0.7 or 1
        click(index * 2 + 6)
        expect(ns.db[key] == default - 0.1, key .. " UI minus")
        click(index * 2 + 7)
        expect(ns.db[key] == default, key .. " UI plus")
    end
    click(18)
    expect(ns.preview and not ns.unlocked, "preview button")
    checkFlow(1)
    click(18)
    expect(not ns.preview, "preview exit button")
    click(19)
    expect(ns.preview and ns.unlocked, "move button")
    click(19)
    expect(not ns.unlocked, "lock button")
    click(14)
    click(12)
    click(10)
    click(20)
    expect(ns.db.castScale == 1 and ns.db.glow == 0.7 and ns.db.proc == 1 and not ns.preview, "reset button")
    click(1)
    expect(not panel:IsVisible(), "close button")
    cmd("quick")
    expect(SkyCastOptions == panel and panel:IsVisible(), "quick reopen failed")
    cmd("quick")
    expect(not panel:IsVisible(), "quick toggle failed")
    cmd("")
    click(19)
    sim.combat = true
    sim.fire("PLAYER_REGEN_DISABLED")
    expect(not panel:IsVisible() and not ns.preview and not ns.unlocked, "combat failed to close panel/preview")
    expect(not ns.cast.root.handle:IsShown() and not ns.flight.root.handle:IsShown(), "drag handles in combat")
    cmd("")
    cmd("unlock")
    cmd("flight")
    expect(not panel:IsVisible() and not ns.preview and ns.db.flight, "combat command lockout")
    sim.combat = false
    sim.fire("PLAYER_REGEN_ENABLED")
    cmd("")
    expect(panel:IsVisible(), "options inaccessible after combat")
    cmd("")
    expect(not panel:IsVisible(), "option toggle did not close")
    print("PASS flow intensity and fallback, 20 quick buttons, compact layout, combat transitions")
end
