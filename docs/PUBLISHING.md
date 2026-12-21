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
The main menu's `CHECK FOR UPDATES` action works and one silent check runs at
startup. Until the first release is published that check simply reports that
no published release exists yet. If the repository is ever renamed, update
`GITHUB_OWNER`/`GITHUB_REPO` and rebuild so the binaries point at the new one.

Game Jolt credentials (`scripts/net/gamejolt_config.gd`) are not needed: the
online leaderboard was scrapped from the UI and the local leaderboard is the
only one exposed. The legacy client remains dormant.

### Versioning rule

blockblockgo uses `MAJOR.MINOR.PATCH` versions (for example `1.2.1`):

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
blockblockgo-1.2.1-windows.zip
blockblockgo-1.2.1-android.apk
SHA256SUMS.txt
```

The updater picks the `.zip` on Windows and the `.apk` on Android, then verifies
the SHA-256 digest that GitHub attaches to the uploaded asset. If GitHub has no
digest, the game says the download could not be verified instead of silently
trusting it.

## 4. Publish on GitHub

Source code and tags go in the repository; the files in `build\release\` are
**release assets**, attached to a GitHub Release (not committed to git).

With GitHub CLI signed in (`gh auth login`):

```powershell
git push -u origin main
git push origin v1.2.1
gh release create v1.2.1 build\release\* --title "blockblockgo v1.2.1" --notes-file RELEASE_NOTES.md
```

Without GitHub CLI, push from a terminal or GitHub Desktop, then use the
website:

1. Push the `main` branch and the `v1.2.1` tag.
2. Open <https://github.com/trexcorcoran-design/blockblock-go/releases/new>.
3. Pick the existing `v1.2.1` tag, set the title to `blockblockgo v1.2.1` and
   paste `RELEASE_NOTES.md` into the description.
4. Attach `blockblockgo-1.2.1-windows.zip`, `blockblockgo-1.2.1-android.apk` and
   `SHA256SUMS.txt` from `build\release\`, then click **Publish release**.

- Use a plain semantic version tag (`v1.2.1`), following the versioning rule
  above.
- Do not mark the release as a pre-release if it should be offered as an
  update; the checker reads `/releases/latest`.
- GitHub Releases shows a SHA-256 digest for every uploaded asset; the updater
  compares it with the downloaded file before installing.
- The Windows and Android assets must come from the same commit, so the only
  difference players see is the control layer and layout.

The same release page is the public download page. GitHub Pages is optional and
not required for updates to work.

## 5. What the updater does and does not do

- Startup: one silent metadata request; offline or rate-limited starts are not
  interrupted.
- Available update: shows version, release notes, installed version and package
  size; nothing downloads until the player presses DOWNLOAD.
- Download: writes to `user://updates/`, shows progress, checks SHA-256, and
  refuses a mismatched file.
- Install: Android asks the system to install the APK (the player may need to
  allow installs from this app first). Desktop reveals the downloaded file
  instead of executing it. Saves and settings live outside the update folder and
  are never overwritten.
- Failures show the HTTP/error reason and a retry action.

A fully silent in-app APK installation intent needs a small Android plugin, and
the current build uses the system file flow. The install button states exactly
what happened rather than claiming a silent install.

## 6. Security notes

- Do not put signing keys, keystore passwords, Game Jolt tokens or GitHub
  tokens in the repository.
- The local leaderboard is stored on-device and is not globally verified.
- `assets/music/*.ogg` are original loops rendered by `tools/make_music.py`
  (requires Python with numpy and ffmpeg). Re-run the script after editing the
  composition and commit the OGG files together with their `.import` files.
