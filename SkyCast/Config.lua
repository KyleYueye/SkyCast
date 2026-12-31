local _, ns = ...
local V = ns.V
local defaults, fields, pages = {}, {}, {}
ns.defaults, ns.fields, ns.pages = defaults, fields, pages
local page, section
local function tab(name, sample)
    page = {name=name, sample=sample}
    pages[#pages+1] = page
end
local function group(name, hint)
    section = {name=name, hint=hint}
    page[#page+1] = section
end
local function add(key, label, initial, kind, lo, hi, step, factor, suffix)
    local entry = {key=key, label=label, kind=kind or type(initial)}
    if entry.kind=="number" then
        entry.lo, entry.hi = lo, hi
        entry.step, entry.factor, entry.suffix = step or 1, factor or 1, suffix or ""
    end
    defaults[key], fields[key] = initial, entry
    section[#section+1] = entry
end
local function pct(key, label, initial, lo, hi)
    add(key, label, initial, "number", lo or 0, hi or 1, 5, 100, "%")
end
local function color(key, label, r, g, b)
    add(key, label, {r,g,b}, "color")
end
local function geometry(k, w, h, y, bg)
    add(k.."X", "水平位置 X", 0, "number", -8000, 8000)
    add(k.."Y", "垂直位置 Y", y, "number", -8000, 8000)
    add(k.."Width", "宽度", w, "number", k=="cast" and 160 or 200, k=="cast" and 550 or 600)
    add(k.."Height", "高度", h, "number", 14, 55)
    pct(k.."Scale", "整体缩放", 1, 0.5, 2)
    pct(k.."BgAlpha", "背景不透明度", bg)
end

tab("施法条", 1)
group("位置与尺寸", "屏幕中心为原点，向右、向上为正值")
add("cast", "启用施法条", true)
add("hide", "隐藏系统施法条", true)
geometry("cast",240,25,-265,0.76)
group("法术信息")
add("showSpell", "法术名称", true)
add("showCastTime", "施法时间", true)
add("showShield", "不可打断提示", true)
add("showIcon", "技能图标", true)
group("技能图标")
pct("iconScale","图标大小",1,0.5,2)
add("iconGap","图标间距",16,"number",0,80)
pct("proc","发光边框",1)
pct("glow","外围粒子",0.7)
group("延迟与公共冷却")
add("latency", "显示延迟区", true)
pct("latencyAlpha","延迟区不透明度",0.82)
add("gcd", "公共冷却条", true)
add("showGCDTime", "公共冷却时间", true)
add("gcdHeight", "冷却条高度", 2, "number", 1,10)
add("gcdGap", "冷却条间距",12,"number",0,60)

group("共用设置", "修改或重置时同时影响两条")
add("models","三维模型",true)
pct("flow","流光强度",1)
local shared = section

tab("驭空术", 4)
group("位置与尺寸", "屏幕中心为原点，向右、向上为正值")
add("flight", "启用驭空术条", true)
add("flightDecor", "金属装饰", true)
geometry("flight",320,27,-132,1)
group("飞行速度", "满条速度须高于起点")
add("flightMinSpeed","起点速度",0,"number",0,3000,10,1,"%")
add("flightMaxSpeed","满条速度",10000/7,"number",1,4000,10,1,"%")
add("flightSpeedText", "显示速度数字", true)
group("冷却记录", "上方为回旋疾冲，下方为复苏之风")
add("flightVigor", "六格共享充能", true)
add("flightWind", "复苏之风圆点", true)
add("flightWhirl", "回旋疾冲圆点", true)
page[#page+1] = shared

local function font(k)
    add(k.."Font","字体","@default","font")
    add(k.."Outline","字体描边","OUTLINE","outline")
    add(k.."Shadow","文字阴影",true)
end

-- Each bar has an appearance page under its own tab.
tab("施法条",1)
group("字体", "支持共享媒体字体")
font("cast")
add("castFontSize","法术名称字号",14,"number",8,36)
add("castTimerSize","施法时间字号",11,"number",8,32)
add("gcdFontSize","公共冷却字号",10,"number",8,24)
group("配色", "左右同色即为纯色")
color("castLow","读条左端",0.10,0.46,1)
color("castHigh","读条右端",0.65,0.22,1)
color("channelLow","引导左端",0.71,0.91,0.22)
color("channelHigh","引导右端",0.71,0.91,0.22)
color("latencyColor","延迟区",0.88,0.88,0.88)
color("castText","法术名称",1,1,1)
color("castTimeText","施法时间",1,1,1)
color("gcdColor","公共冷却条",1,1,1)
group("蓄力", "关闭阶段变色后使用蓄力底色")
add("empowerStages","蓄力阶段变色",true)
color("empowerColor","蓄力底色",1,0.37,0.10)

tab("驭空术",4)
group("字体", "支持共享媒体字体")
font("flight")
add("flightFontSize","速度字号",11,"number",8,36)

group("配色", "点击色块或输入色值")
color("flightLow","速度条左端",0.50,0,1)
color("flightHigh","速度条右端",0,1,1)
color("flightText","常规速度数字",1,1,1)
color("flightFastText","高速数字",0,1,1)
color("flightVigorTop","充能格上端",0,0.5,1)
color("flightVigorBottom","充能格下端",0,1,1)
color("flightWindTop","复苏之风上端",0.94,0.64,1)
color("flightWindBottom","复苏之风下端",0.52,0.12,0.95)
color("flightWhirlTop","回旋疾冲上端",1,0.96,0.52)
color("flightWhirlBottom","回旋疾冲下端",1,0.42,0.03)

function ns.CopyValue(value)
    if type(value) == "table" then return {value[1],value[2],value[3]} end
    return value
end
function ns.Snapshot()
    local t = {}
    for key in pairs(defaults) do t[key] = ns.CopyValue(ns.db[key]) end
    return t
end
function ns.Restore(values)
    for key, value in pairs(values) do
        if fields[key] then ns.db[key] = ns.CopyValue(value) end
    end
end
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
function ns.Coerce(key, value)
    local entry, initial = fields[key], defaults[key]
    if type(value) ~= type(initial) then return ns.CopyValue(initial) end
    if entry.kind=="number" then
        if not finite(value) then return initial end
        return math.min(entry.hi, math.max(entry.lo, value))
    elseif entry.kind=="color" then
        local rgb={}
        for i=1,3 do rgb[i]=finite(value[i]) and V.clamp(value[i]) or initial[i] end
        return rgb
    elseif entry.kind=="outline" and value~="NONE" and value~="OUTLINE" and value~="THICKOUTLINE" then
        return initial
    end
    return value
end
function ns.ReadSettings()
    if type(SkyCastDB)~="table" then SkyCastDB={} end
    ns.db = SkyCastDB
    local db=ns.db
    db.alternate=nil -- retired model selector
    if db.proc==nil then
        if db.glow==0 then db.proc=0 end
        if db.glow==0.2 then db.glow=defaults.glow end
    end
    if db.glow==(db.lastGlowDefault or 0.5) then db.glow=defaults.glow end
    db.lastGlowDefault=defaults.glow
    for key in pairs(defaults) do db[key]=ns.Coerce(key,db[key]) end
    if db.flightMaxSpeed<=db.flightMinSpeed then
        db.flightMinSpeed,db.flightMaxSpeed=0,defaults.flightMaxSpeed
    end
end

local function media()
    return LibStub and LibStub("LibSharedMedia-3.0",true)
end
ns.outlines={{"OUTLINE","细描边"},{"THICKOUTLINE","粗描边"},{"NONE","无描边"}}
function ns.FontOptions()
    local options={{"@default","游戏默认"},{"@chat","聊天字体"},{"@unit","单位名称"}}
    local shared=media()
    if shared then
        for _,name in ipairs(shared:List("font")) do options[#options+1]={name,name} end
    end
    return options
end
function V.applyFont(fs, key, size)
    local db=ns.db
    local name, flags=db[key.."Font"],db[key.."Outline"]
    local path
    if name=="@chat" then path=ChatFontNormal and ChatFontNormal:GetFont()
    elseif name=="@unit" then path=UNIT_NAME_FONT or (SystemFont_Shadow_Med1 and SystemFont_Shadow_Med1:GetFont())
    elseif name~="@default" then
        local shared=media()
        if shared then path=shared:Fetch("font",name,true) end
    end
    if flags=="NONE" then flags="" end
    local ok,success=pcall(fs.SetFont,fs,path or STANDARD_TEXT_FONT,size,flags)
    if not ok or success==false then fs:SetFont(STANDARD_TEXT_FONT,size,flags) end
    local shadow=db[key.."Shadow"] and 1 or 0
    fs:SetShadowColor(0,0,0,0.9*shadow)
    fs:SetShadowOffset(shadow,-shadow)
end
