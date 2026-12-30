# blockblockgo v1.4.4

Topping out now loses, and every multiplayer match can pick its line goal.

## Changed

- **Topping out means losing.** In every multiplayer format — Pass & Play
  Race and Tournament, and LAN Race and Tournament — a topped-out run can
  never win. If a player tops out in a LAN Race, they are out and the last
  player still running wins at once; if everyone tops out, the match ends with
  no winner. In a Tournament, topping out loses the bout immediately: the
  opponent advances right away (even before finishing their own run), a
  first-leg top-out in Pass & Play hands the bout over without a second run,
  and if both players top out the bout has no winner; a final with no winner
  crowns no champion. Lines and score no longer decide anything when a run
  ended on a top-out.
- **Choose how many lines you need to win.** Pass & Play and the LAN host
  lobby (both the host setup card and the connected host lobby) now offer
  **20, 25, 30, 35, 40 or 50 lines**, with 40 still the default. The host's
  choice is carried into the lobby, sent to every connected player, used by
  the match itself, shown in the rules text, handoff cards and announcements,
  and kept when returning to the lobby for a rematch. LAN guests see the
  host's line goal and cannot change it.
- **Clearer no-winner results.** A party, LAN race or tournament where
  everyone topped out now says **NO WINNER** / **NO CHAMPION** instead of
  awarding the win to whoever had more lines. The pass-through row for a
  skipped second run reads "(opponent topped out)", and the Credits screen
  describes the new rules.

## Notes

- Everything from v1.4.3 is included: the LAN tournament and stability fixes,
  the live view for waiting and eliminated players, keep-awake and return-to-
  lobby controls, and the proxy/network error fixes from v1.4.2 and earlier.
- Multiplayer stays 2–8 players, pure stacking with no garbage attacks, and
  never touches local leaderboards, stats or milestones. LAN still uses ENet
  on port 47800 and UDP broadcast discovery on port 47801 with no accounts or
  internet play.
- The browser build stays Pass & Play only (Race and Tournament, now with the
  selectable line goal and top-out-loses rules) and is updated to v1.4.4 on the
  website below.

**https://trexcorcoran-design.github.io/blockblock-go/** — reload the page to
get this update; saves, names and settings are kept.
