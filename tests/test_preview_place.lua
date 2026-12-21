------------------------------------------------------------
-- test_preview_place.lua - a preview never moves the live window (r50, #154).
--
-- The preview and the live window share one frame, and an anchor is converted
-- between edges by the size the frame has. So each case below runs twice, in a
-- fresh client: once with a preview and once without, and the live window has
-- to end with the same edges, the same size and the same saved position.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_preview_place.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
H.loadLibrary()

local CENTER = { point = "CENTER", relPoint = "CENTER", x = 120, y = 80 }

local function newHost(growth, pos)
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE" })
    local host = H.PriestUI({ minimizable = true })
    host.ui_config.growth = growth
    host.saved.pos = pos and { point = pos.point, relPoint = pos.relPoint, x = pos.x, y = pos.y } or nil
    host.engine:RefreshSpells()
    H.Party3()
    return host
end

-- The window's rectangle from the screen anchor, whatever point holds it, so
-- two windows compare by where they stand and not by how they're anchored.
local function rect(main)
    local point, _, relPoint, x, y = main:GetPoint()
    if not point then return "no place" end
    local w, h = main:GetWidth(), main:GetHeight()
    local fx = point:find("LEFT", 1, true) and 0 or (point:find("RIGHT", 1, true) and 1 or 0.5)
    local fy = point:find("TOP", 1, true) and 1 or (point:find("BOTTOM", 1, true) and 0 or 0.5)
    return string.format("%s left %.2f bottom %.2f, %.2f x %.2f", relPoint, x - fx * w, y - fy * h, w, h)
end
local function saved(host)
    local p = host.saved.pos
    return p and string.format("%s/%s %.2f,%.2f", p.point, p.relPoint, p.x, p.y) or "none"
end

-- steps(host, preview): what happens; preview(fn) runs fn inside a preview, or
-- just runs it when this is the run without one.
local function both(what, growth, pos, steps)
    local want
    for _, withPreview in ipairs({ false, true }) do
        local host = newHost(growth, pos)
        local ui = host.ui
        steps(host, function(during, n)
            if withPreview then
                local before = saved(host)
                H.eq(ui:SetPreview(n or 8), true, what .. ": the preview starts")
                ui:Update()
                if during then during(host) end
                ui:Update()
                if before ~= "none" and saved(host) ~= "none" then
                    H.eq(saved(host), before, what .. ": nothing is saved during the preview")
                end
                H.eq(ui:SetPreview(nil), true, what .. ": and ends")
            elseif during then
                during(host)
            end
        end)
        ui:Update()
        local got = { rect(ui.main), ui.main:GetPoint(), saved(host), tostring(ui.main._minimized == true) }
        if not withPreview then want = got else
            H.eq(got[1], want[1], what .. ": the live window stands where it would without a preview")
            H.eq(got[2], want[2], what .. ": held by the same edge")
            H.eq(got[3], want[3], what .. ": the same position is saved")
            H.eq(got[4], want[4], what .. ": the same minimized layout")
        end
    end
end

local function name(growth, pos) return "growth " .. tostring(growth) .. ", " .. (pos and "saved CENTER" or "nothing saved") end

for _, growth in ipairs({ "down", "up", false }) do
    growth = growth or nil
    for _, pos in ipairs({ CENTER, false }) do
        pos = pos or nil
        local n = name(growth, pos)

        -- 1. A preview before the window's first opening, closed by the host or not.
        both(n .. ", preview first", growth, pos, function(host, preview) preview() end)
        both(n .. ", preview first, then closed", growth, pos, function(host, preview) preview(); host.ui:Close() end)
        both(n .. ", five groups then eight", growth, pos, function(host, preview)
            preview(function(h) if h.ui.previewGroups then h.ui:SetPreview(8) end end, 5)
        end)

        -- A preview over the open window, and over one the player closed.
        both(n .. ", preview over the open window", growth, pos, function(host, preview) host.ui:Update(); preview() end)
        both(n .. ", preview over a closed window", growth, pos, function(host, preview)
            host.ui:Update(); host.ui:Close(); preview()
        end)

        -- 2. The growth direction changed during the preview.
        for _, to in ipairs({ "up", "down" }) do
            both(n .. ", changed to " .. to .. " during it", growth, pos, function(host, preview)
                host.ui:Update()
                preview(function(h) h.ui_config.growth = to end)
            end)
        end

        -- 3. A reset: during the preview, and after it with the rebuild still to come.
        both(n .. ", reset during it", growth, pos, function(host, preview)
            host.ui:Update()
            preview(function(h) h.ui:ResetPosition() end)
        end)
        both(n .. ", reset after it, before the rebuild", growth, pos, function(host, preview)
            host.ui:Update(); preview(); host.ui:Close(); host.ui:ResetPosition()
        end)
        both(n .. ", preview first, reset after it", growth, pos, function(host, preview)
            preview(); host.ui:Close(); host.ui:ResetPosition()
        end)

        -- A minimized window, and one whose minimize was asked for during the preview.
        both(n .. ", over a minimized window", growth, pos, function(host, preview)
            host.ui:Update(); host.ui:SetMinimized(true); preview()
        end)
        both(n .. ", minimized during it", growth, pos, function(host, preview)
            host.ui:Update()
            preview(function(h) h.ui:SetMinimized(true) end)
        end)

        -- First opened minimized, so placed at the header's height; then restored
        -- to full during the preview, which must grow from the header's own top.
        both(n .. ", opened minimized", growth, pos, function(host, preview)
            host.ui:SetMinimized(true); host.ui:Update(); preview()
        end)
        both(n .. ", opened minimized, restored during it", growth, pos, function(host, preview)
            host.ui:SetMinimized(true); host.ui:Update()
            preview(function(h) h.ui:SetMinimized(false) end)
        end)
        -- Minimized and restored, which holds it by its top without saving that; closed.
        both(n .. ", minimized and restored, then closed", growth, pos, function(host, preview)
            local ui = host.ui
            ui:SetMinimized(true); ui:Update(); ui:SetMinimized(false); ui:Close(); preview(); ui:Close()
        end)

        -- A window dragged somewhere first.
        both(n .. ", after a drag", growth, pos, function(host, preview)
            local ui = host.ui
            ui:Update()
            ui:DragStart()
            ui.main:ClearAllPoints()
            ui.main:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", 333, 444)
            ui:DragStop()
            preview()
        end)
    end
end

-- The preview itself: a reset moves it, and the reset takes nothing back.
do
    local host = newHost("down", CENTER)
    local ui = host.ui
    ui:Update()
    ui:SetPreview(5); ui:Update()
    ui.main:ClearAllPoints()
    ui.main:SetPoint("TOPLEFT", UIParent, "CENTER", -900, 0)
    H.eq(ui:ResetPosition(), true, "a reset during a preview succeeds")
    local point, _, relPoint, x, y = ui.main:GetPoint()
    H.eq(point .. "/" .. relPoint, "TOPLEFT/CENTER", "the preview stands at the default spot, by its growth edge")
    H.near(x + ui.main:GetWidth() / 2, 300, 0.001, "centred on the default x")
    H.near(y - ui.main:GetHeight() / 2, 50, 0.001, "and y")
    H.eq(host.saved.pos, nil, "and the saved position is forgotten")
end

-- A reset asked for in combat during a preview lands when the fight ends.
do
    local host = newHost("down", CENTER)
    local ui = host.ui
    ui:Update()
    ui:SetPreview(5); ui:Update()
    WoW.inCombat = true
    WoW.blockedCalls = {}
    H.eq(ui:ResetPosition(), false, "in combat the reset waits")
    H.eq(ui:SetPreview(nil), false, "and so does the end of the preview")
    H.eq(#WoW.blockedCalls, 0, "touching no protected frame")
    WoW.inCombat = false
    ui:OnCombatEnd()
    ui:SetPreview(nil)
    ui:Update()
    local fresh = newHost("down", nil)
    fresh.ui:Update()
    H.eq(rect(ui.main), rect(fresh.ui.main), "the live window then opens at the default spot")
end

-- The drag handle reports a stop even when the start was refused, and in combat
-- that stop waits for the end of the fight. A host may end the preview first
-- (Buffy does), which leaves a window never laid out live with no anchor: the
-- late stop has nothing to save (Codex on #156).
do
    local host = newHost("down", CENTER)
    local ui = host.ui
    ui:SetPreview(5); ui:Update()
    WoW.inCombat = true
    H.runScript(ui.main.dragHandle, "OnDragStart")
    H.runScript(ui.main.dragHandle, "OnDragStop")
    WoW.inCombat = false
    ui:SetPreview(nil)
    ui:Close()
    ui:OnCombatEnd()
    H.eq(saved(host), "CENTER/CENTER 120.00,80.00", "a refused drag of the preview leaves the saved position")
    ui:Update()
    local fresh = newHost("down", CENTER)
    fresh.ui:Update()
    H.eq(rect(ui.main), rect(fresh.ui.main), "and the live window opens there")
end

-- The same on the live window: a drag refused in combat saves nothing after it,
-- even when an earlier one ran.
do
    local host = newHost(nil, CENTER)
    local ui = host.ui
    ui:Update()
    H.runScript(ui.main.dragHandle, "OnDragStart")
    H.runScript(ui.main.dragHandle, "OnDragStop")
    host.saved.pos = nil
    WoW.inCombat = true
    H.runScript(ui.main.dragHandle, "OnDragStart")
    H.runScript(ui.main.dragHandle, "OnDragStop")
    WoW.inCombat = false
    ui:OnCombatEnd()
    H.eq(saved(host), "none", "a drag refused in combat saves no position")
end

-- A live drag still held when a preview starts, is reset and ends: the release
-- finds a window with no anchor yet, and saves nothing.
do
    local host = newHost("down", CENTER)
    local ui = host.ui
    ui:Update()
    H.runScript(ui.main.dragHandle, "OnDragStart")
    ui:SetPreview(5); ui:Update()
    ui:ResetPosition()
    ui:SetPreview(nil)
    H.runScript(ui.main.dragHandle, "OnDragStop")
    H.eq(saved(host), "none", "a release with no anchor saves nothing")
    ui:Update()
    local fresh = newHost("down", nil)
    fresh.ui:Update()
    H.eq(rect(ui.main), rect(fresh.ui.main), "and the reset holds")
end

-- A preview an older copy started kept no place: its end leaves the window be.
do
    local host = newHost("down", CENTER)
    local ui = host.ui
    ui:Update()
    ui:SetPreview(5); ui:Update()
    ui.livePlace = nil
    local before = rect(ui.main)
    H.eq(ui:SetPreview(nil), true, "a preview with no kept place still ends")
    H.eq(rect(ui.main), before, "where it stands")
    ui:Update()
    H.check(ui.main:IsShown(), "and the live window draws")
end

H.done("test_preview_place")
