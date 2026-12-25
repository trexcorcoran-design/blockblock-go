# blockblockgo v1.4.1

Impossible Edition hotfix.

## Fixed

- **Impossible Edition no longer ends a run while the stack is still low.**
  When a garbage row rose from the bottom, the game checked the active piece
  against the stack using the wrong block coordinates. That pushed the piece
  far above the ceiling and showed **GAME OVER** even with plenty of room on
  the board. The check now uses the piece's own blocks, so a garbage rise lifts
  a resting piece only as far as it needs to go and play continues.
- Spawn collisions and the Top-Out Shield rescue for a blocked spawn had the
  same coordinate mix-up. A spawn now tops out only when the spawn cells are
  truly occupied, and a shield clear that frees a blocked spawn keeps the
  waiting piece falling.

Everything from v1.4.0 is included: Tournament mode, 2–8 player multiplayer,
and Power-Up as a multiplayer mode.

**https://trexcorcoran-design.github.io/blockblock-go/** — reload the page to
get this update; saves, names and settings are kept.
