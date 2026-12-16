dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
H.loadLibrary()

WoW.reset()
H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE" })
local host = H.PriestUI({ minimizable = true })
host.engine:RefreshSpells()
H.Party3()
local ui = host.ui
ui:Update()
H.eq(H.ActiveRows(ui)[1]:GetAttribute("type1"), "spell", "live row begins castable")
local saved = host.saved.visible

H.eq(ui:SetPreview(5), true, "five-group preview accepted outside combat")
ui:Update()
H.eq(#H.ActiveRows(ui), 15, "preview shows every definition for five groups")
H.eq(host.saved.visible, saved, "preview does not write visibility")
H.check(not ui.main.closeBtn:IsShown() and not ui.main.minimizeBtn:IsShown(),
    "preview disables controls that would change window state")
for _, row in ipairs(ui.rows) do
    H.eq(row:GetAttribute("type1"), nil, "preview leaves no primary secure action")
    H.eq(row:GetAttribute("type2"), nil, "preview leaves no secondary secure action")
    H.eq(row:GetAttribute("unit1"), nil, "preview leaves no old target")
end
local row = H.ActiveRows(ui)[1]
H.runScript(row, "OnEnter")
H.check(ui.pop:IsShown(), "preview popover opens on hover")
H.eq(ui.popRows[1].nameTxt:GetText(), "Member 1", "preview popover shows synthetic member")
H.eq(ui.popRows[1]:GetAttribute("type1"), nil, "preview popover cannot cast")
H.eq(ui.popRows[1]:GetAttribute("unit1"), nil, "preview popover has no target")
H.runScript(row, "PreClick", "LeftButton")
H.runScript(row, "PostClick", "LeftButton")
H.eq(row:GetAttribute("spell1"), nil, "preview click cannot rearm a spell")

H.eq(ui:SetPreview(8), true, "eight-group preview accepted")
ui:Update()
H.eq(#H.ActiveRows(ui), 24, "eight groups render at full size")
WoW.inCombat = true
WoW.blockedCalls = {}
H.eq(ui:SetPreview(nil), false, "leaving preview waits for combat")
ui:Update()
H.eq(#WoW.blockedCalls, 0, "combat preview touches no protected frame")
H.check(ui:IsPreview(), "preview remains active in combat")
WoW.inCombat = false
H.eq(ui:SetPreview(nil), true, "preview exits after combat")
ui:Update()
H.check(not ui:IsPreview(), "live UI restored")
H.eq(#H.ActiveRows(ui), 2, "real roster replaces synthetic groups")
H.eq(H.ActiveRows(ui)[1]:GetAttribute("type1"), "spell", "real row is rearmed")
H.check(ui.main.closeBtn:IsShown(), "normal close control returns")
H.eq(host.saved.visible, saved, "restoring live UI preserves visibility")

-- #106: a minimized live window shows the whole preview, and gets its own
-- minimized layout back when the preview ends. The preview never writes the
-- live preference, whatever size it switches to and whenever it ends.
local function settle() WoW.flushTimers(); WoW.flushTimers() end
local function headerTop(frame)
    local point, _, _, x, y = frame:GetPoint()
    H.eq(point, "TOPLEFT", "header anchored by its top")
    return x, y
end
local function minimizedHost()
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE" })
    local h = H.PriestUI({ minimizable = true })
    h.engine:RefreshSpells()
    H.Party3()
    -- A companion that honours IsMinimized, as the contract asks of one.
    h.pane = CreateFrame("Frame", nil, UIParent)
    h.ui.host.onLayout = function(u)
        if u:IsVisible() and not u:IsMinimized() then h.pane:Show() else h.pane:Hide() end
    end
    h.ui:Update()
    h.ui.main:ClearAllPoints()
    h.ui.main:SetPoint("CENTER", UIParent, "CENTER", 100, -50)
    h.ui:SetMinimized(true)
    return h, h.ui
end
local function assertFullPreview(u, rows, label)
    H.eq(#H.ActiveRows(u), rows, label .. ": every preview row is active")
    H.check(not u.main._minimized and not u:IsMinimized(), label .. ": preview lays out expanded")
    H.check(u.main:GetHeight() > 100, label .. ": body is drawn, not only the header")
    for _, r in ipairs(H.ActiveRows(u)) do H.check(r:IsShown(), label .. ": row shown") end
    for _, r in ipairs(u.rows) do
        H.eq(r:GetAttribute("type1"), nil, label .. ": no primary secure action")
        H.eq(r:GetAttribute("type2"), nil, label .. ": no secondary secure action")
        H.eq(r:GetAttribute("unit1"), nil, label .. ": no target")
    end
    H.check(not u.main.closeBtn:IsShown() and not u.main.minimizeBtn:IsShown(),
        label .. ": window-state controls stay hidden")
    local row = H.ActiveRows(u)[1]
    H.runScript(row, "OnEnter")
    H.check(u.pop:IsShown(), label .. ": popover opens")
    H.eq(u.popRows[1]:GetAttribute("type1"), nil, label .. ": popover cannot cast")
    H.eq(u.popRows[1]:GetAttribute("unit1"), nil, label .. ": popover has no target")
    H.runScript(row, "OnLeave")
end
local function assertLiveMinimized(h, label)
    local u = h.ui
    H.check(u:IsMinimized() and u.main._minimized, label .. ": live minimized state is back")
    H.eq(#H.ActiveRows(u), 0, label .. ": live rows stay collapsed")
    H.eq(u.main.minimizeBtn.label:GetText(), "+", label .. ": restore control offered")
    H.check(u.main.minimizeBtn:IsShown() and u.main.closeBtn:IsShown(), label .. ": controls return")
    H.check(not h.pane:IsShown(), label .. ": companion follows the minimized layout")
end

do -- Minimize, preview 5, switch to 8, exit.
    local h, u = minimizedHost()
    local minHeight = u.main:GetHeight()
    local x, y = headerTop(u.main)
    local savedVisible = h.saved.visible
    H.eq(u:SetPreview(5), true, "minimized: five-group preview accepted")
    u:Update()
    assertFullPreview(u, 15, "minimized preview 5")
    H.check(h.pane:IsShown(), "companion follows the expanded preview")
    local px, py = headerTop(u.main)
    H.check(px == x and py == y, "preview expands below the same header")
    H.eq(u:SetPreview(8), true, "minimized: eight-group preview accepted")
    u:Update()
    assertFullPreview(u, 24, "minimized preview 8")
    H.eq(u.minimized, true, "a preview size change keeps the live preference")
    -- A host toggling during the preview flips the live preference, not the
    -- preview's full layout (which IsMinimized reports).
    H.eq(u:ToggleMinimized(), true, "toggle accepted during a preview")
    H.check(u.minimized == false and #H.ActiveRows(u) == 24, "toggle restores the live preference only")
    u:ToggleMinimized()
    H.check(u.minimized == true and not u.main._minimized, "toggle back keeps the preview expanded")
    H.eq(u:SetPreview(nil), true, "preview exits")
    u:Update()
    assertLiveMinimized(h, "exit")
    H.eq(u.main:GetHeight(), minHeight, "exit returns to the header height")
    local ex, ey = headerTop(u.main)
    H.check(ex == x and ey == y, "exit keeps the header where it was")
    H.eq(h.saved.visible, savedVisible, "preview and exit write no visibility")
    u:SetMinimized(false)
    H.check(#H.ActiveRows(u) == 2 and H.ActiveRows(u)[1]:GetAttribute("type1") == "spell",
        "restore after the preview rebuilds the live roster armed")
end

do -- Combat in the preview: the exit is deferred, and nothing protected is touched.
    for _, change in ipairs({ false, true }) do
        local h, u = minimizedHost()
        u:SetPreview(8); u:Update()
        WoW.inCombat = true
        WoW.blockedCalls, WoW.combatWrites, WoW.combatTouches = {}, {}, {}
        H.eq(u:SetPreview(nil), false, "combat defers the preview exit")
        if change then
            H.eq(u:SetMinimized(false), false, "a mode request in combat is only stored")
        end
        u:Update()
        u:RefreshTimers()
        H.eq(#WoW.blockedCalls, 0, "combat preview: no protected-frame call")
        H.eq(#WoW.combatWrites, 0, "combat preview: no secure attribute write")
        H.eq(#WoW.combatTouches, 0, "combat preview: no protected-frame state write")
        H.eq(h.minimizeRequests, nil, "a preview's deferred mode change is not announced")
        H.check(u:IsPreview() and #H.ActiveRows(u) == 24, "preview stays up through the fight")
        WoW.inCombat = false
        u:OnCombatEnd(); settle()
        assertFullPreview(u, 24, "after combat, still in preview")
        H.eq(u:SetPreview(nil), true, "deferred exit completes after combat")
        u:Update()
        if change then
            H.check(not u:IsMinimized() and not u.main._minimized and #H.ActiveRows(u) == 2,
                "the restore asked for during the preview applies on exit")
            H.check(h.pane:IsShown(), "companion follows the restored layout")
        else
            assertLiveMinimized(h, "deferred exit")
        end
    end
end

do -- A window the player closed stays closed, and minimized, after the preview.
    local h, u = minimizedHost()
    u:Close(true)
    H.eq(h.saved.visible, false, "the player's close is saved")
    H.eq(u:SetPreview(5), true, "a preview can open over a closed window")
    u:Update()
    assertFullPreview(u, 15, "closed then preview")
    H.eq(h.saved.visible, false, "the preview does not save the window as wanted")
    u:SetPreview(8); u:Update()
    -- The pilot's exit: leave the preview and close, then let its visibility
    -- policy decide, which for a closed window means staying closed.
    H.eq(u:SetPreview(nil), true, "exit from a preview over a closed window")
    u:Close()
    H.check(not u:IsVisible() and not u.main:IsShown(), "the closed window stays closed")
    H.eq(h.saved.visible, false, "the close preference survives the preview")
    H.eq(u.minimized, true, "the minimized preference survives the preview")
    u:Open(0); settle()
    assertLiveMinimized(h, "reopened after the preview")
end

-- #114: on a minimizable window the title's RIGHT anchor leaves room for the
-- close and minimize buttons. The preview hides both, so it gives the room
-- back, or "<title> [Test]" wraps at the narrower width. Leaving the preview
-- takes it again, in whichever order the preview is entered and left.
local function titleRight(u)
    for i = 1, u.main.title:GetNumPoints() do
        local point, rel, relPoint, x = u.main.title:GetPoint(i)
        if point == "RIGHT" then
            H.check(rel == u.main and relPoint == "RIGHT", "the title's right edge is on the window's")
            return x
        end
    end
end
do
    local h = H.PriestUI({ minimizable = true })
    h.engine:RefreshSpells()
    local u = h.ui
    u:Update()
    local live = titleRight(u)
    H.check(live ~= nil and live < -6, "a minimizable window's title leaves room for its buttons: " .. tostring(live))
    H.eq(u:SetPreview(5), true, "preview on")
    u:Update()
    H.check(u.main.title:GetText():find("[Test]", 1, true) ~= nil, "the preview's title says so")
    H.eq(titleRight(u), -6, "the preview's title takes the buttons' room")
    u:SetPreview(8); u:Update()
    H.eq(titleRight(u), -6, "and keeps it at the other size")
    H.eq(u:SetPreview(nil), true, "preview off")
    u:Update()
    H.eq(titleRight(u), live, "leaving the preview gives the buttons their room back")
    H.check(u.main.closeBtn:IsShown() and u.main.minimizeBtn:IsShown(), "with both buttons shown")

    -- A window that is never minimizable has no right edge to move.
    local plain = H.PriestUI({})
    plain.engine:RefreshSpells()
    plain.ui:Update()
    H.eq(titleRight(plain.ui), nil, "a plain window's title has no right anchor")
    plain.ui:SetPreview(5); plain.ui:Update()
    H.eq(titleRight(plain.ui), nil, "nor in its preview")
    plain.ui:SetPreview(nil)
end

-- #131: a preview shows above the Settings panel (HIGH), so a host can start
-- one from its Options page. The live window stays at LOW (#65), and the
-- preview's end gives LOW back, at once and at every rebuild after it.
do
    local RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
        FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
    local function layers(u) return u.main:GetFrameStrata(), u.pop:GetFrameStrata() end
    local function above(u, what)
        local m, p = layers(u)
        H.check(RANK[m] > RANK.HIGH and RANK[p] > RANK.HIGH,
            what .. ": window and popover above the Settings panel (" .. m .. ", " .. p .. ")")
    end
    local function low(u, what)
        local m, p = layers(u)
        H.check(m == "LOW" and p == "LOW", what .. ": window and popover at LOW (" .. m .. ", " .. p .. ")")
    end

    local h = H.PriestUI({ minimizable = true })
    h.engine:RefreshSpells()
    local u = h.ui
    local other = H.PriestUI({})
    other.engine:RefreshSpells()
    u:Update(); other.ui:Update()
    low(u, "live")

    H.eq(u:SetPreview(5), true, "preview on")
    above(u, "the preview, before any rebuild")
    low(other.ui, "another host's window")
    u:Update()
    above(u, "the preview, rebuilt")
    H.runScript(H.ActiveRows(u)[1], "OnEnter")
    H.check(u.pop:IsShown(), "the preview's popover opens")
    H.check(u.pop:GetFrameLevel() > u.main:GetFrameLevel(), "above the window, in the preview's layer")
    -- A rebuild during the preview raises it again, whatever lowered it.
    u.main:SetFrameStrata("LOW"); u.pop:SetFrameStrata("LOW")
    u:Update()
    above(u, "a rebuild during the preview")
    u:SetPreview(8); u:Update()
    above(u, "the other size")

    -- In combat the preview's end is refused, and nothing moves.
    WoW.inCombat = true
    WoW.blockedCalls = {}
    H.eq(u:SetPreview(nil), false, "the end is refused in combat")
    u:Update()
    above(u, "a refused end")
    H.eq(#WoW.blockedCalls, 0, "touching no protected frame")
    WoW.inCombat = false

    H.eq(u:SetPreview(nil), true, "preview off")
    low(u, "the end, before any rebuild")
    u:Update()
    low(u, "the end, rebuilt")
    -- The rebuild after the end lowers it, whatever left it raised.
    u.main:SetFrameStrata("DIALOG"); u.pop:SetFrameStrata("DIALOG")
    u:Update()
    low(u, "a rebuild after the end")

    -- A preview asked for in combat is refused and leaves the live layer.
    WoW.inCombat = true
    H.eq(u:SetPreview(5), false, "a preview is refused in combat")
    u:Update()
    low(u, "a refused preview")
    WoW.inCombat = false

    -- A preview set before the window is first built takes its layer then.
    local fresh = H.PriestUI({})
    fresh.engine:RefreshSpells()
    H.eq(fresh.ui:SetPreview(5), true, "a preview before the first build")
    fresh.ui:Update()
    above(fresh.ui, "the first build in a preview")
    fresh.ui:SetPreview(nil); fresh.ui:Update()
    low(fresh.ui, "and its end")
end

H.done("ui preview")
