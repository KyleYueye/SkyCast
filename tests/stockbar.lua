-- Ownership, layout changes and load order. The runtime also works without EUI.
local sim = dofile("tests/wow.lua")
local bar = PlayerCastingBarFrame
local pet = CreateFrame("Frame", "PetCastingBarFrame", UIParent)
local edit = CreateFrame("Frame", "EditModeManagerFrame", UIParent)
edit:Hide()
bar.Selection = CreateFrame("Frame", nil, bar)
bar.Selection:EnableMouse(true)
bar.Selection:SetAlpha(0.7)
bar:SetAlpha(0.63)
bar:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
pet:RegisterUnitEvent("UNIT_SPELLCAST_START", "pet")
local setParent = bar.SetParent
local writes = 0
function bar:SetParent(parent)
    assert(not sim.combat and not edit:IsShown(), "parent changed while locked")
    writes = writes + 1
    setParent(self, parent)
end
local layout = CreateFrame("Frame", nil, UIParent)
local function blizzardLayout()
    -- Simulate a Blizzard update, bypassing the guard on addon writes.
    setParent(bar, layout)
    sim.fire("EDIT_MODE_LAYOUTS_UPDATED")
    sim.tick(0.05)
end
ProfessionsFrame = CreateFrame("Frame", nil, UIParent)
local craft = CreateFrame("Frame", nil, ProfessionsFrame)
local order = CreateFrame("Frame", nil, ProfessionsFrame)
ProfessionsFrame.CraftingPage = { OverlayCastBarAnchor = craft }
ProfessionsFrame.OrdersPage = { OrderView = { OverlayCastBarAnchor = order } }
order:Hide()  -- already hidden by another addon
if setupEui then setupEui("EllesmereUI") end
local ns = {}
SkyCastDB = {hide=false}
for _,name in ipairs({"Visuals","Config","CastView","FlightView","CastDriver","FlightDriver","Settings","Core"}) do
    assert(loadfile((source_path or "SkyCast/")..name..".lua"))("SkyCast",ns)
end
sim.fire("PLAYER_LOGIN")
sim.fire("PLAYER_ENTERING_WORLD")
local cmd = SlashCmdList.SKYCAST
assert(bar:IsVisible() and craft:IsVisible() and writes==0)
cmd("hide")
assert(not bar:IsVisible() and not craft:IsVisible() and not order:IsVisible())
bar:Hide()
bar:Show()
assert(not bar:IsVisible() and bar:GetAlpha()==0.63)
local parked = bar:GetParent()
bar:SetParent(layout)
sim.tick(0.05)
assert(bar:GetParent()==parked, "external reparent was not corrected")
edit:Show()
blizzardLayout()
assert(bar:GetParent()==layout)
edit:Hide()
sim.tick(0.05)
assert(bar:GetParent()==parked, "missed edit mode exit")
sim.combat = true
sim.fire("PLAYER_REGEN_DISABLED")
blizzardLayout()
assert(bar:GetParent()==layout)
sim.combat = false
sim.fire("PLAYER_REGEN_ENABLED")
assert(bar:GetParent()==parked, "missed end of combat")
bar:SetParent(layout)
cmd("hide")
sim.tick(0.05)
assert(bar:GetParent()==layout and bar:IsVisible(), "stale update reclaimed the released frame")
assert(craft:IsVisible() and not order:IsShown(), "lost original anchor visibility")
assert(bar.Selection:GetAlpha()==0.7 and bar.Selection:IsMouseEnabled())
cmd("hide")
if setupEui then
    assert(parked==EllesmereUI._playerCastBarHiddenParent)
    EllesmereUI.SetPlayerCastBarSuppressed("ResourceBars",true)
    cmd("cast")
    assert(not bar:IsVisible() and not EllesmereUI._playerCastBarSuppressors.SkyCast)
    EllesmereUI.SetPlayerCastBarSuppressed("ResourceBars",false)
    assert(bar:IsVisible())
else
    local foreign=CreateFrame("Frame")
    foreign:Hide()
    bar:SetParent(foreign)
    sim.tick(0.05)
    cmd("cast")
    assert(bar:GetParent()==foreign, "another addon's hidden parent was lost")
    bar:SetParent(layout)
end
cmd("cast")
assert(not bar:IsVisible() and bar:GetParent()==parked)
assert(bar:IsEventRegistered("UNIT_SPELLCAST_START") and pet:IsEventRegistered("UNIT_SPELLCAST_START"))
local count, changes = #sim.frames, writes
sim.tick(2)
assert(writes==changes and #sim.frames==count, "unexpected idle work")
for i=1,20 do cmd("hide") cmd("hide") end
assert(#sim.frames==count and bar:GetParent()==parked)
print("PASS original state, ownership, edit mode, combat, queued release and 20 toggles", setupEui and "EUI" or "standalone")
