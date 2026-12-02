class_name DarkraiFx
extends Node2D
## Visuals for Darkrai (characters/darkrai): an original shadow spirit - a smoky, hooded nightmare with a pale
## mask, two red eye slits and a red ember glow. Everything here is drawn in code and played on every client.
## To restyle him, change the colors below, the drawing functions, or the sprite sheet made by
## tools/darkrai_sprites/make_sprites.py (characters/darkrai/sprites/) - the gameplay never reads any of it.
##   DarkraiFx.play(w, d)   one-shot effects sent by DarkraiKit as World.fx("dkfx", d); d.k is the effect:
##       q (Dark Pulse cone), void (E's circle), rise_cut, w_in, w_out, queue, vanish, appear, strike
##   DarkraiFx.state(w, d)  state from the host ("dk_state": in Shadow Travel, resurfacing, rising, vanished),
##       drawn every frame by one Overlay per world: the gliding shadow and its smoke trail, the rise, hiding him
##       while vanished. The Overlay also draws "Z"s over every sleeping unit and a sway over drowsy ones.

const INK := Color(0.04, 0.03, 0.07)
const SMOKE := Color(0.16, 0.12, 0.24)
const VIOLET := Color(0.45, 0.25, 0.75)
const RED := Color(0.95, 0.12, 0.18)
const PALE := Color(0.86, 0.84, 0.92)
const DURS := {"q": 0.5, "void": 1.0, "rise_cut": 0.5, "w_in": 0.6, "w_out": 0.6, "queue": 0.5, "vanish": 0.7, "appear": 0.6,
	"strike": 0.7}

static var _overlays := {}

var k := ""
var d := {}
var t := 0.0
var dur := 1.0
var rng := RandomNumberGenerator.new()


static func play(w: World, data: Dictionary) -> void:
	if w == null or w.fx_layer == null:
		return
	var f := DarkraiFx.new()
	f.k = str(data.get("k", ""))
	f.d = data
	f.dur = float(DURS.get(f.k, 0.6))
	f.rng.seed = int(data.get("c", 0)) * 7919 + Engine.get_frames_drawn()
	f.global_position = data.get("p", Vector2.ZERO)
	f.z_index = 5
	w.fx_layer.add_child(f)
	overlay(w)


static func state(w: World, data: Dictionary) -> void:
	if w == null or w.fx_layer == null:
		return
	overlay(w).states[int(data.get("c", 0))] = data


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


## A soft round smudge of smoke.
static func puff(n: CanvasItem, c: Vector2, r: float, col: Color, a: float) -> void:
	for i in 5:
		var s := 1.0 - i / 5.0
		n.draw_circle(c, r * s, Color(col, a * 0.25 * (1.0 - s * 0.5)))


## Two slanted red eye slits (the spirit's face), centered on c.
static func eyes(n: CanvasItem, c: Vector2, size: float, a: float, flip := 1.0) -> void:
	for sgn in [-1.0, 1.0]:
		var e := c + Vector2(sgn * size * 0.55, 0)
		var tilt := Vector2(size * 0.45, -size * 0.18 * sgn * flip)
		n.draw_line(e - tilt, e + tilt, Color(RED, a), maxf(size * 0.22, 1.5), true)
		n.draw_circle(e, size * 0.5, Color(RED, a * 0.18))


func _process(delta: float) -> void:
	t += delta
	if t >= dur:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	var fade := 1.0 - f
	match k:
		"q":
			# Dark Pulse: a thin cone of dark rings rolling outward.
			var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
			var r: float = float(d.get("r", 700.0))
			var half := deg_to_rad(float(d.get("ang", 35.0))) * 0.5
			for i in 4:
				var rr := r * clampf(f * 1.4 - i * 0.12, 0.0, 1.0)
				if rr <= 0.0:
					continue
				draw_arc(Vector2.ZERO, rr, dir.angle() - half, dir.angle() + half, 12, Color(VIOLET.darkened(0.3), fade * 0.8), 10.0 - i * 2.0, true)
				draw_arc(Vector2.ZERO, rr, dir.angle() - half, dir.angle() + half, 12, Color(RED, fade * 0.5), 2.0, true)
			var pts := PackedVector2Array([Vector2.ZERO])
			for i in 9:
				pts.append(Vector2.from_angle(dir.angle() - half + 2.0 * half * i / 8.0) * r * minf(f * 1.4, 1.0))
			draw_colored_polygon(pts, Color(INK, 0.35 * fade))
		"void":
			# Dark Void: the circle bursts open fast, a red rim, the small center marked.
			var r: float = float(d.get("r", 350.0))
			var g := maxf(float(d.get("g", 0.15)), 0.01)
			var grow := clampf(t / g, 0.0, 1.0)
			var rr := r * grow
			var a := 1.0 if t < g + 0.25 else clampf(1.0 - (t - g - 0.25) / maxf(dur - g - 0.25, 0.01), 0.0, 1.0)
			draw_circle(Vector2.ZERO, rr, Color(INK, 0.55 * a))
			for i in 7:
				var ang := t * 0.8 + i * TAU / 7.0
				draw_arc(Vector2.ZERO, rr * (0.35 + 0.08 * i), ang, ang + 1.6, 16, Color(VIOLET, 0.35 * a), 3.0, true)
			draw_arc(Vector2.ZERO, rr, 0, TAU, 64, Color(RED, 0.85 * a), 4.0, true)
			draw_arc(Vector2.ZERO, rr + 6.0, 0, TAU, 64, Color(VIOLET, 0.4 * a), 6.0, true)
			var m: float = float(d.get("m", 0.0))
			if m > 0.0:
				draw_circle(Vector2.ZERO, m, Color(RED, 0.18 * a))
				draw_arc(Vector2.ZERO, m, 0, TAU, 32, Color(PALE, 0.7 * a), 2.0, true)
		"w_in", "w_out", "vanish", "rise_cut":
			# Smoke bursting out (sinking into the shadow / surfacing / vanishing).
			var n := 14
			for i in n:
				var ang := TAU * i / n + rng.randf() * 0.0
				var dist := (20.0 + 70.0 * f) * (0.7 + 0.3 * sin(i * 3.1))
				puff(self, Vector2.from_angle(ang) * dist + Vector2(0, -30.0 * f), 26.0 * (1.0 - f * 0.5), SMOKE if k != "rise_cut" else VIOLET, fade)
			if k == "vanish":
				eyes(self, Vector2(0, -70.0 - 30.0 * f), 9.0, fade)
		"queue":
			draw_arc(Vector2(0, -60), 18.0 + 30.0 * f, 0, TAU, 24, Color(RED, fade), 3.0, true)
		"appear":
			for i in 10:
				var ang := TAU * i / 10.0
				puff(self, Vector2.from_angle(ang) * (60.0 * (1.0 - f)), 30.0, SMOKE, fade)
			eyes(self, Vector2(0, -70), 10.0, fade)
		"strike":
			# A crescent bite of shadow over the target, and the dream it eats rising off it as pale wisps.
			var base := Vector2(0, -40)
			draw_arc(base, 60.0 + 20.0 * f, -2.4, 0.8, 24, Color(RED, fade), 7.0, true)
			draw_arc(base, 48.0 + 20.0 * f, -2.2, 0.6, 24, Color(INK, fade * 0.8), 10.0, true)
			for i in 6:
				var x := (i - 2.5) * 14.0
				draw_circle(base + Vector2(x, -80.0 * f - i * 6.0), 5.0 * fade + 1.0, Color(PALE, 0.6 * fade))


## One per world: everything that follows units around.
class Overlay extends Node2D:
	var states := {}     # Darkrai net_id -> last "dk_state"
	var trails := {}     # net_id -> [[pos, age], ...]
	var vanished_ids := {}   # net_id -> true while vanished (to restore visibility after)
	var tinted := {}     # net_id -> true while the sprite is tinted dark
	var life := 0.0

	func _ready() -> void:
		z_index = 6
		process_priority = 50   # after the fog of war decided who is visible (vanished: hidden for everyone)

	func _process(delta: float) -> void:
		life += delta
		var w = Game.world
		if w == null:
			return
		for id in states.keys():
			var st: Dictionary = states[id]
			var u := DarkraiFx.unit(id)
			if u == null:
				states.erase(id)
				continue
			var van := bool(st.get("van", false)) and not u.dead
			if van:
				u.visible = false
				vanished_ids[id] = true
			elif vanished_ids.has(id):
				vanished_ids.erase(id)
			var dark := bool(st.get("w", false)) and not u.dead
			if u.sprite != null:
				if dark:
					u.sprite.modulate = Color(0.22, 0.16, 0.3, 0.85)
					tinted[id] = true
				elif tinted.has(id):
					u.sprite.modulate = Color.WHITE
					tinted.erase(id)
			var tr: Array = trails.get(id, [])
			for p in tr:
				p[1] = float(p[1]) + delta
			tr = tr.filter(func(p): return float(p[1]) < 0.6)
			if dark and u.visible:
				tr.append([u.global_position, 0.0])
			trails[id] = tr
		queue_redraw()

	func _draw() -> void:
		var w = Game.world
		if w == null:
			return
		for id in states.keys():
			var st: Dictionary = states[id]
			var u := DarkraiFx.unit(id)
			if u == null or u.dead:
				continue
			for p in trails.get(id, []):
				var a := 1.0 - float(p[1]) / 0.6
				DarkraiFx.puff(self, Vector2(p[0]) + Vector2(0, -20), 34.0 * a + 8.0, DarkraiFx.SMOKE, 0.7 * a)
			if not u.visible:
				continue
			if bool(st.get("w", false)):
				# The shadow: a dark pool on the ground and the two red eyes floating above it.
				var c := u.global_position
				draw_circle(c, u.radius * 1.3, Color(DarkraiFx.INK, 0.45))
				for i in 6:
					var ang := life * 2.0 + i * TAU / 6.0
					DarkraiFx.puff(self, c + Vector2.from_angle(ang) * u.radius * 0.8 + Vector2(0, -18), 24.0, DarkraiFx.SMOKE, 0.8)
				DarkraiFx.eyes(self, c + Vector2(0, -52), 8.0, 0.9 + 0.1 * sin(life * 6.0), u.facing)
			if bool(st.get("rise", false)):
				# Rising: a widening shadow under him and wisps rising.
				var c2 := u.global_position
				draw_arc(c2, u.radius * (1.1 + 0.15 * sin(life * 8.0)), 0, TAU, 32, Color(DarkraiFx.VIOLET, 0.6), 3.0, true)
				for i in 5:
					var y := fposmod(life * 90.0 + i * 25.0, 110.0)
					draw_circle(c2 + Vector2((i - 2) * 12.0, -y), 4.0, Color(DarkraiFx.SMOKE, 1.0 - y / 110.0))
		# Sleeping units (anyone's sleep): drifting Z's. Drowsy units: a slow sway of dots.
		for u in w.units:
			if u.dead or not u.visible:
				continue
			var top: Vector2 = u.global_position + Vector2(0, u.bar_top() * 0.9 - 12.0)
			if u.flags & Unit.F_SLEEP:
				for i in 3:
					var ph := fposmod(life * 0.7 + i / 3.0, 1.0)
					var p := top + Vector2(10.0 + ph * 22.0 + sin(ph * 6.0) * 4.0, -ph * 40.0)
					_z(p, 6.0 + ph * 6.0, Color(DarkraiFx.PALE, 1.0 - ph))
			elif u.flags & Unit.F_DROWSY:
				for i in 3:
					var x := (i - 1) * 9.0 + sin(life * 3.0 + i) * 3.0
					draw_circle(top + Vector2(x, sin(life * 2.0 + i * 0.7) * 3.0), 2.5, Color(DarkraiFx.PALE, 0.8))

	func _z(p: Vector2, s: float, col: Color) -> void:
		draw_polyline(PackedVector2Array([p + Vector2(-s, -s), p + Vector2(s, -s), p + Vector2(-s, s), p + Vector2(s, s)]), col, maxf(s * 0.3, 1.5), true)
