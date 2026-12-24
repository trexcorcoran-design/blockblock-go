extends Node

## Autoload: persistent player data — settings, statistics, local leaderboard
## and achieved milestones. Saved as JSON in user:// so it survives updates.
##
## The architecture is deliberately split so an online backend can replace or
## augment the local leaderboard later (see scripts/net/leaderboard_backend.gd).

const SAVE_PATH := "user://tetris_champions_save.json"
const SAVE_VERSION := 1
const MAX_LEADERBOARD := 100
const MAX_NAME_LENGTH := 16
## Maximum number of saved leaderboard names the player can pick between when a
## run finishes (oldest name is replaced when a new one is added at the cap).
const MAX_NAMES := 8

## Places that play music, each with three on-theme tracks to pick from.
const MUSIC_CONTEXTS := ["menu", "champions", "classic", "impossible"]
const MUSIC_CHOICES_PER_CONTEXT := 3

## Default keyboard bindings (physical key codes) per action.
const KEY_DEFAULTS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"soft_drop": [KEY_S, KEY_DOWN],
	"hard_drop": [KEY_SPACE],
	"rotate_cw": [KEY_UP, KEY_W, KEY_X],
	"rotate_ccw": [KEY_Z, KEY_CTRL],
	"hold": [KEY_C, KEY_SHIFT],
	"pause": [KEY_ESCAPE, KEY_P],
}

## Default controller bindings (button indices) per action.
const JOY_DEFAULTS := {
	"move_left": [JOY_BUTTON_DPAD_LEFT],
	"move_right": [JOY_BUTTON_DPAD_RIGHT],
	"soft_drop": [JOY_BUTTON_DPAD_DOWN],
	"hard_drop": [JOY_BUTTON_A],
	"rotate_cw": [JOY_BUTTON_B],
	"rotate_ccw": [JOY_BUTTON_X],
	"hold": [JOY_BUTTON_Y],
	"pause": [JOY_BUTTON_START],
}

const ACTIONS: Array[String] = [
	"move_left", "move_right", "soft_drop", "hard_drop",
	"rotate_cw", "rotate_ccw", "hold", "pause",
]

const RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

var data: Dictionary = {}


func _ready() -> void:
	_migrate_legacy_user_save()
	load_data()
	ensure_actions()
	apply_controls()
	apply_display()


## Renaming the project changes Godot's per-title user data folder, so the save
## file kept under its legacy name would otherwise look missing. On first run
## with no save in the current folder, copy the newest
## `tetris_champions_save.json` found in a sibling title folder (for example
## the previous "STRATAFALL: Champions Edition" or "TETRIS: Champions Edition"
## data folder). Existing saves in the current folder are never touched.
func _migrate_legacy_user_save() -> void:
	if OS.has_feature("web"):
		# Browser saves live in IndexedDB under one origin; there are no sibling
		# desktop title folders to scan.
		return
	if FileAccess.file_exists(SAVE_PATH):
		return
	var current_dir := OS.get_user_data_dir()
	if current_dir.is_empty():
		return
	var parent := current_dir.get_base_dir()
	var current_name := current_dir.get_file()
	var dir := DirAccess.open(parent)
	if dir == null:
		return
	var best_path := ""
	var best_time := -1
	for sub in dir.get_directories():
		if sub == current_name:
			continue
		var candidate := parent.path_join(sub).path_join(SAVE_PATH.get_file())
		if not FileAccess.file_exists(candidate):
			continue
		var modified := FileAccess.get_modified_time(candidate)
		if modified > best_time:
			best_time = modified
			best_path = candidate
	if best_path.is_empty():
		return
	var src := FileAccess.open(best_path, FileAccess.READ)
	if src == null:
		return
	var bytes := src.get_buffer(src.get_length())
	src.close()
	var dst := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if dst == null:
		return
	dst.store_buffer(bytes)
	dst.close()

# ------------------------------------------------------------------ saving

func _default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"player": {
			"name": "PLAYER",
			"player_id": "",
			"names": [],
			"online_name": "",
			"gamejolt_user": "",
			"gamejolt_token": "",
			"gamejolt_user_id": "",
		},
		"settings": {
			"music": 0.55,
			"sfx": 0.8,
			"music_tracks": {"menu": 0, "champions": 0, "classic": 0, "impossible": 0},
			"output_device": "Default",
			"effects": true,
			"fullscreen": false,
			"resolution": [1280, 720],
			"controls": {},
			"touch_controls": "auto",
			"last_update_check": 0,
		},
		"stats": {
			"games": 0,
			"time": 0.0,
			"lines": 0,
			"score_sum": 0,
			"longest": 0.0,
			"best_score": {"classic": 0, "champions": 0, "impossible": 0},
			"best_level": {"classic": 0, "champions": 0, "impossible": 0},
			"best_lines": {"classic": 0, "champions": 0, "impossible": 0},
		},
		"leaderboard": [],
		"milestones": {},
		"online": {"pending": []},
		## Records from retired solo modes, kept out of the active boards.
		## 1.4.0 archives solo Power-Up here (key "powerup").
		"legacy": {},
	}


func load_data() -> void:
	data = _default_data()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_merge_into(data, parsed)
	_migrate()
	data["leaderboard"] = _clean_leaderboard(data.get("leaderboard", []))


## Deep-merges saved values over defaults, so new keys get defaults when the
## save file is from an older version.
func _merge_into(target: Dictionary, source: Dictionary) -> void:
	for key in source.keys():
		var value: Variant = source[key]
		if typeof(value) == TYPE_DICTIONARY and target.has(key) and typeof(target[key]) == TYPE_DICTIONARY:
			_merge_into(target[key], value)
		else:
			target[key] = value


## Migrates pre-rename save data in place. The "original" mode id became
## "classic"; records, bests and leaderboard entries are carried over so a
## rename never wipes a player's history.
func _migrate() -> void:
	var stats: Dictionary = data.get("stats", {})
	for bucket in ["best_score", "best_level", "best_lines"]:
		var table: Dictionary = stats.get(bucket, {})
		if table.has("original"):
			table["classic"] = table["original"]
			table.erase("original")
		# Older saves predate the impossible mode. Give every solo mode a bucket
		# so a new mode can never write into a missing key.
		for mode in Branding.MODES:
			if not table.has(mode):
				table[mode] = 0
		stats[bucket] = table
	var board: Array = data.get("leaderboard", [])
	for entry in board:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("mode", "")) == "original":
			entry["mode"] = "classic"
	# 1.4.0: Power-Up became a multiplayer-only mode. Solo Power-Up history from
	# older saves (leaderboard entries and per-mode bests) is moved into a
	# hidden archive under data["legacy"]["powerup"] so nothing is silently
	# destroyed, then removed from the active boards and stats buckets, which
	# only cover the solo modes in Branding.MODES. Running this again on an
	# already-migrated save is a no-op that keeps the archive intact.
	var legacy: Dictionary = {}
	if typeof(data.get("legacy", null)) == TYPE_DICTIONARY:
		legacy = (data["legacy"] as Dictionary).duplicate(true)
	var archived: Dictionary = {}
	if typeof(legacy.get("powerup", null)) == TYPE_DICTIONARY:
		archived = legacy["powerup"]
	var archived_entries: Array = []
	if typeof(archived.get("leaderboard", null)) == TYPE_ARRAY:
		archived_entries = (archived["leaderboard"] as Array).duplicate(true)
	var kept_board: Array = []
	for entry in board:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("mode", "")) == "powerup":
			archived_entries.append((entry as Dictionary).duplicate(true))
		else:
			kept_board.append(entry)
	if kept_board.size() != board.size():
		data["leaderboard"] = kept_board
		board = kept_board
	var archive_best := {
		"best_score": int(archived.get("best_score", 0)),
		"best_level": int(archived.get("best_level", 0)),
		"best_lines": int(archived.get("best_lines", 0)),
	}
	for bucket in ["best_score", "best_level", "best_lines"]:
		var table: Dictionary = stats.get(bucket, {})
		if table.has("powerup"):
			archive_best[bucket] = maxi(int(archive_best[bucket]), int(table.get("powerup", 0)))
			table.erase("powerup")
			stats[bucket] = table
	if not archived_entries.is_empty() or int(archive_best["best_score"]) > 0 \
			or int(archive_best["best_level"]) > 0 or int(archive_best["best_lines"]) > 0:
		legacy["powerup"] = {
			"archived_in": "1.4.0",
			"leaderboard": archived_entries,
			"best_score": int(archive_best["best_score"]),
			"best_level": int(archive_best["best_level"]),
			"best_lines": int(archive_best["best_lines"]),
		}
	if not legacy.is_empty():
		data["legacy"] = legacy
	if not data.get("player", {}).has("player_id"):
		data["player"]["player_id"] = ""
	# Leaderboard names are a roster of at most MAX_NAMES (newest first).
	# Older saves could hold more, so keep the newest clean names only.
	var raw_names: Variant = data["player"].get("names", [])
	var kept_names: Array = []
	if typeof(raw_names) == TYPE_ARRAY:
		for raw in raw_names:
			var clean := _clean_name(str(raw))
			if not clean.is_empty() and not kept_names.has(clean):
				kept_names.append(clean)
			if kept_names.size() >= MAX_NAMES:
				break
	data["player"]["names"] = kept_names
	# Music used to be a single style ("auto" / "calm" / "intense"). It is now
	# a per-place track choice; old style keys are dropped and every place gets
	# a valid index (0 = the default track for that place).
	var settings: Dictionary = data.get("settings", {})
	settings.erase("music_style")
	var raw_tracks: Variant = settings.get("music_tracks", {})
	var tracks: Dictionary = raw_tracks if typeof(raw_tracks) == TYPE_DICTIONARY else {}
	for context in MUSIC_CONTEXTS:
		var pick: Variant = tracks.get(context, 0)
		var index := 0
		if typeof(pick) == TYPE_INT or typeof(pick) == TYPE_FLOAT:
			index = int(pick)
		tracks[context] = clampi(index, 0, MUSIC_CHOICES_PER_CONTEXT - 1)
	settings["music_tracks"] = tracks
	# Audio output device: "Default" follows the system default. Anything that
	# is not a usable device name falls back to "Default".
	var raw_device: Variant = settings.get("output_device", "Default")
	if typeof(raw_device) == TYPE_STRING and not (raw_device as String).strip_edges().is_empty():
		settings["output_device"] = (raw_device as String).strip_edges()
	else:
		settings["output_device"] = "Default"
	# On-screen controls: "auto" (detect a touchscreen) is the default. A
	# missing, broken or unknown value falls back to auto; an explicit
	# "touch" / "keyboard" choice survives.
	settings["touch_controls"] = Device.normalized_pref(settings.get("touch_controls", Device.PREF_AUTO))
	data["settings"] = settings


func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()

# --------------------------------------------------------------- settings

func setting(key: String, fallback: Variant = null) -> Variant:
	return data.get("settings", {}).get(key, fallback)


func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	save()
	if key == "music" or key == "sfx":
		Audio.apply_volumes()
	elif key == "music_tracks":
		Audio.on_track_choice_changed()
	elif key == "output_device":
		Audio.on_output_device_changed()
	elif key == "fullscreen" or key == "resolution":
		apply_display()


func player_name() -> String:
	return str(data.get("player", {}).get("name", "PLAYER"))


func set_player_name(name: String) -> void:
	var clean := _clean_name(name)
	if clean.is_empty():
		clean = "PLAYER"
	data["player"]["name"] = clean
	remember_name(clean)
	save()


## Names the player can pick between on the finish screen, newest first.
## Holds at most MAX_NAMES names. The current display name is offered too while
## there is room, so it is always one click away.
func known_names() -> Array[String]:
	var out: Array[String] = []
	for raw in data.get("player", {}).get("names", []):
		var clean := _clean_name(str(raw))
		if not clean.is_empty() and not out.has(clean):
			out.append(clean)
	var current := player_name()
	if not current.is_empty() and not out.has(current) and out.size() < MAX_NAMES:
		out.push_front(current)
	if out.size() > MAX_NAMES:
		out.resize(MAX_NAMES)
	return out


## Remembers a name for the finish screen's quick-pick list. Keeps at most
## MAX_NAMES names, newest first. Returns the oldest name that was pushed out
## to make room for a new one ("" when nothing was replaced).
func remember_name(name: String) -> String:
	var clean := _clean_name(name)
	if clean.is_empty():
		return ""
	var names: Array = data.get("player", {}).get("names", [])
	var kept: Array = []
	for raw in names:
		var old := _clean_name(str(raw))
		if not old.is_empty() and old != clean and not kept.has(old):
			kept.append(old)
	kept.push_front(clean)
	var evicted := ""
	while kept.size() > MAX_NAMES:
		evicted = str(kept.pop_back())
	data["player"]["names"] = kept
	return evicted


## Changes the name attached to one stored run, used when the player picks a
## different name for a run already on the leaderboard.
func rename_entry(sync_id: String, name: String) -> bool:
	var clean := _clean_name(name)
	if clean.is_empty() or sync_id.is_empty():
		return false
	for entry in data.get("leaderboard", []):
		if str(entry.get("sync_id", "")) == sync_id:
			entry["name"] = clean
			remember_name(clean)
			save()
			return true
	return false


func _clean_name(name: String) -> String:
	var clean := name.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if clean.is_empty():
		return ""
	return clean.left(MAX_NAME_LENGTH)


## Permanent internal identity. It never changes when the display name changes
## and is the key used for online records and trophies.
func player_id() -> String:
	var id := str(data.get("player", {}).get("player_id", ""))
	if id.is_empty():
		var bytes := Crypto.new().generate_random_bytes(12)
		id = bytes.hex_encode()
		data["player"]["player_id"] = id
		save()
	return id


func online_name() -> String:
	return str(data.get("player", {}).get("online_name", ""))


func set_online_identity(user: String, token: String, uid := "") -> void:
	data["player"]["gamejolt_user"] = user
	data["player"]["gamejolt_token"] = token
	data["player"]["gamejolt_user_id"] = uid
	data["player"]["online_name"] = user
	save()


func set_online_user_id(uid: String) -> void:
	if uid.is_empty():
		return
	data["player"]["gamejolt_user_id"] = uid
	save()


func online_user_id() -> String:
	return str(data.get("player", {}).get("gamejolt_user_id", ""))


func clear_online_identity() -> void:
	data["player"]["gamejolt_user"] = ""
	data["player"]["gamejolt_token"] = ""
	data["player"]["gamejolt_user_id"] = ""
	data["player"]["online_name"] = ""
	save()


# ------------------------------------------------------- online queue

## Scores that could not be submitted yet (offline or unconfigured backend).
func queue_submission(entry: Dictionary) -> void:
	data["online"]["pending"].append(entry)
	save()


func pending_submissions() -> Array:
	return data.get("online", {}).get("pending", [])


func replace_pending(entries: Array) -> void:
	data["online"]["pending"] = entries
	save()


func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fullscreen: bool = bool(setting("fullscreen", false))
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		# A browser tab decides its own size; resizing the window is desktop-only.
		if OS.has_feature("web"):
			return
		var res: Array = setting("resolution", [1280, 720])
		if res is Array and res.size() == 2:
			DisplayServer.window_set_size(Vector2i(int(res[0]), int(res[1])))

# ----------------------------------------------------------------- input

func ensure_actions() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)


func apply_controls() -> void:
	ensure_actions()
	var overrides: Dictionary = setting("controls", {})
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		if overrides.has(action):
			var binding: Dictionary = overrides[action]
			InputMap.action_add_event(action, _event_from_binding(binding))
			continue
		for code in KEY_DEFAULTS.get(action, []):
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action, key)
		for button in JOY_DEFAULTS.get(action, []):
			var joy := InputEventJoypadButton.new()
			joy.button_index = button
			InputMap.action_add_event(action, joy)
		# Sticks drive left/right/down as well.
		if action == "move_left":
			_add_axis(action, JOY_AXIS_LEFT_X, -1.0)
		elif action == "move_right":
			_add_axis(action, JOY_AXIS_LEFT_X, 1.0)
		elif action == "soft_drop":
			_add_axis(action, JOY_AXIS_LEFT_Y, 1.0)


func _add_axis(action: String, axis: int, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	InputMap.action_add_event(action, motion)


## Rebinds an action to a single key or controller button.
func set_control(action: String, event: InputEvent) -> void:
	var binding := {}
	if event is InputEventKey:
		var key := event as InputEventKey
		var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
		binding = {"type": "key", "code": code}
	elif event is InputEventJoypadButton:
		binding = {"type": "joy", "code": (event as InputEventJoypadButton).button_index}
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) < 0.5:
			return
		binding = {"type": "axis", "axis": motion.axis, "value": signf(motion.axis_value)}
	else:
		return
	data["settings"]["controls"][action] = binding
	save()
	apply_controls()


func _event_from_binding(binding: Dictionary) -> InputEvent:
	match str(binding.get("type", "")):
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = int(binding.get("code", 0))
			return key
		"joy":
			var joy := InputEventJoypadButton.new()
			joy.button_index = int(binding.get("code", 0))
			return joy
		"axis":
			var motion := InputEventJoypadMotion.new()
			motion.axis = int(binding.get("axis", 0))
			motion.axis_value = float(binding.get("value", 1.0))
			return motion
	return InputEventKey.new()


func control_label(action: String) -> String:
	var overrides: Dictionary = setting("controls", {})
	if overrides.has(action):
		var binding: Dictionary = overrides[action]
		match str(binding.get("type", "")):
			"key":
				return OS.get_keycode_string(int(binding.get("code", 0)))
			"joy":
				return "Pad %d" % int(binding.get("code", 0))
			"axis":
				return "Stick %d" % int(binding.get("axis", 0))
	if KEY_DEFAULTS.has(action) and KEY_DEFAULTS[action].size() > 0:
		return OS.get_keycode_string(KEY_DEFAULTS[action][0])
	return "—"

# ------------------------------------------------------- stats & records

func stats() -> Dictionary:
	return data.get("stats", {})


func personal_best(mode: String) -> Dictionary:
	var s := stats()
	return {
		"score": int(s.get("best_score", {}).get(mode, 0)),
		"level": int(s.get("best_level", {}).get(mode, 0)),
		"lines": int(s.get("best_lines", {}).get(mode, 0)),
	}


func average_score() -> float:
	var s := stats()
	var games := int(s.get("games", 0))
	if games <= 0:
		return 0.0
	return float(s.get("score_sum", 0)) / float(games)


func achieved_milestones() -> Dictionary:
	return data.get("milestones", {})


func mark_milestone(id: String) -> void:
	data["milestones"][id] = true


## Validates and records a finished game. Returns a small report used by the
## finish screen (game over or victory), where the player chooses which saved
## name — or new name — the run is stored under.
func record_game(result: Dictionary, name_override := "") -> Dictionary:
	var bytes := Crypto.new().generate_random_bytes(8)
	var entry_name := _clean_name(name_override)
	if entry_name.is_empty():
		entry_name = player_name()
	var entry := {
		"name": entry_name,
		"mode": str(result.get("mode", "champions")),
		"score": int(result.get("score", 0)),
		"level": int(result.get("level", 0)),
		"lines": int(result.get("lines", 0)),
		"date": str(result.get("date", Time.get_date_string_from_system())),
		"duration": int(result.get("duration", 0)),
		"tetrises": int(result.get("tetrises", 0)),
		"tspins": int(result.get("tspins", 0)),
		"combo": int(result.get("combo", 0)),
		"pieces": int(result.get("pieces", 0)),
		"won": bool(result.get("won", false)),
		"verified": false,
		## Distinguishes "stored on this device" from "accepted by Game Jolt".
		## Nothing is ever marked submitted without a successful API response.
		"sync": "local",
		"sync_id": bytes.hex_encode(),
	}

	var report := {
		"entry": entry,
		"accepted": validate_entry(entry),
		"recorded": false,
		"new_best_score": false,
		"new_best_level": false,
		"new_longest": false,
		"evicted_name": "",
	}

	var s := stats()
	var mode: String = entry["mode"]
	s["games"] = int(s.get("games", 0)) + 1
	s["time"] = float(s.get("time", 0.0)) + float(entry["duration"])
	s["lines"] = int(s.get("lines", 0)) + entry["lines"]
	s["score_sum"] = int(s.get("score_sum", 0)) + entry["score"]
	if float(entry["duration"]) > float(s.get("longest", 0.0)):
		s["longest"] = float(entry["duration"])
		report["new_longest"] = true

	if not s["best_score"].has(mode):
		s["best_score"][mode] = 0
	if not s["best_level"].has(mode):
		s["best_level"][mode] = 0
	if not s["best_lines"].has(mode):
		s["best_lines"][mode] = 0

	if entry["score"] > int(s["best_score"][mode]):
		s["best_score"][mode] = entry["score"]
		report["new_best_score"] = true
	if entry["level"] > int(s["best_level"][mode]):
		s["best_level"][mode] = entry["level"]
		report["new_best_level"] = true
	if entry["lines"] > int(s["best_lines"][mode]):
		s["best_lines"][mode] = entry["lines"]

	# Store achieved-milestone ids are persisted by the game screen before
	# this call, so nothing else is needed here.

	if report["accepted"] and entry["score"] > 0:
		data["leaderboard"].append(entry)
		data["leaderboard"] = _clean_leaderboard(data["leaderboard"])
		report["recorded"] = true
		report["evicted_name"] = remember_name(entry_name)
		save()
	else:
		save()

	return report


## Basic local sanity checks. This is NOT competitive verification — it only
## rejects obviously impossible or corrupted numbers. Real verification must
## happen server-side (see leaderboard_backend.gd).
func validate_entry(entry: Dictionary) -> bool:
	var score := int(entry.get("score", 0))
	var level := int(entry.get("level", 0))
	var lines := int(entry.get("lines", 0))
	var duration := int(entry.get("duration", 0))
	if score < 0 or level < 0 or lines < 0 or duration < 0:
		return false
	if score > 1000000000000:
		return false
	if level > 10000 or lines > 1000000:
		return false
	# No human clears hundreds of lines per second.
	if lines > duration * 60 + 500:
		return false
	# A level can never be wildly higher than lines allow.
	if level > lines / 10 + 50:
		return false
	return true


func _clean_leaderboard(entries: Array) -> Array:
	var valid: Array = []
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = raw
		if validate_entry(e):
			valid.append(e)
	valid.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("score", 0)) > int(b.get("score", 0)))
	if valid.size() > MAX_LEADERBOARD:
		valid.resize(MAX_LEADERBOARD)
	return valid


func leaderboard_for(mode: String) -> Array:
	var out: Array = []
	for entry in data.get("leaderboard", []):
		if str(entry.get("mode", "")) == mode:
			if not entry.has("sync"):
				entry["sync"] = "local"
			out.append(entry)
	return out


## Solo Power-Up records archived by the 1.4.0 migration (hidden from the
## active boards). Returns a copy, or {} when there is nothing archived.
func archived_powerup() -> Dictionary:
	if typeof(data.get("legacy", null)) != TYPE_DICTIONARY:
		return {}
	var legacy: Dictionary = data["legacy"]
	if typeof(legacy.get("powerup", null)) != TYPE_DICTIONARY:
		return {}
	return (legacy["powerup"] as Dictionary).duplicate(true)


## Wipes every local leaderboard entry and resets the per-mode personal bests
## shown beside the boards. Lifetime totals, milestones, saved names and
## settings are kept. Returns how many leaderboard entries were removed.
func clear_leaderboard() -> int:
	var removed := int(data.get("leaderboard", []).size())
	data["leaderboard"] = []
	data["online"]["pending"] = []
	var s := stats()
	for bucket in ["best_score", "best_level", "best_lines"]:
		var table: Dictionary = s.get(bucket, {})
		for mode in Branding.MODES:
			table[mode] = 0
		s[bucket] = table
	save()
	return removed


## Number of recorded victories across every mode.
func win_count() -> int:
	var total := 0
	for entry in data.get("leaderboard", []):
		if bool(entry.get("won", false)):
			total += 1
	return total


## Marks one stored run as accepted by the online service. Only called after a
## successful API response, so the local list can distinguish the two states.
func mark_entry_submitted(sync_id: String) -> void:
	if sync_id.is_empty():
		return
	for entry in data.get("leaderboard", []):
		if str(entry.get("sync_id", "")) == sync_id:
			entry["sync"] = "submitted"
			break
	save()


## Runs that have not been accepted online yet, newest first.
func unsynced_entries() -> Array:
	var out: Array = []
	for entry in data.get("leaderboard", []):
		var state := str(entry.get("sync", "local"))
		if state != "submitted" and int(entry.get("score", 0)) > 0:
			out.append(entry)
	return out
