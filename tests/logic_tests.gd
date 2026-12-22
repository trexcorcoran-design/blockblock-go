extends SceneTree

## Headless test runner for the pure gameplay layer.
##
## Run with:
##   godot --headless --path <project> --script res://tests/logic_tests.gd
##
## Exits 0 when every check passes, 1 otherwise.

var _passed := 0
var _failed := 0


func _initialize() -> void:
	print("=== blockblockgo — logic tests ===")
	_test_tetrominoes()
	_test_wall_kicks()
	_test_board()
	_test_line_clears()
	_test_nes_scoring()
	_test_champions_scoring()
	_test_milestones()
	_test_score_validation()
	_test_ruleset()
	_test_versions()
	_test_branding_modes_and_migration()
	_test_leaderboard_names()
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  ok    ", label)
	else:
		_failed += 1
		push_error("FAILED: " + label)
		print("  FAIL  ", label)


# ------------------------------------------------------------- tetrominoes

func _test_tetrominoes() -> void:
	print("\n[tetrominoes]")
	_check(Tetromino.TYPES.size() == 7, "seven piece types")
	for type in Tetromino.TYPES:
		var counts: Array[int] = []
		for rot in range(4):
			counts.append(Tetromino.blocks(type, rot).size())
		var all_four := true
		for c in counts:
			if c != 4:
				all_four = false
		_check(all_four, "%s has four blocks in all rotations" % type)
		# Rotation must stay inside a 4x4 box.
		var inside := true
		for rot in range(4):
			for b in Tetromino.blocks(type, rot):
				if b.x < 0 or b.x > 3 or b.y < 0 or b.y > 3:
					inside = false
		_check(inside, "%s rotations fit a 4x4 box" % type)
	_check(Tetromino.blocks("I", 0).size() == 4, "I spawn state has four blocks")
	_check(Tetromino.blocks("T", 1) == Tetromino.blocks("T", 5),
		"cached blocks wrap rotations the same way")
	_check(Tetromino.nes_blocks(3) == Tetromino.nes_blocks(3 + Tetromino.NES_ORIENTATIONS.size()),
		"cached NES blocks follow the orientation cycle")
	_check(Tetromino.spawn_position("O") == Vector2i(4, -1), "O spawn column centred")


func _test_wall_kicks() -> void:
	print("\n[wall kicks]")
	_check(Tetromino.kicks("O", 0, 1) == [Vector2i.ZERO], "O never kicks")
	_check(Tetromino.kicks("I", 0, 1).size() == 5, "I has five SRS candidates")
	_check(Tetromino.kicks("T", 0, 1).size() == 5, "T has five SRS candidates")
	_check(Tetromino.kicks("T", 0, 0)[0] == Vector2i.ZERO, "first candidate is always no offset")


# -------------------------------------------------------------------- board

func _test_board() -> void:
	print("\n[board]")
	var b := Board.new(10, 20)
	_check(b.cells.size() == 20, "board has 20 rows")
	_check(b.cells[0].size() == 10, "rows are 10 wide")
	_check(b.is_free(0, 0), "empty cell is free")
	_check(not b.is_free(-1, 0), "left wall blocks")
	_check(not b.is_free(10, 0), "right wall blocks")
	_check(not b.is_free(0, 20), "floor blocks")
	_check(b.is_free(0, -1), "above the field is free")

	# O piece falls to the floor.
	var blocks := Tetromino.blocks("O", 0)
	var pos := Tetromino.spawn_position("O")
	_check(b.can_place(blocks, pos), "O fits at spawn")
	var distance := b.drop_distance(blocks, pos)
	_check(distance == 19, "O falls 19 rows (spawn y=-1 -> y=18), got %d" % distance)

	b.place(blocks, Vector2i(pos.x, pos.y + distance), Tetromino.color_index("O"))
	_check(b.cells[19][4] == Tetromino.color_index("O"), "O occupies bottom row")
	_check(not b.can_place(blocks, Vector2i(pos.x, pos.y + distance + 1)), "cannot fall through floor")

	var sig0 := b.cell_signature()
	_check(sig0 == b.cell_signature(), "cell signature is stable for an unchanged board")
	b.cells[3][7] = 4
	var sig1 := b.cell_signature()
	_check(sig1 != sig0 and sig1 == b.cell_signature(), "cell signature changes when a cell changes")
	b.cells[3][7] = -1
	_check(b.cell_signature() == sig0, "cell signature returns after undoing the change")


func _test_line_clears() -> void:
	print("\n[line clears]")
	var b := Board.new(10, 20)
	for x in range(10):
		b.cells[19][x] = 0
	b.cells[18][0] = 1
	_check(b.full_rows() == [19], "one full row detected")
	b.clear_rows(b.full_rows())
	_check(b.full_rows().is_empty(), "row cleared")
	_check(b.cells[19][0] == 1, "partial row shifted down")
	_check(b.cells[0][5] == -1, "blank row inserted at top")
	_check(b.cells.size() == 20, "row count preserved")

	# Four-row clear.
	var b2 := Board.new(10, 20)
	for y in range(16, 20):
		for x in range(10):
			b2.cells[y][x] = 2
	_check(b2.full_rows().size() == 4, "four full rows detected")
	b2.clear_rows(b2.full_rows())
	_check(b2.full_rows().is_empty(), "four rows cleared")
	_check(b2.stack_height() == 0, "board empty after clearing all rows")


# ------------------------------------------------------------------ scoring

func _test_nes_scoring() -> void:
	print("\n[nes scoring]")
	_check(Scoring.nes_clear(1, 0) == 40, "single at level 0 = 40")
	_check(Scoring.nes_clear(2, 0) == 100, "double at level 0 = 100")
	_check(Scoring.nes_clear(3, 0) == 300, "triple at level 0 = 300")
	_check(Scoring.nes_clear(4, 0) == 1200, "tetris at level 0 = 1200")
	_check(Scoring.nes_clear(4, 9) == 12000, "tetris at level 9 = 12000")
	_check(Scoring.nes_clear(0, 5) == 0, "no lines = no points")
	_check(Scoring.nes_soft_drop_points(10, 0) == 5, "soft drop 1 pt / 2 rows below level 10")
	_check(Scoring.nes_soft_drop_points(10, 10) == 10, "soft drop 1 pt / row from level 10")
	_check(Scoring.NES_MAX_SCORE == 999999, "NES cap is 999,999")


func _test_champions_scoring() -> void:
	print("\n[champions scoring]")
	_check(Scoring.champions_clear(1, false, false, false, -1, 1) == 100, "single = 100 × level")
	_check(Scoring.champions_clear(2, false, false, false, -1, 1) == 300, "double = 300 × level")
	_check(Scoring.champions_clear(3, false, false, false, -1, 1) == 500, "triple = 500 × level")
	_check(Scoring.champions_clear(4, false, false, false, -1, 1) == 800, "tetris = 800 × level")
	_check(Scoring.champions_clear(4, false, false, false, -1, 10) == 8000, "tetris scales with level")
	_check(Scoring.champions_clear(4, false, false, true, -1, 1) == 1200, "back-to-back tetris ×1.5")
	_check(Scoring.champions_clear(2, true, false, false, -1, 1) == 1200, "T-spin double = 1200")
	_check(Scoring.champions_clear(1, true, true, false, -1, 1) == 200, "T-spin mini single = 200")
	_check(Scoring.champions_clear(4, false, false, false, 1, 1) == 850, "single combo adds 50 × combo × level")


# --------------------------------------------------------------- milestones

func _test_milestones() -> void:
	print("\n[milestones]")
	var achieved := {}
	var first := Milestones.check("champions", {"lines": 0, "score": 0, "level": 1, "tetrises": 0, "tspins": 0, "combo": 0}, achieved)
	_check(first.is_empty(), "no milestones at zero progress")

	var triggered := Milestones.check("champions", {
		"level": 30, "score": 100000, "lines": 100, "tetrises": 1, "tspins": 0, "combo": 0
	}, achieved)
	var ids: Array[String] = []
	for entry in triggered:
		ids.append(str(entry["id"]))
	_check(ids.has("champ_first_tetris"), "first tetris milestone fires")
	_check(ids.has("champ_level_30"), "level 30 milestone fires")
	_check(ids.has("champ_lines_100"), "100 lines milestone fires")
	_check(not ids.has("champ_level_100"), "unreached milestone stays locked")

	var again := Milestones.check("champions", {
		"level": 30, "score": 100000, "lines": 100, "tetrises": 1, "tspins": 0, "combo": 0
	}, achieved)
	_check(again.is_empty(), "achieved milestones never fire twice")

	var classic := Milestones.check("classic", {"score": 0, "level": 29, "lines": 0, "tetrises": 0, "tspins": 0, "combo": 0}, {})
	var has_top_speed := false
	for entry in classic:
		if str(entry["id"]) == "orig_level_29":
			has_top_speed = true
	_check(has_top_speed, "top-speed milestone exists")
	_check(Milestones.by_id("orig_level_29").has("fact"), "milestones carry historical facts")
	_check(Milestones.for_mode("champions").size() > 0, "champions milestone list is populated")
	_check(Milestones.for_mode("classic").size() > 0, "classic milestone list is populated")


# ------------------------------------------------------- save validation

func _test_score_validation() -> void:
	print("\n[score validation]")
	var manager = load("res://scripts/autoload/save_manager.gd").new()
	_check(manager.validate_entry({
		"score": 250000, "level": 30, "lines": 300, "duration": 900
	}), "plausible run accepted")
	_check(not manager.validate_entry({
		"score": -5, "level": 1, "lines": 1, "duration": 10
	}), "negative score rejected")
	_check(not manager.validate_entry({
		"score": 5000, "level": 9999, "lines": 5, "duration": 10
	}), "impossible level rejected")
	_check(not manager.validate_entry({
		"score": 5000, "level": 5, "lines": 999999, "duration": 1
	}), "impossible line rate rejected")
	_check(not manager.validate_entry({
		"score": 99999999999999, "level": 1, "lines": 1, "duration": 10
	}), "out-of-range score rejected")
	manager.free()


func _test_versions() -> void:
	print("\n[update versions]")
	_check(VersionUtil.is_newer("1.2.0", "1.1.0"), "minor version is newer")
	_check(VersionUtil.is_newer("v1.1.1", "1.1.0"), "leading v is ignored")
	_check(not VersionUtil.is_newer("1.1.0", "1.1"), "1.1.0 equals 1.1")
	_check(not VersionUtil.is_newer("1.0.9", "1.1.0"), "older version is not newer")
	_check(not VersionUtil.is_newer("1.1.0-beta.1", "1.1.0"), "pre-release is not offered over the release")
	_check(VersionUtil.compare("2.0", "1.99.99") > 0, "major version dominates")
	_check(VersionUtil.compare("1.1.0", "1.1.0") == 0, "identical versions compare equal")

	var digest := "sha256:" + "a".repeat(64)
	_check(VersionUtil.digest_matches(digest, "a".repeat(64)), "checksum matching accepts a good digest")
	_check(VersionUtil.digest_matches(digest.to_upper(), "a".repeat(64)), "checksum matching is case-insensitive")
	_check(not VersionUtil.digest_matches(digest, "b".repeat(64)), "checksum matching rejects a bad digest")
	_check(not VersionUtil.digest_matches("", "a".repeat(64)), "missing digest never verifies")

	var assets := [
		{"name": "blockblockgo-1.2.0-windows.zip", "browser_download_url": "https://example.test/w.zip"},
		{"name": "blockblockgo-1.2.0.apk", "browser_download_url": "https://example.test/a.apk"},
		{"name": "SHA256SUMS.txt", "browser_download_url": "https://example.test/sums"},
	]
	_check(str(VersionUtil.pick_asset(assets, false).get("name", "")).ends_with(".zip"), "desktop picks the zip")
	_check(str(VersionUtil.pick_asset(assets, true).get("name", "")).ends_with(".apk"), "android picks the apk")
	_check(VersionUtil.pick_asset([], false).is_empty(), "no assets yields an empty pick")


func _test_ruleset() -> void:
	print("\n[ruleset]")
	_check(Ruleset.REFERENCE.to_lower().contains("classic"), "reference names the Classic rule set")
	_check(Ruleset.REFERENCE.to_lower().contains("original implementation"), "reference states it is an original implementation")
	_check(not Ruleset.REFERENCE.contains("Nintendo"), "reference does not claim a commercial release")
	_check(Ruleset.NOTES.size() >= 8, "ruleset documents its quirks")
	_check(Ruleset.HISTORY.size() > 0, "historical context is kept separate from the rules")


# ----------------------------------------------- branding / modes / migration

func _test_branding_modes_and_migration() -> void:
	print("\n[branding, modes and migration]")
	_check(Branding.NAME == "blockblockgo", "public name is blockblockgo")
	_check(Branding.FULL_NAME == "blockblockgo", "full name is blockblockgo")
	_check(not Branding.DISCLAIMER.to_lower().contains("stratafall"), "disclaimer carries no old name")
	_check(Branding.VERSION == "1.2.6" and Branding.VERSION_TAG == "v1.2.6", "version is 1.2.6")
	_check(Branding.WEB_URL == "https://trexcorcoran-design.github.io/blockblock-go/",
		"web version URL points at the GitHub Pages site")
	_check(Branding.MODES == ["champions", "classic", "impossible"], "three playable modes in menu order")
	_check(Branding.mode_name("impossible") == "Impossible Edition", "impossible mode has a display name")
	_check(Branding.mode_short("impossible") == "IMPOSSIBLE", "impossible mode has a short label")
	for mode in Branding.MODES:
		_check(Branding.win_lines(mode) > 0, "win goal defined for %s" % mode)
	_check(Branding.win_lines("impossible") < Branding.win_lines("champions"),
		"impossible goal is shorter but harder")
	_check(Branding.win_lines("unknown") == 0, "unknown mode has no win goal")

	# Impossible rules: fast gravity, tight lock delay, few resets, rising rows.
	_check(GameScreen.IMPOSSIBLE_LOCK_DELAY < GameScreen.LOCK_DELAY, "impossible lock delay is shorter")
	_check(GameScreen.IMPOSSIBLE_MAX_LOCK_RESETS < GameScreen.MAX_LOCK_RESETS, "impossible allows fewer lock resets")
	_check(GameScreen.IMPOSSIBLE_GRAVITY_START < 0.2, "impossible gravity starts fast")
	_check(GameScreen.IMPOSSIBLE_GRAVITY_FLOOR >= 0.016, "impossible gravity stays frame-safe")
	_check(GameScreen.IMPOSSIBLE_GARBAGE_INTERVAL > 0.0, "impossible garbage rises on a timer")
	_check(GameScreen.IMPOSSIBLE_GARBAGE_FIRST > 0.0, "first garbage row gives a short grace period")

	# Legacy save path is kept so upgrading players retain their data.
	var manager = load("res://scripts/autoload/save_manager.gd").new()
	_check(manager.SAVE_PATH == "user://tetris_champions_save.json", "save path stays legacy-compatible")
	manager.data = manager._default_data()
	var default_tracks: Dictionary = manager.data["settings"]["music_tracks"]
	_check(default_tracks.size() == 4 and int(default_tracks.get("menu", -1)) == 0
		and int(default_tracks.get("champions", -1)) == 0 and int(default_tracks.get("classic", -1)) == 0
		and int(default_tracks.get("impossible", -1)) == 0,
		"new saves default every place to its first music track")
	_check(not manager.data["settings"].has("music_style"), "the old single music style setting is gone")
	_check(str(manager.data["settings"].get("output_device", "")) == "Default",
		"new saves follow the system default audio output")
	_check(str(manager.data["settings"].get("touch_controls", "")) == "auto",
		"new saves default on-screen controls to auto-detect")
	_check(Device.normalized_pref("auto") == "auto" and Device.normalized_pref("touch") == "touch"
		and Device.normalized_pref("keyboard") == "keyboard",
		"known on-screen control preferences are kept")
	_check(Device.normalized_pref("sometimes") == "auto" and Device.normalized_pref(42) == "auto"
		and Device.normalized_pref(null) == "auto",
		"unknown on-screen control values fall back to auto-detect")
	_check(manager.data["stats"]["best_score"].has("impossible"), "default stats include impossible")

	# Simulate a pre-rename save and migrate it in place.
	var old: Dictionary = manager._default_data()
	old["stats"]["best_score"] = {"original": 500}
	old["stats"]["best_level"] = {"original": 3}
	old["stats"]["best_lines"] = {"original": 24}
	old["leaderboard"] = [{
		"mode": "original", "name": "OLD", "score": 500, "level": 3, "lines": 24,
		"duration": 120, "sync_id": "abc123",
	}]
	old["player"].erase("names")
	old["settings"].erase("music_tracks")
	old["settings"]["music_style"] = "hyper"
	old["settings"].erase("output_device")
	old["settings"].erase("touch_controls")
	manager.data = old
	manager._migrate()
	_check(manager.data["stats"]["best_score"].get("classic", -1) == 500, "original score migrates to classic")
	_check(not manager.data["stats"]["best_score"].has("original"), "original bucket is removed")
	_check(manager.data["stats"]["best_level"].get("impossible", -1) == 0, "impossible buckets added on migration")
	_check(str(manager.data["leaderboard"][0]["mode"]) == "classic", "original leaderboard entry migrates to classic")
	var migrated_tracks: Dictionary = manager.data["settings"]["music_tracks"]
	_check(migrated_tracks.size() == 4 and int(migrated_tracks.get("menu", -1)) == 0
		and int(migrated_tracks.get("champions", -1)) == 0 and int(migrated_tracks.get("classic", -1)) == 0
		and int(migrated_tracks.get("impossible", -1)) == 0,
		"old saves gain a default track choice for every place")
	_check(not manager.data["settings"].has("music_style"), "legacy music style is dropped on migration")
	_check(str(manager.data["settings"].get("output_device", "")) == "Default",
		"old saves gain the system default audio output")
	_check(str(manager.data["settings"].get("touch_controls", "")) == "auto",
		"old saves without an on-screen controls choice use auto-detect")
	_check(manager.data["player"].has("names"), "old saves gain the names list")
	old["settings"]["touch_controls"] = "keyboard"
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["touch_controls"]) == "keyboard",
		"an explicit on-screen controls choice survives migration")
	old["settings"]["touch_controls"] = "sometimes"
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["touch_controls"]) == "auto",
		"a broken on-screen controls value falls back to auto-detect")

	# Saved per-place choices survive, and broken values are made safe.
	old["settings"]["music_tracks"] = {"menu": 2, "champions": 9, "classic": -3, "impossible": "loud"}
	manager.data = old
	manager._migrate()
	var cleaned: Dictionary = manager.data["settings"]["music_tracks"]
	_check(int(cleaned["menu"]) == 2, "a valid track choice survives migration")
	_check(int(cleaned["champions"]) == 2, "an out-of-range track choice is clamped to the last option")
	_check(int(cleaned["classic"]) == 0, "a negative track choice is clamped to the first option")
	_check(int(cleaned["impossible"]) == 0, "a non-numeric track choice falls back to the default")

	# Output device choice: a real device name survives, junk falls back safely.
	old["settings"]["output_device"] = "  Speakers (Realtek(R) Audio)  "
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["output_device"]) == "Speakers (Realtek(R) Audio)",
		"a saved output device survives migration")
	old["settings"]["output_device"] = 12345
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["output_device"]) == "Default",
		"a non-text output device falls back to Default")
	old["settings"]["output_device"] = "   "
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["output_device"]) == "Default",
		"a blank output device falls back to Default")
	manager.free()


# ------------------------------------------------------- leaderboard names

func _test_leaderboard_names() -> void:
	print("\n[leaderboard names]")
	var manager = load("res://scripts/autoload/save_manager.gd").new()
	manager.data = manager._default_data()
	_check(manager.MAX_NAMES == 8, "leaderboard keeps at most 8 names")
	var evicted := ""
	for i in range(10):
		evicted = manager.remember_name("NAME %d" % (i + 1))
	_check(manager.known_names().size() == 8, "name roster is capped at 8")
	_check(manager.known_names()[0] == "NAME 10", "newest name is first")
	_check(manager.known_names().has("NAME 3") and not manager.known_names().has("NAME 1"),
		"oldest names are replaced first")
	_check(evicted == "NAME 2", "remember_name reports the replaced oldest name")
	var evicted_again: String = manager.remember_name("NAME 5")
	_check(evicted_again == "" and manager.known_names().size() == 8
		and manager.known_names()[0] == "NAME 5",
		"reusing a saved name moves it to the front without dropping another name")
	_check(manager.known_names().size() <= manager.MAX_NAMES,
		"known_names never offers more than 8 names")
	# Old saves could store more than 8 names; migration keeps the newest 8.
	var old: Dictionary = manager._default_data()
	var many: Array = []
	for i in range(12):
		many.append("OLD %d" % (i + 1))
	old["player"]["names"] = many
	manager.data = old
	manager._migrate()
	var migrated: Array = manager.data["player"]["names"]
	_check(migrated.size() == 8 and str(migrated[0]) == "OLD 1" and str(migrated[7]) == "OLD 8",
		"migration keeps the newest 8 names from older saves")
	old["player"]["names"] = "not a list"
	manager.data = old
	manager._migrate()
	_check(manager.data["player"]["names"] is Array and manager.data["player"]["names"].is_empty(),
		"broken names data falls back to an empty list")
	manager.free()
