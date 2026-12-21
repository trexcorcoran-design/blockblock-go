# blockblockgo v1.2.3

A small update all about **updating**: press **UPDATE NOW** once and
blockblockgo installs the new version and reopens by itself.

## What changed

### One-press updates

- **Press UPDATE NOW and that's it.** blockblockgo downloads the new version,
  verifies it, replaces the old copy and reopens as the new version — no
  folders to find, no files to unzip, no manual copying.
- **On Windows the game closes, swaps itself and comes back.** A short
  "Installing…" message appears, the window closes, and blockblockgo reopens in
  the new version a moment later. If the game lives in a protected folder such
  as `Program Files`, it says so before closing and tells you to move
  `blockblockgo.exe` somewhere you own (such as the Desktop).
- **On Android the verified update goes straight to the installer.** Tap
  **UPDATE** on Android's prompt and the app reopens as the new version. The
  first time, Android may ask you to allow "install unknown apps" for
  blockblockgo — that switch belongs to your phone's settings. If the prompt
  does not appear, press **INSTALL UPDATE** in the dialog to try again.
- **Safer downloads.** Every update is checked against the SHA-256 fingerprint
  GitHub publishes for the file. If it does not match, or the release has no
  fingerprint, the file is deleted and never installed. The dialog tells you
  why and offers TRY AGAIN.
- **No accidental clicks while updating.** Once an update is under way, LATER
  and RELEASE PAGE lock and the dialog shows download progress, then
  "Installing…", until the game reopens. The menu footer shows the same
  status.
- **Updates never touch your stuff.** Scores, leaderboard names, settings and
  milestones are kept exactly as they are. Leftover update files are cleaned
  up on the next launch.

### Smaller touches

- The update dialog now shows the installed and latest version, the package
  size and a reminder that scores, names and settings are kept.
- Update failures are worded in plain language instead of raw error codes
  wherever possible.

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

- Checks the latest GitHub release at startup (silently) or on demand from
  `CHECK FOR UPDATES`.
- Releases come from `trexcorcoran-design/blockblock-go` and carry the Windows
  zip, the Android APK and `SHA256SUMS.txt`.

## Checksums

See `SHA256SUMS.txt` attached to the release.
