------------------------------------------------------------
-- hosts_compare.lua - judge a host's suite run against a candidate library,
-- file by file, against the same suite run against the library's base (#107).
--
-- tests/hosts.sh runs every host tests/test_*.lua twice, once per library,
-- and saves each file's output and exit status. This reads both runs and
-- fails only when the candidate made something worse:
--
--     lua5.1 tests/hosts_compare.lua <candidate-out> <base-out> <candidate-lib> <base-lib>
--
-- Each <out> holds files.txt (one test file per line) and, per file,
-- <file>.out (stdout and stderr) and <file>.exit (the exit status). The two
-- library roots are only used to normalise paths in failure messages. Prints
-- a Markdown report; exits 0 when nothing got worse, 1 otherwise.
--
-- Loaded with dofile (no arguments) it returns the functions, which
-- tests/test_hosts_compare.lua checks cell by cell.
--
-- One outcome per file, from its exit status and its last non-blank line, the
-- same line WowTestKit's runner judges (scripts/run.sh):
--   PASS    exit 0, "<name>: N passed, 0 failed", no FAIL line
--   SKIP    exit 0, the kit's SKIPPED line (a private probe, ForeverProbe)
--   ASSERT  exit non-zero, "<name>: N passed, M failed" with M > 0 and M
--           equal to the number of FAIL lines: the file ran to its end
--   BROKEN  anything else: a traceback, a missing or garbled result line,
--           counts that disagree. Nothing in it can be attributed.
--
-- By the candidate's outcome (agreed with Codex on #107):
--   PASS    always fine; a base that failed or broke is reported as fixed
--   SKIP    fine only when the base skipped or broke: skipping a file the
--           base completed loses coverage
--   ASSERT  fine only when the base asserted too and no failure occurs more
--           often than it did there. Fewer is fine (a fix), a new line or one
--           more occurrence is not, and a base that broke can't vouch for
--           the candidate's failures
--   BROKEN  never fine
------------------------------------------------------------

local M = {}

local POINTER_TYPES = { "table", "function", "userdata", "thread" }

-- Only what differs between two runs of the same assertion: an address Lua
-- prints for a reference, and the two library checkouts' paths. Anything
-- else, hex included, may be the difference that matters.
function M.normalise(line, roots)
    for _, t in ipairs(POINTER_TYPES) do
        line = line:gsub(t .. ": 0x%x+", t .. ": <addr>")
        line = line:gsub(t .. ": %x%x%x%x%x%x+", t .. ": <addr>")
    end
    for _, root in ipairs(roots or {}) do
        for _, form in ipairs({ root, (root:gsub("\\", "/")), (root:gsub("/", "\\")) }) do
            if form ~= "" then
                local at = 1
                while true do
                    local s, e = line:find(form, at, true)
                    if not s then break end
                    line = line:sub(1, s - 1) .. "<LIB>" .. line:sub(e + 1)
                    at = s + 5
                end
            end
        end
    end
    return line
end

-- One file's outcome: { kind, passed, failed, fails = { normalised lines },
-- why (BROKEN), skip (SKIP's reason), last }.
function M.outcome(text, exit, roots)
    text = (text or ""):gsub("\r", "")
    local fails, last = {}, nil
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local msg = line:match("^%s*FAIL: (.*)$")
        if msg then fails[#fails + 1] = M.normalise(msg, roots) end
        if line:find("%S") then last = line end
    end
    local o = { fails = fails, last = last }
    if exit == nil then o.kind, o.why = "BROKEN", "no exit status"; return o end
    if not last then o.kind, o.why = "BROKEN", "no output"; return o end
    local passed, failed = last:match("^.+: (%d+) passed, (%d+) failed$")
    passed, failed = tonumber(passed), tonumber(failed)
    local skip = last:match("^.+: SKIPPED %((.+)%)$") or last:match("^SKIPPED: (.+)$")
    o.passed, o.failed = passed, failed
    if exit == 0 and skip and #fails == 0 then
        o.kind, o.skip = "SKIP", skip
    elseif exit == 0 and failed == 0 and #fails == 0 then
        o.kind = "PASS"
    elseif exit ~= 0 and failed and failed > 0 and failed == #fails then
        o.kind = "ASSERT"
    else
        o.kind = "BROKEN"
        if not failed then o.why = "no final result line (exit " .. exit .. ")"
        elseif exit == 0 then o.why = "exit 0 with " .. failed .. " failed and " .. #fails .. " FAIL lines"
        elseif failed == 0 then o.why = "exit " .. exit .. " with 0 failed"
        else o.why = failed .. " failed but " .. #fails .. " FAIL lines" end
    end
    return o
end

local function counts(list)
    local c = {}
    for _, line in ipairs(list) do c[line] = (c[line] or 0) + 1 end
    return c
end

-- { ok, note, new = { lines worse than the base }, fixed = n }
function M.compare(cand, base)
    local r = { ok = false, new = {}, fixed = 0 }
    local ck, bk = cand.kind, base.kind
    if ck == "PASS" then
        r.ok = true
        if bk == "ASSERT" then r.note, r.fixed = "fixed", #base.fails
        elseif bk == "BROKEN" then r.note = "completes now (base broken)" end
    elseif ck == "SKIP" then
        if bk == "SKIP" then r.ok = true
        elseif bk == "BROKEN" then r.ok, r.note = true, "skipped (base broken)"
        else r.note = "coverage lost: the base " .. (bk == "PASS" and "passed" or "completed") .. " this file" end
    elseif ck == "ASSERT" then
        if bk == "ASSERT" then
            local cc, bc = counts(cand.fails), counts(base.fails)
            local seen = {}
            for _, line in ipairs(cand.fails) do
                if not seen[line] then
                    seen[line] = true
                    local extra = cc[line] - (bc[line] or 0)
                    for _ = 1, extra do r.new[#r.new + 1] = line end
                end
            end
            for line, n in pairs(bc) do
                if n > (cc[line] or 0) then r.fixed = r.fixed + n - (cc[line] or 0) end
            end
            r.ok = #r.new == 0
            if not r.ok then r.note = "new or changed failures"
            elseif r.fixed > 0 then r.note = "baseline failures, " .. r.fixed .. " fixed"
            else r.note = "baseline failures" end
        elseif bk == "BROKEN" then
            r.new, r.note = cand.fails, "candidate assertions failed; baseline unavailable"
        else
            r.new, r.note = cand.fails, "new failures"
        end
    else
        r.note = "broken: " .. (cand.why or "?")
    end
    return r
end

------------------------------------------------------------
-- Command line: two run directories in, a report out.
------------------------------------------------------------

local argv = { ... }
if #argv == 0 then return M end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function list(dir)
    local text = read(dir .. "/files.txt")
    if not text then return nil end
    local out = {}
    for line in text:gsub("\r", ""):gmatch("[^\n]+") do out[#out + 1] = line end
    return out
end

local candDir, baseDir = argv[1], argv[2]
local roots = { argv[3] or "", argv[4] or "" }
local cfiles, bfiles = list(candDir), list(baseDir)
local out, failed = {}, false
local function say(s) out[#out + 1] = s end

if not cfiles or not bfiles or #cfiles == 0 then
    say("**Infrastructure error:** no test files were run.")
    failed = true
elseif table.concat(cfiles, "\n") ~= table.concat(bfiles, "\n") then
    say("**Infrastructure error:** the two runs ran different test files.")
    failed = true
else
    local rows, details, skips, baseline = {}, {}, {}, {}
    for _, file in ipairs(cfiles) do
        local function load(dir)
            return M.outcome(read(dir .. "/" .. file .. ".out"),
                tonumber((read(dir .. "/" .. file .. ".exit") or ""):match("%d+")), roots)
        end
        local c, b = load(candDir), load(baseDir)
        local r = M.compare(c, b)
        if not r.ok then failed = true end
        rows[#rows + 1] = string.format("| %s | %s | %s | %s%s |", file, b.kind, c.kind,
            r.ok and "ok" or "**FAIL**", r.note and (": " .. r.note) or "")
        if not r.ok then
            details[#details + 1] = "- `" .. file .. "`: " .. (r.note or "")
            for _, line in ipairs(r.new) do details[#details + 1] = "  - " .. line end
            if c.kind == "BROKEN" and c.last then details[#details + 1] = "  - last line: `" .. c.last .. "`" end
        end
        if c.kind == "SKIP" then skips[#skips + 1] = "- `" .. file .. "`: " .. c.skip end
        if b.kind == "ASSERT" or b.kind == "BROKEN" then
            baseline[#baseline + 1] = "- `" .. file .. "` (base " .. b.kind
                .. (b.kind == "ASSERT" and (", " .. #b.fails .. " failed") or (": " .. (b.why or "")))
                .. "; candidate " .. c.kind .. ")"
        end
    end
    say("| file | base | candidate | verdict |")
    say("|---|---|---|---|")
    for _, row in ipairs(rows) do say(row) end
    say("")
    say(#details > 0 and "**Made worse by the candidate:**" or "Nothing made worse by the candidate.")
    for _, d in ipairs(details) do say(d) end
    if #baseline > 0 then
        say("")
        say("**Baseline failures** (already failing on the base library; reported, not blocking):")
        for _, d in ipairs(baseline) do say(d) end
    end
    if #skips > 0 then
        say("")
        say("**Skipped** (private checks this CI cannot run):")
        for _, d in ipairs(skips) do say(d) end
    end
end
say("")
say("Offline only: the pilot's in-game check is still manual.")
io.write(table.concat(out, "\n"), "\n")
os.exit(failed and 1 or 0)
