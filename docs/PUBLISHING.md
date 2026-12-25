# Publishing blockblockgo

This file is the checklist for turning a working build into a public release.
Signing keys, passwords, tokens and build output are never committed to the
repository.

## 1. Publishing identifiers

| What | File | Current value |
| --- | --- | --- |
| GitHub owner/repository | `scripts/core/branding.gd` → `GITHUB_OWNER`, `GITHUB_REPO` | `trexcorcoran-design/blockblock-go` |
| Android package id | `export_presets.cfg` → `package/unique_name` | `com.blockblockgo.game` |

The update checker reads
`https://api.github.com/repos/trexcorcoran-design/blockblock-go/releases/latest`.
If that host cannot be reached, is rate-limited or returns an HTTP error on
desktop/Android, it falls back to github.com's public release feed
(`releases.atom`) and asset page (`releases/expanded_assets/<tag>`) so update
checks still work when only `api.github.com` is blocked. The main menu's
`CHECK FOR UPDATES` action works and one silent check runs at startup. Until
the first release is published that check simply reports that no published
release exists yet. If the repository is ever renamed, update
`GITHUB_OWNER`/`GITHUB_REPO` and rebuild so the binaries point at the new one.

Game Jolt credentials (`scripts/net/gamejolt_config.gd`) are not needed: the
online leaderboard was scrapped from the UI and the local leaderboard is the
only one exposed. The legacy client remains dormant.

### Versioning rule

blockblockgo uses `MAJOR.MINOR.PATCH` versions (for example `1.2.6`):

- **Patch — third digit** (`1.2.0 → 1.2.1`): small fixes, text edits, visual
  tweaks and other minor polish. This is the default for everyday updates.
- **Minor — second digit** (`1.2.x → 1.3.0`): big updates and new features,
  such as a new edition, a new soundtrack or a new game system. Reset the patch
  digit to `0` when the minor digit goes up.
- **Major — first digit** (`1.x.y → 2.0.0`): reserved for a ground-up overhaul
  or a change that breaks saves or compatibility.

### Version bump checklist

Change the same version in all of these places before tagging:

1. `scripts/core/branding.gd` — `VERSION`, `VERSION_TAG`
2. `project.godot` — `config/version`
3. `export_presets.cfg` — `application/file_version`,
   `application/product_version`, `version/name`, and `version/code` on Android
   (must increase for every published APK)
4. `tests/logic_tests.gd` — the version check near the top of `_test_versions()`
5. `RELEASE_NOTES.md` — heading and notes for the new version
6. `README.md` — only if the version is mentioned explicitly

Then run both headless test suites, rebuild with `tools\build_release.ps1`, and
publish the new tag with matching asset names (see sections 3 and 4).

## 2. Android prerequisites (one-time, local only)

The Android export needs things that must **not** be committed:

- Android SDK with `platform-tools`, `build-tools;36.0.0` and
  `platforms;android-36`, plus a JDK 17 (Temurin works). Set the SDK path and
  JDK path in Godot's editor settings (`export/android/android_sdk_path` and
  `export/android/java_sdk_path`), then restart the editor. The project
  already enables `rendering/textures/vram_compression/import_etc2_astc`,
  which Godot 4 requires before it will export to Android.
- The release export targets `arm64-v8a` (the modern 64-bit phones and
  Chromebooks). Add more architectures in the Android preset only if needed.
- Launcher icons live in `assets/icon/` and are regenerated with
  `python tools/make_icons.py` (Pillow). The preset points at the legacy 192 px
  icon, the adaptive foreground/background layers and the monochrome layer.
- A release keystore. Generate one and keep it outside the repository:

  ```powershell
  keytool -genkeypair -v -keystore "$HOME\.blockblockgo-keys\blockblockgo-release.jks" `
    -storetype PKCS12 -alias blockblockgo -keyalg RSA -keysize 2048 `
    -validity 10000
  ```

- Sign release exports without writing the password into `export_presets.cfg`
  by setting the Godot signing environment variables before building (for
  example from a local `env.ps1` that is **not** in the repository):

  ```powershell
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = "$HOME\.blockblockgo-keys\blockblockgo-release.jks"
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = "blockblockgo"
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = "<keystore password>"
  .\tools\build_release.ps1 -Android
  ```

  In CI, store the keystore as a base64 secret and export the same three
  variables. Never commit the `.jks` file or its passwords. Keeping the
  keystore safe matters: Android only installs an update over an existing app
  when both APKs are signed with the same key.

The package id `com.blockblockgo.game` and the signing key must stay the same
for every future release, otherwise Android treats the update as a different
app and players lose their saves. If the app was ever previously published
under another package id, keep that old id instead and change it in
`export_presets.cfg` before the first store/APK release.

The Android preset also declares `android.permission.REQUEST_INSTALL_PACKAGES`
(`permissions/custom_permissions`) so the in-game updater can hand a downloaded
APK to Android's installer. On first use Android may still ask the player to
allow "install unknown apps" for blockblockgo — that switch is controlled by
the phone's settings and cannot be bypassed by the game.

The same preset enables `INTERNET`, `ACCESS_NETWORK_STATE` and
`ACCESS_WIFI_STATE` and declares `android.permission.ACCESS_LOCAL_NETWORK`
(alongside `REQUEST_INSTALL_PACKAGES` in `permissions/custom_permissions`).
LAN multiplayer opens an ENet UDP socket (`47800`) and a UDP discovery beacon
(`47801`) on the local network; nothing is sent to the internet. Apps targeting
Android 16 (API 36) or lower already get local-network access through
`INTERNET`; declaring `ACCESS_LOCAL_NETWORK` now means the game is ready when
Android 17 (API 37+) starts requiring that runtime permission — the system
will then ask the player to allow local-network access. Android 13+ may also
show a "nearby devices" prompt on some devices for local-network traffic.

## 3. Build a release

```powershell
# Windows package + checksums
.\tools\build_release.ps1

# Windows + Android (needs the SDK/keystore above)
.\tools\build_release.ps1 -Android

# If Godot is not on PATH, point the script at the console executable
.\tools\build_release.ps1 -Android -Godot "C:\path\to\Godot_v4.7.2-stable_mono_win64_console.exe"
```

The script builds release exports, produces these assets with the exact names
the in-game updater expects, and writes `SHA256SUMS.txt`:

```text
blockblockgo-1.4.2-windows.zip
blockblockgo-1.4.2-android.apk
SHA256SUMS.txt
```

The updater picks the `.zip` on Windows and the `.apk` on Android, then verifies
the SHA-256 digest that GitHub attaches to the uploaded asset. If GitHub has no
digest, the package is discarded and never installed; the dialog says so and
points at the release page. Wait for GitHub to finish showing the digest on the
uploaded assets before publishing the release as latest.

The web build is **not** attached to the release as a `.zip` (the Windows
updater picks the release's `.zip` asset, so a web zip there would be the wrong
package). It is published to GitHub Pages separately — see section 5.

## 4. Publish on GitHub

Source code and tags go in the repository; the files in `build\release\` are
**release assets**, attached to a GitHub Release (not committed to git).

With GitHub CLI signed in (`gh auth login`):

```powershell
git push -u origin main
git push origin v1.4.2
gh release create v1.4.2 build\release\* --title "blockblockgo v1.4.2" --notes-file RELEASE_NOTES.md
```

Without GitHub CLI, push from a terminal or GitHub Desktop, then use the
website:

1. Push the `main` branch and the `v1.4.2` tag.
2. Open <https://github.com/trexcorcoran-design/blockblock-go/releases/new>.
3. Pick the existing `v1.4.2` tag, set the title to `blockblockgo v1.4.2` and
   paste `RELEASE_NOTES.md` into the description.
4. Attach `blockblockgo-1.4.2-windows.zip`, `blockblockgo-1.4.2-android.apk` and
   `SHA256SUMS.txt` from `build\release\`, then click **Publish release**.

- Use a plain semantic version tag (`v1.4.2`), following the versioning rule
  above.
- Do not mark the release as a pre-release if it should be offered as an
  update; the checker reads `/releases/latest`.
- GitHub Releases shows a SHA-256 digest for every uploaded asset; the updater
  compares it with the downloaded file before installing.
- The Windows and Android assets must come from the same commit, so the only
  difference players see is the control layer and layout.

The same release page is the public download page. GitHub Pages hosts the
browser version (section 5) but is not required for Windows/Android updates to
work.

## 5. Web version on GitHub Pages

The play-in-the-browser build lives at
<https://trexcorcoran-design.github.io/blockblock-go/>, served by GitHub Pages
from the `gh-pages` branch of the repository (not from `main`, so the generated
engine binaries are never committed to the source branch).

### Building the web export

Godot's .NET/Mono editor **cannot export to Web** (it refuses even for a pure
GDScript project). Use the standard, non-.NET Godot 4.7.2 editor/console
executable with the standard export templates (`4.7.2.stable` templates folder
containing `web_nothreads_release.zip`), and pass it to `tools\build_web.ps1`:

```powershell
.\tools\build_web.ps1 -Godot "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
```

The script checks the version against `branding.gd`/`project.godot`, exports the
`Web` preset into `build\web\` and writes a `version.txt` beside the game files.
The preset is single-threaded (`variant/thread_support=false`), so no
`SharedArrayBuffer`, COOP/COEP headers or service worker are needed on GitHub
Pages. Output files:

```text
index.html  index.js  index.wasm  index.pck  index.icon.png
index.apple-touch-icon.png  index.png  index.audio.worklet.js
index.audio.position.worklet.js  version.txt
```

`index.html` is generated from the custom shell `tools/web_shell.html` (set by
`html/custom_html_shell` in the Web preset). The shell starts from Godot's
default web page and adds a small script that pins the canvas to the **visual
viewport** (`window.visualViewport`): it makes `window.innerWidth` /
`window.innerHeight` report the visible area between mobile browser toolbars
and positions the canvas at that area's top-left corner, then dispatches a
`resize` event when the visible area changes. Godot's own
`GodotDisplayScreen.updateSize()` reads those values, resizes the canvas and
its drawing buffer, and maps pointer input through
`canvas.getBoundingClientRect()`, so touches stay aligned. This keeps the top
bar, pause button and side panels visible on iOS Safari and Chrome on phones
(including landscape iPhones where the browser bars used to cover them). The
`tools/*` folder is excluded from every export preset, so the shell template is
not shipped inside the PCK.

After a web export, test in a desktop browser and in Chrome mobile emulation
(landscape with a simulated visual viewport smaller than the layout viewport)
before publishing to `gh-pages`.

### Publishing to Pages

Publish the contents of `build\web\` as the root of an orphan `gh-pages` branch.
Using a temporary worktree keeps `main` untouched:

```powershell
$pages = "..\blockblock-go-pages"
git worktree add --detach $pages
Push-Location $pages
git checkout --orphan gh-pages
git rm -rf .
Copy-Item ..\tetris--champions-edition\build\web\* . -Recurse -Force
git add -A
git commit -m "blockblockgo web v1.4.2"
git push origin gh-pages
Pop-Location
git worktree remove $pages --force
```

The first time, enable Pages once (website **Settings → Pages → Build and
deployment → Deploy from a branch → `gh-pages` / `/ (root)`**, or the REST API
`POST /repos/trexcorcoran-design/blockblock-go/pages` with
`{"source":{"branch":"gh-pages","path":"/"}}`). Later pushes to `gh-pages`
redeploy automatically. Verify the live version with
`https://trexcorcoran-design.github.io/blockblock-go/version.txt`.

### How the web build behaves

- **Saves** live in the browser's IndexedDB for the site (Godot's `user://`),
  per browser and per device. They are not shared with the Windows/Android
  builds, and clearing the site data clears them. The legacy desktop save-folder
  scan is skipped on web, and browser tabs never resize the window.
- **Controls**: Auto-detect asks the browser (`navigator.maxTouchPoints`,
  `ontouchstart`, coarse pointer) whether the device has a touchscreen, so
  phones/tablets get the on-screen layer and mouse/keyboard desktops do not.
  Buttons are thumb-sized and the pause button sits just below the top bar on
  the right; the canvas is pinned to the visual viewport so browser toolbars
  never cover the top bar or pause.
- **Multiplayer**: the browser build gets **Pass & Play** only — Race and
  Tournament, 2–8 players on one device. `NetPlay` reports LAN as unavailable
  on web because browsers cannot open raw ENet/UDP sockets, and an HTTPS
  GitHub Pages site could not reach `http://192.168.x.x` hosts anyway. The LAN
  tab is hidden there and the lobby explains why.
- **Bare-bones music**: the Web preset packs only the four fixed place tracks
  (Home = Midnight Drive, Champions = Turbo Stack — also used by Power-Up
  multiplayer bouts — Classic = Bit Runner, Impossible = Meltdown; the other eight OGG
  files are in the preset's `exclude_filter`). In the browser `Audio` runs in lite mode: one fixed track
  per place, no track picker or preview buttons in Settings, and saved track
  choices are ignored there. Windows and Android keep the full picker.
- **Updates**: the updater still reads GitHub's `/releases/latest`, but the web
  build does not download an asset. When a newer release exists, the dialog
  offers **RELOAD TO UPDATE**, which reloads the page with a fresh query value
  so the browser fetches the hosted build again. GitHub Pages caches files for
  about ten minutes; if the old version briefly remains, reload again after
  the cache expires. `version.txt` shows which build the site is serving.
- **Testing locally**: serve `build\web\` over HTTP (for example
  `python -m http.server 8000 --directory build\web`) and open
  <http://127.0.0.1:8000/>. Opening `index.html` directly via `file://` does not
  work in most browsers.

## 6. What the updater does and does not do

The updater is one-press: the player presses **UPDATE NOW** once and the game
installs the new version and reopens by itself.

- Startup: one silent metadata request; offline or rate-limited starts are not
  interrupted. Stale downloads and folders in `user://updates/` are cleared
  (the helper log `apply_update.log` is kept for diagnosis).
- Connectivity: after a direct attempt fails at the network level, the checker
  retries once through a proxy taken from `HTTPS_PROXY`/`HTTP_PROXY` (and the
  Windows per-user Internet Settings proxy), because browsers use the system
  proxy but Godot's `HTTPRequest` does not by default. Transport failures are
  reported in plain language (DNS, firewall/proxy, timeout, TLS/clock or
  antivirus HTTPS scanning) with the Godot result code shown as technical
  detail in the update dialog instead of a bare "HTTP 0".
- Available update: shows installed and latest version, release notes, package
  size and a reminder that scores, names and settings are kept. Nothing is
  downloaded until the player presses **UPDATE NOW**.
- Download: writes to `user://updates/`, shows progress in the dialog and in
  the menu footer, and locks LATER / RELEASE PAGE while the update is under way
  so nobody closes it halfway by accident.
- Verify: compares the SHA-256 digest GitHub publishes for the asset. A
  mismatched digest — or a release with no digest — is deleted and never
  installed; the dialog explains why and offers TRY AGAIN.
- Windows install: extracts `blockblockgo.exe` from the zip, checks that it is
  a real executable and that the game's folder is writable, then starts a
  hidden PowerShell helper (`user://updates/apply_update.ps1`, written with a
  UTF-8 byte-order mark so non-English folder names work). The dialog shows
  "Installing vX — blockblockgo will close, replace itself and reopen in a
  moment", the game quits, the helper waits for the process to exit, copies the
  new executable over the old one (retrying for up to 20 s), deletes the
  staged copy and zip, and launches the new version. If Windows refuses (for
  example the exe sits in `Program Files`), the update stops before the game
  closes and tells the player to move the exe to a folder they own. If the
  relaunch itself fails, the helper shows a message box instead of failing
  silently. Only an executable whose name starts with `blockblockgo` and ends
  with `.exe` is ever replaced, so the Godot editor can never overwrite itself.
- Android install: hands the verified APK in `user://updates/` to Android's
  package installer through `OS.shell_open` (Godot's FileProvider). The system
  always requires one confirmation: the player taps **UPDATE** on Android's
  prompt, then **OPEN** when it finishes. If the prompt does not appear, the
  dialog keeps an **INSTALL UPDATE** button to try again. The first update may
  ask the player to allow "install unknown apps" for blockblockgo in the
  phone's settings; Android does not let an app skip that switch.
- Outside the packaged Windows exe (for example when running from the Godot
  editor) nothing is replaced: the verified package is saved and the dialog
  offers to show the folder.
- Saves, names and settings live outside `user://updates/` and are never
  touched. Failures show a plain-language reason, technical details in the
  dialog and a retry action; HTTP errors keep their status code (for example
  `HTTP 503`) or the rate-limit/not-found explanation.

`version/code` must increase every release and the APK must be signed with the
same key, otherwise Android refuses to install the update over the old app or
treats it as a different app.

### Testing the one-click Windows update without publishing

The packaged exe accepts two local test arguments after `--`:

```powershell
# Offer a local zip as the "available update" (the dialog still waits for UPDATE NOW)
.\blockblockgo.exe -- --update-test-zip=C:\path\to\blockblockgo-1.4.2-windows.zip

# Also press UPDATE NOW automatically, then watch the game close, replace
# itself with the zip's exe and reopen.
.\blockblockgo.exe -- --update-test-zip=C:\path\to\blockblockgo-1.4.2-windows.zip --update-test-auto
```

Use a copy of the exe in a scratch folder for this, never the copy you care
about. Normal play never passes these arguments; the checksum is still taken
from the local zip, so the hook cannot install remote content by itself.

## 7. Security notes

- Do not put signing keys, keystore passwords, Game Jolt tokens or GitHub
  tokens in the repository.
- The local leaderboard is stored on-device and is not globally verified.
- `assets/music/*.ogg` are original loops rendered by `tools/make_music.py`
  (requires Python with numpy and ffmpeg). Re-run the script after editing the
  composition and commit the OGG files together with their `.import` files.
