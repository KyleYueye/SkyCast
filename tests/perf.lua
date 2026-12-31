-- Lua 5.1 only. Compare the same simulator in fresh processes against each
-- source tree. This estimates relative cost; these are not client RAM figures.
local sim = dofile("tests/wow.lua")
sim.installSettings()
local ns = {}
local function mem()
    collectgarbage("collect")
    collectgarbage("collect")
    return collectgarbage("count")
end
local reads,updates,colors = 0,0,0
local function instrument(tbl,key,kind)
    local fn=tbl[key]
    tbl[key]=function(...)
        if kind=="spell" then
            reads=reads+1
            local result=fn(...)
            if not result then return nil end
            -- Simulate a fresh API result; leave duration objects intact.
            local copy={}
            for k,v in pairs(result) do copy[k]=v end
            return copy
        end
        if kind=="color" then colors=colors+1 else updates=updates+1 end
        return fn(...)
    end
end
instrument(C_Spell,"GetSpellCharges","spell")
instrument(C_Spell,"GetSpellCooldown","spell")
instrument(_G,"CreateColor","color")
local methods=getmetatable(UIParent).__index
for _,method in ipairs({"Show","Hide","SetValue","SetText","SetWidth","SetHeight","SetAlpha","SetGradient","SetModelAlpha","SetTextColor","SetVertexColor"}) do
    instrument(methods,method)
end
local frame0,object0=#sim.frames,#sim.objects
local base=mem()
local function report(label)
    local used=mem()-base
    print(("%-22s %7.1f KiB  %4d frames  %4d objects   %5d spell records   %6d writes   %4d colors"):format(
        label,used,#sim.frames-frame0,#sim.objects-object0,reads,updates,colors))
    reads,updates,colors=0,0,0
end
for _, file in ipairs({"Visuals","Config","CastView","FlightView","CastDriver","FlightDriver","Settings","Core"}) do
    assert(loadfile((source_path or "SkyCast/")..file..".lua"))("SkyCast",ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD",true,false)
report("Login")
sim.tick(30)
report("Idle 30s")
local function cast(i)
    local at=GetTime()
    sim.cast={kind="cast",name="Heal",id=2061,icon=135907,startMS=at*1000,endMS=(at+1.5)*1000,
        duration=sim.timer(at,1.5),barID=i,guid="a"..i,locked=false}
    sim.fire("UNIT_SPELLCAST_START","player","a"..i,2061,i)
    sim.tick(1.5)
    sim.cast=nil
    sim.fire("UNIT_SPELLCAST_STOP","player","a"..i,2061,i)
end
cast(1)
report("Cast 1")
for i=2,101 do cast(i) end
report("Cast 100")
sim.canFly,sim.mounted=true,true
sim.charges[372608]={currentCharges=6,maxCharges=6}
sim.charges[425782]={currentCharges=3,maxCharges=3}
sim.fire("PLAYER_CAN_GLIDE_CHANGED")
report("Mount")
sim.tick(60)
report("Mounted full 60s")
sim.speed,sim.air=70,true
sim.fire("PLAYER_IS_GLIDING_CHANGED")
report("Takeoff")
for i=1,60 do
    sim.speed=50+25*math.sin(i*0.16)
    sim.tick(1)
end
report("Flying 60s")
local now=GetTime()
sim.charges[372608]={currentCharges=4,maxCharges=6,cooldownStartTime=now,cooldownDuration=14,timer=sim.timer(now,14)}
sim.charges[425782]={currentCharges=1,maxCharges=3,cooldownStartTime=now,cooldownDuration=180}
sim.cooldowns[361584]={startTime=now,duration=30,isActive=true,isEnabled=true}
sim.fire("SPELL_UPDATE_CHARGES")
sim.fire("SPELL_UPDATE_COOLDOWN")
sim.tick(10)
assert(math.abs(ns.flight.whirl.clip:GetHeight()-16/3)<0.1)
assert(math.abs(ns.flight.vigor[5]:GetValue()-10/14)<0.01)
report("Recharging 10s")
sim.canFly,sim.air,sim.mounted,sim.speed=false,false,false,0
sim.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
report("Dismount")
local cmd=SlashCmdList.SKYCAST
local function click(b)
    assert(b:IsVisible(),"cannot tour a hidden control")
    b:GetScript("OnClick")(b,"LeftButton")
end
local function tour()
    local P=ns.options
    local visited,samples=0,0
    for i,b in ipairs(P.tabs) do
        click(b)
        assert(P.tab==i)
        visited=visited+1
        -- Run each sample once, on its own module's general page.
        for j,mode in ipairs(P.modes) do
            if mode:IsVisible() then
                click(mode)
                assert(P.sample==j)
                sim.tick(0.3)
                samples=samples+1
            end
        end
        click(P.appearance)
        assert(P.tab==i+2)
        visited=visited+1
    end
    assert(visited==4 and visited==#ns.pages and samples==5,"incomplete settings tour")
end
cmd("")
report("Open cast settings")
tour()
report("All pages")
HideUIPanel(SettingsPanel)
report("Close settings")
local n=#sim.objects
for i=1,10 do cmd("") tour() HideUIPanel(SettingsPanel) end
assert(n==#sim.objects,"leaked new widgets across visits")
report("Ten repeat tours")
sim.tick(10)
report("Idle again 10s")
