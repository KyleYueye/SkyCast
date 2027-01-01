local addon, ns = ...
local V = ns.V
local defaults = ns.defaults
local intensityKeys = { flow = true, glow = true, proc = true }
local mintR, mintG, mintB = 12/255, 210/255, 159/255

local function say(line)
    DEFAULT_CHAT_FRAME:AddMessage("|cff0cd29fSkyCast|r  "..line)
end

local events = CreateFrame("Frame")
local controlled, hiddenParent, previousParent, editHook
local craftingAnchor, orderAnchor
local stockBar

-- Leave Blizzard's synchronous layout pass before changing frame parents.
-- One pending update handles any number of layout changes in the same frame.
local function afterLayout()
    events:SetScript("OnUpdate", nil)
    stockBar()
end
local function queueLayout()
    if controlled or (ns.db.cast and ns.db.hide) then
        events:SetScript("OnUpdate", afterLayout)
    end
end

-- Professions uses a second, shared cast bar. Only hide the two dedicated
-- mounting points, so the same overlay still works in unrelated windows.
local function syncAnchor(owned, page, suppress)
    local anchor = suppress and page and page.OverlayCastBarAnchor
    if owned and owned ~= anchor then
        owned:Show()
        owned = nil
    end
    if anchor and anchor:IsShown() then
        anchor:Hide()
        return anchor
    end
    return owned
end
local function syncProfessions(suppress)
    local professions = ProfessionsFrame
    local orders = professions and professions.OrdersPage
    craftingAnchor = syncAnchor(craftingAnchor, professions and professions.CraftingPage, suppress)
    orderAnchor = syncAnchor(orderAnchor, orders and orders.OrderView, suppress)
end

-- EndReplacingPlayerBar re-enables showCastbar after crafting. Keep the
-- player's frame under a hidden parent without altering its state or events.
local function syncPlayerBar(bar, suppress)
    -- Join EUI's existing owners when available to avoid competing SetParent hooks.
    local shared = EllesmereUI and EllesmereUI.SetPlayerCastBarSuppressed
    if not hiddenParent and type(shared) == "function" and pcall(shared, addon, suppress) then return end
    if suppress and not hiddenParent then
        hiddenParent = CreateFrame("Frame")
        hiddenParent:Hide()
        local function checkParent(self)
            if controlled and self:GetParent() ~= hiddenParent then queueLayout() end
        end
        hooksecurefunc(bar, "SetParent", checkParent)
        bar:HookScript("OnShow", checkParent)
    end
    local parent = bar:GetParent()
    if suppress then
        if parent == hiddenParent then return end
        -- Another addon may already be hiding it. Recheck on Show or SetParent.
        if parent and parent ~= UIParent and parent ~= PlayerFrame and not parent:IsVisible() then return end
        previousParent = parent
        bar:SetParent(hiddenParent)
    else
        if hiddenParent and parent == hiddenParent then
            bar:SetParent(previousParent or UIParent)
        end
        previousParent = nil
    end
end

stockBar = function()
    if InCombatLockdown() then return end -- retried on PLAYER_REGEN_ENABLED
    local suppress = ns.db.hide and ns.db.cast
    if not suppress and not controlled then return end
    local edit = EditModeManagerFrame
    if edit and not editHook then
        editHook = true
        edit:HookScript("OnHide", queueLayout)
    end
    if edit and edit:IsShown() then return end
    controlled = suppress
    syncProfessions(suppress)
    if PlayerCastingBarFrame then syncPlayerBar(PlayerCastingBarFrame, suppress) end
end

local function place(root, key)
    local scale = ns.db[key.."Scale"]
    root:SetScale(scale)
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", ns.db[key.."X"] / scale, ns.db[key.."Y"] / scale)
end

local function anchor(key, width, height)
    local root = CreateFrame("Frame", nil, UIParent)
    -- Raise the world cast bar as a unit, below dialogs. The canvas preview
    -- inherits the settings panel's strata independently.
    root:SetFrameStrata(key == "cast" and "HIGH" or "MEDIUM")
    root:SetSize(width, height)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    if root.SetClampRectInsets then
        if key == "cast" then root:SetClampRectInsets(-70, 40, 40, -42)
        else root:SetClampRectInsets(-16, 16, 26, -38) end
    end
    place(root, key)
    return root
end

local function makeHandle(root, key)
    local cast = key == "cast"
    local handle = V.frame(root, 40, cast and 322 or 348, cast and 66 or 99, cast and -32 or 0, cast and -4 or -6)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    V.outline(handle, 2, 1, 0.32, 0.86, 1, 0.95)
    local tag = V.text(handle, 12, "TOP", 0, 16)
    tag:SetText(cast and "施法条  ·  拖动定位" or "驭空术  ·  拖动定位")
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
        if ns.SettingsChanged then ns.SettingsChanged() end
    end
    handle:SetScript("OnDragStop", stop)
    handle:SetScript("OnHide", stop)
    handle:Hide()
    root.handle = handle
end

local function cancelDrag(root)
    local handle=root.handle
    if handle and handle.dragging then
        handle.dragging=false
        root:StopMovingOrSizing()
        root:SetUserPlaced(false)
    end
end

local function layoutCast()
    local db=ns.db
    ns.cast:ApplyStyle()
    local cast=ns.cast.root
    local left=db.showIcon and (48*db.iconScale+db.iconGap) or 0
    local right=ns.cast.shieldOutset or 0
    local top=math.max(0,ns.cast.shieldPadding or 0,(db.showIcon and 18*db.iconScale or 0)-db.castHeight/2)
    local bottom=math.max(top,db.gcd and (db.gcdGap+db.gcdHeight+(db.showGCDTime and db.gcdFontSize/2 or 0)) or 0)
    if cast.handle then
        cast.handle:SetSize(db.castWidth+left+right+12, db.castHeight+top+bottom+12)
        cast.handle:ClearAllPoints()
        cast.handle:SetPoint("CENTER",cast,"CENTER",(right-left)/2,(top-bottom)/2)
    end
    if cast.SetClampRectInsets then
        cast:SetClampRectInsets(-left-5,right+5,top+6,-bottom-6)
    end
    place(cast,"cast")
end

local function layoutFlight()
    ns.flight:ApplyStyle()
    place(ns.flight.root,"flight")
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
ns.demoSpells=demoSpells
local fake = {
    visible = true, fast = true,
    vigorKnown = true, vigorMax = 6, windKnown = true, windMax = 3, whirlKnown = true,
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
        ns.cast:Begin(sample[1], name, icon, sample[3], nil, start*1000, (start+3)*1000, sample[1]=="channel", 4, true)
        if phase < 1.5 then ns.cast:GCD(nil, start, 1.5, true) end
    end
    if phase >= 1.5 and ns.cast.gcdTimer then ns.cast:GCD(nil, nil, nil, false) end
    fake.minSpeed, fake.maxSpeed = ns.db.flightMinSpeed, ns.db.flightMaxSpeed
    fake.speed = 1100 + 200 * math.sin(elapsed * 1.4)
    fake.vigor = 3 + step % 3
    fake.vigorProgress = phase / 3
    -- Show each possible charge count for three seconds in the preview.
    fake.wind = (step + 3) % 4
    fake.windProgress = fake.wind < 3 and phase / 3 or 0
    fake.whirlProgress = step % 2 == 0 and 1 or phase / 3
    fake.fast = fake.speed >= 6000/7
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
local function syncHandle(key)
    local root = ns[key].root
    local enabled = ns.unlocked and ns.db[key] or false
    if enabled and not root.handle then makeHandle(root, key) end
    if root.handle then root.handle:SetShown(enabled) end
end
local function apply(key)
    -- A color-picker drag can deliver hundreds of changes. Leave the
    -- unrelated live bar and its timers alone.
    local both = not key or ns.preview or key=="flow" or key=="models"
    local flight = both or key:sub(1,6)=="flight"
    local cast = both or not flight
    if cast then
        ns.cast:Clear()
        syncHandle("cast")
        layoutCast()
    end
    if flight then
        ns.flight:Clear()
        syncHandle("flight")
        layoutFlight()
    end
    if (ns.db.hide and ns.db.cast) ~= (controlled or false) then stockBar() end
    if ns.preview then
        previewFrame(true)
    else
        if cast then refreshCast() end
        if flight then refreshFlight() end
    end
    if panel and panel:IsShown() then updatePanel() end
    if ns.SettingsChanged then ns.SettingsChanged(key) end
end

local function setPreview(enable, move)
    ns.preview, ns.unlocked = enable, enable and move or false
    if enable then
        began, cycle, drawTime = GetTime() - 0.7, nil, 0
    end
    demo:SetShown(enable)
    apply()
end

function ns.ApplySettings(key)
    if InCombatLockdown() then return end
    -- A picker can fire many callbacks during one drag. Preserve the native
    -- timers and model visibility instead of restarting both drivers.
    if key and ns.fields[key] and ns.fields[key].kind=="color" then
        local view=key:sub(1,6)=="flight" and ns.flight or ns.cast
        view:ApplyColor(key)
        if ns.SettingsChanged then ns.SettingsChanged(key) end
        return
    end
    if not ns.db.cast and not ns.db.flight then setPreview(false,false) else apply(key) end
end

local command
local labels = {
    cast = "施法条", flight = "驭空术条", hide = "隐藏系统施法条",
    models = "模型特效", gcd = "公共冷却", latency = "延迟区",
}
local function options()
    if panel then
        panel:SetShown(not panel:IsShown())
        if panel:IsShown() then updatePanel() end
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
    V.rect(panel, "BACKGROUND", nil, nil, nil, nil, 0.06, 0.06, 0.07, 0.98)
    V.outline(panel, 0, 1, 0.22, 0.22, 0.24)
    V.rect(panel, "ARTWORK", 300, 2, 0, panel:GetHeight()/2 - 2, mintR, mintG, mintB)
    V.text(panel, 16, "TOPLEFT", 16, -14):SetText("|cff0cd29fSkyCast|r   快捷设置")
    local function enter(b)
        b.plate:SetColorTexture(0.08, 0.23, 0.20, 1)
        b.label:SetTextColor(1, 1, 1)
    end
    local function leave(b)
        b.plate:SetColorTexture(0.12, 0.12, 0.13, 1)
        b.label:SetTextColor(0.90, 0.90, 0.92)
    end
    local function btn(x, y, w, title, action)
        local b = CreateFrame("Button", nil, panel)
        b:SetSize(w, 27)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
        b.plate = V.rect(b, "BACKGROUND")
        b:SetScript("OnEnter", enter)
        b:SetScript("OnLeave", leave)
        b:SetScript("OnHide", leave)
        b:SetScript("OnClick", action)
        b.label = V.text(b, 12, "CENTER")
        b.label:SetText(title)
        leave(b)
        return b.label
    end
    btn(261, 9, 27, "×", function() panel:Hide() end)
    local state, values = {}, {}
    for i, k in ipairs({"cast","flight","gcd","latency","models","hide"}) do
        local key = k
        state[k] = btn(14 + (i-1)%2 * 140, 44 + math.floor((i-1)/2) * 32,
            134, "", function() command(key) end)
    end
    local controls = {{"flow","流光强度"}, {"proc","图标发光边框"}, {"glow","图标外围粒子"},
                      {"castScale","施法条缩放"}, {"flightScale","驭空术缩放"}}
    for i, spec in ipairs(controls) do
        local k, y = spec[1], 147 + (i-1) * 32
        local intensity = intensityKeys[k]
        V.text(panel, 13, "TOPLEFT", 18, -y-7):SetText(spec[2])
        values[k] = V.text(panel, 13, "TOP", 66, -y-7)
        values[k]:SetTextColor(mintR, mintG, mintB)
        for j = -1, 1, 2 do
            local delta = j * 0.1
            btn(199 + j * 53, y, 36, j > 0 and "+" or "−", function()
                local value = math.max(intensity and 0 or 0.5, math.min(intensity and 1 or 2, ns.db[k] + delta))
                command(k:lower().." "..string.format("%.2f", value))
            end)
        end
    end
    local test = btn(14, 315, 134, "", function() command("test") end)
    local move = btn(154, 315, 134, "", function() command(ns.unlocked and "lock" or "unlock") end)
    btn(14, 347, 274, "恢复全部默认设置", function() command("reset") end)
    updatePanel = function()
        for k, text in pairs(state) do
            text:SetText(labels[k]..(ns.db[k] and "  |cff0cd29f开|r" or "  |cff9a9aa2关|r"))
        end
        for k, text in pairs(values) do text:SetFormattedText("%.0f%%", ns.db[k]*100) end
        test:SetText(ns.preview and "退出预览" or "动态预览")
        move:SetText(ns.unlocked and "锁定位置" or "拖动定位")
    end
    updatePanel()
end

local keys = {scale = "scale", castscale = "castScale", flightscale = "flightScale", flow = "flow", glow = "glow", proc = "proc"}
command = function(msg)
    if InCombatLockdown() then say("战斗结束后可调整设置。") return end
    local k, arg = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if k == "mem" then
        -- This refresh scans all addons. Never run it on login or a timer.
        if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage and C_AddOns then
            for i=1,C_AddOns.GetNumAddOns() do
                if C_AddOns.GetAddOnInfo(i)==addon then
                    UpdateAddOnMemoryUsage()
                    local used=GetAddOnMemoryUsage(i)
                    if type(used)=="number" then
                        say(string.format("当前插件内存  %.1f KB",used))
                        return
                    end
                    break
                end
            end
        end
        say("当前无法读取插件内存。")
        return
    end
    if k == "" or k == "settings" then
        if not ns.OpenSettings() then options() end
        return
    end
    if k == "quick" then options() return end
    if k == "lock" or k == "test" or k == "unlock" then
        local on = k == "unlock" or (k == "test" and not ns.preview)
        if on and not ns.db.cast and not ns.db.flight then say("请先开启至少一条状态条。") return end
        setPreview(on, k == "unlock")
        return
    end
    if labels[k] then
        ns.db[k] = not ns.db[k]
        say(labels[k]..(ns.db[k] and "已开启" or "已关闭"))
    elseif keys[k] then
        local n = tonumber(arg)
        local lo, hi = 0.5, 2
        if intensityKeys[k] then lo, hi = 0, 1 end
        if not n or n ~= n or n < lo or n > hi then say("可调范围为 "..lo.." 到 "..hi) return end
        if k == "scale" then ns.db.castScale, ns.db.flightScale = n, n
        else ns.db[keys[k]] = n end
    elseif k == "reset" then
        -- Hiding a moving handle normally commits the last mouse position.
        cancelDrag(ns.cast.root)
        cancelDrag(ns.flight.root)
        ns.Restore(defaults)
        setPreview(false, false)
        return
    else
        say("/skycast 打开设置   quick 快捷设置   test 预览   unlock 拖动   lock 锁定   flow/proc/glow 0~1   scale 0.5~2")
        return
    end
    ns.ApplySettings()
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" then
        events:UnregisterEvent("PLAYER_LOGIN")
        ns.ReadSettings()
        ns.cast = ns.NewCastView(anchor("cast", 240, 25))
        ns.flight = ns.NewFlightView(anchor("flight", 320, 27))
        layoutCast()
        layoutFlight()
        refreshCast = ns.StartCastDriver(live(ns.cast, {"Begin", "Finish", "SetLocked", "GCD"}))
        refreshFlight = ns.StartFlightDriver(live(ns.flight, {"Flight"}))
        SLASH_SKYCAST1 = "/skycast"
        SlashCmdList.SKYCAST = command
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        events:RegisterEvent("TRADE_SKILL_SHOW")
        if not ProfessionsFrame then events:RegisterEvent("ADDON_LOADED") end
        stockBar()
        ns.RegisterSettings(command)
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        queueLayout()
    elseif event == "ADDON_LOADED" or event == "TRADE_SKILL_SHOW" then
        if event == "ADDON_LOADED" then
            if name ~= "Blizzard_Professions" then return end
            events:UnregisterEvent("ADDON_LOADED")
        end
        if controlled and not InCombatLockdown() then syncProfessions(true) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if panel then panel:Hide() end
        if ns.SettingsCombat then ns.SettingsCombat(true) end
        if ns.preview then setPreview(false, false) end
    else
        stockBar()
        if ns.SettingsCombat and event=="PLAYER_REGEN_ENABLED" then ns.SettingsCombat(false) end
    end
end)
