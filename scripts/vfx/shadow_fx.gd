class_name ShadowFx
extends Node2D
## Visuals for XxTheRealShadowSniperKing2(FirstWasTaken)xX (characters/shadowsniper), played on every client.
##   ShadowFx.play(w, d)   one-shot effects, sent by ShadowKit as World.fx("ssk", d); d.k is the effect:
##       feathers, q, q_hit, w_ch, w_cres, w_circ, w_slam, chains, thorns, glass, howl, heart, r_hit, wings, wave,
##       reform, death
##   ShadowFx.state(w, d)  persistent state from the host ("ssk_state": who bleeds, who is hunted, takedowns),
##       drawn every frame by one Overlay node per world: bleeding, hunt eyes, claw trails, the ghost wolf,
##       the hunted screen tint, his eye trail, falling feathers, the 9 / 15 takedown looks, stealth heartbeat.
## Everything is procedural (no textures needed) except the optional "fx/death.png" symbol from his folder.

const CHAR := "shadowsniper"
const RED := Color(1.0, 0.08, 0.16)
const CRIMSON := Color(0.75, 0.02, 0.08)
const BLOOD := Color(0.42, 0.0, 0.04)
const INK := Color(0.03, 0.02, 0.03)
const DURS := {"feathers": 1.8, "q": 0.75, "q_hit": 1.0, "w_ch": 0.45, "w_cres": 0.7, "w_circ": 0.6, "w_slam": 0.75,
	"chains": 1.0, "thorns": 3.0, "glass": 0.8, "howl": 1.8, "heart": 1.2, "r_hit": 0.9, "wings": 0.7, "wave": 0.6,
	"reform": 1.2, "death": 2.2}
const GROUND := ["w_circ", "thorns"]

static var _add_mat: CanvasItemMaterial = null
static var _overlays := {}      # world instance id -> Overlay

var k := ""
var d := {}
var t := 0.0
var dur := 1.0
var rng := RandomNumberGenerator.new()
var glow: Node2D
var parts: Array = []           # generic particles: {p, v, life, age, kind, s, r, w}
var snap = null                 # afterimage frames for Q: [{tex, xf}]


static func add_mat() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


static func play(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var f := ShadowFx.new()
	f.setup(w, d)
	(w.under_layer if str(d.get("k", "")) in GROUND else w.fx_layer).add_child(f)
	f._sound(w)


static func state(w: World, d: Dictionary) -> void:
	overlay(w).states[int(d.get("c", 0))] = d


static func overlay(w: World) -> Overlay:
	var id := w.get_instance_id()
	var o = _overlays.get(id)
	if not is_instance_valid(o):
		o = Overlay.new()
		w.fx_layer.add_child(o)
		_overlays[id] = o
	return o


static func unit(id) -> Unit:
	if Game.world == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


## Where a unit's chest / head are drawn (the sprite stands on its position).
static func chest(u: Unit) -> Vector2:
	return u.global_position + Vector2(0, u.bar_top() * 0.55)


static func head(u: Unit) -> Vector2:
	return u.global_position + Vector2(0, u.bar_top() * 0.82)


static func shown(u: Unit) -> bool:
	return u != null and not u.dead and u.is_visible_in_tree()


func setup(_w: World, data: Dictionary) -> void:
	d = data
	k = str(d.get("k", ""))
	dur = float(d.get("dur", DURS.get(k, 1.0)))
	rng.seed = hash(str(d)) ^ Time.get_ticks_usec()
	z_index = 2 if k in GROUND else 8
	glow = Node2D.new()
	glow.material = add_mat()
	glow.draw.connect(_draw_glow)
	add_child(glow)
	match k:
		"feathers", "death":
			var n := int(d.get("n", 26 if k == "death" else 14))
			var c: Vector2 = d.get("p", Vector2.ZERO)
			for i in n:
				var a := rng.randf() * TAU
				var sp := rng.randf_range(80.0, 260.0) * (1.6 if k == "death" else 1.0)
				parts.append({"p": c + Vector2(rng.randf_range(-20, 20), rng.randf_range(-110, -20)),
					"v": Vector2.from_angle(a) * sp + Vector2(0, -rng.randf_range(40, 160)), "life": rng.randf_range(1.0, dur),
					"age": 0.0, "kind": "feather", "s": rng.randf_range(0.7, 1.35), "r": a, "w": rng.randf_range(-6.0, 6.0)})
		"q":
			_snapshot()
		"glass":
			var c: Vector2 = d.get("p", Vector2.ZERO)
			for i in 14:
				var a := rng.randf() * TAU
				parts.append({"p": c + Vector2(0, -60), "v": Vector2.from_angle(a) * rng.randf_range(120, 380), "life": rng.randf_range(0.4, 0.8),
					"age": 0.0, "kind": "shard", "s": rng.randf_range(6, 16), "r": a, "w": rng.randf_range(-12, 12)})
		"heart":
			var hu := unit(d.get("c", 0))
			var hc := chest(hu) if hu != null else Vector2.ZERO
			for i in 12:
				var a := rng.randf() * TAU
				parts.append({"p": hc, "v": Vector2.from_angle(a) * rng.randf_range(90, 260), "life": rng.randf_range(0.5, 0.9),
					"age": 0.0, "kind": "shard", "s": rng.randf_range(5, 12), "r": a, "w": rng.randf_range(-10, 10), "delay": 0.55})


## Q: copies the champion's current sprite frame so the afterimages look like him.
func _snapshot() -> void:
	var u := unit(d.get("c", 0))
	if u == null or u.sprite == null or u.sprite.sprite_frames == null:
		return
	var sp: AnimatedSprite2D = u.sprite
	var tex := sp.sprite_frames.get_frame_texture(sp.animation, sp.frame)
	if tex == null:
		return
	snap = {"tex": tex, "scale": sp.global_scale, "offset": sp.offset, "flip": sp.flip_h, "rel": sp.global_position - u.global_position,
		"centered": sp.centered}


func _sound(w: World) -> void:
	var file := ""
	var vol := 0.0
	var global := false
	match k:
		"howl":
			file = "sounds/howl.wav"
			vol = -4.0
			global = true      # the howl is heard across the whole map
		"heart", "reform":
			file = "sounds/heart.wav"
			vol = -3.0
		"wings":
			file = "sounds/wings.wav"
			vol = -4.0
		"q":
			file = "sounds/stab.wav"
			vol = -6.0
		"w_slam":
			file = "sounds/slam.wav"
			vol = -4.0
	if file == "":
		return
	var stream = w._load_sound(CHAR, file)
	if stream == null:
		return
	if global:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.volume_db = vol
		add_child(p)
		p.play()
	else:
		var p2 := AudioStreamPlayer2D.new()
		p2.stream = stream
		p2.volume_db = vol
		p2.max_distance = 2600.0
		add_child(p2)
		p2.global_position = d.get("p", Vector2.ZERO) if d.has("p") else _follow_pos()
		p2.play()


func _follow_pos() -> Vector2:
	var u := unit(d.get("c", d.get("u", 0)))
	return u.global_position if u != null else d.get("p", Vector2.ZERO)


func _process(delta: float) -> void:
	t += delta
	if t >= dur + 0.05:
		queue_free()
		return
	for p in parts:
		if float(p.get("delay", 0.0)) > t:
			continue
		p.age += delta
		match str(p.kind):
			"feather":
				p.v = p.v * pow(0.08, delta) + Vector2(sin(t * 5.0 + p.r) * 70.0, 70.0) * delta
				p.r += p.w * delta
			"shard":
				p.v *= pow(0.15, delta)
				p.r += p.w * delta
			"blood":
				p.v.y += 900.0 * delta
		p.p += p.v * delta
	queue_redraw()
	glow.queue_redraw()


# ---------------------------------------------------------------- drawing ---

func _draw() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	match k:
		"feathers", "death":
			_draw_parts(self, false)
		"q":
			_draw_q(f)
		"q_hit":
			_draw_q_hit(f, false)
		"w_ch":
			_draw_w_ch(f, false)
		"w_cres":
			_draw_crescent(f, false)
		"w_circ":
			_draw_w_circ(f, false)
		"w_slam":
			_draw_slam(f, false)
		"chains":
			_draw_chains(f)
		"thorns":
			_draw_thorns(f)
		"glass":
			_draw_parts(self, false)
		"howl":
			_draw_howl(f, false)
		"heart", "reform":
			_draw_heart(f, false)
		"r_hit":
			_draw_r_hit(f, false)
		"wings":
			_draw_wings(f, false)
		"wave":
			_draw_wave(f, false)


func _draw_glow() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	match k:
		"q":
			_draw_q_glow(f)
		"q_hit":
			_draw_q_hit(f, true)
		"w_ch":
			_draw_w_ch(f, true)
		"w_cres":
			_draw_crescent(f, true)
		"w_circ":
			_draw_w_circ(f, true)
		"w_slam":
			_draw_slam(f, true)
		"howl":
			_draw_howl(f, true)
		"heart", "reform":
			_draw_heart(f, true)
		"r_hit":
			_draw_r_hit(f, true)
		"wings":
			_draw_wings(f, true)
		"wave":
			_draw_wave(f, true)
		"glass":
			_draw_parts(glow, true)


## A soft glowing disc (additive layer): rings of decreasing alpha.
static func soft(n: CanvasItem, c: Vector2, r: float, col: Color, a: float) -> void:
	for i in 6:
		var s := 1.0 - i / 6.0
		n.draw_circle(c, r * s, Color(col, a * 0.22 * (1.0 - s * 0.6)))


static func feather(n: CanvasItem, c: Vector2, ang: float, s: float, a: float, rim := RED) -> void:
	var dir := Vector2.from_angle(ang)
	var side := dir.orthogonal()
	var L := 22.0 * s
	var W := 6.0 * s
	var pts := PackedVector2Array([c - dir * L * 0.5, c - dir * L * 0.2 + side * W, c + dir * L * 0.25 + side * W * 0.8,
		c + dir * L * 0.5, c + dir * L * 0.25 - side * W * 0.7, c - dir * L * 0.2 - side * W * 0.9])
	n.draw_colored_polygon(pts, Color(INK, a))
	pts.append(pts[0])
	n.draw_polyline(pts, Color(rim, 0.55 * a), 1.2, true)
	n.draw_line(c - dir * L * 0.6, c + dir * L * 0.45, Color(0.25, 0.22, 0.25, a), 1.0, true)


func _draw_parts(n: CanvasItem, add: bool) -> void:
	for p in parts:
		if float(p.get("delay", 0.0)) > t:
			continue
		var a := clampf(1.0 - float(p.age) / float(p.life), 0.0, 1.0)
		if a <= 0.0:
			continue
		match str(p.kind):
			"feather":
				feather(n, p.p, p.r, p.s, a)
			"shard":
				var dir := Vector2.from_angle(p.r)
				var pts := PackedVector2Array([p.p + dir * p.s, p.p + dir.orthogonal() * p.s * 0.45, p.p - dir * p.s * 0.6,
					p.p - dir.orthogonal() * p.s * 0.35])
				if add:
					n.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(RED, a), 1.5, true)
				else:
					n.draw_colored_polygon(pts, Color(0.05, 0.02, 0.05, a))
			"blood":
				n.draw_circle(p.p, p.s, Color(BLOOD, a))


# --- Q: a thin red line hangs on the dash, afterimages stay, the cut lands a beat late.

func _draw_q(f: float) -> void:
	var a: Vector2 = d.get("a", Vector2.ZERO)
	var b: Vector2 = d.get("b", a)
	var fade := 1.0 - smoothstep(0.55, 1.0, f)
	# Afterimages: three black copies with red eyes along the path.
	if snap != null:
		for i in 3:
			var u := (i + 1) / 4.0
			var pos := a.lerp(b, u)
			var al := fade * (0.75 - 0.18 * i) * (1.0 - smoothstep(0.2 + 0.15 * i, 0.75, f))
			if al <= 0.01:
				continue
			draw_set_transform(pos + snap.rel, 0.0, Vector2(-snap.scale.x if snap.flip else snap.scale.x, snap.scale.y))
			var tex: Texture2D = snap.tex
			var off: Vector2 = snap.offset - (tex.get_size() * 0.5 if snap.centered else Vector2.ZERO)
			draw_texture(tex, off, Color(0.02, 0.0, 0.02, al))
			draw_set_transform(Vector2.ZERO)
			var hd := pos + Vector2(0, -float(d.get("h", 150.0)) * 0.82)
			draw_circle(hd + Vector2(-5, 0), 2.4, Color(RED, al))
			draw_circle(hd + Vector2(5, 0), 2.4, Color(RED, al))
	draw_line(a, b, Color(INK, 0.5 * fade), 6.0, true)
	draw_line(a, b, Color(RED, fade), 1.6, true)


func _draw_q_glow(f: float) -> void:
	var a: Vector2 = d.get("a", Vector2.ZERO)
	var b: Vector2 = d.get("b", a)
	var fade := 1.0 - smoothstep(0.55, 1.0, f)
	glow.draw_line(a, b, Color(RED, 0.35 * fade), 10.0, true)
	glow.draw_line(a, b, Color(1.0, 0.5, 0.5, 0.6 * fade), 2.0, true)
	soft(glow, a, 60.0, CRIMSON, fade * (1.0 - f))
	soft(glow, b, 60.0, CRIMSON, fade)


func _draw_q_hit(f: float, add: bool) -> void:
	var p: Vector2 = d.get("p", Vector2.ZERO) + Vector2(0, -55)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var big := bool(d.get("x", false))
	var lt := t - 0.2          # the cut lands a beat late
	if lt < 0.0:
		return
	var g := clampf(lt / 0.6, 0.0, 1.0)
	var fade := 1.0 - g
	if big:
		# A huge red X on the enemy and the symbol for "death" behind it.
		var s := 95.0 * (0.8 + 0.25 * minf(g * 5.0, 1.0))
		var tex := Content.char_texture(CHAR, "fx/death.png")
		if not add and tex != null:
			var sz := Vector2(230, 230) * (1.0 + 0.15 * g)
			draw_texture_rect(tex, Rect2(p - sz * 0.5 + Vector2(0, -30), sz), false, Color(1, 1, 1, fade))
		for sgn: float in [-1.0, 1.0]:
			var axis := dir.rotated(sgn * PI / 4.0)
			var reveal := minf(g * 6.0, 1.0)
			var c0 := p - axis * s
			var c1 := p - axis * s + axis * 2.0 * s * reveal
			if add:
				glow.draw_line(c0, c1, Color(RED, 0.7 * fade), 18.0, true)
				glow.draw_line(c0, c1, Color(1, 0.7, 0.7, fade), 4.0, true)
			else:
				draw_line(c0, c1, Color(INK, 0.6 * fade), 12.0, true)
	elif add:
		var ax := dir.orthogonal()
		glow.draw_line(p - ax * 45.0, p + ax * 45.0, Color(RED, 0.8 * fade), 5.0, true)
	if not add:
		# The blood spray.
		var rr := RandomNumberGenerator.new()
		rr.seed = int(d.get("seed", 7))
		for i in 22:
			var ang := dir.angle() + rr.randf_range(-1.0, 1.0) * (1.3 if big else 0.9)
			var sp := rr.randf_range(80.0, 280.0)
			var tt := lt
			var q := p + Vector2.from_angle(ang) * sp * tt * (1.0 - 0.6 * tt) + Vector2(0, 380.0 * tt * tt)
			draw_circle(q, rr.randf_range(2.0, 5.5) * (1.0 - 0.5 * g), Color(BLOOD.lightened(0.1), fade))
		for i in 6:
			var q2: Vector2 = d.get("p", Vector2.ZERO) + Vector2(rr.randf_range(-40, 40), rr.randf_range(-12, 14))
			draw_set_transform(q2, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, rr.randf_range(6, 14) * minf(g * 3.0, 1.0), Color(BLOOD.darkened(0.3), 0.7 * fade))
			draw_set_transform(Vector2.ZERO)


# --- W: the light dims, a black sun bleeds above him; a huge crimson crescent moon; the eclipse circle.

func _draw_w_ch(f: float, add: bool) -> void:
	var u := unit(d.get("c", 0))
	if u == null:
		return
	var c := u.global_position
	var a := sin(f * PI)
	var sun := head(u) + Vector2(0, -95)
	if not add:
		# Darkness around him (the light dims).
		for i in 8:
			var r := 380.0 * (1.0 - i / 8.0)
			draw_circle(c, r, Color(0, 0, 0, 0.06 * a))
		draw_circle(sun, 26.0, Color(0.0, 0.0, 0.0, a))
		for i in 7:
			var ang := TAU * i / 7.0 + t * 1.5
			var p0 := sun + Vector2.from_angle(ang) * 26.0
			draw_line(p0, p0 + Vector2(0, 10.0 + 14.0 * fmod(t * 2.0 + i * 0.37, 1.0)), Color(BLOOD, a), 2.0, true)
	else:
		soft(glow, sun, 70.0, CRIMSON, a)
		glow.draw_arc(sun, 28.0, 0, TAU, 40, Color(RED, a), 4.0, true)


func _crescent_pts(c: Vector2, dir: Vector2, r0: float, r1: float, ang: float, sweep: float) -> PackedVector2Array:
	# A crescent band (thin at the tips, full in the middle) from the left tip up to `sweep` (0..1) of the way.
	var pts := PackedVector2Array()
	var half := deg_to_rad(ang) * 0.5
	var n := 28
	var mid := (r0 + r1) * 0.5
	var outer := []
	var inner := []
	for i in n + 1:
		var u := float(i) / n
		if u > sweep:
			break
		var th := -half + 2.0 * half * u
		var thick := 0.08 + 0.92 * sin(u * PI)
		var ro := mid + (r1 - mid) * thick
		var ri := mid - (mid - r0) * thick
		outer.append(c + dir.rotated(th) * ro)
		inner.append(c + dir.rotated(th) * ri)
	for p in outer:
		pts.append(p)
	inner.reverse()
	for p in inner:
		pts.append(p)
	return pts


func _draw_crescent(f: float, add: bool) -> void:
	var c: Vector2 = d.get("p", Vector2.ZERO)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var r0 := float(d.get("r0", 200.0))
	var r1 := float(d.get("r1", 340.0))
	var ang := float(d.get("ang", 100.0))
	var sweep := clampf(t / 0.16, 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.35, 1.0, f)
	var pts := _crescent_pts(c, dir, r0, r1, ang, sweep)
	if pts.size() < 4:
		return
	if add:
		glow.draw_colored_polygon(pts, Color(RED, 0.35 * fade))
		var edge := _crescent_pts(c, dir, r1 - 14.0, r1, ang, sweep)
		if edge.size() >= 4:
			glow.draw_colored_polygon(edge, Color(1.0, 0.55, 0.55, 0.6 * fade))
		# The bright leading edge of the sweep.
		var half := deg_to_rad(ang) * 0.5
		var th := -half + 2.0 * half * sweep
		var mid := (r0 + r1) * 0.5
		if sweep < 1.0:
			glow.draw_line(c + dir.rotated(th) * (mid - 50.0), c + dir.rotated(th) * (mid + 50.0), Color(1, 0.8, 0.8, 0.9), 6.0, true)
	else:
		draw_colored_polygon(pts, Color(CRIMSON.darkened(0.4), 0.55 * fade))
		var inner := _crescent_pts(c, dir, r0 + (r1 - r0) * 0.35, r1 - (r1 - r0) * 0.35, ang * 0.8, sweep)
		if inner.size() >= 4:
			draw_colored_polygon(inner, Color(0.05, 0.0, 0.02, 0.45 * fade))
		# Blood flung off the tips.
		var rr := RandomNumberGenerator.new()
		rr.seed = 3
		var half2 := deg_to_rad(ang) * 0.5
		for i in 16:
			var th2 := -half2 + 2.0 * half2 * rr.randf()
			if (th2 + half2) / (2.0 * half2) > sweep:
				continue
			var rad := rr.randf_range(r0, r1)
			var q := c + dir.rotated(th2) * (rad + 40.0 * f) + Vector2(0, 120.0 * f * f)
			draw_circle(q, rr.randf_range(2.0, 4.5), Color(BLOOD, fade))


func _draw_w_circ(f: float, add: bool) -> void:
	var c: Vector2 = d.get("p", Vector2.ZERO)
	var r := float(d.get("r", 200.0))
	var cracked := bool(d.get("up", false))
	var spin := t * 2.6
	if not add:
		draw_circle(c, r, Color(0.05, 0.0, 0.02, 0.28))
		# The spinning ring of thorns.
		var n := 26
		for i in n:
			var a0 := spin + TAU * i / n
			var p0 := c + Vector2.from_angle(a0) * r
			var tip := c + Vector2.from_angle(a0 + 0.12) * (r + 22.0)
			var tip2 := c + Vector2.from_angle(a0 - 0.05) * (r - 18.0)
			draw_colored_polygon(PackedVector2Array([p0 + Vector2.from_angle(a0 + PI / 2) * 7.0, tip, p0 - Vector2.from_angle(a0 + PI / 2) * 7.0]), INK)
			draw_colored_polygon(PackedVector2Array([p0 + Vector2.from_angle(a0 + PI / 2) * 5.0, tip2, p0 - Vector2.from_angle(a0 + PI / 2) * 5.0]), INK)
		draw_arc(c, r, 0, TAU, 64, Color(INK, 0.95), 7.0, true)
		draw_arc(c, r * 0.94, -spin, -spin + TAU, 64, Color(INK, 0.6), 3.0, true)
	else:
		glow.draw_arc(c, r, 0, TAU, 64, Color(RED, 0.65), 3.0, true)
		glow.draw_arc(c, r * (1.0 - f), 0, TAU, 48, Color(RED, 0.35 + 0.4 * f), 2.0, true)
	# The blood-red eclipse above the circle, closing over the 0.6s.
	var e := c + Vector2(0, -220)
	var er := 54.0
	if add:
		soft(glow, e, er * 2.2, CRIMSON, 0.9)
		glow.draw_circle(e, er, Color(RED, 0.75))
	else:
		var off := er * 2.1 * (1.0 - f)
		draw_circle(e + Vector2(off, -off * 0.3), er * 1.02, Color(0, 0, 0, 1.0))
		if cracked:
			var rr := RandomNumberGenerator.new()
			rr.seed = 11
			for i in 6:
				var a0 := rr.randf() * TAU
				var p0 := e + Vector2.from_angle(a0) * er * 0.2
				var p1 := e + Vector2.from_angle(a0 + 0.3) * er * 0.65
				var p2 := e + Vector2.from_angle(a0 - 0.1) * er
				draw_polyline(PackedVector2Array([p0, p1, p2]), Color(RED, 0.9), 2.0, true)
				draw_line(p2, p2 + Vector2(0, 12.0 + 40.0 * fmod(t * 1.7 + i * 0.3, 1.0)), Color(BLOOD.lightened(0.15), 0.9), 2.5, true)


func _draw_slam(f: float, add: bool) -> void:
	var c: Vector2 = d.get("p", Vector2.ZERO)
	var r := float(d.get("r", 200.0))
	var hit := clampf(t / 0.08, 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.15, 1.0, f)
	var w := r * 0.8 * (1.0 - 0.5 * f)
	var top := c + Vector2(0, -900.0 * (1.0 - 0.0 * hit))
	var pts := PackedVector2Array([top + Vector2(-w * 0.35, 0), top + Vector2(w * 0.35, 0), c + Vector2(w, 0), c + Vector2(-w, 0)])
	if add:
		glow.draw_colored_polygon(pts, Color(RED, 0.4 * fade))
		var core := PackedVector2Array([top + Vector2(-w * 0.12, 0), top + Vector2(w * 0.12, 0), c + Vector2(w * 0.3, 0), c + Vector2(-w * 0.3, 0)])
		glow.draw_colored_polygon(core, Color(1.0, 0.6, 0.6, 0.6 * fade))
		glow.draw_arc(c, r * (0.6 + 0.9 * f), 0, TAU, 64, Color(RED, fade), 6.0 * fade + 1.0, true)
	else:
		draw_colored_polygon(pts, Color(0, 0, 0, 0.55 * fade))
		draw_set_transform(c, 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, r * (0.5 + 0.6 * f), Color(0, 0, 0, 0.35 * fade))
		draw_set_transform(Vector2.ZERO)


static func chain_link(n: CanvasItem, p: Vector2, ang: float, s: float, a: float) -> void:
	n.draw_set_transform(p, ang, Vector2(1.0, 0.55))
	n.draw_arc(Vector2.ZERO, s, 0, TAU, 14, Color(0.0, 0.0, 0.0, a), 3.4, true)
	n.draw_arc(Vector2.ZERO, s, PI * 1.1, PI * 1.6, 6, Color(0.55, 0.5, 0.55, a * 0.8), 1.2, true)
	n.draw_set_transform(Vector2.ZERO)


func _draw_chains(f: float) -> void:
	# Black chains wrapped around the stunned enemy for the length of the stun.
	var u := unit(d.get("u", 0))
	if u == null or u.dead:
		return
	var c := u.global_position
	var h := -u.bar_top()
	var a := minf(t / 0.1, 1.0) * (1.0 - smoothstep(0.85, 1.0, f))
	for band in 3:
		var y := -h * (0.28 + 0.2 * band)
		var rx := u.radius * 0.8
		var tilt := 0.18 * (band - 1)
		# The front half of a chain band wrapped around him: a heavy black line with steel glints on the links.
		var pts := PackedVector2Array()
		for i in 17:
			var th := PI * i / 16.0
			pts.append(c + Vector2(cos(th) * rx, y + sin(th) * rx * 0.32 + cos(th) * rx * tilt))
		draw_polyline(pts, Color(0, 0, 0, a), 7.0, true)
		for i in range(1, 16, 2):
			var p: Vector2 = pts[i]
			var q: Vector2 = pts[i + 1]
			draw_line(p.lerp(q, 0.2), p.lerp(q, 0.8), Color(0.62, 0.58, 0.64, 0.85 * a), 2.0, true)
		draw_circle(pts[8] + Vector2(0, 3), 5.0, Color(0, 0, 0, a))


func _draw_thorns(f: float) -> void:
	# Thorned chains dragging behind a slowed enemy.
	var u := unit(d.get("u", 0))
	if u == null or u.dead:
		return
	var c := u.global_position
	var back: Vector2 = d.get("last", c) - c
	if back.length() < 2.0:
		back = Vector2(0, 1) * 2.0
	d.last = c.lerp(d.get("last", c), 0.9)
	var dir := back.normalized()
	var a := 1.0 - smoothstep(0.85, 1.0, f)
	for side: float in [-1.0, 1.0]:
		var start := c + dir.orthogonal() * side * u.radius * 0.5
		for i in 9:
			var p := start + dir * (12.0 * i + 8.0) + dir.orthogonal() * sin(i * 1.3 + t * 6.0) * 4.0
			chain_link(self, p, dir.angle() + (PI / 2 if i % 2 else 0.0), 5.0, a)
			if i % 2 == 0:
				var tp := p + dir.orthogonal() * side * 9.0
				draw_colored_polygon(PackedVector2Array([p, tp + dir * 3.0, p + dir * 5.0]), Color(INK, a))


# --- E: the ghost wolf howls at a blood moon.

const WOLF_SIT := [Vector2(-0.35, 0), Vector2(-0.55, -0.05), Vector2(-0.66, -0.17), Vector2(-0.5, -0.13), Vector2(-0.38, -0.27),
	Vector2(-0.3, -0.47), Vector2(-0.18, -0.64), Vector2(-0.1, -0.8), Vector2(-0.07, -0.98), Vector2(0.0, -0.86), Vector2(0.05, -1.0),
	Vector2(0.09, -0.86), Vector2(0.15, -0.88), Vector2(0.31, -1.05), Vector2(0.36, -1.02), Vector2(0.25, -0.92), Vector2(0.33, -0.9),
	Vector2(0.21, -0.81), Vector2(0.13, -0.67), Vector2(0.17, -0.46), Vector2(0.19, -0.2), Vector2(0.22, 0), Vector2(0.1, 0),
	Vector2(0.08, -0.22), Vector2(0.0, -0.2), Vector2(-0.1, -0.07), Vector2(-0.05, 0)]
const WOLF_RUN := [Vector2(-0.62, -0.47), Vector2(-0.45, -0.52), Vector2(-0.3, -0.57), Vector2(0.1, -0.6), Vector2(0.25, -0.64),
	Vector2(0.31, -0.78), Vector2(0.37, -0.67), Vector2(0.43, -0.77), Vector2(0.46, -0.66), Vector2(0.64, -0.6), Vector2(0.62, -0.53),
	Vector2(0.43, -0.51), Vector2(0.35, -0.42), Vector2(0.52, -0.25), Vector2(0.58, -0.17), Vector2(0.47, -0.19), Vector2(0.3, -0.34),
	Vector2(0.1, -0.38), Vector2(-0.15, -0.37), Vector2(-0.36, -0.21), Vector2(-0.52, -0.12), Vector2(-0.54, -0.19),
	Vector2(-0.41, -0.31), Vector2(-0.43, -0.43)]


## Draws a wolf silhouette: `pts` in a unit box (height 1, feet at y=0), scaled to `size` px, facing +x (or -x when flip).
static func wolf(n: CanvasItem, pts: Array, at: Vector2, size: float, flip: bool, col: Color, eye_col: Color, edge_col := Color(0, 0, 0, 0),
		squash := 1.0) -> void:
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(at + Vector2(p.x * (-1.0 if flip else 1.0) * size, p.y * size * squash))
	if col.a > 0.0:
		n.draw_colored_polygon(poly, col)
	if edge_col.a > 0.0:
		poly.append(poly[0])
		n.draw_polyline(poly, edge_col, 2.5, true)
	if eye_col.a > 0.0:
		var ep := Vector2(0.17, -0.9) if pts.size() > 25 else Vector2(0.46, -0.6)
		n.draw_circle(at + Vector2(ep.x * (-1.0 if flip else 1.0) * size, ep.y * size * squash), maxf(size * 0.022, 2.0), eye_col)


## Draws frame `idx` of a wolf strip from his fx folder ("wolf_howl" / "wolf_run", one row facing right) standing on
## `feet`, `height` px tall. Returns false when the texture is missing (callers fall back to the polygon wolf).
static func wolf_frame(n: CanvasItem, name: String, frames: int, idx: int, feet: Vector2, height: float, flip: bool, col: Color,
		squash := 1.0) -> bool:
	var tex := Content.char_texture(CHAR, "fx/%s.webp" % name)
	if tex == null:
		return false
	var fw := tex.get_width() / float(frames)
	var fh := float(tex.get_height())
	var s := height / fh
	n.draw_set_transform(feet, 0.0, Vector2(-s if flip else s, s * squash))
	n.draw_texture_rect_region(tex, Rect2(-fw * 0.5, -fh, fw, fh), Rect2(fw * clampi(idx, 0, frames - 1), 0, fw, fh), col)
	n.draw_set_transform(Vector2.ZERO)
	return true


func _draw_howl(f: float, add: bool) -> void:
	var u := unit(d.get("c", 0))
	var c: Vector2 = u.global_position if u != null else d.get("p", Vector2.ZERO)
	var rise := smoothstep(0.0, 0.35, f)
	var fade := 1.0 - smoothstep(0.7, 1.0, f)
	var size := 360.0 * (0.85 + 0.15 * rise)
	var at := c + Vector2(-40, 20)
	var moon := c + Vector2(130, -470)
	var idx := int(clampf(f / 0.6, 0.0, 1.0) * 13.0)
	if add:
		soft(glow, moon, 150.0, CRIMSON, fade)
		glow.draw_circle(moon, 62.0, Color(RED, 0.65 * fade))
		if not wolf_frame(glow, "wolf_howl", 14, idx, at, size, false, Color(1.0, 0.2, 0.2, 0.16 * fade * rise)):
			wolf(glow, WOLF_SIT, at, size, false, Color(0, 0, 0, 0), Color(RED, fade), Color(RED, 0.45 * fade * rise))
		# The howl ripples out.
		for i in 3:
			var g := fmod(f * 2.0 + i / 3.0, 1.0)
			glow.draw_arc(at + Vector2(0.32 * size, -1.0 * size), 40.0 + 260.0 * g, -PI * 0.5, PI * 0.15, 24, Color(RED, 0.4 * (1.0 - g) * fade), 3.0, true)
	else:
		draw_circle(moon, 60.0, Color(0.4, 0.0, 0.03, 0.85 * fade))
		if not wolf_frame(self, "wolf_howl", 14, idx, at, size, false, Color(1, 1, 1, 0.72 * fade * rise)):
			for i in 4:
				wolf(self, WOLF_SIT, at + Vector2(sin(t * 3.0 + i) * 4.0, 0), size * (1.0 + 0.02 * i), false, Color(0.0, 0.0, 0.02, 0.2 * fade * rise),
					Color(0, 0, 0, 0))


# --- R: the black heart cracks and shatters; the giant eye; the wings; the wave.

static func heart_poly(c: Vector2, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 40:
		var th := TAU * i / 40.0
		var x := 16.0 * pow(sin(th), 3)
		var y := -(13.0 * cos(th) - 5.0 * cos(2 * th) - 2.0 * cos(3 * th) - cos(4 * th))
		pts.append(c + Vector2(x, y) * s / 16.0)
	return pts


func _draw_heart(f: float, add: bool) -> void:
	var u := unit(d.get("c", 0))
	if u == null:
		return
	var c := chest(u) + Vector2(0, -6)
	var reform := k == "reform"
	# Grows, beats, cracks, breaks (reform: pieces itself together first, then breaks again).
	var s := 22.0 * smoothstep(0.0, 0.2, f) * (1.0 + 0.12 * sin(t * 26.0))
	var broken := 0.55
	if reform:
		s = 22.0
	if not add:
		if t < broken and s > 2.0:
			var hp := heart_poly(c, s)
			draw_colored_polygon(hp, Color(0.02, 0.0, 0.01, 1.0))
			hp.append(hp[0])
			draw_polyline(hp, Color(CRIMSON, 0.9), 2.0, true)
			var crack := clampf((t - (0.35 if not reform else 0.4)) / 0.2, 0.0, 1.0)
			if crack > 0.0:
				draw_polyline(PackedVector2Array([c + Vector2(-2, -s * 0.6), c + Vector2(4, -s * 0.2), c + Vector2(-5, s * 0.15),
					c + Vector2(2, s * 0.6 * crack)]), Color(RED, 1.0), 2.0, true)
		else:
			# Darkness pours out and swallows him.
			var g := clampf((t - broken) / 0.6, 0.0, 1.0)
			for i in 10:
				var a0 := TAU * i / 10.0
				var p := c + Vector2.from_angle(a0) * 50.0 * g + Vector2(0, 60.0 * g * g)
				draw_circle(p, 24.0 * (1.0 - 0.5 * g), Color(0, 0, 0, 0.5 * (1.0 - g)))
			draw_circle(u.global_position + Vector2(0, -60), 90.0 * g, Color(0, 0, 0, 0.35 * (1.0 - g)))
		_draw_parts(self, false)
	else:
		if t < broken:
			soft(glow, c, 50.0, CRIMSON, 0.9)
		else:
			soft(glow, c, 80.0, RED, 1.0 - clampf((t - broken) / 0.3, 0.0, 1.0))
		_draw_parts(glow, true)


func _draw_r_hit(f: float, add: bool) -> void:
	var p: Vector2 = d.get("p", Vector2.ZERO) + Vector2(0, -55)
	var c: Vector2 = d.get("from", p)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var open := smoothstep(0.0, 0.25, f) * (1.0 - smoothstep(0.7, 1.0, f))
	# A giant red eye opens behind him.
	var e := c + Vector2(0, -150) - dir * 40.0
	var ew := 150.0
	var eh := 46.0 * open
	var lid := PackedVector2Array()
	for i in 24:
		var u := float(i) / 23.0
		lid.append(e + Vector2(-ew + 2.0 * ew * u, -eh * sin(u * PI)))
	for i in 24:
		var u := float(i) / 23.0
		lid.append(e + Vector2(ew - 2.0 * ew * u, eh * sin(u * PI)))
	if add:
		if eh > 1.0:
			glow.draw_colored_polygon(lid, Color(RED, 0.5 * open))
			soft(glow, e, ew * 1.2, CRIMSON, open)
	else:
		if eh > 1.0:
			draw_colored_polygon(lid, Color(0.3, 0.0, 0.03, 0.85 * open))
			draw_set_transform(e, 0.0, Vector2(0.35, 1.0))
			draw_circle(Vector2.ZERO, eh * 0.95, Color(0, 0, 0, open))
			draw_set_transform(Vector2.ZERO)
	# Three red slashes for the triple damage.
	for i in 3:
		var st := 0.12 + 0.07 * i
		var g := clampf((t - st) / 0.12, 0.0, 1.0)
		if g <= 0.0:
			continue
		var fade := 1.0 - smoothstep(0.5, 1.0, f)
		var ax := dir.rotated(-0.9 + 0.25 * i)
		var off := dir.orthogonal() * (-26.0 + 26.0 * i)
		var a0 := p + off - ax * 80.0
		var a1 := a0 + ax * 160.0 * g
		if add:
			glow.draw_line(a0, a1, Color(RED, 0.8 * fade), 12.0, true)
			glow.draw_line(a0, a1, Color(1, 0.75, 0.75, fade), 3.0, true)
		else:
			draw_line(a0, a1, Color(0, 0, 0, 0.5 * fade), 8.0, true)


func _draw_wings(f: float, add: bool) -> void:
	# Enormous black feathered wings, exactly as wide as the hitbox (d.span), across the dash direction.
	var u := unit(d.get("c", 0))
	if u == null:
		return
	var c := chest(u)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var span := float(d.get("span", 400.0)) * 0.5
	var open := smoothstep(0.0, 0.25, f)
	var fade := 1.0 - smoothstep(0.65, 1.0, f)
	if open < 0.05:
		return
	var side := dir.orthogonal()
	for sgn: float in [-1.0, 1.0]:
		var root := c + side * sgn * 14.0
		for i in 9:
			var u2 := i / 8.0
			# Feathers fan out from the shoulder: the long primaries at the tip, sweeping back from the dash.
			var reach := span * (0.45 + 0.55 * u2) * open
			var tip := root + side * sgn * reach - dir * (30.0 + 55.0 * u2 * u2) + Vector2(0, -50.0 * sin(u2 * PI) - 10.0)
			var base := root + side * sgn * reach * 0.15 + Vector2(0, -6.0 * i)
			var wv := (14.0 - 6.0 * u2) * (0.6 + 0.4 * open)
			var nrm := (tip - base).orthogonal().normalized() * wv
			var pts := PackedVector2Array([base + nrm, tip, base - nrm])
			if add:
				glow.draw_polyline(PackedVector2Array([base + nrm, tip, base - nrm]), Color(RED, 0.55 * fade), 2.0, true)
			else:
				draw_colored_polygon(pts, Color(0.02, 0.01, 0.025, 0.95 * fade))
		if not add:
			# Coverts: the solid inner wing.
			var inner := PackedVector2Array([c, c + side * sgn * span * 0.55 * open + Vector2(0, -60), c + side * sgn * span * 0.4 * open - dir * 50.0 + Vector2(0, -10)])
			draw_colored_polygon(inner, Color(0.01, 0.0, 0.015, 0.95 * fade))


func _draw_wave(f: float, add: bool) -> void:
	# A wide crimson wave rolls out in front of where he stops (the 400 x 250 hitbox).
	var c: Vector2 = d.get("p", Vector2.ZERO)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var w := float(d.get("w", 400.0)) * 0.5
	var len := float(d.get("len", 250.0))
	var g := smoothstep(0.0, 0.6, f)
	var fade := 1.0 - smoothstep(0.45, 1.0, f)
	var side := dir.orthogonal()
	var front := c + dir * len * g
	var pts := PackedVector2Array()
	for i in 13:
		var u := float(i) / 12.0
		pts.append(front + side * (-w + 2.0 * w * u) - dir * 30.0 * pow(abs(u - 0.5) * 2.0, 2.0))
	var back := pts.duplicate()
	back.reverse()
	var band := PackedVector2Array(pts)
	for p in back:
		band.append(p - dir * 70.0)
	if add:
		glow.draw_colored_polygon(band, Color(RED, 0.4 * fade))
		glow.draw_polyline(pts, Color(1, 0.6, 0.6, 0.8 * fade), 4.0, true)
	else:
		draw_colored_polygon(band, Color(CRIMSON.darkened(0.5), 0.5 * fade))


# ================================================================== overlay ===

## One per world, on every client: draws his always-on visuals from the host's "ssk_state" and unit flags.
class Overlay extends Node2D:
	var states := {}          # champion net_id -> {"c", "b": [ids], "h": [ids], "td", "tb"}
	var drops: Array = []     # {p, v, life, age, s, black}
	var marks: Array = []     # claw marks on the ground (local hunter only): {p, ang, age}
	var trails := {}          # champion id -> Array of eye positions
	var feathers: Array = []  # ambient falling feathers {p, v, age, life, r, s}
	var glow: Node2D
	var ground: Node2D
	var tint: Control
	var _claw_t := 0.0
	var _feather_t := 0.0
	var _last := {}           # unit id -> last position (velocity on clients)

	func _ready() -> void:
		z_index = 7
		glow = Node2D.new()
		glow.material = ShadowFx.add_mat()
		glow.draw.connect(_draw_glow)
		add_child(glow)
		# Things on the ground (claw marks, blood pools, the wolf shadow, the running ghost wolf) go under the units.
		ground = Node2D.new()
		ground.draw.connect(_draw_ground)
		if Game.world != null:
			Game.world.under_layer.add_child(ground)
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		tint = Control.new()
		tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tint.draw.connect(_draw_tint)
		layer.add_child(tint)

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()

	func _states_of(key: String) -> Array:
		var out := []
		for c in states:
			var s: Dictionary = states[c]
			for id in s.get(key, []):
				out.append([int(id), s])
		return out

	func _process(delta: float) -> void:
		var w = Game.world
		if w == null:
			return
		# Bleeding enemies drip dark blood that gives off black smoke; the lower their health, the heavier.
		for pair in _states_of("b"):
			var u := ShadowFx.unit(pair[0])
			if not ShadowFx.shown(u):
				continue
			var miss: float = clampf(1.0 - u.hp / maxf(u.stats.max_hp, 1.0), 0.0, 1.0)
			var rate: float = 4.0 + 46.0 * miss * miss
			if randf() < rate * delta:
				var top := u.bar_top()
				drops.append({"p": u.global_position + Vector2(randf_range(-u.radius * 0.4, u.radius * 0.4), top * randf_range(0.25, 0.7)),
					"v": Vector2(randf_range(-20, 20), randf_range(-30, 10)), "age": 0.0, "life": 0.9, "s": randf_range(2.0, 3.5 + 3.0 * miss),
					"black": bool(pair[1].get("tb", false)), "fy": u.global_position.y + randf_range(-6, 10)})
		for dp in drops:
			dp.age += delta
			if dp.p.y < dp.fy:
				dp.v.y += 700.0 * delta
				dp.p += dp.v * delta
			else:
				dp.v = Vector2.ZERO
		drops = drops.filter(func(x): return x.age < x.life)
		# Claw marks toward marked champions and the ghost wolf (the hunter's own client only).
		var me = w.local_champion
		_claw_t -= delta
		if is_instance_valid(me) and states.has(me.net_id) and _claw_t <= 0.0:
			_claw_t = 0.22
			for id in states[me.net_id].get("h", []):
				var tu := ShadowFx.unit(id)
				if tu == null or tu.dead:
					continue
				var to: Vector2 = tu.global_position - me.global_position
				if to.length() < 150.0:
					continue
				var step := fmod(Time.get_ticks_msec() / 1000.0 * 1.6, 1.0)
				var dist := minf(110.0 + 520.0 * step, to.length() - 60.0)
				marks.append({"p": me.global_position + to.normalized() * dist, "ang": to.angle(), "age": 0.0})
		for m in marks:
			m.age += delta
		marks = marks.filter(func(x): return x.age < 1.4)
		# Ambient feathers falling from him; his eye leaves a red trail.
		_feather_t -= delta
		for c in states:
			var ch := ShadowFx.unit(c)
			if not ShadowFx.shown(ch):
				trails.erase(c)
				continue
			if _feather_t <= 0.0:
				feathers.append({"p": ch.global_position + Vector2(randf_range(-50, 50), ch.bar_top() * randf_range(0.6, 1.1)),
					"v": Vector2(randf_range(-15, 15), 40.0), "age": 0.0, "life": 1.6, "r": randf() * TAU, "s": randf_range(0.6, 0.95),
					"fy": ch.global_position.y + randf_range(-4, 12)})
			# The eye trail: points live 0.3 s, so it only shows while he moves.
			var tr: Array = trails.get(c, [])
			var eye := ShadowFx.head(ch) + Vector2(-6.0 * ch.facing, 2.0)
			var tnow := Time.get_ticks_msec() / 1000.0
			if tr.is_empty() or tr[-1][0].distance_to(eye) > 4.0:
				tr.append([eye, tnow])
			while not tr.is_empty() and tnow - float(tr[0][1]) > 0.3:
				tr.pop_front()
			trails[c] = tr
		if _feather_t <= 0.0:
			_feather_t = 0.32
		for fe in feathers:
			fe.age += delta
			if fe.p.y < fe.fy:
				fe.p += (fe.v + Vector2(sin(fe.age * 4.0 + fe.r) * 30.0, 0)) * delta
				fe.r += delta * 2.0
		feathers = feathers.filter(func(x): return x.age < x.life)
		for c in states.keys():
			if ShadowFx.unit(c) == null:
				states.erase(c)
		queue_redraw()
		glow.queue_redraw()
		tint.queue_redraw()
		if is_instance_valid(ground):
			ground.queue_redraw()

	func _draw_ground() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		for m in marks:
			var a: float = (1.0 - m.age / 1.4) * minf(m.age * 6.0, 1.0)
			var dir := Vector2.from_angle(m.ang)
			for i in 3:
				var off := dir.orthogonal() * (i - 1) * 9.0
				ground.draw_line(m.p + off - dir * 16.0, m.p + off + dir * 16.0 + dir.orthogonal() * 4.0, Color(0.6, 0.0, 0.05, 0.8 * a), 3.0, true)
		for dp in drops:
			if dp.v != Vector2.ZERO:
				continue
			var a: float = 1.0 - dp.age / dp.life
			var col := Color(0.03, 0.0, 0.02, a) if dp.black else Color(ShadowFx.BLOOD, a)
			ground.draw_set_transform(dp.p, 0.0, Vector2(1.0, 0.45))
			ground.draw_circle(Vector2.ZERO, dp.s * 1.8, col)
			ground.draw_set_transform(Vector2.ZERO)
		for c in states:
			var s: Dictionary = states[c]
			var ch := ShadowFx.unit(c)
			if not ShadowFx.shown(ch):
				continue
			# 9 takedowns: a wolf shadow on the ground far too big for him.
			if int(s.get("td", 0)) >= 9:
				var moving: bool = ch.global_position.distance_to(_last.get(c, ch.global_position)) > 0.5
				var flip: bool = ch.facing < 0
				var fr := int(now * 14.0) % 10 if moving else 0
				if not ShadowFx.wolf_frame(ground, "wolf_run", 10, fr, ch.global_position + Vector2(0, 14), 300.0, flip, Color(0, 0, 0, 0.34), 0.32):
					ShadowFx.wolf(ground, ShadowFx.WOLF_RUN if moving else ShadowFx.WOLF_SIT, ch.global_position + Vector2(0, 8),
						230.0, flip, Color(0, 0, 0, 0.28), Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0.35)
			# Hunting: the ghost wolf runs beside him while he moves toward a marked champion.
			if not s.get("h", []).is_empty() and bool(s.get("tw", false)):
				var flip2: bool = ch.facing < 0
				var at := ch.global_position + Vector2(-70.0 * ch.facing, 40 + sin(now * 14.0) * 3.0)
				if not ShadowFx.wolf_frame(ground, "wolf_run", 10, int(now * 16.0) % 10, at, 170.0, flip2, Color(1, 1, 1, 0.55)):
					for i in 3:
						ShadowFx.wolf(ground, ShadowFx.WOLF_RUN, at + Vector2(-ch.facing * 10.0 * i, 0), 150.0, flip2,
							Color(0.0, 0.0, 0.02, 0.22 - 0.06 * i), Color(0, 0, 0, 0))

	func _draw() -> void:
		var w = Game.world
		if w == null:
			return
		var now := Time.get_ticks_msec() / 1000.0
		for dp in drops:
			var a: float = 1.0 - dp.age / dp.life
			var col := Color(0.03, 0.0, 0.02, a) if dp.black else Color(ShadowFx.BLOOD, a)
			if dp.v != Vector2.ZERO:
				draw_circle(dp.p, dp.s, col)
				draw_circle(dp.p + Vector2(0, -dp.s * 1.2), dp.s * 0.6, col)
			# Black smoke rising off the blood.
			draw_circle(dp.p + Vector2(0, -20.0 * dp.age), 5.0 + 8.0 * dp.age, Color(0, 0, 0, 0.12 * a))
		for fe in feathers:
			ShadowFx.feather(self, fe.p, fe.r, fe.s, 1.0 - fe.age / fe.life)
		for c in states:
			var s: Dictionary = states[c]
			var ch := ShadowFx.unit(c)
			if not ShadowFx.shown(ch):
				continue
			# Stealth: he and his allies see a black outline with burning red eyes and a red heartbeat.
			if ch.flags & Unit.F_STEALTH:
				var beat := pow(maxf(sin(now * 7.5), 0.0), 6.0)
				var hp2 := ShadowFx.heart_poly(ShadowFx.chest(ch), 7.0 + 3.0 * beat)
				draw_colored_polygon(hp2, Color(ShadowFx.RED, 0.5 + 0.5 * beat))
		# Hunted champions: a red wolf eye above the head; everyone sees it.
		for pair in _states_of("h"):
			var u := ShadowFx.unit(pair[0])
			if not ShadowFx.shown(u):
				continue
			var e := u.global_position + Vector2(0, u.bar_top() - 44.0)
			var pulse := 0.85 + 0.15 * sin(now * 5.0)
			var pts := PackedVector2Array()
			for i in 16:
				var q := float(i) / 15.0
				pts.append(e + Vector2(-20.0 + 40.0 * q, -9.0 * sin(q * PI) * pulse))
			for i in 16:
				var q := float(i) / 15.0
				pts.append(e + Vector2(20.0 - 40.0 * q, 9.0 * sin(q * PI) * pulse))
			draw_colored_polygon(pts, Color(0.25, 0.0, 0.02, 0.95))
			draw_set_transform(e, 0.0, Vector2(0.3, 1.0))
			draw_circle(Vector2.ZERO, 8.0 * pulse, Color(0, 0, 0, 1))
			draw_set_transform(Vector2.ZERO)
		# 15 takedowns: Blood Tanto burns with black flames.
		for c in states:
			var ch2 := ShadowFx.unit(c)
			if not ShadowFx.shown(ch2) or int(states[c].get("td", 0)) < 15:
				continue
			var hand := ch2.global_position + Vector2(28.0 * ch2.facing, ch2.bar_top() * 0.4)
			for i in 7:
				var ph := fmod(now * 2.2 + i * 0.143, 1.0)
				draw_circle(hand + Vector2(sin(now * 9.0 + i) * 5.0, -36.0 * ph), 7.0 * (1.0 - ph), Color(0.02, 0.0, 0.02, 0.85 * (1.0 - ph)))
		for c in states:
			var ch3 := ShadowFx.unit(c)
			if ch3 != null:
				_last[c] = ch3.global_position

	func _draw_glow() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		for c in trails:
			var tr: Array = trails[c]
			for i in range(1, tr.size()):
				var a := float(i) / tr.size()
				glow.draw_line(tr[i - 1][0], tr[i][0], Color(ShadowFx.RED, 0.8 * a), 1.0 + 3.0 * a, true)
			var ch4 := ShadowFx.unit(c)
			if ShadowFx.shown(ch4):
				ShadowFx.soft(glow, ShadowFx.head(ch4) + Vector2(-6.0 * ch4.facing, 2.0), 9.0, ShadowFx.RED, 0.9)
		for pair in _states_of("h"):
			var u := ShadowFx.unit(pair[0])
			if not ShadowFx.shown(u):
				continue
			var e := u.global_position + Vector2(0, u.bar_top() - 44.0)
			ShadowFx.soft(glow, e, 34.0, ShadowFx.RED, 0.8 + 0.2 * sin(now * 5.0))
		for pair in _states_of("b"):
			var u2 := ShadowFx.unit(pair[0])
			if not ShadowFx.shown(u2) or u2.hp > u2.stats.max_hp * 0.22:
				continue
			# Near death a red skull flickers above the bleeding enemy.
			if fmod(now * 3.0 + pair[0] * 0.37, 1.0) < 0.75:
				_skull(glow, u2.global_position + Vector2(0, u2.bar_top() - 40.0), bool(pair[1].get("tb", false)))
		for dp in drops:
			if dp.black and dp.v != Vector2.ZERO and randf() < 0.3:
				# 15 takedowns: crimson lightning in the black blood.
				var p0: Vector2 = dp.p
				glow.draw_polyline(PackedVector2Array([p0, p0 + Vector2(randf_range(-8, 8), -8), p0 + Vector2(randf_range(-8, 8), -16)]),
					Color(ShadowFx.RED, 0.9), 1.5, true)
		for c in states:
			var s: Dictionary = states[c]
			var ch := ShadowFx.unit(c)
			if not ShadowFx.shown(ch):
				continue
			if int(s.get("td", 0)) >= 9:
				# ...and a small blood moon behind his head.
				var m := ShadowFx.head(ch) + Vector2(16.0 * -ch.facing, -26.0)
				ShadowFx.soft(glow, m, 36.0, ShadowFx.CRIMSON, 0.9)
				glow.draw_circle(m, 13.0, Color(ShadowFx.RED, 0.55))
			if ch.flags & Unit.F_STEALTH:
				var hd := ShadowFx.head(ch)
				glow.draw_circle(hd + Vector2(-6, 0), 3.0, Color(ShadowFx.RED, 1.0))
				glow.draw_circle(hd + Vector2(6, 0), 3.0, Color(ShadowFx.RED, 1.0))
				ShadowFx.soft(glow, hd, 22.0, ShadowFx.RED, 0.8)
			if int(s.get("td", 0)) >= 15:
				var hand := ch.global_position + Vector2(28.0 * ch.facing, ch.bar_top() * 0.4)
				ShadowFx.soft(glow, hand + Vector2(0, -16), 30.0, ShadowFx.CRIMSON, 0.7 + 0.3 * sin(now * 11.0))

	static func _skull(n: CanvasItem, c: Vector2, black: bool) -> void:
		var col := Color(1.0, 0.15, 0.2, 0.95)
		n.draw_circle(c, 13.0, col)
		n.draw_rect(Rect2(c + Vector2(-8, 6), Vector2(16, 9)), col)
		var hole := Color(0, 0, 0, 1) if not black else Color(0.3, 0.0, 0.0, 1)
		n.draw_circle(c + Vector2(-5, -1), 3.6, hole)
		n.draw_circle(c + Vector2(5, -1), 3.6, hole)

	func _draw_tint() -> void:
		# A marked champion sees a faint red tint at the edge of its screen while the mark lasts.
		var w = Game.world
		if w == null or not is_instance_valid(w.local_champion):
			return
		var me = w.local_champion
		var hunted := false
		for pair in _states_of("h"):
			if pair[0] == me.net_id:
				hunted = true
		if not hunted:
			return
		var sz := tint.get_viewport_rect().size
		var a := 0.22 + 0.08 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
		var e := 110.0
		var red := Color(0.7, 0.0, 0.05, a)
		var clear := Color(0.7, 0.0, 0.05, 0.0)
		tint.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), Vector2(sz.x - e, e), Vector2(e, e)]), PackedColorArray([red, red, clear, clear]))
		tint.draw_polygon(PackedVector2Array([Vector2(0, sz.y), Vector2(e, sz.y - e), Vector2(sz.x - e, sz.y - e), sz]), PackedColorArray([red, clear, clear, red]))
		tint.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(e, e), Vector2(e, sz.y - e), Vector2(0, sz.y)]), PackedColorArray([red, clear, clear, red]))
		tint.draw_polygon(PackedVector2Array([Vector2(sz.x, 0), Vector2(sz.x, sz.y), Vector2(sz.x - e, sz.y - e), Vector2(sz.x - e, e)]), PackedColorArray([red, red, clear, clear]))
