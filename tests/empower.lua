-- Lua 5.1, from the repository root. Test full-fill colors and separators
-- using real driver callbacks, including timers with restricted fields.
local sim = dofile("tests/wow.lua")
sim.noModels, sim.noAtlas = NO_MODELS == true, NO_ATLAS == true
sim.installSettings()
SkyCastDB = nil
local ns = {}
local portions, reads = nil, 0
local function percentages(unit, hold)
    assert(unit == "player" and hold == true, "stage query must include the maximum-rank hold")
    reads = reads + 1
    return portions
end
UnitEmpoweredStagePercentages = percentages
for _, file in ipairs({"Visuals", "Config", "CastView", "FlightView", "CastDriver",
                       "FlightDriver", "Settings", "Core"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD", true, false)
local cast, db, cmd = ns.cast, ns.db, SlashCmdList.SKYCAST
assert(not cast.stageGuide, "stage frames allocated on login")
assert(ns.defaults.empowerStages == true and db.empowerStages == true, "stage colors disabled by default")
-- 3.5 seconds of charging and a 500 ms hold. All fractions are lengths.
local three = {0.13, 0.32, 0.425, 0.125}
local four = {0.11, 0.18, 0.245, 0.34, 0.125}
local demo = {0.24, 0.19, 0.19, 0.19, 0.19}
local function near(actual, expected, label)
    assert(math.abs(actual - expected) < 1e-6,
        label .. " expected " .. expected .. ", got " .. actual)
end
local function hiddenAfter(view, marks)
    for _, key in ipairs({"stageMarks", "stageShadows"}) do
        for i, texture in pairs(view[key] or {}) do
            assert(i <= marks or not texture:IsVisible(), key .. " leaked at " .. i)
        end
    end
end
local function level(frame)
    local top = frame:GetFrameLevel()
    for _, child in ipairs(frame.children) do
        if child.frame and child:IsVisible() then top = math.max(top, level(child)) end
    end
    return top
end
local function anchor(t, bar, point, offset)
    local p, target, side, x, y = t:GetPoint()
    assert(t:IsVisible() and t:GetNumPoints() == 1, "missing or stale stage anchor")
    assert(p == point and target == bar and side == "LEFT" and y == 0, "stage alignment")
    near(x, offset, point .. " offset")
end
local function rgb(t)
    local c = assert(t.props.ColorTexture)
    local a = (c[4] or 1) * t:GetAlpha()
    return {c[1] * a, c[2] * a, c[3] * a}
end
local function distance(a, b)
    return math.max(math.abs(a[1]-b[1]), math.abs(a[2]-b[2]), math.abs(a[3]-b[3]))
end
local function fill(view)
    local gradient = assert(view.bar.fill.props.Gradient)
    assert(gradient[1] == "HORIZONTAL" and gradient[2] == gradient[3], "empower needs one uniform fill")
    local c = gradient[2]
    return {c.r, c.g, c.b}
end
local function sameFill(view, expected, label)
    near(distance(fill(view), expected), 0, label)
end
local function luminance(c)
    local function linear(v)
        if v <= 0.04045 then return v / 12.92 end
        return ((v + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * linear(c[1]) + 0.7152 * linear(c[2]) + 0.0722 * linear(c[3])
end
local function checkBackground(bar)
    local bg = assert(bar.bg.props.ColorTexture)
    assert(bar.bg:IsVisible() and bg[1] == 0 and bg[2] == 0 and bg[3] == 0, "cast background must stay black")
    near(bg[4] * bar.bg:GetAlpha(), db.castBgAlpha, "cast background opacity")
    for _, child in ipairs(bar.children) do
        if child.kind == "Texture" then
            assert(child == bar.bg or child == bar.fill, "unexpected separate stage background")
        end
    end
end
local function check(view, lengths)
    local bar, w, h = view.bar, db.castWidth, db.castHeight
    assert(view.kind == "empower" and bar:IsVisible() and bar:GetWidth() == w and bar:GetHeight() == h)
    checkBackground(bar)
    assert(bar.props.Timer[3] == Enum.StatusBarTimerDirection.ElapsedTime)
    assert(view.flow:IsVisible(), "missing normal flow")
    local top = math.max(level(view.flow), view.edge:GetFrameLevel())
    local text = math.min(view.name:GetParent():GetFrameLevel(), view.time:GetParent():GetFrameLevel())
    local x = 0
    for i, fraction in ipairs(lengths) do
        x = x + fraction
        if i < #lengths then
            local mark, shadow = view.stageMarks[i], view.stageShadows[i]
            for _, t in ipairs({mark, shadow}) do
                anchor(t, bar, "CENTER", x * w)
                local layer = t:GetParent():GetFrameLevel()
                assert(layer > top and layer < text, "separator must sit between flow and text")
                assert(t:GetHeight() >= h, "short separator")
            end
            assert(shadow:GetWidth() > mark:GetWidth() and mark:GetWidth() >= 1, "separator contrast outline")
            if GetPhysicalScreenSize then
                local pixels = select(2, GetPhysicalScreenSize()) * bar:GetEffectiveScale() / 768
                assert(mark:GetWidth() * pixels >= 2 - 1e-6, "separator narrower than two pixels")
                assert((shadow:GetWidth() - mark:GetWidth()) * pixels >= 2 - 1e-6, "outline too narrow")
            end
            assert(math.max(unpack(rgb(shadow))) < 0.1 and math.min(unpack(rgb(mark))) > 0.5,
                "separator needs a bright core on a dark outline")
            assert((shadow.props.ColorTexture[4] or 1) * shadow:GetAlpha() > 0.5, "transparent outline")
        end
    end
    near(x, 1, "complete charge and hold")
    hiddenAfter(view, #lengths - 1)
    return fill(view)
end
local function event(kind, list, count, source)
    local start = GetTime()
    portions = list
    sim.cast = {kind=kind, name="Test", icon=4622458, id=357208, barID=17, guid="stage-test",
        stages=count, startMS=start*1000, endMS=(start+3.5)*1000, locked=false,
        duration=sim.timer(start, kind=="empower" and 4 or 3.5, true)}
    if source == "percent" or source == "private" then
        sim.cast.startMS, sim.cast.endMS = sim.secret(start * 1000), sim.secret((start + 3.5) * 1000)
    end
    if source == "percent" then
        -- Only the elapsed percentage is public. Advance it independently
        -- of wall time to catch an estimate based on the start event.
        sim.cast.progress = 0
        sim.cast.duration.GetElapsedPercent = function() return sim.cast.progress end
    end
    local suffix = kind == "cast" and "START" or kind == "channel" and "CHANNEL_START" or "EMPOWER_START"
    sim.fire("UNIT_SPELLCAST_" .. suffix, "player", sim.cast.guid, sim.cast.id, sim.cast.barID)
    assert(cast.kind == kind and cast.bar:IsVisible() and cast.bar.props.Timer[1] == sim.cast.duration)
    if kind ~= "empower" then
        checkBackground(cast.bar)
        hiddenAfter(cast, 0)
        local stops = cast.bar.fill.props.Gradient
        for i, key in ipairs({kind .. "Low", kind .. "High"}) do
            local c = stops[i+1]
            near(distance({c.r, c.g, c.b}, db[key]), 0, "stale empower color on " .. kind)
        end
    end
end
local function empower(list, source)
    event("empower", list, #list - 1, source)
    if not source then assert(cast.readableLength == 4000, "hold omitted from charge duration") end
    return check(cast, list)
end
local function progression(list, source)
    local colors = {empower(list, source)}
    local start, boundary = GetTime(), 0
    for i = 1, #list - 1 do
        boundary = boundary + list[i]
        if source == "percent" then
            sim.cast.progress = boundary - 0.001
            sim.tick(0.06)
        else
            -- Four seconds include the hold. Allow for the frame interval.
            sim.tick(start + boundary * 4 - 0.06 - GetTime())
        end
        sameFill(cast, colors[i], "early change before separator " .. i)
        if source == "percent" then
            sim.cast.progress = boundary
            sim.tick(0.06)
        else
            sim.tick(0.12)
        end
        colors[i+1] = check(cast, list)
        assert(luminance(colors[i+1]) > luminance(colors[i]), "stage did not brighten at separator " .. i)
    end
    return colors
end
event("cast")
event("channel")
assert(not cast.stageGuide and reads == 0, "ordinary casts allocated stage frames")
local palette = progression(four, "percent")
local red, orange, gold, lime, green = unpack(palette)
assert(red[1] > red[2] and red[1] > red[3] and red[2] < 0.25, "expected red at the start")
assert(orange[1] > orange[2] and orange[2] > orange[3], "expected orange after rank one")
assert(gold[1] >= gold[2] and gold[2] > orange[2] and gold[2] > gold[3], "expected gold after rank two")
assert(lime[2] >= lime[1] and lime[1] > lime[3], "expected yellow-green after rank three")
assert(green[2] > green[1] and green[2] > green[3], "full charge must be green")
-- Hide the clock before testing the numeric-time fallback. Color changes
-- still need updates even if the user has turned off all cast time text.
db.showCastTime = false
ns.ApplySettings("showCastTime")
local short = progression(three)
assert(not cast.time:IsVisible(), "hidden clock reappeared")
near(distance(short[1], red), 0, "first color across rank counts")
near(distance(short[4], green), 0, "hold color across rank counts")
for i = 2, 3 do
    assert(distance(short[i], palette[i]) < 1e-6 or distance(short[i], palette[i+1]) < 1e-6,
        "three-stage cast must use the same palette")
end
-- Re-reading the spell after a timing update must also recolor a running cast.
empower(three)
sim.tick(1.35)
sameFill(cast, orange, "three-stage cast before updated thresholds")
sim.cast.stages, portions = 4, four
sim.fire("UNIT_SPELLCAST_EMPOWER_UPDATE", "player", sim.cast.guid, sim.cast.id, sim.cast.barID)
check(cast, four)
sameFill(cast, gold, "updated empower stage")
function GetPhysicalScreenSize() return 1920, 1080 end
db.castBgAlpha = 0.55
for _, size in ipairs({{160,14,0.5}, {550,55,2}, {317,31,1}}) do
    db.castWidth, db.castHeight, db.castScale = unpack(size)
    ns.ApplySettings("castWidth")
    check(cast, four)
    sameFill(cast, gold, "resize lost the current stage")
end
db.empowerColor, db.empowerStages = {0.25, 0.45, 0.8}, false
ns.ApplySettings("empowerStages")
sameFill(cast, db.empowerColor, "stage toggle did not apply immediately")
check(cast, four)
sim.tick(2.3)
sameFill(cast, db.empowerColor, "disabled stages changed color on hold")
empower(three)
sameFill(cast, db.empowerColor, "disabled stages reset on new cast")
db.empowerStages, db.showCastTime = true, true
ns.ApplySettings()
sameFill(cast, red, "stage colors did not resume")
empower(four, "private")
sameFill(cast, db.empowerColor, "private clock fallback")
sim.tick(1.7)
check(cast, four)
sameFill(cast, db.empowerColor, "inferred progress from a protected clock")
-- An unavailable query must leave the native timer working. Start each
-- case with all four separators in use to catch any stale marks.
local function unavailable(list)
    event("empower", list, sim.secret(4))
    checkBackground(cast.bar)
    hiddenAfter(cast, 0)
    sim.tick(0.05)
    assert(cast.bar:IsVisible() and cast.bar.props.Timer[1] == sim.cast.duration)
    sameFill(cast, db.empowerColor, "unknown thresholds must use fallback color")
end
for _, list in ipairs({{}, sim.secret(four), {_locked=true, 0.5, 0.5}, {sim.secret(0.2), 0.8},
                       {0.15, sim.secret(0.4), 0.45}, {0.4, 0/0}, {-0.1, 0.9}, {1.2}, {0.3, "?"}}) do
    empower(four)
    unavailable(list)
end
empower(four)
unavailable(nil)
empower(four)
UnitEmpoweredStagePercentages = nil
unavailable(nil)
UnitEmpoweredStagePercentages = percentages
for _, kind in ipairs({"cast", "channel"}) do
    empower(four)
    local before = reads
    event(kind)
    assert(reads == before, "ordinary cast queried empower data")
end
local frames, objects = #sim.frames, #sim.objects
for i = 1, 24 do
    empower(i % 2 == 0 and four or three)
    sameFill(cast, red, "new cast must start over")
    sim.tick(0.6)
    assert(luminance(fill(cast)) > luminance(red), "repeated cast did not advance")
end
assert(#sim.frames == frames and #sim.objects == objects, "repeated charges allocated more widgets")
sim.cast = nil
sim.fire("UNIT_SPELLCAST_EMPOWER_STOP", "player", "stage-test", 357208, true, nil, 17)
assert(not cast.bar:IsVisible())
hiddenAfter(cast, 0)

-- Both preview entry points must use the built-in proportions even when
-- the player has no access to live empower data.
UnitEmpoweredStagePercentages = function() error("preview used live stage data") end
cmd("test")
sim.tick(5.8)
check(cast, demo)
sameFill(cast, red, "world preview start")
sim.tick(2.1)
sameFill(cast, green, "world preview hold")
sim.tick(1.1)
assert(cast.kind == "cast")
hiddenAfter(cast, 0)
cmd("lock")
cmd("settings")
local P = ns.options
local function sample(index)
    local b = P.modes[index]
    assert(b:IsVisible())
    b:GetScript("OnClick")(b, "LeftButton")
end
sample(3)
assert(P.cast ~= cast and not cast.bar:IsVisible())
check(P.cast, demo)
sameFill(P.cast, red, "settings preview should start before the first threshold")
sim.tick(0.66)
sameFill(P.cast, orange, "settings preview at 30 percent")
sim.tick(1.7)
sameFill(P.cast, green, "settings preview hold")
sample(2)
hiddenAfter(P.cast, 0)
sample(3)
check(P.cast, demo)
sameFill(P.cast, red, "restarted settings preview")
HideUIPanel(SettingsPanel)
hiddenAfter(P.cast, 0)
print("PASS 3/4-rank uniform fills, increasing luminance, timing, black background, flow, boundaries, resizing, restricted data, toggle, previews and 24 reuses")
