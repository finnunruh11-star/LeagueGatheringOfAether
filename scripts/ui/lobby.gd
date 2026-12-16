extends Control
## Lobby (used for practice and online): teams, bots, character select, map.

const CHAMPION_CARD_SIZE := Vector2(128, 142)

var main: Node
var players_box: VBoxContainer
var grid: GridContainer
var details: RichTextLabel
var map_select: OptionButton
var fog_check: CheckBox
var handicap_check: CheckBox
var build_pick: OptionButton
var lock_button: Button
var preview_portrait: TextureRect
var preview_abilities: HBoxContainer
var start_btn: Button
var status: Label
var problems: RichTextLabel
var editing := 0
var _map_ids: Array = []
var _champion_hint: Label
var _champion_cards: HBoxContainer
var _champion_scroll: ScrollContainer
var sum_pick: Array = []   # the two summoner spell OptionButtons
var rune_button: Button
var _preview_id := ""
var _expanded := false
var _suggest_button: Button
var _suggest_status: Label
var _suggest_dialog: AcceptDialog
var _suggest_list: OptionButton
var _suggest_preview: RichTextLabel
var _approve_button: Button
var _decline_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.loadout_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var bg := UiKit.Backdrop.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	margin.add_child(cols)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(285, 0)
	left.add_theme_constant_override("separation", 4)
	cols.add_child(left)
	var title := UiKit.label(left, "CHAMPION SELECT")
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color("dcc18a")
	status = UiKit.label(left, "")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.modulate = Color(1, 1, 1, 0.7)
	status.add_theme_font_size_override("font_size", 12)
	var player_scroll := ScrollContainer.new()
	player_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	player_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	player_scroll.custom_minimum_size.y = 140
	left.add_child(player_scroll)
	players_box = VBoxContainer.new()
	players_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	players_box.add_theme_constant_override("separation", 6)
	player_scroll.add_child(players_box)
	var bots := UiKit.row(left)
	UiKit.button(bots, "+ Blue bot", func(): Game.add_bot(0)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.button(bots, "+ Red bot", func(): Game.add_bot(1)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bots.visible = Game.is_host()
	var srow := UiKit.row(left)
	UiKit.label(srow, "Spells", 60)
	for i in 2:
		var o := OptionButton.new()
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.item_selected.connect(_pick_summoner.bind(i))
		srow.add_child(o)
		sum_pick.append(o)
	rune_button = UiKit.button(left, "Runes", _edit_runes)
	rune_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	build_pick = OptionButton.new()
	build_pick.clip_text = true
	build_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_pick.item_selected.connect(_select_build)
	left.add_child(build_pick)
	var mrow := UiKit.row(left)
	UiKit.label(mrow, "Map", 50)
	map_select = OptionButton.new()
	map_select.clip_text = true
	map_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_select.item_selected.connect(func(i): Game.set_map(_map_ids[i]))
	mrow.add_child(map_select)
	fog_check = CheckBox.new()
	fog_check.text = "Fog"
	fog_check.toggled.connect(func(on): Game.set_setting("fog", on))
	mrow.add_child(fog_check)
	handicap_check = CheckBox.new()
	handicap_check.text = "Only host may edit bonuses"
	handicap_check.toggled.connect(func(on): Game.set_setting("handicaps_host_only", on))
	left.add_child(handicap_check)
	if Game.online:
		_setup_suggestions(left)
	start_btn = UiKit.button(left, "START MATCH", func(): Game.start_match(true))
	start_btn.add_theme_font_size_override("font_size", 22)
	start_btn.custom_minimum_size = Vector2(0, 48)
	start_btn.visible = Game.is_host()
	UiKit.button(left, "Controls and settings", func(): add_child(SettingsMenu.new()))
	UiKit.button(left, "Leave", _leave)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(mid)
	_champion_hint = UiKit.label(mid, "")
	_champion_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tips := UiKit.label(mid, "1  PICK CHAMPION     2  CHOOSE RUNES / BUILD     3  LOCK IN")
	tips.modulate = Color("c4ab76")
	tips.add_theme_font_size_override("font_size", 13)
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_champion_cards = UiKit.row(mid)
	_champion_scroll = ScrollContainer.new()
	# Unlike DISABLED, SHOW_NEVER lets the grid shrink before its columns are recalculated.
	_champion_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_champion_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_champion_scroll.follow_focus = true
	_champion_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(_champion_scroll)
	grid = GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_champion_scroll.add_child(grid)
	_champion_scroll.resized.connect(_layout_champion_grid)
	problems = RichTextLabel.new()
	problems.bbcode_enabled = true
	problems.fit_content = true
	mid.add_child(problems)
	lock_button = UiKit.button(mid, "LOCK IN", _lock_pick)
	lock_button.custom_minimum_size.y = 50
	lock_button.add_theme_font_size_override("font_size", 23)
	lock_button.add_theme_stylebox_override("normal", UiKit.panel_style(Color("24404c"), Color("d6b979")))

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 280
	cols.add_child(right)
	var preview_heading := UiKit.label(right, "CHAMPION PREVIEW")
	preview_heading.modulate = Color("c4ab76")
	preview_heading.add_theme_font_size_override("font_size", 13)
	preview_portrait = TextureRect.new()
	preview_portrait.custom_minimum_size = Vector2(260, 190)
	preview_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var portrait_frame := PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel", UiKit.panel_style(Color("081722"), UiKit.GOLD.darkened(0.25)))
	right.add_child(portrait_frame)
	portrait_frame.add_child(preview_portrait)
	preview_abilities = UiKit.row(right)
	preview_abilities.add_theme_constant_override("separation", 8)
	details = RichTextLabel.new()
	details.bbcode_enabled = true
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(details)

	Game.lobby_changed.connect(_refresh)
	Game.content_changed.connect(_rebuild_grid)
	Game.lobby_error.connect(func(text):
		var notice := AcceptDialog.new()
		notice.title = "Lobby change rejected"
		notice.dialog_text = text
		add_child(notice)
		notice.confirmed.connect(notice.queue_free)
		notice.canceled.connect(notice.queue_free)
		notice.popup_centered())
	_rebuild_grid()
	_refresh()


func _leave() -> void:
	Game.leave()
	main.show_menu("")


func _setup_suggestions(parent: VBoxContainer) -> void:
	if Game.is_host():
		_suggest_button = UiKit.button(parent, "", func(): _suggest_dialog.popup_centered(Vector2i(520, 360)))
		_suggest_dialog = AcceptDialog.new()
		_suggest_dialog.title = "Character suggestions"
		_suggest_dialog.ok_button_text = "Close"
		add_child(_suggest_dialog)
		var panel := VBoxContainer.new()
		_suggest_dialog.add_child(panel)
		var note := UiKit.label(panel, "Only approve characters you trust. Approval lasts until you end the hosted session.")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_suggest_list = OptionButton.new()
		_suggest_list.clip_text = true
		panel.add_child(_suggest_list)
		_suggest_preview = RichTextLabel.new()
		_suggest_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_child(_suggest_preview)
		var row := UiKit.row(panel)
		_approve_button = UiKit.button(row, "Approve", _resolve_suggestion.bind(true))
		_decline_button = UiKit.button(row, "Decline", _resolve_suggestion.bind(false))
		_suggest_list.item_selected.connect(func(_index): _refresh_suggestion_preview())
		Game.suggestions_changed.connect(_refresh_suggestions)
		_refresh_suggestions()
	else:
		var picker := FileDialog.new()
		picker.title = "Choose a folder containing character.json (JSON, PNG, WebP only)"
		picker.access = FileDialog.ACCESS_FILESYSTEM
		picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		picker.current_dir = Content.characters_dir()
		picker.dir_selected.connect(Game.suggest_character)
		add_child(picker)
		UiKit.button(parent, "Suggest a character...", func(): picker.popup_centered_ratio(0.7))
	_suggest_status = UiKit.label(parent, Game.suggestion_status)
	_suggest_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Game.suggestion_status_changed.connect(func(text): _suggest_status.text = text)


func _refresh_suggestions() -> void:
	var selected := _suggest_list.get_selected_id()
	_suggest_list.clear()
	for peer in Game.pending_suggestions:
		var entry: Dictionary = Game.pending_suggestions[peer]
		_suggest_list.add_item("%s [%s]" % [entry.preview.name, entry.pack.id], peer)
	var index := _suggest_list.get_item_index(selected)
	if _suggest_list.item_count > 0:
		_suggest_list.select(maxi(index, 0))
	_suggest_button.text = "Character suggestions (%d)" % _suggest_list.item_count
	_refresh_suggestion_preview()


func _refresh_suggestion_preview() -> void:
	var peer := _suggest_list.get_selected_id()
	var entry: Dictionary = Game.pending_suggestions.get(peer, {})
	_approve_button.disabled = entry.is_empty()
	_decline_button.disabled = entry.is_empty()
	if entry.is_empty():
		_suggest_preview.text = "No pending suggestions."
		return
	var preview: Dictionary = entry.preview
	_suggest_preview.text = "%s\nSuggested by %s\n\n%s\n%s\n\n%s" % [
		preview.name, Game.players[peer].name, preview.title, preview.description, preview.abilities]


func _resolve_suggestion(approve: bool) -> void:
	# Close so the host sees the result before reviewing another suggestion.
	_suggest_dialog.hide()
	Game.resolve_character_suggestion(_suggest_list.get_selected_id(), approve)


func _layout_champion_grid() -> void:
	var width := _champion_scroll.size.x - _champion_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var gap := grid.get_theme_constant("h_separation")
	grid.columns = clampi(floori((width + gap) / (CHAMPION_CARD_SIZE.x + gap)), 1, 6)


func _rebuild_grid() -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for id in Game.sorted_character_ids():
		var def: Dictionary = Game.characters[id]
		var b := Button.new()
		b.custom_minimum_size = CHAMPION_CARD_SIZE
		b.text = def.name
		b.add_theme_font_size_override("font_size", 14)
		b.icon = UiKit.placeholder(def)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.clip_text = true
		grid.add_child(b)
		if b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x > 140.0:
			# Long names are shown in full: smaller and wrapped instead of cut off.
			b.clip_text = false
			b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			b.add_theme_font_size_override("font_size", 11)
			b.tooltip_text = def.name
		b.pressed.connect(_pick.bind(id))
		b.mouse_entered.connect(_show_details.bind(id))
	if Game.content_errors.is_empty():
		problems.text = ""
	else:
		problems.text = "[color=#ff7a6a]Content problems:[/color]\n[color=#ffb0a0]" + "\n".join(Game.content_errors) + "[/color]"
	_refresh()


func _pick(id: String) -> void:
	if editing != 0 and Game.players.has(editing):
		Game.request_change("character", id, editing)
	else:
		Game.request_change("character", id)
		Game.request_change("runes", Game.default_runes(id))
		var presets := ChampionPresets.builds(Game.characters[id])
		var preferred: String = Game.prefs.preferred_builds.get(id, "")
		var chosen: Array = presets.get(preferred, Game.prefs.builds.get(id, presets.values()[0]))
		if ChampionPresets.build_error(chosen).is_empty():
			Game.request_change("build", chosen)
	_show_details(id)


func _lock_pick() -> void:
	var pid := editing if editing != 0 else multiplayer.get_unique_id()
	if Game.players.has(pid):
		Game.request_change("lock", not bool(Game.players[pid].get("locked", false)), editing)


func _edit_handicaps(pid: int) -> void:
	var editor := HandicapEditor.new()
	add_child(editor)
	editor.open(Game.players[pid].name, Game.players[pid].get("handicaps", {}),
		func(value): Game.request_change("handicaps", value, pid))


func _select_build(index: int) -> void:
	var pid := editing if editing != 0 else multiplayer.get_unique_id()
	var chosen: Array = build_pick.get_item_metadata(index)
	Game.request_change("build", chosen, editing)
	if editing == 0 and Game.players.has(pid):
		var cid: String = Game.players[pid].get("draft_character", Game.players[pid].character) if Game.uses_random_draft(Game.settings.map) else Game.players[pid].character
		Game.prefs.builds[cid] = chosen.duplicate()
		Game.prefs.preferred_builds[cid] = build_pick.get_item_text(index)
		Game.save_settings()


func _refresh() -> void:
	if not is_inside_tree():
		return
	for c in players_box.get_children():
		players_box.remove_child(c)
		c.queue_free()
	var me := multiplayer.get_unique_id()
	var aram := Game.Mayhem.is_aram(Game.settings.map)
	var random_draft := Game.uses_random_draft(Game.settings.map)
	if editing != 0 and not Game.players.has(editing):
		editing = 0
	var ids := Game.players.keys()
	ids.sort_custom(func(a, b):
		return a < b if Game.players[a].team == Game.players[b].team else Game.players[a].team < Game.players[b].team)
	var last_team := -1
	for pid in ids:
		var p: Dictionary = Game.players[pid]
		if int(p.team) != last_team:
			last_team = int(p.team)
			var team_label := UiKit.label(players_box, Game.TEAM_NAMES[last_team].to_upper() + " TEAM")
			team_label.modulate = Game.TEAM_COLORS[last_team]
			team_label.add_theme_font_size_override("font_size", 13)
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)
		var player_frame := PanelContainer.new()
		var player_style := UiKit.panel_style(Color("0b1c27"), Game.TEAM_COLORS[clampi(int(p.team), 0, 1)].darkened(0.45))
		player_style.content_margin_top = 2
		player_style.content_margin_bottom = 2
		player_style.content_margin_left = 4
		player_style.content_margin_right = 4
		player_frame.add_theme_stylebox_override("panel", player_style)
		players_box.add_child(player_frame)
		player_frame.add_child(card)
		var row := UiKit.row(card)
		var sw := ColorRect.new()
		sw.color = Game.TEAM_COLORS[clampi(int(p.team), 0, 1)]
		sw.custom_minimum_size = Vector2(10, 30)
		row.add_child(sw)
		var cid: String = p.get("draft_character", "") if random_draft else p.character
		var cname: String = Game.characters[cid].name if Game.characters.has(cid) else "?"
		var can_edit: bool = pid == me or (Game.is_host() and p.bot)
		var name_btn := Button.new()
		name_btn.text = "%s%s\n%s%s" % [p.name, " (you)" if pid == me else "", cname,
			"  [LOCKED]" if bool(p.get("locked", false)) or bool(p.bot) else "  [PICKING]"]
		if Game.characters.has(cid):
			name_btn.icon = UiKit.placeholder(Game.characters[cid])
			name_btn.expand_icon = true
		name_btn.add_theme_font_size_override("font_size", 13)
		name_btn.clip_text = true
		name_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_btn.tooltip_text = name_btn.text
		name_btn.flat = not (editing == pid)
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.disabled = not can_edit
		name_btn.pressed.connect(_set_editing.bind(pid if pid != me else 0))
		row.add_child(name_btn)
		var bonuses: Dictionary = p.get("handicaps", {})
		var badge := UiKit.button(row, "+", _edit_handicaps.bind(pid))
		badge.custom_minimum_size = Vector2(30, 36)
		badge.tooltip_text = "POSITIVE BONUSES\n" + LobbyHandicaps.summary(bonuses)
		badge.modulate = Color("ffd26c") if LobbyHandicaps.active(bonuses) else Color("61717e")
		badge.add_theme_color_override("font_disabled_color", Color("ffd26c") if LobbyHandicaps.active(bonuses) else Color("61717e"))
		badge.disabled = not LobbyHandicaps.can_edit(pid, me, bool(Game.settings.get("handicaps_host_only", false)))
		if bool(p.get("bot", false)):
			name_btn.tooltip_text += "\n%s / %s\nClick to edit champion, difficulty and position." % [
				BotBrain.LABELS[BotBrain.level_name(p.get("difficulty", "normal"))],
				BotBrain.POSITION_LABELS[BotBrain.position_name(p.get("position", "auto"))]]
		if bool(p.get("bot", false)) and editing == pid:
			var controls := UiKit.row(card)
			_difficulty_picker(controls, pid, p)
			_bot_picker(controls, pid, p)
		if can_edit:
			UiKit.button(row, "B/R", func(): Game.request_change("team", 1 - int(p.team), pid if pid != me else 0))
		if Game.is_host() and p.bot:
			UiKit.button(row, "X", func(): Game.remove_bot(pid))
	map_select.clear()
	_map_ids = Game.maps.keys()
	_map_ids.sort()
	for i in _map_ids.size():
		map_select.add_item(str(Game.maps[_map_ids[i]].get("name", _map_ids[i])))
		if _map_ids[i] == Game.settings.map:
			map_select.select(i)
	map_select.disabled = not Game.is_host()
	fog_check.set_pressed_no_signal(not aram and bool(Game.settings.get("fog", true)))
	fog_check.disabled = aram or not Game.is_host()
	handicap_check.set_pressed_no_signal(bool(Game.settings.get("handicaps_host_only", false)))
	handicap_check.disabled = not Game.is_host()
	var md = Game.maps.get(Game.settings.map, {})
	fog_check.tooltip_text = "This map has fog of war turned off." if md is Dictionary and not bool(md.get("fog", true)) else ""
	if not Game.online:
		status.text = "Practice mode. Add bots to fight, or play alone with the training dummies."
	elif Game.is_host():
		var ips := []
		for a in IP.get_local_addresses():
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
				ips.append(a)
		status.text = "Hosting on port %d. Friends join with your IP: %s\n(Over the internet: forward UDP port %d or use a VPN like Tailscale / ZeroTier.)" % [Game.port, ", ".join(ips), Game.port]
	else:
		status.text = "Connected. Waiting for the host to start..."
	var mine = Game.players.get(editing if editing != 0 else me)
	var picked: String = mine.get("draft_character", "") if random_draft and mine != null else (mine.character if mine != null else "")
	_champion_hint.text = "%s: choose one of your random champion cards." % md.name if random_draft \
		else "Choose your champion (host can click a bot's name first to pick for it)"
	_champion_scroll.visible = not random_draft
	_champion_cards.visible = random_draft
	for c in _champion_cards.get_children():
		_champion_cards.remove_child(c)
		c.queue_free()
	if random_draft and mine != null:
		for cid in mine.get("champion_cards", []):
			var b := UiKit.button(_champion_cards, str(Game.characters[cid].name),
				func(): Game.request_change("draft_character", cid, editing))
			b.icon = UiKit.placeholder(Game.characters[cid])
			b.expand_icon = true
			b.custom_minimum_size = Vector2(225, 68)
			b.modulate = Color("ffd16e") if cid == picked else Color.WHITE
			b.mouse_entered.connect(_show_details.bind(cid))
	if not picked.is_empty():
		_show_details(picked)
	for b in grid.get_children():
		var selected: bool = Game.characters.has(picked) and b.text == Game.characters[picked].name
		b.modulate = Color.WHITE
		if selected:
			b.add_theme_stylebox_override("normal", UiKit.panel_style(Color("243b4a"), Color("d6b979")))
		else:
			b.remove_theme_stylebox_override("normal")
	lock_button.disabled = mine == null or (editing != 0 and not (Game.is_host() and bool(mine.bot)))
	lock_button.text = "LOCKED - CLICK TO UNLOCK" if mine != null and bool(mine.get("locked", false)) else "LOCK IN " + (Game.characters[picked].name.to_upper() if Game.characters.has(picked) else "")
	start_btn.disabled = false
	for p in Game.players.values():
		if not bool(p.get("bot", false)) and not bool(p.get("locked", false)):
			start_btn.disabled = true
	start_btn.tooltip_text = "Every player must lock in first." if start_btn.disabled else "All players are ready."
	_refresh_summoners(mine, mine != null and (editing == 0 or (Game.is_host() and bool(mine.bot))))
	rune_button.disabled = mine == null or (editing != 0 and not (Game.is_host() and bool(mine.bot)))
	if mine != null:
		var page: Dictionary = mine.get("runes", {})
		rune_button.text = "Runes: " + Runes.keystone(page if Runes.valid(page) else Game.default_runes(picked))
	build_pick.clear()
	build_pick.disabled = rune_button.disabled
	if Game.characters.has(picked):
		var builds := ChampionPresets.builds(Game.characters[picked])
		for name in builds:
			build_pick.add_item(str(name))
			build_pick.set_item_metadata(build_pick.item_count - 1, builds[name])
			if mine.get("build", []) == builds[name]:
				build_pick.select(build_pick.item_count - 1)
		build_pick.tooltip_text = "Choose an item build. You can switch and save your own builds in the in-game shop."


func _edit_runes() -> void:
	var me := multiplayer.get_unique_id()
	var pid := editing if editing != 0 else me
	var player: Dictionary = Game.players.get(pid, {})
	if player.is_empty():
		return
	var page: Dictionary = player.get("runes", {})
	var editor := RunePageEditor.new()
	add_child(editor)
	var cid: String = player.get("draft_character", player.character) if Game.uses_random_draft(Game.settings.map) else player.character
	editor.open(player.name, page if Runes.valid(page) else Game.default_runes(cid), func(chosen):
		if not Game.players.has(pid):
			return
		if pid == me:
			Game.prefs.runes = chosen.duplicate(true)
			Game.prefs.selected_runes[cid] = chosen.duplicate(true)
			if editor.preset_name.is_empty():
				Game.prefs.preferred_runes.erase(cid)
			else:
				Game.prefs.preferred_runes[cid] = editor.preset_name
			Game.save_settings()
		Game.request_change("runes", chosen, pid if pid != me else 0), cid)


## Bot difficulty (host can change it; the choice also becomes the default for new bots).
func _difficulty_picker(row: Control, pid: int, p: Dictionary) -> void:
	var cur := BotBrain.level_name(p.get("difficulty", "normal"))
	if not Game.is_host():
		UiKit.label(row, BotBrain.LABELS[cur])
		return
	var o := OptionButton.new()
	o.tooltip_text = "Bot difficulty\nBrick: barely plays\nNormal: a competent player\nScripting: frame-perfect - reads and dodges everything, kites, perfect last hits and builds"
	for i in BotBrain.LEVELS.size():
		o.add_item(BotBrain.LABELS[BotBrain.LEVELS[i]])
		if BotBrain.LEVELS[i] == cur:
			o.select(i)
	o.item_selected.connect(func(i: int):
		Game.prefs.bot_difficulty = BotBrain.LEVELS[i]
		Game.save_settings()
		Game.request_change("difficulty", BotBrain.LEVELS[i], pid))
	row.add_child(o)


## A bot's position (host can change it).
func _bot_picker(row: Control, pid: int, p: Dictionary) -> void:
	var values: Array = BotBrain.POSITIONS
	var labels: Dictionary = BotBrain.POSITION_LABELS
	var cur: String = BotBrain.position_name(p.get("position", ""))
	if Game.settings.map == Treeline.MAP_ID:
		values = ["auto", "top", "jungle", "adc"]
		labels = labels.duplicate()
		labels.top = "Top lane"
		labels.adc = "Bottom lane"
		if cur in ["mid", "support"]:
			cur = "adc"
	if not Game.is_host():
		UiKit.label(row, labels[cur])
		return
	var o := OptionButton.new()
	o.tooltip_text = "Choose where this bot plays"
	for i in values.size():
		o.add_item(labels[values[i]])
		if values[i] == cur:
			o.select(i)
	o.item_selected.connect(func(i: int): Game.request_change("position", values[i], pid))
	row.add_child(o)


## Fills the two summoner spell pickers for you (or the bot the host is editing).
func _refresh_summoners(p, can_edit: bool) -> void:
	var cur := _lobby_summoners(p)
	for i in 2:
		var o: OptionButton = sum_pick[i]
		o.clear()
		for k in Game.summoner_ids.size():
			var sp: Dictionary = Game.summoners[Game.summoner_ids[k]]
			o.add_item(sp.name)
			o.set_item_disabled(k, Game.Mayhem.is_aram(Game.settings.map) and Game.summoner_ids[k] in Game.Mayhem.DISALLOWED_SPELLS)
			if p is Dictionary:
				var cid := str(p.get("draft_character", p.get("character", "")))
				if Game.characters.get(cid, {}).get("rules", {}).get("summoner_replacements", {}).has(Game.summoner_ids[k]):
					o.set_item_disabled(k, true)
			o.set_item_tooltip(k, sp.description)
			if i < cur.size() and cur[i] == Game.summoner_ids[k]:
				o.select(k)
		o.disabled = not can_edit or Game.summoner_ids.is_empty()
		o.tooltip_text = "Summoner spell %d (%s in a match)" % [i + 1, Controls.label("summoner_%d" % (i + 1))]


func _pick_summoner(idx: int, slot_i: int) -> void:
	var me := multiplayer.get_unique_id()
	var target := editing if editing != 0 and Game.players.has(editing) else me
	var cur := _lobby_summoners(Game.players.get(target))
	while cur.size() < 2:
		cur.append("")
	var id: String = Game.summoner_ids[idx]
	if cur[1 - slot_i] == id:
		cur[1 - slot_i] = cur[slot_i]  # picking the other slot's spell swaps them
	cur[slot_i] = id
	if target == me:
		Game.prefs.summoners = cur
		Game.save_settings()
	Game.request_change("summoners", cur, target if target != me else 0)


func _lobby_summoners(p) -> Array:
	var cur: Array = p.get("summoners", []) if p is Dictionary else []
	if Game.Mayhem.is_aram(Game.settings.map):
		cur = Game.aram_summoners(cur)
	return cur


func _set_editing(pid: int) -> void:
	editing = pid
	_refresh()


func _show_details(id: String) -> void:
	_preview_id = id
	if Game.characters.has(id):
		var definition: Dictionary = Game.characters[id]
		preview_portrait.texture = UiKit.placeholder(definition)
		for child in preview_abilities.get_children():
			preview_abilities.remove_child(child)
			child.queue_free()
		for slot in ["p", "q", "w", "e", "r"]:
			var ability: Dictionary = definition.passive if slot == "p" else definition.abilities.get(slot, {})
			if ability.is_empty(): continue
			var icon := TextureRect.new()
			icon.texture = ability.get("icon") if ability.get("icon") != null else UiKit.ability_icon(ability, definition.color, slot)
			icon.custom_minimum_size = Vector2(42, 42)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.tooltip_text = slot.to_upper() + " - " + str(ability.name) + "\n" + _ability_text(ability)
			preview_abilities.add_child(icon)
	_expanded = Input.is_key_pressed(KEY_SHIFT)
	_render_details()
	details.get_v_scroll_bar().value = 0


func _process(_delta: float) -> void:
	var expanded := Input.is_key_pressed(KEY_SHIFT)
	if _expanded != expanded:
		_expanded = expanded
		_render_details()


func _render_details() -> void:
	var def = Game.characters.get(_preview_id)
	if def == null:
		details.text = ""
		return
	var s: Dictionary = def.stats
	var t := "[font_size=30][b]%s[/b][/font_size]\n" % def.name
	if def.title != "":
		t += "[i]%s[/i]\n" % def.title
	if def.description != "":
		t += "%s\n" % def.description
	var mana := "Mana %d  |  " % s.get("max_mana", 0.0) if s.get("max_mana", 0.0) > 0.0 else "No mana  |  "
	t += "\n[color=#9aa3b5]HP %d  |  %sAD %d  |  AS %.2f  |  Range %d  |  MS %d  |  Armor %d  |  MR %d[/color]\n" % [
		s.max_hp, mana, s.attack_damage, s.attack_speed, s.attack_range, s.move_speed, s.armor, s.get("magic_resist", 0.0)]
	t += "[color=#9aa3b5]%s basic attack[/color]\n\n" % ("Ranged" if def.attack.ranged else "Melee")
	t += "[color=#9aa3b5]%s[/color]\n\n" % ("Release Shift for summaries" if _expanded else "Hold Shift for ability details")
	t += "[b][color=#ffd36b]Passive - %s[/color][/b]\n%s\n\n" % [def.passive.name, _ability_text(def.passive)]
	for slot in ["q", "w", "e", "r"]:
		var ab = def.abilities.get(slot)
		if ab == null:
			continue
		t += _ability_entry("%s - %s" % [slot.to_upper(), ab.name], "#7fc8ff", ab)
		if ab.get("recast") is Dictionary:
			t += _ability_entry("Recast - %s" % ab.recast.name, "#f080ff", ab.recast)
	details.text = t


func _ability_text(ab: Dictionary) -> String:
	var text: String = ab.description if _expanded else ab.short_description
	# {expression} placeholders show their rank-1 value with no items here (Effects.fill_text).
	return Effects.fill_text(text if not text.is_empty() else ab.short_description, {"rank": 1}).replace("[", "[lb]")


func _ability_entry(title: String, color: String, ab: Dictionary) -> String:
	var t := "[b][color=%s]%s[/color][/b]\n" % [color, title]
	if _expanded:
		var meta := "Base cooldown: %s s" % _per_rank(ab.cooldown)
		if ab.cost != 0.0:
			meta += "  |  Cost: %s %s" % [_per_rank(ab.cost), ab.cost_type]
		if ab.targeting != "self":
			meta += "  |  Range: %s" % _per_rank(ab.range)
		if ab.cast_time != 0.0:
			meta += "  |  Cast time: %s s" % _per_rank(ab.cast_time)
		t += "[color=#9aa3b5]%s[/color]\n" % meta.replace("[", "[lb]")
	return t + _ability_text(ab) + "\n\n"


static func _per_rank(v) -> String:
	if v is Array:
		var parts := PackedStringArray()
		for x in v:
			parts.append(_per_rank(x))
		return "/".join(parts)
	return String.num(float(v), 2).trim_suffix(".0") if (v is float or v is int) else str(v)
