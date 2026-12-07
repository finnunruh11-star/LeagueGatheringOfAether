class_name ClorindeFx
extends Node2D
## Clorinde's drawn effects (characters/clorinde), played on every client from "cfx" fx events (ClorindeKit's
## "clorinde_vfx" effect). `k` is the effect; `p` where, `c` her net id, `u` the unit hit, `dir` the aim.
## Effects sit on her weapons: the host sends where her pistol's muzzle (`m`), blade tip (`b`) and hilt (`h`) are
## in the cast's hit frame (her sprite's sockets), and the ones that last follow the sockets drawn on this screen.
##   flash    Q: a blinding muzzle flash that throws a short fan of light toward `dir` (`r` reach, `ang` degrees).
##            It is light, not a hitbox: soft-edged, no outline, gone in half a second
##   dazzle   Q: an enemy caught in it; its own player's screen flashes white
##   release  W: the crescent leaves the blade (`len`: how far ahead of her it appears)
##   fade     W: the crescent burns out where its flight ends
##   shade    W: her Nightvigil Shade - a violet copy of her own sword cut - strikes `u` (`i` alternates the side)
##   vigil    E: the pistol comes out, lightning runs out along the ground
##   coil     E recast: the blade charges during the wind-up (`tier` 0-2; 2 = Pact, crimson)
##   shot     a pistol shot's muzzle flash, on the muzzle of the shot's pose
##   impact   a shot striking `u` ("at": "target"): a white-hot pinpoint where it goes in, a short needle out the
##            other side and a few sparks along the shot (it came from `o`). Bigger on a crit; with `pr` (a shot
##            that pierces) the tracer goes on through for `pr`
##   lunge    E recast: the streak her blade leaves, `len` long toward `dir` at `speed`
##   cut      E recast: a cut through `u` along the dash. At full Bond one of the three delayed, crimson cuts
##            (`i` = which, fanned out); with `tier` below 2 a violet one
##   land     E recast: where the lunge ends
##   bond     passive: her Bond of Life is paid off
##   blink    R: one flicker, lightning from `a` to `p`
##   fall     R: the last bolt comes down on `u`
## Nothing here changes the game, and nothing here makes a sound: her sounds are "sound" effects in her JSON.

const VIOLET := Color(0.706, 0.549, 1.0)
const PALE := Color(0.91, 0.863, 1.0)
const CRIMSON := Color(1.0, 0.435, 0.604)
const DURS := {"shot": 0.1, "impact": 0.14, "flash": 0.3, "flash_ground": 0.5, "dazzle": 0.34, "release": 0.2, "fade": 0.2, "shade": 0.44, "vigil": 0.5,
	"coil": 0.2, "lunge": 1.0, "cut": 0.36, "land": 0.38, "bond": 0.6, "blink": 0.17, "fall": 0.5}
const GROUND := ["flash_ground", "vigil", "land", "bond"]       # drawn under the units
const ON_TARGET := ["dazzle", "shade", "cut", "fall", "impact"]
const ON_CASTER := ["coil", "vigil", "bond"]
const SOCKETS := {"m": "muzzle", "b": "sword_tip", "h": "sword_base"}     # fx key -> sprite socket
const FEET := 49.0            # a champion's feet are this far below its position (sprites stand on that point)
const SHADE_HIT := 0.12       # seconds into "shade" at which its cut lands (the damage is delayed by the same)
const BLADE_SPRITE := "fx/surging_blade.png"
const BLADE_SIZE := 150.0

static var _add_mat: CanvasItemMaterial = null

var k := ""
var d := {}
var t := 0.0
var dur := 0.4
var w: World
var glow: Node2D              # additive layer
var rng := RandomNumberGenerator.new()
var rays: Array = []          # flash: [angle (-1..1 of the half angle), length (0..1), width]; vigil: bolts
var jag := PackedVector2Array()
var jag_tick := -1
var side := 1.0
var tex: Texture2D = null
var origin := Vector2.INF     # lunge: where her hilt was drawn when the dash began (world), on this screen
var head := Vector2.ZERO      # lunge: where it is now
var blade := Vector2.ZERO     # lunge: from her hilt to her blade's point, as drawn
var run := 0.0                # lunge: how far along the dash the hilt has come
var mine := {}                # the sockets of the cast's hit frame as this screen draws her (key -> world point)
var from_model := false       # she is drawn from her 3D model on this screen
var aim := Vector2.RIGHT      # impact: the way the shot went
var tracking := true
var stopped_at := 0.0


static func add_mat() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


static func play(world: World, data: Dictionary) -> void:
	if world == null:
		return
	var kind := str(data.get("k", ""))
	_spawn(world, kind, data)
	if kind == "flash":
		_spawn(world, "flash_ground", data)


static func _spawn(world: World, kind: String, data: Dictionary) -> void:
	var f := ClorindeFx.new()
	f.w = world
	f.k = kind
	f.d = data
	f.dur = float(data.get("dur", DURS.get(kind, 0.4)))
	f.position = data.get("p", Vector2.ZERO)
	f.rng.seed = hash(kind) + int(data.get("c", 0)) * 7919 + Time.get_ticks_usec()
	f.glow = Node2D.new()
	f.glow.material = add_mat()
	f.glow.draw.connect(f._draw_glow)
	f.add_child(f.glow)
	(world.under_layer if kind in GROUND else world.fx_layer).add_child(f)
	f._begin()


static func unit(id) -> Unit:
	if Game.world == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


## Where something `height` px above her feet and `reach` px in front of her is drawn (her sprites are seen
## from above at an angle, so reach toward or away from the camera is shortened). Only a guess: used when her
## sprite has no sockets.
static func body(dir: Vector2, reach: float, height: float) -> Vector2:
	return Vector2(dir.x * reach, dir.y * reach * 0.67 + FEET - height)


## A point of her sprite in the cast's hit frame, relative to this effect (`key`: "m" muzzle, "b" blade tip, "h"
## hilt): where this screen draws it, else where the host's does (sent along), else guessed.
func anchor(key: String, reach: float, height: float) -> Vector2:
	var v = mine.get(key, d.get(key))
	if v is Vector2:
		return v - position
	return body(d.get("dir", Vector2.RIGHT), reach, height)


## Every screen draws her its own way (from her sheets or her model, which turns freely), so the hit frame's
## sockets are worked out again here - if this screen already knows of the cast (`q`, its number), which it
## does unless the effect arrives ahead of the cast itself (a blink).
func _find_sockets() -> void:
	var u := unit(d.get("c", 0))
	if u == null:
		return
	from_model = u.modelled()
	if not d.has("q") or int(d.q) != u.anim_seq:
		return
	for key in SOCKETS:
		var at := u.action_point(SOCKETS[key])
		if at.is_finite():
			mine[key] = at


## Where one of her sockets is drawn on this screen right now, relative to this effect (guessed without sockets).
func live(socket_name: String, reach: float, height: float) -> Vector2:
	var u := unit(d.get("c", 0))
	if u == null:
		return body(d.get("dir", Vector2.RIGHT), reach, height)
	var s := u.socket(socket_name)
	if s.is_finite():
		return s - position
	return u.global_position - position + body(d.get("dir", Vector2.RIGHT), reach, height)


func tier_color() -> Color:
	return CRIMSON if int(d.get("tier", 0)) >= 2 else VIOLET


func _begin() -> void:
	var lay := w.fx_layer
	var at := position
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	_find_sockets()
	match k:
		"shot":
			Vfx.particles(lay, at + anchor("m", 58.0, 90.0), PALE, 5, 240.0, 0.2, 2.0, Vector2(0, -60), dir, 24.0, true)
		"impact":
			var from: Vector2 = d.get("o", at - dir)
			aim = (at - from).normalized() if at.distance_to(from) > 1.0 else dir
			if d.has("pr"):
				dur = 0.2
			elif d.get("crit", false):
				dur = 0.18
			Vfx.particles(lay, at + _impact_point(), PALE, 6 if d.get("crit", false) else 3, 380.0, 0.16, 1.6, Vector2(0, 140), aim, 22.0, true)
		"flash":
			var m := at + anchor("m", 58.0, 90.0)
			Vfx.flash(lay, m, Color(1.0, 0.98, 0.9, 0.95), 130.0, 0.16)
			Vfx.flash(lay, m, Color(1.0, 0.9, 0.62, 0.5), 105.0, 0.18, Vfx.ring(), 1.35)
			var half := float(d.get("ang", 60.0)) * 0.5
			Vfx.particles(lay, m, Color(1.0, 0.94, 0.7), 28, 780.0, 0.3, 3.0, Vector2(0, 260), dir, half + 6.0, true)
			Vfx.particles(lay, m, Color(0.85, 0.74, 1.0), 12, 420.0, 0.5, 2.5, Vector2(0, -60), dir, half + 14.0, true)
			w.shake_at(at, 5.0)
		"flash_ground":
			for i in 11:
				rays.append([rng.randf_range(-0.92, 0.92), rng.randf_range(0.5, 1.0), rng.randf_range(3.0, 8.0)])
		"dazzle":
			var u := unit(d.get("u", 0))
			var c: Vector2 = (u.global_position if u != null else at) + Vector2(0, -34)
			Vfx.flash(lay, c, Color(1.0, 0.99, 0.93, 0.85), (u.radius if u != null else 40.0) * 1.7, 0.2)
			Vfx.particles(lay, c, Color(1.0, 0.96, 0.8), 8, 260.0, 0.35, 2.5, Vector2.ZERO, Vector2.UP, 180.0, true)
			var lc = w.local_champion
			if lc != null and u == lc:
				w.hud.screen_flash(Color(1.0, 0.98, 0.92, 0.8), 0.4)
		"release":
			var b := at + anchor("b", 96.0, 104.0)
			Vfx.flash(lay, b, Color(PALE, 0.8), 34.0, 0.12)
			Vfx.particles(lay, b, PALE, 7, 460.0, 0.24, 2.2, Vector2.ZERO, dir, 30.0, true)
		"fade":
			var def = Game.characters.get(str(d.get("ch", "")))
			if def is Dictionary and def.pack.files.has(BLADE_SPRITE):
				tex = Content.char_texture(str(d.ch), BLADE_SPRITE)
			Vfx.particles(lay, at, PALE, 14, 300.0, 0.4, 2.6, Vector2.ZERO, dir, 50.0, true)
		"shade":
			side = 1.0 if int(d.get("i", 0)) % 2 == 0 else -1.0
			w.schedule_visual(SHADE_HIT, func():
				var u := unit(d.get("u", 0))
				var c: Vector2 = (u.global_position if u != null else at) + Vector2(0, -28)
				Vfx.particles(lay, c, PALE, 9, 360.0, 0.3, 2.6, Vector2(0, 200), -_shade_offset(u).normalized(), 30.0, true))
		"vigil":
			var m := at + anchor("m", 58.0, 96.0)
			Vfx.flash(lay, m, Color(PALE, 0.9), 54.0, 0.16)
			Vfx.flash(lay, at + Vector2(0, -30), Color(VIOLET, 0.6), 80.0, 0.28)
			Vfx.particles(lay, m, PALE, 10, 300.0, 0.3, 2.4, Vector2.ZERO, dir, 60.0, true)
			Vfx.particles(lay, at + Vector2(0, -20), PALE, 14, 240.0, 0.6, 2.8, Vector2(0, -160), Vector2.UP, 75.0, true)
		"lunge":
			if from_model:      # the crack of lightning under her feet as she kicks off
				Vfx.play(lay, "star", at + Vector2(0, FEET - 8.0), rng.randf() * TAU, 0.8, tier_color().lightened(0.5))
			Vfx.flash(lay, at + Vector2(0, -30), Color(tier_color().lightened(0.3), 0.8), 70.0, 0.2)
			Vfx.particles(lay, at + Vector2(0, FEET - 6.0), tier_color().lightened(0.3), 10, 320.0, 0.3, 2.6, Vector2(0, 200), -dir, 40.0, true)
		"cut":
			var u := unit(d.get("u", 0))
			var c: Vector2 = (u.global_position if u != null else at) + Vector2(0, -30)
			Vfx.particles(lay, c, cut_color().lightened(0.25), 9, 380.0, 0.3, 2.6, Vector2(0, 200), _cut_dir(), 28.0, true)
		"land":
			var col := tier_color()
			Vfx.particles(lay, at + Vector2(0, 30), col.lightened(0.25), 8 + 6 * int(d.get("tier", 0)), 300.0, 0.35, 2.6, Vector2(0, 240), -dir, 70.0, true)
			if int(d.get("tier", 0)) >= 2:
				w.shake_at(at, 3.5)
		"bond":
			Vfx.particles(lay, at + Vector2(0, -10), CRIMSON.lightened(0.2), 18, 150.0, 0.8, 3.0, Vector2(0, -150), Vector2.UP, 60.0, true)
		"blink":
			Vfx.flash(lay, at + Vector2(0, -30), Color(PALE, 0.7), 58.0, 0.14)
		"fall":
			var u := unit(d.get("u", 0))
			var c: Vector2 = u.global_position if u != null else at
			Vfx.flash(lay, c + Vector2(0, -20), Color(1.0, 0.97, 1.0, 0.9), 150.0, 0.2)
			Vfx.flash(lay, c + Vector2(0, 20), Color(VIOLET, 0.85), 170.0, 0.4, Vfx.ring(), 1.5)
			Vfx.play(lay, "star", c + Vector2(0, -30), rng.randf() * TAU, 2.2, PALE)
			Vfx.particles(lay, c, PALE, 26, 520.0, 0.45, 3.0, Vector2(0, 300), Vector2.UP, 180.0, true)
			w.shake_at(c, 7.0)


func _process(delta: float) -> void:
	t += delta
	if t >= dur or (k == "lunge" and not tracking and t > stopped_at + 0.36):
		queue_free()
		return
	var follow = null
	if k in ON_TARGET:
		follow = unit(d.get("u", 0))
	elif k in ON_CASTER:
		follow = unit(d.get("c", 0))
	if follow != null:
		position = follow.global_position
	if k == "lunge" and tracking:
		_track()
	queue_redraw()
	glow.queue_redraw()


## E recast: follows her hilt as it is drawn on this screen (a client sees her a moment later than the host does).
## The streak is a straight line along the dash that ends in her hand: her sprite is turned so the blade lies on
## that same line (the clip's "aim"), so blade, hand and streak are one stroke at any angle.
func _track() -> void:
	var u := unit(d.get("c", 0))
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var length := float(d.get("len", 260.0))
	var fly := length / maxf(float(d.get("speed", 1500.0)), 1.0)
	if u == null or u.dead:
		tracking = false
		stopped_at = t
		return
	var done: float = clampf((u.global_position - position).dot(dir) / maxf(length, 1.0), 0.0, 1.0)
	var p := u.socket("sword_base")
	if not p.is_finite():
		p = u.global_position + Vector2(0, FEET - 84.0)
	var tip := u.socket("sword_tip")
	if origin == Vector2.INF:
		origin = p
	head = p
	blade = tip - p if tip.is_finite() else dir * 50.0
	run = maxf(run, (p - origin).dot(dir))
	if done >= 0.985 or t > fly + 0.25:
		tracking = false
		stopped_at = t


# ------------------------------------------------------------------ shapes ---

static func quad(n: CanvasItem, a: Vector2, b: Vector2, c: Vector2, e: Vector2, ca: Color, cb: Color, cc: Color, ce: Color) -> void:
	n.draw_primitive(PackedVector2Array([a, b, c, e]), PackedColorArray([ca, cb, cc, ce]), PackedVector2Array())


## A soft line that is `w0` wide and colored `c0` at `a`, `w1` wide and `c1` at `b`: brightest along its middle,
## fading to nothing at its sides.
static func streak(n: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var s := (b - a).normalized().orthogonal()
	var e0 := Color(c0, 0.0)
	var e1 := Color(c1, 0.0)
	quad(n, a, b, b + s * w1 * 0.5, a + s * w0 * 0.5, c0, c1, e1, e0)
	quad(n, a, b, b - s * w1 * 0.5, a - s * w0 * 0.5, c0, c1, e1, e0)


## A needle: brightest and widest at `c`, fading to nothing `half` away on both sides along `v`.
static func needle(n: CanvasItem, c: Vector2, v: Vector2, half: float, width: float, col: Color) -> void:
	var clear := Color(col, 0.0)
	streak(n, c, c + v * half, width, 0.0, col, clear)
	streak(n, c, c - v * half, width, 0.0, col, clear)


## A four-pointed star: `rx` wide, `ry` tall.
static func star(n: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, rot := 0.0) -> void:
	var x := Vector2.from_angle(rot)
	var y := x.orthogonal()
	needle(n, c, x, rx, maxf(ry * 0.3, 3.0), col)
	needle(n, c, y, ry, maxf(rx * 0.2, 3.0), col)


func bolt_points(a: Vector2, b: Vector2, segs: int, jitter: float) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var s := (b - a).normalized().orthogonal()
	for i in range(1, segs):
		pts.append(a.lerp(b, float(i) / segs) + s * rng.randf_range(-jitter, jitter))
	pts.append(b)
	return pts


static func draw_bolt(n: CanvasItem, pts: PackedVector2Array, col: Color, width: float) -> void:
	if pts.size() < 2:
		return
	n.draw_polyline(pts, Color(col, col.a * 0.3), width * 3.2, true)
	n.draw_polyline(pts, col, width, true)
	n.draw_polyline(pts, Color(1, 1, 1, col.a), maxf(width * 0.4, 1.0), true)


## A cut is crimson (the Pact's three) unless it is given a `tier` below 2.
func cut_color() -> Color:
	return VIOLET if d.has("tier") and int(d.tier) < 2 else CRIMSON


func _cut_dir() -> Vector2:
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	return dir.rotated([0.0, 1.05, -1.05][int(d.get("i", 0)) % 3])


# ------------------------------------------------------------------ drawing ---

func _draw() -> void:
	match k:
		"shade":
			_draw_shade(self, false)
		"fade":
			_draw_fade()


func _draw_glow() -> void:
	var n := glow
	var p := clampf(t / maxf(dur, 0.01), 0.0, 1.0)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	match k:
		"shot":
			_muzzle_flash(n, anchor("m", 58.0, 90.0), dir, p)
		"impact":
			_draw_impact(n)
		"flash_ground":
			_flash_ground(n, dir)
		"flash":
			var m := anchor("m", 58.0, 90.0)
			var q := clampf(t / 0.24, 0.0, 1.0)
			var a := pow(1.0 - q, 1.5)
			star(n, m, 170.0 * (1.0 - 0.45 * q), 104.0 * (1.0 - 0.45 * q), Color(1.0, 1.0, 0.96, a))
			star(n, m, 66.0 * (1.0 - 0.3 * q), 66.0 * (1.0 - 0.3 * q), Color(1.0, 0.94, 0.78, a * 0.9), PI * 0.25)
			n.draw_circle(m, 24.0 * (1.0 - q) + 5.0, Color(1.0, 1.0, 1.0, a))
		"dazzle":
			var a := 1.0 - p
			for i in 3:
				var ang := t * 5.0 + i * TAU / 3.0
				var c := Vector2(cos(ang) * 30.0, -84.0 + sin(ang) * 9.0)
				star(n, c, 15.0 * (0.6 + 0.4 * a), 15.0 * (0.6 + 0.4 * a), Color(1.0, 0.98, 0.85, a), ang)
		"release":
			# the blade's edge flares where the cut ends, as the crescent leaves it
			var b := anchor("b", 96.0, 104.0)
			var s := anchor("h", 48.0, 92.0)
			var a := pow(1.0 - p, 1.4)
			var edge := (b - s).normalized() if b.distance_to(s) > 1.0 else dir
			streak(n, s, b + edge * 16.0, 10.0 * a + 2.0, 3.0, Color(PALE, 0.5 * a), Color(1.0, 1.0, 1.0, a))
			star(n, b, 46.0 * (1.0 - 0.4 * p), 30.0 * (1.0 - 0.4 * p), Color(1.0, 1.0, 1.0, a))
		"shade":
			_draw_shade(n, true)
		"vigil":
			var a := 1.0 - p
			var r := 28.0 + 110.0 * ease(p, 0.4)
			n.draw_arc(Vector2(0, 14), r, 0, TAU, 48, Color(VIOLET, 0.8 * a), 5.0 * a + 1.0, true)
			n.draw_arc(Vector2(0, 14), r * 0.72, 0, TAU, 40, Color(PALE, 0.5 * a), 2.0, true)
			if int(t * 30.0) != jag_tick:
				jag_tick = int(t * 30.0)
				rays.clear()
				for i in 7:
					var v := Vector2.from_angle(i * TAU / 7.0 + rng.randf_range(-0.3, 0.3))
					rays.append(bolt_points(Vector2(0, 14) + v * r * 0.25, Vector2(0, 14) + v * r, 5, 9.0))
			for b in rays:
				draw_bolt(n, b, Color(PALE, 0.85 * a), 1.8)
			# a spark on the pistol as it snaps into the aim
			var m := live("muzzle", 58.0, 96.0)
			var ma := pow(clampf(1.0 - t / 0.2, 0.0, 1.0), 1.3)
			star(n, m, 44.0 * ma + 6.0, 30.0 * ma + 4.0, Color(1.0, 1.0, 1.0, ma))
		"coil":
			# light gathers on the blade while she winds up: it follows the blade drawn on this screen
			var col := tier_color()
			var g := ease(p, 0.6)
			var tip := live("sword_tip", 60.0, 112.0)
			var hilt := live("sword_base", -10.0, 116.0)
			var edge := (tip - hilt).normalized() if tip.distance_to(hilt) > 1.0 else dir
			streak(n, hilt, tip, 7.0 * g + 2.0, 3.0, Color(col, 0.55 * g), Color(1.0, 1.0, 1.0, 0.95 * g))
			star(n, tip, 12.0 + 40.0 * g, 8.0 + 26.0 * g, Color(col.lightened(0.55), 0.95 * g))
			n.draw_circle(tip, 3.0 + 4.0 * g, Color(1, 1, 1, 0.9 * g))
			for i in 5:
				var v := (-edge).rotated((i - 2) * 0.34)
				streak(n, tip + v * (14.0 + 10.0 * (1.0 - g)), tip + v * (80.0 - 38.0 * g), 6.0, 0.0, Color(col, 0.8 * g), Color(col, 0.0))
		"lunge":
			_lunge(n)
		"cut":
			var v := _cut_dir()
			var c := Vector2(0, -28)
			var a := 1.0 - p
			var grow := ease(clampf(t / 0.05, 0.0, 1.0), 0.4)
			needle(n, c, v, 124.0 * grow, 30.0 * a + 4.0, Color(cut_color(), 0.85 * a))
			needle(n, c, v, 130.0 * grow, 9.0 * a + 2.0, Color(1.0, 0.96, 0.96, a))
		"land":
			var col := tier_color()
			var a := 1.0 - p
			var big := int(d.get("tier", 0)) >= 2
			var r := (36.0 if big else 24.0) + (96.0 if big else 46.0) * ease(p, 0.4)
			var c := Vector2(0, 26)
			n.draw_arc(c, r, 0, TAU, 40, Color(col, 0.7 * a), 3.0 * a + 1.0, true)
			if big:
				for i in 6:
					var v := Vector2.from_angle(i * TAU / 6.0 + 0.4)
					streak(n, c + v * r * 0.55, c + v * (r + 26.0), 8.0, 0.0, Color(col.lightened(0.3), 0.85 * a), Color(col, 0.0))
		"bond":
			var a := 1.0 - p
			var r := 34.0 + 46.0 * ease(p, 0.4)
			n.draw_arc(Vector2(0, 14), r, 0, TAU, 40, Color(CRIMSON, 0.85 * a), 3.0 + 3.0 * a, true)
			n.draw_arc(Vector2(0, 14), r * 0.6, 0, TAU, 32, Color(CRIMSON.lightened(0.4), 0.5 * a), 2.0, true)
		"blink":
			var from: Vector2 = Vector2(d.get("a", position)) - position + Vector2(0, -34)
			var a := 1.0 - p
			if jag.is_empty():
				jag = bolt_points(from, Vector2(0, -34), maxi(int(from.length() / 46.0), 3), 15.0)
			draw_bolt(n, jag, Color(PALE, 0.85 * a), 2.6 * a + 0.8)
			star(n, Vector2(0, -34), 50.0 * a, 34.0 * a, Color(1.0, 1.0, 1.0, a))
			if d.get("m") is Vector2:
				_muzzle_flash(n, anchor("m", 58.0, 90.0), _blink_aim(), clampf(t / 0.1, 0.0, 1.0))
		"fall":
			var a := 1.0 - clampf((t - 0.1) / (dur - 0.1), 0.0, 1.0)
			if int(t * 24.0) != jag_tick:
				jag_tick = int(t * 24.0)
				jag = bolt_points(Vector2(rng.randf_range(-70.0, 70.0), -940.0), Vector2(0, -22), 13, 26.0)
			draw_bolt(n, jag, Color(PALE, a), 7.0 * a + 1.5)
			star(n, Vector2(0, -22), 150.0 * a, 96.0 * a, Color(1.0, 1.0, 1.0, a))


## Where a shot strikes, relative to the target's position: the middle of its body, on the side it came from.
func _impact_point() -> Vector2:
	var u := unit(d.get("u", 0))
	var r: float = u.radius if u != null else 30.0
	return Vector2(0, -12) - aim * r * 0.35


## A shot striking: small and quick, so that a stream of them reads as precision, not as splatter.
func _draw_impact(n: CanvasItem) -> void:
	var hp := _impact_point()
	var crit: bool = d.get("crit", false)
	var k := 1.35 if crit else 1.0
	var q := clampf(t / 0.14, 0.0, 1.0)
	var a := pow(1.0 - q, 1.6)
	var grow := ease(clampf(t / 0.03, 0.0, 1.0), 0.4)
	var g := (16.0 + 6.0 * q) * k
	n.draw_texture_rect(Vfx.glow(), Rect2(hp - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(VIOLET, 0.5 * a))
	needle(n, hp + aim * 12.0 * k, aim, 20.0 * k * grow, 3.0 * k * a + 0.8, Color(1.0, 1.0, 1.0, a))
	n.draw_circle(hp, (4.0 * a + 0.8) * k, Color(1.0, 1.0, 1.0, a))
	if crit:
		star(n, hp, 20.0 * a + 3.0, 9.0 * a + 2.0, Color(1.0, 0.97, 1.0, a), aim.angle())
	if d.has("pr"):
		# the shot goes on through: a tracer running out to where the pierce ends, burning out from behind
		var reach := float(d.pr)
		var head := clampf(t / 0.07, 0.0, 1.0)
		var tail := clampf((t - 0.03) / 0.13, 0.0, 1.0)
		if head > tail:
			var h := hp + aim * reach * ease(head, 0.5)
			var b := hp + aim * reach * ease(tail, 0.6)
			var fade := 1.0 - clampf((t - 0.08) / 0.12, 0.0, 1.0)
			streak(n, b, h, 0.0, 9.0, Color(VIOLET, 0.0), Color(VIOLET, 0.45 * fade))
			streak(n, b, h, 0.0, 2.2, Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, fade))


## A projectile with "look": "clorinde_shot" (her pistol) or "clorinde_bolt" (`big`: Last Lightfall). Drawn turned
## along the flight (+x is ahead) in two passes: `lit` = false lays a thin dark edge under it so it reads on bright
## ground, `lit` = true (additive) the light: a tracer with a white-hot core and a needle for a head, a crackle of
## Electro winding along it and a soft glow ahead. Its tail never reaches back past the muzzle it left.
static func draw_shot(p: Projectile, n: Node2D, big: bool, lit: bool) -> void:
	var k := clampf(p.radius / 5.0, 1.0, 2.0)
	var length := (150.0 if big else 96.0) * (0.8 + 0.2 * k)
	var tl := minf(length, p.global_position.distance_to(p.origin))
	var col: Color = p.color
	if not lit:
		if tl > 2.0:
			streak(n, Vector2(-tl * 0.9, 0), Vector2(4, 0), 0.0, 7.0 * k, Color(0.16, 0.05, 0.3, 0.0), Color(0.16, 0.05, 0.3, 0.55))
		return
	var glow := Vfx.glow()
	var g := (30.0 if big else 22.0) * k
	n.draw_texture_rect(glow, Rect2(Vector2(-g * 0.7, -g * 0.5), Vector2(g * 1.4, g)), false, Color(VIOLET, 0.55))
	if tl > 2.0:
		streak(n, Vector2(-tl, 0), Vector2.ZERO, 0.0, (10.0 if big else 7.0) * k, Color(VIOLET, 0.0), Color(VIOLET, 0.75))
		streak(n, Vector2(-tl * 0.75, 0), Vector2.ZERO, 0.0, 3.4 * k, Color(col, 0.0), Color(col, 1.0))
		streak(n, Vector2(-tl * 0.45, 0), Vector2(3, 0), 0.0, 1.6 * k, Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0))
		# a crackle of Electro winding along it, new every other frame
		var rng := RandomNumberGenerator.new()
		rng.seed = p.net_id * 7919 + int(Engine.get_process_frames() / 2)
		for f in (2 if big else 1):
			var pts := PackedVector2Array([Vector2(-3, 0)])
			var segs := 6
			for i in range(1, segs + 1):
				var x := -tl * 0.9 * float(i) / segs
				pts.append(Vector2(x, rng.randf_range(-1.0, 1.0) * (5.0 if big else 3.6) * k * minf(float(i) / 2.0, 1.0)))
			n.draw_polyline(pts, Color(PALE, 0.9 if big else 0.75), 1.2, true)
	needle(n, Vector2(2, 0), Vector2.RIGHT, (13.0 if big else 9.0) * k, 4.0 * k, Color(1, 1, 1, 1))
	n.draw_circle(Vector2(2, 0), 1.8 * k, Color(1, 1, 1, 1))


## A pistol shot at `m` toward `dir`, `p` (0-1) through its life: a spike of light out of the barrel, a short
## cross-flare and a white-hot point, over a soft violet glow. Gone in a tenth of a second.
func _muzzle_flash(n: CanvasItem, m: Vector2, dir: Vector2, p: float) -> void:
	var a := pow(1.0 - p, 1.6)
	var grow := 0.6 + 0.4 * clampf(p / 0.2, 0.0, 1.0)
	var g := 30.0 * (1.0 - 0.3 * p)
	n.draw_texture_rect(Vfx.glow(), Rect2(m - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(VIOLET, 0.6 * a))
	needle(n, m + dir * 10.0, dir, 30.0 * grow, 6.0 * a + 1.0, Color(1.0, 1.0, 1.0, a))
	needle(n, m, dir.orthogonal(), 9.0 * grow, 2.5 * a + 0.5, Color(PALE, 0.85 * a))
	n.draw_circle(m, 3.5 * a + 1.0, Color(1.0, 1.0, 1.0, a))


## Last Lightfall: where this flicker's shot goes (at the target, from where she is).
func _blink_aim() -> Vector2:
	var u := unit(d.get("u", 0))
	if u == null or u.global_position.distance_to(position) < 1.0:
		return d.get("dir", Vector2.RIGHT)
	return (u.global_position - position).normalized()


## Q: a fan of light from the pistol over the ground it blinds. Bright by the muzzle, fading with distance and
## toward its sides; its far edge is the true reach, measured from her.
func _flash_ground(n: CanvasItem, dir: Vector2) -> void:
	var reach: float = float(d.get("r", 300.0)) + 46.0      # the light spills a little past where it blinds
	var half := deg_to_rad(float(d.get("ang", 60.0))) * 0.5
	var apex := anchor("m", 58.0, 90.0)
	var burst := clampf(1.0 - t / 0.1, 0.0, 1.0)
	var linger := pow(clampf(1.0 - t / dur, 0.0, 1.0), 2.0)
	var grow := 0.5 + 0.5 * clampf(t / 0.045, 0.0, 1.0)
	var near := 0.6 * burst + 0.2 * linger
	var soft := half * 1.25
	var segs := 16
	var far := Color(0.86, 0.76, 1.0, 0.0)
	for i in segs:
		var a0 := -soft + 2.0 * soft * i / segs
		var a1 := -soft + 2.0 * soft * (i + 1) / segs
		var e0 := smoothstep(soft, half * 0.6, absf(a0))
		var e1 := smoothstep(soft, half * 0.6, absf(a1))
		var n0 := dir.rotated(a0)
		var n1 := dir.rotated(a1)
		quad(n, apex + n0 * 8.0, apex + n1 * 8.0, apex.lerp(n1 * reach, grow), apex.lerp(n0 * reach, grow),
			Color(1.0, 0.97, 0.86, near * e0), Color(1.0, 0.97, 0.86, near * e1), far, far)
	var ray_a := 0.7 * burst + 0.18 * linger
	for r in rays:
		var v := dir.rotated(float(r[0]) * half)
		streak(n, apex + v * 14.0, apex.lerp(v * reach * float(r[1]), grow), float(r[2]) * 2.0, 2.0,
			Color(1.0, 1.0, 0.94, ray_a), Color(1.0, 0.92, 0.75, 0.0))


## E recast: the streak behind her hand. It hangs there like a comet's tail while she flies, then burns out
## from the far end once she has landed.
func _lunge(n: CanvasItem) -> void:
	if origin == Vector2.INF or run < 4.0:
		return
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var col := tier_color()
	var big := int(d.get("tier", 0)) >= 2
	var hw := 46.0 if big else 34.0
	var h := head - position
	var segs := 10
	var pts := PackedVector2Array()
	var alpha := PackedFloat32Array()
	for i in segs + 1:
		var along := float(i) / segs                               # 0 = where she started, 1 = in her hand
		pts.append(h - dir * run * (1.0 - along))
		var a := 0.4 + 0.6 * along
		if not tracking:
			a *= pow(clampf(1.0 - (t - stopped_at - 0.12 * along) / 0.2, 0.0, 1.0), 1.3)
		alpha.append(a)
	var ground := Vector2(0, 84.0 + 6.0)
	for i in segs:
		var a0 := alpha[i]
		var a1 := alpha[i + 1]
		if a0 <= 0.01 and a1 <= 0.01:
			continue
		streak(n, pts[i], pts[i + 1], hw * a0 + 3.0, hw * a1 + 3.0, Color(col, 0.7 * a0), Color(col, 0.7 * a1))
		streak(n, pts[i], pts[i + 1], 11.0 * a0 + 2.0, 11.0 * a1 + 2.0, Color(1.0, 1.0, 1.0, 0.95 * a0), Color(1.0, 1.0, 1.0, 0.95 * a1))
		streak(n, pts[i] + ground, pts[i + 1] + ground, hw, hw, Color(col, 0.2 * a0), Color(col, 0.2 * a1))
	# the blade itself is the head of the stroke: lit from the hand to a spark on its point
	var lit := alpha[segs]
	if tracking and blade.length() > 4.0:
		streak(n, h, h + blade * 1.08, 9.0, 3.0, Color(1.0, 1.0, 1.0, 0.9 * lit), Color(col.lightened(0.6), 0.9 * lit))
		star(n, h + blade * 1.08, 30.0 if big else 22.0, 9.0, Color(1.0, 1.0, 1.0, lit), blade.angle())
	# lightning crawling along it
	if int(t * 36.0) != jag_tick:
		jag_tick = int(t * 36.0)
		jag = PackedVector2Array()
		var s := dir.orthogonal()
		for i in segs + 1:
			if alpha[i] > 0.25:
				jag.append(pts[i] + s * rng.randf_range(-1.0, 1.0) * (11.0 if big else 8.0) * float(i > 0 and i < segs))
	if jag.size() >= 2:
		draw_bolt(n, jag, Color(col.lightened(0.45), 0.8 * lit), 1.8)


## W: the crescent where its flight ends: it drifts on, slowing, swells a little and burns out.
func _draw_fade() -> void:
	if tex == null:
		return
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var p := clampf(t / maxf(dur, 0.01), 0.0, 1.0)
	var drift := float(d.get("speed", 1750.0)) * 0.05 * (1.0 - exp(-t / 0.05))
	var size := BLADE_SIZE * (1.0 + 0.3 * p)
	draw_set_transform(dir * drift, dir.angle(), Vector2(1.0 - 0.35 * p, 1.0))
	draw_texture_rect(tex, Rect2(Vector2(-size, -size) * 0.5, Vector2(size, size)), false, Color(1.0, 1.0, 1.0, pow(1.0 - p, 1.4)))
	draw_set_transform(Vector2.ZERO)


## W: her Nightvigil Shade - her own sword cut, drawn in violet light beside the target, with the arc its blade
## cuts. `lit` is the additive pass; the other pass puts a dark silhouette under it so it reads on bright ground.
func _draw_shade(n: CanvasItem, lit: bool) -> void:
	var c := unit(d.get("c", 0))
	var u := unit(d.get("u", 0))
	if c == null or c.sprite == null or c.sprite_info == null:
		return
	var info: Dictionary = c.sprite_info
	var list = info.clips.get("attack")
	if not (list is Array) or list.is_empty():
		return
	var clip: Dictionary = list[mini(1, list.size() - 1)]
	var off := _shade_offset(u)
	var hit := maxi(int(clip.hit), 1)
	var f0 := maxf(float(hit) - 2.0, 0.0)
	var f1 := minf(float(hit) + 3.0, float(clip.frames) - 1.0)
	var frame := int(lerpf(f0, f1, clampf(t / 0.3, 0.0, 1.0)))
	var row: int = c.sprite_row((-off).angle())
	var anim := str(clip.name) if int(info.dirs) <= 1 else "%s/%d" % [clip.name, row]
	var frames: SpriteFrames = c.sprite.sprite_frames
	if not frames.has_animation(anim) or frame >= frames.get_frame_count(anim) or not Content.load_clip_now(info, clip):
		return
	var texture := frames.get_frame_texture(anim, frame)
	if texture == null:
		return
	var sc: float = float(info.scale) * float(c.stats.size)
	var size := texture.get_size() * sc
	var at := off + (Vector2(info.offset) + Vector2(clip.shift) * float(info.scale)) * float(c.stats.size) - size * 0.5
	var a := clampf(t / 0.05, 0.0, 1.0) * (1.0 - clampf((t - 0.26) / (dur - 0.26), 0.0, 1.0))
	if not lit:
		n.draw_texture_rect(texture, Rect2(at, size), false, Color(0.2, 0.1, 0.42, 0.8 * a))
		return
	n.draw_texture_rect(texture, Rect2(at, size), false, Color(0.7, 0.5, 1.0, 0.95 * a))
	n.draw_arc(off + Vector2(0, FEET - 14.0), 26.0 + 18.0 * (1.0 - a), 0, TAU, 24, Color(VIOLET, 0.55 * a), 2.0, true)
	# the arc of its blade up to the frame shown (the sprite's blade sockets)
	var path: Array = c.blade_path(clip, row, f0, float(frame))
	for i in path.size() - 1:
		var ka := a * float(i) / maxf(float(path.size() - 1), 1.0)
		var kb := a * float(i + 1) / maxf(float(path.size() - 1), 1.0)
		var ta := off + Vector2(path[i][1].x, path[i][1].y)
		var tb := off + Vector2(path[i + 1][1].x, path[i + 1][1].y)
		var ba := ta.lerp(off + Vector2(path[i][2].x, path[i][2].y), 0.7)
		var bb := tb.lerp(off + Vector2(path[i + 1][2].x, path[i + 1][2].y), 0.7)
		quad(n, ta, tb, bb, ba, Color(PALE, 0.9 * ka), Color(PALE, 0.9 * kb), Color(VIOLET, 0.0), Color(VIOLET, 0.0))
	if t >= SHADE_HIT:
		# its cut through the target
		var q := clampf((t - SHADE_HIT) / (dur - SHADE_HIT), 0.0, 1.0)
		var v := (-off).normalized().rotated(side * 0.55)
		var grow := ease(clampf((t - SHADE_HIT) / 0.04, 0.0, 1.0), 0.4)
		needle(n, Vector2(0, -28), v, 108.0 * grow, 26.0 * (1.0 - q) + 4.0, Color(VIOLET, 0.85 * (1.0 - q)))
		needle(n, Vector2(0, -28), v, 114.0 * grow, 8.0 * (1.0 - q) + 2.0, Color(1.0, 1.0, 1.0, 1.0 - q))


## Where the Shade stands, seen from the target: on its flank, a little past it, alternating sides.
func _shade_offset(u: Unit) -> Vector2:
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var v := dir.rotated(side * 1.25) * ((u.radius if u != null else 40.0) + 50.0)
	return Vector2(v.x, v.y * 0.62)
