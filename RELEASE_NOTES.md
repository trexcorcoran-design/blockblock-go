# blockblockgo v1.2.1

A small polish update: clearer visuals, a leaderboard name choice after **every**
finished run (win or game over), and a roster capped at eight saved names.
Versioning now follows a simple rule: small fixes and edits bump the third digit
(`1.2.0 → 1.2.1`); big updates and features bump the second (`1.2.x → 1.3.0`).

## What changed

### Pick a leaderboard name after every run

- **Every finished run now asks who goes on the local leaderboard** — game over
  as well as victory. The run is not stored until a name is chosen.
- **Pick an old name or make a new one.** Saved names appear as one-click
  buttons: pressing one records the run under that name straight away. Or type
  a new name in the field and press **SAVE SCORE** (or **SAVE WIN** on a
  completed run).
- **Up to 8 names are kept.** The roster starts with the newest name and shows
  a counter such as `LEADERBOARD NAMES (5 / 8)` on the leaderboard and profile
  screens. When all 8 slots are full, saving under a new name replaces the
  oldest one and the confirmation line says which name was replaced.
- Leaving the finish screen with RETRY, PLAY AGAIN or MAIN MENU still keeps the
  run, stored under the name in the field (or your display name if the field is
  blank).
- Older saves that stored more names are trimmed to the newest 8 on load.
- The leaderboard's RESULT column now reads `WIN` or `FINISHED` instead of the
  ambiguous `LOCAL`.

### Clearer visual style

- Brighter secondary text and a dedicated sky-blue heading colour so section
  titles, captions and values are easy to tell apart.
- Panels, buttons and dropdowns now have crisp borders, with obvious hover,
  pressed and keyboard-focus states. Text boxes light up with a bright outline
  when focused.
- Calmer background: fewer drifting tetromino silhouettes at lower opacity, so
  the playfield and panels stand out.
- Brighter playfield grid and frame so the stack, ghost piece and active piece
  are easier to read.
- Finish overlays (game over and victory) now scroll on short screens instead
  of clipping the summary and name picker.

### Versioning rule

- Small fixes and edits bump the third number (patch): `1.2.0 → 1.2.1`.
- Big updates and features bump the second number (minor): `1.2.x → 1.3.0`.
- The Android `version/code` increases with every release so updates install
  cleanly over older builds.

## Everything in the game

- **Champions Edition** — modern competitive falling-block play: SRS wall kicks,
  7-bag randomiser, hold, deep next queue, ghost piece, lock delay, T-spins,
  back-to-back bonuses, combos and no level ceiling. Win goal: 150 lines.
- **Classic Edition** — this project's own fixed-gravity mode: 10 × 20 field,
  one preview, no hold, no hard drop, no wall kicks, classic scoring and a fixed
  gravity table. Original art, palette and effects. Win goal: 150 lines.
- **Impossible Edition** — gravity starts at 0.10 s per row and reaches a 16 ms
  floor, lock delay is 0.12 s with only 4 lock resets, and every 10 s after a
  14 s grace period a garbage row with one or two holes rises from the bottom.
  Down (or S) snaps the piece straight to the floor. Win goal: 50 lines.
- Shared menu, saves, statistics, milestones, local leaderboards and credits.
  Existing players keep their settings and records.

## Music and platforms

- Twelve original tracks rendered from scratch by `tools/make_music.py`, three
  per place (Home, Champions, Classic, Impossible), picked independently in
  Settings → Audio with a ▶ preview button beside each picker.
- **Windows** standalone build and **Android** APK (64-bit ARM, on-screen
  controls for portrait and landscape, mouse-testable on desktop via
  Settings → Controls → On-screen controls → Always on).
- Keyboard, controller and on-screen controls; all bindings rebindable.

## Updates

- Checks the latest GitHub release at startup (silently) or on demand, shows
  version, notes and package size, downloads only with consent, and verifies
  the SHA-256 digest published by GitHub for the asset.
- Never overwrites saves or settings. Releases come from
  `trexcorcoran-design/blockblock-go` and carry the Windows zip, the Android
  APK and `SHA256SUMS.txt`.

## Checksums

See `SHA256SUMS.txt` attached to the release.
