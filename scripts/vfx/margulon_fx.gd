class_name MargulonFx
extends RefCounted
## Visuals for Margulon the Archmagus (characters/margulon): military hardware that the game insists is wizardry.
## Every effect is built in two layers, in this order of importance:
##   1. the gun layer (orange/gold): muzzle flashes, tracers, brass, fire, smoke, debris, scorch marks
##   2. the arcane layer (violet, a little gold): rune glints in the flashes, sparkles on tracers, a summoning sigil
##      under each explosion. Always visible, never dominant: it is the punchline, not the headline.
## Played on every client; the gameplay never reads any of it, so it can be restyled freely.
##
##   MargulonFx.play(w, d)    one-shot events sent by the kit as World.fx("mgfx", d); d.k is the effect, see
##                            work/vfx/FX_CONTRACT.md for every payload: shot, hit, q_pin, q_throw, q_boom, w_on, w_off,
##                            e_fire, e_boom, r_call, r_shot, r_end
##   MargulonFx.state(w, d)   "mg_state" from the host: W lock (target, ramp), E aim (target, fill, locked)
##   MargulonFx.tick_ord(o, dt) / draw_ord(o)   the synced ordnance (MargulonOrd): grenade, rocket, gunship
##   MargulonFx.register_looks()   the bullet look "mg_bullet" (Kits.add_look) and the aim previews mg_q/mg_w/mg_e/mg_r
##                                 (Kits.add_indicator: Q path with bounces + 300, W 700/900, E 350, R 900)
## Event payloads: CHARS/margulon/work/lead/FX_EVENTS.md (the lead's contract).
##
## Performance: high-frequency effects (bullets, flashes, casings, sparks, the helicopter's tracer rain) are not nodes;
## they are records in one MgLayer per world, drawn in three batched canvas items (ground, body, additive glow) with a
## hard cap (MAX_PARTS). Only the big one-shots (Q and E explosions) use CPUParticles2D nodes, freed when done.
## Textures: characters/margulon/fx/*.png, made by tools/margulon_fx/ (make_textures.py, props_blender.py).

# --- palette (PLAN.md art bible) ---
const ORANGE := Color(1.0, 0.478, 0.102)      # #FF7A1A cigar ember core / gun fire
const HOT := Color(1.0, 0.753, 0.376)         # #FFC060
const EMBER := Color(0.702, 0.227, 0.039)     # #B33A0A
const GOLD := Color(1.0, 0.827, 0.416)        # #FFD36A
const WHITE_HOT := Color(1.0, 0.97, 0.88)
const BRASS := Color(0.851, 0.643, 0.255)     # #D9A441
const VIOLET := Color(0.608, 0.361, 1.0)      # #9B5CFF
const VIOLET_HOT := Color(0.84, 0.72, 1.0)
const OLD_GLORY_RED := Color(0.92, 0.2, 0.26)
const OLD_GLORY_BLUE := Color(0.32, 0.46, 1.0)
const STAR_COLS: Array[Color] = [Color(1, 1, 1), Color(0.92, 0.2, 0.26), Color(0.32, 0.46, 1.0)]
const CONFETTI_COLS: Array[Color] = [Color(0.92, 0.2, 0.26), Color(1, 1, 1), Color(0.32, 0.46, 1.0), Color(1.0, 0.82, 0.3)]
const SMOKE := Color(0.42, 0.4, 0.4)
const SMOKE_DK := Color(0.2, 0.19, 0.19)
const STEAM := Color(0.92, 0.93, 0.95)
const DIRT := Color(0.33, 0.26, 0.18)
const LOCK := Color(1.0, 0.36, 0.2)           # lock-on reticles: hot red-orange, readable for both teams

const MAX_PARTS := 900
const GRAV := 1400.0
const CHAR := "margulon"

static var _layers := {}
static var _tex := {}
static var _mats := {}
static var _sockets = null


# =================================================================== entry ===

static func layer(w: World) -> MgLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = MgLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_layers[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var f := layer(w)
	if f != null:
		f.event(d)


static func state(w: World, d: Dictionary) -> void:
	var f := layer(w)
	if f != null:
		f.set_state(d)


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit and not u.dead else null


# ============================================================ registration ===

static func register_looks() -> void:
	Kits.add_look("mg_bullet", func(p: Projectile) -> void: dress_bullet(p))
	Kits.add_minimap("mg_gunship", func(c: Control, sc: float, w: World) -> void: draw_minimap(c, sc, w))
	Kits.add_indicator("mg_q", func(n: Node2D, c: Champion, ab: Dictionary, ctx: Dictionary, m: Vector2, col: Color) -> void:
		var ind: Dictionary = ab.get("indicator", {})
		var mx := Effects.num(ab.get("range", 950.0), ctx, 950.0)
		var ge: Dictionary = {}
		for fe in ab.get("effects", []):
			if fe is Dictionary and str(fe.get("type", "")) == "bouncing_grenade":
				ge = fe
		var q: Dictionary = MargulonKit.q_path(c.world, c.global_position, m, float(ind.get("min_range", 200.0)), mx, -1.0,
			MargulonKit.bounce_bonus(ge))
		draw_preview(n, "q", c.global_position, m, col, {"path": q.pts, "r": Effects.num(ind.get("radius", 300.0), ctx, 300.0),
			"min": float(ind.get("min_range", 200.0))}))
	Kits.add_indicator("mg_w", func(n: Node2D, c: Champion, ab: Dictionary, ctx: Dictionary, m: Vector2, col: Color) -> void:
		var ind: Dictionary = ab.get("indicator", {})
		var t := _pick(c, ab, m)
		draw_preview(n, "w", c.global_position, m, col, {"lock": Effects.num(ab.get("range", 700.0), ctx, 700.0),
			"break": Effects.num(ind.get("break_range", 900.0), ctx, 900.0), "target": t}))
	Kits.add_indicator("mg_e", func(n: Node2D, c: Champion, ab: Dictionary, ctx: Dictionary, m: Vector2, col: Color) -> void:
		var ind: Dictionary = ab.get("indicator", {})
		draw_preview(n, "e", c.global_position, m, col, {"r": Effects.num(ind.get("radius", 350.0), ctx, 350.0),
			"core": Effects.num(ind.get("core", 0.0), ctx, 0.0), "target": _pick(c, ab, m),
			"reach": _e_reach(ab, ctx)}))
	Kits.add_indicator("mg_r", func(n: Node2D, c: Champion, ab: Dictionary, ctx: Dictionary, m: Vector2, col: Color) -> void:
		var ind: Dictionary = ab.get("indicator", {})
		draw_preview(n, "r", c.global_position, m, col, {"range": Effects.num(ab.get("range", 1000.0), ctx, 1000.0),
			"r": Effects.num(ind.get("radius", 900.0), ctx, 900.0)}))


static func _pick(c: Champion, ab: Dictionary, m: Vector2) -> Unit:
	if c == null or c.world == null:
		return null
	return c.world._pick_cast_unit(c, ab, m, 90.0)


## Ordnance (MargulonOrd, synced): called every frame on every client.
static func tick_ord(o: MargulonOrd, delta: float) -> void:
	var lay := layer(o.world if o.world != null else Game.world)
	if lay == null:
		return
	match o.kind:
		"grenade":
			OrdLook.tick_grenade(o, lay, delta)
		"rocket":
			OrdLook.tick_rocket(o, lay, delta)
		"gunship":
			OrdLook.tick_gunship(o, lay, delta)


static func draw_ord(o: MargulonOrd) -> void:
	match o.kind:
		"grenade":
			OrdLook.draw_grenade(o)
		"rocket":
			OrdLook.draw_rocket(o)
		"gunship":
			OrdLook.draw_gunship(o)


static func ord(id) -> MargulonOrd:
	if Game.world == null or id == null:
		return null
	var o = Game.world.entities.get(int(id))
	return o if is_instance_valid(o) and o is MargulonOrd else null


# ================================================================ textures ===

static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = Content.char_texture(CHAR, "fx/%s.webp" % name)
	if t == null:
		t = Content.char_texture(CHAR, "fx/%s.png" % name)
	if t == null:
		t = Vfx.glow()
	_tex[name] = t
	return t


## Region of frame `i` in a horizontal/grid atlas of `cols` x `rows`.
static func region(t: Texture2D, i: int, cols: int, rows := 1) -> Rect2:
	var fw := float(t.get_width()) / cols
	var fh := float(t.get_height()) / rows
	var k := posmod(i, cols * rows)
	return Rect2((k % cols) * fw, (k / cols) * fh, fw, fh)


static func add_mat() -> CanvasItemMaterial:
	return Vfx.add_material()


static func anim_mat(h: int, v: int, additive := false) -> CanvasItemMaterial:
	var key := "%d_%d_%s" % [h, v, additive]
	if _mats.has(key):
		return _mats[key]
	var m := CanvasItemMaterial.new()
	m.particles_animation = true
	m.particles_anim_h_frames = h
	m.particles_anim_v_frames = v
	m.particles_anim_loop = false
	if additive:
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_mats[key] = m
	return m


# ================================================================= sockets ===

## Offset of a socket (muzzle, cigar, launcher, backblast, hand_L, head) from the unit position for its current sprite
## frame, from characters/margulon/fx/sockets.json as the anim thread packs it:
##   {clip: {dir_row: [{socket: [x, y], ...} per frame]}}   (pixels at sprite scale 1, relative to the feet, +y down)
## Falls back to an estimate from the facing angle when the file or the entry is missing.
## The anim thread's per-clip events (sockets.json "<clip>": {"events": {"sweep": [4, 9], ...}}) for the clip the
## unit's sprite is playing now, with its current frame. {} when there are no sprites / no events.
static func clip_now(u: Unit) -> Dictionary:
	if u == null:
		return {}
	socket(u, "")   # loads sockets.json
	var spr: AnimatedSprite2D = u.sprite
	if spr == null or _sockets.is_empty():
		return {}
	var clip := str(spr.animation).get_slice("/", 0)
	var by_clip = _sockets.get(clip)
	if not (by_clip is Dictionary) or not (by_clip.get("events") is Dictionary):
		return {}
	return {"clip": clip, "frame": spr.frame, "events": by_clip.events}


## True when the anim marks `ev` on `clip` in sockets.json "events" (then the clip event drives that beat's FX).
static func clip_has_event(clip: String, ev: String) -> bool:
	if _sockets == null:
		socket(null, "")
	if _sockets == null:
		return false
	var by_clip = _sockets.get(clip)
	return by_clip is Dictionary and by_clip.get("events") is Dictionary and by_clip.events.has(ev)


## Where the sprite's feet (its anchor) are drawn relative to the unit position: the character's sprite "offset".
static func _feet(u: Unit) -> Vector2:
	if u.sprite_info == null:
		return Vector2.ZERO
	return Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))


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
	var spr: AnimatedSprite2D = u.sprite
	if spr != null and not _sockets.is_empty():
		var anim := str(spr.animation)
		var clip := anim.get_slice("/", 0)
		var row := anim.get_slice("/", 1) if anim.contains("/") else "0"
		var by_clip = _sockets.get(clip)
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(clip.get_slice("@", 0), _sockets.get("idle"))
		if by_clip is Dictionary and by_clip.has(row):
			var frames = by_clip[row]
			if frames is Array and frames.size() > 0:
				var fr = frames[clampi(spr.frame, 0, frames.size() - 1)]
				if fr is Dictionary and name == "ring" and not (fr.get("ring") is Array):
					name = "hand_L"
				if fr is Dictionary and fr.get(name) is Array:
					var xy: Array = fr[name]
					return _feet(u) + Vector2(float(xy[0]), float(xy[1])) * absf(spr.scale.y)
	var a := u.face_angle
	var fd := Vector2.from_angle(a)
	var s: float = clampf(u.radius / 80.0, 0.6, 1.6)
	var f0 := _feet(u)
	match name:
		"muzzle":
			return f0 + (fd * 95.0 + fd.orthogonal() * 18.0 + Vector2(0, -52.0)) * s
		"cigar":
			return f0 + (fd * 34.0 + Vector2(0, -168.0)) * s
		"launcher":
			return f0 + (fd * 90.0 + Vector2(0, -150.0)) * s
		"backblast":
			return f0 + (-fd * 80.0 + Vector2(0, -140.0)) * s
		"hand_L", "ring":   # "ring": the grenade's pin ring (sits in the left hand when the anim has no own socket)
			return f0 + (fd * 30.0 - fd.orthogonal() * 40.0 + Vector2(0, -95.0)) * s
	return f0 + Vector2(0, -100.0) * s


# ============================================================ projectiles ===

## The "mg_bullet" look: a gold tracer streak with a white-hot head and a violet sparkle wake. The look replaces the
## projectile's default drawing completely (Kits.add_look).
static func dress_bullet(p: Node2D) -> void:
	if p == null:
		return
	var t := BulletLook.new()
	p.add_child(t)


# =============================================================== previews ===

## Hover / aim previews. `kind`: "q" (path with bounces + landing 300), "w" (lock 700 + break 900), "e" (350 at the
## target or cursor), "r" (cast range + 900 area). `col` is the engine's indicator colour (grey on cooldown).
## Q: pass `path` = PackedVector2Array of the throw (start, bounce points, end) as the gameplay computes it.
static func draw_preview(n: CanvasItem, kind: String, from: Vector2, at: Vector2, col: Color, opts := {}) -> void:
	var tm := Time.get_ticks_msec() / 1000.0
	match kind:
		"q":
			var path: PackedVector2Array = opts.get("path", PackedVector2Array([from, at]))
			var r := float(opts.get("r", 300.0))
			var mn := float(opts.get("min", 200.0))
			_dashed_circle(n, from, mn, Color(col, 0.35), 1.5, 32, 0.0)   # the minimum throw
			# the throw: dashes that march toward the landing point, a tick at each wall bounce
			for i in path.size() - 1:
				var a := path[i]
				var b := path[i + 1]
				var L := a.distance_to(b)
				var dir := (b - a) / maxf(L, 0.001)
				var off := fmod(tm * 120.0, 36.0)
				var s := -36.0 + off
				while s < L:
					var s0 := maxf(s, 0.0)
					var s1 := minf(s + 20.0, L)
					if s1 > s0:
						n.draw_line(a + dir * s0, a + dir * s1, Color(col, 0.85), 4.0, true)
					s += 36.0
				if i > 0:
					n.draw_circle(a, 9.0, Color(GOLD, 0.9))
					n.draw_arc(a, 15.0, 0, TAU, 20, Color(GOLD, 0.6), 2.0, true)
			var end := path[path.size() - 1]
			_preview_disc(n, end, r, col, tm)
		"w":
			var lock := float(opts.get("lock", 700.0))
			var brk := float(opts.get("break", 900.0))
			n.draw_circle(from, lock, Color(col, 0.08))
			n.draw_arc(from, lock, 0, TAU, 96, Color(0, 0, 0, 0.35), 7.0, true)
			n.draw_arc(from, lock, 0, TAU, 96, Color(col, 0.95), 3.5, true)
			_dashed_circle(n, from, brk, Color(0, 0, 0, 0.3), 6.0, 64, tm * 0.15)
			_dashed_circle(n, from, brk, Color(LOCK, 0.8), 3.0, 64, tm * 0.15)
			var tgt = opts.get("target")
			if tgt is Unit and is_instance_valid(tgt):
				_reticle(n, tgt.global_position, tgt.radius + 18.0, 1.0, tm, Color(LOCK, 0.9), 0.5)
		"e":
			var r := float(opts.get("r", 350.0))
			var tgt = opts.get("target")
			var c := at
			if tgt is Unit and is_instance_valid(tgt):
				c = tgt.global_position
			_preview_disc(n, c, r, col, tm)
			var reach := float(opts.get("reach", 0.0))
			if reach > 0.0:
				reach_ring(n, from, reach, tm, at.distance_to(from) > reach)
			var core := float(opts.get("core", 0.0))
			if core > 0.0:   # the full-damage core (the rest of the blast deals 60%)
				_dashed_circle(n, c, core, Color(1.0, 0.95, 0.85, 0.8), 2.5, 32, tm * 0.3)
		"r":
			var rng := float(opts.get("range", 1000.0))
			var r := float(opts.get("r", 900.0))
			var c := at
			if from.distance_to(at) > rng:
				c = from + (at - from).normalized() * rng
			_preview_disc(n, c, r, col, tm)
			# the helicopter's path: it flies mostly along the outer part of the circle
			_dashed_circle(n, c, r * 0.72, Color(col, 0.45), 2.0, 48, tm * 0.25)


static func _preview_disc(n: CanvasItem, c: Vector2, r: float, col: Color, tm: float) -> void:
	n.draw_circle(c, r, Color(col, 0.15))
	n.draw_arc(c, r, 0, TAU, maxi(64, int(r / 6.0)), Color(col, 0.9), 2.5, true)
	# a slow rune tick band just inside the edge: the "spell circle"
	var ticks := clampi(int(r / 14.0), 16, 96)
	for i in ticks:
		var a := tm * 0.3 + i * TAU / ticks
		var l := 10.0 if i % 4 == 0 else 5.0
		n.draw_line(c + Vector2.from_angle(a) * (r - 4.0), c + Vector2.from_angle(a) * (r - 4.0 - l), Color(col, 0.35), 2.0)
	n.draw_circle(c, 5.0, Color(col, 0.9))


## E's lock reach (rocket effect's lock_range_max) for the aim preview.
static func _e_reach(ab: Dictionary, ctx: Dictionary) -> float:
	for fe in ab.get("effects", []):
		if fe is Dictionary and str(fe.get("type", "")) == "rocket":
			return Effects.num(fe.get("lock_range_max"), ctx, 1300.0)
	return 0.0


## E's lock reach, drawn bold: a solid red-gold ring with a soft inner band and tick marks, and a "LOCK RANGE"
## label at the top; it flares when the cursor is outside it (nothing out there can be locked).
static func reach_ring(n: CanvasItem, c: Vector2, r: float, tm: float, outside := false) -> void:
	var hot := 0.5 + 0.5 * sin(tm * 9.0) if outside else 0.0
	var col := Color(LOCK.lerp(HOT, hot * 0.6), 0.85 + 0.15 * hot)
	for k in 4:   # inner band: a soft gradient just inside the edge
		n.draw_arc(c, r - 6.0 - k * 7.0, 0, TAU, 128, Color(col, 0.10 - k * 0.022), 8.0, true)
	n.draw_arc(c, r, 0, TAU, 128, Color(0, 0, 0, 0.45), 8.0, true)
	n.draw_arc(c, r, 0, TAU, 128, col, 4.0 + 2.0 * hot, true)
	for i in 24:
		var an := tm * 0.05 + i * TAU / 24.0
		n.draw_line(c + Vector2.from_angle(an) * r, c + Vector2.from_angle(an) * (r - 18.0), Color(col, 0.8), 3.0, true)
	var lbl := "ROCKET LOCK RANGE"
	var fs := 16
	var tw := ThemeDB.fallback_font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tp := c + Vector2(-tw * 0.5, -r - 12.0)
	n.draw_string_outline(ThemeDB.fallback_font, tp, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.8))
	n.draw_string(ThemeDB.fallback_font, tp, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


static func _dashed_circle(n: CanvasItem, c: Vector2, r: float, col: Color, width: float, dashes: int, rot: float) -> void:
	var step := TAU / dashes
	for i in dashes:
		var a := rot + i * step
		n.draw_arc(c, r, a, a + step * 0.55, 6, col, width, true)


## Lock-on reticle: four corner brackets that close in (`tight` 0..1), a slow violet rune ring, a centre pip.
static func _reticle(n: CanvasItem, c: Vector2, r: float, tight: float, tm: float, col: Color, arcane := 1.0) -> void:
	var rr := r * (1.35 - 0.35 * tight)
	var rot := tm * (0.6 + 2.2 * tight)
	for i in 4:
		var a := rot + i * TAU / 4.0
		var p := c + Vector2.from_angle(a) * rr
		var t := Vector2.from_angle(a + PI * 0.5)
		var inward := -Vector2.from_angle(a)
		var L := 20.0 + 8.0 * tight
		n.draw_polyline(PackedVector2Array([p + t * L, p, p - t * L]), Color(0, 0, 0, col.a * 0.55), 10.0, true)
		n.draw_line(p, p + inward * (12.0 + 8.0 * tight), Color(0, 0, 0, col.a * 0.55), 8.0, true)
		n.draw_polyline(PackedVector2Array([p + t * L, p, p - t * L]), col, 5.0, true)
		n.draw_line(p, p + inward * (12.0 + 8.0 * tight), col, 4.0, true)
	if arcane > 0.0:
		var ac := Color(VIOLET, 0.55 * arcane * col.a)
		n.draw_arc(c, r * 0.85, -rot * 0.5, -rot * 0.5 + TAU * 0.8, 32, ac, 2.0, true)
		for i in 6:
			var a := -rot * 0.5 + i * TAU / 6.0
			n.draw_circle(c + Vector2.from_angle(a) * r * 0.85, 2.5, Color(VIOLET_HOT, 0.8 * arcane * col.a))


## A five-pointed star (outline points, closed): the "spell" shape of a man who learned magic from a flag.
static func star_pts(c: Vector2, r: float, inner := 0.45, rot := -PI * 0.5, sq := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := rot + i * PI / 5.0
		var rr := r if i % 2 == 0 else r * inner
		pts.append(c + Vector2(cos(a) * rr, sin(a) * rr * sq))
	return pts


## The star-in-a-circle "spell circle": a pentagram-ish star drawn as one line (the 5 points joined skipping one),
## a ring, and little stars at the tips. Used for the E reticle and the heli's ground circle.
static func spell_star(n: CanvasItem, c: Vector2, r: float, rot: float, col: Color, width: float, sq := 1.0, tips := true) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a := rot + (i * 2 % 5) * TAU / 5.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * sq))
	n.draw_polyline(pts, Color(0, 0, 0, col.a * 0.35), width + 3.0, true)
	n.draw_polyline(pts, col, width, true)
	if tips:
		for i in 5:
			var a := rot + i * TAU / 5.0
			var tp := c + Vector2(cos(a) * r, sin(a) * r * sq)
			n.draw_colored_polygon(star_pts(tp, 7.0, 0.45, -PI * 0.5, 1.0), Color(STAR_COLS[i % 3], col.a))


# ============================================================ one-shot emitters ===
## CPUParticles2D builder used by the big one-shots. o keys: tex, mat, amount, life, explo, radius (sphere emission),
## dir, spread, v (min, max), grav, damp, scale (min, max), curve [[t, v]...], cols [Color...], offs [float...],
## angle (rand rotation), spin (deg/s), align, add, local, radial, tangential, anim (flipbook speed), z.
static func burst(parent: Node, pos: Vector2, o: Dictionary) -> CPUParticles2D:
	if parent == null or not parent.is_inside_tree():
		return null
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = bool(o.get("one_shot", true))
	p.explosiveness = float(o.get("explo", 0.95))
	p.amount = maxi(int(o.get("amount", 8)), 1)
	p.lifetime = float(o.get("life", 0.6))
	p.randomness = float(o.get("rand", 0.35))
	p.local_coords = bool(o.get("local", false))
	var t = o.get("tex")
	if t is Texture2D:
		p.texture = t
	if o.has("mat"):
		p.material = o.mat
	elif bool(o.get("add", false)):
		p.material = add_mat()
	var rad := float(o.get("radius", 0.0))
	if rad > 0.0:
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = rad
	p.direction = o.get("dir", Vector2.UP)
	p.spread = float(o.get("spread", 180.0))
	var v: Array = o.get("v", [50.0, 150.0])
	p.initial_velocity_min = float(v[0])
	p.initial_velocity_max = float(v[1])
	p.gravity = o.get("grav", Vector2.ZERO)
	var dm: Array = o.get("damp", [0.0, 0.0])
	p.damping_min = float(dm[0])
	p.damping_max = float(dm[1])
	var sc: Array = o.get("scale", [1.0, 1.0])
	p.scale_amount_min = float(sc[0])
	p.scale_amount_max = float(sc[1])
	if o.has("curve"):
		var c := Curve.new()
		for pt in o.curve:
			c.add_point(Vector2(pt[0], pt[1]))
		p.scale_amount_curve = c
	if o.has("cols"):
		var g := Gradient.new()
		var cols: Array = o.cols
		var offs: Array = o.get("offs", [])
		if offs.is_empty():
			for i in cols.size():
				offs.append(float(i) / maxf(cols.size() - 1, 1))
		g.offsets = PackedFloat32Array(offs)
		g.colors = PackedColorArray(cols)
		p.color_ramp = g
	if o.has("color"):
		p.color = o.color
	if bool(o.get("angle", false)):
		p.angle_min = 0.0
		p.angle_max = 360.0
	var spin := float(o.get("spin", 0.0))
	if spin != 0.0:
		p.angular_velocity_min = -spin
		p.angular_velocity_max = spin
	if bool(o.get("align", false)):
		p.particle_flag_align_y = true
	var ra: Array = o.get("radial", [0.0, 0.0])
	p.radial_accel_min = float(ra[0])
	p.radial_accel_max = float(ra[1])
	var ta: Array = o.get("tangential", [0.0, 0.0])
	p.tangential_accel_min = float(ta[0])
	p.tangential_accel_max = float(ta[1])
	if o.has("anim"):
		p.anim_speed_min = float(o.anim)
		p.anim_speed_max = float(o.anim)
		if bool(o.get("anim_offset", false)):
			p.anim_offset_min = 0.0
			p.anim_offset_max = 0.15
	p.z_index = int(o.get("z", 0))
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent.add_child(p)
	p.emitting = true
	if p.one_shot:
		parent.get_tree().create_timer(p.lifetime + 0.5, false).timeout.connect(p.queue_free)
	return p


## The big explosion shared by Q (r 300) and E (r 350, `big`): white flash, rolling fireballs, shock ring at the true
## radius, a summoning sigil burst (the arcane layer), smoke column, debris, sparks, embers and a scorch decal.
## big = E's rocket: a tall fire column, a red blast ring and (core > 0) a white inner ring for the full-damage core.
## not big = Q's grenade: a low, flat frag burst - less fire, a spray of shrapnel streaks along the ground, a party
## popper of confetti (his "Fireball"), a gold ring.
static func explosion(w: World, p: Vector2, r: float, big: bool, core := 0.0) -> void:
	var top := w.fx_layer
	var under: Node = w.under_layer if w.under_layer != null else w.fx_layer
	var k := 1.25 if big else 1.0
	# 1) light: a blinding white-gold core and a big warm bloom
	Vfx.flash(top, p, Color(WHITE_HOT, 1.0), r * 0.3 * k, 0.14, null, 1.3)
	Vfx.flash(top, p, Color(ORANGE, 0.35), r * 0.7, 0.25, null, 1.1)
	# 2) fire: a white-hot pop, then a cluster of rolling flipbook fireballs thrown out to ~70% of the radius that
	#    burn out fast into soot (an additive copy on top for the first instant keeps the core blinding)
	var fire := tex("fire")
	burst(top, p + Vector2(0, -10), {"tex": fire, "mat": anim_mat(8, 4), "amount": int(16 * k) if big else 7, "life": 0.8 * k, "explo": 1.0,
		"radius": r * 0.15, "dir": Vector2.UP, "spread": 180.0, "v": [r * 0.6, r * 1.5], "damp": [r * 1.6, r * 2.2],
		"grav": Vector2(0, -90), "scale": [r / 330.0, r / 210.0], "curve": [[0.0, 0.3], [0.15, 1.0], [1.0, 1.35]],
		"angle": true, "spin": 60.0, "anim": 1.0, "z": 2})
	burst(top, p + Vector2(0, -30), {"tex": fire, "mat": anim_mat(8, 4), "amount": 3, "life": 0.85 * k, "explo": 1.0,
		"radius": r * 0.06, "v": [0.0, 40.0], "grav": Vector2(0, -120), "scale": [r / 175.0, r / 150.0],
		"curve": [[0.0, 0.4], [0.15, 1.0], [1.0, 1.15]], "angle": true, "spin": 30.0, "anim": 1.0, "z": 3})
	burst(top, p + Vector2(0, -20), {"tex": fire, "mat": anim_mat(8, 4, true), "amount": 5, "life": 0.32, "explo": 1.0,
		"radius": r * 0.14, "v": [0.0, 80.0], "scale": [r / 200.0, r / 150.0], "curve": [[0.0, 0.6], [1.0, 1.2]],
		"angle": true, "anim": 2.6, "cols": [Color(1, 1, 1, 1), Color(1, 1, 1, 0.0)], "z": 4})
	# 3) the shock ring: travels out to exactly r (the real hit area), then holds as a crisp ring (MgLayer draws it)
	Vfx.flash(top, p, Color(HOT, 0.75), r * 1.0, 0.28, tex("ring"), 1.0)
	# 4) arcane: the summoning sigil flashes violet under the blast and spins out
	var lay := layer(w)
	if lay != null:
		lay.ring(p, r, 0.55 if not big else 0.7, GOLD if not big else Color(1.0, 0.25, 0.15), big)
		if big and core > 0.0:
			lay.ring(p, core, 0.8, Color(1.0, 0.95, 0.85), true)
		if not big:
			lay.confetti(p + Vector2(0, -20), 22, r * 1.3)
		lay.decal(p, r * (1.0 if big else 0.85), 5.0)
	if big:
		# the rocket's column: fire punched straight up out of the core
		burst(top, p + Vector2(0, -20), {"tex": fire, "mat": anim_mat(8, 4), "amount": 8, "life": 0.9, "explo": 1.0,
			"radius": maxf(core, r * 0.2) * 0.3, "dir": Vector2.UP, "spread": 14.0, "v": [r * 1.2, r * 2.2], "damp": [r * 2.0, r * 2.6],
			"grav": Vector2(0, -60), "scale": [r / 260.0, r / 180.0], "curve": [[0.0, 0.4], [0.2, 1.0], [1.0, 1.4]],
			"angle": true, "spin": 40.0, "anim": 1.0, "z": 3})
	else:
		# the grenade's frag: shrapnel streaks skimming flat along the ground out to the edge
		burst(top, p, {"tex": tex("streak"), "add": true, "amount": 26, "life": 0.4, "explo": 1.0,
			"radius": r * 0.05, "spread": 180.0, "v": [r * 2.4, r * 3.4], "damp": [r * 3.0, r * 4.0], "grav": Vector2(0, 0),
			"scale": [0.2, 0.35], "align": true, "cols": [WHITE_HOT, Color(1.0, 0.85, 0.5, 0.8), Color(0.8, 0.7, 0.6, 0.0)], "z": 2})
	# 5) smoke column: dark, slow, lit puffs that rise and spread
	var smoke := tex("smoke")
	burst(top, p, {"tex": smoke, "mat": anim_mat(4, 2), "amount": int(10 * k), "life": 1.05, "explo": 0.85,
		"radius": r * 0.35, "dir": Vector2.UP, "spread": 60.0, "v": [40.0, 120.0], "damp": [20.0, 40.0],
		"grav": Vector2(0, -55), "scale": [r / 170.0, r / 105.0], "curve": [[0.0, 0.5], [0.4, 1.0], [1.0, 1.5]],
		"angle": true, "spin": 25.0, "anim": 0.0, "anim_offset": true, "z": 1,
		"cols": [Color(0.62, 0.56, 0.5, 0.0), Color(0.62, 0.56, 0.5, 0.35), Color(0.58, 0.54, 0.5, 0.2), Color(0.55, 0.52, 0.5, 0.0)],
		"offs": [0.0, 0.12, 0.5, 1.0]})
	# a low ring of ground dust pushed outward along the floor
	burst(under, p, {"tex": tex("smoke"), "mat": anim_mat(4, 2), "amount": int(18 * k), "life": 1.2, "explo": 1.0,
		"radius": r * 0.3, "v": [10.0, 40.0], "radial": [r * 1.6, r * 2.4], "damp": [r * 1.6, r * 2.2],
		"scale": [r / 260.0, r / 170.0], "curve": [[0.0, 0.6], [1.0, 1.4]], "angle": true, "spin": 40.0,
		"anim": 0.0, "anim_offset": true, "color": Color(0.74, 0.65, 0.52),
		"cols": [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.0)], "offs": [0.0, 0.1, 1.0]})
	# 6) debris: dirt clods and shrapnel arcing out and falling back, plus hot sparks streaking away
	burst(top, p, {"amount": int(22 * k), "life": 0.9, "explo": 1.0, "radius": r * 0.15, "dir": Vector2.UP,
		"spread": 75.0, "v": [300.0, 700.0 * k], "grav": Vector2(0, GRAV), "scale": [3.0, 7.0], "angle": true,
		"spin": 400.0, "color": DIRT.darkened(0.2), "cols": [Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)],
		"offs": [0.0, 0.85, 1.0], "z": 2})
	burst(top, p, {"tex": tex("streak"), "add": true, "amount": int(14 * k), "life": 0.55, "explo": 1.0,
		"radius": r * 0.1, "spread": 180.0, "v": [500.0, 1000.0 * k], "damp": [900.0, 1400.0], "grav": Vector2(0, 600),
		"scale": [0.25, 0.45], "align": true, "cols": [WHITE_HOT, Color(1.0, 0.9, 0.5, 0.9), Color(1.0, 0.75, 0.3, 0.0)], "z": 3})
	burst(top, p, {"tex": Vfx.glow(), "add": true, "amount": int(16 * k), "life": 1.6, "explo": 0.6,
		"radius": r * 0.4, "dir": Vector2.UP, "spread": 50.0, "v": [40.0, 150.0], "grav": Vector2(0, -50),
		"tangential": [-40.0, 40.0], "scale": [0.08, 0.18],
		"cols": [Color(HOT, 0.0), Color(HOT, 1.0), Color(ORANGE, 0.8), Color(EMBER, 0.0)], "offs": [0.0, 0.1, 0.6, 1.0], "z": 3})
	# violet motes drifting up out of the smoke (subtle)
	burst(top, p, {"tex": tex("flare"), "add": true, "amount": int(10 * k), "life": 1.4, "explo": 0.5,
		"radius": r * 0.55, "dir": Vector2.UP, "spread": 30.0, "v": [30.0, 90.0], "scale": [0.08, 0.16],
		"angle": true, "spin": 90.0,
		"cols": [Color(VIOLET_HOT, 0.0), Color(VIOLET_HOT, 0.9), Color(VIOLET, 0.0)], "offs": [0.0, 0.25, 1.0], "z": 3})
	if lay != null:
		lay.stars(p + Vector2(0, -20), 7 if big else 5, r * 1.1, 0.9, 14.0)
	w.shake_at(p, 9.0 if big else 6.5)


# ============================================================== the layer ===

## One per world. Holds the lightweight particles/records, the per-Margulon states, and the persistent pieces
## (grenades, helicopters, rocket looks that follow a state). Its three children draw: Ground (under units),
## Body (normal blend, above units) and Glow (additive).
class MgLayer extends Node2D:
	var world: World
	var ground: MgCanvas
	var body: MgCanvas
	var glow: MgCanvas
	var parts: Array = []        # lightweight particles, see _spawn()
	var states := {}             # caster net_id -> last mg_state dict
	var _cigar_t := {}           # unit id -> time of the next cigar puff
	var _w_t := {}               # caster id -> W bookkeeping
	var _steam := {}             # caster id -> steam time left (W recast end animation)
	var _ev_lo := 0
	var _ev_last := {}           # champion id -> "clip:frame" last handled for clip events
	var _steam_last := {}        # caster id -> "clip:frame" last seen (sweep-frame puffs fire once per entry)
	var _steam_puffs := {}       # caster id -> big puffs already done in this window (0..2)
	var _steam_dur := {}         # caster id -> its total (the punish window), for the fading barrel glow
	var _t := 0.0

	func _ready() -> void:
		z_index = 2
		ground = MgCanvas.new()
		ground.lay = self
		ground.which = 0
		ground.z_index = -1
		(world.under_layer if world.under_layer != null else world.fx_layer).add_child(ground)
		body = MgCanvas.new()
		body.lay = self
		body.which = 1
		body.z_index = 3
		add_child(body)
		glow = MgCanvas.new()
		glow.lay = self
		glow.which = 2
		glow.z_index = 4
		glow.material = Vfx.add_material()
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()

	# ------------------------------------------------------------ particles --
	## p: pos, v: velocity, z/vz: height above the ground (drawn as -y) and its speed, g: gravity on vz,
	## life, t, tex, reg (Rect2, empty = whole), s0/s1 size (px, start/end), c0/c1 colours, rot, av (spin),
	## drag, layer 0/1/2, bounce (restitution; a casing), stretch (velocity-aligned length factor), kind.
	func spawn(d: Dictionary) -> void:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		d["t"] = 0.0
		if not d.has("z"):
			d["z"] = 0.0
		parts.append(d)

	func _process(delta: float) -> void:
		if not is_instance_valid(world):
			return
		_t += delta
		var i := 0
		while i < parts.size():
			var q: Dictionary = parts[i]
			q.t += delta
			if q.t >= q.life:
				parts.remove_at(i)
				continue
			var v: Vector2 = q.get("v", Vector2.ZERO)
			var dr: float = q.get("drag", 0.0)
			if dr > 0.0:
				v *= maxf(0.0, 1.0 - dr * delta)
			v += q.get("acc", Vector2.ZERO) * delta
			q.v = v
			q.p += v * delta
			if q.has("vz"):
				q.vz -= float(q.get("g", GRAV)) * delta
				q.z += q.vz * delta
				if q.z < 0.0:
					var b: float = q.get("bounce", 0.0)
					if b > 0.0 and q.vz < -60.0:
						q.z = 0.0
						q.vz = -q.vz * b
						q.v = v * 0.55
						q.av = float(q.get("av", 0.0)) * 0.5
						if q.has("tink"):
							_tink(q.p)
					else:
						q.z = 0.0
						q.vz = 0.0
						q.v = v * 0.8
			q.rot = float(q.get("rot", 0.0)) + float(q.get("av", 0.0)) * delta
			i += 1
		_update_states(delta)
		ground.queue_redraw()
		body.queue_redraw()
		glow.queue_redraw()

	## An event frame in [_ev_lo, fr] (see the clip event loop in _update_states).
	func _ev(list, fr: int) -> bool:
		if list is int or list is float:   # a single frame: "pin": 7
			return int(list) >= _ev_lo and int(list) <= fr
		if list is Array:
			for x in list:
				if int(x) >= _ev_lo and int(x) <= fr:
					return true
		return false

	static func _on_frame(list, fr: int) -> bool:
		if list is Array:
			for x in list:
				if int(x) == fr:
					return true
		return false

	## Zippo flame at the cigar: a small flickering teardrop of fire, a hot glow, a spark or two. One per lit frame
	## (lives a little longer than a frame so the flame reads as continuous).
	func _zippo(c: Unit, hand: Vector2) -> void:
		spawn({"p": hand + Vector2(randf_range(-2, 2), -10), "v": Vector2(0, -12), "life": 0.16, "tex": MargulonFx.tex("flare"),
			"s0": 46.0 * randf_range(0.85, 1.15), "s1": 26.0, "rot": randf_range(-0.2, 0.2), "c0": Color(1.0, 0.88, 0.45, 1.0), "c1": Color(ORANGE, 0.3), "layer": 2})
		spawn({"p": hand + Vector2(0, -16), "life": 0.16, "tex": Vfx.glow(), "s0": 70.0, "s1": 60.0,
			"c0": Color(1.0, 0.7, 0.3, 0.8), "c1": Color(ORANGE, 0.2), "layer": 2})
		spawn({"p": hand + Vector2(0, -4), "life": 0.14, "tex": Vfx.glow(), "s0": 10.0, "s1": 8.0,
			"c0": Color(0.55, 0.7, 1.0, 0.9), "c1": Color(0.4, 0.55, 1.0, 0.0), "layer": 2})   # the blue base of the flame
		if randf() < 0.4:
			spawn({"p": hand + Vector2(0, -14), "v": Vector2(randf_range(-30, 30), randf_range(-90, -50)), "drag": 2.0,
				"acc": Vector2(0, 200), "life": 0.35, "tex": MargulonFx.tex("streak"), "s0": 7.0, "s1": 2.0, "stretch": 0.05,
				"c0": Color(HOT, 1.0), "c1": Color(EMBER, 0.0), "layer": 2})

	## A fat, slow exhale: a big rolling cloud forward and up from the mouth, one ring, and the ember flaring.
	func _exhale(c: Unit, cp: Vector2, k := 1.0) -> void:
		var fd := Vector2.from_angle(c.face_angle)
		for j in maxi(int(4 * k), 2):   # two drags per recall loop: fat but not a fog bank
			spawn({"p": cp + Vector2(randf_range(-6, 6), randf_range(-4, 4)),
				"v": Vector2(fd.x * randf_range(40.0, 90.0) + randf_range(-25.0, 25.0), randf_range(-60.0, -25.0)),
				"drag": 0.9, "acc": Vector2(0, -18), "life": 1.8, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4,
				"rows": 2, "frame": randi() % 8, "s0": 22.0 * k, "s1": 120.0 * k, "c0": Color(0.88, 0.86, 0.84, 0.0),
				"cm": Color(0.88, 0.86, 0.84, 0.6), "c1": Color(0.82, 0.82, 0.82, 0.0), "rot": randf() * TAU,
				"av": randf_range(-0.6, 0.6), "layer": 1})
		spawn({"p": cp + Vector2(fd.x * 20.0, -10.0), "v": Vector2(fd.x * 40.0, -40.0), "life": 1.4, "tex": MargulonFx.tex("ring"),
			"s0": 14.0, "s1": 70.0, "squash": 0.6, "c0": Color(0.9, 0.88, 0.86, 0.55), "c1": Color(0.9, 0.88, 0.86, 0.0), "layer": 1})
		spawn({"p": cp, "life": 0.5, "tex": Vfx.glow(), "s0": 40.0, "s1": 16.0, "c0": Color(HOT, 0.9), "c1": Color(ORANGE, 0.0), "layer": 2})

	func _tink(p: Vector2) -> void:
		# a casing hits the ground: a tiny bright glint
		spawn({"p": p, "life": 0.12, "tex": MargulonFx.tex("flare"), "s0": 14.0, "s1": 4.0,
			"c0": Color(GOLD, 0.9), "c1": Color(GOLD, 0.0), "layer": 2})

	# --------------------------------------------------------------- events --
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		match k:
			"burst":
				_burst(d)
			"shot":
				_shot(d)
			"hit":
				var u := MargulonFx.unit(d.get("u"))
				var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
				if u != null:   # on the body, on the side the bullet came from, at chest height
					p = u.global_position - dir * u.radius * 0.45 + Vector2(randf_range(-8, 8), -u.radius * 0.55 + randf_range(-10, 10))
				_hit(p, dir, bool(d.get("crit", false)), str(d.get("on", "champion")), bool(d.get("blocked", false)))
			"q_pin":
				_q_pin(d)
			"q_throw":
				var pts: PackedVector2Array = PackedVector2Array(d.get("pts", PackedVector2Array([p])))
				var dur := float(d.get("dur", 1.0))
				# The blast marker only shows once the grenade has landed (q_land); in flight the grenade carries its
				# own small hitbox circle (OrdLook.draw_grenade, radius hw).
				spawn({"p": pts[pts.size() - 1], "kind": "q_mark", "r": float(d.get("r", 300.0)), "life": dur + 0.25,
					"dur": dur, "c0": ORANGE, "o": int(d.get("o", -1)), "layer": 0, "wait": true})
				var go := MargulonFx.ord(d.get("o"))
				if go != null:
					go.fx_state["hw"] = float(d.get("hw", 0.0))
			"q_bounce":
				var o := MargulonFx.ord(d.get("o"))
				_bounce(p - Vector2(0, OrdLook.grenade_z(o) if o != null else 0.0))
			"q_hit":   # the grenade bonks a champion in flight: clang, then cartoon stun stars for the 0.75 s stun
				var hu := MargulonFx.unit(d.get("u"))
				var hp: Vector2 = p if hu == null else hu.global_position + Vector2(0, -hu.radius * 0.6)
				spawn({"p": hp, "life": 0.14, "tex": MargulonFx.tex("flare"), "s0": 90.0, "s1": 30.0, "rot": PI / 4.0,
					"c0": Color(1, 1, 1, 1), "c1": Color(GOLD, 0.0), "layer": 2})
				spawn({"p": hp, "life": 0.3, "tex": MargulonFx.tex("ring"), "s0": 20.0, "s1": 110.0,
					"c0": Color(1, 1, 1, 0.9), "c1": Color(GOLD, 0.0), "layer": 2})
				stars(hp, 6, 260.0, 0.6, 14.0)
				if hu != null:
					spawn({"p": hp, "kind": "orbit", "u": hu.net_id, "life": 0.75, "c0": Color(1, 1, 1, 1),
						"c1": Color(1, 1, 1, 0.6), "layer": 1})
				world.shake_at(hp, 4.0)
			"q_land":   # it lands and hops: a dirt puff, and the marker's fuse restarts with the real fuse time
				_bounce(p)
				var fuse := float(d.get("fuse", 0.6))
				var hop_to: Vector2 = d.get("to", p)
				for q in parts:
					if str(q.get("kind", "")) == "q_mark":
						q.p = hop_to
						q.wait = false
						q.f0 = q.t
						q.dur = fuse
						q.life = q.t + fuse + 0.3
			"e_ignite":   # the kicked-out rocket hangs a beat, then the jet lights
				var ro := MargulonFx.ord(d.get("o"))
				var ip: Vector2 = p
				var idir := Vector2.RIGHT
				if ro != null:
					ro.fx_state["lit"] = true
					idir = Vector2.from_angle(ro.ang)
					ip = ro.global_position + OrdLook.rocket_up(ro) - idir * 40.0
				# the motor lights: a hard white pop, a flame lash backwards, a ring of thrust smoke and a kick
				Vfx.flash(world.fx_layer, ip, Color(WHITE_HOT, 1.0), 140.0, 0.18)
				spawn({"p": ip, "life": 0.18, "tex": MargulonFx.tex("flash"), "reg": MargulonFx.region(MargulonFx.tex("flash"), randi() % 4, 4),
					"s0": 240.0, "s1": 180.0, "c0": Color.WHITE, "c1": Color(1, 1, 1, 0.0), "rot": idir.angle() + PI,
					"pivot_x": 30.0 / 128.0, "layer": 2})
				spawn({"p": ip, "life": 0.2, "tex": MargulonFx.tex("flare"), "s0": 150.0, "s1": 30.0, "rot": PI / 4.0,
					"c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
				spawn({"p": ip, "life": 0.4, "tex": MargulonFx.tex("ring"), "s0": 20.0, "s1": 170.0, "squash": 0.5,
					"rot": idir.angle(), "c0": Color(1.0, 0.95, 0.85, 0.9), "c1": Color(0.9, 0.85, 0.8, 0.0), "layer": 2})
				MargulonFx.burst(world.fx_layer, ip, {"tex": MargulonFx.tex("fire"), "mat": MargulonFx.anim_mat(8, 4), "amount": 8,
					"life": 0.35, "explo": 1.0, "dir": -idir, "spread": 20.0, "v": [300.0, 600.0], "damp": [800.0, 1100.0],
					"scale": [0.3, 0.55], "curve": [[0.0, 0.6], [1.0, 1.2]], "angle": true, "anim": 1.0, "z": 2})
				MargulonFx.burst(world.fx_layer, ip, {"tex": MargulonFx.tex("smoke"), "mat": MargulonFx.anim_mat(4, 2), "amount": 16,
					"life": 1.2, "explo": 1.0, "dir": -idir, "spread": 70.0, "v": [150.0, 420.0], "damp": [300.0, 500.0],
					"grav": Vector2(0, -18), "scale": [0.45, 0.9], "curve": [[0.0, 0.4], [0.3, 1.0], [1.0, 1.8]], "angle": true,
					"anim": 0.0, "anim_offset": true,
					"cols": [Color(1.0, 0.85, 0.6, 0.0), Color(0.88, 0.86, 0.82, 0.4), Color(0.8, 0.8, 0.8, 0.4), Color(0.7, 0.7, 0.7, 0.0)],
					"offs": [0.0, 0.07, 0.5, 1.0]})
				world.shake_at(ip, 6.0)
			"q_boom":
				_clear_marks()
				MargulonFx.explosion(world, p, float(d.get("r", 300.0)), false)
			"w_on":
				_w_on(d)
			"w_off":
				_w_off(d)
			"w_end":
				_steam[int(d.get("c", -1))] = float(d.get("dur", 1.0))
				_steam_dur[int(d.get("c", -1))] = float(d.get("dur", 1.0))
				_steam_puffs.erase(int(d.get("c", -1)))
			"e_aim":
				_e_aim(d)
			"e_lock":
				_e_lock(d)
			"e_fire":
				_e_fire(d)
			"e_boom":
				MargulonFx.explosion(world, p, float(d.get("r", 350.0)), true, float(d.get("core", 0.0)))
			"e_cancel":   # launcher put away without a shot: a small puff and a glint off the tube
				var u := MargulonFx.unit(d.get("c"))
				if u != null:
					var lp := u.global_position + MargulonFx.socket(u, "launcher")
					spawn({"p": lp, "life": 0.18, "tex": MargulonFx.tex("flare"), "s0": 30.0, "s1": 8.0, "rot": PI / 4.0,
						"c0": Color(1, 1, 1, 0.9), "c1": Color(VIOLET, 0.0), "layer": 2})
					for j in 3:
						spawn({"p": lp + Vector2(randf_range(-8, 8), 0), "v": Vector2(randf_range(-30.0, 30.0), -40.0),
							"drag": 1.0, "life": 0.7, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2,
							"frame": randi() % 8, "s0": 14.0, "s1": 36.0, "c0": Color(0.8, 0.78, 0.76, 0.4),
							"c1": Color(0.7, 0.7, 0.7, 0.0), "rot": randf() * TAU, "layer": 1})
			"e_recover":
				var u := MargulonFx.unit(d.get("c"))
				if u != null:
					_launcher_smoke(u)
			"r_call":
				_r_call(d)
			"r_hold":   # Margulon got stunned: the pilot loses him on the radio and holds fire (a few confused stars)
				var ho := MargulonFx.ord(d.get("o"))
				var hz := float(ho.z) if ho != null else 260.0
				stars(p - Vector2(0, hz), 4, 120.0, 0.7, 10.0)
			"r_shot":
				_r_shot(d)
			"r_end":
				var ex := HeliExit.new()
				ex.ang = float(d.get("ang", 0.0))
				ex.z = float(d.get("z", 260.0))
				world.fx_layer.add_child(ex)
				ex.global_position = p

	func set_state(d: Dictionary) -> void:
		states[int(d.get("c", 0))] = d

	func _clear_marks() -> void:
		for q in parts:
			if str(q.get("kind", "")) == "q_mark":
				q.life = minf(q.life, q.t + 0.05)

	# ----------------------------------------------------------------- AA ----
	func _shot(d: Dictionary) -> void:
		var from: Vector2 = d.get("from", d.get("p", Vector2.ZERO))
		var to: Vector2 = d.get("to", from + Vector2.RIGHT)
		var dir := (to - from).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var i := int(d.get("i", 0))
		var crit := bool(d.get("crit", false))
		muzzle_flash(from, dir, 1.15 if crit else 1.0, i)
		# brass casing ejected to the gun's right, bouncing on the ground
		var side := dir.orthogonal() if dir.x >= 0.0 else -dir.orthogonal()
		var ground_y := 50.0   # muzzle height above the feet
		var u := MargulonFx.unit(d.get("c"))
		if u != null:
			ground_y = clampf(u.global_position.y + u.radius * 0.25 - from.y, 10.0, 160.0)
		spawn({"p": from + Vector2(0, ground_y) - dir * 30.0, "z": ground_y + 8.0,
			"v": side * randf_range(90.0, 170.0) - dir * randf_range(20.0, 70.0), "vz": randf_range(260.0, 380.0),
			"g": GRAV, "bounce": 0.38, "drag": 1.2, "life": randf_range(1.3, 1.8), "tex": MargulonFx.tex("casing"),
			"frames": 4, "fps": 22.0, "s0": 28.0, "s1": 28.0, "c0": Color.WHITE, "c1": Color(1, 1, 1, 0.0), "fade": 0.75,
			"rot": randf() * TAU, "av": randf_range(-14.0, 14.0), "layer": 1, "shadow": true, "tink": true})
		# "mana-charged" brass: a violet glow that rides the casing (same physics, so it follows exactly)
		var cas: Dictionary = parts[parts.size() - 1]
		var mg: Dictionary = cas.duplicate()
		mg.erase("frames"); mg.erase("shadow"); mg.erase("tink")
		mg.tex = Vfx.glow()
		mg.s0 = 30.0
		mg.s1 = 18.0
		mg.c0 = Color(VIOLET_HOT, 0.7)
		mg.c1 = Color(VIOLET, 0.0)
		mg.layer = 2
		mg.erase("fade")
		parts.append(mg)
		# a thin wisp of barrel smoke
		if i == 3 or randf() < 0.35:
			spawn({"p": from + dir * 6.0, "v": dir * 50.0 + Vector2(0, -35.0), "drag": 1.5, "acc": Vector2(0, -30.0),
				"life": 0.9, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2, "frame": randi() % 8,
				"s0": 18.0, "s1": 46.0, "c0": Color(0.75, 0.73, 0.72, 0.4), "c1": Color(0.6, 0.6, 0.6, 0.0),
				"rot": randf() * TAU, "av": randf_range(-1.0, 1.0), "layer": 1})

	## Minigun muzzle flash: an oriented flash sprite, a hot star, and every other shot a tiny violet rune glint.
	func muzzle_flash(at: Vector2, dir: Vector2, s := 1.0, i := 0) -> void:
		var fl := MargulonFx.tex("flash")
		spawn({"p": at - dir * 6.0, "life": 0.11, "tex": fl, "reg": MargulonFx.region(fl, randi() % 4, 4),
			"s0": 150.0 * s, "s1": 110.0 * s, "c0": Color(1, 1, 1, 1), "c1": Color(1, 1, 1, 0.2), "rot": dir.angle(),
			"pivot_x": 30.0 / 128.0, "layer": 2})
		spawn({"p": at, "life": 0.1, "tex": MargulonFx.tex("flare"), "s0": 84.0 * s, "s1": 44.0 * s,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "rot": randf() * 0.5, "layer": 2})
		spawn({"p": at, "life": 0.12, "tex": Vfx.glow(), "s0": 120.0 * s, "s1": 150.0 * s,
			"c0": Color(ORANGE, 0.45), "c1": Color(ORANGE, 0.0), "layer": 2})
		if i % 4 == 3:   # the odd fleck of party glitter off the barrel ("magic missiles", sure)
			confetti(at, 2, 120.0)

	func _hit(p: Vector2, dir: Vector2, crit: bool, on: String, blocked := false) -> void:
		var n := 9 if crit else 6
		if on == "structure":
			n += 3   # metal and stone: more sparks, no flesh puff
		for j in n:
			var a := dir.angle() + PI + randf_range(-1.2, 1.2)
			spawn({"p": p, "v": Vector2.from_angle(a) * randf_range(300.0, 620.0), "drag": 5.0, "acc": Vector2(0, 600),
				"life": randf_range(0.18, 0.3), "tex": MargulonFx.tex("streak"), "s0": 22.0, "s1": 8.0, "stretch": 0.08,
				"c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.12, "tex": MargulonFx.tex("flare"), "s0": 64.0 if crit else 48.0, "s1": 14.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "rot": randf() * 1.5, "layer": 2})
		spawn({"p": p, "life": 0.14, "tex": Vfx.glow(), "s0": 70.0, "s1": 90.0,
			"c0": Color(GOLD, 0.5), "c1": Color(ORANGE, 0.0), "layer": 2})
		if on != "structure":
			spawn({"p": p, "v": -dir * 30.0, "life": 0.35, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4,
				"rows": 2, "frame": randi() % 8, "s0": 14.0, "s1": 32.0, "c0": Color(0.8, 0.78, 0.76, 0.45),
				"c1": Color(0.7, 0.7, 0.7, 0.0), "rot": randf() * TAU, "layer": 1})
		if blocked:
			# a bullet that hit something in the way: a sharp white ricochet star so the block reads
			spawn({"p": p, "life": 0.14, "tex": MargulonFx.tex("flare"), "s0": 44.0, "s1": 14.0, "rot": PI / 4.0,
				"c0": Color(1, 1, 1, 1.0), "c1": Color(HOT, 0.0), "layer": 2})
		if crit or randf() < 0.3:
			stars(p, 2 if not crit else 5, 220.0, 0.45, 10.0)
		if crit:
			spawn({"p": p, "life": 0.22, "tex": MargulonFx.tex("flare"), "s0": 30.0, "s1": 95.0,
				"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "rot": PI / 4.0, "layer": 2})
			spawn({"p": p, "life": 0.3, "tex": MargulonFx.tex("ring"), "s0": 20.0, "s1": 90.0,
				"c0": Color(VIOLET_HOT, 0.8), "c1": Color(VIOLET, 0.0), "layer": 2})

	# ------------------------------------------------------------------- Q ---
	func _q_pin(d: Dictionary) -> void:
		var u := MargulonFx.unit(d.get("c"))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var dir := Vector2.RIGHT
		if u != null:   # p is his position: the pin comes out at the left hand
			p = u.global_position + MargulonFx.socket(u, "hand_L")
			dir = Vector2.from_angle(u.face_angle)
		if u != null and MargulonFx.clip_has_event("cast_q", "pin_spit"):
			rune_ring(p, 20.0, 80.0, 0.45, VIOLET_HOT, 8)   # the yank glint and the pin spit follow on the clip's frames
			return
		for j in 6:
			spawn({"p": p, "v": Vector2.from_angle(randf() * TAU) * randf_range(120.0, 260.0) + Vector2(0, -60),
				"drag": 4.0, "acc": Vector2(0, 600), "life": 0.25, "tex": MargulonFx.tex("streak"), "s0": 10.0,
				"s1": 3.0, "stretch": 0.06, "c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})
		# the pin ring flies off and bounces once
		spawn({"p": p + Vector2(0, 95.0), "z": 95.0, "v": -dir * 120.0 + dir.orthogonal() * 60.0, "vz": 380.0,
			"g": GRAV, "bounce": 0.3, "drag": 1.0, "life": 1.1, "kind": "pin", "s0": 9.0, "s1": 9.0,
			"c0": Color(BRASS, 1.0), "c1": Color(BRASS, 0.0), "fade": 0.7, "layer": 1, "shadow": true})
		confetti(p, 8, 160.0)
		rune_ring(p, 20.0, 95.0, 0.55, VIOLET_HOT, 8)
		stars(p, 4, 160.0, 0.55, 10.0)
		spawn({"p": p, "life": 0.14, "tex": MargulonFx.tex("flare"), "s0": 40.0, "s1": 12.0,
			"c0": Color(GOLD, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})

	## Q clip "yank" frame: the pin ring catches the light. A big white 4-point glint with a gold halo, readable at
	## game zoom in one beat, plus a couple of tiny sparks off the ring.
	func _q_glint(u: Unit) -> void:
		var p := u.global_position + MargulonFx.socket(u, "ring")
		spawn({"p": p, "life": 0.26, "tex": MargulonFx.tex("flare"), "s0": 78.0, "s1": 16.0, "rot": PI / 4.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.2, "tex": MargulonFx.tex("flare"), "s0": 44.0, "s1": 10.0, "rot": 0.0,
			"c0": Color(1, 1, 1, 1.0), "c1": Color(WHITE_HOT, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.3, "tex": Vfx.glow(), "s0": 26.0, "s1": 60.0, "c0": Color(GOLD, 0.9),
			"c1": Color(GOLD, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.22, "tex": MargulonFx.tex("ring"), "s0": 8.0, "s1": 52.0, "c0": Color(GOLD, 0.95),
			"c1": Color(GOLD, 0.0), "layer": 2})
		for j in 3:
			spawn({"p": p, "v": Vector2.from_angle(randf() * TAU) * randf_range(90.0, 170.0), "drag": 4.0,
				"acc": Vector2(0, 500), "life": 0.2, "tex": MargulonFx.tex("streak"), "s0": 9.0, "s1": 3.0,
				"stretch": 0.06, "c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})

	## Q clip "pin_spit" frame: he spits the pin. A spark burst at the mouth and the brass pin + ring flicking off
	## sideways, spinning, bouncing once on the ground with a glint.
	func _q_spit(u: Unit) -> void:
		# the mouth: the cigar sits in its corner, the tip socket is a bit out in front of it
		var mp := u.global_position + MargulonFx.socket(u, "cigar").lerp(MargulonFx.socket(u, "head"), 0.35)
		var dir := Vector2.from_angle(u.face_angle)
		var side := dir.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
		var h: float = maxf(u.global_position.y - mp.y, 40.0)   # mouth height above the feet: the pin falls from there
		for j in 8:
			spawn({"p": mp, "v": (side * 0.6 + Vector2.from_angle(randf() * TAU)).normalized() * randf_range(140.0, 300.0),
				"drag": 4.0, "acc": Vector2(0, 600), "life": 0.24, "tex": MargulonFx.tex("streak"), "s0": 11.0,
				"s1": 3.0, "stretch": 0.06, "c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		spawn({"p": mp, "life": 0.16, "tex": MargulonFx.tex("flare"), "s0": 52.0, "s1": 12.0, "rot": PI / 4.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})
		spawn({"p": mp + Vector2(0, h), "z": h, "v": side * 190.0 - dir * 60.0, "vz": 300.0, "g": GRAV,
			"bounce": 0.35, "drag": 0.8, "life": 1.3, "kind": "pin", "s0": 16.0, "s1": 16.0, "spin": 14.0,
			"c0": Color(BRASS, 1.0), "c1": Color(BRASS, 0.0), "fade": 0.75, "layer": 1, "shadow": true})
		stars(mp, 3, 140.0, 0.45, 9.0)

	# ------------------------------------------------------------------- W ---
	func _w_on(d: Dictionary) -> void:
		var t := MargulonFx.unit(d.get("t"))
		if t != null:
			var c := t.global_position
			spawn({"p": c, "life": 0.35, "tex": MargulonFx.tex("ring"), "s0": (t.radius + 60.0) * 3.0,
				"s1": (t.radius + 20.0) * 2.0, "c0": Color(LOCK, 0.0), "c1": Color(LOCK, 0.9), "layer": 2})
			stars(c + Vector2(0, -t.radius * 0.5), 4, 140.0, 0.55, 10.0)
		var u := MargulonFx.unit(d.get("c"))
		if u != null:
			var m := u.global_position + MargulonFx.socket(u, "muzzle")
			for j in 10:
				spawn({"p": m, "v": Vector2.from_angle(randf() * TAU) * randf_range(80.0, 220.0), "drag": 3.0,
					"life": 0.4, "tex": MargulonFx.tex("flare"), "s0": 14.0, "s1": 4.0, "c0": Color(GOLD, 1.0),
					"c1": Color(ORANGE, 0.0), "av": 6.0, "layer": 2})

	func _w_off(d: Dictionary) -> void:
		var c := int(d.get("c", -1))
		if bool(d.get("recast", false)):
			_steam[c] = 1.0
			_steam_dur[c] = 1.0
			_steam_puffs.erase(c)
		var st: Dictionary = states.get(c, {})
		var t := MargulonFx.unit(st.get("w", d.get("t", -1)))
		if t != null:
			spawn({"p": t.global_position, "life": 0.3, "tex": MargulonFx.tex("ring"), "s0": (t.radius + 20.0) * 2.0,
				"s1": (t.radius + 70.0) * 3.0, "c0": Color(LOCK, 0.7), "c1": Color(LOCK, 0.0), "layer": 2})

	# ------------------------------------------------------------------- E ---
	func _e_fire(d: Dictionary) -> void:
		var u := MargulonFx.unit(d.get("c"))
		var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
		var from: Vector2 = d.get("from", Vector2.ZERO)
		var back: Vector2 = from - dir * 150.0
		if u != null:
			# the visual launch is always at the tube on his shoulder (the gameplay spawn point is lower)
			from = u.global_position + MargulonFx.socket(u, "launcher")
			back = u.global_position + MargulonFx.socket(u, "backblast")
			var ro := MargulonFx.ord(d.get("o"))
			if ro != null:   # the rocket's drawing starts at the tube and settles to its flight height while it coasts
				ro.fx_state["off0"] = from - (ro.global_position + Vector2(0, -OrdLook.ROCKET_Z))
		var top := world.fx_layer
		var side := dir.orthogonal()
		# MUZZLE BLAST: a white-hot flash, a fat cone of fire out of the tube mouth, a pressure ring and sparks
		Vfx.flash(top, from, Color(WHITE_HOT, 1.0), 120.0, 0.16)
		spawn({"p": from, "life": 0.14, "tex": MargulonFx.tex("flash"), "reg": MargulonFx.region(MargulonFx.tex("flash"), randi() % 4, 4),
			"s0": 260.0, "s1": 200.0, "c0": Color.WHITE, "c1": Color(1, 1, 1, 0.0), "rot": dir.angle(), "pivot_x": 30.0 / 128.0, "layer": 2})
		for k in [-1.0, 1.0]:   # two side jets off the muzzle brake
			spawn({"p": from, "life": 0.1, "tex": MargulonFx.tex("flash"), "reg": MargulonFx.region(MargulonFx.tex("flash"), randi() % 4, 4),
				"s0": 110.0, "s1": 80.0, "c0": Color(1.0, 0.85, 0.55, 1.0), "c1": Color(1.0, 0.5, 0.2, 0.0),
				"rot": (dir * 0.5 + side * k).angle(), "pivot_x": 30.0 / 128.0, "layer": 2})
		spawn({"p": from, "life": 0.22, "tex": MargulonFx.tex("ring"), "s0": 30.0, "s1": 170.0, "squash": 0.45,
			"rot": dir.angle(), "c0": Color(1.0, 0.97, 0.9, 0.85), "c1": Color(1.0, 0.9, 0.7, 0.0), "layer": 2})
		MargulonFx.burst(top, from, {"tex": MargulonFx.tex("fire"), "mat": MargulonFx.anim_mat(8, 4), "amount": 8,
			"life": 0.3, "explo": 1.0, "dir": dir, "spread": 14.0, "v": [380.0, 700.0], "damp": [900.0, 1300.0],
			"scale": [0.3, 0.5], "curve": [[0.0, 0.6], [1.0, 1.1]], "angle": true, "anim": 1.0, "z": 2})
		MargulonFx.burst(top, from, {"tex": MargulonFx.tex("smoke"), "mat": MargulonFx.anim_mat(4, 2), "amount": 8,
			"life": 1.1, "explo": 1.0, "dir": dir, "spread": 35.0, "v": [120.0, 300.0], "damp": [300.0, 500.0],
			"grav": Vector2(0, -20), "scale": [0.35, 0.6], "curve": [[0.0, 0.4], [1.0, 1.5]], "angle": true, "anim": 0.0,
			"anim_offset": true, "cols": [Color(0.9, 0.88, 0.84, 0.0), Color(0.9, 0.88, 0.84, 0.4), Color(0.85, 0.85, 0.85, 0.4), Color(0.75, 0.75, 0.75, 0.0)],
			"offs": [0.0, 0.08, 0.5, 1.0]})
		for j in 10:
			spawn({"p": from, "v": (dir + side * randf_range(-0.45, 0.45)).normalized() * randf_range(380.0, 760.0),
				"drag": 3.0, "acc": Vector2(0, 300), "life": randf_range(0.2, 0.38), "tex": MargulonFx.tex("streak"),
				"s0": 16.0, "s1": 4.0, "stretch": 0.07, "c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		# BACK-BLAST: a long jet of fire out of the rear, a huge rolling cloud of smoke and grit kicked up off the
		# ground behind him. This is the part that sells "rocket launcher".
		Vfx.flash(top, back, Color(1.0, 0.7, 0.35, 0.9), 150.0, 0.2)
		spawn({"p": back, "life": 0.16, "tex": MargulonFx.tex("flash"), "reg": MargulonFx.region(MargulonFx.tex("flash"), randi() % 4, 4),
			"s0": 300.0, "s1": 240.0, "c0": Color(1.0, 0.92, 0.75, 1.0), "c1": Color(1.0, 0.5, 0.2, 0.0),
			"rot": (-dir).angle(), "pivot_x": 30.0 / 128.0, "layer": 2})
		MargulonFx.burst(top, back, {"tex": MargulonFx.tex("fire"), "mat": MargulonFx.anim_mat(8, 4), "amount": 14,
			"life": 0.55, "explo": 1.0, "dir": -dir, "spread": 18.0, "v": [450.0, 950.0], "damp": [900.0, 1300.0],
			"scale": [0.45, 0.8], "curve": [[0.0, 0.5], [0.5, 1.1], [1.0, 1.4]], "angle": true, "anim": 1.0, "z": 2})
		MargulonFx.burst(top, back, {"tex": MargulonFx.tex("smoke"), "mat": MargulonFx.anim_mat(4, 2), "amount": 26,
			"life": 1.4, "explo": 0.95, "dir": -dir, "spread": 28.0, "v": [250.0, 820.0], "damp": [280.0, 480.0],
			"grav": Vector2(0, -22), "scale": [0.7, 1.3], "curve": [[0.0, 0.35], [0.25, 1.0], [1.0, 2.0]], "angle": true,
			"spin": 25.0, "anim": 0.0, "anim_offset": true,
			"cols": [Color(1.0, 0.8, 0.55, 0.0), Color(0.86, 0.84, 0.8, 0.4), Color(0.62, 0.61, 0.6, 0.4), Color(0.55, 0.55, 0.55, 0.0)],
			"offs": [0.0, 0.05, 0.5, 1.0]})
		for j in 14:   # hot grit and burning bits flung out of the back
			spawn({"p": back, "v": (-dir + side * randf_range(-0.35, 0.35)).normalized() * randf_range(300.0, 820.0),
				"drag": 2.4, "acc": Vector2(0, 420), "life": randf_range(0.3, 0.7), "tex": MargulonFx.tex("streak"),
				"s0": 13.0, "s1": 3.0, "stretch": 0.06, "c0": Color(1.0, 0.85, 0.5, 1.0), "c1": Color(0.9, 0.3, 0.1, 0.0), "layer": 2})
		if u != null:
			_launcher_smoke(u)
			var feet := u.global_position
			# ground: the pressure wave flattens a ring of dust at his feet and a dust fan blows out behind him
			spawn({"p": feet, "life": 0.4, "tex": MargulonFx.tex("ring"), "s0": 50.0, "s1": 340.0,
				"c0": Color(1.0, 0.9, 0.7, 0.75), "c1": Color(0.9, 0.8, 0.6, 0.0), "squash": 0.6, "layer": 0})
			for j in 9:
				var dp := feet - dir * randf_range(40.0, 120.0) + side * randf_range(-60.0, 60.0)
				spawn({"p": dp, "v": (-dir * randf_range(160.0, 380.0) + side * randf_range(-120.0, 120.0)) * Vector2(1.0, 0.6),
					"drag": 2.2, "life": randf_range(0.9, 1.5), "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2,
					"frame": randi() % 8, "s0": 40.0, "s1": 120.0, "c0": Color(0.68, 0.6, 0.48, 0.4),
					"c1": Color(0.6, 0.55, 0.45, 0.0), "rot": randf() * TAU, "av": randf_range(-1.0, 1.0), "layer": 0})
		world.shake_at(from, 13.0)

	# ------------------------------------------------------------------- R ---
	func _r_call(d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var r := float(d.get("r", 900.0))
		var dur := float(d.get("dur", 10.0))
		# the summoning: a violet sigil opens across the whole area with a gold one inside, a flare goes up from
		# Margulon's radio hand. The area ring itself is drawn by the gunship (it lives exactly as long as it does).
		confetti(p, 26, 420.0)
		stars(p, 6, 300.0, 0.8, 12.0)
		# the beat: one bright flare at the centre and a quick gold shock ring out to the area edge
		Vfx.flash(world.fx_layer, p, Color(WHITE_HOT, 0.9), 90.0, 0.18)
		spawn({"p": p, "life": 0.22, "tex": MargulonFx.tex("flare"), "s0": 60.0, "s1": 220.0, "rot": PI / 4.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.35, "tex": MargulonFx.tex("ring"), "s0": 80.0, "s1": r * 2.0, "squash": 1.0,
			"c0": Color(GOLD, 0.9), "c1": Color(GOLD, 0.0), "layer": 2})
		world.shake_at(p, 3.0)
		spawn({"p": p, "kind": "area", "r": r, "life": 0.9, "c0": GOLD, "big": true, "layer": 0})
		var u := MargulonFx.unit(d.get("c"))
		if u != null:
			var hp := u.global_position + MargulonFx.socket(u, "hand_L")
			Vfx.flash(world.fx_layer, hp, Color(LOCK, 0.9), 50.0, 0.4)
			for j in 10:
				spawn({"p": hp, "v": Vector2(randf_range(-50.0, 50.0), randf_range(-460.0, -300.0)), "drag": 1.2,
					"life": 0.8, "tex": MargulonFx.tex("flare"), "s0": 26.0, "s1": 6.0, "c0": Color(LOCK, 1.0),
					"c1": Color(GOLD, 0.0), "rot": randf(), "layer": 2})

	func _r_shot(d: Dictionary) -> void:
		var to: Vector2 = d.get("to", Vector2.ZERO)
		var tu := MargulonFx.unit(d.get("u"))
		if tu != null:
			to = tu.global_position + Vector2(randf_range(-14.0, 14.0), -tu.radius * 0.5 + randf_range(-12.0, 12.0))
		var o := MargulonFx.ord(d.get("o"))
		var from: Vector2
		if o != null:
			from = OrdLook.gun_pos(o)
			o.fx_state["kick"] = 1.0
		else:
			from = Vector2(d.get("from", to)) + Vector2(0, -float(d.get("z", 260.0)))
		spawn({"p": from, "to": to, "kind": "tracer", "life": 0.16, "len": 260.0, "s0": 5.0, "s1": 2.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})
		spawn({"p": from, "life": 0.06, "tex": MargulonFx.tex("flare"), "s0": 40.0, "s1": 18.0, "rot": randf(),
			"c0": Color(HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		_hit(to, (to - from).normalized(), false, "champion")
		# the arcane layer: a violet glint on every hit
		spawn({"p": to, "life": 0.2, "tex": MargulonFx.tex("flare"), "s0": 24.0, "s1": 6.0, "rot": PI / 4.0,
			"c0": Color(VIOLET_HOT, 1.0), "c1": Color(VIOLET, 0.0), "layer": 2})
		# a dust kick where a round hits the ground next to the target
		var gp := (tu.global_position if tu != null else to) + Vector2(randf_range(-36.0, 36.0), randf_range(-6.0, 26.0))
		spawn({"p": gp, "life": 0.5, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2, "frame": randi() % 8,
			"s0": 16.0, "s1": 44.0, "c0": Color(0.78, 0.7, 0.58, 0.55), "c1": Color(0.78, 0.7, 0.58, 0.0), "layer": 0})

	# ------------------------------------------------------- more handlers --
	func _burst(d: Dictionary) -> void:
		# spin-up: a quick ring of gold sparks around the barrels
		var u := MargulonFx.unit(d.get("c"))
		if u == null:
			return
		var m := u.global_position + MargulonFx.socket(u, "muzzle")
		spawn({"p": m, "life": 0.18, "tex": MargulonFx.tex("ring"), "s0": 20.0, "s1": 56.0, "squash": 0.5,
			"rot": u.face_angle, "c0": Color(GOLD, 0.7), "c1": Color(ORANGE, 0.0), "layer": 2})

	func _bounce(p: Vector2) -> void:
		spawn({"p": p, "life": 0.12, "tex": MargulonFx.tex("flare"), "s0": 60.0, "s1": 16.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "rot": randf(), "layer": 2})
		for j in 10:
			spawn({"p": p, "v": Vector2.from_angle(randf() * TAU) * randf_range(200.0, 440.0),
				"drag": 5.0, "acc": Vector2(0, 700), "life": 0.3, "tex": MargulonFx.tex("streak"), "s0": 12.0, "s1": 3.0,
				"stretch": 0.06, "c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.32, "tex": MargulonFx.tex("ring"), "s0": 10.0, "s1": 76.0,
			"c0": Color(VIOLET_HOT, 0.85), "c1": Color(VIOLET, 0.0), "layer": 2})
		spawn({"p": p, "life": 0.5, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2, "frame": randi() % 8,
			"s0": 20.0, "s1": 60.0, "c0": Color(0.78, 0.7, 0.58, 0.5), "c1": Color(0.78, 0.7, 0.58, 0.0), "layer": 1})
		world.shake_at(p, 1.5)

	func _e_aim(d: Dictionary) -> void:
		# shouldering the launcher: the violet sight lights up
		var u := MargulonFx.unit(d.get("c"))
		if u == null:
			return
		var lp := u.global_position + MargulonFx.socket(u, "launcher")
		sparkler(lp, 6, 180.0)
		spawn({"p": lp, "life": 0.25, "tex": MargulonFx.tex("flare"), "s0": 40.0, "s1": 10.0,
			"c0": Color(VIOLET_HOT, 1.0), "c1": Color(VIOLET, 0.0), "layer": 2})

	func _e_lock(d: Dictionary) -> void:
		var t := MargulonFx.unit(d.get("t"))
		if t == null:
			return
		var c := t.global_position + Vector2(0, -t.radius * 0.4)
		spawn({"p": c, "life": 0.3, "tex": MargulonFx.tex("ring"), "s0": (t.radius + 90.0) * 2.6, "s1": (t.radius + 16.0) * 2.0,
			"c0": Color(LOCK, 0.0), "c1": Color(LOCK, 1.0), "layer": 2})
		spawn({"p": c, "life": 0.22, "tex": MargulonFx.tex("flare"), "s0": 30.0, "s1": 110.0, "rot": PI / 4.0,
			"c0": Color(1, 1, 1, 1.0), "c1": Color(LOCK, 0.0), "layer": 2})

	func _e_mount(u: Unit) -> void:
		var lp := u.global_position + MargulonFx.socket(u, "launcher")
		spawn({"p": lp, "life": 0.16, "tex": MargulonFx.tex("flare"), "s0": 46.0, "s1": 10.0, "rot": PI / 4.0,
			"c0": Color(WHITE_HOT, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})
		_feet_dust(u, 0.5)
		world.shake_at(u.global_position, 2.5)

	## Recoil frames: puffs left behind at the tube's mouth and rear as it bucks up and back.
	func _e_recoil_smoke(u: Unit) -> void:
		for sock in ["launcher", "backblast"]:
			var sp := u.global_position + MargulonFx.socket(u, sock)
			for j in 2:
				spawn({"p": sp + Vector2(randf_range(-8, 8), randf_range(-8, 8)), "v": Vector2(randf_range(-40, 40), randf_range(-50, -10)),
					"drag": 1.0, "life": randf_range(1.0, 1.5), "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2,
					"frame": randi() % 8, "s0": 34.0, "s1": 90.0, "c0": Color(0.86, 0.84, 0.8, 0.4),
					"c1": Color(0.7, 0.7, 0.7, 0.0), "rot": randf() * TAU, "av": randf_range(-1.0, 1.0), "layer": 1})

	## A dust kick at his boots (k = strength): a skid, a stagger step, a heavy landing.
	func _feet_dust(u: Unit, k: float) -> void:
		var f := u.global_position
		for j in int(4 + 5 * k):
			var a := randf() * TAU
			spawn({"p": f + Vector2.from_angle(a) * randf_range(10.0, 40.0) * Vector2(1.0, 0.5),
				"v": Vector2.from_angle(a) * randf_range(60.0, 180.0) * k * Vector2(1.0, 0.5) + Vector2(0, -20),
				"drag": 2.5, "life": randf_range(0.6, 1.0), "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2,
				"frame": randi() % 8, "s0": 24.0 * k + 10.0, "s1": 70.0 * k + 20.0, "c0": Color(0.68, 0.6, 0.48, 0.55),
				"c1": Color(0.6, 0.55, 0.45, 0.0), "rot": randf() * TAU, "av": randf_range(-1.0, 1.0), "layer": 0})

	func _launcher_smoke(u: Unit) -> void:
		var lp := u.global_position + MargulonFx.socket(u, "launcher")
		for j in 5:
			spawn({"p": lp + Vector2(randf_range(-6, 6), 0), "v": Vector2(randf_range(-20.0, 20.0), -70.0), "drag": 0.6,
				"acc": Vector2(0, -20), "life": 1.2, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2,
				"frame": randi() % 8, "s0": 16.0, "s1": 50.0, "c0": Color(0.8, 0.78, 0.76, 0.0),
				"cm": Color(0.8, 0.78, 0.76, 0.5), "c1": Color(0.7, 0.7, 0.7, 0.0), "rot": randf() * TAU, "layer": 1})

	# --------------------------------------------------------- shared decals --
	## A crisp ring at exactly `r` (the true hit area) that holds, then fades. `ticks`: a rotating rune tick band.
	func ring(p: Vector2, r: float, life: float, col: Color, big := false, ticks := false) -> void:
		spawn({"p": p, "kind": "area", "r": r, "life": life, "c0": col, "big": big, "ticks": ticks, "layer": 0})

	## G 2026-12-04: his "magic" must read as blatantly FAKE (he is roleplaying a wizard). Where a spell flourish
	## used to draw a violet sigil, he now gets party-store stuff: a confetti pop and a few foil star stickers.
	func sigil(p: Vector2, r: float, _life: float, _col: Color, _spin := 1.0, strength := 0.85) -> void:
		confetti(p, int(clampf(r / 12.0, 6.0, 26.0) * strength), clampf(r * 1.2, 120.0, 420.0))
		stars(p, 3, clampf(r * 0.8, 90.0, 260.0), 0.6, 9.0)

	## A party-popper burst of red/white/blue/gold paper flecks that flutter down (cheap costume magic).
	func confetti(p: Vector2, n: int, speed: float, up := 0.6) -> void:
		for j in n:
			var a := -PI * 0.5 + randf_range(-PI * 0.5, PI * 0.5) * (1.0 - up * 0.5) if randf() < up else randf() * TAU
			var c: Color = CONFETTI_COLS[j % CONFETTI_COLS.size()]
			spawn({"p": p, "kind": "confetti", "v": Vector2.from_angle(a) * randf_range(speed * 0.35, speed),
				"drag": 3.2, "acc": Vector2(randf_range(-20.0, 20.0), 110.0), "life": randf_range(0.7, 1.15),
				"s0": randf_range(3.0, 5.0), "rot": randf() * TAU, "av": randf_range(-9.0, 9.0), "flip": randf_range(6.0, 14.0),
				"c0": Color(c, 1.0), "c1": Color(c, 0.0), "fade": 0.6, "layer": 1})

	## A cheap hand-held sparkler fizz: short hot streaks spitting out of one point.
	func sparkler(p: Vector2, n: int, speed := 260.0) -> void:
		for j in n:
			var a := randf() * TAU
			spawn({"p": p, "v": Vector2.from_angle(a) * randf_range(speed * 0.5, speed), "drag": 5.0, "acc": Vector2(0, 260.0),
				"life": randf_range(0.18, 0.32), "tex": MargulonFx.tex("streak"), "s0": 9.0, "s1": 2.0, "stretch": 0.05,
				"rot": a, "c0": Color(1.0, 0.96, 0.8, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})

	## Star-spangled sparkles: little red/white/blue stars popping out and drifting down.
	func stars(p: Vector2, n: int, speed: float, life := 0.7, size := 12.0) -> void:
		for j in n:
			spawn({"p": p, "kind": "star", "v": Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.4, speed),
				"drag": 3.0, "acc": Vector2(0, 160.0), "life": life * randf_range(0.7, 1.1), "s0": size * 1.7, "s1": size * 0.6,
				"rot": randf() * TAU, "c0": Color(MargulonFx.STAR_COLS[j % 3], 1.0), "c1": Color(MargulonFx.STAR_COLS[j % 3], 0.0),
				"layer": 1})

	## "A spell was cast" - the store-bought version: foil star stickers and a sparkler fizz, no glowing runes.
	func rune_ring(p: Vector2, r0: float, r1: float, life: float, _col: Color, n := 8) -> void:
		stars(p, maxi(n / 2, 3), (r1 - r0) / maxf(life, 0.1) * 0.9, life + 0.15, 10.0)
		sparkler(p, n)

	func decal(p: Vector2, r: float, life: float) -> void:
		spawn({"p": p, "life": life, "tex": MargulonFx.tex("scorch"), "s0": r * 2.2, "s1": r * 2.2,
			"c0": Color(1, 1, 1, 0.9), "c1": Color(1, 1, 1, 0.0), "fade": 0.6, "rot": randf() * TAU, "layer": 0,
			"glow_t": 1.6})

	# --------------------------------------------------------- state upkeep --
	func _update_states(delta: float) -> void:
		# cigars: every Margulon on the map smokes, all the time
		for c in world.champions.values():
			if not is_instance_valid(c) or c.dead or not c.visible or str(c.char_id) != MargulonFx.CHAR:
				continue
			var id: int = c.net_id
			var nt: float = _cigar_t.get(id, 0.0)
			if _t >= nt:
				var cp: Vector2 = c.global_position + MargulonFx.socket(c, "cigar")
				var big := randf() < 0.08
				spawn({"p": cp, "v": Vector2(randf_range(-10.0, 10.0), -28.0), "acc": Vector2(randf_range(-12.0, 12.0), -14.0),
					"drag": 0.4, "life": 2.4 if big else 1.7, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4,
					"rows": 2, "frame": randi() % 8, "s0": 10.0, "s1": 60.0 if big else 40.0,
					"c0": Color(0.86, 0.84, 0.82, 0.0), "cm": Color(0.86, 0.84, 0.82, 0.42), "c1": Color(0.8, 0.8, 0.8, 0.0),
					"rot": randf() * TAU, "av": randf_range(-0.8, 0.8), "layer": 1})
				_cigar_t[id] = _t + randf_range(0.22, 0.4)
		# clip events from the anim (sockets.json "events"): recall lights a fresh cigar with a zippo, then exhales.
		# "light": frames with the flame up, "exhale"/"puff": frames that blow a fat puff. Fired on entering a frame.
		for c in world.champions.values():
			if not is_instance_valid(c) or c.dead or not c.visible or str(c.char_id) != MargulonFx.CHAR:
				continue
			var cn := MargulonFx.clip_now(c)
			if not cn.has("events"):
				continue
			var key := "%s:%d" % [cn.clip, int(cn.frame)]
			var was: String = _ev_last.get(c.net_id, "")
			if was == key:
				continue
			_ev_last[c.net_id] = key
			var fr: int = int(cn.frame)
			# a fast clip (cast time shorter than the sheet at its fps) skips frames: fire every event frame passed since
			# the last update of the same clip, not only the exact one shown now
			_ev_lo = fr
			if was.get_slice(":", 0) == str(cn.clip) and int(was.get_slice(":", 1)) < fr:
				_ev_lo = int(was.get_slice(":", 1)) + 1
			var cp: Vector2 = c.global_position + MargulonFx.socket(c, "cigar")
			if _ev(cn.events.get("light"), fr):
				_zippo(c, c.global_position + MargulonFx.socket(c, "hand_L"))   # the zippo is in the left hand
			if _ev(cn.events.get("inhale"), fr):   # a drag: the ember flares
				spawn({"p": cp, "life": 0.45, "tex": Vfx.glow(), "s0": 20.0, "s1": 46.0, "c0": Color(HOT, 1.0),
					"c1": Color(ORANGE, 0.0), "layer": 2})
			if _ev(cn.events.get("exhale"), fr) or (str(cn.clip).begins_with("recall") and _ev(cn.events.get("puff"), fr)):
				_exhale(c, cp)
			elif _ev(cn.events.get("puff"), fr):   # fidget / taunt: one satisfied puff, a smaller cloud and a ring
				_exhale(c, cp, 0.6)
			if str(cn.clip) == "cast_e":   # the launcher slams onto his shoulder: a clank glint and a dust thump
				if _ev(cn.events.get("mount"), fr):
					_e_mount(c)
			elif str(cn.clip) == "cast_e_recast":   # the shot's recoil: smoke trailing the bucking tube, skid and stagger dust
				var ev: Dictionary = cn.events
				if _ev(ev.get("trail", [1, 2, 3, 4]), fr):
					_e_recoil_smoke(c)
				if _ev(ev.get("skid", 3), fr):
					_feet_dust(c, 1.0)
				if _ev(ev.get("step", 6), fr):
					_feet_dust(c, 0.6)
			if str(cn.clip).begins_with("cast_q"):   # Q pin pull: glint on the yank, spark + flicked pin on the spit
				if _ev(cn.events.get("yank", cn.events.get("pin")), fr):
					_q_glint(c)
				if _ev(cn.events.get("pin_spit"), fr):
					_q_spit(c)
		# W: heat and casing fountain while locked
		for id in states.keys():
			var st: Dictionary = states[id]
			var u := MargulonFx.unit(id)
			if u == null:
				continue
			var tgt := MargulonFx.unit(st.get("w", -1))
			if tgt != null:
				var ramp := clampf(float(st.get("wr", 0.0)), 0.0, 1.0)
				var m := u.global_position + MargulonFx.socket(u, "muzzle")
				var wt: float = _w_t.get(id, 0.0) - delta
				if wt <= 0.0:
					# heat shimmer: faint, warm, rising; more and hotter as the ramp grows
					spawn({"p": m + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0)), "v": Vector2(0, -60.0 - 60.0 * ramp),
						"life": 0.5, "tex": Vfx.glow(), "s0": 18.0 + 16.0 * ramp, "s1": 6.0,
						"c0": Color(ORANGE.lerp(HOT, ramp), 0.25 + 0.4 * ramp), "c1": Color(EMBER, 0.0), "layer": 2})
					if ramp > 0.5 and randf() < ramp * 0.6:
						spawn({"p": m, "v": Vector2(randf_range(-20.0, 20.0), -70.0), "drag": 0.6, "acc": Vector2(0, -20),
							"life": 0.9, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2,
							"frame": randi() % 8, "s0": 12.0, "s1": 34.0, "c0": Color(STEAM, 0.0),
							"cm": Color(STEAM, 0.35), "c1": Color(STEAM, 0.0), "rot": randf() * TAU, "layer": 1})
					wt = lerpf(0.09, 0.035, ramp)
				_w_t[id] = wt
		for id in _steam.keys():
			var left: float = _steam[id] - delta
			if left <= 0.0:
				_steam.erase(id)
				_steam_dur.erase(id)
				_steam_puffs.erase(id)
				_steam_last.erase(id)
				continue
			_steam[id] = left
			var u := MargulonFx.unit(id)
			var k: float = left / maxf(float(_steam_dur.get(id, 1.0)), 0.01)   # 1 -> 0 over the punish window
			# two big puffs, at the start and halfway (in time with the two cooling-fan sweeps of the clip)
			var puffs: int = int(_steam_puffs.get(id, 0))
			var cn := MargulonFx.clip_now(u)
			var do_puff := false
			var pm := Vector2.ZERO
			if cn.has("events") and str(cn.clip).ends_with("@wend"):
				# real sprites: puff from the fanning hand on the clip's sweep frames (each time the frame is entered)
				var sw = cn.events.get("sweep", [])
				var fr: int = int(cn.frame)
				var key := "%s:%d" % [cn.clip, fr]
				var on_sweep := false
				if sw is Array:
					for sf in sw:
						on_sweep = on_sweep or int(sf) == fr
				if on_sweep and _steam_last.get(id, "") != key:
					do_puff = true
				_steam_last[id] = key
				if u != null:
					pm = u.global_position + MargulonFx.socket(u, "hand_L")
			elif u != null and ((puffs == 0) or (puffs == 1 and k <= 0.5)):
				do_puff = true   # placeholder body: start and halfway
				pm = u.global_position + MargulonFx.socket(u, "muzzle")
			if do_puff:
				_steam_puffs[id] = puffs + 1
				for j in 7:
					spawn({"p": pm + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 6.0)),
						"v": Vector2(randf_range(-70.0, 70.0), randf_range(-170.0, -90.0)), "drag": 1.4, "acc": Vector2(0, -25),
						"life": 1.0, "tex": MargulonFx.tex("smoke"), "frames": 8, "cols": 4, "rows": 2, "frame": randi() % 8,
						"s0": 26.0, "s1": 110.0, "c0": Color(STEAM, 0.0), "cm": Color(STEAM, 0.75), "c1": Color(STEAM, 0.0),
						"rot": randf() * TAU, "av": randf_range(-1.2, 1.2), "layer": 1})
			if u != null:
				# heat shimmer off the barrels, cooling with the window
				var hm := u.global_position + MargulonFx.socket(u, "muzzle")
				spawn({"p": hm + Vector2(randf_range(-16.0, 16.0), randf_range(-8.0, 8.0)), "v": Vector2(0, -90.0),
					"life": 0.45, "tex": Vfx.glow(), "s0": 26.0 * k + 8.0, "s1": 6.0,
					"c0": Color(ORANGE.lerp(HOT, k), 0.5 * k), "c1": Color(EMBER, 0.0), "layer": 2})
			if u != null and randf() < 0.75:
				var m := u.global_position + MargulonFx.socket(u, "muzzle")
				spawn({"p": m + Vector2(randf_range(-10.0, 10.0), 0), "v": Vector2(randf_range(-30.0, 30.0), -110.0),
					"drag": 0.8, "acc": Vector2(0, -30), "life": 1.1, "tex": MargulonFx.tex("smoke"), "frames": 8,
					"cols": 4, "rows": 2, "frame": randi() % 8, "s0": 20.0, "s1": 84.0, "c0": Color(STEAM, 0.0),
					"cm": Color(STEAM, 0.68), "c1": Color(STEAM, 0.0), "rot": randf() * TAU, "av": randf_range(-1.0, 1.0),
					"layer": 1})
				if randf() < 0.3:
					spawn({"p": m, "v": Vector2(randf_range(-60.0, 60.0), randf_range(-120.0, -40.0)), "drag": 2.0,
						"acc": Vector2(0, 400), "life": 0.3, "tex": MargulonFx.tex("streak"), "s0": 8.0, "s1": 3.0,
						"stretch": 0.05, "c0": Color(HOT, 1.0), "c1": Color(EMBER, 0.0), "layer": 2})


## Draws one of MgLayer's three layers. Ground: scorch decals, area rings, casing shadows; Body: casings, smoke,
## the pin; Glow (additive): flashes, sparks, tracers, sigils, ember light. Also draws the per-caster state markers
## (W reticle + tether, E lock circle, cigar ember glow, W barrel heat).
class MgCanvas extends Node2D:
	var lay: MgLayer
	var which := 0

	func _draw() -> void:
		if lay == null:
			return
		var tm := Time.get_ticks_msec() / 1000.0
		if which == 0:
			_draw_states_ground(tm)
		for q in lay.parts:
			var L: int = q.get("layer", 1)
			if which == 0 and L == 1 and bool(q.get("shadow", false)):
				_shadow(q)
			if L != which:
				continue
			_part(q)
		if which == 1:
			_draw_states_body(tm)
		if which == 2:
			_draw_states_glow(tm)

	func _shadow(q: Dictionary) -> void:
		var z: float = q.z
		var a := clampf(1.0 - z / 200.0, 0.2, 1.0) * 0.35 * _fade(q)
		draw_set_transform(q.p, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, float(q.s0) * 0.45, Color(0, 0, 0, a))
		draw_set_transform(Vector2.ZERO)

	func _fade(q: Dictionary) -> float:
		var f: float = q.t / q.life
		var fs: float = q.get("fade", 0.0)
		if fs > 0.0:
			return 1.0 - clampf((f - fs) / (1.0 - fs), 0.0, 1.0)
		return 1.0

	func _part(q: Dictionary) -> void:
		var f: float = clampf(q.t / q.life, 0.0, 1.0)
		var col: Color
		if q.has("cm"):   # three-stop colour: fade in, hold, fade out
			col = (q.c0 as Color).lerp(q.cm, f / 0.2) if f < 0.2 else (q.cm as Color).lerp(q.c1, (f - 0.2) / 0.8)
		else:
			col = (q.c0 as Color).lerp(q.get("c1", q.c0), f)
		if q.has("fade"):
			col.a = (q.c0 as Color).a * _fade(q)
		var kind: String = q.get("kind", "")
		if kind == "tracer":
			var a: Vector2 = q.p
			var b: Vector2 = q.to
			var L := maxf(a.distance_to(b), 1.0)
			var seg := minf(float(q.get("len", 0.45 * L)), L) / L
			var head := a.lerp(b, clampf(f * (1.0 + seg) * 1.25, 0.0, 1.0))
			var tail := a.lerp(b, clampf(f * (1.0 + seg) * 1.25 - seg, 0.0, 1.0))
			draw_line(tail, head, Color(GOLD, col.a * 0.45), float(q.s0) * 2.6, true)
			draw_line(tail, head, col, float(q.s0), true)
			return
		if kind == "confetti":   # a cheap paper fleck: a tumbling rectangle (flips by squashing one side)
			var cp: Vector2 = q.p - Vector2(0, q.get("z", 0.0))
			var cs := float(q.s0)
			var flip := absf(cos(float(q.t) * float(q.get("flip", 9.0))))
			var ca := float(q.get("rot", 0.0))
			var ax := Vector2.from_angle(ca) * cs
			var ay := Vector2.from_angle(ca + PI * 0.5) * cs * 0.55 * (0.2 + 0.8 * flip)
			draw_colored_polygon(PackedVector2Array([cp - ax - ay, cp + ax - ay, cp + ax + ay, cp - ax + ay]),
				Color(col, col.a * (0.7 + 0.3 * flip)))
			return
		if kind == "star":
			var sz0: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
			var sp: Vector2 = q.p - Vector2(0, q.get("z", 0.0))
			draw_colored_polygon(MargulonFx.star_pts(sp, sz0 * 0.5, 0.45, float(q.get("rot", 0.0)) - PI * 0.5), col)
			return
		if kind == "orbit":   # cartoon stun stars circling over a head
			var ou := MargulonFx.unit(q.get("u"))
			if ou == null:
				return
			var hc := ou.global_position + Vector2(0, -ou.radius * 1.5 - 30.0)
			for i in 3:
				var an: float = float(q.t) * 7.0 + i * TAU / 3.0
				var op := hc + Vector2(cos(an) * 42.0, sin(an) * 14.0)
				var spts := MargulonFx.star_pts(op, 17.0, 0.45, float(q.t) * 4.0)
				spts.append(spts[0])
				draw_polyline(spts, Color(0, 0, 0, 0.6 * col.a), 4.0, true)
				draw_colored_polygon(MargulonFx.star_pts(op, 17.0, 0.45, float(q.t) * 4.0), Color(MargulonFx.STAR_COLS[i], col.a))
			return
		if kind == "streak":
			draw_line(q.p, q.to, Color(GOLD, col.a * 0.5), float(q.s0) * 2.5, true)
			draw_line(q.p, q.to, col, float(q.s0), true)
			return
		if kind == "area":
			_area(q, f)
			return
		if kind == "rsig":
			_rsig(q, f)
			return
		if kind == "q_mark":
			if not bool(q.get("wait", false)):
				_q_mark(q)
			return
		if kind == "pin":
			# the pull ring with its straight pin, spinning while airborne (s0 = ring size, "spin" rad/s)
			var pp: Vector2 = q.p - Vector2(0, q.z)
			var rr: float = float(q.get("s0", 9.0)) * 0.55
			var ang: float = float(q.t) * float(q.get("spin", 0.0)) if q.z > 0.5 else float(q.get("rest", 0.0))
			var ax := Vector2.from_angle(ang)
			draw_line(pp + ax * rr, pp + ax * rr * 2.6, col, 2.5, true)
			draw_arc(pp, rr, 0, TAU, 14, Color(0, 0, 0, col.a * 0.5), 4.5, true)
			draw_arc(pp, rr, 0, TAU, 14, col, 2.5, true)
			draw_circle(pp - ax.orthogonal() * rr * 0.7, 1.6, Color(WHITE_HOT, col.a))   # a glint on the brass
			return
		var size: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
		var t: Texture2D = q.get("tex")
		if t == null:
			draw_circle(q.p - Vector2(0, q.z), size * 0.5, col)
			return
		var reg: Rect2
		if q.has("reg"):
			reg = q.reg
		elif q.has("frames"):
			var cols: int = q.get("cols", q.frames)
			var rows: int = q.get("rows", 1)
			var fr: int = q.get("frame", int(q.t * float(q.get("fps", 0.0))))
			reg = MargulonFx.region(t, fr, cols, rows)
		else:
			reg = Rect2(Vector2.ZERO, t.get_size())
		var aspect := reg.size.y / maxf(reg.size.x, 1.0)
		var sz := Vector2(size, size * aspect)
		var rot: float = q.get("rot", 0.0)
		var sq: float = q.get("squash", 1.0)
		var pos: Vector2 = q.p - Vector2(0, q.z)
		var piv := Vector2(sz.x * float(q.get("pivot_x", 0.5)), sz.y * 0.5)
		if q.has("stretch"):
			var v: Vector2 = q.get("v", Vector2.ZERO)
			var sp := v.length()
			sz = Vector2(size * 0.5, size + sp * float(q.stretch))
			piv = sz * 0.5
			rot = v.angle() + PI * 0.5
			sq = 1.0
		if bool(q.get("ground", false)):
			# flat on the ground: squash vertically for the camera tilt, spin in the ground plane
			draw_set_transform(pos, 0.0, Vector2(1.0, 0.62))
			draw_set_transform_matrix(Transform2D(0.0, pos) * Transform2D(0.0, Vector2(1.0, 0.62), 0.0, Vector2.ZERO) * Transform2D(rot, Vector2.ZERO))
			draw_texture_rect_region(t, Rect2(-sz * 0.5, sz), reg, col)
			draw_set_transform(Vector2.ZERO)
			return
		if sq != 1.0:
			draw_set_transform_matrix(Transform2D(0.0, pos) * Transform2D(rot, Vector2(1.0, 1.0), 0.0, Vector2.ZERO) * Transform2D(0.0, Vector2(sq, 1.0), 0.0, Vector2.ZERO))
		else:
			draw_set_transform(pos, rot)
		draw_texture_rect_region(t, Rect2(-piv, sz), reg, col)
		draw_set_transform(Vector2.ZERO)
		if q.has("glow_t") and q.t < float(q.glow_t):
			# fresh scorch still glows: embers in the crater, fading
			var g: float = 1.0 - float(q.t) / float(q.glow_t)
			draw_set_transform(pos, 0.0, Vector2(1.0, 0.62))
			draw_circle(Vector2.ZERO, size * 0.18, Color(EMBER, 0.35 * g))
			draw_set_transform(Vector2.ZERO)

	## R call: a thin gun-sight sigil drawn as vector lines (stays 1-2 px at any size) that expands from 60% to the
	## full area and fades out. Secondary to the gold area ring and the flare from his hand.
	func _rsig(q: Dictionary, f: float) -> void:
		var c: Vector2 = q.p
		var e := 1.0 - pow(1.0 - f, 3.0)
		var r: float = float(q.r) * (0.6 + 0.4 * e)
		var a: float = float(q.a) * minf(f / 0.12, 1.0) * (1.0 - smoothstep(0.35, 1.0, f))
		var col: Color = q.c0
		var rot: float = float(q.rot) + f * 0.6
		draw_arc(c, r, 0, TAU, 128, Color(col, a), 2.0, true)
		draw_arc(c, r * 0.94, 0, TAU, 128, Color(col, a * 0.6), 1.0, true)
		draw_arc(c, r * 0.55, 0, TAU, 96, Color(GOLD, a * 0.8), 1.5, true)
		for i in 48:
			var an := rot + i * TAU / 48.0
			var l := 0.05 if i % 4 == 0 else 0.025
			draw_line(c + Vector2.from_angle(an) * r * 0.94, c + Vector2.from_angle(an) * r * (0.94 - l), Color(col, a * 0.7), 1.0)
		for k in 4:
			var d := Vector2.from_angle(rot + k * PI * 0.5)
			draw_line(c + d * r * 0.1, c + d * r * 0.55, Color(GOLD, a * 0.7), 1.5)
			for m in range(1, 4):
				draw_circle(c + d * r * (0.1 + 0.45 * m / 4.0), 3.0, Color(GOLD, a * 0.7))

	## A true-size area marker: a crisp ring at exactly r (and a soft inner fill early), on the ground.
	func _area(q: Dictionary, f: float) -> void:
		var r: float = q.r
		var life: float = q.life
		var t: float = q.t
		var grow := minf(t / 0.12, 1.0)
		var a := 1.0 - clampf((t - (life - 0.35)) / 0.35, 0.0, 1.0)
		var col: Color = q.c0
		var rr := r * (0.85 + 0.15 * grow)
		draw_arc(q.p, rr, 0, TAU, 96, Color(0, 0, 0, 0.35 * a), 6.0, true)
		draw_arc(q.p, rr, 0, TAU, 96, Color(col, 0.95 * a), 3.0, true)
		if t < 0.5:
			draw_circle(q.p, rr, Color(col, 0.14 * (1.0 - t / 0.5) * a))
		if bool(q.get("ticks", false)):
			var tm := Time.get_ticks_msec() / 1000.0
			for i in 72:
				var an := tm * 0.12 + i * TAU / 72.0
				var l := 18.0 if i % 6 == 0 else 8.0
				draw_line(q.p + Vector2.from_angle(an) * (rr - 5.0), q.p + Vector2.from_angle(an) * (rr - 5.0 - l), Color(VIOLET, 0.55 * a), 2.0)
			draw_circle(q.p, rr, Color(GOLD, 0.045 * a))

	## Q landing marker: the true blast radius with a fuse fill that closes as the grenade comes to rest.
	func _q_mark(q: Dictionary) -> void:
		var tm := Time.get_ticks_msec() / 1000.0
		var r: float = q.r
		var prog := clampf((q.t - float(q.get("f0", 0.0))) / maxf(float(q.dur), 0.05), 0.0, 1.0)
		var a := minf(q.t / 0.15, 1.0)
		var c: Vector2 = q.p
		draw_circle(c, r, Color(ORANGE, 0.05 * a))
		draw_arc(c, r, 0, TAU, 96, Color(0, 0, 0, 0.3 * a), 6.0, true)
		draw_arc(c, r, 0, TAU, 96, Color(ORANGE, 0.9 * a), 3.0, true)
		draw_arc(c, r - 9.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 64, Color(GOLD, 0.95 * a), 5.0, true)
		for i in 30:
			var an := tm * 0.8 + i * TAU / 30.0
			draw_line(c + Vector2.from_angle(an) * (r - 18.0), c + Vector2.from_angle(an) * (r - (32.0 if i % 3 == 0 else 25.0)),
				Color(VIOLET, 0.55 * a), 2.0)
		if prog >= 1.0:   # resting: the fuse is about to go
			var fl := 0.5 + 0.5 * sin(tm * 40.0)
			draw_circle(c, 26.0, Color(LOCK, 0.25 * fl))

	func _draw_states_ground(tm: float) -> void:
		for id in lay.states:
			var st: Dictionary = lay.states[id]
			# E aim: the lock circle around the candidate, filling over 0.75 s, then locked (both teams see it)
			if bool(st.get("ea", false)):
				var t := MargulonFx.unit(st.get("et", -1))
				if t != null:
					var c := t.global_position
					var r: float = t.radius + 26.0
					var fill := clampf(float(st.get("ef", 0.0)), 0.0, 1.0)
					var locked := bool(st.get("el", false)) or fill >= 1.0
					draw_set_transform(c, 0.0, Vector2(1.0, 0.62))
					draw_circle(Vector2.ZERO, r, Color(LOCK, 0.12 + 0.12 * fill))
					draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(0, 0, 0, 0.4), 8.0, true)
					draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(LOCK, 0.3), 5.0, true)
					draw_set_transform(Vector2.ZERO)

	## Reticles and markers drawn with normal blending (they must read on any ground, for both teams).
	func _draw_states_body(tm: float) -> void:
		var w := lay.world
		for id in lay.states:
			var st: Dictionary = lay.states[id]
			var u := MargulonFx.unit(id)
			# W: reticle on the target and a dashed tracer tether from the muzzle
			var tgt := MargulonFx.unit(st.get("w", -1))
			if tgt != null and u != null:
				var ramp := clampf(float(st.get("wr", 0.0)), 0.0, 1.0)
				var c := tgt.global_position + Vector2(0, -tgt.radius * 0.4)
				var m := u.global_position + MargulonFx.socket(u, "muzzle")
				var dv := c - m
				var L := dv.length()
				if L > 1.0:
					var dn := dv / L
					var off := fmod(tm * (300.0 + 500.0 * ramp), 40.0)
					var s := off
					while s < L - 10.0:
						draw_line(m + dn * s, m + dn * minf(s + 16.0, L), Color(0, 0, 0, 0.25), 6.0, true)
						draw_line(m + dn * s, m + dn * minf(s + 16.0, L), Color(LOCK, 0.55 + 0.3 * ramp), 3.0, true)
						s += 40.0
				# a lock ring on the ground under the target
				var gp := tgt.global_position
				draw_set_transform(gp, 0.0, Vector2(1.0, 0.55))
				draw_arc(Vector2.ZERO, tgt.radius + 26.0, 0, TAU, 48, Color(0, 0, 0, 0.35), 9.0, true)
				draw_arc(Vector2.ZERO, tgt.radius + 26.0, 0, TAU, 48, Color(LOCK, 0.85), 4.5, true)
				for i in 4:
					var an := tm * (1.0 + 2.0 * ramp) + i * TAU / 4.0
					draw_arc(Vector2.ZERO, tgt.radius + 38.0, an, an + 0.6, 10, Color(LOCK, 0.7), 4.0, true)
				draw_set_transform(Vector2.ZERO)
				MargulonFx._reticle(self, c, tgt.radius + 22.0, 0.4 + 0.6 * ramp, tm, Color(LOCK.lerp(HOT, ramp * 0.5), 0.95))
			# W break range: the locked enemy (and Margulon) see how far they must get: a dashed 900 ring
			if tgt != null and u != null and (w.local_champion == tgt or w.local_champion == u):
				var brk: float = float(st.get("wb", 900.0))
				var mc := u.global_position
				draw_arc(mc, brk, 0, TAU, 128, Color(LOCK, 0.12), 26.0, true)   # a soft band so the edge reads at a glance
				MargulonFx._dashed_circle(self, mc, brk, Color(0, 0, 0, 0.4), 8.0, 72, tm * 0.15)
				MargulonFx._dashed_circle(self, mc, brk, Color(LOCK.lerp(HOT, 0.3), 1.0), 4.5, 72, tm * 0.15)
				if w.local_champion == tgt:
					# the locked enemy: where the ring is in their direction, and how far is left to run
					var away := tgt.global_position - mc
					var dd := away.length()
					var an := away / maxf(dd, 1.0)
					var ep := mc + an * brk
					draw_line(ep - an * 22.0, ep + an * 22.0, Color(0, 0, 0, 0.5), 10.0, true)
					draw_line(ep - an * 22.0, ep + an * 22.0, Color(1, 1, 1, 0.95), 5.0, true)
					var txt := "BREAK %d" % int(maxf(brk - dd, 0.0))
					var tp := tgt.global_position + Vector2(-44, 48)
					draw_string_outline(ThemeDB.fallback_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.85))
					draw_string(ThemeDB.fallback_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.85, 0.7, 1.0))
			# E lock fill (the enemy's 0.75 s warning): a bright arc above the units, in the reticle colour
			if bool(st.get("ea", false)):
				var ft := MargulonFx.unit(st.get("et", -1))
				var fill := clampf(float(st.get("ef", 0.0)), 0.0, 1.0)
				if ft != null and not bool(st.get("el", false)) and fill < 1.0:
					var fc := ft.global_position
					var fr: float = ft.radius + 26.0
					draw_set_transform(fc, 0.0, Vector2(1.0, 0.62))
					draw_arc(Vector2.ZERO, fr, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Color(0, 0, 0, 0.5), 11.0, true)
					draw_arc(Vector2.ZERO, fr, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Color(LOCK.lerp(HOT, 0.35), 1.0), 6.0, true)
					draw_set_transform(Vector2.ZERO)
					MargulonFx._reticle(self, fc + Vector2(0, -ft.radius * 0.4), ft.radius + 30.0 - 18.0 * fill, fill, tm, Color(LOCK, 0.5 + 0.5 * fill), 0.5)
			# E aim: locked chevrons over the target's head + a tight reticle
			if bool(st.get("ea", false)):
				var t := MargulonFx.unit(st.get("et", -1))
				if t != null and (bool(st.get("el", false)) or float(st.get("ef", 0.0)) >= 1.0):
					var hp := t.global_position + Vector2(0, -t.radius * 1.4 - 40.0)
					var bob := sin(tm * 8.0) * 4.0
					for j in 2:
						var y := hp.y + bob + j * 12.0
						draw_polyline(PackedVector2Array([Vector2(hp.x - 16, y), Vector2(hp.x, y + 12), Vector2(hp.x + 16, y)]), Color(0, 0, 0, 0.5), 7.0, true)
						draw_polyline(PackedVector2Array([Vector2(hp.x - 16, y), Vector2(hp.x, y + 12), Vector2(hp.x + 16, y)]), Color(LOCK, 0.95), 4.0, true)
					var tc := t.global_position + Vector2(0, -t.radius * 0.4)
					MargulonFx.spell_star(self, tc, t.radius + 30.0, tm * 1.2, Color(LOCK, 0.9), 3.0, 1.0, true)
					MargulonFx._reticle(self, tc, t.radius + 12.0, 1.0, tm, Color(LOCK, 1.0), 0.0)
			# E aim, for everyone: the launcher is up and live - a blinking red arming light on the tube, a red laser
			# sight out of it (to the lock, the caster's cursor, or along his facing for others) and a pulsing hazard
			# ring at his feet, so "he's about to fire a rocket" reads at a glance.
			if bool(st.get("ea", false)) and u != null:
				var lp := u.global_position + MargulonFx.socket(u, "launcher")
				var lt := MargulonFx.unit(st.get("et", -1))
				var to: Vector2
				if lt != null and (bool(st.get("el", false)) or float(st.get("ef", 0.0)) >= 1.0):
					to = lt.global_position + Vector2(0, -lt.radius * 0.4)
				elif u == w.local_champion:
					to = w.call("aim_point") if w.has_method("aim_point") else w.call("cursor_world")
				else:
					to = lp + Vector2.from_angle(u.face_angle) * 650.0
				var ld := to - lp
				var ll := ld.length()
				if ll > 4.0:
					var dn := ld / ll
					var pls := 0.5 + 0.5 * sin(tm * 10.0)
					var sx := 0.0
					while sx < ll:
						var e1 := minf(sx + 22.0, ll)
						draw_line(lp + dn * sx, lp + dn * e1, Color(1.0, 0.15, 0.1, 0.25 + 0.35 * (1.0 - sx / maxf(ll, 1.0))), 5.0, true)
						draw_line(lp + dn * sx, lp + dn * e1, Color(1.0, 0.55, 0.5, 0.9), 1.6, true)
						sx += 30.0
					draw_circle(to, 5.0 + 2.0 * pls, Color(1.0, 0.2, 0.15, 0.9))
				var blink := fmod(tm * 4.0, 1.0) < 0.5
				draw_circle(lp, 7.0 if blink else 4.0, Color(1.0, 0.15, 0.1, 1.0 if blink else 0.5))
				var fr := u.radius * 0.75 + 18.0
				var pr := 0.5 + 0.5 * sin(tm * 6.0)
				draw_set_transform(u.global_position, 0.0, Vector2(1.0, 0.62))
				MargulonFx._dashed_circle(self, Vector2.ZERO, fr + 6.0 * pr, Color(0, 0, 0, 0.35), 6.0, 24, tm * 0.6)
				MargulonFx._dashed_circle(self, Vector2.ZERO, fr + 6.0 * pr, Color(1.0, 0.25, 0.15, 0.85), 3.0, 24, tm * 0.6)
				draw_set_transform(Vector2.ZERO)
			# steered rocket: the camera follows the rocket, so the caster gets a screen-edge pointer back to himself + HP
			if u != null and u == w.local_champion and str(st.get("e", "")) == "fly":
				_home_pointer(u, tm)
			# E aim cursor (only on the caster's own screen)
			if bool(st.get("ea", false)) and u != null and u == w.local_champion:
				var ap: Vector2 = w.call("aim_point") if w.has_method("aim_point") else w.call("cursor_world")
				var erm := float(st.get("erm", 0.0))
				if erm > 0.0:   # the lock reach from Margulon: targets beyond it can't be locked
					MargulonFx.reach_ring(self, u.global_position, erm, tm, ap.distance_to(u.global_position) > erm)
				var er := float(st.get("er", 0.0))
				if er > 0.0:   # the auto-lock tolerance: anyone inside this circle around the cursor gets locked
					draw_circle(ap, er, Color(LOCK, 0.07))
					MargulonFx._dashed_circle(self, ap, er, Color(0, 0, 0, 0.3), 5.0, 36, -tm * 0.4)
					MargulonFx._dashed_circle(self, ap, er, Color(LOCK, 0.8), 2.5, 36, -tm * 0.4)
				_draw_cross(ap, tm)
				if bool(st.get("eh", false)):   # fire requested, waiting for the arm time / a stun: the cross pulses hot
					var pl := 0.5 + 0.5 * sin(tm * 18.0)
					draw_arc(ap, 34.0 + 6.0 * pl, 0, TAU, 32, Color(HOT, 0.6 + 0.4 * pl), 3.0, true)

	func _draw_states_glow(tm: float) -> void:
		var w := lay.world
		for id in lay.states:
			var st: Dictionary = lay.states[id]
			var u := MargulonFx.unit(id)
			var tgt := MargulonFx.unit(st.get("w", -1))
			if tgt != null and u != null:
				var ramp := clampf(float(st.get("wr", 0.0)), 0.0, 1.0)
				var m := u.global_position + MargulonFx.socket(u, "muzzle")
				# barrel heat glow at the muzzle (orange, grows with the ramp)
				draw_texture_rect(Vfx.glow(), Rect2(m - Vector2.ONE * (24.0 + 30.0 * ramp), Vector2.ONE * (48.0 + 60.0 * ramp)), false,
					Color(ORANGE.lerp(HOT, ramp), 0.35 + 0.45 * ramp))
		# W end (punish window): the barrels glow orange and cool to nothing over exactly its duration
		for sid in lay._steam.keys():
			var su := MargulonFx.unit(sid)
			if su == null:
				continue
			var k: float = float(lay._steam[sid]) / maxf(float(lay._steam_dur.get(sid, 1.0)), 0.01)
			var sm := su.global_position + MargulonFx.socket(su, "muzzle")
			var gs := 40.0 + 50.0 * k
			draw_texture_rect(Vfx.glow(), Rect2(sm - Vector2.ONE * gs, Vector2.ONE * gs * 2.0), false, Color(ORANGE.lerp(HOT, k * 0.6), 0.75 * k))
			draw_texture_rect(Vfx.glow(), Rect2(sm - Vector2.ONE * 12.0, Vector2.ONE * 24.0), false, Color(HOT, 0.9 * k))
		# cigar ember glow on every Margulon
		for c in w.champions.values():
			if not is_instance_valid(c) or c.dead or not c.visible or str(c.char_id) != MargulonFx.CHAR:
				continue
			var cp: Vector2 = c.global_position + MargulonFx.socket(c, "cigar")
			var pulse := 0.65 + 0.35 * sin(tm * 2.1 + float(c.net_id))
			draw_texture_rect(Vfx.glow(), Rect2(cp - Vector2.ONE * 16.0, Vector2.ONE * 32.0), false, Color(ORANGE, 0.55 * pulse))
			draw_texture_rect(Vfx.glow(), Rect2(cp - Vector2.ONE * 6.0, Vector2.ONE * 12.0), false, Color(HOT, 0.9 * pulse))

	func _home_pointer(u: Unit, tm: float) -> void:
		var cam := lay.world.camera
		if cam == null:
			return
		var vs := get_viewport_rect().size / cam.zoom
		var view := Rect2(cam.get_screen_center_position() - vs * 0.5, vs)
		# keep clear of the screen edges and of the HUD bar along the bottom (margins in screen px -> world)
		var zs := Vector2.ONE / cam.zoom
		var inner := Rect2(view.position + Vector2(70.0, 70.0) * zs, view.size - Vector2(140.0, 70.0 + 230.0) * zs)
		var up := u.global_position + Vector2(0, -40.0)
		if inner.has_point(up):
			return   # he is on screen anyway
		var ctr := inner.get_center()
		var dv := up - ctr
		# clamp the ray from the screen centre to the inner rect
		var k := minf(absf(inner.size.x * 0.5 / maxf(absf(dv.x), 0.001)), absf(inner.size.y * 0.5 / maxf(absf(dv.y), 0.001)))
		var p := ctr + dv * minf(k, 1.0)
		var dn := dv.normalized()
		var side := dn.orthogonal()
		var pulse := 0.85 + 0.15 * sin(tm * 6.0)
		var tip := p + dn * 38.0
		var tri := PackedVector2Array([tip, p - dn * 8.0 + side * 26.0, p - dn * 8.0 - side * 26.0])
		draw_colored_polygon(tri, Color(0, 0, 0, 0.55))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(GOLD, pulse), 4.5, true)
		# a little badge: his HP bar next to the arrow
		var hp := clampf(u.hp / maxf(u.stats.max_hp, 1.0), 0.0, 1.0)
		var b := p - dn * 48.0 - Vector2(45, 7)
		draw_rect(Rect2(b - Vector2(3, 3), Vector2(96, 18)), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(b, Vector2(90.0 * hp, 12)), Color(0.35, 0.85, 0.4).lerp(Color(0.95, 0.3, 0.25), 1.0 - hp))
		draw_string_outline(ThemeDB.fallback_font, b + Vector2(0, -6), "Margulon", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, b + Vector2(0, -6), "Margulon", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.93, 0.75, 1.0))

	func _draw_cross(p: Vector2, tm: float) -> void:
		var col := Color(LOCK, 0.9)
		draw_arc(p, 26.0, tm, tm + TAU * 0.8, 24, col, 2.5, true)
		for i in 4:
			var d := Vector2.from_angle(i * PI * 0.5)
			draw_line(p + d * 10.0, p + d * 34.0, col, 2.0, true)



# ============================================================ persistent ===

## A basic-attack bullet: gold tracer streak behind the projectile with a white-hot head and a violet sparkle wake.
class BulletLook extends Node2D:
	## A 70 px tracer: white-hot core over a gold glow, drawn from the first frame (from the muzzle), and a
	## short afterimage streak left behind when the bullet ends, so each of the 4 rounds reads at game zoom.
	const LEN := 72.0
	var origin := Vector2.INF
	var head := Vector2.ZERO
	var dn := Vector2.RIGHT
	var _spark := 0.0
	var g0 := Vector2.INF   # where the (ground) bullet started

	## The tracer's lift above the ground bullet: from the barrel tip (look_state v0) at the start to the target's
	## chest (v1) after `len`, linear in distance, so the drawn line is straight from gun to target.
	func _lift(par: Node2D) -> Vector2:
		var ls: Dictionary = par.get("look_state") if par.get("look_state") is Dictionary else {}
		if not ls.has("v0"):
			return Vector2.ZERO
		if g0 == Vector2.INF:
			g0 = par.global_position
		var f := clampf(par.global_position.distance_to(g0) / maxf(float(ls.get("len", 1.0)), 1.0), 0.0, 1.0)
		return Vector2(ls.v0).lerp(Vector2(ls.get("v1", Vector2.ZERO)), f)

	func _ready() -> void:
		top_level = true
		z_index = 4
		material = Vfx.add_material()
		var par := get_parent() as Node2D
		if par != null:
			origin = par.global_position + _lift(par)
			head = origin
			dn = Vector2.from_angle(par.rotation)

	func _process(delta: float) -> void:
		var par := get_parent() as Node2D
		if par == null:
			return
		var p := par.global_position + _lift(par)
		if origin == Vector2.INF:
			origin = p
		if p.distance_to(head) > 0.5:
			dn = (p - head).normalized()
		head = p
		_spark -= delta
		if _spark <= 0.0 and p.distance_to(origin) > 20.0:
			_spark = 0.06
			var lay := MargulonFx.layer(Game.world)
			if lay != null:
				lay.spawn({"p": p - dn * randf_range(10.0, 40.0) + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
					"v": Vector2(0, -24.0), "life": 0.26, "tex": MargulonFx.tex("flare"), "s0": 12.0, "s1": 2.0,
					"c0": Color(1.0, 0.95, 0.75, 0.9), "c1": Color(GOLD, 0.0), "rot": randf() * TAU, "layer": 2})
		queue_redraw()

	func _exit_tree() -> void:
		# the afterimage: the last 72 px fade out over a few frames where the round stopped
		var lay := MargulonFx.layer(Game.world) if Game.world != null else null
		if lay != null and origin != Vector2.INF:
			var L := minf(head.distance_to(origin), LEN)
			if L > 4.0:
				lay.spawn({"p": head - dn * L, "to": head, "kind": "streak", "life": 0.09, "s0": 4.0,
					"c0": Color(1.0, 0.97, 0.85, 1.0), "c1": Color(GOLD, 0.0), "layer": 2})

	func _draw() -> void:
		if origin == Vector2.INF:
			return
		var L := minf(head.distance_to(origin), LEN)
		var h := head
		if L < 8.0:   # first frame: show a short muzzle-length streak ahead of the barrel
			L = 30.0
			h = origin + dn * 30.0
		var tail := h - dn * L
		var side := dn.orthogonal()
		var w := 7.0
		var core := Color(1.0, 0.97, 0.85)
		# outer gold glow ribbon (tapered), white-hot core, head flare
		draw_polygon(PackedVector2Array([tail, h + side * w, h + dn * 8.0, h - side * w]),
			PackedColorArray([Color(ORANGE, 0.0), Color(GOLD, 0.85), Color(GOLD, 1.0), Color(GOLD, 0.85)]))
		draw_polygon(PackedVector2Array([h - dn * L * 0.8, h + side * 2.2, h + dn * 5.0, h - side * 2.2]),
			PackedColorArray([Color(core, 0.0), Color(core, 1.0), Color(core, 1.0), Color(core, 1.0)]))
		draw_texture_rect(Vfx.glow(), Rect2(h - Vector2.ONE * 22.0, Vector2.ONE * 44.0), false, Color(GOLD, 0.55))
		draw_texture_rect(MargulonFx.tex("flare"), Rect2(h - Vector2.ONE * 15.0, Vector2.ONE * 30.0), false, Color(core, 1.0))


## Drawing and particles for the synced ordnance (MargulonOrd). Everything is static: o.fx_state holds our scratch.
class OrdLook extends RefCounted:
	const ROCKET_Z := 40.0

	## Where the rocket is drawn relative to its ground point: flight height, plus the offset from the shoulder tube
	## that blends away over the first 0.35 s (the coast).
	static func rocket_up(o: MargulonOrd) -> Vector2:
		var off: Vector2 = o.fx_state.get("off0", Vector2.ZERO)
		return Vector2(0, -ROCKET_Z) + off * (1.0 - smoothstep(0.0, 0.35, o.life))

	# ---------------------------------------------------------------- grenade --
	## Height: one big lob, then two small hops, then a roll (o.u = flight progress 0..1).
	static func grenade_z(o: MargulonOrd) -> float:
		# v2 kits drive the height themselves (lob, then the landing hop): use it once it has been seen
		if o.z > 0.001:
			o.fx_state["kit_z"] = true
		if bool(o.fx_state.get("kit_z", false)):
			return maxf(o.z, 0.0)
		var u := clampf(o.u, 0.0, 1.0)
		if u < 0.62:
			var k := u / 0.62
			return 4.0 * 120.0 * k * (1.0 - k)
		if u < 0.84:
			var k := (u - 0.62) / 0.22
			return 4.0 * 26.0 * k * (1.0 - k)
		if u < 0.95:
			var k := (u - 0.84) / 0.11
			return 4.0 * 7.0 * k * (1.0 - k)
		return 0.0

	static func tick_grenade(o: MargulonOrd, lay: MgLayer, delta: float) -> void:
		var st := o.fx_state
		var z := grenade_z(o)
		var head := o.global_position - Vector2(0, z + 12.0)
		var last: Vector2 = st.get("last", o.global_position)
		var sp := o.global_position.distance_to(last) / maxf(delta, 0.001)
		st["last"] = o.global_position
		st["spin"] = float(st.get("spin", 0.0)) + delta * (1.5 + sp / 70.0)
		var hist: Array = st.get("hist", [])
		hist.push_front(head)
		if hist.size() > 14:
			hist.pop_back()
		st["hist"] = hist
		var sk: float = float(st.get("spark", 0.0)) - delta
		if sk <= 0.0 and sp > 30.0:
			sk = 0.03
			lay.spawn({"p": head + Vector2(randf_range(-6, 6), randf_range(-6, 6)), "v": Vector2(randf_range(-20, 20), randf_range(-30, 10)),
				"life": 0.5, "tex": MargulonFx.tex("flare"), "s0": randf_range(10.0, 18.0), "s1": 2.0, "rot": randf() * TAU,
				"c0": Color(Color(1.0, 0.96, 0.8) if randf() < 0.6 else GOLD, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		st["spark"] = sk

	static func draw_grenade(o: MargulonOrd) -> void:
		var st := o.fx_state
		var z := grenade_z(o)
		var gp := o.global_position
		# trail: a tapered ribbon of gold fading to violet through the recent positions
		var hist: Array = st.get("hist", [])
		if hist.size() > 2:
			for i in hist.size() - 1:
				var a: Vector2 = hist[i] - gp
				var b: Vector2 = hist[i + 1] - gp
				var k := 1.0 - float(i) / hist.size()
				o.draw_line(a, b, Color(GOLD.lerp(VIOLET, 1.0 - k), 0.5 * k), 9.0 * k + 1.0, true)
		# ground shadow
		o.draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
		o.draw_circle(Vector2.ZERO, 15.0 * (1.0 - z / 500.0), Color(0, 0, 0, 0.38 * (1.0 - z / 400.0)))
		o.draw_set_transform(Vector2.ZERO)
		var gt := MargulonFx.tex("grenade")
		var resting := o.u >= 0.999
		var frame := int(float(st.get("spin", 0.0)) * 4.0) % 8 if not resting else 0
		var sz := 54.0
		var at := Vector2(-sz * 0.5, -sz * 0.5 - z - 14.0)
		o.draw_texture_rect(Vfx.glow(), Rect2(at - Vector2(10, 10), Vector2(sz + 20, sz + 20)), false, Color(GOLD, 0.22))
		o.draw_texture_rect_region(gt, Rect2(at, Vector2(sz, sz)), MargulonFx.region(gt, frame, 8))
		# its true contact reach for the whole flight (every bounce included): a ring around the grenade itself,
		# hit_width + a quarter of a champion's radius (the middle of his body is what it must touch)
		var hw := float(st.get("hw", 12.0))   # 12 = the shipped hit_width, if q_throw beat the grenade here
		if hw > 0.0 and o.u < 0.999:
			var rc := Vector2(0, -z - 14.0)
			var rr := maxf(hw + 16.0, sz * 0.5 + 3.0)
			o.draw_arc(rc, rr, 0, TAU, 28, Color(0, 0, 0, 0.55), 4.0, true)
			o.draw_arc(rc, rr, 0, TAU, 28, Color(1.0, 0.6, 0.15, 1.0), 2.2, true)
		if resting:   # the fuse: a blinking hot spark on the grenade
			var fl := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 40.0)
			o.draw_texture_rect(Vfx.glow(), Rect2(Vector2(-20, -52), Vector2(40, 40)), false, Color(LOCK, 0.8 * fl))

	# ----------------------------------------------------------------- rocket --
	static func lit(o: MargulonOrd) -> bool:
		# e_ignite lights it (~0.35 s after the kick); 0.6 s is a fallback in case that event is missed
		return bool(o.fx_state.get("lit", false)) or o.life > 0.6

	const ROCKET_SZ := Vector2(150.0, 56.0)

	static func tick_rocket(o: MargulonOrd, lay: MgLayer, delta: float) -> void:
		var st := o.fx_state
		var dir := Vector2.from_angle(o.ang)
		var tail := o.global_position + rocket_up(o) - dir * ROCKET_SZ.x * 0.46
		# the contrail: recent nozzle positions (world space), drawn by draw_rocket as a thick fading ribbon
		var hist: Array = st.get("hist", [])
		if lit(o):
			hist.push_front(tail)
			if hist.size() > 26:
				hist.pop_back()
		st["hist"] = hist
		if not lit(o):
			return
		var sm = st.get("smoke")
		if not is_instance_valid(sm):
			var homing := not o.steered
			sm = MargulonFx.burst(lay, tail, {"one_shot": false, "tex": MargulonFx.tex("smoke"), "mat": MargulonFx.anim_mat(4, 2),
				"amount": 120, "life": 1.2, "explo": 0.0, "spread": 180.0, "v": [5.0, 35.0], "grav": Vector2(0, -20),
				"scale": [0.45, 0.7], "curve": [[0.0, 0.3], [0.25, 1.0], [1.0, 2.2]], "angle": true, "spin": 35.0,
				"anim": 0.0, "anim_offset": true,
				"cols": ([Color(1.0, 0.82, 0.55, 0.55), Color(0.84, 0.82, 0.8, 0.4), Color(0.62, 0.62, 0.62, 0.4), Color(0.55, 0.55, 0.55, 0.0)] if homing else
					[Color(1.0, 0.8, 0.5, 0.55), Color(0.74, 0.72, 0.7, 0.4), Color(0.5, 0.5, 0.5, 0.4), Color(0.45, 0.45, 0.45, 0.0)]),
				"offs": [0.0, 0.05, 0.5, 1.0], "z": -1})
			st["smoke"] = sm
			o.tree_exiting.connect(func() -> void:
				if is_instance_valid(sm) and sm.is_inside_tree():
					sm.emitting = false
					sm.get_tree().create_timer(1.4, false).timeout.connect(sm.queue_free))
		sm.global_position = tail
		# a short hot fire tail and the odd spark spitting out of the nozzle
		var rg: float = float(st.get("ring", 0.0)) - delta
		if rg <= 0.0:
			rg = 0.035
			lay.spawn({"p": tail, "v": -dir * randf_range(120.0, 220.0), "drag": 3.0, "life": 0.2,
				"tex": MargulonFx.tex("flare"), "s0": randf_range(34.0, 48.0), "s1": 10.0, "rot": randf() * TAU,
				"c0": Color(1.0, 0.92, 0.7, 0.9), "c1": Color(1.0, 0.4, 0.1, 0.0), "layer": 2})
			if randf() < 0.45:
				lay.spawn({"p": tail, "v": (-dir + dir.orthogonal() * randf_range(-0.5, 0.5)).normalized() * randf_range(200.0, 420.0),
					"drag": 2.0, "acc": Vector2(0, 300), "life": 0.3, "tex": MargulonFx.tex("streak"), "s0": 10.0, "s1": 3.0,
					"stretch": 0.06, "c0": Color(WHITE_HOT, 1.0), "c1": Color(ORANGE, 0.0), "layer": 2})
		st["ring"] = rg

	static func draw_rocket(o: MargulonOrd) -> void:
		var tm := Time.get_ticks_msec() / 1000.0
		var dir := Vector2.from_angle(o.ang)
		var up := rocket_up(o)
		var sz := ROCKET_SZ
		var gp := o.global_position
		# contrail: a thick pale ribbon through the recent nozzle positions, fading and widening behind
		var hist: Array = o.fx_state.get("hist", [])
		if hist.size() > 2:
			for i in hist.size() - 1:
				var k := 1.0 - float(i) / hist.size()
				var a: Vector2 = hist[i] - gp
				var b: Vector2 = hist[i + 1] - gp
				o.draw_line(a, b, Color(0.92, 0.9, 0.86, 0.28 * k), 26.0 - 12.0 * k, true)
				if i < 6:   # the hot first stretch
					o.draw_line(a, b, Color(1.0, 0.75, 0.4, 0.55 * (1.0 - i / 6.0)), 10.0, true)
		# shadow on the ground
		o.draw_set_transform(Vector2.ZERO, o.ang, Vector2(1.0, 0.45))
		o.draw_rect(Rect2(-sz.x * 0.45, -11.0, sz.x * 0.9, 22.0), Color(0, 0, 0, 0.26))
		o.draw_set_transform(Vector2.ZERO)
		var flip := absf(wrapf(o.ang, -PI, PI)) > PI * 0.5
		if not lit(o):   # coasting after the kick: just the body, a wobble, a wisp from the nozzle
			var wob := sin(tm * 30.0) * 0.06
			o.draw_set_transform(up, o.ang + wob, Vector2(1, -1) if flip else Vector2.ONE)
			o.draw_texture_rect(MargulonFx.tex("rocket"), Rect2(-sz * 0.5, sz), false)
			o.draw_set_transform(Vector2.ZERO)
			return
		# exhaust: a wide orange light, a long flickering flame with a white-hot core, a mach diamond or two
		var fl := 0.85 + 0.15 * sin(tm * 70.0) + randf_range(-0.1, 0.1)
		var base := up - dir * sz.x * 0.46
		o.draw_texture_rect(Vfx.glow(), Rect2(base - Vector2(70, 70), Vector2(140, 140)), false, Color(ORANGE, 0.5))
		o.draw_texture_rect(Vfx.glow(), Rect2(base - Vector2(30, 30), Vector2(60, 60)), false, Color(WHITE_HOT, 0.7))
		var ft := MargulonFx.tex("flash")
		o.draw_set_transform(base, o.ang + PI)
		o.draw_texture_rect_region(ft, Rect2(Vector2(-18, -30) * fl, Vector2(150, 60) * fl),
			MargulonFx.region(ft, int(tm * 30.0) % 4, 4), Color(1.0, 0.8, 0.5, 0.95))
		o.draw_texture_rect_region(ft, Rect2(Vector2(-8, -14) * fl, Vector2(80, 28) * fl),
			MargulonFx.region(ft, (int(tm * 30.0) + 2) % 4, 4), Color(1, 1, 1, 1.0))
		for m in 2:   # shock diamonds
			var dx := (34.0 + m * 30.0) * fl
			o.draw_colored_polygon(PackedVector2Array([Vector2(dx - 8, 0), Vector2(dx, -6), Vector2(dx + 8, 0), Vector2(dx, 6)]),
				Color(1.0, 0.95, 0.8, 0.8 - m * 0.3))
		o.draw_set_transform(Vector2.ZERO)
		o.draw_set_transform(up, o.ang, Vector2(1, -1) if flip else Vector2.ONE)
		o.draw_texture_rect(MargulonFx.tex("rocket"), Rect2(-sz * 0.5, sz), false)
		o.draw_set_transform(Vector2.ZERO)

	# ---------------------------------------------------------------- gunship --
	static func gun_pos(o: MargulonOrd) -> Vector2:
		return o.global_position + Vector2.from_angle(o.ang) * Heli.LEN * 0.44 + Vector2(0, -o.z + 18.0)

	static func tick_gunship(o: MargulonOrd, lay: MgLayer, delta: float) -> void:
		var st := o.fx_state
		st["kick"] = maxf(0.0, float(st.get("kick", 0.0)) - delta * 12.0)
		var d = st.get("dust")
		if not is_instance_valid(d):
			d = Heli.make_dust(lay)
			st["dust"] = d
			o.tree_exiting.connect(func() -> void:
				if is_instance_valid(d) and d.is_inside_tree():
					d.emitting = false
					d.get_tree().create_timer(1.2, false).timeout.connect(d.queue_free))
			# the area ring: drawn as a ground ring under everything, for as long as the gunship is there
		d.global_position = o.global_position
		# see-through: when any champion (either team) stands under the drawn helicopter, fade it so it never
		# hides a fight. 1 = clear, 0 = someone underneath.
		var up := o.global_position + Vector2(0, -o.z)
		var under := false
		for c in lay.world.champions.values():
			if is_instance_valid(c) and not c.dead and (c.global_position + Vector2(0, -40.0)).distance_to(up) < Heli.LEN * 0.55:
				under = true
				break
		st["see"] = move_toward(float(st.get("see", 1.0)), 0.0 if under else 1.0, delta * 5.0)

	static func draw_gunship(o: MargulonOrd) -> void:
		var st := o.fx_state
		var tm := Time.get_ticks_msec() / 1000.0
		# the 900 area, at its true size on the ground (relative to us: the ord moves, the area doesn't)
		var c := o.center - o.global_position
		var r := o.radius
		if r > 0.0:
			o.draw_set_transform(Vector2.ZERO)
			# vision: the whole area is lit (a pale searchlight wash plus one slow sweeping beam) so it reads as "seen"
			o.draw_circle(c, r, Color(1.0, 0.96, 0.82, 0.09))
			var sw := tm * 0.7
			var beam := PackedVector2Array([c])
			for k in 13:
				beam.append(c + Vector2.from_angle(sw - 0.22 + 0.44 * k / 12.0) * r)
			o.draw_colored_polygon(beam, Color(1.0, 0.97, 0.85, 0.07))
			o.draw_circle(c, r, Color(LOCK, 0.03))
			o.draw_arc(c, r, 0, TAU, 160, Color(0, 0, 0, 0.35), 10.0, true)
			o.draw_arc(c, r, 0, TAU, 160, Color(LOCK, 0.9), 5.0, true)
			o.draw_arc(c, r - 14.0, 0, TAU, 160, Color(LOCK, 0.25), 12.0, true)
			for i in 72:
				var an := tm * 0.12 + i * TAU / 72.0
				var l := 20.0 if i % 6 == 0 else 9.0
				o.draw_line(c + Vector2.from_angle(an) * (r - 6.0), c + Vector2.from_angle(an) * (r - 6.0 - l), Color(VIOLET, 0.55), 2.0)
		# the gunship's "summoning circle", dragged along on the ground under it like a cheap decal
		var sp := 0.5 + 0.5 * minf(o.life / 0.4, 1.0)
		o.draw_arc(Vector2.ZERO, 120.0 * sp, 0, TAU, 48, Color(VIOLET, 0.0), 1.0)
		o.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.62))
		o.draw_arc(Vector2.ZERO, 125.0 * sp, 0, TAU, 64, Color(VIOLET, 0.45), 3.0, true)
		o.draw_arc(Vector2.ZERO, 112.0 * sp, 0, TAU, 64, Color(VIOLET_HOT, 0.25), 1.5, true)
		o.draw_set_transform(Vector2.ZERO)
		MargulonFx.spell_star(o, Vector2.ZERO, 108.0 * sp, -tm * 0.6, Color(VIOLET_HOT, 0.5), 2.0, 0.62, true)
		MargulonFx._exit_chevrons(o, c, r)
		Heli.draw_heli(o, Vector2.ZERO, o.ang, o.z, o.life, minf(o.life / 0.5, 1.0), float(st.get("kick", 0.0)),
			float(st.get("see", 1.0)))


## Enemies inside the 900 area (bigger than the screen) get three chevrons at their feet pointing to the nearest edge,
## with the distance left. Only drawn on the local player's own screen.
static func _exit_chevrons(o: MargulonOrd, c: Vector2, r: float) -> void:
	var me: Champion = o.world.local_champion if o.world != null else null
	if me == null or me.dead or me.team == o.team:
		return
	var rel := me.global_position - o.global_position   # local to the ord
	var out := rel - c
	var d := out.length()
	if d >= r:
		return
	var dn := out / d if d > 1.0 else Vector2.RIGHT
	var tm := Time.get_ticks_msec() / 1000.0
	var side := dn.orthogonal()
	for j in 3:
		var k := fmod(tm * 1.6 + j / 3.0, 1.0)
		var p := rel + dn * (70.0 + 90.0 * k)
		var a := minf(k / 0.15, 1.0) * (1.0 - k * 0.7)
		var pts := PackedVector2Array([p - dn * 20.0 + side * 28.0, p + dn * 10.0, p - dn * 20.0 - side * 28.0])
		o.draw_polyline(pts, Color(0, 0, 0, 0.6 * a), 12.0, true)
		o.draw_polyline(pts, Color(LOCK.lerp(HOT, 0.35), a), 6.0, true)
	var tp := rel + dn * 190.0 + Vector2(-18, 7)
	var txt := "%d" % int(r - d)
	o.draw_string_outline(ThemeDB.fallback_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.8))
	o.draw_string(ThemeDB.fallback_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.92, 0.8, 1.0))


## Minimap overlay: every live gunship area, for both teams (Kits.add_minimap).
static func draw_minimap(c: Control, sc: float, w: World) -> void:
	for n in w.entities.values():
		if not is_instance_valid(n) or not (n is MargulonOrd):
			continue
		var o: MargulonOrd = n
		if o.kind != "gunship" or o.radius <= 0.0:
			continue
		c.draw_circle(o.center * sc, o.radius * sc, Color(LOCK, 0.12))
		c.draw_arc(o.center * sc, o.radius * sc, 0, TAU, 48, Color(LOCK, 0.9), 1.5, true)
		c.draw_circle(o.global_position * sc, 2.5, Color(1, 1, 1, 0.9))


## The gunship's body: shared by the live ord and the exit animation.
class Heli extends RefCounted:
	const LEN := 300.0

	static func make_dust(lay: MgLayer) -> CPUParticles2D:
		return MargulonFx.burst(lay.ground, Vector2.ZERO, {"one_shot": false, "tex": MargulonFx.tex("smoke"),
			"mat": MargulonFx.anim_mat(4, 2), "amount": 36, "life": 1.0, "explo": 0.0, "radius": 70.0, "v": [20.0, 40.0],
			"radial": [220.0, 320.0], "tangential": [160.0, 240.0], "damp": [40.0, 80.0], "scale": [0.5, 1.0],
			"curve": [[0.0, 0.5], [1.0, 1.4]], "angle": true, "spin": 60.0, "anim": 0.0, "anim_offset": true,
			"color": Color(0.8, 0.72, 0.58), "cols": [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)],
			"offs": [0.0, 0.2, 1.0]})

	## n: the canvas item; at: ground position (local); a: heading; z: altitude; t: seconds alive; alpha; kick 0..1.
	## The model thread's helicopter: 16 pre-rendered headings (heli_dirs, 4x4 atlas, row 0 nose screen-right then
	## clockwise, cell centre = rotor axis) plus a 6-frame pre-squashed rotor disc (heli_rotor).
	## n: the canvas item; at: ground position (local); a: heading; z: altitude; t: seconds alive; alpha; kick 0..1.
	## see: 1 = nothing under it (body 80%, rotor disc as rendered, <=35%), 0 = a champion underneath (both halved).
	static func draw_heli(n: CanvasItem, at: Vector2, a: float, z: float, t: float, alpha: float, kick: float, see := 1.0) -> void:
		var ht := MargulonFx.tex("heli_dirs")
		var rt := MargulonFx.tex("heli_rotor")
		var step := TAU / 16.0
		var d := posmod(roundi(a / step), 16)
		var rest := a - d * step   # the leftover angle (< 11 deg) is a slight rotation so turning stays smooth
		rest = wrapf(rest, -PI, PI)
		var reg := MargulonFx.region(ht, d, 4, 4)
		var sz := Vector2(LEN, LEN) * 1.34   # the renders frame the 6.2 m ortho view; the body fills ~75% of a cell
		var bank := sin(t * 1.3) * 0.03
		var body := lerpf(0.5, 0.8, see) * alpha
		var ra := lerpf(0.5, 1.0, see) * alpha
		# ground shadow: the same silhouette flattened on the ground, a soft dark green-grey at ~47% (units stay readable)
		n.draw_set_transform(at, rest, Vector2(1.0, 0.8))
		n.draw_texture_rect_region(ht, Rect2(-sz * 0.5, sz), reg, Color(0.04, 0.06, 0.04, 0.47 * alpha))
		n.draw_set_transform(Vector2.ZERO)
		# the helicopter itself, high above, bobbing, recoiling back along its heading when the chin gun fires
		var up := at + Vector2(0, -z + sin(t * 2.0) * 6.0) - Vector2.from_angle(a) * 6.0 * kick
		n.draw_set_transform(up, rest + bank)
		n.draw_texture_rect_region(ht, Rect2(-sz * 0.5, sz), reg, Color(1, 1, 1, body))
		n.draw_set_transform(Vector2.ZERO)
		# rotor disc (pre-squashed for the camera, already soft and <=35% alpha): cycle its 6 frames
		var rf := int(t * 30.0) % 6
		var rreg := MargulonFx.region(rt, rf, 6, 1)
		var rs := Vector2(sz.x, sz.x * rreg.size.y / rreg.size.x) * (5.6 / 6.2)   # 5.6 m disc in the 6.2 m frame
		var hub := up + Vector2(0, -sz.x * 0.055)   # the mast lifts the disc a little above the body centre
		n.draw_texture_rect_region(rt, Rect2(hub - rs * 0.5, rs), rreg, Color(1, 1, 1, ra))
		if kick > 0.3:   # chin-gun flash at the nose
			var nose := up + Vector2.from_angle(a) * LEN * 0.42 + Vector2(0, 10)
			n.draw_texture_rect(MargulonFx.tex("flare"), Rect2(nose - Vector2.ONE * 24.0, Vector2.ONE * 48.0), false, Color(HOT, kick))


## The gunship flying off after r_end (the ord is gone; this is purely visual).
class HeliExit extends Node2D:
	var ang := 0.0
	var z := 260.0
	var t := 0.0

	func _ready() -> void:
		z_index = 3

	func _process(delta: float) -> void:
		t += delta
		if t > 1.6:
			queue_free()
			return
		global_position += Vector2.from_angle(ang) * (500.0 + 900.0 * t) * delta
		z += 120.0 * delta
		queue_redraw()

	func _draw() -> void:
		Heli.draw_heli(self, Vector2.ZERO, ang, z, t + 10.0, 1.0 - t / 1.6, 0.0)
