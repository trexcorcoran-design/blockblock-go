extends Screen

## Local leaderboards: per-mode rankings stored on this device, plus personal
## bests and all-time records.
##
## Everything here is local. There is no online submission from this screen and
## nothing is uploaded; each mode has its own tab (Champions, Classic and
## Impossible); each finished run lands on its tab once its name is chosen.

var _tab := "champions"

var _list_box: VBoxContainer
var _tab_bar: HBoxContainer
var _side_box: VBoxContainer
var _name_field: LineEdit


func _build_content() -> void:
	var heading := Ui.title("LEADERBOARDS", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(heading)

	var status := Ui.wrapped(
		"Local leaderboards — every score below is stored on this device only. "
		+ "Finish a run and choose the name it goes on the board under: pick a saved name "
		+ "(up to %d are kept) or type a new one. Reach a mode's line goal to win a run." % SaveManager.MAX_NAMES,
		14, Ui.MUTED)
	status.custom_minimum_size = Vector2(900, 0)
	content.add_child(status)

	# Player name.
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	content.add_child(name_row)
	name_row.add_child(Ui.label("PLAYER NAME", 15, Ui.SECTION))
	_name_field = LineEdit.new()
	_name_field.text = SaveManager.player_name()
	_name_field.max_length = SaveManager.MAX_NAME_LENGTH
	_name_field.custom_minimum_size = Vector2(240, 40)
	_name_field.add_theme_font_size_override("font_size", 16)
	_name_field.add_theme_color_override("font_color", Ui.TEXT)
	_name_field.add_theme_stylebox_override("normal", Ui.field_style(false))
	_name_field.add_theme_stylebox_override("focus", Ui.field_style(true))
	name_row.add_child(_name_field)
	var save_name := Ui.button("SAVE", 15, false, 100)
	save_name.custom_minimum_size = Vector2(100, 40)
	save_name.pressed.connect(_save_name)
	_name_field.focus_exited.connect(_save_name)
	_name_field.text_submitted.connect(func(_t: String) -> void: _save_name())
	name_row.add_child(save_name)

	# Tabs — one per playable mode.
	_tab_bar = Ui.hbox(8)
	content.add_child(_tab_bar)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(list_scroll)

	_list_box = Ui.vbox(4)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(_list_box)

	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(330, 0)
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(side_scroll)

	_side_box = Ui.vbox(10)
	_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(_side_box)

	_rebuild_tabs()
	_refresh()


func _rebuild_tabs() -> void:
	for child in _tab_bar.get_children():
		_tab_bar.remove_child(child)
		child.queue_free()
	for mode in Branding.MODES:
		var b := Ui.button(Branding.mode_short(mode), 17, mode == _tab, 220)
		b.custom_minimum_size = Vector2(220, 42)
		b.pressed.connect(_select_tab.bind(mode))
		_tab_bar.add_child(b)


func _select_tab(mode: String) -> void:
	_tab = mode
	_rebuild_tabs()
	_refresh()


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _save_name() -> void:
	if _name_field == null:
		return
	SaveManager.set_player_name(_name_field.text)
	_name_field.text = SaveManager.player_name()
	_refresh()


# ---------------------------------------------------------------- refresh

func _refresh() -> void:
	_clear(_list_box)
	_clear(_side_box)

	var entries := SaveManager.leaderboard_for(_tab)
	if entries.is_empty():
		_list_box.add_child(Ui.wrapped(
			"No %s scores yet. Finish a run and choose a name — it will appear here straight away. "
			% Branding.mode_name(_tab), 17, Ui.MUTED))
		_list_box.add_child(Ui.spacer(6))
		_list_box.add_child(Ui.wrapped(
			"Win goal: reach %d lines to complete a run." % Branding.win_lines(_tab), 14, Ui.MUTED))
	else:
		_list_box.add_child(_make_header())
		var rank := 1
		var player := SaveManager.player_name()
		for entry in entries:
			_list_box.add_child(_entry_row(rank, entry, player))
			rank += 1

	# Personal best panel.
	var best_panel := Ui.panel()
	_side_box.add_child(best_panel)
	var best_box := Ui.vbox(6)
	best_panel.add_child(best_box)
	best_box.add_child(Ui.section("PERSONAL BEST — %s" % Branding.mode_short(_tab), 14))
	var pb := SaveManager.personal_best(_tab)
	Ui.stat_row(best_box, "Score", Ui.fmt(int(pb["score"])), Ui.GOLD)
	Ui.stat_row(best_box, "Level", str(int(pb["level"])))
	Ui.stat_row(best_box, "Lines", str(int(pb["lines"])))
	Ui.stat_row(best_box, "Win goal", "%d lines" % Branding.win_lines(_tab), Ui.GOOD)
	best_box.add_child(Ui.spacer(4))
	var milestones := Ui.button("MILESTONES ›", 14, false, 280)
	milestones.custom_minimum_size = Vector2(280, 36)
	milestones.pressed.connect(_scene.bind("res://scenes/milestones.tscn"))
	best_box.add_child(milestones)

	# All-time records panel.
	var all_time_panel := Ui.panel()
	_side_box.add_child(all_time_panel)
	var all_time_box := Ui.vbox(6)
	all_time_panel.add_child(all_time_box)
	all_time_box.add_child(Ui.section("ALL-TIME RECORDS", 14))
	var s := SaveManager.stats()
	var best_any := 0
	var best_any_mode := "—"
	for m in Branding.MODES:
		var p := SaveManager.personal_best(m)
		if int(p["score"]) > best_any:
			best_any = int(p["score"])
			best_any_mode = Branding.mode_short(m)
	Ui.stat_row(all_time_box, "Highest score", Ui.fmt(best_any), Ui.GOLD)
	Ui.stat_row(all_time_box, "from", best_any_mode, Ui.MUTED)
	Ui.stat_row(all_time_box, "Victories", str(SaveManager.win_count()), Ui.GOOD)
	Ui.stat_row(all_time_box, "Total lines", Ui.fmt(int(s.get("lines", 0))))
	Ui.stat_row(all_time_box, "Total games", str(int(s.get("games", 0))))
	Ui.stat_row(all_time_box, "Total time", Ui.clock(float(s.get("time", 0.0))))

	# Names quick-pick panel: reuse a name on the next finish or just inspect.
	var names_panel := Ui.panel()
	_side_box.add_child(names_panel)
	var names_box := Ui.vbox(6)
	names_panel.add_child(names_box)
	var known := SaveManager.known_names()
	names_box.add_child(Ui.section("LEADERBOARD NAMES (%d / %d)" % [known.size(), SaveManager.MAX_NAMES], 14))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for n in known:
		var chip := Ui.button(n, 13, false, 90)
		chip.custom_minimum_size = Vector2(90, 32)
		chip.pressed.connect(func() -> void:
			if _name_field != null:
				_name_field.text = n
				_save_name())
		flow.add_child(chip)
	names_box.add_child(flow)
	var names_note := Ui.wrapped(
		"Up to %d names are kept. Every finished run lets you pick one of these or type a new one; "
		% SaveManager.MAX_NAMES
		+ "when the list is full, a new name replaces the oldest.", 12, Ui.MUTED)
	names_note.custom_minimum_size = Vector2(260, 0)
	names_box.add_child(names_note)


# -------------------------------------------------------------------- rows

func _make_header() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Ui.style(Ui.PANEL_LIGHT, 6, Color(1, 1, 1, 0.08), 1, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	row.add_child(_cell("#", 34, Ui.SECTION))
	row.add_child(_cell("PLAYER", 150, Ui.SECTION))
	row.add_child(_cell("SCORE", 110, Ui.SECTION, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell("LEVEL", 60, Ui.SECTION, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell("LINES", 60, Ui.SECTION, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell("TIME", 70, Ui.SECTION, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell("DATE", 100, Ui.SECTION, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell("RESULT", 96, Ui.SECTION, HORIZONTAL_ALIGNMENT_RIGHT))
	return panel


func _entry_row(rank: int, entry: Dictionary, player: String) -> Control:
	var bg := Ui.PANEL if rank % 2 == 0 else Color("101828")
	if rank == 1:
		bg = Color("2a2410")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Ui.style(bg, 6, Color(0, 0, 0, 0), 0, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var rank_color := Ui.GOLD if rank == 1 else Ui.TEXT
	row.add_child(_cell(str(rank), 34, rank_color))
	var entry_name := str(entry.get("name", "?"))
	var name_color := Ui.ACCENT if entry_name == player else Ui.TEXT
	row.add_child(_cell(entry_name, 150, name_color))
	row.add_child(_cell(Ui.fmt(int(entry.get("score", 0))), 110, Ui.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell(str(entry.get("level", 0)), 60, Ui.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell(str(entry.get("lines", 0)), 60, Ui.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell(Ui.clock(float(entry.get("duration", 0))), 70, Ui.MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(_cell(str(entry.get("date", "")), 100, Ui.MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	var won := bool(entry.get("won", false))
	row.add_child(_cell("WIN" if won else "FINISHED", 96, Ui.GOOD if won else Ui.MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	return panel


func _cell(text: String, width: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Control:
	var l := Ui.label(text, 15, color)
	l.custom_minimum_size = Vector2(width, 0)
	l.horizontal_alignment = align
	return l
