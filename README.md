# blockblockgo

An independently developed falling-block arcade game built with **Godot 4 (GDScript)**.
It contains three distinct solo editions plus 2–8 player multiplayer (Pass &
Play, Tournament and LAN), a shared menu, save, statistics and local
leaderboard layer. Power-Up is a multiplayer-only mode. It ships as a Windows
download, an Android APK, and a **browser version** you can play without
installing anything (including on iPhone and iPad):
<https://trexcorcoran-design.github.io/blockblock-go/>.

- **Champions Edition** — an endless modern competitive game with SRS wall
  kicks, a 7-bag randomiser, hold, a deep next queue, ghost piece, lock delay,
  T-spins, back-to-back bonuses, combos and no level ceiling. Win goal: 150 lines.
- **Classic Edition** — this project's own fixed-gravity mode: a 10 × 20 field,
  one next preview, no hold, no hard drop, no wall kicks, classic scoring, a
  fixed gravity table and a repeating Fibonacci piece picker. Win goal: 150 lines.
- **Impossible Edition** — modern rules pushed to the edge: gravity starts roughly
  ten times faster than Champions and bottoms out at 16 ms per row, the lock
  delay is 0.12 s with only 4 lock resets, and every 10 s (after a 14 s grace
  period) a garbage row with one or two holes rises from the bottom. There is
  no gentle soft drop here: pressing Down (or S) snaps the piece straight to
  the floor like a hard drop. Win goal: 50 lines — short, but brutal.

None of the modes reproduces a specific commercial release. Classic Edition is
inspired by the early years of the genre; the historical notes in the game are
educational content, kept separate from the rules. Power-Up is not a solo
edition any more: it is played only in multiplayer (see below).

## Multiplayer (2–8 players)

Two ways to play with friends, picked from **MULTIPLAYER** on the main menu:

- **Pass & Play** — one device, 2–8 players. Available on every build,
  including the browser version. In a Race, players take turns in a race to
  the chosen line goal (20, 25, 30, 35, 40 or 50 lines; 40 by default); in a
  Tournament, each bout is a two-run 1v1 where the first player sets the mark
  and the opponent tries to beat it. Everyone plays the same shared piece
  sequence so the comparison is fair. Before each run a handoff card names the
  player who is up next; after the last run the ranked standings appear with
  **REMATCH** and **LEAVE PARTY** / **LEAVE TOURNAMENT**.
- **LAN — same Wi-Fi** — Windows and Android builds on the same network. One
  player hosts (the lobby lists the address to type on the other devices and
  can be discovered automatically over UDP broadcast); the others join with
  that address or pick the host from the discovered list. The host owns the
  roster (2–8 players), chooses the mode, format and line goal (20, 25, 30,
  35, 40 or 50 lines; 40 by default) and starts the match. Live progress
  (lines, score, elapsed time) is relayed during play, and the final standings
  show who reached the goal first, then the remaining places.

**Topping out loses.** In every multiplayer format, reaching the top of the
board ends your run and you can never win with a topped-out run. In a Race, a
player who reaches the goal line wins at once; if everyone tops out, nobody
wins. In a Tournament, topping out loses the bout immediately — the opponent
advances even before finishing their own run — and if both players top out,
the bout has no winner (and a final with no winner crowns no champion).

Two formats are offered in both places:

- **Race** — all-play: every player runs once, and the first to reach the
  line goal (or the last player still standing if everyone else tops out)
  wins; if nobody reaches the goal and the last player also tops out, there
  is no winner.
- **Tournament** — single-elimination knockout for 2–8 players: random draw,
  1v1 bouts (first to the line goal; two runs per bout in Pass & Play, side by
  side in LAN where topping out settles the bout at once), first-round byes
  when the count is not 2, 4 or 8, winners advance until one champion is left.
  The bracket is shown on the handoff/result cards, in the LAN waiting panel
  and on the final standings.

Every multiplayer match is pure stacking: **there are no garbage attacks** — a
line clear only helps the player who made it. Two modes are offered:

- **Versus** — modern Champions rules, first to the chosen line goal (40 by
  default) wins, topping out loses.
- **Power-Up** — modern Champions rules plus the power-ups below, first to the
  chosen line goal (40 by default) wins, topping out loses. (It uses the
  Champions soundtrack, like all Power-Up play.)

Multiplayer runs never touch your local leaderboards, lifetime statistics or
milestones, and never ask for a player name. In the browser version only Pass &
Play (Race and Tournament) is offered: browsers cannot open the LAN sockets
(and HTTPS pages cannot reach plain `http://192.168.x.x` hosts). LAN play uses
ENet over UDP with a broadcast discovery beacon on ports `47800` (game) and
`47801` (discovery); no online accounts, servers or internet connection are
involved. If discovery does not work on your network (some routers block
broadcast), type the host address shown in the host's lobby.

## Power-Up (multiplayer mode)

Power-Up is a multiplayer-only mode, playable in Race or Tournament bouts on
Pass & Play and LAN. It uses the modern Champions rules (hold, ghost, 7-bag,
SRS kicks, lock delay, T-spins, combos, back-to-back) with one extra system:
**every line clear grants a power-up**. The power-ups rotate in a fixed order,
and their strength scales with the total number of lines you have cleared and
with the size of the clear (a double is slightly stronger than a single, a
quad stronger still):

1. **Slow Motion** — gravity is slowed for a while (down to about 0.28× at
   high tiers, for longer as the tier rises).
2. **Score Surge** — line-clear points are multiplied by `1 + tier` for a
   limited time (hard-drop and soft-drop points are unaffected).
3. **Laser Sweep** — immediately clears the lowest occupied rows of the stack
   and counts them as cleared lines (at least one row, up to five at high
   tiers).
4. **Top-Out Shield** — stores a charge (up to 3). The next top-out consumes a
   charge instead of ending the bout, clears the lowest occupied rows (up to
   ten at high tiers) and lets play continue.

The HUD shows the next power-up in the cycle and every active effect. Cleared
lines, lasers and shield rescues all count toward your lines, level and score.
Power-Up is a multiplayer-only mode since v1.4.0: the former solo POWER-UP
EDITION button, leaderboard tab and statistics card are gone. Solo Power-Up
scores and bests saved by v1.3.0 are archived in the save file (under
`legacy.powerup`) during the automatic migration and are no longer shown.

## Winning runs and the local leaderboard

Every finished run is stored on this device in
`user://tetris_champions_save.json` (the legacy file name is kept so upgrading
players keep their settings and records; because renaming the title changes
Godot's per-user data folder, the newest legacy save from a previous title
folder is copied over automatically on first run when the current folder has no
save yet). When a run ends — game over or a completed line goal — the finish
screen asks who goes on the local leaderboard: pick one of the saved names
(up to 8 are kept; a single click records the run under that name) or type a
new name and press **SAVE SCORE** / **SAVE WIN**. When all 8 slots are full, a
new name replaces the oldest one. The leaderboard screen has separate local
tabs for Champions, Classic and Impossible — everything is local, nothing is
uploaded. (Solo Power-Up scores and bests from v1.3.0 are archived in the save
file under `legacy.powerup` and are no longer shown.) Multiplayer runs (Pass &
Play, Tournament and LAN) are matches between the players at the table and are
never recorded on the leaderboards, lifetime statistics or milestones. There is
no name box, SAVE button or clickable name chip on the
leaderboard screen: saved names are shown there (and on Profile) as read-only
information, and names are only chosen on the finish screen. **Settings →
Leaderboard → CLEAR LEADERBOARD** wipes every local score and personal best
after a confirmation card; lifetime totals, milestones, saved names and
settings are kept.

## Running

Open the folder in Godot 4.7+ and press **F5**, or run:

```text
godot --path .
```

The project boots straight into the main menu (`scenes/main_menu.tscn`).

To export an Android APK (signed release build, `arm64-v8a`), see
[docs/PUBLISHING.md](docs/PUBLISHING.md). The launcher icons live in
`assets/icon/` and are regenerated by `python tools/make_icons.py`.

The browser version is a single-threaded Web export hosted on GitHub Pages from
the repository's `gh-pages` branch. Godot's .NET/Mono editor refuses to export
to Web, so the web build is made with the standard (non-.NET) Godot 4.7.2
editor:

```powershell
.\tools\build_web.ps1 -Godot "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
```

It writes `build\web\` (`index.html`, `index.js`, `index.wasm`, `index.pck`,
icons and `version.txt`). Because it is single-threaded it runs on static hosts
without COOP/COEP headers. The playfield, Classic screen and background draw
cached layers and only repaint the layer that changed, which keeps the browser
build at a steady 60 fps even with a tall stack; one-shot on-screen taps are
queued for the next game tick instead of being replayed on a newly spawned
piece. In the browser the save file lives in the browser's
own storage (IndexedDB) for that site — it is not shared with the Windows or
Android builds, and clearing the browser's site data clears it. Touch devices
(phones, tablets, and touch-enabled laptops) get the on-screen controls
automatically; the settings hint reports what Auto-detect sees. The web build
uses a custom page shell (`tools/web_shell.html`) that pins the canvas to the
**visual viewport** — the area actually visible between the browser's toolbars —
so on phones (most visibly iOS Safari in landscape) the top bar, the pause
button and the on-screen controls are no longer hidden behind the browser
chrome, and the layout re-fits when the toolbars slide away.

## Controls (defaults, all rebindable)

| Action | Keyboard | Controller |
| --- | --- | --- |
| Move left / right | A / D or ← / → | D-pad, left stick |
| Soft drop | S or ↓ (Champions; Down snaps in Impossible) | D-pad down, left stick |
| Hard drop | Space (Champions, multiplayer Power-Up, Impossible); Down or S in Impossible | A |
| Rotate CW | ↑, W or X | B |
| Rotate CCW | Z or Ctrl | X |
| Hold | C or Shift (Champions, multiplayer Power-Up, Impossible) | Y |
| Pause | Esc or P | Start |

Soft drop is predictable: pressing it caps the accumulated gravity time at the
current soft-drop interval, so a piece never jumps several rows at once when
switching from slow gravity. Lock resets are only spent while a piece is
grounded and are restored whenever it descends to a new row, so pieces no
longer snap into place from lock-reset exhaustion in mid-air. In Impossible
Edition the Down/S input skips soft drop entirely and hard-drops the piece to
the floor; the on-screen single-arrow button shows the double-arrow snap icon
there.

On-screen controls default to **Auto-detect**: on phones and tablets (including
in a mobile browser, where the game asks the browser whether the device has
touch input) an on-screen control layer appears automatically, and on desktops
with a mouse and no touchscreen it stays hidden. The layer has left/right, soft drop, rotate, and —
whenever modern rules apply (Champions, Power-Up and Impossible) — hold and hard drop,
plus a pause button. Buttons are thumb-sized (at least 72 px on the shortest
phone screens and larger on tablets), the pause button sits on the right just
below the top bar so it stays reachable with a thumb, multi-touch works
(move while rotating), and the layout follows portrait or landscape. The same
buttons respond to mouse clicks and drags, so the Android layout can be tested
on a desktop: Settings → Controls → On-screen controls → Always on (Auto-detect
stays the default; Off hides the layer everywhere). The hint under the picker
says what Auto-detect currently does on the device. The gameplay rules are
identical on every platform; only the controls and layout differ.

## Music

The soundtrack is an original score rendered from scratch by
`tools/make_music.py` (numpy oscillators, drums, filters, delay and reverb,
encoded to OGG with ffmpeg) and shipped in `assets/music/`. No third-party
music or samples are used, and sound effects are still synthesised at runtime.
Each place that plays music has three original on-theme tracks to choose from
in Settings → Audio, with a ▶ preview button beside every picker:

- **Home menu** — calm lounge, never intense: *Afterglow Arcade* (88 BPM
  synthwave lounge, the default), *Neon Dusk* (104 BPM swung electro-funk with
  electric-piano comping) and *Midnight Drive* (108 BPM 6/8 night-cruise ballad
  with strings and a glassy lead).
- **Champions Edition** (also used by Power-Up multiplayer bouts):
  pumped-up arcade: *Afterglow Overdrive* (132 BPM, the
  menu theme remixed, default), *Turbo Stack* (140 BPM heroic synth-brass
  anthem with galloping bass) and *Hyper Current* (144 BPM chiptune-pulse lead
  over broken synth-funk).
- **Classic Edition** — pure 8-bit chiptune using only pulse, triangle and noise
  channels: *Pixel Circuit* (150 BPM platformer run, default), *Cartridge Quest*
  (126 BPM 3/4 waltz with grace notes and chip echo) and *Bit Runner* (172 BPM
  D minor sprint with rapid chord-roll arpeggios).
- **Impossible Edition** — fast distorted darksynth only: *Overdrive* (168 BPM
  four-on-the-floor, default), *Meltdown* (176 BPM acid electro built on a
  resonant 303-style bassline and a wailing siren) and *Terminal Velocity*
  (186 BPM breakbeat drum-and-bass with a wobbling reese bass and a 3+3+2 riff).

Picking an option saves it for that place and plays it straight away as a
preview; the ▶ button replays or stops it. The home-menu track is also used on
every supporting screen (settings, leaderboards, profile, …). Saves from
earlier versions that used the single Auto/Calm/Intense style setting migrate
to the default track for every place.

**Browser version (bare-bones music):** the web build keeps one fixed track for
each place and has no track picker or preview buttons — Home menu plays
*Midnight Drive*, Champions (and Power-Up) plays *Turbo Stack*, Classic plays
*Bit Runner* and Impossible plays *Meltdown*. Only those four tracks are packed
into the web build, so it loads faster; Windows and Android keep the full
picker above.

If the game is silent, **Settings → Audio** has an **Output device** picker
(*System default*, or a specific endpoint such as speakers or headphones) and a
**TEST SOUND** button that plays a full-volume chime. Picking a device saves the
choice, switches playback immediately and plays the chime. If a saved device is
unplugged, the game falls back to the system default. On Windows, also check
that the game (or the Godot editor, when playing from source) is not muted in
the Volume Mixer.

To re-render the loops after editing the
composition:

```text
python tools/make_music.py
```

## Project layout

```text
scenes/                 One scene per screen (menu, multiplayer, game, stats, ...)
scripts/core/           Pure gameplay + identity: tetrominoes, board, scoring,
                        milestones, ruleset, power-ups, match rules, branding
scripts/autoload/       Persistent save data, audio, Pass & Play party state
                        and LAN (NetPlay) session state
scripts/game/           Game screen, playfield renderer, preview widget
scripts/ui/             Shared UI kit, screen base, logo mark and menu screens
                        (including the multiplayer lobby)
scripts/net/            Update checker and legacy online-leaderboard code
assets/music/           Original OGG music loops (three per place: home, Champions, Classic, Impossible)
assets/icon/            Launcher icons rendered by tools/make_icons.py
docs/                   Publishing and integration notes
tools/                  Release packaging, web export, music and icon renderers
tests/                  Headless logic + scene smoke tests, screenshot helper
```

Gameplay logic never lives in the UI: `Board`, `Tetromino`, `Scoring` and
`Milestones` are plain `RefCounted` classes that can be tested without a window.

## Naming

All public naming lives in `scripts/core/branding.gd`. Changing the product
name, version, update repository or copyright line there keeps the wordmark,
window title, credits and footers consistent. The current public name is
**blockblockgo**, kept "for now" and easy to change again in one place (plus
the window/export configuration in `project.godot` and `export_presets.cfg`).

Versions use `MAJOR.MINOR.PATCH` (for example `1.2.6`). Small fixes, text edits
and visual tweaks bump the third digit (`1.2.0 → 1.2.1`); big updates and new
features bump the second (`1.2.x → 1.3.0`). The full bump checklist lives in
[docs/PUBLISHING.md](docs/PUBLISHING.md).

## Tests

```text
godot --headless --path . --script res://tests/logic_tests.gd
godot --headless --path . res://tests/scene_smoke.tscn
```

- `logic_tests.gd` — piece geometry, kicks, line clears, both scoring systems,
  milestones, ruleset text, Power-Up tier/effect formulas, match rules and
  standings ordering, the tournament bracket engine (draws, byes, advancement,
  bout winner, standings), Pass & Play party/tournament state, LAN tournament
  session contract, discovery packet round-trips, score validation,
  branding/mode tables and legacy save migration (including v1.3.0 Power-Up
  scores archived under `legacy.powerup`).
- `scene_smoke.tscn` — boots every screen, drives real Champions, Classic and
  Impossible runs, checks the soft-drop cap and lock-reset rules, the
  Impossible Down-to-snap hard drop and garbage rise, the multiplayer
  Power-Up bout (slow motion, score surge, laser sweep, top-out shield and its
  rescue, with each line clear granting a power-up), the finish-screen name
  picker and local leaderboard, the Pass & Play party flow (handoff, shared
  seed, per-turn results, final standings, rematch, and that multiplayer runs
  never touch leaderboards/stats/milestones), the Pass & Play tournament flow
  (bye, handoff, two-run bouts, advancement, champion, rematch), the LAN
  contract (roster for up to 8 players, lobby state with host-chosen mode,
  format and selectable line goal, race finish, tournament
  bracket/rounds/champion, finish standings, no garbage fields, discovery
  packets and beacon parsing), the LAN tournament
  game screen (waiting panel, bout won, reload for the next round, eliminated
  and bye panels, champion overlay, back to lobby), the multiplayer lobby
  (2–8 player count, Race/Tournament and Versus/Power-Up toggles, name
  fields), touch-button sizes and pause placement across phone and tablet
  viewports, per-mode music switching, touch and mouse controls,
  save/record behaviour, the Settings clean-up (no single player-name field,
  auto-detect default for on-screen controls, confirmed CLEAR LEADERBOARD), the
  leaderboard/profile name-setter removal (no visible text field, SAVE button
  or clickable name chips; saved names read-only) and the one-click updater
  (checksum refusals, dialog lock while updating, stale-file cleanup, and a
  real run of the generated Windows replace-and-relaunch helper).

Visual QA helper (writes PNGs to `user://`):

```text
godot --path . res://tests/screenshot.tscn
```

## Adding a milestone

Append a dictionary to `Milestones.ENTRIES` in
`scripts/core/milestones.gd`. Each entry declares its mode, the stat to watch,
the threshold, and the historical fact shown in-game. Nothing else changes:
the notification, the milestone screen and persistence are all data-driven.

## Online features

The in-game leaderboard is local-only. The Game Jolt online leaderboard UI has
been removed from the leaderboard screen and no score is uploaded from the
game. The legacy client in `scripts/net/` is kept out of the way for future
reference; its credentials remain empty and nothing calls it during normal play.

**Limitations, stated plainly:** any client-embedded online score key can be
extracted, so online scores could never be cheat-proof. That is one reason the
online leaderboard is not exposed in this build.

### What is deliberately absent

Game Jolt cannot run a trustworthy per-win trophy ledger: its data store has
no server-side code, timers, atomic updates or trusted writes. Online
tournaments and trophies are therefore absent: there are no trophy claims and
no accounts. The local **Tournament** mode is different — its knockout
brackets run entirely on your device (Pass & Play) or on your local network
(LAN) and need no online service. The profile screen states this honestly.
Local scores, win counts, profiles, personal bests and tournament brackets are
real.

## Updates

`scripts/net/updater.gd` checks the latest GitHub release, compares versions,
shows release notes and waits for one press of **UPDATE NOW**. That one press
downloads the package, verifies the SHA-256 digest GitHub publishes for the
asset, and installs it without further questions:

- **Windows** — the game shows "Installing…", closes, a small helper swaps
  `blockblockgo.exe` for the new one and the new version opens by itself.
- **Android** — the verified APK is handed to Android's installer; the player
  confirms once on Android's prompt and the app reopens as the new version. If
  the prompt does not appear, the dialog keeps an **INSTALL UPDATE** button.
- **Web** — the browser version is always served fresh from GitHub Pages, so
  there is nothing to download or install. If a newer release exists the
  dialog says so and the primary button becomes **RELOAD TO UPDATE**, which
  reloads the page to fetch the hosted build. (If the browser briefly serves a
  cached copy, its cache expires within a few minutes and the next reload picks
  up the new version.)

A mismatched or missing checksum is discarded and never installed. Updates
never touch saves, names or settings (Windows updates are zips; Android
updates are APKs). The repository, release steps and the offline Windows
self-update test hooks are documented in [docs/PUBLISHING.md](docs/PUBLISHING.md).

The update source is `trexcorcoran-design/blockblock-go` on GitHub
(`GITHUB_OWNER`/`GITHUB_REPO` in `branding.gd`). The checker tries GitHub's
release API first, falls back to github.com's public release feed and asset page
if the API is unreachable or rate-limited, and retries through a detected system
proxy/VPN when a direct connection fails. Until the first release is published
the checker simply reports that no release exists yet; offline starts are not
interrupted and network failures are explained in plain language.

## Provenance and licensing

blockblockgo is an independent production. It is not affiliated with, sponsored
by or endorsed by any commercial publisher, including The Tetris Company, and
it contains no code, art, music or other assets from commercial falling-block
products. All game visuals are drawn procedurally; the music loops are original
compositions rendered by `tools/make_music.py`, and sound effects are synthesised
at runtime.

The project ships no font file: text uses the engine's built-in UI font
(**Open Sans**, distributed with Godot under the **SIL Open Font License 1.1**).
The engine is **Godot Engine 4**, under the MIT licence.
