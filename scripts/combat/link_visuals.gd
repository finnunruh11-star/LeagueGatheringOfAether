class_name LinkVisuals
extends Node2D
## Link's visuals (characters/link, LinkKit). Nothing here affects gameplay; every peer plays it from the
## "link_vfx", "link_state" and "link_stasis" fx events. One node per match (under the fx layer) draws what
## lasts (Stasis chains and energy arrows, fairies); one-shot effects are short-lived Burst nodes.

const COL_BEAM := Color(0.62, 0.95, 1.0)
const COL_SHEIKAH := Color(0.35, 0.8, 1.0)
const COL_GOLD := Color(1.0, 0.86, 0.4)
const COL_ICE := Color(0.72, 0.93, 1.0)
const COL_STASIS := Color(1.0, 0.85, 0.25)
const COL_FAIRY := Color(1.0, 0.62, 0.88)
const COL_LIGHT := Color(1.0, 0.96, 0.72)

static var _node: LinkVisuals = null
static var _props := {}        # char id -> {prop name: {tex, fw, fh, frames, fps, anchor, scale}} (props/props.json)
static var _props_src := {}    # char id -> the character definition the table was read from

var fairies: Array = []      # {v (Link net id), until, t0, from (where it left the bottle, from Link)}
var air_arrows: Array = []   # mid-air Light Arrows: {from (his bow on this screen), to (the ground spot), t0, d}
var w: World


## A four-pointed sparkle: a glint on metal.
static func _twinkle(n: CanvasItem, c: Vector2, s: float, rot: float, col: Color) -> void:
	n.draw_texture_rect(Vfx.glow(), Rect2(c - Vector2(s, s) * 0.9, Vector2(s, s) * 1.8), false, Color(col, col.a * 0.5))
	for i in 2:
		var d := Vector2.from_angle(rot + i * PI * 0.5)
		var o := d.orthogonal() * s * 0.13
		n.draw_colored_polygon(PackedVector2Array([c + d * s, c + o, c - d * s, c - o]), col)


## A prop from the character's props/props.json ({} if it has none): {"bomb": {"sheet", "frame_width",
## "frame_height", "frames", "fps", "anchor", "scale", "top"}} ("top": a standing prop's top face, in frame
## pixels, e.g. where Link stands on an ice pillar). Read once per loaded character.
static func prop(char_id: String, prop_name: String) -> Dictionary:
	var d = Game.characters.get(char_id)
	if not _props.has(char_id) or not is_same(_props_src.get(char_id), d):
		var table := {}
		if d is Dictionary and d.pack.files.has("props/props.json"):
			var raw = Content.parse_json(d.pack.files["props/props.json"], char_id + "/props/props.json", PackedStringArray())
			if raw is Dictionary:
				for k in raw:
					var p = raw[k]
					if not (p is Dictionary):
						continue
					var tex := Content.char_texture(char_id, str(p.get("sheet", "")))
					if tex == null:
						continue
					var fw := maxi(int(p.get("frame_width", tex.get_width())), 1)
					var fh := maxi(int(p.get("frame_height", tex.get_height())), 1)
					var an = p.get("anchor", [fw * 0.5, fh * 0.5])
					var top = p.get("top")
					table[str(k)] = {"tex": tex, "fw": fw, "fh": fh, "frames": maxi(int(p.get("frames", 1)), 1),
						"fps": maxf(float(p.get("fps", 12.0)), 0.1), "scale": float(p.get("scale", 1.0)),
						"anchor": Vector2(float(an[0]), float(an[1])) if an is Array and an.size() == 2 else Vector2(fw, fh) * 0.5,
						"top": Vector2(float(top[0]), float(top[1])) if top is Array and top.size() == 2 else Vector2.INF}
		_props[char_id] = table
		_props_src[char_id] = d
	return _props[char_id].get(prop_name, {})


## Draws frame `t` seconds into a prop at `pos` (its anchor there), turned by `rot`. False if the prop is missing
## (the caller then draws its own stand-in).
static func draw_prop(ci: CanvasItem, char_id: String, prop_name: String, pos: Vector2, t: float, rot := 0.0, size_k := 1.0,
		tint := Color.WHITE, loop := true) -> bool:
	var p := prop(char_id, prop_name)
	if p.is_empty():
		return false
	var n: int = p.frames
	var f := int(t * float(p.fps))
	f = f % n if loop else mini(f, n - 1)
	var cols := maxi(p.tex.get_width() / int(p.fw), 1)
	var src := Rect2((f % cols) * p.fw, (f / cols) * p.fh, p.fw, p.fh)
	var s := size_k * float(p.scale)
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	ci.draw_texture_rect_region(p.tex, Rect2(-Vector2(p.anchor), Vector2(p.fw, p.fh)), src, tint)
	ci.draw_set_transform(Vector2.ZERO)
	return true


## The match's visuals node (made on first use).
static func node(world: World) -> LinkVisuals:
	if not is_instance_valid(_node) or _node.w != world:
		_node = LinkVisuals.new()
		_node.w = world
		_node.z_index = 30
		world.fx_layer.add_child(_node)
	return _node


func _process(_delta: float) -> void:
	var now: float = w.time if w != null else 0.0
	fairies = fairies.filter(func(f): return now < float(f.until))
	air_arrows = air_arrows.filter(func(a): return now < float(a.t0) + float(a.d) + 0.12)
	queue_redraw()


# ---------------------------------------------------------------- one-shots ---

## A "link_vfx" event: {k: kind, ...}. Effects that come from his hands, shield, blade or bow start at that socket
## of his sprite (where it is drawn right now on this screen).
static func play(world: World, d: Dictionary) -> void:
	var lay := world.fx_layer
	var u = world.entities.get(int(d.get("v", 0)))
	var at: Vector2 = d.get("p", u.global_position if u is Node2D else Vector2.ZERO)
	var ang := float(d.get("a", 0.0))
	match str(d.get("k", "")):
		"glint":
			# The Great Spin at full charge: a sparkle runs up the blade.
			var p := _sock(u, "sword_tip", at + Vector2(0, -60))
			Vfx.play(lay, "star", p, randf() * TAU, 0.9, Color(1.0, 0.97, 0.8), true)
			Vfx.flash(lay, p, Color(1.0, 0.98, 0.85, 0.95), 46.0, 0.22)
			Vfx.particles(lay, p, Color(1.0, 0.95, 0.7), 10, 160.0, 0.35, 2.0, Vector2.ZERO, Vector2.UP, 180.0, true)
		"beam_ring":
			_burst(lay, "ring", at, {"r": float(d.get("r", 600.0)), "col": COL_BEAM, "dur": 0.45})
		"plunge":
			var r := float(d.get("r", 275.0))
			Vfx.flash(lay, at, Color(1.0, 0.95, 0.75, 0.85), r, 0.3, Vfx.ring(), 1.3)
			Vfx.particles(lay, at, Color(0.55, 0.5, 0.45), 26, 420.0, 0.6, 5.0, Vector2(0, 600), Vector2.UP, 80.0)
			FxPlayer.sprite(world, "wave", at, -PI / 2.0, 1.2, Color.WHITE)
			world.shake_at(at, 8.0)
		"parry":
			var dir := Vector2.from_angle(ang)
			var p := _sock(u, "shield", at + dir * 70.0 + Vector2(0, -40))
			Vfx.flash(lay, p, Color(1.0, 0.95, 0.65, 1.0), 120.0 if d.get("first", true) else 70.0, 0.22)
			Vfx.flash(lay, p, Color(1.0, 0.9, 0.5, 0.9), 150.0, 0.3, Vfx.ring(), 1.6)
			Vfx.play(lay, "star", p, randf() * TAU, 1.6, COL_GOLD, true)
			Vfx.particles(lay, p, COL_GOLD, 30, 560.0, 0.45, 3.5, Vector2(0, 300), dir, 70.0, true)
			world.shake_at(at, 4.0)
		"block":
			var p := _sock(u, "shield", at + Vector2.from_angle(ang) * 60.0 + Vector2(0, -40))
			Vfx.particles(lay, p, Color(0.75, 0.88, 1.0), 12, 320.0, 0.3, 3.0, Vector2(0, 400), Vector2.from_angle(ang), 60.0, true)
			Vfx.flash(lay, p, Color(0.6, 0.8, 1.0, 0.6), 50.0, 0.15)
			# The shield takes the hit: a short shove back ("hurt@shield") unless he is busy with an action.
			if u is Unit and u.sprite != null and not u._act_on and u._clips("hurt") != null:
				u._oneshot = "hurt"
				u._clip_state = ""
		"bomb_blast":
			var r := float(d.get("r", 275.0))
			Vfx.flash(lay, at, Color(0.45, 0.85, 1.0, 1.0), r * 0.9, 0.25)
			Vfx.flash(lay, at, Color(0.6, 0.9, 1.0, 0.9), r * 1.05, 0.4, Vfx.ring(), 1.5)
			FxPlayer.sprite(world, "smoke", at, 0.0, 1.6, Color.WHITE)
			Vfx.particles(lay, at, Color(0.45, 0.85, 1.0), 34, 700.0, 0.5, 4.0, Vector2.ZERO, Vector2.UP, 180.0, true)
			FxPlayer.extra(lay, "debris", at, -PI / 2.0, 1.6, Color.WHITE)
			world.shake_at(at, 10.0)
		"ice_rise":
			Vfx.particles(lay, at, COL_ICE, 22, 380.0, 0.5, 4.0, Vector2(0, 500), Vector2.UP, 70.0, true)
			Vfx.flash(lay, at, Color(COL_ICE, 0.7), float(d.get("r", 80.0)) * 1.6, 0.25)
		"shatter":
			Vfx.particles(lay, at, COL_ICE, 36, 640.0, 0.6, 5.0, Vector2(0, 700), Vector2.UP, 180.0, true)
			Vfx.particles(lay, at, Color(1, 1, 1), 14, 420.0, 0.35, 3.0, Vector2.ZERO, Vector2.UP, 180.0, true)
			Vfx.flash(lay, at, Color(COL_ICE, 0.8), 120.0, 0.25, Vfx.ring(), 1.4)
		"latch":
			Vfx.particles(lay, at, Color(1.0, 0.85, 0.5), 16, 420.0, 0.3, 3.0, Vector2(0, 600), Vector2.from_angle(ang + PI), 70.0, true)
			Vfx.flash(lay, at, Color(1.0, 0.9, 0.6, 0.8), 40.0, 0.15)
		"dust":
			Vfx.particles(lay, at + Vector2(0, 30), Color(0.6, 0.55, 0.5, 0.8), 18, 260.0, 0.5, 6.0, Vector2(0, -40), Vector2.UP, 180.0)
			_burst(lay, "ring", at + Vector2(0, 30), {"r": 90.0, "col": Color(0.85, 0.8, 0.7), "dur": 0.3, "flat": true})
		"catch":
			Vfx.flash(lay, _sock(u, "hand_item", at + Vector2(0, -40)), Color(1.0, 0.9, 0.6, 0.6), 40.0, 0.15)
		"stasis_lock":
			# The Sheikah Slate's lock-on ray (played locally: every peer draws it from its own view of the Slate).
			var to: Vector2 = d.get("to", at)
			world._play_fx("line", {"from": _sock(u, "item_tip", at + Vector2(0, -40), true), "to": to, "color": COL_STASIS})
			Vfx.flash(lay, to, Color(COL_STASIS, 0.8), 70.0, 0.25, Vfx.ring(), 1.3)
		"slate_ray":
			world._play_fx("line", {"from": _sock(u, "item_tip", at + Vector2(0, -40), true), "to": d.get("to", at), "color": COL_ICE})
		"stasis_release":
			Vfx.flash(lay, at, Color(1.0, 0.6, 0.25, 0.9), 110.0, 0.3, Vfx.ring(), 1.6)
			Vfx.particles(lay, at, Color(1.0, 0.75, 0.3), 24, 520.0, 0.4, 3.5, Vector2.ZERO, Vector2.from_angle(ang), 50.0, true)
		"fairy":
			# It leaves the bottle in his hand (where this screen draws it) and spirals up around him.
			var hand := _sock(u, "hand_item", at + Vector2(24, -40))
			node(world).fairies.append({"v": int(d.get("v", 0)), "until": world.time + float(d.get("d", 3.0)), "t0": world.time,
				"from": hand - (u.global_position if u is Node2D else at)})
			Vfx.flash(lay, hand, Color(COL_FAIRY, 0.9), 70.0, 0.35)
			Vfx.particles(lay, hand, COL_FAIRY, 18, 220.0, 0.7, 3.0, Vector2(0, -60), Vector2.UP, 180.0, true)
		"bow_full":
			Vfx.flash(lay, _sock(u, "bow", at + Vector2(0, -60)), Color(COL_LIGHT, 0.9), 70.0, 0.3)
		"arrow_fire":
			var dir := Vector2.from_angle(ang)
			var p := _sock(u, "bow", at + dir * 40.0 + Vector2(0, -40), true)
			Vfx.flash(lay, p, Color(COL_LIGHT, 1.0), 130.0, 0.25)
			Vfx.particles(lay, p, COL_LIGHT, 30, 700.0, 0.4, 3.5, Vector2.ZERO, dir, 30.0, true)
		"air_arrow":
			# Shot down from his bow (where this screen draws it, high in the air) to the spot on the ground.
			var base: Vector2 = u.global_position if u is Node2D else at
			var lifted: Vector2 = base + Vector2(0, -(u.lift if u is Unit else 0.0) - 50.0)
			var from := _sock(u, "bow", lifted + Vector2.from_angle(ang) * 30.0, true)
			node(world).air_arrows.append({"from": from, "to": at, "t0": world.time, "d": maxf(float(d.get("d", 0.3)), 0.05)})
			Vfx.flash(lay, from, Color(COL_LIGHT, 1.0), 120.0, 0.25)
			Vfx.particles(lay, from, COL_LIGHT, 22, 520.0, 0.35, 3.0, Vector2.ZERO, (at - from).normalized(), 35.0, true)
		"air_blast":
			# An Ancient Arrow going off: a white-gold flash, a shock ring, light thrown up and dust.
			var r := float(d.get("r", 175.0))
			var full: bool = d.get("full", false)
			Vfx.flash(lay, at, Color(1.0, 1.0, 0.95, 1.0), r * 0.9, 0.22)
			Vfx.flash(lay, at, Color(COL_LIGHT, 0.95), r * 1.15, 0.4, Vfx.ring(), 1.5)
			if full:
				Vfx.flash(lay, at, Color(COL_GOLD, 0.9), r * 1.5, 0.5, Vfx.ring(), 1.8)
			Vfx.particles(lay, at, COL_LIGHT, 40, 760.0, 0.55, 4.0, Vector2(0, 500), Vector2.UP, 180.0, true)
			Vfx.particles(lay, at + Vector2(0, 10), Color(0.6, 0.55, 0.5, 0.8), 22, 300.0, 0.6, 6.0, Vector2(0, -40), Vector2.UP, 180.0)
			FxPlayer.sprite(world, "wave", at, -PI / 2.0, r / 160.0, Color(1.0, 0.97, 0.85))
			world.shake_at(at, 12.0 if full else 9.0)
		"execute":
			Vfx.flash(lay, at, Color(COL_GOLD, 1.0), 150.0, 0.35)
			Vfx.flash(lay, at, Color(1.0, 1.0, 0.9, 0.9), 220.0, 0.5, Vfx.ring(), 1.9)
			Vfx.particles(lay, at, COL_GOLD, 34, 640.0, 0.6, 4.0, Vector2.ZERO, Vector2.UP, 180.0, true)
		"arrow_hit":
			Vfx.flash(lay, at, Color(COL_LIGHT, 1.0), 110.0, 0.3)
			Vfx.flash(lay, at, Color(1.0, 0.9, 0.55, 0.8), 160.0, 0.4, Vfx.ring(), 1.5)
			Vfx.particles(lay, at, COL_LIGHT, 26, 600.0, 0.5, 3.5, Vector2.ZERO, Vector2.UP, 180.0, true)
			world.shake_at(at, 8.0)
		"prism":
			Vfx.flash(lay, at, Color(COL_LIGHT, 1.0), 120.0, 0.3, Vfx.ring(), 1.6)
		"launch":
			Vfx.particles(lay, at + Vector2(0, 30), Color(0.7, 0.85, 1.0, 0.8), 20, 340.0, 0.4, 4.0, Vector2(0, 200), Vector2.UP, 90.0)


## Where socket `sock` of `u`'s sprite is drawn right now (`action`: in the hit frame of the action it shows, for
## things released on that frame), else `fallback`.
static func _sock(u, sock: String, fallback: Vector2, action := false) -> Vector2:
	if not (u is Unit):
		return fallback
	var p: Vector2 = u.action_socket(sock) if action else u.socket(sock)
	return p if p.is_finite() else fallback


static func _burst(lay: Node, kind: String, at: Vector2, d: Dictionary) -> void:
	var b := Burst.new()
	b.kind = kind
	b.d = d
	b.position = at
	b.dur = float(d.get("dur", 0.25))
	lay.add_child(b)


## A short procedural effect: an expanding light ring (flat on the ground with "flat").
class Burst extends Node2D:
	var kind := ""
	var d := {}
	var t := 0.0
	var dur := 0.25

	func _process(delta: float) -> void:
		t += delta
		if t >= dur:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var p := t / dur
		var col: Color = d.get("col", Color.WHITE)
		var fade := 1.0 - p
		match kind:
			"ring":
				var r := float(d.get("r", 600.0)) * (0.2 + 0.8 * p)
				if d.get("flat", false):
					draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(col, 0.8 * fade), 6.0 * fade + 1.0, true)
				draw_arc(Vector2.ZERO, r * 0.96, 0.0, TAU, 96, Color(1, 1, 1, 0.5 * fade), 2.0, true)


# ------------------------------------------------------------- what lasts ---

func _draw() -> void:
	if w == null:
		return
	var now: float = w.time
	# Stasis: chains of light around the target and the energy arrow (direction and strength of the launch).
	for id in LinkKit.stasis:
		var info: Dictionary = LinkKit.stasis[id]
		var u = w.entities.get(int(id))
		if not (u is Unit) or u.dead or not u.visible:
			continue
		var c: Vector2 = u.global_position + Vector2(0, -u.lift)
		var left := float(info.get("until", now)) - now
		var tick := 0.5 + 0.5 * sin(now * (10.0 + 30.0 / maxf(left, 0.15)))
		var r: float = u.radius + 14.0
		draw_arc(c, r, 0.0, TAU, 40, Color(COL_STASIS, 0.55 + 0.35 * tick), 4.0, true)
		for i in 4:
			var a := i * TAU / 4.0 + now * 0.6
			draw_line(c + Vector2.from_angle(a) * r, c + Vector2.from_angle(a + 0.5) * (r + 10.0), Color(COL_STASIS, 0.8), 3.0, true)
		var e: Vector2 = Vector2(float(info.get("x", 0.0)), float(info.get("y", 0.0)))
		var total := float(info.get("total", 0.0))
		if total >= 1.0 and e.length() > 0.01:
			var k := clampf(total / 500.0, 0.0, 1.0)
			var col := Color(1.0, lerpf(0.85, 0.2, k), lerpf(0.25, 0.1, k))
			var dir := e.normalized()
			var tip := c + dir * (r + 30.0 + 170.0 * k)
			var base := c + dir * r
			var side := dir.orthogonal() * (8.0 + 8.0 * k)
			draw_line(base, tip - dir * 16.0, Color(col, 0.9), 6.0 + 6.0 * k, true)
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 26.0 + side * 1.6, tip - dir * 26.0 - side * 1.6]), col)
	# Mid-air Light Arrows on their way down: a bolt of light with a fading streak behind it.
	for a in air_arrows:
		var k := clampf((now - float(a.t0)) / float(a.d), 0.0, 1.0)
		var from: Vector2 = a.from
		var to: Vector2 = a.to
		var head := from.lerp(to, k)
		var tail := from.lerp(to, maxf(k - 0.45, 0.0))
		var fade := 1.0 - clampf((now - float(a.t0) - float(a.d)) / 0.12, 0.0, 1.0)
		var dir := (to - from).normalized()
		draw_line(tail, head, Color(COL_LIGHT, 0.35 * fade), 16.0, true)
		draw_line(tail.lerp(head, 0.3), head, Color(1, 1, 1, 0.9 * fade), 3.5, true)
		if k < 1.0:
			draw_texture_rect(Vfx.glow(), Rect2(head - Vector2(34, 34), Vector2(68, 68)), false, Color(COL_LIGHT, 0.8))
			var side := dir.orthogonal() * 9.0
			draw_colored_polygon(PackedVector2Array([head + dir * 18.0, head + side, head - side]), Color(1, 1, 0.9))
	# Fairies spiraling around the Link they came out for (dimmer while behind him).
	for f in fairies:
		var u = w.entities.get(int(f.v))
		if not (u is Unit) or not u.visible:
			continue
		var t := now - float(f.t0)
		var dur := float(f.until) - float(f.t0)
		var base: Vector2 = u.global_position + Vector2(0, -u.lift)
		var from: Vector2 = f.get("from", Vector2(24, -40))
		for i in range(5, 0, -1):
			var q := _fairy_at(t - i * 0.03, dur, from)
			draw_circle(base + Vector2(q[0]), 2.6 - 0.35 * i, Color(1.0, 0.85, 0.95, float(q[2]) * (0.5 - 0.08 * i)))
		var s := _fairy_at(t, dur, from)
		var p: Vector2 = base + Vector2(s[0])
		var near := 0.6 + 0.4 * (0.5 + 0.5 * float(s[1]))
		var a := float(s[2]) * near
		draw_texture_rect(Vfx.glow(), Rect2(p - Vector2(18, 18) * near, Vector2(36, 36) * near), false, Color(COL_FAIRY, 0.9 * a))
		if not draw_prop(self, u.char_id, "fairy", p, t, 0.0, near, Color(1, 1, 1, a)):
			draw_circle(p, 5.0 * near, Color(1, 1, 1, a))


## The fairy's path, `t` s after it left the bottle (at `from` from Link): it spirals up around him, circles while it
## heals, then flies off upward. [offset from Link, depth (-1 behind him .. 1 in front), alpha].
static func _fairy_at(t: float, dur: float, from: Vector2) -> Array:
	t = maxf(t, 0.0)
	var rise := 1.0 - pow(1.0 - clampf(t / 0.8, 0.0, 1.0), 3.0)
	var ang := 1.4 + t * 6.5
	var r := lerpf(10.0, 50.0, rise)
	var h := lerpf(-30.0, -64.0, rise) + 6.0 * sin(t * 3.3)
	var out := clampf((t - (dur - 0.5)) / 0.5, 0.0, 1.0)
	h -= 160.0 * out * out
	r *= 1.0 - 0.7 * out
	var depth := sin(ang)
	var p := Vector2(cos(ang) * r, h + depth * r * 0.35)
	var k := clampf(t / 0.25, 0.0, 1.0)
	return [from.lerp(p, k * k * (3.0 - 2.0 * k)), depth, 1.0 - out]


# ------------------------------------------------------------ on Link ---

## The "draw" hook: drawn on Link's overlay, in his local coordinates. Nothing here shows a hit area: a glint on
## the raised shield during its Perfect Parry window, the Light Arrow's aim thread and Triforce, and the Vantage
## sight ring for his player. (The Great Spin's growing area is the charge indicator, shown to his player only.)
static func draw_link(ch: Champion, n: Node2D) -> void:
	var w := Game.world
	if w == null or ch.dead:
		return
	var v: Dictionary = LinkKit.vis.get(ch.net_id, {})
	var now: float = w.time
	var face := Vector2.from_angle(ch.face_angle)
	var mine: bool = w.local_champion == ch
	var parry_left := float(v.get("p", -1.0)) - now
	if parry_left > 0.0 and now < float(v.get("s", -1.0)):
		var sp: Vector2 = ch.socket("shield")
		var at: Vector2 = n.to_local(sp) if sp.is_finite() else Vector2(face.x * 30.0, -40.0 + face.y * 10.0)
		var k := clampf(parry_left / 0.3, 0.0, 1.0)
		_twinkle(n, at, 9.0 + 9.0 * k, now * 3.0, Color(1.0, 0.97, 0.82, 0.35 + 0.6 * k))
	if ch.charge_slot == "r":
		var k := ch.charge_amount
		var rng := 1500.0 + 1500.0 * k
		# The mid-air shot draws no thread: only his player's aiming circle shows where it goes.
		if (mine or k >= 0.5) and not v.get("ar", false):
			var a := (0.18 + 0.3 * k) if mine else 0.12 + 0.2 * (k - 0.5) * 2.0
			n.draw_line(Vector2(0, -40), face * rng + Vector2(0, -40), Color(COL_LIGHT, a), 3.0 if mine else 2.0, true)
			if mine:
				n.draw_line(Vector2(0, -40), face * rng + Vector2(0, -40), Color(1.0, 0.9, 0.5, 0.08 + 0.1 * k), 90.0)
		if k >= 0.999:
			_triforce(n, Vector2(0, -130), 14.0 + 2.0 * sin(now * 8.0), Color(COL_GOLD, 0.9))
	# Vantage: the extra sight range, for Link's player.
	if mine and v.get("pe", false):
		n.draw_arc(Vector2(0, 0), 900.0, 0.0, TAU, 96, Color(COL_BEAM, 0.25), 2.0, true)


static func _triforce(n: Node2D, c: Vector2, s: float, col: Color) -> void:
	var h := s * 0.866
	for o in [Vector2(0, -h), Vector2(-s * 0.5, 0), Vector2(s * 0.5, 0)]:
		var p: Vector2 = c + o
		n.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -h * 0.5), p + Vector2(s * 0.5, h * 0.5), p + Vector2(-s * 0.5, h * 0.5)]), col)
