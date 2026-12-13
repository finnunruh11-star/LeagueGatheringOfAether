extends CanvasLayer

var world: World
var rows := {}
var status: Label


func _ready() -> void:
	layer = 100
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
		var line := HBoxContainer.new()
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 16)
		column.add_child(line)
		for pid in Game.loading_config.players:
			var player: Dictionary = Game.loading_config.players[pid]
			if int(player.team) != team:
				continue
			var panel := PanelContainer.new()
			panel.custom_minimum_size = Vector2(150, 200)
			panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color("121a28"), Game.TEAM_COLORS[team].darkened(0.35)))
			line.add_child(panel)
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 10)
			panel.add_child(card)
			var portrait := TextureRect.new()
			portrait.texture = UiKit.placeholder(Game.characters[player.character])
			portrait.custom_minimum_size = Vector2(112, 112)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			card.add_child(portrait)
			var name_label := Label.new()
			name_label.text = player.name + (" [BOT]" if bool(player.get("bot", false)) else "")
			name_label.clip_text = true
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_child(name_label)
			var champion := Label.new()
			champion.text = Game.characters[player.character].name
			champion.clip_text = true
			champion.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_child(champion)
			var bar := ProgressBar.new()
			bar.max_value = 100.0
			card.add_child(bar)
			var detail := Label.new()
			detail.custom_minimum_size.x = 150
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_child(detail)
			rows[pid] = {"bar": bar, "detail": detail, "bot": bool(player.get("bot", false))}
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
		card.detail.modulate = Color("ff938a") if error != "" else Color("c4cbd7")
	status.text = "Loading failed. Return to the lobby, reload content and retry." if failed else (
		"Loading selected champions and battlefield. Waiting for every connected player." if waiting else "Everyone ready. Starting together...")


func _process(_delta: float) -> void:
	if not is_instance_valid(world) or world.closing or world.started:
		queue_free()
