class_name Jurgen
extends Summon
## Ava's bat (characters/ava, Q). A flying pet with a damaging, slowing aura. Ava orders him with
## Q's recast (AvaKit.jurgen_effect): to a spot (he stays), onto a unit (he follows it) or onto an
## allied Ava (he sits on her shoulder: the aura is centered on her and he can't be targeted).
## Numbers come from the character's "rules.jurgen" block (expressions see Ava as the caster).

const SHOULDER := Vector2(18, -46)

var cfg := {}
var order := "ground"          # ground | unit (follow it) | mount (fly to an Ava and sit on her) | trail (follow Ava while she is low)
var goal_pos := Vector2.ZERO
var goal_unit = null
var mounted_on = null
var outside_t := 0.0           # seconds outside the leash (replicated)
var owner_id := 0
var mounted_id := 0            # replicated: the Ava he sits on (clients draw him on her shoulder)
var aura_radius := 394.0
var leash := 545.0
var _aura_t := 0.0
var _proc_t := {}
var _stat_t := 0.0


func setup(d: Dictionary) -> void:
	super.setup(d)
	owner_id = int(d.get("owner", 0))
	aura_radius = float(d.get("aura_radius", 394.0))
	leash = float(d.get("leash", 545.0))
	separate = false
	base_stats.attack_damage = 0.0
	base_stats.vision = 675.0
	gold_value = 10.0
	aggro_priority = -400.0    # towers and minions hit him before other targets (like Yorick's ghouls)
	follow_recall = true       # Ava's finished recall takes him to the fountain too
	sprite_info = Content.summon_sprite(char_id, "jurgen")
	hooks["sprite_form"] = func(_u: Unit) -> String: return "perch" if mounted_id != 0 else ""


func _ready() -> void:
	super._ready()
	collision_mask = 0         # flies over walls


func init_server(owner, duration: float, e: Dictionary, ctx: Dictionary) -> void:
	super.init_server(owner, duration, e, ctx)
	cfg = AvaKit.rules(owner).get("jurgen", {})
	gold_value = Effects.num(cfg.get("gold"), ctx, 10.0)
	aggro_priority = Effects.num(cfg.get("aggro_priority"), ctx, -400.0)
	_refresh_stats()
	recompute_stats()
	hp = stats.max_hp


func _ctx() -> Dictionary:
	var o = owner_unit
	var r := 1
	if o is Champion:
		r = maxi(int(o.ranks.get("q", 1)), 1)
	return {"caster": o, "target": self, "team": team, "rank": r, "src_slot": "q", "ability": display_name, "char": char_id}


## HP, resistances and speed follow Ava's stats (+20% bonus HP, +50% bonus armor/MR, 200 + 25% MS).
func _refresh_stats() -> void:
	if not is_instance_valid(owner_unit):
		return
	var ctx: Dictionary = _ctx()
	base_stats.max_hp = Effects.num(cfg.get("max_hp", "300 + 0.2 * bonus_hp"), ctx, 300.0)
	base_stats.armor = Effects.num(cfg.get("armor", "0.5 * bonus_armor"), ctx, 0.0)
	base_stats.magic_resist = Effects.num(cfg.get("magic_resist", "0.5 * bonus_mr"), ctx, 0.0)
	base_stats.move_speed = Effects.num(cfg.get("move_speed", "200 + 0.25 * ms"), ctx, 290.0)
	base_stats.vision = Effects.num(cfg.get("vision", 675.0), ctx, 675.0)
	stats_dirty = true


func _think(delta: float) -> void:
	var o = owner_unit
	if not is_instance_valid(o) or o.dead or AvaKit.slot_disabled(o, "q"):
		die(null)
		return
	attack_target = null
	move_goal = null
	_stat_t -= delta
	if _stat_t <= 0.0:
		_stat_t = 0.25
		_refresh_stats()
	# Leash: outside the summoning range he heads back to Ava; after 3 s outside he withers.
	var here: Vector2 = mounted_on.global_position if mounted_on != null and is_instance_valid(mounted_on) else global_position
	if here.distance_to(o.global_position) > leash:
		outside_t += delta
		if outside_t >= Effects.num(cfg.get("wither_time"), {}, 3.0):
			_wither()
			return
		if not (order == "mount" or order == "trail") or goal_unit != o:
			order_mount(o)
	else:
		outside_t = 0.0
	# Low-HP rule: he can't sit on a low Ava; forced off, he follows her until she isn't low.
	if mounted_on != null:
		if not is_instance_valid(mounted_on) or mounted_on.dead or AvaKit.is_low(mounted_on):
			var was = mounted_on
			_dismount()
			order = "trail"
			goal_unit = was if is_instance_valid(was) and not was.dead else o
		else:
			global_position = mounted_on.global_position + SHOULDER
	elif order == "trail" and is_instance_valid(goal_unit) and not AvaKit.is_low(goal_unit):
		order = "mount"
	_aura(delta)
	_wall_vision()


func _act(delta: float) -> void:
	velocity = Vector2.ZERO
	if mounted_on != null or not can_move():
		return
	var to: Vector2 = goal_pos
	if order != "ground":
		if not is_instance_valid(goal_unit) or goal_unit.dead or (goal_unit.team != team and not (goal_unit.targetable() and goal_unit.visible_to(team))):
			# The unit he followed is gone (dead, hidden or untargetable): he stays where he is.
			order = "ground"
			goal_pos = global_position
			goal_unit = null
			return
		to = goal_unit.global_position
		if order == "mount" and global_position.distance_to(to) <= radius + goal_unit.radius + 6.0:
			if AvaKit.is_low(goal_unit):
				order = "trail"
			else:
				_mount(goal_unit)
				return
		elif order != "mount" and global_position.distance_to(to) <= radius + goal_unit.radius:
			return
	var d: Vector2 = to - global_position
	if d.length() < 2.0:
		return
	var spd: float = stats.move_speed
	velocity = d / delta if d.length() < spd * delta else d.normalized() * spd
	face(to)


# ----------------------------------------------------------------- orders ---

func order_ground(p: Vector2) -> void:
	_dismount()
	order = "ground"
	goal_pos = p
	goal_unit = null


func order_follow(u: Unit) -> void:
	_dismount()
	order = "unit"
	goal_unit = u


func order_mount(ava: Unit) -> void:
	if mounted_on == ava:
		return
	_dismount()
	goal_unit = ava
	order = "trail" if AvaKit.is_low(ava) else "mount"


## Summoned on Ava herself: he starts on her shoulder (unless she is low).
func mount_now(ava: Unit) -> void:
	if AvaKit.is_low(ava):
		order_mount(ava)
	else:
		_mount(ava)


func _mount(ava: Unit) -> void:
	mounted_on = ava
	mounted_id = ava.net_id
	order = "mounted"
	goal_unit = ava
	global_position = ava.global_position + SHOULDER
	add_status({"type": "untargetable", "time": 1.0e9, "id": "jurgen_mount"}, self, "jurgen_mount_u")
	add_status({"type": "invulnerable", "time": 1.0e9, "id": "jurgen_mount"}, self, "jurgen_mount_i")


func _dismount() -> void:
	if mounted_on == null:
		return
	mounted_on = null
	mounted_id = 0
	remove_status_id("jurgen_mount")


func _wither() -> void:
	world.fx("blast", {"pos": global_position, "radius": radius * 3.0, "color": Color(0.35, 0.42, 0.22), "angle": 360.0,
		"dir": Vector2.RIGHT, "vfx": "smoke", "team": team})
	world.fx("text", {"pos": global_position + Vector2(0, -40), "text": "withered", "color": Color(0.6, 0.7, 0.4), "size": 18, "team": team})
	die(null)


# ------------------------------------------------------------------- aura ---

## Every `tick` seconds: magic + true damage and a slow to everyone in the aura (allied champions
## and summons too, never Ava, her scarabs, allied minions or structures), plus the aura's own drain.
## Stealthed enemies it damages are revealed. The damage
## is Ava's (her omnivamp, items, kill credit and tower aggro). Item effects that react to hits
## see each target at most once per second; on-hit effects never apply.
func _aura(delta: float) -> void:
	_aura_t -= delta
	if _aura_t > 0.0:
		return
	var iv: float = maxf(Effects.num(cfg.get("tick"), {}, 0.25), 0.05)
	_aura_t += iv
	var o: Champion = owner_unit
	var center: Vector2 = mounted_on.global_position if mounted_on != null else global_position
	var slow: float = Effects.num(cfg.get("slow"), {}, 0.2)
	var now: float = world.time
	var base: Dictionary = _ctx()
	for u in world.query(center, aura_radius, team, "all", false):
		if u == self or u == o or u.dead:
			continue
		if u.team == team and u is Minion:
			continue
		if u is Scarab and u.owner_unit == o:
			continue   # never Ava's own scarabs
		var ctx: Dictionary = base.duplicate()
		ctx.target = u
		var first: bool = now - float(_proc_t.get(u.net_id, -10.0)) >= 1.0
		if first:
			_proc_t[u.net_id] = now
		var hit := {"vfx": "none", "col": color, "dir": 0.0, "ability": "q", "dot": true, "aoe": true, "proc": not first}
		var dealt := 0.0
		var md: float = Effects.num(cfg.get("magic_dps"), ctx, 0.0) * iv
		if md > 0.0:
			dealt += u.take_damage(md, o, "magic", hit)
		var td: float = Effects.num(cfg.get("true_dps"), ctx, 0.0) * iv
		if td > 0.0 and not u.dead:
			var hit2: Dictionary = hit.duplicate()
			hit2.proc = true
			dealt += u.take_damage(td, o, "true", hit2)
		if dealt > 0.0 and u.team != team and u.flags & Unit.F_STEALTH:
			# The aura reveals stealthed enemies it damages.
			u.add_status({"type": "reveal", "time": iv + 0.3, "team": team}, o, "%d:jurgen_reveal" % o.net_id)
		if dealt > 0.0 and u.team != team and not o.dead:
			var drain: float = Effects.num(cfg.get("drain"), ctx, 0.0)
			if not u.is_champion:
				drain *= Effects.num(cfg.get("drain_non_champion"), ctx, 1.0)
			if drain > 0.0:
				o.heal(dealt * drain, o, false)
		if slow > 0.0 and not u.dead and not (u is Jurgen) and not AvaKit.rules(u).has("jurgen"):
			u.add_status({"type": "slow", "amount": slow, "time": iv + 0.15}, o, "%d:jurgen_slow" % o.net_id)


## Inside a wall he is visible to every enemy who has him within their sight radius.
func _wall_vision() -> void:
	if mounted_on != null or not world.map.is_wall(global_position):
		return
	for c in world.champions.values():
		if c.team != team and not c.dead and c.global_position.distance_to(global_position) <= c.stats.vision:
			add_status({"type": "reveal", "time": 0.3, "team": c.team}, self, "jurgen_wall_%d" % c.team)


## Ava's recall finished: he came along. Off her shoulder, he flies back onto it.
func on_owner_recalled() -> void:
	outside_t = 0.0
	if mounted_on == null and is_instance_valid(owner_unit):
		order_mount(owner_unit)


func _on_death() -> void:
	_dismount()
	if is_instance_valid(owner_unit):
		owner_unit.remove_status_id("jurgen_alive")
	super._on_death()


# ---------------------------------------------------------------- network ---

func net_state() -> PackedFloat32Array:
	var s: PackedFloat32Array = super.net_state()
	s.append_array([outside_t, mounted_id, owner_id])
	return s


func apply_net_state(s: PackedFloat32Array) -> void:
	super.apply_net_state(s)
	if s.size() >= NET_BASE + 3:
		outside_t = s[NET_BASE]
		mounted_id = int(s[NET_BASE + 1])


# ---------------------------------------------------------------- drawing ---

func _shoulder_offset() -> Vector2:
	if mounted_id == 0 or world == null:
		return Vector2.ZERO
	var m = world.entities.get(mounted_id)
	if m is Unit:
		return m.global_position + SHOULDER - global_position
	return Vector2.ZERO


func _draw_ground() -> void:
	if world == null or dead:
		return
	var off: Vector2 = _shoulder_offset()
	var center: Vector2 = off - (SHOULDER if mounted_id != 0 else Vector2.ZERO)
	var pulse := 0.5 + 0.5 * sin(life * 3.0)
	draw_circle(center, aura_radius, Color(color, 0.05 + 0.03 * pulse))
	draw_arc(center, aura_radius, 0, TAU, 64, Color(color.lightened(0.2), 0.45), 2.0, true)
	# The leash circle around Ava: only her player sees it.
	var o = world.entities.get(owner_id)
	if o is Unit and world.local_champion == o:
		var oc: Vector2 = o.global_position - global_position
		var col := Color(1.0, 0.35, 0.3, 0.8) if outside_t > 0.0 else Color(0.8, 0.6, 1.0, 0.35)
		draw_arc(oc, leash, 0, TAU, 72, col, 2.0, true)
	if mounted_id == 0:
		draw_set_transform(Vector2(0, radius * 2.2), 0.0, Vector2(1.0, 0.4))
		draw_circle(Vector2.ZERO, radius * 0.8, Color(0, 0, 0, 0.25))
		draw_set_transform(Vector2.ZERO)


func _draw_body() -> void:
	var off: Vector2 = _shoulder_offset()
	var s: float = 0.6 if mounted_id != 0 else 1.0
	var c: Color = color.lerp(Color.WHITE, 0.6) if flash > 0.0 else color
	if outside_t > 0.0:
		c = c.lerp(Color(0.45, 0.5, 0.3), clampf(outside_t / 3.0, 0.0, 1.0))
	var r: float = radius * s
	var flap: float = sin(life * 14.0) * 0.35
	var lift: Vector2 = Vector2(0, -6.0 * s) if mounted_id == 0 else Vector2.ZERO
	var p: Vector2 = off + lift
	for side in [-1.0, 1.0]:
		var tip: Vector2 = p + Vector2(side * r * 1.9, -r * (0.5 + flap))
		var mid: Vector2 = p + Vector2(side * r * 1.1, r * (0.35 - flap * 0.5))
		draw_colored_polygon(PackedVector2Array([p + Vector2(side * r * 0.3, -r * 0.3), tip, mid, p + Vector2(side * r * 0.4, r * 0.3)]), c.darkened(0.35))
	draw_circle(p, r * 0.55, c)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.45, -r * 0.3), p + Vector2(-r * 0.3, -r * 0.85), p + Vector2(-r * 0.1, -r * 0.4)]), c)
	draw_colored_polygon(PackedVector2Array([p + Vector2(r * 0.45, -r * 0.3), p + Vector2(r * 0.3, -r * 0.85), p + Vector2(r * 0.1, -r * 0.4)]), c)
	draw_circle(p + Vector2(-r * 0.2, -r * 0.1), r * 0.12, Color(1, 0.3, 0.35))
	draw_circle(p + Vector2(r * 0.2, -r * 0.1), r * 0.12, Color(1, 0.3, 0.35))
	if outside_t > 0.0:
		draw_arc(p, r * 1.4, -PI / 2, -PI / 2 + TAU * clampf(outside_t / 3.0, 0.0, 1.0), 24, Color(1, 0.3, 0.3, 0.9), 2.0, true)


## On Ava's shoulder he is part of her: no health bar or status rings of his own.
func _draw_statuses() -> void:
	if mounted_id == 0:
		super._draw_statuses()


## Sprite placement: on her shoulder (smaller) or hovering a little above the ground.
func _body_offset() -> Vector2:
	if sprite == null:
		return super._body_offset()
	return super._body_offset() + _shoulder_offset() + (Vector2(0, -6.0) if mounted_id == 0 else Vector2.ZERO)


func _squash_scale() -> Vector2:
	return super._squash_scale() * (0.6 if mounted_id != 0 and sprite != null else 1.0)


## Withering outside the leash: he fades to a sickly green.
func _tint() -> Color:
	var c := super._tint()
	return c.lerp(Color(0.55, 0.65, 0.35), clampf(outside_t / 3.0, 0.0, 1.0) * 0.8) if outside_t > 0.0 else c


func _draw_extra() -> void:
	if sprite != null and outside_t > 0.0 and not dead:
		draw_arc(_body_offset(), radius * 1.4, -PI / 2, -PI / 2 + TAU * clampf(outside_t / 3.0, 0.0, 1.0), 24, Color(1, 0.3, 0.3, 0.9), 2.0, true)


func _draw_overlay(n: Node2D) -> void:
	if mounted_id == 0:
		super._draw_overlay(n)
