# blockblockgo v1.4.3

LAN multiplayer reliability and tournament fixes.

## Fixed

- **LAN tournaments no longer stall when a bout is decided.** Before, a bout
  only advanced after *both* players had finished their run, so when one
  player reached the 40-line goal the other could keep playing and the winner
  waited indefinitely. Now the first player to reach the goal wins the bout at
  once: the opponent's run stops immediately, the loser sees the eliminated
  panel, the winner advances, and the next round (or the final result) starts
  without waiting for the beaten player to report. If both players top out,
  lines, score and time decide the bout as before, and a player who leaves
  hands the bout to the opponent by walkover.
- **Waiting and eliminated players can watch the live bouts.** The tournament
  waiting panel now shows the two live boards side by side with each player's
  lines and score, and a **WATCH ANOTHER MATCH** button cycles through the other
  bouts in the round when more than one is running. When the local player is
  beaten mid-run, their board stops at once and the eliminated panel opens
  with the live view for the rest of the round.

## LAN stability

- **Devices stay awake during a LAN session.** The host and every player keep
  their screen and system on from the lobby through the match and standings,
  so a laptop or phone no longer falls asleep in the middle of a LAN game.
- **Long pauses no longer drop players.** The LAN peer timeout is tuned so a
  silent host or guest survives far longer stalls (a slow moment or a brief
  Wi-Fi hiccup) before being disconnected, while a peer that is really gone is
  still removed.
- **The host stays in control of the match.** The host's pause menu and
  waiting panels offer **RETURN TO LOBBY**, which brings everyone back to the
  LAN lobby while keeping them connected so a late player can still join, and
  **LEAVE MATCH** now asks first, offering **RETURN TO LOBBY** or **LEAVE &
  CLOSE LAN GAME**.
- **Clearer LAN messages.** When the host closes the lobby on purpose, guests
  are told so instead of seeing a generic disconnect. If the host's device
  really drops, the message explains that the host may have quit or left the
  Wi-Fi, and an unreachable host or an already-started match get plain-language
  explanations.

## Notes

- Everything from v1.4.2 is included: the update checker proxy and fallback
  fixes and plain-language network errors, plus v1.4.1's Impossible Edition
  fix and v1.4.0's Tournament mode, 2–8 player multiplayer and Power-Up as a
  multiplayer mode.
- The browser build stays Pass & Play only and is updated to v1.4.3 on the
  website below.

**https://trexcorcoran-design.github.io/blockblock-go/** — reload the page to
get this update; saves, names and settings are kept.
