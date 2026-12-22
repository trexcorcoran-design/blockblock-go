extends Node

## Headless scene smoke test. Boots every screen and drives a real game loop so
## that UI construction, autoloads, input actions, saving and game over are
## exercised together — not just the pure logic classes.
##
## Run with:
##   godot --headless --path <project> res://tests/scene_smoke.tscn

var _passed := 0
var _failed := 0
var _errors: Array[String] = []


func _ready() -> void:
	print("=== blockblockgo — scene smoke test ===")
	await get_tree().process_frame
	await _test_autoloads()
	await _test_scenes_exist()
	await _test_menu_screens()
	await _test_champions_game()
	await _test_classic_game()
	await _test_impossible_game()
	await _test_soft_drop_and_lock()
	await _test_win_leaderboard()
	await _test_leaderboards_no_name_setter()
	await _test_audio_style()
	await _test_lite_music()
	await _test_touch_controls()
	await _test_settings_and_clear_leaderboard()
	await _test_updater()
	_finish()


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  ok    ", label)
	else:
		_failed += 1
		_errors.append(label)
		push_error("FAILED: " + label)
		print("  FAIL  ", label)


func _frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _physics_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().physics_frame


## Instantiates a game as a sibling of the test root. Using change_scene_to_file
## here would free the smoke-test scene itself, because it is the current scene.
func _spawn_game(mode: String) -> Node:
	GameScreen.start_mode = mode
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate()
	get_tree().root.add_child(game)
	await _frames(4)
	return game


# ------------------------------------------------------------------ startup

func _test_autoloads() -> void:
	print("\n[autoloads]")
	_check(SaveManager != null, "SaveManager autoload present")
	_check(Audio != null, "Audio autoload present")
	_check(SaveManager.data.has("settings"), "save data has settings")
	_check(SaveManager.data.has("stats"), "save data has stats")
	for action in SaveManager.ACTIONS:
		_check(InputMap.has_action(action), "input action '%s' registered" % action)


func _test_scenes_exist() -> void:
	print("\n[scenes]")
	for path in [
		"res://scenes/main_menu.tscn",
		"res://scenes/game.tscn",
		"res://scenes/leaderboards.tscn",
		"res://scenes/profile.tscn",
		"res://scenes/statistics.tscn",
		"res://scenes/settings.tscn",
		"res://scenes/credits.tscn",
		"res://scenes/milestones.tscn",
	]:
		_check(ResourceLoader.exists(path), "scene exists: " + path)


# ------------------------------------------------------------- menu screens

func _test_menu_screens() -> void:
	print("\n[menu screens]")
	SaveManager.set_setting("output_device", Audio.DEFAULT_OUTPUT_DEVICE)
	for path in [
		"res://scenes/leaderboards.tscn",
		"res://scenes/profile.tscn",
		"res://scenes/statistics.tscn",
		"res://scenes/settings.tscn",
		"res://scenes/credits.tscn",
		"res://scenes/milestones.tscn",
	]:
		var scene: PackedScene = load(path)
		_check(scene != null, "loads: " + path)
		if scene == null:
			continue
		var node := scene.instantiate()
		add_child(node)
		await _frames(3)
		_check(node.get("content") != null, "built content: " + path)
		var content = node.get("content")
		_check(content != null and content.get_child_count() > 0, "has children: " + path)
		_check(_count_buttons(node) > 0, "has interactive buttons: " + path)
		if path.ends_with("leaderboards.tscn"):
			node._select_tab("classic")
			await _frames(2)
			var list_box = node.get("_list_box")
			_check(list_box != null and list_box.get_child_count() > 0, "leaderboard tab switch rebuilds the list")
			node._select_tab("impossible")
			await _frames(2)
			var found_impossible_tab := false
			for b in node.get("_tab_bar").get_children():
				if b is Button and str(b.text) == "IMPOSSIBLE":
					found_impossible_tab = true
			_check(found_impossible_tab, "leaderboard has an Impossible tab")
			var has_online_tab := false
			for b in node.get("_tab_bar").get_children():
				if b is Button and str(b.text) == "ONLINE":
					has_online_tab = true
			_check(not has_online_tab, "leaderboard is local-only (no ONLINE tab)")
		if path.ends_with("settings.tscn"):
			var options: Dictionary = node.get("_music_options")
			var previews: Dictionary = node.get("_music_preview_buttons")
			_check(options.size() == 4 and previews.size() == 4, "settings has a music picker and preview button for every place")
			var all_three := true
			for context in ["menu", "champions", "classic", "impossible"]:
				var picker: Variant = options.get(context)
				if not picker is OptionButton or (picker as OptionButton).item_count != 3:
					all_three = false
			_check(all_three, "every place offers three music options")
			var has_music_heading := false
			for label in _all_labels(node):
				if label.text.begins_with("MUSIC"):
					has_music_heading = true
			_check(has_music_heading, "settings has a music section")
			SaveManager.set_setting("output_device", "Default")
			var device_pick: Variant = node.get("_output_device_option")
			_check(device_pick is OptionButton and (device_pick as OptionButton).item_count >= 1,
				"settings has an output device picker")
			if device_pick is OptionButton:
				var pick := device_pick as OptionButton
				_check(pick.get_item_metadata(0) == Audio.DEFAULT_OUTPUT_DEVICE
					and str(pick.get_item_text(0)) == "System default",
					"output device picker starts with System default")
				_check(str(SaveManager.setting("output_device", "")) == Audio.DEFAULT_OUTPUT_DEVICE
					and str(pick.get_item_metadata(pick.selected)) == Audio.DEFAULT_OUTPUT_DEVICE,
					"output device picker shows the saved choice")
				var all_devices_listed := true
				for device in Audio.output_devices():
					var found_device := false
					for i in range(pick.item_count):
						if str(pick.get_item_metadata(i)) == device:
							found_device = true
					if not found_device:
						all_devices_listed = false
				_check(all_devices_listed, "output device picker lists every device the driver offers")
			SaveManager.set_setting("music_tracks", {"menu": 0, "champions": 0, "classic": 0, "impossible": 0})
			var classic_pick: OptionButton = options.get("classic")
			if classic_pick != null:
				classic_pick.select(2)
				classic_pick.item_selected.emit(2)
				await _frames(1)
				_check(Audio.selected_index("classic") == 2, "settings dropdown saves the chosen track")
				_check(Audio.is_previewing("classic")
					and Audio.music_player.stream == Audio._music_streams["classic"][2],
					"choosing a track in settings previews it straight away")
				var classic_preview: Button = previews.get("classic")
				_check(classic_preview != null and classic_preview.text == "■", "the active preview button turns into a stop button")
				if classic_preview != null:
					classic_preview.pressed.emit()
					await _frames(1)
				_check(not Audio.is_previewing()
					and Audio.music_player.stream == Audio._music_streams["menu"][0],
					"the preview button stops the preview and restores the menu track")
				if classic_preview != null:
					classic_preview.pressed.emit()
					await _frames(1)
					_check(Audio.is_previewing("classic")
						and Audio.music_player.stream == Audio._music_streams["classic"][2],
						"the preview button replays that place's chosen track")
			SaveManager.set_setting("music_tracks", {"menu": 0, "champions": 0, "classic": 0, "impossible": 0})
		if path.ends_with("profile.tscn"):
			var found_id := false
			for label in _all_labels(node):
				if label.text.contains(SaveManager.player_id()):
					found_id = true
			_check(found_id, "profile shows the permanent player id")
			_check(SaveManager.player_id().length() >= 16, "player id is generated and stable")
		node.queue_free()
		await _frames(2)

	# Main menu: verify the mode entry points exist and are wired.
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var menu := menu_scene.instantiate()
	add_child(menu)
	await _frames(3)
	_check(_count_buttons(menu) >= 8, "main menu has every entry point")
	var found_logo := false
	for label in _all_labels(menu):
		if label.text == "BLOCK" or label.text == "GO":
			found_logo = true
	_check(found_logo, "main menu shows the blockblockgo wordmark")
	var found_impossible := false
	for b in menu.find_children("*", "Button", true, false):
		if b is Button and str(b.text) == "IMPOSSIBLE EDITION":
			found_impossible = true
	_check(found_impossible, "main menu has an Impossible Edition entry")
	menu.queue_free()
	await _frames(2)


func _count_buttons(node: Node) -> int:
	var count := 0
	if node is Button:
		count += 1
	for child in node.get_children():
		count += _count_buttons(child)
	return count


func _all_labels(node: Node) -> Array[Label]:
	var out: Array[Label] = []
	if node is Label:
		out.append(node)
	for child in node.get_children():
		out.append_array(_all_labels(child))
	return out


# ------------------------------------------------------------------- games

func _test_champions_game() -> void:
	print("\n[champions edition]")
	var fresh: int = int(SaveManager.stats().get("games", 0))
	var game = await _spawn_game("champions")

	_check(game is GameScreen, "game scene is a GameScreen")
	if not game is GameScreen:
		return
	_check(game.mode == "champions", "champions mode selected")
	_check(game.board != null, "board created")
	_check(game.board.width == 10 and game.board.height == 20, "board is 10x20")
	_check(game.piece_type != "", "first piece spawned")
	_check(game.next_queue.size() >= 4, "next queue is filled")
	_check(game._next_views.size() == 4, "four next previews")
	_check(game._hold_view != null, "hold preview present")
	_check(game.level == 1, "champions starts at level 1")
	_check(game.view != null, "playfield view present")
	var holder_min: Vector2 = game._play_holder.custom_minimum_size
	_check(holder_min.x > 600 and holder_min.y > 300, "desktop play layout is measured and centred")

	# Pause / resume overlay.
	game._toggle_pause()
	await _frames(2)
	_check(game.state == "paused", "pause works")
	_check(game._overlay.visible, "pause overlay visible")
	game._toggle_pause()
	await _frames(2)
	_check(game.state == "playing", "resume works")
	_check(not game._overlay.visible, "pause overlay cleared")

	# Movement and rotation respond.
	var start_x: int = game.piece_pos.x
	_check(game._try_move(-1), "piece can move left")
	_check(game.piece_pos.x == start_x - 1, "left move updated position")
	game._try_rotate(1)
	_check(game.piece_rot == 1, "rotation changes state")
	game._try_rotate(-1)
	_check(game.piece_rot == 0, "counter-rotation restores state")

	# SRS wall kicks: an obstruction that a right-shift resolves.
	game.board.reset()
	game.piece_type = "I"
	game.piece_rot = 0
	game.piece_pos = Vector2i(0, 10)
	game.board.cells[12][2] = 0
	game._try_rotate(1)
	_check(game.piece_rot == 1, "SRS rotation succeeds around an obstruction")
	_check(game.piece_pos.x == -2, "SRS kicks the I-piece clear of the obstruction")

	# Hold once per piece.
	var held_before: String = game.hold_type
	game._hold_piece()
	_check(game.hold_type != held_before, "hold stores a piece")
	_check(game.hold_used, "hold is locked until the next piece")

	# Drive a real game: hard-drop pieces until the game ends.
	var drops := 0
	while game.state == "playing" and drops < 40:
		game._hard_drop()
		drops += 1
		await _physics_frames(10)

	_check(game.pieces > 0, "pieces were locked")
	_check(drops >= 10, "multiple pieces dropped without errors")
	_check(game.score >= 0, "score is a valid number")
	_check(game.pieces == drops or game.state == "over", "each drop locked a piece")

	if game.state != "over":
		game._game_over()
		await _frames(4)

	_check(game.state == "over", "game over state reached")
	_check(game._overlay.visible, "game over overlay visible")
	_check(game._win_name_field != null and game._win_name_section != null,
		"game over overlay offers a leaderboard name choice")
	_check(SaveManager.stats()["games"] == fresh, "run waits for a name before it is stored")
	game._record_finish("   ")
	await _frames(1)
	_check(not game._win_recorded, "blank name does not record a finished run")
	game._record_finish("Champ Tester")
	await _frames(1)
	_check(game._win_recorded, "finished run is recorded once a name is chosen")
	_check(SaveManager.stats()["games"] == fresh + 1, "finished game recorded in stats")
	var lb := SaveManager.leaderboard_for("champions")
	_check(lb.size() > 0, "run appears on the champions leaderboard")
	var found_champ := false
	for e in lb:
		if str(e.get("name", "")) == "Champ Tester":
			found_champ = true
	_check(found_champ, "game over run is stored under the chosen name")
	_check(SaveManager.data.has("milestones"), "milestone storage present")

	game.queue_free()
	await _frames(2)


func _test_classic_game() -> void:
	print("\n[classic edition]")
	var game = await _spawn_game("classic")

	_check(game is GameScreen, "classic game scene loaded")
	if not game is GameScreen:
		return
	_check(game.mode == "classic", "classic mode selected")
	_check(game.level == 0, "classic starts at level 0")
	_check(game.classic_view != null, "classic view present")
	_check(game._nes_next_id >= 0, "single next piece chosen")
	_check(game._hold_view == null, "no hold display")
	_check(game.piece_type != "", "piece spawned")
	_check(game.view == null, "no modern playfield view")

	# Classic Edition has no hard drop and no hold.
	var score_before: int = game.score
	game._hard_drop()
	_check(game.score == score_before, "hard drop disabled in classic")
	_check(game.piece_type != "", "piece unchanged after hard drop attempt")
	var hold_before: String = game.hold_type
	game._hold_piece()
	_check(game.hold_type == hold_before, "hold disabled in classic")

	# Rotation without kicks: a block in the rotated footprint must block the
	# spin and leave the piece exactly where it was. SRS would kick here.
	game.board.reset()
	game.piece_type = "I"
	game.piece_rot = 18  # NES I horizontal spawn orientation
	game.piece_pos = Vector2i(8, 10)
	game.board.cells[8][8] = 0
	game._try_rotate(1)
	_check(game.piece_rot == 18, "I-piece cannot kick off the obstruction")
	_check(game.piece_pos == Vector2i(8, 10), "blocked rotation leaves position untouched")

	# Gravity moves the piece within a second at level 0 (48 frames per row).
	game.board.reset()
	game.piece_type = "O"
	game.piece_rot = 10  # NES O spawn orientation
	game.piece_pos = Vector2i(5, 0)
	game._nes_entry_hold = 0
	game._nes_fall_timer = 0
	var y_before: int = game.piece_pos.y
	await _physics_frames(90)
	_check(game.piece_pos.y > y_before or game.pieces > 0, "gravity advances the piece")

	# Ruleset panel opens and closes.
	game._show_ruleset()
	await _frames(2)
	_check(game._overlay.visible, "ruleset panel opens")
	game._close_ruleset()
	await _frames(2)
	_check(not game._overlay.visible, "ruleset panel closes")
	_check(game.state == "playing", "game resumes after ruleset")

	game.queue_free()
	await _frames(2)


# ------------------------------------------------------ impossible mode

func _test_impossible_game() -> void:
	print("\n[impossible mode]")
	var game = await _spawn_game("impossible")

	_check(game is GameScreen, "impossible game scene loaded")
	if not game is GameScreen:
		return
	_check(game.mode == "impossible", "impossible mode selected")
	_check(game._modern(), "impossible uses modern rules")
	_check(game.level == 1, "impossible starts at level 1")
	_check(game._hold_view != null, "hold available in impossible")
	_check(game.next_queue.size() >= 4, "next queue filled in impossible")
	var imp_holder_min: Vector2 = game._play_holder.custom_minimum_size
	_check(imp_holder_min.x > 600 and imp_holder_min.y > 300, "impossible desktop layout is measured and centred")
	_check(game._lock_delay() == GameScreen.IMPOSSIBLE_LOCK_DELAY, "impossible lock delay is short")
	_check(game._max_lock_resets() == GameScreen.IMPOSSIBLE_MAX_LOCK_RESETS, "impossible limits lock resets")
	_check(game._gravity_interval() <= GameScreen.IMPOSSIBLE_GRAVITY_START + 0.001,
		"impossible gravity starts steep")
	_check(Branding.win_lines("impossible") == 50, "impossible win goal is 50 lines")
	_check(Branding.WIN_LINES.has("classic") and Branding.WIN_LINES.has("champions")
		and Branding.WIN_LINES.has("impossible"), "every mode has a win goal")

	# In Impossible mode pressing Down (or S) slams the piece straight down
	# instead of soft-dropping it one row at a time.
	Input.action_release("soft_drop")
	Input.action_release("hard_drop")
	game.board.reset()
	game._spawn_piece("O")
	game.piece_pos = Vector2i(4, 0)
	var pieces_before_down: int = game.pieces
	var score_before_down: int = game.score
	Input.action_press("soft_drop")
	await _physics_frames(1)
	Input.action_release("soft_drop")
	await _physics_frames(1)
	_check(game.pieces == pieces_before_down + 1, "pressing down in impossible hard-drops and locks the piece")
	_check(game.board.cells[19][4] != -1 and game.board.cells[19][5] != -1,
		"down-drop lands the piece on the floor")
	_check(game.score >= score_before_down + 36, "down-drop awards hard-drop points")
	_check(game.state == "playing" and game.piece_type != "", "a new piece spawns after the snap")

	# Space still hard-drops as well.
	game.board.reset()
	game._spawn_piece("T")
	game.piece_pos = Vector2i(4, 0)
	var pieces_before_space: int = game.pieces
	Input.action_press("hard_drop")
	await _physics_frames(1)
	Input.action_release("hard_drop")
	await _physics_frames(1)
	_check(game.pieces == pieces_before_space + 1, "Space hard-drops in impossible too")
	_check(game.board.cells[19][4] != -1 or game.board.cells[19][5] != -1,
		"hard-dropped piece is resting on the floor")

	# Garbage rises from the bottom with holes and pushes the stack up.
	game.board.reset()
	game.piece_type = "I"
	game.piece_rot = 0
	game.piece_pos = Vector2i(3, 0)
	game.board.cells[19][0] = 3
	game.board.cells[18][4] = 5
	game._garbage_interval = GameScreen.IMPOSSIBLE_GARBAGE_INTERVAL
	game._garbage_timer = 0.001
	game._tick_garbage(0.01)
	await _frames(1)
	_check(game.board.cells[18][0] == 3, "garbage rise pushes the stack up one row")
	_check(game.board.cells[17][4] == 5, "second stack row shifts up too")
	var filled := 0
	for x in range(game.board.width):
		if game.board.cells[19][x] != -1:
			filled += 1
	_check(filled >= 8 and filled <= 9, "garbage row is mostly filled with holes")
	_check(game._garbage_timer > 0.0 and game._garbage_timer < GameScreen.IMPOSSIBLE_GARBAGE_INTERVAL,
		"garbage timer resets for the next rise")
	_check(game.state == "playing", "garbage rise keeps the run alive")

	# A clock that runs out raises a row.
	game.board.reset()
	game.piece_type = "I"
	game.piece_rot = 0
	game.piece_pos = Vector2i(3, 0)
	game._garbage_timer = 0.001
	var wait_frames := 0
	while wait_frames < 6 and game.board.cells[19][0] == -1 and game.board.cells[19][1] == -1:
		await _physics_frames(1)
		wait_frames += 1
	var bottom_filled := 0
	for x in range(game.board.width):
		if game.board.cells[19][x] != -1:
			bottom_filled += 1
	_check(bottom_filled >= 8, "garbage timer raises a row during play")
	_check(game._garbage_timer > 0.0, "garbage timer does not stay expired")

	game.queue_free()
	await _frames(2)


# ------------------------------------------- soft drop / lock resets

func _test_soft_drop_and_lock() -> void:
	print("\n[soft drop and lock delay]")
	var game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "champions game for soft drop test")
		return

	# Regression: switching from slow gravity to soft drop must not drain the
	# accumulated gravity time and teleport the piece down many rows at once.
	game.board.reset()
	game._spawn_piece("O")
	game.piece_pos = Vector2i(4, 0)
	game._gravity_timer = 0.99
	game._soft_held = false
	Input.action_release("soft_drop")
	Input.action_press("soft_drop")
	await _physics_frames(1)
	var after_one: int = game.piece_pos.y
	_check(after_one - 0 <= 1, "soft drop does not teleport on the first frame (moved %d rows)" % (after_one - 0))
	await _physics_frames(2)
	var after_more: int = game.piece_pos.y
	_check(after_more - after_one <= 2, "soft drop advances at most one row per step")
	_check(after_more > after_one, "soft drop keeps descending after the switch")
	Input.action_release("soft_drop")
	await _physics_frames(1)

	# Regression: moves and rotations while airborne must not spend lock resets.
	game.board.reset()
	game._spawn_piece("T")
	game.piece_pos = Vector2i(4, 0)
	game._lock_resets = 0
	game._lock_timer = 0.0
	for _i in range(8):
		game._try_move(-1 if _i % 2 == 0 else 1)
	_check(game._lock_resets == 0, "airborne moves do not consume lock resets")
	_check(game._lock_timer == 0.0, "airborne moves leave the lock timer alone")

	# Grounded moves and rotations reset the lock timer, up to the cap.
	game.board.reset()
	game._spawn_piece("O")
	game.piece_pos = Vector2i(4, 18)
	game._lock_timer = 0.4
	game._lock_resets = 0
	_check(game._is_grounded(), "O resting on the floor is grounded")
	_check(game._try_move(1), "grounded O can slide right")
	_check(game._lock_resets == 1, "grounded move spends one reset")
	_check(game._lock_timer == 0.0, "grounded move resets the lock timer")
	game._lock_timer = 0.4
	for _i in range(GameScreen.MAX_LOCK_RESETS + 4):
		game.piece_pos = Vector2i(4, 18)
		game._try_move(1 if _i % 2 == 0 else -1)
	_check(game._lock_resets == GameScreen.MAX_LOCK_RESETS, "lock resets stop at the cap")
	game._lock_timer = 0.4
	game.piece_pos = Vector2i(4, 18)
	game._try_move(1)
	_check(game._lock_timer == 0.4, "exhausted resets no longer refresh the lock timer")
	game._lock_timer = 0.0

	# Descending to a new row restores the lock window and resets.
	game.board.reset()
	game._spawn_piece("T")
	game.piece_pos = Vector2i(4, 12)
	game._lock_resets = 3
	game._lock_timer = 0.45
	_check(game._step_down(), "piece descends in open space")
	_check(game._lock_resets == 0, "reaching a new row resets lock resets")
	_check(game._lock_timer == 0.0, "reaching a new row resets the lock timer")

	game.queue_free()
	await _frames(2)


# ------------------------------------------------ win and local leaderboard

func _test_win_leaderboard() -> void:
	print("\n[win and local leaderboard]")
	var game = await _spawn_game("impossible")
	if not game is GameScreen:
		_check(false, "impossible game for win test")
		return
	game.board.reset()
	game._spawn_piece("I")
	game.piece_pos = Vector2i(3, 0)
	game.score = 4321
	game.lines = Branding.win_lines("impossible")
	game._win_game()
	await _frames(2)
	_check(game.state == "won", "meeting the line goal wins the run")
	_check(game._overlay.visible, "victory overlay is visible")
	_check(game._win_name_field != null, "victory overlay offers a name field")
	var known_buttons := 0
	for b in game._win_name_section.find_children("*", "Button", true, false):
		known_buttons += 1
	_check(known_buttons >= 1, "victory overlay offers existing known names")
	var found_goal := false
	for label in _all_labels(game._overlay):
		if label.text.contains("line goal reached"):
			found_goal = true
	_check(found_goal, "victory overlay announces the goal reached")

	var before := SaveManager.leaderboard_for("impossible").size()
	game._record_win("   ")
	await _frames(1)
	_check(SaveManager.leaderboard_for("impossible").size() == before, "blank name does not record the win")
	_check(not game._win_recorded, "win stays unrecorded until a name is chosen")

	game._record_win("Board Ace")
	await _frames(1)
	_check(game._win_recorded, "winning run is recorded under the chosen new name")
	var entries := SaveManager.leaderboard_for("impossible")
	_check(entries.size() == before + 1, "one entry appended for the win")
	var top: Dictionary = entries[0]
	var found_ace := false
	for e in entries:
		if str(e.get("name", "")) == "Board Ace":
			found_ace = true
			top = e
	_check(found_ace, "chosen name is attached to the leaderboard entry")
	_check(bool(top.get("won", false)), "winning entry is flagged as a win")
	_check(SaveManager.known_names().has("Board Ace"), "new name is remembered for future wins")
	_check(SaveManager.win_count() >= 1, "win count includes the victory")

	game._record_win("Second Name")
	_check(SaveManager.leaderboard_for("impossible").size() == before + 1, "a win is only recorded once")

	var sid := str(top.get("sync_id", ""))
	_check(SaveManager.rename_entry(sid, "Renamed Ace"), "stored run name can be renamed")
	_check(str(top.get("name", "")) == "Renamed Ace", "rename updates the entry")
	_check(SaveManager.known_names().has("Renamed Ace"), "renamed name is remembered")
	game.queue_free()
	await _frames(2)

	# The leaderboard screen lists the new win under the Impossible tab.
	var screen = load("res://scenes/leaderboards.tscn").instantiate()
	add_child(screen)
	await _frames(2)
	screen._select_tab("impossible")
	await _frames(2)
	var listed := false
	for label in _all_labels(screen.get("_list_box")):
		if label.text == "Renamed Ace":
			listed = true
	_check(listed, "leaderboard screen lists the win by its chosen name")
	screen.queue_free()
	await _frames(2)

	# Finishing any run (not only a win) offers a name; the roster of saved
	# names is capped at 8 and a new name at the cap replaces the oldest.
	var game2 = await _spawn_game("champions")
	if not game2 is GameScreen:
		_check(false, "champions game for finish-name test")
		return
	for i in range(SaveManager.MAX_NAMES + 3):
		SaveManager.remember_name("Roster %d" % (i + 1))
	# 11 names were added, so the roster now holds Roster 11 down to Roster 4.
	game2.score = 512
	game2.lines = 5
	game2.level = 1
	game2._game_over()
	await _frames(2)
	_check(game2.state == "over" and game2._win_name_field != null,
		"game over overlay asks which name goes on the leaderboard")
	var quick_buttons: Array = []
	for b in game2._win_name_section.find_children("*", "Button", true, false):
		if str(b.text).begins_with("Roster "):
			quick_buttons.append(b)
	_check(quick_buttons.size() == SaveManager.MAX_NAMES, "finish overlay offers at most 8 saved names")
	_check(SaveManager.known_names().size() == SaveManager.MAX_NAMES, "saved name roster stays capped at 8")
	var before_finish := SaveManager.leaderboard_for("champions").size()
	# Picking a saved name records the run under it in one click.
	var picked_button: Button = null
	for b in quick_buttons:
		if str(b.text) == "Roster 9":
			picked_button = b
	_check(picked_button != null, "finish overlay lists a saved name to pick")
	if picked_button != null:
		picked_button.pressed.emit()
	await _frames(1)
	_check(game2._win_recorded, "picking a saved name records the run")
	var lb_pick := SaveManager.leaderboard_for("champions")
	_check(lb_pick.size() == before_finish + 1, "picked-name run appended to the champions board")
	var found_pick := false
	for e in lb_pick:
		if str(e.get("name", "")) == "Roster 9":
			found_pick = true
	_check(found_pick, "finished run is stored under the picked saved name")
	_check(not game2._win_name_section.visible and game2._win_status != null
		and game2._win_status.text.contains("Roster 9"),
		"status line confirms the picked name")
	game2.queue_free()
	await _frames(2)

	# Typing a new name when 8 names are already saved replaces the oldest.
	var game3 = await _spawn_game("champions")
	if not game3 is GameScreen:
		_check(false, "champions game for new-name test")
		return
	game3.score = 640
	game3.lines = 6
	game3.level = 1
	game3._game_over()
	await _frames(2)
	var oldest: String = SaveManager.known_names()[SaveManager.MAX_NAMES - 1]
	var before_new := SaveManager.leaderboard_for("champions").size()
	game3._record_finish("Ninth Name")
	await _frames(1)
	_check(game3._win_recorded, "game over run is recorded under a new name")
	var lb2 := SaveManager.leaderboard_for("champions")
	_check(lb2.size() == before_new + 1, "new-name run appended to the champions board")
	var found_ninth := false
	for e in lb2:
		if str(e.get("name", "")) == "Ninth Name":
			found_ninth = true
	_check(found_ninth, "new name is attached to the finished run")
	_check(SaveManager.known_names().has("Ninth Name") and not SaveManager.known_names().has(oldest),
		"new name replaces the oldest when 8 names are saved")
	_check(game3._win_status != null and game3._win_status.text.contains(oldest),
		"status line explains which name was replaced")
	game3.queue_free()
	await _frames(2)


# ------------------------------------------- leaderboards: no name setter

func _test_leaderboards_no_name_setter() -> void:
	print("\n[leaderboards: no name setter]")
	SaveManager.remember_name("Board Ace")
	var before_name := SaveManager.player_name()
	var before_names := SaveManager.known_names().duplicate()
	var screen = load("res://scenes/leaderboards.tscn").instantiate()
	add_child(screen)
	await _frames(3)

	# The old single-name box and its SAVE button are gone for good.
	var visible_edits := 0
	for field in screen.find_children("*", "LineEdit", true, false):
		if field is LineEdit and (field as LineEdit).is_visible_in_tree():
			visible_edits += 1
	_check(visible_edits == 0, "leaderboards has no visible text field")
	var has_player_name_label := false
	var save_buttons := 0
	for label in _all_labels(screen):
		if label.text.to_upper().begins_with("PLAYER NAME"):
			has_player_name_label = true
	for b in screen.find_children("*", "Button", true, false):
		if b is Button and str(b.text).to_upper() == "SAVE":
			save_buttons += 1
	_check(not has_player_name_label, "leaderboards shows no PLAYER NAME label")
	_check(save_buttons == 0, "leaderboards has no SAVE name button")

	# Saved names are shown read-only: labels in the side panel, never buttons
	# that set the current name.
	var side_box = screen.get("_side_box")
	var saved_names_as_labels := false
	for label in _all_labels(side_box):
		if label.text == "Board Ace":
			saved_names_as_labels = true
	_check(saved_names_as_labels, "leaderboards lists saved names read-only")
	var clickable_name_buttons := 0
	var side_buttons := 0
	for b in side_box.find_children("*", "Button", true, false):
		if b is Button:
			side_buttons += 1
			if before_names.has(str(b.text)):
				clickable_name_buttons += 1
	_check(side_buttons == 1 and clickable_name_buttons == 0,
		"saved names on leaderboards are not clickable buttons (only MILESTONES remains)")
	_check(SaveManager.player_name() == before_name
		and SaveManager.known_names() == before_names,
		"opening leaderboards does not change the current or saved names")

	# The profile screen no longer presents a single editable display name
	# either; it shows the permanent id and the saved names read-only.
	screen.queue_free()
	await _frames(2)
	var profile = load("res://scenes/profile.tscn").instantiate()
	add_child(profile)
	await _frames(3)
	var profile_edits := 0
	for field in profile.find_children("*", "LineEdit", true, false):
		if field is LineEdit and (field as LineEdit).is_visible_in_tree():
			profile_edits += 1
	var profile_has_display_name := false
	for label in _all_labels(profile):
		if label.text.to_lower().begins_with("display name"):
			profile_has_display_name = true
	_check(profile_edits == 0 and not profile_has_display_name,
		"profile has no editable single display name")
	profile.queue_free()
	await _frames(2)


# ------------------------------------------------------------- audio style

func _test_audio_style() -> void:
	print("\n[music per place]")
	_check(Audio.music_player != null, "music player present")
	var distinct: Dictionary = {}
	var ranges := {"menu": [30.0, 50.0], "champions": [25.0, 31.0], "classic": [22.0, 29.0], "impossible": [19.0, 24.0]}
	for context in ["menu", "champions", "classic", "impossible"]:
		var list: Array = Audio._music_streams.get(context, [])
		_check(list.size() == 3, "%s has three music options" % context)
		var lengths: Array = []
		for i in range(list.size()):
			var stream: AudioStream = list[i]
			_check(stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop,
				"%s track %d is a looping OGG" % [context, i + 1])
			distinct[stream] = true
			lengths.append(stream.get_length())
		if lengths.size() == 3:
			var band: Array = ranges[context]
			var in_band := true
			for length in lengths:
				if float(length) <= float(band[0]) or float(length) >= float(band[1]):
					in_band = false
			_check(in_band, "%s tracks all sit in that place's tempo range" % context)
			_check(lengths[0] != lengths[1] and lengths[1] != lengths[2] and lengths[0] != lengths[2],
				"%s options are three different tracks" % context)
			_check(lengths[0] > 20.0 and lengths[1] > 20.0 and lengths[2] > 20.0,
				"%s tracks are full-length loops" % context)
	_check(distinct.size() == 12, "all twelve music options are distinct tracks")
	_check(Audio.track_count("classic") == 3 and Audio.track_display("classic", 0).contains("8-bit"),
		"classic options are labelled as 8-bit")
	_check(Audio.track_display("impossible", 2).contains("darksynth"),
		"impossible options are labelled as darksynth")

	# Every place starts on its first (default) track.
	var zeros := {"menu": 0, "champions": 0, "classic": 0, "impossible": 0}
	SaveManager.set_setting("music_tracks", zeros)
	_check(Audio.selected_index("menu") == 0 and Audio.selected_index("champions") == 0
		and Audio.selected_index("classic") == 0 and Audio.selected_index("impossible") == 0,
		"every place defaults to its first track")
	Audio.set_music_context("menu")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["menu"][0], "home plays the laid-back lounge theme")
	Audio.set_music_context("champions")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["champions"][0], "champions plays the pumped-up menu remix")
	Audio.set_music_context("classic")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["classic"][0], "classic plays the 8-bit theme")
	Audio.set_music_context("impossible")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["impossible"][0], "impossible plays the intense theme")

	# Each place keeps its own choice independently of the others.
	SaveManager.set_setting("music_tracks", {"menu": 2, "champions": 1, "classic": 2, "impossible": 1})
	_check(Audio.selected_index("menu") == 2 and Audio.selected_index("champions") == 1
		and Audio.selected_index("classic") == 2 and Audio.selected_index("impossible") == 1,
		"per-place track choices are stored")
	Audio.set_music_context("menu")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["menu"][2], "home follows its own chosen track")
	Audio.set_music_context("champions")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["champions"][1], "champions follows its own chosen track")
	Audio.set_music_context("classic")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["classic"][2], "classic follows its own chosen track")
	Audio.set_music_context("impossible")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["impossible"][1], "impossible follows its own chosen track")

	# Previews play a chosen track right away, then hand back to the screen.
	Audio.set_music_context("menu")
	await _frames(1)
	Audio.preview_track("impossible")
	await _frames(1)
	_check(Audio.is_previewing("impossible") and Audio.is_previewing(), "previewing a place starts a preview")
	_check(Audio.music_player.stream == Audio._music_streams["impossible"][1],
		"preview plays that place's selected track")
	_check(Audio.music_player.playing, "the preview is audible")
	Audio._process(Audio.PREVIEW_SECONDS + 0.1)
	await _frames(1)
	_check(not Audio.is_previewing(), "a preview ends on its own")
	_check(Audio.music_player.stream == Audio._music_streams["menu"][2],
		"music returns to the current place after a preview")

	# Picking an option saves it and plays it as a preview; the button can stop it.
	Audio.select_track("classic", 1)
	await _frames(1)
	_check(Audio.selected_index("classic") == 1 and Audio.is_previewing("classic"),
		"selecting a track saves it and previews it")
	_check(Audio.music_player.stream == Audio._music_streams["classic"][1],
		"selecting a track plays the new choice straight away")
	Audio.stop_preview()
	await _frames(1)
	_check(not Audio.is_previewing() and Audio.music_player.stream == Audio._music_streams["menu"][2],
		"stopping a preview restores the current place's music")

	# Entering a game cancels any preview that was still running.
	Audio.preview_track("menu", 1)
	await _frames(1)
	_check(Audio.is_previewing("menu"), "a menu preview can be started")
	Audio.set_music_context("champions")
	await _frames(1)
	_check(not Audio.is_previewing() and Audio.music_player.stream == Audio._music_streams["champions"][1],
		"changing place cancels a preview and plays that place's track")

	# Output device routing: System default by default, real switches when the
	# driver has more than one endpoint, and a safe fallback for stale names.
	SaveManager.set_setting("output_device", "Default")
	await _frames(1)
	_check(Audio.active_output_device() == "Default" and AudioServer.get_output_device() == "Default",
		"audio output follows the system default by default")
	var offered := Audio.output_devices()
	_check(offered.size() >= 1 and offered[0] == "Default", "output device list starts with System default")
	var no_dupes := true
	for i in range(offered.size()):
		for j in range(i + 1, offered.size()):
			if offered[i] == offered[j]:
				no_dupes = false
	_check(no_dupes, "output device list has no duplicates")
	if AudioServer.get_driver_name() != "Dummy" and AudioServer.get_output_device_list().size() > 1:
		var other := str(AudioServer.get_output_device_list()[1])
		SaveManager.set_setting("output_device", other)
		await _frames(2)
		_check(Audio.active_output_device() == other and AudioServer.get_output_device() == other,
			"choosing another output device routes audio to it")
		_check(Audio.music_player.playing, "music keeps playing after switching output device")
		SaveManager.set_setting("output_device", "Default")
		await _frames(2)
		_check(AudioServer.get_output_device() == "Default", "switching back to System default works")
	else:
		print("  note  headless dummy driver offers one output device; live device switch is covered by the desktop audio probe")
	SaveManager.set_setting("output_device", "Imaginary DAC 9000")
	await _frames(1)
	_check(Audio.active_output_device() == "Default" and AudioServer.get_output_device() == "Default",
		"an unplugged or unknown output device falls back to the system default")
	_check(Audio.output_devices().has("Imaginary DAC 9000"),
		"a saved-but-missing device stays visible in the list")
	SaveManager.set_setting("output_device", "Default")
	await _frames(1)
	_check(Audio.active_output_device() == "Default" and AudioServer.get_output_device() == "Default",
		"output device returns to the system default after the tests")

	SaveManager.set_setting("music_tracks", zeros)
	Audio.set_music_context("menu")
	await _frames(1)
	_check(Audio.music_player.stream == Audio._music_streams["menu"][0], "defaults return after the music tests")
	_check(Audio._streams.has("win"), "win jingle exists")
	_check(Audio._streams.has("garbage"), "garbage warning sound exists")


# ------------------------------------------------------- browser lite music

func _test_lite_music() -> void:
	print("\n[browser lite music]")
	var want_menu: AudioStream = Audio._music_streams["menu"][2]
	var want_champions: AudioStream = Audio._music_streams["champions"][1]
	var want_classic: AudioStream = Audio._music_streams["classic"][2]
	var want_impossible: AudioStream = Audio._music_streams["impossible"][1]
	var zeros := {"menu": 0, "champions": 0, "classic": 0, "impossible": 0}
	SaveManager.set_setting("music_tracks", zeros)
	Audio.set_music_context("menu")
	Audio.set_lite_mode(true)
	await _frames(1)
	_check(Audio.is_lite(), "lite mode reports active")

	# Only the four fixed tracks are loaded in the browser build.
	var lite_count := 0
	for context in SaveManager.MUSIC_CONTEXTS:
		lite_count += Audio._music_streams.get(context, []).size()
	_check(lite_count == 4, "lite mode loads only four tracks in total")
	_check(Audio._music_streams["menu"][0] == want_menu
		and Audio._music_streams["champions"][0] == want_champions
		and Audio._music_streams["classic"][0] == want_classic
		and Audio._music_streams["impossible"][0] == want_impossible,
		"lite mode keeps the four selected image tracks")
	_check(Audio.selected_index("menu") == 2 and Audio.selected_index("champions") == 1
		and Audio.selected_index("classic") == 2 and Audio.selected_index("impossible") == 1,
		"lite mode uses the fixed track per place even when the save says otherwise")
	_check(Audio.track_choices() == Audio.LITE_TRACKS, "lite track choices report the fixed map")

	Audio.set_music_context("champions")
	await _frames(1)
	_check(Audio.music_player.stream == want_champions, "lite champions plays Turbo Stack")
	Audio.set_music_context("classic")
	await _frames(1)
	_check(Audio.music_player.stream == want_classic, "lite classic plays Bit Runner")
	Audio.set_music_context("impossible")
	await _frames(1)
	_check(Audio.music_player.stream == want_impossible, "lite impossible plays Meltdown")
	Audio.set_music_context("menu")
	await _frames(1)
	_check(Audio.music_player.stream == want_menu, "lite home plays Midnight Drive")

	# Pickers and previews are disabled in lite mode.
	Audio.select_track("classic", 1)
	Audio.preview_track("impossible")
	await _frames(1)
	_check(not Audio.is_previewing(), "lite mode ignores previews")
	_check(Audio.selected_index("classic") == 2 and Audio.music_player.stream == want_menu,
		"lite mode ignores track selection and keeps playing")
	_check(Audio.music_player.playing, "lite music stays audible")

	# Settings shows the fixed track list and builds no pickers/previews.
	var settings = load("res://scenes/settings.tscn").instantiate()
	add_child(settings)
	await _frames(3)
	var options: Dictionary = settings.get("_music_options")
	var previews: Dictionary = settings.get("_music_preview_buttons")
	_check(options.is_empty() and previews.is_empty(),
		"lite settings has no music picker or preview buttons")
	var found_heading := false
	var fixed_names := 0
	for label in _all_labels(settings):
		if label.text.begins_with("MUSIC"):
			found_heading = true
		if label.text.contains("Midnight Drive") or label.text.contains("Turbo Stack") \
				or label.text.contains("Bit Runner") or label.text.contains("Meltdown"):
			fixed_names += 1
	_check(found_heading, "lite settings still has a music section")
	_check(fixed_names >= 4, "lite settings lists the fixed track for every place")
	settings.queue_free()
	await _frames(2)

	Audio.set_lite_mode(false)
	SaveManager.set_setting("music_tracks", zeros)
	Audio.set_music_context("menu")
	await _frames(1)
	var restored := 0
	for context in SaveManager.MUSIC_CONTEXTS:
		restored += Audio._music_streams.get(context, []).size()
	_check(restored == 12, "leaving lite mode restores the full music library")
	_check(Audio.selected_index("classic") == 0, "leaving lite mode follows the saved choices again")
	_check(Audio.music_player.stream == Audio._music_streams["menu"][0],
		"menu default track returns after the lite tests")


# ------------------------------------------------------------------ touch

func _test_touch_controls() -> void:
	print("\n[touch controls]")
	SaveManager.set_setting("touch_controls", "touch")
	var game = await _spawn_game("champions")
	_check(game is GameScreen, "touch game scene loaded")
	if not game is GameScreen:
		SaveManager.set_setting("touch_controls", "auto")
		return
	await _frames(2)

	var touch = game.get("_touch")
	_check(touch != null, "touch layer is created when enabled")
	if touch == null:
		game.queue_free()
		SaveManager.set_setting("touch_controls", "auto")
		return

	var rects := {}
	for b in touch.get("_buttons"):
		rects[str(b["action"])] = b["rect"] as Rect2
	for action in ["move_left", "move_right", "soft_drop", "rotate_cw", "hold", "hard_drop", "pause"]:
		_check(rects.has(action), "touch button present: " + action)

	# Hit-testing maps a point to the right button.
	var left_rect: Rect2 = rects["move_left"]
	_check(str(touch._hit(left_rect.get_center())["action"]) == "move_left", "touch hit-test finds the left button")
	_check(touch._hit(Vector2(2, 2)).is_empty(), "touch hit-test ignores empty space")

	# Mouse clicks drive the same buttons so the Android layout is testable on
	# a desktop (Settings → On-screen controls → Always on).
	var mouse_press := InputEventMouseButton.new()
	mouse_press.button_index = MOUSE_BUTTON_LEFT
	mouse_press.pressed = true
	mouse_press.position = left_rect.get_center()
	touch._input(mouse_press)
	await _physics_frames(1)
	_check(Input.is_action_pressed("move_left"), "mouse press activates the touch button")

	var mouse_drag := InputEventMouseMotion.new()
	mouse_drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	mouse_drag.position = (rects["move_right"] as Rect2).get_center()
	touch._input(mouse_drag)
	await _physics_frames(1)
	_check(Input.is_action_pressed("move_right") and not Input.is_action_pressed("move_left"),
		"dragging a held mouse button swaps direction")

	var mouse_release := InputEventMouseButton.new()
	mouse_release.button_index = MOUSE_BUTTON_LEFT
	mouse_release.pressed = false
	mouse_release.position = (rects["move_right"] as Rect2).get_center()
	touch._input(mouse_release)
	await _physics_frames(1)
	_check(not Input.is_action_pressed("move_right"), "mouse release lets go of the touch button")

	# Android can synthesize mouse events from touches; those must not
	# double-press buttons on top of the touch events.
	var emulated := InputEventMouseButton.new()
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = left_rect.get_center()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	touch._input(emulated)
	await _physics_frames(1)
	_check(not Input.is_action_pressed("move_left"), "emulated mouse-from-touch events are ignored")

	# Held buttons drive the normal input actions, so DAS and rebinding apply.
	game.board.reset()
	game.piece_type = "T"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 8)
	var x_before: int = game.piece_pos.x
	touch._press("move_left")
	await _physics_frames(2)
	_check(Input.is_action_pressed("move_left"), "pressing a touch button presses its action")
	_check(game.piece_pos.x < x_before, "touch moves the active piece")
	touch._release("move_left")
	await _physics_frames(1)
	_check(not Input.is_action_pressed("move_left"), "releasing a touch button releases its action")

	# Tap actions are held long enough for is_action_just_pressed to see them.
	game.board.reset()
	game.piece_type = "T"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 8)
	touch._press("rotate_cw")
	await _physics_frames(2)
	_check(game.piece_rot != 0, "touch rotate turns the piece")
	touch.release_all()

	# A quick tap is queued and still fires on the next game tick.
	game.board.reset()
	game.piece_type = "J"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 8)
	touch._press("rotate_cw")
	touch._release("rotate_cw")
	await _physics_frames(1)
	_check(game.piece_rot != 0, "a quick tap rotates on the next game tick")

	# Taps queued behind a hard drop belong to the locked piece, never the next.
	game.board.reset()
	game._clearing = 0.0
	game.piece_type = "T"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 4)
	touch._press("hard_drop")
	touch._press("rotate_cw")
	await _physics_frames(1)
	_check(game.pieces >= 1 and game.state == "playing" and game.piece_rot == 0,
		"a tap queued with a hard drop does not touch the next piece")
	touch.release_all()

	# After a line clear the view shows the new piece and the cleared stack.
	game.board.reset()
	game._clearing = 0.0
	for y in [18, 19]:
		for x in range(10):
			if x != 4 and x != 5:
				game.board.cells[y][x] = 2
	game.piece_type = "O"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 0)
	touch._press("hard_drop")
	await _physics_frames(1)
	_check(game._clearing > 0.0, "clearing a line starts the short clear delay")
	await _physics_frames(10)
	_check(game._clearing <= 0.0 and game.view.piece_type == game.piece_type
		and game.view.piece_blocks == game._blocks()
		and game.view._stack_sig == game.board.cell_signature(),
		"view shows the new piece and cleared stack after the line-clear delay")
	touch.release_all()

	# Hiding the touch layer releases a held button instead of leaving it stuck.
	touch._press("move_left")
	_check(Input.is_action_pressed("move_left"), "holding a touch button presses its action")
	touch.visible = false
	await _frames(1)
	_check(not Input.is_action_pressed("move_left"), "hiding the touch layer releases held buttons")
	await _physics_frames(1)

	# Pause button drives the screen directly (no double toggle) and lets go of
	# any button that was still held.
	touch._press("move_left")
	touch._press("pause")
	await _frames(2)
	_check(game.state == "paused", "touch pause pauses the run")
	_check(not Input.is_action_pressed("move_left"), "pausing releases held touch buttons")
	touch.release_all()
	game._toggle_pause()
	await _frames(2)
	_check(game.state == "playing", "touch pause can be undone from the overlay")

	game.queue_free()
	await _frames(2)

	# Classic Edition hides the buttons for mechanics it does not have.
	var classic = await _spawn_game("classic")
	if classic is GameScreen:
		await _frames(2)
		var ctouch = classic.get("_touch")
		if ctouch != null:
			var names := []
			for b in ctouch.get("_buttons"):
				names.append(str(b["action"]))
			_check(names.has("rotate_cw"), "classic touch layer has rotate")
			_check(not names.has("hold"), "classic touch layer has no hold")
			_check(not names.has("hard_drop"), "classic touch layer has no hard drop")
		else:
			_check(false, "classic touch layer created")
		classic.queue_free()
		await _frames(2)

	SaveManager.set_setting("touch_controls", "auto")
	_check(Device.touch_ui() == Device.has_touchscreen(), "auto-detect mode follows whether a touchscreen is present")
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("soft_drop")


# ------------------------------------------- settings and clearing the board

func _test_settings_and_clear_leaderboard() -> void:
	print("\n[settings and clear leaderboard]")
	var snapshot: Dictionary = SaveManager.data.duplicate(true)

	# Fresh installs default the on-screen control layer to auto-detect.
	var fresh = load("res://scripts/autoload/save_manager.gd").new()
	fresh.data = fresh._default_data()
	_check(str(fresh.data["settings"].get("touch_controls", "")) == "auto",
		"new installs default on-screen controls to auto-detect")
	fresh._migrate()
	_check(str(fresh.data["settings"].get("touch_controls", "")) == "auto",
		"migration keeps on-screen controls on auto-detect")
	fresh.free()

	SaveManager.set_setting("touch_controls", "auto")
	var settings = load("res://scenes/settings.tscn").instantiate()
	add_child(settings)
	await _frames(3)

	# The old single player-name field is gone from Settings.
	var visible_line_edits := 0
	for field in settings.find_children("*", "LineEdit", true, false):
		# Dropdown popups carry their own hidden search box; only count real fields.
		if field is LineEdit and (field as LineEdit).is_visible_in_tree():
			visible_line_edits += 1
	_check(visible_line_edits == 0, "settings has no player-name text field")
	var has_player_name_section := false
	for label in _all_labels(settings):
		if label.text.to_upper().begins_with("PLAYER NAME"):
			has_player_name_section = true
	_check(not has_player_name_section, "settings no longer shows a PLAYER NAME section")

	# On-screen controls picker: auto-detect is first and is what is saved.
	var touch_opt: OptionButton = settings.get("_touch_option")
	_check(touch_opt != null and touch_opt.item_count == 3, "settings has the on-screen controls picker")
	if touch_opt != null:
		_check(touch_opt.get_item_text(0).contains("Auto-detect") and touch_opt.selected == 0,
			"auto-detect is the first and selected on-screen controls option")
		var touch_hint: Label = settings.get("_touch_hint")
		_check(touch_hint != null and touch_hint.text.begins_with("Auto-detect"),
			"the hint explains what auto-detect currently does")
		touch_opt.select(2)
		touch_opt.item_selected.emit(2)
		await _frames(1)
		_check(str(SaveManager.setting("touch_controls", "")) == "keyboard",
			"choosing Off saves the keyboard preference")
		_check(touch_hint != null and touch_hint.text.begins_with("Off"), "the hint follows the chosen mode")
		_check(not Device.touch_ui(), "Off hides on-screen controls even on a touchscreen")
		touch_opt.select(1)
		touch_opt.item_selected.emit(1)
		await _frames(1)
		_check(str(SaveManager.setting("touch_controls", "")) == "touch" and Device.touch_ui(),
			"choosing Always on shows on-screen controls")
		touch_opt.select(0)
		touch_opt.item_selected.emit(0)
		await _frames(1)
		_check(str(SaveManager.setting("touch_controls", "")) == "auto", "choosing Auto-detect saves auto")
		_check(Device.touch_ui() == Device.has_touchscreen(), "auto-detect follows the touchscreen check")

	# Clear leaderboard: button exists, asks first, CANCEL keeps everything.
	SaveManager.remember_name("Clear Test")
	SaveManager.record_game({
		"mode": "champions", "score": 1200, "level": 2, "lines": 10,
		"duration": 30, "date": "2026-12-21", "won": false,
	}, "Clear Test")
	SaveManager.mark_milestone("champ_first_clear")
	SaveManager.data["online"]["pending"] = [{"name": "Clear Test", "score": 1200}]
	var before_entries := SaveManager.leaderboard_for("champions").size()
	_check(before_entries > 0, "a leaderboard entry was seeded for the clear test")
	var clear_button: Button = null
	for b in settings.find_children("*", "Button", true, false):
		if b is Button and str(b.text) == "CLEAR LEADERBOARD":
			clear_button = b
			break
	_check(clear_button != null, "settings has a CLEAR LEADERBOARD button")
	if clear_button != null:
		clear_button.pressed.emit()
	await _frames(2)
	var overlay: Control = settings.get("_clear_overlay")
	_check(overlay != null and is_instance_valid(overlay), "clearing asks for confirmation first")
	_check(SaveManager.leaderboard_for("champions").size() == before_entries,
		"nothing is deleted before confirming")
	settings._close_clear_overlay()
	await _frames(1)
	_check(settings.get("_clear_overlay") == null and SaveManager.leaderboard_for("champions").size() == before_entries,
		"cancelling the confirmation keeps the leaderboard")
	# Confirm the clear.
	settings._ask_clear_leaderboard()
	await _frames(1)
	settings._confirm_clear_leaderboard()
	await _frames(1)
	_check(settings.get("_clear_overlay") == null, "the confirmation closes after clearing")
	_check(SaveManager.data["leaderboard"].is_empty(), "clear leaderboard removes every mode's entries")
	_check(SaveManager.data["online"]["pending"].is_empty(),
		"clear leaderboard drops queued submissions from the removed scores")
	for mode in Branding.MODES:
		var pb := SaveManager.personal_best(mode)
		_check(int(pb["score"]) == 0 and int(pb["level"]) == 0 and int(pb["lines"]) == 0,
			"clear leaderboard resets %s personal bests" % mode)
	_check(SaveManager.win_count() == 0, "clear leaderboard resets the victory count")
	_check(int(SaveManager.stats().get("games", 0)) > 0 and float(SaveManager.stats().get("time", 0.0)) > 0.0
		and int(SaveManager.stats().get("lines", 0)) > 0,
		"clear leaderboard keeps lifetime totals")
	_check(SaveManager.known_names().has("Clear Test"), "clear leaderboard keeps saved names")
	_check(bool(SaveManager.achieved_milestones().get("champ_first_clear", false)),
		"clear leaderboard keeps milestones")
	_check(str(SaveManager.setting("touch_controls", "")) == "auto", "clear leaderboard keeps settings")
	var status: Label = settings.get("_clear_status")
	_check(status != null and status.visible and status.text.begins_with("Leaderboard cleared"),
		"settings confirms the leaderboard was cleared")

	# The leaderboard screen reflects the empty boards.
	var board = load("res://scenes/leaderboards.tscn").instantiate()
	add_child(board)
	await _frames(3)
	var shows_empty := false
	for label in _all_labels(board.get("_list_box")):
		if label.text.contains("No Champions Edition scores yet"):
			shows_empty = true
	_check(shows_empty, "leaderboard screen shows the empty state after clearing")
	board.queue_free()
	await _frames(1)

	settings.queue_free()
	await _frames(2)

	# Put the pre-test save back for the remaining tests.
	SaveManager.data = snapshot
	SaveManager.save()
	SaveManager.apply_controls()


# ------------------------------------------------------------------ updates

func _make_test_zip(zip_path: String, entries: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(zip_path.get_base_dir())
	if FileAccess.file_exists(zip_path):
		DirAccess.remove_absolute(zip_path)
	var packer := ZIPPacker.new()
	if packer.open(zip_path) != OK:
		return false
	for entry_name in entries.keys():
		if packer.start_file(str(entry_name)) != OK:
			packer.close()
			return false
		packer.write_file(entries[entry_name] as PackedByteArray)
		packer.close_file()
	packer.close()
	return true


func _snapshot_updater() -> Dictionary:
	return {
		"state": Updater.state,
		"error_text": Updater.error_text,
		"install_note": Updater.install_note,
		"latest_version": Updater.latest_version,
		"release_notes": Updater.release_notes,
		"release_url": Updater.release_url,
		"asset_name": Updater.asset_name,
		"asset_url": Updater.asset_url,
		"asset_size": Updater.asset_size,
		"asset_digest": Updater.asset_digest,
		"download_path": Updater.download_path,
		"checksum_verified": Updater.checksum_verified,
		"progress": Updater.progress,
		"_test_zip": Updater._test_zip,
		"manual_requested": Updater.manual_requested,
	}


func _restore_updater(saved: Dictionary) -> void:
	for key in saved.keys():
		Updater.set(key, saved[key])
	Updater.state_changed.emit()


func _test_updater() -> void:
	print("\n[update checker]")
	# With no repository set the checker must explain itself and stay offline.
	# Once Branding.GITHUB_OWNER/REPO are filled in this branch is skipped.
	if not Branding.update_check_configured():
		Updater.check(true)
		await _frames(2)
		_check(Updater.state == Updater.State.NOT_CONFIGURED, "unconfigured checker reports instead of guessing")
		_check(Updater.status_line().to_lower().contains("not configured"), "status text explains the missing configuration")
		_check(Updater.download_path.is_empty(), "nothing is downloaded while unconfigured")

		var menu = load("res://scenes/main_menu.tscn").instantiate()
		get_tree().root.add_child(menu)
		await _frames(2)
		_check(menu.get("_update_note") != null, "menu shows an update status line")
		menu._on_check_updates()
		await _frames(2)
		_check(menu.get("_update_note").text.to_lower().contains("not configured"), "manual check explains the missing configuration")
		menu.queue_free()
		await _frames(2)
	else:
		print("  skip  unconfigured-checker branch (repository is configured)")

	# Offline tests of the one-click update path: a locally built package stands
	# in for the GitHub asset, so nothing here touches the network.
	var saved := _snapshot_updater()
	var test_dir := ProjectSettings.globalize_path("user://updater_selftest")
	var good_exe := PackedByteArray()
	good_exe.resize(1048576)
	good_exe[0] = 0x4D
	good_exe[1] = 0x5A
	var tiny_exe := PackedByteArray([0x4D, 0x5A, 0x00, 0x01])
	var good_zip := test_dir.path_join("blockblockgo-9.9.9-windows.zip")
	var no_exe_zip := test_dir.path_join("no-exe.zip")
	var tiny_zip := test_dir.path_join("tiny.zip")
	_check(_make_test_zip(good_zip, {"blockblockgo.exe": good_exe}), "test update zip can be built")
	_check(_make_test_zip(no_exe_zip, {"readme.txt": "nothing here".to_utf8_buffer()}), "test zip without executable can be built")
	_check(_make_test_zip(tiny_zip, {"blockblockgo.exe": tiny_exe}), "test zip with a tiny executable can be built")

	# Package extraction checks.
	var missing := Updater._extract_windows_exe(no_exe_zip)
	_check(not bool(missing.get("ok", true)) and str(missing.get("error", "")).contains("did not contain"), "zip without blockblockgo.exe is rejected")
	var tiny := Updater._extract_windows_exe(tiny_zip)
	_check(not bool(tiny.get("ok", true)) and str(tiny.get("error", "")).contains("invalid"), "zip with a bogus executable is rejected")
	var not_zip := Updater._extract_windows_exe(ProjectSettings.globalize_path("user://updater_selftest/nope.zip"))
	_check(not bool(not_zip.get("ok", true)), "missing package is rejected")
	var extracted := Updater._extract_windows_exe(good_zip)
	_check(bool(extracted.get("ok", false)), "valid package yields a staged executable")
	var staged_abs := str(extracted.get("path", ""))
	_check(FileAccess.file_exists(staged_abs) and FileAccess.get_file_as_bytes(staged_abs).size() == good_exe.size(), "staged executable has the full package contents")

	# Digest refusal: a mismatched or missing checksum must never install.
	Updater._setup_test_update(good_zip)
	_check(Updater.state == Updater.State.AVAILABLE and Updater._test_zip == good_zip, "self-test package is offered as an available update")
	Updater.asset_digest = "sha256:" + "0".repeat(64)
	Updater.download()
	await get_tree().create_timer(1.0).timeout
	_check(Updater.state == Updater.State.ERROR and Updater.error_text.to_lower().contains("checksum mismatch"), "mismatched checksum is refused")
	var refused_copy := ProjectSettings.globalize_path(Updater.UPDATE_DIR.path_join("blockblockgo-9.9.9-windows.zip"))
	_check(Updater.download_path.is_empty() and not FileAccess.file_exists(refused_copy), "refused package is deleted from the update folder")

	Updater._setup_test_update(good_zip)
	Updater.asset_digest = ""
	Updater.download()
	await get_tree().create_timer(1.0).timeout
	_check(Updater.state == Updater.State.ERROR and Updater.error_text.to_lower().contains("checksum"), "release without a checksum is not installed")

	# Happy path outside the packaged Windows exe: verified, then READY for the
	# player to open (the editor is never allowed to overwrite itself).
	Updater._setup_test_update(good_zip)
	_updater_clean_dir()
	Updater.download()
	await get_tree().create_timer(1.0).timeout
	_check(Updater.state == Updater.State.READY, "verified package reaches READY from a single download press")
	_check(Updater.checksum_verified, "checksum flag is set after verification")
	_check(not Updater.download_path.is_empty() and FileAccess.file_exists(Updater.download_path), "verified package stays on disk")
	_check(is_equal_approx(Updater.progress, 1.0), "progress reaches 100%")
	_check(Updater.install_note.to_lower().contains("verified"), "install note confirms the download was verified")
	_check(Updater.status_line().to_lower().contains("ready"), "footer status announces the ready update")

	# The dialog takes over while downloading/installing: busy states lock the
	# primary and close buttons and explain that the game reopens by itself.
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	await _frames(2)
	Updater.state = Updater.State.DOWNLOADING
	Updater.asset_size = 44642090
	Updater.progress = 0.42
	Updater.state_changed.emit()
	menu._open_update_dialog()
	await _frames(1)
	var primary: Button = menu.get("_update_primary")
	var closer: Button = menu.get("_update_close")
	var progress_bar: ProgressBar = menu.get("_update_progress")
	_check(menu.get("_update_title").text.contains("UPDATING"), "dialog title switches to updating while busy")
	_check(primary.disabled and primary.text.contains("42%"), "primary button shows progress and is locked while downloading")
	_check(closer.disabled, "close button is locked while downloading")
	_check(progress_bar.visible and absf(progress_bar.value - 42.0) < 0.5, "progress bar mirrors download progress")
	_check(menu.get("_update_status").text.contains("reopens by itself") or menu.get("_update_status").text.contains("confirm the update"), "status text says the game reopens by itself")
	menu._close_update_dialog()
	_check(menu.get("_update_overlay").visible, "closing the dialog is ignored while an update is under way")

	Updater.state = Updater.State.INSTALLING
	Updater.install_note = "Installing v9.9.9 — blockblockgo will close, replace itself and reopen in a moment."
	Updater.state_changed.emit()
	await _frames(1)
	_check(menu.get("_update_title").text.contains("UPDATING"), "dialog title stays in updating state while installing")
	_check(menu.get("_update_status").text.contains("reopen"), "installing note explains the automatic restart")
	_check(primary.disabled and closer.disabled and menu.get("_update_release").disabled, "all dialog actions are locked while installing")
	_check(menu.get("_update_progress").visible == false, "progress bar is hidden while installing")

	Updater.state = Updater.State.AVAILABLE
	Updater.latest_version = "9.9.9"
	Updater.asset_url = "test://local"
	Updater.asset_size = 44642090
	Updater.install_note = ""
	Updater.state_changed.emit()
	await _frames(1)
	_check(primary.text.begins_with("UPDATE NOW"), "available update offers one-press UPDATE NOW")
	_check(not primary.disabled and not closer.disabled, "available update can be started or postponed")
	menu.queue_free()
	await _frames(2)

	# Startup cleanup removes stale packages and folders but keeps the log.
	_updater_clean_dir()
	var stale_zip := ProjectSettings.globalize_path(Updater.UPDATE_DIR.path_join("old-update.zip"))
	var stale_dir := ProjectSettings.globalize_path(Updater.UPDATE_DIR.path_join("old-folder"))
	var stale_log := ProjectSettings.globalize_path(Updater.UPDATE_DIR.path_join(Updater.HELPER_LOG_NAME))
	_write_text(stale_zip, "old")
	DirAccess.make_dir_recursive_absolute(stale_dir)
	_write_text(stale_dir.path_join("nested.txt"), "old")
	_write_text(stale_log, "kept log")
	Updater._clean_update_dir()
	_check(not FileAccess.file_exists(stale_zip), "cleanup removes stale packages")
	_check(not DirAccess.dir_exists_absolute(stale_dir), "cleanup removes stale folders")
	_check(FileAccess.file_exists(stale_log), "cleanup keeps the update helper log")
	_updater_clean_dir()

	var helper := _test_windows_helper()
	_check(helper.get("ok", false), "Windows helper: " + str(helper.get("detail", "")))

	Updater._test_zip = ""
	_remove_tree(test_dir)
	_remove_tree(ProjectSettings.globalize_path("user://updater_helper_test"))
	_restore_updater(saved)
	await _frames(2)
	_check(Updater.state == saved["state"], "update state restored after tests")


func _write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func _remove_tree(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		Updater._remove_children(path)
		DirAccess.remove_absolute(path)
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _updater_clean_dir() -> void:
	# Empties user://updates except the helper log, like a fresh launch does.
	Updater._clean_update_dir()
	var log_abs := ProjectSettings.globalize_path(Updater.UPDATE_DIR.path_join(Updater.HELPER_LOG_NAME))
	if FileAccess.file_exists(log_abs):
		DirAccess.remove_absolute(log_abs)


## Exercises the generated PowerShell helper for real on Windows: it must wait
## for a finished process, copy the staged file over the target, launch the
## new target and clean up. The staged/target files are harmless batch scripts
## in a temp folder, and the recorded game PID is swapped for a dead one.
func _test_windows_helper() -> Dictionary:
	if not OS.has_feature("windows"):
		return {"ok": true, "detail": "skipped (not Windows)"}
	var dir_abs := ProjectSettings.globalize_path("user://updater_helper_test")
	_remove_tree(dir_abs)
	DirAccess.make_dir_recursive_absolute(dir_abs)
	var staged_abs := dir_abs.path_join("staged.cmd")
	var target_abs := dir_abs.path_join("blockblockgo-test.cmd")
	var zip_abs := dir_abs.path_join("package.zip")
	var marker_abs := dir_abs.path_join("relaunched.txt")
	_write_text(staged_abs, "@echo off\r\necho replaced>\"%~dp0relaunched.txt\"\r\n")
	_write_text(target_abs, "@echo off\r\necho old\r\n")
	_write_text(zip_abs, "old package")
	_updater_clean_dir()

	var helper_abs := Updater._write_windows_helper(staged_abs, target_abs, zip_abs)
	if helper_abs.is_empty():
		return {"ok": false, "detail": "helper script could not be written"}
	var raw := FileAccess.get_file_as_bytes(helper_abs)
	if raw.size() < 3 or raw[0] != 0xEF or raw[1] != 0xBB or raw[2] != 0xBF:
		return {"ok": false, "detail": "helper script is missing its UTF-8 byte-order mark"}
	var text := raw.get_string_from_utf8().trim_prefix("\ufeff")
	if not text.contains(Updater._ps_quote(target_abs)) or not text.contains("Start-Process"):
		return {"ok": false, "detail": "helper script does not reference the target path"}
	var patched := PackedStringArray()
	var replaced_pid := false
	for line in text.split("\n"):
		if line.begins_with("$gamePid = "):
			patched.append("$gamePid = 999999")
			replaced_pid = true
		else:
			patched.append(line)
	if not replaced_pid:
		return {"ok": false, "detail": "helper script has no game pid line"}
	var test_helper := dir_abs.path_join("helper_test.ps1")
	var helper_file := FileAccess.open(test_helper, FileAccess.WRITE)
	if helper_file == null:
		return {"ok": false, "detail": "could not write patched helper"}
	helper_file.store_string("\ufeff" + "\n".join(patched))
	helper_file.close()

	# A stray output file from a previous run would hide a broken relaunch.
	if FileAccess.file_exists(marker_abs):
		DirAccess.remove_absolute(marker_abs)
	var output: Array = []
	var code := OS.execute(Updater._powershell_path(), [
		"-NoProfile", "-ExecutionPolicy", "Bypass", "-File", test_helper,
	], output, true)
	if code != 0:
		return {"ok": false, "detail": "helper exited with code %d: %s" % [code, str(output)]}

	var target_now := FileAccess.get_file_as_string(target_abs)
	if target_now != "@echo off\r\necho replaced>\"%~dp0relaunched.txt\"\r\n":
		return {"ok": false, "detail": "target was not replaced with the staged file"}
	if FileAccess.file_exists(staged_abs):
		return {"ok": false, "detail": "staged file was not removed after replacing"}
	if FileAccess.file_exists(zip_abs):
		return {"ok": false, "detail": "downloaded package was not removed after replacing"}
	var waited := 0
	while not FileAccess.file_exists(marker_abs) and waited < 100:
		OS.delay_msec(50)
		waited += 1
	if not FileAccess.file_exists(marker_abs):
		return {"ok": false, "detail": "new file was not launched"}
	var log_text := FileAccess.get_file_as_string(ProjectSettings.globalize_path(Updater.UPDATE_DIR.path_join(Updater.HELPER_LOG_NAME)))
	if not log_text.contains("replaced game executable") or not log_text.contains("done"):
		return {"ok": false, "detail": "helper log is missing the success entries: " + log_text}
	return {"ok": true, "detail": "waited, replaced the file, relaunched it, cleaned up and logged it"}


# -------------------------------------------------------------------- exit

func _finish() -> void:
	print("\n=== %d passed, %d failed ===" % [_passed, _failed])
	# Leave the local save clean for the player: this run was only a test.
	var path := ProjectSettings.globalize_path(SaveManager.SAVE_PATH)
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(path)
	if _failed > 0:
		for e in _errors:
			print("FAILED: ", e)
	get_tree().quit(0 if _failed == 0 else 1)
