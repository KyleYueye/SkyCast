-- Standalone Lua 5.1 regression test. Run from the repository root.
local sim = dofile("tests/wow.lua")
local ns = {}
SkyCastDB = nil
for _, file in ipairs({"Visuals", "Config", "CastView", "FlightView", "CastDriver",
                       "FlightDriver", "Settings", "Core"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD", true, false)
local db, defaults, cmd = ns.db, ns.defaults, SlashCmdList.SKYCAST
local cast, flight = ns.cast, ns.flight
local function checkRootStrata()
    local castLayer, flightLayer = cast.root.props.FrameStrata, flight.root.props.FrameStrata
    assert(castLayer and castLayer[1] == "HIGH", "cast root must be on HIGH")
    assert(flightLayer and flightLayer[1] == "MEDIUM", "flight root must remain on MEDIUM")
end
checkRootStrata()
for _, key in ipairs({"flightHints", "flightTimerSize"}) do
    assert(defaults[key] == nil and ns.fields[key] == nil, "obsolete flight option: " .. key)
end
assert(not flight.speed, "flight art allocated at idle login")
sim.speed, sim.canFly, sim.mounted, sim.air = 7.7, true, true, true
sim.fire("PLAYER_IS_GLIDING_CHANGED")
local whirl = assert(flight.whirl, "Whirling Surge dot missing")
assert(defaults.flightWhirl == true and db.flightWhirl == true, "Whirling Surge disabled by default")
assert(ns.fields.flightWhirlTop.kind == "color" and ns.fields.flightWhirlBottom.kind == "color",
    "missing independent Whirling Surge colors")
-- Include orphaned children in this check. The single cooldown dot can
-- show an unknown marker, but no timer text, cooldown widget or extra bar.
local allowed = {[flight.speed] = true, [flight.label] = true, [flight.unknown] = true}
allowed[whirl.unknown] = true
for _, bar in ipairs(flight.vigor) do allowed[bar] = true end
for _, slot in ipairs(flight.wind) do allowed[slot.unknown] = true end
local function checkFlightWidgets(parent)
    for _, widget in ipairs(parent.children) do
        if widget:IsVisible() then
            if widget.kind == "FontString" or widget.kind == "StatusBar" or widget.kind == "Cooldown" then
                assert(allowed[widget], "unexpected flight timer or indicator: " .. widget.kind)
            end
            checkFlightWidgets(widget)
        end
    end
end
local function near(got, want, label)
    assert(type(got) == "number" and math.abs(got - want) < 1e-6,
        label .. ": expected " .. tostring(want) .. ", got " .. tostring(got))
end
local function apply(fields)
    for key, value in pairs(fields) do db[key] = value end
    ns.ApplySettings()
end
local function sameColor(color, rgb)
    return color.r == rgb[1] and color.g == rgb[2] and color.b == rgb[3]
end
local function checkWhirlStyle()
    assert(flight.whirl == whirl, "Whirling Surge dot recreated")
    assert(whirl:GetWidth() == 16 and whirl:GetHeight() == 16, "Whirling Surge dot dimensions")
    local point, owner, anchor, x = whirl:GetPoint()
    assert(whirl:GetNumPoints() == 1 and point == "CENTER" and owner == flight.speed
        and anchor == "TOP" and x == 0, "Whirling Surge must track the top center of the speed bar")
    local function dotGeometry(dot, edge)
        local clip, orb = dot.clip, dot.orb
        local a, parent, b, dx, dy = clip:GetPoint()
        assert(clip:GetNumPoints() == 1 and a == edge and parent == dot and b == edge
            and dx == 0 and dy == 0 and clip.props.ClipsChildren[1], "wrong dot fill anchor " .. edge)
        local center, slot, target, ox, oy = orb:GetPoint()
        assert(orb:GetParent() == clip and orb:GetNumPoints() == 1 and center == "CENTER"
            and slot == dot and target == "CENTER" and ox == 0 and oy == 0, "orb not centered on full dot")
        assert(orb:GetWidth() == orb:GetHeight(), "orb distorted by clipping")
    end
    dotGeometry(whirl, "BOTTOM")
    assert(whirl.clip:GetWidth() == 16, "vertical clip changed width")
    local gradient = whirl.orb.props.Gradient
    assert(gradient[1] == "VERTICAL" and sameColor(gradient[2], db.flightWhirlBottom)
        and sameColor(gradient[3], db.flightWhirlTop), "Whirling Surge gradient or direction")
    for _, slot in ipairs(flight.wind) do
        dotGeometry(slot, "LEFT")
        assert(slot.clip:GetHeight() == 16, "horizontal clip changed height")
        local wind = slot.orb.props.Gradient
        assert(slot ~= whirl and sameColor(wind[2], db.flightWindBottom)
            and sameColor(wind[3], db.flightWindTop), "Whirling Surge changed a Second Wind dot")
    end
    local count = 0
    local function countDots(parent)
        for _, child in ipairs(parent.children) do
            if child.orb and child.clip and child.unknown then count = count + 1 end
            countDots(child)
        end
    end
    countDots(flight.root)
    assert(count == 4, "expected three Second Wind dots and one Whirling Surge dot")
end
local function checkSpeed(fill)
    assert(flight.speed:IsVisible() and flight.label:IsVisible(), "live speed hidden")
    assert(flight.label:GetText() == "110%", "actual speed changed with the display range")
    near(flight.speed:GetValue(), fill, "live speed fill")
    assert(flight.spark:IsVisible() == (fill > 0), "speed spark left at empty boundary")
    checkFlightWidgets(flight.root)
end

near(defaults.flightMinSpeed, 0, "default minimum")
near(defaults.flightMaxSpeed, 10000 / 7, "default maximum")
checkSpeed(0.077)
checkWhirlStyle()
local colors = whirl.orb.props.Gradient
assert(not sameColor(colors[2], db.flightWindBottom) or not sameColor(colors[3], db.flightWindTop),
    "new dot indistinguishable from Second Wind")
apply({flightWhirlBottom = {0.12, 0.34, 0.56}, flightWhirlTop = {0.85, 0.76, 0.42}})
checkWhirlStyle()
apply({flightWhirl = false})
assert(not whirl:IsVisible() and flight.wind[1]:IsVisible(), "live cooldown dot toggle")
apply({flightWhirl = true})
assert(whirl:IsVisible(), "live cooldown dot did not return")
apply({flightDecor = false, flightWidth = 217, flightHeight = 15})
checkWhirlStyle()
apply({flightDecor = true, flightWidth = defaults.flightWidth, flightHeight = defaults.flightHeight})
checkWhirlStyle()
-- No tick or event between settings edits and assertions. A mounted player
-- must see the new range even before the driver's next polling interval.
apply({flightMinSpeed = 0, flightMaxSpeed = 1100})
checkSpeed(0.1)
apply({flightMinSpeed = 150})
checkSpeed(0)
apply({flightMinSpeed = 50, flightMaxSpeed = 1250})
checkSpeed(0.05)
apply({flightMinSpeed = 0, flightMaxSpeed = 100})
checkSpeed(1)
apply({flightMinSpeed = 0, flightMaxSpeed = 1100})
checkSpeed(0.1)
near(defaults.flightMaxSpeed, 10000 / 7, "defaults changed during live edits")

local edited = {
    castWidth = 300, castHeight = 32, castX = 65, castY = -180, castScale = 1.2,
    flightWidth = 400, flightHeight = 36, flightX = -76, flightY = 140, flightScale = 0.8,
    iconScale = 1.3, castFontSize = 17, flightFontSize = 15,
    showIcon = true, flightWind = true, flightSpeedText = true,
}
local function checkLayout(key, view, bar)
    local frame = view.root
    local w, h, scale = edited[key .. "Width"], edited[key .. "Height"], edited[key .. "Scale"]
    assert(frame:IsVisible() and bar:IsVisible(), key .. " preview missing")
    near(frame:GetWidth(), w, key .. " frame width")
    near(frame:GetHeight(), h, key .. " frame height")
    near(bar:GetWidth(), w, key .. " bar width")
    near(bar:GetHeight(), h, key .. " bar height")
    near(frame:GetScale(), scale, key .. " scale")
    local point, parent, anchor, x, y = frame:GetPoint()
    assert(frame:GetNumPoints() == 1 and point == "CENTER" and parent == UIParent and
           anchor == "CENTER", key .. " must have a single screen-center anchor")
    near(x * scale, edited[key .. "X"], key .. " scaled X")
    near(y * scale, edited[key .. "Y"], key .. " scaled Y")
end
local function checkVisibility(icon, wind, speedText, showWhirl)
    assert(cast.icon:IsVisible() == icon and cast.swipe:IsVisible() == icon, "icon / swipe visibility")
    if cast.proc then assert(cast.proc:IsVisible() == icon, "orphaned Proc animation") end
    assert(#flight.wind == 3, "expected three Second Wind slots")
    for _, slot in ipairs(flight.wind) do
        assert(slot:IsVisible() == wind, "Second Wind visibility")
    end
    assert(whirl:IsVisible() == (showWhirl ~= false), "independent Whirling Surge visibility")
    assert(flight.label:IsVisible() == speedText, "speed text visibility")
    assert(cast.bar:IsVisible() and flight.speed:IsVisible(), "component toggle hid a bar")
    checkFlightWidgets(flight.root)
end
apply(edited)
cmd("test")
assert(ns.preview, "preview did not start")
checkLayout("cast", cast, cast.bar)
checkLayout("flight", flight, flight.speed)
checkWhirlStyle()
near(cast.icon:GetEffectiveScale() / cast.root:GetEffectiveScale(), edited.iconScale, "icon scale")
near(cast.name.props.Font[2], edited.castFontSize, "spell name font size")
near(flight.label.props.Font[2], edited.flightFontSize, "flight speed font size")
checkVisibility(true, true, true)
apply({showIcon = false})
checkVisibility(false, true, true)
apply({showIcon = true, flightWind = false})
checkVisibility(true, false, true)
apply({flightWind = true, flightSpeedText = false})
checkVisibility(true, true, false)
apply({flightSpeedText = true})
checkVisibility(true, true, true)
apply({flightWhirl = false})
checkVisibility(true, true, true, false)
apply({flightWhirl = true})
checkVisibility(true, true, true)

-- Cover every preview phase before measuring lazy model/stage allocations.
for i = 1, 12 do
    sim.tick(1)
    checkFlightWidgets(flight.root)
end
local frameCount, objectCount = #sim.frames, #sim.objects
for i = 1, 24 do
    local enabled = i % 2 == 0
    apply({castWidth = enabled and edited.castWidth or 280,
           flightHeight = enabled and edited.flightHeight or 30,
           showIcon = enabled, flightWind = enabled, flightSpeedText = enabled, flightWhirl = enabled})
    checkVisibility(enabled, enabled, enabled, enabled)
    near(cast.bar:GetWidth(), enabled and edited.castWidth or 280, "preview width update")
    near(flight.speed:GetHeight(), enabled and edited.flightHeight or 30, "preview height update")
end
assert(cast == ns.cast and flight == ns.flight, "settings replaced an existing view")
assert(#sim.frames == frameCount and #sim.objects == objectCount, "settings allocated more widgets")
checkLayout("cast", cast, cast.bar)
checkLayout("flight", flight, flight.speed)
checkWhirlStyle()
-- Strata order the two bars in the game UI. Frame levels order the shield
-- and artwork within the cast bar, including lazily created drag handles.
local function checkCastLayers()
    checkRootStrata()
    local top, layer = cast.shield:GetParent(), cast.shield.props.DrawLayer
    assert(top:GetObjectType() == "Frame" and top:GetParent() == cast.locked,
        "shield needs a dedicated top frame")
    assert(layer and layer[1] == "OVERLAY" and layer[2] == 7, "shield overlay priority")
    local function visit(parent)
        for _, child in ipairs(parent.children) do
            if child.frame then
                local strata = child.props.FrameStrata
                assert(not strata or strata[1] == "PARENT" or strata[1] == "HIGH",
                    "cast child overrides the HIGH stratum")
                assert(child == top or child:GetFrameLevel() < top:GetFrameLevel(),
                    "shield shares or falls below a cast layer")
                visit(child)
            end
        end
    end
    visit(cast.root)
end
cmd("unlock")
sim.tick(3)
assert(cast.root.handle:IsVisible() and cast.shield:IsVisible() and cast.locked:GetAlpha() == 1,
    "locked channel and drag handle must be visible together")
checkCastLayers()
cmd("lock")
assert(not ns.preview and not cast.root:IsVisible(), "preview leaked into live state")
checkSpeed(0.1)
-- The texture edge has transparent padding. Overlap the steel rim at
-- every legal height, without moving the clock on ordinary casts.
for _,height in ipairs({14,25,32,55}) do
    for _,scale in ipairs({0.5,1,2}) do
        apply({castHeight=height,castScale=scale})
        cast:Begin("cast","Test",135924,585,nil,GetTime()*1000,(GetTime()+3)*1000,true,nil,true)
        assert(cast.shield:IsVisible() and cast.locked:GetAlpha()==1)
        checkCastLayers()
        local edge, anchor, side, x, y=cast.shield:GetPoint()
        assert(edge=="LEFT" and anchor==cast.bar and side=="RIGHT" and y==-2)
        assert(cast.shield:GetNumPoints()==1 and x<0 and x+cast.shield:GetWidth()>0)
        assert(-x >= cast.shield:GetWidth()*0.30)
        assert(cast.shield:GetHeight()==height+20 and cast.shield:GetEffectiveScale()==scale)
        if height==25 then assert(x==-12 and cast.shield:GetWidth()==35) end
        assert(select(4,cast.time:GetPoint())==x-4)
        cast:SetLocked(false)
        assert(cast.locked:GetAlpha()==0 and select(4,cast.time:GetPoint())==-4)
        cast:SetLocked(sim.secret(true))
        assert(cast.locked:GetAlpha()==1 and select(4,cast.time:GetPoint())==x-4)
        cast:SetLocked(sim.secret(false))
        assert(cast.locked:GetAlpha()==0)
    end
end
cast:Clear()
print("PASS HIGH cast, MEDIUM flight, steel shield above all cast frames including the drag handle")
print("PASS topmost steel shield, overlap and clock clearance at 12 size/scale combinations, protected and public flags")
print("PASS 110% speed, vertical Whirling Surge, horizontal Second Wind, gradients, layout, fonts and 24 widget reuse checks")
