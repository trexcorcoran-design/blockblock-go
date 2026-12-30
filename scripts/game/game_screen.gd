class_name GameScreen
extends Control

## The playfield screen for both editions.
##
## CLASSIC — classic-inspired rules with this game's own presentation:
##   10×20 field, no hold, no hard drop, single next preview, no wall kicks,
##   the classic 19-orientation rotation table, a Fibonacci LFSR piece picker,
##   classic scoring and soft-drop scoring, a fixed frame-per-row gravity
##   table, 16/6-frame DAS, a five-pass line-clear effect, and an escalating
##   level curve with a practical speed ceiling.
##
## CHAMPIONS — modern competitive rules:
##   SRS rotation + wall kicks, 7-bag randomizer, hold, 5-piece preview,
##   ghost piece, lock delay, T-spins, back-to-back, combos, endless levels,
##   64-bit score with no practical ceiling.

static var start_mode := "champions"

const SpectatorBoardScript := preload("res://scripts/game/spectator_board.gd")

const MODE_CLASSIC := "classic"
const MODE_CHAMPIONS := "champions"
const MODE_IMPOSSIBLE := "impossible"
const MODE_POWERUP := "powerup"
## Solo modes. Power-Up is multiplayer-only from 1.4.0 on: a solo start with
## start_mode = "powerup" falls back to Champions Edition.
const SOLO_MODES: Array[String] = [MODE_CLASSIC, MODE_CHAMPIONS, MODE_IMPOSSIBLE]

const CLASSIC_FIELD_W := 10
const CLASSIC_FIELD_H := 20

## Frames per row for the classic gravity table, indexed by level (0..29).
## Level 29+ is the fastest tier.
const CLASSIC_SPEED := [
	48, 43, 38, 33, 28, 23, 18, 13, 8, 6,
	5, 5, 5, 4, 4, 4, 3, 3, 3, 2,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 1,
]

const LOCK_DELAY := 0.5
const MAX_LOCK_RESETS := 15
const CLEAR_TIME_CHAMPIONS := 0.12

## Impossible mode: near-instant gravity, a short lock window, very few lock
## resets and a garbage row that rises from the bottom on a timer.
const IMPOSSIBLE_LOCK_DELAY := 0.12
const IMPOSSIBLE_MAX_LOCK_RESETS := 4
const IMPOSSIBLE_GRAVITY_START := 0.10
const IMPOSSIBLE_GRAVITY_FLOOR := 0.016
const IMPOSSIBLE_GARBAGE_INTERVAL := 10.0
const IMPOSSIBLE_GARBAGE_FIRST := 14.0

## Classic timing is measured in native frames (60.0988 Hz).
const NES_DAS_DELAY := 16      # frames before auto-shift begins
const NES_DAS_REPEAT := 6      # frames between auto-shift steps
const NES_CLEAR_PASSES := 5    # line-clear animation passes
const NES_CLEAR_PASS_FRAMES := 4
const NES_ENTRY_DELAY := 96    # first piece hangs at the spawn point (~1.6 s)
const NES_KILL_LINES := 1550   # counter overflow threshold

var mode := MODE_CHAMPIONS
var board: Board
var view: PlayfieldView
var classic_view: ClassicView

# Piece state.
var piece_type := ""
var piece_rot := 0
var piece_pos := Vector2i.ZERO
var next_queue: Array = []
var bag: Array = []
var hold_type := ""
var hold_used := false

# Classic Edition state.
var _nes_orientation := 0
var _nes_next_id := -1
var _nes_lfsr := 0x8988
var _nes_spawn_count := 0
var _nes_prev_id := 0
var _nes_frame := 0
var _nes_fall_timer := 0
var _nes_das_frames := 0
var _nes_soft_frames := 0
var _nes_entry_hold := 0
var _piece_counts: Dictionary = {}
var _pending_clear_rows: Array[int] = []
## The NES stores the line total as two packed-BCD bytes ($0050-$0051).
## The low byte holds the tens/units digits, the high byte the hundreds digit
## and beyond. Keeping them exact reproduces the real level-advance bug.
var _nes_lines_lo := 0
var _nes_lines_hi := 0
var _clear_pass := -1
var _clear_timer := 0
var _crash := false
var _crash_frame := 0
var _curtain_row := -1
var _over_pending := false

# Session state.
var state := "playing"  # playing | paused | won | over
var score := 0
var level := 0
var lines := 0
var elapsed := 0.0
var pieces := 0
var tetrises := 0
var tspins := 0
var _combo := -1
var _max_combo := -1
var _b2b := false
var _clearing := 0.0
var _soft_progress := 0

# Impossible mode.
var _garbage_timer := 0.0
var _garbage_interval := IMPOSSIBLE_GARBAGE_INTERVAL

# Session: Pass & Play (one device, taking turns) or LAN (one device per player).
# Both are races to a line goal and never send garbage to another player.
var _party := false
var _lan := false
var _player_label := ""
var _goal_override := 0

# Power-Up Edition: every line clear grants the next power-up in a rotating
# set, and its tier grows with the player's total cleared lines.
var _power_clears := 0
var _power_slow_tier := 0
var _power_slow_left := 0.0
var _power_score_tier := 0
var _power_score_left := 0.0
var _power_shield_tier := 0
var _power_shield_charges := 0
var _power_label: Label
var _hud_power_text := ""

# LAN overlay / progress bookkeeping.
var _net_progress_timer := 0.0
var _net_spectate_timer := 0.0
var _net_last_lines := -1
var _net_last_score := -1
var _net_last_elapsed := -1
var _net_last_over := false
var _lan_players_box: VBoxContainer
var _lan_overlay_kind := ""   # "" | "waiting" | "final" | "ended" | "confirm"
var _lan_overlay_message := ""
var _lan_finished_sig := ""
var _lan_ended := false
var _lan_confirm_from := ""   # pause | waiting — overlay to restore on CANCEL
## Which live bout the waiting panel is watching; -1 picks the local player's
## own bout when there is one, otherwise the first live match.
var _lan_watch_index := -1
## Set while a LAN tournament round switch is reloading this scene, so the
## result handler does not redraw a waiting overlay over the reload.
var _lan_reloading := false
var _party_handoff := false

# Victory / finish overlays and local leaderboard name entry.
var _won := false
var _win_result: Dictionary = {}
var _win_sync_id := ""
var _win_recorded := false
var _win_status: Label
var _win_name_field: LineEdit
var _win_save_btn: Button
var _win_name_section: VBoxContainer

# Gravity / locking.
var _gravity_timer := 0.0
var _lock_timer := 0.0
var _lock_resets := 0
var _soft_held := false
var _last_action_rotate := false
var _move_dir := 0
var _move_timer := 0.0

# UI.
var _score_label: Label
var _level_label: Label
var _lines_label: Label
var _time_label: Label
var _pieces_label: Label
var _best_label: Label
var _goal_label: Label
var _hold_view: PreviewView
var _next_views: Array[PreviewView] = []
var _overlay: Control
var _toast_layer: Control
var _toast_queue: Array = []
var _toast_busy := false
var _session_milestones: Array = []
var _touch: TouchControls
var _play_row: Control
var _play_holder: Control
var _play_subject: Control
var _play_center: CenterContainer

# Cached per-scene facts and HUD values. Recomputing these every tick (layout
# measurement, personal-best lookups, label text) was needless churn on the web.
var _touch_ui := false
var _best_cache := 0
var _hud_score := -1
var _hud_level := -1
var _hud_lines := -1
var _hud_time := ""
var _hud_pieces := -1
var _hud_tetrises := -1
var _hud_best_text := ""
var _hud_goal_now := -1
var _hud_goal_target := -1


func _ready() -> void:
	_party = PartyManager.active
	_lan = NetPlay.session_active and NetPlay.match_running
	if _party:
		mode = MODE_POWERUP if PartyManager.mode == "powerup" else MODE_CHAMPIONS
		_player_label = PartyManager.current_player()
		_goal_override = PartyManager.goal
	elif _lan:
		mode = MODE_POWERUP if NetPlay.match_mode == "powerup" else MODE_CHAMPIONS
		_player_label = NetPlay.local_player_name()
		_goal_override = NetPlay.goal
	else:
		mode = start_mode if start_mode in SOLO_MODES else MODE_CHAMPIONS
	level = 0 if mode == MODE_CLASSIC else 1
	_touch_ui = Device.touch_ui()
	if mode == MODE_POWERUP:
		Audio.set_music_context("champions")
	else:
		Audio.set_music_context(mode)

	board = Board.new(CLASSIC_FIELD_W, CLASSIC_FIELD_H)
	_build_ui()
	if _touch_ui:
		_add_touch_controls()
		get_viewport().size_changed.connect(_apply_touch_layout)
		_apply_touch_layout.call_deferred()
	# The pause/game-over overlay must stay above the touch layer.
	if _overlay != null and _overlay.get_parent() == self:
		move_child(_overlay, get_child_count() - 1)
	if _lan:
		NetPlay.progress_changed.connect(_on_net_progress)
		NetPlay.match_ended.connect(_on_net_match_ended)
		NetPlay.session_ended.connect(_on_net_session_ended)
		NetPlay.returned_to_lobby.connect(_on_net_returned_to_lobby)
		NetPlay.tour_round_started.connect(_on_net_tour_round)
	_start_game()
	if _party:
		call_deferred("_show_party_handoff")
	elif _lan and NetPlay.tournament and not NetPlay.is_player_playing(NetPlay.local_id()):
		# Bye, already eliminated, or waiting for an opponent in this round:
		# the board stays frozen behind the tournament waiting panel.
		state = "paused"
		_lan_overlay_kind = "waiting"
		_show_lan_overlay()
		_update_lan_panel()


func _exit_tree() -> void:
	_release_touch()
	# A run that is torn down mid-match (quitting to the menu, window closed)
	# never reports a finish, so make sure the other LAN players are told.
	if _lan and not _lan_ended and NetPlay.session_active and NetPlay.match_running:
		NetPlay.leave(true)


## Drops every held touch button and queued tap (pause, game over, leaving).
func _release_touch() -> void:
	if _touch != null and is_instance_valid(_touch):
		_touch.release_all()


## True for every mode that uses the modern rules (Champions, Impossible and Power-Up).
func _modern() -> bool:
	return mode != MODE_CLASSIC


func _impossible() -> bool:
	return mode == MODE_IMPOSSIBLE


func _powerups() -> bool:
	return mode == MODE_POWERUP


## True during a Pass & Play party or a LAN match. Multiplayer runs never touch
## the local leaderboard, personal bests, statistics or milestones.
func _multiplayer() -> bool:
	return _party or _lan


## Lines needed to win this run: the party/LAN race goal when in a multiplayer
## session, otherwise the mode's own goal.
func _goal() -> int:
	if _goal_override > 0:
		return _goal_override
	return Branding.win_lines(mode)


## Scene changes from multiplayer overlays only when this game is the running
## scene, so an embedded test instance can never replace the test scene.
func _go_scene(path: String) -> void:
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file(path)


func _lock_delay() -> float:
	return IMPOSSIBLE_LOCK_DELAY if _impossible() else LOCK_DELAY


func _max_lock_resets() -> int:
	return IMPOSSIBLE_MAX_LOCK_RESETS if _impossible() else MAX_LOCK_RESETS


## Adds the on-screen control layer used on phones and tablets. Windows keeps
## the keyboard/controller UI; the rules are identical on both.
func _add_touch_controls() -> void:
	var touch := TouchControls.new()
	touch.mode = mode
	touch.pause_pressed.connect(_toggle_pause)
	add_child(touch)
	_touch = touch


## Pauses a live run when the window loses focus or the app is backgrounded, so
## a phone call or an alt-tab never costs a game.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED]:
		if state == "playing" and not _crash:
			_toggle_pause()


func _start_game() -> void:
	_won = false
	_win_recorded = false
	_win_sync_id = ""
	_win_result = {}
	_garbage_timer = IMPOSSIBLE_GARBAGE_FIRST
	_soft_held = false
	_move_dir = 0
	_move_timer = 0.0
	_best_cache = int(SaveManager.personal_best(mode).get("score", 0))
	_hud_score = -1
	_hud_level = -1
	_hud_lines = -1
	_hud_time = ""
	_hud_pieces = -1
	_hud_tetrises = -1
	_hud_best_text = ""
	_hud_goal_now = -1
	_hud_goal_target = -1
	_power_clears = 0
	_power_slow_tier = 0
	_power_slow_left = 0.0
	_power_score_tier = 0
	_power_score_left = 0.0
	_power_shield_tier = 0
	_power_shield_charges = 0
	_hud_power_text = ""
	_net_progress_timer = 0.0
	_net_spectate_timer = 0.0
	_net_last_lines = -1
	_net_last_score = -1
	_net_last_over = false
	_net_last_elapsed = 1
	_lan_ended = false
	_lan_watch_index = -1
	if _multiplayer() and mode != MODE_CLASSIC:
		# Every player in a party or LAN match gets the same piece sequence.
		seed(PartyManager.seed_value if _party else NetPlay.seed_value)
	if mode == MODE_CLASSIC:
		_nes_lfsr = 0x8988
		_nes_spawn_count = 0
		_nes_prev_id = 0
		_nes_frame = 0
		_nes_fall_timer = 0
		_nes_das_frames = 0
		_nes_soft_frames = 0
		_nes_entry_hold = NES_ENTRY_DELAY
		_nes_lines_lo = 0
		_nes_lines_hi = 0
		_crash = false
		_crash_frame = 0
		_curtain_row = -1
		_piece_counts = {}
		for type in Tetromino.NES_STAT_ORDER:
			_piece_counts[type] = 0
		_nes_next_id = _nes_pick()
	else:
		while next_queue.size() < 5:
			next_queue.append(_bag_piece())
	_spawn_next()
	_update_view()
	_update_hud()

# ------------------------------------------------------------------- setup

## True when the on-screen controls are in use and the window is taller than it
## is wide.
func _touch_portrait() -> bool:
	var vs := get_viewport_rect().size
	return _touch_ui and vs.y > vs.x


## Positions and scales the play area for touch layouts. Called deferred (the
## viewport size can settle a frame after the scene is built) and again on
## rotation, so portrait and landscape both stay usable.
func _apply_touch_layout() -> void:
	if _play_center == null:
		return
	var portrait := _touch_portrait()
	if portrait:
		_play_center.anchor_top = 0.02
		_play_center.anchor_bottom = 0.62
		_play_center.offset_top = 0.0
		_play_center.offset_bottom = 0.0
	else:
		_play_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_play_center.offset_top = 40.0 if _modern() else 0.0

	var target: Control = _play_subject
	if target == null:
		return
	var fit := 1.0
	if portrait:
		fit = 1.45 if mode == MODE_CLASSIC else 1.5
	var base := target.get_combined_minimum_size()
	target.size = base
	target.scale = Vector2(fit, fit)
	target.pivot_offset = base * 0.5
	# The holder is what the centre container lays out, so its minimum size
	# already includes the scale.
	target.position = base * (fit - 1.0) * 0.5
	_play_holder.custom_minimum_size = base * fit


func _build_ui() -> void:
	if mode == MODE_CLASSIC:
		_build_classic_ui()
		return

	var bg := ColorRect.new()
	bg.color = Ui.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Top bar.
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Ui.style(Color("0d1526"), 0, Color(1, 1, 1, 0.06), 0, 10))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 48
	add_child(top)
	var top_row := Ui.hbox(16)
	top.add_child(top_row)
	var mode_label := "CHAMPIONS EDITION"
	var mode_color := Ui.ACCENT
	if _impossible():
		mode_label = "IMPOSSIBLE EDITION - rising garbage"
		mode_color = Ui.BAD
	elif _powerups():
		mode_label = "POWER-UP - clear lines for power-ups"
		mode_color = Ui.ORANGE
	if _party:
		if PartyManager.tournament:
			mode_label = "PASS & PLAY TOURNAMENT · %s · %s · %s" % [
				PartyManager.tournament_round_name(), MatchRules.mode_title(PartyManager.mode),
				_player_label]
		else:
			mode_label = "PASS & PLAY · %s · %s (%d/%d)" % [
				MatchRules.mode_title(PartyManager.mode), _player_label,
				PartyManager.turn + 1, PartyManager.players.size()]
		mode_color = Ui.GOLD
	elif _lan:
		if NetPlay.tournament:
			mode_label = "LAN TOURNAMENT · %s · %s · %s" % [
				NetPlay.tournament_round_name(), MatchRules.mode_title(NetPlay.match_mode), _player_label]
		else:
			mode_label = "LAN %s · %s" % [MatchRules.mode_title(NetPlay.match_mode), _player_label]
		mode_color = Ui.GOLD
	top_row.add_child(Ui.label(mode_label, 16, mode_color))
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)
	if mode == MODE_CLASSIC:
		var info := Ui.button("ⓘ RULESET", 13, false, 130)
		info.custom_minimum_size = Vector2(130, 32)
		info.pressed.connect(_show_ruleset)
		top_row.add_child(info)
	if not Device.touch_ui():
		top_row.add_child(Ui.label("ESC / P — pause", 13, Ui.MUTED))
		if _impossible():
			top_row.add_child(Ui.label("C — hold      ↓ / SPACE — hard drop", 13, Ui.MUTED))
		elif _modern():
			top_row.add_child(Ui.label("C — hold      SPACE — hard drop", 13, Ui.MUTED))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 40
	_play_center = center
	add_child(center)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(holder)
	_play_holder = holder
	var row := Ui.hbox(20)
	_play_row = row
	_play_subject = row
	holder.add_child(row)

	# ------------------------------------------------ left column
	var left := Ui.vbox(12)
	left.custom_minimum_size = Vector2(168, 0)
	row.add_child(left)

	if _modern():
		var hold_panel := Ui.panel()
		var hold_box := Ui.vbox(6)
		hold_box.add_child(Ui.section("HOLD", 13))
		_hold_view = PreviewView.new(Vector2(138, 74), 14)
		hold_box.add_child(_hold_view)
		hold_panel.add_child(hold_box)
		left.add_child(hold_panel)

	if _powerups():
		var power_panel := Ui.panel()
		power_panel.add_theme_stylebox_override("panel",
			Ui.style(Ui.PANEL, 12, Color(Ui.ORANGE, 0.55), 1, 14))
		var power_box := Ui.vbox(4)
		power_box.add_child(Ui.section("POWER-UP", 13))
		_power_label = Ui.wrapped("", 12, Ui.TEXT)
		_power_label.custom_minimum_size = Vector2(140, 0)
		power_box.add_child(_power_label)
		power_panel.add_child(power_box)
		left.add_child(power_panel)

	var session := _make_stat("SESSION", 20)
	left.add_child(session["panel"])
	_time_label = session["value"]
	_pieces_label = Ui.label("", 15, Ui.MUTED)
	(session["panel"].get_child(0) as VBoxContainer).add_child(_pieces_label)

	if not _multiplayer():
		var best := _make_stat("PERSONAL BEST", 20)
		left.add_child(best["panel"])
		_best_label = best["value"]

	var goal := _make_stat("WIN GOAL", 20)
	_goal_label = goal["value"]
	goal["value"].add_theme_color_override("font_color", Ui.GOOD)
	left.add_child(goal["panel"])

	if _lan:
		_build_lan_panel(left)

	# ------------------------------------------------ playfield
	view = PlayfieldView.new()
	view.setup(board, mode)
	view.show_ghost = _modern()
	row.add_child(view)

	# ------------------------------------------------ right column
	var right := Ui.vbox(12)
	right.custom_minimum_size = Vector2(168, 0)
	row.add_child(right)

	var next_panel := Ui.panel()
	var next_box := Ui.vbox(6)
	next_box.add_child(Ui.section("NEXT", 13))
	var preview_count := 4 if _modern() else 1
	for i in range(preview_count):
		var pv := PreviewView.new(Vector2(138, 56 if preview_count > 1 else 86), 13 if preview_count > 1 else 16)
		next_box.add_child(pv)
		_next_views.append(pv)
	next_panel.add_child(next_box)
	right.add_child(next_panel)

	var score_stat := _make_stat("SCORE", 26)
	score_stat["value"].add_theme_color_override("font_color", Ui.GOLD)
	right.add_child(score_stat["panel"])
	_score_label = score_stat["value"]

	var level_stat := _make_stat("LEVEL", 26)
	right.add_child(level_stat["panel"])
	_level_label = level_stat["value"]

	var lines_stat := _make_stat("LINES", 26)
	right.add_child(lines_stat["panel"])
	_lines_label = lines_stat["value"]

	if _touch_portrait():
		# A phone held upright has plenty of vertical room but little width, so
		# the whole play area is scaled up around its own centre.
		_apply_touch_layout.call_deferred()

	# The centre container sizes the holder from its minimum size, so the holder
	# can only be measured once every column, preview and panel is in the row.
	if not _touch_portrait():
		_play_holder.custom_minimum_size = _play_row.get_combined_minimum_size()

	# Toast layer (top centre) and overlay layer (pause / game over).
	_toast_layer = Control.new()
	_toast_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_layer)

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)

	_update_hud()
	_update_view()


## Classic Edition renders its own full screen. No modern panels,
## grids or effects are layered over it.
func _build_classic_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_play_center = center
	add_child(center)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(holder)
	_play_holder = holder
	classic_view = ClassicView.new()
	classic_view.board = board
	_play_subject = classic_view
	holder.add_child(classic_view)
	holder.custom_minimum_size = classic_view.get_combined_minimum_size()

	_toast_layer = Control.new()
	_toast_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_layer)

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)

	_update_view()
	_update_hud()


func _make_stat(title: String, value_size: int) -> Dictionary:
	var panel := Ui.panel()
	var box := Ui.vbox(0)
	box.add_child(Ui.section(title, 13))
	var value := Ui.label("—", value_size, Ui.TEXT)
	box.add_child(value)
	panel.add_child(box)
	return {"panel": panel, "value": value}

# ------------------------------------------------------------- game pieces

func _local_blocks(rot: int) -> Array[Vector2i]:
	if mode == MODE_CLASSIC:
		return Tetromino.nes_blocks(rot)
	if piece_type == "" or not Tetromino.SHAPES.has(piece_type):
		var empty: Array[Vector2i] = []
		return empty
	return Tetromino.blocks(piece_type, rot)


func _blocks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if piece_type == "":
		return out
	for b in _local_blocks(piece_rot):
		out.append(Vector2i(b.x + piece_pos.x, b.y + piece_pos.y))
	return out


func _refresh_queue() -> void:
	while next_queue.size() < (5 if _modern() else 1):
		next_queue.append(_bag_piece())


func _bag_piece() -> String:
	if bag.is_empty():
		bag = Tetromino.TYPES.duplicate()
		bag.shuffle()
	return bag.pop_back()


# ------------------------------------------------------------- NES picker

## Advance the NES 16-bit Fibonacci LFSR one step (the $AB47 routine).
func _nes_lfsr_next(value: int) -> int:
	var bit := ((value >> 1) & 1) ^ ((value >> 9) & 1)
	return ((bit << 15) | (value >> 1)) & 0xFFFF


## Textbook NES piece selection ($9907). Returns a spawn orientation ID.
func _nes_pick() -> int:
	_nes_spawn_count = (_nes_spawn_count + 1) & 0xFF
	var index: int = ((_nes_lfsr >> 8) + _nes_spawn_count) & 0x07
	if index != 7:
		var candidate: int = Tetromino.NES_SPAWN_TABLE[index]
		if candidate != _nes_prev_id:
			_nes_prev_id = candidate
			return candidate
	# Invalid slot or an immediate repeat: the ROM steps the LFSR exactly once
	# then re-indexes using the previous spawn orientation ID as a bias.
	_nes_lfsr = _nes_lfsr_next(_nes_lfsr)
	index = ((_nes_lfsr >> 8) & 0x07) + _nes_prev_id
	while index >= 7:
		index -= 7
	_nes_prev_id = Tetromino.NES_SPAWN_TABLE[index]
	return _nes_prev_id


## Spawns the next piece. The caller refreshes the view/HUD at the end of the
## tick (or right after) so a spawn never triggers a duplicate redraw.
func _spawn_next() -> void:
	if mode == MODE_CLASSIC:
		if _nes_next_id < 0:
			_nes_next_id = _nes_pick()
		var oid := _nes_next_id
		_nes_next_id = _nes_pick()
		_spawn_nes(oid)
		return
	_refresh_queue()
	if next_queue.is_empty():
		return
	var piece: String = next_queue.pop_front()
	_refresh_queue()
	_spawn_piece(piece)


func _spawn_nes(orientation: int) -> void:
	piece_type = Tetromino.nes_type(orientation)
	_nes_orientation = orientation
	piece_rot = orientation
	piece_pos = Vector2i(5, 0)
	_last_action_rotate = false
	_lock_timer = 0.0
	_lock_resets = 0
	_nes_fall_timer = 0
	_nes_soft_frames = 0
	if not board.can_place(Tetromino.nes_blocks(orientation), piece_pos):
		_game_over(true)


func _spawn_piece(type: String) -> void:
	piece_type = type
	piece_rot = 0
	piece_pos = Tetromino.spawn_position(type)
	_last_action_rotate = false
	_lock_timer = 0.0
	_lock_resets = 0
	_gravity_timer = 0.0
	# A held direction starts fresh on the new piece (immediate one-cell shift,
	# fresh DAS delay) instead of continuing the previous piece's repeat timer.
	_move_dir = 0
	_move_timer = 0.0
	if not board.can_place(_local_blocks(piece_rot), piece_pos):
		_game_over(true)


func _step_down() -> bool:
	if board.can_place(_local_blocks(piece_rot), piece_pos + Vector2i(0, 1)):
		piece_pos.y += 1
		if _modern():
			# Reaching a new lowest row is a fresh lock window with fresh resets.
			_lock_timer = 0.0
			_lock_resets = 0
		return true
	return false


func _try_move(dx: int) -> bool:
	if board.can_place(_local_blocks(piece_rot), piece_pos + Vector2i(dx, 0)):
		piece_pos.x += dx
		_last_action_rotate = false
		_reset_lock_timer()
		Audio.play("move")
		return true
	return false


func _is_grounded() -> bool:
	if piece_type == "":
		return false
	return not board.can_place(_local_blocks(piece_rot), piece_pos + Vector2i(0, 1))


func _try_rotate(direction: int) -> void:
	if mode == MODE_CLASSIC:
		var to_rot := Tetromino.nes_rotate(piece_rot, direction)
		if board.can_place(Tetromino.nes_blocks(to_rot), piece_pos):
			piece_rot = to_rot
			_nes_orientation = to_rot
			piece_type = Tetromino.nes_type(to_rot)
			Audio.play("rotate")
		return

	var from_rot := piece_rot
	var to_rot := posmod(piece_rot + direction, 4)
	var candidates: Array = Tetromino.kicks(piece_type, from_rot, to_rot)
	for offset in candidates:
		var target: Vector2i = piece_pos + offset
		if board.can_place(Tetromino.blocks(piece_type, to_rot), target):
			piece_rot = to_rot
			piece_pos = target
			_last_action_rotate = true
			_reset_lock_timer()
			Audio.play("rotate")
			return


## Lock-delay reset on move/rotate. Only a grounded piece consumes a reset:
## spending them while still falling is what made tight late slides snap.
func _reset_lock_timer() -> void:
	if not _modern():
		return
	if not _is_grounded():
		return
	if _lock_resets < _max_lock_resets():
		_lock_timer = 0.0
		_lock_resets += 1


func _hard_drop() -> void:
	if not _modern():
		return
	var distance := board.drop_distance(Tetromino.blocks(piece_type, piece_rot), piece_pos)
	piece_pos.y += distance
	score += distance * 2
	Audio.play("drop")
	_lock_piece()


func _hold_piece() -> void:
	if not _modern() or hold_used:
		return
	hold_used = true
	var outgoing := piece_type
	Audio.play("hold")
	if hold_type == "":
		hold_type = outgoing
		_spawn_next()
	else:
		var incoming := hold_type
		hold_type = outgoing
		_spawn_piece(incoming)
	_update_view()


func _tspin_kind() -> int:
	if not _modern() or piece_type != "T" or not _last_action_rotate:
		return 0
	var corners := [
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)
	]
	var front: Array = []
	match piece_rot:
		0:
			front = [Vector2i(-1, -1), Vector2i(1, -1)]
		1:
			front = [Vector2i(1, -1), Vector2i(1, 1)]
		2:
			front = [Vector2i(-1, 1), Vector2i(1, 1)]
		_:
			front = [Vector2i(-1, -1), Vector2i(-1, 1)]

	var filled := 0
	var front_filled := 0
	for c in corners:
		if _cell_blocked(piece_pos + Vector2i(1, 1) + c):
			filled += 1
			if c in front:
				front_filled += 1
	if filled < 3:
		return 0
	if front_filled == 2:
		return 2  # full T-spin
	return 1      # mini T-spin


func _cell_blocked(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= board.width or cell.y >= board.height:
		return true
	if cell.y < 0:
		return false
	return board.cells[cell.y][cell.x] != -1

# ------------------------------------------------------------- core loop

func _physics_process(delta: float) -> void:
	# Show the layer only while playing; hiding it also releases every held
	# button and drops queued taps so nothing stays stuck across a pause.
	var want_touch := state == "playing"
	if _touch != null and _touch.visible != want_touch:
		_touch.visible = want_touch
		if not want_touch:
			_touch.release_all()
	if Input.is_action_just_pressed("pause"):
		_toggle_pause()
		return
	if state != "playing":
		if _touch != null:
			_touch.clear_taps()
		return

	elapsed += delta
	if _lan:
		_tick_net(delta)
	if _powerups():
		_tick_powerups(delta)

	if mode == MODE_CLASSIC:
		_classic_process()
		return

	var taps: Array[String] = []
	if _touch != null:
		taps = _touch.take_taps()

	if _clearing > 0.0:
		# Taps during the line-clear flash are discarded with the old piece.
		_clearing -= delta
		if _clearing <= 0.0:
			if view != null:
				view.set_flash([])
			_spawn_next()
			_update_view()
		_update_hud()
		return

	_handle_move_input(delta)
	if state != "playing":
		return

	# One-shot actions: keyboard/controller (just pressed) plus the ordered
	# touch taps. A hold or hard drop replaces the piece, so any later action
	# from the same batch is dropped rather than applied to the new piece.
	var actions: Array[String] = []
	if Input.is_action_just_pressed("rotate_cw"):
		actions.append("rotate_cw")
	if Input.is_action_just_pressed("rotate_ccw"):
		actions.append("rotate_ccw")
	if Input.is_action_just_pressed("hold"):
		actions.append("hold")
	# Impossible mode has no gentle soft drop: pressing Down (or S) slams the
	# piece straight to the floor, just like Space.
	var drop_pressed := Input.is_action_just_pressed("hard_drop") \
		or (_impossible() and Input.is_action_just_pressed("soft_drop"))
	if drop_pressed:
		actions.append("hard_drop")
	actions.append_array(taps)

	var replaced := false
	for action in actions:
		if state != "playing" or replaced:
			break
		match action:
			"rotate_cw":
				_try_rotate(1)
			"rotate_ccw":
				_try_rotate(-1)
			"hold":
				if not hold_used:
					_hold_piece()
					replaced = true
			"hard_drop":
				_hard_drop()
				replaced = true
	if state != "playing" or replaced or _clearing > 0.0:
		# Locked/replaced (or the run ended): never run gravity or a move on the
		# freshly spawned piece in the same tick.
		_update_view()
		_update_hud()
		return

	_handle_gravity(delta)
	if state == "playing" and _impossible() and _clearing <= 0.0:
		_tick_garbage(delta)
	_update_view()
	_update_hud()


func _handle_move_input(delta: float) -> void:
	var dir := 0
	if Input.is_action_pressed("move_left"):
		dir -= 1
	if Input.is_action_pressed("move_right"):
		dir += 1

	if dir == 0:
		_move_dir = 0
		_move_timer = 0.0
		return
	if dir != _move_dir:
		_move_dir = dir
		_move_timer = 0.0
		_try_move(dir)
		return

	_move_timer += delta
	if _move_timer >= 0.13:
		_move_timer = 0.13 - 0.03
		_try_move(dir)


# --------------------------------------------------------- NES game loop

## Classic Edition logic is frame-locked: one physics tick is one classic frame.
func _classic_process() -> void:
	_nes_frame += 1
	# The NES keeps scrambling its LFSR once per frame, even on the title
	# screen, between spawns and during the line-clear animation.
	_nes_lfsr = _nes_lfsr_next(_nes_lfsr)
	var taps: Array[String] = []
	if _touch != null:
		taps = _touch.take_taps()

	# Line-clear animation: 5 passes, one pass every 4 frames (~0.33 s).
	if _clear_pass >= 0:
		_clear_timer += 1
		if _clear_timer >= NES_CLEAR_PASS_FRAMES:
			_clear_timer = 0
			_clear_pass += 1
			if _clear_pass >= NES_CLEAR_PASSES:
				_finish_clear()
		_update_view()
		return

	if _crash:
		_crash_frame += 1
		_update_view()
		if _crash_frame >= 170:
			_game_over()
		return

	# State $01 on the NES: shift, rotate, then drop every frame. Shifting and
	# rotating remain possible during the opening entry delay.
	_handle_nes_shift()
	_handle_nes_rotate(taps)
	_handle_nes_gravity()
	_update_view()
	_update_hud()


func _handle_nes_rotate(taps: Array = []) -> void:
	for action in taps:
		if action == "rotate_cw":
			_try_rotate(1)
		elif action == "rotate_ccw":
			_try_rotate(-1)
	if Input.is_action_just_pressed("rotate_cw"):
		_try_rotate(1)
	if Input.is_action_just_pressed("rotate_ccw"):
		_try_rotate(-1)


## NES DAS as implemented at $89AE: an immediate one-cell shift on press, a
## 16-frame initial delay, then a shift every 6 frames. Right has priority when
## both directions are held, a blocked shift pushes the delay back, and no
## horizontal movement is possible while Down is held.
func _handle_nes_shift() -> void:
	if Input.is_action_pressed("soft_drop"):
		return
	var left := Input.is_action_pressed("move_left")
	var right := Input.is_action_pressed("move_right")
	var just_pressed := Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_right")

	if just_pressed:
		_nes_das_frames = 0
	elif not (left or right):
		return
	else:
		_nes_das_frames += 1
		if _nes_das_frames < NES_DAS_DELAY:
			return
		_nes_das_frames = NES_DAS_DELAY - NES_DAS_REPEAT

	if right:
		_nes_shift(1)
	elif left:
		_nes_shift(-1)


func _nes_shift(dir: int) -> void:
	if board.can_place(_local_blocks(piece_rot), piece_pos + Vector2i(dir, 0)):
		piece_pos.x += dir
		Audio.play("move")
	else:
		# The ROM restores the position and seeds autorepeatX with 16.
		_nes_das_frames = NES_DAS_DELAY


## NES gravity and soft drop, transcribed from $8914. Awaiting the first piece
## the game hangs at spawn for 96 frames. A soft drop begins after 3 held
## frames, then repeats every other frame, but only while Down is held alone.
## Releasing Down or pressing Left/Right cancels it and clears the accumulated
## soft-drop points. The counter starts at 0 and only moves to 1 on a fresh
## Down press, so holding Down through a spawn does not drop the new piece.
func _handle_nes_gravity() -> void:
	var left_right := Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right")
	var down_now := Input.is_action_pressed("soft_drop")
	var down_just := Input.is_action_just_pressed("soft_drop")

	if _nes_entry_hold > 0:
		if down_just:
			_nes_entry_hold = 0
		else:
			_nes_entry_hold -= 1
			return

	var do_drop := false
	if _nes_soft_frames > 0:
		if down_now and not left_right:
			_nes_soft_frames += 1
			if _nes_soft_frames >= 3:
				_nes_soft_frames = 1
				_soft_progress += 1
				do_drop = true
		else:
			_nes_soft_frames = 0
			_soft_progress = 0
	elif not left_right and down_just:
		_nes_soft_frames = 1

	var drop_speed: int = 1 if level >= 29 else CLASSIC_SPEED[level]
	_nes_fall_timer += 1
	if do_drop or _nes_fall_timer >= drop_speed:
		_nes_fall_timer = 0
		if not _step_down():
			_lock_nes_piece()


func _gravity_interval() -> float:
	if mode == MODE_CLASSIC:
		var frames: int = CLASSIC_SPEED[mini(level, CLASSIC_SPEED.size() - 1)]
		return float(frames) / 60.0
	var interval := 0.016
	if _impossible():
		# Starts about ten times faster than Champions and reaches the floor
		# around level 12.
		interval = clampf(IMPOSSIBLE_GRAVITY_START - float(level - 1) * 0.008,
			IMPOSSIBLE_GRAVITY_FLOOR, IMPOSSIBLE_GRAVITY_START)
	elif level >= 100:
		# Guideline curve, with a practical floor so level 100+ stays playable.
		interval = 0.016
	else:
		var base := 0.8 - float(level - 1) * 0.007
		if base <= 0.0:
			interval = 0.016
		else:
			interval = clampf(pow(base, level - 1), 0.016, 1.0)
	if _powerups() and _power_slow_left > 0.0 and _power_slow_tier > 0:
		interval *= Powerups.slow_factor(_power_slow_tier)
	return interval


func _handle_gravity(delta: float) -> void:
	# In Impossible mode Down is a hard drop, so holding it must not keep the
	# soft-drop speed boost active.
	var soft := Input.is_action_pressed("soft_drop") and not _impossible()
	if soft != _soft_held:
		_soft_held = soft
		_gravity_timer = 0.0

	var interval := _gravity_interval()
	if soft:
		interval = minf(interval, 0.033)

	# Cap accumulated gravity time at one current interval. Without this cap,
	# pressing soft drop after slow gravity built up a full second would drain
	# that time at the much shorter interval and teleport the piece downwards.
	_gravity_timer = minf(_gravity_timer + delta, interval)
	if _gravity_timer >= interval:
		_gravity_timer = 0.0
		if _step_down():
			if soft:
				_award_soft_drop(1)

	if not _modern():
		return
	if _is_grounded():
		_lock_timer += delta
		if _lock_timer >= _lock_delay():
			_lock_piece()
	else:
		_lock_timer = 0.0


## Impossible mode: a garbage row rises from the bottom on a timer.
func _tick_garbage(delta: float) -> void:
	_garbage_timer -= delta
	if _garbage_timer <= 0.0:
		_garbage_timer += _garbage_interval
		_raise_garbage()


func _raise_garbage() -> void:
	if state != "playing" or piece_type == "":
		return
	# A block already on the top row means the rise has reached the ceiling.
	for x in range(board.width):
		if board.cells[0][x] != -1:
			_game_over()
			return

	# Shift the stack up one row and build a fresh garbage row with holes.
	for y in range(board.height - 1):
		board.cells[y] = board.cells[y + 1]
	var columns: Array = []
	for x in range(board.width):
		columns.append(x)
	columns.shuffle()
	var hole_count := 1 if level < 5 else 2
	var holes: Array = columns.slice(0, hole_count)
	var row: Array = []
	row.resize(board.width)
	for x in range(board.width):
		row[x] = -1 if x in holes else (randi() % 7)
	board.cells[board.height - 1] = row

	# Push the active piece clear of the new row. _local_blocks() is in
	# piece-relative space, which is what Board.can_place() expects; passing
	# the world-space _blocks() here would add piece_pos a second time and
	# could end the run while the stack is still low.
	while not board.can_place(_local_blocks(piece_rot), piece_pos):
		piece_pos.y -= 1
		if piece_pos.y < -4:
			_game_over()
			return
	_lock_timer = 0.0
	_lock_resets = 0
	Audio.play("garbage")


func _award_soft_drop(rows: int) -> void:
	if _modern():
		score += rows


func _lock_piece() -> void:
	if mode == MODE_CLASSIC:
		_lock_nes_piece()
		return

	var tspin := _tspin_kind()
	var above := board.place(Tetromino.blocks(piece_type, piece_rot), piece_pos, Tetromino.color_index(piece_type))
	pieces += 1
	Audio.play("lock")

	if above:
		_game_over()
		return

	hold_used = false
	var rows := board.full_rows()
	var n := rows.size()
	var level_before := level
	var points := 0
	var difficult := false

	if n > 0:
		board.clear_rows(rows)
		if bool(SaveManager.setting("effects", true)) and view != null:
			view.set_flash(rows)
		_clearing = CLEAR_TIME_CHAMPIONS

		_combo += 1
		_max_combo = maxi(_max_combo, _combo)

		if _modern():
			var is_tspin := tspin > 0
			difficult = n == 4 or (is_tspin and n > 0)
			var had_b2b := _b2b
			points = Scoring.champions_clear(n, is_tspin, tspin == 1, had_b2b, _combo, level)
			if _power_score_left > 0.0 and _power_score_tier > 0:
				points *= Powerups.score_multiplier(_power_score_tier)
			score += points
			if difficult:
				_b2b = true
			else:
				_b2b = false
			if is_tspin:
				tspins += 1
			if n == 4:
				tetrises += 1
		else:
			points = Scoring.nes_clear(n, level)
			score = mini(score + points, Scoring.NES_MAX_SCORE)
			if n == 4:
				tetrises += 1

		lines += n

		if mode == MODE_CLASSIC:
			level = mini(lines / 10, CLASSIC_SPEED.size() - 1)
			if level > level_before:
				Audio.play("levelup")
		else:
			level = 1 + lines / 10
			if level > level_before:
				Audio.play("levelup")

		if n == 4:
			Audio.play("tetris")
		else:
			Audio.play("clear")

		if _powerups():
			_grant_powerup(n)
		_check_milestones()
		_update_hud()
		if not _won and lines >= _goal():
			_win_game()
	else:
		_combo = -1
		_spawn_next()


# ---------------------------------------------------------- Power-Up Edition

## Counts down the timed power-ups (SLOW and SCORE SURGE) while the run is live.
func _tick_powerups(delta: float) -> void:
	if _power_slow_left > 0.0:
		_power_slow_left = maxf(0.0, _power_slow_left - delta)
		if _power_slow_left <= 0.0:
			_power_slow_tier = 0
	if _power_score_left > 0.0:
		_power_score_left = maxf(0.0, _power_score_left - delta)
		if _power_score_left <= 0.0:
			_power_score_tier = 0


## One-line summary for the POWER-UP HUD panel.
func _power_hud_text() -> String:
	var parts: Array[String] = []
	if _power_slow_left > 0.0 and _power_slow_tier > 0:
		parts.append("SLOW x%.2f · %ds" % [Powerups.slow_factor(_power_slow_tier), int(ceil(_power_slow_left))])
	if _power_score_left > 0.0 and _power_score_tier > 0:
		parts.append("SURGE x%d · %ds" % [Powerups.score_multiplier(_power_score_tier), int(ceil(_power_score_left))])
	if _power_shield_charges > 0:
		parts.append("SHIELD x%d" % _power_shield_charges)
	if parts.is_empty():
		return "Next clear: %s" % str(Powerups.NAMES.get(Powerups.pick(_power_clears), "POWER-UP"))
	return "\n".join(parts)


## Called after a line clear in Power-Up Edition. The power-up rotates with
## every clear and its tier comes from the player's total cleared lines.
func _grant_powerup(lines_cleared: int) -> void:
	var id := Powerups.pick(_power_clears)
	_power_clears += 1
	var tier := Powerups.tier_for(lines, lines_cleared)
	match id:
		"slow":
			_power_slow_tier = tier
			_power_slow_left = Powerups.slow_duration(tier)
		"double":
			_power_score_tier = tier
			_power_score_left = Powerups.score_duration(tier)
		"laser":
			_laser_sweep(Powerups.laser_rows(tier))
		"shield":
			if _power_shield_charges <= 0:
				_power_shield_tier = tier
			else:
				_power_shield_tier = maxi(_power_shield_tier, tier)
			_power_shield_charges = mini(Powerups.MAX_SHIELDS,
				_power_shield_charges + Powerups.shield_charges(tier))
	Audio.play("powerup")
	_queue_powerup_banner(id, tier, lines_cleared)


func _queue_powerup_banner(id: String, tier: int, lines_cleared: int) -> void:
	var entry: Dictionary = {
		"kind": "powerup",
		"title": "%s — TIER %d" % [str(Powerups.NAMES.get(id, id)), tier],
		"text": Powerups.describe(id, tier, lines_cleared),
		"fact": str(Powerups.RULES.get(id, "")),
		"color": Powerups.COLORS.get(id, Ui.ACCENT),
	}
	# Keep at most two banners waiting behind the one on screen.
	if _toast_queue.size() < 2:
		_toast_queue.append(entry)
	if not _toast_busy:
		_show_next_toast()


## Lowest `count` rows that still hold at least one block, bottom row first.
func _lowest_occupied_rows(count: int) -> Array[int]:
	var out: Array[int] = []
	if count <= 0 or board == null:
		return out
	for y in range(board.height - 1, -1, -1):
		if out.size() >= count:
			break
		for x in range(board.width):
			if board.cells[y][x] != -1:
				out.append(y)
				break
	return out


## LASER SWEEP: removes the lowest occupied rows straight away. Those rows count
## as cleared lines and score like single-line clears, so the sweep helps both
## survival and the climb toward the goal.
func _laser_sweep(count: int) -> void:
	var rows := _lowest_occupied_rows(count)
	if rows.is_empty():
		return
	board.clear_rows(rows)
	if bool(SaveManager.setting("effects", true)) and view != null:
		view.set_flash(rows)
	var cleared := rows.size()
	lines += cleared
	var level_before := level
	level = 1 + lines / 10
	var points := cleared * 100 * maxi(level, 1)
	if _power_score_left > 0.0 and _power_score_tier > 0:
		points *= Powerups.score_multiplier(_power_score_tier)
	score += points
	if level > level_before:
		Audio.play("levelup")


func _queue_shield_banner(rows_cleared: int, charges_left: int) -> void:
	var entry: Dictionary = {
		"kind": "powerup",
		"title": "SHIELD ABSORBED THE TOP-OUT",
		"text": "Cleared %d bottom row%s · %d charge%s left" % [
			rows_cleared, "" if rows_cleared == 1 else "s",
			charges_left, "" if charges_left == 1 else "s"],
		"fact": str(Powerups.RULES.get("shield", "")),
		"color": Powerups.COLORS.get("shield", Ui.GOOD),
	}
	if _toast_queue.size() < 2:
		_toast_queue.append(entry)
	if not _toast_busy:
		_show_next_toast()


## SHIELD absorbs a top-out: consumes one stored charge, clears the lowest
## occupied rows and lets the run continue. `from_spawn` is true when the
## piece had no room at the spawn point (as opposed to locking above the
## ceiling). Returns true when play was rescued.
func _shield_rescue(from_spawn: bool) -> bool:
	if _power_shield_charges <= 0:
		return false
	var rows_to_clear := Powerups.shield_rows(maxi(1, _power_shield_tier))
	_power_shield_charges -= 1
	if _power_shield_charges <= 0:
		_power_shield_tier = 0
	_clearing = 0.0
	_combo = -1
	hold_used = false
	var cleared := 0
	var rows := _lowest_occupied_rows(rows_to_clear)
	if not rows.is_empty():
		board.clear_rows(rows)
		if bool(SaveManager.setting("effects", true)) and view != null:
			view.set_flash(rows)
		cleared = rows.size()
		lines += cleared
		var level_before := level
		level = 1 + lines / 10
		score += cleared * 100 * maxi(level, 1)
		if level > level_before:
			Audio.play("levelup")
	Audio.play("powerup")
	_queue_shield_banner(cleared, _power_shield_charges)
	_gravity_timer = 0.0
	_lock_timer = 0.0
	_lock_resets = 0
	if from_spawn and piece_type != "" and board.can_place(_local_blocks(piece_rot), piece_pos):
		# The blocked piece now fits at the spawn point; keep it falling.
		_check_milestones()
		_update_view()
		_update_hud()
		if not _won and lines >= _goal():
			_win_game()
			return false
		return state == "playing"
	# The offending piece is gone (or still has no room): bring in the next one.
	_spawn_next()
	if state == "playing":
		_check_milestones()
		_update_view()
		_update_hud()
		if not _won and lines >= _goal():
			_win_game()
			return false
	return state == "playing"


# ------------------------------------------------------- NES lock / clear

func _lock_nes_piece() -> void:
	# Board.place discards cells above row 0 without ending the game; the NES
	# only ends a game when the next piece cannot spawn.
	board.place(_local_blocks(piece_rot), piece_pos, Tetromino.color_index(piece_type))
	pieces += 1
	_piece_counts[piece_type] = int(_piece_counts.get(piece_type, 0)) + 1
	Audio.play("lock")

	var rows := board.full_rows()
	if rows.is_empty():
		_nes_score_lock(0)
		_spawn_next()
		return

	# Defer row removal so the 5-pass NES animation can play over the
	# still-complete rows. Lines, level and score are updated afterwards,
	# exactly like play states $04-$05.
	_pending_clear_rows = []
	for r in rows:
		_pending_clear_rows.append(int(r))
	_clear_pass = 0
	_clear_timer = 0
	piece_type = ""
	_nes_fall_timer = 0


## Increment the packed-BCD line counter by one and run the classic level
## check. The ROM only tests for a level advance when the units digit is zero
## and compares the level byte against the hundreds/tens digits as if they
## were binary, so levels 10-15 stall until 100 lines and the counter freezes
## periodically at very high line counts.
func _nes_add_line() -> void:
	_nes_lines_lo = (_nes_lines_lo + 1) & 0xFF
	if (_nes_lines_lo & 0x0F) > 9:
		_nes_lines_lo = (_nes_lines_lo + 6) & 0xFF
		if (_nes_lines_lo & 0xF0) >= 0xA0:
			_nes_lines_lo = _nes_lines_lo & 0x0F
			_nes_lines_hi = (_nes_lines_hi + 1) & 0xFF
	if (_nes_lines_lo & 0x0F) == 0:
		var target := ((_nes_lines_hi << 4) | ((_nes_lines_lo >> 4) & 0x0F)) & 0xFF
		var diff := (level - target) & 0xFF
		if diff >= 0x80:  # signed 8-bit result is negative
			level = (level + 1) & 0xFF


## Play state $05: update lines and level first, then soft-drop points, then
## the line-clear score (the NES uses the freshly advanced level for both).
func _nes_score_lock(cleared: int) -> void:
	var level_before := level
	for _i in range(cleared):
		_nes_add_line()
	lines += cleared

	if _soft_progress > 0:
		score = mini(score + Scoring.nes_soft_drop_points(_soft_progress, level), Scoring.NES_MAX_SCORE)
		_soft_progress = 0

	if cleared > 0:
		score = mini(score + Scoring.nes_clear(cleared, level), Scoring.NES_MAX_SCORE)
		if cleared == 4:
			tetrises += 1
			Audio.play("tetris")
		else:
			Audio.play("clear")
		if level != level_before:
			Audio.play("levelup")
		_check_milestones()
		_update_hud()


func _finish_clear() -> void:
	_clear_pass = -1
	_clear_timer = 0
	var cleared := _pending_clear_rows.size()
	if not _pending_clear_rows.is_empty():
		board.clear_rows(_pending_clear_rows)
		_pending_clear_rows = []
	_nes_score_lock(cleared)
	if not _won and lines >= _goal():
		_win_game()
		return
	if lines >= NES_KILL_LINES:
		# The score-add loop now overruns VBlank. The screen freezes and starts
		# producing artifacts; the result panel appears shortly afterwards.
		_crash = true
		_crash_frame = 0
		piece_type = ""
		return
	_spawn_next()


func _check_milestones() -> void:
	# Party and LAN runs are throwaway races: they never mark milestones or
	# touch the single-player save.
	if _multiplayer():
		return
	var snapshot := {
		"level": level,
		"score": score,
		"lines": lines,
		"tetrises": tetrises,
		"tspins": tspins,
		"combo": maxi(_max_combo, 0),
	}
	var achieved: Dictionary = SaveManager.achieved_milestones()
	# Power-Up Edition uses the modern rules and climbs the same milestone
	# ladder as Champions Edition.
	var milestone_mode := "champions" if mode == MODE_POWERUP else mode
	var fresh: Array = Milestones.check(milestone_mode, snapshot, achieved)
	if fresh.is_empty():
		return
	for entry in fresh:
		SaveManager.mark_milestone(str(entry["id"]))
		_session_milestones.append(entry)
		# Classic Edition stays a clean retro screen: milestones are
		# still recorded, but no overlay interrupts the screen.
		if _modern():
			_toast_queue.append(entry)
	SaveManager.save()
	if _modern() and not _toast_busy:
		_show_next_toast()

# ---------------------------------------------------------------- visuals

func _update_view() -> void:
	if mode == MODE_CLASSIC:
		if classic_view == null:
			return
		classic_view.piece_type = piece_type
		classic_view.piece_blocks = _blocks()
		classic_view.next_type = Tetromino.nes_type(_nes_next_id) if _nes_next_id >= 0 else ""
		classic_view.level = level
		classic_view.lines = lines
		classic_view.score = score
		classic_view.best_score = maxi(10000, _best_cache)
		classic_view.stats = _piece_counts
		classic_view.clearing_rows = _pending_clear_rows
		classic_view.clear_pass = _clear_pass
		classic_view.curtain_row = _curtain_row
		classic_view.crash = _crash
		classic_view.crash_frame = _crash_frame
		# ClassicView only repaints the layers whose state actually changed.
		classic_view.sync()
		return

	if view == null:
		return
	var blocks := _blocks()
	var ghost: Array[Vector2i] = []
	if _modern() and piece_type != "":
		var distance := board.drop_distance(Tetromino.blocks(piece_type, piece_rot), piece_pos)
		for b in blocks:
			ghost.append(Vector2i(b.x, b.y + distance))
	if _hold_view:
		_hold_view.set_piece(hold_type, hold_used and hold_type != "")
	for i in range(_next_views.size()):
		var t: String = next_queue[i] if i < next_queue.size() else ""
		_next_views[i].set_piece(t)
	view.set_state(piece_type, blocks, ghost, _modern())
	# The stack layer repaints only when the board grid actually changed.
	view.refresh_stack()


func _update_hud() -> void:
	if mode == MODE_CLASSIC:
		# ClassicView.sync() (called from _update_view) owns its HUD layer.
		return
	if _score_label == null:
		return
	var resized := false
	if score != _hud_score:
		_hud_score = score
		_score_label.text = _num(score)
		resized = true
	if level != _hud_level:
		_hud_level = level
		_level_label.text = str(level)
		resized = true
	if lines != _hud_lines:
		_hud_lines = lines
		_lines_label.text = str(lines)
		resized = true
	var clock := _clock(elapsed)
	if clock != _hud_time:
		_hud_time = clock
		_time_label.text = clock
	if pieces != _hud_pieces or tetrises != _hud_tetrises:
		_hud_pieces = pieces
		_hud_tetrises = tetrises
		_pieces_label.text = "%d pieces · %d four-line clears" % [pieces, tetrises]
	if _best_label != null:
		var best_text := _num(maxi(_best_cache, 0))
		if best_text != _hud_best_text:
			_hud_best_text = best_text
			_best_label.text = best_text
	if _goal_label != null:
		var target := _goal()
		var now := mini(lines, target)
		if now != _hud_goal_now or target != _hud_goal_target:
			_hud_goal_now = now
			_hud_goal_target = target
			_goal_label.text = "%d / %d" % [now, target]
			resized = true
	if _power_label != null:
		var power_text := _power_hud_text()
		if power_text != _hud_power_text:
			_hud_power_text = power_text
			_power_label.text = power_text
	if resized and _play_holder != null and _play_row != null and not _touch_portrait():
		# Only remeasure the row when a number actually grew or shrank, never
		# on idle ticks. Growing score labels can widen the row; keep it centred.
		var measured := _play_row.get_combined_minimum_size()
		if measured != _play_holder.custom_minimum_size:
			_play_holder.custom_minimum_size = measured


func _num(n: int) -> String:
	var s := str(maxi(n, 0))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out


## The NES draws the packed-BCD line counter directly: one tile for the high
## byte, then the tens and units nibbles. Small counts therefore look like
## "008"; after 999 the high byte shows tile values A-F.
func _nes_lines_text() -> String:
	var units := _nes_lines_lo & 0x0F
	var tens := (_nes_lines_lo >> 4) & 0x0F
	var high := "?"
	if _nes_lines_hi < 10:
		high = str(_nes_lines_hi)
	elif _nes_lines_hi < 16:
		high = "ABCDEF"[_nes_lines_hi - 10]
	return "%s%d%d" % [high, tens, units]


func _clock(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [total / 60, total % 60]

# ------------------------------------------------------------------ pause

func _toggle_pause() -> void:
	if state == "playing":
		state = "paused"
		_release_touch()
		_build_pause_overlay()
	elif state == "paused" and not _party_handoff and not (_lan and _lan_overlay_kind != ""):
		# A LAN tournament waiting panel is not a pause menu: ESC cannot resume it.
		state = "playing"
		_move_dir = 0
		_move_timer = 0.0
		_clear_overlay()


func _build_pause_overlay() -> void:
	_clear_overlay()
	_overlay.visible = true
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var panel := Ui.panel(Color("111b30"), 16, 26)
	panel.custom_minimum_size = Vector2(440, 0)
	center.add_child(panel)
	var box := Ui.vbox(14)
	panel.add_child(box)
	var title := Ui.title("PAUSED", 44)
	box.add_child(title)
	box.add_child(Ui.label("Score %s · Level %d · %s lines" % [_num(score), level, str(lines)], 17, Ui.MUTED))
	box.add_child(Ui.spacer(10))

	var resume := Ui.button("RESUME", 22)
	resume.pressed.connect(_toggle_pause)
	box.add_child(resume)

	if not _lan:
		# Party turns and solo runs can restart from scratch; in a LAN match a
		# restart would leave the other players with stale progress, so only
		# leaving is offered there.
		var restart_text := "RESTART TURN" if _party else "RESTART RUN"
		var restart := Ui.button(restart_text, 20, false)
		restart.pressed.connect(func() -> void: get_tree().reload_current_scene())
		box.add_child(restart)
	elif NetPlay.is_host and NetPlay.session_active:
		# The host can go back to the lobby without dropping anyone, so a new
		# player can join or the match can be restarted.
		var lobby := Ui.button("RETURN TO LOBBY", 20, true)
		lobby.pressed.connect(_show_lan_host_return_confirm.bind("pause"))
		box.add_child(lobby)
		var host_note := Ui.wrapped(
			"Returning to the lobby ends this match for everyone but keeps every player connected. "
			+ "Leaving as host closes the LAN game for everyone.", 12, Ui.MUTED)
		host_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		host_note.custom_minimum_size = Vector2(400, 0)
		box.add_child(host_note)

	var quit_text := "LEAVE MATCH" if _lan else "MAIN MENU"
	var quit := Ui.button(quit_text, 20, false)
	if _lan:
		if NetPlay.is_host and NetPlay.session_active:
			quit.pressed.connect(_show_lan_host_leave_confirm.bind("pause"))
		else:
			quit.pressed.connect(_leave_multiplayer)
	else:
		quit.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	box.add_child(quit)

	resume.grab_focus()


func _clear_overlay() -> void:
	_overlay.visible = false
	for child in _overlay.get_children():
		child.queue_free()

# -------------------------------------------------------------- game over

func _game_over(from_spawn: bool = false) -> void:
	if state == "over" or state == "won":
		return
	# Power-Up Edition: a stored SHIELD charge absorbs the top-out instead of
	# ending the run. It clears the lowest rows and play continues.
	if _powerups() and _power_shield_charges > 0:
		if _shield_rescue(from_spawn) or state == "won":
			return
	state = "over"
	_release_touch()
	if not _crash:
		Audio.play("gameover")
	_check_milestones()

	_win_recorded = false
	_win_sync_id = ""
	_win_result = {
		"mode": mode,
		"score": score,
		"level": level,
		"lines": lines,
		"duration": int(elapsed),
		"date": Time.get_date_string_from_system(),
		"tetrises": tetrises,
		"tspins": tspins,
		"combo": maxi(_max_combo, 0),
		"pieces": pieces,
	}
	if _multiplayer():
		_finish_multiplayer(false)
		return

	_over_pending = true
	if mode == MODE_CLASSIC and not _crash:
		# The NES draws a curtain down the playfield before showing the result.
		_curtain_row = 0
		_update_view()
		var tween := create_tween()
		tween.tween_method(_set_curtain, 0.0, 20.0, 1.35)
		tween.tween_callback(func() -> void:
			_over_pending = false
			_show_game_over())
	else:
		_over_pending = false
		_show_game_over()


func _set_curtain(value: float) -> void:
	_curtain_row = int(value)
	if classic_view:
		classic_view.curtain_row = _curtain_row
		classic_view.sync()


## Game-over summary. The run is stored once the player chooses which saved
## name (or new name) goes on the local leaderboard, the same way a win is.
func _show_game_over() -> void:
	_clear_overlay()
	_overlay.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(panel)
	var box := Ui.vbox(10)
	panel.add_child(box)

	var heading := "KILL SCREEN" if _crash else "GAME OVER"
	box.add_child(Ui.title(heading, 40, Ui.BAD))
	box.add_child(Ui.title(_num(score), 46, Ui.GOLD))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 4)
	_add_stat_row(grid, "Level", str(level))
	_add_stat_row(grid, "Lines", str(lines))
	_add_stat_row(grid, "Time", _clock(elapsed))
	_add_stat_row(grid, "Pieces", str(pieces))
	_add_stat_row(grid, "Four-line clears", str(tetrises))
	_add_stat_row(grid, "T-spins", str(tspins))
	var grid_center := CenterContainer.new()
	grid_center.add_child(grid)
	box.add_child(grid_center)

	if score > int(SaveManager.personal_best(mode).get("score", 0)):
		var best := Ui.label("NEW PERSONAL BEST!", 22, Ui.GOLD)
		best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(best)

	if not _session_milestones.is_empty():
		var names: Array[String] = []
		for entry in _session_milestones:
			names.append("• " + str(entry["title"]))
		var ms := Ui.label("Milestones this run:\n" + "\n".join(names), 16, Ui.PURPLE)
		ms.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(ms)

	box.add_child(Ui.spacer(2))
	_build_name_section(box)

	box.add_child(Ui.spacer(4))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)
	var retry := Ui.button("RETRY", 18, false, 220)
	retry.custom_minimum_size = Vector2(220, 46)
	retry.pressed.connect(func() -> void: _leave_finish(true))
	actions.add_child(retry)
	var menu := Ui.button("MAIN MENU", 18, false, 220)
	menu.custom_minimum_size = Vector2(220, 46)
	menu.pressed.connect(func() -> void: _leave_finish(false))
	actions.add_child(menu)
	if _win_name_field != null:
		_win_name_field.grab_focus()


func _add_stat_row(grid: GridContainer, key: String, value: String) -> void:
	grid.add_child(Ui.label(key, 16, Ui.MUTED))
	var v := Ui.label(value, 16, Ui.TEXT)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(v)

# ----------------------------------------------------------- win / victory

## Declares the run a victory once the mode's line goal is met. The run is not
## stored yet: the victory overlay first asks which name belongs on the local
## leaderboard (an existing one or a freshly typed one).
func _win_game() -> void:
	if state == "over" or state == "won":
		return
	state = "won"
	_release_touch()
	_won = true
	_win_recorded = false
	_win_sync_id = ""
	Audio.play("win")
	_check_milestones()
	_win_result = {
		"mode": mode,
		"score": score,
		"level": level,
		"lines": lines,
		"duration": int(elapsed),
		"date": Time.get_date_string_from_system(),
		"tetrises": tetrises,
		"tspins": tspins,
		"combo": maxi(_max_combo, 0),
		"pieces": pieces,
		"won": true,
	}
	if _multiplayer():
		_finish_multiplayer(true)
		return
	_show_win_overlay()


func _show_win_overlay() -> void:
	_clear_overlay()
	_overlay.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(panel)
	var box := Ui.vbox(10)
	panel.add_child(box)

	box.add_child(Ui.title("RUN COMPLETE!", 42, Ui.GOLD))
	box.add_child(Ui.label("%s — %d line goal reached" % [
		Branding.mode_name(mode), Branding.win_lines(mode)], 15, Ui.ACCENT))
	var score_row := CenterContainer.new()
	score_row.add_child(Ui.label(_num(score), 46, Ui.GOLD))
	box.add_child(score_row)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 4)
	_add_stat_row(grid, "Level", str(level))
	_add_stat_row(grid, "Lines", str(lines))
	_add_stat_row(grid, "Time", _clock(elapsed))
	_add_stat_row(grid, "Pieces", str(pieces))
	_add_stat_row(grid, "Four-line clears", str(tetrises))
	_add_stat_row(grid, "T-spins", str(tspins))
	var grid_center := CenterContainer.new()
	grid_center.add_child(grid)
	box.add_child(grid_center)

	box.add_child(Ui.spacer(2))
	_build_name_section(box)

	box.add_child(Ui.spacer(4))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)
	var retry := Ui.button("PLAY AGAIN", 18, false, 220)
	retry.custom_minimum_size = Vector2(220, 46)
	retry.pressed.connect(func() -> void: _leave_finish(true))
	actions.add_child(retry)
	var menu := Ui.button("MAIN MENU", 18, false, 220)
	menu.custom_minimum_size = Vector2(220, 46)
	menu.pressed.connect(func() -> void: _leave_finish(false))
	actions.add_child(menu)

	if _win_name_field != null:
		_win_name_field.grab_focus()


## Centres a finish panel on the overlay. On short screens it scrolls instead
## of clipping the top and bottom of the summary.
func _finish_center() -> CenterContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_overlay.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	scroll.add_child(margin)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(center)
	return center


## Shared by the game-over and victory overlays: pick one of the saved
## leaderboard names (at most SaveManager.MAX_NAMES) or type a new one.
func _build_name_section(parent: VBoxContainer) -> void:
	_win_name_section = Ui.vbox(8)
	parent.add_child(_win_name_section)
	_win_name_section.add_child(Ui.section("WHO GOES ON THE LOCAL LEADERBOARD?", 14))
	var save_text := "SAVE WIN" if bool(_win_result.get("won", false)) else "SAVE SCORE"
	_win_name_section.add_child(Ui.wrapped(
		"Pick a saved name (up to %d are kept) to put this run on the board under it straight away, "
		% SaveManager.MAX_NAMES
		+ "or type a new name and press %s." % save_text, 13, Ui.MUTED))

	var names := SaveManager.known_names()
	if not names.is_empty():
		var pick := GridContainer.new()
		pick.columns = 3
		pick.add_theme_constant_override("h_separation", 8)
		pick.add_theme_constant_override("v_separation", 8)
		for known in names:
			var b := Ui.button(known, 14, false, 168)
			b.custom_minimum_size = Vector2(168, 38)
			b.tooltip_text = "Save this run as %s" % known
			b.pressed.connect(func() -> void:
				if not _win_recorded:
					_record_finish(known))
			pick.add_child(b)
		var pick_center := CenterContainer.new()
		pick_center.add_child(pick)
		_win_name_section.add_child(pick_center)

	var entry_row := HBoxContainer.new()
	entry_row.add_theme_constant_override("separation", 8)
	_win_name_section.add_child(entry_row)
	_win_name_field = LineEdit.new()
	_win_name_field.text = SaveManager.player_name()
	_win_name_field.max_length = SaveManager.MAX_NAME_LENGTH
	_win_name_field.placeholder_text = "new or existing name"
	_win_name_field.custom_minimum_size = Vector2(0, 42)
	_win_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_name_field.add_theme_font_size_override("font_size", 17)
	_win_name_field.add_theme_color_override("font_color", Ui.TEXT)
	_win_name_field.add_theme_color_override("font_placeholder_color", Color(Ui.MUTED, 0.75))
	_win_name_field.add_theme_stylebox_override("normal", Ui.field_style(false))
	_win_name_field.add_theme_stylebox_override("focus", Ui.field_style(true))
	_win_name_field.text_submitted.connect(func(_t: String) -> void:
		if _win_name_field != null:
			_record_finish(_win_name_field.text))
	entry_row.add_child(_win_name_field)
	_win_save_btn = Ui.button(save_text, 15, true, 170)
	_win_save_btn.custom_minimum_size = Vector2(170, 42)
	_win_save_btn.pressed.connect(func() -> void:
		if _win_name_field != null:
			_record_finish(_win_name_field.text))
	entry_row.add_child(_win_save_btn)

	_win_status = Ui.wrapped("", 13, Ui.MUTED)
	_win_status.visible = false
	parent.add_child(_win_status)


## Stores the finished run under the chosen name. Kept under its original name
## for the victory-screen tests; game over and victory share this path.
func _record_win(chosen: String) -> void:
	_record_finish(chosen)


func _record_finish(chosen: String) -> void:
	if _multiplayer():
		return
	if _win_recorded or not (state == "won" or state == "over") or _win_result.is_empty():
		return
	var clean := chosen.strip_edges()
	if clean.is_empty():
		if _win_status != null:
			_win_status.visible = true
			_win_status.text = "Type a name first — the run is not saved until a name is chosen."
			_win_status.add_theme_color_override("font_color", Ui.BAD)
		if _win_name_field != null:
			_win_name_field.grab_focus()
		return
	var report := SaveManager.record_game(_win_result, clean)
	if not bool(report.get("accepted", false)):
		if _win_status != null:
			_win_status.visible = true
			_win_status.text = "This result could not be recorded (failed the local sanity check)."
			_win_status.add_theme_color_override("font_color", Ui.BAD)
		return
	_win_recorded = true
	_best_cache = int(SaveManager.personal_best(mode).get("score", 0))
	var entry: Dictionary = report["entry"]
	_win_sync_id = str(entry.get("sync_id", ""))
	if _win_name_section != null:
		_win_name_section.visible = false
	if _win_status != null:
		_win_status.visible = true
		if bool(report.get("recorded", false)):
			_win_status.add_theme_color_override("font_color", Ui.GOOD)
			var saved_as := str(entry.get("name", clean))
			var text := "Saved to the local leaderboard as %s." % saved_as
			var evicted := str(report.get("evicted_name", ""))
			if not evicted.is_empty() and evicted != saved_as:
				text += " Name list is full (%d) — oldest name \"%s\" was replaced." % [SaveManager.MAX_NAMES, evicted]
			_win_status.text = text
		else:
			_win_status.add_theme_color_override("font_color", Ui.MUTED)
			_win_status.text = "No score to record for this run."


## Leaving the finish overlay without pressing SAVE still keeps the run: it is
## stored under the name in the field (or the current player name if blank).
func _leave_finish(retry: bool) -> void:
	if not _win_recorded and not _win_result.is_empty() and (state == "won" or state == "over"):
		var fallback := ""
		if _win_name_field != null:
			fallback = _win_name_field.text.strip_edges()
		if fallback.is_empty():
			fallback = SaveManager.player_name()
		_record_finish(fallback)
	if retry:
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

# ---------------------------------------------------------- multiplayer UI

## Small live opponents panel in the left column during a LAN match.
func _build_lan_panel(parent: VBoxContainer) -> void:
	var panel := Ui.panel()
	var box := Ui.vbox(4)
	box.add_child(Ui.section("TOURNAMENT" if NetPlay.tournament else "OPPONENTS", 13))
	_lan_players_box = Ui.vbox(3)
	box.add_child(_lan_players_box)
	panel.add_child(box)
	parent.add_child(panel)
	_update_lan_panel()


func _update_lan_panel() -> void:
	if _lan_players_box == null or not is_instance_valid(_lan_players_box):
		return
	for child in _lan_players_box.get_children():
		child.queue_free()
	var me := NetPlay.local_id()
	var target := NetPlay.goal if NetPlay.goal > 0 else MatchRules.GOAL
	# Tournaments (up to 8 entrants) and big lobbies use one compact line per
	# player so the left column never overflows the 720 px reference height.
	var compact := NetPlay.tournament or NetPlay.order.size() > 4
	for id in NetPlay.order:
		if not NetPlay.players.has(id):
			continue
		var p: Dictionary = NetPlay.players[id]
		var is_me := int(id) == me
		var name_text := str(p.get("name", "PLAYER"))
		if is_me:
			name_text += " (YOU)"
		var suffix := ""
		var gold := bool(p.get("won", false))
		if NetPlay.tournament:
			var info := NetPlay.tournament_match_for(int(id))
			if NetPlay.match_over:
				suffix = " · CHAMP" if NetPlay.champion_id == int(id) else " · OUT"
				gold = NetPlay.champion_id == int(id)
			elif info.is_empty():
				suffix = " · OUT"
			elif bool(info.get("bye", false)):
				suffix = " · BYE"
			elif bool(info.get("lost_match", false)):
				suffix = " · OUT"
			elif bool(info.get("won_match", false)):
				suffix = " · WON"
				gold = true
			elif bool(p.get("finished", false)):
				suffix = " · DONE"
		elif bool(p.get("won", false)):
			suffix = " · WON"
		elif bool(p.get("finished", false)):
			suffix = " · OUT"
		var color := Ui.ACCENT if is_me else (Ui.GOLD if gold else Ui.TEXT)
		if compact:
			var rowc := Ui.label("%s%s  %d/%d" % [name_text.left(13), suffix, int(p.get("lines", 0)), target], 11, color)
			rowc.clip_text = true
			_lan_players_box.add_child(rowc)
		else:
			var row := Ui.label(name_text.left(18) + suffix, 11, color)
			row.clip_text = true
			_lan_players_box.add_child(row)
			_lan_players_box.add_child(Ui.label("%d/%d · %s" % [
				int(p.get("lines", 0)), target, Ui.fmt(int(p.get("score", 0)))], 11, Ui.MUTED))


## Live standings derived from the LAN roster (final standings come from NetPlay).
func _lan_live_standings() -> Array:
	var entries: Array = []
	for id in NetPlay.order:
		if not NetPlay.players.has(id):
			continue
		var p: Dictionary = NetPlay.players[id]
		var finished := bool(p.get("finished", false))
		var won := bool(p.get("won", false))
		entries.append({
			"id": int(id), "name": str(p.get("name", "PLAYER")),
			"lines": int(p.get("lines", 0)), "score": int(p.get("score", 0)),
			"elapsed": float(p.get("elapsed", 0.0)),
			"won": won,
			# Topped-out players rank below anyone still running the race.
			"eliminated": finished and not won,
		})
	return MatchRules.rank_entries(entries)


func _lan_sig() -> String:
	var parts: Array[String] = []
	for id in NetPlay.order:
		if NetPlay.players.has(id):
			var p: Dictionary = NetPlay.players[id]
			parts.append("%d:%s:%s:%d" % [int(id), str(p.get("finished", false)),
				str(p.get("won", false)), int(p.get("rank", 0))])
	if NetPlay.tournament:
		var wins: Array[String] = []
		var rounds: Array = NetPlay.bracket.get("rounds", [])
		for r in range(rounds.size()):
			var list: Array = rounds[r]
			for mi in range(list.size()):
				var m: Dictionary = list[mi]
				if bool(m.get("done", false)):
					wins.append("%d.%d=%d" % [r, mi, int(m.get("winner", -1))])
		parts.append("t%d:[%s]:%d:%s" % [NetPlay.tour_round, ",".join(wins),
			NetPlay.champion_id, str(NetPlay.match_over)])
	return ",".join(parts)


## Shared standings table: rank, name, lines, score, time.
func _add_standings(parent: VBoxContainer, standings: Array, highlight_id: int = -99) -> void:
	if standings.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 5)
	for raw in standings:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = raw
		var rank := int(e.get("rank", 0))
		var pending := bool(e.get("pending", false))
		var is_highlight := int(e.get("id", -99)) == highlight_id
		var name_text := str(e.get("name", "PLAYER"))
		if is_highlight:
			name_text += " (YOU)"
		grid.add_child(Ui.label("#%d" % rank if rank > 0 else "-", 15, Ui.GOLD if rank == 1 else Ui.MUTED))
		grid.add_child(Ui.label(name_text.left(18), 15, Ui.ACCENT if is_highlight else Ui.TEXT))
		grid.add_child(Ui.label("pending" if pending else "%d lines" % int(e.get("lines", 0)), 15, Ui.MUTED if pending else Ui.TEXT))
		grid.add_child(Ui.label("-" if pending else Ui.fmt(int(e.get("score", 0))), 15, Ui.MUTED if pending else Ui.GOLD))
		grid.add_child(Ui.label("-" if pending else Ui.clock(float(e.get("elapsed", 0.0))), 15, Ui.MUTED))
	var grid_center := CenterContainer.new()
	grid_center.add_child(grid)
	parent.add_child(grid_center)


# -------------------------------------------------------- Pass & Play party

## Shown before each player's turn (and the first thing after loading the game
## scene in a party). The run is frozen until the current player presses START.
func _show_party_handoff() -> void:
	if not _party:
		return
	state = "paused"
	_party_handoff = true
	_release_touch()
	_clear_overlay()
	_overlay.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	if PartyManager.tournament:
		_show_tour_handoff_body()
		return

	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(panel)
	var box := Ui.vbox(10)
	panel.add_child(box)

	box.add_child(Ui.title("PASS & PLAY", 20, Ui.GOLD))
	box.add_child(Ui.title(PartyManager.current_player(), 42, Ui.TEXT))
	var sub := Ui.label("Player %d of %d · %s · first to %d lines" % [
		PartyManager.turn + 1, PartyManager.players.size(),
		MatchRules.mode_title(PartyManager.mode), PartyManager.goal], 16, Ui.ACCENT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var rules := Ui.wrapped(MatchRules.mode_rules(PartyManager.mode, PartyManager.goal), 14, Ui.MUTED)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.custom_minimum_size = Vector2(520, 0)
	box.add_child(rules)

	var played: Array[String] = []
	for i in range(PartyManager.players.size()):
		if PartyManager.has_result(i):
			var r: Dictionary = PartyManager.results[i]
			played.append("%s — %d lines · %s%s" % [
				PartyManager.players[i], int(r.get("lines", 0)), _num(int(r.get("score", 0))),
				" · GOAL" if bool(r.get("won", false)) else " · TOPPED OUT"])
	if not played.is_empty():
		var prev := Ui.label("Already played:\n" + "\n".join(played), 13, Ui.MUTED)
		prev.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(prev)

	box.add_child(Ui.spacer(4))
	var start := Ui.button("START MY TURN", 22)
	start.pressed.connect(_begin_party_turn)
	box.add_child(start)
	var quit := Ui.button("LEAVE PARTY", 18, false)
	quit.pressed.connect(_leave_multiplayer)
	box.add_child(quit)
	start.grab_focus()


## Handoff panel for a Pass & Play tournament bout: who plays now, against
## whom, which round, and (for the second run of a bout) the mark to beat.
func _show_tour_handoff_body() -> void:
	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(700, 0)
	center.add_child(panel)
	var box := Ui.vbox(8)
	panel.add_child(box)

	box.add_child(Ui.title("PASS & PLAY TOURNAMENT", 20, Ui.GOLD))
	box.add_child(Ui.title("%s · %s" % [PartyManager.tournament_round_name(),
		MatchRules.mode_title(PartyManager.mode)], 16, Ui.ACCENT))
	box.add_child(Ui.title(PartyManager.current_player(), 42, Ui.TEXT))

	var opponent := PartyManager.tournament_opponent_name()
	var sub_text := "Last player standing · %d–%d players" % [MatchRules.MIN_PLAYERS, MatchRules.MAX_PLAYERS]
	if not opponent.is_empty():
		var vs := "Round %d of %d · %s vs %s · first to %d lines" % [
			PartyManager.round_index + 1, PartyManager.bracket_rounds(), PartyManager.current_player(),
			opponent, PartyManager.goal]
		if PartyManager.leg == 0:
			vs += "\nYou run first — set the mark for %s." % opponent.left(18)
		else:
			var first_run := PartyManager.first_leg_result()
			vs += "\nBeat the mark — %s: %s" % [
				opponent.left(18), _bout_run_text(first_run) if not first_run.is_empty() else "no result"]
		sub_text = vs
	var sub := Ui.wrapped(sub_text, 15, Ui.ACCENT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.custom_minimum_size = Vector2(620, 0)
	box.add_child(sub)
	var rules := Ui.wrapped(MatchRules.mode_rules(PartyManager.mode, PartyManager.goal), 13, Ui.MUTED)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules.custom_minimum_size = Vector2(620, 0)
	box.add_child(rules)

	var lines := PartyManager.bracket_lines()
	if not lines.is_empty():
		box.add_child(Ui.spacer(2))
		box.add_child(Ui.section("BRACKET", 13))
		for line in lines:
			var ll := Ui.wrapped(line, 12, Ui.MUTED)
			ll.custom_minimum_size = Vector2(620, 0)
			box.add_child(ll)

	box.add_child(Ui.spacer(4))
	var start := Ui.button("START MY RUN", 22)
	start.pressed.connect(_begin_party_turn)
	box.add_child(start)
	var quit := Ui.button("LEAVE TOURNAMENT", 18, false)
	quit.pressed.connect(_leave_multiplayer)
	box.add_child(quit)
	start.grab_focus()


## "40 lines · 12,345 points · 01:23 · GOAL" style one-line summary of a run.
func _bout_run_text(result: Dictionary) -> String:
	var tail := "GOAL" if bool(result.get("won", false)) else "TOPPED OUT"
	return "%d lines · %s points · %s · %s" % [
		int(result.get("lines", 0)), _num(int(result.get("score", 0))),
		_clock(float(result.get("elapsed", 0.0))), tail]


## Unfreezes the board once the current party player is ready.
func _begin_party_turn() -> void:
	if not _party or state != "paused":
		return
	_party_handoff = false
	state = "playing"
	_move_dir = 0
	_move_timer = 0.0
	_gravity_timer = 0.0
	_lock_timer = 0.0
	_clear_overlay()


## Shows the finished turn and either hands over to the next player or, after
## the last turn, presents the ranked party standings.
func _show_party_result(won: bool) -> void:
	_clear_overlay()
	_overlay.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	if PartyManager.tournament:
		_show_tour_result(won)
		return

	var last := PartyManager.is_last_turn()
	var standings: Array = PartyManager.standings() if last else []

	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var box := Ui.vbox(10)
	panel.add_child(box)

	if last:
		box.add_child(Ui.title("PARTY COMPLETE!", 22, Ui.ACCENT))
		var has_winner := not standings.is_empty() and typeof(standings[0]) == TYPE_DICTIONARY \
			and bool((standings[0] as Dictionary).get("won", false))
		if has_winner:
			var winner_name := str((standings[0] as Dictionary).get("name", PartyManager.current_player()))
			box.add_child(Ui.title("%s WINS!" % winner_name.left(18).to_upper(), 40, Ui.GOLD))
		else:
			# Topping out loses: when nobody reached the goal there is no winner.
			box.add_child(Ui.title("NO WINNER", 40, Ui.BAD))
			var why := Ui.wrapped("Everyone topped out — nobody reached the %d-line goal." % PartyManager.goal, 15, Ui.ACCENT)
			why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			why.custom_minimum_size = Vector2(560, 0)
			box.add_child(why)
	else:
		box.add_child(Ui.title("GOAL REACHED!" if won else "TOPPED OUT", 38,
			Ui.GOLD if won else Ui.BAD))
		box.add_child(Ui.title("%s — TURN COMPLETE" % PartyManager.current_player().left(18), 20, Ui.ACCENT))

	var summary := Ui.label("%d lines · %s points · %s" % [lines, _num(score), _clock(elapsed)], 16, Ui.TEXT)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(summary)

	if last:
		box.add_child(Ui.spacer(2))
		var head := Ui.section("FINAL STANDINGS", 14)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(head)
		_add_standings(box, standings)
		box.add_child(Ui.spacer(4))
		var actions := Ui.hbox(10)
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(actions)
		var rematch := Ui.button("REMATCH", 18, true, 220)
		rematch.custom_minimum_size = Vector2(220, 46)
		rematch.pressed.connect(_party_rematch)
		actions.add_child(rematch)
		var menu := Ui.button("LEAVE PARTY", 18, false, 220)
		menu.custom_minimum_size = Vector2(220, 46)
		menu.pressed.connect(_leave_multiplayer)
		actions.add_child(menu)
		rematch.grab_focus()
	else:
		var next_name := str(PartyManager.players[mini(PartyManager.turn + 1, PartyManager.players.size() - 1)])
		var nxt := Ui.label("Next up: player %d — %s" % [PartyManager.turn + 2, next_name.left(18)], 18, Ui.GOLD)
		nxt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(nxt)
		box.add_child(Ui.spacer(4))
		var go := Ui.button("PASS TO %s" % next_name.left(16).to_upper(), 22)
		go.pressed.connect(_party_next_turn)
		box.add_child(go)
		var quit := Ui.button("LEAVE PARTY", 18, false)
		quit.pressed.connect(_leave_multiplayer)
		box.add_child(quit)
		go.grab_focus()


## Tournament result panel. Three shapes:
##  * final just decided   -> champion presentation, bracket, standings, rematch;
##  * first run of a bout  -> hand the device to the opponent for the second run;
##  * second run finished  -> bout verdict and the next match on the bracket.
func _show_tour_result(_won: bool) -> void:
	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(680, 0)
	center.add_child(panel)
	var box := Ui.vbox(8)
	panel.add_child(box)

	var summary := Ui.label("%d lines · %s points · %s" % [lines, _num(score), _clock(elapsed)], 15, Ui.TEXT)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	if PartyManager.tournament_complete():
		var champ := PartyManager.champion_name()
		box.add_child(Ui.title("TOURNAMENT CHAMPION!" if not champ.is_empty() else "TOURNAMENT COMPLETE",
			22, Ui.ACCENT))
		if champ.is_empty():
			box.add_child(Ui.title("NO CHAMPION", 40, Ui.BAD))
		else:
			box.add_child(Ui.title("%s WINS!" % champ.left(18).to_upper(), 40, Ui.GOLD))
		box.add_child(summary)
		# When the deciding bout ended on a first-leg top-out, show who ran and
		# who advanced without needing a second run.
		if not PartyManager.match_history.is_empty():
			var last_rec: Dictionary = PartyManager.match_history.back()
			var last_first: Dictionary = last_rec.get("first", {})
			if bool(last_rec.get("skipped", false)) and not last_first.is_empty():
				var lf_row := Ui.label("%s — %s" % [
					str(last_first.get("name", "PLAYER A")).left(18), _bout_run_text(last_first)], 14, Ui.TEXT)
				lf_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				box.add_child(lf_row)
				var skip_idx := int(last_rec.get("b", -1))
				var skip_name := str(PartyManager.players[skip_idx]) \
					if skip_idx >= 0 and skip_idx < PartyManager.players.size() else ""
				var lf_skip := Ui.label("%s — through (opponent topped out)" % skip_name.left(18), 14, Ui.GOLD)
				lf_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				box.add_child(lf_skip)
		box.add_child(Ui.spacer(2))
		var head := Ui.section("BRACKET", 13)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(head)
		for line in PartyManager.bracket_lines():
			var bl := Ui.wrapped(line, 12, Ui.MUTED)
			bl.custom_minimum_size = Vector2(620, 0)
			box.add_child(bl)
		var shead := Ui.section("FINAL STANDINGS", 13)
		shead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(shead)
		_add_standings(box, PartyManager.tournament_standings())
		box.add_child(Ui.spacer(4))
		var actions := Ui.hbox(10)
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(actions)
		var rematch := Ui.button("REMATCH", 18, true, 220)
		rematch.custom_minimum_size = Vector2(220, 46)
		rematch.pressed.connect(_party_rematch)
		actions.add_child(rematch)
		var menu := Ui.button("LEAVE TOURNAMENT", 18, false, 220)
		menu.custom_minimum_size = Vector2(220, 46)
		menu.pressed.connect(_leave_multiplayer)
		actions.add_child(menu)
		rematch.grab_focus()
		return

	if PartyManager.leg == 0:
		# First run of the bout: hand the device over to the opponent.
		box.add_child(Ui.title("GOAL REACHED!" if _won else "TOPPED OUT", 36, Ui.GOLD if _won else Ui.BAD))
		box.add_child(Ui.title("%s — RUN COMPLETE" % PartyManager.current_player().left(18), 20, Ui.ACCENT))
		box.add_child(summary)
		var opp := PartyManager.tournament_opponent_name()
		var first_run := PartyManager.first_leg_result()
		var mark_line := "Set the mark for %s: %s" % [
			opp.left(18), _bout_run_text(first_run) if not first_run.is_empty() else "no result"]
		var ml := Ui.label(mark_line, 15, Ui.MUTED)
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(ml)
		var nxt := Ui.label("Next up: %s · %s" % [opp.left(18), PartyManager.tournament_round_name()], 18, Ui.GOLD)
		nxt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(nxt)
		box.add_child(Ui.spacer(4))
		var go := Ui.button("PASS TO %s" % opp.left(16).to_upper(), 22)
		go.pressed.connect(_party_next_turn)
		box.add_child(go)
		var quit := Ui.button("LEAVE TOURNAMENT", 18, false)
		quit.pressed.connect(_leave_multiplayer)
		box.add_child(quit)
		go.grab_focus()
		return

	# Bout verdict: the winner has already been carried forward. This covers a
	# completed second run and a first-leg top-out (the opponent advances at
	# once and the second run is skipped).
	var rec: Dictionary = {}
	if not PartyManager.match_history.is_empty():
		rec = PartyManager.match_history.back()
	var winner_name := str(rec.get("winner_name", PartyManager.current_player()))
	var first: Dictionary = rec.get("first", {})
	var second: Dictionary = rec.get("second", {})
	var a_name := str(first.get("name", PartyManager.current_player()))
	var b_name := str(second.get("name", ""))
	if b_name.is_empty() and not first.is_empty():
		var skip_idx := int(rec.get("b", -1))
		if skip_idx >= 0 and skip_idx < PartyManager.players.size():
			b_name = str(PartyManager.players[skip_idx])
	box.add_child(Ui.title("%s WINS THE BOUT!" % winner_name.left(18).to_upper(), 34, Ui.GOLD))
	box.add_child(Ui.title("%s · %s" % [str(rec.get("round_name", PartyManager.tournament_round_name())),
		MatchRules.mode_title(PartyManager.mode)], 16, Ui.ACCENT))
	box.add_child(summary)
	box.add_child(Ui.spacer(2))
	var rows: Array = []
	if not first.is_empty():
		rows.append("%s — %s" % [a_name.left(18), _bout_run_text(first)])
	if not second.is_empty():
		rows.append("%s — %s" % [b_name.left(18), _bout_run_text(second)])
	elif bool(rec.get("skipped", false)) and not b_name.is_empty():
		rows.append("%s — through (opponent topped out)" % b_name.left(18))
	for row in rows:
		var rl := Ui.label(row, 15, Ui.TEXT)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(rl)
	box.add_child(Ui.spacer(2))
	box.add_child(Ui.section("BRACKET", 13))
	for line in PartyManager.bracket_lines():
		var bl2 := Ui.wrapped(line, 12, Ui.MUTED)
		bl2.custom_minimum_size = Vector2(620, 0)
		box.add_child(bl2)
	var preview := PartyManager.next_up_preview()
	if not preview.is_empty():
		var p_idx := int(preview.get("player", -1))
		var o_idx := int(preview.get("opponent", -1))
		var pname := str(PartyManager.players[p_idx]) if p_idx >= 0 and p_idx < PartyManager.players.size() else "PLAYER"
		var oname := str(PartyManager.players[o_idx]) if o_idx >= 0 and o_idx < PartyManager.players.size() else "TBD"
		var rname := MatchRules.bracket_round_name(int(preview.get("round", 0)), PartyManager.bracket_rounds())
		var next_label := Ui.label("Next match · %s: %s vs %s" % [rname, pname.left(18), oname.left(18)], 16, Ui.GOLD)
		next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(next_label)
	box.add_child(Ui.spacer(4))
	var go_next := Ui.button("START NEXT MATCH", 22)
	go_next.pressed.connect(_party_next_turn)
	box.add_child(go_next)
	var quit2 := Ui.button("LEAVE TOURNAMENT", 18, false)
	quit2.pressed.connect(_leave_multiplayer)
	box.add_child(quit2)
	go_next.grab_focus()


func _party_next_turn() -> void:
	if not _party:
		return
	PartyManager.advance()
	_clear_overlay()
	_go_scene("res://scenes/game.tscn")


func _party_rematch() -> void:
	if not _party:
		return
	PartyManager.reset_results()
	_clear_overlay()
	_go_scene("res://scenes/game.tscn")


# -------------------------------------------------------------- LAN session

## Called once when a run ends (goal reached, top-out or kill screen) while a
## party or LAN match is active. Never touches the local leaderboard.
func _finish_multiplayer(won: bool) -> void:
	var result := {
		"won": won, "lines": lines, "score": score, "elapsed": elapsed,
		"level": level, "pieces": pieces, "tetrises": tetrises, "tspins": tspins,
	}
	if _party:
		PartyManager.record_result(result)
		_show_party_result(won)
	elif _lan:
		# Show the waiting panel first: reporting the finish can end the whole
		# match straight away (host, or last player still running) and that
		# switches the overlay to the final standings. In a tournament it can
		# also open the next round, which reloads this scene for the next bout.
		_lan_overlay_kind = "waiting"
		_lan_finished_sig = _lan_sig()
		_show_lan_overlay()
		NetPlay.report_finish(result)
		if not _lan_reloading and _lan_overlay_kind == "waiting" and not NetPlay.match_over:
			_lan_finished_sig = _lan_sig()
			_show_lan_overlay()


## Pushes this player's live progress to the other LAN players while playing,
## plus a miniature board snapshot during tournament bouts so waiting and
## eliminated players can watch the match.
func _tick_net(delta: float) -> void:
	if not _lan or _lan_ended or NetPlay.match_over or not NetPlay.session_active:
		return
	if NetPlay.tournament and NetPlay.is_player_playing(NetPlay.local_id()):
		_net_spectate_timer -= delta
		if _net_spectate_timer <= 0.0:
			_net_spectate_timer = NetPlay.SPECTATE_INTERVAL
			NetPlay.publish_spectate(_spectate_snapshot())
	_net_progress_timer -= delta
	if _net_progress_timer > 0.0 and lines == _net_last_lines and score == _net_last_score:
		return
	_net_progress_timer = NetPlay.PROGRESS_INTERVAL
	_net_last_lines = lines
	_net_last_score = score
	_net_last_elapsed = int(elapsed)
	_net_last_over = false
	NetPlay.push_progress(lines, score, false, elapsed)


## Compact board snapshot for the LAN tournament spectator view: locked cells
## as 200 bytes (0 empty, 1..7 colour + 1), active piece as x,y pairs.
func _spectate_snapshot() -> Dictionary:
	var cells := PackedByteArray()
	cells.resize(CLASSIC_FIELD_W * CLASSIC_FIELD_H)
	var idx := 0
	for y in range(board.height):
		var row: Array = board.cells[y]
		for x in range(board.width):
			var c := int(row[x])
			cells[idx] = 0 if c < 0 else clampi(c + 1, 1, 7)
			idx += 1
	var piece := PackedInt32Array()
	var color := -1
	if piece_type != "":
		color = Tetromino.color_index(piece_type)
		for b in _blocks():
			piece.append(b.x)
			piece.append(b.y)
	return {
		"cells": cells, "piece": piece, "piece_color": color,
		"lines": lines, "score": score, "elapsed": elapsed,
		"finished": state != "playing", "won": _won,
	}


func _on_net_progress() -> void:
	if not _lan or _lan_ended or _lan_reloading:
		return
	_sync_lan_tour_bout()
	_update_lan_panel()
	if _lan_overlay_kind == "waiting":
		var sig := _lan_sig()
		if sig != _lan_finished_sig:
			_lan_finished_sig = sig
			_show_lan_overlay()


## Stops this device's run the moment its tournament bout is decided without
## the local player finishing: the opponent reached the goal first (the run is
## lost at once) or the opponent left (the run is parked as a walkover win).
## The host resolves the bout immediately, so a still-playing loser must not
## keep dropping pieces behind the waiting panel. (Topping out yourself also
## loses the bout at once, via the normal finish report.)
func _sync_lan_tour_bout() -> void:
	if not _lan or _lan_ended or _lan_reloading or not NetPlay.tournament or NetPlay.match_over:
		return
	if state != "playing" or NetPlay.is_player_playing(NetPlay.local_id()):
		return
	var info := NetPlay.tournament_match_for(NetPlay.local_id())
	if info.is_empty() or not bool(info.get("done", false)):
		return
	var won_match := bool(info.get("won_match", false))
	_release_touch()
	if won_match:
		state = "paused"
	else:
		state = "over"
		Audio.play("gameover")
	_lan_overlay_kind = "waiting"
	_lan_finished_sig = _lan_sig()
	_show_lan_overlay()


## Rebuilds the LAN waiting / final / ended overlay.
func _show_lan_overlay() -> void:
	_clear_overlay()
	_overlay.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	var kind := _lan_overlay_kind
	var final := kind == "final" or kind == "ended"
	var target := NetPlay.goal if NetPlay.goal > 0 else MatchRules.GOAL

	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	# The live tournament waiting panel carries two spectator boards, so it uses
	# a slightly tighter rhythm to stay on one screen; the center is scrollable.
	var box := Ui.vbox(8 if (NetPlay.tournament and kind == "waiting") else 10)
	panel.add_child(box)

	if NetPlay.tournament and not NetPlay.bracket.is_empty() and (kind == "waiting" or kind == "final"):
		_fill_lan_tour_overlay(box, kind)
		return

	var title_text := "MATCH COMPLETE"
	var title_color := Ui.TEXT
	var detail := _lan_overlay_message
	if kind == "waiting":
		title_text = "GOAL REACHED!" if _won else "TOPPED OUT"
		title_color = Ui.GOLD if _won else Ui.BAD
		detail = "Waiting for the other players to finish…"
	elif kind == "final":
		if NetPlay.winner_id <= 0:
			# Topping out loses: if nobody reached the goal and nobody was left
			# running, the race ends with no winner.
			title_text = "MATCH COMPLETE"
			title_color = Ui.BAD
			detail = "Everyone topped out — no winner."
		elif NetPlay.local_won:
			title_text = "YOU WIN!"
			title_color = Ui.GOLD
			detail = _lan_race_win_detail(true)
		else:
			title_text = "MATCH COMPLETE"
			title_color = Ui.TEXT
			detail = _lan_race_win_detail(false)
	elif kind == "ended":
		title_text = "MATCH ENDED"
		title_color = Ui.BAD
	box.add_child(Ui.title(title_text, 40, title_color))
	if not detail.is_empty():
		var dl := Ui.wrapped(detail, 16, Ui.ACCENT)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.custom_minimum_size = Vector2(560, 0)
		box.add_child(dl)
	if kind == "waiting":
		var mine := Ui.label("%d lines · %s points · %s" % [lines, _num(score), _clock(elapsed)], 15, Ui.TEXT)
		mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(mine)

	var standings: Array = NetPlay.final_standings if (final and not NetPlay.final_standings.is_empty()) else _lan_live_standings()
	if not standings.is_empty():
		var head := Ui.section("STANDINGS", 14)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(head)
		_add_standings(box, standings, NetPlay.local_id())

	box.add_child(Ui.spacer(4))
	var actions := Ui.hbox(10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)
	if kind == "final" and NetPlay.is_host and NetPlay.session_active:
		var lobby := Ui.button("BACK TO LOBBY", 18, true, 240)
		lobby.custom_minimum_size = Vector2(240, 46)
		lobby.pressed.connect(_lan_back_to_lobby)
		actions.add_child(lobby)
		_clear_overlay_button_focus(actions)
	else:
		if kind == "final":
			var wait := Ui.label("Waiting for the host…", 14, Ui.MUTED)
			wait.custom_minimum_size = Vector2(0, 46)
			wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			actions.add_child(wait)
		var host_in_match := kind == "waiting" and NetPlay.is_host and NetPlay.session_active
		if host_in_match:
			# The host can collect everyone back in the lobby (for example to
			# let a late player join) without disconnecting anybody.
			var to_lobby := Ui.button("RETURN TO LOBBY", 18, true, 240)
			to_lobby.custom_minimum_size = Vector2(240, 46)
			to_lobby.pressed.connect(_show_lan_host_return_confirm.bind("waiting"))
			actions.add_child(to_lobby)
		var menu := Ui.button("LEAVE MATCH" if kind != "ended" else "MAIN MENU", 18, kind == "ended", 220)
		menu.custom_minimum_size = Vector2(220, 46)
		if host_in_match:
			menu.pressed.connect(_show_lan_host_leave_confirm.bind("waiting"))
		else:
			menu.pressed.connect(_leave_multiplayer)
		actions.add_child(menu)
		if host_in_match:
			_clear_overlay_button_focus(actions)


## Explains how a LAN race was won: reaching the line goal first, or being the
## last player standing after everyone else topped out.
func _lan_race_win_detail(local: bool) -> String:
	var target := NetPlay.goal if NetPlay.goal > 0 else MatchRules.GOAL
	var wid := NetPlay.winner_id
	var wname := "A player"
	var reached_goal := false
	if NetPlay.players.has(wid):
		var p: Dictionary = NetPlay.players[wid]
		wname = str(p.get("name", wname)).left(18)
		reached_goal = bool(p.get("won", false))
	if local:
		if reached_goal:
			return "First to the %d-line goal!" % target
		return "Last player standing — everyone else topped out!"
	if reached_goal:
		return "%s reached the %d-line goal first." % [wname, target]
	return "%s wins — last player standing!" % wname


## Tournament overlay body: waiting / eliminated / through-to-next-round while
## the event is live, or the champion presentation once the final is decided.
func _fill_lan_tour_overlay(box: VBoxContainer, kind: String) -> void:
	var me := NetPlay.local_id()
	var target := NetPlay.goal if NetPlay.goal > 0 else MatchRules.GOAL
	var info := NetPlay.tournament_match_for(me)
	var rounds: Array = NetPlay.bracket.get("rounds", [])
	var round_name := NetPlay.tournament_round_name()

	if kind == "final":
		if NetPlay.champion_id == me and NetPlay.champion_id > 0:
			box.add_child(Ui.title("TOURNAMENT CHAMPION!", 40, Ui.GOLD))
			var win_detail := "You are the last player standing — %d lines in the %s." % [
				target, MatchRules.bracket_round_name(maxi(0, rounds.size() - 1), rounds.size())]
			var wd := Ui.wrapped(win_detail, 16, Ui.ACCENT)
			wd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			wd.custom_minimum_size = Vector2(560, 0)
			box.add_child(wd)
		else:
			box.add_child(Ui.title("TOURNAMENT COMPLETE", 40, Ui.TEXT))
			var champ := NetPlay.champion_name()
			var champ_detail := "The tournament ended without a champion." if champ.is_empty() \
				else "%s wins the tournament!" % champ.left(18)
			var dl := Ui.wrapped(champ_detail, 16, Ui.GOLD)
			dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dl.custom_minimum_size = Vector2(560, 0)
			box.add_child(dl)
		var bhead := Ui.section("BRACKET", 14)
		bhead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(bhead)
		for line in NetPlay.bracket_lines():
			var bl := Ui.wrapped(line, 12, Ui.MUTED)
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bl.custom_minimum_size = Vector2(620, 0)
			box.add_child(bl)
		if not NetPlay.final_standings.is_empty():
			var shead := Ui.section("FINAL STANDINGS", 14)
			shead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(shead)
			_add_standings(box, NetPlay.final_standings, me)
		box.add_child(Ui.spacer(4))
		var actions := Ui.hbox(10)
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(actions)
		if NetPlay.is_host and NetPlay.session_active:
			var lobby := Ui.button("BACK TO LOBBY", 18, true, 240)
			lobby.custom_minimum_size = Vector2(240, 46)
			lobby.pressed.connect(_lan_back_to_lobby)
			actions.add_child(lobby)
			_clear_overlay_button_focus(actions)
		else:
			var wait := Ui.label("Waiting for the host…", 14, Ui.MUTED)
			wait.custom_minimum_size = Vector2(0, 46)
			wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			actions.add_child(wait)
			var menu := Ui.button("LEAVE MATCH", 18, false, 220)
			menu.custom_minimum_size = Vector2(220, 46)
			menu.pressed.connect(_leave_multiplayer)
			actions.add_child(menu)
		return

	# Live tournament: waiting panels.
	var title_text := "WAITING"
	var title_color := Ui.ACCENT
	var detail := "%s: waiting for the round to start…" % round_name
	var lost := not info.is_empty() and bool(info.get("lost_match", false))
	var bye := not info.is_empty() and bool(info.get("bye", false))
	var won_bout := not info.is_empty() and bool(info.get("done", false)) and bool(info.get("won_match", false))
	var own_bout_live := not info.is_empty() and not bool(info.get("done", false))
	if lost:
		title_text = "ELIMINATED"
		title_color = Ui.BAD
		var winner_pid := int(info.get("winner", 0))
		var winner_name := NetPlay.player_name_of(winner_pid)
		detail = "%s won the %s bout." % [winner_name.left(18) if not winner_name.is_empty() else "Your opponent", round_name]
	elif info.is_empty() and NetPlay.is_player_eliminated(me):
		title_text = "ELIMINATED"
		title_color = Ui.BAD
		var exit_round := MatchRules.bracket_exit_round(NetPlay.bracket, NetPlay.bracket_index_of(me))
		detail = "Knocked out in the %s." % MatchRules.bracket_round_name(maxi(0, exit_round), rounds.size())
	elif bye:
		title_text = "BYE — THROUGH!"
		title_color = Ui.GOLD
		detail = "No opponent this round. %s: waiting for the other matches to finish…" % round_name
	elif own_bout_live and NetPlay.local_finished:
		title_text = "GOAL REACHED!" if NetPlay.local_won else "TOPPED OUT"
		title_color = Ui.GOLD if NetPlay.local_won else Ui.BAD
		detail = "Waiting for the host to confirm the bout result…"
	elif own_bout_live:
		title_text = "WAITING FOR OPPONENT"
		title_color = Ui.ACCENT
		detail = "%s: %s is not at the starting line yet…" % [round_name,
			str(info.get("opponent_name", "Your opponent")).left(18)]
	elif won_bout:
		title_text = "BOUT WON — THROUGH!"
		title_color = Ui.GOLD
		detail = "%s: waiting for the other matches to finish…" % round_name
	box.add_child(Ui.title(title_text, 36, title_color))
	var dl2 := Ui.wrapped(detail, 16, Ui.ACCENT)
	dl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dl2.custom_minimum_size = Vector2(560, 0)
	box.add_child(dl2)
	if NetPlay.local_finished:
		var mine := Ui.label("Your run: %d lines · %s points · %s" % [
			lines, _num(score), _clock(elapsed)], 15, Ui.TEXT)
		mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(mine)
	# Waiting and eliminated players can watch the live bout(s) of this round.
	var live_bouts := _lan_live_bouts()
	if not live_bouts.is_empty():
		var watch_idx := _lan_watch_index
		if watch_idx < 0 or watch_idx >= live_bouts.size():
			watch_idx = 0
			for i in range(live_bouts.size()):
				var candidate: Dictionary = live_bouts[i]
				if int(candidate.get("a", 0)) == me or int(candidate.get("b", 0)) == me:
					watch_idx = i
					break
		var bout: Dictionary = live_bouts[watch_idx]
		var live_head := Ui.section("LIVE - %s" % round_name, 13)
		live_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(live_head)
		var boards_row := Ui.hbox(18)
		boards_row.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(boards_row)
		for raw_pid in [int(bout.get("a", 0)), int(bout.get("b", 0))]:
			var pid := int(raw_pid)
			var card = SpectatorBoardScript.new()
			card.setup(pid, NetPlay.player_name_of(pid))
			boards_row.add_child(card)
		if live_bouts.size() > 1:
			var watch_btn := Ui.button("WATCH ANOTHER MATCH", 14, false, 260)
			watch_btn.custom_minimum_size = Vector2(260, 36)
			watch_btn.pressed.connect(_lan_next_watch.bind(watch_idx, live_bouts.size()))
			box.add_child(watch_btn)
	var bhead2 := Ui.section("BRACKET", 14)
	bhead2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(bhead2)
	for line in NetPlay.bracket_lines():
		var bl2 := Ui.wrapped(line, 12, Ui.MUTED)
		bl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl2.custom_minimum_size = Vector2(620, 0)
		box.add_child(bl2)
	box.add_child(Ui.spacer(4))
	var actions2 := Ui.hbox(10)
	actions2.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions2)
	if NetPlay.is_host and NetPlay.session_active:
		var to_lobby := Ui.button("RETURN TO LOBBY", 18, true, 240)
		to_lobby.custom_minimum_size = Vector2(240, 46)
		to_lobby.pressed.connect(_show_lan_host_return_confirm.bind("waiting"))
		actions2.add_child(to_lobby)
	var leave := Ui.button("LEAVE MATCH", 18, false, 220)
	leave.custom_minimum_size = Vector2(220, 46)
	if NetPlay.is_host and NetPlay.session_active:
		leave.pressed.connect(_show_lan_host_leave_confirm.bind("waiting"))
	else:
		leave.pressed.connect(_leave_multiplayer)
	actions2.add_child(leave)
	if NetPlay.is_host and NetPlay.session_active:
		_clear_overlay_button_focus(actions2)


## Live bouts in the current tournament round: undecided matches with both
## players still in the session. Used to pick what waiting players watch.
func _lan_live_bouts() -> Array:
	var out: Array = []
	if not NetPlay.tournament or NetPlay.bracket.is_empty():
		return out
	var rounds: Array = NetPlay.bracket.get("rounds", [])
	if NetPlay.tour_round < 0 or NetPlay.tour_round >= rounds.size():
		return out
	var list: Array = rounds[NetPlay.tour_round]
	for mi in range(list.size()):
		var m: Dictionary = list[mi]
		if bool(m.get("done", false)):
			continue
		var a_pid := NetPlay.bracket_pid(int(m.get("a", -1)))
		var b_pid := NetPlay.bracket_pid(int(m.get("b", -1)))
		if a_pid > 0 and b_pid > 0:
			out.append({"match": mi, "a": a_pid, "b": b_pid})
	return out


func _lan_next_watch(current: int, count: int) -> void:
	if count <= 0:
		return
	_lan_watch_index = posmod(current + 1, count)
	_lan_finished_sig = _lan_sig()
	_show_lan_overlay()


func _clear_overlay_button_focus(actions: HBoxContainer) -> void:
	for child in actions.get_children():
		if child is Button:
			(child as Button).grab_focus()
			return


func _lan_back_to_lobby() -> void:
	_clear_overlay()
	_lan_confirm_from = ""
	_lan_overlay_kind = ""
	if NetPlay.is_host and NetPlay.session_active:
		NetPlay.return_to_lobby()
	else:
		_go_scene("res://scenes/multiplayer.tscn")


## Host only: confirms going back to the lobby mid-match. Everyone stays
## connected and lands in the LAN lobby, where a new player can join.
func _show_lan_host_return_confirm(from_kind: String) -> void:
	if not _lan or _lan_ended or not NetPlay.is_host or not NetPlay.session_active:
		return
	_show_lan_confirm_overlay(from_kind, "RETURN EVERYONE TO THE LOBBY?",
		"This ends the current match for everyone and keeps all players connected. "
		+ "Back in the LAN lobby, a new player can join and you can start a fresh match.",
		"RETURN TO LOBBY", _lan_back_to_lobby, false)


## Host only: leaving mid-match closes the LAN game for everyone, so spell that
## out and offer the lobby instead (which keeps the other players connected).
func _show_lan_host_leave_confirm(from_kind: String) -> void:
	if not _lan or _lan_ended or not NetPlay.is_host or not NetPlay.session_active:
		_leave_multiplayer()
		return
	_show_lan_confirm_overlay(from_kind, "LEAVE THE LAN GAME?",
		"You are hosting. Leaving closes the LAN game and disconnects every other player. "
		+ "To add a player or keep everyone together, return to the lobby instead.",
		"RETURN TO LOBBY", _lan_back_to_lobby, true)


func _show_lan_confirm_overlay(from_kind: String, title_text: String, detail: String,
		confirm_text: String, confirm_action: Callable, offer_leave: bool) -> void:
	_lan_confirm_from = from_kind
	_lan_overlay_kind = "confirm"
	_clear_overlay()
	_overlay.visible = true
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var center := _finish_center()
	var panel := Ui.panel(Color("111b30"), 18, 26)
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var box := Ui.vbox(10)
	panel.add_child(box)
	box.add_child(Ui.title(title_text, 34, Ui.GOLD))
	var dl := Ui.wrapped(detail, 15, Ui.ACCENT)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dl.custom_minimum_size = Vector2(570, 0)
	box.add_child(dl)
	box.add_child(Ui.spacer(4))
	var actions := Ui.hbox(10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)
	var confirm_btn := Ui.button(confirm_text, 18, true, 230)
	confirm_btn.custom_minimum_size = Vector2(230, 46)
	confirm_btn.pressed.connect(confirm_action)
	actions.add_child(confirm_btn)
	if offer_leave:
		var leave_btn := Ui.button("LEAVE & CLOSE LAN GAME", 16, false, 230)
		leave_btn.custom_minimum_size = Vector2(230, 46)
		leave_btn.pressed.connect(_leave_multiplayer)
		actions.add_child(leave_btn)
	var cancel := Ui.button("CANCEL", 18, false, 180)
	cancel.custom_minimum_size = Vector2(180, 46)
	cancel.pressed.connect(_lan_cancel_host_confirm)
	actions.add_child(cancel)
	confirm_btn.grab_focus()


## CANCEL / KEEP PLAYING in a host confirmation returns to the overlay the host
## came from (the pause menu or the live waiting/standings panel).
func _lan_cancel_host_confirm() -> void:
	var back := _lan_confirm_from
	_lan_confirm_from = ""
	if not NetPlay.session_active or _lan_ended:
		return
	if back == "pause" and state == "paused":
		_lan_overlay_kind = ""
		_build_pause_overlay()
	elif back == "waiting" and NetPlay.match_running:
		_lan_overlay_kind = "waiting"
		_show_lan_overlay()
	else:
		_lan_overlay_kind = ""
		_clear_overlay()


func _leave_multiplayer() -> void:
	_lan_ended = true
	if _lan:
		NetPlay.leave()
	if _party:
		PartyManager.clear()
	_clear_overlay()
	_go_scene("res://scenes/main_menu.tscn")


func _on_net_match_ended() -> void:
	if not _lan or _lan_ended:
		return
	_lan_ended = true
	if state == "playing":
		state = "won" if NetPlay.local_won else "over"
		_release_touch()
		if not NetPlay.local_won:
			Audio.play("gameover")
	elif NetPlay.tournament:
		# Waiting device (bye / eliminated): the event is over for everyone.
		state = "won" if NetPlay.local_won else "over"
		_release_touch()
	_lan_overlay_kind = "final"
	_show_lan_overlay()
	_update_lan_panel()


## Host and clients: a new tournament round's pairings went live. If the local
## player is in a bout, reload the game scene for a fresh run; otherwise freeze
## the board behind the waiting panel.
func _on_net_tour_round(_round_index: int) -> void:
	if not _lan or _lan_ended or _lan_reloading:
		return
	if NetPlay.is_player_playing(NetPlay.local_id()):
		# The LAN session stays alive; only this run is replaced.
		_lan_reloading = true
		_lan_ended = true
		_lan_overlay_kind = ""
		_clear_overlay()
		_go_scene("res://scenes/game.tscn")
		return
	if state == "playing":
		state = "paused"
		_release_touch()
	_lan_overlay_kind = "waiting"
	_lan_overlay_message = ""
	_lan_watch_index = -1
	_lan_finished_sig = _lan_sig()
	_show_lan_overlay()
	_update_lan_panel()



func _on_net_session_ended(reason: String) -> void:
	if not _lan or _lan_ended:
		return
	_lan_ended = true
	if state == "playing":
		state = "over"
		_release_touch()
		Audio.play("gameover")
	_lan_overlay_kind = "ended"
	_lan_overlay_message = reason
	_show_lan_overlay()


func _on_net_returned_to_lobby() -> void:
	if not _lan:
		return
	# Mark the session handled before leaving so _exit_tree does not tear down
	# the lobby the players are returning to.
	_lan_ended = true
	_lan_confirm_from = ""
	_lan_watch_index = -1
	_clear_overlay()
	_go_scene("res://scenes/multiplayer.tscn")


# --------------------------------------------------------------- milestones

func _show_next_toast() -> void:
	if _toast_queue.is_empty():
		_toast_busy = false
		return
	_toast_busy = true
	var entry: Dictionary = _toast_queue.pop_front()

	var wrapper := CenterContainer.new()
	wrapper.set_anchors_preset(Control.PRESET_TOP_WIDE)
	wrapper.offset_top = 62
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_layer.add_child(wrapper)

	var is_powerup := str(entry.get("kind", "")) == "powerup"
	var accent: Color = entry.get("color", Ui.PURPLE) if is_powerup else Ui.PURPLE
	var panel := Ui.panel(Color("1a1533"), 14, 18)
	panel.add_theme_stylebox_override("panel", Ui.style(
		Color("2a1c16") if is_powerup else Color("241a44"), 14, accent, 2, 18))
	panel.custom_minimum_size = Vector2(560, 0)
	wrapper.add_child(panel)
	var box := Ui.vbox(4)
	panel.add_child(box)

	var header := Ui.label("POWER-UP!" if is_powerup else "HISTORICAL MILESTONE!", 14,
		accent.lightened(0.15) if is_powerup else Ui.GOLD)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(header)
	var title := Ui.label(str(entry["title"]), 26, Ui.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var text := Ui.label(str(entry["text"]), 16, accent.lightened(0.2))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	var fact := Ui.label(str(entry["fact"]), 13, Ui.MUTED)
	fact.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(fact)

	panel.modulate.a = 0.0
	if not is_powerup:
		Audio.play("milestone")
	var tween := create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.25)
	tween.tween_interval(2.6 if is_powerup else 3.4)
	tween.tween_property(panel, "modulate:a", 0.0, 0.45)
	tween.tween_callback(func() -> void:
		wrapper.queue_free()
		_show_next_toast()
	)


# ------------------------------------------------------------------ ruleset

func _show_ruleset() -> void:
	if state == "over":
		return
	state = "paused"
	_release_touch()
	_clear_overlay()
	_overlay.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel := Ui.panel(Color("111b30"), 16, 24)
	panel.custom_minimum_size = Vector2(720, 0)
	center.add_child(panel)

	var box := Ui.vbox(8)
	panel.add_child(box)
	box.add_child(Ui.title("CLASSIC EDITION — RULES", 30, Ui.GOLD))
	box.add_child(Ui.label("This game's own fixed-gravity rules", 15, Ui.ACCENT))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	var notes := Ui.vbox(6)
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(notes)
	for note in Ruleset.NOTES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		notes.add_child(row)
		row.add_child(Ui.label("•", 14, Ui.GOLD))
		var text := Ui.label(note, 14, Ui.MUTED)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)

	var close := Ui.button("BACK TO GAME", 20, true, 320)
	close.pressed.connect(_close_ruleset)
	box.add_child(close)
	close.grab_focus()


func _close_ruleset() -> void:
	_clear_overlay()
	if state == "paused":
		state = "playing"
		_gravity_timer = 0.0
		_lock_timer = 0.0
