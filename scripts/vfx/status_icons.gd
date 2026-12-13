class_name StatusIcons
extends RefCounted
## Tiny vector glyphs for status effects, drawn above health bars.

const DESCRIPTIONS := {
	"stun": "Cannot move, attack or cast.", "sleep": "Cannot act until awakened.", "drowsy": "Becoming sleepy.",
	"root": "Cannot move or use movement abilities.", "silence": "Cannot cast abilities.", "slow": "Movement speed is reduced.",
	"dot": "Taking damage over time.", "hot": "Restoring health over time.", "buff": "Beneficial stat or combat effect.",
	"debuff": "Harmful stat or combat effect.", "invulnerable": "Cannot take damage.", "invuln": "Cannot take damage.",
	"stasis": "Untargetable and invulnerable; cannot act.", "airborne": "Knocked into the air; cannot act.",
	"shield": "Absorbs incoming damage.", "bond": "Healing must clear this Bond of Life first.",
	"stealth": "Hidden unless revealed.", "unstoppable": "Immune to interrupting crowd control.",
	"spellshield": "Blocks the next hostile spell.", "guard": "Reduces incoming damage.", "haste": "Movement speed is increased."
}


static func texture_for(row: Dictionary) -> Texture2D:
	var d: Dictionary = Game.characters.get(row.get("icon_character", ""), {})
	var key := str(row.get("icon_key", ""))
	if key.is_empty() or d.is_empty():
		return null
	return Content.texture(d, key)


static func draw_entry(n: CanvasItem, rect: Rect2, row: Dictionary, now: float) -> void:
	var kind := str(row.get("kind", "buff"))
	n.draw_rect(rect, Color("101c29"))
	var texture := texture_for(row)
	if texture != null:
		n.draw_texture_rect(texture, rect.grow(-1), false)
	else:
		var symbols := {"stun": "star", "root": "chain", "silence": "eye", "slow": "dash",
			"dot": "flame", "hot": "heal", "buff": "star", "debuff": "skull", "shield": "shield",
			"spellshield": "shield", "guard": "shield", "airborne": "dash", "bond": "chain",
			"invulnerable": "shield", "stasis": "shield", "stealth": "eye", "unstoppable": "axe"}
		var label := str(row.get("name", "")).to_lower()
		var symbol: String = symbols.get(kind, "orb")
		if "bone plating" in label: symbol = "shield"
		elif "demolish" in label: symbol = "hammer"
		elif "press the attack" in label: symbol = "three"
		elif "thunder" in label or "lightning" in label: symbol = "bolt"
		elif "crushing wrath" in label or "vilemaw" in label: symbol = "skull"
		elif "ghost relic" in label: symbol = "heal"
		var color := Color("83cae0") if kind in ["shield", "slow", "airborne", "guard"] else Color("e0ba77")
		if kind in ["debuff", "dot", "stun", "silence"]: color = Color("e9949e")
		n.draw_texture_rect(UiKit.symbol_icon(symbol, color), rect.grow(-1), false)
	n.draw_rect(rect, Color("c45c72") if kind in ["debuff", "dot", "stun", "root", "silence", "airborne", "slow"] else Color("b4a37c"), false, 1.0)
	var stacks := int(row.get("stacks", 0))
	if stacks > 1:
		var at := Vector2(rect.end.x - 10, rect.position.y + 10)
		n.draw_string_outline(ThemeDB.fallback_font, at, str(stacks), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color.BLACK)
		n.draw_string(ThemeDB.fallback_font, at, str(stacks), HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	var end := float(row.get("expires_at", -1.0))
	if rect.size.x >= 26.0 and end > now:
		var remaining := ceili(end - now)
		var text := "%dm" % ceili(float(remaining) / 60.0) if remaining >= 100 else str(remaining)
		var at := Vector2(rect.position.x + 2, rect.end.y - 2)
		n.draw_string_outline(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color.BLACK)
		n.draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)


static func tooltip(row: Dictionary, now: float) -> String:
	var text := str(row.get("name", "Status effect")) + "\n" + str(row.get("description", DESCRIPTIONS.get(row.get("kind"), "Active combat effect.")))
	if int(row.get("stacks", 0)) > 1:
		text += "\n%d stacks" % int(row.stacks)
	var end := float(row.get("expires_at", -1.0))
	if end >= 0.0:
		text += "\n%.1f seconds remaining" % maxf(0.0, end - now)
	elif row.has("flag"):
		text += "\nActive"
	else:
		text += "\nPermanent"
	return text


static func draw(n: CanvasItem, c: Vector2, kind: String) -> void:
	n.draw_circle(c, 7.5, Color(0.05, 0.05, 0.08, 0.85))
	match kind:
		"stun":
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(c + Vector2.from_angle(i * TAU / 8.0 - PI / 2.0) * (6.0 if i % 2 == 0 else 2.4))
			n.draw_colored_polygon(pts, Color(1.0, 0.88, 0.25))
		"sleep":
			# a small "z" with a smaller one above it
			var zc := Color(0.75, 0.8, 1.0)
			n.draw_polyline(PackedVector2Array([c + Vector2(-4, -1), c + Vector2(1, -1), c + Vector2(-4, 4), c + Vector2(1, 4)]), zc, 1.6)
			n.draw_polyline(PackedVector2Array([c + Vector2(1, -5), c + Vector2(4.5, -5), c + Vector2(1, -2), c + Vector2(4.5, -2)]), zc, 1.2)
		"drowsy":
			# a drooping eyelid
			n.draw_arc(c + Vector2(0, -1), 4.5, 0.15, PI - 0.15, 10, Color(0.7, 0.75, 1.0), 1.8)
			n.draw_line(c + Vector2(-4.5, -1), c + Vector2(4.5, -1), Color(0.7, 0.75, 1.0), 1.4)
		"root":
			n.draw_arc(c, 4.5, 0, TAU, 12, Color(0.45, 0.85, 0.3), 2.0)
			n.draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), Color(0.45, 0.85, 0.3), 2.0)
		"silence":
			n.draw_arc(c, 4.5, 0, TAU, 12, Color(0.8, 0.55, 1.0), 2.0)
			n.draw_line(c + Vector2(-3.5, 3.5), c + Vector2(3.5, -3.5), Color(0.8, 0.55, 1.0), 2.0)
		"slow":
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -3), c + Vector2(5, -3), c + Vector2(0, 5)]), Color(0.45, 0.72, 1.0))
		"dot":
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(4, 1), c + Vector2(-4, 1)]), Color(1.0, 0.55, 0.15))
			n.draw_circle(c + Vector2(0, 2), 4.0, Color(1.0, 0.45, 0.12))
			n.draw_circle(c + Vector2(0, 2.5), 2.0, Color(1.0, 0.85, 0.3))
		"hot":
			n.draw_rect(Rect2(c + Vector2(-1.5, -5), Vector2(3, 10)), Color(0.45, 1.0, 0.45))
			n.draw_rect(Rect2(c + Vector2(-5, -1.5), Vector2(10, 3)), Color(0.45, 1.0, 0.45))
		"buff":
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, 3), c + Vector2(5, 3), c + Vector2(0, -5)]), Color(0.75, 1.0, 0.35))
		"debuff":
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -3), c + Vector2(5, -3), c + Vector2(0, 5)]), Color(1.0, 0.35, 0.55))
		"invuln", "invulnerable", "unstoppable", "stasis":
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 0), c + Vector2(0, 6), c + Vector2(-5, 0)]), Color(1.0, 0.85, 0.25))
		"shield":
			n.draw_circle(c, 4.5, Color(0.75, 0.88, 1.0, 0.6))
			n.draw_arc(c, 4.5, 0, TAU, 12, Color(0.95, 0.97, 1.0), 1.5)
		"bond":
			n.draw_arc(c + Vector2(-2, 0), 3.2, 0, TAU, 10, Unit.BOND_COLOR.lightened(0.2), 1.8)
			n.draw_arc(c + Vector2(2, 0), 3.2, 0, TAU, 10, Unit.BOND_COLOR.lightened(0.2), 1.8)
		"airborne":
			n.draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(0, -5), c + Vector2(5, 0)]), Color("f3bf71"), 2.0)
			n.draw_line(c + Vector2(0, -4), c + Vector2(0, 5), Color("f3bf71"), 2.0)
		_:
			if kind.begins_with("drake_") or kind.begins_with("dragon_soul_"):
				var colors := {"infernal": Color("f56b35"), "mountain": Color("c6a879"), "ocean": Color("49c9c0"),
					"cloud": Color("dde8f5"), "hextech": Color("68aeff"), "chemtech": Color("a4dc49")}
				var element := kind.trim_prefix("drake_").trim_prefix("dragon_soul_")
				var color: Color = colors.get(element, Color("b5d2ef"))
				n.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, -1), c + Vector2(3, 5),
					c + Vector2(0, 2), c + Vector2(-3, 5), c + Vector2(-5, -1)]), color)
				if kind.begins_with("dragon_soul_"):
					n.draw_arc(c, 6.5, 0, TAU, 24, color, 1.0)
			elif kind in ["hand_of_baron", "eye_of_the_herald", "herald_recall", "touch_of_the_void"]:
				n.draw_arc(c, 5, 0, TAU, 16, Color("c787f0"), 2.0)
				n.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, 0), c + Vector2(0, -3), c + Vector2(4, 0), c + Vector2(0, 3)]), Color("e0b0ff"))
			else:
				n.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]), Color("b9ddee"))
				n.draw_circle(c, 1.5, Color("203349"))
