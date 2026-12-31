-- The icon uses the original narrow spark and a single solid leading line.
-- Check the native timer binding and texture flags, not rendered frame rate.
local sim=dofile("tests/wow.lua")
sim.noModels,sim.noAtlas=NO_MODELS==true,NO_ATLAS==true
local ns={}
for _,name in ipairs({"Visuals","Config","CastView"}) do
    assert(loadfile((source_path or "SkyCast/")..name..".lua"))("SkyCast",ns)
end
SkyCastDB={showCastTime=false}
ns.ReadSettings()
local v=ns.NewCastView(CreateFrame("Frame",nil,UIParent))
v:ApplyStyle()
local swipe,beam=v.swipe,v.swipeEdge
local function smooth(t)
    assert(t.props.SnapToPixelGrid[1]==false and t.props.TexelSnappingBias[1]==0)
end
smooth(swipe.fill)
assert(swipe:GetWidth()==48 and swipe:GetHeight()==34)
assert(beam:GetParent()==v.icon:GetParent() and beam:GetAlpha()==0.55)
assert(beam:GetWidth()==6 and beam:GetHeight()==34)
local point,target,side,x,y=beam:GetPoint()
assert(point=="CENTER" and target==swipe.fill and side=="RIGHT" and x==0 and y==0)
assert(not v.icon:GetParent().props.ClipsChildren,"Proc ring clipped")
assert(beam:GetFrameLevel()==v.icon:GetParent():GetFrameLevel()+3)
local art,line=unpack(beam.children)
assert(#beam.children==2 and line:GetWidth()==1 and line:GetHeight()==34)
assert(line:GetPoint()=="CENTER" and not line.props.Gradient)
for _,t in ipairs({art,line}) do
    smooth(t)
    assert(t.props.BlendMode[1]=="ADD")
end
local colors={cast={1,0.90,0.18},channel={0,1,1},empower={1,0.16,0.06}}
local function cast(kind,length,private)
    local start=GetTime()
    local timer=sim.timer(start,length,private)
    if kind~="empower" then
        timer.GetElapsedPercent=function() error("icon swipe polled progress") end
    end
    local from,to
    if not private then from,to=start*1000,(start+length)*1000 end
    v:Begin(kind,"Long",135924,585,timer,from,to,false,4,true)
    local binding=swipe.props.Timer
    for i=1,3 do assert(binding[i]==v.bar.props.Timer[i],"timer divergence") end
    assert(binding[1]==timer and binding[2]==Enum.StatusBarInterpolation.Immediate)
    assert(binding[3]==(kind=="channel" and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime))
    for _,t in ipairs({art,line}) do
        local tint=t.props.VertexColor
        for i=1,3 do assert(tint[i]==colors[kind][i]) end
        assert(tint[4]==0.95)
    end
    assert(swipe.fill.props.Gradient[3].a==0.38)
    assert(not swipe:GetScript("OnUpdate") and not beam:GetScript("OnUpdate"))
    if kind~="empower" then assert(not v.root:GetScript("OnUpdate")) end
    sim.tick(length*0.87)
    assert(binding==swipe.props.Timer and v.swipeEdge==beam and swipe:IsVisible())
    v:Clear()
    assert(not beam:IsVisible() and not v.root:GetScript("OnUpdate"))
end
local modes={"cast","channel","empower"}
for _,kind in ipairs(modes) do cast(kind,8,false) end
local objs=#sim.objects
for _,duration in ipairs({8,20,60}) do
    for _,scale in ipairs({0.5,1,1.25,2}) do
        ns.db.iconScale=scale
        v:ApplyStyle()
        for _,kind in ipairs(modes) do cast(kind,duration,true) end
    end
end
assert(#sim.objects==objs,"swipe grew across repeats")
print("PASS original bright line, 8/20/60s linked timers, reverse channels, 4 scales, no new widgets")
