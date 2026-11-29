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
Dock 100 / standing 1, Sable 100 / 1, Fence 60 / 2, Baron 40 / 3 (stakes 50, 200, 800
and 3,000 gc — the audit pass caught two of these written up as 500 and 1,000 in the
first draft of this log and the changelog; the data file is the truth). The rules line and the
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

---

## Iteration 11 — The ride chain, measured

**Why.** The 2.1.0 audit listed "a long ride chain has not been simulated end to end" as the
top economic unknown. A ride doubles nothing and stakes everything — the pot goes back on
the felt at 1.84× the original stake — so the question is not whether the maths is honest
(it is: the pot is `2 × stake × (1 − rake)`, credited only by `Take`) but what riding
actually does to a player's money, and whether any path mints credits.

**Added.** `tools/sim_backroom.js` (dev only): plays real hands through the real module at
all four tables under four strategies (`take`, `ride 1`, `ride 3`, `ride all`), 200 trials
of 40 hands each by default, then reconciles the wallet from first principles.

**Measured.**

| table | take | ride 1 | ride 3 | ride all |
| --- | --- | --- | --- | --- |
| Dock (50 gc) | −4.4/hand | −4.7 | −7.1 | −25.4 |
| Sable (200 gc) | −14.2 | −18.9 | −29.3 | −34.0 |
| Fence (800 gc) | −66.2 | −77.5 | −109.9 | −128.4 |
| Baron (3,000 gc) | −264.2 | −377.6 | −508.3 | −263.4 |
| ruin rate | 0–1% | 1–3% | 25–30% | 50–65% |

The theoretical cost of a hand is `−0.08 × stake`; the `take` column lands on it inside
sampling noise (the Baron's −264 against −240 is 0.9 standard deviations over 8,000 hands).
Riding costs *more per hand* than that, and correctly so: a ridden hand is played for
1.84× the stake, so the rake applies to a bigger number. The ruin rates are the useful
number — riding is a real gamble, not a free option, and "ride everything" loses half the
bankrolls in one sitting. That is the intention, and it is now documented as measured.

**Verified.** Conservation holds exactly: `start + pots taken − stakes lost == end`, with
`unreconciled 0` over a 200-hand mixed session. Riding moves the wallet by **0** across 56
rides — win or lose, the pot is on the felt, not in the wallet.

**Bug found.** The simulation surfaced a real UI dead end: at the Baron's table a ride chain
passes the room's 100,000 gc house limit after about a dozen wins, and `Ride` refuses —
but the RIDE button stayed enabled and labelled, so the player's click answered with a chat
line. Fixed with `Backroom.CanRide()` / `Backroom.RideCap()`: the module exposes the cap and
the reason, the button reads "RIDE - too big for the table" and is disabled, the odds line
explains the ceiling, and the table says a `cap` line from the voice pool once per pot.

**Files.** `Modules/Backroom.lua`, `UI/Tabs/Backroom.lua`, `Data/Backroom.lua`,
`Modules/Diagnostics.lua`, `tools/sim_backroom.js`, `CHANGELOG.md`, this log.

**Tests.** New diagnostics test: a pot above the cap cannot be ridden, the refusal carries a
reason, a refused ride leaves both the pot and the wallet untouched, and taking the capped
pot pays exactly the pot. 125 passed, 0 failed. `npm run check` exit 0.

**Correction while auditing.** The first draft of the changelog and this log listed the deep
tables as 500 and 1,000 gc. The data says 800 and 3,000; both documents are corrected. Worth
recording because it is exactly the kind of number a reader would trust without checking.

**Remaining.** The ride chain's *feel* (how long a chain should be allowed to run before the
player is bored or scared) still needs a human at a keyboard.

---

## Iteration 12 — The room's voice, and the tests that keep it honest

**Why.** The audit's third item: "the pool is 4–6 lines per event, which is thin for hours".
It was 3–4, `B.Line` could repeat the same sentence twice in a row, and three moments had no
voice at all (the first sit of a session, a third straight win, a pot big enough to matter).

**Changed.**
- Pools expanded: greeting 3 → 7, open 3 → 7, win 3 → 8, lose 3 → 8, walk 2 → 4, plus new
  `cap` (2), `run` (4), `bigpot` (3) and `sitout` (2). 38 lines where there were 15.
- `B.Line` never repeats the previous line for the same key (session memory, nothing saved).
- The tab picks the voice for the moment: the first sit of a session gets a greeting, a
  third straight win gets a `run` line, a pot of 1,000 gc or more gets `bigpot`, and standing
  up before the first throw is a `sitout` rather than a forfeit.
- The `open` line now receives the stake, because two of its lines say it.

**Tests.** Two new ones: eighty "win" draws in a row must never repeat, and every line in
every pool must fill from the variables the table supplies — the second test fails if a line
is added that wants `{rake}` and nothing passes it, which is the exact bug that would ship as
"the table says {rake}" in chat. 127 passed, 0 failed.

**Files.** `Data/Backroom.lua`, `Modules/Backroom.lua`, `UI/Tabs/Backroom.lua`,
`Modules/Diagnostics.lua`.

**Known.** Variety is a human judgement: 38 lines is a lot more than 15 but only a live
session will say whether the table still feels like it is listening after an hour.

---

## Iteration 13 — 2.1.1, and the audit revisited

**Changed.** Version 2.1.1 across the TOC, `ns.VERSION`, `package.json` and the lockfile.
CHANGELOG gained a 2.1.1 section covering iterations 11–12. README badges, status and counts
moved to 127 tests / 76 files / 24,887 lines; TESTING gained steps 14 and 15 (the ride cap
and table-talk repetition) and now runs to fifteen steps; HANDOFF and PROGRESS updated.

**Tests.** `npm run check` exit 0, `npm test` 127 passed / 0 failed, UI smoke green,
`npm run package` builds, `tools/sim_backroom.js` still reconciles at 0.

---

## Audit addendum — after 2.1.1

The 2.1.0 audit named seven known issues. Three of them were closed here without a client:

| Was | Now |
| --- | --- |
| Ride chain never simulated end to end | Measured at all four tables; conservation exact; ruin rates documented (iteration 11) |
| The pool is thin: 4–6 lines per event | 38 lines, no immediate repeats, three new moments voiced (iteration 12) |
| Ledger threshold was a judgement call | Unchanged by design, now documented with the measured save cost (iteration 9) |

What is genuinely left is what a headless harness cannot answer:

1. **Nothing has been rendered.** Fonts, the two die tiles under real textures, the tooltip
   hit area, and whether the 744×508 layout survives a small UI scale are unverified.
2. **Sound has not been heard.** `dice`, `loss` and `walk` are guarded and error-free in the
   mock; whether they read as satisfying is a listening judgement.
3. **The twelve in-game steps before the new ones** (pot, rides, reload-while-pending, felt
   click, ledger) have still not been performed by a human at a keyboard.
4. **Economy feel.** The numbers are honest and measured, but whether a 3,000 gc stake at a
   40 ceiling is *fun* or merely steep is a playtest question.
5. **Persistence under a real client.** Journal restore between the roll and the kill was
   reasoned about, not constructed by hand.
6. **A pot at exactly the cap** is covered by test but has never been seen on screen with the
   new disabled button.

**Release readiness (2.1.1).** The code side is done: 127 tests, a measured economy with zero
unreconciled credits, bounded save growth, no polling, no unattended timers, and no path that
touches real inventory, gold or chat. What remains is a client pass. Call it **ready for a
beta tag on the development branch, not ready for `main`** until the fifteen TESTING steps
have been walked once.

### Next steps, re-prioritized

1. Walk `TESTING.md` 1–15 in a live client at 100% and at a small UI scale; fix what only
   shows up rendered.
2. Decide whether the run/bigpot thresholds (3 wins, 1,000 gc) fire often enough in real play.
3. If the table still feels quiet after an hour, add per-rung lines rather than more general
   ones — the Baron should not sound like a dockhand.
4. Keep `tools/bench_backroom.js` and `tools/sim_backroom.js` in the loop for any further
   tab or economy work; both caught real problems that the test suite could not see.

## Iteration 14 — the upgrade card explains itself, and a test that could fail on a bad morning

**Why.** The shop tabs were audited for self-explanation: 8 of 11 tabs carry no tooltip at
all, so the shop states numbers like `Appraisal 45%` and `Level 2 / 6` and then offers no way
to find out what they mean. The Upgrades tab is the worst place for that because it is where
money leaves the wallet: three of the five numbers on the tier card are never defined, the
tier button states a price without what it buys, and a dark Buy button says
`Requires tier 2` without naming the tier or saying where the player stands.

**Changed.**
- `UI/Tabs/Upgrades.lua`: three tooltips on the tier card (tier icon, the stats line, the
  upgrade button) and one shared builder for every upgrade row and its button. The stats
  tooltip defines storage, arrival interval, budget, appraisal and staff slots in the game's
  own voice; the tier button tooltip lists the next tier's name, blurb, cost against current
  credits, the storage/staff/budget/appraisal it unlocks, the rare-find change, and how many
  credits short the player is when dark; a row tooltip states level, per-level effect, the
  next price against credits, and — when locked — the name of the tier that opens it.
- `Modules/Diagnostics.lua`: new test `every upgrade row can explain itself` — 10+ upgrades,
  unique keys, a name, a description longer than a word, a stated effect, a non-empty `fx`
  table, a buyable max level, a `minTier` that exists, and a positive, strictly rising price
  at every level a player can buy. This is the data-side guarantee that no tooltip or row can
  render blank (128 tests).

**Fixed — a test that could fail on a bad morning.** `the a-board brings buyers in without
changing what they bring` sampled 400 customers twice and allowed a 30-gem gap; two binomial
samples of that size differ by 30 about 4% of the time, and this run hit it (gem 109 vs 139)
before the change under review had touched anything. The test now installs a fixed LCG over
`math.random`, re-seeds before each of the two samples, restores the real generator, and
requires the two mixes to match *exactly* — so the assertion still proves the board changes
neither the pick nor the pick's random draw count, and the suite is reproducible. Three
consecutive full runs passed after the change.

**Results.** `npm run check` OK (76 files, 25,011 lines); `npm test` 128 passed, 0 failed, UI
smoke green (three consecutive runs).

**Known issues.** Nothing here is visible to a human yet; tooltips are set through the same
`W.Tip` used by the back room, which is exercised by UI smoke only as far as building the tab.
The reputation tooltip on the Dashboard and the board tooltip remain hand-written and could be
folded into the same builder later.

**Next.** Inventory and Market numbers (value, demand, quality multipliers) via the same
pattern; then Employees and Deed refusals; then Customers and History.

**Workspace note for the next agent.** The chat workspace root holds an older, dirty checkout
on `refinement-polish`; the live tree is `backroom/` on `dev/2.1-back-room`. Edit only inside
`backroom/`.

## Iteration 15 — the market explains its own numbers, and tooltips were never hoverable

**Why.** The Market tab was a bar, a percentage and five shelf names. It never said what the
percentage measured, where it came from, why one shelf was green and another red, or what a
player is supposed to do about it — the classic "dashboard with no verb". Auditing it turned up
a worse defect underneath: `W.Tip` set `OnEnter`/`OnLeave` but never called `EnableMouse`, so
on every plain `Frame` (all upgrade rows, all market rows) the tooltip could never fire. The
Dashboard's hand-written tooltips had been calling `EnableMouse(true)` themselves, which is how
the bug stayed hidden.

**Changed.**
- `UI/Widgets.lua`: `W.Tip` now enables the mouse on the frame it decorates. This repairs the
  iteration 14 upgrade tooltips as well as the new market ones, and any future row tooltip.
- `Modules/Diagnostics.lua`: `test()` now resets the fixtures a test can touch before and after
  every test (macro list, macro cap, scratch save installed into `ns.db`). One run mid-session
  reported 23 failures whose only real cause was one earlier test leaving the macro list full,
  which is exactly the cascade the four macro tests already try to avoid by hand; the reset
  makes it structural rather than a convention.
- `UI/Tabs/Market.lua`: every shelf row explains itself — today's multiplier as a percentage of
  book value, its demand component, its event component, the named active event and its
  remaining time, the daily request's extra percentage when it applies, and a line saying the
  Stock button opens that shelf. Each row gained a `Stock` button that calls the new
  `ns.UI.ShowCategory("inventory", key)`. The footer now states the legend in words ("green is
  worth selling, red is worth holding") instead of leaving colour to carry the meaning alone.
- `UI/Tabs/Inventory.lua`: exposes `ui.ShowCategory(key)` — sets the filter, updates the filter
  button's label and refreshes — so another tab can hand it a shelf.
- `UI/MainFrame.lua`: `ns.UI.ShowCategory(tabId, category)` selects a tab's API, calls
  `ShowCategory` inside a pcall, then opens the tab.
- `tools/smoke_ui.lua`: the frame mock records `EnableMouse`, and a new attempt asserts that
  `W.Tip` leaves a plain frame able to receive the mouse — the regression guard for the bug
  above.

**Results.** `npm run check` OK (76 files); `npm test` 128 passed, 0 failed, UI smoke green
(two consecutive runs after the harness reset).

**Known issues.** The row layout puts the Stock button at `RIGHT, -70` and the percentage at
`RIGHT, -12`; at a very small UI scale with three-digit percentages these could crowd. The
market row is not clickable itself (only the button is), deliberately, so a stray click on a
panel does nothing.

**Next.** Employees and Deed dark buttons need the same treatment as the back room's RIDE
button: they go dark without saying why in the place the player is looking.

## Iteration 16 — Employees says why it will not hire you, and the Deed names the shortfall

**Why.** Continuing the dark-button audit from the back room's RIDE fix: the Employees tab
showed `Hire — 750` on a button that could not be pressed because every staff slot was taken,
which reads as a money problem and sends the player to the wrong fix. The Deed's `Pay` button
went dark with the amount owed and no word about the gap between that and the purse.

**Changed.**
- `UI/Tabs/Employees.lua`: a refused hire now says `No free slot` instead of a price, and the
  row and its button share one tooltip that states role, level of max, the effect line, the
  wage, the next cost against current credits, and the one reason the button is dark (all slots
  taken, or exactly how many credits short). The staff-slots line explains itself too: used,
  free, what the current tier allows and that a slot limits headcount, not promotion.
- `UI/Tabs/Deed.lua`: the Pay button's tooltip names the note, what it owes against what the
  player holds, the note's own story line, and the shortfall in credits when dark.

**Audited, no change needed.** The Deed's museum and curator buttons already carry explicit
state words (`Done`, `Locked`, `No item`, `Locked until the first payment`) and the curator
slots already had tooltips; Marta's invite button already distinguishes `Locked`,
`Story complete` and `Not ready` with a reason line under it. The remaining tabs with real
problems are Customers (the event button goes dark with no explanation) and History /
Achievements (no tooltips at all).

**Results.** `npm run check` OK (76 files, 25,180 lines); `npm test` 128 passed, 0 failed, UI
smoke green.

**Known issues.** Employees' hire tooltip calls `ns.Staff.Count()`/`Slots()` on every hover;
both are cheap table reads, but a hover on a large staff is still the first place to look if
profiling ever shows hover cost.

**Next.** Customers: the event button and the queue rows. Then History and Achievements, which
are the last two tabs without a single tooltip.

## Iteration 17 — the counter and the queue explain themselves

**Why.** Customers is the tab a new player spends the most time in and it had no tooltips at
all: a queue row was a portrait, a name, a patience bar with no scale, a Talk button that could
be dark, and a bare `×` that removed a person with no warning; the event card's button went dark
whenever nothing was happening and never said why. Those are the exact "confident UI" failures
the mission calls out — the player cannot tell a rule from a bug.

**Changed.**
- `UI/Tabs/Customers.lua`: queue rows, their Talk button and their `×` share one explanation —
  name, archetype, the piece they are looking at with its book value, patience as a percentage,
  patron/regular/returning/order tags, and either "Talk opens the counter" or "they cannot be
  served: the piece is gone". The dismissal tooltip states what actually happens: they leave
  without buying, pay nothing, and are remembered in Visitors as walking out.
- The counter button and its patience bar got tooltips too: whether a deal is in progress, how
  many are queued, how often customers arrive when nobody is waiting, and what running out of
  patience means.
- The event button now explains itself in all three states — a pending event with its text,
  a pending result, and the idle state with why nothing is happening and how often events come.

**Results.** `npm run check` OK (76 files, 25,323 lines); `npm test` 128 passed, 0 failed, UI
smoke green.

**Known issues.** `Customers.Dismiss` records the visitor as "got tired of waiting and left"
even when the player pressed the `×`. The tooltip is honest about what the button does; the
visitor note is not. Left alone because the visitor log is read by the Curator/story voice and
changing its wording is a narrative decision, not a defect fix — noted here so it is not
rediscovered as a mystery.

**Next.** History and Achievements: the last two tabs with no tooltip anywhere.

## Iteration 18 — the ledger and the milestone list answer "what was that?"

**Why.** History and Achievements were the last two tabs with no explanation anywhere. A ledger
row showed a clock time, a sentence and an amount, and nothing else: no date, no category, no
sign convention beyond colour. An achievement row showed a progress bar with no target in words
and no statement of what unlocking actually gives.

**Changed.**
- `UI/Tabs/History.lua`: every row carries its own entry and explains it — the sentence, the
  category with the **full date** (the row only has room for a clock time), the detail line, and
  the amount signed with credits. The lifetime summary line explains what earned, spent and
  expenses each contain, and that the visible list is bounded while the totals are not.
- `UI/Tabs/Achievements.lua`: every milestone explains its goal, the description, exact progress
  with a percentage, and either "Unlocked · shop title: X" or how much is left to go.

**Results.** `npm run check` OK (76 files, 25,395 lines); `npm test` 128 passed, 0 failed, UI
smoke green.

**Known issues.** `History` still shows at most sixty rows and has no pagination; with the
tooltip the last visible row is now identifiable, but older entries remain unreachable in the
UI. Out of scope for a tooltip pass; noted for the backlog.

**Next.** Dashboard stat tiles (credits, sales, best sale) are the last numbers with no
definition; then a first-run/empty-state sweep and a performance pass over every tab.

## Iteration 19 — the four numbers on the dashboard define themselves

**Why.** The tiles are the first thing a player reads and the least explained: "GOBLIN CREDITS"
with a per-minute note, "SALES" with a rate, "BEST SALE" with a multiplier nobody has defined.
The credits tile also never says the single most important safety fact in the addon — that these
credits are not the player's gold.

**Changed.**
- `UI/Tabs/Dashboard.lua`: tooltips on credits (balance, lifetime earned/spent/expenses, and the
  explicit "never touches your gold, bags or bank" line), sales (total sales, customers served,
  what the per-minute note measures), and best sale (the amount and its multiple over book value).
  The reputation tile keeps its bespoke milestone tooltip.

**Results.** `npm run check` OK (76 files); `npm test` 128 passed, 0 failed, UI smoke green.

**Known issues.** The reputation tile still builds its tooltip by hand rather than through
`W.Tip`; it works and states more than the shared builder could, so it stays.

**Next.** Empty states that tell the truth: the queue says a customer will wander in even when
the shelves are empty and nothing can spawn.

## Iteration 20 — empty states that tell the truth

**Why.** With nothing on the shelves the spawner refuses every arrival (`TrySpawn` returns
"no stock"), yet the Customers tab said "No customers waiting. One will wander in soon.", the
dashboard's counter toast said the same, and the Inventory empty state named only looting. Three
places a new player meets first, three statements contradicted by the code one call away.

**Changed.**
- `UI/Tabs/Customers.lua`: the empty queue now reads "The shelves are bare, so nobody is coming
  in. Stock something — loot, or the Wholesaler — and they will start arriving." whenever
  `Inventory.Count()` is zero, and keeps the friendly line otherwise.
- `UI/Tabs/Dashboard.lua`: the counter button's toast makes the same distinction.
- `UI/Tabs/Inventory.lua`: the empty state names the Wholesaler as the paid alternative to loot.
- `Modules/Diagnostics.lua`: new test proving the rule the copy now states — an empty shelf
  spawns nobody and the refusal mentions stock (129 tests).

**Results.** `npm run check` OK (76 files); `npm test` 129 passed, 0 failed, UI smoke green.

**Known issues.** The Customers tab's empty queue text is set during `Refresh`; a refresh that
happens while the stock is being added elsewhere is enough to correct it, and the UI refreshes on
every sale, spawn and tab switch, so no timer was added.

**Next.** Settings is the last tab where a label has to carry all the meaning; then a performance
pass and the 2.2.0 release paperwork.

## Iteration 21 — the settings screen says what each switch does

**Why.** Settings is the one tab where a wrong guess costs the player their place: a two-word
label is all that stands between them and a change they cannot see, undo or explain. "Pause the
simulation" in particular had no stated scope, and "Customer arrival pace" had no stated scale —
Fast/Normal/Relaxed are ×1/×2/×4 on the base interval, which no player could have known.

**Changed.**
- `UI/Tabs/Settings.lua`: the toggle helper takes an optional tip and applies it to both the row
  and its button. Every toggle now states its scope: sound, the minimap coin, bag collection
  ("your real items are never moved, sold or touched"), the salesperson's queue work (and that
  without one nothing sells itself), and pause ("stops the shop clock: arrivals, rent, wages,
  market drift and the back room table all wait").
- Arrival notification explains the three modes and that they change only how you are told;
  arrival pace states the ×1/×2/×4 rule and the current interval in seconds; both scale buttons
  explain the 80–120% range and that text scales with the window.

**Results.** `npm run check` OK (76 files); `npm test` 129 passed, 0 failed, UI smoke green.

**Known issues.** The pause tooltip's scope is derived from `Clock.IsPaused` gating the single
clock; every subsystem listed reads that clock, but a future subsystem that keeps its own timer
would make the sentence a lie, so it belongs in the compatibility checklist.

**Next.** Performance: measure a full tab refresh with the existing `ns.Perf` hook, record the
numbers, and only then decide whether anything needs reshaping.

## Iteration 22 — a guard for hoverable rows, and a measured refresh

**Why.** Iteration 15 found that `W.Tip` had never enabled the mouse, which silently disabled
every tooltip on a plain frame. A comment cannot prevent that recurring; a test can. At the same
time the suite had no statement at all about how long a tab refresh takes, so "smooth" was an
opinion rather than a number.

**Changed.**
- `tools/smoke_ui.lua`: new attempt that builds and refreshes Upgrades, Market, History,
  Achievements and Customers and asserts every visible row of each is mouse-enabled — the
  property `W.Tip` is responsible for. Another attempt times `api.Refresh()` for every tab and
  fails above 100 ms, printing the slowest one so a regression names itself.

**Results.** `npm run check` OK (76 files); `npm test` 129 passed, 0 failed, UI smoke green.
Slowest tab refresh in the mock harness: **achievements 1.89 ms**. This is a mocked client, not
the game; it bounds algorithmic cost (the thing a code change can break) rather than GPU or font
cost, which the mock does not have.

**Known issues.** The 100 ms ceiling is deliberately loose — a headless mock cannot model a
client frame. It will catch a loop that rescans the save per row, not a font cache miss.

**Next.** 2.2.0: version, changelog, docs counts and the release audit.

## Iteration 23 — 2.2.0, and the audit that goes with a version bump

**Why.** Nine iterations changed what the shop says about itself; a version number is how a
player, a beta tester and a future agent know which claims belong to this build. The bump also
forced the usual audit: does anything still point at 2.1.1, do the documented counts match the
suite, and what is honestly left.

**Changed.**
- Version 2.2.0 in the TOC, `ns.VERSION`, `package.json` and both `package-lock.json` entries.
- `CHANGELOG.md`: a `[2.2.0]` section above the Unreleased work, describing the interface pass and
  naming the two bugs found inside it (`W.Tip` never enabling the mouse; empty states promising
  customers with bare shelves).
- `README.md`, `TESTING.md`, `PROGRESS.md`, `HANDOFF.md`: badge and prose to 2.2.0, counts to
  **129 tests / 76 files / 25,529 lines**, and two new in-game steps — 16 (a hover table for every
  tooltip added since 2.1.1) and 17 (the bare-shelf empty states).

**Quality audit for 2.2.0.**

| Area | State |
| --- | --- |
| Lua 5.1 syntax, TOC completeness, credits | pass (`npm run check`, 76 files) |
| Headless suite | 129 passed, 0 failed |
| UI smoke | all tabs and overlays build and refresh; every tooltip-bearing row is mouse-enabled; slowest refresh 1.89 ms |
| Economy | unchanged since the measured 2.1.0/2.1.1 work; this pass touched no economy code |
| Save compatibility | no schema change; tooltips read the save and write nothing |
| Performance | no new timers, no per-frame work; tooltips are built on hover only |
| Accessibility | colour-only meaning reduced (market legend in words, signed amounts, textual refusal reasons); still no font-size control beyond window scale |
| Safety | no gold, bags, chat or protected API touched; `Compat` unchanged |

**What is still not verified.** Nothing in this pass has been rendered by a client: tooltip text
wrapping at 16001 fonts, tooltip anchoring near screen edges, the Stock button's 52 px width at
120% scale, and whether the new Settings copy fits its 32 px rows are all mock-verified only.
Steps 1–17 of `TESTING.md` remain the gate.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–17 in a live client; fix what only shows rendered. Step 16 is the whole
   tooltips pass in one sitting.
2. History pagination (sixty rows is a hard cap today).
3. `Customers.Dismiss` writes "got tired of waiting and left" for a manual dismissal — decide the
   wording in the visitor log.
4. Fold the Dashboard reputation tooltip into `W.Tip` if the shared builder ever grows sections.
5. Keep `tools/sim_backroom.js`, `tools/bench_backroom.js` and the smoke timings in the loop.

## Iteration 24 — the ledger pages

**Why.** `Modules/History.lua` keeps 250 entries; `UI/Tabs/History.lua` built sixty rows and
never offered the other 190. Worse, the lifetime tooltip told the player the list below was
"the last few hundred entries", which was false — it was the last sixty. A tab that silently
truncates is the same complaint the 2.2.0 pass answered everywhere else: state the rule.

**Changed.**
- `Modules/History.lua`: `H.List(kind, limit, offset)` skips `offset` matches before collecting,
  so a page is a slice of the save rather than a copy of it, and the new `H.Count(kind)` counts
  matches without building a list at all.
- `UI/Tabs/History.lua`:   the fixed sixty-row loop is now `PAGE = 60`; the panel gives up 22 px
  at the bottom for a footer with `< Newer`, the page label and `Older >`. Refresh clamps the
  page when a filter shrinks, prints `first-last of total`, disables the buttons at the ends with
  the widget's own disabled state, and both buttons carry the same tooltip explaining the page
  size and the 250-entry cap. Changing a filter resets to page one.

**Files.** `addon/GoblinPawnStars/Modules/History.lua`, `addon/GoblinPawnStars/UI/Tabs/History.lua`.

## Iteration 25 — a wave-off is not a timeout

**Why.** `Customers.Dismiss` is only ever called by the player pressing ×, yet it wrote
"got tired of waiting and left" into `shop.lastVisitor` — the line the Customers tab and the
Dashboard toast show. The shop was blaming the customer for the shopkeeper's decision.

**Changed.**
- `Modules/Customers.lua`: `C.Dismiss(index, reason)` takes a reason and defaults to `waved`
  ("was waved off by the shopkeeper"); `impatient` keeps the old line for a real timeout.
  `LEAVE_TEXT` is a named table so the two strings cannot drift apart.
- `Modules/Diagnostics.lua`: two new tests. "the ledger pages without losing or repeating an
  entry" writes 135 mixed entries and asserts `Count` per kind, that page one is newest-first,
  that page two continues with no overlap, and that a page past the end is empty. "a dismissal
  reads as the shopkeeper's choice, not the customer's patience" queues a customer, dismisses
  them, and asserts the log no longer contains "tired of waiting".

**Files.** `Modules/Customers.lua`, `Modules/Diagnostics.lua`.

## Iteration 26 — empty filters say what they are hiding

**Why.** With paging in place the empty state became load-bearing: under the Sales button the
generic "Nothing in the ledger yet. Sell something" reads as a bug, because there may be plenty
in the ledger and none of it is a sale.

**Changed.**
- `UI/Tabs/History.lua`: an `EMPTY` table gives each filter its own sentence — when a sale is
  actually logged, that stock arrives through the market or the wholesaler, that rent arrives
  when it comes due, that market events need a shop open a while, and that achievements live on
  their own tab. `Refresh` sets it whenever the list is empty.

**Results.** `npm run check` exit 0 (76 files, 25,668 lines); `npm test` 131 passed, 0 failed, UI
smoke green, slowest tab refresh 2.53 ms in the mock harness.

**Not verified.** No client has drawn the footer: whether 16 px buttons read as clickable, whether
the page label collides with either button at 120% scale, and whether `SetState`'s dimming is
visible enough against the panel are all mock-verified only. `TESTING.md` step 18 is the check.

**Transport note.** Commits 18–23 were pushed through the `ci/iter18` applier; the resulting head
`e2744c03` has tree `eb6553d8`, identical to the local tree, and the workflow's
`npm ci && npm run check && npm test` passed on CI before pushing. The throwaway branch and the
older `ci/iter15` were deleted afterwards.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–18 in a live client; step 16 is the tooltip pass, step 18 the pager.
2. Decide whether the ledger should keep its cap at 250 or grow a per-day roll-up; the pager
   makes the cap visible, so the next complaint will be about the cap itself.
3. A second look at `SetState` contrast on 16 px buttons; if the pager is hard to read, the fix
   belongs in `W.Button`, not in History.
4. Keep `tools/sim_backroom.js`, `tools/bench_backroom.js` and the smoke timings in the loop.

## Iteration 27 — the ledger keeps days, not just entries

**Why.** The save stopped growing at 250 entries by throwing the 251st away. The UI then had a
pager over a list that was silently losing its oldest activity, and a lifetime tooltip that
said "the totals never forget" while the detail behind them was gone. Retention has to be a
rule the player can read, and the numbers a player can read have to survive it.

**Changed.**
- `Modules/History.lua`: two-tier retention. `H.Add` still inserts newest-first and prunes to
  `MAX_ENTRIES` (250), but every pruned entry is *folded* first into `db.historyRollup[day]`:
  a count, a signed credit `net`, and how many sales, purchases, expenses, market events and
  achievements that day held. `H.Prune(db)` is idempotent and folds only what is over the cap,
  so it doubles as the migration for an oversized save. The roll-up is itself bounded (90 days,
  oldest dropped). New readers: `H.Days(limit)`, `H.DayCount()`, `H.Limits()`.
- `Core/Persist.lua`: `historyRollup` joins `defaults()`, so it is additive and old saves load
  with an empty table. `normalize` sanitises it the way it treats every other field — string
  keys, numbers only for the seven known fields, counts clamped at zero, unknown keys dropped,
  at most 200 days kept — and then calls `ns.History.Prune(db)` inside a `pcall` so an imported
  save over the cap is folded rather than truncated.
- `UI/Tabs/History.lua`: the lifetime tooltip now states the rule in the same breath as the
  totals ("the newest 250 entries are kept in full; older days survive as daily totals, not as
  entries"), prints the last three day totals, and says plainly when nothing has been folded
  yet. The pager tooltip says where the older detail went, and points at the lifetime line.

**Tests.** `pruning the ledger folds old entries into daily totals` writes 400 sales on one day
and asserts the list stops at the cap, the day keeps 150 entries and 1,050 credits, the kind
count is preserved, the newest entry is the one kept, and — the invariant that matters — the
lifetime `earned`/`spent` counters do not move. `an oversized imported save is trimmed into
totals, not truncated` normalises a 300-entry save with a poisoned roll-up bucket and asserts
250 entries kept, 54 folded (50 trimmed + 4 already in the bucket), nine sanitised days, junk
dropped, and the folded credits summing to exactly −162.

## Iteration 28 — small controls through the shared path

**Why.** Iteration 26 shipped a 16 px pager and left its readability to a "look at it later"
note. The fix does not belong in History: `W.Button:SetState(false)` dimmed the whole control
to 65% alpha and dropped the label to 0.45/0.42/0.36, which on a small button is a smudge. Any
narrow button in the addon inherited that.

**Changed.**
- `UI/Widgets.lua`: disabled state is now 88% alpha with a 0.58/0.54/0.46 label — dimmed but
  legible, which is what "not now" should look like. Every button label is bounded to
  `width - 8` at creation, so a narrow control can no longer spill text over its gold border.
- `UI/Tabs/History.lua`: pager buttons 20 px tall, footer 24 px, list bottom 26 px, page label
  190 px wide — sized to the shared widget, not patched around it.
- `tools/smoke_ui.lua`: new attempt `ledger pager pages and states its ends` seeds 130 entries,
  drives `Older` to the last page and back through `Newer`, asserts the exact page labels
  (`1-60 of 130` → `61-120 of 130` → `121-130 of 130` → back), asserts the buttons report
  disabled at the ends, and asserts every pager button is at least 18 px tall with a label that
  fits inside it. It restores `__NS.db` even when it fails (the first version did not, and the
  bag-scan attempt after it failed — a reminder that a smoke attempt owns its fixtures).

## Iteration 29 — the back room walks onto the shop floor

**Why.** The two halves of the addon still met only at the wallet: nothing on the shop floor
knew the deathroll table existed. A tenth archetype is the cheapest honest bridge — it is data,
it is bounded, it is testable, and it gives the back room a voice through customers rather than
through more chrome.

**Changed.**
- `Data/Personalities.lua`: `cardsharp` — "Back-Room Regular", weight 8, `minTier = 2`,
  opening 0.40–0.66, `maxWill` 1.35, budget 1.15, patience 3, prefers weapon/armor/misc/gem,
  `rare` 0.15. Five line pools that talk about the table, the pot and the dealer, so the tie
  reads without a single new UI element. Header comment now says ten archetypes.
- `Modules/Diagnostics.lua`: the coherence test expects ten personalities; a new test asserts
  the archetype exists with a valid opening range, at least two lines per pool, that
  `PersonalityPick(1)` cannot offer it while `PersonalityPick(2)` can (checked deterministically
  by capturing the pool handed to `weightedPick`), and that no `%{` placeholder reaches a
  player in any of the five pools.
- `AGENTS.md`: the "asserts nine personalities" note now says ten.

**Results.** `npm run check` exit 0 (76 files, 25,968 lines); `npm test` 134 passed, 0 failed;
UI smoke green including the new pager attempt; slowest tab refresh 1.92 ms.

**Not verified.** Still no client: the pager at 120% scale, the disabled contrast against the
panel, the tooltip's nine-line height, and whether the card sharp's weight (8 of ~148 at tier 2)
is the right frequency in real play are mock-verified only. `TESTING.md` step 19 is the check.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–19 in a live client — step 16 tooltips, 18 pager, 19 retention copy.
2. Roll-up visibility beyond the tooltip: a `Days` filter or a seven-day strip would make the
   totals browsing targets rather than a tooltip secret. Data already exists (`H.Days`).
3. Retention tuning after real play: 250 detail entries and 90 days may be too small for a
   daily player; the constants are `MAX_ENTRIES`/`MAX_DAYS` in `Modules/History.lua` and are
   asserted only through `H.Limits()`.
4. The card sharp should react to an actual back-room hand (a `backroom` flag on the save read
   by his greeting pools) — the integration is currently pure dialogue.
5. Keep `tools/sim_backroom.js`, `tools/bench_backroom.js` and the smoke timings in the loop.

## Iteration 30 — the history a long-lived save actually has

**Why.** Iteration 27 made retention honest, but the only place its totals appeared was a
three-line tooltip. A player with 4,000 sales had half their ledger described at them and no way
to browse it. The data was already in the save; it needed a surface.

**Changed.**
- `Modules/History.lua`: `H.DayPage(kind, limit, offset)` returns day rows newest first, narrowed
  to one kind (or `all`), paged by day; each row carries `count` (the filtered number),
  `totalCount` (the whole day) and the per-kind counts. `H.DayTotal(kind)` counts matching days
  without building rows, so the footer can page without work. `H.Days(limit)` is now a wrapper, so
  the tooltip keeps its three-line view.
- `UI/Tabs/History.lua`: a `By day` / `By entry` toggle. In day mode the same 60 rows show the
  date in the time column, "N entries aged out of the list" (or "N of M entries aged out" when a
  filter is narrowing), a per-kind breakdown in the detail line and the day's signed net in the
  amount column, through one shared `showAmount` so entries and days agree about green and red.
  The filter buttons narrow days too; the footer says "of N days" or "No days"; the empty states
  are separate copy for "nothing has aged out yet" and "no folded day held a <kind>".
  The row tooltip switches on `row.dayRow` and says the credits are the whole day's net and that
  entries still inside the newest 250 are counted in the entry view.
- `Modules/Diagnostics.lua`: `the day view pages folded history without double-counting` — 900
  sales over three days, then asserts the entry list is at its 250 cap, three day rows exist, the
  sale filter and the empty expense filter behave, page two holds only the oldest day, the summed
  day counts equal the entries folded (650) and the summed credits equal 650 × 4, and that reading
  the day view moved neither the entry list nor lifetime earnings/spending.
- `tools/smoke_ui.lua`: `the ledger reads by day as well as by entry` — seeds 360 sales across
  three days, toggles, asserts the label says days, the row shows a date, "aged out", a "sales"
  breakdown and a leading `+`, asserts the filtered-empty message and "No days", toggles back, and
  compares the day refresh against the entry refresh (the mock's font metrics dominate `SetText`,
  so an absolute budget would measure the harness).

**Results.** `npm run check` exit 0 (76 files, 26,175 lines); `npm test` 135 passed, 0 failed;
smoke green; slowest tab refresh 2.32 ms. Commit `14d81f0`.

**Not verified.** No client: the second header row's spacing, the day row's 64 px date column and
the toggle at 120% scale are mock-verified only. `TESTING.md` step 20 was written for this.

**Found while testing.** The mock's `SetText` costs ~5 ms per call, so a 60-row refresh measures
~500 ms there while the perf harness reports ~2 ms — the first version of the timing assertion was
measuring the harness, not the addon, and was replaced with the relative comparison.

## Iteration 31 — the card sharp becomes a person

**Why.** Iteration 29 gave the shop floor a back-room voice, but it was ten fixed lines. A
customer who reacts to nothing reads as a placeholder no matter how good the copy is.

**Changed.**
- `Data/Dialogue.lua`: `D.Context` now reads the newest hand from `db.backroom.log` (the table
  already keeps five) and sets `roomHot` / `roomCold` for a stake of 100 or more, won or lost;
  below that a penny hand is deliberately not a story. Greeting variants gained `roomHot` and
  `roomCold` ahead of `return`/`prefer`, so the sharp speaks about the pot before anything the shop
  could guess. Nothing new is stored and nothing is drawn from `math.random`.
- `Data/Personalities.lua`: `cardsharp.context` pools — `greetRoomHot`, `greetRoomCold`,
  `greetPrefer` (the item's category), `offerRich` / `offerCheap` (the bid against market value)
  and `refuseOver` (a counter past the customer's ceiling).
- `Modules/Diagnostics.lua`: `the card sharp reacts to the hand the shop played and what it holds`
  — asserts the pool name and the exact line for a won pot, a different line for a lost one, the
  threshold (a 50 gc hand falls back to the item), rich/cheap offers, an over-ceiling refusal
  matched against its pool with `{counter}` filled, and that a non-gambler with the same save gets
  no back-room voice.

**Results.** `npm run check` exit 0 (76 files, 26,305 lines); `npm test` 136 passed, 0 failed;
slowest tab refresh 2.35 ms. Commit `94de842`.

**Not verified.** Whether the sharp's table lines land at real frequency (weight 8 of ~148 at tier
two) and how the 100-credit threshold feels over a session. Both are play-test questions.

## Iteration 32 — the ledger can see the back room it shares a save with

**Why.** Inspecting what the new day breakdown would show for a gambler found a merger bug: the
table writes hands of 200 credits or more into the shop ledger as `kind = "backroom"`, but the
roll-up's counted kinds were sale/purchase/expense/market/achievement, so a folded day recorded the
hand in `count` and `net` while claiming no hands happened — and the ledger offered no filter for
them either. Two surfaces told different stories about the same day.

**Changed.**
- `Modules/History.lua`: `backroom` added to `COUNTED` and `ROLLUP_FIELDS`; `DayPage` rows carry
  `backroom`.
- `Core/Persist.lua`: the roll-up sanitizer keeps `backroom` (clamped, numbers only); a bucket
  written before the field existed normalizes to zero rather than being rejected.
- `UI/Tabs/History.lua`: an eighth caption — a **Back room** filter with its own empty state ("A
  hand worth 200 credits or more is written here") — and a two-row header: seven filters on the
  first line, the view toggle and the lifetime line on the second, so no caption clips. `ui.filters`
  is exposed so a smoke attempt can reach a caption by key.
- `Modules/Diagnostics.lua`: `back-room hands survive folding and can be filtered` — 300 hands and
  200 sales, then asserts the filter finds the 50 hands still in the list, the folded day keeps
  `backroom = 250` and `net = -500` with no invented sales, the day view reports the same day and
  count, a market filter stays empty, an imported bucket keeps a string count as 2, junk is
  dropped, a legacy bucket normalizes to zero, and lifetime counters do not move.
- `tools/smoke_ui.lua`: the day attempt now asserts the back-room caption exists and that its
  empty state reads correctly on a save that has never played a hand.

**Results.** `npm run check` exit 0 (76 files, 26,383 lines); `npm test` 137 passed, 0 failed;
smoke green; slowest tab refresh 2.06 ms. Commit `90e49ab`.

**Not verified.** The two-row header at 120% scale and whether "Back room" at 96 px is comfortable
in a non-English client. `TESTING.md` step 20 covers both.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–20 in a live client — step 19 (retention copy), 20 (day view, back-room
   filter) are the new gates and none of this pass has been rendered.
2. Retention tuning after real play: `MAX_ENTRIES = 250` / `MAX_DAYS = 90` in
   `Modules/History.lua` are asserted only through `H.Limits()`; a daily player may outgrow 90
   days of totals.
3. A seven-day strip above the ledger list (or on the dashboard) drawn from `H.DayPage` — the day
   view now makes that cheap, and it is the one piece of the roll-up still only visible on demand.
4. `Ledger` kind colours: back-room entries use the generic note icon; a dice icon for the
   `backroom` kind would tie the ledger's newest row to the table it came from.
5. Keep `tools/sim_backroom.js`, `tools/bench_backroom.js` and the smoke timings in the loop; the
   mock's `SetText` cost is the next thing to measure if the suite gets slow.

## Release 2.3.0 — the history the player can browse

Iterations 30–32, shipped as the 2.3.0 prerelease. Version 2.3.0 lives in
`package.json`, `GoblinPawnStars.toc` and `ns.VERSION`; `release.yml` builds
`GoblinPawnStars-2.3.0.zip` plus its SHA-256 and attaches both.

- Iteration 30: a paged **By day** view over folded history (`H.DayPage`/`H.DayTotal`).
- Iteration 31: the card sharp reacts to the newest back-room hand and to its own bid.
- Iteration 32: back-room hands are counted in folded days and get a ledger filter.

Tests on the released tree: `npm run check` exit 0; `npm test` 137 passed, 0 failed.

Release: https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.3.0

Known issues: no client has rendered steps 1–20 of `TESTING.md`. A first attempt at
automating this release (`.github/workflows/release-i30.yml`, run 46213723205) was
rejected by GitHub as an invalid workflow file and produced no jobs; the release was
then published through the repository's existing `release.yml` tag pipeline instead.

## Iteration 33 — seven days, the die, and honest numbers

**Why.** The day view made folded history browsable but not scannable: a week of trading had to be
read row by row, and a back-room hand looked exactly like a sale. The log also owed a decision on
the harness timing oddity from iteration 30.

**Changed.**
- `Modules/History.lua`: `H.WeekStrip(kind)` is `DayPage(kind, 7, 0)` — the strip is the first page
  of days, seven wide, so it cannot disagree with the pager. `H.KindIcon(kind)` maps `backroom` to
  `INV_Misc_Dice_02` and everything else to the note glyph.
- `UI/Tabs/History.lua`: a seven-chip strip above the list (date + signed credits, green/red tint,
  hover tooltip with the day's counts); the list moves from -60 to -82 to make room; back-room rows
  in the entry view wear the die and the table's gold; day rows under a filter wear the filter's
  icon. The strip is hidden in the entry view and disappears when the filter matches no day.
- `tools/bench_text.js`: measures the harness's text cost so the smoke's relative timing claim can
  be re-checked. Measured **21.9 µs per `SetText`** (plain call 5.4 µs, concat 2.6 µs) → a 60-row
  refresh is **≈ 1.31 ms**; the 500 ms an earlier run printed was a timing-source artifact.
- Tests: `the seven-day strip is the first page of days` (7 rows, newest first, identical to the
  day page, filter-aware, one-day and empty saves) and `back-room ledger rows wear the die`.
- `tools/smoke_ui.lua`: asserts the strip is shown in By day with a dated, signed first chip,
  hidden in By entry, and hidden when a day filter matches nothing.
- `CHANGELOG.md`: the 2.3.0 heading was pushed by CI with a hyphen; it is back to the file's em dash.

**Results.** `npm run check` exit 0 (76 files, 26,531 lines); `npm test` 139 passed, 0 failed; UI
smoke green; slowest tab refresh 1.93 ms.

## Iteration 34 — the table speaks outside its own tab

**Why.** Reading the merged flow showed a hole: a won hand leaves a pot on the felt, and nothing
outside the Back Room tab said so. Close the window, or reload, and the shop looks like it owns
nothing while it is owed money. The hand also settled in silence — the felt strip is inside a tab
the player may not be looking at.

**Changed.**
- `Modules/Backroom.lua`: `settle` toasts the outcome — a win names the pot and says it is still on
  the felt ("Take it or ride it"), a loss names the stake the house kept. Standing up before a
  throw is a refund, not a settlement, and stays silent.
- `UI/MainFrame.lua`: the sidebar button gained a badge; `ns.UI.RefreshSidebar()` derives it from
  `ns.Backroom.Pending()` on every frame refresh and tab change (nothing stored), and
  `ns.UI.TabButtons` is exposed for the smoke attempt.
- Tests: `a settled hand says so from the shop floor` captures `ns.UI.Toast` and asserts exactly
  one line for a won hand naming the pot, one for a loss naming the stake, none for a refund, and
  that taking the pot clears it. Smoke attempt `a waiting pot shows on the sidebar` sets a 750 gc
  pot, asserts the badge text and that it clears.
- `TESTING.md` step 21, `CHANGELOG` 2.4.0, `PROGRESS`, README/HANDOFF at 140 tests.

**Results.** `npm run check` exit 0 (76 files, 26,629 lines); `npm test` **140 passed, 0 failed**;
UI smoke green including the new badge attempt; slowest tab refresh 2.36 ms.

**Not verified.** No client: chip spacing and the dice glyph at 120% scale, whether a toast per
settled hand feels noisy in a long session, and whether the sidebar badge is legible at 80% scale
are mock-verified only. `TESTING.md` step 21 covers all three.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–21 in a live client — steps 19–21 are the new gates.
2. Retention tuning after real play: `MAX_ENTRIES = 250` / `MAX_DAYS = 90` are only asserted
   through `H.Limits()`; a daily player may outgrow 90 days of totals.
3. Give the strip a week boundary marker (the em dash between Sunday and Monday) once someone can
   look at it in game.
4. Back-room depth: the sharp now reacts to the last hand; the next step is a table-side reason to
   care about standing (a reputation line for hands played, not just won).
5. Add `tools/bench_text.js` to the release checklist so harness regressions are caught by number.

## Release 2.4.0 — iterations 33 and 34 shipped

- Tag `v2.4.0` at `286991bfaea8c302cdc32981df680cbfb093c6cf`, which is the head of
  `dev/2.1-back-room` and carries tree `5ae55b6db59ad695ae1732a1e1d2072ba19c5642` (identical to the
  validated local tree).
- Prerelease: https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.4.0 —
  release id 462013907, `draft: false`, `prerelease: true`.
- Assets: `GoblinPawnStars-2.4.0.zip` (3,463,740 bytes, sha256
  `4d23b264ecab099a43e11798ea8fd3f026abfe42343537ab3684dad334431462`) and its `.sha256` file.
  The downloaded ZIP was checked: one `GoblinPawnStars/` root, TOC reads `## Version: 2.4.0`, and
  the three new code paths (`WeekStrip`, `RefreshSidebar`, the settlement toast) are inside it.
- Path: the commit was carried to the branch as an `xz`+base64 bundle of one patch, applied by a
  branch-triggered job that ran `npm ci`, `npm run check`, `npm test`, `npm run package`, pushed
  `dev/2.1-back-room`, tagged, and created the release with `gh release create --prerelease` in the
  same job. Tag pushes made with `GITHUB_TOKEN` still cannot trigger `release.yml`, which is why the
  release is created inside the job that makes the tag.
- `main` untouched; the throwaway `ci/*` branches were deleted after the run.

## Iteration 35 — retention proved with numbers, and said out loud

**Why.** The 2.4.0 log owed a decision: "a daily player may outgrow 90 days of totals". Reading
the code shows the roll-up is bounded by *days*, not by entries, so the claim needed a real dataset
rather than a guess — and the player deserved to see the bounds the ledger was already keeping.

**Changed.**
- `Modules/History.lua`: `H.Retention()` returns the entry bound, the day bound, entries listed,
  days and entries folded, and the oldest day still on the books. Read-only, no new saved field.
- `UI/Tabs/History.lua`: the footer carries "Kept: %d listed, %d of %d days folded" in the by-day
  view only, with a tooltip stating both bounds and the oldest day.
- Test `the roll-up is bounded by days, so a long save cannot outgrow the list` drives 600 entries
  over 300 days through `History.Add`.
- Smoke asserts the retention line is shown, starts with "Kept: ", names the 90-day bound, and is
  hidden in By entry.

**Numbers (before → after; nothing is a rebalance).** `MAX_ENTRIES` 250 → 250, `MAX_DAYS` 90 → 90;
no payout, rake, stake or retention value moved. Dataset: 2 entries/day for 300 days = 600 entries.
Result: 250 stay listed (days 176–300), 350 fold into 175 day buckets, the roll-up trims to the
newest 90 of those (days 86–175 = 180 entries, 540 credits), oldest kept day `d086`, and
250 + 180 + 170 dropped = 600, so every entry belongs to exactly one place. The seven-day strip
still begins at the newest folded day (`d175`).

**Verdict on the open item.** The 90-day roll-up cannot be outgrown by entry count: it is keyed by
day and trimmed by day, so a daily player's totals are bounded by 90 buckets regardless of volume.
What that player does lose is the oldest day totals — by design, and now stated in the UI instead of
implied. No trim fix was needed; the caption and the test are the fix for the silence.

**Results.** `npm run check` exit 0 (76 files, 26,782 lines at that point); `npm test` 141 passed,
0 failed; UI smoke green with the retention assertions.

## Iteration 36 — standing for hands sat through

**Why.** The back room counted wins, losses, the run and the best hand, but a player on a losing
streak had no reason to stay: the header was a scoreboard, not a relationship, and the merged room
still read as a side table rather than part of the shop.

**Changed.**
- `Modules/Backroom.lua`: `STANDING` (five ranks at 0 / 5 / 15 / 40 / 100 hands) and
  `B.Standing(hands)`, derived from `wins + losses` on demand; `B.Record()` now carries `played`,
  `rank` and `nextAt`.
- `UI/Tabs/Backroom.lua`: a standing line under the record ("%d hands at this table - %s") with a
  tooltip counting wins and losses and the hands to the next rank; "no standing yet" before the first
  hand.
- Test `the room reads a player by the hands they sat through` walks all five ranks plus a
  0-win/5-loss case, checks `Record()` agrees, and checks nothing reached the books.
- Smoke attempt `the room reads a player by hands sat through`.

**Why derived, not stored.** A saved `standing` field would be a second source of truth for a number
that is already `wins + losses`, and it would grow exports for nothing. READING the schema invariant
(additive-only) and the economy invariant (no credits from a counter), deriving is the only shape
that cannot corrupt an old save or pay a credit. Losses buy standing on purpose: the room counts
hands, not win rates, so a bad night still moves the relationship forward.

**Results.** `npm test` 142 passed, 0 failed; both new smoke attempts green.

## Iteration 37 — the benchmark is a gate

**Why.** 2.4.0 measured `SetText` at 18–22 µs and then wrote the number in a document, which is
exactly the kind of fact that rots. A regression to ~8.3 ms per call is what produced the 500 ms
figure two sessions ago that looked like a bug.

**Changed.**
- `tools/bench_text.js` parses its own measurement and fails above **200 µs/call** (~10× the measured
  cost, tolerant of a slow CI box) or **12 ms per 60-row refresh** (~14× the measured 0.79 ms).
- `package.json`: `npm test` is now `run_tests.js && bench_text.js`; `npm run bench` runs the gate
  alone.

**Numbers.** Runs across this session: 13.1–21.4 µs/call and 0.79–1.29 ms per 60 rows (2.4.0:
18.1–21.9 µs and 1.1–1.3 ms) — the spread is the VM, not the code, which is why the budget is 10x.
Budgets: 200 µs and 12 ms. The smoke keeps its relative day-vs-entry assertion, because that measures
the harness's font metrics rather than the addon.

**Results.** `npm run check` exit 0 (76 files, 26,846 lines); `npm test` **142 passed, 0 failed**;
UI smoke green including the retention line, its hiding in By entry, and the standing line; slowest
tab refresh 2.36 ms; `bench: PASS - 13-21 us/call, 0.8-1.3 ms per 60 rows`.

**Not verified.** No client: the retention caption's fit in a narrow footer at 80% scale and the
standing line's placement under the record are mock-only. `TESTING.md` step 22 covers both, plus the
gate.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–22 in a live client — steps 19–22 are the new gates.
2. Rank-up feedback: standing currently changes the line and the tooltip only; a one-line notice when
   the room's regard moves would make the progression audible, and needs a toast width decision.
3. The strip's week boundary marker (the em dash between Sunday and Monday) once someone can see it.
4. Back-room depth after standing: a table-side reason to move up the rungs other than stake size —
   e.g. rung-specific lines that reference the standing rank.
5. Retention: consider raising `MAX_DAYS` only if a real save hits the 90-day wall in play; the
   numbers to decide with are now printed in the tooltip.

## Release 2.5.0 — iterations 35, 36 and 37 shipped

- Tag `v2.5.0` at `f613994fce00c231c5963a064625be24298b9270`, the head of `dev/2.1-back-room`,
  tree `60eb7596a48540caeb8232afe097836e87a1a73a` (identical to the validated local tree).
- Prerelease: https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.5.0 — release id
  462018204, `draft: false`, `prerelease: true`, published 2026-11-29T02:30:05Z.
- Assets: `GoblinPawnStars-2.5.0.zip` (3,467,366 B, sha256
  `694cae5b067366a535f85b8917f972db7ca890c52d94becbfc95611af54db957`) and its `.sha256`.
  The CI job rebuilds the archive from the tagged commit, so its byte hash differs from the local
  build (`b253b480…`) purely by ZIP timestamps: the two archives were extracted side by side, `diff -r`
  found no difference across all 92 files, and the sorted per-file SHA-256 digest of the contents is
  `0de7753e771de4ba9cc2fda10ebcd25d17833e4f774bceb127050ec6f636fc04` for both. The internal TOC
  reads `## Version: 2.5.0` and the archive has the single `GoblinPawnStars/` root.
- Path: one `xz`+base64 bundle of a single patch, uploaded in ten 1600-byte parts with each returned
  `blob_sha` compared to `git hash-object`; a branch-triggered job verified the bundle md5
  (`668c00d2cc3b4efb918d5353f9f23101`), applied it to `dev/2.1-back-room`, ran `npm ci`,
  `npm run check`, `npm test` (now including the benchmark gate), `npm run package`, verified the
  TOC version inside the ZIP, pushed the branch, tagged, and created the prerelease with
  `gh release create --prerelease --verify-tag`.
- `main` untouched; `ci/rel250` was deleted after the run.

## Iteration 38 — the room notices you, and reads you back

**Why.** Standing was a number and a rank in the header, and the log's top open item was that nothing
in the room reacted to it: a rank change went unannounced, and the four tables read as a price list.
The merged room still felt like a side table because nothing there had an opinion about the shop.

**Changed.**
- `Modules/Backroom.lua`: `settle` takes the rank index before the hand, computes it again after the
  increments and returns the new rank's name as a second return value; `B.Roll` carries it as
  `round.rankUp`. Nothing new is stored — the notice lives exactly as long as the round that made it.
- `Modules/Backroom.lua`: `RUNG_REGARD` and `B.RungLine(index)` give each table a line that depends on
  `B.Standing()`: strangers and known names read differently at the second, third and fourth tables,
  and the first table has no opinion on purpose. Rungs that do not exist return `""`.
- `UI/Tabs/Backroom.lua`: the felt's outcome label gains one gold line when `round.rankUp` is set
  ("The room has you down as X now."), cleared at the start of every action at the table; the stake
  ladder's tooltip gained the rung's reading above the shop-tier reason.
- Tests: `a rank change is announced once, at the table` and `the rungs read a player back`.
- Smoke: `a rank change shows at the table`, which plays a hand through the felt button.

**Not inflated.** The notice reuses the label the hand's outcome already uses (gold, 11 pt, wraps in
the 380 px felt column) and the life of that text — the next action replaces it. No new frame, no
timer, no saved field, no standing gate on any table: the rungs still deal to anyone who can pay.

**Results.** `npm run check` exit 0 (76 files, 27,008 lines); `npm test` 144 passed, 0 failed; UI smoke
green; slowest tab refresh 2.37 ms; `bench: PASS - 15.4 us/call, 0.93 ms per 60 rows`.

## Iteration 39 — the felt's label was holding the sentence

**Why.** The new smoke attempt plays a hand *through the felt button*, which no earlier attempt did,
and it failed immediately: `attempt to call a nil value (method 'SetText')` at the tab's talk refresh.
Reading the tab showed the cause — `ui.talk` was both the FontString and the last spoken sentence
(`ui.talk = line` in four places), so the first hand settled from the felt replaced the widget with a
string and the next refresh called a method on that string. A player who played one hand from the
button would have seen a Lua error, and the tab's copy would have stopped updating. Pre-existing since
the merge; no earlier harness path exercised it.

**Changed.**
- `UI/Tabs/Backroom.lua`: the sentence moved to `ui.lastLine` (initialised in `Create`), the four
  write sites follow it, and `Refresh` renders `ui.lastLine` with the existing default line when it is
  empty. `ui.talk` is only ever the FontString now.
- The existing smoke attempt was corrected to refresh the tab explicitly after clicking, because the
  mock's global refresh does not re-render a lazily built tab; the assertion still proves the notice
  appears and is dismissed by the next action.

**Results.** `npm run check` exit 0 (76 files, 27,008 lines); `npm test` **144 passed, 0 failed**; UI
smoke green including the corrected attempt; slowest tab refresh 2.37 ms; `bench: PASS`.

**Not verified.** No client: the two extra tooltip rows under the stake ladder, the notice's fit in
the felt column at 80% scale, and whether the message reads as a reward or as noise in a long session
are mock-only. `TESTING.md` step 23 covers the notice, the dismissal and the dealer line.

**Next steps, in priority order.**
1. Walk `TESTING.md` 1–23 in a live client — 19–23 are the new gates, and step 23 is the first that
   requires playing a hand from the felt rather than the slash command.
2. A short sound cue on a rank change (the room already has guarded cues for `coin` and `dice`).
3. Rung-specific table lines (not just tooltip readings) once someone can hear them in game.
4. The seven-day strip's week boundary marker.
5. Standing could eventually gate a table's *greeting* rather than its access; not before step 1.

## Release 2.6.0 — the room notices you (prerelease, verified)

- Version 2.6.0 in `package.json`, `GoblinPawnStars.toc` and `ns.VERSION`; CHANGELOG, PROGRESS,
  TESTING (new step 23), README/HANDOFF test counts updated.
- Commit `683fa61` on `dev/2.1-back-room` (tree `8ad00256`), landed as `007fc6bd` after CI applied the
  bundle; annotated tag `v2.6.0` (`ba8ac78a`) points at `007fc6bd`.
- Release `v2.6.0`: https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.6.0
  (id 462024299, `draft: false`, `prerelease: true`, created 2026-11-29T02:43:34Z) with
  `GoblinPawnStars-2.6.0.zip` (3,470,542 B) and `GoblinPawnStars-2.6.0.zip.sha256` attached.
- Local ZIP sha256 `e7d71b8ad1e6e95954fadf86494cf89880c37c089df53c5ce0cbffcfe4d4a9ea`; the attached asset
  is `813f9fa58c222501da124e4e0efb434ca4551a8e201e965dd8ee9a54afa3f8b2` and its published `.sha256`
  matches it. CI rebuilds the archive, so the byte hash differs by zip timestamps only — extracted
  contents are identical (92 files, digest `c117d02fbc5ad99b06dff424486cec8628a06056c2fcb297b176b781bb8d2ad0`
  for both) and the TOC inside reads `## Version: 2.6.0`.
- Gate in the publishing job: `npm ci && npm run check && npm test && npm run package`, TOC grep, then
  push, tag and `gh release create --prerelease --verify-tag`. Workflow run 46217102748 (CI on the
  staging branch) and the `release-260` run both succeeded; `ci/rel260` and `ci/log260` are deleted.
- `main` untouched at `8934b7f5e7d13f8ec76c5b715dd1eea547e8d4a9`.
- **Caveat, unchanged:** no WoW client has rendered any of this. `TESTING.md` steps 1–23 stay the gate;
  step 23 is the first that plays a hand from the felt rather than the slash command.

## Iteration 40 — the room clears its throat

**Why.** Iteration 38 gave a rank change words; it still sounded like any other hand, so the moment
the room learns your name was the one moment nothing distinguished it.

**Changed.**
- `Modules/Sound.lua`: a `rank` cue (`UI_WARSONG_ALERT` → `ACHIEVEMENT_MENU_OPEN` → `IG_MAINMENU_OPEN`),
  built on the same guarded SOUNDKIT table as every other cue.
- `UI/Tabs/Backroom.lua`: the settling hand plays `rank` **instead of** coin/loss when that hand
  crossed a rank, so the moment is one sound rather than two; ordinary hands are untouched.
- Tests: `the rank cue is real and stays quiet when sound is off` (resolves a real kit id, plays once,
  silent when `settings.sound = false`, invented cues never play). The smoke attempt now also asserts
  the crossing hand's cue list ends in `rank` and never stacks `coin`/`loss`.

**Results.** `npm run check` exit 0 (76 files, 27,039 lines); `npm test` **145 passed, 0 failed**; UI
smoke green; slowest tab refresh 1.92 ms; `bench: PASS - 13.3 us/call, 0.80 ms per 60 rows`.

**Not verified.** No client: whether `UI_WARSONG_ALERT` reads as a reward at a card table, or is too
loud for a repeated event, is untested by ear. `TESTING.md` step 23 now covers the cue and the mute.

## Release 2.7.0 — the room clears its throat (prerelease, verified)

- Version 2.7.0 in `package.json`, `GoblinPawnStars.toc` and `ns.VERSION`; CHANGELOG, PROGRESS,
  TESTING and README/HANDOFF counts updated.
- Commit `b6b3ceba` on `dev/2.1-back-room` (tree `f8c59b36`), landed as `682fea83` after the publishing
  job applied the bundle; the release and tag `v2.7.0` were created from it, and the tag was then
  fast-forwarded onto this record commit so the tag, the release and the head of
  `dev/2.1-back-room` name the same commit.
- Release `v2.7.0`: https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.7.0
  (id 462027222, `draft: false`, `prerelease: true`, created 2026-11-29T02:50:19Z) with
  `GoblinPawnStars-2.7.0.zip` (3,471,423 B) and its `.sha256` attached.
- Local ZIP sha256 `7fce76dbe03597910c09567d625867d68943a0cd152f0beb64daf5f97ee6314c`; the attached asset
  is `b5d8c60d9434e2bfc5b5c721860e135373c1affeb922945882d992f79523a925` and its published `.sha256`
  matches it. As with 2.6.0 the byte hash differs only by zip timestamps — extracted contents are
  identical to the local build and the TOC inside reads `## Version: 2.7.0`.
- Gate inside the job: `npm ci && npm run check && npm test && npm run package`, TOC grep, push, tag,
  `gh release create --prerelease --verify-tag`. Workflow runs 46217594749/46217594865 succeeded;
  `ci/rel270`, `ci/log270`, `ci/rel260` and `ci/log260` are all deleted, and no staging branch remains.
- The ZIP attached to the release was built from the code commit (`682fea83`); the record commit above
  it changes only this log, so the tag and branch head agree without changing any shipped file.
- `main` untouched at `8934b7f5e7d13f8ec76c5b715dd1eea547e8d4a9`.
- **Caveat, unchanged:** no WoW client has rendered or sounded any of this. `TESTING.md` steps 1–23
  remain the gate.

## Next steps, in priority order

1. Walk `TESTING.md` 1–23 in a live client. 23 now covers the rank notice, its dismissal, the rung
   readings, the rank cue and muting; it is the highest-value remaining work and needs a client.
2. Rung-specific spoken lines (the room's tables saying different things when a regular sits, not only
   tooltip readings) — needs step 1 first so the copy can be heard.
3. The seven-day strip's week boundary marker.
4. A "what changed" line in the welcome frame for returning players, driven by `ns.VERSION`.
5. Standing gating a table's *greeting* rather than its access — only after 1 and 2.

## Iteration 41 — the room, the week, and a release path that cannot be skipped

**Why.** The log's top three queued items were all "the addon knows something it does not say": the
room's regard only appeared in tooltips, the ledger's strip had no sense of a week, and a returning
player was never told the build had changed. Underneath them sat the release problem this session was
told to fix first: tags pushed with the workflow token never fired the tag-triggered `release.yml`, so
green commits could exist with no downloadable release.

**Changed.**
- `Data/Backroom.lua`: four `regardN` pools (one per standing rank from 2 up), spoken rather than
  shown, and deliberately table-agnostic because the greeting is spoken wherever the player sits.
- `Modules/Backroom.lua`: `B.OpeningKey(firstSit)` returns `greeting`/`open` for a stranger and
  `regard2..5` for a shop the room already knows, from the same derived `B.Standing()`. Nothing stored.
- `UI/Tabs/Backroom.lua`: the sit-down line asks `OpeningKey` instead of hard-coding the two stranger
  pools.
- `Modules/History.lua`: `H.WeekOf(day)` derives a week from the stored `YYYY-MM-DD` key (days since
  the epoch, split into sevens, Hinnant's civil-date arithmetic), and `H.WeekStrip` sets `weekStart` on
  the row where the week differs from the older row beside it. No new saved field, no second calendar.
- `UI/Tabs/History.lua`: a 2 px gold texture on the marked chip and one extra tooltip line. Nothing
  moves: a strip with no boundary in it renders exactly as before.
- `Modules/Clock.lua`: `CHANGE_NOTES` and `C.UpgradeNote(db)` build the one line a returning player
  sees, from `db.lastSession.version` (already saved) against `ns.VERSION`; `PLAYER_LOGIN` prints it
  and then overwrites `lastSession`, which is what makes it once-per-version by construction.
- **Release pipeline:** new `.github/workflows/release-dev.yml` — on every push to
  `dev/2.1-back-room` (and on dispatch) it validates, packages, checks the ZIP's single root and TOC,
  skips docs-only pushes, bumps the patch itself with `tools/bump_version.js` when the addon changed
  under a version that is already released, tags a version that does not exist yet, and publishes a
  non-draft prerelease with the ZIP and its checksum. `tools/release_notes.js` takes the notes from
  CHANGELOG.md and refuses to write notes for a version the TOC does not carry. `tools/bump_version.js`
  updates TOC, `ns.VERSION` and `package.json` and fails if the three ever disagree.

**Bugs fixed in this pass.** The three new headless tests failed first: `expectTrue` does not exist in
this harness (`expect` does), the version-line test compared against the version currently shipping
(so it could never be an "update"), and the week test assumed any seven days cross a boundary — seven
aligned days are exactly one week, so the fixture now spans ten days to put a turn inside the strip.
The smoke attempt also asserted the felt was *not* sitting after a sit; it now asserts it is.

**Results.** `npm run check` exit 0 (76 files, 27,256 lines, TOC 76 files listed); `npm test`
**148 passed, 0 failed**; UI smoke green including the new `the week marker on the ledger strip` and
`the table says what it thinks of a regular`; slowest tab refresh 2.93 ms; `bench: PASS - 20.8 us/call,
1.25 ms per 60 rows`. ZIP `dist/GoblinPawnStars-2.8.0.zip` has a single `GoblinPawnStars/` root and a
TOC reading `## Version: 2.8.0`.

**Not verified.** No client: the regard lines have never been heard, the 2 px mark has never been
seen at 80 % or 100 % scale, and the update line has never been read in a chat frame. `TESTING.md`
step 24 covers all three.

## Release pipeline audit (2.8.0)

- **What was wrong.** `release.yml` fires on `push: tags: v*`. Tags pushed by a workflow's
  `GITHUB_TOKEN` do not start workflows, and this repository has no git credentials for an agent, so
  every iteration had to bridge its commit through a throwaway `ci/*` branch and then publish from
  inside that job. That worked, but it meant the release existed only if the agent remembered the
  second half, and a plain `git push` of a tag by a token would silently produce no release.
- **What runs now.** `release-dev.yml` triggers on the development branch itself, so the commit that
  carries the change also carries the release. It is idempotent (`gh release view` before creating,
  `git rev-parse` before tagging), refuses to overwrite a release, and bumps the patch when a version
  is reused instead of publishing a second release for the same tag.
- **What actually blocked the first attempt.** The bridge job pushed the 2.8.0 commit and GitHub
  rejected it: *"refusing to allow a GitHub App to create or update workflow `.github/workflows/release-dev.yml`
  without `workflows` permission"*. A `GITHUB_TOKEN` can never gain that permission, so no workflow can
  push a commit that adds or edits a file under `.github/workflows/`. The fix is structural, not a
  retry: the code commit ships through the bridge *without* workflow files, and workflow files are
  committed to `dev/2.1-back-room` by an app/user token that does have the permission. That is how
  `release-dev.yml` itself landed (commit `259e518f`), and every future workflow edit must land the
  same way.
- **Trigger verification, for real.** The app-token commit `259e518f` was a normal push to
  `dev/2.1-back-room`, and it started run **46219830709** of `release-dev` (conclusion: success)
  without anyone dispatching it. So the `push` trigger is proven, not assumed. The earlier plan to
  publish 2.8.0 by dispatch became unnecessary and was not used.

## Delivery — 2.8.0 (first release from the automated pipeline)

- **Release:** https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.8.0 —
  `draft: false`, `prerelease: true`, published 2026-11-29T03:19:53Z.
- **Tag:** annotated `v2.8.0` (object `872ceb3`) resolving to commit `259e518f`, which was the head of
  `dev/2.1-back-room` when it was published. `main` is still `8934b7f` and untouched.
- **Assets:** `GoblinPawnStars-2.8.0.zip` (3,475,630 bytes, sha256
  `87a06682d6e3c3e8534c93ec696448a00a269b2a7809786d8e0c091d85b42df1`) and
  `GoblinPawnStars-2.8.0.zip.sha256`; the downloaded archive hashes to the same value, holds 92 files
  under one `GoblinPawnStars/` root, and its TOC reads `## Version: 2.8.0`. The wheel of fortune: the
  archive contains the iteration-41 code (`regard2` pool, `CHANGE_NOTES`, `WeekStrip`).
- **Why the ZIP hash differs from the local build** (`5ced47…`): zip stores per-file timestamps, so two
  builds of the same tree are never byte-identical. The contents are what is compared, and they match.
- **Next time:** pushing an addon change to `dev/2.1-back-room` without bumping the version will make
  the workflow bump the patch itself and publish that. Pushing docs only will find the addon unchanged
  against the newest tag and publish nothing, which is the intended guard.

## Iteration 42 — a save that lies about its types

**Why.** The mission asks for the merger's SavedVariables and initialization to be investigated before
more features, and the audit found the load pass trusting the *type* of everything it found. `normalize`
rebuilt missing keys and scrubbed tables (`historyRollup`, `regulars`, `recentLines`, `encounterRecent`),
but a scalar that was present with the wrong type survived. That is exactly the shape of a half-written
save, a hand-edited one, or an import from another build, and the failure is not cosmetic: `credits` is
added to on every sale, and `Backroom.Eligible` compares `campaign.paid` — a string there throws
`attempt to compare number with string` inside the click that opens the room.

**Changed.**
- `Core/Persist.lua`: `repairScalars(target, template)` walks `defaults()` after `U.applyDefaults`, reads
  numeric strings with `tonumber`, and replaces anything still unreadable with the schema default. It
  runs on every path that loads data (`DB.Init`, `DB.Sync`, `DB.Scratch`, `DB.Reset`, `DB.Import`), so
  the repair is the same one for a login, a reload and a paste of a broken payload.
- `Modules/Clock.lua`: the once-per-version line gains its 2.9.0 note.
- Tests: `a save that lies about its types still boots` and `a save from before the back room still
  loads`, both of which fail on the 2.8.0 tree (the first on its very first assertion).

**Results.** `npm run check` exit 0 — 76 files, 27,333 lines, TOC 76 files; `npm test` **150 passed,
0 failed**; UI smoke green; slowest tab refresh 2.56 ms; `bench: PASS - 19.9 us/call, 1.19 ms per 60
rows` (budgets 200 µs / 12 ms). `dist/GoblinPawnStars-2.9.0.zip` has a single `GoblinPawnStars/`
root, 101 entries and a TOC reading `## Version: 2.9.0`; local sha256
`465d813af41b1eb3453c94391680fd33a729998430cee73b2b853e6ffe3c361c`. No new saved fields, no new panels, no gameplay numbers touched: a value
that was already the right type is never rewritten.

**Not verified.** No client. The repair has never met a real corrupted save, only the fixtures above;
`TESTING.md` remains the gate.

**Release — verified, not assumed.** https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.9.0
(`draft: false`, `prerelease: true`, published 2026-11-29T03:26:39Z) by `release-dev` run **46220338926**,
conclusion success.
- Annotated tag `v2.9.0` (`738c29c`) resolves to commit `f3920307`, which is the head of
  `dev/2.1-back-room`; `main` is still `8934b7f` and untouched.
- Assets: `GoblinPawnStars-2.9.0.zip` (3,477,539 bytes) and its `.sha256`. The downloaded archive hashes
  to `ec5a243a702907f6333de5f60af441fac5d96a290ac16ea0bc6cf680aaafbb6e`, which is what the published
  checksum file says, and the archive contains one `GoblinPawnStars/` root, a TOC reading
  `## Version: 2.9.0`, the `repairScalars` pass and the new test. The local build hashes differently
  (`465d813a…`) because zip stores per-file timestamps; contents are what was compared.

**Pipeline note.** This push went through the `ci/push290` bridge, and a bridge push is made with a
workflow `GITHUB_TOKEN`, which never starts another workflow — so the release run was dispatched by hand
on the branch head. The `push` trigger itself is already proven (it published v2.8.0 from commit
`259e518f` at 03:19:53Z without any dispatch). Either path produces the same release; the dispatch is
only needed when the commit lands through a token push.

## Iteration 43 — the quiet-state audit

**Why.** The backlog's top item was the risk that no click-through can reach: event registration across
the merged systems, timer and `OnUpdate` leaks, SavedVariables growth across reloads, multiplayer
handling, and customer-generation edges. None of it is visible in a screenshot, so it was turned into
harness checks.

**What the audit found.**
- **One real defect: `Loot.Events()` built a new event frame on every call.** Four events
  (`PLAYER_ENTERING_WORLD`, `BAG_UPDATE_DELAYED`, `PLAYER_LOGIN`, `GET_ITEM_INFO_RECEIVED`) were
  registered per build, so a second caller would have run every bag scan twice. The scans diff bag counts
  and are idempotent, so no item could be counted twice — the cost was duplicate work and a frame that
  grew with each rebuild. It now returns the frame it made (`Modules/Loot.lua`).
- **No timer or `OnUpdate` leak.** Exactly one frame in the whole addon owns an `OnUpdate` script, and it
  is the clock's. The minimap button installs its handler only while dragging and clears it on stop; the
  animation cache is weak-keyed per region (fixed in an earlier iteration). This is now a test, so a
  second polling frame fails the suite.
- **No SavedVariables growth.** Forty consecutive save → decode → normalize cycles of the same shop
  encode to the same byte count, and the queue, the table's hand log, the 250-entry ledger, the
  six-entry anti-repeat memory and the regulars list all stay inside their caps. The 30-minute sim
  corroborates it: 18,954 characters for a full export, 3,055 for the compact save.
- **No multiplayer surface to audit.** There is no `SendAddonMessage`, no prefix registration and no
  `C_ChatInfo.Send` anywhere in the addon, so message ordering, dedup and desync cannot occur. That is
  now enforced by a source scan in `npm run check` rather than by memory.
- **Customer generation held.** `TrySpawn` refuses with no stock or a full queue, `cleanCustomer` already
  drops a counter or queue entry whose stock record is gone, and the sim's idle probe ended with an empty
  queue and only completed sales.

**Changed.** `Modules/Loot.lua` (memoized event frame), `tools/mock_wow.lua` (records frames, events and
unregisters for the tests), `Modules/Diagnostics.lua` (three new tests), `tools/check_syntax.js` (static
boundary audit), `Modules/Clock.lua` (2.10.0 note), version 2.10.0.

**Results.** `npm run check` exit 0 — 76 files, 27,409 lines, TOC 76 files, forbidden-API audit clean;
`npm test` **153 passed, 0 failed**; UI smoke green; slowest tab refresh 2.17 ms;
`bench: PASS - 14.0 us/call, 0.84 ms per 60 rows`. The registration test was run against the 2.9.0 tree
with the fix reverted and failed exactly there (`152 passed, 1 failed`), then passed again with it.

**Not verified.** No client. Nothing here was watched in game: the registration count is the mock's, the
single `OnUpdate` is the mock's, and the save-size stability is the harness codec's. `TESTING.md`
remains the gate, and a real bag change on a live client is still the only proof that one scan is enough.

**Release — verified by download.** https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.10.0
(`draft: false`, `prerelease: true`, 2026-11-29T03:38:07Z) by `release-dev` run **46221230768**,
conclusion success, event `workflow_dispatch` on `dev/2.1-back-room`.
- Annotated tag `v2.10.0` (`43b4d5c`) resolves to commit `67c1c4ec`, which is the head of
  `dev/2.1-back-room`; `main` is still `8934b7f5`.
- Assets: `GoblinPawnStars-2.10.0.zip` (3,479,755 bytes) and its `.sha256`. The downloaded archive hashes
  to `9234d08938cbd1ed533897af4d2892b2a0735ceec4c958ec86939d8c89570c7f`, exactly what the published
  checksum says; inside it are one `GoblinPawnStars/` root, a TOC reading `## Version: 2.10.0`, the
  memoized `Loot.Events` and the three new audit tests.
- **Token path.** This commit landed through a `ci/push2100` bridge, so it was pushed with a workflow
  `GITHUB_TOKEN` — and that token cannot start another workflow, which is why the release run was
  dispatched on the branch head rather than triggered by the push. The push trigger itself is proven
  elsewhere (it published v2.8.0 from `259e518f` with no dispatch). The bridge also needed two repairs of
  its own: one bundle piece lost a byte in upload (caught by the job's md5 check) and two pieces were
  missing from the first commit; both were re-sent in 600-character pieces and every blob hash was
  compared against `git hash-object` before the run.

## Iteration 44 — each table's own reaction

**Why.** Backlog item three from 2.8.0's ranked list, and the last piece of the Deathroll personality
work: iteration 41 taught the sit-down line what the room thinks of you, but the reaction when the hand
resolves was one pool per result for every table. At a table that names you, the moment with the most
feeling in it was the most anonymous.

**Changed.**
- `Data/Backroom.lua`: six new pools — `win2`/`lose2` for Sable (short book, no triumph), `win3`/`lose3`
  for Old Gristle (gravel, the pit remembers worse nights), `win4`/`lose4` for Baron Vex (lending a
  coat, explaining the hand to somebody else). Only `{pot}` and `{stake}` are used, so a table can never
  invent a number the hand did not have.
- `Modules/Backroom.lua`: `B.ReactionKey(base, index)` returns `base..<rung>` when that pool exists and
  the room's `base` pool otherwise. Nothing is stored; an old save reads what it always read.
- `UI/Tabs/Backroom.lua`: the felt's post-hand toast asks for the rung's reaction instead of the room's.
- `Modules/Diagnostics.lua`: `each table reacts in its own voice`.
- `TESTING.md` step 25, `Modules/Clock.lua` 2.11.0 note, version 2.11.0.

**Results.** `npm run check` exit 0 — 76 files, 27,507 lines, TOC 76 files, forbidden-API audit clean;
`npm test` **154 passed, 0 failed**; UI smoke green; slowest tab refresh 1.98 ms;
`bench: PASS - 14.3 us/call, 0.86 ms per 60 rows`. With the three addon files reverted to 2.10.0 the new
test fails exactly there (`153 passed, 1 failed — the table cannot choose a rung's reaction`) and passes
again with the change.

**Not verified.** No client. Nobody has read these lines at a real table: the pool selection, the
placeholder fill and the "never another table's name" rule are the harness's, and the toast is only known
to be built, not to be legible at 80 % UI scale. `TESTING.md` step 25 is the gate for that.

**Release.** v2.11.0 — https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.11.0 —
published by `release-dev.yml` on the app-token commit that carries the backlog update (no dispatch and
no workflow-token bridge for that commit, so the branch `push` trigger is what ran it). Run id, tag
commit and the downloaded checksum are appended to this entry once the download has been checked.

**Release — verified by download.** https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.11.0
— `draft: false`, `prerelease: true`, published 2026-11-29T03:47:38Z by `release-dev` run **46221917985**,
conclusion success, **event `push`** on `dev/2.1-back-room`, head `a6b8525`. No dispatch and no
`workflow_dispatch` input: the branch push started it.
- **Token path, plainly.** The code commit (`3b306ec`, "each table reacts to a hand in its own voice")
  landed through the `ci/push110` bridge (run **46221810038**, success), i.e. pushed by a workflow
  `GITHUB_TOKEN`, which GitHub will not let start another workflow. So the commit that *fired* the
  release was the backlog rewrite `a6b8525`, pushed straight to `dev/2.1-back-room` with the app token.
  That push triggered `release-dev` on its own — the first time this campaign has had a release run
  start from a push rather than a manual dispatch.
- Annotated tag `v2.11.0` resolves to commit `a6b8525`, the head of `dev/2.1-back-room` and two commits
  above the code change it ships. `main` is still `8934b7f5`; v2.8.0, v2.9.0 and v2.10.0 are untouched.
- Assets: `GoblinPawnStars-2.11.0.zip` (3,482,200 bytes) and its `.sha256`. The downloaded archive hashes
  to `913c9131ad4f4e21e50d9e3a4bbc35655a1f2c047cafbecb74543873c7a39257`, exactly the published checksum;
  inside are one `GoblinPawnStars/` root, 101 entries, a TOC reading `## Version: 2.11.0`,
  `function B.ReactionKey`, the `win4` pool and the text of `each table reacts in its own voice`.

## Iteration 45 — the update card says what changed

**Why.** Backlog item two, and a placeholder in a shipped window: the splash's "what's new" card had
not been updated since 1.7.5. A player returning after any 2.x release was told "Polish, fixes and a
smoother first ten minutes." while the login line in chat knew the real answer. The two surfaces were
separate tables, which is why they drifted.

**Changed.**
- `Data/Changelog.lua` (new): one entry per build this branch shipped (2.8.0 → 2.12.0) with a `line`
  for the login message and 2–4 `bullets` for the card.
- `Modules/Changelog.lua` (new): `Compare` (numeric dotted versions), `Line`, `Bullets`, `Since`,
  `Newest`. `Since(previous)` answers with the newest note a save has not seen; a save on this build or
  from a newer one gets nil, never a fake update.
- `Modules/Clock.lua`: `CHANGE_NOTES` deleted; `UpgradeNote` asks `ns.Changelog.Line(ns.VERSION)`.
- `UI/WelcomeFrame.lua`: `WHATS_NEW` deleted; the card's four rows are built empty and filled at show
  time; the subtitle now carries the real transition (`FROM v2.11.0 TO v2.12.0`) instead of repeating
  the panel title; a build with no note falls back to the introduction panel rather than filler text;
  `Headline()` and `BulletCount()` expose what the card is saying.
- `Modules/Diagnostics.lua`: four tests. `tools/smoke_ui.lua`: the update splash must have a headline
  naming this version and at least two changes. `TESTING.md` step 26, version 2.12.0.

**Results.** `npm run check` exit 0 — 78 files, 27,710 lines, TOC 78 files, forbidden-API audit clean;
`npm test` **158 passed, 0 failed**; UI smoke green; slowest tab refresh 1.96 ms;
`bench: PASS - 15.2 us/call, 0.91 ms per 60 rows`. With the two new files removed and `Clock.lua`,
`WelcomeFrame.lua` and the TOC put back to their 2.11.0 contents, the new tests fail on that tree —
`154 passed, 4 failed` (no changelog module; nil index; no data) — and pass again with the change.

**Not verified.** No client. Nobody has looked at the card: the four-row fit, the wrap at 110
characters and the apostrophes in "WHAT'S NEW" are the harness's building blocks, not a rendered frame.
The smoke run builds the splash under the mock and reads its text back; it does not prove the layout, the
font size or the animation. `TESTING.md` step 26 is the gate.

**Release — verified by download.** https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.12.0
— `draft: false`, `prerelease: true`, published 2026-11-29T04:08:26Z by `release-dev` run **46223440196**,
conclusion success, **event `push`** on `dev/2.1-back-room`, head `f653a85`. No dispatch.
- **Token path, plainly.** The tests and the code landed through two throwaway bridges — `apply-113`
  (run 46223001807) and `apply-114` (run 46223292769) — i.e. workflow-token pushes, which GitHub will
  not let start another workflow. The commit that *fired* the release, `f653a85` ("data: finish the
  changelog history for 2.8.0 – 2.12.0"), was pushed straight to the branch with the app token, and
  `release-dev` started on that push by itself.
- Annotated tag `v2.12.0` (`e447274a`) resolves to commit `f653a85`, the head of `dev/2.1-back-room`.
  `main` is still `8934b7f5`; v2.8.0, v2.9.0, v2.10.0 and v2.11.0 keep their original tags, assets and
  timestamps.
- Assets: `GoblinPawnStars-2.12.0.zip` (3,486,407 bytes) and its `.sha256`. The downloaded archive hashes
  to `34ede5e96c8f0b894809b87b508ea0f49cf28c7ada25ad7d6d0dd4073acd09d0`, exactly the published checksum;
  inside are one `GoblinPawnStars/` root and 103 entries, a TOC reading `## Version: 2.12.0`,
  `Data/Changelog.lua` with the 2.8.0 entry, `Modules/Changelog.lua` with `function C.Since`, and the text
  of `the card never speaks in placeholders`.
- The no-duplicate guard is unchanged: the previous push of an addon-only backlog edit published nothing,
  and this run published exactly one new prerelease.

## Iteration 46 — the shop window is opaque

**Evidence.** The first real client captures: three 2.12.0 screenshots (Dashboard, The Deed, Back Room) at
`/gallery` scale, taken with nameplates up. Every surface in them leaks the world: "Fathom", "Kevin Cute"
and "Gwenn Acha - Hand of Vecna" read across the shop header and its STOCK column; chat text sits inside
the Dashboard's "TODAY AT THE SHOP" card; the Deed's ledger and the Curious Collection panel show the
background scene through them; the back room's felt, house rules and stats do the same.

**Diagnosis.** Not strata: `UI/MainFrame.lua` already sets `DIALOG`. A WoW backdrop is a texture tinted by
`SetBackdropColor`, so the effective opacity is texture alpha x tint alpha; the wood/parchment textures are
not opaque, so the inner area of every panel stayed translucent no matter the tint.

**Changed.** `UI/Theme.lua`: a `SOLID` table (window 1, panel 0.99, inset 0.97, parchment 0.99),
`T.StyleAlpha(style)` to read it, and an opaque base fill created at `BACKGROUND` sub-level -8 for every
decorated frame, kept even when `SetBackdrop` is unavailable. `Modules/Diagnostics.lua`: one test — every
style at least 0.95 opaque, an unknown style still readable, and `T.Decorate` attaching the base fill.

**Results.** With the 2.12.0 theme restored the new test fails: `158 passed, 1 failed` — "the theme cannot
say how solid its surfaces are". With the change: `npm run check` exit 0 (78 files), `npm test`
**159 passed, 0 failed**, UI smoke green, slowest tab refresh 2.49 ms,
`bench: PASS - 21.1 us/call, 1.27 ms per 60 rows`. Version 2.13.0 in TOC, `ns.VERSION` and `package.json`.

**Not verified.** The fix is reasoned from screenshots of the *previous* build; nothing in 2.13.0 has been
rendered in the client. Whether 0.97 is enough under a bright scene, whether the base fill fights the
backdrop's rounded border, and how it looks at 80 % and 120 % scale all still need a client. `TESTING.md`
step 27 records the check.

**Seen in the same screenshots, not fixed here** (ranked into `TODO.md`): the Dashboard's four stat tiles
repeat the header's credits and reputation, and four 174 px tiles plus the five-button row are wider than
the 700 px content area, so the right column and "Stock Bags Now" clip at the window edge; the Deed's
"Open a Franchise (Pay)" label overflows its button and the ledger card renders empty; the back room's
stake ladder sits under the throw cards and its right-hand stats overlap the banner; the sidebar footer
prints the version over the "SHOP STANDING" line.

**Release — verified by download.** https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.13.0
— `draft: false`, `prerelease: true`, published 2026-11-29T06:19:00Z by `release-dev` run **46232889480**,
conclusion success, **event `push`** on `dev/2.1-back-room`, head `36a7c9c0`. No dispatch.
- Annotated tag `v2.13.0` (`57f367f7`) resolves to commit `36a7c9c0`, the dev head. `main` is still
  `8934b7f5`; v2.8.0 … v2.12.0 keep their tags, assets and timestamps.
- Assets: `GoblinPawnStars-2.13.0.zip` (3,488,365 bytes) and its `.sha256`. The downloaded archive hashes
  to `25890397db95c3bc11d198f74784022bd023c05ab1ebe467e894dfc35b3cbfbc`, exactly the published checksum;
  inside are one `GoblinPawnStars/` root and 103 entries, a TOC reading `## Version: 2.13.0`,
  `function T.StyleAlpha`, `frame.baseFill = base`, the text of `the shop window cannot be read through`,
  and the 2.13.0 changelog entry.
- Token path: the fix, test and docs landed through the throwaway bridge `apply-116` (run 46232793791,
  workflow token, which cannot start another workflow); the commit that fired the release, `36a7c9c0`
  ("data: record 2.13.0 in the changelog"), was pushed with the app token and `release-dev` started on it
  by itself. The tree at `36a7c9c0` reads `159 passed, 0 failed` locally (blob `1ce58da6` verified
  identical to the committed file).
