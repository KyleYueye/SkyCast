local _, ns = ...
local V = ns.V
local speedAtlas = "!CalloutGlow-NineSlice-EdgeLeft"
local clamp = V.clamp
local ease = Enum.StatusBarInterpolation.ExponentialEaseOut
local now = Enum.StatusBarInterpolation.Immediate

-- Anchor decorations to the relevant edge once. Only the spans between
-- fixed-size end pieces need to be calculated again when the bar changes.
local function pin(obj, edge, x, y)
    if not obj then return end -- optional atlas
    obj:ClearAllPoints()
    obj:SetPoint("CENTER", obj:GetParent(), edge, x, y)
end

local function background(self)
    local root = self.root
    local f = V.frame(root, 1)
    local banner = V.atlas(f, "BACKGROUND", "Garr_UpgradeBanner", 440, 59)
    if banner then
        banner:SetDesaturated(true)
        banner:SetVertexColor(0, 0.88, 1)
        banner:SetBlendMode("ADD")
    end
    local gold = V.frame(root, 6)
    self.goldCenter = V.atlas(gold, "ARTWORK", "_128-GoldRedButton-Center", 247, 43, 0, 0, true)
    self.goldEnds = {}
    for side = -1, 1, 2 do
        local cap = V.atlas(gold, "ARTWORK", "128-GoldRedButton-Left", 45, 43, 0, 0, side > 0)
        pin(cap, side < 0 and "LEFT" or "RIGHT", -14 * side, 0)
        self.goldEnds[#self.goldEnds+1] = cap
    end
    self.gold, self.aura, self.banner = gold, f, banner
end

local function metal(self)
    local f = V.frame(self.root, 5, 264, 22)
    pin(f, "BOTTOM", 0, -8.5)
    self.metal, self.rails = f, {}
    V.outline(f, 2, 1, 0.37, 0.31, 0.24)
    for _, side in ipairs({"Top", "Bottom"}) do
        local y = side == "Top" and 10 or -10
        self.rails[#self.rails+1] = V.atlas(f, "BORDER", "_GenericMetal2-NineSlice-Edge"..side, 241, 20, 0, y)
        pin(V.atlas(f, "ARTWORK", "GenericMetal2-NineSlice-Corner"..side.."Left", 17, 20), "LEFT", 3, y)
        pin(V.atlas(f, "ARTWORK", "GenericMetal2-NineSlice-Corner"..side.."Right", 17, 20), "RIGHT", -3, y)
    end
end

local function crest(root)
    local f = V.frame(root, 20)
    local a = V.atlas(f, "OVERLAY", "Dragonflight-GoldDetailTop", 90, 29, 0, 13)
    local b = V.atlas(f, "OVERLAY", "Dragonflight-GoldDetailBottom", 60, 16, 0, -14)
    if a then a:SetVertexColor(1, 1, 0.745) end
    if b then b:SetVertexColor(1, 1, 0.745) end
    pin(a, "TOP", 0, -0.5)
    pin(b, "BOTTOM", 0, -0.5)
    local glow = V.frame(root, 19)
    local sparks = {}
    for side = -1, 1, 2 do
        local point = side < 0 and "TOPLEFT" or "TOPRIGHT"
        local scene = V.scene(glow, 2, 1630153, 1, 250, 250)
        pin(scene, point, 0, -3.5)
        sparks[#sparks+1] = scene
        local tile = V.loop(glow, 1, "groupfinder-eye-flipbook-foundfx", 62, 62, 0, 0, 5, 15, 75, 75/18)
        if tile then pin(tile:GetParent(), point, -5 * side, 6.5) end
    end
    local flare = V.loop(glow, 1, "UI-HUD-ExperienceBar-Flare-Rested-2x-Flipbook", 5, 32, 0, 0, 7, 4, 28, 0.7)
    if flare then pin(flare:GetParent(), "RIGHT", -3, 1) end
    return glow, sparks, f, flare
end

local function vigorBand(self)
    local slots = {}
    local f = V.frame(self.root, 3, 264, 28)
    pin(f, "BOTTOM", 0, -8.5)
    self.vigorBand = f
    self.vigorBg = V.rect(f, "BACKGROUND", nil, nil, nil, nil, 0, 0, 0, 0.94)
    for i = 1, 6 do
        local b = V.bar(f, 1, 42, 26, (i - 3.5) * 44, 0)
        -- The model slot can itself clip to its bar's fill.
        b.mist = V.scene(b, 0, 328500, 0.16)
        b.mist:ClearAllPoints()
        b.mist:SetAllPoints(b.fill)
        b.mist:SetClipsChildren(true)
        slots[i] = b
    end
    -- Only one shared charge can be partially filled at any given time.
    local spark = V.spark(f, slots[1], 9, 22, "!editmode-actionbar-highlight-nineslice-edgeleft")
    spark:SetFrameLevel(f:GetFrameLevel() + 2)
    spark:Tint(0.65, 1, 1)
    spark:Hide()
    self.vigorSpark = spark
    metal(self)
    return slots
end

-- A solid, round center independent of the optional decorative atlas.
-- Anchor it to the full slot, so clipping reveals it without stretching it.
local function disc(parent, slot, size, r, g, b, order)
    local t = parent:CreateTexture(nil, "ARTWORK")
    if order then t:SetDrawLayer("ARTWORK", order) end
    t:SetSize(size, size)
    t:SetPoint("CENTER", slot, "CENTER")
    t:SetColorTexture(r, g, b, 1)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(t)
    -- Keep the round rim and the inner fill on the exact same center,
    -- including fractional UI scales and odd bar widths.
    if slot.vertical then
        t:SetSnapToPixelGrid(false)
        t:SetTexelSnappingBias(0)
        if mask.SetSnapToPixelGrid then mask:SetSnapToPixelGrid(false) end
        if mask.SetTexelSnappingBias then mask:SetTexelSnappingBias(0) end
    end
    t:AddMaskTexture(mask)
    return t
end

local function newDot(parent, level, vertical)
    local f = V.frame(parent, level, 16, 16)
    f.vertical = vertical
    if vertical then
        -- Use concentric, even-sized rings for the top dot.
        disc(f, f, 18, 0.13, 0.075, 0.025, -2)
        disc(f, f, 16, 0.90, 0.68, 0.30, -1)
    elseif not V.atlas(f, "BACKGROUND", "Relic-Rankframe", 23, 23) then
        disc(f, f, 16, 0.82, 0.64, 0.32)
    end
    disc(f, f, 14, 0.11, 0.07, 0.18)
    local clip = V.frame(f, 1, 16, 16)
    clip:SetClipsChildren(true)
    clip:ClearAllPoints()
    local edge = vertical and "BOTTOM" or "LEFT"
    clip:SetPoint(edge, f, edge, 0, 0)
    f.orb = disc(clip, f, 14, 1, 1, 1)
    f.unknown = V.text(f, 10, "CENTER")
    f.unknown:SetText("–")
    f.unknown:SetTextColor(0.82, 0.76, 0.89)
    f.clip = clip
    return f
end

local function fillDot(slot, known, p, ready)
    if slot.lastKnown == known and slot.lastFill == p and slot.lastReady == ready then return end
    if slot.lastKnown ~= known then slot.unknown:SetShown(not known) end
    slot.lastKnown, slot.lastFill, slot.lastReady = known, p, ready
    slot.clip:SetShown(known and p > 0)
    if known and p > 0 then
        if slot.vertical then slot.clip:SetHeight(16 * p)
        else slot.clip:SetWidth(16 * p) end
        slot.clip:SetAlpha(ready and 1 or 0.52)
    end
end

local function layoutVigor(self, cap)
    local width = self.vigorBand:GetWidth() / cap
    for i, bar in ipairs(self.vigor) do
        bar:SetShown(i <= cap)
        if i <= cap then
            bar:SetWidth(width - 2)
            pin(bar, "CENTER", (i - (cap+1)/2) * width, 0)
        end
    end
    self.cap = cap
end

local function charges(self, s)
    local cap = math.min(6, s.vigorMax)
    if self.cap ~= cap then layoutVigor(self, cap) end
    local charging
    for i, bar in ipairs(self.vigor) do
        if i <= cap then
            local p = s.vigorKnown and clamp(s.vigor + s.vigorProgress - i + 1) or 0
            if p > 0 and p < 1 then charging = bar end
            if bar.lastFill ~= p then
                bar:SetValue(p)
                bar.fill:SetAlpha(p < 1 and 0.75 or 1)
                bar.lastFill = p
            end
            local mist = ns.db.flightVigor and s.fast and p > 0 and ns.db.models and ns.db.flow > 0
            if bar.mistActive ~= mist or bar.strength ~= ns.db.flow then
                bar.mist:Enable(mist, ns.db.flow)
                bar.mistActive, bar.strength = mist, ns.db.flow
            end
        end
    end
    if self.charging ~= charging then
        self.charging = charging
        local spark = self.vigorSpark
        if charging then
            spark:ClearAllPoints()
            spark:SetPoint("CENTER", charging.fill, "RIGHT", 0, 0)
        end
        spark:SetShown(charging ~= nil)
    end
    if self.vigorKnown ~= s.vigorKnown then
        self.unknown:SetShown(not s.vigorKnown)
        self.vigorKnown = s.vigorKnown
    end
    for i, slot in ipairs(self.wind) do
        if self.windMax ~= s.windMax then slot:SetShown(i <= s.windMax) end
        local full = s.windKnown and i <= s.wind
        local p = full and 1 or (s.windKnown and i == s.wind + 1 and clamp(s.windProgress) or 0)
        fillDot(slot, s.windKnown, p, full)
    end
    self.windMax = s.windMax
    if ns.db.flightWhirl then
        fillDot(self.whirl, s.whirlKnown, s.whirlProgress, s.whirlProgress == 1)
    end
end

local Flight = {}
Flight.__index = Flight

local function rgb(c)
    return c[1] or c.r, c[2] or c.g, c[3] or c.b, 1
end

-- Both views use the same saved palette. Keep at most one color per stop.
local palette = {}
local function stop(key)
    local value, old = ns.db[key], palette[key]
    if old and old.r == value[1] and old.g == value[2] and old.b == value[3] then return old end
    local color = CreateColor(rgb(value))
    palette[key] = color
    return color
end

local function setSpeedLook(self, fast)
    local db = ns.db
    local glow = fast and db.flightDecor
    self.accents:SetShown(glow)
    self.aura:SetShown(glow)
    for _, scene in ipairs(self.sparks) do scene:Enable(glow) end
    self.label:SetTextColor(rgb(fast and db.flightFastText or db.flightText))
    self.lastFast, self.models = fast, db.models
end

function Flight:ApplyColor(key)
    if not self.speed then return end
    if not key or key=="flightLow" or key=="flightHigh" then
        self.speed.fill:SetGradient("HORIZONTAL", stop("flightLow"), stop("flightHigh"))
    end
    if not key or key=="flightVigorBottom" or key=="flightVigorTop" then
        local base,top=stop("flightVigorBottom"),stop("flightVigorTop")
        for _,bar in ipairs(self.vigor) do bar.fill:SetGradient("VERTICAL",base,top) end
    end
    if not key or key=="flightWindBottom" or key=="flightWindTop" then
        local base,top=stop("flightWindBottom"),stop("flightWindTop")
        for _,slot in ipairs(self.wind) do slot.orb:SetGradient("VERTICAL",base,top) end
    end
    if not key or key=="flightWhirlBottom" or key=="flightWhirlTop" then
        self.whirl.orb:SetGradient("VERTICAL",stop("flightWhirlBottom"),stop("flightWhirlTop"))
    end
    if key=="flightText" or key=="flightFastText" then
        self.label:SetTextColor(rgb(self.lastFast and ns.db.flightFastText or ns.db.flightText))
    end
end

function Flight:ApplyStyle()
    local db = ns.db
    local w, h = db.flightWidth, db.flightHeight
    self.root:SetSize(w, h)
    if self.root.handle then self.root.handle:SetSize(w + 28, h + 72) end
    -- Before the first flight, only the anchor is needed for layout.
    if not self.speed then return end
    self.speed:SetSize(w, h)
    self.flow:Resize(w, h)
    self.spark:Resize(20, h)
    self.border:SetShown(db.flightDecor)
    self:ApplyColor()
    self.speed.bg:SetAlpha(db.flightBgAlpha)
    self.vigorBg:SetAlpha(db.flightBgAlpha)
    self.label:SetShown(db.flightSpeedText)
    V.applyFont(self.label, "flight", db.flightFontSize)
    V.applyFont(self.unknown, "flight", 10)

    -- Keep the round pips and corner artwork at native size.
    -- The whole HUD can still be scaled independently of the bar dimensions.
    self.gold:SetShown(db.flightDecor)
    self.gold:SetAlpha(db.flightBgAlpha)
    self.crest:SetShown(db.flightDecor)
    if self.goldCenter then self.goldCenter:SetSize(w - 73, h + 16) end
    for _, cap in ipairs(self.goldEnds) do cap:SetHeight(h + 16) end
    if self.banner then self.banner:SetSize(w * 440/320, h + 32) end
    if self.flare then
        self.flare:GetParent():SetHeight(h + 5)
        self.flare:SetHeight(h + 5)
    end
    local span = w * 264/320
    self.vigorBand:SetWidth(span)
    self.vigorBand:SetShown(db.flightVigor)
    self.metal:SetWidth(span)
    self.metal:SetShown(db.flightVigor and db.flightDecor)
    for _, rail in ipairs(self.rails) do rail:SetWidth(span - 23) end
    layoutVigor(self, self.cap or 6)
    self.windBand:SetShown(db.flightWind)
    local windY = db.flightVigor and -22.5 or -13
    for i, slot in ipairs(self.wind) do
        pin(slot, "BOTTOM", (i - 2) * span / 6, windY)
        V.applyFont(slot.unknown, "flight", 10)
    end
    self.whirl:SetShown(db.flightWhirl)
    self.whirl:ClearAllPoints()
    self.whirl:SetPoint("CENTER", self.speed, "TOP", 0, db.flightDecor and 11 or 8)
    V.applyFont(self.whirl.unknown, "flight", 10)
    setSpeedLook(self, self.lastFast or false)
end

function Flight:Clear()
    self.root:Hide()
    self.lastFast, self.value, self.displaySpeed = nil, nil, nil
end

function Flight:Flight(s)
    if not ns.db.flight or not s.visible then
        if self.root:IsShown() then self:Clear() end
        return
    end
    if not self.speed then self:Build() end
    local range = s.maxSpeed - s.minSpeed
    local p = range > 0 and clamp((s.speed - s.minSpeed) / range) or 0
    if p ~= self.value then
        self.speed:SetValue(p, (self.value and p > 0 and ease) or now)
        if not self.value or (self.value > 0) ~= (p > 0) then self.spark:SetShown(p > 0) end
        self.value = p
    end
    local shown = s.speed >= 100/7 and math.floor(s.speed + 0.5) or 0
    if self.displaySpeed ~= shown then
        self.displaySpeed = shown
        if shown > 0 then self.label:SetFormattedText("%d%%", shown)
        else self.label:SetText("") end
    end
    local fast = s.fast and p > 0
    self.flow:Enable(fast)
    if self.lastFast ~= fast or self.models ~= ns.db.models then
        setSpeedLook(self, fast)
    end
    charges(self, s)
    if not self.root:IsShown() then self.root:Show() end
end

function Flight:Build()
    if self.speed then return end
    local root = self.root
    background(self)
    self.vigor = vigorBand(self)
    self.windBand = V.frame(root, 20)
    self.wind = {}
    for i = 1, 3 do self.wind[i] = newDot(self.windBand, 1) end
    self.whirl = newDot(root, 23, true)
    local speed = V.bar(root, 7, 320, 27, 0, 0, 1)
    self.speed = speed
    self.flow = V.flow(speed, 320, 27)
    local fg = V.frame(root, 16)
    self.border = fg
    V.outline(fg, 1, 1, 0.04, 0.025, 0.005)
    V.outline(fg, 2, 1, 0.67, 0.46, 0.19)
    self.spark = V.spark(root, speed, 20, 27, speedAtlas)
    self.spark:SetFrameLevel(root:GetFrameLevel() + 17)
    self.spark:Tint(1, 0.96, 0.6)
    self.label = V.text(V.frame(root, 22), 11, "RIGHT", -20, 1)
    self.unknown = V.text(V.frame(self.vigorBand, 13), 10, "CENTER", 0, -2)
    self.unknown:SetText("—")
    self.accents, self.sparks, self.crest, self.flare = crest(root)
    self:ApplyStyle()
end

function ns.NewFlightView(root)
    root:Hide()
    return setmetatable({root = root}, Flight)
end
