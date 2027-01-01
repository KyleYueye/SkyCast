-- Lua 5.1, from the repository root. Exercise the actual SkyCast driver
-- and settings against a simulated handoff between Blizzard's two bars.
local sim = dofile("tests/wow.lua")
SkyCastDB = nil
local ns = {}
local player = PlayerCastingBarFrame
local pet = CreateFrame("StatusBar", "PetCastingBarFrame", UIParent)
local overlay = CreateFrame("StatusBar", "OverlayPlayerCastingBarFrame", UIParent)
local other = CreateFrame("Frame", nil, UIParent)
player.showCastbar = true
player:Hide()
overlay:Hide()
pet:SetAlpha(0.8)
pet:RegisterUnitEvent("UNIT_SPELLCAST_START", "pet")

function player:SetAndUpdateShowCastbar(enabled)
    self.showCastbar = enabled
    self:SetShown(enabled and sim.cast ~= nil)
end
function overlay:StartReplacingPlayerBarAt(anchor)
    player:SetAndUpdateShowCastbar(false)
    self:SetParent(anchor)
    self:Show()
end
function overlay:EndReplacingPlayerBar()
    self:Hide()
    self:SetParent(UIParent)
    player:SetAndUpdateShowCastbar(true)
end
player:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
player:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
player:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
player:SetScript("OnEvent", function(self, event)
    self:SetShown(event == "UNIT_SPELLCAST_START" and self.showCastbar)
end)
for _, file in ipairs({"Visuals", "Config", "CastView", "FlightView", "CastDriver",
                       "FlightDriver", "Settings", "Core"}) do
    assert(loadfile((source_path or "SkyCast/") .. file .. ".lua"))("SkyCast", ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD", true, false)
local db, cmd = ns.db, SlashCmdList.SKYCAST
assert(not ProfessionsFrame and db.cast and db.hide, "professions should load after login")

-- Check what can actually be seen, not which bar or parent was hidden.
local function visible(frame)
    if not frame:IsVisible() then return false end
    while frame do
        if frame:GetAlpha() == 0 then return false end
        frame = frame:GetParent()
    end
    return true
end
local function checkPet()
    assert(visible(pet) and pet:GetAlpha() == 0.8 and pet:GetParent() == UIParent
        and pet:IsEventRegistered("UNIT_SPELLCAST_START"), "pet bar was affected")
end
local sequence = 0
local function start(trade)
    sequence = sequence + 1
    local at = GetTime()
    local c = {kind="cast", name=trade and "Craft" or "Heal", trade=trade, locked=false,
        id=trade and 12345 or 2061, icon=135907, guid="cast" .. sequence, barID=sequence,
        startMS=at*1000, endMS=(at+2)*1000, duration=sim.timer(at, 2)}
    sim.cast = c
    assert(select(6, UnitCastingInfo("player")) == trade, "fixture lost the trade skill flag")
    if trade then sim.fire("TRADE_SKILL_CRAFT_BEGIN", c.id) end
    sim.fire("UNIT_SPELLCAST_START", "player", c.guid, c.id, c.barID)
    sim.tick(0.05)
    assert(visible(ns.cast.bar) == db.cast, "custom cast visibility")
    if db.cast then
        assert(ns.cast.kind == "cast" and ns.cast.bar.props.Timer[1] == c.duration,
            "craft timer missing or reused from the previous cast")
    end
    checkPet()
end
local function stop(cancel)
    local c = assert(sim.cast)
    sim.cast = nil
    if cancel then
        sim.fire("UNIT_SPELLCAST_INTERRUPTED", "player", c.guid, c.id, nil, c.barID)
    else
        sim.fire("UNIT_SPELLCAST_STOP", "player", c.guid, c.id, c.barID)
    end
    assert(not visible(ns.cast.bar), "custom cast still visible after stop")
end
local function ordinary(context)
    start(false)
    assert(visible(player) == not (db.cast and db.hide), context .. " normal player bar")
    assert(not visible(overlay), context .. " overlay leaked after replacement ended")
    stop()
end
ordinary("before professions load")

ProfessionsFrame = CreateFrame("Frame", nil, UIParent)
local professions = ProfessionsFrame
professions:Hide()
professions.CraftingPage = CreateFrame("Frame", nil, professions)
professions.OrdersPage = CreateFrame("Frame", nil, professions)
professions.OrdersPage.OrderView = CreateFrame("Frame", nil, professions.OrdersPage)
local crafting, orders = professions.CraftingPage, professions.OrdersPage.OrderView
for _, page in ipairs({crafting, orders}) do
    page.OverlayCastBarAnchor = CreateFrame("Frame", nil, page)
    page.sibling = CreateFrame("Button", nil, page)
end
sim.fire("ADDON_LOADED", "Blizzard_Professions")
local function open(page)
    crafting:SetShown(page == crafting)
    professions.OrdersPage:SetShown(page == orders)
    professions:Show()
    sim.fire("TRADE_SKILL_SHOW")
    sim.tick(0.05)
    overlay:StartReplacingPlayerBarAt(page.OverlayCastBarAnchor)
end
local function checkCraft(page, context)
    sim.tick(0.05)
    assert(visible(professions) and visible(page) and visible(page.sibling), context .. " hid profession UI")
    assert(visible(ns.cast.bar) == db.cast, context .. " wrong custom bar state")
    assert(visible(overlay) == not (db.cast and db.hide), context .. " wrong profession overlay visibility")
    assert(not visible(player), context .. " ordinary player bar during replacement")
    checkPet()
end
local function close()
    overlay:EndReplacingPlayerBar()
    sim.fire("UPDATE_TRADESKILL_CAST_STOPPED")
    professions:Hide()
    sim.fire("TRADE_SKILL_CLOSE")
    sim.tick(0.05)
    assert(not visible(overlay) and not visible(ns.cast.bar))
end

-- The profession anchor stays in use across a batch. The native overlay
-- may show itself again for each item, even with the same parent.
open(crafting)
for i = 1, 3 do
    if i > 1 then overlay:Show() end
    start(true)
    checkCraft(crafting, "batch item " .. i)
    stop(i == 3)
    overlay:Hide()
end
close()
ordinary("after interrupted batch")
open(orders)
start(true)
checkCraft(orders, "crafting order")
stop()
close()
ordinary("after order")

-- A window may be dismissed before the spell's STOP or INTERRUPTED
-- event. EndReplacingPlayerBar can try to show the ordinary bar at once.
open(crafting)
start(true)
checkCraft(crafting, "before early close")
overlay:EndReplacingPlayerBar()
professions:Hide()
sim.fire("TRADE_SKILL_CLOSE")
sim.tick(0.05)
assert(visible(ns.cast.bar) and not visible(player) and not visible(overlay),
    "closing the profession window exposed the ordinary bar during an active craft")
stop(true)
sim.fire("UPDATE_TRADESKILL_CAST_STOPPED")
ordinary("after early close")

-- The same overlay is also used by unrelated UI. It must still work
-- after leaving professions, including while the normal bar is suppressed.
overlay:StartReplacingPlayerBarAt(other)
start(false)
assert(visible(other) and visible(overlay) and overlay:GetParent() == other,
    "non-profession overlay suppressed")
stop()
overlay:EndReplacingPlayerBar()
ordinary("after unrelated overlay")

for _, key in ipairs({"hide", "cast"}) do
    open(crafting)
    start(true)
    checkCraft(crafting, key .. " enabled")
    cmd(key)
    assert(not db[key])
    checkCraft(crafting, key .. " off mid-craft")
    stop()
    close()
    ordinary(key .. " released")
    open(orders)
    start(true)
    checkCraft(orders, key .. " off before order")
    cmd(key)
    assert(db[key])
    checkCraft(orders, key .. " re-enabled mid-order")
    stop(true)
    close()
    ordinary(key .. " restored")
end
print("PASS delayed profession load, repeated crafts, cancellation, orders, early close, player bar handoff, switches, pet and unrelated overlays")
