-- Event wake-up, same-session reuse and explicit measurement only.
local sim=dofile("tests/wow.lua")
sim.installSettings()
local ns={}
local scans,lookups=0,0
C_AddOns={
    GetNumAddOns=function() return 2 end,
    GetAddOnInfo=function(i) return i==2 and "SkyCast" or "OtherAddon" end,
}
function UpdateAddOnMemoryUsage() scans=scans+1 end
function GetAddOnMemoryUsage(i) assert(i==2) return 432.1 end
for _,name in ipairs({"GetSpellCharges","GetSpellCooldown"}) do
    local fn=C_Spell[name]
    C_Spell[name]=function(id)
        if id~=61304 then lookups=lookups+1 end
        return fn(id)
    end
end
SkyCastDB={castX=20,castY=124,flightX=0,flightY=320,glow=0.8,lastGlowDefault=0.7}
for _, file in ipairs({"Visuals","Config","CastView","FlightView","CastDriver","FlightDriver","Settings","Core"}) do
    assert(loadfile((source_path or "SkyCast/")..file..".lua"))("SkyCast",ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD",true,false)
local f,c,db=ns.flight,ns.cast,ns.db
assert(not f.speed and not f.root.handle and not c.root.handle)
assert(db.castX==20 and db.castY==124 and db.flightX==0 and db.flightY==320 and db.glow==0.8)
local driver
for _,v in ipairs(sim.frames) do
    if v.events.PLAYER_CAN_GLIDE_CHANGED then driver=v end
end
local function sleeping() return not driver:GetScript("OnUpdate") end
assert(sleeping() and lookups==0)
sim.canFly,sim.mounted=true,true
local vigor={currentCharges=6,maxCharges=6}
sim.charges[372608]=vigor
sim.charges[425782]={currentCharges=3,maxCharges=3}
sim.fire("PLAYER_CAN_GLIDE_CHANGED")
assert(f.root:IsVisible() and sleeping() and not f.vigorSpark:IsVisible())
local initial=lookups
sim.tick(15)
assert(lookups==initial)
sim.fire("PLAYER_STARTED_MOVING")
sim.speed=7.7
sim.tick(0.2)
assert(not sleeping() and f.label:GetText()=="110%")
sim.speed=0
sim.tick(0.2)
assert(sleeping() and f.value==0)
local function spend(n)
    vigor.currentCharges=n
    vigor.cooldownStartTime=GetTime()-3
    vigor.cooldownDuration=10
    sim.fire("SPELL_UPDATE_CHARGES")
    assert(not sleeping() and f.vigorSpark:IsVisible())
    assert(select(2,f.vigorSpark:GetPoint())==f.vigor[n+1].fill)
    assert(math.abs(f.vigor[n+1]:GetValue()-0.3)<0.0001)
end
spend(5)
spend(2)
sim.tick(0.5)
assert(f.vigor[3]:GetValue()>0.33 and f.vigor[4]:GetValue()==0)
vigor.currentCharges=6
sim.tick(1.2) -- missed charge event
assert(sleeping() and not f.vigorSpark:IsVisible() and f.vigor[6]:GetValue()==1)
sim.cooldowns[361584]={startTime=GetTime()-15,duration=30,isActive=true}
sim.fire("SPELL_UPDATE_COOLDOWN")
assert(not sleeping() and math.abs(f.whirl.clip:GetHeight()-8)<0.001)
sim.privateSpells[361584]=true
sim.tick(0.2)
assert(not f.whirl.clip:IsVisible() and f.whirl.unknown:IsVisible())
sim.privateSpells[361584]=false
sim.cooldowns[361584]=nil
sim.fire("PLAYER_REGEN_ENABLED")
assert(sleeping() and f.whirl.clip:GetHeight()==16)
sim.speed,sim.air=7.7,true
sim.fire("PLAYER_IS_GLIDING_CHANGED")
assert(not sleeping() and math.abs(f.value-0.077)<0.0001)
initial=lookups
sim.tick(10)
assert(lookups-initial<=33)
db.flightWhirl=false
db.flightVigor=false
db.flightWind=false
ns.ApplySettings("flightWind")
assert(not driver.events.SPELL_UPDATE_COOLDOWN and not driver.events.SPELL_UPDATE_CHARGES)
initial=lookups
sim.tick(3)
assert(initial==lookups)
db.flightWhirl=true
db.flightVigor=true
db.flightWind=true
ns.ApplySettings("flightVigor")
assert(driver.events.SPELL_UPDATE_COOLDOWN and driver.events.SPELL_UPDATE_CHARGES)
local at=GetTime()
c:Begin("cast","Test",135924,585,nil,at*1000,(at+2)*1000,false,nil,true)
c:GCD(nil,at,1.5,true)
local timer,clock=c.timer,c.gcdTimer
assert(timer and clock and timer~=clock and c.root:GetScript("OnUpdate"))
ns.ApplySettings("flightHeight")
assert(c.timer==timer and c.gcdTimer==clock)
c:Clear()
assert(not c.root:GetScript("OnUpdate"))
c:Begin("cast","Test",135924,585,nil,at*1000,(at+2)*1000,false,nil,true)
c:GCD(nil,at,1.5,true)
assert(c.timer==timer and c.gcdTimer==clock)
c:Clear()
assert(scans==0)
SlashCmdList.SKYCAST("mem")
assert(scans==1 and sim.logs[#sim.logs]:find("432.1 KB",1,true))
sim.combat=true
SlashCmdList.SKYCAST("mem")
assert(scans==1)
sim.air,sim.canFly,sim.mounted=false,false,false
sim.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
assert(sleeping() and not driver.events.PLAYER_STARTED_MOVING)
print("PASS stationary wake/sleep, shared spark, restricted data, timer reuse, saved settings and on-demand memory check")
