# TODO — ranked backlog

Current shipped state: **v2.13.0** on `dev/2.1-back-room` (releases: v2.8.0 … v2.13.0).
`main` is still `8934b7f5`. `TESTING.md` is the gate.

The backlog below is now ordered from the **three live-client screenshots of 2.12.0** (Dashboard, The Deed,
Back Room), which are the first real client evidence this project has had.

## Next (highest value first)

1. **Dashboard layout overflows its content area.** Four 174 px stat tiles span 720 px and the five-button
   row is wider still, inside a content area of roughly 700 px: the right edge clips, "Stock Bags Now" is
   cut, and the bottom row sits on top of the customer card. Fix the column maths against the real content
   width and let the row wrap rather than clip.
2. **The Dashboard's tiles duplicate the header.** Credits and reputation are printed twice, one above the
   other, while SALES and BEST SALE carry the only new information. Give the second row its own facts.
3. **The Deed is unreadable in place.** "Open a Franchise (Pay)" overflows its button, the ledger card
   renders as an empty box, and the Curious Collection panel is offset from the card above it.
4. **The back room's felt is crowded.** The stake ladder sits directly under the throw cards, the "On the
   felt" line collides with them, and the right-hand record overlaps the banner text.
5. **Sidebar footer overlap.** The version string and "SHOP STANDING" print on top of each other, and the
   error pips sit in the same corner.
6. **Journal size error still to be proven and bounded.** "journal is too large, even without stock" is
   the `shrinkSnapshot` refusal in `Core/Journal.lua`; SavedVariables demonstrably survives restarts, so
   the journal needs a degradation ladder that cannot refuse, plus a report of what a save tier dropped.
7. **Deathroll stake matrix.** Assert exact wallet deltas for every rung at `stake-1`, `stake`, `stake+1`,
   plus Take, Ride, ride-cap, reload mid-hand and repeated hands.
8. **Mid-hand feedback.** `Roll()` still resolves both throws in one call; the felt should show the die
   land and settle on the same numbers.
9. **Notification modes.** Full / Minimal / Off, persisted, one router in front of arrivals and toasts.
10. **A live pass of `TESTING.md` 1–27**, starting with steps 1–3 and step 27.

## Known limits

- No client in this session: 2.13.0's opacity fix is reasoned from 2.12.0 screenshots, not rendered.
- `docs/screenshots/` is an HTML render gallery, not client captures. Replace it with real ones when the
  visual pass is done.
- `tools/sim_30min.js` and `tools/sim_campaign.js` print numbers and assert nothing.
