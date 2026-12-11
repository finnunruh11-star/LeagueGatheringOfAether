class_name SionFx
extends RefCounted
## Visuals for Sion "The Undead Juggernaut" (characters/scion). Events: CHARS/sion/work/lead/FX_EVENTS.md (kind
## "sfx", sent by SionKit.fx / Champion hooks; landed hits come as GKit "hit" events through the same kind).
## Visual language (pass 2, the Sion archetype; our own drawing, no Riot assets):
##   alive  = blood-red / crimson soul energy (hot core #FFD0C8 -> #FF2A4A -> edge #B0102A, embers #FF5A3A) +
##            dark smoke (#241E22) + rock/dust debris in the corpse-flesh/iron greys for weight
##   zombie = the same soul fire intensified (#FFE2E2 core, #FF1A3A body, #7A0014 edge, wisps #FF4A60) + black
##            smoke (#0C0A0B); no blue, no frost
##   Q telegraph = League's shape exactly (SionFx.q_zone / SionKit.q_zone): crimson #C8102E body, #FF3B3B edge,
##            hot edge #FFD0C8 once the stun is ready
##   verdigris (#4E8C7A) never glows (only the armor-shred plate glyph uses it, as a dull plate)
## Pass 3 (looks review): every swing/impact waits for the clip's contact frame on screen (SLayer.gate: the
## sprite clock trails the game clock); the Q eruption starts at the axe head; ground-hugging impact flashes (no
## vertical star streaks); shaded rock chunks with shadows on arcs, gone within 0.6 s; W = ember heat-haze shell
## (no wireframe), smooth filtered blast (canvases use linear filtering); E = smoke ribbon + a wide bright roar
## crescent; R slam = ground-crack shockwave (the clean rings stay W's); event "death" (rules death_fx/kill_fx)
## replaces the engine death puff for his kills and his own deaths. Q fill fades to zero over his body.
## Played on every client; gameplay never reads any of it. Gameplay areas are drawn at their true radii and shapes
## (Q zone, W 525, R 300/500); nothing cosmetic draws a ring that could be mistaken for a hitbox.
##
##   SionFx.play(w, d)          one World.fx("sfx", d) event (d.k = event)
##   SionFx.register_looks()    projectile looks "sion_roar" (E shockwave) and "sion_hurl" (E-launched unit trail)
##   SionFx.socket_offset(u, n) anchor on Sion relative to his unit position (sockets.json when it exists)
##   SionFx.q_zone(held)        the Q area at `held` seconds (SionKit.q_zone when the kit has it, else a mirror)
##
## Performance: one SLayer per world (all Sions share it), records drawn analytically by three canvas items
## (ground under units, body over units, additive glow); hard cap MAX_PARTS records (oldest dropped), above
## SOFT_PARTS cosmetic debris is thinned. No node per effect (one tiny binder node per E projectile).

# --- palette ---
const F_CORE := Color(1.0, 0.847, 0.753)      # #FFD8C0 soul-fire hot core (pass 3: warmer, no pink)
const F_BODY := Color(1.0, 0.204, 0.141)      # #FF3424 soul-fire core colour (ember crimson)
const F_EDGE := Color(0.659, 0.078, 0.11)     # #A8141C soul-fire edge
const F_EMBER := Color(1.0, 0.353, 0.227)     # #FF5A3A embers
const SMOKE := Color(0.141, 0.118, 0.133)     # #241E22 dark smoke
const Z_CORE := Color(1.0, 0.886, 0.886)      # #FFE2E2 zombie: intensified soul fire
const Z_BODY := Color(1.0, 0.102, 0.227)      # #FF1A3A
const Z_EDGE := Color(0.478, 0.0, 0.078)      # #7A0014
const Z_WISP := Color(1.0, 0.29, 0.227)       # #FF4A3A
const Z_SMOKE := Color(0.047, 0.039, 0.043)   # #0C0A0B black smoke
const Q_BODY := Color(0.784, 0.063, 0.18)     # #C8102E Q telegraph body
const Q_EDGE := Color(1.0, 0.231, 0.231)      # #FF3B3B Q telegraph edge
const Q_HOT := Color(1.0, 0.816, 0.784)       # #FFD0C8 Q telegraph edge once the stun is ready
const IRON := Color(0.227, 0.231, 0.251)      # #3A3B40
const IRON_SH := Color(0.11, 0.11, 0.129)     # #1C1C21
const STEEL := Color(0.604, 0.627, 0.659)     # #9AA0A8 edge steel
const VERD := Color(0.306, 0.549, 0.478)      # #4E8C7A (dull, never glows)
const VERD_SH := Color(0.173, 0.322, 0.286)   # #2C5249
const BRONZE := Color(0.69, 0.541, 0.306)     # #B08A4E
const BONE := Color(0.89, 0.851, 0.753)       # #E3D9C0
const DUST := Color(0.639, 0.596, 0.525)      # #A39886 dust (flesh-rim grey)
const DUST_MID := Color(0.561, 0.522, 0.467)  # #8F8577
const ROCK := Color(0.337, 0.298, 0.259)      # #564C42 rock slabs / chips
const ASH := Color(0.353, 0.322, 0.329)       # #5A5254 zombie ash
const ASH_SH := Color(0.165, 0.141, 0.149)    # #2A2426
const SCORCH := Color(0.18, 0.133, 0.141)     # #2E2224 scorched ground (crack decals: never ink-black)
const W_HAZE := Color(0.541, 0.102, 0.063)    # #8A1A10 W heat-haze shell (dark ember crimson)
const W_RIM := Color(1.0, 0.42, 0.18)         # #FF6B2E W shell rim / blast rays (ember)
const ROCK_LIT := Color(0.541, 0.494, 0.431)  # #8A7E6E lit face of a rock chunk
const ROCK_SH := Color(0.165, 0.145, 0.133)   # #2A2522 shaded face of a rock chunk

# --- tunables ---
const MAX_PARTS := 320          # hard cap of records per world (oldest dropped)
const SOFT_PARTS := 120         # above this, cosmetic debris is thinned progressively
const BUDGET_US := 2400         # above this smoothed CPU per frame (layer total), cosmetic spawns are thinned too
const GRAV := 1500.0
const SQ := 0.62                # ground-plane squash for cosmetic ellipses (gameplay areas stay true circles)
const CHAR := "sion"
const Q_TIME := 2.0             # SionKit.Q_TIME
const Q_STEP := 0.25            # the Q area grows every 0.25 s of charge (8 steps) ...
const Q_REACH0 := 500.0         # ... from 500 in front of his centre (0 s) ...
const Q_REACH1 := 850.0         # ... to 850 (2 s); mirror of SionKit.q_zone, used only if the kit lacks it
const Q_BACK := 800.0           # cone apex behind his centre
const Q_INNER := 720.0          # exclusion radius from the apex (80 behind his centre)
const Q_HALF := 8.0             # cone half angle (degrees)
const R_TOP := 950.0            # R top speed (SionKit.rush)
const SHAKE := 1.0              # multiplier on every cosmetic camera shake below (feel tester tunes it)
const SMASH_WAVE := 3200.0      # px/s the Q eruption travels along the cone
const W_READY_GLOW := 1.55      # shell brightness once detonation is ready
const MAX_SLABS := 14           # rock slabs alive at once per world (the costliest record to draw)

static var _layers := {}
static var _tex := {}
static var _sockets = null
## Engine socket names the anim worker may use instead of ours (Unit.weapon_tip reads "sword_tip").
const SOCKET_ALIAS := {"axe_tip": "sword_tip", "axe_head": "blade", "furnace": "chest", "eyes": "head"}
static var profile := false     # harness: measure the layer's CPU per frame
static var profile_kinds := false   # harness: also time each record kind this frame (adds overhead; such frames are not counted)
static var trace: Callable      # harness: called with every event
static var debug_held := -1.0   # harness: >= 0 overrides the Q charge time the telegraph is drawn at
static var sub := {}            # harness: us per record kind / state pass (profile only)


# =================================================================== entry ===

static func register_looks() -> void:
	Kits.add_look("sion_roar", func(p: Node2D) -> void: _bind(p, "roar"))
	Kits.add_look("sion_hurl", func(p: Node2D) -> void: _bind(p, "hurl"))
	for n in ["puff", "flare", "flame", "glow"]:
		tex(n)


static func layer(w: World) -> SLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = SLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_layers[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	if trace.is_valid():
		trace.call(d)
	var f := layer(w)
	if f != null:
		f.event(d)


static func _bind(p: Node2D, kind: String) -> void:
	if p == null:
		return
	var n := SLook.new()
	n.kind = kind
	p.add_child(n)


static func unit_of(w: World, id) -> Unit:
	if w == null or id == null:
		return null
	var u = w.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


static func kit(u) -> Object:
	if u == null or not is_instance_valid(u):
		return null
	var s = u.get("sion")
	return s if s is Object else null


static func form(u) -> int:
	var s := kit(u)
	return int(s.get("form")) if s != null else 0


static func action(u) -> int:
	var s := kit(u)
	return int(s.get("action")) if s != null else 0


static func elapsed(u) -> float:
	var s := kit(u)
	return float(s.get("elapsed")) if s != null and s.get("elapsed") != null else 0.0


## Whether the local player may see unit u's telegraphs (League: enemies see the Q area only while they see
## Sion; in brush / fog it is hidden). Returns an alpha 0..1 (follows the fog fade of the unit itself).
static func seen_a(w: World, u: Unit) -> float:
	if u == null or w == null or not u.is_visible_in_tree():
		return 0.0
	if u.team == w.local_team:
		return 1.0
	if not w.can_see(u, w.local_team):
		return 0.0
	return clampf(u.modulate.a, 0.0, 1.0)


# ================================================================ Q zone ===

static var _kit_zone = null     # true once we know SionKit has q_zone (static), false if not
static var _kit_script: Script

## The Q area at `held` seconds of charge (League 12.8: a 16 deg cone whose apex is 800 behind Sion along the
## locked direction, minus the 720 exclusion around the apex, out to 800 + reach; reach steps every 0.25 s from
## 500 to 850). SionKit.q_zone is the source of truth; the mirror below is only used when the kit lacks it.
static func q_zone(held: float) -> Dictionary:
	if _kit_zone == null:
		_kit_zone = false
		var sc = load("res://scripts/units/sion_kit.gd")
		if sc is Script:
			_kit_script = sc
			for m in (sc as Script).get_script_method_list():
				if str(m.get("name", "")) == "q_zone":
					_kit_zone = true
	if _kit_zone:
		var z = _kit_script.call("q_zone", held)
		if z is Dictionary and z.has("outer"):
			return z
	var step := clampi(int(floor(held / Q_STEP + 0.0001)), 0, 8)
	var reach := lerpf(Q_REACH0, Q_REACH1, step / 8.0)
	return {"back": Q_BACK, "half_angle": deg_to_rad(Q_HALF), "inner": Q_INNER, "reach": reach,
		"outer": minf(Q_BACK + reach, 1550.0), "center_max": Q_BACK + reach, "ready": held >= 1.0, "step": step}


## Annular sector of the Q zone between radii r0 and r1 from the apex (o = Sion's centre, dir = locked aim).
## Points: the inner arc from -half to +half, then the outer arc back (a closed convex outline, n segs per arc).
static func q_poly(o: Vector2, dir: Vector2, z: Dictionary, r0: float, r1: float, n := 10) -> PackedVector2Array:
	var apex := o - dir * float(z.back)
	var half: float = z.half_angle
	var a0 := dir.angle()
	var pts := PackedVector2Array()
	for i in n + 1:
		pts.append(apex + Vector2.from_angle(a0 - half + 2.0 * half * i / n) * r0)
	for i in n + 1:
		pts.append(apex + Vector2.from_angle(a0 + half - 2.0 * half * i / n) * r1)
	return pts


## A point of the zone in polar form: radius r from the apex, lateral l in -1..1 across the cone.
static func q_at(o: Vector2, dir: Vector2, z: Dictionary, r: float, l: float) -> Vector2:
	return o - dir * float(z.back) + Vector2.from_angle(dir.angle() + float(z.half_angle) * l) * r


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
		"flame":
			t = _make_flame()
	_tex[name] = t
	return t


## Lumpy dust/smoke puff (64 px, white, alpha only).
static func _make_puff() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var blobs: Array[Vector3] = []
	for i in 8:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.3)
		blobs.append(Vector3(0.5 + cos(a) * r, 0.5 + sin(a) * r, rng.randf_range(0.15, 0.3)))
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


## 4-point star flare (impact glints).
static func _make_flare() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
			var r := p.length()
			var core := maxf(0.0, 1.0 - r * 2.6)
			var ax := maxf(0.0, 1.0 - absf(p.y) * 14.0) * maxf(0.0, 1.0 - absf(p.x) * 1.5)
			var ay := maxf(0.0, 1.0 - absf(p.x) * 14.0) * maxf(0.0, 1.0 - absf(p.y) * 1.5)
			var a := clampf(core * core + ax * ax + ay * ay + maxf(0.0, 1.0 - r) * 0.15, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Teardrop flame tongue (64 px): round head at +x, tail thinning toward -x. Drawn rotated to its velocity.
static func _make_flame() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var a0 := Vector2(-0.92, 0.0)
	var a1 := Vector2(0.42, 0.0)
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
			var s := clampf((p - a0).dot(a1 - a0) / (a1 - a0).length_squared(), 0.0, 1.0)
			var c := a0.lerp(a1, s)
			var rad := lerpf(0.04, 0.5, pow(s, 0.7))
			var dd := (p - c).length() / rad
			var a := clampf(1.0 - dd, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


# ================================================================= sockets ===

## Anchor on Sion relative to his unit position (world px). With res://characters/scion/fx/sockets.json (anim
## worker, G.'s format: clip -> row -> [frame -> {name: [x, y]}], feet-relative sheet px times the sprite scale)
## it reads the shown frame; otherwise it falls back to estimates: the placeholder body (no sprite, drawn flat by
## SionKit.draw_body) or a 2.6 m hunched giant (sprite without sockets). Names: furnace, chest, eyes, head,
## hand_R, hand_L, axe_head, axe_tip, axe_top, shoulder_L, shoulder_R, chain_L, chain_R, feet.
static func socket_offset(u: Unit, name: String) -> Vector2:
	if u == null:
		return Vector2.ZERO
	# 1. engine sprite sockets (sprite.json "sockets": "sockets.json", Unit.socket: lean, kick and lift included)
	if u.sprite != null and u.sprite_info != null and u.sprite_info.has("socket_index"):
		var at := u.socket(name)
		if at == Vector2.INF and SOCKET_ALIAS.has(name):
			at = u.socket(str(SOCKET_ALIAS[name]))
		if at != Vector2.INF:
			return at - u.global_position
	# 2. an fx-side characters/scion/fx/sockets.json (G.'s per-clip format), 3. estimates (_fallback)
	if _sockets == null:
		_sockets = {}
		var path := "res://characters/%s/fx/sockets.json" % CHAR
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_sockets = parsed
	var lift := Vector2(0, -float(u.lift))
	var spr: AnimatedSprite2D = u.sprite
	if spr != null and not (_sockets as Dictionary).is_empty():
		var anim := str(spr.animation)
		var clip := anim.get_slice("/", 0)
		var row := anim.get_slice("/", 1) if anim.contains("/") else "0"
		if clip.contains("#"):   # engine variant names: attack#1 -> attack2
			clip = clip.get_slice("#", 0) + str(int(clip.get_slice("#", 1)) + 1)
		var by_clip = _sockets.get(clip)
		if not (by_clip is Dictionary):
			var base := clip.get_slice("@", 0)
			var fm := clip.get_slice("@", 1) if clip.contains("@") else ""
			by_clip = _sockets.get(fm + "_" + base) if fm != "" else null
			if not (by_clip is Dictionary):
				by_clip = _sockets.get(base, _sockets.get("idle"))
		if by_clip is Dictionary and by_clip.has(row):
			var frames = by_clip[row]
			if frames is Array and frames.size() > 0:
				var fr = frames[clampi(spr.frame, 0, frames.size() - 1)]
				if fr is Dictionary and fr.get(name) is Array:
					var xy: Array = fr[name]
					return feet(u) + Vector2(float(xy[0]), float(xy[1])) * absf(spr.scale.y) + lift
	return _fallback(u, name) + lift


static func _fallback(u: Unit, name: String) -> Vector2:
	var fd := Vector2.from_angle(u.face_angle)
	var side := fd.orthogonal()
	if u.sprite == null:
		# The placeholder body (SionKit.draw_body): flat shapes around the unit point, r = 48 x size.
		var r := 48.0 * float(u.stats.get("size", 1.0))
		var smash := action(u) == 1
		var blade := side * r * 0.78 + fd * r * (0.48 if smash else 1.15)
		match name:
			"furnace", "chest":
				return fd * r * 0.2
			"eyes", "head":
				return fd * r * 0.48
			"hand_R":
				return side * r * 0.78
			"hand_L", "chain_L":
				return -side * r * 0.6
			"chain_R":
				return side * r * 0.85
			"axe_head":
				return blade
			"axe_tip":
				if action(u) == 2:
					return -fd * r * 1.2 + side * r * 0.7
				return blade + fd * r * 0.28
			"axe_top":
				return blade + fd * r * 0.45
			"shoulder_L":
				return -side * r * 0.62 - fd * r * 0.1
			"shoulder_R":
				return side * r * 0.62 - fd * r * 0.1
		return Vector2.ZERO
	# A sprite but no sockets yet: a 2.6 m hunched giant (head low and forward, axe resting front-right).
	var charge := action(u) == 2
	match name:
		"furnace":
			return fd * 22.0 - side * 14.0 + Vector2(0, -128)
		"chest":
			return fd * 18.0 + Vector2(0, -135)
		"eyes", "head":
			return fd * 38.0 + Vector2(0, -170)
		"hand_R":
			return fd * 34.0 + side * 52.0 + Vector2(0, -92)
		"hand_L", "chain_L":
			return fd * 30.0 - side * 50.0 + Vector2(0, -88)
		"chain_R":
			return fd * 34.0 + side * 56.0 + Vector2(0, -70)
		"axe_head":
			return (-fd * 90.0 + side * 40.0 + Vector2(0, -20)) if charge else (fd * 78.0 + side * 58.0 + Vector2(0, -50))
		"axe_tip":
			return (-fd * 115.0 + side * 40.0 + Vector2(0, -4)) if charge else (fd * 104.0 + side * 60.0 + Vector2(0, -28))
		"axe_top":
			return fd * 70.0 + side * 60.0 + Vector2(0, -110)
		"shoulder_L":
			return -side * 56.0 + Vector2(0, -160)
		"shoulder_R":
			return side * 62.0 + Vector2(0, -166)
		"feet":
			return feet(u)
	return Vector2(0, -110)


## The sprite's feet relative to the unit point (sprite offset x size), as GFx/WynnFx do.
static func feet(u: Unit) -> Vector2:
	if u == null or u.sprite_info == null:
		return Vector2.ZERO
	return Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))


## Radius of the W heat shell around Sion's chest.
static func shell_r(u: Unit) -> float:
	if u == null:
		return 80.0
	if u.sprite == null:
		return 48.0 * float(u.stats.get("size", 1.0)) * 1.6
	return 128.0 * float(u.stats.get("size", 1.0))


## Where a victim is struck: chest height of its body.
static func hitpos(t: Unit) -> Vector2:
	if t == null:
		return Vector2.ZERO
	var h := minf(t.radius * 0.9 + 20.0, 80.0)
	return t.global_position + Vector2(0, -h - float(t.lift))


# ============================================================ draw helpers ===

## A soft ribbon along pts: half widths hw[i], alpha al[i]; core colour in the middle, edge colour outside.
## One triangle-array command.
static func ribbon(ci: CanvasItem, pts: PackedVector2Array, hw: PackedFloat32Array, al: PackedFloat32Array,
		core: Color, edge: Color, inner := 0.4) -> void:
	var n := pts.size()
	if n < 2:
		return
	var vtx := PackedVector2Array()
	var col := PackedColorArray()
	vtx.resize(n * 4)
	col.resize(n * 4)
	for i in n:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var nr := (b - a).orthogonal().normalized()
		var w := hw[i]
		var k := al[i]
		vtx[i * 4] = pts[i] + nr * w
		vtx[i * 4 + 1] = pts[i] + nr * w * inner
		vtx[i * 4 + 2] = pts[i] - nr * w * inner
		vtx[i * 4 + 3] = pts[i] - nr * w
		col[i * 4] = Color(edge, edge.a * k)
		col[i * 4 + 1] = Color(core, core.a * k)
		col[i * 4 + 2] = Color(core, core.a * k)
		col[i * 4 + 3] = Color(edge, edge.a * k)
	var idx := PackedInt32Array()
	for i in n - 1:
		for l in 3:
			var a0 := i * 4 + l
			var b0 := (i + 1) * 4 + l
			idx.append_array([a0, a0 + 1, b0, b0, a0 + 1, b0 + 1])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, vtx, col)


## A filled convex polygon as a triangle fan (no triangulation cost: chips, slabs, shards).
static func fan(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	var n := pts.size()
	if n < 3:
		return
	var idx := PackedInt32Array()
	for i in range(1, n - 1):
		idx.append_array([0, i, i + 1])
	var cols := PackedColorArray()
	cols.resize(n)
	cols.fill(col)
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)


## A ring band at radius r, width w (soft both sides, mid colour on the line). sq squashes y. One command.
static func band(ci: CanvasItem, c: Vector2, r: float, w: float, mid: Color, sq := 1.0, segs := 56,
		inner_a := 0.0, outer_a := 0.0) -> void:
	var vtx := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var r0 := maxf(r - w * 0.5, 0.0)
	var r1 := r + w * 0.5
	for i in segs + 1:
		var a := TAU * i / segs
		var d := Vector2(cos(a), sin(a) * sq)
		vtx.append(c + d * r0)
		vtx.append(c + d * r)
		vtx.append(c + d * r1)
		col.append(Color(mid, mid.a * inner_a))
		col.append(mid)
		col.append(Color(mid, mid.a * outer_a))
		if i < segs:
			var o := i * 3
			idx.append_array([o, o + 1, o + 3, o + 3, o + 1, o + 4, o + 1, o + 2, o + 4, o + 4, o + 2, o + 5])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, vtx, col)


## A wobbling closed circle outline (heat haze), sq squashes y.
static func wcircle(ci: CanvasItem, c: Vector2, r: float, sq: float, wob: float, ph: float, col: Color, w: float,
		segs := 40, lobes := 5.0) -> void:
	var pts := PackedVector2Array()
	for i in segs + 1:
		var a := TAU * i / segs
		var rr := r * (1.0 + wob * sin(a * lobes + ph) + wob * 0.5 * sin(a * (lobes + 3.0) - ph * 1.7))
		pts.append(c + Vector2(cos(a), sin(a) * sq) * rr)
	ci.draw_polyline(pts, col, w, true)


static func bez(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * u * u + b * 2.0 * u * t + c * t * t


## A jagged crack polyline from p along angle a.
static func jag(p: Vector2, a: float, length: float, steps: int, wig := 0.5, sq := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array([p])
	var cur := p
	for s in steps:
		a += randf_range(-wig, wig)
		cur += Vector2(cos(a), sin(a) * sq) * length / steps
		pts.append(cur)
	return pts


# =================================================================== layer ===

class SLayer extends Node2D:
	var world: World
	var ground: SCanvas
	var body: SCanvas
	var glow: SCanvas
	var parts: Array = []
	var t := 0.0
	var qs := {}          # caster id -> Q charge state
	var shells := {}      # caster id -> W shell state
	var charges := {}     # caster id -> R charge state
	var falls := {}       # caster id -> z_fall gutter state
	var surges := {}      # caster id -> Death Surge state
	var zombies := {}     # caster id -> zombie loop emitter state
	var projs := {}       # projectile instance id -> roar / hurl state
	var swing := {}       # caster id -> AA swing counter
	var stun_at := {}     # caster id -> layer time of the last stunning Q smash
	var leaps := {}       # caster id -> R end leap in flight (r_leap)
	var pending := {}     # caster id -> a slam this layer plays itself if the kit's r_impact does not come
	var last_impact := {} # caster id -> layer time of the last r_impact
	var peak := 0
	var cost_us := 0
	var last_us := 0
	var peak_us := 0
	var prof := [0, 0, 0, 0]   # update, ground, body, glow (us, last frame)
	var _us0 := 0
	var slabs := 0        # rock slabs alive (counted each update)
	var load_us := 0.0    # smoothed CPU of the whole layer per frame (always measured: 4 clock reads per frame)
	var _sc := {}         # socket cache: unit id -> {name: world position}, cleared every frame
	var gates: Array = [] # contact gates: FX held until Sion's sprite shows the clip's hit frame (see gate())

	func _ready() -> void:
		z_index = 2
		# The project's default canvas filter is nearest (pixel art); the generated 64 px puff/flare/flame/glow
		# textures are drawn magnified many times, so nearest made them stair-stepped (W blast rays). Linear here.
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		ground = SCanvas.new()
		ground.lay = self
		ground.which = 0
		ground.z_index = -1
		ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		(world.under_layer if world.under_layer != null else world.fx_layer).add_child(ground)
		body = SCanvas.new()
		body.lay = self
		body.which = 1
		body.z_index = 3
		body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(body)
		glow = SCanvas.new()
		glow.lay = self
		glow.which = 2
		glow.z_index = 4
		glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		glow.material = Vfx.add_material()
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()

	# ------------------------------------------------------------- records --
	## Record keys: p, v, acc, drag, z/vz/g/bounce (height), life, t, kind, layer 0 ground / 1 body / 2 glow,
	## tex, s0/s1 size, c0/cm/c1 colours, rot/av, sq (y squash), str (stretch along velocity), fu (follow unit) +
	## off, home/a/b/ctrl/sock (homing), delay, on_end. Cosmetic records (cos) are thinned above SOFT_PARTS.
	func spawn(d: Dictionary, cos := true) -> void:
		var n := parts.size()
		if cos:
			var drop := float(n - SOFT_PARTS) / float(MAX_PARTS - SOFT_PARTS) + (load_us - BUDGET_US) / 2500.0
			if drop > 0.0 and randf() < drop:
				return
		if n >= MAX_PARTS:
			parts.pop_front()
		d["t"] = -float(d.get("delay", 0.0))
		if not d.has("z"):
			d["z"] = 0.0
		parts.append(d)
		peak = maxi(peak, parts.size())

	func unit(id) -> Unit:
		var u := SionFx.unit_of(world, id)
		return u if u != null and not u.dead else null

	func any_unit(id) -> Unit:
		return SionFx.unit_of(world, id)

	## Socket position in the world, cached per unit and frame (sprite sockets are looked up many times a frame).
	func sock(u: Unit, name: String) -> Vector2:
		var c = _sc.get(u.net_id)
		if c == null:
			c = {}
			_sc[u.net_id] = c
		var p = c.get(name)
		if p == null:
			p = u.global_position + SionFx.socket_offset(u, name)
			c[name] = p
		return p

	func shake(p: Vector2, amt: float) -> void:
		if world != null and world.camera != null and amt > 0.0:
			world.shake_at(p, amt * SHAKE)

	func _process(delta: float) -> void:
		if not is_instance_valid(world):
			return
		_us0 = Time.get_ticks_usec()
		_sc.clear()
		t += delta
		var i := 0
		var ns := 0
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
			if q.get("kind") == "slab":
				ns += 1
			if q.has("fu"):
				var fu := any_unit(q.fu)
				if fu != null:
					q.p = fu.global_position + (q.get("off", Vector2.ZERO) as Vector2)
			if q.has("home"):
				_home(q)
				i += 1
				continue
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
					if b > 0.0 and q.vz < -140.0:
						q.z = 0.0
						q.vz = -q.vz * b
						q.v = v * 0.5
						q.av = float(q.get("av", 0.0)) * 0.5
					else:
						q.z = 0.0
						q.vz = 0.0
						q.v = v * 0.6
						q.av = 0.0
			q.rot = float(q.get("rot", 0.0)) + float(q.get("av", 0.0)) * delta
			i += 1
		slabs = ns
		_tick_gates()
		_update_states(delta)
		ground.queue_redraw()
		body.queue_redraw()
		glow.queue_redraw()
		prof[0] = Time.get_ticks_usec() - _us0

	## Homing records (soul wisps, sucked embers): a quadratic curve from `a` to a live socket on unit `home`
	## (or to the fixed point `b` when there is no unit).
	func _home(q: Dictionary) -> void:
		var u := any_unit(q.home)
		var b: Vector2 = q.get("b", q.p)
		if u != null and str(q.get("sock", "")) != "":
			b = sock(u, str(q.sock))
			q.b = b
		var f := clampf(float(q.t) / float(q.life), 0.0, 1.0)
		var e := f * f * (3.0 - 2.0 * f)
		var a: Vector2 = q.a
		var prev: Vector2 = q.p
		q.p = SionFx.bez(a, (a + b) * 0.5 + (q.get("ctrl", Vector2.ZERO) as Vector2), b, e)
		q.v = ((q.p as Vector2) - prev) * 60.0

	# --------------------------------------------------------- contact gates --
	## Runs fn when Sion's sprite reaches the contact ("hit") frame of a clip whose name contains `clip` (the
	## sprite clock trails the game clock by a few frames, so FX fired on the gameplay event led the swing).
	## Without a sprite, or once the clip's hit frame is shown, it runs at once; it never waits longer than
	## max_wait. More FX for the same swing (the victims' hits) join the open gate with tag `tag`.
	func gate(u: Unit, clip: String, fn: Callable, tag := "", max_wait := 0.35) -> void:
		if u == null or u.sprite == null or not u.is_visible_in_tree() or not _before_contact(u, clip):
			fn.call()
			return
		gates.append({"id": u.net_id, "clip": clip, "t0": t, "max": max_wait, "fns": [fn], "tag": tag})

	## Adds fn to the open gate of unit id with `tag`, or runs it now if there is none.
	func join(id: int, tag: String, fn: Callable) -> void:
		for g in gates:
			if int(g.id) == id and str(g.tag) == tag:
				(g.fns as Array).append(fn)
				return
		fn.call()

	func _before_contact(u: Unit, clip: String) -> bool:
		var sc = u.shown_clip
		if not (sc is Dictionary):
			return false
		if not str(sc.get("name", "")).contains(clip):
			return true   # the clip has not started on screen yet
		var hit := int(sc.get("hit", -1))
		return hit >= 0 and u.sprite.frame < hit

	func _tick_gates() -> void:
		var i := 0
		while i < gates.size():
			var g: Dictionary = gates[i]
			var u := any_unit(g.id)
			if u != null and t - float(g.t0) < float(g.max) and not u.dead and _before_contact(u, str(g.clip)):
				i += 1
				continue
			gates.remove_at(i)
			for fn in g.fns:
				(fn as Callable).call()

	# ------------------------------------------------------------ spawners --
	## Sparks: velocity-stretched hot lines falling. Cap n <= 20.
	func sparks(p: Vector2, dir: Vector2, n: int, speed := 520.0, spread := 1.3, z := 40.0, zom := false) -> void:
		for k in mini(n, 20):
			var a := (dir.angle() if dir != Vector2.ZERO else randf() * TAU) + randf_range(-spread, spread)
			var sp := speed * randf_range(0.45, 1.15)
			spawn({"p": p, "z": z + randf_range(-10, 10), "v": Vector2.from_angle(a) * sp, "vz": randf_range(60.0, 420.0),
				"g": 1700.0, "drag": 2.2, "life": randf_range(0.22, 0.45), "kind": "spark", "s0": randf_range(2.0, 3.4),
				"s1": 1.0, "c0": Z_CORE if zom else F_CORE, "cm": Z_BODY if zom else F_EMBER,
				"c1": Color(Z_EDGE if zom else F_EDGE, 0.0), "layer": 2})

	## Dust puffs on the ground (under units) pushed along dir, or all around if dir is zero. Cap n <= 14.
	func dust(p: Vector2, dir: Vector2, n: int, size := 70.0, speed := 160.0, life := 0.8, alpha := 0.5,
			col := DUST, lay := 0) -> void:
		for k in mini(n, 14):
			var a := dir.angle() + randf_range(-0.9, 0.9) if dir != Vector2.ZERO else randf() * TAU
			var v := Vector2.from_angle(a) * speed * randf_range(0.4, 1.0)
			v.y *= SQ
			spawn({"p": p + Vector2(randf_range(-12, 12), randf_range(-7, 7)), "v": v, "drag": 3.0, "acc": Vector2(0, -18),
				"life": life * randf_range(0.75, 1.2), "tex": SionFx.tex("puff"), "s0": size * randf_range(0.4, 0.6),
				"s1": size * randf_range(1.1, 1.5), "c0": Color(col, 0.0), "cm": Color(col, alpha), "c1": Color(col, 0.0),
				"rot": randf() * TAU, "av": randf_range(-1.0, 1.0), "sq": 0.8, "layer": lay})

	## Charcoal smoke rising from p (body layer, low alpha so it never hides anyone). Cap n <= 10.
	func smoke(p: Vector2, n: int, size := 46.0, rise := 70.0, life := 1.1, alpha := 0.38, col := SMOKE) -> void:
		for k in mini(n, 10):
			spawn({"p": p + Vector2(randf_range(-10, 10), randf_range(-6, 4)), "v": Vector2(randf_range(-22, 22), -rise * randf_range(0.6, 1.2)),
				"drag": 0.8, "life": life * randf_range(0.8, 1.2), "tex": SionFx.tex("puff"), "s0": size * 0.45,
				"s1": size * randf_range(1.2, 1.7), "c0": Color(col, 0.0), "cm": Color(col, alpha), "c1": Color(col, 0.0),
				"rot": randf() * TAU, "av": randf_range(-0.8, 0.8), "layer": 1})

	## Rock chips thrown up, bouncing once, with a ground shadow. Cap n <= 16.
	func chips(p: Vector2, n: int, up := 420.0, out := 220.0, col := ROCK, size := 1.0) -> void:
		for k in mini(n, 16):
			var a := randf() * TAU
			var v := Vector2.from_angle(a) * out * randf_range(0.3, 1.0)
			v.y *= SQ
			spawn({"p": p + Vector2(randf_range(-12, 12), randf_range(-6, 6)), "v": v, "vz": up * randf_range(0.5, 1.15),
				"g": GRAV, "bounce": 0.3, "life": randf_range(0.45, 0.6), "kind": "chip", "s0": randf_range(3.5, 8.0) * size,
				"rot": randf() * TAU, "av": randf_range(-14.0, 14.0), "c0": col.lightened(randf_range(0.0, 0.25)),
				"fade": 0.75, "layer": 1, "shadow": true})

	## A rock chunk bursting out of the ground: flies on an arc (out = ground velocity), tumbles, lands, gone by
	## 0.6 s; shaded faces (lit top-left, dark side), a ground shadow, an ember-lit underside while hot.
	func slab(p: Vector2, size: float, up: float, delay: float, hot := 1.0, out := Vector2.ZERO) -> void:
		if slabs >= MAX_SLABS or (load_us > BUDGET_US and randf() < (load_us - BUDGET_US) / 3000.0):
			chips(p, 2, up, 120.0)
			return
		slabs += 1
		var pts := PackedVector2Array()
		var nv := randi_range(4, 6)
		for i in nv:
			var a := i * TAU / nv + randf_range(-0.3, 0.3)
			pts.append(Vector2(cos(a) * randf_range(0.7, 1.0), sin(a) * randf_range(0.45, 0.75)) * size)
		var v := out + Vector2(randf_range(-50, 50), randf_range(-25, 25))
		spawn({"p": p, "v": v, "vz": up, "g": 2100.0, "bounce": 0.2, "life": randf_range(0.5, 0.6), "kind": "slab",
			"pts": pts, "s0": size, "rot": randf_range(-0.4, 0.4), "av": randf_range(-7.0, 7.0), "hot": hot,
			"delay": delay, "layer": 1, "shadow": true}, false)

	## Flame tongues rising/streaming (glow layer). zom = the zombie palette. Cap n <= 12.
	func flames(p: Vector2, v0: Vector2, n: int, size := 34.0, life := 0.45, spread := 70.0, zom := false,
			delay := 0.0) -> void:
		for k in mini(n, 12):
			var v := v0 + Vector2(randf_range(-spread, spread), randf_range(-spread, spread) * 0.5)
			spawn({"p": p + Vector2(randf_range(-8, 8), randf_range(-5, 5)), "v": v, "drag": 1.6, "acc": Vector2(0, -120),
				"life": life * randf_range(0.7, 1.2), "tex": SionFx.tex("flame"), "s0": size * randf_range(0.7, 1.1),
				"s1": size * 0.35, "str": 1.0, "c0": Z_CORE if zom else F_CORE.lerp(F_BODY, 0.4), "cm": Z_BODY if zom else F_EMBER,
				"c1": Color(Z_EDGE if zom else F_EDGE, 0.0), "layer": 2, "delay": delay})

	## Embers floating up with a flicker (glow layer). Cap n <= 16.
	func embers(p: Vector2, n: int, spread := 40.0, up := 90.0, life := 0.9, zom := false, out := 60.0) -> void:
		for k in mini(n, 16):
			var a := randf() * TAU
			spawn({"p": p + Vector2(randf_range(-spread, spread), randf_range(-spread, spread) * 0.6),
				"v": Vector2.from_angle(a) * out * randf_range(0.2, 1.0) + Vector2(0, -up * randf_range(0.5, 1.3)),
				"drag": 1.2, "acc": Vector2(randf_range(-20, 20), -30), "life": life * randf_range(0.6, 1.3), "kind": "ember",
				"s0": randf_range(2.0, 3.6), "c0": Z_CORE if zom else F_CORE, "cm": Z_WISP if zom else F_EMBER,
				"c1": Color(Z_EDGE if zom else F_EDGE, 0.0), "ph": randf() * TAU, "layer": 2})

	func flare(p: Vector2, size: float, col: Color, life := 0.16, rot := 0.0, delay := 0.0) -> void:
		spawn({"p": p, "life": life, "tex": SionFx.tex("flare"), "s0": size, "s1": size * 0.35, "rot": rot, "c0": col,
			"c1": Color(col, 0.0), "layer": 2, "delay": delay}, false)
		spawn({"p": p, "life": life * 1.4, "tex": SionFx.tex("glow"), "s0": size * 1.3, "s1": size * 0.6,
			"c0": Color(col, 0.55), "c1": Color(col, 0.0), "layer": 2, "delay": delay}, false)

	## A ground-hugging impact flash: the star flattened onto the ground plane (no vertical streak) + a flat glow.
	func gflash(p: Vector2, size: float, col: Color, life := 0.18, delay := 0.0) -> void:
		spawn({"p": p, "life": life, "tex": SionFx.tex("flare"), "s0": size, "s1": size * 0.5, "sq": 0.28, "c0": col,
			"c1": Color(col, 0.0), "layer": 2, "delay": delay}, false)
		spawn({"p": p, "life": life * 1.5, "tex": SionFx.tex("glow"), "s0": size * 1.1, "s1": size * 0.7, "sq": 0.42,
			"c0": Color(col, 0.6), "c1": Color(col, 0.0), "layer": 2, "delay": delay}, false)

	## A soft glow disc (glow layer), squashed for the ground.
	func bloom(p: Vector2, s0: float, s1: float, col: Color, life: float, sq := 1.0, delay := 0.0) -> void:
		spawn({"p": p, "life": life, "tex": SionFx.tex("glow"), "s0": s0, "s1": s1, "c0": col, "c1": Color(col, 0.0),
			"sq": sq, "layer": 2, "delay": delay}, false)

	## Ring r0 -> r1 (ease out). sq = 1 for gameplay-true radii. lay 0 ground / 2 glow. soft = a wide soft band.
	func ring(p: Vector2, r0: float, r1: float, life: float, col: Color, width := 6.0, lay := 0, sq := 1.0,
			delay := 0.0, soft := false) -> void:
		spawn({"p": p, "life": life, "kind": "band" if soft else "ring", "r0": r0, "r1": r1, "w": width, "c0": col,
			"c1": Color(col, 0.0), "layer": lay, "sq": sq, "delay": delay}, false)

	## A ground crack star (dark groove + hot core while `hot`).
	func crack(p: Vector2, size: float, life := 1.4, hot := 1.0, zom := false, nb := 6) -> void:
		var br: Array = []
		for i in nb:
			var a := i * TAU / nb + randf_range(-0.35, 0.35)
			br.append(SionFx.jag(Vector2.ZERO, a, size * randf_range(0.55, 1.0), 4, 0.45, SQ))
		spawn({"p": p, "life": life, "kind": "crack", "br": br, "hot": hot, "zom": zom, "layer": 0}, false)

	## Distortion arc (roar sound wave): arc around p facing angle `a`, half span `half`, radius r0 -> r1.
	func arcwave(p: Vector2, a: float, half: float, r0: float, r1: float, life: float, w := 5.0, delay := 0.0,
			zom := false) -> void:
		spawn({"p": p, "life": life, "kind": "arcw", "a": a, "half": half, "r0": r0, "r1": r1, "w": w, "delay": delay,
			"zom": zom, "layer": 1}, false)

	## Weapon trail along pts (two passes: steel/red body on the body canvas, ember/red rim on the glow canvas).
	## past = the swing has just happened (played at the contact frame): the whole arc is there almost at once and
	## only the tail retracts toward the contact point.
	func smear(pts: PackedVector2Array, w: float, life: float, zom: bool, heavy := false, past := false) -> void:
		var hs := 0.07 if past else 0.22
		spawn({"p": pts[0], "life": life, "kind": "smear", "pts": pts, "w": w, "zom": zom, "heavy": heavy, "hs": hs,
			"layer": 1}, false)
		spawn({"p": pts[0], "life": life * 1.15, "kind": "smear", "pts": pts, "w": w * (1.15 if past else 1.6), "zom": zom,
			"heavy": heavy, "hs": hs, "rim": true, "layer": 2}, false)

	## A homing wisp from `a` into a socket of unit `home` (or to the point `to`).
	func wisp(a: Vector2, home: int, life: float, size: float, zom: bool, ctrl: Vector2, on_end = null,
			sockname := "furnace", delay := 0.0, small := false, to = null) -> void:
		var d := {"p": a, "a": a, "home": home, "sock": sockname, "life": life, "kind": "wisp", "s0": size,
			"zom": zom, "ctrl": ctrl, "layer": 2, "delay": delay, "small": small}
		if to is Vector2:
			d.b = to
		if on_end is Callable:
			d.on_end = on_end
		spawn(d, small)

	# --------------------------------------------------------------- events --
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var id := int(d.get("c", -1))
		var u := unit(id)
		if k in ["z_fall", "z_crumble", "death"]:
			u = any_unit(id)   # dead by then
		if u != null and not u.is_visible_in_tree() and k != "hit" and k != "death":
			return   # hidden from this client (fog): don't give him away
		match k:
			"hit": _hit(u, d)
			"q_charge": _q_charge(u, d)
			"q_ready": _q_ready(u, d)
			"q_cancel": _q_cancel(u, d)
			"q_smash": _q_smash(u, d)
			"w_on": _w_on(u, d)
			"w_break": _w_break(u, id)
			"w_boom":
				if u != null:
					shells.erase(u.net_id)
				gate(u, "cast_w_recast", func() -> void: _w_boom(unit(id), d), "w", 0.25)
			"w_stack": _w_stack(u, d)
			"e_roar": gate(u, "cast_e", func() -> void: _e_roar(unit(id), d), "e", 0.2)
			"e_hurl": _e_hurl(u, d)
			"r_start": _r_start(u, d)
			"r_full": _r_full(u, d)
			"r_impact":
				last_impact[id] = t
				pending.erase(id)
				gate(u, "cast_r_recast", func() -> void: _r_impact(unit(id), d), "r", 0.25)
			"r_leap": _r_leap(u, d)
			"r_wall": _r_wall(u, d)
			"z_fall": _z_fall(u, d)
			"z_rise": _z_rise(u, d)
			"z_surge": _z_surge(u, d)
			"z_crumble": _z_crumble(u, d)
			"death": _death(u, d)
			"spawn": _spawn(u, d)

	# ----------------------------------------------------------------- hits --
	func _hit(u: Unit, d: Dictionary) -> void:
		var v := any_unit(d.get("u", -1))
		if v == null:
			return
		if not v.is_visible_in_tree() and (u == null or not u.is_visible_in_tree()):
			return
		var crit := bool(d.get("crit", false))
		var champ := bool(d.get("champ", false)) or bool(d.get("big", false))
		var dir := Vector2.from_angle(float(d.get("a", 0.0)))
		if u != null and u.global_position.distance_squared_to(v.global_position) > 4.0:
			dir = u.global_position.direction_to(v.global_position)
		var src := str(d.get("s", ""))
		if not src in ["aa", "q", "w", "e", "r"]:
			return
		# ids, not objects: a victim (or Sion) may be freed before the gate opens
		var uid := u.net_id if u != null else -1
		var vid := v.net_id
		var call := func() -> void:
			var vv := any_unit(vid)
			if vv == null:
				return
			var uu := any_unit(uid)
			match src:
				"aa": _aa_hit(uu, vv, dir, crit, champ)
				"q": _q_hit(uu, vv, dir, champ)
				"w": _w_hit(vv, dir, champ)
				"e": _e_hit(vv, dir, champ)
				"r": _r_hit(vv, dir, champ)
		# AA impacts wait for the attack clip's contact frame; ability hits join their cast's open gate
		if src == "aa":
			gate(u, "attack", call, "aa", 0.3)
		elif u != null:
			join(u.net_id, src, call)
		else:
			call.call()

	# --- AA. Alive: alternating heavy cleave (horizontal arc) / overhead chop (vertical arc into the target), steel
	# body + ember rim, impact flare + sparks + dust. Zombie: fast red hacks across the target, red sparks, a
	# lifesteal wisp back into the furnace. Records: alive ~4 + 2 + 12 + 3 (+ chop crack 1 + 4 chips); zombie ~4+2+10+1.
	func _aa_hit(u: Unit, v: Unit, dir: Vector2, crit: bool, champ: bool) -> void:
		var hp := SionFx.hitpos(v)
		var zombie := u != null and SionFx.form(u) == 2
		var n := int(swing.get(u.net_id if u != null else 0, 0))
		if u != null:
			swing[u.net_id] = n + 1
		if zombie:
			var sd := 1.0 if n % 2 == 0 else -1.0
			var a0 := dir.angle() + PI * 0.5 * sd
			var pts := PackedVector2Array()
			for i in 14:
				var s := i / 13.0
				var a := a0 - sd * (0.4 + 2.3 * s)
				pts.append(hp + Vector2(cos(a), sin(a) * 0.55) * (80.0 + 14.0 * sin(s * PI)) + dir * (s - 0.5) * 40.0)
			smear(pts, 24.0 if not crit else 30.0, 0.22, true, false, true)
			flare(hp, 70.0 if champ else 52.0, Z_CORE, 0.12, randf() * 0.6)
			sparks(v.global_position, dir, 10 if champ else 7, 440.0, 1.0, hp.y * -1.0 + v.global_position.y, true)
			if u != null:
				wisp(hp, u.net_id, 0.42, 22.0 if champ else 15.0, true, Vector2(0, -70) + dir.orthogonal() * 30.0 * sd,
					func(q: Dictionary) -> void: _absorb(q, true), "furnace", 0.06)
			return
		if u == null:
			flare(hp, 70.0, F_CORE, 0.14)
			return
		var o := u.global_position
		var fd := dir
		var side := fd.orthogonal()
		var dist := o.distance_to(v.global_position)
		var chop := n % 2 == 1
		var pts := PackedVector2Array()
		var hgt := 40.0 if u.sprite == null else 95.0
		if chop:
			var a := o - fd * 20.0 + side * 18.0 + Vector2(0, -(hgt + 120.0))
			var b := v.global_position + Vector2(0, -12)
			var ctrl := o + fd * dist * 0.55 + Vector2(0, -(hgt + 190.0))
			for i in 18:
				pts.append(SionFx.bez(a, ctrl, b, i / 17.0))
		else:
			var rr := clampf(dist * 0.9, 120.0, 210.0)
			var sweep := deg_to_rad(165.0 if crit else 140.0)
			var am := fd.angle()
			var c := o + Vector2(0, -hgt * 0.6)
			for i in 18:
				var a := am + sweep * (0.5 - i / 17.0)
				pts.append(c + Vector2(cos(a), sin(a) * SQ) * rr)
		smear(pts, 40.0 if crit else 32.0, 0.28 if chop else 0.26, false, chop, true)
		flare(hp, (120.0 if crit else 86.0) * (1.15 if champ else 1.0), F_CORE, 0.14, randf() * 0.6)
		sparks(v.global_position, fd, 14 if crit else (11 if champ else 8), 540.0, 1.1, hp.y * -1.0 + v.global_position.y)
		dust(v.global_position, fd, 3, 64.0, 150.0, 0.6, 0.45)
		if chop:
			crack(v.global_position + fd * 6.0, 46.0, 0.9, 0.6)
			chips(v.global_position, 4, 330.0, 160.0)

	func _absorb(q: Dictionary, zom: bool) -> void:
		var p: Vector2 = q.p
		flare(p, 46.0 if zom else 56.0, Z_CORE if zom else F_CORE, 0.14)
		bloom(p, 50.0, 90.0, Color(Z_BODY if zom else F_BODY, 0.45), 0.3)

	# ------------------------------------------------------------------- Q --
	## Charge: the telegraph itself is drawn from the synced state (sion.action == 1, sion.elapsed) in the
	## _states_* passes, so a client that only now sees him still draws the right step. The event adds the furnace
	## flare and remembers the locked direction.
	func _q_charge(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var st := _q_state(u)
		st.dir = (d.get("dir", st.dir) as Vector2).normalized()
		flare(sock(u, "furnace"), 70.0, F_BODY, 0.2)
		smoke(sock(u, "furnace"), 2, 40.0)

	## The Q charge state of u (made on demand from the synced state).
	func _q_state(u: Unit) -> Dictionary:
		var st = qs.get(u.net_id)
		if st is Dictionary:
			return st
		st = {"t0": t - SionFx.elapsed(u), "born": t, "dir": Vector2.from_angle(u.face_angle), "ready": -1.0, "step": -1,
			"step_t": -9.0, "show": 0.0, "acc": 0.0}
		qs[u.net_id] = st
		return st

	## Seconds of charge as the clients know it: the synced sion.elapsed (harness: SionFx.debug_held).
	func q_held(u: Unit, st: Dictionary) -> float:
		if SionFx.debug_held >= 0.0:
			return SionFx.debug_held
		if SionFx.kit(u) != null and SionFx.action(u) == 1:
			return clampf(SionFx.elapsed(u), 0.0, Q_TIME)
		return clampf(t - float(st.t0), 0.0, Q_TIME)

	func _q_ready(u: Unit, _d: Dictionary) -> void:
		if u == null:
			return
		var st := _q_state(u)
		if float(st.ready) >= 0.0:
			return
		st.ready = t
		var f := sock(u, "furnace")
		flare(f, 150.0, F_CORE, 0.22)
		bloom(f, 90.0, 240.0, Color(F_BODY, 0.6), 0.35)
		flare(sock(u, "axe_head"), 120.0, F_CORE, 0.2)
		embers(f, 12, 20.0, 160.0, 0.7, false, 220.0)
		shake(u.global_position, 1.0)

	func _q_cancel(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var st = qs.get(u.net_id)
		qs.erase(u.net_id)
		var f := sock(u, "furnace")
		smoke(f, 5, 52.0, 80.0, 1.2, 0.45)
		sparks(f, Vector2.ZERO, 5, 200.0, PI, 10.0)
		if st is Dictionary and SionFx.seen_a(world, u) > 0.0:
			var z := SionFx.q_zone(float(st.get("held", 0.0)))
			spawn({"p": u.global_position, "life": 0.3, "kind": "qzone", "dir": d.get("dir", st.dir), "zn": z, "a": 0.5,
				"hot": false, "layer": 0}, false)

	## Release. The damage lands now, but everything waits for the contact frame of the release clip (gate()):
	## below 1 s a horizontal flail (an axe sweep across the front, +-60 deg around the aim at axe height, dust thrown
	## sideways, a small red burst at the far end); from 1 s the overhead slam (a ground-hugging flash and a dust
	## ring where the axe head lands, the ground cracks from there along the area with red soul energy in the
	## cracks, a front of rock chunks races outward from the axe head, dust rolls off the far end, victims launched).
	## The hit area itself flashes for a moment at the exact zone of this release.
	func _q_smash(u: Unit, d: Dictionary) -> void:
		var id := u.net_id if u != null else int(d.get("c", -1))
		qs.erase(id)
		var held := float(d.get("held", 0.0))
		if bool(d.get("stun", held >= 1.0)):
			stun_at[id] = t
		var clip := str(d.get("clip", ""))
		if clip == "":
			clip = "cast_q_recast"
		# Looks review r2: the telegraph must not blink out between the release and the contact frame.
		if u != null and SionFx.seen_a(world, u) > 0.0:
			spawn({"p": d.get("p", u.global_position), "life": 0.22, "kind": "qzone", "dir": d.get("dir", Vector2.RIGHT),
				"zn": SionFx.q_zone(held), "a": 0.7, "hot": held >= 1.0, "layer": 0}, false)
		gate(u, clip, func() -> void: _q_contact(unit(id), d), "q", 0.4)

	func _q_contact(u: Unit, d: Dictionary) -> void:
		var o: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		var dir: Vector2 = (d.get("dir", Vector2.RIGHT) as Vector2).normalized()
		var held := float(d.get("held", 0.0))
		var z := SionFx.q_zone(held)
		var fr := clampf(float(d.get("frac", held / Q_TIME)), 0.0, 1.0)
		var stun := bool(d.get("stun", held >= 1.0))
		var back: float = z.back
		var r1: float = z.outer
		var side := dir.orthogonal()
		var hgt := 40.0 if u == null or u.sprite == null else 95.0
		# where the axe head is on the contact frame, projected onto the ground in front of him
		var d0 := 110.0
		var lat := 0.0
		if u != null:
			var ax := sock(u, "axe_head") - o
			d0 = clampf(ax.dot(dir), 60.0, 240.0)
			lat = clampf(ax.dot(side), -50.0, 50.0)
		var ip := o + dir * d0 + side * lat
		spawn({"p": o, "life": 0.55 if stun else 0.32, "kind": "qzone", "dir": dir, "zn": z, "a": 1.0, "hot": stun,
			"layer": 0}, false)
		spawn({"p": o, "life": 0.4 if stun else 0.25, "kind": "qzone", "dir": dir, "zn": z, "a": 1.0, "hot": stun,
			"layer": 2}, false)
		if not stun:
			# flail: the axe sweeps across the front at axe height (+-60 deg around the aim), dust thrown sideways
			var sd := 1.0 if randf() < 0.5 else -1.0
			var pts := PackedVector2Array()
			var c := o + dir * 40.0 + Vector2(0, -hgt * 0.55)
			for i in 20:
				var a := dir.angle() + sd * deg_to_rad(60.0) * (1.0 - 2.0 * i / 19.0)
				pts.append(c + Vector2(cos(a) * 230.0, sin(a) * 230.0 * SQ))
			smear(pts, 34.0, 0.3, false, true, true)
			for i in 4:
				var rr := lerpf(back + 60.0, r1 - 40.0, (i + 0.5) / 4.0)
				dust(SionFx.q_at(o, dir, z, rr, randf_range(-0.5, 0.5)), -side * sd, 2, 64.0, 220.0, 0.55, 0.3 + 0.12 * fr)
			# the small red burst at the far end (League: "a particle at the far end")
			var far := SionFx.q_at(o, dir, z, r1 - 34.0, 0.0)
			gflash(far, 130.0, F_BODY, 0.22)
			sparks(far, dir, 10, 380.0, 1.2, 16.0)
			embers(far, 6, 22.0, 120.0, 0.6, false, 120.0)
			dust(far, dir, 3, 60.0, 120.0, 0.6, 0.35)
			shake(o, 1.2 + 1.6 * fr)
			return
		var s := 0.6 + 0.4 * fr
		# the axe lands: a ground-hugging flash, a ring of dust rolling out from the axe head, chips
		gflash(ip, 230.0 + 120.0 * fr, F_CORE, 0.2)
		bloom(ip, 120.0, 300.0 * s, Color(F_BODY, 0.5), 0.35, 0.4)
		ring(ip, 30.0, 150.0 + 60.0 * fr, 0.5, Color(DUST, 0.5), 34.0, 0, SQ, 0.0, true)
		for k in 12:
			var a := k * TAU / 12.0 + randf_range(-0.2, 0.2)
			var dv := Vector2(cos(a), sin(a) * SQ)
			spawn({"p": ip + dv * 30.0, "v": dv * randf_range(240, 380), "drag": 3.4, "acc": Vector2(0, -16),
				"life": randf_range(0.6, 0.85), "tex": SionFx.tex("puff"), "s0": 40.0, "s1": randf_range(90.0, 130.0),
				"c0": Color(DUST, 0.0), "cm": Color(DUST, 0.5), "c1": Color(DUST, 0.0), "rot": randf() * TAU, "sq": 0.7,
				"layer": 0})
		chips(ip, 8, 460.0, 220.0)
		smoke(ip, 2, 70.0, 60.0, 1.0, 0.26)
		# the crack network: main cracks from the axe head out to the far arc inside the cone, plus branches
		var rs0 := back + d0
		var cracks: Array = []
		for m in 5:
			var lat0 := lerpf(-0.35, 0.35, m / 4.0) + randf_range(-0.05, 0.05)
			var lat1 := lerpf(-0.85, 0.85, m / 4.0) + randf_range(-0.1, 0.1)
			var pts := PackedVector2Array([ip])
			var ss := PackedFloat32Array([rs0 - back])
			var rr := rs0 + randf_range(20.0, 40.0)
			var wob := 0.0
			while rr < r1 - 12.0:
				var k := (rr - rs0) / maxf(r1 - rs0, 1.0)
				wob = clampf(wob + randf_range(-0.12, 0.12), -0.15, 0.15)
				var l := clampf(lerpf(lat0 * 0.3, lat1, k) + wob, -0.94, 0.94)
				pts.append(SionFx.q_at(o, dir, z, rr, l))
				ss.append(rr - back)
				rr += randf_range(36.0, 54.0)
			cracks.append({"pts": pts, "s": ss, "w": 1.4 if m % 2 == 0 else 1.0})
			if pts.size() >= 6 and m % 2 == 0:
				var at := randi_range(2, pts.size() - 3)
				var bp := PackedVector2Array([pts[at]])
				var bs := PackedFloat32Array([ss[at]])
				var lb := 0.0
				var rb: float = ss[at] + back
				var sgn := 1.0 if randf() < 0.5 else -1.0
				for st2 in 3:
					rb += randf_range(24.0, 36.0)
					lb += sgn * randf_range(0.15, 0.28)
					var base_l := (pts[at] - (o - dir * back)).angle() - dir.angle()
					var l2 := clampf(base_l / float(z.half_angle) + lb, -0.95, 0.95)
					if rb > r1 - 10.0:
						break
					bp.append(SionFx.q_at(o, dir, z, rb, l2))
					bs.append(rb - back)
				if bp.size() > 1:
					cracks.append({"pts": bp, "s": bs, "w": 0.6})
		for lay_i in [0, 2]:
			spawn({"p": o, "life": 1.3 + 0.6 * fr, "kind": "qcracks", "cracks": cracks, "front": r1 - back, "heat": 1.0,
				"grow": true, "g0": d0, "layer": lay_i}, false)
		spawn({"p": o, "life": 1.4 + 0.5 * fr, "kind": "qscorch", "dir": dir, "zn": z, "a": 0.14 + 0.14 * fr, "layer": 0}, false)
		crack(ip, 60.0 + 40.0 * fr, 1.4, 1.0)
		spawn({"p": o, "life": 0.42, "kind": "qfront", "dir": dir, "zn": z, "a": 1.0, "r0": rs0, "layer": 2}, false)
		# the eruption: rows of rock chunks, red fire through the cracks, dust, racing out from the axe head
		var rows := 6 + int(4 * fr)
		for i in rows:
			var rr := lerpf(rs0 + 50.0, r1 - 30.0, (i + 0.5) / rows)
			var dl := (rr - rs0) / SMASH_WAVE
			var nsl := 1 if (i % 2 == 0 or fr > 0.6) else 0
			for j in nsl:
				var l := randf_range(-0.75, 0.75)
				var out := (side * signf(l) * randf_range(90.0, 170.0) + dir * randf_range(40.0, 120.0)) * Vector2(1.0, SQ)
				slab(SionFx.q_at(o, dir, z, rr + randf_range(-16, 16), l), randf_range(16.0, 24.0) * (0.85 + 0.3 * fr),
					randf_range(380.0, 520.0) * (0.8 + 0.25 * fr), dl, 1.0, out)
			flames(SionFx.q_at(o, dir, z, rr, randf_range(-0.7, 0.7)), Vector2(0, -260.0 * s), 2 + int(2 * fr),
				50.0 * s, 0.5, 90.0, false, dl)
			spawn({"p": SionFx.q_at(o, dir, z, rr, 0.0), "life": 0.9 * randf_range(0.8, 1.2), "tex": SionFx.tex("puff"),
				"s0": 60.0, "s1": 150.0 * s, "c0": Color(DUST_MID, 0.0), "cm": Color(DUST_MID, 0.55), "c1": Color(DUST_MID, 0.0),
				"v": dir * 120.0, "drag": 2.5, "rot": randf() * TAU, "sq": 0.75, "layer": 0, "delay": dl})
			if i % 2 == 0:
				embers(SionFx.q_at(o, dir, z, rr, 0.0), 3, 50.0, 140.0, 0.9)
		# the dust wave rolls off the far arc
		for j in 4:
			var l := lerpf(-0.9, 0.9, j / 3.0)
			var at := SionFx.q_at(o, dir, z, r1 - 30.0, l)
			spawn({"p": at, "v": (dir * 170.0 + side * l * 60.0) * Vector2(1, SQ), "drag": 2.0, "life": 1.0,
				"tex": SionFx.tex("puff"), "s0": 70.0, "s1": 150.0 * s, "c0": Color(DUST_MID, 0.0), "cm": Color(DUST_MID, 0.55),
				"c1": Color(DUST_MID, 0.0), "rot": randf() * TAU, "sq": 0.75, "layer": 0, "delay": (r1 - rs0) / SMASH_WAVE})
		shake(o, 4.0 + 6.0 * fr)

	func _q_hit(u: Unit, v: Unit, dir: Vector2, champ: bool) -> void:
		var hp := SionFx.hitpos(v)
		var id := u.net_id if u != null else -1
		var stun := t - float(stun_at.get(id, -99.0)) < 0.6
		var dl := 0.0
		if u != null:
			dl = clampf(maxf(u.global_position.distance_to(v.global_position) - 120.0, 0.0) / SMASH_WAVE, 0.0, 0.3)
		flare(hp, 70.0 if champ else 52.0, F_CORE if stun else F_BODY, 0.14, randf() * 0.6, dl)
		gflash(v.global_position, 110.0 if champ else 80.0, F_BODY, 0.18, dl)
		sparks(v.global_position, dir, 10 if champ else 6, 480.0, 1.2, 50.0)
		if stun:
			# launched: a column of debris and dust shoots up with the victim, a red streak marks the lift
			for k in 6:
				spawn({"p": v.global_position + Vector2(randf_range(-20, 20), randf_range(-8, 8)), "v": Vector2(randf_range(-50, 50), 0),
					"vz": randf_range(520.0, 820.0), "g": 1700.0, "bounce": 0.25, "life": 1.0, "kind": "chip",
					"s0": randf_range(5.0, 10.0), "rot": randf() * TAU, "av": randf_range(-10, 10), "c0": ROCK.lightened(randf() * 0.2),
					"fade": 0.75, "layer": 1, "shadow": true, "delay": dl})
			dust(v.global_position, Vector2.ZERO, 5, 70.0, 150.0, 0.6, 0.45, DUST, 0)
		else:
			dust(v.global_position, dir, 2, 60.0, 120.0, 0.6, 0.4)

	# ------------------------------------------------------------------- W --
	func _w_on(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var amount := maxf(float(d.get("amount", 0.0)), maxf(float(u.shield), 1.0))
		var cracks: Array = []
		for i in 8:
			# cracks in shell space (unit circle), each a short jagged line from a point on the front
			var a := randf_range(-PI, PI)
			var r := randf_range(0.35, 0.85)
			var p := Vector2(cos(a), sin(a)) * r
			cracks.append(SionFx.jag(p, a + randf_range(-0.8, 0.8), randf_range(0.25, 0.45), 3, 0.7))
		shells[u.net_id] = {"t0": t, "amount": amount, "dur": float(d.get("dur", 6.0)), "ready_in": float(d.get("ready_in", 3.0)),
			"ready": false, "cracks": cracks, "shown": 0, "low": 0.0}
		var c := sock(u, "chest")
		var R := SionFx.shell_r(u)
		bloom(sock(u, "furnace"), 40.0, 150.0, Color(W_RIM, 0.8), 0.2)
		bloom(c, R * 0.8, R * 2.4, Color(W_HAZE, 0.6), 0.35)
		embers(c, 10, R * 0.6, 120.0, 0.9, false, 140.0)
		flames(sock(u, "furnace"), Vector2(0, -160), 5, 34.0, 0.4, 80.0)

	func _w_break(u: Unit, id: int) -> void:
		shells.erase(id)
		if u == null:
			return
		var c := sock(u, "chest")
		var R := SionFx.shell_r(u)
		for k in 16:
			var a := randf() * TAU
			var p := c + Vector2(cos(a), sin(a)) * R
			spawn({"p": p, "v": Vector2(cos(a), sin(a)) * randf_range(160, 380), "vz": randf_range(60, 260),
				"g": 900.0, "drag": 1.5, "life": randf_range(0.45, 0.75), "kind": "shard", "s0": randf_range(7.0, 13.0),
				"rot": randf() * TAU, "av": randf_range(-12, 12), "c0": F_CORE, "cm": W_RIM, "c1": Color(W_HAZE, 0.0), "layer": 2}, false)
		embers(c, 12, R * 0.7, 100.0, 0.8, false, 160.0)
		smoke(c, 4, 60.0, 60.0, 1.0, 0.32)
		bloom(c, 40.0, 160.0, Color(W_RIM, 0.7), 0.2)

	## Detonation: a fire ring racing out from the furnace to the payload radius `r` (525 = the hitbox), the inside lit,
	## shock dust at the edge, soul embers flung out, a scorch. Records ~95.
	func _w_boom(u: Unit, d: Dictionary) -> void:
		var o: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		if u != null:
			shells.erase(u.net_id)
			o = u.global_position
		var r := float(d.get("r", 525.0))
		var f := sock(u, "furnace") if u != null else o
		bloom(f, 60.0, 260.0, Color(W_RIM, 0.9), 0.22)
		bloom(f, 30.0, 110.0, Color(F_CORE, 0.8), 0.16)
		bloom(o, 200.0, r * 2.0, Color(W_HAZE, 0.45), 0.4)
		spawn({"p": o, "life": 0.62, "kind": "wblast", "r": r, "layer": 2}, false)
		spawn({"p": o, "life": 1.2, "kind": "scorch", "r": r, "a": 0.16, "layer": 0}, false)
		ring(o, r * 0.25, r, 0.2, Color(W_RIM, 0.9), 8.0, 0, 1.0)
		for k in 22:
			var a := k * TAU / 22.0 + randf_range(-0.1, 0.1)
			var dv := Vector2(cos(a), sin(a))
			var dl := 0.16 + randf_range(0.0, 0.04)
			spawn({"p": o + dv * r * 0.9, "v": dv * randf_range(40, 90), "drag": 2.4, "acc": Vector2(0, -14),
				"life": randf_range(0.7, 1.0), "tex": SionFx.tex("puff"), "s0": 46.0, "s1": randf_range(80.0, 110.0),
				"c0": Color(DUST, 0.0), "cm": Color(DUST, 0.42), "c1": Color(DUST, 0.0), "rot": randf() * TAU,
				"sq": 0.8, "layer": 0, "delay": dl})
			if k % 2 == 0:
				flames(o + dv * r * 0.92, dv * 120.0 + Vector2(0, -170), 1, 40.0, 0.45, 30.0, false, dl * 0.9)
		for k in 16:
			var a := randf() * TAU
			spawn({"p": f, "v": Vector2(cos(a), sin(a) * SQ) * randf_range(300, 620), "drag": 2.6, "acc": Vector2(0, -60),
				"life": randf_range(0.5, 0.9), "kind": "ember", "s0": randf_range(2.4, 4.0), "c0": F_CORE, "cm": F_EMBER,
				"c1": Color(F_EDGE, 0.0), "ph": randf() * TAU, "layer": 2})
		smoke(f, 4, 70.0, 90.0, 1.2, 0.3)
		shake(o, 6.0)

	func _w_hit(v: Unit, dir: Vector2, champ: bool) -> void:
		var hp := SionFx.hitpos(v)
		var dl := 0.12
		flare(hp, 96.0 if champ else 70.0, F_BODY, 0.16, 0.0, dl)
		flames(v.global_position + Vector2(0, -10), dir * 80.0 + Vector2(0, -170), 4 if champ else 3, 30.0, 0.45, 50.0, false, dl)
		embers(hp, 5, 18.0, 100.0, 0.7)

	## +4 / +15 permanent health: a soul wisp from the kill into the furnace, a "+4"/"+15" spark on arrival.
	func _w_stack(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var p: Vector2 = d.get("p", u.global_position)
		var big := bool(d.get("big", false))
		var a := p + Vector2(0, -50)
		var side := (p - u.global_position).orthogonal().normalized() * (1.0 if randf() < 0.5 else -1.0)
		var dist := p.distance_to(u.global_position)
		var amt := 15 if big else 4
		flare(a, 70.0 if big else 46.0, F_BODY, 0.18)
		wisp(a, u.net_id, clampf(0.35 + dist / 1400.0, 0.4, 0.8), 38.0 if big else 26.0, false,
			Vector2(0, -90.0 - dist * 0.15) + side * minf(dist * 0.2, 90.0),
			func(q: Dictionary) -> void: _stack_arrive(q, amt), "furnace")
		if big:
			wisp(a, u.net_id, clampf(0.45 + dist / 1400.0, 0.5, 0.9), 16.0, false, Vector2(0, -60.0) - side * minf(dist * 0.25, 110.0),
				null, "furnace", 0.05)

	func _stack_arrive(q: Dictionary, amt: int) -> void:
		var p: Vector2 = q.p
		_absorb(q, false)
		embers(p, 6 if amt > 4 else 3, 10.0, 80.0, 0.6)
		var hu := any_unit(q.home)
		var d := {"p": p + Vector2(18, -26), "v": Vector2(0, -46), "drag": 1.5, "life": 0.9, "kind": "text",
			"txt": "+%d" % amt, "s0": 17.0 if amt > 4 else 13.0, "c0": F_CORE, "cm": F_BODY, "c1": Color(F_EDGE, 0.0),
			"layer": 1}
		spawn(d, false)
		if hu != null:
			d.fu = hu.net_id
			d.off = p - hu.global_position + Vector2(18, -26)

	# ------------------------------------------------------------------- E --
	## Roar: sound-distortion arcs from the helm along `dir` + a breath of ember smoke. Records ~22.
	func _e_roar(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var dir: Vector2 = (d.get("dir", Vector2.RIGHT) as Vector2).normalized()
		var h := sock(u, "head")
		var a := dir.angle()
		for i in 3:
			arcwave(h, a, 0.62 - i * 0.05, 26.0, 240.0 + i * 25.0, 0.42, 6.0 - i, i * 0.07)
		flare(h + dir * 20.0, 90.0, F_CORE, 0.14)
		for k in 6:
			var v := (dir * randf_range(220, 380)).rotated(randf_range(-0.45, 0.45))
			spawn({"p": h + dir * 20.0, "v": v, "drag": 3.0, "acc": Vector2(0, -40), "life": randf_range(0.6, 0.9),
				"tex": SionFx.tex("puff"), "s0": 26.0, "s1": randf_range(70.0, 100.0), "c0": Color(SMOKE, 0.0),
				"cm": Color(SMOKE, 0.34), "c1": Color(SMOKE, 0.0), "rot": randf() * TAU, "layer": 1})
		embers(h + dir * 30.0, 6, 14.0, 20.0, 0.6, false, 240.0)
		dust(u.global_position + dir * 60.0, dir, 4, 70.0, 260.0, 0.6, 0.36)
		shake(u.global_position, 2.0)

	func _e_hurl(_u: Unit, d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var dir: Vector2 = (d.get("dir", Vector2.RIGHT) as Vector2).normalized()
		# the flung unit: no engine afterimages (this layer draws its smoke ribbon)
		var hu := any_unit(d.get("u", -1))
		if hu != null:
			hu.set_meta("no_afterimage_until", world.time + float(d.get("dur", 0.75)) + 0.3)
		flare(p + Vector2(0, -30), 110.0, F_CORE, 0.16)
		bloom(p, 30.0, 110.0, Color(F_EDGE, 0.5), 0.25, SQ)
		dust(p, dir, 6, 80.0, 240.0, 0.7, 0.45)
		chips(p, 6, 360.0, 200.0)
		arcwave(p - dir * 30.0, dir.angle(), 0.8, 30.0, 140.0, 0.3, 5.0)
		shake(p, 2.5)

	func _e_hit(v: Unit, dir: Vector2, champ: bool) -> void:
		var hp := SionFx.hitpos(v)
		arcwave(hp - dir * 40.0, dir.angle(), 0.9, 20.0, 90.0, 0.28, 4.0)
		dust(v.global_position, dir, 3, 60.0, 160.0, 0.6, 0.4)
		flare(hp, 60.0 if champ else 44.0, F_CORE, 0.12)
		# armor shred: a cracked dull-verdigris plate beside the victim's head for the 4 s of the shred
		for q in parts:
			if str(q.get("kind", "")) == "glyph" and int(q.get("fu", -1)) == v.net_id:
				q.t = 0.0   # refresh instead of stacking
				return
		var top := _top(v)
		spawn({"p": v.global_position + top, "fu": v.net_id, "off": top, "life": 4.0, "kind": "glyph", "layer": 1}, false)

	func _top(v: Unit) -> Vector2:
		var y := -minf(v.radius * 1.6 + 46.0, 150.0)
		if v.has_method("bar_top"):
			y = float(v.call("bar_top")) + 30.0
		return Vector2(v.radius * 0.55 + 16.0, y)

	# ------------------------------------------------------------------- R --
	func _r_start(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var dir: Vector2 = (d.get("dir", Vector2.RIGHT) as Vector2).normalized()
		charges[u.net_id] = {"t0": t, "last": u.global_position, "speed": 0.0, "full": false, "acc": 0.0, "stomp": 0.0,
			"foot": 1.0, "tip": u.global_position + SionFx.socket_offset(u, "axe_tip"), "gacc": 0.0}
		var h := sock(u, "head")
		for i in 3:
			arcwave(h, dir.angle(), 1.4, 30.0, 200.0 + 40.0 * i, 0.5, 6.0 - i * 1.5, i * 0.07)
		# looks review r2: an ember kindle at the belly furnace, not a white burst over the whole body
		flare(sock(u, "furnace"), 80.0, F_EMBER, 0.2)
		bloom(sock(u, "furnace"), 40.0, 130.0, Color(F_BODY, 0.3), 0.35, SQ)
		dust(u.global_position, Vector2.ZERO, 8, 80.0, 220.0, 0.7, 0.42)
		embers(sock(u, "furnace"), 10, 20.0, 160.0, 0.8, false, 200.0)
		shake(u.global_position, 3.0)

	func _r_full(u: Unit, _d: Dictionary) -> void:
		if u == null:
			return
		var st = charges.get(u.net_id)
		if st is Dictionary:
			st.full = true
		var f := sock(u, "furnace")
		flare(f, 200.0, F_CORE, 0.22)
		bloom(f, 100.0, 300.0, Color(F_BODY, 0.55), 0.35)
		flames(f, -Vector2.from_angle(u.face_angle) * 200.0 + Vector2(0, -180), 8, 44.0, 0.5, 80.0)
		shake(u.global_position, 2.0)

	## Impact: a bright red shockwave to exactly `stun_r` (300, knock-up + stun: that disc stays lit for a moment),
	## a thin red ring held at exactly `r` (500, slow) with a dust wave inside it, radial glowing cracks, rock slabs
	## and debris, shake by power. Records ~120 at full power.
	func _r_impact(u: Unit, d: Dictionary) -> void:
		var o: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		var id := int(d.get("c", -1))
		var power_guess := 0.0
		if charges.has(id):
			power_guess = clampf((t - float(charges[id].t0)) / 3.0, 0.0, 1.0)
		charges.erase(id)
		pending.erase(id)
		var lp = leaps.get(id)
		if lp is Dictionary:
			power_guess = float(lp.pw)
			if t - float(lp.t0) < float(lp.dur) + 0.4:
				o = d.get("p", lp.to) if d.has("p") else lp.to
		leaps.erase(id)
		last_impact[id] = t
		var dir: Vector2 = (d.get("dir", Vector2.RIGHT) as Vector2).normalized()
		var pw := clampf(float(d.get("power", power_guess)), 0.0, 1.0)
		var rs := float(d.get("stun_r", 300.0))
		var rr := float(d.get("r", 500.0))
		var s := 0.55 + 0.45 * pw
		var ip := o + dir * 50.0
		if u != null:
			ip = o + (sock(u, "axe_head") - o).limit_length(220.0)
		gflash(ip, 240.0 + 160.0 * pw, F_CORE, 0.22)
		bloom(o, 150.0, rs * 2.0, Color(F_EDGE, 0.3 + 0.2 * pw), 0.45, 0.8)
		spawn({"p": o, "life": 0.7, "kind": "rblast", "rs": rs, "r": rr, "pw": pw, "layer": 2}, false)
		spawn({"p": o, "life": 0.7, "kind": "rblast", "rs": rs, "r": rr, "pw": pw, "layer": 0}, false)
		spawn({"p": o, "life": 2.0, "kind": "scorch", "r": rs, "a": 0.22 + 0.16 * pw, "soft": true, "layer": 0}, false)
		# the ground cracks open out to the stun radius (long radial cracks with forks), no clean ring line
		var br: Array = []
		var nb := 11 + int(5 * pw)
		for i in nb:
			var a := i * TAU / nb + randf_range(-0.2, 0.2)
			var main := SionFx.jag(Vector2.ZERO, a, rs * randf_range(0.75, 1.0), 7, 0.3, SQ + 0.2)
			br.append(main)
			if i % 2 == 0:
				br.append(SionFx.jag(main[3], a + randf_range(-0.7, 0.7), rs * randf_range(0.25, 0.4), 3, 0.4, SQ + 0.2))
		spawn({"p": o, "life": 1.8, "kind": "crack", "br": br, "hot": 1.0, "w": 1.6, "layer": 0}, false)
		var ns := 6 + int(6 * pw)
		for k in ns:
			var a := k * TAU / ns + randf_range(-0.15, 0.15)
			var dv := Vector2(cos(a), sin(a))
			slab(o + dv * randf_range(0.35, 0.85) * rs, randf_range(14.0, 22.0) * s, randf_range(380.0, 560.0) * s,
				randf_range(0.0, 0.08), 1.0, dv * Vector2(1.0, SQ) * randf_range(120.0, 220.0))
		for k in 20:
			var a := k * TAU / 20.0 + randf_range(-0.1, 0.1)
			var dv := Vector2(cos(a), sin(a))
			# a dust wall rolling out from the slam to the slow radius
			spawn({"p": o + dv * rs * 0.3, "v": dv * (rr * 0.6 - rs * 0.3) * 2.4, "drag": 2.4, "acc": Vector2(0, -12),
				"life": randf_range(0.8, 1.1), "tex": SionFx.tex("puff"), "s0": 60.0, "s1": randf_range(110.0, 150.0),
				"c0": Color(DUST, 0.0), "cm": Color(DUST, 0.5), "c1": Color(DUST, 0.0), "rot": randf() * TAU,
				"sq": 0.8, "layer": 0, "delay": 0.04})
			spawn({"p": o + dv * rr * 0.86, "v": dv * randf_range(30, 70), "drag": 2.2, "acc": Vector2(0, -12),
				"life": randf_range(0.8, 1.1), "tex": SionFx.tex("puff"), "s0": 50.0, "s1": randf_range(80.0, 110.0),
				"c0": Color(DUST, 0.0), "cm": Color(DUST, 0.3), "c1": Color(DUST, 0.0), "rot": randf() * TAU,
				"sq": 0.8, "layer": 0, "delay": 0.14 + randf_range(0.0, 0.06)})
			if k % 2 == 0:
				flames(o + dv * rs * 0.9, dv * 90.0 + Vector2(0, -200), 1, 40.0 * s, 0.45, 30.0, false, 0.05)
		chips(o, 14, 600.0 * s, 300.0)
		embers(o, 14, 60.0, 180.0, 1.0, false, 260.0)
		smoke(o, 5, 90.0, 80.0, 1.3, 0.3)
		shake(o, 4.0 + 9.0 * pw)

	## R end leap (recast / channel end): Sion jumps `to` over `dur` (0.55 s) and slams there. A ground shadow runs
	## along the arc, dust kicks off at the take-off, a red streak trails him; the slam itself is r_impact (if the
	## kit does not send one within dur + 0.25 s, this layer plays it at `to` with the default radii).
	func _r_leap(u: Unit, d: Dictionary) -> void:
		var id := int(d.get("c", -1))
		var from: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		var to: Vector2 = d.get("to", from)
		var dur := maxf(float(d.get("dur", 0.55)), 0.05)
		var pw := 0.0
		if charges.has(id):
			pw = clampf((t - float(charges[id].t0)) / 3.0, 0.0, 1.0)
		leaps[id] = {"t0": t, "from": from, "to": to, "dur": dur, "pw": pw, "dir": (to - from).normalized()}
		var dv := (to - from).normalized() if to.distance_squared_to(from) > 1.0 else Vector2.RIGHT
		# take-off: the ground pushed down (a dust ring + crack), upward speed streaks off his body as he lifts
		# (the body itself rises on the engine's jump arc with its ground shadow: SionKit.leap sends "arc")
		ring(from, 20.0, 120.0, 0.4, Color(DUST, 0.45), 26.0, 0, SQ, 0.0, true)
		for k in 6:
			var x := randf_range(-60.0, 60.0)
			var y0 := randf_range(-150.0, -40.0)
			spawn({"p": from + Vector2(x, y0), "to": from + Vector2(x, y0 + randf_range(60.0, 110.0)), "life": 0.22,
				"kind": "streak", "s0": 3.0, "c0": Color(BONE, 0.55), "c1": Color(DUST, 0.0), "layer": 1, "delay": k * 0.02})
		dust(from, -dv, 7, 80.0, 220.0, 0.7, 0.45)
		chips(from, 6, 380.0, 160.0)
		crack(from, 40.0, 1.0, 0.6)
		if u != null:
			flare(sock(u, "furnace"), 120.0, F_BODY, 0.2)
			flames(sock(u, "furnace"), -dv * 200.0 + Vector2(0, -120), 5, 40.0, 0.4, 60.0)
		shake(from, 1.5)

	## R hit terrain: a slam at the wall (the kit's r_impact, or this layer's own if none comes) + crash debris
	## thrown back off the wall + Sion dazed 0.5 s (a small ring of red sparks circling over his head).
	func _r_wall(u: Unit, d: Dictionary) -> void:
		var id := int(d.get("c", -1))
		var o: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		var dir: Vector2 = (d.get("dir", Vector2.from_angle(u.face_angle) if u != null else Vector2.RIGHT) as Vector2).normalized()
		var pw := 0.0
		if charges.has(id):
			pw = clampf((t - float(charges[id].t0)) / 3.0, 0.0, 1.0)
		var wall := o + dir * 70.0
		flare(wall + Vector2(0, -60), 200.0, F_CORE, 0.18)
		for k in 14:
			var a := (-dir).angle() + randf_range(-1.2, 1.2)
			spawn({"p": wall + Vector2(randf_range(-20, 20), randf_range(-10, 10)), "v": Vector2.from_angle(a) * randf_range(160, 420) * Vector2(1, SQ),
				"z": randf_range(20.0, 120.0), "vz": randf_range(200.0, 520.0), "g": GRAV, "bounce": 0.3,
				"life": randf_range(0.8, 1.2), "kind": "chip", "s0": randf_range(5.0, 12.0), "rot": randf() * TAU,
				"av": randf_range(-14, 14), "c0": ROCK.lightened(randf() * 0.25), "fade": 0.7, "layer": 1, "shadow": true}, false)
		for k in 3:
			slab(wall + dir.orthogonal() * randf_range(-60, 60), randf_range(16.0, 24.0), randf_range(260.0, 380.0), 0.02 * k, 0.6)
		dust(wall, -dir, 8, 100.0, 260.0, 0.9, 0.5)
		smoke(wall + Vector2(0, -40), 4, 80.0, 60.0, 1.2, 0.35)
		sparks(wall + Vector2(0, -40), -dir, 12, 520.0, 1.2, 40.0)
		if u != null:
			spawn({"p": u.global_position, "fu": u.net_id, "off": SionFx.socket_offset(u, "head") + Vector2(0, -36),
				"life": 0.5, "kind": "daze", "layer": 2}, false)
		shake(o, 6.0 + 4.0 * pw)
		if t - float(last_impact.get(id, -99.0)) > 0.15:
			pending[id] = {"t": t, "d": {"c": id, "p": o, "dir": dir, "power": pw, "r": 500.0, "stun_r": 300.0}}

	func _r_hit(v: Unit, dir: Vector2, champ: bool) -> void:
		var hp := SionFx.hitpos(v)
		flare(hp, 110.0 if champ else 70.0, F_CORE, 0.15)
		sparks(v.global_position, dir, 12 if champ else 7, 520.0, 1.0, 50.0)
		dust(v.global_position, dir, 3, 70.0, 200.0, 0.6, 0.45)
		if not champ:
			chips(v.global_position, 4, 380.0, 180.0)

	# ------------------------------------------------------------- passive --
	func _z_fall(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		qs.erase(u.net_id)
		charges.erase(u.net_id)
		shells.erase(u.net_id)
		var f := sock(u, "furnace")
		# the furnace point at death: the gutter keeps going there even if the engine hides the corpse
		falls[u.net_id] = {"t0": t, "dur": float(d.get("dur", 1.5)), "f": f}
		bloom(f, 30.0, 110.0, Color(F_EMBER, 0.35), 0.25)
		# ash crumbling off the body as the furnace gutters
		var R := SionFx.shell_r(u)
		for k in 12:
			var p := u.global_position + Vector2(randf_range(-0.45, 0.45) * R, randf_range(-6.0, 4.0))
			spawn({"p": p, "z": randf_range(30.0, R * 1.1), "v": Vector2(randf_range(-40, 40), 0), "vz": randf_range(-20.0, 60.0),
				"g": 380.0, "life": randf_range(0.9, 1.4), "kind": "ash", "s0": randf_range(2.5, 4.5), "rot": randf() * TAU,
				"av": randf_range(-6, 6), "c0": F_EMBER, "cm": ASH, "c1": Color(ASH_SH, 0.0), "layer": 1, "delay": randf() * 0.5})
		sparks(f, Vector2(0, -1), 10, 300.0, 1.2, 10.0)
		smoke(f, 4, 60.0, 60.0, 1.3, 0.45)

	## The engine death puff replaced (character.json rules death_fx / kill_fx = "sfx", Unit.death_fx): d.c is
	## Sion, d.v the unit that died at d.p. A unit Sion killed: no cloud, it is struck down into a low burst of
	## dust and ash with a few dying embers. Sion's own deaths: the furnace gutter (z_fall) and the crumble
	## (z_crumble) carry the read; here only a little ash settles at his feet.
	func _death(_u: Unit, d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var rad := clampf(float(d.get("r", 30.0)), 16.0, 120.0)
		var own := int(d.get("v", -1)) == int(d.get("c", -2))
		if own:
			dust(p, Vector2.ZERO, 5, 70.0, 120.0, 0.9, 0.35, ASH, 0)
			return
		var k := clampf(rad / 40.0, 0.6, 2.0)
		dust(p, Vector2.ZERO, int(4 + 3 * k), 60.0 * k, 140.0 * k, 0.7, 0.42, DUST_MID, 0)
		for i in int(5 + 4 * k):
			var a := randf() * TAU
			spawn({"p": p + Vector2(randf_range(-rad, rad) * 0.4, randf_range(-4.0, 4.0)),
				"v": Vector2(cos(a), sin(a) * SQ) * randf_range(40, 160), "z": randf_range(10.0, rad * 1.2),
				"vz": randf_range(60.0, 220.0), "g": GRAV, "bounce": 0.2, "life": randf_range(0.45, 0.6), "kind": "chip",
				"s0": randf_range(3.0, 6.0) * k, "rot": randf() * TAU, "av": randf_range(-10, 10),
				"c0": (ASH if i % 2 else ASH_SH).lightened(randf() * 0.15), "fade": 0.5, "layer": 1, "shadow": true})
		embers(p + Vector2(0, -rad * 0.5), int(2 + 2 * k), rad * 0.4, 70.0, 0.6, false, 50.0)
		smoke(p + Vector2(0, -10), 2, 40.0 * k, 50.0, 0.8, 0.22)

	## Respawn at the fountain (rules spawn_fx = "sfx"): the furnace relights (ember bloom, embers, a little smoke
	## and dust) instead of the engine's smoke puff.
	func _spawn(u: Unit, d: Dictionary) -> void:
		var p: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		var f := sock(u, "furnace") if u != null else p + Vector2(0, -120)
		bloom(f, 40.0, 200.0, Color(F_BODY, 0.7), 0.4)
		bloom(p, 80.0, 260.0, Color(F_EDGE, 0.35), 0.5, SQ)
		embers(f, 12, 30.0, 140.0, 1.0, false, 140.0)
		flames(f, Vector2(0, -200), 5, 34.0, 0.45, 60.0)
		dust(p, Vector2.ZERO, 6, 70.0, 160.0, 0.7, 0.35)
		smoke(f, 3, 50.0, 60.0, 1.0, 0.3)

	## Rise: red soul fire bursts out of the grate, wisps and black smoke spill out. Records ~60.
	func _z_rise(u: Unit, _d: Dictionary) -> void:
		if u == null:
			return
		falls.erase(u.net_id)
		var f := sock(u, "furnace")
		var o := u.global_position
		flare(f, 230.0, Z_CORE, 0.26)
		bloom(f, 120.0, 330.0, Color(Z_BODY, 0.55), 0.5)
		bloom(o, 120.0, 420.0, Color(Z_EDGE, 0.4), 0.55, SQ)
		dust(o, Vector2.ZERO, 8, 80.0, 200.0, 0.8, 0.4, DUST, 0)
		flames(f, Vector2(0, -320), 12, 48.0, 0.6, 120.0, true)
		flames(f, Vector2(0, -200), 8, 34.0, 0.7, 160.0, true, 0.12)
		embers(f, 14, 30.0, 140.0, 1.2, true, 160.0)
		for k in 6:
			var a := randf() * TAU
			wisp(f, -1, 0.9, 22.0, true, Vector2(0, -40), null, "", randf() * 0.2, false,
				f + Vector2(cos(a) * 140.0, sin(a) * 60.0 - 120.0))
		smoke(f, 5, 64.0, 70.0, 1.3, 0.4, Z_SMOKE)
		shake(o, 4.0)

	func _z_surge(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		surges[u.net_id] = {"t0": t, "dur": float(d.get("dur", 2.5)), "acc": 0.0, "last": u.global_position}
		var o := u.global_position
		flare(sock(u, "furnace"), 140.0, Z_CORE, 0.2)
		dust(o, Vector2.ZERO, 6, 70.0, 220.0, 0.6, 0.3, DUST, 0)
		smoke(sock(u, "furnace"), 3, 50.0, 60.0, 0.9, 0.4, Z_SMOKE)
		embers(sock(u, "furnace"), 8, 20.0, 120.0, 0.8, true, 160.0)

	## Crumble: the body shatters into dark ash chunks + red sparks, the soul fire goes out in black smoke. Records ~60.
	func _z_crumble(u: Unit, _d: Dictionary) -> void:
		if u == null:
			return
		zombies.erase(u.net_id)
		surges.erase(u.net_id)
		var f := sock(u, "furnace")
		var o := u.global_position
		var R := SionFx.shell_r(u)
		for k in 22:
			var a := randf() * TAU
			var p := o + Vector2(randf_range(-R, R) * 0.5, randf_range(-6.0, 6.0))
			spawn({"p": p, "v": Vector2(cos(a), sin(a) * SQ) * randf_range(60, 260), "z": randf_range(10.0, R * 0.8),
				"vz": randf_range(80.0, 330.0), "g": GRAV, "bounce": 0.25, "life": randf_range(0.9, 1.4), "kind": "chip",
				"s0": randf_range(5.0, 11.0), "rot": randf() * TAU, "av": randf_range(-10, 10),
				"c0": (ASH if k % 3 else ASH_SH).lightened(randf() * 0.15), "fade": 0.6, "layer": 1, "shadow": true})
		flare(f, 160.0, Z_CORE, 0.2)
		bloom(f, 120.0, 260.0, Color(Z_BODY, 0.45), 0.5)
		sparks(f, Vector2.ZERO, 16, 380.0, PI, 20.0, true)
		embers(f, 10, 30.0, 110.0, 1.3, true, 120.0)
		dust(o, Vector2.ZERO, 10, 90.0, 200.0, 1.0, 0.5, ASH, 0)
		smoke(f, 6, 70.0, 70.0, 1.6, 0.4, Z_SMOKE)
		shake(o, 3.0)

	# -------------------------------------------------------------- states --
	func _update_states(delta: float) -> void:
		# Q charge, from the synced state: start (also for a client that only now sees him), steps, ready, end.
		for ch in world.champions.values():
			if is_instance_valid(ch) and not ch.dead and SionFx.kit(ch) != null and SionFx.action(ch) == 1 \
					and not qs.has(ch.net_id):
				_q_state(ch)
		for id in qs.keys():
			var u := unit(id)
			var st: Dictionary = qs[id]
			if u == null or (SionFx.action(u) != 1 and SionFx.debug_held < 0.0 and t - float(st.t0) > 0.3):
				qs.erase(id)
				continue
			var held := q_held(u, st)
			st.held = held
			var z := SionFx.q_zone(held)
			if int(z.step) != int(st.step):
				st.step = int(z.step)
				st.step_t = t
			# displayed outer radius: snaps to each step in ~0.07 s (the 8 steps stay readable)
			var want: float = z.outer
			st.show = want if float(st.show) <= 0.0 else move_toward(float(st.show), want, delta * 1400.0)
			if bool(z.ready) and float(st.ready) < 0.0:
				_q_ready(u, {})
			if not u.is_visible_in_tree():
				continue
			var k := clampf(held / Q_TIME, 0.0, 1.0)
			st.acc += delta * (8.0 + 24.0 * k)
			while float(st.acc) >= 1.0:
				st.acc -= 1.0
				var a := randf() * TAU
				var from := u.global_position + Vector2(cos(a) * randf_range(110, 210), sin(a) * randf_range(60, 120) - 30.0)
				wisp(from, int(id), randf_range(0.35, 0.55), randf_range(5.0, 9.0), false,
					Vector2(randf_range(-40, 40), randf_range(-60, -10)), null, "axe_head", 0.0, true)
			if randf() < delta * (2.0 + 6.0 * k):
				smoke(sock(u, "furnace") + Vector2(0, -10), 1, 36.0, 70.0, 0.9, 0.22)
		# W shells: crack sparks, ready flash, end when the shield is gone.
		for id in shells.keys():
			var u := unit(id)
			var st: Dictionary = shells[id]
			if u == null:
				shells.erase(id)
				continue
			var el := t - float(st.t0)
			if (float(u.shield) <= 0.5 and el > 0.25) or el > float(st.dur) + 0.4:
				st.low = float(st.low) + delta
				if float(st.low) > 0.12:
					shells.erase(id)
					embers(sock(u, "chest"), 6, SionFx.shell_r(u) * 0.6, 60.0, 0.6)
				continue
			st.low = 0.0
			var kk := clampf(float(u.shield) / float(st.amount), 0.0, 1.0)
			var want := clampi(int((1.0 - kk) * 9.0), 0, (st.cracks as Array).size())
			if want > int(st.shown):
				st.shown = want
				var c := sock(u, "chest")
				var R := SionFx.shell_r(u)
				var cr: PackedVector2Array = st.cracks[want - 1]
				var p := c + cr[0] * R
				bloom(p, 20.0, 50.0, Color(F_BODY, 0.8), 0.15)
				sparks(p, (p - c).normalized(), 5, 260.0, 0.8, 0.0)
			if not bool(st.ready) and el >= float(st.ready_in):
				st.ready = true
				var c := sock(u, "chest")
				var R := SionFx.shell_r(u)
				bloom(c, R * 0.8, R * 2.0, Color(W_RIM, 0.55), 0.3)
				bloom(c, R * 0.3, R * 0.9, Color(F_CORE, 0.5), 0.16)
				embers(c, 10, R * 0.5, 120.0, 0.8, false, 160.0)
			if u.is_visible_in_tree() and randf() < delta * 10.0:
				var a := randf() * TAU
				var c := sock(u, "chest")
				var R := SionFx.shell_r(u)
				embers(c + Vector2(cos(a), sin(a)) * R * 0.95, 1, 4.0, 70.0, 0.7, false, 20.0)
		# R charge: dust trail, stomps, axe-drag sparks + a hot groove, speed lines (drawn), flames at full power.
		for id in charges.keys():
			var u := unit(id)
			if u == null or (SionFx.action(u) != 2 and t - float(charges[id].t0) > 0.3):
				charges.erase(id)
				continue
			var st: Dictionary = charges[id]
			var pos := u.global_position
			var moved := pos.distance_to(st.last)
			st.last = pos
			if delta > 0.0:
				st.speed = lerpf(float(st.speed), moved / delta, clampf(delta * 10.0, 0.0, 1.0))
			if not u.is_visible_in_tree():
				continue
			var sp := clampf((float(st.speed) - 300.0) / (R_TOP - 300.0), 0.0, 1.0)
			var fd := Vector2.from_angle(u.face_angle)
			var side := fd.orthogonal()
			st.acc += moved
			while float(st.acc) >= 40.0:
				st.acc -= 40.0
				spawn({"p": pos - fd * 40.0 + side * randf_range(-30, 30), "v": -fd * randf_range(40, 120) + side * randf_range(-60, 60),
					"drag": 2.0, "acc": Vector2(0, -16), "life": randf_range(0.7, 1.1) * (0.8 + 0.5 * sp),
					"tex": SionFx.tex("puff"), "s0": 50.0, "s1": randf_range(100.0, 150.0) * (0.8 + 0.7 * sp),
					"c0": Color(DUST_MID, 0.0), "cm": Color(DUST_MID, 0.45 + 0.25 * sp), "c1": Color(DUST, 0.0), "rot": randf() * TAU,
					"sq": 0.8, "layer": 0})
			st.stomp += moved
			if float(st.stomp) >= 120.0:
				st.stomp = 0.0
				st.foot = -float(st.foot)
				var fp := pos + side * 26.0 * float(st.foot)
				crack(fp, 26.0 + 22.0 * sp, 1.0, 0.0, false, 5)
				chips(fp, 2 + int(2 * sp), 200.0 + 160.0 * sp, 90.0)
				if sp > 0.5:
					shake(pos, 0.6 * sp)
			var tip := pos + SionFx.socket_offset(u, "axe_tip")
			var gtip := Vector2(tip.x, pos.y + (tip.y - pos.y) * 0.15) if u.sprite != null else tip
			if randf() < delta * (18.0 + 40.0 * sp):
				sparks(gtip, -fd + side * 0.3, 2, 300.0 + 300.0 * sp, 0.6, 6.0)
			st.gacc += moved
			if float(st.gacc) > 56.0:
				st.gacc = 0.0
				var prev: Vector2 = st.tip
				spawn({"p": prev, "to": gtip, "life": 0.9 + 0.6 * sp, "kind": "groove", "layer": 0, "w": 5.0 + 3.0 * sp})
				st.tip = gtip
			if bool(st.full):
				for sname in ["shoulder_L", "shoulder_R"]:
					if randf() < delta * 16.0:
						flames(sock(u, sname), -fd * 520.0 + Vector2(0, -90), 1, 40.0, 0.32, 30.0)
				if randf() < delta * 8.0:
					embers(sock(u, "furnace"), 1, 20.0, 60.0, 0.6, false, 40.0)
		# R end leap: a red streak trails him in the air; if no r_impact came by landing + 0.25 s, slam here.
		for id in leaps.keys():
			var lp: Dictionary = leaps[id]
			var el := t - float(lp.t0)
			if el > float(lp.dur) + 0.25:
				leaps.erase(id)
				if t - float(last_impact.get(id, -99.0)) > el:
					_r_impact(any_unit(id), {"c": id, "p": lp.to, "dir": lp.dir, "power": lp.pw})
				continue
			var u := unit(id)
			if u != null and u.is_visible_in_tree() and el < float(lp.dur):
				var fp := sock(u, "furnace")
				var prev: Vector2 = lp.get("last", fp)
				lp.last = fp
				if prev.distance_squared_to(fp) > 4.0:
					spawn({"p": fp, "to": prev - (fp - prev) * 0.6, "life": 0.28, "kind": "streak", "s0": 7.0,
						"c0": Color(F_BODY, 0.8), "c1": Color(F_EDGE, 0.0), "layer": 2}, false)
		# R wall crash: the slam this layer plays itself when the kit sent no r_impact.
		for id in pending.keys():
			if t - float(pending[id].t) > 0.12:
				var pd: Dictionary = pending[id].d
				pending.erase(id)
				_r_impact(any_unit(id), pd)
		# z_fall gutter: sputtering smoke and dying sparks.
		for id in falls.keys():
			var st: Dictionary = falls[id]
			var u := any_unit(id)
			var el := t - float(st.t0)
			if u == null or el > float(st.dur) + 0.3 or SionFx.form(u) == 2:
				falls.erase(id)
				continue
			var fp: Vector2 = sock(u, "furnace") if u.is_visible_in_tree() else st.f
			var k := clampf(1.0 - el / 1.0, 0.0, 1.0)
			if randf() < delta * (3.0 + 6.0 * k):
				smoke(fp, 1, 44.0, 60.0, 1.2, 0.4)
			if randf() < delta * 10.0 * k:
				sparks(fp, Vector2(0, -1), 1, 160.0, 1.3, 6.0)
		# Death Surge: red speed trail + black smoke.
		for id in surges.keys():
			var st: Dictionary = surges[id]
			var u := unit(id)
			var el := t - float(st.t0)
			if u == null or el > float(st.dur):
				surges.erase(id)
				continue
			var k := 1.0 - el / float(st.dur)
			var pos := u.global_position
			var moved := pos.distance_to(st.last)
			var from: Vector2 = st.last
			st.last = pos
			if not u.is_visible_in_tree():
				continue
			st.acc += moved
			var dv := (pos - from).normalized() if moved > 0.1 else Vector2.from_angle(u.face_angle)
			var side := dv.orthogonal()
			while float(st.acc) >= 22.0:
				st.acc -= 22.0
				for sg in [-1.0, 1.0]:
					var lat := side * float(sg) * randf_range(10.0, 30.0)
					var hy := Vector2(0, -randf_range(10, 60))
					spawn({"p": pos + lat + hy, "to": pos + lat - dv * (60.0 + 80.0 * k) + hy,
						"life": 0.3, "kind": "streak", "s0": 3.0 * k + 1.0, "c0": Color(Z_WISP, 0.6 * k), "c1": Color(Z_EDGE, 0.0),
						"layer": 2})
				spawn({"p": pos - dv * 30.0, "v": -dv * 60.0, "drag": 2.0, "life": 0.6, "tex": SionFx.tex("puff"),
					"s0": 36.0, "s1": 80.0, "c0": Color(Z_SMOKE, 0.0), "cm": Color(Z_SMOKE, 0.3 * k), "c1": Color(Z_SMOKE, 0.0),
					"rot": randf() * TAU, "sq": 0.8, "layer": 0})
			if randf() < delta * 12.0 * k:
				embers(sock(u, "furnace"), 1, 16.0, 60.0, 0.6, true, 30.0)
		# Zombie loop: red soul-fire wisps from the grate and the body, black smoke, dark ash falling (cracks are
		# drawn in the body pass).
		for ch in world.champions.values():
			if not is_instance_valid(ch) or SionFx.kit(ch) == null:
				continue
			var cid: int = ch.net_id
			if SionFx.form(ch) != 2 or ch.dead:
				zombies.erase(cid)
				continue
			if not zombies.has(cid):
				zombies[cid] = {"w": 0.0, "a": 0.0}
			if not ch.is_visible_in_tree():
				continue
			var zs: Dictionary = zombies[cid]
			var decay := 1.0 - clampf(float(ch.hp) / maxf(float(ch.stats.max_hp), 1.0), 0.0, 1.0)
			zs.w += delta * (7.0 + 5.0 * decay)
			while float(zs.w) >= 1.0:
				zs.w -= 1.0
				var nm: String = "furnace" if randf() < 0.55 else ["shoulder_L", "shoulder_R", "head", "hand_R", "hand_L"][randi() % 5]
				var src := sock(ch, nm)
				spawn({"p": src + Vector2(randf_range(-8, 8), randf_range(-6, 4)), "v": Vector2(randf_range(-18, 18), -randf_range(50, 95)),
					"drag": 0.6, "acc": Vector2(randf_range(-30, 30), -10), "life": randf_range(0.7, 1.2), "kind": "fwisp",
					"s0": randf_range(22.0, 34.0), "ph": randf() * TAU, "layer": 2})
			zs.a += delta * (1.5 + 12.0 * decay)
			while float(zs.a) >= 1.0:
				zs.a -= 1.0
				var R := SionFx.shell_r(ch)
				var p: Vector2 = ch.global_position + Vector2(randf_range(-0.4, 0.4) * R, 0)
				spawn({"p": p, "z": randf_range(20.0, R * 0.9), "v": Vector2(randf_range(-30, 30), 0), "vz": randf_range(0.0, 60.0),
					"g": 260.0, "life": randf_range(0.7, 1.1), "kind": "ash", "s0": randf_range(2.5, 4.5),
					"rot": randf() * TAU, "av": randf_range(-6, 6), "c0": Z_BODY, "cm": ASH, "c1": Color(ASH_SH, 0.0),
					"layer": 1})
			zs.s = float(zs.get("s", 0.0)) + delta * (2.5 + 4.0 * decay)
			while float(zs.s) >= 1.0:
				zs.s -= 1.0
				var nm2: String = ["furnace", "shoulder_L", "shoulder_R", "head"][randi() % 4]
				smoke(sock(ch, nm2), 1, 44.0 + 20.0 * decay, 70.0, 1.0, 0.32 + 0.12 * decay, Z_SMOKE)
		# E projectiles: dust under the roar, smoke/dust trail behind a hurled unit.
		for pid in projs.keys():
			var st: Dictionary = projs[pid]
			var p = st.get("node")
			if not is_instance_valid(p) or not (p as Node).is_inside_tree():
				_proj_end(pid)
				continue
			var pos: Vector2 = (p as Node2D).global_position
			var prev: Vector2 = st.last
			var moved := pos.distance_to(prev)
			var dv: Vector2 = st.dir
			if moved > 0.5:
				dv = (pos - prev).normalized()
				st.dir = dv
			st.last = pos
			st.acc += moved
			if not (p as Node2D).is_visible_in_tree():
				continue
			if str(st.kind) == "roar":
				while float(st.acc) >= 26.0:
					st.acc -= 26.0
					var lat := dv.orthogonal() * randf_range(-150, 150)
					var at := pos - dv * float(st.acc)   # spread along this frame's path (no beads at high speed)
					spawn({"p": at + lat - dv * 30.0, "v": dv * 110.0 + lat * 0.9, "drag": 3.0, "acc": Vector2(0, -16),
						"life": randf_range(0.5, 0.8), "tex": SionFx.tex("puff"), "s0": 44.0, "s1": randf_range(100.0, 140.0),
						"c0": Color(DUST, 0.0), "cm": Color(DUST, 0.46), "c1": Color(DUST, 0.0), "rot": randf() * TAU,
						"sq": 0.7, "layer": 0})
			else:
				# a continuous smoke ribbon: the flight path sampled every frame (drawn in the body/glow passes)
				var tr: Array = st.get("trail", [])
				tr.append([pos + Vector2(0, -22), t])
				while tr.size() > 2 and t - float(tr[0][1]) > 0.42:
					tr.pop_front()
				st.trail = tr
				# a little ground dust under the path (sparse; the ribbon carries the read)
				while float(st.acc) >= 70.0:
					st.acc -= 70.0
					var at := pos - dv * float(st.acc)
					spawn({"p": at + dv.orthogonal() * randf_range(-16, 16), "v": -dv * 30.0, "drag": 2.0, "acc": Vector2(0, -12),
						"life": randf_range(0.5, 0.8), "tex": SionFx.tex("puff"), "s0": 26.0, "s1": randf_range(60.0, 90.0),
						"c0": Color(DUST_MID, 0.0), "cm": Color(DUST_MID, 0.22), "c1": Color(DUST_MID, 0.0),
						"rot": randf() * TAU, "sq": 0.7, "layer": 0})

	func bind_proj(n: Node2D, kind: String) -> void:
		var p := n.get_parent() as Node2D
		if p == null:
			return
		var d: Vector2 = p.get("dir") if p.get("dir") is Vector2 else Vector2.RIGHT
		var sr = p.get("sweep_radius")
		projs[p.get_instance_id()] = {"node": p, "kind": kind, "t0": t, "last": p.global_position, "dir": d,
			"acc": 0.0, "r": float(sr) if sr != null and float(sr) > 0.0 else 40.0}

	func _proj_end(pid) -> void:
		var st = projs.get(pid)
		projs.erase(pid)
		if not (st is Dictionary):
			return
		var pos: Vector2 = st.last
		var dv: Vector2 = st.dir
		if str(st.kind) == "roar":
			arcwave(pos - dv * 110.0, dv.angle(), 0.6, 110.0, 190.0, 0.3, 5.0)
			dust(pos, dv, 3, 70.0, 140.0, 0.6, 0.32)
		else:
			var tr: Array = st.get("trail", [])
			if tr.size() > 1:
				var pts := PackedVector2Array()
				for e in tr:
					pts.append(e[0])
				spawn({"p": pos, "life": 0.45, "kind": "trail", "pts": pts, "layer": 1}, false)
			dust(pos, dv, 6, 80.0, 180.0, 0.7, 0.5)
			chips(pos, 5, 300.0, 160.0)
			flare(pos + Vector2(0, -20), 70.0, F_CORE, 0.12)
			shake(pos, 1.5)


# ================================================================== canvas ===

class SCanvas extends Node2D:
	var lay: SLayer
	var which := 0

	func _draw() -> void:
		if lay == null:
			return
		var us0 := Time.get_ticks_usec()
		if which == 0:
			_states_ground()
			_leaps_ground()
			if SionFx.profile_kinds:
				SionFx.sub["state0"] = int(SionFx.sub.get("state0", 0)) + Time.get_ticks_usec() - us0
		for q in lay.parts:
			if float(q.t) < 0.0:
				continue
			var L: int = q.get("layer", 1)
			if which == 0 and L != 0 and bool(q.get("shadow", false)):
				_shadow(q)
			if L != which:
				continue
			if SionFx.profile_kinds:
				var t0 := Time.get_ticks_usec()
				_part(q)
				var kk := "%d:%s" % [which, str(q.get("kind", "tex"))]
				SionFx.sub[kk] = int(SionFx.sub.get(kk, 0)) + Time.get_ticks_usec() - t0
			else:
				_part(q)
		if which == 1:
			_states_body()
		if which == 2:
			_states_glow()
		lay.prof[which + 1] = Time.get_ticks_usec() - us0
		if which == 2:
			var tot: int = int(lay.prof[0]) + int(lay.prof[1]) + int(lay.prof[2]) + int(lay.prof[3])
			lay.load_us = lerpf(lay.load_us, float(tot), 0.3)
			lay.last_us = tot
			lay.cost_us = tot
			lay.peak_us = maxi(lay.peak_us, tot)

	func _shadow(q: Dictionary) -> void:
		var z: float = q.z
		var a := clampf(1.0 - z / 240.0, 0.2, 1.0) * 0.32
		draw_set_transform(q.p, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, float(q.s0) * 0.8, Color(0, 0, 0, a))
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
			"spark":
				var col := _col(q, f)
				var v: Vector2 = q.get("v", Vector2.ZERO)
				var sv := Vector2(v.x, v.y - float(q.get("vz", 0.0)))
				draw_line(pos, pos - sv * 0.035, col, lerpf(float(q.s0), float(q.get("s1", q.s0)), f), true)
				return
			"ember":
				var col := _col(q, f)
				col.a *= 0.65 + 0.35 * sin(float(q.t) * 22.0 + float(q.get("ph", 0.0)))
				var s: float = float(q.s0) * (1.0 - f * 0.4)
				draw_texture_rect(SionFx.tex("glow"), Rect2(pos - Vector2.ONE * s * 1.6, Vector2.ONE * s * 3.2), false, col)
				return
			"ash":
				# a decay flake: red-edged dark ash tumbling down (width follows a flip)
				var col := _col(q, f)
				var s: float = q.s0
				var w := absf(cos(float(q.rot))) * s + 0.6
				draw_set_transform(pos, float(q.rot) * 0.3, Vector2(1, 1))
				draw_rect(Rect2(-w, -s * 0.6, w * 2.0, s * 1.2), col)
				draw_set_transform(Vector2.ZERO)
				return
			"fwisp":
				# zombie soul wisp: a wavy rising tongue (3 stacked flames) on the additive canvas
				var al := sin(f * PI) * 0.95
				var s: float = float(q.s0) * (1.0 - f * 0.3)
				var ph: float = float(q.get("ph", 0.0)) + float(q.t) * 5.0
				var tx := SionFx.tex("flame")
				for j in 3:
					var o := Vector2(sin(ph + j * 1.3) * 5.0, j * s * 0.35)
					var c := Z_CORE.lerp(Z_EDGE, j / 2.0)
					draw_set_transform(pos + o, -PI * 0.5 + sin(ph + j) * 0.25, Vector2(1.0, 0.55))
					draw_texture_rect(tx, Rect2(-Vector2.ONE * s * 0.5, Vector2.ONE * s), false, Color(c, al * (0.8 - j * 0.2)))
				draw_set_transform(Vector2.ZERO)
				return
			"ring":
				var col := _col(q, f)
				var r: float = lerpf(float(q.r0), float(q.r1), 1.0 - pow(1.0 - f, 2.0))
				var sq: float = q.get("sq", 1.0)
				draw_set_transform(pos, 0.0, Vector2(1.0, sq))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, col, float(q.w) * (1.0 - f * 0.5), true)
				draw_set_transform(Vector2.ZERO)
				return
			"band":
				var col := _col(q, f)
				var r: float = lerpf(float(q.r0), float(q.r1), 1.0 - pow(1.0 - f, 2.0))
				SionFx.band(self, pos, r, float(q.w) * (1.0 + f), col, float(q.get("sq", 1.0)), 40)
				return
			"chip":
				var col := _col(q, f)
				var s: float = q.s0
				var pts := PackedVector2Array()
				for i in 5:
					var a: float = float(q.rot) + i * TAU / 5.0
					pts.append(pos + Vector2(cos(a), sin(a)) * s * (0.7 + 0.3 * float((i * 7) % 3) / 2.0))
				SionFx.fan(self, pts, col)
				return
			"slab":
				_slab(q, f, pos)
				return
			"shard":
				var col := _col(q, f)
				var s: float = q.s0
				var a: float = q.rot
				var pts := PackedVector2Array([pos + Vector2(cos(a), sin(a)) * s, pos + Vector2(cos(a + 2.3), sin(a + 2.3)) * s * 0.55,
					pos + Vector2(cos(a + 3.9), sin(a + 3.9)) * s * 0.75])
				SionFx.fan(self, pts, col)
				return
			"crack":
				_crack(q, f)
				return
			"groove":
				var hot := clampf(1.0 - f * 1.6, 0.0, 1.0)
				var a := pow(1.0 - f, 1.4)
				var w: float = q.get("w", 5.0)
				draw_line(q.p, q.to, Color(SCORCH, 0.5 * a), w + 2.0, true)
				if hot > 0.0:
					draw_line(q.p, q.to, Color(F_EMBER.lerp(F_EDGE, 1.0 - hot), 0.9 * hot), w * 0.45, true)
				return
			"streak":
				var col := _col(q, f)
				var to: Vector2 = q.to
				draw_line(pos, to, col, lerpf(float(q.s0), 1.0, f), true)
				return
			"smear":
				_smear(q, f)
				return
			"trail":
				smoke_trail(q.pts, 1.0 - f, false)
				return
			"wisp":
				_wisp(q, f)
				return
			"arcw":
				_arcw(q, f, pos)
				return
			"glyph":
				_glyph(q, pos)
				return
			"text":
				var col := _col(q, f)
				var s: int = int(q.s0)
				var font := ThemeDB.fallback_font
				draw_string_outline(font, pos, str(q.txt), HORIZONTAL_ALIGNMENT_LEFT, -1, s, 4, Color(SMOKE, col.a * 0.8))
				draw_string(font, pos, str(q.txt), HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)
				return
			"qcracks":
				_qcracks(q, f)
				return
			"qscorch":
				var a: float = float(q.a) * (1.0 - smoothstep(0.35, 1.0, f))
				var z: Dictionary = q.zn
				zone_fill(q.p, q.dir, z, float(z.inner), float(z.outer), Color(SMOKE, a), Color(SMOKE, a))
				return
			"qzone":
				_qzone(q, f)
				return
			"qfront":
				_qfront(q, f)
				return
			"scorch":
				var a: float = float(q.a) * (1.0 - smoothstep(0.4, 1.0, f))
				if bool(q.get("soft", false)):
					# a scorch with no edge line: dark in the middle, fading out to the radius
					var tx := SionFx.tex("glow")
					var rr: float = float(q.r) * 1.1
					draw_texture_rect(tx, Rect2((q.p as Vector2) - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, Color(SMOKE, a * 1.6))
				else:
					draw_circle(q.p, float(q.r) * 0.92, Color(SMOKE, a * 0.6))
					SionFx.band(self, q.p, float(q.r) * 0.92, float(q.r) * 0.16, Color(SMOKE, a), 1.0, 32, 1.0, 0.0)
				return
			"wblast":
				_wblast(q, f)
				return
			"rblast":
				_rblast(q, f)
				return
			"daze":
				var gl := SionFx.tex("glow")
				var al := clampf(f / 0.1, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, f))
				for j in 3:
					var a := float(q.t) * 11.0 + j * TAU / 3.0
					var sp := pos + Vector2(cos(a) * 24.0, sin(a) * 9.0)
					draw_texture_rect(gl, Rect2(sp - Vector2.ONE * 9.0, Vector2.ONE * 18.0), false, Color(F_BODY, 0.8 * al))
					draw_circle(sp, 2.5, Color(F_CORE, al))
				return
		# default: a textured sprite (optionally stretched along its velocity)
		var col := _col(q, f)
		var size: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
		var tx: Texture2D = q.get("tex")
		if tx == null:
			draw_circle(pos, size * 0.5, col)
			return
		if q.has("str"):
			var v: Vector2 = q.get("v", Vector2(0, -1))
			var ang := v.angle() if v.length_squared() > 1.0 else -PI * 0.5
			var st := 1.0 + float(q.str) * clampf(v.length() / 400.0, 0.0, 0.7)
			draw_set_transform(pos, ang, Vector2(st, 0.85))
		else:
			draw_set_transform(pos, float(q.get("rot", 0.0)), Vector2(1.0, float(q.get("sq", 1.0))))
		draw_texture_rect(tx, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), false, col)
		draw_set_transform(Vector2.ZERO)

	func _slab(q: Dictionary, f: float, pos: Vector2) -> void:
		var pts: PackedVector2Array = q.pts
		var a := 1.0 - clampf((f - 0.65) / 0.35, 0.0, 1.0)
		var xf := Transform2D(float(q.rot), pos)
		var n := pts.size()
		var th: float = float(q.s0) * 0.5
		var top := PackedVector2Array()
		for p in pts:
			top.append(xf * p)
		# side: the top outline pushed down by the thickness, dark (one fan per edge facing the camera)
		var vtx := PackedVector2Array()
		var col := PackedColorArray()
		var idx := PackedInt32Array()
		for i in n:
			var p0 := top[i]
			var p1 := top[(i + 1) % n]
			if (p1 - p0).x >= 0.0:
				continue   # back-facing edge (the outline winds clockwise on screen: lower, front edges run right to left)
			var k := vtx.size()
			vtx.append_array([p0, p1, p1 + Vector2(0, th), p0 + Vector2(0, th)])
			var sh := Color(ROCK_SH, a)
			col.append_array([Color(ROCK.darkened(0.35), a), Color(ROCK.darkened(0.35), a), sh, sh])
			idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
		# top face: a fan from the centre, each rim vertex shaded by how much it faces the light (top-left)
		var c := xf * Vector2.ZERO
		var k0 := vtx.size()
		vtx.append(c + Vector2(-1, -1))
		col.append(Color(ROCK_LIT, a))
		var L := Vector2(-0.6, -0.8)
		for i in n:
			vtx.append(top[i])
			var nd := (top[i] - c).normalized()
			col.append(Color(ROCK_SH.lerp(ROCK_LIT, clampf(0.45 + 0.55 * nd.dot(L), 0.0, 1.0)), a))
		for i in n:
			idx.append_array([k0, k0 + 1 + i, k0 + 1 + (i + 1) % n])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, vtx, col)
		var hot: float = float(q.get("hot", 0.0)) * clampf(1.0 - f * 2.2, 0.0, 1.0)
		if hot > 0.0:
			var low := PackedVector2Array()
			for p in top:
				low.append(p + Vector2(0, th))
			draw_polyline(low, Color(F_EMBER, hot * a), 2.0, true)

	## Crack star: all branches as one segment list (draw_multiline), cached once fully grown.
	func _crack(q: Dictionary, f: float) -> void:
		var hot: float = float(q.get("hot", 0.0)) * clampf(1.0 - f * 1.5, 0.0, 1.0)
		var a := pow(1.0 - f, 1.6)
		var zom := bool(q.get("zom", false))
		var wm: float = q.get("w", 1.0)
		var grow := clampf(f / 0.12, 0.0, 1.0)
		var segs: PackedVector2Array
		if q.has("segs"):
			segs = q.segs
		else:
			var o: Vector2 = q.p
			for br in q.br:
				var n := (br as PackedVector2Array).size()
				var m := mini(maxi(2, int(ceil(n * grow))), n)
				for i in m - 1:
					segs.append(o + br[i])
					segs.append(o + br[i + 1])
			if grow >= 1.0:
				q.segs = segs
		if segs.size() < 2:
			return
		draw_multiline(segs, Color(SCORCH, 0.6 * a), 3.5 * wm)
		if hot > 0.0:
			var hc := (Z_BODY if zom else F_BODY).lerp(Z_EDGE if zom else F_EDGE, 1.0 - hot)
			draw_multiline(segs, Color(hc, hot), 2.0 * wm)
			draw_multiline(segs, Color(Z_CORE if zom else F_CORE, hot * hot), 1.0 * wm)

	## Q crack network after the release (or on cancel): white-hot, then ember, then dark scorched lines.
	func _qcracks(q: Dictionary, f: float) -> void:
		var front: float = q.front
		var heat: float = float(q.get("heat", 1.0))
		var hot := heat * clampf(1.0 - f * 1.6, 0.0, 1.0) * 0.8
		var a := pow(1.0 - f, 1.6)
		var growing := bool(q.get("grow", false)) and float(q.t) < 0.3
		if growing:
			front = minf(front, float(q.get("g0", 80.0)) + float(q.t) * SMASH_WAVE)
		var cache: Array = q.get("cache", [])
		if cache.is_empty():
			for cr in q.cracks:
				cache.append(SCanvas.cut((cr as Dictionary).pts, (cr as Dictionary).s, front))
			if not growing:
				q.cache = cache
		for ci in cache.size():
			var cr: Dictionary = q.cracks[ci]
			var pts: PackedVector2Array = cache[ci]
			if pts.size() < 2:
				continue
			var w: float = cr.w
			if which == 2:
				var hg := heat * clampf(1.0 - float(q.t) / 0.45, 0.0, 1.0)
				if hg > 0.0:
					draw_polyline(pts, Color(F_EDGE, 0.35 * hg), 6.0 * w, true)
					draw_polyline(pts, Color(F_BODY, 0.85 * hg), 2.2 * w, true)
				continue
			draw_polyline(pts, Color(SCORCH, 0.6 * a), 5.0 * w)
			if hot > 0.0:
				var hc := F_BODY.lerp(F_EDGE, clampf(1.0 - hot, 0.0, 1.0))
				draw_polyline(pts, Color(hc, hot), 3.2 * w)
				draw_polyline(pts, Color(F_CORE, hot * hot), 1.3 * w)

	static func cut(pts: PackedVector2Array, ss: PackedFloat32Array, front: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in pts.size():
			if ss[i] <= front:
				out.append(pts[i])
			else:
				if i > 0:
					var k := clampf((front - ss[i - 1]) / maxf(ss[i] - ss[i - 1], 0.001), 0.0, 1.0)
					out.append(pts[i - 1].lerp(pts[i], k))
				break
		return out

	## The tail of a cut polyline from arc length `from` on (pts as returned by cut(), ss the full lengths).
	static func cut_from(pts: PackedVector2Array, ss: PackedFloat32Array, from: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in pts.size():
			var si: float = ss[i] if i < ss.size() else 1e9
			if si >= from:
				if out.is_empty() and i > 0:
					var k := clampf((from - ss[i - 1]) / maxf(si - ss[i - 1], 0.001), 0.0, 1.0)
					out.append(pts[i - 1].lerp(pts[i], k))
				out.append(pts[i])
		return out

	## The Q area as a soft-gradient fill between radii r0 and r1 from the apex: colour c0 on the inner arc, c1 on
	## the outer arc (one triangle-array command). Pass 3: the fill fades to zero over Sion's own body (zero up to
	## 20 in front of his centre, full from 140); the outline (zone_line) stays the exact hitbox.
	func zone_fill(o: Vector2, dir: Vector2, z: Dictionary, r0: float, r1: float, c0: Color, c1: Color, n := 10) -> void:
		var back: float = z.back
		var apex := o - dir * back
		var half: float = z.half_angle
		var a0 := dir.angle()
		var radii := PackedFloat32Array([r0])
		for rk in [back + 20.0, back + 140.0]:
			if rk > r0 + 1.0 and rk < r1 - 1.0:
				radii.append(rk)
		radii.append(r1)
		var vtx := PackedVector2Array()
		var col := PackedColorArray()
		var idx := PackedInt32Array()
		var m := radii.size()
		for ri in m:
			var r: float = radii[ri]
			var cc := c0.lerp(c1, clampf((r - r0) / maxf(r1 - r0, 1.0), 0.0, 1.0))
			cc.a *= smoothstep(back + 20.0, back + 140.0, r)
			for i in n + 1:
				vtx.append(apex + Vector2.from_angle(a0 - half + 2.0 * half * i / n) * r)
				col.append(cc)
		for ri in m - 1:
			for i in n:
				var k := ri * (n + 1) + i
				var k2 := k + n + 1
				idx.append_array([k, k2, k + 1, k + 1, k2, k2 + 1])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, vtx, col)

	## An arc of the zone at radius r from the apex (front edge), as a polyline.
	func zone_arc(o: Vector2, dir: Vector2, z: Dictionary, r: float, col: Color, w: float, n := 10) -> void:
		var apex := o - dir * float(z.back)
		var half: float = z.half_angle
		var pts := PackedVector2Array()
		for i in n + 1:
			pts.append(apex + Vector2.from_angle(dir.angle() - half + 2.0 * half * i / n) * r)
		draw_polyline(pts, col, w, true)

	## The outline of the zone between r0 and r1 (closed).
	func zone_line(o: Vector2, dir: Vector2, z: Dictionary, r0: float, r1: float, col: Color, w: float) -> void:
		var pts := SionFx.q_poly(o, dir, z, r0, r1)
		pts.append(pts[0])
		draw_polyline(pts, col, w, true)

	## The Q hit area flashing at release (or fading out on cancel). Ground pass: crimson fill + edge;
	## glow pass: hot outline (slam) / red outline (flail).
	func _qzone(q: Dictionary, f: float) -> void:
		var z: Dictionary = q.zn
		var o: Vector2 = q.p
		var dir: Vector2 = q.dir
		var hot := bool(q.get("hot", false))
		var a: float = float(q.a) * pow(1.0 - f, 1.5)
		var r0: float = z.inner
		var r1: float = z.outer
		if which == 0:
			zone_fill(o, dir, z, r0, r1, Color(Q_BODY, (0.3 if hot else 0.22) * a), Color(Q_BODY, (0.5 if hot else 0.36) * a))
			zone_line(o, dir, z, r0, r1, Color(Q_EDGE, 0.9 * a), 2.5)
		else:
			zone_line(o, dir, z, r0, r1, Color(Q_HOT if hot else Q_EDGE, 0.8 * a), 3.0)
			if hot:
				zone_fill(o, dir, z, r0, r1, Color(Q_EDGE, 0.0), Color(Q_EDGE, 0.35 * a))

	## The eruption front: a bright arc across the cone racing outward from Sion, a lit red wake behind it.
	func _qfront(q: Dictionary, f: float) -> void:
		var z: Dictionary = q.zn
		var dir: Vector2 = q.dir
		var o: Vector2 = q.p
		var back: float = z.back
		var r1: float = z.outer
		var rs: float = q.get("r0", back + 60.0)
		var r := clampf(rs + float(q.t) * SMASH_WAVE, rs, r1)
		var a: float = float(q.a) * (1.0 - smoothstep(0.55, 1.0, f))
		var pts := PackedVector2Array()
		var hws := PackedFloat32Array()
		var als := PackedFloat32Array()
		for i in 9:
			var l := lerpf(-1.0, 1.0, i / 8.0)
			pts.append(SionFx.q_at(o, dir, z, r, l))
			hws.append(12.0)
			als.append(a * 0.8 * (1.0 - 0.5 * absf(l)))
		SionFx.ribbon(self, pts, hws, als, Color(F_EMBER, 0.9), Color(F_EDGE, 0.0), 0.3)
		var tail := maxf(r - 260.0, rs)
		if r > tail + 1.0:
			zone_fill(o, dir, z, tail, r, Color(F_EDGE, 0.0), Color(F_BODY, 0.3 * a))

	func _wblast(q: Dictionary, f: float) -> void:
		var r: float = q.r
		var g := clampf(f / 0.3, 0.0, 1.0)
		var rr := lerpf(r * 0.2, r, 1.0 - pow(1.0 - g, 3.0))
		var a := 1.0 - smoothstep(0.45, 1.0, f)
		SionFx.band(self, q.p, rr, 80.0 + 40.0 * (1.0 - g), Color(W_HAZE, 0.75 * a), 1.0, 72, 0.45, 0.0)
		SionFx.band(self, q.p, rr, 34.0, Color(F_BODY, 0.75 * a), 1.0, 72, 0.2, 0.0)
		SionFx.band(self, q.p, rr, 10.0, Color(W_RIM, 0.95 * a), 1.0, 72)
		if g < 1.0:
			draw_circle(q.p, rr, Color(W_HAZE, 0.14 * (1.0 - g)))
		# a few short smooth flame tongues licking inward off the front (pass 3: 14, 60 % length, filtered)
		var n := 14
		var tx := SionFx.tex("flame")
		for i in n:
			var an := i * TAU / n + sin(i * 7.3) * 0.12
			var dv := Vector2(cos(an), sin(an))
			var L := (26.0 + 14.0 * sin(i * 3.1 + float(q.t) * 20.0)) * (1.0 - f * 0.7)
			draw_set_transform((q.p as Vector2) + dv * (rr - L * 0.45), an, Vector2(1.5, 0.7))
			draw_texture_rect(tx, Rect2(-Vector2.ONE * L * 0.5, Vector2.ONE * L), false, Color(W_RIM, 0.7 * a))
		draw_set_transform(Vector2.ZERO)

	## R slam: a ground-crack shockwave (pass 3; the clean rings stay W's). Ground pass: a scorched, lit disc with a
	## ragged edge growing to the stun radius rs; glow pass: a broken, ragged ember front (no clean line) racing to
	## rs, then a faint heat shimmer on to the slow radius rr carried by the dust wall (spawned in _r_impact).
	func _rblast(q: Dictionary, f: float) -> void:
		var rs: float = q.rs
		var rr: float = q.r
		var pw: float = q.pw
		var o: Vector2 = q.p
		var tt: float = q.t
		var g := clampf(tt / 0.16, 0.0, 1.0)
		var r1 := lerpf(rs * 0.15, rs, 1.0 - pow(1.0 - g, 3.0))
		var hold := 1.0 - smoothstep(0.45, 1.0, f)
		var segs := 36
		var sd0 := float(int(o.x * 7.0 + o.y * 13.0) % 97)
		if which == 0:
			var vtx := PackedVector2Array([o])
			var col := PackedColorArray([Color(F_EDGE, 0.2 * hold)])
			var idx := PackedInt32Array()
			for i in segs + 1:
				var a := TAU * i / segs
				var rag := 1.0 + 0.1 * sin(a * 7.0 + sd0) + 0.06 * sin(a * 13.0 + sd0 * 2.0)
				vtx.append(o + Vector2(cos(a), sin(a)) * r1 * rag)
				col.append(Color(SCORCH, 0.0))
				if i < segs:
					idx.append_array([0, i + 1, i + 2])
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, vtx, col)
			return
		var a := 1.0 - smoothstep(0.2, 0.7, f)
		# the shock front: a ragged, broken, ember-hot band (alpha and width vary along it; no clean line)
		var n := 72
		var pts := PackedVector2Array()
		var hw := PackedFloat32Array()
		var al := PackedFloat32Array()
		for j in n + 1:
			var an := TAU * j / n
			var nz := 0.5 + 0.25 * sin(an * 5.0 + sd0) + 0.25 * sin(an * 11.0 + sd0 * 1.7)
			pts.append(o + Vector2(cos(an), sin(an)) * r1 * (1.0 + 0.05 * sin(an * 9.0 + sd0 * 0.5)))
			hw.append((8.0 + 22.0 * nz) * (0.7 + 0.5 * pw))
			al.append(a * clampf(nz * 1.5 - 0.25, 0.0, 1.0))
		SionFx.ribbon(self, pts, hw, al, Color(F_EMBER, 0.75), Color(F_EDGE, 0.0), 0.25)
		if g < 1.0:
			draw_texture_rect(SionFx.tex("glow"), Rect2(o - Vector2(r1, r1 * 0.8), Vector2(r1 * 2.0, r1 * 1.6)), false,
				Color(F_EDGE, 0.35 * (1.0 - g)))

	## AA trail: tapered ribbon whose head sweeps along pts, tail catching up. Body pass: steel (zombie: red);
	## glow pass (rim): ember (zombie: deep red) + a hot leading edge.
	func _smear(q: Dictionary, f: float) -> void:
		var src: PackedVector2Array = q.pts
		var n := src.size()
		var head := clampf(f / float(q.get("hs", 0.22)), 0.0, 1.0)
		var tail := clampf((f - 0.25) / 0.75, 0.0, 1.0) * 0.98
		var i0 := int(tail * (n - 1))
		var i1 := int(ceil(head * (n - 1)))
		if i1 - i0 < 1:
			return
		var pts := PackedVector2Array()
		var hws := PackedFloat32Array()
		var als := PackedFloat32Array()
		var w: float = q.w
		var fade := 1.0 - smoothstep(0.55, 1.0, f)
		for i in range(i0, i1 + 1):
			var k := float(i - i0) / float(maxi(i1 - i0, 1))
			pts.append(src[i])
			hws.append(w * (0.12 + 0.88 * k * k) * (1.15 if bool(q.get("heavy", false)) else 1.0))
			als.append(fade * (0.2 + 0.8 * k))
		var zom := bool(q.get("zom", false))
		if bool(q.get("rim", false)):
			SionFx.ribbon(self, pts, hws, als, Color(Z_BODY if zom else F_EMBER, 0.75), Color(Z_EDGE if zom else F_EDGE, 0.0), 0.25)
			var edge := PackedVector2Array()
			for i in pts.size():
				var a := pts[maxi(i - 1, 0)]
				var b := pts[mini(i + 1, pts.size() - 1)]
				edge.append(pts[i] + (b - a).orthogonal().normalized() * hws[i] * 0.35)
			draw_polyline(edge, Color(Z_CORE if zom else F_CORE, 0.85 * fade), 2.2, true)
		elif zom:
			SionFx.ribbon(self, pts, hws, als, Color(Z_WISP, 0.75), Color(Z_BODY, 0.0), 0.35)
		else:
			SionFx.ribbon(self, pts, hws, als, Color(IRON, 0.55), Color(IRON_SH, 0.0), 0.6)
			var hw2 := PackedFloat32Array()
			for h in hws:
				hw2.append(h * 0.45)
			SionFx.ribbon(self, pts, hw2, als, Color(STEEL, 0.9), Color(STEEL, 0.0), 0.3)

	func _wisp(q: Dictionary, f: float) -> void:
		var zom := bool(q.get("zom", false))
		var s: float = q.s0
		var p: Vector2 = q.p
		var v: Vector2 = q.get("v", Vector2.ZERO)
		var al := clampf(f / 0.1, 0.0, 1.0)
		var core := Z_CORE if zom else F_CORE
		var bodyc := Z_BODY if zom else F_BODY
		var edge := Z_EDGE if zom else F_EDGE
		var gl := SionFx.tex("glow")
		if bool(q.get("small", false)):
			draw_texture_rect(gl, Rect2(p - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, Color(bodyc, 0.6 * al))
			draw_line(p, p - v.limit_length(500.0) * 0.03, Color(core, 0.8 * al), s * 0.35, true)
			return
		# comet: a tail of fading glows behind along the velocity, a bright head
		var back := -v.normalized() if v.length_squared() > 1.0 else Vector2(0, 1)
		for j in range(5, 0, -1):
			var o := back * s * 0.6 * j + back.orthogonal() * sin(float(q.t) * 18.0 + j) * 3.0
			var ss := s * (1.0 - j * 0.12)
			draw_texture_rect(gl, Rect2(p + o - Vector2.ONE * ss, Vector2.ONE * ss * 2.0), false, Color(edge.lerp(bodyc, 0.4), 0.35 * al))
		draw_texture_rect(gl, Rect2(p - Vector2.ONE * s * 1.4, Vector2.ONE * s * 2.8), false, Color(bodyc, 0.7 * al))
		draw_circle(p, s * 0.28, Color(core, al))

	func _arcw(q: Dictionary, f: float, pos: Vector2) -> void:
		var r: float = lerpf(float(q.r0), float(q.r1), 1.0 - pow(1.0 - f, 2.2))
		var a0: float = q.a
		var half: float = q.half
		var al := (1.0 - f) * clampf(f / 0.12, 0.0, 1.0)
		var w: float = float(q.w) * (1.0 - f * 0.5)
		var lite := Z_WISP if bool(q.get("zom", false)) else F_BODY.lerp(F_CORE, 0.5)
		# distortion = a light line with a dark line just inside it (refraction look), squashed to the ground plane
		var pts := PackedVector2Array()
		var pts2 := PackedVector2Array()
		var hw := PackedFloat32Array()
		var al1 := PackedFloat32Array()
		var segs := 12
		for i in segs + 1:
			var a := a0 - half + 2.0 * half * i / segs
			var wob := 1.0 + 0.04 * sin(a * 9.0 + float(q.t) * 30.0)
			pts.append(pos + Vector2(cos(a), sin(a) * 0.75) * r * wob)
			pts2.append(pos + Vector2(cos(a), sin(a) * 0.75) * (r * wob - w * 1.6))
			var e := sin(PI * i / segs)
			hw.append(w * (0.4 + 0.6 * e))
			al1.append(al * e)
		SionFx.ribbon(self, pts2, hw, al1, Color(SMOKE, 0.35), Color(SMOKE, 0.0), 0.3)
		SionFx.ribbon(self, pts, hw, al1, Color(lite, 0.55), Color(lite, 0.0), 0.3)

	## Armor shred: a dull verdigris plate with a dark crack beside the victim's head (fades in the last 0.5 s).
	func _glyph(q: Dictionary, pos: Vector2) -> void:
		var tt: float = q.t
		var a := clampf(tt / 0.12, 0.0, 1.0) * (1.0 - clampf((tt - float(q.life) + 0.5) / 0.5, 0.0, 1.0))
		var pop := 1.0 + 0.5 * maxf(0.0, 1.0 - tt / 0.15)
		var s := 11.0 * pop
		var plate := PackedVector2Array([pos + Vector2(-s, -s * 0.9), pos + Vector2(s, -s * 0.9), pos + Vector2(s * 0.85, s * 0.3),
			pos + Vector2(0, s * 1.15), pos + Vector2(-s * 0.85, s * 0.3)])
		draw_colored_polygon(plate, Color(VERD_SH, 0.9 * a))
		var inner := PackedVector2Array()
		for p in plate:
			inner.append(pos + (p - pos) * 0.72 + Vector2(0, -1))
		draw_colored_polygon(inner, Color(VERD, 0.9 * a))
		plate.append(plate[0])
		draw_polyline(plate, Color(IRON_SH, a), 2.0, true)
		draw_polyline(PackedVector2Array([pos + Vector2(-2, -s * 0.9), pos + Vector2(2, -s * 0.2), pos + Vector2(-3, s * 0.3),
			pos + Vector2(1, s * 1.1)]), Color(IRON_SH, a), 2.2, true)
		draw_line(pos + Vector2(s * 0.5, -s * 0.6), pos + Vector2(s * 0.6, -s * 0.1), Color(BRONZE, 0.8 * a), 1.5, true)

	# ------------------------------------------------------------ states --
	## Q telegraph (ground pass, normal blend), League's shape exactly: a faint outline + faint fill of the full
	## 2 s area, the current step's area filled crimson (brighter toward its front), its front arc bright. At 1 s
	## (stun ready) the fill and every edge clearly intensify. Only drawn while the local player sees Sion.
	func _states_ground() -> void:
		var t: float = lay.t
		for id in lay.qs:
			var u := lay.unit(id)
			var va := SionFx.seen_a(lay.world, u)
			if va <= 0.0:
				continue
			var st: Dictionary = lay.qs[id]
			var held: float = st.get("held", 0.0)
			var z := SionFx.q_zone(held)
			var o := u.global_position
			var dir: Vector2 = st.dir
			var r0: float = z.inner
			var r1: float = float(st.show) if float(st.show) > 0.0 else float(z.outer)
			var ready := bool(z.ready)
			var fin := clampf((t - float(st.born)) / 0.08, 0.0, 1.0) * va
			var full := SionFx.q_zone(Q_TIME)
			# the full (2 s) area: target outline + very faint fill
			zone_fill(o, dir, full, r0, float(full.outer), Color(Q_BODY, 0.06 * fin), Color(Q_BODY, 0.06 * fin))
			zone_line(o, dir, full, r0, float(full.outer), Color(Q_EDGE, 0.42 * fin), 1.5)
			# the charged area
			var ia := 0.2 if ready else 0.1
			var oa := 0.36 if ready else 0.24
			zone_fill(o, dir, z, r0, r1, Color(Q_BODY, ia * fin), Color(Q_BODY, oa * fin))
			if ready:
				zone_line(o, dir, z, r0, r1, Color(Q_EDGE, 0.95 * fin), 3.0)
			else:
				zone_line(o, dir, z, r0, r1, Color(Q_EDGE, 0.6 * fin), 2.0)
				zone_arc(o, dir, z, r1, Color(Q_EDGE, 0.9 * fin), 3.0)

	## R end leap: Sion's shadow runs along the ground under the arc (smaller and fainter at the top).
	func _leaps_ground() -> void:
		for id in lay.leaps:
			var lp: Dictionary = lay.leaps[id]
			var u := lay.unit(id)
			if u != null and not u.is_visible_in_tree():
				continue
			var k := clampf((lay.t - float(lp.t0)) / float(lp.dur), 0.0, 1.0)
			if k >= 1.0:
				continue
			var e := k * k * (3.0 - 2.0 * k)
			var p: Vector2 = u.global_position if u != null else (lp.from as Vector2).lerp(lp.to, e)
			var h := sin(k * PI)
			var r := 70.0 * (1.0 - 0.35 * h)
			draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
			draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.32 - 0.12 * h))
			draw_circle(Vector2.ZERO, r * 0.6, Color(0, 0, 0, 0.2))
			draw_set_transform(Vector2.ZERO)

	static func dashed(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float, dash: float, gap: float, ph := 0.0) -> void:
		var L := a.distance_to(b)
		if L < 1.0:
			return
		var d := (b - a) / L
		var s := -fposmod(ph, dash + gap)
		while s < L:
			var s0 := maxf(s, 0.0)
			var s1 := minf(s + dash, L)
			if s1 > s0:
				ci.draw_line(a + d * s0, a + d * s1, col, w, true)
			s += dash + gap

	func _states_body() -> void:
		var t: float = lay.t
		# W shell fill + back ribs (body canvas: normal blend, low alpha so Sion and enemies stay readable)
		for id in lay.shells:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var st: Dictionary = lay.shells[id]
			var c := lay.sock(u, "chest")
			var R := SionFx.shell_r(u)
			var fin := clampf((t - float(st.t0)) / 0.15, 0.0, 1.0)
			var kk := clampf(float(u.shield) / float(st.amount), 0.0, 1.0)
			var a := fin * (0.55 + 0.45 * kk)
			# heat-haze shell: a dark ember fill, denser toward the rim (no wireframe)
			draw_set_transform(c, 0.0, Vector2(1.0, 1.06))
			# looks review r2: haze at the rim only, the centre nearly clear so Sion keeps his own colours
			draw_circle(Vector2.ZERO, R, Color(W_HAZE, 0.025 * a))
			SionFx.band(self, Vector2.ZERO, R * 0.9, R * 0.2, Color(W_HAZE, 0.13 * a), 1.0, 40, 0.0, 1.0)
			draw_set_transform(Vector2.ZERO)
		# R speed lines (grow with speed)
		for id in lay.charges:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var st: Dictionary = lay.charges[id]
			var sp := clampf((float(st.speed) - 300.0) / (R_TOP - 300.0), 0.0, 1.0)
			var fd := Vector2.from_angle(u.face_angle)
			var side := fd.orthogonal()
			var n := 4 + int(10 * sp)
			var H := 60.0 if u.sprite == null else 200.0
			for i in n:
				var h1 := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
				var h2 := fposmod(sin(i * 78.233) * 12543.123, 1.0)
				var ph := fposmod(t * (1.6 + 1.6 * sp) + h1, 1.0)
				var lat := (h2 * 2.0 - 1.0) * (70.0 + 40.0 * sp)
				var L := 40.0 + 150.0 * sp
				var p0 := u.global_position + side * lat + Vector2(0, -h1 * H) + fd * (60.0 - ph * 220.0)
				var al := sin(ph * PI) * (0.2 + 0.45 * sp)
				draw_line(p0, p0 - fd * L, Color(F_BODY if i % 3 == 0 else BONE, al), 2.0 + 1.5 * sp, true)
		# zombie: glowing red cracks on the body
		for id in lay.zombies:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var decay := 1.0 - clampf(float(u.hp) / maxf(float(u.stats.max_hp), 1.0), 0.0, 1.0)
			var pulse := 0.55 + 0.45 * sin(t * (4.0 + 6.0 * decay) + float(id))
			var f := lay.sock(u, "furnace")
			var R := SionFx.shell_r(u) * 0.5
			for j in 5:
				var a := j * TAU / 5.0 + 0.6
				var p0 := f + Vector2(cos(a), sin(a) * 0.8) * R * 0.35
				var p1 := p0 + Vector2(cos(a + 0.4), sin(a + 0.4) * 0.8) * R * 0.35
				var p2 := p1 + Vector2(cos(a - 0.3), sin(a - 0.3) * 0.8) * R * 0.3
				draw_polyline(PackedVector2Array([p0, p1, p2]), Color(Z_BODY, (0.45 + 0.4 * decay) * pulse), 2.0, true)
		# hurled unit: spin arcs + speed lines; roar wave crescent (dark under-line)
		for pid in lay.projs:
			var st: Dictionary = lay.projs[pid]
			var p = st.get("node")
			if not is_instance_valid(p) or not (p as Node2D).is_visible_in_tree():
				continue
			var pos: Vector2 = (p as Node2D).global_position
			var dv: Vector2 = st.dir
			if str(st.kind) == "roar":
				_roar_wave(pos, dv, float(st.r), t - float(st.t0), false)
			else:
				var tr: Array = st.get("trail", [])
				if tr.size() > 1:
					var pts := PackedVector2Array()
					for e in tr:
						pts.append(e[0])
					pts.append(pos + Vector2(0, -22))
					smoke_trail(pts, 1.0, false)
				var rr := float(st.r) + 18.0
				var el := t - float(st.t0)
				draw_set_transform(pos + Vector2(0, -24), 0.0, Vector2(1.0, 0.7))
				for j in 2:
					var a0 := el * 16.0 + j * PI
					draw_arc(Vector2.ZERO, rr, a0, a0 + 1.6, 12, Color(BONE, 0.45), 3.0, true)
				draw_set_transform(Vector2.ZERO)

	## The hurled unit's smoke ribbon along pts (oldest first): thin and dense at the unit, wide and thin-air at the
	## tail; the glow pass adds a short ember core near the unit.
	func smoke_trail(pts: PackedVector2Array, a: float, glowpass: bool) -> void:
		var n := pts.size()
		var hw := PackedFloat32Array()
		var al := PackedFloat32Array()
		for i in n:
			var k := float(i) / float(n - 1)   # 0 tail .. 1 head
			if glowpass:
				hw.append(lerpf(2.0, 10.0, k * k))
				al.append(a * k * k)
			else:
				hw.append(lerpf(46.0, 16.0, k))
				al.append(a * sin(clampf(k * 1.6, 0.0, 1.0) * PI * 0.5) * (0.45 + 0.55 * k))
		if glowpass:
			SionFx.ribbon(self, pts, hw, al, Color(F_EMBER, 0.9), Color(F_EDGE, 0.0), 0.3)
		else:
			SionFx.ribbon(self, pts, hw, al, Color(SMOKE.lerp(DUST_MID, 0.35), 0.8), Color(DUST_MID, 0.0), 0.45)

	## The roar shockwave look: a crescent of moving air across the flight direction (wide soft dust-cream band
	## under a bright leading edge, two thinner trailing ripples), about 2 x (sweep radius + 90) wide.
	func _roar_wave(pos: Vector2, dv: Vector2, r: float, el: float, glowpass: bool) -> void:
		var R0 := 300.0
		var half := asin(clampf((r + 170.0) / R0, 0.0, 0.95))
		var segs := 18
		var pop := clampf(el / 0.08, 0.0, 1.0)
		for j in 3:
			var rr := R0 - j * 34.0
			var c := pos - dv * R0
			var pts := PackedVector2Array()
			var hw := PackedFloat32Array()
			var al := PackedFloat32Array()
			for i in segs + 1:
				var a := dv.angle() - half + 2.0 * half * i / segs
				var wob := 1.0 + 0.015 * sin(a * 9.0 + el * 30.0 + j)
				pts.append(c + Vector2.from_angle(a) * rr * wob)
				var e := sin(PI * i / segs)
				if j == 0:
					hw.append((18.0 if glowpass else 44.0) * (0.35 + 0.65 * e))
				else:
					hw.append((5.0 if glowpass else 12.0) * (0.35 + 0.65 * e))
				al.append(e * pop * (1.0 - j * 0.3))
			if glowpass:
				SionFx.ribbon(self, pts, hw, al, Color(F_CORE.lerp(F_BODY, 0.3), 1.0), Color(F_BODY, 0.0), 0.35)
				if j == 0:   # twice on the additive canvas: about 2x the pass-2 brightness
					SionFx.ribbon(self, pts, hw, al, Color(F_EMBER, 0.6), Color(F_EDGE, 0.0), 0.5)
			elif j == 0:
				SionFx.ribbon(self, pts, hw, al, Color(DUST.lerp(F_EDGE, 0.35), 0.6), Color(F_EDGE, 0.0), 0.2)
			else:
				SionFx.ribbon(self, pts, hw, al, Color(SMOKE, 0.4), Color(SMOKE, 0.0), 0.3)

	func _states_glow() -> void:
		var t: float = lay.t
		var gl := SionFx.tex("glow")
		# Q: furnace + axe heat and shimmer; on the telegraph: glow on the front arc, a flash on each new step, and
		# from 1 s a hot outline (flash sweep at the moment it becomes ready, then steady)
		for id in lay.qs:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var st: Dictionary = lay.qs[id]
			var held: float = st.get("held", 0.0)
			var k := held / Q_TIME
			var z := SionFx.q_zone(held)
			var ready := bool(z.ready)
			var fl := 0.85 + 0.15 * sin(t * 31.0) * sin(t * 17.0)
			var f := lay.sock(u, "furnace")
			var s := (40.0 + 90.0 * k) * fl
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, Color(F_BODY, 0.55 + 0.3 * k))
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s * 0.4, Vector2.ONE * s * 0.8), false, Color(F_CORE, 0.8))
			var ax := lay.sock(u, "axe_head")
			var s2 := (14.0 + 60.0 * k) * fl * (1.3 if ready else 1.0)
			draw_texture_rect(gl, Rect2(ax - Vector2.ONE * s2, Vector2.ONE * s2 * 2.0), false, Color(F_EMBER, 0.3 + 0.5 * k))
			for j in 3:
				var ph := fposmod(t * 0.9 + j * 0.33, 1.0)
				var pts := PackedVector2Array()
				for i in 7:
					pts.append(ax + Vector2(sin(i * 1.3 + t * 9.0 + j * 2.0) * 5.0 + (j - 1) * 14.0, -i * 9.0 - ph * 50.0))
				draw_polyline(pts, Color(F_CORE, 0.12 * k * sin(ph * PI)), 2.0, true)
			var va := SionFx.seen_a(lay.world, u)
			if va <= 0.0:
				continue
			var o := u.global_position
			var dir: Vector2 = st.dir
			var r0: float = z.inner
			var r1: float = float(st.show) if float(st.show) > 0.0 else float(z.outer)
			var sp := clampf(1.0 - (t - float(st.step_t)) / 0.2, 0.0, 1.0)
			if not ready or sp > 0.0:
				zone_arc(o, dir, z, r1, Color(Q_HOT if ready else Q_EDGE, (0.35 + 0.6 * sp) * va), 3.0 + 5.0 * sp)
			if not ready:
				# additive crimson so the area reads red (not brown) over the green ground
				zone_fill(o, dir, z, r0, r1, Color(Q_BODY, 0.04 * va), Color(Q_BODY, 0.14 * va))
			if ready:
				var pt := t - float(st.ready)
				var fl2 := clampf(1.0 - pt / 0.3, 0.0, 1.0)
				zone_line(o, dir, z, r0, r1, Color(Q_HOT, (0.55 + 0.45 * fl2) * va), 2.0 + 6.0 * fl2)
				if fl2 > 0.0:
					zone_fill(o, dir, z, r0, r1, Color(Q_HOT, 0.35 * fl2 * va), Color(Q_EDGE, 0.5 * fl2 * va))
				else:
					var pulse := 0.5 + 0.5 * sin(t * 9.0)
					zone_fill(o, dir, z, r0, r1, Color(Q_EDGE, 0.08 * va), Color(Q_EDGE, (0.2 + 0.05 * pulse) * va))
		# W shell front: ember heat haze (soft glow, rising shimmer lines), a wobbling ember rim, cracks, furnace
		for id in lay.shells:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var st: Dictionary = lay.shells[id]
			var c := lay.sock(u, "chest")
			var R := SionFx.shell_r(u)
			var fin := clampf((t - float(st.t0)) / 0.15, 0.0, 1.0)
			var kk := clampf(float(u.shield) / float(st.amount), 0.0, 1.0)
			var ready := bool(st.ready)
			var a := fin * (0.55 + 0.45 * kk)
			var br := W_READY_GLOW if ready else 1.0
			var pulse := (0.75 + 0.25 * sin(t * 12.0)) if ready else 1.0
			draw_texture_rect(gl, Rect2(c - Vector2.ONE * R * 1.25, Vector2.ONE * R * 2.5), false, Color(W_HAZE, 0.3 * a * br))
			# shimmer: a few short wavy lines drifting up inside the shell (heat haze), faint
			for j in 4:
				var ph := fposmod(t * 0.7 + j * 0.25, 1.0)
				var y := R * (0.7 - 1.4 * ph)
				var hw := sqrt(maxf(R * R - y * y, 0.0)) * 0.7
				var pts := PackedVector2Array()
				for i in 9:
					var x := lerpf(-hw, hw, i / 8.0)
					pts.append(c + Vector2(x, y * 1.06 + sin(x * 0.08 + t * 7.0 + j) * 3.0))
				draw_polyline(pts, Color(W_RIM, 0.13 * a * sin(ph * PI)), 2.0, true)
			# the rim: a soft ember band + a thin hot wobbling line
			draw_set_transform(c, 0.0, Vector2(1.0, 1.06))
			SionFx.band(self, Vector2.ZERO, R, 14.0, Color(W_RIM, minf(0.32 * a * br * pulse, 1.0)), 1.0, 48, 0.0, 0.0)
			draw_set_transform(Vector2.ZERO)
			SionFx.wcircle(self, c, R, 1.06, 0.02, t * 5.0, Color(W_RIM, minf(0.6 * a * br * pulse, 1.0)), 2.4)
			if ready:
				SionFx.wcircle(self, c, R + 3.0, 1.06, 0.015, -t * 4.0, Color(F_CORE, 0.35 * a * pulse), 1.4)
			for i in int(st.shown):
				var cr: PackedVector2Array = st.cracks[i]
				var pts := PackedVector2Array()
				for p in cr:
					pts.append(c + Vector2(p.x, p.y * 1.06) * R)
				draw_polyline(pts, Color(W_RIM, 0.85 * a), 2.0, true)
			var f := lay.sock(u, "furnace")
			var fs := 34.0 * (0.9 + 0.1 * sin(t * 23.0))
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * fs, Vector2.ONE * fs * 2.0), false, Color(F_BODY, 0.6 * fin))
		# R: furnace roar while charging (stronger at full power)
		for id in lay.charges:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var st: Dictionary = lay.charges[id]
			var sp := clampf((float(st.speed) - 300.0) / (R_TOP - 300.0), 0.0, 1.0)
			var f := lay.sock(u, "furnace")
			var s := (30.0 + 40.0 * sp + (30.0 if bool(st.full) else 0.0)) * (0.85 + 0.15 * sin(t * 29.0))
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, Color(F_BODY, 0.45 + 0.3 * sp))
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s * 0.35, Vector2.ONE * s * 0.7), false, Color(F_CORE, 0.8))
		# z_fall: the furnace gutters out (flickering, dying)
		for id in lay.falls:
			var u := lay.any_unit(id)
			if u == null:
				continue
			var st: Dictionary = lay.falls[id]
			var k := clampf(1.0 - (t - float(st.t0)) / 0.9, 0.0, 1.0)
			var fl := clampf(0.5 + 0.5 * sin(t * 37.0) * sin(t * 13.0) + 0.3, 0.0, 1.0)
			var f: Vector2 = lay.sock(u, "furnace") if u.is_visible_in_tree() else st.f
			var s := 36.0 * k * fl + 4.0
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, Color(F_EDGE, 0.7 * k))
		# zombie: the furnace burning hard red + eyes
		for id in lay.zombies:
			var u := lay.unit(id)
			if u == null or not u.is_visible_in_tree():
				continue
			var decay := 1.0 - clampf(float(u.hp) / maxf(float(u.stats.max_hp), 1.0), 0.0, 1.0)
			var f := lay.sock(u, "furnace")
			var fl := 0.8 + 0.2 * sin(t * 19.0 + float(id)) * sin(t * 7.0)
			var s := (34.0 - 12.0 * decay) * fl
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s * 1.6, Vector2.ONE * s * 3.2), false, Color(Z_EDGE, 0.35))
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, Color(Z_BODY, 0.6))
			draw_texture_rect(gl, Rect2(f - Vector2.ONE * s * 0.35, Vector2.ONE * s * 0.7), false, Color(Z_CORE, 0.9))
			var ey := lay.sock(u, "eyes")
			draw_texture_rect(gl, Rect2(ey - Vector2.ONE * 12.0, Vector2.ONE * 24.0), false, Color(Z_BODY, 0.6 * fl))
		# roar crescent (light pass)
		for pid in lay.projs:
			var st: Dictionary = lay.projs[pid]
			var p = st.get("node")
			if not is_instance_valid(p) or not (p as Node2D).is_visible_in_tree():
				continue
			if str(st.kind) == "roar":
				_roar_wave((p as Node2D).global_position, st.dir, float(st.r), t - float(st.t0), true)
				continue
			var tr: Array = st.get("trail", [])
			if tr.size() > 3:
				var pts := PackedVector2Array()
				for i in range(tr.size() - 4, tr.size()):
					pts.append(tr[i][0])
				pts.append((p as Node2D).global_position + Vector2(0, -22))
				smoke_trail(pts, 0.8, true)


# ============================================================== projectile ===

## Binds an E projectile (look "sion_roar" / "sion_hurl") to the layer, which draws it; no drawing here.
class SLook extends Node2D:
	var kind := "roar"

	func _ready() -> void:
		var lay := SionFx.layer(Game.world)
		if lay != null:
			lay.bind_proj(self, kind)
