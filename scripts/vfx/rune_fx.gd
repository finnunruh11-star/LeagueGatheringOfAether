class_name RuneFx
extends Node2D
## Rune visuals, sent by RuneState as World.fx("rune", d) and played on every client. All procedural.
##   d.id  the rune (Runes ids), d.s the champion, d.t / d.tp the target (net id / position), d.pos where it started,
##   d.k   "boom" for Aftershock's explosion, d.rays for Glacial Augment.
## Registered like a kit (see Kits._kits) so the engine never names it.

const DURS := {8112: 0.75, 8128: 1.15, 8446: 1.1, 8005: 0.8, 8008: 0.9, 8021: 0.8, 8010: 1.2, 9923: 0.9, 8214: 0.75,
	8229: 1.35, 8230: 0.9, 8231: 0.9, 8437: 0.85, 8439: 2.5, 8465: 1.1, 8351: 3.0, 8369: 0.8, 8126: 0.45, 8139: 0.7,
	8143: 0.6, 8237: 0.7, 8992: 0.5, 8473: 0.7, 8225: 0.9, 8359: 0.6, 8124: 0.9,
	6362: 0.9, 6162: 0.6, 6161: 0.6, 6264: 1.2, 6265: 0.9, 6262: 1.0, 6263: 0.6, 6363: 1.0}

static var _add_mat: CanvasItemMaterial = null

var id := 0
var k := ""
var d := {}
var t := 0.0
var dur := 1.0
var col := Color.WHITE
var glow: Node2D
var readout: Node2D
var proc_name := ""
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
	if int(data.get("id", 0)) == 8010 and data.get("k", "") == "stacks":
		for node in w.fx_layer.get_children():
			if node is RuneFx and node.id == 8010 and node.k == "stacks" and node.d.get("s") == data.get("s"):
				w.fx_layer.remove_child(node)
				node.queue_free()
	if int(data.get("id", 0)) == 8005:
		for node in w.fx_layer.get_children():
			if node is RuneFx and node.id == 8005 and node.k in ["stack", "exposed"] and node.d.get("s") == data.get("s"):
				w.fx_layer.remove_child(node)
				node.queue_free()
	if int(data.get("id", 0)) in [8473, 8446]:
		for node in w.fx_layer.get_children():
			if node is RuneFx and node.id == int(data.id) and node.d.get("s") == data.get("s") \
					and (node.id == 8473 or node.d.get("t") == data.get("t")):
				if node.k in ["plates", "charge"]:
					w.fx_layer.remove_child(node)
					node.queue_free()
		if str(data.get("k", "")) == "cancel" or (int(data.id) == 8473 and data.get("k") == "plates" and int(data.get("stacks", 0)) == 0):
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
	if id == 8214:
		# Out: flight + linger. Back: a generous cap; _aery_step ends it when she reaches the champion.
		dur = float(d.get("dur", 0.45)) + float(d.get("linger", 0.0)) if k == "out" else float(d.get("dur", 0.5)) + 1.5
	col = Runes.tree_color(id)
	rng.seed = Time.get_ticks_usec() ^ id
	z_index = 9
	glow = Node2D.new()
	glow.material = add_mat()
	glow.draw.connect(_draw_glow)
	add_child(glow)
	proc_name = Runes.keystone_name(id)
	if (id == 8005 and k in ["stack", "exposed"]) or (id == 8010 and k == "stacks") \
			or (k == "" and id not in [8005, 8010] and proc_name != ""):
		readout = Node2D.new()
		readout.z_index = 16
		readout.draw.connect(_draw_readout)
		add_child(readout)
	if (id == 8005 and k in ["stack", "exposed"]) or (id == 8010 and k == "stacks"):
		dur = float(d.get("dur", 4.0 if k == "stack" else 6.0))
		return
	if (id == 8473 and k == "plates") or (id == 8446 and k == "charge"):
		dur = float(d.get("dur", 4.0))
		return
	if id == 8473:
		return
	var tp := _tp()
	match id:
		8237:
			if k == "burn":
				_spray(tp + Vector2(0, -25), 26, 50.0, 220.0, [Color(1.0, 0.55, 0.15), Color(1.0, 0.85, 0.3), Color(0.9, 0.2, 0.1)], 0.0, -260.0)
			else:
				_spray(tp + Vector2(0, -35), 8, 30.0, 110.0, [Color(1.0, 0.6, 0.2), Color(1.0, 0.85, 0.4)], 0.0, -120.0)
		8214:
			if k == "out":
				var c2: Color = Color(0.45, 1.0, 0.7) if d.get("shield", false) else Color(0.6, 0.75, 1.0)
				_spray(tp + Vector2(0, -45), 16, 80.0, 260.0, [c2, Color.WHITE, Color(0.85, 0.7, 1.0)], float(d.get("dur", 0.4)))
		8112:
			_spray(tp + Vector2(0, -30), 26, 120.0, 460.0, [Color(1.0, 0.35, 0.85), Color.WHITE, Color(0.8, 0.5, 1.0)], 0.12)
		8128:
			_spray(tp + Vector2(0, -40), 16, 40.0, 180.0, [Color(0.55, 0.0, 0.12), Color(0.85, 0.1, 0.3)], 0.0, -60.0)
		8446:
			_spray(tp + Vector2(0, -20), 34, 160.0, 520.0, [Color(0.55, 1.0, 0.7), Color(0.9, 1.0, 0.85), Color(0.35, 0.85, 0.55)], 0.55, 700.0, 1)
		8005, 8369, 8359:
			_spray(tp + Vector2(0, -40), 20, 120.0, 380.0, [Color(1.0, 0.85, 0.3), Color(1.0, 0.95, 0.6)], 0.15 if id == 8005 else 0.0, 500.0, 2 if id != 8005 else 0)
		8229:
			# Debris and star shards burst where the comet lands (the target's spot when it was hit).
			_spray(_comet_land(), 34, 140.0, 460.0, [Color(0.55, 0.75, 1.0), Color(0.85, 0.5, 1.0), Color.WHITE], COMET_FLIGHT)
			_spray(_comet_land() + Vector2(0, -10), 12, 60.0, 220.0, [Color(0.75, 0.6, 1.0), Color(0.5, 0.7, 1.0)], COMET_FLIGHT, 500.0, 1)
		8439:
			if k == "boom":
				_spray(_sp(), 40, 200.0, 620.0, [Color(0.95, 0.75, 0.35), Color(0.6, 0.5, 0.35), Color(1.0, 0.95, 0.7)], 0.0, 600.0, 1)
		8021:
			_spray(_sp() + Vector2(0, -40), 14, 50.0, 160.0, [Color(0.5, 1.0, 0.55), Color(0.85, 1.0, 0.8)], 0.0, -120.0, 3)
		8139:
			_spray(_sp() + Vector2(0, -50), 10, 40.0, 140.0, [Color(1.0, 0.25, 0.3)], 0.0, -90.0, 3)
		6362:
			# Thunderlord's Decree: a pale-blue strike from the sky, sparks and scorched shards at the target.
			_spray(tp + Vector2(0, -20), 18, 140.0, 400.0, [Color(0.6, 0.85, 1.0), Color(0.75, 0.9, 1.0), Color(0.4, 0.6, 1.0)], 0.08)
			_spray(tp, 10, 60.0, 220.0, [Color(0.35, 0.45, 0.7), Color(0.75, 0.85, 1.0)], 0.08, 600.0, 1)
		6162:
			_spray(tp + Vector2(0, -40), 14, 90.0, 300.0, [Color(1.0, 0.25, 0.15), Color(1.0, 0.6, 0.3), Color(0.7, 0.05, 0.05)], 0.0, 400.0, 1)
		6161:
			_spray(_sp() + Vector2(0, -45), 10, 30.0, 120.0, [Color(0.95, 0.15, 0.2), Color(1.0, 0.5, 0.45)], 0.0, -110.0, 3)
		6264:
			_spray(_sp() + Vector2(0, -40), 22, 90.0, 300.0, [Color(1.0, 0.8, 0.3), Color(1.0, 0.95, 0.65), Color(0.85, 0.6, 0.2)], 0.0, -60.0, 1)
		6265:
			_spray(tp, 16, 70.0, 260.0, [Color(0.55, 0.42, 0.28), Color(0.45, 0.75, 0.4), Color(0.7, 0.6, 0.45)], 0.0, 550.0, 1)
		6262:
			_spray(_sp() + Vector2(0, -30), 14, 30.0, 140.0, [Color(0.5, 1.0, 0.55), Color(0.85, 1.0, 0.7)], 0.0, -140.0, 3)
		6263:
			_spray(_sp() + Vector2(0, -30), 8, 40.0, 160.0, [Color(0.6, 0.6, 0.62), Color(0.8, 0.78, 0.72)], 0.0, 500.0, 1)
		6363:
			_spray(tp + Vector2(0, -40), 16, 50.0, 180.0, [Color(0.55, 1.0, 0.95), Color.WHITE, Color(0.7, 0.9, 1.0)], 0.0, -80.0)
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
	if (id == 8005 and k in ["stack", "exposed"]) or (id == 8010 and k == "stacks") \
			or (id == 8473 and k == "plates") or (id == 8446 and k == "charge"):
		var target := unit(d.get("t"))
		var source := unit(d.get("s"))
		if target == null or target.dead or (source != null and source.dead):
			queue_free()
			return
		visible = target.visible
		if id == 8446 and k == "charge":
			if source == null or source.global_position.distance_to(target.global_position) > 600.0 + target.radius:
				queue_free()
				return
			# Once charged, keep the ready sigil until the attack or a cancel event arrives.
			t = minf(t, dur)
	if id == 8214:
		_aery_step(delta)
		# Aery leaves a trail of motes.
		var at := _aery_pos()
		parts.append({"p": at + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5)), "v": Vector2(rng.randf_range(-25, 25), rng.randf_range(-30, 10)),
			"s": rng.randf_range(1.2, 2.6), "col": [Color(0.65, 0.8, 1.0), Color(0.9, 0.8, 1.0), Color.WHITE][rng.randi() % 3],
			"life": rng.randf_range(0.25, 0.45), "age": 0.0, "delay": t, "g": -30.0, "shape": 0, "rot": 0.0})
	if id == 8229 and t < COMET_FLIGHT:
		# The comet sheds sparkles along its flight.
		var head := _comet_pos(t / COMET_FLIGHT)
		for i in 2:
			parts.append({"p": head + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8)), "v": Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 20)),
				"s": rng.randf_range(1.5, 3.5), "col": [Color(0.6, 0.75, 1.0), Color(0.85, 0.55, 1.0), Color.WHITE][rng.randi() % 3],
				"life": rng.randf_range(0.25, 0.45), "age": 0.0, "delay": t, "g": 60.0, "shape": 0, "rot": 0.0})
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
	if readout != null:
		readout.queue_redraw()


func _draw() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	var sp := _sp()
	var tp := _tp()
	match id:
		8005:
			if k in ["stack", "exposed"]:
				_pta_marks(self, tp, false)
		8128: _dark_harvest(self, f, sp, tp, false)
		8446:
			if k == "charge":
				_demolish_charge(self, tp, false)
			else:
				_demolish(self, f, tp)
		8473:
			if k == "plates":
				_bone_plating(self, tp, false)
		8225: _orb(self, f, sp, false)
		8229: _comet_ground(f, tp)
		8439: _aftershock(self, f, sp, false)
		8351: _glacial(self, f, false)
		8465: _guardian(self, f, sp, tp, false)
		8437: _grasp(self, f, sp, tp, false)
		6265: _stoneborn(self, f, tp, false)
		6263: _bond(self, f, sp, tp, false)
		6362: _thunderlord(self, f, tp, false)
	_draw_parts(self, false)


func _draw_readout() -> void:
	if id == 8005:
		_stack_badge(readout, d.get("t"), _tp(), "EXPOSED" if k == "exposed" else "PTA",
			3 if k == "exposed" else int(d.get("stacks", 0)), 3, Color("ffe18a"), -46.0)
	elif id == 8010:
		_stack_badge(readout, d.get("s"), _sp(), "CONQ", int(d.get("stacks", 0)), 5, Color("ffcc65"), 46.0)
	else:
		var on_source := id in [8008, 8021, 9923, 8230, 8439]
		var head := unit(d.get("s" if on_source else "t"))
		if head != null:
			_proc_label(readout, head, proc_name)


func _draw_glow() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	var sp := _sp()
	var tp := _tp()
	var g := glow
	match id:
		8112: _electrocute(g, f, tp)
		8128: _dark_harvest(g, f, sp, tp, true)
		8446:
			if k == "charge":
				_demolish_charge(g, tp, true)
			else:
				soft(g, tp + Vector2(0, -30), 120.0 * (1.0 + f), Color(0.5, 1.0, 0.65), 0.9 * (1.0 - f))
		8473:
			if k == "plates":
				_bone_plating(g, tp, true)
			else:
				soft(g, sp + Vector2(0, -28), 50.0, Color("#d9dab4"), 0.25 * (1.0 - f))
		8225: _orb(g, f, sp, true)
		8126, 8143: _precision_strike(g, f, tp, id == 8143)
		8992: _deathfire(g, f, tp)
		8005:
			if k in ["stack", "exposed"]:
				_pta_marks(g, tp, true)
			else:
				_pta(g, f, tp)
		8008: _rings(g, f, sp, Color(1.0, 0.6, 0.2), 3)
		8021: _fleet(g, f, sp)
		8010:
			if k != "stacks":
				_conqueror(g, f, sp)
		9923: _hail(g, f, sp, tp)
		8214: _aery(g, f, sp, tp)
		8229: _comet(g, f, tp)
		8230, 8231, 8124: _phase(g, f, sp)
		8439: _aftershock(g, f, sp, true)
		8351: _glacial(g, f, true)
		8465: _guardian(g, f, sp, tp, true)
		8437: _grasp(g, f, sp, tp, true)
		8369, 8359: _rings(g, f, tp, Color(1.0, 0.85, 0.35), 2)
		8237: _scorch(g, f, tp)
		6362: _thunderlord(g, f, tp, true)
		6162: _fervor(g, f, tp)
		6161: _rings(g, f, sp, Color(1.0, 0.2, 0.25), 1)
		6264: _courage(g, f, sp)
		6265: _stoneborn(g, f, tp, true)
		6262: _strength(g, f, sp)
		6263: _bond(g, f, sp, tp, true)
		6363: _windspeaker(g, f, tp)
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


func _bone_plating(n: CanvasItem, tp: Vector2, glowing: bool) -> void:
	var count := clampi(int(d.get("stacks", 3)), 0, 3)
	var center := tp + Vector2(0, -30)
	var bone := Color("#dddcc1")
	n.draw_set_transform(center, 0.0, Vector2(1.0, 0.65))
	for i in count:
		var angle := i * TAU / 3.0 + t * 0.3
		if not glowing:
			n.draw_arc(Vector2.ZERO, 65.0, angle - 0.38, angle + 0.38, 12, Color("#24352d"), 10.0, true)
			n.draw_arc(Vector2.ZERO, 65.0, angle - 0.38, angle + 0.38, 12, bone, 5.0, true)
		else:
			n.draw_arc(Vector2.ZERO, 65.0, angle - 0.38, angle + 0.38, 12, Color(bone, 0.24), 8.0, true)
	n.draw_set_transform(Vector2.ZERO)


func _demolish_charge(n: CanvasItem, tp: Vector2, glowing: bool) -> void:
	var target := unit(d.get("t"))
	var radius := target.radius + 16.0 if target != null else 90.0
	var progress := clampf(t / maxf(dur, 0.01), 0.0, 1.0)
	var green := Color("#b9d798")
	if not glowing:
		n.draw_arc(tp, radius, -PI / 2.0, -PI / 2.0 + TAU, 48, Color("#253729"), 7.0, true)
		n.draw_arc(tp, radius, -PI / 2.0, -PI / 2.0 + TAU * progress, 48, green, 3.0, true)
	for i in 3:
		var at := tp + Vector2.from_angle(i * TAU / 3.0 - PI / 2.0) * radius
		diamond(n, at, 18.0, 7.0, Color(green, (0.3 if glowing else 0.9) * progress))


func _orb(n: CanvasItem, f: float, sp: Vector2, glowing: bool) -> void:
	var center := sp + Vector2(0, -35)
	var color := Color("#aca3ed")
	if glowing:
		soft(n, center, 60.0, color, 0.28 * (1.0 - f))
	else:
		n.draw_arc(center, 36.0, -PI * 0.8, PI * 0.8, 32, Color(color, 0.75 * (1.0 - f)), 4.0, true)


func _precision_strike(n: CanvasItem, f: float, tp: Vector2, sudden: bool) -> void:
	var color := Color("#ed745a") if sudden else Color("#e8d2a8")
	var center := tp + Vector2(0, -28)
	for sign_dir in [-1.0, 1.0]:
		var direction := Vector2(0.7, 0.7 * sign_dir)
		n.draw_line(center - direction * 24.0, center + direction * 24.0, Color(color, 0.65 * (1.0 - f)), 3.0, true)


func _deathfire(n: CanvasItem, f: float, tp: Vector2) -> void:
	var color := Color("#ae65db")
	for i in 4:
		var at := tp + Vector2((i - 1.5) * 12.0, -10.0 - t * 30.0)
		diamond(n, at, 28.0 * (1.0 - f), 7.0, Color(color, 0.65 * (1.0 - f)))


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


func _pta_marks(n: CanvasItem, tp: Vector2, lit: bool) -> void:
	var target := unit(d.get("t"))
	var radius := maxf(target.radius + 12.0, 48.0) if target != null else 60.0
	var stacks := 3 if k == "exposed" else int(d.get("stacks", 0))
	var zoom: float = Game.world.camera.zoom.x if Game.world != null else 1.0
	radius = maxf(radius, 54.0 / maxf(zoom, 0.25))
	var fade := clampf((dur - t) / 0.35, 0.0, 1.0)
	n.draw_set_transform(tp, 0.0, Vector2(1.0, 0.55))
	for i in 3:
		var angle := PI / 6.0 + i * TAU / 3.0
		var filled := i < stacks
		if lit:
			if filled:
				n.draw_arc(Vector2.ZERO, radius, angle - 0.30, angle + 0.30, 12, Color(1.0, 0.70, 0.12, 0.35 * fade), 12.0, true)
		else:
			n.draw_arc(Vector2.ZERO, radius, angle - 0.34, angle + 0.34, 12, Color(0.10, 0.07, 0.02, 0.9 * fade), 12.0 / maxf(zoom, 0.25), true)
			var color := Color(1.0, 0.80, 0.25, fade) if filled else Color(0.44, 0.36, 0.20, 0.75 * fade)
			n.draw_arc(Vector2.ZERO, radius, angle - 0.30, angle + 0.30, 12, color, (8.0 if filled else 4.0) / maxf(zoom, 0.25), true)
	n.draw_set_transform(Vector2.ZERO)
	if k == "exposed" and not lit:
		var head := _head(d.get("t"), tp) + Vector2(0, -26)
		for i in 3:
			var direction := Vector2.from_angle(-PI * 0.5 + i * TAU / 3.0)
			n.draw_line(head + direction * 7.0, head + direction * 21.0, Color(1.0, 0.82, 0.30, fade), 4.0, true)


func _stack_badge(n: CanvasItem, nid, fallback: Vector2, title: String, stacks: int, maximum: int, color: Color, offset: float) -> void:
	var u := unit(nid)
	var anchor := u.global_position + Vector2(0, u.bar_top() - u.lift) if u != null else fallback
	var zoom := maxf(Game.world.camera.zoom.x, 0.05) if Game.world != null else 1.0
	n.draw_set_transform(anchor, 0.0, Vector2.ONE / zoom)
	var rect := Rect2(offset - 44, -64, 88, 34)
	n.draw_rect(rect, Color("07101bef"))
	n.draw_rect(rect, color, false, 2.0)
	n.draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, 13), title,
		HORIZONTAL_ALIGNMENT_LEFT, 55, 10, color)
	n.draw_string(ThemeDB.fallback_font, rect.position + Vector2(57, 13), "%d/%d" % [stacks, maximum],
		HORIZONTAL_ALIGNMENT_RIGHT, 26, 10, Color.WHITE)
	for i in maximum:
		var pip := Rect2(rect.position + Vector2(5 + i * (78.0 / maximum), 21), Vector2(78.0 / maximum - 3, 7))
		n.draw_rect(pip, color if i < stacks else Color("354352"))
	n.draw_set_transform(Vector2.ZERO)


func _proc_label(n: CanvasItem, u: Unit, title: String) -> void:
	if not u.visible or u.dead:
		return
	var zoom := maxf(Game.world.camera.zoom.x, 0.05)
	var alpha := clampf((dur - t) / 0.25, 0.0, 1.0)
	n.draw_set_transform(u.global_position + Vector2(0, u.bar_top() - u.lift), 0.0, Vector2.ONE / zoom)
	n.draw_rect(Rect2(-70, -62, 140, 24), Color(0.02, 0.04, 0.08, alpha * 0.95))
	n.draw_rect(Rect2(-70, -62, 140, 24), Color(col, alpha), false, 2.0)
	n.draw_string(ThemeDB.fallback_font, Vector2(-66, -46), title, HORIZONTAL_ALIGNMENT_CENTER, 132, 11, Color(1, 1, 1, alpha))
	n.draw_set_transform(Vector2.ZERO)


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


## Scorch: the hit leaves an ember on the target; a second later ("burn") it bursts into flame.
func _scorch(g: CanvasItem, f: float, tp: Vector2) -> void:
	var orange := Color(1.0, 0.5, 0.12)
	var at := _head(d.get("t"), tp)
	if k == "burn":
		soft(g, tp + Vector2(0, -35), 95.0, orange, 1.0 - f)
		for i in 7:
			var x := (i - 3) * 11.0
			var h := (40.0 + 25.0 * sin(i * 1.9)) * sin(clampf(f * 1.4, 0.0, 1.0) * PI)
			var base := tp + Vector2(x, -5)
			g.draw_line(base, base + Vector2(sin(t * 18.0 + i) * 5.0, -h), Color(orange.lerp(Color(1, 0.9, 0.4), i % 2), 0.9 * (1.0 - f)), 7.0, true)
		ring(g, tp, 25.0 + 60.0 * f, Color(orange, 1.0 - f), 4.0)
	else:
		var a := 1.0 - f
		soft(g, at, 26.0, orange, a)
		g.draw_circle(at, 4.0 + 2.0 * sin(t * 25.0), Color(1.0, 0.9, 0.5, a))


## Summon Aery: "out" flies from where the champion stood to the (moving) target in d.dur seconds, bursts on
## arrival and flutters around the target for d.linger seconds. "back" flies from there to the (moving)
## champion, slow at first and accelerating like the server's Aery (RuneState.AERY_BACK_*).
var _aery_p := Vector2.INF
var _aery_v := 250.0


func _aery_pos() -> Vector2:
	var bob := Vector2(0, -70.0 + sin(t * 14.0) * 4.0)
	if k == "back":
		return (_aery_p if _aery_p != Vector2.INF else Vector2(d.get("pos", _sp()))) + bob
	var fly := maxf(float(d.get("dur", 0.45)), 0.01)
	var goal := _tp()
	if t < fly:
		var u := t / fly
		return Vector2(d.get("pos", Vector2.ZERO)).lerp(goal, u) + bob + Vector2(0, -sin(u * PI) * 60.0)
	# Lingering: she circles the target.
	var an := (t - fly) * 5.0
	return goal + bob + Vector2(cos(an) * 34.0, sin(an) * 14.0 - 10.0)


func _aery_step(delta: float) -> void:
	if k != "back":
		return
	if _aery_p == Vector2.INF:
		_aery_p = Vector2(d.get("pos", _sp()))
	_aery_v += 1800.0 * delta
	_aery_p = _aery_p.move_toward(_sp(), _aery_v * delta)
	if _aery_p.distance_to(_sp()) <= 12.0 and t < dur - 0.2:
		dur = t + 0.2   # home: a short fade


func _aery(g: CanvasItem, f: float, _sp: Vector2, tp: Vector2) -> void:
	var c: Color = Color(0.45, 1.0, 0.7) if d.get("shield", false) else Color(0.6, 0.72, 1.0)
	var fly := float(d.get("dur", 0.45))
	var fade := clampf((dur - t) / 0.2, 0.0, 1.0)
	var p := _aery_pos()
	soft(g, p, 30.0, c, fade)
	# Wings: two pairs of fluttering petals.
	var flap := sin(t * 38.0)
	for side in [-1.0, 1.0]:
		var w1 := PackedVector2Array([p, p + Vector2(side * 15.0, -9.0 - flap * 6.0), p + Vector2(side * 18.0, -1.0 - flap * 3.0)])
		var w2 := PackedVector2Array([p, p + Vector2(side * 12.0, 5.0 + flap * 3.0), p + Vector2(side * 6.0, 8.0)])
		g.draw_colored_polygon(w1, Color(0.85, 0.92, 1.0, 0.85 * fade))
		g.draw_colored_polygon(w2, Color(c, 0.75 * fade))
	g.draw_circle(p, 5.5, Color(c.lightened(0.4), fade))
	g.draw_circle(p, 3.0, Color(1, 1, 1, fade))
	if k == "out" and t >= fly:
		# Arrival: a burst of light on the target (and a ring for a shield).
		var b := clampf((t - fly) / 0.4, 0.0, 1.0)
		if b < 1.0:
			var to := tp + Vector2(0, -45)
			soft(g, to, 70.0, c, 1.0 - b)
			g.draw_circle(to, 14.0 * (1.0 - b), Color(1, 1, 1, 1.0 - b))
			ring(g, tp, 25.0 + 65.0 * b, Color(c, 1.0 - b), 3.5)
			if d.get("shield", false):
				g.draw_arc(to, 46.0, 0.0, TAU, 32, Color(c, 0.8 * (1.0 - b)), 3.0, true)


## Arcane Comet: thrown from the champion (d.pos, where they stood) in a high arc, landing COMET_FLIGHT
## seconds later on d.tp, the spot where the target stood when the ability hit. It never follows the target.
const COMET_FLIGHT := 0.825
const COMET_RADIUS := 140.0


func _comet_from() -> Vector2:
	return Vector2(d.get("pos", _sp())) + Vector2(0, -80)


func _comet_land() -> Vector2:
	return Vector2(d.get("tp", d.get("pos", Vector2.ZERO)))


## Point on the comet's arc, u from 0 (leaving the champion) to 1 (impact).
func _comet_pos(u: float) -> Vector2:
	var a := _comet_from()
	var b := _comet_land()
	var height := 260.0 + 0.35 * a.distance_to(b)
	var ctrl := a.lerp(b, 0.5) + Vector2(0, -height * 2.0)
	u = clampf(u, 0.0, 1.0)
	return a.lerp(ctrl, u).lerp(ctrl.lerp(b, u), u)


func _comet(g: CanvasItem, f: float, _tp: Vector2) -> void:
	var land := _comet_land()
	var blue := Color(0.5, 0.65, 1.0)
	var violet := Color(0.8, 0.45, 1.0)
	if t < COMET_FLIGHT:
		var u := t / COMET_FLIGHT
		# Launch flash on the champion.
		if t < 0.2:
			var lf := 1.0 - t / 0.2
			soft(g, _comet_from(), 70.0, blue, lf)
			ring(g, Vector2(d.get("pos", _sp())), 30.0 + 90.0 * (1.0 - lf), Color(blue, lf), 4.0)
		# Tail: the last stretch of the arc, thinning out behind the head.
		for i in 14:
			var uu := u - i * 0.022
			if uu <= 0.0:
				break
			var q := _comet_pos(uu)
			g.draw_circle(q, 15.0 - i * 0.95, Color(blue.lerp(violet, i / 14.0), 0.75 - i * 0.05))
		var head := _comet_pos(u)
		soft(g, head, 52.0, blue, 1.0)
		g.draw_circle(head, 11.0, Color(0.85, 0.9, 1.0, 1.0))
		g.draw_circle(head, 6.0, Color(1, 1, 1, 1))
		# The impact circle fills in as it falls.
		ring(g, land, COMET_RADIUS, Color(blue, 0.35 + 0.45 * u), 3.0)
		ring(g, land, COMET_RADIUS * u, Color(violet, 0.5 * u), 2.0)
	else:
		var b := clampf((t - COMET_FLIGHT) / (dur - COMET_FLIGHT), 0.0, 1.0)
		var flash := 1.0 - clampf(b / 0.35, 0.0, 1.0)
		g.draw_circle(land + Vector2(0, -15), 40.0 * flash, Color(1, 1, 1, flash))
		soft(g, land + Vector2(0, -20), 170.0, blue, 1.0 - b)
		ring(g, land, 50.0 + 150.0 * b, Color(violet, 1.0 - b), 8.0)
		ring(g, land, 30.0 + 100.0 * b, Color(1, 1, 1, 0.8 * (1.0 - b)), 3.0)


func _comet_ground(f: float, _tp: Vector2) -> void:
	var land := _comet_land()
	if t < COMET_FLIGHT:
		# Shadow of the incoming comet on the ground.
		ring(self, land, COMET_RADIUS, Color(0.08, 0.06, 0.25, 0.35), 6.0)
	else:
		var b := clampf((t - COMET_FLIGHT) / 0.5, 0.0, 1.0)
		ring(self, land, 40.0 + 70.0 * b, Color(0.1, 0.05, 0.2, 0.5 * (1.0 - b)), 14.0)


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


# ------------------------------------------------- Season 2016-2017 keystones ---

## Thunderlord's Decree: one heavy strike from the sky onto the target, then lightning crawls out along the ground
## to the edge of the blast (250 units) and leaves a scorch ring.
func _thunderlord(n: CanvasItem, f: float, tp: Vector2, glowing: bool) -> void:
	var blue := Color(0.55, 0.8, 1.0)
	if not glowing:
		# The scorch mark on the ground.
		var a := 0.45 * (1.0 - f)
		ring(n, tp, 60.0 + 40.0 * minf(t / 0.2, 1.0), Color(0.08, 0.1, 0.18, a), 26.0)
		return
	var hit := tp + Vector2(0, -25)
	if t < 0.32:
		var a := 1.0 - t / 0.32
		bolt(n, tp + Vector2(30, -620), hit, int(t * 28.0) * 13 + 5, blue, 3.5, a * 0.8)
		bolt(n, tp + Vector2(-50, -560), hit, int(t * 28.0) * 7 + 91, Color(0.8, 0.9, 1.0), 1.8, a * 0.45)
	var fl := clampf(1.0 - t / 0.45, 0.0, 1.0)
	soft(n, hit, 90.0, blue, fl * 0.35)
	n.draw_circle(hit, 9.0 * fl, Color(0.65, 0.85, 1.0, fl * 0.65))
	if t > 0.08 and t < 0.7:
		var u := clampf((t - 0.08) / 0.3, 0.0, 1.0)
		for j in 6:
			var dir := Vector2.from_angle(j * TAU / 6.0 + 0.4) * Vector2(1.0, 0.5)
			bolt(n, tp, tp + dir * 250.0 * u, int(t * 30.0) + j * 41, blue, 2.0, 0.85 * (1.0 - clampf((t - 0.4) / 0.3, 0.0, 1.0)))
	ring(n, tp, 40.0 + 210.0 * minf(t / 0.35, 1.0), Color(blue, 0.9 * (1.0 - f)), 5.0)


## Fervor of Battle at full stacks: two crimson slashes cross on the target.
func _fervor(g: CanvasItem, f: float, tp: Vector2) -> void:
	var red := Color(1.0, 0.25, 0.15)
	var hit := tp + Vector2(0, -40)
	for i in 2:
		var lt := t - i * 0.07
		if lt < 0.0:
			continue
		var grow := clampf(lt / 0.12, 0.0, 1.0)
		var a := 1.0 - clampf((lt - 0.15) / 0.35, 0.0, 1.0)
		var dir := Vector2.from_angle(-0.7 if i == 0 else PI + 0.7)
		var from := hit - dir * 55.0
		g.draw_line(from, from + dir * 110.0 * grow, Color(red, 0.85 * a), 7.0, true)
		g.draw_line(from, from + dir * 110.0 * grow, Color(1, 0.9, 0.8, a), 2.0, true)
	soft(g, hit, 70.0, red, 0.7 * (1.0 - f))


## Courage of the Colossus: a golden bulwark slams up around the champion and fades.
func _courage(g: CanvasItem, f: float, sp: Vector2) -> void:
	var gold := Color(1.0, 0.8, 0.3)
	var up := minf(t / 0.18, 1.0)
	var a := up * (1.0 - clampf((t - 0.6) / 0.6, 0.0, 1.0))
	var center := sp + Vector2(0, -45)
	var pts := PackedVector2Array()
	for i in 9:
		pts.append(center + Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * Vector2(78, 90) * (0.7 + 0.3 * up))
	g.draw_polyline(pts, Color(gold, 0.95 * a), 5.0, true)
	for i in 8:
		g.draw_line(center, pts[i], Color(gold, 0.25 * a), 2.0, true)
	soft(g, center, 110.0, gold, 0.65 * a)
	ring(g, sp, 50.0 + 120.0 * up, Color(gold, 0.8 * (1.0 - up * 0.6) * a), 6.0)


## Stoneborn Pact: an earthen rune is carved under the branded champion.
func _stoneborn(n: CanvasItem, f: float, tp: Vector2, glowing: bool) -> void:
	var a := minf(t / 0.15, 1.0) * (1.0 - clampf((t - 0.5) / 0.4, 0.0, 1.0))
	var r := 70.0
	if glowing:
		ring(n, tp, r, Color(0.55, 0.95, 0.45, 0.8 * a), 4.0)
		soft(n, tp + Vector2(0, -10), 60.0, Color(0.5, 0.9, 0.4), 0.5 * a)
		return
	ring(n, tp, r, Color(0.35, 0.25, 0.15, 0.7 * a), 10.0)
	for i in 4:
		var an := i * TAU / 4.0 + t * 0.8
		var p := tp + Vector2(cos(an) * r * 0.55, sin(an) * r * 0.55 * 0.45)
		diamond(n, p + Vector2(0, 6), 18.0, 6.0, Color(0.6, 0.48, 0.32, a), 0.0)


## Strength of the Ages: a green surge rises through the champion.
func _strength(g: CanvasItem, f: float, sp: Vector2) -> void:
	var green := Color(0.45, 1.0, 0.5)
	for i in 3:
		var lt := clampf((t - i * 0.12) / 0.6, 0.0, 1.0)
		if lt <= 0.0 or lt >= 1.0:
			continue
		ring(g, sp + Vector2(0, -lt * 90.0), 40.0 + 20.0 * lt, Color(green, 0.8 * (1.0 - lt)), 4.0)
	soft(g, sp + Vector2(0, -45), 80.0, green, 0.6 * (1.0 - f))


## Bond of Stone: a chain of stone chips runs from the ally to the holder, who takes the blow.
func _bond(n: CanvasItem, f: float, sp: Vector2, tp: Vector2, glowing: bool) -> void:
	var a := 1.0 - f
	var from := tp + Vector2(0, -40)
	var to := sp + Vector2(0, -40)
	var steps := int(clampf(from.distance_to(to) / 40.0, 3.0, 25.0))
	if glowing:
		n.draw_line(from, to, Color(0.85, 0.85, 0.75, 0.35 * a), 6.0, true)
		soft(n, to, 50.0, Color(0.9, 0.85, 0.7), 0.6 * a)
		return
	for i in steps:
		var u := (i + 0.5) / steps
		var p := from.lerp(to, u) + Vector2(0, sin(u * PI) * -14.0)
		var s := 6.0
		n.draw_colored_polygon(PackedVector2Array([p + Vector2(-s, -s * 0.6), p + Vector2(s * 0.8, -s), p + Vector2(s, s * 0.7), p + Vector2(-s * 0.7, s)]),
			Color(0.55, 0.55, 0.58, a))


## Windspeaker's Blessing: a teal wind swirls up around the blessed ally.
func _windspeaker(g: CanvasItem, f: float, tp: Vector2) -> void:
	var teal := Color(0.55, 1.0, 0.95)
	var a := minf(t / 0.15, 1.0) * (1.0 - f)
	for i in 3:
		var base := t * 5.0 + i * TAU / 3.0
		var h := -15.0 - i * 28.0
		g.draw_set_transform(tp + Vector2(0, h), 0.0, Vector2(1.0, 0.4))
		g.draw_arc(Vector2.ZERO, 55.0 - i * 8.0, base, base + 2.2, 18, Color(teal, 0.85 * a), 4.0, true)
		g.draw_set_transform(Vector2.ZERO)
	soft(g, tp + Vector2(0, -45), 75.0, teal, 0.5 * a)
