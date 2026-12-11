class_name UiKit
extends RefCounted
## Tiny helpers for building UI in code.

static var _theme: Theme
static var _loadout_theme: Theme


static func loadout_theme() -> Theme:
	if _loadout_theme == null:
		_loadout_theme = Theme.new()
		_loadout_theme.default_font_size = 16
		for type in ["Button", "OptionButton"]:
			for pair in [["normal", "101d29", "52616b"], ["hover", "1c3446", "bfa469"],
					["pressed", "244658", "e3c488"], ["disabled", "121a22", "303b45"]]:
				var box := panel_style(Color(pair[1]), Color(pair[2]))
				_loadout_theme.set_stylebox(pair[0], type, box)
			_loadout_theme.set_color("font_color", type, Color("eee6d5"))
			_loadout_theme.set_color("font_disabled_color", type, Color("6e7985"))
		_loadout_theme.set_stylebox("panel", "PanelContainer", panel_style(Color("0b1722"), Color("52616b")))
		_loadout_theme.set_stylebox("normal", "LineEdit", panel_style(Color("101d29"), Color("52616b")))
		_loadout_theme.set_stylebox("panel", "PopupMenu", panel_style(Color("101d29"), Color("bfa469")))
		_loadout_theme.set_color("font_color", "Label", Color("d9e1e8"))
	return _loadout_theme


static func panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font_size = 18
	return _theme


static func row(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	return h


static func label(parent: Node, text: String, min_w := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(min_w, 0)
	parent.add_child(l)
	return l


static func button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


static func placeholder(def: Dictionary) -> Texture2D:
	if def.get("portrait") != null:
		return def.portrait
	if def.textures.has("__placeholder"):
		return def.textures["__placeholder"]
	var sprite := Content.sprite_portrait(def)
	if sprite != null:
		def.textures["__placeholder"] = sprite
		return sprite
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(def.color.darkened(0.25))
	img.fill_rect(Rect2i(8, 8, 48, 48), def.color)
	var tex := ImageTexture.create_from_image(img)
	def.textures["__placeholder"] = tex
	return tex
