------------------------------------------------------------
-- test_ui_clicks.lua - what the secure buttons are wired to, and what their
-- click handlers do to that wiring.
--
-- A row whose spell1 attribute names a spell the character does not have is a
-- click that does nothing, and the frame gives no hint of it. Asserting the
-- attributes is the closest a test gets to clicking without a game client.
-- Ported from Priestly's tests/test_clicks.lua with the same scenarios and
-- expected results, against a Priestly-shaped window (H.PriestUI).
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_ui_clicks.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local lib = H.loadLibrary()

local host, ui

local function setup(known)
    WoW.reset()
    H.TeachSpells(known)
    host = H.PriestUI()
    ui = host.ui
    host.config.visible.shadow = false
    host.engine:RefreshSpells()
    H.Party3()
    ui:Update()
    return H.ActiveRows(ui)
end

local function click(row, button, script)
    H.runScript(row, script or "PreClick", button)
end

------------------------------------------------------------
-- Level 20: only the single-target spell exists
------------------------------------------------------------

local active = setup({ "FORT_SINGLE" })
H.eq(#active, 1, "one row: the one buff this character has")
local row = active[1]
H.eq(row:GetAttribute("type1"), "spell", "left-click casts a spell")
H.eq(row:GetAttribute("spell1"), "Power Word: Fortitude",
    "left-click falls back to the single-target spell, never a group spell that does not exist")
H.eq(row:GetAttribute("spell2"), "Power Word: Fortitude", "right-click likewise")
local u1 = row:GetAttribute("unit1")
H.check(u1 == "player" or u1 == "party1" or u1 == "party2",
    "the target is a group member, got " .. tostring(u1))

------------------------------------------------------------
-- The buttons cast by the client's own names (r33 audit, Magely #48)
------------------------------------------------------------

setup({ "FORT_SINGLE", "FORT_GROUP" })
WoW.locale = "deDE"
WoW.Know(H.SPELL.FORT_SINGLE, "Machtwort: Seelenstaerke")
WoW.Know(H.SPELL.FORT_GROUP, "Gebet der Seelenstaerke")
host.engine:RefreshSpells()
ui:Update()
row = H.ActiveRows(ui)[1]
H.eq(row:GetAttribute("spell1"), "Gebet der Seelenstaerke",
    "on a German client the left click casts the group spell under its German name")
H.eq(row:GetAttribute("spell2"), "Machtwort: Seelenstaerke", "and the right click the single form")

------------------------------------------------------------
-- The target follows who is actually missing the buff
------------------------------------------------------------

setup({ "FORT_SINGLE" })
WoW.SetAura("player", "Power Word: Fortitude", 3600, 3000)
WoW.SetAura("party1", "Power Word: Fortitude", 3600, 3000)
ui:Update()
row = H.ActiveRows(ui)[1]
H.eq(row:GetAttribute("unit2"), "party2", "right-click aims at the one missing it")
H.eq(row:GetAttribute("unit1"), "party2", "and so does left-click, single-target here")

------------------------------------------------------------
-- With the group spell learned, left-click becomes the group cast
------------------------------------------------------------

setup({ "FORT_SINGLE", "FORT_GROUP" })
row = H.ActiveRows(ui)[1]
H.eq(row:GetAttribute("spell1"), "Prayer of Fortitude", "left-click is the group spell")
H.eq(row:GetAttribute("spell2"), "Power Word: Fortitude", "right-click stays single-target")

------------------------------------------------------------
-- Nobody valid: clear the spell rather than cast on yourself
------------------------------------------------------------

setup({ "FORT_SINGLE" })
for _, u in ipairs({ "player", "party1", "party2" }) do WoW.units[u].dead = true end
ui:Update()
row = H.ActiveRows(ui)[1]
H.check(row:GetAttribute("spell1") == nil, "nobody valid -> no spell on left-click")
H.check(row:GetAttribute("spell2") == nil, "same for right-click")

------------------------------------------------------------
-- PreClick re-picks at click time; in combat it leaves the wiring alone
------------------------------------------------------------

setup({ "FORT_SINGLE" })
for _, u in ipairs({ "player", "party1", "party2" }) do
    WoW.SetAura(u, "Power Word: Fortitude", 3600, 3000)
end
ui:Update()
row = H.ActiveRows(ui)[1]
WoW.ClearAuras("party1")                   -- falls off after the rebuild
click(row, "RightButton")
H.eq(row:GetAttribute("unit2"), "party1", "PreClick aims at whoever is missing it now")

WoW.inCombat = true
WoW.combatWrites = {}
WoW.ClearAuras("party2")
click(row, "RightButton")
H.eq(row:GetAttribute("unit2"), "party1", "in combat the wiring is left alone")
click(row, "RightButton", "PostClick")
H.eq(#WoW.combatWrites, 0, "and neither PreClick nor PostClick tried a protected write")
WoW.inCombat = false

------------------------------------------------------------
-- A button PreClick disarmed re-arms itself
------------------------------------------------------------

setup({ "FORT_SINGLE" })
row = H.ActiveRows(ui)[1]
for _, u in ipairs({ "player", "party1", "party2" }) do WoW.units[u].dead = true end
click(row, "RightButton")
H.check(row:GetAttribute("spell2") == nil, "nobody valid disarms the button")
WoW.units.party1.dead = false
click(row, "RightButton")
H.eq(row:GetAttribute("unit2"), "party1", "the next click retargets to them")
H.eq(row:GetAttribute("spell2"), "Power Word: Fortitude", "and re-arms the spell")

WoW.units.party1.dead = true
click(row, "LeftButton")
H.check(row:GetAttribute("spell1") == nil, "left-click disarms too")
WoW.units.party1.dead = false
click(row, "LeftButton")
H.eq(row:GetAttribute("spell1"), "Power Word: Fortitude", "and re-arms")

-- Range is not what disarms: the second pass ignores it.
WoW.range.player, WoW.range.party1, WoW.range.party2 = false, false, false
click(row, "RightButton")
H.eq(row:GetAttribute("spell2"), "Power Word: Fortitude", "out of range still arms the click")
H.check(row:GetAttribute("unit2") ~= nil, "and still aims at somebody")
WoW.range.player, WoW.range.party1, WoW.range.party2 = nil, nil, nil

------------------------------------------------------------
-- PostClick re-arms, but never at the build-time "player" fallback
------------------------------------------------------------

setup({ "FORT_SINGLE", "FORT_GROUP" })
row = H.ActiveRows(ui)[1]
row:SetAttribute("spell1", nil)
row:SetAttribute("spell2", nil)
click(row, "LeftButton", "PostClick")
H.eq(row:GetAttribute("spell1"), "Prayer of Fortitude", "spell1 is restored")
H.eq(row:GetAttribute("spell2"), "Power Word: Fortitude", "spell2 is restored")

for _, u in ipairs({ "player", "party1", "party2" }) do WoW.units[u].dead = true end
click(row, "LeftButton", "PostClick")
H.check(row:GetAttribute("spell1") == nil and row:GetAttribute("spell2") == nil,
    "with nobody valid PostClick leaves both disarmed rather than aiming at yourself")
WoW.flushTimers()

------------------------------------------------------------
-- Popover rows
------------------------------------------------------------

setup({ "FORT_SINGLE" })
row = H.ActiveRows(ui)[1]
H.runScript(row, "OnEnter")
local prs = ui.popRows
H.check(ui.pop:IsShown(), "hovering a row opens the popover")
H.check(prs[1]._active, "the popover has a row per member")
H.eq(prs[1]:GetAttribute("unit1"), "player", "each row targets its own member")
H.eq(prs[2]:GetAttribute("unit1"), "party1", "...the second one too")
H.eq(prs[1]:GetAttribute("spell1"), "Power Word: Fortitude", "with the spell the row casts")
H.check(prs[4]._active == false, "unused rows are released")

-- Popover PreClick blocks a cast at somebody dead; PostClick re-arms only the valid.
WoW.units.party1.dead = true
H.runScript(prs[2], "PreClick", "LeftButton")
H.check(prs[2]:GetAttribute("spell1") == nil, "a popover click at somebody dead is blocked")
H.runScript(prs[2], "PostClick", "LeftButton")
H.check(prs[2]:GetAttribute("spell1") == nil, "and not re-armed while they stay dead")
WoW.units.party1.dead = false
H.runScript(prs[2], "PostClick", "LeftButton")
H.eq(prs[2]:GetAttribute("spell1"), "Power Word: Fortitude", "and re-armed once they are back")
WoW.flushTimers()

------------------------------------------------------------
-- Two buffs, two rows, in the engine's def order
------------------------------------------------------------

active = setup({ "FORT_SINGLE", "SPIRIT_SINGLE" })
H.eq(#active, 2, "one row per buff")
H.eq(active[1]:GetAttribute("spell1"), "Power Word: Fortitude", "first row is Fortitude")
H.eq(active[2]:GetAttribute("spell1"), "Divine Spirit", "second row is Spirit")

------------------------------------------------------------
-- Both mouse edges, on every button in both pools
------------------------------------------------------------

local function bothEdges(btn)
    local set = {}
    for _, v in ipairs(btn._clicks or {}) do set[v] = true end
    for _, edge in ipairs({ lib.API.ClickEdges() }) do
        if not set[edge] then return false end
    end
    return set.LeftButtonDown and set.LeftButtonUp and set.RightButtonDown and set.RightButtonUp
end
local all = true
for _, r in ipairs(ui.rows) do all = all and bothEdges(r) and true or false end
for _, pr in ipairs(ui.popRows) do all = all and bothEdges(pr) and true or false end
H.check(all, "every row and popover button registers both mouse edges")
local typerelease = false
for _, r in ipairs(ui.rows) do
    if r:GetAttribute("typerelease") ~= nil then typerelease = true end
end
H.check(not typerelease, "and none sets typerelease, which would cast a second time")

------------------------------------------------------------
-- Which side the popover opens on
------------------------------------------------------------

setup({ "FORT_SINGLE" })
local anchor = H.ActiveRows(ui)[1]
WoW.centers[anchor] = 200
H.eq(ui:PopoverSide(anchor), "right", "a frame on the left opens the popover to the right")
WoW.centers[anchor] = 1700
H.eq(ui:PopoverSide(anchor), "left", "and a frame on the right opens it to the left")
host.ui_config.popoverSide = "left"
WoW.centers[anchor] = 200
H.eq(ui:PopoverSide(anchor), "left", "'always left' overrides a frame on the left")
host.ui_config.popoverSide = "right"
WoW.centers[anchor] = 1700
H.eq(ui:PopoverSide(anchor), "right", "'always right' overrides a frame on the right")
host.ui_config.popoverSide = "auto"
WoW.centers[anchor] = nil
H.eq(ui:PopoverSide(anchor), "left", "an unplaced row falls back to the left")
WoW.centers[anchor] = 200
WoW.screenWidth = 0
H.eq(ui:PopoverSide(anchor), "left", "and so does a zero-width screen, which is truthy")
WoW.screenWidth = 1920

-- The same row, at the same place on the SCREEN, at three window scales.
--
-- GetCenter answers in the row's OWN coordinate space, so scaling the window
-- changes the number a row that has not moved reports: enlarged, a row against
-- the right edge reads a left-half number, and reduced, a row at the left edge
-- reads a right-half one. Comparing that straight against UIParent's width -
-- which is what this did until the scale option arrived - is right only at
-- scale 1, and wrong the moment anyone uses the slider.
--
-- Driven through the setting rather than SetScale, so the accessor, the clamp
-- and ApplyScale are all in the path being asserted.
local function SideAtScale(s, ownCenter)
    host.ui_config.scale = s
    ui:ApplyAppearance()
    WoW.centers[anchor] = ownCenter
    return ui:PopoverSide(anchor)
end
-- 1700 physical pixels across a 1920 screen: hard against the right edge.
H.eq(SideAtScale(1,   1700), "left",
    "a row at the right edge opens the popover left")
H.eq(SideAtScale(2,    850), "left",
    "and still left enlarged, though its own coordinates read left-half")
H.eq(SideAtScale(0.5, 3400), "left",
    "and still left reduced")
-- 500 physical pixels: the left edge.
H.eq(SideAtScale(1,    500), "right",
    "a row at the left edge opens the popover right")
H.eq(SideAtScale(0.5, 1000), "right",
    "and still right reduced, though its own coordinates read right-half")
H.eq(SideAtScale(2,    250), "right",
    "and still right enlarged")
host.ui_config.scale = nil
ui:ApplyAppearance()

WoW.centers[anchor] = 200
ui:UpdatePopover(anchor, anchor._members, anchor._def)
local point, rel, relPoint = ui.pop:GetPoint()
H.eq(point .. "/" .. relPoint, "LEFT/RIGHT", "the popover hangs off the row's right edge")
H.check(rel == anchor, "anchored to that row")

------------------------------------------------------------
-- Click hints
------------------------------------------------------------

local function hint(r)
    WoW.clearTooltip()
    ui:ShowClickHint(r)
    return WoW.tooltipText()
end

setup({ "FORT_SINGLE" })
row = H.ActiveRows(ui)[1]
local text = hint(row)
H.check(text:find("Power Word: Fortitude"), "the hint names the spell: " .. text)
H.check(not text:find("Prayer"), "never a group spell that cannot be cast: " .. text)
H.check(text:find("Left") and text:find("Right"), "a line per mouse button: " .. text)

setup({ "FORT_SINGLE", "FORT_GROUP" })
row = H.ActiveRows(ui)[1]
text = hint(row)
H.check(text:find("Prayer of Fortitude") and text:find("your party"),
    "the group cast names the group, not one member: " .. text)
H.check(text:find("Karuzo Elegia") or text:find("Sten Thornbeard") or text:find("Mirel Dawnsong"),
    "the single-target line names who it lands on: " .. text)

for _, u in ipairs({ "player", "party1", "party2" }) do WoW.units[u].dead = true end
text = hint(row)
H.check(text:find("nothing to buff"), "a row with no valid target says so: " .. text)
for _, u in ipairs({ "player", "party1", "party2" }) do WoW.units[u].dead = false end

-- In combat the hint reads the wired attributes: PreClick cannot re-aim there.
WoW.inCombat = true
row:SetAttribute("unit2", "party2")
text = hint(row)
H.check(text:find("Mirel Dawnsong"), "in combat the hint names the wired target: " .. text)
WoW.inCombat = false

host.ui_config.hints = false
H.eq(hint(row), "", "off by preference means no hint at all")
host.ui_config.hints = true
-- (in combat the list survives hints being off; with the rest of the list
-- cases further down, where secrecy is modelled properly)

-- RowEnter shows the hint too; RowLeave drops it.
WoW.clearTooltip()
H.runScript(row, "OnEnter")
H.check(WoW.tooltipText() ~= "", "hovering a row shows its hint")
H.runScript(row, "OnLeave")
H.eq(WoW.tooltipText(), "", "and leaving it hides it")

------------------------------------------------------------
-- In combat the hint lists who still needs the buff
--
-- The popover cannot open then - it parents secure buttons - so the one
-- thing it was for goes in the tooltip, which is not protected. Driven under
-- real secrecy (H.secrecy), because that is the only in-combat state this
-- client has: every aura read is refused, so the list is last known and says
-- so.
------------------------------------------------------------

local function needsSection(text)
    return text:match("Needs it, from what can still be seen:(.*)$")
        or text:match("Needs it:(.*)$") or ""
end

setup({ "FORT_SINGLE" })
WoW.SetAura("player", "Power Word: Fortitude", 3600, 1500)
ui:Update()
row = H.ActiveRows(ui)[1]

text = hint(row)
H.check(not text:find("Needs it"), "out of combat there is no list: the popover shows it")
H.check(text:find("Power Word: Fortitude"), "only the click lines: " .. text)

H.secrecy(true)
text = hint(row)
H.check(text:find("Needs it, from what can still be seen"),
    "in combat the heading says how current the list is: " .. text)
H.check(needsSection(text):find("was missing"),
    "and a member seen without it says when that was: " .. needsSection(text))
local listed = needsSection(text)
H.check(listed:find("Sten Thornbeard") and listed:find("Mirel Dawnsong"),
    "naming those who needed it: " .. listed)
H.check(not listed:find("Karuzo Elegia", 1, true),
    "and not the member who had it: " .. listed)
H.check(text:find("Power Word: Fortitude"), "the click lines are still there: " .. text)

-- A buff stripped during the fight cannot be seen: every read is refused. The
-- wording must not turn that into "everyone has it".
setup({ "FORT_SINGLE" })
for _, u in ipairs({ "player", "party1", "party2" }) do
    WoW.SetAura(u, "Power Word: Fortitude", 3600, 1500)
end
ui:Update()                                  -- caches all three as buffed
row = H.ActiveRows(ui)[1]
H.secrecy(true)
WoW.ClearAuras("party1")                     -- stripped mid-fight, invisibly
WoW.clearTooltip()
H.runScript(row, "OnEnter")
WoW.mouseOver[row] = true
ui:RefreshTimers()
text = WoW.tooltipText()
H.check(not text:find("Everyone here has it"),
    "a stripped buff is invisible, so the tooltip never claims everyone has it: " .. text)
H.check(text:find("Nobody needs it, from what can still be seen"),
    "it says what it actually knows: " .. text)

-- What the ticker CAN see while hovering: a cached buff running out...
WoW.time = WoW.time + 1600
ui:RefreshTimers()
listed = needsSection(WoW.tooltipText())
-- A buff that ran out DURING the fight is not a start-of-fight absence, and
-- the row says so rather than the heading lying about the whole list.
H.check(listed:find("Sten Thornbeard") and listed:find("ran out"),
    "a cached buff running out appears without leaving the row, as that: " .. listed)
H.check(not listed:find("Sten Thornbeard  was missing", 1, true),
    "and is never called missing at the start, because it was not: " .. listed)

-- ...and somebody going offline.
WoW.units.party2.connected = false
ui:RefreshTimers()
listed = needsSection(WoW.tooltipText())
H.check(listed:find("Mirel Dawnsong") and listed:find("offline"),
    "and so does going offline: " .. listed)
WoW.units.party2.connected = true

WoW.mouseOver[row] = nil
H.runScript(row, "OnLeave")
ui:RefreshTimers()
H.eq(WoW.tooltipText(), "", "once the mouse leaves, nothing is redrawn")

-- Nothing cached at all: unreadable, which is not the same as missing.
setup({ "FORT_SINGLE" })
ui:Update()
row = H.ActiveRows(ui)[1]
H.secrecy(true)
for k in pairs(host.engine.cache) do host.engine.cache[k] = nil end
listed = needsSection(hint(row))
H.check(listed:find("?"), "an unreadable member is listed with a question mark: " .. listed)

-- Hints off: the click lines go, the list stays. It is not a hint - in combat
-- it is the only per-member view there is.
host.ui_config.hints = false
text = hint(row)
H.check(text:find("Needs it, from what can still be seen") or text:find("Nobody needs it"),
    "with hints off, combat still shows who needs it: " .. text)
H.check(not text:find("Left") and not text:find("Right"),
    "and only that - the click lines stay off: " .. text)
H.secrecy(false)
H.eq(hint(row), "", "and out of combat, hints off means no tooltip at all")
host.ui_config.hints = true

------------------------------------------------------------
-- Pet rows: the group spell's hint names the unit, not "the pets"
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
host = H.PriestUI()
ui = host.ui
host.config.visible.shadow = false
host.engine:RefreshSpells()
H.Party3()
WoW.SetUnit("partypet1", { name = "Broll", guid = "PET1" })
ui:Update()
local petRow
for _, r in ipairs(H.ActiveRows(ui)) do
    if r._gNum and r._gNum >= lib.Engine.PET_GROUP then petRow = r end
end
H.check(petRow ~= nil, "a pet row exists")
text = hint(petRow)
H.check(not text:find("pets") and text:find("Broll"),
    "a group spell on a pet row names the pet it lands on: " .. text)
H.eq(ui:GroupLabel(nil), "this group", "a group label for nothing still reads")

------------------------------------------------------------
-- A raid-wide group buff is cast ONCE, however many rows offer it
--
-- The window draws one row per subgroup per buff, which is the Vanilla and TBC
-- model: a group buff covered the caster's party. On Forever every group buff
-- measured covers the whole raid - all three Prayers read "Power infuses all
-- party and raid members" - so eight rows were offering the same single cast,
-- and each of those clicks spent a reagent to do nothing (#19).
--
-- The rows stay: buffing individually still matters, especially with no
-- reagents in the bag. What changes is that the click goes quiet once nobody
-- needs it, and that it is aimed across the ROSTER rather than inside one
-- subgroup - so whichever row you click fixes everybody.
--
-- That quiet click is now the rule for a host that respects durations (#123,
-- the host's buffDuration). This block and #121's run with it on; the default,
-- at will, is #123's block below.
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
WoW.inRaid = true
WoW.groupMembers = 10
for i = 1, 10 do
    local nm = "Raider" .. i .. " Sur"
    WoW.raidRoster[i] = { name = nm, subgroup = math.ceil(i / 5) }
    WoW.SetUnit("raid" .. i, { name = nm, guid = "R" .. i, class = "PRIEST" })
end
local rh = H.PriestUI()
rh.config.visible.shadow = false
local respect = true
rh.ui.host.buffDuration = function() return respect end
rh.engine:RefreshSpells()
rh.ui:Update()

local function rowsFor(ui, defID)
    local out = {}
    for _, r in ipairs(ui.rows) do
        if r._active and r._def and r._def.id == defID then out[#out + 1] = r end
    end
    return out
end

local fortRows = rowsFor(rh.ui, "fort")
H.eq(#fortRows, 2, "two subgroups, so two rows still offer the buff")

-- Nobody has it: every row is armed, and every one of them aims at the same
-- cast, because one cast is all there is.
for i, r in ipairs(fortRows) do
    H.check(r:GetAttribute("spell1") ~= nil, "row " .. i .. " offers the group cast")
end

-- Now everybody has it. The rows still show their own subgroup's state, but
-- there is nothing left to cast.
for i = 1, 10 do WoW.SetAura("raid" .. i, H.NAME.FORT_GROUP, 3600, 3600) end
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), nil,
        "row " .. i .. " stops offering it once the whole raid has it")
end

-- A single member missing re-arms EVERY row, and each aims at that member -
-- not at somebody in its own subgroup who is perfectly fine.
WoW.ClearAuras("raid7")
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.check(r:GetAttribute("spell1") ~= nil, "row " .. i .. " offers it again")
    H.eq(r:GetAttribute("unit1"), "raid7",
        "row " .. i .. " aims across the roster at the one who needs it")
end

-- And this is where the reagent is actually saved: PreClick re-picks at click
-- time, so the SECOND click - on another subgroup's row for the same buff -
-- finds nobody missing and casts nothing.
WoW.SetAura("raid7", H.NAME.FORT_GROUP, 3600, 3600)   -- the first cast landed
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil,
    "a second click, before any refresh, casts nothing at all")

-- Somebody we cannot cast on does NOT keep the click armed. An offline or
-- dead member has no buff and cannot be given one, and PickTarget skips them -
-- so counting them as missing left every row armed forever and handed the
-- click an already-buffed member instead. One disconnected raider would have
-- restored the whole reagent waste.
for i = 1, 10 do WoW.SetAura("raid" .. i, H.NAME.FORT_GROUP, 3600, 3600) end
WoW.SetUnit("raid4", { name = "Raider4 Sur", guid = "R4", class = "PRIEST", connected = false })
WoW.ClearAuras("raid4")
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), nil,
        "row " .. i .. " stays quiet when the only one missing it is offline")
end

WoW.SetUnit("raid4", { name = "Raider4 Sur", guid = "R4", class = "PRIEST" })
WoW.SetUnit("raid5", { name = "Raider5 Sur", guid = "R5", class = "PRIEST", dead = true })
WoW.ClearAuras("raid5")
WoW.SetAura("raid4", H.NAME.FORT_GROUP, 3600, 3600)
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), nil,
        "row " .. i .. " stays quiet when the only one missing it is dead")
end

-- ...and arms again the moment somebody we CAN cast on needs it.
WoW.ClearAuras("raid2")
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
H.check(fortRows[1]:GetAttribute("spell1") ~= nil,
    "a living, connected member missing it arms the rows again")
H.eq(fortRows[1]:GetAttribute("unit1"), "raid2", "and the click aims at them")
WoW.SetUnit("raid5", { name = "Raider5 Sur", guid = "R5", class = "PRIEST" })
WoW.SetAura("raid2", H.NAME.FORT_GROUP, 3600, 3600)

-- The right click is untouched: a single-target top-up is cheap and is how you
-- buff somebody when you have no reagents.
H.runScript(fortRows[1], "PreClick", "RightButton")
H.check(fortRows[1]:GetAttribute("spell2") ~= nil,
    "the single-target click still works on a fully buffed raid")

------------------------------------------------------------
-- #121: a roster holding only the single form is offered the group form,
-- when the group form lasts longer
--
-- On Forever that is Shadow Protection alone (10 minutes single, 20 for the
-- Prayer); every other family buff lasts an hour in both forms, where the
-- upgrade would spend a reagent for nothing. The def declares grpDuration;
-- here the Fortitude def stands in, with 7200 over its 3600. The click made
-- out of combat offers the Prayer, once: its target then holds the group
-- form, which ends the offer on every row. The aim wired for combat keeps the
-- missing-only rule, so a fight never inherits eight armed Prayers.
------------------------------------------------------------

local function allSingle()
    for i = 1, 10 do
        WoW.ClearAuras("raid" .. i)
        WoW.SetAura("raid" .. i, H.NAME.FORT_SINGLE, 1800, 1700 - i * 10)
    end
end
local function upgradeHint(r)
    WoW.clearTooltip()
    rh.ui:ShowClickHint(r)
    return WoW.tooltipText()
end

-- Equal durations, as on every buff but Shadow Protection: a single-form
-- holder is buffed, and the click offers nothing.
allSingle()
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "no grpDuration: an all-single roster is buffed, no upgrade")
H.check(upgradeHint(fortRows[1]):find("nothing to buff", 1, true) ~= nil,
    "and the hint says so: " .. upgradeHint(fortRows[1]))
rh.def("fort").grpDuration = 3600
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "a group form that lasts as long is no upgrade either")

-- The group form lasts longer: the upgrade applies. Its target must be a
-- single-form holder the group spell is confirmed to reach (the mock answers
-- range as unknown unless told).
for i = 1, 10 do WoW.range["raid" .. i] = true end
rh.def("fort").grpDuration = 7200
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), nil,
        "row " .. i .. ": the rebuild leaves an all-single roster's group click unwired")
end
H.check(upgradeHint(fortRows[1]):find("Prayer of Fortitude on group 1", 1, true) ~= nil,
    "the hint offers the group form over the singles: " .. upgradeHint(fortRows[1]))

-- In combat nothing re-picks: the unwired click casts nothing, on any row.
WoW.inCombat = true
for i, r in ipairs(fortRows) do
    H.runScript(r, "PreClick", "LeftButton")
    H.eq(r:GetAttribute("spell1"), nil, "row " .. i .. ": a combat click inherits no armed Prayer")
end
WoW.inCombat = false

-- Only single-form holders out of reach: nothing to aim at, so nothing
-- armed (Codex P2 on #122). The generic picker's second pass would have
-- aimed out of range anyway.
for i = 1, 10 do WoW.range["raid" .. i] = false end
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "no single-form holder in reach: no upgrade")
for i = 1, 10 do WoW.range["raid" .. i] = true end
-- The one with the least time left is out of reach: the next one is aimed at.
WoW.range.raid10 = false

-- Out of combat the click offers it, aimed at a single holder in reach.
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "the click casts the group form")
local upTarget = fortRows[1]:GetAttribute("unit1")
H.eq(upTarget, "raid9", "at the single holder in reach with the least time left")
WoW.range.raid10 = true
-- PostClick re-wires for combat with the missing-only rule.
H.runScript(fortRows[1], "PostClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "PostClick leaves the combat aim unwired")

-- The cast lands on its target (a real Prayer reaches more; one is enough):
-- the second row's click, before any refresh, casts nothing.
WoW.ClearAuras(upTarget)
WoW.SetAura(upTarget, H.NAME.FORT_GROUP, 3600, 3600)
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil, "one group holder ends the offer on every row")
H.check(upgradeHint(fortRows[2]):find("nothing to buff", 1, true) ~= nil,
    "and the hint says so: " .. upgradeHint(fortRows[2]))

-- Missing still comes first, whoever holds the group form, and wherever in
-- the roster: here the group holder comes before the missing member.
allSingle()
WoW.ClearAuras("raid2")
WoW.SetAura("raid2", H.NAME.FORT_GROUP, 3600, 3600)
WoW.ClearAuras("raid9")
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "a missing member arms it beside a group holder")
H.eq(fortRows[2]:GetAttribute("unit1"), "raid9", "aimed at them")

-- A member wearing both forms counts as a group holder.
allSingle()
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 3600)
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "a member with both forms withholds the offer")

-- Only a live read counts: a single form remembered from before the reads
-- closed withholds it.
allSingle()
rh.ui:Update()
WoW.secret, WoW.auraReadsThrow = true, true
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "a remembered single form withholds the offer")
WoW.secret, WoW.auraReadsThrow = false, false
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "and a live read offers it again")
for i = 1, 10 do WoW.ClearAuras("raid" .. i); WoW.SetAura("raid" .. i, H.NAME.FORT_GROUP, 3600, 3600) end
rh.def("fort").grpDuration = nil
for i = 1, 10 do WoW.range["raid" .. i] = nil end

------------------------------------------------------------
-- #123: at will by default, like PallyPower's auto button
--
-- With the host's buffDuration absent or false (PallyPower's "Buff Duration"
-- option, off by default), the raid-wide left click always casts: wired for
-- combat, re-picked at click time, and named by the hint. With it on, the
-- rule above holds, plus a refresh at click time once a group form is under
-- ten minutes (PallyPower's Greater Blessing cutoff) - never wired, since no
-- rebuild runs when a timer crosses it.
------------------------------------------------------------

H.eq(lib.Engine.REFRESH_SEC, 600, "the refresh threshold is PallyPower's Greater Blessing one")
H.check(not pcall(lib.UI.New, { engine = rh.engine, owner = "Priestly", buffDuration = true }),
    "buffDuration must be a function, like every optional host callback")

-- The default: everybody holds the group form for an hour, and the click
-- still casts, on every row, for combat too.
respect = false
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), H.NAME.FORT_GROUP,
        "row " .. i .. ": at will, the rebuild wires the group cast over a fully buffed raid")
    H.check(tostring(r:GetAttribute("unit1")):match("^raid%d+$") ~= nil,
        "row " .. i .. ": at a raid member: " .. tostring(r:GetAttribute("unit1")))
end
local atWill = upgradeHint(fortRows[2])
H.check(atWill:find("Prayer of Fortitude on group 2", 1, true) ~= nil, "the hint names the cast: " .. atWill)
H.check(not atWill:find("nothing to buff", 1, true), "never \"nothing to buff\" over a click that casts: " .. atWill)
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "the click casts it again")
H.runScript(fortRows[2], "PostClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "PostClick wires it for combat too")
WoW.inCombat = true
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "a combat click casts the wired group form")
H.check(upgradeHint(fortRows[1]):find("Prayer of Fortitude on group 1", 1, true) ~= nil,
    "and the combat hint, reading the wiring, says so: " .. upgradeHint(fortRows[1]))
WoW.inCombat = false

-- Who it aims at: the missing first, then the least time left.
WoW.ClearAuras("raid7")
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("unit1"), "raid7", "at will, a missing member still comes first")
WoW.SetAura("raid7", H.NAME.FORT_GROUP, 3600, 3600)
WoW.ClearAuras("raid4")
WoW.SetAura("raid4", H.NAME.FORT_GROUP, 3600, 900)
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("unit1"), "raid4", "then the least time left")
WoW.ClearAuras("raid4")
WoW.SetAura("raid4", H.NAME.FORT_GROUP, 3600, 3600)

-- The host turns the option on: the rebuild it asks for quiets the rows.
-- The refresh below counts only members confirmed in range of the group
-- spell; the mock answers unknown unless told.
for i = 1, 10 do WoW.range["raid" .. i] = true end
respect = true
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), nil, "row " .. i .. ": with the option on, a fully buffed raid's rows go quiet")
end

-- With it on, a group form under ten minutes is offered at click time.
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 599)
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
for i, r in ipairs(fortRows) do
    H.eq(r:GetAttribute("spell1"), nil, "row " .. i .. ": the rebuild never wires a refresh")
end
H.check(upgradeHint(fortRows[2]):find("Prayer of Fortitude on group 2", 1, true) ~= nil,
    "the hint offers the refresh: " .. upgradeHint(fortRows[2]))
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "the click refreshes a group form under ten minutes")
H.eq(fortRows[2]:GetAttribute("unit1"), "raid3", "aimed at the one running low")
H.runScript(fortRows[2], "PostClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil, "PostClick leaves the combat aim unwired")

-- Exactly ten minutes is not under.
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 600)
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil, "600 s left is not under ten minutes")

-- One the cast cannot reach does not keep every row armed.
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 599)
WoW.range.raid3 = false
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil, "a member out of range does not count toward the refresh")
WoW.range.raid3 = true

-- Under the reads' secrecy the time is remembered, not seen: no reagent on it.
rh.ui:Update()
WoW.secret, WoW.auraReadsThrow = true, true
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil, "a remembered time does not count toward the refresh")
WoW.secret, WoW.auraReadsThrow = false, false
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "a live one does")

-- What counts is the GROUP form's time, the one the cast renews: a single
-- form running out under a fresh group form arms nothing, on any row.
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_SINGLE, 1800, 60)
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 3600)
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "a fresh group form vetoes a short single form beside it")
H.runScript(fortRows[2], "PreClick", "LeftButton")
H.eq(fortRows[2]:GetAttribute("spell1"), nil, "on the other row too, before any rebuild")

-- A single form alone, under ten minutes, counts with its own time (the
-- others hold the group form, so the #121 upgrade cannot be what arms it).
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_SINGLE, 1800, 60)
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "a short single form alone is refreshed")
H.eq(fortRows[1]:GetAttribute("unit1"), "raid3", "at its holder")
-- ...unless the group-name read is refused: no evidence, no reagent.
local realRead = lib.API.ReadBuff
lib.API.ReadBuff = function(unit, names, pass)
    if #names == 1 and names[1] == H.NAME.FORT_GROUP then return "BLOCKED" end
    return realRead(unit, names, pass)
end
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), nil, "a refused group-name read gives no evidence")
lib.API.ReadBuff = realRead

-- The refresh aims at the member whose GROUP form is running out (Codex P3
-- on #124): raid3's short single sits under a fresh Prayer, raid5's Prayer
-- has 500 s left. Read single-first, raid3 would look like the lowest.
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_SINGLE, 1800, 30)
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 3500)
WoW.ClearAuras("raid5")
WoW.SetAura("raid5", H.NAME.FORT_GROUP, 3600, 500)
H.runScript(fortRows[1], "PreClick", "LeftButton")
H.eq(fortRows[1]:GetAttribute("spell1"), H.NAME.FORT_GROUP, "a group form at 500 s is refreshed")
H.eq(fortRows[1]:GetAttribute("unit1"), "raid5", "aimed at its holder, not at a short single under a fresh Prayer")
WoW.ClearAuras("raid5")
WoW.SetAura("raid5", H.NAME.FORT_GROUP, 3600, 3600)

-- The hint follows the clock with the mouse resting on the row: nothing else
-- tells it a group form just dropped under ten minutes.
WoW.ClearAuras("raid3")
WoW.SetAura("raid3", H.NAME.FORT_GROUP, 3600, 610)
rh.ui:Update()
fortRows = rowsFor(rh.ui, "fort")
WoW.clearTooltip()
H.runScript(fortRows[1], "OnEnter")
WoW.mouseOver[fortRows[1]] = true
H.check(WoW.tooltipText():find("nothing to buff", 1, true) ~= nil,
    "at 610 s the hint says nothing to buff: " .. WoW.tooltipText())
WoW.time = WoW.time + 11
rh.ui:RefreshTimers()
H.check(WoW.tooltipText():find("Prayer of Fortitude on group 1", 1, true) ~= nil,
    "at 599 s the tick redraws it with the cast: " .. WoW.tooltipText())
WoW.mouseOver[fortRows[1]] = nil
H.runScript(fortRows[1], "OnLeave")
for i = 1, 10 do WoW.ClearAuras("raid" .. i); WoW.SetAura("raid" .. i, H.NAME.FORT_GROUP, 3600, 3600) end
for i = 1, 10 do WoW.range["raid" .. i] = nil end

------------------------------------------------------------
-- #123: solo, the left click casts the single form
--
-- On one person the group form is the same buff for a candle and twice the
-- mana (the two forms last an hour each on Forever), and at will that was
-- every solo click on 03641e1. Unless the group form lasts longer (Shadow
-- Protection's 20 minutes over 10: GroupOutlasts). The rows, the popover, its
-- PostClick and its range dot agree, decided once per rebuild.
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
local sh = H.PriestUI()
sh.config.visible.shadow = false
sh.config.showSolo = true
sh.engine:RefreshSpells()
WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
WoW.groupMembers = 0
sh.ui:Update()
local solo = rowsFor(sh.ui, "fort")[1]
H.check(solo ~= nil, "solo, the window draws the Fortitude row")
H.eq(sh.ui.soloLayout, true, "the rebuild knows it is solo")
H.eq(solo._primary, H.NAME.FORT_SINGLE, "solo, the left click is the single form")
H.eq(solo:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "and the button is wired with it")
H.eq(solo:GetAttribute("unit1"), "player", "on the player")
H.eq(solo._castMembers, nil, "as an ordinary single-target row")
H.eq(sh.engine:ClickSpells(sh.def("fort")), H.NAME.FORT_GROUP,
    "a host asking with one argument gets the answer it always had")

local function soloHint(r)
    WoW.clearTooltip()
    sh.ui:ShowClickHint(r)
    return WoW.tooltipText()
end
local sTip = soloHint(solo)
H.check(sTip:find("Power Word: Fortitude on Karuzo", 1, true) ~= nil, "the hint names the single form on you: " .. sTip)
H.check(not sTip:find("Prayer", 1, true), "and never the Prayer, title included: " .. sTip)

H.runScript(solo, "PreClick", "LeftButton")
H.eq(solo:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "the click casts the single form")
WoW.SetAura("player", H.NAME.FORT_SINGLE, 3600, 3500)
H.runScript(solo, "PreClick", "LeftButton")
H.eq(solo:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "a free top-up, at will, once buffed")
H.runScript(solo, "PostClick", "LeftButton")
H.eq(solo:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "PostClick re-arms the single form")

-- The popover asks the same question.
sh.ui:UpdatePopover(solo, solo._members, solo._def)
local spr = sh.ui.popRows[1]
H.eq(sh.ui.pop.hdrTxt:GetText(), H.NAME.FORT_SINGLE, "the popover's header names the single form")
H.eq(spr:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "its left click casts it")
H.runScript(spr, "PostClick", "LeftButton")
H.eq(spr:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "and its PostClick re-arms the single form, not the Prayer")
local askedRange = {}
local realRange = lib.API.SpellRange
lib.API.SpellRange = function(unit, spell) askedRange[spell] = true; return realRange(unit, spell) end
sh.ui:ApplyPopRowVisuals(spr)
lib.API.SpellRange = realRange
H.check(askedRange[H.NAME.FORT_SINGLE] and not askedRange[H.NAME.FORT_GROUP],
    "its range dot is about the single form")

-- A group form that lasts longer is still worth its candle solo.
sh.def("fort").grpDuration = 7200
sh.ui:Update()
solo = rowsFor(sh.ui, "fort")[1]
H.eq(solo._primary, H.NAME.FORT_GROUP, "solo, a longer group form keeps the left click")
sh.def("fort").grpDuration = nil

-- Joining a group: the rebuild it brings turns the left click back into the
-- group form, and redraws the hint under the mouse.
sh.ui:Update()
solo = rowsFor(sh.ui, "fort")[1]
WoW.clearTooltip()
H.runScript(solo, "OnEnter")
WoW.mouseOver[solo] = true
H.check(WoW.tooltipText():find("Power Word: Fortitude on", 1, true) ~= nil, "hovering, solo: " .. WoW.tooltipText())
H.Party3()
sh.ui:Update()
local joined = rowsFor(sh.ui, "fort")[1]
H.eq(sh.ui.soloLayout, false, "in a party, not solo")
H.eq(joined._primary, H.NAME.FORT_GROUP, "in a party the left click is the group form again")
H.check(WoW.tooltipText():find("Prayer of Fortitude on", 1, true) ~= nil,
    "and the rebuild redrew the hint under the mouse: " .. WoW.tooltipText())
WoW.mouseOver[solo] = nil
H.runScript(solo, "OnLeave")

-- Leaving the party: its rebuild is queued 0.35 s later, and a click in
-- between must not cast the Prayer on the player alone (Codex P2 on #124).
sh.ui:UpdatePopover(joined, joined._members, joined._def)
local jpr = sh.ui.popRows[1]
H.eq(jpr._unit, "player", "the popover's first row is the player")
H.eq(jpr:GetAttribute("spell1"), H.NAME.FORT_GROUP, "in the party the popover's left click is the Prayer")
WoW.groupMembers = 0
WoW.RemoveUnit("party1")
WoW.RemoveUnit("party2")
H.eq(sh.ui.soloLayout, false, "no rebuild yet: the layout still says party")
local leftTip = soloHint(joined)
H.check(leftTip:find("Power Word: Fortitude on Karuzo", 1, true) ~= nil and not leftTip:find("Prayer", 1, true),
    "the hint already names the single form: " .. leftTip)
H.runScript(joined, "PreClick", "LeftButton")
H.eq(joined:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "a click before the rebuild casts the single form")
H.eq(joined:GetAttribute("unit1"), "player", "on the player")
H.runScript(joined, "PostClick", "LeftButton")
H.eq(joined:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "and PostClick re-arms the single form")
H.runScript(jpr, "PreClick", "LeftButton")
H.eq(jpr:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "the open popover's click casts the single form too")
H.runScript(jpr, "PostClick", "LeftButton")
H.eq(jpr:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "and its PostClick re-arms it")

------------------------------------------------------------
-- A party-scope group buff keeps the old behaviour exactly
--
-- Nothing on this client is known to be party-only, but the day one exists,
-- assuming otherwise would silently skip people. The host declares it.
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
WoW.inRaid = true
WoW.groupMembers = 10
for i = 1, 10 do
    local nm = "Raider" .. i .. " Sur"
    WoW.raidRoster[i] = { name = nm, subgroup = math.ceil(i / 5) }
    WoW.SetUnit("raid" .. i, { name = nm, guid = "R" .. i, class = "PRIEST" })
end
local ph = H.PriestUI()
ph.config.visible.shadow = false
for _, d in ipairs(ph.defs) do d.groupScope = "party" end
ph.engine:RefreshSpells()
for i = 1, 10 do WoW.SetAura("raid" .. i, H.NAME.FORT_GROUP, 3600, 3600) end
ph.ui:Update()
local partyRows = rowsFor(ph.ui, "fort")
H.check(#partyRows >= 1, "a party-scope buff still draws its rows")
H.check(partyRows[1]:GetAttribute("spell1") ~= nil,
    "and keeps offering the cast even when everyone has it, as it always did")

------------------------------------------------------------
-- membersFor is asked ONCE per row, and the raid list is built from what it
-- said
--
-- The contract is that one list drives the stats, the popover, the targets and
-- the clicks alike, so they cannot disagree. membersFor is a host CALLBACK: it
-- may answer differently between calls, and a first pass that asked again to
-- build the raid-wide list made the row show somebody needing the buff while
-- the click aimed at a list they were not in.
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
WoW.inRaid = true
WoW.groupMembers = 10
for i = 1, 10 do
    local nm = "Raider" .. i .. " Sur"
    WoW.raidRoster[i] = { name = nm, subgroup = math.ceil(i / 5) }
    WoW.SetUnit("raid" .. i, { name = nm, guid = "R" .. i, class = "PRIEST" })
end
local calls = 0
local ce = lib.Engine.New({
    defs = { { id = "fort", snglID = H.SPELL.FORT_SINGLE, grpID = H.SPELL.FORT_GROUP,
               sngl = H.NAME.FORT_SINGLE, grp = H.NAME.FORT_GROUP, duration = 3600 } },
    bucketSize = 8,
    membersFor = function(_, members)
        calls = calls + 1
        return members
    end,
})
ce:RefreshSpells()
local cui = lib.UI.New({ engine = ce, owner = "Priestly" })
cui:Update()

local rowCount = 0
for _, r in ipairs(cui.rows) do if r._active then rowCount = rowCount + 1 end end
H.check(rowCount > 0, "the window drew rows to count against: " .. rowCount)
H.eq(calls, rowCount,
    "membersFor was asked exactly once per row, not again for the raid list")

-- And the list the click uses contains the members the row displays.
local cRows = rowsFor(cui, "fort")
local cast = cRows[1]._castMembers
H.check(type(cast) == "table", "a raid-wide row carries the roster-wide list")
for _, m in ipairs(cRows[1]._members) do
    local found = false
    for _, c in ipairs(cast) do if c.unit == m.unit then found = true break end end
    H.check(found, "everyone the row displays is in the list its click aims at: " .. m.unit)
end

H.done("test_ui_clicks")
