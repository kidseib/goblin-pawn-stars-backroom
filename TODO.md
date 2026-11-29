# TODO — ranked backlog

Current shipped state: **v2.11.0** on `dev/2.1-back-room` (releases: v2.8.0 … v2.11.0).
`main` is still `8934b7f5` and is not merged: the development branch is the shipping line.
`TESTING.md` is the gate — no WoW client has rendered any of this, so every step is still unverified
in game.

## Next (highest value first)

1. **A first live pass of `TESTING.md` 1–25.** Twenty-five steps written for a client nobody has
   opened the addon in. Steps 1–3 (fresh install, first crate, first sale) matter most: they decide
   whether the welcome window, the starter crate and the first customer read as a working shop.
2. **The welcome window's “what changed” line.** 2.8.0 added a one-line chat note per version; the
   welcome window (which a returning player actually sees) still says nothing about what is new. It
   should carry the same `CHANGE_NOTES` line, styled as a single muted line above the credits, and
   disappear when there is nothing to say.
3. **Standing-gated greetings for the shop floor.** The back room knows your standing; the walk-in
   customers do not. A shop the room calls “the room's problem” should occasionally be recognised by a
   customer before they reach the counter — one line, derived from `stats.sales`, no stored field.
4. **Back-room economics probe.** `sim_30min.js` never sits down at a table. A headless probe that plays
   200 hands across the four rungs and prints stake/rake/refund totals would catch a rake or cap drift
   that no unit test expresses.
5. **Ledger filter for hands.** Hands already reach the ledger at Sable's stake and up; the ledger's
   filter row has no “The table” chip, so a hand can only be found by reading rows.

## Known limits

- No client: layout at 80 %/100 % scale, font legibility, sound cues and the animation fallbacks have
  never been seen or heard.
- The macro journal is a fallback path only; it deliberately omits the live queue and the ledger's
  detail. `TESTING.md` step 9 covers what it can restore.
- `tools/sim_30min.js` and `tools/sim_campaign.js` are probes, not acceptance tests: they print numbers
  and assert nothing.
