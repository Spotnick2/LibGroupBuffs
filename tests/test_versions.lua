------------------------------------------------------------
-- test_versions.lua - what happens when several addons embed the library.
--
-- Priestly, Wildly and Magely each carry their own copy. LibStub resolves
-- them to one table, but only the registration: a copy that loads after a
-- newer one has to leave it alone, and a newer copy that loads after an older
-- one has to upgrade it in place without throwing away its state. Checked in
-- all three orders, loading every runtime file the way the client does, with
-- table identity and kept state asserted rather than just the version number.
--
-- The older copies are real released source (tests/fixtures), never the
-- current source with a lower number: that would already contain whatever the
-- upgrade is supposed to add.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_versions.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")

local function ReadFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local MINOR_PATTERN = 'local MAJOR, MINOR = "LibGroupBuffs%-1%.0", (%d+)'

------------------------------------------------------------
-- One runtime file, one MINOR, one completion marker
--
-- Up to r25 the library was six files, each with its own guard and marker.
-- Since r26 it is one. The released multi-file copies below stay exactly as
-- they shipped, because they are what other addons still carry.
------------------------------------------------------------

-- The current copy: every file the XML loads except the bundled LibStub.
local CURRENT_FILES = {}
for _, file in ipairs(H.xmlScripts()) do
    if file ~= "LibStub/LibStub.lua" then
        CURRENT_FILES[#CURRENT_FILES + 1] = { name = file, src = ReadFile(file) }
    end
end
H.eq(#CURRENT_FILES, 1, "the XML loads one runtime file besides LibStub")
H.eq(CURRENT_FILES[1].name, "LibGroupBuffs.lua", "and it is LibGroupBuffs.lua")

local CURRENT_SRC = CURRENT_FILES[1].src:gsub("\r\n", "\n")
local CURRENT = tonumber(CURRENT_SRC:match(MINOR_PATTERN))
H.check(CURRENT ~= nil, "LibGroupBuffs.lua declares its MINOR")
local _, declared = CURRENT_SRC:gsub(MINOR_PATTERN, "")
H.eq(declared, 1, "exactly once: a second literal is a bump that can be forgotten")
H.eq(CURRENT_SRC:match("([^\n]+)%s*$"), "lib.ready = MINOR",
    "and the completion marker is its last line, so a copy that threw is not marked ready")

-- A copy is a list of { name, src }, loaded in order like the XML, with the
-- embedding addon's name as `...` the way the client passes it.
local function load(copy, label, host)
    for _, file in ipairs(copy) do
        local chunk = assert(loadstring(file.src, "=" .. file.name .. " (" .. label .. ")"))
        chunk(host or H.HOST, {})
    end
end

local function withMinor(copy, minor, extra)
    local out = {}
    for i, file in ipairs(copy) do
        local src = file.src:gsub(MINOR_PATTERN,
            'local MAJOR, MINOR = "LibGroupBuffs-1.0", ' .. minor)
        if extra and extra[file.name] then src = src .. "\n" .. extra[file.name] end
        out[i] = { name = file.name, src = src }
    end
    return out
end

local R2 = { { name = "Compat.lua", src = ReadFile("tests/fixtures/Compat-r2.lua") } }
local R3 = { { name = "Compat.lua", src = ReadFile("tests/fixtures/Compat-r3.lua") } }
H.eq(tonumber(R2[1].src:match(MINOR_PATTERN)), 2, "the r2 fixture is r2")
H.eq(tonumber(R3[1].src:match(MINOR_PATTERN)), 3, "the r3 fixture is r3")
local R4 = {
    { name = "Compat.lua", src = ReadFile("tests/fixtures/Compat-r4.lua") },
    { name = "Settings.lua", src = ReadFile("tests/fixtures/Settings-r4.lua") },
}
for _, file in ipairs(R4) do
    H.eq(tonumber(file.src:match(MINOR_PATTERN)), 4, "the r4 fixture's " .. file.name .. " is r4")
end
local R5 = {
    { name = "Compat.lua", src = ReadFile("tests/fixtures/Compat-r5.lua") },
    { name = "Settings.lua", src = ReadFile("tests/fixtures/Settings-r5.lua") },
    { name = "Engine.lua", src = ReadFile("tests/fixtures/Engine-r5.lua") },
}
for _, file in ipairs(R5) do
    H.eq(tonumber(file.src:match(MINOR_PATTERN)), 5, "the r5 fixture's " .. file.name .. " is r5")
end
local R6 = {}
for i, name in ipairs({ "Compat.lua", "Settings.lua", "Engine.lua", "UI.lua" }) do
    R6[i] = { name = name, src = ReadFile("tests/fixtures/" .. name:gsub("%.lua$", "") .. "-r6.lua") }
    H.eq(tonumber(R6[i].src:match(MINOR_PATTERN)), 6, "the r6 fixture's " .. name .. " is r6")
end
local function Fixtures(minor, files)
    local out = {}
    for i, name in ipairs(files or { "Compat.lua", "Settings.lua", "Engine.lua", "UI.lua" }) do
        out[i] = { name = name,
                   src = ReadFile("tests/fixtures/" .. name:gsub("%.lua$", "") .. "-r" .. minor .. ".lua") }
        H.eq(tonumber(out[i].src:match(MINOR_PATTERN)), minor,
            "the r" .. minor .. " fixture's " .. name .. " is r" .. minor)
    end
    return out
end
local R7, R8, R9, R10, R11, R12, R13 = Fixtures(7), Fixtures(8), Fixtures(9), Fixtures(10), Fixtures(11), Fixtures(12), Fixtures(13)
local R14, R15, R16 = Fixtures(14), Fixtures(15), Fixtures(16)
-- r17 added Glass.lua, so its fixture is five files rather than four.
local GLASS_FILES = { "Compat.lua", "Glass.lua", "Settings.lua", "Engine.lua", "UI.lua" }
local R17, R18 = Fixtures(17, GLASS_FILES), Fixtures(18, GLASS_FILES)
local R19, R20 = Fixtures(19, GLASS_FILES), Fixtures(20, GLASS_FILES)
local R21, R22 = Fixtures(21, GLASS_FILES), Fixtures(22, GLASS_FILES)
local R23 = Fixtures(23, GLASS_FILES)
-- r24 added Visibility.lua, so its fixture is six files rather than five.
local SIX_FILES = { "Compat.lua", "Glass.lua", "Settings.lua", "Engine.lua", "UI.lua",
                    "Visibility.lua" }
local R24 = Fixtures(24, SIX_FILES)
-- r25 is the last multi-file release: what Priestly, Magely and Wildly ship
-- until each moves to r26 in a release of its own.
local R25 = Fixtures(25, SIX_FILES)
-- r26 is the first single-file release: from there on, one fixture per tag,
-- tests/fixtures/LibGroupBuffs-rN.lua. Found by trying every MINOR from 26 up
-- to the current one, so freezing a release is adding its file and nothing
-- else. A MINOR that was never tagged leaves a gap (r30 is one), and the scan
-- steps over it: stopping at the first gap once hid r31 and later.
local SINGLE = {}
for n = 26, CURRENT do
    local f = io.open("tests/fixtures/LibGroupBuffs-r" .. n .. ".lua", "rb")
    if f then
        f:close()
        SINGLE[#SINGLE + 1] = { n, Fixtures(n, { "LibGroupBuffs.lua" }) }
    end
end
H.check(#SINGLE >= 1, "the single-file releases are frozen, from r26 on")
local R26 = SINGLE[1][2]
local NEWEST = SINGLE[#SINGLE]
H.check(CURRENT >= NEWEST[1], "the source is never older than the newest frozen release: r"
    .. NEWEST[1] .. " vs " .. CURRENT)

-- While the source still declares the newest released MINOR it must BE that
-- release: a behaviour change merged without raising MINOR would ship as a
-- second, different rN, and an addon carrying the first would never be
-- upgraded to it.
if CURRENT == NEWEST[1] then
    H.eq((NEWEST[2][1].src:gsub("\r\n", "\n")), CURRENT_SRC,
        "the source is still exactly the released r" .. NEWEST[1]
        .. " - raise MINOR for any change to it")
end
H.check(CURRENT > 10, "the current MINOR is newer than every fixture")

-- A session starting: nothing registered but LibGlass-1.0, which every
-- consumer's TOC loads before this library. `noGlass` leaves it out.
local function freshLibStub(noGlass)
    LibStub = nil
    load({ { name = "LibStub.lua", src = ReadFile("LibStub/LibStub.lua") } }, "bundled")
    if not noGlass then H.loadLibGlass() end
end

local function activeMinor()
    local _, minor = LibStub:GetLibrary("LibGroupBuffs-1.0")
    return minor
end

------------------------------------------------------------
-- The same version twice: the second load must change nothing.
------------------------------------------------------------

freshLibStub()
load(CURRENT_FILES, "first")
local lib = LibStub("LibGroupBuffs-1.0")
local api, itemInfo = lib.API, lib.API.ItemInfo
local settings, new, set = lib.Settings, lib.Settings.New, lib.SettingsMethods.Set
local engine, engineNew, buffRem = lib.Engine, lib.Engine.New, lib.EngineMethods.BuffRem
local uiLib, uiNew, uiUpdate = lib.UI, lib.UI.New, lib.UIMethods.Update
api.eventFailures.PROBE = "recorded before the second load"

load(CURRENT_FILES, "again")
H.check(LibStub("LibGroupBuffs-1.0") == lib, "equal-after-equal keeps the library table")
H.check(lib.API == api, "and the API table")
H.check(lib.API.ItemInfo == itemInfo, "and its functions")
H.check(lib.Settings == settings and lib.Settings.New == new, "and Settings")
H.check(lib.SettingsMethods.Set == set, "and the settings methods")
H.check(lib.Engine == engine and lib.Engine.New == engineNew, "and Engine")
H.check(lib.EngineMethods.BuffRem == buffRem, "and the engine methods")
H.check(lib.UI == uiLib and lib.UI.New == uiNew and lib.UIMethods.Update == uiUpdate,
    "and UI with its methods")
H.eq(lib.API.eventFailures.PROBE, "recorded before the second load", "and its recorded state")

-- Every runtime file marks itself complete with the active MINOR, which is
-- what a consumer checks: a marker that merely exists can be an older copy's.
H.eq(lib.ready, CURRENT, "lib.ready is the active MINOR")
H.eq(lib.fileMinors.LibGroupBuffs, CURRENT, "and so is the record lib.Status reads")
-- Hosts released before lib.Status read the per-file markers themselves.
for _, marker in ipairs({ "compatMinor", "glassMinor", "settingsMinor", "engineMinor",
                          "uiMinor", "visibilityMinor" }) do
    H.eq(lib[marker], CURRENT, marker .. " is still written, for hosts that predate Status")
end


------------------------------------------------------------
-- An older copy after a newer one: it must return before touching anything.
-- r3 has no Settings.lua at all.
------------------------------------------------------------

local reported = lib.API.RegisterEventsReported
load(R3, "r3")
H.check(lib.API == api, "r3-after-newer keeps the API table")
H.check(lib.API.RegisterEventsReported == reported, "and its functions")
H.check(lib.Settings == settings and lib.Settings.New == new, "and leaves Settings in place")
H.eq(lib.API.eventFailures.PROBE, "recorded before the second load", "and its state")
H.eq(activeMinor(), CURRENT, "the newer MINOR stays registered")

load(R4, "r4")
H.check(lib.Settings.New == new and lib.SettingsMethods.Set == set,
    "r4-after-newer leaves Settings alone, though r4 has a Settings.lua of its own")
H.check(lib.Engine.New == engineNew, "and Engine, which r4 lacks")

load(R5, "r5")
H.check(lib.Engine.New == engineNew and lib.EngineMethods.BuffRem == buffRem,
    "r5-after-newer leaves Engine alone, though r5 has an Engine.lua of its own")
H.check(lib.UI.New == uiNew, "and UI, which r5 lacks")

-- Every released copy, oldest to newest: each must return before touching
-- anything. A fixture that is never loaded proves nothing.
local OLDER = { { 6, R6 }, { 7, R7 }, { 8, R8 }, { 9, R9 }, { 10, R10 }, { 11, R11 }, { 12, R12 }, { 13, R13 }, { 14, R14 }, { 15, R15 }, { 16, R16 }, { 17, R17 }, { 18, R18 }, { 19, R19 }, { 20, R20 }, { 21, R21 }, { 22, R22 }, { 23, R23 }, { 24, R24 }, { 25, R25 } }
-- A single-file release is older only once MINOR has moved past it; until
-- then it is this copy.
for _, release in ipairs(SINGLE) do
    if CURRENT > release[1] then OLDER[#OLDER + 1] = release end
end
for _, older in ipairs(OLDER) do
    load(older[2], "r" .. older[1])
    H.check(lib.UI.New == uiNew and lib.UIMethods.Update == uiUpdate,
        "r" .. older[1] .. "-after-newer leaves UI alone, though it has a UI.lua of its own")
    H.eq(activeMinor(), CURRENT, "and the newer MINOR stays registered")
end
H.eq(activeMinor(), CURRENT, "and the newer MINOR stays registered")

load(R2, "r2")
H.check(lib.API.RegisterEventsReported == reported, "r2 after it changes nothing either")
H.eq(activeMinor(), CURRENT, "and the newer MINOR still stands")

------------------------------------------------------------
-- A newer copy after r3: upgrade in place, keep the state, add Settings.
------------------------------------------------------------

freshLibStub()
load(R3, "r3")
lib = LibStub("LibGroupBuffs-1.0")
api = lib.API
H.eq(lib.Settings, nil, "r3 has no Settings")
local failures = api.eventFailures
failures.PROBE = "recorded by r3"
api.eventFailuresByOwner.Priestly = { PROBE = "recorded for Priestly by r3" }

load(CURRENT_FILES, "current")
H.check(LibStub("LibGroupBuffs-1.0") == lib, "newer-after-r3 upgrades the same library table")
H.check(lib.API == api, "and the same API table, so references taken earlier stay valid")
H.check(type(lib.Settings) == "table" and type(lib.Settings.New) == "function",
    "gaining Settings, which r3 lacked")
H.eq(lib.ready, CURRENT, "installed by the claiming copy")
H.check(lib.API.eventFailures == failures, "keeping r3's failure table")
H.eq(lib.API.eventFailures.PROBE, "recorded by r3", "and what r3 recorded in it")
H.eq((lib.API.eventFailuresByOwner.Priestly or {}).PROBE, "recorded for Priestly by r3",
    "including what it recorded per consumer")
H.eq(activeMinor(), CURRENT, "and the newer MINOR is registered")

------------------------------------------------------------
-- A newer copy after r4: Settings upgrades, Engine arrives.
------------------------------------------------------------

freshLibStub()
load(R4, "r4")
lib = LibStub("LibGroupBuffs-1.0")
H.eq(lib.Engine, nil, "r4 has no Engine")
local r4Store = {}
local r4Settings = lib.Settings.New({
    owner = "Priestly", report = function() end,
    measuredOnBuild = "1", svBrokenOnBuild = "1",
    scopes = { { label = "per-character", get = function() return r4Store end } },
})
local r4Meta = getmetatable(r4Settings)

load(CURRENT_FILES, "current")
H.eq(lib.ready, CURRENT, "newer-after-r4 installs the newer copy")
H.check(getmetatable(r4Settings) == r4Meta, "an object r4 created keeps its metatable")
r4Settings:Set("lockFrame", true)
H.eq(r4Store.lockFrame, true, "and still works")
H.check(type(lib.Engine.New) == "function", "Engine arrives")
H.eq(lib.ready, CURRENT, "installed by the claiming copy")

------------------------------------------------------------
-- A newer copy after r2: the upgrade Priestly v2.0.x players will meet.
------------------------------------------------------------

freshLibStub()
load(R2, "r2")
lib = LibStub("LibGroupBuffs-1.0")
api = lib.API
H.eq(api.RegisterEventsReported, nil, "r2 has no RegisterEventsReported")
H.eq(api.eventFailuresByOwner, nil, "or per-consumer failures")
failures = api.eventFailures
failures.PROBE = "recorded by r2"

load(CURRENT_FILES, "current")
H.check(lib.API == api, "newer-after-r2 upgrades the same API table")
H.check(type(lib.API.RegisterEventsReported) == "function", "gaining what r2 lacked")
H.check(type(lib.API.eventFailuresByOwner) == "table", "including per-consumer failures")
H.check(type(lib.Settings.New) == "function", "and Settings")
H.check(lib.API.eventFailures == failures, "keeping r2's failure table, not replacing it")
H.eq(lib.API.eventFailures.PROBE, "recorded by r2", "or what r2 recorded in it")

------------------------------------------------------------
-- A newer copy after r13: the load check changes behaviour, not just shape.
--
-- r13 trusted a returning marker on every build but svBrokenOnBuild, so a
-- relog to character select on any other build announced a fix. A copy that
-- kept MINOR 13 would return early here and leave that running; the object
-- r13 made must run the new rule once the newer copy loads.
------------------------------------------------------------

freshLibStub()
load(R13, "r13")
lib = LibStub("LibGroupBuffs-1.0")
local r13Said = {}
local r13Store = {}
local r13Settings = lib.Settings.New({
    owner = "Priestly", report = function(text) r13Said[#r13Said + 1] = text end,
    measuredOnBuild = WoW.build, svBrokenOnBuild = "1",
    scopes = { { label = "per-character", get = function() return r13Store end } },
})
r13Store.svLoadCheck = { stamp = "then", build = WoW.build }
r13Settings:CheckLoad(true)
H.eq(#r13Said, 1, "r13 announces a marker back on the same build - the relog false positive")

load(CURRENT_FILES, "current")
H.eq(activeMinor(), CURRENT, "newer-after-r13 claims the library")
H.eq(lib.ready, CURRENT, "and installs itself")
r13Said = {}
r13Store.svLoadCheck = { stamp = "then", build = WoW.build }
r13Settings:CheckLoad(true)
H.eq(#r13Said, 0, "and the object r13 made stops announcing a same-build marker")
r13Store.svLoadCheck = { stamp = "then", build = "1" }
r13Settings:CheckLoad(true)
H.eq(#r13Said, 1, "while a marker from another build is still the fix")

------------------------------------------------------------
-- The real r12 announces the fix, then a newer copy takes over (issue #31).
--
-- r12 latched "already told" as `announced = true`; r14 read only `loads` and
-- told every such player again at the next patch. Run the released r12 code
-- to write that marker, then the current copy across a patch.
------------------------------------------------------------

freshLibStub()
load(R12, "r12")
lib = LibStub("LibGroupBuffs-1.0")
local r12Said = {}
local r12Store = {}
local r12Settings = lib.Settings.New({
    owner = "Priestly", report = function(text) r12Said[#r12Said + 1] = text end,
    measuredOnBuild = WoW.build, svBrokenOnBuild = "1",
    scopes = { { label = "per-character", get = function() return r12Store end } },
})
r12Store.svLoadCheck = { stamp = "then", build = "1" }
r12Settings:CheckLoad(true)
H.eq(#r12Said, 1, "the real r12 announces the fix")
H.eq(r12Store.svLoadCheck.announced, true, "and latches it its own way, as announced")

load(CURRENT_FILES, "current")
H.eq(activeMinor(), CURRENT, "newer-after-r12 claims the library")
r12Said = {}
r12Settings:CheckLoad(true)
H.eq(#r12Said, 0, "the current copy stays silent on the same build")
local savedBuild = WoW.build
WoW.build = "70900"
r12Settings:CheckLoad(true)
H.eq(#r12Said, 0, "and across the next patch: the player r12 told is not told again")
H.eq(r12Store.svLoadCheck.loads, true, "the latch now reads as loads")
WoW.build = savedBuild

------------------------------------------------------------
-- r39's build watch, then the current copy (#101).
--
-- r39 warned at a real login on a build other than the host's
-- measuredOnBuild, and left its CheckBuild in the shared methods table. The
-- current copy keeps no measuredOnBuild, so it must overwrite that method:
-- the old one would throw on an object the current copy made, when a host
-- (Wildly) calls it itself.
------------------------------------------------------------

local R39
for _, entry in ipairs(SINGLE) do if entry[1] == 39 then R39 = entry[2] end end
H.check(R39, "the r39 fixture is frozen")
if R39 then
    freshLibStub()
    load(R39, "r39")
    lib = LibStub("LibGroupBuffs-1.0")
    local kinds = {}
    local function report(_, kind) kinds[#kinds + 1] = kind end
    local r39Store = {}
    local r39Settings = lib.Settings.New({
        owner = "Wildly", report = report, measuredOnBuild = "1",
        scopes = { { label = "per-character", get = function() return r39Store end } },
    })
    r39Settings:HandleEnteringWorld(true, false)
    H.eq(kinds[#kinds], "newBuild", "r39 names the build at a real login")

    load(CURRENT_FILES, "current")
    H.eq(activeMinor(), CURRENT, "newer-after-r39 claims the library")
    kinds = {}
    r39Settings:HandleEnteringWorld(true, false)
    r39Settings:CheckBuild()
    H.eq(#kinds, 0, "and the object r39 made no longer names the build, at login or called directly")

    local made = lib.Settings.New({
        owner = "Wildly", report = report,
        scopes = { { label = "per-character", get = function() return {} end } },
    })
    local ok, err = pcall(made.CheckBuild, made)
    H.check(ok, "a host calling CheckBuild on an object the current copy made does not throw: "
        .. tostring(err))
    H.eq(#kinds, 0, "and it says nothing")
end

------------------------------------------------------------
-- A settings object made by one copy runs the next copy's methods.
--
-- Priestly creates its object at load; Wildly may embed a newer library that
-- loads afterwards. The object holds the shared metatable, and the newer copy
-- assigns into the shared methods table, so the upgrade reaches it.
------------------------------------------------------------

freshLibStub()
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")
local store = {}
local made = lib.Settings.New({
    owner = "Priestly", report = function() end,
    measuredOnBuild = "1", svBrokenOnBuild = "1",
    scopes = { { label = "per-character", get = function() return store end } },
})
made:Set("lockFrame", true)
local meta = getmetatable(made)

local NEXT = withMinor(CURRENT_FILES, CURRENT + 1, {
    ["LibGroupBuffs.lua"] = "LibStub('LibGroupBuffs-1.0').SettingsMethods.Probe = function() return 'next' end",
})
load(NEXT, "next")
H.eq(activeMinor(), CURRENT + 1, "the next copy claims the library")
H.eq(lib.ready, CURRENT + 1, "and installs itself")
H.check(getmetatable(made) == meta, "the object keeps its metatable")
H.eq(made.Probe and made:Probe(), "next", "and runs the newer copy's methods")
H.eq(store.lockFrame, true, "without losing what it wrote")

-- The same for an engine: its cache, host callbacks and defs survive.
freshLibStub()
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")
local defs = { { id = "fort", snglID = 1243, sngl = "Power Word: Fortitude", duration = 3600 } }
local visible = function() return true end
local eng = lib.Engine.New({ defs = defs, bucketSize = 8, isVisible = visible })
eng.cache["GUID-x"] = { fort = { exp = 0, dur = 0, stamp = 1 } }
local engMeta, cache, states = getmetatable(eng), eng.cache, lib.Engine.STATES

load(withMinor(CURRENT_FILES, CURRENT + 1, {
    ["LibGroupBuffs.lua"] = "LibStub('LibGroupBuffs-1.0').EngineMethods.Probe = function() return 'next' end",
}), "next")
H.eq(lib.ready, CURRENT + 1, "the next copy installs itself")
H.check(getmetatable(eng) == engMeta, "an existing engine keeps its metatable")
H.eq(eng.Probe and eng:Probe(), "next", "and runs the newer copy's methods")
H.check(eng.cache == cache and eng.cache["GUID-x"] ~= nil, "with its aura cache intact")
H.check(eng.defs == defs and eng.isVisible == visible, "and its defs and host callbacks")
H.check(lib.Engine.STATES == states, "and the STATES table a consumer may hold")
H.eq(states.UNKNOWN, "UNKNOWN", "still filled in")

------------------------------------------------------------
-- A newer copy after r5: UI arrives
------------------------------------------------------------

freshLibStub()
load(R5, "r5")
lib = LibStub("LibGroupBuffs-1.0")
H.eq(lib.UI, nil, "r5 has no UI")
local r5Engine = lib.Engine.New({ defs = { { id = "x", snglID = 1243 } }, bucketSize = 8 })
load(CURRENT_FILES, "current")
H.eq(lib.ready, CURRENT, "newer-after-r5 installs UI")
H.check(pcall(lib.UI.New, { engine = r5Engine, owner = "Priestly" }),
    "and it accepts an engine the r5 copy created")

------------------------------------------------------------
-- A window built by one copy runs the next copy's code - including the
-- handlers it installed on its frames and a timer it queued before the
-- upgrade. Handlers are installed once, so a closure over an implementation
-- function would keep running the old copy forever.
------------------------------------------------------------

freshLibStub()
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
WoW.SetUnit("party1", { name = "A One", guid = "P1" })
WoW.groupMembers = 2
local e = lib.Engine.New({ defs = { { id = "fort", snglID = 1243, sngl = "Power Word: Fortitude" } },
    bucketSize = 8 })
e:RefreshSpells()
local w = lib.UI.New({ engine = e, owner = "Priestly" })
w:Update()
local row, mainFrame = w.rows[1], w.main
local appearance, border, icons = lib.UI.DEFAULT_APPEARANCE, lib.UI.DEFAULT_APPEARANCE.border, lib.UI.CLASS_ICONS
w:Open(0.5)                                  -- queued before the upgrade

load(withMinor(CURRENT_FILES, CURRENT + 1, {
    ["LibGroupBuffs.lua"] = [[
local m = LibStub('LibGroupBuffs-1.0').UIMethods
m.RowPreClick = function(self, r) r._probe = 'next' end
local oldUpdate = m.Update
m.Update = function(self) self._probeUpdate = 'next' return oldUpdate(self) end
]],
}), "next")
H.eq(lib.ready, CURRENT + 1, "the next copy installs itself and marks the new MINOR complete")
H.check(lib.UI.DEFAULT_APPEARANCE == appearance and lib.UI.DEFAULT_APPEARANCE.border == border,
    "the public appearance table, and its colours, are the same tables after the upgrade")
H.check(lib.UI.CLASS_ICONS == icons, "and so is the class icon map")
H.eq(icons.WARRIOR, "Interface\\Icons\\ClassIcon_Warrior", "still filled in")
H.check(w.main == mainFrame and w.rows[1] == row, "the window keeps its frames")
row._scripts.PreClick(row, "LeftButton")
H.eq(row._probe, "next", "a click handler installed by the old copy runs the new code")
WoW.flushTimers(1)
H.eq(w._probeUpdate, "next", "and so does a show the old copy queued")

------------------------------------------------------------
-- An r6 window upgraded mid-fight: its deferred hide must survive
--
-- r6 parked frames - or tried to; the client refused - and left
-- `_combatHidden` behind. If another addon loads this copy before the fight
-- ends, that flag is the only record that the player closed the window.
------------------------------------------------------------

freshLibStub()
load(R6, "r6")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local r6Host = H.PriestUI()
local r6UI = r6Host.ui
r6Host.config.visible.shadow = false
r6Host.engine:RefreshSpells()
r6UI:Update()
H.check(r6UI.main:IsShown(), "r6 built and opened the window")

WoW.inCombat = true
r6UI:Close(true)
H.check(r6UI.main:IsShown() and not r6UI:IsVisible(),
    "r6's close in combat leaves the frame up and the window logically closed")
H.eq(r6UI.main._combatHidden, true, "with only r6's flag to say so")
H.eq(r6UI.closePending, nil, "and none of the newer copy's state")

load(CURRENT_FILES, "current")             -- another addon's newer copy
WoW.inCombat = false
r6UI:OnCombatEnd()
H.check(not r6UI.main:IsShown(), "the newer copy honours the close r6 recorded")
H.eq(r6UI.main._combatHidden, nil, "and clears the old flag")
WoW.flushTimers(1)
H.check(not r6UI:IsVisible(), "without reopening the window")

-- The same for a popover r6 left up when the mouse moved away in combat.
freshLibStub()
load(R6, "r6")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local r6b = H.PriestUI()
r6b.config.visible.shadow = false
r6b.engine:RefreshSpells()
r6b.ui:Update()
H.runScript(H.ActiveRows(r6b.ui)[1], "OnEnter")
H.check(r6b.ui.pop:IsShown(), "r6 opened the popover")
WoW.inCombat = true
H.runScript(r6b.ui.pop, "OnUpdate", 1.0)
H.eq(r6b.ui.pop._combatHidden, true, "r6 recorded the hide it could not do")
load(CURRENT_FILES, "current")
WoW.inCombat = false
r6b.ui:OnCombatEnd()
H.check(not r6b.ui.pop:IsShown(), "the newer copy hides it when the fight ends")
H.check(r6b.ui.main:IsShown(), "and leaves the window itself alone")
WoW.flushTimers(1)

------------------------------------------------------------
-- An r10 window's popover divider is one this copy does not hold
--
-- r11 made the divider's colour an appearance key and keeps the texture on
-- the popover. r10 drew the same line but kept it in a local, so a window it
-- built reaches the newer copy with a divider nothing points at. Colouring it
-- must neither crash, nor be quietly dropped, nor draw a second line over the
-- first: two half-opaque lines in one place blend the asked colour with the
-- old one. r10's own line is adopted.
------------------------------------------------------------

-- Every texture anchored where the divider goes, at ANY header height this
-- library has shipped: r19 made the header 30px, so a line r10 drew under a
-- 24px one has to be found where r10 put it AND where it ends up.
-- What a frame has drawn: its regions and its masks, which the kit keeps
-- in their own list (WowTestKit #82). A count of regions alone would miss a
-- mask added where nothing should be.
local function drawn(frame)
    return select("#", frame:GetRegions()) + #(frame._maskTextures or {})
end

local DIV_YS = { -26, -32 }
local function dividers(pop)
    local found = {}
    for _, r in ipairs({ pop:GetRegions() }) do
        local point, rel, _, x, y = r:GetPoint()
        if r:GetObjectType() == "Texture" and point == "TOPLEFT" and rel == pop and x == 5 then
            for _, known in ipairs(DIV_YS) do
                if y == known then found[#found + 1] = r end
            end
        end
    end
    return found
end

freshLibStub()
load(R10, "r10")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local r10Host = H.PriestUI()
r10Host.config.visible.shadow = false
r10Host.engine:RefreshSpells()
r10Host.ui:Update()
H.check(r10Host.ui.main:IsShown(), "r10 built and opened the window")
H.eq(r10Host.ui.pop._hdiv, nil, "with a divider this copy holds no reference to")
local r10Lines = dividers(r10Host.ui.pop)
H.eq(#r10Lines, 1, "r10 drew exactly one divider")
local r10Line = r10Lines[1]
local regionsBefore = drawn(r10Host.ui.pop)

load(CURRENT_FILES, "current")
H.eq(activeMinor(), CURRENT, "the current copy took over")
r10Host.look = { popDivider = { 0.95, 0.47, 0.06, 0.55 } }

-- In combat: adopting and colouring an existing line touches no protected call.
WoW.inCombat = true
local blockedBefore = #WoW.blockedCalls
H.check(pcall(r10Host.ui.ApplyAppearance, r10Host.ui), "colouring an r10 window in combat does not throw")
H.eq(r10Host.ui.pop._hdiv, r10Line, "the newer copy adopts r10's own divider")
H.eq(drawn(r10Host.ui.pop), regionsBefore, "and adds no region to the protected popover")
H.eq(#WoW.blockedCalls, blockedBefore, "with no call the client would refuse")
H.eq(r10Line._colorTexture and r10Line._colorTexture[1], 0.95,
    "and r10's line takes the colour the addon asked for, not silently the old one")

WoW.inCombat = false
H.check(pcall(r10Host.ui.Update, r10Host.ui), "the first rebuild after the fight runs on the r10 window")
H.eq(#dividers(r10Host.ui.pop), 1, "and there is still exactly one divider - no second line blending over it")
H.eq(r10Host.ui.pop._hdiv, r10Line, "the same one")
-- And it was MOVED, not just kept: r10 put it under a 24px header, and this
-- copy's header is 30. A line left where it was sits across the rows.
local _, _, _, _, dy = r10Line:GetPoint()
H.eq(dy, -32, "and the adopted line moved under THIS copy's header")

------------------------------------------------------------
-- An r18 window takes this copy's LAYOUT, not just its colours
--
-- Frames are built once: Init returns early when self.main exists. So a
-- window r18 built reaches r19's code with 15px rows, a bare unmasked icon,
-- the old font and Blizzard's close button - and every position r19 computes
-- is measured against metrics the frames do not have. Panel and Fill already
-- adopt around this; the geometry did not, until Codex found it on #37.
------------------------------------------------------------

freshLibStub()
load(R18, "r18")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local oldHost = H.PriestUI()
oldHost.config.visible.shadow = false
-- With a reagent, so the footer's buttons exist BEFORE the upgrade: they are
-- built lazily, one per item, so a window with no footer would leave that
-- part of the pass untested while looking covered.
oldHost.footer = { { itemID = 17029, usedBy = "the group Prayers" } }
oldHost.engine:RefreshSpells()
oldHost.ui:Update()
H.check(oldHost.ui.main:IsShown(), "r18 built and opened the window")

local oldBtn = oldHost.ui.footerBtns[1]
H.check(type(oldBtn) == "table", "with a reagent button r18 built")
local oldBtnH = oldBtn:GetHeight()
H.check(oldBtnH < 20, "at r18's footer height: " .. tostring(oldBtnH))
H.check(type(oldBtn.iconEdge) ~= "table", "whose icon is a bare texture")

local oldPopIcon = oldHost.ui.pop.hdrIcon
H.check(type(oldHost.ui.pop.hdrEdge) ~= "table",
    "and a popover header icon that is one too")

local oldPop = oldHost.ui.popRows[1]
local oldPopH = oldPop:GetHeight()
H.check(oldPopH < 26, "whose popover rows are r18's height: " .. tostring(oldPopH))

local oldRow = oldHost.ui.rows[1]
local oldRowH = oldRow:GetHeight()
local oldIcon = oldRow.icon
H.check(oldRowH < 20, "whose rows are r18's height: " .. tostring(oldRowH))
H.check(type(oldRow.iconEdge) ~= "table", "and whose icons are bare textures")

-- Shown explicitly: a region in the stub starts hidden, so "the old icon is
-- not shown" would hold whether or not anything hid it.
oldIcon:Show()
H.check(oldIcon:IsShown(), "r18's icon is on screen before the upgrade")

load(CURRENT_FILES, "current")
H.eq(activeMinor(), CURRENT, "the current copy took over")
H.check(pcall(oldHost.ui.Update, oldHost.ui), "and rebuilds the window r18 made")

H.check(oldRow:GetHeight() > oldRowH,
    "the existing row is resized to this copy's height: " .. tostring(oldRow:GetHeight()))
H.check(type(oldRow.iconEdge) == "table", "its icon becomes a tile")
H.check(oldRow.icon ~= oldIcon, "drawn by a new texture, since one cannot be destroyed")
H.check(not oldIcon:IsShown(), "with r18's own icon hidden rather than left underneath")
H.eq(oldIcon:GetTexture(), nil,
    "and emptied, since a texture cannot be destroyed on this client")
H.check(oldRow.timer:GetFont() == "Fonts" .. string.char(92) .. "ARIALN.TTF",
    "and its text restyled, not left on r18's font")
H.check(type(oldHost.ui.main.closeBtn.label) == "table",
    "Blizzard's close button is replaced by ours")
H.check(type(oldHost.ui.main.specEdge) == "table", "and the header icon gets its tile")
-- The popover is built by the same Init and skipped by the same early return.
H.check(oldPop:GetHeight() > oldPopH,
    "the popover rows are resized too: " .. tostring(oldPop:GetHeight()))
H.check(type(oldPop.classEdge) == "table", "and their class icons get tiles")
H.check(oldPop.nameTxt:GetFont() == "Fonts" .. string.char(92) .. "ARIALN.TTF",
    "with their names restyled")
H.check(oldHost.ui.headers[1]:GetFont() == "Fonts" .. string.char(92) .. "ARIALN.TTF",
    "and the group separators are restyled as well")
H.eq(oldHost.ui.headers[1]:GetJustifyH(), "CENTER",
    "and centred, which is what r19 changed them to")

-- The popover's own header and the footer's buttons: built by the same Init,
-- skipped by the same early return, and missed by the first version of this
-- pass. An adopted window reached _layout == 2 with both still on r18.
H.eq(oldHost.ui.main.dragHandle:GetHeight(), oldHost.ui.main.hdrBg:GetHeight(),
    "the drag strip still covers the whole header, which is taller now")
H.check(type(oldHost.ui.pop.hdrEdge) == "table",
    "the popover's header icon gets its tile")
H.check(oldHost.ui.pop.hdrIcon ~= oldPopIcon, "drawn by a new texture")
H.check(oldHost.ui.pop.hdrTxt:GetFont() == "Fonts" .. string.char(92) .. "ARIALN.TTF",
    "and its title is restyled")
H.check(oldBtn:GetHeight() > oldBtnH,
    "the reagent button is resized: " .. tostring(oldBtn:GetHeight()))
H.check(type(oldBtn.iconEdge) == "table", "its icon gets a tile")
H.check(oldBtn.countTxt:GetFont() == "Fonts" .. string.char(92) .. "ARIALN.TTF",
    "and its count is restyled")

-- Once, not on every rebuild: this walks every row and popover row.
local builtBefore = drawn(oldRow)
oldHost.ui:Update()
H.eq(drawn(oldRow), builtBefore,
    "a second rebuild adopts nothing further - the pass runs once")

-- In combat it must not touch a thing: rows are secure buttons and resizing
-- one is a protected call.
freshLibStub()
load(R18, "r18 again")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local combatHost = H.PriestUI()
combatHost.config.visible.shadow = false
combatHost.engine:RefreshSpells()
combatHost.ui:Update()
load(CURRENT_FILES, "current again")
WoW.inCombat = true
local blocked = #WoW.blockedCalls
H.check(pcall(combatHost.ui.Update, combatHost.ui), "a rebuild in combat on an r18 window does not throw")
H.eq(#WoW.blockedCalls, blocked, "and makes no call the client would refuse")
-- Called DIRECTLY, because Update returns on lockdown long before it would
-- reach the pass: going through Update here asserts nothing about the guard,
-- and a version of this test that did passed with the guard deleted.
H.eq(combatHost.ui:AdoptLayout(), false, "the pass itself refuses under lockdown")
H.eq(#WoW.blockedCalls, blocked, "having touched no protected call on the way out")
H.check(combatHost.ui.main._layout == nil, "so the layout is not adopted")
WoW.inCombat = false
H.check(pcall(combatHost.ui.Update, combatHost.ui), "the first rebuild after the fight runs")
H.check(combatHost.ui.main._layout ~= nil, "and adopts it then")

------------------------------------------------------------
-- lib.Status: is this copy usable?
--
-- Every host carried this check by hand - the marker names, a type() test per
-- entry point - and got it wrong the same way twice. The library answers it
-- now, from its own list of files, so a fifth file added here does not need
-- every consumer edited in lockstep.
------------------------------------------------------------

freshLibStub()
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")

H.eq(lib.Status(CURRENT), "ok", "a complete copy at the host's floor is ok")
H.eq(lib.Status(CURRENT - 1), "ok", "and one newer than the floor")
H.eq(select(2, lib.Status(CURRENT)), CURRENT, "with the active MINOR for the host's message")
H.eq(lib.Status(CURRENT + 1), "too-old", "older than the host needs is too-old, not broken")
H.eq(lib.Status(), "ok", "no floor given: only completeness is judged")

-- The list is the copy's own, and covers every file the XML loads.
local expected = {}
for _, name in ipairs(lib.FILES) do expected[name] = true end
for _, file in ipairs(H.xmlScripts()) do
    if file ~= "LibStub/LibStub.lua" then
        local name = file:gsub("%.lua$", "")
        H.check(expected[name], name .. " is in lib.FILES, so Status accounts for it")
    end
end
H.eq(#lib.FILES, #H.xmlScripts() - 1, "and lib.FILES names no file the XML does not load")

-- A file that threw before its last line leaves no record.
for _, name in ipairs(lib.FILES) do
    local kept = lib.fileMinors[name]
    lib.fileMinors[name] = nil
    H.eq(lib.Status(CURRENT), "incomplete", name .. " missing its record is incomplete")
    -- An older copy's record under a newer MINOR is the same thing: half a
    -- table, with that file's functions still the old copy's.
    lib.fileMinors[name] = CURRENT - 1
    H.eq(lib.Status(CURRENT), "incomplete", name .. " recorded by an older copy is incomplete")
    lib.fileMinors[name] = kept
end
H.eq(lib.Status(CURRENT), "ok", "and putting them back makes it ok again")

-- Incomplete beats too-old: a half-loaded ancient copy is broken, not merely
-- behind, and the host should say so.
do
    local kept = lib.fileMinors.LibGroupBuffs
    lib.fileMinors.LibGroupBuffs = nil
    H.eq(lib.Status(CURRENT + 5), "incomplete", "a broken copy reports broken, not too-old")
    lib.fileMinors.LibGroupBuffs = kept
end

-- A copy that throws partway never reaches its last line. Whatever Status a
-- host then finds - the thrower's own, if it got that far, or the previous
-- copy's - must answer "incomplete", never "ok".
local function Throwing(before)
    local src = CURRENT_SRC:gsub(MINOR_PATTERN, 'local MAJOR, MINOR = "LibGroupBuffs-1.0", '
        .. (CURRENT + 1), 1)
    local at = src:find(before, 1, true)
    H.check(at ~= nil, "the section marker '" .. before .. "' exists")
    return { { name = "LibGroupBuffs.lua",
               src = src:sub(1, at - 1) .. 'error("thrown mid-load")\n' .. src:sub(at) } }
end
for _, case in ipairs({
    { before = "do -- UI ",         label = "before UI, so before its Status" },
    { before = "do -- Visibility ", label = "after UI, so with its own Status" },
}) do
    freshLibStub()
    load(R25, "r25")
    local ok = pcall(load, Throwing(case.before), "throws " .. case.label)
    H.check(not ok, "the throwing copy really threw (" .. case.label .. ")")
    local half = LibStub("LibGroupBuffs-1.0")
    H.eq(activeMinor(), CURRENT + 1, "NewLibrary already counted the thrower's MINOR")
    H.eq(half.Status(25), "incomplete", "an r25 host is told incomplete (" .. case.label .. ")")
    H.check(half.ready ~= CURRENT + 1, "and the thrower is not marked ready")
end
do
    freshLibStub()
    pcall(load, Throwing("do -- UI "), "fresh throw")
    local half = LibStub("LibGroupBuffs-1.0")
    H.eq(half.Status, nil, "a fresh copy that threw before UI has no Status: absence means incomplete")
end

-- An upgrade keeps the same tables, like everything else public here.
freshLibStub()
load(R11, "r11")
lib = LibStub("LibGroupBuffs-1.0")
H.eq(lib.Status, nil, "r11 predates Status")
load(CURRENT_FILES, "current")
H.eq(lib.Status(CURRENT), "ok", "and a newer copy installs it over the upgraded library")
local records = lib.fileMinors
load(withMinor(CURRENT_FILES, CURRENT + 1, {}), "next")
H.check(lib.fileMinors == records, "the record table survives the next upgrade")
H.eq(lib.Status(CURRENT), "ok", "and every file re-recorded itself")

------------------------------------------------------------
-- The XML the client loads is the list the tests load.
------------------------------------------------------------

local scripts = H.xmlScripts()
H.eq(scripts[1], "LibStub/LibStub.lua", "LibStub loads first")
H.eq(scripts[2], "LibGroupBuffs.lua", "then the library, in one file")
H.eq(#scripts, 2, "and nothing else")
-- Inside it, the sections keep the order the files had.
local position = {}
for _, name in ipairs({ "Compat", "Glass", "Settings", "Engine", "UI", "Visibility" }) do
    position[name] = CURRENT_SRC:find("\ndo %-%- " .. name .. " ") or 0
    H.check(position[name] > 0, "the " .. name .. " section exists")
end
H.check(position.Engine > position.Compat, "Engine after the API it calls")
H.check(position.UI > position.Engine, "UI after the engine it draws")
H.check(position.Visibility > position.UI, "and Visibility last, after the window whose opening it decides")
for _, file in ipairs(scripts) do
    local f = io.open(file, "rb")
    H.check(f ~= nil, "the XML lists " .. file .. ", which must exist")
    if f then f:close() end
end

------------------------------------------------------------
-- An engine built by r15, running under r16
--
-- LibStub hands the NEW code the OLD tables, so a def created by r15 reaches
-- r16 carrying a name r15 may already have resolved from the client - with no
-- record of where it came from, because r15 kept none. Calling that the
-- host's English literal would report a correctly localized addon as broken,
-- which is the opposite of what the report is for.
------------------------------------------------------------

freshLibStub()
load(R15, "r15")
local r15lib = LibStub("LibGroupBuffs-1.0")
local defs = { { id = "fort", label = "Fort", snglID = 1243, grpID = 21562,
                 sngl = "Power Word: Fortitude", grp = "Prayer of Fortitude" } }
local r15engine = r15lib.Engine.New({
    defs = defs, bucketSize = 5,
    config = { enabled = function() return true end },
    store = { get = function() end, set = function() end },
})

-- r15 resolves it from a German client.
WoW.reset()
WoW.spells[1243] = { name = "Machtwort: Seelenstaerke", iconID = 1 }
WoW.spells[21562] = { name = "Gebet der Seelenstaerke", iconID = 2 }
WoW.locale = "deDE"
r15engine:RefreshSpells()
H.eq(defs[1].sngl, "Machtwort: Seelenstaerke", "r15 resolved the localized name")
H.eq(defs[1].snglFrom, nil, "and recorded nothing about where it came from")

-- r16 loads over it. The same def table, now under new code.
load(CURRENT_FILES, "current")
local nowLib = LibStub("LibGroupBuffs-1.0")
H.eq(activeMinor(), CURRENT, "the newer copy is the active one")

local report = r15engine:SpellReport()
H.eq(report[1].forms[1].name, "Machtwort: Seelenstaerke", "the localized name survives the upgrade")
H.eq(report[1].forms[1].from, "unknown",
    "and is reported as unknown provenance, not as the host's English literal")
H.eq(report.unresolved, 0, "so nothing claims the addon is unlocalized")
H.eq(report.unknown, 2, "while the report counts both of its forms apart, as names of unknown origin (r34)")

-- A failed lookup afterwards must not turn "unknown" into "fallback": the
-- name is still whatever r15 put there.
local realName = nowLib.API.SpellName
nowLib.API.SpellName = function() return nil end
r15engine:RefreshSpells()
report = r15engine:SpellReport()
H.eq(report[1].forms[1].name, "Machtwort: Seelenstaerke", "a failed refresh keeps it")
H.eq(report[1].forms[1].from, "unknown", "and still does not claim to know where it came from")
H.eq(report.unresolved, 0, "nor count it against the addon")

-- Once the client answers again, provenance is established for good.
nowLib.API.SpellName = realName
r15engine:RefreshSpells()
report = r15engine:SpellReport()
H.eq(report[1].forms[1].from, "resolved", "a successful lookup settles it")

-- An engine built BY r16 starts stamped, so a name that never resolves is
-- reported as the fallback it is - the signal the whole report exists for.
nowLib.API.SpellName = function() return nil end
local freshDefs = { { id = "fort", label = "Fort", snglID = 1243,
                      sngl = "Power Word: Fortitude" } }
local freshEngine = nowLib.Engine.New({
    defs = freshDefs, bucketSize = 5,
    config = { enabled = function() return true end },
    store = { get = function() end, set = function() end },
})
freshEngine:RefreshSpells()
report = freshEngine:SpellReport()
H.eq(report[1].forms[1].from, "fallback", "a def this copy created is stamped from the start")
H.eq(report.unresolved, 1, "so a name that never resolved is counted")
nowLib.API.SpellName = realName

------------------------------------------------------------
-- A window r25 built, running under the single-file copy
--
-- r25 is what every consumer ships until it moves on, so this is the upgrade
-- most players meet: one addon carries r25 and built the window, another
-- carries the newer copy, which takes over the same frames mid-session.
------------------------------------------------------------

freshLibStub()
load(R25, "r25")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local r25Host = H.PriestUI()
r25Host.config.visible.shadow = false
r25Host.engine:RefreshSpells()
r25Host.ui:Update()
H.check(r25Host.ui.main:IsShown(), "r25 built and opened the window")
local r25Main, r25Row, r25Glass = r25Host.ui.main, r25Host.ui.rows[1], r25Host.ui.main.glass

load(CURRENT_FILES, "current")
H.eq(activeMinor(), CURRENT, "the single-file copy took over")
H.eq(lib.Status(25), "ok", "and an r25 host asking on it is told ok")
H.check(pcall(r25Host.ui.Update, r25Host.ui), "the r25 window rebuilds under the new code")
H.check(r25Host.ui.main == r25Main and r25Host.ui.rows[1] == r25Row, "keeping its frames")
H.check(r25Host.ui.main.glass == r25Glass, "and the glass r25 built: nothing is rebuilt")
H.check(#H.ActiveRows(r25Host.ui) > 0, "with its rows still drawn")

-- Its panels wear r25's own v1 glass, and the new code colours them through
-- the same region fields LibGlass builds: g.tint and g.rim.
r25Host.ui_config.alpha = 0.5
r25Host.ui:ApplyAppearance()
H.near(r25Glass.tint._colorTexture[4], lib.glass.STYLE.tint[4] * 0.5, 0.001,
    "the host's opacity reaches the tint r25 built")
r25Host.look = { mainBg = { 0.05, 0.05, 0.08 }, border = { 1.0, 0.5, 0.1, 0.85 },
                 popBg = { 0.06, 0.06, 0.09 }, popBorder = { 0.1, 0.9, 0.9, 1 },
                 header = { 0, 0, 0, 0.4 }, headerLine = { 1, 1, 1, 0.1 },
                 footerLine = { 1, 1, 1, 0.1 }, groupText = { 0.8, 0.8, 0.8 },
                 popDivider = { 1, 1, 1, 0.1 } }
r25Host.ui:ApplyAppearance()
H.near((r25Glass.rim:GetVertexColor()), 1.0, 0.001, "and the host's border colour the rim r25 built")
-- Stated limitation, not a bug: a panel built by r25 keeps its v1 rim, drawn
-- opaque, until /reload. Repainting it would overwrite what a host set itself.
H.eq(r25Glass.rim._alpha, nil, "the r25 rim is not repainted to LibGlass's alpha")

-- The same window under a complete LibGlass below the clean preset's floor
-- (r6): nothing is being built, so it keeps refreshing, and no instance is made.
freshLibStub()
load(R25, "r25")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local oldHost = H.PriestUI()
oldHost.config.visible.shadow = false
oldHost.engine:RefreshSpells()
oldHost.ui:Update()
local oldGlass = oldHost.ui.main.glass
local oldGlassLib = LibStub("LibGlass-1.0")
LibStub.minors["LibGlass-1.0"], oldGlassLib.ready = 5, 5
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")
H.eq(lib.glass, nil, "r25 made no LibGlass instance")
H.check(pcall(oldHost.ui.Update, oldHost.ui), "an r25 window refreshes under a complete LibGlass r5")
oldHost.ui_config.alpha = 0.5
H.check(pcall(oldHost.ui.ApplyAppearance, oldHost.ui), "and takes a new opacity")
H.near(oldGlass.tint._colorTexture[4], 0.24 * 0.5, 0.001, "from the built tint")
H.eq(lib.glass, nil, "without making a LibGlass instance")

------------------------------------------------------------
-- LibGlass-1.0 is a dependency every consumer embeds beside this library
--
-- Without it - or with a LibGlass copy that threw partway through loading -
-- the window cannot draw, so the copy is not usable. That is what lib.Status
-- answers, and it is asked of the ACTIVE copy: an r25 host (Magely, Wildly)
-- asks it of another addon's newer copy, and must not be told "ok" by one
-- that shipped without LibGlass.
------------------------------------------------------------

local GLASS_SRC = ReadFile(H.libGlassScripts()[#H.libGlassScripts()]):gsub("\r\n", "\n")
local GLASS_MINOR_PATTERN = 'local MAJOR, MINOR = "LibGlass%-1%.0", (%d+)'
local glassMinor = tonumber(GLASS_SRC:match(GLASS_MINOR_PATTERN))
H.check(glassMinor ~= nil, "the LibGlass checkout declares its MINOR")
-- A newer LibGlass that throws before its completion marker: registered under
-- its MINOR, with the previous copy's marker and functions still in place.
local GLASS_THROWS = GLASS_SRC:gsub(GLASS_MINOR_PATTERN,
    'local MAJOR, MINOR = "LibGlass-1.0", ' .. (glassMinor + 1), 1)
    :gsub("\nlib%.ready = MINOR%s*$", '\nerror("LibGlass thrown mid-load")\nlib.ready = MINOR\n')
H.check(GLASS_THROWS:find("LibGlass thrown mid-load", 1, true) ~= nil, "the throwing LibGlass is built")

for _, case in ipairs({
    { glass = "absent",            window = false },
    { glass = "absent",            window = true },
    { glass = "thrown mid-load",   window = false },
    { glass = "thrown mid-load",   window = true },
}) do
    local label = "LibGlass " .. case.glass .. (case.window and ", r25 window up" or ", no window")
    freshLibStub(case.glass == "absent")
    if case.glass == "thrown mid-load" then
        H.check(not pcall(load, { { name = "LibGlass.lua", src = GLASS_THROWS } }, "throwing LibGlass"),
            "the newer LibGlass threw (" .. label .. ")")
    end
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE" })
    H.Party3()
    local host
    if case.window then
        load(R25, "r25")
        host = H.PriestUI()
        host.engine:RefreshSpells()
        host.ui:Update()
    end
    load(CURRENT_FILES, "current")
    lib = LibStub("LibGroupBuffs-1.0")
    H.eq(lib.Status(25), "incomplete", "an r25 host is told incomplete (" .. label .. ")")
    H.eq(lib.Status(), "incomplete", "and so is anyone asking without a floor (" .. label .. ")")
    if not host then
        host = H.PriestUI()
        host.engine:RefreshSpells()
    end
    local ok, err = pcall(host.ui.Update, host.ui)
    if case.window then
        -- Built by r25, with its own glass: it needs nothing from LibGlass to
        -- refresh, so another addon's packaging mistake must not stop it.
        H.check(ok, "a window that is already built keeps refreshing (" .. label .. "): "
            .. tostring(err))
        H.check(pcall(host.ui.ApplyAppearance, host.ui), "and recolouring (" .. label .. ")")
    else
        H.check(not ok and tostring(err):find("needs LibGlass-1.0", 1, true) ~= nil,
            "building one says what is missing rather than failing somewhere obscure ("
            .. label .. "): " .. tostring(err))
        H.eq(host.ui.main, nil, "and leaves nothing half-built (" .. label .. ")")
        local again, err2 = pcall(host.ui.Update, host.ui)
        H.check(not again and tostring(err2):find("needs LibGlass-1.0", 1, true) ~= nil,
            "so the next refresh says the same thing, not something unrelated (" .. label .. "): "
            .. tostring(err2))
    end
end

-- The media path is LibGlass's business: it follows the addon whose LibGlass
-- copy won, whichever addon's LibGroupBuffs copy did.
freshLibStub(true)
H.loadLibGlass("Wildly")
load(CURRENT_FILES, "current", "Priestly")
lib = LibStub("LibGroupBuffs-1.0")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local mixed = H.PriestUI()
mixed.engine:RefreshSpells()
mixed.ui:Update()
H.eq(lib.Status(), "ok", "LibGlass from one addon and LibGroupBuffs from another is ok")
H.eq(lib.glass.MEDIA, "Interface\\AddOns\\Wildly\\Libs\\LibGlass-1.0\\Media\\",
    "and the textures come from the folder of the addon whose LibGlass loaded")

-- One instance, kept across an upgrade of this library: a newer copy must not
-- make a second one (LibGlass keeps a registry, and would migrate both).
local glassInst = lib.glass
local glassCount = 0
for _ in pairs(LibStub("LibGlass-1.0").instances) do glassCount = glassCount + 1 end
load(withMinor(CURRENT_FILES, CURRENT + 1, {}), "next")
mixed.ui:Update()
H.check(lib.glass == glassInst, "the LibGlass instance survives an upgrade of this library")
local after = 0
for _ in pairs(LibStub("LibGlass-1.0").instances) do after = after + 1 end
H.eq(after, glassCount, "and no second one is made")

------------------------------------------------------------
-- lib:New instances across an upgrade
--
-- An instance is handed to a host once, at login, and its functions are held
-- for the session - sometimes as locals. When another addon's newer copy
-- loads, every one of them must run the NEWER code, exactly once, and the
-- instance must gain what the newer copy added without losing what the host
-- put on it.
------------------------------------------------------------

-- The current source as a newer copy, with exact substitutions: a new
-- instance function, and every impl wrapped in a call counter.
local function NextCopy(minor, subs)
    local src = CURRENT_SRC:gsub(MINOR_PATTERN, 'local MAJOR, MINOR = "LibGroupBuffs-1.0", ' .. minor, 1)
    for _, sub in ipairs(subs or {}) do
        local at = src:find(sub[1], 1, true)
        H.check(at ~= nil, "the synthetic copy finds '" .. sub[1] .. "'")
        if at then src = src:sub(1, at - 1) .. sub[2] .. src:sub(at + #sub[1]) end
    end
    return { { name = "LibGroupBuffs.lua", src = src } }
end
local COUNTED = [[

local L = LibStub("LibGroupBuffs-1.0")
L._calls = {}
for name, f in pairs(L.impl) do
    L.impl[name] = function(...) L._calls[name] = (L._calls[name] or 0) + 1 return f(...) end
end
]]

freshLibStub()
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")
local said = {}
local GB = lib:New({ owner = "Priestly", report = function(text, kind) said[#said + 1] = kind end })
local heldFmt, heldEngine = GB.FmtTime, GB.Engine        -- held as locals, as hosts do
local hostPct = function(rem, dur) return "the host's own" end
GB.Pct = hostPct                                         -- a host's override
local impl, instances, shared, mt = lib.impl, lib.instances, lib.shared, lib.instanceMT

load(NextCopy(CURRENT + 1, {
    { '"FmtTime", "Assignments" }', '"FmtTime", "Assignments", "Probe" }' },
    { 'function impl.TimerColor(', 'function impl.Probe(inst) return "next:" .. inst.owner end\n\nfunction impl.TimerColor(' },
    { '\nlib.ready = MINOR', COUNTED .. '\nlib.ready = MINOR' },
}), "next")
H.eq(activeMinor(), CURRENT + 1, "the next copy took over")
H.check(lib.impl == impl and lib.instances == instances and lib.shared == shared and lib.instanceMT == mt,
    "keeping the impl, instance, shared and metatable tables a host's instance points into")
H.eq(lib.instances.Priestly, GB, "and the instance itself")
H.eq(GB.MINOR, CURRENT + 1, "which now reads the newer MINOR through")

H.eq(type(GB.Probe), "function", "an instance made by the older copy gains the newer copy's function")
H.eq(GB.Probe and GB.Probe(), "next:Priestly", "bound to that instance")
H.eq(heldFmt(90), lib.UI.FmtTime(90), "a function held across the upgrade still answers")
H.eq(lib._calls.FmtTime, 1, "running the newer copy's code, exactly once")
local builtEngine = heldEngine({ defs = { { id = "fort", snglID = 1243 } }, bucketSize = 5 })
H.eq(getmetatable(builtEngine), lib.EngineMeta, "and so does a held constructor")
H.eq(lib._calls.Engine, 1, "once")
H.eq(GB.Pct, hostPct, "the host's own override survives: a newer copy only adds")

-- An older copy loading second is a no-op.
local counting = lib.impl.FmtTime
load(CURRENT_FILES, "current after next")
H.eq(activeMinor(), CURRENT + 1, "the older copy loading second changes nothing")
H.eq(lib.impl.FmtTime, counting, "it does not put its own code back")
H.eq(type(lib.impl.Probe), "function", "or remove what the newer copy added")

-- A newer copy that throws before its completion marker: New refuses, and
-- Status says incomplete, while instances made earlier keep working.
freshLibStub()
load(CURRENT_FILES, "current")
lib = LibStub("LibGroupBuffs-1.0")
GB = lib:New({ owner = "Priestly", report = function() end })
H.check(not pcall(load, NextCopy(CURRENT + 1, {
    { "\ndo -- New ", '\nerror("thrown mid-load")\ndo -- New ' },
}), "next, throwing"), "the newer copy threw")
local okNew, errNew = pcall(lib.New, lib, { owner = "Magely", report = function() end })
H.check(not okNew and tostring(errNew):find("did not finish loading", 1, true),
    "New refuses a copy that threw partway: " .. tostring(errNew))
H.eq(lib.Status(), "incomplete", "and Status agrees")
local why = lib:Refusal()
H.eq(why and why.code, "incomplete", "and lib:Refusal gives the reason a host switches on")
H.eq(why and why.active, CURRENT + 1, "naming the MINOR that did not finish")
H.eq(GB.FmtTime(90), lib.UI.FmtTime(90), "an instance made earlier still answers")

------------------------------------------------------------
-- Hosts from before lib.Status
------------------------------------------------------------

-- Exactly what those hosts run, over the upgrade they meet: an r25 copy
-- (whose markers say 25) taken over by this one.
do
    freshLibStub()
    load(R25, "r25")
    load(CURRENT_FILES, "current")
    local l, minor = LibStub("LibGroupBuffs-1.0")
    -- Priestly v2.0.6 (r10) and Wildly v1.0.0 (r11), PriestlyCompat/WildlyCompat:
    H.check(l.compatMinor == minor and l.settingsMinor == minor
        and l.engineMinor == minor and l.uiMinor == minor,
        "a host from before Status (Priestly v2.0.6, Wildly v1.0.0) still starts on this copy")
    -- Priestly v2.0.5 (r5):
    H.check(l.settingsMinor ~= nil and l.engineMinor ~= nil, "and so does Priestly v2.0.5")
end

------------------------------------------------------------
-- Instances r26 made, under a newer copy
--
-- r26 is the release that handed hosts lib:New instances, and the first one a
-- newer copy will meet in a player's session. Runs once MINOR is past 26.
------------------------------------------------------------

if CURRENT > 26 then
    freshLibStub()
    load(R26, "r26")
    lib = LibStub("LibGroupBuffs-1.0")
    local r26GB = lib:New({ owner = "Priestly", report = function() end })
    local r26Fmt = r26GB.FmtTime
    load(CURRENT_FILES, "current")
    H.eq(activeMinor(), CURRENT, "the current copy takes over from r26")
    H.eq(lib.instances.Priestly, r26GB, "keeping the instance r26 made")
    for _, name in ipairs(lib._test.FUNCTIONS) do
        H.eq(type(r26GB[name]), "function", "which has " .. name .. " after the upgrade")
    end
    H.eq(r26Fmt(90), lib.UI.FmtTime(90), "and a function held from r26 still answers")
    H.eq(lib.Status(26), "ok", "and an r26 host asking is told ok")

    -- A window r26 built reaches r27's hooks (#24): r26 never called onTick,
    -- and the ticker it installed dispatches through the window's methods.
    freshLibStub()
    load(R26, "r26")
    lib = LibStub("LibGroupBuffs-1.0")
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE" })
    H.Party3()
    local r26Host = H.PriestUI()
    r26Host.engine:RefreshSpells()
    r26Host.ui:Update()
    local r26Ticks = 0
    r26Host.ui.host.onTick = function() r26Ticks = r26Ticks + 1 end
    H.runScript(r26Host.ui.main, "OnUpdate", 0.6)
    H.eq(r26Ticks, 0, "r26 itself has no onTick")
    load(CURRENT_FILES, "current")
    H.runScript(r26Host.ui.main, "OnUpdate", 0.6)
    H.eq(r26Ticks, 1, "the window r26 built ticks the host once the newer copy runs it")
    -- And hears the slider: r26 laid it out but never set laidOut.
    local r26Looks = 0
    r26Host.ui.host.onAppearance = function() r26Looks = r26Looks + 1 end
    r26Host.ui:ApplyAppearance()
    H.eq(r26Looks, 1, "an open window r26 laid out reaches onAppearance under the newer copy")
end

------------------------------------------------------------
-- Every frozen release upgraded to this copy
--
-- What a player meets: an addon shipping rN built its instance and window,
-- then a newer addon's copy loads. Priestly ships r31 and Buffy shipped r32,
-- so a release that only ever loads after a newer copy proves nothing about
-- them (Codex review of #72). The window was placed by its centre, as every
-- copy before r33 saved it; the current copy's fixed-edge growth rebuilds it
-- onto its top edge, which only the new implementation can do. r33 and later
-- anchored it there themselves, and for them the upgrade must change nothing.
------------------------------------------------------------

for _, release in ipairs(SINGLE) do
    local n = release[1]
    if CURRENT > n then
        local tag = "r" .. n .. " -> current: "
        freshLibStub()
        load(release[2], "r" .. n)
        lib = LibStub("LibGroupBuffs-1.0")
        local oldGB = lib:New({ owner = "Priestly", report = function() end })
        local oldFmt = oldGB.FmtTime
        local oldUpdate = lib.UIMethods.Update
        WoW.reset()
        H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE" })
        H.Party3()
        local host = H.PriestUI({ minimizable = true })
        host.ui_config.growth = "down"
        host.saved.pos = { point = "CENTER", relPoint = "CENTER", x = 120, y = 80 }
        host.engine:RefreshSpells()
        host.ui:Update()
        local main = host.ui.main
        -- Fixed-edge growth arrived in r33: copies before it placed the window
        -- by its centre; r33 and later already anchor its top edge, and the
        -- upgrade must then leave it exactly where it was.
        local before = { main:GetPoint() }
        if n >= 33 then
            H.eq(before[1], "TOPLEFT", tag .. "r" .. n .. " placed the window by its top edge")
        else
            H.eq(before[1], "CENTER", tag .. "r" .. n .. " placed the window by its centre")
        end

        load(CURRENT_FILES, "current")
        H.eq(activeMinor(), CURRENT, tag .. "the current copy takes over")
        H.check(LibStub("LibGroupBuffs-1.0") == lib, tag .. "keeping the library table")
        H.eq(lib.instances.Priestly, oldGB, tag .. "and the instance r" .. n .. " made")
        for _, name in ipairs(lib._test.FUNCTIONS) do
            H.eq(type(oldGB[name]), "function", tag .. "which has " .. name)
        end
        H.eq(oldFmt(90), lib.UI.FmtTime(90), tag .. "a function held from r" .. n .. " still answers")
        H.eq(lib.Status(n), "ok", tag .. "an r" .. n .. " host asking is told ok")
        H.check(getmetatable(host.ui).__index == lib.UIMethods, tag .. "the window keeps the shared methods")
        H.check(lib.UIMethods.Update ~= oldUpdate, tag .. "which now hold the current Update")
        H.eq(host.ui.Update, lib.UIMethods.Update, tag .. "and the window resolves to it")

        host.ui:Update()
        H.eq(host.ui.main, main, tag .. "the rebuild keeps the window r" .. n .. " built")
        local point, _, relPoint, x, y = main:GetPoint()
        H.eq(point, "TOPLEFT", tag .. "and re-anchors it on its top edge")
        H.eq(relPoint, "CENTER", tag .. "relative to the same point")
        if n >= 33 then
            H.near(x, before[4], 0.001, tag .. "leaving it where r" .. n .. " anchored it")
            H.near(y, before[5], 0.001, tag .. "to the pixel")
        else
            H.near(x, 120 - main:GetWidth() / 2, 0.001, tag .. "without moving it sideways")
            H.near(y, 80 + main:GetHeight() / 2, 0.001, tag .. "or up and down")
        end
        H.eq(host.saved.pos.point, "TOPLEFT", tag .. "and saves the new anchor")
        H.eq(#WoW.blockedCalls, 0, tag .. "with no protected write")
    end
end

------------------------------------------------------------
-- The README's own host example, run against every active copy it can meet
--
-- lib:Refusal is new in r28, and a refusal is exactly when the active copy
-- may predate it: another addon's complete r27, or an r28 that threw before
-- its New section and left r27's New on the shared table. The example must
-- still print a reason, never throw (Codex review of #57). Run from the
-- README itself, so the documentation cannot drift from what is tested.
------------------------------------------------------------

local function ReadmeHostBlock()
    local readme = ReadFile("README.md"):gsub("\r\n", "\n")
    for block in readme:gmatch("```lua\n(.-)\n```") do
        if block:find("lib.New, lib,", 1, true) then return block end
    end
end
local HOST_BLOCK = ReadmeHostBlock()
H.check(HOST_BLOCK ~= nil and HOST_BLOCK:find("lib.Refusal", 1, true) ~= nil,
    "the README has a host example that asks lib:Refusal")
local function RunReadmeHost(label)
    local printed = {}
    local chunk = assert(loadstring(HOST_BLOCK, "=README host example"))
    setfenv(chunk, setmetatable({ print = function(s) printed[#printed + 1] = s end },
        { __index = _G }))
    local ok, err = pcall(chunk)
    H.check(ok, "the README example does not throw (" .. label .. "): " .. tostring(err))
    H.eq(#printed, 1, "it prints one line (" .. label .. ")")
    return printed[1] or ""
end

local R27 = SINGLE[2] and SINGLE[2][1] == 27 and SINGLE[2][2]
H.check(R27, "the r27 fixture is frozen")
if R27 then
    -- Another addon's complete r27 is the active copy: no Refusal at all.
    freshLibStub()
    load(R27, "r27")
    H.eq(LibStub("LibGroupBuffs-1.0").Refusal, nil, "r27 has no lib:Refusal")
    local line = RunReadmeHost("complete r27")
    H.check(line:find("r28 or newer", 1, true) ~= nil,
        "and falls back to New's own sentence: " .. line)

    -- r27, then an r28 that threw before its New section.
    freshLibStub()
    load(R27, "r27")
    H.check(not pcall(load, NextCopy(28, { { "\ndo -- New ", '\nerror("r28 thrown mid-load")\ndo -- New ' } }),
        "r28 throwing"), "the r28 copy threw before installing Refusal")
    H.eq(LibStub("LibGroupBuffs-1.0").Refusal, nil, "leaving no lib:Refusal on the table")
    line = RunReadmeHost("r27 under a failed r28")
    H.check(line:find("did not finish loading", 1, true) ~= nil,
        "and the example prints r27 New's refusal: " .. line)
end

-- And on this copy, where Refusal answers: no LibGlass at all.
freshLibStub(true)
load(CURRENT_FILES, "current")
local line = RunReadmeHost("current, LibGlass missing")
H.check(line:find("reinstall MyAddon", 1, true) ~= nil,
    "on a copy with Refusal it words the code its own way: " .. line)

-- An opted-in host may have built its window on an older active library.
freshLibStub()
load(Fixtures(29, { "LibGroupBuffs.lua" }), "r29")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local minHost = H.PriestUI({ minimizable = true })
minHost.config.visible.shadow = false
minHost.engine:RefreshSpells()
minHost.ui:Update()
local minMain = minHost.ui.main
H.eq(minMain.minimizeBtn, nil, "r29 has no minimize control")
WoW.inCombat = true
load(CURRENT_FILES, "current")
minHost.ui:SetMinimized(true)
H.eq(minMain.minimizeBtn, nil, "upgrade adds no control during combat")
H.eq(#WoW.blockedCalls, 0, "upgrade queues minimize without protected writes")
WoW.inCombat = false
minHost.ui:OnCombatEnd()
WoW.flushTimers()
H.eq(minHost.ui.main, minMain, "upgrade keeps the old main frame")
H.check(minMain.minimizeBtn ~= nil and minMain._minimized, "old window gains control and applies request")
local heldButton = minMain.minimizeBtn
load(withMinor(CURRENT_FILES, CURRENT + 1), "next")
H.check(minHost.ui:IsMinimized(), "minimized state survives another library upgrade")
H.runScript(heldButton, "OnClick")
H.check(not minHost.ui:IsMinimized(), "existing handler dispatches restore after upgrade")
H.eq(minMain.minimizeBtn, heldButton, "no duplicate control after upgrade")

-- #114: an r41 window already in a preview takes this copy's title edge on
-- its first rebuild after the upgrade. r41 bounded the title for the hidden
-- buttons' room; re-asking the same preview size changes nothing, so only the
-- layout adoption (LAYOUT) moves it. r41's fixture is the frozen release.
local R41 = Fixtures(41, { "LibGroupBuffs.lua" })
freshLibStub()
load(R41, "r41")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local pvHost = H.PriestUI({ minimizable = true })
pvHost.engine:RefreshSpells()
pvHost.ui:Update()
H.eq(pvHost.ui:SetPreview(5), true, "r41 opens a preview")
pvHost.ui:Update()
local function pvTitleRight()
    for i = 1, pvHost.ui.main.title:GetNumPoints() do
        local point, _, _, x = pvHost.ui.main.title:GetPoint(i)
        if point == "RIGHT" then return x end
    end
end
local r41Inset = pvTitleRight()
H.check(r41Inset ~= nil and r41Inset < -6, "r41's preview title keeps the buttons' room: " .. tostring(r41Inset))
load(CURRENT_FILES, "current")
H.eq(pvHost.ui:SetPreview(5), true, "the same preview asked again on the current copy")
H.check(pcall(pvHost.ui.Update, pvHost.ui), "the first rebuild on the current copy")
H.eq(pvTitleRight(), -6, "the preview's title takes the hidden buttons' room after the upgrade")
H.eq(pvHost.ui:SetPreview(nil), true, "and leaving the preview")
pvHost.ui:Update()
H.eq(pvTitleRight(), r41Inset, "gives the buttons their room back")

------------------------------------------------------------
-- A window an older copy drew takes this client's font (#84)
--
-- On a Korean client LibGlass r12 names 2002.TTF for its Arial Narrow member,
-- and every copy up to r35 set Arial Narrow itself: its names are boxes. Frames
-- are built once, so without the adoption the window keeps that font for the
-- session, rows and popover included. r34 is a fixed point before the fix
-- (r35's runtime is the same code).
------------------------------------------------------------

freshLibStub()
load(Fixtures(34, { "LibGroupBuffs.lua" }), "r34")
WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
H.Party3()
local fontArial = LibStub("LibGlass-1.0").FONTS.arial
local shippedFont = fontArial.file
fontArial.file = "Fonts\\2002.TTF"
local fontHost = H.PriestUI({ minimizable = true })
fontHost.config.visible.shadow = false
fontHost.engine:RefreshSpells()
fontHost.ui:Update()
local fontUI = fontHost.ui

-- Every font string under the window's main frame and popover, by the file
-- it is drawn in.
local function fontFiles()
    local inside = { [fontUI.main] = true, [fontUI.pop] = true }
    local files, n = {}, 0
    for _, w in ipairs(WoW.widgets) do
        if w._type == "FontString" then
            local p = w._parent
            while p and not inside[p] do p = p._parent end
            if p then
                n = n + 1
                local f = w._font and w._font[1] or "none"
                files[f] = (files[f] or 0) + 1
            end
        end
    end
    return files, n
end
local before, total = fontFiles()
H.check(total >= 10, "the walk reaches r34's text (" .. total .. " font strings)")
H.eq(before["Fonts\\ARIALN.TTF"], total, "r34 drew all of it in Arial Narrow, whatever LibGlass names")

-- In combat the adoption waits: rows are secure buttons, and the pass resizes them.
WoW.inCombat = true
WoW.blockedCalls = {}
load(CURRENT_FILES, "current")
H.check(pcall(fontUI.Update, fontUI), "the first refresh on the current copy runs in combat")
H.eq(#WoW.blockedCalls, 0, "with no call the client would refuse")
H.eq(fontFiles()["Fonts\\ARIALN.TTF"], total, "and the text keeps its font until the fight ends")
WoW.inCombat = false

H.check(pcall(fontUI.Update, fontUI), "the first rebuild after the fight")
local after, totalAfter = fontFiles()
H.eq(after["Fonts\\2002.TTF"], totalAfter,
    "re-styles every string of the r34 window in this client's font (title, rows, popover, labels)")
H.eq(after["Fonts\\ARIALN.TTF"], nil, "with none left in Arial Narrow")
H.eq(fontUI.main._fontFile, "Fonts\\2002.TTF", "and records the font it was styled in")
local logged = #fontUI.main.title._log
fontUI:Update()
H.eq(#fontUI.main.title._log, logged, "so the next rebuild styles nothing again")
fontArial.file = shippedFont

H.done("test_versions")
