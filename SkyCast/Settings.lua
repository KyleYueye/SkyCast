local addon, ns = ...
local V = ns.V
local category, panel, command
local P = {tab=1, sample=1, controls={}, tabs={}, modes={}, sections={}}
ns.options = P
local mintR, mintG, mintB = 12/255, 210/255, 159/255
local function label(parent, caption, size, point, x, y, tint)
    local fs=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
    fs:SetFont(STANDARD_TEXT_FONT,size,"")
    fs:SetShadowOffset(0,0)
    fs:SetPoint(point,parent,point,x,y)
    fs:SetJustifyH(point=="LEFT" and "LEFT" or point=="RIGHT" and "RIGHT" or "CENTER")
    fs:SetWordWrap(false)
    fs:SetText(caption)
    if tint then fs:SetTextColor(mintR,mintG,mintB)
    else fs:SetTextColor(0.90,0.91,0.93) end
    return fs
end

local function paint(b)
    if b.role=="switch" then
        if b.selected then b.plate:SetColorTexture(mintR,mintG,mintB,b.hover and 1 or 0.84)
        else b.plate:SetColorTexture(0.35,0.37,0.40,b.hover and 1 or 0.75) end
        local side=b.selected and "RIGHT" or "LEFT"
        b.knob:ClearAllPoints()
        b.knob:SetPoint(side,b,side,b.selected and -2 or 2,0)
        return
    end
    if b.rule then b.rule:SetShown(b.selected==true) end
    if b.role=="primary" then
        b.plate:SetColorTexture(mintR,mintG,mintB,b.hover and 1 or 0.86)
        b.label:SetTextColor(0.03,0.10,0.085)
    elseif b.selected then
        b.plate:SetColorTexture(mintR,mintG,mintB,b.role=="tab" and 0.05 or 0.14)
        b.label:SetTextColor(mintR,mintG,mintB)
    elseif b.hover then
        b.plate:SetColorTexture(0.23,0.25,0.27,1)
        b.label:SetTextColor(1,1,1)
    elseif b.role=="tab" or b.role=="mode" then
        b.plate:SetColorTexture(0,0,0,0)
        b.label:SetTextColor(0.73,0.76,0.78)
    else
        b.plate:SetColorTexture(0.17,0.185,0.20,1)
        b.label:SetTextColor(0.89,0.91,0.93)
    end
end
-- Rows are reused. A late menu selection or picker cancel must not overwrite
-- a later edit, reset, or a new visit to the same page.
local menuRevision=0
local function invalidateMenus()
    menuRevision=menuRevision+1
    P.picker=nil
end
local function clickButton(self,which)
    if InCombatLockdown() then return end
    if P.activeEdit then P.activeEdit:ClearFocus() end
    invalidateMenus()
    self.onPress(self,which)
end
local function enterButton(self) self.hover=true paint(self) end
local function leaveButton(self)
    if self.hover then self.hover=false paint(self) end
end
local function button(parent, caption, w, h, click, role)
    local b = CreateFrame("Button",nil,parent)
    b.role=role
    b:SetSize(w,h)
    b.plate=V.rect(b,"BACKGROUND")
    b.label=label(b,caption,role=="tab" and 14 or role=="mode" and 12 or 13,"CENTER",0,0)
    if role=="tab" then
        b.rule=V.rect(b,"ARTWORK",nil,nil,nil,nil,mintR,mintG,mintB,1)
        b.rule:ClearAllPoints()
        b.rule:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",4,0)
        b.rule:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-4,0)
        b.rule:SetHeight(2)
    end
    b.onPress=click
    b:SetScript("OnClick",clickButton)
    b:SetScript("OnEnter",enterButton)
    b:SetScript("OnLeave",leaveButton)
    b:SetScript("OnHide",leaveButton)
    paint(b)
    return b
end
local function selectButton(b,selected)
    if b.selected==selected then return end
    b.selected=selected
    paint(b)
end
local function flash(text)
    P.tip:Hide()
    P.feedback:SetText(text)
    P.feedbackUntil=GetTime()+3
end

-- This pair of views never subscribes to player events and never moves the
-- real anchors. Only the visible sample receives updates.
local demoFlight = {visible=true,vigorKnown=true,vigorMax=6,vigor=4,
    windKnown=true,windMax=3,wind=2,whirlKnown=true}
local function sampleTick(force)
    local db=ns.db
    local now=GetTime()
    local elapsed=now-P.start
    local phase=elapsed%3
    if P.sample<=3 then
        if not db.cast then return end
        local step=math.floor(elapsed/3)
        if force or step~=P.step then
            P.step=step
            local spell=ns.demoSpells[P.sample]
            local start=now-phase
            P.cast:Begin(spell[1], C_Spell.GetSpellName(spell[3]) or spell[2],
                C_Spell.GetSpellTexture(spell[3]) or spell[4],spell[3],nil,
                start*1000,(start+3)*1000,P.sample==2,4,true)
            if phase<1.5 then P.cast:GCD(nil,start,1.5,true) end
        end
        if phase>=1.5 and P.cast.gcdTimer then P.cast:GCD(nil,nil,nil,false) end
    elseif db.flight then
        local s=demoFlight
        s.minSpeed,s.maxSpeed=db.flightMinSpeed,db.flightMaxSpeed
        s.fast=P.sample==5
        s.speed=s.fast and 1100 or 110
        s.vigorProgress,s.windProgress=phase/3,(elapsed%6)/6
        s.whirlProgress=elapsed%6<3 and 1 or phase/3
        P.flight:Flight(s)
    end
end
-- Fit the painted edges in the clipped canvas. The icon, shield, charge
-- dots and GCD extend by different amounts on each side of the anchor.
local function fitSample(view,cast)
    local db=ns.db
    local width,height,dx,dy
    if cast then
        local shield=P.sample==2 and db.showShield and view.shield
        local glow=db.showIcon and db.proc>0 and view.proc~=false
        local left=db.showIcon and db.iconGap+(glow and 61 or 48)*db.iconScale or 0
        local right=shield and view.shieldOutset or 0
        local half=db.castHeight/2
        local icon=db.showIcon and (glow and 29 or 18)*db.iconScale or 0
        local text=math.max(db.showSpell and db.castFontSize or 0,db.showCastTime and db.castTimerSize or 0)/2
        local top=math.max(icon,text,half+(shield and 8 or 2))
        local bottom=math.max(icon,text,half+(shield and 12 or 2))
        if db.gcd then
            local digits=db.showGCDTime and db.gcdFontSize/2 or 0
            bottom=math.max(bottom,half+db.gcdGap+db.gcdHeight+digits)
        end
        width,height=db.castWidth+left+right+32,top+bottom
        dx,dy=(left-right)/2,(bottom-top)/2
    else
        local fast=P.sample==5 and db.flightDecor
        local top=fast and 38 or 21
        local bottom=db.flightWind and 35 or 29
        width=fast and db.flightWidth*440/320 or db.flightWidth+36
        height=db.flightHeight+top+bottom
        dx,dy=0,(bottom-top)/2
    end
    local root=view.root
    root:SetScale(math.min(cast and db.castScale or db.flightScale,(P.frameWidth-36)/width,98/height))
    root:ClearAllPoints()
    root:SetPoint("CENTER",P.stage,"CENTER",dx,dy)
end
local function preview()
    local db=ns.db
    local cast=P.sample<=3
    local view=cast and P.cast or P.flight
    P.renderedSample=P.sample
    P.cast:Clear()
    P.flight:Clear()
    for i,b in ipairs(P.modes) do selectButton(b,i==P.sample) end
    local off=(cast and not db.cast) or (not cast and not db.flight)
    P.disabled:SetShown(off)
    if off then
        P.disabled:SetText((cast and "施法条" or "驭空术条").."已关闭，"..(P.tab>2 and "请返回常规页开启" or "可在下方开启"))
        return
    end
    if InCombatLockdown() then return end
    view:ApplyStyle()
    fitSample(view,cast)
    sampleTick(true)
end
local function beginSample(i)
    P.sample=i
    P.start=GetTime()-(i==3 and 0.24 or 0.9)
end
local function mode(i)
    beginSample(i)
    preview()
end
local function suggested(key)
    if key=="flightFastText" then return 5 end
    if key=="flightMinSpeed" or key=="flightMaxSpeed" or key=="flightText" then return 4 end
    if key:match("^flight") then return P.sample>=4 and P.sample or 5 end
    if key:match("^channel") or key=="showShield" then return 2 end
    if key=="empowerStages" or key=="empowerColor" then return 3 end
    if key=="castLow" or key=="castHigh" then return 1 end
    if key=="flow" or key=="models" then return P.sample end
    return P.sample<=3 and P.sample or 1
end

local function setValue(field,value)
    if InCombatLockdown() or not panel:IsVisible() or not P.controls[field.key] then return end
    local k=field.key
    if field.kind=="color" then
        local old=ns.db[k]
        if old[1]==value[1] and old[2]==value[2] and old[3]==value[3] then return end
    end
    value=ns.Coerce(k,value)
    if (k=="flightMinSpeed" and value>=ns.db.flightMaxSpeed)
        or (k=="flightMaxSpeed" and value<=ns.db.flightMinSpeed) then
        flash("满条速度必须大于起点速度")
        P.controls[k]:Refresh()
        return
    end
    local sample=suggested(k)
    if sample~=P.sample then beginSample(sample) end
    ns.db[k]=value
    ns.ApplySettings(k)
end
local function byte(v) return math.floor(255*v+0.5) end
local function hex(rgb)
    return string.format("%02X%02X%02X",byte(rgb[1]),byte(rgb[2]),byte(rgb[3]))
end
local function pick(field)
    local picker=ColorPickerFrame
    if not picker or not picker.SetupColorPickerAndShow then
        flash("请在颜色输入框中填写六位色值")
        return
    end
    if picker:IsShown() then picker:Hide() end
    local old=ns.CopyValue(ns.db[field.key])
    local info={r=old[1],g=old[2],b=old[3],hasOpacity=false}
    P.picker=info
    info.swatchFunc=function()
        if P.picker==info then setValue(field,{picker:GetColorRGB()}) end
    end
    info.cancelFunc=function()
        if P.picker==info then setValue(field,old) P.picker=nil end
    end
    picker:SetupColorPickerAndShow(info)
end
local function formatted(field)
    local value=ns.db[field.key]
    if field.kind=="color" then return "#"..hex(value) end
    return string.format("%.0f",value*field.factor)..field.suffix
end
local function editor(row)
    local e=CreateFrame("EditBox",nil,row)
    e:SetHeight(25)
    e:SetAutoFocus(false)
    e:SetMaxLetters(12)
    e:SetFont(STANDARD_TEXT_FONT,13,"")
    e:SetJustifyH("CENTER")
    e:SetTextColor(0.94,0.97,1)
    local bg=V.rect(e,"BACKGROUND",nil,nil,nil,nil,0.065,0.07,0.08,1)
    e:SetScript("OnEditFocusGained",function(self)
        invalidateMenus()
        bg:SetColorTexture(0.055,0.24,0.19,1)
        self.original=self:GetText()
        self:HighlightText()
        P.activeEdit=self
    end)
    e:SetScript("OnEscapePressed",function(self) self:SetText(self.original or "") self:ClearFocus() end)
    e:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusLost",function(self)
        local field=row.field
        P.activeEdit=nil
        bg:SetColorTexture(0.065,0.07,0.08,1)
        local s=self:GetText()
        if s~=self.original and not InCombatLockdown() then
            local value
            if field.kind=="number" then
                if field.suffix=="%" then s=s:gsub("%%%s*$","") end
                local n=tonumber((s:gsub("−","-")))
                if n and n==n and math.abs(n)<math.huge then
                    value=math.floor(n+0.5)/field.factor
                    if value<field.lo or value>field.hi then
                        flash(string.format("可调范围  %.0f – %.0f%s",field.lo*field.factor,field.hi*field.factor,field.suffix))
                    end
                end
            else
                local rgb=s:match("^%s*#?(%x%x%x%x%x%x)%s*$")
                if rgb then value={tonumber(rgb:sub(1,2),16)/255,tonumber(rgb:sub(3,4),16)/255,tonumber(rgb:sub(5,6),16)/255} end
            end
            if value then setValue(field,value)
            else flash(field.kind=="color" and "请输入六位色值，如 #68BEFF" or "请输入数字，坐标可以为负数") end
        end
        self:SetText(formatted(field))
        self:HighlightText(0,0)
    end)
    row.edit=e
end
local function choices(field)
    if field.kind=="font" then
        if not P.fonts then P.fonts=ns.FontOptions() end
        return P.fonts
    end
    return ns.outlines
end
local function choose(row)
    local field=row.field
    local list=choices(field)
    if MenuUtil and MenuUtil.CreateContextMenu then
        local revision=menuRevision
        MenuUtil.CreateContextMenu(row.action,function(_,root)
            for _,item in ipairs(list) do
                local value=item[1]
                root:CreateRadio(item[2],function() return ns.db[field.key]==value end,
                    function()
                        if revision==menuRevision and row.field==field then
                            invalidateMenus()
                            setValue(field,value)
                        end
                    end)
            end
            if #list>12 and root.SetScrollMode then root:SetScrollMode(280) end
        end)
    else
        local index=0
        for i,item in ipairs(list) do if item[1]==ns.db[field.key] then index=i end end
        setValue(field,list[index%#list+1][1])
    end
end
-- Rows belong to screen positions, not individual settings. Resolve the
-- active field on click, so reusing a button can never edit its old field.
local rows={}
local function resetField(row)
    if P.activeEdit then P.activeEdit:ClearFocus() end
    invalidateMenus()
    local field=row.field
    setValue(field,ns.defaults[field.key])
end
local function stepField(b)
    local field=b:GetParent().field
    local multi=IsShiftKeyDown and IsShiftKeyDown() and 10 or 1
    local value=math.floor(ns.db[field.key]*field.factor+0.5)+b.dir*field.step*multi
    setValue(field,value/field.factor)
end
local function rowAction(b)
    local row=b:GetParent()
    local field=row.field
    if field.kind=="boolean" then setValue(field,not ns.db[field.key])
    elseif field.kind=="color" then pick(field)
    else choose(row) end
end
local function refreshRow(self)
    local field=self.field
    local value=ns.db[field.key]
    if field.kind=="number" or field.kind=="color" then
        if not self.edit:HasFocus() then self.edit:SetText(formatted(field)) end
        if field.kind=="color" then self.swatch:SetColorTexture(value[1],value[2],value[3],1) end
    elseif field.kind=="boolean" then
        selectButton(self.action,value)
    else
        local name="游戏默认"
        for _,item in ipairs(choices(field)) do if item[1]==value then name=item[2] break end end
        self.action.label:SetText(name.."  ▾")
    end
end
local function rowFor(index,field)
    local row=rows[index]
    if not row then
        -- The row itself receives right-clicks. Its child editors and
        -- buttons keep their own mouse handling.
        row=CreateFrame("Button",nil,P.content)
        rows[index]=row
        row:SetHeight(35)
        V.rect(row,"BACKGROUND",nil,nil,nil,nil,0.116,0.124,0.134,1)
        row.caption=label(row,"",13,"LEFT",10,0)
        row:RegisterForClicks("RightButtonUp")
        row:SetScript("OnClick",resetField)
        row.clear=row
        row.Refresh=refreshRow
    end
    P.controls[field.key]=row
    if row.field==field then return row end
    row.field=field
    row.caption:SetText(field.label)
    local number,color=field.kind=="number",field.kind=="color"
    if (number or color) and not row.edit then editor(row) end
    if row.edit then
        row.edit:SetShown(number or color)
        if number or color then
            row.edit:SetWidth(number and 66 or 84)
            row.edit:ClearAllPoints()
            row.edit:SetPoint("RIGHT",row,"RIGHT",number and -34 or -45,0)
        end
    end
    if number and not row.minus then
        row.minus=button(row,"−",25,25,stepField)
        row.plus=button(row,"+",25,25,stepField)
        row.minus.dir,row.plus.dir=-1,1
        row.minus:SetPoint("RIGHT",row,"RIGHT",-103,0)
        row.plus:SetPoint("RIGHT",row,"RIGHT",-6,0)
    end
    if row.minus then
        row.minus:SetShown(number)
        row.plus:SetShown(number)
    end
    if not number and not row.action then
        row.action=button(row,"",34,25,rowAction)
        row.action:SetPoint("RIGHT",row,"RIGHT",-6,0)
    end
    if row.action then
        local action=row.action
        local toggle=field.kind=="boolean"
        action:SetShown(not number)
        if toggle and not action.knob then
            action.knob=V.rect(action,"ARTWORK",16,16,0,0,0.96,0.98,0.98,1)
        end
        if action.knob then action.knob:SetShown(toggle) end
        if not number then
            local width=color and 34 or toggle and 40 or 123
            action:SetSize(width,toggle and 20 or 25)
            action.label:SetWidth(width-7)
            action.label:SetText("")
            action.role=toggle and "switch" or nil
            action.selected=false
            paint(action)
            if color and not row.swatch then row.swatch=V.rect(action,"ARTWORK",28,19,0,0) end
        end
        if row.swatch then row.swatch:SetShown(color) end
    end
    return row
end

-- Font and color pages share their bar's tab and preview controls.
local function navigation(width)
    local main=P.tab>2 and P.tab-2 or P.tab
    local start=width>=490 and 104 or 8
    P.title:SetShown(start>8)
    local tabWidth=math.min(98,math.floor((width-start-179)/#P.tabs))
    for i,b in ipairs(P.tabs) do
        b:ClearAllPoints()
        b:SetWidth(tabWidth)
        b:SetPoint("TOPLEFT",P.surface,"TOPLEFT",start+(i-1)*tabWidth,-4)
        selectButton(b,i==main)
    end
    P.appearance.label:SetText(P.tab>2 and "返回常规" or "字体与配色")
    local x=5
    for i=#P.modes,1,-1 do
        local b=P.modes[i]
        local show=(main==1 and i<=3) or (main==2 and i>3)
        b:SetShown(show)
        if show then
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT",P.strip,"TOPRIGHT",-x,-4)
            x=x+b:GetWidth()+2
        end
    end
    P.tip:SetText(width>=520 and "回车确认   ·   Shift 加减 10 倍步长   ·   右键点名称复原" or "回车确认   ·   右键点名称复原")
end
local function layout()
    local width=panel:GetWidth()
    if width<=0 then width=680 end
    -- The parent can report a very narrow width while being resized.
    P.surface:SetScale(math.min(1,width/412))
    width=math.max(412,width)
    P.frameWidth=width
    local contentWidth=math.max(255,math.floor(width)-40)
    local columns=contentWidth>=555 and 2 or 1
    local cell=math.floor((contentWidth-(columns-1))/columns)
    P.content:SetWidth(contentWidth)
    navigation(width)
    if P.activeEdit then P.activeEdit:ClearFocus() end
    for key in pairs(P.controls) do P.controls[key]=nil end
    local y,index=0,0
    local page=ns.pages[P.tab]
    for n,group in ipairs(page) do
        local header=P.sections[n]
        if not header then
            header=CreateFrame("Frame",nil,P.content)
            header.caption=label(header,group.name,14,"LEFT",4,0,true)
            header.note=label(header,group.hint or "",12,"RIGHT",-5,0)
            header.note:SetTextColor(0.62,0.65,0.68)
            P.sections[n]=header
        else
            header.caption:SetText(group.name)
            header.note:SetText(group.hint or "")
        end
        header.note:SetShown(contentWidth>420)
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT",P.content,"TOPLEFT",0,-y)
        header:SetSize(contentWidth,28)
        header:Show()
        y=y+28
        for i,field in ipairs(group) do
            index=index+1
            local row=rowFor(index,field)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT",P.content,"TOPLEFT",((i-1)%columns)*(cell+1),-y-math.floor((i-1)/columns)*36)
            row:SetWidth(cell)
            row.caption:SetWidth(math.max(80,cell-(field.kind=="boolean" and 85 or 144)))
            row:Show()
            row:Refresh()
        end
        y=y+math.ceil(#group/columns)*36+3
    end
    for i=index+1,#rows do rows[i]:Hide() end
    for i=#page+1,#P.sections do P.sections[i]:Hide() end
    P.content:SetHeight(y+6)
end
local function cancelReset()
    P.confirm=nil
    P.restore.label:SetText("重置本页")
end
local function showTab(i)
    if P.activeEdit then P.activeEdit:ClearFocus() end
    invalidateMenus()
    cancelReset()
    P.tab=i
    P.scroll:SetVerticalScroll(0)
    layout()
    mode(ns.pages[i].sample)
end
local function resetTab()
    if not P.confirm or GetTime()>P.confirm then
        P.confirm=GetTime()+4
        P.restore.label:SetText("再次确认")
        return
    end
    local t={}
    for _,group in ipairs(ns.pages[P.tab]) do
        for _,field in ipairs(group) do t[field.key]=ns.defaults[field.key] end
    end
    cancelReset()
    ns.Restore(t)
    ns.ApplySettings()
    flash("已恢复本页默认值")
end
local function dismiss()
    if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel)
    elseif SettingsPanel then SettingsPanel:Hide() end
end
local function world(action)
    if not ns.db.cast and not ns.db.flight then flash("请先启用施法条或驭空术条") return end
    if ns.preview then command("lock") end
    dismiss()
    command(action)
    P.back:Show()
end
local function build()
    local surface=CreateFrame("Frame",nil,panel)
    surface:SetAllPoints(panel)
    P.surface=surface
    V.rect(surface,"BACKGROUND",nil,nil,nil,nil,0.078,0.085,0.094,0.99)
    P.title=label(surface,"Sky|cff0cd29fCast|r",18,"TOPLEFT",13,-11)
    for i=1,2 do
        local index=i
        P.tabs[i]=button(surface,ns.pages[i].name,80,34,function() showTab(index) end,"tab")
    end
    P.drag=button(surface,"拖动定位",79,26,function() world("unlock") end,"primary")
    P.drag:SetPoint("TOPRIGHT",surface,"TOPRIGHT",-9,-8)
    P.world=button(surface,"屏幕预览",79,26,function() world("test") end)
    P.world:SetPoint("RIGHT",P.drag,"LEFT",-5,0)
    P.restore=button(surface,"重置本页",76,25,resetTab)
    P.restore:SetPoint("BOTTOMRIGHT",surface,"BOTTOMRIGHT",-9,7)
    P.undo=button(surface,"撤销本次",76,25,function()
        cancelReset()
        ns.Restore(P.snapshot)
        ns.ApplySettings()
        flash("已恢复打开设置时的状态")
    end)
    P.undo:SetPoint("RIGHT",P.restore,"LEFT",-5,0)
    local strip=CreateFrame("Frame",nil,surface)
    P.strip=strip
    strip:SetPoint("TOPLEFT",surface,"TOPLEFT",9,-43)
    strip:SetPoint("TOPRIGHT",surface,"TOPRIGHT",-9,-43)
    strip:SetHeight(132)
    V.rect(strip,"BACKGROUND",nil,nil,nil,nil,0.048,0.053,0.061,1)
    P.appearance=button(strip,"字体与配色",95,23,function()
        showTab(P.tab>2 and P.tab-2 or P.tab+2)
    end)
    P.appearance:SetPoint("TOPLEFT",strip,"TOPLEFT",5,-4)
    for i,name in ipairs({"读条","引导","蓄力","低速 110%","高速"}) do
        local index=i
        P.modes[i]=button(strip,name,i==4 and 81 or 50,23,function() mode(index) end,"mode")
    end
    P.stage=CreateFrame("Frame",nil,strip)
    P.stage:SetPoint("TOPLEFT",strip,"TOPLEFT",0,-30)
    P.stage:SetPoint("BOTTOMRIGHT",strip,"BOTTOMRIGHT")
    P.stage:SetClipsChildren(true)
    P.cast=ns.NewCastView(CreateFrame("Frame",nil,P.stage))
    P.flight=ns.NewFlightView(CreateFrame("Frame",nil,P.stage))
    P.disabled=label(P.stage,"",13,"CENTER",0,0)
    local scroll=CreateFrame("ScrollFrame",nil,surface,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",surface,"TOPLEFT",9,-178)
    scroll:SetPoint("BOTTOMRIGHT",surface,"BOTTOMRIGHT",-30,39)
    P.scroll=scroll
    P.content=CreateFrame("Frame",nil,scroll)
    P.content:SetSize(600,400)
    scroll:SetScrollChild(P.content)
    local tip=label(surface,"",12,"BOTTOMLEFT",12,13)
    tip:SetTextColor(0.65,0.68,0.71)
    P.feedback=label(surface,"",12,"BOTTOMLEFT",12,13,true)
    P.tip=tip
    P.back=button(UIParent,"锁定并返回设置",152,32,function()
        P.returning=true
        command("lock")
        ns.OpenSettings()
    end)
    P.back:SetFrameStrata("DIALOG")
    P.back:SetPoint("TOP",UIParent,"TOP",0,-63)
    P.back:Hide()
    panel:HookScript("OnSizeChanged",function()
        if panel:IsVisible() and P.start and not InCombatLockdown() then
            layout()
            preview()
        end
    end)
end
local function tick(_,dt)
    P.elapsed=P.elapsed+dt
    if P.elapsed<0.05 then return end
    P.elapsed=0
    local now=GetTime()
    if P.confirm and now>P.confirm then cancelReset() end
    if P.feedbackUntil and now>P.feedbackUntil then
        P.feedback:SetText("")
        P.feedbackUntil=nil
        P.tip:Show()
    end
    sampleTick(false)
end
local function suspend()
    if not P.surface then return end
    panel:SetScript("OnUpdate",nil)
    P.start=nil
    if P.activeEdit then P.activeEdit:ClearFocus() end
    invalidateMenus()
    P.fonts=nil
    P.cast:Clear()
    P.flight:Clear()
end
local function activate()
    local blocked=InCombatLockdown()
    P.locked:SetShown(blocked and true or false)
    if blocked then
        if P.surface then P.surface:Hide() end
        return
    end
    if not P.surface then build() end
    P.surface:Show()
    if ns.preview then command("lock") end
    if SkyCastOptions then SkyCastOptions:Hide() end
    if not P.returning or not P.snapshot then P.snapshot=ns.Snapshot() end
    P.returning=nil
    P.elapsed=0
    P.feedbackUntil=nil
    P.feedback:SetText("")
    P.tip:Show()
    showTab(P.tab)
    panel:SetScript("OnUpdate",tick)
end
function ns.SettingsChanged(key)
    if P.back and not ns.preview then P.back:Hide() end
    if not panel or not panel:IsVisible() or not P.start or InCombatLockdown() then return end
    if key then
        if P.controls[key] then P.controls[key]:Refresh() end
        if ns.fields[key] and ns.fields[key].kind=="color" and P.renderedSample==P.sample then
            local view=key:sub(1,6)=="flight" and P.flight or P.cast
            view:ApplyColor(key)
            return
        end
    else
        invalidateMenus()
        for _,row in pairs(P.controls) do row:Refresh() end
    end
    preview()
end
function ns.SettingsCombat(blocked)
    if not panel or not panel:IsVisible() then return end
    if blocked then
        if P.surface and P.start then
            suspend()
            P.returning=true
            P.surface:Hide()
        end
        P.locked:Show()
    else activate() end
end
function ns.OpenSettings()
    if not category or not Settings.OpenToCategory then return false end
    if panel:IsVisible() then dismiss()
    else Settings.OpenToCategory(category:GetID()) end
    return true
end
function ns.RegisterSettings(runCommand)
    if category or not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    command=runCommand
    panel=CreateFrame("Frame",nil,UIParent)
    panel.name=addon
    panel:Hide()
    P.locked=label(panel,"战斗结束后可以调整 SkyCast 设置",16,"CENTER",0,0,true)
    P.locked:Hide()
    panel:SetScript("OnShow",activate)
    panel:SetScript("OnHide",function()
        P.returning=nil
        suspend()
    end)
    category=Settings.RegisterCanvasLayoutCategory(panel,addon)
    Settings.RegisterAddOnCategory(category)
end
