------------------------------------------------------------
-- test_group_min.lua - the host's groupMin (r45, #126): never use the
-- raid-wide group form, or only when at least N members need it.
--
-- A player's request: the Prayers, Arcane Brilliance and Gift of the Wild
-- cost a reagent, and a click on a mostly buffed raid should top up the one
-- who needs it with the free single form. groupMin() absent keeps r44; false
-- or 0 is "never"; N counts members a group cast would give something to,
-- on live evidence only (Engine:GroupNeeders), and below N the left click is
-- the single form, aimed inside the clicked row.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_group_min.lua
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

local min, respect
local function newRaid()
    raid10()
    local rh = H.PriestUI()
    rh.config.visible.shadow = false
    rh.ui.host.groupMin = function() return min end
    rh.ui.host.buffDuration = function() return respect end
    rh.engine:RefreshSpells()
    rh.ui:Update()
    return rh
end

local function rowsFor(ui)
    local out = {}
    for _, r in ipairs(ui.rows) do
        if r._active and r._def and r._def.id == "fort" then out[#out + 1] = r end
    end
    return out
end

local rh
local function hint(r)
    WoW.clearTooltip()
    rh.ui:ShowClickHint(r)
    return WoW.tooltipText()
end
local function inGroup(unit, g)
    local n = tonumber(unit:match("^raid(%d+)$"))
    return n and math.ceil(n / 5) == g
end
local function reset(unit, rem)
    WoW.ClearAuras(unit)
    if rem then WoW.SetAura(unit, GRP, 3600, rem) end
end

------------------------------------------------------------
-- The host function
------------------------------------------------------------

H.check(not pcall(lib.UI.New, { engine = H.PriestEngine().engine, owner = "Priestly", groupMin = 3 }),
    "groupMin must be a function, like every optional host callback")

min, respect = nil, false
rh = newRaid()
local ui = rh.ui
for _, v in ipairs({ { nil, nil }, { false, 0 }, { 0, 0 }, { 3, 3 }, { 2.7, 2 }, { 1, 1 },
                     { -1, nil }, { 0.5, nil }, { "3", nil }, { true, nil } }) do
    min = v[1]
    H.eq(ui:GroupMin(), v[2], "groupMin() returning " .. tostring(v[1]) .. " reads as " .. tostring(v[2]))
end

------------------------------------------------------------
-- Absent: r44 exactly (at will over a fully buffed raid)
------------------------------------------------------------

min = nil
ui:Update()
local rows = rowsFor(ui)
H.eq(#rows, 2, "two subgroups, two rows")
for i, r in ipairs(rows) do
    H.eq(r:GetAttribute("spell1"), GRP, "row " .. i .. ": no groupMin, the group cast at will as in r44")
end

------------------------------------------------------------
-- Never
------------------------------------------------------------

for _, never in ipairs({ false, 0 }) do
    min = never
    ui:Update()
    rows = rowsFor(ui)
    reset("raid7")   -- missing: r44 would cast the Prayer at them
    for g, r in ipairs(rows) do
        H.runScript(r, "PreClick", "LeftButton")
        H.eq(r:GetAttribute("spell1"), SNGL, "never (" .. tostring(never) .. "), row " .. g .. ": the single form")
        H.check(inGroup(r:GetAttribute("unit1"), g),
            "aimed inside the clicked row: " .. tostring(r:GetAttribute("unit1")))
        local t = hint(r)
        H.check(t:find(SNGL, 1, true) and not t:find("Prayer", 1, true), "the hint names only the single form: " .. t)
    end
    H.eq(rows[2]:GetAttribute("unit1"), "raid7", "the row holding the missing member tops them up")
    reset("raid7", 3600)
end

-- Never comes after the solo rule: a group form that lasts longer (Shadow
-- Protection's 20 minutes over 10) is still not cast.
rh.def("fort").grpDuration = 7200
min = false
ui:Update()
rows = rowsFor(ui)
H.eq(rows[1]:GetAttribute("spell1"), SNGL, "never also keeps a longer group form off the left click")
min = nil
ui:Update()
H.eq(rowsFor(ui)[1]:GetAttribute("spell1"), GRP, "while without groupMin that def keeps the group form")
rh.def("fort").grpDuration = nil

------------------------------------------------------------
-- At least N
------------------------------------------------------------

min = 3
ui:Update()
rows = rowsFor(ui)
for g, r in ipairs(rows) do
    H.eq(r:GetAttribute("spell1"), SNGL, "N=3, nobody needs it: row " .. g .. " is wired with the single form")
    H.check(inGroup(r:GetAttribute("unit1"), g), "inside its own subgroup: " .. tostring(r:GetAttribute("unit1")))
end
WoW.inCombat = true
local ct = hint(rows[1])
H.eq(ct:match("^(.-) / "), SNGL, "in combat the hint's title is the single form the row carries: " .. ct)
WoW.inCombat = false
min = 1
ui:Update()
H.eq(rowsFor(ui)[1]:GetAttribute("spell1"), SNGL, "N=1 on a fully buffed raid: the single form, unlike no groupMin")

min = 3
reset("raid7"); reset("raid8")   -- two missing, in subgroup 2
ui:Update()
rows = rowsFor(ui)
H.eq(rows[2]:GetAttribute("spell1"), SNGL, "two need it, under three: the single form")
H.check(rows[2]:GetAttribute("unit1") == "raid7" or rows[2]:GetAttribute("unit1") == "raid8",
    "on one of the missing in the row: " .. tostring(rows[2]:GetAttribute("unit1")))
H.check(inGroup(rows[1]:GetAttribute("unit1"), 1), "row 1's top-up stays in subgroup 1")

-- Exactly ten minutes is not under, so it does not count.
reset("raid3", 600)
H.runScript(rows[1], "PreClick", "LeftButton")
H.eq(rows[1]:GetAttribute("spell1"), SNGL, "a group form at 600 s does not count")

-- The popover is open on row 1, and the hint is up.
ui:RowEnter(rows[1])
WoW.mouseOver[rows[1]] = true
H.eq(ui.pop.hdrTxt:GetText(), SNGL, "the popover's header names the single form")
for i, pr in ipairs(ui.popRows) do
    if pr._active then H.eq(pr:GetAttribute("spell1"), SNGL, "popover button " .. i .. " casts it") end
end

-- A third member, in the OTHER subgroup's row's reach, crosses under ten
-- minutes with no event and no rebuild: the threshold is met at click time.
reset("raid3", 599)
H.eq(rh.engine:GroupNeeders(rows[1]._raidList, rows[1]._def), 3, "three need it now")
local t = hint(rows[1])
H.check(t:find("Prayer of Fortitude", 1, true), "the hint names the group form: " .. t)
H.runScript(rows[1], "PreClick", "LeftButton")
H.eq(rows[1]:GetAttribute("spell1"), GRP, "the click casts the group form")
H.check(rows[1]:GetAttribute("unit1") == "raid7" or rows[1]:GetAttribute("unit1") == "raid8",
    "aimed across the roster at a missing member: " .. tostring(rows[1]:GetAttribute("unit1")))
H.runScript(rows[1], "PostClick", "LeftButton")
H.eq(rows[1]:GetAttribute("spell1"), GRP, "PostClick wires the group form for combat")

-- The tick moves the open popover with it: header, buttons and range dots.
WoW.clearTooltip()
local asked = {}
local realRange = lib.API.SpellRange
lib.API.SpellRange = function(unit, spell) asked[spell] = true; return realRange(unit, spell) end
ui:RefreshTimers()
lib.API.SpellRange = realRange
H.eq(ui.pop.hdrTxt:GetText(), GRP, "the tick turns the popover's header to the group form")
for i, pr in ipairs(ui.popRows) do
    if pr._active then H.eq(pr:GetAttribute("spell1"), GRP, "and its button " .. i) end
end
H.check(asked[GRP], "its range dots ask about the group form")
H.check(WoW.tooltipText():find("Prayer of Fortitude on", 1, true), "and redraws the hint under the mouse: " .. WoW.tooltipText())

-- Out of reach, the third no longer counts: back to the single form, the
-- tick rewiring the popover too.
WoW.range.raid3 = false
ui:RefreshTimers()
H.eq(ui.pop.hdrTxt:GetText(), SNGL, "a needer out of range: the header goes back to the single form")
for i, pr in ipairs(ui.popRows) do
    if pr._active then H.eq(pr:GetAttribute("spell1"), SNGL, "and so does button " .. i) end
end
local function dotAsks(pr)
    local seen = {}
    lib.API.SpellRange = function(unit, spell) seen[spell] = true; return realRange(unit, spell) end
    ui:ApplyPopRowVisuals(pr)
    lib.API.SpellRange = realRange
    return seen
end
local dot = dotAsks(ui.popRows[2])
H.check(dot[SNGL] and not dot[GRP], "the range dot is about the single form again")

-- Combat starts before any tick or rebuild: the row still carries the group
-- form PostClick wired, and the hint's title says what it carries.
WoW.inCombat = true
t = hint(rows[1])
H.eq(t:match("^(.-) / "), GRP, "in combat the hint's title is the wired spell1")
H.eq(ui.pop.hdrTxt:GetText(), SNGL, "the popover's header and its buttons agree when the fight starts")
WoW.inCombat = false
ui.popRows[1]:SetAttribute("spell1", GRP)   -- one button rewired alone, then the fight
WoW.inCombat = true
ui:RefreshTimers()
H.eq(ui.pop.hdrTxt:GetText(), SNGL .. " / " .. GRP, "in combat, buttons that disagree name both forms")
local realReach, dotSpell = lib.EngineMethods.Reach, nil
lib.EngineMethods.Reach = function(self, unit, def, spell) dotSpell = spell; return realReach(self, unit, def, spell) end
ui:ApplyPopRowVisuals(ui.popRows[1])
lib.EngineMethods.Reach = realReach
H.eq(dotSpell, GRP, "in combat a button's range dot is about the spell it carries")
WoW.inCombat = false
WoW.mouseOver[rows[1]] = nil
WoW.range.raid3 = true

-- The popover's own clicks decide the form again.
ui:RefreshTimers()
local pr1 = ui.popRows[1]
H.eq(pr1:GetAttribute("spell1"), GRP, "three needers: the popover casts the group form")
local pu = pr1._unit
reset("raid3", 3600)
H.runScript(pr1, "PreClick", "LeftButton")
H.eq(pr1:GetAttribute("spell1"), SNGL, "its PreClick re-decides: two needers, the single form")
H.eq(pr1:GetAttribute("unit1"), pu, "on the member the player chose")
reset("raid3", 599)
H.runScript(pr1, "PostClick", "LeftButton")
for i, pr in ipairs(ui.popRows) do
    if pr._active then H.eq(pr:GetAttribute("spell1"), GRP, "its PostClick rewires every button: " .. i) end
end
H.eq(ui.pop.hdrTxt:GetText(), GRP, "and the header with them")

-- A popover an r44 copy opened has no def of its own until r45's first
-- rebuild; its first click must still cast (Codex P2 on #128).
ui.pop._def = nil
H.runScript(pr1, "PreClick", "LeftButton")
H.eq(pr1:GetAttribute("spell1"), GRP, "an r44-built popover's first click under r45 still casts")
ui:SyncPopover()
H.eq(ui.pop.hdrTxt:GetText(), GRP, "and the tick still syncs it from the anchor row")

-- A button disarmed out of combat (a dead member) stays disarmed in combat,
-- and its range dot must not show it castable (Codex P3 on #128).
local pr2 = ui.popRows[2]
pr2:SetAttribute("spell1", nil)
WoW.inCombat = true
ui:ApplyPopRowVisuals(pr2)
H.eq(pr2.rangeTxt:GetText(), "?", "in combat a disarmed button's range dot is unknown, not in range")
ui:ApplyPopRowVisuals(pr1)
H.eq(pr1.rangeTxt:GetText(), "R", "while an armed one in range shows R")
WoW.inCombat = false

------------------------------------------------------------
-- Who counts
------------------------------------------------------------

local E, fort = rh.engine, rh.def("fort")
local list = rows[1]._raidList
local function count() return E:GroupNeeders(list, fort) end
for i = 1, 10 do reset("raid" .. i, 3600); WoW.range["raid" .. i] = true end
H.eq(count(), 0, "a fully buffed raid: nobody")
reset("raid2")
H.eq(count(), 1, "a missing member counts")
WoW.range.raid2 = false
H.eq(count(), 0, "not out of range")
WoW.range.raid2 = nil
H.eq(count(), 0, "nor where range is unknown")
WoW.range.raid2 = true
WoW.SetUnit("raid2", { name = "Raider2 Sur", guid = "R2", class = "PRIEST", dead = true })
H.eq(count(), 0, "nor dead")
WoW.SetUnit("raid2", { name = "Raider2 Sur", guid = "R2", class = "PRIEST", connected = false })
H.eq(count(), 0, "nor offline")
WoW.SetUnit("raid2", { name = "Raider2 Sur", guid = "R2", class = "PRIEST" })
reset("raid2", 3600)

-- Single form alone: counts only when the group form lasts longer; once
-- either way, even when it is also under ten minutes.
WoW.ClearAuras("raid4")
WoW.SetAura("raid4", SNGL, 1800, 1700)
H.eq(count(), 0, "a single form alone, equal durations: buffed")
fort.grpDuration = 7200
H.eq(count(), 1, "a single form alone, the group form longer: counts")
WoW.ClearAuras("raid4")
WoW.SetAura("raid4", SNGL, 1800, 300)
H.eq(count(), 1, "counted once when it is also under ten minutes")
fort.grpDuration = nil
H.eq(count(), 1, "under ten minutes alone, it counts")
reset("raid4", 3600)

-- Remembered, not seen: never.
reset("raid5")
H.eq(count(), 1, "missing, read live")
WoW.secret, WoW.auraReadsThrow = true, true
H.eq(count(), 0, "a remembered absence does not count")
WoW.secret, WoW.auraReadsThrow = false, false

------------------------------------------------------------
-- A row an r44 copy built (Codex F6 on #126)
------------------------------------------------------------

for i = 1, 10 do reset("raid" .. i, 3600) end
min, respect = nil, true
ui:Update()
rows = rowsFor(ui)
H.eq(rows[1]:GetAttribute("spell1"), nil, "Buff Duration on, a fully buffed raid: quiet")
rows[1]._raidList = nil   -- as r44 left it: only _castMembers
H.check(rows[1]._castMembers ~= nil, "the r44 row carries its raid list as _castMembers")
H.runScript(rows[1], "PreClick", "LeftButton")
H.eq(rows[1]:GetAttribute("spell1"), nil, "its first click under r45 stays quiet, aimed across the roster")
respect = false

------------------------------------------------------------
-- A covering aura must be read, not remembered, for the member to count
------------------------------------------------------------

local MIGHT, WARCHIEF = 460939, 16609
WoW.DefineSpell(MIGHT, "Might of Stormwind")
WoW.DefineSpell(WARCHIEF, "Warchief's Blessing")
fort.coveredBy = { MIGHT, WARCHIEF }
E:RefreshSpells()
reset("raid6")
H.eq(count(), 1, "missing, no cover read on them: counts")
local realRead = lib.API.ReadBuff
lib.API.ReadBuff = function(unit, names, pass)
    if names[1] == "Might of Stormwind" or names[1] == "Warchief's Blessing" then return "BLOCKED" end
    return realRead(unit, names, pass)
end
local cover, _, live = E:CoverOf("raid6", fort)
H.eq(cover, false, "a blocked cover read answers the remembered \"no cover\"")
H.eq(live, nil, "but not as a live read")
H.eq(count(), 0, "so the member does not count")
lib.API.ReadBuff = realRead
fort.coveredBy = nil
E:RefreshSpells()

------------------------------------------------------------
-- Solo: a row there is raid-wide too, and never still holds
------------------------------------------------------------

do
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
    local sh = H.PriestUI()
    sh.config.visible.shadow = false
    sh.config.showSolo = true
    sh.ui.host.groupMin = function() return min end
    sh.engine:RefreshSpells()
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.groupMembers = 0
    sh.def("fort").grpDuration = 7200   -- the group form outlasts: solo keeps it
    min = nil
    sh.ui:Update()
    H.eq(rowsFor(sh.ui)[1]:GetAttribute("spell1"), GRP, "solo, a longer group form keeps the left click")
    min = false
    sh.ui:Update()
    H.eq(rowsFor(sh.ui)[1]:GetAttribute("spell1"), SNGL, "never takes it to the single form, solo too")
end

H.done("test_group_min")
