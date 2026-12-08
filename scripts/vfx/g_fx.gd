class_name GFx
extends RefCounted
## Visuals for G. "The Newbie" (characters/g): a rookie warlord with a huge double axe tied to his wrist by a rope.
## Visual language (PLAN.md section 5 + reviewer round 0, P0-1 "not Hackan"):
##   cuts     = steel-white smears with a warm orange rim (#FF8A3A), never red
##   impacts  = orange sparks + tan dust + chunky debris (weight)
##   the rope = the hero effect: tan hemp drawn as a real twisted line, sags when slack, straight + shimmer when taut
##   gold     = his growth only (stacks, empowered, level-up): visible, but always second
##   red      = only enemy-readable telegraph rings and cape-cloth streaks
## Played on every client; gameplay never reads any of it.
##
##   GFx.play(w, d)          one World.fx("gfx", d) event from GKit, d.k = event (payloads: the lead's
##                           CHARS/g/work/lead/FX_EVENTS.md)
##   GFx.register_looks()    the projectile look "g_axe" (E's flying axe; the layer draws it and its rope)
##
## Performance: every particle is a record in one GLayer per world, drawn by three canvas items (ground, body,
## additive glow) with a hard cap of MAX_PARTS records; no nodes are created per effect. Per-effect caps are listed
## next to each spawner (worst case "parts" = records alive at once).

# --- palette (PLAN.md art bible, reviewer R0) ---
const STEEL := Color(0.839, 0.863, 0.894)       # #D6DCE4 axe steel lit
const STEEL_SH := Color(0.49, 0.529, 0.58)      # #7D8794
const CORE := Color(1.0, 0.98, 0.94)            # white-hot smear core
const RIM := Color(1.0, 0.541, 0.227)           # #FF8A3A warm orange smear rim
const SPARK := Color(1.0, 0.416, 0.165)         # #FF6A2A sparks / molten steel
const SPARK_HOT := Color(1.0, 0.82, 0.5)
const DUST := Color(0.74, 0.64, 0.49)           # tan dust
const DUST_DK := Color(0.45, 0.38, 0.28)
const DIRT := Color(0.24, 0.19, 0.14)
const ROPE := Color(0.788, 0.635, 0.416)        # #C9A26A
const ROPE_SH := Color(0.541, 0.416, 0.243)     # #8A6A3E
const ROPE_DK := Color(0.28, 0.2, 0.11)
const HAFT := Color(0.42, 0.255, 0.149)         # #6B4126
const HAFT_SH := Color(0.243, 0.141, 0.078)
const CLOTH := Color(0.784, 0.137, 0.118)       # #C8231E (cape/axe cloth only)
const GOLD := Color(1.0, 0.827, 0.416)          # #FFD36A
const GOLD_GLOW := Color(1.0, 0.698, 0.22)      # #FFB238
const AMBER := Color(1.0, 0.71, 0.33)           # W shield
const AMBER_DK := Color(0.55, 0.33, 0.12)
const WARN := Color(1.0, 0.22, 0.18)            # enemy-readable telegraphs (engine's Fx.ENEMY_WARN)
const ALLY := Color(0.45, 0.8, 1.0)

const MAX_PARTS := 800
const GRAV := 1500.0
const CHAR := "g"
const SQ := 0.62               # ground-plane squash for the camera tilt (same as Margulon)
const AXE_Z := 62.0            # flying axe height above its ground spot
const E_SPEED := 1500.0        # character.json E projectile speed (used only when no projectile is bound)
const R_RADIUS := 400.0
const R_TURN := 0.3            # seconds per R turn = the spin clip (12 frames at 40 fps on G's main, FX_EVENTS v2)
const R_A0 := 0.0              # spin clip frame 0: axe due screen-right (anim thread, 2026-12-04)
const R_DIR := -1.0            # +30 deg per frame counter-clockwise seen from above (screen-up first)
const SHAKE := 1.0             # global multiplier for the cosmetic camera shakes below (feel thread tunes it)

static var _layers := {}
static var _tex := {}
static var _sockets = null


# =================================================================== entry ===

## The kit registers the "gfx" fx kind itself (GKit.register) and calls this for the thrown-axe look.
static func register_looks() -> void:
	Kits.add_look("g_axe", func(p: Projectile) -> void: dress_axe(p))


static func layer(w: World) -> GLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = GLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_layers[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var f := layer(w)
	if f != null:
		f.event(d)


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit and not u.dead else null


static func any_unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


## The E projectile's look: the layer draws the axe and the rope; the node only binds the projectile to its thrower.
static func dress_axe(p: Projectile) -> void:
	if p == null:
		return
	var n := AxeLook.new()
	p.add_child(n)


# ================================================================ textures ===

static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	match name:
		"glow":
			t = Vfx.glow()
		"puff":
			t = _make_puff()
		"flare":
			t = _make_flare()
	_tex[name] = t
	return t


## A soft, lumpy dust puff (64 px, white, alpha only): sum of a few offset blobs so it isn't a perfect circle.
static func _make_puff() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var blobs: Array[Vector3] = []
	for i in 7:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.32)
		blobs.append(Vector3(0.5 + cos(a) * r, 0.5 + sin(a) * r, rng.randf_range(0.16, 0.3)))
	for y in n:
		for x in n:
			var u := (x + 0.5) / n
			var v := (y + 0.5) / n
			var acc := 0.0
			for b in blobs:
				var dd := Vector2(u - b.x, v - b.y).length() / b.z
				acc += maxf(0.0, 1.0 - dd * dd)
			var edge := clampf(1.0 - Vector2(u - 0.5, v - 0.5).length() * 2.0, 0.0, 1.0)
			var a2 := clampf(acc * 0.75, 0.0, 1.0) * edge
			img.set_pixel(x, y, Color(1, 1, 1, a2 * a2 * (3.0 - 2.0 * a2)))
	return ImageTexture.create_from_image(img)


## A 4-point star flare (64 px): impact glints and gold twinkles.
static func _make_flare() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
			var r := p.length()
			var core := maxf(0.0, 1.0 - r * 2.6)
			var ax := maxf(0.0, 1.0 - absf(p.y) * 14.0) * maxf(0.0, 1.0 - absf(p.x))
			var ay := maxf(0.0, 1.0 - absf(p.x) * 14.0) * maxf(0.0, 1.0 - absf(p.y))
			var a := clampf(core * core + ax * ax + ay * ay + maxf(0.0, 1.0 - r) * 0.15, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


# ================================================================= sockets ===

## A point on G.'s sprite relative to his ground position (sockets.json from the anim thread when it exists:
## res://characters/g/fx/sockets.json, same format as Margulon's: clip -> row -> [frame -> {name: [x, y]}]).
## Fallbacks are estimates for the stand-in sprite.
static func socket(u: Unit, name: String) -> Vector2:
	if u == null:
		return Vector2.ZERO
	if _sockets == null:
		_sockets = {}
		var path := "res://characters/%s/fx/sockets.json" % CHAR
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_sockets = parsed
	var lift := Vector2(0, -GFx._lift(u))
	var spr: AnimatedSprite2D = u.sprite
	if spr != null and not _sockets.is_empty():
		var anim := str(spr.animation)
		var clip := anim.get_slice("/", 0)
		var row := anim.get_slice("/", 1) if anim.contains("/") else "0"
		if spinning(u):
			clip = "spin"   # the spin form plays its sheet under the base clip names
		var by_clip = _sockets.get(clip)
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(clip.get_slice("@", 0), _sockets.get("idle"))
		if by_clip is Dictionary and by_clip.has(row):
			var frames = by_clip[row]
			if frames is Array and frames.size() > 0:
				var fr = frames[clampi(spr.frame, 0, frames.size() - 1)]
				if fr is Dictionary and fr.get(name) is Array:
					var xy: Array = fr[name]
					return feet(u) + Vector2(float(xy[0]), float(xy[1])) * absf(spr.scale.y) + lift
	var fd := Vector2.from_angle(u.face_angle)
	var side := fd.orthogonal()
	match name:
		"chest":
			return Vector2(0, -88) + lift
		"hand_R", "hands":
			return fd * 34.0 + side * 18.0 + Vector2(0, -74) + lift
		"hand_L", "pommel", "coil":
			return fd * 26.0 - side * 22.0 + Vector2(0, -70) + lift
		"axe_head":
			return fd * 30.0 + side * 30.0 + Vector2(0, -150) + lift
		"head":
			return Vector2(0, -170) + lift
		"feet":
			return Vector2.ZERO
	return Vector2(0, -90) + lift


## Basic-attack blade trail body color (the engine draws the smear along the real axe edge, see the clips' "trail"):
## lit steel, gold while the empowered W attack-speed buff runs.
static func trail_color(u: Unit) -> Color:
	var L := layer(Game.world) if Game.world != null else null
	if L != null and u != null and L.buffs.has(u.net_id) and bool(L.buffs[u.net_id].get("emp", false)) \
			and L.t < float(L.buffs[u.net_id].get("as_end", 0.0)):
		return Color(GOLD, 0.9)
	return Color(STEEL, 0.85)


## True while the sprite shows the R spin form ("spin" / "spin_emp").
static func spinning(u: Unit) -> bool:
	return u != null and str(u.get("_sprite_form")).begins_with("spin")


## Where his feet are relative to the unit position: the sprite block's offset times his size (G's main draws the
## sprite offset [0, 50.5] x size below the unit point, like MargulonFx._feet). Sockets are feet-relative.
static func feet(u: Unit) -> Vector2:
	if u == null or u.sprite_info == null:
		return Vector2.ZERO
	return Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))


## Height of the R axe orbit above the unit point: his fists (pommel socket) when the sprite has sockets.
static func r_height(u: Unit) -> float:
	if has_sockets():
		return socket(u, "pommel").y
	return -AXE_Z * 0.7


static func has_sockets() -> bool:
	return _sockets is Dictionary and not _sockets.is_empty()


# ========================================================== shape helpers ===

## A weapon smear: a crescent band around `c` from angle a0 to a1 (signed sweep), revealed head-first over the
## first 35% of its life and eaten from the tail after. Thick at the head, thin at the tail.
static func smear(n: CanvasItem, c: Vector2, r: float, a0: float, a1: float, width: float, f: float, gold: bool,
		sq := 1.0, alpha := 1.0) -> void:
	var hf := clampf(f / 0.35, 0.0, 1.0)
	hf = 1.0 - (1.0 - hf) * (1.0 - hf)
	var tf := clampf((f - 0.2) / 0.8, 0.0, 1.0)
	var ah := lerpf(a0, a1, hf)
	var at := lerpf(a0, lerpf(a0, a1, 0.92), tf)
	if absf(ah - at) < 0.02:
		return
	var fade := 1.0 - clampf((f - 0.55) / 0.45, 0.0, 1.0)
	var steps := clampi(int(absf(ah - at) * 10.0), 6, 28)
	var layers: Array = []
	if gold:
		layers.append([1.55, Color(GOLD, 0.9 * fade * alpha), 0.0])
	layers.append([1.25, Color(RIM, 0.95 * fade * alpha), 0.0])
	layers.append([1.0, Color(STEEL, 0.9 * fade * alpha), 0.0])
	layers.append([0.42, Color(CORE, fade * alpha), 0.18])
	for L in layers:
		var wk: float = L[0]
		var col: Color = L[1]
		var push: float = L[2]
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in steps + 1:
			var s := float(i) / steps
			var a := lerpf(at, ah, s)
			var wd := width * wk * pow(s, 0.7)
			var rr := r + width * push
			var dv := Vector2(cos(a), sin(a) * sq)
			outer.append(c + dv * (rr + wd * 0.5))
			inner.append(c + dv * (rr - wd * 0.5))
		inner.reverse()
		var poly := outer + inner
		if poly.size() >= 3:
			n.draw_colored_polygon(poly, col)


## A hemp rope from a to b. `sag` (px) bends it down (slack); `shim` (0-1) is the taut tension shimmer; `phase`
## slides the twist marks (pay-out / reel-in). Draws a ground shadow when `shadow_drop` > 0.
static func rope(n: CanvasItem, a: Vector2, b: Vector2, sag: float, phase: float, shim := 0.0, alpha := 1.0,
		shadow_drop := 0.0, gold := 0.0) -> void:
	var L := a.distance_to(b)
	if L < 2.0:
		return
	var segs := clampi(int(L / 14.0), 4, 48)
	var pts := PackedVector2Array()
	var ctrl := (a + b) * 0.5 + Vector2(0, sag * 2.0)
	var tn := (b - a) / L
	var nrm := tn.orthogonal()
	var vib := shim * 3.0
	for i in segs + 1:
		var s := float(i) / segs
		var p := a.lerp(ctrl, s).lerp(ctrl.lerp(b, s), s)
		if vib > 0.0:
			p += nrm * sin(s * PI * 5.0 + phase * 40.0) * vib * sin(s * PI)
		pts.append(p)
	if shadow_drop > 0.0:
		var sh := PackedVector2Array()
		for i in pts.size():
			var s := float(i) / segs
			sh.append(Vector2(pts[i].x, lerpf(a.y, b.y, s) + shadow_drop))
		n.draw_polyline(sh, Color(0, 0, 0, 0.22 * alpha), 6.0, true)
	if gold > 0.0:
		n.draw_polyline(pts, Color(GOLD, 0.7 * gold * alpha), 11.0, true)
	n.draw_polyline(pts, Color(ROPE_DK, 0.95 * alpha), 7.5, true)
	n.draw_polyline(pts, Color(ROPE, alpha), 5.0, true)
	# twist marks: short diagonal ticks every ~9 px, sliding along with the phase
	var acc := fposmod(phase * 60.0, 9.0)
	for i in segs:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var sl := p0.distance_to(p1)
		if sl < 0.5:
			continue
		var t0 := (p1 - p0) / sl
		var nn := t0.orthogonal()
		var d := 9.0 - acc
		while d < sl:
			var m := p0 + t0 * d
			n.draw_line(m - nn * 2.2 - t0 * 1.6, m + nn * 2.2 + t0 * 1.6, Color(ROPE_SH, alpha), 1.6, true)
			d += 9.0
		acc = fposmod(acc + sl, 9.0)
	# top highlight
	for i in pts.size() - 1:
		if i % 2 == 0:
			n.draw_line(pts[i] + Vector2(0, -1.4), pts[i + 1] + Vector2(0, -1.4), Color(1.0, 0.92, 0.75, 0.45 * alpha), 1.2, true)
	if shim > 0.0:
		# a bright tension pulse running along the rope
		var k := fposmod(phase * 3.0, 1.0)
		var idx := clampi(int(k * segs), 0, segs - 1)
		var hp := pts[idx]
		n.draw_circle(hp, 5.0, Color(1.0, 0.95, 0.8, 0.6 * shim * alpha))


## The double-bladed axe, drawn flat (the flying E axe and the R axe). `a`: rotation, `s`: scale (1 = 120 px long).
static func axe(n: CanvasItem, p: Vector2, a: float, s: float, alpha := 1.0, gold := 0.0) -> void:
	var xf := Transform2D(a, Vector2(s, s), 0.0, p)
	n.draw_set_transform_matrix(xf)
	var haft_col := Color(HAFT, alpha)
	# haft along +x, head at x = 26
	n.draw_rect(Rect2(-62, -4.5, 100, 9), Color(HAFT_SH, alpha))
	n.draw_rect(Rect2(-60, -3.0, 96, 4), haft_col)
	n.draw_circle(Vector2(-64, 0), 6.0, Color(0.25, 0.25, 0.27, alpha))       # pommel ring
	n.draw_circle(Vector2(-64, 0), 3.0, Color(0, 0, 0, 0))
	n.draw_rect(Rect2(12, -6, 10, 12), Color(CLOTH, alpha))                    # red cloth under the head
	for sgn in [-1.0, 1.0]:
		var blade := PackedVector2Array([Vector2(20, 0), Vector2(18, 10 * sgn), Vector2(6, 40 * sgn), Vector2(30, 56 * sgn),
			Vector2(52, 52 * sgn), Vector2(60, 34 * sgn), Vector2(42, 12 * sgn), Vector2(40, 0)])
		if gold > 0.0:
			var g2 := PackedVector2Array()
			for v in blade:
				g2.append((v - Vector2(33, 26 * sgn)) * 1.16 + Vector2(33, 26 * sgn))
			n.draw_colored_polygon(g2, Color(GOLD, 0.6 * gold * alpha))
		n.draw_colored_polygon(blade, Color(STEEL_SH, alpha))
		var lit := PackedVector2Array([Vector2(22, 4 * sgn), Vector2(10, 40 * sgn), Vector2(30, 52 * sgn), Vector2(50, 48 * sgn),
			Vector2(56, 34 * sgn), Vector2(40, 14 * sgn)])
		n.draw_colored_polygon(lit, Color(STEEL, alpha))
		n.draw_polyline(PackedVector2Array([Vector2(6, 40 * sgn), Vector2(30, 56 * sgn), Vector2(52, 52 * sgn), Vector2(60, 34 * sgn)]),
			Color(CORE, alpha), 2.4, true)
		# tally marks on the bevel (glow gold with empowered / stacks)
		for i in 3:
			var tx := 26.0 + i * 6.0
			n.draw_line(Vector2(tx, 20 * sgn), Vector2(tx + 2, 30 * sgn), Color(GOLD, (0.35 + 0.65 * gold) * alpha), 1.6, true)
	n.draw_rect(Rect2(18, -7, 22, 14), Color(0.22, 0.22, 0.24, alpha))       # iron collar
	n.draw_circle(Vector2(24, -4), 1.6, Color(0.85, 0.65, 0.25, alpha))
	n.draw_circle(Vector2(34, 4), 1.6, Color(0.85, 0.65, 0.25, alpha))
	n.draw_set_transform_matrix(Transform2D())


static func star_pts(c: Vector2, r: float, inner := 0.42, rot := -PI * 0.5, pts := 4) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts * 2:
		var rr := r if i % 2 == 0 else r * inner
		var a := rot + i * PI / pts
		out.append(c + Vector2(cos(a), sin(a)) * rr)
	return out


# ================================================================== layer ===

class GLayer extends Node2D:
	var world: World
	var ground: GCanvas
	var body: GCanvas
	var glow: GCanvas
	var parts: Array = []
	var t := 0.0
	var axes := {}        # caster id -> E axe state
	var shields := {}     # caster id -> W shield state
	var dashes := {}      # caster id -> W dash state
	var buffs := {}       # caster id -> W buff state (move speed streaks, attack speed pips)
	var spins := {}       # caster id -> R state (channel / spin / reel)
	var drags := {}       # unit id -> time left of E pull dust
	var swing := {}       # caster id -> alternating AA side
	var _e_cuts := {}     # champion id -> E hits taken (alternates the cut direction)
	var _glint_t := 0.0

	func _ready() -> void:
		z_index = 2
		ground = GCanvas.new()
		ground.lay = self
		ground.which = 0
		ground.z_index = -1
		(world.under_layer if world.under_layer != null else world.fx_layer).add_child(ground)
		body = GCanvas.new()
		body.lay = self
		body.which = 1
		body.z_index = 3
		add_child(body)
		glow = GCanvas.new()
		glow.lay = self
		glow.which = 2
		glow.z_index = 4
		glow.material = Vfx.add_material()
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()

	# ----------------------------------------------------------- particles --
	## Record keys: p, v, acc, drag, z/vz/g (height), bounce, life, t, kind, layer 0 ground / 1 body / 2 glow,
	## tex, s0/s1 size, c0/c1 (cm = middle colour), rot/av, stretch, squash, fu (follow unit id) + off, delay.
	func spawn(d: Dictionary) -> void:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		d["t"] = -float(d.get("delay", 0.0))
		if not d.has("z"):
			d["z"] = 0.0
		parts.append(d)

	func _process(delta: float) -> void:
		if not is_instance_valid(world):
			return
		t += delta
		var i := 0
		while i < parts.size():
			var q: Dictionary = parts[i]
			q.t += delta
			if q.t >= q.life:
				if q.has("on_end"):
					(q.on_end as Callable).call(q)
				parts.remove_at(i)
				continue
			if q.t < 0.0:
				i += 1
				continue
			if q.has("fu"):
				var fu := GFx.any_unit(q.fu)
				if fu != null:
					q.p = fu.global_position + (q.get("off", Vector2.ZERO) as Vector2)
			var v: Vector2 = q.get("v", Vector2.ZERO)
			var dr: float = q.get("drag", 0.0)
			if dr > 0.0:
				v *= maxf(0.0, 1.0 - dr * delta)
			v += (q.get("acc", Vector2.ZERO) as Vector2) * delta
			q.v = v
			q.p += v * delta
			if q.has("vz"):
				q.vz -= float(q.get("g", GRAV)) * delta
				q.z += q.vz * delta
				if q.z < 0.0:
					var b: float = q.get("bounce", 0.0)
					if b > 0.0 and q.vz < -120.0:
						q.z = 0.0
						q.vz = -q.vz * b
						q.v = v * 0.5
						q.av = float(q.get("av", 0.0)) * 0.5
					else:
						q.z = 0.0
						q.vz = 0.0
						q.v = v * 0.7
						q.av = 0.0
			q.rot = float(q.get("rot", 0.0)) + float(q.get("av", 0.0)) * delta
			i += 1
		_update_states(delta)
		ground.queue_redraw()
		body.queue_redraw()
		glow.queue_redraw()

	# ------------------------------------------------------------ spawners --
	## Orange impact sparks, velocity-stretched, falling. Cap: n records (<= 18).
	func sparks(p: Vector2, dir: Vector2, n: int, speed := 520.0, spread := 1.3, z := 50.0) -> void:
		for k in mini(n, 18):
			var a := dir.angle() + randf_range(-spread, spread)
			var sp := speed * randf_range(0.45, 1.15)
			spawn({"p": p, "z": z + randf_range(-10, 10), "v": Vector2.from_angle(a) * sp, "vz": randf_range(80.0, 420.0), "g": 1700.0,
				"drag": 2.2, "life": randf_range(0.22, 0.42), "kind": "spark", "s0": randf_range(2.2, 3.6), "s1": 1.0,
				"c0": SPARK_HOT, "cm": SPARK, "c1": Color(0.6, 0.15, 0.05, 0.0), "layer": 2})

	## Tan dust puffs on the ground pushed along `dir` (or a ring when dir is zero). Cap: n (<= 12).
	func dust(p: Vector2, dir: Vector2, n: int, size := 60.0, speed := 160.0, life := 0.7, dark := false) -> void:
		for k in mini(n, 12):
			var a := dir.angle() + randf_range(-0.9, 0.9) if dir != Vector2.ZERO else randf() * TAU
			var v := Vector2.from_angle(a) * speed * randf_range(0.4, 1.0)
			v.y *= SQ
			var col := DUST_DK if dark else DUST
			spawn({"p": p + Vector2(randf_range(-10, 10), randf_range(-6, 6)), "v": v, "drag": 3.2, "acc": Vector2(0, -22),
				"life": life * randf_range(0.75, 1.2), "tex": GFx.tex("puff"), "s0": size * randf_range(0.4, 0.6), "s1": size * randf_range(1.1, 1.5),
				"c0": Color(col, 0.0), "cm": Color(col, 0.55), "c1": Color(col, 0.0), "rot": randf() * TAU, "av": randf_range(-1.0, 1.0),
				"squash": 0.8, "layer": 1})

	## Chunky debris (soil/stone chips) thrown up, bouncing once. Cap: n (<= 14).
	func chips(p: Vector2, n: int, up := 420.0, out := 220.0) -> void:
		for k in mini(n, 14):
			var a := randf() * TAU
			var v := Vector2.from_angle(a) * out * randf_range(0.3, 1.0)
			v.y *= SQ
			spawn({"p": p + Vector2(randf_range(-12, 12), randf_range(-6, 6)), "v": v, "vz": up * randf_range(0.5, 1.15), "g": GRAV,
				"bounce": 0.3, "life": randf_range(0.7, 1.1), "kind": "chip", "s0": randf_range(4.0, 8.5), "rot": randf() * TAU,
				"av": randf_range(-14.0, 14.0), "c0": Color(DUST_DK.lightened(randf_range(0.0, 0.3)), 1.0), "fade": 0.75, "layer": 1,
				"shadow": true})

	func flare(p: Vector2, size: float, col: Color, life := 0.16, rot := 0.0) -> void:
		spawn({"p": p, "life": life, "tex": GFx.tex("flare"), "s0": size, "s1": size * 0.35, "rot": rot, "c0": col,
			"c1": Color(col, 0.0), "layer": 2})
		spawn({"p": p, "life": life * 1.3, "tex": GFx.tex("glow"), "s0": size * 1.3, "s1": size * 0.6,
			"c0": Color(col, 0.5), "c1": Color(col, 0.0), "layer": 2})

	## Ground ring (squashed): r0 -> r1 over life. Cap: 1.
	func ring(p: Vector2, r0: float, r1: float, life: float, col: Color, width := 6.0, lay := 0, fu = null) -> void:
		var d := {"p": p, "life": life, "kind": "ring", "r0": r0, "r1": r1, "w": width, "c0": col, "c1": Color(col, 0.0), "layer": lay}
		if fu != null:
			d["fu"] = fu
		spawn(d)

	func crack(p: Vector2, size: float, life := 1.6) -> void:
		var br: Array = []
		var nb := randi_range(5, 7)
		for i in nb:
			var a := i * TAU / nb + randf_range(-0.35, 0.35)
			var pts := PackedVector2Array([Vector2.ZERO])
			var cur := Vector2.ZERO
			var L := size * randf_range(0.55, 1.0)
			var steps := 4
			for s in steps:
				a += randf_range(-0.45, 0.45)
				cur += Vector2(cos(a), sin(a)) * L / steps
				pts.append(Vector2(cur.x, cur.y * SQ))
			br.append(pts)
		spawn({"p": p, "life": life, "kind": "crack", "br": br, "s0": size, "c0": Color(1, 1, 1, 1), "fade": 0.55, "layer": 0})

	# --------------------------------------------------------------- events --
	func _uid(d: Dictionary) -> int:
		return int(d.get("c", -1))

	func _tid(d: Dictionary) -> int:
		return int(d.get("t", -1))

	## Events: CHARS/g/work/lead/FX_EVENTS.md (c = G.'s id, t = target, u = victim of a "hit", p = position).
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var u := GFx.unit(_uid(d))
		if u != null and not u.is_visible_in_tree() and k != "hit":
			return   # G. is hidden from this client (fog, stealth): don't give him away
		match k:
			"hit": _hit(u, d)
			"knockup": _knockup(GFx.unit(d.get("u", d.get("t", -1))))
			"q_cast": _q_cast(u, d)
			"q_dash":
				if u != null:
					_q_dash(u, {"from": u.global_position, "to": d.get("p", u.global_position), "emp": bool(d.get("emp", false))})
			"w_cast": _w_on(u, d)
			"w_end": _w_off(u, d)
			"e_wind": _e_wind(u, d)
			"e_throw": _e_throw(u, d)
			"e_yank": _e_hit_champ(u, d)
			"e_refund": _e_refund(u)
			"e_turn": _e_turn(u, d)
			"e_miss": _e_miss(u, d)
			"r_channel": _r_channel(u, d)
			"r_pull": _r_pull(u, d)
			"r_spin": _r_spin(u, d)
			"r_tick": _r_tick(u, d)
			"r_end": _r_end(_uid(d))
			"reset": _r_reset(u)
			"stack": _stack(u, {"from": d.get("p", u.global_position if u != null else Vector2.ZERO), "amount": d.get("n", 1)})
			"levelup": _levelup(u, d)

	## Every hit G. lands (s = "aa", "q", "w", "e", "r").
	func _hit(u: Unit, d: Dictionary) -> void:
		var v := GFx.unit(d.get("u", -1))
		var crit := bool(d.get("crit", false))
		match str(d.get("s", "")):
			"aa": _aa_hit(u, v, crit)
			"q": _q_hit(u, v, bool(d.get("emp", false)), crit)
			"w": _w_hit(u, v)
			"e":
				if v != null and not bool(d.get("champ", false)):
					_e_hit_minion(u, {"t": v.net_id})
				elif v != null:
					# each of the two champion hits gets its own cut (the second arrives ~70 ms later)
					var ea := float(d.get("a", 0.0))
					var n := int(_e_cuts.get(v.net_id, 0))
					_e_cuts[v.net_id] = n + 1
					var hp := _hitpos(v)
					var sd := 1.0 if n % 2 == 0 else -1.0
					spawn({"fu": v.net_id, "off": hp - v.global_position, "p": hp, "life": 0.2, "kind": "smear", "r": 70.0,
						"a0": ea - 2.2 * sd, "a1": ea - 0.2 * sd, "w": 30.0, "sq": 1.0, "layer": 2, "gold": bool(d.get("emp", false))})
					flare(hp, 110.0 if n % 2 == 1 else 80.0, SPARK_HOT, 0.14, 0.7 * sd)
					sparks(v.global_position, Vector2.from_angle(ea), 7, 420.0, 0.9, 60.0)
			"r": _r_hit(u, v)

	func _shake(p: Vector2, amt: float) -> void:
		if world != null and world.camera != null:
			world.shake_at(p, amt * SHAKE)

	func _hitpos(t: Unit) -> Vector2:
		return t.global_position + Vector2(0, -minf(t.radius * 0.9 + 20.0, 80.0) - GFx._lift(t))

	# --- AA: smear around him toward the target + sparks/dust at the target. Parts: ~1 + 10 (crit 16) + 4.
	func _aa_hit(u: Unit, t: Unit, crit: bool) -> void:
		if u == null:
			return
		var tp: Vector2 = t.global_position if t != null else u.global_position + Vector2.from_angle(u.face_angle) * 120.0
		var dir := (tp - u.global_position).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.from_angle(u.face_angle)
		var am := dir.angle()
		# The swing smear itself is the engine blade trail along the real axe edge (sprite sockets, clip "trail");
		# only sprites without sockets fall back to the drawn crescent around him.
		if u.sprite_info == null or not (u.sprite_info.get("socket_index", {}) as Dictionary).has("sword_tip"):
			var side: float = -1.0 if int(swing.get(u.net_id, 0)) % 2 == 0 else 1.0
			swing[u.net_id] = int(swing.get(u.net_id, 0)) + 1
			var sweep := deg_to_rad(190.0 if crit else 150.0)
			spawn({"fu": u.net_id, "off": Vector2(0, -62), "p": u.global_position, "life": 0.2 if crit else 0.17, "kind": "smear",
				"r": 118.0 if crit else 104.0, "a0": am - sweep * 0.5 * side, "a1": am + sweep * 0.5 * side, "w": 38.0 if crit else 28.0,
				"sq": 0.78, "layer": 2, "gold": bool(buffs.has(u.net_id) and buffs[u.net_id].get("emp", false))})
		if t == null:
			return
		# the flash sits where the axe edge meets the target (hit-frame tip), not at the target's middle
		var hp := _hitpos(t)
		var tip := u.weapon_tip()
		if tip != Vector2.INF:
			hp = hp.lerp(tip, 0.6)
		flare(hp, 120.0 if crit else 78.0, CORE, 0.14, randf() * 0.6)
		sparks(t.global_position, dir, 16 if crit else 10, 560.0 if crit else 460.0, 1.1, hp.y * -1.0 + t.global_position.y)
		dust(t.global_position, dir, 3 if crit else 2, 52.0, 140.0, 0.55)
		if crit:
			spawn({"p": hp, "life": 0.16, "kind": "smear", "r": 70.0, "a0": am + 1.9, "a1": am + 1.9 - 2.4, "w": 22.0, "sq": 1.0,
				"layer": 2, "gold": false})
		if buffs.has(u.net_id):
			var b: Dictionary = buffs[u.net_id]
			if int(b.get("pips", 0)) > 0:
				b.pips = int(b.pips) - 1
				flare(u.global_position + GFx.socket(u, "axe_head"), 40.0, SPARK, 0.2)
				if int(b.pips) == 0:
					b.as_end = t_now()

	func t_now() -> float:
		return t

	# --- Q: overhead chop crescent on the target, ground crack, spark burst, gold blueprint lines.
	# Parts: 1 smear + 1 crack + 2 flare + 14 sparks + 6 dust + 6 chips + 1 blueprint (+ emp: 2 rings + 12 chips + 8 dust).
	func _q_hit(u: Unit, t: Unit, emp: bool, crit: bool) -> void:
		if t == null:
			return
		var tp := t.global_position
		var dir := Vector2.RIGHT
		if u != null:
			dir = (tp - u.global_position).normalized()
			if dir == Vector2.ZERO:
				dir = Vector2.from_angle(u.face_angle)
		var sx := 1.0 if dir.x >= 0.0 else -1.0
		var top := -PI * 0.5 - 1.0 * sx
		spawn({"p": tp + Vector2(-sx * 18.0, -78.0 - GFx._lift(t)), "life": 0.24, "kind": "smear", "r": 92.0, "a0": top,
			"a1": top + sx * 2.55, "w": 46.0 if (emp or crit) else 38.0, "sq": 1.0, "layer": 2, "gold": emp})
		crack(tp, 120.0 if emp else 88.0, 1.8)
		flare(tp + Vector2(0, -18), 150.0 if emp else 110.0, GOLD if emp else CORE, 0.18)
		sparks(tp, Vector2(0, -1), 14, 520.0, PI, 20.0)
		dust(tp, Vector2.ZERO, 6, 70.0, 200.0, 0.8)
		chips(tp, 6, 380.0, 200.0)
		spawn({"p": tp, "life": 0.34, "kind": "blueprint", "s0": 52.0, "rot": randf() * TAU, "layer": 2, "gold": emp})
		if emp:
			ring(tp, 30.0, 190.0, 0.38, Color(DUST, 0.9), 14.0)
			ring(tp, 20.0, 170.0, 0.3, Color(GOLD, 0.95), 4.0, 2)
			chips(tp, 12, 820.0, 120.0)
			for k in 8:   # a rising dust column with the knock-up
				spawn({"p": tp + Vector2(randf_range(-30, 30), randf_range(-8, 8)), "z": randf_range(0, 60), "vz": randf_range(140, 320),
					"g": 260.0, "v": Vector2(randf_range(-30, 30), 0), "life": randf_range(0.6, 0.9), "tex": GFx.tex("puff"),
					"s0": 40.0, "s1": 110.0, "c0": Color(DUST, 0.0), "cm": Color(DUST, 0.6), "c1": Color(DUST, 0.0),
					"rot": randf() * TAU, "av": randf_range(-1, 1), "layer": 1})

	## A knock-up landing on a unit (replaces the "Airborne!" text): upward whoosh lines + dust ring. Parts: 6 + 4.
	func _knockup(t: Unit) -> void:
		if t == null:
			return
		for k in 6:
			var x := randf_range(-40, 40)
			spawn({"fu": t.net_id, "off": Vector2(x, randf_range(-30, 10)), "p": t.global_position, "life": 0.35, "delay": k * 0.03,
				"kind": "whoosh", "s0": randf_range(40, 80), "c0": Color(CORE, 0.85), "c1": Color(STEEL, 0.0), "layer": 2})
		dust(t.global_position, Vector2.ZERO, 4, 60.0, 180.0, 0.6)

	# --- empowered Q dash: 3 ghost frames + a gold-rimmed leap arc + kick-off dust. Parts: 3 + 1 + 4.
	func _q_dash(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var from: Vector2 = d.get("from", u.global_position)
		var to: Vector2 = d.get("to", from)
		var emp := bool(d.get("emp", false)) or (u is Champion and (u as Champion).slot_marks.has("q"))
		var L := from.distance_to(to)
		if L > 120.0:   # every Q dashes now (min 45): ghosts only when it's a real leap
			for k in (3 if emp else 2):
				var g := _ghost(u, from.lerp(to, k / 3.0), 0.28, k * 0.045)
				if not g.is_empty():
					spawn(g)
		spawn({"p": from, "to": to, "life": 0.34, "kind": "leap", "s0": clampf(L * 0.3, 20.0, 110.0), "gold": emp, "layer": 2})
		dust(from, from - to, 3 if L > 120.0 else 2, 60.0, 200.0, 0.6)

	## Q wind-up (0.2 s): a glint runs up the raised axe so the chop has a readable tell. Parts: 2.
	func _q_cast(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var emp := bool(d.get("emp", false))
		spawn({"fu": u.net_id, "off": GFx.socket(u, "axe_head"), "p": u.global_position, "life": maxf(float(d.get("dur", 0.2)), 0.12),
			"tex": GFx.tex("flare"), "s0": 20.0, "s1": 70.0, "rot": 0.4, "c0": Color(CORE, 0.3), "c1": Color(GOLD if emp else CORE, 0.95), "layer": 2})
		dust(u.global_position, Vector2.ZERO, 2, 44.0, 70.0, 0.45)

	func _ghost(u: Unit, at: Vector2, life: float, delay := 0.0) -> Dictionary:
		var spr: AnimatedSprite2D = u.sprite
		if spr == null or spr.sprite_frames == null or not spr.sprite_frames.has_animation(spr.animation):
			return {}
		var tx := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
		if tx == null:
			return {}
		return {"p": at, "life": life, "delay": delay, "kind": "ghost", "tex": tx, "sp": spr.position, "so": spr.offset,
			"ss": spr.scale, "fh": spr.flip_h, "c0": Color(1.0, 0.72, 0.45, 0.55), "c1": Color(1.0, 0.55, 0.25, 0.0), "layer": 2}

	# --- W -----------------------------------------------------------------
	func _w_on(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var id := u.net_id
		# shield lasts 4-6 s by rank (clients can't read the status): the bubble lives until the shield is gone
		shields[id] = {"t0": t, "end": t + 6.5, "max": maxf(u.shield, 1.0), "emp": bool(d.get("emp", false)), "seed": randi()}
		dashes[id] = {"t0": t, "end": t + 1.6, "last": u.global_position, "acc": 0.0}
		var dir: Vector2 = d.get("dir", Vector2.from_angle(u.face_angle))
		dust(u.global_position, -dir, 5, 70.0, 220.0, 0.7)
		flare(u.global_position + GFx.socket(u, "chest"), 90.0, AMBER, 0.2)
		ring(u.global_position, 40.0, 120.0, 0.25, Color(AMBER, 0.8), 5.0, 2, id)

	## A W dash hit: the first one per dash draws the axe whirl at 200 around him; every target gets sparks.
	## Parts: 1 smear per dash + 2 flares + 6 sparks per target.
	func _w_hit(u: Unit, v: Unit) -> void:
		if u == null:
			return
		var ds: Dictionary = dashes.get(u.net_id, {})
		if not bool(ds.get("whirled", false)):
			ds["whirled"] = true
			var a0 := u.face_angle + PI
			spawn({"fu": u.net_id, "off": Vector2(0, -40), "p": u.global_position, "life": 0.26, "kind": "smear", "r": 170.0,
				"a0": a0, "a1": a0 + TAU * 0.92, "w": 40.0, "sq": SQ, "layer": 2, "gold": bool(shields.get(u.net_id, {}).get("emp", false))})
		if v != null:
			var hp := _hitpos(v)
			flare(hp, 70.0, SPARK_HOT, 0.12)
			sparks(v.global_position, (v.global_position - u.global_position).normalized(), 6, 420.0, 1.0, 50.0)

	## Dash over: the buff starts. d: ms (s), as (s), pips (5; 0 = no attack limit, empowered).
	func _w_off(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		dashes.erase(u.net_id)
		var emp := bool(d.get("emp", false))
		var rank := 3
		if u is Champion:
			rank = clampi(int((u as Champion).ranks.get("w", 3)), 1, 5)
		buffs[u.net_id] = {"ms_end": t + float(d.get("ms", 3.5 + 0.5 * rank)), "as_end": t + float(d.get("as", 10.0)),
			"pips": int(d.get("pips", 0 if emp else 5)), "emp": emp, "last": u.global_position, "acc": 0.0}
		dust(u.global_position, Vector2.ZERO, 4, 60.0, 160.0, 0.6)

	## Shield broken: amber shards fly off, crack flash. Parts: 12 + 2 + 6.
	func _shield_break(u: Unit) -> void:
		if u == null or not shields.has(u.net_id):
			return
		shields.erase(u.net_id)
		var c := u.global_position + GFx.socket(u, "chest")
		for k in 12:
			var a := randf() * TAU
			spawn({"p": u.global_position, "z": -GFx.socket(u, "chest").y + sin(a) * 40.0, "v": Vector2(cos(a), sin(a) * 0.5) * randf_range(180, 360),
				"vz": randf_range(60, 260), "g": 1100.0, "drag": 1.0, "life": randf_range(0.4, 0.65), "kind": "shard", "s0": randf_range(8, 15),
				"rot": randf() * TAU, "av": randf_range(-12, 12), "c0": Color(AMBER, 0.9), "c1": Color(AMBER_DK, 0.0), "layer": 2})
		flare(c, 140.0, AMBER, 0.2)
		sparks(u.global_position, Vector2.UP, 6, 300.0, PI, 80.0)

	# --- E -----------------------------------------------------------------
	## Optional: the 0.6 s throw tell (enemy-readable): a faint 180-wide lane that fills toward the range.
	func _e_wind(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var dir: Vector2 = d.get("dir", Vector2.from_angle(u.face_angle))
		spawn({"fu": u.net_id, "p": u.global_position, "life": float(d.get("dur", 0.6)), "kind": "lane", "dir": dir,
			"len": float(d.get("range", 1250.0 if bool(d.get("emp", false)) else 750.0)), "w": float(d.get("width", 120.0)), "team": u.team, "layer": 0})

	func _e_throw(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var id := u.net_id
		var dir: Vector2 = d.get("dir", Vector2.from_angle(u.face_angle))
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var st: Dictionary = axes.get(id, {})
		var from: Vector2 = d.get("p", u.global_position)
		if st.has("proj") and not is_instance_valid(st.proj):
			st.erase("proj")
		st.merge({"u": id, "phase": "out", "t0": t, "from": from, "dir": dir.normalized(), "range": float(d.get("range", 750.0)),
			"emp": bool(d.get("emp", false)), "pos": st.get("pos", from), "spin": 0.0, "pay": 0.0, "taut": 0.0, "trail": 0.0,
			"ret": false}, true)
		axes[id] = st
		dust(u.global_position, dir, 3, 50.0, 200.0, 0.5)

	func _e_hit_minion(u: Unit, d: Dictionary) -> void:
		var tu := GFx.unit(_tid(d))
		var p: Vector2 = tu.global_position if tu != null else d.get("p", Vector2.ZERO)
		var dir := Vector2.RIGHT
		if u != null and axes.has(u.net_id):
			dir = axes[u.net_id].dir
		flare(p + Vector2(0, -50), 60.0, SPARK_HOT, 0.12)
		sparks(p, dir, 5, 380.0, 0.9, 50.0)

	## Champion hit (the yank; the two damage hits draw their own crossed cuts): big spark burst, rope snaps taut
	## with a shimmer, target drags in dust. Parts: 2 flares + 14 sparks + 4 dust (+ drag dust ~10/0.3 s, + emp 6 gold motes + ring).
	func _e_hit_champ(u: Unit, d: Dictionary) -> void:
		var tu := GFx.unit(_tid(d))
		if tu == null:
			return
		var hp := _hitpos(tu)
		var dir := Vector2.RIGHT
		if u != null:
			dir = (tu.global_position - u.global_position).normalized()
		flare(hp, 150.0, SPARK_HOT, 0.16)
		sparks(tu.global_position, -dir, 14, 560.0, 1.2, 60.0)
		dust(tu.global_position, -dir, 4, 60.0, 180.0, 0.6)
		drags[tu.net_id] = float(d.get("dur", 0.25)) + 0.07
		if u != null and axes.has(u.net_id):
			var st: Dictionary = axes[u.net_id]
			st.phase = "hit"
			st.hit_t = t
			st.target = tu.net_id
			st.pos = tu.global_position
			st.taut = 1.0

	## Empowered E hit refunds half the cooldown: gold motes run back along the rope into his hand.
	## Parts: 6 motes + 1 ring.
	func _e_refund(u: Unit) -> void:
		if u == null:
			return
		var from := u.global_position + GFx.socket(u, "chest")
		var st: Dictionary = axes.get(u.net_id, {})
		if st.has("pos"):
			from = (st.pos as Vector2) + Vector2(0, -AXE_Z)
		for k in 6:
			spawn({"p": from, "life": 0.42, "delay": k * 0.04, "kind": "mote", "fu2": u.net_id, "from": from, "lift": 30.0,
				"s0": 7.0, "c0": GOLD, "layer": 2})
		ring(u.global_position, 30.0, 110.0, 0.35, Color(GOLD, 0.9), 4.0, 2, u.net_id)

	## The axe turns back at the end of its range or at the champion: from here the layer flies it home itself in
	## <= 0.3 s (the projectile is slower; it is no longer drawn), so he never has two axes.
	func _e_turn(u: Unit, d: Dictionary) -> void:
		if u == null or not axes.has(u.net_id):
			return
		var st: Dictionary = axes[u.net_id]
		if d.get("p") is Vector2 and str(st.phase) == "out":
			st.pos = d.p
		if float(d.get("hit", 0.0)) > 0.5:
			if str(st.phase) != "hit":
				st.phase = "hit"
				st.hit_t = t
		elif str(st.phase) == "out":
			st.phase = "turn"
			st.hit_t = t

	## Miss: the axe clunks into the ground at the end of its flight; rope goes slack. Parts: 5 dust + 4 chips + 1 crack.
	func _e_miss(u: Unit, d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		if u != null and axes.has(u.net_id):
			var st: Dictionary = axes[u.net_id]
			st.phase = "miss"
			st.hit_t = t
			if not d.has("p"):
				p = st.pos
			st.pos = p
		dust(p, Vector2.ZERO, 5, 70.0, 150.0, 0.8, true)
		chips(p, 4, 300.0, 120.0)
		crack(p, 46.0, 1.2)
		flare(p + Vector2(0, -12), 50.0, STEEL, 0.12)

	func _e_return(id: int) -> void:
		var st: Dictionary = axes.get(id, {})
		axes.erase(id)
		var u := GFx.unit(id)
		if u == null or st.is_empty():
			return
		var hand := u.global_position + GFx.socket(u, "hand_L")
		flare(hand, 70.0, STEEL, 0.14)
		sparks(u.global_position, Vector2.UP, 4, 240.0, PI, -GFx.socket(u, "hand_L").y)

	## The look node bound a projectile to a thrower (or the projectile is gone).
	func bind_axe(id: int, p: Projectile) -> void:
		var st: Dictionary = axes.get(id, {})
		if st.is_empty():
			var u := GFx.unit(id)
			st = {"u": id, "phase": "out", "t0": t, "from": p.global_position, "dir": p.dir, "range": p.max_dist, "emp": false,
				"spin": 0.0, "pay": 0.0, "taut": 0.0, "trail": 0.0}
			if u != null and u is Champion and (u as Champion).slot_marks.has("e"):
				st.emp = true
		st.proj = p
		st.pos = p.global_position
		axes[id] = st

	func unbind_axe(id: int, p: Projectile) -> void:
		var st: Dictionary = axes.get(id, {})
		if not st.is_empty() and st.get("proj") == p:
			_e_return(id)

	# --- R -----------------------------------------------------------------
	func _r_channel(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		spins[u.net_id] = {"phase": "channel", "t0": t, "dur": float(d.get("dur", 0.8)), "r": float(d.get("r", R_RADIUS)),
			"emp": bool(d.get("emp", false)), "a": u.face_angle, "dust": 0.0, "wind": 0.0, "rad": 60.0}

	func _r_spin(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var st: Dictionary = spins.get(u.net_id, {"a": u.face_angle, "dust": 0.0, "wind": 0.0, "rad": R_RADIUS})
		var state := str(d.get("state", "start"))
		if state == "stop":
			_r_end(u.net_id)
			return
		st.merge({"phase": "spin", "t0": t, "dur": float(d.get("dur", 4.0)), "r": float(d.get("r", R_RADIUS)),
			"emp": bool(d.get("emp", st.get("emp", false)))}, true)
		spins[u.net_id] = st
		# the first full-length swing: dust burst under the ring, debris
		var c := u.global_position
		for k in 10:
			var a := randf() * TAU
			dust(c + Vector2(cos(a), sin(a) * SQ) * st.r, Vector2(cos(a), sin(a)), 1, 70.0, 120.0, 0.8)
		var a0 := _r_angle(u, st)
		chips(c + Vector2(cos(a0), sin(a0) * SQ) * float(st.r), 6, 360.0, 160.0)   # at the axe, never on him

	## A damage tick (2/s): debris kicked along the ring at the axe. Parts: 3 dust + 3 chips.
	func _r_tick(u: Unit, _d: Dictionary) -> void:
		if u == null:
			return
		var st: Dictionary = spins.get(u.net_id, {})
		var r: float = st.get("r", R_RADIUS)
		var a := _r_angle(u, st)
		if not st.is_empty():
			st["tick_t"] = t
		var ap := u.global_position + Vector2(cos(a), sin(a) * SQ) * r
		dust(ap, Vector2(cos(a + PI * 0.5), sin(a + PI * 0.5)) * R_DIR, 3, 60.0, 220.0, 0.6)
		chips(ap, 3, 300.0, 200.0)

	## An R hit: a short cut along the spin direction + sparks. Parts: 1 smear + 2 flare + 6 sparks per target.
	func _r_hit(u: Unit, tu: Unit) -> void:
		if u == null or tu == null:
			return
		var st: Dictionary = spins.get(u.net_id, {})
		var hp := _hitpos(tu)
		var tan := (tu.global_position - u.global_position).normalized().orthogonal()
		spawn({"fu": tu.net_id, "off": hp - tu.global_position, "p": hp, "life": 0.16, "kind": "smear", "r": 60.0,
			"a0": tan.angle() + 2.6, "a1": tan.angle() + 0.6, "w": 22.0, "sq": 1.0, "layer": 2, "gold": bool(st.get("emp", false))})
		flare(hp, 64.0, SPARK_HOT, 0.12)
		sparks(tu.global_position, tan, 6, 420.0, 0.8, 50.0)

	## Empowered R: the rope lassos everyone in 400 and snaps inward (the 200 pull). Parts: 1 lasso + 12 dust + 1 ring.
	func _r_pull(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var r: float = float(d.get("r", R_RADIUS))
		if spins.has(u.net_id):
			spins[u.net_id]["emp"] = true
		spawn({"fu": u.net_id, "p": u.global_position, "life": 0.5, "kind": "lasso", "r": r, "pull": float(d.get("dist", 200.0)),
			"layer": 1})
		for k in 12:
			var a := k * TAU / 12.0
			var at := u.global_position + Vector2(cos(a), sin(a) * SQ) * r
			spawn({"p": at, "v": -Vector2(cos(a), sin(a) * SQ) * 420.0, "drag": 2.5, "life": 0.5, "delay": 0.14, "tex": GFx.tex("puff"),
				"s0": 40.0, "s1": 90.0, "c0": Color(DUST, 0.0), "cm": Color(DUST, 0.55), "c1": Color(DUST, 0.0), "rot": randf() * TAU, "layer": 1})
		ring(u.global_position, r, r * 0.5, 0.36, Color(GOLD, 0.9), 5.0, 2, u.net_id)
		_shake(u.global_position, 3.0)

	func _r_end(id: int) -> void:
		var st: Dictionary = spins.get(id, {})
		if st.is_empty() or st.get("phase") == "reel":
			return
		var u := GFx.unit(id)
		st.phase = "reel"
		st.t0 = t
		st.rad = float(st.get("rad", st.get("r", R_RADIUS)))
		if u != null:
			dust(u.global_position, Vector2.ZERO, 4, 60.0, 120.0, 0.6)

	## A takedown during empowered R: gold burst (the "RESET" text is gone). Parts: 2 rings + 2 flares + 16 motes.
	func _r_reset(u: Unit) -> void:
		if u == null:
			return
		var c := u.global_position + GFx.socket(u, "chest")
		flare(c, 200.0, GOLD, 0.3)
		ring(u.global_position, 40.0, 220.0, 0.45, Color(GOLD, 1.0), 6.0, 2, u.net_id)
		ring(u.global_position, 20.0, 150.0, 0.35, Color(GOLD_GLOW, 0.8), 3.0, 2, u.net_id)
		for k in 16:
			var a := randf() * TAU
			spawn({"p": c, "v": Vector2(cos(a), sin(a)) * randf_range(120, 300), "drag": 2.0, "acc": Vector2(0, -60), "life": 0.7,
				"tex": GFx.tex("flare"), "s0": 18.0, "s1": 4.0, "rot": randf() * TAU, "av": 6.0, "c0": GOLD, "c1": Color(GOLD_GLOW, 0.0), "layer": 2})

	## The R axe angle, locked to the spin clip's clock: frame 0 of the one-row `spin` clip starts at r_spin and one
	## turn takes R_TURN (0.5 s = one damage tick). The channel runs the same clock backwards, so there is no jump.
	func _r_angle(u: Unit, st: Dictionary) -> float:
		# On the spin sprite: its own frame clock (frame 0 = screen-right, 30 deg per frame), so the orbiting axe and
		# his fists can never drift apart. Otherwise the same clock from the event time.
		if str(st.get("phase", "")) == "spin" and GFx.spinning(u):
			var spr: AnimatedSprite2D = u.sprite
			if spr != null and spr.sprite_frames != null and spr.sprite_frames.has_animation(spr.animation):
				var n := spr.sprite_frames.get_frame_count(spr.animation)
				if n > 0:
					return R_A0 + R_DIR * (float(spr.frame) + spr.frame_progress) / n * TAU
		var el := t - float(st.get("t0", t))
		if str(st.get("phase", "")) == "channel":
			el -= float(st.get("dur", 0.8))
		return R_A0 + R_DIR * el / R_TURN * TAU

	# --- passive -----------------------------------------------------------
	## Gold tally sparks from a kill into his chest (+1 / +3). Parts: amount (<= 5) motes + 2 per arrival.
	func _stack(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var from: Vector2 = d.get("from", u.global_position)
		var n := clampi(int(d.get("amount", 1)), 1, 5)
		for k in n:
			spawn({"p": from, "life": 0.55, "delay": k * 0.09, "kind": "mote", "fu2": u.net_id, "from": from + Vector2(randf_range(-10, 10), -40),
				"lift": randf_range(120.0, 180.0), "side": randf_range(-80.0, 80.0), "s0": 18.0 if n < 3 else 21.0, "c0": GOLD, "layer": 2,
				"on_end": func(q: Dictionary) -> void: _mote_arrive(q)})

	func _mote_arrive(q: Dictionary) -> void:
		var u := GFx.unit(q.get("fu2"))
		if u == null:
			return
		var c := u.global_position + GFx.socket(u, "chest")
		spawn({"p": c, "life": 0.26, "tex": GFx.tex("flare"), "s0": 80.0, "s1": 14.0, "rot": randf() * 0.5, "c0": GOLD, "c1": Color(GOLD_GLOW, 0.0), "layer": 2})
		spawn({"p": c, "life": 0.3, "tex": GFx.tex("glow"), "s0": 90.0, "s1": 30.0, "c0": Color(GOLD_GLOW, 0.7), "c1": Color(GOLD_GLOW, 0.0), "layer": 2})
		spawn({"fu": u.net_id, "p": u.global_position, "life": 0.3, "kind": "ring", "r0": 20.0, "r1": 70.0, "w": 3.0,
			"c0": Color(GOLD, 0.8), "c1": Color(GOLD, 0.0), "layer": 2})

	## 50/100/150/200 reached (slot "") or a slot empowered (slot "q".."r"): gold pillar, ground ring, rising motes and
	## the tally glyph (four strokes + the slash) over his head. Parts: 1 pillar + 2 rings + 20 motes + 1 glyph + 2 flare.
	func _levelup(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var slot := str(d.get("slot", ""))
		spawn({"fu": u.net_id, "p": u.global_position, "life": 1.1, "kind": "pillar", "s0": 92.0, "layer": 0})   # behind him
		ring(u.global_position, 30.0, 190.0, 0.6, Color(GOLD, 1.0), 6.0, 2, u.net_id)
		ring(u.global_position, 20.0, 120.0, 0.45, Color(GOLD_GLOW, 0.7), 12.0, 0, u.net_id)
		for k in 20:
			var a := randf() * TAU
			var rr := randf_range(20, 70)
			spawn({"fu": u.net_id, "off": Vector2(cos(a) * rr, sin(a) * rr * SQ), "p": u.global_position, "life": randf_range(0.7, 1.1),
				"delay": randf() * 0.3, "kind": "rise", "vz0": randf_range(160, 320), "tex": GFx.tex("flare"), "s0": randf_range(10, 18),
				"c0": GOLD, "c1": Color(GOLD_GLOW, 0.0), "layer": 2})
		spawn({"fu": u.net_id, "off": GFx.socket(u, "head") + Vector2(0, -50), "p": u.global_position, "life": 1.0, "kind": "glyph",
			"s0": 46.0, "slot": slot, "layer": 2})
		flare(u.global_position + GFx.socket(u, "head") + Vector2(0, -30), 120.0, GOLD, 0.22)   # over his head, not on him

	# ------------------------------------------------------------- states --
	func _update_states(delta: float) -> void:
		# E: the axe follows its projectile on the way out (or flies itself if none is bound); from the turn on, the
		# layer flies it home in <= 0.3 s
		for id in axes.keys():
			var st: Dictionary = axes[id]
			var u := GFx.unit(id)
			if u == null:
				axes.erase(id)
				continue
			var prev: Vector2 = st.get("pos", u.global_position)
			_step_axe(st, u, delta)
			if not axes.has(id):
				continue
			var phase := str(st.phase)
			st.spin = float(st.spin) + delta * (22.0 if phase in ["out", "back"] or bool(st.get("ret", false)) else 6.0)
			st.pay = float(st.pay) + delta * (1.0 if not bool(st.get("ret", false)) and phase == "out" else -1.4)
			st.taut = maxf(float(st.taut) - delta * 1.6, 0.0)
			var cur: Vector2 = st.pos
			var mv := cur.distance_to(prev)
			if mv > 2.0 and phase != "miss":
				st.trail = float(st.trail) + delta
				if float(st.trail) > 0.016:
					st.trail = 0.0
					var dv := (cur - prev).normalized()
					spawn({"p": cur, "z": AXE_Z, "to": prev, "life": 0.16, "kind": "streak", "s0": 26.0, "c0": Color(STEEL, 0.7),
						"c1": Color(RIM, 0.0), "layer": 2, "gold": bool(st.emp)})
					if randf() < 0.35:
						spawn({"p": cur - dv * 20.0, "z": AXE_Z + randf_range(-20, 20), "v": -dv * 60.0 + Vector2(0, -20), "life": 0.3,
							"kind": "spark", "s0": 2.0, "s1": 1.0, "c0": Color(1, 1, 1, 0.8), "c1": Color(STEEL, 0.0), "layer": 2})
		# W shield: ends with its duration or when the shield is used up
		for id in shields.keys():
			var st: Dictionary = shields[id]
			var u := GFx.unit(id)
			if u == null or t > float(st.end) + 0.25:
				shields.erase(id)
				continue
			st.max = maxf(float(st.max), u.shield)
			if t - float(st.t0) > 0.15 and u.shield <= 0.5:
				if t - float(st.t0) < 3.9:   # used up before the shortest duration: it broke
					_shield_break(u)
				else:
					st.end = minf(float(st.end), t + 0.3)   # expired: fade out
		# W dash: scuffing dust behind his feet
		for id in dashes.keys():
			var st: Dictionary = dashes[id]
			var u := GFx.unit(id)
			if u == null or t > float(st.end):
				dashes.erase(id)
				continue
			var mv: Vector2 = u.global_position - (st.last as Vector2)
			st.last = u.global_position
			st.acc = float(st.acc) + mv.length()
			if float(st.acc) > 26.0:
				st.acc = 0.0
				dust(u.global_position - mv.normalized() * 20.0, -mv, 1, 56.0, 90.0, 0.55)
				spawn({"p": u.global_position, "to": u.global_position - mv.normalized() * 40.0, "life": 0.8, "kind": "scuff",
					"s0": 10.0, "c0": Color(DIRT, 0.35), "c1": Color(DIRT, 0.0), "layer": 0})
		# W buff: cape-cloth speed streaks + dust while moving; axe ember glow while attack speed lasts
		for id in buffs.keys():
			var st: Dictionary = buffs[id]
			var u := GFx.unit(id)
			if u == null or (t > float(st.ms_end) and t > float(st.as_end)):
				buffs.erase(id)
				continue
			var mv: Vector2 = u.global_position - (st.last as Vector2)
			st.last = u.global_position
			if t < float(st.ms_end) and mv.length() > 1.0:
				st.acc = float(st.acc) + mv.length()
				if float(st.acc) > 34.0:
					st.acc = 0.0
					var back := -mv.normalized()
					var base := u.global_position + GFx.socket(u, "chest") + back * 28.0
					for k in 2:
						var o := Vector2(randf_range(-16, 16), randf_range(-30, 30))
						spawn({"p": base + o, "to": base + o + back * randf_range(50, 90), "life": 0.22, "kind": "streak", "s0": 3.0,
							"c0": Color(CLOTH.lightened(0.15), 0.8), "c1": Color(CLOTH, 0.0), "layer": 1})
					dust(u.global_position + back * 16.0, back, 1, 40.0, 60.0, 0.45)
			if t < float(st.as_end) and randf() < delta * 14.0:
				var ax := u.global_position + GFx.socket(u, "axe_head")
				spawn({"p": ax + Vector2(randf_range(-26, 26), randf_range(-16, 16)), "v": Vector2(randf_range(-20, 20), randf_range(-90, -40)),
					"life": 0.45, "tex": GFx.tex("glow"), "s0": 9.0, "s1": 2.0, "c0": SPARK_HOT, "c1": Color(SPARK, 0.0),
					"layer": 2, "gold": bool(st.emp)})
		# E pull: the dragged champion ploughs dust
		for id in drags.keys():
			drags[id] = float(drags[id]) - delta
			var tu := GFx.unit(id)
			if tu == null or float(drags[id]) <= 0.0:
				drags.erase(id)
				continue
			if randf() < 0.6:
				dust(tu.global_position, Vector2.ZERO, 1, 50.0, 60.0, 0.5, true)
		# R: channel -> spin -> reel; dust along the ring under the axe, wind streaks
		for id in spins.keys():
			var st: Dictionary = spins[id]
			var u := GFx.unit(id)
			if u == null:
				spins.erase(id)
				continue
			var phase := str(st.phase)
			var el := t - float(st.t0)
			var r: float = st.get("r", R_RADIUS)
			match phase:
				"channel":
					var k := clampf(el / maxf(float(st.dur), 0.05), 0.0, 1.0)
					st.rad = lerpf(70.0, r, 1.0 - pow(1.0 - k, 2.0))
					st.a = _r_angle(u, st)
					if el > float(st.dur) + 0.6:   # no r_spin came: the spin was cancelled
						_r_end(id)
				"spin":
					st.rad = r
					# natural expiry has no event: the R recast window closing ends it
					var open := true
					if u is Champion and el > 0.3:
						open = float((u as Champion).recast_left.get("r", 1.0)) > 0.0
					if el > float(st.dur) + 0.3 or not open:
						_r_end(id)
				"reel":
					st.rad = lerpf(float(st.rad), 0.0, minf(delta * 12.0, 1.0))
					st.a = float(st.a) + R_DIR * delta * TAU / R_TURN
					if el > 0.3:
						spins.erase(id)
						_e_catch_flash(u)
						continue
			if str(st.phase) == "spin":
				var a := _r_angle(u, st)
				st.a_now = a
				st.dust = float(st.dust) + delta
				if float(st.dust) > 0.035:
					st.dust = 0.0
					var gp := u.global_position + Vector2(cos(a), sin(a) * SQ) * r
					var tn := Vector2(-sin(a), cos(a)) * R_DIR
					dust(gp, tn, 1, 64.0, 160.0, 0.65)
				st.wind = float(st.wind) + delta
				if float(st.wind) > 0.06:
					st.wind = 0.0
					var wr := randf_range(140.0, r - 40.0)
					spawn({"fu": id, "p": u.global_position, "life": 0.3, "kind": "wind", "r": wr, "a": a - R_DIR * randf_range(0.4, 1.2),
						"len": randf_range(0.5, 0.9), "layer": 2})
			else:
				st.a_now = float(st.a)

	func _step_axe(st: Dictionary, u: Unit, delta: float) -> void:
		var id := int(st.u)
		var phase := str(st.phase)
		var p = st.get("proj")
		var bound: bool = p != null and is_instance_valid(p)
		match phase:
			"out":
				if bound:
					var pr := p as Projectile
					st.pos = pr.global_position
					if pr.returning:
						st.phase = "turn"
						st.hit_t = t
				elif st.has("proj"):
					_e_return(id)   # the projectile vanished on its way out
				else:
					var tr := (t - float(st.t0)) * E_SPEED
					if tr >= float(st.range):
						tr = float(st.range)
						st.phase = "turn"
						st.hit_t = t
					st.pos = (st.from as Vector2) + (st.dir as Vector2) * tr
			"hit":
				var tu := GFx.unit(st.get("target", -1))
				if tu != null:
					st.pos = tu.global_position
				if t - float(st.hit_t) > 0.12:
					_go_back(st)
			"turn":
				if t - float(st.hit_t) > 0.06:
					_go_back(st)
			"miss":
				if t - float(st.hit_t) > 0.16:
					_go_back(st)
			"back":
				var k := clampf((t - float(st.back_t)) / float(st.back_dur), 0.0, 1.0)
				var e := k * k
				var to := u.global_position
				st.pos = (st.back_from as Vector2).lerp(to, e)
				st.lift_k = 1.0 - e
				if k >= 1.0:
					_e_return(id)

	func _go_back(st: Dictionary) -> void:
		st.phase = "back"
		st.back_t = t
		st.back_from = st.pos
		st.ret = true
		var u := GFx.unit(st.u)
		var dist: float = (st.pos as Vector2).distance_to(u.global_position) if u != null else 600.0
		st.back_dur = clampf(dist / 4200.0, 0.12, 0.28)

	func _e_catch_flash(u: Unit) -> void:
		var hand := u.global_position + GFx.socket(u, "hand_L")
		flare(hand, 70.0, STEEL, 0.14)


# ================================================================= canvas ===

class GCanvas extends Node2D:
	var lay: GLayer
	var which := 0

	func _draw() -> void:
		if lay == null:
			return
		if which == 0:
			_states_ground()
		for q in lay.parts:
			if float(q.t) < 0.0:
				continue
			var L: int = q.get("layer", 1)
			if which == 0 and L == 1 and bool(q.get("shadow", false)):
				_shadow(q)
			if L != which:
				continue
			_part(q)
		if which == 1:
			_states_body()
		if which == 2:
			_states_glow()

	func _shadow(q: Dictionary) -> void:
		var z: float = q.z
		var a := clampf(1.0 - z / 200.0, 0.2, 1.0) * 0.35
		draw_set_transform(q.p, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, float(q.s0) * 0.7, Color(0, 0, 0, a))
		draw_set_transform(Vector2.ZERO)

	func _col(q: Dictionary, f: float) -> Color:
		var c0: Color = q.get("c0", Color.WHITE)
		var col: Color
		if q.has("cm"):
			col = c0.lerp(q.cm, f / 0.2) if f < 0.2 else (q.cm as Color).lerp(q.get("c1", q.cm), (f - 0.2) / 0.8)
		else:
			col = c0.lerp(q.get("c1", c0), f)
		if q.has("fade"):
			var fs: float = q.fade
			col.a = c0.a * (1.0 - clampf((f - fs) / (1.0 - fs), 0.0, 1.0))
		return col

	func _part(q: Dictionary) -> void:
		var f: float = clampf(float(q.t) / float(q.life), 0.0, 1.0)
		var kind: String = q.get("kind", "")
		var pos: Vector2 = (q.p as Vector2) - Vector2(0, float(q.get("z", 0.0)))
		match kind:
			"smear":
				GFx.smear(self, pos, float(q.r), float(q.a0), float(q.a1), float(q.w), f, bool(q.get("gold", false)), float(q.get("sq", 1.0)))
				return
			"spark":
				var col := _col(q, f)
				var v: Vector2 = q.get("v", Vector2.ZERO)
				var vz: float = q.get("vz", 0.0)
				var sv := Vector2(v.x, v.y - vz)
				var w: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
				draw_line(pos, pos - sv * 0.035, col, w, true)
				return
			"streak":
				var col := _col(q, f)
				var to: Vector2 = (q.to as Vector2) - Vector2(0, float(q.get("z", 0.0)))
				var w: float = lerpf(float(q.s0), 1.0, f)
				if bool(q.get("gold", false)):
					draw_line(pos, to, Color(GOLD, col.a * 0.6), w * 1.5, true)
				draw_line(pos, to, col, w, true)
				return
			"scuff":
				var col := _col(q, f)
				draw_line(q.p, q.to, col, float(q.s0), true)
				return
			"ring":
				var col := _col(q, f)
				var r: float = lerpf(float(q.r0), float(q.r1), 1.0 - pow(1.0 - f, 2.0))
				draw_set_transform(pos, 0.0, Vector2(1.0, SQ))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, col, float(q.w) * (1.0 - f * 0.5), true)
				draw_set_transform(Vector2.ZERO)
				return
			"crack":
				_crack(q, f)
				return
			"blueprint":
				_blueprint(q, f)
				return
			"chip":
				var col := _col(q, f)
				var s: float = q.s0
				var pts := PackedVector2Array()
				for i in 5:
					var a: float = float(q.rot) + i * TAU / 5.0
					pts.append(pos + Vector2(cos(a), sin(a)) * s * (0.7 + 0.3 * float((i * 7) % 3) / 2.0))
				draw_colored_polygon(pts, col)
				return
			"shard":
				var col := _col(q, f)
				var s: float = q.s0
				var a: float = q.rot
				var pts := PackedVector2Array([pos + Vector2(cos(a), sin(a)) * s, pos + Vector2(cos(a + 2.3), sin(a + 2.3)) * s * 0.6,
					pos + Vector2(cos(a + 3.8), sin(a + 3.8)) * s * 0.8])
				draw_colored_polygon(pts, col)
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(1, 0.95, 0.8, col.a), 1.2, true)
				return
			"ghost":
				var col := _col(q, f)
				var tx: Texture2D = q.tex
				draw_set_transform((q.p as Vector2) + (q.sp as Vector2), 0.0, q.ss)
				var sz := tx.get_size()
				var o: Vector2 = q.so
				if bool(q.fh):
					draw_set_transform((q.p as Vector2) + (q.sp as Vector2), 0.0, Vector2(-(q.ss as Vector2).x, (q.ss as Vector2).y))
					o.x = -o.x
				draw_texture(tx, o - sz * 0.5, col)
				draw_set_transform(Vector2.ZERO)
				return
			"leap":
				var a: Vector2 = q.p
				var b: Vector2 = q.to
				var h: float = q.s0
				var pts := PackedVector2Array()
				var head := clampf(f / 0.45, 0.0, 1.0)
				var tail := clampf((f - 0.3) / 0.7, 0.0, 1.0)
				for i in 21:
					var s := lerpf(tail, head, i / 20.0)
					pts.append(a.lerp(b, s) + Vector2(0, -60.0 - sin(s * PI) * h))
				var al := 1.0 - f * 0.6
				draw_polyline(pts, Color(GOLD if bool(q.get("gold", false)) else RIM, 0.9 * al), 7.0, true)
				draw_polyline(pts, Color(CORE, al), 2.5, true)
				return
			"whoosh":
				var col := _col(q, f)
				var L: float = q.s0
				var y0 := -f * 120.0
				draw_line(pos + Vector2(0, y0), pos + Vector2(0, y0 - L), col, 2.5, true)
				return
			"lane":
				_lane(q, f)
				return
			"mote":
				_mote(q, f)
				return
			"lasso":
				_lasso(q, f)
				return
			"pillar":
				_pillar(q, f)
				return
			"rise":
				var col := _col(q, f)
				var z: float = float(q.vz0) * float(q.t)
				var s: float = lerpf(float(q.s0), 2.0, f)
				var p2: Vector2 = (q.p as Vector2) - Vector2(sin(float(q.t) * 6.0) * 8.0, z + 20.0)
				draw_texture_rect(GFx.tex("flare"), Rect2(p2 - Vector2.ONE * s * 0.5, Vector2.ONE * s), false, col)
				return
			"glyph":
				_glyph(q, f)
				return
			"wind":
				var u := GFx.unit(q.fu)
				if u == null:
					return
				var a0: float = q.a
				var span: float = q.len
				var al := sin(f * PI) * 0.5
				draw_set_transform(u.global_position, 0.0, Vector2(1.0, SQ))
				draw_arc(Vector2.ZERO, float(q.r), a0 - R_DIR * span, a0, 12, Color(1, 1, 1, al), 2.0, true)
				draw_set_transform(Vector2.ZERO)
				return
		# default: a textured sprite
		var col := _col(q, f)
		var size: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
		var tx: Texture2D = q.get("tex")
		if tx == null:
			draw_circle(pos, size * 0.5, col)
			return
		var sq: float = q.get("squash", 1.0)
		draw_set_transform_matrix(Transform2D(0.0, pos) * Transform2D(0.0, Vector2(1.0, sq), 0.0, Vector2.ZERO) * Transform2D(float(q.get("rot", 0.0)), Vector2.ZERO))
		draw_texture_rect(tx, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), false, col)
		draw_set_transform(Vector2.ZERO)

	func _crack(q: Dictionary, f: float) -> void:
		var al := 1.0 - clampf((f - 0.55) / 0.45, 0.0, 1.0)
		var hot := 1.0 - clampf(f / 0.25, 0.0, 1.0)
		var grow := clampf(f / 0.08, 0.0, 1.0)
		var p: Vector2 = q.p
		draw_set_transform(p, 0.0, Vector2(1.0, SQ))
		draw_circle(Vector2.ZERO, float(q.s0) * 0.35, Color(0, 0, 0, 0.28 * al))
		draw_set_transform(Vector2.ZERO)
		for br in q.br:
			var pts := PackedVector2Array()
			var n: int = (br as PackedVector2Array).size()
			var m := maxi(2, int(ceil(n * grow)))
			for i in mini(m, n):
				pts.append(p + (br as PackedVector2Array)[i])
			if pts.size() < 2:
				continue
			draw_polyline(pts, Color(DIRT, 0.8 * al), 4.0, true)
			draw_polyline(pts, Color(0.05, 0.03, 0.02, 0.9 * al), 2.0, true)
			if hot > 0.0:
				draw_polyline(pts, Color(SPARK, 0.85 * hot), 1.4, true)

	## The "Basic Design" joke: a thin gold technical drawing flashes on the impact (dashed circle, crosshair,
	## a dimension line with end ticks, a right-angle mark). Subtle, 0.34 s.
	func _blueprint(q: Dictionary, f: float) -> void:
		var gold := bool(q.get("gold", false))
		var al := (1.0 - f) * clampf(f / 0.1, 0.0, 1.0) * (0.9 if gold else 0.55)
		var c: Vector2 = q.p
		var r: float = float(q.s0) * (0.85 + 0.15 * f)
		var col := Color(GOLD, al) if gold else Color(1.0, 0.95, 0.84, al)   # cream unless empowered
		draw_set_transform(c, 0.0, Vector2(1.0, SQ))
		var n := 16
		for i in n:
			if i % 2 == 0:
				var a0: float = float(q.rot) + i * TAU / n
				draw_arc(Vector2.ZERO, r, a0, a0 + TAU / n, 4, col, 1.5, true)
		draw_line(Vector2(-r * 1.5, 0), Vector2(r * 1.5, 0), col, 1.2, true)
		draw_line(Vector2(0, -r * 1.5), Vector2(0, r * 1.5), col, 1.2, true)
		var y := r * 1.9
		draw_line(Vector2(-r, y), Vector2(r, y), col, 1.2, true)
		draw_line(Vector2(-r, y - 6), Vector2(-r, y + 6), col, 1.2, true)
		draw_line(Vector2(r, y - 6), Vector2(r, y + 6), col, 1.2, true)
		draw_polyline(PackedVector2Array([Vector2(r * 0.55, 0), Vector2(r * 0.55, -r * 0.45), Vector2(r * 1.0, -r * 0.45)]), col, 1.2, true)
		draw_set_transform(Vector2.ZERO)

	func _lane(q: Dictionary, f: float) -> void:
		var u := GFx.unit(q.fu)
		if u == null:
			return
		var w := Game.world
		var enemy: bool = w != null and int(q.team) != w.local_team
		var col := WARN if enemy else ALLY
		var dir: Vector2 = q.dir
		var L: float = q.len
		var hw: float = float(q.w) * 0.5
		var o := u.global_position
		var side := dir.orthogonal()
		var a := clampf(f / 0.15, 0.0, 1.0)
		var box := PackedVector2Array([o + side * hw, o + side * hw + dir * L, o - side * hw + dir * L, o - side * hw])
		draw_colored_polygon(box, Color(col, 0.07 * a))
		draw_polyline(PackedVector2Array([box[0], box[1], box[2], box[3], box[0]]), Color(col, 0.45 * a), 2.0, true)
		var fl := L * f
		draw_colored_polygon(PackedVector2Array([o + side * hw, o + side * hw + dir * fl, o - side * hw + dir * fl, o - side * hw]),
			Color(col, 0.12 * a))

	func _mote(q: Dictionary, f: float) -> void:
		var u := GFx.unit(q.get("fu2"))
		if u == null:
			return
		var a: Vector2 = q.from
		var b: Vector2 = u.global_position + GFx.socket(u, "chest")
		var mid := (a + b) * 0.5 + Vector2(float(q.get("side", 0.0)), -float(q.get("lift", 100.0)))
		var e := f * f * (3.0 - 2.0 * f)
		var col: Color = q.c0
		var s: float = q.s0
		for k in 5:
			var ft := maxf(e - k * 0.035, 0.0)
			var p := a.lerp(mid, ft).lerp(mid.lerp(b, ft), ft)
			var kk := 1.0 - k / 5.0
			draw_texture_rect(GFx.tex("glow"), Rect2(p - Vector2.ONE * s * 2.2 * kk, Vector2.ONE * s * 4.4 * kk), false, Color(GOLD_GLOW, 0.9 * kk))
		var hp := a.lerp(mid, e).lerp(mid.lerp(b, e), e)
		# the tally stroke itself: a short bright bar
		draw_line(hp + Vector2(-2.0, s * 1.1), hp + Vector2(2.0, -s * 1.1), Color(0.3, 0.2, 0.05, 0.6 * col.a), 6.0, true)
		draw_line(hp + Vector2(-2.0, s * 1.1), hp + Vector2(2.0, -s * 1.1), Color(1, 0.97, 0.85, col.a), 3.5, true)
		draw_texture_rect(GFx.tex("glow"), Rect2(hp - Vector2.ONE * s * 0.6, Vector2.ONE * s * 1.2), false, Color(1, 0.98, 0.9, col.a))   # cream core
		draw_texture_rect(GFx.tex("flare"), Rect2(hp - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, col)

	func _lasso(q: Dictionary, f: float) -> void:
		var c: Vector2 = q.p
		var R: float = q.r
		var pull: float = q.pull
		var r: float
		if f < 0.28:
			r = lerpf(60.0, R, 1.0 - pow(1.0 - f / 0.28, 3.0))
		else:
			r = lerpf(R, R - pull, minf((f - 0.28) / 0.3, 1.0))
		var al := 1.0 - clampf((f - 0.7) / 0.3, 0.0, 1.0)
		var segs := 48
		var pts := PackedVector2Array()
		for i in segs + 1:
			var a := i * TAU / segs
			pts.append(c + Vector2(cos(a), sin(a) * SQ) * r + Vector2(0, -30))
		draw_polyline(pts, Color(GOLD, 0.75 * al), 11.0, true)
		draw_polyline(pts, Color(ROPE_DK, al), 7.0, true)
		draw_polyline(pts, Color(ROPE, al), 4.5, true)
		for i in segs:
			if i % 2 == 0:
				var p0 := pts[i]
				var t0 := (pts[i + 1] - p0).normalized()
				draw_line(p0 - t0.orthogonal() * 2.0, p0 + t0 * 3.0 + t0.orthogonal() * 2.0, Color(ROPE_SH, al), 1.5, true)

	func _pillar(q: Dictionary, f: float) -> void:
		var c: Vector2 = q.p
		var w: float = q.s0
		var grow := clampf(f / 0.15, 0.0, 1.0)
		var al := 1.0 - clampf((f - 0.4) / 0.6, 0.0, 1.0)
		var h := 270.0 * grow   # ~1.5x his height
		var wd := w * (1.0 - f * 0.55)
		var pts := PackedVector2Array([c + Vector2(-wd * 0.5, 0), c + Vector2(-wd * 0.18, -h), c + Vector2(wd * 0.18, -h), c + Vector2(wd * 0.5, 0)])
		draw_polygon(pts, PackedColorArray([Color(GOLD_GLOW, 0.5 * al), Color(GOLD, 0.0), Color(GOLD, 0.0), Color(GOLD_GLOW, 0.5 * al)]))
		var core := PackedVector2Array([c + Vector2(-wd * 0.16, 0), c + Vector2(-2, -h * 0.9), c + Vector2(2, -h * 0.9), c + Vector2(wd * 0.16, 0)])
		draw_polygon(core, PackedColorArray([Color(1, 0.97, 0.85, 0.5 * al), Color(GOLD, 0.0), Color(GOLD, 0.0), Color(1, 0.97, 0.85, 0.5 * al)]))
		draw_set_transform(c, 0.0, Vector2(1.0, SQ))
		draw_circle(Vector2.ZERO, wd * 0.6, Color(GOLD_GLOW, 0.35 * al))
		draw_set_transform(Vector2.ZERO)

	## The tally glyph over his head: four upright strokes and the slash through them (= 5, "one more lesson").
	## Empowering a slot adds the slot letter under it as four small gold diamonds pointing at it.
	func _glyph(q: Dictionary, f: float) -> void:
		var c: Vector2 = q.p
		var s: float = q.s0
		var inn := clampf(f / 0.25, 0.0, 1.0)
		var al := 1.0 - clampf((f - 0.6) / 0.4, 0.0, 1.0)
		var rise := -f * 30.0
		var col := Color(GOLD, al)
		var glowc := Color(GOLD_GLOW, 0.55 * al)
		for i in 4:
			var k := clampf(inn * 5.0 - i, 0.0, 1.0)
			if k <= 0.0:
				continue
			var x := (i - 1.5) * s * 0.28
			var a := c + Vector2(x, rise + s * 0.5)
			var b := c + Vector2(x, rise + s * 0.5 - s * k)
			draw_line(a, b, glowc, 9.0, true)
			draw_line(a, b, col, 4.0, true)
		var k5 := clampf(inn * 5.0 - 4.0, 0.0, 1.0)
		if k5 > 0.0:
			var a5 := c + Vector2(-s * 0.62, rise + s * 0.35)
			var b5 := a5.lerp(c + Vector2(s * 0.62, rise - s * 0.35), k5)
			draw_line(a5, b5, glowc, 10.0, true)
			draw_line(a5, b5, Color(1, 0.97, 0.85, al), 4.5, true)

	# --- persistent states, per layer ---
	func _states_ground() -> void:
		var w := Game.world
		for id in lay.spins:
			var st: Dictionary = lay.spins[id]
			var u := GFx.unit(id)
			if u == null:
				continue
			var c := u.global_position
			var r: float = st.get("r", R_RADIUS)
			var enemy: bool = w != null and u.team != w.local_team
			var phase := str(st.phase)
			draw_set_transform(c, 0.0, Vector2(1.0, SQ))
			# the true 400 area for both teams, the whole channel + spin, under the units (feel F5); brightens on ticks
			var col := WARN if enemy else Color(DUST.lightened(0.25), 1.0)
			var tick := 1.0 - clampf((lay.t - float(st.get("tick_t", -9.0))) / 0.22, 0.0, 1.0)
			if phase == "channel" or phase == "spin":
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(col, 0.32 + 0.5 * tick), 2.5 + 2.5 * tick, true)
			if phase == "channel":
				# the channel tell: fill <= 0.2 and an outline that draws itself in over the 0.8 s
				var k := clampf((lay.t - float(st.t0)) / maxf(float(st.dur), 0.05), 0.0, 1.0)
				draw_circle(Vector2.ZERO, r, Color(col, 0.08 + 0.1 * k))
				var a0: float = st.a
				draw_arc(Vector2.ZERO, r, a0 - TAU * k, a0, 72, Color(col, 0.9), 4.0, true)
			elif phase == "spin":
				draw_circle(Vector2.ZERO, r, Color(col, 0.04 + 0.08 * tick))
				# scuff ring: the axe's wake on the ground behind it
				var a: float = st.get("a_now", 0.0)
				var span := 2.2
				for i in 10:
					var s0 := a - R_DIR * span * (i + 1) / 10.0
					var s1 := a - R_DIR * span * i / 10.0
					draw_arc(Vector2.ZERO, r, s0, s1, 4, Color(DIRT, 0.32 * (1.0 - i / 10.0)), 16.0, true)
			draw_set_transform(Vector2.ZERO)
		for id in lay.buffs:
			var st: Dictionary = lay.buffs[id]
			var u := GFx.unit(id)
			if u == null or lay.t > float(st.as_end):
				continue
			# the attack-speed pips: 5 small ember diamonds in an arc behind his feet, one goes out per attack
			var n := 5
			var lit := int(st.pips) if int(st.pips) > 0 else 5
			var emp := bool(st.emp)
			for i in n:
				var a := PI * 0.5 + (i - 2) * 0.32
				var p := u.global_position + Vector2(cos(a) * 62.0, sin(a) * 62.0 * SQ) + Vector2(0, 6)
				var on := i < lit
				var col := (GOLD if emp else SPARK_HOT) if on else Color(0.2, 0.15, 0.1, 0.6)
				draw_colored_polygon(GFx.star_pts(p, 7.0, 0.55, 0.0, 2), Color(0, 0, 0, 0.5))
				draw_colored_polygon(GFx.star_pts(p, 5.5, 0.55, 0.0, 2), col)

	func _states_body() -> void:
		# W shield: an amber/steel faceted bubble with stitched patch plates; fades as it is used up
		for id in lay.shields:
			var st: Dictionary = lay.shields[id]
			var u := GFx.unit(id)
			if u == null:
				continue
			var frac := clampf(u.shield / maxf(float(st.max), 1.0), 0.0, 1.0)
			var age := lay.t - float(st.t0)
			var pop := clampf(age / 0.12, 0.0, 1.0)
			var endf := clampf((float(st.end) - lay.t) / 0.3, 0.0, 1.0)
			var al := (0.35 + 0.65 * frac) * endf
			var c := u.global_position + GFx.socket(u, "chest") + Vector2(0, 8)
			var rx := 82.0 * (0.7 + 0.3 * pop)
			var ry := 102.0 * (0.7 + 0.3 * pop)
			var rng := RandomNumberGenerator.new()
			rng.seed = int(st.seed)
			var n := 11
			var pts := PackedVector2Array()
			for i in n:
				var a := i * TAU / n + 0.2
				var j := rng.randf_range(0.93, 1.05)
				pts.append(c + Vector2(cos(a) * rx * j, sin(a) * ry * j))
			draw_colored_polygon(pts, Color(AMBER, 0.2 * al))
			# facets: lines from a few rim points toward an off-centre highlight
			var hi := c + Vector2(-rx * 0.3, -ry * 0.35)
			for i in n:
				if i % 3 == 0:
					draw_line(pts[i], hi, Color(STEEL, 0.25 * al), 1.4, true)
			var loop := pts.duplicate()
			loop.append(pts[0])
			if bool(st.emp):
				draw_polyline(loop, Color(GOLD, 0.8 * al), 6.0, true)
			draw_polyline(loop, Color(AMBER_DK, 0.85 * al), 4.0, true)
			draw_polyline(loop, Color(AMBER, 0.95 * al), 2.2, true)
			# stitched patches: three plates on facets with cross stitches
			for pi in 3:
				var i0 := (pi * 4 + 1) % n
				var a0 := pts[i0]
				var a1 := pts[(i0 + 1) % n]
				var inward := (c - (a0 + a1) * 0.5).normalized() * 18.0
				var quad := PackedVector2Array([a0, a1, a1 + inward, a0 + inward])
				var qa := a0.lerp(a1, 0.15)
				var qb := a0.lerp(a1, 0.85)
				quad = PackedVector2Array([qa, qb, qb + inward * 1.4, qa + inward * 1.4])
				draw_colored_polygon(quad, Color(0.24, 0.25, 0.28, 0.85 * al))   # dark steel patch plate
				var ql := quad.duplicate()
				ql.append(quad[0])
				draw_polyline(ql, Color(STEEL, 0.7 * al), 1.2, true)
				# bright stitch dots around the patch edge
				for s in 10:
					var k := float(s) / 10.0
					var sp: Vector2
					if k < 0.5:
						sp = qa.lerp(qb, k * 2.0) + inward * 0.12
					else:
						sp = (qb + inward * 1.28).lerp(qa + inward * 1.28, (k - 0.5) * 2.0)
					draw_circle(sp, 1.6, Color(1.0, 0.9, 0.65, 0.95 * al))
			# cracks appear as it weakens
			if frac < 0.6:
				var cr := (0.6 - frac) / 0.6
				for i in 3:
					var p0 := pts[(i * 4 + 2) % n]
					var mid := p0.lerp(c, 0.35 * cr) + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))
					draw_polyline(PackedVector2Array([p0, mid, mid.lerp(c, 0.3 * cr)]), Color(1.0, 0.95, 0.8, 0.8 * al), 1.5, true)
		# E: rope + flying axe
		for id in lay.axes:
			var st: Dictionary = lay.axes[id]
			var u := GFx.unit(id)
			if u == null:
				continue
			var hand := u.global_position + GFx.socket(u, "pommel")   # the fist holding the rope after release
			var ap: Vector2 = (st.pos as Vector2) + Vector2(0, -AXE_Z)
			var phase := str(st.phase)
			var L := hand.distance_to(ap)
			var sag := L * 0.05
			if phase == "miss":
				sag = L * 0.2
				ap = (st.pos as Vector2) + Vector2(0, -12)
			elif bool(st.get("ret", false)) or phase == "back":
				sag = L * 0.14
			var taut: float = st.taut
			sag *= (1.0 - taut)
			GFx.rope(self, hand, ap, sag, float(st.pay), taut, 1.0, 60.0, 0.6 if bool(st.emp) else 0.0)
			# the axe: motion-blur disc + spinning axe
			var sp: float = st.spin
			if phase != "miss":
				draw_circle(ap, 62.0, Color(STEEL, 0.16))
				draw_arc(ap, 56.0, sp, sp + 2.2, 16, Color(CORE, 0.55), 5.0, true)
				draw_arc(ap, 56.0, sp + PI, sp + PI + 2.2, 16, Color(CORE, 0.55), 5.0, true)
				if bool(st.emp):
					draw_arc(ap, 64.0, 0.0, TAU, 32, Color(GOLD, 0.6), 2.5, true)
			GFx.axe(self, ap, sp if phase != "miss" else 2.4, 0.95, 1.0, 1.0 if bool(st.emp) else 0.0)
		# R: blur arc, rope, axe
		for id in lay.spins:
			var st: Dictionary = lay.spins[id]
			var u := GFx.unit(id)
			if u == null:
				continue
			var a: float = st.get("a_now", st.get("a", 0.0))
			var rad: float = st.get("rad", R_RADIUS)
			var c := u.global_position
			var hands := c + Vector2(0, -70) + Vector2(cos(a), sin(a) * SQ) * 26.0
			if GFx.has_sockets():
				hands = c + GFx.socket(u, "pommel")   # the fist holding the rope (anim contract)
			var hz := GFx.r_height(u)
			var ap := c + Vector2(cos(a), sin(a) * SQ) * rad + Vector2(0, hz)
			var phase := str(st.phase)
			var emp := bool(st.emp)
			if phase == "spin" or phase == "channel":
				# steel motion blur: a wedge band trailing the axe
				var span := 1.7 if phase == "spin" else 1.0
				var bands := 12
				for i in bands:
					var s0 := a - R_DIR * span * (i + 1) / bands
					var s1 := a - R_DIR * span * i / bands
					var k := 1.0 - float(i) / bands
					var poly := PackedVector2Array()
					for s in [s0, s1]:
						poly.append(c + Vector2(cos(s), sin(s) * SQ) * (rad + 40.0) + Vector2(0, hz))
					for s in [s1, s0]:
						poly.append(c + Vector2(cos(s), sin(s) * SQ) * (rad - 46.0) + Vector2(0, hz))
					draw_colored_polygon(poly, Color(STEEL, 0.32 * k * k))
				var outer := PackedVector2Array()
				for i in 17:
					var s := a - R_DIR * span * i / 16.0
					outer.append(c + Vector2(cos(s), sin(s) * SQ) * (rad + 40.0) + Vector2(0, hz))
				draw_polyline(outer, Color(GOLD if emp else RIM, 0.55), 3.0 if emp else 2.0, true)
			GFx.rope(self, hands, ap, 0.0 if phase != "reel" else 18.0, lay.t * 2.0, 0.25 if phase == "spin" else 0.0, 1.0, 50.0,
				0.7 if emp else 0.0)
			GFx.axe(self, ap, a + PI * 0.5 + R_DIR * lay.t * 9.0, 1.0, 1.0, 1.0 if emp else 0.0)

	func _states_glow() -> void:
		for id in lay.spins:
			var st: Dictionary = lay.spins[id]
			var u := GFx.unit(id)
			if u == null or str(st.phase) != "spin":
				continue
			var a: float = st.get("a_now", 0.0)
			var rad: float = st.get("rad", R_RADIUS)
			var hz := GFx.r_height(u)
			var ap := u.global_position + Vector2(cos(a), sin(a) * SQ) * rad + Vector2(0, hz)
			draw_texture_rect(GFx.tex("glow"), Rect2(ap - Vector2.ONE * 60.0, Vector2.ONE * 120.0), false,
				Color(GOLD if bool(st.emp) else STEEL, 0.35))
		for id in lay.buffs:
			var st: Dictionary = lay.buffs[id]
			var u := GFx.unit(id)
			if u == null or lay.t > float(st.as_end):
				continue
			var ax := u.global_position + GFx.socket(u, "axe_head")
			var fl := 0.7 + 0.3 * sin(lay.t * 23.0)
			draw_texture_rect(GFx.tex("glow"), Rect2(ax - Vector2.ONE * 46.0, Vector2.ONE * 92.0), false,
				Color(GOLD if bool(st.emp) else SPARK, 0.4 * fl))


# ============================================================ E axe look ===

## Child of the E projectile (look "g_axe"): binds the projectile to its thrower's axe state; the layer draws.
class AxeLook extends Node2D:
	var owner_id := -1

	func _ready() -> void:
		var p := get_parent() as Projectile
		var w := Game.world
		if p == null or w == null:
			return
		var src = p.source
		if src is Unit:
			owner_id = (src as Unit).net_id
		else:
			var best := 260.0
			for ch in w.champions.values():
				if ch is Champion and ch.team == p.team and ch.char_id == CHAR and not ch.dead:
					var dd: float = ch.global_position.distance_to(p.global_position)
					if dd < best:
						best = dd
						owner_id = ch.net_id
		var lay := GFx.layer(w)
		if lay != null and owner_id >= 0:
			lay.bind_axe(owner_id, p)

	func _exit_tree() -> void:
		var w := Game.world
		var lay := GFx.layer(w) if w != null else null
		if lay != null and owner_id >= 0:
			lay.unbind_axe(owner_id, get_parent() as Projectile)


## Visual height of a unit's body (jump arcs) on engines that have it, else 0.
static func _lift(u) -> float:
	var v = u.get("lift") if u != null else null
	return float(v) if v != null else 0.0
