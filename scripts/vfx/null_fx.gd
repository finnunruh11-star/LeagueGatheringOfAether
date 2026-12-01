class_name NullFx
extends Node2D
## Visuals for Null (characters/null): a glitchy cyborg. Played on every client.
##   NullFx.play(w, d)   one-shot effects sent by NullKit as World.fx("nfx", d); d.k is the effect:
##       q_charge, q_burst, w_blink, e_select, e_pop, r_trail, r_kick, deleted, dead
##   NullFx.state(w, d)  persistent state from the host ("null_state": his Select target and its hits, W buff),
##       drawn every frame by one Overlay per world: random glitch bursts of his own sprite (sliced, RGB split,
##       pixel blocks, scanlines), floating binary digits, W's cyan brackets, the Select box on the marked enemy.
## Everything is procedural; his own sprite frame is copied for the glitches, afterimages and dissolves.

const CHAR := "null"
const CYAN := Color(0.13, 0.85, 1.0)
const MAGENTA := Color(1.0, 0.1, 0.62)
const RED := Color(1.0, 0.18, 0.15)
const INK := Color(0.02, 0.03, 0.05)
const DURS := {"q_charge": 1.0, "q_burst": 0.75, "w_blink": 0.7, "e_select": 0.45, "e_pop": 1.1, "r_trail": 1.0, "r_kick": 0.65,
	"deleted": 1.0, "dead": 1.6}

static var _add_mat: CanvasItemMaterial = null
static var _overlays := {}

var k := ""
var d := {}
var t := 0.0
var dur := 1.0
var glow: Node2D
var rng := RandomNumberGenerator.new()
var parts: Array = []        # pixel squares: {p, v, s, col, life, age, delay}
var snap := {}               # a copied sprite frame (w_blink, e_pop, dead)
var trail: Array = []        # r_trail: [[pos, snap], ...]


static func add_mat() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


static func play(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var f := NullFx.new()
	f.setup(d)
	w.fx_layer.add_child(f)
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


static func shown(u: Unit) -> bool:
	return u != null and not u.dead and u.is_visible_in_tree()


static func head(u: Unit) -> Vector2:
	return u.global_position + Vector2(0, u.bar_top() * 0.82)


## The unit's current sprite frame (texture, transform) to redraw it sliced, tinted or left behind.
static func sprite_snap(u: Unit) -> Dictionary:
	if u == null or u.sprite == null or u.sprite.sprite_frames == null:
		return {}
	var sp: AnimatedSprite2D = u.sprite
	var tex := sp.sprite_frames.get_frame_texture(sp.animation, sp.frame)
	if tex == null:
		return {}
	return {"tex": tex, "scale": sp.global_scale, "offset": sp.offset, "flip": sp.flip_h, "rel": sp.global_position - u.global_position,
		"centered": sp.centered}


## Draws a snapped sprite at a unit position. `bands` > 0 cuts it into horizontal slices shifted by up to `shift` px.
static func draw_snap(n: CanvasItem, s: Dictionary, pos: Vector2, col: Color, bands := 0, shift := 0.0, seed := 0, dx := 0.0) -> void:
	if s.is_empty():
		return
	var tex: Texture2D = s.tex
	var sz := tex.get_size()
	var sc: Vector2 = s.scale
	n.draw_set_transform(pos + s.rel + Vector2(dx, 0), 0.0, Vector2(-sc.x if s.flip else sc.x, sc.y))
	var off: Vector2 = s.offset - (sz * 0.5 if s.centered else Vector2.ZERO)
	if bands <= 0:
		n.draw_texture(tex, off, col)
	else:
		var r := RandomNumberGenerator.new()
		r.seed = seed
		var bh := sz.y / bands
		for i in bands:
			var sx := r.randf_range(-shift, shift) if r.randf() < 0.6 else 0.0
			n.draw_texture_rect_region(tex, Rect2(off + Vector2(sx / maxf(absf(sc.x), 0.01), i * bh), Vector2(sz.x, bh)),
				Rect2(0, i * bh, sz.x, bh), col)
	n.draw_set_transform(Vector2.ZERO)


static func soft(n: CanvasItem, c: Vector2, r: float, col: Color, a: float) -> void:
	for i in 6:
		var s := 1.0 - i / 6.0
		n.draw_circle(c, r * s, Color(col, a * 0.22 * (1.0 - s * 0.6)))


## A pixel square (the glitch particle).
static func px(n: CanvasItem, p: Vector2, s: float, col: Color) -> void:
	n.draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), col)


## Text with an RGB split (red and cyan copies offset), for error messages.
static func glitch_text(n: CanvasItem, p: Vector2, text: String, size: int, a: float, jitter := 3.0, col := Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := p - Vector2(w * 0.5, 0)
	var j := Vector2(randf_range(-jitter, jitter), 0)
	n.draw_string(font, at + j + Vector2(-2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(RED, 0.8 * a))
	n.draw_string(font, at - j + Vector2(2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(CYAN, 0.8 * a))
	n.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.85 * a))
	n.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, a))


## A little error window: title bar, red close box, a message.
static func error_window(n: CanvasItem, c: Vector2, title: String, msg: String, a: float, scale := 1.0) -> void:
	var font := ThemeDB.fallback_font
	var w := maxf(font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * scale)).x + 26.0 * scale, 150.0 * scale)
	var h := 52.0 * scale
	var r := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	n.draw_rect(r, Color(0.05, 0.07, 0.1, 0.92 * a))
	n.draw_rect(Rect2(r.position, Vector2(w, 16.0 * scale)), Color(0.1, 0.45, 0.6, 0.95 * a))
	n.draw_rect(Rect2(r.position + Vector2(w - 16.0 * scale, 0), Vector2(16.0 * scale, 16.0 * scale)), Color(RED, a))
	n.draw_string(font, r.position + Vector2(w - 12.0 * scale, 13.0 * scale), "x", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * scale), Color(1, 1, 1, a))
	n.draw_string(font, r.position + Vector2(6, 12.0 * scale), title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * scale), Color(1, 1, 1, a))
	n.draw_string(font, r.position + Vector2(10, 38.0 * scale), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * scale), Color(CYAN.lightened(0.4), a))
	n.draw_rect(r, Color(CYAN, 0.8 * a), false, 1.5)


func setup(data: Dictionary) -> void:
	d = data
	k = str(d.get("k", ""))
	dur = float(d.get("dur", DURS.get(k, 1.0)))
	rng.seed = int(d.get("seed", 1)) ^ Time.get_ticks_usec()
	z_index = 8
	glow = Node2D.new()
	glow.material = add_mat()
	glow.draw.connect(_draw_glow)
	add_child(glow)
	var u := unit(d.get("u", 0))
	var c := unit(d.get("c", 0))
	match k:
		"q_burst":
			_spray(d.get("p", Vector2.ZERO) + Vector2(0, -40), 34, 140.0, 520.0, 0.0)
		"w_blink":
			snap = sprite_snap(c)
			_spray(d.get("a", Vector2.ZERO) + Vector2(0, -60), 30, 60.0, 260.0, 0.0)
		"e_pop", "dead":
			snap = sprite_snap(u if u != null else c)
			_spray(d.get("p", Vector2.ZERO) + Vector2(0, -50), 40 if k == "dead" else 28, 80.0, 420.0, 0.15 if k == "e_pop" else 0.0)
		"deleted":
			_spray(d.get("p", Vector2.ZERO) + Vector2(0, -50), 16, 60.0, 260.0, 0.0)


func _spray(at: Vector2, n: int, lo: float, hi: float, delay: float) -> void:
	for i in n:
		var a := rng.randf() * TAU
		parts.append({"p": at + Vector2(rng.randf_range(-24, 24), rng.randf_range(-40, 30)), "v": Vector2.from_angle(a) * rng.randf_range(lo, hi),
			"s": rng.randf_range(4.0, 11.0), "col": [CYAN, MAGENTA, Color.WHITE, CYAN][i % 4], "life": rng.randf_range(0.4, dur),
			"age": 0.0, "delay": delay})


func _sound(w: World) -> void:
	var file := ""
	var vol := -5.0
	match k:
		"q_charge": file = "sounds/q_charge.wav"
		"q_burst": file = "sounds/q_burst.wav"
		"w_blink": file = "sounds/blink.wav"
		"e_select": file = "sounds/select.wav"
		"e_pop": file = "sounds/error.wav"
		"r_kick": file = "sounds/delete.wav"
	if file == "":
		return
	var stream = w._load_sound(CHAR, file)
	if stream == null:
		return
	var p := AudioStreamPlayer2D.new()
	p.stream = stream
	p.volume_db = vol
	p.max_distance = 2600.0
	add_child(p)
	var u := unit(d.get("c", d.get("u", 0)))
	p.global_position = d.get("p", u.global_position if u != null else Vector2.ZERO)
	p.play()


func _process(delta: float) -> void:
	t += delta
	if t >= dur + 0.05:
		queue_free()
		return
	for p in parts:
		if float(p.delay) > t:
			continue
		p.age += delta
		p.v *= pow(0.2, delta)
		p.p += p.v * delta + Vector2(0, -30.0 * delta)
	if k == "r_trail":
		var c := unit(d.get("c", 0))
		if c != null and t < 0.75 and (trail.is_empty() or trail[-1][0].distance_to(c.global_position) > 26.0):
			trail.append([c.global_position, sprite_snap(c), t])
	queue_redraw()
	glow.queue_redraw()


func _draw() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	match k:
		"q_charge": _q_charge(self, f, false)
		"q_burst": _q_burst(self, f, false)
		"w_blink": _w_blink(self, f, false)
		"e_select": _e_select(self, f)
		"e_pop": _e_pop(self, f, false)
		"r_trail": _r_trail(self, f, false)
		"r_kick": _r_kick(self, f, false)
		"deleted": _deleted(self, f)
		"dead": _e_pop(self, f, false)
	_draw_parts(self)


func _draw_glow() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	match k:
		"q_charge": _q_charge(glow, f, true)
		"q_burst": _q_burst(glow, f, true)
		"w_blink": _w_blink(glow, f, true)
		"e_pop", "dead": _e_pop(glow, f, true)
		"r_trail": _r_trail(glow, f, true)
		"r_kick": _r_kick(glow, f, true)


func _draw_parts(n: CanvasItem) -> void:
	for p in parts:
		if float(p.delay) > t:
			continue
		var a := clampf(1.0 - float(p.age) / float(p.life), 0.0, 1.0)
		if a > 0.0:
			px(n, p.p, p.s * (0.5 + 0.5 * a), Color(p.col, a))


# --- Q: "Loading..." over his head during the wind-up; the TAB key bursts into pixels.

func _q_charge(n: CanvasItem, f: float, add: bool) -> void:
	var c := unit(d.get("c", 0))
	if c == null or c.dead:
		return
	var top := c.global_position + Vector2(0, c.bar_top() - 40.0)
	var w := 92.0
	if not add:
		n.draw_rect(Rect2(top - Vector2(w * 0.5, 0), Vector2(w, 12)), Color(0.02, 0.04, 0.06, 0.9))
		var cells := int(f * 12.0)
		for i in cells:
			n.draw_rect(Rect2(top + Vector2(-w * 0.5 + 2 + i * 7.5, 2), Vector2(6, 8)), CYAN if i < 11 else MAGENTA)
		n.draw_rect(Rect2(top - Vector2(w * 0.5, 0), Vector2(w, 12)), Color(CYAN, 0.9), false, 1.5)
		var font := ThemeDB.fallback_font
		var label := "LOADING %d%%" % int(f * 100.0) if f < 0.97 else "TAB >>"
		n.draw_string_outline(font, top + Vector2(-w * 0.5, -4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.9))
		n.draw_string(font, top + Vector2(-w * 0.5, -4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CYAN)
		# Binary pulled into the cannon.
		var cannon := c.global_position + Vector2(32.0 * c.facing, c.bar_top() * 0.45)
		for i in 10:
			var ph := fmod(f * 2.0 + i * 0.1, 1.0)
			var a0 := TAU * i / 10.0
			var p := cannon + Vector2.from_angle(a0) * 90.0 * (1.0 - ph)
			n.draw_string(font, p, "1" if i % 2 else "0", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color(CYAN if i % 3 else MAGENTA, ph))
	else:
		var cannon2 := c.global_position + Vector2(32.0 * c.facing, c.bar_top() * 0.45)
		soft(n, cannon2, 22.0 + 30.0 * f, CYAN, 0.6 + 0.4 * f)


func _q_burst(n: CanvasItem, f: float, add: bool) -> void:
	var c: Vector2 = d.get("p", Vector2.ZERO)
	var r := float(d.get("r", 175.0))
	var fade := 1.0 - smoothstep(0.3, 1.0, f)
	if add:
		soft(n, c + Vector2(0, -30), r * 0.9, CYAN, fade)
		n.draw_arc(c, r * (0.4 + 0.6 * smoothstep(0.0, 0.3, f)), 0, TAU, 48, Color(CYAN, fade), 4.0, true)
		n.draw_arc(c, r * (0.3 + 0.7 * smoothstep(0.0, 0.4, f)), 0, TAU, 48, Color(MAGENTA, 0.7 * fade), 2.0, true)
		# Horizontal glitch bars across the burst.
		var rr := RandomNumberGenerator.new()
		rr.seed = int(t * 30.0) + int(d.get("seed", 0))
		for i in 7:
			var y := rr.randf_range(-r, r * 0.4)
			var w := rr.randf_range(40, r * 1.4)
			n.draw_rect(Rect2(c + Vector2(rr.randf_range(-r, r * 0.4), y), Vector2(w, rr.randf_range(3, 9))), Color(CYAN if i % 2 else MAGENTA, 0.5 * fade))
	else:
		n.draw_set_transform(c, 0.0, Vector2(1.0, 0.5))
		n.draw_circle(Vector2.ZERO, r * 0.9, Color(INK, 0.35 * fade))
		n.draw_set_transform(Vector2.ZERO)
		if f > 0.12 and f < 0.75:
			error_window(n, c + Vector2(0, -r * 0.9), "Tab.exe", "Unhandled exception", fade)


# --- W: he dissolves into pixels at the start and the data streams to where he appears.

func _w_blink(n: CanvasItem, f: float, add: bool) -> void:
	var a: Vector2 = d.get("a", Vector2.ZERO)
	var b: Vector2 = d.get("b", a)
	var fade := 1.0 - smoothstep(0.2, 1.0, f)
	if add:
		var rr := RandomNumberGenerator.new()
		rr.seed = int(d.get("seed", 0))
		for i in 8:
			var off := Vector2(0, rr.randf_range(-90, -10))
			var s0 := clampf(f * 2.0 - i * 0.05, 0.0, 1.0)
			n.draw_line(a + off, a.lerp(b, s0) + off, Color(CYAN if i % 2 else MAGENTA, 0.6 * fade), 2.0, true)
		soft(n, b + Vector2(0, -60), 80.0, CYAN, fade)
		draw_snap(n, snap, a, Color(1, 0.2, 0.4, 0.6 * fade), 6, 30.0 * f, int(d.get("seed", 0)), -6.0)
		draw_snap(n, snap, a, Color(0.2, 0.9, 1.0, 0.6 * fade), 6, 30.0 * f, int(d.get("seed", 0)) + 1, 6.0)
	else:
		draw_snap(n, snap, a, Color(0.6, 0.9, 1.0, 0.5 * (1.0 - smoothstep(0.0, 0.5, f))), 10, 40.0 * f, int(t * 40.0))


# --- E: a selection box snaps onto the target; the 4th hit is a fatal error.

static func select_box(n: CanvasItem, u: Unit, a: float, now: float, label: String, shrink := 0.0) -> void:
	var top := u.bar_top() + 16.0
	var w := u.radius * 2.6 + shrink * 120.0
	var h := -top + 14.0 + shrink * 120.0
	var r := Rect2(u.global_position + Vector2(-w * 0.5, top - shrink * 60.0), Vector2(w, h))
	# Marching ants.
	var dash := 10.0
	var off := fmod(now * 40.0, dash * 2.0)
	var edges := [[r.position, r.position + Vector2(r.size.x, 0)], [r.position + Vector2(r.size.x, 0), r.end],
		[r.end, r.position + Vector2(0, r.size.y)], [r.position + Vector2(0, r.size.y), r.position]]
	for e in edges:
		var p0: Vector2 = e[0]
		var p1: Vector2 = e[1]
		var L := p0.distance_to(p1)
		var dir := (p1 - p0) / maxf(L, 0.01)
		var s := -off
		while s < L:
			var s0 := maxf(s, 0.0)
			var s1 := minf(s + dash, L)
			if s1 > s0:
				n.draw_line(p0 + dir * s0, p0 + dir * s1, Color(CYAN, a), 2.0)
			s += dash * 2.0
	for corner in [r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]:
		n.draw_rect(Rect2(corner - Vector2(4, 4), Vector2(8, 8)), Color(1, 1, 1, a))
		n.draw_rect(Rect2(corner - Vector2(4, 4), Vector2(8, 8)), Color(CYAN, a), false, 1.5)
	if label != "":
		var font := ThemeDB.fallback_font
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8
		var lp := Vector2(r.get_center().x - lw * 0.5, r.end.y + 4)
		n.draw_rect(Rect2(lp, Vector2(lw, 15)), Color(0.05, 0.3, 0.4, 0.9 * a))
		n.draw_string(font, lp + Vector2(4, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, a))


func _e_select(n: CanvasItem, f: float) -> void:
	var u := unit(d.get("u", 0))
	if u == null or u.dead:
		return
	select_box(n, u, 1.0 - smoothstep(0.7, 1.0, f), t, "SELECT", 1.0 - smoothstep(0.0, 0.6, f))


func _e_pop(n: CanvasItem, f: float, add: bool) -> void:
	var u := unit(d.get("u", 0))
	var c: Vector2 = u.global_position if u != null and k == "e_pop" else d.get("p", Vector2.ZERO)
	var fade := 1.0 - smoothstep(0.45, 1.0, f)
	var seed := int(t * 24.0)
	if add:
		draw_snap(n, snap, c, Color(1, 0.15, 0.3, 0.7 * fade), 9, 26.0, seed, -7.0)
		draw_snap(n, snap, c, Color(0.1, 0.9, 1.0, 0.7 * fade), 9, 26.0, seed + 5, 7.0)
		soft(n, c + Vector2(0, -60), 110.0, MAGENTA, fade)
	else:
		if f < 0.8:
			error_window(n, c + Vector2(0, -170), "Null.exe" if k == "e_pop" else "System", "FATAL ERROR: HP" if k == "e_pop" else "404: champion not found", fade, 1.15)


# --- R: a datamosh trail on the dash, the kick tears the screen in a wide arc.

func _r_trail(n: CanvasItem, f: float, add: bool) -> void:
	var fade := 1.0 - smoothstep(0.5, 1.0, f)
	for i in trail.size():
		var e: Array = trail[i]
		var age := t - float(e[2])
		var a := clampf(1.0 - age / 0.5, 0.0, 1.0) * fade
		if a <= 0.0:
			continue
		if add:
			draw_snap(n, e[1], e[0], Color(1, 0.1, 0.5, 0.45 * a), 5, 18.0, i * 7, -5.0)
			draw_snap(n, e[1], e[0], Color(0.1, 0.9, 1.0, 0.45 * a), 5, 18.0, i * 7 + 3, 5.0)
		else:
			draw_snap(n, e[1], e[0], Color(0.0, 0.02, 0.05, 0.4 * a), 0)
	if not add and not trail.is_empty():
		var c := unit(d.get("c", 0))
		if c != null and f < 0.7:
			glitch_text(n, c.global_position + Vector2(0, c.bar_top() - 50.0), "DEL", 22, fade, 4.0, MAGENTA)


func _r_kick(n: CanvasItem, f: float, add: bool) -> void:
	var c: Vector2 = d.get("p", Vector2.ZERO)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var r := float(d.get("r", 650.0))
	var half := deg_to_rad(float(d.get("ang", 130.0))) * 0.5
	var sweep := smoothstep(0.0, 0.35, f)
	var fade := 1.0 - smoothstep(0.45, 1.0, f)
	var rr := RandomNumberGenerator.new()
	rr.seed = int(t * 30.0) + int(d.get("seed", 0))
	if add:
		# Torn stripes across the arc, the leading edge bright.
		for i in 22:
			var th := -half + 2.0 * half * rr.randf() * sweep
			var r0 := rr.randf_range(60.0, r)
			var len := rr.randf_range(30.0, 140.0)
			var p0 := c + dir.rotated(th) * r0
			n.draw_line(p0, p0 + dir.rotated(th + PI / 2.0) * len, Color(CYAN if i % 2 else MAGENTA, 0.75 * fade), rr.randf_range(2.0, 7.0))
		var edge := -half + 2.0 * half * sweep
		n.draw_line(c + dir.rotated(edge) * 60.0, c + dir.rotated(edge) * r, Color(1, 1, 1, 0.9 * fade), 6.0, true)
		var arc := PackedVector2Array()
		for i in 25:
			arc.append(c + dir.rotated(-half + 2.0 * half * sweep * i / 24.0) * r)
		n.draw_polyline(arc, Color(CYAN, fade), 4.0, true)
	else:
		var poly := PackedVector2Array([c])
		for i in 25:
			poly.append(c + dir.rotated(-half + 2.0 * half * sweep * i / 24.0) * r)
		if poly.size() >= 3 and sweep > 0.05:
			n.draw_colored_polygon(poly, Color(INK, 0.4 * fade))
		for i in 18:
			var th := -half + 2.0 * half * rr.randf() * sweep
			px(n, c + dir.rotated(th) * rr.randf_range(80.0, r), rr.randf_range(6, 16), Color(CYAN if i % 3 else MAGENTA, fade))
		if f < 0.6:
			glitch_text(n, c + dir * 160.0 + Vector2(0, -80), "DELETE", 34, fade, 6.0)


func _deleted(n: CanvasItem, f: float) -> void:
	var u := unit(d.get("u", 0))
	var p: Vector2 = (u.global_position + Vector2(0, u.bar_top() - 30.0)) if u != null else d.get("p", Vector2.ZERO) + Vector2(0, -130)
	var a := 1.0 - smoothstep(0.6, 1.0, f)
	glitch_text(n, p + Vector2(0, -30.0 * f), "DELETED", 20, a, 5.0, MAGENTA)


# ================================================================== overlay ===

## One per world, on every client: Null's always-on look.
class Overlay extends Node2D:
	var states := {}         # Null net_id -> {"c", "sel", "n", "w"}
	var glow: Node2D
	var bursts := {}         # Null net_id -> {"next": time, "until": time, "seed": int}
	var bits: Array = []     # floating binary digits {p, age, life, ch, col}
	var _bit_t := 0.0

	func _ready() -> void:
		z_index = 7
		glow = Node2D.new()
		glow.material = NullFx.add_mat()
		glow.draw.connect(_draw_glow)
		add_child(glow)

	func _process(delta: float) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		_bit_t -= delta
		for c in states.keys():
			var u := NullFx.unit(c)
			if u == null:
				states.erase(c)
				continue
			var b: Dictionary = bursts.get(c, {"next": now + randf_range(0.8, 2.5), "until": 0.0, "seed": 0})
			if now >= float(b.next):
				var big := bool(states[c].get("w", false))
				b.until = now + randf_range(0.08, 0.26)
				b.next = now + (randf_range(0.6, 1.6) if big else randf_range(1.2, 3.2))
				b.seed = randi()
			bursts[c] = b
			if _bit_t <= 0.0 and NullFx.shown(u):
				bits.append({"p": u.global_position + Vector2(randf_range(-40, 40), u.bar_top() * randf_range(0.3, 0.9)), "age": 0.0,
					"life": 1.2, "ch": "1" if randf() < 0.5 else "0", "col": NullFx.CYAN if randf() < 0.75 else NullFx.MAGENTA})
		if _bit_t <= 0.0:
			_bit_t = 0.18
		for b2 in bits:
			b2.age += delta
			b2.p += Vector2(0, -38.0 * delta)
		bits = bits.filter(func(x): return x.age < x.life)
		queue_redraw()
		glow.queue_redraw()

	func _glitching(c) -> bool:
		var b = bursts.get(c)
		return b is Dictionary and Time.get_ticks_msec() / 1000.0 < float(b.until)

	func _draw() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		var font := ThemeDB.fallback_font
		for b in bits:
			var a: float = 1.0 - b.age / b.life
			draw_string(font, b.p, b.ch, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(b.col, 0.8 * a))
		for c in states:
			var s: Dictionary = states[c]
			var u := NullFx.unit(c)
			if not NullFx.shown(u):
				continue
			# W: cyan targeting brackets around him while the buff lasts.
			if bool(s.get("w", false)):
				var top := u.bar_top() - 4.0
				var w := u.radius * 2.0 + 16.0
				var r := Rect2(u.global_position + Vector2(-w * 0.5, top), Vector2(w, -top + 14.0))
				var L := 14.0 + 3.0 * sin(now * 10.0)
				for corner in [[r.position, Vector2(1, 1)], [r.position + Vector2(r.size.x, 0), Vector2(-1, 1)], [r.end, Vector2(-1, -1)],
						[r.position + Vector2(0, r.size.y), Vector2(1, -1)]]:
					var p0: Vector2 = corner[0]
					var sg: Vector2 = corner[1]
					draw_line(p0, p0 + Vector2(L * sg.x, 0), NullFx.CYAN, 2.5)
					draw_line(p0, p0 + Vector2(0, L * sg.y), NullFx.CYAN, 2.5)
			# The Select box on his marked enemy, with its hit counter.
			var t2 := NullFx.unit(s.get("sel", 0))
			if NullFx.shown(t2):
				NullFx.select_box(self, t2, 0.9, now, "SELECT %d/4" % int(s.get("n", 0)))
			# Glitch burst: pixel blocks and scanlines over him.
			if _glitching(c):
				var rr := RandomNumberGenerator.new()
				rr.seed = int(bursts[c].seed) + int(now * 30.0)
				for i in 8:
					var p := u.global_position + Vector2(rr.randf_range(-50, 50), u.bar_top() * rr.randf_range(0.1, 1.0))
					NullFx.px(self, p, rr.randf_range(5, 14), Color(NullFx.CYAN if i % 2 else NullFx.MAGENTA, 0.85))
				for i in 5:
					var y := u.global_position.y + u.bar_top() * rr.randf_range(0.0, 1.0)
					draw_line(Vector2(u.global_position.x - 60, y), Vector2(u.global_position.x + 60, y), Color(0, 0, 0, 0.35), 2.0)
				if rr.randf() < 0.35:
					NullFx.glitch_text(self, u.global_position + Vector2(rr.randf_range(-40, 40), u.bar_top() - 20.0),
						["ERR", "0x0000", "NaN", "null", "404", "SEGFAULT"][rr.randi() % 6], 12, 0.9)

	func _draw_glow() -> void:
		for c in states:
			var u := NullFx.unit(c)
			if not NullFx.shown(u):
				continue
			if _glitching(c):
				# His sprite torn into slices with a red/cyan split.
				var sn := NullFx.sprite_snap(u)
				var seed := int(bursts[c].seed)
				NullFx.draw_snap(glow, sn, u.global_position, Color(1, 0.1, 0.35, 0.55), 7, 22.0, seed, -6.0)
				NullFx.draw_snap(glow, sn, u.global_position, Color(0.1, 0.9, 1.0, 0.55), 7, 22.0, seed + 9, 6.0)
			if u.flags & Unit.F_STEALTH:
				# Stealth (his team sees him): a flickering cyan wireframe-like ghost.
				var sn2 := NullFx.sprite_snap(u)
				NullFx.draw_snap(glow, sn2, u.global_position, Color(0.1, 0.8, 1.0, 0.25 + 0.15 * sin(Time.get_ticks_msec() / 40.0)), 12, 6.0,
					int(Time.get_ticks_msec() / 80))
			var cannon := u.global_position + Vector2(32.0 * u.facing, u.bar_top() * 0.45)
			NullFx.soft(glow, cannon, 14.0, NullFx.CYAN, 0.5)
