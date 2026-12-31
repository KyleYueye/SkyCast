local _, ns = ...

-- Skyriding uses shared spell charges on Midnight. No dependency on an
-- EncounterBar widget ID, action slot, translated spell name, or mount type.
local SURGE, ASCENT, WIND = 372608, 372610, 425782
local WHIRL = 361584
local SPEED_UNIT = 100 / 7 -- yards per second -> percent of running speed
local FAST_SPEED = 60 * SPEED_UNIT -- visual transition only, independent of auras
local RECHECK = 1 -- seconds between missed-event checks while ticking
local min, max = math.min, math.max
local isSecret, canRead = issecretvalue, canaccesstable
local cdRestricted = C_Secrets and C_Secrets.ShouldSpellCooldownBeSecret

-- A readable response can still contain individual secret fields. Always
-- check before indexing, branching on, or doing arithmetic with a result.
local function public(value)
    if isSecret and isSecret(value) then return nil end
    if canRead and type(value) == "table" and not canRead(value) then return nil end
    return value
end

local function number(value)
    value = public(value)
    if type(value) == "number" then return value end
    return nil
end

local function restricted(id)
    return cdRestricted and public(cdRestricted(id)) ~= false
end

-- Never keep an API response table. Only these public fields and at most one
-- native duration object per resource survive a sample.
local function clear(c)
    c.id, c.count, c.cap, c.ready = nil, nil, nil, nil
    c.start, c.duration, c.timer = nil, nil, nil
end

local function charges(c, id, defaultCap)
    clear(c)
    if restricted(id) then return end
    local record = C_Spell.GetSpellCharges(id)
    -- Check for a spell override only when the base record is absent,
    -- never for a restricted charge value.
    if id == WIND and not (isSecret and isSecret(record)) and record == nil and C_Spell.GetOverrideSpell then
        local override = number(C_Spell.GetOverrideSpell(id))
        if override and override > 0 and override ~= id then
            return charges(c, override, defaultCap)
        end
    end
    local info = public(record)
    if not info then return end
    local n, cap = number(info.currentCharges), number(info.maxCharges)
    cap = cap or defaultCap
    if not n or not cap or cap <= 0 or n < 0 or n > cap then return end
    c.id, c.count, c.cap = id, n, cap
    if n < cap and public(info.isActive) ~= false then
        local start, duration = number(info.cooldownStartTime), number(info.cooldownDuration)
        if start and start > 0 and duration and duration > 0 then
            -- Let the client account for changing recharge rates in flight.
            local timer = C_Spell.GetSpellChargeDuration and public(C_Spell.GetSpellChargeDuration(id))
            c.start, c.duration = start, duration
            if timer and timer.GetElapsedPercent then c.timer = timer end
        end
    end
end

-- One non-charge ability. A full dot means ready. Never infer readiness
-- from unreadable data, or draw another ability's global cooldown here.
local function readWhirl(c)
    clear(c)
    if restricted(WHIRL) then return end
    local cd = public(C_Spell.GetSpellCooldown(WHIRL))
    if not cd or public(cd.isEnabled) == false then return end
    c.id = WHIRL
    if public(cd.isActive) == false then c.ready = true return end
    local start, duration = number(cd.startTime), number(cd.duration)
    if not start or not duration then return end
    -- The spell's own cooldown is much longer than the global cooldown.
    -- Older clients cannot reliably identify the GCD between events.
    if start <= 0 or duration <= 2 then c.ready = true return end
    local timer = C_Spell.GetSpellCooldownDuration and public(C_Spell.GetSpellCooldownDuration(WHIRL, true))
    if timer and timer.GetElapsedPercent then
        if timer.IsZero and public(timer:IsZero()) == true then c.ready = true return end
        c.timer = timer
    end
    c.start, c.duration = start, duration
end

local function progress(c, now)
    if c.ready then return 1 end
    if not c.start then return end
    local p
    if c.timer then
        local timer = public(c.timer)
        p = timer and number(timer:GetElapsedPercent())
        if not p then
            -- A restricted timer cannot be replaced by a stale public clock.
            c.timer, c.start, c.duration = nil, nil, nil
            return
        end
    else
        p = (now - c.start) / c.duration
    end
    return min(1, max(0, p))
end

function ns.StartFlightDriver(view)
    local driver = CreateFrame("Frame")
    local vigor, wind, whirl, state = {}, {}, {}, {}
    local checkCharges, checkWhirl = 0, 0
    local elapsed, interval = 0, 0
    local pendingMove = false
    local tick, ticking, watchingCharges, watchingWhirl
    local function idle()
        clear(vigor)
        clear(wind)
        clear(whirl)
        pendingMove = false
        checkCharges, checkWhirl = 0, 0
        state.visible, state.fast, state.speed = false, false, 0
        state.minSpeed, state.maxSpeed = 0, 100 * SPEED_UNIT
        state.vigor, state.vigorMax, state.vigorProgress, state.vigorKnown = 0, 6, 0, false
        state.wind, state.windMax, state.windProgress, state.windKnown = 0, 3, 0, false
        state.whirlKnown, state.whirlProgress = false, 0
    end

    -- nil is an explicit resync (login, options, preview exit), false a speed
    -- tick. Charge and cooldown events each update just their own records.
    local function refresh(event)
        local flying, canGlide, speed = C_PlayerInfo.GetGlidingInfo()
        local db = ns.db
        local air = public(flying) == true
        local active = (not db or db.flight) and (public(canGlide) == true or air)
        if active ~= state.visible then
            if active then driver:RegisterEvent("PLAYER_STARTED_MOVING")
            else driver:UnregisterEvent("PLAYER_STARTED_MOVING") end
        end
        local showVigor = active and (not db or db.flightVigor ~= false)
        local showWind = active and (not db or db.flightWind ~= false)
        local showWhirl = active and (not db or db.flightWhirl ~= false)
        local showCharges = showVigor or showWind
        if watchingCharges ~= showCharges then
            if showCharges then driver:RegisterEvent("SPELL_UPDATE_CHARGES")
            else driver:UnregisterEvent("SPELL_UPDATE_CHARGES") end
            watchingCharges = showCharges
        end
        if watchingWhirl ~= showWhirl then
            if showWhirl then driver:RegisterEvent("SPELL_UPDATE_COOLDOWN")
            else driver:UnregisterEvent("SPELL_UPDATE_COOLDOWN") end
            watchingWhirl = showWhirl
        end
        -- Spell and combat events can arrive before movement is reflected in
        -- the speed sample. Preserve the first scheduled tick across them.
        if not pendingMove or event == false then elapsed = 0 end
        local poll = false
        if active then
            local now = GetTime()
            local all = not state.visible or (event ~= false and event ~= "SPELL_UPDATE_CHARGES"
                and event ~= "SPELL_UPDATE_COOLDOWN")
            local chargeUpdate = all or event == "SPELL_UPDATE_CHARGES" or now >= checkCharges
            local whirlUpdate = all or event == "SPELL_UPDATE_COOLDOWN" or now >= checkWhirl
            if chargeUpdate then checkCharges = now + RECHECK end
            if whirlUpdate then checkWhirl = now + RECHECK end

            -- Check access even between events. An override also depends on
            -- the base spell remaining readable.
            if not showVigor then clear(vigor)
            elseif chargeUpdate or (vigor.id and restricted(vigor.id)) then
                charges(vigor, SURGE)
                if not vigor.id then charges(vigor, ASCENT) end
            end
            if not showWind then clear(wind)
            elseif chargeUpdate or (wind.id and (restricted(wind.id) or (wind.id ~= WIND and restricted(WIND)))) then
                charges(wind, WIND, 3)
            end
            if not showWhirl then clear(whirl)
            elseif whirlUpdate or (whirl.id and restricted(WHIRL)) then readWhirl(whirl) end

            local current = number(speed)
            state.visible, state.speed = true, max(0, (current or 0) * SPEED_UNIT)
            state.minSpeed = db and db.flightMinSpeed or 0
            state.maxSpeed = db and db.flightMaxSpeed or 100 * SPEED_UNIT
            state.fast = state.speed >= FAST_SPEED
            state.vigorKnown, state.windKnown = vigor.count ~= nil, wind.count ~= nil
            state.vigor, state.vigorMax = vigor.count or 0, vigor.cap or 6
            state.wind, state.windMax = wind.count or 0, wind.cap or 3
            local vp, wp, cp = progress(vigor, now) or 0, progress(wind, now) or 0, progress(whirl, now)
            -- Validate a newly completed charge on the next tick if the
            -- event was lost. A stale completed clock won't cause a loop.
            if not chargeUpdate and ((vp == 1 and state.vigorProgress < 1)
                or (wp == 1 and state.windProgress < 1)) then checkCharges = 0 end
            state.vigorProgress, state.windProgress = vp, wp
            state.whirlKnown, state.whirlProgress = cp ~= nil, cp or 0
            interval = air and 0.05 or 0.15
            if event == "PLAYER_STARTED_MOVING" then pendingMove = true end
            if event == false or air or (current and current > 0) then pendingMove = false end
            poll = air or current ~= 0 or pendingMove
                or (showVigor and state.vigor < state.vigorMax)
                or (showWind and state.wind < state.windMax) or (showWhirl and cp ~= 1)
        elseif state.visible then
            idle()
        end
        if poll ~= ticking then
            driver:SetScript("OnUpdate", poll and tick or nil)
            ticking = poll
        end
        view:Flight(state)
    end
    tick = function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= interval then refresh(false) end
    end
    driver:SetScript("OnEvent", function(_, event) refresh(event) end)
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    driver:RegisterEvent("PLAYER_CAN_GLIDE_CHANGED")
    driver:RegisterEvent("PLAYER_IS_GLIDING_CHANGED")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    idle()
    refresh()
    return refresh
end
