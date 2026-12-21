extends Screen

## Milestone catalogue: every entry in Milestones.ENTRIES, grouped by mode.
## Achieved entries show their historical fact; locked ones show only the
## requirement. Adding milestones to milestones.gd updates this automatically.


func _build_content() -> void:
	var heading := Ui.title("HISTORICAL MILESTONES", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(heading)

	var achieved := SaveManager.achieved_milestones()
	var intro := Ui.wrapped(
		"%d of %d milestones achieved. Milestones mark personal progress and link to documented "
		% [achieved.size(), Milestones.ENTRIES.size()]
		+ "moments in the genre's history — they never claim a verified world record.",
		14, Ui.MUTED)
	intro.custom_minimum_size = Vector2(900, 0)
	content.add_child(intro)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	var column := Ui.vbox(8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)

	for mode in Branding.MODES:
		if Milestones.for_mode(mode).is_empty():
			continue
		column.add_child(_section_header(
			Branding.mode_name(mode).to_upper(), _mode_color(mode)))
		for entry in Milestones.for_mode(mode):
			column.add_child(_entry_card(entry, achieved.has(str(entry["id"]))))


func _mode_color(mode: String) -> Color:
	match mode:
		"classic":
			return Ui.GOLD
		"impossible":
			return Ui.BAD
	return Ui.ACCENT


func _section_header(text: String, color: Color) -> Control:
	var l := Ui.label(text, 16, color)
	l.custom_minimum_size = Vector2(0, 34)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return l


func _entry_card(entry: Dictionary, unlocked: bool) -> Control:
	var bg := Ui.PANEL if unlocked else Color("0d1424")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Ui.style(
		bg, 8, Ui.PURPLE if unlocked else Color(1, 1, 1, 0.06), 1, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	var text_box := Ui.vbox(3)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	text_box.add_child(title_row)
	var badge := Ui.label("★" if unlocked else "☆", 20, Ui.GOLD if unlocked else Ui.MUTED)
	badge.custom_minimum_size = Vector2(22, 0)
	title_row.add_child(badge)
	title_row.add_child(Ui.label(str(entry["title"]), 18, Ui.TEXT if unlocked else Ui.MUTED))

	text_box.add_child(Ui.label(str(entry["text"]), 14, Ui.ACCENT if unlocked else Ui.MUTED))

	if unlocked:
		var fact := Ui.label(str(entry["fact"]), 13, Ui.MUTED)
		fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fact.custom_minimum_size = Vector2(760, 0)
		text_box.add_child(fact)
	else:
		text_box.add_child(Ui.label(_requirement(entry), 13, Color(Ui.MUTED, 0.8)))

	var state := Ui.label("ACHIEVED" if unlocked else "LOCKED", 12, Ui.GOLD if unlocked else Ui.MUTED)
	state.custom_minimum_size = Vector2(96, 0)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(state)
	return panel


func _requirement(entry: Dictionary) -> String:
	var stat := str(entry["stat"])
	var value := int(entry["value"])
	match stat:
		"level":
			return "Reach level %d" % value
		"score":
			return "Score %s points" % Ui.fmt(value)
		"lines":
			return "Clear %s lines" % Ui.fmt(value)
		"tetrises":
			return "Clear %d four-line %s" % [value, "clear" if value == 1 else "clears"]
		"tspins":
			return "Perform %d T-spins" % value
		"combo":
			return "Reach a %d-combo" % value
	return "Reach %d %s" % [value, stat]
