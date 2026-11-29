# Testing Goblin Pawn Stars 2.2.0 in-game

This is the live-client pass for **The Deed**. The headless suite already covers the
economy and state math; this checklist covers what mocks cannot: real macros,
SavedVariables, textures, fonts, layout, and whether the campaign feels right.

If something fails, [open an issue](../../issues) with the exact chat/toast text, what
you clicked, whether it happened after `/reload` or a full client restart, your UI
scale, and any Lua error.

## The back room (new in 2.0.0, deepened in 2.1.0)

1. Play until the second cartel payment is settled. Open the shop with `/gps`, go to the
   **Back Room** tab: the curtain should now be open and Nib Copperthumb listed at 50 gc.
2. Pick the 50 gc stake and press **Sit down**. Your wallet should drop by 50 immediately
   and the felt should show a ceiling of 100 with the die in your hand.
3. Press **ROLL**. You should see your throw and the house's answer, and the ceiling
   should fall to the house's number. Keep throwing until someone rolls a 1. A 1 should
   be red in the strip, end the hand, and either pay the doubled stake less 8% (you win)
   or leave the stake on the felt (you lose).
4. Sit down again and press **Sit out** before throwing: the stake must come back.
   Throw once, then press **Forfeit**: the stake must stay gone, and the button must not
   refund anything.
5. Sit down, throw once, then `/reload`. The tab must show the same live hand with the
   same stake and ceiling — the stake is escrowed, and reloading must not hand it back.
6. Check the ledger: a won or lost hand writes one **Backroom** line with the pot, the
   house cut or the stake as its amount.
7. Buy a tier upgrade and confirm the next table (Sable the Fence, 200 gc) becomes
   selectable; a table the shop is too small for must stay visible but greyed out.
8. Win a hand and check the pot sits on the felt with **TAKE** and **RIDE** beside it.
   Take it: the wallet gains the pot and the felt clears. Win again and ride: the next
   hand's stake is the whole pot and the wallet does not move. Lose the ride and the
   pot is gone with nothing refunded.
9. Hover every stake button, including the greyed ones: each must say its opponent, its
   opening and the reason it is unavailable.
10. Throw a hand, then `/reload` while the pot is pending. The pot must still be on the
    felt, takeable, and no second hand may be opened until it is resolved.
11. Click the felt itself (not the button) to throw; right-click must do nothing.
12. Before the second cartel payment, the back room must say how many payments the Deed
    has taken, and its main button must open the Deed tab.
13. Win at Sable's table or deeper and confirm one **Backroom** line reaches the shop
    ledger; win at the Dock and confirm it does not.
14. Ride a pot until it passes 100,000 gc (at the Baron's table this takes about a dozen
    wins in a row). The RIDE button must go dark and read "too big for the table", the odds
    line must name the ceiling, and the table must say a line about not covering it. TAKE
    must still pay the whole pot.
15. Play twenty hands and listen for repetition: the table must not say the same line twice
    in a row, the first sit of a session must sound like a greeting, and a third straight
    win or a 1,000 gc pot must get its own line.

## What is proven, and what is not

Proven, from a clean clone of `main` with `npm ci`, `npm run check`, `npm test` and
`node tools/sim_30min.js` all exiting 0: the Lua 5.1 parse (76 files, 25,529 lines),
the TOC, the **127-test headless suite** (including the four macro-journal tests), the
UI smoke pass over every tab and overlay, and the scripted 30-minute plus 10-minute
idle simulation. All of it runs in fengari against mocked WoW APIs.

Not proven: **no part of this addon has ever been executed inside a World of Warcraft
client.** There is no live frame rate, frame time, memory, texture, font, macro
permission or SavedVariables result yet. Every step below is unrun, and this file will
keep saying so until someone reports back.

## Before you start

- Install `GoblinPawnStars-2.0.0.zip` from the
  [v2.0.0 release](https://github.com/kidseib/goblin-pawn-stars-backroom/releases/tag/v2.0.0).
  The folder layout must be
  `Interface/AddOns/GoblinPawnStars/GoblinPawnStars.toc`.
- `/gps version` should report **2.2.0** and interface **16001**.
- `/gps test` should report **127 passed, 0 failed**. The macro-journal tests skip
  themselves in the live client so they never touch your real macros; the journal is
  tested for real in the cold-restart pass below.
- Run `/console scriptErrors 1` before testing.
- Run `/gps report` once and keep the output; it is the first thing to paste into
  a bug report.
- The journal keeps up to 12 macros in one committed generation
  (`GPSA01`–`GPSA12` or `GPSB01`–`GPSB12`). A save briefly writes the other generation
  before retiring it, one macro per tick, so a full save can take a few seconds and
  must never freeze the window. The journal no longer needs free slots: when the macro
  list refuses a new name it rewrites the generation it already owns and sheds stock,
  then the museum list, to fit — the header stays clean and `/gps journal` shows
  `trimmed`. Do not rename or delete the `GPSA`/`GPSB` macros while testing. `/gps reset` removes them. A save written by
  1.6.3 or earlier lives in `GPSJ01`–`GPSJ24`; it is read once and retired by the next
  save.
- **Loading is automatic but bounded.** A login reads the macro list at most four
  times, a few seconds apart, then settles; the header shows `loading saved shop`
  while it runs. Until it settles, the addon refuses to save over a journal it has not
  read. **Settings → Auto-load** turns the login load off, and **Settings → Backup &
  Restore → Load saved** (press twice) repeats one read on demand either way.

## 1. Cold-restart journal restore

1. Start clean with `/gps reset` twice within 20 seconds (the first call only warns).
2. Make progress: sell a few items, then note **credits, sales, tier, and stock count**.
3. Open **The Deed** and click **Checkpoint Now**. Expect a toast like
   `Journal saved: N chunks.` and a footer reading `Journal: N chunks · saved 0s ago`.
4. `/reload` once; state should survive the soft reload.
5. Quit the client completely, restart it, and log back in. Chat prints
   `Loading your saved shop…`, the header reads **loading saved shop**, and within
   about half a minute the journal loads on its own. Expect
   `Progress restored from the macro journal (...)` — not `Your stall is open.` — and
   then `Welcome back · … gc · … waiting · … stock.` with the restored numbers, plus a
   clean header. Verify credits, stock, tier, sales, campaign payments, museum, and
   Marta state. `/gps journal` should say `loaded this session (login)`.
6. Repeat the cold restart with **Settings → Auto-load** off: nothing is read, chat
   prints `Saved shop not loaded.`, the header reads **load progress**, and **Save
   Now** refuses to write. Then open **Settings → Backup & Restore → Load saved**,
   press it twice, and expect `Saved run loaded.` on the button row.

Expected, not bugs: the ledger and live customer queue are intentionally omitted, very
large stock can be trimmed (the footer says `inventory trimmed`), and the next customer
may take about 8 seconds to arrive.

**Report:** journal empty/error text, different credits, or progress silently resetting
after login.

## 2. Payment immediately after a restore

1. Straight after the cold restart — before any sale or `/reload` — open **The Deed**.
2. With 1,500+ gc, click **Pay 1,500 gc** immediately.
3. Expect payment **1 of 3**, 1,500 deducted, Snix's first-note story, and the museum
   and Marta sections unlocking.
4. `/reload` and confirm the Deed still shows **1 of 3**, with both sections unlocked.

This is the regression test for the stale-database bug: the first action after a
journal restore must write to the restored save.

## 3. `/gps reset`

1. `/gps reset` once; it warns and asks for a second confirmation within 20 seconds.
2. Wait at least 21 seconds, then `/gps reset` once; it should warn again.
3. `/gps reset` twice within 20 seconds. Expect
   `Shop reset. The goblin council has confiscated everything.`
4. Verify credits are back to 250 and stock, tier, upgrades, staff, museum, Marta,
   achievements, campaign, and prestige are cleared. No `GPSA`, `GPSB` or `GPSJ`
   macros should remain.
5. `/reload` and confirm the shop is still fresh — old progress must not return from the
   journal.
6. Optional: repeat from **Settings → Backup & Restore → Reset all progress** (click
   twice; the confirmation disarms after 8 seconds).

## 4. Three-note Deed flow

The amounts are fixed: **1,500 → 6,000 → 25,000** (32,500 total). There is deliberately
no cheat command, so the final note is the slow part. If you already have a save with
enough credits, export it first under **Settings → Backup & Restore**, then import it on
the test character.

1. With under 1,500 gc, **Pay** is disabled and clicking it does nothing.
2. Pay note 1 (1,500): progress becomes **1 of 3**, the button relabels to
   `Pay 6,000 gc`, and the museum and Marta unlock with the first story beat.
3. Pay note 2 (6,000): progress becomes **2 of 3** and Marta's second-visit setup line
   appears.
4. Pay note 3 (25,000): the header reads `Paid in full: 32,500 / 32,500 gc`, the Pay
   button disappears, and **Keep the Shop Open** and **Open a Franchise** appear.

Check the whole panel at your normal UI scale: title, story, amounts, and footer should
not clip or overlap.

## 5. Museum — The Curious Collection

Unlocked after the first payment.

1. Five slots: **weapon, gem, cloth, ore, misc**, each requiring quality 2+.
2. A slot with no matching stock shows `No item`; with matching stock, **Donate** is
   clickable.
3. Donate one item and confirm the **Inventory** stack drops by exactly one unit, the
   row shows the donated item name and `Donated · ...`, and no real bag item changes.
4. A quality-1 item and a wrong-category item must both be refused.
5. Complete all five: the footer gains `Museum +5%` and the total offer bonus rises by
   5.
6. The donated pieces must survive `/reload` and a cold restart.

## 6. Marta Copperpin

1. She unlocks after payment 1. The Deed section explains why she cannot come
   (`Not ready`, `Locked`, or `Marta is already at the shop`).
2. **Invite Marta** needs stock and a free waiting slot. Click it; the toast reads
   `Marta Copperpin is waiting at the counter.` and a named Dwarf customer appears.
3. Serve her through the normal haggling window. Serving advances the visit count and
   shows the visit story (`visit 1 of 3`, and so on).
4. After the third visit: `Marta's story is complete...`, the footer gains `Marta +3%`,
   and the button becomes `Story complete`.
5. Rejecting her must not advance the story, and her visits must be normal stock-backed
   sales — no free credits.

## 7. Endings, endless, and franchise

1. After the final payment, click **Keep the Shop Open**; the shop continues with
   credits and stock intact, and the Deed shows the endless ending.
2. Click **Open a Franchise** once; the label becomes `Click again to confirm`. Click
   again; expect `Franchise 1 opened. A new deed begins.`
3. Verify the reset:
   - Credits are back to **250** plus a starter crate; stock, tier, upgrades, and staff
     are reset.
   - **Kept:** museum donations and their +5%, Marta's visits and +3%, achievements, and
     settings.
   - Prestige level is 1 (+5% offers) and the new deed is **Payment 1 of 3** at 1,500.
4. Immediately `/reload` and cold-restart: franchise level, museum, and Marta must all
   persist (this exercises the deferred-reset journal path).
5. Open a second franchise later; the offer bonus should become +10% and the museum and
   Marta should still carry over.

## 8. Corrupted journal (safe replacement)

1. Save once so a committed generation exists (**Checkpoint Now**), then quit the
   client completely.
2. In the macro window, edit one of those macros — `GPSA01`–`GPSA12` or
   `GPSB01`–`GPSB12` — by deleting a few characters from the payload, or by replacing
   the whole body. Keep the macro name.
3. Start the client and log in. The header reads **loading saved shop** during the
   bounded load. Expect the warning
   `Saved shop could not be loaded (journal payload is corrupt)` (or
   `journal is incomplete`), and within the four attempts the load settles.
4. Check that the load actually settled: the header leaves **loading saved shop**,
   `/gps journal` reports no error, and the shop is one coherent state — either the
   restored run or the fresh 250 gc stall, never a mix of both.
5. Make one sale, then `/gps verify`. It must succeed and name the generation it wrote,
   which proves the corrupt save was replaced instead of blocking writing for the rest
   of the session.
6. Restart the client once more and confirm the replacement save loads.

The corrupt journal itself is lost; **Settings → Backup & Restore → Export** is the
way back. Report the exact warning text and what `/gps journal` printed.

## 9. Save state, motion and layout (1.7.0)

1. The header now ends with a save state. A fresh session reads **save pending**
   until the first five-minute save; it must then read **saved 0s ago**. Autosaves
   wait until the shop window is closed and no customer is at the counter, so close
   the window and wait before expecting one. If it settles on **save error** or
   **save off**, run `/gps journal` and paste the result.
2. Run `/gps verify`. It should print **Save verified — generation A/B verified: N gc,
   N sales, N stock stacks**, and the header should then read **saved 0s ago**. If it
   fails, the message names the field that differs (credits, tier, sales, served).
3. Log out (not `/reload`) and back in. Expect the **Welcome back** line with credits,
   waiting customers, stock and how long ago the save landed.
4. `/gps motion` should stop fades, pulses and walk-ins. Run it again to turn them back on;
   the UI must stay fully usable with animations off.
5. `/gps uicheck` at 0.8, 1.0 and 1.2 UI scale. It must print **no window sits
   off-screen**; if it names a window, screenshot it at that scale.
6. Make the first sale on a fresh save. The first three customers are scripted; the low
   preset should be a comfortable win so a new player learns the haggle.
7. Freeze check with a full stockroom: fill the shelves, then `/gps journal`. A save
   reports **took N ms**; confirm the client does not hitch when it runs with the
   window closed. A logout or `/gps verify` runs the same batch immediately and may
   be slower.
8. Long-session check: leave the shop open with auto-sell running for ten minutes. The
   client must stay as responsive at the end as at the start; the credits number pulses
   on every sale and must not build anything up.

## 16. Tooltips explain every number

Hover each of these and check the tooltip appears with readable text and closes when the mouse
leaves:

| Where | Expect |
| --- | --- |
| Dashboard credit, sales, best-sale tiles | a definition, lifetime totals, and "never touches your gold" on credits |
| Upgrades tier stats line and the Upgrade button | what each stat means, what the next tier unlocks, the shortfall when short |
| Any upgrade row and its Buy button | level, per-level effect, next price, and the tier that unlocks it |
| Market row (not the bar) | the percentage of book value, the demand and event parts, the active event, the request bonus |
| A market row's Stock button | Inventory opens filtered to that shelf |
| Customers queue row, Talk and the cross | who is waiting, the piece and its book value, patience, what dismissing does |
| Customers event button with nothing happening | that nothing is happening, and why |
| History row and the lifetime line | full date and category, signed amount, what earned/spent/expenses contain |
| Achievement row | goal, progress, percentage, and the title or what is left |
| Settings, every switch and button | the scope of the switch, the pace rule with the current interval, the scale range |

## 17. Empty states tell the truth

Sell everything and dismiss anyone waiting. The Customers queue must say the shelves are bare and
name the Wholesaler, the dashboard counter toast must say the same, and Inventory must offer both
looting and the Wholesaler. Stock one piece and the friendly "one will wander in soon" line returns.

## 18. The ledger pages, and a wave-off reads right

Sell enough that the History tab holds more than sixty entries (or `/gps test` in a scratch save).
Open History: the footer must read "1-60 of N", "Older >" must be lit and "< Newer" dim. Click
Older until the last page: both the count and the rows must agree, no row may repeat between two
pages, and Newer must walk back to the top. Switch to a filter with no entries — Sales before the
first sale, say — and the empty line must name that filter rather than the generic one.

Then have a customer waiting, hover their row, and press ×. The visitor line on the Customers tab
and the dashboard toast must say they were waved off by the shopkeeper, not that they got tired of
waiting. Let another customer time out and that one must still say they got tired of waiting.

## 19. Retention tells the truth

Sell enough to fill the ledger past 250 entries (or import a large save with
`/gps import`). On the History tab: the footer counts the list, the lifetime tooltip must state
that the newest 250 entries are kept in full and that older days survive as totals, and the last
three day totals must appear with an entry count and a signed credit figure. Reload and check the
same numbers are still there, that the lifetime earned/spent/expenses figures did not change, and
that nothing in the ledger reads as if it were complete when it is not.

At 120% UI scale, hover the pager: the disabled arrow must be readable (dimmed, not blank), the
page label must not touch either button, and clicking the lit arrow must move exactly one page.

## 20. The ledger reads by day

On the History tab press **By day** (second header row, left of the lifetime line). With a save
that has folded entries you must see one row per day: the date, "N entries aged out of the list",
a per-kind breakdown and the day's signed credits in the amount column. The footer must count days
("1-12 of 12 days") and the pager must walk days without repeating one. Hover a day: the tooltip
must say the credits are the whole day's net and that entries still inside the newest 250 are
counted in the entry view. Press **By entry** and the same rows must come back as transactions.

Now press **Back room**: with hands of 200 credits or more they must appear; without
them the empty state must say a hand worth 200 credits or more is written there. Press **By day**
with Back room still selected — the day rows must count hands ("3 of 9 entries aged out") and the
breakdown must include back-room hands. Reload: the numbers must be identical, and the lifetime
earned/spent/expenses figures must not have moved.

## 21. Seven days, the die, and a pot on the felt

In the By day view, a strip of seven chips must sit above the list: short date plus the day's
signed credits, green for a gain and red for a loss, newest on the left. The leftmost chip must be
the same day as the first row of the list below it; hovering a chip must state the entries aged
out and that the credits are the day's whole net. Press **Back room** while in By day: the strip
must drop to days that actually held hands, and with no hands on record it must disappear rather
than show empty chips. Press **By entry**: no strip.

Sell a mix of goods and play one deathroll hand worth 200 credits or more, then open History: the
hand's row must wear the dice icon and gold text, distinct at a glance from sale rows above and
below it. Settle another hand and a toast must announce it — a win states the pot and that it is
still on the felt, a loss states the stake the house kept. Stand up before throwing and there must
be no toast at all.

Win a hand and close the shop window without taking the pot: the Back Room entry in the sidebar
must carry a gold count of the pot. Take the pot and the count must go. Reload with the pot still
on the felt and the count must still be there.

## What to send back

- `/gps test` summary line.
- Exact chat/toast/error text for anything unexpected.
- Whether it happened after `/reload` or a full client restart.
- UI scale and a screenshot of the Deed tab if anything looks clipped.
- Pacing feedback: was the first note affordable, did the second compete with upgrades,
  and did 25,000 feel like a goal rather than a wall?

## Known gaps

- No screenshots or layout checks are possible without a client; the Deed tab, tooltips,
  fonts, and textures have only been reviewed in the mock harness.
- SavedVariables loading is broken on the current Forever beta, which is why the macro
  journal exists. Once Blizzard fixes it, re-test the normal save path.

## 22. What the ledger keeps, and how the room reads you

Open History, press **By day**. The footer must read "Kept: N listed, M of 90 days folded" and the
line must vanish in **By entry**. Hover it: the tooltip must state the 250-entry bound, the 90-day
bound and the oldest day still on the books, or say that nothing has folded yet.

Open the Back Room with no hands on record: the header must read "no standing yet". Play five hands
(wins and losses both count) and the line must become "5 hands at this table - a face at the table",
with a tooltip counting wins and losses and naming the hands to the next rank. Reload: the same line
must be there, because it is derived from the record and never stored separately.

Run `npm test` and confirm its last line is `bench: PASS`; a slower machine raises the numbers, but
the run must still pass under 200 us per text update.

## 23. The room noticing you

Open the Back Room with four hands on record and press until a fifth hand settles (a win or a loss
both count). The felt's message must gain one gold line: "The room has you down as a face at the
table now." Do anything else at the table — sit down, take a pot, walk — and the line must go. Settle
three more hands at the same rank and it must not come back. The crossing hand must sound different
from a normal hand — the war-song alert rather than the coin or loss cue — and muting sound in
Settings must silence it too.

Hover each stake button: the tooltip must end with what that table makes of you ("Sable takes your
stake, but not your name", "Baron Vex has never heard of your shop"), and those lines must change as
the standing line in the header changes.

Then play a hand from the felt button (not `/gps`) and check the chat frame and the tab: no Lua error,
and the dealer's line under the room text must still be there after the hand.

## 24. The room, the week and the update line

Sit down in the back room at each standing rank (four hands, fifteen, forty, a hundred) and listen to
what is said before the throw. A stranger gets the old sit-down line; a face at the table gets "Back
again"; a regular gets the runners nodding; a name the house knows gets the room going quiet; the
room's problem gets "Sit wherever". No line may name a table other than the one you sat at.

Open the ledger, switch to By day, and look at the seven-day strip: the day a new week begins carries
a thin gold mark on its left edge, and no other day does. Hover that day: the tooltip says "Starts a
new week in the ledger." Reload with a strip that spans no boundary and no mark appears.

Update from an older build and log in: the chat shows one line, "Updated · vX → vY · ...", once. Type
`/reload` and log out and back in: it must not appear again for the same version.

## 25. Each table's own reaction

Play one hand at Sable, one at Old Gristle and one at Baron Vex — win one and lose one at each if you
can. The line in the chat toast and under the room text must be that table's: Sable's short book, the
pit's gravel, Vex's lamp and his excuses. The generic room lines ("The die comes up one", "The pot
slides your way") belong to Nib only; if a named table ever speaks one, this step failed.

Check that no reaction names a different table (Sable must never say "the Baron"), and that the felt
still shows the pot the hand actually paid: the numbers in the line come from the same odds the wallet
used, so a line reading "368 gc" must sit next to a 368 gc pot.

## 26. The update card says what changed

Log in on a save from the previous build (set `GoblinPawnStarsDB.settings.welcomeVersion` to an older
version, or update from a real older install). The splash opens on the "what's new" card: the headline
reads `WHAT'S NEW IN v2.12.0`, the subtitle reads `FROM v<old> TO v2.12.0`, and the rows list real
changes from this build — never "Polish, fixes and a smoother first ten minutes."

Check the card fits: four rows, no text touching the panel border, no clipped apostrophe in the
headline, and no row wrapping past two lines at your UI scale. Open it again with `/gps welcome` later in
the same session: the subtitle should read `THANK YOU FOR COMING BACK` and the card should still name
this version. A save from a *newer* build must not open the card at all.

## 27. Nothing reads through the window

Stand somewhere busy with nameplates up (a city, a raid entrance) and open `/gps`. Check each tab in turn:
the header, every card, the Deed's ledger, the back room's felt and house rules, and the Settings list must
be opaque — no NPC or player name, no subtitle, no chat line and no world geometry visible *through* them.

Then check the edges: the base fill must not square off the backdrop's rounded border, and the window's
gold border must still read at 80 %, 100 % and 120 % scale. Turn the camera onto a bright surface (snow,
lava) and repeat — a panel that only looks solid over a dark scene is not solid.
