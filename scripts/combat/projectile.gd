class_name Projectile
extends Node2D
## Basic-attack bolts (homing) and ability projectiles (straight, homing or boomerang).

var world: World
var net_id := 0
var puppet := false
var team := 0
var radius := 8.0
var color := Color.WHITE
var tex: Texture2D = null
var dir := Vector2.RIGHT

var mode := "attack"
var source = null
var target = null
var damage := 0.0
var crit := false
var attack = null           # basic attacks: the attack definition it was fired with
var attack_pierce := false
var speed := 1000.0
var effect := {}
var ctx := {}
var max_dist := 800.0
var traveled := 0.0
var hit_ids := {}
var pierce := 0
var hit_radius := -1.0       # collision radius if different from the visual radius
var stop_on_champion := false
var returning := false
var return_hits := true      # false: the way back is only visual ("return_hits": false)
var _ended := false
var sprite_size := 0.0       # drawn size of the sprite (0 = from the radius)
var spin := 0.0              # sprite spin in degrees per second
var _spin_a := 0.0
var affects := "enemies"
var hits_structures := false
var through_walls := true   # abilities fly over terrain unless their effect says "through_walls": false
var last_hit = null
var done := false
var reflectable := true      # false: a parry can block it but never send it back ("reflectable": false)
var reflected := false       # turned around by a parry (Projectile.reflect)
var trail: Line2D
var origin := Vector2.ZERO   # where it was released
var plain := false           # "plain": only its sprite (or orb) - no glow, trail or sparkles behind it
var look := Callable()       # draw-style kit look: look_under, then look_node (additive)
var look_under: Node2D
var look_node: Node2D
var look_data := {}          # what it was spawned with, for the look
var swept_hit: Callable
var swept_wall: Callable
var sweep_radius := 0.0
var guide = null             # swept projectiles: a Unit they keep turning toward (still hit the first unit in the way)
var look_name := ""          # node-style kit look: replaces the default glow, trail and drawing
var look_state := {}         # free scratch space for the look
var _kit_dressed := false    # a node-style kit look (Kits.add_look f(p)) dressed it

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0


func setup(d: Dictionary) -> void:
	global_position = d.pos
	dir = d.get("dir", Vector2.RIGHT)
	radius = float(d.get("radius", 8.0))
	team = int(d.get("team", 0))
	color = d.get("color", Color.WHITE)
	var spr := str(d.get("sprite", ""))
	if spr != "":
		tex = Content.char_texture(str(d.get("char", "")), spr)
	sprite_size = float(d.get("sprite_size", 0.0))
	spin = float(d.get("spin", 0.0))
	look_name = str(d.get("look", ""))
	if d.get("look_state") is Dictionary:   # starting data for a kit look (sent to every peer with the spawn)
		look_state = d.look_state.duplicate()
	look_state["src"] = int(d.get("src", 0))   # net id of the caster (host and clients), for kit looks
	origin = global_position
	plain = bool(d.get("plain", false))
	if str(d.get("look", "")) != "":
		look = Kits.look(str(d.look))
		look_data = d
	net_from = global_position
	net_to = global_position
	rotation = dir.angle()


func init_attack(src, tgt, dmg: float, spd: float, is_crit := false) -> void:
	mode = "attack"
	source = src
	team = src.team
	target = tgt
	damage = dmg
	speed = spd
	crit = is_crit
	if tgt is Minion and src is Champion:
		tgt.note_attack(self, src)


func init_ability(e: Dictionary, c: Dictionary, d: Vector2, homing_target) -> void:
	mode = "ability"
	effect = e
	ctx = c
	dir = d
	team = int(c.get("team", 0))
	speed = maxf(Effects.num(e.get("speed"), c, 900.0), 10.0)
	max_dist = Effects.num(e.get("range"), c, float(c.get("range", 800.0)))
	var p = e.get("pierce", false)
	if p is bool:
		pierce = -1 if p else 0
	elif p is float or p is int:
		pierce = int(p)
	affects = str(e.get("affects", "enemies"))
	hits_structures = bool(e.get("hits_structures", false))
	through_walls = bool(e.get("through_walls", true))
	hit_radius = Effects.num(e.get("hit_radius"), c, -1.0)
	stop_on_champion = bool(e.get("stop_on_champion", false))
	return_hits = bool(e.get("return_hits", true))
	reflectable = bool(e.get("reflectable", true))
	target = homing_target


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended or done:
		return
	if not Perf.on:
		_fly(delta)
		return
	var t0 := Time.get_ticks_usec()
	_fly(delta)
	Perf.sim(&"projectiles", t0)


func _fly(delta: float) -> void:
	if mode == "attack":
		_attack_step(delta)
		return
	if swept_hit.is_valid():
		_swept_step(delta)
		return
	if target != null:
		if not is_instance_valid(target) or target.dead:
			_finish()
			return
		var to: Vector2 = target.global_position - global_position
		var step := minf(speed * delta, maxf(to.length() - target.radius, 0.0))
		if not through_walls and world.map.wall_distance(global_position, to.normalized(), step) < INF:
			_finish()
			return
		if to.length() <= speed * delta + target.radius:
			global_position = target.global_position
			if _intercepted(target):
				return
			_hit(target)
			_finish()
			return
		dir = to.normalized()
		global_position += dir * speed * delta
		rotation = dir.angle()
		return
	var return_reached := false
	var step_length := speed * delta
	if returning:
		var c = ctx.get("caster")
		if not is_instance_valid(c) or c.dead:
			_finish()
			return
		var back: Vector2 = c.global_position - global_position
		return_reached = back.length() <= step_length + c.radius
		step_length = minf(step_length, maxf(back.length() - c.radius, 0.0))
		dir = back.normalized()
	if not returning:
		step_length = minf(step_length, maxf(0.0, max_dist - traveled))
	var from := global_position
	var wall := INF if through_walls else world.map.wall_distance(from, dir, step_length)
	var end := from + dir * minf(step_length, wall)
	global_position = end
	traveled += step_length
	rotation = dir.angle()
	if not (returning and not return_hits):
		for entry: Dictionary in _sweep_contacts(from, end, hit_radius if hit_radius >= 0.0 else radius):
			var u: Unit = entry.unit
			if u == ctx.get("caster") or float(entry.distance) >= wall:
				continue
			global_position = from + dir * float(entry.distance)
			if _intercepted(u):
				hit_ids[u.net_id] = true
				return
			hit_ids[u.net_id] = true
			_hit(u)
			if done:
				return
			if pierce == 0 or (stop_on_champion and u.is_champion):
				if bool(effect.get("returns", false)) and not returning:
					_turn_back()
				else:
					_finish()
				return
			if pierce > 0:
				pierce -= 1
	global_position = end
	if wall < INF or return_reached:
		_finish()
		return
	if not returning and traveled >= max_dist:
		if bool(effect.get("returns", false)):
			_turn_back()
		else:
			_finish()


## Boomerangs fly back to the caster. With "return_hits": false the way back hits nothing and on_end
## runs here, where it turned.
func _turn_back() -> void:
	returning = true
	hit_ids.clear()
	if not return_hits:
		_run_end()


## About to hit `u`: a character kit's "intercept" hook (Link's shield) may take the projectile over
## (Projectile.reflect) or destroy it. True when it must not hit `u` now.
func _intercepted(u) -> bool:
	if not (u is Unit) or not u.hooks.has("intercept"):
		return false
	return bool(u.hooks.intercept.call(u, self))


## Who sent this projectile (the attacker of a basic attack, the caster of an ability).
func thrower() -> Unit:
	var t = source if mode == "attack" else ctx.get("caster")
	return t if is_instance_valid(t) and t is Unit else null


## Sends the projectile back for `by` (a parry): it joins `by`'s team and flies along `new_dir`; homing
## ones turn toward their thrower. Ability projectiles keep the thrower's numbers (their formulas read the
## thrower's stats through "stats_from") but `by` gets the credit. Basic attacks deal their damage, no on-hit.
func reflect(by: Unit, new_dir: Vector2) -> void:
	var back := thrower()
	team = by.team
	reflected = true
	if mode == "attack":
		if target is Minion:
			target.pending_attacks.erase(net_id)
		source = by
		target = back if back != null and not back.dead else null
		if target == null:
			world.despawn(self)
		return
	var c := ctx.duplicate()
	c.stats_from = back
	c.caster = by
	c.team = by.team
	c.src_slot = "reflect"
	c.ability = "Reflected " + str(ctx.get("ability", ""))
	c.char = str(ctx.get("char", ""))
	ctx = c
	dir = new_dir.normalized() if new_dir.length() > 0.01 else -dir
	rotation = dir.angle()
	hit_ids.clear()
	returning = false
	traveled = 0.0
	max_dist = maxf(max_dist, 600.0)
	if target != null:
		target = back if back != null and not back.dead and back.team != team else null


func _attack_step(delta: float) -> void:
	if not is_instance_valid(target) or target.dead:
		world.despawn(self)
		return
	var to: Vector2 = target.global_position - global_position
	var step := speed * delta
	if to.length() <= step + target.radius * 0.5:
		if _intercepted(target):
			return
		if reflected:
			# A parried basic attack: its damage, now dealt by the one who sent it back (no on-hit effects).
			target.take_damage(damage, source if is_instance_valid(source) else null, "physical",
				{"proc": true, "vfx": "spark", "col": color, "dir": dir.angle()})
		elif is_instance_valid(source):
			source.land_attack(target, damage, crit, attack, attack_pierce, to if to.length() > 1.0 else dir)
		else:
			target.take_damage(damage, null, "physical", {"attack": true})
		world.despawn(self)
		return
	dir = to.normalized()
	global_position += dir * step
	rotation = dir.angle()


func _swept_step(delta: float) -> void:
	if guide != null and is_instance_valid(guide) and not guide.dead:
		var to: Vector2 = guide.global_position - global_position
		if to.length() > 1.0:
			dir = to.normalized()
			rotation = dir.angle()
	var step := minf(speed * delta, max_dist - traveled)
	var from := global_position
	var wall := INF if through_walls else world.map.wall_distance(from, dir, step)
	var end := from + dir * minf(step, wall)
	for entry: Dictionary in _sweep_contacts(from, end, sweep_radius, hits_structures):
		var u: Unit = entry.unit
		if not u.targetable() or float(entry.distance) >= wall:
			continue
		hit_ids[u.net_id] = true
		global_position = from + dir * float(entry.distance)
		if _intercepted(u):
			_finish()   # kit-scripted shots can be blocked, not sent back
			return
		if bool(swept_hit.call(u)) or pierce == 0:
			_finish()
			return
		if pierce > 0:
			pierce -= 1
	global_position = end
	traveled += step
	if wall < INF and swept_wall.is_valid():
		swept_wall.call(end)
	if wall < INF or traveled >= max_dist:
		_finish()


func _sweep_contacts(from: Vector2, to: Vector2, width: float, wards := false) -> Array:
	var contacts := []
	var direction := (to - from).normalized()
	var length := from.distance_to(to)
	for u: Unit in world.query_line(from, to, width, team, affects, hits_structures, wards):
		if hit_ids.has(u.net_id) or (wards and u.is_ward and not u.visible_to(team)):
			continue
		var offset := u.global_position - from
		var along := offset.dot(direction)
		var perpendicular := offset.cross(direction)
		var r := width + u.radius
		if absf(perpendicular) > r:
			continue
		var half := sqrt(maxf(r * r - perpendicular * perpendicular, 0.0))
		if along + half < 0.0 or along - half > length:
			continue
		contacts.append({"unit": u, "distance": maxf(along - half, 0.0)})
	contacts.sort_custom(func(a, b): return a.distance < b.distance or (a.distance == b.distance and a.unit.net_id < b.unit.net_id))
	return contacts


func _hit(u) -> void:
	last_hit = u
	Effects.run(effect.get("on_hit"), Effects.sub(ctx, {"target": u, "pos": global_position, "origin": global_position - dir * 40.0}))


func _finish() -> void:
	if done:
		return
	done = true
	_run_end()
	world.despawn(self)


func _run_end() -> void:
	if _ended:
		return
	_ended = true
	if effect.has("on_end"):
		var t = last_hit if is_instance_valid(last_hit) else null
		Effects.run(effect.on_end, Effects.sub(ctx, {"target": t, "pos": global_position, "origin": global_position}))


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([global_position.x, global_position.y, rotation])


func apply_net_state(s: PackedFloat32Array) -> void:
	net_from = global_position
	net_to = Vector2(s[0], s[1])
	net_t = 0.0
	rotation = s[2]


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if look_name != "" and Kits.apply_look(look_name, self):
		_kit_dressed = true
		return
	if look.is_valid():
		look_under = Node2D.new()
		look_under.draw.connect(func(): look.call(self, look_under, false))
		add_child(look_under)
		look_node = Node2D.new()
		look_node.material = Vfx.add_material()
		look_node.draw.connect(func(): look.call(self, look_node, true))
		add_child(look_node)
	if plain or look.is_valid():
		return
	var g := Sprite2D.new()
	g.texture = Vfx.glow()
	g.material = Vfx.add_material()
	g.modulate = Color(color.lightened(0.25), 0.8)
	g.scale = Vector2.ONE * radius * 5.0 / 64.0
	add_child(g)
	trail = Line2D.new()
	trail.top_level = true
	trail.width = radius * 1.7
	var wc := Curve.new()
	wc.add_point(Vector2(0, 1))
	wc.add_point(Vector2(1, 0.1))
	trail.width_curve = wc
	var gr := Gradient.new()
	gr.set_color(0, Color(color.lightened(0.3), 0.8))
	gr.set_color(1, Color(color, 0.0))
	trail.gradient = gr
	trail.material = Vfx.add_material()
	trail.joint_mode = Line2D.LINE_JOINT_ROUND
	trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(trail)
	if radius >= 10.0:
		var p := CPUParticles2D.new()
		p.amount = 18
		p.lifetime = 0.4
		p.local_coords = false
		p.spread = 180.0
		p.initial_velocity_min = 10.0
		p.initial_velocity_max = 50.0
		p.scale_amount_min = 2.5
		p.scale_amount_max = 4.5
		p.color = color.lightened(0.3)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = ramp
		p.material = Vfx.add_material()
		add_child(p)


func _process(delta: float) -> void:
	if puppet:
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	if spin != 0.0:
		_spin_a += deg_to_rad(spin) * delta
		queue_redraw()
	if look_node != null:
		look_under.queue_redraw()
		look_node.queue_redraw()
	if trail == null:
		return
	if trail.get_point_count() == 0 or trail.get_point_position(0).distance_to(global_position) > 3.0:
		trail.add_point(global_position, 0)
		if trail.get_point_count() > 10:
			trail.remove_point(10)


func _draw() -> void:
	if _kit_dressed or look.is_valid():
		return
	if tex != null:
		var s := (sprite_size if sprite_size > 0.0 else radius * 2.6) / maxf(tex.get_width(), tex.get_height())
		var size := Vector2(tex.get_width(), tex.get_height()) * s
		if spin != 0.0:
			draw_set_transform(Vector2.ZERO, _spin_a - rotation)
		draw_texture_rect(tex, Rect2(-size * 0.5, size), false)
		return
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2(radius * 0.15, 0), radius * 0.55, color.lightened(0.6))
	draw_circle(Vector2(radius * 0.25, 0), radius * 0.25, Color.WHITE)
