class_name SettingsMenu
extends Control
## Player settings: gameplay, accessibility, camera and key bindings. Changes apply and
## are saved right away. Opened from the main menu, the lobby and the in-game menu (Esc).

signal closed

var _capture := ""          # action waiting for its new key
var _key_buttons := {}      # action -> Button
var _key_labels := {}       # action -> Label
var _keys_grid: GridContainer
var _note: Label
var _speed_label: Label
var _mode_hint: Label
var _controls := {}         # pref -> Control (refreshed after presets)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("07131cfa")
	sb.border_color = UiKit.GOLD.darkened(0.2)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := UiKit.label(v, "Settings")
	title.add_theme_font_size_override("font_size", 30)

	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(800, mini(560, int(get_viewport_rect().size.y) - 190))
	v.add_child(tabs)
	var body := _tab(tabs, "Display")

	_section(body, "Display")
	_option(body, "Window mode", "window_mode", [
		["windowed", "Windowed"], ["borderless", "Borderless fullscreen"],
		["exclusive", "Exclusive fullscreen"]], func(mode): Game.set_window_mode(mode))
	Game.display_settings_changed.connect(_refresh_window_mode)
	var display_hint := UiKit.label(body, "F11 or Alt+Enter toggles windowed / the last fullscreen mode.")
	display_hint.modulate = Color(1, 1, 1, 0.6)
	_check(body, "VSync", "vsync", func(_on): Game.apply_display_settings())
	_option(body, "FPS limit", "fps_limit", [
		[0, "Unlimited"], [30, "30 FPS"], [60, "60 FPS"], [120, "120 FPS"],
		[144, "144 FPS"], [240, "240 FPS"]], func(_limit): Game.apply_display_settings())
	_check(body, "Compact character textures - a quarter of the video memory and quicker to load, a touch softer (from the next match)",
		"compact_textures")

	body = _tab(tabs, "Accessibility")
	_section(body, "Accessibility")
	_check(body, "Colorblind mode", "colorblind_mode")
	var palette_hint := UiKit.label(body, "When on: gold = you, blue = allies, orange + diamond = enemies, gray = neutral.")
	palette_hint.modulate = Color(1, 1, 1, 0.6)

	body = _tab(tabs, "Gameplay")
	_section(body, "Gameplay")
	_option(body, "Controls", "move_mode", [
		["click", "Classic MOBA: right-click to move"],
		["wasd", "WASD: walk with the keys, left-click an enemy to attack"],
		["action", "Action (Genshin-style): WASD with auto-targeting"]], _on_move_mode)
	_mode_hint = UiKit.label(body, "")
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_hint.modulate = Color(1, 1, 1, 0.6)
	_option(body, "Ability casting", "cast_mode", [["quick", "Quick cast on press"], ["indicator", "Quick cast with indicator on release"], ["normal", "Normal cast: aim, then left-click"]])
	_option(body, "Attack-move attacks", "amove_target", [["cursor", "the enemy closest to the cursor"], ["champion", "the enemy closest to you"]])
	_check(body, "The attack-move key waits for a left click (otherwise it attacks at the cursor right away)", "amove_click")
	_option(body, "Target champions only", "target_champs_mode", [
		["hold", "While holding its key (%s)" % Controls.label("target_champions")],
		["toggle", "Its key (%s) turns it on and off" % Controls.label("target_champions")],
		["always", "Always on"]])
	var champs_hint := UiKit.label(body, "Right-clicks, direct attacks and targeted spells then ignore minions, monsters, pets and structures. Attack-move is not filtered. Change the key under Keys.")
	champs_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	champs_hint.modulate = Color(1, 1, 1, 0.6)
	_check(body, "Autobuy - buy your build in your base or while dead (edit the build in the shop)", "autobuy", _on_autobuy)

	body = _tab(tabs, "Camera")
	_section(body, "Camera")
	_check(body, "Camera follows your champion when a match starts (%s toggles it)" % Controls.label("camera_lock"), "camera_locked")
	_check(body, "Edge panning - an unlocked camera moves when the mouse touches the screen edge", "edge_pan")
	var row := UiKit.row(body)
	UiKit.label(row, "Camera speed", 190)
	var slider := HSlider.new()
	slider.min_value = 0.25
	slider.max_value = 3.0
	slider.step = 0.05
	slider.value = float(Game.prefs.camera_speed)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(300, 0)
	row.add_child(slider)
	_speed_label = UiKit.label(row, "", 70)
	slider.value_changed.connect(func(x):
		Game.prefs.camera_speed = x
		_speed_label.text = "%.2fx" % x
		Game.save_settings())
	_speed_label.text = "%.2fx" % slider.value

	body = _tab(tabs, "Audio")
	_section(body, "Audio")
	_check(body, "Mute all audio", "audio_muted", func(_on): Game.apply_audio_settings())
	for entry in [["Master", "master_volume"], ["Sound effects / champions", "sfx_volume"],
			["Team pings", "ping_volume"], ["Announcements", "announcement_volume"]]:
		_audio_slider(body, entry[0], entry[1])

	body = _tab(tabs, "Keys")
	_section(body, "Keys")
	var hint := UiKit.label(body, "Click a key, then press the new key or mouse button (Esc cancels, Backspace clears it). Ctrl + an ability key levels it up.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(1, 1, 1, 0.6)
	_keys_grid = GridContainer.new()
	_keys_grid.columns = 4
	_keys_grid.add_theme_constant_override("h_separation", 10)
	_keys_grid.add_theme_constant_override("v_separation", 4)
	body.add_child(_keys_grid)
	for a in Controls.ACTIONS:
		var l := UiKit.label(_keys_grid, a[1], 210)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 0)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_start_capture.bind(a[0]))
		_keys_grid.add_child(b)
		_key_buttons[a[0]] = b
		_key_labels[a[0]] = l
	var krow := UiKit.row(body)
	UiKit.button(krow, "Reset keys to defaults", _reset_keys).focus_mode = Control.FOCUS_NONE

	_note = UiKit.label(v, "")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(800, 0)
	_note.add_theme_color_override("font_color", Color(1, 0.85, 0.45))
	var close := UiKit.button(v, "Close", _close)
	close.focus_mode = Control.FOCUS_NONE
	_refresh_keys()


func _tab(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	return body


func _audio_slider(parent: Node, title: String, pref: String) -> void:
	var row := UiKit.row(parent)
	UiKit.label(row, title, 210)
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = float(Game.prefs[pref])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var value := UiKit.label(row, "%d%%" % roundi(slider.value * 100.0), 60)
	slider.value_changed.connect(func(x: float):
		Game.prefs[pref] = x
		value.text = "%d%%" % roundi(x * 100.0)
		Game.apply_audio_settings()
		Game.save_settings())


func _section(parent: Node, text: String) -> void:
	var l := UiKit.label(parent, text)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1, 0.82, 0.45))


func _check(parent: Node, text: String, pref: String, cb := Callable()) -> void:
	var c := CheckButton.new()
	c.text = text
	c.alignment = HORIZONTAL_ALIGNMENT_LEFT
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = bool(Game.prefs[pref])
	c.toggled.connect(func(on):
		Game.prefs[pref] = on
		Game.save_settings()
		if cb.is_valid():
			cb.call(on))
	parent.add_child(c)
	_controls[pref] = c


## options: [[value, label], ...]
func _option(parent: Node, text: String, pref: String, options: Array, cb := Callable()) -> void:
	var row := UiKit.row(parent)
	UiKit.label(row, text, 190)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in options.size():
		o.add_item(options[i][1])
		if Game.prefs[pref] == options[i][0]:
			o.select(i)
	o.item_selected.connect(func(i):
		Game.prefs[pref] = options[i][0]
		if cb.is_valid():
			cb.call(options[i][0])
		Game.save_settings())
	row.add_child(o)
	_controls[pref] = o


func _refresh_window_mode() -> void:
	var option: OptionButton = _controls.get("window_mode")
	if option != null:
		option.select(Game.WINDOW_MODES.find(str(Game.prefs.window_mode)))


func _on_move_mode(mode: String) -> void:
	var d := Controls.defaults(mode)
	for k in d:
		Controls.bind(k, d[k])
	Game.save_settings()
	_refresh_keys()
	var move := "%s%s%s%s" % [Controls.label("move_up"), Controls.label("move_left"), Controls.label("move_down"), Controls.label("move_right")]
	if mode == "action":
		_note.text = "Action layout: move with %s, left mouse attacks, skills on %s %s %s, ultimate on %s, summoner spells on %s / %s, hold right mouse to aim yourself. Change any key below." % [
			move, Controls.label("ability_q"), Controls.label("ability_w"), Controls.label("ability_e"), Controls.label("ability_r"),
			Controls.label("summoner_1"), Controls.label("summoner_2")]
	elif mode == "wasd":
		_note.text = "WASD layout: move with %s, left-click an enemy to attack, abilities on %s %s %s %s, summoner spells on %s / %s. Change any key below." % [
			move, Controls.label("ability_q"), Controls.label("ability_w"), Controls.label("ability_e"), Controls.label("ability_r"),
			Controls.label("summoner_1"), Controls.label("summoner_2")]
	else:
		_note.text = "Classic layout: right-click to move, abilities on Q W E R, summoner spells on D / F."


## Explains the chosen control scheme and greys out options it doesn't use.
func _refresh_mode() -> void:
	var action: bool = Game.prefs.move_mode == "action"
	_mode_hint.text = "Left mouse attacks the enemy under the white marker - hold it to keep fighting, also while walking. " \
		+ "Skills go to that enemy (leading it), heals and shields to the most wounded ally, dashes and Flash where you walk. " \
		+ "Hold right mouse to aim at the cursor yourself (then Ability casting below applies). The camera follows you." if action else ""
	_mode_hint.visible = action
	var unused := {"amove_target": "Not used by the Action controls (left mouse picks targets for you).",
		"amove_click": "Not used by the Action controls (left mouse picks targets for you).",
		"camera_locked": "The Action controls always start with the camera on your champion."}
	for pref in unused:
		var ctl = _controls.get(pref)
		if ctl is BaseButton:
			ctl.disabled = action
			ctl.tooltip_text = unused[pref] if action else ""


func _on_autobuy(on: bool) -> void:
	if Game.world != null and is_instance_valid(Game.world):
		Game.world.send_build()
	_note.text = "Autobuy on: your build (or the recommended one) is bought whenever you can shop." if on else "Autobuy off."


func _reset_keys() -> void:
	var d := Controls.defaults(str(Game.prefs.move_mode))
	for k in d:
		Controls.bind(k, d[k])
	Game.save_settings()
	_capture = ""
	_refresh_keys()
	_note.text = "Keys reset to the %s layout." % Controls.MODE_NAMES.get(str(Game.prefs.move_mode), "classic")


func _start_capture(action: String) -> void:
	_capture = action
	_refresh_keys()
	_note.text = "Press the new key for \"%s\" (Esc cancels, Backspace clears it)." % _action_name(action)


func _action_name(action: String) -> String:
	for a in Controls.ACTIONS:
		if a[0] == action:
			return a[1]
	return action


func _refresh_keys() -> void:
	var wasd := Controls.walks_with_keys(str(Game.prefs.move_mode))
	_refresh_mode()
	var champs: OptionButton = _controls.get("target_champs_mode")
	if champs != null:
		champs.set_item_text(0, "While holding its key (%s)" % Controls.label("target_champions"))
		champs.set_item_text(1, "Its key (%s) turns it on and off" % Controls.label("target_champions"))
	for a in Controls.ACTIONS:
		var id: String = a[0]
		var b: Button = _key_buttons[id]
		b.text = "press a key..." if _capture == id else Controls.label(id)
		var off: bool = id in Controls.MOVE_ACTIONS and not wasd
		_key_labels[id].modulate = Color(1, 1, 1, 0.45 if off else 1.0)
		b.modulate = Color(1, 1, 1, 0.45 if off else 1.0)
		b.tooltip_text = "Only used in WASD and Action mode." if off else ""


## Binds `code` to the action being captured. Another action using the same key loses it (in classic
## mode the WASD movement keys may share keys with abilities - they are not used there).
func _assign(code: String) -> void:
	var action := _capture
	_capture = ""
	var cleared := PackedStringArray()
	if code != "":
		var wasd := Controls.walks_with_keys(str(Game.prefs.move_mode))
		for a in Controls.ACTIONS:
			var other: String = a[0]
			if other == action or not Controls.codes_of(other).has(code):
				continue
			if not wasd and ((other in Controls.MOVE_ACTIONS) != (action in Controls.MOVE_ACTIONS)):
				continue
			Controls.unbind_code(other, code)
			cleared.append(a[1])
	Controls.bind(action, code)
	Game.save_settings()
	_refresh_keys()
	_note.text = "%s: %s" % [_action_name(action), Controls.label(action)]
	if not cleared.is_empty():
		_note.text += "   (removed from: %s)" % ", ".join(cleared)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _capture != "":
		if event is InputEventKey and event.pressed and not event.echo:
			var k := event as InputEventKey
			if k.keycode == KEY_ESCAPE:
				_capture = ""
				_refresh_keys()
				_note.text = ""
			elif k.keycode == KEY_BACKSPACE:
				_assign("")
			else:
				var code := Controls.code_from_event(k)
				if code != "":
					_assign(code)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed:
			var code := Controls.code_from_event(event)
			if code != "":
				_assign(code)
				get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Game.save_settings()
	closed.emit()
	queue_free()
