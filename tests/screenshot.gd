extends Node

## Visual QA helper (not part of the game). Boots each screen, lets it render
## for a moment and saves PNGs to user:// so the layout can be inspected.
##
## Run with a real window (no --headless):
##   godot --path <project> res://tests/screenshot.tscn

const SHOTS := [
	["res://scenes/main_menu.tscn", "shot_menu.png"],
	["res://scenes/multiplayer.tscn", "shot_multiplayer.png"],
	["res://scenes/game.tscn", "shot_game.png"],
	["res://scenes/leaderboards.tscn", "shot_leaderboards.png"],
	["res://scenes/profile.tscn", "shot_profile.png"],
	["res://scenes/milestones.tscn", "shot_milestones.png"],
	["res://scenes/statistics.tscn", "shot_statistics.png"],
	["res://scenes/settings.tscn", "shot_settings.png"],
	["res://scenes/credits.tscn", "shot_credits.png"],
]


func _ready() -> void:
	await get_tree().process_frame
	_seed_demo_data()
	SaveManager.set_setting("touch_controls", "auto")
	for pair in SHOTS:
		var path: String = pair[0]
		var file: String = pair[1]
		GameScreen.start_mode = "champions"
		var scene: PackedScene = load(path)
		var node := scene.instantiate()
		get_tree().root.add_child(node)
		for _i in range(20):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png("user://" + file)
		print("saved ", ProjectSettings.globalize_path("user://" + file))
		node.queue_free()
		await get_tree().process_frame

	# Extra shot: the Pass & Play lobby with eight name fields and the
	# Tournament + Power-Up format selected.
	var lobby_scene: PackedScene = load("res://scenes/multiplayer.tscn")
	NetPlay.leave(true)
	PartyManager.clear()
	var pass_lobby := lobby_scene.instantiate()
	get_tree().root.add_child(pass_lobby)
	await get_tree().process_frame
	pass_lobby._set_party_count(8)
	pass_lobby._set_match_format(true)
	pass_lobby._set_match_mode("powerup")
	for _i in range(8):
		await get_tree().process_frame
	await _snap("shot_multiplayer_pass8.png")
	pass_lobby.queue_free()
	await get_tree().process_frame

	# Extra shot: the LAN side of the multiplayer lobby with a full hosted
	# lobby in Tournament + Power-Up format (no network is opened).
	NetPlay.leave(true)
	var lan_lobby := lobby_scene.instantiate()
	get_tree().root.add_child(lan_lobby)
	await get_tree().process_frame
	lan_lobby._set_tab("lan")
	lan_lobby._host_lan()
	var guest_names := ["NOVA", "KAI", "RHEA", "IRIS", "ACE", "ZED", "LUX"]
	var guest_pid := 2
	for guest in guest_names:
		NetPlay.order.append(guest_pid)
		NetPlay.players[guest_pid] = NetPlay._new_player(guest_pid, guest, true)
		guest_pid += 1
	NetPlay._host_lobby_changed()
	lan_lobby._set_match_format(true)
	lan_lobby._set_match_mode("powerup")
	await _frames(8)
	await _snap("shot_multiplayer_lan.png")
	lan_lobby.queue_free()
	await get_tree().process_frame
	NetPlay.leave(true)

	# Extra shots: a multiplayer Power-Up bout mid-run with every effect
	# active, and the regular Pass & Play handoff card.
	var pw_scene: PackedScene = load("res://scenes/game.tscn")
	PartyManager.start_party("powerup", MatchRules.GOAL, ["PLAYER", "NOVA"])
	GameScreen.start_mode = "champions"
	var pw := pw_scene.instantiate()
	get_tree().root.add_child(pw)
	await _frames(6)
	pw._begin_party_turn()
	pw.set_physics_process(false)
	pw.board.reset()
	for y in range(13, 20):
		for x in range(10):
			if (x * 5 + y * 3) % 9 != 0:
				pw.board.cells[y][x] = (x + y * 2) % 7
	pw.score = 24850
	pw.level = 6
	pw.lines = 42
	pw.pieces = 131
	pw.tetrises = 3
	pw._power_clears = 6
	pw._power_slow_tier = 3
	pw._power_slow_left = 9.0
	pw._power_score_tier = 2
	pw._power_score_left = 12.0
	pw._power_shield_tier = 2
	pw._power_shield_charges = 2
	pw._update_view()
	pw._update_hud()
	pw._queue_powerup_banner("shield", 2, 1)
	await _frames(4)
	await _snap("shot_powerup.png")
	pw.queue_free()
	await _frames(2)
	PartyManager.clear()

	PartyManager.start_party("versus", MatchRules.GOAL, ["PLAYER", "NOVA", "KAI"])
	GameScreen.start_mode = "champions"
	var party := pw_scene.instantiate()
	get_tree().root.add_child(party)
	await _frames(6)
	await _snap("shot_party_handoff.png")
	party.queue_free()
	await _frames(2)
	PartyManager.clear()

	# Extra shots: Pass & Play Tournament — the opening handoff, the
	# first-leg result card and the champion presentation.
	PartyManager.start_party("versus", MatchRules.GOAL, ["PLAYER", "NOVA", "KAI", "RHEA"], true, 11)
	var tour := pw_scene.instantiate()
	get_tree().root.add_child(tour)
	await _frames(6)
	await _snap("shot_tour_handoff.png")
	tour._begin_party_turn()
	tour.set_physics_process(false)
	tour.lines = 40
	tour.score = 6240
	tour.elapsed = 53.0
	tour._win_game()
	await _frames(4)
	await _snap("shot_tour_result.png")
	tour.queue_free()
	await _frames(2)
	PartyManager.clear()

	PartyManager.start_party("versus", MatchRules.GOAL, ["PLAYER", "NOVA"], true, 11)
	var tour_champ := pw_scene.instantiate()
	get_tree().root.add_child(tour_champ)
	await _frames(6)
	tour_champ._begin_party_turn()
	tour_champ.set_physics_process(false)
	tour_champ.lines = 40
	tour_champ.score = 5480
	tour_champ.elapsed = 58.0
	tour_champ._win_game()
	await _frames(2)
	PartyManager.advance()
	tour_champ.queue_free()
	await _frames(2)
	tour_champ = pw_scene.instantiate()
	get_tree().root.add_child(tour_champ)
	await _frames(6)
	tour_champ._begin_party_turn()
	tour_champ.set_physics_process(false)
	tour_champ.lines = 40
	tour_champ.score = 6810
	tour_champ.elapsed = 47.0
	tour_champ._win_game()
	await _frames(4)
	await _snap("shot_tour_champion.png")
	tour_champ.queue_free()
	await _frames(2)
	PartyManager.clear()

	# Extra shots: LAN Tournament — host waiting for the opponent, then the
	# host's champion presentation after winning the final.
	NetPlay.leave(true)
	if NetPlay.host_game("PLAYER", "versus", true):
		for pid in [2, 3, 4]:
			NetPlay.order.append(pid)
			NetPlay.players[pid] = NetPlay._new_player(pid, ["NOVA", "KAI", "RHEA"][pid - 2], true)
		NetPlay.start_match()
	if NetPlay.match_running and NetPlay.tournament:
		var host_m: Dictionary = NetPlay.tournament_match_for(1)
		var lan_game := pw_scene.instantiate()
		get_tree().root.add_child(lan_game)
		await _frames(6)
		lan_game.set_physics_process(false)
		lan_game.lines = 40
		lan_game.score = 7050
		lan_game.elapsed = 51.0
		lan_game._win_game()
		await _frames(4)
		await _snap("shot_lan_waiting.png")
		NetPlay._host_apply_finish(int(host_m.get("opponent", 0)),
			{"won": false, "lines": 12, "score": 860, "elapsed": 26.0})
		await _frames(2)
		var other_a := 0
		var other_b := 0
		var semi: Array = (NetPlay.bracket["rounds"] as Array)[0]
		for mi in range(semi.size()):
			var mm: Dictionary = MatchRules.bracket_match(NetPlay.bracket, 0, mi)
			if mi != int(host_m.get("match", 0)) and not bool(mm.get("done", false)):
				other_a = NetPlay.bracket_pid(int(mm.get("a", -1)))
				other_b = NetPlay.bracket_pid(int(mm.get("b", -1)))
		NetPlay._host_apply_finish(other_a, {"won": false, "lines": 7, "score": 320, "elapsed": 18.0})
		NetPlay._host_apply_finish(other_b, {"won": true, "lines": 40, "score": 6320, "elapsed": 46.0})
		await _frames(2)
		lan_game.queue_free()
		await _frames(2)
		lan_game = pw_scene.instantiate()
		get_tree().root.add_child(lan_game)
		await _frames(6)
		lan_game.set_physics_process(false)
		lan_game.lines = 40
		lan_game.score = 8140
		lan_game.elapsed = 49.0
		lan_game._win_game()
		await _frames(2)
		NetPlay._host_apply_finish(other_b, {"won": false, "lines": 15, "score": 1140, "elapsed": 31.0})
		await _frames(4)
		await _snap("shot_lan_champion.png")
		lan_game._lan_back_to_lobby()
		lan_game.queue_free()
		await _frames(2)
	NetPlay.leave(true)

	# Extra shots: on-screen controls, landscape and portrait. The portrait
	# window is resized before the scene is built so the layout is chosen for
	# the real aspect ratio.
	SaveManager.set_setting("touch_controls", "touch")
	GameScreen.start_mode = "champions"
	await _capture_game_scene("shot_touch_landscape.png")
	DisplayServer.window_set_size(Vector2i(720, 1280))
	await get_tree().process_frame
	await _capture_game_scene("shot_touch_portrait.png")
	DisplayServer.window_set_size(Vector2i(720, 1280))
	await _capture_classic(9, "shot_classic_portrait.png")
	DisplayServer.window_set_size(Vector2i(1280, 720))
	SaveManager.set_setting("touch_controls", "auto")
	await get_tree().process_frame

	# Extra shot: the update dialog answered by a simulated release. No network
	# request is made; the fields are filled directly.
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var menu := menu_scene.instantiate()
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	Updater.state = Updater.State.AVAILABLE
	Updater.latest_version = "1.4.0"
	Updater.release_notes = "• New Tournament mode: 2–8 players, random 1v1 knockout bracket, winners advance until one champion remains — on Pass & Play and LAN\n• Multiplayer now supports up to 8 players\n• Power-Up is now a multiplayer-only mode: play it in Versus races or Tournaments on Pass & Play and LAN"
	Updater.release_url = "https://example.invalid/releases"
	Updater.asset_name = "blockblockgo-1.4.0-windows.zip"
	Updater.asset_size = 47120118
	Updater.asset_url = "https://example.invalid/blockblockgo-1.4.0-windows.zip"
	menu._open_update_dialog()
	for _i in range(8):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var upd_image := get_viewport().get_texture().get_image()
	upd_image.save_png("user://shot_update.png")
	print("saved ", ProjectSettings.globalize_path("user://shot_update.png"))
	menu.queue_free()
	await get_tree().process_frame

	# Extra shot: the Settings confirmation card for clearing the leaderboard.
	var clear_scene: PackedScene = load("res://scenes/settings.tscn")
	var clear_screen := clear_scene.instantiate()
	get_tree().root.add_child(clear_screen)
	for _i in range(6):
		await get_tree().process_frame
	clear_screen._ask_clear_leaderboard()
	for _i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var clear_image := get_viewport().get_texture().get_image()
	clear_image.save_png("user://shot_settings_clear.png")
	print("saved ", ProjectSettings.globalize_path("user://shot_settings_clear.png"))
	clear_screen.queue_free()
	await get_tree().process_frame

	# Extra shot: the lower half of Settings — visual effects, leaderboard
	# clearing, key bindings and the restore-defaults button.
	var bottom_screen := clear_scene.instantiate()
	get_tree().root.add_child(bottom_screen)
	for _i in range(4):
		await get_tree().process_frame
	var bottom_scroll: ScrollContainer = bottom_screen.get("_scroll")
	if bottom_scroll != null:
		bottom_scroll.scroll_vertical = 100000
	for _i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var bottom_image := get_viewport().get_texture().get_image()
	bottom_image.save_png("user://shot_settings_bottom.png")
	print("saved ", ProjectSettings.globalize_path("user://shot_settings_bottom.png"))
	bottom_screen.queue_free()
	await get_tree().process_frame

	# Extra shots: Classic Edition at a spread of levels, including the
	# out-of-bounds palette that appears after level 137.
	await _capture_classic(0, "shot_nes_0.png")
	await _capture_classic(9, "shot_nes_9.png")
	await _capture_classic(19, "shot_nes_19.png")
	await _capture_classic(29, "shot_nes_29.png")
	await _capture_classic(140, "shot_nes_140.png")

	# Extra shot: the Impossible leaderboard tab, populated from demo data.
	for pair in [["impossible", "shot_leaderboard_impossible.png"]]:
		var lb_scene: PackedScene = load("res://scenes/leaderboards.tscn")
		var lb := lb_scene.instantiate()
		get_tree().root.add_child(lb)
		for _i in range(8):
			await get_tree().process_frame
		lb._select_tab(pair[0])
		for _i in range(8):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var global_image := get_viewport().get_texture().get_image()
		global_image.save_png("user://" + pair[1])
		print("saved ", ProjectSettings.globalize_path("user://" + pair[1]))
		lb.queue_free()
		await get_tree().process_frame

	# Extra shot: Impossible mode mid-run with a raised garbage row.
	GameScreen.start_mode = "impossible"
	var imp_scene: PackedScene = load("res://scenes/game.tscn")
	var imp := imp_scene.instantiate()
	get_tree().root.add_child(imp)
	for _i in range(10):
		await get_tree().process_frame
	imp.set_physics_process(false)
	imp.board.reset()
	for y in range(14, 20):
		for x in range(10):
			if (x * 5 + y * 3) % 9 != 0:
				imp.board.cells[y][x] = (x + y * 2) % 7
	imp._raise_garbage()
	imp.score = 14820
	imp.level = 5
	imp.lines = 34
	imp.pieces = 188
	imp._update_view()
	imp._update_hud()
	for _i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var imp_image := get_viewport().get_texture().get_image()
	imp_image.save_png("user://shot_impossible.png")
	print("saved ", ProjectSettings.globalize_path("user://shot_impossible.png"))
	imp.queue_free()
	await get_tree().process_frame

	# Extra shot: the victory overlay asking for a leaderboard name.
	GameScreen.start_mode = "impossible"
	var win := imp_scene.instantiate()
	get_tree().root.add_child(win)
	for _i in range(10):
		await get_tree().process_frame
	win.set_physics_process(false)
	win.score = 32640
	win.level = 7
	win.lines = Branding.win_lines("impossible")
	win.elapsed = 512.0
	win.pieces = 302
	win.tetrises = 6
	win.tspins = 3
	win._win_game()
	for _i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var win_image := get_viewport().get_texture().get_image()
	win_image.save_png("user://shot_win.png")
	print("saved ", ProjectSettings.globalize_path("user://shot_win.png"))
	win.queue_free()
	await get_tree().process_frame

	# Extra shot: the game-over overlay with the same leaderboard name picker.
	GameScreen.start_mode = "champions"
	SaveManager.data["player"]["names"] = ["PLAYER", "ACE", "NOVA", "KAI", "RHEA", "IRIS"]
	var over := imp_scene.instantiate()
	get_tree().root.add_child(over)
	for _i in range(10):
		await get_tree().process_frame
	over.set_physics_process(false)
	over.score = 18450
	over.level = 4
	over.lines = 41
	over.elapsed = 263.0
	over.pieces = 174
	over.tetrises = 2
	over.tspins = 1
	over._game_over()
	for _i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var over_image := get_viewport().get_texture().get_image()
	over_image.save_png("user://shot_gameover.png")
	print("saved ", ProjectSettings.globalize_path("user://shot_gameover.png"))
	over.queue_free()
	await get_tree().process_frame

	get_tree().quit()


func _frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png("user://" + file)
	print("saved ", ProjectSettings.globalize_path("user://" + file))


func _capture_game_scene(file: String) -> void:
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate()
	get_tree().root.add_child(game)
	for _i in range(20):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png("user://" + file)
	print("saved ", ProjectSettings.globalize_path("user://" + file))
	game.queue_free()
	await get_tree().process_frame


func _capture_classic(level_value: int, file: String) -> void:
	GameScreen.start_mode = "classic"
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate()
	get_tree().root.add_child(game)
	for _i in range(6):
		await get_tree().process_frame
	game.set_physics_process(false)
	game.level = level_value
	game.score = 17360
	game.lines = 8
	game._nes_lines_lo = 0x08
	game._nes_lines_hi = 0
	game.tetrises = 3
	game.pieces = 61
	game._piece_counts = {"T": 6, "J": 5, "Z": 7, "O": 9, "S": 6, "L": 8, "I": 4}
	game._nes_next_id = Tetromino.NES_SPAWN_ID["T"]
	# A believable mid-game stack plus an active piece frozen near the top.
	game.board.reset()
	for y in range(13, 20):
		for x in range(10):
			if (x * 3 + y * 5) % 11 != 0:
				var types: Array = ["T", "J", "Z", "O", "S", "L", "I"]
				game.board.cells[y][x] = Tetromino.COLOR_INDEX[types[(x + y) % 7]]
	game.piece_type = "T"
	game.piece_rot = 2
	game._nes_orientation = 2
	game.piece_pos = Vector2i(5, 2)
	game._update_view()
	game._update_hud()
	for _i in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png("user://" + file)
	print("saved ", ProjectSettings.globalize_path("user://" + file))
	game.queue_free()
	await get_tree().process_frame


## Populates in-memory demo records (never written to disk) so the populated
## layouts can be inspected without playing nine games first.
func _seed_demo_data() -> void:
	var d := SaveManager.data
	d["stats"]["games"] = 11
	d["stats"]["time"] = 4380.0
	d["stats"]["lines"] = 999
	d["stats"]["score_sum"] = 831500
	d["stats"]["longest"] = 1180.0
	d["stats"]["best_score"]["champions"] = 184320
	d["stats"]["best_level"]["champions"] = 16
	d["stats"]["best_lines"]["champions"] = 152
	d["stats"]["best_score"]["classic"] = 62480
	d["stats"]["best_level"]["classic"] = 12
	d["stats"]["best_lines"]["classic"] = 87
	d["stats"]["best_score"]["impossible"] = 24800
	d["stats"]["best_level"]["impossible"] = 7
	d["stats"]["best_lines"]["impossible"] = 50
	d["player"]["names"] = ["PLAYER", "ACE"]

	var entries := [
		["PLAYER", "champions", 184320, 16, 152, "2026-12-11", 742, 22, 4, 6, 980, true],
		["NOVA", "champions", 121400, 13, 118, "2026-12-10", 610, 14, 2, 4, 760, false],
		["KAI", "champions", 98650, 11, 96, "2026-12-09", 505, 9, 1, 3, 640, false],
		["RHEA", "champions", 44120, 7, 58, "2026-12-08", 300, 4, 0, 2, 390, false],
		["PLAYER", "classic", 62480, 12, 87, "2026-12-07", 420, 6, 0, 0, 510, false],
		["IRIS", "classic", 21300, 8, 41, "2026-12-06", 260, 2, 0, 0, 280, false],
		["ACE", "impossible", 24800, 7, 50, "2026-12-12", 188, 5, 2, 3, 240, true],
		["PLAYER", "impossible", 19300, 6, 43, "2026-12-12", 214, 3, 1, 2, 260, false],
	]
	var board: Array = []
	var demo_index := 0
	for e in entries:
		board.append({
			"name": e[0], "mode": e[1], "score": e[2], "level": e[3],
			"lines": e[4], "date": e[5], "duration": e[6], "tetrises": e[7],
			"tspins": e[8], "combo": e[9], "pieces": e[10], "won": e[11],
			"verified": false, "sync": "local", "sync_id": "demo%04d" % demo_index,
		})
		demo_index += 1
	d["leaderboard"] = board
	var ms := SaveManager.achieved_milestones()
	ms["champ_first_tetris"] = true
	ms["champ_level_10"] = true
	ms["champ_lines_100"] = true

