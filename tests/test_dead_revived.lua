------------------------------------------------------------
-- test_dead_revived.lua - who is dead, and who was revived and needs the buff
-- again (r53, #166).
--
-- The row counted a dead member and a living one without the buff alike, so
-- nothing changed when somebody was revived, which is when they can be buffed.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_dead_revived.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local lib = H.loadLibrary()
local UI, S = lib.UI, lib.Engine.STATES
local C = UI.STATE_COLOUR
local SNGL, GRP = H.NAME.FORT_SINGLE, H.NAME.FORT_GROUP
local SNGL_ID = H.SPELL.FORT_SINGLE
local WHITE = { 1, 1, 1 }

local N = { player = "Karuzo Elegia", party1 = "Sten Thornbeard", party2 = "Mirel Dawnsong" }
local G = { player = "P0", party1 = "P1", party2 = "P2" }
local CL = { player = "PRIEST", party1 = "WARRIOR", party2 = "MAGE" }
local function unit(u, over)
    local t = { name = N[u], guid = G[u], class = CL[u] }
    for k, v in pairs(over or {}) do t[k] = v end
    WoW.SetUnit(u, t)
end
local function dead(...) for _, u in ipairs({ ... }) do unit(u, { dead = true }) end end
local function alive(...) for _, u in ipairs({ ... }) do unit(u) end end
local function closed(on)
    WoW.secret, WoW.auraReadsThrow = on and true or false, on and true or false
end

local rh, ui, E, fort
local function open(buffed)
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
    H.Party3()
    alive("player", "party1", "party2")
    for _, u in ipairs({ "player", "party1", "party2" }) do WoW.range[u] = true end
    WoW.now = 1000
    rh = H.PriestUI()
    rh.config.visible.shadow = false
    rh.config.visible.spirit = false
    ui, E, fort = rh.ui, rh.engine, rh.def("fort")
    E:RefreshSpells()
    for _, u in ipairs(buffed or {}) do WoW.SetAura(u, GRP, 3600, 3000) end
    ui:Update()
end
local function row()
    for _, r in ipairs(ui.rows) do if r._active and r._def.id == "fort" then return r end end
end
local function hex(c, n) return string.format("|cff%02x%02x%02x%d|r", c[1] * 255, c[2] * 255, c[3] * 255, n) end
local function is(fs, c)
    local r, g, b = fs:GetTextColor()
    return math.abs(r - c[1]) + math.abs(g - c[2]) + math.abs(b - c[3]) < 1e-6
end
-- What the row says: its count, and the label or time at its right end.
local function shows(count, colour, right, rightColour, what)
    ui:RefreshTimers()
    local r = row()
    if count == nil then H.check(not r.missCount:IsShown(), what .. ": no count")
    else
        H.check(r.missCount:IsShown(), what .. ": a count")
        H.eq(r.missCount:GetText(), count, what .. ": the count")
        H.check(is(r.missCount, colour), what .. ": its colour")
    end
    local fs = r.missAll:IsShown() and r.missAll or r.timer
    H.eq(fs:GetText(), right, what .. ": the right end")
    if rightColour then H.check(is(fs, rightColour), what .. ": its colour at the right") end
    H.check(not (r.missAll:IsShown() and r.timer:IsShown()), what .. ": one thing at the right")
end
local function stat() return E:GroupStat(row()._members, fort) end
local function pop(u)
    if not ui.pop:IsShown() then ui:UpdatePopover(row(), row()._members, fort) end
    for _, pr in ipairs(ui.popRows) do
        if pr._active and pr._unit == u then ui:ApplyPopRowVisuals(pr) return pr end
    end
end
local function tip(pr)
    WoW.clearTooltip()
    ui:PopRowEnter(pr)
    return WoW.tooltipText()
end
local function hint()
    WoW.clearTooltip()
    ui:ShowClickHint(row())
    return WoW.tooltipText()
end
local T = UI.FmtTime(3000)

------------------------------------------------------------
-- Read live, out of combat
------------------------------------------------------------
open({ "player", "party1" })
shows(1, C.MISS, T, nil, "one alive without it")
local st = stat()
H.check(st.nNeed == 1 and st.nNeedNow == 1 and st.nDead == 0 and st.nOffline == 0, "alive: counted to buff")
H.eq(st.byUnit.party2.life, nil, "and nothing said of their life")
H.eq(pop("party2").timeTxt:GetText(), "MISS", "MISS in the list of names")

dead("party2")
shows(1, C.DEAD, T, nil, "that one dead")
st = stat()
H.check(st.nNeed == 0 and st.nDead == 1 and st.nMiss == 1 and st.nMissLive == 1 and st.allHave == false,
    "dead: still a miss, not one to buff")
H.eq(st.byUnit.party2.life, "dead", "byUnit says so")
local pr = pop("party2")
H.check(pr.timeTxt:GetText() == "DEAD" and is(pr.timeTxt, C.DEAD), "DEAD in the list of names, grey")
H.check(tip(pr):find("Dead: can be buffed once they're back.", 1, true) ~= nil, "its tooltip: " .. WoW.tooltipText())

alive("party2")
WoW.mouseOver[pr] = true
ui:ApplyPopRowVisuals(pr)
H.check(pr.timeTxt:GetText() == "MISS" and is(pr.timeTxt, C.MISS), "back: MISS, bright")
H.check(not WoW.tooltipText():find("Dead", 1, true), "and the open tooltip no longer says dead: " .. WoW.tooltipText())
WoW.mouseOver[pr] = nil
shows(1, C.MISS, T, nil, "and back on the row")

open({ "player" })
dead("party1")
shows(hex(C.MISS, 1) .. " " .. hex(C.DEAD, 1), WHITE, T, nil, "one alive, one dead")
unit("party2", { connected = false })
shows(hex(C.DEAD, 1) .. " " .. hex(WHITE, 1), WHITE, T, nil, "one dead, one offline")
H.eq(stat().nNeed, 0, "the offline one isn't to buff")
alive("party1")
WoW.SetAura("party1", GRP, 3600, 3000)
shows(1, WHITE, T, nil, "only offline: white, as before")
-- Offline and dead at once: offline, as the client's answer is an old one.
unit("party2", { connected = false, dead = true })
H.check(stat().nDead == 0 and stat().nOffline == 1, "offline comes first")
H.eq(pop("party2").timeTxt:GetText(), "MISS", "in the list of names too, as before")

open()
dead("party1")
unit("party2", { connected = false })
shows(hex(C.MISS, 1) .. " " .. hex(C.DEAD, 1) .. " " .. hex(WHITE, 1), WHITE, "MISS", C.MISS, "one of each")

-- Feigning isn't dead.
open({ "player", "party1" })
dead("party2")
rawset(_G, "UnitIsFeignDeath", function(u) return u == "party2" end)
shows(1, C.MISS, T, nil, "feigning")
H.eq(pop("party2").timeTxt:GetText(), "MISS", "feigning, in the list of names")
rawset(_G, "UnitIsFeignDeath", nil)

------------------------------------------------------------
-- A wipe
------------------------------------------------------------
open()
dead("player", "party1", "party2")
shows(3, C.DEAD, "DEAD", C.DEAD, "everybody dead")
alive("party1")
shows(hex(C.MISS, 1) .. " " .. hex(C.DEAD, 2), WHITE, "MISS", C.MISS, "the first one back")
alive("player")
shows(hex(C.MISS, 2) .. " " .. hex(C.DEAD, 1), WHITE, "MISS", C.MISS, "the second")
alive("party2")
shows(3, C.MISS, "MISS", C.MISS, "everybody back")

------------------------------------------------------------
-- A death and a revival in combat, reads closed
------------------------------------------------------------
open({ "player", "party1", "party2" })
closed(true)
WoW.inCombat = true
shows(nil, nil, T, nil, "the pull")
dead("party2")
shows(1, C.DEAD, T, nil, "a death in combat")
H.check(hint():find(N.party2 .. "[^/]*dead") ~= nil, "the combat list: " .. hint())
alive("party2")
shows(1, C.MISS, T, nil, "revived in combat: bright, not muted")
st = stat()
H.check(st.nNeed == 1 and st.nNeedNow == 1 and st.nMissLive == 0, "counted now, though not read")
H.eq(st.byUnit.party2.life, "revived", "byUnit says so")
H.eq(st.byUnit.party2.basis, "remembered", "the basis is unchanged")
H.check(hint():find(N.party2 .. "[^/]*revived") ~= nil, "the combat list: " .. hint())
H.check(not hint():find("was missing", 1, true), "and not as an old look")

-- Rebuffed in combat by the player's own cast.
E:RefusalEvent("UNIT_SPELLCAST_SENT", "player", N.party2, "C1", SNGL_ID)
E:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "C1", SNGL_ID)
ui:RefreshTimers()
H.check(not row().missCount:IsShown(), "our cast on them: nobody left to buff")
H.eq(stat().byUnit.party2.life, nil, "and no longer revived")
-- And dead again.
dead("party2")
shows(1, C.DEAD, T, nil, "dead a second time")
alive("party2")
shows(1, C.MISS, T, nil, "and back a second time")

-- After the fight, reads still closed (Mor Grayhoof): the names and tooltip.
WoW.inCombat = false
pr = pop("party2")
H.check(pr.timeTxt:GetText() == "MISS" and is(pr.timeTxt, C.MISS), "revived in the list of names: bright MISS")
H.check(tip(pr):find("Died and came back: needs it again.", 1, true) ~= nil, "its tooltip: " .. WoW.tooltipText())
-- Reads open again: whatever the client says.
closed(false)
WoW.SetAura("party2", GRP, 3600, 3000)
shows(nil, nil, T, nil, "somebody else rebuffed them")
closed(true)
WoW.SetAura("party2")
shows(nil, nil, T, nil, "and that is what is remembered next")
closed(false)

-- Missing before the pull, then died and came back: bright too. One who only
-- was missing stays muted, as r47.
open({ "player" })
closed(true)
shows(2, C.REMEMBERED, T, nil, "two remembered misses")
dead("party2")
shows(hex(C.REMEMBERED, 1) .. " " .. hex(C.DEAD, 1), WHITE, T, nil, "one of them dead")
alive("party2")
ui:RefreshTimers()
st = stat()
H.check(st.nNeed == 2 and st.nNeedNow == 1, "one known since, one remembered")
shows(hex(C.MISS, 1) .. " " .. hex(C.REMEMBERED, 1), WHITE, T, nil, "each counted in its own colour")
H.check(is(pop("party1").timeTxt, C.REMEMBERED) and is(pop("party2").timeTxt, C.MISS), "each in its own colour")

-- Nobody had it, and one was revived since: the row's MISS is current.
open()
closed(true)
shows(3, C.REMEMBERED, "MISS", C.REMEMBERED, "nobody had it at the last look")
dead("party2")
ui:RefreshTimers()
alive("party2")
shows(hex(C.MISS, 1) .. " " .. hex(C.REMEMBERED, 2), WHITE, "MISS", C.MISS, "one revived since, two still remembered")

-- Dead already when the reads closed.
open({ "player", "party1" })
dead("party2")
ui:RefreshTimers()
closed(true)
alive("party2")
shows(1, C.MISS, T, nil, "dead at the pull, back during it")

-- Never read: dead is known, what they need once back isn't.
open({ "player", "party1" })
E.cache = {}
closed(true)
dead("party2")
ui:RefreshTimers()
st = stat()
H.check(st.nDead == 1 and st.nUnknown == 3 and st.nMiss == 0, "never read and dead: counted as dead")
H.eq(row().missCount:GetText(), 1, "on the row")
H.eq(pop("party2").timeTxt:GetText(), "DEAD", "and in the list of names")
alive("party2")
H.eq(pop("party2").timeTxt:GetText(), "?", "back: unknown again")
ui:RefreshTimers()
H.check(not row().missCount:IsShown(), "and not counted")
closed(false)

------------------------------------------------------------
-- The right click, out of combat
------------------------------------------------------------
local function right()
    ui:RowPreClick(row(), "RightButton")
    return row():GetAttribute("spell2"), row():GetAttribute("unit2")
end
open({ "player" })
dead("party1")
local s, u = right()
H.check(s == SNGL and u == "party2", "the living one, not the dead one first in the list")
H.check(hint():find("Right  " .. SNGL .. " on " .. N.party2, 1, true) ~= nil, "the hint names them: " .. hint())
-- party1 comes back with no rebuild in between: one per click.
local builds = rh.layouts
WoW.SetAura("party2", SNGL, 3600, 3600)
alive("party1")
s, u = right()
H.check(s == SNGL and u == "party1" and rh.layouts == builds, "revived between two rebuilds: the next click")
-- Under a resting pointer the hint follows a death and a revival by itself.
open({ "player", "party1" })
WoW.mouseOver[row()] = true
H.runScript(row(), "OnEnter")
H.check(WoW.tooltipText():find(SNGL .. " on " .. N.party2, 1, true) ~= nil, "hovered: names the one missing it")
WoW.clearTooltip()
ui:RefreshTimers()
H.eq(WoW.tooltipText(), "", "nothing changed: not redrawn")
dead("party2")
ui:RefreshTimers()
H.check(WoW.tooltipText() ~= "" and not WoW.tooltipText():find(SNGL .. " on " .. N.party2, 1, true),
    "they died: no longer named: " .. WoW.tooltipText())
alive("party2")
WoW.clearTooltip()
ui:RefreshTimers()
H.check(WoW.tooltipText():find(SNGL .. " on " .. N.party2, 1, true) ~= nil, "back: named again")
WoW.mouseOver[row()] = nil

-- In combat nothing secure is written.
WoW.inCombat = true
local was = row():GetAttribute("unit2")
dead("party2")
ui:RefreshTimers()
right()
H.eq(row():GetAttribute("unit2"), was, "combat: the aim is what was wired")
WoW.inCombat = false

-- A preview's sample has none of the new counts.
open()
ui:SetPreview(5)
ui:Update()
local shown
for _, r in ipairs(ui.rows) do if r._active and r.missCount:IsShown() then shown = r end end
H.check(shown and is(shown.missCount, C.MISS), "a preview's count: red, as a live one")

H.done("dead and revived")
