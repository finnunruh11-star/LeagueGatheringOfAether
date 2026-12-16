class_name LegFx
extends Node2D
## Visuals for Son Goku's Third Leg (characters/leg). Everything here is drawn in code and played on every client;
## the gameplay never reads it, so it can be restyled or replaced freely (the body itself is the sprite sheet made
## by tools/leg_sprites/make_sprites.py).
##   LegFx.play(w, d)   one-shot effects sent by LegKit as World.fx("legfx", d); d.k is the effect:
##       q (dust streak of the Walk dash), wall (an enemy slammed into a wall), jump (W take-off), fall (the shadow
##       growing at the landing spot), land (W shockwave), kick (E, `n` = aura spent)
##   LegFx.state(w, d)  host state ("leg_state"): in the sky (the leg is hidden and its own camera zooms out),
##       unstoppable (a pale ring at its foot) and the White Beam (direction, length, width), drawn every frame by one
##       Overlay per world.

const SKIN := Color(0.93, 0.76, 0.62)
const DUST := Color(0.78, 0.7, 0.58)
const WHITE := Color(1.0, 1.0, 1.0)
const GOLD := Color(1.0, 0.9, 0.55)
const DURS := {"q": 0.6, "wall": 0.6, "jump": 0.7, "land": 0.8, "kick": 0.7}
const SKY_ZOOM := 0.45   # the camera zoom while in the sky (the furthest out the game allows)

static var _overlays := {}

var k := ""
var d := {}
var t := 0.0
var dur := 1.0


static func play(w: World, data: Dictionary) -> void:
	if w == null or w.fx_layer == null:
		return
	var f := LegFx.new()
	f.k = str(data.get("k", ""))
	f.d = data
	f.dur = float(data.get("dur", DURS.get(f.k, 0.6))) + (0.3 if f.k == "fall" else 0.0)
	f.global_position = data.get("p", Vector2.ZERO)
	f.z_index = 5
	w.fx_layer.add_child(f)
	overlay(w)
	if f.k == "kick":
		var n := int(data.get("n", 0))
		var words := {0: "kick", 10: "Kick!", 20: "KICK!", 30: "KICK!!", 40: "MEGA KICK!!", 50: "TOTAL KICK"}
		w.fx("text", {"pos": f.global_position + Vector2(0, -90), "text": str(words.get(n, "KICK!")),
			"color": GOLD if n < 50 else Color(1.0, 0.35, 0.3), "size": 16 + n / 3})


static func state(w: World, data: Dictionary) -> void:
	if w == null or w.fx_layer == null:
		return
	overlay(w).states[int(data.get("c", 0))] = data


static func overlay(w: World) -> Overlay:
	var id := w.get_instance_id()
	var o = _overlays.get(id)
	if not is_instance_valid(o):
		o = Overlay.new()
		o.world = w
		w.fx_layer.add_child(o)
		_overlays[id] = o
	return o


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
			# Dust kicked up along the dash, and little hop prints.
			var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
			var ln: float = float(d.get("len", 400.0))
			for i in 9:
				var p := dir * ln * (i / 8.0) * minf(f * 2.5, 1.0)
				draw_circle(p + dir.orthogonal() * sin(i * 2.1) * 14.0, 18.0 + 6.0 * sin(i * 1.7), Color(DUST, 0.35 * fade))
				if i % 2 == 0:
					draw_circle(p, 7.0, Color(SKIN.darkened(0.4), 0.45 * fade))
		"wall":
			for i in 8:
				var a := i * TAU / 8.0
				draw_line(Vector2.from_angle(a) * 12.0, Vector2.from_angle(a) * (30.0 + 40.0 * f), Color(GOLD, fade), 4.0, true)
			draw_circle(Vector2.ZERO, 22.0 * (1.0 + f), Color(WHITE, 0.4 * fade))
		"jump":
			draw_arc(Vector2.ZERO, 40.0 + 160.0 * f, 0.0, TAU, 40, Color(DUST, 0.7 * fade), 8.0 * fade + 1.0, true)
			for i in 6:
				var x := (i - 2.5) * 12.0
				draw_line(Vector2(x, -20.0 - 400.0 * f), Vector2(x, -60.0 - 600.0 * f), Color(WHITE, 0.6 * fade), 3.0, true)
		"fall":
			# The shadow of the falling leg grows at the landing spot until it lands.
			var r: float = float(d.get("r", 350.0))
			var g := clampf(t / maxf(float(d.get("dur", 0.4)), 0.01), 0.0, 1.0)
			draw_circle(Vector2.ZERO, 30.0 + 50.0 * g, Color(0, 0, 0, 0.25 + 0.35 * g))
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(GOLD, 0.8 * (1.0 - maxf(g - 0.9, 0.0) * 10.0)), 3.0, true)
		"land":
			var r: float = float(d.get("r", 350.0))
			draw_circle(Vector2.ZERO, r * minf(f * 3.0, 1.0), Color(DUST, 0.3 * fade))
			draw_arc(Vector2.ZERO, r * minf(f * 2.0, 1.0), 0.0, TAU, 56, Color(WHITE, fade), 10.0 * fade + 2.0, true)
			for i in 12:
				var a := i * TAU / 12.0 + 0.2
				draw_line(Vector2.from_angle(a) * r * 0.3 * f, Vector2.from_angle(a) * r * (0.5 + 0.5 * f), Color(DUST.darkened(0.3), 0.6 * fade), 5.0, true)
		"kick":
			var n := float(d.get("n", 0))
			var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
			var big := 1.0 + n / 25.0
			draw_circle(Vector2.ZERO, 26.0 * big * (0.6 + f), Color(WHITE, 0.55 * fade))
			for i in 7:
				var a := dir.angle() + (i - 3) * 0.28
				draw_line(Vector2.from_angle(a) * 20.0 * big, Vector2.from_angle(a) * (40.0 + 60.0 * f) * big, Color(GOLD if n < 50 else Color(1, 0.3, 0.25), fade), 4.0, true)


## Draws the per-champion states every frame.
class Overlay extends Node2D:
	var world: World
	var states := {}
	var _hidden := {}        # net_id -> true while we hid the unit for the sky
	var _saved_zoom := -1.0

	func _ready() -> void:
		z_index = 6
		process_priority = 50   # after the fog of war decided who is visible (in the sky: hidden for everyone)

	func _process(_delta: float) -> void:
		var lc = world.local_champion if is_instance_valid(world) else null
		var sky_local := false
		for id in states.keys():
			var st: Dictionary = states[id]
			var u = world.entities.get(int(id)) if is_instance_valid(world) else null
			if not is_instance_valid(u):
				states.erase(id)
				continue
			var sky := bool(st.get("sky", false))
			if sky:
				u.visible = false
				_hidden[id] = true
			elif _hidden.has(id):
				u.visible = true
				_hidden.erase(id)
			if sky and u == lc:
				sky_local = true
		# Its own player sees the map from high above while the leg is in the sky.
		if sky_local and _saved_zoom < 0.0:
			_saved_zoom = world.cam_zoom
			world.cam_zoom = SKY_ZOOM
		elif not sky_local and _saved_zoom >= 0.0:
			world.cam_zoom = _saved_zoom
			_saved_zoom = -1.0
		queue_redraw()

	func _draw() -> void:
		var tm := Time.get_ticks_msec() / 1000.0
		for id in states:
			var st: Dictionary = states[id]
			var u = world.entities.get(int(id))
			if not is_instance_valid(u) or u.dead or bool(st.get("sky", false)):
				continue
			var p: Vector2 = u.global_position
			if bool(st.get("unstop", false)) and u.visible:
				var r: float = u.radius + 18.0 + 3.0 * sin(tm * 6.0)
				draw_arc(p, r, 0.0, TAU, 40, Color(GOLD, 0.55), 3.0, true)
				draw_arc(p, r + 7.0, tm * 2.0, tm * 2.0 + 2.0, 16, Color(WHITE, 0.4), 2.0, true)
			var b = st.get("beam")
			if b is Array and b.size() >= 3:
				var dir := Vector2.from_angle(float(b[0]))
				var ln := float(b[1])
				var wd := float(b[2])
				var from := p + dir * 30.0 + Vector2(0, -60)
				var to := p + dir * ln
				var flick := 0.85 + 0.15 * sin(tm * 40.0)
				draw_line(from, to, Color(0.85, 0.92, 1.0, 0.25), wd, true)
				draw_line(from, to, Color(WHITE, 0.55 * flick), wd * 0.6, true)
				draw_line(from, to, Color(WHITE, 0.95), wd * 0.25, true)
				draw_circle(from, wd * 0.35, Color(WHITE, 0.9))
				draw_circle(to, wd * 0.45 * flick, Color(WHITE, 0.6))
