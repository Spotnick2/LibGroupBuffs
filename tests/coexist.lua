-- tests/coexist.lua - Buffy and the matching standalone in ONE mock client
-- (#107, PR B).
--
-- Every installed host shares one LibStub copy of this library, so a player
-- running Buffy and Priestly (or Magely, or Wildly) together runs one
-- library, two instances, two windows. The unit tests cover each part with
-- synthetic hosts; this file loads the two real ones, the way the client does:
--
--   * the standalone keeps the library tag its .pkgmeta pins (an older copy,
--     read from tests/fixtures/LibGroupBuffs-<tag>.lua) and Buffy carries the
--     candidate, so the client runs mixed copies;
--   * in either load order (COEXIST_ORDER). In `standalone-first` the
--     standalone's instance, engine and UI object are made by the OLD copy
--     before the candidate loads and upgrades them: the case a newer Buffy
--     installed beside an older standalone gives. The frames are not: every
--     host builds them in ui:Init() at PLAYER_LOGIN, which the client fires
--     after every addon has loaded, so the newest copy builds both windows
--     here as it does in the client. A window an older copy built is
--     tests/test_ui_window.lua's case ("A WINDOW built by an older copy");
--     a host that ever builds its frames at load gets it here unchanged;
--   * a third order, `standalone-only`, never loads Buffy. It runs the vendor
--     visit alone: the standalone buys for itself once Buffy isn't there;
--   * each addon's files get its own private `ns`, and its ADDON_LOADED fires
--     after its files, before the next addon's; one PLAYER_LOGIN after both.
--
-- Run from the STANDALONE's root, so the mock client is its own: its kit pin,
-- and its tests/wow_stubs.lua (the shared stub from LIBGROUPBUFFS plus its own
-- globals). Buffy's globals and widget methods are added on top, as Buffy's
-- tests/harness.lua declares them. tests/coexist.sh runs every order.
--
--   LIBGROUPBUFFS   the candidate library (the shared stub, Buffy's copy, the
--                   fixtures and tests/consumers.txt are read from it)
--   BUFFY           Buffy, checked out at its tests/consumers.txt commit
--   LIBGLASS        the standalone's LibGlass pin
--   BUFFY_LIBGLASS  Buffy's LibGlass pin (default: LIBGLASS)
--   WOWTESTKIT      the standalone's kit pin
--   COEXIST_HOST    Priestly | Magely | Wildly
--   COEXIST_ORDER   standalone-first | buffy-first | standalone-only
--   COEXIST_OLD     the standalone's .pkgmeta tag for the library, e.g. r39
--
-- What it reads of a host is the one seam each already has: Buffy.ui,
-- Buffy.engine, Buffy.GB, Buffy.Material(); <Host>._test.ui, ._test.engine
-- and <Host>.GB. The vendor visit adds <Host>_SetConfig, Buffy.SetConfig and
-- Buffy.class.restock. Spell inputs come from engine.defs, whatever file or private
-- ns built them. A renamed seam stops the run naming the host and the field.
-- A Lua error anywhere stops this order with its traceback, on purpose.

local MAJOR = "LibGroupBuffs-1.0"

local function env(k, default)
    local v = os.getenv(k)
    if v == nil or v == "" then
        if default ~= nil then return default end
        error("coexist: set " .. k, 0)
    end
    return (v:gsub("\\", "/"):gsub("/$", ""))
end
local LIB    = env("LIBGROUPBUFFS")
local BUFFY  = env("BUFFY")
local GLASS  = env("LIBGLASS")
local BGLASS = env("BUFFY_LIBGLASS", GLASS)
local HOST   = env("COEXIST_HOST")
local ORDER  = env("COEXIST_ORDER")
local OLD    = env("COEXIST_OLD")
assert(ORDER == "standalone-first" or ORDER == "buffy-first" or ORDER == "standalone-only",
    "coexist: COEXIST_ORDER is standalone-first, buffy-first or standalone-only, not " .. ORDER)
assert(OLD:match("^r%d+$"), "coexist: COEXIST_OLD is a release tag like r39, not " .. OLD)

local function read(path)
    local f = assert(io.open(path, "rb"), "coexist: cannot read " .. path)
    local s = f:read("*a"):gsub("\r\n", "\n"); f:close(); return s
end

-- The class the pair shares: the standalone's first class token in the
-- manifest, which Buffy's line must list too.
local CLASS, BUFFY_CLASSES
for line in read(LIB .. "/tests/consumers.txt"):gmatch("[^\n]+") do
    local name, rest = line:match("^(%S+)%s+%S+%s+%x+%s+(.*)$")
    if name == HOST then CLASS = rest:match("^(%S+)") end
    if name == "Buffy" then BUFFY_CLASSES = " " .. rest .. " " end
end
assert(CLASS, "coexist: " .. HOST .. " is not in tests/consumers.txt")
assert(BUFFY_CLASSES and BUFFY_CLASSES:find(" " .. CLASS .. " ", 1, true),
    "coexist: Buffy's line in tests/consumers.txt does not list " .. CLASS)

local MINOR_LINE = 'MAJOR, MINOR = "LibGroupBuffs%-1%.0", (%d+)'
local CANDIDATE = tonumber(read(LIB .. "/LibGroupBuffs.lua"):match(MINOR_LINE))
local OLD_FILE = LIB .. "/tests/fixtures/LibGroupBuffs-" .. OLD .. ".lua"
local OLD_MINOR = tonumber(read(OLD_FILE):match(MINOR_LINE))
assert(CANDIDATE and OLD_MINOR, "coexist: cannot read the MINORs")
assert(OLD_MINOR == tonumber(OLD:sub(2)), "coexist: " .. OLD_FILE .. " declares r" .. OLD_MINOR)

-- ─── The client ──────────────────────────────────────────────────────────────

dofile("tests/wow_stubs.lua")          -- the standalone's own layer
-- Buffy's, as its tests/harness.lua declares them.
WoW.allowGlobal("Buffy", "BuffyDB", "BuffyAccountDB", "SLASH_BUFFY1", "GlassUI")
-- Buffy and Priestly hand an error in their settings page to the client's error handler and log
-- in without it. The kit has none (WowTestKit #158), so this one records what it gets, and the
-- last check fails on any: an error here never passes unseen.
local handled = {}
WoW.allowGlobal("geterrorhandler")
geterrorhandler = function() return function(e) handled[#handled + 1] = tostring(e) end end
WoW.allowMethod("SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetCheckedTexture",
    "EnableKeyboard")
WoW.SetPlayerDefaults({ class = CLASS, name = "Coexist Testcase", level = 60 })
WoW.reset()
-- Which addons are loaded, as C_AddOns.IsAddOnLoaded answers it (loadedOrLoading, loaded;
-- forever-api 71542). The shared stub has none, and each standalone's layer its own.
local addonsLoaded = {}
C_AddOns.IsAddOnLoaded = function(name)
    local is = addonsLoaded[name] == true
    return is, is
end
-- Both hosts register READY_CHECK at file load; refused, each owner must get
-- its own record, and in standalone-first the first one survives the upgrade.
WoW.refusedEvents.READY_CHECK = true

local function run(path, name, ns)
    assert(loadfile(path))(name, ns)
end
local function xml(root, path, name, ns)
    local dir = path:match("^(.*/)") or ""
    local s = read(root .. "/" .. path):gsub("<!%-%-.-%-%->", "")
    for tag, file in s:gmatch('<(%a+)%s+file="([^"]+)"') do
        local p = dir .. file:gsub("\\", "/")
        if tag == "Include" then xml(root, p, name, ns)
        elseif tag == "Script" then run(root .. "/" .. p, name, ns) end
    end
end
-- One addon, as its TOC loads it: LibGlass, its copy of this library (the
-- bundled LibStub, then the library file), then its own .lua lines; then its
-- ADDON_LOADED.
local function loadAddon(name, root, glass, libFile)
    local ns = {}
    addonsLoaded[name] = true
    xml(glass, "LibGlass-1.0.xml", name, ns)
    run(LIB .. "/LibStub/LibStub.lua", name, ns)
    run(libFile, name, ns)
    for line in read(root .. "/" .. name .. ".toc"):gmatch("[^\n]+") do
        line = line:gsub("%s+$", "")
        if not line:match("^%s*#") and line:match("%.lua$") then
            run(root .. "/" .. line:gsub("\\", "/"), name, ns)
        end
    end
    WoW.dispatch("ADDON_LOADED", name)
end

local function seam(t, field, what)
    local v = t and t[field]
    if v == nil then error("coexist: " .. what .. "." .. field .. " is missing (the host's test seam changed)", 0) end
    return v
end
local function standaloneSeam()
    local g = _G[HOST]
    if type(g) ~= "table" then error("coexist: no " .. HOST .. " global after its files loaded", 0) end
    local t = seam(g, "_test", HOST)
    return { ui = seam(t, "ui", HOST .. "._test"), engine = seam(t, "engine", HOST .. "._test"),
             gb = seam(g, "GB", HOST) }
end

local S, B
local function loadStandalone()
    loadAddon(HOST, ".", GLASS, OLD_FILE)
    S = standaloneSeam()    -- captured before Buffy loads, in standalone-first
end
local function loadBuffy() loadAddon("Buffy", BUFFY, BGLASS, LIB .. "/LibGroupBuffs.lua") end
if ORDER == "buffy-first" then loadBuffy() end
loadStandalone()
if ORDER == "standalone-first" then loadBuffy() end
if ORDER ~= "standalone-only" then
    if type(Buffy) ~= "table" then error("coexist: no Buffy global after its files loaded", 0) end
    B = { ui = seam(Buffy, "ui", "Buffy"), engine = seam(Buffy, "engine", "Buffy"), gb = seam(Buffy, "GB", "Buffy"),
          material = seam(Buffy, "Material", "Buffy") }
end

-- The player knows both engines' spells, then logs in, in a party of five.
for _, h in ipairs({ S, B }) do
    for _, d in ipairs(h.engine.defs or {}) do
        if d.snglID then WoW.Know(d.snglID, d.sngl) end
        if d.grpID then WoW.Know(d.grpID, d.grp) end
    end
end
-- Which material drew each frame's panel: every instance's Apply looks up
-- LibGlass's lib.impl.Apply at call time, so one wrapper sees them all. Both
-- hosts use the Clean preset here, so the textures alone cannot tell them apart.
local appliedBy = {}
do
    local impl = LibStub("LibGlass-1.0").impl
    local apply = impl.Apply
    impl.Apply = function(inst, frame, ...)
        appliedBy[frame] = inst
        return apply(inst, frame, ...)
    end
end
WoW.dispatch("PLAYER_LOGIN")
WoW.dispatch("SPELLS_CHANGED")
WoW.flushTimers()
WoW.SetUnit("party1", { name = "Coexist Mage", class = "MAGE" })
WoW.SetUnit("party2", { name = "Coexist Druid", class = "DRUID" })
WoW.SetUnit("party3", { name = "Coexist Priest", class = "PRIEST" })
WoW.SetUnit("party4", { name = "Coexist Warrior", class = "WARRIOR" })
WoW.groupMembers = 5
WoW.dispatch("GROUP_ROSTER_UPDATE")
WoW.dispatch("GROUP_JOINED")
WoW.flushTimers()

local L = HOST .. " " .. ORDER .. ": "

local function finish()
    eq(table.concat(handled, " | "), "", L .. "no error went to the client's error handler")
    done("coexist " .. HOST .. " " .. ORDER)
end

-- ─── A vendor visit: "Buffy always" (#149, Buffy #130) ───────────────────────

-- Both addons can restock the class's reagent. While Buffy is loaded the
-- standalone buys nothing, even with Buffy's restocking off, and nothing
-- either when the client can't say whether Buffy is loaded.
--
-- The reagent of the class's group form at Rank 1, and the two setting keys,
-- which the addons share (Buffy's Family/ recipe, checked below).
local RESTOCK = {
    PRIEST = { item = 17028, enabled = "autoBuyCandles", target = "candleTarget" },   -- Holy Candle
    DRUID  = { item = 17021, enabled = "autoBuyGift",    target = "giftTarget" },     -- Wild Berries
    MAGE   = { item = 17020, enabled = "autoBuyPowder",  target = "powderTarget" },   -- Arcane Powder
}
local function vendorVisits()
    local R = assert(RESTOCK[CLASS], "coexist: no restock reagent for " .. CLASS)
    local setS = seam(_G, HOST .. "_SetConfig", "_G")
    local setB = B and seam(Buffy, "SetConfig", "Buffy")
    -- The rank the reagent depends on, read plainly: each def's grpID is its Rank 1.
    for _, d in ipairs(S.engine.defs) do
        for _, e in ipairs(WoW.spellbook) do if d.grp and e.name == d.grp then e.subText = "Rank 1" end end
    end
    WoW.dispatch("SPELLS_CHANGED")
    WoW.merchantItems = { { itemID = R.item, price = 1, numAvailable = -1, stackCount = 1, isPurchasable = true } }
    WoW.money = 1000000
    setS(R.target, 80)
    if B then setB(R.target, 80) end

    local function total()
        local n = 0
        for _, p in ipairs(WoW.purchases) do n = n + p.quantity end
        return n
    end
    -- One visit, 20 in the bags and a target of 80, then the vendor closed and opened
    -- again twice: with nothing arrived yet, and with part of it in the bags. What was
    -- bought is read from the purchase log, at the first opening and once every event
    -- and timer has run; whose chat line reports it is a check of its own, since a late
    -- purchase has nothing to report yet (Codex on #153).
    local function visit(standaloneOn, buffyOn, bought, by, what)
        setS(R.enabled, standaloneOn)
        if B then setB(R.enabled, buffyOn) end
        WoW.itemCounts = { [R.item] = 20 }
        WoW.purchases, WoW.messages = {}, {}
        WoW.dispatch("MERCHANT_SHOW")
        local first = total()
        WoW.dispatch("MERCHANT_CLOSED")
        WoW.dispatch("MERCHANT_SHOW")
        WoW.itemCounts = { [R.item] = 20 + math.floor(first / 3) }
        WoW.dispatch("BAG_UPDATE_DELAYED")
        WoW.dispatch("MERCHANT_CLOSED")
        WoW.dispatch("MERCHANT_SHOW")
        WoW.itemCounts = { [R.item] = 20 + total() }
        WoW.dispatch("BAG_UPDATE_DELAYED")
        WoW.dispatch("MERCHANT_CLOSED")
        WoW.flushTimers()
        local said = {}
        for _, m in ipairs(WoW.messages) do
            if m:find("Restock:", 1, true) then said[#said + 1] = m:match("%[(%a+)%]") or m end
        end
        eq(first, bought, L .. what .. ": bought at the first opening")
        eq(total(), bought, L .. what .. ": bought in all, reopened vendor and timers included")
        eq(table.concat(said, "+"), by, L .. what .. ": who reports it")
    end

    if not B then
        eq(Buffy, nil, L .. "Buffy was never loaded")
        visit(true, nil, 60, HOST, "without Buffy, " .. HOST .. " restocks")
        visit(false, nil, 0, "", "without Buffy, " .. HOST .. "'s restocking off")
        return
    end

    local recipe = seam(seam(Buffy, "class", "Buffy"), "restock", "Buffy.class")
    eq(recipe.enabledKey .. " " .. recipe.targetKey .. " " .. tostring(recipe.items()[1]),
        R.enabled .. " " .. R.target .. " " .. R.item, L .. "Buffy's recipe names the same keys and reagent")

    visit(true, true, 60, "Buffy", "both restocking")
    visit(true, false, 0, "", "Buffy's restocking off")

    local real = C_AddOns.IsAddOnLoaded
    C_AddOns.IsAddOnLoaded = function() error("no answer") end
    visit(true, false, 0, "", "IsAddOnLoaded raises an error, Buffy's restocking off")
    visit(true, true, 60, "Buffy", "IsAddOnLoaded raises an error, both restocking")
    C_AddOns.IsAddOnLoaded = real

    -- The control: in this same client, the standalone was ready to buy in every visit above.
    addonsLoaded.Buffy = nil
    visit(true, false, 60, HOST, "(control) Buffy reported not loaded")
    addonsLoaded.Buffy = true
end

if ORDER == "standalone-only" then vendorVisits(); finish() end   -- finish() ends the run

-- ─── One library ─────────────────────────────────────────────────────────────

local lib, active = LibStub:GetLibrary(MAJOR)
eq(active, math.max(CANDIDATE, OLD_MINOR), L .. "the newest copy loaded is the one running")
eq(lib.ready, active, L .. "and it finished loading")
check(lib.instances.Buffy == B.gb, L .. "Buffy's instance is the library's")
check(lib.instances[HOST] == S.gb, L .. HOST .. "'s instance is the library's, across the upgrade")
check(getmetatable(B.gb) == lib.instanceMT and getmetatable(S.gb) == lib.instanceMT,
    L .. "both instances read the active copy's shared data")
check(B.gb.API == lib.API and S.gb.API == lib.API, L .. "both see one lib.API")

-- ─── Materials ───────────────────────────────────────────────────────────────

local mat = B.material()
check(type(mat) == "table", L .. "Buffy built its own material")
check(type(lib.glass) == "table", L .. "the library built its default material")
check(mat ~= lib.glass, L .. "Buffy's material is not the library's default")
check(B.ui.host.glass == mat, L .. "Buffy's window draws with Buffy's material")
eq(S.ui.host.glass, nil, L .. HOST .. "'s window draws with the library's default")
check(B.ui.main ~= S.ui.main, L .. "two windows")
check(appliedBy[B.ui.main] == mat, L .. "Buffy's panel was drawn by Buffy's material")
check(appliedBy[S.ui.main] ~= nil and appliedBy[S.ui.main] == lib.glass,
    L .. HOST .. "'s panel was drawn by the library's default")
check(B.ui.main:IsShown() and S.ui.main:IsShown(), L .. "both windows open on joining the party")

-- ─── lib.API's shared state ──────────────────────────────────────────────────

-- Per-owner event failures.
local byOwner = lib.API.eventFailuresByOwner
check(lib.API.eventFailures.READY_CHECK ~= nil, L .. "the refused event is recorded once for the client")
check(byOwner.Buffy and byOwner.Buffy.READY_CHECK ~= nil, L .. "Buffy has its record of the refusal")
check(byOwner[HOST] and byOwner[HOST].READY_CHECK ~= nil, L .. HOST .. " has its record of the refusal")
check(byOwner.Buffy ~= byOwner[HOST], L .. "the two records are separate tables")
check(B.gb.EventFailures() == byOwner.Buffy, L .. "Buffy's instance reports Buffy's record")
check(S.gb.EventFailures() == byOwner[HOST], L .. HOST .. "'s instance reports its own record")

-- rankUnreadable: one record by spell name, written by whichever host reads
-- the rank; each engine's SpellReport names only its own spells.
local function reportRanks(engine)
    local out = {}
    for _, r in ipairs(engine:SpellReport().ranks or {}) do out[r.name] = r.subtext end
    return out
end
local shared
for _, sd in ipairs(S.engine.defs) do
    for _, bd in ipairs(B.engine.defs) do
        if sd.grp and sd.grp == bd.grp then shared = shared or sd.grp end
    end
end
check(shared ~= nil, L .. "both engines own a group spell")
if shared then
    local entry
    for _, e in ipairs(WoW.spellbook) do if e.name == shared then entry = e end end
    entry.subText = "Rang inconnu"
    local rank, how = B.gb.API.GetSpellRank(shared)
    eq(how, "unreadable", L .. "an unreadable rank is read as unreadable")
    eq(rank, nil, L .. "with no rank")
    eq(reportRanks(B.engine)[shared], "Rang inconnu", L .. "Buffy's report names its unreadable spell")
    eq(reportRanks(S.engine)[shared], "Rang inconnu", L .. HOST .. "'s report names the same record")

    WoW.Know(990001, "Coexist Foreign Spell", "Rang inconnu")
    S.gb.API.GetSpellRank("Coexist Foreign Spell")
    eq(lib.API.rankUnreadable["Coexist Foreign Spell"], "Rang inconnu", L .. "a foreign spell is recorded")
    eq(reportRanks(B.engine)["Coexist Foreign Spell"], nil, L .. "Buffy's report leaves it out")
    eq(reportRanks(S.engine)["Coexist Foreign Spell"], nil, L .. HOST .. "'s report leaves it out")

    entry.subText = "Rank 2"
    rank, how = S.gb.API.GetSpellRank(shared)
    eq(how, "read", L .. "the rank reads once the client says it plainly")
    eq(rank, 2, L .. "as rank 2")
    eq(lib.API.rankUnreadable[shared], nil, L .. "the record is cleared, for both hosts")
    eq(reportRanks(B.engine)[shared], nil, L .. "Buffy's report drops it")
    eq(reportRanks(S.engine)[shared], nil, L .. HOST .. "'s report drops it")
end

-- ─── The two windows ─────────────────────────────────────────────────────────

-- What a window shows: its active, shown rows, as "group:def".
local function shown(ui)
    local out = {}
    for _, r in ipairs(ui.rows) do
        if r._active and r:IsShown() then out[#out + 1] = tostring(r._gNum) .. ":" .. tostring(r._def and r._def.id) end
    end
    return table.concat(out, " ")
end
local function groups(ui)
    local seen, n = {}, 0
    for _, r in ipairs(ui.rows) do
        if r._active and r:IsShown() and not seen[r._gNum] then seen[r._gNum] = true; n = n + 1 end
    end
    return n
end
local function counts()
    return #WoW.blockedCalls, #WoW.combatWrites, #WoW.combatTouches
end

for _, h in ipairs({ S, B }) do h.ui:SetMinimized(false); h.ui:Update() end
local liveS, liveB = shown(S.ui), shown(B.ui)
check(liveS ~= "", L .. HOST .. " shows its party's rows")
check(liveB ~= "", L .. "Buffy shows its party's rows")

-- Buffy's preview is Buffy's alone.
B.ui:SetPreview(5); B.ui:Update()
eq(groups(B.ui), 5, L .. "Buffy's preview shows five groups")
eq(S.ui.previewGroups, nil, L .. HOST .. " is not in preview")
eq(shown(S.ui), liveS, L .. HOST .. " keeps its live rows during Buffy's preview")
B.ui:SetPreview(nil); B.ui:Update()
eq(shown(B.ui), liveB, L .. "Buffy's live rows return after its preview")

-- A minimized standalone leaves Buffy expanded.
S.ui:SetMinimized(true)
check(S.ui.main._minimized == true and S.ui:IsMinimized(), L .. HOST .. " minimizes")
check(not B.ui:IsMinimized() and not B.ui.main._minimized, L .. "Buffy stays expanded")
eq(shown(B.ui), liveB, L .. "and keeps its rows")

-- The standalone's window, driven through the candidate's methods (in
-- standalone-first, objects the old copy built): a preview over a minimized
-- window shows it whole (r41) and gives the minimized layout back after.
S.ui:SetPreview(5); S.ui:Update()
check(not S.ui:IsMinimized() and not S.ui.main._minimized, L .. HOST .. "'s preview lays out expanded")
eq(groups(S.ui), 5, L .. HOST .. "'s preview shows five groups")
check(not S.ui.main.minimizeBtn:IsShown() and not S.ui.main.closeBtn:IsShown(),
    L .. HOST .. "'s preview hides its window controls")
eq(shown(B.ui), liveB, L .. "Buffy keeps its rows during " .. HOST .. "'s preview")
S.ui:SetPreview(nil); S.ui:Update()
check(S.ui:IsMinimized() and S.ui.main._minimized == true, L .. HOST .. " is minimized again after its preview")
check(S.ui.main.minimizeBtn:IsShown() and S.ui.main.closeBtn:IsShown(), L .. HOST .. "'s controls come back")
S.ui:SetMinimized(false)
check(not S.ui.main._minimized, L .. HOST .. " restores")
eq(shown(S.ui), liveS, L .. HOST .. " shows its live rows again")

-- A minimize asked for in combat waits for the fight to end, and touches no
-- protected frame meanwhile.
local b0, w0, t0 = counts()
WoW.inCombat = true
WoW.dispatch("PLAYER_REGEN_DISABLED")
S.ui:SetMinimized(true)
check(not S.ui.main._minimized, L .. "in combat the applied layout does not change")
local b1, w1, t1 = counts()
eq(b1 - b0, 0, L .. "no protected call refused in combat")
eq(w1 - w0, 0, L .. "no secure attribute written in combat")
eq(t1 - t0, 0, L .. "no protected frame touched in combat")
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
WoW.flushTimers()
check(S.ui.main._minimized == true and S.ui:IsMinimized(), L .. "the minimize lands once combat ends")
check(not B.ui:IsMinimized() and not B.ui.main._minimized, L .. "Buffy is still expanded")
S.ui:SetMinimized(false)

-- Closing one window leaves the other open.
S.ui:Close(true)
check(not S.ui.main:IsShown(), L .. HOST .. "'s window closes")
check(B.ui.main:IsShown(), L .. "Buffy's stays open")
eq(shown(B.ui), liveB, L .. "with its rows")

vendorVisits()
finish()
