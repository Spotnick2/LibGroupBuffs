------------------------------------------------------------
-- test_low_level.lua - a member too low for the top rank gets the highest rank
-- that lands on them (r54, #169).
--
-- Every click was armed with the spell's bare name, which casts the highest
-- known rank, and the client refuses that on a low-level member: "Target is
-- too low level".
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_low_level.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local lib = H.loadLibrary()
local S = lib.Engine.STATES

-- SpellLevels at 1.60.1.71619, one list per buff.
local RANKS = {
    ["Power Word: Fortitude"] = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } },
    ["Divine Spirit"]     = { { 14752, 30 }, { 14818, 40 }, { 14819, 50 }, { 27841, 60 } },
    ["Shadow Protection"] = { { 976, 30 }, { 10957, 42 }, { 10958, 56 } },
    ["Arcane Intellect"]  = { { 1459, 1 }, { 1460, 14 }, { 1461, 28 }, { 10156, 42 }, { 10157, 56 } },
    ["Amplify Magic"]     = { { 1008, 18 }, { 8455, 30 }, { 10169, 42 }, { 10170, 54 } },
    ["Dampen Magic"]      = { { 604, 12 }, { 8450, 24 }, { 8451, 36 }, { 10173, 48 }, { 10174, 60 } },
    ["Mark of the Wild"]  = { { 1126, 1 }, { 5232, 10 }, { 6756, 20 }, { 5234, 30 }, { 8907, 40 }, { 9884, 50 }, { 9885, 60 } },
    ["Thorns"]            = { { 467, 6 }, { 782, 14 }, { 1075, 24 }, { 8914, 34 }, { 9756, 44 }, { 9910, 54 } },
    ["Prayer of Fortitude"] = { { 21562, 48 }, { 21564, 60 } },
    ["Prayer of Spirit"]    = { { 27681, 60 } },
    ["Prayer of Shadow Protection"] = { { 27683, 56 } },
    ["Arcane Brilliance"]   = { { 23028, 56 } },
    ["Gift of the Wild"]    = { { 21849, 50 }, { 21850, 60 } },
}
local function know(name, skip)
    for i, r in ipairs(RANKS[name]) do
        if skip and skip[i] then WoW.DefineSpell(r[1], name) else WoW.Know(r[1], name, "Rank " .. i) end
    end
end

------------------------------------------------------------
-- Which rank, for every buff: a caster of 60 with every rank
------------------------------------------------------------
local LEVELS = { 60, 50, 49, 38, 37, 5 }
-- The rank expected at each level; 0 for none.
local SINGLE = {
    ["Power Word: Fortitude"] = { 6, 6, 5, 5, 4, 2 },
    ["Divine Spirit"]         = { 4, 4, 3, 2, 2, 0 },
    ["Shadow Protection"]     = { 3, 3, 3, 2, 2, 0 },
    ["Arcane Intellect"]      = { 5, 5, 5, 4, 4, 2 },
    ["Amplify Magic"]         = { 4, 4, 4, 3, 3, 0 },
    ["Dampen Magic"]          = { 5, 5, 4, 4, 3, 1 },
    ["Mark of the Wild"]      = { 7, 7, 6, 5, 5, 2 },
    ["Thorns"]                = { 6, 6, 6, 5, 5, 2 },
}
local GROUP = {
    ["Prayer of Fortitude"]         = { true, true, false, false, false, false },
    ["Prayer of Spirit"]            = { true, true, false, false, false, false },
    ["Prayer of Shadow Protection"] = { true, true, true, false, false, false },
    ["Arcane Brilliance"]           = { true, true, true, false, false, false },
    ["Gift of the Wild"]            = { true, true, false, false, false, false },
}
local function engine(def)
    local e = lib.Engine.New({ defs = { def }, bucketSize = 8 })
    e:RefreshSpells()
    return e
end
for name, want in pairs(SINGLE) do
    WoW.reset()
    know(name)
    local ranks = RANKS[name]
    local def = { id = "x", snglID = ranks[1][1], sngl = name, snglRanks = ranks }
    local e = engine(def)
    for i, level in ipairs(LEVELS) do
        WoW.SetUnit("party1", { name = "Sten", guid = "P1", level = level })
        local expect = want[i] == #ranks and name or want[i] > 0 and ranks[want[i]][1] or nil
        H.eq(e:SpellOn("party1", def, name), expect, name .. " on a level " .. level)
        H.eq(e:TooLow("party1", def), want[i] == 0, name .. " on a level " .. level .. ": too low or not")
    end
end
for name, want in pairs(GROUP) do
    WoW.reset()
    WoW.Know(1, "Single")
    know(name)
    local def = { id = "x", snglID = 1, sngl = "Single", grpID = RANKS[name][1][1], grp = name, grpRanks = RANKS[name] }
    local e = engine(def)
    for i, level in ipairs(LEVELS) do
        WoW.SetUnit("party1", { name = "Sten", guid = "P1", level = level })
        H.eq(e:SpellOn("party1", def, name), want[i] and name or nil, name .. " on a level " .. level)
        H.eq(e:SpellOn("party1", def, "Single"), "Single", "no list for the single form: by name")
        H.check(not e:TooLow("party1", def), "and so never too low")
    end
end

------------------------------------------------------------
-- What is known, and what can't be said
------------------------------------------------------------
local AI = "Arcane Intellect"
local function intellect(skip, over)
    WoW.reset()
    know(AI, skip)
    local def = { id = "ai", snglID = 1459, sngl = AI, snglRanks = RANKS[AI] }
    for k, v in pairs(over or {}) do def[k] = v end
    return engine(def), def
end
local function at(level) WoW.SetUnit("party1", { name = "Sten", guid = "P1", level = level }) end

local e, def = intellect()
at(21) H.eq(e:SpellOn("party1", def, AI), 1461, "the owner's case: rank 3 on a level 21")
at(46) H.eq(e:SpellOn("party1", def, AI), AI, "46 + 10 is the top rank's 56: by name")
at(45) H.eq(e:SpellOn("party1", def, AI), 10156, "45 is one short of it")
H.eq(e:SpellOn("party1", def, nil), nil, "no form, no spell")

e, def = intellect({ [3] = true })
at(21) H.eq(e:SpellOn("party1", def, AI), 1460, "a rank skipped at the trainer is passed over")

e, def = intellect({ [5] = true, [4] = true, [3] = true, [2] = true })
at(1) H.eq(e:SpellOn("party1", def, AI), AI, "one rank known, and it lands")
e, def = intellect({ [1] = true, [2] = true, [3] = true, [4] = true }, { snglID = 10157 })
at(20) H.eq(e:SpellOn("party1", def, AI), nil, "one rank known, too high for them")
H.check(e:TooLow("party1", def), "so they are too low")

e, def = intellect()
for _, level in ipairs({ 0, -1 }) do
    at(level)
    H.eq(e:SpellOn("party1", def, AI), AI, "level " .. level .. ": unknown, so the highest rank")
    H.check(not e:TooLow("party1", def), "and never too low")
end
at(21)
local realLevel = UnitLevel
UnitLevel = function() return nil end
H.eq(e:SpellOn("party1", def, AI), AI, "no level: the highest rank")
UnitLevel = function() error("secret") end
H.eq(e:SpellOn("party1", def, AI), AI, "a level that throws: the highest rank")
UnitLevel = realLevel
H.eq(e:SpellOn("party1", def, AI), 1461, "read again: the lower one")
at(60) H.eq(e:SpellOn("party1", def, AI), AI, "and they level up: by name")

-- The client's top rank isn't in the list (a new rank): nothing is lowered.
e, def = intellect()
WoW.Know(99999, AI, "Rank 6")
e:RefreshSpells()
at(5) H.eq(e:SpellOn("party1", def, AI), AI, "a top rank the list lacks: by name")
e, def = intellect()
def.snglRanks = nil
e:RefreshSpells()
H.eq(e:SpellOn("party1", def, AI), AI, "no list: by name")

------------------------------------------------------------
-- A bad list is a load error
------------------------------------------------------------
local function bad(field, list, what)
    local ok, err = pcall(lib.Engine.New, { bucketSize = 8,
        defs = { { id = "ai", snglID = 1459, sngl = AI, [field] = list } } })
    H.check(not ok and tostring(err):find(field, 1, true) ~= nil, what .. ": refused, naming the field: " .. tostring(err))
end
for _, field in ipairs({ "snglRanks", "grpRanks" }) do
    bad(field, 1459, "not a list")
    bad(field, {}, "an empty list")
    bad(field, { 1459, 1460 }, "bare IDs")
    bad(field, { { 1459 } }, "no level")
    bad(field, { { "1459", 1 } }, "an ID that is no number")
    bad(field, { { 1460, 14 }, { 1459, 1 } }, "highest first")
    bad(field, { { 1459, 1 }, { 1460, 1 } }, "a level twice")
end

------------------------------------------------------------
-- The window
------------------------------------------------------------
local SNGL, GRP = H.NAME.FORT_SINGLE, H.NAME.FORT_GROUP
local rh, ui, E, fort
local MATES = { player = "Karuzo Elegia", party1 = "Sten Thornbeard", party2 = "Mirel Dawnsong" }
local GUIDS = { player = "P0", party1 = "P1", party2 = "P2" }
local function level(unit, n, over)
    local t = { name = MATES[unit], guid = GUIDS[unit], class = "PRIEST", level = n }
    for k, v in pairs(over or {}) do t[k] = v end
    WoW.SetUnit(unit, t)
end
-- `levels`: player, party1, party2. `buffed`: who starts with the buff.
local function open(levels, buffed, opts)
    opts = opts or {}
    WoW.reset()
    H.TeachSpells({})
    know(SNGL)
    if not opts.noGroup then know(GRP) end
    if opts.solo then level("player", levels[1])
    else
        H.Party3()
        for i, u in ipairs({ "player", "party1", "party2" }) do level(u, levels[i]) end
    end
    for _, u in ipairs({ "player", "party1", "party2" }) do WoW.range[u] = true end
    WoW.now = 1000
    rh = H.PriestUI()
    rh.config.visible.shadow = false
    rh.config.visible.spirit = false
    rh.config.showSolo = opts.solo
    ui, E, fort = rh.ui, rh.engine, rh.def("fort")
    fort.snglRanks, fort.grpRanks = opts.ranks or RANKS[SNGL], RANKS[GRP]
    fort.groupScope = opts.scope
    for k, v in pairs(opts.host or {}) do ui.host[k] = v end
    E:RefreshSpells()
    for _, u in ipairs(buffed or {}) do WoW.SetAura(u, SNGL, 3600, 3000) end
    ui:Update()
end
local function row()
    for _, r in ipairs(ui.rows) do if r._active and r._def.id == "fort" then return r end end
end
local function wired(n, spell, unit, what)
    H.eq(row():GetAttribute("spell" .. n), spell, what .. ": the spell")
    if spell then H.eq(row():GetAttribute("unit" .. n), unit, what .. ": on whom") end
end
-- Both wirings: as rebuilt, as PostClick leaves it, and as a click picks it.
local function both(n, spell, unit, what)
    ui:Update()
    wired(n, spell, unit, what .. ", rebuilt")
    ui:RowPreClick(row(), n == 1 and "LeftButton" or "RightButton")
    wired(n, spell, unit, what .. ", clicked")
    ui:RowPostClick(row())
    wired(n, spell, unit, what .. ", after the click")
end
local function hint()
    WoW.clearTooltip()
    ui:ShowClickHint(row())
    return WoW.tooltipText()
end
local function has(text, what)
    local t = hint()
    H.check(t:find(text, 1, true) ~= nil, what .. ": " .. t)
end
local function hasNot(text, what)
    local t = hint()
    H.check(t:find(text, 1, true) == nil, what .. ": " .. t)
end
local function pop(u)
    ui:UpdatePopover(row(), row()._members, fort)
    for _, pr in ipairs(ui.popRows) do if pr._active and pr._unit == u then return pr end end
end

-- Equal levels: what r53 did.
open({ 60, 60, 60 })
both(1, GRP, "player", "all 60, left")
both(2, SNGL, "player", "all 60, right")
hasNot("rank", "all 60: no rank named")

-- Everybody misses it, one of them low.
open({ 60, 60, 21 })
both(1, GRP, "player", "one low among others missing: the group form")
open({ 60, 21, 60 }, { "player" })
both(1, GRP, "party2", "the group form is never aimed at the low one")
both(2, 1245, "party1", "the right click gives them their rank")
H.check(hint():find(SNGL .. " rank 3 on Sten Thornbeard", 1, true) ~= nil, "the hint names the rank: " .. hint())

-- Only the low one misses it: no reagent.
open({ 60, 21, 60 }, { "player", "party2" })
both(1, 1245, "party1", "only the low one misses it: their single form")
both(2, 1245, "party1", "and by right click")
has("Too low level for " .. GRP, "the hint says why")
WoW.SetAura("party1", SNGL, 3600, 3400)
both(1, GRP, "player", "they have it: the group form, at will")
hasNot("Too low level for", "and nothing to explain")

-- Out of the single form's range they don't hold the group form off.
open({ 60, 21, 60 }, { "player", "party2" })
WoW.range.party1 = false
both(1, GRP, "player", "the low one out of range")

-- A stronger aura covers them: they don't need it.
open({ 60, 21, 60 }, { "player", "party2" })
WoW.DefineSpell(16609, "Warchief's Blessing")
fort.coveredBy = { 16609 }
E:RefreshSpells()
WoW.SetAura("party1", "Warchief's Blessing", 3600, 3000)
both(1, GRP, "player", "the low one covered")

-- The range is asked about the rank they would get.
open({ 60, 21, 60 })
do
    local asked, real = {}, C_Spell.IsSpellInRange
    C_Spell.IsSpellInRange = function(spell, unit) asked[#asked + 1] = spell return real(spell, unit) end
    H.eq(E:Reach("party1", fort, SNGL), "IN_RANGE", "in range of their rank")
    H.check(#asked == 1 and asked[1] == 1245, "and no other rank was asked about")
    C_Spell.IsSpellInRange = real
end

-- The same for a party-scope form, and for a host that respects durations.
open({ 60, 21, 60 }, { "player", "party2" }, { scope = "party" })
both(1, 1245, "party1", "party scope")
open({ 60, 21, 60 }, { "player", "party2" }, { host = { buffDuration = function() return true end } })
both(1, 1245, "party1", "respecting durations")
WoW.SetAura("party1", SNGL, 3600, 3400)
both(1, nil, nil, "respecting durations, nobody missing")
open({ 60, 21, 60 }, { "player", "party2" }, { host = { buffDuration = function() return true end } })
WoW.range.party1 = false
both(1, nil, nil, "respecting durations, the low one out of range: no reagent for the others")

-- Another raid group's low member.
open({ 60, 60, 60 })
WoW.reset()
H.TeachSpells({})
know(SNGL) know(GRP)
WoW.inRaid, WoW.groupMembers = true, 10
for i = 1, 10 do
    WoW.raidRoster[i] = { name = "Raider" .. i, subgroup = math.ceil(i / 5) }
    WoW.SetUnit("raid" .. i, { name = "Raider" .. i, guid = "R" .. i, class = "PRIEST", level = i == 8 and 30 or 60 })
    WoW.range["raid" .. i] = true
    if i ~= 8 then WoW.SetAura("raid" .. i, SNGL, 3600, 3000) end
end
ui:Update()
both(1, 2791, "raid8", "a low member of group 2, from group 1's row")

-- The group threshold: they are not among those the group form helps.
open({ 60, 21, 60 })
H.eq(E:GroupNeeders(row()._members, fort), 2, "two of the three can be given the group form")
ui.host.groupMin = function() return 3 end
both(1, SNGL, "player", "under the threshold: the single form")
open({ 60, 21, 60 })
H.eq(E:PickRaidTarget({ { unit = "party1" } }, fort), nil, "the raid pick never aims at them")

-- No reagent, and the group form not known.
open({ 60, 21, 60 }, { "player", "party2" }, { host = { groupReagentCount = function() return 0 end } })
both(1, 1245, "party1", "no reagent")
open({ 60, 21, 60 }, { "player", "party2" }, { noGroup = true })
both(1, 1245, "party1", "no group form, left")
open({ 60 }, nil, { solo = true })
both(1, SNGL, "player", "solo")

-- An unreadable level: what r53 did.
open({ 60, 0, 60 }, { "player", "party2" })
both(1, GRP, "party1", "level unknown, left")
both(2, SNGL, "party1", "level unknown, right")

------------------------------------------------------------
-- No rank lands
------------------------------------------------------------
-- Fortitude, known only from rank 4 (level 36) up in this list.
local HIGH = { { 2791, 36 }, { 10937, 48 }, { 10938, 60 } }
open({ 60, 15, 60 }, { "player" }, { ranks = HIGH })
local st = E:GroupStat(row()._members, fort)
H.check(st.nMiss == 1 and st.nLow == 1 and st.nNeed == 1 and st.nUnknown == 0, "too low: not counted as missing")
H.check(st.byUnit.party1.low and not st.byUnit.party2.low, "byUnit says who")
both(2, SNGL, "party2", "never aimed at")
WoW.SetAura("party2", SNGL, 3600, 2000)
both(2, SNGL, "party2", "nor as the last resort")
H.check(E:GroupStat(row()._members, fort).allHave, "everybody who can have it has it")
local pr = pop("party1")
H.eq(pr.timeTxt:GetText(), "LOW", "LOW in the list of names")
H.eq(pr:GetAttribute("spell1"), nil, "their left click casts nothing")
H.eq(pr:GetAttribute("spell2"), nil, "nor the right")
WoW.clearTooltip()
ui:PopRowEnter(pr)
H.check(WoW.tooltipText():find("Too low level", 1, true) ~= nil, "their tooltip: " .. WoW.tooltipText())
WoW.inCombat = true
has("too low level", "the needs list in combat")
has("Nobody else needs it.", "and nobody else needs it")
WoW.inCombat = false
-- Worn anyway (another caster's lower rank): shown as any buff.
WoW.SetAura("party1", SNGL, 3600, 1000)
H.eq(E:GroupStat(row()._members, fort).nLow, 0, "wearing it: not low")
H.check(pop("party1").timeTxt:GetText() ~= "LOW", "and their time is shown")

open({ 15, 15, 15 }, nil, { ranks = HIGH })
ui:RefreshTimers()
H.eq(row().missAll:GetText(), "LOW", "a row of them only")
H.check(row().missAll:IsShown() and not row().missCount:IsShown(), "with no count")
both(1, nil, nil, "nothing to cast, left")
both(2, nil, nil, "nothing to cast, right")

------------------------------------------------------------
-- The list of names
------------------------------------------------------------
open({ 60, 21, 60 })
pr = pop("party1")
H.eq(pr:GetAttribute("spell1"), 1245, "too low for the group rank: their left click is the single form")
H.eq(pr:GetAttribute("spell2"), 1245, "as is the right")
H.eq(pop("party2"):GetAttribute("spell1"), GRP, "the others keep the group form")
H.eq(ui.pop.hdrTxt:GetText(), GRP, "which the header names")
H.eq(pr.rangeTxt:GetText(), "R", "the range dot asks about their rank")
WoW.clearTooltip()
ui:PopRowEnter(pr)
H.check(WoW.tooltipText():find("Too low level for " .. GRP, 1, true) ~= nil, "their tooltip: " .. WoW.tooltipText())
ui:PopRowPreClick(pr)
H.eq(pr:GetAttribute("spell1"), 1245, "clicked, left")
H.eq(pr:GetAttribute("spell2"), 1245, "clicked, right")
ui:PopRowPostClick(pr)
H.eq(pr:GetAttribute("spell2"), 1245, "after the click")
level("party1", 60)
ui:SyncPopover()
H.eq(pr:GetAttribute("spell1"), GRP, "they level up: the group form again")
level("party1", 21)
ui:SyncPopover()
WoW.inCombat = true
ui:PopHeaderFromWiring()
H.eq(ui.pop.hdrTxt:GetText(), SNGL .. " / " .. GRP, "in combat the header names both, never an ID")
WoW.inCombat = false
open({ 21, 21, 21 }, nil, { noGroup = true })
pop("party1")
WoW.inCombat = true
ui:PopHeaderFromWiring()
H.eq(ui.pop.hdrTxt:GetText(), SNGL, "all of them low: the form, never an ID")
WoW.inCombat = false
-- A party-scope group form answers its own range: the dot is the single's.
open({ 60, 21, 60 }, nil, { scope = "party" })
WoW.range.party1 = { [GRP] = false, [SNGL] = true }
pr = pop("party1")
local red, green = pr.rangeTxt:GetTextColor()
H.check(red < 0.5 and green == 1, "their dot is about the spell their click casts")

------------------------------------------------------------
-- In combat: what was wired at the pull
------------------------------------------------------------
open({ 60, 21, 60 }, { "player", "party2" })
WoW.inCombat = true
ui:RowPreClick(row(), "RightButton")
wired(2, 1245, "party1", "in combat")
has(SNGL .. " rank 3 on Sten Thornbeard", "the hint reads the wiring")
H.check(not hint():find("1245", 1, true), "never as an ID")
WoW.inCombat = false

------------------------------------------------------------
-- A group cast while the reads are closed says nothing of them
------------------------------------------------------------
open({ 60, 21, 60 })
WoW.secret, WoW.auraReadsThrow = true, true
E:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 21564)
st = E:GroupStat(row()._members, fort)
H.eq(st.byUnit.party2.basis, "cast", "a 60: estimated from the cast")
H.check(st.byUnit.party1.basis ~= "cast", "the low one: not, it may not land on them")
WoW.secret, WoW.auraReadsThrow = false, false

-- The rank that was cast decides, not the highest known: rank 1 (level 48) from
-- the spellbook reaches a level 38, rank 2 (level 60) a level 50.
local function credited(lvl, id, want, what, change)
    open({ 60, lvl, 60 })
    if change then change() end
    WoW.secret, WoW.auraReadsThrow = true, true
    E:RefusalEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", id)
    local s = E:GroupStat(row()._members, fort)
    H.eq(s.byUnit.party1.basis == "cast", want, what)
    H.eq(s.byUnit.party2.basis, "cast", what .. ": the 60 is credited")
    WoW.secret, WoW.auraReadsThrow = false, false
end
credited(45, 21562, true, "rank 1 on a level 45")
credited(38, 21562, true, "rank 1 on a level 38, its limit")
credited(37, 21562, false, "rank 1 on a level 37")
credited(50, 21564, true, "rank 2 on a level 50, its limit")
credited(49, 21564, false, "rank 2 on a level 49")
credited(45, 21564, false, "rank 2 on a level 45")
credited(-1, 21564, true, "a level the client won't say")
credited(21, 21564, true, "no list: nobody is left out", function() fort.grpRanks = nil end)
credited(21, 21562, true, "a rank the list doesn't have", function() fort.grpRanks = { { 21564, 60 } } end)

------------------------------------------------------------
-- A refusal is of the rank they would get
------------------------------------------------------------
_G.SPELL_FAILED_AURA_BOUNCED = "A more powerful spell is already active"
local n = 0
local function bounce(name, id)
    n = n + 1
    E:RefusalEvent("UNIT_SPELLCAST_SENT", "player", name, "b" .. n, id)
    E:RefusalEvent("UNIT_SPELLCAST_FAILED", "player", "b" .. n, id)
    E:RefusalEvent("UI_ERROR_MESSAGE", 57, SPELL_FAILED_AURA_BOUNCED)
end
open({ 60, 21, 60 })
local short = GetUnitName("party1", false)
bounce(short, 10938)
H.eq(E:RefusalOf("party1", fort), nil, "the top rank refused: not the one they get")
bounce(short, 1245)
H.check(E:RefusalOf("party1", fort) ~= nil, "their own rank refused: kept")
ui:RowPreClick(row(), "RightButton")
H.check(row():GetAttribute("unit2") ~= "party1", "and the click skips them")
WoW.SetAura("player", SNGL, 3600, 3000)
WoW.SetAura("party2", SNGL, 3600, 3000)
H.eq(E:LowMissing(row()._members, fort, true), nil, "nor does the left click pick them")
H.eq(E:LowMissing(row()._members, fort), "party1", "though what a fight inherits does")
ui:RowPreClick(row(), "LeftButton")
wired(1, GRP, "player", "clicked")
level("party1", 40)
H.eq(E:RefusalOf("party1", fort), nil, "they level into another rank: a fresh start")

------------------------------------------------------------
-- A cast sent under r52, refused after this copy took over
------------------------------------------------------------
for _, case in ipairs({ { 10938, true, "the highest rank" }, { 1245, false, "a lower one, from the spellbook" } }) do
    LibStub = nil
    H.loadLibGlass()
    assert(loadfile("LibStub/LibStub.lua"))()
    assert(loadfile("tests/fixtures/LibGroupBuffs-r52.lua"))("Test", {})
    WoW.reset()
    H.TeachSpells({})
    know(SNGL)
    know(GRP)
    H.Party3()
    for _, u in ipairs({ "player", "party1", "party2" }) do level(u, 60) end
    WoW.now = 1000
    rh = H.PriestUI()
    E, fort = rh.engine, rh.def("fort")
    E:RefreshSpells()
    E:RefusalEvent("UNIT_SPELLCAST_SENT", "player", GetUnitName("party1", false), "up", case[1])
    local pending = E.refusals and E.refusals.casts.up
    H.check(pending and pending.ranks == nil, "r52's record, with no ranks in it")
    H.loadLibrary()
    H.check(E.SpellOn ~= nil, "the same engine, on this copy")
    E:RefusalEvent("UNIT_SPELLCAST_FAILED", "player", "up", case[1])
    E:RefusalEvent("UI_ERROR_MESSAGE", 57, SPELL_FAILED_AURA_BOUNCED)
    H.eq(E:RefusalOf("party1", fort) ~= nil, case[2], "refused across the upgrade: " .. case[3])
end

H.done("test_low_level")
