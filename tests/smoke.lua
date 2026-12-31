-- From the repository root run: lua tests/smoke.lua
-- Optional runs: lua -e "TEST_DRIVERS=true" tests/smoke.lua
--                lua -e "NO_MODELS=true" -e "NO_ATLAS=true" tests/smoke.lua
local sim = dofile("tests/wow.lua")
sim.noModels = NO_MODELS == true
sim.noAtlas = NO_ATLAS == true
-- Install before loading drivers, including any locally cached API functions.
local WHIRL = 361584
local auraReads, extraCooldownReads, whirlReads = 0, 0, 0
local function recordAura()
    auraReads = auraReads + 1
end
C_UnitAuras.GetPlayerAuraBySpellID = recordAura
C_Secrets.ShouldSpellAuraBeSecret = recordAura
local readCooldown = C_Spell.GetSpellCooldown
local readDuration = C_Spell.GetSpellCooldownDuration
local whirlTimer
function C_Spell.GetSpellCooldown(id)
    if id == WHIRL then whirlReads = whirlReads + 1
    elseif id ~= 61304 then extraCooldownReads = extraCooldownReads + 1 end
    return readCooldown(id)
end
function C_Spell.GetSpellCooldownDuration(id, ...)
    if id == WHIRL then return whirlTimer end
    if id ~= 61304 then extraCooldownReads = extraCooldownReads + 1 end
    return readDuration(id, ...)
end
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
    loadAddon("Config")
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
    loadAddon("Settings")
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
expect(whirlReads == 0, "Whirling Surge queried while dismounted")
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
        expect(slot:GetWidth()==48 and slot:GetHeight()==36 and tex[1]==0 and tex[2]==1 and
            tex[3]==0.125 and tex[4]==0.875, "icon must keep full width and crop only vertically")
        local rgb = v.bar.props.StatusBarColor
        expect(rgb[1]==1 and rgb[2]==1 and rgb[3]==1, "old bar tint could overwrite gradient")
        local stops = v.bar.fill.props.Gradient
        local left, right = stops[2], stops[3]
        expect(stops[1]=="HORIZONTAL", "bar gradient axis")
        if kind == "cast" then
            expect(left.b>left.g and left.g>left.r and right.b>right.r and right.r>right.g, "blue to purple cast")
        elseif kind == "channel" then
            expect(left==right and left.g>left.r and left.r>0.6 and left.b<0.3, "yellow-green channel")
        else
            expect(ns.db.empowerStages and left==right and left.r>left.g and left.r>left.b,
                "empower should start with one red fill after channel")
        end
        local shade = v.latency.props.ColorTexture
        expect(shade[1]==shade[2] and shade[2]==shade[3] and shade[1]>0.8, "light grey latency zone")
        if not private then
            expect(v.latency:IsVisible() and v.latency:GetPoint()==(kind=="channel" and "LEFT" or "RIGHT"), "latency side")
            expect(near(v.latency:GetWidth(),240*55/(kind=="empower" and 2500 or 2000)), "latency width")
        end
        if kind == "empower" then
            for i = 1, 4 do
                expect(v.stageMarks[i]:IsVisible() and v.stageShadows[i]:IsVisible(), "no stage separator " .. i)
            end
        end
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
    if ns.cast and not sim.noAtlas then
        local v = ns.cast
        local shieldLevel = v.shield:GetParent():GetFrameLevel()
        expect(v.shield:IsVisible() and v.locked:GetAlpha() == 1, "locked cast shield missing")
        for _, below in ipairs({v.locked, v.name:GetParent(), v.time:GetParent(), v.edge,
            v.latency:GetParent(), v.swipe, v.swipeEdge, v.icon:GetParent(), v.proc:GetParent()}) do
            expect(shieldLevel > below:GetFrameLevel(), "shield not above cast content")
        end
    end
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
    local first = ns.cast and ns.cast.bar.fill.props.Gradient[2]
    tick(1.6)
    if ns.cast then
        local stops = ns.cast.bar.fill.props.Gradient
        expect(stops[2] == stops[3] and stops[2].g > first.g, "whole empower fill did not brighten")
    end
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
    fire("PLAYER_CAN_GLIDE_CHANGED")
    local f = flight()
    expect(f.visible and flightFrame.scripts.OnUpdate, "skyriding unavailable on ground")
    expect(f.vigor == 4 and f.vigorMax == 6 and near(f.vigorProgress, 0.4), "vigor and recharge")
    expect(f.wind == 1 and f.windMax == 3 and near(f.windProgress, 0.4), "wind and recharge")
    expect(not f.fast and f.speed == 0, "stationary mount counted as fast")
    expect(not flightFrame.events.UNIT_SPELLCAST_SUCCEEDED and not flightFrame.events.UNIT_AURA,
        "flight subscribed to unrelated spell or aura events")
    expect(flightFrame.events.SPELL_UPDATE_CHARGES, "missing charge updates while mounted")
    expect(flightFrame.events.SPELL_UPDATE_COOLDOWN, "missing cooldown updates while mounted")
    local fv = ns.flight
    local function checkWhirl(progress)
        local state = flight()
        local known = progress ~= nil
        expect(state.whirlKnown == known, "Whirling Surge readability")
        if known then
            expect(near(state.whirlProgress, progress), "Whirling Surge recharge fraction")
        end
        if not fv then return end
        local dot = fv.whirl
        expect(dot and dot:IsVisible(), "Whirling Surge dot missing")
        expect(dot.unknown:IsVisible() == (not known), "Whirling Surge unknown marker")
        if not known then
            local text = dot.unknown:GetText()
            expect(text == "–" or text == "—" or text == "-", "unknown cooldown must display a dash")
        end
        local filled = known and progress > 0
        expect(dot.clip:IsVisible() == filled and dot.orb:IsVisible() == filled,
            "Whirling Surge empty or stale fill")
        if filled then
            expect(near(dot.clip:GetWidth(), 16) and near(dot.clip:GetHeight(), 16 * progress),
                "Whirling Surge must reveal vertically at fixed width")
            local edge, owner, point, x, y = dot.clip:GetPoint()
            expect(edge == "BOTTOM" and owner == dot and point == "BOTTOM" and x == 0 and y == 0,
                "Whirling Surge must fill from the bottom")
            local center, slot, anchor, ox, oy = dot.orb:GetPoint()
            expect(dot.orb:GetParent() == dot.clip and center == "CENTER" and slot == dot and
                anchor == "CENTER" and ox == 0 and oy == 0, "Whirling Surge orb moved with clip")
        end
    end
    expect(whirlReads > 0, "missing spell 361584 cooldown query")
    checkWhirl(1)
    if fv then
        expect(fv.root:IsVisible() and #fv.vigor == 6 and #fv.wind == 3, "skyriding frame layout")
        expect(near(fv.vigor[4]:GetValue(), 1) and near(fv.vigor[5]:GetValue(), 0.4) and
            near(fv.vigor[6]:GetValue(), 0), "vigor bars not mapped to charges")
        expect(fv.vigorSpark:IsVisible() and select(2,fv.vigorSpark:GetPoint()) == fv.vigor[5].fill
            and fv.vigorSpark:GetNumPoints()==1, "the shared spark must follow only the recharging slot")
        expect(near(fv.wind[2].clip:GetWidth(), 6.4) and near(fv.wind[2].clip:GetHeight(), 16)
            and not fv.wind[3].clip:IsVisible(), "Second Wind must fill horizontally")
        expect(not fv.flow:IsVisible() and near(fv.speed:GetValue(), 0), "idle flight fill")
    end
    local prior = count.Flight
    tick(0.12)
    expect(count.Flight == prior, "ground polling too frequent")
    tick(0.06)
    expect(count.Flight == prior + 1, "ground polling stalled")
    sim.charges[372610], sim.charges[372608] = sim.charges[372608], nil
    sim.air, sim.speed = true, 70
    fire("PLAYER_IS_GLIDING_CHANGED")
    f = flight()
    expect(near(f.speed, 1000) and f.fast, "fast flight without aura data")
    expect(f.vigorKnown and f.vigor == 4, "fallback shared charges")
    if fv then
        expect(fv.label:GetText() == "1000%" and near(fv.speed:GetValue(), 0.7), "flight speed display")
        expect(fv.flow:IsVisible(), "fast flight flow")
    end
    prior = count.Flight
    tick(0.06)
    expect(count.Flight == prior + 1, "in-flight update")
    for _, speed in ipairs({59.99, 60, 60.01, 0}) do
        sim.speed = speed
        tick(0.06)
        local fast = speed >= 60
        expect(flight().fast == fast, "fast threshold at " .. speed .. " yd/s")
        if fv then
            expect(fv.flow:IsVisible() == fast, "flow threshold at " .. speed .. " yd/s")
            expect(near(fv.speed:GetValue(), speed / 100), "zero-based speed range")
        end
    end
    sim.charges[425782].currentCharges = 3
    fire("SPELL_UPDATE_CHARGES")
    expect(flight().wind == 3 and flight().windProgress == 0, "immediate Second Wind refresh")
    if fv then expect(fv.wind[3].clip:IsVisible(), "third charge not drawn") end

    -- Use the actual cooldown record, independent of the three charge pips.
    local function cooldown(start, duration, gcd)
        sim.cooldowns[WHIRL] = {startTime = start, duration = duration, isOnGCD = gcd or false,
            isEnabled = true, isActive = true, modRate = 1}
        fire("SPELL_UPDATE_COOLDOWN")
    end
    cooldown(GetTime(), 30)
    checkWhirl(0)
    cooldown(GetTime() - 7.5, 30)
    checkWhirl(0.25)
    tick(0.2)
    expect(flight().whirlProgress > 0.25 and flight().whirlProgress < 0.27, "Whirling Surge not advancing")
    cooldown(GetTime() - 15, 30)
    checkWhirl(0.5)
    expect(flight().wind == 3, "Whirling Surge changed Second Wind")
    -- The native duration can account for cooldown rate changes.
    whirlTimer = sim.timer(GetTime() - 18, 24)
    fire("SPELL_UPDATE_COOLDOWN")
    checkWhirl(0.75)
    whirlTimer = sim.timer(GetTime() - 18, 24, true)
    fire("SPELL_UPDATE_COOLDOWN")
    checkWhirl(nil)
    whirlTimer = nil
    cooldown(GetTime() - 30.1, 30)
    checkWhirl(1)
    cooldown(GetTime(), 1.5, true)
    checkWhirl(1)
    cooldown(secret(GetTime()), secret(30))
    checkWhirl(nil)
    sim.cooldowns[WHIRL] = nil
    fire("SPELL_UPDATE_COOLDOWN")
    checkWhirl(1)

    sim.charges[372610].currentCharges = secret(4)
    sim.privateSpells[425782] = true
    sim.privateSpells[WHIRL] = true
    sim.speed = secret(70)
    sim.combat = true
    fire("PLAYER_REGEN_DISABLED")
    tick(0.3)
    f = flight()
    checkWhirl(nil)
    expect(not f.vigorKnown and not f.windKnown and f.speed == 0 and not f.fast, "restricted flight data not masked")
    if fv then
        expect(fv.unknown:IsVisible() and not fv.flow:IsVisible(), "restricted flight display")
        for _, slot in ipairs(fv.wind) do
            expect(slot.unknown:IsVisible() and not slot.clip:IsVisible(), "hidden wind count must not look usable")
        end
    end
    sim.air, sim.mounted, sim.canFly, sim.combat, sim.speed = false, false, false, false, 0
    fire("PLAYER_REGEN_ENABLED")
    fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    expect(not flight().visible and not flightFrame.scripts.OnUpdate, "dismount did not stop polling")
    expect(not flightFrame.events.SPELL_UPDATE_CHARGES, "dismount did not unregister charge events")
    expect(not flightFrame.events.SPELL_UPDATE_COOLDOWN, "dismount did not unregister cooldown updates")
    if fv then expect(not fv.root:IsVisible(), "flight display after dismount") end
    sim.privateSpells[WHIRL] = nil
    local lastReads = whirlReads
    fire("SPELL_UPDATE_COOLDOWN")
    tick(0.2)
    expect(whirlReads == lastReads, "Whirling Surge still polled while dismounted")
    print("PASS speed-based flight, vigor, Second Wind, Whirling Surge cooldown, protected data and dismount")
end

if not TEST_DRIVERS then
    dofile("tests/commands.lua")(sim, ns, expect)
end
expect(auraReads == 0 and extraCooldownReads == 0, "unexpected aura or unrelated cooldown lookup")
print("PASS " .. checks .. " checks")
