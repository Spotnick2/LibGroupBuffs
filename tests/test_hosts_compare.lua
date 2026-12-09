------------------------------------------------------------
-- test_hosts_compare.lua - the host CI's verdict, cell by cell (#107).
--
-- tests/hosts_compare.lua decides whether a candidate library made a real
-- host's suite worse. A rule that is too lenient lets a regression through
-- under an existing failure; one that is too strict blocks every library PR
-- on a host's known failures (Priestly's build-watch tests, #146). Each case
-- here is fixed text in the kit's output format, so no host is needed.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_hosts_compare.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local C = dofile("tests/hosts_compare.lua")

local function run(fails, total, crash)
    local lines = {}
    for _, f in ipairs(fails) do lines[#lines + 1] = "  FAIL: " .. f end
    if crash then
        lines[#lines + 1] = "lua5.1: tests/test_x.lua:40: attempt to index a nil value"
        lines[#lines + 1] = "stack traceback:"
        return table.concat(lines, "\n"), 1
    end
    lines[#lines + 1] = string.format("x: %d passed, %d failed", total - #fails, #fails)
    return table.concat(lines, "\n"), #fails > 0 and 1 or 0
end
local function outcome(fails, total, crash) return C.outcome(run(fails, total, crash)) end
local PASS = function() return outcome({}, 10) end
local SKIP = function() return C.outcome("x: SKIPPED (ForeverProbe checkout not found)", 0) end
local SIX = { "a", "b", "c", "d", "e", "f" }

-- Outcomes.
H.eq(PASS().kind, "PASS", "exit 0 and 0 failed is PASS")
H.eq(SKIP().kind, "SKIP", "the kit's SKIPPED line is SKIP")
H.eq(SKIP().skip, "ForeverProbe checkout not found", "the skip keeps its reason")
H.eq(C.outcome("SKIPPED: no probe", 0).kind, "SKIP", "the bare SKIPPED form too")
H.eq(outcome(SIX, 20).kind, "ASSERT", "a completed file with failures is ASSERT")
H.eq(outcome({ "a", "b" }, 20, true).kind, "BROKEN", "a traceback is BROKEN")
H.eq(C.outcome("  FAIL: a\nx: 9 passed, 2 failed", 1).kind, "BROKEN", "count disagreeing with FAIL lines is BROKEN")
H.eq(C.outcome("  FAIL: a\nx: 9 passed, 1 failed", 0).kind, "BROKEN", "exit 0 with a failure is BROKEN")
H.eq(C.outcome("x: 9 passed, 0 failed", 1).kind, "BROKEN", "a non-zero exit with 0 failed is BROKEN")
H.eq(C.outcome("", 0).kind, "BROKEN", "no output is BROKEN")
H.eq(C.outcome("x: 9 passed, 0 failed", nil).kind, "BROKEN", "no exit status is BROKEN")
H.eq(C.outcome("x: 9 passed, 0 failed\r\n\r\n", 0).kind, "PASS", "CRLF and trailing blank lines are ignored")
H.eq(C.outcome("  FAIL: a\nx: 9 passed, 0 failed", 0).kind, "BROKEN", "a FAIL line under a 0-failed result is BROKEN")

-- Normalisation: addresses and the two library roots only.
H.eq(C.normalise("expected table: 018E44F0, got nil"), "expected table: <addr>, got nil", "a Windows address")
H.eq(C.normalise("got function: 0x55d0c2a1b2c0"), "got function: <addr>", "a Linux address")
H.eq(C.normalise("expected 0xff, got 0xfe"), "expected 0xff, got 0xfe", "plain hex is a value, kept")
H.eq(C.normalise("at /tmp/cand/LibGroupBuffs.lua:12", { "/tmp/cand", "/tmp/base" }),
    "at <LIB>/LibGroupBuffs.lua:12", "the candidate's root")
H.eq(C.normalise("at /tmp/base/LibGroupBuffs.lua:12", { "/tmp/cand", "/tmp/base" }),
    "at <LIB>/LibGroupBuffs.lua:12", "the base's root normalises the same")
H.eq(C.normalise("at C:\\w\\lib\\x.lua", { "C:/w/lib" }), "at <LIB>\\x.lua", "a root in either slash form")
H.eq(C.outcome("  FAIL: got table: 0x1a2b3c4d\nx: 1 passed, 1 failed", 1).fails[1], "got table: <addr>",
    "FAIL lines are stored normalised")

-- The verdict, by the candidate's outcome.
local function verdict(c, b) return C.compare(c, b) end
-- PASS
H.check(verdict(PASS(), PASS()).ok, "PASS over PASS")
local r = verdict(PASS(), outcome(SIX, 20))
H.check(r.ok and r.fixed == 6, "PASS over ASSERT is ok, every failure fixed")
r = verdict(PASS(), outcome({ "a" }, 20, true))
H.check(r.ok and r.note:find("base broken"), "PASS over BROKEN is ok, reported")
H.check(verdict(PASS(), SKIP()).ok, "PASS over SKIP")
-- SKIP
H.check(verdict(SKIP(), SKIP()).ok, "SKIP over SKIP")
H.check(verdict(SKIP(), outcome({ "a" }, 20, true)).ok, "SKIP over BROKEN is ok")
r = verdict(SKIP(), PASS())
H.check(not r.ok and r.note:find("coverage lost"), "SKIP over PASS loses coverage")
r = verdict(SKIP(), outcome(SIX, 20))
H.check(not r.ok and r.note:find("coverage lost"), "SKIP over ASSERT loses coverage too (F9)")
-- ASSERT
r = verdict(outcome(SIX, 20), outcome(SIX, 20))
H.check(r.ok and r.note == "baseline failures", "the same six failures are baseline")
r = verdict(outcome({ "f", "e", "d", "c", "b", "a" }, 20), outcome(SIX, 20))
H.check(r.ok, "the same failures in another order are baseline")
r = verdict(outcome({ "a", "b", "c", "d", "e" }, 20), outcome(SIX, 20))
H.check(r.ok and r.fixed == 1, "six down to five of the same is ok, one fixed (F8)")
r = verdict(outcome({ "a", "b", "c", "d", "e", "g" }, 20), outcome(SIX, 20))
H.check(not r.ok and #r.new == 1 and r.new[1] == "g", "one replaced by a new failure at the same count fails")
r = verdict(outcome({ "a", "a" }, 20), outcome({ "a" }, 20))
H.check(not r.ok and #r.new == 1 and r.new[1] == "a", "one more occurrence of a known failure fails")
r = verdict(outcome({ "a" }, 20), PASS())
H.check(not r.ok and r.note == "new failures", "ASSERT over PASS fails")
r = verdict(outcome({ "a" }, 20), SKIP())
H.check(not r.ok and r.note == "new failures", "ASSERT over SKIP fails")
r = verdict(outcome({ "a" }, 20), outcome({ "a" }, 20, true))
H.check(not r.ok and r.note:find("baseline unavailable"), "ASSERT over BROKEN fails: nothing vouches for it (F10)")
-- BROKEN
r = verdict(outcome({ "a", "b" }, 20, true), outcome(SIX, 20))
H.check(not r.ok and r.note:find("broken"), "two failures then a traceback over six completed fails (F1)")
H.check(not verdict(outcome({}, 20, true), outcome({}, 20, true)).ok, "BROKEN over BROKEN fails")
H.check(not verdict(outcome({}, 20, true), PASS()).ok, "BROKEN over PASS fails")

H.done("test_hosts_compare")
