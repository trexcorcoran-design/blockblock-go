extends Node

## Game Jolt Game API client (v1.2).
##
## SECURITY NOTE (read before publishing): the Game API authenticates requests
## with the game's private key, which must be embedded in the downloadable
## client. It can be extracted. It is therefore NOT a server-side secret and
## cannot by itself make scores cheat-proof. The key only lets clients submit
## to this game's own score tables and data store; it does not grant access to
## any account other than the one the player signed in with.
##
## Account model: players authenticate with their Game Jolt username and token.
## Game Jolt usernames are unique across the whole service and are the
## authoritative globally unique name. Changing a name happens on Game Jolt;
## this client never invents its own account names, because the Game API has no
## endpoint that would let a client reserve a unique name atomically.
##
## Scores are keyed by Game Jolt's numeric user id, not by the display name, so
## a rename does not orphan a player's submitted scores.

signal status_changed(message: String)
signal scores_fetched(scores: Array)
signal auth_changed(ok: bool, user: Dictionary)

const API := "https://api.gamejolt.com/api/game/v1_2"
const SERVICE := "Game Jolt"
const REQUEST_TIMEOUT := 15.0

## Taken from scripts/net/gamejolt_config.gd. Empty means "not configured": the
## game then stays fully playable offline and reports this honestly.
var game_id := ""
var private_key := ""

var _last_request_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	game_id = str(GameJoltConfig.GAME_ID)
	private_key = str(GameJoltConfig.PRIVATE_KEY)


func is_configured() -> bool:
	return not game_id.is_empty() and not private_key.is_empty()


func is_logged_in() -> bool:
	return is_configured() and not _username().is_empty() and not _token().is_empty()


func status_text() -> String:
	if not is_configured():
		return "Online leaderboard is not configured in this build — scores stay on this device."
	if not is_logged_in():
		return "Game Jolt is available. Sign in with your Game Jolt account to submit scores."
	return "Signed in to Game Jolt as %s." % _username()


func _username() -> String:
	return str(SaveManager.data.get("player", {}).get("gamejolt_user", ""))


func _token() -> String:
	return str(SaveManager.data.get("player", {}).get("gamejolt_token", ""))


func user_id() -> String:
	return str(SaveManager.data.get("player", {}).get("gamejolt_user_id", ""))


# ------------------------------------------------------------- transport

func _signed_url(endpoint: String, params: Dictionary) -> String:
	var merged := {"game_id": game_id}
	for key in params.keys():
		merged[key] = params[key]
	var parts: Array[String] = []
	for key in merged.keys():
		parts.append("%s=%s" % [String(key).uri_encode(), String(merged[key]).uri_encode()])
	parts.sort()
	var query := "&".join(parts)
	var unsigned := "%s/%s/?%s" % [API, endpoint, query]
	return "%s&signature=%s" % [unsigned, (unsigned + private_key).md5_text()]


## Game Jolt returns success as the *string* "true"/"false". GDScript's
## bool("false") is true, so the value is normalised explicitly here.
func _is_success(value: Variant) -> bool:
	if typeof(value) == TYPE_BOOL:
		return value
	return str(value).strip_edges().to_lower() == "true"


func _request(endpoint: String, params: Dictionary) -> Dictionary:
	if not is_configured():
		return {"ok": false, "reason": "not_configured"}
	# Gentle client-side pacing; Game Jolt rate-limits aggressively.
	var now := Time.get_ticks_msec()
	var wait := 900 - (now - _last_request_ms)
	if wait > 0:
		await get_tree().create_timer(float(wait) / 1000.0).timeout
	_last_request_ms = Time.get_ticks_msec()

	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT
	add_child(http)
	var err := http.request(_signed_url(endpoint, params))
	if err != OK:
		http.queue_free()
		return {"ok": false, "reason": "http_start_failed"}
	var result: Array = await http.request_completed
	http.queue_free()

	var code := int(result[1])
	var body: PackedByteArray = result[3]
	var text := body.get_string_from_utf8()
	if code != 200:
		return {"ok": false, "reason": "http_%d" % code, "body": text}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "bad_json"}
	var data: Dictionary = parsed.get("response", {})
	if not _is_success(data.get("success", false)):
		return {"ok": false, "reason": str(data.get("message", "api_error"))}
	data["ok"] = true
	return data


# ----------------------------------------------------------------- auth

## Verifies the stored Game Jolt username/token pair.
func verify_login() -> Dictionary:
	if not is_logged_in():
		return {"ok": false, "reason": "not_logged_in"}
	var res := await _request("users/auth", {"username": _username(), "user_token": _token()})
	if res.get("ok", false):
		var user: Variant = res.get("users", [])
		if typeof(user) == TYPE_ARRAY and not (user as Array).is_empty() and typeof(user[0]) == TYPE_DICTIONARY:
			SaveManager.set_online_user_id(str((user[0] as Dictionary).get("id", "")))
		status_changed.emit(status_text())
		auth_changed.emit(true, res)
	return res


## Stores credentials after the player supplies them. They are verified first;
## only verified credentials are saved.
func login(username: String, token: String) -> Dictionary:
	if not is_configured():
		return {"ok": false, "reason": "not_configured"}
	var res := await _request("users/auth", {"username": username.strip_edges(), "user_token": token.strip_edges()})
	if res.get("ok", false):
		var uid := ""
		var user: Variant = res.get("users", [])
		if typeof(user) == TYPE_ARRAY and not (user as Array).is_empty() and typeof(user[0]) == TYPE_DICTIONARY:
			uid = str((user[0] as Dictionary).get("id", ""))
		SaveManager.set_online_identity(username.strip_edges(), token.strip_edges(), uid)
		status_changed.emit(status_text())
		auth_changed.emit(true, res)
	else:
		auth_changed.emit(false, res)
	return res


func logout() -> void:
	SaveManager.clear_online_identity()
	auth_changed.emit(false, {})
	status_changed.emit(status_text())


## Looks up whether a Game Jolt account with this name exists. Game Jolt is the
## authority on uniqueness; this is only a convenience check. It cannot reserve
## the name — the player must register it on gamejolt.com.
func username_exists(username: String) -> Dictionary:
	if not is_configured():
		return {"ok": false, "reason": "not_configured"}
	return await _request("users/fetch", {"username": username})


# ---------------------------------------------------------------- scores

## Submits one finished game to a score table. `table_id` defaults to the main
## table. Returns {ok, reason}. Callers must keep local records regardless.
func submit_score(entry: Dictionary, table_id := "") -> Dictionary:
	if not is_logged_in():
		return {"ok": false, "reason": "not_logged_in"}
	var extra := {
		"mode": str(entry.get("mode", "")),
		"level": int(entry.get("level", 0)),
		"lines": int(entry.get("lines", 0)),
		"duration": int(entry.get("duration", 0)),
		"sync_id": str(entry.get("sync_id", "")),
	}
	var params := {
		"sort": int(entry.get("score", 0)),
		"score": _score_text(entry),
		"username": _username(),
		"user_token": _token(),
		"extra_data": JSON.stringify(extra),
	}
	if not table_id.is_empty():
		params["table_id"] = table_id
	return await _request("scores/add", params)


## Fetches one row per user, best first.
func fetch_scores(table_id := "", limit := 50, this_user := false) -> Array:
	if not is_configured():
		return []
	var params := {"limit": limit}
	if not table_id.is_empty():
		params["table_id"] = table_id
	if this_user:
		if not is_logged_in():
			return []
		params["username"] = _username()
		params["user_token"] = _token()
	var res := await _request("scores/fetch", params)
	var out: Array = []
	if res.get("ok", false):
		var raw: Variant = res.get("scores", [])
		if typeof(raw) == TYPE_DICTIONARY:
			raw = [raw]
		if typeof(raw) == TYPE_ARRAY:
			for s in raw:
				if typeof(s) != TYPE_DICTIONARY:
					continue
				var d: Dictionary = s
				var name := str(d.get("guest", ""))
				if name.is_empty():
					name = str(d.get("username", ""))
				var extra: Dictionary = {}
				var extra_raw := str(d.get("extra_data", ""))
				if not extra_raw.is_empty():
					var parsed: Variant = JSON.parse_string(extra_raw)
					if typeof(parsed) == TYPE_DICTIONARY:
						extra = parsed
				out.append({
					"name": name,
					"score": int(str(d.get("sort", "0")).to_int()),
					"score_text": str(d.get("score", "")),
					"date": str(d.get("stored", "")),
					"user_id": str(d.get("user_id", "")),
					"level": int(extra.get("level", 0)),
					"lines": int(extra.get("lines", 0)),
					"mode": str(extra.get("mode", "")),
					"sync_id": str(extra.get("sync_id", "")),
				})
	scores_fetched.emit(out)
	return out


func _score_text(entry: Dictionary) -> String:
	# Game Jolt displays this string next to the sort value. Keep it compact.
	return "%d pts · %d lines · lv %d" % [
		int(entry.get("score", 0)), int(entry.get("lines", 0)), int(entry.get("level", 0))
	]


# ------------------------------------------------------------- data store

## Writes a public (game-wide) data-store key. Used for shared records such as
## tournament definitions. Note: any client with the key can overwrite it —
## Game Jolt provides no atomic compare-and-set and no server-side validation.
func set_public(key: String, value: String) -> Dictionary:
	return await _request("data-store/set", {"key": key, "data": value})


func fetch_public(key: String) -> Dictionary:
	return await _request("data-store/fetch", {"key": key})


func get_public_keys() -> Array:
	var res := await _request("data-store/get-keys", {})
	if not res.get("ok", false):
		return []
	var raw: Variant = res.get("keys", [])
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for k in raw:
			out.append(str(k))
	return out


# --------------------------------------------------------- trophy records

## Game Jolt trophies are defined in the game's dashboard and awarded to the
## signed-in user. This is a per-account confirmation, not a client-side flag.
func award_trophy(trophy_id: int) -> Dictionary:
	if not is_logged_in():
		return {"ok": false, "reason": "not_logged_in"}
	var res := await _request("trophies/add-achieved", {
		"trophy_id": trophy_id,
		"username": _username(),
		"user_token": _token(),
	})
	if res.get("ok", false):
		status_changed.emit("Trophy %d recorded for %s." % [trophy_id, _username()])
	return res
