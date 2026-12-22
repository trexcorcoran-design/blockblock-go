# blockblockgo v1.2.4

A small clean-up update: **Settings is simpler**, on-screen controls default to
**Auto-detect**, and there is one clear **CLEAR LEADERBOARD** button.

## What changed

### Settings clean-up

- **Removed the old single Player Name field.** Names are chosen after every
  finished run on the leaderboard name picker (up to 8 are saved), so the one
  name box in Settings was redundant and is gone.
- **CLEAR LEADERBOARD button.** Found in Settings → Leaderboard. It asks for
  confirmation first (CANCEL is focused, so a stray Enter never wipes scores),
  then removes every local leaderboard score and resets the personal bests
  shown beside the boards. Lifetime totals, milestones, saved names and
  settings are kept, and the dialog tells you when the board is cleared.
- **On-screen controls default to Auto-detect.** The picker now reads
  Auto-detect (default), Always on and Off (keyboard). Auto-detect shows the
  on-screen buttons only on touchscreens (phones/tablets), and hides them on a
  desktop without one. The hint under the picker explains what Auto-detect
  currently does on your device. Existing explicit choices are kept, and old or
  broken values fall back to Auto-detect.
- **Tidier layout.** Settings now has a short subtitle, evenly spaced panels,
  aligned sliders and dropdowns with one shared field style, a neat two-column
  key-binding list, a full-width RESTORE DEFAULT CONTROLS button and separated
  audio, controls and leaderboard groups. The main menu footer no longer shows
  a single "PLAYER:" name.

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
- Pick a leaderboard name after every finished run (up to 8 saved names), view
  local leaderboards, profile, statistics and milestones. Existing players keep
  their settings and records.
- Twelve original tracks rendered from scratch by `tools/make_music.py`, three
  per place (Home, Champions, Classic, Impossible), picked independently in
  Settings → Audio with a ▶ preview button beside each picker.
- **Windows** standalone build and **Android** APK (64-bit ARM, on-screen
  controls for portrait and landscape, mouse-testable on desktop via
  Settings → Controls → On-screen controls → Always on).
- Keyboard, controller and on-screen controls; all bindings rebindable.

## Updates

- Press **UPDATE NOW** once: the game downloads the new version, verifies it,
  replaces the old copy and reopens as the new version — no files to move.
- On Windows the game closes, swaps `blockblockgo.exe` and comes back by itself.
  On Android the verified APK opens the system installer for one confirmation
  tap (the first time, Android may ask you to allow "install unknown apps" for
  blockblockgo).
- Every update is checked against the SHA-256 fingerprint GitHub publishes for
  the file; a mismatched or missing fingerprint is deleted and never installed.
- Updates never touch saves, names or settings. Releases come from
  `trexcorcoran-design/blockblock-go` and carry the Windows zip, the Android
  APK and `SHA256SUMS.txt`.

## Checksums

See `SHA256SUMS.txt` attached to the release.
