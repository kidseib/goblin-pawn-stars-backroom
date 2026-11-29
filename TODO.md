# TODO — ranked backlog

Current shipped state: **v2.12.0** on `dev/2.1-back-room` (releases: v2.8.0 … v2.12.0).
`main` is still `8934b7f5` and is not merged: the development branch is the shipping line.
`TESTING.md` is the gate — no WoW client has rendered any of this, so every step is unverified in game.

## Next (highest value first)

1. **A first live pass of `TESTING.md` 1–26.** Twenty-six steps written for a client nobody has opened
   the addon in. Steps 1–3 (fresh install, first crate, first sale) matter most.
2. **The back room has no mid-hand feedback while the die is in the air.** `Roll()` resolves in one
   call, so a hand is over before the felt can show whose turn it is. A held "throwing" state — the
   transcript row already exists — would let the tab show the throw land instead of snapping to the
   result. This is the largest remaining gameplay-feel gap in the merged Deathroll.
3. **Standing-gated greetings for the shop floor.** The back room knows your standing; the walk-in
   customers do not. A shop the room calls "the room's problem" should occasionally be recognised by a
   customer before they reach the counter — one line, derived from `stats.sales`, no stored field.
4. **Back-room economics probe.** `sim_30min.js` never sits down at a table. A headless probe that plays
   200 hands across the four rungs and prints stake/rake/refund totals would catch a rake or cap drift
   that no unit test expresses.
5. **Ledger filter for hands.** Hands reach the ledger at Sable's stake and up; the ledger's filter row
   has no "The table" chip, so a hand can only be found by reading rows.

## Known limits

- No client: layout at 80 %/100 % scale, font legibility, sound cues and the animation fallbacks have
  never been seen or heard.
- `Data/Changelog.lua` starts at 2.8.0. Older versions fall back to the newest note shown to the card,
  which is why a returning 1.7.x player sees the current build's changes rather than a 1.7.5 note.
- The macro journal is a fallback path only. `TESTING.md` step 9 covers what it can restore.
- `tools/sim_30min.js` and `tools/sim_campaign.js` are probes: they print numbers and assert nothing.
