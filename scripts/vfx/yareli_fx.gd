class_name YareliFx
extends RefCounted
## Yareli's effects, interface art and board sounds (characters/yareli), played on every screen. Nothing here changes
## the game: it draws and plays sounds. Data comes from YareliKit only: one-shot "yfx" events (play), the replicated
## view (YareliKit.view) and the synced units themselves (position, clip, flags). Fixed by the kit (FX_EVENTS.md):
##   play(w, d)                 d.k = shot / hit / rico / rico_hit / overdrive / charge / mount / dismount / board_hit /
##                              board_heal / guardian / flow / snare_cast / snare_lock / snare_hit / snare_pop / riptide /
##                              riptide_pull / riptide_burst;  d.c = her net id, d.p = where
##   draw_overlay(ch, n)        over her health bar (n's origin is her position), for every viewer
##   draw_hud(ch, c)            on the local player's ability bar (slots at x = 262 + 70 * i, y = 12)
##   draw_shot(p, n, lit, kind) her projectiles: "shot" (water), "toxo" (Overdrive), "rico" (ricochet); +x is ahead
##   draw_bubble(b, n, lit)     a YareliBubble (Sea Snares);  draw_vortex(v, n, lit)  a YareliVortex (Riptide)
##   draw_snare_indicator(...)  E's aiming preview
##   move_clip(u)               the riding clip this frame (run / accel / brake / bank_l / bank_r / drift_l / drift_r)
## `lit` false is drawn normally, then `lit` true additively on top.
##
## Look (PLAN section 5): WATER = compressed bubbles with a bright rim over a soft refraction body, foam crowns,
## droplets that arc under gravity and splash where they land, thin wet trails, caustic shimmer on the ground;
## OVERDRIVE = the same water superheated: round darts with ribbon tails, a hot-magenta rim #FF3D9A (hue ~331, kept
## away from Hackan's crimson and Lilly's rose) over a white core, steam; coral only as small sparks; never crescents
## or beams. GUARDIAN = foam-white and cyan water drawn into the board, a coral heal ring (no mint, no gold: Wynn's).
## Every water body has a dark deep-teal edge so it reads on grass and stone. Riptide's edge is the engine's
## enemy-warning red on the other team's screens.
## Scale: every size and every fallback offset is multiplied by size_k (from the sprite's `top`), every ground circle
## is squashed by GSQ = sin 50 deg (the sheets' camera), so the layer fits the old 97 wu sheets and the 160 wu ones.
##
## How it is built (the Hackan / Lilly layer pattern):
##   - ONE Layer node per world draws everything that is not a projectile or a kit entity: particles are records in
##     packed arrays with hard caps (MAX_PARTS; above SOFT_PARTS cosmetic kinds are thinned; one-shot counts scale
##     with how many Yarelis are on screen), timed shapes are small dictionaries (MAX_ANIMS). No node per effect.
##   - five canvases: ground (under the units: wake, wet marks, ripples, foam), ground light (additive, under the
##     units: caustics, vent light), body (over the units, under the health bars: drops, crowns, columns, shells,
##     shards), glow (additive), top (over the health bars: the Sea Snare marks only)
##   - every origin is a socket of her sprite (YareliFx.sock): muzzle_l / muzzle_r / hand_l / hand_r / bubble / board /
##     board_nose / board_tail / vent_l / vent_r / chest / head / eyes / feet, each with a fallback for sheets that lack it
##   - the riding motion tracker (Motion) turns the synced positions into the riding clips, the wake and the board
##     sounds. A jump (blink, recall, respawn) or a stale guest snapshot never reaches it as movement.

const WATER := Color("4fd6e8")
const FOAM := Color("d9fbff")
const DEEP := Color("1f7f96")
const ABYSS := Color("0b3a4a")            # deep water: dark edges of drops and bodies, the vortex funnel
const DARKW := Color("0d4352")            # deep-water BODY of tongues, streams, columns: darker than grass (value structure)
const NAVY := Color("16304a")
const SEA := Color("2fae9a")
const CORAL := Color("ff6b5e")
const TOXO := Color("ff3d9a")             # Overdrive: the hot magenta rim (hue 331)
const HOT := Color("ffe6f3")              # ...its white core
const BURNT := Color(0.24, 0.02, 0.15)    # ...the dark edge under it
const STEAM_C := Color(1.0, 0.93, 0.97)   # superheated water's steam
const SHELL := Color("eef7f6")            # Merulina's pearl deck
const SHELL_SH := Color("9db5be")
const RAIL := Color("1d7486")
const FOAM_HEAL := Color("c4f6ff")        # Guardian / heals: pale foam-cyan (never mint: Wynn's jade)
const HEAL_BEAD := Color("ff8a6e")        # Guardian: only the small coral bead / accent (never a red ring, never gold)
const INK := Color(0.02, 0.07, 0.11)      # a dark edge under bright water, so it reads on light ground
const PLATE := Color(0.04, 0.05, 0.07, 0.9)
const SLOT_X := 262.0         # the HUD's first ability slot (passive); the next ones are 70 apart
const GSQ := 0.77             # a circle on the ground as the sheets' camera sees it (sin 50 deg)
const GRAV := 900.0           # px/s^2 on drops (a little floaty: they read)
const BANK_CARVE := 0.36      # how far a turn has swung her round (Motion.carve, radians) before the bank clips show...
const DRIFT_IN := 2.2         # ...and the drift clips: a hard carve past ~126 degrees at speed (a reversal); a 90 degree
const DRIFT_OUT := 1.45       #    order onto a close point turns ~120 at most and stays a bank. Held while above DRIFT_OUT
const ACCEL_SHOW := 640.0     # units/s^2 of speeding up that shows "accel": a launch, not the pick-up after a turn
const BRAKE_SHOW := 650.0     # ...and of slowing down that shows "brake": a stop or a hook (a carve bleeds 500 at most)
const CLIP_HOLD := 0.12       # seconds a riding clip is kept at least, so it never flickers
const JUMP := 100.0           # a move this long between two samples is a jump (blink, recall, respawn), not riding
const QUIET := 0.2            # seconds after a jump without board splashes and board sounds
const MAX_PARTS := 900        # particle records, all Yarelis of a world together
const SOFT_PARTS := 300       # above this, cosmetic kinds are thinned
const MAX_ANIMS := 140
const SOCKS := {"muzzle": 0, "muzzle_l": 1, "muzzle_r": 2, "hand_l": 3, "hand_r": 4, "chest": 5, "head": 6, "eyes": 7, "bubble": 8,
	"board": 9, "board_nose": 10, "board_tail": 11, "vent_l": 12, "vent_r": 13, "feet": 14}

# particle kinds
const DROP := 0       # a drop of water: falls, splashes where it lands
const SPARK := 1      # Overdrive spark: additive streak
const FOAM_P := 2     # a puff of foam / spray (normal blend)
const MIST := 3       # a soft additive glow puff
const RIPPLE := 4     # a ring running out on the ground
const WET := 5        # a wet mark on the ground
const SHARD := 6      # a piece of Merulina's shell
const GLINT := 7      # a star of light
const MOTE := 8       # mint water flying into the board (Guardian, heals)
const SPLASH := 9     # a tiny crown where a drop landed
const BEAD := 10      # foam lying on the water (the wake)
const STEAM := 11     # rising steam (Overdrive)
const RISE := 12      # a droplet rising (recall, heals)
const PASSES := {"muzzle": 6, "hit": 6, "rico": 6, "tracer": 6, "target": 6, "od_on": 13, "od_off": 4, "charge": 6, "summon": 7, "land": 6,
	"dissolve": 6, "shatter": 7, "board_hit": 5, "num": 2, "heal": 6, "guardian": 6, "flow": 9, "pinch": 6, "ping": 6, "encase": 6,
	"pop": 6, "rip_mark": 6, "rip_plunge": 6, "implode": 4, "burst": 9, "knock": 1, "brake": 2, "die": 2, "respawn": 3}
const THIN := [DROP, SPARK, FOAM_P, MIST, SPLASH, BEAD, STEAM, RISE]

static var _ride := {}        # unit instance id -> Motion: how it is seen to move on this screen
static var _layers := {}      # world instance id -> its Layer
static var _hud := {"charge": 0.0, "t": 0.0, "drain": 0.0, "ready": 0.0, "was_ready": false, "world": 0}   # the local gauge's memory
static var _num_side := 1.0   # board numbers alternate left and right of the board
static var _tex := {}
static var _sk := {}          # per-frame socket cache
static var _sk_frame := -1
static var mute := {}         # the capture harness's cost probe: timed-shape kinds / "vortex" / "shot" / "bubble" not drawn
static var off := false       # the capture harness's layer-off switch (perf baseline): events ignored, layer hidden
static var profile := false   # the capture harness: count what the layer costs
static var prof_ms := 0.0     # ...the last frame's cost in ms (update + every draw of this file)
static var prof_peak := 0     # ...the most particle records seen
static var _acc_us := 0
static var prof_sec := {}     # ...and per section (us, summed until the harness reads and clears it)
static var trace := Callable()    # the capture harness: every event and board sound is passed to it


static func _prof(section: String, t0: int) -> void:
	var us := Time.get_ticks_usec() - t0
	_acc_us += us
	prof_sec[section] = int(prof_sec.get(section, 0)) + us


# ------------------------------------------------------------------ events ---

static func play(w: World, d: Dictionary) -> void:
	if off:
		return
	var L := layer(w)
	if L == null:
		return
	if trace.is_valid():
		trace.call(d)
	var t0 := Time.get_ticks_usec() if profile else 0
	L.event(d)
	if profile:
		_prof("event", t0)


static func layer(w: World) -> Layer:
	if w == null or not is_instance_valid(w) or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var o = _layers.get(id)
	if is_instance_valid(o):
		return o
	for key in _layers.keys():
		if not is_instance_valid(_layers[key]):
			_layers.erase(key)
	var made := Layer.new()
	made.w = w
	_layers[id] = made
	w.fx_layer.add_child(made)
	return made


## The old name of the layer.
static func overlay(w: World) -> Layer:
	return layer(w)


# ----------------------------------------------------------------- lookups ---

## YareliKit.view(u), once per frame per unit: the layer, the overlay, the HUD and move_clip all ask for it.
static var _views := {}
static var _views_frame := -1


static func _v(u: Unit) -> Dictionary:
	var f := Engine.get_process_frames()
	if f != _views_frame:
		_views_frame = f
		_views.clear()
	var id := u.get_instance_id()
	var hit = _views.get(id)
	if hit == null:
		hit = YareliKit.view(u)
		_views[id] = hit
	return hit


static func _vec(v, fallback: Vector2) -> Vector2:
	return v if v is Vector2 and (v as Vector2).is_finite() else fallback


static func _num_of(v, fallback: float) -> float:
	return float(v) if v is float or v is int else fallback


static func _unit(w: World, id) -> Unit:
	var u = w.entities.get(int(id)) if w != null and (id is int or id is float) else null
	return u if is_instance_valid(u) and u is Unit else null


## Whether this screen may show `u` (alive, in sight, not faded away by the fog).
static func _shown(u: Unit) -> bool:
	return u != null and is_instance_valid(u) and not u.dead and u.visible and u.modulate.a > 0.05 and u.is_inside_tree()


## Whether something of `team` at `at` is in sight of the local team (the engine hides projectiles the same way).
static func _in_sight(w: World, team: int, at: Vector2) -> bool:
	if w == null or w.ended or team == w.local_team or w.fog == null or not w.fog.enabled:
		return true
	return w.fog.point_visible(at, w.local_team)


## How big she is drawn compared to the first sheets: the height of her `head` socket above her feet in the idle
## clip of the form shown (median over the rows), against the first 8-direction sheets' 89 wu on foot (riding: 100 wu,
## so 1.12 there). The 16-direction sheets: ~1.65 on foot, ~1.83 riding. Without sockets: the sprite's `top`.
## Cached on the unit per form and size (a sheet's frames move the head; the scale must not breathe with them).
const HEAD_REF := 89.0
static func size_k(u: Unit) -> float:
	if u == null or u.sprite_info == null:
		return 1.0
	var si: Dictionary = u.sprite_info
	var size := float(u.stats.get("size", 1.0))
	var tag := "%s:%s" % [si.get("top", 0.0), size]
	var memo = u.get_meta("_yfx_k") if u.has_meta("_yfx_k") else null
	if memo is Array and memo[0] == tag:
		return memo[1]
	var k := clampf(float(si.get("top", 98.0)) * float(si.get("scale", 1.0)) * size / 98.0, 0.85, 1.8)
	var idle = si.get("clips", {}).get("idle")
	if idle is Array and not idle.is_empty() and si.get("socket_index", {}).has("head"):
		var hs: Array = []
		var off_y := float((si.get("offset", Vector2.ZERO) as Vector2).y) * size
		for row in maxi(int(si.get("dirs", 1)), 1):
			var o := u.socket_offset(idle[0], 0, row, "head")
			if o != Vector3.INF:
				hs.append(off_y - o.y)
		if not hs.is_empty():
			hs.sort()
			k = clampf(float(hs[hs.size() / 2]) / HEAD_REF, 0.85, 2.2)
	u.set_meta("_yfx_k", [tag, k])
	return k


## sin of the camera's tilt from the vertical (GSQ is its cos): a point `up` wu above the ground is drawn up * SIN_T px
## above the ground point under it.
const SIN_T := 0.638

## The point on the ground under socket `name` (where its shadow / its wake falls), from the socket's 3D offset in the
## sheet (x right, y down, z toward the camera; up = z cos - y sin). Fallback: the guessed socket, dropped by the
## height the guess put it at.
static func ground_under(u: Unit, name: String) -> Vector2:
	var p := u.socket(name)
	if p.is_finite() and u.shown_clip is Dictionary and u.sprite != null:
		var o := u.socket_offset(u.shown_clip, u.sprite.frame, int(u.get("_row")), name)
		if o != Vector3.INF:
			var size := float(u.stats.get("size", 1.0))
			var ry := o.y - float((u.sprite_info.get("offset", Vector2.ZERO) as Vector2).y) * size
			var up := o.z * GSQ - ry * SIN_T
			return p + Vector2(0, maxf(up, 0.0) * SIN_T + u.lift)
	return sock(u, name) + Vector2(0, 6.0 * size_k(u) + u.lift)


## The ground point under a unit (where the engine draws its ring).
static func ground(u: Unit) -> Vector2:
	return u.global_position + Vector2(0, u.radius * 0.75)


## The ground point under a unit, relative to the unit.
static func ground_of(u: Unit) -> Vector2:
	return Vector2(0, u.radius * 0.75)


## Socket `name` of `u` where it is drawn right now (world px), always a usable point: the sprite's socket, else the
## socket that stands in for it (the new sheets add hand_l / hand_r / eyes / vent_l / vent_r / feet), else a guess
## from her position and facing. Cached per frame.
static func sock(u: Unit, name: String) -> Vector2:
	var f := Engine.get_process_frames()
	if f != _sk_frame:
		_sk_frame = f
		_sk.clear()
	var key: int = u.get_instance_id() * 16 + int(SOCKS.get(name, 15))
	var hit = _sk.get(key)
	if hit != null:
		return hit
	var p := _sock(u, name)
	_sk[key] = p
	return p


static func _sock(u: Unit, name: String) -> Vector2:
	var s := u.socket(name)
	if s.is_finite():
		return s
	var f := Vector2.from_angle(u.face_angle)
	var k := size_k(u)
	match name:
		"muzzle_l", "muzzle_r":
			var h := u.socket("hand_l" if name == "muzzle_l" else "hand_r")
			if h.is_finite():
				return h + Vector2(f.x, f.y * GSQ) * 8.0 * k
			var side := -1.0 if name == "muzzle_l" else 1.0
			var o := f * 30.0 - f.orthogonal() * side * 15.0
			return u.global_position + Vector2(o.x, o.y * GSQ - 12.0) * k - Vector2(0, u.lift)
		"hand_l", "hand_r":
			return sock(u, "muzzle_l" if name == "hand_l" else "muzzle_r")
		"muzzle":
			return sock(u, "muzzle_r")
		"eyes":
			return sock(u, "head") + Vector2(f.x * 3.0, 9.0 * k)
		"head":
			return u.global_position + Vector2(0, -52.0 * k - u.lift)
		"chest":
			return u.global_position + Vector2(0, -16.0 * k - u.lift)
		"bubble":
			return sock(u, "muzzle_l") + Vector2(f.x * 10.0, -24.0) * k
		"feet":
			return ground(u)
		"vent_l", "vent_r":
			var tail := sock(u, "board_tail")
			var side2 := -1.0 if name == "vent_l" else 1.0
			return tail + Vector2(-f.y, f.x * GSQ) * side2 * 9.0 * k
		_:
			var along := 62.0 if name == "board_nose" else (-62.0 if name == "board_tail" else 0.0)
			return ground(u) + Vector2(f.x, f.y * GSQ) * along * k - Vector2(0, 6.0 * k + u.lift)


## Where one of her pistols' muzzles is drawn right now (side -1: her left, 1: her right).
static func pistol(u: Unit, side: float) -> Vector2:
	return sock(u, "muzzle_l" if side < 0.0 else "muzzle_r")


## Where one of her pistols' Toxocyst chambers is drawn right now: on the barrel between her hand and the muzzle
## (the sheets with hand sockets), else the muzzle itself.
static func chamber(u: Unit, side: float) -> Vector2:
	var m := sock(u, "muzzle_l" if side < 0.0 else "muzzle_r")
	var h := u.socket("hand_l" if side < 0.0 else "hand_r")
	if h.is_finite() and h.distance_to(m) < 60.0 * size_k(u):
		return h.lerp(m, 0.45)
	return m


## Where a point of the board is drawn right now ("board", "board_nose", "board_tail").
static func board_point(u: Unit, which: String) -> Vector2:
	return sock(u, which)


## The bubble of water that would enclose `u`: [centre relative to the unit, radius].
static func wrap_of(u: Unit) -> Array:
	var head := u.bar_top() + 12.0
	var foot := u.radius * 0.75 + 2.0
	var r := maxf((foot - head) * 0.5, u.radius * 0.9) + 6.0
	return [Vector2(0, (head + foot) * 0.5), minf(r, 120.0)]


## Where a victim is hit (chest height): from its sprite top when known.
static func hit_point(u: Unit) -> Vector2:
	if u.sprite_info != null:
		var top := float(u.sprite_info.get("top", 100.0)) * float(u.sprite_info.get("scale", 1.0)) * float(u.stats.get("size", 1.0))
		return u.global_position + Vector2(0, -clampf(top * 0.42, 22.0, 90.0) - u.lift)
	return u.global_position + Vector2(0, -maxf(u.radius, 20.0) * 0.6 - u.lift)


# ---------------------------------------------------------------- textures ---

static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	match name:
		"glow": t = Vfx.glow()
		"ring": t = Vfx.ring()
		"puff": t = _make_puff(7)
		"puff2": t = _make_puff(19)
		"flare": t = _make_flare()
		"drop": t = _make_drop()
		"bubble": t = _make_bubble()
		"wet": t = _make_wet(3)
		"wet2": t = _make_wet(11)
		"caustic": t = _make_caustic()
		"swirl": t = _make_swirl()
		"dot": t = _make_dot()
	_tex[name] = t
	return t


## A white disc (64 px, 1.5 px soft edge) for small filled circles: one textured quad (4 vertices, batches with the
## other dots) instead of a 64-vertex polygon per draw_circle.
static func _make_dot() -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf((n * 0.5 - r) / 1.5, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## A filled circle: small ones as the dot texture, big ones (> 28 wu) as a polygon (the texture would blur its edge).
static func dot(n: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r > 28.0:
		n.draw_circle(c, r, col)
	elif r > 0.0 and col.a > 0.003:
		n.draw_texture_rect(tex("dot"), Rect2(c.x - r, c.y - r, r * 2.0, r * 2.0), false, col)


## Riptide's whirlpool arms baked once (160 px, coloured): six foam arms winding in to the middle over dark troughs
## that trail them, and a lumpy foam lip on the rim. Drawn rotated as one textured quad (the arms used to be 12
## ribbons and 18 tongues rebuilt every frame on two canvases).
static func _make_swirl() -> Texture2D:
	var n := 160
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var arms := 5
	var wind := 2.5
	var weight := [1.0, 0.62, 0.88, 0.5, 0.76]
	var thick := [1.0, 0.7, 1.15, 0.8, 0.95]
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5) / (n * 0.5)
			var rho := p.length()
			if rho > 1.0:
				img.set_pixel(x, y, Color(FOAM, 0.0))
				continue
			var th := p.angle()
			var f := pow(clampf((0.98 - rho) / 0.9, 0.0, 1.0), 1.0 / 0.85)
			var sector := TAU / arms
			var u := fposmod(th + f * wind, TAU)
			var arm := int(floor(u / sector + 0.5)) % arms
			var d := u - arm * sector
			if d > PI:
				d -= TAU
			var px := absf(d) * rho * n * 0.5           # distance to the arm, px
			var hw := (7.0 * (1.0 - f) + 0.8) * 0.5 * float(thick[arm])
			var gap := clampf(0.55 + 0.6 * sin(f * 11.0 + arm * 2.3), 0.0, 1.0)
			var foam := clampf(1.0 - px / hw, 0.0, 1.0) * (1.0 - 0.75 * f) * clampf(rho * 6.0, 0.0, 1.0) * float(weight[arm]) * gap
			var dt := fposmod(th + f * wind - 0.35, sector)
			if dt > sector * 0.5:
				dt -= sector
			var trough := clampf(1.0 - absf(dt) * rho * n * 0.5 / (hw * 1.6), 0.0, 1.0) * (1.0 - 0.6 * f)
			var lip := _smooth(0.9, 0.97, rho) * (1.0 - _smooth(0.985, 1.0, rho)) * (0.55 + 0.45 * sin(th * 14.0 + sin(th * 5.0) * 2.0))
			var a := maxf(foam * 0.9, lip * 0.85)
			var col := FOAM
			if trough * 0.55 > a:
				col = ABYSS
				a = trough * 0.55
			img.set_pixel(x, y, Color(col, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _smooth(a: float, b: float, x: float) -> float:
	var f := clampf((x - a) / (b - a), 0.0, 1.0)
	return f * f * (3.0 - 2.0 * f)


## A soft, lumpy puff of foam (64 px, white, alpha only): offset blobs, so it never reads as a disc.
static func _make_puff(sd: int) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var blobs: Array[Vector3] = []
	for i in 7:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.3)
		blobs.append(Vector3(0.5 + cos(a) * r, 0.5 + sin(a) * r, rng.randf_range(0.15, 0.28)))
	for y in n:
		for x in n:
			var u := (x + 0.5) / n
			var v := (y + 0.5) / n
			var acc := 0.0
			for b in blobs:
				var dd := Vector2(u - b.x, v - b.y).length() / b.z
				acc += maxf(0.0, 1.0 - dd * dd)
			var edge := clampf(1.0 - Vector2(u - 0.5, v - 0.5).length() * 2.0, 0.0, 1.0)
			var a2 := clampf(acc * 0.7, 0.0, 1.0) * edge
			img.set_pixel(x, y, Color(1, 1, 1, a2 * a2 * (3.0 - 2.0 * a2)))
	return ImageTexture.create_from_image(img)


## A 4-point star (64 px): glints, flashes.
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
			img.set_pixel(x, y, Color(1, 1, 1, clampf(core * core + ax * ax + ay * ay + maxf(0.0, 1.0 - r) * 0.15, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## A drop of water (32 x 48, coloured): round head at (16, 32), its tail up to the top. A 1.5 px deep-teal edge (it
## reads on grass), a cyan body lit from below (light through water), a white highlight.
static func _make_drop() -> Texture2D:
	var img := Image.create(32, 48, false, Image.FORMAT_RGBA8)
	var head := Vector2(16, 32)
	var R := 12.5
	for y in 48:
		for x in 32:
			var px := Vector2(x + 0.5, y + 0.5)
			var d := px.distance_to(head) - R
			if px.y < head.y and px.y > 2.0:
				var f := (px.y - 2.0) / (head.y - 2.0)
				d = minf(d, absf(px.x - 16.0) - R * pow(f, 1.7))
			var a := clampf(0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				img.set_pixel(x, y, Color(ABYSS, 0.0))
				continue
			var n := (px - head) / R
			var inner := clampf(-d / 2.0, 0.0, 1.0)
			var col := WATER.lerp(DEEP, clampf(-n.y * 0.5 + 0.2, 0.0, 0.6))
			col = col.lerp(FOAM, clampf(1.0 - Vector2(n.x + 0.25, n.y - 0.45).length() / 0.6, 0.0, 1.0) * 0.7)
			col = ABYSS.lerp(col, inner)
			var spec := clampf(1.0 - Vector2(n.x + 0.38, n.y + 0.34).length() / 0.26, 0.0, 1.0)
			col = col.lerp(Color.WHITE, spec)
			img.set_pixel(x, y, Color(col, a * lerpf(0.95, 0.9, inner)))
	return ImageTexture.create_from_image(img)


## A ball of water (128 px, coloured, alpha by Fresnel): nearly clear in the middle, thick at the rim, a foam rim lit
## from the top-left, a deeper lower-right inside, the light focused through it as a bright patch at the bottom-right
## and a thin dark outer edge. The specular highlight is drawn on top of it (it moves).
static func _make_bubble() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / 64.0 - 1.0
			var v := (y + 0.5) / 64.0 - 1.0
			var r := sqrt(u * u + v * v)
			var aa := clampf((1.0 - r) * 64.0 + 0.5, 0.0, 1.0)
			if aa <= 0.0:
				img.set_pixel(x, y, Color(WATER, 0.0))
				continue
			var a := 0.08 + 0.42 * pow(r, 3.0)
			var col := WATER.lerp(FOAM, 0.12)
			var shade := clampf(u * 0.5 + v * 0.7, 0.0, 1.0) * _smooth(0.45, 0.95, r)
			col = col.lerp(DEEP, shade * 0.75)
			a += shade * 0.22
			var caus := pow(clampf(1.0 - Vector2(u - 0.28, v - 0.42).length() / 0.34, 0.0, 1.0), 2.0)
			col = col.lerp(FOAM, caus * 0.8)
			a += caus * 0.3
			var lit := clampf(0.6 - (u * 0.6 + v * 0.8) * 0.5, 0.25, 1.0)
			var rim := _smooth(0.83, 0.92, r) * (1.0 - _smooth(0.955, 0.99, r))
			col = col.lerp(FOAM.lerp(Color.WHITE, 0.4), rim * lit)
			a = maxf(a, rim * (0.5 + 0.5 * lit))
			var outer := _smooth(0.95, 0.985, r)
			col = col.lerp(ABYSS, outer * 0.85)
			a = maxf(a, outer * 0.75)
			img.set_pixel(x, y, Color(col, clampf(a, 0.0, 1.0) * aa))
	return ImageTexture.create_from_image(img)


## A wet mark (64 px, coloured, round: squashed when drawn): darkened wet ground with a lumpy edge, a 1.5 px bright
## wet rim and a glint. It dries by fading.
static func _make_wet(sd: int) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + sd
	var blobs: Array[Vector3] = []
	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.13)
		blobs.append(Vector3(cos(a) * r, sin(a) * r, rng.randf_range(0.2, 0.3)))
	for i in rng.randi_range(3, 5):
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.32, 0.42)
		blobs.append(Vector3(cos(a) * r, sin(a) * r, rng.randf_range(0.04, 0.075)))
	var core := Color(0.03, 0.14, 0.17)
	var rim := Color(0.55, 0.93, 0.98)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n - 0.5
			var v := (y + 0.5) / n - 0.5
			var best := -9.0
			for b in blobs:
				best = maxf(best, (b.z - Vector2(u - b.x, v - b.y).length()) * n)
			var a2 := clampf(best + 0.5, 0.0, 1.0)
			if a2 <= 0.0:
				img.set_pixel(x, y, Color(rim, 0.0))
				continue
			var c := core
			var al := 0.72
			if best < 1.6:
				c = rim
				al = 0.8
			var gl := Vector2(u + 0.1, v + 0.12).length() * n
			if gl < 2.4:
				c = c.lerp(Color.WHITE, clampf(2.4 - gl, 0.0, 1.0))
				al = maxf(al, 0.8)
			img.set_pixel(x, y, Color(c, al * a2))
	return ImageTexture.create_from_image(img)


## Caustics (128 px, seamless, white, alpha only): the bright web light makes through moving water.
static func _make_caustic() -> Texture2D:
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	fn.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	fn.frequency = 0.05
	fn.seed = 5
	var src := fn.get_seamless_image(128, 128)
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var line := clampf(1.0 - src.get_pixel(x, y).r * 3.4, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, line * line))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ shapes ---

static func quad(n: CanvasItem, a: Vector2, b: Vector2, c: Vector2, e: Vector2, ca: Color, cb: Color, cc: Color, ce: Color) -> void:
	n.draw_primitive(PackedVector2Array([a, b, c, e]), PackedColorArray([ca, cb, cc, ce]), PackedVector2Array())


static func tri(n: CanvasItem, a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	n.draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([ca, cb, cc]), PackedVector2Array())


## A soft line `w0` wide and coloured `c0` at `a`, `w1` / `c1` at `b`: brightest along its middle, clear at its sides.
static func streak(n: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var s := (b - a).normalized().orthogonal()
	var e0 := Color(c0, 0.0)
	var e1 := Color(c1, 0.0)
	quad(n, a, b, b + s * w1 * 0.5, a + s * w0 * 0.5, c0, c1, e1, e0)
	quad(n, a, b, b - s * w1 * 0.5, a - s * w0 * 0.5, c0, c1, e1, e0)


## A tapered solid tongue from `a` (`w` wide) to a point at `b`: a jet of water, a spike of a crown.
static func tongue(n: CanvasItem, a: Vector2, b: Vector2, w: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.25:
		return
	var s := (b - a).normalized().orthogonal() * w * 0.5
	var m := a.lerp(b, 0.35)
	var cm := c0.lerp(c1, 0.35)
	n.draw_primitive(PackedVector2Array([a - s, m - s * 0.85, m + s * 0.85, a + s]), PackedColorArray([c0, cm, cm, c0]), PackedVector2Array())
	n.draw_primitive(PackedVector2Array([m - s * 0.85, b, m + s * 0.85]), PackedColorArray([cm, c1, cm]), PackedVector2Array())


## A needle: brightest and widest at `c`, fading out `half` away on both sides along `v`.
static func needle(n: CanvasItem, c: Vector2, v: Vector2, half: float, width: float, col: Color) -> void:
	var clear := Color(col, 0.0)
	streak(n, c, c + v * half, width, 0.0, col, clear)
	streak(n, c, c - v * half, width, 0.0, col, clear)


## A texture on an oriented quad in ONE draw command (no transform state): centre `c`, half-axes `ax` (texture x)
## and `ay` (texture y).
static func tquad(n: CanvasItem, t: Texture2D, c: Vector2, ax: Vector2, ay: Vector2, col: Color) -> void:
	n.draw_primitive(PackedVector2Array([c - ax - ay, c + ax - ay, c + ax + ay, c - ax + ay]), PackedColorArray([col, col, col, col]),
		_UV4, t)


static var _UV4 := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])


## A star of light (the flare texture), `rx` across, turned `rot`.
static func star(n: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, rot := 0.0) -> void:
	if rx < 0.5 or col.a <= 0.003:
		return
	var x := Vector2.from_angle(rot)
	tquad(n, tex("flare"), c, x * rx, x.orthogonal() * ry, col)


## A soft round glow.
static func soft(n: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r < 0.5 or col.a <= 0.003:
		return
	n.draw_texture_rect(tex("glow"), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


## A texture centred on `c`, `size` big, turned `rot`.
static func tex_at(n: CanvasItem, t: Texture2D, c: Vector2, size: Vector2, col: Color, rot := 0.0) -> void:
	if col.a <= 0.003 or size.x < 0.5:
		return
	if rot == 0.0:
		n.draw_texture_rect(t, Rect2(c - size * 0.5, size), false, col)
		return
	var x := Vector2.from_angle(rot)
	tquad(n, t, c, x * size.x * 0.5, x.orthogonal() * size.y * 0.5, col)


## A ring lying on the ground (or, with `squash` 1, a plain one): part of it with `from` / `to`.
static func oval(n: CanvasItem, c: Vector2, r: float, col: Color, width: float, squash := GSQ, from := 0.0, to := TAU) -> void:
	if r <= 0.5 or col.a <= 0.003:
		return
	n.draw_set_transform(c, 0.0, Vector2(1.0, squash))
	n.draw_arc(Vector2.ZERO, r, from, to, clampi(int(r * 0.45) + 12, 12, 72), col, width, true)
	n.draw_set_transform(Vector2.ZERO)


## A filled disc lying on the ground.
static func disc(n: CanvasItem, c: Vector2, r: float, col: Color, squash := GSQ) -> void:
	if r <= 0.5 or col.a <= 0.003:
		return
	n.draw_set_transform(c, 0.0, Vector2(1.0, squash))
	dot(n, Vector2.ZERO, r, col)
	n.draw_set_transform(Vector2.ZERO)


## A soft ground shadow / pool (the glow texture squashed).
static func pool(n: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, rot := 0.0) -> void:
	if rx < 0.5 or col.a <= 0.003:
		return
	if rot == 0.0:
		n.draw_texture_rect(tex("glow"), Rect2(c.x - rx, c.y - ry, rx * 2.0, ry * 2.0), false, col)
		return
	var x := Vector2.from_angle(rot)
	tquad(n, tex("glow"), c, x * rx, x.orthogonal() * ry, col)


## A ribbon through `pts`: `half[i]` wide to each side and coloured `cols[i]` at point i. One draw call; the index
## arrays are cached by size. `soft_edge` fades it out toward its sides (light); without it the ribbon has a body.
static var _rib_idx := {}


## Two ribbons along the same spine in ONE draw command: the wider `half_o` in `cols_o` (the dark edge) under the
## narrower `half_i` in `cols_i` (the body). The sides are worked out once.
static func ribbon_pair(n: CanvasItem, pts: PackedVector2Array, half_o: PackedFloat32Array, cols_o: PackedColorArray, half_i: PackedFloat32Array, cols_i: PackedColorArray) -> void:
	var count := pts.size()
	if count < 2:
		return
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	verts.resize(count * 4)
	colors.resize(count * 4)
	for i in count:
		var along := pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
		var side := along.orthogonal().normalized() if along.length_squared() > 0.0001 else Vector2.UP
		var o := i * 2
		var o2 := count * 2 + i * 2
		verts[o] = pts[i] + side * half_o[i]
		verts[o + 1] = pts[i] - side * half_o[i]
		verts[o2] = pts[i] + side * half_i[i]
		verts[o2 + 1] = pts[i] - side * half_i[i]
		colors[o] = cols_o[i]
		colors[o + 1] = cols_o[i]
		colors[o2] = cols_i[i]
		colors[o2 + 1] = cols_i[i]
	var key := -count
	var idx: PackedInt32Array = _rib_idx.get(key, PackedInt32Array())
	if idx.is_empty():
		for part in 2:
			for i in count - 1:
				var a := part * count * 2 + i * 2
				idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
		_rib_idx[key] = idx
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, verts, colors)


## Batching: between batch_begin() and batch_end(n), lobe() adds its edge, body and crest to ONE triangle array and
## its foam tips to a list of dots drawn after it - a crown of tongues is 2 draw calls instead of ~3 per tongue.
static var _batch := false
static var _bv := PackedVector2Array()
static var _bc := PackedColorArray()
static var _bi := PackedInt32Array()
static var _bdots: Array = []


static func batch_begin() -> void:
	if _batch:
		return
	_batch = true
	_bv.clear()
	_bc.clear()
	_bi.clear()
	_bdots.clear()


static func batch_end(n: CanvasItem) -> void:
	if not _batch:
		return
	_batch = false
	if not _bi.is_empty():
		RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), _bi, _bv, _bc)
	for d in _bdots:
		dot(n, d[0], d[1], d[2])
	_bdots.clear()


static func _strip_add(pts: PackedVector2Array, half: PackedFloat32Array, cols: PackedColorArray) -> void:
	var count := pts.size()
	var base := _bv.size()
	for i in count:
		var along := pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
		var side := along.orthogonal().normalized() if along.length_squared() > 0.0001 else Vector2.UP
		_bv.append(pts[i] + side * half[i])
		_bv.append(pts[i] - side * half[i])
		_bc.append(cols[i])
		_bc.append(cols[i])
	for i in count - 1:
		var a := base + i * 2
		_bi.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))


static func ribbon(n: CanvasItem, pts: PackedVector2Array, half: PackedFloat32Array, cols: PackedColorArray, soft_edge := false) -> void:
	var count := pts.size()
	if count < 2 or half.size() < count or cols.size() < count:
		return
	var per := 3 if soft_edge else 2
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	verts.resize(count * per)
	colors.resize(count * per)
	for i in count:
		var along := pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
		var side := along.orthogonal().normalized() if along.length_squared() > 0.0001 else Vector2.UP
		var o := i * per
		verts[o] = pts[i] + side * half[i]
		verts[o + 1] = pts[i] - side * half[i]
		var cc := Color(cols[i], 0.0) if soft_edge else cols[i]
		colors[o] = cc
		colors[o + 1] = cc
		if soft_edge:
			verts[o + 2] = pts[i]
			colors[o + 2] = cols[i]
	var key := count * 2 + (1 if soft_edge else 0)
	var idx: PackedInt32Array = _rib_idx.get(key, PackedInt32Array())
	if idx.is_empty():
		for i in count - 1:
			var a := i * per
			var b := a + per
			if soft_edge:
				idx.append_array([a, a + 2, b, a + 2, b + 2, b, a + 2, a + 1, b + 2, a + 1, b + 1, b + 2])
			else:
				idx.append_array([a, a + 1, b, a + 1, b + 1, b])
		_rib_idx[key] = idx
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, verts, colors)


## A stream of water through `pts` (`half` wide) with value structure: a dark ABYSS edge, a deep-water body (darker
## than grass), a lit water band on its upper side and a thin foam crest. `a` fades it all. The look of every stream
## of hers (trails, Guardian, Critical Flow, spirals, the mark water).
static func stream(n: CanvasItem, pts: PackedVector2Array, half: PackedFloat32Array, a: PackedFloat32Array, body := WATER, foam := FOAM) -> void:
	var count := pts.size()
	if count < 2:
		return
	var h2 := PackedFloat32Array()
	var cols := PackedColorArray()
	h2.resize(count)
	cols.resize(count)
	for i in count:
		h2[i] = half[i] + 1.3
		cols[i] = Color(ABYSS, 0.75 * a[i])
	ribbon(n, pts, h2, cols)
	for i in count:
		h2[i] = half[i]
		cols[i] = Color(DARKW, 0.92 * a[i])
	ribbon(n, pts, h2, cols)
	var lit := PackedVector2Array()
	lit.resize(count)
	var sides := PackedVector2Array()
	sides.resize(count)
	for i in count:
		var along := pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
		var side := along.orthogonal().normalized() if along.length_squared() > 0.0001 else Vector2.UP
		if side.y > 0.0:
			side = -side
		sides[i] = side
		lit[i] = pts[i] + side * half[i] * 0.45
		h2[i] = maxf(half[i] * 0.42, 0.5)
		cols[i] = Color(body, 0.85 * a[i])
	ribbon(n, lit, h2, cols)
	for i in count:
		lit[i] = pts[i] + sides[i] * half[i] * 0.8
		h2[i] = maxf(half[i] * 0.16, 0.45)
		cols[i] = Color(foam, 0.9 * a[i])
	ribbon(n, lit, h2, cols)


## A sheet between two rails of points (`a[i]` to `b[i]`), coloured `cols[i]` across rung i. One draw call.
static func strip(n: CanvasItem, a: PackedVector2Array, b: PackedVector2Array, cols: PackedColorArray) -> void:
	var count := a.size()
	if count < 2 or b.size() < count or cols.size() < count:
		return
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	verts.resize(count * 2)
	colors.resize(count * 2)
	for i in count:
		verts[i * 2] = a[i]
		verts[i * 2 + 1] = b[i]
		colors[i * 2] = cols[i]
		colors[i * 2 + 1] = cols[i]
	var idx: PackedInt32Array = _rib_idx.get(count * 2, PackedInt32Array())
	if idx.is_empty():
		for i in count - 1:
			var k := i * 2
			idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
		_rib_idx[count * 2] = idx
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, verts, colors)


## A splash crown standing on the ground around `c`: `teeth` rounded tongues of water (`lobe`) `h` tall leaning out
## of a ring of radius `r` and falling outward, a thin dark sheet of water joining their feet. The far half first and
## fainter. No points: every tongue ends in a round foam head.
static func crown(n: CanvasItem, c: Vector2, r: float, h: float, a: float, teeth: int, phase: float, body := WATER, tip := FOAM,
		squash := GSQ) -> void:
	if a <= 0.01 or h < 1.0 or r < 0.5:
		return
	var w := clampf(r * TAU / teeth * 0.6, 3.0, 20.0)
	for pass_i in 2:
		var near := pass_i == 1
		var k := 1.0 if near else 0.65
		var ra := PackedVector2Array()
		var rb := PackedVector2Array()
		var rc := PackedColorArray()
		for j in 9:
			var ang := (0.0 if near else PI) + PI * j / 8.0
			var at := c + Vector2(cos(ang) * r, sin(ang) * r * squash)
			ra.append(at)
			rb.append(at + Vector2(cos(ang) * r * 0.15, -h * 0.3))
			rc.append(Color(DARKW, 0.55 * a * k))
		strip(n, ra, rb, rc)
		batch_begin()
		for i in teeth:
			var ang := phase + i * TAU / teeth
			var s := sin(ang)
			if (s > 0.0) != near:
				continue
			var base := c + Vector2(cos(ang) * r, s * r * squash)
			var hh := h * (0.72 + 0.28 * sin(ang * 3.0 + phase * 5.0))
			var top := base + Vector2(cos(ang) * (r * 0.3 + hh * 0.45), s * (r * 0.3 + hh * 0.45) * squash - hh)
			lobe(n, base, top, w, a * k)
		batch_end(n)


## A tongue of water from `a` toward `b` (`w` wide at its foot) - never a rod with a ball: it CURVES (an arc that
## bends 25-50 degrees, its way and amount from `seed`), its length and lean vary +-25 %, it tapers unevenly, and it
## ends in a torn crest: two or three foam sub-lobes and a droplet breaking off. A dark edge, a deep body lit toward
## the crest, a foam line on its upper side. `seed` < 0: taken from where it stands (stable while it lives, different
## for every tongue). Colours: Overdrive passes its own.
static func lobe(n: CanvasItem, a: Vector2, b: Vector2, w: float, al: float, body := DARKW, lit := WATER, crest := FOAM, dark := ABYSS, seed := -1.0) -> void:
	if al <= 0.01 or a.distance_squared_to(b) < 0.25:
		return
	var h := seed if seed >= 0.0 else fposmod(a.x * 0.0173 + a.y * 0.0291 + b.x * 0.0011, 1.0)
	var h2 := fposmod(h * 7.31 + 0.27, 1.0)
	var h3 := fposmod(h * 13.7 + 0.61, 1.0)
	var d := (b - a).rotated((h2 - 0.5) * 0.45) * (0.78 + 0.44 * h3)
	var length := d.length()
	var dir := d / length
	var side := dir.orthogonal()
	if side.y > 0.0:
		side = -side
	var bend := (0.13 + 0.08 * h) * length * (1.0 if h2 > 0.35 else -1.0)
	var pts := PackedVector2Array()
	var half := PackedFloat32Array()
	var edge := PackedFloat32Array()
	var cb := PackedColorArray()
	var ce := PackedColorArray()
	pts.resize(6)
	half.resize(6)
	edge.resize(6)
	cb.resize(6)
	ce.resize(6)
	for j in 6:
		var f := j / 5.0
		pts[j] = a + d * f + side * bend * 4.0 * f * (1.0 - f) * (0.7 + 0.6 * f)
		var hw := w * 0.5 * pow(1.0 - f * 0.82, 0.8) * (1.0 + 0.22 * sin(f * 7.0 + h * 20.0))
		half[j] = hw
		edge[j] = hw + 1.3
		cb[j] = Color(body.lerp(lit, f * 0.7), 0.95 * al)
		ce[j] = Color(dark, 0.7 * al)
	var crest_line := PackedVector2Array()
	for j in range(2, 6):
		crest_line.append(pts[j] + side * half[j] * 0.55)
	var cw := maxf(w * 0.16, 1.2)
	var tip := pts[5]
	var tdir := (pts[5] - pts[4]).normalized()
	var r := maxf(w * 0.22, 1.2)
	var d1 := [tip + tdir.orthogonal() * r * 0.9, r, Color(crest, 0.95 * al)]
	var d2 := [tip - tdir.orthogonal() * r * 0.7 + tdir * r * 0.4, r * 0.75, Color(lit.lerp(crest, 0.6), 0.95 * al)]
	var d3 := [tip + tdir * (r * 2.2 + w * 0.3 * h), r * 0.6, Color(crest, 0.9 * al)]
	if _batch:
		_strip_add(pts, edge, ce)
		_strip_add(pts, half, cb)
		var cc := Color(crest, 0.85 * al)
		_strip_add(crest_line, PackedFloat32Array([cw * 0.5, cw * 0.5, cw * 0.5, cw * 0.5]), PackedColorArray([cc, cc, cc, cc]))
		_bdots.append(d1)
		_bdots.append(d2)
		if h3 > 0.35:
			_bdots.append(d3)
		return
	ribbon_pair(n, pts, edge, ce, half, cb)
	n.draw_polyline(crest_line, Color(crest, 0.85 * al), cw)
	# the torn crest: sub-lobes splitting off the tip, a droplet breaking away
	dot(n, d1[0], d1[1], d1[2])
	dot(n, d2[0], d2[1], d2[2])
	if h3 > 0.35:
		dot(n, d3[0], d3[1], d3[2])


## A spout of water standing on `base`: `h` tall, `wide` half-width at its foot, bending as it rises (`lean` + a
## curl from `phase`), tapering unevenly, edges wobbling frame to frame, a dark edge, a deep body lit toward the top
## and a TORN crest - sheets of water falling off to both sides and a droplet, not a ball.
static func jet(n: CanvasItem, base: Vector2, h: float, wide: float, lean: float, a: float, phase: float, clock: float,
		dark := ABYSS, body := DARKW, lit := WATER, head := FOAM) -> void:
	if h < 3.0 or a <= 0.01:
		return
	var curl := (fposmod(phase * 3.7, 1.0) - 0.5) * 0.9
	var pts := PackedVector2Array()
	var half := PackedFloat32Array()
	var edge := PackedFloat32Array()
	var cols := PackedColorArray()
	var dk := PackedColorArray()
	for j in 6:
		var f := j / 5.0
		pts.append(base + Vector2(lean * h * f * f + curl * h * 0.35 * sin(PI * f) + sin(clock * 11.0 + f * 5.0 + phase * 9.0) * wide * 0.15 * f, -h * f))
		var hw := wide * (1.3 - 0.75 * f + 0.15 * sin(clock * 9.0 + f * 7.0 + phase * 4.0))
		half.append(hw)
		edge.append(hw + 2.0)
		cols.append(Color(body.lerp(lit, f * 0.8), 0.95 * a))
		dk.append(Color(dark, 0.7 * a))
	ribbon_pair(n, pts, edge, dk, half, cols)
	var top := pts[5]
	var tdir := (pts[5] - pts[4]).normalized()
	lobe(n, top - tdir * wide * 0.3, top + Vector2(-wide * 1.3, wide * 0.8), wide * 0.8, a, body, lit, head, dark, fposmod(phase * 5.1, 1.0))
	lobe(n, top - tdir * wide * 0.3, top + Vector2(wide * 1.2, wide * 1.0), wide * 0.7, a, body, lit, head, dark, fposmod(phase * 8.3 + 0.4, 1.0))
	dot(n, top + tdir * wide * 0.4, wide * 0.42, Color(head, 0.9 * a))


## Riptide's eruption column at `base`: `h` tall (peak ~240), `wide` half-width (~34). Volume: it tapers (base 1.3x
## the neck) with left and right edges that wobble 2-4 wu independently every frame, a translucent deep body, a lit
## band up its left side with a bright crest line, a thin darker core; the head mushrooms out and collapses as it
## falls back (`fall` 0-1): a flattening foam cap shedding curved sheets of water outward and down. No sphere.
static func geyser(n: CanvasItem, base: Vector2, h: float, wide: float, a: float, phase: float, clock: float, fall: float, heads := 6) -> void:
	if h < 4.0 or a <= 0.01:
		return
	var lr := PackedVector2Array()
	var rr := PackedVector2Array()
	var band := PackedVector2Array()
	var mid := PackedVector2Array()
	var edge_l := PackedVector2Array()
	var edge_r := PackedVector2Array()
	var cols := PackedColorArray()
	var dk := PackedColorArray()
	var lit := PackedColorArray()
	var sway := sin(clock * 3.1 + phase * 6.0) * wide * 0.25
	for j in 8:
		var f := j / 7.0
		var cx := base.x + sway * f * f + sin(clock * 7.0 + f * 4.0 + phase * 6.0) * wide * 0.12 * f
		var hw := wide * (1.3 - 0.6 * sin(PI * 0.5 * minf(f / 0.55, 1.0)) + 0.35 * maxf(f - 0.55, 0.0))
		var wl := sin(clock * 23.0 + f * 11.0 + phase * 3.0) * 3.0
		var wr := sin(clock * 19.0 + f * 13.0 + phase * 5.0) * 3.0
		var y := base.y - h * f
		lr.append(Vector2(cx - hw - wl, y))
		rr.append(Vector2(cx + hw + wr, y))
		edge_l.append(Vector2(cx - hw - wl - 2.5, y))
		edge_r.append(Vector2(cx + hw + wr + 2.5, y))
		band.append(Vector2(cx - hw * 0.15, y))
		mid.append(Vector2(cx + hw * 0.2, y))
		cols.append(Color(DARKW.lerp(WATER, 0.38 + 0.45 * f), (0.7 + 0.2 * f) * a))
		dk.append(Color(ABYSS, 0.5 * a))
		lit.append(Color(WATER.lerp(FOAM, 0.5 + 0.4 * f), (0.6 + 0.25 * f) * a))
	strip(n, edge_l, edge_r, dk)
	strip(n, lr, rr, cols)
	strip(n, lr, band, lit)
	n.draw_polyline(mid, Color(ABYSS, 0.28 * a), maxf(wide * 0.12, 1.5))
	var crest := PackedVector2Array()
	for j in 8:
		crest.append(lr[j].lerp(band[j], 0.25))
	n.draw_polyline(crest, Color(FOAM, 0.95 * a), maxf(wide * 0.16, 2.0))
	# the head: a cap that spreads and flattens as it falls, sheets peeling off it
	var top := (lr[7] + rr[7]) * 0.5
	var cap := wide * (1.0 + 1.1 * fall)
	var flat := 1.0 - 0.55 * fall
	batch_begin()
	for j in heads:
		var e := (j - (heads - 1) * 0.5) / ((heads - 1) * 0.5)
		var from := top + Vector2(e * cap * 0.65, cap * 0.1 * flat)
		var to := from + Vector2(e * cap * (0.5 + 0.6 * fall), cap * (0.3 + 0.9 * fall) * (0.7 + 0.3 * absf(e)))
		lobe(n, from, to, wide * (0.55 - 0.1 * absf(e)), a * (1.0 - 0.3 * fall), WATER, WATER.lerp(FOAM, 0.5), FOAM, DARKW, fposmod(phase * 3.3 + j * 0.37, 1.0))
	batch_end(n)
	tex_at(n, tex("puff"), top + Vector2(-cap * 0.3, -cap * 0.25 * flat), Vector2(cap * 1.5, cap * 1.1 * flat), Color(FOAM, 0.95 * a))
	tex_at(n, tex("puff2"), top + Vector2(cap * 0.35, -cap * 0.15 * flat), Vector2(cap * 1.3, cap * 0.9 * flat), Color(FOAM, 0.85 * a))
	tex_at(n, tex("puff"), top + Vector2(cap * 0.05, cap * 0.05), Vector2(cap * 1.8, cap * 0.7 * flat), Color(WATER.lerp(FOAM, 0.5), 0.8 * a))


## A ball of water of radius `r` at `c`: the bubble texture, an inner swirl, a specular highlight that drifts round its
## top-left (`clock`). `lit`: its glow and the hot part of the highlight.
static func ball(n: CanvasItem, c: Vector2, r: float, clock: float, a: float, lit: bool) -> void:
	if r <= 1.0 or a <= 0.0:
		return
	var hl := -2.25 + 0.4 * sin(clock * 1.3)
	if lit:
		soft(n, c, r * 1.8, Color(WATER, 0.22 * a))
		n.draw_arc(c, r * 0.74, hl - 0.45, hl + 0.45, 10, Color(1.0, 1.0, 1.0, 0.55 * a), maxf(r * 0.1, 1.5), true)
		return
	n.draw_arc(c, r + 0.5, 0.0, TAU, 28, Color(ABYSS, 0.7 * a), maxf(r * 0.1, 2.2))
	n.draw_arc(c, r * 0.8, 0.35, 2.6, 14, Color(ABYSS, 0.35 * a), maxf(r * 0.2, 2.0))
	n.draw_texture_rect(tex("bubble"), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 1.0, 1.0, a))
	n.draw_arc(c, r * 0.56, clock * 1.7, clock * 1.7 + 1.9, 12, Color(FOAM, 0.32 * a), maxf(r * 0.05, 1.1), true)
	n.draw_arc(c, r * 0.36, -clock * 2.3, -clock * 2.3 + 1.6, 10, Color(FOAM, 0.26 * a), maxf(r * 0.045, 1.0), true)
	n.draw_arc(c, r * 0.74, hl - 0.4, hl + 0.4, 10, Color(1.0, 1.0, 1.0, 0.9 * a), maxf(r * 0.1, 1.6), true)
	dot(n, c + Vector2.from_angle(hl + 0.75) * r * 0.62, maxf(r * 0.07, 1.0), Color(1.0, 1.0, 1.0, 0.85 * a))


## One drop of water at `at` flying along `vel`: the drop texture turned along its flight and stretched by its speed
## (one draw command).
static func drop(n: CanvasItem, at: Vector2, vel: Vector2, s: float, col: Color) -> void:
	var sp := vel.length()
	var dn := vel / sp if sp > 1.0 else Vector2.DOWN
	var stretch := 1.0 + minf(sp / 650.0, 1.3)
	# the texture's head is at 2/3 of its height: centre the quad half a size behind the head along the flight
	var ay := dn * s * 1.5 * stretch
	tquad(n, tex("drop"), at - dn * s * 0.5 * stretch, dn.orthogonal() * s, ay, col)


## Merulina as a glyph: a tiny board, `half` long from its middle, pointing along `ang`.
static func board_glyph(n: CanvasItem, c: Vector2, half: float, col: Color, a: float, ang := 0.0) -> void:
	var x := Vector2.from_angle(ang) * half
	var y := x.orthogonal()
	var fill := Color(col, a)
	var edge := Color(col.darkened(0.35), a)
	quad(n, c + x, c + x * 0.25 - y * 0.42, c - x - y * 0.34, c - x * 0.7, fill, fill, edge, edge)
	quad(n, c + x, c + x * 0.25 + y * 0.42, c - x + y * 0.34, c - x * 0.7, fill, fill, edge, edge)
	dot(n, c + x * 0.1, maxf(half * 0.2, 1.0), Color(1.0, 1.0, 1.0, 0.9 * a))


## Small text with a dark outline. `width` > 0 centres it in that width starting at `at`.
static func label(n: CanvasItem, at: Vector2, s: String, size: int, col: Color, width := 0.0, outline := 3) -> void:
	var font := ThemeDB.fallback_font
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	var wd := width if width > 0.0 else -1.0
	if outline > 0:
		n.draw_string_outline(font, at, s, align, wd, size, outline, Color(0.0, 0.02, 0.04, 0.85 * col.a))
	n.draw_string(font, at, s, align, wd, size, col)


static func ease_out(f: float) -> float:
	var x := clampf(f, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x)


# ------------------------------------------------------------- projectiles ---

## Her projectiles, turned along the flight (+x is ahead), in two passes: `lit` false lays the body and a dark edge
## (it reads on bright ground), `lit` true the light. No trail reaches back past the muzzle.
##   "shot"  a compressed ball of water squeezed long by its speed, a bow-wave of foam, a wavering wet trail and a few
##           shed drops; a bright core (>= 4 wu) and a dark edge; >= 40 wu long with its trail
##   "toxo" and "rico"  Overdrive bullets: narrow, straight tracers with a pointed white core
static func draw_shot(p: Projectile, n: Node2D, lit: bool, kind: String) -> void:
	if off or mute.has("shot"):
		return
	var t0 := Time.get_ticks_usec() if profile else 0
	_draw_shot(p, n, lit, kind)
	if profile:
		_prof("shot", t0)


static func _draw_shot(p: Projectile, n: Node2D, lit: bool, kind: String) -> void:
	if n.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var r := maxf(p.radius, 5.0)
	var flown := p.global_position.distance_to(p.origin)
	var clock := Time.get_ticks_msec() * 0.001 + p.net_id * 0.37
	# shots are world-sized (reviewer P1-V7): at most 1.15x on the bigger sheets
	var sk := 1.0     # shots are world-sized whatever her sprite (reviewer P1-V7)
	if kind == "shot":
		var br := maxf(r * 1.25, 8.0) * sk
		var tl := minf(70.0 * sk + br * 3.0, flown)
		if not lit:
			if tl > 4.0:
				var pts := PackedVector2Array()
				var half := PackedFloat32Array()
				var al := PackedFloat32Array()
				for i in 8:
					var f := i / 7.0
					pts.append(Vector2(-br * 0.4 - tl * f, sin(clock * 34.0 + f * 5.0) * 2.6 * f * sk))
					half.append(br * 0.6 * (1.0 - f) + 0.5)
					al.append(0.85 * (1.0 - f))
				stream(n, pts, half, al)
				for i in 3:
					var f := 0.45 + 0.2 * i
					if tl * f > br:
						drop(n, Vector2(-tl * f - br * 0.5, cos(clock * 31.0 + i * 2.1) * 4.0 * sk), Vector2(-250.0, 0.0), (1.7 - 0.3 * i) * sk, Color.WHITE)
			n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.45, 0.82))
			dot(n, Vector2.ZERO, br * 1.2, Color(ABYSS, 0.9))
			dot(n, Vector2.ZERO, br, DARKW)
			dot(n, Vector2(br * 0.12, -br * 0.22), br * 0.62, WATER)
			n.draw_arc(Vector2(br * 0.05, 0.0), br * 0.9, -1.0, 0.6, 10, FOAM, maxf(1.6 * sk, br * 0.16))
			dot(n, Vector2(br * 0.3, -br * 0.38), br * 0.2, Color(1.0, 1.0, 1.0, 0.95))
			n.draw_set_transform(Vector2.ZERO)
			return
		soft(n, Vector2(-br * 0.2, 0), br * 1.7, Color(WATER, 0.3))
		if tl > 4.0:
			streak(n, Vector2(-tl * 0.45, -br * 0.25), Vector2(br * 0.2, -br * 0.2), 0.0, br * 0.5, Color(FOAM, 0.0), Color(FOAM, 0.6))
		n.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.45, 0.82))
		dot(n, Vector2(br * 0.15, -br * 0.15), br * 0.36, Color(1.0, 1.0, 1.0, 0.85))
		n.draw_set_transform(Vector2.ZERO)
		return
	_draw_bullet(n, Vector2.ZERO, Vector2.RIGHT, flown, lit, 1.0)


static func _draw_bullet(n: CanvasItem, tip: Vector2, dir: Vector2, length: float, lit: bool, alpha: float) -> void:
	var tail := tip - dir * minf(length, 165.0)
	var head := tip - dir * minf(length, 24.0)
	if not lit:
		streak(n, tail, tip, 0.0, 5.0, Color(BURNT, 0.0), Color(BURNT, alpha))
		tongue(n, head, tip, 3.5, Color(TOXO, alpha), Color(HOT, alpha))
		return
	streak(n, tail, tip, 0.0, 3.5, Color(TOXO, 0.0), Color(TOXO, 0.85 * alpha))
	tongue(n, head, tip, 1.8, Color(HOT, alpha), Color(Color.WHITE, alpha))


# --------------------------------------------------------------- Sea Snares ---

## Sea Snares' bubble: a clearly translucent ball of water (refraction body, bright rim, a highlight that drifts, an
## inner swirl) over its shadow. Launched it is squeezed long by its speed and sheds small bubbles behind a wet
## streak; hovering it bobs and pulses inside the circle it watches (the wait left on it, ripples running in, the
## seconds); homing it leans into its flight and leaves a tight spiral of two streams, brackets on its enemy. The
## watched circle and the brackets are the engine's enemy-warning red on the other team's screens.
static func draw_bubble(b: Node2D, n: Node2D, lit: bool) -> void:
	if off or mute.has("bubble"):
		return
	var t0 := Time.get_ticks_usec() if profile else 0
	_draw_bubble(b, n, lit)
	if profile:
		_prof("bubble", t0)


static func _draw_bubble(b: Node2D, n: Node2D, lit: bool) -> void:
	var bubble := b as YareliBubble
	if bubble == null:
		return
	if n.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var wld: World = bubble.world
	var L := layer(wld)
	if not _in_sight(wld, bubble.team, bubble.global_position):
		return
	var enemy: bool = wld != null and bubble.team != wld.local_team
	var tint := Fx.ENEMY_WARN if enemy else WATER
	var r := maxf(bubble.radius, 8.0)
	var life := bubble.life
	var speed := bubble.vel.length()
	var dir := bubble.vel / speed if speed > 1.0 else Vector2.RIGHT
	var phase := bubble.phase
	var stretch := 0.0
	var wob := 0.03 * sin(life * 21.0)
	var bob := Vector2.ZERO
	var pulse := 1.0
	if phase == "hover":
		bob = Vector2(0, sin(life * 3.2) * 3.0)
		wob = 0.06 * sin(life * 9.0)
		pulse = 1.0 + 0.05 * sin(life * 6.0)
	elif phase == "launch":
		stretch = clampf(speed / maxf(bubble.launch_speed, 1.0), 0.0, 1.0) * 0.5
	else:
		stretch = clampf(speed / maxf(bubble.chase_speed, 1.0), 0.0, 1.0) * 0.38
	var trail := PackedVector2Array()
	if L != null:
		var id := bubble.get_instance_id()
		var rec = L.trails.get(id)
		if rec == null:
			rec = [PackedVector2Array(), L.clock]
			L.trails[id] = rec
		trail = rec[0]
		if not lit:
			if trail.is_empty() or trail[trail.size() - 1].distance_to(bubble.global_position) > 7.0:
				trail.append(bubble.global_position)
				if trail.size() > 14:
					trail.remove_at(0)
			rec[0] = trail
			rec[1] = L.clock
	if not lit:
		pool(n, Vector2(0, r * 1.6), r * 1.1, r * 1.1 * 0.45, Color(0.0, 0.03, 0.05, 0.5))
	if phase == "hover":
		var left := clampf(1.0 - bubble.phase_t / maxf(bubble.hover_time, 0.01), 0.0, 1.0)
		var watch := bubble.detect
		if lit:
			n.draw_arc(Vector2.ZERO, watch, -PI * 0.5, -PI * 0.5 + TAU * left, 96, Color(tint, 0.35), 3.5, true)
		else:
			dot(n, Vector2.ZERO, watch, Color(ABYSS, 0.1))
			n.draw_arc(Vector2.ZERO, watch, 0.0, TAU, 64, Color(INK, 0.6), 5.5)
			n.draw_arc(Vector2.ZERO, watch, 0.0, TAU, 64, Color(tint, 0.35), 1.5)
			n.draw_arc(Vector2.ZERO, watch, -PI * 0.5, -PI * 0.5 + TAU * left, 64, Color(tint.lerp(FOAM, 0.35), 0.9), 2.5)
			for i in 12:
				var v := Vector2.from_angle(i * TAU / 12.0 + life * 0.4)
				n.draw_line(v * (watch - 10.0), v * watch, Color(INK, 0.6), 4.5)
				n.draw_line(v * (watch - 9.0), v * (watch - 1.0), Color(tint.lerp(FOAM, 0.35), 0.75), 2.0)
			for i in 2:
				var f := fposmod(life * 0.8 + i * 0.5, 1.0)
				n.draw_arc(Vector2.ZERO, lerpf(watch, r + 10.0, f), 0.0, TAU, 64, Color(tint, 0.26 * (1.0 - f)), 1.5, true)
			n.draw_arc(bob, r + 8.0, 0.0, TAU, 32, Color(INK, 0.45), 3.5, true)
			n.draw_arc(bob, r + 8.0, -PI * 0.5, -PI * 0.5 + TAU * left, 32, Color(FOAM, 0.9), 2.2, true)
			label(n, Vector2(-30, r + 29.0), "%.1f" % (left * bubble.hover_time), 14, Color.WHITE, 60.0, 4)
	elif not lit and stretch > 0.05 and phase == "launch":
		streak(n, -dir * (r + 90.0 * stretch), Vector2.ZERO, 0.0, r * 1.5, Color(WATER, 0.0), Color(WATER, 0.42))
		for i in 4:
			var at := -dir * (r + 8.0 + 17.0 * i) + dir.orthogonal() * sin(life * 14.0 + i * 1.7) * 5.0
			var small := (6.5 - 1.2 * i) * minf(stretch * 3.0, 1.0)
			ball(n, at, small, life + i, 0.9, false)
	if phase == "home" and trail.size() >= 3:
		# the tight spiral it leaves as it homes: two streams winding round its path
		var cnt := trail.size()
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var al := PackedFloat32Array()
		pts.resize(cnt)
		half.resize(cnt)
		al.resize(cnt)
		for strand in 2:
			for j in cnt:
				var idx := cnt - 1 - j
				var here := trail[idx] - bubble.global_position
				var ahead := trail[mini(idx + 1, cnt - 1)] - trail[maxi(idx - 1, 0)]
				var perp := ahead.orthogonal().normalized() if ahead.length_squared() > 0.01 else Vector2.UP
				var f := float(j) / (cnt - 1)
				pts[j] = here + perp * sin(life * 16.0 - j * 1.2 + strand * PI) * r * 0.55 * (1.0 - f * 0.5)
				half[j] = (2.6 * (1.0 - f) + 0.4)
				al[j] = 0.85 * (1.0 - f)
			if lit:
				var cols := PackedColorArray()
				for j in cnt:
					cols.append(Color(FOAM, 0.4 * al[j]))
				ribbon(n, pts, half, cols, true)
			else:
				stream(n, pts, half, al)
	# the ball itself: squeezed along its flight, its highlights staying upright
	var turn := Transform2D(dir.angle(), Vector2.ZERO)
	var squeeze := turn * Transform2D(0.0, Vector2((1.0 + stretch + wob) * pulse, (1.0 - stretch * 0.45 - wob) * pulse), 0.0, Vector2.ZERO) * turn.affine_inverse()
	squeeze.origin = bob
	n.draw_set_transform_matrix(squeeze)
	ball(n, Vector2.ZERO, r, life, 1.0, lit)
	n.draw_set_transform_matrix(Transform2D.IDENTITY)
	if enemy and not lit:
		n.draw_arc(bob, r + 4.0, 0.0, TAU, 28, Color(Fx.ENEMY_WARN, 0.7), 1.6, true)
	if phase != "home":
		return
	if lit:
		n.draw_arc(bob, r * 1.03, dir.angle() - 0.9, dir.angle() + 0.9, 10, Color(FOAM, 0.75), 2.6, true)
		return
	var target = wld.entities.get(bubble.target_id) if wld != null else null
	if is_instance_valid(target) and target is Unit and _shown(target):
		var at: Vector2 = target.global_position - bubble.global_position + Vector2(0, -8)
		var ring: float = minf(target.radius, 46.0) + 12.0 + 3.0 * sin(life * 12.0)
		for i in 4:
			var mid := life * 2.5 + i * PI * 0.5
			n.draw_arc(at, ring, mid - 0.42, mid + 0.42, 8, Color(INK, 0.5), 5.0, true)
			n.draw_arc(at, ring, mid - 0.4, mid + 0.4, 8, Color(tint.lerp(FOAM, 0.3), 0.9), 2.6, true)


## E's aiming preview. On an enemy in range: the path the bubble will home along (it bows) and a ring with darts on
## that enemy. Anywhere else: the flight to where it will hover, the bubble there, the circle it will watch (dashed,
## turning) and - if somebody is inside that circle right now - who it would go for.
static func draw_snare_indicator(n: Node2D, c: Champion, ab: Dictionary, _ctx: Dictionary, mouse: Vector2, col: Color) -> void:
	var wld = c.world
	if wld == null:
		return
	var range_r := _num_of(ab.get("range"), 800.0)
	var e := {}
	var list = ab.get("effects", [])
	if list is Array:
		for entry in list:
			if entry is Dictionary and str(entry.get("type", "")) == "yareli_bubble":
				e = entry
	var p := c.global_position
	var clock := Time.get_ticks_msec() * 0.001
	var size := _num_of(e.get("radius"), 30.0)
	var t = wld.pick_unit(mouse, c.team, true, 30.0, false)
	if YareliKit.snare_ok(c.team, t) and p.distance_to(t.global_position) <= range_r:
		var to: Vector2 = t.global_position
		var ring: float = t.radius + 10.0
		_seek_path(n, p, to, Color(col, 0.8), clock)
		n.draw_circle(to, ring, Color(col, 0.1))
		n.draw_arc(to, ring, 0.0, TAU, 40, col, 4.0, true)
		for i in 4:
			var v := Vector2.from_angle(clock * 1.6 + i * PI * 0.5)
			var tip := to + v * (ring + 5.0)
			n.draw_polyline(PackedVector2Array([tip + v * 11.0 + v.orthogonal() * 7.0, tip, tip + v * 11.0 - v.orthogonal() * 7.0]), col, 3.0, true)
		return
	var gap := mouse - p
	var dir := gap.normalized() if gap.length() > 1.0 else Vector2(c.facing, 0)
	var spot := p + dir * clampf(gap.length(), _num_of(e.get("min_travel"), 160.0), _num_of(e.get("travel"), 525.0))
	var detect := _num_of(e.get("detect"), YareliBubble.DETECT)
	n.draw_line(p + dir * 40.0, spot - dir * (size + 4.0), Color(col, 0.55), 3.0, true)
	n.draw_polyline(PackedVector2Array([spot - dir * (size + 16.0) + dir.orthogonal() * 9.0, spot - dir * (size + 4.0),
		spot - dir * (size + 16.0) - dir.orthogonal() * 9.0]), Color(col, 0.8), 3.0, true)
	n.draw_circle(spot, size, Color(col, 0.2))
	n.draw_arc(spot, size, 0.0, TAU, 32, Color(col, 0.95), 2.5, true)
	n.draw_circle(spot, detect, Color(col, 0.06))
	var dashes := 36
	for i in dashes:
		var a0 := clock * 0.25 + i * TAU / dashes
		n.draw_arc(spot, detect, a0, a0 + TAU / dashes * 0.6, 4, Color(col, 0.8), 2.0, true)
	var best: Unit = null
	var best_d := INF
	for u in wld.query(spot, detect, c.team):
		if u is Unit and YareliKit.snare_ok(c.team, u):
			var far: float = u.global_position.distance_to(spot)
			if far < best_d:
				best_d = far
				best = u
	if best != null:
		_seek_path(n, spot, best.global_position, Color(col, 0.6), clock)
		n.draw_arc(best.global_position, best.radius + 8.0, 0.0, TAU, 32, Color(col, 0.85), 3.0, true)


## A dashed path from `a` to `b` that bows to one side, its dashes running toward `b`: how a bubble homes.
static func _seek_path(n: CanvasItem, a: Vector2, b: Vector2, col: Color, clock: float) -> void:
	var gap := b - a
	var length := gap.length()
	if length < 30.0:
		return
	var ctrl := (a + b) * 0.5 + gap.orthogonal().normalized() * minf(length * 0.14, 70.0)
	var steps := clampi(int(length / 22.0), 6, 40)
	var shift := fposmod(clock * 1.5, 1.0)
	for i in steps:
		var f0 := (i + shift) / steps
		if f0 >= 1.0:
			continue
		var f1 := minf(f0 + 0.55 / steps, 1.0)
		n.draw_line(a.lerp(ctrl, f0).lerp(ctrl.lerp(b, f0), f0), a.lerp(ctrl, f1).lerp(ctrl.lerp(b, f1), f1), col, 2.5, true)


# ------------------------------------------------------------------ Riptide ---

## Riptide's vortex, on the ground under the units, three different pictures read from its clock:
##   warning   a clean swirl sketched on the ground inside a crisp rim (team-coloured: the engine's enemy-warning red
##             on the other team's screens), filling from the middle while a second ring tightens onto the edge
##   pull      the whirlpool contracts - disc and rim are the live hit area (current_radius: radius -> end_radius on
##             the kit's ease-in curve), spinning with the current (current_pull / radius), arms tightening, foam
##             piling on the shrinking edge, streaks bending in; the last 0.12 s the implosion builds inside the rim
##   eruption  (reach end_radius) the rim flashes out, the core fades under the geyser, a foam lip runs out
##             (the geyser, the spouts and the falling drops are the "riptide_burst" event's, drawn behind the units)
static func draw_vortex(v: Node2D, n: Node2D, lit: bool) -> void:
	if off or mute.has("vortex"):
		return
	var t0 := Time.get_ticks_usec() if profile else 0
	_draw_vortex(v, n, lit)
	if profile:
		_prof("vortex", t0)


static func _draw_vortex(v: Node2D, n: Node2D, lit: bool) -> void:
	var vortex := v as YareliVortex
	if vortex == null:
		return
	var wld: World = vortex.world
	layer(wld)
	if not _in_sight(wld, vortex.team, vortex.global_position):
		return
	if n.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
		n.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var r := maxf(vortex.radius, 20.0)
	var enemy: bool = wld != null and vortex.team != wld.local_team
	var edge := Fx.ENEMY_WARN if enemy else WATER
	var foam := FOAM.lerp(Fx.ENEMY_WARN, 0.22) if enemy else FOAM
	var life := vortex.life
	var warn := maxf(vortex.warn, 0.01)
	var pull := maxf(vortex.pull, 0.01)
	if vortex.burst_done:
		_vortex_burst(n, lit, maxf(vortex.end_radius, 20.0), clampf((life - warn - pull) / YareliVortex.LINGER, 0.0, 1.0), edge, foam)
	elif life < warn:
		_vortex_warn(n, lit, r, life, life / warn, edge, foam, enemy)
	else:
		_vortex_pull(n, lit, vortex, edge, foam, enemy)


## A disc of radius `r` textured with the caustics, turned `spin`, the texture `tiles` times across.
static var _ring32 := PackedVector2Array()


static func _caustic_disc(n: CanvasItem, r: float, spin: float, tiles: float, col: Color) -> void:
	if _ring32.is_empty():
		for i in 32:
			_ring32.append(Vector2.from_angle(i * TAU / 32.0))
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	pts.resize(32)
	uvs.resize(32)
	var rot := Vector2.from_angle(-spin) * tiles * 0.5
	for i in 32:
		var d := _ring32[i]
		pts[i] = d * r
		uvs[i] = Vector2(d.x * rot.x - d.y * rot.y, d.x * rot.y + d.y * rot.x) + Vector2(0.5, 0.5)
	n.draw_polygon(pts, PackedColorArray([col]), uvs, tex("caustic"))


static func _rim(n: CanvasItem, r: float, col: Color, width: float) -> void:
	n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(INK, 0.4 * col.a), width + 3.0)
	n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, col, width)


## Warning: a sketched swirl (the baked arms, thin and faint) inside a crisp rim, filling from the middle while a
## second ring tightens onto the edge. Her team: a light water tint. The other team: the warning-red rim and arms over
## a COOL DARK fill (ABYSS: darker than the grass, never a brown wash).
static func _vortex_warn(n: CanvasItem, lit: bool, r: float, life: float, k: float, edge: Color, foam: Color, enemy: bool) -> void:
	var pulse := 0.5 + 0.5 * sin(life * 16.0)
	if lit:
		n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(edge, 0.2 + 0.1 * pulse), 5.0)
		return
	if enemy:
		dot(n, Vector2.ZERO, r, Color(ABYSS, 0.1 + 0.03 * pulse))
		dot(n, Vector2.ZERO, r * k, Color(ABYSS, 0.06 + 0.1 * k))
	else:
		dot(n, Vector2.ZERO, r, Color(DEEP, 0.08 + 0.03 * pulse))
		dot(n, Vector2.ZERO, r * k, Color(DEEP, 0.08 + 0.12 * k))
	n.draw_set_transform(Vector2.ZERO, life * 0.5, Vector2.ONE)
	n.draw_texture_rect(tex("swirl"), Rect2(-r * 0.92, -r * 0.92, r * 1.84, r * 1.84), false, Color(edge.lerp(foam, 0.2), (0.6 + 0.35 * k) if enemy else (0.16 + 0.2 * k)))
	n.draw_set_transform(Vector2.ZERO)
	_rim(n, r, Color(edge, 0.75 + 0.25 * pulse), 3.0)
	n.draw_arc(Vector2.ZERO, r * (1.22 - 0.22 * k), 0.0, TAU, 64, Color(edge, 0.4 * k), 2.0)
	for i in 8:
		var a := i * TAU / 8.0 + life * 1.5
		n.draw_line(Vector2.from_angle(a) * r * 0.84, Vector2.from_angle(a) * r * 0.97, Color(edge, 0.8), 3.0)


## How the swirl turns and flows, from the kit's clock: [spin (radians: the arms' angle), flow (radius fractions the
## inward streaks have travelled)]. Angular speed = 0.5 + 4.5 c + 5 c^2 rad/s, c = contraction (29 -> 573 deg/s, rising
## faster than the radius falls, so the water's speed at the edge keeps growing), plus the warning's slow turn before it; the streaks move inward at current_pull / current_radius
## radius fractions per second (140 -> 750 wu/s at the rim). Integrated over 10 midpoint samples (both are smooth).
static func vortex_spin(v: YareliVortex, at := -1.0) -> Vector2:
	var life := v.life if at < 0.0 else at
	var tq := clampf(life - v.warn, 0.0, maxf(v.pull, 0.01))
	var spin := minf(life, v.warn) * 0.5
	var flow := 0.0
	for i in 10:
		var s := v.warn + tq * (i + 0.5) / 10.0
		var c := v.contraction(s)
		spin += (0.5 + 4.5 * c + 5.0 * c * c) * tq / 10.0
		flow += v.current_pull(s) / maxf(v.current_radius(s), 20.0) * tq / 10.0
	return Vector2(spin, flow)


## Pull: the whirlpool really contracts - its disc AND its rim are the live hit area, `current_radius()` (300 -> 100
## on the kit's ease-in curve). The arms turn faster and faster with the pull (vortex_spin; the arms are five uneven,
## broken ones, so the turn never aliases into a still picture), a second, tighter set joins in as it shrinks, foam
## piles on the shrinking edge, streaks run inward at the pull's speed. Its light ramps in over the first 0.3 s and
## peaks at the end (the implosion is the brightest moment). The last 0.12 s a dark core grows inside the rim; the
## inward rush of the implosion is the layer's "implode" (on the ground, under the units).
static func _vortex_pull(n: CanvasItem, lit: bool, v: YareliVortex, edge: Color, foam: Color, enemy: bool) -> void:
	var r0 := maxf(v.radius, 20.0)
	var rb := maxf(v.current_radius(), 8.0)
	var tq := maxf(v.life - v.warn, 0.0)
	var pull := maxf(v.pull, 0.01)
	var qc := v.contraction()
	var sf := vortex_spin(v)
	var spin := sf.x
	var flow := sf.y
	var ramp := clampf(tq / 0.3, 0.0, 1.0)
	var water := WATER.lerp(edge, 0.35) if enemy else WATER
	var crush := clampf((tq / pull - 0.88) / 0.12, 0.0, 1.0)
	if lit:
		soft(n, Vector2.ZERO, rb * 0.45, Color(WATER, (0.08 + 0.3 * qc) * ramp))
		n.draw_arc(Vector2.ZERO, rb, 0.0, TAU, 64, Color(edge, (0.1 + 0.2 * qc) * ramp), 5.0)
		return
	# streaks running in at the pull's speed, bending more as it strengthens
	var pts := PackedVector2Array()
	pts.resize(5)
	for i in 14 + int(10.0 * qc):
		var sd := fposmod(i * 0.618 + float(v.net_id) * 0.37, 1.0)
		var f := fposmod(sd + flow * (0.8 + 0.4 * sd), 1.0)
		for j in 5:
			var ff := maxf(f - j * (0.05 + 0.03 * qc), 0.0)
			pts[j] = Vector2.from_angle(spin + i * 2.399 - ff * (1.2 + 1.4 * qc)) * rb * (0.97 - 0.85 * pow(ff, 0.9))
		n.draw_polyline(pts, Color(foam, (0.6 + 0.3 * qc) * sin(PI * f) * (0.5 + 0.5 * ramp)), 1.6 + 2.2 * qc)
	# the body
	dot(n, Vector2.ZERO, rb, Color(ABYSS, 0.36 + 0.25 * qc))
	n.draw_texture_rect(tex("glow"), Rect2(-rb * 0.8, -rb * 0.8, rb * 1.6, rb * 1.6), false, Color(ABYSS, 0.8))
	_caustic_disc(n, rb * 0.97, spin * 0.6, 3.0 * rb / r0 + 0.6, Color(water, 0.2))
	var arms := minf(lerpf(0.42, 0.62, ramp) * (0.85 + 0.4 * qc), 0.86) * lerpf(0.7, 1.0, qc) * (0.72 if enemy else 1.0)
	var x := Vector2.from_angle(spin)
	tquad(n, tex("swirl"), Vector2.ZERO, x * rb, x.orthogonal() * rb, Color(1.0, 1.0, 1.0, arms))
	if qc > 0.15:
		var x2 := Vector2.from_angle(spin * 1.3 + 0.5)
		tquad(n, tex("swirl"), Vector2.ZERO, x2 * rb * 0.62, x2.orthogonal() * rb * 0.62, Color(1.0, 1.0, 1.0, 0.8 * clampf((qc - 0.15) / 0.5, 0.0, 1.0)))
	if crush > 0.0:
		dot(n, Vector2.ZERO, rb * (0.25 + 0.55 * crush), Color(0.0, 0.04, 0.06, 0.45 + 0.4 * crush))
	var slide := clampf((tq / pull - 0.68) / 0.32, 0.0, 1.0)
	if slide > 0.0:
		# the implosion's inward rush: seven thick tongues of dark water with foam crests slide in from the rim along
		# the ground and are swallowed by the core (under the units)
		var e2 := slide * slide
		batch_begin()
		for i in 7:
			var ang := i * TAU / 7.0 + spin * 0.9
			var vv := Vector2.from_angle(ang)
			var hi := fposmod(i * 0.618 + float(v.net_id) * 0.29, 1.0)
			var outer := rb * (1.0 - 0.55 * e2) * (0.9 + 0.15 * hi)
			var inner := maxf(outer * (0.3 + 0.15 * hi), 6.0)
			lobe(n, vv * outer, vv * inner, (12.0 + 4.0 * hi) * (1.0 - 0.3 * e2), 0.95 * minf(slide / 0.3, 1.0) * (1.0 - 0.6 * crush * crush), DARKW, WATER, FOAM, ABYSS, hi)
		batch_end(n)
	if crush > 0.0:
		# the inward rush (last 0.12 s): a bright foam ring collapses onto a white-hot middle
		var ci := crush * crush
		var rr2 := rb * (1.0 - 0.92 * ci)
		n.draw_arc(Vector2.ZERO, rr2, 0.0, TAU, 40, Color(FOAM, 0.95), 3.0 + 6.0 * (1.0 - crush))
		dot(n, Vector2.ZERO, 5.0 + 17.0 * crush, Color(1.0, 1.0, 1.0, 0.9 * crush))
	# foam piling up on the shrinking edge: a dark trough inside, one continuous lumpy crest
	var pile := 3.0 + 9.0 * qc
	n.draw_arc(Vector2.ZERO, rb - pile * 0.6, 0.0, TAU, 48, Color(ABYSS, 0.7), pile * 0.9 + 1.5)
	var crest := PackedVector2Array()
	for i in 41:
		var a0 := i * TAU / 40.0
		var bump := 1.0 + 0.35 * sin(a0 * 7.0 + spin * 1.3) * sin(a0 * 3.0 - tq * 9.0)
		crest.append(Vector2.from_angle(a0) * (rb + pile * 0.25 * bump))
	n.draw_polyline(crest, Color(foam, (0.62 if enemy else 0.8) * (0.6 + 0.4 * ramp)), pile * 0.75 + 1.5)
	for i in 6:
		var a1 := i * TAU / 6.0 + spin * 0.7
		dot(n, Vector2.from_angle(a1) * (rb + pile * 0.2), pile * 0.55 + 1.0, Color(foam, 0.85 * (0.6 + 0.4 * ramp)))
	# the rim of the live hit area: team-coloured; the other team's red is wider with a dark under-line
	var rr := rb + pile * 0.3 + 3.0
	if enemy:
		rr -= 2.5
		n.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 64, Color(INK, 0.7), 7.0)
		n.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 64, Color(edge, 1.0), 3.8)
		n.draw_arc(Vector2.ZERO, rr - 3.2, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.75), 1.2)
	else:
		_rim(n, rr, Color(edge, 0.95), 3.0)


## After the implosion (`r` = its reach, `end_radius`): the rim at that radius flashes out in 0.2 s, the core the
## geyser rises from fades, the water it threw lies dark on the ground and a rolling foam lip runs out in segments.
static func _vortex_burst(n: CanvasItem, lit: bool, r: float, e: float, edge: Color, foam: Color) -> void:
	var a := 1.0 - e
	if lit:
		return
	var core := clampf(1.0 - e / 0.15, 0.0, 1.0)
	if core > 0.0:
		dot(n, Vector2.ZERO, r * 0.45 * (0.6 + 0.4 * core), Color(0.0, 0.04, 0.06, 0.38 * core))
	var rim := clampf(1.0 - e / 0.28, 0.0, 1.0)
	if rim > 0.0:
		_rim(n, r * (1.0 + 0.15 * (1.0 - rim)), Color(edge, 0.9 * rim), 3.0)
	dot(n, Vector2.ZERO, r * (0.3 + 1.2 * ease_out(e)), Color(ABYSS, 0.16 * a))
	for i in 9:
		var lag := 0.06 * fposmod(i * 0.618, 1.0)
		var out := ease_out(clampf((e - lag) / (1.0 - lag), 0.0, 1.0))
		var rr := r * (0.3 + 1.5 * out)
		var a0 := i * TAU / 9.0 + 0.12
		var a1 := a0 + TAU / 9.0 * 0.86
		n.draw_arc(Vector2.ZERO, rr - 5.0, a0, a1, 10, Color(ABYSS, 0.34 * a), 6.0 * a + 2.0)
		n.draw_arc(Vector2.ZERO, rr, a0, a1, 10, Color(foam, 0.65 * a), 5.0 * a + 1.5)


# ------------------------------------------------------------ over her head ---

## Over her head, for every viewer (the engine draws her health and mana bars, level and name around it):
##   under her bars   Merulina's own health bar while she rides - water-coloured with a tiny board in front of it,
##                    a notch every 100 health, a white flash and a pale chunk that drains away when it is hit, coral
##                    and pulsing when it is nearly gone - then one pip per Overdrive attack (lit: still to fire)
##                    over a line that shows the time left
##   right of them    Critical Flow: three chevrons that light up one after the other as it builds and run while it is
##                    active; and the Guardian attack speed: a mint ring that empties over its 5 seconds
static func draw_overlay(ch: Champion, n: Node2D) -> void:
	var v := _v(ch)
	if v.is_empty() or ch.world == null:
		return
	var wld: World = ch.world
	var o := overlay(wld)
	var now: float = wld.time
	var clock := Time.get_ticks_msec() * 0.001
	var wd := ch.bar_width()
	var top := ch.bar_top()
	var h := ch.bar_height()
	var y := top + h + (6.0 if _num_of(ch.stats.get("max_mana"), 0.0) > 0.0 else 2.0)
	var rider: Rider = o.riders.get(ch.net_id) if o != null else null
	if bool(v.get("mounted", false)):
		var most := _num_of(v.get("board_max"), 0.0)
		_board_bar(n, Rect2(-wd * 0.5, y, wd, 5.0), clampf(_num_of(v.get("board_hp"), 0.0) / maxf(most, 1.0), 0.0, 1.0), most, rider, clock)
		board_glyph(n, Vector2(-wd * 0.5 - 10.0, y + 2.5), 7.0, INK, 0.9)
		board_glyph(n, Vector2(-wd * 0.5 - 10.0, y + 2.5), 5.8, WATER, 1.0)
		y += 9.0
	var shots := int(_num_of(v.get("shots"), 0.0))
	if shots > 0:
		var most := maxi(int(_num_of(v.get("shots_max"), 0.0)), shots)
		for i in most:
			_pip(n, Vector2((i - (most - 1) * 0.5) * 9.0, y + 3.5), 3.6, i < shots)
		var half := most * 4.5
		var left := clampf((_num_of(v.get("over_until"), 0.0) - now) / 8.0, 0.0, 1.0)
		n.draw_line(Vector2(-half, y + 9.5), Vector2(half, y + 9.5), Color(INK, 0.8), 2.5)
		n.draw_line(Vector2(-half, y + 9.5), Vector2(-half + 2.0 * half * left, y + 9.5), Color(TOXO.lightened(0.2), 0.95), 1.5)
	var x := wd * 0.5 + (17.0 if Game.prefs.colorblind_mode and ch.team != wld.local_team and ch.team != 2 else 7.0)
	var mid := top + h * 0.5
	var flowing := bool(v.get("flow", false))
	var build := _num_of(v.get("flow_build"), 0.0)
	if flowing or build > 0.05:
		_flow_glyph(n, Vector2(x, mid), 1.0 if flowing else build, flowing, clock)
		x += 21.0
	var guard := _num_of(v.get("guard_until"), 0.0) - now
	if guard > 0.0:
		_guard_pip(n, Vector2(x + 7.0, mid), clampf(guard / 5.0, 0.0, 1.0), 7.5)


## Merulina's health in `r`: track, the chunk just lost (pale, draining), the fill, notches, a flash when hit.
static func _board_bar(n: CanvasItem, r: Rect2, frac: float, most: float, rider: Rider, clock: float) -> void:
	var fill := WATER
	if frac < 0.3:
		fill = CORAL.lerp(WATER, 0.5 + 0.5 * sin(clock * 10.0))
	n.draw_rect(r.grow(1.5), Color(0.02, 0.05, 0.08, 0.92))
	n.draw_rect(r, Color(0.05, 0.14, 0.2))
	var ghost := rider.ghost if rider != null else frac
	if ghost > frac:
		n.draw_rect(Rect2(r.position.x + r.size.x * frac, r.position.y, r.size.x * (ghost - frac), r.size.y), Color(1.0, 0.82, 0.74, 0.8))
	n.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), fill)
	n.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, maxf(r.size.y * 0.38, 1.0))), fill.lerp(FOAM, 0.6))
	if most > 100.0:
		var step := 100.0 if most <= 1200.0 else 500.0
		var at := step
		while at < most - 1.0:
			n.draw_rect(Rect2(r.position.x + r.size.x * at / most - 0.75, r.position.y, 1.5, r.size.y), Color(0.0, 0.03, 0.06, 0.75))
			at += step
	var flash := rider.flash if rider != null else 0.0
	if flash > 0.0:
		n.draw_rect(r, Color(1.0, 1.0, 1.0, 0.4 * flash))
		n.draw_rect(r.grow(1.5), Color(1.0, 1.0, 1.0, 0.9 * flash), false, 2.0)
	var heal := rider.heal_flash if rider != null else 0.0
	if heal > 0.0:
		n.draw_rect(r, Color(FOAM, 0.35 * heal))
		n.draw_rect(r.grow(1.5), Color(HEAL_BEAD, 0.9 * heal), false, 2.0)


## One Overdrive attack: a coral diamond with a hot middle (still to fire), or a dark one (spent).
static func _pip(n: CanvasItem, at: Vector2, s: float, on: bool) -> void:
	var dark := Color(INK, 0.9)
	var w := s * 0.8
	quad(n, at + Vector2(0, -s - 1.2), at + Vector2(w + 1.2, 0), at + Vector2(0, s + 1.2), at + Vector2(-w - 1.2, 0), dark, dark, dark, dark)
	if on:
		quad(n, at + Vector2(0, -s), at + Vector2(w, 0), at + Vector2(0, s), at + Vector2(-w, 0), HOT, TOXO, TOXO.darkened(0.25), TOXO)
	else:
		var spent := Color(0.34, 0.14, 0.2)
		quad(n, at + Vector2(0, -s), at + Vector2(w, 0), at + Vector2(0, s), at + Vector2(-w, 0), spent, spent, spent, spent)


## Critical Flow as a glyph: a small ring that fills with water as it builds (`fill` 0-1); while it flows (`on`) the
## ring is full, foam-white and pulsing round a drop. Drawn from `at` to the right (12 px).
static func _flow_glyph(n: CanvasItem, at: Vector2, fill: float, on: bool, clock: float) -> void:
	var c := at + Vector2(5.0, 0.0)
	n.draw_circle(c, 6.5, Color(INK, 0.85))
	n.draw_arc(c, 4.5, 0.0, TAU, 18, Color(DEEP, 0.7), 2.0, true)
	if on:
		var pulse := 0.5 + 0.5 * sin(clock * 7.0)
		n.draw_arc(c, 4.5, 0.0, TAU, 18, Color(FOAM, 0.7 + 0.3 * pulse), 2.2, true)
		n.draw_circle(c, 2.2, WATER)
		n.draw_circle(c + Vector2(-0.7, -0.7), 0.8, Color.WHITE)
		return
	if fill > 0.01:
		n.draw_arc(c, 4.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(fill, 0.0, 1.0), 18, Color(WATER, 0.95), 2.2, true)


## The Guardian attack speed as a glyph: a mint ring that empties, two chevrons pointing up inside it.
static func _guard_pip(n: CanvasItem, at: Vector2, left: float, r: float) -> void:
	n.draw_circle(at, r, Color(0.02, 0.08, 0.07, 0.92))
	n.draw_arc(at, r - 1.5, 0.0, TAU, 20, Color(FOAM_HEAL, 0.22), 2.2, true)
	n.draw_arc(at, r - 1.5, -PI * 0.5, -PI * 0.5 + TAU * left, 20, FOAM_HEAL, 2.2, true)
	for j in 2:
		var cy := at.y + 2.6 - j * 3.4
		n.draw_polyline(PackedVector2Array([Vector2(at.x - 2.8, cy), Vector2(at.x, cy - 2.6), Vector2(at.x + 2.8, cy)]), HEAL_BEAD, 1.4, true)


# ------------------------------------------------------------------- HUD ---

## On the local player's ability bar, one small plate over each slot it explains (they stay between y -63 and -35:
## the engine's level-up buttons sit below that, its buff boxes above):
##   over the passive   Guardian's attack speed and its seconds (only while it lasts), and Critical Flow: its
##                      build-up as a filling bar, "FLOW" and running chevrons while it is active
##   over Q             the Toxocyst gauge: eight cells in two blocks of four - the white notch between them is the
##                      charge Q needs - water-coloured while it builds, coral with a pulsing frame and "READY"
##                      once Q can be cast, white-hot and "MAX" at eight; while the charge drains the number turns
##                      amber. During Overdrive: the attacks left as cells, their number, and the seconds left
##   over W             Merulina's health as a bar with numbers; once she is gone, how long until she is back
static func draw_hud(ch: Champion, c: Control) -> void:
	var v := _v(ch)
	if v.is_empty() or ch.world == null:
		return
	var wld: World = ch.world
	var o := overlay(wld)
	var now: float = wld.time
	var clock := Time.get_ticks_msec() * 0.001
	if int(_hud.get("world", 0)) != wld.get_instance_id():
		_hud = {"charge": _num_of(v.get("charge"), 0.0), "t": clock, "drain": 0.0, "ready": -10.0, "was_ready": true, "build": 0.0,
			"world": wld.get_instance_id()}
	var dt := clampf(clock - float(_hud.t), 0.0, 0.25)
	_hud.t = clock
	_hud_passive(c, v, now, clock, dt)
	_hud_charge(c, v, now, clock, dt)
	if int(_num_of(ch.ranks.get("w"), 0.0)) > 0:
		_hud_board(c, ch, v, o.riders.get(ch.net_id) if o != null else null, clock)


static func _hud_passive(c: Control, v: Dictionary, now: float, clock: float, dt: float) -> void:
	var x := SLOT_X
	var guard := _num_of(v.get("guard_until"), 0.0) - now
	if guard > 0.0:
		var plate := Rect2(x, -63.0, 64.0, 13.0)
		c.draw_rect(plate, Color(0.03, 0.08, 0.07, 0.92))
		c.draw_rect(Rect2(x + 1.0, -52.0, 62.0 * clampf(guard / 5.0, 0.0, 1.0), 2.0), FOAM_HEAL)
		c.draw_rect(plate, Color(FOAM_HEAL, 0.9), false, 1.0)
		for j in 2:
			var cy := -54.5 - j * 3.6
			c.draw_polyline(PackedVector2Array([Vector2(x + 5.0, cy), Vector2(x + 8.5, cy - 3.0), Vector2(x + 12.0, cy)]), HEAL_BEAD, 1.6, true)
		label(c, Vector2(x + 18.0, -52.5), "%.1fs" % guard, 11, FOAM_HEAL, 0.0, 2)
	var flowing := bool(v.get("flow", false))
	var build := 1.0 if flowing else _num_of(v.get("flow_build"), 0.0)
	# the build-up arrives in steps on a guest: it is shown gliding
	var shown := float(_hud.get("build", 0.0))
	shown = build if build < shown else move_toward(shown, build, dt * 1.4)
	_hud.build = shown
	var plate := Rect2(x, -48.0, 64.0, 13.0)
	c.draw_rect(plate, PLATE)
	if flowing:
		var pulse := 0.5 + 0.5 * sin(clock * 5.0)
		c.draw_rect(Rect2(x + 1.0, -47.0, 62.0, 11.0), Color(WATER, 0.16 + 0.08 * pulse))
		c.draw_rect(plate, Color(FOAM, 0.75 + 0.25 * pulse), false, 1.0)
		_flow_glyph(c, Vector2(x + 5.0, -41.5), 1.0, true, clock)
		label(c, Vector2(x + 24.0, -37.5), "FLOW", 10, FOAM, 0.0, 2)
	else:
		c.draw_rect(Rect2(x + 1.0, -47.0, 62.0 * shown, 11.0), Color(WATER, 0.3))
		c.draw_rect(plate, Color(0.3, 0.32, 0.38), false, 1.0)
		_flow_glyph(c, Vector2(x + 5.0, -41.5), shown, false, clock)
		label(c, Vector2(x + 24.0, -37.5), "flow", 10, Color(0.62, 0.68, 0.74, 0.5 + 0.5 * shown), 0.0, 2)


static func _hud_charge(c: Control, v: Dictionary, now: float, clock: float, dt: float) -> void:
	var x := SLOT_X + 70.0
	var plate := Rect2(x, -63.0, 64.0, 28.0)
	var charge := _num_of(v.get("charge"), 0.0)
	var need := _num_of(v.get("charge_min"), 4.0)
	var most := clampi(int(_num_of(v.get("charge_max"), 8.0)), 1, 12)
	var shots := int(_num_of(v.get("shots"), 0.0))
	var before := float(_hud.get("charge", charge))
	if shots <= 0 and charge < before - 0.0001 and before - charge < 0.5:
		_hud.drain = 0.4          # it is running out by itself
	else:
		_hud.drain = maxf(float(_hud.get("drain", 0.0)) - dt, 0.0)
	_hud.charge = charge
	var ready := shots <= 0 and charge >= need
	if ready and not bool(_hud.get("was_ready", true)):
		_hud.ready = clock
	_hud.was_ready = ready
	var cell := 6.0
	var gap := 1.3
	var split := 4.0          # the wider gap after the cells Q needs
	var cy := -47.0
	var ch := 10.0
	c.draw_rect(plate, PLATE)
	if shots > 0:
		# Overdrive: the attacks left, and the time
		var granted := clampi(maxi(int(_num_of(v.get("shots_max"), 0.0)), shots), 1, 12)
		var pulse := 0.5 + 0.5 * sin(clock * 12.0)
		var left := maxf(_num_of(v.get("over_until"), 0.0) - now, 0.0)
		c.draw_rect(plate.grow(2.0), Color(TOXO, 0.3 + 0.25 * pulse), false, 2.0)
		c.draw_rect(plate, TOXO.lerp(Color.WHITE, 0.3 * pulse), false, 1.0)
		star(c, Vector2(x + 8.0, -56.5), 6.5, 6.5, HOT)
		label(c, Vector2(x + 15.0, -52.0), "x%d" % shots, 11, Color.WHITE, 0.0, 2)
		label(c, Vector2(x + 33.0, -52.0), "%.1fs" % left, 10, HOT, 0.0, 2)
		var x0 := x + (64.0 - (granted * cell + (granted - 1) * gap)) * 0.5
		for i in granted:
			var r := Rect2(x0 + i * (cell + gap), cy, cell, ch - 2.5)
			c.draw_rect(r, Color(0.3, 0.1, 0.16))
			if i < shots:
				c.draw_rect(r, TOXO)
				c.draw_rect(Rect2(r.position, Vector2(cell, 2.5)), HOT)
		c.draw_rect(Rect2(x + 3.0, -38.0, 58.0, 2.0), Color(0.3, 0.1, 0.16))
		c.draw_rect(Rect2(x + 3.0, -38.0, 58.0 * clampf(left / 8.0, 0.0, 1.0), 2.0), HOT)
		return
	var full := charge >= float(most) - 0.001
	var pulse := 0.5 + 0.5 * sin(clock * (10.0 if full else 6.0))
	var pop := clampf(1.0 - (clock - float(_hud.get("ready", -10.0))) / 0.5, 0.0, 1.0)
	if ready:
		c.draw_rect(plate.grow(2.0 + 4.0 * pop), Color(TOXO, 0.25 + 0.3 * pulse + 0.4 * pop), false, 2.0)
		c.draw_rect(plate, TOXO.lerp(Color.WHITE, 0.2 + 0.4 * pulse), false, 1.0)
	else:
		c.draw_rect(plate, Color(0.3, 0.32, 0.38), false, 1.0)
	var block := int(clampf(need, 0.0, float(most)))
	var has_split := block > 0 and block < most
	var x0 := x + (64.0 - (most * cell + (most - 1) * gap + (split - gap if has_split else 0.0))) * 0.5
	for i in most:
		var fill := clampf(charge - i, 0.0, 1.0)
		var r := Rect2(x0 + i * (cell + gap) + (split - gap if has_split and i >= block else 0.0), cy, cell, ch)
		c.draw_rect(r, Color(0.12, 0.15, 0.19))
		if fill <= 0.0:
			continue
		var col := WATER.darkened(0.08)
		if ready:
			col = HOT.lerp(Color.WHITE, pulse) if full else TOXO
		var fr := Rect2(r.position.x, r.end.y - r.size.y * fill, r.size.x, r.size.y * fill)
		c.draw_rect(fr, col)
		c.draw_rect(Rect2(fr.position, Vector2(fr.size.x, minf(2.5, fr.size.y))), col.lerp(Color.WHITE, 0.55))
	if has_split:
		var nx := x0 + block * (cell + gap) - gap + split * 0.5
		c.draw_line(Vector2(nx, cy - 2.5), Vector2(nx, cy + ch + 1.5), Color(1.0, 1.0, 1.0, 0.9), 1.4)
	var word := "charge"
	var word_col := Color(0.6, 0.65, 0.72)
	if ready:
		word = "MAX" if full else "READY"
		word_col = Color.WHITE if full else HOT.lerp(Color.WHITE, pulse)
	label(c, Vector2(x + 4.0, -52.0), word, 10, word_col, 0.0, 2)
	var draining := float(_hud.get("drain", 0.0)) > 0.0
	var number := "%d" % floori(charge + 0.001)
	var font := ThemeDB.fallback_font
	var nw := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	label(c, Vector2(x + 60.0 - nw, -52.0), number, 11, Color("ffc35a") if draining else (Color.WHITE if ready else Color(0.82, 0.9, 0.95)), 0.0, 2)
	if draining:
		var ax := x + 60.0 - nw - 7.0
		c.draw_primitive(PackedVector2Array([Vector2(ax - 3.0, -58.5), Vector2(ax + 3.0, -58.5), Vector2(ax, -53.5)]),
			PackedColorArray([Color("ffc35a"), Color("ffc35a"), Color("ffc35a")]), PackedVector2Array())


static func _hud_board(c: Control, ch: Champion, v: Dictionary, rider, clock: float) -> void:
	var x := SLOT_X + 140.0
	var plate := Rect2(x, -63.0, 64.0, 28.0)
	c.draw_rect(plate, PLATE)
	var back := _num_of(ch.cooldowns.get("w"), 0.0)
	if bool(v.get("mounted", false)):
		var most := _num_of(v.get("board_max"), 0.0)
		var hp := _num_of(v.get("board_hp"), 0.0)
		c.draw_rect(plate, Color(WATER.darkened(0.25), 0.95), false, 1.0)
		board_glyph(c, Vector2(x + 10.0, -56.5), 6.5, WATER, 1.0)
		label(c, Vector2(x + 20.0, -52.0), "%d/%d" % [ceili(hp), roundi(most)], 10, Color.WHITE, 0.0, 2)
		_board_bar(c, Rect2(x + 3.0, -47.0, 58.0, 9.5), clampf(hp / maxf(most, 1.0), 0.0, 1.0), most, rider if rider is Rider else null, clock)
	elif back > 1.0:
		# she is gone: how long until she can be summoned again
		var done := clampf(1.0 - back / maxf(_num_of(ch.cd_total.get("w"), 45.0), 0.01), 0.0, 1.0)
		c.draw_rect(plate, Color(0.3, 0.32, 0.38), false, 1.0)
		board_glyph(c, Vector2(x + 10.0, -56.5), 6.5, Color(0.5, 0.56, 0.62), 0.9)
		label(c, Vector2(x + 20.0, -52.0), "returns", 10, Color(0.66, 0.71, 0.77), 0.0, 2)
		c.draw_rect(Rect2(x + 3.0, -47.0, 58.0, 9.5), Color(0.08, 0.11, 0.15))
		c.draw_rect(Rect2(x + 3.0, -47.0, 58.0 * done, 9.5), DEEP.lerp(WATER, done * 0.6))
		label(c, Vector2(x, -39.0), "%ds" % ceili(back), 10, Color.WHITE, 64.0, 2)
	else:
		c.draw_rect(plate, Color(WATER.darkened(0.35), 0.8), false, 1.0)
		label(c, Vector2(x, -52.0), "Merulina", 10, Color(WATER, 0.85), 64.0, 2)
		board_glyph(c, Vector2(x + 32.0, -42.0), 13.0, WATER, 0.55 + 0.25 * sin(clock * 3.0))


# ------------------------------------------------------- how she is moving ---

## How a unit is seen to move on this screen, measured from where it was over the last fifth of a second: its
## velocity over the last WINDOW seconds against its velocity over the WINDOW before that. The samples are the
## positions the simulation gave it, on the game's own clock (see _track): every tick on the host, every snapshot
## that carried it on a guest - so a guest's frame rate, its interpolation and its lost packets never get into the
## numbers, and every screen picks the same clips.
##   speed, head   how fast and which way it travels (the way it faces while it stands)
##   turn          radians per second; positive: clockwise on screen, her right
##   accel         units per second per second along its travel (negative: slowing down)
##   carve         how far the turn it is in has swung it round so far (radians, signed like `turn`), over the last
##                 SWING seconds at most
##   gen           counts the restarts: a jump (blink, recall, respawn, a dash faster than any board), a time gap, a
##                 run of implausible samples. Whatever is drawn along her path (the wake) breaks there
class Motion extends RefCounted:
	const WINDOW := 0.1
	const SWING := 0.5
	const KEEP := 0.62        # seconds of samples kept: SWING, and room for a slow frame or a lost snapshot
	const CALM := 0.6         # radians per second: slower than this is not turning
	const ACCEL_MAX := 3400.0 # a change of velocity faster than this (units/s^2) is a bad sample, not riding
	var ts := PackedFloat64Array()
	var ps := PackedVector2Array()
	var hs := PackedFloat64Array()      # how far it had turned in all, at each sample
	var t := 0.0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var speed := 0.0
	var head := 0.0
	var turn := 0.0
	var accel := 0.0
	var carve := 0.0
	var spun := 0.0
	var from := 0.0
	var way := 0.0
	var calm := 0.0
	var braked := -10.0
	var clip := "run"
	var since := 0.0
	var gen := 0
	var top := 345.0
	var lc := 0.0             # real clock of the last look
	var nt := Vector2.INF     # a guest's net_to at the last sample taken (a lost packet leaves it unchanged)
	var odd := 0              # implausible samples in a row
	var stale := 0            # samples skipped because the snapshot did not carry the unit
	var brk := 0              # samples in a row past the brake line...
	var acc := 0              # ...and past the accel line

	func start(now: float, at: Vector2, facing: float) -> void:
		ts.clear()
		ps.clear()
		hs.clear()
		ts.append(now)
		ps.append(at)
		hs.append(0.0)
		t = now
		pos = at
		vel = Vector2.ZERO
		speed = 0.0
		head = facing
		turn = 0.0
		accel = 0.0
		carve = 0.0
		spun = 0.0
		from = now
		way = 0.0
		calm = 0.0
		braked = now - 10.0
		clip = "run"
		since = now
		gen += 1
		odd = 0
		brk = 0
		acc = 0

	## A sample: at `at` at `now`. `fresh` false: a guest's newest snapshot did not carry it (a lost packet), so the
	## position is old - skipped. A jump restarts the tracker; a sample that would mean an impossible change of
	## velocity is skipped (three in a row: a restart).
	func take(now: float, at: Vector2, facing: float, fresh: bool) -> void:
		var dt := now - t
		if dt < 0.004:
			return
		if not fresh:
			stale += 1
			return
		var hop := at.distance_to(pos)
		if hop > YareliFx.JUMP or (hop > 12.0 and hop / dt > maxf(top * 2.6, 1100.0)):
			start(now, at, facing)
			return
		if ts.size() >= 3:
			var i := ts.size() - 1
			while i > 0 and now - ts[i] < WINDOW - 0.002:
				i -= 1
			var w1 := now - ts[i]
			if w1 >= 0.03 and ((at - ps[i]) / w1 - vel).length() / maxf(dt, 0.05) > ACCEL_MAX:
				odd += 1
				if odd >= 3:
					start(now, at, facing)
				return
		odd = 0
		feed(now, at, facing)

	func feed(now: float, at: Vector2, facing: float) -> void:
		var dt := now - t
		t = now
		pos = at
		ts.append(now)
		ps.append(at)
		hs.append(spun)
		while ts.size() > 3 and ts[1] <= now - KEEP:
			ts.remove_at(0)
			ps.remove_at(0)
			hs.remove_at(0)
		var i := ts.size() - 2
		while i > 0 and now - ts[i] < WINDOW - 0.002:
			i -= 1
		var w1 := now - ts[i]
		if w1 < 0.03:
			return
		var v1 := (at - ps[i]) / w1
		var v0 := v1
		var apart := 0.0
		var j := i - 1
		while j > 0 and ts[i] - ts[j] < WINDOW - 0.002:
			j -= 1
		if j >= 0 and ts[i] - ts[j] >= 0.03:
			v0 = (ps[i] - ps[j]) / (ts[i] - ts[j])
			apart = (now - ts[j]) * 0.5
		var before := v0.length()
		vel = v1
		speed = v1.length()
		accel = (speed - before) / apart if apart > 0.0 else 0.0
		brk = brk + 1 if accel < -YareliFx.BRAKE_SHOW else 0
		acc = acc + 1 if accel > YareliFx.ACCEL_SHOW else 0
		if speed > 30.0:
			head = v1.angle()
			turn = angle_difference(v0.angle(), head) / apart if before > 30.0 and apart > 0.0 else 0.0
		else:
			head = facing
			turn = 0.0
		spun += turn * minf(dt, 0.25)
		hs[hs.size() - 1] = spun
		if absf(turn) < CALM:
			calm += dt
			if calm > 0.08:
				from = now
				way = 0.0
		else:
			calm = 0.0
			if signf(turn) != way:
				way = signf(turn)
				from = maxf(from, now - dt)
		var back := maxf(now - SWING, from)
		var k := ts.size() - 1
		while k > 0 and ts[k] > back:
			k -= 1
		carve = spun - hs[k]

	## The riding clip for this moment (`top`: her top speed). Hard braking first (two samples in a row past the
	## line: one bad sample never shows), then the turn: a bank once it has swung her round a little, a drift only
	## for a hard carve (past DRIFT_IN at speed - a 90 degree order never gets there), held while past DRIFT_OUT;
	## then a launch (accel, two samples in a row); else the cruise. No clip is swapped sooner than CLIP_HOLD.
	func pick(top_speed: float) -> String:
		var k := speed / maxf(top_speed, 1.0)
		var side := "r" if carve > 0.0 else "l"
		var swung := absf(carve)
		var hard := brk >= 2
		if hard:
			braked = t
		var want := "run"
		if hard or (clip == "brake" and accel < -YareliFx.BRAKE_SHOW * 0.6):
			want = "brake"
		elif t - braked > 0.6 and ((swung > YareliFx.DRIFT_IN and k > 0.45) or (clip == "drift_" + side and swung > YareliFx.DRIFT_OUT and k > 0.3)):
			want = "drift_" + side
		elif swung > YareliFx.BANK_CARVE or (clip.ends_with("_" + side) and swung > YareliFx.BANK_CARVE * 0.6):
			want = "bank_" + side
		elif acc >= 2 or (clip == "accel" and accel > YareliFx.ACCEL_SHOW * 0.9):
			want = "accel"
		if want != clip and t - since > YareliFx.CLIP_HOLD:
			clip = want
			since = t
		return clip


## The Motion of `u`, brought up to date. Host: its position after every tick. Guest: the position of the latest
## snapshot that carried it (the unit is still sliding toward it on screen) at the host's time of that snapshot -
## World.time only moves there when a snapshot arrives. Snapshots come in several packets and a lost one leaves the
## unit's state where it was while the time moves on: such a sample is not fresh (its net_to did not move although it
## was moving) and is skipped; the next snapshot that carries it is measured against the last good one.
static func _track(u: Unit) -> Motion:
	var id := u.get_instance_id()
	var now: float = u.world.time if u.world != null else 0.0
	var pos: Vector2 = u.net_to if u.puppet else u.global_position
	var real := Time.get_ticks_usec() * 0.000001
	var m: Motion = _ride.get(id)
	if m == null:
		if _ride.size() > 32:
			for key in _ride.keys():
				if not is_instance_id_valid(key):
					_ride.erase(key)
		m = Motion.new()
		_ride[id] = m
		m.start(now, pos, u.face_angle)
		m.lc = real
		return m
	m.top = maxf(_num_of(u.stats.get("move_speed"), 345.0), 120.0)
	if now < m.t or now - m.t > 0.5:
		# a new clock (a new match), or not looked at / not carried for a while: start over
		m.start(now, pos, u.face_angle)
	elif now != m.t:
		var fresh := true
		if u.puppet:
			# a snapshot that carried it moved net_to (or it stands: net_from = net_to); one that did not, did not
			fresh = u.net_to != m.nt or u.net_to.distance_squared_to(u.net_from) < 0.25
		m.take(now, pos, u.face_angle, fresh)
		if fresh:
			m.nt = u.net_to
	m.lc = real
	return m


## Which riding clip shows this frame, from how she is seen to move on this screen (see Motion.pick). "" on foot.
static func move_clip(u: Unit) -> String:
	if not bool(_v(u).get("mounted", false)):
		return ""
	return _track(u).pick(_num_of(u.stats.get("move_speed"), 345.0))


## What the layer remembers about one Yareli on this screen.
class Rider extends RefCounted:
	const WAKE_N := 22
	const WAKE_LIFE := 0.6
	var mounted := false
	var dead := false
	var clip := ""            # the sprite clip shown last frame (W's summon starts with cast_w)
	var riding_shown := false
	var sk := 1.0             # her size_k
	var alpha := 0.0          # how visible she is here (0: not at all)
	var over := 0.0           # fades: Overdrive's glow on the pistols...
	var flow := 0.0           # ...Critical Flow's streams...
	var guard := 0.0          # ...the Guardian ring...
	var recall := 0.0         # ...the recall ring
	var guard_left := 0.0
	var frac := 1.0           # Merulina's health (0-1), the pale chunk that drains after a hit, the flashes
	var ghost := 1.0
	var ghost_hold := 0.0
	var flash := 0.0
	var heal_flash := 0.0
	var gen := -1             # the Motion restart this wake belongs to
	var quiet := -10.0        # no board splashes or sounds before this (layer clock): just after a jump
	var board_c := Vector2.ZERO   # the board on the ground: middle, direction (projected), half length
	var board_dir := Vector2.RIGHT
	var board_hl := 60.0
	var nose_g := Vector2.ZERO    # the board's nose / tail on the ground (under the sockets) - its shadow
	var tail_g := Vector2.ZERO
	var k := 0.0              # speed / top speed
	var accel := 0.0
	var side := Vector2.ZERO  # from the wake's middle line to a vent
	var wake_p := PackedVector2Array()    # the wake: where the tail was (on the ground)...
	var wake_t := PackedFloat32Array()    # ...when...
	var wake_k := PackedFloat32Array()    # ...and how fast she was (0-1)
	var tail := Vector2.ZERO
	var tail_k := 0.0
	var tail_on := false
	var spray := 0.0          # particles owed (emitted at rates)
	var carve := 0.0
	var spark := 0.0
	var puff := 0.0
	var bead := 0.0
	var jet := 0.0
	var rise := 0.0
	var still := 0.0
	var from_rest := true
	var fast_at := -10.0
	var splash_at := -10.0
	var cruise := 0.0
	var s_accel := -10.0      # when each movement sound last played
	var s_carve := -10.0
	var s_stop := -10.0
	var s_glide := -10.0

	func drop_wake() -> void:
		wake_p.remove_at(0)
		wake_t.remove_at(0)
		wake_k.remove_at(0)

	func clear_wake() -> void:
		wake_p.clear()
		wake_t.clear()
		wake_k.clear()
		tail_on = false


## The capture harness's checks of the motion tracker on synthetic paths: [[passed, what], ...].
static func motion_probe() -> Array:
	var out: Array = []
	# a straight cruise sampled like a guest (20 Hz) with a fifth of the snapshots not carrying her: no brake/accel
	var m := Motion.new()
	m.start(0.0, Vector2.ZERO, 0.0)
	var bad := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(1, 80):
		var now := i * 0.05
		var fresh := rng.randf() > 0.2
		m.take(now, Vector2(345.0 * now, 0.0) if fresh else m.pos, 0.0, fresh)
		var c := m.pick(345.0)
		if now > 0.5 and c != "run":
			bad += 1
	out.append([bad == 0, "guest cruise, 20%% stale snapshots skipped (%d stale): %d frames off the cruise clip" % [m.stale, bad]])
	# the same, but the stale snapshots slip through as fresh (two packets in one frame): no brake/accel either
	m = Motion.new()
	m.start(0.0, Vector2.ZERO, 0.0)
	bad = 0
	var last := Vector2.ZERO
	for i in range(1, 80):
		var now := i * 0.05
		var at := Vector2(345.0 * now, 0.0)
		m.take(now, last if i % 7 == 0 else at, 0.0, true)
		last = at
		if now > 0.5 and m.pick(345.0) in ["brake", "accel"]:
			bad += 1
	out.append([bad == 0, "guest cruise with every 7th sample one snapshot old: %d brake/accel frames" % bad])
	# jumps restart it: 120 units (a blink), 60 units in one host tick (faster than any board), and a long gap
	for case in [[120.0, 1.0 / 60.0, "a 120-unit jump"], [60.0, 1.0 / 60.0, "a 60-unit hop in one tick"], [5.0, 0.7, "0.7 s without samples"]]:
		m = Motion.new()
		m.start(0.0, Vector2.ZERO, 0.0)
		for i in range(1, 30):
			m.take(i / 60.0, Vector2(345.0 * i / 60.0, 0.0), 0.0, true)
		var g := m.gen
		var t1 := 29.0 / 60.0 + float(case[1])
		if t1 - m.t > 0.5:
			m.start(t1, m.pos + Vector2(float(case[0]), 0.0), 0.0)
		else:
			m.take(t1, m.pos + Vector2(float(case[0]), 0.0), 0.0, true)
		out.append([m.gen > g, "%s restarts the tracker (the wake breaks)" % case[2]])
	# a 90 degree turn at the board's turn rate at speed: a bank, never a drift; a reversal: a drift
	for case in [[PI * 0.5, false], [PI * 0.67, false], [PI, true]]:
		m = Motion.new()
		m.start(0.0, Vector2.ZERO, 0.0)
		var p := Vector2.ZERO
		var hd := 0.0
		var sp := 345.0
		var seen := {}
		for i in range(1, 150):
			var now := i / 60.0
			if now > 0.6 and absf(hd) < float(case[0]):
				hd = minf(hd + 5.6 / 60.0, float(case[0]))
				sp = maxf(sp * exp(-0.3 * maxf(5.6 - 1.0, 0.0) / 60.0), 345.0 * 0.42)
			elif now > 0.6:
				sp = minf(sp + 400.0 / 60.0, 345.0)
			p += Vector2.from_angle(hd) * sp / 60.0
			m.take(now, p, hd, true)
			var c := m.pick(345.0)
			if now > 0.5:
				seen[c] = int(seen.get(c, 0)) + 1
		var drift := int(seen.get("drift_l", 0)) + int(seen.get("drift_r", 0))
		var bank := int(seen.get("bank_l", 0)) + int(seen.get("bank_r", 0))
		var ok: bool = (drift > 0) if case[1] else (drift == 0 and bank > 0)
		out.append([ok, "a %d degree turn at speed: %s" % [roundi(rad_to_deg(float(case[0]))), str(seen)]])
	return out


# =================================================================== layer ===

## Everything of every Yareli on this screen that is not a projectile or a kit entity. One per world.
class Layer extends Node2D:
	var w: World
	var ground: DrawNode       # under the units: wake, board shadow, wet marks, ripples, foam
	var ground_lit: DrawNode   # under the units, additive: caustics, vent light
	var body: DrawNode         # over the units, under the health bars
	var glow: DrawNode         # additive, over the units
	var top: DrawNode          # over the health bars: the Sea Snare marks
	var clock := 0.0
	var lod := 1.0             # one-shot particle counts x this (2 / the Yarelis on screen, 0.35 - 1)
	var riders := {}           # her net id -> Rider
	var marks: Array = []      # this frame's Sea Snare marks: [unit, her, seconds left, seconds of slow left, nth on that unit]
	var shells := {}           # unit id -> true while its water shell (the slow) is drawn
	var trails := {}           # bubble instance id -> [PackedVector2Array of where it was, clock of the last point]
	var anims: Array = []      # timed shapes: {k, t, dur, p, ...}
	var rng := RandomNumberGenerator.new()
	var busy := true
	# particles (one record = index i in every array; removal swaps the last one in)
	var pn := 0
	var pk := PackedByteArray()
	var pp := PackedVector2Array()      # ground point (screen y = pp.y - pz)
	var pv := PackedVector2Array()
	var pz := PackedFloat32Array()      # height above the ground
	var pvz := PackedFloat32Array()
	var pg := PackedFloat32Array()      # gravity
	var pdr := PackedFloat32Array()     # drag
	var pa := PackedFloat32Array()      # age (negative: waiting)
	var pl := PackedFloat32Array()      # life
	var ps := PackedFloat32Array()      # size
	var pr := PackedFloat32Array()      # angle / variant
	var pw := PackedFloat32Array()      # spin
	var pc := PackedColorArray()
	var pf := PackedInt32Array()        # unit it rides along with (0: none)
	var plast := PackedVector2Array()   # where that unit was

	func _ready() -> void:
		z_index = 2
		process_priority = 60
		rng.randomize()
		for name in ["puff", "puff2", "flare", "drop", "bubble", "wet", "wet2", "caustic", "swirl"]:
			YareliFx.tex(name)
		ground = _canvas(0, false, _draw_ground)
		ground_lit = _canvas(1, true, _draw_ground_lit)
		if w != null and w.under_layer != null:
			w.under_layer.add_child(ground)
			w.under_layer.add_child(ground_lit)
		else:
			add_child(ground)
			add_child(ground_lit)
		body = _canvas(3, false, _draw_body)
		add_child(body)
		glow = _canvas(4, true, _draw_glow)
		add_child(glow)
		top = _canvas(48, false, _draw_top)
		top.z_as_relative = false
		add_child(top)
		for arr in [pp, pv, plast]:
			arr.resize(MAX_PARTS)
		for arr in [pz, pvz, pg, pdr, pa, pl, ps, pr, pw]:
			arr.resize(MAX_PARTS)
		pk.resize(MAX_PARTS)
		pc.resize(MAX_PARTS)
		pf.resize(MAX_PARTS)

	func _canvas(z: int, add: bool, f: Callable) -> DrawNode:
		var c := DrawNode.new()
		c.draw_func = f
		c.z_index = z
		c.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if add:
			c.material = Vfx.add_material()
		return c

	func _exit_tree() -> void:
		for c in [ground, ground_lit]:
			if is_instance_valid(c) and c.get_parent() != self:
				c.queue_free()

	# ------------------------------------------------------------ particles --
	func emit(kind: int, at: Vector2, z: float, vel: Vector2, vz: float, life: float, size: float, col: Color, g := GRAV, drag := 0.0,
			rot := 0.0, spin := 0.0, follow := 0, delay := 0.0) -> void:
		if pn >= MAX_PARTS:
			return
		if pn > SOFT_PARTS and kind in THIN and rng.randf() < float(pn - SOFT_PARTS) / float(MAX_PARTS - SOFT_PARTS) * 3.0:
			return
		var i := pn
		pk[i] = kind
		pp[i] = at
		pv[i] = vel
		pz[i] = z
		pvz[i] = vz
		pg[i] = g
		pdr[i] = drag
		pa[i] = -delay
		pl[i] = life
		ps[i] = size
		pc[i] = col
		pr[i] = rot
		pw[i] = spin
		pf[i] = follow
		if follow != 0:
			var u := YareliFx._unit(w, follow)
			plast[i] = u.global_position if u != null else Vector2.INF
		pn += 1

	## A one-shot count scaled by the crowd (probabilistic rounding: small counts survive on average).
	func _n(n: float) -> int:
		return int(n * lod + rng.randf())

	## `count` drops thrown from height `z` over ground point `at` toward `dir` (ground plane) +- `spread`.
	func drops(at: Vector2, z: float, dir: Vector2, count: float, lo: float, hi: float, spread: float, up_lo: float, up_hi: float,
			s_lo: float, s_hi: float, k := 1.0, col := Color.WHITE) -> void:
		for i in _n(count):
			var v := dir.rotated(rng.randf_range(-spread, spread)) * rng.randf_range(lo, hi) * k
			emit(DROP, at + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-2.0, 2.0)) * k, z, v, rng.randf_range(up_lo, up_hi) * sqrt(k), 3.0,
				rng.randf_range(s_lo, s_hi) * k, col, GRAV, 0.5)

	func puffs(at: Vector2, z: float, count: float, r: float, life: float, rise: float, col := FOAM) -> void:
		for i in _n(count):
			var a := rng.randf() * TAU
			emit(FOAM_P, at + Vector2.from_angle(a) * rng.randf() * r * 0.4, z, Vector2.from_angle(a) * rng.randf_range(20.0, 70.0),
				rise * rng.randf_range(0.5, 1.5), life * rng.randf_range(0.75, 1.25), r * rng.randf_range(0.5, 0.85), col, 0.0, 2.6,
				float(rng.randi() % 2))

	func sparks(at: Vector2, z: float, dir: Vector2, count: float, speed: float, spread: float, col: Color, life: float) -> void:
		for i in _n(count):
			var v := dir.rotated(rng.randf_range(-spread, spread)) * speed * rng.randf_range(0.4, 1.0)
			emit(SPARK, at, z, v, rng.randf_range(-40.0, 180.0), life * rng.randf_range(0.6, 1.2), rng.randf_range(1.3, 2.3), col, 700.0, 3.0)

	func steam(at: Vector2, z: float, count: float, r: float) -> void:
		for i in _n(count):
			emit(STEAM, at + Vector2(rng.randf_range(-4.0, 4.0), 0.0), z, Vector2(rng.randf_range(-18.0, 18.0), 0.0), rng.randf_range(40.0, 80.0),
				rng.randf_range(0.5, 0.8), r * rng.randf_range(0.7, 1.1), STEAM_C, 0.0, 1.5, float(rng.randi() % 2))

	func wet(at: Vector2, r: float, life := 0.8) -> void:
		emit(WET, at, 0.0, Vector2.ZERO, 0.0, life, r, Color.WHITE, 0.0, 0.0, float(rng.randi() % 2), rng.randf() * TAU)

	func ripple(at: Vector2, r: float, life: float, col := FOAM, delay := 0.0) -> void:
		emit(RIPPLE, at, 0.0, Vector2.ZERO, 0.0, life, r, col, 0.0, 0.0, 0.0, 0.0, 0, delay)

	func glint(at: Vector2, size: float, col: Color, life := 0.16) -> void:
		emit(GLINT, at, 0.0, Vector2.ZERO, 0.0, life, size, col, 0.0, 0.0, rng.randf() * 0.6)

	func anim(k: String, d: Dictionary) -> Dictionary:
		if k == "num":
			var nums := 0
			for o in anims:
				if str(o.k) == "num":
					nums += 1
			if nums >= 6:
				return d
		d["k"] = k
		d["t"] = -float(d.get("delay", 0.0))
		if not d.has("dur"):
			d["dur"] = 0.4
		var s := PackedFloat32Array()
		for i in 16:
			s.append(rng.randf())
		d["s"] = s
		if anims.size() < MAX_ANIMS:
			anims.append(d)
		return d

	# --------------------------------------------------------------- events --
	func event(d: Dictionary) -> void:
		var kind := str(d.get("k", ""))
		var p: Vector2 = YareliFx._vec(d.get("p"), Vector2.ZERO)
		var cid := int(YareliFx._num_of(d.get("c"), 0.0))
		var c := YareliFx._unit(w, cid)
		if kind == "board_hit" or kind == "board_heal":
			var r: YareliFx.Rider = riders.get(cid)
			if r != null:
				if kind == "board_hit":
					r.flash = 1.0
				else:
					r.heal_flash = 1.0
		if not w.on_screen(p, 900.0):
			return
		match kind:
			"shot": _ev_shot(d, c, p)
			"hit": _ev_hit(d, c, p, false)
			"rico_hit": _ev_hit(d, c, p, true)
			"tracer":
				var target := YareliFx._unit(w, d.get("u"))
				var at := YareliFx.hit_point(target) if target != null else p + Vector2(0, -30.0)
				anim("tracer", {"p": at, "aim": d.dir, "length": d.distance, "dur": 0.065})
			"rico": _ev_rico(d, c, p)
			"overdrive": _ev_overdrive(d, c)
			"charge":
				if c != null:
					anim("charge", {"u": c.net_id, "v": YareliFx._num_of(d.get("v"), 4.0), "dur": 0.7})
			"mount": _ev_mount(c, p)
			"dismount": _ev_dismount(d, c, p)
			"board_hit": _ev_board_hit(d, c, p)
			"board_heal": _ev_heal(c, p, YareliFx._num_of(d.get("a"), 0.0), 0.0)
			"guardian": _ev_guardian(d, c, p)
			"flow":
				if bool(d.get("on", false)) and c != null:
					anim("flow", {"u": c.net_id, "dur": 0.6})
			"snare_cast": _ev_snare_cast(d, c, p)
			"snare_lock":
				anim("ping", {"p": p, "u": int(YareliFx._num_of(d.get("u"), 0.0)), "dur": 0.45})
				anim("target", {"u": int(YareliFx._num_of(d.get("u"), 0.0)), "dur": 0.5, "emp": false})
			"snare_hit": _ev_snare_hit(d, p)
			"snare_pop": _ev_pop(p)
			"riptide":
				anim("rip_mark", {"p": p, "c": cid, "r": YareliFx._num_of(d.get("r"), 300.0), "dur": maxf(YareliFx._num_of(d.get("warn"), 0.75), 0.2),
					"team": int(YareliFx._num_of(d.get("team"), float(w.local_team)))})
			"riptide_pull":
				var rr := YareliFx._num_of(d.get("r"), 300.0)
				var r1 := YareliFx._num_of(d.get("r1"), rr)
				anim("rip_plunge", {"p": p, "r": rr, "dur": 0.55})
				# the implosion: drawn over the units (the victims stand in the middle by then), timed to end with the pull
				var pull := maxf(YareliFx._num_of(d.get("pull"), 1.0), 0.2)
				anim("implode", {"p": p, "r": r1, "delay": pull - 0.12, "dur": 0.17})
				drops(p, 4.0, Vector2.RIGHT, 14, 60.0, 220.0, PI, 300.0, 520.0, 2.0, 3.2)
				ripple(p, rr * 0.45, 0.5)
			"riptide_burst": _ev_burst(d, p)

	func _ev_shot(d: Dictionary, c: Unit, p: Vector2) -> void:
		var m: Vector2 = YareliFx._vec(d.get("m"), p)
		var emp := bool(d.get("emp", false))
		var k := YareliFx.size_k(c)
		if c != null:
			var mine := YareliFx.sock(c, "muzzle_l" if int(YareliFx._num_of(d.get("hand"), 0.0)) == 1 else "muzzle_r")
			var ap := c.action_point("muzzle")
			if ap.is_finite() and ap.distance_to(m) < 90.0 * k:
				m = ap
			elif mine.distance_to(m) < 90.0 * k:
				m = mine
		var to: Vector2 = YareliFx._vec(d.get("to"), m + Vector2.RIGHT)
		var aim := (to - m).normalized() if to.distance_to(m) > 1.0 else Vector2.RIGHT
		anim("muzzle", {"p": m, "aim": aim, "emp": emp, "sk": k, "dur": 0.065 if emp else 0.14, "u": c.net_id if c != null else 0,
			"off": m - c.global_position if c != null else Vector2.ZERO})
		var g := Vector2(m.x, YareliFx.ground(c).y if c != null else m.y + 50.0)
		var z := maxf(g.y - m.y, 0.0)
		if emp:
			sparks(g, z, aim, 2, 460.0, 0.25, HOT, 0.08)
		else:
			drops(g, z, aim, 4, 110.0, 250.0, 0.45, 60.0, 170.0, 1.5, 2.3, k)
			puffs(g, z, 1, 12.0 * k, 0.3, 20.0)

	func _ev_hit(d: Dictionary, c: Unit, p: Vector2, rico: bool) -> void:
		var u := YareliFx._unit(w, d.get("u"))
		var emp := rico or bool(d.get("emp", false))
		var crit := bool(d.get("crit", false))
		var from: Vector2 = YareliFx._vec(d.get("o"), c.global_position if c != null else p + Vector2.LEFT * 100.0)
		var hp := YareliFx.hit_point(u) if u != null else p + Vector2(0, -30)
		var gp := YareliFx.ground(u) if u != null else p + Vector2(0, 24)
		var away := (gp - from).normalized() if gp.distance_to(from) > 1.0 else Vector2.RIGHT
		var big := 1.45 if crit else (0.75 if rico else 1.0)
		var vk := 1.0     # impacts are world-sized whatever her sprite (reviewer P1-V7)
		anim("hit", {"p": hp, "u": u.net_id if u != null else 0, "off": hp - u.global_position if u != null else Vector2.ZERO, "aim": away,
			"emp": emp, "big": big * vk, "dur": (0.24 if emp else 0.38) * (1.15 if crit else 1.0)})
		var z := maxf(gp.y - hp.y, 0.0)
		if emp:
			sparks(gp, z, away, 7.0 * big, 520.0, 1.1, HOT, 0.2)
			sparks(gp, z, away, 2.0 * big, 380.0, 1.4, CORAL, 0.26)
			steam(gp, z, 2.0 * big, 12.0 * big * vk)
		else:
			drops(gp, z, away, 14.0 * big, 70.0, 240.0, 1.3, 120.0, 340.0, 1.8, 3.2, big * vk)
			puffs(gp, z, 2.0 * big, 16.0 * big * vk, 0.4, 30.0)
			wet(gp + away * 10.0, 18.0 * big * vk, 0.8)
		if crit:
			ripple(gp, 40.0 * vk, 0.45)
			if u != null:
				u.hit_stop(0.04)

	func _ev_rico(d: Dictionary, c: Unit, p: Vector2) -> void:
		var from: Vector2 = YareliFx._vec(d.get("from"), p)
		var u := YareliFx._unit(w, d.get("u"))
		var to := u.global_position if u != null else p
		var aim := (to - from).normalized() if to.distance_to(from) > 1.0 else Vector2.RIGHT
		var at := from + Vector2(0, -28)
		anim("rico", {"p": at, "aim": aim, "dur": 0.24})
		if u != null:
			anim("target", {"u": u.net_id, "dur": 0.45, "emp": true})
		sparks(Vector2(from.x, from.y + 20.0), 48.0, aim, 5, 480.0, 0.7, HOT, 0.18)

	func _ev_overdrive(d: Dictionary, c: Unit) -> void:
		if c == null:
			return
		var k := YareliFx.size_k(c)
		var g := YareliFx.ground(c)
		if bool(d.get("on", false)):
			anim("od_on", {"u": c.net_id, "dur": 0.16, "sk": k})
		else:
			anim("od_off", {"u": c.net_id, "dur": 0.5})
			for side in [-1.0, 1.0]:
				var m := YareliFx.chamber(c, side)
				steam(Vector2(m.x, g.y), g.y - m.y, 3, 9.0 * k)

	func _ev_mount(c: Unit, p: Vector2) -> void:
		if c == null:
			return
		var k := YareliFx.size_k(c)
		var g := YareliFx.ground(c)
		anim("land", {"u": c.net_id, "dur": 0.55, "sk": k, "aim": Vector2.from_angle(c.face_angle)})
		var f := Vector2.from_angle(c.face_angle)
		for i in _n(16):
			var ang := i * TAU / 16.0 + rng.randf() * 0.3
			var o := Vector2(cos(ang) * 52.0, sin(ang) * 52.0 * GSQ) * k
			var out := Vector2(cos(ang), sin(ang))
			emit(DROP, g + o, 4.0, out * rng.randf_range(60.0, 150.0) * k, rng.randf_range(220.0, 380.0) * sqrt(k), 3.0,
				rng.randf_range(1.8, 2.9) * k, Color.WHITE, GRAV, 0.5)
		puffs(g - f * 40.0 * k, 6.0, 3, 20.0 * k, 0.5, 20.0)
		puffs(g + f * 40.0 * k, 6.0, 2, 18.0 * k, 0.5, 20.0)
		ripple(g, 80.0 * k, 0.55)
		ripple(g, 54.0 * k, 0.5, WATER, 0.08)
		wet(g, 52.0 * k, 0.9)

	func _ev_dismount(d: Dictionary, c: Unit, p: Vector2) -> void:
		var why := str(d.get("why", ""))
		var k := YareliFx.size_k(c)
		var g := YareliFx.ground(c) if c != null else p + Vector2(0, 30)
		var bp := YareliFx.sock(c, "board") if c != null else g - Vector2(0, 8)
		var f := Vector2.from_angle(c.face_angle) if c != null else Vector2.RIGHT
		var fs := Vector2(f.x, f.y * GSQ)
		if why == "recast":
			anim("dissolve", {"p": bp, "g": g, "aim": f, "dur": 0.6, "sk": k})
			for i in _n(12):
				var along := rng.randf_range(-1.0, 1.0)
				emit(DROP, g + fs * along * 55.0 * k, g.y - bp.y, Vector2(rng.randf_range(-50.0, 50.0), rng.randf_range(-30.0, 30.0)) * k,
					rng.randf_range(80.0, 190.0), 3.0, rng.randf_range(1.6, 2.6) * k, Color.WHITE, GRAV, 0.6)
			puffs(g, 4.0, 4, 22.0 * k, 0.55, 15.0)
			wet(g, 46.0 * k, 0.9)
			ripple(g, 64.0 * k, 0.5)
			return
		var big := 0.85 if why == "death" else 1.0
		anim("shatter", {"p": bp, "g": g, "aim": f, "dur": 0.9, "sk": k * big})
		var z := maxf(g.y - bp.y, 4.0)
		for i in _n(12):
			var v := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(80.0, 260.0) * k * big
			emit(SHARD, g + fs * rng.randf_range(-45.0, 45.0) * k, z, v, rng.randf_range(160.0, 420.0) * big, 1.3, rng.randf_range(6.0, 11.0) * k * big,
				[SHELL, SHELL_SH.lightened(0.2), WATER][i % 3], GRAV, 0.8, rng.randf() * TAU, rng.randf_range(-14.0, 14.0))
		drops(g, z, Vector2.RIGHT, 26.0 * big, 60.0, 260.0, PI, 260.0, 560.0, 1.8, 3.2, k * big)
		puffs(g, z, 5.0 * big, 26.0 * k, 0.65, 40.0)
		wet(g, 62.0 * k * big, 1.1)
		ripple(g, 100.0 * k * big, 0.6)
		ripple(g, 64.0 * k * big, 0.55, WATER, 0.1)
		if why == "destroyed":
			w.shake_at(p, 5.0)
			if c != null:
				c.hit_stop(0.05)

	func _ev_board_hit(d: Dictionary, c: Unit, p: Vector2) -> void:
		var k := YareliFx.size_k(c)
		var bp := YareliFx.sock(c, "board") if c != null else p + Vector2(0, 30)
		var g := YareliFx.ground(c) if c != null else bp + Vector2(0, 8)
		anim("board_hit", {"u": c.net_id if c != null else 0, "dur": 0.32, "sk": k, "aim": Vector2.from_angle(c.face_angle) if c != null else Vector2.RIGHT})
		drops(g, g.y - bp.y, Vector2.RIGHT, 5, 40.0, 140.0, PI, 120.0, 240.0, 1.4, 2.2, k)
		var at := bp + Vector2(YareliFx._num_side * 50.0 * k, 6.0)
		YareliFx._num_side = -YareliFx._num_side
		anim("num", {"p": at, "text": str(maxi(roundi(YareliFx._num_of(d.get("a"), 0.0)), 1)), "color": WATER, "glyph": true,
			"size": 14 + int(clampf(YareliFx._num_of(d.get("a"), 0.0) / 30.0, 0.0, 5.0)), "drift": -YareliFx._num_side * 14.0, "dur": 0.85})

	## Merulina being mended: foam-white water rising into the board, the coral ring flashing, her own number.
	func _ev_heal(c: Unit, p: Vector2, amount: float, delay: float) -> void:
		var k := YareliFx.size_k(c)
		var bp := YareliFx.sock(c, "board") if c != null else p + Vector2(0, 30)
		anim("heal", {"u": c.net_id if c != null else 0, "dur": 0.75, "delay": delay, "sk": k})
		var g := YareliFx.ground(c) if c != null else bp + Vector2(0, 8)
		for i in _n(8):
			emit(RISE, g + Vector2(rng.randf_range(-46.0, 46.0), rng.randf_range(-6.0, 6.0) * GSQ) * k, 2.0, Vector2.ZERO, rng.randf_range(60.0, 120.0),
				rng.randf_range(0.45, 0.7), rng.randf_range(1.8, 2.8) * k, FOAM_HEAL, -40.0, 0.0, 0.0, 0.0, c.net_id if c != null else 0, delay + rng.randf() * 0.2)
		if amount >= 0.5:
			anim("num", {"p": bp + Vector2(54.0 * k, -4.0), "text": "+%d" % roundi(amount), "color": FOAM, "glyph": true, "size": 16,
				"delay": delay, "dur": 0.85})

	func _ev_guardian(d: Dictionary, c: Unit, p: Vector2) -> void:
		if c == null:
			return
		var from: Vector2 = YareliFx._vec(d.get("from"), p)
		anim("guardian", {"u": c.net_id, "from": from, "dur": 0.9, "a": YareliFx._num_of(d.get("a"), 0.0)})
		drops(from + Vector2(0, 20), 30.0, Vector2.RIGHT, 8, 40.0, 140.0, PI, 160.0, 300.0, 1.6, 2.4)
		ripple(from + Vector2(0, 20), 40.0, 0.45)
		anim("num", {"p": p + Vector2(0, c.bar_top() - 48.0), "text": "Guardian", "color": FOAM, "size": 15, "delay": 0.3, "dur": 0.85})
		if YareliFx._num_of(d.get("a"), 0.0) > 0.5:
			_ev_heal(c, p, YareliFx._num_of(d.get("a"), 0.0), 0.34)

	func _ev_snare_cast(d: Dictionary, c: Unit, p: Vector2) -> void:
		var aim: Vector2 = YareliFx._vec(d.get("dir"), Vector2.RIGHT).normalized()
		var at := p
		if c != null:
			var b := YareliFx.sock(c, "bubble")
			if b.distance_to(p) < 140.0:
				at = b
		anim("pinch", {"p": at, "aim": aim, "dur": 0.34})
		var g := Vector2(at.x, YareliFx.ground(c).y if c != null else at.y + 60.0)
		drops(g, maxf(g.y - at.y, 0.0), aim, 6, 90.0, 220.0, 0.7, 80.0, 200.0, 1.5, 2.4)
		if str(d.get("mode", "")) == "lock" and int(YareliFx._num_of(d.get("u"), 0.0)) != 0:
			anim("target", {"u": int(YareliFx._num_of(d.get("u"), 0.0)), "dur": 0.5, "emp": false})

	func _ev_snare_hit(d: Dictionary, p: Vector2) -> void:
		var u := YareliFx._unit(w, d.get("u"))
		if u == null:
			return
		anim("encase", {"u": u.net_id, "dur": 0.42})
		var g := YareliFx.ground(u)
		var wr: Array = YareliFx.wrap_of(u)
		drops(g, g.y - (u.global_position.y + float(wr[0].y)), Vector2.RIGHT, 12, 80.0, 210.0, PI, 120.0, 280.0, 1.6, 2.6)
		ripple(g, u.radius * 1.6 + 20.0, 0.5)
		wet(g, u.radius * 0.9 + 10.0, 0.9)

	func _ev_pop(p: Vector2) -> void:
		anim("pop", {"p": p, "dur": 0.4})
		drops(p + Vector2(0, 40), 40.0, Vector2.RIGHT, 10, 70.0, 190.0, PI, 80.0, 220.0, 1.5, 2.5)
		puffs(p + Vector2(0, 40), 40.0, 2, 18.0, 0.4, 10.0)
		ripple(p + Vector2(0, 40), 38.0, 0.4)

	func _ev_burst(d: Dictionary, p: Vector2) -> void:
		var r := YareliFx._num_of(d.get("r"), 300.0)
		anim("burst", {"p": p, "r": r, "dur": 1.1})
		w.shake_at(p, 9.0)
		for i in _n(40):
			var ang := rng.randf() * TAU
			var out := rng.randf_range(0.2, 1.4) * r
			emit(DROP, p + Vector2(cos(ang), sin(ang) * GSQ) * out * 0.3, rng.randf_range(30.0, r * 0.6), Vector2(cos(ang), sin(ang)) * out * 1.3,
				rng.randf_range(260.0, 620.0), 3.0, rng.randf_range(2.6, 4.6), Color.WHITE, GRAV * 1.1, 0.25, 0.0, 0.0, 0, rng.randf() * 0.25)
		for i in _n(8):
			var ang := rng.randf() * TAU
			emit(FOAM_P, p + Vector2(cos(ang), sin(ang) * GSQ) * r * 0.3, r * rng.randf_range(0.35, 0.75), Vector2(cos(ang), sin(ang)) * 60.0, 30.0,
				rng.randf_range(0.7, 1.0), rng.randf_range(26.0, 40.0), FOAM, 0.0, 1.5, float(i % 2), 0.0, 0, 0.12)
		ripple(p, r * 1.6, 0.7)
		ripple(p, r * 1.05, 0.6, WATER, 0.12)
		wet(p, r * 0.7, 1.6)
		var hit = d.get("v")
		if hit is Array or hit is PackedInt32Array or hit is PackedFloat32Array or hit is PackedInt64Array:
			var n := 0
			for id in hit:
				var victim := YareliFx._unit(w, id)
				if n < 12 and victim != null:
					n += 1
					anim("knock", {"u": victim.net_id, "dur": 0.65})
					victim.hit_stop(0.06)

	# --------------------------------------------------------------- update --
	func _process(delta: float) -> void:
		if w == null or not is_instance_valid(w) or ground == null:
			return
		if YareliFx.off:
			for cv in [ground, ground_lit, body, glow, top]:
				cv.visible = false
			return
		if YareliFx.profile:
			YareliFx.prof_ms = YareliFx._acc_us / 1000.0
			YareliFx._acc_us = 0
			YareliFx.prof_peak = maxi(YareliFx.prof_peak, pn)
		var t0 := Time.get_ticks_usec() if YareliFx.profile else 0
		delta = minf(delta, 0.05)
		clock += delta
		marks.clear()
		var seen := 0
		var on_screen := 0
		var lively := false
		for c in w.champions.values():
			if not is_instance_valid(c) or not YareliKit.is_yareli(c):
				continue
			var v := YareliFx._v(c)
			if v.is_empty():
				continue
			seen += 1
			if YareliFx._shown(c) and w.on_screen(c.global_position, 300.0):
				on_screen += 1
			if _tend(c, v, delta):
				lively = true
			_gather_marks(c, v)
		lod = clampf(2.0 / maxf(on_screen, 1.0), 0.35, 1.0)
		if riders.size() > seen:
			for id in riders.keys():
				var c = w.entities.get(id)
				if not is_instance_valid(c) or not YareliKit.is_yareli(c):
					riders.erase(id)
		_pop_shells()
		_step(delta)
		var i := 0
		while i < anims.size():
			var a: Dictionary = anims[i]
			a.t = float(a.t) + delta
			if float(a.t) >= float(a.dur):
				anims.remove_at(i)
				continue
			i += 1
		for id in trails.keys():
			if clock - float(trails[id][1]) > 1.0:
				trails.erase(id)
		lively = lively or pn > 0 or not anims.is_empty() or not marks.is_empty()
		if lively or busy:        # one more redraw after it all ended, to clear it
			ground.queue_redraw()
			ground_lit.queue_redraw()
			body.queue_redraw()
			glow.queue_redraw()
			top.queue_redraw()
		busy = lively
		if YareliFx.profile:
			YareliFx._prof("update", t0)

	func _kill(i: int) -> void:
		pn -= 1
		if i == pn:
			return
		pk[i] = pk[pn]
		pp[i] = pp[pn]
		pv[i] = pv[pn]
		pz[i] = pz[pn]
		pvz[i] = pvz[pn]
		pg[i] = pg[pn]
		pdr[i] = pdr[pn]
		pa[i] = pa[pn]
		pl[i] = pl[pn]
		ps[i] = ps[pn]
		pr[i] = pr[pn]
		pw[i] = pw[pn]
		pc[i] = pc[pn]
		pf[i] = pf[pn]
		plast[i] = plast[pn]

	func _step(delta: float) -> void:
		var i := 0
		while i < pn:
			var age := pa[i] + delta
			if age >= pl[i]:
				_kill(i)
				continue
			pa[i] = age
			if age < 0.0:
				i += 1
				continue
			if pf[i] != 0:
				var u := YareliFx._unit(w, pf[i])
				if u != null:
					if plast[i].is_finite():
						pp[i] += u.global_position - plast[i]
					plast[i] = u.global_position
			var v := pv[i]
			if pdr[i] > 0.0:
				v *= maxf(1.0 - pdr[i] * delta, 0.0)
				pv[i] = v
			pp[i] += v * delta
			var g := pg[i]
			if g != 0.0 or pvz[i] != 0.0:
				pvz[i] -= g * delta
				pz[i] += pvz[i] * delta
				if pz[i] <= 0.0 and g > 0.0:
					var kind := pk[i]
					if kind == DROP:
						if ps[i] > 1.4 and rng.randf() < 0.6:
							emit(SPLASH, pp[i], 0.0, Vector2.ZERO, 0.0, 0.2, ps[i] * 2.6, pc[i], 0.0, 0.0, rng.randf() * TAU)
						if ps[i] > 2.3 and rng.randf() < 0.3:
							wet(pp[i], ps[i] * 2.6, 0.6)
						_kill(i)
						continue
					if kind == SHARD and pvz[i] < -90.0:
						pvz[i] = -pvz[i] * 0.32
						pv[i] *= 0.5
						pw[i] *= 0.5
						pz[i] = 0.0
					else:
						pz[i] = 0.0
						pvz[i] = 0.0
						pg[i] = 0.0
						pv[i] *= 0.4
						pw[i] = 0.0
			if pw[i] != 0.0:
				pr[i] += pw[i] * delta
			i += 1

	## One Yareli, once a frame: the fades of her lasting looks, Merulina's health as the bars show it, her wake,
	## her board's sounds, her death / respawn / recall / summon moments. True while anything of hers is to be drawn.
	func _tend(c: Champion, v: Dictionary, delta: float) -> bool:
		var r: YareliFx.Rider = riders.get(c.net_id)
		if r == null:
			r = YareliFx.Rider.new()
			r.dead = c.dead
			riders[c.net_id] = r
		var shown := YareliFx._shown(c)
		var riding := bool(v.get("mounted", false))
		var sk := YareliFx.size_k(c)
		r.sk = sk
		if c.dead != r.dead:
			r.dead = c.dead
			if w.on_screen(c.global_position, 400.0):
				var g := YareliFx.ground(c)
				if c.dead and not r.mounted:
					anim("die", {"p": g, "dur": 0.8, "sk": sk})
					drops(g, 40.0 * sk, Vector2.RIGHT, 18, 50.0, 200.0, PI, 180.0, 380.0, 1.8, 3.0, sk)
					wet(g, 44.0 * sk, 1.4)
					ripple(g, 70.0 * sk, 0.6)
				elif not c.dead:
					anim("respawn", {"p": g, "dur": 0.75, "sk": sk})
					drops(g, 10.0, Vector2.RIGHT, 16, 40.0, 170.0, PI, 300.0, 520.0, 1.8, 3.0, sk)
					ripple(g, 80.0 * sk, 0.6)
					wet(g, 40.0 * sk, 1.0)
		r.alpha = c.modulate.a if shown else 0.0
		r.over = move_toward(r.over, 1.0 if shown and YareliFx._num_of(v.get("shots"), 0.0) > 0.5 else 0.0, delta * 5.0)
		r.flow = move_toward(r.flow, 1.0 if shown and bool(v.get("flow", false)) else 0.0, delta * 3.0)
		r.guard_left = YareliFx._num_of(v.get("guard_until"), 0.0) - w.time
		r.guard = move_toward(r.guard, 1.0 if shown and r.guard_left > 0.0 else 0.0, delta * 4.0)
		var frac := clampf(YareliFx._num_of(v.get("board_hp"), 0.0) / maxf(YareliFx._num_of(v.get("board_max"), 1.0), 1.0), 0.0, 1.0) if riding else 0.0
		if frac > r.ghost or not r.mounted:
			r.ghost = frac
		if frac < r.frac - 0.0005:
			r.ghost_hold = 0.35
		r.frac = frac
		r.ghost_hold -= delta
		if r.ghost_hold <= 0.0:
			r.ghost = move_toward(r.ghost, frac, delta * 0.9)
		r.flash = maxf(r.flash - delta / 0.25, 0.0)
		r.heal_flash = maxf(r.heal_flash - delta / 0.5, 0.0)
		r.mounted = riding
		while not r.wake_t.is_empty() and clock - r.wake_t[0] > YareliFx.Rider.WAKE_LIFE:
			r.drop_wake()
		# W's summon: the on-foot cast_w clip began - water spirals up into the board under her feet
		var cn := ""
		if c.shown_clip is Dictionary:
			cn = str((c.shown_clip as Dictionary).get("name", ""))
		if shown and cn == "cast_w" and r.clip != "cast_w" and not riding:
			anim("summon", {"u": c.net_id, "dur": 0.34, "sk": sk})
		r.clip = cn
		r.riding_shown = shown and riding
		if shown and riding:
			_ride(c, r, YareliFx._track(c), delta)
		else:
			r.tail_on = false
			r.still = 0.0
			r.from_rest = true
			r.cruise = 0.0
			if shown and r.flow > 0.0:
				YareliFx._track(c)
		var g2 := YareliFx.ground(c)
		if shown and r.over > 0.0:
			r.spark += delta * 8.0
			while r.spark >= 1.0:
				r.spark -= 1.0
				var m := YareliFx.chamber(c, 1.0 if rng.randf() < 0.5 else -1.0)
				emit(SPARK, Vector2(m.x, g2.y), g2.y - m.y, Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-20.0, 10.0)), rng.randf_range(60.0, 140.0),
					rng.randf_range(0.2, 0.4), rng.randf_range(1.0, 1.6), HOT if rng.randf() < 0.75 else CORAL, 200.0, 1.0)
			r.puff += delta * 4.0          # every 0.25 s a wisp of steam from both chambers
			while r.puff >= 1.0:
				r.puff -= 1.0
				for side in [-1.0, 1.0]:
					var m := YareliFx.chamber(c, side)
					emit(STEAM, Vector2(m.x, g2.y), g2.y - m.y, Vector2(side * rng.randf_range(4.0, 16.0), 0.0), rng.randf_range(50.0, 80.0),
						rng.randf_range(0.5, 0.7), 7.0 * sk, STEAM_C, 0.0, 1.5, float(rng.randi() % 2))
		var recalling := shown and (c.flags & Unit.F_RECALL) != 0
		r.recall = move_toward(r.recall, 1.0 if recalling else 0.0, delta * 2.0)
		if recalling:
			r.rise += delta * 12.0
			while r.rise >= 1.0:
				r.rise -= 1.0
				var ang := rng.randf() * TAU
				emit(RISE, g2 + Vector2(cos(ang), sin(ang) * GSQ) * rng.randf_range(20.0, 46.0) * sk, 2.0, Vector2.ZERO, rng.randf_range(5.0, 20.0) * sk,
					rng.randf_range(0.8, 1.2), rng.randf_range(1.6, 2.6) * sk, WATER, -150.0 * sk, 0.0, 0.0, 0.0, c.net_id)
		return shown and (riding or r.over > 0.0 or r.flow > 0.0 or r.guard > 0.0 or r.recall > 0.0) or not r.wake_t.is_empty()

	## She is riding: the board's shadow, the wake from the vents, spray, the board's sounds. Placed by the board's
	## sockets (its length) and by the way she travels (its heading: the sheet's board snaps between drawn rows).
	func _ride(c: Champion, r: YareliFx.Rider, m: YareliFx.Motion, delta: float) -> void:
		var top := maxf(YareliFx._num_of(c.stats.get("move_speed"), 345.0), 120.0)
		var k := clampf(m.speed / top, 0.0, 1.3)
		var sk := r.sk
		if m.gen != r.gen:
			# the tracker started over (a jump, a respawn, a lost stretch on a guest): the wake does not bridge it
			r.gen = m.gen
			r.clear_wake()
			r.quiet = clock + QUIET
			r.from_rest = true
			r.cruise = 0.0
		var quiet := clock < r.quiet
		var f := Vector2.from_angle(m.head)
		var fs := Vector2(f.x, f.y * GSQ)                 # along the board, on the ground as the camera sees it
		var ls := Vector2(f.y, -f.x * GSQ)                # to her left, likewise
		# the board as drawn: its nose / tail and its vents dropped to the water under them (the sheet rows snap the
		# board between headings; the wake and the shadow follow the drawing, the spray follows the travel)
		var nose := YareliFx.ground_under(c, "board_nose")
		var tg := YareliFx.ground_under(c, "board_tail")
		var vlg := YareliFx.ground_under(c, "vent_l")
		var vrg := YareliFx.ground_under(c, "vent_r")
		var g := (nose + tg) * 0.5
		var along := nose - tg
		var hl := clampf(along.length() * 0.5, 20.0 * sk, 95.0 * sk)
		var tail := (vlg + vrg) * 0.5
		r.board_c = g
		r.board_dir = along.normalized() if along.length() > 4.0 else fs
		r.board_hl = hl
		r.nose_g = nose
		r.tail_g = tg
		r.k = k
		r.accel = m.accel
		r.tail = tail
		r.tail_k = minf(k, 1.0)
		r.tail_on = k > 0.12
		r.side = (vlg - vrg) * 0.5 if vlg.distance_to(vrg) > 2.0 else ls * 7.0 * sk
		if r.tail_on and (r.wake_p.is_empty() or r.wake_p[r.wake_p.size() - 1].distance_to(tail) > 12.0 * sk):
			if r.wake_p.size() >= YareliFx.Rider.WAKE_N:
				r.drop_wake()
			r.wake_p.append(tail)
			r.wake_t.append(clock)
			r.wake_k.append(minf(k, 1.0))
		var vl := tail + r.side
		var vr := tail - r.side
		var hz := maxf(g.y - YareliFx.sock(c, "vent_l").y, 6.0)
		if k > 0.3:
			r.bead += delta * 16.0 * k
			while r.bead >= 1.0:
				r.bead -= 1.0
				emit(BEAD, tail + ls * rng.randf_range(-10.0, 10.0) * sk, 0.0, -fs * rng.randf_range(10.0, 40.0) + ls * rng.randf_range(-30.0, 30.0), 0.0,
					rng.randf_range(0.5, 0.8), rng.randf_range(3.0, 5.5) * sk, FOAM, 0.0, 2.0)
		if k > 0.45 and not quiet:
			r.spray += delta * (5.0 + 24.0 * (k - 0.45))
			while r.spray >= 1.0:
				r.spray -= 1.0
				var from := vl if rng.randf() < 0.5 else vr
				emit(DROP, from, hz * 0.5, -fs * rng.randf_range(30.0, 110.0) + ls * rng.randf_range(-50.0, 50.0), rng.randf_range(60.0, 140.0), 3.0,
					rng.randf_range(1.3, 2.2) * sk, Color.WHITE, GRAV, 0.5)
				if rng.randf() < 0.4:
					emit(FOAM_P, from, 4.0, -fs * 30.0, 10.0, rng.randf_range(0.35, 0.55), rng.randf_range(7.0, 11.0) * sk, FOAM, 0.0, 3.0, float(rng.randi() % 2))
		if m.accel > 300.0 and k > 0.1 and not quiet:
			r.jet += delta * 18.0
			while r.jet >= 1.0:
				r.jet -= 1.0
				var from := vl if rng.randf() < 0.5 else vr
				emit(MIST, from, hz, -fs * rng.randf_range(60.0, 140.0), 0.0, rng.randf_range(0.18, 0.3), rng.randf_range(6.0, 10.0) * sk, WATER, 0.0, 4.0)
		if absf(m.carve) > YareliFx.BANK_CARVE and absf(m.turn) > YareliFx.Motion.CALM and k > 0.3 and not quiet:
			# a carve throws a sheet of water to the outside of the turn (turning to her right: that is her left)
			var out := ls * signf(m.carve)
			r.carve += delta * clampf(absf(m.carve) / 1.9, 0.2, 1.0) * minf(k, 1.0) * 140.0
			while r.carve >= 1.0:
				r.carve -= 1.0
				var from := g - fs * rng.randf_range(-10.0, 50.0) * sk + out * 12.0 * sk
				emit(DROP, from, hz * 0.4, out * rng.randf_range(130.0, 330.0) - fs * rng.randf_range(0.0, 80.0), rng.randf_range(90.0, 250.0), 3.0,
					rng.randf_range(1.8, 3.2) * sk, Color.WHITE, GRAV, 0.5)
				if rng.randf() < 0.35:
					emit(FOAM_P, from + out * rng.randf_range(6.0, 26.0), 4.0, out * rng.randf_range(40.0, 110.0), 10.0, rng.randf_range(0.35, 0.6),
						rng.randf_range(8.0, 14.0) * sk, FOAM, 0.0, 3.0, float(rng.randi() % 2))
		if k > 0.6:
			r.fast_at = clock
		if not quiet and m.accel < -900.0 and clock - r.fast_at < 0.3 and clock - r.splash_at > 0.6:
			# a hard brake - a stop, an arrival, the brake before a hook - throws a wall of water ahead of the nose
			r.splash_at = clock
			anim("brake", {"p": nose, "aim": fs, "dur": 0.45, "sk": sk})
			for i in _n(26):
				var across := rng.randf_range(-1.0, 1.0)
				emit(DROP, nose + ls * across * 24.0 * sk, hz * 0.3, fs * rng.randf_range(130.0, 380.0) * (1.0 - 0.4 * absf(across)) + ls * across * 170.0,
					rng.randf_range(120.0, 310.0), 3.0, rng.randf_range(2.0, 3.8) * sk, Color.WHITE, GRAV, 0.5)
			for i in _n(7):
				emit(FOAM_P, nose + ls * rng.randf_range(-30.0, 30.0) * sk + fs * rng.randf_range(0.0, 30.0), 6.0, fs * rng.randf_range(50.0, 150.0), 20.0,
					rng.randf_range(0.4, 0.65), rng.randf_range(10.0, 16.0) * sk, FOAM, 0.0, 3.0, float(i % 2))
			ripple(nose, 46.0 * sk, 0.45)
			if clock - r.s_stop > 0.7:
				r.s_stop = clock
				_say(c, "board_stop", -14.0)
		if k < 0.1:
			r.still += delta
			r.cruise = 0.0
			if r.still > 0.12:
				r.from_rest = true
		else:
			r.still = 0.0
		if r.from_rest and k > 0.15 and m.accel > 450.0:
			r.from_rest = false
			if clock - r.s_accel > 0.9 and not quiet:
				r.s_accel = clock
				_say(c, "board_accel", -15.0)
		if absf(m.carve) > 1.2 and k > 0.4 and clock - r.s_carve > 0.9 and not quiet:
			r.s_carve = clock
			_say(c, "board_carve", -16.0)
		if k > 0.7 and absf(m.carve) < 0.35:
			r.cruise += delta
			if r.cruise > 1.0 and clock - r.s_glide > 2.6 and clock - r.s_accel > 0.8 and clock - r.s_carve > 0.6 and not quiet:
				r.s_glide = clock
				_say(c, "board_glide", -17.0)
		else:
			r.cruise = 0.0

	## A movement sound, played here only (a little quieter for somebody else's Yareli).
	func _say(c: Champion, sound: String, volume: float) -> void:
		if YareliFx.trace.is_valid():
			YareliFx.trace.call({"k": "sound", "sound": sound, "c": c.net_id})
		if w.ended or not w.on_screen(c.global_position, 500.0):
			return
		w._play_sound({"char": c.char_id, "file": "sfx/%s.wav" % sound, "pos": c.global_position,
			"volume": volume - (0.0 if c == w.local_champion else 4.0), "pitch": 1.0, "pitch_var": 0.06})

	## The units that carry a Sea Snare of this Yareli and can be seen here.
	func _gather_marks(c: Champion, v: Dictionary) -> void:
		var sn = v.get("snared")
		if not (sn is Dictionary) or (sn as Dictionary).is_empty():
			return
		var now := w.time
		for id in sn:
			var e = sn[id]
			var u := YareliFx._unit(w, id)
			if u == null or not (e is Dictionary) or not YareliFx._shown(u) or u.modulate.a < 0.3 or not u.visible_to(w.local_team):
				continue
			var left := YareliFx._num_of(e.get("until"), 0.0) - now
			if left <= 0.0 or marks.size() >= 24:
				continue
			var nth := 0
			for other in marks:
				if other[0] == u:
					nth += 1
			var slow := YareliFx._num_of(e.get("slow"), 0.0) - now
			marks.append([u, c, left, slow, nth])
			if slow > 0.0:
				shells[u.net_id] = true

	## A water shell whose slow ran out bursts.
	func _pop_shells() -> void:
		if shells.is_empty():
			return
		var still := {}
		for mk in marks:
			if float(mk[3]) > 0.0:
				still[(mk[0] as Unit).net_id] = true
		for id in shells.keys():
			if still.has(id):
				continue
			shells.erase(id)
			var u := YareliFx._unit(w, id)
			if u != null and YareliFx._shown(u):
				var wr: Array = YareliFx.wrap_of(u)
				var g := YareliFx.ground(u)
				drops(g, g.y - (u.global_position.y + float(wr[0].y)), Vector2.RIGHT, 10, 60.0, 170.0, PI, 60.0, 200.0, 1.5, 2.4)
				anim("pop", {"p": u.global_position + Vector2(wr[0]), "dur": 0.32, "r": float(wr[1])})

	# ------------------------------------------------------- drawing: ground --
	func _draw_ground(n: Node2D) -> void:
		if YareliFx.mute.has("ground"):
			return
		var t0 := Time.get_ticks_usec() if YareliFx.profile else 0
		for id in riders:
			var r: YareliFx.Rider = riders[id]
			if r.riding_shown and r.alpha > 0.0:
				# Merulina's shadow on the ground, under her nose and tail sockets. The engine already lays a round
				# shadow under her middle (sprite "shadow": true): then only the board's ends are added, so the middle
				# is not darkened twice; without it the whole board.
				var ang := (r.nose_g - r.tail_g).angle()
				var lx := r.nose_g.distance_to(r.tail_g) * 0.5 + 6.0 * r.sk
				var ly := 9.0 * r.sk
				var c3 := YareliFx._unit(w, id)
				if c3 != null and c3.sprite_info != null and bool(c3.sprite_info.get("shadow", false)):
					for e in [-1.0, 1.0]:
						var at := r.board_c.lerp(r.nose_g if e > 0.0 else r.tail_g, 0.72)
						YareliFx.pool(n, at, lx * 0.42, ly, Color(0.0, 0.03, 0.05, 0.4 * r.alpha), ang)
				else:
					YareliFx.pool(n, r.board_c, lx, ly * 1.45, Color(0.0, 0.03, 0.05, 0.42 * r.alpha), ang)
					YareliFx.pool(n, r.board_c, lx * 0.6, ly * 0.8, Color(0.0, 0.02, 0.04, 0.3 * r.alpha), ang)
			if not YareliFx.mute.has("wake"):
				_draw_wake(n, r)
			if r.recall > 0.01 and r.alpha > 0.0:
				var c2 := YareliFx._unit(w, id)
				if c2 != null:
					_draw_recall(n, c2, r)
		var wt := [YareliFx.tex("wet"), YareliFx.tex("wet2")]
		var puff := [YareliFx.tex("puff"), YareliFx.tex("puff2")]
		var ring := YareliFx.tex("ring")
		# bucketed by texture so consecutive rects batch into one draw call (the old interleaved order cost one call
		# per particle whenever the texture changed)
		var b_w0 := PackedInt32Array()
		var b_w1 := PackedInt32Array()
		var b_rp := PackedInt32Array()
		var b_b0 := PackedInt32Array()
		var b_b1 := PackedInt32Array()
		var b_sh := PackedInt32Array()
		for i in pn:
			if pa[i] < 0.0:
				continue
			var kind := pk[i]
			if kind == WET:
				if posmod(int(pr[i]), 2) == 0:
					b_w0.append(i)
				else:
					b_w1.append(i)
			elif kind == RIPPLE:
				b_rp.append(i)
			elif kind == BEAD:
				if posmod(int(pr[i]), 2) == 0:
					b_b0.append(i)
				else:
					b_b1.append(i)
			elif (kind == DROP and pz[i] > 10.0 and ps[i] > 2.6) or (kind == SHARD and pz[i] > 2.0):
				b_sh.append(i)
		for g in 2:
			var tw: Texture2D = wt[g]
			for i in (b_w0 if g == 0 else b_w1):
				var f := pa[i] / pl[i]
				var a := 1.0 - _ease_in(f, 2.2)
				var s := ps[i] * (0.85 + 0.15 * minf(f * 6.0, 1.0))
				n.draw_texture_rect(tw, Rect2(pp[i].x - s, pp[i].y - s * GSQ, s * 2.0, s * 2.0 * GSQ), false, Color(1.0, 1.0, 1.0, a))
		for i in b_rp:
			var f := pa[i] / pl[i]
			var r2 := ps[i] * YareliFx.ease_out(f)
			var a2 := (1.0 - f) * (1.0 - f)
			n.draw_texture_rect(ring, Rect2(pp[i].x - r2, pp[i].y - r2 * GSQ, r2 * 2.0, r2 * 2.0 * GSQ), false, Color(pc[i], 0.9 * a2))
		for g in 2:
			var tb: Texture2D = puff[g]
			for i in (b_b0 if g == 0 else b_b1):
				var f := pa[i] / pl[i]
				var bs := ps[i] * (1.0 + 1.0 * f)
				n.draw_texture_rect(tb, Rect2(pp[i].x - bs, pp[i].y - bs * GSQ, bs * 2.0, bs * 2.0 * GSQ), false, Color(FOAM, 0.7 * (1.0 - f)))
		for i in b_sh:
			var k := 1.4 if pk[i] == DROP else 1.2
			YareliFx.pool(n, pp[i], ps[i] * k, ps[i] * k * GSQ, Color(0.0, 0.05, 0.08, 0.3))
		for a3 in anims:
			if float(a3.t) >= 0.0:
				_anim(n, a3, 0)
		for mk in marks:
			_draw_mark_water(n, mk, false)
		if YareliFx.profile:
			YareliFx._prof("ground", t0)

	func _draw_ground_lit(n: Node2D) -> void:
		if YareliFx.mute.has("ground_lit"):
			return
		var t0 := Time.get_ticks_usec() if YareliFx.profile else 0
		var caus := YareliFx.tex("caustic")
		for id in riders:
			var r: YareliFx.Rider = riders[id]
			if not r.riding_shown or r.alpha <= 0.0:
				continue
			# light from the vents on the water, and caustics under the young wake
			var push := clampf(r.accel / 1200.0, 0.0, 1.0)
			# (only while the vents push: standing, the board's shadow is not washed out by its own light)
			YareliFx.pool(n, r.tail, 22.0 * r.sk, 22.0 * r.sk * GSQ, Color(WATER, (0.1 + 0.3 * push) * r.alpha * minf(r.k * 1.5, 1.0)))
			YareliFx.pool(n, r.board_c, r.board_hl * 1.1, 20.0 * r.sk, Color(WATER, 0.07 * r.alpha * minf(r.k * 1.5, 1.0)), r.board_dir.angle())
			var count := r.wake_p.size()
			if count >= 2:
				var cs := PackedVector2Array()
				var ca := PackedFloat32Array()
				for i in range(maxi(count - 7, 0), count):
					cs.append(r.wake_p[i])
					ca.append(r.wake_k[i] * (1.0 - clampf((clock - r.wake_t[i]) / YareliFx.Rider.WAKE_LIFE, 0.0, 1.0)))
				if r.tail_on:
					cs.append(r.tail)
					ca.append(r.tail_k)
				_caustic_band(n, caus, cs, ca, 18.0 * r.sk, Color(FOAM, 0.4 * r.alpha))
		for a in anims:
			if float(a.t) >= 0.0:
				_anim(n, a, 3)
		if YareliFx.profile:
			YareliFx._prof("ground_lit", t0)

	## Caustic light along a path (`half` wide, faded by `al`), the texture scrolling with the clock.
	func _caustic_band(n: CanvasItem, caus: Texture2D, pts: PackedVector2Array, al: PackedFloat32Array, half: float, col: Color) -> void:
		var count := pts.size()
		if count < 2:
			return
		var verts := PackedVector2Array()
		var cols := PackedColorArray()
		var uvs := PackedVector2Array()
		var idx := PackedInt32Array()
		var shift := Vector2(clock * 0.07, clock * 0.05)
		for i in count:
			var along := pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
			var side := along.orthogonal().normalized() * half * (0.6 + 0.6 * float(i) / count) if along.length_squared() > 0.01 else Vector2.UP * half
			side.y *= GSQ
			for s in [1.0, -1.0]:
				var p: Vector2 = pts[i] + side * s
				verts.append(p)
				uvs.append(p / 96.0 + shift)
				cols.append(Color(col, col.a * al[i]))
		for i in count - 1:
			var k := i * 2
			idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
		RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, verts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), caus.get_rid())

	## The wake: a sheet of water between two foam edges from the vents, spreading and fading with age, wider and
	## longer the faster she goes; a churned foam line down its middle near the board.
	func _draw_wake(n: CanvasItem, r: YareliFx.Rider) -> void:
		var laid := r.wake_p.size()
		var count := laid + (1 if r.tail_on and laid > 0 else 0)
		if count < 2 or r.alpha <= 0.0:
			return
		var path := r.wake_p.duplicate()
		if count > laid:
			path.append(r.tail)
		var a_rail := PackedVector2Array()
		var b_rail := PackedVector2Array()
		var a2 := PackedVector2Array()
		var b2 := PackedVector2Array()
		var sheet := PackedColorArray()
		var edge := PackedColorArray()
		var edge2 := PackedColorArray()
		var mid := PackedColorArray()
		a_rail.resize(count)
		b_rail.resize(count)
		a2.resize(count)
		b2.resize(count)
		sheet.resize(count)
		edge.resize(count)
		edge2.resize(count)
		mid.resize(count)
		for i in count:
			var born := r.wake_t[i] if i < laid else clock
			var k := r.wake_k[i] if i < laid else r.tail_k
			var age := clampf((clock - born) / YareliFx.Rider.WAKE_LIFE, 0.0, 1.0)
			var along := path[mini(i + 1, count - 1)] - path[maxi(i - 1, 0)]
			var g := Vector2(along.x, along.y / GSQ)
			var side := Vector2(-g.y, g.x * GSQ) / maxf(g.length(), 0.001)
			var spread := (6.0 + 34.0 * age) * (0.55 + 0.45 * k) * r.sk * (1.0 + 0.1 * sin(born * 11.0 - clock * 6.0))
			var a := pow(1.0 - age, 1.3) * k * r.alpha
			a_rail[i] = path[i] + side * spread
			b_rail[i] = path[i] - side * spread
			a2[i] = path[i] + side * (spread + 4.0 * r.sk)
			b2[i] = path[i] - side * (spread + 4.0 * r.sk)
			sheet[i] = Color(WATER.lerp(DEEP, 0.3), 0.32 * a)
			edge[i] = Color(FOAM, 0.92 * a)
			edge2[i] = Color(FOAM, 0.35 * a * (1.0 - age))
			mid[i] = Color(FOAM, 0.6 * a * (1.0 - age))
		YareliFx.strip(n, a_rail, b_rail, sheet)
		n.draw_polyline_colors(a_rail, edge, 2.4 * r.sk)
		n.draw_polyline_colors(b_rail, edge, 2.4 * r.sk)
		n.draw_polyline_colors(a2, edge2, 1.2 * r.sk)
		n.draw_polyline_colors(b2, edge2, 1.2 * r.sk)
		n.draw_polyline_colors(path, mid, 3.0 * r.sk)

	## The Guardian attack speed: a small foam-cyan ring lying ON the board deck (inside her silhouette, the `board`
	## socket; on foot between her feet) that empties clockwise over its 5 seconds; coral only as the leading bead.
	## Never a red/coral ring round her feet: that is the engine's enemy ring.
	func _draw_guard_ring(n: CanvasItem, c: Unit, r: YareliFx.Rider) -> void:
		var at := YareliFx.sock(c, "board")
		var rad := 15.0 * r.sk
		var a := r.guard * r.alpha
		var end := -PI * 0.5 + TAU * clampf(r.guard_left / 5.0, 0.0, 1.0)
		YareliFx.oval(n, at, rad, Color(INK, 0.55 * a), 4.5)
		YareliFx.oval(n, at, rad, Color(WATER, 0.3 * a), 2.2)
		YareliFx.oval(n, at, rad, Color(FOAM_HEAL, a), 2.4, GSQ, -PI * 0.5, end)
		YareliFx.dot(n, at + Vector2(cos(end) * rad, sin(end) * rad * GSQ), 2.6, Color(HEAL_BEAD, a))

	## Recall: a slow ring of water turning round her, rising droplets (particles) and a faint pool.
	func _draw_recall(n: CanvasItem, c: Unit, r: YareliFx.Rider) -> void:
		var at := YareliFx.ground(c)
		var rad := 48.0 * r.sk
		var a := r.recall * r.alpha
		YareliFx.disc(n, at, rad, Color(WATER, 0.12 * a))
		YareliFx.oval(n, at, rad, Color(ABYSS, 0.35 * a), 4.0)
		for j in 2:
			var s0 := clock * 0.9 + j * PI
			YareliFx.oval(n, at, rad, Color(FOAM, 0.85 * a), 2.4, GSQ, s0, s0 + 1.7)
		var q := fposmod(clock * 0.6, 1.0)
		YareliFx.oval(n, at, rad * (0.4 + 0.9 * q), Color(FOAM, 0.4 * a * (1.0 - q)), 1.5)

	# --------------------------------------------------------- drawing: body --
	func _draw_body(n: Node2D) -> void:
		if YareliFx.mute.has("body"):
			return
		var t0 := Time.get_ticks_usec() if YareliFx.profile else 0
		var puff := [YareliFx.tex("puff"), YareliFx.tex("puff2")]
		# bucketed by texture (drops, puff, puff2, the rest) so consecutive quads batch into one draw call
		var b_dr := PackedInt32Array()
		var b_p0 := PackedInt32Array()
		var b_p1 := PackedInt32Array()
		var b_ot := PackedInt32Array()
		for i in pn:
			if pa[i] < 0.0:
				continue
			var kind := pk[i]
			if kind == DROP:
				b_dr.append(i)
			elif kind == FOAM_P or kind == STEAM:
				if posmod(int(pr[i]), 2) == 0:
					b_p0.append(i)
				else:
					b_p1.append(i)
			elif kind == SPLASH or kind == SHARD:
				b_ot.append(i)
		for i in b_dr:
			YareliFx.drop(n, pp[i] - Vector2(0, pz[i]), pv[i] - Vector2(0, pvz[i]), ps[i], pc[i])
		for g in 2:
			var tp: Texture2D = puff[g]
			for i in (b_p0 if g == 0 else b_p1):
				var f := pa[i] / pl[i]
				var at := pp[i] - Vector2(0, pz[i])
				if pk[i] == FOAM_P:
					var s := ps[i] * (0.7 + 0.8 * f)
					var a := 0.75 * (1.0 - f) * minf(pa[i] * 10.0, 1.0)
					n.draw_texture_rect(tp, Rect2(at - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(pc[i], a))
				else:
					var s2 := ps[i] * (0.6 + 1.4 * f)
					n.draw_texture_rect(tp, Rect2(at - Vector2(s2, s2), Vector2(s2, s2) * 2.0), false, Color(pc[i], 0.42 * (1.0 - f) * minf(pa[i] * 8.0, 1.0)))
		for i in b_ot:
			var f := pa[i] / pl[i]
			if pk[i] == SPLASH:
				_splashlet(n, pp[i], ps[i], f, pr[i], pc[i])
			else:
				_draw_shard(n, pp[i] - Vector2(0, pz[i]), ps[i], pr[i], pc[i], 1.0 - maxf(f - 0.75, 0.0) / 0.25)
		var t1 := Time.get_ticks_usec() if YareliFx.profile else 0
		for id in riders:
			var r: YareliFx.Rider = riders[id]
			if r.flow > 0.01 and r.alpha > 0.0:
				var c := YareliFx._unit(w, id)
				if c != null:
					_draw_flow(n, c, r)
		var t2 := Time.get_ticks_usec() if YareliFx.profile else 0
		for mk in marks:
			_draw_shell(n, mk)
			_draw_mark_water(n, mk, true)
		for id in riders:
			var r: YareliFx.Rider = riders[id]
			if r.guard > 0.01 and r.alpha > 0.0:
				var c := YareliFx._unit(w, id)
				if c != null:
					_draw_guard_ring(n, c, r)
		var t3 := Time.get_ticks_usec() if YareliFx.profile else 0
		for a3 in anims:
			if float(a3.t) >= 0.0:
				_anim(n, a3, 1)
		if YareliFx.profile:
			YareliFx.prof_sec["b_parts"] = int(YareliFx.prof_sec.get("b_parts", 0)) + t1 - t0
			YareliFx.prof_sec["b_flow"] = int(YareliFx.prof_sec.get("b_flow", 0)) + t2 - t1
			YareliFx.prof_sec["b_marks"] = int(YareliFx.prof_sec.get("b_marks", 0)) + t3 - t2
			YareliFx.prof_sec["b_anims"] = int(YareliFx.prof_sec.get("b_anims", 0)) + Time.get_ticks_usec() - t3
		if YareliFx.profile:
			YareliFx._prof("body", t0)

	## Where a drop landed: three tiny tongues of water jump up and fall back, a foam ring (cheap: 4 commands).
	func _splashlet(n: CanvasItem, c: Vector2, s: float, f: float, phase: float, tint: Color) -> void:
		var a := 0.9 * (1.0 - f * f)
		var h := s * 1.2 * sin(PI * f)
		var r := s * (0.4 + 0.6 * f)
		var body := Color(WATER * tint, 0.85 * a)
		var tip := Color(FOAM, a)
		for j in 3:
			var ang := phase + j * 2.1
			var base := c + Vector2(cos(ang) * r, sin(ang) * r * GSQ)
			var w := maxf(s * 0.35, 1.0)
			YareliFx.tri(n, base - Vector2(w, 0), base + Vector2(w, 0), base + Vector2(cos(ang) * r * 0.5, -h), body, body, tip)
		n.draw_texture_rect(YareliFx.tex("glow"), Rect2(c.x - r * 1.3, c.y - r * 1.3 * GSQ, r * 2.6, r * 2.6 * GSQ), false, Color(ABYSS, 0.45 * a))
		n.draw_texture_rect(YareliFx.tex("puff"), Rect2(c.x - r * 0.7, c.y - r * 0.7 * GSQ, r * 1.4, r * 1.4 * GSQ), false, Color(FOAM, 0.8 * a))

	## A piece of Merulina's pearl shell: a jagged pearl plate, a deep-teal rail edge, a white lit edge.
	func _draw_shard(n: CanvasItem, at: Vector2, s: float, rot: float, col: Color, a: float) -> void:
		var h := fposmod(s * 7.31, 1.0)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in 5:
			var ang := rot + i * TAU / 5.0 + (fposmod(h * (i + 3) * 3.7, 1.0) - 0.5) * 0.9
			var rad := s * (0.45 + 0.7 * fposmod(h * (i + 1) * 5.3, 1.0)) * (1.0 if i % 2 == 0 else 0.6)
			pts.append(at + Vector2.from_angle(ang) * Vector2(1.0, 0.7) * rad)
			cols.append(Color(col.lightened(0.15) if i < 2 else col.darkened(0.2 * (i - 1) / 3.0), a))
		n.draw_polygon(pts, cols)
		pts.append(pts[0])
		n.draw_polyline(pts, Color(ABYSS, 0.85 * a), 1.2)
		n.draw_line(pts[0], pts[1], Color(1.0, 1.0, 1.0, 0.9 * a), 1.3)

	## Critical Flow: thin streams of water trailing from her - from the board's vents while she rides - longer the
	## faster she goes. Subtle: it is on most of the time.
	func _draw_flow(n: CanvasItem, c: Unit, r: YareliFx.Rider) -> void:
		var m := YareliFx._track(c)
		var k := clampf(m.speed / maxf(YareliFx._num_of(c.stats.get("move_speed"), 345.0), 120.0), 0.0, 1.0)
		var f := Vector2.from_angle(m.head)
		var fs := Vector2(f.x, f.y * GSQ)
		var ls := Vector2(f.y, -f.x * GSQ)
		var a := r.flow * r.alpha
		var sk := r.sk
		var bases: Array = []
		if r.riding_shown:
			bases = [YareliFx.sock(c, "vent_l"), YareliFx.sock(c, "vent_r"), YareliFx.sock(c, "board")]
		else:
			var g := YareliFx.ground(c)
			bases = [g + ls * 9.0 * sk - fs * 8.0 * sk - Vector2(0, 4.0 * sk), g - ls * 9.0 * sk - fs * 8.0 * sk - Vector2(0, 4.0 * sk),
				g - fs * 10.0 * sk - Vector2(0, 26.0 * sk)]
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var al := PackedFloat32Array()
		pts.resize(8)
		half.resize(8)
		al.resize(8)
		for strand in 3:
			var base: Vector2 = bases[strand]
			var length := (20.0 + 40.0 * k) * sk * (0.8 + 0.2 * sin(clock * 3.0 + strand * 2.0))
			for j in 8:
				var q := j / 7.0
				pts[j] = base + ls * sin(clock * 8.0 - q * 4.0 + strand * 2.1) * (1.5 + 4.0 * q) * sk - fs * (4.0 + length * q)
				half[j] = (1.8 * (1.0 - q) + 0.4) * sk
				al[j] = 0.6 * a * (1.0 - q) * minf(q * 5.0 + 0.3, 1.0)
			YareliFx.stream(n, pts, half, al)

	## A Sea Snared unit's water shell, there while the slow lasts: a wobbling bubble around the whole unit.
	func _draw_shell(n: CanvasItem, mk: Array) -> void:
		var u: Unit = mk[0]
		var slow: float = mk[3]
		if not is_instance_valid(u) or slow <= 0.0:
			return
		var wr: Array = YareliFx.wrap_of(u)
		var c := u.global_position + Vector2(wr[0])
		var rad: float = wr[1]
		var a := clampf(slow / 0.3, 0.0, 1.0) * u.modulate.a * 0.85
		var wob := 1.0 + 0.03 * sin(clock * 7.0 + u.net_id)
		n.draw_set_transform(c, 0.0, Vector2(wob, 2.0 - wob))
		YareliFx.ball(n, Vector2.ZERO, rad, clock + u.net_id, a, false)
		n.draw_set_transform(Vector2.ZERO)

	## The water that orbits a Sea Snared unit: two streams chasing each other round it. `front` draws the half on
	## the near side (over the unit), the other pass the far half (under it) - and on her team's screens a thin water
	## ring under the marked unit, while the slow lasts the pool. Native polylines (cheap: up to 24 marks).
	func _draw_mark_water(n: CanvasItem, mk: Array, front: bool) -> void:
		var u: Unit = mk[0]
		if not is_instance_valid(u):
			return
		var slowed: bool = float(mk[3]) > 0.0
		var fade := clampf(float(mk[2]) / 0.4, 0.0, 1.0) * u.modulate.a
		var c := u.global_position + Vector2(0, u.radius * 0.2 - u.lift)
		var rx := minf(u.radius, 70.0) * 0.9 + 8.0
		var ry := rx * 0.42
		var pts := PackedVector2Array()
		var dk := PackedColorArray()
		var cols := PackedColorArray()
		pts.resize(7)
		dk.resize(7)
		cols.resize(7)
		var wd := 3.2 if slowed else 2.4
		for strand in 2:
			var lead := clock * 3.6 + strand * PI + float(u.net_id)
			var near := 0.0
			for j in 7:
				var f := j / 6.0
				var ang := lead - (1.0 - f) * 1.9
				near = clampf(sin(ang) * 3.0 + 0.5, 0.0, 1.0)
				pts[j] = c + Vector2(cos(ang) * rx, sin(ang) * ry)
				var al := (0.15 + 0.85 * f) * fade * (near if front else 1.0 - near)
				dk[j] = Color(ABYSS, 0.7 * al)
				cols[j] = Color(WATER.lerp(FOAM, f), al)
			n.draw_polyline_colors(pts, dk, wd + 2.4)
			n.draw_polyline_colors(pts, cols, wd)
			if front and near > 0.0:
				YareliFx.dot(n, pts[6], wd + 0.6, Color(FOAM, fade * near))
		if front:
			return
		if (mk[1] as Unit).team == w.local_team:
			YareliFx.oval(n, YareliFx.ground(u), u.radius * 1.15 + 9.0, Color(ABYSS, 0.5 * fade), 4.0)
			YareliFx.oval(n, YareliFx.ground(u), u.radius * 1.15 + 9.0, Color(WATER, 0.85 * fade), 2.0)
		if slowed:
			YareliFx.oval(n, YareliFx.ground(u), u.radius * 1.05 + 4.0, Color(ABYSS, 0.35 * fade), 4.5)
			YareliFx.oval(n, YareliFx.ground(u), u.radius * 1.05 + 4.0, Color(WATER, 0.6 * fade), 2.5)

	# --------------------------------------------------------- drawing: light --
	func _draw_glow(n: Node2D) -> void:
		if YareliFx.mute.has("glow"):
			return
		var t0 := Time.get_ticks_usec() if YareliFx.profile else 0
		var flare := YareliFx.tex("flare")
		var gl := YareliFx.tex("glow")
		for i in pn:
			if pa[i] < 0.0:
				continue
			var kind := pk[i]
			var f := pa[i] / pl[i]
			var at := pp[i] - Vector2(0, pz[i])
			match kind:
				SPARK:
					var v := pv[i] - Vector2(0, pvz[i])
					n.draw_line(at - v * 0.035, at, Color(pc[i], 1.0 - f), ps[i])
				MIST:
					var s := ps[i] * (0.8 + 0.8 * f)
					n.draw_texture_rect(gl, Rect2(at - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(pc[i], 0.5 * (1.0 - f)))
				GLINT:
					var s2 := ps[i] * (1.0 + 0.4 * f)
					var gx := Vector2.from_angle(pr[i]) * s2
					YareliFx.tquad(n, flare, at, gx, gx.orthogonal(), Color(pc[i], 1.0 - f))
				RISE:
					var a := sin(PI * f)
					n.draw_texture_rect(gl, Rect2(at - Vector2(ps[i], ps[i]) * 2.5, Vector2(ps[i], ps[i]) * 5.0), false, Color(pc[i], 0.45 * a))
					YareliFx.dot(n, at, ps[i] * 0.6, Color(1.0, 1.0, 1.0, 0.85 * a))
		for id in riders:
			var r: YareliFx.Rider = riders[id]
			if r.alpha <= 0.0:
				continue
			var c := YareliFx._unit(w, id)
			if c == null:
				continue
			if r.over > 0.01:
				# Overdrive: the pistols' chambers glow white-hot inside a magenta halo
				var a := r.over * r.alpha
				for side in [-1.0, 1.0]:
					var m := YareliFx.chamber(c, side)
					var beat := 0.5 + 0.5 * sin(clock * 13.0 + side * 1.4)
					YareliFx.soft(n, m, (15.0 + 4.0 * beat) * r.sk, Color(TOXO, 0.6 * a))
					YareliFx.star(n, m, (9.0 + 5.0 * beat) * r.sk, (6.0 + 2.0 * beat) * r.sk, Color(HOT, 0.85 * a), clock * 2.0 * side)
					YareliFx.dot(n, m, 2.2 * r.sk, Color(1.0, 1.0, 1.0, 0.9 * a))
			if r.riding_shown:
				# the vents flare with her acceleration
				var push := clampf(r.accel / 1000.0, 0.0, 1.0)
				for vn in ["vent_l", "vent_r"]:
					var vp := YareliFx.sock(c, vn)
					YareliFx.soft(n, vp, (6.0 + 6.0 * push) * r.sk, Color(WATER, (0.3 + 0.5 * push) * r.alpha))
			if r.heal_flash > 0.0 and r.riding_shown:
				YareliFx.soft(n, YareliFx.sock(c, "board"), r.board_hl * 1.2, Color(FOAM, 0.35 * r.heal_flash * r.alpha))
		for a3 in anims:
			if float(a3.t) >= 0.0:
				_anim(n, a3, 2)
		if YareliFx.profile:
			YareliFx._prof("glow", t0)

	# ---------------------------------------------- drawing: over the health bars --
	func _draw_top(n: Node2D) -> void:
		if YareliFx.mute.has("top"):
			return
		var lc := w.local_champion
		for mk in marks:
			var u: Unit = mk[0]
			var her: Champion = mk[1]
			if not is_instance_valid(u) or not is_instance_valid(her):
				continue
			var left: float = mk[2]
			var a := clampf(left / 0.3, 0.0, 1.0) * u.modulate.a
			var up := 52.0 if u is Champion else (38.0 if u is Dummy else 30.0)
			var at := u.global_position + Vector2(float(mk[4]) * 30.0, u.bar_top() - up - u.lift)
			YareliFx.dot(n, at, 13.5, Color(0.02, 0.06, 0.09, 0.92 * a))
			n.draw_arc(at, 11.5, 0.0, TAU, 24, Color(DEEP, 0.6 * a), 3.0)
			n.draw_arc(at, 11.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(left / 4.0, 0.0, 1.0), 24, Color(WATER.lerp(FOAM, 0.3), a), 3.0)
			_drop_glyph(n, at, 6.8, a)
			YareliFx.label(n, at + Vector2(16.0, 5.0), ("%.1f" % left) if left < 1.0 else ("%d" % ceili(left)), 14, Color(1.0, 1.0, 1.0, a), 0.0, 4)
			if lc == null or lc != her or lc.dead:
				continue
			if u is Champion or u is Monster:
				YareliFx.star(n, at + Vector2(-9.0, -9.0), 7.0, 7.0, Color(FOAM, a))
				continue
			if u.hp > YareliFx._num_of(lc.stats.get("attack_damage"), 0.0):
				for i in 4:
					var v := Vector2.from_angle(i * PI * 0.5 + PI * 0.25)
					n.draw_line(at + v * 12.5, at + v * 17.0, Color(FOAM, 0.75 * a), 2.0, true)
				continue
			var beat := 0.5 + 0.5 * sin(clock * 12.0)
			var bw := u.bar_width()
			n.draw_arc(at, 13.0 + 1.5 * beat, 0.0, TAU, 28, Color(FOAM, (0.7 + 0.3 * beat) * a), 2.2, true)
			YareliFx.label(n, at + Vector2(-40.0, -16.0), "LAST HIT", 12, Color(FOAM.lerp(Color.WHITE, 0.4 * beat), a), 80.0, 4)
			n.draw_rect(Rect2(u.global_position.x - bw * 0.5, u.global_position.y + u.bar_top() - u.lift, bw, u.bar_height()).grow(2.5),
				Color(FOAM, (0.6 + 0.4 * beat) * a), false, 2.0)

	## A drop of water as a glyph.
	func _drop_glyph(n: CanvasItem, at: Vector2, s: float, a: float) -> void:
		var c := at + Vector2(0, s * 0.25)
		var water := Color(WATER, a)
		YareliFx.dot(n, c, s * 0.78, water)
		n.draw_primitive(PackedVector2Array([at + Vector2(0, -s * 1.1), c + Vector2(s * 0.68, -s * 0.36), c + Vector2(-s * 0.68, -s * 0.36)]),
			PackedColorArray([Color(FOAM, a), water, water]), PackedVector2Array())
		YareliFx.dot(n, c + Vector2(-s * 0.26, -s * 0.1), s * 0.22, Color(1.0, 1.0, 1.0, 0.9 * a))

	func _ease_in(f: float, e: float) -> float:
		return pow(clampf(f, 0.0, 1.0), e)

	# ----------------------------------------------------- the timed shapes --
	## Where a timed shape is now: on its unit (with its offset) while that unit is there, else where it began.
	func _at(a: Dictionary) -> Vector2:
		var uid := int(a.get("u", 0))
		if uid != 0 and a.has("off"):
			var u := YareliFx._unit(w, uid)
			if u != null:
				var o: Vector2 = a.off
				a.p = u.global_position + o
				return a.p
		return YareliFx._vec(a.get("p"), Vector2.ZERO)

	## pass 0 ground, 1 body, 2 glow, 3 ground light.
	func _anim(n: CanvasItem, a: Dictionary, ps_: int) -> void:
		var t: float = a.t
		var q := clampf(t / maxf(float(a.dur), 0.01), 0.0, 1.0)
		if (int(PASSES.get(a.k, 15)) >> ps_) & 1 == 0 or YareliFx.mute.has(a.k):
			return
		var s: PackedFloat32Array = a.s
		if a.has("p") and not a.has("u") and not w.on_screen(a.p, 260.0 + float(a.get("r", 0.0))):
			return
		if a.has("u"):
			var au := YareliFx._unit(w, int(a.u))
			if au != null and not w.on_screen(au.global_position, 320.0):
				return
		if YareliFx.profile:
			var t0 := Time.get_ticks_usec()
			_anim_kind(n, a, ps_, t, q, s)
			var key := "a_" + str(a.k)
			YareliFx.prof_sec[key] = int(YareliFx.prof_sec.get(key, 0)) + Time.get_ticks_usec() - t0
			return
		_anim_kind(n, a, ps_, t, q, s)

	func _anim_kind(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		match str(a.k):
			"muzzle": _a_muzzle(n, a, ps_, t, q, s)
			"hit": _a_hit(n, a, ps_, t, q, s)
			"tracer": YareliFx._draw_bullet(n, a.p, a.aim, a.length, ps_ == 2, 1.0 - q)
			"rico": _a_rico(n, a, ps_, t, q)
			"target": _a_target(n, a, ps_, t)
			"od_on": _a_od_on(n, a, ps_, q)
			"od_off": _a_od_off(n, a, ps_, q)
			"charge": _a_charge(n, a, ps_, t, q)
			"summon": _a_summon(n, a, ps_, t, q, s)
			"land": _a_land(n, a, ps_, t, q, s)
			"dissolve": _a_dissolve(n, a, ps_, t, q, s)
			"shatter": _a_shatter(n, a, ps_, t, q, s)
			"board_hit": _a_board_hit(n, a, ps_, q, s)
			"num": _a_num(n, a, ps_, t, q)
			"heal": _a_heal(n, a, ps_, q, s)
			"guardian": _a_guardian(n, a, ps_, t, s)
			"flow": _a_flow(n, a, ps_, q, s)
			"pinch": _a_pinch(n, a, ps_, q)
			"ping": _a_ping(n, a, ps_, t, q)
			"encase": _a_encase(n, a, ps_, t, s)
			"pop": _a_pop(n, a, ps_, q, s)
			"rip_mark": _a_rip_mark(n, a, ps_, t)
			"rip_plunge": _a_rip_plunge(n, a, ps_, t, q, s)
			"implode": _a_implode(n, a, ps_, t, s)
			"burst": _a_burst(n, a, ps_, t, s)
			"knock": _a_knock(n, a, ps_, t, q, s)
			"brake": _a_brake(n, a, ps_, t, q, s)
			"die": _a_die(n, a, ps_, t, q, s)
			"respawn": _a_respawn(n, a, ps_, t, q, s)

	## A shot leaves a pistol. Water: a crown of short jets thrown forward, the pressure ring it punches through, a
	## white-cyan flash. Overdrive: a short, straight muzzle flash.
	func _a_muzzle(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		if ps_ == 0 or ps_ == 3:
			return
		var m := _at(a)
		var aim: Vector2 = a.aim
		var emp: bool = a.emp
		var k: float = a.sk
		var al := 1.0 - pow(q, 1.4)
		if emp:
			var tip := m + aim * (26.0 - 12.0 * q) * k
			if ps_ == 1:
				YareliFx.tongue(n, m, tip, 5.0 * k, Color(BURNT, al), Color(TOXO, al))
			else:
				YareliFx.tongue(n, m, tip, 2.5 * k, Color(Color.WHITE, al), Color(HOT, 0.0))
			return
		var grow := YareliFx.ease_out(clampf(t / 0.04, 0.0, 1.0))
		if ps_ == 2:
			YareliFx.soft(n, m, 20.0 * k * (1.0 - 0.3 * q), Color(WATER, 0.6 * al))
			YareliFx.star(n, m + aim * 4.0 * k, 22.0 * k * (1.0 - q * 0.6), 11.0 * k, Color(FOAM, al), aim.angle())
			YareliFx.dot(n, m, (3.8 * al + 1.0) * k, Color(1.0, 1.0, 1.0, al))
			return
		var count := 5 if lod > 0.7 else 3
		for i in count:
			var off := (i - (count - 1) * 0.5) * 0.3 + (s[i] - 0.5) * 0.12
			var dir := aim.rotated(off)
			var length := (16.0 + 18.0 * s[i + 7]) * k * grow * (1.0 - 0.3 * q) * (1.0 if absf(off) < 0.5 else 0.7)
			var wd := 6.0 * k * (1.0 - 0.4 * q)
			var base := m + aim * 2.0 * k
			YareliFx.tongue(n, base, base + dir * length, wd * 1.5, Color(ABYSS, 0.45 * al), Color(ABYSS, 0.0))
			YareliFx.tongue(n, base, base + dir * length, wd, Color(WATER, 0.9 * al), Color(FOAM, al))
		n.draw_set_transform(m + aim * (5.0 + 16.0 * q) * k, aim.angle(), Vector2(0.38, 1.0))
		n.draw_arc(Vector2.ZERO, (4.0 + 9.0 * q) * k, 0.0, TAU, 16, Color(FOAM, 0.8 * al), 2.0 * al + 0.6, true)
		n.draw_set_transform(Vector2.ZERO)

	## A basic attack lands. Water: rounded tongues of deep water with foam crests bursting out of the victim away from
	## her and drooping as they fall, a dark splash ring, the water ball breaking up, a short flash. Overdrive (and its
	## ricochet): a hot starburst over a dark burnt core, steam (particles). Bigger on a critical strike.
	func _a_hit(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		if ps_ == 0 or ps_ == 3:
			return
		var hp := _at(a)
		var aim: Vector2 = a.aim
		var big: float = a.big
		var emp: bool = a.emp
		var al := 1.0 - pow(q, 1.5)
		var open := YareliFx.ease_out(clampf(t / 0.09, 0.0, 1.0))
		if emp:
			var rays := 8 if big > 1.1 else 6
			if ps_ == 1:
				YareliFx.dot(n, hp, (7.0 + 8.0 * open) * big * al, Color(BURNT, 0.75 * al))
				for i in rays:
					var v := Vector2.from_angle(s[0] * TAU + i * TAU / rays)
					n.draw_line(hp + v * 3.0, hp + v * (16.0 + 12.0 * s[1 + i]) * big * open, Color(BURNT, 0.7 * al), 6.0 * al + 2.0)
				return
			YareliFx.soft(n, hp, (16.0 + 6.0 * q) * big, Color(TOXO, 0.5 * al))
			for i in rays:
				var v := Vector2.from_angle(s[0] * TAU + i * TAU / rays)
				YareliFx.streak(n, hp + v * 3.0, hp + v * (15.0 + 12.0 * s[1 + i]) * big * open, 3.5 * al + 1.0, 0.0, Color(HOT, al), Color(TOXO, 0.0))
			YareliFx.dot(n, hp, (3.5 * al + 1.0) * big, Color(1.0, 1.0, 1.0, al))
			n.draw_arc(hp, (8.0 + 20.0 * q) * big, 0.0, TAU, 24, Color(TOXO, 0.75 * al), 2.0 * al + 0.5)
			return
		if ps_ == 2:
			var fl := clampf(1.0 - t / 0.07, 0.0, 1.0)
			if fl > 0.0:
				YareliFx.soft(n, hp, 14.0 * big, Color(FOAM, 0.5 * fl))
				YareliFx.star(n, hp, 18.0 * big * fl, 8.0 * big * fl, Color(FOAM, 0.8 * fl), aim.angle())
			return
		var g := Vector2(0, 170.0 * t * t)
		var lobes := 5 if lod > 0.7 else 4
		YareliFx.batch_begin()
		for i in lobes:
			var off := (i - (lobes - 1) * 0.5) * (1.12 if lobes == 5 else 1.2) + (s[i] - 0.5) * 0.2
			var dir := (aim.rotated(off) + Vector2(0, -0.45)).normalized()
			var length := (30.0 + 16.0 * s[(i + 5) % 16]) * big * open * (1.0 if absf(off) < 1.6 else 0.8)
			var tip := hp + dir * length + g - Vector2(0, 10.0 * big * (1.0 - q))
			YareliFx.lobe(n, hp, tip, 7.0 * big * (1.0 - 0.45 * q), al)
		YareliFx.batch_end(n)
		n.draw_set_transform(hp + aim * (3.0 + 10.0 * open) * big, aim.angle(), Vector2(0.42, 1.0))
		n.draw_arc(Vector2.ZERO, (8.0 + 16.0 * open) * big, 0.0, TAU, 20, Color(ABYSS, 0.6 * al), 5.0 * al + 1.5)
		n.draw_arc(Vector2.ZERO, (8.0 + 16.0 * open) * big, -1.2, 1.2, 10, Color(FOAM, 0.85 * al), 2.0 * al + 0.5)
		n.draw_set_transform(Vector2.ZERO)
		var body := clampf(1.0 - t / 0.1, 0.0, 1.0)
		if body > 0.0:
			YareliFx.dot(n, hp, (8.0 + 5.0 * (1.0 - body)) * big, Color(ABYSS, 0.7 * body))
			YareliFx.dot(n, hp, (6.5 + 5.0 * (1.0 - body)) * big, Color(DARKW, 0.9 * body))
			YareliFx.dot(n, hp + Vector2(-2.0, -2.5) * big, 2.5 * big, Color(FOAM, body))

	## An Overdrive shot skips off its target: a flash on the bounce point and a hot ribbon curling off toward the
	## next enemy.
	func _a_rico(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float) -> void:
		if ps_ != 2 and ps_ != 1:
			return
		var at := _at(a)
		var aim: Vector2 = a.aim
		var al := pow(1.0 - q, 1.5)
		var grow := YareliFx.ease_out(clampf(t / 0.05, 0.0, 1.0))
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var cols := PackedColorArray()
		var side := aim.orthogonal()
		for j in 8:
			var f := j / 7.0 * grow
			pts.append(at + aim * 52.0 * f + side * sin(PI * f) * 12.0)
			half.append((3.4 * (1.0 - f) + 0.6) * al)
			cols.append(Color(BURNT if ps_ == 1 else HOT, (0.5 if ps_ == 1 else 0.95) * al * (1.0 - f * 0.6)))
		if ps_ == 1:
			for j in 8:
				half[j] += 1.2
			YareliFx.ribbon(n, pts, half, cols)
			return
		YareliFx.ribbon(n, pts, half, cols, true)
		YareliFx.soft(n, at, 20.0, Color(TOXO, 0.6 * al))
		YareliFx.star(n, at, 22.0 * grow, 22.0 * grow, Color(1.0, 1.0, 1.0, al), aim.angle() + PI * 0.25)
		n.draw_arc(at, 6.0 + 20.0 * q, 0.0, TAU, 20, Color(TOXO, 0.85 * al), 1.8, true)

	## Brackets snapping shut around a unit: the enemy a ricochet is on its way to (magenta), or the one a Sea Snare
	## has picked (water).
	func _a_target(n: CanvasItem, a: Dictionary, ps_: int, t: float) -> void:
		if ps_ != 1 and ps_ != 2:
			return
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var lit := ps_ == 2
		var col := TOXO if bool(a.emp) else WATER
		var hot := HOT if bool(a.emp) else FOAM
		var dur: float = a.dur
		var r := minf(u.radius, 46.0) + 12.0
		var close := 1.0 + 0.7 * (1.0 - YareliFx.ease_out(clampf(t / 0.1, 0.0, 1.0)))
		var al := clampf((dur - t) / 0.14, 0.0, 1.0)
		var c := u.global_position + Vector2(0, -8.0 - u.lift)
		var spin := t * 2.0
		for i in 4:
			var mid := spin + PI * 0.25 + i * PI * 0.5
			if not lit:
				n.draw_arc(c, r * close, mid - 0.44, mid + 0.44, 8, Color(INK, 0.6 * al), 6.5)
			n.draw_arc(c, r * close, mid - 0.42, mid + 0.42, 8, Color(hot if lit else col, (0.5 if lit else 0.95) * al), 2.0 if lit else 4.0)
		if lit:
			return
		for i in 4:
			var v := Vector2.from_angle(spin + i * PI * 0.5)
			var tp := c + v * (r * close - 5.0)
			YareliFx.tri(n, tp, tp + v * 9.0 + v.orthogonal() * 4.0, tp + v * 9.0 - v.orthogonal() * 4.0, Color(hot, al), Color(col, al), Color(col, al))

	## Q goes off: a brief flash at both chambers and under her.
	func _a_od_on(n: CanvasItem, a: Dictionary, ps_: int, q: float) -> void:
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var k: float = a.sk
		var al := pow(1.0 - q, 1.2)
		var g := YareliFx.ground(u)
		if ps_ == 0:
			var rr := (36.0 + 54.0 * YareliFx.ease_out(q)) * k
			YareliFx.disc(n, g, rr, Color(BURNT, 0.55 * al))
			YareliFx.oval(n, g, rr, Color(BURNT, 0.6 * al), 7.0 * al + 1.5)
			YareliFx.oval(n, g, rr, Color(TOXO, 0.95 * al), 3.5 * al + 1.0)
			return
		if ps_ == 3:
			YareliFx.pool(n, g, 90.0 * k * (0.6 + 0.4 * q), 90.0 * k * GSQ * (0.6 + 0.4 * q), Color(TOXO, 0.55 * al))
			return
		if ps_ == 2:
			for side in [-1.0, 1.0]:
				var m := YareliFx.chamber(u, side)
				YareliFx.soft(n, m, (26.0 - 6.0 * q) * k, Color(TOXO, 0.6 * al))
				YareliFx.star(n, m, (34.0 * al + 8.0) * k, (16.0 * al + 5.0) * k, Color(HOT, 0.95 * al), side * 0.3)


	## Overdrive is spent: the chambers' glow dies (the steam is particles).
	func _a_od_off(n: CanvasItem, a: Dictionary, ps_: int, q: float) -> void:
		if ps_ != 2:
			return
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		for side in [-1.0, 1.0]:
			YareliFx.soft(n, YareliFx.chamber(u, side), 14.0 + 10.0 * q, Color(TOXO, 0.45 * pow(1.0 - q, 1.3)))

	## The Toxocyst charge reached 4 (Q can be cast) or 8: that many pips pop up over her head, the chambers twinkle.
	func _a_charge(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float) -> void:
		if ps_ != 1 and ps_ != 2:
			return
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var lit := ps_ == 2
		var dur: float = a.dur
		var count := clampi(int(floor(float(a.v) + 0.001)), 1, 8)
		var al := clampf(t / 0.06, 0.0, 1.0) * clampf((dur - t) / 0.25, 0.0, 1.0)
		var sz := 4.4 * (1.0 + 0.5 * clampf(1.0 - t / 0.14, 0.0, 1.0))
		var c := u.global_position
		var y := u.bar_top() - 46.0 - 10.0 * YareliFx.ease_out(q)
		for i in count:
			var at := c + Vector2((i - (count - 1) * 0.5) * 10.5, y)
			if lit:
				YareliFx.soft(n, at, sz * 2.4, Color(TOXO, 0.55 * al))
				if count >= 8:
					YareliFx.star(n, at, sz * 1.9, sz * 1.9, Color(1.0, 1.0, 1.0, 0.6 * al))
				continue
			var dark := Color(INK, 0.85 * al)
			YareliFx.quad(n, at + Vector2(0, -sz - 1.5), at + Vector2(sz * 0.75 + 1.5, 0), at + Vector2(0, sz + 1.5), at + Vector2(-sz * 0.75 - 1.5, 0), dark, dark, dark, dark)
			YareliFx.quad(n, at + Vector2(0, -sz), at + Vector2(sz * 0.75, 0), at + Vector2(0, sz), at + Vector2(-sz * 0.75, 0),
				Color(HOT, al), Color(TOXO, al), Color(TOXO.darkened(0.25), al), Color(TOXO, al))
		if lit:
			for side in [-1.0, 1.0]:
				YareliFx.star(n, YareliFx.chamber(u, side), 16.0 * (1.0 - q) + 4.0, 10.0 * (1.0 - q) + 3.0, Color(HOT, al))

	## W begins: three streams of water spiral up out of a ring on the ground into the board's shape under her feet.
	func _a_summon(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null:
			return
		var k: float = a.sk
		var g := YareliFx.ground(u)
		var f := Vector2.from_angle(u.face_angle)
		var fs := Vector2(f.x, f.y * GSQ)
		if ps_ == 0:
			for j in 2:
				var qq := clampf(q * 1.3 - j * 0.25, 0.0, 1.0)
				if qq > 0.0 and qq < 1.0:
					YareliFx.oval(n, g, lerpf(95.0, 30.0, qq) * k, Color(FOAM, 0.8 * (1.0 - qq)), 2.5)
			YareliFx.disc(n, g, 56.0 * k * q, Color(WATER, 0.18 * q))
			return
		if ps_ == 2:
			YareliFx.soft(n, g - Vector2(0, 10.0 * k), 60.0 * k * q, Color(WATER, 0.4 * q))
			return
		if ps_ != 1:
			return
		var head := minf(q * 1.5, 1.0)
		var tail := maxf(q * 1.5 - 0.55, 0.0)
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var al := PackedFloat32Array()
		pts.resize(12)
		half.resize(12)
		al.resize(12)
		for strand in 3:
			for j in 12:
				var e := lerpf(tail, head, j / 11.0)
				var ang := e * TAU * 1.1 + strand * TAU / 3.0 + s[0] * TAU
				var rad := lerpf(80.0, 10.0, e) * k
				var gp := g + Vector2(cos(ang) * rad, sin(ang) * rad * GSQ) + fs * sin(ang * 0.5) * 30.0 * k * e
				pts[j] = gp - Vector2(0, (6.0 + 24.0 * sin(PI * e)) * k * e)
				half[j] = (1.0 + 3.2 * j / 11.0) * k
				al[j] = 0.25 + 0.7 * j / 11.0
			YareliFx.stream(n, pts, half, al)

	## Her feet land on the new board: a crown of water around it, a glint running down the deck.
	func _a_land(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null:
			return
		var k: float = a.sk
		var g := YareliFx.ground(u)
		var aim: Vector2 = a.aim
		var along := Vector2(aim.x, aim.y * GSQ)
		if ps_ == 2:
			YareliFx.soft(n, g - Vector2(0, 8.0 * k), (74.0 - 14.0 * q) * k, Color(WATER, 0.45 * pow(1.0 - q, 1.5)))
			var run := clampf(t / 0.22, 0.0, 1.0)
			if run < 1.0:
				var bp := YareliFx.sock(u, "board")
				YareliFx.star(n, bp + along * lerpf(-55.0, 55.0, run) * k, 26.0 * k, 9.0 * k, Color(1.0, 1.0, 1.0, 1.0 - run), along.angle())
			return
		if ps_ != 1:
			return
		var up := sin(PI * clampf(t / 0.36, 0.0, 1.0))
		YareliFx.crown(n, g, 50.0 * k * (1.0 + 0.3 * q), 30.0 * k * up, 0.95 * (1.0 - q * q), 13, s[0] * TAU)

	## W again: the board lets go of its shape - it slumps into a lens of water that spreads on the ground and sinks.
	func _a_dissolve(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		var k: float = a.sk
		var g: Vector2 = a.g
		var bp: Vector2 = a.p
		var aim: Vector2 = a.aim
		var along := Vector2(aim.x, aim.y * GSQ)
		var al := pow(1.0 - q, 1.2)
		if ps_ == 2:
			YareliFx.soft(n, g, (56.0 + 14.0 * q) * k, Color(WATER, 0.3 * pow(1.0 - q, 2.0)))
			return
		if ps_ != 1:
			return
		var drop_t := YareliFx.ease_out(clampf(t / 0.25, 0.0, 1.0))
		var c := bp.lerp(g, drop_t)
		var half := 60.0 * k * (1.0 + 0.35 * q)
		var thick := lerpf(9.0, 18.0, q) * k * GSQ
		var pts := PackedVector2Array()
		var hw := PackedFloat32Array()
		var al2 := PackedFloat32Array()
		for j in 9:
			var e := j / 8.0
			pts.append(c + along * lerpf(-half, half, e) + Vector2(0, sin(t * 18.0 + e * 7.0) * 1.5))
			hw.append(maxf(thick * sin(PI * e), 0.8))
			al2.append(0.8 * al)
		YareliFx.stream(n, pts, hw, al2)
		if q < 0.55:
			YareliFx.crown(n, g, 44.0 * k, 18.0 * k * sin(PI * q / 0.55), 0.8 * (1.0 - q / 0.55), 10, s[0] * TAU)

	## Merulina is destroyed (or lost with her rider): a short radial burst of pearl light at the board (<= 60 wu, no
	## zig-zag), then a tall splash where she was (the shards and drops are particles).
	func _a_shatter(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		var k: float = a.sk
		var g: Vector2 = a.g
		var c: Vector2 = a.p
		if ps_ == 2:
			var f := clampf(1.0 - t / 0.14, 0.0, 1.0)
			if f > 0.0:
				YareliFx.soft(n, c, 46.0 * k * (0.6 + 0.4 * f), Color(SHELL, 0.55 * f))
				for i in 8:
					var v := Vector2.from_angle(s[i] * 0.4 + i * TAU / 8.0)
					v.y *= 0.65
					YareliFx.streak(n, c + v * 6.0 * k, c + v * (30.0 + 22.0 * s[i + 7]) * k * (1.2 - 0.2 * f), 5.0 * f + 1.0, 0.0, Color(SHELL, 0.85 * f), Color(FOAM, 0.0))
			return
		if ps_ == 0:
			YareliFx.oval(n, g, (40.0 + 80.0 * YareliFx.ease_out(q)) * k, Color(ABYSS, 0.5 * pow(1.0 - q, 1.3)), 8.0 * (1.0 - q) + 2.0)
			YareliFx.oval(n, g, (40.0 + 80.0 * YareliFx.ease_out(q)) * k, Color(FOAM, 0.6 * pow(1.0 - q, 1.3)), 3.0 * (1.0 - q) + 1.0)
			return
		if ps_ != 1:
			return
		var up := clampf(t / 0.08, 0.0, 1.0) * clampf(1.0 - (t - 0.14) / 0.36, 0.0, 1.0)
		if up > 0.0:
			YareliFx.crown(n, g, (34.0 + 36.0 * q) * k, 58.0 * k * up, 0.95 * up, 10, s[0] * TAU)

	## Damage Merulina took for her: ripples run out along the board, a flash runs down the deck.
	func _a_board_hit(n: CanvasItem, a: Dictionary, ps_: int, q: float, s: PackedFloat32Array) -> void:
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var k: float = a.sk
		var c := YareliFx.sock(u, "board")
		var aim: Vector2 = a.aim
		var along := Vector2(aim.x, aim.y * GSQ)
		var al := pow(1.0 - q, 1.4)
		if ps_ == 0:
			var g := YareliFx.ground(u)
			YareliFx.oval(n, g, (24.0 + 44.0 * q) * k, Color(FOAM, 0.7 * al), 2.5 * al + 0.6)
			YareliFx.oval(n, g, (14.0 + 30.0 * q) * k, Color(WATER, 0.6 * al), 1.6)
			return
		if ps_ != 2:
			return
		YareliFx.soft(n, c, 32.0 * k, Color(WATER, 0.5 * al))
		var bright := Color(1.0, 1.0, 1.0, 0.8 * al)
		YareliFx.streak(n, c - along * 58.0 * k, c + along * 58.0 * k, 9.0 * al + 1.0, 9.0 * al + 1.0, bright, bright)
		YareliFx.star(n, c + along * (s[0] - 0.5) * 60.0 * k, (16.0 * al + 3.0) * k, (9.0 * al + 2.0) * k, Color(1.0, 1.0, 1.0, al), s[1] * PI)

	## A floating number or word: pops in, rises, fades. With `glyph` a tiny board in front of it says whose it is.
	func _a_num(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float) -> void:
		if ps_ != 1:
			return
		var text := str(a.get("text", ""))
		if text == "":
			return
		var col: Color = a.get("color", WATER) if a.get("color") is Color else WATER
		var size := int(YareliFx._num_of(a.get("size"), 15.0))
		var sc := 1.0
		if t < 0.07:
			sc = lerpf(0.5, 1.3, t / 0.07)
		elif t < 0.2:
			sc = lerpf(1.3, 1.0, (t - 0.07) / 0.13)
		var al := 1.0 if q < 0.65 else 1.0 - (q - 0.65) / 0.35
		var font := ThemeDB.fallback_font
		var x := -font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
		var p: Vector2 = a.p
		n.draw_set_transform(p + Vector2(YareliFx._num_of(a.get("drift"), 0.0) * q, -34.0 * (1.0 - (1.0 - q) * (1.0 - q))), 0.0, Vector2(sc, sc))
		if bool(a.get("glyph", false)):
			x += 8.0
			YareliFx.board_glyph(n, Vector2(x - 10.0, -size * 0.36), 8.5, INK, 0.9 * al)
			YareliFx.board_glyph(n, Vector2(x - 10.0, -size * 0.36), 7.0, col, al)
		n.draw_string_outline(font, Vector2(x, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.02, 0.05, 0.08, 0.9 * al))
		n.draw_string(font, Vector2(x, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, al))
		n.draw_set_transform(Vector2.ZERO)

	## Merulina is mended: a foam-cyan ring closes onto the board deck (coral only as its bead), foam light climbs off it.
	func _a_heal(n: CanvasItem, a: Dictionary, ps_: int, q: float, s: PackedFloat32Array) -> void:
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var k: float = a.sk
		var al := sin(PI * q)
		var c := YareliFx.sock(u, "board")
		if ps_ == 1:
			var rr := lerpf(44.0, 20.0, YareliFx.ease_out(q)) * k
			YareliFx.oval(n, c, rr, Color(INK, 0.45 * al), 5.0)
			YareliFx.oval(n, c, rr, Color(FOAM_HEAL, 0.95 * al), 2.5)
			YareliFx.dot(n, c + Vector2(cos(q * TAU) * rr, sin(q * TAU) * rr * GSQ), 3.0, Color(HEAL_BEAD, al))
			return
		if ps_ != 2:
			return
		YareliFx.soft(n, c, 40.0 * k, Color(WATER, 0.35 * al))
		for i in 5:
			var x := ((i - 2) * 18.0 + (s[i] - 0.5) * 8.0) * k
			var rise := fposmod(q * 1.4 + s[i + 5], 1.0)
			YareliFx.streak(n, c + Vector2(x, 4.0 - 20.0 * rise * k), c + Vector2(x, (-22.0 - 52.0 * rise) * k), 6.0, 0.0, Color(FOAM, 0.8 * al * (1.0 - rise)),
				Color(WATER, 0.0))

	## Merulina Guardian: water runs from the victim to her in streams that swing wide and close in, and with a heal
	## the water goes on down into the board's core.
	func _a_guardian(n: CanvasItem, a: Dictionary, ps_: int, t: float, s: PackedFloat32Array) -> void:
		if ps_ != 1 and ps_ != 2:
			return
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null:
			return
		var lit := ps_ == 2
		var dst := YareliFx.sock(u, "board") if riders.has(u.net_id) and (riders[u.net_id] as YareliFx.Rider).riding_shown else YareliFx.sock(u, "chest")
		var src: Vector2 = a.from
		src += Vector2(0, -24)
		var dist := src.distance_to(dst)
		var side := (src - dst).orthogonal().normalized() if dist > 1.0 else Vector2.UP
		var fly := 0.36
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var al := PackedFloat32Array()
		var cols := PackedColorArray()
		pts.resize(9)
		half.resize(9)
		al.resize(9)
		cols.resize(9)
		for i in 5:
			var e := (t - s[i] * 0.1) / fly
			if e <= 0.0 or e >= 1.35:
				continue
			var ctrl := (src + dst) * 0.5 + side * ((s[i + 6] - 0.5) * 2.0 * minf(dist * 0.35, 150.0) + (i - 2.0) * 9.0) + Vector2(0, -30.0 - 40.0 * s[i + 6])
			var head := minf(e, 1.0)
			var tail := maxf(e - 0.35, 0.0)
			for j in 9:
				var f := lerpf(tail, head, j / 8.0)
				pts[j] = src.lerp(ctrl, f).lerp(ctrl.lerp(dst, f), f)
				half[j] = 0.8 + 3.2 * j / 8.0
				al[j] = 0.15 + 0.8 * j / 8.0
				cols[j] = Color(FOAM, al[j] * 0.8)
			if lit:
				YareliFx.ribbon(n, pts, half, cols, true)
				if e < 1.0:
					YareliFx.soft(n, pts[8], 12.0, Color(FOAM, 0.7))
			else:
				YareliFx.stream(n, pts, half, al, WATER, FOAM)
		var arrive := t - fly
		if arrive > 0.0 and lit:
			var qq := clampf(arrive / 0.4, 0.0, 1.0)
			YareliFx.soft(n, dst, 46.0 * (1.0 - qq * 0.3), Color(WATER, 0.55 * (1.0 - qq)))
			YareliFx.star(n, dst, 30.0 * (1.0 - qq), 12.0 * (1.0 - qq), Color(1.0, 1.0, 1.0, 1.0 - qq))

	## Critical Flow starts: two streams of water wind up around her once, from her feet to her head.
	func _a_flow(n: CanvasItem, a: Dictionary, ps_: int, q: float, s: PackedFloat32Array) -> void:
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var sk := YareliFx.size_k(u)
		var g := YareliFx.ground(u)
		var top_y := YareliFx.sock(u, "head").y
		if ps_ == 3:
			YareliFx.pool(n, g, 50.0 * sk, 50.0 * sk * GSQ, Color(WATER, 0.25 * sin(PI * q)))
			return
		if ps_ != 0:
			return
		var head := minf(q * 1.35, 1.0)
		var tail := maxf(q * 1.35 - 0.45, 0.0)
		if tail >= 1.0:
			return
		var fade := clampf((1.0 - q) / 0.3, 0.0, 1.0)
		var pts := PackedVector2Array()
		var half := PackedFloat32Array()
		var al := PackedFloat32Array()
		pts.resize(12)
		half.resize(12)
		al.resize(12)
		for strand in 2:
			for j in 12:
				var f := lerpf(tail, head, j / 11.0)
				var ang := f * TAU * 1.6 + strand * PI + s[0] * TAU
				var r := lerpf(46.0, 26.0, f) * sk
				var depth := sin(ang)
				pts[j] = Vector2(g.x + cos(ang) * r, lerpf(g.y, top_y, f) + depth * r * 0.3)
				half[j] = (0.5 + 2.2 * j / 11.0) * sk
				al[j] = (0.25 + 0.6 * j / 11.0) * fade * (0.4 + 0.6 * clampf(depth * 2.0 + 0.5, 0.0, 1.0))
			YareliFx.stream(n, pts, half, al)

	## E leaves the pistol: the ring of water the bubble was pinched off from.
	func _a_pinch(n: CanvasItem, a: Dictionary, ps_: int, q: float) -> void:
		var p: Vector2 = a.p
		var aim: Vector2 = a.aim
		var al := pow(1.0 - q, 1.4)
		if ps_ == 2:
			YareliFx.soft(n, p, 30.0 - 6.0 * q, Color(WATER, 0.5 * al))
			YareliFx.dot(n, p, 4.0 * al + 1.0, Color(1.0, 1.0, 1.0, 0.8 * al))
			return
		if ps_ != 1:
			return
		n.draw_set_transform(p - aim * (4.0 + 10.0 * q), aim.angle(), Vector2(0.45, 1.0))
		n.draw_arc(Vector2.ZERO, 12.0 + 22.0 * YareliFx.ease_out(q), 0.0, TAU, 24, Color(ABYSS, 0.5 * al), 4.5 * al + 1.0, true)
		n.draw_arc(Vector2.ZERO, 12.0 + 22.0 * YareliFx.ease_out(q), 0.0, TAU, 24, Color(FOAM, 0.9 * al), 2.6 * al + 0.6, true)
		n.draw_set_transform(Vector2.ZERO)

	## A hovering bubble found its enemy: two rings ping out from it and the line of sight flashes once.
	func _a_ping(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float) -> void:
		var p: Vector2 = a.p
		var al := pow(1.0 - q, 1.3)
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if ps_ == 2:
			YareliFx.soft(n, p, 40.0, Color(FOAM, 0.4 * al))
			var f := clampf(1.0 - t / 0.2, 0.0, 1.0)
			if f > 0.0 and u != null:
				YareliFx.streak(n, p, u.global_position, 6.0 * f, 2.0 * f, Color(FOAM, 0.7 * f), Color(WATER, 0.5 * f))
			return
		if ps_ != 1:
			return
		for i in 2:
			var qq := clampf(q * 1.2 - i * 0.22, 0.0, 1.0)
			if qq > 0.0 and qq < 1.0:
				n.draw_arc(p, 30.0 + 110.0 * YareliFx.ease_out(qq), 0.0, TAU, 48, Color(INK, 0.55 * (1.0 - qq)), 4.5)
				n.draw_arc(p, 30.0 + 110.0 * YareliFx.ease_out(qq), 0.0, TAU, 48, Color(FOAM, 0.75 * (1.0 - qq)), 2.0)

	## The bubble reached its target: it swells and closes around the whole unit, wobbling (the shell that stays
	## while the slow lasts is drawn from the replicated marks).
	func _a_encase(n: CanvasItem, a: Dictionary, ps_: int, t: float, s: PackedFloat32Array) -> void:
		if ps_ != 1 and ps_ != 2:
			return
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var wr: Array = YareliFx.wrap_of(u)
		var c := u.global_position + Vector2(wr[0])
		var r: float = wr[1]
		var close := 1.0 + 0.6 * (1.0 - YareliFx.ease_out(clampf(t / 0.14, 0.0, 1.0)))
		var wob := 1.0 + 0.06 * sin(t * 30.0) * clampf(1.0 - t / 0.4, 0.0, 1.0)
		var al := clampf(t / 0.05, 0.0, 1.0)
		n.draw_set_transform(c, 0.0, Vector2(wob, 2.0 - wob))
		YareliFx.ball(n, Vector2.ZERO, r * close, t * 3.0 + s[0] * 6.0, al * 0.6, ps_ == 2)
		n.draw_set_transform(Vector2.ZERO)
		if ps_ == 2 and t < 0.12:
			YareliFx.soft(n, c, r * 1.4, Color(FOAM, 0.6 * (1.0 - t / 0.12)))
		if ps_ == 1:
			for i in 2:
				var start := t * 9.0 + i * PI
				YareliFx.oval(n, c + Vector2(0, (i - 0.5) * r * 0.5), r * close * 0.96, Color(FOAM, 0.6 * al), 2.2, 0.32, start, start + 2.2)

	## A bubble burst (it found nobody, it was blocked, a shell's slow ran out): its skin in tatters, a little mist.
	func _a_pop(n: CanvasItem, a: Dictionary, ps_: int, q: float, s: PackedFloat32Array) -> void:
		var p: Vector2 = a.p
		var rr := float(a.get("r", 28.0))
		var al := pow(1.0 - q, 1.3)
		if ps_ == 2:
			YareliFx.soft(n, p, rr * 1.3, Color(WATER, 0.4 * al))
			return
		if ps_ != 1:
			return
		n.draw_arc(p, rr * (0.95 + 0.7 * YareliFx.ease_out(q)), 0.0, TAU, 32, Color(FOAM, 0.8 * al), 2.0 * al + 0.5, true)
		for i in 6:
			var start := s[i] * TAU
			n.draw_arc(p, rr * (1.05 + 0.9 * q), start, start + 0.5 * (1.0 - q), 6, Color(WATER, 0.8 * al), 2.6, true)
		for i in 3:
			var at := p + Vector2((s[i + 6] - 0.5) * rr * 1.4, (s[i + 9] - 0.5) * rr - 14.0 * q)
			n.draw_texture_rect(YareliFx.tex("puff"), Rect2(at - Vector2.ONE * (6.0 + 12.0 * q), Vector2.ONE * (12.0 + 24.0 * q)), false, Color(FOAM, 0.35 * al))

	## R is cast: the area is marked out (a ring dropping onto its edge), her pistol's shot climbs into the sky and,
	## as the warning ends, comes down on the middle. The vortex itself is drawn by draw_vortex.
	func _a_rip_mark(n: CanvasItem, a: Dictionary, ps_: int, t: float) -> void:
		if ps_ != 1 and ps_ != 2:
			return
		var lit := ps_ == 2
		var p: Vector2 = a.p
		var reach: float = a.r
		var dur: float = a.dur
		var col := Fx.ENEMY_WARN if int(a.get("team", w.local_team)) != w.local_team else WATER
		var mark := clampf(t / 0.22, 0.0, 1.0)
		if mark < 1.0 and not lit:
			n.draw_arc(p, reach * lerpf(1.3, 1.0, YareliFx.ease_out(mark)), 0.0, TAU, 96, Color(col, 0.7 * (1.0 - mark)), 3.0, true)
		var u := YareliFx._unit(w, int(a.get("c", 0)))
		var up := (t - 0.25) / 0.17
		if lit and u != null and YareliFx._shown(u) and up > 0.0 and up < 1.0:
			var m := YareliFx.pistol(u, 1.0)
			var tp := m + Vector2(0, -620.0 * up)
			YareliFx.streak(n, tp + Vector2(0, 170.0 * minf(up * 3.0, 1.0)), tp, 0.0, 10.0, Color(WATER, 0.0), Color(FOAM, 1.0 - up))
		var fall := clampf((t - (dur - 0.2)) / 0.2, 0.0, 1.0)
		if fall > 0.0:
			var y := lerpf(-760.0, 0.0, fall * fall)
			if lit:
				YareliFx.streak(n, p + Vector2(0, y - 150.0), p + Vector2(0, y), 0.0, 13.0, Color(WATER, 0.0), Color(FOAM, 0.9))
				YareliFx.soft(n, p + Vector2(0, y), 20.0, Color(WATER, 0.7))
			else:
				YareliFx.streak(n, p + Vector2(0, y - 110.0), p + Vector2(0, y), 0.0, 9.0, Color(WATER, 0.0), Color(WATER, 0.8))
				YareliFx.drop(n, p + Vector2(0, y), Vector2(0, 900.0), 5.0, Color.WHITE)

	## The pull begins: the shot plunges into the middle and everything rushes in after it.
	func _a_rip_plunge(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		var p: Vector2 = a.p
		var al := pow(1.0 - q, 1.3)
		if ps_ == 2:
			YareliFx.soft(n, p, 60.0, Color(FOAM, 0.6 * clampf(1.0 - t / 0.12, 0.0, 1.0)))
			return
		if ps_ != 1:
			return
		YareliFx.crown(n, p, 16.0 + 34.0 * q, 50.0 * sin(PI * clampf(t / 0.3, 0.0, 1.0)), 0.9 * al, 10, s[0] * TAU)

	## The implosion, the last 0.12 s of the pull, ON THE GROUND (under the units): seven thick tongues of dark water
	## with foam crests slide inward from the live rim to the middle and are swallowed; the light is a hot point growing
	## in the middle (the brightest moment of the whole Riptide), the geyser erupts from it (riptide_burst).
	func _a_implode(n: CanvasItem, a: Dictionary, ps_: int, t: float, s: PackedFloat32Array) -> void:
		var c: Vector2 = a.p
		var r: float = a.r
		var cr := clampf(t / 0.12, 0.0, 1.0)
		var after := clampf((t - 0.12) / 0.05, 0.0, 1.0)
		var al := 1.0 - after
		var ease_in := cr * cr
		YareliFx.soft(n, c, 30.0 + 70.0 * cr, Color(FOAM, 0.7 * cr * al))
		YareliFx.dot(n, c, 4.0 + 7.0 * cr, Color(1.0, 1.0, 1.0, cr * al))

	## The eruption, drawn BEHIND the units (ground canvas: the victims and their bars stay in front): one main geyser
	## at the centre that shoots up to ~240 wu in 0.15 s, mushrooms and falls back as sheets and drops, and 3-5 short
	## curved spouts with round foam heads around it, each a different height and lean, staggered. The light is a short
	## glow at its foot only (wash budget). The shock lip and the dark wet ground are draw_vortex's.
	func _a_burst(n: CanvasItem, a: Dictionary, ps_: int, t: float, s: PackedFloat32Array) -> void:
		if ps_ != 0 and ps_ != 3:
			return
		var c: Vector2 = a.p
		var r: float = a.r
		if ps_ == 3:
			var fl := clampf(1.0 - t / 0.25, 0.0, 1.0)
			YareliFx.pool(n, c, 80.0 * fl + 20.0, (80.0 * fl + 20.0) * GSQ, Color(WATER, 0.4 * fl))
			return
		var cnt := 5 if lod > 0.9 else 3
		for i in cnt:
			var ang := i * TAU / cnt + s[1] * 2.0
			if sin(ang) >= 0.0:
				continue          # the far spouts first, then the geyser, then the near ones
			_burst_spout(n, c, r, ang, i, t, s)
		var rise := YareliFx.ease_out(clampf(t / 0.15, 0.0, 1.0))
		var fall := clampf((t - 0.22) / 0.5, 0.0, 1.0)
		var h := 240.0 * rise * (1.0 - 0.9 * fall * fall)
		var al := 1.0 - YareliFx._smooth(0.62, 0.85, t)
		YareliFx.geyser(n, c, h, 34.0 * (0.35 + 0.65 * YareliFx.ease_out(clampf(t / 0.1, 0.0, 1.0))) * (1.0 + 0.25 * fall), al, s[0], clock, fall, 6 if lod > 0.9 else 4)
		for i in cnt:
			var ang := i * TAU / cnt + s[1] * 2.0
			if sin(ang) < 0.0:
				continue
			_burst_spout(n, c, r, ang, i, t, s)

	func _burst_spout(n: CanvasItem, c: Vector2, r: float, ang: float, i: int, t: float, s: PackedFloat32Array) -> void:
		var tt := t - (0.03 + 0.05 * s[i + 2])
		if tt <= 0.0:
			return
		var life := clampf(tt / 0.5, 0.0, 1.0)
		var hh := (45.0 + 40.0 * s[i + 7]) * sin(PI * life)
		var base := c + Vector2(cos(ang), sin(ang) * GSQ) * r * (0.6 + 0.3 * s[i + 3])
		var lean := cos(ang) * (0.3 + 0.35 * s[i + 4])
		YareliFx.jet(n, base, hh, 9.0 + 5.0 * s[i + 5], lean, 1.0 - life * life, s[i], clock)

	## An enemy thrown into the air by the eruption: a geyser under it for as long as it is up there, drawn behind it.
	func _a_knock(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		if ps_ != 0:
			return
		var u := YareliFx._unit(w, int(a.get("u", 0)))
		if u == null or not YareliFx._shown(u):
			return
		var g := YareliFx.ground(u)
		var dur: float = a.dur
		var wide := clampf(u.radius * 0.4, 9.0, 20.0)
		YareliFx.oval(n, g, wide * (1.2 + 2.4 * q), Color(FOAM, 0.7 * (1.0 - q)), 2.5)
		var h := maxf(u.lift, 0.0) + u.radius * 0.6 + 14.0 * sin(PI * clampf(t / 0.3, 0.0, 1.0))
		YareliFx.geyser(n, g, h, wide, clampf((dur - t) / 0.2, 0.0, 1.0), s[0], clock, clampf((t - 0.25) / 0.4, 0.0, 1.0), 4 if lod > 0.9 else 3)

	## A hard brake: a wall of rounded water tongues thrown up ahead of the board's nose.
	func _a_brake(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		if ps_ != 1:
			return
		var p: Vector2 = a.p
		var fs: Vector2 = a.aim
		var k: float = a.sk
		var dir := fs.normalized() if fs.length() > 0.01 else Vector2.RIGHT
		var side := Vector2(-dir.y, dir.x)
		var up := sin(PI * clampf(t / 0.3, 0.0, 1.0))
		var al := 1.0 - q * q
		YareliFx.batch_begin()
		for i in 6:
			var e := (i - 2.5) / 2.5
			var base := p + side * e * 26.0 * k
			var tip := base + dir * (12.0 + 10.0 * s[i]) * k * up + Vector2(0, -(20.0 + 16.0 * s[i + 7]) * k * up * (1.0 - 0.4 * absf(e)))
			YareliFx.lobe(n, base, tip, 6.0 * k, al)
		YareliFx.batch_end(n)

	## She dies on foot: she goes down in a splash.
	func _a_die(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		if ps_ != 1:
			return
		var up := clampf(t / 0.1, 0.0, 1.0) * clampf(1.0 - (t - 0.15) / 0.45, 0.0, 1.0)
		YareliFx.crown(n, a.p, (28.0 + 36.0 * q) * float(a.sk), 50.0 * float(a.sk) * up, 0.9 * up, 11, s[0] * TAU)

	## She respawns: she rises out of a splash - a column of water around her that falls away, a crown, a dark wet pool.
	func _a_respawn(n: CanvasItem, a: Dictionary, ps_: int, t: float, q: float, s: PackedFloat32Array) -> void:
		var p: Vector2 = a.p
		var k: float = a.sk
		if ps_ == 0:
			YareliFx.disc(n, p, 60.0 * k * (0.5 + 0.5 * q), Color(ABYSS, 0.3 * (1.0 - q)))
			var h := 110.0 * k * sin(PI * clampf(t / 0.5, 0.0, 1.0))
			YareliFx.jet(n, p, h, 24.0 * k * (1.0 + 0.5 * q), 0.0, 1.0 - q * q, s[0], clock)
			return
		if ps_ == 1:
			YareliFx.crown(n, p, (34.0 + 30.0 * q) * k, 30.0 * k * sin(PI * q), 0.85 * (1.0 - q), 9, s[1] * TAU)
