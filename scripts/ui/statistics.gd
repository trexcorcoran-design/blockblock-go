extends Screen

## Player statistics: lifetime totals, personal bests per mode and a summary of
## milestone progress. Everything here is read from the persistent save.


func _build_content() -> void:
	var heading := Ui.title("STATISTICS", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(heading)

	var s := SaveManager.stats()
	var games := int(s.get("games", 0))

	if games == 0:
		var empty := Ui.wrapped(
			"No games recorded yet. Finish a run and choose a name for it on the finish screen — "
			+ "statistics, personal bests and leaderboard entries all appear here straight away.",
			17, Ui.MUTED)
		empty.custom_minimum_size = Vector2(760, 0)
		content.add_child(empty)
		content.add_child(Ui.spacer(10))
		var play := Ui.button("PLAY CHAMPIONS EDITION", 20, true, 340)
		play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		play.pressed.connect(func() -> void:
			GameScreen.start_mode = "champions"
			_scene("res://scenes/game.tscn"))
		content.add_child(play)
		return

	# ------------------------------------------------------------ totals
	var cards := GridContainer.new()
	cards.columns = 4
	cards.add_theme_constant_override("h_separation", 12)
	cards.add_theme_constant_override("v_separation", 12)
	content.add_child(cards)

	var highest_score := 0
	var highest_level := 0
	for mode in Branding.MODES:
		var best_mode := SaveManager.personal_best(mode)
		highest_score = maxi(highest_score, int(best_mode["score"]))
		highest_level = maxi(highest_level, int(best_mode["level"]))
	var avg := SaveManager.average_score()

	_card(cards, "GAMES PLAYED", str(games))
	_card(cards, "TOTAL TIME", Ui.clock(float(s.get("time", 0.0))))
	_card(cards, "TOTAL LINES", Ui.fmt(int(s.get("lines", 0))))
	_card(cards, "MILESTONES", "%d / %d" % [
		SaveManager.achieved_milestones().size(),
		Milestones.ENTRIES.size(),
	], Ui.PURPLE)
	_card(cards, "HIGHEST SCORE", Ui.fmt(highest_score), Ui.GOLD)
	_card(cards, "HIGHEST LEVEL", str(highest_level), Ui.GOLD)
	_card(cards, "LONGEST GAME", Ui.clock(float(s.get("longest", 0.0))))
	_card(cards, "AVERAGE SCORE", Ui.fmt(int(avg)))

	# -------------------------------------------------- per-mode details
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	content.add_child(columns)

	for mode in Branding.MODES:
		var panel := Ui.panel()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(panel)
		var box := Ui.vbox(5)
		panel.add_child(box)
		var mode_color := Ui.ACCENT
		if mode == "classic":
			mode_color = Ui.GOLD
		elif mode == "impossible":
			mode_color = Ui.BAD
		box.add_child(Ui.label(
			Branding.mode_name(mode).to_upper(),
			15, mode_color))
		box.add_child(Ui.spacer(4))
		var pb := SaveManager.personal_best(mode)
		Ui.stat_row(box, "Best score", Ui.fmt(int(pb["score"])), Ui.GOLD)
		Ui.stat_row(box, "Best level", str(int(pb["level"])))
		Ui.stat_row(box, "Most lines", str(int(pb["lines"])))

		var mode_games := 0
		var mode_lines := 0
		var mode_best_combo := 0
		var mode_tspins := 0
		var mode_tetrises := 0
		for entry in SaveManager.data.get("leaderboard", []):
			if str(entry.get("mode", "")) != mode:
				continue
			mode_games += 1
			mode_lines += int(entry.get("lines", 0))
			mode_best_combo = maxi(mode_best_combo, int(entry.get("combo", 0)))
			mode_tspins += int(entry.get("tspins", 0))
			mode_tetrises += int(entry.get("tetrises", 0))
		box.add_child(Ui.spacer(4))
		Ui.stat_row(box, "Recorded runs", str(mode_games))
		Ui.stat_row(box, "Lines in records", Ui.fmt(mode_lines))
		Ui.stat_row(box, "Four-line clears", Ui.fmt(mode_tetrises))
		Ui.stat_row(box, "T-spins", Ui.fmt(mode_tspins))
		Ui.stat_row(box, "Best combo", str(mode_best_combo))

	# ----------------------------------------------------------- actions
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)

	var lb := Ui.button("LEADERBOARDS", 17, false, 220)
	lb.custom_minimum_size = Vector2(220, 44)
	lb.pressed.connect(_scene.bind("res://scenes/leaderboards.tscn"))
	actions.add_child(lb)

	var ms := Ui.button("MILESTONES", 17, false, 220)
	ms.custom_minimum_size = Vector2(220, 44)
	ms.pressed.connect(_scene.bind("res://scenes/milestones.tscn"))
	actions.add_child(ms)


func _card(parent: Container, title: String, value: String, color: Color = Ui.TEXT) -> void:
	var panel := Ui.panel(Ui.PANEL, 10, 14)
	panel.custom_minimum_size = Vector2(220, 84)
	parent.add_child(panel)
	var box := Ui.vbox(2)
	panel.add_child(box)
	box.add_child(Ui.label(title, 12, Ui.MUTED))
	var v := Ui.label(value, 26, color)
	box.add_child(v)
