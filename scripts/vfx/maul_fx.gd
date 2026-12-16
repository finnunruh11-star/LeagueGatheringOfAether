class_name MaulFx
extends Node2D
## Visuals for Maul (characters/maul): ground cracks, craters and shockwaves drawn in code, plus particle bursts
## (dust clouds, flying rock chunks, metal sparks, embers). Played on every client; the gameplay never reads any of
## it, so it can be restyled freely. The rock chunks are rendered in Blender (characters/maul/fx/rocks.png, 4 frames,
## made by tools/maul_sprites/maul_blender.py); the dust texture is generated here.
##   MaulFx.play(w, d)   one-shot effects sent as World.fx("maulfx", d) by MaulKit; d.k is the effect:
##       q (Skullbashing), splash (passive area hit), w_on / w_off (True Juggernaut), e_jump / e_land (Seismic Leap),
##       r_grab / r_wall / r_release (Hands On), daze (stun marker over a unit), slowed (passive slow shimmer under a
##       unit). `s` is her size (effects grow with her); `u` + `dur` make daze / slowed follow that unit.
##   MaulFx.state(w, d)  host state ("maul_state"): the stance aura while W is up, and her heavy footsteps.

const DUST := Color(0.72, 0.64, 0.53)
const DUST_DARK := Color(0.42, 0.36, 0.3)
const IRON := Color(0.62, 0.64, 0.7)
const AMBER := Color(1.0, 0.68, 0.24)       # her accent: the visor glow, hot sparks
const BRONZE := Color(0.86, 0.6, 0.26)
const GOLD := Color(1.0, 0.84, 0.45)         # the juggernaut sheen
const SLOW := Color(0.8, 0.74, 0.62)
const HOT := Color(1.0, 0.86, 0.55)
const CRACK := Color(0.16, 0.11, 0.08)
const DURS := {"q": 1.6, "splash": 0.7, "w_on": 0.9, "w_off": 0.5, "e_jump": 1.0, "e_land": 2.2, "r_grab": 0.9, "r_wall": 1.8,
	"r_release": 0.6}

static var _overlays := {}
static var _dust_tex: Texture2D = null
static var _rocks_mat: CanvasItemMaterial = null

var k := ""
var d := {}
var t := 0.0
var dur := 1.0
var seed_v := 0
var cracks: Array = []   # [PackedVector2Array, width]


static func play(w: World, data: Dictionary) -> void:
	if w == null or w.fx_layer == null:
		return
	var kind := str(data.get("k", ""))
	var p: Vector2 = data.get("p", Vector2.ZERO)
	match kind:
		"q": w._sfx("maul_swing", p, -11.0)
		"w_on", "w_off": w._sfx("maul_stance", p, -14.0)
		"e_jump": w._sfx("maul_leap", p, -12.0)
		"e_land", "r_wall": w._sfx("maul_land", p, -10.0)
		"r_cast": w._sfx("maul_grab", p, -11.0)
	var s := clampf(float(data.get("s", 1.0)), 0.6, 3.0)
	var dir: Vector2 = Vector2(data.get("dir", Vector2.RIGHT)).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var top := w.fx_layer
	var under := w.under_layer if w.under_layer != null else w.fx_layer
	if kind == "daze" or kind == "slowed":
		var u = w.entities.get(int(data.get("u", -1)))
		if not is_instance_valid(u):
			return
		var m := MaulFx.new()
		m.k = kind
		m.d = data
		m.dur = clampf(float(data.get("dur", 1.0)), 0.1, 4.0)
		m.global_position = u.global_position
		m.z_index = 3 if kind == "daze" else -1
		(top if kind == "daze" else under).add_child(m)
		return
	match kind:
		"q":
			var r := float(data.get("r", 200.0))
			_decal(w, data, p, r, 1.6)
			Vfx.flash(top, p, Color(HOT, 0.9), r * 0.45, 0.18)
			Vfx.flash(top, p, Color(AMBER, 0.75), r * 1.05, 0.42, Vfx.ring(), 1.15)
			dust(under, p, r * 0.55, 26, 1.1, 260.0 * s, DUST)
			rocks(top, p, r * 0.3, 14, 520.0, s)
			sparks(top, p, 18, 520.0, -PI / 2.0, 150.0)
			w.shake_at(p, 6.0)
		"splash":
			var r := float(data.get("r", 175.0))
			Vfx.flash(top, p, Color(DUST.lightened(0.3), 0.55), r, 0.3, Vfx.ring(), 1.1)
			dust(under, p, r * 0.35, 10, 0.8, 160.0 * s, DUST)
			rocks(top, p, 18.0, 5, 340.0, s * 0.8)
			sparks(top, p, 8, 380.0, -PI / 2.0, 120.0)
		"w_on":
			Vfx.flash(top, p, Color(GOLD, 0.85), 140.0 * s, 0.5, Vfx.ring(), 1.4)
			Vfx.flash(top, p, Color(BRONZE, 0.55), 110.0 * s, 0.45)
			Vfx.flash(top, p, Color(1, 1, 1, 0.5), 60.0 * s, 0.2)
			embers(top, p, 50.0 * s, 26, 1.3)
			dust(under, p, 60.0 * s, 16, 1.0, 200.0 * s, DUST)
			sparks(top, p, 14, 420.0, -PI / 2.0, 180.0)
			w.fx("text", {"pos": p + Vector2(0, -150.0 * s), "text": "JUGGERNAUT", "color": GOLD, "size": 20, "cosmetic": true})
			w.shake_at(p, 3.0)
		"w_off":
			dust(under, p, 50.0 * s, 10, 0.8, 120.0 * s, DUST)
		"e_jump":
			Vfx.flash(top, p, Color(DUST.lightened(0.2), 0.7), 150.0 * s, 0.4, Vfx.ring(), 1.3)
			dust(under, p, 70.0 * s, 30, 1.3, 330.0 * s, DUST)
			rocks(top, p, 40.0 * s, 12, 560.0, s)
			_decal(w, data, p, 110.0 * s, 1.4)
			w.shake_at(p, 4.0)
			var to: Vector2 = data.get("to", p)
			var f := MaulFx.new()
			f.k = "e_mark"
			f.d = data
			f.dur = maxf(float(data.get("dur", 0.6)), 0.15)
			f.global_position = to
			f.z_index = -1
			under.add_child(f)
		"e_land":
			var r := float(data.get("r", 325.0))
			var r2 := float(data.get("r2", 100.0))
			_decal(w, data, p, r, 2.4)
			Vfx.flash(top, p, Color(1, 1, 1, 1.0), r2 * 1.3, 0.2)
			Vfx.flash(top, p, Color(HOT, 1.0), r2 * 0.8, 0.45)
			Vfx.flash(top, p, Color(HOT, 0.95), r2 * 1.4, 0.35, Vfx.ring(), 1.2)
			Vfx.flash(top, p, Color(AMBER, 0.8), r, 0.55, Vfx.ring(), 1.12)
			Vfx.flash(top, p, Color(DUST, 0.6), r * 1.15, 0.9, Vfx.ring(), 1.18)
			dust(under, p, r * 0.6, 46, 1.6, 420.0 * s, DUST)
			dust(under, p, r * 0.25, 18, 1.9, 160.0 * s, DUST_DARK)
			rocks(top, p, r2 * 0.6, 30, 720.0, s * 1.15)
			sparks(top, p, 28, 640.0, -PI / 2.0, 170.0)
			embers(top, p, r2, 18, 1.1)
			w.shake_at(p, 11.0)
		"r_grab":
			Vfx.flash(top, p, Color(IRON.lightened(0.3), 0.9), 70.0 * s, 0.22)
			sparks(top, p, 16, 480.0, dir.angle(), 70.0)
			var tr := MaulFx.new()
			tr.k = "r_trail"
			tr.d = data
			tr.dur = float(data.get("dur", 0.5)) + 0.9
			tr.global_position = p
			tr.z_index = -1
			under.add_child(tr)
			var u = w.entities.get(int(data.get("u", -1)))
			if is_instance_valid(u):
				_trail_dust(w, u, float(data.get("dur", 0.5)), dir)
		"r_wall":
			_decal(w, data, p + dir * 30.0, 150.0, 1.8)
			Vfx.flash(top, p + dir * 40.0, Color(1, 1, 1, 0.95), 90.0, 0.16)
			Vfx.flash(top, p + dir * 40.0, Color(AMBER, 0.9), 220.0, 0.5, Vfx.ring(), 1.2)
			rocks(top, p + dir * 50.0, 40.0, 26, 680.0, 1.2, -dir.angle() + PI)
			dust(under, p + dir * 40.0, 70.0, 30, 1.4, 300.0, DUST)
			sparks(top, p + dir * 40.0, 26, 600.0, (-dir).angle(), 110.0)
			w.shake_at(p, 12.0)
		"r_release":
			dust(under, p, 50.0, 12, 0.9, 150.0, DUST)
	if DURS.has(kind) and kind in ["q", "splash", "e_land", "r_wall", "w_on"]:
		var f := MaulFx.new()
		f.k = kind
		f.d = data
		f.dur = float(DURS[kind])
		f.global_position = p
		f.z_index = 2
		top.add_child(f)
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
		o.world = w
		(w.under_layer if w.under_layer != null else w.fx_layer).add_child(o)
		_overlays[id] = o
	return o


# ---------------------------------------------------------------- textures ---

## Soft, lumpy dust puff (white; tinted by the particles' color).
static func dust_tex() -> Texture2D:
	if _dust_tex == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.09
		n.fractal_octaves = 3
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var dd := Vector2(x - 31.5, y - 31.5).length() / 31.5
				var fall := clampf(1.0 - dd, 0.0, 1.0)
				fall = fall * fall * (3.0 - 2.0 * fall)
				var nz := 0.55 + 0.45 * n.get_noise_2d(x, y)
				var sh := 0.82 + 0.18 * clampf((31.5 - y) / 31.5, -1.0, 1.0)   # lit from above
				img.set_pixel(x, y, Color(sh, sh, sh, clampf(fall * nz * 1.25, 0.0, 1.0)))
		_dust_tex = ImageTexture.create_from_image(img)
	return _dust_tex


static func rocks_material() -> CanvasItemMaterial:
	if _rocks_mat == null:
		_rocks_mat = CanvasItemMaterial.new()
		_rocks_mat.particles_animation = true
		_rocks_mat.particles_anim_h_frames = 4
		_rocks_mat.particles_anim_v_frames = 1
		_rocks_mat.particles_anim_loop = false
	return _rocks_mat


static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for pt in points:
		c.add_point(Vector2(pt[0], pt[1]))
	return c


static func _ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	return g


static func _free_later(p: Node, life: float) -> void:
	p.get_tree().create_timer(life + 0.4, false).timeout.connect(p.queue_free)


# --------------------------------------------------------------- particles ---

## A ring of billowing dust pushed outward (radial acceleration), growing as it fades.
static func dust(parent: Node, pos: Vector2, radius: float, amount: int, life: float, push: float, col: Color) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.randomness = 0.4
	p.texture = dust_tex()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(radius, 1.0)
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = push * 0.15
	p.initial_velocity_max = push * 0.35
	p.radial_accel_min = push * 0.5
	p.radial_accel_max = push * 1.1
	p.damping_min = push * 0.9
	p.damping_max = push * 1.6
	p.gravity = Vector2(0, -24)
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_min = 1.0 + radius / 120.0
	p.scale_amount_max = 1.9 + radius / 85.0
	p.scale_amount_curve = _curve([[0.0, 0.45], [0.35, 0.85], [1.0, 1.25]])
	p.color = col
	p.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)], [0.0, 0.08, 0.55, 1.0])
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent.add_child(p)
	p.emitting = true
	_free_later(p, life)


## Rock chunks thrown up and falling back (screen "up" is height), spinning. `toward`: an angle to throw them along
## (INF = all around).
static func rocks(parent: Node, pos: Vector2, radius: float, amount: int, speed: float, s: float, toward := INF) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var tex := Content.char_texture("maul", "fx/rocks.png")
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(amount, 1)
	p.lifetime = 0.85
	p.randomness = 0.3
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(radius, 1.0)
	if toward == INF:
		p.direction = Vector2.UP
		p.spread = 62.0
	else:
		p.direction = Vector2.from_angle(toward) + Vector2(0, -0.8)
		p.spread = 45.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, 1500)
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	if tex != null:
		p.texture = tex
		p.material = rocks_material()
		p.anim_offset_min = 0.0
		p.anim_offset_max = 1.0
		p.scale_amount_min = 0.35 * s
		p.scale_amount_max = 0.75 * s
		p.color = Color(0.62, 0.55, 0.48)
	else:
		p.scale_amount_min = 4.0 * s
		p.scale_amount_max = 8.0 * s
		p.color = DUST_DARK
	p.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 0.8, 1.0])
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent.add_child(p)
	p.emitting = true
	_free_later(p, 0.85)
	# Fine grit with them.
	Vfx.particles(parent, pos, DUST_DARK, int(amount * 1.4), speed * 0.8, 0.6, 2.6, Vector2(0, 1300), Vector2.UP, 70.0)


## Bright metal sparks (additive) from iron hitting stone.
static func sparks(parent: Node, pos: Vector2, amount: int, speed: float, ang: float, spread: float) -> void:
	Vfx.particles(parent, pos, HOT, amount, speed, 0.38, 3.0, Vector2(0, 900), Vector2.from_angle(ang), spread, true)
	Vfx.particles(parent, pos, AMBER, int(amount * 0.6), speed * 0.7, 0.5, 2.4, Vector2(0, 700), Vector2.from_angle(ang), spread * 1.2, true)


## Glowing embers rising slowly.
static func embers(parent: Node, pos: Vector2, radius: float, amount: int, life: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.7
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.randomness = 0.5
	p.texture = Vfx.glow()
	p.material = Vfx.add_material()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = maxf(radius, 1.0)
	p.direction = Vector2.UP
	p.spread = 35.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 170.0
	p.gravity = Vector2(0, -60)
	p.tangential_accel_min = -40.0
	p.tangential_accel_max = 40.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.3
	p.color_ramp = _ramp([Color(1.0, 0.92, 0.65, 0.0), Color(1.0, 0.8, 0.4, 1.0), Color(0.95, 0.55, 0.2, 0.8), Color(0.45, 0.28, 0.12, 0.0)], [0.0, 0.1, 0.6, 1.0])
	parent.add_child(p)
	p.emitting = true
	_free_later(p, life)


## A dust cloud and a spray of sparks (armor scraping the ground) that follow a carried unit for `dur` seconds
## (Hands On).
static func _trail_dust(w: World, u: Node2D, dur: float, dir := Vector2.RIGHT) -> void:
	var sp := CPUParticles2D.new()
	sp.amount = 36
	sp.lifetime = 0.4
	sp.texture = Vfx.glow()
	sp.material = Vfx.add_material()
	sp.direction = -dir
	sp.spread = 55.0
	sp.initial_velocity_min = 180.0
	sp.initial_velocity_max = 430.0
	sp.gravity = Vector2(0, 700)
	sp.scale_amount_min = 0.05
	sp.scale_amount_max = 0.13
	sp.color_ramp = _ramp([Color(1, 0.95, 0.75, 1), Color(AMBER, 0.9), Color(0.6, 0.3, 0.1, 0.0)], [0.0, 0.5, 1.0])
	sp.local_coords = false
	sp.global_position = u.global_position
	w.fx_layer.add_child(sp)
	sp.emitting = true
	var st := sp.create_tween()
	st.tween_method(func(_v: float) -> void:
		if is_instance_valid(u) and is_instance_valid(sp):
			sp.global_position = u.global_position - dir * 20.0, 0.0, 1.0, maxf(dur, 0.05))
	st.tween_callback(func() -> void:
		if is_instance_valid(sp):
			sp.emitting = false)
	_free_later(sp, dur + 0.5)
	var under: Node = w.under_layer if w.under_layer != null else w.fx_layer
	var p := CPUParticles2D.new()
	p.amount = 40
	p.lifetime = 0.8
	p.texture = dust_tex()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 30.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 70.0
	p.damping_min = 40.0
	p.damping_max = 80.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	p.scale_amount_curve = _curve([[0.0, 0.5], [1.0, 1.3]])
	p.color = DUST
	p.color_ramp = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)], [0.0, 0.1, 1.0])
	p.local_coords = false
	p.global_position = u.global_position
	under.add_child(p)
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_method(func(_v: float) -> void:
		if is_instance_valid(u) and is_instance_valid(p):
			p.global_position = u.global_position, 0.0, 1.0, maxf(dur, 0.05))
	tw.tween_callback(func() -> void:
		if is_instance_valid(p):
			p.emitting = false)
	_free_later(p, dur + 0.8)


## Cracks and a crater on the ground (under the units), fading out.
static func _decal(w: World, data: Dictionary, pos: Vector2, r: float, life: float) -> void:
	var under: Node = w.under_layer if w.under_layer != null else w.fx_layer
	var f := MaulFx.new()
	f.k = "decal"
	f.d = data.duplicate()
	f.d["r"] = r
	f.dur = life
	f.global_position = pos
	f.z_index = -1
	f.seed_v = int(abs(pos.x * 13.0 + pos.y * 7.0)) % 100000
	f._make_cracks(r)
	under.add_child(f)


func _make_cracks(r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := 7 + rng.randi_range(0, 3)
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / n
		var pts := PackedVector2Array([Vector2.from_angle(a) * r * 0.12])
		var ln := r * rng.randf_range(0.55, 1.0)
		var steps := 5
		var cur := pts[0]
		for j in steps:
			a += rng.randf_range(-0.45, 0.45)
			cur += Vector2.from_angle(a) * ln / steps
			pts.append(cur)
		cracks.append([pts, rng.randf_range(3.0, 6.0)])
		if rng.randf() < 0.6:   # a branch
			var b := PackedVector2Array([pts[2]])
			var bc := pts[2]
			var ba := a + rng.randf_range(0.6, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)
			for j in 3:
				ba += rng.randf_range(-0.4, 0.4)
				bc += Vector2.from_angle(ba) * ln * 0.13
				b.append(bc)
			cracks.append([b, 2.0])


func _process(delta: float) -> void:
	t += delta
	if t >= dur:
		queue_free()
		return
	if k == "daze" or k == "slowed":   # follow the unit
		var u = Game.world.entities.get(int(d.get("u", -1))) if Game.world != null else null
		if not is_instance_valid(u) or u.dead:
			queue_free()
			return
		global_position = u.global_position
		d["ur"] = float(u.radius)
	queue_redraw()


func _draw() -> void:
	var f := clampf(t / dur, 0.0, 1.0)
	var fade := 1.0 - f
	var s := clampf(float(d.get("s", 1.0)), 0.6, 3.0)
	match k:
		"decal":
			var r := float(d.get("r", 200.0))
			var a := minf(1.0, fade * 1.6)
			var grow := minf(t / 0.12, 1.0)
			draw_circle(Vector2.ZERO, r * 0.3, Color(0.1, 0.07, 0.05, 0.35 * a))
			draw_circle(Vector2.ZERO, r * 0.18, Color(0.05, 0.03, 0.02, 0.4 * a))
			for c in cracks:
				var pts: PackedVector2Array = c[0]
				var m := maxi(2, int(ceil(pts.size() * grow)))
				var sub := pts.slice(0, m)
				draw_polyline(sub, Color(CRACK, 0.85 * a), float(c[1]), true)
				# glowing heat in the fresh cracks
				if t < 0.6:
					draw_polyline(sub, Color(AMBER, 0.7 * (1.0 - t / 0.6)), float(c[1]) * 0.35, true)
		"q", "e_land":
			var r := float(d.get("r", 200.0))
			var g := minf(f * 3.0, 1.0)
			draw_arc(Vector2.ZERO, r * g, 0.0, TAU, 64, Color(HOT, 0.9 * fade), 7.0 * fade + 1.0, true)
			draw_arc(Vector2.ZERO, r * g * 0.82, 0.0, TAU, 64, Color(DUST, 0.55 * fade), 14.0 * fade + 1.0, true)
			if k == "e_land":
				var r2 := float(d.get("r2", 100.0))
				draw_circle(Vector2.ZERO, r2, Color(AMBER, 0.25 * fade))
				draw_arc(Vector2.ZERO, r2, 0.0, TAU, 40, Color(HOT, 0.9 * fade), 4.0, true)
				# The bright spike at the center: light shooting out of the impact point.
				if t < 0.4:
					var sf := 1.0 - t / 0.4
					draw_circle(Vector2.ZERO, r2 * 0.35 * sf, Color(1, 0.97, 0.85, 0.9 * sf))
					for i in 12:
						var a := i * TAU / 12.0 + float(seed_v % 7) * 0.2
						var l0 := r2 * 0.25
						var l1 := r2 * (0.7 + 0.9 * minf(t / 0.15, 1.0)) * (1.0 if i % 2 == 0 else 0.7)
						draw_line(Vector2.from_angle(a) * l0, Vector2.from_angle(a) * l1, Color(HOT, sf), 6.0 * sf + 1.0, true)
		"splash":
			var r := float(d.get("r", 175.0))
			draw_arc(Vector2.ZERO, r * minf(f * 4.0, 1.0), 0.0, TAU, 48, Color(DUST.lightened(0.25), 0.6 * fade), 4.0 * fade + 1.0, true)
		"w_on":
			for i in 10:
				var a := i * TAU / 10.0 + f
				draw_line(Vector2.from_angle(a) * 40.0 * s, Vector2.from_angle(a) * (60.0 + 120.0 * f) * s, Color(GOLD, 0.75 * fade), 4.0, true)
		"r_wall":
			var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
			for i in 9:
				var a := (-dir).angle() + (i - 4) * 0.3
				draw_line(dir * 40.0 + Vector2.from_angle(a) * 20.0, dir * 40.0 + Vector2.from_angle(a) * (60.0 + 110.0 * f), Color(HOT, fade), 5.0 * fade + 1.0, true)
		"e_mark":
			# The landing spot while she is in the air: a shadow that grows and a cracking warning ring.
			var r := float(d.get("r", 325.0))
			var r2 := float(d.get("r2", 100.0))
			var g := f
			draw_circle(Vector2.ZERO, r * (0.2 + 0.25 * g), Color(0, 0, 0, 0.18 + 0.3 * g))
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(AMBER, 0.45 + 0.4 * g), 3.0, true)
			draw_arc(Vector2.ZERO, r * g, 0.0, TAU, 64, Color(AMBER, 0.25), 2.0, true)
			draw_arc(Vector2.ZERO, r2, 0.0, TAU, 40, Color(HOT, 0.6 + 0.4 * g), 3.0, true)
		"r_trail":
			# Gouges in the ground behind the carried enemy.
			var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
			var ln := float(d.get("len", 300.0))
			var cd := maxf(float(d.get("dur", 0.5)), 0.05)
			var g := minf(t / cd, 1.0)
			var a := minf(1.0, (1.0 - maxf(t - cd, 0.0) / 0.9))
			var side := dir.orthogonal()
			for o in [-18.0, 0.0, 18.0]:
				draw_line(side * o, side * o + dir * ln * g, Color(CRACK, 0.55 * a), 5.0, true)
			draw_line(Vector2.ZERO, dir * ln * g, Color(DUST, 0.35 * a), 50.0, true)
			var heat := clampf(1.0 - t / (cd + 0.5), 0.0, 1.0)
			if heat > 0.0:   # the fresh furrow still glows where her armor scraped it
				draw_line(dir * ln * g * (1.0 - heat), dir * ln * g, Color(AMBER, 0.65 * heat), 4.0, true)
		"daze":
			# Stunned: bronze rivets circling over the head, like a rung bell.
			var ur := float(d.get("ur", 40.0))
			var hp := Vector2(0, -ur * 1.15 - 12.0)
			var al := minf(1.0, fade * 4.0)
			draw_set_transform(hp, 0.0, Vector2(1.0, 0.38))
			draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 32, Color(BRONZE, 0.45 * al), 3.0, true)
			draw_set_transform(Vector2.ZERO)
			for i in 3:
				var a := t * 6.0 + i * TAU / 3.0
				var q := hp + Vector2(cos(a) * 30.0, sin(a) * 30.0 * 0.38)
				var front := 0.6 + 0.4 * sin(a)
				draw_circle(q, 9.0, Color(GOLD, 0.22 * al))
				draw_circle(q, 5.0 * (0.8 + 0.3 * front), Color(BRONZE.lightened(0.25 * front), al))
				draw_circle(q + Vector2(-1.5, -1.5), 1.8, Color(1, 0.95, 0.8, 0.9 * al))
		"slowed":
			# The passive slow: a faint ripple of dust under the feet.
			var ur := float(d.get("ur", 40.0))
			var al := minf(1.0, fade * 2.0)
			draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, 0.45))
			for i in 2:
				var ph := fmod(t * 2.2 + i * 0.5, 1.0)
				draw_arc(Vector2.ZERO, ur * (0.9 + 0.5 * ph), 0.0, TAU, 40, Color(SLOW, 0.45 * al * (1.0 - ph)), 3.0, true)
			draw_circle(Vector2.ZERO, ur * 0.9, Color(SLOW, 0.1 * al))
			draw_set_transform(Vector2.ZERO)


## Draws per-Maul state every frame: the juggernaut aura while W is up, and dust under her heavy footsteps.
class Overlay extends Node2D:
	var world: World
	var states := {}
	var _last := {}    # net_id -> [last step position, step parity]
	var _hp := {}      # net_id -> [last hp, last shimmer time]

	func _ready() -> void:
		z_index = 1

	func _process(_delta: float) -> void:
		if not is_instance_valid(world):
			return
		for id in states.keys():
			var st: Dictionary = states[id]
			var u = world.entities.get(int(id))
			if not is_instance_valid(u):
				states.erase(id)
				_last.erase(id)
				continue
			if u.dead or not u.visible:
				continue
			var s: float = clampf(float(u.stats.get("size", 1.0)) if u.stats is Dictionary else 1.0, 0.6, 3.0)
			if bool(st.get("steps", true)):
				var last = _last.get(id)
				var p: Vector2 = u.global_position
				if last == null:
					_last[id] = [p, 0]
				elif p.distance_to(last[0]) >= 95.0 * s:
					var mv: Vector2 = (p - last[0]).normalized()
					var par: int = int(last[1])
					var foot := p + mv.orthogonal() * (22.0 if par == 0 else -22.0) * s + Vector2(0, 8.0)
					if p.distance_to(last[0]) < 400.0:   # not after a teleport
						if bool(st.get("w", false)):   # the juggernaut stomps: heavier dust and sparks
							MaulFx.dust(self, foot, 16.0 * s, 9, 0.9, 120.0 * s, MaulFx.DUST)
							MaulFx.sparks(world.fx_layer, foot, 5, 240.0, -PI / 2.0, 90.0)
						else:
							MaulFx.dust(self, foot, 10.0 * s, 4, 0.7, 70.0 * s, MaulFx.DUST)
					_last[id] = [p, 1 - par]
			# During W, hits glance off: a quick gold shimmer when her health drops (half damage).
			var hv: Array = _hp.get(id, [float(u.hp), -1.0])
			var tm := Time.get_ticks_msec() / 1000.0
			if bool(st.get("w", false)) and float(u.hp) < float(hv[0]) - 1.0 and tm - float(hv[1]) > 0.18:
				Vfx.flash(world.fx_layer, u.global_position + Vector2(0, -u.radius * 0.6), Color(MaulFx.GOLD, 0.6),
					u.radius + 34.0, 0.28, Vfx.ring(), 1.18)
				MaulFx.sparks(world.fx_layer, u.global_position + Vector2(0, -u.radius * 0.6), 4, 260.0, -PI / 2.0, 160.0)
				hv[1] = tm
			hv[0] = float(u.hp)
			_hp[id] = hv
		queue_redraw()

	func _draw() -> void:
		var tm := Time.get_ticks_msec() / 1000.0
		for id in states:
			var st: Dictionary = states[id]
			if not bool(st.get("w", false)):
				continue
			var u = world.entities.get(int(id))
			if not is_instance_valid(u) or u.dead or not u.visible:
				continue
			var p: Vector2 = u.global_position
			var r: float = u.radius + 24.0
			var pulse := 0.5 + 0.5 * sin(tm * 5.0)
			# A bronze-gold sheen: a warm glow, a pulsing ring and a glint of light sweeping around it.
			draw_circle(p, r + 10.0, Color(MaulFx.GOLD, 0.07 + 0.05 * pulse))
			draw_arc(p, r + 6.0 * pulse, 0.0, TAU, 56, Color(MaulFx.BRONZE, 0.55 + 0.25 * pulse), 4.0, true)
			draw_arc(p, r + 6.0 * pulse, tm * 3.2, tm * 3.2 + 0.7, 14, Color(1.0, 0.95, 0.8, 0.85), 5.0, true)
			draw_arc(p, r + 16.0, tm * 1.5, tm * 1.5 + PI * 0.6, 20, Color(MaulFx.BRONZE.darkened(0.2), 0.6), 3.0, true)
			draw_arc(p, r + 16.0, tm * 1.5 + PI, tm * 1.5 + PI * 1.6, 20, Color(MaulFx.BRONZE.darkened(0.2), 0.6), 3.0, true)
			# Iron rivets around the ring, like a shield wall.
			for i in 8:
				var a := tm * 1.5 + i * TAU / 8.0
				draw_circle(p + Vector2.from_angle(a) * (r + 16.0), 4.0, Color(MaulFx.GOLD, 0.75))
