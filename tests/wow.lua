-- Offline WoW fixtures, Lua 5.1+. This harness never runs inside the addon.
local sim = { frames = {}, objects = {}, time = 100, pending = {}, logs = {}, charges = {},
    auras = {}, cooldowns = {}, privateSpells = {}, privateAuras = {} }
local unpack = unpack or table.unpack
local function blocked() error("arithmetic or string operation on a restricted test value", 2) end
local restricted = { __add = blocked, __sub = blocked, __div = blocked, __mul = blocked,
    __mod = blocked, __pow = blocked, __unm = blocked, __lt = blocked, __le = blocked,
    __concat = blocked, __tostring = blocked }
function sim.secret(value) return setmetatable({ raw = value }, restricted) end
function issecretvalue(value) return getmetatable(value) == restricted end
function canaccesstable(t) return not rawget(t, "_locked") end
local function raw(value) if issecretvalue(value) then return value.raw end return value end
function GetTime() return sim.time end
GetTimePreciseSec = GetTime
function GetLocale() return "zhCN" end
function InCombatLockdown() return sim.combat or false end
function GetCursorPosition() return sim.mx or 960, sim.my or 540 end
function GetNetStats() return 0, 0, 40, 55 end
function GetScreenWidth() return 1920 end
function GetScreenHeight() return 1080 end
function GetFramerate() return 60 end
function UnitClass() return "牧师", "PRIEST", 5 end
function CreateColor(r, g, b, a)
    return { r = r, g = g, b = b, a = a, GetRGBA = function() return r, g, b, a end }
end
C_Texture = { GetAtlasInfo = function(name)
    if not sim.noAtlas then return { width = 64, height = 64 } end
end }
function UnitIsDeadOrGhost() return false end
function UnitAffectingCombat() return InCombatLockdown() end
function UnitInVehicle() return false end
function IsMounted() return sim.mounted or false end
function IsFlying() return sim.air or false end
function GetUnitSpeed() return sim.speed or 0, 7, 7, 7 end
function GetGlidingInfo() return sim.air or false, sim.canFly or false, sim.speed or 0 end
C_PlayerInfo = { GetGlidingInfo = GetGlidingInfo }
C_Timer = {}
function C_Timer.After(t, fn) sim.pending[#sim.pending + 1] = { at = GetTime() + t, fn = fn } end
function C_Timer.NewTimer(t, fn)
    C_Timer.After(t, fn)
    local job = sim.pending[#sim.pending]
    function job:Cancel() self.cancelled = true end
    return job
end
function C_Timer.NewTicker(t, fn)
    local job = C_Timer.NewTimer(t, fn)
    job.period = t
    return job
end
function sim.timer(start, seconds, private)
    local function v(n) if private then return sim.secret(n) end return n end
    local function elapsed() return math.min(seconds, math.max(0, GetTime() - start)) end
    return {
        SetTimeFromStart = function(self, at, duration) start, seconds = at, duration end,
        SetTimeFromEnd = function(self, at, duration) start, seconds = at - duration, duration end,
        GetElapsedDuration = function() return v(elapsed()) end,
        GetRemainingDuration = function() return v(seconds - elapsed()) end,
        GetTotalDuration = function() return v(seconds) end,
        GetStartTime = function() return v(start) end,
        GetEndTime = function() return v(start + seconds) end,
        GetElapsedPercent = function() return v(elapsed() / seconds) end,
        GetRemainingPercent = function() return v(1 - elapsed() / seconds) end,
        IsZero = function() return v(seconds == 0) end,
    }
end
C_DurationUtil = { CreateDuration = function() return sim.timer(0, 1) end }
function UnitEmpoweredStagePercentages(unit, includeHold)
    if includeHold then return { 0.2, 0.2, 0.2, 0.2, 0.2 } end
    return { 0.25, 0.25, 0.25, 0.25 }
end
function UnitCastingInfo(unit)
    local c = sim.cast
    if unit == "player" and c and c.kind == "cast" then
        return c.name, c.name, c.icon, c.startMS, c.endMS, c.trade or false, c.guid, c.locked, c.id, c.barID
    end
end
function UnitChannelInfo(unit)
    local c = sim.cast
    if unit == "player" and c and c.kind ~= "cast" then
        return c.name, c.name, c.icon, c.startMS, c.endMS, false, c.locked, c.id, c.kind == "empower", c.stages, c.barID
    end
end
function UnitCastingDuration() return sim.cast and sim.cast.duration end
UnitChannelDuration = UnitCastingDuration
UnitEmpoweredChannelDuration = UnitCastingDuration
function GetUnitEmpowerHoldAtMaxTime() return 500 end
function GetUnitEmpowerStageDuration(unit, stage) return 500 end
C_Spell = {}
function C_Spell.GetSpellCooldown(id)
    if id == 61304 and sim.gcd then return sim.gcd end
    if sim.cooldowns[id] then return sim.cooldowns[id] end
    return { startTime = 0, duration = 0, isEnabled = true, isActive = false, isOnGCD = false }
end
function C_Spell.GetSpellCooldownDuration(id) if id == 61304 and sim.gcd then return sim.gcd.timer end end
function C_Spell.GetSpellCharges(id) return sim.charges[id] end
function C_Spell.GetSpellChargeDuration(id) return sim.charges[id] and sim.charges[id].timer end
function C_Spell.GetSpellTexture(id) return 10000 + id end
function C_Spell.GetSpellName(id) return "Spell " .. id end
function C_Spell.GetSpellInfo(id) return { name = C_Spell.GetSpellName(id), iconID = C_Spell.GetSpellTexture(id), spellID = id } end
function C_Spell.IsSpellUsable() return true end
function IsPlayerSpell() return true end
function IsSpellKnown() return true end
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return sim.auras[id] end }
C_Secrets = {
    ShouldSpellCooldownBeSecret = function(id) return sim.privateSpells[id] or false end,
    ShouldSpellAuraBeSecret = function(id) return sim.privateAuras[id] or false end,
}
Enum = { StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 },
    PowerType = { Alternate = 10, AlternateMount = 25 } }
function UnitPower() return sim.vigor or 0 end
function UnitPowerMax() return sim.vigorMax or 0 end
function UnitPowerDisplayMod() return 1 end
function GetPowerRegenForPowerType() return 0, 0 end

local methods = {}
local function new(kind, name, parent, isFrame)
    local obj = setmetatable({ kind = kind, name = name, parent = parent, shown = true,
        scripts = {}, events = {}, props = {}, points = {}, children = {}, frame = isFrame }, { __index = methods })
    sim.objects[#sim.objects + 1] = obj
    if isFrame then sim.frames[#sim.frames + 1] = obj end
    if name then assert(not _G[name], "duplicate name " .. name) _G[name] = obj end
    if parent then parent.children[#parent.children + 1] = obj end
    return obj
end
function CreateFrame(kind, name, parent, template)
    local item = new(kind, name, parent, true)
    item.template = template
    return item
end
function methods:CreateTexture(name) return new("Texture", name, self) end
function methods:CreateMaskTexture(name) return new("MaskTexture", name, self) end
function methods:CreateFontString(name) return new("FontString", name, self) end
function methods:CreateAnimationGroup() return new("AnimationGroup", nil, self) end
function methods:CreateAnimation(kind) return new(kind, nil, self) end
function methods:Play() self.playing = true end
function methods:Stop() self.playing = false end
function methods:IsPlaying() return self.playing or false end
function methods:GetTexCoord()
    if self.props.TexCoord then return unpack(self.props.TexCoord) end
    return 0, 0, 0, 1, 1, 0, 1, 1
end
function methods:ClearTransform() self.props.Transform = nil end
function methods:GetObjectType() return self.kind end
function methods:GetName() return self.name end
function methods:GetParent() return self.parent end
function methods:SetParent(parent)
    if self.parent == parent then return end
    if self.parent then
        local list = self.parent.children
        for i,child in ipairs(list) do
            if child == self then table.remove(list, i) break end
        end
    end
    self.parent = parent
    if parent then parent.children[#parent.children+1] = self end
end
-- Only the table-method form used for the frame layout post-hook.
function hooksecurefunc(object, key, callback)
    local original = assert(object[key])
    object[key] = function(...)
        original(...)
        callback(...)
    end
end
function methods:SetScript(key, fn) self.scripts[key] = fn end
function methods:GetScript(key) return self.scripts[key] end
function methods:HookScript(key, fn)
    local prior = self.scripts[key]
    self.scripts[key] = function(...) if prior then prior(...) end fn(...) end
end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event, unit) self.events[event] = unit end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:IsEventRegistered(event) return self.events[event] ~= nil end
function methods:Show()
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    if not self.shown then return end
    self.shown = false
    if sim.focus and not sim.focus:IsVisible() then sim.focus:ClearFocus() end
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetShown(show) if raw(show) then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetSize(w, h) self.w, self.h = w, h end
function methods:SetWidth(w) self.w = w end
function methods:SetHeight(h) self.h = h end
function methods:GetWidth() return self.w or 1 end
function methods:GetHeight() return self.h or 1 end
function methods:GetSize() return self:GetWidth(), self:GetHeight() end
function methods:SetPoint(point, other, anchor, x, y)
    if type(other) == "number" then other, anchor, x, y = self.parent, point, other, anchor end
    self.points[#self.points + 1] = { point, other or self.parent, anchor or point, x or 0, y or 0 }
end
function methods:GetPoint(i) return unpack(self.points[i or 1] or {}, 1, 5) end
function methods:GetNumPoints() return #self.points end
function methods:ClearAllPoints() self.points = {} self.cx, self.cy = nil, nil end
function methods:GetCenter()
    if self.cx then return self.cx, self.cy end
    local _, anchor, _, x, y = self:GetPoint()
    local ax, ay = 960, 540
    if anchor and anchor ~= self then ax, ay = anchor:GetCenter() end
    return ax + (x or 0), ay + (y or 0)
end
function methods:StartMoving() self.moving = true end
function methods:StopMovingOrSizing() self.moving = false end
function methods:GetEffectiveScale() return self:GetScale() * (self.parent and self.parent:GetEffectiveScale() or 1) end
function methods:GetScale() return self.props.Scale and self.props.Scale[1] or 1 end
function methods:GetFrameLevel() return self.props.FrameLevel and self.props.FrameLevel[1] or 1 end
function methods:GetAlpha() return self.props.Alpha and self.props.Alpha[1] or 1 end
function methods:SetAlphaFromBoolean(b, yes, no) self:SetAlpha(raw(b) and yes or no) end
function methods:GetText() return self.props.Text and self.props.Text[1] end
function methods:GetFont() return "mock.ttf", 14, "" end
function methods:GetStringWidth() return #(self:GetText() or "") * 7 end
function methods:SetFormattedText(pattern, ...)
    local t = { ... }
    for i = 1, select("#", ...) do t[i] = raw(t[i]) end
    self:SetText(string.format(pattern, unpack(t)))
end
function methods:SetStatusBarTexture(path)
    if type(path) == "table" then self.fill = path
    else
        self.fill = self.fill or self:CreateTexture()
        self.fill:SetTexture(path)
    end
end
function methods:GetStatusBarTexture() return self.fill end
function methods:GetValue() return self.props.Value and self.props.Value[1] or 0 end
function methods:SetTimerDuration(timer, interpolation, direction)
    assert(self.kind == "StatusBar" and timer, "invalid SetTimerDuration")
    self.props.Timer = { timer, interpolation, direction }
end
for key in ([[
    Scale Alpha FrameLevel FrameStrata Movable ClampedToScreen UserPlaced MouseClickEnabled
    MouseMotionEnabled MouseEnabled HitRectInsets AllPoints ClipsChildren DrawLayer BlendMode
    Texture Atlas TexCoord ColorTexture VertexColor Desaturated Desaturation Rotation SnapToPixelGrid
    TexelSnappingBias Font FontObject Text TextColor ShadowColor ShadowOffset JustifyH JustifyV
    WordWrap NonSpaceWrap MaxLines Value MinMaxValues Orientation StatusBarColor ReverseFill
    Cooldown CooldownFromDurationObject SwipeColor SwipeTexture DrawEdge DrawSwipe DrawBling
    HideCountdownNumbers Reverse EdgeTexture UseCircularEdge Backdrop BackdropColor BackdropBorderColor
    KeepModelOnHide Model Position Facing ModelAlpha Gradient Looping Offset Duration StartDelay
    EndDelay Smoothing FromAlpha ToAlpha Order Origin Degrees ScaleFrom ScaleTo
    ChildKey FlipBookRows FlipBookColumns FlipBookFrames FlipBookFrameWidth FlipBookFrameHeight
    AutoFocus MaxLetters TextInsets ClampRectInsets
]]):gmatch("%S+") do
    local slot = key
    methods["Set" .. key] = function(self, ...) self.props[slot] = { ... } return true end
end
function methods:SetModel(id)
    assert(self.kind == "PlayerModel")
    self.props.Model = { id }
    return not sim.noModels
end
function methods:EnableMouse(b) self.mouse = b end
function methods:IsMouseEnabled() return self.mouse or false end
function methods:RegisterForDrag(...) self.drag = { ... } end
function methods:RegisterForClicks(...) self.clicks = { ... } end
function methods:EnableMouseWheel(b) self.mouseWheel = b end
function methods:SetScrollChild(child) self.scrollChild = child end
function methods:GetScrollChild() return self.scrollChild end
function methods:SetVerticalScroll(offset) self.verticalScroll = math.max(0, offset) end
function methods:GetVerticalScroll() return self.verticalScroll or 0 end
function methods:GetVerticalScrollRange()
    return self.scrollChild and math.max(0, self.scrollChild:GetHeight() - self:GetHeight()) or 0
end
function methods:HighlightText(...) self.highlight = { ... } end
function methods:HasFocus() return sim.focus == self end
function methods:ClearFocus()
    if not self:HasFocus() then return end
    sim.focus = nil
    if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function methods:SetFocus()
    if self:HasFocus() then return end
    if sim.focus then sim.focus:ClearFocus() end
    sim.focus = self
    if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
end
function methods:Clear() self.props.Cooldown = nil self.props.CooldownFromDurationObject = nil end
function methods:AddMaskTexture(mask) self.mask = mask end
function methods:RemoveMaskTexture() self.mask = nil end
function methods:AddMessage(message) sim.logs[#sim.logs + 1] = message end
UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1920, 1080)
PlayerCastingBarFrame = CreateFrame("Frame", "PlayerCastingBarFrame", UIParent)
DEFAULT_CHAT_FRAME = CreateFrame("Frame", "DEFAULT_CHAT_FRAME", UIParent)
STANDARD_TEXT_FONT = "mock.ttf"
GameFontNormal = UIParent:CreateFontString()
GameFontHighlight = GameFontNormal
NumberFontNormal = GameFontNormal
SlashCmdList = {}
UISpecialFrames = {}

-- Opt in before loading the addon. Default runs retain the standalone panel.
function sim.installSettings()
    if sim.categories then return end
    sim.categories = {}
    Settings = {}
    SettingsPanel = CreateFrame("Frame", nil, UIParent)
    SettingsPanel:SetSize(850, 640)
    SettingsPanel:Hide()
    SettingsPanel:SetScript("OnHide", function()
        local active = sim.activeCategory
        sim.activeCategory = nil
        if active then active.frame:Hide() end
    end)
    function HideUIPanel(frame) frame:Hide() end
    local nextID = 0
    function Settings.RegisterCanvasLayoutCategory(frame, name)
        nextID = nextID + 1
        local category = {frame = frame, name = name, ID = nextID}
        function category:GetID() return self.ID end
        function category:GetName() return self.name end
        frame:Hide()
        if not frame.w then frame:SetWidth(SettingsPanel:GetWidth()) end
        if not frame.h then frame:SetHeight(SettingsPanel:GetHeight()) end
        return category
    end
    function Settings.RegisterAddOnCategory(category)
        assert(not sim.categories[category.ID], "duplicate settings category")
        sim.category = category
        sim.categories[category.ID] = category
    end
    function Settings.OpenToCategory(id)
        local category = assert(sim.categories[id], "unknown settings category")
        if sim.activeCategory and sim.activeCategory ~= category then sim.activeCategory.frame:Hide() end
        sim.openedID, sim.activeCategory = id, category
        SettingsPanel:Show()
        category.frame:Show()
    end

    ColorPickerFrame = CreateFrame("Frame", nil, UIParent)
    ColorPickerFrame:Hide()
    function ColorPickerFrame:SetupColorPickerAndShow(info)
        self.info = info
        self.r, self.g, self.b = info.r, info.g, info.b
        self.previous = info.previousValues or {r = info.r, g = info.g, b = info.b}
        self:Show()
    end
    function ColorPickerFrame:GetColorRGB() return self.r, self.g, self.b end
    function sim.pickColor(r, g, b)
        local picker = ColorPickerFrame
        assert(picker:IsShown(), "color picker closed")
        picker.r, picker.g, picker.b = r, g, b
        if picker.info.swatchFunc then picker.info.swatchFunc() end
    end
    function sim.cancelColor()
        local picker = ColorPickerFrame
        assert(picker:IsShown(), "color picker closed")
        picker.r, picker.g, picker.b = picker.info.r, picker.info.g, picker.info.b
        if picker.info.cancelFunc then picker.info.cancelFunc(picker.previous) end
        picker:Hide()
    end

    MenuUtil = {}
    function MenuUtil.CreateContextMenu(owner, generator)
        local root = {owner = owner, items = {}}
        function root:SetScrollMode(height) self.scrollHeight = height end
        function root:CreateRadio(text, isSelected, setSelected, data)
            local item = {text = text, isSelected = isSelected, setSelected = setSelected, data = data}
            function item:Select() return self.setSelected(self.data) end
            self.items[#self.items + 1] = item
            return item
        end
        sim.menu = root
        generator(owner, root)
        return root
    end
end

function sim.fire(event, ...)
    for i = 1, #sim.frames do
        local frame = sim.frames[i]
        local filter = frame.events[event]
        if (filter == true or (filter and filter == select(1, ...))) and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end
function sim.tick(seconds)
    local n = math.max(1, math.ceil(60 * seconds))
    local dt = seconds / n
    for step = 1, n do
        sim.time = sim.time + dt
        for j = #sim.pending, 1, -1 do
            local t = sim.pending[j]
            if t.cancelled then table.remove(sim.pending, j)
            elseif t.at <= sim.time then
                if t.period then t.at = t.at + t.period else table.remove(sim.pending, j) end
                t.fn(t)
            end
        end
        for i = 1, #sim.frames do
            local frame = sim.frames[i]
            local cd = frame.props.CooldownFromDurationObject
            if cd and raw(cd[1]:GetRemainingDuration()) <= 0 then
                frame.props.CooldownFromDurationObject = nil
                if frame.scripts.OnCooldownDone then frame.scripts.OnCooldownDone(frame) end
            end
            if frame.scripts.OnUpdate and frame:IsVisible() then frame.scripts.OnUpdate(frame, dt) end
        end
    end
end
return sim
