-- Lua 5.1. Run from the repository root, or with verify.py.
local sim = dofile("tests/wow.lua")
sim.installSettings()
local ns = {}
SkyCastDB = nil
for _, file in ipairs({"Visuals", "Config", "CastView", "FlightView", "CastDriver",
                       "FlightDriver", "Settings", "Core"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD", true, false)
local cmd, db, P = SlashCmdList.SKYCAST, ns.db, ns.options
local function click(button, which)
    assert(button:IsVisible(), "attempted to click a hidden button")
    button:GetScript("OnClick")(button, which or "LeftButton")
end
local function edit(key, text)
    local editor = P.controls[key].edit
    assert(editor:IsVisible(), key)
    editor:SetFocus()
    editor:SetText(text)
    editor:GetScript("OnEnterPressed")(editor)
    assert(not editor:HasFocus() and not P.activeEdit, "stale editor " .. key)
    return editor:GetText()
end
local function near(got, expected, context)
    assert(math.abs(got-expected) < 1e-6, context .. " expected " .. expected .. ", got " .. got)
end
local function color(expected, context)
    for i = 1, 3 do
        near(db.castLow[i], expected[i], context .. " DB")
        near(P.controls.castLow.swatch.props.ColorTexture[i], expected[i], context .. " swatch")
    end
end
local function appearance()
    click(P.tabs[1])
    click(P.appearance)
    assert(P.tab == 3 and P.controls.castLow and P.controls.castFont)
end
local function roundTrip(action)
    if action == "page" then
        click(P.tabs[2])
        click(P.appearance)
        assert(P.tab == 4 and P.controls.flightFont and P.controls.flightLow)
        appearance()
    elseif action == "reopen" then
        HideUIPanel(SettingsPanel)
        cmd("")
        if P.tab ~= 3 then appearance() end
    elseif action == "combat" then
        sim.combat = true
        sim.fire("PLAYER_REGEN_DISABLED")
        assert(P.locked:IsVisible() and not P.surface:IsVisible())
        sim.combat = false
        sim.fire("PLAYER_REGEN_ENABLED")
        assert(P.surface:IsVisible() and not P.locked:IsVisible())
    elseif action == "field" then
        click(P.controls.castLow.clear, "RightButton")
    elseif action == "reset" then
        click(P.restore)
        click(P.restore)
    elseif action == "undo" then
        click(P.undo)
    elseif action == "command" then
        cmd("reset")
    elseif action == "manual" then
        edit("castLow", "#336699")
    else
        error("unexpected action " .. action)
    end
    assert(P.tab == 3 and P.controls.castLow.action:IsVisible())
end

cmd("")
appearance()
-- Keep the original value, live picker value and restored value distinct.
-- Deliver callbacks even after the picker is hidden, as a deferred event
-- can reach a reactivated field at the same pooled row and page.
for _, action in ipairs({"field", "reset", "undo", "command", "manual", "page", "combat", "reopen"}) do
    edit("castLow", "#110000")
    click(P.controls.castLow.action)
    local old = assert(ColorPickerFrame.info)
    sim.pickColor(0.4, 0.1, 0.3)
    color({0.4, 0.1, 0.3}, "live picker")
    roundTrip(action)
    if action == "field" or action == "reset" or action == "undo" or action == "command" then
        color(ns.defaults.castLow, action)
    elseif action == "manual" then color({0.2, 0.4, 0.6}, action) end
    local expected = ns.CopyValue(db.castLow)
    old.cancelFunc()
    color(expected, action .. " stale cancel")
    ColorPickerFrame.r, ColorPickerFrame.g, ColorPickerFrame.b = 0.9, 0.6, 0.1
    old.swatchFunc()
    color(expected, action .. " stale swatch")
    ColorPickerFrame:Hide()
end
-- A current cancel must still restore exactly the pre-picker color.
edit("castLow", "#336699")
click(P.controls.castLow.action)
sim.pickColor(0.7, 0.5, 0.4)
color({0.7, 0.5, 0.4}, "first swatch change")
sim.pickColor(0.3, 0.2, 0.1)
color({0.3, 0.2, 0.1}, "second swatch change")
sim.cancelColor()
color({0.2, 0.4, 0.6}, "active cancel")

for _, action in ipairs({"page", "combat", "reopen", "reset", "undo"}) do
    click(P.controls.castFont.action)
    local pending = sim.menu.items[2]
    roundTrip(action)
    local before = db.castFont
    assert(before ~= "@chat")
    pending:Select()
    assert(db.castFont == before, "old font menu changed the current session after " .. action)
end
click(P.controls.castFont.action)
sim.menu.items[2]:Select()
assert(db.castFont == "@chat", "current font menu no longer works")

click(P.tabs[1])
assert(edit("castWidth", "312") == "312")
for _, invalid in ipairs({"3%01", "333%", "%342", "329%%"}) do
    assert(edit("castWidth", invalid) == "312" and db.castWidth == 312, invalid)
end
assert(edit("castScale", "125%") == "125%")
for _, invalid in ipairs({"1%40", "%170", "175%%", "145%5%"}) do
    assert(edit("castScale", invalid) == "125%", invalid)
    near(db.castScale, 1.25, "invalid percent input")
end
click(P.tabs[2])
assert(edit("flightMinSpeed", "111%") == "111%" and db.flightMinSpeed == 111)
assert(edit("flightMinSpeed", "1%22") == "111%" and db.flightMinSpeed == 111)
HideUIPanel(SettingsPanel)

-- The quick panel steps by 10 percentage points even for values entered
-- with 1% precision in the full settings panel.
cmd("quick")
local function step(row, symbol)
    for _, b in ipairs(SkyCastOptions.children) do
        if b.kind == "Button" and b.label:GetText() == symbol and select(5,b:GetPoint()) == -147-(row-1)*32 then
            click(b)
            return
        end
    end
    error("missing quick step " .. row .. symbol)
end
step(4, "+")
near(db.castScale, 1.35, "quick cast scale increment")
step(4, "−")
near(db.castScale, 1.25, "quick cast scale decrement")
cmd("glow 0.63")
step(3, "+")
near(db.glow, 0.73, "quick glow increment")
step(3, "−")
near(db.glow, 0.63, "quick glow decrement")
cmd("quick")

-- A drag's implicit OnHide stop must not overwrite the freshly reset
-- coordinates. Exercise both scaled anchors and both late drag callbacks.
for _, key in ipairs({"cast", "flight"}) do
    cmd("scale 1.25")
    cmd("unlock")
    local root = ns[key].root
    local handle = root.handle
    handle:GetScript("OnDragStart")(handle)
    assert(handle.dragging and root.moving)
    root.cx, root.cy = 880, 530
    cmd("reset")
    assert(not ns.preview and not ns.unlocked and not handle.dragging and not root.moving)
    handle:GetScript("OnDragStop")(handle)
    local _, owner, _, x, y = root:GetPoint()
    assert(owner == UIParent)
    for axis, offset in pairs({X=x, Y=y}) do
        local field = key .. axis
        near(db[field], ns.defaults[field], field .. " reset during drag")
        near(offset * root:GetScale(), ns.defaults[field], field .. " anchor")
    end
end
print("PASS stale color and font callbacks, valid percent syntax, quick step precision and reset during drag")
