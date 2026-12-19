------------------------------------------------------------
-- test_compat.lua - the WoW: Forever API adapters.
--
-- These are the seams where a mechanical port goes silently wrong: aura
-- structs instead of tuples, IsSpellInRange returning booleans where the old
-- code compared against 1 and 0, and RegisterEvent throwing on names this
-- client does not have.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_compat.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local _, API = H.loadLibrary()

local FORT = { "Power Word: Fortitude", "Prayer of Fortitude" }

------------------------------------------------------------
-- ReadBuff: struct in, (status, remaining, duration, expiration) out
------------------------------------------------------------

WoW.reset()
WoW.SetUnit("party1", { name = "Karuzo Elegia" })

H.eq(API.ReadBuff("party1", FORT), "NONE", "no aura -> NONE, not a zero tuple")

WoW.SetAura("party1", "Power Word: Fortitude", 3600, 1200)
local _, rem, dur, exp = API.ReadBuff("party1", FORT)
H.eq(rem, 1200, "remaining comes back in seconds")
H.eq(dur, 3600, "duration comes back from the struct")
H.eq(exp, WoW.time + 1200, "expirationTime is passed through for the cache")

-- The group form applies an aura under a different name; both must match.
WoW.ClearAuras("party1")
WoW.SetAura("party1", "Prayer of Fortitude", 3600, 900)
_, rem = API.ReadBuff("party1", FORT)
H.eq(rem, 900, "the Prayer form of the same buff is recognised")

-- A permanent aura reports expirationTime 0, which is not "expired".
WoW.ClearAuras("party1")
WoW.SetAura("party1", "Power Word: Fortitude", 0, nil)
_, rem = API.ReadBuff("party1", FORT)
H.eq(rem, math.huge, "expirationTime 0 means permanent, not expired")

-- The by-name lookup is a fast path, not the truth. On this client
-- C_Spell.GetSpellInfo(name) only resolves spells the PLAYER knows, so if the
-- aura lookup shares that resolution, a priest who has not learned Prayer of
-- Fortitude would never see it on someone another priest buffed. A by-name
-- miss must fall through to the index walk.
WoW.ClearAuras("party1")
WoW.SetAura("party1", "Prayer of Fortitude", 3600, 1500)
WoW.byNameBlind = true
_, rem = API.ReadBuff("party1", FORT)
H.eq(rem, 1500, "a by-name miss falls through to the aura walk instead of reporting unbuffed")
WoW.ClearAuras("party1")
H.eq(API.ReadBuff("party1", FORT), "NONE", "and a genuine absence is still NONE")
WoW.byNameBlind = false

------------------------------------------------------------
-- ReadBuff: "not buffed" and "not allowed to look" are different answers
--
-- Measured on build 69913: once combat taints the addon, every index read
-- throws ("Auras cannot be accessed when secret while tainted by '<addon>'")
-- for the player, the target and party members alike - while the by-name
-- lookup quietly returns nil, which is indistinguishable from "not buffed"
-- unless the walk is also attempted.
------------------------------------------------------------

WoW.reset()
WoW.SetUnit("party1", { name = "Karuzo Elegia" })

H.eq(API.ReadBuff("party1", FORT), "NONE", "no aura, readable -> NONE")
WoW.SetAura("party1", "Power Word: Fortitude", 3600, 1200)
local status, r2 = API.ReadBuff("party1", FORT)
H.eq(status, "HAS", "aura present -> HAS")
H.eq(r2, 1200, "with the remaining time")

WoW.auraReadsThrow = true
H.eq(API.ReadBuff("party1", FORT), "BLOCKED",
    "a throwing read is BLOCKED, never mistaken for NONE")
WoW.ClearAuras("party1")
H.eq(API.ReadBuff("party1", FORT), "BLOCKED", "still BLOCKED with no aura to find")
WoW.auraReadsThrow = false

-- If secrecy ever hides auras by returning an empty list instead of throwing,
-- seeing nothing while it is active is still not evidence of being unbuffed.
WoW.secret = true
H.eq(API.ReadBuff("party1", FORT), "BLOCKED",
    "no auras at all while secrecy is active -> BLOCKED, not NONE")
WoW.secret = false
H.eq(API.ReadBuff("party1", FORT), "NONE", "...and NONE once secrecy lifts")

H.eq(API.ReadBuff("raid17", FORT), "NONE", "a unit that does not exist is NONE")

-- A unit that does not exist is not an error.
WoW.SetAura("party1", "Power Word: Fortitude", 3600, 1200)
H.eq(API.ReadBuff("raid17", FORT), "NONE", "missing unit -> NONE")

-- Secrecy has a second shape: the getter succeeds but hands back a struct whose
-- fields are secret. On this client touching one throws - and so does merely
-- COMPARING it, so every match has to happen inside the guard too.
WoW.reset()
WoW.SetUnit("party1", { name = "Karuzo Elegia" })
WoW.SetAura("party1", "Power Word: Fortitude", 3600, 1200)
WoW.aurasAreSecret = true
H.eq(API.ReadBuff("party1", FORT), "BLOCKED",
    "an aura struct with secret fields is BLOCKED, not a crash and not a NONE")
WoW.aurasAreSecret = false
H.eq(API.ReadBuff("party1", FORT), "HAS", "...and readable again once secrecy lifts")

------------------------------------------------------------
-- Range: the 1/0/nil -> true/false/nil trap
--
-- The old code did `if r == 1 ... elseif r == 0`. Ported mechanically that
-- reads everything as unknown, because C_Spell.IsSpellInRange returns
-- booleans - and in Lua `0` is truthy, so the old shape hid the bug.
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE" })
WoW.SetUnit("party1", { name = "Karuzo Elegia" })

WoW.range.party1 = true
H.eq(API.SpellRange("party1", "Power Word: Fortitude"), "IN_RANGE", "true -> IN_RANGE")

WoW.range.party1 = false
H.eq(API.SpellRange("party1", "Power Word: Fortitude"), "OUT_RANGE",
    "false -> OUT_RANGE, not UNKNOWN")

WoW.range.party1 = nil
H.eq(API.SpellRange("party1", "Power Word: Fortitude"), "UNKNOWN", "nil -> UNKNOWN")

WoW.range.party1 = true
WoW.units.party1.connected = false
H.eq(API.SpellRange("party1", "Power Word: Fortitude"), "OFFLINE",
    "offline beats any range answer")

WoW.units.party1.connected = true
H.eq(API.SpellRange("party1", "Prayer of Fortitude"), "UNKNOWN",
    "a spell this client does not have -> UNKNOWN")
H.eq(API.SpellRange("party1", nil), "UNKNOWN", "no spell -> UNKNOWN")
H.eq(API.SpellRange("raid17", "Power Word: Fortitude"), "UNKNOWN", "no unit -> UNKNOWN")

------------------------------------------------------------
-- Spell data
------------------------------------------------------------

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE" })

H.eq(API.SpellName(1243), "Power Word: Fortitude", "name resolves from the ID")
H.check(API.SpellName(999999) == nil, "an ID this client has no spell for -> nil")
H.eq(API.SpellIcon(1243), 101243, "icon comes from iconID, not a tuple position")
H.eq(API.SpellIcon(999999, "fallback.blp"), "fallback.blp", "unknown spell falls back")

H.check(API.KnowsSpell(1243) == true, "known by ID")
H.check(API.KnowsSpell(21562) == false, "a defined-but-unknown spell is not known")
H.check(API.KnowsSpell(nil) == false, "nil is not known")

------------------------------------------------------------
-- Items
------------------------------------------------------------

H.eq(API.ItemIcon(17028), "icon:17028", "item icon by ID")
H.check(API.ItemIcon(nil):find("QuestionMark") ~= nil, "no ID -> question mark")

-- Counting reagents has to cover the whole carried inventory. The reagent bag
-- sits at Enum.BagIndex.ReagentBag, outside the 0..NUM_BAG_SLOTS range, so a
-- hardcoded `for bag = 0, 4` reports zero for anything stored there - and a
-- reagent bag is exactly where a player keeps candles.
WoW.reset()
H.eq(API.CountItem(17056), 0, "nothing carried")

WoW.itemCounts[17056] = 3
H.eq(API.CountItem(17056), 3, "counts the backpack")

WoW.bags[Enum.BagIndex.ReagentBag] = { { itemID = 17056, stackCount = 7 } }
H.eq(API.CountItem(17056), 10, "and the reagent bag, which is past NUM_BAG_SLOTS")

WoW.bags[3] = { { itemID = 17056, stackCount = 5 } }
H.eq(API.CountItem(17056), 15, "and an ordinary bag in between")
H.eq(API.CountItem(17028), 0, "a reagent we are not carrying is still zero")
H.eq(API.CountItem(nil), 0, "no item id -> zero, not an error")

-- All of the above goes through C_Item.GetItemCount, which answers for the
-- whole carried inventory in one call. The bag walk is the fallback, and it is
-- where the hardcoded `0, 4` lived - so it needs its own coverage rather than
-- being shadowed by the fast path.
local realGetItemCount = C_Item.GetItemCount
C_Item.GetItemCount = nil
H.eq(API.CountItem(17056), 15, "the bag-walk fallback reaches every carried bag too")
WoW.bags[Enum.BagIndex.ReagentBag] = nil
H.eq(API.CountItem(17056), 8, "...and drops what is no longer in the reagent bag")
C_Item.GetItemCount = realGetItemCount

------------------------------------------------------------
-- Merchant facts for a host's restock (#144)
------------------------------------------------------------

WoW.reset()
WoW.money = 4242
H.eq(API.Money(), 4242, "readable money comes back as it is")
WoW.money = 0
H.eq(API.Money(), 0, "no money is 0, not unknown")

-- The client's secret number keeps type "number", so only issecretvalue tells.
WoW.money = WoW.MarkSecret(987654, "GetMoney")
H.eq(type(WoW.money), "number", "(the marked secret passes a type check)")
H.eq(API.Money(), nil, "secret money is unknown, not a number that throws later")
WoW.money = WoW.Secret("GetMoney")
local moneyOk, money = pcall(API.Money)
H.check(moneyOk and money == nil, "and reading one that throws when touched doesn't throw")

local realGetMoney, realIsSecret = GetMoney, issecretvalue
GetMoney = function() error("no money") end
H.eq(API.Money(), 0, "a GetMoney that errors keeps answering 0")
rawset(_G, "GetMoney", false)
H.eq(API.Money(), 0, "and so does a missing one")
GetMoney = realGetMoney
WoW.money = 7
rawset(_G, "issecretvalue", false)
H.eq(API.Money(), 7, "a client without issecretvalue still reads money")
issecretvalue = realIsSecret

-- Bag room, in parts. Two candle types, one empty slot: each has room for a
-- stack, but it is the same slot, and only the parts can say so.
local HOLY, SACRED = 17028, 17029
local function room(itemID)
    local partial, empty, stackSize = API.BagRoom(itemID)
    return table.concat({ tostring(partial), tostring(empty), tostring(stackSize) }, "/")
end
WoW.reset()
WoW.bagFree = { [0] = 1 }
H.eq(room(HOLY), "0/1/20", "no stack, one empty slot")
H.eq(room(SACRED), "0/1/20", "and the other item sees the same slot")
H.eq(API.ItemRoom(HOLY), 20, "ItemRoom is still the sum, per item")

WoW.bags[1] = { { itemID = HOLY, stackCount = 13 }, { itemID = SACRED, stackCount = 20 },
    { itemID = HOLY, stackCount = 18 } }
WoW.bagFree[1] = 2
H.eq(room(HOLY), "9/3/20", "partial stacks add up, and empty slots across bags")
H.eq(room(SACRED), "0/3/20", "a full stack has no room, and another item's doesn't count")
H.eq(API.ItemRoom(HOLY), 69, "ItemRoom: 9 + 3 x 20")

-- A specialty bag: its empty slots may not take the item, but a stack there can grow.
WoW.bagFree[2], WoW.bagFamily[2] = 8, 32
H.eq(room(HOLY), "9/3/20", "a specialty bag's empty slots aren't counted")
WoW.bags[2] = { { itemID = HOLY, stackCount = 15 } }
H.eq(room(HOLY), "14/3/20", "a partial stack in it is")
H.eq(API.ItemRoom(HOLY), 74, "and ItemRoom agrees")

WoW.bags[Enum.BagIndex.ReagentBag] = { { itemID = HOLY, stackCount = 19 } }
WoW.bagFree[Enum.BagIndex.ReagentBag] = 1
H.eq(room(HOLY), "15/4/20", "the reagent bag counts too")

WoW.reset()
WoW.bagFree = {}
H.eq(room(HOLY), "0/0/20", "full bags are 0, not unknown")
local realStackSize = C_Item.GetItemMaxStackSizeByID
for label, fn in pairs({
    ["no stack size"] = function() return nil end,
    ["a stack size of 0"] = function() return 0 end,
    ["a stack size that errors"] = function() error("not cached") end,
}) do
    C_Item.GetItemMaxStackSizeByID = fn
    H.eq(API.BagRoom(HOLY), nil, label .. " is unknown room")
    H.eq(API.ItemRoom(HOLY), 0, label .. " keeps ItemRoom at 0")
end
C_Item.GetItemMaxStackSizeByID = realStackSize

-- The vendor's limit for one purchase.
WoW.merchantItems = { { itemID = SACRED }, { itemID = HOLY, maxStack = 5 },
    { itemID = HOLY, maxStack = false } }
H.eq(API.MerchantItemMaxStack(1), 20, "the vendor's limit for the index")
H.eq(API.MerchantItemMaxStack(2), 5, "each index has its own")
H.eq(API.MerchantItemMaxStack(3), nil, "a limit the client doesn't give is unknown")
H.eq(API.MerchantItemMaxStack(9), nil, "nothing at that index is unknown")
local realMaxStack = GetMerchantItemMaxStack
for label, fn in pairs({
    ["zero"] = function() return 0 end,
    ["a negative"] = function() return -1 end,
    ["not a number"] = function() return "20" end,
    ["a secret"] = function() return WoW.MarkSecret(321, "max stack") end,
    ["an error"] = function() error("no merchant") end,
    ["a missing global"] = false,
}) do
    rawset(_G, "GetMerchantItemMaxStack", fn)
    H.eq(API.MerchantItemMaxStack(1), nil, label .. " is an unknown limit")
end
GetMerchantItemMaxStack = realMaxStack

------------------------------------------------------------
-- Identity and names: surnames, and why GUIDs are the key
------------------------------------------------------------

WoW.reset()
WoW.SetUnit("raid3", { name = "Karuzo Elegia", guid = "Player-1" })
WoW.SetUnit("raid4", { name = "Karuzo Mistwalker", guid = "Player-2" })

H.eq(API.UnitDisplayName("raid3"), "Karuzo Elegia", "the surname is part of the name")
H.eq(API.UnitDisplayName("raid4"), "Karuzo Mistwalker", "same first name, different character")
H.check(API.UnitDisplayName("raid3") ~= API.UnitDisplayName("raid4"),
    "two Karuzos are distinguishable only by surname")
H.eq(API.UnitDisplayName("raid9", "fallback"), "fallback", "missing unit uses the fallback")

H.eq(API.UnitKey("raid3"), "Player-1", "identity is the GUID")
H.check(API.UnitKey("raid3") ~= API.UnitKey("raid4"), "GUIDs separate the two Karuzos")

------------------------------------------------------------
-- Event registration: unknown names throw on this client
------------------------------------------------------------

WoW.reset()
local f = CreateFrame("Frame")
H.check(API.RegisterEvents(f, "PLAYER_LOGIN", "UNIT_AURA") == true,
    "known events register cleanly")
H.check(WoW.events[f].PLAYER_LOGIN == true, "PLAYER_LOGIN is registered")

WoW.badEvents.NOT_A_REAL_EVENT = true
local ok, failed = API.RegisterEvents(f, "UNIT_PET", "NOT_A_REAL_EVENT")
H.check(ok == false, "a throwing event name is reported, not swallowed")
H.check(WoW.events[f].UNIT_PET == true, "the good event still registered")
H.check(API.eventFailures.NOT_A_REAL_EVENT ~= nil,
    "the failure is recorded for /dump, even though nothing is printed")
-- A library must not print into somebody else's chat frame, so the names come
-- back for the consuming addon to report however it likes.
H.check(failed ~= nil and failed[1] == "NOT_A_REAL_EVENT",
    "and the failing name is handed back to the caller")
H.check(API.eventFailures.NOT_A_REAL_EVENT ~= nil, "the failure is recorded for /dump")

-- The client can also refuse by returning false (the dump declares
-- `-> registered:bool`). That is a failure, not a success.
WoW.refusedEvents.REFUSED_EVENT = true
ok, failed = API.RegisterEvents(f, "REFUSED_EVENT")
H.eq(ok, false, "a false return is a refusal, not a success")
H.eq(failed and failed[1], "REFUSED_EVENT", "and the name comes back")
H.eq(API.eventFailures.REFUSED_EVENT, "RegisterEvent returned false", "and is recorded")

-- A nil or empty name is a programming error, caught before anything registers.
local h = CreateFrame("Frame")
local threwNil = not pcall(API.RegisterEvents, h, "UNIT_PET", nil, "PLAYER_LOGIN")
H.check(threwNil, "a nil event name is an error")
H.eq(WoW.events[h], nil, "and nothing before it was registered")
H.check(not pcall(API.RegisterEvents, h, ""), "an empty event name is an error")
H.check(not pcall(API.RegisterEvents, nil, "UNIT_PET"), "and so is a missing frame")

------------------------------------------------------------
-- RegisterEventsReported: rejected events cannot be silent
--
-- RegisterEvents returns the rejected names and prints nothing, so a caller
-- that ignores the return value has a dead handler. The reported form takes
-- the consumer's own reporter, and refuses to run without one.
------------------------------------------------------------

WoW.reset()
local g = CreateFrame("Frame")
local reported
local function report(names) reported = names end

reported = nil
ok, failed = API.RegisterEventsReported(g, "Priestly", report, "PLAYER_LOGIN", "UNIT_AURA")
H.eq(ok, true, "known events register cleanly")
H.eq(reported, nil, "and nothing is reported")

WoW.badEvents.NOT_A_REAL_EVENT = true
ok, failed = API.RegisterEventsReported(g, "Priestly", report, "UNIT_PET", "NOT_A_REAL_EVENT")
H.eq(ok, false, "a rejected name still fails")
H.check(WoW.events[g].UNIT_PET == true, "the good event still registered")
H.eq(reported and reported[1], "NOT_A_REAL_EVENT", "and the consumer's reporter is told")
H.eq(failed and failed[1], "NOT_A_REAL_EVENT", "while the list is still returned")

-- Recorded per consumer: the flat table cannot say which addon asked, and two
-- failing on the same name would overwrite each other.
ok = API.RegisterEventsReported(g, "Wildly", report, "NOT_A_REAL_EVENT")
H.check(API.eventFailuresByOwner.Priestly.NOT_A_REAL_EVENT ~= nil, "Priestly's failure is kept")
H.check(API.eventFailuresByOwner.Wildly.NOT_A_REAL_EVENT ~= nil, "and so is Wildly's, separately")

-- No reporter, no registration: the mistake surfaces at load, in a test.
local threw = not pcall(API.RegisterEventsReported, g, "Priestly", nil, "UNIT_PET")
H.check(threw, "a missing reporter is an error, not a silent registration")
threw = not pcall(API.RegisterEventsReported, g, "", report, "UNIT_PET")
H.check(threw, "and so is a missing owner")
local k = CreateFrame("Frame")
pcall(API.RegisterEventsReported, k, "Priestly", nil, "UNIT_PET")
pcall(API.RegisterEventsReported, k, "", report, "UNIT_PET")
H.eq(WoW.events[k], nil, "and neither mistake registered anything")

-- A false return reaches the reporter like a throw does.
WoW.refusedEvents.REFUSED_EVENT = true
reported = nil
ok = API.RegisterEventsReported(g, "Priestly", report, "REFUSED_EVENT")
H.eq(ok, false, "a refused event fails the reported form too")
H.eq(reported and reported[1], "REFUSED_EVENT", "and the reporter is told")

-- A reporter that throws: the failure is already recorded, and the error
-- reaches the caller rather than vanishing.
local threwReport = not pcall(API.RegisterEventsReported, g, "Magely",
    function() error("reporter broke") end, "NOT_A_REAL_EVENT")
H.check(threwReport, "a throwing reporter's error reaches the caller")
H.check(API.eventFailuresByOwner.Magely and API.eventFailuresByOwner.Magely.NOT_A_REAL_EVENT ~= nil,
    "and the failure was recorded before the reporter ran")

------------------------------------------------------------
-- Combat aura secrecy
------------------------------------------------------------

WoW.reset()
H.check(API.AurasAreSecret() == false, "auras readable out of combat")
WoW.secret = true
H.check(API.AurasAreSecret() == true, "secrecy is reported when the client says so")

------------------------------------------------------------
-- Item data, for tooltips built by hand
--
-- GameTooltip has no item setter on this client, so a consumer builds the
-- lines from this. Resynced from Priestly (its issue #29).
------------------------------------------------------------

WoW.reset()
-- 17029 is a common white reagent on this client (Priestly's
-- docs/FOREVER-PROBE.md section 6), which is what the stub now models, so the
-- colour path is exercised on an item told to be something else rather than
-- on a stub that called everything Rare.
local name, r, g, b = API.ItemInfo(17029)
H.eq(name, "Item 17029", "a cached item reports its name")
H.near(r, 0.1, 0.001, "with the colour of its real quality - common, not rare")

WoW.itemQuality[17029] = 3
name, r = API.ItemInfo(17029)
H.near(r, 0.3, 0.001, "and a rarer one colours differently")
WoW.itemQuality[17029] = nil
name, r, g, b = API.ItemInfo(17029)
H.eq(g, 0.2, "...green")
H.eq(b, 0.3, "...blue")

-- A miss must ask for the data, or the next call is no better. GetItemInfo
-- returns nothing at all on a miss, not nil.
WoW.itemsUncached[17029] = true
H.eq(API.ItemInfo(17029), nil, "a cache miss returns nil rather than a bad name")
H.check(WoW.itemsRequested[17029], "and asks the client to load it")
WoW.itemsUncached[17029] = nil
H.eq(API.ItemInfo(17029), "Item 17029", "so the next call has it")

-- The cache flag and the data can disagree. Believe the data, and ask again.
local savedCached = C_Item.IsItemDataCachedByID
C_Item.IsItemDataCachedByID = function() return true end
WoW.itemsUncached[17056] = true
H.eq(API.ItemInfo(17056), nil, "cached-by-flag but empty returns nil")
H.check(WoW.itemsRequested[17056], "and still asks the client to load it")
C_Item.IsItemDataCachedByID = savedCached
WoW.itemsUncached[17056] = nil

local savedFn = C_Item.GetItemInfo
C_Item.GetItemInfo = nil
H.eq(API.ItemInfo(17029), nil, "no GetItemInfo is nil, not an error")
C_Item.GetItemInfo = savedFn

------------------------------------------------------------
-- Which mouse edges a secure buff button registers for
--
-- Both. The client's secure handler acts on exactly one of them, chosen by
-- ActionButtonUseKeyDown, so both is one cast. One edge is a dead button for
-- anyone whose client acts on release (Priestly issue #17).
------------------------------------------------------------

local edges = { API.ClickEdges() }
H.eq(#edges, 4, "four names: both buttons, both edges")
local seen = {}
for _, e in ipairs(edges) do seen[e] = true end
for _, want in ipairs({ "LeftButtonDown", "RightButtonDown", "LeftButtonUp", "RightButtonUp" }) do
    H.check(seen[want], "registers " .. want)
end

------------------------------------------------------------
-- The item cache: a nil id, a slow item, and one that will never answer
--
-- All three go through the same pcalls, so all three used to look alike from
-- the outside: nil back, nothing said. They are different problems.
------------------------------------------------------------

WoW.reset()

-- A nil id is the CALLER's mistake, and must not reach the client. Without
-- the guard it runs three C_Item calls and asks the server to load nothing,
-- and the pcalls keep it silent - so it reads exactly like a cache miss.
local before = 0
for _ in pairs(WoW.itemsRequested) do before = before + 1 end
H.eq(API.ItemInfo(nil), nil, "a nil item id answers nil")
local after = 0
for _ in pairs(WoW.itemsRequested) do after = after + 1 end
H.eq(after, before, "and asks the client for nothing")

-- An uncached item is asked for once, then left alone for a while. Hovering
-- back and forth over a reagent the server will never answer - a typo'd id,
-- or one cut from the build - used to issue a request every single time.
WoW.reset()
WoW.itemsUncached[55555] = true
WoW.time = 1000
H.eq(API.ItemInfo(55555), nil, "an uncached item answers nil")
H.check(WoW.itemsRequested[55555], "having asked the client to load it")

WoW.itemsRequested[55555] = nil
H.eq(API.ItemInfo(55555), nil, "asking again still answers nil")
H.check(not WoW.itemsRequested[55555],
    "but does not ask again straight away - an id nothing can answer would "
    .. "otherwise re-request on every hover, without bound")

-- It is a throttle, not a memo: an item that is merely slow still gets asked
-- for again, or one that arrives late would never be requested after a
-- fumbled first attempt.
WoW.time = 1000 + 11
H.eq(API.ItemInfo(55555), nil, "and still nil once the window has passed")
H.check(WoW.itemsRequested[55555], "but it does ask again - slow is not absent")

-- WarmItem asks for what is missing and leaves what is there alone, which is
-- what lets the footer fill the cache before anyone can hover.
-- A fresh id, because the throttle is deliberately NOT reset with the client:
-- it models what this session has already asked the server for, and a test
-- reusing an id would be measuring the earlier section's request.
WoW.reset()
WoW.time = 2000
WoW.itemsUncached[60001] = true
API.WarmItem(60001)
H.check(WoW.itemsRequested[60001], "WarmItem asks for an item that is not cached")

WoW.reset()
WoW.time = 3000
API.WarmItem(60002)
H.check(not WoW.itemsRequested[60002],
    "and asks for nothing when the item is already there")
API.WarmItem(nil)
H.check(true, "and survives a nil id")

-- The case the cache FLAG and the DATA disagree on. IsItemDataCachedByID
-- answers true while GetItemInfo still returns nothing; ItemInfo has always
-- believed the data and asked again, and the warm-up has to do the same. A
-- version that trusted the flag decided there was nothing to ask for, so the
-- placeholder it exists to prevent was exactly what the first hover showed.
WoW.reset()
WoW.time = 4000
WoW.itemsCachedButEmpty[60003] = true
API.WarmItem(60003)
H.check(WoW.itemsRequested[60003],
    "WarmItem believes the data over the cache flag, the way ItemInfo does")

-- And the same disagreement through ItemInfo, which is where it was first
-- measured.
WoW.reset()
WoW.time = 5000
WoW.itemsCachedButEmpty[60004] = true
H.eq(API.ItemInfo(60004), nil, "ItemInfo answers nil when the data is not there")
H.check(WoW.itemsRequested[60004], "and asks for it despite the flag")

-- ItemReady is the same question without the colour work.
WoW.reset()
WoW.time = 6000
H.check(API.ItemReady(17029), "a cached item is ready")
WoW.itemsUncached[60005] = true
H.check(not API.ItemReady(60005), "an uncached one is not")

------------------------------------------------------------
-- The rank subtext is a LOCALIZED string, and a rank we cannot read is
-- unknown, not 1
--
-- Matching digits out of it is a guess about every language at once. deDE
-- "Rang 2" and ruRU "\208\160\208\176\208\189\208\179 2" happen to use
-- ASCII digits, but nothing promises that. Falling back to rank 1 made an
-- unreadable subtext indistinguishable from a real rank 1 - and rank decides
-- which reagent a group spell burns, so the addon then counts the wrong item
-- and looks confused with nothing saying why (#64).
--
-- No locale is known to break this. It is about the answer being honest when
-- one does.
------------------------------------------------------------

WoW.reset()
local rank, how = API.GetSpellRank("Nobody Knows This")
H.eq(rank, 0, "a spell not in the book is rank 0")
H.eq(how, "absent", "and says so")

WoW.reset()
WoW.Know(30001, "Prayer of Fortitude", "Rank 3")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(rank, 3, "a rank written with ASCII digits reads")
H.eq(how, "read", "and says it read it")

-- No subtext at all: this client does not rank the spell, and 1 is right.
WoW.reset()
WoW.Know(30002, "Thorns")
rank, how = API.GetSpellRank("Thorns")
H.eq(rank, 1, "a spell with no subtext is rank 1")
H.eq(how, "unranked", "because the client does not rank it, which is not a failure")

-- A subtext with no number in it. THIS is the case that used to answer 1.
WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = nil
WoW.Know(30003, "Prayer of Fortitude", "Rang zwei")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(rank, nil, "a rank spelled out in words is UNKNOWN, not 1")
H.eq(how, "unreadable", "and says which kind of not-knowing it is")
H.eq(API.rankUnreadable["Prayer of Fortitude"], "Rang zwei",
    "keeping what the client actually said, which is worth more than a guess")

-- Non-ASCII digits, the other half of the same problem.
WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = nil
WoW.Know(30004, "Prayer of Fortitude", "Rank \217\162")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(rank, nil, "and so is one written in digits Lua's %d does not match")
H.eq(how, "unreadable", "same answer, same reason")

-- A book where SOME entries read and one does not. One readable entry is NOT
-- enough: ranks are ordered, the unreadable one may be above the ones we can
-- read, and answering with the highest readable rank is the original bug
-- wearing a readable entry as cover. The caller wants the HIGHEST rank, and
-- that is what is unknown.
WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = nil
WoW.Know(30005, "Prayer of Fortitude", "Rank 1")
WoW.Know(30006, "Prayer of Fortitude", "Rang zwei")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(rank, nil, "a readable LOWER rank does not establish the highest one")
H.eq(how, "unreadable", "so the answer is still unknown")
H.eq(API.rankUnreadable["Prayer of Fortitude"], "Rang zwei",
    "and the entry we could not read is still the one reported")

-- The same the other way round, so the order entries arrive in cannot matter.
WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = nil
WoW.Know(30007, "Prayer of Fortitude", "Rang zwei")
WoW.Know(30008, "Prayer of Fortitude", "Rank 1")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(rank, nil, "whichever order the book lists them in")
H.eq(how, "unreadable", "the answer is the same")

-- Every readable: the highest wins, and nothing is reported.
WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = nil
WoW.Know(30009, "Prayer of Fortitude", "Rank 1")
WoW.Know(30010, "Prayer of Fortitude", "Rank 3")
WoW.Know(30011, "Prayer of Fortitude", "Rank 2")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(rank, 3, "with every entry readable the highest rank wins")
H.eq(how, "read", "and it is a read answer")
H.eq(API.rankUnreadable["Prayer of Fortitude"], nil, "with nothing to report")

-- The record holds what is wrong NOW. A spell that has left the book is not a
-- spell with an unreadable rank, and neither is one the client stopped
-- ranking - both used to leave the old subtext behind, so the report went on
-- describing a client that had changed.
WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = "Rang zwei"
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(how, "absent", "a spell no longer in the book is absent")
H.eq(API.rankUnreadable["Prayer of Fortitude"], nil, "and its old failure is cleared")

WoW.reset()
API.rankUnreadable["Prayer of Fortitude"] = "Rang zwei"
WoW.Know(30012, "Prayer of Fortitude")
rank, how = API.GetSpellRank("Prayer of Fortitude")
H.eq(how, "unranked", "a spell the client stopped ranking is unranked")
H.eq(API.rankUnreadable["Prayer of Fortitude"], nil, "and its old failure is cleared too")

H.done("test_compat")
