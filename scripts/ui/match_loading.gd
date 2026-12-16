extends CanvasLayer

var world: World
var rows := {}
var status: Label


func _ready() -> void:
	layer = 100
	var compact := get_viewport().get_visible_rect().size.y < 800
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UiKit.loadout_theme()
	add_child(root)
	var background := ColorRect.new()
	background.color = Color("080c17")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	var title := Label.new()
	title.text = str(Game.loading_config.map_data.get("name", "Loading Match")).to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", UiKit.GOLD)
	column.add_child(title)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(status)
	for team in 2:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		var line := HBoxContainer.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 16)
		scroll.add_child(line)
		for pid in Game.loading_config.players:
			var player: Dictionary = Game.loading_config.players[pid]
			if int(player.team) != team:
				continue
			var panel := PanelContainer.new()
			panel.custom_minimum_size = Vector2(150, 200)
			panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color("121a28"), Game.TEAM_COLORS[team].darkened(0.35)))
			line.add_child(panel)
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 3 if compact else 6)
			panel.add_child(card)
			var portrait := TextureRect.new()
			portrait.texture = UiKit.placeholder(Game.characters[player.character])
			portrait.custom_minimum_size = Vector2(48, 48) if compact else Vector2(80, 80)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			card.add_child(portrait)
			var name_label := Label.new()
			name_label.text = player.name
			name_label.tooltip_text = name_label.text
			var long_name := ThemeDB.fallback_font.get_string_size(player.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > 150
			name_label.custom_minimum_size = Vector2(150, 36 if long_name and not compact else 24)
			name_label.add_theme_font_size_override("font_size", 14)
			name_label.add_theme_color_override("font_color", Color("fff0c8"))
			if not compact:
				name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				name_label.max_lines_visible = 2
			name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			name_label.clip_text = true
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_child(name_label)
			var champion := Label.new()
			champion.text = Game.characters[player.character].name + (" [BOT]" if bool(player.get("bot", false)) else "")
			champion.tooltip_text = champion.text
			if compact: champion.add_theme_font_size_override("font_size", 14)
			champion.clip_text = true
			champion.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_child(champion)
			var spells := HBoxContainer.new()
			spells.alignment = BoxContainer.ALIGNMENT_CENTER
			card.add_child(spells)
			for id in player.get("summoners", Game.default_summoners(player.character)):
				var spell: Dictionary = Game.summoners[id]
				var icon := TextureRect.new()
				icon.texture = UiKit.symbol_icon(spell.glyph, Color(spell.color), true)
				icon.custom_minimum_size = Vector2(24, 24)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.tooltip_text = spell.name + "\n" + spell.description
				spells.add_child(icon)
			var runes := GridContainer.new()
			runes.columns = 5
			runes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			card.add_child(runes)
			var page: Dictionary = player.get("runes", Game.default_runes(player.character))
			for entry in Runes.page_entries(page):
				var icon := TextureRect.new()
				icon.texture = RunePageEditor.icon(entry.id, entry.color)
				icon.custom_minimum_size = Vector2(20, 20) if compact else Vector2(24, 24)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.tooltip_text = entry.tooltip
				runes.add_child(icon)
			var bar := ProgressBar.new()
			bar.max_value = 100.0
			if compact: bar.add_theme_font_size_override("font_size", 14)
			var fill := StyleBoxFlat.new()
			fill.bg_color = Game.TEAM_COLORS[team].lightened(0.15)
			bar.add_theme_stylebox_override("fill", fill)
			card.add_child(bar)
			var detail := Label.new()
			detail.custom_minimum_size.x = 150
			if compact:
				detail.custom_minimum_size.y = 18
				detail.add_theme_font_size_override("font_size", 12)
				detail.clip_text = true
				detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			else:
				detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_child(detail)
			rows[pid] = {"bar": bar, "detail": detail, "bot": bool(player.get("bot", false)),
				"runes": runes, "name": name_label, "spells": spells}
	var cancel := Button.new()
	cancel.text = "Return everyone to lobby" if Game.is_host() else "Leave match"
	cancel.pressed.connect(func():
		if Game.is_host():
			Game.return_to_lobby()
		else:
			Game.leave()
			Game.left_game.emit("Left during match loading."))
	column.add_child(cancel)
	Game.loading_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var failed := false
	var waiting := false
	for pid in rows:
		var card: Dictionary = rows[pid]
		var row: Dictionary = Game.loading_players.get(1 if card.bot else pid, {})
		card.bar.value = float(row.get("progress", 0.0)) * 100.0
		var error := str(row.get("error", ""))
		if not bool(row.get("disconnected", false)):
			failed = failed or error != ""
			waiting = waiting or float(row.get("progress", 0.0)) < 1.0
		card.detail.text = "Disconnected - bot takes over" if bool(row.get("disconnected", false)) else (
			error if error != "" else str(row.get("stage", "Preparing")))
		card.detail.tooltip_text = card.detail.text
		card.detail.modulate = Color("ff938a") if error != "" else Color("c4cbd7")
	status.text = "Loading failed. Return to the lobby, reload content and retry." if failed else (
		"Loading selected champions and battlefield. Waiting for every connected player." if waiting else "Everyone ready. Starting together...")


func _process(_delta: float) -> void:
	if not is_instance_valid(world) or world.closing or world.started:
		queue_free()
