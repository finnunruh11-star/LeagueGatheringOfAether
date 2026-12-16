class_name FihKit
extends RefCounted


static func register() -> void:
	Kits.add_look("fih_waterfish", _waterfish)


static func install(_ch: Champion) -> void:
	pass


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func _waterfish(p: Projectile, n: Node2D, lit: bool) -> void:
	var now := Time.get_ticks_msec()
	if not p.look_state.has("swim_start"):
		p.look_state.swim_start = now
	var elapsed: float = (now - int(p.look_state.swim_start)) * 0.001
	var r := p.radius
	if lit:
		n.draw_texture_rect(Vfx.glow(), Rect2(-r * 3.0, -r * 1.65, r * 5.5, r * 3.3), false, Color(p.color, 0.38))
		for i in 3:
			var phase := fposmod(elapsed * 4.5 + i / 3.0, 1.0)
			var at := Vector2(-r * (1.2 + 3.2 * phase), sin(elapsed * 16.0 + i * 2.4) * r * 0.5)
			n.draw_arc(at, r * (0.1 + phase * 0.28), 0.0, TAU, 12, Color(p.color, (1.0 - phase) * 0.65), 1.5, true)
	elif p.tex != null:
		var cell := Vector2(p.tex.get_width() / 12.0, p.tex.get_height())
		var size := cell * (r * 4.7 / cell.x)
		var frame := int(elapsed * 34.0) % 12
		n.draw_texture_rect_region(p.tex, Rect2(-size * 0.5, size), Rect2(Vector2(cell.x * frame, 0.0), cell),
			p.color.lerp(Color.WHITE, 0.62))
	else:
		n.draw_circle(Vector2.ZERO, r, p.color)
