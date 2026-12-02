class_name LinkPillar
extends Summon
## Link's Cryonis ice pillar (E, characters/link). It stands like terrain: nobody walks through it (paths go
## around it, dashes fly over it, knockbacks slam into it), and rising under enemies it throws them aside.
## Enemies break it with 3 basic attacks (abilities don't hurt it). In the river it is a bigger, longer-lasting
## floe that Link can step onto. Link can stand on top of his pillars (Vantage, see LinkKit); shatter() bursts
## it into ice shards. Everyone sees it, like terrain.

const RISE := 0.25
const HEIGHT := 95.0

var half := 55.0
var river := false
var owner_id := 0
var frozen_until := 0.0     # host: Stasis stops its timer until then
var age := 0.0
var e_def := {}
var c_def := {}
var _wall_id := 0
var _body: StaticBody2D = null
var _broken := false
var _dead_since := -1.0


func setup(d: Dictionary) -> void:
	var dd := d.duplicate()
	dd.ward = true
	dd.stationary = true
	dd.name = "Ice Pillar"
	dd.stats = {"max_hp": 3.0, "vision": 300.0, "phase_walls": 1.0}
	super.setup(dd)
	owner_id = int(d.get("owner", 0))
	river = bool(d.get("river", false))
	half = float(d.get("half", 55.0))
	gold_value = 0.0
	xp_value = 0.0
	base_radius = half
	LinkKit.track(owner_id, "pillar", self)
	if world == null or world.map == null:
		return
	# Every machine routes paths around it; only the host simulates collisions.
	_wall_id = world.map.add_temp_wall(global_position, Vector2.RIGHT, Vector2(half, half))
	if not puppet:
		_body = StaticBody2D.new()
		_body.collision_layer = 1
		_body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var sh := RectangleShape2D.new()
		sh.size = Vector2(half, half) * 2.0
		cs.shape = sh
		_body.add_child(cs)
		add_child(_body)


## Host: right after spawning. Enemies where it rises are thrown aside (airborne) and hurt; allies are nudged
## out of the way; Link himself rides it up.
func init_pillar(ch: Champion, e: Dictionary, ctx: Dictionary, duration: float) -> void:
	init_server(ch, duration, {}, {})
	e_def = e
	c_def = ctx
	for t in [0, 1]:
		if t != team:
			add_status({"type": "reveal", "time": duration + 5.0, "team": t}, self, "pillar_seen")
	var amount := Effects.num(e.get("amount"), ctx, 40.0)
	var up := Effects.num(e.get("knockup"), ctx, 0.6)
	for u in world.units.duplicate():
		if u == self or u.dead or u.is_structure or u.is_ward or (u.forced != null and u.forced.dash):
			continue
		var rel: Vector2 = u.global_position - global_position
		var r: float = u.pathing_radius()
		if absf(rel.x) >= half + r or absf(rel.y) >= half + r:
			continue
		if u == ch:
			LinkKit.ride_pillar(ch, self)
			continue
		var px := half + r + 4.0 - absf(rel.x)
		var py := half + r + 4.0 - absf(rel.y)
		var out := Vector2(signf(rel.x) if rel.x != 0.0 else 1.0, 0.0) * px if px < py else Vector2(0.0, signf(rel.y) if rel.y != 0.0 else 1.0) * py
		var to: Vector2 = u.global_position + out
		if world.map.is_wall(to):
			to = world.map.nearest_open(to)
			out = to - u.global_position
		if u.team == team:
			u.global_position = to
			u.path = PackedVector2Array()
			continue
		var c := Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": global_position})
		if not Effects._blocked(u, c):
			Effects.run([{"type": "damage", "amount": amount, "damage_type": "magic", "vfx": "spark", "color": LinkVisuals.COL_ICE}], c)
			var prev = u.forced
			u.knockback(out, up, false, ch, "e")
			if u.forced != null and not is_same(u.forced, prev):
				world.fx("arc", {"v": u.net_id, "d": up, "h": 90.0})
				world.fx("text", {"pos": u.global_position + Vector2(0, -70), "text": "Airborne!", "color": Color(0.7, 0.92, 1.0), "size": 16})
				Effects._cc_event("knockback", u, c)
				continue
		u.global_position = to   # couldn't be thrown (unstoppable, pinned...): it is still moved off the ice
		u.path = PackedVector2Array()
	world.fx("link_vfx", {"k": "ice_rise", "p": global_position, "r": half, "v": owner_id})


func contains(p: Vector2, pad := 0.0) -> bool:
	var rel := p - global_position
	return absf(rel.x) <= half + pad and absf(rel.y) <= half + pad


func rising() -> bool:
	return age < RISE


## How high the top face is above the ground, in pixels (the art's "top" mark, or the stand-in block's).
func top() -> float:
	var p := LinkVisuals.prop(char_id, "pillar")
	if not p.is_empty() and Vector2(p.top).is_finite():
		return (p.anchor.y - p.top.y) * float(p.scale) * (half / 55.0)
	return HEIGHT * (half / 55.0) * (0.5 if river else 1.0)


## Host: bursts into `count` ice shards: a cone of `angle` degrees along `dir`, or a ring (360).
func shatter(dir: Vector2, angle: float, count: int) -> void:
	if dead or _broken:
		return
	var ch = world.entities.get(owner_id)
	if ch is Champion:
		var amt := Effects.num(e_def.get("amount"), c_def, 40.0) * Effects.num(e_def.get("shard_mult"), c_def, 0.6)
		var group := {}
		for i in count:
			var a := dir.angle()
			if angle >= 359.0:
				a += TAU * i / count
			elif count > 1:
				a += deg_to_rad(angle) * (float(i) / (count - 1) - 0.5)
			var d := Vector2.from_angle(a)
			var s := LinkKit.spawn_shot(ch, "shard", global_position + d * half * 0.7, d, Effects.num(e_def.get("shard_range"), c_def, 500.0),
				1400.0, amt, "magic", Effects.sub(c_def, {"ability": "Ice Shard"}))
			s.group = group
			s.slow = Effects.num(e_def.get("shard_slow"), c_def, 0.4)
			s.slow_time = 1.5
		LinkKit.sfx(ch, "shatter", global_position)
	die(null)


## No kill credit: breaking the ice isn't killing a ward.
func die(_killer = null) -> void:
	super.die(null)


func _think(delta: float) -> void:
	if world.time < frozen_until:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		die(null)


func _on_death() -> void:
	_broken = true
	_free_wall()
	if is_instance_valid(_body):
		_body.queue_free()
		_body = null
	world.fx("link_vfx", {"k": "shatter", "p": global_position, "r": half, "v": owner_id})
	world.despawn_later(self, 0.45)   # long enough for the "pillar_break" animation


func _free_wall() -> void:
	if _wall_id != 0 and world != null and is_instance_valid(world.map):
		world.map.remove_temp_wall(_wall_id)
		_wall_id = 0
		if not puppet and not world.ended:
			for u in world.units:
				if is_instance_valid(u) and not u.is_structure:
					u.path = PackedVector2Array()


func _exit_tree() -> void:
	LinkKit.untrack(owner_id, "pillar", self)
	_free_wall()


func _process(delta: float) -> void:
	age += delta
	if dead:
		if _dead_since < 0.0:
			_dead_since = age
		if puppet and _wall_id != 0:
			_free_wall()
		queue_redraw()
	super._process(delta)


## Broken: the "pillar_break" animation plays where it stood (Unit draws nothing for the dead).
func _draw() -> void:
	if dead:
		if _dead_since >= 0.0:
			LinkVisuals.draw_prop(self, char_id, "pillar_break", Vector2.ZERO, age - _dead_since, 0.0, half / 55.0, Color.WHITE, false)
		return
	super._draw()


func _draw_ground() -> void:
	var s := half
	draw_set_transform(Vector2(0, s * 0.45), 0.0, Vector2(1.0, 0.5))
	draw_rect(Rect2(-s * 1.1, -s * 1.1, s * 2.2, s * 2.2), Color(0.0, 0.05, 0.12, 0.3))
	draw_set_transform(Vector2.ZERO)


func _draw_body() -> void:
	var k := clampf(age / RISE, 0.0, 1.0)
	var frozen: bool = LinkKit.stasis.has(net_id)
	var tint := Color(1.25, 1.15, 0.7) if frozen else (Color(1.5, 1.5, 1.6) if flash > 0.0 else Color.WHITE)
	var sc := half / 55.0
	if LinkVisuals.draw_prop(self, char_id, "pillar_rise" if k < 1.0 else "pillar", Vector2.ZERO, age if k < 1.0 else age - RISE, 0.0, sc, tint, k >= 1.0):
		return
	# Stand-in: a block of ice seen from the game camera (top face, front face, glints).
	var h := top() * (0.15 + 0.85 * k)
	var s := half
	var d := s * 0.5
	var ice := LinkVisuals.COL_ICE * tint
	var front := PackedVector2Array([Vector2(-s, -h + d), Vector2(s, -h + d), Vector2(s, d), Vector2(-s, d)])
	draw_polygon(front, PackedColorArray([Color(ice.darkened(0.05), 0.92), Color(ice.darkened(0.25), 0.92),
		Color(ice.darkened(0.45), 0.95), Color(ice.darkened(0.2), 0.95)]))
	var topf := PackedVector2Array([Vector2(-s, -h - d), Vector2(s, -h - d), Vector2(s, -h + d), Vector2(-s, -h + d)])
	draw_colored_polygon(topf, Color(ice.lightened(0.35), 0.95))
	draw_polyline(PackedVector2Array([Vector2(-s, d), Vector2(-s, -h - d), Vector2(s, -h - d), Vector2(s, d), Vector2(-s, d)]),
		Color(1, 1, 1, 0.7), 2.0, true)
	draw_line(Vector2(-s, -h + d), Vector2(s, -h + d), Color(1, 1, 1, 0.8), 2.0, true)
	for i in 3:
		var x := -s * 0.6 + s * 0.55 * i
		draw_line(Vector2(x, -h * 0.85 + d), Vector2(x + s * 0.18, -h * 0.35 + d), Color(1, 1, 1, 0.35), 2.0, true)
	if frozen:
		draw_rect(Rect2(-s - 6, -h - d - 6, 2 * s + 12, h + 2 * d + 12), Color(LinkVisuals.COL_STASIS, 0.8), false, 3.0)


func bar_width() -> float:
	return 30.0
