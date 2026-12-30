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
	await _test_touch_layout_sizes()
	await _test_powerup_game()
	await _test_party_flow()
	await _test_party_tournament()
	await _test_lan_contract()
	await _test_lan_tournament_screen()
	await _test_lan_host_controls()
	await _test_multiplayer_lobby()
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
		"res://scenes/multiplayer.tscn",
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
		"res://scenes/multiplayer.tscn",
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
			var tab_titles: Array[String] = []
			for b in node.get("_tab_bar").get_children():
				if b is Button:
					tab_titles.append(str(b.text))
			_check(not tab_titles.has("POWER-UP"), "leaderboard has no Power-Up tab (Power-Up is multiplayer-only)")
			_check(tab_titles == ["CHAMPIONS", "CLASSIC", "IMPOSSIBLE"], "leaderboard has one tab per solo mode")
			node._select_tab("champions")
			await _frames(2)
			var side_text := ""
			for label in _all_labels(node.get("_side_box")):
				side_text += label.text + "\n"
			_check(side_text.contains("PERSONAL BEST — CHAMPIONS"), "leaderboard Champions tab shows the Champions board")
			_check(node.get("_list_box") != null and node.get("_list_box").get_child_count() > 0,
				"leaderboard Champions tab rebuilds the list")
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
		if path.ends_with("statistics.tscn"):
			# Seed one finished run per mode so the per-mode cards are built.
			var stats_snapshot: Dictionary = SaveManager.data.duplicate(true)
			for mode in Branding.MODES:
				SaveManager.record_game({
					"mode": mode, "score": 100, "level": 1, "lines": 1,
					"duration": 5, "date": "2026-12-22", "won": false,
				}, "Stats Tester")
			node.queue_free()
			await _frames(2)
			var stats_node = load("res://scenes/statistics.tscn").instantiate()
			add_child(stats_node)
			await _frames(3)
			var stats_text := ""
			for label in _all_labels(stats_node):
				stats_text += label.text + "\n"
			_check(stats_text.contains("CHAMPIONS EDITION") and stats_text.contains("CLASSIC EDITION")
				and stats_text.contains("IMPOSSIBLE EDITION"), "statistics shows a card for every solo mode")
			_check(not stats_text.contains("POWER-UP"), "statistics has no Power-Up card (multiplayer-only mode)")
			stats_node.queue_free()
			await _frames(2)
			SaveManager.data = stats_snapshot
			SaveManager.save()
			continue
		if path.ends_with("credits.tscn"):
			var credits_text := ""
			for label in _all_labels(node):
				credits_text += label.text + "\n"
			_check(credits_text.contains("POWER-UP") and credits_text.contains("Multiplayer-only"),
				"credits describe Power-Up as a multiplayer-only mode")
			_check(credits_text.contains("MULTIPLAYER") and credits_text.contains("2–8 players"),
				"credits describe 2–8 player multiplayer")
			_check(credits_text.contains("TOURNAMENT") and credits_text.contains("single elimination"),
				"credits describe Tournament mode")
		if path.ends_with("multiplayer.tscn"):
			_check(node.get("content") != null and node.get("content").get_child_count() > 0,
				"multiplayer lobby builds its content")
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
	var found_powerup := false
	var found_multiplayer := false
	for b in menu.find_children("*", "Button", true, false):
		if b is Button and str(b.text) == "IMPOSSIBLE EDITION":
			found_impossible = true
		if b is Button and str(b.text) == "POWER-UP EDITION":
			found_powerup = true
		if b is Button and str(b.text) == "MULTIPLAYER":
			found_multiplayer = true
	_check(found_impossible, "main menu has an Impossible Edition entry")
	_check(not found_powerup, "main menu has no solo Power-Up Edition entry")
	_check(found_multiplayer, "main menu has a Multiplayer entry")
	var menu_hint := ""
	for label in _all_labels(menu):
		if label.text.contains("Power-Up is multiplayer-only") and label.text.contains("Tournament"):
			menu_hint = label.text
	_check(not menu_hint.is_empty(), "main menu hint explains multiplayer Power-Up and Tournament")
	_check(menu_hint.contains("2–8 players"), "main menu hint lists 2–8 players")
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


## Every piece of overlay text: labels plus button captions.
func _overlay_text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for child in node.get_children():
		out += _overlay_text(child)
	return out


## Spectator board cards nested under `node` (the live views on a waiting panel).
func _spectator_cards(node: Node) -> Array:
	var out: Array = []
	var script: Script = node.get_script() as Script
	if script != null and str(script.resource_path).ends_with("spectator_board.gd"):
		out.append(node)
	for child in node.get_children():
		out.append_array(_spectator_cards(child))
	return out


## Emits `pressed` on the first button under `node` whose caption matches.
func _press_overlay_button(node: Node, caption: String) -> bool:
	if node is Button and (node as Button).text == caption:
		(node as Button).pressed.emit()
		return true
	for child in node.get_children():
		if _press_overlay_button(child, caption):
			return true
	return false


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

	# Regression: a garbage rise with a low stack must never end the run.
	# The active piece was checked against Board.can_place() with world-space
	# blocks (piece_pos added a second time), so it got shoved above the
	# ceiling and the run ended while the stack was nowhere near the top.
	game.board.reset()
	game.state = "playing"
	game.piece_type = "I"
	game.piece_rot = 2
	game.piece_pos = Vector2i(6, 11)
	for y in range(15, 19):
		for x in range(game.board.width):
			if x % 2 == 0:
				game.board.cells[y][x] = 2
	_check(game.board.can_place(game._local_blocks(game.piece_rot), game.piece_pos),
		"impossible regression setup: piece fits above a low stack")
	game._raise_garbage()
	_check(game.state == "playing", "garbage rise keeps a low stack alive wherever the piece is")
	_check(game.piece_pos == Vector2i(6, 11), "a clear piece is not moved by the garbage rise")
	_check(game.board.cells[14][0] == 2 and game.board.cells[17][0] == 2,
		"low stack shifts up one row on the garbage rise")
	_check(game.board.can_place(game._local_blocks(game.piece_rot), game.piece_pos),
		"the active piece stays placeable after the garbage rise")

	# A grounded piece overlapping the new garbage row is lifted one row.
	game.board.reset()
	game.piece_type = "O"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 18)
	game._raise_garbage()
	_check(game.state == "playing", "garbage rise lifts a grounded piece instead of ending the run")
	_check(game.piece_pos == Vector2i(4, 17), "the lifted piece moves up one row")
	_check(game.board.can_place(game._local_blocks(game.piece_rot), game.piece_pos),
		"the lifted piece is placeable in the shifted stack")

	# A blocked spawn is a real top-out (the spawn check used world-space
	# blocks too and could never see a blocked spawn).
	game.board.reset()
	game.piece_type = ""
	game.board.cells[0][0] = 2
	game._spawn_piece("O")
	_check(game.state == "playing", "a block outside the spawn columns does not end the run")
	game.board.reset()
	game.board.cells[0][4] = 2
	game._spawn_piece("O")
	_check(game.state == "over", "a blocked spawn ends the Impossible run")
	await _frames(2)
	game.state = "playing"
	game._clear_overlay()
	game._overlay.visible = false
	game._over_pending = false

	# A garbage rise that reaches a block on the top row still ends the run.
	game.board.reset()
	game.piece_type = "O"
	game.piece_rot = 0
	game.piece_pos = Vector2i(4, 0)
	game.board.cells[0][9] = 1
	game._raise_garbage()
	_check(game.state == "over", "garbage reaching the top row ends the run")
	await _frames(2)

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


# ------------------------------------------------- touch layout sizes

func _test_touch_layout_sizes() -> void:
	print("\n[touch layout sizes]")
	for size in [Vector2(844, 390), Vector2(844, 330), Vector2(667, 375), Vector2(568, 320),
			Vector2(390, 844), Vector2(1280, 720), Vector2(1024, 768)]:
		var touch := TouchControls.new()
		touch.mode = "champions"
		add_child(touch)
		await _frames(1)
		touch.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		touch.size = size
		await _frames(1)
		touch._build_layout()
		var rects := {}
		for b in touch.get("_buttons"):
			rects[str(b["action"])] = b["rect"] as Rect2
		var label := "%dx%d" % [int(size.x), int(size.y)]
		_check(rects.size() == 7, "%s: all seven touch buttons are laid out" % label)
		var inside := true
		var min_side := 9999.0
		for action in rects.keys():
			var r: Rect2 = rects[action]
			min_side = minf(min_side, minf(r.size.x, r.size.y))
			if r.position.x < -0.01 or r.position.y < -0.01 \
					or r.end.x > size.x + 0.01 or r.end.y > size.y + 0.01:
				inside = false
		_check(inside, "%s: every touch button stays on screen" % label)
		_check(min_side >= 52.0, "%s: touch buttons are thumb-sized (at least 52 px)" % label)
		var pause_rect: Rect2 = rects["pause"]
		_check(pause_rect.position.y >= 48.0, "%s: pause sits below the top bar" % label)
		_check(pause_rect.size.x >= 52.0 and pause_rect.size.y >= 52.0,
			"%s: pause button is thumb-sized" % label)
		var overlap := false
		var keys := rects.keys()
		for i in range(keys.size()):
			for j in range(i + 1, keys.size()):
				if (rects[keys[i]] as Rect2).intersects(rects[keys[j]] as Rect2):
					overlap = true
		_check(not overlap, "%s: touch buttons do not overlap" % label)
		var move_rect: Rect2 = rects["move_left"]
		_check(move_rect.size.x >= 72.0 and move_rect.size.y >= 72.0,
			"%s: movement buttons are at least 72 px" % label)
		touch.queue_free()
		await _frames(1)


# ------------------------------------------------------- power-up edition

func _test_powerup_game() -> void:
	print("\n[power-up mode (multiplayer only)]")
	SaveManager.set_setting("touch_controls", "keyboard")
	var snapshot: Dictionary = SaveManager.data.duplicate(true)
	var lb_before := {}
	for m in Branding.MODES:
		lb_before[m] = SaveManager.leaderboard_for(m).size()
	var stats_before: Dictionary = SaveManager.stats().duplicate(true)
	var ms_before: Dictionary = SaveManager.achieved_milestones().duplicate(true)
	PartyManager.clear()

	# Solo Power-Up was removed in 1.4.0: asking for it falls back to Champions.
	var solo = await _spawn_game("powerup")
	if not solo is GameScreen:
		_check(false, "solo fallback game scene loaded")
		return
	_check(solo.mode == "champions", "a solo powerup request falls back to Champions")
	_check(not solo._powerups() and solo._power_label == null and solo._best_label != null,
		"solo play has no power-up HUD and keeps the personal best panel")
	_check(solo._goal() == Branding.win_lines("champions"), "solo fallback uses the Champions win goal")
	solo.queue_free()
	await _frames(2)

	# Power-Up is a multiplayer mode: 40-line race goal with the modern rules.
	PartyManager.start_party("powerup", 40, ["Ann", "Bob"])
	var game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "powerup party game scene loaded")
		return
	await _frames(2)
	_check(game.mode == "powerup", "powerup mode selected")
	_check(game._powerups() and game._modern() and not game._impossible(), "powerup uses the modern rules")
	_check(game._goal() == 40, "powerup multiplayer goal is 40 lines")
	_check(game._power_label != null, "powerup HUD panel is built")
	_check(game._power_label != null and game._power_label.text.begins_with("Next clear: SLOW MOTION"),
		"HUD shows the next power-up")
	_check(game._best_label == null, "multiplayer powerup runs show no solo personal best panel")
	var top_text := ""
	for label in _all_labels(game):
		if label.text.begins_with("PASS & PLAY ·"):
			top_text = label.text
	_check(top_text.contains("POWER-UP") and top_text.contains("Ann") and top_text.contains("(1/2)"),
		"top bar labels the Power-Up multiplayer bout")
	game._begin_party_turn()
	await _physics_frames(1)
	_check(game.state == "playing", "powerup bout starts after the handoff")

	# 1. SLOW MOTION: gravity is multiplied by the tier factor.
	game.board.reset()
	game.lines = 0
	game.level = 1
	game.score = 0
	game._power_clears = 0
	var base_interval: float = game._gravity_interval()
	game._grant_powerup(1)
	_check(game._power_slow_tier == 1 and game._power_slow_left > 0.0, "first clear grants SLOW MOTION")
	_check(game._power_hud_text().contains("SLOW x0.62"), "HUD shows the active slow effect")
	_check(absf(game._gravity_interval() - base_interval * 0.62) < 0.0001,
		"slow motion scales gravity by the tier factor")
	game._power_slow_left = 0.0
	game._power_slow_tier = 0

	# 2. SCORE SURGE: line-clear points are multiplied.
	game._grant_powerup(1)
	_check(game._power_score_tier == 1 and game._power_score_left > 0.0, "second clear grants SCORE SURGE")
	_check(game._power_hud_text().contains("SURGE x2"), "HUD shows the active score surge")
	game._power_score_left = 0.0
	game._power_score_tier = 0

	# 3. LASER SWEEP: removes the lowest occupied rows and counts them as lines.
	game.board.reset()
	game.lines = 0
	game.level = 1
	game.score = 0
	for x in range(10):
		game.board.cells[19][x] = 2
	game.board.cells[18][0] = 3
	game._grant_powerup(1)
	_check(game.lines == 1, "laser sweep counts the swept row as a cleared line")
	_check(game.score == 100, "laser sweep scores the swept row")
	_check(game.board.cells[19][0] == 3 and game.board.cells[18][0] == -1,
		"laser sweep drops the stack above the swept row")
	_check(game._power_hud_text().contains("Next clear: TOP-OUT SHIELD"),
		"HUD announces the next power-up after a laser sweep")

	# 4. TOP-OUT SHIELD: stores a charge and absorbs the next top-out.
	game._grant_powerup(1)
	_check(game._power_shield_charges == 1 and game._power_shield_tier == 1,
		"fourth clear grants TOP-OUT SHIELD")
	_check(game._power_hud_text().contains("SHIELD x1"), "HUD shows the stored shield charge")
	game.board.reset()
	game.lines = 0
	game.level = 1
	game.score = 0
	for y in [19, 18, 17, 16]:
		game.board.cells[y][0] = 2
	game._game_over()
	_check(game.state == "playing", "shield absorbs a top-out and play continues")
	_check(game._power_shield_charges == 0, "absorbing a top-out consumes the shield charge")
	_check(game.lines == 4, "shield clears the bottom rows when it absorbs a top-out")
	_check(game.board.cells[19][0] == -1 and game.board.cells[16][0] == -1,
		"shield removes the lowest occupied rows")
	# SHIELD also rescues a blocked spawn: clearing the lowest rows makes room
	# for the waiting piece, which keeps falling instead of being discarded.
	game.board.reset()
	game.lines = 0
	game.level = 1
	game.score = 0
	game._power_shield_charges = 1
	game._power_shield_tier = 1
	game.piece_type = ""
	game.state = "playing"
	for y in range(game.board.height):
		game.board.cells[y][4] = 2
		game.board.cells[y][5] = 2
	game._spawn_piece("O")
	_check(game.state == "playing" and game.piece_type == "O" and game.piece_pos == Vector2i(4, -1),
		"shield absorbs a blocked spawn and keeps the waiting piece")
	_check(game._power_shield_charges == 0 and game.lines == 4,
		"blocked-spawn rescue consumes the shield and clears the lowest rows")
	_check(game.board.cells[0][4] == -1 and game.board.cells[4][4] == 2,
		"blocked-spawn rescue shifts the tower down into spawn room")
	# Without a charge the next top-out ends the bout as usual — and a
	# multiplayer run never asks for a leaderboard name.
	game._game_over()
	await _frames(2)
	_check(game.state == "over", "without a shield charge a top-out ends the run")
	_check(PartyManager.has_result(0), "topping out records the powerup party turn")
	_check(game._overlay.visible and game._win_name_field == null,
		"powerup game over offers no solo leaderboard name picker")
	var over_text := _overlay_text(game._overlay)
	_check(over_text.contains("TOPPED OUT") and over_text.contains("PASS TO BOB"),
		"powerup game over hands over to the next party player")
	game.queue_free()
	await _frames(2)

	# Reaching the 40-line goal in the bout wins the party; nothing goes on a
	# solo leaderboard or personal best.
	PartyManager.advance()
	var game2 = await _spawn_game("champions")
	if not game2 is GameScreen:
		_check(false, "second powerup game loaded")
		return
	await _frames(2)
	_check(game2._player_label == "Bob" and game2.mode == "powerup", "second powerup player gets a powerup bout")
	game2._begin_party_turn()
	await _physics_frames(1)
	game2.board.reset()
	game2._clearing = 0.0
	game2._power_clears = 0
	game2._power_slow_left = 0.0
	game2._power_score_left = 0.0
	game2._power_shield_charges = 0
	game2.lines = 39
	game2.level = 10
	game2.score = 5000
	for x in range(10):
		if x < 3 or x > 6:
			game2.board.cells[19][x] = 2
	game2._spawn_piece("I")
	game2._hard_drop()
	await _frames(2)
	_check(game2.state == "won", "clearing the 40th line wins the powerup bout")
	_check(PartyManager.has_result(1) and PartyManager.is_last_turn(), "goal run completes the party")
	_check(game2._overlay.visible and game2._win_name_field == null, "powerup victory overlay asks for no solo name")
	var win_text := _overlay_text(game2._overlay)
	_check(win_text.contains("PARTY COMPLETE!") and win_text.contains("BOB WINS!"),
		"powerup victory overlay crowns the party winner")
	_check(not win_text.contains("RUN COMPLETE!"), "powerup multiplayer victory uses the party overlay")
	game2.queue_free()
	await _frames(2)

	for m in Branding.MODES:
		_check(SaveManager.leaderboard_for(m).size() == int(lb_before[m]),
			"powerup multiplayer run leaves the %s leaderboard untouched" % m)
	_check(int(SaveManager.stats().get("games", 0)) == int(stats_before.get("games", 0)),
		"powerup multiplayer run leaves lifetime stats untouched")
	_check(SaveManager.achieved_milestones() == ms_before, "powerup multiplayer run leaves milestones untouched")
	PartyManager.clear()

	SaveManager.data = snapshot
	SaveManager.save()


# --------------------------------------------------------- pass & play

func _test_party_flow() -> void:
	print("\n[pass & play party]")
	SaveManager.set_setting("touch_controls", "keyboard")
	var snapshot: Dictionary = SaveManager.data.duplicate(true)
	var lb_before := {}
	for m in Branding.MODES:
		lb_before[m] = SaveManager.leaderboard_for(m).size()
	var stats_before: Dictionary = SaveManager.stats().duplicate(true)
	var ms_before: Dictionary = SaveManager.achieved_milestones().duplicate(true)

	PartyManager.start_party("versus", MatchRules.GOAL, ["Ann", "Bob", "   ", "Cyd", "Extra"])
	_check(PartyManager.active and PartyManager.players.size() == 5, "party accepts five players")
	_check(PartyManager.players[2] == "PLAYER 3", "blank party name gets a fallback")
	_check(PartyManager.mode == "versus" and PartyManager.goal == 40, "party stores mode and goal")
	_check(PartyManager.seed_value > 0 and PartyManager.seed_value % 2 == 1, "party picks a positive odd seed")
	_check(not PartyManager.tournament and PartyManager.bracket.is_empty(), "a race party has no tournament bracket")
	PartyManager.start_party("versus", MatchRules.GOAL, ["P1", "P2", "P3", "P4", "P5", "P6", "P7", "P8", "P9", "P10"])
	_check(PartyManager.players.size() == 8, "party caps at 8 players")
	_check(PartyManager.players.size() == 8 and PartyManager.players[7] == "P8",
		"party keeps the first eight names")
	PartyManager.start_party("powerup", 40, ["Ann"])
	_check(PartyManager.players.size() == 2 and PartyManager.players[1] == "PLAYER 2", "party pads to 2 players")
	_check(PartyManager.mode == "powerup", "party accepts the power-up mode")
	PartyManager.start_party("bogus", 0, ["Ann", "Bob"])
	_check(PartyManager.mode == "versus" and PartyManager.goal == 40, "unknown party mode falls back to versus")

	PartyManager.start_party("versus", 40, ["Ann", "Bob"])
	var game = await _spawn_game("classic")
	if not game is GameScreen:
		_check(false, "party game scene loaded")
		return
	await _frames(2)
	_check(game._party and game.mode == "champions", "party versus runs with modern Champions rules")
	_check(game._goal() == 40, "party run uses the 40-line race goal")
	_check(game._player_label == "Ann", "party run labels the current player")
	_check(game.state == "paused" and game._party_handoff, "party turn waits on the handoff overlay")
	_check(game._overlay.visible, "handoff overlay is visible")
	var handoff_text := ""
	for label in _all_labels(game._overlay):
		handoff_text += label.text + "\n"
	_check(handoff_text.contains("PASS & PLAY") and handoff_text.contains("Ann"),
		"handoff overlay names the player")
	_check(handoff_text.contains("Player 1 of 2"), "handoff overlay shows the turn number")
	var ann_piece: String = game.piece_type
	var ann_queue: Array = game.next_queue.duplicate()
	var elapsed_before: float = game.elapsed
	await _physics_frames(5)
	_check(game.elapsed == elapsed_before, "party clock is frozen during handoff")
	game._begin_party_turn()
	await _physics_frames(2)
	_check(game.state == "playing" and not game._party_handoff, "START MY TURN begins the run")
	_check(not game._overlay.visible, "handoff overlay closes when the turn starts")
	game._toggle_pause()
	await _frames(1)
	var pause_text := _overlay_text(game._overlay)
	_check(pause_text.contains("RESTART TURN") and pause_text.contains("MAIN MENU"),
		"party pause offers RESTART TURN and MAIN MENU")
	game._toggle_pause()
	await _frames(1)
	game.lines = 40
	game.score = 7777
	game._win_game()
	await _frames(2)
	_check(game.state == "won" and PartyManager.has_result(0), "reaching the goal records the party turn")
	_check(not PartyManager.has_result(1), "the next player's turn is still pending")
	var result_text := _overlay_text(game._overlay)
	_check(result_text.contains("GOAL REACHED!") and result_text.contains("PASS TO BOB"),
		"result overlay hands over to the next player")
	game.queue_free()
	await _frames(2)

	PartyManager.advance()
	_check(PartyManager.turn == 1 and PartyManager.current_player() == "Bob", "advance moves to the next player")
	game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "second party turn loaded")
		return
	await _frames(2)
	_check(game._player_label == "Bob" and game.state == "paused", "second player gets their own handoff")
	_check(game.piece_type == ann_piece and game.next_queue == ann_queue,
		"every party player gets the same seeded piece sequence")
	game._begin_party_turn()
	await _physics_frames(1)
	game.lines = 12
	game.score = 900
	game._game_over()
	await _frames(2)
	_check(game.state == "over" and PartyManager.has_result(1), "topping out records the party turn")
	var final_text := _overlay_text(game._overlay)
	_check(final_text.contains("PARTY COMPLETE!") and final_text.contains("ANN WINS!"),
		"final overlay crowns the party winner")
	_check(final_text.contains("FINAL STANDINGS"), "final overlay shows ranked standings")
	var standings := PartyManager.standings()
	_check(standings.size() == 2 and int(standings[0]["id"]) == 0 and int(standings[0]["rank"]) == 1,
		"party standings rank the goal scorer first")
	_check(int(standings[1]["lines"]) == 12 and int(standings[1]["rank"]) == 2,
		"party standings keep the other player's result")
	PartyManager.reset_results()
	_check(PartyManager.turn == 0 and not PartyManager.has_result(0) and not PartyManager.has_result(1),
		"rematch clears the recorded turns")
	_check(PartyManager.players.size() == 2 and PartyManager.active, "rematch keeps the same players")
	game.queue_free()
	await _frames(2)

	for m in Branding.MODES:
		_check(SaveManager.leaderboard_for(m).size() == int(lb_before[m]),
			"party run leaves the %s leaderboard untouched" % m)
	_check(int(SaveManager.stats().get("games", 0)) == int(stats_before.get("games", 0)),
		"party run leaves lifetime stats untouched")
	_check(SaveManager.achieved_milestones() == ms_before, "party run leaves milestones untouched")
	PartyManager.clear()
	_check(not PartyManager.active and PartyManager.players.is_empty(), "clear ends the party")

	# A Power-Up party turn runs the Power-Up rules against the 40-line goal.
	PartyManager.start_party("powerup", 40, ["Ann", "Bob"])
	game = await _spawn_game("champions")
	if game is GameScreen:
		await _frames(2)
		_check(game.mode == "powerup" and game._powerups(), "powerup party turn uses the Power-Up rules")
		_check(game._goal() == 40, "powerup party turn keeps the 40-line race goal")
		_check(game._power_label != null, "powerup party turn shows the power-up HUD")
		game.queue_free()
		await _frames(2)
	# A party can pick a 20-line goal, and a party where everyone tops out has
	# no winner on the final overlay.
	PartyManager.start_party("versus", 20, ["Ann", "Bob"])
	game = await _spawn_game("champions")
	if game is GameScreen:
		await _frames(2)
		_check(game._goal() == 20, "party run follows the chosen 20-line goal")
		var h20 := _overlay_text(game._overlay)
		_check(h20.contains("first to 20 lines") and h20.contains("First to 20 lines"),
			"party handoff names the chosen 20-line goal")
		game._begin_party_turn()
		await _physics_frames(1)
		game.lines = 14
		game.score = 200
		game._game_over()
		await _frames(2)
		var r20 := _overlay_text(game._overlay)
		_check(r20.contains("TOPPED OUT") and r20.contains("PASS TO BOB"),
			"a top-out in a 20-line party is recorded and handed over")
		game.queue_free()
		await _frames(2)
		PartyManager.advance()
		game = await _spawn_game("champions")
		if game is GameScreen:
			await _frames(2)
			game._begin_party_turn()
			await _physics_frames(1)
			game.lines = 18
			game.score = 900
			game._game_over()
			await _frames(2)
			var none_text := _overlay_text(game._overlay)
			_check(none_text.contains("PARTY COMPLETE!") and none_text.contains("NO WINNER")
				and none_text.contains("Everyone topped out") and not none_text.contains("WINS!"),
				"a party where everyone tops out shows NO WINNER instead of crowning one")
			var none_board := PartyManager.standings()
			_check(none_board.size() == 2 and not bool(none_board[0].get("won", true))
				and str(none_board[0]["name"]) == "Bob" and str(none_board[1]["name"]) == "Ann",
				"topped-out party standings rank by lines with no winner")
			game.queue_free()
			await _frames(2)
	PartyManager.clear()

	SaveManager.data = snapshot
	SaveManager.save()


# --------------------------------------------------- pass & play tournament

func _test_party_tournament() -> void:
	print("\n[pass & play tournament]")
	SaveManager.set_setting("touch_controls", "keyboard")
	var snapshot: Dictionary = SaveManager.data.duplicate(true)
	var stats_before: Dictionary = SaveManager.stats().duplicate(true)
	var ms_before: Dictionary = SaveManager.achieved_milestones().duplicate(true)
	var lb_before := {}
	for m in Branding.MODES:
		lb_before[m] = SaveManager.leaderboard_for(m).size()
	PartyManager.clear()

	# Three entrants: one first-round bye, one semifinal, then the final.
	PartyManager.start_party("versus", MatchRules.GOAL, ["Ann", "Bob", "Cyd"], true, 5)
	_check(PartyManager.active and PartyManager.tournament, "party starts in tournament mode")
	_check(PartyManager.players.size() == 3 and PartyManager.bracket_rounds() == 2,
		"three entrants build a two-round bracket")
	_check(PartyManager.bracket_lines().size() == 2, "the bracket renders one line per round")
	_check(PartyManager.tournament_round_name() == "SEMIFINAL", "the opening round is the semifinal")
	var m0: Dictionary = PartyManager.tournament_match()
	_check(not m0.is_empty() and int(m0.get("b", -1)) >= 0, "the first bout has two players")
	if m0.is_empty() or int(m0.get("b", -1)) < 0:
		return
	var a_idx := int(m0["a"])
	var b_idx := int(m0["b"])
	var a_name := PartyManager.players[a_idx]
	var b_name := PartyManager.players[b_idx]
	# The third player got the first-round bye.
	var bye_idx := 3 - a_idx - b_idx
	var bye_name := PartyManager.players[bye_idx]
	_check(PartyManager.current_player() == a_name and PartyManager.leg == 0,
		"first leg belongs to the first-listed player")
	_check(PartyManager.tournament_opponent_name() == b_name, "the bout names the opponent")
	_check(PartyManager.tournament_match_label().contains("MATCH")
		and PartyManager.tournament_match_label().contains("OF"),
		"the bout label counts matches in the round")

	# --- First leg: the first-listed player sets the mark with a goal run.
	var game = await _spawn_game("classic")
	if not game is GameScreen:
		_check(false, "tournament game loaded")
		return
	await _frames(2)
	_check(game._party and game.mode == "champions", "tournament bout uses the modern rules in versus")
	_check(game._goal() == 40, "tournament bout uses the 40-line race goal")
	_check(game.state == "paused" and game._party_handoff, "tournament bout waits on the handoff panel")
	var handoff := _overlay_text(game._overlay)
	_check(handoff.contains("PASS & PLAY TOURNAMENT") and handoff.contains("SEMIFINAL")
		and handoff.contains("VERSUS"), "handoff names the tournament, round and mode")
	_check(handoff.contains(a_name) and handoff.contains("You run first"), "first leg handoff says who runs first")
	_check(handoff.contains("START MY RUN") and handoff.contains("LEAVE TOURNAMENT") and handoff.contains("BRACKET"),
		"tournament handoff offers START MY RUN, LEAVE TOURNAMENT and the bracket")
	var bout_piece: String = game.piece_type
	var bout_queue: Array = game.next_queue.duplicate()
	await _physics_frames(3)
	_check(game.elapsed == 0.0, "tournament clock is frozen during the handoff")
	game._begin_party_turn()
	await _physics_frames(1)
	_check(game.state == "playing" and not game._party_handoff, "START MY RUN begins the tournament leg")
	_check(not game._overlay.visible, "handoff overlay closes when the leg starts")
	game.lines = 40
	game.score = 5000
	game.elapsed = 50.0
	game._win_game()
	await _frames(2)
	_check(PartyManager.leg == 0 and PartyManager.match_history.is_empty(),
		"the first leg sets the mark without deciding the bout")
	_check(int(PartyManager.first_leg_result().get("lines", 0)) == 40, "the first leg result is stored")
	var leg0_text := _overlay_text(game._overlay)
	_check(leg0_text.contains("GOAL REACHED!") and leg0_text.contains("Set the mark for " + b_name),
		"first leg result announces the mark to beat")
	_check(leg0_text.contains("PASS TO " + b_name.to_upper()), "first leg result hands the device to the opponent")
	_check(leg0_text.contains("Next up: " + b_name + " · SEMIFINAL"), "first leg result previews the second leg")
	game.queue_free()
	await _frames(2)
	# --- Second leg: the opponent tops out, the first player advances.
	PartyManager.advance()
	_check(PartyManager.leg == 1 and PartyManager.turn == b_idx and PartyManager.current_player() == b_name,
		"advance moves to the second leg and the opponent")
	game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "second tournament leg loaded")
		return
	await _frames(2)
	_check(game._player_label == b_name and game.state == "paused", "second leg gets its own handoff")
	_check(game.piece_type == bout_piece and game.next_queue == bout_queue,
		"both legs of a bout share the same seeded piece sequence")
	handoff = _overlay_text(game._overlay)
	_check(handoff.contains("Beat the mark — " + a_name) and handoff.contains("GOAL"),
		"second leg handoff shows the mark to beat")
	game._begin_party_turn()
	await _physics_frames(1)
	game.lines = 9
	game.score = 450
	game.elapsed = 20.0
	game._game_over()
	await _frames(2)
	_check(game.state == "over" and PartyManager.match_history.size() == 1,
		"second leg decides the bout and records it")
	_check(bool(PartyManager.tournament_match().get("done", false)),
		"the decided bout carries its winner forward")
	_check(int(PartyManager.match_history.back().get("winner", -1)) == a_idx,
		"the goal run beats the opponent's top-out")
	var leg1_text := _overlay_text(game._overlay)
	_check(leg1_text.contains(a_name.left(18).to_upper() + " WINS THE BOUT!"), "second leg result crowns the bout winner")
	_check(leg1_text.contains("BRACKET") and leg1_text.contains("FINAL: " + bye_name + " vs " + a_name),
		"the post-bout panel shows the updated bracket and next match")
	_check(leg1_text.contains("START NEXT MATCH") and leg1_text.contains("LEAVE TOURNAMENT"),
		"post-bout panel offers the next match or leaving")
	game.queue_free()
	await _frames(2)

	# --- Final: the bye player hosts the semifinal winner and sets a slower mark.
	PartyManager.advance()
	_check(PartyManager.round_index == 1 and PartyManager.leg == 0 and PartyManager.current_player() == bye_name,
		"advance moves on to the final and the bye player")
	_check(PartyManager.tournament_round_name() == "FINAL" and PartyManager.tournament_opponent_name() == a_name,
		"the final pairs the bye player against the semifinal winner")
	game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "final leg loaded")
		return
	await _frames(2)
	handoff = _overlay_text(game._overlay)
	_check(handoff.contains("FINAL") and handoff.contains(bye_name) and handoff.contains(a_name),
		"final handoff names the round and both finalists")
	game._begin_party_turn()
	await _physics_frames(1)
	game.lines = 40
	game.score = 6000
	game.elapsed = 60.0
	game._win_game()
	await _frames(2)
	_check(not PartyManager.tournament_complete() and PartyManager.leg == 0,
		"a first leg in the final does not end the tournament")
	leg0_text = _overlay_text(game._overlay)
	_check(leg0_text.contains("PASS TO " + a_name.to_upper()), "the final hands over to the second finalist")
	game.queue_free()
	await _frames(2)

	PartyManager.advance()
	_check(PartyManager.leg == 1 and PartyManager.current_player() == a_name, "the final second leg belongs to the second finalist")
	game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "final second leg loaded")
		return
	await _frames(2)
	handoff = _overlay_text(game._overlay)
	_check(handoff.contains("Beat the mark — " + bye_name) and handoff.contains("01:00"),
		"the final second leg shows the first finalist's mark and time")
	game._begin_party_turn()
	await _physics_frames(1)
	game.lines = 40
	game.score = 7000
	game.elapsed = 45.0
	game._win_game()
	await _frames(2)
	_check(PartyManager.tournament_complete() and PartyManager.bout_resolved(),
		"the faster goal run completes the tournament")
	_check(PartyManager.champion_index() == a_idx and PartyManager.champion_name() == a_name,
		"the faster finalist is the champion")
	var champ_text := _overlay_text(game._overlay)
	_check(champ_text.contains("TOURNAMENT CHAMPION!") and champ_text.contains(a_name.to_upper() + " WINS!"),
		"champion overlay crowns the winner")
	_check(champ_text.contains("BRACKET") and champ_text.contains("FINAL STANDINGS")
		and champ_text.contains("REMATCH") and champ_text.contains("LEAVE TOURNAMENT"),
		"champion overlay shows the bracket, standings and rematch")
	var table: Array = PartyManager.tournament_standings()
	_check(table.size() == 3 and str(table[0].get("name", "")) == a_name and int(table[0].get("rank", 0)) == 1
		and bool(table[0].get("won", false)), "tournament standings put the champion first")
	_check(int(table[0].get("lines", 0)) == 80, "standings total the champion's lines across runs")
	_check(str(table[1].get("name", "")) == bye_name and str(table[2].get("name", "")) == b_name,
		"finalists rank above first-round exits")
	game.queue_free()
	await _frames(2)

	# Rematch redraws a fresh bracket with the same players.
	PartyManager.reset_results()
	_check(PartyManager.active and PartyManager.tournament and PartyManager.players.size() == 3,
		"rematch keeps the players in tournament mode")
	_check(PartyManager.match_history.is_empty() and not PartyManager.tournament_complete(),
		"rematch clears the previous bracket results")
	_check(PartyManager.bracket_rounds() == 2 and not PartyManager.bracket.is_empty()
		and PartyManager.bracket_lines().size() == 2, "rematch draws a new bracket")
	# A power-up tournament keeps the power-up rules in its bouts.
	PartyManager.start_party("powerup", MatchRules.GOAL, ["Ann", "Bob"], true, 7)
	game = await _spawn_game("champions")
	if game is GameScreen:
		await _frames(2)
		_check(game.mode == "powerup" and game._powerups() and game._goal() == 40,
			"a power-up tournament bout runs the power-up rules at 40 lines")
		var ptext := _overlay_text(game._overlay)
		_check(ptext.contains("PASS & PLAY TOURNAMENT") and ptext.contains("POWER-UP") and ptext.contains("FINAL"),
			"a power-up tournament handoff names the mode and round")
		game.queue_free()
		await _frames(2)

	# A 20-line tournament: the first player tops out and loses the bout at
	# once; the opponent advances without a second run.
	PartyManager.start_party("versus", 20, ["Ann", "Bob"], true, 9)
	_check(PartyManager.goal == 20, "a Pass & Play tournament can run at 20 lines")
	game = await _spawn_game("champions")
	if game is GameScreen:
		await _frames(2)
		_check(game._goal() == 20, "the 20-line tournament bout uses the chosen goal")
		var first20 := PartyManager.current_player()
		var opp20 := PartyManager.tournament_opponent_name()
		game._begin_party_turn()
		await _physics_frames(1)
		game.lines = 12
		game.score = 400
		game.elapsed = 22.0
		game._game_over()
		await _frames(2)
		_check(PartyManager.tournament_complete() and PartyManager.champion_name() == opp20
			and PartyManager.leg == 1 and PartyManager.bout_resolved(),
			"a first-leg top-out hands the bout and the title to the opponent")
		_check(PartyManager.match_history.size() == 1
			and bool(PartyManager.match_history.back().get("skipped", false)),
			"the opponent advances without playing the second run")
		var t20 := _overlay_text(game._overlay)
		_check(t20.contains(opp20.left(18).to_upper() + " WINS!") and t20.contains("TOURNAMENT CHAMPION!")
			and t20.contains(first20 + " — 12 lines") and t20.contains("TOPPED OUT"),
			"the champion panel records the first leg as a top-out")
		_check(t20.contains("through (opponent topped out)"),
			"the skipped second run is shown as a pass through")
		game.queue_free()
		await _frames(2)
	PartyManager.clear()

	for m in Branding.MODES:
		_check(SaveManager.leaderboard_for(m).size() == int(lb_before[m]),
			"tournament runs leave the %s leaderboard untouched" % m)
	_check(int(SaveManager.stats().get("games", 0)) == int(stats_before.get("games", 0)),
		"tournament runs leave lifetime stats untouched")
	_check(SaveManager.achieved_milestones() == ms_before, "tournament runs leave milestones untouched")
	PartyManager.clear()
	_check(not PartyManager.active and not PartyManager.tournament and PartyManager.bracket.is_empty(),
		"clear resets the tournament state")
	SaveManager.data = snapshot
	SaveManager.save()


# ------------------------------------------------------------ LAN contract

func _test_lan_contract() -> void:
	print("\n[lan multiplayer]")
	NetPlay.leave(true)
	_check(NetPlay.lan_available(), "LAN is available on desktop builds")
	_check(NetPlay.PORT == 47800 and NetPlay.DISCOVERY_PORT == 47801, "LAN uses the documented UDP ports")
	_check(NetPlay.PEER_TIMEOUT_LIMIT <= NetPlay.PEER_TIMEOUT_MIN_MS
		and NetPlay.PEER_TIMEOUT_MIN_MS <= NetPlay.PEER_TIMEOUT_MAX_MS
		and NetPlay.PEER_TIMEOUT_MIN_MS >= 15000 and NetPlay.PEER_TIMEOUT_MAX_MS <= 60000,
		"LAN peers tolerate long Wi-Fi or host stalls before ENet times them out")
	var local := NetPlay.local_address()
	_check(local.is_empty() or (local.split(".").size() == 4 and local != "127.0.0.1"
		and not local.contains(":")), "LAN address hint is a non-loopback IPv4 address or empty")

	var packet := NetPlay.make_discovery_packet("Ann's Deck", 3, false)
	var info := NetPlay.parse_discovery_packet(packet)
	_check(str(info.get("name", "")) == "Ann's Deck" and int(info.get("count", 0)) == 3
		and int(info.get("port", 0)) == NetPlay.PORT and not bool(info.get("in_match", true)),
		"discovery packet round-trips")
	_check(NetPlay.parse_discovery_packet("garbage").is_empty(), "garbage discovery packets are ignored")
	_check(NetPlay.parse_discovery_packet("BBGLOBBY|9|Host|2|47800|0").is_empty(),
		"unknown discovery versions are ignored")
	_check(NetPlay.parse_discovery_packet("BBGLOBBY|1|Host|2|0|0").is_empty(),
		"invalid discovery ports are ignored")
	_check(NetPlay.parse_discovery_packet(NetPlay.make_discovery_packet("Host", 9, true)).get("count", 0) == 8,
		"discovery player counts are clamped to the table size")
	_check(NetPlay.parse_discovery_packet(NetPlay.make_discovery_packet("Host", 99, false)).get("count", 0) == 8,
		"discovery player counts clamp at eight")

	NetPlay.discovered.clear()
	_check(NetPlay._parse_beacon(NetPlay.make_discovery_packet("Host", 2, false), "192.168.1.50"),
		"beacon adds a discovered host")
	_check(NetPlay.discovered.has("192.168.1.50")
		and int(NetPlay.discovered["192.168.1.50"]["players"]) == 2,
		"discovered host keeps its player count")
	_check(not NetPlay._parse_beacon(NetPlay.make_discovery_packet("Host", 2, false), "192.168.1.50"),
		"unchanged beacon does not re-emit")
	_check(NetPlay._parse_beacon(NetPlay.make_discovery_packet("Host", 3, false), "192.168.1.50"),
		"changed beacon updates the entry")
	_check(not NetPlay._parse_beacon("nonsense", "192.168.1.51"), "invalid beacon is ignored")
	NetPlay.discovered.clear()

	var clean := NetPlay._sanitize_result({"won": true, "lines": 40, "garbage": 12, "attack": 3})
	_check(not clean.has("garbage") and not clean.has("attack"),
		"result sanitizer has no garbage or attack fields")
	var roster_entry := NetPlay._new_player(2, "Guest", false)
	_check(not roster_entry.has("garbage") and not roster_entry.has("pending_garbage")
		and not roster_entry.has("incoming"), "LAN roster has no garbage fields")

	var events := {"started": 0, "ended": 0, "returned": 0, "lobby": 0, "notice": 0}
	var on_started := func() -> void: events["started"] += 1
	var on_ended := func() -> void: events["ended"] += 1
	var on_returned := func() -> void: events["returned"] += 1
	var on_lobby := func() -> void: events["lobby"] += 1
	var on_notice := func(_text: String, _bad: bool) -> void: events["notice"] += 1
	NetPlay.match_started.connect(on_started)
	NetPlay.match_ended.connect(on_ended)
	NetPlay.returned_to_lobby.connect(on_returned)
	NetPlay.lobby_changed.connect(on_lobby)
	NetPlay.notice.connect(on_notice)

	_check(not NetPlay.join_game("", "Guest") and events["notice"] == 1,
		"joining without an address is refused with a notice")
	_check(NetPlay.host_game("Host", "powerup"), "host_game opens a LAN lobby")
	_check(NetPlay.session_active and NetPlay.is_host and NetPlay.match_mode == "powerup",
		"host owns the lobby and mode")
	_check(NetPlay._keep_awake and not NetPlay._host_peer_has_clients(NetPlay._peer),
		"hosting arms keep-awake and sees no real connected clients in this single-process test")
	_check(NetPlay.players.size() == 1 and NetPlay.order == [1], "host is player 1")
	_check(not NetPlay.is_ready_to_start(), "a lone host cannot start a match")
	_check(not NetPlay.start_match(), "start_match refuses with fewer than 2 players")
	_check(NetPlay._lobby_state().get("mode", "") == "powerup", "lobby state carries the host's mode")

	# Simulate a second player joining: the host roster is the single source of truth.
	NetPlay.order.append(2)
	NetPlay.players[2] = NetPlay._new_player(2, "Guest", false)
	_check(not NetPlay.is_ready_to_start(), "a match waits for every guest to be ready")
	NetPlay.players[2]["ready"] = true
	_check(NetPlay.is_ready_to_start(), "host can start once a guest is ready")
	_check(NetPlay.start_match(), "host starts the match")
	_check(NetPlay.match_running and events["started"] == 1, "match_started fires and the match is running")
	_check(NetPlay.seed_value > 0 and NetPlay.seed_value % 2 == 1, "LAN match picks a shared seed")
	_check(NetPlay.goal == 40, "LAN match goal is 40 lines")
	_check(NetPlay.match_mode == "powerup", "LAN match keeps the host's mode")

	NetPlay.push_progress(12, 1500, false, 4.5)
	_check(int(NetPlay.players[1]["lines"]) == 12 and int(NetPlay.players[1]["score"]) == 1500,
		"progress updates the host roster")
	NetPlay.push_progress(40, 9000, false, 61.0)
	NetPlay.report_finish({"won": true, "lines": 40, "score": 9000, "elapsed": 61.0,
		"garbage": 99, "attack": 5})
	_check(NetPlay.match_over and NetPlay.winner_id == 1 and NetPlay.local_won,
		"first to the goal wins the LAN match")
	_check(events["ended"] == 1, "match_ended fires once")
	_check(NetPlay.final_standings.size() == 2 and int(NetPlay.final_standings[0]["id"]) == 1
		and int(NetPlay.final_standings[0]["rank"]) == 1, "final standings rank the winner first")
	_check(not NetPlay.final_standings[0].has("garbage") and not NetPlay.final_standings[0].has("attack"),
		"finish results drop unknown attack fields")
	NetPlay.push_progress(0, 0, false, 99.0)
	_check(int(NetPlay.players[1]["lines"]) == 40, "progress after the match ends is ignored")

	NetPlay.return_to_lobby()
	_check(not NetPlay.match_running and not NetPlay.match_over and events["returned"] == 1,
		"return_to_lobby resets the match")
	_check(int(NetPlay.players[1]["lines"]) == 0 and bool(NetPlay.players[2]["ready"]),
		"return_to_lobby clears progress and keeps ready guests")
	_check(NetPlay.start_match(), "host can start a rematch from the lobby")
	NetPlay.report_finish({"won": false, "lines": 10, "score": 500, "elapsed": 20.0})
	_check(NetPlay.match_over and NetPlay.winner_id == 2 and not NetPlay.local_won,
		"the last player still running wins when everyone else tops out")
	_check(events["ended"] == 2, "match_ended fires for the second match too")

	# Selectable line goal: host picks 20–50; lobby state, match start and
	# return_to_lobby all carry the host's choice, and bad values fall back.
	NetPlay.return_to_lobby()
	_check(NetPlay.goal == 40 and NetPlay.match_mode == "powerup",
		"return_to_lobby keeps the default goal and host mode")
	NetPlay.leave(true)
	_check(NetPlay.host_game("Host", "versus", false, 20), "host opens a lobby with a 20-line goal")
	_check(NetPlay.goal == 20 and int(NetPlay._lobby_state().get("goal", 0)) == 20,
		"the host's chosen goal is stored and sent in lobby state")
	NetPlay.order.append(2)
	NetPlay.players[2] = NetPlay._new_player(2, "Guest", true)
	_check(NetPlay.start_match() and NetPlay.goal == 20, "the 20-line goal carries into the match")
	NetPlay.report_finish({"won": true, "lines": 20, "score": 2500, "elapsed": 33.0})
	_check(NetPlay.match_over and NetPlay.winner_id == 1 and NetPlay.local_won,
		"reaching the 20-line goal wins the LAN race")
	NetPlay.return_to_lobby()
	_check(not NetPlay.match_running and NetPlay.goal == 20, "return_to_lobby keeps the host's chosen goal")
	NetPlay.leave(true)
	_check(NetPlay.host_game("Host", "versus", true, 35), "host opens a tournament lobby with a 35-line goal")
	_check(NetPlay.goal == 35 and NetPlay.tournament and int(NetPlay._lobby_state().get("goal", 0)) == 35,
		"a tournament lobby carries the host's 35-line goal")
	NetPlay.leave(true)
	_check(NetPlay.host_game("Host", "versus", true, 37) and NetPlay.goal == 40,
		"a goal outside the selectable list falls back to 40 lines")
	NetPlay.leave(true)
	_check(not NetPlay.session_active and NetPlay.goal == 40, "leaving resets the goal to the default")

	NetPlay.leave(true)
	_check(not NetPlay.session_active and NetPlay.players.is_empty(), "leave closes the LAN session")
	_check(not NetPlay._keep_awake and NetPlay._retiring_peers.is_empty(),
		"leaving a session without connected clients clears keep-awake and retires nothing")
	_check(NetPlay.join_game("127.0.0.1:47800", "Guest"), "join_game accepts host:port")
	_check(NetPlay.session_active and not NetPlay.is_host and NetPlay.host_address == "127.0.0.1",
		"join_game stores the host address")
	_check(NetPlay._keep_awake, "joining arms keep-awake for the client too")
	NetPlay.leave(true)
	_check(not NetPlay.session_active and not NetPlay._keep_awake,
		"leaving a pending join closes the client and clears keep-awake")

	# --- Client-side end reasons (no real peer needed: drive the handlers).
	_check(NetPlay._host_closed_reason() == "The host closed the LAN lobby.",
		"host closing an idle lobby says the lobby was closed")
	NetPlay.match_running = true
	_check(NetPlay._host_closed_reason() == "The host ended the LAN match.",
		"host closing a live match says the match was ended")
	NetPlay._reset_match_state()
	var ended_msgs: Array[String] = []
	var on_client_ended := func(reason: String) -> void: ended_msgs.append(reason)
	NetPlay.session_ended.connect(on_client_ended)
	NetPlay.session_active = true
	NetPlay.is_host = false
	NetPlay._on_server_disconnected()
	_check(ended_msgs.size() == 1 and ended_msgs[0].contains("Lost connection to the host")
		and not ended_msgs[0].contains("closed") and not NetPlay.session_active,
		"an abrupt host loss is reported as a lost connection, not a closed lobby")
	NetPlay.session_active = true
	NetPlay.is_host = false
	NetPlay._cli_host_closed("The host ended the LAN match.")
	_check(ended_msgs.size() == 2 and ended_msgs[1] == "The host ended the LAN match."
		and not NetPlay.session_active,
		"a deliberate host close carries its reason to the client")
	NetPlay.session_ended.disconnect(on_client_ended)

	# --- Tournament host flow (single process, simulated peers).
	NetPlay.leave(true)
	_check(NetPlay.host_game("Host", "versus", true), "host_game opens a LAN tournament lobby")
	_check(NetPlay.session_active and NetPlay.is_host and NetPlay.tournament and NetPlay.match_mode == "versus",
		"host owns the lobby, format flag and mode")
	_check(bool(NetPlay._lobby_state().get("tournament", false)), "lobby state carries the tournament format")
	for pid in [2, 3, 4]:
		NetPlay.order.append(pid)
		NetPlay.players[pid] = NetPlay._new_player(pid, "Guest %d" % pid, true)
	_check(NetPlay.is_ready_to_start(), "four ready players can start a LAN tournament")
	var tour_events := {"started": 0, "rounds": [], "ended": 0, "returned": 0}
	var on_tour_started := func() -> void: tour_events["started"] += 1
	var on_tour_round := func(idx: int) -> void: (tour_events["rounds"] as Array).append(idx)
	var on_tour_ended := func() -> void: tour_events["ended"] += 1
	var on_tour_returned := func() -> void: tour_events["returned"] += 1
	NetPlay.match_started.connect(on_tour_started)
	NetPlay.tour_round_started.connect(on_tour_round)
	NetPlay.match_ended.connect(on_tour_ended)
	NetPlay.returned_to_lobby.connect(on_tour_returned)
	_check(NetPlay.start_match(), "host starts the LAN tournament")
	_check(NetPlay.match_running and tour_events["started"] == 1, "LAN tournament start fires match_started")
	_check(NetPlay.tournament and NetPlay.bracket_order.size() == 4
		and (NetPlay.bracket.get("rounds", []) as Array).size() == 2,
		"a four-player LAN tournament builds a two-round bracket")
	_check(NetPlay.tournament_round_name() == "SEMIFINAL", "a four-player LAN tournament opens with the semifinals")
	_check(NetPlay.bracket_lines().size() == 2, "LAN tournament bracket lines render both rounds")
	_check(NetPlay.bracket_names().size() == 4, "LAN tournament names every bracket slot")
	var host_m: Dictionary = NetPlay.tournament_match_for(1)
	_check(bool(host_m.get("playing", false)) and int(host_m.get("opponent", 0)) > 0,
		"the host is playing a semifinal")
	_check(NetPlay.is_player_playing(1) and not NetPlay.is_player_eliminated(1),
		"the host counts as playing and not eliminated")
	_check(NetPlay.player_name_of(1) == "Host" and NetPlay.player_name_of(99) == "",
		"LAN tournament resolves player names")
	NetPlay.push_progress(12, 1500, false, 4.5)
	_check(int(NetPlay.players[1]["lines"]) == 12, "tournament progress updates the host roster")
	NetPlay.report_finish({"won": true, "lines": 40, "score": 9000, "elapsed": 61.0})
	_check(NetPlay.local_finished and not NetPlay.match_over,
		"finishing a bout first does not end the tournament")
	_check(bool(MatchRules.bracket_match(NetPlay.bracket, 0, int(host_m["match"]))["done"]),
		"the goal run wins the bout immediately without waiting for the opponent")
	NetPlay.push_progress(0, 0, false, 99.0)
	_check(int(NetPlay.players[1]["lines"]) == 40, "progress after finishing is ignored in a tournament")
	var opp_pid := int(host_m["opponent"])
	_check(int(MatchRules.bracket_match(NetPlay.bracket, 0, int(host_m["match"]))["winner"])
		== NetPlay.bracket_index_of(1), "the goal run wins the LAN semifinal")
	_check(NetPlay.tour_round == 0 and not NetPlay.match_over and (tour_events["rounds"] as Array).is_empty(),
		"the tournament waits for the other semifinal")
	_check(NetPlay.is_player_eliminated(opp_pid) and not NetPlay.is_player_eliminated(1),
		"the loser is eliminated at once and the host stays alive")
	var other_m: Dictionary = {}
	for mi in range(((NetPlay.bracket["rounds"] as Array)[0] as Array).size()):
		var mm: Dictionary = MatchRules.bracket_match(NetPlay.bracket, 0, mi)
		if mi != int(host_m["match"]) and not bool(mm.get("done", false)):
			other_m = mm
	_check(not other_m.is_empty(), "the other semifinal is still live")
	var other_a := NetPlay.bracket_pid(int(other_m.get("a", -1)))
	var other_b := NetPlay.bracket_pid(int(other_m.get("b", -1)))
	NetPlay._host_apply_finish(other_a, {"won": false, "lines": 6, "score": 200, "elapsed": 14.0})
	_check(NetPlay.tour_round == 1 and NetPlay.tournament_round_name() == "FINAL",
		"a top-out settles the other semifinal at once and the final begins")
	_check(tour_events["rounds"] == [1], "tour_round_started fires for the final")
	_check(int(NetPlay.players[1]["lines"]) == 0 and not bool(NetPlay.players[1]["finished"]),
		"a new round gives every finalist fresh stats")
	var final_m: Dictionary = NetPlay.tournament_match_for(1)
	_check(bool(final_m.get("playing", false)) and int(final_m.get("opponent", 0)) == other_b,
		"the host faces the other semifinal winner in the final")
	_check(NetPlay.is_player_eliminated(other_a) and not NetPlay.is_player_eliminated(other_b),
		"the topping-out semifinalist is out and the opponent advances without reporting")
	NetPlay.report_finish({"won": true, "lines": 40, "score": 11000, "elapsed": 52.0})
	_check(NetPlay.match_over and NetPlay.champion_id == 1 and NetPlay.local_won,
		"winning the final makes the host champion at once")
	_check(NetPlay.champion_name() == "Host", "the LAN champion is named")
	_check(tour_events["ended"] == 1, "match_ended fires once for the tournament")
	_check(NetPlay.final_standings.size() == 4 and int(NetPlay.final_standings[0]["id"]) == 1
		and int(NetPlay.final_standings[0]["rank"]) == 1 and bool(NetPlay.final_standings[0]["won"]),
		"LAN tournament standings rank the champion first")
	_check(NetPlay.final_standings.size() >= 2
		and str(NetPlay.final_standings[1]["name"]) == NetPlay.player_name_of(other_b),
		"the beaten finalist ranks second")
	_check(MatchRules.bracket_is_complete(NetPlay.bracket) and NetPlay.is_player_eliminated(other_b),
		"the finished tournament bracket is complete")
	NetPlay.return_to_lobby()
	_check(not NetPlay.match_running and NetPlay.tournament and NetPlay.bracket.is_empty()
		and NetPlay.bracket_order.is_empty() and NetPlay.champion_id == 0,
		"returning to the lobby keeps the tournament format and drops the bracket")
	_check(int(NetPlay.players[1]["lines"]) == 0 and tour_events["returned"] == 1,
		"returning to the lobby clears tournament stats")
	NetPlay.match_started.disconnect(on_tour_started)
	NetPlay.tour_round_started.disconnect(on_tour_round)
	NetPlay.match_ended.disconnect(on_tour_ended)
	NetPlay.returned_to_lobby.disconnect(on_tour_returned)
	NetPlay.leave(true)
	_check(not NetPlay.session_active, "leaving closes the tournament lobby")

	NetPlay.match_started.disconnect(on_started)
	NetPlay.match_ended.disconnect(on_ended)
	NetPlay.returned_to_lobby.disconnect(on_returned)
	NetPlay.lobby_changed.disconnect(on_lobby)
	NetPlay.notice.disconnect(on_notice)


# ------------------------------------------------- LAN tournament screen

func _test_lan_tournament_screen() -> void:
	print("\n[LAN tournament screen]")
	SaveManager.set_setting("touch_controls", "keyboard")
	var snapshot: Dictionary = SaveManager.data.duplicate(true)
	var stats_before: Dictionary = SaveManager.stats().duplicate(true)
	var lb_before := {}
	for m in Branding.MODES:
		lb_before[m] = SaveManager.leaderboard_for(m).size()
	NetPlay.leave(true)
	PartyManager.clear()

	# --- Host plays through a four-player tournament to the title.
	_check(NetPlay.host_game("Host", "versus", true), "host opens a 4-player LAN tournament")
	for pid in [2, 3, 4]:
		NetPlay.order.append(pid)
		NetPlay.players[pid] = NetPlay._new_player(pid, "Guest %d" % pid, true)
	_check(NetPlay.start_match(), "4-player LAN tournament starts")
	var host_m: Dictionary = NetPlay.tournament_match_for(1)
	_check(not host_m.is_empty() and bool(host_m.get("playing", false)), "the host is in a live semifinal")
	if host_m.is_empty():
		NetPlay.leave(true)
		return
	var game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "LAN tournament game screen loaded")
		NetPlay.leave(true)
		return
	await _frames(2)
	_check(game._lan and not game._party, "LAN game screen runs in LAN mode")
	_check(game.mode == "champions" and game._goal() == 40, "LAN tournament bout uses the 40-line race goal")
	_check(game.state == "playing" and game._lan_overlay_kind == "",
		"a playing host starts the bout without an overlay")
	var top_text := ""
	for label in _all_labels(game):
		if label.text.begins_with("LAN TOURNAMENT"):
			top_text = label.text
	_check(top_text.contains("SEMIFINAL") and top_text.contains("VERSUS") and top_text.contains("Host"),
		"top bar names the tournament round, mode and player")
	_check(game._lan_players_box != null and game._lan_players_box.get_child_count() == 4,
		"LAN panel lists all four tournament players")
	var panel_text := ""
	if game._lan_players_box != null:
		for label in _all_labels(game._lan_players_box):
			panel_text += label.text + "\n"
	_check(panel_text.contains("Host (YOU)") and panel_text.contains("/40"),
		"LAN panel marks the local player and the 40-line goal")

	# Host reaches the goal first: the bout is won at once, the opponent is
	# eliminated without reporting, and the host waits for the other semifinal
	# while watching it live.
	game.lines = 40
	game.score = 8000
	game.elapsed = 55.0
	game._win_game()
	await _frames(2)
	_check(game.state == "won" and NetPlay.local_finished and NetPlay.local_won,
		"the finished host run is reported to the LAN session")
	_check(game._lan_overlay_kind == "waiting", "finishing a bout opens the tournament waiting panel")
	var opp_pid := int(host_m.get("opponent", 0))
	_check(not NetPlay.match_over and NetPlay.tour_round == 0
		and bool(MatchRules.bracket_match(NetPlay.bracket, 0, int(host_m["match"])).get("done", false)),
		"reaching the goal wins the semifinal at once without waiting for the opponent")
	_check(NetPlay.is_player_eliminated(opp_pid)
		and not bool((NetPlay.players[opp_pid] as Dictionary).get("finished", false)),
		"the beaten opponent is eliminated even though they never reported a finish")
	var wait_text := _overlay_text(game._overlay)
	_check(wait_text.contains("BOUT WON") and wait_text.contains("SEMIFINAL") and wait_text.contains("BRACKET"),
		"waiting panel says the bout was won, names the semifinal and shows the bracket")
	_check(wait_text.contains("RETURN TO LOBBY") and wait_text.contains("LEAVE MATCH"),
		"waiting panel offers RETURN TO LOBBY and LEAVE MATCH to the host")

	# The other semifinal is still live: the waiting host watches both boards.
	var other_m: Dictionary = {}
	for mi in range(((NetPlay.bracket["rounds"] as Array)[0] as Array).size()):
		var mm: Dictionary = MatchRules.bracket_match(NetPlay.bracket, 0, mi)
		if mi != int(host_m["match"]) and not bool(mm.get("done", false)):
			other_m = mm
	var other_a := NetPlay.bracket_pid(int(other_m.get("a", -1)))
	var other_b := NetPlay.bracket_pid(int(other_m.get("b", -1)))
	_check(wait_text.contains("LIVE - SEMIFINAL")
		and wait_text.contains(NetPlay.player_name_of(other_a))
		and wait_text.contains(NetPlay.player_name_of(other_b)),
		"waiting host sees the other live semifinal on the overlay")
	_check(not wait_text.contains("WATCH ANOTHER MATCH"),
		"a single live bout needs no watch-another button")
	var cards := _spectator_cards(game._overlay)
	_check(cards.size() == 2 and int(cards[0].peer_id) == other_a and int(cards[1].peer_id) == other_b,
		"the live semifinal is shown as two read-only boards side by side")
	if cards.size() == 2:
		_check(str(cards[0]._stats_label.text).contains("waiting for board"),
			"a spectator board waits for its first snapshot")
		var cells := PackedByteArray()
		cells.resize(NetPlay.SPECTATE_CELLS)
		cells[0] = 3
		cells[NetPlay.SPECTATE_CELLS - 1] = 7
		var snap := {
			"cells": cells, "piece": PackedInt32Array([4, 2, 5, 2, 4, 3, 5, 3]),
			"piece_color": 5, "lines": 12, "score": 3450, "elapsed": 21.0,
		}
		NetPlay._store_spectate(other_a, NetPlay._sanitize_spectate(snap))
		await _frames(2)
		_check(int(cards[0]._rev) == NetPlay.spectate_rev
			and (cards[0]._snapshot.get("cells", PackedByteArray()) as PackedByteArray).size() == NetPlay.SPECTATE_CELLS
			and int(cards[0]._snapshot.get("lines", 0)) == 12
			and str(cards[0]._stats_label.text).contains("12/40 lines")
			and str(cards[0]._stats_label.text).contains("3,450"),
			"a live board snapshot feeds the spectator card with board, lines and score")
		_check(int(cards[1]._rev) == NetPlay.spectate_rev
			and (cards[1]._snapshot as Dictionary).is_empty(),
			"the other spectator board keeps waiting without its own snapshot")

	# The other semifinal is decided the moment one player reaches the goal:
	# the beaten player never reports, yet the final starts and reloads the host.
	NetPlay._host_apply_finish(other_b, {"won": true, "lines": 40, "score": 7000, "elapsed": 44.0})
	await _frames(2)
	_check(NetPlay.tour_round == 1 and NetPlay.tournament_round_name() == "FINAL",
		"a goal in the other semifinal decides the finalists without waiting for the opponent")
	_check(NetPlay.is_player_eliminated(other_a) and NetPlay.is_player_eliminated(opp_pid),
		"both beaten semifinalists are out")
	_check(game._lan_reloading and game._lan_ended and not game._overlay.visible,
		"a playing host reloads the game scene for the final")
	_check(int(NetPlay.players[1]["lines"]) == 0, "the final starts with fresh stats")
	game.queue_free()
	await _frames(2)

	game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "LAN final game screen loaded")
		NetPlay.leave(true)
		return
	await _frames(2)
	_check(game._lan and game.state == "playing" and game._lan_overlay_kind == "",
		"the reloaded final starts a fresh run straight away")
	top_text = ""
	for label in _all_labels(game):
		if label.text.begins_with("LAN TOURNAMENT"):
			top_text = label.text
	_check(top_text.contains("FINAL") and top_text.contains("Host"), "the reloaded top bar names the final and host")
	var final_m: Dictionary = NetPlay.tournament_match_for(1)
	_check(int(final_m.get("opponent", 0)) == other_b, "the final opponent is the other semifinal winner")

	# Host reaches the goal in the final: the tournament ends at once with the
	# champion overlay, even though the other finalist never reported.
	game.lines = 40
	game.score = 12000
	game.elapsed = 50.0
	game._win_game()
	await _frames(2)
	_check(NetPlay.match_over and NetPlay.champion_id == 1 and NetPlay.local_won,
		"reaching the goal in the final ends the tournament at once")
	_check(NetPlay.is_player_eliminated(other_b), "the beaten finalist is eliminated without reporting")
	_check(game._lan_overlay_kind == "final" and game._lan_ended, "the tournament ends on the final overlay")
	var final_text := _overlay_text(game._overlay)
	_check(final_text.contains("TOURNAMENT CHAMPION!") and final_text.contains("last player standing"),
		"host champion overlay crowns the local player")
	_check(final_text.contains("FINAL") and final_text.contains("BRACKET")
		and final_text.contains("FINAL STANDINGS"), "champion overlay shows the bracket and final standings")
	_check(final_text.contains("BACK TO LOBBY") and not final_text.contains("LEAVE MATCH"),
		"host champion overlay offers BACK TO LOBBY")
	_check(NetPlay.final_standings.size() == 4 and str(NetPlay.final_standings[0]["name"]) == "Host",
		"final standings list all four players with the host first")
	panel_text = ""
	for label in _all_labels(game._lan_players_box):
		panel_text += label.text + "\n"
	_check(panel_text.contains("CHAMP") and panel_text.contains("OUT"),
		"LAN panel marks the champion and eliminated players")
	game._lan_back_to_lobby()
	await _frames(2)
	_check(not NetPlay.match_running and NetPlay.tournament and NetPlay.bracket.is_empty(),
		"BACK TO LOBBY returns to the tournament lobby with the format kept")
	_check(not game._overlay.visible, "the final overlay closes on the way back to the lobby")
	game.queue_free()
	await _frames(2)
	NetPlay.leave(true)

	# --- A device that is not playing waits on the tournament panel.
	_check(NetPlay.host_game("Host", "versus", true), "host opens a 3-player LAN tournament")
	for pid in [2, 3]:
		NetPlay.order.append(pid)
		NetPlay.players[pid] = NetPlay._new_player(pid, "Guest %d" % pid, true)
	_check(NetPlay.start_match(), "3-player LAN tournament starts")
	var first_info: Dictionary = NetPlay.tournament_match_for(1)
	if bool(first_info.get("bye", false)):
		# The host drew the first-round bye: the board stays frozen.
		game = await _spawn_game("champions")
		if game is GameScreen:
			await _frames(2)
			_check(game.state == "paused" and game._lan_overlay_kind == "waiting",
				"a bye host waits with the board frozen")
			var bye_text := _overlay_text(game._overlay)
			_check(bye_text.contains("BYE — THROUGH!") and bye_text.contains("SEMIFINAL")
				and bye_text.contains("BRACKET"), "bye panel explains the bye and shows the bracket")
			_check(not NetPlay.is_player_playing(1), "the bye host is not playing this round")
			game.queue_free()
			await _frames(2)
		else:
			_check(false, "bye host game screen loaded")
	else:
		# The host plays the only live bout and is still mid-run when the
		# opponent reaches the goal: the bout is lost at once, the run stops
		# and the host waits as eliminated for the final.
		game = await _spawn_game("champions")
		if game is GameScreen:
			await _frames(2)
			_check(game.state == "playing", "a playing host starts the only live bout")
			game.lines = 5
			game.score = 100
			game.elapsed = 12.0
			var opp2 := int(first_info.get("opponent", 0))
			NetPlay._host_apply_finish(opp2, {"won": true, "lines": 40, "score": 5000, "elapsed": 40.0})
			await _frames(2)
			_check(NetPlay.tour_round == 1 and not NetPlay.is_player_playing(1),
				"the opponent's goal ends the bout at once and the beaten host is not playing the final")
			_check(game.state != "playing",
				"the beaten host's run is stopped the moment the bout is lost")
			_check(game._lan_overlay_kind == "waiting" and not game._lan_reloading,
				"the beaten host waits on the tournament panel instead of reloading")
			var elim_text := _overlay_text(game._overlay)
			_check(elim_text.contains("ELIMINATED") and elim_text.contains("Knocked out in the SEMIFINAL"),
				"eliminated panel explains the knockout")
			_check(elim_text.contains("BRACKET") and elim_text.contains("LEAVE MATCH")
				and elim_text.contains("RETURN TO LOBBY"),
				"eliminated panel shows the bracket, RETURN TO LOBBY and LEAVE MATCH")
			game.queue_free()
			await _frames(2)
		else:
			_check(false, "eliminated host game screen loaded")
	NetPlay.leave(true)

	# --- Mid-round knockout: the host is still playing when the opponent
	# reaches the goal and the other semifinal is still running. The run must
	# stop behind the eliminated panel, which watches the surviving bout.
	_check(NetPlay.host_game("Host", "versus", true), "host opens a 4-player LAN tournament for the mid-round test")
	for pid in [2, 3, 4]:
		NetPlay.order.append(pid)
		NetPlay.players[pid] = NetPlay._new_player(pid, "Guest %d" % pid, true)
	_check(NetPlay.start_match(), "the mid-round 4-player LAN tournament starts")
	var mid_m: Dictionary = NetPlay.tournament_match_for(1)
	game = await _spawn_game("champions")
	if game is GameScreen:
		await _frames(2)
		_check(game.state == "playing" and game._lan_overlay_kind == "",
			"the host starts the mid-round tournament bout")
		game.lines = 7
		game.score = 350
		game.elapsed = 14.0
		var opp3 := int(mid_m.get("opponent", 0))
		NetPlay._host_apply_finish(opp3, {"won": true, "lines": 40, "score": 9000, "elapsed": 41.0})
		await _frames(2)
		_check(not NetPlay.match_over and NetPlay.tour_round == 0 and NetPlay.is_player_eliminated(1),
			"the opponent's goal eliminates the still-playing host mid-round")
		_check(game.state == "over", "the still-playing host's run stops when the bout is lost")
		_check(game._lan_overlay_kind == "waiting", "the eliminated host is shown the waiting panel")
		var mid_text := _overlay_text(game._overlay)
		_check(mid_text.contains("ELIMINATED")
			and mid_text.contains("%s won the SEMIFINAL bout." % NetPlay.player_name_of(opp3)),
			"eliminated panel names the opponent who reached the goal")
		_check(mid_text.contains("LIVE - SEMIFINAL") and _spectator_cards(game._overlay).size() == 2,
			"the eliminated host can watch the other live semifinal")
		_check(mid_text.contains("BRACKET") and mid_text.contains("LEAVE MATCH"),
			"eliminated host keeps the bracket and LEAVE MATCH")
		# The surviving semifinal ends: the final starts, the eliminated host
		# stays on the tournament panel (no reload) and is not playing.
		var live_mid: Dictionary = {}
		for mi in range(((NetPlay.bracket["rounds"] as Array)[0] as Array).size()):
			var mm2: Dictionary = MatchRules.bracket_match(NetPlay.bracket, 0, mi)
			if not bool(mm2.get("done", false)):
				live_mid = mm2
		var mid_a := NetPlay.bracket_pid(int(live_mid.get("a", -1)))
		var mid_b := NetPlay.bracket_pid(int(live_mid.get("b", -1)))
		NetPlay._host_apply_finish(mid_b, {"won": true, "lines": 40, "score": 6000, "elapsed": 39.0})
		await _frames(2)
		_check(NetPlay.tour_round == 1 and NetPlay.tournament_round_name() == "FINAL"
			and not NetPlay.is_player_playing(1),
			"the next round starts without the eliminated host")
		_check(NetPlay.is_player_eliminated(1) and NetPlay.is_player_eliminated(mid_a)
			and not NetPlay.is_player_eliminated(opp3) and not NetPlay.is_player_eliminated(mid_b),
			"the eliminated host and beaten semifinalist stay out while both winners reach the final")
		_check(not game._lan_reloading and game._lan_overlay_kind == "waiting" and game.state == "over",
			"the eliminated host is not reloaded into the final")
		mid_text = _overlay_text(game._overlay)
		_check(mid_text.contains("ELIMINATED") and mid_text.contains("Knocked out in the SEMIFINAL")
			and mid_text.contains("LIVE - FINAL"),
			"the eliminated host waits for the final and can watch it live")
		game.queue_free()
		await _frames(2)
		# Walkover mid-round: the host is still playing when the opponent
		# leaves; the run is parked as a win and the host waits for the final.
		NetPlay.leave(true)
		_check(NetPlay.host_game("Host", "versus", true), "host opens a 4-player LAN tournament for the walkover test")
		for pid in [2, 3, 4]:
			NetPlay.order.append(pid)
			NetPlay.players[pid] = NetPlay._new_player(pid, "Guest %d" % pid, true)
		_check(NetPlay.start_match(), "the walkover 4-player LAN tournament starts")
		var walk_m: Dictionary = NetPlay.tournament_match_for(1)
		game = await _spawn_game("champions")
		if game is GameScreen:
			await _frames(2)
			game.lines = 3
			game.score = 90
			game.elapsed = 8.0
			_check(game.state == "playing", "the host is mid-run before the walkover")
			var quitter := int(walk_m.get("opponent", 0))
			NetPlay._host_remove_peer(quitter)
			await _frames(2)
			_check(NetPlay.tour_round == 0 and not NetPlay.match_over
				and not NetPlay.is_player_eliminated(1) and not NetPlay.is_player_playing(1),
				"the opponent leaving mid-round advances the still-playing host by walkover")
			_check(game.state == "paused" and game._lan_overlay_kind == "waiting",
				"the host's walkover run is parked on the waiting panel")
			var walk_text := _overlay_text(game._overlay)
			_check(walk_text.contains("BOUT WON") and walk_text.contains("LIVE - SEMIFINAL"),
				"walkover panel says the bout was won and shows the other live semifinal")
			game.queue_free()
			await _frames(2)
		else:
			_check(false, "walkover host game screen loaded")
	NetPlay.leave(true)
	for m in Branding.MODES:
		_check(SaveManager.leaderboard_for(m).size() == int(lb_before[m]),
			"LAN tournament runs leave the %s leaderboard untouched" % m)
	_check(int(SaveManager.stats().get("games", 0)) == int(stats_before.get("games", 0)),
		"LAN tournament runs leave lifetime stats untouched")
	SaveManager.data = snapshot
	SaveManager.save()


# -------------------------------------------------------- LAN host controls

## Host pause/waiting panels never close the LAN session by accident: leaving
## asks first and offers returning everyone to the lobby, which keeps every
## player connected so a late player can still join.
func _test_lan_host_controls() -> void:
	print("\n[LAN host controls]")
	SaveManager.set_setting("touch_controls", "keyboard")
	NetPlay.leave(true)
	PartyManager.clear()
	_check(NetPlay.host_game("Host", "versus", false), "host opens a LAN race for the controls test")
	for pid in [2, 3]:
		NetPlay.order.append(pid)
		NetPlay.players[pid] = NetPlay._new_player(pid, "Guest %d" % pid, true)
	_check(NetPlay.start_match(), "LAN race starts for the controls test")
	var game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "LAN host controls game screen loaded")
		NetPlay.leave(true)
		return
	await _frames(2)

	# Pause menu: RETURN TO LOBBY is offered and LEAVE MATCH asks first.
	game._toggle_pause()
	await _frames(2)
	var text := _overlay_text(game._overlay)
	_check(game.state == "paused" and text.contains("RESUME") and text.contains("RETURN TO LOBBY")
		and text.contains("LEAVE MATCH"),
		"host pause menu offers RESUME, RETURN TO LOBBY and LEAVE MATCH")
	_check(_press_overlay_button(game._overlay, "LEAVE MATCH"), "host pause menu LEAVE MATCH can be pressed")
	await _frames(1)
	text = _overlay_text(game._overlay)
	_check(game._lan_overlay_kind == "confirm" and text.contains("LEAVE THE LAN GAME?")
		and text.contains("closes the LAN game") and text.contains("RETURN TO LOBBY")
		and text.contains("LEAVE & CLOSE LAN GAME") and text.contains("CANCEL"),
		"host LEAVE MATCH asks first and offers returning everyone to the lobby")
	_check(NetPlay.session_active and NetPlay.match_running,
		"opening the host confirmation changes nothing yet")
	_check(_press_overlay_button(game._overlay, "CANCEL"), "host leave confirmation has CANCEL")
	await _frames(1)
	text = _overlay_text(game._overlay)
	_check(game._lan_overlay_kind == "" and game.state == "paused"
		and text.contains("RESUME") and text.contains("LEAVE MATCH"),
		"CANCEL on the host leave confirmation returns to the pause menu")

	# RETURN TO LOBBY confirmation keeps the session when accepted.
	_check(_press_overlay_button(game._overlay, "RETURN TO LOBBY"), "pause menu has RETURN TO LOBBY")
	await _frames(1)
	text = _overlay_text(game._overlay)
	_check(text.contains("RETURN EVERYONE TO THE LOBBY?") and text.contains("keeps all players connected")
		and not text.contains("LEAVE & CLOSE LAN GAME") and text.contains("CANCEL"),
		"RETURN TO LOBBY explains it keeps players connected and asks first")
	_check(_press_overlay_button(game._overlay, "CANCEL"), "return-to-lobby confirmation has CANCEL")
	await _frames(1)
	_check(game._lan_overlay_kind == "" and _overlay_text(game._overlay).contains("RESUME"),
		"CANCEL returns to the pause menu from the lobby confirmation")
	_press_overlay_button(game._overlay, "RETURN TO LOBBY")
	await _frames(1)
	_press_overlay_button(game._overlay, "RETURN TO LOBBY")
	await _frames(2)
	_check(NetPlay.session_active and not NetPlay.match_running and not NetPlay.match_over
		and NetPlay.players.size() == 3 and game._lan_ended and not game._overlay.visible,
		"confirming RETURN TO LOBBY keeps the session and all players, ends the match and clears the overlay")
	game.queue_free()
	await _frames(2)

	# Waiting panel after the host tops out: both buttons ask before acting.
	_check(NetPlay.start_match(), "host can start another race from the kept lobby")
	game = await _spawn_game("champions")
	if not game is GameScreen:
		_check(false, "LAN waiting-panel host screen loaded")
		NetPlay.leave(true)
		return
	await _frames(2)
	game.lines = 7
	game.score = 350
	game.elapsed = 18.0
	game._game_over()
	await _frames(2)
	text = _overlay_text(game._overlay)
	_check(game._lan_overlay_kind == "waiting" and game.state == "over"
		and text.contains("TOPPED OUT") and text.contains("RETURN TO LOBBY") and text.contains("LEAVE MATCH"),
		"host waiting panel after topping out offers RETURN TO LOBBY and LEAVE MATCH")
	_press_overlay_button(game._overlay, "LEAVE MATCH")
	await _frames(1)
	text = _overlay_text(game._overlay)
	_check(game._lan_overlay_kind == "confirm" and text.contains("LEAVE THE LAN GAME?")
		and text.contains("LEAVE & CLOSE LAN GAME"), "host LEAVE MATCH on the waiting panel asks first too")
	_press_overlay_button(game._overlay, "CANCEL")
	await _frames(1)
	text = _overlay_text(game._overlay)
	_check(game._lan_overlay_kind == "waiting" and text.contains("TOPPED OUT")
		and text.contains("RETURN TO LOBBY"), "CANCEL restores the waiting panel")
	_press_overlay_button(game._overlay, "RETURN TO LOBBY")
	await _frames(1)
	text = _overlay_text(game._overlay)
	_check(game._lan_overlay_kind == "confirm" and text.contains("RETURN EVERYONE TO THE LOBBY?"),
		"waiting panel RETURN TO LOBBY opens its confirmation")
	_press_overlay_button(game._overlay, "RETURN TO LOBBY")
	await _frames(2)
	_check(NetPlay.session_active and not NetPlay.match_running and NetPlay.players.size() == 3
		and int(NetPlay.players[1]["lines"]) == 0 and game._lan_ended and not game._overlay.visible,
		"returns to the lobby with a clean roster for the next match or a late player")
	game.queue_free()
	await _frames(2)
	NetPlay.leave(true)


# -------------------------------------------------------- multiplayer lobby

func _test_multiplayer_lobby() -> void:
	print("\n[multiplayer lobby]")
	SaveManager.set_setting("touch_controls", "keyboard")
	var snapshot: Dictionary = SaveManager.data.duplicate(true)
	SaveManager.set_player_name("Lobby Tester")
	NetPlay.leave(true)
	var scene: PackedScene = load("res://scenes/multiplayer.tscn")
	_check(scene != null, "multiplayer scene loads")
	if scene == null:
		return
	var lobby = scene.instantiate()
	add_child(lobby)
	await _frames(3)
	_check(lobby.get("content") != null and lobby.get("content").get_child_count() > 0,
		"multiplayer lobby builds its content")
	var buttons := {}
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("PASS & PLAY"), "lobby has a Pass & Play tab")
	var lan_tab_found := false
	for label in buttons.keys():
		if label.begins_with("LAN") and label.contains("SAME WI-FI"):
			lan_tab_found = true
	_check(lan_tab_found, "lobby has a LAN tab on desktop")
	_check(buttons.has("VERSUS") and buttons.has("POWER-UP"), "lobby offers Versus and Power-Up modes")
	_check(buttons.has("RACE") and buttons.has("TOURNAMENT"), "lobby offers Race and Tournament formats")
	_check(buttons.has("START PASS & PLAY"), "lobby has a start button for Pass & Play")
	var all_count_buttons := true
	for n in [2, 3, 4, 5, 6, 7, 8]:
		if not buttons.has(str(n)):
			all_count_buttons = false
	_check(all_count_buttons, "lobby has a player-count button for 2 through 8 players")
	var lobby_sub := ""
	for label in _all_labels(lobby):
		if label.text.contains("2–8 players") and label.text.contains("no garbage attacks"):
			lobby_sub = label.text
	_check(lobby._screen_title() == "MULTIPLAYER · 2–8 PLAYERS", "lobby screen title announces 2–8 players")
	_check(not lobby_sub.is_empty(), "lobby tagline says 2–8 players, 40 lines and no garbage")
	_check(lobby_sub.contains("first to 40 lines"), "lobby tagline starts on the default 40-line goal")
	var all_goals := true
	for g in MatchRules.GOALS:
		if not buttons.has(str(g)):
			all_goals = false
	_check(all_goals, "Pass & Play offers a button for every selectable line goal (20–50)")
	lobby._set_goal(20)
	await _frames(2)
	_check(int(lobby.get("_goal")) == 20, "choosing 20 lines updates the lobby goal")
	var goal_rules: Label = lobby.get("_mode_rules_label")
	var sub_after := ""
	for label in _all_labels(lobby):
		if label.text.contains("2–8 players") and label.text.contains("no garbage attacks"):
			sub_after = label.text
	_check(sub_after.contains("first to 20 lines"), "lobby tagline follows the chosen goal")
	_check(goal_rules != null and goal_rules.text.contains("First to 20 lines")
		and goal_rules.text.contains("top out and you lose"),
		"Pass & Play rules follow the chosen goal and top-out-loses rule")
	lobby._set_goal(37)
	await _frames(2)
	_check(int(lobby.get("_goal")) == 40, "an invalid goal pick falls back to 40 lines")
	var fields := lobby.find_children("*", "LineEdit", true, false)
	_check(fields.size() == 2, "Pass & Play starts with two name fields")
	_check(fields.size() >= 1 and (fields[0] as LineEdit).text == "Lobby Tester",
		"first name field is prefilled with the saved player name")
	lobby._set_party_count(8)
	await _frames(2)
	fields = lobby.find_children("*", "LineEdit", true, false)
	_check(fields.size() == 8, "choosing 8 players shows eight name fields")
	_check(lobby.get("_party_names") != null and (lobby.get("_party_names") as Array).size() == 8,
		"the lobby stores eight Pass & Play name slots")
	lobby._set_party_count(4)
	await _frames(2)
	fields = lobby.find_children("*", "LineEdit", true, false)
	_check(fields.size() == 4, "choosing 4 players shows four name fields")
	lobby._set_match_mode("powerup")
	await _frames(2)
	_check(str(lobby.get("_match_mode")) == "powerup", "lobby switches to Power-Up mode")
	var rules_label: Label = lobby.get("_mode_rules_label")
	_check(rules_label != null and rules_label.text.contains("power-up"),
		"Power-Up rules text is shown")
	lobby._set_match_format(true)
	await _frames(2)
	_check(bool(lobby.get("_tournament_mode")), "lobby switches to Tournament format")
	rules_label = lobby.get("_mode_rules_label")
	_check(rules_label != null and rules_label.text.contains("Single-elimination knockout")
		and rules_label.text.contains("2–8 players") and rules_label.text.contains("power-up"),
		"Tournament rules text covers the bracket and keeps the Power-Up mode rules")
	buttons.clear()
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("START TOURNAMENT") and not buttons.has("START PASS & PLAY"),
		"Tournament format renames the start button to START TOURNAMENT")
	lobby._set_match_format(false)
	await _frames(2)
	_check(not bool(lobby.get("_tournament_mode")), "lobby switches back to Race format")
	lobby._set_match_mode("versus")
	await _frames(2)
	_check(str(lobby.get("_match_mode")) == "versus", "lobby switches back to Versus mode")

	lobby._set_tab("lan")
	await _frames(3)
	buttons.clear()
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("HOST GAME") and buttons.has("JOIN GAME"), "LAN tab has host and join cards")
	_check(buttons.has("VERSUS") and buttons.has("POWER-UP"), "LAN host card offers both modes")
	_check(buttons.has("RACE") and buttons.has("TOURNAMENT"), "LAN host card offers Race and Tournament formats")
	var lan_goals := true
	for g in MatchRules.GOALS:
		if not buttons.has(str(g)):
			lan_goals = false
	_check(lan_goals, "LAN host card offers every selectable line goal (20–50)")
	var lan_tab_text := ""
	for label in _all_labels(lobby):
		lan_tab_text += label.text + "\n"
	_check(lan_tab_text.contains("up to 8 players"), "LAN tab note mentions up to 8 players")
	lobby._set_goal(30)
	await _frames(2)
	lan_tab_text = ""
	for label in _all_labels(lobby):
		lan_tab_text += label.text + "\n"
	_check(int(lobby.get("_goal")) == 30 and lan_tab_text.contains("First to 30 lines"),
		"LAN host card rules follow the chosen 30-line goal")
	# Host the LAN lobby in Tournament + Power-Up format.
	lobby._set_match_format(true)
	await _frames(2)
	lobby._set_match_mode("powerup")
	await _frames(2)

	lobby._host_lan()
	await _frames(3)
	_check(NetPlay.session_active and NetPlay.is_host, "HOST GAME opens a LAN lobby")
	_check(NetPlay.tournament and NetPlay.match_mode == "powerup" and NetPlay.goal == 30,
		"HOST GAME carries the chosen Tournament, Power-Up format and 30-line goal")
	buttons.clear()
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("START MATCH") and buttons.has("LEAVE LOBBY"),
		"connected lobby shows START MATCH and LEAVE LOBBY")
	_check(buttons.has("RACE") and buttons.has("TOURNAMENT"),
		"connected host lobby keeps the Race and Tournament toggles")
	_check(buttons.has("START MATCH") and (buttons["START MATCH"] as Button).disabled,
		"START MATCH is disabled with one player")
	var lobby_text := ""
	for label in _all_labels(lobby):
		lobby_text += label.text + "\n"
	_check(lobby_text.contains("Lobby Tester") and lobby_text.contains("HOST"),
		"lobby roster lists the host")
	_check(lobby_text.contains("1 / 8 players"), "lobby shows the player count out of eight")
	_check(lobby_text.contains("UDP") and (lobby_text.contains("Join address")
		or lobby_text.contains("Join port")), "host lobby shows the join address or UDP port")
	_check(lobby_text.contains("First to 30 lines"), "connected host lobby shows the chosen 30-line goal")
	_check(buttons.has("50") and buttons.has("20"), "connected host lobby keeps the goal buttons")

	NetPlay.order.append(2)
	NetPlay.players[2] = NetPlay._new_player(2, "Guest", false)
	NetPlay._host_lobby_changed()
	await _frames(3)
	buttons.clear()
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("START MATCH") and (buttons["START MATCH"] as Button).disabled,
		"START MATCH waits for the guest to be ready")
	NetPlay.players[2]["ready"] = true
	NetPlay._host_lobby_changed()
	await _frames(3)
	buttons.clear()
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("START MATCH") and not (buttons["START MATCH"] as Button).disabled,
		"START MATCH enables once the guest is ready")
	lobby._set_match_mode("versus")
	await _frames(2)
	_check(NetPlay.match_mode == "versus", "host mode change updates the LAN session")
	lobby._set_match_mode("powerup")
	await _frames(2)
	_check(NetPlay.match_mode == "powerup", "host mode change back to Power-Up updates the LAN session")
	lobby._set_match_format(false)
	await _frames(2)
	_check(not NetPlay.tournament and not bool(lobby.get("_tournament_mode")),
		"host format change to Race updates the LAN session")
	lobby._set_match_format(true)
	await _frames(2)
	_check(NetPlay.tournament and bool(lobby.get("_tournament_mode")),
		"host format change to Tournament updates the LAN session")
	lobby._set_goal(50)
	await _frames(3)
	_check(NetPlay.goal == 50 and int(lobby.get("_goal")) == 50
		and int(NetPlay._lobby_state().get("goal", 0)) == 50,
		"host goal change updates the LAN session and lobby state")
	var lobby_text50 := ""
	for label in _all_labels(lobby):
		lobby_text50 += label.text + "\n"
	_check(lobby_text50.contains("First to 50 lines") and lobby_text50.contains("first to 50 lines"),
		"connected host lobby follows the new 50-line goal")
	lobby._leave_lan()
	await _frames(3)
	_check(not NetPlay.session_active, "LEAVE LOBBY closes the LAN session")
	buttons.clear()
	for b in lobby.find_children("*", "Button", true, false):
		if b is Button:
			buttons[str(b.text)] = b
	_check(buttons.has("HOST GAME") and buttons.has("JOIN GAME"),
		"leaving returns to the host/join cards")
	# Connected client view: the host's goal is shown and cannot be changed.
	NetPlay.session_active = true
	NetPlay.is_host = false
	NetPlay.match_mode = "versus"
	NetPlay.tournament = true
	NetPlay.goal = 25
	NetPlay.players = {1: NetPlay._new_player(1, "Host", true), 2: NetPlay._new_player(2, "Lobby Tester", false)}
	NetPlay.order = [1, 2]
	lobby._on_lobby_changed()
	await _frames(2)
	var client_text := ""
	for label in _all_labels(lobby):
		client_text += label.text + "\n"
	_check(client_text.contains("LAN LOBBY — CONNECTED")
		and client_text.contains("Mode: VERSUS  ·  Format: Tournament  ·  Goal: 25 lines (chosen by the host)"),
		"a connected client sees the host's mode, format and line goal")
	_check(client_text.contains("First to 25 lines"), "client lobby intro follows the host's goal")
	NetPlay.leave(true)
	lobby.queue_free()
	await _frames(2)
	NetPlay.leave(true)
	SaveManager.data = snapshot
	SaveManager.save()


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
		"error_detail": Updater.error_detail,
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
		"_used_proxy": Updater._used_proxy,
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

	# Error classification: server-side failures keep their HTTP code, while
	# transport failures get a plain-language explanation.
	_check(Updater._http_status_problem(403).to_lower().contains("rate-limiting"), "HTTP 403 explains the GitHub rate limit")
	_check(Updater._http_status_problem(429).to_lower().contains("rate-limiting"), "HTTP 429 explains the GitHub rate limit")
	_check(Updater._http_status_problem(404).to_lower().contains("no published release"), "HTTP 404 explains that no release exists")
	_check(Updater._http_status_problem(503).contains("HTTP 503"), "other HTTP failures keep their status code")
	var detected_proxy := Updater._detect_proxy()
	_check(detected_proxy.is_empty() or (not str(detected_proxy.get("host", "")).is_empty() and int(detected_proxy.get("port", 0)) > 0),
		"system proxy detection returns either nothing or a valid host and port")

	# Web-feed fallback data fills the same fields as the REST API path.
	Updater.latest_version = "1.2.3"
	_check(not Updater._apply_release("", "notes", "https://example.invalid", []).is_empty(), "release without a tag is rejected")
	_check(Updater.latest_version == "1.2.3", "rejected release does not overwrite the offered version")
	var feed_xml := "<entry><id>tag:github.com,2008:Repository/1/v9.0.0</id>"
	feed_xml += "<link rel=\"alternate\" href=\"https://github.com/o/r/releases/tag/v9.0.0\"/>"
	feed_xml += "<content type=\"html\">&lt;p&gt;Shiny&lt;/p&gt;</content></entry>"
	var feed_html := "<ul><li class=\"Box-row\"><a href=\"/o/r/releases/download/v9.0.0/blockblockgo-9.0.0-windows.zip\">zip</a>"
	feed_html += "<span>sha256:" + "a".repeat(64) + "</span></li>"
	feed_html += "<li class=\"Box-row\"><a href=\"/o/r/releases/download/v9.0.0/blockblockgo-9.0.0.apk\">apk</a>"
	feed_html += "<span>sha256:" + "b".repeat(64) + "</span></li></ul>"
	var parsed_feed := UpdateFeed.parse_atom(feed_xml)
	_check(Updater._apply_release(str(parsed_feed.get("tag", "")), str(parsed_feed.get("notes", "")),
		str(parsed_feed.get("url", "")), UpdateFeed.parse_expanded_assets(feed_html)).is_empty(),
		"web fallback release data is accepted")
	_check(Updater.latest_version == "9.0.0" and Updater.release_notes == "Shiny", "web fallback fills version and notes")
	_check(Updater.asset_name == "blockblockgo-9.0.0-windows.zip", "web fallback chooses the platform package")
	_check(Updater.asset_digest.begins_with("sha256:"), "web fallback carries the published checksum")
	_check(Updater.asset_size == 0, "web fallback leaves the unknown package size at zero")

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

	# Fallback releases do not carry a package size; the dialog must still offer
	# the one-press update without an awkward "(update)" suffix.
	Updater.asset_size = 0
	Updater.state_changed.emit()
	await _frames(1)
	_check(primary.text == "UPDATE NOW" and not primary.disabled, "fallback update with unknown size still offers one-press UPDATE NOW")

	# A transport failure must explain itself instead of showing "HTTP 0".
	Updater.state = Updater.State.ERROR
	Updater.error_text = UpdateFeed.transport_summary(HTTPRequest.RESULT_CANT_CONNECT)
	Updater.error_detail = "No connection could be made to GitHub.\nTechnical details: api.github.com: could not connect (result 2)"
	Updater.state_changed.emit()
	await _frames(1)
	_check(menu.get("_update_title").text == "UPDATE FAILED", "network failure switches the dialog title to UPDATE FAILED")
	var error_status: String = menu.get("_update_status").text
	_check(error_status.contains("Couldn't connect to GitHub") and not error_status.contains("HTTP 0"), "network failure shows a plain-language reason instead of HTTP 0")
	_check(error_status.contains("Technical details: api.github.com: could not connect (result 2)"), "dialog shows the transport diagnostic under the reason")
	_check(menu.get("_update_note").text == Updater.error_text, "footer keeps the short error summary")
	_check(primary.text == "TRY AGAIN" and not primary.disabled, "failed check offers TRY AGAIN")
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
