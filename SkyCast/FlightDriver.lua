local _, ns = ...

-- Skyriding uses shared spell charges on Midnight. No dependency on an
-- EncounterBar widget ID, action slot, translated spell name, or mount type.
local SURGE, ASCENT, WIND = 372608, 372610, 425782
local THRILL, SKIM, STATIC = 377234, 404184, 418590
local WHIRL, LOCK, LOCK_AURA = 361584, 374990, 375585
local SPEED_UNIT = 100 / 7 -- yards per second -> percent of running speed
local ASCENT_TIME = 3
local min, max = math.min, math.max
local isSecret, canRead = issecretvalue, canaccesstable
local auraRestricted = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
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

local function aura(id)
    if auraRestricted and public(auraRestricted(id)) ~= false then return nil, false end
    local data = C_UnitAuras.GetPlayerAuraBySpellID(id)
    if isSecret and isSecret(data) then return nil, false end
    if data and canRead and not canRead(data) then return nil, false end
    return data, true
end

local function charges(id, now)
    if cdRestricted and public(cdRestricted(id)) ~= false then return end
    local info = public(C_Spell.GetSpellCharges(id))
    if not info then return end
    local n, cap = number(info.currentCharges), number(info.maxCharges)
    if not n or not cap or cap <= 0 then return end
    local fraction = 0
    if n < cap and public(info.isActive) ~= false then
        local start, duration = number(info.cooldownStartTime), number(info.cooldownDuration)
        if start and start > 0 and duration and duration > 0 then
            -- Let the client account for changing recharge rates in flight.
            local timer = C_Spell.GetSpellChargeDuration and public(C_Spell.GetSpellChargeDuration(id))
            if timer and timer.GetElapsedPercent then
                fraction = number(timer:GetElapsedPercent()) or 0
            else
                fraction = (now - start) / duration
            end
        end
    end
    return n, cap, min(1, max(0, fraction))
end

local function cooldown(id, now)
    if cdRestricted and public(cdRestricted(id)) ~= false then return end
    local info = public(C_Spell.GetSpellCooldown(id))
    if not info or public(info.isEnabled) == false or public(info.isOnGCD) == true then return end
    local start, duration = number(info.startTime), number(info.duration)
    -- Both abilities have long cooldowns. Older builds omit isOnGCD.
    if not start or start <= 0 or not duration or duration <= 2 then return end
    local left = start + duration - now
    if left > 0 then return min(duration, left), duration end
end

local function readFlight(state, speed, now, ascentEnd)
    state.speed = max(0, speed * SPEED_UNIT)
    state.fast = aura(THRILL) ~= nil
    state.ground = aura(SKIM) ~= nil
    local static, readable = aura(STATIC)
    local stacks = static and number(static.applications)
    state.rushKnown = readable and (not static or stacks ~= nil)
    state.rush = min(state.rushMax, max(0, stacks or 0))

    local n, cap, progress = charges(SURGE, now)
    if not n then n, cap, progress = charges(ASCENT, now) end
    state.vigorKnown = n ~= nil
    state.vigor, state.vigorMax, state.vigorProgress = n or 0, cap or 6, progress or 0
    n, cap, progress = charges(WIND, now)
    state.windKnown = n ~= nil
    state.wind, state.windMax, state.windProgress = n or 0, cap or 3, progress or 0

    state.ascentLeft, state.ascentTotal = nil, nil
    if ascentEnd > now then
        state.ascentLeft, state.ascentTotal = ascentEnd - now, ASCENT_TIME
    end
    state.whirlLeft, state.whirlTotal = cooldown(WHIRL, now)
    local lock = aura(LOCK_AURA)
    state.lockActive = lock ~= nil
    state.lockLeft, state.lockTotal = nil, nil
    if lock then
        local expires, duration = number(lock.expirationTime), number(lock.duration)
        if expires and expires > now and duration and duration > 0 then
            state.lockLeft, state.lockTotal = min(duration, expires - now), duration
        end
    else
        state.lockLeft, state.lockTotal = cooldown(LOCK, now)
    end
end

function ns.StartFlightDriver(view)
    local driver = CreateFrame("Frame")
    local function idle()
        return {
            visible = false, speed = 0, minSpeed = 20 * SPEED_UNIT, maxSpeed = 100 * SPEED_UNIT,
            fast = false, ground = false, lockActive = false,
            vigor = 0, vigorMax = 6, vigorProgress = 0, vigorKnown = false,
            wind = 0, windMax = 3, windProgress = 0, windKnown = false,
            rush = 0, rushMax = 10, rushKnown = false,
        }
    end
    local state = idle()
    local elapsed, interval, ascentEnd = 0, 0, 0
    local tick
    local function refresh()
        local flying, canGlide, speed = C_PlayerInfo.GetGlidingInfo()
        local active = (not ns.db or ns.db.flight) and (public(canGlide) == true or public(flying) == true)
        if active ~= state.visible then
            state.visible = active
            if active then
                driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
                driver:SetScript("OnUpdate", tick)
            else
                driver:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
                driver:SetScript("OnUpdate", nil)
                state = idle()
                ascentEnd = 0
            end
        end
        elapsed = 0
        if active then
            readFlight(state, number(speed) or 0, GetTime(), ascentEnd)
            interval = public(flying) == true and 0.05 or 0.15
        end
        view:Flight(state)
    end
    tick = function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= interval then refresh() end
    end
    driver:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if public(unit) ~= "player" or number(spellID) ~= ASCENT then return end
            ascentEnd = GetTime() + ASCENT_TIME
        end
        refresh()
    end)
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    driver:RegisterEvent("PLAYER_CAN_GLIDE_CHANGED")
    driver:RegisterEvent("PLAYER_IS_GLIDING_CHANGED")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    refresh()
    return refresh
end
