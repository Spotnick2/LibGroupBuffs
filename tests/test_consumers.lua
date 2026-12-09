------------------------------------------------------------
-- test_consumers.lua - tests/consumers.txt is the host CI's only list (#107).
--
-- A row deleted or garbled would still give a green matrix, just over fewer
-- hosts, so the file is checked here: exactly the four hosts, each once, at a
-- full commit, with the classes it serves.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_consumers.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")

local f = assert(io.open("tests/consumers.txt", "rb"))
local text = f:read("*a")
f:close()

local EXPECTED = { Buffy = true, Priestly = true, Magely = true, Wildly = true }
local CLASSES = { PRIEST = true, DRUID = true, MAGE = true }
local seen, rows = {}, 0
for line in text:gsub("\r", ""):gmatch("[^\n]+") do
    if not line:match("^%s*#") and line:find("%S") then
        rows = rows + 1
        local cols = {}
        for word in line:gmatch("%S+") do cols[#cols + 1] = word end
        local name, repo, commit = cols[1], cols[2], cols[3]
        H.check(EXPECTED[name], "a known host: " .. tostring(name))
        H.check(not seen[name], "listed once: " .. tostring(name))
        seen[name] = true
        H.check(type(repo) == "string" and repo:match("^Spotnick2/[%w%-_]+$") ~= nil,
            name .. ": repo is Spotnick2/<name>")
        H.check(type(commit) == "string" and #commit == 40 and commit:match("^[0-9a-f]+$") ~= nil,
            name .. ": a full lower-case 40-hex commit")
        H.check(#cols >= 4, name .. ": at least one class")
        for i = 4, #cols do H.check(CLASSES[cols[i]], name .. ": a class it can serve: " .. cols[i]) end
    end
end
for name in pairs(EXPECTED) do H.check(seen[name], "the manifest lists " .. name) end
H.eq(rows, 4, "four hosts")

H.done("test_consumers")
