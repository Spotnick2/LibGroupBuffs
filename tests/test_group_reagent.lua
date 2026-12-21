------------------------------------------------------------
-- test_group_reagent.lua - no reagent in the bags: the left click casts the
-- single form (r52, #159).
--
-- The group form was picked with none left, and the client refused it. The
-- host's groupReagentCount(def) answers the count: exactly 0 changes the
-- click, nil (unknown, or nothing spent) never does.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_group_reagent.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local lib = H.loadLibrary()

local SNGL, GRP = H.NAME.FORT_SINGLE, H.NAME.FORT_GROUP
local count, min, asked
local rh, ui

-- A raid of 10 (two rows), or a party of 3 (one), with nobody buffed.
local function open(opts)
    opts = opts or {}
    WoW.reset()
    H.TeachSpells(opts.spells or { "FORT_SINGLE", "FORT_GROUP" })
    if opts.solo then
        WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
        WoW.range.player = true
    elseif opts.party then
        H.Party3()
    else
        WoW.inRaid = true
        WoW.groupMembers = 10
        for i = 1, 10 do
            local nm = "Raider" .. i .. " Sur"
            WoW.raidRoster[i] = { name = nm, subgroup = math.ceil(i / 5) }
            WoW.SetUnit("raid" .. i, { name = nm, guid = "R" .. i, class = "PRIEST" })
            WoW.range["raid" .. i] = true
        end
    end
    rh = H.PriestUI()
    rh.config.visible.shadow = false
    rh.config.visible.spirit = false
    rh.config.showSolo = opts.solo
    ui = rh.ui
    if not opts.noHook then
        ui.host.groupReagentCount = function(def)
            asked = def
            return count
        end
    end
    ui.host.groupMin = function() return min end
    rh.engine:RefreshSpells()
    if opts.scope then rh.def("fort").groupScope = opts.scope end
    ui:Update()
end
local function row()
    for _, r in ipairs(ui.rows) do if r._active and r._def.id == "fort" then return r end end
end
local function click()
    local r = row()
    ui:RowPreClick(r, "LeftButton")
    return r:GetAttribute("spell1"), r:GetAttribute("unit1")
end
local function hint()
    WoW.clearTooltip()
    ui:ShowClickHint(row())
    return WoW.tooltipText()
end

------------------------------------------------------------
-- The decision
------------------------------------------------------------
H.check(not pcall(lib.UI.New, { engine = H.PriestEngine().engine, owner = "Priestly", groupReagentCount = 0 }),
    "groupReagentCount must be a function")

for _, c in ipairs({ { 0, SNGL }, { 1, GRP }, { 40, GRP }, { "nil", GRP }, { false, GRP }, { "0", GRP } }) do
    count = c[1]
    if count == "nil" then count = nil end
    open()
    local what = "count " .. tostring(c[1]) .. ": "
    H.eq(row():GetAttribute("spell1"), c[2], what .. "wired")
    H.eq(row():GetAttribute("spell2"), SNGL, what .. "the right click is the single form as ever")
    local s, u = click()
    H.eq(s, c[2], what .. "clicked")
    H.check(u and u:find("^raid%d+$") ~= nil, what .. "on a member")
    H.eq(asked and asked.id, "fort", what .. "asked about the def")
    local t = hint()
    H.eq(t:find("No reagent for " .. GRP .. " in your bags.", 1, true) ~= nil, c[2] == SNGL and c[1] == 0,
        what .. "the hint says why only when that is why: " .. t)
    H.check(t:find(c[2], 1, true) == 1, what .. "and is titled with the form cast: " .. t)
end

count = 0
open({ noHook = true })
H.eq(click(), GRP, "no hook: the group form, as before")
H.check(hint():find("No reagent", 1, true) == nil, "and no word of a reagent")

-- The single form tops up inside the clicked row.
open()
ui:RowPreClick(ui.rows[2], "LeftButton")
H.eq(ui.rows[2]:GetAttribute("unit1"), "raid6", "the second row's click stays in its own group")

open({ party = true, scope = "party" })
H.eq(click(), SNGL, "a party-scoped group form too")
open({ party = true })
H.eq(click(), SNGL, "and in a party")

open({ spells = { "FORT_GROUP" } })
H.eq(click(), GRP, "the single form not learned: the group form, and the client's own error")
H.check(hint():find("No reagent for", 1, true) == nil, "with no claim about a single form")

-- With the host's threshold, and solo: neither changes, and neither is blamed
-- on the reagent.
min = 3
open()
H.eq(click(), SNGL, "10 need it, over the threshold, none left: single")
H.check(hint():find("No reagent", 1, true) ~= nil, "because of the reagent")
min = 11
open()
H.eq(click(), SNGL, "under the threshold: single")
H.check(hint():find("No reagent", 1, true) == nil, "because of the threshold")
min = nil
open({ solo = true })
H.eq(click(), SNGL, "solo: single")
H.check(hint():find("No reagent", 1, true) == nil, "because of the solo rule")

------------------------------------------------------------
-- A bag change
------------------------------------------------------------
-- Rebuilds asked for by the footer, with nothing else running.
local function bag(c)
    count = c
    ui:RefreshFooter()
end
count = 0
open()
WoW.flushTimers(1)
local builds = rh.layouts
bag(0)
WoW.flushTimers(1)
H.eq(rh.layouts, builds, "opened with none left: already wired for it, no second rebuild")
count = 2
open()
WoW.flushTimers(1)
builds = rh.layouts
bag(1)
WoW.flushTimers(1)
H.check(rh.layouts == builds and row():GetAttribute("spell1") == GRP, "2 to 1: nothing to rewire")
bag(0)
WoW.flushTimers(1)
H.check(rh.layouts == builds + 1 and row():GetAttribute("spell1") == SNGL, "the last one spent: rewired once")
bag(0)
WoW.flushTimers(1)
H.eq(rh.layouts, builds + 1, "and not again")
bag(5)
WoW.flushTimers(1)
H.check(rh.layouts == builds + 2 and row():GetAttribute("spell1") == GRP, "restocked: the group form")
bag(nil)
WoW.flushTimers(1)
H.eq(rh.layouts, builds + 2, "a rank that can't be read any more: nothing to do")

-- The host need not say so: the window's own ticker finds it.
count = 0
for _ = 1, 8 do H.runScript(ui.main, "OnUpdate", 0.5) end
WoW.flushTimers(1)
H.eq(row():GetAttribute("spell1"), SNGL, "no BAG_UPDATE forwarded: found within three seconds")

-- An open popover follows on its own tick.
count = 3
ui:Update()
ui:RowEnter(row())
WoW.mouseOver[row()] = true
H.eq(ui.pop.hdrTxt:GetText(), GRP, "popover: the group form")
count = 0
ui:RefreshTimers()
H.eq(ui.pop.hdrTxt:GetText(), SNGL, "none left: the single form")
H.eq(select("#", ui:PopLeftSpell(false)), 1, "its spell goes into SetAttribute alone, without the reason")
for _, pr in ipairs(ui.popRows) do
    if pr._active then H.eq(pr:GetAttribute("spell1"), SNGL, "on every button") end
end
ui:PopRowPreClick(ui.popRows[1], "LeftButton")
H.eq(ui.popRows[1]:GetAttribute("spell1"), SNGL, "and on its click")

-- Hovered as the last one goes: the rebuild redraws the hint.
bag(3)
WoW.flushTimers(1)
H.check(WoW.tooltipText():find("No reagent", 1, true) == nil, "hovered with 3 left: nothing said")
WoW.clearTooltip()
bag(0)
WoW.flushTimers(1)
H.check(WoW.tooltipText():find("No reagent for " .. GRP, 1, true) ~= nil, "the last one gone: said: " .. WoW.tooltipText())
WoW.mouseOver[row()] = nil
ui:RowLeave()

------------------------------------------------------------
-- Combat
------------------------------------------------------------
count = 1
open()
WoW.flushTimers(1)
WoW.inCombat = true
bag(0)
WoW.flushTimers(1)
H.eq(row():GetAttribute("spell1"), GRP, "the last one spent in combat: nothing is rewired")
local ct = hint()
H.check(ct:find("No reagent left in your bags: it can't be cast.", 1, true) ~= nil, "and the hint says it fails: " .. ct)
count = 1
H.check(hint():find("No reagent", 1, true) == nil, "one in the bags: no such line")
count = 0
WoW.inCombat = false
ui:RefreshFooter()
WoW.flushTimers(1)
H.eq(row():GetAttribute("spell1"), SNGL, "after the fight it is")
WoW.inCombat = true
H.check(hint():find("No reagent", 1, true) == nil, "a fight that began with the single form wired: nothing fails")
WoW.inCombat = false

-- The last one spent just before the pull (Codex P2 on #162): the fight starts
-- before the queued rebuild, and must inherit the single form all the same.
count = 1
open()
WoW.flushTimers(1)
ui:RowEnter(row())
WoW.mouseOver[row()] = true
H.eq(ui.popRows[1]:GetAttribute("spell1"), GRP, "one left: the popover casts the group form")
builds = rh.layouts
bag(0)
WoW.inCombat = true
H.eq(rh.layouts, builds, "no rebuild has run yet")
for i, r in ipairs(ui.rows) do
    if r._active then
        H.eq(r:GetAttribute("spell1"), SNGL, "row " .. i .. ": the single form, before the timer")
        H.eq(r:GetAttribute("unit1"), i == 1 and "raid1" or "raid6", "row " .. i .. ": aimed in its own group")
    end
end
for _, pr in ipairs(ui.popRows) do
    if pr._active then H.eq(pr:GetAttribute("spell1"), SNGL, "the open popover too") end
end
H.eq(ui.pop.hdrTxt:GetText(), SNGL, "and its header")
WoW.flushTimers(1)
H.check(rh.layouts == builds and row():GetAttribute("spell1") == SNGL, "the timer, in combat, changes nothing")
WoW.inCombat = false
WoW.mouseOver[row()] = nil
ui:RowLeave()
ui:Update()
bag(2)
WoW.inCombat = true
H.eq(row():GetAttribute("spell1"), GRP, "restocked just before the pull: the group form")
WoW.inCombat = false
WoW.flushTimers(1)

-- A closed window is left alone; opening it wires it.
count = 1
open()
WoW.flushTimers(1)
local closedRow = row()
ui:Close()
bag(0)
H.eq(closedRow:GetAttribute("spell1"), GRP, "closed: nothing rewired")
ui:Update()
H.eq(row():GetAttribute("spell1"), SNGL, "opened: the single form")

-- A preview asks nothing and rewires nothing.
count = 5
open()
WoW.flushTimers(1)
ui:SetPreview(5)
asked = nil
bag(0)
WoW.flushTimers(1)
H.eq(asked, nil, "a preview doesn't ask")
ui:SetPreview(nil)
ui:Update()   -- the host's own next step
H.eq(row():GetAttribute("spell1"), SNGL, "the live window comes back wired by the count")

-- A window an r51 copy built has no record yet.
count = 0
open()
WoW.flushTimers(1)
ui.noReagent = nil
builds = rh.layouts
ui:RefreshFooter()
WoW.flushTimers(1)
ui:RefreshFooter()
WoW.flushTimers(1)
H.eq(rh.layouts, builds + 1, "upgraded in place with none left: one rebuild")

H.done("group reagent")
