------------------------------------------------------------
-- test_revived_click.lua - in combat, a row's right click goes to a member who
-- died and came back during the fight (r55, #166).
--
-- The snippets run here as the client runs them: the kit compiles them in the
-- restricted scope, with the state drivers polled every 0.2 s.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_revived_click.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
-- An r52 window first: this copy then takes over with its frames already built.
H.loadLibGlass()
assert(loadfile("LibStub/LibStub.lua"))()
assert(loadfile("tests/fixtures/LibGroupBuffs-r52.lua"))("Test", {})
local old
do
    WoW.reset()
    WoW.useKeyDown = false
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
    H.Party3()
    old = H.PriestUI()
    old.config.visible.shadow, old.config.visible.spirit = false, false
    old.engine:RefreshSpells()
    old.ui:Update()
end
local lib = H.loadLibrary()
local SNGL, GRP = H.NAME.FORT_SINGLE, H.NAME.FORT_GROUP

local rh, ui, info
local function set(u, over)
    for k, v in pairs(over) do info[u][k] = v end
    WoW.SetUnit(u, info[u])
end
-- One poll of the state drivers.
local function poll() WoW.tick(0.25) end
local function dead(...) for _, u in ipairs({ ... }) do set(u, { dead = true, ghost = false }) end poll() end
local function alive(...) for _, u in ipairs({ ... }) do set(u, { dead = false, ghost = false }) end poll() end
local function die(...) dead(...) alive(...) end
local function gone(u) WoW.units[u] = nil poll() end

local function start(opts)
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP" })
    WoW.now = 1000
    rh = H.PriestUI()
    rh.config.visible.shadow, rh.config.visible.spirit = false, false
    if opts and opts.spirit then
        H.TeachSpells({ "SPIRIT_SINGLE" })
        rh.config.visible.spirit = true
    end
    if opts and opts.solo then rh.engine.showSolo = function() return true end end
    ui = rh.ui
    rh.engine:RefreshSpells()
    ui:Update()
end
-- The player, party1, party2, party3.
local function party(opts)
    WoW.reset()
    WoW.useKeyDown = opts and opts.keyDown or false
    info = {
        player = { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" },
        party1 = { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" },
        party2 = { name = "Mirel Dawnsong", guid = "P2", class = "MAGE" },
        party3 = { name = "Orla Quickfoot", guid = "P3", class = opts and opts.class or "ROGUE" },
    }
    for u in pairs(info) do set(u, {}) WoW.range[u] = true end
    WoW.groupMembers = 4
    start(opts)
end
-- Two subgroups of five: raid1-5 and raid6-10.
local function raid()
    WoW.reset()
    WoW.useKeyDown = false
    WoW.inRaid, WoW.groupMembers = true, 10
    info = {}
    for i = 1, 10 do
        local n = "Member" .. i .. " Raider"
        info["raid" .. i] = { name = n, guid = "R" .. i, class = "WARRIOR" }
        set("raid" .. i, {})
        WoW.range["raid" .. i] = true
        WoW.raidRoster[i] = { name = n, rank = 0, subgroup = i <= 5 and 1 or 2 }
    end
    start()
end
local function pull() WoW.secret, WoW.auraReadsThrow, WoW.inCombat = true, true, true poll() end
local function ends() WoW.secret, WoW.auraReadsThrow, WoW.inCombat = false, false, false poll() end
local function row(n, id)
    for _, r in ipairs(ui.rows) do
        if r._active and r._def.id == (id or "fort") then
            n = (n or 1) - 1
            if n == 0 then return r end
        end
    end
end
-- A whole click, both edges: what it cast, and how many casts it was.
local function click(r, button)
    WoW.secureActions = {}
    WoW.click(r, button or "RightButton", true)
    WoW.click(r, button or "RightButton", false)
    local a = WoW.secureActions[1]
    return a and a.unit, a and a.spell, #WoW.secureActions
end
local function goes(r, unit, what)
    local u, s, n = click(r)
    H.eq(u, unit, what)
    H.check(s == SNGL and n == 1, what .. ": the single form, once (" .. tostring(s) .. ", " .. n .. ")")
end

------------------------------------------------------------
-- The window r52 built, before anything resets the client
------------------------------------------------------------
ui = old.ui
info = { party2 = { name = "Mirel Dawnsong", guid = "P2", class = "MAGE" } }
for _, u in ipairs({ "player", "party1", "party2" }) do WoW.range[u] = true end
H.check(#ui.rows > 0 and ui.revive == nil, "r52's window, without the snippets")
ui:Update()
pull()
die("party2")
goes(row(), "party2", "a window r52 built follows them after one rebuild")

------------------------------------------------------------
-- One revival, with either mouse edge casting
------------------------------------------------------------
for _, keyDown in ipairs({ false, true }) do
    local w = keyDown and " (casts on press)" or " (casts on release)"
    party({ keyDown = keyDown })
    local r = row()
    local today = r:GetAttribute("unit2")
    H.check(today ~= nil and today ~= "party2", "somebody else was wired before the pull" .. w)
    pull()
    goes(r, today, "nobody died: as before" .. w)
    dead("party2")
    goes(r, today, "a death alone changes nothing" .. w)
    alive("party2")
    goes(r, "party2", "back: they come first" .. w)
    goes(r, "party2", "and a second time, the first may not have gone out" .. w)
    goes(r, today, "then as before" .. w)
    die("party2")
    goes(r, "party2", "a second death and revival counts afresh" .. w)
    H.check(r:GetAttribute("unit2") == today and r:GetAttribute("spell2") == SNGL, "the wired aim was never touched" .. w)
    H.eq(#WoW.combatWrites, 0, "no attribute written by addon code" .. w)
    H.eq(#WoW.combatTouches, 0, "no protected frame touched" .. w)
    H.eq(#WoW.blocked, 0, "nothing blocked" .. w)
end

-- The left click is what it was.
party()
local left = row():GetAttribute("unit1")
pull()
die("party2")
local u, s = click(row(), "LeftButton")
H.check(s == GRP and u == left, "the left click is unchanged: " .. tostring(s) .. " on " .. tostring(u))
goes(row(), "party2", "and didn't use up the revival")
-- A modified right click casts nothing, as before, and uses nothing up.
WoW.modifier = true
H.check(click(row()) == nil, "a modified right click casts nothing")
click(row())
WoW.modifier = nil
goes(row(), "party2", "a modified click isn't counted")

------------------------------------------------------------
-- Several, and who isn't followed
------------------------------------------------------------
party()
local today = row():GetAttribute("unit2")
pull()
dead("party1", "party2")
alive("party2")
alive("party1")
goes(row(), "party2", "first back, first")
goes(row(), "party1", "then the other, before a second try")
goes(row(), "party2", "second round")
goes(row(), "party1", "second round, the other")
goes(row(), today, "then as before")

party()
today = row():GetAttribute("unit2")
pull()
dead("party1", "party2")
alive("party2", "party1")
dead("party2")
goes(row(), "party1", "died again: off the list")
alive("party2")
goes(row(), "party2", "until they're back again")

-- Released: a ghost isn't followed, even if the driver called them alive.
party()
today = row():GetAttribute("unit2")
pull()
dead("party2")
set("party2", { dead = false, ghost = true })
poll()
goes(row(), today, "a ghost is not back")
alive("party2")
goes(row(), "party2", "in their body again: they are")
party()
today = row():GetAttribute("unit2")
pull()
die("party2")
set("party2", { dead = true })          -- dead, not polled yet
goes(row(), today, "dead at the click: not cast on, whatever the driver still says")
set("party2", { dead = false, ghost = true })
goes(row(), today, "nor a ghost")

-- A hunter may only have been feigning, and a snippet can't ask.
party({ class = "HUNTER" })
today = row():GetAttribute("unit2")
pull()
die("party3")
goes(row(), today, "a hunter: as before")

-- The roster changing with the button held. The release keeps the press's pick,
-- so a click is counted for whoever it was cast on, whichever edge casts.
local function held(during, unit, what)
    WoW.secureActions = {}
    WoW.click(row(), "RightButton", true)
    during()
    WoW.click(row(), "RightButton", false)
    local a = WoW.secureActions
    H.check(#a == 1 and a[1].unit == unit and a[1].spell == SNGL,
        what .. ": one cast, on " .. tostring(unit) .. " (" .. #a .. ", " .. tostring(a[1] and a[1].unit) .. ")")
end
for _, keyDown in ipairs({ false, true }) do
    local w = keyDown and " (casts on press)" or " (casts on release)"
    party({ keyDown = keyDown })
    today = row():GetAttribute("unit2")
    pull()
    held(function() die("party2") end, today, "held through a revival, as wired" .. w)
    H.eq(row():GetAttribute("unit-revived"), "party2", "and the row still names them next" .. w)
    goes(row(), "party2", "they still have their first click" .. w)
    goes(row(), "party2", "and their second" .. w)
    goes(row(), today, "and no third" .. w)

    -- Somebody else becomes the better pick while the button is down.
    party({ keyDown = keyDown })
    today = row():GetAttribute("unit2")
    pull()
    die("party2")
    goes(row(), "party2", "their first" .. w)
    held(function() die("party1") end, "party2", "held while another came back: whom the press took" .. w)
    goes(row(), "party1", "the other's first" .. w)
    goes(row(), "party1", "the other's second" .. w)
    goes(row(), today, "nobody has a third" .. w)

    -- The press's member dies again before the release, another is waiting.
    party({ keyDown = keyDown })
    today = row():GetAttribute("unit2")
    pull()
    die("party2")
    die("party1")
    held(function() dead("party2") end, keyDown and "party2" or today, "held while they died again" .. w)
    H.eq(row():GetAttribute("unit-revived"), "party1", "the other is named next" .. w)
    goes(row(), "party1", "and has both clicks" .. w)
    goes(row(), "party1", "and has both clicks, the second" .. w)
    goes(row(), today, "then as before" .. w)

    -- A press with a modifier went nowhere, so neither does its release.
    party({ keyDown = keyDown })
    pull()
    die("party2")
    WoW.modifier = true
    WoW.click(row(), "RightButton", true)
    WoW.modifier = nil
    WoW.click(row(), "RightButton", false)
    goes(row(), "party2", "a modified press isn't counted" .. w)
    goes(row(), "party2", "nor takes one of the two" .. w)
end

-- A plain press that ends another way: with a modifier down, or off the row,
-- where no release arrives. It may have cast, so it is one of the two.
for _, keyDown in ipairs({ false, true }) do
    for _, off in ipairs({ false, true }) do
        local w = (off and ", let go off the row" or ", let go with a modifier")
            .. (keyDown and " (casts on press)" or " (casts on release)")
        party({ keyDown = keyDown })
        today = row():GetAttribute("unit2")
        pull()
        die("party2")
        WoW.secureActions = {}
        WoW.click(row(), "RightButton", true)
        if not off then
            WoW.modifier = true
            WoW.click(row(), "RightButton", false)
            WoW.modifier = nil
        end
        H.eq(#WoW.secureActions, keyDown and 1 or 0, "what it cast" .. w)
        goes(row(), "party2", "one more" .. w)
        goes(row(), today, "and never a third" .. w)
    end
end

-- A release with no press (a macro's /click): the redirect, and it's counted.
party()
today = row():GetAttribute("unit2")
pull()
goes(row(), today, "a whole click first, which leaves nothing behind")
die("party2")
for n = 1, 3 do
    WoW.secureActions = {}
    WoW.click(row(), "RightButton", false)
    H.eq(WoW.secureActions[1] and WoW.secureActions[1].unit, n < 3 and "party2" or today, "a release alone, " .. n)
end

-- Only the group form known: a redirect would spend a reagent.
party()
WoW.knownSpells[H.SPELL.FORT_SINGLE] = nil
rh.engine:RefreshSpells()
ui:Update()
H.check(row() and row()._secondary == GRP, "both clicks cast the group form")
H.eq(row() and row():GetAttribute("lgb-units"), nil, "nobody is followed with it")

-- Dead before the pull, back during it: they need it as much.
party()
dead("party2")
ui:Update()
pull()
alive("party2")
goes(row(), "party2", "dead at the pull, back during it")

-- Each buff has its own clicks.
party({ spirit = true })
local fort, spirit = row(1, "fort"), row(1, "spirit")
H.check(fort and spirit, "two rows")
pull()
die("party2")
goes(fort, "party2", "one buff")
goes(fort, "party2", "twice")
H.eq((click(spirit)), "party2", "the other buff still goes to them")

------------------------------------------------------------
-- The end of the fight
------------------------------------------------------------
party()
today = row():GetAttribute("unit2")
pull()
die("party2")
ends()
H.eq(row():GetAttribute("unit-revived"), nil, "over: forgotten, with no click")
pull()
goes(row(), today, "and a new pull with no rebuild in between doesn't bring them back")

party()
pull()
die("party2")
H.eq(row():GetAttribute("unit-revived"), "party2", "aimed at them")
WoW.secret, WoW.auraReadsThrow, WoW.inCombat = false, false, false
for _, u in ipairs({ "player", "party2", "party3" }) do WoW.SetAura(u, GRP, 3600, 3000) end
goes(row(), "party1", "over, not polled yet: the click picks for itself")
WoW.auras.party2 = nil
ends()
H.eq(row():GetAttribute("unit-revived"), nil, "the fight ended: forgotten")
die("party1")
H.eq(row():GetAttribute("unit-revived"), nil, "a death and revival out of combat: PreClick's business")
WoW.SetAura("party1", GRP, 3600, 3000)
WoW.SetAura("player", GRP, 3600, 3000)
WoW.SetAura("party3", GRP, 3600, 3000)
goes(row(), "party2", "out of combat the click picks for itself")
ui:Update()
today = row():GetAttribute("unit2")
pull()
goes(row(), today, "the next fight starts with nobody")

------------------------------------------------------------
-- A raid: the row's own group, and a roster that changes
------------------------------------------------------------
raid()
local one, two = row(1), row(2)
local t1, t2 = one:GetAttribute("unit2"), two:GetAttribute("unit2")
pull()
die("raid8")
goes(one, t1, "another group's row: as before")
goes(two, "raid8", "their own group's row")
die("raid1")
goes(one, "raid1", "raid1, in the first group")
goes(two, "raid8", "raid8 still, in the second")
goes(two, t2, "and raid1 isn't taken for the second group's raid10")

-- Moved to another subgroup in the fight: the rows are as they were at the
-- pull, so the one that still lists them follows them.
raid()
one, two = row(1), row(2)
t1, t2 = one:GetAttribute("unit2"), two:GetAttribute("unit2")
pull()
WoW.raidRoster[8].subgroup = 1
die("raid8")
ui:Update()
local listed
for _, m in ipairs(two._members) do listed = listed or m.unit == "raid8" end
H.check(listed, "moved in combat: still listed in the row they were in")
goes(two, "raid8", "and followed there")
goes(one, t1, "not in the row of their new subgroup")
goes(two, "raid8", "the second click")
ends()
ui:Update()
one, two = row(1), row(2)
pull()
die("raid8")
goes(one, "raid8", "after a rebuild, in the new one")
goes(two, two:GetAttribute("unit2"), "and no longer in the old")

raid()
one, two = row(1), row(2)
t1, t2 = one:GetAttribute("unit2"), two:GetAttribute("unit2")
pull()
-- raid7 leaves: everybody after them moves up one, so raid8 is somebody else.
die("raid8")
local raid8 = WoW.units.raid8
WoW.units.raid8 = nil                   -- nobody there just now, the size unchanged
goes(two, t2, "no such unit at the click: as before")
WoW.units.raid8 = raid8
WoW.units.raid10 = nil                  -- left, not polled yet
goes(two, t2, "somebody left: not followed, even before the next poll")
poll()
goes(two, t2, "nor after it")
die("raid3")
goes(one, t1, "nor anybody after that, in this fight")
set("raid10", {})
poll()
goes(one, t1, "not even if the size is what it was")
ends()
ui:Update()
pull()
die("raid3")
goes(one, "raid3", "after a rebuild, followed again")

raid()
two = row(2)
t2 = two:GetAttribute("unit2")
pull()
die("raid8")
info.raid11 = { name = "Late Comer", guid = "R11", class = "WARRIOR" }
set("raid11", {})
poll()
goes(two, t2, "somebody joined: no longer followed")

party()
today = row():GetAttribute("unit2")
pull()
die("party1")
gone("party3")
goes(row(), today, "a party member left")
party()
today = row():GetAttribute("unit2")
pull()
die("party1")
info.party4 = { name = "Late Comer", guid = "P4", class = "ROGUE" }
set("party4", {})
poll()
goes(row(), today, "a party member joined")
party()
today = row():GetAttribute("unit2")
pull()
die("party1")
info.raid1 = { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" }
set("raid1", {})
poll()
goes(row(), today, "the party became a raid")

-- The sizes at the edges ask for no unit the client doesn't have.
local function groupDriver() return WoW.stateDrivers[ui.revive.header]["state-lgbgroup"] end
raid()
H.eq(groupDriver(), "[@raid11,exists] changed; [@raid10,noexists] changed; same", "a raid of 10")
for i = 11, 40 do
    info["raid" .. i] = { name = "Member" .. i .. " Raider", guid = "R" .. i, class = "WARRIOR" }
    set("raid" .. i, {})
    WoW.raidRoster[i] = { name = info["raid" .. i].name, rank = 0, subgroup = math.ceil(i / 5) }
end
WoW.groupMembers = 40
ui:Update()
H.eq(groupDriver(), "[@raid40,noexists] changed; same", "a full raid")
H.eq(ui.revive.header:GetAttribute("lgb-stale"), nil, "and the rebuild leaves nothing stale")
party()
WoW.groupMembers = 5
info.party4 = { name = "Fifth Member", guid = "P4", class = "ROGUE" }
set("party4", {})
ui:Update()
H.eq(groupDriver(), "[@raid1,exists] changed; [@party4,noexists] changed; same", "a full party")
pull()
die("party2")
goes(row(), "party2", "a group that grew before the pull is the one that's checked")
ends()

-- Drivers follow the members, and are dropped with them.
local function drivers()
    local n = 0
    for k in pairs(WoW.stateDrivers[ui.revive.header]) do if not k:find("lgb") then n = n + 1 end end
    return n
end
H.eq(drivers(), 5, "one driver per member")
WoW.units.party4, WoW.units.party3 = nil, nil
WoW.groupMembers = 3
ui:Update()
H.eq(drivers(), 3, "two left: two drivers fewer")

------------------------------------------------------------
-- Rebuilds, previews, pets
------------------------------------------------------------
local wraps, kitWrap = {}, SecureHandlerWrapScript
SecureHandlerWrapScript = function(f, ...) wraps[f] = (wraps[f] or 0) + 1 return kitWrap(f, ...) end
party()
for _ = 1, 3 do ui:Update() end
SecureHandlerWrapScript = kitWrap
H.eq(wraps[row()], 1, "rebuilt four times: wrapped once")
pull()
die("party2")
goes(row(), "party2", "and one cast")

party()
local frame = ui.rows[1]
ui:SetPreview(5)
H.eq(frame:GetAttribute("lgb-units"), nil, "a preview's rows follow nobody")
ui:Update()
H.eq(frame:GetAttribute("lgb-units"), nil, "nor once it's drawn")
pull()
die("party2")
H.check(click(frame) == nil, "a preview's row casts nothing")
ends()
ui:SetPreview(nil)
ui:Update()
H.check(row():GetAttribute("lgb-units") ~= nil, "back to the live rows")

party()
WoW.SetUnit("partypet1", { name = "Bitey", guid = "PET1", class = "PET" })
WoW.range.partypet1 = true
ui:Update()
local pets = row(2)
H.check(pets and pets._gNum >= lib.Engine.PET_GROUP, "a pet row")
H.eq(pets and pets:GetAttribute("lgb-units"), nil, "pets aren't followed")

-- Solo: nobody to follow.
WoW.reset()
info = { player = { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" } }
set("player", {})
WoW.range.player = true
rh = nil
start({ solo = true })
H.check(row() ~= nil, "a solo row")
H.eq(row() and row():GetAttribute("lgb-units"), nil, "solo: nobody to follow")

-- A client without secure handlers keeps today's click.
party()
local wrap = SecureHandlerWrapScript
SecureHandlerWrapScript = false
ui.revive = nil
ui:Update()
H.eq(ui.revive, nil, "no secure handlers: nothing built, nothing thrown")
SecureHandlerWrapScript = wrap

------------------------------------------------------------
-- Each member's own rank (r54, #169)
------------------------------------------------------------
local function ranked(levels)
    party()
    for i, id in ipairs({ 1243, 1244, 1245, 2791, 10937, 10938 }) do WoW.Know(id, SNGL, "Rank " .. i) end
    for u, n in pairs(levels) do set(u, { level = n }) end
    rh.def("fort").snglRanks = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } }
    rh.engine:RefreshSpells()
    ui:Update()
end
local function rank(unit, spell, what)
    local u, s, n = click(row())
    H.check(u == unit and s == spell and n == 1, what .. ": " .. tostring(s) .. " on " .. tostring(u))
end
ranked({ player = 60, party1 = 60, party2 = 21, party3 = 60 })
today = row():GetAttribute("unit2")
H.check(today ~= "party2", "the low one isn't the wired aim")
pull()
dead("party1", "party2")
alive("party2")
alive("party1")
WoW.mouseOver[row()] = true
H.runScript(row(), "OnEnter")
H.check(WoW.tooltipText():find("Right  " .. SNGL .. " rank 3 on Mirel Dawnsong", 1, true) ~= nil,
    "the hint names their rank: " .. WoW.tooltipText())
rank("party2", 1245, "a level 21 gets rank 3")
rank("party1", SNGL, "a 60 the highest, by name")
rank("party2", 1245, "rank 3 again")
rank("party1", SNGL, "the highest again")
rank(today, SNGL, "then as before")
H.eq(row():GetAttribute("spell-revived"), nil, "and nothing left on the row")
WoW.mouseOver[row()] = nil

ranked({ player = 60, party1 = 60, party2 = 60, party3 = 60 })
rh.def("fort").snglRanks = { { 2791, 36 }, { 10937, 48 }, { 10938, 60 } }
set("party2", { level = 5 })
rh.engine:RefreshSpells()
ui:Update()
today = row():GetAttribute("unit2")
pull()
die("party2")
rank(today, SNGL, "too low for every rank: not followed")
ends()

------------------------------------------------------------
-- What the tooltip says
------------------------------------------------------------
party()
today = row():GetAttribute("unit2")
WoW.mouseOver[row()] = true
H.runScript(row(), "OnEnter")
pull()
local function says(unit, what)
    H.check(WoW.tooltipText():find("Right  " .. SNGL .. " on " .. info[unit].name, 1, true) ~= nil,
        what .. ": " .. WoW.tooltipText())
end
local function tick() WoW.clearTooltip() ui:RefreshTimers() end
tick()
says(today, "as wired")
die("party2")
tick()
says("party2", "names who came back")
click(row())
says("party2", "still, for the second try")
WoW.clearTooltip()
click(row())
says(today, "redrawn by the click itself, then as wired")

H.done("revived in combat")
