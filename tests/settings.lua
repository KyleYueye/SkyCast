-- Lua 5.1, run from the repository root or as an extra case for verify.py.
local sim = dofile("tests/wow.lua")
sim.noModels, sim.noAtlas = NO_MODELS == true, NO_ATLAS == true
sim.installSettings()
local ns = {}
SkyCastDB = {alternate=true}

-- A long shared-media list exercises the scrollable radio menu as well as
-- applying the selected file, independently of any installed font packs.
local media = {names = {}}
for i = 1, 15 do media.names[i] = "Font" .. i end
function media:List(kind) assert(kind == "font") return self.names end
function media:Fetch(kind, name) assert(kind == "font") return name .. ".ttf" end
function LibStub(name) if name == "LibSharedMedia-3.0" then return media end end
local shift = false
function IsShiftKeyDown() return shift end
for _, file in ipairs({"Visuals", "Config", "CastView", "FlightView", "CastDriver",
                       "FlightDriver", "Settings", "Core"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD", true, false)
local P, db, defaults, cmd = ns.options, ns.db, ns.defaults, SlashCmdList.SKYCAST
assert(db.alternate == nil and not ns.fields.alternate, "retired flow selector still active")
local category = assert(sim.category, "SkyCast did not register in Settings")
local panel, rows = category.frame, P.controls
assert(category:GetName() == "SkyCast" and sim.categories[category:GetID()] == category)
assert(SLASH_SKYCAST1 == "/skycast" and not panel:IsVisible())
local function opened()
    assert(sim.openedID == category:GetID() and sim.activeCategory == category)
    assert(panel:IsVisible() and P.surface:IsVisible() and panel:GetScript("OnUpdate"))
    assert(not P.locked:IsVisible() and not P.back:IsVisible())
    assert(not ns.preview and not ns.unlocked, "screen preview still active")
end
local function closed()
    assert(not panel:IsVisible() and not SettingsPanel:IsVisible() and not sim.activeCategory)
    assert(not panel:GetScript("OnUpdate") and not sim.focus)
    assert(not P.cast.kind and not P.cast.gcdTimer and not P.flight.root:IsShown())
end
local function click(b, which)
    assert(b:IsVisible(), "attempted to click a hidden control")
    b:GetScript("OnClick")(b, which or "LeftButton")
end
local function edit(key, text, cancel)
    local e = rows[key].edit
    assert(e:IsVisible(), key)
    e:SetFocus()
    assert(P.activeEdit == e and e:HasFocus() and e.highlight, key)
    e:SetText(text)
    e:GetScript(cancel and "OnEscapePressed" or "OnEnterPressed")(e)
    assert(not e:HasFocus() and not P.activeEdit, key)
    return e:GetText()
end
local function rgb(got, expected)
    for i = 1, 3 do assert(math.abs(got[i] - expected[i]) < 1e-6, "color component " .. i) end
end
local function reset(key)
    local clear = rows[key].clear
    assert(clear.clicks[1] == "RightButtonUp")
    click(clear, "RightButton")
end
local function combat(enabled)
    sim.combat = enabled
    sim.fire(enabled and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

combat(true)
Settings.OpenToCategory(category:GetID())
assert(P.locked:IsVisible() and not P.surface and not panel:GetScript("OnUpdate"))
combat(false)
opened()
HideUIPanel(SettingsPanel)
cmd("")
opened()
assert(not SkyCastOptions and P.scroll:GetScrollChild() == P.content)
assert(P.cast ~= ns.cast and P.flight ~= ns.flight)
assert(P.cast.bar:IsVisible() and not ns.cast.root:IsVisible())
cmd("settings")
closed()
Settings.OpenToCategory(category:GetID())
opened()

-- On every tab only the matching rows may remain visible. Exercise the
-- narrower layout too, including the resize hook and scroll reset.
local tabOf, onPage, total = {}, {}, 0
local counts, samples, modeCounts = {24, 16, 16, 14}, {1, 4, 1, 4}, {3, 2, 3, 2}
local kinds = {"cast", "channel", "empower", "110%", "1100%"}
assert(#ns.pages == #counts and #P.tabs == 2 and #P.modes == #kinds)
assert(P.tabs[1].label:GetText() == "施法条" and P.tabs[2].label:GetText() == "驭空术")
for i, page in ipairs(ns.pages) do
    onPage[i] = {}
    local n = 0
    for _, group in ipairs(page) do
        for _, field in ipairs(group) do
            n = n + 1
            local key = field.key
            assert(not onPage[i][key], "duplicate control " .. key)
            onPage[i][key] = true
            if not tabOf[key] then tabOf[key], total = i, total + 1
            else assert(i == 2 and tabOf[key] == 1 and (key == "models" or key == "flow"), key) end
            if key ~= "models" and key ~= "flow" then
                assert((key:match("^flight") ~= nil) == (i == 2 or i == 4), key)
            end
            if i > 2 then
                assert((field.kind == "color") == (n > (i == 3 and 6 or 4) and key ~= "empowerStages"), key)
            end
        end
    end
    assert(n == counts[i] and page.sample == samples[i], "page " .. i)
end
assert(total == 68 and tabOf.proc == 1 and tabOf.glow == 1)
for i = 1, 2 do assert(onPage[i].models and onPage[i].flow, "missing shared controls") end
assert(tabOf.empowerStages == 3 and tabOf.empowerColor == 3 and defaults.empowerStages)
for key in pairs(defaults) do assert(tabOf[key], "no control for " .. key) end
local function checkPage(i)
    local main = i > 2 and i - 2 or i
    assert(P.tab == i and P.sample == samples[i] and P.modes[P.sample].selected)
    assert(P.scroll:GetVerticalScroll() == 0 and P.appearance:IsVisible())
    for j, b in ipairs(P.tabs) do
        assert(b:IsVisible() and b.selected == (j == main), "main tab " .. j)
        assert(b.rule:IsVisible() == (j == main), "tab underline " .. j)
    end
    for j, b in ipairs(P.modes) do
        local visible = j >= samples[i] and j < samples[i] + modeCounts[i]
        assert(b:IsVisible() == visible, "page " .. i .. " preview " .. j)
    end
end
local function page(i)
    local main = i > 2 and i - 2 or i
    click(P.tabs[main])
    checkPage(main)
    if i > 2 then
        P.scroll:SetVerticalScroll(15)
        click(P.appearance)
        checkPage(i)
    end
end
local function tab(key)
    page(assert(tabOf[key], key))
    assert(rows[key]:IsVisible(), key)
end
for _, width in ipairs({480, 850}) do
    panel:SetWidth(width)
    panel:GetScript("OnSizeChanged")(panel, width, panel:GetHeight())
    for i = 1, #ns.pages do
        P.scroll:SetVerticalScroll(15)
        page(i)
        for key in pairs(tabOf) do
            if onPage[i][key] then
                local row = assert(rows[key], key)
                assert(row:IsVisible() and row:GetNumPoints() == 1, key)
                assert(row.caption:GetText() == ns.fields[key].label, key)
                assert(row:GetWidth() > 200 and row:GetWidth() <= P.content:GetWidth())
                local knob = row.action and row.action.knob
                if ns.fields[key].kind == "boolean" then
                    assert(knob and knob:IsVisible() and row.action:GetWidth() == 40, key)
                    assert(knob:GetPoint() == (db[key] and "RIGHT" or "LEFT"), key)
                else assert(not knob or not knob:IsVisible(), "stale switch " .. key) end
            else assert(not rows[key], "off-page control " .. key) end
        end
        for j, b in ipairs(P.modes) do
            if b:IsVisible() then
                click(b)
                sim.tick(0.1)
                assert(P.tab == i and P.sample == j and b.selected and P.cast.bar:IsVisible() == (j <= 3))
                assert(P.flight.root:IsVisible() == (j > 3))
                if j <= 3 then assert(P.cast.kind == kinds[j])
                else assert(P.flight.speed:IsVisible() and P.flight.label:GetText() == kinds[j]) end
            end
        end
        if i > 2 then
            click(P.appearance)
            checkPage(i - 2)
            click(P.appearance)
            checkPage(i)
            click(P.tabs[i - 2])
            checkPage(i - 2)
        end
    end
end

tab("castX")
assert(edit("castX", "-47") == "-47" and db.castX == -47)
assert(edit("castY", "−130") == "-130" and db.castY == -130)
assert(edit("castScale", "125%") == "125%" and db.castScale == 1.25)
local _, _, _, x, y = ns.cast.root:GetPoint()
assert(x * ns.cast.root:GetScale() == -47 and y * ns.cast.root:GetScale() == -130)
assert(edit("castWidth", "312") == "312" and ns.cast.bar:GetWidth() == 312)
assert(P.cast.bar:GetWidth() == 312 and edit("castWidth", "402", true) == "312")
for _, text in ipairs({"garbage", "", "1e999", "20a"}) do
    assert(edit("castWidth", text) == "312" and db.castWidth == 312, text)
end
assert(edit("castWidth", "159") == "160" and db.castWidth == 160)
click(rows.castWidth.minus)
assert(db.castWidth == 160)
assert(edit("castWidth", "551") == "550" and db.castWidth == 550)
click(rows.castWidth.plus)
assert(db.castWidth == 550)
click(rows.castWidth.minus)
assert(db.castWidth == 549)
shift = true
click(rows.castWidth.minus)
shift = false
assert(db.castWidth == 539)
reset("castWidth")
assert(db.castWidth == defaults.castWidth and P.cast.bar:GetWidth() == defaults.castWidth)
click(rows.cast.action)
assert(not db.cast and P.disabled:IsVisible() and not P.cast.bar:IsVisible())
assert(rows.cast.action.knob:GetPoint() == "LEFT")
click(rows.cast.action)
assert(db.cast and P.cast.bar:IsVisible() and not P.disabled:IsVisible())
assert(rows.cast.action.knob:GetPoint() == "RIGHT")
-- Both general pages update the same model and flow settings, but keep
-- coordinates, module switches and preview selection independent.
edit("flow", "65%")
click(rows.models.action)
assert(not db.models and P.sample <= 3)
tab("flightX")
assert(rows.flow.edit:GetText() == "65%" and not rows.models.action.selected)
click(rows.models.action)
edit("flow", "80%")
assert(db.models and P.sample >= 4)
tab("castX")
assert(rows.flow.edit:GetText() == "80%" and rows.models.action.selected)
reset("flow")
tab("flightX")
assert(rows.flow.edit:GetText() == "100%")
click(rows.flight.action)
assert(not db.flight and P.disabled:IsVisible() and not P.flight.root:IsVisible())
assert(rows.flight.action.knob:GetPoint() == "LEFT" and P.disabled:GetText():find("驭空术"))
click(rows.flight.action)
assert(db.flight and P.flight.root:IsVisible() and not P.disabled:IsVisible())
assert(rows.flight.action.knob:GetPoint() == "RIGHT")
edit("flightX", "61")
edit("flightY", "162")
assert(db.flightX == 61 and db.flightY == 162 and P.flight.speed:IsVisible())

tab("showIcon")
click(rows.showIcon.action)
assert(not db.showIcon and not P.cast.icon:IsVisible())
reset("showIcon")
assert(db.showIcon and P.cast.icon:IsVisible())
click(P.modes[2])
assert(P.cast.locked:IsVisible() and P.cast.locked:GetAlpha()==1)
click(rows.showShield.action)
assert(not P.cast.locked:IsVisible() and select(4, P.cast.time:GetPoint()) == -4)
if P.cast.shield then assert(not P.cast.shield:IsVisible(), "shield remains after disabling it") end
reset("showShield")
if not sim.noAtlas then
    assert(P.cast.shield:IsVisible() and select(4, P.cast.shield:GetPoint()) == -12)
    assert(select(4, P.cast.time:GetPoint()) == -16)
    assert(P.cast.proc and not ns.cast.proc, "preview allocated the live icon glow")
    for _, v in ipairs({P.cast, ns.cast}) do
        local level = v.shield:GetParent():GetFrameLevel()
        for _, other in ipairs({v.locked, v.time:GetParent(), v.name:GetParent(), v.edge,
            v.swipe, v.swipeEdge, v.icon:GetParent(), v.proc and v.proc:GetParent()}) do
            assert(level > other:GetFrameLevel(), "settings and live shield must render above cast content")
        end
    end
end
tab("flightMinSpeed")
assert(math.abs(P.flight.speed:GetValue()-0.077)<1e-6)
local dot = P.flight.whirl
local point, speed, edge, offset = dot:GetPoint()
assert(point == "CENTER" and speed == P.flight.speed and edge == "TOP" and offset == 0)
assert(dot:IsVisible() and dot.clip:GetAlpha()==1 and dot.clip:GetWidth()==16 and dot.clip:GetHeight()==16)
sim.tick(3)
local h = dot.clip:GetHeight()
assert(dot.clip:GetAlpha()<1 and dot.clip:GetWidth()==16 and h>0 and h<16)
local bottom, owner, anchor = dot.clip:GetPoint()
assert(bottom == "BOTTOM" and owner == dot and anchor == "BOTTOM")
sim.tick(0.3)
assert(dot.clip:GetHeight() > h and dot.clip:GetWidth() == 16, "preview dot should fill upward")
local wind = P.flight.wind[3].clip
assert(wind:GetHeight() == 16 and wind:GetWidth() > 0 and wind:GetWidth() < 16,
    "Second Wind preview must keep horizontal fill")
click(rows.flightWhirl.action)
assert(not P.flight.whirl:IsVisible() and P.flight.wind[1]:IsVisible())
reset("flightWhirl")
assert(P.flight.whirl:IsVisible())
edit("flightMaxSpeed", "1100%")
edit("flightMinSpeed", "100%")
assert(db.flightMinSpeed == 100 and db.flightMaxSpeed == 1100)
assert(math.abs(P.flight.speed:GetValue() - 0.01) < 1e-6)
assert(edit("flightMaxSpeed", "100%") == "1100%")
assert(edit("flightMinSpeed", "1200") == "100%")
assert(db.flightMinSpeed == 100 and db.flightMaxSpeed == 1100)

tab("empowerStages")
click(rows.empowerStages.action)
assert(not db.empowerStages and P.sample == 3 and P.cast.kind == "empower")
edit("empowerColor", "#339966")
local plain = P.cast.bar.fill.props.Gradient
assert(plain[2] == plain[3] and plain[2].r == 0.2 and plain[2].g == 0.6 and plain[2].b == 0.4)
reset("empowerStages")
local active = P.cast.bar.fill.props.Gradient
assert(db.empowerStages and active[2] == active[3] and active[2].r > active[2].g)
reset("empowerColor")
tab("castLow")
local old = ns.CopyValue(db.castLow)
click(rows.castLow.action)
assert(ColorPickerFrame:IsShown())
rgb({ColorPickerFrame:GetColorRGB()}, old)
sim.pickColor(0.2, 0.4, 0.6)
rgb(db.castLow, {0.2, 0.4, 0.6})
rgb(rows.castLow.swatch.props.ColorTexture, db.castLow)
assert(rows.castLow.edit:GetText() == "#336699")
sim.cancelColor()
rgb(db.castLow, old)
rgb(defaults.castLow, old)
assert(edit("castLow", " #3366ff ") == "#3366FF")
assert(edit("castLow", "#12345G") == "#3366FF")
rgb(db.castLow, {0.2, 0.4, 1})
click(rows.channelHigh.action)
sim.pickColor(0.4, 0.8, 0.2)
ColorPickerFrame:Hide()
assert(P.cast.kind == "channel" and rows.channelHigh.edit:GetText() == "#66CC33")
reset("channelHigh")
rgb(db.channelHigh, defaults.channelHigh)
tab("flightVigorTop")
edit("flightVigorTop", "#FF3300")
edit("flightWindBottom", "#33FF00")
edit("flightWhirlTop", "#FFCC33")
assert(not ns.flight.speed, "preview built the live flight bar")
sim.canFly, sim.mounted = true, true
sim.fire("PLAYER_CAN_GLIDE_CHANGED")
for _,v in ipairs({P.flight,ns.flight}) do
    local gold = v.whirl.orb.props.Gradient[3]
    rgb({gold.r,gold.g,gold.b},{1,0.8,0.2})
    for _,bar in ipairs(v.vigor) do
        local c = bar.fill.props.Gradient[3]
        rgb({c.r,c.g,c.b}, {1,0.2,0})
    end
    for _,slot in ipairs(v.wind) do
        local c = slot.orb.props.Gradient[2]
        rgb({c.r,c.g,c.b}, {0.2,1,0})
    end
end

tab("castFont")
click(rows.castFont.action)
assert(sim.menu.owner == rows.castFont.action and sim.menu.scrollHeight)
local items = sim.menu.items
assert(items[1].isSelected() and items[#items].text == "Font15")
items[#items]:Select()
assert(items[#items].isSelected() and not items[1].isSelected() and db.castFont == "Font15")
assert(P.cast.name.props.Font[1] == "Font15.ttf" and ns.cast.name.props.Font[1] == "Font15.ttf")
click(rows.castOutline.action)
sim.menu.items[2]:Select()
assert(db.castOutline == "THICKOUTLINE" and P.cast.name.props.Font[3] == db.castOutline)
tab("flightFontSize")
edit("flightFontSize", "18")
assert(P.flight.label.props.Font[2] == 18 and ns.flight.label.props.Font[2] == 18)
tab("glow")
assert(db.glow == 0.7)
click(rows.glow.minus)
assert(db.glow == 0.65 and rows.glow.edit:GetText() == "65%")
click(rows.proc.minus)
assert(db.proc == 0.95)

-- A timed-out confirmation or a change of tab must cancel page reset.
click(P.restore)
assert(P.confirm and db.glow == 0.65)
sim.tick(4.2)
assert(not P.confirm and db.glow == 0.65)
click(P.restore)
click(P.appearance)
checkPage(3)
assert(not P.confirm and db.glow == 0.65)
-- Each appearance page owns both fonts and colors for just its module.
click(P.restore)
click(P.restore)
assert(db.castFont == defaults.castFont and db.castOutline == defaults.castOutline)
rgb(db.castLow, defaults.castLow)
assert(db.flightFontSize == 18 and db.castX == -47 and db.glow == 0.65 and db.proc == 0.95)
rgb(db.flightVigorTop, {1, 0.2, 0})
edit("castLow", "#3366FF")
tab("flightFontSize")
click(P.restore)
click(P.restore)
assert(db.flightFontSize == defaults.flightFontSize and db.flightMinSpeed == 100)
rgb(db.flightVigorTop, defaults.flightVigorTop)
rgb(db.flightWhirlTop, defaults.flightWhirlTop)
rgb(db.castLow, {0.2, 0.4, 1})
click(P.undo)
for key, expected in pairs(defaults) do
    if type(expected) == "table" then
        rgb(db[key], expected)
        assert(db[key] ~= expected and db[key] ~= P.snapshot[key], key)
    else assert(db[key] == expected, "undo failed for " .. key) end
end

-- Page reset restores the shared controls and the selected module only.
for _, module in ipairs({"cast", "flight"}) do
    local other = module == "cast" and "flight" or "cast"
    tab(other .. "Width")
    edit(other .. "Width", "339")
    tab(module .. "Width")
    edit(module .. "Width", "311")
    edit("flow", "45%")
    click(rows.models.action)
    click(P.restore)
    click(P.restore)
    assert(db[module .. "Width"] == defaults[module .. "Width"] and db[other .. "Width"] == 339)
    tab(other .. "Width")
    assert(rows.flow.edit:GetText() == "100%" and rows.models.action.selected)
    reset(other .. "Width")
end

tab("castX")
edit("castScale", "125%")
tab("flightScale")
edit("flightScale", "80%")
click(P.drag)
closed()
assert(P.back:IsVisible() and ns.preview and ns.unlocked)
for key, offset in pairs({cast = {-76, -201}, flight = {53, 172}}) do
    local r = ns[key].root
    local h = r.handle
    assert(h:IsVisible())
    h:GetScript("OnDragStart")(h)
    assert(h.dragging and r.moving)
    local px, py = UIParent:GetCenter()
    r.cx, r.cy = (px + offset[1]) / r:GetScale(), (py + offset[2]) / r:GetScale()
    h:GetScript("OnDragStop")(h)
    assert(not h.dragging and not r.moving)
    assert(db[key .. "X"] == offset[1] and db[key .. "Y"] == offset[2])
end
click(P.back)
opened()
assert(P.tab == 2 and rows.flightY.edit:GetText() == "172")
tab("castX")
assert(rows.castX.edit:GetText() == "-76")
assert(P.snapshot.castX == defaults.castX and P.snapshot.flightY == defaults.flightY,
       "returning from drag must preserve the original undo snapshot")
HideUIPanel(SettingsPanel)
closed()
cmd("")
opened()
edit("castX", "203")
click(P.undo)
assert(db.castX == -76, "reopen did not capture current coordinates")
click(P.world)
closed()
assert(P.back:IsVisible() and ns.preview and not ns.unlocked)
click(P.back)
opened()

-- Lockdown interrupts editing, active previews and deferred picker callbacks.
local e = rows.castX.edit
local beforeCombat = P.snapshot
e:SetFocus()
e:SetText("222")
combat(true)
assert(not e:HasFocus() and db.castX == -76 and not P.surface:IsVisible() and P.locked:IsVisible())
assert(not panel:GetScript("OnUpdate"))
cmd("unlock")
assert(not ns.preview)
combat(false)
opened()
assert(e:GetText() == "-76")
assert(P.snapshot == beforeCombat)
tab("castLow")
click(rows.castLow.action)
local pending = ColorPickerFrame.info
combat(true)
pending.swatchFunc()
combat(false)
opened()
ColorPickerFrame.r = 0.11
pending.swatchFunc()
rgb(db.castLow, old)
ColorPickerFrame:Hide()
click(P.drag)
combat(true)
closed()
assert(not ns.preview and not ns.unlocked and not P.back:IsVisible())
cmd("")
closed()
combat(false)

-- All tab and model allocations are warm. Reopening must reuse widgets.
local frames, objects = #sim.frames, #sim.objects
for i = 1, 24 do
    cmd(i % 2 == 0 and "settings" or "")
    opened()
    local index = (i - 1) % #ns.pages + 1
    page(index)
    local mode = samples[index] + math.floor((i - 1) / #ns.pages) % modeCounts[index]
    click(P.modes[mode])
    assert(P.sample == mode)
    sim.tick(0.1)
    HideUIPanel(SettingsPanel)
    closed()
end
assert(#sim.frames == frames and #sim.objects == objects, "reopening allocated more widgets")
assert(db.castX == -76 and db.flightY == 172)
print(("PASS Settings canvas: %d tabs / %d pages / %d fields, 5 previews, edits, colors, fonts, reset / undo, drag / return, combat, 24 reopen cycles"):format(#P.tabs, #ns.pages, total))
