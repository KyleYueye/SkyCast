local addon, ns = ...
local V = ns.V
local defaults = {
    cast = true, flight = true, gcd = true, latency = true, hide = true, models = true, flow = 1,
    alternate = false, castScale = 1, flightScale = 1, castX = 0, castY = -265, flightX = 0, flightY = -132,
}
local function readSettings()
    if type(SkyCastDB) ~= "table" then SkyCastDB = {} end
    ns.db = SkyCastDB
    for k, v in pairs(defaults) do
        if type(ns.db[k]) ~= type(v) then ns.db[k] = v end
    end
    ns.db.flow = V.clamp(ns.db.flow)
    for _, key in ipairs({"castScale", "flightScale"}) do
        ns.db[key] = math.max(0.5, math.min(2, ns.db[key]))
    end
end

local function say(line)
    DEFAULT_CHAT_FRAME:AddMessage("|cff6cdbffSkyCast|r  "..line)
end

-- Change only the player's own cast bar, preserving another addon's choice.
local controlled, oldValue, oldAlpha
local function stockBar()
    local bar = PlayerCastingBarFrame
    if not bar or InCombatLockdown() then return end
    if ns.db.hide and ns.db.cast then
        if not controlled then
            controlled = true
            oldValue, oldAlpha = bar.showCastbar, bar:GetAlpha()
        end
        if bar.SetAndUpdateShowCastbar then bar:SetAndUpdateShowCastbar(false)
        else bar:SetAlpha(0) end
    elseif controlled then
        if bar.SetAndUpdateShowCastbar then bar:SetAndUpdateShowCastbar(oldValue ~= false)
        else bar:SetAlpha(oldAlpha) end
        controlled = false
    end
end

local function place(root, key)
    local scale = ns.db[key.."Scale"]
    root:SetScale(scale)
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", ns.db[key.."X"] / scale, ns.db[key.."Y"] / scale)
end

local function anchor(key, width, height)
    local root = CreateFrame("Frame", nil, UIParent)
    root:SetFrameStrata("MEDIUM")
    root:SetSize(width, height)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    if root.SetClampRectInsets then
        if key == "cast" then root:SetClampRectInsets(-70, 40, 40, -42)
        else root:SetClampRectInsets(-16, 16, 86, -55) end
    end
    place(root, key)
    local cast = key == "cast"
    local handle = V.frame(root, 40, cast and 322 or 348, cast and 66 or 90, cast and -32 or 0, cast and -4 or -10)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    V.outline(handle, 2, 1, 0.32, 0.86, 1, 0.95)
    local tag = V.text(handle, 12, "TOP", 0, 16)
    tag:SetText(cast and "施法条  ·  拖动定位" or "驭龙术  ·  拖动定位")
    tag:SetTextColor(0.44, 0.92, 1)
    handle:SetScript("OnDragStart", function()
        if ns.unlocked and not InCombatLockdown() then
            root:StartMoving()
            handle.dragging = true
        end
    end)
    local function stop()
        if not handle.dragging then return end
        root:StopMovingOrSizing()
        handle.dragging = false
        local x, y = root:GetCenter()
        local px, py = UIParent:GetCenter()
        if x and y then
            ns.db[key.."X"] = math.floor(x * root:GetScale() - px + 0.5)
            ns.db[key.."Y"] = math.floor(y * root:GetScale() - py + 0.5)
        end
        place(root, key)
        root:SetUserPlaced(false)
    end
    handle:SetScript("OnDragStop", stop)
    handle:SetScript("OnHide", stop)
    handle:Hide()
    root.handle = handle
    return root
end

-- The drivers continue tracking the world while the preview is active.
-- On exit they re-read the client, including a cast that started meanwhile.
local function live(view, methods)
    local sink = setmetatable({}, {__index = view})
    for _, k in ipairs(methods) do
        local method = view[k]
        sink[k] = function(_, ...)
            if not ns.preview then method(view, ...) end
        end
    end
    return sink
end

local refreshCast, refreshFlight
local demo = CreateFrame("Frame")
demo:Hide()
local demoSpells = {
    {"cast", "惩击", 585, 135924},
    {"channel", "苦修", 47540, 237545},
    {"empower", "火焰吐息", 357208, 4622458},
}
local fake = {
    visible = true, minSpeed = 2000/7, maxSpeed = 10000/7, fast = true,
    vigorKnown = true, vigorMax = 6, windKnown = true, windMax = 3,
    rushKnown = true, rushMax = 10, ascentTotal = 3,
}
local began, cycle, drawTime
local function previewFrame(force)
    local now = GetTime()
    local elapsed = now - began
    local step = math.floor(elapsed / 3)
    local phase = elapsed - step * 3
    if step ~= cycle or force then
        cycle = step
        local sample = demoSpells[(step % 3) + 1]
        local start = now - phase
        local name = C_Spell.GetSpellName(sample[3]) or sample[2]
        local icon = C_Spell.GetSpellTexture(sample[3]) or sample[4]
        ns.cast:Begin(sample[1], name, icon, sample[3], nil, start*1000, (start+3)*1000, false, 4, true)
        if phase < 1.5 then ns.cast:GCD(nil, start, 1.5, true) end
    end
    if phase >= 1.5 and ns.cast.gcdTimer then ns.cast:GCD(nil, nil, nil, false) end
    fake.speed = 975 + 250 * math.sin(elapsed * 1.4)
    fake.vigor = 3 + step % 3
    fake.vigorProgress = phase / 3
    fake.wind, fake.windProgress = 2, (elapsed % 6) / 6
    fake.rush = step % 3 == 1 and math.min(10, math.floor(phase * 5)) or 0
    fake.ground = step % 3 == 2
    fake.ascentLeft = step % 3 == 0 and (3 - phase) or nil
    ns.flight:Flight(fake)
end
demo:SetScript("OnUpdate", function(_, dt)
    drawTime = drawTime + dt
    if drawTime >= 0.05 then
        drawTime = 0
        previewFrame(false)
    end
end)

local panel, updatePanel
local function apply()
    ns.cast:Clear()
    ns.flight:Clear()
    for _, k in ipairs({"cast", "flight"}) do
        local root = ns[k].root
        root.handle:SetShown(ns.unlocked and ns.db[k] or false)
        place(root, k)
    end
    stockBar()
    if ns.preview then
        previewFrame(true)
    else
        refreshCast()
        refreshFlight()
    end
    if updatePanel then updatePanel() end
end
local function setPreview(enable, move)
    ns.preview, ns.unlocked = enable, enable and move or false
    if enable then
        began, cycle, drawTime = GetTime() - 0.7, nil, 0
    end
    demo:SetShown(enable)
    apply()
end

local command
local labels = {
    cast = "施法条", flight = "驭龙术条", hide = "隐藏系统施法条",
    models = "模型特效", gcd = "公共冷却", latency = "延迟区",
}
local function options()
    if panel then
        panel:SetShown(not panel:IsShown())
        updatePanel()
        return
    end
    panel = CreateFrame("Frame", "SkyCastOptions", UIParent)
    panel:SetSize(302, 388)
    panel:SetPoint("CENTER", UIParent, "CENTER", -342, 22)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(f) f:StartMoving() end)
    panel:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "SkyCastOptions") end
    V.rect(panel, "BACKGROUND", nil, nil, nil, nil, 0.027, 0.049, 0.085, 0.98)
    V.outline(panel, 0, 1, 0.29, 0.43, 0.52)
    V.rect(panel, "ARTWORK", 300, 2, 0, 192, 0.20, 0.81, 0.94)
    V.text(panel, 17, "TOPLEFT", 16, -17):SetText("|cff72e2ffSkyCast|r   施法与驭龙术")
    local function btn(x, y, w, title, action)
        local b = CreateFrame("Button", nil, panel)
        b:SetSize(w, 28)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
        local plate = V.rect(b, "BACKGROUND", nil, nil, nil, nil, 0.088, 0.149, 0.212, 1)
        b:SetScript("OnEnter", function() plate:SetColorTexture(0.1, 0.29, 0.38, 1) end)
        b:SetScript("OnLeave", function() plate:SetColorTexture(0.088, 0.149, 0.212, 1) end)
        b:SetScript("OnClick", action)
        b.label = V.text(b, 12, "CENTER")
        b.label:SetText(title)
        return b.label
    end
    btn(261, 11, 28, "×", function() panel:Hide() end)
    local state, values = {}, {}
    for i, k in ipairs({"cast","flight","gcd","latency","models","hide"}) do
        local key = k
        state[k] = btn(14 + (i-1)%2 * 140, 52 + math.floor((i-1)/2) * 34,
            134, "", function() command(key) end)
    end
    for i, spec in ipairs({{"flow","流光强度"}, {"castScale","施法条缩放"}, {"flightScale","驭龙术缩放"}}) do
        local k, y = spec[1], 164 + (i-1) * 34
        V.text(panel, 13, "TOPLEFT", 18, -y-6):SetText(spec[2])
        values[k] = V.text(panel, 13, "TOP", 62, -y-6)
        for j = -1, 1, 2 do
            local delta = j * 0.1
            btn(198 + j * 49, y, 38, j > 0 and "+" or "−", function()
                local value = math.max(k == "flow" and 0 or 0.5, math.min(k == "flow" and 1 or 2, ns.db[k] + delta))
                command(k:lower().." "..string.format("%.1f", value))
            end)
        end
    end
    local test = btn(14, 277, 134, "", function() command("test") end)
    local move = btn(154, 277, 134, "", function() command(ns.unlocked and "lock" or "unlock") end)
    btn(14, 345, 274, "恢复默认位置和样式", function() command("reset") end)
    local style = btn(14, 311, 274, "", function() command("style") end)
    updatePanel = function()
        for k, text in pairs(state) do
            text:SetText(labels[k]..(ns.db[k] and "  |cff66f1d3开|r" or "  |cff99a1ae关|r"))
        end
        for k, text in pairs(values) do text:SetFormattedText("%.0f%%", ns.db[k]*100) end
        test:SetText(ns.preview and "退出预览" or "动态预览")
        move:SetText(ns.unlocked and "锁定位置" or "拖动定位")
        local current = ns.db.alternate and "356 楼修订版" or "楼主原版"
        style:SetText(ns.db.models and ("流光模型   "..current.."   |cff72e2ff切换|r") or "轻量动画   |cff72e2ff启用模型|r")
    end
    updatePanel()
end

local keys = {scale = "scale", castscale = "castScale", flightscale = "flightScale", flow = "flow"}
command = function(msg)
    if InCombatLockdown() then say("战斗结束后可调整设置。") return end
    local k, arg = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if k == "" then options() return end
    if k == "lock" or k == "test" or k == "unlock" then
        local on = k == "unlock" or (k == "test" and not ns.preview)
        if on and not ns.db.cast and not ns.db.flight then say("请先开启至少一条状态条。") return end
        setPreview(on, k == "unlock")
        return
    end
    if labels[k] then
        ns.db[k] = not ns.db[k]
        say(labels[k]..(ns.db[k] and "已开启" or "已关闭"))
    elseif k == "style" then
        if ns.db.models then ns.db.alternate = not ns.db.alternate end
        ns.db.models = true
        say(ns.db.alternate and "两条已切换至 356 楼流光" or "两条已切换至楼主原版流光")
    elseif keys[k] then
        local n = tonumber(arg)
        local lo, hi = 0.5, 2
        if k == "flow" then lo, hi = 0, 1 end
        if not n or n ~= n or n < lo or n > hi then say("可调范围为 "..lo.." 到 "..hi) return end
        if k == "scale" then ns.db.castScale, ns.db.flightScale = n, n
        else ns.db[keys[k]] = n end
    elseif k == "reset" then
        for key, value in pairs(defaults) do ns.db[key] = value end
        setPreview(false, false)
        return
    else
        say("/skycast 打开设置   test 预览   unlock 拖动   lock 锁定   flow 0~1   scale 0.5~2")
        return
    end
    if not ns.db.cast and not ns.db.flight then setPreview(false, false) else apply() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        events:UnregisterEvent("PLAYER_LOGIN")
        readSettings()
        ns.cast = ns.NewCastView(anchor("cast", 240, 25))
        ns.flight = ns.NewFlightView(anchor("flight", 320, 27))
        refreshCast = ns.StartCastDriver(live(ns.cast, {"Begin", "Finish", "SetLocked", "GCD"}))
        refreshFlight = ns.StartFlightDriver(live(ns.flight, {"Flight"}))
        SLASH_SKYCAST1 = "/skycast"
        SlashCmdList.SKYCAST = command
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        stockBar()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if panel then panel:Hide() end
        if ns.preview then setPreview(false, false) end
    else
        stockBar()
    end
end)
