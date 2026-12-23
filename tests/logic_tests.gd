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
	_test_powerups()
	_test_match_rules()
	_test_party_manager()
	_test_net_play_contract()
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
	_check(Branding.VERSION == "1.3.0" and Branding.VERSION_TAG == "v1.3.0", "version is 1.3.0")
	_check(Branding.WEB_URL == "https://trexcorcoran-design.github.io/blockblock-go/",
		"web version URL points at the GitHub Pages site")
	_check(Branding.MODES == ["champions", "classic", "impossible", "powerup"],
		"four playable modes in menu order")
	_check(Branding.mode_name("impossible") == "Impossible Edition", "impossible mode has a display name")
	_check(Branding.mode_short("impossible") == "IMPOSSIBLE", "impossible mode has a short label")
	_check(Branding.mode_name("powerup") == "Power-Up Edition", "power-up mode has a display name")
	_check(Branding.mode_short("powerup") == "POWER-UP", "power-up mode has a short label")
	for mode in Branding.MODES:
		_check(Branding.win_lines(mode) > 0, "win goal defined for %s" % mode)
		_check(Branding.mode_color(mode) != Branding.mode_color("unknown"),
			"%s has its own accent colour" % mode)
	_check(Branding.win_lines("impossible") < Branding.win_lines("champions"),
		"impossible goal is shorter but harder")
	_check(Branding.win_lines("powerup") == 100, "power-up goal is 100 lines")
	_check(Branding.win_lines("unknown") == 0, "unknown mode has no win goal")

	# Impossible rules: fast gravity, tight lock delay, few resets, rising rows.
	var gs = load("res://scripts/game/game_screen.gd")
	_check(gs.IMPOSSIBLE_LOCK_DELAY < gs.LOCK_DELAY, "impossible lock delay is shorter")
	_check(gs.IMPOSSIBLE_MAX_LOCK_RESETS < gs.MAX_LOCK_RESETS, "impossible allows fewer lock resets")
	_check(gs.IMPOSSIBLE_GRAVITY_START < 0.2, "impossible gravity starts fast")
	_check(gs.IMPOSSIBLE_GRAVITY_FLOOR >= 0.016, "impossible gravity stays frame-safe")
	_check(gs.IMPOSSIBLE_GARBAGE_INTERVAL > 0.0, "impossible garbage rises on a timer")
	_check(gs.IMPOSSIBLE_GARBAGE_FIRST > 0.0, "first garbage row gives a short grace period")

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
	_check(manager.data["stats"]["best_score"].has("powerup") and manager.data["stats"]["best_level"].has("powerup")
		and manager.data["stats"]["best_lines"].has("powerup"), "default stats include power-up")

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
	_check(manager.data["stats"]["best_score"].get("powerup", -1) == 0
		and manager.data["stats"]["best_level"].get("powerup", -1) == 0
		and manager.data["stats"]["best_lines"].get("powerup", -1) == 0,
		"power-up buckets added on migration")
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

	# A save written by 1.2.6 (three modes) gains the power-up buckets intact.
	var v126: Dictionary = manager._default_data()
	v126["stats"]["best_score"] = {"classic": 120, "champions": 900, "impossible": 300}
	v126["stats"]["best_level"] = {"classic": 2, "champions": 5, "impossible": 1}
	v126["stats"]["best_lines"] = {"classic": 8, "champions": 40, "impossible": 10}
	manager.data = v126
	manager._migrate()
	_check(int(manager.data["stats"]["best_score"]["champions"]) == 900
		and int(manager.data["stats"]["best_score"].get("powerup", -1)) == 0,
		"1.2.6 bests survive and power-up starts at zero")
	_check(int(manager.data["settings"]["music_tracks"].size()) == 4,
		"power-up reuses a music place without a new track slot")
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


# ---------------------------------------------------------------- power-ups

func _test_powerups() -> void:
	print("\n[power-ups]")
	_check(Powerups.ORDER == ["slow", "double", "laser", "shield"],
		"power-up rotation order is slow, surge, laser, shield")
	_check(Powerups.pick(0) != Powerups.pick(1) and Powerups.pick(1) != Powerups.pick(2)
		and Powerups.pick(2) != Powerups.pick(3) and Powerups.pick(3) != Powerups.pick(0),
		"consecutive line clears never give the same power-up")
	_check(Powerups.pick(0) == Powerups.pick(4), "rotation wraps after four clears")
	_check(Powerups.pick(-1) == "shield", "negative clear index wraps safely")
	for id in Powerups.ORDER:
		_check(Powerups.NAMES.has(id) and Powerups.RULES.has(id) and Powerups.COLORS.has(id),
			"%s has a name, colour and rules text" % id)
		_check(not Powerups.describe(id, 1).is_empty(), "%s has a tier-1 description" % id)

	# Tier grows with total cleared lines and multi-line clears.
	_check(Powerups.tier_for(1, 1) == 1, "tier 1 at the start of a run")
	_check(Powerups.tier_for(10, 1) == 2, "ten total lines raises the tier")
	_check(Powerups.tier_for(30, 1) == 4, "thirty total lines raises the tier to 4")
	_check(Powerups.tier_for(10, 4) == 3, "a four-line clear adds a tier bonus")
	_check(Powerups.tier_for(100000, 1) == Powerups.MAX_TIER, "tier is capped")
	# Same power-up gets stronger with tier.
	_check(Powerups.slow_factor(2) < Powerups.slow_factor(1), "higher-tier slow is stronger")
	_check(Powerups.slow_factor(99) >= 0.28, "slow factor has a floor")
	_check(Powerups.slow_duration(2) > Powerups.slow_duration(1), "higher-tier slow lasts longer")
	_check(Powerups.score_multiplier(1) == 2 and Powerups.score_multiplier(3) == 4,
		"score surge multiplier grows with tier")
	_check(Powerups.score_duration(2) > Powerups.score_duration(1), "higher-tier surge lasts longer")
	_check(Powerups.laser_rows(1) == 1 and Powerups.laser_rows(3) == 2
		and Powerups.laser_rows(9) == 5 and Powerups.laser_rows(99) == 5,
		"laser sweeps more rows with tier, capped at 5")
	_check(Powerups.shield_charges(1) == 1 and Powerups.shield_charges(4) == 2
		and Powerups.shield_charges(7) == 3 and Powerups.shield_charges(99) == Powerups.MAX_SHIELDS,
		"shield stores more charges with tier, capped at 3")
	_check(Powerups.shield_rows(1) == 4 and Powerups.shield_rows(4) == 5
		and Powerups.shield_rows(99) == 10, "shield rescue clears more rows with tier, capped at 10")
	_check(Powerups.describe("laser", 3).contains("2 rows"), "laser description reflects tier")


# ----------------------------------------------------------- multiplayer rules

func _test_match_rules() -> void:
	print("\n[multiplayer rules]")
	_check(MatchRules.GOAL == 40, "multiplayer races to 40 lines")
	_check(MatchRules.MIN_PLAYERS == 2 and MatchRules.MAX_PLAYERS == 4, "2 to 4 players")
	_check(MatchRules.MODES == ["versus", "powerup"], "versus and power-up multiplayer modes")
	_check(MatchRules.clean_name("  Alice  ") == "Alice", "names are trimmed")
	_check(MatchRules.clean_name("") == "PLAYER", "empty names fall back")
	_check(MatchRules.clean_name("   ", "P2") == "P2", "custom fallback is used")
	_check(MatchRules.clean_name("a|b") == "a/b", "pipe cannot corrupt roster packets")
	_check(MatchRules.clean_name("x".repeat(50)).length() == MatchRules.MAX_NAME_LENGTH,
		"names are capped to the maximum length")
	_check(MatchRules.clean_name("line\nbreak") == "line break", "newlines are flattened")
	var r1 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 40, "score": 1000, "elapsed": 120.0, "won": true},
		{"id": 1, "name": "B", "lines": 30, "score": 2000, "elapsed": 90.0, "won": false},
	])
	_check(int(r1[0]["id"]) == 0 and int(r1[0]["rank"]) == 1, "the winner ranks first")
	_check(int(r1[1]["rank"]) == 2, "the loser ranks second")
	_check(not r1[0].has("_order"), "internal sort key is removed")
	var r2 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 20, "score": 500, "elapsed": 60.0},
		{"id": 1, "name": "B", "lines": 35, "score": 400, "elapsed": 80.0},
		{"id": 2, "name": "C", "lines": 35, "score": 900, "elapsed": 70.0},
	])
	_check(int(r2[0]["id"]) == 2 and int(r2[1]["id"]) == 1 and int(r2[2]["id"]) == 0,
		"more lines then higher score breaks ties")
	var r3 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 40, "score": 100, "elapsed": 100.0, "won": true},
		{"id": 1, "name": "B", "lines": 40, "score": 200, "elapsed": 80.0, "won": true},
	])
	_check(int(r3[0]["id"]) == 1, "between two winners the faster run ranks first")
	# No garbage concept exists anywhere in the shared rules: only the player
	# facing rules text mentions that line clears never send garbage.
	_check(not _strip_string_literals(_code_without_comments("res://scripts/core/match_rules.gd"))
		.to_lower().contains("garbage"), "match rules code has no garbage fields or functions")
	var rpc_garbage := false
	for line in _code_without_comments("res://scripts/game/game_screen.gd").to_lower().split("\n"):
		if line.contains("rpc") and line.contains("garbage"):
			rpc_garbage = true
	for line in _code_without_comments("res://scripts/autoload/net_play.gd").to_lower().split("\n"):
		if line.contains("rpc") and line.contains("garbage"):
			rpc_garbage = true
	_check(not rpc_garbage, "no network call ever mentions garbage")
	_check(MatchRules.mode_rules("versus").to_lower().contains("never send garbage"),
		"versus rules state line clears never send garbage")
	_check(MatchRules.mode_rules("powerup").contains("power-up"), "power-up rules describe power-ups")
	_check(MatchRules.mode_title("versus") == "VERSUS" and MatchRules.mode_title("powerup") == "POWER-UP",
		"mode titles are set")


# ------------------------------------------------------------ party manager

func _test_party_manager() -> void:
	print("\n[party manager]")
	var pm = load("res://scripts/autoload/party_manager.gd").new()
	pm.start_party("versus", 40, ["Alice", "Bob", "Cara"])
	_check(pm.active and pm.players.size() == 3, "three-player party starts active")
	_check(pm.mode == "versus" and pm.goal == 40, "party keeps its mode and goal")
	_check(pm.current_player() == "Alice", "first player starts")
	var s1: int = pm.seed_value
	pm.start_party("powerup", 40, ["Alice", "Bob"])
	_check(pm.mode == "powerup", "power-up party mode is accepted")
	pm.start_party("bogus", 0, ["A"])
	_check(pm.mode == "versus" and pm.goal == 40, "unknown mode/goal fall back safely")
	_check(pm.players.size() == 2, "a one-player party is padded to two players")
	pm.start_party("versus", 40, ["A", "B", "C", "D", "E", "F"])
	_check(pm.players.size() == 4, "a party is capped at four players")
	pm.start_party("versus", 40, ["", " ", "Cara"])
	_check(pm.players[0] == "PLAYER 1" and pm.players[1] == "PLAYER 2", "blank names get fallbacks")
	_check(pm.results.size() == 3 and pm.results[0] == null, "results start empty")
	pm.record_result({"lines": 40, "score": 1200, "elapsed": 60.0, "won": true})
	_check(pm.has_result(0) and not pm.has_result(1), "only the finished turn has a result")
	_check(str(pm.results[0]["name"]) == "PLAYER 1", "result is tagged with the player's name")
	pm.advance()
	_check(pm.current_player() == "PLAYER 2", "turn advances to the next player")
	pm.record_result({"lines": 17, "score": 300, "elapsed": 45.0, "won": false})
	_check(not pm.is_last_turn(), "second of three turns is not the last")
	pm.advance()
	_check(pm.is_last_turn() and pm.current_player() == "Cara", "third turn is the last")
	var pending: Array = pm.standings()
	_check(pending.size() == 3 and int(pending[0]["rank"]) == 1 and str(pending[0]["name"]) == "PLAYER 1",
		"standings rank a finished winner first before everyone has played")
	_check(bool(pending[2].get("pending", false)), "unplayed players are marked pending")
	pm.record_result({"lines": 40, "score": 900, "elapsed": 40.0, "won": true})
	var final_board: Array = pm.standings()
	_check(str(final_board[0]["name"]) == "Cara" and str(final_board[1]["name"]) == "PLAYER 1",
		"faster winner ranks above the slower winner")
	_check(str(final_board[2]["name"]) == "PLAYER 2", "lower line count ranks last")
	pm.reset_results()
	_check(pm.turn == 0 and pm.results.size() == 3 and pm.results[0] == null,
		"rematch resets results but keeps players")
	pm.clear()
	_check(not pm.active and pm.players.is_empty(), "clear ends the party")
	pm.free()
	_check(s1 != 0, "party seeds are non-zero")


## Source text with whole-line comments removed, so "no garbage" checks look at
## real code rather than doc comments explaining that garbage is absent.
func _code_without_comments(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var kept := ""
	for line in file.get_as_text().split("\n"):
		if line.strip_edges().begins_with("#"):
			continue
		kept += line + "\n"
	return kept


func _strip_string_literals(code: String) -> String:
	var out := ""
	var in_string := false
	for ch in code:
		if ch == "\"":
			in_string = not in_string
		elif not in_string:
			out += ch
	return out


# --------------------------------------------------------------- net play

func _test_net_play_contract() -> void:
	print("\n[LAN / net play]")
	# The site is always on the LAN: no internet, no external accounts.
	var net_script: GDScript = load("res://scripts/autoload/net_play.gd")
	var source := net_script.source_code
	_check(not _code_without_comments("res://scripts/autoload/net_play.gd").to_lower().contains("garbage"),
		"LAN code has no garbage/attack packets at all")
	_check(source.contains("ENetMultiplayerPeer") or source.contains("ENetMultiplayerPeer.new"),
		"LAN uses ENet")
	_check(source.contains("PacketPeerUDP"), "LAN discovery uses UDP broadcast")
	_check(net_script.get_script_constant_map()["PORT"] == 47800, "game port is 47800")
	_check(net_script.get_script_constant_map()["DISCOVERY_PORT"] == 47801, "discovery port is 47801")
	_check(net_script.get_script_constant_map()["DISCOVERY_MAGIC"] == "BBGLOBBY",
		"discovery packets carry the BBGLOBBY magic")
	_check(net_script.get_script_constant_map()["MIN_PLAYERS"] == 2
		and net_script.get_script_constant_map()["MAX_PLAYERS"] == 4, "LAN supports 2-4 players")
	# Discovery packet format round-trip (pure helpers).
	var packet: String = net_script.make_discovery_packet("Host", 2, false)
	_check(packet.begins_with("BBGLOBBY|1|"), "discovery packet starts with magic and version")
	var parts: Dictionary = net_script.parse_discovery_packet(packet)
	_check(typeof(parts) == TYPE_DICTIONARY and str(parts.get("name", "")) == "Host"
		and int(parts.get("count", 0)) == 2 and not bool(parts.get("in_match", true)),
		"discovery packet round-trips")
	_check(net_script.parse_discovery_packet("NOPE|1|x|1|47800|0").is_empty(),
		"wrong magic is ignored")
	_check(net_script.parse_discovery_packet("BBGLOBBY|99|x|1|47800|0").is_empty(),
		"wrong discovery version is ignored")
	_check(net_script.parse_discovery_packet("").is_empty(), "empty discovery packet is ignored")
	var clean: Dictionary = net_script.parse_discovery_packet(net_script.make_discovery_packet("a|b", 9, true))
	_check(str(clean.get("name", "")) == "a/b" and int(clean.get("count", 0)) == 4
		and bool(clean.get("in_match", false)), "discovery payload is sanitised and clamped")
