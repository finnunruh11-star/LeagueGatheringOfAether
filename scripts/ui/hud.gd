class_name Hud
extends CanvasLayer
## In-match UI: ability bar, health/xp, score, kill feed, minimap, menus.

class DrawControl extends Control:
	var draw_func: Callable
	var tip_func: Callable  # optional: builds a custom tooltip Control
	var drag_func: Callable  # optional drag & drop: (at) -> data or null, (at, data) -> bool, (at, data)
	var can_drop_func: Callable
	var drop_func: Callable

	func _draw() -> void:
		if not draw_func.is_valid():
			return
		if not Perf.on:
			draw_func.call(self)
			return
		var t0 := Time.get_ticks_usec()
		draw_func.call(self)
		Perf.draw(&"hud draw", t0)

	func _make_custom_tooltip(for_text: String) -> Object:
		return tip_func.call() if tip_func.is_valid() and for_text != "" else null

	func _get_drag_data(at: Vector2) -> Variant:
		return drag_func.call(at) if drag_func.is_valid() else null

	func _can_drop_data(at: Vector2, data: Variant) -> bool:
		return can_drop_func.is_valid() and bool(can_drop_func.call(at, data))

	func _drop_data(at: Vector2, data: Variant) -> void:
		if drop_func.is_valid():
			drop_func.call(at, data)


class Scoreboard extends DrawControl:
	var item_cells: Array[Dictionary] = []
	var rune_cells: Array[Dictionary] = []
	var scroll_offset := 0.0
	var content_height := 0.0

	func _get_tooltip(at: Vector2) -> String:
		at.y += scroll_offset
		for cell in rune_cells:
			if cell.rect.has_point(at):
				return cell.tooltip
		for cell in item_cells:
			if cell.rect.has_point(at):
				return cell.id
		return ""

	func _make_custom_tooltip(for_text: String) -> Object:
		if rune_cells.any(func(cell): return cell.tooltip == for_text):
			var label := Label.new()
			label.text = for_text
			label.custom_minimum_size.x = 360
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			return label
		var item = Game.items.get(for_text)
		return ItemUI.tooltip(item) if item != null else null


class StatusStrip extends Control:
	var unit: Unit
	var cells: Array = []
	var rows: Array = []

	func update_unit(ch: Unit) -> void:
		unit = ch
		rows = ch.status_rows() if is_instance_valid(ch) else []
		visible = not rows.is_empty()
		var columns := maxi(1, int(size.x / 34.0))
		size.y = maxf(34.0, ceilf(float(rows.size()) / columns) * 34.0)
		queue_redraw()

	func _draw() -> void:
		cells.clear()
		if not is_instance_valid(unit):
			return
		var columns := maxi(1, int(size.x / 34.0))
		for i in rows.size():
			var rect := Rect2(Vector2((i % columns) * 34, int(i / columns) * 34), Vector2(30, 30))
			StatusIcons.draw_entry(self, rect, rows[i], unit.world.time)
			cells.append([rect, rows[i]])

	func _get_tooltip(at: Vector2) -> String:
		for cell in cells:
			if cell[0].has_point(at):
				return StatusIcons.tooltip(cell[1], unit.world.time)
		return ""

	func _has_point(at: Vector2) -> bool:
		return cells.any(func(cell): return cell[0].has_point(at))


const SLOT_KEYS := ["p", "q", "w", "e", "r"]
const BAR_W := 1016.0
const SLOT_X := 262.0
const SUM_X := 614.0    # the two summoner spell slots, right of R
const ITEM_X := 722.0
const TRINKET_X := 874.0  # the ward trinket, right of the six item slots
const GOLD_X := 924.0     # gold and the shop button
const FEED_TIME := 10000  # ms a kill feed line stays
const FEED_ROW := 38.0
const ALLY_RING := Color(0.3, 0.6, 1.0)
const ENEMY_RING := Color(0.95, 0.28, 0.22)

var world: World
var font: Font
var top_label: Label
var stats_panel: DrawControl    # top right: KDA, CS, game time, FPS / ping
var kill_feed: DrawControl      # right side: kills with portraits, plus announcements
var center_label: Label
var bar: DrawControl
var slot_boxes := {}
var item_boxes: Array = []
var trinket_box: DrawControl
var _item_press := -1           # item slot clicked (used on release unless it was dragged)
var sum_boxes: Array = []
var help_label: Label
var ui_root: Control
var settings_menu: SettingsMenu = null
var plus_buttons := {}
var offer_buttons := {}       # slot -> Button for Champion.slot_offers (character kits, e.g. G.'s "UP")
var choice_row: HBoxContainer = null   # Champion.choice_buttons (a character kit's choice, e.g. Sniff's Red / Black)
var _choice_key := ""
var shop: Shop
var notice_label: Label
var _notice_t := 9.0
var minimap: DrawControl
var minimap_units: DrawControl
var ping_overlay: DrawControl
var minimap_dragging := false
var scores: Scoreboard
var rune_actions: Button
var inspected_unit: Unit
var inspect_label: Label
var inspect_panel: PanelContainer
var inspect_portrait: TextureRect
var inspect_hp: ProgressBar
var inspect_mana: ProgressBar
var inspect_hp_text: Label
var inspect_mana_text: Label
var _purchase_at := -1.0
var _purchase_text := ""
var inspect_statuses: StatusStrip
var own_statuses: StatusStrip
var status_tooltip: PanelContainer
var status_tooltip_label: Label
var _score_boxes: Array = []   # scoreboard checkboxes from character kits: [Rect2, cmd, args]
var end_panel: PanelContainer
var end_label: Label
var menu_panel: PanelContainer
var feed: Array = []            # kill feed entries: {kind: "kill" | "text", t (ms), ...}
var champs_label: Label
var champs_button: Button
var _path := PackedVector2Array()  # minimap path line of the local champion
var _path_goal := Vector2.INF
var _path_t := 0.0
var _tooltips_for := ""
var _tooltip_key := ""
var _ability_tip: PanelContainer
var _ability_tip_text: Label
var _hovered_slot := ""
var _hover_time := 0.0
var _items_key := ""
var _last_hp := -1.0
var vignette: TextureRect
var hurt_rect: TextureRect
var slowmo_rect: TextureRect     # bullet-time vignette (World.slowmo), deep blue-violet at the screen edges
var _hurt := 0.0
var desat: ColorRect
var _desat := 0.0
var banner: Label
var _banner_t := 9.0
var _prev_cd := {}
var _ready_flash := {}
var _recast_total := {}   # slot -> longest recast time seen in the current window (for the timer bar)
var variant_tray: DrawControl = null   # the variants of a "select" ability (Link's gadgets) above its slot
var _tray_slot := ""
var flash_rect: ColorRect = null       # full-screen flash for the local player (a "screen_flash" fx)
var _flash_t := 0.0
var _flash_len := 0.15
const RECAST_COLOR := Color(0.95, 0.5, 1.0)
const EMPOWER_COLOR := Color(1.0, 0.72, 0.2)
const TRAY_CELL := 34.0

const DESAT_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(c, vec3(g) * 0.7, amount), 1.0);
}
"""


func _ready() -> void:
	layer = 10
	font = ThemeDB.fallback_font
	var desat_layer := CanvasLayer.new()
	desat_layer.layer = 5
	add_child(desat_layer)
	desat = ColorRect.new()
	desat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DESAT_SHADER
	mat.shader = sh
	desat.material = mat
	desat.visible = false
	desat_layer.add_child(desat)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	ui_root = root
	root.theme = UiKit.theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	vignette = _vignette(root, Color(0, 0, 0, 0.55), 0.6)
	slowmo_rect = _vignette(root, Color(0.1, 0.12, 0.32, 0.8), 0.35)
	slowmo_rect.modulate.a = 0.0
	slowmo_rect.visible = false
	hurt_rect = _vignette(root, Color(0.85, 0.05, 0.02, 0.85), 0.45)
	hurt_rect.modulate.a = 0.0
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1, 1, 1, 0)
	flash_rect.visible = false
	root.add_child(flash_rect)

	banner = _label(root, 46, HORIZONTAL_ALIGNMENT_CENTER)
	_place(banner, 0.5, 0.2, -500, 0, 1000, 70)
	banner.pivot_offset = Vector2(500, 35)
	banner.modulate.a = 0.0

	var team_panel := PanelContainer.new()
	team_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	team_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color("07131ced"), UiKit.GOLD.darkened(0.35)))
	_place(team_panel, 0.5, 0.0, -244, 0, 488, 42)
	root.add_child(team_panel)
	top_label = _label(team_panel, 20, HORIZONTAL_ALIGNMENT_CENTER)
	stats_panel = DrawControl.new()
	stats_panel.draw_func = _draw_stats_panel
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(stats_panel, 1.0, 0.0, -352, 8, 344, 56)
	root.add_child(stats_panel)
	kill_feed = DrawControl.new()
	kill_feed.draw_func = _draw_kill_feed
	kill_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(kill_feed, 1.0, 0.0, -472, 72, 464, FEED_ROW * 7)
	root.add_child(kill_feed)
	champs_label = _label(root, 15, HORIZONTAL_ALIGNMENT_CENTER)
	champs_label.text = "TARGETING CHAMPIONS ONLY"
	champs_label.add_theme_color_override("font_color", Color(1, 0.55, 0.45))
	_place(champs_label, 0.5, 1.0, -200, -262, 400, 24)
	champs_label.visible = false
	champs_button = Button.new()
	champs_button.focus_mode = Control.FOCUS_NONE
	champs_button.toggle_mode = true
	champs_button.add_theme_font_size_override("font_size", 13)
	champs_button.tooltip_text = "Only enemy champions can be clicked or targeted.\nTap its key (%s) to toggle, or hold it. Settings has more options." % Controls.label("target_champions")
	champs_button.pressed.connect(func():
		if str(Game.prefs.target_champs_mode) == "always":
			notice("Always on (change it in Settings)")
		else:
			world.toggle_champions_only())
	_place(champs_button, 1.0, 1.0, -226, -280, 216, 26)
	root.add_child(champs_button)
	center_label = _label(root, 36, HORIZONTAL_ALIGNMENT_CENTER)
	_place(center_label, 0.5, 0.3, -400, 0, 800, 110)
	help_label = _label(root, 13, HORIZONTAL_ALIGNMENT_LEFT)
	help_label.text = Controls.help_text(Game.prefs.move_mode)
	help_label.modulate = Color(1, 1, 1, 0.55)
	help_label.clip_text = true
	help_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_place(help_label, 0.0, 1.0, 12, -26, 1400, 20)

	bar = DrawControl.new()
	bar.draw_func = _draw_bar
	_place(bar, 0.5, 1.0, -BAR_W * 0.5, -168, BAR_W, 136)
	root.add_child(bar)
	for i in SLOT_KEYS.size():
		var s := DrawControl.new()
		var key: String = SLOT_KEYS[i]
		s.draw_func = func(c): _draw_slot(c, key)
		s.position = Vector2(SLOT_X + i * 70, 12)
		s.size = Vector2(64, 64)
		s.clip_contents = true
		bar.add_child(s)
		slot_boxes[key] = s
		if key != "p":
			var b := Button.new()
			b.text = "+"
			b.add_theme_font_size_override("font_size", 18)
			b.position = Vector2(SLOT_X + i * 70 + 16, -30)
			b.size = Vector2(32, 26)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = "Level up (Ctrl+%s)" % Controls.label("ability_" + key)
			b.pressed.connect(func():
				var ch := world.local_champion
				if is_instance_valid(ch) and not ch.can_rank_up(key) and ch.can_empower(key):
					world.send_command("empower", [key])
				else:
					world.send_command("rank_up", [key]))
			b.visible = false
			bar.add_child(b)
			plus_buttons[key] = b
			# A character kit's offer for this slot (Champion.slot_offers, e.g. G.'s "UP" to empower).
			var ob := Button.new()
			ob.text = "UP"
			ob.add_theme_font_size_override("font_size", 14)
			ob.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
			ob.position = Vector2(SLOT_X + i * 70 + 8, -58)
			ob.size = Vector2(48, 26)
			ob.focus_mode = Control.FOCUS_NONE
			ob.tooltip_text = "Alt+%s" % Controls.label("ability_" + key)
			ob.pressed.connect(func(): world.send_command("slot_offer", [key]))
			ob.visible = false
			bar.add_child(ob)
			offer_buttons[key] = ob
	choice_row = HBoxContainer.new()
	choice_row.position = Vector2(SLOT_X, -96)
	choice_row.add_theme_constant_override("separation", 8)
	choice_row.visible = false
	bar.add_child(choice_row)
	variant_tray = DrawControl.new()
	variant_tray.draw_func = _draw_variant_tray
	variant_tray.visible = false
	variant_tray.gui_input.connect(_variant_tray_input)
	bar.add_child(variant_tray)
	_ability_tip = PanelContainer.new()
	_ability_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_tip.z_index = 1
	_ability_tip.hide()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.12, 0.98)
	style.border_color = Color(0.33, 0.44, 0.60)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 10.0)
	_ability_tip.add_theme_stylebox_override("panel", style)
	root.add_child(_ability_tip)
	_ability_tip_text = Label.new()
	_ability_tip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ability_tip.add_child(_ability_tip_text)
	for i in 6:
		var s := DrawControl.new()
		var idx := i
		s.draw_func = func(c): _draw_item_slot(c, idx)
		s.position = Vector2(ITEM_X + (i % 3) * 50, 12 + (i / 3) * 50)
		s.size = Vector2(44, 44)
		s.gui_input.connect(func(ev): _item_click(ev, idx))
		s.tip_func = func():
			var ch := world.local_champion
			var it = ch.item_def(idx) if is_instance_valid(ch) else null
			return ItemUI.tooltip(it) if it != null else null
		# Drag an item onto another slot to swap them (works anywhere, not only in the shop).
		s.drag_func = func(_at): return _item_drag(idx)
		s.can_drop_func = func(_at, data): return data is Dictionary and data.has("hud_item") and int(data.hud_item) != idx
		s.drop_func = func(_at, data): world.send_command("swap_items", [int(data.hud_item), idx])
		bar.add_child(s)
		item_boxes.append(s)
	trinket_box = DrawControl.new()
	trinket_box.draw_func = _draw_trinket
	trinket_box.position = Vector2(TRINKET_X, 37)
	trinket_box.size = Vector2(44, 44)
	trinket_box.gui_input.connect(func(ev): _slot_click(ev, "t"))
	trinket_box.tooltip_text = _trinket_tip()
	bar.add_child(trinket_box)
	for i in 2:
		var s := DrawControl.new()
		var idx := i
		s.draw_func = func(c): _draw_summoner(c, idx)
		s.position = Vector2(SUM_X + i * 50, 14)
		s.size = Vector2(48, 48)
		s.clip_contents = true
		s.gui_input.connect(func(ev): _slot_click(ev, "s%d" % idx))
		bar.add_child(s)
		sum_boxes.append(s)
	var shop_btn := Button.new()
	shop_btn.text = "Shop (P)"
	shop_btn.focus_mode = Control.FOCUS_NONE
	shop_btn.position = Vector2(GOLD_X, 70)
	shop_btn.size = Vector2(84, 36)
	shop_btn.pressed.connect(toggle_shop)
	bar.add_child(shop_btn)

	notice_label = _label(root, 20, HORIZONTAL_ALIGNMENT_CENTER)
	_place(notice_label, 0.5, 1.0, -400, -232, 800, 30)
	notice_label.add_theme_color_override("font_color", Color(1, 0.7, 0.55))

	shop = Shop.new()
	shop.world = world
	root.add_child(shop)
	shop.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

	minimap = DrawControl.new()
	minimap.draw_func = _draw_minimap
	minimap.resized.connect(minimap.queue_redraw)
	var mw := 300.0
	var mh := mw * world.map.size.y / world.map.size.x
	if mh > 270.0:
		mw *= 270.0 / mh
		mh = 270.0
	_place(minimap, 1.0, 1.0, -mw - 12, -mh - 36, mw, mh)
	minimap.gui_input.connect(_minimap_input)
	minimap.clip_contents = true
	root.add_child(minimap)
	if world.fog != null and world.fog.dark:
		var mf := TextureRect.new()
		mf.texture = world.fog.mask_texture()
		mf.material = world.fog.minimap_mat
		mf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mf.stretch_mode = TextureRect.STRETCH_SCALE
		mf.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		mf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# The fog texture covers whole texels, slightly more than the map.
		var cover: Vector2 = Vector2(world.fog.vp.size) * world.fog.texel / world.map.size
		mf.anchor_right = cover.x
		mf.anchor_bottom = cover.y
		minimap.add_child(mf)
	minimap_units = DrawControl.new()
	minimap_units.draw_func = _draw_minimap_units
	minimap_units.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_units.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	minimap.add_child(minimap_units)
	ping_overlay = DrawControl.new()
	ping_overlay.draw_func = _draw_pings
	ping_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ping_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ping_overlay)

	scores = Scoreboard.new()
	scores.draw_func = _draw_scores
	scores.visible = false
	scores.mouse_filter = Control.MOUSE_FILTER_STOP
	scores.clip_contents = true
	scores.z_index = 100
	scores.gui_input.connect(_on_scores_input)
	_place(scores, 0.5, 0.5, -380, -260, 760, 520)
	root.add_child(scores)
	rune_actions = UiKit.button(root, "Rune actions", _open_rune_actions)
	_place(rune_actions, 0.5, 0.5, 208, 216, 152, 32)
	rune_actions.hide()

	inspect_panel = PanelContainer.new()
	inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(inspect_panel, 0.0, 0.0, 20, 100, 350, 148)
	inspect_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color("07131cf2"), UiKit.GOLD.darkened(0.2)))
	root.add_child(inspect_panel)
	var inspect_row := HBoxContainer.new()
	inspect_row.add_theme_constant_override("separation", 10)
	inspect_panel.add_child(inspect_row)
	inspect_portrait = TextureRect.new()
	inspect_portrait.custom_minimum_size = Vector2(68, 68)
	inspect_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	inspect_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	inspect_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	inspect_row.add_child(inspect_portrait)
	var inspect_body := VBoxContainer.new()
	inspect_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_row.add_child(inspect_body)
	inspect_label = _label(inspect_body, 14, HORIZONTAL_ALIGNMENT_LEFT)
	inspect_hp = _inspect_bar(inspect_body, Color("59bf72"))
	inspect_hp_text = _label(inspect_hp, 12, HORIZONTAL_ALIGNMENT_CENTER)
	inspect_hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inspect_mana = _inspect_bar(inspect_body, Color("58a0ed"))
	inspect_mana_text = _label(inspect_mana, 12, HORIZONTAL_ALIGNMENT_CENTER)
	inspect_mana_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inspect_panel.hide()
	inspect_statuses = StatusStrip.new()
	inspect_statuses.mouse_filter = Control.MOUSE_FILTER_PASS
	_place(inspect_statuses, 0.0, 0.0, 20, 260, 350, 102)
	root.add_child(inspect_statuses)
	own_statuses = StatusStrip.new()
	own_statuses.mouse_filter = Control.MOUSE_FILTER_PASS
	_place(own_statuses, 0.5, 1.0, -300, -220, 600, 68)
	root.add_child(own_statuses)
	status_tooltip = PanelContainer.new()
	status_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_tooltip.add_theme_stylebox_override("panel", UiKit.panel_style(Color("0b1722"), Color("bfa469")))
	root.add_child(status_tooltip)
	status_tooltip_label = UiKit.label(status_tooltip, "")
	status_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_tooltip_label.custom_minimum_size.x = 340
	status_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_tooltip_label.add_theme_font_size_override("font_size", 14)
	status_tooltip.hide()

	end_panel = _panel(root)
	var ev := end_panel.get_child(0)
	end_label = _label(ev, 40, HORIZONTAL_ALIGNMENT_CENTER)
	if Game.is_host():
		_button(ev, "Back to lobby", Game.return_to_lobby)
	else:
		var wl := _label(ev, 18, HORIZONTAL_ALIGNMENT_CENTER)
		wl.text = "Waiting for the host to return to the lobby..."
	_button(ev, "Leave to main menu", _leave)

	menu_panel = _panel(root)
	var mv := menu_panel.get_child(0)
	var ml := _label(mv, 24, HORIZONTAL_ALIGNMENT_CENTER)
	ml.text = "Menu (the game keeps running)"
	_button(mv, "Resume", toggle_menu)
	_button(mv, "Settings", open_settings)
	if Game.is_host():
		_button(mv, "End match - back to lobby", Game.return_to_lobby)
	_button(mv, "Leave to main menu", _leave)

	if world.mayhem:
		_setup_augments(root)


var augment_button: Button
var augment_panel: PanelContainer
var augment_rows: VBoxContainer
var _augment_key := ""


func _setup_augments(root: Control) -> void:
	augment_button = UiKit.button(root, "Augments", func(): augment_panel.visible = not augment_panel.visible)
	augment_button.focus_mode = Control.FOCUS_NONE
	_place(augment_button, 1.0, 0.0, -184, 142, 164, 34)
	augment_panel = PanelContainer.new()
	augment_panel.theme = UiKit.theme()
	augment_panel.custom_minimum_size.x = 355
	root.add_child(augment_panel)
	_place(augment_panel, 1.0, 0.0, -375, 181, 355, 0)
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	augment_panel.add_child(margin)
	augment_rows = VBoxContainer.new()
	augment_rows.add_theme_constant_override("separation", 6)
	margin.add_child(augment_rows)
	augment_button.hide()
	augment_panel.hide()


func _update_augments(ch: Champion) -> void:
	if augment_button == null:
		return
	var available := ch != null and world.started and not world.ended and not ch.is_bot
	augment_button.visible = available and not shop_open() and not modal_open() and not scores.visible and not menu_panel.visible
	if not available:
		augment_panel.hide()
		return
	var key := str([ch.augment_offers, ch.augments, ch.augment_rerolled])
	if key != _augment_key:
		_augment_key = key
		_rebuild_augment_panel(ch)
	if not augment_button.visible:
		augment_panel.hide()


func _rebuild_augment_panel(ch: Champion) -> void:
	for child in augment_rows.get_children():
		augment_rows.remove_child(child)
		child.queue_free()
	var round_index := ch.augments.size()
	var choosing := not ch.augment_offers.is_empty()
	augment_button.text = "Choose augment!" if choosing else "Augments (%d/4)" % round_index
	if choosing:
		var title := UiKit.label(augment_rows, "%s augment (%d/4)" % [Game.Mayhem.TIERS[ch.augment_tier], round_index + 1])
		title.modulate = Game.Mayhem.TIER_COLORS[ch.augment_tier]
		for slot in ch.augment_offers.size():
			var id: String = ch.augment_offers[slot]
			var card: Dictionary = Game.Mayhem.AUGMENTS[id]
			var row := UiKit.row(augment_rows)
			var pick := UiKit.button(row, card.name, func(): world.send_command("augment_pick", [round_index, slot, id]))
			pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pick.focus_mode = Control.FOCUS_NONE
			var reroll := UiKit.button(row, "Reroll", func(): world.send_command("augment_reroll", [round_index, slot, id]))
			reroll.disabled = ch.augment_rerolled[slot]
			reroll.focus_mode = Control.FOCUS_NONE
			_augment_description(card.desc)
	else:
		UiKit.label(augment_rows, "Your augments")
		if round_index < Game.Mayhem.LEVELS.size():
			_augment_description("Next choice at level %d." % Game.Mayhem.LEVELS[round_index])
	if not ch.augments.is_empty():
		var owned := PackedStringArray()
		var tooltips := PackedStringArray()
		for id in ch.augments:
			var card: Dictionary = Game.Mayhem.AUGMENTS[id]
			owned.append(card.name)
			tooltips.append("%s: %s" % [card.name, card.desc])
		var label := _augment_description("Picked: " + ", ".join(owned))
		label.tooltip_text = "\n".join(tooltips)
	augment_panel.reset_size()
	augment_panel.visible = choosing


func _augment_description(text: String) -> Label:
	var label := UiKit.label(augment_rows, text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 15)
	return label


func _place(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


## Full-screen radial gradient: transparent center, `col` at the edges.
func _vignette(parent: Control, col: Color, inner: float) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, inner, 1.0])
	g.colors = PackedColorArray([Color(col, 0.0), Color(col, 0.0), col])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.05, 0.5)
	t.width = 256
	t.height = 256
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## Red screen-edge flash when the local champion takes damage.
func hurt(frac: float) -> void:
	_hurt = clampf(maxf(_hurt, 0.25 + frac * 3.0), 0.0, 1.0)


## Bullet time for the local player (0 = off, 1 = fully slowed): darkened, cooled screen edges.
func set_slowmo(k: float) -> void:
	slowmo_rect.visible = k > 0.005
	slowmo_rect.modulate.a = k


## A brief full-screen flash in `col` (its alpha is the peak strength), e.g. a perfect parry.
func screen_flash(col: Color, seconds: float) -> void:
	flash_rect.color = col
	flash_rect.visible = true
	_flash_len = maxf(seconds, 0.02)
	_flash_t = _flash_len


## Big center-screen announcement.
func show_banner(text: String, col: Color) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", col)
	_banner_t = 0.0


func _label(parent: Node, size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _panel(root: Control) -> PanelContainer:
	var p := PanelContainer.new()
	_place(p, 0.5, 0.45, -230, -120, 460, 240)
	p.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	root.add_child(p)
	return p


func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _leave() -> void:
	Game.leave()
	Game.left_game.emit("")


func toggle_menu() -> void:
	menu_panel.visible = not menu_panel.visible and not end_panel.visible


func toggle_shop() -> void:
	shop.toggle()


func open_settings() -> void:
	if is_instance_valid(settings_menu):
		return
	settings_menu = SettingsMenu.new()
	ui_root.add_child(settings_menu)
	settings_menu.closed.connect(refresh_controls)


## True while a menu that takes the keyboard (Settings) is open: the game ignores keys then.
func modal_open() -> bool:
	return is_instance_valid(settings_menu) and not settings_menu.is_queued_for_deletion()


## Key labels and tooltips after the key bindings changed.
func refresh_controls() -> void:
	help_label.text = Controls.help_text(Game.prefs.move_mode, _tray_slot != "")
	for key in plus_buttons:
		plus_buttons[key].tooltip_text = "Level up (Ctrl+%s)" % Controls.label("ability_" + key)
	trinket_box.tooltip_text = _trinket_tip()
	_tooltip_key = ""


func shop_open() -> bool:
	return shop.is_open()


## Short message above the ability bar (e.g. "Not enough mana").
func notice(text: String) -> void:
	notice_label.text = text
	_notice_t = 0.0


func flash_slot(slot: String) -> void:
	_ready_flash[slot] = 1.0


func show_scores(on: bool) -> void:
	if on:
		var width := 1030.0 if world.jungle != null else 760.0
		var height := minf(740.0, get_viewport().get_visible_rect().size.y - 100.0)
		_place(scores, 0.5, 0.5, -width * 0.5, -height * 0.5, width, height)
		_place(rune_actions, 0.5, 0.5, -width * 0.5 + 10, height * 0.5 + 8, 180, 24)
	scores.visible = on
	var ch := world.local_champion
	var picks: Array = ch.rune_page.major + ch.rune_page.minor if ch != null and not ch.rune_page.is_empty() else []
	rune_actions.visible = on and picks.any(func(id): return id in [8345, 8317, 8124, 8360, 8358, 8313, 8324])


func _open_rune_actions() -> void:
	var ch := world.local_champion
	if ch == null or ch.rune_page.is_empty():
		return
	var picks: Array = ch.rune_page.major + ch.rune_page.minor
	var dialog := AcceptDialog.new()
	dialog.title = "Rune actions"
	dialog.ok_button_text = "Close"
	add_child(dialog)
	var box := VBoxContainer.new()
	dialog.add_child(box)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var biscuits := int(ch.rune_state.state.get("biscuits", 0)) if ch.rune_state != null else ch.rune_biscuits
	var current: int = ch.rune_state.rotation[ch.rune_state.rotation_index] if ch.rune_state != null else ch.rune_keystone
	if 8358 in picks:
		UiKit.label(box, "Omnistone: " + Runes.keystone_name(current))
	if 8345 in picks:
		for option in [["Eat biscuit (%d)" % biscuits, "biscuit"], ["Sell biscuit (%d)" % biscuits, "sell_biscuit"]]:
			var b := UiKit.button(box, option[0], func():
				world.send_command("rune", [option[1]])
				dialog.queue_free())
			b.disabled = biscuits <= 0
	if 8124 in picks or (8358 in picks and current == 8124):
		UiKit.button(box, "Activate Predator", func():
			world.send_command("rune", ["predator"])
			dialog.queue_free())
	if 8317 in picks:
		UiKit.button(box, "Aim Minion Dematerializer", func():
			world.dematerializer_armed = true
			show_scores(false)
			notice("Click an enemy lane minion; right-click to cancel")
			dialog.queue_free())
	if 8324 in picks:
		UiKit.button(box, "Use Stopwatch (6 min)", func():
			world.send_command("rune", ["stopwatch"])
			dialog.queue_free()).disabled = world.time < 360.0
	if 8313 in picks:
		for tonic in [[3, "Avarice"], [6, "Force"], [9, "Skill"]]:
			UiKit.button(box, "Drink Elixir of %s (level %d)" % [tonic[1], tonic[0]], func():
				world.send_command("rune", ["tonic", tonic[0]])
				dialog.queue_free()).disabled = ch.level < tonic[0]
	if 8360 in picks:
		for i in ch.summoners.size():
			var picker := OptionButton.new()
			picker.add_item("Replace " + str(Game.summoners[ch.summoners[i]].name))
			var available := []
			for id in Game.summoner_ids:
				if not ch.summoners.has(id) and (not world.aram or id not in Game.Mayhem.DISALLOWED_SPELLS):
					picker.add_item(Game.summoners[id].name)
					available.append(id)
			picker.disabled = world.time < 360.0
			picker.item_selected.connect(func(index: int):
				if index > 0:
					world.send_command("rune", ["spellbook", i, available[index - 1]])
					dialog.queue_free())
			box.add_child(picker)
	dialog.popup_centered(Vector2i(320, 200))


## Clicking a checkbox a character kit put on the scoreboard (hold Tab), e.g. Ava's team vote.
func _on_scores_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for b in _score_boxes:
			if b[0].has_point(event.position + Vector2(0, scores.scroll_offset)):
				if str(b[1]) == "mute":
					world.toggle_mute(int(b[2][0]))
				else:
					world.send_command(str(b[1]), b[2])
				scores.accept_event()
				return
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		scores.scroll_offset = clampf(scores.scroll_offset + (72.0 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -72.0),
			0.0, maxf(scores.content_height - scores.size.y, 0.0))
		scores.queue_redraw()
		scores.accept_event()


func show_end(t: int) -> void:
	menu_panel.visible = false
	end_panel.visible = true
	var won := t == world.local_team
	end_label.text = ("VICTORY!" if won else "DEFEAT") + "\n%s team wins" % Game.TEAM_NAMES[t]
	end_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3) if won else Color(1, 0.4, 0.35))


## A text line in the kill feed (turrets, objectives, players leaving...).
func announce(text: String, col: Color) -> void:
	_push_feed({"kind": "text", "text": text, "color": col})


## A champion kill in the kill feed: the killer's portrait with smaller assist portraits, crossed
## swords, then the victim. `killer_kind`: "champion", "tower", "minion", "monster" or "".
func announce_kill(killer_id: int, victim_id: int, assists: Array, killer_kind: String, killer_team: int) -> void:
	_push_feed({"kind": "kill", "k": killer_id, "v": victim_id, "a": assists, "kk": killer_kind, "kt": killer_team})


func _push_feed(e: Dictionary) -> void:
	e.t = Time.get_ticks_msec()
	feed.append(e)
	while feed.size() > 7:
		feed.pop_front()


func _process(_delta: float) -> void:
	var pt := Time.get_ticks_usec() if Perf.on else 0
	_update_inspection()
	own_statuses.update_unit(world.local_champion)
	own_statuses.offset_top = -180.0 - own_statuses.size.y
	own_statuses.offset_bottom = -180.0
	_update_world_status_hover()
	top_label.text = "%s %d  :  %d %s" % [Game.TEAM_NAMES[0], world.kills[0], world.kills[1], Game.TEAM_NAMES[1]]
	if world.urf:
		top_label.text += "      ARURF"
	if world.jungle != null and world.map.camps.any(func(camp): return camp.kind == "dragon"):
		top_label.text += "      Drakes %d : %d" % [world.jungle.drakes[0].size(), world.jungle.drakes[1].size()]
	var now := Time.get_ticks_msec()
	feed = feed.filter(func(f): return now - int(f.t) < FEED_TIME)
	kill_feed.queue_redraw()
	stats_panel.queue_redraw()
	var ch := world.local_champion
	champs_label.visible = ch != null and not world.ended and world.target_champions_only()
	champs_button.visible = ch != null and not world.ended
	var mm_rect := minimap.get_global_rect()
	champs_button.global_position = Vector2(mm_rect.end.x - champs_button.size.x, mm_rect.position.y - champs_button.size.y - 6.0)
	champs_button.set_pressed_no_signal(world.target_champions_only())
	champs_button.text = "Champions only: %s" % ("ON" if champs_button.button_pressed else "OFF")
	_update_path(_delta, ch)
	center_label.text = ""
	if not world.started:
		center_label.text = "Waiting for players..."
	elif ch != null and ch.sion != null and ch.sion.form == SionKit.RISING and not world.ended:
		center_label.text = "GLORY IN DEATH\nRising in %.1f" % maxf(ch.sion.rise_left, 0.0)
	elif ch != null and ch.dead and not world.ended:
		center_label.text = "YOU DIED\nRespawning in %d" % ceili(ch.respawn_timer)
	elif ch != null and ch.recall_timer > 0.0:
		center_label.text = "Recall starting..." if ch.recall_timer > 8.0 else "Recalling... %.1f" % ch.recall_timer
	elif Content.loading_progress() < 1.0 and not world.ended:
		center_label.text = "Loading characters... %d%%" % int(Content.loading_progress() * 100.0)
	if ch != null and _tooltips_for != ch.char_id:
		_tooltips_for = ch.char_id
		_build_tooltips(ch)
	if ch != null:
		_update_rank_ui(ch)
	_update_augments(ch)
	_update_effects(_delta, ch)
	_notice_t += _delta
	notice_label.modulate.a = clampf(2.5 - _notice_t, 0.0, 1.0)
	bar.queue_redraw()
	for s in slot_boxes.values():
		s.queue_redraw()
	for s in item_boxes:
		s.queue_redraw()
	trinket_box.queue_redraw()
	for s in sum_boxes:
		s.queue_redraw()
	_place_bar()
	_update_ability_tip(ch, _delta)
	_update_variant_tray(ch)
	if flash_rect.visible:
		_flash_t -= _delta
		flash_rect.modulate.a = clampf(_flash_t / _flash_len, 0.0, 1.0)
		flash_rect.visible = _flash_t > 0.0
	minimap_units.queue_redraw()
	ping_overlay.queue_redraw()
	if scores.visible:
		scores.queue_redraw()
	if Perf.on:
		Perf.draw(&"hud update", pt)


## Buttons a character kit puts above the ability bar (Champion.choice_buttons): each sends its
## command when clicked. Rebuilt only when the list changes.
func _update_choice_row(ch: Champion) -> void:
	var key := str(ch.choice_buttons)
	if key == _choice_key:
		return
	_choice_key = key
	for c in choice_row.get_children():
		c.queue_free()
	choice_row.visible = not ch.choice_buttons.is_empty()
	for b in ch.choice_buttons:
		if not (b is Dictionary):
			continue
		if str(b.get("cmd", "")) == "":
			var l := Label.new()
			l.text = str(b.get("text", ""))
			l.add_theme_color_override("font_color", b.get("color", Color(0.9, 0.9, 0.95)))
			l.add_theme_font_size_override("font_size", 14)
			choice_row.add_child(l)
			continue
		var btn := Button.new()
		btn.text = str(b.get("text", ""))
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("font_color", b.get("color", Color.WHITE))
		btn.disabled = not bool(b.get("enabled", true))
		btn.tooltip_text = str(b.get("tip", ""))
		var cmd := str(b.cmd)
		var args: Array = b.get("args", [])
		btn.pressed.connect(func(): world.send_command(cmd, args))
		choice_row.add_child(btn)


func _update_rank_ui(ch: Champion) -> void:
	for slot in plus_buttons:
		var b: Button = plus_buttons[slot]
		var emp := not ch.can_rank_up(slot) and ch.can_empower(slot)
		b.visible = ch.can_rank_up(slot) or emp
		b.text = "UP" if emp else "+"
		b.add_theme_font_size_override("font_size", 12 if emp else 18)
		b.tooltip_text = ("Empower (Alt+%s)" if emp else "Level up (Ctrl+%s)") % Controls.label("ability_" + slot)
	for slot in offer_buttons:
		var ob: Button = offer_buttons[slot]
		ob.visible = ch.slot_offers.has(slot)
		if ob.visible:
			ob.text = str(ch.slot_offers[slot])
	_update_choice_row(ch)
	var key := "%s|%s|%d|%s|%d|%s|%s" % [str(ch.ranks), str(ch.level), int(ch.stats.ability_haste), str(ch.empowered), ch.empower_points,
		str(ch.selected), str(ch.recast_stage)]
	if key != _tooltip_key:
		_tooltip_key = key
		_build_tooltips(ch)
	var ik := ""
	for inst in ch.items:
		ik += (inst.id if inst != null else "-") + ","
	if ik != _items_key:
		_items_key = ik
		for i in 6:
			var it = ch.item_def(i)
			item_boxes[i].tooltip_text = ItemUI.describe(it) if it != null else "Empty item slot %d" % (i + 1)


func _update_effects(delta: float, ch: Champion) -> void:
	_hurt = maxf(_hurt - delta * 1.8, 0.0)
	var low := 0.0
	if ch != null and not ch.dead and ch.hp < ch.stats.max_hp * 0.3:
		low = 0.25 + 0.2 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
	hurt_rect.modulate.a = maxf(_hurt, low)
	var dead_amt := 1.0 if ch != null and ch.dead and not world.ended else 0.0
	_desat = move_toward(_desat, dead_amt, delta * 2.5)
	desat.material.set_shader_parameter("amount", _desat)
	desat.visible = _desat > 0.01
	_banner_t += delta
	var bt := _banner_t
	banner.modulate.a = clampf(bt * 6.0, 0.0, 1.0) * clampf((2.2 - bt) * 2.0, 0.0, 1.0)
	banner.scale = Vector2.ONE * (1.0 + 0.5 * maxf(0.0, 0.15 - bt) / 0.15)
	if ch != null:
		for i in 2:
			var key := "s%d" % i
			var scd: float = ch.sum_cd[i]
			if _prev_cd.get(key, 0.0) > 0.0 and scd <= 0.0:
				_ready_flash[key] = 1.0
			_prev_cd[key] = scd
			_ready_flash[key] = maxf(float(_ready_flash.get(key, 0.0)) - delta * 2.5, 0.0)
		for s in ["q", "w", "e", "r"]:
			var cd: float = ch.cooldowns.get(s, 0.0)
			if _prev_cd.get(s, 0.0) > 0.0 and cd <= 0.0:
				_ready_flash[s] = 1.0
			_prev_cd[s] = cd
			_ready_flash[s] = maxf(float(_ready_flash.get(s, 0.0)) - delta * 2.5, 0.0)


func _input(event: InputEvent) -> void:
	# In the WASD preset, Shift also casts summoner spell 2. Hovering a champion
	# slot gives the tooltip priority without changing the combat binding.
	if event is InputEventKey and event.keycode == KEY_SHIFT and event.pressed \
			and world.local_champion != null and slot_boxes.find_key(get_viewport().gui_get_hovered_control()) != null:
		get_viewport().set_input_as_handled()


func _update_ability_tip(ch: Champion, delta: float) -> void:
	var hovered := get_viewport().gui_get_hovered_control()
	var key = slot_boxes.find_key(hovered)
	var slot: String = key if key != null and ch != null else ""
	world.hover_slot = slot
	if slot != _hovered_slot:
		_hovered_slot = slot
		_hover_time = 0.0
		_ability_tip.hide()
	if slot.is_empty():
		return
	_hover_time += delta
	if _hover_time < 0.5:
		return
	var expanded := Input.is_key_pressed(KEY_SHIFT)
	var text := _ability_tip_content(ch, slot, expanded)
	var width := minf(470.0 if expanded else 320.0, ui_root.size.x - 16.0)
	if _ability_tip_text.text != text or not _ability_tip.visible or _ability_tip.size.x != width:
		_ability_tip_text.custom_minimum_size.x = width - 20.0
		_ability_tip_text.size.x = width - 20.0
		_ability_tip_text.text = text
		_ability_tip.reset_size()
	var rect: Rect2 = hovered.get_global_rect()
	_ability_tip.position = Vector2(
		clampf(rect.get_center().x - width * 0.5, 8.0, ui_root.size.x - width - 8.0),
		maxf(8.0, rect.position.y - _ability_tip.size.y - 12.0))
	_ability_tip.show()


func _ability_tip_content(ch: Champion, slot: String, expanded: bool) -> String:
	var hint := "Release Shift for summary" if expanded else "Hold Shift for details"
	# A character kit can add live text under a tooltip ("tip_extra" hook, e.g. Sniff's nine choices).
	var extra := ""
	if ch.hooks.has("tip_extra"):
		extra = str(ch.hooks.tip_extra.call(ch, slot, expanded))
		if extra != "":
			extra = "\n" + extra
	if slot == "p":
		var p: Dictionary = ch.def.passive
		return "Passive - %s\n%s%s\n\n%s" % [p.name, _ability_description(p, expanded, {"caster": ch, "rank": 1}), extra, hint]
	var base = ch.base_ability(slot)
	if base == null:
		return "(no ability)"
	var ab: Dictionary = ch.active_ability(slot)
	if ch.sion != null and ch.sion.form == SionKit.ZOMBIE:
		return "%s\n%s" % [ab.name, _ability_description(ab, expanded)]
	var rank := int(ch.ranks.get(slot, 0))
	var lines := PackedStringArray(["%s - %s%s%s" % [slot.to_upper(), ab.name,
		" (rank %d/%d)" % [rank, base.max_rank] if expanded else "", "  EMPOWERED" if ch.empowered.get(slot, false) else ""]])
	_append_ability_tip(lines, ch, ab, rank, expanded)
	if base.get("recast") is Dictionary and ab == base:
		# A recast chain lists every strike in order.
		var chain = base.get("recast_chain")
		for rc in (chain if chain is Array else [base.recast]):
			lines.append("\nRecast - %s" % rc.name)
			_append_ability_tip(lines, ch, rc, rank, expanded)
	var order := ch.select_order(slot)
	if not order.is_empty():
		lines.append("\n%d of %d - hold %s for the wheel (tap: previous, wheel or 1-%d while held), or click above the slot." % [
			order.find(str(ch.selected.get(slot, ""))) + 1, order.size(), Controls.label("ability_select"), mini(order.size(), 9)])
	var emp = ch.def.abilities[slot].get("empowered")
	if emp is Dictionary and not ch.empowered.get(slot, false):
		lines.append("\nEmpowered - %s%s" % [emp.name, "  (Alt+%s to empower now)" % Controls.label("ability_" + slot) if ch.can_empower(slot) else ""])
		lines.append(_ability_description(emp, expanded, {"caster": ch, "rank": maxi(rank, 1)}))
	if expanded and ab.auto_rank:
		lines.append("Damage, healing and shielding: +%d%% per rank after rank 1 (additive)." % (50 if slot == "r" else 25))
	if extra != "":
		lines.append(extra)
	if rank == 0:
		lines.append("Not learned: Ctrl+%s or + to level up." % Controls.label("ability_" + slot))
	lines.append("\n" + hint)
	return "\n".join(lines)


## {expression} placeholders in the text show their current value (Effects.fill_text).
static func _ability_description(ab: Dictionary, expanded: bool, ctx := {}) -> String:
	return Effects.fill_text(ab.description if expanded and not ab.description.is_empty() else ab.short_description, ctx)


static func _append_ability_tip(lines: PackedStringArray, ch: Champion, ab: Dictionary, rank: int, expanded: bool) -> void:
	if not expanded and rank > 0:
		# Summary view: the current cooldown and cost as single numbers (like League's header).
		var head := "Cooldown: %s s" % String.num(ch.ability_cooldown(ab), 1).trim_suffix(".0")
		var c0 := ch.ability_cost(ab)
		if c0 > 0.0:
			head += "  |  Cost: %s %s" % [String.num(c0, 1).trim_suffix(".0"), ab.cost_type]
		lines.append(head)
	if expanded:
		var ctx := {"caster": ch, "rank": maxi(rank, 1)}
		var cost := ch.ability_cost(ab)
		var meta := "Cooldown: %s s" % String.num(ch.ability_cooldown(ab), 2).trim_suffix(".0")
		if cost > 0.0:
			meta += "  |  Cost: %s %s" % [String.num(cost, 2).trim_suffix(".0"), ab.cost_type]
		if ab.targeting != "self":
			meta += "  |  Range: %s" % String.num(Effects.num(ab.range, ctx, 700.0), 2).trim_suffix(".0")
		var cast_time := Effects.num(ab.cast_time, ctx)
		if cast_time > 0.0:
			meta += "  |  Cast time: %s s" % String.num(cast_time, 2).trim_suffix(".0")
		lines.append(meta)
	lines.append(_ability_description(ab, expanded, {"caster": ch, "rank": maxi(rank, 1)}))


func _build_tooltips(ch: Champion) -> void:
	for i in 2:
		var sp = ch.summoner_def(i)
		if sp == null:
			sum_boxes[i].tooltip_text = "No summoner spell"
			continue
		var lines := PackedStringArray()
		lines.append("%s   (%s)" % [sp.name, Controls.label("summoner_%d" % (i + 1))])
		lines.append("Cooldown: %ds   Range: %d" % [roundi(ch.summoner_cooldown(i)), int(Effects.num(sp.active.range, {"caster": ch, "rank": ch.level}, 0.0))])
		lines.append(sp.description)
		if sp.recast != null:
			lines.append("Recast - %s: %s" % [sp.recast.name, sp.recast.description])
		sum_boxes[i].tooltip_text = "\n".join(lines)


## Clicking a summoner or trinket slot uses it (or starts aiming it).
func _slot_click(ev: InputEvent, slot: String) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_use_slot(slot)


func _use_slot(slot: String) -> void:
	var ab = world.aim_ability(slot)
	if ab == null:
		return
	if ab.targeting == "self" or world.channeling(slot):
		world._cast(slot)
	else:
		world.aim_slot = slot


## Item slots act on release, so pressing and dragging an item moves it to another slot instead.
func _item_click(ev: InputEvent, idx: int) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_item_press = idx
		elif _item_press == idx:
			_item_press = -1
			_use_slot("i%d" % idx)


## Starts dragging the item in slot `idx` (drop it on another slot to swap them).
func _item_drag(idx: int):
	var ch := world.local_champion
	var it = ch.item_def(idx) if is_instance_valid(ch) else null
	if it == null:
		return null
	_item_press = -1
	var holder := Control.new()
	var icon := DrawControl.new()
	icon.position = Vector2(-22, -22)
	icon.size = Vector2(44, 44)
	icon.modulate.a = 0.85
	icon.draw_func = func(c): ItemUI.draw_icon(c, Rect2(Vector2.ZERO, c.size), it)
	holder.add_child(icon)
	item_boxes[idx].set_drag_preview(holder)
	return {"hud_item": idx}


## Keeps the ability bar centered, but slides it left when it would cover the minimap.
func _place_bar() -> void:
	var vw := ui_root.size.x
	var factor := minf(1.0, maxf(0.6, (vw - minimap.size.x - 32.0) / BAR_W))
	bar.scale = Vector2.ONE * factor
	bar.offset_top = -32.0 - 136.0 * factor
	bar.offset_bottom = bar.offset_top + 136.0
	var left := -BAR_W * factor * 0.5
	var limit := vw * 0.5 - minimap.size.x - 22.0 - BAR_W * factor
	left = maxf(minf(left, limit), 8.0 - vw * 0.5)
	if not is_equal_approx(bar.offset_left, left):
		bar.offset_left = left
		bar.offset_right = left + BAR_W
	help_label.size.x = vw - 24.0


# ---------------------------------------------------------------- drawing ---

func _draw_minimap_pings(c: Control, sc: float) -> void:
	for ping in world.pings.markers:
		var at: Vector2 = ping.at * sc
		var tint := Color(World.PINGS.color(ping.kind), minf(1.0, ping.left * 2.0))
		c.draw_circle(at, 4.0, tint)
		c.draw_arc(at, 8.0 + fmod((World.PINGS.LIFETIME - ping.left) * 15.0, 7.0), 0.0, TAU, 20, tint, 2.0, true)


func _draw_pings(c: Control) -> void:
	_draw_select_wheel(c)
	var pings := world.pings
	for ping in pings.markers:
		var at: Vector2 = world.get_canvas_transform() * ping.at
		if not Rect2(Vector2.ZERO, c.size).has_point(at):
			continue
		var tint := Color(World.PINGS.color(ping.kind), minf(1.0, ping.left * 2.0))
		c.draw_arc(at, 14.0 + fmod((World.PINGS.LIFETIME - ping.left) * 25.0, 12.0), 0.0, TAU, 32, tint, 2.0, true)
		_ping_text(c, at - Vector2(0, 24), ping.text if str(ping.get("text", "")) != "" else World.PINGS.LABELS[ping.kind], tint)
	if pings.open_action == "":
		return
	var origin := pings.origin
	var rect := Rect2(Vector2.ZERO, c.size).grow(-75.0)
	var center := origin.clamp(rect.position, rect.end) if rect.has_area() else c.size * 0.5
	var selected := pings.selection(get_viewport().get_mouse_position())
	var choices := pings.wheel()
	c.draw_circle(center, 75.0, Color(0.04, 0.06, 0.09, 0.91))
	for i in choices.size():
		var kind: String = choices[i]
		var at := center + Vector2.UP.rotated(TAU * i / choices.size()) * 58.0
		var tint := World.PINGS.color(kind)
		c.draw_circle(at, 10.0, tint if selected == kind else tint.darkened(0.65))
		_ping_text(c, at + Vector2(0, -13), World.PINGS.LABELS[kind], tint)
	_ping_text(c, center + Vector2(0, 4), World.PINGS.LABELS[selected], Color.WHITE)


func _ping_text(c: Control, at: Vector2, text: String, tint: Color) -> void:
	var p := at - Vector2(60.0, 0.0)
	c.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, 4, Color.BLACK)
	c.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, tint)


# ------------------------------------------------- "select" ability variants ---

## The tray above a "select" ability's slot (Link's gadgets): every variant with its own cooldown, the picked
## one framed in gold, the shared lockout as a bar underneath. Click a variant to pick it.
func _update_variant_tray(ch: Champion) -> void:
	var slot := world.select_slot() if ch != null else ""
	variant_tray.visible = slot != "" and not world.ended
	if (slot != "") != (_tray_slot != ""):
		help_label.text = Controls.help_text(Game.prefs.move_mode, slot != "")
	_tray_slot = slot
	if not variant_tray.visible:
		return
	var n := ch.select_order(slot).size()
	var w := TRAY_CELL * n + 4.0 * (n - 1)
	var box: Control = slot_boxes[slot]
	variant_tray.position = Vector2(box.position.x + box.size.x * 0.5 - w * 0.5, box.position.y - TRAY_CELL - 62.0)
	variant_tray.size = Vector2(w, TRAY_CELL + 10.0)
	variant_tray.queue_redraw()


func _draw_variant_tray(c: Control) -> void:
	var ch := world.local_champion
	if ch == null or _tray_slot == "":
		return
	var slot := _tray_slot
	var order := ch.select_order(slot)
	var variants: Dictionary = ch.def.abilities[slot].variants
	var picked := str(ch.selected.get(slot, ""))
	for i in order.size():
		var v: String = order[i]
		var vab: Dictionary = variants[v]
		var r := Rect2(i * (TRAY_CELL + 4.0), 0.0, TRAY_CELL, TRAY_CELL)
		c.draw_rect(r, Color(0.06, 0.07, 0.1, 0.92))
		if vab.icon != null:
			c.draw_texture_rect(vab.icon, r.grow(-2.0), false)
		else:
			c.draw_string(font, r.position + Vector2(0, 22), str(vab.name).substr(0, 2), HORIZONTAL_ALIGNMENT_CENTER, TRAY_CELL, 14, Color(0.9, 0.92, 0.96))
		var left := float(ch.banks[slot].get(v, 0.0))
		if left > 0.0:
			var frac := clampf(left / maxf(float(ch.bank_total[slot].get(v, 1.0)), 0.01), 0.0, 1.0)
			c.draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - frac)), Vector2(r.size.x, r.size.y * frac)), Color(0, 0, 0, 0.62))
			var txt := ("%.1f" % left) if left < 1.0 else str(ceili(left))
			c.draw_string_outline(font, r.position + Vector2(0, 23), txt, HORIZONTAL_ALIGNMENT_CENTER, TRAY_CELL, 14, 4, Color.BLACK)
			c.draw_string(font, r.position + Vector2(0, 23), txt, HORIZONTAL_ALIGNMENT_CENTER, TRAY_CELL, 14)
		var on := v == picked
		c.draw_rect(r, Color(1.0, 0.85, 0.35) if on else Color(0.3, 0.32, 0.38), false, 3.0 if on else 1.5)
		c.draw_string_outline(font, r.position + Vector2(3, 11), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color.BLACK)
		c.draw_string(font, r.position + Vector2(3, 11), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.8, 0.85, 0.92))
	var lk := float(ch.lockout.get(slot, 0.0))
	if lk > 0.0:
		var lf := clampf(lk / maxf(float(ch.lockout_total.get(slot, 1.0)), 0.01), 0.0, 1.0)
		c.draw_rect(Rect2(0, TRAY_CELL + 4.0, c.size.x * lf, 4.0), Color(1.0, 0.75, 0.3, 0.9))


func _variant_tray_input(ev: InputEvent) -> void:
	var ch := world.local_champion
	if ch == null or _tray_slot == "" or not (ev is InputEventMouse):
		return
	var order := ch.select_order(_tray_slot)
	var i := int(ev.position.x / (TRAY_CELL + 4.0))
	if i < 0 or i >= order.size():
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		world.send_command("select_variant", [_tray_slot, order[i]])
		variant_tray.accept_event()
	elif ev is InputEventMouseMotion:
		var vab: Dictionary = ch.def.abilities[_tray_slot].variants[order[i]]
		var ctx := {"caster": ch, "rank": maxi(int(ch.ranks.get(_tray_slot, 1)), 1)}
		variant_tray.tooltip_text = "%s  (%d, or hold %s)\nCooldown: %s s\n%s" % [vab.name, i + 1, Controls.label("ability_select"),
			String.num(ch.ability_cooldown(vab), 1).trim_suffix(".0"), Effects.fill_text(vab.short_description, ctx)]


## The open variant wheel (hold the select key): every variant around the cursor with its cooldown; the one
## the cursor points at is highlighted and picked when the key is let go.
func _draw_select_wheel(c: Control) -> void:
	var sw: Dictionary = world.select_wheel
	var ch := world.local_champion
	if sw.is_empty() or ch == null:
		return
	var slot: String = sw.slot
	var order := ch.select_order(slot)
	if order.is_empty():
		return
	var rad := 150.0
	var rect := Rect2(Vector2.ZERO, c.size).grow(-rad - 4.0)
	var center: Vector2 = Vector2(sw.origin).clamp(rect.position, rect.end) if rect.has_area() else c.size * 0.5
	var hover := world.select_wheel_pick(get_viewport().get_mouse_position())
	var picked := str(ch.selected.get(slot, ""))
	var variants: Dictionary = ch.def.abilities[slot].variants
	var n := order.size()
	c.draw_circle(center, rad, Color(0.04, 0.06, 0.09, 0.88))
	c.draw_arc(center, rad, 0.0, TAU, 72, Color(0.4, 0.75, 1.0, 0.55), 2.0, true)
	for i in n:
		var edge := -PI * 0.5 + TAU * (i + 0.5) / n
		c.draw_line(center + Vector2.from_angle(edge) * 54.0, center + Vector2.from_angle(edge) * (rad - 6.0), Color(0.4, 0.75, 1.0, 0.2), 1.5, true)
	for i in n:
		var v: String = order[i]
		var vab: Dictionary = variants[v]
		var ang := -PI * 0.5 + TAU * i / n
		var at := center + Vector2.from_angle(ang) * 100.0
		var hot := v == hover
		if hot:
			var pts := PackedVector2Array()
			for k in 9:
				pts.append(center + Vector2.from_angle(ang - PI / n + TAU / n * k / 8.0) * (rad - 2.0))
			for k in 9:
				pts.append(center + Vector2.from_angle(ang + PI / n - TAU / n * k / 8.0) * 54.0)
			c.draw_colored_polygon(pts, Color(0.35, 0.7, 1.0, 0.26))
		var sz := 58.0 if hot else 46.0
		var r := Rect2(at - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
		if vab.icon != null:
			c.draw_texture_rect(vab.icon, r, false)
		else:
			c.draw_rect(r, Color(0.2, 0.3, 0.42))
		var left := float(ch.banks[slot].get(v, 0.0))
		if left > 0.0:
			c.draw_rect(r, Color(0, 0, 0, 0.55))
			c.draw_string_outline(font, at + Vector2(-30, 7), str(ceili(left)), HORIZONTAL_ALIGNMENT_CENTER, 60, 17, 4, Color.BLACK)
			c.draw_string(font, at + Vector2(-30, 7), str(ceili(left)), HORIZONTAL_ALIGNMENT_CENTER, 60, 17)
		c.draw_rect(r, Color(1.0, 0.85, 0.35) if v == picked else Color(0.6, 0.75, 0.9, 0.7), false, 2.5 if v == picked else 1.5)
		# The number key that picks it while the wheel is open.
		var badge := Rect2(r.position + Vector2(-5, -5), Vector2(16, 16))
		c.draw_rect(badge, Color(0.02, 0.03, 0.05, 0.9))
		c.draw_string(font, badge.position + Vector2(0, 12.5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 16, 12, Color(0.9, 0.92, 1.0))
	# The middle names the gadget the cursor points at (or the one in hand).
	c.draw_circle(center, 52.0, Color(0.02, 0.03, 0.05, 0.92))
	c.draw_arc(center, 52.0, 0.0, TAU, 48, Color(0.4, 0.75, 1.0, 0.35), 1.5, true)
	var label := hover if hover != "" else picked
	if variants.has(label):
		_ping_text(c, center + Vector2(0, 5), variants[label].name, Color(1.0, 0.9, 0.6) if hover != "" else Color(0.8, 0.85, 0.92))


func _draw_bar(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size).grow(3), Color("02080dcc"))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("0a1721f5"))
	c.draw_rect(Rect2(2, 2, c.size.x - 4, 4), Color("6d6249"))
	c.draw_rect(Rect2(Vector2.ONE, c.size - Vector2(2, 2)), UiKit.GOLD.darkened(0.4), false, 1.0)
	for x in [154.0, SLOT_X - 7.0, ITEM_X - 7.0, GOLD_X - 7.0]:
		c.draw_line(Vector2(x, 12), Vector2(x, 125), Color("34424b"), 1.0)
	var ch := world.local_champion
	if ch == null:
		return
	# Stats panel
	var st: Dictionary = ch.stats
	var rows := [
		["AD", "%d" % int(st.attack_damage), "AP", "%d" % int(st.ability_power)],
		["ARM", "%d" % int(st.armor), "MR", "%d" % int(st.get("magic_resist", 0.0))],
		["AS", "%.2f" % st.get("attack_speed", 0.0), "CRIT", "%d%%" % int(round(st.get("crit_chance", 0.0) * 100.0))],
		["AH", "%d" % int(st.get("ability_haste", 0.0)), "MS", "%d" % int(st.move_speed)],
		["RNG", "%d" % int(st.attack_range), "VAMP", "%d%%" % int(round((st.get("lifesteal", 0.0) + st.get("omnivamp", 0.0)) * 100.0))],
	]
	for i in rows.size():
		var y := 26.0 + i * 22.0
		for j in 2:
			var x := 8.0 + j * 74.0
			c.draw_string(font, Vector2(x, y), rows[i][j * 2], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.63, 0.7))
			c.draw_string(font, Vector2(x + 37, y), rows[i][j * 2 + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.93, 0.96))
	var pen := PackedStringArray()
	if st.get("lethality", 0.0) > 0.0:
		pen.append("Leth %d" % int(st.lethality))
	if st.get("armor_pen", 0.0) > 0.0:
		pen.append("ArPen %d%%" % int(st.armor_pen * 100.0))
	if st.get("magic_pen", 0.0) > 0.0 or st.get("magic_pen_percent", 0.0) > 0.0:
		pen.append("MPen %d|%d%%" % [int(st.get("magic_pen", 0.0)), int(st.get("magic_pen_percent", 0.0) * 100.0)])
	if not pen.is_empty():
		c.draw_string(font, Vector2(10, 128), "  ".join(pen), HORIZONTAL_ALIGNMENT_LEFT, 145, 11, Color(1, 0.75, 0.55))
	# Portrait
	var pr := Rect2(160, 10, 92, 92)
	c.draw_texture_rect(UiKit.placeholder(ch.def), pr, false)
	c.draw_rect(pr.grow(2), UiKit.GOLD.darkened(0.3), false, 2.0)
	c.draw_rect(pr.grow(-1), Color("020a10"), false, 1.0)
	if ch.rune_keystone != 0:
		_draw_keystone(c, pr.position + Vector2(14, 14), 13.0, ch)
	c.draw_circle(Vector2(250, 100), 14.0, Color(0.1, 0.1, 0.12))
	c.draw_arc(Vector2(250, 100), 14.0, 0, TAU, 24, Color(1, 0.85, 0.4), 2.0)
	c.draw_string(font, Vector2(236, 106), str(ch.level), HORIZONTAL_ALIGNMENT_CENTER, 28, 15, Color(1, 0.9, 0.5))
	var xb := Rect2(160, 110, 92, 6)
	c.draw_rect(xb, Color(0.1, 0.1, 0.15))
	c.draw_rect(Rect2(xb.position, Vector2(xb.size.x * clampf(ch.xp_frac, 0.0, 1.0), xb.size.y)), Color(0.6, 0.4, 1.0))
	if ch.skill_points > 0:
		c.draw_string_outline(font, Vector2(160, 130), "%d skill point%s" % [ch.skill_points, "s" if ch.skill_points > 1 else ""], HORIZONTAL_ALIGNMENT_CENTER, 92, 12, 3, Color.BLACK)
		c.draw_string(font, Vector2(160, 130), "%d skill point%s" % [ch.skill_points, "s" if ch.skill_points > 1 else ""], HORIZONTAL_ALIGNMENT_CENTER, 92, 12, Color(1, 0.9, 0.4))
	# Health and mana
	var bw := SUM_X + 98.0 - SLOT_X
	for i in 4:
		var s: String = ["q", "w", "e", "r"][i]
		var ab = ch.def.abilities.get(s)
		if ab == null:
			continue
		var n := int(ab.max_rank)
		var x0 := SLOT_X + (i + 1) * 70.0
		var pw := (64.0 - (n - 1) * 3.0) / n
		for k in n:
			var on := k < int(ch.ranks.get(s, 0))
			c.draw_rect(Rect2(x0 + k * (pw + 3.0), 80, pw, 6), Color(1, 0.82, 0.35) if on else Color(0.22, 0.23, 0.27))
	var hb := Rect2(SLOT_X, 92, bw, 17)
	var total := maxf(ch.stats.max_hp, ch.hp + ch.shield)
	var colorblind: bool = Game.prefs.colorblind_mode
	c.draw_rect(hb, Unit.COLORBLIND_HP_TRACK if colorblind else Color(0.18, 0.06, 0.06))
	c.draw_rect(Rect2(hb.position, Vector2(hb.size.x * ch.hp / total, hb.size.y)), ch.bar_color() if colorblind else Color(0.25, 0.75, 0.3))
	c.draw_rect(Rect2(hb.position, Vector2(hb.size.x * ch.hp / total, 3)), Color(1, 1, 1, 0.18))
	c.draw_rect(hb.grow(1), Color("01060b"), false, 1.0)
	if ch.shield > 0.0:
		c.draw_rect(Rect2(hb.position + Vector2(hb.size.x * ch.hp / total, 0), Vector2(hb.size.x * ch.shield / total, hb.size.y)), Color(0.9, 0.9, 0.95))
	if ch.bond > 0.0:
		var bf := ch.bond / maxf(float(ch.stats.max_hp), 1.0)
		c.draw_rect(Rect2(hb.position.x, hb.end.y - 6.0, hb.size.x * minf(bf, 1.0), 6.0), Unit.BOND_COLOR)
		if bf > 1.0:
			c.draw_rect(Rect2(hb.position.x, hb.end.y - 6.0, hb.size.x * minf(bf - 1.0, 1.0), 2.0), Unit.BOND_COLOR.lightened(0.55))
		if bf >= 1.0:
			c.draw_rect(hb.grow(1.0), Color(Unit.BOND_COLOR.lightened(0.3), 0.55 + 0.45 * sin(Time.get_ticks_msec() / 125.0)), false, 2.0)
		c.draw_string_outline(font, hb.position + Vector2(4, 13), "Bond %d%%" % roundi(bf * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color.BLACK)
		c.draw_string(font, hb.position + Vector2(4, 13), "Bond %d%%" % roundi(bf * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Unit.BOND_COLOR.lightened(0.6))
	var hp_text := "%d / %d" % [int(ch.hp), int(ch.stats.max_hp)]
	var regen_text := "+%.1f " % ch.stats.get("hp_regen", 0.0)
	var hp_text_pos := hb.position + Vector2(0, 13)
	if colorblind:
		c.draw_string_outline(font, hp_text_pos, hp_text, HORIZONTAL_ALIGNMENT_CENTER, hb.size.x, 13, 4, Color.BLACK)
		c.draw_string_outline(font, hp_text_pos, regen_text, HORIZONTAL_ALIGNMENT_RIGHT, hb.size.x, 11, 3, Color.BLACK)
	c.draw_string(font, hp_text_pos, hp_text, HORIZONTAL_ALIGNMENT_CENTER, hb.size.x, 13)
	c.draw_string(font, hp_text_pos, regen_text, HORIZONTAL_ALIGNMENT_RIGHT, hb.size.x, 11, Color.WHITE if colorblind else Color(0.8, 1, 0.8, 0.8))
	var mb := Rect2(SLOT_X, 112, bw, 13)
	if ch.stats.max_mana > 0.0:
		c.draw_rect(mb, Color(0.06, 0.08, 0.2))
		c.draw_rect(Rect2(mb.position, Vector2(mb.size.x * clampf(ch.mana / ch.stats.max_mana, 0.0, 1.0), mb.size.y)), Color(0.3, 0.55, 1.0))
		c.draw_rect(mb.grow(1), Color("01060b"), false, 1.0)
		c.draw_string(font, mb.position + Vector2(0, 11), "%d / %d" % [int(ch.mana), int(ch.stats.max_mana)], HORIZONTAL_ALIGNMENT_CENTER, mb.size.x, 11)
	elif ch.def.get("rules") is Dictionary and ch.def.rules.get("resource_bar") is Dictionary:
		var rb: Dictionary = ch.def.rules.resource_bar
		var rv := float(ch.counters.get(str(rb.get("counter", "")), 0.0))
		var rmax := maxf(float(rb.get("max", 100.0)), 1.0)
		c.draw_rect(mb, Color(0.12, 0.12, 0.14))
		c.draw_rect(Rect2(mb.position, Vector2(mb.size.x * clampf(rv / rmax, 0.0, 1.0), mb.size.y)), Content.parse_color(rb.get("color"), Color(0.95, 0.9, 0.75)))
		var text := "%s %d / %d" % [str(rb.get("label", "")), int(rv), int(rmax)]
		c.draw_string_outline(font, mb.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_CENTER, mb.size.x, 11, 3, Color.BLACK)
		c.draw_string(font, mb.position + Vector2(0, 11), text, HORIZONTAL_ALIGNMENT_CENTER, mb.size.x, 11)
	else:
		c.draw_rect(mb, Color(0.12, 0.12, 0.14))
		c.draw_string(font, mb.position + Vector2(0, 11), "no mana", HORIZONTAL_ALIGNMENT_CENTER, mb.size.x, 11, Color(0.6, 0.6, 0.65))
	# Gold
	var gx := GOLD_X
	_update_purchase_hint(ch)
	c.draw_string(font, Vector2(gx, 15), _purchase_text, HORIZONTAL_ALIGNMENT_LEFT, BAR_W - gx - 4, 11, Color("fff1ad"))
	var seen := world.can_see(ch, 1 - ch.team)
	var vision_text := "VISIBLE TO ENEMIES" if seen else "HIDDEN FROM ENEMIES"
	c.draw_string(font, Vector2(8, -9), vision_text, HORIZONTAL_ALIGNMENT_LEFT, 228, 12,
		Color("ffc28b") if seen else Color("91dbeb"))
	c.draw_circle(Vector2(gx + 10, 32), 8.0, Color(1, 0.8, 0.2))
	c.draw_circle(Vector2(gx + 10, 32), 5.0, Color(0.85, 0.6, 0.1))
	c.draw_string(font, Vector2(gx + 22, 38), str(int(ch.gold)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.88, 0.4))
	if ch.can_shop():
		c.draw_string(font, Vector2(gx, 60), "can shop", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 1, 0.6, 0.8))
	if ch.hooks.has("hud"):
		ch.hooks.hud.call(ch, c)


func _draw_hotbar_buffs(c: Control, ch: Champion) -> void:
	var x := SLOT_X
	for buff in ch.hotbar_buffs():
		var remaining: float = float(buff[1]) - world.time
		if remaining <= 0.0:
			continue
		var tint := Color("9bdaff") if buff[3] == "shield" else Color("aadfa5")
		var p := Vector2(x, -150)
		c.draw_rect(Rect2(p, Vector2(86, 33)), Color(0.05, 0.06, 0.08, 0.94))
		c.draw_rect(Rect2(p, Vector2(86, 33)), tint.darkened(0.24), false, 1.0)
		c.draw_string(font, p + Vector2(4, 13), buff[0], HORIZONTAL_ALIGNMENT_CENTER, 78, 11, tint)
		var secs := ceili(remaining)
		var timer := "%d:%02d" % [secs / 60, secs % 60] if secs >= 60 else "%ds" % secs
		if int(buff[2]) > 1:
			timer += "  x%d" % int(buff[2])
		c.draw_string(font, p + Vector2(4, 27), timer, HORIZONTAL_ALIGNMENT_CENTER, 78, 11, Color.WHITE)
		x += 91.0


const PILLS := [["Blue", Color(0.3, 0.55, 1.0)], ["Red", Color(1.0, 0.4, 0.25)], ["Baron", Color(0.7, 0.4, 1.0)], ["Elder", Color(0.8, 0.75, 1.0)]]
const DRAKE_COLORS := {"infernal": Color(0.95, 0.4, 0.15), "mountain": Color(0.75, 0.58, 0.35), "ocean": Color(0.25, 0.65, 0.9), "cloud": Color(0.82, 0.9, 0.97)}


## Jungle buffs with their time left, then your team's drakes (and Soul), above the stats panel.
func _draw_jungle_pills(c: Control, ch: Champion) -> void:
	if world.jungle == null:
		return
	var x := 6.0
	var times := ch.jungle_buff_times()
	for i in mini(times.size(), PILLS.size()):
		if times[i] <= 0.0:
			continue
		var label := "%s %d:%02d" % [PILLS[i][0], int(times[i]) / 60, int(times[i]) % 60]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14.0
		c.draw_rect(Rect2(x, -48, w, 19), Color(0.05, 0.06, 0.08, 0.9))
		c.draw_rect(Rect2(x, -48, w, 19), PILLS[i][1], false, 2.0)
		c.draw_string(font, Vector2(x + 7, -34), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PILLS[i][1].lightened(0.4))
		x += w + 6.0
	var team := clampi(ch.team, 0, 1)
	for e in world.jungle.drakes[team]:
		var col: Color = DRAKE_COLORS.get(e, Color.WHITE)
		var p := Vector2(x + 8, -38)
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0)]), col)
		c.draw_polyline(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0), p + Vector2(0, -8)]), Color.BLACK, 1.5)
		x += 18.0
	var soul: String = world.jungle.soul[team]
	if soul != "":
		c.draw_string(font, Vector2(x + 4, -34), "%s Soul" % soul.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DRAKE_COLORS.get(soul, Color.WHITE))


func _draw_item_slot(c: Control, i: int) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color(0.08, 0.09, 0.12))
	var ch := world.local_champion
	if ch == null:
		return
	var it = ch.item_def(i)
	if it == null:
		c.draw_rect(r, Color(0.25, 0.27, 0.32), false, 1.0)
	else:
		var view := ch.item_view(i)
		var n := int(view[0])
		var cd: float = view[1]
		ItemUI.draw_icon(c, r.grow(-2), it, it.charges > 0 and n <= 0)
		if cd > 0.0:
			var frac := clampf(cd / maxf(view[2], 0.01), 0.0, 1.0)
			c.draw_rect(Rect2(0, c.size.y * (1.0 - frac), c.size.x, c.size.y * frac), Color(0, 0, 0, 0.65))
			var txt := ("%.1f" % cd) if cd < 1.0 else str(ceili(cd))
			c.draw_string_outline(font, Vector2(0, 29), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 16, 4, Color.BLACK)
			c.draw_string(font, Vector2(0, 29), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 16)
		if n > 1 or it.display != null or it.charges > 0:
			c.draw_string_outline(font, Vector2(0, c.size.y - 3), str(n), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 3, 13, 3, Color.BLACK)
			c.draw_string(font, Vector2(0, c.size.y - 3), str(n), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 3, 13)
		if world.aim_slot == "i%d" % i:
			c.draw_rect(r, Color(0.45, 0.8, 1.0), false, 3.0)
		elif it.active != null and cd <= 0.0:
			c.draw_rect(r, Color(0.9, 0.8, 0.45, 0.8), false, 1.5)
	var key := Controls.label("item_%d" % (i + 1))
	c.draw_string_outline(font, Vector2(3, 12), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color.BLACK)
	c.draw_string(font, Vector2(3, 12), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.95, 0.8))


## Rows a character kit adds under a champion (Kits.scoreboard_rows), with an optional checkbox.
func _draw_kit_rows(c: Control, ch: Champion, y: float) -> float:
	for row in Kits.scoreboard_rows(ch):
		var col: Color = row.get("color", Color(0.85, 0.85, 0.9))
		var x := 64.0
		if row.has("check"):
			var checked: bool = bool(row.check)
			var box := Rect2(x, y - 30, 18, 18)
			c.draw_rect(box, Color(0.12, 0.12, 0.16))
			c.draw_rect(box, col, false, 1.5)
			if checked:
				c.draw_line(box.position + Vector2(4, 9), box.position + Vector2(8, 14), col, 2.5)
				c.draw_line(box.position + Vector2(8, 14), box.position + Vector2(15, 4), col, 2.5)
			var args: Array = row.get("args", []).duplicate()
			args.append(not checked)
			_score_boxes.append([box.grow(4), str(row.get("cmd", "")), args])
			x += 26.0
		if row.get("parts") is Array:
			# A row in several colors: [{"text", "color"}, ...] drawn one after another.
			for part in row.parts:
				if part is Dictionary:
					var pt := str(part.get("text", ""))
					var pc: Color = part.get("color", col)
					c.draw_string(font, Vector2(x, y - 16), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pc)
					x += font.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		else:
			c.draw_string(font, Vector2(x, y - 16), str(row.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		y += 24.0
	return y


func _trinket_tip() -> String:
	var ch := world.local_champion if world != null else null
	if ch != null and world.jungle != null and world.jungle.eye_available(ch):
		return "Eye of the Herald (%s)\nSummon a rideable Herald after channeling. Right-click your allied Herald to ride; move normally to steer.\n%.0f seconds remaining." % [Controls.label("trinket"), world.jungle.eye_remaining(ch)]
	var tdef: Dictionary = ch.trinket_def() if ch != null else Champion.TRINKET
	return "%s (%s)\n%s\nSwap trinkets in the shop." % [tdef.name, Controls.label("trinket"), tdef.description]


## The trinket: its icon (Stealth Ward / Oracle Lens / Farsight), charges (bottom right),
## recharge sweep and its key.
func _draw_trinket(c: Control) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color(0.08, 0.09, 0.12))
	var ch := world.local_champion
	if ch == null:
		return
	if world.jungle != null and world.jungle.eye_available(ch):
		StatusIcons.draw_entry(c, r.grow(-3), {"kind": "eye_of_the_herald"}, world.time)
		c.draw_string(font, Vector2(3, 12), Controls.label("trinket"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("eee6d5"))
		trinket_box.tooltip_text = _trinket_tip()
		return
	if world.aram:
		c.draw_rect(r, Color(0.25, 0.27, 0.32), false, 1.0)
		return
	var mid := c.size * 0.5
	var col := {"oracle": Champion.ORACLE_COLOR, "farsight": Champion.FARSIGHT_COLOR}.get(ch.trinket_kind, Champion.WARD_COLOR) as Color
	if trinket_box.tooltip_text.begins_with(ch.trinket_def().name) == false:
		trinket_box.tooltip_text = _trinket_tip()
	match ch.trinket_kind:
		"oracle":
			c.draw_circle(mid, 15.0, col.darkened(0.45))
			c.draw_arc(mid, 13.0, 0.0, TAU, 24, col, 2.0, true)
			c.draw_line(mid, mid + Vector2.from_angle(Time.get_ticks_msec() / 400.0) * 13.0, Color(1, 0.85, 0.8), 2.0, true)
			c.draw_circle(mid, 3.0, Color(1, 0.9, 0.85))
		"farsight":
			c.draw_colored_polygon(PackedVector2Array([mid + Vector2(-15, 0), mid + Vector2(0, -9), mid + Vector2(15, 0), mid + Vector2(0, 9)]), col.darkened(0.35))
			c.draw_circle(mid, 6.0, Color(0.85, 0.95, 1.0))
			c.draw_circle(mid, 3.0, Color(0.05, 0.15, 0.35))
		_:
			c.draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -16), mid + Vector2(12, 0), mid + Vector2(0, 16), mid + Vector2(-12, 0)]), col.darkened(0.3))
			c.draw_circle(mid, 7.0, Color(0.95, 0.95, 0.88))
			c.draw_circle(mid, 3.5, Color(0.08, 0.08, 0.1))
	if ch.trinket_kind == "farsight" and ch.level < Champion.FARSIGHT_LEVEL:
		c.draw_rect(r, Color(0, 0, 0, 0.6))
		c.draw_string(font, Vector2(0, 29), "9", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 15, Color(0.7, 0.75, 0.8))
	var n := ch.trinket_charges
	var frac := clampf(ch.trinket_cd / maxf(ch.trinket_cd_total, 0.01), 0.0, 1.0)
	if n <= 0:
		c.draw_rect(Rect2(0, c.size.y * (1.0 - frac), c.size.x, c.size.y * frac), Color(0, 0, 0, 0.65))
		var txt := str(ceili(ch.trinket_cd))
		c.draw_string_outline(font, Vector2(0, 29), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 16, 4, Color.BLACK)
		c.draw_string(font, Vector2(0, 29), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 16)
	elif n < ch.trinket_max():
		c.draw_rect(Rect2(2, c.size.y - 5, (c.size.x - 4) * (1.0 - frac), 3), col)
	c.draw_string_outline(font, Vector2(0, c.size.y - 3), str(n), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 3, 13, 3, Color.BLACK)
	c.draw_string(font, Vector2(0, c.size.y - 3), str(n), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 3, 13)
	var border := Color(0.45, 0.8, 1.0) if world.aim_slot == "t" else (Color(0.9, 0.8, 0.45, 0.8) if n > 0 else Color(0.25, 0.27, 0.32))
	c.draw_rect(r, border, false, 3.0 if world.aim_slot == "t" else 1.5)
	var key := Controls.label("trinket")
	c.draw_string_outline(font, Vector2(3, 12), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color.BLACK)
	c.draw_string(font, Vector2(3, 12), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.95, 0.8))


func _draw_slot(c: Control, slot: String) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color(0.07, 0.08, 0.11))
	var ch := world.local_champion
	if ch == null:
		return
	var icon: Texture2D = null
	var icon_definition: Dictionary = ch.def.passive if slot == "p" else {}
	var nm := ""
	var recast_t: float = ch.recast_left.get(slot, 0.0) if slot != "p" else 0.0
	if slot == "p":
		icon = ch.def.passive.get("icon")
		nm = ch.def.passive.name
	else:
		var ab = ch.active_ability(slot)
		if ab != null:
			icon_definition = ab
			icon = ab.icon
			if ch.slot_marks.has(slot) and ab.get("icon_marked") != null:
				icon = ab.icon_marked
			nm = ab.name
	var cd: float = ch.cooldowns.get(slot, 0.0) if slot != "p" else 0.0
	# A recast that ignores the cooldown (Ava's "WEAPON") is usable now: don't grey the slot out.
	if recast_t > 0.0 and slot != "p":
		var base_ab = ch.def.abilities.get(slot)
		if base_ab != null and base_ab.get("recast") is Dictionary and bool(base_ab.recast.get("ignore_cooldown", false)):
			cd = 0.0
	var learned: bool = slot == "p" or int(ch.ranks.get(slot, 0)) > 0
	var surge_spent := false
	if ch.sion != null and slot != "p":
		if ch.sion.form == SionKit.ZOMBIE:
			learned = true
			cd = 0.0
			recast_t = 1.0 if not ch.sion.surge_used else 0.0
			surge_spent = ch.sion.surge_used
		elif slot == "r" and ch.sion.action == SionKit.CHARGE:
			cd = maxf(0.5 - ch.sion.elapsed, 0.0)
			recast_t = 1.0
	if icon == null and not icon_definition.is_empty():
		icon = UiKit.ability_icon(icon_definition, ch.color, slot)
	if icon != null:
		c.draw_texture_rect(icon, r.grow(-3), false)
	elif nm != "":
		var base := ch.color.darkened(0.5)
		if recast_t > 0.0:
			base = ch.color.lerp(RECAST_COLOR, 0.5).darkened(0.25)
		c.draw_rect(r.grow(-3), base)
		c.draw_rect(Rect2(3, 3, c.size.x - 6, (c.size.y - 6) * 0.45), base.lightened(0.12))
		var abbr := ""
		for w in nm.split(" ", false):
			abbr += w.substr(0, 1).to_upper()
		if cd <= 0.0:
			c.draw_string_outline(font, Vector2(0, 41), abbr.substr(0, 3), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 21, 4, Color(0, 0, 0, 0.6))
			c.draw_string(font, Vector2(0, 41), abbr.substr(0, 3), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 21)
	if cd > 0.0:
		var frac := clampf(cd / maxf(ch.cd_total.get(slot, 1.0), 0.01), 0.0, 1.0)
		var center := c.size * 0.5
		var pts := PackedVector2Array([center])
		for i in 33:
			pts.append(center + Vector2.from_angle(-PI / 2.0 - TAU * frac * i / 32.0) * c.size.x)
		c.draw_colored_polygon(pts, Color(0, 0, 0, 0.68))
		c.draw_line(center, center + Vector2.from_angle(-PI / 2.0 - TAU * frac) * c.size.x, Color(1, 1, 1, 0.5), 2.0)
		var txt := ("%.1f" % cd) if cd < 1.0 else str(ceili(cd))
		c.draw_string_outline(font, Vector2(0, 42), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 22, 5, Color.BLACK)
		c.draw_string(font, Vector2(0, 42), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 22)
	elif slot != "p" and (surge_spent or ch.dead or ch.flags & (Unit.F_STUN | Unit.F_SILENCE | Unit.F_STASIS)):
		c.draw_rect(r, Color(0, 0, 0, 0.55))
	if slot != "p" and ch.disabled_slots.has(slot):
		# Disabled by a character kit (e.g. Ava's team vote).
		c.draw_rect(r, Color(0.35, 0.0, 0.05, 0.6))
		c.draw_line(Vector2(8, 8), c.size - Vector2(8, 8), Color(1, 0.3, 0.3), 4.0)
		c.draw_line(Vector2(c.size.x - 8, 8), Vector2(8, c.size.y - 8), Color(1, 0.3, 0.3), 4.0)
	if not learned:
		c.draw_rect(r, Color(0.02, 0.02, 0.04, 0.48))
		if ch.can_rank_up(slot):
			c.draw_string(font, Vector2(0, 42), "+", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 26, Color(1, 0.85, 0.4))
	elif slot != "p":
		var ab = ch.active_ability(slot)
		var cost := ch.ability_cost(ab) if ab != null else 0.0
		if cost > 0.0:
			if not ch.can_pay(ab) and cd <= 0.0:
				c.draw_rect(r, Color(0.05, 0.1, 0.45, 0.55) if ab.cost_type != "health" else Color(0.45, 0.05, 0.08, 0.55))
			c.draw_string_outline(font, Vector2(0, c.size.y - 4), str(int(cost)), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 12, 3, Color.BLACK)
			c.draw_string(font, Vector2(0, c.size.y - 4), str(int(cost)), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 12, Color(0.55, 0.75, 1.0))
	if recast_t > 0.0:
		# Recast available: a bar that drains while the window lasts, plus charges left.
		_recast_total[slot] = maxf(float(_recast_total.get(slot, 0.0)), recast_t)
		var rf := clampf(recast_t / maxf(float(_recast_total[slot]), 0.01), 0.0, 1.0)
		c.draw_rect(Rect2(3, c.size.y - 7, c.size.x - 6, 4), Color(0, 0, 0, 0.7))
		c.draw_rect(Rect2(3, c.size.y - 7, (c.size.x - 6) * rf, 4), RECAST_COLOR)
		var charges := int(ch.recast_charges.get(slot, 0))
		if charges > 0:
			c.draw_string_outline(font, Vector2(0, 15), str(charges), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 4, 13, 3, Color.BLACK)
			c.draw_string(font, Vector2(0, 15), str(charges), HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 4, 13, RECAST_COLOR.lightened(0.4))
	else:
		_recast_total.erase(slot)
	var fl: float = _ready_flash.get(slot, 0.0)
	if fl > 0.0:
		c.draw_rect(r, Color(1, 1, 1, 0.45 * fl))
	var border := Color(0.35, 0.37, 0.42)
	if world.aim_slot == slot:
		border = Color(0.45, 0.8, 1.0)
	elif recast_t > 0.0:
		border = RECAST_COLOR.lerp(Color.WHITE, 0.25 + 0.25 * sin(Time.get_ticks_msec() / 110.0))
	elif slot != "p" and cd <= 0.0 and learned and ch.def.abilities.has(slot):
		border = Color(0.85, 0.75, 0.45).lerp(Color.WHITE, fl)
	if slot == "p" and ch.empower_points > 0:
		border = EMPOWER_COLOR.lerp(Color.WHITE, 0.3 + 0.3 * sin(Time.get_ticks_msec() / 110.0))
	c.draw_rect(r, border, false, 2.0 + 2.0 * fl)
	if slot != "p" and ch.empowered.get(slot, false):
		c.draw_colored_polygon(PackedVector2Array([Vector2(c.size.x - 16, 2), Vector2(c.size.x - 2, 2), Vector2(c.size.x - 2, 16)]), EMPOWER_COLOR)
	if slot == "p" and ch.def.passive.get("display") != null:
		var txt := str(int(ch.passive_display))
		c.draw_string_outline(font, Vector2(0, c.size.y - 4), txt, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 4, 14, 3, Color.BLACK)
		c.draw_string(font, Vector2(0, c.size.y - 4), txt, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 4, 14, EMPOWER_COLOR.lightened(0.4))
	if ch.slot_marks.has(slot):
		# Marked by a character kit (e.g. G.'s empowered abilities): a pulsing inner border.
		var mc: Color = ch.slot_marks[slot]
		mc.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 260.0)
		c.draw_rect(r.grow(-4), mc, false, 3.0)
	if ch.slot_badges.has(slot):
		var badge := str(ch.slot_badges[slot])
		c.draw_string_outline(font, Vector2(0, c.size.y - 5), badge, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 4, 14, 4, Color.BLACK)
		c.draw_string(font, Vector2(0, c.size.y - 5), badge, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 4, 14, Color(1, 0.9, 0.55))
	if slot != "p":
		_draw_key(c, Controls.label("ability_" + slot))


## Key label in a slot's top-left corner.
func _draw_key(c: Control, key: String) -> void:
	var w := maxf(18.0, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6.0)
	c.draw_rect(Rect2(2, 2, w, 17), Color(0, 0, 0, 0.6))
	c.draw_string(font, Vector2(2, 15), key, HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color(1, 0.95, 0.8))


func _draw_summoner(c: Control, i: int) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color(0.07, 0.08, 0.11))
	var ch := world.local_champion
	if ch == null:
		return
	var sp = ch.summoner_def(i)
	if sp == null:
		c.draw_rect(r, Color(0.25, 0.27, 0.32), false, 1.0)
		return
	var ab = ch.summoner_ability(i)
	var recast: bool = ab != sp.active
	var col: Color = sp.color
	if sp.icon != null:
		c.draw_texture_rect(sp.icon, r.grow(-2), false)
	else:
		var top := col.darkened(0.05) if not recast else RECAST_COLOR
		for k in 6:
			c.draw_rect(Rect2(2, 2 + (c.size.y - 4) * k / 6.0, c.size.x - 4, (c.size.y - 4) / 6.0 + 1.0), top.lerp(col.darkened(0.6), k / 5.0))
		if sp.glyph != "" and not recast:
			ItemGlyphs.draw(c, r.grow(-7), {"id": "summoner:" + sp.id, "glyph": sp.glyph, "color": col.lightened(0.25)})
		else:
			var txt: String = sp.short if not recast else str(ab.name).substr(0, 4)
			c.draw_string_outline(font, Vector2(0, 33), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 17, 4, Color(0, 0, 0, 0.7))
			c.draw_string(font, Vector2(0, 33), txt, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 17)
	var cd: float = 0.0 if recast else ch.sum_cd[i]
	if cd > 0.0:
		var frac := clampf(cd / maxf(ch.sum_cd_total[i], 0.01), 0.0, 1.0)
		var center := c.size * 0.5
		var pts := PackedVector2Array([center])
		for k in 33:
			pts.append(center + Vector2.from_angle(-PI / 2.0 - TAU * frac * k / 32.0) * c.size.x)
		c.draw_colored_polygon(pts, Color(0, 0, 0, 0.68))
		var t := ("%.1f" % cd) if cd < 1.0 else str(ceili(cd))
		c.draw_string_outline(font, Vector2(0, 32), t, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 17, 4, Color.BLACK)
		c.draw_string(font, Vector2(0, 32), t, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 17)
	elif (ch.dead and not bool(ab.get("while_dead", false))) or ch.flags & Unit.F_STASIS \
			or (ch.flags & Unit.F_STUN and (sp.id == "flash" or Effects.num(ab.cast_time, {"caster": ch}, 0.0) > 0.0)):
		c.draw_rect(r, Color(0, 0, 0, 0.55))
	var fl: float = _ready_flash.get("s%d" % i, 0.0)
	if fl > 0.0:
		c.draw_rect(r, Color(1, 1, 1, 0.45 * fl))
	var border := Color(0.35, 0.37, 0.42)
	if world.aim_slot == "s%d" % i:
		border = Color(0.45, 0.8, 1.0)
	elif recast:
		border = RECAST_COLOR.lerp(Color.WHITE, 0.25 + 0.25 * sin(Time.get_ticks_msec() / 110.0))
	elif cd <= 0.0:
		border = Color(0.85, 0.75, 0.45).lerp(Color.WHITE, fl)
	c.draw_rect(r, border, false, 2.0 + 2.0 * fl)
	_draw_key(c, Controls.label("summoner_%d" % (i + 1)))
	if world.treeline != null and sp.id == "smite":
		var charges := str(int(ch.treeline_item_state.get("smite_charges", 1)))
		var at := Vector2(c.size.x - 16, c.size.y - 4)
		c.draw_string_outline(font, at, charges, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color.BLACK)
		c.draw_string(font, at, charges, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f3ddb0"))


func _draw_minimap(c: Control) -> void:
	var m := world.map
	var sc := c.size.x / m.size.x
	var xf := Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2.ZERO)
	c.draw_rect(Rect2(Vector2.ZERO, c.size), m.ground.darkened(0.2))
	for l in m.lanes:
		var pts := PackedVector2Array()
		for p in l:
			pts.append(p * sc)
		c.draw_polyline(pts, m.lane_color, maxf(5.0, m.lane_width * 2.0 * sc))
	for p in m.rivers:
		c.draw_colored_polygon(xf * p, Color(0.2, 0.42, 0.55))
	for p in m.brushes:
		c.draw_colored_polygon(xf * p, m.ground.darkened(0.45))
	for r in m.walls:
		c.draw_rect(Rect2(r.position * sc, r.size * sc), m.wall_color)
	for p in m.polys:
		c.draw_colored_polygon(xf * p, m.wall_color)
	for t in 2:
		c.draw_circle(m.spawns[t] * sc, 7.0, Color(Game.TEAM_COLORS[t], 0.6))


## Unit dots, camera frame and border - drawn above the minimap's fog layer. Champions are their
## portraits in a blue (ally) or red (enemy) circle; your route is a white line (League-style).
func _draw_minimap_units(c: Control) -> void:
	var sc := c.size.x / world.map.size.x
	var lt := world.local_team
	if world.jungle != null:
		_draw_minimap_camps(c, sc)
	if world.treeline != null:
		for altar in world.treeline.altars:
			var col: Color = Game.TEAM_COLORS[int(altar.owner)] if int(altar.owner) >= 0 else Color("adbbc8")
			c.draw_arc(Vector2(altar.pos) * sc, 5.0, 0, TAU, 16, col, 2.0, true)
			if world.time < float(altar.sealed):
				c.draw_circle(Vector2(altar.pos) * sc, 2.0, col)
		if world.time >= world.treeline.relic_ready:
			c.draw_circle(world.treeline.relic_pos * sc, 3.5, Color("79e4d8"))
	for i in world.relic_positions.size():
		if world.time >= world.relic_ready[i]:
			c.draw_circle(world.relic_positions[i] * sc, 4.0, World.RELIC_COLOR)
	var me := world.local_champion
	if me != null and _path.size() > 0 and not me.dead:
		var pts := PackedVector2Array([me.global_position * sc])
		for p in _path:
			pts.append(p * sc)
		c.draw_polyline(pts, Color(0, 0, 0, 0.55), 3.5, true)
		c.draw_polyline(pts, Color(1, 1, 1, 0.9), 1.6, true)
		c.draw_circle(pts[pts.size() - 1], 2.5, Color.WHITE)
	# Hovering an ability icon shows its range on the minimap too.
	var hr: float = world.hover_range()
	if me != null and hr > 0.0:
		c.draw_arc(me.global_position * sc, hr * sc, 0, TAU, 48, Color(0.45, 0.82, 1.0, 0.85), 1.5, true)
	for f in Kits.minimap_overlays():
		if f is Callable and f.is_valid():
			f.call(c, sc, world)
	var champs := []
	for u in world.units:
		if u.dead and not u.is_structure:
			continue
		if u is Monster and not u.epic:
			continue  # camps have their own icons
		if u.team != lt and not u.is_structure and not world.ended and not world.can_see(u, lt):
			continue
		var p: Vector2 = u.global_position * sc
		var col: Color = u.team_color()
		if u.is_structure:
			c.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.4, 0.4, 0.4) if u.dead else col)
		elif u.is_champion:
			champs.append(u)
		elif u.is_ward:
			c.draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), col.lightened(0.3))
		else:
			c.draw_circle(p, 2.0, col)
		if not u.dead and world.economy.objective_team >= 0 and world.economy.objective_value(u) > 0.0 \
				and (not u.is_structure or u.team != world.economy.objective_team):
			c.draw_arc(p, 6.5, 0, TAU, 20, Color("f0c45d"), 2.0, true)
	# Your champion on top of everyone else.
	champs.sort_custom(func(a, b): return a != me and b == me)
	for u in champs:
		var ring := Color(1.0, 0.86, 0.35) if u == me else side_color(u.team)
		draw_portrait(c, u.global_position * sc, 8.5, u.def, ring)
	var vs := get_viewport().get_visible_rect().size / world.camera.zoom
	c.draw_rect(Rect2((world.camera.get_screen_center_position() - vs * 0.5) * sc, vs * sc), Color(1, 1, 1, 0.7), false, 1.0)
	c.draw_rect(Rect2(Vector2.ONE, c.size - Vector2(2, 2)), UiKit.GOLD.darkened(0.25), false, 2.0)
	_draw_minimap_pings(c, sc)


## The local champion's route for the minimap: recomputed when its destination changes (or every
## half second), trimmed as it walks.
func _update_path(delta: float, ch: Champion) -> void:
	var goal: Vector2 = ch.nav_target if ch != null and not ch.dead and not world.ended else Vector2.INF
	if not goal.is_finite():
		_path = PackedVector2Array()
		_path_goal = Vector2.INF
		return
	_path_t -= delta
	if not _path_goal.is_finite() or _path_goal.distance_to(goal) > 60.0 or _path_t <= 0.0:
		_path_goal = goal
		_path_t = 0.5
		_path = world.map.find_path(ch.global_position, goal)
	while _path.size() > 1 and ch.global_position.distance_to(_path[0]) < 60.0:
		_path.remove_at(0)


## Blue for your team, red for the enemy team, yellow for neutrals (colorblind palette if enabled).
func side_color(team: int) -> Color:
	var cb: bool = Game.prefs.colorblind_mode
	if team > 1:
		return Unit.COLORBLIND_NEUTRAL if cb else Color(0.95, 0.8, 0.3)
	if team == world.local_team:
		return Unit.COLORBLIND_ALLY if cb else ALLY_RING
	return Unit.COLORBLIND_ENEMY if cb else ENEMY_RING


## A champion's round portrait: its portrait image, else the front of its idle sprite, else its
## initials on its color - inside a `ring` colored circle.
static func draw_portrait(ci: CanvasItem, center: Vector2, r: float, def: Dictionary, ring: Color, alpha := 1.0) -> void:
	var tex := portrait_texture(def)
	ci.draw_circle(center, r + 2.0, Color(0, 0, 0, 0.85 * alpha))
	if tex != null:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 24:
			var d := Vector2.from_angle(TAU * i / 24.0)
			pts.append(center + d * r)
			uvs.append(Vector2(0.5, 0.5) + d * 0.5)
		ci.draw_colored_polygon(pts, Color(1, 1, 1, alpha), uvs, tex)
	else:
		var col: Color = def.get("color", Color(0.5, 0.5, 0.55))
		ci.draw_circle(center, r, Color(col.darkened(0.35), alpha))
		var size := maxi(int(r * 0.95), 6)
		var initials := str(def.get("name", "?")).substr(0, 2)
		ci.draw_string(ThemeDB.fallback_font, center + Vector2(-r, size * 0.36), initials, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, size, Color(1, 1, 1, alpha))
	ci.draw_arc(center, r + 0.5, 0.0, TAU, 32, Color(ring, alpha), maxf(2.0, r * 0.18), true)


## Cached portrait texture of a character (see draw_portrait), or null.
static func portrait_texture(def: Dictionary) -> Texture2D:
	var cache = def.get("textures")
	if cache is Dictionary and cache.has("__hud_portrait"):
		return cache["__hud_portrait"]
	var tex: Texture2D = def.get("portrait")
	if tex == null and def.get("sprite") is Dictionary:
		# No portrait file: it is cut from the idle sheet. While the loader has that sheet, ask again later.
		var idle = def.sprite.get("clips", {}).get("idle")
		if idle is Array and Content.clip_busy(def.sprite, idle[0]):
			return null
		tex = _sprite_portrait(def.sprite)
	if cache is Dictionary:
		cache["__hud_portrait"] = tex
	return tex


## A square around the head of the character's front-facing idle frame.
static func _sprite_portrait(info: Dictionary) -> Texture2D:
	var clips = info.get("clips", {})
	if not (clips is Dictionary) or not clips.has("idle"):
		return null
	if not Content.load_clip_now(info, clips.idle[0]):
		return null
	var anim: String = clips.idle[0].name
	var dirs := int(info.get("dirs", 1))
	if dirs > 1:
		anim += "/%d" % posmod(roundi((PI * 0.5 - float(info.get("first_dir", 0.0))) / (TAU / dirs)), dirs)
	var frames: SpriteFrames = info.frames
	if not frames.has_animation(anim) or frames.get_frame_count(anim) == 0:
		return null
	var img := Content.frame_image(frames.get_frame_texture(anim, 0))
	if img == null or img.is_empty():
		return null
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return null
	var side := mini(used.size.x, used.size.y)
	var crop := Rect2i(used.position.x + (used.size.x - side) / 2, used.position.y, side, side)
	return ImageTexture.create_from_image(img.get_region(crop))


## Top right: K / D / A, creep score and game time; FPS (and ping when online) below.
func _draw_stats_panel(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.04, 0.05, 0.07, 0.82))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.3, 0.32, 0.38, 0.9), false, 1.0)
	var ch := world.local_champion
	var y := 26.0
	var x := 12.0
	var text_col := Color(0.95, 0.95, 0.97)
	if ch != null:
		_icon_swords(c, Vector2(x + 8, y - 6), 8.0, Color(0.85, 0.86, 0.92))
		var kda := "%d / %d / %d" % [ch.kills, ch.deaths, ch.assists]
		c.draw_string(font, Vector2(x + 21, y), kda, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, text_col)
		x += 21.0 + font.get_string_size(kda, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 20.0
		_icon_minion(c, Vector2(x + 7, y - 6), 7.0, Color(0.9, 0.78, 0.5))
		c.draw_string(font, Vector2(x + 19, y), str(ch.cs), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, text_col)
	var t := int(world.time)
	var clock := "%02d:%02d" % [t / 60, t % 60]
	var cw := font.get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_icon_clock(c, Vector2(c.size.x - 12.0 - cw - 13.0, y - 6), 7.0, Color(0.85, 0.86, 0.92))
	c.draw_string(font, Vector2(c.size.x - 12.0 - cw, y), clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, text_col)
	var info := "FPS %d" % Engine.get_frames_per_second()
	var ping := world.ping_ms()
	if ping >= 0:
		info += "     Ping %d ms" % ping
	c.draw_string(font, Vector2(0, 47), info, HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 12.0, 12, Color(0.65, 0.68, 0.75))


func _icon_swords(c: Control, at: Vector2, r: float, col: Color) -> void:
	for s in [-1.0, 1.0]:
		var a := at + Vector2(-r * s, r)
		var b := at + Vector2(r * s, -r)
		c.draw_line(a, b, col, 2.0, true)
		var guard := (b - a).normalized().orthogonal() * r * 0.35
		var g := a.lerp(b, 0.28)
		c.draw_line(g - guard, g + guard, col, 2.0, true)


func _icon_minion(c: Control, at: Vector2, r: float, col: Color) -> void:
	c.draw_circle(at, r, col.darkened(0.25))
	c.draw_rect(Rect2(at + Vector2(-r, -r * 0.15), Vector2(r * 2.0, r * 0.35)), Color(0.1, 0.1, 0.12))
	c.draw_line(at + Vector2(0, -r), at + Vector2(0, -r * 1.6), col, 2.0)


func _icon_clock(c: Control, at: Vector2, r: float, col: Color) -> void:
	c.draw_arc(at, r, 0.0, TAU, 20, col, 1.6, true)
	c.draw_line(at, at + Vector2(0, -r * 0.7), col, 1.5)
	c.draw_line(at, at + Vector2(r * 0.55, 0), col, 1.5)


## Right side: kills (killer and assist portraits, crossed swords, victim) and announcements.
func _draw_kill_feed(c: Control) -> void:
	var now := Time.get_ticks_msec()
	var y := 0.0
	for e in feed:
		var alpha := clampf(float(FEED_TIME - (now - int(e.t))) / 1000.0, 0.0, 1.0)
		if e.kind == "kill":
			_draw_kill_row(c, y, e, alpha)
		else:
			var text := str(e.text)
			var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			c.draw_rect(Rect2(c.size.x - tw - 20.0, y + 4.0, tw + 20.0, FEED_ROW - 8.0), Color(0, 0, 0, 0.5 * alpha))
			c.draw_string_outline(font, Vector2(c.size.x - tw - 10.0, y + 24.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, alpha))
			c.draw_string(font, Vector2(c.size.x - tw - 10.0, y + 24.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(e.color, alpha))
		y += FEED_ROW


func _draw_kill_row(c: Control, y: float, e: Dictionary, alpha: float) -> void:
	var victim = world.entities.get(int(e.v))
	if not (victim is Champion):
		return
	var killer = world.entities.get(int(e.k))
	var mid := y + FEED_ROW * 0.5
	var vx := c.size.x - 22.0
	var sx := vx - 36.0
	var kx := sx - 36.0
	var assists: Array = []
	for id in e.get("a", []):
		var h = world.entities.get(int(id))
		if h is Champion:
			assists.append(h)
	var left := kx - 20.0 - assists.size() * 21.0
	c.draw_rect(Rect2(left - 6.0, y + 2.0, c.size.x - left + 6.0, FEED_ROW - 4.0), Color(0, 0, 0, 0.55 * alpha))
	var kill_col := side_color(int(e.get("kt", 2)))
	if killer is Champion:
		draw_portrait(c, Vector2(kx, mid), 14.0, killer.def, side_color(killer.team), alpha)
	else:
		_draw_executor(c, Vector2(kx, mid), 14.0, str(e.get("kk", "")), kill_col, alpha)
	for i in assists.size():
		draw_portrait(c, Vector2(kx - 30.0 - i * 21.0, mid + 4.0), 8.5, assists[i].def, side_color(assists[i].team), alpha)
	_icon_swords(c, Vector2(sx, mid), 9.0, Color(kill_col.lightened(0.35), alpha))
	draw_portrait(c, Vector2(vx, mid), 14.0, victim.def, side_color(victim.team), alpha)
	c.draw_line(Vector2(vx - 10.0, mid - 10.0), Vector2(vx + 10.0, mid + 10.0), Color(0.9, 0.15, 0.1, 0.75 * alpha), 2.5, true)


## A non-champion killer in the kill feed: a turret, minion or monster badge.
func _draw_executor(c: Control, at: Vector2, r: float, kind: String, ring: Color, alpha: float) -> void:
	c.draw_circle(at, r + 2.0, Color(0, 0, 0, 0.85 * alpha))
	c.draw_circle(at, r, Color(0.22, 0.23, 0.27, alpha))
	var col := Color(0.85, 0.86, 0.9, alpha)
	match kind:
		"tower":
			c.draw_rect(Rect2(at + Vector2(-r * 0.35, -r * 0.55), Vector2(r * 0.7, r * 1.1)), col)
			c.draw_rect(Rect2(at + Vector2(-r * 0.55, -r * 0.7), Vector2(r * 1.1, r * 0.3)), col)
		"minion":
			_icon_minion(c, at + Vector2(0, r * 0.15), r * 0.55, col)
		_:
			c.draw_circle(at + Vector2(0, -r * 0.1), r * 0.5, col)
			c.draw_circle(at + Vector2(-r * 0.2, -r * 0.15), r * 0.13, Color(0.1, 0.1, 0.12, alpha))
			c.draw_circle(at + Vector2(r * 0.2, -r * 0.15), r * 0.13, Color(0.1, 0.1, 0.12, alpha))
	c.draw_arc(at, r + 0.5, 0.0, TAU, 32, Color(ring, alpha), 2.5, true)


## Your keystone rune on the portrait: its cooldown and stacks (e.g. Conqueror, Lethal Tempo).
func _draw_keystone(c: Control, at: Vector2, r: float, ch: Champion) -> void:
	var id := ch.rune_keystone
	var col := Runes.tree_color(id)
	c.draw_circle(at, r + 2.0, Color(0.03, 0.03, 0.05, 0.95))
	c.draw_texture_rect(RunePageEditor.icon(id, col), Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2), false)
	if ch.rune_ks_cd > 0.0:
		var frac := clampf(ch.rune_ks_cd / maxf(ch.rune_ks_cd_total, 0.01), 0.0, 1.0)
		var pts := PackedVector2Array([at])
		for i in 25:
			pts.append(at + Vector2.from_angle(-PI / 2.0 - TAU * frac * i / 24.0) * r)
		c.draw_colored_polygon(pts, Color(0, 0, 0, 0.65))
	c.draw_arc(at, r, 0.0, TAU, 28, col if ch.rune_ks_cd <= 0.0 else col.darkened(0.4), 2.0, true)
	if ch.rune_ks_stacks > 0:
		var s := str(ch.rune_ks_stacks)
		c.draw_string_outline(font, at + Vector2(r - 4.0, r + 2.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color.BLACK)
		c.draw_string(font, at + Vector2(r - 4.0, r + 2.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.95, 0.7))


const CAMP_COLORS := {"blue": Color(0.3, 0.55, 1.0), "red": Color(1.0, 0.4, 0.25), "scuttle": Color(0.45, 0.85, 0.9),
	"baron": Color(0.7, 0.4, 1.0), "vilemaw": Color("b09be3"), "treeline_wolves": Color("a0acc4"),
	"treeline_wraiths": Color("70b4c8"), "treeline_golems": Color("86a69e")}


## Jungle camp icons: coloured while up, grey with the respawn countdown while down.
func _draw_minimap_camps(c: Control, sc: float) -> void:
	var jg := world.jungle
	for i in jg.camps.size():
		var cp: Dictionary = jg.camps[i]
		if is_inf(float(cp.next)):
			continue
		var p: Vector2 = cp.pos * sc
		var epic: bool = cp.def.get("epic", false)
		var r := 6.0 if epic else 4.0
		var wait := jg.respawn_in(i)
		var col: Color = CAMP_COLORS.get(cp.kind, Color(0.95, 0.82, 0.35))
		if cp.kind == "dragon":
			col = DRAKE_COLORS.get(jg.next_drake, col) if not jg.elder_time() else Color(0.8, 0.75, 1.0)
		if float(cp.next) >= 0.0:
			c.draw_circle(p, r, Color(0.15, 0.15, 0.17, 0.85))
			c.draw_arc(p, r, 0, TAU, 12, Color(col, 0.5), 1.5)
			if wait < 600.0 or epic:
				var seconds := ceili(wait)
				var txt := str(seconds) if seconds < 100 else clock_text(seconds)
				c.draw_string_outline(font, p + Vector2(-20, -r - 2), txt, HORIZONTAL_ALIGNMENT_CENTER, 40, 10, 3, Color.BLACK)
				c.draw_string(font, p + Vector2(-20, -r - 2), txt, HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.9, 0.9, 0.9))
		elif cp.kind != "scuttle":
			c.draw_circle(p, r + 1.5, Color.BLACK)
			c.draw_circle(p, r, col)


func _minimap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			world.send_command("move", [_minimap_to_world(event.position)])
		elif event.button_index == MOUSE_BUTTON_LEFT:
			minimap_dragging = event.pressed
			if minimap_dragging:
				world.camera.global_position = _minimap_to_world(event.position)
				world.camera.reset_smoothing()
	elif event is InputEventMouseMotion and minimap_dragging:
		world.camera.global_position = _minimap_to_world(event.position)
		world.camera.reset_smoothing()


func _minimap_to_world(point: Vector2) -> Vector2:
	return (point / minimap.size).clamp(Vector2.ZERO, Vector2.ONE) * world.map.size


func _draw_scores(c: Scoreboard) -> void:
	c.item_cells.clear()
	c.rune_cells.clear()
	c.tooltip_text = "Hover runes or items for details. Mouse wheel scrolls the roster. M mutes pings/emotes; X unmutes."
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.05, 0.06, 0.08, 0.98))
	c.draw_set_transform(Vector2(0, -c.scroll_offset))
	_score_boxes = []
	var y := 44.0
	if world.economy.objective_team >= 0:
		c.draw_string(font, Vector2(24, 20), "%s objective bounties active (+%d%%)" % [
			Game.TEAM_NAMES[world.economy.objective_team], roundi((world.economy.objective_multiplier - 1.0) * 100.0)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f0c45d"))
	elif world.economy.pending_team >= 0:
		c.draw_string(font, Vector2(24, 20), "%s objective bounties activating" % Game.TEAM_NAMES[world.economy.pending_team],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f0c45d"))
	for t in 2:
		c.draw_string(font, Vector2(24, y), "%s team  -  %d kills" % [Game.TEAM_NAMES[t], world.kills[t]], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Game.TEAM_COLORS[t])
		y += 34.0
		for ch in world.champions.values():
			if ch.team != t:
				continue
			var line := "%s - %s   Lv %d   %d / %d / %d   %d CS" % [ch.player_name, ch.display_name, ch.level, ch.kills, ch.deaths, ch.assists, ch.cs]
			var long_name := 0.0
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > 420.0:
				# A champion name too long for the row gets a row of its own, always written in full.
				line = "%s   Lv %d   %d / %d / %d   %d CS" % [ch.player_name, ch.level, ch.kills, ch.deaths, ch.assists, ch.cs]
				var fs := 16
				while fs > 9 and font.get_string_size(ch.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 425.0:
					fs -= 1
				c.draw_string(font, Vector2(40, y + 20), ch.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ch.color.lightened(0.3))
				long_name = 18.0
			c.draw_string(font, Vector2(40, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			if ch != world.local_champion:
				var mute_rect := Rect2(434, y - 22, 28, 26)
				var muted := world.muted_peers.has(ch.peer)
				c.draw_rect(mute_rect, Color("3c2530") if muted else Color("233643"))
				c.draw_string(font, mute_rect.position + Vector2(0, 18), "X" if muted else "M",
					HORIZONTAL_ALIGNMENT_CENTER, mute_rect.size.x, 14, Color("fff1ad"))
				_score_boxes.append([mute_rect, "mute", [ch.peer]])
			if ch.shutdown_gold > 0.0:
				c.draw_string(font, Vector2(40, y + long_name + 16), "+%dg shutdown" % roundi(ch.shutdown_gold),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f0c45d"))
				long_name += 14.0
			for i in 6:
				var it = ch.item_def(i)
				var r := Rect2(470 + i * 36, y - 22, 32, 32)
				if it != null:
					ItemUI.draw_icon(c, r, it)
					c.item_cells.append({"rect": r, "id": it.id})
				else:
					c.draw_rect(r, Color(0.2, 0.21, 0.25), false, 1.0)
			# Summoner spells (cooldowns only for your team, like LoL).
			for i in ch.summoners.size():
				var sp = ch.summoner_def(i)
				if sp == null:
					continue
				var sr := Rect2(692 + i * 26, y - 19, 24, 24)
				c.draw_rect(sr, Color(sp.color).darkened(0.55))
				if sp.glyph != "":
					ItemGlyphs.draw(c, sr.grow(-2), {"id": "summoner:" + sp.id, "glyph": sp.glyph, "color": Color(sp.color).lightened(0.25)})
				else:
					c.draw_string(font, Vector2(sr.position.x, sr.position.y + 16), sp.short, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 10)
				if ch.team == world.local_team and ch.sum_cd[i] > 0.0:
					c.draw_rect(sr, Color(0, 0, 0, 0.6))
					c.draw_string(font, Vector2(sr.position.x, sr.position.y + 16), str(ceili(ch.sum_cd[i])), HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 10, Color(1, 0.9, 0.6))
				c.draw_rect(sr, Color(sp.color), false, 1.0)
			if Runes.valid(ch.rune_page):
				var entries := Runes.page_entries(ch.rune_page)
				for i in entries.size():
					var entry: Dictionary = entries[i]
					var rect := Rect2(40 + i * 26, y + long_name + 8, 24, 24)
					c.draw_rect(rect, Color("08121d"))
					c.draw_texture_rect(RunePageEditor.icon(entry.id, entry.color), rect.grow(-2), false)
					c.draw_rect(rect, entry.color, false, 2.0 if i == 0 else 1.0)
					c.rune_cells.append({"rect": rect, "tooltip": entry.tooltip, "peer": ch.peer, "id": entry.id})
			y += 66.0 + long_name
			y = _draw_kit_rows(c, ch, y)
		y += 20.0
	_draw_jungle_timers(c)
	c.content_height = maxf(y, 100.0 + (world.jungle.camps.size() * 24.0 if world.jungle != null else 0.0))
	c.scroll_offset = minf(c.scroll_offset, maxf(c.content_height - c.size.y, 0.0))
	c.draw_set_transform(Vector2.ZERO)
	if c.content_height > c.size.y:
		var track := Rect2(c.size.x - 8, 12, 4, c.size.y - 24)
		var thumb_height := maxf(28.0, track.size.y * c.size.y / c.content_height)
		var fraction := c.scroll_offset / (c.content_height - c.size.y)
		c.draw_rect(track, Color("263746"))
		c.draw_rect(Rect2(track.position + Vector2(0, fraction * (track.size.y - thumb_height)),
			Vector2(track.size.x, thumb_height)), Color("cfb373"))


## Jungle timers on the scoreboard (hold Tab): every camp's respawn; click one to ping its timer to your team.
func _draw_jungle_timers(c: Scoreboard) -> void:
	var jg := world.jungle
	if jg == null:
		return
	var x := c.size.x - 250.0
	var y := 44.0
	c.draw_string(font, Vector2(x, y), "JUNGLE TIMERS (click to ping)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.6, 1.0, 0.7))
	y += 26.0
	for i in jg.camps.size():
		var cp: Dictionary = jg.camps[i]
		var name := camp_name(i)
		var spawn_at := float(cp.next)
		var up := spawn_at < 0.0
		var unscheduled := is_inf(spawn_at)
		var spawn_clock := "" if up or unscheduled else clock_text(spawn_at)
		var txt := "up" if up else ("waiting" if unscheduled else "spawns %s" % spawn_clock)
		var col: Color = CAMP_COLORS.get(cp.kind, Color(0.95, 0.82, 0.35))
		var r := Rect2(x - 4, y - 16, 246, 22)
		c.draw_rect(r, Color(1, 1, 1, 0.04))
		c.draw_string(font, Vector2(x, y), name, HORIZONTAL_ALIGNMENT_LEFT, 150, 14, col.lightened(0.2))
		c.draw_string(font, Vector2(x + 150, y), txt, HORIZONTAL_ALIGNMENT_LEFT, 92, 14, Color(0.9, 0.9, 0.9) if not up else Color(0.6, 1.0, 0.6))
		var ping_text := "%s is up" % name if up else ("%s has no scheduled spawn" % name if unscheduled else "%s spawns at %s" % [name, spawn_clock])
		_score_boxes.append([r, "ping", ["timer", cp.pos, ping_text]])
		y += 24.0


func camp_name(i: int) -> String:
	var cp: Dictionary = world.jungle.camps[i]
	var n := str(cp.def.get("name", str(cp.kind).capitalize()))
	if cp.def.get("epic", false) or cp.kind == "scuttle":
		return n
	return "%s (%s)" % [n, "ours" if int(cp.side) == world.local_team else "theirs"]


static func clock_text(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
func _update_inspection() -> void:
	var u := inspected_unit
	if not is_instance_valid(u) or u.dead or not world.can_see(u, world.local_team):
		inspected_unit = null
		inspect_panel.hide()
		inspect_statuses.hide()
		return
	inspect_statuses.update_unit(u)
	var name_line := u.display_name
	if u is Champion:
		name_line += "  Lv %d" % u.level
	inspect_label.text = "%s\nAD %.0f   Armor %.0f   MR %.0f\nMove %.0f   Range %.0f" % [
		name_line, u.stats.attack_damage, u.stats.armor, u.stats.magic_resist, u.stats.move_speed, u.stats.attack_range]
	inspect_portrait.texture = UiKit.placeholder(u.def) if u is Champion else UiKit.symbol_icon(
		"tower" if u.is_structure else ("skull" if u is Monster else "shield"), u.color, true)
	inspect_hp.max_value = maxf(u.stats.max_hp, 1.0)
	inspect_hp.value = u.hp
	inspect_hp_text.text = "%.0f / %.0f HP" % [u.hp, u.stats.max_hp]
	inspect_mana.visible = u.stats.max_mana > 0.0
	inspect_mana.max_value = maxf(u.stats.max_mana, 1.0)
	inspect_mana.value = u.mana
	inspect_mana_text.text = "%.0f / %.0f" % [u.mana, u.stats.max_mana]
	inspect_panel.show()


func _inspect_bar(parent: Control, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 20
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UiKit.panel_style(Color("020811"), Color("526571")))
	bar.add_theme_stylebox_override("fill", UiKit.panel_style(color, color.lightened(0.2)))
	parent.add_child(bar)
	return bar


func _update_purchase_hint(ch: Champion) -> void:
	if world.time < _purchase_at:
		return
	_purchase_at = world.time + 0.5
	_purchase_text = "Build complete"
	var plan: Array = ch.build if not ch.build.is_empty() else ch.bot_plan
	if plan.is_empty():
		var pages := Champion.curated_builds(ch.def)
		var selected: String = str(Game.prefs.preferred_builds.get(ch.char_id, ""))
		plan = pages[selected] if pages.has(selected) else Champion.recommended_build(ch.def)
	if not ch._dyn_goal.is_empty():
		plan = [ch._dyn_goal]
	for id in plan:
		if not Game.items.has(id) or ch.has_item(id) or ch.built_into(id) or ch._built.has(id):
			continue
		var remaining := maxi(ceili(float(ch.price_for(id).cost) - ch.gold), 0)
		_purchase_text = "Next +%dg" % remaining if remaining > 0 else "Next: funded"
		return


func _update_world_status_hover() -> void:
	status_tooltip.hide()
	if shop_open():
		return
	var mouse := world.get_global_mouse_position()
	for u in world.entities.values():
		if not u is Unit or u.dead or not world.can_see(u, world.local_team) or not is_instance_valid(u.overlay):
			continue
		var local: Vector2 = u.overlay.to_local(mouse)
		if local.x < -u.bar_width() * 0.5 or local.x > u.bar_width() * 0.5 + 20.0 or local.y > u.icon_y(u.bar_top()):
			continue
		var rows: Array = u.status_rows()
		for i in rows.size():
			if u.status_rect(i).has_point(local):
				status_tooltip_label.text = StatusIcons.tooltip(rows[i], world.time)
				status_tooltip.show()
				var screen := get_viewport().get_visible_rect().size
				var size := status_tooltip.get_combined_minimum_size()
				status_tooltip.position = (get_viewport().get_mouse_position() + Vector2(16, 18)).clamp(Vector2.ZERO, (screen - size).max(Vector2.ZERO))
				return
