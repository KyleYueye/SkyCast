-- From the repository root run: lua tests/smoke.lua
-- Optional runs: lua -e "TEST_DRIVERS=true" tests/smoke.lua
--                lua -e "NO_MODELS=true" -e "NO_ATLAS=true" tests/smoke.lua
local sim = dofile("tests/wow.lua")
sim.noModels = NO_MODELS == true
sim.noAtlas = NO_ATLAS == true
local ns = {}
local checks = 0
local function expect(value, why)
    checks = checks + 1
    assert(value, why)
end
local function near(a, b)
    return type(a) == "number" and math.abs(a - b) < 0.001
end
local function loadAddon(file)
    assert(loadfile("SkyCast/" .. file .. ".lua"))("SkyCast", ns)
end
if not TEST_DRIVERS then
    loadAddon("Visuals")
    loadAddon("CastView")
    loadAddon("FlightView")
end
loadAddon("CastDriver")
loadAddon("FlightDriver")

-- Record driver callbacks, while still invoking the real view methods.
local observed, count = {}, {}
local function wrapStart(key, methods)
    local start = assert(ns[key])
    ns[key] = function(view)
        sim[key] = view
        for _, name in ipairs(methods) do
            local callback, original = name, view[name]
            if not TEST_DRIVERS then assert(type(original) == "function", callback) end
            view[callback] = function(self, ...)
                observed[callback] = { ... }
                count[callback] = (count[callback] or 0) + 1
                if original then return original(self, ...) end
            end
        end
        return start(view)
    end
end
wrapStart("StartCastDriver", { "Begin", "SetLocked", "GCD", "Finish" })
wrapStart("StartFlightDriver", { "Flight" })
local fire, tick, secret = sim.fire, sim.tick, sim.secret
if TEST_DRIVERS then
    ns.StartCastDriver({})
    ns.StartFlightDriver({})
else
    loadAddon("Core")
    fire("ADDON_LOADED", "SkyCast")
    fire("PLAYER_LOGIN")
end
fire("PLAYER_ENTERING_WORLD", true, false)
tick(0.3)
local function flight() return assert(observed.Flight, "missing Flight callback")[1] end
expect(not flight().visible, "flight visible before mount")
expect(not observed.Begin, "unexpected cast on login")
local flightFrame
for _, frame in ipairs(sim.frames) do
    if frame.events.PLAYER_CAN_GLIDE_CHANGED then flightFrame = frame end
end
expect(flightFrame and not flightFrame.scripts.OnUpdate, "hidden flight driver still ticking")
print("PASS login and idle state")

local seq = 0
local function begin(kind, private)
    seq = seq + 1
    local function val(x) if private then return secret(x) end return x end
    sim.cast = {
        kind = kind, name = val(kind == "cast" and "惩击" or "苦修"),
        id = val(kind == "cast" and 585 or 47540), icon = val(135924),
        startMS = val(GetTime() * 1000), endMS = val((GetTime() + 2) * 1000),
        duration = sim.timer(GetTime(), kind == "empower" and 2.5 or 2, private),
        guid = "cast" .. seq, barID = 10 + seq, locked = val(false),
        stages = kind == "empower" and 4 or 0,
    }
    local c = sim.cast
    local event = kind == "cast" and "START" or kind:upper() .. "_START"
    local countBefore = count.Begin or 0
    fire("UNIT_SPELLCAST_" .. event, "target", c.guid, c.id, c.barID)
    expect((count.Begin or 0) == countBefore, "target started player bar")
    fire("UNIT_SPELLCAST_" .. event, "player", c.guid, c.id, c.barID)
    expect(count.Begin == countBefore + 1 and observed.Begin[1] == kind, "wrong kind " .. kind)
    expect(observed.Begin[5] == c.duration, "timer not forwarded")
    if private then expect(observed.Begin[6] == nil and observed.Begin[7] == nil, "restricted times leaked") end
    local v = sim.StartCastDriver
    if v.bar then
        local dir = kind == "channel" and 1 or 0
        expect(v.body:IsVisible(), "cast not shown")
        expect(v.bar.props.Timer[1] == c.duration and v.bar.props.Timer[3] == dir, "main bar direction")
        expect(v.swipe.props.Timer[1] == c.duration and v.swipe.props.Timer[3] == dir, "icon direction")
        local tex, slot = v.icon.props.TexCoord, v.icon:GetParent()
        expect(slot:GetWidth() > slot:GetHeight() and tex[3] > tex[1], "rectangular cropped icon")
        local rgb = v.bar.props.StatusBarColor
        if kind == "cast" then expect(rgb[1] > rgb[3], "cast not warm") end
        if kind == "channel" then expect(rgb[1] < rgb[3], "channel not cool") end
        if kind == "empower" then expect(#v.bands >= 4, "no stage separators") end
        if private then expect(not v.latency:IsShown(), "latency shown with secret duration") end
        if v.scenes and ns.db.models and not sim.noModels then
            for mode, group in pairs(v.scenes) do
                for _, scene in ipairs(group) do
                    expect(scene:IsVisible() == (mode == kind), "incorrect model visibility for " .. mode)
                end
            end
        end
        if v.flow and ns.db.flow > 0 and (sim.noModels or not ns.db.models) then
            expect(v.flow.fallback and v.flow.fallback:IsVisible(), "missing animated fallback")
        end
    end
    return c
end
do
    local c = begin("cast")
    tick(0.4)
    fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "player")
    expect(observed.SetLocked[1] == true, "interruptibility not updated")
    fire("UNIT_SPELLCAST_INTERRUPTIBLE", "player")
    expect(observed.SetLocked[1] == false, "interruptibility stuck")
    c.endMS = c.endMS + 500
    fire("UNIT_SPELLCAST_DELAYED", "player", c.guid, c.id, c.barID)
    expect(observed.Begin[7] == c.endMS, "pushback not applied")
    fire("UNIT_SPELLCAST_STOP", "player", "old", c.id, c.barID - 1)
    fire("UNIT_SPELLCAST_FAILED", "player", "other", 88888, c.barID + 1)
    expect(not observed.Finish, "unrelated STOP or FAILED ended the cast")
    sim.cast = nil
    fire("UNIT_SPELLCAST_STOP", "player", c.guid, c.id, c.barID)
    expect(count.Finish == 1 and observed.Finish[1], "cast did not finish successfully")
    if ns.cast then expect(not ns.cast.body:IsVisible(), "cast visible after STOP") end
    tick(0.5)
    c = begin("channel")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", c.guid, c.id)
    fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player", c.guid, c.id, c.barID)
    expect(count.Finish == 1 and observed.Begin[1] == "channel", "channel ended on SUCCEEDED")
    tick(1.5)
    sim.cast = nil
    fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", c.guid, c.id, nil, c.barID)
    expect(count.Finish == 2 and observed.Finish[1], "channel did not finish")
    c = begin("empower")
    expect(observed.Begin[9] == 4 and near(observed.Begin[7], c.endMS + 500), "empower stages/hold")
    tick(1.6)
    sim.cast = nil
    fire("UNIT_SPELLCAST_EMPOWER_STOP", "player", c.guid, c.id, true, nil, c.barID)
    expect(count.Finish == 3 and observed.Finish[1], "empower release")
    c = begin("cast", true)
    tick(0.35)
    sim.cast = nil
    fire("UNIT_SPELLCAST_INTERRUPTED", "player", c.guid, c.id, secret("foe"), c.barID)
    expect(count.Finish == 4 and observed.Finish[1] == false, "restricted interrupt")
    c = begin("channel", true)
    tick(0.65)
    sim.cast = nil
    tick(0.4)
    expect(count.Finish == 5, "lost channel STOP not recovered")
    c = begin("cast")
    sim.cast = nil
    tick(2.4)
    expect(count.Finish == 6, "lost cast STOP not recovered")
    print("PASS cast, delay, stale event, channel, empower, interrupt, lost STOP")
end
do
    sim.gcd = { startTime = GetTime(), duration = 1.5, isActive = true, timer = sim.timer(GetTime(), 1.5) }
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "instant", 17)
    expect(observed.GCD[4] and near(observed.GCD[3], 1.5), "instant spell GCD")
    tick(1.6)
    expect(observed.GCD[4] == false, "GCD not retired")
    sim.gcd = { startTime = secret(GetTime()), duration = secret(1.2), isActive = true, timer = sim.timer(GetTime(), 1.2, true) }
    fire("SPELL_UPDATE_COOLDOWN")
    expect(observed.GCD[4] and not observed.GCD[2] and not observed.GCD[3], "restricted GCD")
    tick(0.3)
    sim.gcd = nil
    tick(0.1)
    expect(not observed.GCD[4], "restricted GCD not retired")
    sim.gcd = { startTime = secret(GetTime()), duration = secret(1.2), isOnGCD = true, timer = sim.timer(GetTime(), 1.2, true) }
    fire("SPELL_UPDATE_COOLDOWN")
    expect(observed.GCD[4], "legacy GCD ignored")
    tick(1.3)
    expect(not observed.GCD[4], "legacy GCD not retired")
    sim.gcd = nil
    print("PASS instant spell, public GCD and two protected GCD paths")
end
do
    sim.canFly, sim.mounted = true, true
    sim.charges[372608] = { currentCharges = 4, maxCharges = 6, cooldownStartTime = GetTime() - 4,
        cooldownDuration = 10, timer = sim.timer(GetTime() - 4, 10) }
    sim.charges[425782] = { currentCharges = 1, maxCharges = 3, cooldownStartTime = GetTime() - 8, cooldownDuration = 20 }
    sim.auras[418590] = { applications = 7 }
    sim.auras[375585] = { expirationTime = GetTime() + 15, duration = 30 }
    sim.cooldowns[361584] = { startTime = GetTime() - 6, duration = 30 }
    fire("PLAYER_CAN_GLIDE_CHANGED")
    local f = flight()
    expect(f.visible and flightFrame.scripts.OnUpdate, "skyriding unavailable on ground")
    expect(f.vigor == 4 and f.vigorMax == 6 and near(f.vigorProgress, 0.4), "vigor and recharge")
    expect(f.wind == 1 and f.windMax == 3 and near(f.windProgress, 0.4), "wind and recharge")
    expect(f.rush == 7 and f.lockActive and near(f.lockLeft, 15) and near(f.whirlLeft, 24), "rush and cooldowns")
    local fv = ns.flight
    if fv then
        expect(fv.root:IsVisible() and #fv.vigor == 6 and #fv.wind == 3, "skyriding frame layout")
        expect(near(fv.vigor[4]:GetValue(), 1) and near(fv.vigor[5]:GetValue(), 0.4) and
            near(fv.vigor[6]:GetValue(), 0), "vigor bars not mapped to charges")
        expect(fv.vigor[5].spark:IsVisible() and not fv.vigor[4].spark:IsVisible(), "vigor sparks")
        expect(near(fv.wind[2].clip:GetWidth(), 6.4) and not fv.wind[3].clip:IsVisible(), "wind clip width")
        expect(fv.gems[7]:IsVisible() and not fv.gems[8]:IsVisible(), "stack indicator count")
        expect(fv.lock.label:GetText() == "15" and fv.arrow.label:GetText() == "24", "flight cooldown labels")
    end
    local prior = count.Flight
    tick(0.12)
    expect(count.Flight == prior, "ground polling too frequent")
    tick(0.06)
    expect(count.Flight == prior + 1, "ground polling stalled")
    sim.charges[372610], sim.charges[372608] = sim.charges[372608], nil
    sim.auras[377234], sim.auras[404184], sim.auras[375585] = {}, {}, nil
    sim.cooldowns[374990] = { startTime = GetTime() - 3, duration = 12 }
    sim.air, sim.speed = true, 70
    fire("PLAYER_IS_GLIDING_CHANGED")
    f = flight()
    expect(near(f.speed, 1000) and f.fast and f.ground, "speed, thrill, skimming")
    expect(f.vigorKnown and f.vigor == 4 and not f.lockActive and near(f.lockLeft, 9), "fallback charges and lock cooldown")
    if fv then
        expect(fv.label:GetText() == "1000%" and near(fv.speed:GetValue(), 0.625), "flight speed display")
        expect(fv.accents:IsVisible() and fv.ground:IsVisible() and fv.aura:IsVisible(), "flight glows")
    end
    prior = count.Flight
    tick(0.06)
    expect(count.Flight == prior + 1, "in-flight update")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "ascent", 372610)
    expect(near(flight().ascentLeft, 3), "ascent timer not started")
    tick(3.2)
    expect(not flight().ascentLeft, "ascent timer not retired")
    sim.privateAuras[418590] = true
    sim.charges[372610].currentCharges = secret(4)
    sim.privateSpells[425782] = true
    sim.speed = secret(70)
    sim.combat = true
    fire("PLAYER_REGEN_DISABLED")
    tick(0.3)
    f = flight()
    expect(not f.vigorKnown and not f.windKnown and not f.rushKnown and f.speed == 0, "restricted flight data not masked")
    if fv then
        expect(fv.unknown:IsVisible() and not fv.wind[1]:IsVisible() and not fv.gems[1]:IsVisible(), "restricted flight display")
    end
    sim.air, sim.mounted, sim.canFly, sim.combat, sim.speed = false, false, false, false, 0
    fire("PLAYER_REGEN_ENABLED")
    fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    expect(not flight().visible and not flightFrame.scripts.OnUpdate, "dismount did not stop polling")
    expect(not flightFrame.events.UNIT_SPELLCAST_SUCCEEDED, "dismount did not unregister")
    if fv then expect(not fv.root:IsVisible(), "flight display after dismount") end
    print("PASS flight visibility, charges, speed, cooldowns, auras, protected data, dismount")
end

if not TEST_DRIVERS then
    dofile("tests/commands.lua")(sim, ns, expect)
end
print("PASS " .. checks .. " checks")
