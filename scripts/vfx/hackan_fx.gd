class_name HackanFx
extends RefCounted
## Visuals for Hackan the Slasher (characters/hackan): "blood and iron" (CHARS/hackan/work/PLAN.md section 5).
##   slashes  = crescent bands: pink-white hot core on the cutting edge, crimson body, near-black blood on the
##              trailing edge (normal-blend body + additive core)
##   blood    = physical droplets that arc under gravity, splat on the ground and linger ~1.5 s; fine red mist
##   ash      = dark flakes and a few dull crimson embers (never orange-dominant: orange sparks are G.'s language)
##   iron     = pale steel-white sparks ONLY where metal scrapes (Q's dragged blade tip)
##   light    = his eye slits and blade cracks: dim at full HP, brighter as he bleeds, white-hot eyes in R
## Played on every client; the gameplay never reads any of it.
##
##   HackanFx.play(w, d)   one-shot effects sent by HackanKit as World.fx("hkfx", d); d.k is the effect:
##       leech (every basic attack heal), regen (passive heal), q_charge, q_sweep, x_hit (Q's extra attacks),
##       w, w_pulse (an attack cut W's cooldown), e_charge, e_slash, e_hit, r
##       optional (lead, NOTES "Requests"): cost (a health-cost spurt), death
##   HackanFx.state(w, d)  "hk_state" {c, w, r} from the host: which of his auras are up. Every Hackan that sent
##                         a state is tracked: basic-attack trails, eye/blade glow, low-HP vapor, the W shell (reads
##                         the synced `shield`), R aura, afterimages, death and recall are driven from the synced unit.
##
## Sockets (blade_base, blade_mid, blade_tip, hand_R, hand_L, chest, head, eyes, pauldron, feet): HackanFx.socket()
## reads, in order, (1) the engine's sprite sockets (sprite block "sockets": "sockets.json", Unit.socket), (2)
## res://characters/hackan/fx/sockets.json (clip -> dir -> [frame -> {socket: [x, y, z]}], sheet px from the clip
## anchor), (3) FALLBACK offsets tuned on the old 8-direction sprites. Basic-attack trails use the clip's "blade"
## path (Unit.blade_path) when the sprite has one, else the blade_tip socket per frame, else an analytic arc.
##
## Performance: every particle/decal is a record in one HkLayer per world, drawn by three canvas items (ground,
## body, additive glow); no nodes per effect. Hard caps MAX_PARTS / MAX_DECALS; above SOFT_PARTS cosmetic debris is
## thinned. Bands and rings are single triangle-array commands.

# --- palette (PLAN.md section 2) ---
const BLOOD := Color(0.549, 0.024, 0.071)       # #8C0612
const BLOOD_DK := Color(0.278, 0.0, 0.031)      # #470008
const BLOOD_BK := Color(0.09, 0.0, 0.016)       # near-black blood edge
const CRIMSON := Color(0.941, 0.086, 0.165)     # #F0162A
const RIM := Color(1.0, 0.18, 0.18)             # #FF2E2E glow rim
const GCORE := Color(1.0, 0.541, 0.478)         # #FF8A7A glow core
const HOT := Color(1.0, 0.69, 0.659)            # #FFB0A8 hot slash core
const CORE := Color(1.0, 0.902, 0.878)          # #FFE6E0 white-hot (R eyes, cutting edges)
const EMBER := Color(1.0, 0.29, 0.10)           # #FF4A1A only as the dying tip of a crimson ember
const ASH := Color(0.13, 0.10, 0.10)
const SMOKE := Color(0.20, 0.07, 0.08)
const STEEL := Color(0.86, 0.89, 0.94)          # iron sparks (scrapes only)
const IRON := Color(0.23, 0.23, 0.25)           # #3A3A40 (chips)
const IRON_DK := Color(0.118, 0.118, 0.141)     # #1E1E24 W plate face (shade)
const IRON_LT := Color(0.165, 0.165, 0.188)     # #2A2A30 W plate face (lit)
const EDGE := Color(0.549, 0.565, 0.6)          # #8C9099 steel edge wear
const BODY := Color(0.769, 0.118, 0.188)        # #C41E30 opaque slash body (sat 0.85)
const BODY_DK := Color(0.557, 0.059, 0.118)     # #8E0F1E slash body toward the trailing side
const SPLAT_CORE := Color(0.227, 0.0, 0.031)    # #3A0008 blood decal core (>= 1.8:1 darker than the grass)
const WARN := Color(1.0, 0.22, 0.18)            # enemy-readable telegraph (engine's warning red)

const SQ := 0.62               # ground-plane squash for the camera tilt (same as Margulon/G.)
const GRAV := 1500.0
const MAX_PARTS := 1000
const SOFT_PARTS := 220
const MAX_DECALS := 200
const SOFT_DECALS := 60
const SHAKE := 1.0             # cosmetic camera shakes (E chop, R) on his own client only; the feel thread tunes it
const HITSTOP_X := 0.06        # cosmetic freeze of the victim on each Q X cut
const WAVE_SEG := 32           # Q wave segments
const SHELL_N := 11            # W iron lames (2 rows: 6 + 5)
const SPLATS := 6              # splat texture variants
const CHAR := "hackan"
const LOD_KINDS := ["mist", "ash", "ember", "spark", "chip", "smoke", "drop", "frag", "flame", "mote"]

## Socket fallbacks for the old sprites: [forward, right, height] in world px (forward/right on the ground plane,
## squashed by SQ on screen), per pose. Pose "" = idle/run/attack, "q" = Q charge (blade back and low), "e" = E raise
## (blade overhead), "r" = R plant (blade driven into the ground in front). Heights are from his feet (foot()).
## Measured on the old sheets (tools/hackan_fx --only=dbg); replaced by real sockets once anim delivers sockets.json.
const FALLBACK := {
	"": {"hand_R": [14, 26, 84], "hand_L": [10, -24, 88], "blade_base": [18, 30, 80], "blade_mid": [42, 44, 50],
		"blade_tip": [64, 56, 16], "chest": [6, 0, 100], "head": [4, 0, 147], "eyes": [12, 0, 133], "pauldron": [0, -34, 136],
		"pauldron_R": [0, 28, 132], "feet": [0, 0, 0]},
	"q": {"hand_R": [-6, 26, 70], "blade_base": [-10, 30, 66], "blade_mid": [-48, 40, 34], "blade_tip": [-86, 48, 4]},
	"e": {"hand_R": [4, 8, 196], "hand_L": [4, -8, 192], "blade_base": [4, 6, 200], "blade_mid": [8, 4, 252], "blade_tip": [12, 2, 304]},
	"r": {"hand_R": [30, 6, 110], "hand_L": [30, -6, 110], "blade_base": [40, 0, 100], "blade_mid": [44, 0, 50], "blade_tip": [48, 0, 0]},
}
## The old sheets hold the blade differently in each of their 8 rows (pose ""): [base x, y, tip x, y] screen px from
## the unit point at size 1, row 0 = facing right, clockwise.
const BLADE8 := [[18, -20, 70, 79], [-11, -16, 11, 105], [-44, 10, -66, 87], [-29, -42, -99, 21],
	[-15, -53, -70, -15], [7, -57, -7, -38], [26, -46, 70, -16], [29, -35, 88, 13]]

static var _fx := {}
static var _tex := {}
static var _sockets = null
static var profile := false       # the capture harness turns on the per-frame cost log
static var trace := Callable()    # the capture harness lists events with it


static func get_fx(w: World) -> HkLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _fx.get(id)
	if not is_instance_valid(f):
		f = HkLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_fx[id] = f
	return f


static func layer(w: World) -> HkLayer:
	return get_fx(w)


static func play(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		if trace.is_valid():
			trace.call(d)
		f.event(d)


static func state(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		f.set_state(d)


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	if not (id is int or id is float):
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


# ================================================================ textures ===

static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	match name:
		"glow":
			t = Vfx.glow()
		"puff":
			t = _make_puff(7)
		"puff2":
			t = _make_puff(19)
		"flare":
			t = _make_flare()
		"flame":
			t = _make_flame()
		_:
			if name.begins_with("splat"):
				t = _make_splat(int(name.trim_prefix("splat")))
	_tex[name] = t
	return t


## A soft, lumpy mist puff (64 px, white, alpha only): a few offset blobs so it never reads as a disc.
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


## A 4-point star (64 px): impact glints, the Q "ready" glint.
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


## A blood splat (64 px, COLOURED, already squashed to the ground plane): a lumpy main blob + satellite drops with a
## near-black #3A0008 core at full alpha, a ~1 px wet #F0162A rim (2.5 texels: splats draw at ~0.3-0.9 px per texel)
## and a #FFB0A8 wet speck. Drawn with a grey modulate that drops from 1.0 (fresh) to 0.6 (dry): the core goes DARKER
## (#230005), the rim dulls to #900D19; it never turns transparent until the last 15 % of its life. SPLATS variants.
static func _make_splat(sd: int) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + sd * 17
	var blobs: Array[Vector3] = []
	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.12)
		blobs.append(Vector3(cos(a) * r, sin(a) * r, rng.randf_range(0.15, 0.22)))
	for i in rng.randi_range(2, 4):
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.3, 0.42)
		blobs.append(Vector3(cos(a) * r, sin(a) * r, rng.randf_range(0.045, 0.07)))
	var sp := Vector2(rng.randf_range(-0.1, -0.03), rng.randf_range(-0.08, -0.02))
	var core := Color(0.227, 0.0, 0.031)
	var rim := Color(0.941, 0.086, 0.165)
	var hot := Color(1.0, 0.69, 0.659)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n - 0.5
			var v := ((y + 0.5) / n - 0.5) / SQ
			var best := -9.0
			for b in blobs:
				# signed distance in texels to the blob edge (positive inside)
				var dd := (b.z - Vector2(u - b.x, v - b.y).length()) * n
				best = maxf(best, dd)
			var a2 := clampf(best + 0.5, 0.0, 1.0)
			if a2 <= 0.0:
				img.set_pixel(x, y, Color(rim, 0.0))
				continue
			var c := core
			if best < 1.7:
				c = rim                  # hard 1-texel wet rim, no mid-tone gradient (mid reds match the grass luminance)
			var sd2 := Vector2(u - sp.x, (v - sp.y) * SQ).length() * n
			if sd2 < 2.6:
				c = c.lerp(hot, clampf(2.6 - sd2, 0.0, 1.0))
			img.set_pixel(x, y, Color(c, a2))
	return ImageTexture.create_from_image(img)


## A flame tongue (32x64, white, alpha only): round base, pointed wavy tip. R aura.
static func _make_flame() -> Texture2D:
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var v := 1.0 - (y + 0.5) / h            # 0 bottom, 1 top
			var u := (x + 0.5) / w - 0.5
			var half := 0.44 * pow(maxf(1.0 - v, 0.0), 0.75) * (0.4 + 0.6 * clampf(v * 5.0, 0.0, 1.0))
			var cx := 0.06 * sin(v * 7.0)
			var d := absf(u - cx) / maxf(half, 0.001)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * clampf((1.0 - v) * 1.6, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


# ================================================================= sockets ===

## Socket `name` of Hackan `u` as an offset from his unit position (screen px). See the header for the lookup order.
static func socket(u: Unit, name: String, pose := "") -> Vector2:
	if u == null:
		return Vector2.ZERO
	_sk_tick()
	var key := "%d%s%s" % [u.net_id, name, pose]
	var hit = _sk.get(key)
	if hit != null:
		return hit
	var r := _socket(u, name, pose)
	_sk[key] = r
	return r


## Per-frame cache of socket / feet lookups (they are asked many times per frame per Hackan).
static var _sk := {}
static var _sk_frame := -1


static func _sk_tick() -> void:
	var f := Engine.get_process_frames()
	if f != _sk_frame:
		_sk_frame = f
		_sk.clear()


static func _socket(u: Unit, name: String, pose := "") -> Vector2:
	# (1) engine sockets (sprite block "sockets")
	var si = u.sprite_info.get("socket_index") if u.sprite_info != null else null
	if name == "pauldron_R" and si is Dictionary and not (si as Dictionary).has("pauldron_R") and (si as Dictionary).has("pauldron") and (si as Dictionary).has("head"):
		# older sheets without pauldron_R: the left pauldron mirrored across the helm
		var pl := socket3(u, "pauldron")
		var hd := socket3(u, "head")
		if pl != Vector3.INF and hd != Vector3.INF:
			return Vector2(2.0 * hd.x - pl.x, pl.y + 6.0)
	if u.sprite != null and u.shown_clip != null and si is Dictionary and (si as Dictionary).has(name):
		if (name == "blade_tip" or name == "blade_mid") and (si as Dictionary).has("blade_base"):
			var g := _blade_above_ground(u, name)
			if g != Vector2.INF:
				return g
		var e: Vector2 = u.socket(name)
		if e != Vector2.INF:
			return e - u.global_position
	# (2) characters/hackan/fx/sockets.json
	if _sockets == null:
		_sockets = {}
		var path := "res://characters/%s/fx/sockets.json" % CHAR
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_sockets = parsed
	if u.sprite != null and u.shown_clip is Dictionary and not (_sockets as Dictionary).is_empty():
		var key := str(u.shown_clip.get("name", "idle"))
		var by_clip = _sockets.get(key)
		if not (by_clip is Dictionary) and key.contains("#"):
			var k := key.get_slice("#", 0).get_slice("@", 0)
			by_clip = _sockets.get(k + str(int(key.get_slice("#", 1)) + 1))
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(key.get_slice("@", 0).get_slice("#", 0), _sockets.get("idle"))
		if by_clip is Dictionary:
			var row = by_clip.get(str(u._row))
			if row is Array and row.size() > 0:
				var fr = row[clampi(u.sprite.frame, 0, row.size() - 1)]
				if fr is Dictionary and fr.get(name) is Array:
					var xy: Array = fr[name]
					var s: float = float(u.sprite_info.scale) * float(u.stats.get("size", 1.0))
					var off: Vector2 = Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))
					return off + Vector2(float(xy[0]), float(xy[1])) * s + u._body_offset()
	# (3) fallback offsets
	if pose == "" and (name == "blade_base" or name == "blade_tip" or name == "blade_mid") and u.sprite_info != null and int(u.sprite_info.get("dirs", 1)) == 8:
		var row := posmod(roundi(u._vis_face / (TAU / 8.0)), 8) if u._vis_face_on else posmod(roundi(u.face_angle / (TAU / 8.0)), 8)
		var b: Array = BLADE8[row]
		var bs := Vector2(float(b[0]), float(b[1]))
		var tp := Vector2(float(b[2]), float(b[3]))
		var o := tp if name == "blade_tip" else (bs if name == "blade_base" else bs.lerp(tp, 0.55))
		return o * float(u.stats.get("size", 1.0)) + u._body_offset()
	var tab: Dictionary = FALLBACK.get(pose, FALLBACK[""])
	var base: Dictionary = FALLBACK[""]
	var v: Array = tab.get(name, base.get(name, [0, 0, 90]))
	return ground_off(u.face_angle, float(v[0]), float(v[1]), float(v[2])) * float(u.stats.get("size", 1.0)) + Vector2(0, foot(u)) + u._body_offset()


## The final sheets render the planted / chopping blade through a ground holdout (cast_e f10-12, cast_r f8-14,
## death, stun, recall): the tip socket is then up to ~85 px BELOW the ground and the glow / drips / ground flash would
## float off the visible blade. Height above the ground from a socket offset (x, y, z): the sprites are rendered by
## an orthographic camera at 50 deg elevation, so h = -(y - offset.y) cos 50 + z sin 50 (sprite units, feet = 0).
## Returns the blade point clipped to where the blade enters the ground (offset from the unit position, with the
## body offset), or Vector2.INF when that point is above the ground (use the plain socket).
const GROUND_COS := 0.6427876
const GROUND_SIN := 0.7660444


static func _blade_above_ground(u: Unit, name: String) -> Vector2:
	var p := socket3(u, name)
	var b := socket3(u, "blade_base")
	if p == Vector3.INF or b == Vector3.INF:
		return Vector2.INF
	var oy: float = Vector2(u.sprite_info.offset).y * float(u.stats.get("size", 1.0)) + u._body_offset().y
	var hp := -(p.y - oy) * GROUND_COS + p.z * GROUND_SIN
	if hp >= 0.0:
		return Vector2.INF
	var hb := -(b.y - oy) * GROUND_COS + b.z * GROUND_SIN
	if hb <= 0.0:
		return Vector2(b.x, b.y)
	var t := hb / (hb - hp)
	return Vector2(lerpf(b.x, p.x, t), lerpf(b.y, p.y, t))


## E chop streak on the final sheets: from the blade tip in the last raised frame (cast_e hit - 1) to where the
## blade enters the ground in the hit frame, in his current direction row; offsets from the unit position (body
## offset included). [] when the sprite has no cast_e sockets (old sheets: the analytic streak is used).
static func chop_line(u: Unit) -> Array:
	if u == null or u.sprite_info == null or not (u.sprite_info.get("socket_index", {}) as Dictionary).has("blade_tip"):
		return []
	var list = (u.sprite_info.get("clips", {}) as Dictionary).get("cast_e")
	if not (list is Array) or (list as Array).is_empty():
		return []
	var clip: Dictionary = list[0]
	var hit := int(clip.get("hit", -1))
	if hit < 1:
		return []
	var t0 := u.socket_offset(clip, hit - 1, u._row, "blade_tip")
	var t1 := u.socket_offset(clip, hit, u._row, "blade_tip")
	var b1 := u.socket_offset(clip, hit, u._row, "blade_base")
	if t0 == Vector3.INF or t1 == Vector3.INF or b1 == Vector3.INF:
		return []
	var oy: float = Vector2(u.sprite_info.offset).y * float(u.stats.get("size", 1.0))
	var ht := -(t1.y - oy) * GROUND_COS + t1.z * GROUND_SIN
	var hb := -(b1.y - oy) * GROUND_COS + b1.z * GROUND_SIN
	var g := Vector2(t1.x, t1.y)
	if ht < 0.0 and hb > 0.0:
		var k := hb / (hb - ht)
		g = Vector2(lerpf(b1.x, t1.x, k), lerpf(b1.y, t1.y, k))
	var bo := u._body_offset()
	return [Vector2(t0.x, t0.y) + bo, g + bo]


## Where the blade meets the ground in `frame` of clip `clip_name` (first variant) in his current direction row: the
## blade's ground entry when the tip is under the ground holdout, else the tip; offset from the unit position with the
## body offset. Vector2.INF without sockets for that clip. Used for the R plant (cast_r hit frame).
static func clip_ground_point(u: Unit, clip_name: String, frame: int) -> Vector2:
	if u == null or u.sprite_info == null or not (u.sprite_info.get("socket_index", {}) as Dictionary).has("blade_tip"):
		return Vector2.INF
	var list = (u.sprite_info.get("clips", {}) as Dictionary).get(clip_name)
	if not (list is Array) or (list as Array).is_empty():
		return Vector2.INF
	var clip: Dictionary = list[0]
	var t := u.socket_offset(clip, frame, u._row, "blade_tip")
	var b := u.socket_offset(clip, frame, u._row, "blade_base")
	if t == Vector3.INF or b == Vector3.INF:
		return Vector2.INF
	var oy: float = Vector2(u.sprite_info.offset).y * float(u.stats.get("size", 1.0))
	var ht := -(t.y - oy) * GROUND_COS + t.z * GROUND_SIN
	var hb := -(b.y - oy) * GROUND_COS + b.z * GROUND_SIN
	var g := Vector2(t.x, t.y)
	if ht < 0.0 and hb > 0.0:
		var k := hb / (hb - ht)
		g = Vector2(lerpf(b.x, t.x, k), lerpf(b.y, t.y, k))
	return g + u._body_offset()


## Seconds from the start of clip `clip_name` to its "hit" frame (0 without that clip / hit).
static func clip_hit_time(u: Unit, clip_name: String) -> float:
	if u == null or u.sprite_info == null:
		return 0.0
	var list = (u.sprite_info.get("clips", {}) as Dictionary).get(clip_name)
	if not (list is Array) or (list as Array).is_empty():
		return 0.0
	var clip: Dictionary = list[0]
	return maxf(float(clip.get("hit", 0)), 0.0) / maxf(float(clip.get("fps", 12.0)), 1.0)


## His feet below the unit point. With sprite sockets: the "feet" socket of the frame shown (so ground effects sit
## under the drawn feet whatever the sprite offset); else 0.75 x radius (where the engine draws the unit ring).
static func foot(u: Unit) -> float:
	if u == null:
		return 50.0
	_sk_tick()
	var key := u.net_id
	var hit = _sk.get(key)
	if hit != null:
		return hit
	var r := _foot(u)
	_sk[key] = r
	return r


static func _foot(u: Unit) -> float:
	if u.sprite != null and u.shown_clip is Dictionary and u.sprite_info != null and (u.sprite_info.get("socket_index", {}) as Dictionary).has("feet"):
		var o := u.socket_offset(u.shown_clip, u.sprite.frame, u._row, "feet")
		if o != Vector3.INF:
			return o.y
	return 0.75 * u.radius


## Engine socket of the frame shown as (x, y, z) offset from the unit position (z = px toward the camera), with the
## sprite's lean; Vector3.INF when the shown clip has no socket data (old sheets, clips anim has not delivered yet).
static func socket3(u: Unit, name: String) -> Vector3:
	if u == null or u.sprite == null or not (u.shown_clip is Dictionary) or u.sprite_info == null:
		return Vector3.INF
	_sk_tick()
	var key := "%d3%s" % [u.net_id, name]
	var hit = _sk.get(key)
	if hit != null:
		return hit
	var r := _socket3(u, name)
	_sk[key] = r
	return r


static func _socket3(u: Unit, name: String) -> Vector3:
	if not (u.sprite_info.get("socket_index", {}) as Dictionary).has(name):
		return Vector3.INF
	var o := u.socket_offset(u.shown_clip, u.sprite.frame, u._row, name)
	if o == Vector3.INF:
		return o
	var b := u._body_offset()
	return Vector3(o.x + b.x, o.y + b.y, o.z)


## True when the sprite carries real socket data (engine block or fx/sockets.json).
static func has_sockets(u: Unit) -> bool:
	if u != null and u.sprite_info != null and not (u.sprite_info.get("socket_index", {}) as Dictionary).is_empty():
		return true
	return _sockets is Dictionary and not (_sockets as Dictionary).is_empty()


## A point `fwd` ahead, `right` to his right and `h` up, seen through the game camera (ground squashed by SQ).
static func ground_off(face: float, fwd: float, right: float, h: float) -> Vector2:
	var fd := Vector2.from_angle(face)
	var rt := fd.rotated(PI * 0.5)
	var g := fd * fwd + rt * right
	return Vector2(g.x, g.y * SQ - h)


# ========================================================== shape helpers ===

## A quad strip (left edge L, right edge R, colours per rung on each side) as ONE triangle-array command.
static func strip2(n, L: PackedVector2Array, R: PackedVector2Array, CL: PackedColorArray, CR: PackedColorArray) -> void:
	var m := mini(L.size(), R.size())
	if m < 2:
		return
	if n is Rec:
		(n as Rec).strip(L, R, CL, CR)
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
		cols[i * 2] = CL[i]
		cols[i * 2 + 1] = CR[i]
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


## A star-shaped polygon around `c` as one triangle fan (splats, pools, plates).
static func fan(n: CanvasItem, c: Vector2, pts: PackedVector2Array, col: Color, col_c = null) -> void:
	var m := pts.size()
	if m < 3:
		return
	var vp := PackedVector2Array()
	vp.resize(m + 1)
	var vc := PackedColorArray()
	vc.resize(m + 1)
	vp[0] = c
	vc[0] = col if col_c == null else (col_c as Color)
	var idx := PackedInt32Array()
	idx.resize(m * 3)
	for i in m:
		vp[i + 1] = pts[i]
		vc[i + 1] = col
		idx[i * 3] = 0
		idx[i * 3 + 1] = i + 1
		idx[i * 3 + 2] = (i + 1) % m + 1
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, vp, vc)


## A ring band on the ground (true circle: gameplay areas are not squashed) from r0 to r1, one command.
static func ring(n, c: Vector2, r0: float, r1: float, col_in: Color, col_out: Color, a0 := 0.0, a1 := TAU, seg := 48, sq := 1.0) -> void:
	var L := PackedVector2Array()
	var R := PackedVector2Array()
	var CL := PackedColorArray()
	var CR := PackedColorArray()
	for i in seg + 1:
		var a := lerpf(a0, a1, float(i) / seg)
		var d := Vector2(cos(a), sin(a) * sq)
		L.append(c + d * r0)
		R.append(c + d * r1)
		CL.append(col_in)
		CR.append(col_out)
	strip2(n, L, R, CL, CR)


## The crescent of a slash along an arc (centre c, radius r, angles a0 (tail) -> a1 (head)): `w` thick at the head,
## tapering to the tail; the outer (cutting) edge gets `c_out`, the inner trailing edge `c_in`. `squash` < 1 tilts it
## onto the ground plane.
static func crescent(n: CanvasItem, c: Vector2, r: float, a0: float, a1: float, w: float, c_out: Color, c_in: Color,
		seg := 28, squash := 1.0) -> void:
	if absf(a1 - a0) < 0.01 or w <= 0.5:
		return
	var L := PackedVector2Array()
	var R := PackedVector2Array()
	var CL := PackedColorArray()
	var CR := PackedColorArray()
	for i in seg + 1:
		var u := float(i) / seg                         # 0 tail .. 1 head
		var a := lerpf(a0, a1, u)
		var th := pow(u, 0.8) * (1.0 - pow(maxf(u - 0.9, 0.0) * 10.0, 2.0) * 0.85)
		var d := Vector2(cos(a), sin(a) * squash)
		L.append(c + d * r)
		R.append(c + d * (r - w * maxf(th, 0.02)))
		CL.append(Color(c_out, c_out.a * (0.25 + 0.75 * u)))
		CR.append(Color(c_in, c_in.a * u))
	strip2(n, L, R, CL, CR)


## A thin lens shape from a to b (a blade streak), `w` wide in the middle.
static func lens(n: CanvasItem, a: Vector2, b: Vector2, w: float, col_mid: Color, col_edge: Color, seg := 12) -> void:
	var d := b - a
	if d.length() < 1.0:
		return
	var nrm := d.normalized().orthogonal()
	var L := PackedVector2Array()
	var R := PackedVector2Array()
	var CL := PackedColorArray()
	var CR := PackedColorArray()
	for i in seg + 1:
		var u := float(i) / seg
		var s := sin(PI * u)
		L.append(a + d * u + nrm * w * 0.5 * s)
		R.append(a + d * u - nrm * w * 0.5 * s)
		var c := col_edge.lerp(col_mid, s)
		CL.append(c)
		CR.append(c)
	strip2(n, L, R, CL, CR)


## Jagged irregular blob outline (a blood splat on the ground), radius r, `k` vertices.
static func blob(rng: RandomNumberGenerator, r: float, k := 11, rough := 0.35) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var ph := rng.randf() * TAU
	for i in k:
		var a := ph + TAU * i / k
		var rr := r * (1.0 - rough * 0.5 + rough * rng.randf())
		pts.append(Vector2(cos(a) * rr, sin(a) * rr * SQ))
	return pts


## Everything Hackan draws, one per world.
class HkLayer extends Node2D:
	var world: World
	var states := {}          # Hackan net_id -> last "hk_state"
	var hk := {}              # Hackan net_id -> tracked per-unit state (see _track)
	var parts: Array = []     # particles (see _add)
	var decals: Array = []    # ground marks: {kind, p, t, life, ...}
	var anims: Array = []     # timed shapes: {k, t, dur, ...}
	var slowed := {}          # E victims: unit id -> {t, dur, ...}
	var rng := RandomNumberGenerator.new()
	var life := 0.0
	var ground: DrawNode
	var back: DrawNode        # additive, UNDER the units: light behind his body (R pillar/aura, W glow) never tints him
	var glow: DrawNode
	var lod := 1.0            # crowd factor: clamp(2 / visible Hackans, 0.35, 1) scales one-shot particle counts
	var soft_parts := SOFT_PARTS
	var soft_decals := SOFT_DECALS
	var tex: Texture2D
	var puff: Texture2D
	var puff2: Texture2D
	var flare: Texture2D
	var flame: Texture2D
	var splats: Array[Texture2D] = []
	var _poses := {}          # per-frame cache: Hackan id -> pose ("", q, e, r)
	var _chest := {}          # per-frame cache: Hackan id -> chest socket (lifesteal motes home onto it)
	var _backs: Array = []    # per frame: particles drawn BEHIND the units (back mist in the ground canvas, flames additive)
	var peak := 0
	var _recs := {}           # static shapes recorded once (HackanFx.Rec)
	var cost_us := 0
	var last_us := 0
	var peak_us := 0
	var prof := [0, 0, 0, 0]  # update / ground / body / glow us, summed (harness budget log)

	func _ready() -> void:
		z_index = 2
		process_priority = 60
		rng.randomize()
		tex = HackanFx.tex("glow")
		puff = HackanFx.tex("puff")
		puff2 = HackanFx.tex("puff2")
		flare = HackanFx.tex("flare")
		flame = HackanFx.tex("flame")
		for i in SPLATS:
			splats.append(HackanFx.tex("splat%d" % i))
		ground = DrawNode.new()
		ground.draw_func = _draw_ground
		ground.z_index = 0
		back = DrawNode.new()
		back.draw_func = _draw_back
		back.material = Vfx.add_material()
		back.z_index = 1
		if world != null and world.under_layer != null:
			world.under_layer.add_child(ground)
			world.under_layer.add_child(back)
		else:
			add_child(ground)
			add_child(back)
		glow = DrawNode.new()
		glow.draw_func = _draw_glow
		glow.material = Vfx.add_material()
		glow.z_index = 1
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground) and ground.get_parent() != self:
			ground.queue_free()
		if is_instance_valid(back) and back.get_parent() != self:
			back.queue_free()

	func set_state(d: Dictionary) -> void:
		var id := int(d.get("c", 0))
		if id == 0:
			return
		states[id] = d
		_track(id)

	## Per-Hackan state; created by hk_state or any event that names him as the caster.
	func _track(id: int) -> Dictionary:
		var s = hk.get(id)
		if s is Dictionary:
			return s
		var n := {"seq": -1, "drip": 0.0, "breath": 0.0, "aura": 0.0, "smoke": 0.0, "ghost": 0.0, "step": 0.0, "side": 1.0,
			"pos": Vector2.INF, "vel": Vector2.ZERO, "dead": false, "r": false, "w": false, "flare": 0.0, "glow": 0.2,
			"shell": {}, "qc": 0.0, "recall": 0.0, "drain": 0.0}
		hk[id] = n
		return n

	# ------------------------------------------------------------ particles ---
	## kind: "drop" (blood: falls and splats), "mist"/"smoke" (soft puffs), "ash" (dark flake, drifts up), "chip"
	## (stone/iron chip, falls), "frag" (W plate fragment), "spark" (additive streak), "ember" (additive dot, rises),
	## "mote" (additive, homes onto unit `home`, screen space), "flame" (additive tongue), "glint" (flare star).
	## p = ground point, z = height (screen y = p.y - z). Optional: fu (unit id: moves with it), g (gravity).
	func _add(kind: String, p: Vector2, z: float, v: Vector2, vz: float, life_s: float, size: float, col: Color, extra := {}) -> void:
		if parts.size() > soft_parts and LOD_KINDS.has(kind) and rng.randf() < float(parts.size() - soft_parts) / float(soft_parts) * 1.5:
			return
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var q := {"k": kind, "p": p, "z": z, "v": v, "vz": vz, "t": 0.0, "life": life_s, "s": size, "col": col, "drag": 0.0}
		q.merge(extra, true)
		if q.has("fu"):
			var u := HackanFx.unit(q.fu)
			q["last"] = u.global_position if u != null else p
		parts.append(q)

	## A one-shot count scaled by the crowd factor (probabilistic rounding, so small counts survive on average).
	func _n(n: int) -> int:
		return int(float(n) * lod + rng.randf())

	func _blood(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, up: float, size := 1.0) -> void:
		for i in _n(n):
			var a := dir.angle() + rng.randf_range(-spread, spread)
			var sp := speed * rng.randf_range(0.3, 1.0)
			# either dark (#470008) or bright crimson: a mid red has the grass's luminance and vanishes on it
			var dark := rng.randf() < 0.6
			var col := BLOOD_DK if dark else Color(0.82, 0.06, 0.14).lerp(CRIMSON, rng.randf() * 0.5)
			_add("drop", p + Vector2(rng.randf_range(-5, 5), rng.randf_range(-3, 3)), z, Vector2.from_angle(a) * sp,
				up * rng.randf_range(0.35, 1.1), 2.5, rng.randf_range(2.0, 4.4) * size, col, {"drag": 1.1})

	func _mist(p: Vector2, z: float, n: int, r: float, col := BLOOD, life_s := 0.8, rise := 20.0, behind := false) -> void:
		for i in _n(n):
			var a := rng.randf() * TAU
			_add("mist", p + Vector2.from_angle(a) * rng.randf() * r * 0.4, z + rng.randf_range(-10, 10), Vector2.from_angle(a) * rng.randf_range(20, 80),
				rise * rng.randf_range(0.5, 1.5), life_s * rng.randf_range(0.7, 1.25), r * rng.randf_range(0.45, 0.8), col,
				{"drag": 2.2, "g": 0.0, "tx": rng.randi() % 2, "back": behind})

	func _sparks(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, col := CRIMSON, life_s := 0.3) -> void:
		for i in _n(n):
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("spark", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.4, 1.0), rng.randf_range(-40, 160),
				life_s * rng.randf_range(0.6, 1.2), rng.randf_range(1.3, 2.4), col, {"drag": 3.0, "g": 700.0})

	func _ash(p: Vector2, z: float, n: int, r: float, up := 60.0) -> void:
		for i in _n(n):
			var a := rng.randf() * TAU
			if rng.randf() < 0.3:
				_add("ember", p + Vector2.from_angle(a) * rng.randf() * r, z, Vector2.from_angle(a) * rng.randf_range(10, 50), up * rng.randf_range(0.6, 1.6),
					rng.randf_range(0.5, 1.0), rng.randf_range(1.2, 2.0), CRIMSON, {"g": -30.0, "drag": 1.5})
			else:
				_add("ash", p + Vector2.from_angle(a) * rng.randf() * r, z, Vector2.from_angle(a) * rng.randf_range(10, 60), up * rng.randf_range(0.6, 1.6),
					rng.randf_range(0.6, 1.2), rng.randf_range(1.6, 3.0), ASH, {"g": -20.0, "drag": 1.2, "rot": rng.randf() * TAU, "av": rng.randf_range(-8, 8)})

	func _glint(p: Vector2, size: float, col: Color, life_s := 0.18) -> void:
		_add("glint", p, 0.0, Vector2.ZERO, 0.0, life_s, size, col, {"g": 0.0})

	func _splat(p: Vector2, r: float, col := BLOOD, life_s := 1.6) -> void:
		# level of detail: past SOFT_DECALS small splats are thinned (pools, cracks and the fissure never are)
		if decals.size() > soft_decals and r < 14.0 and rng.randf() < float(decals.size() - soft_decals) / float(soft_decals) * 1.5:
			return
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		decals.append({"kind": "splat", "p": p, "r": r, "t": 0.0, "life": life_s, "col": col, "v": rng.randi() % SPLATS,
			"fx": 1.0 if rng.randf() < 0.5 else -1.0})

	func _pool(p: Vector2, r: float, life_s: float, grow := 0.6) -> void:
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		decals.append({"kind": "pool", "p": p, "r": r, "t": 0.0, "life": life_s, "grow": grow, "pts": HackanFx.blob(rng, r, 14, 0.22)})

	func _print(p: Vector2, dir: Vector2, side: float, life_s: float, a: float, big := false) -> void:
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		var rt := dir.rotated(PI * 0.5) * side * (11.0 if big else 9.0)
		decals.append({"kind": "print", "p": p + Vector2(rt.x, rt.y * SQ), "dir": dir, "t": 0.0, "life": life_s, "a": a, "big": big})

	## Where a victim is hit (chest height, screen): from its sprite top when known.
	func _hit_victim(u: Unit, p: Vector2) -> Vector2:
		if u == null:
			return p + Vector2(0, -50)
		if u.sprite_info != null:
			var top := float(u.sprite_info.get("top", 100.0)) * float(u.sprite_info.get("scale", 1.0)) * float(u.stats.get("size", 1.0))
			return u.global_position + Vector2(0, -clampf(top * 0.45, 30.0, 90.0))
		return u.global_position + Vector2(0, -maxf(u.radius, 20.0) * 0.9)

	# --------------------------------------------------------------- events ---
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var cid := int(d.get("c", 0))
		if cid != 0:
			_track(cid)
		match k:
			"leech":
				_ev_leech(d, p)
			"regen":
				var u := HackanFx.unit(d.get("u"))
				if u != null:
					_track(u.net_id)
					anims.append({"k": "regen", "u": u.net_id, "t": 0.0, "dur": 0.55, "n": clampi(int(float(d.get("n", 3))), 1, 14)})
			"q_charge":
				var u := HackanFx.unit(d.get("u"))
				if u == null:
					return
				var s := _track(u.net_id)
				s.flare = 0.35
				_cost(u)
				anims.append({"k": "qc", "u": u.net_id, "t": 0.0, "dur": float(d.get("dur", 1.0)), "r": float(d.get("r", 560.0)),
					"inner": float(d.get("inner", 280.0)), "dir": dir, "step": 0, "ready": false, "drip": 0.0, "scr": 0.0,
					"last": Vector2.INF, "team": u.team})
			"q_sweep":
				var u := HackanFx.unit(d.get("u", d.get("c")))
				var nz := PackedFloat32Array()
				for i in WAVE_SEG + 1:
					nz.append(rng.randf_range(-1.0, 1.0))
				anims.append({"k": "qs", "p": p, "dir": dir, "t": 0.0, "dur": 0.75, "r": float(d.get("r", 560.0)),
					"inner": float(d.get("inner", 280.0)), "prev": 0.0, "u": u.net_id if u != null else 0, "nz": nz})
				_splat(p + dir * 50.0, 16.0, BLOOD_DK, 2.0)
				_ash(p + dir * 60.0, 30.0, 6, 60.0, 80.0)
			"x_hit":
				_ev_x(d, p)
			"w":
				_ev_w(d)
			"w_pulse":
				var u := HackanFx.unit(d.get("u"))
				if u != null:
					anims.append({"k": "w_pulse", "u": u.net_id, "t": 0.0, "dur": 0.32})
					var s := _track(u.net_id)
					var sh: Dictionary = s.shell
					if not sh.is_empty():
						sh.flash = 0.25
					# one shard pulse: a plate splinter flung out of the shell
					var c := u.global_position
					var a := rng.randf() * TAU
					_add("frag", c + Vector2(cos(a), sin(a) * SQ) * 40.0, rng.randf_range(60, 110), Vector2(cos(a), sin(a)) * 260.0, 160.0, 0.5,
						rng.randf_range(4, 6), IRON_DK, {"rot": rng.randf() * TAU, "av": rng.randf_range(-14, 14), "drag": 2.0})
			"e_charge":
				var u := HackanFx.unit(d.get("u"))
				if u != null:
					var s := _track(u.net_id)
					s.flare = 0.5
					_cost(u)
					anims.append({"k": "ec", "u": u.net_id, "t": 0.0, "dur": float(d.get("dur", 0.4)), "acc": 0.0})
			"e_slash":
				_ev_e(d, p, dir)
			"e_hit":
				var u := HackanFx.unit(d.get("u"))
				var at := u.global_position if u != null else p
				anims.append({"k": "geyser", "p": at, "t": 0.0, "dur": 0.7, "acc": 0.0})
				_blood(at, 10.0, Vector2.UP, 18, 160.0, PI, 820.0, 1.15)
				_mist(at, 30.0, 4, 60.0, BLOOD, 0.9, 120.0)
				for i in 4:
					_splat(at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(10, 50), rng.randf_range(9, 16), BLOOD, 2.2)
				if u != null:
					u.hit_stop(0.05)
					slowed[u.net_id] = {"t": 0.0, "dur": 3.0, "drip": 0.0, "step": 0.0, "side": 1.0, "last": u.global_position}
			"r":
				# final sheets: cast_r plants the blade on its hit frame (f8 = 0.5 s); the burst waits for the plant
				var ur := HackanFx.unit(d.get("u"))
				var dl := HackanFx.clip_hit_time(ur, "cast_r") if ur != null and HackanFx.clip_ground_point(ur, "cast_r", 0) != Vector2.INF else 0.0
				if ur != null:
					_track(ur.net_id).flare = 0.8
				if dl > 0.02 and world != null:
					world.schedule_visual(maxf(dl - 0.03, 0.0), func(): _ev_r(d, p))
				else:
					_ev_r(d, p)
			"cost":
				var u := HackanFx.unit(d.get("u", d.get("c")))
				if u != null:
					_cost(u, true)
			"death":
				var u := HackanFx.unit(d.get("u", d.get("c")))
				if u != null:
					_death(u)

	## The health cost of a cast: a small blood spurt from his chest (he pays), or a glint at his eyes in R.
	## Played on q_charge, w and e_charge (the casts that cost health) until the kit sends "cost" itself.
	func _cost(u: Unit, forced := false) -> void:
		var s := _track(u.net_id)
		if bool(s.get("cost_ev", false)) and not forced:
			return
		if forced:
			s.cost_ev = true
		var st: Dictionary = states.get(u.net_id, {})
		if bool(st.get("r", false)):
			_glint(u.global_position + HackanFx.socket(u, "eyes"), 26.0, CORE, 0.2)
			return
		var ch := u.global_position + HackanFx.socket(u, "chest")
		var g := u.global_position.y + HackanFx.foot(u)
		var fd := Vector2.from_angle(u.face_angle)
		_blood(Vector2(ch.x, g), g - ch.y, fd.rotated(rng.randf_range(-0.6, 0.6)), 7, 150.0, 0.8, 260.0, 0.9)
		_mist(Vector2(ch.x, g), g - ch.y, 2, 34.0, BLOOD, 0.5)

	func _ev_leech(d: Dictionary, p: Vector2) -> void:
		# A basic attack landed: blood sprays out of the victim away from him, a crimson cut-flash, and blood motes
		# fly back into his chest (more of them with a bigger heal: n is 10 normally, up to 18 in R).
		var from: Vector2 = d.get("from", p - Vector2.RIGHT * 100.0)
		var away := (p - from).normalized()
		if away == Vector2.ZERO:
			away = Vector2.RIGHT
		var tu := HackanFx.unit(d.get("u"))
		var hp := _hit_victim(tu, p)
		var z := p.y - hp.y
		var home := int(d.get("c", 0))
		var st: Dictionary = states.get(home, {})
		var rage := bool(st.get("r", false))
		var n := clampi(int(float(d.get("n", 10)) * 0.32), 2, 6)
		_blood(p, z, away, 6 + n / 2, 330.0, 0.65, 240.0)
		_mist(p + away * 12.0, z, 2, 38.0, BLOOD, 0.55)
		_mist(p + away * 24.0, z, 1, 30.0, BLOOD_DK, 0.7)
		_sparks(p, z, away, 4, 420.0, 0.45, CRIMSON, 0.22)
		anims.append({"k": "hitflash", "p": hp, "t": 0.0, "dur": 0.16, "dir": away, "rage": rage})
		var hu := HackanFx.unit(home)
		if hu == null:
			return
		for i in maxi(_n(n), 2):
			var a := (-away).angle() + rng.randf_range(-2.0, 2.0)
			_add("mote", hp + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)), 0.0, Vector2.from_angle(a) * rng.randf_range(120, 260) + Vector2(0, -120),
				0.0, 1.6, rng.randf_range(2.4, 3.6) * (1.25 if rage else 1.0), (CRIMSON.lerp(HOT, 0.35) if rage else CRIMSON),
				{"home": home, "delay": 0.1 + 0.035 * i, "trail": [], "g": 0.0, "rage": rage})

	func _ev_x(d: Dictionary, p: Vector2) -> void:
		var i := int(d.get("i", 0))
		var from: Vector2 = d.get("from", p)
		var away := (p - from).normalized()
		if away == Vector2.ZERO:
			away = Vector2.RIGHT
		var tu := HackanFx.unit(d.get("u"))
		var hp := _hit_victim(tu, p)
		var z := p.y - hp.y
		var crit := bool(d.get("crit", false))
		# every X keeps the same orientation and steps down/sideways on the victim, so a burst of extra attacks stacks
		# up as separate crossed cuts (never one radial star)
		var step := Vector2(9.0 if i % 2 == 0 else -9.0, -16.0 + 13.0 * float(i % 4))
		anims.append({"k": "x", "p": hp + step, "t": 0.0, "dur": 0.46, "rot": away.angle() + PI * 0.5 + rng.randf_range(-0.08, 0.08), "crit": crit})
		_blood(p, z, away, 8, 400.0, 1.0, 300.0, 1.15)
		_blood(p, z, away.rotated(0.9), 3, 300.0, 0.3, 200.0, 0.8)
		_blood(p, z, away.rotated(-0.9), 3, 300.0, 0.3, 200.0, 0.8)
		_mist(p, z, 3, 50.0)
		_sparks(p, z, away, 3, 420.0, 0.35, BODY, 0.2)
		for j in 2:
			_splat(p + away * rng.randf_range(30, 80) + Vector2(rng.randf_range(-20, 20), rng.randf_range(-10, 10)), rng.randf_range(8, 14), BLOOD, 1.8)
		if tu != null:
			tu.hit_stop(HITSTOP_X * (1.35 if crit else 1.0))

	func _ev_w(d: Dictionary) -> void:
		var u := HackanFx.unit(d.get("u"))
		if u == null:
			return
		var s := _track(u.net_id)
		s.flare = 0.45
		_cost(u)
		anims.append({"k": "wcast", "u": u.net_id, "t": 0.0, "dur": 0.7, "acc": 0.0})
		# The shell: SHELL_N curved iron lames (forearm-sized, blackened, steel-worn rims, crimson seams) in two
		# overlapping bands, knees -> waist -> shoulders, that fly in and lock around him; it lives while his shield does.
		var plates := []
		# rows: [count, height of the plate centre from the feet, radius, plate height, angular span, phase]
		var rows := [[6, 50.0, 56.0, 40.0, 0.95, 0.0], [5, 96.0, 50.0, 42.0, 1.12, 0.3]]
		var i := 0
		for row in rows:
			for j in int(row[0]):
				var a: float = float(row[5]) + TAU * (float(j) + 0.5) / float(row[0]) + rng.randf_range(-0.1, 0.1)
				plates.append({"a": a, "h": float(row[1]) + rng.randf_range(-4, 4), "r": float(row[2]) + rng.randf_range(-2, 2),
					"tall": float(row[3]) * rng.randf_range(0.92, 1.08), "span": float(row[4]) * rng.randf_range(0.9, 1.05),
					"flare": rng.randf_range(5, 9), "notch": rng.randf_range(0.2, 0.8), "alive": true, "crack": rng.randf(),
					"delay": 0.1 + 0.03 * i})
				i += 1
		s.shell = {"t": 0.0, "plates": plates, "peak": 0.0, "flash": 0.0, "seen": false, "settle": 0.1 + 0.03 * i + 0.25}
		_ash(u.global_position, 20.0, 6, 50.0, 90.0)

	func _ev_e(d: Dictionary, p: Vector2, dir: Vector2) -> void:
		var ln := float(d.get("len", 700.0))
		var wd := float(d.get("w", 100.0))
		var u := HackanFx.unit(d.get("u", d.get("c")))
		# The fissure: a jagged crack 700 x 100 along the line that opens with the blade, glows, then closes in 1 s.
		var L := PackedVector2Array()
		var R := PackedVector2Array()
		var nrm := dir.orthogonal()
		var steps := 30
		var wob := 0.0
		for i in steps + 1:
			var f := float(i) / steps
			var env := pow(sin(PI * clampf(f * 1.05, 0.0, 1.0)), 0.45)
			wob = clampf(wob + rng.randf_range(-0.35, 0.35), -1.0, 1.0)
			var c := p + dir * (36.0 + (ln - 36.0) * f) + nrm * wob * wd * 0.12
			L.append(c + nrm * wd * 0.5 * env * rng.randf_range(0.55, 1.0))
			R.append(c - nrm * wd * 0.5 * env * rng.randf_range(0.55, 1.0))
		var branches := []
		for i in 7:
			var f := rng.randf_range(0.1, 0.92)
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var b0 := p + dir * (36.0 + (ln - 36.0) * f)
			var bp := PackedVector2Array([b0])
			var bd := (nrm * side + dir * rng.randf_range(-0.6, 0.6)).normalized()
			for j in 4:
				b0 += bd.rotated(rng.randf_range(-0.5, 0.5)) * rng.randf_range(14, 26)
				bp.append(b0)
			branches.append(bp)
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		decals.append({"kind": "fissure", "p": p, "dir": dir, "len": ln, "w": wd, "L": L, "R": R, "br": branches, "t": 0.0,
			"life": 2.6, "acc": 0.0, "done": 0.0})
		anims.append({"k": "chop", "u": u.net_id if u != null else 0, "p": p, "dir": dir, "t": 0.0, "dur": 0.3})
		if u != null and world != null and world.local_champion == u:
			world.shake(4.0 * SHAKE)

	func _ev_r(d: Dictionary, p: Vector2) -> void:
		var u := HackanFx.unit(d.get("u"))
		var c := u.global_position if u != null else p
		var tip := c + (HackanFx.socket(u, "blade_tip", "r") if u != null else Vector2(0, 20))
		if u != null:
			var gp := Vector2.INF
			var lst = (u.sprite_info.get("clips", {}) as Dictionary).get("cast_r") if u.sprite_info != null else null
			if lst is Array and not (lst as Array).is_empty():
				gp = HackanFx.clip_ground_point(u, "cast_r", int((lst as Array)[0].get("hit", 0)))
			if gp != Vector2.INF:
				tip = c + gp
		if u != null:
			var s := _track(u.net_id)
			s.flare = 0.8
		anims.append({"k": "r", "u": u.net_id if u != null else 0, "p": tip, "c": c, "t": 0.0, "dur": 1.5, "acc": 0.0})
		_blood(tip, 20.0, Vector2.UP, 30, 420.0, PI, 820.0, 1.2)
		# the burst mist sits BEHIND him (ground canvas): his body stays readable through the activation (review P0-V1)
		_mist(c + Vector2(0, -4), 10.0, 6, 110.0, BLOOD, 1.1, 30.0, true)
		_mist(c + Vector2(0, -4), 4.0, 4, 150.0, BLOOD_DK, 1.4, 6.0, true)
		_ash(c, 20.0, 12, 90.0, 180.0)
		for i in _n(12):
			var a := rng.randf() * TAU
			_add("chip", tip, 6.0, Vector2.from_angle(a) * rng.randf_range(120, 360), rng.randf_range(200, 520), 1.2, rng.randf_range(2.0, 4.0),
				IRON.darkened(rng.randf() * 0.5), {"rot": rng.randf() * TAU, "av": rng.randf_range(-12, 12), "drag": 1.0})
		# radial ground cracks from the planted blade
		var cr := []
		var nc := 6
		for i in nc:
			var a := TAU * i / nc + rng.randf_range(-0.35, 0.35)
			var pts := PackedVector2Array([tip])
			var q := tip
			var len_c := rng.randf_range(90, 260)
			var segs := 6
			for j in segs:
				var st := Vector2.from_angle(a + rng.randf_range(-0.7, 0.7)) * len_c / segs
				q += Vector2(st.x, st.y * SQ)
				pts.append(q)
			cr.append(pts)
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		decals.append({"kind": "rcrack", "p": tip, "cr": cr, "t": 0.0, "life": 3.2})
		_pool(tip, 46.0, 4.0, 0.5)
		if u != null and world != null and world.local_champion == u:
			world.shake(7.0 * SHAKE)

	func _death(u: Unit) -> void:
		var s := _track(u.net_id)
		if bool(s.get("died_fx", false)):
			return
		s.died_fx = true
		s.drain = 1.6
		s.shell = {}
		_pool(u.global_position + Vector2(0, HackanFx.foot(u)), 52.0, 7.0, 1.6)
		_blood(u.global_position, 60.0, Vector2.DOWN, 10, 90.0, PI, 80.0, 1.0)
		_mist(u.global_position, 30.0, 4, 60.0, BLOOD_DK, 1.2, 30.0)

	# -------------------------------------------------------------- process ---
	func _process(delta: float) -> void:
		var t0 := Time.get_ticks_usec()
		life += delta
		delta = minf(delta, 0.05)
		_poses.clear()
		_update_units(delta)
		_update_anims(delta)
		_update_slowed(delta)
		_update_parts(delta)
		_update_decals(delta)
		peak = maxi(peak, parts.size())
		queue_redraw()
		glow.queue_redraw()
		if is_instance_valid(ground):
			ground.queue_redraw()
		if is_instance_valid(back):
			back.queue_redraw()
		if HackanFx.profile:
			last_us = cost_us
			if life > 1.0:
				peak_us = maxi(peak_us, cost_us)
			cost_us = Time.get_ticks_usec() - t0
			prof[0] += cost_us

	func _update_decals(delta: float) -> void:
		var keep: Array = []
		for dc in decals:
			dc.t = float(dc.t) + delta
			if float(dc.t) >= float(dc.life):
				continue
			if str(dc.kind) == "fissure":
				var ft := float(dc.t)
				var p0: Vector2 = dc.p
				var d1: Vector2 = dc.dir
				var ln := float(dc.len)
				# spurts and chips race along with the head, then mist seeps out while it is open
				var head := clampf(ft / 0.14, 0.0, 1.0) * ln
				var done := float(dc.done)
				while done + 80.0 <= head:
					done += 80.0
					var at := p0 + d1 * done
					_blood(at, 4.0, Vector2.UP, 3, 140.0, PI, 560.0, 0.9)
					for j in 1:
						_add("chip", at, 4.0, d1.orthogonal() * rng.randf_range(-160, 160), rng.randf_range(200, 420), 1.0, rng.randf_range(2.0, 3.6),
							IRON.darkened(0.3 + rng.randf() * 0.4), {"rot": rng.randf() * TAU, "av": rng.randf_range(-10, 10), "drag": 1.0})
				dc.done = done
				var open := _fissure_open(ft, float(dc.life))
				dc.acc = float(dc.acc) + delta * 26.0 * open
				while float(dc.acc) >= 1.0:
					dc.acc = float(dc.acc) - 1.0
					var at2 := p0 + d1 * rng.randf_range(40.0, ln)
					_add("mist", at2, 0.0, Vector2(rng.randf_range(-10, 10), 0), rng.randf_range(30, 70), rng.randf_range(0.7, 1.2),
						rng.randf_range(16, 28), BLOOD if rng.randf() < 0.7 else BLOOD_DK, {"drag": 1.0, "g": 0.0, "tx": rng.randi() % 2})
			keep.append(dc)
		decals = keep

	func _update_parts(delta: float) -> void:
		_chest.clear()
		_backs.clear()
		var keep: Array = []
		for q in parts:
			q.t = float(q.t) + delta
			if float(q.t) >= float(q.life):
				continue
			var k: String = q.k
			if q.has("fu"):
				var fu := HackanFx.unit(q.fu)
				if fu != null:
					var lp: Vector2 = q.last
					q.p = Vector2(q.p) + (fu.global_position - lp)
					q.last = fu.global_position
			if k == "mote":
				# screen space: drifts out, then homes into his chest (or `to` socket) and is absorbed
				var u := HackanFx.unit(q.get("home"))
				var tr: Array = q.trail
				tr.append(Vector2(q.p))
				if tr.size() > 3:
					tr.pop_front()
				if float(q.t) > float(q.delay) and u != null and not u.dead:
					var target: Vector2
					if q.has("to"):
						target = u.global_position + HackanFx.socket(u, str(q.to), str(q.get("pose", "")))
					else:
						var ck = _chest.get(u.net_id)
						if ck == null:
							ck = HackanFx.socket(u, "chest")
							_chest[u.net_id] = ck
						target = u.global_position + Vector2(ck)
					var to: Vector2 = target - Vector2(q.p)
					var pull := 2200.0 * (float(q.t) - float(q.delay) + 0.25)
					q.v = Vector2(q.v).lerp(to.normalized() * minf(pull, 950.0), minf(delta * 8.0, 1.0))
					if to.length() < 14.0:
						if not q.has("to"):
							anims.append({"k": "absorb", "u": int(q.home), "t": 0.0, "dur": 0.22, "rage": bool(q.get("rage", false))})
						continue
				else:
					q.v = Vector2(q.v) * maxf(1.0 - 3.0 * delta, 0.0)
				q.p = Vector2(q.p) + Vector2(q.v) * delta
				keep.append(q)
				continue
			var dr := float(q.drag)
			if dr > 0.0:
				q.v = Vector2(q.v) * maxf(1.0 - dr * delta, 0.0)
			q.p = Vector2(q.p) + Vector2(q.v) * delta
			var g := float(q.get("g", GRAV))
			q.vz = float(q.vz) - g * delta
			q.z = float(q.z) + float(q.vz) * delta
			if q.has("av"):
				q.rot = float(q.get("rot", 0.0)) + float(q.av) * delta
			if float(q.z) <= 0.0 and g > 0.0:
				if k == "drop":
					if rng.randf() < 0.5:
						_splat(q.p, maxf(float(q.s) * rng.randf_range(1.6, 2.6), 4.5), q.col, rng.randf_range(1.4, 1.9))
					continue
				if (k == "chip" or k == "frag") and float(q.vz) < -150.0:
					q.vz = -float(q.vz) * 0.3
					q.v = Vector2(q.v) * 0.5
					q.z = 0.0
				else:
					q.z = 0.0
					q.vz = 0.0
					q.v = Vector2(q.v) * 0.6
					q.av = 0.0
			if q.get("back", false):
				_backs.append(q)
			keep.append(q)
		parts = keep

	# ----------------------------------------------------------- per Hackan ---
	func _pose(u: Unit) -> String:
		var cached = _poses.get(u.net_id)
		if cached != null:
			return str(cached)
		var r := _pose_scan(u)
		_poses[u.net_id] = r
		return r

	func _pose_scan(u: Unit) -> String:
		for a in anims:
			if int(a.get("u", -1)) == u.net_id:
				match str(a.k):
					"qc":
						return "q"
					"ec":
						return "e"
					"r":
						if float(a.t) < 0.9:
							return "r"
		return ""

	func _update_units(delta: float) -> void:
		# budget share: continuous emitters (drips, vapor, aura) thin out when many Hackans are on screen
		var vis := 0
		for id in hk.keys():
			var uu := HackanFx.unit(id)
			if uu != null and uu.visible and not uu.dead:
				vis += 1
		var share := clampf(2.0 / maxf(float(vis), 1.0), 0.35, 1.0)
		lod = share
		soft_parts = int(SOFT_PARTS * (0.3 + 0.7 * share))
		soft_decals = int(SOFT_DECALS * (0.5 + 0.5 * share))
		for id in hk.keys():
			var s: Dictionary = hk[id]
			var u := HackanFx.unit(id)
			if u == null:
				hk.erase(id)
				states.erase(id)
				continue
			var st: Dictionary = states.get(id, {})
			var c := u.global_position
			var last: Vector2 = s.pos
			var vel := Vector2.ZERO
			if last != Vector2.INF and delta > 0.0:
				vel = (c - last) / delta
				if vel.length() > 2000.0:
					vel = Vector2.ZERO          # teleport/respawn
			s.pos = c
			s.vel = Vector2(s.vel).lerp(vel, 0.3)
			var moving := Vector2(s.vel).length() > 40.0
			s.flare = maxf(float(s.flare) - delta, 0.0)
			var rage := bool(st.get("r", false)) and not u.dead
			var wup := bool(st.get("w", false)) and not u.dead
			# death: glow drains, a pool spreads (also without a "death" event from the kit)
			if u.dead and not bool(s.dead):
				_death(u)
			if not u.dead and bool(s.dead):
				s.died_fx = false
			s.dead = u.dead
			s.drain = maxf(float(s.drain) - delta, 0.0)
			# R ended while he lives: the aura gutters out
			if bool(s.r) and not rage and not u.dead:
				anims.append({"k": "gutter", "u": int(id), "t": 0.0, "dur": 0.8})
				var hd := HackanFx.socket(u, "head")
				_ash(Vector2(c.x + hd.x, c.y), -hd.y, 14, 40.0, 60.0)
				_mist(Vector2(c.x + hd.x, c.y), -hd.y, 4, 50.0, SMOKE, 1.0, 50.0)
			s.r = rage
			_update_shell(u, s, wup, delta)
			s.w = wup
			if u.dead or not u.visible:
				continue
			var miss := 1.0 - clampf(u.hp / maxf(float(u.stats.max_hp), 1.0), 0.0, 1.0)
			# blade-crack glow: dim at full HP, brighter as he bleeds; Q charge steps it up; R blazes
			var target := 0.18 + 0.82 * pow(miss, 1.3)
			target = maxf(target, float(s.qc))
			if rage:
				target = 1.0
			s.glow = lerpf(float(s.glow), target, minf(delta * 6.0, 1.0))
			# basic-attack swing trails
			if u._act_on and u.anim_act == Unit.ANIM_ATTACK and u._seen_seq != int(s.seq):
				s.seq = u._seen_seq
				_start_swing(u, rage, wup)
			var pose := _pose(u)
			# the blade drips, faster the more health he is missing
			s.drip = float(s.drip) + delta * (0.5 + 5.0 * miss + (3.0 if rage else 0.0)) * share
			while float(s.drip) >= 1.0:
				s.drip = float(s.drip) - 1.0
				var tip := c + HackanFx.socket(u, "blade_tip", pose)
				var mid := c + HackanFx.socket(u, "blade_mid", pose)
				var at := tip.lerp(mid, rng.randf() * 0.5)
				var g := c.y + HackanFx.foot(u)
				_add("drop", Vector2(at.x, g), maxf(g - at.y, 4.0), Vector2(rng.randf_range(-10, 10), 0), -30.0, 1.2, rng.randf_range(1.6, 2.6), BLOOD_DK)
			# low HP: red vapor breathes out of the helm slits (from 50% missing, scaling)
			if miss > 0.5:
				s.breath = float(s.breath) + delta * (5.0 + 20.0 * (miss - 0.5) / 0.5) * share
				var eyes := HackanFx.socket(u, "eyes", pose)
				var fd := Vector2.from_angle(u.face_angle)
				while float(s.breath) >= 1.0:
					s.breath = float(s.breath) - 1.0
					_add("mist", Vector2(c.x + eyes.x + rng.randf_range(-5, 5), c.y), -eyes.y + rng.randf_range(-3, 3), Vector2(fd.x * rng.randf_range(10, 35), fd.y * 10.0),
						rng.randf_range(35, 70), rng.randf_range(0.8, 1.2), rng.randf_range(15, 24), CRIMSON.darkened(0.05),
						{"drag": 1.6, "g": 0.0, "tx": rng.randi() % 2, "fu": int(id)})
			# recall: red mist circling him
			if u.flags & Unit.F_RECALL:
				s.recall = float(s.recall) + delta * 18.0
				while float(s.recall) >= 1.0:
					s.recall = float(s.recall) - 1.0
					var a := life * 2.2 + rng.randf_range(-0.4, 0.4) + (PI if rng.randf() < 0.5 else 0.0)
					var rr := rng.randf_range(54, 70)
					_add("mist", c + Vector2(0, HackanFx.foot(u)) + Vector2(cos(a), sin(a) * SQ) * rr, rng.randf_range(4, 30), Vector2(-sin(a), cos(a) * SQ) * 90.0,
						rng.randf_range(20, 60), rng.randf_range(0.6, 0.9), rng.randf_range(14, 22), BLOOD, {"drag": 0.4, "g": 0.0, "tx": rng.randi() % 2})
			if rage:
				_rage_aura(u, s, delta, moving, share)

	func _rage_aura(u: Unit, s: Dictionary, delta: float, moving: bool, share: float) -> void:
		var c := u.global_position
		var id := u.net_id
		# flame tongues from the shoulders and helm + dark smoke
		s.aura = float(s.aura) + delta * 26.0 * share
		while float(s.aura) >= 1.0:
			s.aura = float(s.aura) - 1.0
			var pick := rng.randf()
			var at: Vector2
			if pick < 0.38:
				at = HackanFx.socket(u, "pauldron")
			elif pick < 0.7:
				at = HackanFx.socket(u, "pauldron_R")
			else:
				at = HackanFx.socket(u, "head")
			at += Vector2(rng.randf_range(-12, 12), rng.randf_range(-6, 6))
			_add("flame", Vector2(c.x + at.x, c.y), -at.y, Vector2(rng.randf_range(-12, 12), 0), rng.randf_range(90, 170), rng.randf_range(0.35, 0.6),
				rng.randf_range(15, 23), CRIMSON, {"g": 0.0, "fu": id, "back": true})
		s.smoke = float(s.smoke) + delta * 6.0 * share
		while float(s.smoke) >= 1.0:
			s.smoke = float(s.smoke) - 1.0
			var at2 := HackanFx.socket(u, "head" if rng.randf() < 0.5 else "pauldron")
			_add("smoke", Vector2(c.x + at2.x, c.y), -at2.y + 10.0, Vector2(rng.randf_range(-15, 15), 0), rng.randf_range(50, 90), rng.randf_range(0.7, 1.1),
				rng.randf_range(12, 20), SMOKE, {"g": 0.0, "drag": 0.8, "tx": rng.randi() % 2})
		if moving and u.sprite != null:
			s.ghost = float(s.ghost) - delta
			if float(s.ghost) <= 0.0:
				s.ghost = 0.075
				u._ghost(c + u.sprite.position, Color(0.7, 0.04, 0.08, 0.42), 0.3)
			# blood-pool footprints
			s.step = float(s.step) + Vector2(s.vel).length() * delta
			if float(s.step) >= 46.0:
				s.step = 0.0
				s.side = -float(s.side)
				_print(c + Vector2(0, HackanFx.foot(u)), Vector2(s.vel).normalized(), float(s.side), 2.4, 0.85, true)

	func _update_slowed(delta: float) -> void:
		for id in slowed.keys():
			var v: Dictionary = slowed[id]
			var u := HackanFx.unit(id)
			v.t = float(v.t) + delta
			if u == null or u.dead or float(v.t) >= float(v.dur):
				slowed.erase(id)
				continue
			var k := 1.0 - float(v.t) / float(v.dur)
			var c := u.global_position
			var hp := _hit_victim(u, c)
			v.drip = float(v.drip) + delta * (3.0 + 12.0 * k)
			while float(v.drip) >= 1.0:
				v.drip = float(v.drip) - 1.0
				_add("drop", c + Vector2(rng.randf_range(-14, 14), rng.randf_range(-4, 4)), (c.y - hp.y) * rng.randf_range(0.6, 1.1),
					Vector2(rng.randf_range(-20, 20), 0), rng.randf_range(-20, 40), 1.2, rng.randf_range(2.2, 3.6), BLOOD if rng.randf() < 0.6 else BLOOD_DK)
			var lp: Vector2 = v.last
			var mv := c.distance_to(lp)
			v.last = c
			if mv > 0.5 and mv < 200.0:
				v.step = float(v.step) + mv
				if float(v.step) >= 30.0:
					v.step = 0.0
					v.side = -float(v.side)
					_print(c + Vector2(0, HackanFx.foot(u)), (c - lp).normalized(), float(v.side), 2.2, 0.35 + 0.6 * k)

	# --------------------------------------------------------------- swings ---
	func _start_swing(u: Unit, rage: bool, wup: bool) -> void:
		var clip = u.shown_clip
		var hit := -1
		var strike := -1
		var nm := ""
		if clip is Dictionary:
			hit = int(clip.get("hit", -1))
			strike = int(clip.get("strike", -1))
			nm = str(clip.get("name", ""))
		if hit > 0 and strike < 0:
			strike = maxi(hit - 3, 0)
		var v2 := nm.contains("#1") or nm.contains("attack2") or (nm == "" and u.anim_variant % 2 == 1)
		anims.append({"k": "swing", "u": u.net_id, "seq": u._seen_seq, "t": 0.0, "dur": 9.0, "on": true, "pts": [],
			"face": u.face_angle, "v2": v2, "rage": rage, "w": wup, "hit": hit, "strike": strike, "prog": 0.0, "lf": -1.0,
			"wind": maxf(float(u.anim_windup), 0.12)})

	## A point of the analytic swing (old sprites without blade data): `prog` 0..1 through the cut, outer = tip.
	func _swing_pt(u: Unit, a: Dictionary, prog: float, outer: bool) -> Vector2:
		var face := float(a.face)
		var big := 1.2 if bool(a.rage) else 1.0
		var ang: float
		var h: float
		if not bool(a.v2):
			ang = face + lerpf(1.45, -1.35, prog)      # downward diagonal: his right, high -> his left, low
			h = lerpf(150.0, 40.0, prog)
		else:
			ang = face + lerpf(-1.4, 1.45, prog)       # rising backhand: left, low -> right, high
			h = lerpf(44.0, 140.0, prog)
		var r := (104.0 if outer else 40.0) * big
		if not outer:
			h = lerpf(h, 100.0, 0.5)
		return u.global_position + Vector2(0, HackanFx.foot(u)) + Vector2(cos(ang) * r, sin(ang) * r * SQ - h) * float(u.stats.get("size", 1.0))

	func _swing_fade(a: Dictionary) -> float:
		return (0.34 if bool(a.w) else 0.2) + (0.06 if bool(a.rage) else 0.0)

	func _tick_swing(a: Dictionary, delta: float) -> bool:
		var pts: Array = a.pts
		var fade := _swing_fade(a)
		for p in pts:
			p.age = float(p.age) + delta
		while not pts.is_empty() and float(pts[0].age) >= fade:
			pts.pop_front()
		var u := HackanFx.unit(a.u)
		if bool(a.on):
			if u == null or u.dead or u._seen_seq != int(a.seq) or not u._act_on:
				a.on = false
			else:
				var prog := float(a.prog)
				var np := prog
				var ff := float(u._frame_f)
				if int(a.hit) > 0 and ff >= 0.0:
					np = clampf((ff - float(a.strike) + 0.3) / (float(a.hit) - float(a.strike) + 0.6), 0.0, 1.0)
				else:
					var w := float(a.wind)
					np = clampf((float(a.t) - w * 0.45) / (w * 0.6), 0.0, 1.0)
				var clip = u.shown_clip
				var socketed := HackanFx.has_sockets(u)
				if clip is Dictionary and not (clip.get("blade", {}) as Dictionary).is_empty() and ff >= 0.0:
					# real blade path from the sprite (dense samples between the frames)
					var lf := float(a.lf)
					if lf < 0.0:
						lf = float(a.strike) - 0.001
					var at := u.global_position + u._body_offset()
					for smp in u.blade_path(clip, u._row, lf + 0.0001, ff):
						var tip3: Vector3 = smp[1]
						var base3: Vector3 = smp[2]
						pts.append({"tip": at + Vector2(tip3.x, tip3.y), "base": at + Vector2(base3.x, base3.y), "age": 0.0})
					a.lf = ff
				elif socketed:
					if np > 0.0 and np < 1.0:
						pts.append({"tip": u.global_position + HackanFx.socket(u, "blade_tip"), "base": u.global_position + HackanFx.socket(u, "blade_base"), "age": 0.0})
				elif np > prog:
					var sub := clampi(int((np - prog) * 40.0) + 1, 1, 10)
					for i in sub:
						var f := lerpf(prog, np, float(i + 1) / sub)
						pts.append({"tip": _swing_pt(u, a, f, true), "base": _swing_pt(u, a, f, false), "age": (np - f) * 0.05})
				if np >= 1.0 and prog < 1.0:
					# the edge flashes as the cut ends
					var tp := _swing_pt(u, a, 1.0, true) if not socketed else u.global_position + HackanFx.socket(u, "blade_tip")
					_glint(tp, 20.0, HOT, 0.12)
				a.prog = np
				if np >= 1.0:
					a.on = false
				if bool(a.on) and np > 0.2 and rng.randf() < 0.5 and not pts.is_empty():
					# dark blood flicks off the blade
					var last: Dictionary = pts[pts.size() - 1]
					var tp2: Vector2 = last.tip
					var g := u.global_position.y + HackanFx.foot(u)
					_add("drop", Vector2(tp2.x, g), maxf(g - tp2.y, 2.0), Vector2(rng.randf_range(-60, 60), rng.randf_range(-20, 20)), 60.0, 1.2,
						rng.randf_range(1.6, 2.6), BLOOD_DK)
		return bool(a.on) or not pts.is_empty()

	## The swing crescent (review P1-V6). which 0 (normal blend): an OPAQUE crimson #C41E30 body from the cutting edge,
	## darkening to #8E0F1E, closed by a solid #470008 / near-black trailing edge (no transparent salmon fan); which 1
	## (additive): a 1-2 px white-pink hot core right on the cutting edge (+ W's faint offset after-trail).
	func _draw_swing(n: CanvasItem, a: Dictionary, which: int) -> void:
		var pts: Array = a.pts
		var m := pts.size()
		if m < 2:
			return
		var fade := _swing_fade(a)
		var rage := bool(a.rage)
		var tipv := PackedVector2Array()
		var inner := PackedVector2Array()
		var ka := PackedFloat32Array()
		for i in m:
			var p: Dictionary = pts[i]
			var age := clampf(float(p.age) / fade, 0.0, 1.0)
			var k := 1.0 - age * age                                           # holds opaque, then goes quickly
			var uu := float(i) / maxf(m - 1, 1)                               # 0 old end .. 1 the blade now
			var tail := clampf(uu * 1.6, 0.0, 1.0)
			# crescent profile: pointed at both ends, thickest ~65 % along (a moon, not a flat band)
			var prof := pow(sin(PI * clampf(pow(uu, 1.6) * 0.94 + 0.03, 0.0, 1.0)), 0.7)
			var tip: Vector2 = p.tip
			var base: Vector2 = p.base
			tipv.append(tip)
			var wd := minf(0.32 * tip.distance_to(base), 24.0 if not rage else 28.0) * prof * (0.3 + 0.7 * k)
			inner.append(tip + (base - tip).normalized() * wd)
			ka.append(k * (0.55 + 0.45 * tail))
		if which == 0:
			var E1 := PackedVector2Array()
			var E2 := PackedVector2Array()
			var CB := PackedColorArray()
			var CD := PackedColorArray()
			var CE := PackedColorArray()
			var CF := PackedColorArray()
			for i in m:
				var d := inner[i] - tipv[i]
				E1.append(inner[i] - d * 0.1)
				E2.append(inner[i] + d * 0.28 + d.limit_length(1.5))
				CB.append(Color(BODY.lightened(0.08) if rage else BODY, 0.95 * ka[i]))
				CD.append(Color(BODY_DK, 0.95 * ka[i]))
				CE.append(Color(BLOOD_DK, 0.95 * ka[i]))
				CF.append(Color(BLOOD_BK, 0.9 * ka[i]))
			HackanFx.strip2(n, tipv, E1, CB, CD)          # body
			HackanFx.strip2(n, E1, E2, CE, CF)            # dark trailing edge
		else:
			var R := PackedVector2Array()
			var CL2 := PackedColorArray()
			var CR2 := PackedColorArray()
			for i in m:
				var d2 := inner[i] - tipv[i]
				R.append(tipv[i] + d2.limit_length(3.0 if not rage else 4.0))
				var kc := minf(ka[i] * 1.5, 1.0)                 # the cutting edge stays white-hot while the body fades
				CL2.append(Color(CORE, kc))
				CR2.append(Color(HOT, 0.5 * kc))
			HackanFx.strip2(n, tipv, R, CL2, CR2)
			if bool(a.w):
				# W's faint after-trail: a second, offset ghost of the cut
				var L3 := PackedVector2Array()
				var R3 := PackedVector2Array()
				var C4 := PackedColorArray()
				var C5 := PackedColorArray()
				for i in m:
					var base3: Vector2 = pts[i].base
					L3.append(tipv[i].lerp(base3, 0.15) + Vector2(0, 7))
					R3.append(tipv[i].lerp(base3, 0.5) + Vector2(0, 7))
					C4.append(Color(CRIMSON, 0.4 * ka[i]))
					C5.append(Color(CRIMSON, 0.0))
				HackanFx.strip2(n, L3, R3, C4, C5)

	# -------------------------------------------------------------- W shell ---
	func _update_shell(u: Unit, s: Dictionary, wup: bool, delta: float) -> void:
		var sh: Dictionary = s.shell
		if sh.is_empty():
			return
		sh.t = float(sh.t) + delta
		sh.flash = maxf(float(sh.get("flash", 0.0)) - delta, 0.0)
		var amt := u.shield
		if amt > 0.0:
			sh.seen = true
		sh.peak = maxf(float(sh.peak), amt)
		var plates: Array = sh.plates
		var alive := 0
		for pl in plates:
			if bool(pl.alive):
				alive += 1
		var gone := u.dead or (float(sh.t) > 0.5 and amt <= 0.0) or (float(sh.t) > 1.0 and not wup and not bool(sh.seen)) or float(sh.t) > 8.0
		if gone:
			for pl in plates:
				if bool(pl.alive):
					_shatter_plate(u, pl, true)
			var g := u.global_position.y + HackanFx.foot(u)
			var ch := u.global_position + HackanFx.socket(u, "chest")
			_mist(Vector2(ch.x, g), g - ch.y, 5, 70.0, BLOOD, 0.8, 40.0, true)
			anims.append({"k": "shatter", "p": ch, "t": 0.0, "dur": 0.3})
			s.shell = {}
			return
		var frac := amt / maxf(float(sh.peak), 1.0) if float(sh.peak) > 0.0 else 1.0
		sh.frac = frac
		var want := clampi(ceili(frac * SHELL_N - 0.001), 1, SHELL_N)
		while alive > want:
			# lose the plate nearest the camera first (the damage reads)
			var best: Dictionary = {}
			var by := -INF
			for pl in plates:
				if bool(pl.alive):
					var yy := sin(float(pl.a)) + rng.randf() * 0.3
					if yy > by:
						by = yy
						best = pl
			if best.is_empty():
				break
			_shatter_plate(u, best, false)
			alive -= 1

	## Screen position (x, y) of a plate's centre + its depth (z > 0: in front of him). Plates do not spin: iron
	## locks in place; they only breathe a little.
	func _plate_pos(u: Unit, pl: Dictionary, t: float) -> Vector3:
		var e := _plate_lock(pl, t)
		var a := float(pl.a)
		var r := float(pl.r) * lerpf(2.2, 1.0, e) * float(u.stats.get("size", 1.0))
		var h := (float(pl.h) + lerpf(70.0, 0.0, e)) * _hscale(u)
		var c := u.global_position + Vector2(0, HackanFx.foot(u))
		return Vector3(c.x + cos(a) * r, c.y + sin(a) * r * SQ - h, sin(a))

	## Shell height scale: the drawn helm height over the old sheets' 147 px (1.0 without sockets).
	func _hscale(u: Unit) -> float:
		var hd := HackanFx.socket3(u, "head")
		if hd == Vector3.INF:
			return 1.0
		return clampf((HackanFx.foot(u) - hd.y + u._body_offset().y) / 147.0, 0.6, 1.4)

	func _plate_lock(pl: Dictionary, t: float) -> float:
		var lock := clampf((t - float(pl.delay)) / 0.2, 0.0, 1.0)
		return 1.0 - pow(1.0 - lock, 3.0)

	func _shatter_plate(u: Unit, pl: Dictionary, all: bool) -> void:
		pl.alive = false
		var sh: Dictionary = _track(u.net_id).shell
		var t := float(sh.get("t", 1.0))
		var pp := _plate_pos(u, pl, t)
		var g := u.global_position.y + HackanFx.foot(u)
		var at := Vector2(pp.x, g)
		var z := g - pp.y
		var out := (Vector2(pp.x, pp.y) - (u.global_position + Vector2(0, -60))).normalized()
		# blackened iron chips with steel edges + deep blood (never pink)
		for i in _n(3 if all else 5):
			_add("frag", at, z, (out * rng.randf_range(120, 300)).rotated(rng.randf_range(-0.6, 0.6)), rng.randf_range(80, 260), rng.randf_range(0.6, 1.0),
				rng.randf_range(4.0, 7.0), IRON_DK if rng.randf() < 0.6 else IRON_LT, {"rot": rng.randf() * TAU, "av": rng.randf_range(-16, 16), "drag": 1.2})
		_sparks(at, z, out, 3, 380.0, 0.6, CRIMSON, 0.2)
		_blood(at, z, out, 3, 180.0, 0.6, 120.0, 0.9)

	## One plate: a curved lame (arc segment of the shell ellipse) with angular clipped ends, the lower edge flared out.
	## which 0 (normal blend): iron face lit by its facing, 1 px steel rim on top; which 1 (additive): crimson seam
	## glowing along its lower edge and ends, cracks once the shield is below 70 %. Front plates at 0.5 alpha.
	## The shell, cached: once every plate is locked and nothing flashes, each (front, which) layer is recorded once into
	## one triangle array (HackanFx.Rec) and replayed with his position; rebuilt when a plate is lost or it cracks.
	func _draw_shell(n: CanvasItem, u: Unit, sh: Dictionary, front: bool, which: int) -> void:
		var c0 := u.global_position + Vector2(0, HackanFx.foot(u))
		var settled := float(sh.t) > float(sh.get("settle", 9.0)) and float(sh.get("flash", 0.0)) <= 0.0
		if not settled:
			_draw_shell_raw(n, u, sh, front, which, c0)
			return
		var alive := 0
		for pl in sh.plates:
			if bool(pl.alive):
				alive += 1
		var key := "%d|%d|%d|%d" % [alive, 1 if float(sh.get("frac", 1.0)) < 0.7 else 0, 1 if front else 0, which]
		var slot := "rec%d%d" % [1 if front else 0, which]
		var rc = sh.get(slot)
		if rc == null or str(sh.get(slot + "k", "")) != key:
			rc = HackanFx.Rec.new()
			_draw_shell_raw(rc, u, sh, front, which, Vector2.ZERO)
			sh[slot] = rc
			sh[slot + "k"] = key
		(rc as HackanFx.Rec).replay(n, c0)

	func _draw_shell_raw(n, u: Unit, sh: Dictionary, front: bool, which: int, c0: Vector2) -> void:
		var plates: Array = sh.plates
		var t := float(sh.t)
		var frac := float(sh.get("frac", 1.0))
		var fl := float(sh.get("flash", 0.0)) / 0.25
		var sz := float(u.stats.get("size", 1.0))
		var hsc := _hscale(u)
		var seg := 5
		for pl in plates:
			if not bool(pl.alive) or t < float(pl.delay):
				continue
			var a := float(pl.a)
			var infront := sin(a) > -0.08
			if infront != front:
				continue
			var e := _plate_lock(pl, t)
			var r := float(pl.r) * lerpf(2.2, 1.0, e) * sz
			var h := (float(pl.h) + lerpf(70.0, 0.0, e)) * hsc
			var hw := float(pl.span) * 0.5
			var tall := float(pl.tall) * hsc
			var fo := float(pl.flare)
			var top := PackedVector2Array()
			var bot := PackedVector2Array()
			var bev := PackedVector2Array()
			for k in seg + 1:
				var v := float(k) / seg
				var aa := a - hw + 2.0 * hw * v
				# a lame: straight top with clipped corners, the lower edge drawn down to a point (tasset/scale read)
				var at := a - hw * 0.86 + 2.0 * hw * 0.86 * v
				var cb := Vector2(cos(aa), sin(aa) * SQ)
				var ct := Vector2(cos(at), sin(at) * SQ)
				var cusp := tall * 0.38 * (1.0 - absf(2.0 * v - 1.0))
				bot.append(c0 + cb * (r + fo) + Vector2(0, -h + tall * 0.5 + cusp))
				top.append(c0 + ct * r + Vector2(0, -h - tall * 0.5))
			for k in seg + 1:
				bev.append(top[k].lerp(bot[k], 0.16))
			var alpha := (0.5 if front else 1.0) * minf(e * 1.5, 1.0)
			if which == 0:
				# key light from the upper left: plates on his screen-left are lit; faces #2A2A30 lit -> #141418 shade
				var lit := clampf(0.5 - 0.5 * cos(a) + 0.25 * sin(a), 0.0, 1.0)
				var face := IRON_DK.lerp(IRON_LT, lit)
				var CT := PackedColorArray()
				var CB := PackedColorArray()
				var CV := PackedColorArray()
				var CW := PackedColorArray()
				for k in seg + 1:
					var side := float(k) / seg
					var sl := 0.12 * (1.0 - side) * lit
					CV.append(Color(EDGE.darkened(0.35).lerp(face, 0.3 + 0.4 * side), alpha))     # bevel band, catches light
					CW.append(Color(face.lightened(sl), alpha))
					CT.append(Color(face.lightened(sl), alpha))
					CB.append(Color(face.darkened(0.45), alpha))
				HackanFx.strip2(n, top, bev, CV, CW)
				HackanFx.strip2(n, bev, bot, CT, CB)
				# steel edge wear: full outline (bright on the top rim, dark on the lower edge)
				var ea := minf((0.6 + 0.4 * lit) * alpha * 1.5, 1.0)
				n.draw_polyline(top, Color(EDGE, ea), 1.0)
				n.draw_line(top[0], bot[0], Color(EDGE, 0.6 * ea), 1.0)
				n.draw_line(top[seg], bot[seg], Color(EDGE, 0.6 * ea), 1.0)
				n.draw_polyline(bot, Color(0.03, 0.03, 0.04, alpha), 1.4)
				# a rivet near the top, a notch in the lower edge
				var rv := bev[seg / 2] + Vector2(0, 3.0)
				n.draw_rect(Rect2(rv - Vector2(1, 1), Vector2(2, 2)), Color(EDGE, ea))
				var nk := int(float(pl.notch) * (seg - 1)) + 1
				var nm := bot[nk].lerp(top[nk], 0.3)
				var a0 := bot[nk - 1].lerp(bot[nk], 0.6)
				var a1 := bot[nk].lerp(bot[nk + 1], 0.4)
				if absf((nm - a0).cross(a1 - a0)) > 0.001:
					n.draw_colored_polygon(PackedVector2Array([a0, nm, a1]), Color(0.03, 0.03, 0.04, alpha))
				if frac < 0.7:
					var k2 := float(pl.crack)
					var m := int(k2 * (seg - 1))
					n.draw_polyline(PackedVector2Array([top[m].lerp(top[m + 1], 0.5), top[m + 1].lerp(bot[m + 1], 0.45), bot[m + 1].lerp(bot[mini(m + 2, seg)], 0.5)]),
						Color(0.02, 0.0, 0.0, alpha), 1.6)
			else:
				var g := (0.5 + 0.5 * (1.0 - e)) + fl * 0.8
				var sa := (0.8 if front else 0.6) * g
				# crimson seams: blood-light leaking from under each lame (lower edge) and at its ends
				var inb := PackedVector2Array()
				for k in seg + 1:
					inb.append(bot[k].lerp(top[k], 0.1))
				n.draw_polyline(inb, Color(CRIMSON, sa), 1.6)
				n.draw_line(bot[0].lerp(top[0], 0.1), top[0].lerp(bot[0], 0.3), Color(CRIMSON, 0.55 * sa), 1.2)
				if e < 1.0 and e > 0.55:
					var mid := top[seg / 2].lerp(bot[seg / 2], 0.5)
					n.draw_texture_rect(tex, Rect2(mid - Vector2(14, 10), Vector2(28, 20)), false, Color(CRIMSON, 0.7))
				if frac < 0.7:
					var k3 := float(pl.crack)
					var m3 := int(k3 * (seg - 1))
					n.draw_polyline(PackedVector2Array([top[m3].lerp(top[m3 + 1], 0.5), top[m3 + 1].lerp(bot[m3 + 1], 0.45), bot[m3 + 1].lerp(bot[mini(m3 + 2, seg)], 0.5)]),
						Color(CRIMSON, 0.9 * sa), 1.2)

	# ---------------------------------------------------------------- anims ---
	func _update_anims(delta: float) -> void:
		var keep: Array = []
		for a in anims:
			a.t = float(a.t) + delta
			var k := str(a.k)
			if k == "swing":
				if _tick_swing(a, delta):
					keep.append(a)
				continue
			if float(a.t) >= float(a.dur):
				if k == "qc":
					var s0: Dictionary = _track(int(a.u))
					s0.qc = 0.0
				continue
			match k:
				"qc":
					_tick_qc(a, delta)
				"qs":
					_tick_qs(a)
				"ec":
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					a.acc = float(a.acc) + delta * 90.0
					var top := u.global_position + HackanFx.socket(u, "blade_tip", "e")
					while float(a.acc) >= 1.0:
						a.acc = float(a.acc) - 1.0
						var ang := rng.randf() * TAU
						_add("mote", top + Vector2.from_angle(ang) * rng.randf_range(50, 100), 0.0, Vector2.from_angle(ang + PI * 0.5) * 120.0, 0.0,
							0.4, rng.randf_range(1.8, 2.8), HOT if rng.randf() < 0.3 else CRIMSON,
							{"home": int(a.u), "delay": 0.0, "trail": [], "to": "blade_tip", "pose": "e"})
				"wcast":
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					# blood runs from his fist up his arm (bright beads crawling from hand_L to the pauldron)
					if float(a.t) < 0.4:
						a.acc = float(a.acc) + delta * 40.0
						while float(a.acc) >= 1.0:
							a.acc = float(a.acc) - 1.0
							var hand := u.global_position + HackanFx.socket(u, "hand_L")
							_add("mote", hand + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)), 0.0, Vector2(0, -80), 0.0, 0.35,
								rng.randf_range(1.8, 2.6), CRIMSON, {"home": int(a.u), "delay": 0.0, "trail": [], "to": "pauldron"})
						if rng.randf() < 0.5:
							var hand2 := u.global_position + HackanFx.socket(u, "hand_L")
							var g := u.global_position.y + HackanFx.foot(u)
							_add("drop", Vector2(hand2.x, g), g - hand2.y, Vector2(rng.randf_range(-20, 20), 0), 0.0, 1.0, rng.randf_range(1.8, 2.8), BLOOD_DK)
				"r":
					var u := HackanFx.unit(a.get("u"))
					var c: Vector2 = a.c
					if u != null:
						c = u.global_position
					# the mist pillar keeps rising for ~0.8 s
					if float(a.t) < 0.8:
						a.acc = float(a.acc) + delta * 40.0 * lod
						while float(a.acc) >= 1.0:
							a.acc = float(a.acc) - 1.0
							# the pillar starts above his helm (a column, not a haze around his body)
							var hz := -HackanFx.socket(u, "head").y + HackanFx.foot(u) if u != null else 150.0
							_add("mist", c + Vector2(rng.randf_range(-12, 12), HackanFx.foot(u) + rng.randf_range(-4, 4)), hz + rng.randf_range(10, 40), Vector2(rng.randf_range(-12, 12), 0),
								rng.randf_range(260, 520), rng.randf_range(0.7, 1.1), rng.randf_range(16, 28), BLOOD if rng.randf() < 0.65 else BLOOD_DK,
								{"g": 0.0, "drag": 0.6, "tx": rng.randi() % 2, "back": true})
				"geyser":
					if float(a.t) < 0.35:
						a.acc = float(a.acc) + delta * 60.0
						var gp: Vector2 = a.p
						while float(a.acc) >= 1.0:
							a.acc = float(a.acc) - 1.0
							_add("drop", gp + Vector2(rng.randf_range(-6, 6), rng.randf_range(-3, 3)), 6.0, Vector2(rng.randf_range(-60, 60), rng.randf_range(-30, 30)),
								rng.randf_range(600, 900), 2.0, rng.randf_range(2.4, 4.2), BLOOD if rng.randf() < 0.7 else BLOOD_DK, {"drag": 0.6})
				"regen":
					var u := HackanFx.unit(a.get("u"))
					if u != null and not bool(a.get("sp", false)):
						a.sp = true
						var ch := u.global_position + HackanFx.socket(u, "chest")
						for i in mini(int(a.n), 6):
							var ang := rng.randf() * TAU
							_add("mote", ch + Vector2(cos(ang), sin(ang) * 0.7) * rng.randf_range(40, 60), 0.0, Vector2.ZERO, 0.0, 0.6, rng.randf_range(1.6, 2.4),
								BLOOD.lerp(CRIMSON, 0.5), {"home": int(a.u), "delay": 0.05, "trail": []})
			keep.append(a)
		anims = keep

	func _tick_qc(a: Dictionary, delta: float) -> void:
		var u := HackanFx.unit(a.get("u"))
		if u == null or u.dead:
			a.t = 99.0
			return
		var s: Dictionary = _track(u.net_id)
		var f := clampf(float(a.t) / float(a.dur), 0.0, 1.0)
		# the cracks brighten in three steps (0.25 / 0.5 / 0.75 s), each with a pulse
		var step := mini(int(f * 4.0), 3)
		s.qc = 0.4 + 0.2 * step
		if step > int(a.step):
			a.step = step
			var bm := u.global_position + HackanFx.socket(u, "blade_mid", "q")
			_glint(bm, 20.0 + 8.0 * step, CRIMSON, 0.16)
			_ash(Vector2(bm.x, u.global_position.y + HackanFx.foot(u)), u.global_position.y + HackanFx.foot(u) - bm.y, 2, 16.0, 50.0)
		if f >= 0.8 and not bool(a.ready):
			a.ready = true
			anims.append({"k": "ready", "u": u.net_id, "t": 0.0, "dur": 0.26})
		var c := u.global_position
		var tip := c + HackanFx.socket(u, "blade_tip", "q")
		var g := c.y + HackanFx.foot(u)
		# blood drips from the tip
		a.drip = float(a.drip) + delta * (6.0 + 10.0 * f)
		while float(a.drip) >= 1.0:
			a.drip = float(a.drip) - 1.0
			_add("drop", Vector2(tip.x + rng.randf_range(-4, 4), g), maxf(g - tip.y, 2.0) + 4.0, Vector2(rng.randf_range(-10, 10), 0), -20.0, 1.0,
				rng.randf_range(1.8, 2.8), BLOOD)
		# moving: the tip scrapes the ground (steel sparks) and cuts a thin glowing groove behind him
		var vel: Vector2 = s.vel
		var gp := Vector2(tip.x, maxf(tip.y, g - 4.0))
		if vel.length() > 40.0:
			var back := -vel.normalized()
			a.scr = float(a.scr) + delta * 34.0
			while float(a.scr) >= 1.0:
				a.scr = float(a.scr) - 1.0
				var sp := STEEL if rng.randf() < 0.75 else HOT
				_add("spark", gp + Vector2(rng.randf_range(-3, 3), 0), 2.0, (back.rotated(rng.randf_range(-0.7, 0.7)) * rng.randf_range(160, 380)),
					rng.randf_range(80, 240), rng.randf_range(0.12, 0.26), rng.randf_range(1.0, 1.6), sp, {"drag": 3.5, "g": 900.0})
			var lp: Vector2 = a.last
			if lp != Vector2.INF and lp.distance_to(gp) > 6.0 and lp.distance_to(gp) < 120.0:
				if decals.size() >= MAX_DECALS:
					decals.pop_front()
				decals.append({"kind": "groove", "a": lp, "b": gp, "t": 0.0, "life": 2.2})
				a.last = gp
			elif lp == Vector2.INF or lp.distance_to(gp) >= 120.0:
				a.last = gp
		else:
			a.last = gp

	func _sweep_head(t: float) -> float:
		var f := clampf(t / 0.17, 0.0, 1.0)
		return 1.0 - pow(1.0 - f, 2.6)

	func _tick_qs(a: Dictionary) -> void:
		# droplets, crimson streaks and ash fly off the head of the wave as it passes
		var f := _sweep_head(float(a.t))
		var prev := float(a.prev)
		a.prev = f
		if f <= prev:
			return
		var d0: Vector2 = a.dir
		var a0 := d0.angle() + PI * 0.5
		var steps := int((f - prev) * 22.0 * (0.4 + 0.6 * lod)) + 1
		var R := float(a.r) * (0.6 + 0.4 * f)
		for s in steps:
			var hf := lerpf(prev, f, float(s + 1) / steps)
			var ang := a0 - PI * hf
			var tip := Vector2(a.p) + Vector2.from_angle(ang) * R * rng.randf_range(0.7, 1.0)
			var tang := Vector2.from_angle(ang - PI * 0.5)
			_blood(tip, 40.0, (tang * 0.6 + Vector2.from_angle(ang) * 0.7).normalized(), 2, 460.0, 0.35, 220.0, 0.9)
			_sparks(tip, 42.0, tang, 1, 620.0, 0.25, HOT if s % 2 == 0 else CRIMSON, 0.25)
			if s % 2 == 0:
				_mist(tip, 30.0, 1, 50.0, BLOOD, 0.6)
				_ash(tip, 30.0, 1, 20.0, 60.0)

	## Q's wave (review P1-V6): a travelling crescent band ~80 thick at the head that rolls right -> left across the 180
	## deg front, spanning at most ~75 deg behind its head (never a filled half-disc). Torn, saw-toothed trailing edge,
	## jagged cutting edge; which 0: opaque crimson body + near-black trailing edge; which 1: white-hot cutting-edge core,
	## the outer (sweet-spot) band hotter, speed lines and the head light.
	func _draw_wave(n: CanvasItem, a: Dictionary, which: int) -> void:
		var t := float(a.t)
		var head := _sweep_head(t)
		var post := clampf((t - 0.17) / 0.28, 0.0, 1.0)
		var fa := 1.0 - post * post
		if fa <= 0.0:
			return
		var d0: Vector2 = a.dir
		var a0 := d0.angle() + PI * 0.5
		var aw := a0 - PI * head
		var R := float(a.r) * (0.6 + 0.4 * head) * (1.0 + 0.04 * post)
		var span := minf(PI * head, PI * 0.42) * (1.0 - post)
		if span < 0.02:
			return
		var c := Vector2(a.p) + Vector2(0, -28)
		var W := 84.0 * (1.0 - 0.4 * post)
		var nz: PackedFloat32Array = a.nz
		var O := PackedVector2Array()
		var I := PackedVector2Array()
		var D := PackedVector2Array()
		var us := PackedFloat32Array()
		for i in WAVE_SEG + 1:
			var u := float(i) / WAVE_SEG                    # 0 tail .. 1 head
			var ang := aw + span * (1.0 - u)
			var dv := Vector2.from_angle(ang)
			var th := pow(u, 0.7) * (1.0 - pow(maxf(u - 0.93, 0.0) * 14.0, 2.0) * 0.8)
			var saw := 1.0 + (0.22 if i % 2 == 0 else -0.12) + 0.1 * nz[i]
			var ro := R + 4.0 * nz[i]
			var ri := ro - W * maxf(th, 0.02) * saw
			O.append(c + dv * ro)
			I.append(c + dv * ri)
			D.append(c + dv * (ri - 9.0 * th))
			us.append(u)
		if which == 0:
			var CO := PackedColorArray()
			var CI := PackedColorArray()
			var CD := PackedColorArray()
			var CK := PackedColorArray()
			for i in us.size():
				var al := fa * (0.25 + 0.75 * us[i])
				CO.append(Color(BODY, 0.95 * al))
				CI.append(Color(BODY_DK, 0.9 * al))
				CD.append(Color(BLOOD_DK, 0.92 * al))
				CK.append(Color(BLOOD_BK, 0.85 * al))
			HackanFx.strip2(n, O, I, CO, CI)
			HackanFx.strip2(n, I, D, CD, CK)
		else:
			var ri0 := float(a.inner)
			var H := PackedVector2Array()
			var CH := PackedColorArray()
			var CH2 := PackedColorArray()
			var G := PackedVector2Array()
			var CG := PackedColorArray()
			var CG2 := PackedColorArray()
			var hot := clampf((R - ri0) / maxf(float(a.r) - ri0, 1.0), 0.0, 1.0)   # hotter once the edge is in the outer band
			for i in us.size():
				var dv2 := (I[i] - O[i]).limit_length(4.0)
				H.append(O[i] + dv2)
				var al2 := fa * clampf(us[i] * 1.6 - 0.4, 0.0, 1.0)
				CH.append(Color(CORE, 0.95 * al2))
				CH2.append(Color(HOT, 0.2 * al2))
				G.append(O[i].lerp(I[i], 0.45))
				CG.append(Color(CRIMSON, (0.3 + 0.35 * hot) * al2))
				CG2.append(Color(CRIMSON, 0.0))
			HackanFx.strip2(n, O, G, CG, CG2)
			HackanFx.strip2(n, O, H, CH, CH2)
			# speed lines inside the band
			for k in 3:
				var fr := 0.3 + 0.22 * k
				var sp := span * (0.55 - 0.13 * k)
				var L := PackedVector2Array()
				for j in 7:
					var ang2 := aw + sp * (float(j) / 6.0) + 0.04
					L.append(c + Vector2.from_angle(ang2) * (R - W * fr))
				n.draw_polyline(L, Color(HOT.lerp(CRIMSON, 0.5), 0.55 * fa), 1.2)
			if head < 1.0:
				var tip := c + Vector2.from_angle(aw) * (R - W * 0.3)
				n.draw_texture_rect(tex, Rect2(tip - Vector2(50, 50), Vector2(100, 100)), false, Color(CRIMSON, 0.8))
				n.draw_texture_rect(tex, Rect2(tip - Vector2(20, 20), Vector2(40, 40)), false, Color(HOT, 0.9))

	## Q's X (review P1-V7): two long thin CUTS (~64 world units each, 45 ms apart) that cross off-centre, each a hard
	## near-black lens with a crimson body (which 0) and a 1.5-2 px white-hot core (which 1). No star/flare glint.
	func _draw_x(n: CanvasItem, a: Dictionary, which: int) -> void:
		var p2: Vector2 = a.p
		var L := 32.0 * (1.3 if bool(a.crit) else 1.0)
		var t2 := float(a.t)
		var hold := clampf((t2 - 0.12) / (float(a.dur) - 0.12), 0.0, 1.0)
		var al := 1.0 - hold * hold
		for si in 2:
			var tt := t2 - 0.045 * si
			if tt <= 0.0:
				continue
			var g := clampf(tt / 0.05, 0.0, 1.0)
			var sg := 1.0 if si == 0 else -1.0
			var dir := Vector2.from_angle(float(a.rot) + sg * 0.62)
			var off := dir.orthogonal() * 5.0 * sg + dir * 6.0 * sg
			var s0 := p2 + off - dir * L
			var s1 := s0 + dir * 2.0 * L * g
			if which == 0:
				HackanFx.lens(n, s0, s1, 9.0, Color(BLOOD_BK, 0.95 * al), Color(BLOOD_BK, 0.6 * al))
				HackanFx.lens(n, s0 + dir * 3.0, s1 - dir * 3.0, 5.5, Color(BODY, 0.98 * al), Color(BODY_DK, 0.8 * al))
			else:
				HackanFx.lens(n, s0 + dir * 5.0, s1 - dir * 5.0, 2.0, Color(CORE, al), Color(HOT, 0.3 * al))
		if which == 1 and t2 < 0.1:
			n.draw_texture_rect(tex, Rect2(p2 - Vector2(26, 26), Vector2(52, 52)), false, Color(CRIMSON, 0.6 * (1.0 - t2 / 0.1)))

	func _fissure_open(t: float, life_s: float) -> float:
		var o := clampf(t / 0.14, 0.0, 1.0)
		var close := clampf((t - (life_s - 1.0)) / 1.0, 0.0, 1.0)
		return o * (1.0 - close * close * (3.0 - 2.0 * close))

	# ----------------------------------------------------------------- draw ---
	## Ground layer (under the units): splats, pools, prints, grooves, the fissure, cracks, the Q areas, R rings.
	func _draw_ground(n: Node2D) -> void:
		var t0 := Time.get_ticks_usec()
		for dc in decals:
			var dt := float(dc.t)
			var lf := float(dc.life)
			match str(dc.kind):
				"splat":
					var fa := 1.0 - clampf((dt - lf * 0.85) / (lf * 0.15), 0.0, 1.0)
					var p: Vector2 = dc.p
					var gr := 0.55 + 0.45 * clampf(dt / 0.08, 0.0, 1.0)
					var dry := clampf(dt / (lf * 0.45), 0.0, 1.0)
					var r := float(dc.r) * 2.6 * gr
					var tx: Texture2D = splats[int(dc.v)]
					# coloured texture (dark core, wet rim, speck): fresh = as painted, drying = darker, never paler
					var gm := 1.0 - 0.75 * dry
					n.draw_texture_rect(tx, Rect2(p.x - r * 0.5 * float(dc.fx), p.y - r * 0.5, r * float(dc.fx), r), false, Color(gm, gm, gm, fa))
				"pool":
					var fa2 := 1.0 - clampf((dt - lf * 0.7) / (lf * 0.3), 0.0, 1.0)
					var g2 := clampf(dt / float(dc.grow), 0.0, 1.0)
					g2 = 1.0 - pow(1.0 - g2, 2.0)
					var p2: Vector2 = dc.p
					var sp2 := PackedVector2Array()
					for v in (dc.pts as PackedVector2Array):
						sp2.append(p2 + v * g2)
					var wet := 1.0 - clampf(dt / (lf * 0.7), 0.0, 1.0)
					HackanFx.fan(n, p2, sp2, Color(SPLAT_CORE.darkened(0.25 * (1.0 - wet)), fa2), Color(SPLAT_CORE, fa2))
					sp2.append(sp2[0])
					n.draw_polyline(sp2, Color(CRIMSON.lerp(SPLAT_CORE, clampf((1.0 - wet) * 2.5, 0.0, 1.0)), fa2), 1.6)
					n.draw_circle(p2 + Vector2(-float(dc.r) * 0.3 * g2, -float(dc.r) * 0.14 * g2), maxf(float(dc.r) * 0.06 * g2, 1.5), Color(HOT, 0.8 * wet * fa2))
				"print":
					var fa3 := (1.0 - clampf((dt - lf * 0.5) / (lf * 0.5), 0.0, 1.0)) * float(dc.a)
					var d: Vector2 = dc.dir
					var p3: Vector2 = dc.p
					var s := 1.25 if bool(dc.big) else 1.0
					var dd := Vector2(d.x, d.y * SQ)
					var sole := p3 + dd * 4.0 * s
					var heel := p3 - dd * 6.0 * s
					var rimc := Color(CRIMSON.lerp(SPLAT_CORE, clampf(dt / (lf * 0.25), 0.0, 1.0)), fa3)
					n.draw_circle(sole + dd * 2.0 * s, 8.0 * s, rimc)
					n.draw_circle(heel, 5.6 * s, rimc)
					n.draw_circle(sole + dd * 2.0 * s, 6.8 * s, Color(SPLAT_CORE, fa3))
					n.draw_circle(heel, 4.4 * s, Color(SPLAT_CORE, fa3))
				"groove":
					var k := clampf(dt / lf, 0.0, 1.0)
					var fa4 := 1.0 - clampf((dt - lf * 0.6) / (lf * 0.4), 0.0, 1.0)
					n.draw_line(dc.a, dc.b, Color(0.07, 0.03, 0.03, 0.75 * fa4), 4.0)
					n.draw_line(dc.a, dc.b, Color(BLOOD.lerp(BLOOD_DK, k), 0.9 * fa4), 1.8)
				"fissure":
					_draw_fissure_ground(n, dc)
				"rcrack":
					var k5 := clampf(dt / lf, 0.0, 1.0)
					var grow := clampf(dt / 0.18, 0.0, 1.0)
					var fa5 := 1.0 - clampf((dt - lf * 0.6) / (lf * 0.4), 0.0, 1.0)
					for cr in dc.cr:
						var cp: PackedVector2Array = cr
						var nn5 := int(grow * (cp.size() - 1)) + 1
						if nn5 >= 2:
							var cs := cp if nn5 == cp.size() else cp.slice(0, nn5)
							n.draw_polyline(cs, Color(BLOOD_BK, 0.85 * fa5), 5.0 - 2.0 * k5)
							n.draw_polyline(cs, Color(BLOOD.lerp(BLOOD_DK, k5), 0.9 * fa5), 2.0)
		for a in anims:
			match str(a.k):
				"qc":
					_draw_q_area(n, a)
				"qs":
					var t := float(a.t)
					var head := _sweep_head(t)
					var fa := 1.0 - clampf((t - 0.17) / 0.5, 0.0, 1.0)
					var d0: Vector2 = a.dir
					var a0 := d0.angle() + PI * 0.5
					var aw := a0 - PI * head
					var R := float(a.r)
					var ri := float(a.inner)
					# the ground the wave passed over darkens a little (<= 0.18), a thin dark scar where its edge ran
					_sector(n, a.p, R * 0.5, R, aw, a0, Color(BLOOD_BK, 0.0), Color(BLOOD_BK, 0.18 * fa))
					_sector(n, a.p, R - 6.0, R, aw, a0, Color(BLOOD_DK, 0.55 * fa), Color(BLOOD_DK, 0.55 * fa))
				"r":
					var f := float(a.t) / float(a.dur)
					var c: Vector2 = a.p
					for i in 3:
						var g := clampf(f * 1.7 - i * 0.16, 0.0, 1.0)
						if g <= 0.0 or g >= 1.0:
							continue
						var rr := 40.0 + 400.0 * (1.0 - pow(1.0 - g, 2.4))
						var wd := (26.0 if i == 0 else 12.0) * (1.0 - g) + 2.0
						HackanFx.ring(n, c, maxf(rr - wd, 0.0), rr, Color(BLOOD_DK, 0.0), Color(BLOOD_BK if i > 0 else BLOOD, 0.75 * (1.0 - g)), 0.0, TAU, 64, SQ)
					HackanFx.ring(n, c, 0.0, 150.0 * minf(f * 5.0, 1.0), Color(BLOOD_DK, 0.4 * (1.0 - f)), Color(BLOOD_DK, 0.0), 0.0, TAU, 40, SQ)
		# mist that belongs behind him (R burst and pillar): drawn under every unit
		for q in _backs:
			var kb: String = q.k
			if kb == "mist" or kb == "smoke":
				var fb := float(q.t) / float(q.life)
				var pb: Vector2 = Vector2(q.p) + Vector2(0, -float(q.z))
				var sb := float(q.s) * (0.7 + 0.9 * fb)
				var colb: Color = q.col
				var txb: Texture2D = puff if int(q.get("tx", 0)) == 0 else puff2
				n.draw_texture_rect(txb, Rect2(pb - Vector2(sb, sb), Vector2(sb, sb) * 2.0), false, Color(colb, 0.55 * (1.0 - fb) * minf(float(q.t) * 8.0, 1.0)))
		# auras under him and the plates behind him
		for id in hk.keys():
			var st: Dictionary = states.get(id, {})
			var u := HackanFx.unit(id)
			if u == null or u.dead or not u.visible:
				continue
			var c := u.global_position + Vector2(0, HackanFx.foot(u))
			if bool(st.get("r", false)):
				# ground aura (static shape, recorded once per radius and replayed)
				var rk := "aura%d" % int(u.radius)
				var rc = _recs.get(rk)
				if rc == null:
					rc = HackanFx.Rec.new()
					HackanFx.ring(rc, Vector2.ZERO, 0.0, u.radius * 1.4, Color(BLOOD, 0.5), Color(BLOOD_DK, 0.0), 0.0, TAU, 20, 0.45)
					HackanFx.ring(rc, Vector2.ZERO, u.radius * 1.33, u.radius * 1.43, Color(CRIMSON, 0.0), Color(CRIMSON, 0.55), 0.0, TAU, 24, 0.45)
					_recs[rk] = rc
				(rc as HackanFx.Rec).replay(n, c)
			var sh: Dictionary = hk[id].shell
			if not sh.is_empty():
				_draw_shell(n, u, sh, false, 0)
		if HackanFx.profile:
			cost_us += Time.get_ticks_usec() - t0
			prof[1] += Time.get_ticks_usec() - t0

	func _draw_fissure_ground(n: CanvasItem, dc: Dictionary) -> void:
		var dt := float(dc.t)
		var open := _fissure_open(dt, float(dc.life))
		var head := clampf(dt / 0.14, 0.0, 1.0)
		var L: PackedVector2Array = dc.L
		var R: PackedVector2Array = dc.R
		var cut := mini(maxi(int(ceil((L.size() - 1) * head)) + 1, 2), L.size())
		var d4: Vector2 = dc.dir
		var nn := d4.orthogonal()
		var mL := PackedVector2Array()
		var mR := PackedVector2Array()
		var iL := PackedVector2Array()
		var iR := PackedVector2Array()
		var lip := PackedVector2Array()
		var lipr := PackedVector2Array()
		var cb := PackedColorArray()
		var cr := PackedColorArray()
		var cl := PackedColorArray()
		for i in cut:
			var mid := (L[i] + R[i]) * 0.5
			var lo := mid.lerp(L[i], open)
			var ro := mid.lerp(R[i], open)
			mL.append(lo)
			mR.append(ro)
			iL.append(mid.lerp(L[i], open * 0.42))
			iR.append(mid.lerp(R[i], open * 0.42))
			lip.append(lo + nn * 9.0 * open)
			lipr.append(ro - nn * 9.0 * open)
			cb.append(Color(BLOOD_BK, 0.92))
			cr.append(Color(BLOOD, 0.95))
			cl.append(Color(0.05, 0.02, 0.02, 0.45 * open))
		# scorched lip + dark gash + the blood inside (the glow canvas lights it)
		HackanFx.strip2(n, lip, lipr, cl, cl)
		HackanFx.strip2(n, mL, mR, cb, cb)
		HackanFx.strip2(n, iL, iR, cr, cr)
		for bp in dc.br:
			var bpp: PackedVector2Array = bp
			var nb := int(clampf(dt / 0.25, 0.0, 1.0) * (bpp.size() - 1)) + 1
			if nb >= 2 and open > 0.05:
				n.draw_polyline(bpp.slice(0, nb), Color(BLOOD_BK, 0.85 * open), 2.5)

	## A filled ring sector a0..a1 between r0 and r1 (inner colour -> outer colour), one command.
	func _sector(n: CanvasItem, c: Vector2, r0: float, r1: float, a0: float, a1: float, ci: Color, co: Color) -> void:
		if absf(a1 - a0) < 0.01 or r1 <= r0:
			return
		var seg := clampi(int(absf(a1 - a0) * 9.0), 4, 30)
		HackanFx.ring(n, c, r0, r1, ci, co, a0, a1, seg)

	## The Q wind-up area. His team: the half circle and the sweet-spot band 280-560 (where the extra attacks land),
	## both filling with the charge. Enemies: the standard warning (outline + faint fill), no sweet spot.
	func _draw_q_area(n: CanvasItem, a: Dictionary) -> void:
		var u := HackanFx.unit(a.get("u"))
		if u == null or u.dead:
			return
		var c := u.global_position
		var dir: Vector2 = a.dir
		var f := clampf(float(a.t) / float(a.dur), 0.0, 1.0)
		var r := float(a.r)
		var ri := float(a.inner)
		var a0 := dir.angle() - PI * 0.5
		var a1 := dir.angle() + PI * 0.5
		var mine := world == null or world.local_team == int(a.team) or world.local_team > 1
		var edge := CRIMSON if mine else WARN
		if mine:
			_sector(n, c, 0.0, ri, a0, a1, Color(BLOOD_DK, 0.05), Color(BLOOD_DK, 0.16))
			# the sweet-spot band stays a FAINT crimson arc (PLAN 5): lit edges carry the read, not a red fill
			_sector(n, c, ri, r, a0, a1, Color(CRIMSON, 0.05 + 0.07 * f), Color(CRIMSON, 0.09 + 0.10 * f))
			_sector(n, c, ri, ri + (r - ri) * f, a0, a1, Color(CRIMSON, 0.0), Color(CRIMSON, 0.08))
			HackanFx.ring(n, c, ri - 1.0, ri + 1.0, Color(HOT, 0.4), Color(HOT, 0.4), a0, a1, 28)
		else:
			_sector(n, c, 0.0, r, a0, a1, Color(WARN, 0.06), Color(WARN, 0.12))
			_sector(n, c, 0.0, r * f, a0, a1, Color(WARN, 0.0), Color(WARN, 0.10))
		HackanFx.ring(n, c, r - 3.0, r, Color(edge, 0.85), Color(edge, 0.85), a0, a1, 32)
		n.draw_line(c + Vector2.from_angle(a0) * 24.0, c + Vector2.from_angle(a0) * r, Color(edge, 0.5), 2.0)
		n.draw_line(c + Vector2.from_angle(a1) * 24.0, c + Vector2.from_angle(a1) * r, Color(edge, 0.5), 2.0)

	## Body layer (normal blend, above the units): droplets, mist, ash, chips, plates and the dark parts of slashes.
	func _draw() -> void:
		var t0 := Time.get_ticks_usec()
		for q in parts:
			var k: String = q.k
			var f := float(q.t) / float(q.life)
			var p: Vector2 = Vector2(q.p) + Vector2(0, -float(q.z))
			match k:
				"drop":
					var v: Vector2 = Vector2(q.v) + Vector2(0, -float(q.vz))
					var s := float(q.s)
					var col: Color = q.col
					var tail := v * 0.02
					if tail.length() > s * 3.5:
						tail = tail.normalized() * s * 3.5
					if tail.length() > s * 0.8:
						draw_line(p - tail, p, col, s * 1.3)
					else:
						draw_circle(p, s * 0.7, col)
					if s > 3.2:
						draw_circle(p - Vector2(s * 0.24, s * 0.24), s * 0.24, Color(1.0, 0.55, 0.55, 0.4))
				"mist", "smoke":
					if q.get("back", false):
						continue
					var s2 := float(q.s) * (0.7 + 0.9 * f)
					var col2: Color = q.col
					var al := (0.5 if k == "mist" else 0.42) * (1.0 - f) * minf(float(q.t) * 8.0, 1.0)
					var tx: Texture2D = puff if int(q.get("tx", 0)) == 0 else puff2
					draw_texture_rect(tx, Rect2(p - Vector2(s2, s2), Vector2(s2, s2) * 2.0), false, Color(col2, al))
				"ash":
					var s3 := float(q.s)
					var dv := Vector2.from_angle(float(q.get("rot", 0.0))) * s3
					draw_line(p - dv, p + dv, Color(ASH, 0.85 * (1.0 - f)), s3 * 0.8)
				"chip":
					var s4 := float(q.s)
					var r2 := float(q.get("rot", 0.0))
					var col4: Color = q.col
					var pts := PackedVector2Array([p + Vector2.from_angle(r2) * s4, p + Vector2.from_angle(r2 + 2.2) * s4 * 0.8, p + Vector2.from_angle(r2 + 4.0) * s4 * 0.9])
					draw_colored_polygon(pts, Color(col4, 1.0 - maxf(f - 0.7, 0.0) / 0.3))
				"mote":
					# leech streak body (review P2): opaque dark crimson in normal blend, the hot head is in the glow layer
					var trm: Array = q.trail
					if trm.size() >= 2:
						var ptm := PackedVector2Array()
						for tp in trm:
							ptm.append(tp)
						ptm.append(p)
						draw_polyline(ptm, Color(BODY_DK, 0.85), float(q.s) * 0.9)
				"frag":
					var s5 := float(q.s)
					var r3 := float(q.get("rot", 0.0))
					var col5: Color = q.col
					var al5 := 1.0 - maxf(f - 0.6, 0.0) / 0.4
					var pts2 := PackedVector2Array([p + Vector2.from_angle(r3) * s5 * 1.4, p + Vector2.from_angle(r3 + 2.4) * s5 * 0.7, p + Vector2.from_angle(r3 + 3.6) * s5 * 0.8])
					draw_colored_polygon(pts2, Color(col5, al5))
					draw_line(pts2[0], pts2[1], Color(EDGE, 0.8 * al5), 1.0)
		for a in anims:
			match str(a.k):
				"swing":
					_draw_swing(self, a, 0)
				"qs":
					_draw_wave(self, a, 0)
				"x":
					_draw_x(self, a, 0)
				"chop":
					var u := HackanFx.unit(a.get("u"))
					if u != null:
						var f3 := float(a.t) / float(a.dur)
						var fa3 := Vector2(a.dir).angle()
						var top := u.global_position + HackanFx.ground_off(fa3, 10.0, 6.0, 250.0)
						var bot := u.global_position + Vector2(0, HackanFx.foot(u)) + HackanFx.ground_off(fa3, 70.0, 0.0, 0.0)
						var cl := HackanFx.chop_line(u)
						if not cl.is_empty():
							top = u.global_position + Vector2(cl[0])
							bot = u.global_position + Vector2(cl[1])
						var g3 := clampf(f3 / 0.3, 0.0, 1.0)
						HackanFx.lens(self, top, top.lerp(bot, g3), 34.0, Color(BLOOD_BK, 0.6 * (1.0 - f3)), Color(BLOOD_BK, 0.0))
						HackanFx.lens(self, top, top.lerp(bot, g3), 22.0, Color(CRIMSON, 0.85 * (1.0 - f3)), Color(CRIMSON, 0.0))
		for id in hk.keys():
			var u := HackanFx.unit(id)
			if u == null or u.dead or not u.visible:
				continue
			var sh: Dictionary = hk[id].shell
			if not sh.is_empty():
				_draw_shell(self, u, sh, true, 0)
		if HackanFx.profile:
			cost_us += Time.get_ticks_usec() - t0
			prof[2] += Time.get_ticks_usec() - t0

	## Glow layer (additive): slash cores, sparks, motes, embers, flames, eyes, blade cracks, flashes.
	func _draw_glow(n: Node2D) -> void:
		var t0 := Time.get_ticks_usec()
		for q in parts:
			var k: String = q.k
			var f := float(q.t) / float(q.life)
			var p: Vector2 = Vector2(q.p) + Vector2(0, -float(q.z))
			var col: Color = q.col
			match k:
				"spark":
					var v: Vector2 = Vector2(q.v) + Vector2(0, -float(q.vz))
					var tail := v * 0.03
					n.draw_line(p - tail, p, Color(col, 1.0 - f), float(q.s))
				"mote":
					var tr: Array = q.trail
					var s := float(q.s)
					if tr.size() >= 2:
						var pts := PackedVector2Array()
						for tp in tr:
							pts.append(tp)
						pts.append(p)
						# only the last stretch glows (a hot head on a dark crimson streak drawn in the body layer)
						var hp0: Vector2 = pts[pts.size() - 2].lerp(p, 0.4)
						n.draw_line(hp0, p, Color(col, 0.55), s * 0.8)
					n.draw_texture_rect(tex, Rect2(p - Vector2(s, s) * 2.6, Vector2(s, s) * 5.2), false, Color(col, 0.65))
					n.draw_circle(p, s * 0.55, Color(CORE if bool(q.get("rage", false)) else HOT, 0.85))
				"ember":
					var s2 := float(q.s) * (1.0 - f * 0.5)
					var c2 := col.lerp(BLOOD, f)
					n.draw_texture_rect(tex, Rect2(p - Vector2(s2, s2) * 2.2, Vector2(s2, s2) * 4.4), false, Color(c2, 0.8 * (1.0 - f)))
				"flame":
					if q.get("back", false):
						continue
					var s3 := float(q.s) * (1.0 - 0.4 * f)
					var c3 := CRIMSON.lerp(BLOOD, f).lerp(GCORE, maxf(0.0, 0.25 - f) * 1.6)
					n.draw_texture_rect(flame, Rect2(p - Vector2(s3 * 0.8, s3 * 2.6), Vector2(s3 * 1.6, s3 * 3.2)), false,
						Color(c3, 0.95 * (1.0 - f * f) * minf(float(q.t) * 10.0, 1.0)))
				"glint":
					var s4 := float(q.s) * (1.0 + 0.4 * f)
					n.draw_texture_rect(flare, Rect2(p - Vector2(s4, s4), Vector2(s4, s4) * 2.0), false, Color(col, 1.0 - f))
		# per Hackan: eyes, blade cracks, R aura light, W shell edges
		for id in hk.keys():
			var s: Dictionary = hk[id]
			var st: Dictionary = states.get(id, {})
			var u := HackanFx.unit(id)
			if u == null or not u.visible:
				continue
			var c := u.global_position
			var rage := bool(st.get("r", false))
			var pose := _pose(u)
			if u.dead:
				var dr := float(s.drain) / 1.6
				if dr > 0.0:
					_blade_glow(n, c + HackanFx.socket(u, "blade_base"), c + HackanFx.socket(u, "blade_tip"), 0.8 * dr)
				continue
			_blade_glow(n, c + HackanFx.socket(u, "blade_base", pose), c + HackanFx.socket(u, "blade_tip", pose), float(s.glow))
			# the eye slits (seen when he faces the camera half-way or more)
			var face := sin(u.face_angle)
			var e3 := HackanFx.socket3(u, "eyes")
			var h3 := HackanFx.socket3(u, "head")
			if e3 != Vector3.INF and h3 != Vector3.INF:
				# real sockets: the slits face the camera when the eye point is in front of the helm centre
				face = clampf((e3.z - h3.z) / 16.0, -1.0, 1.0)
			if face > -0.35:
				var eyes := c + HackanFx.socket(u, "eyes", pose)
				var fl := float(s.flare)
				var vis := clampf((face + 0.35) / 0.5, 0.0, 1.0)
				var miss := 1.0 - clampf(u.hp / maxf(float(u.stats.max_hp), 1.0), 0.0, 1.0)
				var e := (0.45 + 0.55 * miss + fl * 1.4) * vis
				var ec := CRIMSON.lerp(GCORE, clampf(fl * 2.0, 0.0, 1.0))
				if rage:
					e = 1.4 * vis
					ec = CORE
				var sx := 3.4 + 1.6 * absf(sin(u.face_angle))
				var sz := 9.0 + 8.0 * clampf(e - 0.8, 0.0, 1.0)
				n.draw_texture_rect(tex, Rect2(eyes - Vector2(sz, sz * 0.6), Vector2(sz * 2.0, sz * 1.2)), false, Color(RIM, 0.55 * minf(e, 1.0)))
				for sgn in [-1.0, 1.0]:
					var ep := eyes + Vector2(sgn * sx, 0)
					var hl := 3.2 if rage else 2.2
					n.draw_line(ep - Vector2(hl, 0), ep + Vector2(hl, 0), Color(ec, minf(e, 1.0)), 2.2 if rage else 1.8)
				if rage or fl > 0.2:
					var fs := 18.0 * (1.0 if rage else fl)
					n.draw_texture_rect(flare, Rect2(eyes - Vector2(fs, fs * 0.5), Vector2(fs * 2.0, fs)), false,
						Color(CORE if rage else HOT, (0.5 + 0.2 * sin(life * 20.0)) * vis))
			var sh: Dictionary = s.shell
			if not sh.is_empty():
				_draw_shell(n, u, sh, true, 1)
		for dc in decals:
			var dt := float(dc.t)
			match str(dc.kind):
				"groove":
					var k2 := clampf(dt / 0.9, 0.0, 1.0)
					if k2 < 1.0:
						n.draw_line(dc.a, dc.b, Color(HOT.lerp(CRIMSON, k2), 0.9 * (1.0 - k2)), 1.6)
				"fissure":
					_draw_fissure_glow(n, dc)
		for a in anims:
			_draw_anim_glow(n, a)
		if HackanFx.profile:
			cost_us += Time.get_ticks_usec() - t0
			prof[3] += Time.get_ticks_usec() - t0

	## Back-glow layer (additive, UNDER the units): everything that lights the space around him in R/W. Drawn behind his
	## sprite, so it rims his silhouette and never washes his iron pink (review P0-V1/V2).
	func _draw_back(n: Node2D) -> void:
		var t0 := Time.get_ticks_usec()
		# R crack light: on the ground UNDER the units (on the final sheets the plant point is right at his feet, so a
		# glow-layer crack would run across his cloak in the back rows)
		for dc in decals:
			if str(dc.kind) != "rcrack":
				continue
			var dt := float(dc.t)
			var k5 := clampf(dt / 1.6, 0.0, 1.0)
			var grow := clampf(dt / 0.18, 0.0, 1.0)
			if k5 < 1.0:
				for cr in dc.cr:
					var cp: PackedVector2Array = cr
					var nn := int(grow * (cp.size() - 1)) + 1
					if nn >= 2:
						n.draw_polyline(cp if nn == cp.size() else cp.slice(0, nn), Color(CRIMSON.lerp(HOT, 1.0 - k5), 0.85 * (1.0 - k5)), 1.6)
		for q in _backs:
			if str(q.k) != "flame":
				continue
			var f := float(q.t) / float(q.life)
			var p: Vector2 = Vector2(q.p) + Vector2(0, -float(q.z))
			var s3 := float(q.s) * (1.0 - 0.4 * f)
			var c3 := CRIMSON.lerp(BLOOD, f).lerp(GCORE, maxf(0.0, 0.25 - f) * 1.6)
			n.draw_texture_rect(flame, Rect2(p - Vector2(s3 * 0.8, s3 * 2.6), Vector2(s3 * 1.6, s3 * 3.2)), false,
				Color(c3, 0.95 * (1.0 - f * f) * minf(float(q.t) * 10.0, 1.0)))
		for id in hk.keys():
			var st: Dictionary = states.get(id, {})
			var u := HackanFx.unit(id)
			if u == null or u.dead or not u.visible:
				continue
			var c := u.global_position
			if bool(st.get("r", false)):
				# no soft halo box around him (it read as a blur): only a tight heat bloom behind the helm
				var pulse := 0.6 + 0.4 * sin(life * 8.0)
				var hd := c + HackanFx.socket(u, "head")
				n.draw_texture_rect(tex, Rect2(hd - Vector2(34, 40), Vector2(68, 64)), false, Color(CRIMSON, 0.35 * pulse))
			var sh: Dictionary = hk[id].shell
			if not sh.is_empty():
				var fr := float(sh.get("frac", 1.0))
				# only a flash behind him when the shell is hit (no standing halo: it read as a blur around the sprite)
				var fls := float(sh.get("flash", 0.0))
				if fls > 0.0:
					n.draw_texture_rect(tex, Rect2(c + Vector2(-60, -150), Vector2(120, 160)), false, Color(CRIMSON, 0.5 * fls * fr))
		for a in anims:
			var t := float(a.t)
			var f := t / float(a.dur)
			match str(a.k):
				"r":
					var c4: Vector2 = a.c
					var u := HackanFx.unit(a.get("u"))
					if u != null:
						c4 = u.global_position
					var g5 := minf(f * 5.0, 1.0)
					var fade := 1.0 - f
					# the light pillar rises from ABOVE his helm (where it crosses him it is no wider than the helm), plus a
					# short ground flash behind his feet; nothing soft over his body (review P0-V1)
					var hy := HackanFx.socket(u, "head").y if u != null else -130.0
					var top := c4 + Vector2(0, hy - 10.0)
					n.draw_texture_rect(tex, Rect2(top + Vector2(-46, -420 * g5), Vector2(92, 420 * g5 + 20)), false, Color(CRIMSON, 0.75 * fade))
					n.draw_texture_rect(tex, Rect2(top + Vector2(-12, -400 * g5), Vector2(24, 400 * g5 + 10)), false, Color(HOT, 0.55 * fade))
					var ft := c4 + Vector2(0, HackanFx.foot(u))
					var fl2 := clampf(1.0 - float(a.t) / 0.15, 0.0, 1.0)
					n.draw_texture_rect(tex, Rect2(ft - Vector2(150, 60), Vector2(300, 120)), false, Color(CRIMSON, 0.5 * fl2))
				"wcast":
					var u := HackanFx.unit(a.get("u"))
					if u != null:
						var ch := u.global_position + HackanFx.socket(u, "chest")
						n.draw_texture_rect(tex, Rect2(ch - Vector2(90, 100), Vector2(180, 180)), false, Color(CRIMSON, 0.5 * (1.0 - f)))
				"w_pulse":
					var u := HackanFx.unit(a.get("u"))
					if u != null:
						var c5 := u.global_position + HackanFx.socket(u, "chest")
						n.draw_texture_rect(tex, Rect2(c5 - Vector2(55, 55), Vector2(110, 110)), false, Color(CRIMSON, 0.45 * (1.0 - f)))
				"shatter":
					var p5: Vector2 = a.p
					n.draw_texture_rect(tex, Rect2(p5 - Vector2(90, 90), Vector2(180, 180)), false, Color(CRIMSON, 0.6 * (1.0 - f)))
				"gutter":
					var u := HackanFx.unit(a.get("u"))
					if u != null:
						var hd := u.global_position + HackanFx.socket(u, "head")
						n.draw_texture_rect(tex, Rect2(hd - Vector2(60, 50), Vector2(120, 120)), false, Color(CRIMSON, 0.45 * (1.0 - f)))
		if HackanFx.profile:
			cost_us += Time.get_ticks_usec() - t0
			prof[1] += Time.get_ticks_usec() - t0

	func _draw_fissure_glow(n: CanvasItem, dc: Dictionary) -> void:
		var dt := float(dc.t)
		var open := _fissure_open(dt, float(dc.life))
		var head := clampf(dt / 0.14, 0.0, 1.0)
		var L: PackedVector2Array = dc.L
		var R: PackedVector2Array = dc.R
		var cut := mini(maxi(int(ceil((L.size() - 1) * head)) + 1, 2), L.size())
		var flick := 0.85 + 0.15 * sin(life * 17.0 + dt * 5.0)
		var fresh := 1.0 - clampf((dt - 0.15) / 0.6, 0.0, 1.0)
		var mid := PackedVector2Array()
		var iL := PackedVector2Array()
		var iR := PackedVector2Array()
		var c0 := PackedColorArray()
		var gC := PackedColorArray()
		for i in cut:
			var m := (L[i] + R[i]) * 0.5
			mid.append(m)
			iL.append(m.lerp(L[i], open * 0.32))
			iR.append(m.lerp(R[i], open * 0.32))
			c0.append(Color(CRIMSON, 0.0))
			gC.append(Color(CRIMSON, 0.75 * open * flick))
		# soft crimson light in the gash, a hot core line while fresh
		HackanFx.strip2(n, iL, mid, c0, gC)
		HackanFx.strip2(n, mid, iR, gC, c0)
		if mid.size() >= 2:
			n.draw_polyline(mid, Color(HOT.lerp(CORE, fresh), (0.35 + 0.6 * fresh) * open), 1.5 + 2.0 * fresh)
		if head < 1.0:
			var hp: Vector2 = mid[mid.size() - 1]
			n.draw_texture_rect(tex, Rect2(hp - Vector2(60, 60), Vector2(120, 120)), false, Color(HOT, 0.9))

	func _draw_anim_glow(n: CanvasItem, a: Dictionary) -> void:
		var t := float(a.t)
		var f := t / float(a.dur)
		match str(a.k):
			"swing":
				_draw_swing(n, a, 1)
			"w_pulse":
				var u := HackanFx.unit(a.get("u"))
				if u == null:
					return
				var c5 := u.global_position + HackanFx.socket(u, "chest")
				var rr := 30.0 + 50.0 * f
				HackanFx.crescent(n, c5, rr, -PI, PI, 4.0 * (1.0 - f) + 1.0, Color(CRIMSON, 0.8 * (1.0 - f)), Color(CRIMSON, 0.0), 40, SQ)
			"hitflash":
				var p: Vector2 = a.p
				# a crisp cut across the victim (perpendicular to the spray), not a star glint or a white wash
				var sz := 26.0 if not bool(a.rage) else 34.0
				var cd := Vector2(a.dir).orthogonal().rotated(0.35)
				var g7 := clampf(t / 0.04, 0.0, 1.0)
				n.draw_texture_rect(tex, Rect2(p - Vector2(sz, sz * 0.7), Vector2(sz * 2.0, sz * 1.4)), false, Color(CRIMSON, 0.45 * (1.0 - f)))
				HackanFx.lens(n, p - cd * sz * 1.2, p - cd * sz * 1.2 + cd * sz * 2.4 * g7, 2.4, Color(CORE, 1.0 - f), Color(HOT, 0.2 * (1.0 - f)))
			"absorb":
				var u := HackanFx.unit(a.get("u"))
				if u != null:
					var p2 := u.global_position + HackanFx.socket(u, "chest")
					var s2 := 14.0 * (1.0 + f) * (1.3 if bool(a.rage) else 1.0)
					n.draw_texture_rect(tex, Rect2(p2 - Vector2(s2, s2), Vector2(s2, s2) * 2.0), false, Color(CRIMSON, 0.4 * (1.0 - f)))
			"ready":
				var u := HackanFx.unit(a.get("u"))
				if u != null:
					var p3 := u.global_position + HackanFx.socket(u, "blade_mid", "q")
					var s3 := 34.0 * (0.6 + 0.8 * sin(PI * minf(f * 1.3, 1.0)))
					n.draw_texture_rect(flare, Rect2(p3 - Vector2(s3, s3), Vector2(s3, s3) * 2.0), false, Color(CORE, 1.0 - f))
					n.draw_texture_rect(tex, Rect2(p3 - Vector2(s3, s3), Vector2(s3, s3) * 2.0), false, Color(CRIMSON, 0.7 * (1.0 - f)))
			"qc":
				var u := HackanFx.unit(a.get("u"))
				if u == null or u.dead:
					return
				var bm := u.global_position + HackanFx.socket(u, "blade_mid", "q")
				var s4 := 14.0 + 20.0 * f + 3.0 * sin(life * 28.0)
				n.draw_texture_rect(tex, Rect2(bm - Vector2(s4, s4), Vector2(s4, s4) * 2.0), false, Color(CRIMSON, 0.4 + 0.4 * f))
			"qs":
				_draw_wave(n, a, 1)
			"x":
				_draw_x(n, a, 1)
			"wcast":
				var u := HackanFx.unit(a.get("u"))
				if u == null:
					return
				var ch := u.global_position + HackanFx.socket(u, "chest")
				var hand := u.global_position + HackanFx.socket(u, "hand_L")
				n.draw_texture_rect(tex, Rect2(hand - Vector2(18, 18), Vector2(36, 36)), false, Color(CRIMSON, 0.7 * (1.0 - f)))
			"ec":
				var u := HackanFx.unit(a.get("u"))
				if u == null or u.dead:
					return
				var top := u.global_position + HackanFx.socket(u, "blade_tip", "e")
				var base := u.global_position + HackanFx.socket(u, "blade_base", "e")
				_blade_glow(n, base, top, 0.6 + 0.6 * f)
				var s6 := 16.0 + 36.0 * f
				n.draw_texture_rect(tex, Rect2(top - Vector2(s6, s6), Vector2(s6, s6) * 2.0), false, Color(CRIMSON, 0.9))
				n.draw_texture_rect(flare, Rect2(top - Vector2(s6, s6) * 0.7, Vector2(s6, s6) * 1.4), false, Color(HOT, 0.6 + 0.4 * f))
			"chop":
				var u := HackanFx.unit(a.get("u"))
				if u != null:
					var fa2 := Vector2(a.dir).angle()
					var top2 := u.global_position + HackanFx.ground_off(fa2, 10.0, 6.0, 250.0)
					var bot := u.global_position + Vector2(0, HackanFx.foot(u)) + HackanFx.ground_off(fa2, 70.0, 0.0, 0.0)
					var cl2 := HackanFx.chop_line(u)
					if not cl2.is_empty():
						top2 = u.global_position + Vector2(cl2[0])
						bot = u.global_position + Vector2(cl2[1])
					var g3 := clampf(f / 0.3, 0.0, 1.0)
					HackanFx.lens(n, top2, top2.lerp(bot, g3), 8.0, Color(CORE, 1.0 - f), Color(HOT, 0.0))
					if f < 0.5:
						n.draw_texture_rect(tex, Rect2(bot - Vector2(70, 50), Vector2(140, 100)), false, Color(CRIMSON, 0.9 * (1.0 - f * 2.0)))
			"geyser":
				var p6: Vector2 = a.p
				var g4 := minf(f * 4.0, 1.0)
				var hh := 170.0 * g4
				n.draw_texture_rect(tex, Rect2(p6 + Vector2(-26, -hh), Vector2(52, hh + 16)), false, Color(CRIMSON, 0.7 * (1.0 - f)))
				n.draw_texture_rect(flare, Rect2(p6 - Vector2(36, 36), Vector2(72, 72)), false, Color(HOT, 0.8 * (1.0 - f)))
			"r":
				var c4: Vector2 = a.c
				var u := HackanFx.unit(a.get("u"))
				if u != null:
					c4 = u.global_position
				# only the planted-blade flash (<= 0.15 s, at the ground) is drawn over him; the pillar is in _draw_back
				var tp: Vector2 = a.p
				if t < 0.15:
					var k15 := 1.0 - t / 0.15
					n.draw_texture_rect(tex, Rect2(tp - Vector2(70, 44), Vector2(140, 88)), false, Color(CRIMSON, 0.8 * k15))
					n.draw_texture_rect(flare, Rect2(tp - Vector2(46, 30), Vector2(92, 60)), false, Color(CORE, k15))
			"regen":
				var u := HackanFx.unit(a.get("u"))
				if u != null:
					var ch2 := u.global_position + HackanFx.socket(u, "chest")
					var rr2 := 46.0 * (1.0 - f) + 6.0
					HackanFx.crescent(n, ch2, rr2, -PI, PI, 3.0, Color(CRIMSON, 0.45 * f * (1.0 - f) * 4.0), Color(CRIMSON, 0.0), 32, 0.7)

	## The blade's crimson crack light from base to tip at intensity k (0..1.4).
	func _blade_glow(n: CanvasItem, base: Vector2, tip: Vector2, k: float) -> void:
		if k <= 0.02:
			return
		var d := tip - base
		var ln := d.length()
		if ln < 4.0:
			return
		var nrm := d / ln
		var nb := 4 if lod >= 0.99 else 2
		for i in nb:
			var u := (float(i) + 0.5) / float(nb)
			var p := base + d * u
			var s := 9.0 + 5.0 * k
			n.draw_texture_rect(tex, Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(CRIMSON, 0.22 * minf(k, 1.2)))
		n.draw_line(base + nrm * 6.0, tip - nrm * 4.0, Color(RIM.lerp(GCORE, clampf(k - 0.6, 0.0, 1.0)), 0.35 * minf(k, 1.2)), 1.6)


## Records CanvasItem-style draw calls into ONE triangle array (local coordinates) so a static shape (the locked W
## shell) is built once and replayed each frame with a translation: one RenderingServer command instead of ~60.
class Rec extends RefCounted:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		var o := pts.size()
		pts.append_array(PackedVector2Array([a, b, c, d]))
		cols.append_array(PackedColorArray([ca, cb, cc, cd]))
		idx.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))

	func strip(L: PackedVector2Array, R: PackedVector2Array, CL: PackedColorArray, CR: PackedColorArray) -> void:
		for i in mini(L.size(), R.size()) - 1:
			_quad(L[i], L[i + 1], R[i + 1], R[i], CL[i], CL[i + 1], CR[i + 1], CR[i])

	func draw_line(a: Vector2, b: Vector2, col: Color, w := 1.0, _aa := false) -> void:
		var nr := (b - a).normalized().orthogonal() * w * 0.5
		_quad(a + nr, b + nr, b - nr, a - nr, col, col, col, col)

	func draw_polyline(p: PackedVector2Array, col: Color, w := 1.0, _aa := false) -> void:
		for i in p.size() - 1:
			draw_line(p[i], p[i + 1], col, w)

	func draw_rect(r: Rect2, col: Color, _filled := true) -> void:
		_quad(r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y), col, col, col, col)

	func draw_colored_polygon(poly: PackedVector2Array, col: Color) -> void:
		var o := pts.size()
		pts.append_array(poly)
		for i in poly.size():
			cols.append(col)
		for i in range(1, poly.size() - 1):
			idx.append_array(PackedInt32Array([o, o + i, o + i + 1]))

	func draw_texture_rect(_t, _r, _tile, _m = Color.WHITE) -> void:
		pass

	func replay(n: CanvasItem, at: Vector2) -> void:
		if idx.is_empty():
			return
		var ci := n.get_canvas_item()
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D(0.0, at))
		RenderingServer.canvas_item_add_triangle_array(ci, idx, pts, cols)
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)
