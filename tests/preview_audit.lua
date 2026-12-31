-- Exercises actual frame offsets from both preview views, including cases
-- where the shield or the lower charge dots exceed the bar's own bounds.
local sim=dofile("tests/wow.lua")
sim.installSettings()
sim.noModels,sim.noAtlas=NO_MODELS==true,NO_ATLAS==true
SkyCastDB=nil
local ns={}
for _,name in ipairs({"Visuals","Config","CastView","FlightView","CastDriver","FlightDriver","Settings","Core"}) do
    assert(loadfile((source_path or "SkyCast/")..name..".lua"))("SkyCast",ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD",true,false)
local db,P,cmd=ns.db,ns.options,SlashCmdList.SKYCAST
local function click(b)
    assert(b:IsVisible())
    b:GetScript("OnClick")(b,"LeftButton")
end
cmd("")
local panel=sim.category.frame
local cases=0
local function box(root,left,right,top,bottom)
    local _,parent,_,x,y=root:GetPoint()
    local s=root:GetScale()
    assert(parent==P.stage and s>0)
    local w=(P.frameWidth-18)/2
    assert((left-x)*s<=w and (right+x)*s<=w,"preview clipped horizontally")
    assert((top+y)*s<=51 and (bottom-y)*s<=51,"preview clipped vertically")
    cases=cases+1
end
for _,width in ipairs({150,300,412,480,595,850}) do
    panel:SetWidth(width)
    panel:GetScript("OnSizeChanged")(panel,width,640)
    assert(math.abs(P.frameWidth*P.surface:GetScale()-width)<0.01)
    for _,tab in ipairs(P.tabs) do assert(tab:GetWidth()>=60) end
    for i,tab in ipairs(P.tabs) do
        click(tab)
        for _,page in ipairs({i,i+2}) do
            if page~=i then click(P.appearance) end
            assert(P.tab==page and P.appearance:IsVisible())
            local reserved=select(4,P.appearance:GetPoint())+P.appearance:GetWidth()
            for j,mode in ipairs(P.modes) do
                assert(mode:IsVisible()==((i==1)==(j<=3)), "wrong module preview")
                if mode:IsVisible() then
                    assert(-select(4,mode:GetPoint())+mode:GetWidth()<=P.frameWidth-18-reserved,
                        "preview mode overlaps appearance button")
                end
            end
        end
    end
    for _,h in ipairs({14,25,55}) do
        click(P.tabs[1])
        for _,w in ipairs({160,240,550}) do
            db.castWidth,db.castHeight,db.castScale=w,h,2
            db.iconScale,db.iconGap=2,80
            db.gcdGap,db.gcdHeight,db.gcdFontSize=60,10,24
            for _,icon in ipairs({true,false}) do
                for _,gcd in ipairs({true,false}) do
                    db.showIcon,db.gcd=icon,gcd
                    click(P.modes[2])
                    local v=P.cast
                    local top=math.max(icon and 36 or 0,h/2+(v.shield and 8 or 0))
                    local bottom=math.max(icon and 36 or 0,h/2+(v.shield and 12 or 0),gcd and h/2+82 or 0)
                    box(v.root,w/2+(icon and 176 or 0),w/2+v.shieldOutset,top,bottom)
                end
            end
        end
        click(P.tabs[2])
        for _,w in ipairs({200,320,600}) do
            db.flightWidth,db.flightHeight,db.flightScale=w,h,2
            for i=4,5 do
                click(P.modes[i])
                local span=i==5 and w*440/320 or w+18
                box(P.flight.root,span/2,span/2,h/2+(i==5 and 37.5 or 20),h/2+34)
            end
        end
    end
end
-- Repeated RGB callbacks should not restart either live or preview timers.
cmd("reset")
click(P.tabs[1])
click(P.appearance)
local at=GetTime()
sim.cast={kind="cast",name="Heal",id=2061,icon=135907,startMS=at*1000,endMS=(at+2)*1000,
    duration=sim.timer(at,2),barID=1,guid="a",locked=false}
sim.fire("UNIT_SPELLCAST_START","player","a",2061,1)
local methods=getmetatable(UIParent).__index
local setTimer,starts=methods.SetTimerDuration,0
methods.SetTimerDuration=function(self,...)
    starts=starts+1
    return setTimer(self,...)
end
click(P.controls.castLow.action)
local objects=#sim.objects
for i=1,256 do sim.pickColor(i/256,0.5,0.25) end
assert(starts==0 and objects==#sim.objects,"picker recreated timer or widget")
for _,v in ipairs({P.cast,ns.cast}) do
    local c=v.bar.fill.props.Gradient[2]
    assert(c.r==1 and c.g==0.5 and c.b==0.25 and v.kind=="cast")
end
sim.cancelColor()
assert(starts==0 and db.castLow[1]==ns.defaults.castLow[1])
-- Verify that every picker still paints its own layer, and that the
-- static empower color is usable when rank coloring is disabled.
local function swatch(key)
    click(P.controls[key].action)
    sim.pickColor(0.13,0.52,0.89)
    ColorPickerFrame:Hide()
end
local function match(key,c)
    assert((c[1] or c.r)==0.13 and (c[2] or c.g)==0.52 and (c[3] or c.b)==0.89,key)
end
for _,pair in ipairs({{"castLow",2},{"castHigh",3},{"channelLow",2},{"channelHigh",3}}) do
    swatch(pair[1])
    match(pair[1],P.cast.bar.fill.props.Gradient[pair[2]])
end
for k,p in pairs({castText="name",castTimeText="time",latencyColor="latency",gcdColor="gcd"}) do
    swatch(k)
    for _,v in ipairs({ns.cast,P.cast}) do
        local props=v[p].props
        match(k,props.ColorTexture or props.TextColor or props.StatusBarColor)
        if k=="castTimeText" then
            match(k,v.gcdLeft.props.TextColor)
            match(k,v.gcdTotal.props.TextColor)
        end
    end
end
click(P.controls.empowerStages.action)
swatch("empowerColor")
match("empowerColor",P.cast.bar.fill.props.Gradient[2])
sim.mounted,sim.canFly,sim.air,sim.speed=true,true,true,7.7
sim.fire("PLAYER_IS_GLIDING_CHANGED")
click(P.tabs[2])
click(P.appearance)
for _,p in ipairs({{"flightLow",2},{"flightHigh",3},{"flightVigorBottom",2},{"flightVigorTop",3},
        {"flightWindBottom",2},{"flightWindTop",3},{"flightWhirlBottom",2},{"flightWhirlTop",3}}) do
    local key,side=p[1],p[2]
    swatch(key)
    for _,f in ipairs({ns.flight,P.flight}) do
        if key:find("Vigor") then
            for _,b in ipairs(f.vigor) do match(key,b.fill.props.Gradient[side]) end
        elseif key:find("Wind") then
            for _,b in ipairs(f.wind) do match(key,b.orb.props.Gradient[side]) end
        elseif key:find("Whirl") then match(key,f.whirl.orb.props.Gradient[side])
        else match(key,f.speed.fill.props.Gradient[side]) end
    end
end
swatch("flightText")
match("flightText",P.flight.label.props.TextColor)
match("flightText",ns.flight.label.props.TextColor)
sim.speed=77
sim.fire("PLAYER_IS_GLIDING_CHANGED")
swatch("flightFastText")
match("flightFastText",P.flight.label.props.TextColor)
match("flightFastText",ns.flight.label.props.TextColor)
HideUIPanel(SettingsPanel)
-- If exactly one of the two models fails, only the glint fallback renders.
sim.noModels=false
local setModel=methods.SetModel
for _,bad in ipairs({328500,2006342}) do
    methods.SetModel=function(self,id) return id~=bad and setModel(self,id) end
    local bar=ns.V.bar(UIParent,1,240,25)
    local flow=ns.V.flow(bar,240,25)
    flow:Enable(true)
    assert(flow.fallback and flow.fallback:IsVisible())
    for _,child in ipairs(flow.children) do
        if child.model then assert(not child:IsVisible(),"partial model rendered over fallback") end
    end
    flow:Enable(false)
    assert(not flow:IsVisible())
end
methods.SetModel=setModel
print("PASS "..cases.." preview bounds, 19 colors, 256 updates without timer restarts, partial model failures")
