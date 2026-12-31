-- Run from the repository root. Isolate the real cast driver and view from
-- preview events and the flight driver so delayed completions are observable.
local sim = dofile("tests/wow.lua")
sim.noModels, sim.noAtlas = NO_MODELS == true, NO_ATLAS == true
local ns = {}
SkyCastDB = nil
for _, file in ipairs({"Visuals", "Config", "CastView", "CastDriver"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
ns.ReadSettings()
local v = ns.NewCastView(CreateFrame("Frame", nil, UIParent))
v:ApplyStyle()
local refresh = ns.StartCastDriver(v)
local prefix = {cast = "", channel = "CHANNEL_", empower = "EMPOWER_"}
local function begin(kind, id, private)
    local now = GetTime()
    local function val(x) if private then return sim.secret(x) end return x end
    local c = {
        kind = kind, guid = val("g" .. id), barID = id, name = val("Test"), icon = val(135924),
        id = val(585), startMS = val(now * 1000), endMS = val((now + 2) * 1000),
        locked = val(false), stages = kind == "empower" and 4 or 0,
        duration = sim.timer(now, kind == "empower" and 2.5 or 2, private),
    }
    sim.cast = c
    sim.fire("UNIT_SPELLCAST_" .. prefix[kind] .. "START", "player", c.guid, c.id, id)
    assert(v.kind == kind and v.timer == c.duration and v.body:IsVisible())
    assert(v.bar.props.Timer[1] == c.duration and v.swipe.props.Timer[1] == c.duration)
    return c
end
local function anonymousStop(kind)
    sim.fire("UNIT_SPELLCAST_" .. prefix[kind] .. "STOP", "player", sim.secret("old"), 585)
end

-- A stale, unidentifiable event must not cancel another spell of the same
-- kind. A genuine stop may also precede the client clearing its query.
for i, kind in ipairs({"cast", "channel", "empower"}) do
    begin(kind, 10 * i)
    local current = begin(kind, 10 * i + 1, kind ~= "cast")
    anonymousStop(kind)
    sim.tick(0.1)
    assert(v.kind == kind and v.timer == current.duration, "stale STOP cancelled " .. kind)
    anonymousStop(kind)
    sim.cast = nil
    sim.tick(0.1)
    assert(not v.kind and not v.root:IsVisible(), "missed deferred STOP for " .. kind)
    begin(kind, 10 * i + 2)
    sim.cast = nil
    anonymousStop(kind)
    assert(not v.kind and not v.root:IsVisible(), "unnecessary delay after a confirmed STOP")
end
local channel = begin("channel", 40)
channel.barID = nil
refresh() -- UnitChannelInfo does not supply the event GUID.
sim.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "older-cast", 585, nil, nil)
sim.tick(0.1)
assert(v.kind == "channel" and v.timer == channel.duration, "channel lost on refresh")
sim.cast = nil
anonymousStop("channel")

-- A legacy hidden cooldown can expire after a replacement timer has
-- acquired a readable activity flag while keeping its duration protected.
local function protectedGCD(length, legacy)
    local now = GetTime()
    local cd = {startTime = sim.secret(now), duration = sim.secret(length), timer = sim.timer(now, length, true)}
    if legacy then cd.isOnGCD = true else cd.isActive = true end
    sim.gcd = cd
    sim.fire("SPELL_UPDATE_COOLDOWN")
    assert(v.gcdTimer == cd.timer and v.gcd:IsVisible())
    return cd
end
protectedGCD(0.3, true)
sim.tick(0.15)
local active = protectedGCD(1.5, false)
sim.tick(0.2)
assert(v.gcdTimer == active.timer and v.gcd:IsVisible(), "old completion cleared a newer protected GCD")
active.isActive = false
sim.tick(0.1)
assert(not v.gcdTimer and not v.root:IsVisible(), "public activity flag ignored")
protectedGCD(0.3, true)
sim.tick(0.4)
assert(not v.gcdTimer and not v.root:IsVisible(), "legacy completion no longer works")
sim.gcd = nil

-- Invalid progress must not appear as full charge. Use the readable start
-- when available, otherwise preserve the configured fallback color.
local progress
local function readProgress() return progress end
for i, private in ipairs({false, true}) do
    local cast = begin("empower", 50 + i, private)
    cast.duration.GetElapsedPercent = readProgress
    local base = v.barColors.empower.left
    local expected = private and base or v.bar.fill.props.Gradient[2]
    for _, bad in ipairs({0/0, math.huge, -0.01, 1.01, "?", sim.secret(0.9)}) do
        progress = bad
        sim.tick(0.04)
        assert(v.bar.fill.props.Gradient[2] == expected, "invalid progress painted the wrong rank")
    end
    progress = 1
    sim.tick(0.05)
    local full = v.bar.fill.props.Gradient[2]
    assert(full.g > full.r and full ~= expected, "valid progress did not resume")
    sim.cast = nil
    anonymousStop("empower")
end

-- Warm all three modes. Repeated numeric previews should reuse duration
-- objects and scene widgets without changing the icon, shield or timer.
local function preview(kind, locked)
    local start = GetTime() * 1000
    v:Begin(kind, "Test", 135924, 585, nil, start, start + 3000, locked, 4, true)
    v:GCD(nil, GetTime(), 1.5, true)
    assert(v.timer ~= v.gcdTimer and v.swipe.props.Timer[1] == v.bar.props.Timer[1])
    assert(v.icon:IsVisible() and v.time:GetText() == "3.00 / 3.00")
    local crop = v.icon.props.TexCoord
    assert(crop[1] == 0 and crop[2] == 1 and crop[3] == 0.125 and crop[4] == 0.875)
end
local kinds = {"cast", "channel", "empower"}
for _, kind in ipairs(kinds) do preview(kind, false) end
local objs, timer, gcd = #sim.objects, v.timer, v.gcdTimer
for i = 1, 60 do
    preview(kinds[(i-1)%3+1], sim.secret(i%2 == 0))
    assert(v.timer == timer and v.gcdTimer == gcd and #sim.objects == objs, "preview resources replaced")
    if v.shield then
        assert(select(4, v.time:GetPoint()) == -4 - v.shieldInset, "protected shield text inset")
        assert(v.shield:GetParent():GetFrameLevel() > v.time:GetParent():GetFrameLevel())
    end
    v:SetLocked(false)
    assert(v.locked:GetAlpha() == 0 and select(4, v.time:GetPoint()) == -4)
    v:Clear()
    assert(not v.root:GetScript("OnUpdate") and not v.root:IsVisible(), "clock active after clear")
end
print("PASS anonymous STOP races, overlapping protected GCDs, invalid rank progress, icon and shield, 60 preview reuses")
