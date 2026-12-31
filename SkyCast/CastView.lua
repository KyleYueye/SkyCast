local _, ns = ...
local V = ns.V
local secret = issecretvalue or function() return false end
local direction = Enum.StatusBarTimerDirection
local immediate = Enum.StatusBarInterpolation.Immediate
local edgeAtlas = "!editmode-actionbar-selected-nineslice-edgeright"
local edgeColors = {
    cast = {0.86, 0.72, 1},
    channel = {0.94, 1, 0.56},
    empower = {1, 0.16, 0.06},
}
local iconColors = {
    cast    = {1, 0.50, 0,   1, 0.90, 0.18},
    channel = {0, 0.50, 1,   0, 1, 1},
    empower = {1, 0.37, 0.1, 1, 0.16, 0.06},
}
local effects = {
    channel = {{4507705, 300, 300, -4, 25, -1}, {3595322, 50, 95, 0, -45}},
    cast    = {{2318728, 150, 150}, {586204, 200, 200}, {1658082, 250, 250}},
    empower = {{5142696, 200, 200, 0, 50, -0.7}, {4529357, 330, 330}},
}
-- Rank zero is the wind-up. The last color begins at the start of the hold.
local rankColors
local demoStages = {0.24, 0.19, 0.19, 0.19, 0.19}

-- The cast and GCD can overlap. Each owns a reusable numeric fallback, but
-- duration objects supplied by the game always go straight to the widgets.
local function clock(self, key, obj, start, duration)
    if secret(obj) or obj then return obj end
    if not start or not duration or duration <= 0 then return end
    local timer = self[key]
    if not timer then
        timer = C_DurationUtil.CreateDuration()
        self[key] = timer
    end
    timer:SetTimeFromStart(start, duration)
    return timer
end

local function createProcGlow(parent)
    -- CAST's Proc glow expands the standard 20% padding by 3 on each side.
    -- Start directly in the loop, without the full-icon activation flash.
    local w, h = parent:GetSize()
    local loop = V.loop(parent, 7, "UI-HUD-ActionBar-Proc-Loop-Flipbook",
        w * 1.4 + 6, h * 1.4 + 6, 0, 0, 6, 5, 30, 1)
    if loop then loop:SetBlendMode("BLEND") end
    return loop
end

local function stageLine(texture, bar, offset, width, height)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", bar, "LEFT", offset, 0)
    texture:SetSize(width, height)
    texture:Show()
end

local function setupStages(self, count, demo)
    for i = 1, self.numStops or 0 do
        self.stageMarks[i]:Hide()
        self.stageShadows[i]:Hide()
    end
    self.numStops, self.colorStages = 0, false
    if self.kind ~= "empower" then return end
    local list = demo and demoStages or (UnitEmpoweredStagePercentages and UnitEmpoweredStagePercentages("player", true))
    if secret(list) or type(list) ~= "table" or (canaccesstable and not canaccesstable(list)) then return end
    local n = #list
    if n < 1 or n > 5 then return end
    -- Leave the ordinary timed fill intact when the thresholds are private.
    for i = 1, n do
        local p = list[i]
        if secret(p) or type(p) ~= "number" or p < 0 or p > 1 or p ~= p then return end
    end
    local bar = self.bar
    local w, h = ns.db.castWidth, ns.db.castHeight
    if not self.stageGuide then
        -- Keep the separators above the spark but below the labels.
        self.stageGuide = V.frame(bar, 15)
        self.stageStops, self.stageMarks, self.stageShadows = {}, {}, {}
    end
    if secret(count) or not count or count < 1 then count = 4 end
    local core = h >= 38 and 3 or 2
    local rim = 1
    if GetPhysicalScreenSize then
        local _, screenH = GetPhysicalScreenSize()
        if screenH and screenH > 0 then
            local pixel = 768 / screenH / bar:GetEffectiveScale()
            rim = math.max(1, pixel)
            core = math.max(core, 2 * pixel)
        end
    end
    local x = 0
    for i = 1, math.min(n, count, 4) do
        if list[i] <= 0 then break end
        x = x + list[i]
        if x >= 0.999999 then break end
        self.numStops, self.stageStops[i] = i, x
        local mark, shadow = self.stageMarks[i], self.stageShadows[i]
        if not mark then
            shadow = V.rect(self.stageGuide, "ARTWORK", 1, h, 0, 0, 0, 0, 0, 0.96)
            mark = V.rect(self.stageGuide, "OVERLAY", 1, h, 0, 0, 1, 1, 1, 1)
            self.stageMarks[i], self.stageShadows[i] = mark, shadow
        end
        stageLine(shadow, bar, x*w, core+2*rim, h)
        stageLine(mark, bar, x*w, core, h)
    end
    self.colorStages = ns.db.empowerStages and self.numStops > 0
    if self.colorStages and not rankColors then
        rankColors = {
            CreateColor(0.56, 0.035, 0.055, 1), -- dark red
            CreateColor(0.92, 0.32, 0.02, 1),   -- orange
            CreateColor(1, 0.64, 0.025, 1),     -- gold
            CreateColor(0.68, 0.85, 0.035, 1),  -- lime
            CreateColor(0.40, 1, 0.47, 1),      -- full charge
        }
    end
end

local function updateStageColor(self)
    local color = self.barColors.empower.left
    if self.colorStages then
        local timer, progress = self.timer
        if not secret(timer) and timer.GetElapsedPercent then
            progress = timer:GetElapsedPercent()
            -- An invalid percentage (including NaN) must not pass every
            -- threshold and briefly paint a fresh cast as fully charged.
            if secret(progress) or type(progress) ~= "number" or progress ~= progress
                or progress < 0 or progress > 1 then progress = nil end
        end
        -- Use only public timestamps if the native timer restricts its value.
        if not progress and self.stageStartMS and self.readableLength and self.readableLength > 0 then
            progress = (GetTime()*1000 - self.stageStartMS) / self.readableLength
        end
        if progress then
            local rank = 0
            for i = 1, self.numStops do
                if progress + 1e-7 < self.stageStops[i] then break end
                rank = i
            end
            color = rankColors[rank == self.numStops and 5 or rank + 1]
        end
    end
    if color ~= self.stageColor then
        -- Recolor the native fill only. The flow and black background are independent.
        self.bar.fill:SetGradient("HORIZONTAL", color, color)
        self.stageColor = color
    end
end

local function updateClock(self)
    if self.kind == "empower" then updateStageColor(self) end
    if self.timer and ns.db.showCastTime then
        self.time:SetFormattedText("%.2f / %.2f", self.timer:GetRemainingDuration(), self.timer:GetTotalDuration())
    end
    if self.gcdTimer and ns.db.showGCDTime then
        local left = self.gcdTimer:GetRemainingDuration()
        -- Only deduplicate public tenths. Leave exact rounding ties and
        -- protected numbers to SetFormattedText, with no Lua arithmetic on secrets.
        local tenth
        if not secret(left) then
            local n = left * 10 + 0.5
            local rounded = math.floor(n)
            if n ~= rounded then tenth = rounded end
        end
        if not tenth or tenth ~= self.lastTenth then
            self.lastTenth = tenth
            self.gcdLeft:SetFormattedText("%.1f", left)
        end
    end
end

local function syncClock(self)
    local need = (self.timer and (ns.db.showCastTime or self.colorStages)) or (self.gcdTimer and ns.db.showGCDTime) or false
    if self.ticking ~= need then
        self.ticking = need
        self.root:SetScript("OnUpdate", need and self.clockTick or nil)
    end
end

local function paint(self)
    local kind = self.kind
    if self.painted == kind then return end
    self.painted = kind
    local fill, edge = self.barColors[kind], edgeColors[kind]
    local c = iconColors[kind]
    local glow = ns.db.glow
    -- Reset the previous tint before applying the current gradient.
    self.bar:SetStatusBarColor(1, 1, 1, 1)
    self.bar.fill:SetGradient("HORIZONTAL", fill.left, fill.right)
    self.stageColor = kind == "empower" and fill.left or nil
    self.edge:Tint(edge[1], edge[2], edge[3])
    self.swipeEdge:Tint(c[4], c[5], c[6])
    local cool = kind == "channel"
    -- The swipe palette is fixed and shared by live and preview casts.
    if not c.left then
        c.left = CreateColor(cool and 0 or 1, cool and 0.5 or 1, cool and 1 or 0, 0.10)
        c.right = CreateColor(c[1], cool and 1 or c[2], c[3], 0.38)
    end
    self.swipe.fill:SetGradient("HORIZONTAL", c.left, c.right)
    -- Build the flipbook only when a cast actually needs the icon glow.
    -- A missing atlas is remembered so it cannot allocate a frame per cast.
    if self.proc==nil and ns.db.showIcon and ns.db.proc>0 then
        self.proc = createProcGlow(self.icon:GetParent()) or false
    end
    local proc = self.proc
    if proc then
        proc:SetAlpha(ns.db.proc)
        proc:GetParent():SetShown(ns.db.showIcon and ns.db.proc > 0)
        proc:SetDesaturated(kind ~= "cast")
        if kind == "cast" then proc:SetVertexColor(1, 1, 1)
        elseif cool then proc:SetVertexColor(0, 1, 1)
        else proc:SetVertexColor(1, 0, 0) end
    end
    if ns.db.models and ns.db.showIcon and glow > 0 and not self.scenes[kind] then
        local scenes = {}
        self.scenes[kind] = scenes
        for i, config in ipairs(effects[kind]) do
            scenes[i] = V.scene(self.halo, i, config[1], 1, config[2], config[3],
                config[4], config[5], config[6])
        end
    end
    for k, scenes in pairs(self.scenes) do
        for _, s in ipairs(scenes) do s:Enable(ns.db.showIcon and k == kind and glow > 0, glow) end
    end
    self.flow:Enable(true)
end

local function updateLook(self)
    paint(self)
    -- Only calculate the latency zone when duration and ping are readable.
    local width
    if ns.db.latency and self.readableLength and self.readableLength > 0 then
        local _, _, _, ping = GetNetStats()
        if not secret(ping) and ping and ping > 0 then
            local w = ns.db.castWidth
            width = math.max(1, math.min(w, w * ping / self.readableLength))
        end
    end
    if width then
        if width ~= self.latencyWidth then
            self.latencyWidth = width
            self.latency:SetWidth(width)
        end
        local side = self.kind == "channel" and "LEFT" or "RIGHT"
        if side ~= self.latencySide then
            self.latencySide = side
            self.latency:ClearAllPoints()
            self.latency:SetPoint(side, self.bar, side, 0, 0)
        end
    end
    self.latency:SetShown(width ~= nil)
end

local Cast = {}

local function colorStop(old, rgb)
    if old and old.r == rgb[1] and old.g == rgb[2] and old.b == rgb[3] then return old end
    return CreateColor(rgb[1], rgb[2], rgb[3], 1)
end

local function gradient(fill, a, b)
    fill.left = colorStop(fill.left, a)
    if not b or (a[1] == b[1] and a[2] == b[2] and a[3] == b[3]) then
        fill.right = fill.left
    else
        fill.right = colorStop(fill.right, b)
    end
end

local function styleLabel(label, enabled, size)
    V.applyFont(label, "cast", size)
    label:SetShown(enabled)
end

-- A swatch drag changes only its own paint. No anchors, font files, models
-- or cast clocks need to be rebuilt on the live bar or the canvas preview.
function Cast:ApplyColor(key)
    local db=ns.db
    local kind
    if not key or key=="castLow" or key=="castHigh" then
        gradient(self.barColors.cast, db.castLow, db.castHigh)
        kind="cast"
    end
    if not key or key=="channelLow" or key=="channelHigh" then
        gradient(self.barColors.channel, db.channelLow, db.channelHigh)
        kind="channel"
    end
    if not key or key=="empowerColor" then
        gradient(self.barColors.empower, db.empowerColor)
        if key and self.kind=="empower" then updateStageColor(self) end
    end
    if key and kind and self.painted==kind then
        local fill=self.barColors[kind]
        self.bar.fill:SetGradient("HORIZONTAL",fill.left,fill.right)
    end
    if not key or key=="latencyColor" then
        local c=db.latencyColor
        self.latency:SetColorTexture(c[1],c[2],c[3],db.latencyAlpha)
    end
    if not key or key=="castText" then
        local c=db.castText
        self.name:SetTextColor(c[1],c[2],c[3])
    end
    if not key or key=="castTimeText" then
        local c=db.castTimeText
        self.time:SetTextColor(c[1],c[2],c[3])
        self.gcdTotal:SetTextColor(c[1],c[2],c[3])
        self.gcdLeft:SetTextColor(c[1],c[2],c[3])
    end
    if not key or key=="gcdColor" then
        local c=db.gcdColor
        self.gcd:SetStatusBarColor(c[1],c[2],c[3],1)
    end
end

-- Keep the timer clear of the part of the shield that sits on the bar.
-- Derive the name width from the allocation, never from restricted text.
local function layoutText(self)
    local db = ns.db
    local inset = self.reserveShield and self.shieldInset or 0
    local usable = db.castWidth - 15 - inset
    local clockWidth = db.showSpell and math.min(usable * 0.7, math.ceil(db.castTimerSize * 7)) or usable
    self.time:ClearAllPoints()
    self.time:SetPoint("RIGHT", self.time:GetParent(), "RIGHT", -4 - inset, 0)
    self.time:SetWidth(clockWidth)
    self.name:SetWidth(db.showCastTime and usable - clockWidth - 6 or usable)
end

function Cast:ApplyStyle()
    local db = ns.db
    local w, h = db.castWidth, db.castHeight
    self.root:SetSize(w, h)
    self.bar:SetSize(w, h)
    self.bar.bg:SetColorTexture(0, 0, 0, db.castBgAlpha)
    self.flow:Resize(w, h)
    self.edge:Resize(15, h)
    self:ApplyColor()
    self.painted = nil
    self.latency:SetHeight(h)
    self.locked:SetShown(db.showShield)
    self.shieldInset, self.shieldOutset, self.shieldPadding = 0, 0, 0
    if self.shield and db.showShield then
        -- The atlas has transparent margins. Seat its inner third over the
        -- steel rim, preserving the original 35:45 aspect at every height.
        local sh = h + 20
        local sw = sh * 35 / 45
        self.shieldInset = math.floor(sw / 3 + 0.5)
        self.shieldOutset, self.shieldPadding = sw - self.shieldInset, 12
        self.shield:SetSize(sw, sh)
        self.shield:ClearAllPoints()
        self.shield:SetPoint("LEFT", self.bar, "RIGHT", -self.shieldInset, -2)
    end

    -- Scale the entire icon assembly, including its swipe, particles and Proc
    -- loop. SetPoint uses the child's scale, so keep the gap in bar units.
    self.halo:SetScale(db.iconScale)
    self.halo:ClearAllPoints()
    self.halo:SetPoint("RIGHT", self.bar, "LEFT", -db.iconGap / db.iconScale, 0)
    self.halo:SetShown(db.showIcon)

    styleLabel(self.name, db.showSpell, db.castFontSize)
    styleLabel(self.time, db.showCastTime, db.castTimerSize)
    layoutText(self)

    local margin = 10
    if db.showGCDTime then
        local space = db.showIcon and math.min(db.iconGap, 16) or 16
        margin = math.max(margin, math.ceil(db.gcdFontSize * 2.3) + 3 - space)
    end
    self.gcd:SetSize(math.max(40, w - 2 * margin), db.gcdHeight)
    self.gcd:ClearAllPoints()
    self.gcd:SetPoint("TOP", self.bar, "BOTTOM", 0, -db.gcdGap)
    styleLabel(self.gcdTotal, db.showGCDTime, db.gcdFontSize)
    styleLabel(self.gcdLeft, db.showGCDTime, db.gcdFontSize)

    -- A settings preview can relayout a running timer without restarting it.
    if self.kind then
        setupStages(self, self.stageCount, self.stageDemo)
        updateLook(self)
    end
    if self.gcdTimer and db.showGCDTime then
        self.gcdTotal:SetFormattedText("%.1f", self.gcdTimer:GetTotalDuration())
    end
    syncClock(self)
    updateClock(self)
end

function Cast:SetLocked(locked)
    local frame = self.locked
    local restricted = secret(locked)
    -- When only the native alpha API may see the flag, reserve the space
    -- unconditionally. Otherwise ordinary casts keep their original padding.
    local reserve = restricted or locked or false
    if not restricted and not self.shieldRestricted and self.reserveShield == reserve then return end
    self.shieldRestricted = restricted
    if self.reserveShield ~= reserve then
        self.reserveShield = reserve
        layoutText(self)
    end
    if not restricted then
        frame:SetAlpha(locked and 1 or 0)
    elseif frame.SetAlphaFromBoolean then
        frame:SetAlphaFromBoolean(locked, 1, 0)
    elseif C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean then
        frame:SetAlpha(C_CurveUtil.EvaluateColorValueFromBoolean(locked, 1, 0))
    else
        frame:SetAlpha(0)
    end
end

function Cast:Begin(kind, name, icon, spellID, obj, startMS, endMS, locked, count, demo)
    if not ns.db.cast then return end
    self.kind = kind
    self.readableLength = startMS and endMS and (endMS - startMS)
    self.timer = clock(self, "castFallback", obj, startMS and startMS / 1000,
        self.readableLength and self.readableLength / 1000)
    if not self.timer then self:Finish(false) return end
    local d = kind == "channel" and direction.RemainingTime or direction.ElapsedTime
    self.bar:SetTimerDuration(self.timer, immediate, d)
    self.swipe:SetTimerDuration(self.timer, immediate, d)
    self.name:SetText(name)
    self.icon:SetTexture(icon)
    -- Keep the entire width. The 48x36 window uses the middle 75% of the square.
    self.icon:SetTexCoord(0, 1, 0.125, 0.875)
    self:SetLocked(locked)
    self.stageCount, self.stageDemo = count, demo
    self.stageStartMS = kind == "empower" and startMS or nil
    setupStages(self, count, demo)
    updateLook(self)
    syncClock(self)
    updateClock(self)
    self.body:Show()
    self.root:Show()
end

function Cast:Finish(success)
    self.kind, self.timer = nil, nil
    self.stageCount, self.stageDemo, self.stageStartMS, self.colorStages = nil, nil, nil, false
    syncClock(self)
    self.body:Hide()
    if not self.gcdTimer then self.root:Hide() end
end

function Cast:GCD(obj, start, seconds, active)
    if not active or not ns.db.cast or not ns.db.gcd then
        self.gcdTimer, self.lastTenth = nil, nil
        syncClock(self)
        self.gcd:Hide()
        if not self.kind then self.root:Hide() end
        return
    end
    self.gcdTimer = clock(self, "gcdFallback", obj, start, seconds)
    if not self.gcdTimer then return self:GCD(nil, nil, nil, false) end
    self.gcd:SetTimerDuration(self.gcdTimer, immediate, direction.RemainingTime)
    if ns.db.showGCDTime then self.gcdTotal:SetFormattedText("%.1f", self.gcdTimer:GetTotalDuration()) end
    syncClock(self)
    updateClock(self)
    self.gcd:Show()
    self.root:Show()
end

function Cast:Clear()
    self:Finish(false)
    self:GCD(nil, nil, nil, false)
end

function ns.NewCastView(root)
    local self = setmetatable({root = root, scenes = {}}, {__index = Cast})
    self.barColors = {cast = {}, channel = {}, empower = {}}
    root:Hide()
    local body = V.frame(root, 1)
    self.body = body
    body:Hide()
    local bar = V.bar(body, 1, 240, 25, 0, 0, 0.76)
    self.bar = bar
    self.flow = V.flow(bar, 240, 25)
    local fg = V.frame(bar, 12)
    self.edge = V.spark(fg, bar, 15, 25, edgeAtlas)
    self.latency = V.rect(fg, "ARTWORK", 2, 25, 0, 0, 0.88, 0.88, 0.88, 0.82)
    V.outline(fg, 1.5, 1.5, 0, 0, 0)
    self.locked = V.frame(bar, 14)
    V.outline(self.locked, 1.5, 1.5, 0.90, 0.90, 0.90)
    -- Keep the shield above all cast artwork, text and the drag outline.
    -- Its parent still controls interruptibility and visibility.
    local shieldLayer = V.frame(self.locked, 28)
    self.shield = V.atlas(shieldLayer, "OVERLAY", "UI-CastingBar-Shield", 35, 45)
    if self.shield then self.shield:SetDrawLayer("OVERLAY", 7) end
    local labels = V.frame(bar, 16)
    self.name = V.text(labels, 14, "LEFT", 11, 0, 142)
    self.time = V.text(labels, 11, "RIGHT", -4, 0)

    -- The additive models sit behind the opaque icon. Their rays can extend
    -- past its edges without washing out the spell art or the timed swipe.
    local halo = V.frame(body, 2, 48, 36, -160, 0)
    self.halo = halo
    local icon = V.frame(halo, 8, 48, 36)
    self.icon = icon:CreateTexture(nil, "ARTWORK")
    self.icon:SetAllPoints()
    self.swipe = V.bar(icon, 1, 48, 34)
    self.swipeEdge = V.spark(icon, self.swipe, 6, 34, edgeAtlas, true)
    self.swipeEdge:SetAlpha(0.55)
    self.swipeEdge:SetFrameLevel(icon:GetFrameLevel() + 3)
    local gcd = V.bar(root, 1, 220, 2, 0, -25, 0.78)
    gcd:SetStatusBarColor(1, 1, 1)
    self.gcd = gcd
    self.gcdTotal = V.text(gcd, 10, "RIGHT")
    self.gcdTotal:ClearAllPoints()
    self.gcdTotal:SetPoint("RIGHT", gcd, "LEFT", -2, 0)
    self.gcdLeft = V.text(gcd, 10, "LEFT")
    self.gcdLeft:ClearAllPoints()
    self.gcdLeft:SetPoint("LEFT", gcd, "RIGHT", 2, 0)
    gcd:Hide()
    local elapsed = 0
    self.ticking = false
    self.clockTick = function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 1/45 then
            elapsed = 0
            updateClock(self)
        end
    end
    return self
end
