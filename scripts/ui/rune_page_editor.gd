class_name RunePageEditor
extends ConfirmationDialog

var page: Dictionary
var fields: VBoxContainer
var champion_id := ""
var preset_name := ""
var show_legacy := true
var description: Label
var _hovered: Array = []
var _expanded_info := false
static var _icons := {}


func open(player_name: String, initial: Dictionary, save: Callable, cid := "") -> void:
	title = "RUNES - " + player_name
	theme = UiKit.loadout_theme()
	UiKit.skin_window(self)
	ok_button_text = "APPLY RUNE PAGE"
	champion_id = cid
	page = initial.duplicate(true) if Runes.valid(initial) else Runes.preset("bruiser")
	fields = VBoxContainer.new()
	fields.add_theme_constant_override("separation", 10)
	add_child(fields)
	confirmed.connect(func():
		if not preset_name.is_empty() and not champion_id.is_empty():
			Game.prefs.preferred_runes[champion_id] = preset_name
			Game.save_settings()
		save.call(Runes.canonical(page))
		queue_free())
	canceled.connect(queue_free)
	_refresh()
	var screen := get_tree().root.get_visible_rect().size
	popup_centered(Vector2i(mini(1060, int(screen.x) - 36), mini(650, int(screen.y) - 36)))


func _refresh() -> void:
	for child in fields.get_children():
		fields.remove_child(child)
		child.queue_free()
	_presets()
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	fields.add_child(columns)
	var primary := _scroll(_pane(columns, 1.5))
	_tree(primary, "primary")
	for i in 4:
		_heading(primary, ["KEYSTONE", "PRIMARY ROW 1", "PRIMARY ROW 2", "PRIMARY ROW 3"][i], Runes.TREE_COLORS[page.primary])
		_choices(primary, _row(page.primary, i, page.major), "major", i, 4 if i == 0 else 3)
	var secondary_panel := _pane(columns, 1.0)
	var secondary := _scroll(secondary_panel)
	_tree(secondary, "secondary")
	_heading(secondary, "SELECT TWO RUNES FROM DIFFERENT ROWS (%d/2)" % page.minor.size(), Runes.TREE_COLORS[page.secondary])
	for i in range(1, 4):
		_choices(secondary, _row(page.secondary, i, page.minor), "minor", i, 3)
	for i in 3:
		_heading(secondary_panel, ["OFFENSE", "FLEX", "DEFENSE"][i], Color("bfa469"))
		_choices(secondary_panel, Runes.SHARDS[i], "shards", i, 3)
	_hovered = []
	description = UiKit.label(fields, "Choose one rune in each primary row, two secondary runes and three shards.\nAll current and historical choices are available. Hover a rune; hold Shift for numbers and patch details.")
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.y = 48
	get_ok_button().disabled = not Runes.valid(page)


func _pane(parent: Control, ratio: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	parent.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	return body


func _scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	scroll.add_child(column)
	return column


func _heading(parent: Control, text: String, color: Color) -> void:
	var label := UiKit.label(parent, text)
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = color
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _tree(parent: Control, key: String) -> void:
	_heading(parent, key.to_upper() + " PATH - " + str(page[key]).to_upper(), Runes.TREE_COLORS[page[key]])
	var row := UiKit.row(parent)
	row.add_theme_constant_override("separation", 4)
	for tree in Runes.TREES:
		var b := UiKit.button(row, "", _change_tree.bind(key, tree))
		b.icon = icon(hash(tree), Runes.TREE_COLORS[tree])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", 11)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44
		b.tooltip_text = tree
		b.modulate = Color.WHITE if page[key] == tree else Color(0.65, 0.65, 0.65)
		if page[key] == tree:
			b.add_theme_stylebox_override("normal", UiKit.panel_style(Color("233b48"), Runes.TREE_COLORS[tree]))


func _change_tree(key: String, tree: String) -> void:
	var other := "secondary" if key == "primary" else "primary"
	if tree == page[other]:
		page[other] = page[key]
	page[key] = tree
	for i in 4:
		if not Runes._has(Runes.row(page.primary, i), page.major[i]):
			page.major[i] = Runes.TREES[page.primary][i][0][0]
	if Runes.secondary_rows(page.secondary, page.minor).size() != 2:
		page.minor = [Runes.TREES[page.secondary][1][0][0], Runes.TREES[page.secondary][2][0][0]]
	preset_name = ""
	_refresh.call_deferred()


func _row(tree: String, index: int, selected: Array) -> Array:
	var choices: Array = Runes.TREES[tree][index].duplicate()
	for choice in Runes.LEGACY.get(tree, {}).get(index, []):
		if show_legacy or choice[0] in selected:
			choices.append(choice)
	return choices


func _choices(parent: Control, choices: Array, key: String, slot: int, count: int) -> void:
	var grid := GridContainer.new()
	grid.columns = count
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	for choice: Array in choices:
		var selected: bool = choice[0] in page[key] if key == "minor" else choice[0] == page[key][slot]
		var color: Color = Runes.TREE_COLORS[page.primary if key == "major" else page.secondary] if key != "shards" else Color("c8ac70")
		var b := UiKit.button(grid, choice[1], _select.bind(key, slot, int(choice[0])))
		b.set_meta("rune_key", key)
		b.set_meta("rune_row", slot)
		b.icon = icon(choice[0], color)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(88 if key != "major" else 104, 34 if key == "shards" else (76 if key == "major" and slot == 0 else 44))
		if key != "major" or slot != 0:
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 11)
		var normal := UiKit.panel_style(Color("1d3540") if selected else Color("0a1822"), color if selected else Color("35434a"))
		normal.content_margin_left = 5
		normal.content_margin_right = 5
		normal.content_margin_top = 3
		normal.content_margin_bottom = 3
		b.add_theme_stylebox_override("normal", normal)
		b.tooltip_text = str(choice[1]) + "\n" + Runes.tooltip(choice)
		b.mouse_entered.connect(func():
			_hovered = choice
			_show_description())
		b.modulate = Color.WHITE if selected else Color(0.67, 0.7, 0.74)


func _select(key: String, slot: int, id: int) -> void:
	if key == "minor":
		if id in page.minor:
			page.minor.erase(id)
		else:
			for old in page.minor.duplicate():
				if Runes.secondary_rows(page.secondary, [old]).has(slot):
					page.minor.erase(old)
			if page.minor.size() == 2:
				page.minor.pop_front()
			page.minor.append(id)
	else:
		page[key][slot] = id
	preset_name = ""
	_refresh.call_deferred()


func _presets() -> void:
	var row := UiKit.row(fields)
	if Game.characters.has(champion_id):
		var pages := ChampionPresets.runes(Game.characters[champion_id])
		var names := pages.keys()
		var pick := OptionButton.new()
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.clip_text = true
		pick.add_item("Custom draft")
		preset_name = ""
		for name in names:
			pick.add_item(str(name))
			if pages[name] == page:
				pick.select(pick.item_count - 1)
				preset_name = str(name)
		pick.item_selected.connect(func(i):
			if i == 0:
				return
			preset_name = str(names[i - 1])
			page = pages[names[i - 1]].duplicate(true)
			_refresh.call_deferred())
		row.add_child(pick)
		var save := UiKit.button(row, "Save own preset", _save_preset)
		save.disabled = not Runes.valid(page)
	UiKit.label(row, "Includes historical runes")


func _process(_delta: float) -> void:
	var expanded := Input.is_key_pressed(KEY_SHIFT)
	if expanded != _expanded_info:
		_expanded_info = expanded
		_show_description()


func _show_description() -> void:
	if not _hovered.is_empty() and is_instance_valid(description):
		description.text = str(_hovered[1]) + "\n" + (Runes.tooltip(_hovered) if _expanded_info
			else str(_hovered[2]) + "\nHold Shift for detailed values and patch.")


func _save_preset() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Name this champion's rune preset"
	var input := LineEdit.new()
	input.placeholder_text = "My matchup page"
	dialog.add_child(input)
	add_child(dialog)
	dialog.confirmed.connect(func():
		var problem := ChampionPresets.save_custom(champion_id, input.text, page, true)
		if not problem.is_empty():
			description.text = problem
		else:
			preset_name = "Custom: " + input.text.strip_edges()
			_refresh.call_deferred()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(420, 100))
	input.grab_focus()


static func icon(id: int, color: Color) -> Texture2D:
	var key := str(id) + color.to_html()
	if _icons.has(key):
		return _icons[key]
	var symbols := {8005: "three", 8008: "bow", 8021: "leaf", 8010: "axe",
		8112: "bolt", 8124: "heart", 8128: "skull", 9923: "three",
		8214: "star", 8229: "orb", 8230: "dash", 8437: "grasp", 8439: "shield",
		8465: "shield", 8351: "orb", 8360: "book", 8369: "eye", 6362: "bolt",
		8446: "hammer", 8473: "shield", 8451: "tree", 8009: "orb", 9104: "bow",
		9105: "bolt", 9103: "heart", 9111: "heal", 8014: "blade", 8299: "blade",
		5008: "blade", 5005: "bow", 5007: "bolt", 5001: "heart", 5011: "heart", 5010: "dash", 5013: "shield",
		8126: "blade", 8139: "heal", 8143: "dash", 8137: "eye", 8140: "skull", 8141: "eye",
		8135: "star", 8105: "dash", 8106: "bolt", 8136: "skull", 8120: "eye", 8138: "eye", 8134: "hammer", 8132: "heal",
		9102: "shield", 9107: "shield", 8224: "orb", 8226: "orb", 8275: "dash", 8210: "bolt",
		8234: "dash", 8233: "eye", 8237: "flame", 8232: "dash", 8236: "bolt", 8225: "shield", 8243: "orb",
		8429: "shield", 8453: "heal", 8242: "shield", 8430: "shield", 8435: "shield", 8472: "leaf",
		8306: "bolt", 8304: "dash", 8321: "star", 8313: "three", 8352: "heal", 8345: "heart",
		8347: "orb", 8410: "dash", 8316: "book", 8323: "star", 8324: "orb", 8317: "skull", 8339: "heart"}
	for tree in {"Precision": "three", "Domination": "bolt", "Sorcery": "orb", "Resolve": "tree", "Inspiration": "star"}:
		symbols[hash(tree)] = {"Precision": "three", "Domination": "bolt", "Sorcery": "orb", "Resolve": "tree", "Inspiration": "star"}[tree]
	var symbol: String = symbols.get(id, "")
	if symbol.is_empty():
		var name := Runes.keystone_name(id).to_lower()
		for tree in Runes.TREES:
			for row in Runes.TREES[tree]:
				for choice in row:
					if choice[0] == id: name = str(choice[1]).to_lower()
		if "shield" in name or "plate" in name or "resist" in name: symbol = "shield"
		elif "heal" in name or "life" in name or "wind" in name: symbol = "heal"
		elif "mana" in name or "mind" in name: symbol = "orb"
		elif "speed" in name or "foot" in name: symbol = "dash"
		elif "damage" in name or "force" in name or "strike" in name: symbol = "blade"
		else: symbol = "star"
	var texture := UiKit.symbol_icon(symbol, color, true)
	var image := texture.get_image()
	image.resize(28, 28, Image.INTERPOLATE_LANCZOS)
	texture = ImageTexture.create_from_image(image)
	_icons[key] = texture
	return texture
