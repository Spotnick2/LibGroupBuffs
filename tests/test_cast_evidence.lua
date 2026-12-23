------------------------------------------------------------
-- test_cast_evidence.lua - the player's own cast as evidence, and a remembered
-- MISS drawn apart from a live one (r47, #130).
--
-- Measured (#130, BuffyProbe `landed`, run #824, build 71542): in combat every
-- aura walk threw, the cache kept `missing` for the member just buffed, and
-- the row said 1 missing. Our own instant cast's UNIT_SPELLCAST_SUCCEEDED
-- spell id and cast GUID read plain in combat; SENT names a friendly target
-- plainly, and a group spell's SENT has no target.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_cast_evidence.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local lib = H.loadLibrary()
local S = lib.Engine.STATES
local UI = lib.UI

local SNGL, GRP = H.NAME.SHADOW_SINGLE, H.NAME.SHADOW_GROUP
local SNGL_ID, GRP_ID = H.SPELL.SHADOW_SINGLE, H.SPELL.SHADOW_GROUP
local BOUNCED = "A more powerful spell is already active"
rawset(_G, "SPELL_FAILED_AURA_BOUNCED", BOUNCED)

local NAMES = { player = "Karuzo Elegia", party1 = "Sten Thornbeard", party2 = "Mirel Dawnsong" }
local UNITS = { "player", "party1", "party2" }

-- Reads closed out of combat (an encounter restriction): the flag is set and
-- every walk throws, with no combat lockdown.
local function closed(on)
    WoW.secret = on and true or false
    WoW.auraReadsThrow = on and true or false
end

local host, E, shadow
local function setup()
    WoW.reset()
    H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
    host = H.PriestEngine()
    E = host.engine
    E:RefreshSpells()
    H.Party3()
    WoW.now = 1000
    shadow = host.def("shadow")
    shadow.grpDuration = 1200
    shadow.groupScope = nil
    -- Seen without it before the pull: a live NONE, cached as `missing`.
    for _, u in ipairs(UNITS) do
        local _, _, st, _, basis = E:BuffRem(u, shadow)
        assert(st == S.MISSING and basis == "live")
    end
end

local function state(unit)
    local _, _, st, _, basis = E:BuffRem(unit, shadow)
    return st, basis
end

local guid = 0
local function nextGuid() guid = guid + 1; return "Cast-" .. guid end
local function ev(...) return E:RefusalEvent(...) end

------------------------------------------------------------
-- The raid-wide Prayer in combat: the reported case
------------------------------------------------------------
setup()
H.secrecy(true)
for _, u in ipairs(UNITS) do
    local st, basis = state(u)
    H.check(st == S.MISSING and basis == "remembered", u .. ": remembered MISS in combat, before the cast")
end
local g = nextGuid()
-- A group spell's SENT has no target (measured): nothing to join.
H.eq(ev("UNIT_SPELLCAST_SENT", "player", nil, g, GRP_ID), false, "the Prayer's SENT teaches nothing")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", g, GRP_ID), true, "its SUCCEEDED changes what is known")
for _, u in ipairs(UNITS) do
    local rem, dur, st, spell, basis = E:BuffRem(u, shadow)
    H.check(st == S.UNKNOWN and basis == "cast", u .. ": UNKNOWN \"cast\" after the Prayer, never HAS")
    H.eq(rem, 1200, u .. ": the time the Prayer would have left, an estimate (r51)")
    H.eq(spell, GRP, u .. ": the spell cast")
    H.eq(dur, 1200, u .. ": the Prayer's own seed, not the single's 600")
end
local members = {}
for _, u in ipairs(UNITS) do members[#members + 1] = { unit = u, name = NAMES[u] } end
local st = E:GroupStat(members, shadow)
H.eq(st.nMiss, 0, "no MISS for anybody the Prayer reached")
H.eq(st.nUnknown, 3, "they are unknown instead")
H.check(st.nEst == 3 and st.estR == 1200, "all three estimated")
H.check(st.minR == 0 and st.allHave == false, "and no aura's time, nor everybody buffed")
H.eq(st.byUnit.party1.basis, "cast", "GroupStat keeps the basis")

-- A second window forwarding the same event: the same answer.
ev("UNIT_SPELLCAST_SUCCEEDED", "player", g, GRP_ID)
H.eq(E.castSeen.P1.shadow.stamp, 1000, "a duplicate rewrites the same entry")

-- Past the time the Prayer would last, r45's answer stands again.
WoW.now = 1000 + 1199
H.eq(select(2, state("party1")), "cast", "still running a second before its end")
WoW.now = 1000 + 1200
local st1, b1 = state("party1")
H.check(st1 == S.MISSING and b1 == "remembered", "after it, the remembered MISS")
H.eq(E.castSeen.P1, nil, "and the finished entry is gone")

-- A learned duration comes first.
host.durations[GRP] = 1800
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
H.eq(E.castSeen.P2.shadow.dur, 1800, "the learned duration of the spell cast")

-- Recovery: a live read wins at once, either way.
H.secrecy(false)
local st2, b2 = state("party1")
H.check(st2 == S.MISSING and b2 == "live", "a later live NONE is MISS again")
H.eq(E.castSeen.P1, nil, "and drops the cast entry")
WoW.SetAura("party2", GRP, 1800, 1790)
local st3, b3 = state("party2")
H.check(st3 == S.HAS and b3 == "live", "a later live HAS is HAS")
H.eq(E.castSeen.P2, nil, "and drops the cast entry too")

------------------------------------------------------------
-- What a cast never changes
------------------------------------------------------------
setup()
H.secrecy(true)
-- A remembered buff with time left stays as it was.
WoW.now = 1000
H.secrecy(false)
WoW.SetAura("party1", GRP, 1200, 600)
H.eq(state("party1"), S.HAS, "party1 read with 600 s left")
H.secrecy(true)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
local rem, _, sth, _, bh = E:BuffRem("party1", shadow)
H.check(sth == S.UNKNOWN and bh == "cast" and rem == 1200,
    "recast over a remembered 600: the estimate, not the old time")
WoW.now = 1000 + 1300
local stx, bx = state("party1")
H.check(stx == S.MISSING and bx == "expired", "and once the cast is over too: ran out")

-- Another spell, an unreadable id, someone else's cast: nothing.
setup()
H.secrecy(true)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), H.SPELL.FORT_GROUP), false, "another def's spell")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), 999999), false, "a spell id that names nothing")
local secretId = setmetatable({}, { __eq = function() error("secret", 0) end,
    __index = function() error("secret", 0) end })
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), secretId), false, "an unreadable spell id")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "party1", nextGuid(), GRP_ID), false, "a party member's cast")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), SNGL_ID), false,
    "the single form with no SENT to name its target")
-- A raid-wide Prayer needs a readable cast GUID too, with no join table made
-- yet (Codex P3 on #134).
H.eq(E.castJoins, nil, "no join table yet")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", nil, GRP_ID), false, "a Prayer with no cast GUID")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", "", GRP_ID), false, "a Prayer with an empty cast GUID")
local secretGuid = setmetatable({}, { __eq = function() error("secret", 0) end,
    __index = function() error("secret", 0) end })
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", secretGuid, GRP_ID), false, "a Prayer with an unreadable cast GUID")
for _, u in ipairs(UNITS) do
    H.eq(select(2, state(u)), "remembered", u .. ": still the remembered MISS")
end

-- A def with covering auras, never read for them (cover unknown): the
-- member is "?" either way, and a cast since still says "cast".
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
WoW.DefineSpell(460940, "Might of Stormwind")
host = H.PriestEngine()
E = host.engine
shadow = host.def("shadow")
shadow.coveredBy = { 460940 }
E:RefreshSpells()
H.Party3()
H.secrecy(true)
local stc = E:GroupStat({ { unit = "party1", name = NAMES.party1 } }, shadow)
H.check(stc.byUnit.party1.state == S.UNKNOWN and stc.byUnit.party1.basis == nil, "never seen: ?, no basis")
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
stc = E:GroupStat({ { unit = "party1", name = NAMES.party1 } }, shadow)
H.check(stc.byUnit.party1.state == S.UNKNOWN and stc.byUnit.party1.basis == "cast",
    "cover unknown, cast since: ? with basis cast")
H.secrecy(false)

------------------------------------------------------------
-- The single form: only the member SENT named, joined by cast GUID
------------------------------------------------------------
setup()
H.secrecy(true)
local c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party1, c, SNGL_ID)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, SNGL_ID), true, "SENT then SUCCEEDED credits")
H.eq(select(2, state("party1")), "cast", "the member SENT named")
H.eq(E.castSeen.P1.shadow.dur, 600, "the single's seed")
H.eq(select(2, state("party2")), "remembered", "nobody else")
H.eq(select(2, state("player")), "remembered", "not even the caster")
H.eq(E.castJoins[c], nil, "the join is consumed")

-- SENT then FAILED: nothing, and a SUCCEEDED of that GUID later finds no join.
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party2, c, SNGL_ID)
ev("UNIT_SPELLCAST_FAILED", "player", c, SNGL_ID)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, SNGL_ID), false, "a failed cast teaches nothing")
H.eq(select(2, state("party2")), "remembered", "party2 still the remembered MISS")
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party2, c, SNGL_ID)
ev("UNIT_SPELLCAST_FAILED_QUIET", "player", c, SNGL_ID)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, SNGL_ID), false, "nor a quietly failed one")

-- A SUCCEEDED of another spell under the same GUID: nothing.
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party2, c, SNGL_ID)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, H.SPELL.FORT_SINGLE), false, "another spell's success")
H.eq(select(2, state("party2")), "remembered", "credits nobody")

-- The join lasts one second.
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party2, c, SNGL_ID)
WoW.now = WoW.now + 2
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, SNGL_ID), false, "a SUCCEEDED after the window")
H.eq(select(2, state("party2")), "remembered", "teaches nothing")

-- A name that pins nobody: nothing stored.
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", "Somebody Else", c, SNGL_ID)
H.eq(E.castJoins[c], nil, "a target outside the group is not joined")

-- The cast that starts the fight: SENT out of combat, SUCCEEDED after combat
-- began (Codex F9 on #130).
setup()
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party2, c, SNGL_ID)
H.secrecy(true)
ev("PLAYER_REGEN_DISABLED")
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, SNGL_ID), true, "a join outlives the combat boundary")
H.eq(select(2, state("party2")), "cast", "and credits its target")

------------------------------------------------------------
-- Apart from the refusals (Codex F8 on #130)
------------------------------------------------------------
setup()
closed(true)                 -- reads closed, out of combat: refusals are learned
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party1, c, SNGL_ID)
ev("UNIT_SPELLCAST_FAILED", "player", c, SNGL_ID)
ev("UI_ERROR_MESSAGE", 57, BOUNCED)
H.check(E:RefusalOf("party1", shadow) ~= nil, "a single-form refusal on party1")
shadow.groupScope = "party"  -- a party-scoped group form names its target
c = nextGuid()
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party1, c, GRP_ID)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", c, GRP_ID), true, "a party-scoped Prayer credits its target")
H.eq(select(2, state("party1")), "cast", "party1 is ?")
H.eq(select(2, state("party2")), "remembered", "and only party1")
H.check(E:RefusalOf("party1", shadow) ~= nil, "the single-form refusal is still there")
H.eq(E:ClearRefusals(), true, "clearing the refusals")
H.eq(select(2, state("party1")), "cast", "leaves the cast evidence")
-- A world transition forgets both.
H.eq(ev("PLAYER_ENTERING_WORLD"), true, "a new instance")
H.eq(E.castSeen, nil, "forgets every cast")
H.eq(select(2, state("party1")), "remembered", "party1 back to the remembered MISS")
closed(false)

-- A raid-wide Prayer: the whole raid, whoever's subgroup, by GUID.
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
host = H.PriestEngine()
E = host.engine
E:RefreshSpells()
WoW.inRaid = true
WoW.groupMembers = 10
for i = 1, 10 do
    local nm = "Raider" .. i .. " Sur"
    WoW.raidRoster[i] = { name = nm, subgroup = math.ceil(i / 5) }
    WoW.SetUnit("raid" .. i, { name = nm, guid = (i ~= 7) and ("R" .. i) or "", class = "PRIEST" })
end
WoW.SetUnit("player", { name = "Raider1 Sur", guid = "R1", class = "PRIEST" })
shadow = host.def("shadow")
H.secrecy(true)
H.eq(ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID), true, "a raid-wide Prayer in a raid")
local credited = 0
for _ in pairs(E.castSeen) do credited = credited + 1 end
H.eq(credited, 9, "credits all ten but the one with no readable GUID")
H.eq(select(2, state("raid10")), "cast", "group 2 too")
H.secrecy(false)

------------------------------------------------------------
-- The window: a remembered MISS is drawn apart (in and out of combat)
------------------------------------------------------------
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
local uh = H.PriestUI()
uh.config.visible.fort = false
uh.config.visible.spirit = false
uh.engine:RefreshSpells()
H.Party3()
WoW.now = 1000
uh.def("shadow").grpDuration = 1200
local ui = uh.ui
ui:Update()
local row
for _, r in ipairs(ui.rows) do if r._active and r._def.id == "shadow" then row = r end end
H.check(row ~= nil, "the Shadow Protection row")
local REM, MISS = UI.STATE_COLOUR.REMEMBERED, UI.STATE_COLOUR.MISS
local function colour(fs) return { fs:GetTextColor() } end
local function same(a, b) return math.abs(a[1] - b[1]) < 1e-6 and math.abs(a[2] - b[2]) < 1e-6
    and math.abs(a[3] - b[3]) < 1e-6 end
local function refresh() ui:RefreshTimers(); WoW.flushTimers() end
local function hint()
    WoW.clearTooltip()
    ui:ShowClickHint(row)
    return WoW.tooltipText()
end

refresh()
H.eq(row.missAll:GetText(), "MISS", "live: everybody MISS")
H.check(same(colour(row.missAll), MISS), "a live MISS in the MISS colour")
H.check(not hint():find("last", 1, true), "and no last-known line")
H.eq(row._lastKnownHint, false, "so the tick doesn't redraw it")

-- Reads closed out of combat: the same MISS, remembered.
closed(true)
refresh()
H.eq(row.missAll:GetText(), "MISS", "remembered: still MISS")
H.check(same(colour(row.missAll), REM), "drawn muted")
H.check(same(colour(row.missCount), REM), "its count too")
local tip = hint()
H.check(tip:find("Last known: auras can't be read now.", 1, true) ~= nil,
    "the row's tooltip says so: " .. tip)
H.eq(row._lastKnownHint, true, "and the tick redraws it")
uh.ui_config.hints = false
H.check(hint():find("Last known:", 1, true) ~= nil, "with the click hints turned off too")
uh.ui_config.hints = true

-- Hovered while the reads open again: the tick redraws the hint, and the
-- line goes.
ui:RowEnter(row)
WoW.mouseOver[row] = true
H.check(WoW.tooltipText():find("Last known:", 1, true) ~= nil, "hovered: the line is up")
closed(false)
refresh()
H.check(WoW.tooltipText():find("Last known:", 1, true) == nil,
    "the reads open: the tick redraws without it: " .. WoW.tooltipText())
H.eq(row._lastKnownHint, false, "and stops redrawing")
-- And the other edge, while still hovered (Codex P2 on #134): the reads
-- close, and the tick adds the line though the last hint didn't have it.
closed(true)
refresh()
H.check(WoW.tooltipText():find("Last known:", 1, true) ~= nil,
    "the reads close: the tick adds it: " .. WoW.tooltipText())
-- With click hints off, the line is all the tooltip holds: when the reads
-- open again, the tooltip goes rather than keep saying so.
uh.ui_config.hints = false
refresh()
H.check(GameTooltip:IsShown() and GameTooltip:GetOwner() == row, "hints off: the row's tooltip is the line")
closed(false)
refresh()
H.check(not GameTooltip:IsShown(), "hints off, the reads open: the row's tooltip is released")
-- A tooltip another frame owns is left alone.
GameTooltip:SetOwner(ui.main, "ANCHOR_RIGHT")
GameTooltip:AddLine("someone else's")
GameTooltip:Show()
ui:ShowClickHint(row)
H.check(GameTooltip:IsShown() and GameTooltip:GetOwner() == ui.main, "another owner's tooltip stays")
GameTooltip:Hide()
uh.ui_config.hints = true
WoW.mouseOver[row] = nil
ui:RowLeave()
ui.pop:Hide()
closed(true)
refresh()

-- The popover: muted MISS, and a tooltip that says why.
H.runScript(row, "OnEnter")
H.check(ui.pop:IsShown(), "the popover opens")
local pr = ui.popRows[2]
ui:ApplyPopRowVisuals(pr)
H.eq(pr.timeTxt:GetText(), "MISS", "a popover MISS")
H.check(same(colour(pr.timeTxt), REM), "drawn muted")
WoW.clearTooltip()
ui:PopRowEnter(pr)
H.check(WoW.tooltipText():find("Missing at the last look; auras can't be read now.", 1, true) ~= nil,
    "its tooltip: " .. WoW.tooltipText())
H.eq(pr._tipKey:match("^remembered:") ~= nil, true, "keyed as remembered")

-- A mixed row: an offline member counts as current.
WoW.SetUnit("party2", { name = NAMES.party2, guid = "P2", class = "MAGE", connected = false })
refresh()
H.eq(row.missCount:GetText(), "|cffc684842|r |cffffffff1|r", "2 remembered, muted, then the offline one in white (r53)")
H.check(same(colour(row.missAll), MISS), "and so is MISS")
H.check(hint():find("1 missing now, 2 last known", 1, true) ~= nil, "the tooltip gives the split")
WoW.SetUnit("party2", { name = NAMES.party2, guid = "P2", class = "MAGE" })

-- The Prayer, cast with the reads closed: a muted estimate everywhere (r51,
-- #155), then live again.
ui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
refresh()
local EST = UI.STATE_COLOUR.ESTIMATED
H.check(row.timer:IsShown() and not row.missAll:IsShown(), "after the Prayer the row shows a time")
H.eq(row.timer:GetText(), UI.FmtTime(1200), "the Prayer's, from the cast")
H.check(same(colour(row.timer), EST), "muted")
H.check(not row.missCount:IsShown(), "with no count")
tip = hint()
H.check(tip:find("3 estimated from your cast: auras can't be read now.", 1, true) ~= nil,
    "the row's tooltip says so: " .. tip)
H.eq(row._lastKnownHint, true, "and the tick redraws it")
ui:ApplyPopRowVisuals(pr)
H.eq(pr.timeTxt:GetText(), UI.FmtTime(1200), "the popover shows it too")
H.check(same(colour(pr.timeTxt), EST), "muted")
WoW.clearTooltip()
ui:PopRowEnter(pr)
H.check(WoW.tooltipText():find("Estimated from your " .. GRP .. "; auras can't be read now.", 1, true) ~= nil,
    "its tooltip names the cast: " .. WoW.tooltipText())
H.check(pr._tipKey:match("^cast:") ~= nil, "keyed as cast")
-- The single form on the same member through a keybind: the evidence names
-- Shadow Protection now, and the open tooltip follows (Codex P3 on #134).
WoW.mouseOver[pr] = true
ui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.party1, "K1", SNGL_ID)
ui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "K1", SNGL_ID)
ui:ApplyPopRowVisuals(pr)
H.check(WoW.tooltipText():find("Estimated from your " .. SNGL .. ";", 1, true) ~= nil,
    "the hovered tooltip names the single form now: " .. WoW.tooltipText())
WoW.mouseOver[pr] = nil
closed(false)
WoW.SetAura("party1", GRP, 1200, 1199)
refresh()
ui:ApplyPopRowVisuals(pr)
H.check(pr.timeTxt:GetText() ~= "?" and pr.timeTxt:GetText() ~= "MISS", "a live read: party1's time")
H.check(same(colour(row.missCount), MISS), "the count is live again: they can be buffed (r53)")
H.check(same(colour(row.missAll), MISS) or not row.missAll:IsShown(), "and MISS, if shown, is live")
ui.pop:Hide()

-- In combat, the needs list's markers come from each member.
WoW.ClearAuras("party1")
refresh()
H.secrecy(true)
WoW.now = WoW.now + 1
local function needs() WoW.clearTooltip(); ui:ShowClickHint(row); return WoW.tooltipText() end
local n1 = needs()
H.check(n1:find(NAMES.party2 .. "  was missing", 1, true) ~= nil, "a remembered absence: was missing: " .. n1)
ui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.party2, "J1", SNGL_ID)
ui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "J1", SNGL_ID)
local n2 = needs()
H.check(n2:find(NAMES.party2, 1, true) == nil and n2:find("1 estimated from your cast.", 1, true) ~= nil,
    "after the player's cast: no longer needs it, counted apart: " .. n2)
H.check(n2:find(NAMES.player .. "  was missing", 1, true) ~= nil, "the others unchanged")
-- A live MISS in combat says MISS, whatever the secrecy flag: the walk
-- works again and sees another aura, so the absence is read.
WoW.auraReadsThrow = false
WoW.SetAura("player", "Inner Fire", 600, 500)
local n3 = needs()
H.check(n3:find(NAMES.player .. "  MISS", 1, true) ~= nil, "a live read in combat: MISS: " .. n3)
H.secrecy(false)

-- A row whose last read saw the buff on everybody, run out with the reads
-- closed: the summary doesn't call them missing at the last look (Codex P3
-- on #134).
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
local xh = H.PriestUI()
xh.config.visible.fort = false
xh.config.visible.spirit = false
xh.engine:RefreshSpells()
H.Party3()
WoW.now = 1000
for _, u in ipairs(UNITS) do WoW.SetAura(u, GRP, 1200, 60) end
xh.ui:Update()
local xrow
for _, r in ipairs(xh.ui.rows) do if r._active and r._def.id == "shadow" then xrow = r end end
closed(true)
WoW.now = 1000 + 120
xh.ui:RefreshTimers(); WoW.flushTimers()
local xst = xh.engine:GroupStat(xrow._members, xrow._def)
H.eq(xst.nMiss - xst.nMissLive, 3, "three ran out unread")
WoW.clearTooltip()
xh.ui:ShowClickHint(xrow)
local xtip = WoW.tooltipText()
H.check(xtip:find("Last known: auras can't be read now.", 1, true) ~= nil
    and xtip:find("Missing at the last look", 1, true) == nil, "worded for both: " .. xtip)
closed(false)

------------------------------------------------------------
-- The estimate (r51, #155)
------------------------------------------------------------
-- It counts down, and ends as a remembered buff does.
setup()
H.secrecy(true)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
WoW.now = 1000 + 500
local er, _, es, _, eb = E:BuffRem("party1", shadow)
H.check(er == 700 and es == S.UNKNOWN and eb == "cast", "500 s later: 700 left, still UNKNOWN")
H.eq(E:PickRaidTarget(members, shadow, E:GroupStat(members, shadow), true), nil,
    "nobody is missing, so a click that respects durations stays quiet")
WoW.now = 1000 + 1200
H.eq(select(2, state("party1")), "remembered", "over: the remembered miss")
H.eq(E:PickRaidTarget(members, shadow, E:GroupStat(members, shadow), true) ~= nil, true, "which arms the click")

-- A recast over a remembered time (PR #160): the longer of the two, so a
-- single under a Prayer still running, or a permanent buff, changes nothing.
setup()
H.secrecy(false)
WoW.SetAura("player", GRP, 1200, 900)
WoW.SetAura("party1", SNGL, 600, 180)
WoW.SetAura("party2", SNGL, 600, 300)
E:GroupStat(members, shadow)
H.secrecy(true)
H.eq(E:PickTarget(members, shadow, false), "party1", "the single form goes to the lowest")
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party1, "R1", SNGL_ID)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", "R1", SNGL_ID)
H.eq((E:BuffRem("party1", shadow)), 600, "just rebuffed: the cast's time, not the old 180")
H.eq(E:PickTarget(members, shadow, false), "party2", "and the next click goes to the next one")
ev("UNIT_SPELLCAST_SENT", "player", NAMES.player, "R2", SNGL_ID)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", "R2", SNGL_ID)
local pr9, _, ps9, psp9 = E:BuffRem("player", shadow)
H.check(pr9 == 900 and ps9 == S.HAS and psp9 == GRP, "a single over 900 s of Prayer: the Prayer's stands")
H.eq(E:PickTarget(members, shadow, false, E:GroupStat(members, shadow)), "party2", "from the row's states too")
WoW.now = 1000 + 60
ev("UNIT_SPELLCAST_SENT", "player", NAMES.party2, "R3", SNGL_ID)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", "R3", SNGL_ID)
H.eq(E:PickTarget(members, shadow, false), "party1",
    "estimates of 540 and 600 beside a remembered 840: the lowest, not the only one read")
setup()
H.secrecy(false)
WoW.SetAura("party2", SNGL)   -- no end time: permanent
E:GroupStat(members, shadow)
H.secrecy(true)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
H.eq(select(2, state("party2")), "remembered", "a permanent one stays")

-- Members never read (#163): each click goes to somebody nothing is known of
-- before one the player just buffed.
local function rounds(n, wait, atMost)
    local got = {}
    for i = 1, n do
        local u = E:PickTarget(members, shadow, false)
        got[i] = u
        ev("UNIT_SPELLCAST_SENT", "player", NAMES[u], "N" .. i, SNGL_ID)
        ev("UNIT_SPELLCAST_SUCCEEDED", "player", "N" .. i, SNGL_ID)
        WoW.now = WoW.now + wait
    end
    return table.concat(got, " ")
end
setup()
E.cache, E.castSeen = {}, nil
H.secrecy(true)
H.eq(rounds(5, 2), "player party1 party2 player party1", "nobody ever read: every member in turn")
setup()
H.secrecy(false)
WoW.SetAura("player", SNGL, 600, 100)
WoW.SetAura("party1", GRP, 1200, 900)
E:GroupStat(members, shadow)
E.cache.P2 = nil
H.secrecy(true)
H.eq(E:PickTarget(members, shadow, false), "player", "a remembered 100 still ranks before one never read")
H.eq(rounds(3, 2), "player party2 player", "then the one never read, then the lowest time")
setup()
E.cache, E.castSeen = {}, nil
H.secrecy(true)
rounds(1, 2)
WoW.range.player, WoW.range.party1, WoW.range.party2 = true, false, false
H.eq(E:PickTarget(members, shadow, false), "player", "out of range, never read: the one in range")
WoW.range.party1, WoW.range.party2 = true, true
H.secrecy(false)

-- Buffed by hand first (the popover), whoever it is: the row goes on to the
-- others, not back to them (Priestly #177).
local function byHand(unit)
    setup()
    E.cache, E.castSeen = {}, nil
    closed(true)
    ev("UNIT_SPELLCAST_SENT", "player", NAMES[unit], "H" .. unit, SNGL_ID)
    ev("UNIT_SPELLCAST_SUCCEEDED", "player", "H" .. unit, SNGL_ID)
    WoW.now = WoW.now + 2
end
byHand("player")
H.eq(rounds(4, 2), "party1 party2 player party1", "after the player, by hand")
byHand("party1")
H.eq(rounds(4, 2), "player party2 party1 player", "after party1, by hand")
byHand("party2")
H.eq(rounds(4, 2), "player party1 party2 player", "after party2, by hand")
-- One never read whom the client just refused, or who is covered, is skipped.
byHand("party2")
ev("UNIT_SPELLCAST_SENT", "player", NAMES.player, "HR", SNGL_ID)
ev("UNIT_SPELLCAST_FAILED", "player", "HR", SNGL_ID)
ev("UI_ERROR_MESSAGE", 57, BOUNCED)
H.check(E:RefusalOf("player", shadow) ~= nil, "refused on the player")
H.eq(E:PickTarget(members, shadow, false, nil, true), "party1", "never read and refused: the next one")
byHand("party2")
local cst = E:GroupStat(members, shadow)
cst.byUnit.player.covered = { spell = "Might of Stormwind" }
H.eq(E:PickTarget(members, shadow, false, cst), "party1", "never read and covered: the next one")
cst.byUnit.party1.covered = cst.byUnit.player.covered
H.eq(E:PickTarget(members, shadow, false, cst), "party2", "both covered: the estimated one")
closed(false)

-- A member never read runs out of it too, whoever looks first.
local function neverRead()
    WoW.reset()
    H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
    host = H.PriestEngine()
    E = host.engine
    E:RefreshSpells()
    H.Party3()
    WoW.now = 1000
    shadow = host.def("shadow")
    shadow.grpDuration = 3600
    H.secrecy(true)
    H.eq(select(3, E:BuffRem("party1", shadow)), S.UNKNOWN, "never read: unknown")
    ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
end
neverRead()
WoW.now = 1000 + 3599
H.eq((E:BuffRem("party1", shadow)), 1, "a second left")
WoW.now = 1000 + 3600
local fr, _, fs, fsp, fb = E:BuffRem("party1", shadow)
H.check(fr == 0 and fs == S.MISSING and fsp == GRP and fb == "expired", "the first read at the end: ran out")
neverRead()
WoW.now = 1000 + 3600
E:PruneCache()
H.eq(select(5, E:BuffRem("party1", shadow)), "expired", "a prune at the end doesn't lose it")
H.eq(next(E.castSeen), nil, "and every finished entry is gone")
neverRead()
WoW.now = 1000 + 1800
E:PruneCache()
H.eq((E:BuffRem("party1", shadow)), 1800, "a prune halfway leaves it")

-- The lowest time in the row, in the colour of what it rests on.
setup()
H.secrecy(false)
WoW.SetAura("party1", GRP, 1200, 300)
WoW.SetAura("party2", GRP, 1200, 1100)
E:GroupStat(members, shadow)
H.secrecy(true)
ev("UNIT_SPELLCAST_SENT", "player", NAMES.player, "M1", SNGL_ID)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", "M1", SNGL_ID)
local mx = E:GroupStat(members, shadow)
H.check(mx.minR == 300 and mx.estR == 600 and mx.nEst == 1, "a remembered 300 beside an estimated 600")

-- Who the Prayer can't have reached gets no time.
local function onlyWithout(change, undo, what, want)
    setup()
    H.secrecy(true)
    change()
    ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
    undo()
    H.eq(select(2, state("party2")), want or "remembered", what)
    H.eq(select(2, state("party1")), "cast", what .. ": the others are estimated")
end
local function party2(over)
    local u = { name = NAMES.party2, guid = "P2", class = "MAGE" }
    for k, v in pairs(over or {}) do u[k] = v end
    WoW.SetUnit("party2", u)
end
local function global(k, v) rawset(_G, k, v) end
onlyWithout(function() party2({ connected = false }) end, party2, "offline")
onlyWithout(function() party2({ dead = true }) end, party2, "dead")
onlyWithout(function() global("UnitIsVisible", function(u) return u ~= "party2" end) end,
    function() global("UnitIsVisible", nil) end, "too far to be visible")
onlyWithout(function() global("UnitIsVisible", function(u) if u == "party2" then error("secret", 0) end return true end) end,
    function() global("UnitIsVisible", nil) end, "an unreadable answer costs nobody", "cast")
onlyWithout(function() party2({ dead = true }); global("UnitIsFeignDeath", function(u) return u == "party2" end) end,
    function() party2(); global("UnitIsFeignDeath", nil) end, "feigning", "cast")

-- Death ends it, seen by a read or by the next Prayer; an offline member's
-- earlier one stands.
setup()
H.secrecy(true)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
party2({ dead = true })
state("party2")
party2()
H.eq(select(2, state("party2")), "remembered", "died while the window watched: no estimate after the rez")
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
party2({ dead = true })
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
party2()
H.eq(select(2, state("party2")), "remembered", "dead at the second Prayer: neither counts")
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
WoW.now = 1000 + 400
party2({ connected = false })
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
party2()
H.eq((E:BuffRem("party2", shadow)), 800, "offline at the second Prayer: the first one's time")
H.eq((E:BuffRem("party1", shadow)), 1200, "the others have the second's")
H.secrecy(false)

-- Death ends a remembered buff too (Codex P2 on #160): the pre-death time must
-- not come back once the estimate is gone.
local function diesWith(remaining, recast, seenBy, what)
    setup()
    H.secrecy(false)
    for _, u in ipairs({ "player", "party1", "party2" }) do WoW.SetAura(u, GRP, 1200, remaining) end
    E:GroupStat(members, shadow)
    H.secrecy(true)
    if recast then ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID) end
    party2({ dead = true })
    if seenBy == "read" then state("party2")
    else ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID) end
    party2()
    local r, _, s, _, b = E:BuffRem("party2", shadow)
    H.check(r == 0 and s == S.MISSING and b == "remembered", what .. ": missing after the rez, got " .. tostring(b) .. " " .. r)
    H.check(E:PickRaidTarget(members, shadow, E:GroupStat(members, shadow), true) ~= nil,
        what .. ": a click that respects durations casts")
    H.eq(E:GroupNeeders(members, shadow), 0, what .. ": groupMin still counts live reads only")
    H.check(select(3, E:BuffRem("party1", shadow)) ~= S.MISSING, what .. ": the others keep theirs")
end
diesWith(300, true, "read", "recast over 300, death seen by a read")
diesWith(300, true, "cast", "recast over 300, dead at the next Prayer")
diesWith(900, false, "read", "remembered 900, no cast")
diesWith(1200, false, "cast", "remembered 1200, dead at the Prayer")
setup()
H.secrecy(false)
WoW.SetAura("party2", GRP, 1200, 900)
E:GroupStat(members, shadow)
H.secrecy(true)
party2({ dead = true })
global("UnitIsFeignDeath", function(u) return u == "party2" end)
H.eq((E:BuffRem("party2", shadow)), 900, "a feigning one keeps it")
global("UnitIsFeignDeath", nil)
party2()
H.secrecy(false)

-- A cover never looked at keeps the estimate, in the row as in the popover.
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
WoW.DefineSpell(460940, "Might of Stormwind")
host = H.PriestEngine()
E = host.engine
shadow = host.def("shadow")
shadow.coveredBy = { 460940 }
shadow.grpDuration = 1200
E:RefreshSpells()
H.Party3()
H.secrecy(true)
ev("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
H.eq(E:GroupStat({ { unit = "party1", name = NAMES.party1 } }, shadow).estR, 1200, "cover unknown: estimated")
H.secrecy(false)

-- The reported run (Lower Blackrock Spire, 2026-12-20), on the window's own
-- clock alone: no aura event and no explicit refresh.
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
local dh = H.PriestUI()
dh.config.visible.fort = false
dh.config.visible.spirit = false
dh.engine:RefreshSpells()
H.Party3()
WoW.now = 1000
dh.def("shadow").grpDuration = 1200
local dui = dh.ui
dui:Update()
local drow
for _, r in ipairs(dui.rows) do if r._active and r._def.id == "shadow" then drow = r end end
local function clock(sec)
    for _ = 1, sec do WoW.now = WoW.now + 1; H.runScript(dui.main, "OnUpdate", 1) end
end
local function shows() return drow.timer:IsShown() and drow.timer:GetText() or drow.missAll:GetText() end
closed(true)
WoW.inCombat = true
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
clock(2)
H.eq(shows(), UI.FmtTime(1198), "in the fight, after our Prayer")
WoW.clearTooltip()
dui:ShowClickHint(drow)
local dt = WoW.tooltipText()
H.check(dt:find("3 estimated from your cast.", 1, true) ~= nil and dt:find("has it", 1, true) == nil
    and dt:find("Nobody needs", 1, true) == nil and dt:find("Needs it", 1, true) == nil,
    "the needs list claims nothing more: " .. dt)
WoW.inCombat = false
dui:OnCombatEnd()
WoW.flushTimers(1)
clock(597)
H.eq(shows(), UI.FmtTime(600), "the fight over, the encounter still on: it keeps counting")
H.check(same(colour(drow.timer), EST), "muted")
clock(601)
H.eq(shows(), "MISS", "past its end: MISS")
H.check(same(colour(drow.missAll), REM), "a remembered one")
dui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.player, "D1", SNGL_ID)
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "D1", SNGL_ID)
WoW.SetAura("player", SNGL, 600, 600)
clock(3)
H.check(shows() == UI.FmtTime(597) and drow.missCount:GetText() == 2, "our single cast out of combat: our time, 2 missing")
-- Hovered as the reads open: the estimate's line goes with it.
dui:RowEnter(drow)
WoW.mouseOver[drow] = true
H.check(WoW.tooltipText():find("1 estimated from your cast", 1, true) ~= nil, "hovered: the line is up")
closed(false)
clock(1)
H.eq(shows(), UI.FmtTime(596), "the reads open: the aura's own time")
H.check(not same(colour(drow.timer), EST), "in the timer's colour")
H.check(WoW.tooltipText():find("estimated", 1, true) == nil, "and the line is gone")
closed(true)
WoW.mouseOver[drow] = nil
dui:RowLeave()

-- A refused single and a Prayer that landed, on one member: the tooltip says
-- both, and names the spell the time comes from.
local dpr = dui.popRows[1]
dpr._active, dpr._unit, dpr._def = true, "party1", dh.def("shadow")
dui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.party1, "D2", SNGL_ID)
dui:RefusalEvent("UNIT_SPELLCAST_FAILED", "player", "D2", SNGL_ID)
dui:RefusalEvent("UI_ERROR_MESSAGE", 57, BOUNCED)
WoW.mouseOver[dpr] = true
WoW.clearTooltip()
dui:ApplyPopRowVisuals(dpr)
H.check(WoW.tooltipText():find("was refused on them", 1, true) ~= nil
    and WoW.tooltipText():find("Estimated", 1, true) == nil, "refused, with no time: " .. WoW.tooltipText())
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
dui:ApplyPopRowVisuals(dpr)
local rt = WoW.tooltipText()
H.check(rt:find("was refused on them", 1, true) ~= nil and rt:find("Estimated from your " .. GRP, 1, true) ~= nil,
    "refused, and estimated from the Prayer: " .. rt)
dui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.party1, "D3", SNGL_ID)
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "D3", SNGL_ID)
dui:ApplyPopRowVisuals(dpr)
H.check(WoW.tooltipText():find("Estimated from your " .. SNGL .. ";", 1, true) ~= nil,
    "a single that lands renames it while hovered: " .. WoW.tooltipText())
WoW.mouseOver[dpr] = nil
closed(false)

-- A row of live, remembered and estimated times shows the lowest, in the
-- colour of what it rests on.
local function open()
    WoW.reset()
    H.TeachSpells({ "SHADOW_SINGLE", "SHADOW_GROUP" })
    dh = H.PriestUI()
    dh.config.visible.fort = false
    dh.config.visible.spirit = false
    dh.engine:RefreshSpells()
    H.Party3()
    WoW.now = 1000
    dh.def("shadow").grpDuration = 1200
    dui = dh.ui
end
local function shadowRow()
    for _, r in ipairs(dui.rows) do if r._active and r._def.id == "shadow" then return r end end
end
local function single(name)
    local id = nextGuid()
    dui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", name, id, SNGL_ID)
    dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", id, SNGL_ID)
end
open()
WoW.SetAura("party1", GRP, 1200, 300)
WoW.SetAura("party2", GRP, 1200, 1100)
dui:Update()
drow = shadowRow()
closed(true)
single(NAMES.player)
dui:RefreshTimers()
H.eq(shows(), UI.FmtTime(300), "a remembered 300 under an estimated 600: the remembered one")
H.check(not same(colour(drow.timer), EST), "in the timer's colour")
closed(false)
open()
WoW.SetAura("party1", GRP, 1200, 1000)
WoW.SetAura("party2", GRP, 1200, 1100)
dui:Update()
drow = shadowRow()
closed(true)
single(NAMES.player)
dui:RefreshTimers()
H.eq(shows(), UI.FmtTime(600), "an estimated 600 under a remembered 1000: the estimate")
H.check(same(colour(drow.timer), EST), "muted")
-- Nobody is known to be missing it, so the bar isn't the colour that says so.
H.check(same(drow.fill:Colour(), { 0.30, 0.30, 0.30 }), "on a grey bar, not yellow")
closed(false)

-- Two estimates: the lower. And hovered over a row nobody was ever read on,
-- the tick brings the estimate's line.
open()
closed(true)
dui:Update()
drow = shadowRow()
H.eq(shows(), "?", "never read, no cast: ?")
dui:RowEnter(drow)
WoW.mouseOver[drow] = true
H.check(WoW.tooltipText():find("estimated", 1, true) == nil, "nothing estimated yet")
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
dui:RefreshTimers()
H.check(WoW.tooltipText():find("3 estimated from your cast", 1, true) ~= nil,
    "after the Prayer the hovered tooltip says so: " .. WoW.tooltipText())
WoW.now = WoW.now + 100
single(NAMES.party1)
dui:RefreshTimers()
H.eq(shows(), UI.FmtTime(600), "a single's 600 under the Prayer's 1100")
WoW.mouseOver[drow] = nil
closed(false)

-- An estimate that ends with the cover unreadable: still unknown, since a cast
-- might be refused, but the reason is said (Codex P3 on #160).
open()
WoW.DefineSpell(460940, "Might of Stormwind")
dh.def("shadow").coveredBy = { 460940 }
closed(true)
dui:Update()
drow = shadowRow()
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
dui:RowEnter(drow)
WoW.mouseOver[drow] = true
WoW.now = WoW.now + 1200
dui:RefreshTimers()
H.eq(shows(), "?", "ran out, cover unknown: ?")
H.check(WoW.tooltipText():find("3 ran out; not read since.", 1, true) ~= nil
    and WoW.tooltipText():find("estimated", 1, true) == nil, "the row's tooltip says why: " .. WoW.tooltipText())
local ust = dh.engine:GroupStat(drow._members, dh.def("shadow"))
H.check(ust.nUnknown == 3 and ust.nMiss == 0 and ust.byUnit.party1.state == S.UNKNOWN
    and ust.byUnit.party1.rem == 0, "unknown, not missing")
H.eq(dh.engine:PickRaidTarget(drow._members, dh.def("shadow"), ust, true), nil, "and it arms no click")
WoW.mouseOver[drow] = nil
dpr = dui.popRows[1]
dpr._active, dpr._unit, dpr._def = true, "party1", dh.def("shadow")
WoW.mouseOver[dpr] = true
WoW.clearTooltip()
dui:ApplyPopRowVisuals(dpr)
H.eq(dpr.timeTxt:GetText(), "?", "the popover says ? too")
H.check(WoW.tooltipText():find("Its time ran out; not read since.", 1, true) ~= nil,
    "and why: " .. WoW.tooltipText())
-- With a refusal running, both are said, and the tooltip under the pointer
-- follows the timer's end (Codex P3 on #160).
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
WoW.now = WoW.now + 1195
dui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.party1, "X1", SNGL_ID)
dui:RefusalEvent("UNIT_SPELLCAST_FAILED", "player", "X1", SNGL_ID)
dui:RefusalEvent("UI_ERROR_MESSAGE", 57, BOUNCED)
dui:ApplyPopRowVisuals(dpr)
local xt = WoW.tooltipText()
H.check(xt:find("was refused on them", 1, true) ~= nil and xt:find("Estimated from your " .. GRP, 1, true) ~= nil,
    "refused with 5 s of estimate left: " .. xt)
WoW.now = WoW.now + 5
dui:ApplyPopRowVisuals(dpr)
xt = WoW.tooltipText()
H.check(xt:find("was refused on them", 1, true) ~= nil and xt:find("Its time ran out; not read since.", 1, true) ~= nil
    and xt:find("Estimated", 1, true) == nil, "then refused, and ran out: " .. xt)
-- A single that landed, the next one refused, then the Prayer: renamed.
single(NAMES.party1)
dui:RefusalEvent("UNIT_SPELLCAST_SENT", "player", NAMES.party1, "X2", SNGL_ID)
dui:RefusalEvent("UNIT_SPELLCAST_FAILED", "player", "X2", SNGL_ID)
dui:RefusalEvent("UI_ERROR_MESSAGE", 57, BOUNCED)
dui:ApplyPopRowVisuals(dpr)
H.check(WoW.tooltipText():find("Estimated from your " .. SNGL .. ";", 1, true) ~= nil,
    "refused, on the single's estimate: " .. WoW.tooltipText())
dui:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nextGuid(), GRP_ID)
dui:ApplyPopRowVisuals(dpr)
xt = WoW.tooltipText()
H.check(xt:find("was refused on them", 1, true) ~= nil and xt:find("Estimated from your " .. GRP .. ";", 1, true) ~= nil,
    "the Prayer renames it: " .. xt)
WoW.now = WoW.now + 1200
dui:ApplyPopRowVisuals(dpr)
WoW.mouseOver[dpr] = nil
WoW.inCombat = true
WoW.clearTooltip()
dui:ShowClickHint(drow)
H.check(WoW.tooltipText():find(NAMES.party1 .. "  ran out", 1, true) ~= nil,
    "the needs list as well: " .. WoW.tooltipText())
H.check(WoW.tooltipText():find("not read since", 1, true) == nil, "said once: " .. WoW.tooltipText())
WoW.inCombat = false
closed(false)

-- A remembered buff running out the same way, under a tooltip with nothing to
-- say about it yet: the tick adds the line.
open()
for _, u in ipairs({ "player", "party1", "party2" }) do WoW.SetAura(u, GRP, 1200, 100) end
dui:Update()
drow = shadowRow()
WoW.DefineSpell(460940, "Might of Stormwind")
dh.def("shadow").coveredBy = { 460940 }
closed(true)
dui:RowEnter(drow)
WoW.mouseOver[drow] = true
H.eq(drow._lastKnownHint, false, "counting down: nothing to add")
WoW.now = WoW.now + 100
dui:RefreshTimers()
H.check(WoW.tooltipText():find("3 ran out; not read since.", 1, true) ~= nil,
    "run out while hovered: said: " .. WoW.tooltipText())
WoW.mouseOver[drow] = nil
closed(false)

H.done("cast evidence")
