-- Lua 5.1, run from the repository root or as an extra case for verify.py.
local sim = dofile("tests/wow.lua")
sim.noModels, sim.noAtlas = NO_MODELS == true, NO_ATLAS == true
sim.installSettings()
SkyCastDB = nil
local media = {}
function media:List(kind) assert(kind == "font") return {"Pool A", "Pool B"} end
function media:Fetch(kind, key) assert(kind == "font") return key .. ".ttf" end
function LibStub(key) if key == "LibSharedMedia-3.0" then return media end end
local ns = {}
for _, file in ipairs({"Visuals", "Config", "CastView", "FlightView", "CastDriver",
                       "FlightDriver", "Settings", "Core"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD", true, false)
local P, db, cmd = ns.options, ns.db, SlashCmdList.SKYCAST
local panel = assert(sim.category).frame
local function lazy(view, context)
    assert(view and view.root and not view.root:IsVisible(), context .. " missing hidden root")
    assert(not view.speed and not view.label and not view.whirl and not view.flow,
        context .. " allocated flight artwork prematurely")
end
lazy(ns.flight, "login")
assert(not P.surface, "settings built before opening")
cmd("settings")
assert(P.cast and P.cast.bar:IsVisible() and P.cast ~= ns.cast, "missing independent cast preview")
lazy(P.flight, "first cast preview")
local liveRoot, previewRoot = ns.flight.root, P.flight.root
assert(liveRoot ~= previewRoot)

local function click(button, which)
    assert(button and button:IsVisible(), "missing visible button")
    button:GetScript("OnClick")(button, which or "LeftButton")
end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) == "number" then return math.abs(a - b) < 1e-6 end
    if type(a) ~= "table" then return a == b end
    for i = 1, 3 do if not same(a[i], b[i]) then return false end end
    return true
end
local function changedOnly(before, key)
    for k, value in pairs(before) do
        assert(k == key or same(db[k], value), key .. " callback changed " .. k)
    end
end
local function edit(key, text, expected)
    local before = ns.Snapshot()
    local e = assert(P.controls[key].edit)
    e:SetFocus()
    e:SetText(text)
    e:GetScript("OnEnterPressed")(e)
    assert(not P.activeEdit and not sim.focus and same(db[key], expected), "bad edit for " .. key)
    changedOnly(before, key)
end
local function toggle(key)
    local before = ns.Snapshot()
    click(P.controls[key].action)
    assert(db[key] == not before[key], "wrong toggle for " .. key)
    changedOnly(before, key)
end

-- Index rows in display order without depending on the pool's private tables.
local tabOf, slots, maxRows = {}, {}, 0
assert(#ns.pages == 4 and #P.tabs == 2 and #P.modes == 5)
for i, page in ipairs(ns.pages) do
    for _, group in ipairs(page) do
        for _, field in ipairs(group) do tabOf[field.key] = tabOf[field.key] or i end
    end
end
local function inspect(index)
    assert(P.tab == index and not P.activeEdit and not sim.focus, "stale tab or edit state")
    local n, seen = 0, {}
    for _, group in ipairs(ns.pages[index]) do
        for _, field in ipairs(group) do
            local key, kind = field.key, field.kind
            local row = assert(P.controls[key], "missing row " .. key)
            n = n + 1
            assert(not seen[row] and row:IsVisible() and row:GetNumPoints() == 1, key)
            assert(row.caption:GetText() == field.label and row.clear:IsVisible(), "stale row " .. key)
            assert(not slots[n] or slots[n] == row, "replaced display slot " .. n .. " for " .. key)
            seen[row], slots[n] = key, row
            local function visible(widget) return widget and widget:IsVisible() or false end
            assert(visible(row.edit) == (kind == "number" or kind == "color"), key .. " editor")
            assert(visible(row.action) == (kind ~= "number"), key .. " action")
            assert(visible(row.swatch) == (kind == "color"), key .. " swatch")
            assert(visible(row.minus) == (kind == "number") and visible(row.plus) == (kind == "number"),
                key .. " step controls")
        end
    end
    for key, row in pairs(P.controls) do
        assert(seen[row] == key, "off-page control still mapped: " .. key)
    end
    maxRows = math.max(maxRows, n)
    assert(maxRows <= 24, "more than 24 settings rows")
    for i = n + 1, maxRows do assert(not slots[i]:IsVisible(), "unused row still visible") end
end
local function page(index)
    local main = index > 2 and index - 2 or index
    click(P.tabs[main])
    inspect(main)
    if index > 2 then
        click(P.appearance)
        inspect(index)
    end
end
local function tab(key)
    page(assert(tabOf[key], key))
end
inspect(tabOf.castX)
-- A tab click commits an active edit before that same slot is rebound.
local before = ns.Snapshot()
local pos = P.controls.castX
pos.edit:SetFocus()
pos.edit:SetText("-137")
click(P.appearance)
inspect(3)
assert(db.castX == -137 and P.controls.castShadow == pos, "edit lost on tab switch")
changedOnly(before, "castX")
toggle("castShadow")
toggle("castShadow")
tab("showShield")
toggle("showShield")
toggle("showShield")
lazy(P.flight, "cast-only edits")
lazy(ns.flight, "cast-only edits")

-- A picker that outlives its page may be ignored or update its original
-- color. It must never write into the percentage editor in the same slot.
tab("castScale")
local scale = P.controls.castScale
edit("castScale", "120%", 1.2)
tab("castLow")
assert(P.controls.castLow == scale)
click(scale.action)
sim.pickColor(0.11, 0.22, 0.33)
assert(same(db.castLow, {0.11, 0.22, 0.33}))
local picker = assert(ColorPickerFrame.info)
tab("castX")
before = ns.Snapshot()
ColorPickerFrame.r, ColorPickerFrame.g, ColorPickerFrame.b = 0.81, 0.72, 0.63
picker.swatchFunc()
changedOnly(before, "castLow")
picker.cancelFunc()
changedOnly(before, "castLow")
ColorPickerFrame:Hide()
assert(P.controls.castScale == scale and scale.edit:GetText() == "120%" and db.castScale == 1.2)
assert(pos.edit:GetText() == "-137" and db.castX == -137)
click(pos.plus)
assert(db.castX == -136)
click(pos.minus)
assert(db.castX == -137)

-- Recycle the first row between a font menu and both module switches.
-- Row nine changes from the spell-name switch to a percentage editor.
tab("castFont")
local first = P.controls.castFont
click(first.action)
local menu = assert(sim.menu).items
menu[#menu]:Select()
assert(db.castFont == "Pool B" and P.cast.name.props.Font[1] == "Pool B.ttf")
click(first.action)
local pendingItem = sim.menu.items[#menu - 1]
tab("showSpell")
local spell = P.controls.showSpell
assert(P.controls.cast == first)
toggle("cast")
toggle("showSpell")
before = ns.Snapshot()
pendingItem:Select()
changedOnly(before, "castFont")
assert(db.cast == false and db.showSpell == false)
toggle("showSpell")
toggle("cast")
lazy(P.flight, "cast-only menus")
lazy(ns.flight, "before flight preview")
tab("flightMinSpeed")
assert(P.flight.root == previewRoot and P.flight.speed:IsVisible(), "flight preview not built in its root")
assert(P.controls.flight == first and P.controls.flightMinSpeed == spell)
edit("flightMinSpeed", "40%", 40)
toggle("flightWind")
assert(not P.flight.wind[1]:IsVisible())
toggle("flightWind")
lazy(ns.flight, "flight preview should not create the live bar")
local previewSpeed = P.flight.speed

-- Same-kind cells are also rebound. Neither a stale font selection nor a
-- stale color picker may change the matching control on the other module.
tab("castFont")
click(first.action)
pendingItem = sim.menu.items[#sim.menu.items]
click(scale.action)
picker = assert(ColorPickerFrame.info)
tab("flightFont")
assert(P.controls.flightFont == first and P.controls.flightText == scale)
before = ns.Snapshot()
pendingItem:Select()
changedOnly(before, "castFont")
before = ns.Snapshot()
ColorPickerFrame.r, ColorPickerFrame.g, ColorPickerFrame.b = 0.42, 0.63, 0.84
picker.swatchFunc()
changedOnly(before, "castLow")
picker.cancelFunc()
changedOnly(before, "castLow")
ColorPickerFrame:Hide()
assert(db.flightFont == ns.defaults.flightFont and same(db.flightText, ns.defaults.flightText))

local function cycle(round)
    for i = 1, #ns.pages do
        page(i)
        for j, mode in ipairs(P.modes) do
            if mode:IsVisible() then
                click(mode)
                assert(P.sample == j)
            end
        end
        if i > 2 then
            click(P.appearance)
            inspect(i - 2)
        end
    end
    tab("castX")
    edit("castX", tostring(100 + round), 100 + round)
    tab("flow")
    edit("flow", "65%", 0.65)
    local castFlow = P.controls.flow
    page(2)
    assert(P.controls.flow ~= castFlow and P.controls.flow.edit:GetText() == "65%")
    edit("flow", "70%", 0.7)
    page(1)
    assert(P.controls.flow == castFlow and castFlow.edit:GetText() == "70%")
    edit("flow", "65%", 0.65)
    tab("channelLow")
    edit("channelLow", "#336699", {0.2, 0.4, 0.6})
    local row = P.controls.channelLow
    assert(same(row.swatch.props.ColorTexture, db.channelLow))
    click(row.clear, "RightButton")
    assert(same(db.channelLow, ns.defaults.channelLow))
    tab("flightText")
    edit("flightText", "#663399", {0.4, 0.2, 0.6})
    assert(same(scale.swatch.props.ColorTexture, db.flightText))
    click(scale.clear, "RightButton")
    assert(same(db.flightText, ns.defaults.flightText))
    tab("castFont")
    click(first.action)
    local items = sim.menu.items
    items[#items - round % 2]:Select()
    assert(db.castFont == (round % 2 == 0 and "Pool B" or "Pool A"))
    tab("flightFont")
    click(first.action)
    items = sim.menu.items
    items[#items - 1 + round % 2]:Select()
    assert(db.flightFont == (round % 2 == 0 and "Pool A" or "Pool B"))
    assert(P.flight.label.props.Font[1] == db.flightFont .. ".ttf" and db.castFont ~= db.flightFont)
    tab("showSpell")
    toggle("showSpell")
    toggle("showSpell")
    assert(db.castX == 100 + round and db.castScale == 1.2 and db.flightMinSpeed == 40 and db.flow == 0.65)
    assert(P.flight.speed == previewSpeed)
    lazy(ns.flight, "preview cycle")
end
cycle(0)
assert(maxRows == 24)
local frames, objects = #sim.frames, #sim.objects
for n = 1, 12 do
    HideUIPanel(SettingsPanel)
    cmd("")
    panel:SetWidth(n % 2 == 0 and 850 or 480)
    panel:GetScript("OnSizeChanged")(panel, panel:GetWidth(), panel:GetHeight())
    cycle(n)
end
assert(#sim.frames == frames and #sim.objects == objects, "pooled controls grew after warmup")
HideUIPanel(SettingsPanel)
sim.canFly, sim.mounted, sim.air, sim.speed = true, true, true, 7.7
sim.fire("PLAYER_IS_GLIDING_CHANGED")
local liveSpeed = assert(ns.flight.speed, "no bar on first real flight")
assert(ns.flight.root == liveRoot and liveSpeed ~= previewSpeed and liveSpeed:IsVisible())
assert(same(liveSpeed:GetValue(), (110 - 40) / (db.flightMaxSpeed - 40)), "pre-mount edits lost")
sim.canFly, sim.mounted, sim.air, sim.speed = false, false, false, 0
sim.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
assert(not liveSpeed:IsVisible())
sim.canFly, sim.mounted = true, true
sim.fire("PLAYER_CAN_GLIDE_CHANGED")
assert(ns.flight.speed == liveSpeed and liveSpeed:IsVisible(), "remount replaced live bar")
print("PASS 24 pooled rows, shared flow settings, deferred callbacks, 12 resize/reopen cycles and independent lazy flight views")
