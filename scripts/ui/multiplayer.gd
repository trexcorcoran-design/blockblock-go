extends Screen

## Multiplayer lobby: 2–8 players.
##
## PASS & PLAY — one device, players take turns. Works everywhere, including
## the browser build. Each turn is a fresh run against the same line goal
## (40 lines by default, or the chosen 20/25/30/35/40/50) and the same seeded
## piece sequence. Topping out loses.
##
## LAN — native Windows / Android builds on the same Wi-Fi: one player hosts,
## the others join by address or by picking a discovered lobby. Hidden in the
## browser because browsers cannot open raw sockets. The host also picks the
## line goal for the lobby, and every client follows it.
##
## Two formats: RACE (all-play — first to the line goal wins, topping out
## loses) and TOURNAMENT (single-elimination knockout: random draw, 1v1 bouts,
## first-round byes for odd counts, topping out loses the bout at once, winners
## advance until one champion remains). Power-Up is only played in multiplayer.
## No garbage is ever sent, and multiplayer results stay out of the local
## leaderboard, statistics and milestones.

const GAME_SCENE := "res://scenes/game.tscn"

var _tab := "pass"
var _match_mode := "versus"
var _tournament_mode := false
var _goal := MatchRules.GOAL
var _party_count := 2
var _party_names: Array[String] = ["", "", "", "", "", "", "", ""]
var _names_loaded := false

var _tab_bar: HBoxContainer
var _body: VBoxContainer
var _mode_rules_label: Label
var _sub_label: Label

var _lan_name := ""
var _lan_ip := ""
var _lan_name_field: LineEdit
var _lan_ip_field: LineEdit
var _discover_list: VBoxContainer
var _notice_text := ""
var _notice_bad := false


func _ready() -> void:
	# Names must be loaded before super() builds the panels, otherwise the
	# first name field would be created empty.
	if not _names_loaded:
		_names_loaded = true
		_party_names[0] = SaveManager.player_name()
		_lan_name = SaveManager.player_name()
	if not NetPlay.lan_available():
		_tab = "pass"
	elif NetPlay.session_active and not NetPlay.match_running:
		_tab = "lan"
		_match_mode = NetPlay.match_mode
		_tournament_mode = NetPlay.tournament
		_goal = NetPlay.goal
	NetPlay.lobby_changed.connect(_on_lobby_changed)
	NetPlay.match_started.connect(_on_match_started)
	NetPlay.notice.connect(_on_notice)
	NetPlay.discovered_changed.connect(_refresh_discovered)
	NetPlay.session_ended.connect(_on_session_ended)
	super()
	if _tab == "lan" and not NetPlay.session_active:
		NetPlay.start_listening()


func _exit_tree() -> void:
	# Leaving the lobby screen is not the same as leaving a LAN session: the
	# scene changes to the match when it starts. Only the discovery listener is
	# tied to this screen.
	NetPlay.stop_listening()


func _screen_title() -> String:
	return "MULTIPLAYER · 2–8 PLAYERS"


func _go_back() -> void:
	NetPlay.stop_listening()
	if NetPlay.session_active and not NetPlay.match_running:
		NetPlay.leave()
	super._go_back()


# ------------------------------------------------------------------ layout

func _build_content() -> void:
	# Heading and tagline share one row to keep room for up to eight players.
	var head_row := Ui.hbox(14)
	content.add_child(head_row)
	var heading := Ui.title("MULTIPLAYER", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	head_row.add_child(heading)
	_sub_label = Ui.label("", 15, Ui.MUTED)
	_sub_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head_row.add_child(_sub_label)
	_refresh_subtitle()

	_tab_bar = Ui.hbox(8)
	content.add_child(_tab_bar)
	_rebuild_tabs()

	if not NetPlay.lan_available():
		var web_note := Ui.wrapped(
			"LAN play needs the Windows or Android app on the same Wi-Fi. In the browser, "
			+ "Pass & Play and Tournament work on this device with 2–%d players."
			% MatchRules.MAX_PLAYERS, 13, Ui.ACCENT)
		web_note.custom_minimum_size = Vector2(900, 0)
		content.add_child(web_note)

	_body = Ui.vbox(8)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_body)
	_build_tab()


func _rebuild_tabs() -> void:
	for child in _tab_bar.get_children():
		_tab_bar.remove_child(child)
		child.queue_free()
	var pass_tab := Ui.button("PASS & PLAY", 18, _tab == "pass", 250)
	pass_tab.custom_minimum_size = Vector2(250, 44)
	pass_tab.pressed.connect(_set_tab.bind("pass"))
	_tab_bar.add_child(pass_tab)
	if NetPlay.lan_available():
		var lan_tab := Ui.button("LAN · SAME WI-FI", 18, _tab == "lan", 250)
		lan_tab.custom_minimum_size = Vector2(250, 44)
		lan_tab.pressed.connect(_set_tab.bind("lan"))
		_tab_bar.add_child(lan_tab)


func _set_tab(tab: String) -> void:
	if tab == "lan" and not NetPlay.lan_available():
		tab = "pass"
	if tab == _tab:
		return
	_tab = tab
	_notice_text = ""
	_rebuild_tabs()
	_build_tab()
	if _tab == "lan" and not NetPlay.session_active:
		NetPlay.start_listening()
	elif _tab == "pass":
		NetPlay.stop_listening()


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _build_tab() -> void:
	if _body == null or not is_instance_valid(_body):
		return
	# Rebuilds happen from network callbacks too, so never change the scene
	# tree in the middle of a signal from a node that is not in the tree.
	if not is_inside_tree():
		return
	_clear(_body)
	_mode_rules_label = null
	_discover_list = null
	_lan_name_field = null
	_lan_ip_field = null
	if _tab == "lan" and NetPlay.lan_available():
		_build_lan_panel()
	else:
		_build_pass_panel()


func _make_field(text_value: String, placeholder: String, width: int = 360,
		max_length: int = MatchRules.MAX_NAME_LENGTH) -> LineEdit:
	var field := LineEdit.new()
	field.text = text_value
	field.placeholder_text = placeholder
	field.max_length = max_length
	field.custom_minimum_size = Vector2(width, 44)
	field.add_theme_font_size_override("font_size", 17)
	field.add_theme_color_override("font_color", Ui.TEXT)
	field.add_theme_color_override("font_placeholder_color", Color(Ui.MUTED, 0.72))
	field.add_theme_stylebox_override("normal", Ui.field_style(false))
	field.add_theme_stylebox_override("focus", Ui.field_style(true))
	return field


func _notice_label() -> Label:
	var l := Ui.wrapped(_notice_text, 14, Ui.BAD if _notice_bad else Ui.ACCENT)
	l.custom_minimum_size = Vector2(900, 0)
	return l


func _set_match_mode(next: String) -> void:
	if next not in MatchRules.MODES or next == _match_mode:
		return
	_match_mode = next
	if NetPlay.is_host and NetPlay.session_active:
		# The host owns the lobby mode: store it and tell every client.
		NetPlay.match_mode = next
		NetPlay._host_lobby_changed()
		return
	_build_tab()


## Chooses between the all-play race and the knockout tournament.
func _set_match_format(tournament_play: bool) -> void:
	if tournament_play == _tournament_mode:
		return
	_tournament_mode = tournament_play
	if NetPlay.is_host and NetPlay.session_active:
		# The host owns the lobby format too, just like the mode.
		NetPlay.tournament = tournament_play
		NetPlay._host_lobby_changed()
		return
	_build_tab()


func _refresh_subtitle() -> void:
	if _sub_label != null and is_instance_valid(_sub_label):
		_sub_label.text = "2–8 players · first to %d lines · no garbage attacks" % _goal


## Chooses how many lines it takes to win (20, 25, 30, 35, 40 or 50). In a LAN
## lobby the host owns the goal and every client follows it.
func _set_goal(next: int) -> void:
	next = MatchRules.clean_goal(next)
	if next == _goal:
		return
	_goal = next
	_refresh_subtitle()
	if NetPlay.is_host and NetPlay.session_active:
		NetPlay.goal = next
		NetPlay._host_lobby_changed()
		return
	_build_tab()


## One button per selectable line goal, highlighting the current choice.
func _goal_buttons_row(button_width: int, button_height: int) -> HBoxContainer:
	var row := Ui.hbox(5)
	for g in MatchRules.GOALS:
		var gb := Ui.button(str(g), 16, _goal == g, button_width)
		gb.custom_minimum_size = Vector2(button_width, button_height)
		gb.pressed.connect(_set_goal.bind(g))
		row.add_child(gb)
	return row


func _format_rules_text() -> String:
	if _tournament_mode:
		return MatchRules.tournament_rules(_match_mode, _goal)
	return MatchRules.mode_rules(_match_mode, _goal)


# ------------------------------------------------------------ Pass & Play

func _set_party_count(count: int) -> void:
	_party_count = clampi(count, MatchRules.MIN_PLAYERS, MatchRules.MAX_PLAYERS)
	_build_tab()


func _build_pass_panel() -> void:
	if _notice_text.is_empty() == false:
		_body.add_child(_notice_label())
	var panel := Ui.panel(Ui.PANEL, 12, 12)
	_body.add_child(panel)
	var box := Ui.vbox(6)
	panel.add_child(box)

	box.add_child(Ui.section("PASS & PLAY — ONE DEVICE, TAKE TURNS", 14))
	var intro := Ui.wrapped(
		"One device, take turns. Race to the line goal, or enter a knockout bracket until one champion is left.",
		13, Ui.MUTED)
	intro.custom_minimum_size = Vector2(960, 0)
	box.add_child(intro)

	var selectors := Ui.hbox(16)
	box.add_child(selectors)

	var mode_col := Ui.vbox(4)
	selectors.add_child(mode_col)
	mode_col.add_child(Ui.section("MODE", 12))
	var mode_row := Ui.hbox(8)
	mode_col.add_child(mode_row)
	var vs := Ui.button("VERSUS", 16, _match_mode == "versus", 180)
	vs.custom_minimum_size = Vector2(180, 40)
	vs.pressed.connect(_set_match_mode.bind("versus"))
	mode_row.add_child(vs)
	var pw := Ui.button("POWER-UP", 16, _match_mode == "powerup", 180)
	pw.custom_minimum_size = Vector2(180, 40)
	pw.pressed.connect(_set_match_mode.bind("powerup"))
	mode_row.add_child(pw)

	var format_col := Ui.vbox(4)
	selectors.add_child(format_col)
	format_col.add_child(Ui.section("FORMAT", 12))
	var format_row := Ui.hbox(8)
	format_col.add_child(format_row)
	var race_btn := Ui.button("RACE", 16, not _tournament_mode, 110)
	race_btn.custom_minimum_size = Vector2(110, 40)
	race_btn.pressed.connect(_set_match_format.bind(false))
	format_row.add_child(race_btn)
	var tour_btn := Ui.button("TOURNAMENT", 16, _tournament_mode, 170)
	tour_btn.custom_minimum_size = Vector2(170, 40)
	tour_btn.pressed.connect(_set_match_format.bind(true))
	format_row.add_child(tour_btn)

	var count_col := Ui.vbox(4)
	selectors.add_child(count_col)
	count_col.add_child(Ui.section("PLAYERS", 12))
	var count_row := Ui.hbox(5)
	count_col.add_child(count_row)
	for n in [2, 3, 4, 5, 6, 7, 8]:
		var count_btn := Ui.button(str(n), 16, _party_count == n, 54)
		count_btn.custom_minimum_size = Vector2(54, 40)
		count_btn.pressed.connect(_set_party_count.bind(n))
		count_row.add_child(count_btn)

	# Line goal: how many lines it takes to win this party's runs.
	var goal_line := Ui.hbox(10)
	box.add_child(goal_line)
	var goal_tag := Ui.section("LINES TO WIN", 12)
	goal_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	goal_line.add_child(goal_tag)
	goal_line.add_child(_goal_buttons_row(80, 40))

	_mode_rules_label = Ui.wrapped(_format_rules_text(), 13, Ui.ACCENT)
	_mode_rules_label.custom_minimum_size = Vector2(960, 0)
	box.add_child(_mode_rules_label)

	# Names in two columns: at most four compact rows for eight players.
	var names_grid := GridContainer.new()
	names_grid.columns = 2
	names_grid.add_theme_constant_override("h_separation", 18)
	names_grid.add_theme_constant_override("v_separation", 5)
	box.add_child(names_grid)
	for i in range(_party_count):
		var cell := Ui.hbox(8)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names_grid.add_child(cell)
		var tag := Ui.label("PLAYER %d" % (i + 1), 13, Ui.GOLD if i == 0 else Ui.MUTED)
		tag.custom_minimum_size = Vector2(72, 0)
		cell.add_child(tag)
		var field := _make_field(_party_names[i], "PLAYER %d" % (i + 1), 200)
		field.custom_minimum_size = Vector2(200, 36)
		field.add_theme_font_size_override("font_size", 16)
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.text_changed.connect(_on_party_name_changed.bind(i))
		cell.add_child(field)

	var start_btn := Ui.button("START TOURNAMENT" if _tournament_mode else "START PASS & PLAY", 20, true, 380)
	start_btn.custom_minimum_size = Vector2(380, 44)
	start_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	start_btn.pressed.connect(_start_party)
	box.add_child(start_btn)

	var rules_note := Ui.wrapped(
		"Multiplayer runs are separate from solo play: they never touch the local leaderboards, "
		+ "personal bests, statistics or milestones.", 12, Ui.MUTED)
	rules_note.custom_minimum_size = Vector2(960, 0)
	box.add_child(rules_note)


func _on_party_name_changed(text_value: String, index: int) -> void:
	if index >= 0 and index < _party_names.size():
		_party_names[index] = text_value


func _start_party() -> void:
	var names: Array = []
	for i in range(_party_count):
		var raw := _party_names[i] if i < _party_names.size() else ""
		names.append(MatchRules.clean_name(raw, "PLAYER %d" % (i + 1)))
	NetPlay.stop_listening()
	if NetPlay.session_active:
		NetPlay.leave()
	PartyManager.start_party(_match_mode, _goal, names, _tournament_mode)
	get_tree().change_scene_to_file(GAME_SCENE)


# -------------------------------------------------------------------- LAN

func _lan_notice() -> void:
	if not _notice_text.is_empty():
		_body.add_child(_notice_label())


func _build_lan_panel() -> void:
	if not NetPlay.lan_available():
		_tab = "pass"
		_build_pass_panel()
		return
	_lan_notice()
	if NetPlay.session_active and not NetPlay.match_running:
		_build_lan_connected()
		return

	var note := Ui.wrapped(
		"Windows and Android apps on the same Wi-Fi can play together — up to %d players. One player hosts, the others join "
		% MatchRules.MAX_PLAYERS
		+ "with the host's address or by picking the lobby from the list. Race to 20–50 lines or run a knockout tournament; "
		+ "line clears never send garbage. (Browsers cannot open LAN sockets — use Pass & Play in the browser.)", 13, Ui.MUTED)
	note.custom_minimum_size = Vector2(960, 0)
	_body.add_child(note)

	var cols := Ui.hbox(14)
	_body.add_child(cols)

	# ------------------------------------------------------------- host card
	var host_panel := Ui.panel()
	host_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(host_panel)
	var hb := Ui.vbox(8)
	host_panel.add_child(hb)
	hb.add_child(Ui.section("HOST A GAME", 14))
	hb.add_child(Ui.label("YOUR NAME", 12, Ui.MUTED))
	_lan_name_field = _make_field(_lan_name, "HOST", 320)
	_lan_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_name_field.text_changed.connect(func(t: String) -> void: _lan_name = t)
	hb.add_child(_lan_name_field)
	hb.add_child(Ui.label("MODE", 12, Ui.MUTED))
	var mode_row := Ui.hbox(8)
	hb.add_child(mode_row)
	var vs := Ui.button("VERSUS", 16, _match_mode == "versus", 150)
	vs.custom_minimum_size = Vector2(150, 40)
	vs.pressed.connect(_set_match_mode.bind("versus"))
	mode_row.add_child(vs)
	var pw := Ui.button("POWER-UP", 16, _match_mode == "powerup", 150)
	pw.custom_minimum_size = Vector2(150, 40)
	pw.pressed.connect(_set_match_mode.bind("powerup"))
	mode_row.add_child(pw)
	hb.add_child(Ui.label("FORMAT", 12, Ui.MUTED))
	var fmt_row := Ui.hbox(8)
	hb.add_child(fmt_row)
	var race_btn := Ui.button("RACE", 16, not _tournament_mode, 110)
	race_btn.custom_minimum_size = Vector2(110, 40)
	race_btn.pressed.connect(_set_match_format.bind(false))
	fmt_row.add_child(race_btn)
	var tour_btn := Ui.button("TOURNAMENT", 16, _tournament_mode, 160)
	tour_btn.custom_minimum_size = Vector2(160, 40)
	tour_btn.pressed.connect(_set_match_format.bind(true))
	fmt_row.add_child(tour_btn)
	hb.add_child(Ui.label("LINES TO WIN", 12, Ui.MUTED))
	hb.add_child(_goal_buttons_row(50, 40))
	var mode_help := Ui.wrapped(_format_rules_text(), 12, Ui.MUTED)
	mode_help.custom_minimum_size = Vector2(360, 0)
	hb.add_child(mode_help)
	hb.add_child(Ui.label("Ports UDP %d (game) and %d (discovery) must be allowed on your network." % [
		NetPlay.PORT, NetPlay.DISCOVERY_PORT], 11, Ui.MUTED))
	var host_btn := Ui.button("HOST GAME", 20, true, 280)
	host_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	host_btn.pressed.connect(_host_lan)
	hb.add_child(host_btn)

	# ------------------------------------------------------------- join card
	var join_panel := Ui.panel()
	join_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(join_panel)
	var jb := Ui.vbox(8)
	join_panel.add_child(jb)
	jb.add_child(Ui.section("JOIN A GAME", 14))
	jb.add_child(Ui.label("YOUR NAME", 12, Ui.MUTED))
	var join_name := _make_field(_lan_name, "PLAYER", 320)
	join_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_name.text_changed.connect(func(t: String) -> void: _lan_name = t)
	jb.add_child(join_name)
	jb.add_child(Ui.label("HOST ADDRESS OR DISCOVERED GAME", 12, Ui.MUTED))
	_lan_ip_field = _make_field(_lan_ip, "e.g. 192.168.1.20", 320, 40)
	_lan_ip_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_ip_field.text_changed.connect(func(t: String) -> void: _lan_ip = t)
	jb.add_child(_lan_ip_field)
	var join_btn := Ui.button("JOIN GAME", 20, false, 280)
	join_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	join_btn.pressed.connect(_join_lan)
	jb.add_child(join_btn)
	jb.add_child(Ui.section("GAMES FOUND ON THIS NETWORK", 12))
	_discover_list = Ui.vbox(4)
	jb.add_child(_discover_list)
	_refresh_discovered()


func _host_lan() -> void:
	PartyManager.clear()
	NetPlay.stop_listening()
	_notice_text = ""
	if NetPlay.host_game(_lan_name, _match_mode, _tournament_mode, _goal):
		var addr := NetPlay.local_address()
		if addr.is_empty():
			_notice_text = "Lobby open — waiting for players on your Wi-Fi."
		else:
			_notice_text = "Lobby open — waiting for players on your Wi-Fi. Others can join at %s." % addr
		_notice_bad = false
	_on_lobby_changed()


func _join_lan() -> void:
	PartyManager.clear()
	NetPlay.stop_listening()
	_notice_text = ""
	_lan_ip = _lan_ip.strip_edges()
	NetPlay.join_game(_lan_ip, _lan_name)


func _pick_discovered(ip: String) -> void:
	_lan_ip = ip
	if _lan_ip_field != null and is_instance_valid(_lan_ip_field):
		_lan_ip_field.text = ip
		_lan_ip_field.grab_focus()
		_lan_ip_field.caret_column = _lan_ip_field.text.length()


func _refresh_discovered() -> void:
	if _discover_list == null or not is_instance_valid(_discover_list):
		return
	_clear(_discover_list)
	var found := false
	for ip in NetPlay.discovered.keys():
		var raw: Variant = NetPlay.discovered[ip]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = raw
		found = true
		var in_match := bool(d.get("in_match", false))
		var label := "%s  ·  %d/%d players%s" % [
			str(d.get("name", "HOST")), int(d.get("players", 1)), MatchRules.MAX_PLAYERS,
			"  ·  IN MATCH" if in_match else ""]
		var b := Ui.button(label, 14, false, 380)
		b.custom_minimum_size = Vector2(380, 36)
		b.disabled = in_match
		b.tooltip_text = "Join %s at %s" % [str(d.get("name", "HOST")), str(ip)]
		b.pressed.connect(_pick_discovered.bind(str(ip)))
		_discover_list.add_child(b)
	if not found:
		_discover_list.add_child(Ui.label(
			"Searching for hosts on your Wi-Fi… If no game appears, ask the host for the join address shown in their lobby and type it above.",
			13, Ui.MUTED))


func _build_lan_connected() -> void:
	var panel := Ui.panel()
	_body.add_child(panel)
	var box := Ui.vbox(10)
	panel.add_child(box)
	var hosting := NetPlay.is_host
	box.add_child(Ui.section("LAN LOBBY — HOSTING" if hosting else "LAN LOBBY — CONNECTED", 14))
	if not hosting:
		box.add_child(Ui.label("Host: %s" % NetPlay.host_address, 14, Ui.MUTED))
	var intro := Ui.wrapped(
		"First to %d lines — top out and you lose. No garbage attacks, same seeded piece sequence for everyone. "
		% NetPlay.goal
		+ "The host picks the mode, format and line goal, then starts once every player is ready.", 13, Ui.MUTED)
	intro.custom_minimum_size = Vector2(920, 0)
	box.add_child(intro)

	if hosting:
		# Make sure players can always join by typing the address, even on
		# networks that block the UDP discovery broadcast.
		var addr := NetPlay.local_address()
		var join_line := "Join port: UDP %d" % NetPlay.PORT
		if not addr.is_empty():
			join_line = "Join address: %s  ·  UDP port %d" % [addr, NetPlay.PORT]
		box.add_child(Ui.label(join_line, 15, Ui.ACCENT))
		var mode_row := Ui.hbox(8)
		box.add_child(mode_row)
		mode_row.add_child(Ui.label("MODE", 12, Ui.MUTED))
		var vs := Ui.button("VERSUS", 16, _match_mode == "versus", 170)
		vs.custom_minimum_size = Vector2(170, 42)
		vs.pressed.connect(_set_match_mode.bind("versus"))
		mode_row.add_child(vs)
		var pw := Ui.button("POWER-UP", 16, _match_mode == "powerup", 170)
		pw.custom_minimum_size = Vector2(170, 42)
		pw.pressed.connect(_set_match_mode.bind("powerup"))
		mode_row.add_child(pw)
		var race_btn := Ui.button("RACE", 16, not _tournament_mode, 110)
		race_btn.custom_minimum_size = Vector2(110, 42)
		race_btn.pressed.connect(_set_match_format.bind(false))
		mode_row.add_child(race_btn)
		var tour_btn := Ui.button("TOURNAMENT", 16, _tournament_mode, 170)
		tour_btn.custom_minimum_size = Vector2(170, 42)
		tour_btn.pressed.connect(_set_match_format.bind(true))
		mode_row.add_child(tour_btn)
		var goal_row := Ui.hbox(8)
		box.add_child(goal_row)
		var goal_tag := Ui.section("LINES TO WIN", 12)
		goal_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		goal_row.add_child(goal_tag)
		goal_row.add_child(_goal_buttons_row(64, 42))
		var rules := Ui.wrapped(_format_rules_text(), 12, Ui.MUTED)
		rules.custom_minimum_size = Vector2(920, 0)
		box.add_child(rules)
	else:
		box.add_child(Ui.label("Mode: %s  ·  Format: %s  ·  Goal: %d lines (chosen by the host)" % [
			MatchRules.mode_title(NetPlay.match_mode),
			"Tournament" if NetPlay.tournament else "Race",
			NetPlay.goal], 14, Ui.ACCENT))

	var roster := VBoxContainer.new()
	roster.add_theme_constant_override("separation", 5)
	box.add_child(roster)
	if NetPlay.players.is_empty():
		roster.add_child(Ui.label("Connecting to the host…", 16, Ui.ACCENT))
	else:
		for id in NetPlay.order:
			if not NetPlay.players.has(id):
				continue
			var p: Dictionary = NetPlay.players[id]
			var row := Ui.hbox(10)
			roster.add_child(row)
			var host_mark := "  ·  HOST" if int(id) == 1 else ""
			var name_label := Ui.label(str(p.get("name", "PLAYER")).left(18) + host_mark, 17,
				Ui.GOLD if int(id) == 1 else Ui.TEXT)
			name_label.custom_minimum_size = Vector2(260, 0)
			row.add_child(name_label)
			if int(id) != 1:
				var ready_now := bool(p.get("ready", false))
				row.add_child(Ui.label("READY" if ready_now else "NOT READY", 13,
					Ui.GOOD if ready_now else Ui.MUTED))
			if int(id) == NetPlay.local_id():
				row.add_child(Ui.label("(YOU)", 13, Ui.ACCENT))
		box.add_child(Ui.label("%d / %d players in the lobby" % [NetPlay.players.size(), MatchRules.MAX_PLAYERS], 13, Ui.MUTED))

	var actions := Ui.hbox(10)
	box.add_child(actions)
	if hosting:
		var start_btn := Ui.button("START MATCH", 20, true, 280)
		start_btn.custom_minimum_size = Vector2(280, 46)
		start_btn.disabled = not NetPlay.is_ready_to_start()
		start_btn.pressed.connect(_start_lan_match)
		actions.add_child(start_btn)
		var hint := ""
		if NetPlay.players.size() < MatchRules.MIN_PLAYERS:
			hint = "Waiting for at least one more player to join…"
		elif not NetPlay.is_ready_to_start():
			hint = "Waiting for every player to press READY…"
		if not hint.is_empty():
			box.add_child(Ui.label(hint, 13, Ui.MUTED))
		start_btn.grab_focus()
	else:
		var mine_raw: Variant = NetPlay.players.get(NetPlay.local_id(), {})
		var mine: Dictionary = mine_raw if typeof(mine_raw) == TYPE_DICTIONARY else {}
		var ready_now := bool(mine.get("ready", false))
		var ready_btn := Ui.button("CANCEL READY" if ready_now else "READY", 20, not ready_now, 240)
		ready_btn.custom_minimum_size = Vector2(240, 46)
		ready_btn.disabled = not NetPlay.players.has(NetPlay.local_id())
		ready_btn.pressed.connect(_toggle_lan_ready)
		actions.add_child(ready_btn)
		box.add_child(Ui.label(
			"Ready — waiting for the host to start." if ready_now else "Press READY when you are set.",
			13, Ui.MUTED))
		if not ready_btn.disabled:
			ready_btn.grab_focus()

	var leave_btn := Ui.button("LEAVE LOBBY", 18, false, 200)
	leave_btn.custom_minimum_size = Vector2(200, 46)
	leave_btn.pressed.connect(_leave_lan)
	actions.add_child(leave_btn)


func _toggle_lan_ready() -> void:
	var raw: Variant = NetPlay.players.get(NetPlay.local_id(), {})
	var mine: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	NetPlay.set_local_ready(not bool(mine.get("ready", false)))


func _start_lan_match() -> void:
	PartyManager.clear()
	NetPlay.start_match()


func _leave_lan() -> void:
	NetPlay.leave()
	_notice_text = ""
	_notice_bad = false
	_on_lobby_changed()


# -------------------------------------------------------------- NetPlay signals

func _on_lobby_changed() -> void:
	if NetPlay.session_active:
		_match_mode = NetPlay.match_mode
		_tournament_mode = NetPlay.tournament
		_goal = NetPlay.goal
		_refresh_subtitle()
	if _tab == "lan" and is_inside_tree() and _body != null and is_instance_valid(_body):
		_build_tab()


func _on_discovered_changed() -> void:
	_refresh_discovered()


func _on_notice(text: String, bad: bool) -> void:
	_notice_text = text
	_notice_bad = bad
	if _tab == "lan" and NetPlay.match_running == false and is_inside_tree() and _body != null and is_instance_valid(_body):
		_build_tab()


func _on_session_ended(reason: String) -> void:
	_notice_text = reason
	_notice_bad = true
	if _tab == "lan" and is_inside_tree() and _body != null and is_instance_valid(_body):
		_build_tab()


func _on_match_started() -> void:
	# Works for the host (who pressed START) and for every client (on _cli_start).
	if is_inside_tree():
		get_tree().change_scene_to_file(GAME_SCENE)
