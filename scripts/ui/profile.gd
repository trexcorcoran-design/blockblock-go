extends Screen

## Player profile: who you are, what you have recorded, and what is (and is
## not) stored for you.
##
## The internal player id is generated once and never derived from any
## leaderboard name, so renaming a run cannot orphan local records. There is no
## single display name to set: each finished run picks the name it goes on the
## board under. Everything recorded here is solo and local to this device.
## Multiplayer (Pass & Play, Tournament and LAN) never touches these records,
## and permanent per-win trophies are not tracked in this offline build.

func _build_content() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var column := Ui.vbox(12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)

	var heading := Ui.title("PLAYER PROFILE", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(heading)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)

	var left := Ui.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	_build_identity(left)

	var right := Ui.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_build_records(right)

	var recent_panel := Ui.panel()
	left.add_child(recent_panel)
	var recent_box := Ui.vbox(4)
	recent_panel.add_child(recent_box)
	recent_box.add_child(Ui.section("RECENT RESULTS", 14))
	var recent := _recent_entries()
	if recent.is_empty():
		recent_box.add_child(Ui.wrapped(
			"No finished games yet. Play a game and the result appears here and on the leaderboard.",
			14, Ui.MUTED))
	else:
		for entry in recent:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			recent_box.add_child(row)
			var mode := Ui.label(Branding.mode_name(str(entry.get("mode", ""))), 13, Ui.MUTED)
			mode.custom_minimum_size = Vector2(150, 0)
			row.add_child(mode)
			var entry_name := Ui.label(str(entry.get("name", "?")), 13, Ui.ACCENT)
			entry_name.custom_minimum_size = Vector2(100, 0)
			row.add_child(entry_name)
			var score := Ui.label(Ui.fmt(int(entry.get("score", 0))), 14, Ui.GOLD)
			score.custom_minimum_size = Vector2(110, 0)
			score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(score)
			var detail := Ui.label(
				"LV %d · %d lines · %s" % [
					int(entry.get("level", 0)), int(entry.get("lines", 0)),
					str(entry.get("date", ""))],
				13, Ui.MUTED)
			detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(detail)
			if bool(entry.get("won", false)):
				row.add_child(Ui.label("WIN", 12, Ui.GOOD))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	var lb := Ui.button("LEADERBOARDS", 16, false, 210)
	lb.custom_minimum_size = Vector2(210, 42)
	lb.pressed.connect(_scene.bind("res://scenes/leaderboards.tscn"))
	actions.add_child(lb)
	var ms := Ui.button("MILESTONES", 16, false, 210)
	ms.custom_minimum_size = Vector2(210, 42)
	ms.pressed.connect(_scene.bind("res://scenes/milestones.tscn"))
	actions.add_child(ms)
	var st := Ui.button("STATISTICS", 16, false, 210)
	st.custom_minimum_size = Vector2(210, 42)
	st.pressed.connect(_scene.bind("res://scenes/statistics.tscn"))
	actions.add_child(st)


# ------------------------------------------------------------------ identity

func _build_identity(parent: Container) -> void:
	var panel := Ui.panel()
	parent.add_child(panel)
	var box := Ui.vbox(6)
	panel.add_child(box)
	box.add_child(Ui.section("IDENTITY", 14))
	box.add_child(Ui.label("Local player", 22, Ui.TEXT))
	box.add_child(Ui.wrapped(
		"Scores, records and milestones are stored on this device under one permanent player id. "
		+ "Names on the leaderboards are chosen on the finish screen after each run.",
		13, Ui.MUTED))

	box.add_child(Ui.spacer(6))
	box.add_child(Ui.section("PERMANENT PLAYER ID", 11))
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 8)
	box.add_child(id_row)
	var id_label := Ui.label(SaveManager.player_id(), 13, Ui.ACCENT)
	id_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	id_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_row.add_child(id_label)
	var copy := Ui.button("COPY", 11, false, 80)
	copy.custom_minimum_size = Vector2(80, 32)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(SaveManager.player_id())
		copy.text = "COPIED")
	id_row.add_child(copy)
	box.add_child(Ui.wrapped(
		"This id is generated once and never changes. Scores and milestones are attached to it, "
		+ "independent of any name chosen after a run, so renaming a run cannot lose progress.",
		12, Ui.MUTED))

	box.add_child(Ui.spacer(4))
	_build_names(box)


func _build_names(box: VBoxContainer) -> void:
	var names := SaveManager.known_names()
	box.add_child(Ui.section("SAVED NAMES (%d / %d)" % [names.size(), SaveManager.MAX_NAMES], 11))
	if names.is_empty():
		box.add_child(Ui.label("No names yet — finish a run and choose one.", 13, Ui.MUTED))
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for n in names:
		var chip := Ui.label(n, 13, Ui.TEXT)
		chip.add_theme_stylebox_override("normal", Ui.style(Ui.PANEL_LIGHT, 8, Color(1, 1, 1, 0.14), 1, 8))
		flow.add_child(chip)
	box.add_child(flow)
	box.add_child(Ui.wrapped(
		"Every finished run asks which of these names (or a new one) goes on the local leaderboard. "
		+ "Up to %d names are kept; choosing a new one when full replaces the oldest. " % SaveManager.MAX_NAMES
		+ "Nothing leaves this device — there is no online account or upload in this build.",
		12, Ui.MUTED))


# ------------------------------------------------------------------- records

func _build_records(parent: Container) -> void:
	var panel := Ui.panel()
	parent.add_child(panel)
	var box := Ui.vbox(6)
	panel.add_child(box)
	box.add_child(Ui.section("RECORDS", 14))

	for mode in Branding.MODES:
		var best := SaveManager.personal_best(mode)
		box.add_child(Ui.label(Branding.mode_name(mode).to_upper(), 12, Branding.mode_color(mode)))
		Ui.stat_row(box, "Best score", Ui.fmt(int(best.get("score", 0))), Ui.GOLD)
		Ui.stat_row(box, "Best level", str(int(best.get("level", 0))))
		Ui.stat_row(box, "Best lines", str(int(best.get("lines", 0))))
		Ui.stat_row(box, "Win goal", "%d lines" % Branding.win_lines(mode), Ui.GOOD)
		box.add_child(Ui.spacer(4))

	var s := SaveManager.stats()
	Ui.stat_row(box, "Games played", str(int(s.get("games", 0))))
	Ui.stat_row(box, "Victories", str(SaveManager.win_count()), Ui.GOOD)
	Ui.stat_row(box, "Total lines", Ui.fmt(int(s.get("lines", 0))))
	Ui.stat_row(box, "Total time", Ui.clock(float(s.get("time", 0.0))))
	Ui.stat_row(box, "Milestones", str(SaveManager.achieved_milestones().size()))

	box.add_child(Ui.spacer(6))
	box.add_child(Ui.label("TOURNAMENTS & TROPHIES", 12, Ui.ACCENT))
	box.add_child(Ui.wrapped(
		"Tournament mode is on — single-elimination knockout brackets for 2–8 players, random draw, "
		+ "1v1 bouts, available as Pass & Play on this device and over LAN in the Windows and Android apps. "
		+ "Tournament and other multiplayer runs are throwaway: they never touch the solo records, "
		+ "leaderboards or statistics shown here, and permanent per-win trophies are not tracked in this offline build.",
		12, Ui.MUTED))


func _recent_entries() -> Array:
	var all: Array = []
	for mode in Branding.MODES:
		for entry in SaveManager.leaderboard_for(mode):
			all.append(entry)
	# Newest first: the leaderboard is stored best-first, so reverse by date.
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("date", "")) > str(b.get("date", "")))
	return all.slice(0, 5)
