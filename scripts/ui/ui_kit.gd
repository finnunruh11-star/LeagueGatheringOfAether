class_name UiKit
extends RefCounted
## Tiny helpers for building UI in code.

static var _loadout_theme: Theme
static var _ability_icons := {}

const GOLD := Color("c8aa6e")
const INK := Color("07131c")
const EDGE := Color("46515a")
const TEXT := Color("e8dfc8")
const SYMBOLS := {
	"blade": "M18 46L45 13L51 15L49 22L23 49ZM14 37L28 51M12 52L19 45",
	"axe": "M17 52L42 15M29 19Q39 9 51 16L50 34Q39 33 29 25M12 48L21 54",
	"shield": "M32 10L50 18L47 39Q43 49 32 55Q21 49 17 39L14 18ZM32 18V44M22 29H42",
	"bolt": "M37 8L18 34H30L26 55L48 26H35Z",
	"orb": "M17 32A15 15 0 1 0 47 32A15 15 0 1 0 17 32M11 21Q32 10 53 43M12 43Q29 54 53 19",
	"dash": "M12 25H35V16L53 32L35 48V39H12M8 18H22M8 46H22",
	"heal": "M25 13H39V25H51V39H39V51H25V39H13V25H25Z",
	"flame": "M32 9Q36 24 45 24Q57 43 36 54Q14 57 13 39Q13 25 24 20Q19 35 30 34Q39 29 32 9ZM32 34Q19 46 32 51Q45 45 32 34",
	"skull": "M18 37Q7 15 27 11Q49 5 53 26Q54 34 45 39V49H20ZM22 49V55M30 49V55M38 49V55M22 26L28 32L19 32ZM41 26L46 32H36ZM32 36L28 41H36Z",
	"eye": "M8 32Q31 7 56 32Q33 57 8 32ZM24 32A8 8 0 1 0 40 32A8 8 0 1 0 24 32",
	"bow": "M20 10Q55 32 20 54L28 32ZM11 32H52M43 24L53 32L43 40",
	"leaf": "M14 48Q6 19 49 12Q58 49 14 48ZM14 48L44 19M24 35L23 25M32 29L43 30",
	"star": "M32 8L37 24L55 32L37 38L32 56L26 38L9 32L26 25ZM14 12L18 16M48 48L52 52",
	"grasp": "M16 48L12 31Q12 25 17 28L23 34V13Q23 7 27 13V29V10Q31 4 33 10V29V13Q37 8 39 14V30V20Q43 14 45 21V41L39 53H21Z",
	"three": "M13 48L20 16L26 13L22 44ZM27 49L35 10L41 9L37 45ZM42 47L49 20L55 19L52 43Z",
	"tree": "M32 9L15 29H23L11 42H27V55H37V42H53L41 29H49ZM32 19V39",
	"heart": "M32 52Q7 38 11 23Q15 9 32 21Q49 9 53 23Q57 38 32 52Z",
	"chain": "M19 34L12 41Q7 52 19 55Q25 55 32 44L36 38M30 27L37 16Q44 6 52 15Q58 22 47 32L41 38M23 42L42 23",
	"book": "M10 15Q21 9 32 17Q43 9 54 15V49Q43 43 32 50Q21 43 10 49ZM32 18V49M16 22L26 24M16 30L26 32M38 24L48 22M38 32L48 30",
	"hammer": "M16 51L35 25M21 16L32 8L52 23L42 36L24 24ZM13 47L21 54",
}

class Backdrop extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([Color("101f2c"), Color("102632"), Color("030a11"), Color("050e17")]))
		var center := size * Vector2(0.62, 0.42)
		draw_texture_rect(Vfx.glow(), Rect2(center - Vector2(420, 420), Vector2(840, 840)), false, Color("46b8c514"))
		for i in 3:
			draw_arc(center, 230.0 + i * 90.0, -PI * 0.82, PI * 0.48, 80, Color("c8aa6e0d"), 1.0, true)
		draw_line(Vector2(20, 12), Vector2(size.x - 20, 12), Color("756445"), 1.0)
		draw_line(Vector2(20, size.y - 12), Vector2(size.x - 20, size.y - 12), Color("756445"), 1.0)


static func loadout_theme() -> Theme:
	if _loadout_theme == null:
		_loadout_theme = Theme.new()
		_loadout_theme.default_font_size = 16
		for type in ["Button", "OptionButton"]:
			for pair in [["normal", "10212b", "62583e"], ["hover", "19343e", "dfc28a"],
					["pressed", "254550", "f0dfad"], ["disabled", "0b171e", "344048"], ["focus", "102a35", "72c9d6"]]:
				var box := panel_style(Color(pair[1]), Color(pair[2]))
				_loadout_theme.set_stylebox(pair[0], type, box)
			_loadout_theme.set_color("font_color", type, TEXT)
			_loadout_theme.set_color("font_hover_color", type, Color("fff2d3"))
			_loadout_theme.set_color("font_disabled_color", type, Color("849099"))
		_loadout_theme.set_stylebox("panel", "PanelContainer", panel_style(INK, EDGE))
		_loadout_theme.set_stylebox("normal", "LineEdit", panel_style(Color("091923"), EDGE))
		_loadout_theme.set_stylebox("focus", "LineEdit", panel_style(Color("0c202b"), GOLD))
		_loadout_theme.set_stylebox("panel", "PopupMenu", panel_style(INK, GOLD))
		_loadout_theme.set_stylebox("panel", "PopupPanel", panel_style(INK, GOLD))
		_loadout_theme.set_stylebox("panel", "TooltipPanel", panel_style(INK, GOLD))
		_loadout_theme.set_color("font_color", "Label", TEXT)
		_loadout_theme.set_color("font_color", "LineEdit", TEXT)
		_loadout_theme.set_color("default_color", "RichTextLabel", Color("cfdae0"))
		_loadout_theme.set_color("font_color", "TooltipLabel", TEXT)
		_loadout_theme.set_constant("outline_size", "TooltipLabel", 0)
		for type in ["HScrollBar", "VScrollBar"]:
			for state in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
				var box := panel_style(Color("09131a") if state == "scroll" else Color("76674d"), Color("09131a"))
				box.content_margin_left = 3
				box.content_margin_right = 3
				box.content_margin_top = 3
				box.content_margin_bottom = 3
				_loadout_theme.set_stylebox(state, type, box)
	return _loadout_theme


static func panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


static func theme() -> Theme:
	return loadout_theme()


static func skin_window(window: Window) -> void:
	window.theme = loadout_theme().duplicate()
	window.theme.set_stylebox("panel", "AcceptDialog", panel_style(INK, GOLD))
	window.theme.set_stylebox("panel", "ConfirmationDialog", panel_style(INK, GOLD))
	window.transparent_bg = true
	window.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	var frame := panel_style(INK, GOLD)
	frame.expand_margin_top = 26
	window.theme.set_stylebox("embedded_border", "Window", frame)
	window.theme.set_stylebox("embedded_unfocused_border", "Window", frame)
	window.theme.set_color("title_color", "Window", TEXT)
	window.theme.set_color("title_unfocused_color", "Window", GOLD)
	var background := Panel.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.add_theme_stylebox_override("panel", panel_style(INK, GOLD))
	window.add_child(background)
	window.move_child(background, 0)


static func symbol_icon(symbol: String, color: Color, round_icon := false) -> Texture2D:
	var key := symbol + color.to_html() + str(round_icon)
	if _ability_icons.has(key):
		return _ability_icons[key]
	var shape: String = SYMBOLS.get(symbol, SYMBOLS.orb)
	var tint := color.to_html(false)
	var plate := '<circle cx="32" cy="32" r="30" fill="url(#bg)" stroke="#%s"/>' % tint if round_icon \
		else '<rect x="1" y="1" width="62" height="62" rx="3" fill="url(#bg)" stroke="#75664a"/>'
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><defs><radialGradient id="bg" cx="35%%" cy="25%%" r="85%%"><stop stop-color="#%s"/><stop offset=".5" stop-color="#132736"/><stop offset="1" stop-color="#040c15"/></radialGradient><linearGradient id="metal" x2=".7" y2="1"><stop stop-color="#fff3ce"/><stop offset=".5" stop-color="#%s"/><stop offset="1" stop-color="#527581"/></linearGradient></defs>%s<path d="%s" fill="none" stroke="#%s" opacity=".2" stroke-width="9" stroke-linejoin="round"/><path d="%s" fill="url(#metal)" fill-opacity=".38" stroke="url(#metal)" stroke-width="2.4" stroke-linejoin="round" stroke-linecap="round"/></svg>' % [tint, tint, plate, shape, tint, shape]
	var image := Image.new()
	var error := image.load_svg_from_string(svg, 2.0)
	if error != OK:
		push_error("Could not generate presentation icon: %s (%d)" % [symbol, error])
		return null
	var texture := ImageTexture.create_from_image(image)
	_ability_icons[key] = texture
	return texture


static func ability_icon(ability: Dictionary, color: Color, slot: String) -> Texture2D:
	var name := str(ability.get("name", "")).to_lower()
	var symbol := "orb"
	if slot == "p": symbol = "star"
	if "death" in name or "glory" in name: symbol = "skull"
	elif "shield" in name or "soul furnace" in name or _effect_type(ability.get("effects", []), ["shield", "stasis"]): symbol = "shield"
	elif "heal" in name or _effect_type(ability.get("effects", []), ["heal"]): symbol = "heal"
	elif "decimat" in name or "axe" in name: symbol = "axe"
	elif "roar" in name: symbol = "flame"
	elif "onslaught" in name or "surge" in name or Content._moves_caster(ability.get("effects", [])): symbol = "dash"
	elif "fire" in name or "flame" in name or "burn" in name: symbol = "flame"
	elif "lightning" in name or "thunder" in name or "bolt" in name: symbol = "bolt"
	elif "shot" in name or "arrow" in name or "snip" in name: symbol = "bow"
	elif "blade" in name or "slash" in name or "strike" in name: symbol = "blade"
	elif _effect_type(ability.get("effects", []), ["root", "taunt", "pull"]): symbol = "chain"
	return symbol_icon(symbol, color)


static func _effect_type(effects: Array, types: Array) -> bool:
	for effect in effects:
		if effect is Dictionary:
			if str(effect.get("type", "")) in types:
				return true
			for key in Content.NESTED_KEYS:
				if effect.get(key) is Array and _effect_type(effect[key], types):
					return true
	return false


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
	return symbol_icon("star", def.color)
