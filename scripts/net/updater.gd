extends Node

## GitHub Releases update checker and one-click installer.
##
## Releases are the single update source for both platforms: the same version
## tag publishes a Windows zip and an Android APK. Pressing UPDATE NOW
## downloads the package, verifies the SHA-256 digest GitHub publishes for it,
## installs it and reopens the game in the new version:
##
##   Windows — extracts the new executable, starts a small background helper
##             that waits for this window to close, swaps the executable in
##             place and starts the new version again.
##   Android — hands the downloaded APK to the system installer; the player
##             confirms once and the app reopens as the new version.
##   Web     — the browser build is always served by GitHub Pages, so nothing
##             is downloaded or installed: when a newer release exists the
##             player just reloads the page to pick up the hosted update.
##
## The repository is configured in scripts/core/branding.gd. While those values
## are empty the checker reports "not configured" and makes no network request.

signal state_changed

enum State {
	IDLE,
	CHECKING,
	UP_TO_DATE,
	AVAILABLE,
	DOWNLOADING,
	INSTALLING,
	READY,
	ERROR,
	NOT_CONFIGURED,
}

const API_URL := "https://api.github.com/repos/%s/%s/releases/latest"
const USER_AGENT := "blockblockgo-Updater"
const UPDATE_DIR := "user://updates"
const STAGED_EXE_NAME := "blockblockgo.exe.new"
const HELPER_SCRIPT_NAME := "apply_update.ps1"
const HELPER_LOG_NAME := "apply_update.log"
## Only an executable whose name starts with this is ever replaced, so running
## from the Godot editor can never overwrite the editor.
const GAME_EXE_PREFIX := "blockblockgo"
## Windows needs the old process gone before the helper swaps the executable,
## so the installing message lingers briefly before the window closes.
const RESTART_DELAY := 0.9
## Generous download timeout: the package is around 45 MB and home connections
## can be slow.
const DOWNLOAD_TIMEOUT := 600.0

var state: State = State.IDLE
var error_text := ""
var install_note := ""
var latest_version := ""
var release_notes := ""
var release_url := ""
var asset_name := ""
var asset_url := ""
var asset_size := 0
var asset_digest := ""
var download_path := ""
var checksum_verified := false
var progress := 0.0
var manual_requested := false

var _http: HTTPRequest
var _download: HTTPRequest
## Self-test only: local zip offered as an update (see _ready()).
var _test_zip := ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_download = HTTPRequest.new()
	_download.timeout = DOWNLOAD_TIMEOUT
	_download.use_threads = true
	_download.download_file = ""
	add_child(_download)
	# Self-test hook: `blockblockgo.exe -- --update-test-zip=<path>` treats a
	# local zip as the offered update, so the full one-click download, swap and
	# restart flow can be exercised without publishing a release. Passing
	# `--update-test-auto` as well presses UPDATE NOW automatically. Normal play
	# never passes these arguments.
	var test_zip_arg := ""
	var test_auto := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--update-test-zip="):
			test_zip_arg = arg.substr("--update-test-zip=".length())
		elif arg == "--update-test-auto":
			test_auto = true
	if not test_zip_arg.is_empty():
		_setup_test_update(test_zip_arg, test_auto)
		return
	# Leftovers from an earlier update are only useful until the next launch.
	# The browser build never stages downloads; its saves share user:// with
	# browser storage, so leave that folder alone.
	if not OS.has_feature("web"):
		_clean_update_dir()
	# A startup check is silent: an offline player must not be interrupted.
	if Branding.update_check_configured():
		check.call_deferred(false)


func configured() -> bool:
	return Branding.update_check_configured()


## True when this process is the packaged Windows game executable, which is
## allowed to replace itself and reopen. Running from the Godot editor (or any
## other host) never qualifies.
func can_self_install() -> bool:
	if not OS.has_feature("windows"):
		return false
	var exe := OS.get_executable_path().get_file().to_lower()
	return exe.begins_with(GAME_EXE_PREFIX) and exe.ends_with(".exe")


## Queries the latest published GitHub release. `manual` marks the request as
## player-initiated so the UI can show failures instead of swallowing them.
func check(manual := false) -> void:
	if not configured():
		state = State.NOT_CONFIGURED
		error_text = "No update repository is configured in this build."
		state_changed.emit()
		return
	if state == State.CHECKING or state == State.DOWNLOADING or state == State.INSTALLING:
		return

	manual_requested = manual
	state = State.CHECKING
	error_text = ""
	install_note = ""
	state_changed.emit()

	var url := API_URL % [Branding.GITHUB_OWNER, Branding.GITHUB_REPO]
	var err := _http.request(url, PackedStringArray([
		"Accept: application/vnd.github+json",
		"User-Agent: " + USER_AGENT,
	]), HTTPClient.METHOD_GET)
	if err != OK:
		_fail("Could not start the update check (%s)." % error_string(err))
		return

	var result: Array = await _http.request_completed
	var response_code := int(result[1])
	var body: PackedByteArray = result[3]

	if response_code != 200:
		if response_code == 403 or response_code == 429:
			_fail("GitHub is rate-limiting update checks right now. Try again later.")
		elif response_code == 404:
			_fail("No published release was found for this game yet.")
		else:
			_fail("Update check failed (HTTP %d)." % response_code)
		return

	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("The release feed returned an unreadable response.")
		return

	var tag := str(parsed.get("tag_name", ""))
	var version := tag.trim_prefix("v").trim_prefix("V")
	if version.is_empty():
		_fail("The latest release has no version tag.")
		return

	latest_version = version
	release_notes = str(parsed.get("body", "")).strip_edges()
	release_url = str(parsed.get("html_url", ""))
	if release_url.is_empty():
		release_url = Branding.releases_url()

	if OS.has_feature("web"):
		# The web build is hosted, not installed: there is no asset to fetch.
		asset_name = ""
		asset_url = ""
		asset_size = 0
		asset_digest = ""
	else:
		var picked := VersionUtil.pick_asset(
			parsed.get("assets", []) as Array, OS.has_feature("android"))
		asset_name = str(picked.get("name", ""))
		asset_url = str(picked.get("browser_download_url", ""))
		asset_size = int(picked.get("size", 0))
		asset_digest = str(picked.get("digest", ""))
	download_path = ""
	checksum_verified = false
	progress = 0.0

	if not VersionUtil.is_newer(version, Branding.VERSION):
		state = State.UP_TO_DATE
	else:
		state = State.AVAILABLE
	state_changed.emit()


## Downloads the selected release asset into user://updates, verifies the
## SHA-256 digest GitHub publishes for it, and then installs it straight away:
## Windows swaps the executable and restarts, Android opens the installer.
## The player only had to press UPDATE NOW once.
func download() -> void:
	if OS.has_feature("web"):
		# A hosted browser build updates by loading the newest files from the
		# site again. The query value also sidesteps a stale cached page.
		if state == State.AVAILABLE:
			reload_web_page()
		return
	if state != State.AVAILABLE or asset_url.is_empty():
		return
	var dir := ProjectSettings.globalize_path(UPDATE_DIR)
	var mk := DirAccess.make_dir_recursive_absolute(dir)
	if mk != OK and mk != ERR_ALREADY_EXISTS:
		_fail("Could not create the update folder (%s)." % error_string(mk))
		return

	var safe_name := asset_name.validate_filename()
	if safe_name.is_empty():
		safe_name = "blockblockgo-update"
	download_path = UPDATE_DIR.path_join(safe_name)
	if FileAccess.file_exists(download_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(download_path))

	state = State.DOWNLOADING
	progress = 0.0
	error_text = ""
	install_note = ""
	state_changed.emit()

	if not _test_zip.is_empty():
		# Self-test hook: pretend the local zip was just downloaded.
		var copied := DirAccess.copy_absolute(_test_zip, ProjectSettings.globalize_path(download_path))
		if copied != OK:
			_fail("Could not stage the local test update (%s)." % error_string(copied))
			return
		await get_tree().create_timer(0.4).timeout
		_after_download()
		return

	_download.download_file = ProjectSettings.globalize_path(download_path)
	var err := _download.request(asset_url, PackedStringArray([
		"User-Agent: " + USER_AGENT,
	]), HTTPClient.METHOD_GET)
	if err != OK:
		_fail("Could not start the download (%s)." % error_string(err))
		return

	var result: Array = await _download.request_completed
	_download.download_file = ""
	var response_code := int(result[1])
	if response_code != 200:
		_fail("Download failed (HTTP %d)." % response_code)
		return
	_after_download()


## Runs once the bytes are on disk: verify the checksum, then install with no
## further clicks from the player.
func _after_download() -> void:
	if not FileAccess.file_exists(download_path):
		_fail("The download finished but no file was written.")
		return

	checksum_verified = false
	if asset_digest.is_empty():
		# Never run a package whose checksum cannot be checked.
		DirAccess.remove_absolute(ProjectSettings.globalize_path(download_path))
		download_path = ""
		_fail("This release did not publish a checksum, so it was not installed. Use the release page to update by hand.")
		return
	var actual := FileAccess.get_sha256(download_path)
	if not VersionUtil.digest_matches(asset_digest, actual):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(download_path))
		download_path = ""
		_fail("Checksum mismatch: the download was discarded. Try again or use the release page.")
		return
	checksum_verified = true

	progress = 1.0
	if OS.has_feature("android"):
		# The system installer asks for one confirmation; then the app reopens.
		state = State.READY
		install()
		return
	if can_self_install():
		var problem := _start_self_install()
		if not problem.is_empty():
			_fail(problem)
		return
	# Running from the Godot editor or an unsupported desktop: keep the file
	# and let the player open the folder instead of restarting anything.
	state = State.READY
	install_note = _saved_note()
	state_changed.emit()


func _saved_note() -> String:
	var absolute := ProjectSettings.globalize_path(download_path)
	if checksum_verified:
		return "Update downloaded and verified. Saved to %s." % absolute
	return "Saved to %s." % absolute


## Installs the downloaded update and restarts the game in the new version.
## Returns a human-readable note. On Windows the game closes by itself a
## moment later, the helper swaps the executable and starts the new version.
func install() -> String:
	if state == State.INSTALLING:
		return install_note
	if OS.has_feature("web"):
		reload_web_page()
		return install_note
	if download_path.is_empty() or not FileAccess.file_exists(download_path):
		install_note = "No downloaded update to install. Check for updates again."
		state_changed.emit()
		return install_note
	var absolute := ProjectSettings.globalize_path(download_path)
	if OS.has_feature("android"):
		# Android always asks the player to confirm an app update; opening the
		# APK shows that prompt and the app reopens as the new version after it.
		var err := OS.shell_open(absolute)
		if err == OK:
			install_note = ("Almost done! Tap UPDATE on Android's prompt, then OPEN. "
				+ "Your scores and settings are kept. If no prompt appeared, tap INSTALL UPDATE.")
		else:
			install_note = "Android blocked the installer. Tap INSTALL UPDATE to try again, or open this file from your Files app: " + absolute
		state_changed.emit()
		return install_note
	if can_self_install():
		var problem := _start_self_install()
		if not problem.is_empty():
			_fail(problem)
			return problem
		return install_note
	# Not the packaged executable (for example running from the Godot editor):
	# reveal the downloaded package instead of restarting anything.
	OS.shell_open(absolute.get_base_dir())
	install_note = (("Update downloaded and verified. Saved to %s. Automatic install only works in "
		+ "the packaged blockblockgo.exe — use the release page to replace this copy by hand.") % absolute)
	state_changed.emit()
	return install_note


## Windows: extracts the new executable, writes a small PowerShell helper and
## launches it detached. The helper waits for this process to exit, swaps the
## executable for the new one and starts it again. Returns "" on success, or
## a message explaining what went wrong.
func _start_self_install() -> String:
	var zip_abs := ProjectSettings.globalize_path(download_path)
	var target_abs := OS.get_executable_path()
	var target_dir := target_abs.get_base_dir()
	# Fail before closing the game if the folder can't be written (for
	# example Program Files without administrator rights).
	var probe_path := target_dir.path_join(".blockblockgo-write-test")
	var probe := FileAccess.open(probe_path, FileAccess.WRITE)
	if probe == null:
		return ("blockblockgo can't update itself in %s because Windows protects that "
			+ "folder. Move blockblockgo.exe to your Desktop (or another folder you own) "
			+ "and press UPDATE NOW again, or use the release page.") % target_dir
	probe.close()
	DirAccess.remove_absolute(probe_path)

	var extracted := _extract_windows_exe(zip_abs)
	if not bool(extracted.get("ok", false)):
		return str(extracted.get("error", "Could not prepare the update."))

	var helper_abs := _write_windows_helper(str(extracted["path"]), target_abs, zip_abs)
	if helper_abs.is_empty():
		return "Could not create the update helper script in the update folder."

	var helper_pid := OS.create_process(_powershell_path(), [
		"-NoProfile", "-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden", "-File", helper_abs,
	])
	if helper_pid <= 0:
		return "Windows could not start the update helper."

	state = State.INSTALLING
	error_text = ""
	install_note = "Installing %s — blockblockgo will close, replace itself and reopen in a moment." % ("v" + latest_version)
	state_changed.emit()
	_restart_after_delay()
	return ""


## Lets the installing message paint, then closes the game so the helper can
## swap the executable and start the new version.
func _restart_after_delay() -> void:
	await get_tree().create_timer(RESTART_DELAY).timeout
	if state == State.INSTALLING:
		get_tree().quit()


## Full path to Windows PowerShell, the same one Windows ships. Falls back to
## the bare name so a redirected SystemRoot cannot stop updates completely.
static func _powershell_path() -> String:
	var root := OS.get_environment("SystemRoot")
	if root.is_empty():
		root = OS.get_environment("WINDIR")
	if root.is_empty():
		return "powershell.exe"
	return root.path_join("System32").path_join("WindowsPowerShell").path_join("v1.0").path_join("powershell.exe")


## Pulls blockblockgo.exe out of the verified release zip into the update
## folder. Returns {"ok": true, "path": <staged exe>} or {"ok": false, "error": …}.
func _extract_windows_exe(zip_abs: String) -> Dictionary:
	var reader := ZIPReader.new()
	if reader.open(zip_abs) != OK:
		return {"ok": false, "error": "The downloaded update package could not be opened."}
	var entry := ""
	for name in reader.get_files():
		if str(name).get_file().to_lower() == "blockblockgo.exe":
			entry = str(name)
			break
	if entry.is_empty():
		reader.close()
		return {"ok": false, "error": "The update package did not contain blockblockgo.exe."}
	var data: PackedByteArray = reader.read_file(entry)
	reader.close()
	# A tiny sanity check: a Windows executable starts with the bytes "MZ" and
	# the real game is tens of megabytes.
	if data.size() < 1048576 or data[0] != 0x4D or data[1] != 0x5A:
		return {"ok": false, "error": "The update package contained an invalid executable."}
	var staged_abs := ProjectSettings.globalize_path(UPDATE_DIR.path_join(STAGED_EXE_NAME))
	var file := FileAccess.open(staged_abs, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not save the new executable (%s)." % error_string(FileAccess.get_open_error())}
	file.store_buffer(data)
	file.close()
	return {"ok": true, "path": staged_abs, "error": ""}


static func _ps_quote(text: String) -> String:
	return "'" + text.replace("'", "''") + "'"


## Writes the detached PowerShell helper that waits for this game process to
## exit, copies the staged executable over the current one and starts it
## again. Returns the script's absolute path, or "" if it could not be written.
func _write_windows_helper(staged_abs: String, target_abs: String, zip_abs: String) -> String:
	var helper_abs := ProjectSettings.globalize_path(UPDATE_DIR.path_join(HELPER_SCRIPT_NAME))
	var log_abs := ProjectSettings.globalize_path(UPDATE_DIR.path_join(HELPER_LOG_NAME))
	var lines := PackedStringArray([
		"# blockblockgo self-update helper.",
		"# Waits for the running game to close, swaps in the new executable, then",
		"# starts it again. Written by the game each time it updates.",
		"$ErrorActionPreference = 'Stop'",
		"$gamePid = %d" % OS.get_process_id(),
		"$target = %s" % _ps_quote(target_abs),
		"$staged = %s" % _ps_quote(staged_abs),
		"$zip = %s" % _ps_quote(zip_abs),
		"$log = %s" % _ps_quote(log_abs),
		"function Write-Log([string]$m) {",
		"\ttry { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $m) } catch {}",
		"}",
		"function Show-Problem([string]$m) {",
		"\ttry { (New-Object -ComObject WScript.Shell).Popup($m, 0, 'blockblockgo update', 48) | Out-Null } catch {}",
		"}",
		"Write-Log ('helper started, waiting for pid ' + $gamePid)",
		"$deadline = (Get-Date).AddSeconds(90)",
		"while ((Get-Date) -lt $deadline) {",
		"\tif (-not (Get-Process -Id $gamePid -ErrorAction SilentlyContinue)) { break }",
		"\tStart-Sleep -Milliseconds 200",
		"}",
		"Start-Sleep -Milliseconds 400",
		"$ok = $false",
		"for ($i = 0; $i -lt 80; $i++) {",
		"\ttry {",
		"\t\tCopy-Item -LiteralPath $staged -Destination $target -Force -ErrorAction Stop",
		"\t\t$ok = $true",
		"\t\tbreak",
		"\t} catch {",
		"\t\tStart-Sleep -Milliseconds 250",
		"\t}",
		"}",
		"if ($ok) {",
		"\tWrite-Log 'replaced game executable'",
		"\tRemove-Item -LiteralPath $staged -Force -ErrorAction SilentlyContinue",
		"\tRemove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue",
		"\ttry {",
		"\t\tStart-Process -FilePath $target -WorkingDirectory (Split-Path -Parent $target)",
		"\t\tWrite-Log 'done'",
		"\t} catch {",
		"\t\tWrite-Log ('restart failed: ' + $_.Exception.Message)",
		"\t\tShow-Problem 'blockblockgo was updated but could not reopen by itself. Please start it again from its icon.'",
		"\t}",
		"} else {",
		"\tWrite-Log 'could not replace the game executable (file busy or access denied)'",
		"\tShow-Problem 'blockblockgo could not finish updating by itself. Please download the latest version from the release page.'",
		"}",
	])
	# Windows PowerShell 5.1 reads a script without a byte-order mark as ANSI,
	# which would garble folder names containing non-English letters.
	var file := FileAccess.open(helper_abs, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string("\ufeff" + "\n".join(lines) + "\n")
	file.close()
	return helper_abs


## Removes stale downloads and folders from earlier updates. Keeps the helper
## log so a failed update can still be diagnosed from user://updates.
func _clean_update_dir() -> void:
	var dir_abs := ProjectSettings.globalize_path(UPDATE_DIR)
	if not DirAccess.dir_exists_absolute(dir_abs):
		return
	_remove_children(dir_abs)


static func _remove_children(dir_abs: String) -> void:
	var dir := DirAccess.open(dir_abs)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child := dir_abs.path_join(entry)
			if dir.current_is_dir():
				_remove_children(child)
				DirAccess.remove_absolute(child)
			elif entry.to_lower() != HELPER_LOG_NAME:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()


## Web: reloads the page so the browser fetches the hosted build again. A
## unique query value is added so the page itself is not served from cache;
## if the browser still shows the old version its cache expires within a few
## minutes and the next reload picks up the new files.
func reload_web_page() -> void:
	if not OS.has_feature("web") or not Engine.has_singleton("JavaScriptBridge"):
		return
	var bridge := Engine.get_singleton("JavaScriptBridge")
	bridge.call("eval",
		"(function(){try{var u=new URL(window.location.href);"
		+ "u.searchParams.set('v',Date.now().toString());"
		+ "window.location.replace(u.toString());}catch(e){window.location.reload();}})()")


func open_release_page() -> void:
	var url := release_url if not release_url.is_empty() else Branding.releases_url()
	if url.is_empty():
		return
	OS.shell_open(url)


## Human-readable one-line status for menu footers.
func status_line() -> String:
	match state:
		State.NOT_CONFIGURED:
			return "Updates are not configured in this build."
		State.CHECKING:
			return "Checking for updates…"
		State.UP_TO_DATE:
			return "You have the latest version (%s)." % Branding.VERSION_TAG
		State.AVAILABLE:
			if OS.has_feature("web"):
				return "Update %s is available — reload the page to play it." % ("v" + latest_version)
			return "Update %s is available." % ("v" + latest_version)
		State.DOWNLOADING:
			return "Downloading update… %d%%" % int(round(progress * 100.0))
		State.INSTALLING:
			return "Installing update — the game restarts by itself…"
		State.READY:
			return "Update ready to install."
		State.ERROR:
			return error_text
	return ""


func _process(_delta: float) -> void:
	if state != State.DOWNLOADING or _download == null:
		return
	if not _test_zip.is_empty():
		return
	var got := float(_download.get_downloaded_bytes())
	var total := float(asset_size)
	if total <= 0.0:
		total = float(_download.get_body_size())
	if total > 0.0:
		var p := clampf(got / total, 0.0, 0.999)
		if absf(p - progress) > 0.01:
			progress = p
			state_changed.emit()


func _fail(message: String) -> void:
	error_text = message
	state = State.ERROR
	state_changed.emit()


## Self-test hook (see _ready()): offers a local zip as the available update.
func _setup_test_update(zip_path: String, auto_confirm := false) -> void:
	if not FileAccess.file_exists(zip_path):
		return
	var dir := ProjectSettings.globalize_path(UPDATE_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var reader := FileAccess.open(zip_path, FileAccess.READ)
	if reader == null:
		return
	var zip_size := int(reader.get_length())
	reader.close()
	latest_version = "9.9.9"
	release_notes = "Local self-update test package."
	release_url = Branding.releases_url()
	asset_name = zip_path.get_file()
	asset_size = zip_size
	asset_url = "test://local"
	asset_digest = "sha256:" + FileAccess.get_sha256(zip_path)
	_test_zip = ProjectSettings.globalize_path(zip_path)
	download_path = ""
	checksum_verified = false
	progress = 0.0
	state = State.AVAILABLE
	state_changed.emit.call_deferred()
	if auto_confirm:
		_download_test.call_deferred()


func _download_test() -> void:
	await get_tree().process_frame
	if state == State.AVAILABLE:
		download()
