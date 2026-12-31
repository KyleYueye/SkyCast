local _, ns = ...
local V = {}
ns.V = V
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FRONT = "ARTWORK"

function V.clamp(x)
    return math.min(1, math.max(0, x))
end

function V.frame(parent, level, w, h, x, y, kind)
    local f = CreateFrame(kind or "Frame", nil, parent)
    if level then f:SetFrameLevel(parent:GetFrameLevel() + level) end
    if w then
        f:SetSize(w, h)
        f:SetPoint("CENTER", parent, "CENTER", x or 0, y or 0)
    else
        f:SetAllPoints(parent)
    end
    return f
end

function V.rect(parent, layer, w, h, x, y, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or FRONT)
    if w then
        t:SetSize(w, h)
        t:SetPoint("CENTER", parent, "CENTER", x or 0, y or 0)
    else
        t:SetAllPoints()
    end
    t:SetColorTexture(r or 1, g or 1, b or 1, a or 1)
    return t
end

function V.outline(parent, pad, size, r, g, b, a)
    for _, edge in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(r, g, b, a or 1)
        if edge == "TOP" or edge == "BOTTOM" then
            local y = edge == "TOP" and pad or -pad
            t:SetPoint(edge.."LEFT", parent, edge.."LEFT", -pad, y)
            t:SetPoint(edge.."RIGHT", parent, edge.."RIGHT", pad, y)
            t:SetHeight(size)
        else
            local x = edge == "LEFT" and -pad or pad
            t:SetPoint("TOP"..edge, parent, "TOP"..edge, x, pad)
            t:SetPoint("BOTTOM"..edge, parent, "BOTTOM"..edge, x, -pad)
            t:SetWidth(size)
        end
    end
end

function V.atlas(parent, layer, name, w, h, x, y, mirror)
    local info = C_Texture.GetAtlasInfo(name)
    if not info then return end
    local t = parent:CreateTexture(nil, layer or FRONT)
    t:SetAtlas(name, false)
    t:SetSize(w, h)
    t:SetPoint("CENTER", parent, "CENTER", x or 0, y or 0)
    if mirror then
        local ul, ut, ll, lb, ur, top, lr, bot = t:GetTexCoord()
        t:SetTexCoord(ur, top, lr, bot, ul, ut, ll, lb)
    end
    return t
end

-- Animate the client's sprite sheet at its native layout, never all tiles at once.
function V.loop(parent, level, name, w, h, x, y, rows, columns, count, seconds, bounce)
    local f = V.frame(parent, level, w, h, x, y)
    f.tile = V.atlas(f, "OVERLAY", name, w, h)
    if not f.tile then return end
    local group = f:CreateAnimationGroup()
    group:SetLooping(bounce and "BOUNCE" or "REPEAT")
    local anim = group:CreateAnimation("FlipBook")
    anim:SetChildKey("tile")
    anim:SetDuration(seconds)
    anim:SetFlipBookRows(rows)
    anim:SetFlipBookColumns(columns)
    anim:SetFlipBookFrames(count)
    anim:SetFlipBookFrameWidth(0)
    anim:SetFlipBookFrameHeight(0)
    f:SetScript("OnShow", function() group:Play() end)
    f:SetScript("OnHide", function() group:Stop() end)
    if f:IsVisible() then group:Play() end
    return f.tile
end

function V.text(parent, size, point, x, y, width)
    local f = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    f:SetTextColor(1, 1, 1)
    f:SetShadowColor(0, 0, 0, 0.9)
    f:SetShadowOffset(1, -1)
    f:SetPoint(point, parent, point, x or 0, y or 0)
    f:SetJustifyH(point == "LEFT" and "LEFT" or point == "RIGHT" and "RIGHT" or "CENTER")
    f:SetWordWrap(false)
    if width then f:SetWidth(width) end
    return f
end

function V.bar(parent, level, w, h, x, y, opacity)
    local b = V.frame(parent, level, w, h, x, y, "StatusBar")
    if opacity then b.bg = V.rect(b, "BACKGROUND", nil, nil, nil, nil, 0, 0, 0, opacity) end
    b:SetStatusBarTexture(WHITE)
    b:SetMinMaxValues(0, 1)
    b:SetValue(0)
    b.fill = b:GetStatusBarTexture()
    return b
end

-- Do not poll the width or turn a restricted progress value into a Lua number.
-- Both the clipping region and the leading edge track the native bar texture.
function V.clip(bar, level)
    local f = CreateFrame("Frame", nil, bar)
    f:SetFrameLevel(bar:GetFrameLevel() + level)
    f:SetAllPoints(bar.fill)
    f:SetClipsChildren(true)
    return f
end

function V.spark(parent, bar, w, h, atlas, unsnapped)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(parent:GetFrameLevel() + 1)
    f:SetSize(w, h)
    f:SetPoint("CENTER", bar.fill, "RIGHT", 0, 0)
    local tex = V.atlas(f, FRONT, atlas, w, h)
    local fixedTexture = tex ~= nil
    if not tex then
        tex = f:CreateTexture(nil, FRONT)
        tex:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
        tex:SetAllPoints()
    end
    tex:SetBlendMode("ADD")
    local line = V.rect(f, "OVERLAY", 1, h, 0, 0)
    line:SetBlendMode("ADD")
    if unsnapped then
        for _, t in ipairs({bar.fill, tex, line}) do
            t:SetSnapToPixelGrid(false)
            t:SetTexelSnappingBias(0)
        end
    end
    function f:Resize(width, height)
        self:SetSize(width, height)
        if fixedTexture then tex:SetSize(width, height) end
        line:SetHeight(height)
    end
    function f:Tint(r, g, b)
        tex:SetVertexColor(r, g, b, 0.95)
        line:SetVertexColor(r, g, b, 0.95)
    end
    return f
end

-- All assets are provided by the running client. Model setup is lazy so that
-- opening the addon without casting or mounting creates no active 3D scenes.
local function loadScene(m, id, z)
    if m.SetKeepModelOnHide then m:SetKeepModelOnHide(true) end
    if m:SetModel(id) == false then return false end
    m:ClearTransform()
    m:SetPosition(0, 0, z)
    m:SetFacing(0)
    return true
end

function V.scene(parent, level, id, alpha, w, h, x, y, z)
    local slot = V.frame(parent, level, w, h, x, y)
    slot:Hide()
    function slot:Enable(enabled, intensity)
        if not enabled or not ns.db.models or self.failed then
            self:Hide()
            return false
        end
        if not self.model then
            local ok, m = pcall(V.frame, self, 1, nil, nil, nil, nil, "PlayerModel")
            if not ok then self.failed = true return false end
            self.model = m
            local configured, result = pcall(loadScene, m, id, z or 0)
            if not configured or not result then
                self.failed = true
                return false
            end
            if not m.SetKeepModelOnHide then
                m:SetScript("OnShow", function(model)
                    pcall(loadScene, model, id, z or 0)
                    model:SetModelAlpha(self.opacity)
                end)
            end
        end
        self.opacity = alpha * (intensity or 1)
        self.model:SetModelAlpha(self.opacity)
        self:Show()
        return true
    end
    return slot
end

-- Lightweight alternative for clients without the spell models. A broad
-- glint and a faster, thinner glint cross the clipped foreground only.
local function glint(parent, bar, w, h, span, seconds, offset)
    local sheet = V.frame(parent, 1, span, h, 0, 0)
    sheet:ClearAllPoints()
    sheet:SetPoint("RIGHT", bar, "LEFT", 0, 0)
    local dim = CreateColor(0.34, 0.7, 1, 0)
    local bright = CreateColor(0.84, 0.95, 1, 0.40)
    local halves, ratio = {}, span / w
    for side = 1, 2 do
        local t = V.rect(sheet, FRONT, span / 2, h, (side == 1 and -1 or 1) * span / 4, 0)
        halves[side] = t
        t:SetBlendMode("ADD")
        t:SetGradient("HORIZONTAL", side == 1 and dim or bright, side == 1 and bright or dim)
    end
    local group = sheet:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local move = group:CreateAnimation("Translation")
    move:SetOffset(w + span, 0)
    move:SetDuration(seconds)
    move:SetStartDelay(offset)
    sheet:SetScript("OnShow", function() group:Play() end)
    sheet:SetScript("OnHide", function() group:Stop() end)
    if sheet:IsVisible() then group:Play() end
    return function(width, height)
        group:Stop()
        local size = width * ratio
        sheet:SetSize(size, height)
        for i, t in ipairs(halves) do
            t:SetSize(size / 2, height)
            t:ClearAllPoints()
            t:SetPoint("CENTER", sheet, "CENTER", (i == 1 and -1 or 1) * size / 4, 0)
        end
        move:SetOffset(width + size, 0)
        if sheet:IsVisible() then group:Play() end
    end
end

function V.flow(bar, w, h)
    local f = V.clip(bar, 3)
    local mist, current
    function f:Resize(width, height)
        if w == width and h == height then return end
        w, h = width, height
        if self.fallback then
            self.resizeWide(w, h)
            self.resizeNarrow(w, h)
        end
    end
    function f:Enable(run)
        local strength = ns.db.flow
        local active = run and strength > 0 or false
        if self.run == active and self.strength == strength and self.models == ns.db.models then return end
        self.run, self.strength, self.models = active, strength, ns.db.models
        self:SetShown(active)
        if active and ns.db.models and not mist then
            mist = V.scene(f, 1, 328500, 0.60)
            current = V.scene(f, 3, 2006342, 1)
        end
        local a = mist and mist:Enable(active, strength)
        local b = current and current:Enable(active, strength)
        local needFallback = active and not (a and b)
        -- A partially loaded pair would double the glow over the fallback.
        if needFallback then
            if a then mist:Enable(false) end
            if b then current:Enable(false) end
        end
        if needFallback and not self.fallback then
            self.fallback = V.frame(self, 5)
            self.resizeWide = glint(self.fallback, bar, w, h, 0.42 * w, 1.55, 0)
            self.resizeNarrow = glint(self.fallback, bar, w, h, 0.15 * w, 1.03, 0.22)
        end
        if self.fallback then
            self.fallback:SetAlpha(strength)
            self.fallback:SetShown(needFallback)
        end
    end
    return f
end
