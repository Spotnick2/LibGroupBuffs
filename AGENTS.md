# LibGroupBuffs-1.0 Agent Instructions

Trust these instructions. Search the codebase only when information here is incomplete, stale, or
appears incorrect.

## Review policy

Use `$wow-addon-review` as the shared source of truth for review routing, committed-diff scope,
client/API evidence handling, validation, finding format, and merge-readiness verdicts.

Repository-specific additions:

- Post every pull-request review and follow-up review on the PR, then link the posted review in the
  final response.
- Start reviews in `C:\Projects\WoW\LibGroupBuffs`, or name the repository explicitly (for example,
  `gh pr diff 8 -R Spotnick2/LibGroupBuffs`); PR numbers overlap with consumer repositories.
- The library has no build constant and announces no build (#101). A new build with the same
  Interface is a diff checked centrally (root `CLAUDE.md`, "Forever API reference and new client
  builds"): this repo gets an issue only if it uses a name the diff removed or changed. An
  Interface bump is the full re-check. The API surface is the newest
  `C:/Projects/WoW/References/Forever/api/forever-api-<version>.<build>.md`. Runtime measurements live in
  `C:\Projects\WoW\Priestly\docs\FOREVER-PROBE.md`.
- A change here ships in every consumer. Review it as a change to Priestly, Wildly and Magely at
  once: check the version guard, table identity across an upgrade, that instance functions
  dispatch through `lib.impl` at call time, and that nothing assumes one particular consumer.
- `C:\Projects\WoW\References\Docs\EMBEDDED-LIBRARIES.md` is the shared rulebook for embedded libraries
  (packaging, pinning, upgrade rules, tests); LibGlass-1.0 (`C:\Projects\WoW\LibGlass`) is the worked
  example this library now follows.

## What This Repository Is

`LibGroupBuffs-1.0` is the shared engine behind three WoW: Forever addons — Priestly, Wildly and
Magely — which are the same PallyPower-style group buff manager with different `DEFS` tables.
All three consume it, and so does Buffy (`C:\Projects\WoW\Buffy`). Buffy is the pilot (since
r34): it validates each release first, in game. Keep changes class-agnostic from the start.

It is a **LibStub library**, embedded into each addon at package time through `.pkgmeta` externals.
It **depends on LibGlass-1.0**, which each consumer embeds *beside* it (`Libs\LibGlass-1.0`,
loaded first), never inside it.
There is no build system and no package manager; validation is a Lua 5.1 test suite plus in-game
testing through a consuming addon.

Target client: **WoW: Forever 1.60.1**, interface `16001`, `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE`.
Vanilla content, Retail codebase.

## Layout

**One runtime file, `LibGroupBuffs.lua`** (since r26; r25 and earlier were six). One
`MAJOR, MINOR` literal and one `NewLibrary` guard at the top; `lib.ready = MINOR` (with
`lib.fileMinors.LibGroupBuffs`) on the **last line**. The former files are **sections**, each
wrapped in its own `do ... end` (`do -- Compat ===`, `Glass`, `Settings`, `Engine`, `UI`,
`Visibility`, `New`) so one section's private locals (`Methods`, `Fail`, `Call`...) can never be
captured by another, and so the main chunk stays far under Lua 5.1's 200-local limit. **A new
local belongs inside its section.** The only file-level locals shared between sections are
`GlassState`, `GlassUsable`, `GlassInst` and `GLASS_MISSING`, assigned in the Glass section. Below, "Compat.lua"
and the like name those sections.

- **`lib:New(opts)`** — the per-addon entry point (the `New` section), shaped like LibGlass's:
  `LibStub("LibGroupBuffs-1.0"):New({ owner, report = function(text, kind), needs })`. It
  refuses with a **plain string** (no file position) unless the active copy finished loading
  (`lib.ready`), LibGlass is usable and the active MINOR is at least `needs`. **Why** comes from
  `lib:Refusal(needs)` (#54, r28): `nil`, or `{ code, text, active, needs, glassMinor }` with
  every known field filled, `code` one of `"incomplete"`, `"glass-missing"`,
  `"glass-incomplete"`, `"glass-too-old"` (r29: LibGlass below r6, which lacks the clean preset the
  window is built with; only while no LibGlass instance exists yet, so built windows keep refreshing),
  `"too-old"`, in that order. `New` decides **with** `Refusal` and raises
  its `text`, so the two cannot disagree, and a host switches on `code` instead of re-reading the
  markers itself (Priestly's `WhyRefused` did before r28). **The codes are contract:** never
  renamed or removed; new ones may be added, so a host treats an unknown code as a generic
  failure. The error stays a string on purpose: a table breaks a host that joins it with `..`,
  and the client's own error handler formats errors with `string.format("%s")`, which ignores
  `__tostring` in Lua 5.1 - an unprotected `New` would lose its message (code review of #57).
  `too-old` means the host's own copy is stale (the newest copy runs), so its text says to
  reinstall that addon. A dot call, a missing owner or reporter, or a second instance for the
  same owner are developer errors: strings at the caller's line. The
  instance is **dot-called**: `Engine`, `UI` (the owner filled in when the host gave none),
  `Settings` (owner and reporter filled in when absent, never over the host's), `Visibility`,
  `RegisterEvents` (rejections reach the same `report(text, "events")`), `EventFailures`,
  `TimerColor`, `Pct`, `FmtTime`; and **data only**
  through `lib.shared`: `API`, `STATES`, `PET_GROUP`, `LOAD_CHECK_KEY`, `CLASS_ICONS`, `MINOR`.
  - Every instance function is `function(...) return lib.impl[name](inst, ...) end`, so an
    instance an older copy made runs the newest code. **Never** capture an impl function in
    anything that outlives the load, and never put a function in `lib.shared`: a host holding it
    would keep the copy that put it there.
  - `lib.impl`, `lib.instances`, `lib.shared`, `lib.instanceMT` keep their identity
    (`X = X or {}`). On load the newest copy migrates every instance by **adding** functions it
    lacks (`== nil`); it never replaces one, because a host may have wrapped it.
  - A new instance function: an `impl.X` plus an entry appended to `FUNCTIONS`. Never remove or
    rename one: within `LibGroupBuffs-1.0` the API only grows. Migration checks with `rawget`,
    because the instance reads `lib.shared` through `__index`.
  - Constructors go through `Construct`, which re-raises a constructor's argument error at the
    host's level (4). Without it the host's file:line is lost: the constructors' `Fail` raises at
    level 3, which through an instance is a library frame.
- **The pre-r26 surface is frozen, not removed:** `lib.API`, `lib.Engine.New`, `lib.UI.New`,
  `lib.Settings.New`, `lib.Visibility.New`, `lib.Status`, `lib.FILES`, `lib.fileMinors`, **and the
  named markers** `lib.compatMinor`, `glassMinor`, `settingsMinor`, `engineMinor`, `uiMinor`,
  `visibilityMinor`, all written as MINOR next to `lib.ready`. Hosts pinned to r25 and earlier
  call them on whichever copy is newest, and those from before `Status` (Priestly v2.0.5-v2.0.6,
  Wildly v1.0.0) refuse to start unless every named marker equals the active MINOR.
- **`lib.Status(needsMinor)`** answers "is this copy usable?" for those older hosts: `"ok"`,
  `"incomplete"` (the copy did not finish, an older copy's record survives under a newer active
  MINOR, **or LibGlass is missing or half-loaded**) or `"too-old"` (complete, just behind - nothing
  crashed, and a host must not say otherwise), plus the active MINOR. `lib.FILES` is now
  `{ "LibGroupBuffs" }`; an upgrade over r25 replaces the six-file list, so the old records stop
  counting. If a newer copy throws before the UI section, the previous copy's `Status` is still on
  the table and answers "incomplete", because the new `lib.FILES` has no record yet.
- `Compat.lua` — `lib.API`, every removed or moved API. **Nothing outside this section may call a
  moved API directly.**
- `LibGroupBuffs-1.0.xml` — the entry point a consuming addon references: `LibStub\LibStub.lua`,
  then `LibGroupBuffs.lua`. It lists **only files that exist**, and **never LibGlass**: consumers
  load it beside this library (`tests/test_packaging.lua` checks).
  `tests/harness.lua` loads exactly this list, so the suite fails the same way the client would.
- `Settings.lua` — `lib.Settings.New(spec)`: one write path for an addon's saved table
  (`Set`, `SetIn`, `Changed`) and the SavedVariables-fix detector (`HandleEnteringWorld`). The
  addon passes accessors for its own saved tables (the first is the settings store) and a required
  `report(text, kind)`. `measuredOnBuild`, `svBrokenSince` and `svBrokenOnBuild` are accepted and
  ignored. A non-string is still refused. The build watch (kind `newBuild`) was retired in r40
  (#101). `CheckBuild` stays as a method that does nothing, because an older copy's version left
  in the shared methods table would throw on an object with no `measuredOnBuild`. The library
  composes the plain-text messages, because the "full exit, not a
  relog" caveat is part of the detector being right; the addon adds its prefix and colour.
- `Engine.lua` — `lib.Engine.New(host)`: one engine per addon, holding its own GUID-keyed aura
  cache. Aura reads with the combat-secrecy fallback (`HAS` / `MISSING` / `UNKNOWN`), durations,
  the roster (`GatherGroups`, pets in `bucketSize` buckets from `PET_GROUP`), `ActiveDefs`,
  `MembersFor`, `GroupStat`, `PickTarget`, `ClickSpells`, `AuraEventIsRelevant`, `PruneCache`.
  Host seams: `defs` (ID-based: `id`, `snglID`, optional `grpID`), config accessors
  (`showSolo`, `trackPets`, `isBuffEnabled`), `isVisible(def, groups, ord)`,
  `membersFor(def, members)`, and duration storage (`learnDuration` / `learnedDuration`).
  Contracts worth knowing before changing it:
  - The addon calls `MembersFor` **once per row** and passes that list to `GroupStat`,
    `PickTarget`, its row and its popover, so they cannot disagree; an empty list means no row.
  - `PickTarget(members, def, anyValid, st)` reuses `st.byUnit` (no second aura read). UNKNOWN is
    never picked as missing, but can be the last-resort fallback. Range is checked against the
    spell the click actually casts. `anyValid` (group spell) only picks which spell is
    range-checked: the target is still the member who needs the buff most, because a row can
    span subgroups (a raid's pet bucket) and a group spell covers only the target's subgroup.
  - `RefreshSpells` updates the addon's defs **in place**; the defs table belongs to one engine.
  - The library has no frames or timers: the addon calls `PruneCache` (on roster changes) and
    throttles refreshes itself. Durations are stored by the addon, keyed by the spell name seen.
  - `AuraEventIsRelevant` keeps every payload touch inside one `pcall` and checks every def, not
    only visible ones.
  - **Aura passes.** Confirming a member does NOT have a buff costs a walk of their auras, so
    reading buff-by-buff walks each member once per buff. `BeginAuraPass()` / `EndAuraPass()`
    bracket a refresh: inside one, each member is walked once and every buff reads the answer
    out of it. `UI.lua` opens a pass around `RefreshTimers` and around `Update` (before
    `ActiveDefs`, so a host's visibility rule joins it), and a host reading auras of its own
    should go through `engine:ReadAura(unit, names)` rather than `API.ReadBuff` for the same
    reason. The boundary is the caller's on purpose: a pass that expired on a timer would be a
    cache going stale where nothing could observe it. **Do not widen a pass past one refresh** —
    inside one, a changed roster is deliberately not seen. Two rules it must keep:
    - A scan records only the names it was asked to match, so a pass answers only for its own
      union. A read for any other name **bypasses** the pass and goes live (`API.PassCovers`);
      without that, `ReadAura` with a host's own name list returns a confident absence for an
      aura the walk never looked for.
    - Both brackets close the pass **on a throw** as well as on return (`WithAuraPass` in
      `UI.lua`). Host callbacks run inside them and can throw; a pass that outlived a failed
      refresh would still be answering at click time, and replacing it at the next refresh is
      too late because the click comes first.
- `UI.lua` — `lib.UI.New(host)`: the buff window over an engine — main frame, one row per group
  per buff, the per-member popover, drag handle, close button, reagent footer and ticker. Host
  seams: `owner`, `title`, `version`, `appearance()` (icon and colour overrides — Wildly's orange
  header, Magely's per-spec colours), `unknownClassIcon`, `footerItems()` (data, not frames), config
  accessors (`alpha`, `locked`, `popoverSide`, `showClickHints`, `buffDuration` (r44), `groupMin` (r45), `groupReagentCount` (r52)), position/visibility storage
  (`getPos` returning `pos, whyNil`, `setPos`, `setVisible`), `onCloseDeferred(ui, manual)`, and `onLayout` /
  `onVisibility` / `onTick` / `onAppearance` for a companion pane such as Magely's cooldowns.
  Contracts:
  - **Frames are anonymous.** The library creates no globals; tests and addons reach frames
    through the ui object.
  - **Minimize is opt-in (`minimizable = true`, r31)** and session-only. `IsMinimized`
    reports the requested state; `main._minimized` records the applied layout. A combat
    request stores only the preference and optionally calls `onMinimizeDeferred`; the
    normal `OnCombatEnd` rebuild applies it. It never opens a closed window, overrides
    a queued close, or writes a hidden visibility preference. Routine opens and refreshes
    retain the preference. Restore rebuilds the current roster. The rows, footer and
    popover are hidden only outside combat, leaving the header and `+` control.
    **A preview requests the full layout (r41, #106):** `IsMinimized` answers false
    while `previewGroups` is set, and `self.minimized`, the live preference, is
    never written by a preview. A request during one only stores it: no rebuild,
    no `onMinimizeDeferred`. The first rebuild after `SetPreview(nil)` applies it.
    **The preview's title takes the hidden buttons' room (r42, #114):** a
    minimizable window's title is bounded on the right, leaving room for the close
    and minimize buttons. `SetPreview` hides both and moves that edge to the
    window's (`TitleRight`), so "<title> [Test]" stays on one line; leaving the
    preview gives the room back.
    **The preview shows above the Settings panel (r46, #131):** the live window and
    popover sit at `LOW` (#65), under bags and the Settings panel (`HIGH`), so a
    preview started from a host's Options page drew underneath it. `WindowStrata`
    answers `DIALOG` while `previewGroups` is set: `SetPreview` applies it at once and
    every rebuild applies it again, so the end gives `LOW` back at once and an older
    library's window takes it on its first rebuild. A preview has no secure action
    to protect (`SetPreview` disarms every button), and both writes run only out of
    combat (`SetPreview` refuses in combat, rebuilds wait for its end). Where the
    preview sits is still the window's saved position.
    **A preview never moves the live window (r50, #154):** both draw in one frame, and
    `AnchorEdge` converts an anchor by the size the frame has, so a preview's height used
    to put the live window hundreds of units off, in the saved position too. `SetPreview(n)`
    puts the live anchor, size and minimized layout aside (`ui.livePlace`), and
    `SetPreview(nil)` puts them back at once, before the host's `Close` or `ResetPosition`.
    `SavePosition` does nothing meanwhile. A window not yet placed, or reset during the
    preview, goes back to having no anchor, and the next rebuild places it at its own size.
    A `growDirection` changed during a preview converts in that rebuild too.
    The drag handle reports a stop even when `DragStart` refused the start, so `DragStop`
    saves only after a drag that ran (`ui.dragging`), and never a window with no anchor.
    Companion hosts must honor `IsMinimized()` in `onLayout` before opting in; existing
    visibility/tick contracts remain unchanged. Header position is normalized to a top
    anchor on layout transitions and minimized drag saves, so resizing preserves it.
  - **Every installed handler and delayed callback dispatches through the ui object**
    (`self._ui:Method()`), because handlers are installed once and a captured function would keep
    running the copy that installed it. Pool sizes: groups `8 + ceil(40 / bucketSize)`, rows
    `groups * #defs`, popover rows `max(5, bucketSize)` (player subgroups are never split).
  - **Combat: the window touches NOTHING.** Both frames parent secure buttons, which makes them
    protected, and the client refuses to hide, move, re-anchor, unclamp or stop a drag on one -
    silently, as an `ADDON_ACTION_BLOCKED` blamed on whichever addon's taint the call path carries.
    Parking the window offscreen, which this file did until r7, was blocked at the first call and
    never worked. So `Init` refuses, `Update` only refreshes visuals and remembers a show,
    handlers never write attributes, and `Close` (returns false), `ResetPosition` (false) and
    `DragStop` only record what the player asked for. `OnCombatEnd` does all of it, in that order.
    `Close` bumps a generation so a show queued earlier (`Open(delay)`) cannot reopen the window.
  - **Host hooks run in combat and receive `ui`.** `onVisibility`, `setVisible`,
    `onCloseDeferred`, `onMinimizeDeferred`, `onTick`, `onAppearance` and `setPos(nil)` all fire
    while the fight is on, and `ui:MainFrame()` hands out the protected frame with no guard of
    its own. A host must never hide, move, resize, rescale or re-anchor the main frame or the
    popover from a hook or a slash command: the client refuses them silently (on 70959: show,
    hide, `SetShown`, move, re-anchor, unclamp, resize, rescale, strata, frame level and
    `EnableMouse`; `SetAlpha` is allowed; Client Rules below), and the
    `ADDON_ACTION_BLOCKED` names whichever addon's taint the call path carries, which from a
    host's own hook is the host (Wildly #42 is that message from Wildly's pre-library window).
    Read from `MainFrame()` freely; what a host wants of the window it asks for through
    `ui:Close`, `ui:Open`, `ui:SetMinimized` and `ui:ResetPosition`, which remember the request
    in combat and carry it out in `OnCombatEnd`. The test stub records every state write to
    a protected frame in combat in `WoW.combatTouches` (r33 audit) so a host suite can assert the
    same rule on its own hooks.
  - **A deferred close is always reported** while the frame is still on screen, whoever asked
    for it: the X button, a slash command, or the addon's own automatic close (the group emptied,
    "show when solo" unticked mid-fight). The host gets `onCloseDeferred(ui, manual)`, and **what
    it says is the host's choice**. The library reports; the addon decides whether the player
    hears it. Staying silent when `manual` is false is a legitimate choice: a window that stays
    up through the fight is what a buffer wants (it shows who needs a rebuff), and it goes once
    combat ends. Answering the player's own X (`manual` true) is the case worth a line. It is said once per pending close **and kind**: the player's
    X after an automatic close in the same fight is answered too, and a manual explanation covers
    the rest of that fight. `manual` also decides whether the close is saved as the player's
    preference (`setVisible(false)`). Until r27 automatic closes said nothing (#45). An r26
    copy's latch, `true`, reads as manual. **A host that does speak for automatic closes should
    word the two kinds differently**: one that prints the same line for both prints it twice when
    the player clicks X after an automatic close in the same fight. That is deliberate: the click
    is answered, as it was before r27, and staying silent was the round-1 defect on #53. A host
    that ignores `manual == false` gets r26's behaviour, with one difference: if the window is
    wanted again mid-fight (a show queued in combat) and then closed again, the player's X is
    answered again in that fight, where r26 stayed silent. A show queued in combat (the
    window wanted again) clears the latch, so a close after it is explained again. Known limit:
    the explanation for an automatic close can be overtaken by such a show in the same fight,
    and then the window stays after combat.
  - **A show out of combat supersedes a close recorded in combat:** `Rebuild` clears
    `closePending` when it shows the window, so an `OnCombatEnd` handled late never hides a
    window that is logically open.
  - **Companion panes (#24, r27).** An addon's own frame under the window, like Magely's
    cooldowns, uses only the window's hooks (rules also in the UI section's header):
    - **non-secure, parented to UIParent, anchored to the window**. That is the shape measured
      free in combat (70009, Spotnick2/Magely#12). A child of the window was not measured, and
      would hide with it and take its alpha. (Protection spreads to a secure frame's
      *ancestors*, not its children, so "a child would be protected" is not the reason.)
    - **anchored, sized and scaled in `onLayout`**, which ends every out-of-combat rebuild. As
      UIParent's child the pane copies `main:GetScale()`, or its width is wrong on screen.
      `onLayout` does not run in combat.
    - **visibility follows `ui:IsVisible()`** through `onVisibility`: a close in combat hides the
      pane at once, while the window's frame waits for the fight's end. On the **first** show,
      `onVisibility(true)` arrives just before the first `onLayout`, so it finds no pane: guard
      for that.
    - **`onTick(ui, elapsed)`** is a refresh cadence on the window's half-second tick, in and out
      of combat, only while it is visible, restarting at 0 on every show (the footer's clock
      too). It runs **last** in the tick, so a host error cannot skip the window's own refresh.
      `elapsed` is visible time, not wall time: count cooldowns from `GetTime()`.
    - **`onAppearance(ui)`** runs when the look changes **outside** a rebuild (alpha or scale
      slider, spec change) and only after the first `onLayout`. A window this copy built starts
      at `laidOut = false`; only a window an older copy built (`laidOut == nil`) counts as laid
      out by being open. `visible` alone must never stand in: on the first show
      `onVisibility(true)` precedes `onLayout`, and a host may call `ApplyAppearance` from it.
      A rebuild calls `ApplyLook`
      directly and ends in `onLayout`, where the pane takes the look too.
    - Host callbacks are not wrapped in `pcall`: a throwing `onTick` is the host's script error,
      every half second, and the library does not hide it.
    `tests/test_companion.lua` builds one and runs every hook.
  - **`Open` coalesces**, like `ScheduleRefresh`: the events that open a window arrive in pairs
    (`RAID_ROSTER_UPDATE` with `GROUP_ROSTER_UPDATE`, `PLAYER_TALENT_UPDATE` with
    `SPELLS_CHANGED`) and each queued `Update` is a full rebuild. The earliest pending deadline
    wins, so a sooner request supersedes a later one rather than being dropped. A host cannot do
    this for itself: it would have to call `Update` directly and lose the generation check.
  - **The addon keeps policy:** events, slash commands, who the window opens for, and when.
- `Glass.lua` (the Glass section) — **the material is LibGlass-1.0**
  (github.com/Spotnick2/LibGlass, contract in its `CLAUDE.md`). Up to r25 this was a v1 copy
  with 14 textures of its own; there is no `Media/` here any more. **A material change is a
  LibGlass PR**, never a local patch. The window reaches it only through `GlassInst()`, at call
  time: one LibGlass instance per session, created on first use and kept on `lib.glass` across
  upgrades of this library (LibGlass migrates its own instances). `GlassState()` is **the one
  LibGlass rule** (registered AND its `ready` equal to its active MINOR; it answers
  `"glass-missing"`, `"glass-incomplete"` or nil). `GlassUsable()` is built on it and gates
  `GlassInst` and `lib.Status`; `lib:Refusal`, and so `lib:New`, read it directly. So a copy
  shipped without LibGlass, or one whose LibGlass threw mid-load, says so
  instead of failing somewhere obscure. The window uses `Apply`, `Mask`, `MEDIA`, `STYLE` and the
  regions `g.tint` / `g.rim` / `g.mask` / `g.shadow` / `g.top`, all in LibGlass's contract.
  `MEDIA` is LibGlass's, derived from the host addon that loaded the winning LibGlass copy.
  Colours passed to a glass bar's `SetStatusBarColor` must be plain (LibGlass's hook compares
  them). Panels an r25 copy built keep their v1 regions (opaque rim) until `/reload`: nothing
  repaints them, and `TintPanel` / `RimColour` only touch `g.tint` / `g.rim`, which both have.
  **Only building needs LibGlass**: a window already built keeps refreshing without it
  (`TintPanel` falls back to the tint alpha v1 and LibGlass r1 share), so one addon's packaging
  mistake cannot stop another addon's working window. `Init` checks LibGlass **before** assigning
  anything to `self`, because it returns early once `self.main` exists, and a window that threw
  halfway through building would otherwise stay half-built.
  - **Geometry is adopted too, not only looks.** Frames are built ONCE - `Init` returns early when
    `self.main` exists - so a window an older copy built reaches newer code with the previous
    sizes, fonts and icons while every position the newer code computes is measured against metrics
    those frames do not have. `Methods:AdoptLayout` brings them up: it runs before anything is
    placed, once per window (`main._layout`), and refuses in combat. Its parts are the `Style*`
    helpers, which are separate from the `Make*` builders precisely so both paths share them and
    stay idempotent. **A change to the metrics means bumping `LAYOUT` and covering it in
    `tests/test_versions.lua`, which builds a window from the previous tag's fixture and upgrades
    it in place.** Fresh construction passing proves nothing about this.
  - **Adoption is on demand, never at load.** A host upgrading in place hands the new code the OLD
    frames, already wearing an r16 backdrop or an r17 StatusBar fill. `Panel` and `Fill` clear
    what they find before they draw, and both refuse in combat, because the window's frames are
    protected. A texture created in the wrong place is not a cosmetic bug: **a child frame draws
    above its parent's regions whatever the draw layer says**, which is how the r17 fill washed
    every class icon green in game with a green suite behind it. Fills are drawn on the row.
  - **A mask small in BOTH directions must not be sliced.** A sliced `MaskTexture` on a ~20px
    square box makes the masked texture draw a fragment of its art in the top-left corner and
    nothing else; unsliced, the asset scales and is correct. It is not about being short — the same
    mask *sliced* is fine at 123x26 here and at 300x12 and 330x7 in GlassUnitFrames. Every failing
    case is small both ways; which axis decides has not been measured. Slice margins themselves are
    in texture pixels and **must match the generator** (`bar_mask` is 32px, radius 5, margins 8):
    scaling a margin down to fit a small box cuts through the corner arc, which is a second wrong
    thing that hid behind the first. `tests/test_ui_window.lua` walks
    every region the window builds and fails on a sliced mask narrower than the asset. Four other
    explanations for this were deployed as fixes first and none was it — the note in
    `PORTING-TBC-TO-FOREVER.md` records the method that ended it, which is worth more than the
    fact: when a rendering symptom has several plausible causes, **deploy a comparison, not a
    fix**. A window that draws the same widget five times is already a test rig.
  - **Geometry follows the material, not the other way round.** A row shorter than about twice the
    mask's 8px corner radius has its corners squeezed flat and reads as a painted rectangle again,
    which is what the first pass at `ROW_H = 15` looked like. Every string goes through `Style()`:
    a string left on a Blizzard template is one line in the wrong typeface with no shadow, and on
    a translucent panel a light letter lands on a light patch of the world. The tests check both,
    because neither is visible to any other assertion.
- **`def.groupScope`** — how far the GROUP form reaches: `"raid"` (the default) or `"party"`. On
  Forever every group buff measured covers the whole raid, which is not what Vanilla or TBC did and
  not what a window drawing one row per subgroup assumes. Declared by the host, because the tooltip
  that says so is a localized string and the only alternative is to assume — silently wrong the day
  a party-only group buff exists. A raid-wide def's left click aims across the whole roster
  (`ui:RaidPick`), and **what it casts is the host's choice since r44 (#123, the owner: "just mimic
  PallyPower")**: the UI host's optional `buffDuration()`, named after PallyPower's "Buff Duration"
  option, with its polarity and its default.
  - **Absent or false (the default): at will**, like PallyPower's auto button. The pick is
    `PickTarget` (missing first, then the least time left, in range first, never a covered member;
    the target may hold either form), so the click casts whenever anybody valid and uncovered
    exists, a reagent a click. That includes the aim wired for combat (rebuild, `PostClick`) and
    the hint, which names the cast. With nobody in range, `PickTarget`'s second pass still aims
    and the cast fails, as the hint says. Every host on r44 gets this before it exposes the option,
    an older host sharing the newest copy included.
  - **True: only when somebody needs it.** `Engine:PickRaidTarget` answers **nil once nobody
    needs it**, which is what stops eight subgroup rows spending eight reagents on one cast (#19).
  - **Solo, the left click is the single form** (r44, #123): `Engine:ClickSpells(def, solo)`
    answers the single form for both clicks when `solo` and the def has both forms, unless
    `GroupOutlasts(def)`. On one person the group form is the same buff for a reagent and twice
    the mana. The rebuild decides `ui.soloLayout = GetNumGroupMembers() == 0` once (GatherGroups'
    own test) and passes it everywhere the spell is chosen: the rows, the popover, its `PostClick`
    and its range dot. Such a row is an ordinary single-target row (no `_castMembers`). A host
    calling `ClickSpells(def)` gets the answer it always had. The end of a live rebuild redraws the
    hint under the mouse, since joining a group turns the click back into the group form.
    Leaving a group queues its rebuild 0.35 s later, so the out-of-combat click paths ask again
    (`ui:SoloNow()`: the layout's answer, or not in a group right now): the row's `PreClick`,
    `PostClick` and hint (`LeftChoice` since r45), and the popover's `PreClick` and `PostClick`. Only that
    direction is corrected: a click just after joining casts the stale single form, which costs
    nothing (Codex P2 on #124).
  - The option governs the raid-wide **left** click only. The right click always casts the least
    time left, a group-only def's included (it casts the group spell). `RespectsDuration` reads it
    at every pick: a host that changes it calls `ui:ScheduleRefresh()` for the wired aim.
  **What a group form reaches (`Engine:Reach(unit, def, spell)`, r48, #138).** The client has no
  range to a member for a raid-wide group form. It lands around the caster and takes no target
  (ImplicitTarget 56 in the 71542 tables), and `C_Spell.IsSpellInRange` answers **nil**, by name
  and by ID, with the single form beside it answering. Measured with `/fp steps gb reach`, run
  #862, 2026-12-19, a Priest and one party member in a dungeon:
  - through r47 every group-form range read UNKNOWN, so `GroupNeeders` counted nobody, the refresh
    and the upgrade never fired, and the popover's mark read "?" for everyone;
  - the Prayer, cast with no target, landed past the single form's range and missed a member
    farther away. **The reach in yards isn't measured:** instances give no distance, and the tables
    hold both a 40 yd range and a 100 yd radius;
  - `UnitIsVisible` was true for the member it missed, so it is no evidence of reach.
    `SpellHasRange` is true for both forms, and `UnitInRange` is secret.

  `Reach` is `API.SpellRange`, except that a raid-wide group form with no answer is `IN_RANGE` for
  a member the single form (30 yd) has in range. Past that it stays UNKNOWN, never OUT_RANGE. Ask
  it, not `API.SpellRange`, about any spell that may be a group form. The cost, accepted with
  Codex: a member past 30 yd isn't counted, refreshed or upgraded, and shows "?". `PickTarget`
  still falls back to ignoring range. The test stub answers nil for every group form unless a
  test's `WoW.range[unit]` table names it: before r48 it answered, which is why the tests were
  green.
  **Two exceptions under the option, at click time only (`atClick`).** Only the out-of-combat left
  `PreClick` and the hint that describes it pass it; the wired combat aim stays missing-only.
  - **The refresh (r44, #123):** a castable, uncovered member whose group form has under
    `REFRESH_SEC` (600 s, PallyPower's Greater Blessing cutoff; 240 s is its normal-blessing one)
    left, confirmed `IN_RANGE` by `Reach` (one out of reach would keep every row armed), on a
    **live** read. It is the GROUP form's time that counts, the one the cast renews: a member with
    both forms is judged on the group one, a single-only member on its own time, and a refused
    group-name read counts for nothing. It aims at the qualifying member with the least group form
    left, not at `PickTarget`'s pick, which reads the single form first (Codex P3 on #124). It is
    never wired, since no rebuild runs when a timer
    crosses it; the hovered hint is redrawn on the half-second tick out of combat for that reason.
  - **The upgrade (r43, #121):** `PickRaidTarget(members, def, st, atClick)` with
    `atClick` also arms when every castable, uncovered member who has the buff holds only its
    **single** form (a live read naming `def.sngl`, and a read of `def.grp` alone saying it is not
    there), **and the group form lasts longer** (`Engine:GroupOutlasts(def)`: the def declares
    `grpDuration`, above `duration`). Measured on Forever (the owner's tooltips, the 71346 spell
    tables): the two forms of Fortitude, Spirit, Intellect and the Mark last an hour each, and only
    Shadow Protection differs (600 s single, 1200 s Prayer), so only its defs declare it (Buffy,
    and Priestly in its own follow-up). Without the declaration a single-form holder simply counts
    as buffed: an upgrade there would spend a reagent and twice the mana for no time. The refresh
    does not depend on it. The upgrade aims at a member who supplied its evidence and whom the
    group spell is confirmed to reach (`Reach`), the least time left first; with
    none in reach it arms nothing (Codex P2 on #122). One group-form holder, a remembered read or an unrecognised name withholds it; a
    missing member arms it first, as before. After one cast its target holds the group form, so the
    offer ends on every row: one reagent at most. The rebuild and `PostClick` wire the combat aim
    with the missing-only rule, so an all-single roster enters a fight with the row unwired, never
    eight armed Prayers.
  - **The group form's threshold (r45, #126, a player's request):** the UI host's optional
    `groupMin()`, read at every decision (`ui:GroupMin()`). Absent: r44. `false` or `0`: **never**
    the group form. A number N: the group form only when **at least N members need it**. Below
    that, and under never, the left click casts the free single form. It applies only where the
    left click would be the group form (after the solo rule, so never also keeps Shadow
    Protection's single form), on a raid-wide row, with a known single form.
    - **Who needs it** (`Engine:GroupNeeders(members, def)`): each member counts once, on positive
      live evidence only: castable, `IN_RANGE` by `Reach`, a cover read **this call** saying no
      covering aura (`CoverOf`'s third return, `live`), the buff itself read live, and one of:
      missing; single-only when `GroupOutlasts`; a group form (or single-only form) under
      `REFRESH_SEC`. BLOCKED, UNKNOWN and remembered reads never count. It does not depend on
      `buffDuration`: reaching N only permits r44's decision, so under Buff Duration the row may
      still be quiet.
    - **One decision** (`ui:LeftForm`, then `ui:LeftChoice` for the target): the group form keeps
      r44's aim (`RaidPick`); the single form is a top-up inside the **clicked row's** own members.
      The rebuild, the row's `PreClick`, `PostClick` and the hint all use it. The row keeps its
      raid-wide list as `_raidList` whatever its form, so the threshold can flip either way
      between rebuilds; `_castMembers` keeps r44's meaning, and is the fallback for a row an r44
      copy built (Codex F6).
    - **Time and the popover:** time or range alone can flip the count. Out of combat the
      half-second tick redraws the hovered hint and, for an open popover, writes the anchor row's
      form to its header, its range dots and **every button's `spell1`** in one pass
      (`ui:SyncPopover`; a button's `PostClick` runs it too), so the header and the buttons agree
      when a fight starts (Codex F7). In combat nothing is rewired: the hint's title reads the
      row's wired `spell1`, a range dot its button's, and the popover's header names both forms
      when its buttons disagree.
  - **No reagent (r52, #159):** the UI host's optional `groupReagentCount(def)`: how many of the
    reagent the def's group form spends are in the bags. **Exactly 0**, where the left click would
    be the group form and the single is known: the single form (`ui:LeftForm`, after the solo rule
    and `groupMin`, whose second return says the reagent is why). `nil` is unknown or a group form
    that spends none, and changes nothing. An unreadable rank must answer `nil`, never 0. An
    unlearned single keeps the group form, and the client's own error.
    - A click out of combat decides for itself. What a fight inherits is rewired by `RefreshFooter`,
      which hosts call on `BAG_UPDATE` (directly, not from a delayed callback) and the ticker runs
      every 3 s. When a def runs out or is restocked (`ui:SyncReagents`) it rewires every row's left
      click and an open popover at once (`ui:WireLeftClicks`), since a fight may start within the
      0.35 s before the rebuild it also queues (Codex P2 on #162). Nothing is rewired in combat, so a
      group form wired with the last reagent fails after it's spent, and the hint says so.
- **`def.grpDuration`** (r43, #121) — the group form's duration in seconds, only when it differs
  from the single's `duration`; a number above 0 or nil, checked at `Engine.New`. Read by
  `GroupOutlasts`, which gates the upgrade above and the solo click below.
- **`def.coveredBy`** (r38, #95) — spell IDs of stronger auras the client refuses to cast this
  buff over ("A more powerful spell is already active": Might of Stormwind / Warchief's
  Blessing on Fortitude). Host data, like the def's own IDs. `RefreshSpells` resolves them to
  `def.coverNames` (no English fallback; a name resolved once is remembered; shared names count
  once) and adds them to the pass union. `Engine:CoverOf(unit, def)` answers the aura's name and
  remaining time, `false` (known none) or `nil` (reads closed, never looked). Rules:
  - `BuffRem` is **unchanged**: it answers about the buff itself. Nothing is learned from a
    covering aura's duration.
  - A covered member is never missing, never in `minR`, and **never picked**: `PickCandidate`
    skips them in all three branches (missing, shortest remaining, first valid), and
    `PickRaidTarget` does not count them. Returning `HAS` instead would have left the fallbacks
    free to pick them.
  - `GroupStat` adds `nCovered` and `byUnit[unit].covered` / `.coverRem`. A member not seen with
    the buff whose cover is `nil` is `UNKNOWN`, never `MISSING`. `allHave` counts covered
    members as fine, and `byUnit[unit].state` stays the buff's own (often `MISSING`), so **a
    host reading `byUnit` checks `covered` before `state`**.
  - Combat: last seen coverage carries forward (separate `coverCache`, pruned with the cache);
    a covering aura whose own clock runs out mid-fight stops covering. With two covering auras
    up, the longest-lasting one is the answer and the one remembered.
  - A def an older copy refreshed has `coveredBy` but no `coverNames`: `CoverOf` and
    `AuraEventIsRelevant` resolve them on first use, and the reads bypass the old pass union.
  - The popover shows the covering aura's time in `COLOUR.COVERED` and names it in the row's
    tooltip; the combat needs list puts covered members under their own heading. **A popover
    row's own click stays armed on a covered member**: it is the player's manual choice, and
    whether Prayer of Fortitude aimed at them bounces is unmeasured. Only automatic picks skip.
  - Which IDs, whether coverage applies inside raid instances (the buff "has no effect" there),
    and whether Prayer of Fortitude or other buffs bounce too are **unmeasured**: #95.
- **`def.snglRanks`, `def.grpRanks`** (r54, #169) — each form's ranks as `{ { spell ID, level }, ... }`,
  lowest first, or nil; checked at `Engine.New` (pairs of numbers, levels rising). Host data, from
  the client's SpellLevels. A click armed with the bare name casts the highest known rank, which
  the client refuses on a low-level member ("Target is too low level") without lowering it. Rules:
  - `Engine:SpellOn(unit, def, form)` is **the one place a form becomes what a button carries**: the
    name for the highest known rank, a lower rank's **spell ID** (single form only), or nil when none
    lands. Decide by name (`spell == def.grp`), and convert only when writing the attribute;
    `Engine:SpellLabel` turns an attribute back into a name and rank for display.
  - **A rank is never lowered on a guess.** No list, the client's top rank missing from the list, or
    a level that is secret, nil, 0 or -1: the bare name, as before. Ranks the player skipped don't
    count (`def.snglKnown` / `.grpKnown`, filled by `RefreshSpells`).
  - A member too low for the group rank is never its target, and doesn't count in `GroupNeeders`,
    `PickRaidTarget`. The credit of a raid-wide cast goes by the rank that was cast (its SUCCEEDED's
    spell ID in `grpRanks`), which from the spellbook can be a lower one. When only such members miss the buff, the
    left click is the single form on one of them (`LowMissing`), across the raid for a raid-wide def.
  - No known rank lands (`Engine:TooLow`): never picked, counted in `nLow` and `byUnit[unit].low` and
    in nothing else, and drawn as LOW / "too low level". Wearing the buff anyway, they are `HAS`.
  - A refusal (below) is of the rank **that member** would get. A cast an r39-r53 copy saw sent has
    no `ranks`: it is judged by the highest rank, as that copy did.
  - **Measured** (the owner, 2026-12-24): Arcane Intellect rank 5 (level 56) refused on a level 21,
    rank 3 (level 28) landed; a numeric ID in `spell` casts that rank (GlassRaidFrames
    `docs/FOREVER-PROBE.md`). **Unmeasured**: the limit itself (level + 10 is the classic rule),
    whether a raid-wide cast lands on a member too low for it, and what
    `C_Spell.GetSpellLevelLearned` answers, which is why it isn't used.
- **Refusal memory** (r39, #97) — for a blocker `coveredBy` can't describe: Camp Benefits
  (1229741) is one aura whose parts and values depend on the camp and the level, and the client
  exposes neither; and whether a world buff refuses Fortitude depends on the rank, which a
  name-matched cover can't say. **Opt-in per host**: it registers `ui:RefusalEvents()` on its own
  frame and forwards each one with all its arguments to `ui:RefusalEvent(event, ...)` (guard with
  `if ui.RefusalEvents`; forward `PLAYER_REGEN_*` and `PLAYER_ENTERING_WORLD` too, alongside the
  host's own handling, and from a vararg handler that no preview mode or early return skips). A
  host that forwards nothing learns nothing. Rules:
  - **The evidence** (measured, #97 runs #646/#518, build 71037): out of combat, in one frame,
    `UNIT_SPELLCAST_SENT("player", name, castGUID, spellID)`, then `UNIT_SPELLCAST_FAILED("player",
    castGUID, spellID)`, then `UI_ERROR_MESSAGE(57, SPELL_FAILED_AURA_BOUNCED)`. Type 57 is the
    generic `ERR_SPELL_FAILED_S` (also "Interrupted", "Can't do that while moving"), so **the
    message is the test**, compared with the client's own global. An out-of-range cast fails
    during the click with no SENT (error 402). `C_Spell.GetSpellInfo(name).spellID` is the rank a
    cast by that name sends (1245 for Fortitude at level 36, #516).
  - **What is learned is what the client reported, whoever started the cast.** No click is
    tracked: the window's row, an action bar and a macro all teach the same thing, because the
    record is SENT's, not a click's. Out of combat, a `SENT` from `"player"` whose spell ID is a
    rank of a def's single form (by `API.SpellName`), and whose target name resolves to **exactly
    one** roster member with a readable **GUID** (pets included, raid aliases of one GUID allowed;
    never the token fallback of `API.UnitKey`), waits by castGUID for its `FAILED`, which must
    carry the same rank, within `CAST_WINDOW` (1 s). The bounce error, which names no cast,
    counts only while exactly one failed cast waits for it. `SUCCEEDED` on a cast drops that
    member's record. Several casts can be in flight at once. Only the rank the window would
    cast on that member (`RankOn`) is stored: another rank from the spellbook teaches nothing and
    never overwrites a live record. Not learned: a secret, ambiguous or outside-the-group target, a match with no
    readable GUID, **a pet** (its name isn't unique, so an outside namesake can't be ruled out;
    pets still make a name ambiguous), a name the player's `target`, `mouseover` or `focus` shares
    with another GUID, another unit's cast, the group form, anything in combat (SENT's target can
    be secret, #646), an out-of-range cast (FAILED with no SENT). Three Codex rounds tried to tie a SENT to the window's click (both mouse edges, long
    holds, modifiers, cast-on-release) and each found a new hole; resolving the recipient from
    SENT itself made the click irrelevant, since the record is true whichever way it was cast.
  - **The record**: `Engine:RefusalOf(unit, def)` → `{ spellID, reason = "stronger-effect",
    retryAt }` or nil; `GroupStat` adds `byUnit[unit].refused` and `nRefused`. **No count or state
    changes**: `nMiss`, `allHave`, `state` and `CoverOf` still answer from the auras. Only the
    pick **PreClick makes out of combat** (and the click hint, which mirrors it) skips a refused
    member: `PickTarget(members, def, anyValid, st, useRefusals)`, in every branch, and only for a
    single-form cast. The aim wired between clicks (`Update`, `PostClick`) ignores refusals,
    because a click in combat uses it and combat forgets them: a row disarmed or aimed past a
    member would stay so all fight. The group form, `PickRaidTarget` and the popover's manual
    click are untouched. The popover row's tooltip says it was refused and for how long.
  - **30 s, never extended** by a second bounce of the same rank, and applied only to the rank it
    was learned from (a new rank is a fresh start, and a rank that can't be resolved applies
    nothing; `RefreshSpells` itself clears nothing). **Not** cleared when the buff is seen on the
    member: a top-up is refused too (run #520, a camp member with 29 min of Fortitude refused every
    refresh, and clearing on the buff sent every click back to them). Cleared early on a non-empty
    `removedAuraInstanceIDs` or `updatedAuraInstanceIDs`, or a full update, for that member
    (`AuraEventIsRelevant`); when they leave the roster (`PruneCache`, which the hosts call on
    roster updates); on combat entry and exit and a world transition (forwarded events). Not saved:
    `/reload` forgets. State is `engine.refusals`, made on first use, so an engine an older copy
    built works unchanged. A host calls `PruneCache` on `UNIT_PET` too, so a pet that left and
    came back starts afresh.
  - **Unmeasured**: Prayer of Fortitude on a refused member (level 48); how often a camp member's
    auras update, which would cut the 30 s short (`/fp steps gb memory` logs it).
- **The player's own cast as evidence** (r47, #130) — in combat every walk throws, so a member
  seen without a buff before the pull stayed MISS after the player buffed them (measured, #130:
  BuffyProbe `landed`, run #824, build 71542, Prayer of Fortitude in a 5-man; the cache kept
  `missing`, the row said 1 missing, and combat's end read HAS at once).
  - **The evidence**, measured in the same run: our own instant's `UNIT_SPELLCAST_SUCCEEDED`
    spell id and cast GUID read **plain in combat**; SENT names a friendly target plainly, a group
    spell's SENT has **no** target, and a hostile target is secret even out of combat.
  - **Who is credited comes from the client, never from a click.** Codex (plan, #130) found that a
    queued cast, the mouse edge that casts nothing and a second click each credit the wrong
    member. A readable own SUCCEEDED of a **raid-wide** def's `grp` credits every roster member of
    that def (`GatherGroups` + `MembersFor`, by GUID; no readable GUID, no credit), whoever started
    the cast. The single form, and a party-scoped `grp`, credit only the member SENT named
    (`ResolveTarget`), joined to its SUCCEEDED by cast GUID in `engine.castJoins` (same id, within
    `CAST_WINDOW`; FAILED and FAILED_QUIET drop it). An unreadable id, GUID or target teaches
    nothing. All of it runs in a pcall from `Engine:RefusalEvent`, in and out of combat.
  - **Apart from the refusals:** `castJoins` is not `R.casts`. Combat boundaries and
    `ClearRefusals()` leave it (a SENT before the pull joins its SUCCEEDED after), and no aura
    credit drops a refusal. `PLAYER_ENTERING_WORLD` clears it and `castSeen`.
  - **What it says:** `engine.castSeen[guid][def.id] = { stamp, dur, spell }` (made on first use;
    `cache` records keep their shape). `dur` is the learned duration of the spell cast, else the
    form's seed (`grpDuration` for the group form). While reads are BLOCKED and it runs,
    `BuffRem` answers **UNKNOWN with basis "cast"** for a `missing` record, a HAS whose clock ran
    out, or no record: **never HAS**, since a member out of reach got nothing. A remembered
    HAS that would outlast the cast is unchanged; a shorter one gives way to the cast (r51: a single
    click aims at the lowest HAS, so it kept going back to the member just rebuffed). Any live read
    drops the entry.
    `MemberState` keeps "cast" when the cover is unknown. Pickers and `GroupNeeders` are unchanged.
  - **The estimated timer** (r51, #155; the owner's choice over r47's "?"). Reads can stay refused
    **out of combat** for the rest of a dungeon: Mor Grayhoof (Lower Blackrock Spire, encounter 3761)
    sends `ENCOUNTER_START` and never `ENCOUNTER_END`, and the Encounter restriction then stays on
    until the group leaves (GlassPearls' LootBossProbe). No aura API answers in that state.
    - `BuffRem`'s `rem` is the time left from the cast. **UNKNOWN with `rem > 0` is the estimate**:
      no new state, so what counts as missing, `GroupNeeders`, `allHave` and `nUnknown` are unchanged.
      `PickTarget`'s top-up ranks it by its time among the HAS, but a castable member with no time at
      all (never read) goes before it (r52, #163), or every click would go back to the one just
      buffed. A remembered HAS that is the lowest still goes first. Read the state before the time. `GroupStat` adds `nEst` and `estR` (the lowest); `minR` stays what an
      aura said. The row shows the lower of the two, an estimate in `STATE_COLOUR.ESTIMATED`.
    - It can be wrong, so it's never drawn as a live time: in the reported run an enemy dispelled two
      of five members within three minutes.
    - **Who gets none:** a member offline, not visible (`UnitIsVisible` false; true proves nothing) or
      dead when the Prayer lands. A death ends the entry and a remembered buff alike (`ForgetDead`:
      they come off as the member dies, measured), leaving a remembered absence, but only a death the
      library sees. Range isn't asked (#138).
    - At its end the member reads as before the cast, and one never read becomes "expired" (`FinishCast`,
      also from `PruneCache`: an hour-long entry would otherwise be pruned before anyone read it).
      With the cover unreadable the state stays UNKNOWN and "expired" is the reason shown
      (`GroupStat`'s `nRanOut`).
    - The tooltips say "Estimated from your <spell>; auras can't be read now.", the row "N estimated
      from your cast". The combat needs list counts them on that line and not among those who need it.
  - **A remembered MISS is drawn apart**, in and out of combat. `GroupStat.nMissLive` counts misses
    read this pass (offline included). A row whose misses are all remembered or expired draws its
    count and "MISS" in `STATE_COLOUR.REMEMBERED`; one live miss and it is drawn as before. Out of
    combat the row tooltip says "Last known: auras can't be read now." (remembered absences and
    clocks that ran out alike) or "N missing now, M last known". It shows with click hints off
    too, and the tick redraws a hovered row's hint on both edges (`MissSplit` now, or
    `_lastKnownHint` from the last draw); with hints off and nothing left to say, the row releases
    a tooltip it owns. A popover MISS that isn't live is muted, and its tooltip (`PopRowTipKey`
    `remembered:` / `expired:` / `cast:<spell>`) says which. Either credit path needs a readable,
    nonempty cast GUID (Codex on PR #134). The combat needs list's marker follows each
    member's basis: "was missing", "ran out", or "MISS" for a live read.
  - **Dead, and revived since** (r53, #166; the owner couldn't tell who had died or needed a rebuff).
    - `GroupStat` splits the misses: `nNeed` (alive and connected), `nNeedNow` (of those, read this
      pass or revived), `nOffline`, and `nDead`, which counts every dead member not known to have the
      buff, one never read included. `byUnit[unit].life` is "dead", "revived" or nil. `nMiss`,
      `nMissLive` and `allHave` are unchanged. Feigning isn't dead (`IsDead`); covered stays covered.
    - **"revived"** (`Engine:LifeOf`): seen dead, alive now, nothing read since. The cache record
      keeps `died = true` beside `missing`; a live read of the living member replaces it. `BuffRem`
      still answers "remembered", but it's drawn in the bright `MISS` colour: their buffs came off
      as they died, so it isn't an old look. A death the library never saw stays muted.
    - The row's number is by colour: red alive (`nNeedNow`), muted alive but only remembered (the
      rest of `nNeed`), grey dead, white offline, in that order in the one `missCount` string. A second region would be missing on a row an older copy built.
      All dead: "DEAD" on a grey bar. A popover row says "DEAD", the combat list "dead"/"revived".
    - The hint names who the right click buffs, and is redrawn under a resting pointer when that
      changes (`_hintRight`). In combat the aim is what was wired at the pull, or since r55 whoever
      came back (below).
  - **The right click in combat goes to whoever died and came back** (r55, #166 item 5; the owner's
    option C). Section "Revived in combat" of `LibGroupBuffs.lua`; `tests/test_revived_click.lua`.
    - **How:** one hidden `SecureHandlerStateTemplate` header per window (`ui.revive`), made by the
      first rebuild, with a state driver per member. Its snippets write the row's `unit-revived`, and
      the wrapped OnClick answers the button name "revived", so the client casts `spell-revived` on it.
      **`unit2` and `spell2` are never touched.** Addon code still writes nothing in combat.
    - **Rules:** only the right click, unmodified, in combat, with the single form (never the group form a
      group-only character's right click casts). A member of the row's own group; two clicks per
      revival and row, since a click out of range or on the global cooldown casts nothing and no
      snippet can know; fewest clicks first, then first back. Dead again: off the list. Dead already at
      the pull and back during it counts: the aim wired then passed them over.
    - **The press picks and uses up one click, the release keeps that pick** (Codex on #168): a snippet
      can't tell which edge casts. Not by `ActionButtonUseKeyDown` either: Blizzard's
      `SecureActionButton_OnClick` can take a real mouse press on the release whatever it says. So a
      click let go off the row, or with a modifier down, stays used up though it may not have cast:
      one try too few, never a third cast. The press's member dead by the release: today's aim.
    - **Each member's own rank** (`Engine:SpellOn`, #169): the rebuild writes `lgb-spell-<unit>` on the
      row and the snippet copies it to `spell-revived`. A member too low for every rank isn't followed.
    - **Units are positions.** Any change of the group's size in combat (`lgb-group`, asked by a driver
      and again at the click) stops it until the next rebuild. A leave and a join between two polls
      isn't seen. A move to another subgroup doesn't stop it: the window's rows are as they were at the
      last rebuild and still list the member there, and they need the buff wherever they stand.
    - **Left out:** pets (unmeasured) and hunters (`UnitIsFeignDeath` isn't on the restricted list, so
      a feign could pass for a death and a revival; whether `[dead]` holds for one is unmeasured).
    - The combat tooltip reads `unit-revived`, so it names who the next click goes to.
    - Snippet bodies sit in header attributes and what's installed on frames only calls them: change
      a body, raise `REVIVE_REV`. A body can't contain `function` or a brace, comments included.
    - **Measured** (71619, a raid): the drivers and snippets see deaths and revivals in combat.
      **Not measured:** a snippet changing what a cast button does in combat, and a ghost. The
      stub's snippet scope and `_onstate` runs stand in for WowTestKit #156 and its #77 gap.
  - **Not covered:** a walk that sees some auras but quietly not ours under secrecy would answer a
    live NONE, which this can't help (cause B on #130). The `landed` run saw the walk throw
    instead. The original report's "still MISS after the fight" (Shadow Protection, BRS) didn't
    reproduce.
- `Engine:RefreshSpells` resolves names from IDs, and records **per form** how each was arrived at
  — `resolved` (the client answered), `remembered` (it did not, but an earlier refresh did) or
  `fallback` (never has: this is the host's English literal) or `unknown`. The fallback stays,
  because on an English client it is correct and on any other it simply never matches; what it
  hides is the failure, which is why `Engine:SpellReport()` exists. Never infer a failure by
  comparing a name to the literal: a locale that leaves a spell untranslated resolves to exactly
  that string.
  `SpellReport().unresolved` counts only `fallback`; `unknown` forms are counted apart in
  `SpellReport().unknown` (r34), so a host can report them as "of unknown origin" instead of
  hiding them inside a clean count.
  `unknown` is the upgrade case, and the reason `Engine.New` stamps every def it accepts: a def
  reaching `RefreshSpells` **unstamped** was built by a copy older than r16, so the name in it may
  already be one the client gave that copy. Reporting it as the host's English literal would call
  a correctly localized addon broken. Unstamped is not the same as never-resolved, and only
  stamping at creation lets the two be told apart.
- `Visibility.lua` — `lib.Visibility.New(spec)`: **when the window opens itself, and when it must
  not.** The addon still owns its events, its slash commands and its class; it reports what changed
  (`Login`, `ReadyCheck`, `GroupJoined`, `RosterChanged`, `SoloToggled`, `ContentChanged`) and this
  decides whether that warrants opening, closing or refreshing.
  - **This is the exception to "the addon keeps policy", and it was earned.** Three near
    line-for-line copies produced five defects — a roster after login counting as a join, a settings
    change reopening a deliberate close, a solo toggle dropped in combat, and two more — each found
    in one addon, fixed there, and left standing in the others (#22).
  - **Preference is not visibility.** `getPreference` is the saved "the player wants this window"
    (true / false / **nil for never said**); `ui:IsVisible()` is whether it is logically open now.
    They disagree constantly: in combat the frame can still be on screen after a close, and a window
    that closed itself for want of rows never wrote false — which is exactly what lets
    `ContentChanged` reopen one and not the other. **Never cache the preference**: the close button
    and the addon's slash commands change it without passing through here.
  - **`ContentChanged` is one method on purpose.** A setting, a spell learned, a tank appearing, an
    aura landing — the decision is identical, and splitting it is what left a copy of `WantsOpen` in
    each host's handlers. Whether the notification is *meaningful* stays with the host: Magely does
    not report an aura in combat, because an aura cannot be read then.
  - `lastGroupSize` is **nil until a roster is seen**, and a join is a 0-to-n change where the 0 was
    observed. Only `Login` resets it — an upgrade must not, or a session that has watched a roster
    forgets it. Test upgrades with an object that has already observed one.
- `Settings` — whether saved settings came back is decided by **the marker's own build**, not by
  any constant. The marker records the build it was written on; a build only changes when the
  client is patched, and applying a patch requires a full exit, so a marker returning under a
  *different* build cannot be the client's in-process cache. Same build says nothing — that is
  what a relog to character select looks like, and no clock helps, since `GetTime` here is system
  uptime and does not reset across a restart. Once a restart has proven loading, the marker
  latches `loads` and carries it while it keeps coming back, so later patches on a healthy client
  say nothing. A regression drops the marker, and the latch with it, so the next fix is announced
  again. Each scope names its own marker's build. `svBrokenSince` / `svBrokenOnBuild` are
  accepted and **unused**; hosts may drop them.
- `Assign` (r37, #92) — **raid buff assignments**, shared by every host on the client and every
  client in the group. The design and its review are the section's header comment; the rules
  that bite:
  - **The slot table (`SLOTS`) is protocol data, identical in every copy.** It is not addon
    policy: a standalone Priestly has to draw and edit a mage's slot. A host's def opts in with
    `assign = "owner" | "targets"`, matched by `assignSlot or snglID`. `assignOnly` defs have no
    row without targets.
  - **`lib.assign` is the client's state.** The functions in `lib.AssignImpl` take the client as
    their first argument and reach the game only through `c.env` (default: the real API), which
    is how `tests/test_assign.lua` runs 40 clients on a simulated channel. Every frame script,
    timer and menu callback calls `lib.AssignImpl.<name>` when it runs.
  - **The one exception to "events are the host's policy":** one anonymous comms frame, created
    by the first host's `GB.Assignments`. Its events are registered through that instance, so a
    refusal reaches its reporter. Host callbacks (`onChanged`) are wrapped in `pcall` here,
    unlike the window's: one host's error must not stop another's, and the error goes to that
    host's `report(text, "assign")`.
  - **Records order totally** by `(ver, writer, value)`, and clears are records: never "fix" a
    divergence by deleting a record. `ver` is `max(GetServerTime() * VER_SCALE, current + 1)`
    with `VER_SCALE` 1000, so a burst stays inside its second and any edit in a later second
    (after a `/reload`) beats it, with no sync step. Don't go back to plain seconds or add
    a "rebase" of pre-sync edits: two #93 reviews showed a rebase overwriting a later edit.
    On receipt it must be a plain decimal integer at most a day (`VER_AHEAD`) past the
    server clock, so the next edit can always beat it.
  - **Liveness:** an owner counts while in the roster, online (`UNIT_CONNECTION` refreshes
    it) and heard within `PEER_TTL`. A peer's age stands still while chat is locked down
    (`AI.LockClock`, sampled on `ADDON_RESTRICTION_STATE_CHANGED`, combat and every check).
    During that event's dispatch `InChatMessagingLockdown()` still says false ("Activating"),
    so the event's own state for the Chat type (5) is kept in `c.chatRestricted`.
  - **Measured transport limits are load-bearing:** a throttled send is dropped (result 3), so
    an entry leaves the queue only on success. A 256th byte is cut silently, so an edit that
    would not fit is refused before it is applied. Raid instances, boss fights and
    INSTANCE_CHAT are not measured yet (Buffy's in-game check).
  - **The engine seam:** `ActiveDefs` asks `assignments:RowRule(def)` ("force", "hide" or nil
    for the old rule) after the spell gate. `MembersFor` uses `assignments:TargetNames(def)`,
    which **bypasses** the host's `membersFor`. Preview skips `assignOnly` defs.
- Planned, not yet present: the options-panel widgets (`SafeFrame`, `MakeCheckButton`, tabs).
- `LibStub/` — bundled, unmodified, public domain.
- `tests/` — Lua 5.1, no game client. Two files are also used by consumers, `dofile`d from their
  library checkout (neither is shipped):
  - `tests/config_scan.lua` — fails their run on a write to their SavedVariables outside a
    `config-owner` region.
  - `tests/wow_stubs.lua` — the stub itself, on WowTestKit (Testing, below). A host sets
    `WoW.SetPlayerDefaults` (it is not a priest), `WoW.allowGlobal(...)` for its own globals, and
    defines any API only it calls. Both work after the file has run, which is the only order a
    host has. Keeping a copy is what let Priestly's drift out of the combat refusal model, so
    every refusal measured here is measured once. `tests/test_stub.lua` is that contract: the
    seam and the returns hosts read. The file starts with `dofile("tests/kit.lua")` relative to
    the current directory, so a host runs it on **its own** `tests/kit.lua` and `kit.pin` (its kit
    commit and build, never this library's). A repo with no `tests/kit.pin` is refused with the
    reason: every host is on the kit (Priestly, Wildly, Magely, Buffy and ForeverCombatAssistant,
    tests only), so the frozen pre-kit stub was deleted, and a new host adopts the kit first.
    `WoW.build`'s default is the **installed client's** build (`.build.info` in the World of
    Warcraft root names it without launching the game), never a host's `measuredOnBuild`.
    A new build with the same Interface leaves it alone. Bump it at an Interface bump, or when a
    test needs a build the diff changed, and move the date in `GetBuildInfo` with it. Take the date from the build-date string embedded in the client
    executable (`_classic_beta_/WowB.exe`), which the API dump's header repeats. Don't use the
    file's modified time: it is when the patch was applied, and for 70009 it is a day later.
- `.pkgmeta` — **not for publishing** (the library never is): its `ignore` list decides what the
  packager copies into each consuming addon's `Libs/LibGroupBuffs-1.0`. Only runtime files and
  `LICENSE` ship. `tests/test_packaging.lua` checks nothing the XML loads (following `<Include>`) is
  ignored, and that every file `git ls-files` lists is either loaded, `LICENSE`, or ignored — so a
  new file that is not runtime code fails the suite until it gets an entry here. **CurseForge's
  packager does not apply this list** (Priestly #53), so each consumer repeats the non-dot entries
  under `Libs/LibGroupBuffs-1.0/` in its own `.pkgmeta`. It also checks that every texture the code
  names exists in the LibGlass checkout's `Media/`, and that no texture is tracked here again.

## Library Rules

- **Never print, and never let a failure be silent either.** A library has no business writing to
  somebody else's chat frame, so it hands failures to the consumer to report. Where ignoring the
  return value would silently lose one, take the consumer's reporter and refuse to run without it:
  `API.RegisterEventsReported(frame, owner, report, ...)` errors if `report` is not a function, and
  records failures per consumer in `API.eventFailuresByOwner[owner]`. `API.RegisterEvents` stays for
  consumers pinned to an older tag.
- **No globals** beyond what LibStub requires — including frame names: `UI.lua` creates its frames
  anonymous, and `test_ui_window` fails if building the window adds a global. No `_G` injection: defining a real `GetItemInfo`
  changes capability detection for every other addon on the machine.
- **No addon-specific behaviour.** Anything that differs between Priestly, Wildly and Magely
  belongs in the addon or behind a host callback, not in a branch here.
- **Class rules live in Buffy's `Family/`, never here** (the family's decision record,
  [Buffy `docs/FAMILY.md`](https://github.com/Spotnick2/Buffy/blob/main/docs/FAMILY.md), Buffy #85).
  - **This library owns:** the compat API, aura reads, the buff engine, secure click mapping, the
    window, popovers, preview, the visibility controller and settings write mechanics.
  - **It never knows:** a class's buff rules or an addon's saved data. Buff definitions, defaults,
    targeting, instance lists, reagents and spec appearance are written once in Buffy's `Family/`
    and copied byte for byte into each standalone at a pinned Buffy commit. Class tokens appear
    here only to draw the roster (a pet's icon from its owner, the preview's members).
  - **The one exception is the assignment slot table** (`SLOTS`, `lib.ASSIGN_SLOTS`): protocol
    data, identical in every copy (see `Assign` below). A standalone Priestly has to draw and edit
    a mage's slot even though it has no Mage recipe, so the table stays here and never moves into
    a recipe, where each host could end up with its own set of valid slots.
  - **No class code moves in here** just because the four hosts duplicate it: the library stays
    class-agnostic.
- **`lib.API`'s shared state is this library's to keep correct.** Each addon gets its own `Family/`
  recipes (separate closures, even at different revisions), but every installed host shares one
  LibStub copy. So `lib.API` and what it records are shared by Buffy and a standalone loaded
  together: `API.rankUnreadable` (keyed by spell name, written by whichever engine refreshes),
  `API.eventFailures` and `API.eventFailuresByOwner`. Recipes look API functions up at call time.
  - **Keep the state correct for two hosts at once:** for example, `Engine:SpellReport` reports
    only its own engine's spells from `rankUnreadable`.
  - **Coverage:** per part with synthetic hosts (`tests/test_engine_buffs.lua` for
    `SpellReport`'s filter, `tests/test_compat.lua` and `tests/test_versions.lua` for
    `rankUnreadable` and the per-owner event failures), and with two real hosts in the host CI's
    coexistence smoke (`tests/coexist.lua`, below): Buffy and each matching standalone in one
    client, both load orders, checking the shared record, each report's filter and each owner's
    event failures.
- **Version bumps:** raise the one `MINOR` in `LibGroupBuffs.lua` whenever behaviour changes, in
  the same PR, so an older embedded copy loses to a newer one, and tag the merge `r<MINOR>` for
  consumers to pin. `LibStub:NewLibrary` returns nil when an equal or newer copy already loaded.
  `tests/test_versions.lua` checks the literal appears exactly once and `lib.ready = MINOR` is the
  last line.
- **An upgrade reuses the existing tables.** A newer copy loading after an older one gets the same
  `lib` and `lib.API`, so write `X = X or {}` for anything holding state (see `eventFailures`), and
  never replace a table other code may have taken a reference to. `tests/test_versions.lua` checks
  equal-after-equal, older-after-newer and newer-after-older against the real released source in
  `tests/fixtures/`: `<File>-rN.lua` per file up to r25 (the last multi-file release), and from
  r26 on **one fixture per release**, `LibGroupBuffs-rN.lua`. When a tag goes out, freeze it there
  for the next MINOR's upgrade test (`git show rN:LibGroupBuffs.lua`); `test_versions` finds the
  single-file fixtures itself, counting up from r26. While the source still declares the newest
  one's MINOR, `test_versions` requires it to equal the fixture, so a behaviour change
  merged without a bump fails rather than shipping as a second, different `rN`; never synthesise the older copy from the current source,
  since it would already contain what the upgrade must add. (A synthetic NEWER copy - the current
  source with MINOR+1 - is right for testing what an upgrade does to this copy's objects.) Objects
  handed to consumers hold a shared metatable whose methods table is assigned in place, so an
  upgrade reaches objects an older copy created.
- **A copy that throws partway leaves `NewLibrary` already counting its MINOR**, with the older
  copy's functions and marker still on the shared table. So `lib.ready` is the last line, and every
  entry point compares it with the active MINOR - **equal**, never merely set. Released r2-r25
  copies keep their own per-file guards (`lib.<file>Minor`, `lib.fileMinors.<File>`), which still
  reject them correctly when they load after a newer copy.

## Client Rules (measured, not inferred)

- **Three sources, three questions.** The dump (`C:/Projects/WoW/References/Forever/api/forever-api-<build>.md`)
  says what **exists**. A probe in game says what **works**. And `C:/Projects/WoW/wow-ui-source` —
  Blizzard's shipped Interface code for this exact build, with `version.txt` naming it — says what
  the client's **own UI does and depends on**. That third one closes the gap behind "a function in
  the dump is not a working function": if the shipped UI registers an event and acts on it, it
  fires (`GROUP_JOINED` was settled that way). It also explains a dump *miss* that is not an
  absence — `SetBackdropColor` is FrameXML Lua, not the C API. It settles nothing below Lua: a mask
  that renders as a fragment is a renderer question, and only a screenshot answers those.

Full notes in the consuming addon's `docs/FOREVER-PROBE.md`. The ones that bite:

- **Aura reads throw in combat, for every unit** — not just the player. `GetAuraDataBySpellName`
  does *not* throw; it returns nil, which is indistinguishable from "not buffed". Only the index
  walk makes the block visible.
- **A secret value throws when COMPARED or TRUTH-TESTED, not only when read.**
  `if updateInfo.isFullUpdate then` raises. Guarding a field read and testing the result one line
  later is not enough — every touch of client data in combat belongs *inside* the same `pcall`.
- **`GetMoney` can be a secret number** (porting guide, "Secret values"), and `type()` still says
  "number". `API.Money` answers nil for one (r49, #144): unknown, so a host must not buy on it.
- **What a host's restock reads** (r49, #144). The library supplies facts; the buyer, the planner and
  any purchase policy stay in the host.
  - `API.BagRoom(itemID)` returns `partial, empty, stackSize`, or nil when unreadable. The empty
    slots are shared by every item, so a host buying two items spends them once. `API.ItemRoom` is
    their sum for one item (0 when unreadable), so two items' `ItemRoom` can count the same slot.
  - `API.MerchantItemMaxStack(index)` is the most one `API.BuyMerchantItem` call may ask for, or
    nil. Measured on 71542 (Buffy `docs/ACCEPTANCE.md`, #130): one call over it buys nothing
    ("Internal Bag Error"), and several calls of up to it in one visit all deliver.
- **`C_Spell.GetSpellInfo(name)` resolves only spells the player knows.** By ID it always works.
  Resolve names *from* IDs, never the reverse.
- **By ID it works at login too, even from a cold cache**, and `C_Spell.IsSpellDataCached` is not
  a "no name yet" signal. After a full relaunch all 13 consumers' buff IDs had names at file
  scope, `PLAYER_LOGIN` and `PLAYER_ENTERING_WORLD`, while the flag read false for 12 of them
  (`/fp steps gb spells`, 70959, enUS, #74). So `RefreshSpells` needs no data request (the r33
  audit's C1). Another language is unmeasured (Magely#48). Porting guide §3, "Spell names
  resolve at login".
- **What a protected frame refuses in combat, measured** (`/fp steps gb sweep`, 70959, #74; one
  `ADDON_ACTION_BLOCKED` per refusal). On the window, which parents secure buttons, the client
  refuses `SetScale`, `SetWidth`, `SetHeight`, `SetSize`, `SetFrameStrata`, `SetFrameLevel`,
  `SetShown`, `EnableMouse`, `Hide`, `Show`, `ClearAllPoints`, `SetPoint` and
  `SetClampedToScreen`. On a secure row it refuses `SetAttribute` and `SetWidth`. It **allows**
  `SetAlpha`, any region's show and hide, and LibGlass `SetWash`. `SetParent` is unmeasured. The
  stub refuses exactly the measured list, plus `SetParent` as a strict guess. Porting guide §3,
  "Secure click-casting works".
- **`UnitName` returns only the first name** for anyone but the player: characters have surnames,
  and the surname arrives where the realm normally sits. Use `API.UnitDisplayName`.
- **`GetInstanceInfo` returns the continent outdoors**, not an empty string.
- **`MouseIsOver` is gone.** Frames carry `:IsMouseOver()`.
- **`GameTooltip` has no item-setting method at all** — no `SetItemByID`, `SetHyperlink`,
  `SetBagItem` or `SetInventoryItem`. Build item tooltips from `API.ItemInfo`.
- **Register secure buff buttons for both mouse edges** (`API.ClickEdges`). The client's secure
  handler acts on exactly one of them, chosen by `ActionButtonUseKeyDown`, so both is one cast; one
  edge is a dead button for anyone whose client acts on release. Never set `typerelease` on such a
  button: that path would cast a second time.
- **`RegisterEvent` throws on an unknown event name**, and is declared to return
  `registered:bool`, so a `false` return is a refusal too. `API.RegisterEvents` treats both as
  failures, and rejects a nil or empty name before registering anything.
- **Nothing an addon writes survives a real restart** — account-wide or per-character
  SavedVariables, or addon CVars. An earlier note here said per-character storage works; it does
  not. `/reload` keeps the client running, so it can prove something is broken, never that it works.
  The library holds no saved state of its own.
- Lua 5.1: `0` is truthy, so `x or default` does not guard a numeric that can be 0.

## Testing

```powershell
pwsh tests/run.ps1
```

**LibGlass comes from a checkout:** `$env:LIBGLASS`, else `..\LibGlass`. `tests/run.ps1` warns
when it is not at the ref in `tests/libglass-ref.txt`, which is what CI fetches; the harness passes
`(host, ns)` to every chunk as the client does (`H.HOST`, "Priestly"). Tests of LibGlass being
absent or half-loaded load it themselves (`freshLibStub(true)` in `test_versions.lua`).

The test scaffolding is WowTestKit (`C:\Projects\WoW\WowTestKit`; its README is the reference)
at the commit and client build `tests\kit.pin` names. `tests\run.ps1` puts that commit in
`%LOCALAPPDATA%\WowTestKit\<sha>` and hands off to the kit's runner; CI fetches it with
`tests\fetch_kit.sh`. `tests\kit.lua`, `kit.ps1` and `fetch_kit.sh` are the kit's bootstrap
copies: never edit them here. A kit need is an issue on the kit, worked around in
`tests\wow_stubs.lua` with a `-- WowTestKit #N:` comment meanwhile. The stub runs under each
**host's** pin, not this repo's, so when the kit takes a workaround over, the stub uses the kit's
version where the kit has it and keeps its own as a fallback (still under its `-- WowTestKit #N:`
comment) until every host's pin is past that kit commit; then a follow-up drops the fallbacks.
Run the hosts' suites against the branch (on their pins) and this suite on the old pin too.
`tests\run.ps1 -KitDev`
runs against the `..\WowTestKit` working copy instead of the pin. The kit's build (`build=` in
the pin) is which API lists the methods and events are checked against; `WoW.build`, what
`GetBuildInfo` reports, is the stub's own (above). `tests/test_methods.lua` checks every widget
method the library calls exists on that type in the build (`Kit.checkMethods`), and
`test_probe.lua` does the same for the probe.

`tests/wow_stubs.lua` is an **allowlist**: it fails the run on the read of any global it does not
define. That only works if it also models the client's absences and shapes honestly — a stub more
forgiving than the client lets broken code pass a green suite, which is how a call to the removed
`MouseIsOver` shipped once. Before stubbing a new global, confirm it exists in the newest
`C:/Projects/WoW/References/Forever/api/forever-api-<build>.md`, and stub it with the client's exact signature.

Strict globals only catch what actually runs, so every script handler the library installs needs a
test that executes it.

**Methods are strict too, since #34.** A widget answers a PascalCase key the pinned build lacks on
its type with nil, so the call fails where it is made, not a silent no-op — the no-op is how a call
to `GameTooltip:SetItemByID`, which this client does not have at all, passed a green suite and
failed only in game. A method the build has reads as one (doing nothing unless the kit or the stub
models it); a method Blizzard adds in Lua (BackdropTemplateMixin's) is `Kit.allowMethods` with its
file. `WoW.allowMethod` is the host's escape hatch, for methods you have checked, not for quieting
a failure: `Kit.checkMethods` still fails a method the build lacks.

A key that is **not** PascalCase reads nil, because it is the addon's own field and an unset field
is nil. That matters more than it sounds: while the stub handed back a callable, `if not f.iconEdge`
was false under test and true in the client, so guards had to be written `type(f.iconEdge) ~=
"table"` to work at all, and four assertions written in one afternoon could not fail. PascalCase
members a Blizzard template would have created (`Left`, `Text`, `Low`, `High`) read nil for the same
reason — `Tools/PriestlyProbe` decides whether a template applied by asking whether `frame.Left` is
nil, and the catch-all answered yes every time.

`tests/harness.lua` loads LibGlass, then exactly what `LibGroupBuffs-1.0.xml` lists, in order,
and fails on anything missing — the same way the client would. `tests/test_versions.lua` loads the
library in three orders to check an upgrade keeps table identity and state, and covers `lib:New`
instances across an upgrade (held functions run the newer code exactly once, a newer copy only
adds, a copy throwing mid-load is refused). `tests/test_new.lua` covers the entry point itself.
Mutation-test changes to either: capture an impl function, share a per-owner registry, replace
`lib.shared` or `lib.impl`, drop the `ready` or LibGlass check - each must turn a test red.

`tests/test_ui_clicks.lua` and `test_ui_window.lua` cover the window: every handler it installs is
executed and its effect asserted (the stub records text, textures, anchors, tooltips, and every
`SetAttribute` made while `WoW.inCombat`, in `WoW.combatWrites`). A new handler needs a test that
runs it.

`tests/test_engine_buffs.lua` and `test_engine_rows.lua` are Priestly's engine tests ported with
the same scenarios and expectations (`H.PriestEngine` builds a Priestly-shaped host), plus hosts
shaped like Wildly (a single-only, tank-filtered Thorns) and Magely (two optional buffs) — the
seams exist for them, so test them there.

`Settings.lua` is used by addons that also run their own copy of the load-check tests; when you
change it, run the Priestly suite too (below) — its `test_config_seam.lua` checks the same
behaviour through Priestly's wrappers.

### Validate through a consumer before tagging

The library's own tests cover each contract. Run the pilot's suite against your working copy
before tagging. Priestly's suite exercises the library more than any other (every aura read,
click and tooltip), so run it too:

```powershell
pwsh ..\Buffy\tests\run.ps1           # the pilot; reads this checkout as ../LibGroupBuffs
pwsh ..\Priestly\tests\run.ps1        # the widest coverage
```

Priestly's first line names the library revision it ran against. `pwsh ..\Buffy\Tools\deploy.ps1`
puts the same working copy into the game for the pilot's in-game check.

### The host CI (`.github/workflows/hosts.yml`, #107)

Every PR and push also runs the four real hosts' suites against the candidate. The hosts are
listed in `tests/consumers.txt`, each at one reviewed commit (`name repo commit classes`). Bumping a
host is a one-line PR here. `tests/test_consumers.lua` requires exactly Buffy, Priestly, Magely and
Wildly.

**Buffy's Family drift report reads that file too, so keep its format** (Buffy
`Tools/family/drift.py`, Buffy #89; run weekly, by hand, and when Buffy's family code changes). Its
part 1 reads `tests/consumers.txt` on this repo's main and says how far each host commit is behind
that host's main. Being behind never fails it. Buffy's `Tools/family/reviewed.json` records the
LibGroupBuffs main it last compared, so any later commit here, a host bump included, shows there as
a move until Buffy records a new snapshot. Nothing needs doing here for that. The procedure is in
Buffy's `docs/FAMILY.md`, "The family manifest".

Each leg checks the host out at its commit, fetches LibGlass and the kit with **the host's own**
`fetch_external.sh` and `fetch_kit.sh` (its pins, never this repo's), and runs every host
`tests/test_*.lua` twice through `tests/hosts.sh`: against the candidate (a PR's merge commit) and
against the library's base. Only `LIBGROUPBUFFS` differs. `tests/hosts_compare.lua` gives each
file one outcome from its exit status and last line (PASS, SKIP, ASSERT or BROKEN) and fails the
leg only on what the candidate made worse:
- a BROKEN file;
- a skip where the base completed;
- a failure the base did not have, or that occurs more often than on the base;
- assertions failing over a broken base.

Failures already on the base are reported as baseline, not blocking. Today that is
`test_config_seam.lua` in Priestly, Magely and Wildly: the build-watch tests r40 retired.
`tests/test_hosts_compare.lua` covers every case. The same run locally, from Git Bash:

```bash
LUA=".../lua.exe" LUAC=".../luac.exe" LIBGLASS=<host's LibGlass pin> WOWTESTKIT=<host's kit pin> \
  bash tests/hosts.sh Priestly <host checkout> . <base library worktree> <out dir>
```

It is offline only: the private probe tests are skipped (and listed), and the pilot's in-game
check stays manual.

**The coexistence smoke.** Each standalone's leg (Priestly, Magely, Wildly) then runs
`tests/coexist.sh`: the standalone and Buffy, at their manifest commits, in **one** mock client,
the way a player running both has them. The standalone keeps the library tag its `.pkgmeta` pins,
loaded from `tests/fixtures/LibGroupBuffs-<tag>.lua`, and Buffy carries the candidate, so the
client runs mixed copies. Both load orders run, each in its own process from the standalone's
root (its kit, its stub, plus Buffy's globals): in `standalone-first` the standalone's instance,
engine and UI object are made by the old copy before the candidate upgrades them, and in
`buffy-first` both register through the candidate. The frames are built at `PLAYER_LOGIN`, after
every addon has loaded, so by the newest copy, as in the client; a window an older copy built
is `tests/test_ui_window.lua`'s case. `tests/coexist.lua` checks:
- one library: the newest copy runs, both instances are the ones in `lib.instances`, and both
  see one `lib.API`;
- materials: Buffy's own, the standalone's the library default, two windows, and which material's
  `Apply` drew each main panel (both hosts use the Clean preset, so textures can't tell);
- `lib.API`'s shared state: each owner's event failures, one `rankUnreadable` record both
  reports name and both drop, and a foreign spell neither report names;
- the windows: one's preview, minimize and close leave the other's rows alone; the standalone's
  preview over its minimized window shows it whole and gives the minimized layout back; a
  minimize asked in combat lands after combat without touching a protected frame;
- a vendor visit (#149), under the owner's rule "Buffy always" (Buffy #130): with both restocking,
  the reagent is bought once, by Buffy, and reopening the vendor before it arrives buys nothing
  more; with Buffy's restocking off, or the client unable to say whether Buffy is loaded, the
  standalone buys nothing. A control visit, with Buffy reported not loaded, shows the standalone
  would have bought;
- no error went to the client's error handler, where a host sends one from its settings page.

A third run, `standalone-only`, never loads Buffy and does only the vendor visit: the standalone
buys for itself, once.

There is no base to compare with: every check must pass. It reads each host's one test seam
(`Buffy.ui`, `.engine`, `.GB`, `.Material()`; `<Host>._test.ui`, `._test.engine`, `<Host>.GB`),
plus `<Host>_SetConfig`, `Buffy.SetConfig` and `Buffy.class.restock` for the vendor visit,
and stops naming the field when a host renames it. **Bumping a standalone to a new library tag
needs that tag's fixture first** (the release's step 4); without it the leg fails as an
infrastructure error. Locally:

```bash
LUA=".../lua.exe" LIBGLASS=<standalone's LibGlass pin> WOWTESTKIT=<standalone's kit pin> \
  BUFFY_LIBGLASS=<Buffy's LibGlass pin> bash tests/coexist.sh Priestly <standalone> <Buffy> . <out dir>
```

## Workflow

Issues and pull requests, same as the addons: open an issue, branch, PR referencing it, review
before merge. Any behaviour change here lands in three addons at once, so it deserves more care than
a change in one of them, not less.

For a separate architecture or risk consult, the `codex-consult` skill
(`.claude/skills/codex-consult`) can run Codex headlessly. `$wow-addon-review` remains authoritative
for the WoW code-review method and verdict.

## Releasing

Consumers pin a tag, so nothing reaches them until one exists. The checklist is
`EMBEDDED-LIBRARIES.md` §9:

1. Raise `MINOR` for any behaviour change, in the same PR. The PR's tests are green, and so are
   the pilot consumer's (Buffy) against the merged commit: `pwsh ..\Buffy\tests\run.ps1`.
2. After merge, the pilot validates **that exact commit** in game, pinned by `commit:` in a
   Buffy PR. If Buffy must ship first, tag first and track the in-game check as a Buffy issue
   (r34 did this).
3. Tag the merge commit `r<MINOR>` and push the tag: `git tag r26 && git push origin r26`. The tag
   and `MINOR` must match. Publish the GitHub Release (`EMBEDDED-LIBRARIES.md` §9 step 4). The
   pilot switches its pin to `tag: r<MINOR>` and reruns its CI before it releases.
4. Freeze the release as `tests/fixtures/LibGroupBuffs-r<MINOR>.lua` for the next MINOR's upgrade
   test.
5. **The other consumers bump their pin in their next release, not now.** No fan-out of PRs:
   players get the fix as soon as any one of their addons ships it, because LibStub runs the
   newest copy loaded.

Never move or reuse a tag once pushed: a consumer's release is pinned to it. The same goes for
LibGlass: this library's tests pin it in `tests/libglass-ref.txt`, and a consumer pins it in its
own `.pkgmeta`.
