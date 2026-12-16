extends Control
## Main menu: player name, practice, host or join.

var main: Node
var name_edit: LineEdit
var ip_edit: LineEdit
var port_spin: SpinBox
var status: Label
var info: RichTextLabel
var _compacting_shown := 100


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var bg := UiKit.Backdrop.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color("07131cf2"), UiKit.GOLD.darkened(0.15)))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(580, 0)
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	var title := Label.new()
	title.text = "CusOba"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", UiKit.GOLD.lightened(0.2))
	title.add_theme_color_override("font_shadow_color", Color("03090f"))
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := Label.new()
	sub.text = "C U S T O M   M O B A   S A N D B O X"
	sub.add_theme_font_size_override("font_size", 13)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.6)
	v.add_child(sub)

	var row := UiKit.row(v)
	UiKit.label(row, "Your name", 140)
	name_edit = LineEdit.new()
	name_edit.text = Game.player_name
	name_edit.max_length = 20
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_edit)

	var play_button := UiKit.button(v, "PRACTICE  /  PLAY WITH BOTS", _practice)
	play_button.custom_minimum_size.y = 48
	play_button.add_theme_font_size_override("font_size", 20)
	play_button.add_theme_stylebox_override("normal", UiKit.panel_style(Color("153944"), UiKit.GOLD))
	row = UiKit.row(v)
	UiKit.button(row, "Host game", _host).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.label(row, "Port", 50)
	port_spin = SpinBox.new()
	port_spin.min_value = 1024
	port_spin.max_value = 65535
	port_spin.value = Game.port
	row.add_child(port_spin)
	row = UiKit.row(v)
	UiKit.button(row, "Join game", _join).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.label(row, "Host IP", 70)
	ip_edit = LineEdit.new()
	ip_edit.text = Game.last_ip
	ip_edit.custom_minimum_size = Vector2(200, 0)
	row.add_child(ip_edit)
	row = UiKit.row(v)
	UiKit.button(row, "Open characters folder", func(): OS.shell_open(Content.characters_dir())).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.button(row, "Reload content", _reload).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.button(v, "Settings (controls: classic / WASD / Action, keys, camera, autobuy)", func(): add_child(SettingsMenu.new()))
	UiKit.button(v, "Quit", func(): get_tree().quit())

	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	v.add_child(status)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.custom_minimum_size = Vector2(560, 0)
	v.add_child(info)
	Game.net_status.connect(set_status)
	Game.content_changed.connect(_show_info)
	_show_info()


func set_status(text: String) -> void:
	status.text = text


## Keeps the line about the compact character textures (see _show_info) up to date while they are being made.
func _process(_delta: float) -> void:
	var percent := int(Content.compacting_progress() * 100.0)
	if percent != _compacting_shown:
		_compacting_shown = percent
		_show_info()


func _show_info() -> void:
	var t := "[center][color=#8a93a6]%d characters, %d maps loaded[/color][/center]" % [Game.characters.size(), Game.maps.size()]
	if Content.compacting_progress() < 1.0:
		t += "\n[center][color=#8a93a6]Making compact character textures: %d%% (once; matches load faster when it is done)[/color][/center]" \
			% int(Content.compacting_progress() * 100.0)
	if not Game.content_errors.is_empty():
		t += "\n[color=#ff7a6a]Content problems:[/color]\n[color=#ffb0a0]" + "\n".join(Game.content_errors) + "[/color]"
	info.text = t


func _save_name() -> void:
	Game.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Player"
	Game.save_settings()


func _practice() -> void:
	_save_name()
	Game.start_practice()
	main.show_lobby()


func _host() -> void:
	_save_name()
	var err := Game.host(int(port_spin.value))
	if err != "":
		set_status(err)
	else:
		main.show_lobby()


func _join() -> void:
	_save_name()
	var err := Game.join(ip_edit.text.strip_edges(), int(port_spin.value))
	if err != "":
		set_status(err)


func _reload() -> void:
	Game.reload_content()
	set_status("Reloaded.")
