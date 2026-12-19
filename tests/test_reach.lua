------------------------------------------------------------
-- test_reach.lua - whether a cast reaches a member (r48, #138).
--
-- The client answers nil for a raid-wide group form's range: it lands around
-- the caster and takes no target. Through r47 every question about it read
-- UNKNOWN, so groupMin counted nobody and Buff Duration's refresh and upgrade
-- never fired in game, while a stub that answered for the group form kept
-- the tests green. Engine:Reach takes the single form's range as evidence.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_reach.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local lib = H.loadLibrary()

local SNGL, GRP = H.NAME.FORT_SINGLE, H.NAME.FORT_GROUP

local function raid10()
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
    WoW.inRaid = true
    WoW.groupMembers = 10
    for i = 1, 10 do
        local nm = "Raider" .. i .. " Sur"
        WoW.raidRoster[i] = { name = nm, subgroup = math.ceil(i / 5) }
        WoW.SetUnit("raid" .. i, { name = nm, guid = "R" .. i, class = "PRIEST" })
        WoW.range["raid" .. i] = true
        WoW.SetAura("raid" .. i, GRP, 3600, 3600)
    end
end

raid10()
local rh = H.PriestUI()
rh.config.visible.shadow = false
local min, respect
rh.ui.host.groupMin = function() return min end
rh.ui.host.buffDuration = function() return respect end
rh.engine:RefreshSpells()
rh.ui:Update()
local ui, E, fort = rh.ui, rh.engine, rh.def("fort")

local function row(g)
    local n = 0
    for _, r in ipairs(ui.rows) do
        if r._active and r._def and r._def.id == "fort" then
            n = n + 1
            if n == g then return r end
        end
    end
end
local function click(r)
    H.runScript(r, "PreClick", "LeftButton")
    return r:GetAttribute("spell1"), r:GetAttribute("unit1")
end
local function holds(unit, spell, rem)
    WoW.ClearAuras(unit)
    if spell then WoW.SetAura(unit, spell, 3600, rem or 3600) end
end

------------------------------------------------------------
-- Reach, answer by answer
------------------------------------------------------------

H.eq(lib.API.SpellRange("raid2", GRP), "UNKNOWN", "the client has no range for the group form, member in reach")
H.eq(E:Reach("raid2", fort, GRP), "IN_RANGE", "the single form in range: the group form reaches them")
H.eq(E:Reach("raid2", fort, SNGL), "IN_RANGE", "the single form is asked directly")
WoW.range.raid2 = false
H.eq(E:Reach("raid2", fort, GRP), "UNKNOWN", "out of the single form's range: unknown, not out of range")
H.eq(E:Reach("raid2", fort, SNGL), "OUT_RANGE", "while the single form itself is out")
WoW.range.raid2 = nil
H.eq(E:Reach("raid2", fort, GRP), "UNKNOWN", "neither answers: unknown")

-- A client that starts answering for the group form is believed both ways.
WoW.range.raid2 = { [GRP] = false, [SNGL] = true }
H.eq(E:Reach("raid2", fort, GRP), "OUT_RANGE", "a direct no beats the single form's yes")
WoW.range.raid2 = { [GRP] = true, [SNGL] = false }
H.eq(E:Reach("raid2", fort, GRP), "IN_RANGE", "a direct yes beats the single form's no")
WoW.range.raid2 = true

H.eq(E:Reach("raid2", fort, nil), "UNKNOWN", "no spell (a disarmed button): unknown")
H.eq(E:Reach("raid2", fort, "Prayer of Spirit"), "UNKNOWN", "another def's spell gets no help from this one")
H.eq(E:Reach("raid33", fort, GRP), "UNKNOWN", "nobody there: unknown")
WoW.units.raid2.connected = false
H.eq(E:Reach("raid2", fort, GRP), "OFFLINE", "offline stays offline")
WoW.units.raid2.connected = true

fort.groupScope = "party"
H.eq(E:Reach("raid2", fort, GRP), "UNKNOWN", "a party-scope group form keeps its direct answer")
fort.groupScope = nil
local sngl = fort.sngl
fort.sngl = nil
H.eq(E:Reach("raid2", fort, GRP), "UNKNOWN", "no single form, no evidence")
fort.sngl = sngl

------------------------------------------------------------
-- The minimum (what no player could reach on r47)
------------------------------------------------------------

min = 1
holds("raid7")
ui:Update()
H.eq(E:GroupNeeders(row(1)._raidList, fort), 1, "one missing member, near: counted")
local spell, unit = click(row(2))
H.eq(spell, GRP, "a minimum of 1 is met: the click casts the group form")
H.eq(unit, "raid7", "at the missing member")

WoW.range.raid7 = false
H.eq(E:GroupNeeders(row(1)._raidList, fort), 0, "past the single form's range: not counted")
H.eq((click(row(2))), SNGL, "so the click casts the single form")
WoW.range.raid7 = true

------------------------------------------------------------
-- The aim: a confirmed member before an earlier one who may be too far
------------------------------------------------------------

min = nil
holds("raid3")
WoW.range.raid3 = false
ui:Update()
spell, unit = click(row(1))
H.eq(spell, GRP, "two missing: the group form")
H.eq(unit, "raid7", "at the one confirmed in reach, not the first in the roster")
WoW.range.raid7 = false
spell, unit = click(row(1))
H.eq(spell, GRP, "no missing member confirmed: still offered")
H.eq(unit, "raid1", "at somebody confirmed in reach: the cast covers the area around the caster, whoever it names")
for i = 1, 10 do WoW.range["raid" .. i] = nil end
spell, unit = click(row(1))
H.eq(unit, "raid3", "with nobody confirmed at all, at the first one missing")
for i = 1, 10 do WoW.range["raid" .. i] = true end
WoW.range.raid3, WoW.range.raid7 = true, true
holds("raid3", GRP)
holds("raid7", GRP)

------------------------------------------------------------
-- Buff Duration's refresh and upgrade
------------------------------------------------------------

respect = true
ui:Update()
H.eq((click(row(1))), nil, "everyone freshly buffed: quiet")
holds("raid4", GRP, 599)
spell, unit = click(row(1))
H.eq(spell, GRP, "under ten minutes: the refresh fires")
H.eq(unit, "raid4", "at the member running out")
WoW.range.raid4 = false
H.eq((click(row(1))), nil, "but not for one who may be out of reach: it would be offered forever")
WoW.range.raid4 = true

fort.grpDuration = 7200
for i = 1, 10 do holds("raid" .. i, SNGL, 3000 - i) end
spell, unit = click(row(1))
H.eq(spell, GRP, "everyone on the shorter single form: the upgrade fires")
H.eq(unit, "raid10", "at the least time left")
WoW.range.raid10 = false
local _, next_ = click(row(1))
H.eq(next_, "raid9", "in reach only")
WoW.range.raid10 = true
fort.grpDuration = nil
for i = 1, 10 do holds("raid" .. i, GRP) end
respect = nil

------------------------------------------------------------
-- The popover's range mark
------------------------------------------------------------

ui:Update()
ui:RowEnter(row(1))
local pr = ui.popRows[1]
H.eq(pr:GetAttribute("spell1"), GRP, "the popover's button casts the group form")
H.eq(pr.rangeTxt:GetText(), "R", "in reach: R, where r47 showed '?' for everyone")
WoW.range[pr._unit] = false
ui:RefreshTimers()
H.eq(pr.rangeTxt:GetText(), "?", "past the single form's range: unknown")
WoW.range[pr._unit] = true
WoW.inCombat = true
ui:RefreshTimers()
H.eq(pr.rangeTxt:GetText(), "R", "the same in combat, from the spell the button carries")
WoW.inCombat = false

H.done("test_reach")
