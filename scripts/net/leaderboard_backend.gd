class_name LeaderboardBackend
extends RefCounted

## Thin facade over the Game Jolt client.
##
## Local scores are stored by SaveManager and are NOT globally verified. This
## file keeps the online/offline distinction explicit:
##
##   local      — stored on this device only
##   submitted  — Game Jolt accepted the write
##   accepted   — reserved for a future server that could verify a run
##                (Game Jolt cannot verify anything; nothing here claims it does)
##
## The API offers no server-side validation, so a determined player can forge a
## score. The game never presents an online score as trusted or anti-cheat
## protected.
##
## Keep this file free of UI code.

const SERVICE_NAME := "Game Jolt"

static var _syncing := false


static func _gj() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("GameJolt")


static func is_configured() -> bool:
	var gj := _gj()
	return gj != null and bool(gj.call("is_configured"))


static func is_signed_in() -> bool:
	var gj := _gj()
	return gj != null and bool(gj.call("is_logged_in"))


static func status_text() -> String:
	var gj := _gj()
	if gj == null:
		return "Online leaderboard is unavailable in this build — scores stay on this device."
	return str(gj.call("status_text"))


## Human-readable explanation of what "online" means here.
static func honesty_note() -> String:
	if not is_configured():
		return ("This build has no online credentials, so nothing is uploaded. "
			+ "Local scores are stored on this device and are not globally verified.")
	return ("Online scores are written to Game Jolt's public score tables. Game Jolt does not "
		+ "verify runs, so treat every online score as unverified.")


# --------------------------------------------------------------- lookups

## Fetches the global table for one mode.
static func fetch_global(mode: String, limit: int = GameJoltConfig.FETCH_LIMIT) -> Array:
	var gj := _gj()
	if gj == null or not is_configured():
		return []
	return await gj.call("fetch_scores", GameJoltConfig.table_for(mode), limit, false)


## Fetches only the signed-in player's rows, used for de-duplication.
static func fetch_mine(mode: String, limit: int = 100) -> Array:
	var gj := _gj()
	if gj == null or not is_signed_in():
		return []
	return await gj.call("fetch_scores", GameJoltConfig.table_for(mode), limit, true)


# -------------------------------------------------------------- submitting

## Submits a single run. Never marks anything submitted on failure.
static func submit_score(entry: Dictionary) -> Dictionary:
	var gj := _gj()
	if gj == null:
		return {"ok": false, "reason": "no_client"}
	if not is_configured():
		return {"ok": false, "reason": "not_configured"}
	if not is_signed_in():
		return {"ok": false, "reason": "not_logged_in"}

	var mode := str(entry.get("mode", ""))
	var table := GameJoltConfig.table_for(mode)
	var sync_id := str(entry.get("sync_id", ""))

	# Game Jolt has no idempotency key, so de-duplicate by checking the
	# player's own rows for a matching sync marker before writing.
	if not sync_id.is_empty():
		for row in await fetch_mine(mode):
			if str(row.get("sync_id", "")) == sync_id:
				SaveManager.mark_entry_submitted(sync_id)
				return {"ok": true, "reason": "already_submitted", "duplicate": true}

	var res: Dictionary = await gj.call("submit_score", entry, table)
	if res.get("ok", false):
		SaveManager.mark_entry_submitted(sync_id)
		return {"ok": true, "reason": "submitted"}
	return {"ok": false, "reason": str(res.get("reason", "api_error"))}


## Pushes every local run that Game Jolt has not accepted yet. Returns a report
## with counts so the UI can explain exactly what happened.
static func sync_pending() -> Dictionary:
	if _syncing:
		return {"ok": false, "reason": "busy", "submitted": 0, "failed": 0}
	if not is_signed_in():
		return {"ok": false, "reason": "not_logged_in", "submitted": 0, "failed": 0}
	_syncing = true
	var submitted := 0
	var failed := 0
	var last_reason := ""
	var queue := SaveManager.unsynced_entries()
	for entry in queue:
		var res: Dictionary = await submit_score(entry)
		if res.get("ok", false):
			submitted += 1
		else:
			failed += 1
			last_reason = str(res.get("reason", "unknown"))
	_syncing = false
	return {
		"ok": failed == 0,
		"submitted": submitted,
		"failed": failed,
		"reason": last_reason,
	}


static func pending_count() -> int:
	return SaveManager.unsynced_entries().size()


## Maps a raw API failure into a sentence a player can act on.
static func explain(reason: String) -> String:
	match reason:
		"not_configured":
			return "This build has no online credentials, so scores cannot be uploaded."
		"not_logged_in":
			return "Sign in with your Game Jolt account first."
		"busy":
			return "A sync is already running."
		"http_start_failed", "http_0":
			return "Could not reach Game Jolt. Check your connection and try again."
		"bad_json":
			return "Game Jolt returned an unexpected response. Try again later."
		"already_submitted", "submitted":
			return "Uploaded to Game Jolt."
	return "Upload failed (%s). Your score is still saved on this device." % reason
