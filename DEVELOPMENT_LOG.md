# Development Log — Goblin Pawn Stars 2.1.0

Ten autonomous iterations on `dev/2.1-back-room`, based on the v2.0.0 release
(`774ad30`), which merged the deathroll back room into Goblin Pawn Stars.

The log is written in iteration order. Each entry says what changed, **why** it changed,
which files it touched, what was actually run, and what is still open. Nothing here was
verified in a live WoW client: everything below is either headless (Lua 5.1 parse, TOC,
fengari + mocked WoW API, UI smoke, simulations, the refresh benchmark) or reasoned from
the code. Anything that needs a real client is listed as such.

Read the "Final audit" section first if you only want the state of the product.

---

## Method, and the rules every iteration followed

- **Invariants** (from `AGENTS.md`, never broken): no real inventory/gold/game state; Lua
  5.1 only; no libraries; no `loadstring`; every risky API goes through `Core/Compat.lua`;
  SavedVariables stay additive and are sanitized on load; the back room is the *only*
  balanced-economy exception (stake escrowed, pot = doubled stake less `Data/Backroom.rake`,
  rake never removed, never refunded after a throw); no `OnUpdate` or polling beyond the
  1-second clock; any economic or state change gets a Diagnostics test; any lazy UI change
  extends `tools/smoke_ui.lua`.
- **Verify** with `npm run check` (Lua parse + TOC + line counts), `npm test` (headless
  suite + UI smoke), and for anything that moves numbers, the simulators.
- **Never claim** a test that was not run. Never merge into `main`.

---

## Iteration 1 — The tab was reading a stale table

**Goal.** Start from the top of the merge: is the back room even looking at the real save?

**Found.** `UI/Tabs/Backroom.lua` read `ns.db` directly. `DB.Sync()` reassigns `ns.db`
during load, so any frame built before that reassignment (or after a journal restore) was
pointing at a table nobody writes to any more. Every other tab already used `DB.Get()`.

**Changed.** The tab now reads `DB.Get()` everywhere. Added `lastStake` to the save so the
stake buttons start where you left them. Added `heal()`: a save that died between
`Sit down` and `ROLL` has an escrowed stake and no live hand — the only honest
interpretation is that the hand was lost, so `heal()` settles it as a loss on load instead
of leaving the stake stuck forever.

**Files.** `UI/Tabs/Backroom.lua`, `Core/Persist.lua`, `Modules/Backroom.lua`.

**Tests.** Diagnostics grew a test for the stake-less live hand repair. `npm run check`
exit 0, `npm test` 116 passed / 0 failed.

**Why it matters.** A stale table reads as "my credits vanished" and would have shipped as
an unreproducible bug report.

---

## Iteration 2 — The table was silent

**Goal.** The merged room had a number and two buttons. Deathroll Baron is *table talk*;
the merge had thrown the voice away.

**Changed.** `Data/Backroom.lines` is now actually used: pools for opening a hand, winning,
losing, walking and riding, picked without immediate repeats. `Sound.lua` gained `dice`,
`loss` and `walk` cue lists that route through the existing `Compat` sound path. Rolled
numbers pulse through `ns.Anim.Pulse` as they land. Toasts carry the outcome.

**Files.** `Data/Backroom.lua`, `Modules/Backroom.lua`, `Modules/Sound.lua`,
`UI/Tabs/Backroom.lua`.

**Tests.** 119 passed. The line picker is exercised through the module tests (no repeat
of the same line twice in a row).

**Note.** Sound output itself needs a client. The *calls* are guarded and tested for
absence of errors only.

---

## Iteration 3 — The layout was two rectangles and an apology

**Goal.** Rebuild the room so it reads as a table, not a form.

**Changed.** Full tab rebuild at 744×508: a room strip at the top (who is at the table,
the gate state, the record), a felt in the middle with the ceiling as the hero number, a
range bar (`W.Bar`) that shrinks as the ceiling falls, two die tiles, and a footer with the
table rules and the transcript. Everything is built from the shared widget set, so
typography, spacing and colours match the rest of the shop.

**Files.** `UI/Tabs/Backroom.lua`, `UI/Widgets.lua`, `tools/smoke_ui.lua`.

**Tests.** `npm run check` exit 0 (TOC updated for the new files' ordering), 120 passed,
UI smoke builds and refreshes the tab.

---

## Iteration 4 — Winning paid instantly, which killed the game

**Goal.** The single biggest design gap against every successful deathroll addon: there is
no decision after the roll.

**Changed.** A win no longer credits the wallet. `settle()` sets `pending` — the pot sits
on the felt — and the player chooses:
- **TAKE**: credits the pot (this is the *only* path that adds credits).
- **RIDE**: the whole pot becomes the stake of the next hand at the same table.
- `Open` refuses while a pot is pending, so a second stake cannot be placed beside it.

Persistence stores `pending` and `ride`, with an explicit repair: if a hand is live and a
pot is pending, the live hand wins and the pending pot is dropped. A ride can therefore
never pay twice, and never mints credits, because the money only moves in `Take`.

**Files.** `Modules/Backroom.lua` (`Pending`, `Take`, `Ride`, `settle`), `Core/Persist.lua`,
`UI/Tabs/Backroom.lua`, `Modules/Diagnostics.lua`, `tools/smoke_ui.lua`.

**Tests.** Three new headless tests: taking a pot credits exactly the pot; riding stakes
the pot and leaves the wallet alone; a ride that loses pays nothing. The old
"win pays immediately" test was rewritten rather than deleted — it now pins the new
contract. Smoke rides and loses a pot. 121 passed.

**Known issue.** The pot's `pending` state makes the felt a small state machine (idle →
live → pending). It is fully covered by tests, but it is the most complex state in the
addon and deserves live play before release.

---

## Iteration 5 — Every table offered the same gamble

**Goal.** Depth without economic risk.

**Changed.** Each rung carries its own `opening` (the ceiling the hand starts at) and `rep`
(standing), with `openingAt()` resolving the live hand's starting ceiling:
Dock 100 / standing 1, Sable 100 / 1, Fence 60 / 2, Baron 40 / 3. The rules line and the
range bar follow whichever table you are sitting at. Tier 4 gates the Baron's table.

**Why.** A 1,000 gc stake at a 100 ceiling is the same coin flip as a 50 gc stake at 100 —
bigger numbers, no bigger gamble. A lower opening with a shorter bar makes the deep tables
feel sharp, and it is pure presentation plus one number: the pot maths, the rake and the
escrow are untouched, so the economy cannot be broken by tuning it.

**Files.** `Data/Backroom.lua`, `Modules/Backroom.lua`, `Core/Persist.lua`
(`open`), `UI/Tabs/Backroom.lua`, `Modules/Diagnostics.lua`.

**Tests.** A test that opens at the Baron's table and asserts the opening, the standing and
the pot maths. 121 passed.

---

## Iteration 6 — The room paid out but nothing in the shop noticed

**Goal.** Integration: a second game inside one product, not two games in one folder.

**Changed.** `wonRung` tracks the deepest table you have beaten. `Modules/Goals.lua` gained
a `backroom` goal (hidden until two cartel payments, so it cannot leak the room early), and
`Data/Achievements.lua` gained `backroom_seat`, `backroom_run` (three in a row) and
`backroom_baron` (beat the Baron's own table). All three route through the existing
achievement machinery, so they appear wherever achievements already appear.

**Files.** `Modules/Backroom.lua`, `Modules/Goals.lua`, `Data/Achievements.lua`,
`Core/Persist.lua`, `Modules/Diagnostics.lua`.

**Tests.** An integration test asserts the goal appears only after the gate and that the
achievements fire on the right events. The existing achievement test (≥ 20 entries, unique
keys) still passes. 121 passed.

---

## Iteration 7 — A dead button with no explanation

**Goal.** Every refusal should teach.

**Changed.** New `W.Tip(frame, linesOrCallback)`, a guarded generic tooltip helper with a
live-line callback. Every stake button now answers on hover: the opponent, the opening, the
standing it pays, and *exactly* why it is unavailable — tier too low, credits short, or a
hand still live. The locked room states how many cartel payments the Deed has taken and its
main button becomes "See The Deed", switching tabs, instead of a disabled ROLL.

**Files.** `UI/Widgets.lua`, `UI/Tabs/Backroom.lua`.

**Tests.** `npm run check` exit 0, 121 passed, UI smoke green (tooltips are built through
the mock, which is what catches a nil font or a bad colour table).

---

## Iteration 8 — The throw was a 200px target, and a session had no shape

**Goal.** Ergonomics and memory.

**Changed.**
- The felt itself throws: `OnMouseUp` on the felt calls the same `press()` the button uses
  (right-click ignored). The button remains for anyone who prefers it. The felt has its own
  tooltip explaining what a click will do in each state.
- The last five hands are stored in the save (`backroom.log`) and shown in the footer as
  `W 50 · L 200 · W 800`, with the current run called out — so a session reads as a run of
  hands instead of one colour-coded sentence.
- The log is sanitized like everything else: non-tables, impossible stakes and negative
  values are dropped on load, and it is capped at five entries.

**Files.** `Core/Persist.lua`, `Modules/Backroom.lua`, `UI/Tabs/Backroom.lua`,
`Modules/Diagnostics.lua`.

**Tests.** Two new tests: seven played hands leave exactly five log entries with the right
stake/pot and the record agreeing; junk entries in a loaded save are dropped while clean
ones survive. 123 passed.

**Bug found by its own test.** The first version asserted the *newest* entry was the win;
hand 7 is odd and loses. The assertion was wrong, not the code — corrected to check the
newest (loss) and the one before it (win). Worth recording: the test caught my assumption,
not a defect.

---

## Iteration 9 — Measure the room, then make it cheaper

**Goal.** Performance and persistence, with numbers instead of opinions.

**Changed.**
- `tools/bench_backroom.js`: loads the addon in fengari with the mocked client, plays a
  table, and times `ns.UI.Refresh()` (the shop refreshes its active tab once a second).
- Baseline on a played table: **1.379 ms per refresh**. Caching the rung list per shop tier
  and skipping the rules string when the opening has not changed: **1.194 ms** (~13%
  faster, identical output).
- The benchmark exposed a persistence problem the tests could not see: twelve 50 gc hands
  grew the exported save by **1,858 chars**, almost all of it ledger noise in the shop's
  250-entry history. Only hands at Sable's table and up (200 gc+) now write a ledger line;
  the room keeps its own five-hand log. The same twelve hands now grow the save by
  **+171 chars**.

**Files.** `Modules/Backroom.lua`, `UI/Tabs/Backroom.lua`, `Modules/Diagnostics.lua`,
`tools/bench_backroom.js`.

**Tests.** A test pins both halves of the ledger rule (a 50 gc hand writes nothing, a
200 gc hand writes exactly one line). 124 passed.

**Caveat.** The benchmark runs in fengari, which is slower than the game's Lua. Use it for
*relative* comparisons, not as an absolute frame-cost claim.

---

## Iteration 10 — Documentation, version, audit

**Changed.** Version 2.1.0 across the TOC, `ns.VERSION`, `package.json` and the lockfile.
CHANGELOG gained a full 2.1.0 section. README badges, status and counts updated to 76 files
/ 24,713 lines / 124 tests. TESTING gained six new in-game steps covering the pot, rides,
tooltips, the reload-while-pending case, the clickable felt and the ledger threshold.
HANDOFF points at `dev/2.1-back-room`. This file.

**Tests.** `npm run check` exit 0, `npm test` 124 passed / 0 failed, UI smoke green,
`npm run package` produces a loadable archive, sims re-run clean.

---

## Final audit

### Architecture and integration

The merge is sound at the seams that usually break:

- **Shared namespace.** The room is `ns.Backroom` inside the existing addon, not a second
  addon with its own frame. One SavedVariables block, one event handler, one clock.
- **SavedVariables.** Every back-room field is additive with a default, and sanitized on
  load (`Persist.lua`): `stake`, `rung`, `ceiling`, `hands`, `wins`, `losses`, `run`,
  `lastStake`, `transcript`, `pending`, `ride`, `open`, `wonRung`, `log`. Junk is dropped,
  numbers are clamped, the transcript is capped at 6, the log at 5. The word "streak" never
  enters the encoded save (existing test still passes).
- **Conflicting events.** None. The room adds no frame handlers beyond its own widgets; the
  shop's 1-second clock drives the refresh, and there is no `OnUpdate` in the room.
- **Timers.** The hand is synchronous: `Roll` resolves immediately in a loop of bounded
  throws. There is no timer to leak, desync or double-fire, and the house's throws cannot
  outrun the player's.
- **Multiplayer.** Deliberately absent. Nothing in the room touches the chat channel, the
  group, or another client's messages — the merges that break addons are the ones that
  start talking on a channel. This is a solo table.
- **Real money.** Untouched. Every figure the room moves is a shop credit, in the shop's own
  ledger. No item, no gold, no mail, no trade window.
- **Economy.** Stake is escrowed at `Open` (deducted), the pot is `2 × stake × (1 − rake)`
  with the rake from `Data/Backroom.rake`, or an explicit loss. Credits only ever re-enter
  the wallet through `Take`. The rake is never removed and never refunded after a throw.
  Tests pin each step, including the ride.

### UI and presentation

- Blizzard-style frame discipline: shared widgets, shared type scale, one accent (gold) and
  one warning (red), consistent padding, no placeholders, no lorem, no orphaned text.
- Every number that decides something is on screen (opening, ceiling, range, pot, rake,
  standing), and every refusal has a reason in a tooltip.
- Feedback is layered: the number pulses, the transcript records the hand, the footer
  remembers five hands, the sound cues fire, the toast summarises.
- **Not verified:** actual pixel rendering, font truncation at real client sizes, and
  texture paths. The mock proves the build path and the string work, not that it looks right.

### Test coverage

- 124 headless tests. The room contributes 16: gate, tier gating, escrow, win maths, rake,
  take, ride, ride-loss, reload repair, live-vs-pending repair, junk scrubbing, per-table
  opening, the earn goal, three achievements, ledger threshold, log cap and log scrubbing.
- `tools/smoke_ui.lua` builds the tab, clicks through it, and rides and loses a pot.
- Sims (`sim_30min`, `sim_campaign`) re-run clean after each iteration that touched shared
  code; the room does not appear in them because it requires two cartel payments.

### Performance

- Tab refresh: 1.194 ms in fengari per second-visible tick, from 1.379 ms. Negligible in
  the real client, but measured rather than assumed.
- Save: +171 chars for twelve hands, bounded by construction (log 5, transcript 6, one
  ledger line per meaningful hand into an already-capped 250-entry history).
- Memory: no per-tick table growth in the tab after the rung cache; the tooltip strings are
  rebuilt only while hovered.

### Known issues, in priority order

1. **Pot state machine needs live play.** Idle → live → pending is covered by tests but its
   *feel* is unverified — especially the pending-pot-on-reload moment and whether the TAKE/
   RIDE buttons are obvious at a glance.
2. **No live visual check.** Fonts at 744×508, the two die tiles under real textures, and
   the felt's tooltip hit area have not been seen in the client.
3. **Sound cues are unverified.** The calls are guarded and error-free in the mock; whether
   `dice`/`loss`/`walk` map to pleasant sounds is a listening judgement.
4. **Deep tables are balanced on paper only.** Opening 60/40 with standing 1/2/3 reads as a
   steep but fair gamble; it has not been played for hours, and the `rep` values were chosen
   as depth rather than tuned against measured ladders.
5. **Rides are untuned for the economy.** A ride doubles exposure without limit between
   hands. The rake limits the runaway, and the player must press RIDE each time, but a
   long ride chain at the Baron's table has not been simulated end to end.
6. **The ledger threshold (200 gc) is a judgement call.** It keeps the shop's history about
   the shop; a player who only plays the Dock will never see a back-room line.
7. **Journal restore granularity.** The room restores through the journal like the rest of
   the state, but a restore *between* the roll and the kill was not constructed by hand.

### Release readiness

**Ready for a beta on a development branch; not yet ready for `main`.** The code is stable,
bounded and tested where it can be tested headless, the economy cannot mint credits, the
save cannot grow without bound and the room cannot corrupt a shop save. What is missing is
not code — it is the in-client pass: run the thirteen TESTING steps, look at the tab, listen
to the cues, and play a ride chain at the Baron's table.

### Next steps, prioritized

1. Run `TESTING.md` steps 1–13 in a live client, at 100% and at a small UI scale, and fix
   anything that only shows up rendered.
2. Play a deliberately long ride chain at the Baron's table and check the pot curve against
   the rake for degenerate loops.
3. Add one more table tier's worth of variety to the house lines if the repetition is
   noticeable in play (the pool is 4–6 lines per event, which is thin for hours).
4. Consider a "table minimum" hint on the felt for players who skim, now that tooltips carry
   the detail.
5. Re-run the benchmark after any further tab work; it is cheap and it caught a real problem.
