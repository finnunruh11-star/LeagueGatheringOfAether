class_name LillyFx
extends Node2D
## Visuals for Lilly of the Veil (characters/lilly): "the Veiled Queen of the Dead". Visual language
## (CHARS/lilly/work/PLAN.md sections 2 and 7):
##   violet necromancy = curling violet-black smoke with a hot lilac core (#B77BFF body, #F4E6FF core, #4A1A7A edge,
##                       smoke #1A0F24), thin violet rune lines and sigils, and SPECTRAL CHAINS (the Chain Veil)
##   death green       = only for the dead: rise, zombie souls, the E grave light, hands and hunt brand
##   gold              = only for cards, BloodMoney and the ally revive
## Motion is sharp and snapping (she is precise); smoke lingers. Played on every client; gameplay never reads it.
##
##   LillyFx.play(w, d)         one World.fx("lilly", d) event (payloads: CHARS/lilly/work/lead/FX_EVENTS.md)
##   LillyFx.register_looks()   projectile looks "lilly_bolt" (basic attack) and "lilly_card" (the thrown W card)
##   LillyFx.draw_kit(ch, n)    optional: LillyKit.draw can call this (or nothing): the layer already draws the
##                              card over her head and the pick UI itself (see NOTES.md, "LillyKit.draw").
##
## Hitbox shapes are drawn in true world geometry (not squashed): the Q X (4 arms `w` wide at the centre to a point
## at `len`, rotated `rot` from `dir`) with its `r` centre ring, and the E rectangle (`len` x `w`), each with a crisp
## bright edge over a dark under-stroke so enemies read the exact edge on grass and stone.
## Performance: every particle is a record in one LLayer per world (all Lillys share it), drawn by four canvas items
## (ground under the units, body, additive glow, ui), hard cap MAX_PARTS records, cosmetic debris thinned above
## SOFT_PARTS. Persistent effects (X, E line, marks, brands, chain rings, thralls, cocoons, cards) are small state
## dictionaries drawn analytically. Chains are ONE textured triangle strip each (a tiling link texture), never one
## command per link. No node per effect (one empty node per projectile).

# --- palette (PLAN.md section 2) ---
const VIO := Color(0.718, 0.482, 1.0)           # #B77BFF necromancy body
const HOT := Color(0.957, 0.902, 1.0)           # #F4E6FF hot lilac core
const DEEP := Color(0.29, 0.102, 0.478)         # #4A1A7A deep edge
const SMOKE := Color(0.102, 0.059, 0.141)       # #1A0F24 black-violet smoke
const PLUM := Color(0.227, 0.141, 0.282)        # #3A2448
const GRN := Color(0.651, 1.0, 0.431)           # #A6FF6E death green
const GRN_HOT := Color(0.91, 1.0, 0.847)        # #E8FFD8
const GRN_DEEP := Color(0.243, 0.478, 0.165)    # #3E7A2A
const GRAVE := Color(0.06, 0.09, 0.05)          # green-black grave dust
const GOLD := Color(0.878, 0.706, 0.345)        # #E0B458
const GOLD_HOT := Color(1.0, 0.925, 0.69)
const GOLD_SH := Color(0.494, 0.353, 0.133)     # #7E5A22
const BONE := Color(0.91, 0.851, 0.69)          # #E8D9B0 card gold / bone
const SILVER := Color(0.894, 0.91, 0.941)       # #E4E8F0 veil chains
const SILVER_SH := Color(0.424, 0.447, 0.51)    # #6C7282
const EMBER := Color(1.0, 0.353, 0.165)         # #FF5A2A hunting zombie eyes
const BLOOD := Color(0.62, 0.04, 0.12)
const BLOOD_HOT := Color(1.0, 0.36, 0.42)
const PLUM_BLOOD := Color(0.5, 0.05, 0.22)     # Exsanguinate: dark plum-crimson (kept away from Hackan's red)
const DIRT := Color(0.27, 0.2, 0.14)
const EARTH := Color(0.13, 0.1, 0.07)          # dark turned earth (rise mounds)
const CHAIN_C := Color(0.8, 0.74, 0.95)         # spectral silver-violet chain metal (texture has its own dark outline)
const ASH := Color(0.784, 0.8, 0.769)           # #C8CCC4 E hands: ashen bone (green/violet only as rim light)

const CHAR := "lilly"
const CARD_IDS := ["murder", "pox", "smokestax", "bloodmoney", "exsanguinate", "sawinhalf"]
## The six card identity colours (PLAN 12.8: Murder crimson-black, Pox plague green, Smokestax ash grey, BloodMoney
## gold, Exsanguinate blood red-pink, SawInHalf steel white-blue): glow, rim, trail and impact of each card.
const CARD_COL := {"murder": Color(0.86, 0.09, 0.22), "pox": Color(0.55, 0.9, 0.24),
	"smokestax": Color(0.66, 0.66, 0.7), "bloodmoney": Color(1.0, 0.78, 0.25),
	"exsanguinate": Color(1.0, 0.36, 0.52), "sawinhalf": Color(0.7, 0.85, 1.0)}
## The dark second colour of each card's rim (the "-black" of crimson-black and so on).
const CARD_DARK := {"murder": Color(0.12, 0.0, 0.03), "pox": Color(0.07, 0.14, 0.03), "smokestax": Color(0.1, 0.1, 0.12),
	"bloodmoney": Color(0.3, 0.17, 0.02), "exsanguinate": Color(0.24, 0.02, 0.08), "sawinhalf": Color(0.06, 0.1, 0.2)}
## Names under the chosen pick card (character.json "cards".name wins when it has one).
const CARD_NAME := {"murder": "Murder", "pox": "Pox", "smokestax": "Smokestax", "bloodmoney": "Blood Money",
	"exsanguinate": "Exsanguinate", "sawinhalf": "Saw in Half"}
const SQ := 0.62                # ground squash for decorative rings (never for hitbox shapes)
## The kit's champion "draw" hook returns early while this is true: LillyFx owns the floating card, hand card and pick UI.
const DRAWS_CARD_UI := true
const EYE_CORE := Color(0.93, 0.84, 1.0)        # her eye glint core (the halo is VIO)
## Cast light per clip: [colour, veil glow too]
const CAST_LIGHT := {"cast_q": [Color(0.718, 0.482, 1.0), true], "cast_e": [Color(0.718, 0.482, 1.0), false],
	"cast_r": [Color(0.718, 0.482, 1.0), true], "cast_r_recast": [Color(0.718, 0.482, 1.0), false]}
const EYES_BAKED_HUNT := false  # true only if the zombie sprites bake the red hunt eyes into run@hunt again
const SOFT_PARTS := 150         # above this, cosmetic debris spawns are thinned (see LLayer.spawn)
const MAX_PARTS := 1200         # all Lillys of a world share one layer
const TW := 0.74                # recall throne width factor (compact, review P1-9)
const MAX_RISES := 4            # full zombie rises at once; more get a light rise (review P1-5)
const LOD_KINDS := ["", "spark", "glint", "mote", "ember", "clod", "bone", "coin"]
const CARD_AR := 88.0 / 63.0    # MTG card proportions
const OVERHEAD := Vector2(46, 64)   # the held card over her head, world px (>= 44x61, MTG 63:88; small/ texture)
const PICK_SCREEN := Vector2(112, 156)   # each pick card on HER screen, screen px (>= 110x154, MTG 63:88)
const HAND_CARD := Vector2(20, 28)  # the loaded card at the card socket (stand-in only; the real sprite bakes the card)
const THROWN := Vector2(32, 45)     # the thrown card in flight

## Fallback sockets (screen px from her feet, facing right) until characters/lilly/fx/sockets.json exists.
## They match the harness stand-in (tools/lilly_fx/standin.png, make_standin.py) and the PLAN proportions.
## Poses: "" (idle/run/most clips), "cast" (right hand raised: cast_q, cast_w), "point" (right arm forward:
## attacks, card throw, cast_e, cast_r).
const FALLBACK := {
	"": {"hand_R": Vector2(23, -76), "hand_L": Vector2(-15, -74), "card": Vector2(26, -80), "head": Vector2(0, -121),
		"veil": Vector2(0, -123), "crest": Vector2(0, -150), "chest": Vector2(0, -92), "case": Vector2(-14, -66),
		"feet": Vector2.ZERO},
	"cast": {"hand_R": Vector2(24, -146), "card": Vector2(26, -152)},
	"point": {"hand_R": Vector2(44, -91), "card": Vector2(47, -95)},
}
const POSE_OF := {"cast_q": "cast", "cast_w": "cast", "cast_w_load": "cast", "attack": "point", "attack2": "point",
	"attack_card": "point", "attack_finisher": "point", "cast_e": "point", "cast_r": "point", "cast_r_recast": "point"}
## Engine clip keys -> the anim thread's clip names (sockets.json may use either).
const CLIP_ALIAS := {"attack_finisher": "attack_card", "attack#1": "attack2"}

static var _layers := {}
static var _tex := {}
static var _sockets = null
static var profile := false     # the capture harness turns on the per-section budget log
static var sub := {}            # budget log: draw time per section (harness reads it)
## Capture harness hooks (unused in the game): every event is passed to `trace`; `mouse_override` replaces the
## cursor for the pick UI (headless captures have no mouse).
static var trace := Callable()
static var mouse_override := Vector2.INF


## A LillyFx node is only a marker: one lives under World.fx_layer while a Q warning is on the ground (`k` "x_warn"),
## so scripts/selftest.gd ("Lilly X is visible before damage") can see it. It draws nothing.
var k := ""
var life := 0.0


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()


## Whether a Q warning is showing (for tests; same answer as the marker nodes).
static func has_warning(w: World) -> bool:
	var f := layer(w)
	if f == null:
		return false
	for x in f.xs:
		if float(x.hit) < 0.0:
			return true
	return false


# =================================================================== entry ===

static func register_looks() -> void:
	for n in ["glow", "flare", "smoke", "smoke2", "chain", "link", "flame", "hand0", "coin", "bone", "clod", "drop"]:
		tex(n)   # generate the runtime textures at load, not on the first cast
	Kits.add_look("lilly_bolt", func(p: Projectile) -> void: _dress(p, "bolt"))
	Kits.add_look("lilly_card", func(p: Projectile) -> void: _dress(p, "card"))


static func _dress(p: Projectile, kind: String) -> void:
	if p == null:
		return
	var n := LookBind.new()
	n.kind = kind
	p.add_child(n)


static func layer(w: World) -> LLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = LLayer.new()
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


## Optional body for LillyKit.draw (the champion "draw" hook): nothing to do, the layer draws the card over her head
## and the pick UI. Kept so the lead can switch the hook to `LillyFx.draw_kit(c, n)` or remove it.
static func draw_kit(_ch: Champion, _n: Node2D) -> void:
	pass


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


static func shown(u: Unit) -> bool:
	return u != null and not u.dead and u.is_visible_in_tree()


static func _lift(u) -> float:
	var v = u.get("lift") if u != null else null
	return float(v) if v != null else 0.0


## Chest height point of any unit (plain circles too).
static func hitpos(t: Unit) -> Vector2:
	if t == null:
		return Vector2.ZERO
	if str(t.get("char_id")) == CHAR and t is Champion:
		return t.global_position + socket(t, "chest")
	if t.sprite == null:
		return t.global_position - Vector2(0, _lift(t) + (t.radius * 0.45 if t is LillyZombie else 0.0))
	if t.sprite_info != null:
		var fy := float(t.sprite_info.offset.y) * float(t.stats.get("size", 1.0))
		var ty := t.bar_top() + 12.0
		return t.global_position + Vector2(0, lerpf(fy, ty, 0.55) - _lift(t))
	return t.global_position + Vector2(0, -minf(t.radius * 0.9 + 20.0, 80.0) - _lift(t))


## Head point (eyes) of any unit: sockets for Lilly, 86% of the sprite height, the drawn head of a stock zombie.
static func headpos(t: Unit) -> Vector2:
	if t == null:
		return Vector2.ZERO
	if str(t.get("char_id")) == CHAR and t is Champion:
		return t.global_position + socket(t, "veil")
	if t.sprite == null:
		if t is LillyZombie:
			return t.global_position + Vector2(t.facing * t.radius * 0.22, -t.radius * 1.03 - _lift(t))
		return t.global_position - Vector2(0, t.radius * 0.35 + _lift(t))
	if t.sprite_info != null:
		var fy := float(t.sprite_info.offset.y) * float(t.stats.get("size", 1.0))
		return t.global_position + Vector2(0, lerpf(fy, t.bar_top() + 12.0, 0.88) - _lift(t))
	return t.global_position - Vector2(0, t.radius + 30.0)


## The point above a unit's health bar where its sigils sit (mark, hunt brand, R diamond).
static func overhead(t: Unit) -> Vector2:
	var top := t.bar_top()
	var y := t.icon_y(top) - 26.0 if t.has_method("icon_y") else top - 30.0
	return t.global_position + Vector2(0, y - _lift(t))


## Height of a unit's body from its feet to the top of the art (for rings and cocoons that wrap it).
static func body_h(t: Unit) -> float:
	if t == null:
		return 60.0
	if t.sprite != null and t.sprite_info != null:
		var fy := float(t.sprite_info.offset.y) * float(t.stats.get("size", 1.0))
		return maxf(fy - (t.bar_top() + 12.0), 30.0)
	if t is LillyZombie:
		return t.radius * 2.2
	return t.radius * 1.6


static func feet_y(t: Unit) -> float:
	if t != null and t.sprite != null and t.sprite_info != null:
		return float(t.sprite_info.offset.y) * float(t.stats.get("size", 1.0))
	if t is LillyZombie:
		return t.radius * 1.1
	return t.radius * 0.8 if t != null else 0.0


# ================================================================= sockets ===

## A point on Lilly relative to her unit position. Reads res://characters/lilly/fx/sockets.json (G./Wynn format:
## clip -> row -> [frame -> {name: [x, y(, z)]}], feet-relative sheet px, optional "events": {name: frame}) once the
## anim thread publishes it, else FALLBACK by pose and facing. PLUG-IN POINT for the real sprites: nothing else
## reads her body. `ev` reads the frame of that sockets.json event (e.g. "hit" = the release frame) instead of the
## frame shown, so a projectile spawned a frame early still leaves the hand where the art releases it.
static func socket(u: Unit, name: String, ev := "") -> Vector2:
	if u == null:
		return Vector2.ZERO
	# 1) the engine's own sockets (sprite block "sockets": "sockets.json", the format the zombies use): the shown frame,
	#    or the action's hit frame for things released on it (`ev` "hit": the card / bolt leaves the hand there)
	if u.sprite != null and u.sprite_info != null and (u.sprite_info.get("socket_index", {}) as Dictionary).has(name):
		var wp: Vector2 = u.action_socket(name) if ev == "hit" else u.socket(name)
		if wp != Vector2.INF:
			return wp - u.global_position
	# 2) characters/lilly/fx/sockets.json (G./Wynn format), 3) FALLBACK by pose
	if _sockets == null:
		_sockets = {}
		var path := "res://characters/%s/fx/sockets.json" % CHAR
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_sockets = parsed
	var lift := Vector2(0, -_lift(u))
	var spr: AnimatedSprite2D = u.sprite
	var clip := ""
	if spr != null:
		var anim := str(spr.animation)
		clip = anim.get_slice("/", 0).get_slice(":", 0)
		if not (_sockets as Dictionary).is_empty():
			var row := anim.get_slice("/", 1) if anim.contains("/") else "0"
			var by_clip = _sockets.get(clip)
			if not (by_clip is Dictionary):
				by_clip = _sockets.get(str(CLIP_ALIAS.get(clip, "")))
			if not (by_clip is Dictionary) and clip.contains("#"):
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
	var key := clip.get_slice("@", 0).get_slice("#", 0)
	var pose := str(POSE_OF.get(key, ""))
	var base_tab: Dictionary = FALLBACK[""]
	var tab: Dictionary = FALLBACK.get(pose, base_tab)
	var v: Vector2 = tab.get(name, base_tab.get(name, Vector2(0, -90)))
	var sx := 1.0 if cos(u.face_angle) >= 0.0 else -1.0
	if spr != null and u.sprite_info != null and int(u.sprite_info.get("dirs", 1)) == 1:
		sx = -1.0 if spr.flip_h else 1.0
	var size := float(u.stats.get("size", 1.0))
	if spr == null:
		size *= 0.6   # stock circle: keep things close to it
	return feet(u) + Vector2(v.x * sx, v.y) * size + lift


static func feet(u: Unit) -> Vector2:
	if u == null or u.sprite_info == null:
		return Vector2.ZERO
	return Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))


## A zombie's eyes in world space: [eye_L, eye_R] from its sprite sockets in the frame shown, [] when it faces
## away (the eyes' z is behind the head's) or has no sockets; a stock circle zombie gets its drawn head's eyes.
static func zombie_eyes(z: Unit) -> Array:
	if z.sprite == null:
		var hp := headpos(z)
		var f := -1.0 if z.facing < 0 else 1.0
		return [hp + Vector2(-f * z.radius * 0.1, 0), hp + Vector2(f * z.radius * 0.1, 0)]
	var clip = z.get("shown_clip")
	if not (clip is Dictionary):
		return []
	var row := int(z.get("_row"))
	var fr: int = z.sprite.frame
	var a: Vector3 = z.socket_offset(clip, fr, row, "eye_L")
	var b: Vector3 = z.socket_offset(clip, fr, row, "eye_R")
	var h: Vector3 = z.socket_offset(clip, fr, row, "head")
	if a == Vector3.INF or b == Vector3.INF:
		return []
	if h != Vector3.INF and maxf(a.z, b.z) < h.z - 1.0:
		return []
	var base: Vector2 = z.global_position + z._body_offset()
	return [base + Vector2(a.x, a.y), base + Vector2(b.x, b.y)]


## A socket of the frame shown as [offset from u.global_position (with lean / kick / lift), z toward the camera];
## Vector3.INF without engine sprite sockets.
static func sock3(u: Unit, name: String) -> Vector3:
	if u == null or u.sprite == null or not (u.get("shown_clip") is Dictionary):
		return Vector3.INF
	var o: Vector3 = u.socket_offset(u.shown_clip, u.sprite.frame, int(u.get("_row")), name)
	if o == Vector3.INF:
		return o
	var b: Vector2 = u._body_offset()
	return Vector3(o.x + b.x, o.y + b.y, o.z)


## The engine clip key shown right now ("cast_q", "attack#1", ...), "" without a sprite.
static func clip_of(u: Unit) -> String:
	if u == null or u.sprite == null:
		return ""
	return str(u.sprite.animation).get_slice("/", 0).get_slice(":", 0).get_slice("@", 0)


## How far in front of her body a socket is: 1 in front of / level with `chest`, down to 0.3 well behind it (the glow
## canvas draws over her sprite, so light on a hand behind her body is dimmed instead of shining through).
static func front_k(u: Unit, name: String) -> float:
	var a := sock3(u, name)
	var ch := sock3(u, "chest")
	if a == Vector3.INF or ch == Vector3.INF:
		return 1.0
	return clampf(1.0 - (ch.z - a.z - 2.0) / 14.0, 0.3, 1.0)


## Her eyes (review: dark slits at game size): offsets of eye_L / eye_R that face the camera (an eye whose z is
## behind the head's is left out).
static func lilly_eyes(c: Unit) -> Array:
	var out := []
	var h := sock3(c, "head")
	if h == Vector3.INF:
		return out
	for n in ["eye_L", "eye_R"]:
		var e := sock3(c, n)
		if e != Vector3.INF and e.z >= h.z:
			out.append(Vector2(e.x, e.y))
	return out


## Whether Lilly's real sprite sockets are in (engine sprite sockets or fx/sockets.json): then the sprite bakes the card
## in her hand and the VFX only adds the glow at the `card` socket.
static func has_sockets(u: Unit = null) -> bool:
	if u != null and u.sprite_info != null and (u.sprite_info.get("socket_index", {}) as Dictionary).has("card"):
		return true
	return _sockets is Dictionary and not (_sockets as Dictionary).is_empty()


## The loaded card has left her hand: attack_finisher on / after its hit (release) frame (the sprite no longer shows
## it and the thrown card look carries it).
static func card_gone(c: Unit) -> bool:
	if clip_of(c) != "attack_finisher":
		return false
	var sc = c.get("shown_clip")
	return sc is Dictionary and c.sprite.frame >= int(sc.get("hit", 99))


## The card art: 256x358 (pick UI, burn, halves) or the 128x179 `small/` set (`small`: the float, the hand and the
## thrown card; it reads better at 30-64 px with linear filtering than the 256 file without mipmaps).
static func card_tex(card: String, small := false) -> Texture2D:
	if card == "":
		return null
	var key := ("cards:" if small else "card:") + card
	if _tex.has(key):
		return _tex[key]
	var t: Texture2D = null
	if small:
		# the full-art float face (cards worker, R1 C-P0-1) first, then the small full card
		for rel in ["cards/float/%s.webp", "cards/float/%s.png", "cards/small/%s.webp", "cards/small/%s.png"]:
			t = Content.char_texture(CHAR, rel % card)
			if t != null:
				if rel.begins_with("cards/float/"):
					_float_faces[t.get_instance_id()] = true
				break
	if t == null:
		t = Content.char_texture(CHAR, "cards/%s.webp" % card)
	if t == null:
		t = Content.char_texture(CHAR, "cards/%s.png" % card)
	_tex[key] = t
	return t


## Textures loaded from cards/float/ (full-art faces with their own identity rim), by instance id.
static var _float_faces := {}


static func card_name(card: String) -> String:
	if CARD_NAME.has(card):
		return str(CARD_NAME[card])   # the final card titles (cards worker), ahead of the JSON's ids
	var d = Game.characters.get(CHAR)
	if d is Dictionary:
		var cs = d.get("rules", {}).get("cards", {}).get("cards", {}).get(card)
		if cs is Dictionary and cs.has("name"):
			return str(cs.name)
	return str(CARD_NAME.get(card, card))


static func card_dark(card: String) -> Color:
	return CARD_DARK.get(card, SMOKE)


## The pick cards' size in world px for the local screen (PICK_SCREEN at the current camera zoom).
static func pick_size() -> Vector2:
	var z := 0.8
	var w = Game.world
	if w != null and w.camera != null:
		z = maxf(w.camera.zoom.x, 0.2)
	return PICK_SCREEN / z


static func card_of(i: int) -> String:
	return str(CARD_IDS[i - 1]) if i >= 1 and i <= CARD_IDS.size() else ""


static func card_col(card: String) -> Color:
	return CARD_COL.get(card, VIO)


## Outline of a rounded rectangle (the card's MTG corner radius), closed.
static func rr_pts(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [r.position + Vector2(r.size.x - rad, rad), r.position + Vector2(r.size.x - rad, r.size.y - rad),
		r.position + Vector2(rad, r.size.y - rad), r.position + Vector2(rad, rad)]
	for k in 4:
		var a0 := -PI * 0.5 + k * PI * 0.5
		for j in 4:
			var a := a0 + j * PI * 0.5 / 3.0
			pts.append((cs[k] as Vector2) + Vector2(cos(a), sin(a)) * rad)
	pts.append(pts[0])
	return pts


## A card face in `r` (local coordinates of the caller's transform): a dark rim in the card's dark colour, the art
## (its corners are transparent, so the rim shows the MTG rounded shape), and a bright identity-colour rim (`rim`
## alpha; `rim_col` overrides the colour, e.g. gold on the chosen pick card).
static func card_face(n: CanvasItem, tx: Texture2D, r: Rect2, card: String, dim: float, rim: float, rim_col := Color(0, 0, 0, 0)) -> void:
	var rad := r.size.x * 0.055
	if _float_faces.has(tx.get_instance_id()):
		# the float face carries its own identity rim: no plate, no second rim, only a soft halo outside it
		n.draw_texture_rect(tx, r, false, Color(dim, dim, dim * 1.04))
		if rim > 0.01:
			var hc := card_col(card) if rim_col.a <= 0.0 else rim_col
			n.draw_polyline(rr_pts(r.grow(2.5), rad + 2.5), Color(hc, rim * 0.22), clampf(r.size.x * 0.09, 3.0, 6.0), true)
		return
	var outer := rr_pts(r.grow(1.5), rad + 1.5)
	n.draw_colored_polygon(outer, Color(card_dark(card), 0.95))
	n.draw_texture_rect(tx, r, false, Color(dim, dim, dim * 1.04))
	if rim > 0.01:
		var cc := card_col(card) if rim_col.a <= 0.0 else rim_col
		n.draw_polyline(rr_pts(r.grow(1.0), rad + 1.0), Color(cc, rim), clampf(r.size.x * 0.035, 1.5, 3.0), true)


static func ease_out(f: float) -> float:
	return 1.0 - (1.0 - f) * (1.0 - f)


static func ease_back(f: float) -> float:
	var c1 := 1.70158
	var x := f - 1.0
	return 1.0 + (c1 + 1.0) * x * x * x + c1 * x * x


static func bez(a: Vector2, c: Vector2, b: Vector2, s: float) -> Vector2:
	return a.lerp(c, s).lerp(c.lerp(b, s), s)


static func smooth(a: float, b: float, x: float) -> float:
	if is_equal_approx(a, b):
		return 1.0 if x >= b else 0.0
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ================================================================ textures ===
## All textures are generated at load (white luminance + alpha, tinted per record); no files are shipped.

static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D = null
	match name:
		"glow":
			t = Vfx.glow()
		"flare":
			t = _make_flare()
		"smoke":
			t = _make_smoke(7)
		"smoke2":
			t = _make_smoke(23)
		"chain":
			t = _make_chain()
		"link":
			t = _make_link()
		"flame":
			t = _make_flame()
		"hand0", "hand1", "hand2", "handrim0", "handrim1", "handrim2":
			_make_hands()
			return _tex[name]
		"coin":
			t = _make_coin()
		"bone":
			t = _make_bone()
		"clod":
			t = _make_clod()
		"drop":
			t = _make_drop()
	_tex[name] = t
	return t


static func _img(w: int, h: int) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)


## A 4-point star flare (64 px): veil glints, sparks, impact cores.
static func _make_flare() -> Texture2D:
	var n := 64
	var img := _img(n, n)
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


## A curling smoke puff (64 px): overlapping lobes with a lighter upper rim and darker lower body, firm-ish edge
## (smoke that reads as smoke, not as a blurry disc).
static func _make_smoke(seed: int) -> Texture2D:
	var n := 64
	var img := _img(n, n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var blobs: Array[Vector3] = []
	for i in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.05, 0.27)
		blobs.append(Vector3(0.5 + cos(a) * r, 0.52 + sin(a) * r * 0.85, rng.randf_range(0.14, 0.24)))
	for y in n:
		for x in n:
			var u := (x + 0.5) / n
			var v := (y + 0.5) / n
			var acc := 0.0
			var top := 0.0
			for b in blobs:
				var dd := Vector2(u - b.x, v - b.y).length() / b.z
				var k := maxf(0.0, 1.0 - dd * dd)
				acc += k
				# lobe highlight on its upper-left rim
				top += maxf(0.0, 1.0 - Vector2(u - b.x + b.z * 0.35, v - b.y + b.z * 0.45).length() / b.z) * 0.5
			# wispy: soft falloff, a few curling holes, never a solid ball
			var curl := 0.5 + 0.5 * sin(u * 17.0 + v * 9.0 + float(seed)) * sin(v * 13.0 - u * 6.0)
			var a2 := smooth(0.12, 1.25, acc) * (0.72 + 0.28 * curl) * 0.9
			var lum := clampf(0.62 + 0.38 * clampf(top, 0.0, 1.0) - 0.12 * clampf(v - 0.5, 0.0, 0.5), 0.0, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, a2))
	return ImageTexture.create_from_image(img)


## One tile of chain (64 x 16): a face-on oval link at x 0..32 and an edge-on link (a bar with a bright ridge)
## that interlocks into the holes of its neighbours. Drawn as a repeating textured strip along any path.
static func _make_chain() -> Texture2D:
	# 128 x 32 tile (keeps the 4:1 strip aspect): a face-on oval link (x 4..60) and an edge-on link (a rounded bar,
	# centred on x 96, wrapping over the tile edge) that passes through the holes of its neighbours. Every link has a
	# baked near-black outline (the tint never lifts it), so the chain reads as separate heavy links on any ground and
	# never as a bright line (review R1 V-P1-2 / V-P2-1).
	var W := 128
	var H := 32
	var img := _img(W, H)
	var OL := 2.2
	for y in H:
		for x in W:
			var px := x + 0.5
			var py := y + 0.5
			var col := Color(0, 0, 0, 0)
			# edge-on bar (drawn first: the face link sits over its ends)
			var bx := fposmod(px - 96.0 + 64.0, 128.0) - 64.0
			var qx := maxf(absf(bx) - 24.0, 0.0)
			var bd := Vector2(qx, (py - 16.0)).length() - 5.2
			if bd < OL + 0.8:
				var ty := clampf((py - 16.0) / 5.2, -1.0, 1.0)
				var lum := 0.95 - 0.55 * absf(ty + 0.35)
				if ty < -0.25 and ty > -0.75:
					lum = 1.0
				lum *= 1.0 - 0.25 * clampf(qx / 6.0, 0.0, 1.0)
				var m := clampf(-bd + 0.5, 0.0, 1.0)
				var oa := clampf(OL + 0.8 - bd, 0.0, 1.0)
				col = Color(0.05, 0.03, 0.07, oa).lerp(Color(lum, lum, lum, 1.0), m)
			# face-on link: elliptical ring
			var ex := (px - 32.0) / 28.0
			var ey := (py - 16.0) / 13.0
			var ro := sqrt(ex * ex + ey * ey)
			var ix := (px - 32.0) / 16.5
			var iy := (py - 16.0) / 5.6
			var ri := sqrt(ix * ix + iy * iy)
			var dout := (1.0 - ro) * 13.0      # px inside the outer edge
			var din := (ri - 1.0) * 5.6        # px outside the hole
			var dm := minf(dout, din)
			if dm > -OL - 0.8:
				var oa2 := clampf(dm + OL + 0.8, 0.0, 1.0)
				var m2 := clampf(dm + 0.5, 0.0, 1.0)
				# metal: lit from above, a hard specular on the upper rim, dark lower inside
				var lum2 := 0.5 + 0.42 * clampf(-ey * 0.9 + 0.25, 0.0, 1.0)
				if ey < -0.62 and absf(ex) < 0.6:
					lum2 = 1.0
				if ey > 0.45:
					lum2 *= 0.75
				var c2 := Color(0.05, 0.03, 0.07, oa2).lerp(Color(lum2, lum2, lum2, 1.0), m2)
				# over the bar (the bar's ends hide behind the link's rim only where the link is solid)
				if c2.a > 0.0:
					col = col.lerp(c2, c2.a) if col.a > 0.0 else c2
					col.a = maxf(col.a, c2.a)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A single chain link (24 x 16) for flying/falling links.
static func _make_link() -> Texture2D:
	var W := 32
	var H := 22
	var img := _img(W, H)
	for y in H:
		for x in W:
			var ex := (x + 0.5 - 16.0) / 14.5
			var ey := (y + 0.5 - 11.0) / 9.5
			var ro := sqrt(ex * ex + ey * ey)
			var ix := (x + 0.5 - 16.0) / 8.0
			var iy := (y + 0.5 - 11.0) / 3.6
			var ri := sqrt(ix * ix + iy * iy)
			var dm := minf((1.0 - ro) * 9.5, (ri - 1.0) * 3.6)
			var oa := clampf(dm + 2.6, 0.0, 1.0)
			if oa <= 0.0:
				continue
			var m := clampf(dm + 0.5, 0.0, 1.0)
			var lum := 0.5 + 0.45 * clampf(-ey + 0.2, 0.0, 1.0)
			if ey < -0.6 and absf(ex) < 0.55:
				lum = 1.0
			img.set_pixel(x, y, Color(0.05, 0.03, 0.07, oa).lerp(Color(lum, lum, lum, 1.0), m))
	return ImageTexture.create_from_image(img)


## A flame tongue (32 x 48): pointed tip at the top, round base, hot core low in the centre (additive).
static func _make_flame() -> Texture2D:
	var W := 32
	var H := 48
	var img := _img(W, H)
	for y in H:
		for x in W:
			var v := (y + 0.5) / H           # 0 tip, 1 base
			var u := ((x + 0.5) / W - 0.5) * 2.0
			u += 0.18 * sin(v * 5.0) * (1.0 - v)   # a little lick
			var half := 0.92 * pow(maxf(sin(PI * clampf(v * 0.92 + 0.04, 0.0, 1.0)), 0.0), 0.75) * pow(v, 0.35)
			var inside := clampf((half - absf(u)) * 7.0, 0.0, 1.0)
			var core := clampf(1.0 - Vector2(u * 1.6, (v - 0.72) * 2.6).length(), 0.0, 1.0)
			var lum := clampf(0.55 + 0.45 * core, 0.0, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, inside * (0.55 + 0.45 * core)))
	return ImageTexture.create_from_image(img)


static func _seg_d(p: Vector2, a: Vector2, b: Vector2) -> Array:
	var ab := b - a
	var h := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return [(p - (a + ab * h)).length(), h]


## The E hands (review R2 V-P1-9): a skeletal zombie hand in three curl poses (72 x 96 each; wrist at the bottom,
## fading into the ground), seen from the side so the clawing reads: two forearm bones, carpal knobs, four
## metacarpals over a dark web, four jointed fingers and a thumb that bend over to one side and end in hooked claws.
## pose 0 = reaching (already hooked at the tips, never an open flat palm), 1 = half curl, 2 = full claw (tips
## pointing down, a raking hook). For each pose two textures: `hand<i>` = the bone (luminance = shading, near-black
## outline baked in, tinted ashen at draw time) and `handrim<i>` = a soft band just OUTSIDE the outline (the ghost
## light / dark bed: never over the bone itself).
const HAND_CURL := [[0.2, 0.3, 0.5], [0.45, 0.65, 0.85], [0.7, 0.95, 1.1]]
const HAND_W := 72

static func _make_hands() -> void:
	var W := HAND_W
	var H := 96
	# fingers: knuckle, base angle (0 = up, + = towards the curl side), phalanx lengths, radius at the knuckle
	var fing := [
		[Vector2(22, 54), -0.3, [14.0, 10.0, 8.0], 2.5],    # index
		[Vector2(29, 51), -0.1, [15.5, 10.5, 8.0], 2.7],    # middle
		[Vector2(36, 52), 0.1, [14.0, 9.5, 7.0], 2.5],      # ring
		[Vector2(42, 56), 0.3, [11.0, 8.0, 6.0], 2.2],      # little
	]
	for pose in 3:
		var cu: Array = HAND_CURL[pose]
		# [a, b, radius at a, radius at b, kind: 0 bone, 1 claw, 2 dark web]
		var segs := [
			[Vector2(28, 104), Vector2(29, 77), 3.0, 3.4, 0], [Vector2(37, 104), Vector2(36, 77), 2.6, 3.0, 0],   # forearm bones
			[Vector2(27, 66), Vector2(36, 65), 5.0, 4.5, 2], [Vector2(25, 59), Vector2(39, 59), 4.0, 3.5, 2],    # palm web
		]
		var knobs := [Vector2(28, 74), Vector2(34, 73), Vector2(31, 70)]       # carpals
		for fi in fing.size():
			var fd: Array = fing[fi]
			var p0: Vector2 = fd[0]
			var ang: float = fd[1]
			var ls: Array = fd[2]
			var r0: float = fd[3]
			segs.append([Vector2(29.0 + fi * 2.0, 71), p0, 2.2, 2.0, 0])         # metacarpal
			knobs.append(p0)
			for j in 3:
				ang += float(cu[j])
				var p1: Vector2 = p0 + Vector2(sin(ang), -cos(ang)) * float(ls[j])
				var ra := r0 * (1.0 - 0.18 * j)
				var rb := ra * 0.85 if j < 2 else 0.15
				segs.append([p0, p1, ra, rb, 1 if j == 2 else 0])
				if j < 2:
					knobs.append(p1)
				p0 = p1
		# thumb: from the low inner side of the palm, curling over towards the fingers
		var tp: Vector2 = Vector2(22, 68)
		var ta := -1.0
		var tl := [10.0, 8.0, 6.0]
		segs.append([Vector2(28, 72), tp, 2.4, 2.4, 0])
		for j in 3:
			ta += [0.12, 0.28, 0.45][j] + 0.3 * pose * (0.6 + 0.2 * j)
			var t1: Vector2 = tp + Vector2(sin(ta), -cos(ta)) * float(tl[j])
			segs.append([tp, t1, 2.6 - 0.5 * j, (2.1 - 0.5 * j) if j < 2 else 0.15, 1 if j == 2 else 0])
			if j < 2:
				knobs.append(t1)
			tp = t1
		var img := _img(W, H)
		var rim := _img(W, H)
		var OL := 1.8
		for y in H:
			for x in W:
				var p := Vector2(x + 0.5, y + 0.5)
				var best := 99.0      # silhouette (bones + web)
				var bb := 99.0        # bones only
				var claw := false
				var rad_at := 2.0
				for sg in segs:
					var sa: Vector2 = sg[0]
					var sb: Vector2 = sg[1]
					if p.x < minf(sa.x, sb.x) - 12.0 or p.x > maxf(sa.x, sb.x) + 12.0 or p.y < minf(sa.y, sb.y) - 12.0 or p.y > maxf(sa.y, sb.y) + 12.0:
						continue
					var r: Array = _seg_d(p, sa, sb)
					var rad := lerpf(float(sg[2]), float(sg[3]), float(r[1]))
					var d := float(r[0]) - rad
					best = minf(best, d)
					if int(sg[4]) != 2 and d < bb:
						bb = d
						claw = int(sg[4]) == 1
						rad_at = maxf(rad, 0.6)
				for kn in knobs:
					var dk := p.distance_to(kn) - 2.7
					best = minf(best, dk)
					if dk < bb:
						bb = dk
						claw = false
						rad_at = 3.0
				var fade := smooth(96.0, 78.0, y + 0.5)
				# rim: a soft band 1-6 px outside the dark outline
				var ra2 := clampf(1.0 - (best - OL - 0.8) / 5.0, 0.0, 1.0) * clampf((best - OL + 0.2) / 1.2, 0.0, 1.0)
				if ra2 > 0.0:
					rim.set_pixel(x, y, Color(1, 1, 1, ra2 * ra2 * fade))
				var oa := clampf(OL + 0.8 - best, 0.0, 1.0)
				if oa <= 0.0:
					continue
				# rounded bone: bright ridge, darker sides; claws pale and hard; the web between the bones dark
				var lum := 0.16
				var m := clampf(0.5 - best, 0.0, 1.0)
				if bb < 0.6:
					var depth := clampf(-bb / rad_at, 0.0, 1.0)
					lum = lerpf(0.16, (0.78 + 0.22 * depth) if claw else (0.5 + 0.48 * depth), clampf(0.6 - bb, 0.0, 1.0))
				var c := Color(0.04, 0.035, 0.05, oa).lerp(Color(lum, lum, lum, 1.0), m)
				c.a *= fade
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		rim.generate_mipmaps()
		_tex["hand%d" % pose] = ImageTexture.create_from_image(img)
		_tex["handrim%d" % pose] = ImageTexture.create_from_image(rim)


## A gold coin (24 px): rim, embossed diamond, top-left light.
static func _make_coin() -> Texture2D:
	var n := 24
	var img := _img(n, n)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5 - 12.0, y + 0.5 - 12.0)
			var r := p.length()
			var a := clampf((11.2 - r) * 1.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var lum := 0.78 + 0.22 * clampf((-p.x - p.y) / 16.0 + 0.3, 0.0, 1.0)
			if r > 8.6:
				lum = 1.0 if (p.x + p.y) < 0.0 else 0.62
			elif absf(p.x) + absf(p.y) * 0.8 < 5.0:
				lum = 0.98 if p.x < 0.0 else 0.7
			img.set_pixel(x, y, Color(lum, lum, lum, a))
	return ImageTexture.create_from_image(img)


## A small bone (28 x 12): shaft and two double knobs.
static func _make_bone() -> Texture2D:
	var W := 28
	var H := 12
	var img := _img(W, H)
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := float(_seg_d(p, Vector2(6, 6), Vector2(22, 6))[0]) - 2.1
			for c in [Vector2(4.2, 4.0), Vector2(4.2, 8.0), Vector2(23.8, 4.0), Vector2(23.8, 8.0)]:
				d = minf(d, p.distance_to(c) - 2.5)
			var a := clampf(0.6 - d, 0.0, 1.0)
			var lum := 0.75 + 0.25 * clampf((6.0 - p.y) / 4.0 + 0.4, 0.0, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, a))
	return ImageTexture.create_from_image(img)


## A dirt clod (16 px): an irregular chunk lit from the top.
static func _make_clod() -> Texture2D:
	var n := 16
	var img := _img(n, n)
	var blobs := [Vector3(8, 9, 5.0), Vector3(5.5, 7, 3.6), Vector3(10.5, 6.5, 3.4), Vector3(7.5, 11, 3.6)]
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := 99.0
			for b in blobs:
				d = minf(d, p.distance_to(Vector2(b.x, b.y)) - float(b.z))
			var a := clampf(0.6 - d, 0.0, 1.0)
			var lum := 0.6 + 0.4 * clampf((9.0 - p.y) / 6.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, a))
	return ImageTexture.create_from_image(img)


## A drop (16 x 24): blood, falling.
static func _make_drop() -> Texture2D:
	var W := 16
	var H := 24
	var img := _img(W, H)
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5 - 8.0, y + 0.5)
			var d := p.distance_to(Vector2(0, 16.5)) - 6.0
			if p.y < 16.5:
				var hw := 6.0 * clampf((p.y - 1.0) / 15.5, 0.0, 1.0)
				d = minf(d, absf(p.x) - hw)
			var a := clampf(0.6 - d, 0.0, 1.0)
			var lum := 0.7 + 0.3 * clampf((-p.x + 2.0) / 6.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, a))
	return ImageTexture.create_from_image(img)


# ========================================================== shape helpers ===

## A quad strip (left edge L, right edge R, one colour per rung) as ONE triangle-array command.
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


## A tapered band along `pts` (widths w0 -> w1, colours per end) as one strip.
static func band(n: CanvasItem, pts: PackedVector2Array, w0: float, w1: float, c0: Color, c1: Color) -> void:
	var cnt := pts.size()
	if cnt < 2:
		return
	var nrm := _normals(pts)
	var SL := PackedVector2Array()
	var SR := PackedVector2Array()
	var SC := PackedColorArray()
	for i in cnt:
		var s := float(i) / float(cnt - 1)
		var wd := lerpf(w0, w1, s) * 0.5
		SL.append(pts[i] + nrm[i] * wd)
		SR.append(pts[i] - nrm[i] * wd)
		SC.append(c0.lerp(c1, s))
	strip(n, SL, SR, SC)


## A chain along `pts`: ONE textured strip (the "chain" tile repeats every `w` * 4 px), tinted `col`. `scroll` moves
## the links along the path (tension, orbiting rings). Needs the canvas' texture_repeat (LCanvas sets it).
static func chain(n: CanvasItem, pts: PackedVector2Array, w: float, col: Color, scroll := 0.0) -> void:
	var cnt := pts.size()
	if cnt < 2 or col.a <= 0.01 or w < 1.0:
		return
	var nrm := _normals(pts)
	var tile := w * 4.0
	var P := PackedVector2Array()
	P.resize(cnt * 2)
	var UV := PackedVector2Array()
	UV.resize(cnt * 2)
	var C := PackedColorArray()
	C.resize(cnt * 2)
	var idx := PackedInt32Array()
	idx.resize((cnt - 1) * 6)
	var dist := 0.0
	for i in cnt:
		if i > 0:
			dist += pts[i].distance_to(pts[i - 1])
		var u := dist / tile + scroll
		P[i * 2] = pts[i] + nrm[i] * w * 0.5
		P[i * 2 + 1] = pts[i] - nrm[i] * w * 0.5
		UV[i * 2] = Vector2(u, 0.0)
		UV[i * 2 + 1] = Vector2(u, 1.0)
		C[i * 2] = col
		C[i * 2 + 1] = col
		if i > 0:
			var b := (i - 1) * 6
			var a := (i - 1) * 2
			idx[b] = a
			idx[b + 1] = a + 2
			idx[b + 2] = a + 3
			idx[b + 3] = a
			idx[b + 4] = a + 3
			idx[b + 5] = a + 1
	RenderingServer.canvas_item_add_triangle_array(n.get_canvas_item(), idx, P, C, UV, PackedInt32Array(),
		PackedFloat32Array(), tex("chain").get_rid())


## Points of a ring (ellipse rx x ry, rotated `tilt`) from angle a0 to a1 around c.
static func ring_pts(c: Vector2, rx: float, ry: float, a0: float, a1: float, segs: int, tilt := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in segs + 1:
		var a := lerpf(a0, a1, float(i) / segs)
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(tilt))
	return out


## Points along a quadratic curve a -> b bowed by `bow` px sideways, with an optional travelling wave.
static func curve_pts(a: Vector2, b: Vector2, bow: float, segs: int, wave := 0.0, phase := 0.0, waves := 2.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := b - a
	var nrm := d.orthogonal().normalized() if d.length() > 0.01 else Vector2.UP
	var c := (a + b) * 0.5 + nrm * bow
	for i in segs + 1:
		var s := float(i) / segs
		var p := bez(a, c, b, s)
		if wave != 0.0:
			p += nrm * sin(s * PI * waves * 2.0 - phase) * wave * sin(PI * s)
		out.append(p)
	return out


## The skull sigil (Q centre flash): circle, cranium, diamond eye sockets, nose, jaw and teeth, four diamond studs on
## the X's diagonals. `s` = radius. Drawn as thin crisp polylines (`w` px).
static func skull(n: CanvasItem, c: Vector2, s: float, col: Color, w: float, rot := 0.0, reveal := 1.0) -> void:
	if col.a <= 0.01:
		return
	var x := Transform2D(rot, c)
	n.draw_arc(c, s, rot - PI * 0.5, rot - PI * 0.5 + TAU * reveal, 48, col, w, true)
	n.draw_arc(c, s * 0.86, -rot, -rot + TAU * reveal, 40, Color(col, col.a * 0.6), w * 0.6, true)
	if reveal < 0.35:
		return
	var k := clampf((reveal - 0.35) / 0.65, 0.0, 1.0)
	var cc := Color(col, col.a * k)
	var cran := PackedVector2Array()
	for i in 17:
		var a := lerpf(PI * 1.06, TAU - PI * 0.06, i / 16.0)
		cran.append(x * (Vector2(cos(a) * 0.5, sin(a) * 0.52 - 0.02) * s))
	cran.append(x * (Vector2(0.4, 0.2) * s))
	cran.append(x * (Vector2(0.3, 0.45) * s))
	cran.append(x * (Vector2(-0.3, 0.45) * s))
	cran.append(x * (Vector2(-0.4, 0.2) * s))
	cran.append(cran[0])
	n.draw_polyline(cran, cc, w, true)
	for sx in [-1.0, 1.0]:
		var e := Vector2(0.19 * sx, -0.06) * s
		var dm := PackedVector2Array([x * (e + Vector2(0, -0.12) * s), x * (e + Vector2(0.1, 0) * s), x * (e + Vector2(0, 0.1) * s),
			x * (e + Vector2(-0.1, 0) * s)])
		n.draw_colored_polygon(dm, cc)
	n.draw_colored_polygon(PackedVector2Array([x * (Vector2(-0.05, 0.12) * s), x * (Vector2(0.05, 0.12) * s), x * (Vector2(0, 0.21) * s)]), cc)
	for tx in [-0.16, 0.0, 0.16]:
		n.draw_line(x * (Vector2(tx, 0.3) * s), x * (Vector2(tx, 0.44) * s), cc, w * 0.8, true)
	for i in 4:
		var a2 := PI * 0.25 + i * PI * 0.5
		var p := Vector2(cos(a2), sin(a2)) * s
		var dd := Vector2(cos(a2), sin(a2))
		var o := dd.orthogonal()
		n.draw_colored_polygon(PackedVector2Array([x * (p + dd * s * 0.12), x * (p + o * s * 0.05), x * (p - dd * s * 0.12),
			x * (p - o * s * 0.05)]), cc)


## Lilly's curse sigil (the passive mark): an inverted veil-diamond (longer below) with a chain curtain inside
## and a drip under it. `s` = half height.
static func veil_diamond(n: CanvasItem, c: Vector2, s: float, fill: Color, line: Color, w: float) -> void:
	var top := c + Vector2(0, -s * 0.62)
	var rt := c + Vector2(s * 0.62, -s * 0.08)
	var bot := c + Vector2(0, s)
	var lf := c + Vector2(-s * 0.62, -s * 0.08)
	n.draw_colored_polygon(PackedVector2Array([top, rt, bot, lf]), fill)
	n.draw_polyline(PackedVector2Array([top, rt, bot, lf, top]), line, w, true)
	# the veil: three short chain strands from the upper edges
	for k in [-0.3, 0.0, 0.3]:
		var a := c + Vector2(s * k, -s * 0.62 + absf(k) * s * 0.9)
		n.draw_line(a, a + Vector2(0, s * (0.62 - absf(k) * 0.6)), Color(line, line.a * 0.85), w * 0.55, true)
	n.draw_line(bot, bot + Vector2(0, s * 0.35), Color(line, line.a * 0.7), w * 0.6, true)


## The hunt brand: a burning almond eye, slit pupil. `s` = half width.
static func eye(n: CanvasItem, c: Vector2, s: float, col: Color, hot: Color, dark: Color, open := 1.0) -> void:
	var up := PackedVector2Array()
	var lo := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		var x := lerpf(-s, s, t)
		var h := sin(PI * t) * s * 0.52 * open
		up.append(c + Vector2(x, -h))
		lo.append(c + Vector2(x, h * 0.8))
	var poly := up.duplicate()
	for i in range(lo.size() - 2, 0, -1):
		poly.append(lo[i])
	n.draw_colored_polygon(poly, dark)
	n.draw_circle(c, s * 0.36 * open, col)
	n.draw_circle(c, s * 0.2 * open, hot)
	n.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.34 * open), c + Vector2(s * 0.07, 0), c + Vector2(0, s * 0.34 * open),
		c + Vector2(-s * 0.07, 0)]), dark)
	n.draw_polyline(up, hot, 2.0, true)
	n.draw_polyline(lo, col, 1.6, true)
	n.draw_line(up[0] - Vector2(s * 0.2, -s * 0.05), up[0], col, 1.6, true)
	n.draw_line(up[12], up[12] + Vector2(s * 0.2, s * 0.05), col, 1.6, true)


# ================================================================== layer ===

class LLayer extends Node2D:
	var world: World
	var ground: LCanvas
	var body: LCanvas
	var glow: LCanvas
	var ui: LCanvas
	var top: LCanvas      # her own pick UI: above the health bars (unit overlays are z 40)
	var parts: Array = []
	var buckets: Array = [[], [], [], [], []]
	var t := 0.0
	var bolts := {}       # projectile instance id -> basic-attack bolt state
	var cards := {}       # projectile instance id -> thrown card state
	var throws := {}      # Lilly id -> {card, u, t}: the next "hit aa" of hers on u is that card's impact
	var impacts := {}     # unit id -> time of the last card impact (suppresses the generic w spark)
	var clawed := {}      # unit id -> time of the last zombie rake drawn on it
	var marks := {}       # unit id -> passive mark {t0, until}
	var xs: Array = []    # Q crosses (warn and hit)
	var stuns := {}       # unit id -> Q centre stun chains {t0}
	var lines: Array = [] # E lines
	var lines_hit := {}   # the E line that struck last (its victims get extra hands)
	var e_pend: Array = []  # [unit id, t] E victims seen before their strike event
	var hand_n := 0         # E hands spawned (alternates hard / moderate lean)
	var hunts := {}       # unit id -> {t0, until}
	var poxed := {}       # unit id -> time the Pox DoT ends
	var rmarks := {}      # unit id -> R mark {t0, until, ally, c, pulse}
	var thralls := {}     # unit id -> {t0, c, dur, p}
	var revives := {}     # unit id -> {t0, burst}
	var picks := {}       # Lilly id -> pick UI state (her own client only)
	var lil := {}         # Lilly id -> per-champion state (card, recall, death)
	var zombies: Array = []    # LillyZombie cache
	var rises := {}       # zombie id -> time it rose (full-rise cap, rise-then-destroyed check)
	var zown := {}        # zombie id -> its Lilly's id (from the rise event; clients have no owner_unit)
	var sinks := {}       # zombie id -> its recall sink state (grave-mist over the recall's last second)
	var tethers: Array = []    # [zombie, target] pairs this frame
	var zacc := {}        # zombie id -> ember accumulator
	var _zscan := 0.0
	var tag_zid := -2     # while >= -1: spawn() tags new records with this zombie id
	var peak := 0
	var cost_us := 0
	var peak_us := 0
	var last_us := 0
	var _t0 := 0
	var prof := [0, 0, 0, 0, 0, 0]
	var prof_peak := [0, 0, 0, 0, 0, 0]

	func _ready() -> void:
		z_index = 2
		ground = _canvas(0, -1)
		(world.under_layer if world.under_layer != null else world.fx_layer).add_child(ground)
		body = _canvas(1, 3)
		add_child(body)
		glow = _canvas(2, 4)
		glow.material = Vfx.add_material()
		add_child(glow)
		ui = _canvas(3, 6)
		add_child(ui)
		top = _canvas(4, 48)
		top.z_as_relative = false
		add_child(top)

	func _canvas(which: int, z: int) -> LCanvas:
		var c := LCanvas.new()
		c.lay = self
		c.which = which
		c.z_index = z
		c.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		return c

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()
		for id in thralls.keys():
			var u := LillyFx.any_unit(id)
			if u != null and u.sprite != null:
				u.sprite.self_modulate = Color.WHITE

	# ----------------------------------------------------------- particles --
	## Record keys: p, v, acc, drag, z/vz/g (height), life, t, kind, layer 0 ground / 1 body / 2 glow / 3 ui, tex,
	## s0/s1, c0/cm/c1, rot/av, tumble, aspect, squash, fu (follow unit) + off, delay, dual (body outline + glow).
	func spawn(d: Dictionary) -> void:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		if parts.size() > SOFT_PARTS and LOD_KINDS.has(str(d.get("kind", ""))) and not d.has("keep") \
				and randf() < float(parts.size() - SOFT_PARTS) / float(MAX_PARTS - SOFT_PARTS) * 4.0:
			return
		d["t"] = -float(d.get("delay", 0.0))
		if tag_zid != -2 and not d.has("zid"):
			d["zid"] = tag_zid
		if not d.has("z"):
			d["z"] = 0.0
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
				parts.remove_at(i)
				continue
			if q.t < 0.0:
				i += 1
				continue
			if q.has("fu"):
				var fu := LillyFx.any_unit(q.fu)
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
					if q.has("bounce") and float(q.vz) < -60.0:
						q.vz = -float(q.vz) * float(q.bounce)
					else:
						q.vz = 0.0
						q.g = 0.0
					q.v = v * 0.35
					q.av = float(q.get("av", 0.0)) * 0.4
					if q.has("tumble"):
						q.tumble = 0.0
			q.rot = float(q.get("rot", 0.0)) + float(q.get("av", 0.0)) * delta
			var qk := str(q.get("kind", ""))
			if qk == "burn":
				_burn_embers(q, delta)
			elif qk == "fountain":
				_fountain(q, delta)
			i += 1
		peak = maxi(peak, parts.size())
		# one pass sorts the live records into the four canvases (each canvas then walks only its own list)
		buckets = [[], [], [], [], []]
		for q in parts:
			if float(q.t) < 0.0:
				continue
			var L: int = q.get("layer", 1)
			if L == 1 and bool(q.get("behind", false)):
				L = 0
			(buckets[L] as Array).append(q)
			if L == 1 and bool(q.get("dual", false)):
				(buckets[2] as Array).append(q)
		_update_states(delta)
		cost_us += Time.get_ticks_usec() - _t0
		prof[0] = Time.get_ticks_usec() - _t0
		ground.queue_redraw()
		body.queue_redraw()
		glow.queue_redraw()
		ui.queue_redraw()
		top.queue_redraw()

	# ------------------------------------------------------------ spawners --
	func smoke(p: Vector2, z: float, s0: float, s1: float, col: Color, life: float, v := Vector2.ZERO, vz := 18.0, lay := 1,
			delay := 0.0, zid := -2) -> void:
		spawn({"p": p, "z": z, "v": v, "drag": 1.6, "vz": vz, "g": 0.0, "life": life, "delay": delay,
			"tex": LillyFx.tex("smoke" if randf() < 0.5 else "smoke2"), "s0": s0, "s1": s1, "rot": randf() * TAU,
			"av": randf_range(-0.8, 0.8), "c0": Color(col, 0.0), "cm": Color(col, col.a * 0.85), "c1": Color(col, 0.0), "layer": lay, "zid": zid})

	func soft(p: Vector2, z: float, size: float, col: Color, life: float, s1 := -1.0, fu := -1, off := Vector2.ZERO,
			delay := 0.0) -> void:
		var d := {"p": p, "z": z, "life": life, "tex": LillyFx.tex("glow"), "s0": size, "s1": size if s1 < 0.0 else s1,
			"c0": col, "c1": Color(col, 0.0), "layer": 2, "delay": delay}
		if fu >= 0:
			d["fu"] = fu
			d["off"] = off
		spawn(d)

	func flare(p: Vector2, z: float, size: float, col: Color, life := 0.3, delay := 0.0) -> void:
		spawn({"p": p, "z": z, "life": life, "tex": LillyFx.tex("flare"), "s0": size, "s1": size * 0.25,
			"rot": randf() * 0.5, "c0": col, "c1": Color(col, 0.0), "layer": 2, "delay": delay, "kind": "glint"})

	func spark(p: Vector2, z: float, v: Vector2, vz: float, col: Color, life := 0.35, w := 2.0) -> void:
		spawn({"p": p, "z": z, "v": v, "vz": vz, "g": 300.0, "drag": 2.5, "life": life, "kind": "spark", "s0": w,
			"c0": col, "c1": Color(col, 0.0), "layer": 2})

	func mote(p: Vector2, z: float, vz: float, size: float, col: Color, life: float, delay := 0.0, zid := -2) -> void:
		spawn({"p": p, "z": z, "v": Vector2(randf_range(-10, 10), 0), "vz": vz, "g": 0.0, "life": life, "kind": "mote",
			"s0": size, "c0": col, "layer": 2, "delay": delay, "ph": randf() * TAU, "zid": zid})

	func ring(p: Vector2, r0: float, r1: float, life: float, col: Color, w := 3.0, sq := SQ, lay := 0, delay := 0.0, zid := -2) -> void:
		spawn({"p": p, "life": life, "kind": "ring", "r0": r0, "r1": r1, "w": w, "c0": col, "c1": Color(col, 0.0),
			"sq": sq, "layer": lay, "delay": delay, "zid": zid})

	func bits(p: Vector2, z: float, n: int, tx: String, col: Color, sp: float, up: float, size: float, life: float,
			lay := 1, aspect := 1.0, zid := -2) -> void:
		for k in n:
			var a := randf() * TAU
			var s := randf_range(0.4, 1.0) * sp
			spawn({"p": p, "z": z, "v": Vector2(cos(a), sin(a) * SQ) * s, "vz": randf_range(0.5, 1.0) * up, "g": 900.0,
				"drag": 0.6, "life": life * randf_range(0.8, 1.2), "tex": LillyFx.tex(tx), "s0": size * randf_range(0.7, 1.2),
				"s1": size * 0.8, "rot": randf() * TAU, "av": randf_range(-9.0, 9.0), "c0": col, "cm": col,
				"c1": Color(col, 0.0), "layer": lay, "aspect": aspect, "bounce": 0.3, "kind": tx, "zid": zid})

	# --------------------------------------------------------------- events --
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var c := LillyFx.unit(d.get("c", d.get("v", -1)))
		match k:
			"hit": _hit(c, d)
			"mark": _mark(d)
			"x_warn": _x(d, true)
			"x": _x(d, false)
			"rise": _rise(d)
			"crumble": _crumble(d)
			"draw": _w_draw(c, d)
			"pick": _w_pick(c, d)
			"load": _w_load(c, d)
			"throw": _w_throw(c, d)
			"discard": _w_discard(c, d)
			"saw": _saw(d)
			"e_line": _e_line(d)
			"e_hit": _e_hit(d)
			"hunt": _hunt(d)
			"r_mark": _r_mark(c, d)
			"revive": _revive(d)
			"thrall": _thrall(c, d)
			"thrall_cast": _thrall_cast(d)
			"order": _order(d)

	func _hit(c: Unit, d: Dictionary) -> void:
		var v := LillyFx.unit(d.get("u", -1))
		var src := str(d.get("s", ""))
		var cid := int(d.get("c", -1))
		if src == "aa" and throws.has(cid):
			var th: Dictionary = throws[cid]
			throws.erase(cid)
			if t - float(th.t) < 3.0:
				var vv := v if v != null else LillyFx.any_unit(d.get("u", -1))
				if vv != null and vv.is_visible_in_tree():
					_card_impact(str(th.card), c, vv)
				return
		if v == null or not v.is_visible_in_tree():
			return
		match src:
			"aa": _bolt_hit(v, bool(d.get("crit", false)))
			"q": _curse_tick(v)
			"w": _w_hit(v)
			"e": _e_victim(v)
			"r": _r_tick(v)
			"zombie": _claw(v, float(d.get("a", 0.0)))

	# --- basic attack -------------------------------------------------------
	func bind(p: Projectile, kind: String) -> void:
		if kind == "bolt" and p.tex != null:
			kind = "card"   # a card attack that kept the basic-attack look: draw it as the card anyway
		var src := LillyFx.any_unit(p.look_state.get("src", -1))
		var from := p.global_position
		var h := -60.0
		var card := ""
		var off0 := Vector2.ZERO
		if src != null:
			var sock := "card" if kind == "card" else "hand_R"
			if kind == "bolt" and src.sprite != null and (str(src.sprite.animation).begins_with("attack2") \
					or str(src.sprite.animation).begins_with("attack#1")):
				sock = "hand_L"
			var o := LillyFx.socket(src, sock, "hit")
			from = src.global_position + Vector2(o.x, 0.0)
			h = o.y
			# the projectile spawns at the unit's muzzle: draw it from the socket and ease into the real path
			off0 = src.global_position + Vector2(o.x, 0.0) - p.global_position
			if src.is_visible_in_tree():
				flare(src.global_position + Vector2(o.x, 0.0), -o.y, 34.0, HOT, 0.16)
				soft(src.global_position + Vector2(o.x, 0.0), -o.y, 40.0, Color(VIO, 0.7), 0.2, 14.0)
			if kind == "card":
				var th = throws.get(src.net_id)
				if th is Dictionary:
					card = str(th.card)
		if kind == "card" and card == "" and p.attack is Dictionary:
			card = str(p.attack.get("card", ""))
		var st := {"proj": p, "from": from, "h": h, "hist": PackedVector2Array(), "t0": t, "card": card, "src": src.net_id if src != null else -1,
			"spin": randf() * TAU, "off0": off0}
		if kind == "card":
			st.tex = LillyFx.card_tex(card, true) if card != "" else p.tex
			cards[p.get_instance_id()] = st
		else:
			bolts[p.get_instance_id()] = st

	func unbind(p: Projectile) -> void:
		var id := p.get_instance_id()
		for which in 2:
			var dic: Dictionary = bolts if which == 0 else cards
			if dic.has(id):
				var m: Dictionary = dic[id]
				var hist: PackedVector2Array = m.hist
				if hist.size() >= 2 and bool(m.get("vis", true)):
					spawn({"p": Vector2.ZERO, "life": 0.14, "kind": "trail", "pts": hist, "col": LillyFx.card_col(str(m.card)) if which == 1 else VIO,
						"layer": 2})
				dic.erase(id)

	func _update_projectiles(delta: float) -> void:
		for which in 2:
			var dic: Dictionary = bolts if which == 0 else cards
			var is_card := which == 1
			for id in dic.keys():
				var m: Dictionary = dic[id]
				var p = m.proj
				if not is_instance_valid(p):
					dic.erase(id)
					continue
				var proj: Projectile = p
				var tgt = proj.target
				var has_t: bool = tgt is Unit and is_instance_valid(tgt)
				var tp: Vector2 = (tgt as Unit).global_position if has_t else proj.global_position
				var th: float = (LillyFx.hitpos(tgt) - (tgt as Unit).global_position).y if has_t else -60.0
				var from: Vector2 = m.from
				var total := maxf(from.distance_to(tp), 1.0)
				var prog := clampf(from.distance_to(proj.global_position) / total, 0.0, 1.0)
				var arc := sin(prog * PI) * (14.0 if is_card else 6.0)
				var ob := 1.0 - smoothstep(0.0, 0.45, prog)
				var pos := proj.global_position + Vector2(0, lerpf(float(m.h), th, prog) - arc) + Vector2(m.get("off0", Vector2.ZERO)) * ob
				m.pos = pos
				m.dir = (tp - from).normalized() if total > 1.0 else Vector2.RIGHT
				m.vis = proj.is_visible_in_tree()
				var hist: PackedVector2Array = m.hist
				hist.append(pos)
				if hist.size() > (9 if is_card else 7):
					hist.remove_at(0)
				m.hist = hist
				m.spin = float(m.spin) + delta * 19.0
				if bool(m.vis):
					if not is_card:
						# dark smoke shed behind the bolt
						smoke(pos + Vector2(0, 30), 30.0, 10.0, 24.0, Color(0.3, 0.16, 0.44, 0.6), 0.4, -m.dir * 40.0 + Vector2(randf_range(-15, 15), 0), 20.0, 1)
					elif randf() < 0.6:
						var cc := LillyFx.card_col(str(m.card))
						spark(pos + Vector2(0, 40), 40.0, -m.dir * randf_range(40, 120) + Vector2(randf_range(-40, 40), randf_range(-30, 30)),
							randf_range(-20, 60), cc.lerp(HOT, 0.4), 0.3, 1.8)

	func _bolt_hit(v: Unit, crit: bool) -> void:
		var hp := LillyFx.hitpos(v)
		var gp := v.global_position
		var z := gp.y - hp.y
		var k := 1.35 if crit else 1.0
		spawn({"p": gp, "z": z, "life": 0.3, "kind": "sigil", "sig": "diamond", "s0": 18.0 * k, "s1": 30.0 * k, "c0": HOT,
			"c1": Color(VIO, 0.0), "layer": 2, "rot": randf_range(-0.3, 0.3)})
		soft(gp, z, 54.0 * k, Color(VIO, 0.8), 0.2, 16.0)
		flare(gp, z, 30.0 * k, HOT, 0.14)
		for i in 3:
			smoke(gp + Vector2(randf_range(-10, 10), 0), z + randf_range(-8, 8), 14.0, 36.0 * k, Color(0.24, 0.12, 0.36, 0.7), 0.65,
				Vector2(randf_range(-50, 50), randf_range(-12, 12)), 30.0)
		for i in (6 if crit else 4):
			var a := randf() * TAU
			spark(gp, z, Vector2(cos(a), sin(a) * 0.6) * randf_range(120, 220), randf_range(0, 120), VIO.lerp(HOT, 0.5), 0.25, 1.6)

	func _claw(v: Unit, a: float) -> void:
		# a dozen zombies on one victim: at most one rake per victim every 0.07 s, so the target stays readable
		if t - float(clawed.get(v.net_id, -1.0)) < 0.07:
			return
		clawed[v.net_id] = t
		# army clutter cap (review P1-5): <= 3 marks (the three claw lines), <= 0.25 s, no flash, no glow
		var hp := LillyFx.hitpos(v)
		spawn({"p": v.global_position, "z": v.global_position.y - hp.y, "life": 0.2, "kind": "claw", "rot": a + PI * 0.5 + randf_range(-0.4, 0.4),
			"s0": clampf(v.radius * 0.8, 12.0, 22.0), "c0": Color(GRN_HOT.lerp(BONE, 0.4), 0.85), "layer": 1})

	# --- passive ------------------------------------------------------------
	func _mark(d: Dictionary) -> void:
		var id := int(d.get("u", -1))
		var u := LillyFx.unit(id)
		if u == null:
			return
		var was: bool = marks.has(id)
		var last := float(marks[id].snap) if was else -9.0
		marks[id] = {"t0": t if not was else float(marks[id].t0), "until": t + float(d.get("dur", 6.0)), "snap": t}
		# zombie hits refresh marks many times a second: only a fresh mark (or one not refreshed for 0.8 s) puffs;
		# a marked minion wave must not light up (review P1-5): champions get the glow, others one small wisp
		if u.is_visible_in_tree() and t - last > 0.8:
			if u is Champion:
				soft(LillyFx.overhead(u), 0.0, 34.0, Color(VIO, 0.7), 0.22, 10.0)
				for i in 2:
					smoke(u.global_position + Vector2(randf_range(-12, 12), 4), 2.0, 8.0, 22.0, Color(DEEP.lerp(SMOKE, 0.4), 0.5), 0.7,
						Vector2(randf_range(-14, 14), 0), 30.0)
			else:
				smoke(u.global_position + Vector2(randf_range(-6, 6), 2), 2.0, 6.0, 14.0, Color(DEEP.lerp(SMOKE, 0.4), 0.4), 0.5,
					Vector2.ZERO, 26.0)

	## A zombie rises: cracked earth, grave-light, clods, the soul-wisp. <= 0.9 s, at most MAX_RISES full rises at once
	## (the rest get a light version), every record tagged with the zombie id so a rise-then-destroyed zombie can be
	## turned into one small puff (review P1-5).
	func _rise(d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var zid := int(d.get("z", -1))
		if int(d.get("c", -1)) >= 0:
			zown[zid] = int(d.get("c", -1))
		if not _seen(p):
			return
		var r: float = maxf(float(d.get("r", 18.0)), 12.0)
		var R := r * 2.0
		var full := 0
		for id in rises.keys():
			if t - float(rises[id]) < 0.9:
				full += 1
			else:
				rises.erase(id)
		var light := full >= MAX_RISES
		rises[zid] = t if not light else t - 0.5   # a light rise doesn't count toward the cap
		# cracked earth: jagged cracks out of a dark grave disc
		var cracks: Array = []
		var n := 7 if not light else 4
		for i in n:
			var a := TAU * (i + randf_range(-0.25, 0.25)) / n
			var pts := PackedVector2Array([Vector2(cos(a), sin(a) * SQ) * R * 0.25])
			var L := R * randf_range(0.9, 1.35) * (1.0 if not light else 0.7)
			var cur := 0.25 * R
			while cur < L:
				cur += randf_range(7.0, 13.0)
				var aa := a + randf_range(-0.35, 0.35)
				pts.append(Vector2(cos(aa), sin(aa) * SQ) * cur)
			cracks.append(pts)
		spawn({"p": p, "life": 0.9, "kind": "crack", "cracks": cracks, "r": R, "col": GRN, "layer": 0, "zid": zid})
		bits(p, 4.0, 3 if light else 6, "clod", EARTH.lerp(DIRT, 0.5), 120.0, 300.0, 9.0, 0.7, 1, 1.0, zid)
		if light:
			for i in 2:
				mote(p + Vector2(randf_range(-R, R) * 0.5, 0), 4.0, randf_range(50, 90), 7.0, Color(GRN, 0.8), 0.5, 0.0, zid)
			return
		# a short death-green grave light (<= 60 px, green core, never blue-white: R1 V-P1-7) and a heap of dark earth
		# heaved up in front of the body while the spawn clip's first frames claw out (Z-P1-2)
		spawn({"p": p, "life": 0.6, "kind": "beam", "s0": R * 0.8, "h": 56.0, "c0": GRN_DEEP.lerp(GRN, 0.5), "core": GRN, "layer": 2, "zid": zid})
		spawn({"p": p + Vector2(0, 3), "life": 0.6, "kind": "mound", "s0": R * 0.85, "layer": 1, "zid": zid, "seed": randi() % 1000})
		ring(p, R * 0.3, R * 1.3, 0.4, Color(GRN_DEEP.lerp(GRN, 0.4), 0.6), 3.0, SQ, 2, 0.0, zid)
		for i in 3:
			smoke(p + Vector2(randf_range(-R, R) * 0.6, randf_range(-R, R) * 0.3), 2.0, 14.0, 32.0, Color(GRAVE, 0.45), 0.85,
				Vector2(randf_range(-30, 30), 0), 22.0, 1, 0.0, zid)
		for i in 4:
			mote(p + Vector2(randf_range(-R, R) * 0.7, randf_range(-R, R) * 0.3), randf_range(0, 10), randf_range(60, 110), randf_range(7, 11),
				Color(GRN, 0.9), randf_range(0.5, 0.65), randf_range(0.0, 0.2), zid)
		# the soul-wisp: leaves the corpse, curls up, dives into the grave
		spawn({"p": p, "life": 0.55, "kind": "wisp", "ph": randf() * TAU, "layer": 2, "zid": zid})
		tag_zid = zid
		soft(p, 6.0, R * 1.6, Color(GRN, 0.3), 0.4, R * 1.0, -1, Vector2.ZERO, 0.4)
		flare(p, 8.0, 34.0, Color(GRN_HOT, 0.6), 0.18, 0.4)
		tag_zid = -2

	func _crumble(d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var zid := int(d.get("z", -1))
		var rose := float(rises.get(zid, -9.0))
		rises.erase(zid)
		zown.erase(zid)
		sinks.erase(zid)
		if not _seen(p):
			return
		var r: float = maxf(float(d.get("r", 18.0)), 12.0)
		if t - rose < 0.5:
			# rose and was destroyed right away (e.g. the max-count rule at low level): no rise + crumble pair, one puff
			var i := 0
			while i < parts.size():
				if int(parts[i].get("zid", -2)) == zid:
					parts.remove_at(i)
				else:
					i += 1
			smoke(p, 6.0, 12.0, 30.0, Color(0.4, 0.42, 0.38, 0.45), 0.6, Vector2.ZERO, 20.0)
			bits(p, 6.0, 2, "bone", BONE, 70.0, 120.0, 10.0, 0.5, 1, 0.43)
			return
		for i in 4:
			smoke(p + Vector2(randf_range(-r, r), randf_range(-4, 4)), randf_range(4, r), 14.0, 34.0, Color(0.42, 0.43, 0.42, 0.5), 0.8,
				Vector2(randf_range(-50, 50), randf_range(-10, 10)), 16.0)
		bits(p, r * 0.8, 6, "bone", BONE, 140.0, 240.0, 14.0, 0.9, 1, 0.43)
		bits(p, r * 0.5, 3, "clod", Color(0.36, 0.38, 0.36), 90.0, 200.0, 7.0, 0.7)
		mote(p, r, 70.0, 12.0, Color(GRN, 0.7), 0.45)
		ring(p, r * 0.6, r * 1.8, 0.35, Color(0.55, 0.55, 0.52, 0.55), 3.0)

	# --- Q ------------------------------------------------------------------
	func _x(d: Dictionary, warn: bool) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var st: Dictionary = {}
		for s in xs:
			if (s.p as Vector2).distance_to(p) < 2.0 and float(s.hit) < 0.0:
				st = s
		if st.is_empty():
			st = {"p": p, "dir": Vector2(d.get("dir", Vector2.RIGHT)).normalized(), "len": float(d.get("len", 300.0)),
				"w": float(d.get("w", 120.0)), "r": float(d.get("r", 90.0)), "rot": deg_to_rad(float(d.get("rot", 45.0))),
				"t0": t if warn else t - 0.45, "dur": float(d.get("dur", 0.45)), "hit": -1.0, "team": int(d.get("team", -1))}
			xs.append(st)
		if warn:
			var m := LillyFx.new()
			m.k = "x_warn"
			m.life = float(st.dur)
			m.position = p
			world.fx_layer.add_child(m)
			return
		st.hit = t
		# the X erupts: smoke along the four arms, sparks, the centre burst
		var L: float = st.len
		for i in 4:
			var arm: Vector2 = (st.dir as Vector2).rotated(float(st.rot) + i * TAU / 4.0)
			for j in 5:
				var s := (j + 0.6) / 5.0
				var at: Vector2 = p + arm * L * s
				var wd: float = float(st.w) * 0.5 * (1.0 - s)
				smoke(at + arm.orthogonal() * randf_range(-wd, wd) * 0.6, 2.0, 20.0, 50.0 + 20.0 * (1.0 - s),
					Color(SMOKE.lerp(DEEP, randf_range(0.15, 0.5)), 0.8), randf_range(1.0, 1.5), arm * randf_range(20, 60), 26.0, 1, s * 0.08)
				if j == 2:
					spark(at, 4.0, arm * randf_range(80, 160) + arm.orthogonal() * randf_range(-40, 40), randf_range(100, 200),
						VIO, 0.35, 2.0)
		# the burst is led by dark smoke billowing out of the centre (it must never white out the fight: R1 V-P1-1)
		for i in 10:
			var a := randf() * TAU
			smoke(p + Vector2(cos(a), sin(a)) * randf_range(0, float(st.r) * 0.7), randf_range(4.0, 30.0), 44.0, 104.0, Color(SMOKE.lerp(DEEP, 0.25), 0.95),
				randf_range(1.1, 1.6), Vector2(cos(a), sin(a) * SQ) * 70.0, 30.0, 1, randf_range(0.03, 0.14))
		soft(p, 10.0, float(st.r) * 1.4, Color(VIO, 0.22), 0.2, float(st.r) * 1.0)
		flare(p, 14.0, 60.0, Color(HOT, 0.45), 0.12)
		ring(p, float(st.r) * 0.5, float(st.r) * 1.25, 0.32, Color(DEEP.lerp(VIO, 0.5), 0.85), 4.0, SQ, 1)
		# centre stun: chains around the feet of every enemy standing in the sweet spot (true radius)
		var team := int(st.team)
		for u in world.units:
			if u.dead or (team >= 0 and u.team == team) or not u.is_visible_in_tree():
				continue
			if (u.global_position as Vector2).distance_to(p) <= float(st.r):
				stuns[u.net_id] = {"t0": t}
				if u is Champion:
					flare(u.global_position, 6.0, 36.0, Color(HOT, 0.5), 0.15)

	func _curse_tick(v: Unit) -> void:
		var hp := LillyFx.hitpos(v)
		var gp := v.global_position
		var top := gp.y - hp.y
		var rr := clampf(v.radius * 0.7, 10.0, 34.0)
		# curse flames: full on champions; tiny on minions and monsters (a cursed wave must not become a bonfire)
		var champ := v is Champion
		var n := 4 if champ else 2
		var sz := 1.0 if champ else 0.5
		for i in n:
			spawn({"fu": v.net_id, "off": Vector2(randf_range(-rr, rr), 0), "p": gp, "z": randf_range(top * 0.1, top * 1.0),
				"vz": randf_range(40, 70), "g": 0.0, "life": randf_range(0.5, 0.65), "tex": LillyFx.tex("flame"), "s0": randf_range(22, 30) * sz,
				"s1": 10.0 * sz, "c0": Color(VIO, 0.0), "cm": Color(VIO.lerp(HOT, 0.3), 0.95), "c1": Color(DEEP, 0.0), "layer": 2, "aspect": 1.5,
				"delay": i * 0.06})
		if champ:
			smoke(gp + Vector2(randf_range(-rr, rr), 0), top * 0.9, 12.0, 30.0, Color(SMOKE.lerp(DEEP, 0.4), 0.6), 0.8, Vector2.ZERO, 40.0)
			flare(gp, top, 22.0, VIO.lerp(HOT, 0.5), 0.12)

	# --- W ------------------------------------------------------------------
	func _w_draw(c: Unit, d: Dictionary) -> void:
		if c == null:
			return
		var offer: Array = d.get("offer", [])
		if c == world.local_champion and offer.size() >= 2:
			picks[c.net_id] = {"t0": t, "offer": [str(offer[0]), str(offer[1])], "aim": Vector2(d.get("aim", c.global_position)),
				"pick_t": -1.0, "chosen": -1, "sel": [0.0, 0.0]}
		if c.is_visible_in_tree():
			var hand := c.global_position + LillyFx.socket(c, "hand_R")
			flare(hand, 0.0, 40.0, GOLD_HOT, 0.2)
			ring(hand, 4.0, 30.0, 0.3, Color(GOLD, 0.8), 2.0, 1.0, 2)

	func _w_pick(c: Unit, d: Dictionary) -> void:
		if c == null:
			return
		var card := str(d.get("card", ""))
		var st := _lil(c.net_id)
		st.pick_t = t
		var pk = picks.get(c.net_id)
		if pk is Dictionary and float(pk.pick_t) < 0.0:
			var off: Array = pk.offer
			var side := 0 if str(off[0]) == card else 1
			if str(off[0]) == card and str(off[1]) == card:
				side = int(pk.get("last_side", 0))
			pk.pick_t = t
			pk.chosen = side
			# the other card burns away in violet fire; the chosen one flies up over her head
			var other := 1 - side
			var oc: Vector2 = _pick_center(pk, other, 0.0)
			var P := LillyFx.pick_size()
			spawn({"p": oc, "life": 0.55, "kind": "burn", "tex": LillyFx.card_tex(str(off[other])), "size": P * 0.94, "rot": 0.0,
				"layer": 4, "dim": 0.6})
			spawn({"p": _pick_center(pk, side, 1.0), "life": 0.26, "kind": "cfly", "tex": LillyFx.card_tex(card), "cu": c.net_id,
				"to": "over", "s0": P.x * 1.06, "s1": OVERHEAD.x, "layer": 4, "card": card})
			# the name stays a moment where the chosen card was
			spawn({"p": _pick_center(pk, side, 1.0), "life": 0.5, "kind": "cname", "card": card, "layer": 4, "h": P.y * 1.06})
		elif c.is_visible_in_tree():
			var o := _over_center(c)
			flare(o, 0.0, 70.0, GOLD_HOT, 0.28)
			soft(o, 0.0, 80.0, Color(GOLD, 0.6), 0.3, 30.0)

	func _w_load(c: Unit, d: Dictionary) -> void:
		if c == null:
			return
		var card := str(d.get("card", ""))
		var st := _lil(c.net_id)
		st.load_t = t
		if not c.is_visible_in_tree():
			return
		spawn({"p": _over_center(c), "life": 0.14, "kind": "cfly", "tex": LillyFx.card_tex(card, true), "cu": c.net_id, "to": "hand",
			"s0": OVERHEAD.x, "s1": HAND_CARD.x, "layer": 3, "card": card})
		var hand := c.global_position + LillyFx.socket(c, "card", "hit")
		var cc := LillyFx.card_col(card)
		flare(hand, 0.0, 60.0, cc.lerp(HOT, 0.4), 0.25, 0.12)
		soft(hand, 0.0, 70.0, Color(cc, 0.7), 0.35, 24.0, c.net_id, hand - c.global_position, 0.12)
		ring(hand, 6.0, 34.0, 0.3, Color(cc.lerp(HOT, 0.3), 0.9), 2.5, 1.0, 2, 0.12)

	func _w_throw(c: Unit, d: Dictionary) -> void:
		var id := int(d.get("c", d.get("v", -1)))
		throws[id] = {"card": str(d.get("card", "")), "u": int(d.get("u", 0)), "t": t}
		if c == null or not c.is_visible_in_tree():
			return
		var hand := c.global_position + LillyFx.socket(c, "card", "hit")
		var cc := LillyFx.card_col(str(d.get("card", "")))
		flare(hand, 0.0, 50.0, cc.lerp(HOT, 0.5), 0.16)
		soft(hand, 0.0, 60.0, Color(cc, 0.6), 0.2, 20.0)

	func _w_discard(c: Unit, d: Dictionary) -> void:
		var id := int(d.get("c", d.get("v", -1)))
		var st := _lil(id)
		var card := str(d.get("card", ""))
		if c == null or not c.is_visible_in_tree() or card == "":
			return
		var loaded: bool = int(st.get("phase", 0)) == 3
		var at: Vector2 = c.global_position + LillyFx.socket(c, "card") if loaded else _over_center(c)
		var size: Vector2 = HAND_CARD if loaded else OVERHEAD
		spawn({"p": at, "life": 0.6, "kind": "burn", "tex": LillyFx.card_tex(card), "size": size, "rot": 0.0, "layer": 3, "fu": id,
			"off": at - c.global_position})
		smoke(at + Vector2(0, 30), 30.0, 14.0, 34.0, Color(SMOKE, 0.55), 0.9, Vector2.ZERO, 30.0, 1, 0.3)

	func _w_hit(v: Unit) -> void:
		var vid := v.net_id
		if float(poxed.get(vid, -1.0)) > t and t - float(impacts.get(vid, -9.0)) > 0.2:
			# Pox DoT: a sickly bubble burst on the victim
			var hp := LillyFx.hitpos(v)
			var z := v.global_position.y - hp.y
			for i in 2:
				smoke(v.global_position + Vector2(randf_range(-14, 14), 0), z + randf_range(-10, 10), 8.0, 20.0,
					Color(0.36, 0.62, 0.2, 0.55), 0.6, Vector2.ZERO, 30.0)
			mote(v.global_position + Vector2(randf_range(-10, 10), 0), z, 50.0, 8.0, Color(0.6, 1.0, 0.35, 0.9), 0.5)
			return
		if t - float(impacts.get(vid, -9.0)) < 0.2:
			return
		# SawInHalf split damage (and any other card damage): a lilac cut
		var hp2 := LillyFx.hitpos(v)
		spawn({"p": v.global_position, "z": v.global_position.y - hp2.y, "life": 0.22, "kind": "slash", "rot": randf_range(-0.9, -0.5),
			"s0": 34.0, "c0": Color(0.86, 0.75, 1.0), "w": 5.0, "layer": 2})

	func _saw(d: Dictionary) -> void:
		var a: Vector2 = d.get("a", Vector2.ZERO)
		var b: Vector2 = d.get("b", Vector2.ZERO)
		if not _seen(a) and not _seen(b):
			return
		spawn({"p": a, "life": maxf(float(d.get("dur", 0.12)), 0.08), "kind": "sawfly", "a": a, "b": b, "u": int(d.get("u", -1)),
			"layer": 3, "spin": randf() * TAU})

	# --- card impacts -------------------------------------------------------
	func _card_impact(card: String, c: Unit, v: Unit) -> void:
		var hp := LillyFx.hitpos(v)
		var gp := v.global_position
		var z := gp.y - hp.y
		var cc := LillyFx.card_col(card)
		impacts[v.net_id] = t
		soft(gp, z, 90.0, Color(cc, 0.75), 0.25, 30.0)
		flare(gp, z, 64.0, cc.lerp(HOT, 0.6), 0.2)
		match card:
			"murder":
				# a violet-red dagger slash: the blade stabs down through a crescent cut, blood flicks out
				spawn({"p": gp, "z": z, "life": 0.32, "kind": "slash", "rot": -0.75, "s0": 96.0, "c0": cc.lerp(Color(1, 0.6, 0.7), 0.2),
					"w": 14.0, "layer": 2})
				spawn({"p": gp, "z": z, "life": 0.32, "kind": "slash", "rot": -0.75, "s0": 90.0, "c0": Color(0.25, 0.0, 0.08, 0.85),
					"w": 5.0, "layer": 1, "delay": 0.02})
				spawn({"p": gp, "z": z, "life": 0.38, "kind": "dagger", "s0": 64.0, "c0": cc, "layer": 2})
				for i in 7:
					var a := randf_range(-PI * 0.9, -PI * 0.1)
					spawn({"p": gp, "z": z, "v": Vector2(cos(a), 0.0) * randf_range(60, 160), "vz": randf_range(60, 220), "g": 900.0,
						"life": 0.7, "tex": LillyFx.tex("drop"), "s0": randf_range(7, 11), "c0": BLOOD, "c1": Color(BLOOD, 0.0),
						"layer": 1, "aspect": 1.5, "rot": 0.0})
				soft(gp, z, 60.0, Color(DEEP, 0.9), 0.4, 20.0)
			"pox":
				poxed[v.net_id] = t + 5.2
				for i in 10:
					var a := randf() * TAU
					smoke(gp + Vector2(cos(a), sin(a) * 0.5) * randf_range(4, 26), z + randf_range(-20, 20), 20.0, randf_range(46, 64),
						Color(0.3, 0.55, 0.15, 0.6).lerp(Color(0.55, 0.9, 0.3, 0.6), randf()), randf_range(0.9, 1.3),
						Vector2(cos(a), sin(a) * 0.5) * randf_range(40, 90), 14.0)
				for i in 8:
					mote(gp + Vector2(randf_range(-26, 26), 0), z + randf_range(-20, 20), randf_range(30, 70), randf_range(6, 10),
						Color(0.7, 1.0, 0.4, 0.9), randf_range(0.6, 1.0), randf_range(0.0, 0.3))
				ring(gp, 10.0, 70.0, 0.45, Color(0.6, 1.0, 0.35, 0.8), 3.0, SQ, 0)
			"smokestax":
				for i in 12:
					var a := TAU * i / 12.0 + randf_range(-0.2, 0.2)
					smoke(gp + Vector2(cos(a), sin(a) * 0.6) * 8.0, z + randf_range(-16, 16), 18.0, randf_range(48, 66),
						Color(0.34, 0.32, 0.4, 0.7).lerp(Color(0.45, 0.3, 0.6, 0.7), randf()), randf_range(1.0, 1.5),
						Vector2(cos(a), sin(a) * 0.6) * randf_range(110, 180), 20.0)
				# three soot columns: the stacks belching over the stunned victim
				for i in 3:
					var x := (i - 1) * 16.0
					for j in 3:
						smoke(gp + Vector2(x, 0), z + 20.0, 10.0, 34.0, Color(0.16, 0.14, 0.2, 0.6), 1.2, Vector2(x * 0.5, 0), 90.0, 1,
							0.08 + j * 0.25 + i * 0.05)
				ring(gp, 12.0, 80.0, 0.4, Color(0.8, 0.78, 0.9, 0.8), 4.0, SQ, 0)
				for i in 8:
					var a2 := randf() * TAU
					spark(gp, z, Vector2(cos(a2), sin(a2) * 0.6) * randf_range(150, 260), randf_range(40, 180), Color(1.0, 0.7, 0.35), 0.4, 1.8)
			"bloodmoney":
				for i in 14:
					var a := randf_range(-PI, 0.0)
					spawn({"p": gp, "z": z, "v": Vector2(cos(a), sin(a) * 0.3) * randf_range(80, 200), "vz": randf_range(140, 340), "g": 900.0,
						"drag": 0.5, "life": randf_range(0.8, 1.1), "tex": LillyFx.tex("coin"), "s0": randf_range(11, 15), "s1": 11.0,
						"rot": 0.0, "tumble": randf_range(8, 16), "ph": randf() * TAU, "c0": GOLD_HOT, "cm": GOLD, "c1": Color(GOLD, 0.0),
						"layer": 1, "bounce": 0.35, "kind": "coin"})
				for i in 6:
					flare(gp + Vector2(randf_range(-24, 24), 0), z + randf_range(-24, 24), randf_range(20, 32), GOLD_HOT, 0.3, randf() * 0.15)
				spawn({"p": gp, "life": 0.6, "kind": "fountain", "u": v.net_id, "layer": 1, "delay": 0.12, "z0": z})
			"exsanguinate":
				var cid := c.net_id if c != null else -1
				for i in 3:
					spawn({"p": gp, "life": 0.7, "kind": "ribbon", "a": v.net_id, "b": cid, "side": (i - 1) * 46.0 + randf_range(-10, 10),
						"layer": 1, "delay": i * 0.06, "ph": randf() * TAU})
				for i in 8:
					var a := randf() * TAU
					spawn({"p": gp, "z": z, "v": Vector2(cos(a), sin(a) * 0.4) * randf_range(40, 120), "vz": randf_range(40, 180), "g": 900.0,
						"life": 0.6, "tex": LillyFx.tex("drop"), "s0": randf_range(6, 9), "c0": PLUM_BLOOD, "c1": Color(PLUM_BLOOD, 0.0),
						"layer": 1, "aspect": 1.5, "rot": 0.0})
				soft(gp, z, 70.0, Color(PLUM_BLOOD.lerp(VIO, 0.3), 0.8), 0.35, 20.0)
			"sawinhalf":
				var tx := LillyFx.card_tex(card)
				for side in 2:
					var sx := -1.0 if side == 0 else 1.0
					spawn({"p": gp, "z": z, "v": Vector2(sx * 170.0, -20.0), "vz": 140.0, "g": 520.0, "drag": 1.0, "life": 0.6,
						"kind": "half", "tex": tx, "side": side, "rot": sx * 0.1, "av": sx * 7.0, "s0": 30.0, "layer": 3})
				spawn({"p": gp, "z": z, "life": 0.26, "kind": "slash", "rot": 0.0, "s0": 74.0, "c0": HOT, "w": 4.0, "layer": 2, "straight": true})
				for i in 8:
					spark(gp, z, Vector2(randf_range(-260, 260), randf_range(-40, 40)), randf_range(0, 120), cc.lerp(HOT, 0.4), 0.35, 1.6)

	# --- E ------------------------------------------------------------------
	func _e_line(d: Dictionary) -> void:
		lines.append({"p": Vector2(d.get("p", Vector2.ZERO)), "dir": Vector2(d.get("dir", Vector2.RIGHT)).normalized(),
			"len": float(d.get("len", 1400.0)), "w": float(d.get("w", 220.0)), "t0": t, "dur": float(d.get("dur", 0.5)), "hit": -1.0,
			"acc": 0.0})

	func _e_hit(d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
		var st: Dictionary = {}
		for s in lines:
			if float(s.hit) < 0.0 and (s.dir as Vector2).dot(dir) > 0.98 and (s.p as Vector2).distance_to(p) < 80.0:
				st = s
		if st.is_empty():
			st = {"p": p, "dir": dir, "len": float(d.get("len", 1400.0)), "w": float(d.get("w", 220.0)), "t0": t - 0.5, "dur": 0.5,
				"hit": -1.0, "acc": 0.0}
			lines.append(st)
		st.hit = t
		var L: float = st.len
		var W: float = st.w
		var o := dir.orthogonal()
		# 12 big bony spectral hands burst from the ground along the line (staggered out from her), each victim gets
		# its own 1-2 more right at its feet (_e_victim): <= 20 in all, varied size, tilt and timing (R1 V-P1-3)
		st.hands = 0
		var n := 12
		for i in n:
			var s := (i + randf_range(0.1, 0.9)) / n
			var at: Vector2 = Vector2(st.p) + dir * L * s + o * randf_range(-0.4, 0.4) * W
			if not _seen(at):
				continue
			_spawn_hand(at, s * 0.26 + randf() * 0.14, signf((at - Vector2(st.p)).dot(o)))
			if i % 2 == 0:
				smoke(at, 2.0, 18.0, 50.0, Color(GRAVE.lerp(EARTH, 0.5), 0.6), randf_range(0.8, 1.2), Vector2(randf_range(-30, 30), 0), 30.0, 1, s * 0.22)
			if i % 3 == 0:
				bits(at, 2.0, 2, "clod", EARTH.lerp(DIRT, 0.5), 80.0, 220.0, 8.0, 0.6)
		lines_hit = st
		# victims whose hit event came in just before the strike event
		for pv in e_pend:
			if t - float(pv[1]) < 0.15:
				var vu := LillyFx.unit(pv[0])
				if vu != null:
					_victim_hands(vu)
		e_pend.clear()

	## side: which side of the E centre line the hand stands on (+-1; 0 = at a victim): it leans out over that side,
	## so the rows never stand up straight like sprouts. Every other hand leans hard (>= 0.45 rad), the rest 0.18-0.45;
	## the claw beat adds up to 0.3 more towards the side its fingers curl to (review R2 V-P1-9).
	func _spawn_hand(at: Vector2, delay: float, side := 0.0) -> void:
		hand_n += 1
		var sc := randf_range(0.7, 1.3)
		var mag := randf_range(0.45, 0.8) if hand_n % 2 == 0 else randf_range(0.18, 0.45)
		var sg := side if side != 0.0 else (1.0 if randf() < 0.5 else -1.0)
		# the fingers curl over to the side it leans to (a raking hook); a few hard-leaning ones curl back against it
		var flip := sg < 0.0
		if mag >= 0.45 and randf() < 0.3:
			flip = not flip
		spawn({"p": at, "life": randf_range(0.75, 1.05), "kind": "hand", "s0": 92.0 * sc, "flip": flip,
			"rot": sg * mag, "delay": delay, "layer": 1, "dual": true, "ph": randf() * TAU, "keep": true,
			"gc": randf(), "cb": randf_range(0.12, 0.24)})

	func _e_victim(v: Unit) -> void:
		var hp := LillyFx.hitpos(v)
		var z := v.global_position.y - hp.y
		# the hands concentrate on the units hit: 1-2 grab at its feet (<= 8 extra per cast)
		if not lines_hit.is_empty() and lay_t_ok(lines_hit):
			_victim_hands(v)
		else:
			if e_pend.size() > 16:
				e_pend.clear()
			e_pend.append([v.net_id, t])
		soft(v.global_position, z, 50.0, Color(GRN, 0.4), 0.25, 20.0)
		flare(v.global_position, z, 30.0, Color(GRN_HOT, 0.6), 0.16)
		for i in 3:
			smoke(v.global_position + Vector2(randf_range(-14, 14), 0), 4.0, 14.0, 34.0, Color(GRAVE, 0.6), 0.8, Vector2.ZERO, 24.0)

	func _victim_hands(v: Unit) -> void:
		if int(lines_hit.get("hands", 0)) >= 8 or not v.is_visible_in_tree():
			return
		var nh := 2 if v is Champion else 1
		for i in nh:
			var off := Vector2(randf_range(-1, 1) * clampf(v.radius, 14.0, 40.0), randf_range(-4, 8))
			_spawn_hand(v.global_position + off, randf_range(0.0, 0.12))
		lines_hit.hands = int(lines_hit.get("hands", 0)) + nh

	func lay_t_ok(ln: Dictionary) -> bool:
		return t - float(ln.get("hit", -9.0)) < 0.3

	func _hunt(d: Dictionary) -> void:
		var id := int(d.get("u", -1))
		if LillyFx.unit(id) == null:
			return
		hunts[id] = {"t0": t, "until": t + float(d.get("dur", 8.0))}

	# --- R ------------------------------------------------------------------
	func _r_mark(c: Unit, d: Dictionary) -> void:
		var id := int(d.get("u", -1))
		var u := LillyFx.unit(id)
		if u == null:
			return
		var ally: bool = c != null and u.team == c.team
		if d.has("team"):
			ally = u.team == int(d.team)
		rmarks[id] = {"t0": t, "until": t + float(d.get("dur", 8.0 if not ally else 4.0)), "ally": ally, "c": c.net_id if c != null else -1,
			"pulse": 0.0, "dur": float(d.get("dur", 8.0 if not ally else 4.0))}
		if c != null and c.is_visible_in_tree():
			spawn({"p": c.global_position, "life": 0.5, "kind": "lash", "a": c.net_id, "b": id, "ally": ally, "layer": 1, "dual": true})
		if u.is_visible_in_tree():
			var hp := LillyFx.hitpos(u)
			var col := GOLD_HOT if ally else HOT
			flare(u.global_position, u.global_position.y - hp.y, 50.0, Color(col, 0.7), 0.2, 0.12)
			soft(u.global_position, u.global_position.y - hp.y, 80.0, Color(GOLD if ally else VIO, 0.4), 0.3, 40.0, -1, Vector2.ZERO, 0.12)

	func _r_tick(v: Unit) -> void:
		var st = rmarks.get(v.net_id)
		var hp := LillyFx.hitpos(v)
		var z := v.global_position.y - hp.y
		if st is Dictionary:
			st.pulse = 1.0
			var rx := _ring_r(v)
			for i in 5:
				var a := randf() * TAU
				var at := Vector2(cos(a) * rx, sin(a) * rx * 0.36)
				spark(v.global_position + at, z + randf_range(-20, 20), at.normalized() * randf_range(140, 240), randf_range(20, 120),
					VIO.lerp(HOT, 0.5), 0.3, 1.8)
		flare(v.global_position, z, 30.0, HOT, 0.14)

	func _ring_r(u: Unit) -> float:
		var w := u.radius
		if u.sprite != null:
			w = maxf(w, 28.0)
		return clampf(w * 1.05 + 10.0, 26.0, 90.0)

	## R kill: the marked victim rises as her thrall (review R2 V-P1-8: no white-green bloom). Led by the R chains
	## snapping off the corpse and dark smoke; the light stays inside the R sigil radius (`_ring_r`), one short small
	## core (alpha <= 0.55, full <= 0.1 s), a narrow dim grave light, all on the fx canvases under the unit overlay.
	## The engine's stock champion death flash (white, radius x3) is taken back first (see `_tame_stock_death`).
	func _thrall(c: Unit, d: Dictionary) -> void:
		var id := int(d.get("u", -1))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var r: float = maxf(float(d.get("r", 30.0)), 20.0)
		thralls[id] = {"t0": t, "c": int(d.get("c", -1)), "dur": float(d.get("dur", 45.0)), "p": p, "r": r, "acc": 0.0}
		_tame_stock_death(p)
		if not _seen(p):
			return
		var rs := clampf(r * 1.05 + 10.0, 26.0, 90.0)     # the R sigil radius (same as `_ring_r`)
		var R := rs * 1.15
		var cracks: Array = []
		for i in 6:
			var a := TAU * (i + randf_range(-0.2, 0.2)) / 6.0
			var pts := PackedVector2Array([Vector2(cos(a), sin(a) * SQ) * R * 0.3])
			var cur := 0.3 * R
			var L := R * randf_range(0.8, 1.0)
			while cur < L:
				cur += randf_range(7.0, 12.0)
				var aa := a + randf_range(-0.3, 0.3)
				pts.append(Vector2(cos(aa), sin(aa) * SQ) * cur)
			cracks.append(pts)
		spawn({"p": p, "life": 2.2, "kind": "crack", "cracks": cracks, "r": R * 0.87, "col": DEEP.lerp(VIO, 0.4), "layer": 0, "rune": true})
		var h := 70.0
		var tu := LillyFx.any_unit(id)
		if tu != null:
			h = clampf(LillyFx.body_h(tu), 50.0, 120.0)
		# the binding chains snap: heavy links fly off the corpse (normal blend, dark outlined texture)
		for i in 12:
			var a := TAU * (i + randf_range(-0.3, 0.3)) / 12.0
			spawn({"p": p, "z": h * randf_range(0.25, 0.75), "v": Vector2(cos(a), sin(a) * SQ) * randf_range(110, 200), "vz": randf_range(60, 180),
				"g": 760.0, "drag": 1.4, "life": randf_range(0.55, 0.8), "tex": LillyFx.tex("link"), "s0": 15.0, "s1": 12.0,
				"rot": randf() * TAU, "av": randf_range(-12, 12), "c0": CHAIN_C, "cm": CHAIN_C.lerp(VIO, 0.35), "c1": Color(DEEP, 0.0),
				"layer": 1, "aspect": 0.66, "kind": "bone", "bounce": 0.3})
		# dark smoke rolling out from the body along the ground (a ring, never a ball over the corpse)
		for i in 8:
			var a := TAU * (i + randf()) / 8.0
			var dv := Vector2(cos(a), sin(a) * SQ)
			smoke(p + dv * rs * randf_range(0.35, 0.6), randf_range(4.0, 16.0), 18.0, 46.0, Color(SMOKE.lerp(DEEP, randf() * 0.35), 0.5),
				randf_range(0.9, 1.4), dv * randf_range(40.0, 70.0), randf_range(14, 34), 1, randf() * 0.12)
		ring(p, rs * 0.4, rs * 1.0, 0.45, Color(SMOKE, 0.7), 6.0, SQ, 1)
		ring(p, rs * 0.3, rs * 0.95, 0.35, Color(DEEP.lerp(VIO, 0.5), 0.6), 2.5, SQ, 2, 0.04)
		# one short small core at the chest (inside the sigil) and a narrow dim grave light (violet, green only at its heart)
		flare(p, h * 0.5, minf(rs * 0.8, 44.0), Color(VIO.lerp(HOT, 0.3), 0.55), 0.18)
		soft(p, h * 0.45, rs * 0.9, Color(DEEP.lerp(VIO, 0.4), 0.3), 0.3, rs * 1.0)
		spawn({"p": p, "life": 0.6, "kind": "beam", "s0": rs * 0.55, "h": h * 1.3, "c0": DEEP.lerp(VIO, 0.45), "core": VIO.lerp(GRN, 0.35), "layer": 2})
		for i in 6:
			mote(p + Vector2(randf_range(-rs, rs) * 0.5, 0), randf_range(0, 16), randf_range(50, 110), randf_range(6, 9), Color(GRN, 0.7),
				randf_range(0.6, 1.0), 0.15 + randf() * 0.35)

	## The engine's stock champion death (fx_player `death` "champion": a white additive flash radius x3, a light smoke,
	## coloured debris + white sparks) plays in the same frame just before the thrall event. When the victim rises as
	## her thrall that bloom is the wrong read (review R2 V-P1-8), so the pieces just added at the victim's spot are
	## taken back: the glow flash and the additive sparks are removed, the smoke is halved and darkened. Stock nodes elsewhere are
	## never touched (the match is: added in the last few children of fx_layer, at this exact position).
	func _tame_stock_death(p: Vector2) -> void:
		if world == null or world.fx_layer == null:
			return
		var kids := world.fx_layer.get_children()
		var n := kids.size()
		for i in range(n - 1, maxi(n - 12, 0) - 1, -1):
			var k = kids[i]
			if not (k is Node2D) or (k as Node2D).position.distance_to(p) > 2.0 or k.is_queued_for_deletion():
				continue
			if k is Sprite2D and (k as Sprite2D).material != null:
				k.queue_free()                       # the white glow flash
			elif k is CPUParticles2D:
				if (k as CPUParticles2D).material != null:
					k.queue_free()                   # additive white sparks
				else:
					(k as CPUParticles2D).color = Color(SMOKE.lerp(PLUM, 0.5), 0.9)
			elif k is AnimatedSprite2D:
				# the stock smoke puff (scale radius/30, a ball over the whole body): half size, dark and thin
				(k as AnimatedSprite2D).scale *= 0.5
				(k as AnimatedSprite2D).modulate = Color(0.3, 0.22, 0.38, 0.55)

	func _thrall_cast(d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		if not _seen(p):
			return
		var r: float = maxf(float(d.get("r", 30.0)), 20.0)
		ring(p, r, r * 2.2, 0.4, Color(VIO, 0.7), 3.0, SQ, 2)
		spawn({"p": p, "life": 0.5, "kind": "sigil", "sig": "diamond", "s0": 16.0, "s1": 22.0, "z": r * 2.4, "c0": Color(VIO.lerp(HOT, 0.5), 0.9), "c1": Color(VIO, 0.0),
			"layer": 2, "rot": 0.0})
		for i in 4:
			smoke(p + Vector2(randf_range(-r, r), 0), 4.0, 14.0, 40.0, Color(SMOKE, 0.55), 0.8, Vector2.ZERO, 40.0)

	func _revive(d: Dictionary) -> void:
		var id := int(d.get("u", -1))
		var u := LillyFx.any_unit(id)
		var p: Vector2 = u.global_position if u != null else Vector2(d.get("p", Vector2.ZERO))
		var st = revives.get(id)
		if st is Dictionary and t - float(st.t0) > 1.5:
			revives.erase(id)
			_revive_burst(p, u)
			return
		revives[id] = {"t0": t}
		if _seen(p):
			flare(p, 50.0, 120.0, GOLD_HOT, 0.3)
			ring(p, 80.0, 10.0, 0.35, Color(GOLD_HOT, 0.9), 4.0, SQ, 2)

	func _revive_burst(p: Vector2, u: Unit) -> void:
		if not _seen(p):
			return
		var h := LillyFx.body_h(u) if u != null else 80.0
		flare(p, h * 0.5, 180.0, Color.WHITE, 0.3)
		soft(p, h * 0.5, 260.0, Color(GOLD, 0.8), 0.5, 60.0)
		spawn({"p": p, "life": 0.8, "kind": "beam", "s0": 70.0, "h": 260.0, "c0": GOLD, "core": GOLD_HOT, "layer": 2})
		ring(p, 20.0, 160.0, 0.5, Color(GOLD_HOT, 0.95), 5.0, SQ, 2)
		ring(p, 10.0, 110.0, 0.6, Color(1, 1, 1, 0.8), 3.0, SQ, 2, 0.08)
		for i in 18:
			var a := randf() * TAU
			spawn({"p": p, "z": h * randf_range(0.2, 0.9), "v": Vector2(cos(a), sin(a) * SQ) * randf_range(140, 300), "vz": randf_range(80, 260),
				"g": 700.0, "drag": 1.2, "life": randf_range(0.7, 1.0), "tex": LillyFx.tex("link"), "s0": 14.0, "s1": 10.0,
				"rot": randf() * TAU, "av": randf_range(-10, 10), "c0": GOLD_HOT, "cm": Color(1.0, 0.95, 0.8), "c1": Color(GOLD, 0.0),
				"layer": 1, "aspect": 0.66, "kind": "bone"})
		for i in 10:
			mote(p + Vector2(randf_range(-40, 40), 0), randf_range(0, h), randf_range(80, 160), randf_range(8, 12), Color(GOLD_HOT, 0.9),
				randf_range(0.6, 1.0))

	func _order(d: Dictionary) -> void:
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var attack: bool = bool(d.get("attack", false))
		var tid := int(d.get("u", 0))
		if attack and tid != 0:
			spawn({"p": p, "life": 0.9, "kind": "target", "fu": tid, "layer": 2})
		else:
			spawn({"p": p, "life": 0.8, "kind": "osigil", "layer": 0})
		var z := LillyFx.unit(d.get("z", -1))
		if z != null:
			spawn({"p": z.global_position, "life": 0.3, "kind": "tline", "a": z.net_id, "b": p, "bu": tid if attack else 0, "layer": 2})

	# ---------------------------------------------------------------- states --
	func _lil(id: int) -> Dictionary:
		if not lil.has(id):
			lil[id] = {"dead": false, "rc": false, "rc_t0": 0.0, "phase": 0, "card": "", "pick_t": -9.0, "load_t": -9.0,
				"smoke": 0.0, "pop": -9.0}
		return lil[id]

	func _seen(p: Vector2) -> bool:
		if world == null or world.fog == null or not world.fog.enabled:
			return true
		return world.fog.point_visible(p, world.local_team)

	## The held card's centre over her head (bobbing), in world coordinates: above her health bar and above the crest
	## tip (`crest` socket + a margin), so it never covers her face.
	func _over_center(c: Unit) -> Vector2:
		var bob := sin(t * 2.6 + float(c.net_id)) * 3.0
		var bottom := minf(c.bar_top() - 14.0 - LillyFx._lift(c), LillyFx.socket(c, "crest").y - 16.0)
		return c.global_position + Vector2(0, bottom - OVERHEAD.y * 0.5 + bob)

	## Pick UI: card i's centre; `lift` 0..1 raises the selected card. The pair sits above the press point.
	func _pick_center(pk: Dictionary, i: int, lift: float) -> Vector2:
		var base: Vector2 = pk.aim
		var P := LillyFx.pick_size()
		var gap := P.x * 0.09
		return base + Vector2((-1.0 if i == 0 else 1.0) * (P.x * 0.5 + gap), -P.y * 0.5 - P.y * 0.3 - P.y * 0.1 * lift)

	func _update_states(delta: float) -> void:
		_update_projectiles(delta)
		# Lillys: card phase, death, recall
		for c in world.champions.values():
			if not (c is Champion) or str(c.char_id) != CHAR:
				continue
			var st := _lil(c.net_id)
			if c.dead:
				if not bool(st.dead):
					st.dead = true
					_death(c)
				st.rc = false
				continue
			st.dead = false
			st.phase = int(c.counters.get("lilly_phase", 0.0))
			st.card = LillyFx.card_of(int(c.counters.get("lilly_card", 0.0)))
			var rc: bool = (int(c.flags) & Unit.F_RECALL) != 0
			if rc and not bool(st.rc):
				st.rc = true
				st.rc_t0 = t
			elif not rc and bool(st.rc):
				st.rc = false
				_recall_end(c.net_id)
				var done := float(c.get("recall_timer") if c.get("recall_timer") != null else 0.0) <= 0.0 and t - float(st.rc_t0) > 7.5
				if t - float(st.rc_t0) > 0.3 and c.is_visible_in_tree() and not done:
					_throne_break(c)
			if bool(st.rc):
				_recall_sink(c, t - float(st.rc_t0), delta)
			if bool(st.rc) and c.is_visible_in_tree():
				st.smoke = float(st.smoke) + delta
				while float(st.smoke) > 0.09:
					st.smoke = float(st.smoke) - 0.09
					var a := randf() * TAU
					smoke(c.global_position + Vector2(cos(a) * randf_range(10, 60), sin(a) * randf_range(4, 24)), 2.0, 18.0, 46.0,
						Color(SMOKE, 0.6), randf_range(1.2, 1.8), Vector2(cos(a), 0) * 12.0, randf_range(12, 30), 1)
		# pick UI: remember the side the cursor is on (the kit picks it on release)
		for id in picks.keys():
			var pk: Dictionary = picks[id]
			var c2 := LillyFx.unit(id)
			if c2 == null or (float(pk.pick_t) < 0.0 and int(_lil(id).phase) != 1 and t - float(pk.t0) > 0.3) \
					or (float(pk.pick_t) >= 0.0 and t - float(pk.pick_t) > 0.7):
				picks.erase(id)
				continue
			if float(pk.pick_t) < 0.0:
				var m: Vector2 = LillyFx.mouse_override if LillyFx.mouse_override != Vector2.INF else ui.get_global_mouse_position()
				var right: bool = m.x >= Vector2(pk.aim).x
				pk.last_side = 1 if right else 0
				var sel: Array = pk.sel
				for i in 2:
					var want := 1.0 if (i == 1) == right else 0.0
					sel[i] = move_toward(float(sel[i]), want, delta * 9.0)
		# marks, hunts, R marks, stuns, poxes
		for dic in [marks, hunts]:
			for id in dic.keys():
				var u := LillyFx.unit(id)
				if u == null or t > float(dic[id].until):
					dic.erase(id)
		for id in poxed.keys():
			if float(poxed[id]) < t:
				poxed.erase(id)
		for id in stuns.keys():
			var u2 := LillyFx.unit(id)
			var el := t - float(stuns[id].t0)
			if u2 == null or el > 1.4 or (el > 0.2 and (int(u2.flags) & Unit.F_STUN) == 0):
				stuns.erase(id)
		for id in rmarks.keys():
			var st2: Dictionary = rmarks[id]
			st2.pulse = maxf(float(st2.pulse) - delta * 5.0, 0.0)
			var u3 := LillyFx.unit(id)
			if u3 == null or t > float(st2.until):
				if u3 != null and u3.is_visible_in_tree():
					_chains_fall(u3, bool(st2.ally))
				rmarks.erase(id)
		for id in revives.keys():
			var rv: Dictionary = revives[id]
			if t - float(rv.t0) > 4.6:
				revives.erase(id)
		# thralls: alive for `dur`; their aura follows the unit
		for id in thralls.keys():
			var th: Dictionary = thralls[id]
			var u4 := LillyFx.any_unit(id)
			if u4 == null or u4.dead:
				if u4 != null and u4.is_visible_in_tree():
					for i in 6:
						var a5 := randf() * TAU
						smoke(u4.global_position + Vector2(cos(a5), sin(a5) * 0.5) * 30.0, randf_range(10, 70), 16.0, 44.0, Color(SMOKE.lerp(DEEP, 0.5), 0.45), 1.2,
							Vector2(cos(a5), sin(a5) * 0.5) * 60.0, 30.0)
					_chains_fall(u4, false)
				if u4 != null and u4.sprite != null:
					u4.sprite.self_modulate = Color.WHITE
				thralls.erase(id)
				continue
			if u4.sprite != null:
				u4.sprite.self_modulate = Color(0.8, 0.86, 0.78).lerp(Color.WHITE, clampf(1.0 - (t - float(th.t0)) / 1.0, 0.0, 1.0))
			th.acc = float(th.acc) + delta
			if u4.is_visible_in_tree() and float(th.acc) > 0.22:
				th.acc = 0.0
				smoke(u4.global_position + Vector2(randf_range(-u4.radius, u4.radius), randf_range(-6, 6)), 2.0, 16.0, 40.0,
					Color(SMOKE.lerp(DEEP, 0.35), 0.5), 1.1, Vector2(randf_range(-16, 16), 0), 14.0, 1)
		# Q crosses and E lines
		var i := 0
		while i < xs.size():
			var x: Dictionary = xs[i]
			var end := float(x.hit) + 1.3 if float(x.hit) >= 0.0 else float(x.t0) + float(x.dur) + 0.4
			if t > end:
				xs.remove_at(i)
				continue
			i += 1
		i = 0
		while i < lines.size():
			var ln: Dictionary = lines[i]
			var end2 := float(ln.hit) + 0.9 if float(ln.hit) >= 0.0 else float(ln.t0) + float(ln.dur) + 0.5
			if t > end2:
				lines.remove_at(i)
				continue
			if float(ln.hit) < 0.0:
				_grave_light(ln, delta)
			i += 1
		_update_zombies(delta)

	## E channel: green grave light rising out of the line as the chain-light races along it.
	func _grave_light(ln: Dictionary, delta: float) -> void:
		var el := t - float(ln.t0)
		var head := LillyFx.ease_out(clampf(el / 0.28, 0.0, 1.0)) * float(ln.len)
		ln.acc = float(ln.acc) + delta * 45.0
		var dir: Vector2 = ln.dir
		var o := dir.orthogonal()
		while float(ln.acc) >= 1.0:
			ln.acc = float(ln.acc) - 1.0
			var at: Vector2 = Vector2(ln.p) + dir * randf_range(0.0, head) + o * randf_range(-0.45, 0.45) * float(ln.w)
			if _seen(at):
				mote(at, 0.0, randf_range(40, 90), randf_range(6, 10), Color(VIO.lerp(HOT, 0.25), 0.75), randf_range(0.45, 0.7))

	func _update_zombies(delta: float) -> void:
		_zscan -= delta
		if _zscan <= 0.0:
			_zscan = 0.3
			for dic in [clawed, impacts]:
				for id in (dic as Dictionary).keys():
					if t - float(dic[id]) > 2.0:
						dic.erase(id)
			zombies.clear()
			for u in world.units:
				if u is LillyZombie and not u.dead:
					zombies.append(u)
		tethers.clear()
		for z in zombies:
			if not is_instance_valid(z) or z.dead or not bool(z.hunting) or not z.is_visible_in_tree():
				continue
			# eye streaks: red-orange embers trailing from the eyes of every hunting zombie
			var acc := float(zacc.get(z.net_id, 0.0)) + delta
			if acc > 0.16:
				acc = 0.0
				var eyes := LillyFx.zombie_eyes(z)
				var ep: Vector2 = eyes[0] if eyes.size() > 0 else LillyFx.headpos(z)
				var away := Vector2.from_angle(z.face_angle + PI) if z.sprite != null else Vector2(-signf(z.facing), 0.0)
				spawn({"p": Vector2(ep.x, z.global_position.y), "z": z.global_position.y - ep.y, "life": 0.3, "kind": "ember",
					"tex": LillyFx.tex("glow"), "s0": 7.0, "s1": 1.5, "v": away * 60.0, "c0": Color(EMBER, 0.85), "c1": Color(EMBER, 0.0), "layer": 2})
			zacc[z.net_id] = acc
			# a short-lived thin tether toward the hunted enemy, only in the first second after E (review P1-5)
			if hunts.is_empty():
				continue
			var best: Unit = null
			var bd := INF
			for id in hunts:
				if t - float(hunts[id].t0) > 1.2:
					continue
				var h := LillyFx.unit(id)
				if h == null or h.team == z.team:
					continue
				var dd: float = (h.global_position as Vector2).distance_squared_to(z.global_position)
				if dd < bd:
					bd = dd
					best = h
			if best != null:
				tethers.append([z, best, 1.0 - clampf((t - float(hunts[best.net_id].t0) - 0.7) / 0.5, 0.0, 1.0)])

	## Recall: her zombies sink into violet grave-mist over the recall's last second (they recall with her; no pop).
	func _recall_sink(c: Champion, el: float, delta: float) -> void:
		var rt = c.get("recall_timer")
		var left := float(rt) if rt != null and float(rt) > 0.0 else 8.5 - el
		if left > 1.05:
			return
		var k := clampf(1.0 - left, 0.0, 1.0)
		for z in zombies:
			if not is_instance_valid(z) or z.dead or z.team != c.team:
				continue
			var own := int(zown.get(z.net_id, -1))
			if own == -1 and z.get("owner_unit") is Unit:
				own = (z.owner_unit as Unit).net_id
			if own != c.net_id:
				continue
			var sk: Dictionary = sinks.get(z.net_id, {"acc": 0.0, "c": c.net_id})
			sinks[z.net_id] = sk
			if z.sprite != null:
				z.sprite.self_modulate = Color(0.75, 0.62, 1.0, 1.0).lerp(Color(0.4, 0.25, 0.7, 0.1), k)
			if not z.is_visible_in_tree():
				continue
			sk.acc = float(sk.acc) + delta
			if float(sk.acc) > 0.12:
				sk.acc = 0.0
				smoke(z.global_position + Vector2(randf_range(-14, 14), randf_range(-4, 4)), 2.0, 14.0, 34.0, Color(SMOKE.lerp(DEEP, 0.5), 0.6),
					0.9, Vector2(randf_range(-10, 10), 0), 20.0, 1, 0.0, -2)
				mote(z.global_position + Vector2(randf_range(-12, 12), 0), randf_range(4, 30), randf_range(30, 70), 6.0, Color(VIO, 0.8), 0.5)

	func _recall_end(c_id: int) -> void:
		for zid in sinks.keys():
			if int(sinks[zid].c) != c_id:
				continue
			var z := LillyFx.any_unit(zid)
			if z != null and z.sprite != null:
				z.sprite.self_modulate = Color.WHITE
			sinks.erase(zid)

	func _death(c: Champion) -> void:
		if not c.is_visible_in_tree():
			return
		var hd := c.global_position + LillyFx.socket(c, "veil")
		var ch := c.global_position + LillyFx.socket(c, "chest")
		for i in 4:
			flare(hd + Vector2(randf_range(-8, 8), randf_range(-4, 4)), 0.0, randf_range(26, 40), SILVER, 0.25, i * 0.12)
		soft(ch, 0.0, 80.0, Color(VIO, 0.5), 0.9, 20.0)
		for i in 10:
			smoke(c.global_position + Vector2(randf_range(-24, 24), randf_range(-6, 6)), randf_range(10, 90), 18.0, 54.0,
				Color(SMOKE.lerp(DEEP, randf() * 0.5), 0.6), randf_range(1.6, 2.2), Vector2(randf_range(-20, 20), 0), randf_range(30, 60), 1, i * 0.05)
		for i in 6:
			spawn({"p": Vector2(hd.x, c.global_position.y), "z": c.global_position.y - hd.y, "v": Vector2(randf_range(-60, 60), randf_range(-10, 10)),
				"vz": randf_range(40, 140), "g": 700.0, "life": 1.0, "tex": LillyFx.tex("link"), "s0": 10.0, "rot": randf() * TAU,
				"av": randf_range(-8, 8), "c0": SILVER, "cm": SILVER, "c1": Color(SILVER, 0.0), "layer": 1, "aspect": 0.66, "bounce": 0.3})

	func _throne_break(c: Champion) -> void:
		var p := c.global_position
		bits(p + Vector2(0, -6), 50.0, 9, "bone", BONE, 120.0, 160.0, 16.0, 0.9, 1, 0.43)
		for i in 6:
			smoke(p + Vector2(randf_range(-40, 40), -6), randf_range(10, 70), 18.0, 46.0, Color(SMOKE, 0.6), 1.0, Vector2.ZERO, 20.0)

	func _chains_fall(u: Unit, ally: bool) -> void:
		var hp := LillyFx.hitpos(u)
		var col := GOLD_HOT if ally else Color(0.82, 0.7, 1.0)
		for i in 6:
			var a := randf() * TAU
			spawn({"p": u.global_position + Vector2(cos(a), sin(a) * 0.4) * _ring_r(u), "z": u.global_position.y - hp.y,
				"v": Vector2(cos(a), sin(a) * 0.4) * randf_range(30, 80), "vz": randf_range(0, 80), "g": 700.0, "life": 0.8,
				"tex": LillyFx.tex("link"), "s0": 11.0, "rot": randf() * TAU, "av": randf_range(-8, 8), "c0": col, "cm": col,
				"c1": Color(col, 0.0), "layer": 1, "aspect": 0.66, "bounce": 0.3})

	func _burn_embers(q: Dictionary, delta: float) -> void:
		var f := clampf(float(q.t) / float(q.life), 0.0, 1.0)
		var size: Vector2 = q.size
		var c: Vector2 = q.p
		var y := c.y + size.y * 0.5 - size.y * f
		q.eacc = float(q.get("eacc", 0.0)) + delta * 60.0
		while float(q.eacc) >= 1.0:
			q.eacc = float(q.eacc) - 1.0
			spawn({"p": Vector2(c.x + randf_range(-0.5, 0.5) * size.x, y), "z": 0.0, "v": Vector2(randf_range(-30, 30), randf_range(-80, -30)),
				"drag": 1.5, "life": randf_range(0.3, 0.5), "kind": "ember", "tex": LillyFx.tex("glow"), "s0": randf_range(5, 9), "s1": 1.0,
				"c0": Color(VIO.lerp(HOT, 0.5), 1.0), "c1": Color(VIO, 0.0), "layer": 2})

	## BloodMoney: if the victim died to the card, a fountain of coins jets up from it for half a second.
	func _fountain(q: Dictionary, delta: float) -> void:
		if float(q.t) < 0.0:
			return
		if not q.has("dead"):
			var u := LillyFx.any_unit(q.get("u", -1))
			q.dead = u == null or u.dead
			if bool(q.dead):
				flare(q.p, float(q.z0), 90.0, GOLD_HOT, 0.3)
				ring(q.p, 10.0, 90.0, 0.5, Color(GOLD_HOT, 0.9), 4.0, SQ, 2)
		if not bool(q.dead):
			return
		q.facc = float(q.get("facc", 0.0)) + delta * 70.0
		while float(q.facc) >= 1.0:
			q.facc = float(q.facc) - 1.0
			var a := randf() * TAU
			spawn({"p": q.p, "z": float(q.z0) * 0.5, "v": Vector2(cos(a), sin(a) * 0.4) * randf_range(30, 110), "vz": randf_range(380, 560),
				"g": 1000.0, "life": randf_range(0.9, 1.2), "tex": LillyFx.tex("coin"), "s0": randf_range(11, 15), "s1": 11.0, "rot": 0.0,
				"tumble": randf_range(8, 16), "ph": randf() * TAU, "c0": GOLD_HOT, "cm": GOLD, "c1": Color(GOLD, 0.0), "layer": 1,
				"bounce": 0.3, "kind": "coin"})
			if randf() < 0.3:
				flare(q.p + Vector2(randf_range(-20, 20), 0), randf_range(30, 120), randf_range(18, 28), GOLD_HOT, 0.25)


# ================================================================= canvas ===

class LCanvas extends Node2D:
	var lay: LLayer
	var which := 0
	var _ts := 0

	func _mark(name: String) -> void:
		if not LillyFx.profile:
			return
		var now := Time.get_ticks_usec()
		LillyFx.sub[name] = int(LillyFx.sub.get(name, 0)) + now - _ts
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
			_ground_states()
			_mark("g_states")
		for q in lay.buckets[which]:
			_part(q)
		_mark("parts%d" % which)
		if which == 1:
			_body_states()
			_mark("b_states")
		elif which == 2:
			_glow_states()
			_mark("gl_states")
		elif which == 3:
			_ui_states()
			_mark("ui_states")
		elif which == 4:
			for id in lay.picks:
				_pick_ui(lay.picks[id])
			_mark("top_pick")

	func _col(q: Dictionary, f: float) -> Color:
		var c0: Color = q.get("c0", Color.WHITE)
		if q.has("cm"):
			var cm: Color = q.cm
			if f < 0.2:
				return c0.lerp(cm, f / 0.2)
			return cm.lerp(q.get("c1", cm), (f - 0.2) / 0.8)
		return c0.lerp(q.get("c1", c0), f)

	# ------------------------------------------------------------- records --
	func _part(q: Dictionary) -> void:
		var f: float = clampf(float(q.t) / float(q.life), 0.0, 1.0)
		var kind: String = q.get("kind", "")
		var pos: Vector2 = (q.p as Vector2) - Vector2(0, float(q.get("z", 0.0)))
		match kind:
			"fountain":
				return
			"spark":
				var col := _col(q, f)
				var v: Vector2 = q.get("v", Vector2.ZERO)
				var vz: float = q.get("vz", 0.0)
				var dv := Vector2(v.x, v.y - vz) * 0.045
				draw_line(pos, pos - dv, col, float(q.s0), true)
				return
			"mote":
				var c0: Color = q.c0
				var al := c0.a * clampf(f * 6.0, 0.0, 1.0) * (1.0 - f)
				var p2 := pos + Vector2(sin(float(q.t) * 6.0 + float(q.ph)) * 4.0, 0)
				var s: float = q.s0
				draw_texture_rect(LillyFx.tex("glow"), Rect2(p2 - Vector2.ONE * s, Vector2.ONE * s * 2.0), false, Color(c0, al * 0.8))
				draw_texture_rect(LillyFx.tex("glow"), Rect2(p2 - Vector2.ONE * s * 0.3, Vector2.ONE * s * 0.6), false, Color(GRN_HOT if c0.g > c0.r else Color.WHITE, al))
				return
			"ring":
				var col := _col(q, f)
				var r: float = lerpf(float(q.r0), float(q.r1), LillyFx.ease_out(f))
				draw_set_transform(q.p, 0.0, Vector2(1.0, float(q.get("sq", SQ))))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, col, float(q.w) * (1.0 - f * 0.5), true)
				draw_set_transform(Vector2.ZERO)
				return
			"crack":
				_crack(q, f)
				return
			"beam":
				var c0: Color = q.c0
				var a := clampf(f * 8.0, 0.0, 1.0) * (1.0 - f)
				var w0: float = float(q.s0) * (1.0 + f * 0.3)
				var h: float = float(q.h) * (0.6 + 0.4 * LillyFx.ease_out(f))
				var p0: Vector2 = q.p
				draw_polygon(PackedVector2Array([p0 + Vector2(-w0 * 0.5, 0), p0 + Vector2(w0 * 0.5, 0), p0 + Vector2(w0 * 0.18, -h),
					p0 + Vector2(-w0 * 0.18, -h)]), PackedColorArray([Color(c0, 0.55 * a), Color(c0, 0.55 * a), Color(c0, 0.0), Color(c0, 0.0)]))
				var cc: Color = q.get("core", Color.WHITE)
				draw_polygon(PackedVector2Array([p0 + Vector2(-w0 * 0.15, 0), p0 + Vector2(w0 * 0.15, 0), p0 + Vector2(w0 * 0.04, -h * 0.8),
					p0 + Vector2(-w0 * 0.04, -h * 0.8)]), PackedColorArray([Color(cc, 0.5 * a), Color(cc, 0.5 * a), Color(c0, 0.0), Color(c0, 0.0)]))
				return
			"mound":
				# a heap of dark turned earth: heaves up fast, holds, then slumps flat
				var hk := LillyFx.ease_back(clampf(f / 0.25, 0.0, 1.0)) * (1.0 - clampf((f - 0.55) / 0.45, 0.0, 1.0))
				if hk <= 0.02:
					return
				var R2: float = q.s0
				var p1: Vector2 = q.p
				var sd := float(q.get("seed", 0))
				var pts := PackedVector2Array()
				for i in 21:
					var a := PI + PI * i / 20.0
					var lump := 0.75 + 0.3 * absf(sin(a * 7.0 + sd)) + 0.25 * sin(a * 13.0 + sd * 1.7)
					pts.append(p1 + Vector2(cos(a) * R2, sin(a) * R2 * 0.42 * hk * lump))
				pts.append(p1 + Vector2(R2 * 0.85, R2 * 0.14))
				pts.append(p1 + Vector2(-R2 * 0.85, R2 * 0.14))
				draw_colored_polygon(pts, Color(EARTH, 0.95))
				# broken crumbs of lighter upturned soil along the top, not a clean rim
				for i in range(2, 19, 3):
					draw_line(pts[i], pts[i + 1], Color(DIRT.lightened(0.05), 0.85), 2.5, true)
					draw_circle(pts[i] + Vector2(0, -2), 2.2, Color(DIRT, 0.9))
				return
			"wisp":
				for k in range(6, -1, -1):
					var fk := clampf(f - k * 0.025, 0.0, 1.0)
					var wp := _wisp_pos(q, fk)
					var s := (11.0 - k * 1.3) * (1.0 if f < 0.9 else (1.0 - f) * 10.0)
					if s <= 0.5:
						continue
					draw_texture_rect(LillyFx.tex("glow"), Rect2(wp - Vector2.ONE * s * 1.6, Vector2.ONE * s * 3.2), false, Color(GRN, 0.5 - k * 0.06))
					if k == 0:
						draw_texture_rect(LillyFx.tex("glow"), Rect2(wp - Vector2.ONE * s * 0.6, Vector2.ONE * s * 1.2), false, GRN_HOT)
				return
			"hand":
				_hand(q, f, pos)
				return
			"slash":
				_slash(q, f, pos)
				return
			"dagger":
				_dagger(q, f, pos)
				return
			"ribbon":
				_ribbon(q, f)
				return
			"half":
				_half(q, f, pos)
				return
			"sawfly":
				_sawfly(q, f)
				return
			"burn":
				_burn(q, f)
				return
			"cfly":
				_cfly(q, f)
				return
			"cname":
				var zk := LillyFx.pick_size().x / PICK_SCREEN.x
				var a3 := 1.0 - clampf((f - 0.5) / 0.5, 0.0, 1.0)
				_card_label((q.p as Vector2) + Vector2(0, float(q.h) * 0.5 + 18.0 * zk - 10.0 * f * zk), str(q.card), a3, zk)
				return
			"sigil":
				var col := _col(q, f)
				var s: float = lerpf(float(q.s0), float(q.s1), LillyFx.ease_out(f))
				LillyFx.veil_diamond(self, pos, s, Color(col, col.a * 0.25), col, 2.0)
				return
			"lash":
				_lash(q, f)
				return
			"claw":
				var col := _col(q, f)
				var s: float = q.s0
				var dir := Vector2.from_angle(float(q.rot))
				var o := dir.orthogonal()
				var rev := clampf(f / 0.3, 0.0, 1.0)
				var al := col.a * (1.0 - clampf((f - 0.4) / 0.6, 0.0, 1.0))
				for k in 3:
					var c := pos + o * (k - 1) * s * 0.28
					var a := c - dir * s * 0.5
					draw_line(a, a + dir * s * rev, Color(col, al), 2.0, true)
				return
			"trail":
				var pts: PackedVector2Array = q.pts
				var cc: Color = q.get("col", VIO)
				LillyFx.band(self, pts, 1.0, 7.0 * (1.0 - f), Color(cc, 0.0), Color(cc, 0.7 * (1.0 - f)))
				return
			"target":
				_target(q, f)
				return
			"osigil":
				_osigil(q, f)
				return
			"tline":
				var za := LillyFx.unit(q.a)
				if za == null:
					return
				var a2 := LillyFx.hitpos(za)
				var b2: Vector2 = q.b
				var bu := LillyFx.unit(q.get("bu", 0))
				if bu != null:
					b2 = LillyFx.hitpos(bu)
				var head := LillyFx.ease_out(clampf(f / 0.5, 0.0, 1.0))
				var al2 := 1.0 - clampf((f - 0.5) / 0.5, 0.0, 1.0)
				draw_line(a2, a2.lerp(b2, head), Color(VIO, 0.6 * al2), 3.0, true)
				draw_line(a2, a2.lerp(b2, head), Color(HOT, 0.8 * al2), 1.2, true)
				return
		# default: a textured sprite (coins tumble: their width follows |cos| of a flip phase)
		var col := _col(q, f)
		var size: float = lerpf(float(q.s0), float(q.get("s1", q.s0)), f)
		var tx: Texture2D = q.get("tex")
		if tx == null:
			return
		var sx := 1.0
		if q.has("tumble") and float(q.tumble) > 0.0:
			sx = 0.2 + 0.8 * absf(cos(float(q.t) * float(q.tumble) + float(q.get("ph", 0.0))))
		var asp: float = q.get("aspect", 1.0)
		var sq: float = q.get("squash", 1.0)
		draw_set_transform_matrix(Transform2D(0.0, pos) * Transform2D(0.0, Vector2(1.0, sq), 0.0, Vector2.ZERO)
			* Transform2D(float(q.get("rot", 0.0)), Vector2.ZERO) * Transform2D(0.0, Vector2(sx, 1.0), 0.0, Vector2.ZERO))
		var hh := size * asp
		draw_texture_rect(tx, Rect2(Vector2(-size * 0.5, -hh * 0.5), Vector2(size, hh)), false, col)
		draw_set_transform(Vector2.ZERO)

	func _wisp_pos(q: Dictionary, f: float) -> Vector2:
		var p0: Vector2 = q.p
		var ph: float = q.ph
		var x := 0.0
		var z := 0.0
		if f < 0.6:
			var k := f / 0.6
			x = sin(k * 9.0 + ph) * 16.0 * (1.0 - k * 0.5)
			z = 6.0 + 70.0 * LillyFx.ease_out(k)
		else:
			var k2 := (f - 0.6) / 0.4
			x = sin(9.0 + ph) * 8.0 * (1.0 - k2)
			z = 76.0 * (1.0 - k2 * k2)
		return p0 + Vector2(x, -z)

	## Cracked earth (rise, thrall): a dark grave disc, jagged cracks opening outward with light in them; the thrall's
	## grave adds a violet rune circle drawing itself.
	func _crack(q: Dictionary, f: float) -> void:
		var p0: Vector2 = q.p
		var R: float = q.r
		var col: Color = q.col
		var open := LillyFx.ease_out(clampf(f / 0.12, 0.0, 1.0))
		var fade := 1.0 - clampf((f - 0.55) / 0.45, 0.0, 1.0)
		var glowk := 1.0 - clampf((f - 0.15) / 0.5, 0.0, 1.0) * 0.6
		draw_set_transform(p0, 0.0, Vector2(1.0, SQ))
		draw_circle(Vector2.ZERO, R * 0.55 * open, Color(GRAVE, 0.55 * fade))
		draw_circle(Vector2.ZERO, R * 0.3 * open, Color(SMOKE, 0.6 * fade))
		draw_set_transform(Vector2.ZERO)
		if q.has("rune"):
			# the thrall's grave: a ring of spectral chain closing around it, four veil X-spikes pointing in (her shape
			# language: chains and X/diamonds, never a round sparkle-rune circle)
			var ca := -PI * 0.5
			LillyFx.chain(self, LillyFx.ring_pts(p0, R * 1.15, R * 1.15 * SQ, ca, ca + TAU * open, 40), 12.0, Color(CHAIN_C, 0.95 * fade), f * 1.5)
			for i in 4:
				var a := PI * 0.25 + i * PI * 0.5
				var dd := Vector2(cos(a), sin(a) * SQ)
				var c := p0 + dd * R * 1.15
				var tip := p0 + dd * R * (1.15 - 0.45 * open)
				draw_colored_polygon(PackedVector2Array([c + dd.orthogonal().normalized() * 5.0, tip, c - dd.orthogonal().normalized() * 5.0]),
					Color(col.lerp(HOT, 0.4), 0.9 * fade * open))
		# all cracks as two multiline commands (dark gash + light in it)
		var segs := PackedVector2Array()
		for cr in q.cracks:
			var pts: PackedVector2Array = cr
			var n := mini(maxi(int(pts.size() * open), 2), pts.size())
			for i in n - 1:
				segs.append(p0 + pts[i])
				segs.append(p0 + pts[i + 1])
		if segs.size() >= 2:
			draw_multiline(segs, Color(GRAVE, 0.85 * fade), 4.0, true)
			draw_multiline(segs, Color(col, 0.8 * fade * glowk), 1.6, true)

	## One E hand: bursts out of the ground reaching (0-0.2), the fingers curl into a raking claw on the beat (three
	## curl poses, the hand leaning over towards its curl side), holds the hook and drags back down (last third).
	## Body canvas: a dark violet-black bed just outside the outline, then the ashen bone (#C8CCC4) with its baked
	## outline, the earth torn at the wrist. Glow canvas: the violet/green ghost light only in that edge band and a
	## violet-green under-glow at the wrist; the bone itself is never tinted green (review R2 V-P1-9).
	func _hand(q: Dictionary, f: float, pos: Vector2) -> void:
		var H: float = q.s0
		var W := H * float(HAND_W) / 96.0
		var up := LillyFx.ease_back(clampf(f / 0.2, 0.0, 1.0))
		var down := clampf((f - 0.66) / 0.34, 0.0, 1.0)
		var k := clampf(up, 0.0, 1.08) * (1.0 - down * down)
		if k <= 0.02:
			return
		var cb: float = float(q.get("cb", 0.18))
		var cp := clampf((f - cb) / 0.2, 0.0, 1.0)
		var pose := 0 if cp < 0.3 else (1 if cp < 0.7 else 2)
		var tx := LillyFx.tex("hand%d" % pose)
		var rt := LillyFx.tex("handrim%d" % pose)
		var cs := -1.0 if bool(q.flip) else 1.0          # the side the fingers curl to
		var rot: float = float(q.rot) + cs * 0.3 * LillyFx.ease_out(cp) + sin(float(q.t) * 18.0 + float(q.ph)) * 0.025
		var hh := H * minf(k, 1.0)
		var src := Rect2(0, 0, HAND_W, 96.0 * minf(k, 1.0))
		var xf := Transform2D(0.0, pos) * Transform2D(rot, Vector2.ZERO) * Transform2D(0.0, Vector2(cs, 1.0), 0.0, Vector2.ZERO)
		var al := 1.0 - down
		var dst := Rect2(-W * 0.45, -hh, W, hh)
		if which == 1:
			draw_set_transform(pos, 0.0, Vector2(1.0, SQ))
			draw_circle(Vector2.ZERO, W * 0.4, Color(EARTH, 0.7 * al))
			draw_set_transform(Vector2.ZERO)
			draw_set_transform_matrix(xf)
			draw_texture_rect_region(rt, dst, src, Color(SMOKE.lerp(DEEP, 0.35), 0.9 * al))
			draw_texture_rect_region(tx, dst, src, Color(ASH, al))
			draw_set_transform(Vector2.ZERO)
			# clods of earth thrown up at the wrist in front of it
			draw_set_transform(pos + Vector2(0, 2), 0.0, Vector2(1.0, SQ))
			draw_arc(Vector2.ZERO, W * 0.34, 0.15, PI - 0.15, 12, Color(EARTH.lerp(DIRT, 0.4), 0.9 * al), 5.0, true)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_texture_rect(LillyFx.tex("glow"), Rect2(pos - Vector2(W * 0.65, W * 0.3), Vector2(W * 1.3, W * 0.6)), false,
				Color(VIO.lerp(GRN_DEEP, 0.35), 0.28 * al))
			draw_set_transform_matrix(xf)
			var gc: float = float(q.get("gc", 0.5))
			var beat := 0.6 + 0.4 * sin(cp * PI)
			draw_texture_rect_region(rt, dst, src, Color(VIO, (0.3 - 0.12 * gc) * beat * al))
			draw_texture_rect_region(rt, Rect2(dst.position + Vector2(0, -1.5), dst.size), src, Color(GRN, (0.12 + 0.18 * gc) * beat * al))
			draw_set_transform(Vector2.ZERO)

	func _crescent(c: Vector2, r: float, a0: float, a1: float, w: float, col: Color) -> void:
		var n := 16
		var L := PackedVector2Array()
		var R := PackedVector2Array()
		var C := PackedColorArray()
		for i in n + 1:
			var s := float(i) / n
			var a := lerpf(a0, a1, s)
			var d := Vector2(cos(a), sin(a))
			var wd := w * sin(PI * s) * 0.5
			L.append(c + d * (r + wd))
			R.append(c + d * (r - wd))
			C.append(Color(col, col.a * (0.4 + 0.6 * s)))
		LillyFx.strip(self, L, R, C)

	func _slash(q: Dictionary, f: float, pos: Vector2) -> void:
		var col: Color = q.c0
		var s: float = q.s0
		var rot: float = q.rot
		var head := LillyFx.ease_out(clampf(f / 0.3, 0.0, 1.0))
		var tail := clampf((f - 0.25) / 0.75, 0.0, 1.0)
		var al := col.a * (1.0 - tail * 0.7)
		if bool(q.get("straight", false)):
			var dir := Vector2.from_angle(rot)
			var a := pos - dir * s * 0.5
			var L := PackedVector2Array()
			var R := PackedVector2Array()
			var C := PackedColorArray()
			for i in 9:
				var u := lerpf(tail, head, i / 8.0)
				var wd := float(q.w) * sin(PI * i / 8.0) * 0.5
				var p := a + dir * s * u
				L.append(p + dir.orthogonal() * wd)
				R.append(p - dir.orthogonal() * wd)
				C.append(Color(col, al))
			LillyFx.strip(self, L, R, C)
			return
		# a crescent cut through the target, sweeping from upper right to lower left
		var c := pos + Vector2.from_angle(rot - PI * 0.5) * s * 0.55
		var a0 := rot + PI * 0.5 - 1.1
		var span := 2.2
		_crescent(c, s * 0.55, a0 + span * tail, a0 + span * head, float(q.w), Color(col, al))

	func _dagger(q: Dictionary, f: float, pos: Vector2) -> void:
		var col: Color = q.c0
		var s: float = q.s0
		var stab := LillyFx.ease_out(clampf(f / 0.16, 0.0, 1.0))
		var al := 1.0 - clampf((f - 0.35) / 0.65, 0.0, 1.0)
		var c := pos + Vector2(10, -s * 0.9 + s * 0.75 * stab)
		var rot := 0.35
		var xf := Transform2D(rot, c)
		var blade := PackedVector2Array([xf * Vector2(0, s * 0.55), xf * Vector2(4.5, -s * 0.1), xf * Vector2(0, -s * 0.2), xf * Vector2(-4.5, -s * 0.1)])
		draw_colored_polygon(blade, Color(col.lerp(HOT, 0.6), 0.95 * al))
		draw_line(xf * Vector2(0, s * 0.5), xf * Vector2(0, -s * 0.18), Color(1, 1, 1, al), 1.4, true)
		draw_line(xf * Vector2(-9, -s * 0.2), xf * Vector2(9, -s * 0.2), Color(GOLD_HOT, al), 3.0, true)
		draw_line(xf * Vector2(0, -s * 0.2), xf * Vector2(0, -s * 0.45), Color(col, al), 3.5, true)
		draw_circle(xf * Vector2(0, -s * 0.48), 3.2, Color(col.lerp(HOT, 0.4), al))
		# speed lines above the blade
		for k in 3:
			var x := (k - 1) * 7.0
			draw_line(xf * Vector2(x, -s * 0.55), xf * Vector2(x, -s * (0.55 + 0.6 * (1.0 - stab))), Color(col, 0.6 * al * (1.0 - stab)), 1.5, true)

	## Exsanguinate: a blood ribbon flows from the victim back into Lilly.
	func _ribbon(q: Dictionary, f: float) -> void:
		var va := LillyFx.any_unit(q.a)
		var vb := LillyFx.unit(q.b)
		if va == null or vb == null:
			return
		var A := LillyFx.hitpos(va)
		var B := LillyFx.hitpos(vb)
		var head := LillyFx.ease_out(clampf(f / 0.6, 0.0, 1.0))
		var tail := clampf((f - 0.3) / 0.7, 0.0, 1.0)
		tail = tail * tail
		if head - tail < 0.02:
			return
		var mid := (A + B) * 0.5 + (B - A).orthogonal().normalized() * float(q.side) + Vector2(0, -40)
		var pts := PackedVector2Array()
		for i in 15:
			var s := lerpf(tail, head, i / 14.0)
			var p := LillyFx.bez(A, mid, B, s)
			p += (B - A).orthogonal().normalized() * sin(s * 12.0 - float(q.t) * 14.0 + float(q.ph)) * 5.0
			pts.append(p)
		# dark plum-crimson body with a violet core (never Hackan's bright lifesteal red; review P1-2)
		if which == 1:
			LillyFx.band(self, pts, 3.0, 10.0, Color(PLUM_BLOOD.darkened(0.45), 0.9), Color(PLUM_BLOOD, 0.95))
		else:
			LillyFx.band(self, pts, 1.0, 3.5, Color(VIO.lerp(HOT, 0.3), 0.35), Color(VIO.lerp(HOT, 0.4), 0.85))
			if head > 0.97:
				var g := LillyFx.tex("glow")
				var k := 1.0 - tail
				draw_texture_rect(g, Rect2(B - Vector2.ONE * 34.0, Vector2.ONE * 68.0), false, Color(VIO.lerp(PLUM_BLOOD, 0.4), 0.5 * k))

	func _half(q: Dictionary, f: float, pos: Vector2) -> void:
		var tx: Texture2D = q.tex
		if tx == null:
			return
		var w: float = q.s0
		var h := w * CARD_AR
		var side: int = q.side
		var src := Rect2(0 if side == 0 else tx.get_width() * 0.5, 0, tx.get_width() * 0.5, tx.get_height())
		var al := 1.0 - clampf((f - 0.5) / 0.5, 0.0, 1.0)
		draw_set_transform(pos, float(q.rot), Vector2.ONE)
		var x0 := -w * 0.5 if side == 0 else 0.0
		draw_texture_rect_region(tx, Rect2(x0, -h * 0.5, w * 0.5, h), src, Color(1, 1, 1, al))
		var ex := 0.0
		draw_line(Vector2(ex, -h * 0.5), Vector2(ex, h * 0.5), Color(HOT, al), 2.0, true)
		draw_set_transform(Vector2.ZERO)

	func _sawfly(q: Dictionary, f: float) -> void:
		var a: Vector2 = q.a
		var b: Vector2 = q.b
		var bu := LillyFx.unit(q.get("u", -1))
		var hb := -50.0
		if bu != null:
			b = bu.global_position
			hb = (LillyFx.hitpos(bu) - bu.global_position).y
		var p := a.lerp(b, f) + Vector2(0, lerpf(-50.0, hb, f) - sin(f * PI) * 20.0)
		var tx := LillyFx.card_tex("sawinhalf", true)
		var pa := a + Vector2(0, -50)
		draw_line(pa.lerp(p, 0.4), p, Color(0.79, 0.63, 1.0, 0.6), 2.0, true)
		if tx != null:
			var w := 20.0
			var rot: float = float(q.spin) + float(q.t) * 30.0
			draw_set_transform_matrix(Transform2D(0.0, p) * Transform2D(0.0, Vector2(1.0, 0.6), 0.0, Vector2.ZERO) * Transform2D(rot, Vector2.ZERO))
			draw_texture_rect(tx, Rect2(-w * 0.5, -w * CARD_AR * 0.5, w, w * CARD_AR), false)
			draw_set_transform(Vector2.ZERO)

	## A card burning away from the bottom up: charred edge, violet fire line (embers spawn from the layer).
	func _burn(q: Dictionary, f: float) -> void:
		var tx: Texture2D = q.tex
		if tx == null:
			return
		var size: Vector2 = q.size
		var c: Vector2 = q.p
		var keep := 1.0 - f
		if keep <= 0.01:
			return
		var src := Rect2(0, 0, tx.get_width(), tx.get_height() * keep)
		var r := Rect2(c - size * 0.5, Vector2(size.x, size.y * keep))
		var dim: float = q.get("dim", 1.0)
		draw_texture_rect_region(tx, r, src, Color(dim, dim, dim * 1.05, 1.0))
		# charring above the fire line
		var y := r.end.y
		var ch := minf(10.0, r.size.y)
		draw_polygon(PackedVector2Array([Vector2(r.position.x, y - ch), Vector2(r.end.x, y - ch), Vector2(r.end.x, y), Vector2(r.position.x, y)]),
			PackedColorArray([Color(SMOKE, 0.0), Color(SMOKE, 0.0), Color(SMOKE, 0.9), Color(SMOKE, 0.9)]))
		# the jagged violet fire line
		var pts := PackedVector2Array()
		for i in 11:
			var x := lerpf(r.position.x, r.end.x, i / 10.0)
			pts.append(Vector2(x, y + sin(i * 2.7 + float(q.t) * 30.0) * 2.5))
		draw_polyline(pts, Color(VIO, 0.9), 4.0, true)
		draw_polyline(pts, Color(HOT, 1.0), 1.6, true)
		for i in 4:
			var x2 := lerpf(r.position.x + 6.0, r.end.x - 6.0, (i + 0.5) / 4.0) + sin(float(q.t) * 13.0 + i) * 3.0
			var fh := 9.0 + 6.0 * sin(float(q.t) * 25.0 + i * 1.7)
			draw_texture_rect(LillyFx.tex("flame"), Rect2(x2 - 5.0, y - fh, 10.0, fh + 2.0), false, Color(VIO.lerp(HOT, 0.4), 0.9))

	func _cfly(q: Dictionary, f: float) -> void:
		var tx: Texture2D = q.tex
		var c := LillyFx.unit(q.cu)
		if tx == null or c == null:
			return
		var to: Vector2 = lay._over_center(c) if str(q.to) == "over" else c.global_position + LillyFx.socket(c, "card")
		var e := LillyFx.ease_out(f)
		var p := (q.p as Vector2).lerp(to, e) + Vector2(0, -sin(f * PI) * 26.0)
		var w := lerpf(float(q.s0), float(q.s1), e)
		var h := w * CARD_AR
		var card := str(q.get("card", ""))
		var cc := LillyFx.card_col(card)
		draw_texture_rect(LillyFx.tex("glow"), Rect2(p - Vector2(w, h) * 0.85, Vector2(w, h) * 1.7), false, Color(cc.lerp(GOLD_HOT, 0.3), 0.55))
		draw_set_transform(p, sin(f * PI) * 0.25, Vector2.ONE)
		LillyFx.card_face(self, tx, Rect2(-w * 0.5, -h * 0.5, w, h), card, 1.0, 0.95, GOLD_HOT if str(q.to) == "over" else Color(0, 0, 0, 0))
		draw_set_transform(Vector2.ZERO)

	## R: the chain lashes from her hand to the target (whip wave, then taut), wraps on arrival.
	func _lash(q: Dictionary, f: float) -> void:
		var c := LillyFx.unit(q.a)
		var u := LillyFx.unit(q.b)
		if c == null or u == null:
			return
		var A := c.global_position + LillyFx.socket(c, "hand_R")
		var B := LillyFx.hitpos(u)
		var head := LillyFx.ease_out(clampf(f / 0.3, 0.0, 1.0))
		var al := 1.0 - clampf((f - 0.55) / 0.45, 0.0, 1.0)
		var wave := 18.0 * (1.0 - head) + 4.0 * (1.0 - f)
		var pts := LillyFx.curve_pts(A, A.lerp(B, head), -14.0 * (1.0 - f), 18, wave, float(q.t) * 30.0, 1.5)
		var ally: bool = q.ally
		if which == 1:
			LillyFx.chain(self, pts, 13.0, Color(Color(1.0, 0.86, 0.55) if ally else CHAIN_C, al), -float(q.t) * 2.0)
		else:
			# a dim wide violet light around the links (no bright core line: the dark-edged links carry the read)
			LillyFx.band(self, pts, 22.0, 10.0, Color(GOLD if ally else VIO, 0.12 * al), Color(GOLD if ally else VIO, 0.22 * al))
			var g := LillyFx.tex("glow")
			var hp := pts[pts.size() - 1]
			draw_texture_rect(g, Rect2(hp - Vector2.ONE * 22.0, Vector2.ONE * 44.0), false, Color(GOLD if ally else VIO, 0.6 * al))

	func _target(q: Dictionary, f: float) -> void:
		var u := LillyFx.unit(q.get("fu", -1))
		if u == null:
			return
		var c := LillyFx.hitpos(u)
		var close := LillyFx.ease_out(clampf(f / 0.28, 0.0, 1.0))
		var al := 1.0 - clampf((f - 0.6) / 0.4, 0.0, 1.0)
		var r := lerpf(64.0, 30.0, close)
		var col := Color(1.0, 0.36, 0.62)
		for i in 4:
			var a := PI * 0.25 + i * PI * 0.5 + (1.0 - close) * 0.8
			var d := Vector2.from_angle(a)
			var tip := c + d * r
			draw_colored_polygon(PackedVector2Array([tip, tip + d * 12.0 + d.orthogonal() * 7.0, tip + d * 7.0, tip + d * 12.0 - d.orthogonal() * 7.0]),
				Color(col, 0.95 * al))
		draw_arc(c, r + 6.0, 0, TAU, 40, Color(col, 0.5 * al), 2.0, true)

	func _osigil(q: Dictionary, f: float) -> void:
		var p0: Vector2 = q.p
		var rev := LillyFx.ease_out(clampf(f / 0.3, 0.0, 1.0))
		var al := 1.0 - clampf((f - 0.55) / 0.45, 0.0, 1.0)
		# a ground X of four veil spikes closing in (her shape language), flat on the ground
		var sq := Vector2(1.0, SQ)
		for i in 4:
			var d := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
			var o := d.orthogonal()
			var r0 := lerpf(60.0, 14.0, rev)
			var tip := p0 + d * r0 * sq
			var bl := p0 + (d * (r0 + 26.0) + o * 7.0) * sq
			var br := p0 + (d * (r0 + 26.0) - o * 7.0) * sq
			draw_colored_polygon(PackedVector2Array([tip, bl, br]), Color(DEEP, 0.7 * al))
			draw_polyline(PackedVector2Array([bl, tip, br]), Color(HOT, 0.95 * al), 2.0, true)
		LillyFx.veil_diamond(self, p0 + Vector2(0, -4), 8.0, Color(DEEP, 0.8 * al), Color(HOT, al), 1.5)

	# -------------------------------------------------------- ground states --
	func _ground_states() -> void:
		for x in lay.xs:
			_x_ground(x)
		_mark("g_x")
		for ln in lay.lines:
			_e_ground(ln)
		_mark("g_e")
		for id in lay.stuns:
			var u := LillyFx.unit(id)
			if LillyFx.shown(u):
				_stun_chains(u, float(lay.stuns[id].t0), true)
		for id in lay.rmarks:
			var u2 := LillyFx.unit(id)
			if LillyFx.shown(u2):
				_r_rings(u2, lay.rmarks[id], true)
		for id in lay.revives:
			var u3 := LillyFx.any_unit(id)
			if LillyFx.shown(u3):
				_cocoon(u3, lay.revives[id], true)
		for id in lay.thralls:
			var u4 := LillyFx.unit(id)
			if LillyFx.shown(u4):
				_thrall_ground(u4, lay.thralls[id])
		for id in lay.lil:
			var st: Dictionary = lay.lil[id]
			if bool(st.rc):
				var c := LillyFx.unit(id)
				if LillyFx.shown(c):
					_throne(c, lay.t - float(st.rc_t0))
		_mark("g_rings")

	## Q: the X. The full true outline (tapered arms `w` wide at the centre to a point at `len`, rotated `rot` from
	## `dir`, plus the `r` centre ring) is there from the FIRST warn frame (fairness, review P1-4); only the fill grows
	## from the centre out as the timer, with rune ticks drawing along the arms. The centre sweet spot is the brightest
	## edge. Hit: a bright flash fill, the edges hold, then everything fades within half a second.
	func _x_ground(x: Dictionary) -> void:
		var p: Vector2 = x.p
		var el := lay.t - float(x.t0)
		var hit := float(x.hit)
		var hk := lay.t - hit if hit >= 0.0 else -1.0
		var reveal := LillyFx.ease_out(clampf(el / 0.2, 0.0, 1.0)) if hit < 0.0 else 1.0
		var fill := clampf(el / maxf(float(x.dur), 0.05), 0.0, 1.0) if hit < 0.0 else 1.0
		var al := 1.0
		if hk >= 0.0:
			al = 1.0 - clampf((hk - 0.15) / 0.35, 0.0, 1.0)   # the hitbox is spent: gone within half a second
		elif el > float(x.dur) + 0.05:
			al = 1.0 - clampf((el - float(x.dur) - 0.05) / 0.3, 0.0, 1.0)   # cancelled cast: fades out
		if al <= 0.0:
			return
		var L: float = x.len
		var h: float = float(x.w) * 0.5
		var r: float = x.r
		# where an arm's edge leaves the centre circle
		var A := h * h + L * L
		var disc := maxf(4.0 * h * h * h * h - 4.0 * A * (h * h - r * r), 0.0)
		var s0 := clampf((2.0 * h * h + sqrt(disc)) / (2.0 * A), 0.0, 1.0)
		for i in 4:
			var arm: Vector2 = (x.dir as Vector2).rotated(float(x.rot) + i * TAU / 4.0)
			var side := arm.orthogonal() * h
			var tip := p + arm * L
			# body: dark violet wash over the whole arm at once, a brighter fill growing to the tip (the timer)
			draw_colored_polygon(PackedVector2Array([p + side, tip, p - side]), Color(DEEP, 0.26 * al))
			var ff := fill
			if ff > 0.01:
				var fs := side * (1.0 - ff)
				draw_colored_polygon(PackedVector2Array([p + side, p + fs + arm * L * ff, p - fs + arm * L * ff, p - side]),
					Color(VIO, (0.12 + 0.12 * ff) * al))
			# rune ticks (little veil diamonds) drawing themselves along the arm, and a thin rune line
			for k in 4:
				var s := 0.42 + k * 0.16
				if s > s0 + (1.0 - s0) * reveal:
					break
				var c := p + arm * L * s
				var ds := 4.5 - k * 0.6
				draw_colored_polygon(PackedVector2Array([c + arm * ds * 1.6, c + arm.orthogonal() * ds, c - arm * ds * 1.6, c - arm.orthogonal() * ds]),
					Color(HOT, 0.75 * al))
			draw_line(p + arm * r, p + arm * L * (s0 + (1.0 - s0) * reveal), Color(HOT, 0.25 * al), 1.0, true)
			# the crisp edges at the true geometry: dark under-stroke + bright lilac line, full length from frame one
			for sgi in 2:
				var sg := 1.0 if sgi == 0 else -1.0
				var e0 := p + side * sg * (1.0 - s0) + arm * L * s0
				draw_line(e0, tip, Color(SMOKE, 0.75 * al), 5.0, true)
				draw_line(e0, tip, Color(VIO.lerp(HOT, 0.6), 0.95 * al), 2.0, true)
		# the centre sweet spot: the brightest ring (thicker, white-lilac), full from frame one, filling with the timer
		draw_circle(p, r * fill, Color(VIO, (0.1 + 0.16 * fill) * al))
		draw_arc(p, r, 0.0, TAU, 64, Color(SMOKE, 0.8 * al), 7.0, true)
		draw_arc(p, r, 0.0, TAU, 64, Color(HOT, al), 3.0, true)
		# inside it a veil X (her shape, never a round rune circle) turning slowly while it charges
		var spin := lay.t * 0.8 if hit < 0.0 else 0.0
		for k in 4:
			var d := Vector2.from_angle(spin + PI * 0.25 + k * PI * 0.5)
			var a2 := p + d * r * 0.3
			var b2 := p + d * r * (0.3 + 0.42 * reveal)
			draw_line(a2, b2, Color(HOT, 0.5 * al), 1.5, true)
			var c2 := p + d * r * 0.82
			var o2 := d.orthogonal()
			draw_colored_polygon(PackedVector2Array([c2 + d * 6.0, c2 + o2 * 3.5, c2 - d * 6.0, c2 - o2 * 3.5]), Color(HOT, 0.8 * al * reveal))
		if hk >= 0.0:
			var sa := 1.0 - clampf((hk - 0.3) / 0.6, 0.0, 1.0)
			LillyFx.skull(self, p, r * 0.72, Color(SMOKE, 0.8 * sa), 5.0, 0.0, 1.0)

	## E: the true 1400 x 220 rectangle. Its full outline (crisp lilac edge over a dark under-stroke) is there from the
	## first channel frame (fairness, review P1-3/P1-4); a violet chain-light races out along the centre line and the
	## dark violet fill follows it. Green is kept for the hands at the strike (violet, not green-on-green-grass).
	func _e_ground(ln: Dictionary) -> void:
		var p: Vector2 = ln.p
		var dir: Vector2 = ln.dir
		var o := dir.orthogonal() * float(ln.w) * 0.5
		var L: float = ln.len
		var el := lay.t - float(ln.t0)
		var hit := float(ln.hit)
		var hk := lay.t - hit if hit >= 0.0 else -1.0
		var head := LillyFx.ease_out(clampf(el / 0.28, 0.0, 1.0)) * L if hit < 0.0 else L
		var fill := clampf(el / maxf(float(ln.dur), 0.05), 0.0, 1.0) if hit < 0.0 else 1.0
		var al := 1.0
		if hk >= 0.0:
			al = 1.0 - clampf((hk - 0.25) / 0.6, 0.0, 1.0)
		elif el > float(ln.dur) + 0.05:
			al = 1.0 - clampf((el - float(ln.dur) - 0.05) / 0.4, 0.0, 1.0)
		if al <= 0.0:
			return
		var end := p + dir * L
		var e := p + dir * head
		# the whole area at once (dark violet), the raced part darker with lilac inner bands
		draw_colored_polygon(PackedVector2Array([p + o, end + o, end - o, p - o]), Color(SMOKE, 0.2 * al))
		draw_colored_polygon(PackedVector2Array([p + o, e + o, e - o, p - o]), Color(DEEP, (0.14 + 0.12 * fill) * al))
		for sgi in 2:
			var sg := 1.0 if sgi == 0 else -1.0
			var a := p + o * sg
			var inner := -o * sg * 0.2
			draw_polygon(PackedVector2Array([a, e + o * sg, e + o * sg + inner, a + inner]), PackedColorArray([Color(VIO, 0.2 * al),
				Color(VIO, 0.2 * al), Color(VIO, 0.0), Color(VIO, 0.0)]))
		# the crisp true edges (all four sides, full size from frame one)
		var rim := PackedVector2Array([p + o, end + o, end - o, p - o, p + o])
		draw_polyline(rim, Color(SMOKE, 0.8 * al), 5.0, true)
		draw_polyline(rim, Color(VIO.lerp(HOT, 0.6), 0.95 * al), 2.0, true)
		# rune ticks (veil diamonds) along both edges, lit as the chain-light passes
		var nt := 9
		for k in nt:
			var s := (k + 0.5) / nt
			if s * L > head:
				break
			for sgi in 2:
				var sg := 1.0 if sgi == 0 else -1.0
				var c := p + dir * L * s + o * sg * 0.86
				draw_colored_polygon(PackedVector2Array([c + dir * 7.0, c + o.normalized() * 3.5, c - dir * 7.0, c - o.normalized() * 3.5]),
					Color(HOT, 0.7 * al))
		# the chain lying along the centre line
		var pts := PackedVector2Array()
		var n := 24
		for i in n + 1:
			var s := float(i) / n
			pts.append(p + dir * head * s + o.normalized() * sin(s * 9.0 - lay.t * 4.0) * 4.0 * (1.0 - fill))
		# a dark bed under the links, then the heavy links themselves (R1 V-P1-2: links, not a laser)
		draw_polyline(pts, Color(SMOKE, 0.55 * al), 20.0, true)
		LillyFx.chain(self, pts, 16.0, Color(CHAIN_C, al), -lay.t * 0.8)
		# the chain's head: a hooked veil spike leading it
		var hd := p + dir * head
		var on := o.normalized()
		draw_colored_polygon(PackedVector2Array([hd + dir * 22.0, hd + on * 9.0 - dir * 4.0, hd - dir * 2.0, hd - on * 9.0 - dir * 4.0]),
			Color(SMOKE, 0.9 * al))
		draw_colored_polygon(PackedVector2Array([hd + dir * 18.0, hd + on * 6.0 - dir * 2.0, hd, hd - on * 6.0 - dir * 2.0]),
			Color(CHAIN_C, al))

	## Q centre stun: shackle chains around the feet (back half on the ground canvas, front half on the body canvas).
	func _stun_chains(u: Unit, t0: float, back: bool) -> void:
		var el := lay.t - t0
		var al := clampf(el / 0.08, 0.0, 1.0) * (1.0 - clampf((el - 1.0) / 0.3, 0.0, 1.0))
		if al <= 0.0:
			return
		var fy := LillyFx.feet_y(u)
		var rx := clampf(u.radius * 0.9 + 10.0, 22.0, 60.0) * lerpf(1.6, 1.0, LillyFx.ease_out(clampf(el / 0.12, 0.0, 1.0)))
		for k in 2:
			var c := u.global_position + Vector2(0, fy - 4.0 - k * 12.0)
			var r := rx * (1.0 - k * 0.15)
			var a0 := PI if back else 0.0
			var pts := LillyFx.ring_pts(c, r, r * 0.36, a0, a0 + PI, 14, 0.0)
			LillyFx.chain(self, pts, 11.0, Color(CHAIN_C, al), lay.t * (0.4 if k == 0 else -0.4))
		if back:
			for i in 4:
				var a := i * PI * 0.5 + PI * 0.25
				var c2 := u.global_position + Vector2(0, fy) + Vector2(cos(a) * rx * 1.15, sin(a) * rx * 0.42)
				draw_colored_polygon(PackedVector2Array([c2 + Vector2(0, -7), c2 + Vector2(4, 0), c2 + Vector2(0, 7), c2 + Vector2(-4, 0)]),
					Color(HOT, 0.9 * al))

	## R: two heavy chains bind the target diagonally (an X of chain loops crossing in front of the chest), their
	## links orbiting; back halves on the ground canvas, front halves on the body canvas; a dark veil sigil under the
	## feet. Violet-silver on an enemy, gold on an ally (R1 V-P1-4: chains, not white halos).
	func _r_rings(u: Unit, st: Dictionary, back: bool) -> void:
		var el := lay.t - float(st.t0)
		if el < 0.2:
			return
		var rem := clampf((float(st.until) - lay.t) / maxf(float(st.dur), 0.1), 0.0, 1.0)
		var ally: bool = st.ally
		var close := LillyFx.ease_back(clampf((el - 0.2) / 0.3, 0.0, 1.0))
		var al := clampf((el - 0.2) / 0.1, 0.0, 1.0)
		var pulse: float = st.pulse
		var h := LillyFx.body_h(u)
		var fy := LillyFx.feet_y(u)
		var base := _ring_r(u) * (1.0 - 0.12 * (1.0 - rem))   # the doom tightens
		var col := Color(1.0, 0.84, 0.5) if ally else CHAIN_C.lerp(Color(0.72, 0.55, 1.0), 0.5 + 0.5 * (1.0 - rem))
		var gp := u.global_position
		if back:
			# the dark sigil under the feet: a smoky disc with four veil spikes in an X
			var fc := gp + Vector2(0, u.radius * 0.75)   # where the engine draws the team ring (Unit._draw_ground)
			var sr := base * 1.15 * lerpf(1.6, 1.0, close)
			draw_set_transform(fc, 0.0, Vector2(1.0, SQ))
			draw_circle(Vector2.ZERO, sr, Color(SMOKE, 0.45 * al))
			draw_arc(Vector2.ZERO, sr, 0.0, TAU, 40, Color(GOLD if ally else DEEP.lerp(VIO, 0.4), 0.8 * al), 2.5, true)
			for i in 4:
				var d := Vector2.from_angle(PI * 0.25 + i * PI * 0.5 + lay.t * 0.3)
				var o := d.orthogonal()
				draw_colored_polygon(PackedVector2Array([d * sr * 0.35, d * sr * 0.55 + o * sr * 0.12, d * sr * 0.95, d * sr * 0.55 - o * sr * 0.12]),
					Color(GOLD_SH if ally else PLUM, 0.85 * al))
			draw_set_transform(Vector2.ZERO)
		var tilts := [0.5, -0.5]
		for k in 2:
			var c := gp + Vector2(0, fy - h * (0.45 + 0.08 * k))
			var r := base * lerpf(2.2, 1.0, close) * (1.0 - 0.08 * pulse)
			var a0 := PI if back else 0.0
			var pts := LillyFx.ring_pts(c, r, r * 0.4, a0, a0 + PI, 18, float(tilts[k]))
			var w := 14.0 + 3.0 * pulse
			LillyFx.chain(self, pts, w, Color(col.darkened(0.25 if back else 0.0), al), lay.t * (0.9 if k == 0 else -0.9))

	func _ring_r(u: Unit) -> float:
		return lay._ring_r(u)

	## Ally revive: a gold-white stasis cocoon of chains around the body while it lies in stasis.
	func _cocoon(u: Unit, st: Dictionary, back: bool) -> void:
		var el := lay.t - float(st.t0)
		var stasis: bool = (int(u.flags) & Unit.F_STASIS) != 0
		if el > 0.3 and not stasis:
			return
		var al := clampf(el / 0.15, 0.0, 1.0)
		var h := LillyFx.body_h(u)
		var fy := LillyFx.feet_y(u)
		var rr := _ring_r(u) * 0.85
		for k in 5:
			var hf := 0.08 + k * 0.2
			var drop := (1.0 - LillyFx.ease_out(clampf((el - k * 0.04) / 0.3, 0.0, 1.0))) * 80.0
			var c := u.global_position + Vector2(0, fy - h * hf - drop)
			var r := rr * (0.75 + 0.25 * sin(PI * clampf(hf, 0.0, 1.0)))
			var a0 := PI if back else 0.0
			var pts := LillyFx.ring_pts(c, r, r * 0.3, a0, a0 + PI, 14, 0.22 if k % 2 == 0 else -0.22)
			LillyFx.chain(self, pts, 11.0, Color(1.0, 0.86, 0.55, al * (0.8 if back else 1.0)), lay.t * (0.6 if k % 2 == 0 else -0.6))

	func _thrall_ground(u: Unit, st: Dictionary) -> void:
		var el := lay.t - float(st.t0)
		var fy := LillyFx.feet_y(u)
		var c := u.global_position + Vector2(0, fy)
		var r := clampf(u.radius * 1.2, 26.0, 90.0)
		var al := clampf(el / 0.6, 0.0, 1.0)
		# a pool of grave-mist with a thin spectral chain lying around it (its team ring stays visible inside)
		draw_set_transform(c, 0.0, Vector2(1.0, SQ))
		draw_circle(Vector2.ZERO, r * 1.1, Color(SMOKE, 0.3 * al))
		draw_set_transform(Vector2.ZERO)
		LillyFx.chain(self, LillyFx.ring_pts(c, r * 1.12, r * 1.12 * SQ, 0.0, TAU, 32), 9.0, Color(CHAIN_C, 0.7 * al), lay.t * 0.3)

	## Recall: a dark throne of bones rises behind her out of violet-black smoke (R1 V-P1-5): a tall pointed backrest
	## a bit wider than she is, two femur posts, rib slats, bone armrests with skull knobs at her hips and a crown of
	## five skulls fanning out behind her head. Dark bone with near-black outlines: a clear silhouette at 64 px.
	func _throne(c: Unit, el: float) -> void:
		var k := LillyFx.ease_out(clampf(el / 0.8, 0.0, 1.0))
		var fs := LillyFx.sock3(c, "feet")
		var feet := c.global_position + (Vector2(fs.x, fs.y) if fs != Vector3.INF else LillyFx.feet(c))
		var head := LillyFx.headpos(c)
		var BH := maxf(feet.y - head.y, 60.0)          # feet to head
		var Wd := clampf(BH * 0.42, 38.0, 80.0)        # half width (wider than she is)
		var base := feet + Vector2(0, -4)
		# the smoke pool it rises from
		draw_set_transform(base, 0.0, Vector2(1.0, SQ))
		draw_circle(Vector2.ZERO, Wd * 1.5 * k, Color(SMOKE, 0.7))
		draw_circle(Vector2.ZERO, Wd * 1.1 * k, Color(DEEP.darkened(0.4), 0.6))
		draw_arc(Vector2.ZERO, Wd * 1.5 * k, 0.0, TAU, 40, Color(VIO, 0.5 * k), 2.0, true)
		draw_set_transform(Vector2.ZERO)
		if k < 0.05:
			return
		var top := BH * 1.42 * k                      # backrest tip, well above her head
		var sink := Vector2(0, (1.0 - k) * 20.0)
		var O := base + sink
		var dbone := BONE.darkened(0.58)
		var lbone := BONE.darkened(0.3)
		var ol := Color(0.04, 0.02, 0.06, 0.95)
		# backrest: a dark pointed slab (her silhouette sits on it)
		var back := PackedVector2Array([O + Vector2(-Wd, -BH * 0.2 * k), O + Vector2(-Wd * 1.05, -top * 0.8), O + Vector2(-Wd * 0.5, -top * 0.92),
			O + Vector2(0, -top), O + Vector2(Wd * 0.5, -top * 0.92), O + Vector2(Wd * 1.05, -top * 0.8), O + Vector2(Wd, -BH * 0.2 * k)])
		draw_colored_polygon(back, Color(0.09, 0.05, 0.12, 0.92))
		var bo := back.duplicate()
		bo.append(back[0])
		draw_polyline(bo, ol, 4.0, true)
		draw_polyline(bo, Color(VIO.darkened(0.2), 0.8), 1.5, true)
		# rib slats across the backrest
		for j in 4:
			var y := -top * (0.34 + j * 0.12)
			var hw := Wd * (0.95 - j * 0.05)
			var pts := PackedVector2Array([O + Vector2(-hw, y + 4), O + Vector2(0, y - 3), O + Vector2(hw, y + 4)])
			draw_polyline(pts, ol, 6.5, true)
			draw_polyline(pts, dbone, 3.5, true)
		# femur posts at both sides, knobbed ends
		for sx in [-1.0, 1.0]:
			var a := O + Vector2(Wd * 1.02 * sx, 0)
			var e := O + Vector2(Wd * 1.06 * sx, -top * 0.82)
			_bone_line(a, e, 9.0, dbone, lbone, ol)
			# armrest: a bone at hip height ending in a small skull
			var ay := -BH * 0.42 * k
			var a2 := O + Vector2(Wd * 1.02 * sx, ay)
			var e2 := O + Vector2(Wd * 1.55 * sx, ay + 6.0)
			_bone_line(a2, e2, 7.0, dbone, lbone, ol)
			_skull_knob(e2 + Vector2(0, -2), 8.0 * k, dbone, lbone, ol)
			_skull_knob(e + Vector2(0, -4), 9.0 * k, dbone, lbone, ol)
		# the crown above her head: five bone spikes fanning out, the tallest in the middle, a big skull at its foot
		for i in 5:
			var f := (i - 2) / 2.0
			var root := O + Vector2(f * Wd * 0.55, -top * 0.86)
			var tip := root + Vector2(f * Wd * 0.45, -BH * (0.34 - absf(f) * 0.12) * k)
			var nn := (tip - root).normalized().orthogonal()
			draw_colored_polygon(PackedVector2Array([root + nn * 7.0, tip, root - nn * 7.0]), ol)
			draw_colored_polygon(PackedVector2Array([root + nn * 4.5, tip + (root - tip).normalized() * 3.0, root - nn * 4.5]), dbone)
		_skull_knob(O + Vector2(0, -top * 0.9), 15.0 * k, dbone, lbone, ol)
		for sx2 in [-1.0, 1.0]:
			_skull_knob(O + Vector2(Wd * 0.6 * sx2, -top * 0.84), 10.0 * k, dbone, lbone, ol)

	func _bone_line(a: Vector2, e: Vector2, w: float, dark: Color, lit: Color, ol: Color) -> void:
		draw_line(a, e, ol, w + 4.0, true)
		draw_line(a, e, dark, w, true)
		var n := (e - a).normalized().orthogonal()
		draw_line(a + n * w * 0.2, e + n * w * 0.2, lit, maxf(w * 0.3, 1.0), true)
		for p in [a, e]:
			draw_circle(p, w * 0.85 + 2.0, ol)
			draw_circle(p + Vector2(-w * 0.3, 0), w * 0.5, dark)
			draw_circle(p + Vector2(w * 0.3, 0), w * 0.5, dark)

	func _skull_knob(c: Vector2, r: float, dark: Color, lit: Color, ol: Color) -> void:
		if r < 1.5:
			return
		draw_circle(c, r + 2.0, ol)
		draw_rect(Rect2(c + Vector2(-r * 0.6 - 2.0, r * 0.3), Vector2(r * 1.2 + 4.0, r * 0.85 + 2.0)), ol)
		draw_circle(c, r, dark)
		draw_rect(Rect2(c + Vector2(-r * 0.6, r * 0.35), Vector2(r * 1.2, r * 0.75)), dark)
		draw_circle(c + Vector2(-r * 0.25, -r * 0.35), r * 0.45, lit)
		for sx in [-1.0, 1.0]:
			draw_circle(c + Vector2(r * 0.38 * sx, r * 0.05), r * 0.28, ol)
			draw_circle(c + Vector2(r * 0.38 * sx, r * 0.05), r * 0.1, VIO.lerp(HOT, 0.3))
		draw_line(c + Vector2(0, r * 0.6), c + Vector2(0, r * 1.05), ol, 1.2, true)

	# ---------------------------------------------------------- body states --
	func _body_states() -> void:
		for id in lay.stuns:
			var u := LillyFx.unit(id)
			if LillyFx.shown(u):
				_stun_chains(u, float(lay.stuns[id].t0), false)
		for id in lay.rmarks:
			var u2 := LillyFx.unit(id)
			if LillyFx.shown(u2):
				_r_rings(u2, lay.rmarks[id], false)
		for id in lay.revives:
			var u3 := LillyFx.any_unit(id)
			if LillyFx.shown(u3):
				_cocoon(u3, lay.revives[id], false)
		for id in lay.thralls:
			var u4 := LillyFx.unit(id)
			if LillyFx.shown(u4):
				_thrall_body(u4, lay.thralls[id])
		_mark("b_rings")
		for x in lay.xs:
			_x_chains(x)
		for id in lay.bolts:
			var m: Dictionary = lay.bolts[id]
			if bool(m.get("vis", false)):
				var hist: PackedVector2Array = m.hist
				if hist.size() >= 2:
					LillyFx.band(self, hist.slice(maxi(hist.size() - 5, 0)), 2.0, 12.0, Color(SMOKE, 0.0), Color(DEEP.lerp(SMOKE, 0.5), 0.7))
		_overhead_icons()

	## Q hit: spectral chains snap up out of the ground along the four arms and whip, then fall back.
	func _x_chains(x: Dictionary) -> void:
		var hit := float(x.hit)
		if hit < 0.0:
			return
		var hk := lay.t - hit
		if hk > 0.75:
			return
		var p: Vector2 = x.p
		var L: float = x.len
		var front := LillyFx.ease_out(clampf(hk / 0.12, 0.0, 1.0))
		var amp := 26.0 * (1.0 - clampf((hk - 0.12) / 0.55, 0.0, 1.0))
		var al := 1.0 - clampf((hk - 0.45) / 0.3, 0.0, 1.0)
		for i in 4:
			var arm: Vector2 = (x.dir as Vector2).rotated(float(x.rot) + i * TAU / 4.0)
			var pts := PackedVector2Array()
			var n := 16
			for j in n + 1:
				var s := float(j) / n * front
				# one heavy whip-arc (no jagged lightning wave: R1 V-P2-1)
				var z := amp * sin(PI * clampf(s / maxf(front, 0.01), 0.0, 1.0)) + sin(s * 6.0 - hk * 14.0) * amp * 0.12
				pts.append(p + arm * (L * 0.12 + L * 0.86 * s) - Vector2(0, maxf(z, 0.0)))
			LillyFx.chain(self, pts, 15.0, Color(CHAIN_C, al), -hk * 3.0)
			x["cp%d" % i] = pts

	func _thrall_body(u: Unit, st: Dictionary) -> void:
		var el := lay.t - float(st.t0)
		var hd := LillyFx.headpos(u)
		var ch := LillyFx.hitpos(u)
		# the chains that pull the corpse up out of the grave (first 1.4 s)
		if el < 1.4:
			var al := clampf(el / 0.1, 0.0, 1.0) * (1.0 - clampf((el - 1.0) / 0.4, 0.0, 1.0))
			var R := clampf(u.radius * 2.2, 50.0, 140.0)
			var fy := LillyFx.feet_y(u)
			for k in 4:
				var a := PI * 0.25 + k * PI * 0.5
				var g := u.global_position + Vector2(0, fy) + Vector2(cos(a) * R, sin(a) * R * SQ)
				var pts := LillyFx.curve_pts(g, ch, 0.0, 10, 3.0 * (1.0 - el), lay.t * 40.0, 2.0)
				LillyFx.chain(self, pts, 9.0, Color(0.86, 0.78, 1.0, al), el * 5.0)
		# the spectral chain veil over its face (a diadem bar and hanging strands)
		var va := clampf((el - 0.6) / 0.4, 0.0, 1.0)
		if va <= 0.0:
			return
		var w := clampf(u.radius * 0.6, 12.0, 30.0)
		var top := hd + Vector2(0, -w * 0.45)
		draw_line(top + Vector2(-w, 2), top + Vector2(w, 2), Color(SMOKE, 0.6 * va), 4.0, true)
		draw_line(top + Vector2(-w, 2), top + Vector2(w, 2), Color(VIO.lerp(SILVER, 0.5), 0.95 * va), 2.0, true)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-3, 1), top + Vector2(0, -9), top + Vector2(3, 1)]), Color(VIO.lerp(HOT, 0.3), va))
		for k in 7:
			var x := lerpf(-w * 0.9, w * 0.9, k / 6.0)
			var ln := w * (0.95 - absf(x) / w * 0.5)
			var a2 := top + Vector2(x, 2)
			var sway := sin(lay.t * 3.0 + k) * 1.2
			var b2 := a2 + Vector2(sway, ln)
			draw_line(a2, b2, Color(SILVER.lerp(VIO, 0.35), 0.7 * va), 1.2, true)
			for j in 3:
				draw_circle(a2.lerp(b2, (j + 0.5) / 3.0), 1.2, Color(SILVER, 0.85 * va))

	## The sigils over units, stacked bottom-up: passive curse mark, hunt brand, R diamond.
	func _overhead_icons() -> void:
		var ids := {}
		for id in lay.marks:
			ids[id] = true
		for id in lay.hunts:
			ids[id] = true
		for id in lay.rmarks:
			ids[id] = true
		for id in ids:
			var u := LillyFx.unit(id)
			if not LillyFx.shown(u):
				continue
			var o := LillyFx.overhead(u)
			var slot := 0.0
			if lay.marks.has(id):
				_mark_sigil(_mark_pos(u), lay.marks[id], u is Champion)
				slot += 1.0 if u is Champion else 0.0
			if lay.hunts.has(id):
				_brand(o + Vector2(0, -26.0 * slot - 4.0), lay.hunts[id], false, u is Champion)
				slot += 1.0
			if lay.rmarks.has(id):
				_r_sigil(o + Vector2(0, -26.0 * slot - 6.0), lay.rmarks[id])

	## Where the passive mark sits: champions above the health bar (with the other sigils), everything else just under
	## its health bar, small, so a marked wave stays quiet.
	func _mark_pos(u: Unit) -> Vector2:
		if u is Champion:
			return LillyFx.overhead(u)
		return u.global_position + Vector2(0, u.bar_top() + 11.0 - LillyFx._lift(u))

	## The passive curse mark: an inverted veil diamond, steady (no pulse); it snaps in once and fades out at the end.
	## <= 14 px on minions and zombies' victims, 18 px on champions.
	func _mark_sigil(o: Vector2, st: Dictionary, champ: bool) -> void:
		var snap := LillyFx.ease_out(clampf((lay.t - float(st.t0)) / 0.12, 0.0, 1.0))
		var left := float(st.until) - lay.t
		var al := clampf(left / 0.3, 0.0, 1.0)
		var s := (9.0 if champ else 6.5) * lerpf(1.4, 1.0, snap)
		LillyFx.veil_diamond(self, o, s + 1.5, Color(SMOKE, 0.0), Color(SMOKE, 0.8 * al), 3.5)
		LillyFx.veil_diamond(self, o, s, Color(DEEP, 0.9 * al), Color(HOT, al), 1.5 if not champ else 2.0)

	## The hunt brand: champions 22 px wide with three small green flames; minions/monsters 14 px, no flame, no glow
	## (R1 V-P1-6: a hunted wave must not become a row of burning eyes).
	func _brand(o: Vector2, st: Dictionary, glow_pass: bool, champ: bool) -> void:
		var el := lay.t - float(st.t0)
		var left := float(st.until) - lay.t
		var open := LillyFx.ease_back(clampf(el / 0.22, 0.0, 1.0))
		var al := clampf(left / 0.5, 0.0, 1.0)
		if not champ:
			if not glow_pass:
				LillyFx.eye(self, o + Vector2(0, 8), 7.0, Color(GRN, al), Color(GRN_HOT, al), Color(GRAVE, 0.92 * al), open)
			return
		if glow_pass:
			var g := LillyFx.tex("glow")
			draw_texture_rect(g, Rect2(o - Vector2(22, 14), Vector2(44, 28)), false, Color(GRN, 0.35 * al))
			var fl := LillyFx.tex("flame")
			for k in 3:
				var x := (k - 1) * 8.0
				var fh := (12.0 + 4.0 * sin(lay.t * 17.0 + k * 2.1)) * (1.0 - absf(k - 1) * 0.3) * open
				draw_texture_rect(fl, Rect2(o + Vector2(x - 4.0, -5.0 - fh), Vector2(8.0, fh)), false, Color(GRN.lerp(GRN_HOT, 0.3), 0.75 * al))
			return
		LillyFx.eye(self, o, 11.0, Color(GRN, al), Color(GRN_HOT, al), Color(GRAVE, 0.92 * al), open)

	func _r_sigil(o: Vector2, st: Dictionary) -> void:
		var el := lay.t - float(st.t0)
		var rem := clampf((float(st.until) - lay.t) / maxf(float(st.dur), 0.1), 0.0, 1.0)
		var ally: bool = st.ally
		var pop := LillyFx.ease_back(clampf((el - 0.15) / 0.2, 0.0, 1.0))
		if pop <= 0.0:
			return
		var s := 15.0 * pop
		var line := GOLD_HOT if ally else HOT
		var fill := Color(GOLD_SH, 0.85) if ally else Color(PLUM, 0.9)
		var P := [o + Vector2(0, -s), o + Vector2(s * 0.75, 0), o + Vector2(0, s), o + Vector2(-s * 0.75, 0)]
		draw_colored_polygon(PackedVector2Array(P), fill)
		draw_polyline(PackedVector2Array([P[0], P[1], P[2], P[3], P[0]]), Color(line, 0.3), 2.0, true)
		# doom timer: the bright outline runs down clockwise from the top
		var per := PackedVector2Array([P[0]])
		var total := rem * 4.0
		for k in 4:
			var seg := clampf(total - k, 0.0, 1.0)
			if seg <= 0.0:
				break
			per.append((P[k] as Vector2).lerp(P[(k + 1) % 4], seg))
		if per.size() >= 2:
			draw_polyline(per, line, 2.5, true)
		# the veil: chain strands hanging inside the diamond
		for k in 5:
			var x := lerpf(-s * 0.4, s * 0.4, k / 4.0)
			var y0 := -s + absf(x) * 1.33 + 2.0
			draw_line(o + Vector2(x, y0), o + Vector2(x, y0 + s * (0.9 - absf(x) / s)), Color(line, 0.8), 1.0, true)

	# ---------------------------------------------------------- glow states --
	func _glow_states() -> void:
		var g := LillyFx.tex("glow")
		var cores: Array = []
		for x in lay.xs:
			var hit := float(x.hit)
			if hit < 0.0:
				continue
			var hk := lay.t - hit
			# additive light stays inside the X geometry, full for <= 0.1 s, then gone by 0.3 s (R1 V-P1-1)
			var a := 1.0 - clampf((hk - 0.1) / 0.2, 0.0, 1.0)
			var p: Vector2 = x.p
			var L: float = x.len
			var h: float = float(x.w) * 0.5
			if a > 0.0:
				for i in 4:
					var arm: Vector2 = (x.dir as Vector2).rotated(float(x.rot) + i * TAU / 4.0)
					var side := arm.orthogonal() * h
					draw_colored_polygon(PackedVector2Array([p + side, p + arm * L, p - side]), Color(VIO, 0.16 * a))
				# the short bright core: only the centre sweet spot, and only one where two X's overlap (crowd stacking)
				var stacked := false
				for c0 in cores:
					if (c0 as Vector2).distance_to(p) < float(x.r) * 2.0:
						stacked = true
				if not stacked:
					cores.append(p)
					var cr := float(x.r) * 0.7
					draw_texture_rect(g, Rect2(p - Vector2(cr, cr * 0.8), Vector2(cr * 2.0, cr * 1.6)), false, Color(VIO.lerp(HOT, 0.6), 0.36 * a))
			for i in 4:
				var cp = x.get("cp%d" % i)
				if cp is PackedVector2Array and hk < 0.75:
					var ca := 1.0 - clampf((hk - 0.45) / 0.3, 0.0, 1.0)
					LillyFx.band(self, cp, 26.0, 10.0, Color(VIO, 0.22 * ca), Color(VIO, 0.1 * ca))
			var pop := lerpf(1.3, 1.0, LillyFx.ease_out(clampf(hk / 0.12, 0.0, 1.0)))
			LillyFx.skull(self, p, float(x.r) * 0.72 * pop, Color(VIO.lerp(HOT, 0.3), 0.45 * (1.0 - clampf(hk / 0.6, 0.0, 1.0))), 3.0)
		_mark("gl_x")
		for id in lay.marks:
			var um := LillyFx.unit(id)
			if LillyFx.shown(um) and um is Champion:
				var om := LillyFx.overhead(um)
				draw_texture_rect(g, Rect2(om - Vector2(18, 18), Vector2(36, 38)), false, Color(VIO, 0.4))
		for ln in lay.lines:
			var el := lay.t - float(ln.t0)
			var hit2 := float(ln.hit)
			var p2: Vector2 = ln.p
			var dir: Vector2 = ln.dir
			var L2: float = ln.len
			if hit2 < 0.0:
				var head := LillyFx.ease_out(clampf(el / 0.28, 0.0, 1.0)) * L2
				var a2 := 1.0 if el < float(ln.dur) + 0.05 else 0.0
				# violet light around the links: wide and dim, no bright core line (the links stay dark-edged on top)
				var on2 := dir.orthogonal()
				var e2 := p2 + dir * head
				draw_polygon(PackedVector2Array([p2 + on2 * 30.0, e2 + on2 * 30.0, e2, p2]), PackedColorArray([Color(VIO, 0.0),
					Color(VIO, 0.0), Color(VIO, 0.2 * a2), Color(VIO, 0.1 * a2)]))
				draw_polygon(PackedVector2Array([p2 - on2 * 30.0, e2 - on2 * 30.0, e2, p2]), PackedColorArray([Color(VIO, 0.0),
					Color(VIO, 0.0), Color(VIO, 0.2 * a2), Color(VIO, 0.1 * a2)]))
				draw_texture_rect(g, Rect2(e2 - Vector2.ONE * 36.0, Vector2.ONE * 72.0), false, Color(VIO, 0.55 * a2))
			else:
				var hk2 := lay.t - hit2
				var a3 := 1.0 - clampf(hk2 / 0.4, 0.0, 1.0)
				if a3 > 0.0:
					# a narrow wave of grave-light racing out along the line (no flat full-rectangle flash)
					var o := dir.orthogonal() * float(ln.w) * 0.5
					var wv := LillyFx.ease_out(clampf(hk2 / 0.22, 0.0, 1.0))
					var wa := 1.0 - clampf((hk2 - 0.16) / 0.24, 0.0, 1.0)
					var hx := p2 + dir * L2 * wv
					var tl := p2 + dir * maxf(L2 * wv - 140.0, 0.0)
					draw_polygon(PackedVector2Array([tl + o * 0.85, hx + o * 0.85, hx - o * 0.85, tl - o * 0.85]), PackedColorArray([Color(GRN_DEEP, 0.0), Color(GRN, 0.1 * wa),
						Color(GRN, 0.1 * wa), Color(GRN_DEEP, 0.0)]))
					draw_line(hx + o * 0.85, hx - o * 0.85, Color(GRN, 0.35 * wa), 2.0, true)
					for sgi in 2:
						var sg := 1.0 if sgi == 0 else -1.0
						draw_line(p2 + o * sg, p2 + dir * L2 * wv + o * sg, Color(VIO.lerp(HOT, 0.5), 0.7 * a3), 2.0, true)
		_mark("gl_e")
		# projectiles
		for id in lay.bolts:
			var m: Dictionary = lay.bolts[id]
			if not bool(m.get("vis", false)) or not m.has("pos"):
				continue
			var pos: Vector2 = m.pos
			var hist: PackedVector2Array = m.hist
			if hist.size() >= 2:
				var sh := hist.slice(maxi(hist.size() - 4, 0))
				LillyFx.band(self, sh, 2.0, 14.0, Color(VIO, 0.0), Color(VIO, 0.9))
				LillyFx.band(self, sh, 1.0, 5.0, Color(HOT, 0.0), Color(HOT, 0.9))
			# violet body with a small lilac core (not a white blob): reads as hers, not as a generic tracer
			draw_texture_rect(g, Rect2(pos - Vector2.ONE * 26.0, Vector2.ONE * 52.0), false, Color(VIO.lerp(DEEP, 0.2), 0.7))
			draw_texture_rect(g, Rect2(pos - Vector2.ONE * 8.0, Vector2.ONE * 16.0), false, Color(HOT, 0.9))
			var fl := LillyFx.tex("flare")
			draw_set_transform(pos, lay.t * 9.0, Vector2.ONE)
			draw_texture_rect(fl, Rect2(-Vector2.ONE * 13.0, Vector2.ONE * 26.0), false, Color(VIO.lerp(HOT, 0.5), 0.75))
			draw_set_transform(Vector2.ZERO)
			var age := lay.t - float(m.t0)
			if age < 0.2 and hist.size() >= 3:
				LillyFx.chain(self, hist.slice(maxi(hist.size() - 4, 0)), 6.0, Color(SILVER, 0.8 * (1.0 - age / 0.2)), 0.0)
		for id in lay.cards:
			var m2: Dictionary = lay.cards[id]
			if not bool(m2.get("vis", false)) or not m2.has("pos"):
				continue
			var cc := LillyFx.card_col(str(m2.card))
			var hist2: PackedVector2Array = m2.hist
			if hist2.size() >= 2:
				LillyFx.band(self, hist2, 2.0, 16.0, Color(VIO, 0.0), Color(VIO.lerp(cc, 0.35), 0.75))
				LillyFx.band(self, hist2, 1.0, 5.0, Color(HOT, 0.0), Color(HOT, 0.8))
			var pos2: Vector2 = m2.pos
			draw_texture_rect(g, Rect2(pos2 - Vector2.ONE * 34.0, Vector2.ONE * 68.0), false, Color(cc, 0.75))
		_mark("gl_proj")
		# brands, R ring glow, thrall eyes, hunting zombie eyes and tethers, loaded hand glow
		for id in lay.hunts:
			var u := LillyFx.unit(id)
			if not LillyFx.shown(u):
				continue
			var slot := 1.0 if lay.marks.has(id) and u is Champion else 0.0
			_brand(LillyFx.overhead(u) + Vector2(0, -26.0 * slot - 4.0), lay.hunts[id], true, u is Champion)
		for id in lay.rmarks:
			var u2 := LillyFx.unit(id)
			if not LillyFx.shown(u2):
				continue
			var st: Dictionary = lay.rmarks[id]
			var hp2 := LillyFx.hitpos(u2)
			var col := GOLD if bool(st.ally) else VIO
			var k := 0.14 + 0.3 * float(st.pulse)
			var rr := _ring_r(u2) * 1.8
			draw_texture_rect(g, Rect2(hp2 - Vector2(rr, rr * 0.7), Vector2(rr * 2.0, rr * 1.4)), false, Color(col, k))
		for id in lay.revives:
			var u3 := LillyFx.any_unit(id)
			if not LillyFx.shown(u3) or (int(u3.flags) & Unit.F_STASIS) == 0:
				continue
			var hp3 := LillyFx.hitpos(u3)
			var bh := LillyFx.body_h(u3)
			draw_texture_rect(g, Rect2(hp3 - Vector2(bh * 0.6, bh * 0.75), Vector2(bh * 1.2, bh * 1.5)), false,
				Color(GOLD, 0.45 + 0.15 * sin(lay.t * 6.0)))
		for id in lay.thralls:
			var u4 := LillyFx.unit(id)
			if not LillyFx.shown(u4):
				continue
			var el4 := lay.t - float(lay.thralls[id].t0)
			var ea := clampf((el4 - 0.8) / 0.3, 0.0, 1.0)
			var hd := LillyFx.headpos(u4)
			var w := clampf(u4.radius * 0.25, 4.0, 10.0)
			for sx in [-1.0, 1.0]:
				var ep := hd + Vector2(w * sx, 1.0)
				draw_texture_rect(g, Rect2(ep - Vector2.ONE * 9.0, Vector2.ONE * 18.0), false, Color(GRN, 0.9 * ea))
				draw_texture_rect(g, Rect2(ep - Vector2.ONE * 3.0, Vector2.ONE * 6.0), false, Color(GRN_HOT, ea))
		# hunt tethers: 1.5 px, alpha <= 0.35, only in the first second after E
		for pr in lay.tethers:
			var z: Unit = pr[0]
			var tg: Unit = pr[1]
			if not is_instance_valid(z) or not is_instance_valid(tg) or not tg.is_visible_in_tree():
				continue
			var ta := float(pr[2])
			var a4 := LillyFx.hitpos(z)
			var b4 := LillyFx.hitpos(tg)
			draw_line(a4, b4, Color(EMBER.lerp(GRN, 0.35), 0.16 * ta), 1.5, true)
		_mark("gl_tethers")
		# zombie eyes at the eye_L / eye_R sockets (the sprites have dark sockets with a pinpoint, the VFX owns the
		# light): a death-green pinpoint + small halo, red-orange and a bit bigger while hunting (every clip, run@hunt
		# too unless EYES_BAKED_HUNT); none when the zombie faces away
		for z in lay.zombies:
			if not is_instance_valid(z) or z.dead or not z.is_visible_in_tree():
				continue
			var hunt := bool(z.hunting)
			if EYES_BAKED_HUNT and hunt and z.sprite != null and str(z.sprite.animation).begins_with("run@hunt"):
				continue
			if not hunt and z.sprite == null:
				continue   # the stock circle draws its own eyes
			var eyes := LillyFx.zombie_eyes(z)
			var ec := EMBER if hunt else GRN
			var core := Color(1.0, 0.8, 0.5) if hunt else GRN_HOT
			var es := 4.5 if hunt else 3.5
			for ep in eyes:
				draw_texture_rect(g, Rect2((ep as Vector2) - Vector2.ONE * es, Vector2.ONE * es * 2.0), false, Color(ec, 0.6 if hunt else 0.5))
				draw_rect(Rect2((ep as Vector2) - Vector2.ONE * 0.75, Vector2.ONE * 1.5), core)
		for id in lay.lil:
			var cl := LillyFx.unit(id)
			if LillyFx.shown(cl) and not cl.dead:
				_lilly_light(cl, g)
		for id in lay.lil:
			var st2: Dictionary = lay.lil[id]
			if int(st2.phase) != 3:
				continue
			var c := LillyFx.unit(id)
			if not LillyFx.shown(c) or LillyFx.card_gone(c):
				continue
			var hand := c.global_position + LillyFx.socket(c, "card")
			var cc2 := LillyFx.card_col(str(st2.card))
			var pul := 0.5 + 0.5 * sin(lay.t * 8.0)
			draw_texture_rect(g, Rect2(hand - Vector2.ONE * 30.0, Vector2.ONE * 60.0), false, Color(cc2, 0.55 + 0.25 * pul))
		_mark("gl_units")

	# ------------------------------------------------------------ ui states --
	func _ui_states() -> void:
		# the thrown cards: the real card (small/ art) spinning flat in flight
		for id in lay.cards:
			var m: Dictionary = lay.cards[id]
			if not bool(m.get("vis", false)) or not m.has("pos"):
				continue
			var tx: Texture2D = m.get("tex")
			if tx == null:
				continue
			# the projectile can spawn a frame before her sprite reaches the release frame: while the sprite still
			# shows the card in her hand, don't draw a second one
			var thrower := LillyFx.any_unit(m.get("src", -1))
			if thrower != null and LillyFx.clip_of(thrower) == "attack_finisher" and not LillyFx.card_gone(thrower) \
					and lay.t - float(m.t0) < 0.12:
				continue
			var sz := THROWN
			var pos: Vector2 = m.pos
			draw_set_transform_matrix(Transform2D(0.0, pos) * Transform2D(0.0, Vector2(1.0, 0.5), 0.0, Vector2.ZERO) * Transform2D(float(m.spin), Vector2.ZERO))
			LillyFx.card_face(self, tx, Rect2(-sz * 0.5, sz), str(m.card), 1.0, 1.0)
			draw_set_transform(Vector2.ZERO)
		# the held card over her head (everyone) / the loaded card's glow at her card socket with its timer ring
		for id in lay.lil:
			var st: Dictionary = lay.lil[id]
			var ph: int = st.phase
			if ph < 2 or str(st.card) == "":
				continue
			var c := LillyFx.unit(id)
			if not LillyFx.shown(c):
				continue
			var tx2 := LillyFx.card_tex(str(st.card), true)
			if tx2 == null:
				continue
			if ph == 2:
				var since := lay.t - float(st.pick_t)
				var pk = lay.picks.get(id)
				if pk is Dictionary and float(pk.pick_t) >= 0.0 and since < 0.26:
					continue
				var pop := LillyFx.ease_back(clampf(since / 0.2, 0.0, 1.0)) if since < 0.4 else 1.0
				_held_card(lay._over_center(c), tx2, pop, float(id), str(st.card))
			else:
				var since2 := lay.t - float(st.load_t)
				if since2 < 0.14 or LillyFx.card_gone(c):
					continue
				var hp := c.global_position + LillyFx.socket(c, "card")
				_hand_card(c, hp, tx2, str(st.card))
				# enemies must still see WHICH card is loaded (review R3 P1-1): a 70 % float card stays over her head
				_held_card(lay._over_center(c), tx2, 0.7, float(id), str(st.card))

	## Her eye glints (violet, 1.5 px core + 3 px halo, brighter while casting) and the Q / E / R cast light at her hands
	## (and the veil for Q / R), ramping to the clip's hit frame and fading in 3 frames after it.
	func _lilly_light(c: Unit, g: Texture2D) -> void:
		var clip := LillyFx.clip_of(c)
		var k := 0.0
		var sc = c.get("shown_clip")
		if clip in CAST_LIGHT and sc is Dictionary:
			var fr: int = c.sprite.frame
			var hit := maxi(int(sc.get("hit", -1)), 0)
			k = float(fr + 1) / float(hit + 1) if fr <= hit else maxf(0.0, 1.0 - float(fr - hit) / 3.0)
		var base := c.global_position
		var eye_k := 1.0 + 0.8 * k
		for e in LillyFx.lilly_eyes(c):
			var ep: Vector2 = base + e
			var hs := 2.6 + 1.2 * k
			draw_texture_rect(g, Rect2(ep - Vector2.ONE * hs, Vector2.ONE * hs * 2.0), false, Color(VIO, 0.42 * eye_k))
			draw_rect(Rect2(ep - Vector2(0.75, 0.6), Vector2(1.5, 1.2)), Color(EYE_CORE, minf(0.75 * eye_k, 1.0)))
		if k <= 0.0:
			return
		var info: Array = CAST_LIGHT[clip]
		var col: Color = info[0]
		if clip == "cast_e" and c.sprite.frame >= maxi(int(sc.get("hit", 0)), 0):
			col = GRN
		for n in ["hand_R", "hand_L"]:
			var o := LillyFx.socket(c, n)
			var hp := base + o
			var fk := LillyFx.front_k(c, n) * k
			var r := 10.0 + 12.0 * k
			draw_texture_rect(g, Rect2(hp - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(col, 0.55 * fk))
			draw_texture_rect(g, Rect2(hp - Vector2.ONE * 4.0, Vector2.ONE * 8.0), false, Color(HOT, 0.42 * fk))
		if bool(info[1]):
			var vp := base + LillyFx.socket(c, "veil")
			draw_texture_rect(g, Rect2(vp - Vector2(18, 12) * k, Vector2(36, 24) * k), false, Color(col, 0.28 * k))

	## The held card: MTG-shaped (rounded corners), its identity colour as rim and halo, slowly turning; readable by
	## enemies at game zoom (46x64 world px from the 128 px small/ art).
	func _held_card(c: Vector2, tx: Texture2D, pop: float, seed: float, card: String) -> void:
		var t := lay.t + seed
		var sx := (0.86 + 0.14 * cos(t * 1.3)) * pop
		var tilt := 0.06 * sin(t * 0.9)
		var sz := OVERHEAD
		var g := LillyFx.tex("glow")
		var cc := LillyFx.card_col(card)
		var pul := 0.5 + 0.5 * sin(t * 3.0)
		draw_texture_rect(g, Rect2(c - sz * 0.9, sz * 1.8), false, Color(cc, 0.4 + 0.12 * pul))
		draw_set_transform(c, tilt, Vector2(sx, pop))
		LillyFx.card_face(self, tx, Rect2(-sz * 0.5, sz), card, 1.0, 0.85 + 0.15 * pul)
		# a glint sweeping across the card's face
		var gk := fposmod(t * 0.45, 1.0)
		if gk < 0.4:
			var x := lerpf(-sz.x * 0.5, sz.x * 0.5, gk / 0.4)
			draw_line(Vector2(x, -sz.y * 0.5 + 3.0), Vector2(clampf(x - 14.0, -sz.x * 0.5 + 2.0, sz.x * 0.5 - 2.0), sz.y * 0.5 - 3.0), Color(1, 1, 1, 0.3), 3.0, true)
		draw_set_transform(Vector2.ZERO)

	## The loaded card: the real sprite bakes the card in her hand, so with sockets this is only the card's glow at the
	## `card` socket; the stand-in also gets a small card. The ring is the 10 s timer.
	func _hand_card(c: Unit, hp: Vector2, tx: Texture2D, card: String) -> void:
		var cc := LillyFx.card_col(card)
		if not LillyFx.has_sockets(c):
			var flick := sin(lay.t * 3.5) * 0.12
			var sx := 1.0 if cos(c.face_angle) >= 0.0 else -1.0
			draw_set_transform(hp, (0.35 + flick) * sx, Vector2.ONE)
			LillyFx.card_face(self, tx, Rect2(-HAND_CARD * 0.5, HAND_CARD), card, 1.0, 1.0)
			draw_set_transform(Vector2.ZERO)
		var left := clampf(float(c.counters.get("lilly_load_left", 0.0)) / 10.0, 0.0, 1.0)
		draw_arc(hp, 22.0, 0, TAU, 40, Color(SMOKE, 0.6), 5.0, true)
		draw_arc(hp, 22.0, -PI * 0.5, -PI * 0.5 + TAU * left, 40, Color(cc.lerp(HOT, 0.3), 0.95), 2.5, true)

	## The pick UI on her screen: two MTG cards >= 110x154 screen px above the press point. The one on the cursor's
	## side lifts, lights up in its identity colour with a gold rim, and shows its name under it; the other dims.
	func _pick_ui(pk: Dictionary) -> void:
		if float(pk.pick_t) >= 0.0:
			return
		var back := LillyFx.card_tex("back")
		var sel: Array = pk.sel
		var g := LillyFx.tex("glow")
		var P := LillyFx.pick_size()
		var zk := P.x / PICK_SCREEN.x   # world px per screen px
		var best := 0 if float(sel[0]) >= float(sel[1]) else 1
		for i in 2:
			var f := clampf((lay.t - float(pk.t0) - 0.05 * i) / 0.2, 0.0, 1.0)
			if f <= 0.0:
				continue
			var s := float(sel[i])
			var flip := absf(cos(f * PI))
			var face := f >= 0.5
			var rise := (1.0 - LillyFx.ease_out(f)) * 26.0 * zk
			var c := lay._pick_center(pk, i, s) + Vector2(0, rise)
			var sz := P * (0.94 + 0.06 * s)
			var card := str(pk.offer[i])
			var tx := LillyFx.card_tex(card) if face else back
			var cc := LillyFx.card_col(card)
			# drop shadow (soft, keeps the rounded corners) and the identity-colour halo on the chosen side
			draw_texture_rect(g, Rect2(c - sz * 0.62 + Vector2(0, 6) * zk, sz * 1.24), false, Color(0, 0, 0, 0.55))
			if s > 0.02 and face:
				draw_texture_rect(g, Rect2(c - sz * 0.85, sz * 1.7), false, Color(cc, 0.55 * s))
			draw_set_transform(c, (i * 2 - 1) * 0.05 * (1.0 - s), Vector2(maxf(flip, 0.02), 1.0))
			if tx != null:
				var dim := lerpf(0.5, 1.0, s) if face else 1.0
				if face:
					LillyFx.card_face(self, tx, Rect2(-sz * 0.5, sz), card, dim, s, GOLD_HOT)
				else:
					draw_texture_rect(tx, Rect2(-sz * 0.5, sz), false)
			draw_set_transform(Vector2.ZERO)
			if face and i == best and s > 0.3:
				_card_label(c + Vector2(0, sz.y * 0.5 + 18.0 * zk), card, s, zk)
		var font := ThemeDB.fallback_font
		var at: Vector2 = Vector2(pk.aim) + Vector2(-110, 14) * zk
		var fs := int(round(12.0 * zk))
		draw_string_outline(font, at, "move left / right, release W", HORIZONTAL_ALIGNMENT_CENTER, 220 * zk, fs, int(4 * zk), Color(0, 0, 0, 0.85))
		draw_string(font, at, "move left / right, release W", HORIZONTAL_ALIGNMENT_CENTER, 220 * zk, fs, Color(1.0, 0.9, 0.75, 0.85))

	## The card's name under a pick card: 17 screen px, white on a dark outline with an identity-colour underline.
	func _card_label(at: Vector2, card: String, a: float, zk: float) -> void:
		var font := ThemeDB.fallback_font
		var nm := LillyFx.card_name(card)
		var fs := int(round(17.0 * zk))
		var wd := 260.0 * zk
		var p := at + Vector2(-wd * 0.5, 0)
		var cc := LillyFx.card_col(card)
		draw_string_outline(font, p, nm, HORIZONTAL_ALIGNMENT_CENTER, wd, fs, int(round(6.0 * zk)), Color(0.04, 0.02, 0.06, 0.92 * a))
		draw_string(font, p, nm, HORIZONTAL_ALIGNMENT_CENTER, wd, fs, Color(1.0, 0.96, 0.9, a))
		var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_line(at + Vector2(-tw * 0.5, 5.0 * zk), at + Vector2(tw * 0.5, 5.0 * zk), Color(SMOKE, 0.8 * a), 4.0 * zk, true)
		draw_line(at + Vector2(-tw * 0.5, 5.0 * zk), at + Vector2(tw * 0.5, 5.0 * zk), Color(cc, a), 2.0 * zk, true)


# ============================================================ look binder ===

## Added to the "lilly_bolt" / "lilly_card" projectiles: the default drawing is skipped (Kits look) and the layer
## draws them from the projectile's live position.
class LookBind extends Node2D:
	var kind := "bolt"

	func _ready() -> void:
		var p := get_parent() as Projectile
		var lay := LillyFx.layer(Game.world)
		if p == null or lay == null:
			return
		lay.bind(p, kind)

	func _exit_tree() -> void:
		var p := get_parent() as Projectile
		var w := Game.world
		var lay := LillyFx.layer(w) if w != null else null
		if lay != null and p != null:
			lay.unbind(p)
