class_name LillyFx
extends Node2D
## Lilly's drawn effects (characters/lilly), played on every client from "lilly" fx events (LillyKit):
##   x          Q's cross on the ground (`dir`, `len` arm length, `w` arm width at the center, `r` sweet spot)
##   rise       a zombie climbs out of the ground        crumble    a zombie falls apart
##   thrall     R: a champion / epic monster rises       thrall_cast  its random cast
##   e_line     E's line during the channel (`len`, `w`, `dur`)   e_hit  the strike along it
##   hunt       a hunted enemy (`u`)                     r_mark     R's mark (`u`, `dur`)   revive  R's ally revive
##   draw / pick / load / throw / discard   W's card moments around her (`v`)
##   saw        SawInHalf: a card flies from `a` to `b`  order      R recast: the order marker
## Nothing here changes the game.

var k := ""
var d := {}
var t := 0.0
var dur := 0.6
var w: World


static func play(world: World, data: Dictionary) -> void:
	var f := LillyFx.new()
	f.w = world
	f.k = str(data.get("k", ""))
	f.d = data
	f.position = data.get("p", Vector2.ZERO)
	f.z_index = -1 if f.k in ["x", "e_line", "rise", "thrall"] else 5
	match f.k:
		"x": f.dur = 0.9
		"rise": f.dur = 0.8
		"crumble": f.dur = 0.6
		"thrall": f.dur = 1.4
		"e_line": f.dur = float(data.get("dur", 0.5))
		"e_hit": f.dur = 0.45
		"r_mark", "hunt": f.dur = float(data.get("dur", 8.0))
		"saw": f.dur = float(data.get("dur", 0.12)) + 0.15
		"revive": f.dur = 1.2
		_: f.dur = 0.6
	world.fx_layer.add_child(f)
	var col: Color = data.get("c", Color(0.75, 0.45, 1.0))
	match f.k:
		"x":
			Vfx.particles(world.fx_layer, f.position, col.lightened(0.3), 16, 260.0, 0.5, 3.0)
		"rise":
			Vfx.particles(world.fx_layer, f.position, Color(0.45, 0.75, 0.4), 14, 180.0, 0.7, 3.5, Vector2(0, -160), Vector2.UP, 50.0)
			Vfx.particles(world.fx_layer, f.position, Color(0.35, 0.28, 0.22), 10, 160.0, 0.5, 4.0, Vector2(0, 400), Vector2.UP, 70.0)
		"crumble":
			Vfx.particles(world.fx_layer, f.position, Color(0.45, 0.5, 0.4), 14, 160.0, 0.6, 4.0, Vector2(0, 300))
		"thrall":
			Vfx.particles(world.fx_layer, f.position, Color(0.7, 0.4, 1.0), 30, 320.0, 1.0, 4.0, Vector2(0, -200), Vector2.UP, 70.0)
		"e_hit":
			Vfx.particles(world.fx_layer, f.position, Color(0.6, 1.0, 0.5), 14, 300.0, 0.4, 3.0)
		"revive":
			Vfx.particles(world.fx_layer, f.position, Color(1.0, 0.85, 0.5), 24, 260.0, 0.8, 3.5, Vector2(0, -120), Vector2.UP, 90.0)
		"pick", "load":
			Vfx.particles(world.fx_layer, f.position + Vector2(0, -120), Color(0.9, 0.7, 1.0), 10, 140.0, 0.4, 2.5)


func _process(delta: float) -> void:
	t += delta
	if t >= dur:
		queue_free()
		return
	var u = w.entities.get(int(d.get("u", d.get("v", 0)))) if w != null else null
	if is_instance_valid(u) and k in ["hunt", "r_mark", "draw", "pick", "load", "throw", "discard"]:
		if u.dead and k in ["hunt", "r_mark"]:
			queue_free()
			return
		position = u.global_position
	queue_redraw()


func _draw() -> void:
	var p: float = clampf(t / maxf(dur, 0.01), 0.0, 1.0)
	var col: Color = d.get("c", Color(0.75, 0.45, 1.0))
	match k:
		"x":
			_draw_x(p, col)
		"rise", "thrall":
			var r: float = float(d.get("r", 20.0)) * (2.4 if k == "thrall" else 1.6)
			var a: float = 1.0 - p
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, r * (0.6 + 0.6 * p), Color(0.12, 0.08, 0.1, 0.55 * a))
			draw_arc(Vector2.ZERO, r * (0.6 + 0.8 * p), 0, TAU, 32, Color(0.55, 0.9, 0.45, 0.8 * a) if k == "rise" else Color(0.75, 0.4, 1.0, 0.9 * a), 4.0, true)
			draw_set_transform(Vector2.ZERO)
			for i in 5:
				var ang: float = -PI / 2.0 + (i - 2) * 0.35
				var len: float = r * (0.4 + 1.2 * minf(p * 2.0, 1.0)) * (1.0 - 0.2 * absf(i - 2))
				draw_line(Vector2((i - 2) * r * 0.18, 0), Vector2((i - 2) * r * 0.18, 0) + Vector2.from_angle(ang) * len,
					Color(0.6, 0.85, 0.55, a) if k == "rise" else Color(0.8, 0.55, 1.0, a), 3.0)
		"crumble":
			var r2: float = float(d.get("r", 18.0))
			for i in 7:
				var ang2: float = i * TAU / 7.0
				draw_circle(Vector2.from_angle(ang2) * r2 * p * 1.6 + Vector2(0, r2 * p), r2 * 0.25 * (1.0 - p), Color(0.5, 0.55, 0.45, 1.0 - p))
		"e_line", "e_hit":
			var dir: Vector2 = d.get("dir", Vector2.RIGHT)
			var length: float = float(d.get("len", 1400.0))
			var width: float = float(d.get("w", 220.0))
			var end: Vector2 = dir * length
			var side: Vector2 = dir.orthogonal() * width * 0.5
			if k == "e_line":
				var poly := PackedVector2Array([side, end + side, end - side, -side])
				draw_colored_polygon(poly, Color(0.35, 0.7, 0.3, 0.16 + 0.14 * p))
				draw_line(side, end + side, Color(0.55, 1.0, 0.45, 0.8), 3.0)
				draw_line(-side, end - side, Color(0.55, 1.0, 0.45, 0.8), 3.0)
				draw_line(Vector2.ZERO, end * p, Color(0.75, 1.0, 0.6, 0.9), 6.0)
			else:
				var a2: float = 1.0 - p
				draw_colored_polygon(PackedVector2Array([side, end + side, end - side, -side]), Color(0.6, 1.0, 0.5, 0.45 * a2))
				for i in 9:
					var x: float = length * (float(i) + 0.5) / 9.0
					var hand: Vector2 = dir * x + dir.orthogonal() * sin(i * 2.3) * width * 0.3
					draw_line(hand, hand + Vector2(0, -40.0 * (1.0 - p)), Color(0.4, 0.75, 0.35, a2), 5.0)
		"hunt":
			var r3: float = 34.0
			var blink: float = 0.6 + 0.4 * sin(t * 8.0)
			draw_circle(Vector2(-10, -r3 - 70), 5.0, Color(1.0, 0.2, 0.15, blink))
			draw_circle(Vector2(10, -r3 - 70), 5.0, Color(1.0, 0.2, 0.15, blink))
			draw_arc(Vector2(0, 10), r3 + 26.0, 0, TAU, 36, Color(0.55, 1.0, 0.45, 0.5 * blink), 3.0, true)
		"r_mark":
			var rr: float = 60.0
			var spin: float = t * 1.5
			for i in 3:
				var a3: float = spin + i * TAU / 3.0
				draw_arc(Vector2(0, 20), rr, a3, a3 + 1.2, 16, Color(0.7, 0.35, 1.0, 0.85), 4.0, true)
			draw_circle(Vector2(0, -105), 9.0, Color(0.9, 0.9, 0.95, 0.9))
			draw_circle(Vector2(-3.5, -106), 2.5, Color(0.3, 0.0, 0.4))
			draw_circle(Vector2(3.5, -106), 2.5, Color(0.3, 0.0, 0.4))
		"revive":
			draw_arc(Vector2.ZERO, 40.0 + 120.0 * p, 0, TAU, 40, Color(1.0, 0.85, 0.5, 1.0 - p), 5.0, true)
		"saw":
			var a: Vector2 = Vector2(d.get("a", position)) - position
			var b: Vector2 = Vector2(d.get("b", position)) - position
			var q: float = clampf(t / maxf(float(d.get("dur", 0.12)), 0.01), 0.0, 1.0)
			var at: Vector2 = a.lerp(b, q)
			draw_line(a, at, Color(col, 0.5 * (1.0 - p)), 3.0)
			draw_set_transform(at, t * 30.0, Vector2.ONE)
			draw_rect(Rect2(-7, -10, 14, 20), Color(0.25, 0.1, 0.35))
			draw_rect(Rect2(-7, -10, 14, 20), Color(0.9, 0.75, 0.45), false, 2.0)
			draw_set_transform(Vector2.ZERO)
		"order":
			var oc := Color(1.0, 0.35, 0.3) if d.get("attack", false) else Color(0.75, 0.45, 1.0)
			draw_arc(Vector2.ZERO, 30.0 * (1.0 - p) + 8.0, 0, TAU, 24, Color(oc, 1.0 - p), 3.0, true)
		"thrall_cast":
			draw_arc(Vector2.ZERO, float(d.get("r", 30.0)) + 20.0 * p, 0, TAU, 32, Color(0.75, 0.45, 1.0, 1.0 - p), 3.0, true)
		"draw", "pick", "load", "throw", "discard":
			var y := -120.0
			var c2 := Color(0.85, 0.65, 1.0, 1.0 - p)
			if k == "discard":
				c2 = Color(0.6, 0.6, 0.6, 1.0 - p)
				y += 40.0 * p
			draw_arc(Vector2(0, y), 18.0 + 22.0 * p, 0, TAU, 24, c2, 2.5, true)


## Q: four arms from the center (rotated `rot` degrees from the aim, default 45 = an X), `w` wide at the
## center and thinning to a needle point at `len`. The sweet spot (`r`) glows brighter.
func _draw_x(p: float, col: Color) -> void:
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var length: float = float(d.get("len", 300.0))
	var width: float = float(d.get("w", 120.0))
	var rot: float = deg_to_rad(float(d.get("rot", 45.0)))
	var grow: float = minf(p * 6.0, 1.0)
	var a: float = 1.0 - maxf(p - 0.4, 0.0) / 0.6
	for i in 4:
		var arm: Vector2 = dir.rotated(rot + i * TAU / 4.0)
		var side: Vector2 = arm.orthogonal() * width * 0.5
		var tip: Vector2 = arm * length * grow
		draw_colored_polygon(PackedVector2Array([side, tip, -side]), Color(col.darkened(0.3), 0.55 * a))
		draw_colored_polygon(PackedVector2Array([side * 0.45, tip * 0.92, -side * 0.45]), Color(col.lightened(0.35), 0.7 * a))
		draw_line(side, tip, Color(0.95, 0.85, 1.0, 0.8 * a), 2.0, true)
		draw_line(-side, tip, Color(0.95, 0.85, 1.0, 0.8 * a), 2.0, true)
	var sweet: float = float(d.get("r", 90.0))
	draw_circle(Vector2.ZERO, sweet, Color(0.95, 0.75, 1.0, 0.35 * a))
	draw_arc(Vector2.ZERO, sweet, 0, TAU, 32, Color(1.0, 0.9, 1.0, 0.9 * a), 3.0, true)
