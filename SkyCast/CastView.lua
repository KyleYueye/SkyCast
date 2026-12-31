local _, ns = ...
local V = ns.V
local secret = issecretvalue or function() return false end
local direction = Enum.StatusBarTimerDirection
local immediate = Enum.StatusBarInterpolation.Immediate
local edgeAtlas = "!editmode-actionbar-selected-nineslice-edgeright"
local colors = {
    cast    = {1, 0.50, 0,   1, 0.90, 0.18},
    channel = {0, 0.50, 1,   0, 1, 1},
    empower = {1, 0.37, 0.1, 1, 0.16, 0.06},
}
local effects = {
    channel = {{4507705, 300, 300, -4, 25, -1}, {3595322, 50, 95, 0, -45}},
    cast    = {{2318728, 150, 150}, {586204, 200, 200}, {1658082, 250, 250}},
    empower = {{5142696, 200, 200, 0, 50, -0.7}, {4529357, 330, 330}},
}
local stages = {{0, 1, 1}, {0.05, 0.48, 1}, {0.96, 0, 1}, {1, 0.5, 0}, {1, 0.08, 0.08}}
local demoStages = {0.24, 0.19, 0.19, 0.19, 0.19}

local function clock(obj, start, duration)
    if secret(obj) or obj then return obj end
    if not start or not duration or duration <= 0 then return end
    local timer = C_DurationUtil.CreateDuration()
    timer:SetTimeFromStart(start, duration)
    return timer
end

local function createGlow(parent)
    local loop = V.loop(parent, 7, "UI-HUD-ActionBar-Proc-Loop-Flipbook", 68, 51, 0, 0, 6, 5, 30, 1)
    if loop then loop:SetBlendMode("ADD") end
    return loop
end

local function setupStages(self, count, demo)
    for _, band in ipairs(self.bands) do band:Hide() end
    for _, mark in ipairs(self.stageMarks) do mark:Hide() end
    if self.kind ~= "empower" then return end
    local list = demo and demoStages or (UnitEmpoweredStagePercentages and UnitEmpoweredStagePercentages("player", true))
    if secret(list) or not list then return end
    local x = 0
    for i = 1, math.min(#list, #stages) do
        local portion = list[i]
        if secret(portion) or not portion or portion <= 0 then break end
        local length = math.min(1 - x, portion)
        if length <= 0 then break end
        local band = self.bands[i]
        if not band then
            band = V.rect(self.stageClip, "ARTWORK", 1, 25)
            self.bands[i] = band
        end
        local c = stages[count and i > count and #stages or i]
        band:SetColorTexture(c[1], c[2], c[3], 0.94)
        band:ClearAllPoints()
        band:SetPoint("LEFT", self.bar, "LEFT", x * 240, 0)
        band:SetWidth(math.max(0.1, length * 240 - 1.4))
        band:Show()
        x = x + length
        if x < 0.999 then
            local mark = self.stageMarks[i] or V.rect(self.stageGuide, "OVERLAY", 1.4, 25)
            self.stageMarks[i] = mark
            mark:ClearAllPoints()
            mark:SetPoint("CENTER", self.bar, "LEFT", x * 240 - 0.7, 0)
            mark:SetColorTexture(1, 0.91, 0.66, 0.74)
            mark:Show()
        end
    end
end

local function updateClock(self)
    if self.timer then
        self.time:SetFormattedText("%.2f / %.2f", self.timer:GetRemainingDuration(), self.timer:GetTotalDuration())
    end
    if self.gcdTimer then
        self.gcdLeft:SetFormattedText("%.1f", self.gcdTimer:GetRemainingDuration())
    end
end

local function updateLook(self)
    local kind = self.kind
    local c = colors[kind]
    self.bar:SetStatusBarColor(c[1], c[2], c[3], 1)
    self.edge:Tint(c[4], c[5], c[6])
    self.swipeEdge:Tint(c[4], c[5], c[6])
    local r, g, b = c[4], c[5], c[6]
    local cool = kind == "channel"
    self.swipe.fill:SetGradient("HORIZONTAL",
        CreateColor(cool and 0 or 1, cool and 0.5 or 1, cool and 1 or 0, 0.25),
        CreateColor(c[1], cool and 1 or c[2], c[3], 0.75))
    if self.glow then
        self.glow:SetDesaturated(kind ~= "cast")
        if kind == "cast" then self.glow:SetVertexColor(1, 1, 1)
        else self.glow:SetVertexColor(r, g, b) end
    end
    for _, t in ipairs(self.rim) do t:SetVertexColor(r, g, b) end
    for k, scenes in pairs(self.scenes) do
        for _, s in ipairs(scenes) do s:Enable(k == kind) end
    end
    self.flow:Enable(true)
    self.latency:Hide()
    -- A restricted duration never enters arithmetic, even for the red safe zone.
    if ns.db.latency and self.readableLength and self.readableLength > 0 then
        local _, _, _, ping = GetNetStats()
        if not secret(ping) and ping and ping > 0 then
            self.latency:SetWidth(math.max(1, math.min(240, 240 * ping / self.readableLength)))
            self.latency:ClearAllPoints()
            local side = cool and "LEFT" or "RIGHT"
            self.latency:SetPoint(side, self.bar, side, 0, 0)
            self.latency:Show()
        end
    end
end

local Cast = {}
function Cast:SetLocked(locked)
    local frame = self.locked
    if not secret(locked) then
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
    self.timer = clock(obj, startMS and startMS / 1000, self.readableLength and self.readableLength / 1000)
    if not self.timer then self:Finish(false) return end
    local d = kind == "channel" and direction.RemainingTime or direction.ElapsedTime
    self.bar:SetTimerDuration(self.timer, immediate, d)
    self.swipe:SetTimerDuration(self.timer, immediate, d)
    self.name:SetText(name)
    self.icon:SetTexture(icon)
    self.icon:SetTexCoord(0.075, 0.925, 0.18125, 0.81875)
    self:SetLocked(locked)
    setupStages(self, count, demo)
    updateLook(self)
    updateClock(self)
    self.body:Show()
    self.root:Show()
end

function Cast:Finish(success)
    self.kind, self.timer = nil, nil
    self.body:Hide()
    if not self.gcdTimer then self.root:Hide() end
end

function Cast:GCD(obj, start, seconds, active)
    if not active or not ns.db.cast or not ns.db.gcd then
        self.gcdTimer = nil
        self.gcd:Hide()
        if not self.kind then self.root:Hide() end
        return
    end
    self.gcdTimer = clock(obj, start, seconds)
    if not self.gcdTimer then return self:GCD(nil, nil, nil, false) end
    self.gcd:SetTimerDuration(self.gcdTimer, immediate, direction.RemainingTime)
    self.gcdTotal:SetFormattedText("%.1f", self.gcdTimer:GetTotalDuration())
    updateClock(self)
    self.gcd:Show()
    self.root:Show()
end

function Cast:Clear()
    self:Finish(false)
    self:GCD(nil, nil, nil, false)
end

function ns.NewCastView(root)
    local self = setmetatable({root = root, bands = {}, scenes = {}, rim = {}}, {__index = Cast})
    root:Hide()
    local body = V.frame(root, 1)
    self.body = body
    body:Hide()
    local bar = V.bar(body, 1, 240, 25, 0, 0, 0.76)
    self.bar = bar
    self.stageMarks = {}
    self.stageGuide = V.frame(bar, 10)
    self.stageClip = V.clip(bar, 1)
    self.flow = V.flow(bar, 240, 25)
    local fg = V.frame(bar, 12)
    self.edge = V.spark(fg, bar, 15, 25, edgeAtlas)
    self.latency = V.rect(fg, "ARTWORK", 2, 25, 0, 0, 0.75, 0.015, 0.025, 0.62)
    V.outline(fg, 1.5, 1.5, 0, 0, 0)
    self.locked = V.frame(bar, 14)
    V.outline(self.locked, 1.5, 1.5, 0.90, 0.90, 0.90)
    V.atlas(self.locked, "OVERLAY", "UI-CastingBar-Shield", 35, 45, 137.5, -2)
    local labels = V.frame(bar, 16)
    self.name = V.text(labels, 14, "LEFT", 11, 0, 142)
    self.time = V.text(labels, 11, "RIGHT", -4, 0)

    local icon = V.frame(body, 2, 48, 36, -160, 0)
    self.icon = icon:CreateTexture(nil, "ARTWORK")
    self.icon:SetAllPoints()
    V.outline(icon, 2, 2, 0.07, 0.07, 0.08)
    self.swipe = V.bar(icon, 1, 48, 34)
    self.swipeEdge = V.spark(icon, self.swipe, 10, 34, edgeAtlas)
    self.swipeEdge:SetFrameLevel(icon:GetFrameLevel() + 3)
    local rim = V.frame(icon, 5)
    for _, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
        local horizontal = side == "TOP" or side == "BOTTOM"
        local t = V.rect(rim, "OVERLAY", horizontal and 50 or 1.5, horizontal and 1.5 or 38)
        t:ClearAllPoints()
        t:SetPoint("CENTER", rim, side)
        t:SetBlendMode("ADD")
        self.rim[#self.rim + 1] = t
    end
    self.glow = createGlow(icon)
    for k, list in pairs(effects) do
        self.scenes[k] = {}
        for i, config in ipairs(list) do
            self.scenes[k][i] = V.scene(icon, 8 + i * 2, config[1], 1, config[2], config[3],
                config[4], config[5], config[6])
        end
    end

    local gcd = V.bar(root, 1, 220, 2, 0, -25, 0.78)
    gcd:SetStatusBarColor(1, 1, 1)
    self.gcd = gcd
    self.gcdTotal = V.text(gcd, 10, "LEFT", -18, 0)
    self.gcdLeft = V.text(gcd, 10, "RIGHT", 18, 0)
    gcd:Hide()
    local elapsed = 0
    root:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 1/45 then
            elapsed = 0
            updateClock(self)
        end
    end)
    return self
end
