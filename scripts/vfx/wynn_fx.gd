class_name WynnFx
extends RefCounted
## Visuals for Wynn the Wise (characters/wynn): "the still point of the storm", an elder sage whose magic is
## breath and current. Visual language (CHARS/wynn/work/PLAN.md section 5, review round 0):
##   jade breath   = soft mint ribbons with a white-hot core and a deep-jade edge (Q river, R bind, AA trail, W/E)
##   willow leaves = small tumbling mint leaves (+ a few gold-thread sparkles)
##   ink-wash      = concentric thin BRUSH rings on the ground (never clear water splashes: not Nad)
##   lantern amber = only around her lantern (passive, E, AA spark)
##   ink-black     = thin brush edge on everything hostile (stun seal, R bind, W edge, enemy drips)
## Support signals (review R0 P1-1): heal = rising white-core motes scaled by the HP actually restored, shield =
## one ivory lattice bubble that stays on while the shield lasts and brightens on each tick, speed = wind streaks.
## Played on every client; gameplay never reads any of it.
##
##   WynnFx.play(w, d)          one World.fx("wfx", d) event (payloads: CHARS/wynn/work/lead/FX_EVENTS.md)
##   WynnFx.register_looks()    projectile looks "wynn_mote" (basic attack) and "wynn_flow" (Q)
##
## Q telegraph (G, 2026-12-07): from the instant she casts, q_mark shows everyone the energy gathering at the first
## point, pointing where it will flow, and the full 800-unit path it will travel; the river itself exists from q_launch on;
## the E destination sigil is drawn only on her own team's clients; the passive thread only for her team.
## Performance: every particle is a record in one WLayer per world, drawn by three canvas items (ground under the
## units, body, additive glow) with a hard cap of MAX_PARTS records; persistent effects (pond, river, ribbon,
## bubbles, sigil) are small state dictionaries drawn analytically. No nodes are created per effect.

# --- palette (PLAN.md section 2 + section 10) ---
const JADE := Color(0.561, 0.89, 0.784)          # #8FE3C8 jade breath body / stole
const HOT := Color(0.847, 1.0, 0.941)            # #D8FFF0 white-hot core
const DEEP := Color(0.184, 0.549, 0.439)         # #2F8C70 deep-jade edge
const MINT_SH := Color(0.31, 0.686, 0.584)       # #4FAF95
const INK := Color(0.063, 0.125, 0.11)           # #10201C ink-black brush edge
const IVORY := Color(0.929, 0.902, 0.827)        # #EDE6D3
const EDGE := Color(0.86, 0.98, 0.93)            # ivory-mint W edge line
const GOLD := Color(0.847, 0.71, 0.369)          # #D8B55E gold thread
const AMBER := Color(1.0, 0.784, 0.416)          # #FFC86A lantern core
const AMBER_R := Color(1.0, 0.62, 0.239)         # #FF9E3D lantern rim

const CHAR := "wynn"
const HEX6: Array[Vector2] = [Vector2(1, 0), Vector2(0.5, 0.8660254), Vector2(-0.5, 0.8660254), Vector2(-1, 0),
	Vector2(-0.5, -0.8660254), Vector2(0.5, -0.8660254)]
const SOFT_PARTS := 140         # above this, cosmetic debris spawns are thinned (see WLayer.spawn)
const LOD_KINDS := ["", "ripple", "spark", "drip", "rise"]
const MAX_PARTS := 900          # all Wynns of a world share one layer (5 Wynns at full load stay < 600)
const SQ := 0.62                # ground-plane squash for the 50 deg camera (same as Margulon / G.)
const W_RADIUS := 500.0
const Q_SPEED := 2000.0
const Q_RANGE := 800.0
const Q_WIDTH := 160.0
const R_TICK_TRAVEL := 0.16     # seconds a damage pulse takes to run along the ribbon
const LEAF_K := 1.9             # leaf records are authored small; drawn this much bigger (game-zoom readability)

## Fallback sockets (screen px from her feet, facing right) until characters/wynn/fx/sockets.json exists.
## They match the harness stand-in (tools/wynn_fx/standin.png) and the PLAN proportions (~126 px to the bun).
const FALLBACK := {
	"": {"hand_R": Vector2(26, -72), "hand_L": Vector2(-20, -58), "staff_tip": Vector2(40, -160),
		"lantern": Vector2(44, -128), "chest": Vector2(0, -80), "head": Vector2(0, -106),
		"stole_a": Vector2(-31, -40), "stole_b": Vector2(24, -92), "feet": Vector2.ZERO},
	"calm": {"hand_R": Vector2(16, -92), "hand_L": Vector2(-16, -92), "staff_tip": Vector2(46, -78),
		"lantern": Vector2(42, -64), "chest": Vector2(0, -98), "head": Vector2(0, -124),
		"stole_a": Vector2(-40, -100), "stole_b": Vector2(40, -100), "feet": Vector2.ZERO},
	"omni": {"hand_R": Vector2(26, -72), "hand_L": Vector2(-10, -138), "staff_tip": Vector2(40, -160),
		"lantern": Vector2(-12, -152), "chest": Vector2(0, -80), "head": Vector2(0, -106),
		"stole_a": Vector2(-31, -40), "stole_b": Vector2(24, -92), "feet": Vector2.ZERO},
	"pacify": {"hand_R": Vector2(26, -72), "hand_L": Vector2(38, -80), "staff_tip": Vector2(40, -160),
		"lantern": Vector2(44, -128), "chest": Vector2(0, -80), "head": Vector2(0, -106),
		"stole_a": Vector2(-31, -40), "stole_b": Vector2(36, -82), "feet": Vector2.ZERO},
}
## Engine clip keys -> the anim thread's clip names (sockets.json may use either).
const CLIP_ALIAS := {"idle@calm": "w_loop", "enter@calm": "cast_w", "exit@calm": "w_end", "fidget@calm": "w_loop",
	"hurt@calm": "w_hurt", "idle@omni": "e_loop", "fidget@omni": "e_loop", "hurt@omni": "e_loop", "stun@omni": "e_loop",
	"idle@pacify": "r_loop", "fidget@pacify": "r_loop", "hurt@pacify": "r_loop"}

## Calligraphy glyphs for the R "hush" seal and the Q stun seal: polylines in a [-1, 1] box.
const GLYPHS := [
	[[Vector2(-0.8, -0.5), Vector2(0.0, -0.62), Vector2(0.8, -0.5)], [Vector2(0.0, -0.9), Vector2(0.05, 0.2), Vector2(-0.25, 0.85)],
		[Vector2(-0.7, 0.15), Vector2(-0.35, 0.45)], [Vector2(0.4, 0.1), Vector2(0.8, 0.6)]],
	[[Vector2(-0.85, -0.1), Vector2(-0.3, -0.3), Vector2(0.3, 0.05), Vector2(0.85, -0.15)],
		[Vector2(-0.5, -0.85), Vector2(-0.45, 0.75)], [Vector2(0.35, -0.7), Vector2(0.45, 0.85)]],
	[[Vector2(-0.7, -0.75), Vector2(0.7, -0.75), Vector2(0.55, 0.0)], [Vector2(-0.75, 0.15), Vector2(0.0, 0.05), Vector2(0.8, 0.25)],
		[Vector2(0.0, -0.4), Vector2(-0.1, 0.9)]],
]

static var _layers := {}
static var _tex := {}
static var profile := false   # the capture harness turns on the per-section budget log
static var sub := {}   # budget log: draw time per section (harness reads it)
static var _rings: Dictionary = {}   # brush_ring shape cache
static var _sockets = null
static var _hexes: PackedVector2Array = PackedVector2Array()
## Capture harness hook: called with every event (labels burned into the captures). Unused in the game.
static var trace := Callable()


# =================================================================== entry ===

static func register_looks() -> void:
	for n in ["glow", "flare", "leaf", "petal", "ink", "puff"]:
		tex(n)   # generate the runtime textures at load, not on the first cast (~10 ms once)
	hexes()
	Kits.add_look("wynn_mote", func(p: Projectile) -> void: _dress(p, "mote"))
	Kits.add_look("wynn_flow", func(p: Projectile) -> void: _dress(p, "flow"))


## The projectile looks: an empty node that binds the projectile to the layer, which draws it.
static func _dress(p: Projectile, kind: String) -> void:
	if p == null:
		return
	var n := LookBind.new()
	n.kind = kind
	p.add_child(n)


static func layer(w: World) -> WLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = WLayer.new()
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


## Whether a ground point is visible to the local player (fog of war).
static func seen(w: World, p: Vector2) -> bool:
	if w == null or w.fog == null or not w.fog.enabled:
		return true
	return w.fog.point_visible(p, w.local_team)


static func shown(u: Unit) -> bool:
	return u != null and not u.dead and u.is_visible_in_tree()


## Visual height of a unit's body (jump arcs) on engines that have it, else 0.
static func _lift(u) -> float:
	var v = u.get("lift") if u != null else null
	return float(v) if v != null else 0.0


## Chest height point of any unit (works on plain circles too).
static func hitpos(t: Unit) -> Vector2:
	if t != null and str(t.get("char_id")) == CHAR:
		return t.global_position + socket(t, "chest")
	if t.sprite == null:   # stock circle: its centre is its body
		return t.global_position - Vector2(0, _lift(t))
	# a sprite: 55% of the way from its feet (sprite offset) to the top of its body (the art's own height), so a
	# tall Margulon is hit in the chest, not at the hat, and a short unit is not hit above its head
	if t.sprite_info != null and t.has_method("bar_top"):
		var fy := float(t.sprite_info.offset.y) * float(t.stats.get("size", 1.0))
		var ty := t.bar_top() + 12.0
		return t.global_position + Vector2(0, lerpf(fy, ty, 0.55) - _lift(t))
	return t.global_position + Vector2(0, -minf(t.radius * 0.9 + 20.0, 80.0) - _lift(t))


# ================================================================ textures ===

static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	match name:
		"glow":
			t = Vfx.glow()
		"flare":
			t = _make_flare()
		"leaf":
			t = _make_leaf()
		"petal":
			t = _make_petal()
		"ink":
			t = _make_ink()
		"puff":
			t = _make_puff()
	_tex[name] = t
	return t


## A willow leaf (64x24, white, lanceolate and slightly curved, lighter midrib, darker edge; tinted per record).
static func _make_leaf() -> Texture2D:
	var W := 64
	var H := 24
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var u := (x + 0.5) / W
			var v := ((y + 0.5) / H - 0.5) * 2.0
			v -= 0.22 * sin(PI * u)                       # gentle curve
			var h := 0.82 * pow(maxf(sin(PI * pow(u, 0.8)), 0.0), 0.85)
			var inside := clampf((h - absf(v)) * 9.0, 0.0, 1.0)
			if inside <= 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, 0))
				continue
			var rel := absf(v) / maxf(h, 0.01)
			var lum := lerpf(1.0, 0.72, rel * rel)
			if absf(v) < 0.07 and u > 0.08 and u < 0.9:
				lum = 1.0
			# faint side veins
			var vein := absf(fposmod(u * 7.0 + absf(v) * 2.2, 1.0) - 0.5)
			if vein < 0.06 and rel < 0.8:
				lum = minf(lum + 0.08, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, inside))
	return ImageTexture.create_from_image(img)


## A lotus petal (32x32): rounded teardrop, white centre, slightly darker rim.
static func _make_petal() -> Texture2D:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n - 0.5
			var v := (y + 0.5) / n                       # 0 = tip, 1 = base
			var w := 0.44 * pow(maxf(sin(PI * clampf(v, 0.0, 1.0)), 0.0), 0.55) * (0.65 + 0.35 * v)
			var inside := clampf((w - absf(u)) * 30.0, 0.0, 1.0) * clampf((0.97 - v) * 20.0, 0.0, 1.0)
			var rel := absf(u) / maxf(w, 0.01)
			var lum := lerpf(1.0, 0.8, rel * rel) * lerpf(0.92, 1.0, v)
			img.set_pixel(x, y, Color(lum, lum, lum, inside))
	return ImageTexture.create_from_image(img)


## An ink blot (48 px): a few overlapping blobs with a firm edge (drips, splats, the R drag trail).
static func _make_ink() -> Texture2D:
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var blobs: Array[Vector3] = []
	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.22)
		blobs.append(Vector3(0.5 + cos(a) * r, 0.5 + sin(a) * r, rng.randf_range(0.12, 0.24)))
	for y in n:
		for x in n:
			var u := (x + 0.5) / n
			var v := (y + 0.5) / n
			var acc := 0.0
			for b in blobs:
				var dd := Vector2(u - b.x, v - b.y).length() / b.z
				acc += maxf(0.0, 1.0 - dd * dd)
			var a2 := clampf((acc - 0.45) * 5.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a2))
	return ImageTexture.create_from_image(img)


## A soft steam/mist puff (48 px).
static func _make_puff() -> Texture2D:
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
			var r := p.length()
			var a := clampf(1.0 - r, 0.0, 1.0)
			a *= 0.8 + 0.2 * sin(atan2(p.y, p.x) * 3.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)


## A 4-point star flare (64 px): gold-thread sparkles, the AA amber spark, impact glints.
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


## Hex cell centres inside the unit disc (the W shield lattice).
static func hexes() -> PackedVector2Array:
	if _hexes.is_empty():
		var s := 0.34
		for j in range(-4, 5):
			for i in range(-4, 5):
				var c := Vector2((i + (0.5 if j % 2 != 0 else 0.0)) * s * 1.732, j * s * 1.5)
				if c.length() < 1.1:
					_hexes.append(c)
	return _hexes


# ================================================================= sockets ===

## A point on Wynn relative to her unit position. Reads res://characters/wynn/fx/sockets.json (G.'s format:
## clip -> row -> [frame -> {name: [x, y]}], feet-relative sheet px) when the anim thread has published it,
## else FALLBACK by animation set and facing.
## `ev`: read the frame of that sockets.json event ("mote" = the attack's release frame) instead of the frame shown,
## so a projectile spawned a frame early or late still leaves the lantern/palm where the art releases it.
static func socket(u: Unit, name: String, ev := "") -> Vector2:
	if u == null:
		return Vector2.ZERO
	if _sockets == null:
		_sockets = {}
		var path := "res://characters/%s/fx/sockets.json" % CHAR
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_sockets = parsed
	var lift := Vector2(0, -_lift(u))
	var spr: AnimatedSprite2D = u.sprite
	if spr != null and not (_sockets as Dictionary).is_empty():
		var anim := str(spr.animation)
		var clip := anim.get_slice("/", 0).get_slice(":", 0)
		var row := anim.get_slice("/", 1) if anim.contains("/") else "0"
		var by_clip = _sockets.get(clip)
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(str(CLIP_ALIAS.get(clip, "")))
		if not (by_clip is Dictionary) and clip.contains("#"):
			# list variants: the engine names the k-th entry of "attack": [..] "attack#k"; its sockets are stored
			# under the sheet's clip name ("attack#1" -> "attack2")
			var base := clip.get_slice("#", 0)
			by_clip = _sockets.get(base + str(int(clip.get_slice("#", 1)) + 1))
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(clip.get_slice("@", 0).get_slice("#", 0), _sockets.get("idle"))
		if by_clip is Dictionary and by_clip.has(row):
			var frames = by_clip[row]
			if frames is Array and frames.size() > 0:
				var fi := spr.frame
				var evs = by_clip.get("events")
				if ev != "" and evs is Dictionary and evs.has(ev):
					fi = int(evs[ev])
				var fr = frames[clampi(fi, 0, frames.size() - 1)]
				if fr is Dictionary and fr.get(name) is Array:
					var xy: Array = fr[name]
					return feet(u) + Vector2(float(xy[0]), float(xy[1])) * absf(spr.scale.y) + lift
	var pose := str(u.get("anim_set")) if u.get("anim_set") != null else ""
	var tab: Dictionary = FALLBACK.get(pose, FALLBACK[""])
	var base: Dictionary = FALLBACK[""]
	var v: Vector2 = tab.get(name, base.get(name, Vector2(0, -80)))
	var sx := 1.0 if cos(u.face_angle) >= 0.0 else -1.0
	if spr != null and u.sprite_info != null and int(u.sprite_info.get("dirs", 1)) == 1:
		sx = -1.0 if spr.flip_h else 1.0
	var size := float(u.stats.get("size", 1.0))
	if spr == null:
		size *= 0.7   # stock circle: keep things close to it
	return feet(u) + Vector2(v.x * sx, v.y) * size + lift


## Her feet relative to the unit position (the sprite block's offset times her size).
static func feet(u: Unit) -> Vector2:
	if u == null or u.sprite_info == null:
		return Vector2.ZERO
	return Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))


static func has_sockets() -> bool:
	return _sockets is Dictionary and not (_sockets as Dictionary).is_empty()


# ========================================================== shape helpers ===

## Draws a quad strip (left edge L, right edge R, one colour per rung) as ONE triangle-array command, so a
## 120-segment ring costs one canvas command instead of 120 (the 5-Wynn budget).
static func strip(n: CanvasItem, L: PackedVector2Array, R: PackedVector2Array, C: PackedColorArray) -> void:
	var m := L.size()
	if m < 2:
		return
	var pts := PackedVector2Array()
	pts.resize(m * 2)
	var cols := PackedColorArray()
	cols.resize(m * 2)
	var idx := PackedInt32Array()
	idx.resize((m - 1) * 6)
	for i in m:
		pts[i * 2] = L[i]
		pts[i * 2 + 1] = R[i]
		cols[i * 2] = C[i]
		cols[i * 2 + 1] = C[i]
		if i > 0:
			var b := (i - 1) * 6
			var a := (i - 1) * 2
			idx[b] = a
			idx[b + 1] = a + 2
			idx[b + 2] = a + 3
			idx[b + 3] = a
			idx[b + 4] = a + 3
			idx[b + 5] = a + 1
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, pts, cols)


## A tapered, optionally twisting silk band along `pts`: deep-jade edge + mint body (+ ink outline when `ink` > 0)
## on a normal-blend canvas. Widths go w0 (first point) -> w1 (last), alpha a0 -> a1. `twist` (turns along the
## band) narrows it where the silk shows its edge; `phase` slides the twist.
static func band(n: CanvasItem, pts: PackedVector2Array, w0: float, w1: float, a0: float, a1: float, twist := 0.0,
		phase := 0.0, ink := 0.0, body := JADE, edge := DEEP) -> void:
	var cnt := pts.size()
	if cnt < 2:
		return
	var nrm := _normals(pts)
	var layers: Array = []
	if ink > 0.0:
		layers.append([1.0, 3.0, Color(INK, ink)])
	layers.append([1.0, 0.0, edge])
	layers.append([0.62, 0.0, body])
	for L in layers:
		var k: float = L[0]
		var extra: float = L[1]
		var col: Color = L[2]
		var SL := PackedVector2Array()
		var SR := PackedVector2Array()
		var SC := PackedColorArray()
		for i in cnt:
			var s := float(i) / float(cnt - 1)
			var tw := 1.0
			if twist > 0.0:
				tw = 0.35 + 0.65 * absf(cos(s * twist * PI + phase))
			var wd := (lerpf(w0, w1, s) * tw * k + extra) * 0.5
			var c := Color(col, col.a * lerpf(a0, a1, s))
			SL.append(pts[i] + nrm[i] * wd)
			SR.append(pts[i] - nrm[i] * wd)
			SC.append(c)
		strip(n, SL, SR, SC)


## The white-hot core line of a band (additive canvas).
static func core(n: CanvasItem, pts: PackedVector2Array, w0: float, w1: float, a0: float, a1: float, col := HOT) -> void:
	var cnt := pts.size()
	if cnt < 2:
		return
	var nrm := _normals(pts)
	var SL := PackedVector2Array()
	var SR := PackedVector2Array()
	var SC := PackedColorArray()
	for i in cnt:
		var s0 := float(i) / float(cnt - 1)
		var wa := lerpf(w0, w1, s0) * 0.5
		SL.append(pts[i] + nrm[i] * wa)
		SR.append(pts[i] - nrm[i] * wa)
		SC.append(Color(col, lerpf(a0, a1, s0)))
	strip(n, SL, SR, SC)


static func _normals(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cnt := pts.size()
	out.resize(cnt)
	for i in cnt:
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, cnt - 1)]
		var t := (b - a)
		if t.length_squared() < 0.0001:
			t = Vector2.RIGHT
		out[i] = t.normalized().orthogonal()
	return out


## An ink-wash brush ring on the ground (squashed): the width swells and thins along the circle like one brush
## stroke, with a dry-brush gap. `span` < TAU draws an arc from a0 (the sigil drawing itself).
static func brush_ring(n: CanvasItem, c: Vector2, r: float, w: float, col: Color, seed: float, sq := SQ,
		a0 := 0.0, span := TAU, gap := true) -> void:
	if r < 1.0 or w <= 0.05 or col.a <= 0.003:
		return
	var segs := clampi(int(r * absf(span) / 30.0), 12, 56)
	# the ring's shape (direction + brush pressure per rung) depends only on these, so it is cached: per frame a
	# ring is then one scale-and-append loop and ONE triangle-array command (5 Wynns draw ~25 rings a frame)
	var key := "%d|%.2f|%.2f|%.3f|%.3f|%d" % [segs, seed, sq, a0, span, int(gap)]
	var shape: Array = _rings.get(key, [])
	if shape.is_empty():
		var dvs := PackedVector2Array()
		var fs := PackedFloat32Array()
		var afs := PackedFloat32Array()
		for i in segs + 1:
			var s := float(i) / float(segs)
			var a := a0 + span * s
			var f := 0.65 + 0.3 * sin(a * 2.0 + seed) + 0.18 * sin(a * 5.0 + seed * 1.7)
			if gap:
				f *= clampf(absf(sin((a + seed) * 0.5)) * 3.0, 0.0, 1.0)    # one dry-brush gap per ring
			if span < TAU - 0.01:
				f *= clampf(s * 8.0, 0.0, 1.0) * clampf((1.0 - s) * 8.0, 0.25, 1.0)
			dvs.append(Vector2(cos(a), sin(a) * sq))
			fs.append(clampf(f, 0.0, 1.3))
			afs.append(clampf(f * 1.2, 0.0, 1.0))
		shape = [dvs, fs, afs]
		if _rings.size() > 400:
			_rings.clear()
		_rings[key] = shape
	var dv: PackedVector2Array = shape[0]
	var ff: PackedFloat32Array = shape[1]
	var af: PackedFloat32Array = shape[2]
	var m := dv.size()
	var SL := PackedVector2Array()
	SL.resize(m)
	var SR := PackedVector2Array()
	SR.resize(m)
	var SC := PackedColorArray()
	SC.resize(m)
	var hw := w * 0.5
	for i in m:
		var wd := hw * ff[i]
		SL[i] = c + dv[i] * (r + wd)
		SR[i] = c + dv[i] * (r - wd)
		SC[i] = Color(col, col.a * af[i])
	strip(n, SL, SR, SC)


## One tapered calligraphy stroke through `pts` (thick in the middle, pointed ends). `reveal` 0..1 draws it head-first.
static func stroke(n: CanvasItem, pts: PackedVector2Array, w: float, col: Color, reveal := 1.0) -> void:
	var cnt := pts.size()
	if cnt < 2 or reveal <= 0.0:
		return
	# resample along the polyline (smooth enough with 14 samples per stroke)
	var smp := PackedVector2Array()
	var lens := PackedFloat32Array([0.0])
	var total := 0.0
	for i in cnt - 1:
		total += pts[i].distance_to(pts[i + 1])
		lens.append(total)
	if total < 0.5:
		return
	var N := 14
	var seg := 0
	for k in N + 1:
		var d := total * float(k) / N * reveal
		while seg < cnt - 2 and lens[seg + 1] < d:
			seg += 1
		var sl := maxf(lens[seg + 1] - lens[seg], 0.001)
		smp.append(pts[seg].lerp(pts[seg + 1], clampf((d - lens[seg]) / sl, 0.0, 1.0)))
	var nrm := _normals(smp)
	var SL := PackedVector2Array()
	var SR := PackedVector2Array()
	var SC := PackedColorArray()
	for i in N + 1:
		var s0 := float(i) / N
		var wa := w * (0.25 + 0.75 * pow(sin(PI * clampf(s0 * 0.9 + 0.08, 0.0, 1.0)), 0.6)) * 0.5
		if i == N:
			wa *= 0.3
		SL.append(smp[i] + nrm[i] * wa)
		SR.append(smp[i] - nrm[i] * wa)
		SC.append(col)
	strip(n, SL, SR, SC)


## A calligraphy glyph (GLYPHS[idx]) centred at `c`, `s` px half-size.
static func glyph(n: CanvasItem, idx: int, c: Vector2, s: float, w: float, col: Color, rot := 0.0, reveal := 1.0) -> void:
	var g: Array = GLYPHS[idx % GLYPHS.size()]
	var m := g.size()
	for j in m:
		var r := clampf(reveal * m - j, 0.0, 1.0)
		if r <= 0.0:
			break
		var line: Array = g[j]
		var pts := PackedVector2Array()
		for v in line:
			pts.append(c + (v as Vector2).rotated(rot) * s)
		stroke(n, pts, w, col, r)


static func bez(a: Vector2, c: Vector2, b: Vector2, s: float) -> Vector2:
	return a.lerp(c, s).lerp(c.lerp(b, s), s)


static func ease_out(f: float) -> float:
	return 1.0 - (1.0 - f) * (1.0 - f)


# ================================================================== layer ===

class WLayer extends Node2D:
	var world: World
	var ground: WCanvas
	var body: WCanvas
	var glow: WCanvas
	var parts: Array = []
	var t := 0.0
	var motes := {}       # projectile instance id -> AA mote state
	var rivers: Array = []  # Q rivers in flight
	var ponds := {}       # Wynn id -> W pond state
	var bubbles := {}     # unit id -> W shield bubble state
	var heals: Array = [] # pending heal measurements [uid, hp0, t, scale]
	var omni := {}        # Wynn id -> E state
	var binds := {}       # Wynn id -> R state
	var pas := {}         # Wynn id -> passive state (lantern, streaks, thread)
	var faded := {}       # unit id -> true while E changes her sprite alpha
	var peak := 0
	var cost_us := 0      # CPU time of the last frame (update + the three _draw calls), for the budget log
	var peak_us := 0
	var last_us := 0      # the whole previous frame (update + draws)
	var _t0 := 0
	var prof := [0, 0, 0, 0]   # last frame: update, ground, body, glow (us) -- budget log only
	var prof_peak := [0, 0, 0, 0]

	func _ready() -> void:
		z_index = 2
		ground = WCanvas.new()
		ground.lay = self
		ground.which = 0
		ground.z_index = -1
		(world.under_layer if world.under_layer != null else world.fx_layer).add_child(ground)
		body = WCanvas.new()
		body.lay = self
		body.which = 1
		body.z_index = 3
		add_child(body)
		glow = WCanvas.new()
		glow.lay = self
		glow.which = 2
		glow.z_index = 4
		glow.material = Vfx.add_material()
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()
		for id in faded.keys():
			var u := WynnFx.any_unit(id)
			if u != null and u.sprite != null:
				u.sprite.self_modulate = Color.WHITE

	# ----------------------------------------------------------- particles --
	## Record keys: p, v, acc, drag, z/vz/g (height), life, t, kind, layer 0 ground / 1 body / 2 glow, tex, s0/s1,
	## c0/cm/c1, rot/av, tumble (leaf flip rate), squash, fu (follow unit) + off, delay, orbit (a, av, r, rv, vz).
	func spawn(d: Dictionary) -> void:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		# level of detail: past SOFT_PARTS live records, cosmetic debris (leaves, motes, ripples, sparks, drips) is
		# thinned progressively, so 5 Wynns in one fight keep their readable shapes and lose only clutter
		if parts.size() > SOFT_PARTS and not d.has("on_end") and LOD_KINDS.has(str(d.get("kind", ""))) \
				and randf() < float(parts.size() - SOFT_PARTS) / float(MAX_PARTS - SOFT_PARTS) * 2.0:
			return
		d["t"] = -float(d.get("delay", 0.0))
		if not d.has("z"):
			d["z"] = 0.0
		if d.has("orbit"):
			_step_orbit(d, 0.0)
		parts.append(d)

	func _process(delta: float) -> void:
		if not is_instance_valid(world):
			return
		_t0 = Time.get_ticks_usec()
		if t > 1.0 and cost_us > peak_us:
			prof_peak = prof.duplicate()
		peak_us = maxi(peak_us, cost_us) if t > 1.0 else 0
		last_us = cost_us
		cost_us = 0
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
			if q.has("orbit"):
				_step_orbit(q, delta)
				i += 1
				continue
			if q.has("fu"):
				var fu := WynnFx.any_unit(q.fu)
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
				q.vz -= float(q.get("g", 900.0)) * delta
				q.z += q.vz * delta
				if q.z < 0.0:
					q.z = 0.0
					if str(q.get("kind", "")) == "drip":
						_splat(q.p, float(q.s0) * 1.6)
						parts.remove_at(i)
						continue
					q.vz = 0.0
					q.v = v * 0.3
					q.av = float(q.get("av", 0.0)) * 0.3
					if q.has("tumble"):
						q.tumble = 0.0
			q.rot = float(q.get("rot", 0.0)) + float(q.get("av", 0.0)) * delta
			i += 1
		peak = maxi(peak, parts.size())
		_update_states(delta)
		cost_us += Time.get_ticks_usec() - _t0
		prof[0] = Time.get_ticks_usec() - _t0
		ground.queue_redraw()
		body.queue_redraw()
		glow.queue_redraw()

	## A leaf circling a point or a unit: angle a (+av), radius r (+rv, or r0 -> r1 eased with "conv"), height z (+vz).
	func _step_orbit(q: Dictionary, delta: float) -> void:
		var c: Vector2 = q.get("c", Vector2.ZERO)
		if q.has("fu"):
			var fu := WynnFx.any_unit(q.fu)
			if fu != null:
				c = fu.global_position
				q.c = c
		q.a = float(q.a) + float(q.get("av", 0.0)) * delta
		var f := clampf(float(q.t) / float(q.life), 0.0, 1.0)
		if q.has("conv"):
			var e := WynnFx.ease_out(clampf(f / float(q.conv), 0.0, 1.0))
			q.r = lerpf(float(q.r0), float(q.r1), e)
			q.z = lerpf(float(q.z0), float(q.z1), e)
		else:
			q.r = maxf(float(q.r) + float(q.get("rv", 0.0)) * delta, 0.0)
			q.z = float(q.z) + float(q.get("vz", 0.0)) * delta
		var a: float = q.a
		q.p = c + Vector2(cos(a), sin(a) * SQ) * float(q.r)
		q.behind = sin(a) < -0.1 and float(q.r) > 12.0
		q.rot = float(q.get("rot", 0.0)) + float(q.get("rav", 2.0)) * delta

	# ------------------------------------------------------------ spawners --
	## One willow leaf. Cap: 1 record.
	func leaf(p: Vector2, z: float, v: Vector2, vz: float, life: float, size := 16.0, col := JADE, lay := 1, g := 120.0, drag := 1.2) -> void:
		spawn({"p": p, "z": z, "v": v, "vz": vz, "g": g, "drag": drag, "life": life, "tex": WynnFx.tex("leaf"),
			"s0": size, "s1": size * 0.9, "rot": randf() * TAU, "av": randf_range(-4.0, 4.0), "tumble": randf_range(3.0, 7.0),
			"ph": randf() * TAU, "c0": Color(col, 0.0), "cm": Color(col, 0.95), "c1": Color(col, 0.0), "layer": lay, "aspect": 0.42})

	## A leaf orbiting `fu`/`c`. Cap: 1 record.
	func orbit_leaf(c: Vector2, fu: int, a: float, r: float, z: float, life: float, av: float, vz: float, rv := 0.0,
			size := 15.0, col := JADE) -> Dictionary:
		var d := {"orbit": true, "c": c, "a": a, "r": r, "z": z, "av": av, "vz": vz, "rv": rv, "life": life,
			"tex": WynnFx.tex("leaf"), "s0": size, "s1": size * 0.85, "rot": randf() * TAU, "rav": randf_range(-3.0, 3.0),
			"tumble": randf_range(3.0, 6.0), "ph": randf() * TAU, "c0": Color(col, 0.0), "cm": Color(col, 0.95),
			"c1": Color(col, 0.0), "layer": 1, "aspect": 0.42}
		if fu >= 0:
			d["fu"] = fu
		spawn(d)
		return d

	func sparkle(p: Vector2, z: float, size: float, col := GOLD, life := 0.35, v := Vector2.ZERO) -> void:
		spawn({"p": p, "z": z, "v": v, "drag": 2.0, "life": life, "tex": WynnFx.tex("flare"), "s0": size, "s1": size * 0.2,
			"rot": randf() * 0.6, "c0": Color(col, 0.95), "c1": Color(col, 0.0), "layer": 2})

	func soft(p: Vector2, z: float, size: float, col: Color, life: float, s1 := -1.0, lay := 2, fu := -1, off := Vector2.ZERO) -> void:
		var d := {"p": p, "z": z, "life": life, "tex": WynnFx.tex("glow"), "s0": size, "s1": size if s1 < 0.0 else s1,
			"c0": col, "c1": Color(col, 0.0), "layer": lay}
		if fu >= 0:
			d["fu"] = fu
			d["off"] = off
		spawn(d)

	## An ink-wash brush ripple on the ground, r0 -> r1 over life. Cap: 1 record.
	func ripple(p: Vector2, r0: float, r1: float, life: float, col: Color, w := 6.0, fu := -1, delay := 0.0) -> void:
		var d := {"p": p, "life": life, "kind": "ripple", "r0": r0, "r1": r1, "w": w, "c0": col, "seed": float(randi() % 6) * 1.05,
			"layer": 0, "delay": delay}
		if fu >= 0:
			d["fu"] = fu
		spawn(d)

	## Wind streak (thin tapered line trailing `tail`). Cap: 1 record.
	func streak(p: Vector2, z: float, tail: Vector2, v: Vector2, life: float, col: Color, w := 2.2) -> void:
		spawn({"p": p, "z": z, "tail": tail, "v": v, "life": life, "kind": "streak", "s0": w, "c0": col, "c1": Color(col, 0.0), "layer": 1})

	func _splat(p: Vector2, size: float) -> void:
		spawn({"p": p, "life": 0.7, "tex": WynnFx.tex("ink"), "s0": size * 0.6, "s1": size * 1.15, "rot": randf() * TAU,
			"squash": SQ, "c0": Color(INK, 0.75), "c1": Color(INK, 0.0), "layer": 0})

	# --------------------------------------------------------------- events --
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var u := WynnFx.unit(d.get("c", -1))
		if k == "q_mark":
			_q_mark(u, d)
			return
		if u != null and not u.is_visible_in_tree() and not (k in ["hit", "q_launch", "q_carry", "q_stun", "e_in", "e_start", "r_end", "w_off"]):
			return   # she is hidden from this client (fog): don't give her away
		match k:
			"hit": _hit(u, d)
			"q_cast": _q_cast(u)
			"q_launch": _q_launch(u, d)
			"q_carry": _q_carry(d)
			"q_stun": _q_stun(d)
			"w_on": _w_on(u, d)
			"w_tick": _w_tick(u, d)
			"w_off": _w_off(int(d.get("c", -1)))
			"e_start": _e_start(u, d)
			"e_out": _e_out(u, d)
			"e_in": _e_in(u, d)
			"r_start": _r_start(u, d)
			"r_tick": _r_tick(u)
			"r_end": _r_end(int(d.get("c", -1)))

	func _hit(u: Unit, d: Dictionary) -> void:
		var v := WynnFx.unit(d.get("u", -1))
		if v == null or not v.is_visible_in_tree():
			return
		match str(d.get("s", "")):
			"aa": _aa_hit(u, v, bool(d.get("crit", false)))
			"q": _q_hit(v, d)
			"w": _w_hit(u, v)
			"r": _r_hit(v)

	# --- AA -----------------------------------------------------------------
	func bind_mote(p: Projectile) -> void:
		var src := WynnFx.any_unit(p.look_state.get("src", -1))
		var from := p.global_position
		var h := -80.0
		if src != null:
			var anim := str(src.sprite.animation) if src.sprite != null else ""
			# the second attack variant (engine clip "attack#1", sheet attack2) throws from the palm
			var sock := "hand_L" if anim.begins_with("attack2") or anim.begins_with("attack#1") else "lantern"
			var o := WynnFx.socket(src, sock, "mote" if anim.begins_with("attack") else "")
			from = src.global_position + Vector2(o.x, 0.0)
			h = o.y
			if src.is_visible_in_tree():
				sparkle(src.global_position + o, 0.0, 40.0, AMBER, 0.18)
				soft(src.global_position + o, 0.0, 46.0, Color(AMBER_R, 0.6), 0.22, 20.0)
		motes[p.get_instance_id()] = {"proj": p, "from": from, "h": h, "hist": PackedVector2Array(), "shed": 0,
			"side": 1.0 if randf() < 0.5 else -1.0, "last": p.global_position}

	func unbind(p: Projectile) -> void:
		var id := p.get_instance_id()
		if motes.has(id):
			var m: Dictionary = motes[id]
			# leftover trail fades as a short streak
			var hist: PackedVector2Array = m.hist
			if hist.size() >= 2:
				spawn({"p": hist[hist.size() - 1], "life": 0.12, "kind": "trail", "pts": hist, "layer": 2})
			motes.erase(id)
		for r in rivers:
			if r.get("proj") == p:
				r.proj_done = true
				r.head = p.global_position

	## Petal pop on the target: 7 lotus petals burst and tumble, a mint flare, a small ring. Parts: ~10.
	func _aa_hit(u: Unit, v: Unit, crit: bool) -> void:
		var hp := WynnFx.hitpos(v)
		var gp := v.global_position
		var z := gp.y - hp.y
		soft(gp, z, 80.0 if crit else 58.0, Color(JADE, 0.7), 0.22, 20.0)
		sparkle(gp, z, 46.0 if crit else 32.0, HOT, 0.16)
		var n := 9 if crit else 7
		for k in n:
			var a := randf() * TAU
			var sp := randf_range(90.0, 190.0) * (1.3 if crit else 1.0)
			var col := IVORY.lerp(JADE, randf_range(0.2, 0.8))
			spawn({"p": gp, "z": z + randf_range(-8, 8), "v": Vector2(cos(a), sin(a) * 0.7) * sp, "vz": randf_range(40.0, 160.0),
				"g": 260.0, "drag": 3.2, "life": randf_range(0.5, 0.7), "tex": WynnFx.tex("petal"), "s0": randf_range(15.0, 20.0),
				"s1": 12.0, "rot": a + PI * 0.5, "av": randf_range(-6.0, 6.0), "tumble": randf_range(4.0, 8.0), "ph": randf() * TAU,
				"c0": Color(col, 1.0), "cm": Color(col, 0.95), "c1": Color(col, 0.0), "layer": 1, "aspect": 0.8})
		ripple(gp, 8.0, 42.0, 0.35, Color(EDGE, 0.55), 3.0)

	# --- Q ------------------------------------------------------------------
	## Q pressed: a direction-neutral flourish around her own body (a circular calligraphy sweep inside her radius),
	## stole flare glow, three leaves lifting. Never uses aim/dir. Parts: 1 + 1 + 3.
	func _q_cast(u: Unit) -> void:
		if u == null:
			return
		var ch := WynnFx.socket(u, "chest")
		soft(u.global_position, 0.0, 120.0, Color(JADE, 0.35), 0.35, 60.0, 2, u.net_id, ch)
		for k in 3:
			var a := PI * 0.9 + k * 2.1
			orbit_leaf(u.global_position, u.net_id, a, 40.0, -ch.y - 30.0, 0.7, 4.5, 70.0, 10.0, 13.0)

	## Q telegraph (visible to everyone who can see the spot, from the instant she casts until the launch):
	## a current of jade breath flows from her staff to the first point and coils there into a knot that stretches
	## into an arrowhead along `dir`, while the full path (true width and length) draws itself on the ground with
	## flowing chevrons and an ink end-stroke where the river will stop. Parts: 2 + up to 10 leaves.
	func _q_mark(u: Unit, d: Dictionary) -> void:
		var dir: Vector2 = d.get("dir", Vector2.ZERO)
		var p0: Vector2 = d.get("p", Vector2.ZERO)
		if dir == Vector2.ZERO:
			return
		dir = dir.normalized()
		if not WynnFx.seen(world, p0) and not WynnFx.seen(world, p0 + dir * float(d.get("range", Q_RANGE)) * 0.5):
			return
		var dur := float(d.get("dur", 0.5))
		var from := Vector2.INF
		if u != null and u.is_visible_in_tree():
			from = u.global_position + WynnFx.socket(u, "staff_tip")
		spawn({"p": p0, "life": dur + 0.12, "kind": "qlane", "dir": dir, "len": float(d.get("range", Q_RANGE)),
			"w": float(d.get("width", Q_WIDTH)), "dur": dur, "layer": 0, "seed": randf() * 10.0})
		spawn({"p": p0, "life": dur + 0.08, "kind": "qknot", "dir": dir, "dur": dur, "from": from, "layer": 2,
			"seed": randf() * 10.0})
		# leaves drawn in toward the knot, then released along the direction
		for k in 10:
			var a := randf() * TAU
			var r0 := randf_range(70.0, 130.0)
			spawn({"p": p0 + Vector2(cos(a), sin(a) * SQ) * r0, "z": randf_range(20.0, 60.0),
				"v": -Vector2(cos(a), sin(a) * SQ) * r0 / (dur * 0.8) + dir * 40.0, "drag": 0.6, "life": dur * randf_range(0.7, 1.0),
				"tex": WynnFx.tex("leaf"), "s0": randf_range(11.0, 15.0), "s1": 8.0, "rot": a + PI, "av": randf_range(-6.0, 6.0),
				"tumble": randf_range(5.0, 9.0), "ph": randf() * TAU, "c0": Color(JADE, 0.0), "cm": Color(JADE, 0.9),
				"c1": Color(HOT, 0.0), "layer": 1, "aspect": 0.42, "delay": randf_range(0.0, 0.15)})

	## The river: a 160-wide band of jade wind from the first point along `dir` at 2000 u/s. Drawn from the bound
	## projectile when there is one (its exact position), else simulated from the event. Parts while it flies:
	## ~22 leaves + 9 ripples + 10 at the end burst.
	func _q_launch(u: Unit, d: Dictionary) -> void:
		var dir: Vector2 = d.get("dir", Vector2.RIGHT)
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var p0: Vector2 = d.get("p", Vector2.ZERO)
		rivers.append({"src": int(d.get("c", -1)), "p0": p0, "dir": dir.normalized(), "len": float(d.get("range", Q_RANGE)),
			"speed": float(d.get("speed", Q_SPEED)), "w": float(d.get("width", Q_WIDTH)), "t0": t, "proj": null,
			"proj_done": false, "head": p0, "dist": 0.0, "end_t": -1.0, "rip": 0.0, "leaf": 0.0, "seed": randf() * 10.0})

	func bind_flow(p: Projectile) -> void:
		var src := int(p.look_state.get("src", -1))
		for r in rivers:
			if int(r.src) == src and r.proj == null and float(r.end_t) < 0.0:
				r.proj = p
				return
		rivers.append({"src": src, "p0": p.global_position, "dir": p.dir.normalized(), "len": Q_RANGE, "speed": Q_SPEED,
			"w": Q_WIDTH, "t0": t, "proj": p, "proj_done": false, "head": p.global_position, "dist": 0.0, "end_t": -1.0,
			"rip": 0.0, "leaf": 0.0, "seed": randf() * 10.0})

	## Carried: the victim rides the head inside a swirl of ribbon, wind streaks trail it. Parts: 1 + 6 + 3.
	func _q_carry(d: Dictionary) -> void:
		var v := WynnFx.unit(d.get("t", -1))
		if v == null or not v.is_visible_in_tree():
			return
		var dir: Vector2 = d.get("dir", Vector2.RIGHT)
		var hp := WynnFx.hitpos(v)
		spawn({"fu": v.net_id, "off": hp - v.global_position, "p": hp, "life": float(d.get("dur", 0.15)) + 0.3, "kind": "swirl",
			"r": maxf(v.radius * 0.9, 26.0) + 12.0, "dir": dir, "layer": 2})
		for k in 6:
			var o := Vector2(randf_range(-30, 30), randf_range(-60, 10))
			streak(v.global_position + o, 20.0, -dir * randf_range(60.0, 120.0), dir * 900.0, 0.2, Color(HOT, 0.8), 2.4)
		for k in 3:
			orbit_leaf(v.global_position, v.net_id, randf() * TAU, 36.0, 30.0 + k * 15.0, 0.45, 9.0, 40.0, 30.0, 13.0)

	## The Q damage hit: ink splash + mint flare on the victim. Parts: 2 + 8 + 1.
	func _q_hit(v: Unit, d: Dictionary) -> void:
		var gp := v.global_position
		var hp := WynnFx.hitpos(v)
		soft(gp, gp.y - hp.y, 130.0, Color(JADE, 0.8), 0.25, 40.0)
		sparkle(gp, gp.y - hp.y, 70.0, HOT, 0.18)
		var dir := Vector2.from_angle(float(d.get("a", 0.0)))
		for k in 8:
			var a := dir.angle() + randf_range(-1.4, 1.4)
			spawn({"p": gp, "z": gp.y - hp.y, "v": Vector2(cos(a), sin(a) * 0.7) * randf_range(160, 320), "vz": randf_range(60, 240),
				"g": 1200.0, "drag": 2.0, "life": 0.7, "kind": "drip", "tex": WynnFx.tex("ink"), "s0": randf_range(6.0, 10.0),
				"c0": Color(INK, 0.95), "c1": Color(INK, 0.6), "layer": 1})
		ripple(gp, 20.0, 90.0, 0.5, Color(INK, 0.6), 7.0)

	## The stun seal: an ink-brushed jade circle with a calligraphy stroke stamps over the head for exactly `dur`,
	## a mint timer arc runs down, then it cracks away (shards + ink flecks). Parts: 1 + 8 (stamp) + 10 (crack).
	func _q_stun(d: Dictionary) -> void:
		var v := WynnFx.unit(d.get("t", -1))
		if v == null:
			return
		var dur := float(d.get("dur", 0.75))
		# above the health bar and its status icons, so it never covers them (review R1 P2-3)
		var top := Vector2(0, (v.bar_top() if v.has_method("bar_top") else -v.radius - 16.0) - 52.0)
		var lay := self
		spawn({"fu": v.net_id, "off": top, "p": v.global_position + top, "life": dur, "kind": "seal", "glyph": randi() % GLYPHS.size(),
			"layer": 1, "on_end": func(q: Dictionary) -> void: lay._seal_crack(q.p)})
		# the stamp: a ring of ink flecks thrown outward + a brush ripple at the feet
		for k in 8:
			var a := k * TAU / 8.0 + randf_range(-0.2, 0.2)
			spawn({"p": v.global_position + top, "v": Vector2(cos(a), sin(a)) * randf_range(140, 220), "drag": 6.0, "life": 0.3,
				"tex": WynnFx.tex("ink"), "s0": 9.0, "s1": 3.0, "rot": randf() * TAU, "c0": Color(INK, 0.9), "c1": Color(INK, 0.0), "layer": 1})
		ripple(v.global_position, 30.0, 110.0, 0.45, Color(INK, 0.55), 6.0)

	func _seal_crack(p: Vector2) -> void:
		for k in 7:
			var a := randf() * TAU
			spawn({"p": p, "v": Vector2(cos(a), sin(a)) * randf_range(90, 200) + Vector2(0, -40), "vz": 0.0, "acc": Vector2(0, 520),
				"life": randf_range(0.3, 0.45), "kind": "shard", "s0": randf_range(7.0, 11.0), "rot": randf() * TAU,
				"av": randf_range(-10, 10), "c0": Color(JADE, 1.0), "c1": Color(DEEP, 0.0), "layer": 1})
		sparkle(p, 0.0, 60.0, HOT, 0.15)
		for k in 3:
			spawn({"p": p, "v": Vector2(randf_range(-80, 80), randf_range(-60, 20)), "acc": Vector2(0, 500), "life": 0.35,
				"tex": WynnFx.tex("ink"), "s0": 7.0, "s1": 3.0, "c0": Color(INK, 0.9), "c1": Color(INK, 0.0), "layer": 1})

	# --- W ------------------------------------------------------------------
	func _w_on(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		ponds[u.net_id] = {"t0": t, "r": float(d.get("r", W_RADIUS)), "off": -1.0, "flash": 0.0, "p": u.global_position,
			"petal": 0.0, "inside": [], "seed": randf() * TAU}
		ripple(u.global_position, 20.0, float(d.get("r", W_RADIUS)), 0.35, Color(EDGE, 0.8), 9.0, u.net_id)
		soft(u.global_position, 0.0, 160.0, Color(JADE, 0.5), 0.4, 60.0, 2, u.net_id, WynnFx.socket(u, "chest"))

	## Every 0.5 s: a brush ripple rides from her to exactly 500 and stops; the edge flashes; every allied champion
	## inside gets its heal motes (measured next frame, scaled by HP restored) and its shield bubble brightened.
	func _w_tick(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var id := u.net_id
		if not ponds.has(id):
			_w_on(u, d)
		var st: Dictionary = ponds[id]
		var r := float(d.get("r", W_RADIUS))
		st.r = r
		st.flash = 1.0
		ripple(u.global_position, 50.0, r, 0.48, Color(EDGE, 0.7), 7.0, id)
		var inside: Array = []
		for c in world.champions.values():
			if not (c is Champion) or c.dead or c.team != u.team:
				continue
			if c.global_position.distance_to(u.global_position) > r + c.radius * 0.5:
				continue
			inside.append(c.net_id)
			heals.append([c.net_id, c.hp, t, 0])
			var b: Dictionary = bubbles.get(c.net_id, {"t0": t, "seed": randf() * TAU})
			b.last = t
			b.flash = 1.0
			bubbles[c.net_id] = b
		st.inside = inside

	## Enemy inside on a tick: heavy ink droplets fall from the body (the slow) + a small mint tick spark (damage).
	## Parts: 1 flare + 3 drips (+ 3 splats) + 3 sparks.
	func _w_hit(_u: Unit, v: Unit) -> void:
		var hp := WynnFx.hitpos(v)
		var gp := v.global_position
		sparkle(gp, gp.y - hp.y, 52.0, HOT, 0.16)
		soft(gp, gp.y - hp.y, 70.0, Color(JADE, 0.5), 0.2, 30.0)
		# mired: an ink pool + a dark brush ring tighten at the feet each tick
		_splat(gp + Vector2(randf_range(-6, 6), 4), v.radius * 1.1 + 20.0)
		ripple(gp, v.radius + 24.0, v.radius * 0.5, 0.45, Color(INK, 0.75), 7.0, v.net_id)
		for k in 3:
			spawn({"p": gp + Vector2(randf_range(-v.radius * 0.6, v.radius * 0.6), randf_range(-4, 4)), "z": (gp.y - hp.y) * randf_range(0.6, 1.0),
				"v": Vector2.ZERO, "vz": randf_range(-20.0, 40.0), "g": 700.0, "life": 1.2, "kind": "drip", "tex": WynnFx.tex("ink"),
				"s0": randf_range(12.0, 16.0), "c0": Color(INK, 0.95), "c1": Color(INK, 0.85), "layer": 1, "delay": k * 0.07, "hl": true})
		for k in 3:
			var a := randf() * TAU
			spawn({"p": gp, "z": gp.y - hp.y, "v": Vector2(cos(a), sin(a)) * 160.0, "drag": 5.0, "life": 0.2, "kind": "spark",
				"s0": 2.0, "c0": Color(HOT, 0.9), "c1": Color(JADE, 0.0), "layer": 2})

	func _w_off(id: int) -> void:
		if not ponds.has(id):
			return
		var st: Dictionary = ponds[id]
		if float(st.off) < 0.0:
			st.off = t
			var u := WynnFx.unit(id)
			var c: Vector2 = u.global_position if u != null else (st.p as Vector2)
			ripple(c, 40.0, float(st.r), 0.45, Color(EDGE, 0.4), 5.0)
			for k in 6:   # the orbiting leaves scatter
				var a := t * 0.9 + k * TAU / 6.0
				leaf(c + Vector2(cos(a), sin(a) * SQ) * 80.0, 46.0, Vector2(cos(a), sin(a) * SQ) * 160.0, 40.0, 0.8, 15.0)

	# --- E ------------------------------------------------------------------
	func _e_start(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var mine: bool = world.local_team == u.team
		omni[u.net_id] = {"t0": t, "dur": float(d.get("dur", 5.0)), "dest": d.get("p", u.global_position), "mine": mine,
			"acc": 0.0, "out": -1.0, "in": -1.0, "seed": randf() * TAU, "from": u.global_position}

	## She leaves: a column of leaves bursts upward where she stood, a brush ripple. Parts: ~22.
	func _e_out(u: Unit, d: Dictionary) -> void:
		var p: Vector2 = d.get("p", u.global_position if u != null else Vector2.ZERO)
		var id := int(d.get("c", -1))
		if omni.has(id):
			omni[id].out = t
		if not WynnFx.seen(world, p):
			return
		for k in 18:
			var a := randf() * TAU
			orbit_leaf(p, -1, a, randf_range(10.0, 40.0), randf_range(0.0, 120.0), randf_range(0.7, 1.1), randf_range(5.0, 8.0),
				randf_range(260.0, 420.0), 60.0, randf_range(13.0, 17.0), JADE if k % 4 != 0 else HOT)
		ripple(p, 30.0, 160.0, 0.6, Color(EDGE, 0.6), 7.0)
		soft(p, 80.0, 220.0, Color(JADE, 0.6), 0.4, 80.0)

	## Arrival (everyone): leaves whirl in from a ring and reform her, her sprite fades in, soft ripple, lantern flare.
	## Nothing of this exists before e_in. Parts: ~24.
	func _e_in(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var id := u.net_id
		var st: Dictionary = omni.get(id, {"t0": t - 5.0, "dur": 5.0, "dest": u.global_position, "mine": false})
		st["in"] = t
		st["out"] = st.get("out", t) if float(st.get("out", -1.0)) >= 0.0 else t
		omni[id] = st
		faded[id] = true
		_alpha(u, 0.0, 1.0)
		var ch := WynnFx.socket(u, "chest")
		for k in 18:
			var a := k * TAU / 18.0 + randf_range(-0.1, 0.1)
			var z0 := randf_range(-ch.y * 0.2, -ch.y * 1.6)
			spawn({"orbit": true, "fu": id, "c": u.global_position, "a": a, "r": 150.0, "z": z0, "conv": 0.85,
				"r0": randf_range(130.0, 170.0), "r1": 0.0, "z0": z0, "z1": -ch.y * randf_range(0.4, 1.2), "av": 6.0,
				"life": 0.5, "tex": WynnFx.tex("leaf"), "s0": 17.0, "s1": 10.0, "rot": randf() * TAU, "rav": 6.0,
				"tumble": 5.0, "ph": randf() * TAU, "c0": Color(JADE, 0.0), "cm": Color(JADE if k % 3 else HOT, 1.0),
				"c1": Color(HOT, 0.0), "layer": 1, "aspect": 0.42})
		ripple(u.global_position, 20.0, 170.0, 0.7, Color(EDGE, 0.7), 8.0, -1, 0.35)
		soft(u.global_position, -ch.y, 200.0, Color(JADE, 0.7), 0.45, 60.0, 2, id, ch)
		var lp := WynnFx.socket(u, "lantern")
		var lay := self
		spawn({"p": u.global_position, "life": 0.45, "kind": "none", "on_end": func(_q: Dictionary) -> void: lay._arrive_flash(id)})
		sparkle(u.global_position + lp, 0.0, 70.0, AMBER, 0.4)

	func _arrive_flash(id: int) -> void:
		var u := WynnFx.unit(id)
		if u == null:
			return
		var ch := WynnFx.socket(u, "chest")
		sparkle(u.global_position, -ch.y, 110.0, HOT, 0.22)
		ring(u.global_position, 30.0, 110.0, 0.35, Color(HOT, 0.8), 3.0)
		for k in 6:
			var a := k * TAU / 6.0
			leaf(u.global_position, -ch.y * 0.5, Vector2(cos(a), sin(a) * SQ) * 180.0, 60.0, 0.6, 12.0)

	func ring(p: Vector2, r0: float, r1: float, life: float, col: Color, w := 3.0) -> void:
		spawn({"p": p, "life": life, "kind": "ring", "r0": r0, "r1": r1, "w": w, "c0": col, "c1": Color(col, 0.0), "layer": 0})

	## E changes her sprite alpha (dissolve/reform). Glow `k` 0..1 tints her toward jade light.
	func _alpha(u: Unit, a: float, k: float) -> void:
		if u.sprite == null:
			return
		var c := Color(lerpf(1.0, 1.4, k), lerpf(1.0, 1.75, k), lerpf(1.0, 1.6, k), clampf(a, 0.0, 1.0))
		u.sprite.self_modulate = c
		var fd = u.get("_fade")
		if fd is CanvasItem:
			(fd as CanvasItem).self_modulate = c

	# --- R ------------------------------------------------------------------
	func _r_start(u: Unit, d: Dictionary) -> void:
		if u == null:
			return
		var v := WynnFx.unit(d.get("t", -1))
		if v == null:
			return
		binds[u.net_id] = {"t0": t, "tid": v.net_id, "dur": float(d.get("dur", 2.5)), "pulses": [], "vel": Vector2.ZERO,
			"last": v.global_position, "ink": 0.0, "g0": randi() % GLYPHS.size(), "seed": randf() * TAU}
		soft(v.global_position, 0.0, 150.0, Color(JADE, 0.6), 0.3, 50.0, 2, v.net_id, WynnFx.hitpos(v) - v.global_position)

	func _r_tick(u: Unit) -> void:
		if u == null or not binds.has(u.net_id):
			return
		(binds[u.net_id].pulses as Array).append(t)

	## R ends: the hold is gone that frame (wraps burst into leaves); the slack ribbon unwinds from the target back to
	## her palm over 0.3 s, shedding leaves as it goes (drawn as a fading "unwind" record).
	func _r_end(id: int) -> void:
		if not binds.has(id):
			return
		var st: Dictionary = binds[id]
		binds.erase(id)
		var pts: PackedVector2Array = st.get("pts", PackedVector2Array())
		if pts.size() >= 2:
			spawn({"p": pts[0], "life": 0.3, "kind": "unwind", "pts": pts, "layer": 1})
			for i in range(0, pts.size(), 2):
				var s := float(i) / float(pts.size() - 1)
				leaf(pts[i], 0.0, Vector2(randf_range(-40, 40), randf_range(-10, 30)), randf_range(-20.0, 30.0), randf_range(0.7, 1.0),
					14.0, JADE if i % 4 else HOT, 1, 90.0, 1.2)
				parts[parts.size() - 1]["delay"] = (1.0 - s) * 0.28
				parts[parts.size() - 1]["t"] = -(1.0 - s) * 0.28
		var v := WynnFx.unit(st.tid)
		if v != null:
			var hp := WynnFx.hitpos(v)
			for k in 6:
				var a := k * TAU / 6.0
				leaf(v.global_position, v.global_position.y - hp.y, Vector2(cos(a), sin(a) * SQ) * 120.0, 30.0, 0.8, 14.0)
			sparkle(v.global_position, v.global_position.y - hp.y, 70.0, HOT, 0.18)

	func _r_hit(v: Unit) -> void:
		var hp := WynnFx.hitpos(v)
		for k in 3:
			var a := randf() * TAU
			spawn({"p": v.global_position, "z": v.global_position.y - hp.y, "v": Vector2(cos(a), sin(a)) * 140.0, "drag": 5.0,
				"life": 0.2, "kind": "spark", "s0": 2.0, "c0": Color(HOT, 0.9), "c1": Color(JADE, 0.0), "layer": 2})

	# ------------------------------------------------------------- per frame --
	func _update_states(delta: float) -> void:
		_update_motes()
		_update_rivers(delta)
		_update_ponds(delta)
		_update_heals()
		_update_omni(delta)
		_update_binds(delta)
		_update_passive(delta)

	func _update_motes() -> void:
		for id in motes.keys():
			var m: Dictionary = motes[id]
			var p = m.proj
			if not is_instance_valid(p):
				motes.erase(id)
				continue
			var proj: Projectile = p
			var tgt = proj.target
			var tp: Vector2 = (tgt as Unit).global_position if (tgt is Unit and is_instance_valid(tgt)) else proj.global_position
			var th: float = (WynnFx.hitpos(tgt) - (tgt as Unit).global_position).y if (tgt is Unit and is_instance_valid(tgt)) else -60.0
			var from: Vector2 = m.from
			var total := maxf(from.distance_to(tp), 1.0)
			var prog := clampf(from.distance_to(proj.global_position) / total, 0.0, 1.0)
			var dirv := (tp - from) / total
			var lat := dirv.orthogonal() * sin(prog * PI) * 34.0 * float(m.side)
			var pos := proj.global_position + lat + Vector2(0, lerpf(float(m.h), th, prog) - sin(prog * PI) * 18.0)
			m.pos = pos
			m.vis = proj.is_visible_in_tree()
			var hist: PackedVector2Array = m.hist
			hist.append(pos)
			if hist.size() > 5:
				hist.remove_at(0)
			m.hist = hist
			if int(m.shed) < 3 and prog > 0.1 + 0.22 * int(m.shed) and bool(m.vis):
				m.shed = int(m.shed) + 1
				leaf(Vector2(pos.x, pos.y + 40.0), 40.0, -dirv * 60.0 + Vector2(randf_range(-20, 20), 0), 20.0, 0.6, 11.0, JADE, 1, 60.0)

	func _update_rivers(delta: float) -> void:
		var i := 0
		while i < rivers.size():
			var r: Dictionary = rivers[i]
			var L: float = r.len
			var dir: Vector2 = r.dir
			var prev: float = r.dist
			if is_instance_valid(r.proj) and not bool(r.proj_done):
				var pp: Vector2 = (r.proj as Projectile).global_position
				r.dist = clampf((pp - (r.p0 as Vector2)).dot(dir), 0.0, L)
			else:
				r.dist = minf(float(r.dist) + float(r.speed) * delta, L) if float(r.end_t) < 0.0 else L
			var dist: float = r.dist
			r.head = (r.p0 as Vector2) + dir * dist
			var see := WynnFx.seen(world, r.head)
			r.see = see
			if float(r.end_t) < 0.0 and (dist >= L - 0.5 or bool(r.proj_done)):
				r.end_t = t
				if see:
					_river_end(r)
			if float(r.end_t) >= 0.0 and t - float(r.end_t) > 0.42:
				rivers.remove_at(i)
				continue
			if float(r.end_t) < 0.0 and see:
				var moved := dist - prev
				r.rip = float(r.rip) + moved
				while float(r.rip) > 95.0:
					r.rip = float(r.rip) - 95.0
					ripple(r.head - dir * 30.0, 24.0, 86.0, 0.85, Color(EDGE, 0.45), 4.0)
					ripple(r.head - dir * 30.0, 10.0, 46.0, 0.6, Color(INK, 0.35), 3.0)
				r.leaf = float(r.leaf) + delta * 75.0
				var perp := dir.orthogonal()
				while float(r.leaf) > 1.0:
					r.leaf = float(r.leaf) - 1.0
					var o := randf_range(-1.0, 1.0)
					var col := JADE if randf() < 0.75 else HOT
					var al := 1.0 if absf(o) < 0.85 else 0.4
					spawn({"p": r.head - dir * randf_range(0, 40) + perp * o * float(r.w) * 0.5, "z": randf_range(10.0, 60.0),
						"v": dir * float(r.speed) * randf_range(0.3, 0.55) + perp * o * 60.0, "vz": randf_range(20.0, 120.0), "g": 160.0,
						"drag": 3.4, "life": randf_range(0.55, 0.85), "tex": WynnFx.tex("leaf"), "s0": randf_range(13.0, 18.0), "s1": 11.0,
						"rot": dir.angle() + randf_range(-0.6, 0.6), "av": randf_range(-7.0, 7.0), "tumble": randf_range(5.0, 9.0),
						"ph": randf() * TAU, "c0": Color(col, 0.9 * al), "cm": Color(col, 0.95 * al), "c1": Color(col, 0.0), "layer": 1,
						"aspect": 0.42})
				if randf() < delta * 14.0:
					sparkle(r.head + perp * randf_range(-60, 60), randf_range(20, 70), 18.0, GOLD, 0.3, dir * 300.0)
			i += 1

	func _river_end(r: Dictionary) -> void:
		var h: Vector2 = r.head
		var dir: Vector2 = r.dir
		for k in 9:
			var a := dir.angle() + randf_range(-1.2, 1.2)
			leaf(h, randf_range(20, 60), Vector2(cos(a), sin(a) * 0.7) * randf_range(160, 320), randf_range(60, 180), randf_range(0.6, 0.9),
				15.0, JADE, 1, 200.0, 3.0)
		ripple(h, 30.0, 130.0, 0.6, Color(EDGE, 0.5), 6.0)

	func _update_ponds(delta: float) -> void:
		for id in ponds.keys():
			var st: Dictionary = ponds[id]
			var u := WynnFx.unit(id)
			if u == null and float(st.off) < 0.0:
				st.off = t
			if float(st.off) >= 0.0 and t - float(st.off) > 0.5:
				ponds.erase(id)
				continue
			if u != null:
				st.p = u.global_position
			st.flash = maxf(float(st.flash) - delta * 3.0, 0.0)
			st.vis = u != null and u.is_visible_in_tree()
			if float(st.off) >= 0.0 or not bool(st.vis):
				continue
			# lotus petals drifting inward on the water (cap ~10 per pond)
			st.petal = float(st.petal) + delta
			if float(st.petal) > 0.32:
				st.petal = 0.0
				var a := randf() * TAU
				var rr := randf_range(140.0, float(st.r) - 40.0)
				var pp: Vector2 = (st.p as Vector2) + Vector2(cos(a), sin(a) * SQ) * rr
				var col := IVORY.lerp(JADE, randf_range(0.1, 0.5))
				spawn({"p": pp, "v": ((st.p as Vector2) - pp).normalized() * 22.0, "life": 3.2, "tex": WynnFx.tex("petal"),
					"s0": 22.0, "s1": 19.0, "rot": randf() * TAU, "av": randf_range(-0.6, 0.6), "squash": 0.75,
					"c0": Color(col, 0.0), "cm": Color(col, 0.8), "c1": Color(col, 0.0), "layer": 0})
			# speed streaks at the feet of allies inside while they move
			for cid in st.inside:
				var c := WynnFx.unit(cid)
				if c == null or c == u or not c.is_visible_in_tree():
					continue
				_feet_streaks(c, delta, 1.0)

	## Wind streaks at a unit's feet while it moves (W move speed; passive uses its own). Rate up to ~10/s.
	func _feet_streaks(c: Unit, delta: float, k: float) -> void:
		var key := "ms_%d" % c.net_id
		var last: Vector2 = pas.get(key, c.global_position)
		var mv := c.global_position - last
		pas[key] = c.global_position
		if mv.length() / maxf(delta, 0.001) < 60.0:
			return
		if randf() < delta * 10.0 * k:
			var dirv := mv.normalized()
			var side := dirv.orthogonal() * randf_range(-c.radius * 0.7, c.radius * 0.7)
			streak(c.global_position + side + Vector2(0, randf_range(0, 14)), randf_range(4.0, 26.0), -dirv * randf_range(40.0, 70.0),
				-dirv * 30.0, 0.28, Color(HOT, 0.75), 2.0)

	## Heals measured one frame after the tick (the heal runs right after the event): motes scale with HP restored.
	func _update_heals() -> void:
		var i := 0
		while i < heals.size():
			var h: Array = heals[i]
			if t - float(h[2]) < 0.012 and int(h[3]) < 1:
				h[3] = int(h[3]) + 1
				i += 1
				continue
			heals.remove_at(i)
			var c := WynnFx.unit(h[0])
			if c == null or not c.is_visible_in_tree():
				continue
			var gained := c.hp - float(h[1])
			_heal_fx(c, gained)

	## Heal on an ally: white-core motes rising (count and size by HP restored), a gold-thread sparkle, a soft body
	## glow and a ripple at the feet. Full-HP allies only get the faint ripple. Parts: 1 + up to 7 + 2.
	func _heal_fx(c: Unit, gained: float) -> void:
		var gp := c.global_position
		var hp := WynnFx.hitpos(c)
		ripple(gp, c.radius * 0.6, c.radius * 1.3 + 14.0, 0.4, Color(EDGE, 0.35 if gained > 0.5 else 0.2), 3.0, c.net_id)
		if gained <= 0.5:
			return
		var k := clampf(gained / 18.0, 0.5, 1.6)
		var n := clampi(int(2.0 + gained / 5.0), 2, 7)
		for j in n:
			var off := Vector2(randf_range(-c.radius * 0.8, c.radius * 0.8), randf_range(-6, 8))
			spawn({"p": gp + off, "z": randf_range(10.0, 50.0), "life": randf_range(0.6, 0.85), "kind": "rise", "vz0": randf_range(90.0, 140.0),
				"s0": 22.0 * k, "ph": randf() * TAU, "layer": 2, "delay": j * 0.04})
		soft(gp, gp.y - hp.y, 90.0 * k, Color(JADE, 0.32 * k), 0.32, 120.0 * k, 2, c.net_id, hp - gp)
		sparkle(gp + Vector2(randf_range(-20, 20), 0), (gp.y - hp.y) + randf_range(-10, 30), 22.0 * k, GOLD, 0.4, Vector2(0, -40))

	func _update_omni(delta: float) -> void:
		for id in omni.keys():
			var st: Dictionary = omni[id]
			var u := WynnFx.any_unit(id)
			var el := t - float(st.t0)
			var dur: float = st.dur
			if u == null or (u.dead and float(st.get("in", -1.0)) < 0.0):
				if u != null:
					_alpha(u, 1.0, 0.0)
				faded.erase(id)
				omni.erase(id)
				continue
			if float(st.get("in", -1.0)) >= 0.0:
				var ai := t - float(st.in)
				_alpha(u, clampf((ai - 0.12) / 0.35, 0.0, 1.0), clampf(1.0 - (ai - 0.3) / 0.4, 0.0, 1.0))
				if ai > 0.8:
					_alpha(u, 1.0, 0.0)
					faded.erase(id)
					omni.erase(id)
				continue
			if el > dur + 1.0:
				_alpha(u, 1.0, 0.0)
				faded.erase(id)
				omni.erase(id)
				continue
			var k := clampf(el / dur, 0.0, 1.0)
			# the dissolve: her last second turns to light and leaves
			var dk := clampf((el - (dur - 1.0)) / 1.0, 0.0, 1.0)
			if dk > 0.0:
				faded[id] = true
				_alpha(u, 1.0 - pow(dk, 1.4), minf(dk * 1.6, 1.0))
			if not u.is_visible_in_tree():
				continue
			# the leaf spiral ramps up (rate 3 -> 34 leaves/s), spinning faster and rising higher
			var kr := clampf((el - 0.8) / (dur - 1.3), 0.0, 1.0)   # the build starts at ~1 s (review R1 P1-5)
			st.acc = float(st.acc) + delta * (3.0 + 40.0 * pow(kr, 1.1)) + delta * 40.0 * dk
			var ch := WynnFx.socket(u, "chest")
			while float(st.acc) > 1.0:
				st.acc = float(st.acc) - 1.0
				var col := JADE if randf() < 0.8 else HOT
				if dk > 0.0 and randf() < 0.5:
					# the body itself coming apart: leaves start on her silhouette
					orbit_leaf(u.global_position, id, randf() * TAU, randf_range(4.0, 22.0), randf_range(0.0, -ch.y * 1.4), randf_range(0.8, 1.2),
						randf_range(3.0, 6.0), randf_range(160.0, 300.0), 40.0, randf_range(13.0, 17.0), col)
				else:
					orbit_leaf(u.global_position, id, randf() * TAU, randf_range(40.0, 62.0), randf_range(0.0, 30.0), randf_range(1.1, 1.5),
						lerpf(2.2, 6.5, k), lerpf(50.0, 220.0, k), lerpf(4.0, 14.0, k), randf_range(13.0, 16.0), col)
			# lantern motes rise from the raised lantern
			if randf() < delta * lerpf(2.0, 9.0, k):
				var lp := WynnFx.socket(u, "lantern")
				spawn({"p": u.global_position + Vector2(lp.x + randf_range(-6, 6), 0.0), "z": -lp.y, "life": 0.9, "kind": "rise",
					"vz0": 70.0, "s0": 10.0, "ph": randf() * TAU, "amber": true, "layer": 2})

	func _update_binds(delta: float) -> void:
		for id in binds.keys():
			var st: Dictionary = binds[id]
			var u := WynnFx.unit(id)
			var v := WynnFx.unit(st.tid)
			if u == null or v == null or t - float(st.t0) > float(st.dur) + 0.6:
				_r_end(id)
				continue
			var mv := v.global_position - (st.last as Vector2)
			var vel := mv / maxf(delta, 0.001)
			st.vel = (st.vel as Vector2).lerp(vel, clampf(delta * 6.0, 0.0, 1.0))
			st.last = v.global_position
			# ink trail on the drag path
			st.ink = float(st.ink) + mv.length()
			if float(st.ink) > 16.0 and v.is_visible_in_tree():
				st.ink = 0.0
				spawn({"p": v.global_position + Vector2(randf_range(-6, 6), randf_range(-3, 3)), "life": 2.4, "tex": WynnFx.tex("ink"),
					"s0": 40.0, "s1": 48.0, "rot": randf() * TAU, "squash": SQ, "c0": Color(INK, 0.5), "c1": Color(INK, 0.0), "layer": 0})
			# the ribbon curve (stored for drawing and for the leaves at the end)
			var a := u.global_position + WynnFx.socket(u, "hand_L")
			var b := WynnFx.hitpos(v)
			var k := WynnFx.ease_out(clampf((t - float(st.t0)) / 0.14, 0.0, 1.0))
			var e := a.lerp(b, k)
			var mid := (a + e) * 0.5
			var L := a.distance_to(e)
			var sv: Vector2 = st.vel
			# a soft rope: its middle lags behind the drag (bows away from where the target is pulled) and sags a little;
			# when the target stops (a wall, or the cursor reached) it straightens out
			var lagv := sv.limit_length(220.0)
			var ctrl := mid - lagv * 0.55 + Vector2(0, clampf(L * 0.05, 4.0, 18.0)) * clampf(lagv.length() / 150.0, 0.25, 1.0)
			var pts := PackedVector2Array()
			var nn := (e - a).normalized().orthogonal() if L > 1.0 else Vector2.UP
			var segs := clampi(int(L / 18.0), 8, 30)
			for i in segs + 1:
				var s := float(i) / segs
				var p := WynnFx.bez(a, ctrl, e, s)
				p += nn * sin(s * PI * 2.0 - t * 7.0 + float(st.seed)) * 3.5 * sin(s * PI)
				pts.append(p)
			st.pts = pts
			# damage pulses running along it
			var pl: Array = st.pulses
			var j := 0
			while j < pl.size():
				if t - float(pl[j]) >= R_TICK_TRAVEL:
					pl.remove_at(j)
					if v.is_visible_in_tree():
						var gp := v.global_position
						sparkle(gp, gp.y - b.y, 46.0, HOT, 0.16)
						soft(gp, gp.y - b.y, 90.0, Color(JADE, 0.55), 0.22, 40.0)
						ring(gp, v.radius * 0.5, v.radius + 26.0, 0.3, Color(EDGE, 0.7), 2.5)
					continue
				j += 1

	## Passive: lantern halo (brighter with the bonus), sleeve wind streaks + leaves while the bonus is on (everyone),
	## a lantern thread toward the ally she runs to (her team only). Death: the lantern goes out, leaves drift off.
	func _update_passive(delta: float) -> void:
		for c in world.champions.values():
			if not (c is Champion) or str(c.char_id) != CHAR:
				continue
			var id: int = c.net_id
			var st: Dictionary = pas.get(id, {"last": c.global_position, "vel": Vector2.ZERO, "b": 0.0, "acc": 0.0, "dead": c.dead,
				"ally": -1, "lacc": 0.0})
			pas[id] = st
			if c.dead:
				if not bool(st.dead):
					st.dead = true
					_death(c)
				continue
			st.dead = false
			var mv: Vector2 = c.global_position - (st.last as Vector2)
			st.last = c.global_position
			if mv.length() > 60.0:   # teleport/blink: not movement
				mv = Vector2.ZERO
			st.vel = (st.vel as Vector2).lerp(mv / maxf(delta, 0.001), clampf(delta * 10.0, 0.0, 1.0))
			var info := _bonus(c, st.vel)
			var b: float = info[0]
			st.ally = info[1]
			st.b = lerpf(float(st.b), b, clampf(delta * 6.0, 0.0, 1.0))
			if not c.is_visible_in_tree() or omni.has(id):
				continue
			_attack_gather(c, st, delta)
			var inten := clampf((float(st.b) - 0.04) / 0.6, 0.0, 1.0)
			# the stole stretched out behind her: two jade ribbon trails from the stole ends while the bonus is on
			var trail_on: bool = float(st.b) > 0.03 and (st.vel as Vector2).length() > 60.0
			for key in ["ha", "hb"]:
				var hist: PackedVector2Array = st.get(key, PackedVector2Array())
				if trail_on:
					var o := WynnFx.socket(c, "stole_a" if key == "ha" else "stole_b")
					hist.append(c.global_position + o)
					if hist.size() > 10:
						hist.remove_at(0)
				elif hist.size() > 0:
					hist.remove_at(0)
				st[key] = hist
			st.inten = inten
			if float(st.b) > 0.03 and (st.vel as Vector2).length() > 60.0:
				var dirv: Vector2 = (st.vel as Vector2).normalized()
				st.acc = float(st.acc) + delta * (6.0 + 22.0 * inten)
				while float(st.acc) > 1.0:
					st.acc = float(st.acc) - 1.0
					var sock: String = ["hand_R", "hand_L", "stole_a", "stole_b"][randi() % 4]
					var o := WynnFx.socket(c, sock)
					var base: Vector2 = c.global_position + Vector2(o.x, 0.0) + Vector2(randf_range(-6, 6), 0)
					streak(base, -o.y + randf_range(-8, 8), -dirv * randf_range(40.0, 60.0 + 70.0 * inten), -dirv * 40.0, 0.32,
						Color(HOT.lerp(JADE, randf()), 0.55 + 0.4 * inten), 2.4 + 1.4 * inten)
				if inten > 0.35:
					st.lacc = float(st.lacc) + delta * 9.0 * inten
					if float(st.lacc) > 1.0:
						st.lacc = 0.0
						var o2 := WynnFx.socket(c, "stole_a")
						leaf(c.global_position + Vector2(o2.x, 0.0), -o2.y, -dirv * 80.0 + Vector2(randf_range(-30, 30), 0), 30.0, 0.8, 13.0)

	## Basic-attack windup (G, 2026-12-07: make clear where the attack comes from): during the swing before the
	## release frame, energy gathers where the mote will leave: amber-cored jade at the lantern for the staff flick
	## (sheet attack), jade breath in her open palm for the palm push (attack2). Wisps are drawn in from around it
	## and the glow swells until the mote leaves. Client-side from the replicated clip, so every player sees it.
	func _attack_gather(c: Champion, st: Dictionary, delta: float) -> void:
		var spr: AnimatedSprite2D = c.sprite
		if spr == null:
			return
		var anim := str(spr.animation)
		if not anim.begins_with("attack"):
			st.gacc = 0.0
			return
		var rel := 6
		if spr.frame >= rel:
			return
		var palm := anim.begins_with("attack2") or anim.begins_with("attack#1")
		var o := WynnFx.socket(c, "hand_L" if palm else "lantern")
		var k := clampf(float(spr.frame + 1) / float(rel), 0.0, 1.0)
		var at := c.global_position + o
		var body := JADE if palm else AMBER_R
		var core := HOT if palm else AMBER
		soft(c.global_position, 0.0, 36.0 + 60.0 * k, Color(body, 0.45 + 0.45 * k), delta * 1.6, -1.0, 2, c.net_id, o)
		soft(c.global_position, 0.0, 14.0 + 22.0 * k, Color(core, 0.7 + 0.3 * k), delta * 1.6, -1.0, 2, c.net_id, o)
		st.gacc = float(st.get("gacc", 0.0)) + delta * (40.0 + 50.0 * k)
		while float(st.gacc) > 1.0:
			st.gacc = float(st.gacc) - 1.0
			var a := randf() * TAU
			var r := randf_range(26.0, 46.0)
			var from := at + Vector2(cos(a), sin(a) * 0.8) * r
			var col := JADE.lerp(HOT, randf()) if palm or randf() < 0.6 else AMBER
			spawn({"p": from, "v": (at - from) / 0.14, "life": 0.14, "kind": "spark", "s0": 2.2, "c0": Color(col, 0.0),
				"cm": Color(col, 0.95), "c1": Color(col, 0.2), "layer": 2})

	## Move-speed bonus toward the best allied champion (same rule as WynnKit.ally_speed_bonus, from the observed
	## motion so it also works on clients). Returns [bonus, ally id].
	func _bonus(c: Champion, vel: Vector2) -> Array:
		var cnt = c.counters.get("ally_speed")
		var a = WynnKit.rules(c).get("ally_speed")
		if not (a is Dictionary) or vel.length() < 40.0:
			return [0.0, -1]
		var dir := vel.normalized()
		var lim := cos(deg_to_rad(float(a.get("angle", 60.0))))
		var rng := float(a.get("range", 2000.0))
		var lo := WynnKit._by_level(a.get("healthy"), c, 0.1)
		var hi := WynnKit._by_level(a.get("max"), c, 0.5)
		var full := clampf(float(a.get("full_at", 0.33)), 0.0, 0.99)
		var best := 0.0
		var who := -1
		for u in world.champions.values():
			if not (u is Champion) or u == c or u.dead or u.team != c.team:
				continue
			var to: Vector2 = u.global_position - c.global_position
			if to.length() > rng or to.length() < 1.0 or dir.dot(to.normalized()) < lim:
				continue
			var hpf := clampf(u.hp / maxf(u.stats.max_hp, 1.0), 0.0, 1.0)
			var f := clampf((1.0 - hpf) / (1.0 - full), 0.0, 1.0)
			var bb := lerpf(lo, hi, f)
			if bb > best:
				best = bb
				who = u.net_id
		if cnt != null and float(cnt) > 0.0:
			best = float(cnt) / 100.0   # the host's exact value when it is there
		return [best, who]

	func _death(c: Champion) -> void:
		if not c.is_visible_in_tree():
			return
		var lp := WynnFx.socket(c, "lantern")
		soft(c.global_position + Vector2(lp.x, 0.0), -lp.y, 70.0, Color(AMBER, 0.9), 1.1, 10.0)
		spawn({"p": c.global_position + Vector2(lp.x, 0.0), "z": -lp.y, "v": Vector2(8, 0), "vz": 30.0, "g": 0.0, "life": 1.6,
			"tex": WynnFx.tex("puff"), "s0": 14.0, "s1": 46.0, "c0": Color(IVORY, 0.0), "cm": Color(IVORY, 0.45), "c1": Color(IVORY, 0.0), "layer": 1, "delay": 0.6})
		for k in 5:
			leaf(c.global_position, randf_range(20, 80), Vector2(randf_range(30, 90), randf_range(-20, 10)), 20.0, randf_range(1.4, 2.0),
				13.0, JADE, 1, 25.0, 0.4)


# ================================================================= canvas ===

class WCanvas extends Node2D:
	var lay: WLayer
	var which := 0
	var _ts := 0

	## Budget log: adds the time since the last mark to WynnFx.sub[name].
	func _mark(name: String) -> void:
		if not WynnFx.profile:
			return
		var now := Time.get_ticks_usec()
		WynnFx.sub[name] = int(WynnFx.sub.get(name, 0)) + now - _ts
		_ts = now

	func _draw() -> void:
		if lay == null:
			return
		var t0 := Time.get_ticks_usec()
		_draw_all()
		lay.cost_us += Time.get_ticks_usec() - t0
		lay.prof[which + 1] = Time.get_ticks_usec() - t0

	func _draw_all() -> void:
		_ts = Time.get_ticks_usec()
		if which == 0:
			_states_ground()
			_mark("g_helixb")
		for q in lay.parts:
			if float(q.t) < 0.0:
				continue
			var L: int = q.get("layer", 1)
			var behind: bool = q.get("behind", false)
			if which == 0:
				if L == 0 or (L == 1 and behind):
					_part(q)
				continue
			if L != which or (L == 1 and behind):
				continue
			_part(q)
		_mark("parts%d" % which)
		if which == 1:
			_states_body()
			_mark("b_thread")
		if which == 2:
			_states_glow()
			_mark("glow")

	func _col(q: Dictionary, f: float) -> Color:
		var c0: Color = q.get("c0", Color.WHITE)
		if q.has("cm"):
			var cm: Color = q.cm
			if f < 0.2:
				return c0.lerp(cm, f / 0.2)
			return cm.lerp(q.get("c1", cm), (f - 0.2) / 0.8)
		return c0.lerp(q.get("c1", c0), f)

	func _part(q: Dictionary) -> void:
		var f: float = clampf(float(q.t) / float(q.life), 0.0, 1.0)
		var kind: String = q.get("kind", "")
		var pos: Vector2 = (q.p as Vector2) - Vector2(0, float(q.get("z", 0.0)))
		match kind:
			"none":
				return
			"spark":
				var col := _col(q, f)
				var v: Vector2 = q.get("v", Vector2.ZERO)
				draw_line(pos, pos - v * 0.05, col, float(q.s0), true)
				return
			"streak":
				var col := _col(q, f)
				var tl: Vector2 = q.tail
				var w: float = float(q.s0) * (1.0 - f * 0.5)
				draw_line(pos, pos + tl * 0.5, col, w, true)
				draw_line(pos + tl * 0.5, pos + tl, Color(col, col.a * 0.45), w * 0.6, true)
				return
			"ripple":
				var e := WynnFx.ease_out(f)
				var r: float = lerpf(float(q.r0), float(q.r1), e)
				var c0: Color = q.c0
				var al := c0.a * (1.0 - f) * clampf(f * 8.0, 0.0, 1.0)
				WynnFx.brush_ring(self, q.p, r, float(q.w) * (1.0 - f * 0.4), Color(c0, al), float(q.seed))
				return
			"ring":
				var col := _col(q, f)
				var r: float = lerpf(float(q.r0), float(q.r1), WynnFx.ease_out(f))
				draw_set_transform(q.p, 0.0, Vector2(1.0, SQ))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, col, float(q.w), true)
				draw_set_transform(Vector2.ZERO)
				return
			"shard":
				var col := _col(q, f)
				var s: float = q.s0
				var a: float = q.rot
				var pts := PackedVector2Array([pos + Vector2(cos(a), sin(a)) * s, pos + Vector2(cos(a + 2.4), sin(a + 2.4)) * s * 0.55,
					pos + Vector2(cos(a + 3.9), sin(a + 3.9)) * s * 0.8])
				draw_primitive(pts, PackedColorArray([col, col, col]), PackedVector2Array())
				draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(INK, col.a), 1.5, true)
				return
			"rise":
				var z: float = float(q.get("z", 0.0)) + float(q.vz0) * float(q.t) * (1.0 - f * 0.4)
				var sway := sin(float(q.t) * 7.0 + float(q.ph)) * 6.0
				var p2: Vector2 = (q.p as Vector2) + Vector2(sway, -z)
				var s: float = float(q.s0) * (1.0 - f * 0.5)
				var al := clampf(f * 6.0, 0.0, 1.0) * (1.0 - f)
				var glow_c := AMBER_R if bool(q.get("amber", false)) else JADE
				var core_c := AMBER if bool(q.get("amber", false)) else Color.WHITE
				draw_texture_rect(WynnFx.tex("glow"), Rect2(p2 - Vector2.ONE * s * 1.4, Vector2.ONE * s * 2.8), false, Color(glow_c, 0.7 * al))
				draw_texture_rect(WynnFx.tex("glow"), Rect2(p2 - Vector2.ONE * s * 0.4, Vector2.ONE * s * 0.8), false, Color(core_c, al))
				return
			"trail":
				var pts: PackedVector2Array = q.pts
				WynnFx.core(self, pts, 1.0, 6.0 * (1.0 - f), 0.0, 0.7 * (1.0 - f), JADE)
				return
			"flourish":
				_flourish(q, f, pos)
				return
			"qlane":
				_qlane(q, f)
				return
			"qknot":
				_qknot(q, f)
				return
			"unwind":
				var pts: PackedVector2Array = q.pts
				var n := int(round((pts.size() - 1) * (1.0 - f))) + 1
				if n >= 2:
					var sub := pts.slice(0, n)
					for i in sub.size():
						sub[i] += Vector2(0, f * 30.0 * sin(PI * float(i) / maxf(pts.size() - 1, 1.0)))
					WynnFx.band(self, sub, 14.0, 10.0, 0.9 * (1.0 - f * 0.5), 0.6 * (1.0 - f), 3.0, 0.0, 0.6)
				return
			"swirl":
				_swirl(q, f, pos)
				return
			"seal":
				_seal(q, f, pos)
				return
		# default: a textured sprite (leaves tumble: their width follows |cos| of a flip phase)
		var col := _col(q, f)
		var size: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
		var tx: Texture2D = q.get("tex")
		if tx == null:
			return
		if kind == "drip":
			size = float(q.s0)
			var vz: float = q.get("vz", 0.0)
			draw_set_transform(pos, 0.0, Vector2(0.8, 1.0 + clampf(-vz / 500.0, 0.0, 0.8)))
			draw_texture_rect(tx, Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size), false, col)
			if q.has("hl"):   # a mint rim light so the drop reads on dark bodies too
				draw_arc(Vector2.ZERO, size * 0.42, -2.6, -0.6, 8, Color(JADE, 0.9 * col.a), 2.0, true)
			draw_set_transform(Vector2.ZERO)
			return
		var sx := 1.0
		if q.has("tumble"):
			sx = 0.25 + 0.75 * absf(cos(float(q.t) * float(q.tumble) + float(q.get("ph", 0.0))))
		var asp: float = q.get("aspect", 1.0)
		if asp < 0.5:
			size *= LEAF_K
		var sq: float = q.get("squash", 1.0)
		draw_set_transform_matrix(Transform2D(0.0, pos) * Transform2D(0.0, Vector2(1.0, sq), 0.0, Vector2.ZERO)
			* Transform2D(float(q.get("rot", 0.0)), Vector2.ZERO) * Transform2D(0.0, Vector2(1.0, sx), 0.0, Vector2.ZERO))
		draw_texture_rect(tx, Rect2(Vector2(-size * 0.5, -size * asp * 0.5), Vector2(size, size * asp)), false, col)
		draw_set_transform(Vector2.ZERO)

	## Ground half of the Q telegraph: the full path's width and length, revealed from the point outward in 0.18 s.
	func _qlane(q: Dictionary, f: float) -> void:
		var tt: float = q.t
		var dur: float = q.dur
		var dir: Vector2 = q.dir
		var perp := dir.orthogonal()
		var L: float = q.len
		var hw: float = float(q.w) * 0.5
		var p0: Vector2 = q.p
		var reveal := WynnFx.ease_out(clampf(tt / 0.18, 0.0, 1.0))
		var fade := clampf((float(q.life) - tt) / 0.12, 0.0, 1.0) * clampf(tt / 0.06, 0.0, 1.0)
		var grow := clampf(tt / dur, 0.0, 1.0)
		var B := p0 + dir * L * reveal
		# translucent path fill, a little stronger as the launch nears
		var cf := Color(DEEP, (0.10 + 0.14 * grow) * fade)
		var cf0 := Color(DEEP, 0.04 * fade)
		draw_primitive(PackedVector2Array([p0 + perp * hw, B + perp * hw, B - perp * hw, p0 - perp * hw]),
			PackedColorArray([cf, cf0, cf0, cf]), PackedVector2Array())
		# brush edges: dashed ivory-mint lines along both sides
		var ce := Color(EDGE, (0.45 + 0.35 * grow) * fade)
		for sgn in [-1.0, 1.0]:
			var o: Vector2 = perp * hw * float(sgn)
			var dd := 0.0
			while dd < L * reveal:
				var e := minf(dd + 46.0, L * reveal)
				draw_line(p0 + dir * dd + o, p0 + dir * e + o, ce, 2.5, true)
				dd += 70.0
		# chevrons flowing toward the end (the direction of travel), faster as the launch nears
		var spd := 260.0 + 900.0 * grow
		var phase := fmod(tt * spd, 120.0)
		var dd2 := phase
		while dd2 < L * reveal - 20.0:
			var k := 1.0 - absf(dd2 / L - 0.5) * 0.8
			var c := p0 + dir * dd2
			var col := Color(JADE, 0.55 * fade * k)
			draw_polyline(PackedVector2Array([c - dir * 22.0 + perp * hw * 0.45, c, c - dir * 22.0 - perp * hw * 0.45]), col, 4.0, true)
			dd2 += 120.0
		# the end-stroke: where the river stops (ink brush arc + mint line across the width)
		if reveal > 0.98:
			draw_line(B + perp * hw, B - perp * hw, Color(EDGE, 0.8 * fade), 3.0, true)
			draw_set_transform(B, dir.angle(), Vector2(1.0, 1.0))
			draw_arc(Vector2(-hw * 0.5, 0), hw * 0.95, -1.0, 1.0, 18, Color(INK, 0.45 * fade), 5.0, true)
			draw_set_transform(Vector2.ZERO)

	## Glow half of the Q telegraph: the current from her staff to the point, then a coiling knot that stretches
	## into a jade arrowhead along the direction; it brightens and tightens until the launch.
	func _qknot(q: Dictionary, f: float) -> void:
		var tt: float = q.t
		var dur: float = q.dur
		var dir: Vector2 = q.dir
		var perp := dir.orthogonal()
		var c: Vector2 = (q.p as Vector2) - Vector2(0, 30)
		var g := clampf(tt / dur, 0.0, 1.0)
		var fade := clampf((float(q.life) - tt) / 0.08, 0.0, 1.0)
		var seed: float = q.seed
		# the current from her staff (first 0.2 s)
		var from: Vector2 = q.from
		if from.is_finite() and tt < 0.3:
			var head := WynnFx.ease_out(clampf(tt / 0.14, 0.0, 1.0))
			var tail := clampf((tt - 0.1) / 0.2, 0.0, 1.0)
			var pts := PackedVector2Array()
			var mid := (from + c) * 0.5 - Vector2(0, 50)
			for i in 13:
				pts.append(WynnFx.bez(from, mid, c, lerpf(tail, head, i / 12.0)))
			WynnFx.core(self, pts, 2.0, 10.0, 0.3, 0.9, JADE)
			WynnFx.core(self, pts, 1.0, 4.0, 0.4, 1.0, HOT)
		# the knot: three strands spiralling in toward the point
		var r := lerpf(44.0, 18.0, g)
		for j in 3:
			var pts2 := PackedVector2Array()
			var rot := tt * (8.0 + 10.0 * g) + j * TAU / 3.0 + seed
			for i in 13:
				var s := i / 12.0
				var a := rot + s * PI * 1.2
				var rr := r * (1.0 - s * 0.45)
				pts2.append(c + Vector2(cos(a), sin(a) * 0.5) * rr)
			WynnFx.core(self, pts2, 1.0, 7.0, 0.0, 0.8 * fade, JADE)
		draw_texture_rect(WynnFx.tex("glow"), Rect2(c - Vector2.ONE * (26.0 + 18.0 * g), Vector2.ONE * (52.0 + 36.0 * g)), false,
			Color(JADE, (0.5 + 0.4 * g) * fade))
		# the arrowhead: a pointed blade of breath along the direction, growing with the charge
		var len := 40.0 + 90.0 * WynnFx.ease_out(g)
		var tip := c + dir * len
		var wing := 26.0 + 10.0 * g
		var back := c - dir * 10.0
		var col := Color(JADE, 0.75 * fade)
		var hot := Color(HOT, 0.95 * fade)
		draw_primitive(PackedVector2Array([tip, back + perp * wing, c + dir * len * 0.35, back - perp * wing]),
			PackedColorArray([hot, Color(col, 0.0), col, Color(col, 0.0)]), PackedVector2Array())
		WynnFx.core(self, PackedVector2Array([c - dir * 6.0, c + dir * len * 0.6, tip]), 2.0, 6.0, 0.4 * fade, 1.0 * fade, HOT)
		# two side streams flowing forward past the tip
		for sgn in [-1.0, 1.0]:
			var pts3 := PackedVector2Array()
			for i in 9:
				var s := i / 8.0
				var o := sin(s * PI + tt * 14.0 + float(sgn)) * 8.0
				pts3.append(c + dir * lerpf(-20.0, len * 1.15, s) + perp * (float(sgn) * lerpf(wing * 0.9, 4.0, s) + o))
			WynnFx.core(self, pts3, 1.0, 4.0, 0.0, 0.7 * fade, JADE)

	## Q cast: a calligraphy sweep circling her own body (direction-neutral), white core + mint glow, eaten from the tail.
	func _flourish(q: Dictionary, f: float, pos: Vector2) -> void:
		var head := WynnFx.ease_out(clampf(f / 0.5, 0.0, 1.0))
		var tail := clampf((f - 0.3) / 0.7, 0.0, 1.0)
		var span := TAU * 0.92
		var a0: float = q.a0
		var r: float = q.r
		var pts := PackedVector2Array()
		for i in 25:
			var s := lerpf(tail, head, i / 24.0)
			var a := a0 + span * s
			pts.append(pos + Vector2(cos(a) * r, sin(a) * r * 0.45 + sin(s * PI * 2.0) * 6.0))
		WynnFx.core(self, pts, 2.0, 12.0, 0.2, 0.9, JADE)
		WynnFx.core(self, pts, 1.0, 4.0, 0.3, 1.0, HOT)

	## Q carry: two ribbon turns spinning around the victim + a band of wind toward the push.
	func _swirl(q: Dictionary, f: float, pos: Vector2) -> void:
		var r: float = q.r
		var al := (1.0 - f) * clampf(f * 10.0, 0.0, 1.0)
		for j in 2:
			var pts := PackedVector2Array()
			var rot := float(q.t) * 18.0 + j * PI
			for i in 15:
				var s := i / 14.0
				var a := rot + s * PI * 1.3
				pts.append(pos + Vector2(cos(a) * r, sin(a) * r * 0.42 + (j * 2 - 1) * 14.0 - s * 10.0))
			WynnFx.core(self, pts, 1.0, 9.0, 0.0, 0.85 * al, JADE)
			WynnFx.core(self, pts, 0.5, 3.0, 0.0, al, HOT)

	## The Q stun seal (body canvas): stamp-in, ink ring with a mint ring inside, a calligraphy glyph, a timer arc.
	func _seal(q: Dictionary, f: float, pos: Vector2) -> void:
		var life: float = q.life
		var tt: float = q.t
		var stamp := clampf(tt / 0.09, 0.0, 1.0)
		var sc := lerpf(1.7, 1.0, WynnFx.ease_out(stamp))
		var r := 30.0 * sc
		var al := clampf(tt / 0.05, 0.0, 1.0)
		# backing disc so it reads on any target / any ground
		draw_circle(pos, r + 6.0, Color(INK, 0.55 * al))
		draw_circle(pos, r + 1.0, Color(DEEP, 0.75 * al))
		WynnFx.brush_ring(self, pos, r + 2.5, 6.0, Color(INK, 0.95 * al), 1.3, 1.0, 0.0, TAU, false)
		draw_arc(pos, r - 2.0, 0.0, TAU, 40, Color(JADE, 0.95 * al), 2.4, true)
		# timer: the remaining stun as a bright arc running down
		var rem := 1.0 - f
		draw_arc(pos, r + 9.0, -PI * 0.5, -PI * 0.5 + TAU * rem, 40, Color(HOT, 0.9 * al), 2.6, true)
		WynnFx.glyph(self, int(q.glyph), pos, r * 0.6, 4.2 * sc, Color(HOT, al), sin(tt * 3.0) * 0.08, clampf(tt / 0.18, 0.0, 1.0))
		if stamp < 1.0:
			draw_circle(pos, r * 1.25, Color(HOT, 0.6 * (1.0 - stamp)))
		# hairline cracks in the last 25%
		if f > 0.75:
			var k := (f - 0.75) / 0.25
			for i in 4:
				var a := i * TAU / 4.0 + 0.4
				draw_line(pos + Vector2.from_angle(a) * r * 0.2, pos + Vector2.from_angle(a + 0.2) * r * (0.2 + 0.9 * k), Color(INK, al), 1.6, true)
		var _u := life

	# ----------------------------------------------------- states: ground ---
	func _states_ground() -> void:
		var w := lay.world
		# W ponds: low-alpha ink-wash disc, slow inner rings, the crisp 500 edge (ivory-mint line on an ink stroke)
		for id in lay.ponds:
			var st: Dictionary = lay.ponds[id]
			if not bool(st.get("vis", true)) and float(st.off) < 0.0:
				continue
			var c: Vector2 = st.p
			var r: float = st.r
			var a := clampf((lay.t - float(st.t0)) / 0.3, 0.0, 1.0)
			if float(st.off) >= 0.0:
				a *= 1.0 - clampf((lay.t - float(st.off)) / 0.45, 0.0, 1.0)
			var fl: float = st.flash
			var open := WynnFx.ease_out(clampf((lay.t - float(st.t0)) / 0.3, 0.0, 1.0))
			var rr := r * open
			draw_set_transform(c, 0.0, Vector2(1.0, SQ))
			draw_circle(Vector2.ZERO, rr, Color(DEEP, 0.13 * a))
			draw_circle(Vector2.ZERO, rr * 0.72, Color(DEEP, 0.05 * a))
			draw_circle(Vector2.ZERO, rr * 0.36, Color(JADE, 0.05 * a))
			draw_set_transform(Vector2.ZERO)
			# slow still-water rings drifting outward
			for i in 2:
				var ph := fposmod(lay.t * 0.12 + i / 2.0, 1.0)
				var ra := lerpf(110.0, rr - 30.0, ph)
				WynnFx.brush_ring(self, c, ra, 3.0, Color(EDGE, 0.16 * a * sin(ph * PI)), float(st.seed) + i * 2.0)
			# the edge: exactly at r
			draw_set_transform(c, 0.0, Vector2(1.0, SQ))
			draw_arc(Vector2.ZERO, rr, 0.0, TAU, 128, Color(INK, (0.7 + 0.2 * fl) * a), 6.5, true)
			draw_arc(Vector2.ZERO, rr - 0.5, 0.0, TAU, 128, Color(EDGE, (0.85 + 0.15 * fl) * a), 2.6 + 1.6 * fl, true)
			draw_set_transform(Vector2.ZERO)
			WynnFx.brush_ring(self, c, rr - 12.0, 7.0, Color(JADE, (0.22 + 0.25 * fl) * a), float(st.seed))
			# orbiting leaves behind her (the front half is drawn by the body canvas)
			_orbit_leaves(st, c, a, true)
		_mark("g_pond")
		# Q rivers: the true 160 band on the ground (deep jade wash, thin bright edges at +-80)
		for r in lay.rivers:
			if not bool(r.get("see", true)):
				continue
			_river_ground(r)
			_river_body(r)   # under the units: the carried enemy rides on top of the river (review R1 P2-2)
		_mark("g_river")
		# E: brush circle drawing itself under her (everyone), the eye sigil at the destination (her team only)
		for id in lay.omni:
			var st: Dictionary = lay.omni[id]
			if float(st.get("in", -1.0)) >= 0.0:
				continue
			var el := lay.t - float(st.t0)
			var k := clampf(el / float(st.dur), 0.0, 1.0)
			var u := WynnFx.unit(id)
			if u != null and u.is_visible_in_tree() and float(st.get("out", -1.0)) < 0.0:
				WynnFx.brush_ring(self, u.global_position, 74.0, 6.0, Color(INK, 0.55), float(st.seed), SQ, -PI * 0.5, TAU * k, false)
				WynnFx.brush_ring(self, u.global_position, 70.0, 3.0, Color(EDGE, 0.7), float(st.seed), SQ, -PI * 0.5, TAU * k, false)
				draw_set_transform(u.global_position, 0.0, Vector2(1.0, SQ))
				draw_circle(Vector2.ZERO, 70.0, Color(JADE, 0.08 + 0.12 * k))
				draw_set_transform(Vector2.ZERO)
			if bool(st.mine):
				_sigil(st, el, k)
		_mark("g_E")
		# R: the back half of the ribbon wraps (behind the target)
		for id in lay.binds:
			_wraps(lay.binds[id], true)
		_mark("g_wrapb")
		# E: the back half of the rising wind helix
		for id in lay.omni:
			_helix(lay.omni[id], id, true)
		var _w := w

	func _orbit_leaves(st: Dictionary, c: Vector2, a: float, back: bool) -> void:
		for i in 6:
			var ang := lay.t * 0.9 + i * TAU / 6.0
			var is_back := sin(ang) < 0.0
			if is_back != back:
				continue
			var p := c + Vector2(cos(ang) * 82.0, sin(ang) * 82.0 * SQ - 44.0 - sin(lay.t * 2.0 + i) * 6.0)
			var sx := 0.3 + 0.7 * absf(cos(lay.t * 3.0 + i))
			draw_set_transform_matrix(Transform2D(0.0, p) * Transform2D(ang + PI * 0.5, Vector2.ZERO) * Transform2D(0.0, Vector2(1.0, sx), 0.0, Vector2.ZERO))
			draw_texture_rect(WynnFx.tex("leaf"), Rect2(Vector2(-9, -3.5), Vector2(18, 7)), false, Color(JADE if i % 3 else HOT, 0.95 * a))
			draw_set_transform(Vector2.ZERO)

	func _river_ground(r: Dictionary) -> void:
		var dir: Vector2 = r.dir
		var perp := dir.orthogonal()
		var hw: float = float(r.w) * 0.5
		var head: float = r.dist
		var et: float = r.end_t
		var fade := 1.0
		var tail_d := maxf(head - 430.0, 0.0)
		if et >= 0.0:
			var k := clampf((lay.t - et) / 0.42, 0.0, 1.0)
			tail_d = lerpf(tail_d, head, WynnFx.ease_out(k))
			fade = 1.0 - k
		if head - tail_d < 2.0:
			return
		var p0: Vector2 = r.p0
		var A := p0 + dir * tail_d
		var B := p0 + dir * head
		var ct := Color(DEEP, 0.0)
		var ch := Color(DEEP, 0.32 * fade)
		draw_primitive(PackedVector2Array([A + perp * hw, B + perp * hw, B - perp * hw, A - perp * hw]),
			PackedColorArray([ct, ch, ch, ct]), PackedVector2Array())
		var ce := Color(EDGE, 0.0)
		var ce2 := Color(EDGE, 0.75 * fade)
		for sgn in [-1.0, 1.0]:
			var o: Vector2 = perp * hw * float(sgn)
			draw_polyline_colors(PackedVector2Array([A + o, B + o]), PackedColorArray([ce, ce2]), 2.0, true)
		# the hit front: a crescent shadow on the ground under the head
		draw_set_transform(B, dir.angle(), Vector2(1.0, 1.0))
		draw_arc(Vector2(-hw * 0.6, 0), hw * 1.05, -1.05, 1.05, 20, Color(INK, 0.35 * fade), 5.0, true)
		draw_set_transform(Vector2.ZERO)

	## The ink-eye sigil at the E destination (Wynn's team only): brush circle draws itself, the almond eye opens,
	## pupil (her pendant), a jade clock arc fills over the 5 s.
	func _sigil(st: Dictionary, el: float, k: float) -> void:
		var c: Vector2 = st.dest
		var seed: float = st.seed
		var R := 118.0
		var draw_k := WynnFx.ease_out(clampf(el / 0.6, 0.0, 1.0))
		draw_set_transform(c, 0.0, Vector2(1.0, SQ))
		draw_circle(Vector2.ZERO, R, Color(DEEP, 0.12 + 0.1 * k))
		draw_set_transform(Vector2.ZERO)
		WynnFx.brush_ring(self, c, R, 7.0, Color(INK, 0.7), seed, SQ, -PI * 0.5, TAU * draw_k, false)
		WynnFx.brush_ring(self, c, R - 4.0, 3.0, Color(EDGE, 0.85), seed, SQ, -PI * 0.5, TAU * draw_k, false)
		# the clock
		draw_set_transform(c, 0.0, Vector2(1.0, SQ))
		draw_arc(Vector2.ZERO, R + 12.0, -PI * 0.5, -PI * 0.5 + TAU * k, 64, Color(JADE, 0.95), 5.0, true)
		draw_arc(Vector2.ZERO, R + 12.0, -PI * 0.5, -PI * 0.5 + TAU * k, 64, Color(HOT, 0.9), 2.0, true)
		for i in 5:
			var a := -PI * 0.5 + i * TAU / 5.0
			draw_line(Vector2.from_angle(a) * (R + 6.0), Vector2.from_angle(a) * (R + 18.0), Color(INK, 0.6), 2.5, true)
		draw_set_transform(Vector2.ZERO)
		# the eye: two lids opening
		var open := WynnFx.ease_out(clampf((el - 0.35) / 0.6, 0.0, 1.0))
		var ew := 82.0
		var eh := 38.0 * open * SQ + 1.0
		for sgn in [-1.0, 1.0]:
			var pts := PackedVector2Array()
			for i in 17:
				var s := i / 16.0
				pts.append(c + Vector2(lerpf(-ew, ew, s), -sin(s * PI) * eh * float(sgn)))
			draw_polyline(pts, Color(INK, 0.85), 7.0, true)
			draw_polyline(pts, Color(EDGE, 0.9), 2.5, true)
		if open > 0.05:
			draw_set_transform(c, 0.0, Vector2(1.0, SQ))
			draw_circle(Vector2.ZERO, 22.0 * open, Color(INK, 0.85))
			draw_arc(Vector2.ZERO, 22.0 * open, 0.0, TAU, 32, Color(JADE, 0.95), 3.0, true)
			draw_circle(Vector2.ZERO, 7.0 * open, Color(HOT, 0.95))
			draw_set_transform(Vector2.ZERO)

	# ------------------------------------------------------- states: body ---
	func _states_body() -> void:
		# W: the shield bubbles (one per unit, stays on while the shield lasts, brightens per tick)
		for id in lay.bubbles.keys():
			var b: Dictionary = lay.bubbles[id]
			var u := WynnFx.unit(id)
			var since := lay.t - float(b.get("last", -9.0))
			if u == null or since > 1.15 or (u.shield <= 0.5 and since > 0.1):
				lay.bubbles.erase(id)
				continue
			if not u.is_visible_in_tree():
				continue
			b.flash = maxf(float(b.get("flash", 0.0)) - get_process_delta_time() * 3.5, 0.0)
			var fade := 1.0 - clampf((since - 0.55) / 0.5, 0.0, 1.0)
			var grow := WynnFx.ease_out(clampf((lay.t - float(b.t0)) / 0.18, 0.0, 1.0))
			_bubble(u, fade * grow, float(b.flash), float(b.seed))
		_mark("b_bubble")
		# W: front half of the orbiting leaves
		for id in lay.ponds:
			var st: Dictionary = lay.ponds[id]
			if not bool(st.get("vis", true)):
				continue
			var a := clampf((lay.t - float(st.t0)) / 0.3, 0.0, 1.0)
			if float(st.off) >= 0.0:
				continue
			_orbit_leaves(st, st.p, a, false)
		_mark("b_orbit")
		# R: ribbon + front wraps + hush glyphs
		for id in lay.binds:
			var st: Dictionary = lay.binds[id]
			var u := WynnFx.unit(id)
			var v := WynnFx.unit(st.tid)
			if u == null or v == null or not (u.is_visible_in_tree() or v.is_visible_in_tree()):
				continue
			var pts: PackedVector2Array = st.get("pts", PackedVector2Array())
			WynnFx.band(self, pts, 16.0, 22.0, 0.95, 0.95, 3.0, lay.t * 2.0, 0.85)
			_wraps(st, false)
			_hush(st, v)
		_mark("b_R")
		# E: the front half of the rising wind helix
		for id in lay.omni:
			_helix(lay.omni[id], id, false)
		_mark("b_helix")
		# passive: the lantern thread to the ally she runs to (her team only)
		for id in lay.pas:
			if not (id is int):
				continue
			var st: Dictionary = lay.pas[id]
			var c := WynnFx.unit(id)
			if c == null or not c.is_visible_in_tree() or c.team != lay.world.local_team or float(st.get("b", 0.0)) < 0.03:
				continue
			var a := WynnFx.unit(st.get("ally", -1))
			if a == null:
				continue
			_thread(c, a, clampf((float(st.b) - 0.03) / 0.5, 0.0, 1.0))
		for id in lay.pas:
			if not (id is int):
				continue
			var st: Dictionary = lay.pas[id]
			var c := WynnFx.unit(id)
			if c == null or not c.is_visible_in_tree() or lay.omni.has(id):
				continue
			var k := float(st.get("inten", 0.0))
			for key in ["ha", "hb"]:
				var hist: PackedVector2Array = st.get(key, PackedVector2Array())
				if hist.size() >= 3:
					WynnFx.band(self, hist, 1.0, 7.0 + 6.0 * k, 0.0, 0.85, 1.2, lay.t * 3.0, 0.0)

	## W shield (review R1 P0-1, Janna-light): a thin lattice ring at the feet (small hex cells drifting around it)
	## and thin rim arcs hugging the body's sides; interior alpha <= 0.06 so the unit keeps its colours.
	## Brightens on each tick (fl), fades out over its last 0.5 s (a).
	func _bubble(u: Unit, a: float, fl: float, seed: float) -> void:
		var gp := u.global_position
		var has_spr := u.sprite != null and u.sprite_info != null
		var g := gp + (WynnFx.feet(u) if has_spr else Vector2.ZERO)
		var R := u.radius + 6.0
		var lit := (0.45 + 0.5 * fl) * a
		# the lattice ring at the feet
		draw_set_transform(g, 0.0, Vector2(1.0, SQ))
		draw_arc(Vector2.ZERO, R, 0.0, TAU, 48, Color(INK, 0.3 * a), 3.2, true)
		draw_arc(Vector2.ZERO, R, 0.0, TAU, 48, Color(IVORY, lit), 1.6, true)
		var n := 12
		var segs := PackedVector2Array()
		segs.resize(n * 12)
		for i in n:
			var ang := i * TAU / n + lay.t * 0.35 + seed
			var c := Vector2(cos(ang), sin(ang)) * R
			for k in 6:
				segs[i * 12 + k * 2] = c + HEX6[k] * 5.0
				segs[i * 12 + k * 2 + 1] = c + HEX6[(k + 1) % 6] * 5.0
		draw_multiline(segs, Color(IVORY, lit * 0.8), 1.2)
		draw_set_transform(Vector2.ZERO)
		# the rim hugging the body (two side arcs + a faint crown), from the feet to the top of the body
		var top_y := (u.bar_top() + 10.0) if u.has_method("bar_top") else -u.radius
		var h := maxf((g.y - (gp.y + top_y)) * 0.86, u.radius * 1.4)
		var rx := minf(clampf(u.radius * 0.8, 22.0, 46.0) + 6.0, u.radius + 10.0)
		var cc := g - Vector2(0, h * 0.5)
		draw_set_transform(cc, 0.0, Vector2(1.0, (h * 0.55) / rx))
		draw_circle(Vector2.ZERO, rx, Color(IVORY, 0.05 * a))
		for side in [0.0, PI]:
			draw_arc(Vector2.ZERO, rx, float(side) - 1.05, float(side) + 1.05, 16, Color(IVORY, lit * 0.85), 1.4, true)
		draw_arc(Vector2.ZERO, rx, -PI * 0.75, -PI * 0.25, 10, Color(1, 1, 1, lit * 0.6), 1.2, true)
		draw_set_transform(Vector2.ZERO)

	func _river_body(r: Dictionary) -> void:
		var dir: Vector2 = r.dir
		var perp := dir.orthogonal()
		var head: float = r.dist
		var et: float = r.end_t
		var fade := 1.0
		var tail_d := maxf(head - 430.0, 0.0)
		if et >= 0.0:
			var k := clampf((lay.t - et) / 0.42, 0.0, 1.0)
			tail_d = lerpf(tail_d, head, WynnFx.ease_out(k))
			fade = 1.0 - k
		var span := head - tail_d
		if span < 4.0:
			return
		var p0: Vector2 = r.p0
		var hw: float = float(r.w) * 0.5
		var seed: float = r.seed
		var lanes := [-0.78, -0.4, 0.0, 0.4, 0.78]
		var store: Array = []
		# the translucent body of the river (the true width), brightening toward the head
		var A2 := p0 + dir * tail_d - Vector2(0, 26)
		var B2 := p0 + dir * head - Vector2(0, 30)
		var c0 := Color(JADE, 0.0)
		var c1 := Color(JADE, 0.3 * fade)
		draw_primitive(PackedVector2Array([A2 + perp * hw * 0.8, B2 + perp * hw, B2 - perp * hw, A2 - perp * hw * 0.8]),
			PackedColorArray([c0, c1, c1, c0]), PackedVector2Array())
		for j in lanes.size():
			var o: float = lanes[j]
			var pts := PackedVector2Array()
			var N := 18
			for i in N + 1:
				var s := float(i) / N
				var dd := lerpf(tail_d, head, s)
				# lanes converge a little toward the head's crest and wave along the way
				var lat := o * hw * (0.72 + 0.2 * s) + sin(dd * 0.018 + lay.t * 9.0 + j * 1.7 + seed) * 9.0 * (1.0 - s * 0.6)
				var z := 26.0 + 14.0 * sin(dd * 0.012 + j + seed) * (1.0 - s) + 10.0 * s
				pts.append(p0 + dir * dd + perp * lat - Vector2(0, z))
			store.append(pts)
			var wid := 34.0 if absf(o) < 0.5 else 24.0
			WynnFx.band(self, pts, 3.0, wid, 0.0, 0.9 * fade, 1.6, lay.t * 4.0 + j, 0.5)
		r.lanes = store
		# the head crest: a bulging crescent across the full width at the hit front
		var B := p0 + dir * head - Vector2(0, 30)
		var crest := PackedVector2Array()
		for i in 15:
			var s := i / 14.0
			var lat := lerpf(-hw, hw, s)
			crest.append(B + perp * lat + dir * (cos((s - 0.5) * PI) * 46.0 - 8.0) - Vector2(0, sin(s * PI) * 6.0))
		WynnFx.band(self, crest, 16.0, 16.0, 0.95 * fade, 0.95 * fade, 0.0, 0.0, 0.8, JADE, DEEP)

	## E: three strands of jade wind spiralling up around her, faster, taller and brighter as the 5 s run out;
	## in the last second they tighten into a column. Back halves on the ground canvas (behind her sprite).
	func _helix(st: Dictionary, id, back: bool) -> void:
		if float(st.get("in", -1.0)) >= 0.0 or float(st.get("out", -1.0)) >= 0.0:
			return
		var u := WynnFx.unit(id)
		if u == null or not u.is_visible_in_tree():
			return
		var el := lay.t - float(st.t0)
		var k := clampf(el / float(st.dur), 0.0, 1.0)
		var dk := clampf((el - (float(st.dur) - 1.0)) / 1.0, 0.0, 1.0)
		var foot := u.global_position + WynnFx.feet(u)
		var kr := clampf((el - 0.8) / (float(st.dur) - 1.3), 0.0, 1.0)
		var H := lerpf(60.0, 240.0, kr)
		var spin := el * 1.2 + el * el * 0.28
		var al := lerpf(0.1, 0.9, kr)
		for j in 3:
			var pts := PackedVector2Array()
			var N := 22
			for i in N + 1:
				var s := float(i) / N
				var a := spin + j * TAU / 3.0 + s * TAU * 0.85
				var r := lerpf(62.0, 34.0, s) * (1.0 - 0.45 * dk)
				var p := foot + Vector2(cos(a) * r, sin(a) * r * SQ - s * H)
				if (sin(a) < 0.0) == back:
					pts.append(p)
				else:
					if pts.size() >= 2:
						WynnFx.band(self, pts, 3.0, 9.0 + 6.0 * k, al * (0.5 if back else 1.0), al * 0.2, 0.0, 0.0, 0.0, HOT, JADE)
					pts = PackedVector2Array()
			if pts.size() >= 2:
				WynnFx.band(self, pts, 3.0, 9.0 + 6.0 * k, al * (0.5 if back else 1.0), al * 0.2, 0.0, 0.0, 0.0, HOT, JADE)

	## R: two turns of ribbon around the target (back halves on the ground canvas = behind its sprite).
	func _wraps(st: Dictionary, back: bool) -> void:
		var v := WynnFx.unit(st.tid)
		if v == null or not v.is_visible_in_tree():
			return
		var c := (v.global_position + WynnFx.feet(v)).lerp(WynnFx.hitpos(v), 0.85)
		var rx := clampf(v.radius * 0.95, 26.0, 60.0) + 8.0
		var grow := WynnFx.ease_out(clampf((lay.t - float(st.t0) - 0.1) / 0.22, 0.0, 1.0))
		if grow <= 0.0:
			return
		var spin := lay.t * 1.6
		for j in 2:
			var yo := -16.0 + j * 30.0
			var pts := PackedVector2Array()
			var N := 22
			var drawn := false
			for i in N + 1:
				var s := float(i) / N
				var a := spin + j * 1.3 + s * TAU * grow
				var is_back := sin(a) < 0.0
				var p := c + Vector2(cos(a) * rx, sin(a) * rx * 0.34 + yo + s * 6.0)
				if is_back == back:
					pts.append(p)
				else:
					if pts.size() >= 2:
						WynnFx.band(self, pts, 13.0, 13.0, 0.95 if not back else 0.7, 0.95 if not back else 0.7, 0.0, 0.0, 0.85)
						drawn = true
					pts = PackedVector2Array()
			if pts.size() >= 2:
				WynnFx.band(self, pts, 13.0, 13.0, 0.95 if not back else 0.7, 0.95 if not back else 0.7, 0.0, 0.0, 0.85)
			var _d := drawn

	## R: the "hush" seal: three calligraphy glyphs drifting around the bound target.
	func _hush(st: Dictionary, v: Unit) -> void:
		var c := WynnFx.hitpos(v)
		var rx := clampf(v.radius * 0.95, 26.0, 60.0) + 34.0
		var el := lay.t - float(st.t0)
		var rev := clampf((el - 0.15) / 0.5, 0.0, 1.0)
		if rev <= 0.0:
			return
		for i in 3:
			var a := el * 0.9 + i * TAU / 3.0
			var p := c + Vector2(cos(a) * rx, sin(a) * rx * 0.4 - 20.0 + sin(el * 2.0 + i) * 5.0)
			var al := (0.55 + 0.45 * sin(el * 3.0 + i)) * rev
			draw_circle(p, 17.0, Color(INK, 0.35 * al))
			draw_circle(p, 15.0, Color(JADE, 0.6 * al))
			WynnFx.glyph(self, int(st.g0) + i, p, 11.0, 3.8, Color(INK, al), 0.0, rev)

	func _thread(c: Unit, a: Unit, k: float) -> void:
		var p0 := c.global_position + WynnFx.socket(c, "lantern")
		var p1 := WynnFx.hitpos(a)
		var L := p0.distance_to(p1)
		if L < 40.0:
			return
		var ctrl := (p0 + p1) * 0.5 + Vector2(0, -clampf(L * 0.15, 20.0, 120.0))
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var N := 24
		for i in N + 1:
			var s := float(i) / N
			pts.append(WynnFx.bez(p0, ctrl, p1, s) + Vector2(0, sin(s * 9.0 - lay.t * 4.0) * 3.0 * sin(s * PI)))
			var col := AMBER.lerp(JADE, s)
			col.a = (0.25 + 0.55 * k) * clampf(s * 6.0, 0.3, 1.0) * clampf((1.0 - s) * 4.0, 0.0, 1.0)
			cols.append(col)
		draw_polyline_colors(pts, cols, 1.6 + 1.2 * k, true)

	# ------------------------------------------------------- states: glow ---
	func _states_glow() -> void:
		var gt := WynnFx.tex("glow")
		# AA motes
		for id in lay.motes:
			var m: Dictionary = lay.motes[id]
			if not m.has("pos") or not bool(m.get("vis", true)):
				continue
			var p: Vector2 = m.pos
			var hist: PackedVector2Array = m.hist
			WynnFx.core(self, hist, 2.0, 12.0, 0.0, 0.5, JADE)
			draw_texture_rect(gt, Rect2(p - Vector2(34, 34), Vector2(68, 68)), false, Color(JADE, 0.75))
			draw_texture_rect(gt, Rect2(p - Vector2(17, 17), Vector2(34, 34)), false, Color(HOT, 0.9))
			draw_texture_rect(gt, Rect2(p - Vector2(8, 8), Vector2(16, 16)), false, Color(1, 1, 1, 1))
		# Q rivers: hot cores of the lanes + the big bright head
		for r in lay.rivers:
			if not bool(r.get("see", true)):
				continue
			var fade := 1.0
			if float(r.end_t) >= 0.0:
				fade = 1.0 - clampf((lay.t - float(r.end_t)) / 0.3, 0.0, 1.0)
			var lanes: Array = r.get("lanes", [])
			for pts in lanes:
				WynnFx.core(self, pts, 0.5, 5.0, 0.0, 0.85 * fade, HOT)
			var dir: Vector2 = r.dir
			var hw: float = float(r.w) * 0.5
			var B: Vector2 = (r.p0 as Vector2) + dir * float(r.dist) - Vector2(0, 30)
			draw_texture_rect(gt, Rect2(B + dir * 10.0 - Vector2(hw, hw) * 1.5, Vector2(hw, hw) * 3.0), false, Color(JADE, 0.55 * fade))
			draw_texture_rect(gt, Rect2(B + dir * 24.0 - Vector2(hw, hw) * 0.7, Vector2(hw, hw) * 1.4), false, Color(HOT, 0.85 * fade))
			var crest := PackedVector2Array()
			var perp := dir.orthogonal()
			for i in 15:
				var s := i / 14.0
				crest.append(B + perp * lerpf(-hw, hw, s) + dir * (cos((s - 0.5) * PI) * 46.0 - 8.0) - Vector2(0, sin(s * PI) * 6.0))
			WynnFx.core(self, crest, 5.0, 5.0, 0.95 * fade, 0.95 * fade, Color.WHITE)
		# W: a soft glow on her (the calm centre)
		for id in lay.ponds:
			var st: Dictionary = lay.ponds[id]
			var u := WynnFx.unit(id)
			if u == null or not bool(st.get("vis", true)) or float(st.off) >= 0.0:
				continue
			var ch := u.global_position + WynnFx.socket(u, "chest")
			var fl: float = st.flash
			draw_texture_rect(gt, Rect2(ch - Vector2(70, 70), Vector2(140, 140)), false, Color(JADE, 0.18 + 0.15 * fl))
		# R: ribbon core, damage pulses running along it, target glow
		for id in lay.binds:
			var st: Dictionary = lay.binds[id]
			var v := WynnFx.unit(st.tid)
			var pts: PackedVector2Array = st.get("pts", PackedVector2Array())
			if v == null or pts.size() < 2 or not v.is_visible_in_tree():
				continue
			WynnFx.core(self, pts, 4.0, 6.0, 0.85, 0.85, HOT)
			for p0 in st.pulses:
				var s := clampf((lay.t - float(p0)) / R_TICK_TRAVEL, 0.0, 1.0)
				var idx := clampi(int(s * (pts.size() - 1)), 0, pts.size() - 1)
				var pp := pts[idx]
				var seg := pts.slice(maxi(idx - 3, 0), idx + 1)
				if seg.size() >= 2:
					WynnFx.core(self, seg, 2.0, 14.0, 0.0, 1.0, Color.WHITE)
				draw_texture_rect(gt, Rect2(pp - Vector2(32, 32), Vector2(64, 64)), false, Color(JADE, 0.95))
				draw_texture_rect(gt, Rect2(pp - Vector2(12, 12), Vector2(24, 24)), false, Color(1, 1, 1, 1))
			var c := WynnFx.hitpos(v)
			var pul := 0.3 + 0.12 * sin(lay.t * 6.0)
			draw_texture_rect(gt, Rect2(c - Vector2(64, 64), Vector2(128, 128)), false, Color(JADE, pul))
			var u := WynnFx.unit(id)
			if u != null:
				var hp := u.global_position + WynnFx.socket(u, "hand_L")
				draw_texture_rect(gt, Rect2(hp - Vector2(26, 26), Vector2(52, 52)), false, Color(JADE, 0.7))
		# E: lantern light rising at her; the hovering lantern light over the sigil (her team)
		for id in lay.omni:
			var st: Dictionary = lay.omni[id]
			if float(st.get("in", -1.0)) >= 0.0:
				continue
			var el := lay.t - float(st.t0)
			var k := clampf(el / float(st.dur), 0.0, 1.0)
			var u := WynnFx.unit(id)
			if u != null and u.is_visible_in_tree() and float(st.get("out", -1.0)) < 0.0:
				var lp := u.global_position + WynnFx.socket(u, "lantern")
				var s := 50.0 + 70.0 * k
				draw_texture_rect(gt, Rect2(lp - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(AMBER_R, 0.35 + 0.4 * k))
				draw_texture_rect(gt, Rect2(lp - Vector2(14, 14), Vector2(28, 28)), false, Color(AMBER, 0.9))
				var dk := clampf((el - (float(st.dur) - 1.0)) / 1.0, 0.0, 1.0)
				if dk > 0.0:
					var ch := u.global_position + WynnFx.socket(u, "chest")
					draw_texture_rect(gt, Rect2(ch - Vector2(80, 110), Vector2(160, 220)), false, Color(JADE, 0.55 * dk))
			if bool(st.mine):
				var c: Vector2 = st.dest
				var bob := sin(el * 2.2) * 6.0
				var lp2 := c + Vector2(0, -92 + bob)
				var s2 := 26.0 + 40.0 * k
				draw_texture_rect(gt, Rect2(lp2 - Vector2(s2, s2), Vector2(s2, s2) * 2.0), false, Color(AMBER_R, 0.3 + 0.45 * k))
				draw_texture_rect(gt, Rect2(lp2 - Vector2(9, 9), Vector2(18, 18)), false, Color(AMBER, 0.5 + 0.5 * k))
				draw_texture_rect(gt, Rect2(c - Vector2(110, 70), Vector2(220, 140)), false, Color(JADE, 0.12 + 0.18 * k))
		# passive: the lantern halo (always faint, brighter with the bonus)
		for id in lay.pas:
			if not (id is int):
				continue
			var st: Dictionary = lay.pas[id]
			var c := WynnFx.unit(id)
			if c == null or not c.is_visible_in_tree() or lay.omni.has(id) or float(lay.faded.get(id, 0.0)) > 0.0:
				continue
			var k := clampf((float(st.get("b", 0.0)) - 0.03) / 0.6, 0.0, 1.0)
			var lp := c.global_position + WynnFx.socket(c, "lantern")
			var s := 20.0 + 26.0 * k
			draw_texture_rect(gt, Rect2(lp - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(AMBER_R, 0.22 + 0.4 * k))
			draw_texture_rect(gt, Rect2(lp - Vector2(7, 7), Vector2(14, 14)), false, Color(AMBER, 0.35 + 0.4 * k))


# ============================================================ look binder ===

## Added to the "wynn_mote" / "wynn_flow" projectiles: the default drawing is skipped (Kits look) and the layer
## draws them from the projectile's live position.
class LookBind extends Node2D:
	var kind := "mote"

	func _ready() -> void:
		var p := get_parent() as Projectile
		var lay := WynnFx.layer(Game.world)
		if p == null or lay == null:
			return
		if kind == "mote":
			lay.bind_mote(p)
		else:
			lay.bind_flow(p)

	func _exit_tree() -> void:
		var p := get_parent() as Projectile
		var w := Game.world
		var lay := WynnFx.layer(w) if w != null else null
		if lay != null and p != null:
			lay.unbind(p)
