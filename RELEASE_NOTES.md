# blockblockgo v1.2.5

The leaderboard name setter is gone, and there is now a **web version** you can
play in a browser — no install, no storage needed, works on iPhone and iPad.

## Play in the browser

**https://trexcorcoran-design.github.io/blockblock-go/**

- Open the link on a computer, tablet or phone. The game runs in the browser
  and needs no app store, no installer and no free storage space.
- On phones and tablets (including iPhone and iPad) the on-screen controls
  appear automatically in portrait or landscape; on a desktop with a keyboard
  the normal keys work and the on-screen layer stays hidden.
- Saves, names, settings and leaderboards are kept in this browser's own
  storage for the site. They are separate from the Windows and Android copies,
  and clearing the browser's site data clears them.
- The web version updates itself from the site: when a newer release is out,
  **CHECK FOR UPDATES** offers **RELOAD TO UPDATE** instead of downloading a
  file. Just reload the page.

## Leaderboard clean-up

- **Removed the PLAYER NAME box, its SAVE button and the editable name chips
  from the Leaderboards screen.** That was the last place where a single name
  could be set outside a finished run. Saved names are now shown there as
  plain read-only labels, with a note that names are chosen on the finish
  screen.
- **Profile matches.** The single "Display name" is gone from Profile too: it
  shows the permanent local player id and the saved leaderboard names
  read-only. Names are still picked after every finished run (up to 8 saved,
  newest first), exactly as before.
- Leaderboard rows are no longer highlighted by a current player name, since
  there is no single current name any more.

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
- Settings clean-up from 1.2.4: no single player-name field, on-screen controls
  default to Auto-detect (now also detecting touch in browsers), and
  **CLEAR LEADERBOARD** with a confirmation card.
- **Windows** standalone build, **Android** APK (64-bit ARM) and the new
  **Web** build hosted on GitHub Pages.
- Keyboard, controller and on-screen controls; all bindings rebindable.

## Updates

- Windows and Android: press **UPDATE NOW** once — the game downloads the new
  version, verifies it, installs it and reopens as the new version.
- Web: hosted and updated on GitHub Pages; use **RELOAD TO UPDATE** when
  offered, or simply reload the page.
- Updates never touch saves, names or settings. Releases come from
  `trexcorcoran-design/blockblock-go` and carry the Windows zip, the Android
  APK and `SHA256SUMS.txt`.

## Checksums

See `SHA256SUMS.txt` attached to the release.
