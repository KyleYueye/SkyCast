-- Run from the repository root with Lua 5.1. No character settings required.
local sim = dofile("tests/wow.lua")
local ns = {}
local samples, records = 0, 0
local gliding = C_PlayerInfo.GetGlidingInfo
function C_PlayerInfo.GetGlidingInfo()
    samples = samples + 1
    return gliding()
end
for _, key in ipairs({"GetSpellCharges", "GetSpellCooldown"}) do
    local read = C_Spell[key]
    C_Spell[key] = function(id)
        records = records + 1
        return read(id)
    end
end
for _, name in ipairs({"Visuals", "Config", "FlightView", "FlightDriver"}) do
    assert(loadfile((source_path or "SkyCast/") .. name .. ".lua"))("SkyCast", ns)
end
ns.ReadSettings()
local view = ns.NewFlightView(CreateFrame("Frame", nil, UIParent))
view:ApplyStyle()
ns.StartFlightDriver(view)
local driver
for _, f in ipairs(sim.frames) do
    if f.events.PLAYER_CAN_GLIDE_CHANGED then driver = f end
end
local function asleep()
    return not driver:GetScript("OnUpdate")
end
local function checkIdle(seconds)
    assert(asleep() and view.value == 0 and view.label:GetText() == "", "mount should be at rest")
    local oldSamples, oldRecords = samples, records
    sim.tick(seconds)
    assert(oldSamples == samples and oldRecords == records, "sleeping mount still polling")
end
local function checkMoving(event)
    sim.fire("PLAYER_STARTED_MOVING")
    assert(not asleep(), "did not wake on movement")
    -- An intervening event sees the previous speed. It must not cancel or
    -- postpone the 150 ms ground sample, even if every cooldown is ready.
    sim.tick(0.10)
    sim.fire(event)
    sim.speed = 7.7
    sim.tick(0.08)
    assert(not asleep() and view.label:GetText() == "110%", "lost movement after " .. event)
    assert(math.abs(view.value - 0.077) < 1e-6 and view.spark:IsVisible(), "low-speed fill")
    sim.speed = 0
    sim.tick(0.18)
    checkIdle(1)
end

sim.canFly, sim.mounted = true, true
sim.charges[372608] = {currentCharges = 6, maxCharges = 6}
sim.charges[425782] = {currentCharges = 3, maxCharges = 3}
sim.fire("PLAYER_CAN_GLIDE_CHANGED")
checkIdle(60)
checkMoving("SPELL_UPDATE_CHARGES")
checkMoving("SPELL_UPDATE_COOLDOWN")
sim.combat = true
checkMoving("PLAYER_REGEN_DISABLED")
sim.combat = false
checkMoving("PLAYER_REGEN_ENABLED")

-- A short tap can end before speed ever changes. Sleep after one sample.
sim.fire("PLAYER_STARTED_MOVING")
sim.fire("SPELL_UPDATE_COOLDOWN")
sim.fire("SPELL_UPDATE_CHARGES")
local before = samples
sim.tick(0.20)
assert(samples == before + 1, "expected exactly one movement sample")
checkIdle(60)

-- Entering flight while a ground sample is pending must switch to 50 ms.
sim.fire("PLAYER_STARTED_MOVING")
sim.air, sim.speed = true, 60
sim.fire("PLAYER_IS_GLIDING_CHANGED")
assert(view.flow:IsVisible() and math.abs(view.value - 0.6) < 1e-6)
sim.speed = 59.9
sim.tick(0.06)
assert(not view.flow:IsVisible() and math.abs(view.value - 0.599) < 1e-6)
sim.air, sim.speed = false, 0
sim.fire("PLAYER_IS_GLIDING_CHANGED")
checkIdle(1)

-- Dismount cancels pending work. A fresh stationary mount must not inherit it.
local count = #sim.objects
for i = 1, 20 do
    sim.fire("PLAYER_STARTED_MOVING")
    sim.mounted, sim.canFly = false, false
    sim.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    assert(asleep() and not view.root:IsVisible() and not driver.events.PLAYER_STARTED_MOVING)
    sim.mounted, sim.canFly = true, true
    sim.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    checkIdle(1)
end
assert(count == #sim.objects, "remount leaked flight controls")
print("PASS movement event races, 110% fill, idle sleep, takeoff, landing and repeated remounts")
