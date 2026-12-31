-- Player only. Numeric fallbacks use milliseconds for casts, seconds for the GCD.
local _, ns = ...
local GCD_SPELL = 61304
local secret = issecretvalue or function() return false end

local function public(value)
    if secret(value) then return nil end
    return value
end

local function present(value)
    return secret(value) or value ~= nil
end

local starts = {
    UNIT_SPELLCAST_START = "cast",
    UNIT_SPELLCAST_CHANNEL_START = "channel",
    UNIT_SPELLCAST_EMPOWER_START = "empower",
}
local updates = {
    UNIT_SPELLCAST_DELAYED = "cast",
    UNIT_SPELLCAST_CHANNEL_UPDATE = "channel",
    UNIT_SPELLCAST_EMPOWER_UPDATE = "empower",
}
local stops = {
    UNIT_SPELLCAST_STOP = "cast",
    UNIT_SPELLCAST_CHANNEL_STOP = "channel",
    UNIT_SPELLCAST_EMPOWER_STOP = "empower",
}

function ns.StartCastDriver(view)
    local frame = CreateFrame("Frame")
    local kind, barID, guid, castCheck, castEnd
    local gcdCheck, gcdEnd, legacyClock, legacyPending

    local function finish(success)
        if not kind then return end
        kind, barID, guid, castCheck, castEnd = nil, nil, nil, nil, nil
        view:Finish(success)
    end

    local function readCast(hint, eventGUID, eventID)
        if ns.db and not ns.db.cast then return false end
        local name, label, icon, startMS, endMS, trade, castGUID, locked, spell, id
        local mode, timer, empowered, stages
        if hint == nil or hint == "cast" then
            name, label, icon, startMS, endMS, trade, castGUID, locked, spell, id =
                UnitCastingInfo("player")
            if present(name) then
                mode = "cast"
                timer = UnitCastingDuration("player")
            end
        end
        if not mode and hint ~= "cast" then
            name, label, icon, startMS, endMS, trade, locked, spell, empowered, stages, id =
                UnitChannelInfo("player")
            if present(name) then
                if public(empowered) or hint == "empower" or (public(stages) or 0) > 0 then
                    mode = "empower"
                    timer = UnitEmpoweredChannelDuration("player", true)
                    -- The ordinary channel endpoint omits the max-rank hold.
                    local hold = public(GetUnitEmpowerHoldAtMaxTime("player"))
                    if public(endMS) and hold and hold > 0 then endMS = endMS + hold end
                else
                    mode = "channel"
                    timer = UnitChannelDuration("player")
                end
            end
        end
        if not mode then return false end

        -- castBarID is explicitly NeverSecret in both the query and the events.
        -- The player's cast GUID is a fallback when the optional ID is absent.
        kind, barID = mode, public(id) or public(eventID)
        guid = public(castGUID) or public(eventGUID)
        local ends = public(endMS)
        castEnd = ends and ends / 1000
        castCheck = castEnd and (castEnd + 0.10) or (GetTime() + 0.25)
        view:Begin(mode, name, icon, spell, timer, public(startMS), ends, locked, public(stages))
        frame:Show()
        return true
    end

    local function matches(eventID, eventGUID)
        local id = public(eventID)
        if id and barID then return id == barID end
        local g = public(eventGUID)
        if g and guid then return g == guid end
        return nil
    end

    local function stillCasting()
        if kind == "cast" then return present((UnitCastingInfo("player"))) end
        return present((UnitChannelInfo("player")))
    end

    local function clearGCD(force)
        if not gcdCheck and not force then return end
        gcdCheck, gcdEnd, legacyPending = nil, nil, false
        view:GCD(nil, nil, nil, false)
    end

    -- In early 12.0 a protected GCD has neither readable times nor isActive.
    -- Let the client deliver the completion event, without reading the timer.
    local function watchLegacyGCD(timer)
        if not legacyClock then
            legacyClock = CreateFrame("Cooldown", nil, UIParent)
            legacyClock:SetSize(1, 1)
            legacyClock:SetPoint("CENTER")
            legacyClock:SetAlpha(0)
            legacyClock:SetScript("OnCooldownDone", function()
                -- A newer GCD may have a public activity flag but no readable end.
                if legacyPending then clearGCD() end
            end)
        end
        if legacyClock.SetCooldownFromDurationObject then
            legacyClock:SetCooldownFromDurationObject(timer, true)
        end
    end

    local function readGCD(force, cooldownEvent)
        if ns.db and (not ns.db.cast or not ns.db.gcd) then return clearGCD(force) end
        local cd = C_Spell.GetSpellCooldown(GCD_SPELL)
        if not cd then return clearGCD(force) end
        local start, length = public(cd.startTime), public(cd.duration)
        local active = public(cd.isActive)
        local legacy = active == nil
        local now = GetTime()
        local ends = start and length and start + length
        if ends then
            active = active ~= false and start > 0 and length > 0 and ends > now
        elseif active == nil and cooldownEvent then
            -- Early 12.0 lacks isActive. isOnGCD is valid on this event only.
            active = public(cd.isOnGCD)
        end
        if active == false then return clearGCD(force) end
        if active == nil then return end
        if not force and ends and ends == gcdEnd then return end

        local timer = C_Spell.GetSpellCooldownDuration(GCD_SPELL)
        if not present(timer) and not ends then return clearGCD(force) end
        gcdEnd = ends
        legacyPending = not ends and legacy
        gcdCheck = ends or (now + (legacy and 2.5 or 0.05))
        view:GCD(timer, start, length, true)
        if legacyPending then watchLegacyGCD(timer) end
        frame:Show()
    end

    -- Only runs during an active timer. Normally STOP handles the cast; this
    -- catches lost events on loading screens and GCDs with no final update.
    frame:SetScript("OnUpdate", function(self)
        local now = GetTime()
        if castCheck and now >= castCheck then
            local deadline = castEnd and castEnd + 0.10
            if (not deadline or now < deadline) and stillCasting() then
                castCheck = deadline or now + 0.25
            else
                finish(true)
            end
        end
        if gcdCheck and now >= gcdCheck then
            if gcdEnd then
                clearGCD()
            else
                -- Secret clocks stay in the timer widget. Only use Blizzard's
                -- public activity flag to retire the display.
                local cd = C_Spell.GetSpellCooldown(GCD_SPELL)
                if cd and public(cd.isActive) then gcdCheck = now + 0.05
                else clearGCD() end
            end
        end
        if not castCheck and not gcdCheck then self:Hide() end
    end)

    local function refresh()
        if not readCast() then finish(false) end
        readGCD(true)
    end

    frame:SetScript("OnEvent", function(_, event, unit, eventGUID, spell, a, b, c)
        if event == "PLAYER_ENTERING_WORLD" then
            refresh()
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            readGCD(false, true)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            -- Instant spells have no START. Channels succeed before they end.
            readGCD()
        elseif starts[event] then
            readCast(starts[event], eventGUID, a)
            readGCD()
        elseif updates[event] then
            if not kind or matches(a, eventGUID) ~= false then
                readCast(updates[event], eventGUID, a)
            end
        elseif event == "UNIT_SPELLCAST_INTERRUPTIBLE" or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
            if kind then view:SetLocked(event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE") end
        elseif kind then
            if stops[event] and stops[event] ~= kind then return end
            -- After (unit, GUID, spell), STOP has (id), CHANNEL_STOP and
            -- INTERRUPTED have (interrupter, id), EMPOWER_STOP has (complete,
            -- interrupter, id). Never compare a restricted interrupter GUID.
            local id, success = a, event == "UNIT_SPELLCAST_STOP"
            if event == "UNIT_SPELLCAST_CHANNEL_STOP" then
                id, success = b, not present(a)
            elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
                id, success = c, public(a) == true and not present(b)
            elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
                id = b
            end
            local match = matches(id, eventGUID)
            if match == false then return end
            if match == nil then
                -- A failed queued instant or a late STOP with no readable
                -- identity must not retire a newer cast. Allow one short
                -- recheck if the game still reports a spell during STOP.
                if not stops[event] then return end
                if stillCasting() then
                    castCheck = math.min(castCheck, GetTime() + 0.05)
                    return
                end
            end
            finish(success)
            readGCD()
        end
    end)

    frame:Hide()
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    for event in pairs(starts) do frame:RegisterUnitEvent(event, "player") end
    for event in pairs(updates) do frame:RegisterUnitEvent(event, "player") end
    for event in pairs(stops) do frame:RegisterUnitEvent(event, "player") end
    frame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTIBLE", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    refresh()
    return refresh
end
