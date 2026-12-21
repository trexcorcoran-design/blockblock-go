extends Node

## GitHub Releases update checker.
##
## Releases are the single update source for both platforms: the same version
## tag publishes a Windows zip and an Android APK. The checker never downloads
## anything without the player pressing DOWNLOAD, never runs a downloaded
## executable on its own, and records where the file went.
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
	READY,
	ERROR,
	NOT_CONFIGURED,
}

const API_URL := "https://api.github.com/repos/%s/%s/releases/latest"
const USER_AGENT := "blockblockgo-Updater"
const UPDATE_DIR := "user://updates"

var state: State = State.IDLE
var error_text := ""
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


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_download = HTTPRequest.new()
	_download.timeout = 120.0
	_download.use_threads = true
	_download.download_file = ""
	add_child(_download)
	# A startup check is silent: an offline player must not be interrupted.
	if Branding.update_check_configured():
		check.call_deferred(false)


func configured() -> bool:
	return Branding.update_check_configured()


## Queries the latest published GitHub release. `manual` marks the request as
## player-initiated so the UI can show failures instead of swallowing them.
func check(manual := false) -> void:
	if not configured():
		state = State.NOT_CONFIGURED
		error_text = "No update repository is configured in this build."
		state_changed.emit()
		return
	if state == State.CHECKING or state == State.DOWNLOADING:
		return

	manual_requested = manual
	state = State.CHECKING
	error_text = ""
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


## Downloads the selected release asset into user://updates and verifies the
## SHA-256 digest GitHub publishes for it when present.
func download() -> void:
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
	state_changed.emit()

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
	if not FileAccess.file_exists(download_path):
		_fail("The download finished but no file was written.")
		return

	checksum_verified = false
	if not asset_digest.is_empty():
		var actual := FileAccess.get_sha256(download_path)
		if not VersionUtil.digest_matches(asset_digest, actual):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(download_path))
			download_path = ""
			_fail("Checksum mismatch: the download was discarded. Try again or use the release page.")
			return
		checksum_verified = true

	progress = 1.0
	state = State.READY
	state_changed.emit()


## Opens the downloaded package. On Android this asks the system to install the
## APK; on desktop it reveals the file instead of executing it.
func install() -> String:
	if download_path.is_empty() or not FileAccess.file_exists(download_path):
		return "No downloaded update to open."
	var absolute := ProjectSettings.globalize_path(download_path)
	if OS.has_feature("android"):
		var err := OS.shell_open(absolute)
		if err == OK:
			return ("Android should now offer to install the update. "
				+ "If nothing appears, open the file from your Files app "
				+ "(allow installs from this app first).")
		return "Automatic install was blocked. Open this file from your Files app: " + absolute
	OS.shell_open(absolute.get_base_dir())
	return "Update saved to " + absolute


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
			return "Update %s is available." % ("v" + latest_version)
		State.DOWNLOADING:
			return "Downloading update… %d%%" % int(round(progress * 100.0))
		State.READY:
			return "Update downloaded%s." % (" and checksum verified" if checksum_verified else "")
		State.ERROR:
			return error_text
	return ""


func _process(_delta: float) -> void:
	if state != State.DOWNLOADING or _download == null:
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
