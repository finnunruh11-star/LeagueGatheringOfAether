class_name RuneFx
extends Node2D
## Rune visuals, sent by RuneState as World.fx("rune", d) and played on every client. All procedural.
##   d.id  the rune (Runes ids), d.s the champion, d.t / d.tp the target (net id / position), d.pos where it started,
##   d.k   "boom" for Aftershock's explosion, d.rays for Glacial Augment.
## Registered like a kit (see Kits._kits) so the engine never names it.

const DURS := {8112: 0.75, 8128: 1.15, 8446: 1.1, 8005: 0.8, 8008: 0.9, 8021: 0.8, 8010: 1.2, 9923: 0.9, 8214: 0.75,
	8229: 1.05, 8230: 0.9, 8231: 0.9, 8437: 0.85, 8439: 2.5, 8465: 1.1, 8351: 3.0, 8369: 0.8, 8126: 0.45, 8139: 0.7,
	8143: 0.6, 8237: 0.7, 8992: 0.5, 8473: 0.7, 8225: 0.9, 8359: 0.6, 8124: 0.9}

static var _add_mat: CanvasItemMaterial = null

var id := 0
var k := ""
var d := {}
var t := 0.0
var dur := 1.0
var col := Color.WHITE
var glow: Node2D
var rng := RandomNumberGenerator.new()
var parts: Array = []      # {p, v, s, col, life, age, g, shape}
var _boomed := false


static func register() -> void:
	Kits.add_fx("rune", func(w: World, data: Dictionary) -> void: play(w, data))


static func install(_ch: Champion) -> void:
	pass


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func add_mat() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


static func play(w: World, data: Dictionary) -> void:
	if w == null or w.fx_layer == null:
		return
	var f := RuneFx.new()
	f.setup(data)
	w.fx_layer.add_child(f)


static func unit(nid) -> Unit:
	if Game.world == null or nid == null:
		return null
	var u = Game.world.entities.get(int(nid))
	return u if is_instance_valid(u) and u is Unit else null


static func soft(n: CanvasItem, c: Vector2, r: float, cl: Color, a: float) -> void:
	for i in 6:
		var s := 1.0 - i / 6.0
		n.draw_circle(c, r * s, Color(cl, a * 0.22 * (1.0 - s * 0.6)))


## A jagged lightning line from a to b (re-rolled by `seed`), drawn thick-glow + thin-core.
static func bolt(n: CanvasItem, a: Vector2, b: Vector2, seed: int, cl: Color, w: float, alpha: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var pts := PackedVector2Array([a])
	var segs := 9
	var side := (b - a).orthogonal().normalized()
	for i in range(1, segs):
		var f := float(i) / segs
		pts.append(a.lerp(b, f) + side * r.randf_range(-1.0, 1.0) * 26.0 * sin(f * PI))
	pts.append(b)
	n.draw_polyline(pts, Color(cl, 0.35 * alpha), w * 3.2, true)
	n.draw_polyline(pts, Color(cl.lightened(0.3), 0.8 * alpha), w * 1.4, true)
	n.draw_polyline(pts, Color(1, 1, 1, alpha), maxf(w * 0.5, 1.0), true)
	# One forked branch.
	var mid := pts[segs / 2]
	n.draw_line(mid, mid + (b - a).normalized().rotated(r.randf_range(-0.9, 0.9)) * r.randf_range(30, 60), Color(cl, 0.6 * alpha), w * 0.8, true)


static func ring(n: CanvasItem, c: Vector2, r: float, cl: Color, w: float, flat := 0.45) -> void:
	n.draw_set_transform(c, 0.0, Vector2(1.0, flat))
	n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, cl, w, true)
	n.draw_set_transform(Vector2.ZERO)


static func diamond(n: CanvasItem, base: Vector2, h: float, w: float, cl: Color, lean := 0.0) -> void:
	var tip := base + Vector2(lean, -h)
	n.draw_colored_polygon(PackedVector2Array([base + Vector2(-w, -h * 0.25), tip, base + Vector2(w, -h * 0.25), base]), cl)
	n.draw_colored_polygon(PackedVector2Array([base + Vector2(-w * 0.15, -h * 0.25), tip, base + Vector2(w, -h * 0.25)]), Color(cl.lightened(0.45), cl.a))


func setup(data: Dictionary) -> void:
	d = data
	id = int(d.get("id", 0))
	k = str(d.get("k", ""))
	dur = float(DURS.get(id, 0.7)) if k == "" else 0.8
	col = Runes.tree_color(id)
	rng.seed = Time.get_ticks_usec() ^ id
	z_index = 9
	glow = Node2D.new()
	glow.material = add_mat()
	glow.draw.connect(_draw_glow)
	add_child(glow)
	var tp := _tp()
	match id:
		8112:
			_spray(tp + Vector2(0, -30), 26, 120.0, 460.0, [Color(1.0, 0.35, 0.85), Color.WHITE, Color(0.8, 0.5, 1.0)], 0.12)
		8128:
			_spray(tp + Vector2(0, -40), 16, 40.0, 180.0, [Color(0.55, 0.0, 0.12), Color(0.85, 0.1, 0.3)], 0.0, -60.0)
		8446:
			_spray(tp + Vector2(0, -20), 34, 160.0, 520.0, [Color(0.55, 1.0, 0.7), Color(0.9, 1.0, 0.85), Color(0.35, 0.85, 0.55)], 0.55, 700.0, 1)
		8005, 8369, 8359:
			_spray(tp + Vector2(0, -40), 20, 120.0, 380.0, [Color(1.0, 0.85, 0.3), Color(1.0, 0.95, 0.6)], 0.15 if id == 8005 else 0.0, 500.0, 2 if id != 8005 else 0)
		8229:
			_spray(tp, 30, 140.0, 420.0, [Color(0.55, 0.75, 1.0), Color(0.85, 0.5, 1.0), Color.WHITE], 0.65)
		8439:
			if k == "boom":
				_spray(_sp(), 40, 200.0, 620.0, [Color(0.95, 0.75, 0.35), Color(0.6, 0.5, 0.35), Color(1.0, 0.95, 0.7)], 0.0, 600.0, 1)
		8021:
			_spray(_sp() + Vector2(0, -40), 14, 50.0, 160.0, [Color(0.5, 1.0, 0.55), Color(0.85, 1.0, 0.8)], 0.0, -120.0, 3)
		8139:
			_spray(_sp() + Vector2(0, -50), 10, 40.0, 140.0, [Color(1.0, 0.25, 0.3)], 0.0, -90.0, 3)
		_:
			_spray(tp + Vector2(0, -35), 12, 80.0, 260.0, [col, col.lightened(0.5)], 0.0)


## shape: 0 spark, 1 shard, 2 coin, 3 plus
func _spray(at: Vector2, n: int, lo: float, hi: float, cols: Array, delay: float, g := 300.0, shape := 0) -> void:
	for i in n:
		var a := rng.randf() * TAU
		parts.append({"p": at + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14)), "v": Vector2.from_angle(a) * rng.randf_range(lo, hi) * Vector2(1.0, 0.75),
			"s": rng.randf_range(2.5, 6.5), "col": cols[i % cols.size()], "life": rng.randf_range(0.3, 0.75), "age": 0.0,
			"delay": delay, "g": g, "shape": shape, "rot": rng.randf() * TAU})


func _sp() -> Vector2:
	var u := unit(d.get("s"))
	return u.global_position if u != null else d.get("pos", Vector2.ZERO)


func _tp() -> Vector2:
	var u := unit(d.get("t"))
	if u != null:
		return u.global_position
	return d.get("tp", _sp())


func _head(nid, fallback: Vector2) -> Vector2:
	var u := unit(nid)
	return u.global_position + Vector2(0, u.bar_top() * 0.55) if u != null else fallback + Vector2(0, -60)


func _process(delta: float) -> void:
	t += delta
	if t >= dur + 0.05:
		queue_free()
		return
	for p in parts:
		if float(p.delay) > t:
			continue
		p.age += delta
		p.v *= pow(0.25, delta)
		p.v.y += float(p.g) * delta
		p.p += p.v * delta
		p.rot += delta * 8.0
	queue_redraw()
	glow.queue_redraw()


func _draw() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	var sp := _sp()
	var tp := _tp()
	match id:
		8128: _dark_harvest(self, f, sp, tp, false)
		8446: _demolish(self, f, tp)
		8229: _comet_ground(f, tp)
		8439: _aftershock(self, f, sp, false)
		8351: _glacial(self, f, false)
		8465: _guardian(self, f, sp, tp, false)
		8437: _grasp(self, f, sp, tp, false)
	_draw_parts(self, false)


func _draw_glow() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	var sp := _sp()
	var tp := _tp()
	var g := glow
	match id:
		8112: _electrocute(g, f, tp)
		8128: _dark_harvest(g, f, sp, tp, true)
		8446: soft(g, tp + Vector2(0, -30), 120.0 * (1.0 + f), Color(0.5, 1.0, 0.65), 0.9 * (1.0 - f))
		8005: _pta(g, f, tp)
		8008: _rings(g, f, sp, Color(1.0, 0.6, 0.2), 3)
		8021: _fleet(g, f, sp)
		8010: _conqueror(g, f, sp)
		9923: _hail(g, f, sp, tp)
		8214: _aery(g, f, sp, tp)
		8229: _comet(g, f, tp)
		8230, 8231, 8124: _phase(g, f, sp)
		8439: _aftershock(g, f, sp, true)
		8351: _glacial(g, f, true)
		8465: _guardian(g, f, sp, tp, true)
		8437: _grasp(g, f, sp, tp, true)
		8369, 8359: _rings(g, f, tp, Color(1.0, 0.85, 0.35), 2)
		_:
			soft(g, tp + Vector2(0, -35), 60.0, col, 0.8 * (1.0 - f))
			ring(g, tp, 30.0 + 70.0 * f, Color(col, 0.9 * (1.0 - f)), 4.0)
	_draw_parts(g, true)


func _draw_parts(n: CanvasItem, glowing: bool) -> void:
	for p in parts:
		if float(p.delay) > t or p.age >= p.life:
			continue
		var a: float = 1.0 - p.age / p.life
		var c: Color = p.col
		match int(p.shape):
			1:
				if not glowing:
					var dir := Vector2.from_angle(p.rot)
					n.draw_colored_polygon(PackedVector2Array([p.p + dir * p.s * 1.8, p.p + dir.orthogonal() * p.s * 0.7, p.p - dir * p.s * 1.2,
						p.p - dir.orthogonal() * p.s * 0.7]), Color(c, a))
			2:
				if not glowing:
					n.draw_set_transform(p.p, 0.0, Vector2(absf(cos(p.rot)) * 0.8 + 0.2, 1.0))
					n.draw_circle(Vector2.ZERO, p.s, Color(c, a))
					n.draw_circle(Vector2.ZERO, p.s * 0.55, Color(c.lightened(0.4), a))
					n.draw_set_transform(Vector2.ZERO)
			3:
				if glowing:
					n.draw_rect(Rect2(p.p - Vector2(p.s * 1.4, p.s * 0.35), Vector2(p.s * 2.8, p.s * 0.7)), Color(c, a))
					n.draw_rect(Rect2(p.p - Vector2(p.s * 0.35, p.s * 1.4), Vector2(p.s * 0.7, p.s * 2.8)), Color(c, a))
			_:
				if glowing:
					n.draw_line(p.p, p.p - p.v * 0.03, Color(c, a), p.s * 0.8, true)
					n.draw_circle(p.p, p.s * 0.6, Color(c.lightened(0.5), a))


# ------------------------------------------------------------- keystones ---

func _electrocute(g: CanvasItem, f: float, tp: Vector2) -> void:
	var hit := tp + Vector2(0, -30)
	for i in 3:
		var t0 := i * 0.07
		var lt := t - t0
		if lt < 0.0 or lt > 0.3:
			continue
		var a := 1.0 - lt / 0.3
		var top := tp + Vector2((i - 1) * 70.0 + 20.0, -520.0)
		bolt(g, top, hit, int(t * 30.0) * 7 + i * 131, Color(1.0, 0.3, 0.85), 4.0, a)
	var fl := clampf(1.0 - t / 0.4, 0.0, 1.0)
	soft(g, hit, 95.0, Color(1.0, 0.4, 0.9), fl)
	g.draw_circle(hit, 18.0 * fl, Color(1, 1, 1, fl))
	ring(g, tp, 20.0 + 140.0 * f, Color(1.0, 0.4, 0.95, 0.8 * (1.0 - f)), 5.0)
	# Crackling arcs around the target after the strike.
	if t > 0.15 and t < 0.6:
		for j in 3:
			var a0 := rng.randf() * TAU
			bolt(g, hit + Vector2.from_angle(a0) * 12.0, hit + Vector2.from_angle(a0) * 60.0, int(t * 40.0) + j * 17, Color(0.9, 0.5, 1.0), 1.5, 0.7)


func _dark_harvest(n: CanvasItem, f: float, sp: Vector2, tp: Vector2, glowing: bool) -> void:
	var red := Color(0.85, 0.05, 0.2)
	var hit := tp + Vector2(0, -40)
	# The scythe slash across the target.
	if t < 0.35:
		var a := 1.0 - t / 0.35
		var sweep := clampf(t / 0.12, 0.0, 1.0)
		var from_a := -2.4
		var to_a := from_a + 2.6 * sweep
		if glowing:
			n.draw_arc(hit, 62.0, from_a, to_a, 24, Color(red, 0.6 * a), 18.0, true)
			n.draw_arc(hit, 62.0, from_a, to_a, 24, Color(1.0, 0.5, 0.6, a), 4.0, true)
			soft(n, hit, 80.0, red, a)
		else:
			n.draw_arc(hit, 66.0, from_a, to_a, 24, Color(0.12, 0.0, 0.04, 0.8 * a), 10.0, true)
	# The soul: rises from the target, then flies to the champion.
	var head := _head(d.get("s"), sp)
	var soul: Vector2
	if t < 0.35:
		soul = hit + Vector2(0, -90.0 * t / 0.35)
	else:
		var u := clampf((t - 0.35) / 0.55, 0.0, 1.0)
		var from := hit + Vector2(0, -90)
		var ctrl := from.lerp(head, 0.5) + Vector2(0, -140)
		soul = from.lerp(ctrl, u).lerp(ctrl.lerp(head, u), u)
	var arrive := clampf((t - 0.9) / 0.25, 0.0, 1.0)
	if glowing:
		if t < 0.9:
			soft(n, soul, 34.0, red, 1.0)
			n.draw_circle(soul, 7.0, Color(1.0, 0.75, 0.8, 0.95))
			for i in 5:
				var tail := soul + Vector2(sin(t * 20.0 + i) * 5.0, 9.0 * (i + 1))
				n.draw_circle(tail, 6.0 - i, Color(red, 0.5 - i * 0.08))
		# The champion glows dark red as the soul is reaped.
		var pulse := sin(arrive * PI) if arrive > 0.0 else 0.0
		soft(n, head + Vector2(0, 20), 90.0, red, pulse)
		if arrive > 0.0:
			ring(n, sp, 40.0 + 60.0 * arrive, Color(red, 0.8 * (1.0 - arrive)), 4.0)


func _demolish(n: CanvasItem, f: float, tp: Vector2) -> void:
	# Crystals burst out of the ground around the tower, then shatter.
	var grow := clampf(t / 0.25, 0.0, 1.0)
	if t >= 0.55:
		if t < 0.75:
			ring(n, tp, 60.0 + (t - 0.55) * 900.0, Color(0.6, 1.0, 0.75, 1.0 - (t - 0.55) / 0.2), 6.0)
		return
	var r2 := RandomNumberGenerator.new()
	r2.seed = int(d.get("t", 1))
	for i in 8:
		var a := i * TAU / 8.0 + r2.randf() * 0.3
		var base := tp + Vector2(cos(a) * 85.0, sin(a) * 40.0 + 10.0)
		var h := r2.randf_range(60.0, 110.0) * ease(grow, 0.3)
		var shake := Vector2(rng.randf_range(-1.5, 1.5), 0) if t > 0.4 else Vector2.ZERO
		diamond(n, base + shake, h, r2.randf_range(10.0, 16.0), Color(0.35, 0.9, 0.6, 0.9), cos(a) * 14.0)
	if t > 0.3:
		soft(n, tp + Vector2(0, -40), 70.0, Color(0.7, 1.0, 0.8), (t - 0.3) * 3.0)


func _pta(g: CanvasItem, f: float, tp: Vector2) -> void:
	var hit := tp + Vector2(0, -40)
	var gold := Color(1.0, 0.8, 0.3)
	for i in 3:
		var a := -PI * 0.5 + (i - 1) * 1.1
		var u := clampf(t / 0.15, 0.0, 1.0)
		var p := hit + Vector2.from_angle(a) * 120.0 * (1.0 - u)
		if u < 1.0:
			g.draw_line(p, p + Vector2.from_angle(a) * 40.0, Color(gold, 0.9), 6.0, true)
	if t > 0.15:
		var b := clampf((t - 0.15) / 0.65, 0.0, 1.0)
		soft(g, hit, 90.0, gold, 1.0 - b)
		ring(g, tp, 30.0 + 120.0 * b, Color(gold, 1.0 - b), 5.0)
		# The "exposed" sigil spinning over their head.
		var sig := _head(d.get("t"), tp) + Vector2(0, -40)
		for i in 3:
			var a := t * 4.0 + i * TAU / 3.0
			g.draw_line(sig + Vector2.from_angle(a) * 8.0, sig + Vector2.from_angle(a) * 22.0, Color(gold, 1.0 - b), 4.0, true)


func _rings(g: CanvasItem, f: float, at: Vector2, c: Color, n: int) -> void:
	for i in n:
		var u := clampf((t - i * 0.12) / (dur * 0.8), 0.0, 1.0)
		if u <= 0.0 or u >= 1.0:
			continue
		ring(g, at, 25.0 + 90.0 * u, Color(c, 0.9 * (1.0 - u)), 5.0)
	soft(g, at + Vector2(0, -30), 60.0, c, 0.7 * (1.0 - f))
	for i in 6:
		var x := (i - 2.5) * 14.0
		var y := -20.0 - 120.0 * fmod(f + i * 0.17, 1.0)
		g.draw_line(at + Vector2(x, y), at + Vector2(x, y + 22.0), Color(c, 0.7 * (1.0 - f)), 2.5, true)


func _fleet(g: CanvasItem, f: float, sp: Vector2) -> void:
	var green := Color(0.45, 1.0, 0.55)
	for i in 14:
		var a := f * 10.0 + i * TAU / 14.0
		var h := -10.0 - 110.0 * f - i * 2.0
		var p := sp + Vector2(cos(a) * 40.0, sin(a) * 18.0 + h)
		g.draw_circle(p, 4.0 * (1.0 - f) + 1.0, Color(green, 0.9 * (1.0 - f)))
	soft(g, sp + Vector2(0, -40), 70.0, green, 0.8 * (1.0 - f))
	ring(g, sp, 30.0 + 60.0 * f, Color(green, 0.8 * (1.0 - f)), 4.0)


func _conqueror(g: CanvasItem, f: float, sp: Vector2) -> void:
	var head := _head(d.get("s"), sp) + Vector2(0, -50)
	var gold := Color(1.0, 0.75, 0.3)
	var inward := clampf(t / 0.3, 0.0, 1.0)
	var a := 1.0 - clampf((t - 0.8) / 0.4, 0.0, 1.0)
	for i in 6:
		var an := i * TAU / 6.0 + t * 2.0
		var r := lerpf(90.0, 34.0, ease(inward, 0.4))
		var p := head + Vector2(cos(an) * r, sin(an) * r * 0.45)
		var dir := (head - p).normalized()
		g.draw_line(p - dir * 14.0, p + dir * 10.0, Color(gold, a), 5.0, true)
		g.draw_circle(p + dir * 10.0, 3.0, Color(1, 1, 0.8, a))
	soft(g, head, 55.0 + 20.0 * sin(t * 12.0), Color(1.0, 0.4, 0.2), a)
	if t < 0.4:
		ring(g, sp, 40.0 + 200.0 * t, Color(1.0, 0.5, 0.2, 1.0 - t / 0.4), 6.0)


func _hail(g: CanvasItem, f: float, sp: Vector2, tp: Vector2) -> void:
	var red := Color(1.0, 0.25, 0.35)
	for i in 3:
		var t0 := i * 0.12
		var u := clampf((t - t0) / 0.35, 0.0, 1.0)
		var orbit := sp + Vector2(0, -50) + Vector2.from_angle(t * 9.0 + i * TAU / 3.0) * 46.0
		var p := orbit.lerp(tp + Vector2(0, -40), ease(u, 2.0))
		var dir := (tp - sp).normalized() if u > 0.0 else Vector2.from_angle(t * 9.0 + i * TAU / 3.0 + PI * 0.5)
		var a := 1.0 - clampf((t - t0 - 0.35) / 0.2, 0.0, 1.0)
		g.draw_line(p - dir * 22.0, p + dir * 12.0, Color(red, 0.9 * a), 6.0, true)
		g.draw_line(p - dir * 18.0, p + dir * 10.0, Color(1, 0.9, 0.9, a), 2.0, true)


func _aery(g: CanvasItem, f: float, sp: Vector2, tp: Vector2) -> void:
	var c := Color(0.6, 0.7, 1.0)
	var from := sp + Vector2(0, -70)
	var to := tp + Vector2(0, -40)
	var u := clampf(t / 0.45, 0.0, 1.0)
	var ctrl := from.lerp(to, 0.5) + Vector2(0, -110)
	var p := from.lerp(ctrl, u).lerp(ctrl.lerp(to, u), u)
	if u < 1.0:
		for i in 8:
			var uu := maxf(u - i * 0.03, 0.0)
			var q := from.lerp(ctrl, uu).lerp(ctrl.lerp(to, uu), uu)
			g.draw_circle(q, 6.0 - i * 0.6, Color(c, 0.6 - i * 0.07))
		soft(g, p, 26.0, c, 1.0)
		g.draw_circle(p, 5.0, Color(1, 1, 1, 0.95))
		# Little wings.
		var fl := sin(t * 40.0) * 6.0
		g.draw_line(p, p + Vector2(-12, -4 - fl), Color(0.9, 0.95, 1.0, 0.9), 2.0, true)
		g.draw_line(p, p + Vector2(12, -4 - fl), Color(0.9, 0.95, 1.0, 0.9), 2.0, true)
	else:
		var b := clampf((t - 0.45) / 0.3, 0.0, 1.0)
		soft(g, to, 60.0, c, 1.0 - b)
		ring(g, tp, 20.0 + 60.0 * b, Color(c, 1.0 - b), 3.0)


func _comet(g: CanvasItem, f: float, tp: Vector2) -> void:
	var land := 0.65
	var blue := Color(0.5, 0.65, 1.0)
	if t < land:
		var u := t / land
		var start := tp + Vector2(260, -620)
		var p := start.lerp(tp, ease(u, 1.8))
		var dir := (tp - start).normalized()
		for i in 10:
			g.draw_circle(p - dir * i * 16.0, 16.0 - i * 1.3, Color(blue.lerp(Color(0.8, 0.4, 1.0), i / 10.0), 0.7 - i * 0.06))
		soft(g, p, 46.0, blue, 1.0)
		g.draw_circle(p, 9.0, Color(1, 1, 1, 1))
		# Targeting circle on the ground while it falls.
		ring(g, tp, 140.0, Color(blue, 0.3 + 0.4 * u), 2.5)
	else:
		var b := clampf((t - land) / (dur - land), 0.0, 1.0)
		soft(g, tp + Vector2(0, -20), 150.0, blue, 1.0 - b)
		ring(g, tp, 60.0 + 140.0 * b, Color(0.8, 0.6, 1.0, 1.0 - b), 7.0)


func _comet_ground(f: float, tp: Vector2) -> void:
	if t < 0.65:
		ring(self, tp, 140.0, Color(0.1, 0.1, 0.3, 0.25), 6.0)


func _phase(g: CanvasItem, f: float, sp: Vector2) -> void:
	var c := Color(0.55, 0.65, 1.0) if id != 8124 else Color(1.0, 0.35, 0.3)
	for i in 8:
		var y := -10.0 - i * 13.0
		var x := sin(t * 12.0 + i) * 30.0
		var len := 50.0 * (1.0 - f)
		g.draw_line(sp + Vector2(x - len, y), sp + Vector2(x + len * 0.2, y), Color(c, 0.75 * (1.0 - f)), 3.0, true)
	soft(g, sp + Vector2(0, -40), 70.0, c, 0.8 * (1.0 - f))
	ring(g, sp, 30.0 + 80.0 * f, Color(c, 0.9 * (1.0 - f)), 4.0)


func _grasp(n: CanvasItem, f: float, sp: Vector2, tp: Vector2, glowing: bool) -> void:
	var green := Color(0.35, 1.0, 0.65)
	var hit := tp + Vector2(0, -40)
	if t < 0.3:
		var a := 1.0 - t / 0.3
		# A ghostly claw: five fingers raking down.
		for i in 5:
			var x := (i - 2) * 11.0
			var top := hit + Vector2(x - 20.0, -50.0)
			var bot := hit + Vector2(x + 18.0, 40.0)
			var p := top.lerp(bot, clampf(t / 0.15, 0.0, 1.0))
			if glowing:
				n.draw_line(top, p, Color(green, 0.85 * a), 5.0, true)
			else:
				n.draw_line(top, p, Color(0.0, 0.15, 0.08, 0.5 * a), 8.0, true)
	if glowing:
		var u := clampf((t - 0.2) / 0.45, 0.0, 1.0)
		if u > 0.0 and u < 1.0:
			var p2 := hit.lerp(sp + Vector2(0, -50), ease(u, 1.5))
			soft(n, p2, 24.0, green, 1.0)
		if t > 0.6:
			ring(n, sp, 40.0 + 60.0 * (t - 0.6) * 4.0, Color(green, 1.0 - (t - 0.6) * 4.0), 4.0)


func _aftershock(n: CanvasItem, f: float, sp: Vector2, glowing: bool) -> void:
	var amber := Color(1.0, 0.75, 0.3)
	if k == "boom":
		var b := clampf(t / 0.5, 0.0, 1.0)
		if glowing:
			soft(n, sp + Vector2(0, -20), 200.0, amber, 1.0 - b)
			ring(n, sp, 40.0 + 320.0 * b, Color(amber, 1.0 - b), 10.0)
		else:
			ring(n, sp, 30.0 + 300.0 * b, Color(0.2, 0.12, 0.05, 0.5 * (1.0 - b)), 16.0)
		return
	# Stone plates orbit the champion while the resistances are up.
	var a := minf(t / 0.2, 1.0) * (1.0 - clampf((t - 2.2) / 0.3, 0.0, 1.0))
	for i in 6:
		var an := t * 2.5 + i * TAU / 6.0
		var p := sp + Vector2(cos(an) * 60.0, sin(an) * 26.0 - 40.0)
		if glowing:
			n.draw_circle(p, 6.0, Color(amber, 0.5 * a))
		elif sin(an) > -0.2:
			n.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -6), p + Vector2(8, -8), p + Vector2(9, 6), p + Vector2(-7, 8)]), Color(0.55, 0.45, 0.35, a))
	if glowing:
		soft(n, sp + Vector2(0, -40), 70.0, amber, 0.5 * a * (0.7 + 0.3 * sin(t * 8.0)))


func _glacial(n: CanvasItem, f: float, glowing: bool) -> void:
	var origin: Vector2 = d.get("pos", Vector2.ZERO)
	var ice := Color(0.6, 0.9, 1.0)
	var grow := clampf(t / 0.3, 0.0, 1.0)
	var a := 1.0 - clampf((t - dur + 0.5) / 0.5, 0.0, 1.0)
	for ray in d.get("rays", []):
		var end: Vector2 = origin.lerp(ray, grow)
		if glowing:
			n.draw_line(origin, end, Color(ice, 0.35 * a), 30.0, true)
			n.draw_line(origin, end, Color(1, 1, 1, 0.6 * a), 3.0, true)
		else:
			var steps := 9
			for i in steps:
				var p := origin.lerp(ray, (i + 0.5) / steps)
				if p.distance_to(origin) > end.distance_to(origin):
					break
				diamond(n, p + Vector2(0, 10), 26.0 + 10.0 * sin(i * 2.3), 8.0, Color(0.55, 0.85, 1.0, 0.75 * a), sin(i * 1.7) * 8.0)


func _guardian(n: CanvasItem, f: float, sp: Vector2, tp: Vector2, glowing: bool) -> void:
	if not glowing:
		return
	var c := Color(0.55, 1.0, 0.75)
	var a := minf(t / 0.15, 1.0) * (1.0 - f)
	for at in [sp, tp]:
		var center: Vector2 = at + Vector2(0, -40)
		var pts := PackedVector2Array()
		for i in 7:
			pts.append(center + Vector2.from_angle(i * TAU / 6.0 + t) * Vector2(70, 80))
		n.draw_polyline(pts, Color(c, 0.9 * a), 4.0, true)
		soft(n, center, 85.0, c, 0.6 * a)
		if at == tp and sp.distance_to(tp) > 20.0:
			n.draw_line(sp + Vector2(0, -40), center, Color(c, 0.6 * a), 3.0, true)
