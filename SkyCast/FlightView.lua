local _, ns = ...
local V = ns.V
local speedAtlas = "!CalloutGlow-NineSlice-EdgeLeft"
local windAtlas = "ui-frame-genericplayerchoice-portrait-qualityepic-01"
local gemAtlas = "jailerstower-score-gem-tooltipicon"
local clamp = V.clamp
local ease = Enum.StatusBarInterpolation.ExponentialEaseOut
local now = Enum.StatusBarInterpolation.Immediate

local function background(root)
    local f = V.frame(root, 1)
    local banner = V.atlas(f, "BACKGROUND", "Garr_UpgradeBanner", 440, 59)
    if banner then
        banner:SetDesaturated(true)
        banner:SetVertexColor(0, 0.88, 1)
        banner:SetBlendMode("ADD")
    end
    local ground = V.frame(root, 2)
    local flame = V.atlas(ground, "BACKGROUND", "ui-flame-highlight-bottom", 240, 120, -1, -30)
    if flame then flame:SetBlendMode("ADD") flame:SetAlpha(0.5) end
    V.atlas(ground, "ARTWORK", "plunderstorm-decalbottom", 85, 30, -1, -45)
    local gold = V.frame(root, 6)
    V.atlas(gold, "ARTWORK", "_128-GoldRedButton-Center", 247, 43, 0, 0, true)
    for side = -1, 1, 2 do
        V.atlas(gold, "ARTWORK", "128-GoldRedButton-Left", 45, 43, side * 146, 0, side > 0)
    end
    return f, ground
end

local function metal(root)
    local f = V.frame(root, 5, 264, 22, 0, -22)
    V.outline(f, 2, 1, 0.37, 0.31, 0.24)
    for _, side in ipairs({"Top", "Bottom"}) do
        local y = side == "Top" and 10 or -10
        V.atlas(f, "BORDER", "_GenericMetal2-NineSlice-Edge"..side, 241, 20, 0, y)
        V.atlas(f, "ARTWORK", "GenericMetal2-NineSlice-Corner"..side.."Left", 17, 20, -129, y)
        V.atlas(f, "ARTWORK", "GenericMetal2-NineSlice-Corner"..side.."Right", 17, 20, 129, y)
    end
end

local function crest(root)
    local f = V.frame(root, 20)
    local a = V.atlas(f, "OVERLAY", "Dragonflight-GoldDetailTop", 90, 29, 0, 13)
    local b = V.atlas(f, "OVERLAY", "Dragonflight-GoldDetailBottom", 60, 16, 0, -14)
    if a then a:SetVertexColor(1, 1, 0.745) end
    if b then b:SetVertexColor(1, 1, 0.745) end
    local glow = V.frame(root, 19)
    local sparks = {}
    for side = -1, 1, 2 do
        V.atlas(glow, "ARTWORK", "spellbook-item-iconframe", 54, 49, side * 150, -4, side > 0)
        sparks[#sparks+1] = V.scene(glow, 2, 1630153, 1, 250, 250, side * 160, 10)
        V.loop(glow, 1, "groupfinder-eye-flipbook-foundfx", 62, 62, side * 155, 20, 5, 15, 75, 75/18)
    end
    V.loop(glow, 1, "UI-HUD-ExperienceBar-Flare-Rested-2x-Flipbook", 5, 32, 157, 1, 7, 4, 28, 0.7)
    return glow, sparks
end

local function vigorBand(root)
    local slots = {}
    local f = V.frame(root, 3, 264, 28, 0, -22)
    V.rect(f, "BACKGROUND", nil, nil, nil, nil, 0, 0, 0, 0.94)
    for i = 1, 6 do
        local b = V.bar(f, 1, 42, 26, (i - 3.5) * 44, 0)
        b.fill:SetGradient("VERTICAL", CreateColor(0, 1, 1, 1), CreateColor(0, 0.5, 1, 1))
        b.spark = V.spark(b, b, 9, 22, "!editmode-actionbar-highlight-nineslice-edgeleft")
        b.spark:Tint(0.65, 1, 1)
        b.mist = V.scene(b, 0, 328500, 0.6)
        slots[i] = b
    end
    metal(root)
    return slots
end

local function windBand(root)
    local slots = {}
    for i = 1, 3 do
        local f = V.frame(root, 21, 16, 16, (i-2) * 44, -36)
        local base = V.atlas(f, "BACKGROUND", windAtlas, 16, 16)
        if base then base:SetDesaturated(true) base:SetVertexColor(0.23, 0.16, 0.31) end
        local clip = V.frame(f, 1, 16, 16)
        clip:SetClipsChildren(true)
        clip:ClearAllPoints()
        clip:SetPoint("LEFT", f, "LEFT", 0, 0)
        local orb = V.atlas(clip, "ARTWORK", windAtlas, 16, 16)
        if not orb then
            orb = V.rect(clip, "ARTWORK", 14, 14, 0, 0, 0.81, 0.13, 1)
            orb:SetTexture("Interface\\COMMON\\Indicator-Purple")
        end
        orb:ClearAllPoints()
        orb:SetPoint("CENTER", f, "CENTER", 0, 0)
        V.atlas(V.frame(f, 2), "OVERLAY", "Relic-Rankframe", 23, 23)
        f.clip = clip
        slots[i] = f
    end
    return slots
end

local function charges(self, s)
    local cap = math.min(6, s.vigorMax)
    for i, bar in ipairs(self.vigor) do
        bar:SetShown(i <= cap)
        if i <= cap then
            if self.cap ~= cap then
                local width = 264 / cap
                bar:ClearAllPoints()
                bar:SetSize(width - 2, 26)
                bar:SetPoint("CENTER", bar:GetParent(), "CENTER", (i - (cap+1)/2) * width, 0)
            end
            local p = s.vigorKnown and clamp(s.vigor + s.vigorProgress - i + 1) or 0
            bar:SetValue(p)
            bar.fill:SetVertexColor(1, s.fast and 1 or 0.70, s.fast and 1 or 0.82, p < 1 and 0.75 or 1)
            bar.spark:SetShown(p > 0 and p < 1)
            local mist = s.fast and s.vigorKnown and ns.db.models and ns.db.flow > 0
            if bar.mistActive ~= mist or bar.strength ~= ns.db.flow then
                bar.mist:Enable(mist, ns.db.flow)
                bar.mistActive, bar.strength = mist, ns.db.flow
            end
        end
    end
    self.cap = cap
    self.unknown:SetShown(not s.vigorKnown)
    for i, slot in ipairs(self.wind) do
        slot:SetShown(s.windKnown and i <= s.windMax)
        local p = clamp(s.wind + s.windProgress - i + 1)
        slot.clip:SetShown(p > 0)
        if p > 0 then slot.clip:SetWidth(16 * p) end
    end
end

local function timers(self, s)
    for i, gem in ipairs(self.gems) do
        gem:SetShown(s.rushKnown and i <= s.rush)
    end
    local ready = s.rushKnown and s.rush >= s.rushMax
    self.rushGlow:SetShown(ready and not s.whirlLeft)
    self.arrow:SetShown(ready or s.whirlLeft ~= nil)
    if s.whirlLeft then
        self.arrow.icon:SetVertexColor(1, 0.27, 0.13, 1)
        self.arrow.label:SetFormattedText("%d", math.ceil(s.whirlLeft))
    else
        self.arrow.icon:SetVertexColor(0.35, 1, 1, 1)
        self.arrow.label:SetText("")
    end
    self.lock:SetShown(s.lockLeft ~= nil)
    if s.lockLeft then
        self.lock.fill:SetHeight(math.max(0.1, 45 * clamp(s.lockLeft / s.lockTotal)))
        self.lock.label:SetFormattedText("%d", math.ceil(s.lockLeft))
        if s.lockActive then self.lock.label:SetTextColor(1, 0.88, 0.42)
        else self.lock.label:SetTextColor(0.9, 0.93, 1) end
    end
    self.ascent:SetShown(s.ascentLeft ~= nil)
    if s.ascentLeft then self.ascent:SetValue(clamp(s.ascentLeft / s.ascentTotal)) end
end

local Flight = {}
function Flight:Clear()
    self.root:Hide()
    self.lastFast, self.value = nil, nil
end

function Flight:Flight(s)
    if not ns.db.flight or not s.visible then
        if self.root:IsShown() then self:Clear() end
        return
    end
    local p = clamp((s.speed - s.minSpeed) / (s.maxSpeed - s.minSpeed))
    self.speed:SetValue(p, (self.value and p > 0 and ease) or now)
    self.value = p
    self.spark:SetShown(p > 0)
    if s.speed >= 100/7 then self.label:SetFormattedText("%.0f%%", s.speed)
    else self.label:SetText("") end
    local fast = s.fast and p > 0
    self.flow:Enable(fast)
    if self.lastFast ~= fast or self.models ~= ns.db.models then
        self.lastFast, self.models = fast, ns.db.models
        self.accents:SetShown(fast)
        self.aura:SetShown(fast)
        for _, scene in ipairs(self.sparks) do scene:Enable(fast) end
        if fast then self.label:SetTextColor(0, 1, 1)
        else self.label:SetTextColor(1, 1, 1) end
    end
    self.ground:SetShown(s.ground)
    charges(self, s)
    timers(self, s)
    self.root:Show()
end

function ns.NewFlightView(root)
    root:Hide()
    local self = setmetatable({root = root, gems = {}}, {__index = Flight})
    self.aura, self.ground = background(root)
    self.vigor = vigorBand(root)
    self.wind = windBand(root)
    local speed = V.bar(root, 7, 320, 27, 0, 0, 1)
    self.speed = speed
    speed.fill:SetGradient("HORIZONTAL", CreateColor(0.50, 0, 1, 1), CreateColor(0, 1, 1, 1))
    self.flow = V.flow(speed, 320, 27)
    local fg = V.frame(root, 16, 320, 27)
    V.outline(fg, 1, 1, 0.04, 0.025, 0.005)
    V.outline(fg, 2, 1, 0.67, 0.46, 0.19)
    self.spark = V.spark(fg, speed, 20, 27, speedAtlas)
    self.spark:Tint(1, 0.96, 0.6)
    self.label = V.text(V.frame(root, 22), 11, "RIGHT", -20, 1)
    self.unknown = V.text(fg, 10, "CENTER", 0, -24)
    self.unknown:SetText("—")
    self.accents, self.sparks = crest(root)
    self.ascent = V.bar(root, 18, 258, 3, 0, -40, 0.87)
    self.ascent.fill:SetGradient("HORIZONTAL", CreateColor(0.5, 1, 0, 1), CreateColor(1, 1, 0, 1))
    local indicators = V.frame(root, 24)
    for i, x in ipairs({-132, -104, -75, -44, -15, 15, 44, 75, 104, 132}) do
        local gem = V.atlas(indicators, "ARTWORK", gemAtlas, 12, 16, x, -16)
        if not gem then
            gem = V.rect(indicators, "ARTWORK", 7, 7, x, -16, 0.22, 0.75, 1)
            gem:SetRotation(math.pi/4)
        end
        self.gems[i] = gem
    end
    local arrow = V.frame(indicators, 1, 15, 20, 0, 32)
    self.rushGlow = V.frame(indicators, 1)
    V.loop(self.rushGlow, 1, "Ping_Marker_FlipBook_NonThreat", 65, 90, 0, 20, 4, 6, 21, 21/25, true)
    arrow.icon = V.atlas(arrow, "ARTWORK", "Azerite-PointingArrow", 15, 20)
        or V.rect(arrow, "ARTWORK", 4, 9)
    arrow.icon:SetDesaturated(true)
    arrow.label = V.text(arrow, 11, "CENTER")
    self.arrow = arrow
    local lock = V.frame(indicators, 1, 50, 50, 0, 74)
    V.atlas(lock, "BACKGROUND", "Garr_BuildingTimerBG", 50, 50)
    lock.fill = V.frame(lock, 1, 45, 45)
    lock.fill:ClearAllPoints()
    lock.fill:SetPoint("BOTTOM", lock, "BOTTOM", 0, 2.5)
    lock.fill:SetClipsChildren(true)
    local dial = V.atlas(lock.fill, "ARTWORK", "Garr_FollowerPortrait_TimerFill", 45, 45)
    if dial then
        dial:ClearAllPoints()
        dial:SetPoint("CENTER", lock, "CENTER")
    end
    lock.label = V.text(V.frame(lock, 2), 14, "CENTER")
    self.lock = lock
    return self
end
