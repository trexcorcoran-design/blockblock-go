# blockblockgo v1.2.0

Renamed to **blockblockgo**, added Impossible Edition, fixed soft-drop snapping,
added twelve original music tracks with per-place choice and preview, and made
winning runs feed a local name-selected leaderboard.

## Game

- **Champions Edition** — modern competitive falling-block play: SRS wall kicks,
  7-bag randomiser, hold, deep next queue, ghost piece, lock delay, T-spins,
  back-to-back bonuses, combos and no level ceiling. Win goal: 150 lines.
- **Classic Edition** — this project's own fixed-gravity mode: 10 × 20 field,
  one preview, no hold, no hard drop, no wall kicks, classic scoring and a fixed
  gravity table. Original art, palette and effects; not a recreation of a
  commercial release. Win goal: 150 lines.
- **Impossible Edition (new)** — modern rules with brutal tuning: gravity starts
  at 0.10 s per row (about ten times faster than Champions) and reaches a 16 ms
  floor, lock delay is 0.12 s with only 4 lock resets, and every 10 s after a
  14 s grace period a garbage row with one or two holes rises from the bottom.
  Pressing Down (or S) in Impossible Edition hard-drops the piece straight to
  the floor instead of soft-dropping. Win goal: 50 lines.
- Shared menu, saves, statistics, milestones, local leaderboards and credits.
- Existing players keep their settings and records: the save file name is
  unchanged, and old `original` mode entries migrate to `classic`.

## Fixes

- **Soft drop no longer teleports pieces.** Accumulated gravity time is capped
  at the current interval and reset when soft drop is pressed or released, so
  switching from slow gravity to the 0.033 s soft-drop step moves the piece
  predictably, one row at a time.
- **Audio output routing.** Settings → Audio now has an **Output device** picker
  (System default plus every output the system reports, such as speakers or
  headphones) and a **TEST SOUND** chime. Picking a device saves the choice,
  routes music and effects there immediately and plays the chime so it is clear
  where the sound went. A saved device that is unplugged falls back to the
  system default. This helps when Windows sends the game to a different output
  endpoint than the one you are listening to, or when the app is muted in the
  Windows Volume Mixer.
- **Pieces no longer snap from mid-air moves.** Lock resets are only spent
  while the piece is grounded, are restored whenever it descends to a new row,
  and each piece spawns with a fresh lock timer and reset count. The lock delay
  is per mode (0.5 s Champions, 0.12 s Impossible).

## Winning runs and local leaderboard

- Reaching a mode's win goal ends the run with a **RUN COMPLETE!** screen.
- On victory the player chooses the name for the local leaderboard: pick any
  previously used name or type a new one. Blank names are rejected; the win is
  recorded once.
- Names used are remembered (up to 12) and offered as quick-pick buttons on the
  next victory and on the leaderboard screen.
- The leaderboard is now strictly local, with tabs for Champions, Classic and
  Impossible. Entries remember whether the run was a win. The Game Jolt online
  tab and sign-in UI have been removed; nothing is uploaded.

## Music

- **New original soundtrack**, twelve tracks rendered from scratch by
  `tools/make_music.py`. Every place that plays music has three on-theme
  tracks to choose from, and each track has its own tempo, groove, structure
  and instrument palette:
  - **Home menu** (calm lounge) — *Afterglow Arcade* (88 BPM synthwave lounge,
    default), *Neon Dusk* (104 BPM swung electro-funk with electric-piano
    comping) and *Midnight Drive* (108 BPM 6/8 night-cruise ballad with strings
    and a glassy lead).
  - **Champions Edition** (pumped-up arcade) — *Afterglow Overdrive* (132 BPM
    menu-theme remix, default), *Turbo Stack* (140 BPM heroic synth-brass
    anthem with galloping bass) and *Hyper Current* (144 BPM chiptune-pulse
    lead over broken synth-funk).
  - **Classic Edition** (pure 8-bit, pulse/triangle/noise only) — *Pixel
    Circuit* (150 BPM platformer run, default), *Cartridge Quest* (126 BPM
    3/4 waltz with grace notes and chip echo) and *Bit Runner* (172 BPM D minor
    sprint with rapid chord-roll arpeggios).
  - **Impossible Edition** (fast distorted darksynth only) — *Overdrive*
    (168 BPM four-on-the-floor, default), *Meltdown* (176 BPM acid electro with
    a resonant 303-style bassline and wailing siren) and *Terminal Velocity*
    (186 BPM breakbeat drum-and-bass with a wobbling reese bass and a 3+3+2
    riff).
- **Settings → Audio** lets the player pick a track for each place
  independently. Picking an option saves it and previews it straight away; a
  ▶ button beside each picker replays or stops that place's choice. Previews
  end automatically after a few seconds and return to the current screen's
  music.
- Saves that used the old single Auto/Calm/Intense style setting are migrated
  to the default track for every place.
- Sound effects remain synthesised at runtime.

## Platforms

- **Impossible Edition controls:** Down (or S, or the single-arrow touch button)
  now snaps the piece straight down and locks it, matching hard drop. Champions
  keeps its one-row-at-a-time soft drop; Classic is unchanged.
- **Mouse-testable touch controls:** the on-screen Android layout responds to
  mouse clicks and drags, so it can be tried on desktop via Settings → Controls
  → On-screen controls → Always on.
- **Windows** standalone build.
- **Android** APK (same rules and version; on-screen controls appear
  automatically, portrait and landscape, installable outside Google Play).
  Hold and hard-drop touch buttons now appear in both Champions and Impossible.
  The release APK targets 64-bit ARM (`arm64-v8a`) and ships its own launcher
  icons (legacy, adaptive and themed).
- Keyboard, controller and on-screen controls; rebindable bindings.

## Updates

- Checks the latest GitHub release at startup (silently) or on demand.
- Shows version, notes and package size; downloads only with consent.
- Verifies the SHA-256 digest published by GitHub for the asset.
- Never overwrites saves or settings. Reads releases from
  `trexcorcoran-design/blockblock-go`; each release carries the Windows zip, the
  Android APK and `SHA256SUMS.txt`.

## Not included (deliberate)

- Online leaderboards (Game Jolt): scrapped from the UI; local leaderboard is
  the one players see.
- Automated knockout tournaments and permanent per-win trophies: deferred.
  Game Jolt's data store cannot run scheduled server-side logic or provide
  trusted writes, so a truthful tournament system needs a different decision
  and service. The profile screen states this rather than showing a fake
  trophy count.

## Checksums

See `SHA256SUMS.txt` attached to the release.
