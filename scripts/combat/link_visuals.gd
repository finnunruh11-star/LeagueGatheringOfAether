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

var fairies: Array = []      # {v (Link net id), until, t0}
var w: World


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
	queue_redraw()


# ---------------------------------------------------------------- one-shots ---

## A "link_vfx" event: {k: kind, ...}.
static func play(world: World, d: Dictionary) -> void:
	var lay := world.fx_layer
	var u = world.entities.get(int(d.get("v", 0)))
	var at: Vector2 = d.get("p", u.global_position if u is Node2D else Vector2.ZERO)
	var ang := float(d.get("a", 0.0))
	match str(d.get("k", "")):
		"swing":
			var col := COL_GOLD if d.get("c", false) else Color(0.85, 0.97, 1.0)
			_burst(lay, "swing", at, {"a": ang, "r": float(d.get("r", 300.0)), "an": float(d.get("an", 130.0)), "col": col,
				"rev": int(d.get("st", 1)) == 2, "dur": 0.2})
			if d.get("c", false):
				Vfx.flash(lay, at, Color(1.0, 0.9, 0.5, 0.7), 90.0, 0.2)
		"spin":
			var full: bool = d.get("full", false)
			var r := float(d.get("r", 340.0))
			_burst(lay, "spin", at, {"r": r, "col": COL_GOLD if full else Color(0.85, 0.97, 1.0), "dur": 0.32 if full else 0.24, "full": full})
			Vfx.flash(lay, at, Color(COL_BEAM, 0.55), r * 0.8, 0.3, Vfx.ring(), 1.4)
			if full:
				Vfx.particles(lay, at, COL_GOLD, 40, 620.0, 0.55, 4.0, Vector2.ZERO, Vector2.UP, 180.0, true)
				world.shake_at(at, 7.0)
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
			var p := at + dir * 70.0 + Vector2(0, -40)
			Vfx.flash(lay, p, Color(1.0, 0.95, 0.65, 1.0), 120.0 if d.get("first", true) else 70.0, 0.22)
			Vfx.flash(lay, p, Color(1.0, 0.9, 0.5, 0.9), 150.0, 0.3, Vfx.ring(), 1.6)
			Vfx.play(lay, "star", p, randf() * TAU, 1.6, COL_GOLD, true)
			Vfx.particles(lay, p, COL_GOLD, 30, 560.0, 0.45, 3.5, Vector2(0, 300), dir, 70.0, true)
			world.shake_at(at, 4.0)
		"block":
			var p := at + Vector2.from_angle(ang) * 60.0 + Vector2(0, -40)
			Vfx.particles(lay, p, Color(0.75, 0.88, 1.0), 12, 320.0, 0.3, 3.0, Vector2(0, 400), Vector2.from_angle(ang), 60.0, true)
			Vfx.flash(lay, p, Color(0.6, 0.8, 1.0, 0.6), 50.0, 0.15)
			# The shield takes the hit: a short shove back ("hurt@shield") unless he is busy with an action.
			if u is Unit and u.sprite != null and not u._act_on and u._clips("hurt") != null:
				u._oneshot = "hurt"
				u._clip_state = ""
		"bash":
			_burst(lay, "cone", at, {"a": ang, "r": float(d.get("r", 200.0)), "an": 120.0, "col": Color(0.7, 0.85, 1.0), "dur": 0.22})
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
			Vfx.flash(lay, at + Vector2(0, -40), Color(1.0, 0.9, 0.6, 0.6), 40.0, 0.15)
		"stasis_lock":
			var to: Vector2 = d.get("to", at)
			world.fx("line", {"from": at + Vector2(0, -40), "to": to, "color": COL_STASIS})
			Vfx.flash(lay, to, Color(COL_STASIS, 0.8), 70.0, 0.25, Vfx.ring(), 1.3)
		"stasis_release":
			Vfx.flash(lay, at, Color(1.0, 0.6, 0.25, 0.9), 110.0, 0.3, Vfx.ring(), 1.6)
			Vfx.particles(lay, at, Color(1.0, 0.75, 0.3), 24, 520.0, 0.4, 3.5, Vector2.ZERO, Vector2.from_angle(ang), 50.0, true)
		"fairy":
			node(world).fairies.append({"v": int(d.get("v", 0)), "until": world.time + float(d.get("d", 3.0)), "t0": world.time})
			Vfx.flash(lay, at + Vector2(0, -50), Color(COL_FAIRY, 0.9), 90.0, 0.4)
			Vfx.particles(lay, at + Vector2(0, -50), COL_FAIRY, 26, 300.0, 0.8, 3.0, Vector2(0, -60), Vector2.UP, 180.0, true)
		"bow_full":
			Vfx.flash(lay, at + Vector2(0, -60), Color(COL_LIGHT, 0.9), 70.0, 0.3)
		"arrow_fire":
			var dir := Vector2.from_angle(ang)
			Vfx.flash(lay, at + dir * 40.0 + Vector2(0, -40), Color(COL_LIGHT, 1.0), 130.0, 0.25)
			Vfx.particles(lay, at + dir * 40.0, COL_LIGHT, 30, 700.0, 0.4, 3.5, Vector2.ZERO, dir, 30.0, true)
		"arrow_hit":
			Vfx.flash(lay, at, Color(COL_LIGHT, 1.0), 110.0, 0.3)
			Vfx.flash(lay, at, Color(1.0, 0.9, 0.55, 0.8), 160.0, 0.4, Vfx.ring(), 1.5)
			Vfx.particles(lay, at, COL_LIGHT, 26, 600.0, 0.5, 3.5, Vector2.ZERO, Vector2.UP, 180.0, true)
			world.shake_at(at, 8.0)
		"prism":
			Vfx.flash(lay, at, Color(COL_LIGHT, 1.0), 120.0, 0.3, Vfx.ring(), 1.6)
		"launch":
			Vfx.particles(lay, at + Vector2(0, 30), Color(0.7, 0.85, 1.0, 0.8), 20, 340.0, 0.4, 4.0, Vector2(0, 200), Vector2.UP, 90.0)


static func _burst(lay: Node, kind: String, at: Vector2, d: Dictionary) -> void:
	var b := Burst.new()
	b.kind = kind
	b.d = d
	b.position = at
	b.dur = float(d.get("dur", 0.25))
	lay.add_child(b)


## A short procedural effect: a sword arc, a spin ring, an expanding light ring or a cone blast.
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
			"swing":
				# A crescent sweeping across the cone, brightest at its leading edge.
				var half := deg_to_rad(float(d.get("an", 130.0))) * 0.5
				var a0 := float(d.get("a", 0.0))
				var sweep := clampf(p * 1.8, 0.0, 1.0)
				var from := -half if not d.get("rev", false) else half
				var to := lerpf(from, -from, sweep)
				var r := float(d.get("r", 300.0)) * 0.78
				var steps := 14
				for i in steps:
					var k0 := float(i) / steps
					var k1 := float(i + 1) / steps
					var aa := a0 + lerpf(from, to, k0)
					var ab := a0 + lerpf(from, to, k1)
					var al := fade * (0.25 + 0.75 * k1)
					draw_line(Vector2.from_angle(aa) * r + Vector2(0, -30), Vector2.from_angle(ab) * r + Vector2(0, -30), Color(col, al), 10.0 * (0.4 + 0.6 * k1), true)
					draw_line(Vector2.from_angle(aa) * r * 0.82 + Vector2(0, -30), Vector2.from_angle(ab) * r * 0.82 + Vector2(0, -30), Color(1, 1, 1, al * 0.7), 3.0, true)
			"spin":
				var r := float(d.get("r", 340.0)) * (0.55 + 0.45 * minf(p * 2.0, 1.0))
				var a := p * TAU * (2.0 if d.get("full", false) else 1.2)
				draw_arc(Vector2(0, -20), r, a, a + PI * 1.4, 48, Color(col, 0.85 * fade), 14.0 * fade + 2.0, true)
				draw_arc(Vector2(0, -20), r * 0.88, a + PI, a + PI * 2.2, 40, Color(1, 1, 1, 0.6 * fade), 4.0, true)
			"ring":
				var r := float(d.get("r", 600.0)) * (0.2 + 0.8 * p)
				if d.get("flat", false):
					draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(col, 0.8 * fade), 6.0 * fade + 1.0, true)
				draw_arc(Vector2.ZERO, r * 0.96, 0.0, TAU, 96, Color(1, 1, 1, 0.5 * fade), 2.0, true)
			"cone":
				var half := deg_to_rad(float(d.get("an", 120.0))) * 0.5
				var dir := Vector2.from_angle(float(d.get("a", 0.0)))
				var r := float(d.get("r", 200.0)) * (0.6 + 0.4 * p)
				var pts := PackedVector2Array([Vector2.ZERO])
				for i in 13:
					pts.append(dir.rotated(-half + 2.0 * half * i / 12.0) * r)
				draw_colored_polygon(pts, Color(col, 0.4 * fade))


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
	# Fairies circling the Link they came out for.
	for f in fairies:
		var u = w.entities.get(int(f.v))
		if not (u is Unit) or not u.visible:
			continue
		var t := now - float(f.t0)
		var center: Vector2 = u.global_position + Vector2(0, -50 - u.lift)
		var p := center + Vector2(cos(t * 5.0) * 46.0, sin(t * 5.0) * 20.0 - 10.0 * sin(t * 2.0))
		draw_texture_rect(Vfx.glow(), Rect2(p - Vector2(18, 18), Vector2(36, 36)), false, Color(COL_FAIRY, 0.9))
		if not draw_prop(self, u.char_id, "fairy", p, t, 0.0, 1.0):
			draw_circle(p, 5.0, Color(1, 1, 1))


# ------------------------------------------------------------ on Link ---

## The "draw" hook: drawn over Link's health bar layer, in his local coordinates. The shield arc, the glow of
## the Master Sword while beams are ready, the Light Arrow's aim thread and charge glyph, the spin charge.
static func draw_link(ch: Champion, n: Node2D) -> void:
	var w := Game.world
	if w == null or ch.dead:
		return
	var v: Dictionary = LinkKit.vis.get(ch.net_id, {})
	var now: float = w.time
	var face := Vector2.from_angle(ch.face_angle)
	var mine: bool = w.local_champion == ch
	# Master Sword ready: a cyan glint orbiting the sword arm (everyone sees it: poke him below 90% to stop it).
	if v.get("b", false):
		var a := now * 3.0
		var hand := Vector2(face.x * 26.0, -46.0 + face.y * 12.0)
		n.draw_texture_rect(Vfx.glow(), Rect2(hand - Vector2(20, 20), Vector2(40, 40)), false, Color(COL_BEAM, 0.45 + 0.15 * sin(now * 6.0)))
		for i in 3:
			var p := hand + Vector2.from_angle(a + i * TAU / 3.0) * 16.0
			n.draw_circle(p, 2.5, Color(1, 1, 1, 0.9))
	# The raised shield: its guarded arc in front, gold while a Perfect Parry is possible.
	var sh_to := float(v.get("s", -1.0))
	if now < sh_to:
		var parry := now < float(v.get("p", -1.0))
		var half := deg_to_rad(float(v.get("a", 140.0))) * 0.5
		var col := COL_GOLD if parry else Color(0.55, 0.78, 1.0)
		var r: float = ch.radius + 22.0
		var pts := PackedVector2Array()
		for i in 17:
			pts.append(Vector2(0, -20) + Vector2.from_angle(ch.face_angle - half + 2.0 * half * i / 16.0) * r)
		for i in 17:
			pts.append(Vector2(0, -20) + Vector2.from_angle(ch.face_angle + half - 2.0 * half * i / 16.0) * (r - 14.0))
		n.draw_colored_polygon(pts, Color(col, 0.28 if parry else 0.16))
		n.draw_arc(Vector2(0, -20), r, ch.face_angle - half, ch.face_angle + half, 24, Color(col, 0.95 if parry else 0.6), 7.0 if parry else 4.0, true)
		if parry:
			n.draw_arc(Vector2(0, -20), r + 9.0, ch.face_angle - half, ch.face_angle + half, 24, Color(1, 1, 1, 0.6), 2.0, true)
	# Charging: the spin glow, or the bow's light (a Triforce at full charge) and its aim thread.
	if ch.charge_slot == "q":
		var k := ch.charge_amount
		n.draw_arc(Vector2(0, -20), ch.radius + 10.0 + 25.0 * k, 0.0, TAU * k, 40, Color(COL_BEAM if k < 0.999 else COL_GOLD, 0.8), 4.0, true)
	elif ch.charge_slot == "r":
		var k := ch.charge_amount
		var rng := 1500.0 + 1500.0 * k
		if mine or k >= 0.5:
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
