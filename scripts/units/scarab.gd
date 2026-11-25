class_name Scarab
extends Summon
## One of Ava's scarabs (characters/ava, R). Uncontrolled: picks an enemy inside the leash around
## Ava, flies to it, sticks to it for 1s, lets go dealing damage, flies back to Ava and sticks to
## her for 1s, healing her as it arrives if it damaged an enemy. While stuck to something it can't
## be harmed. Numbers come from the character's "rules.scarab" block (expressions see Ava as the
## caster, her R rank as `rank` and the victim as the target).

const ROLLS := [0.5, 1.0, 1.5]
const ROLL_VFX := ["spark", "burst", "star"]

var cfg := {}
var state := "perch"           # perch (on Ava, waiting) | follow (Ava is low) | go (to target) | on (stuck to target) | home (back to Ava)
var target = null
var carry := 0.0               # heal multiplier it carries back to Ava (0 = nothing)
var state_t := 0.0
var outside_t := 0.0
var owner_id := 0
var leash := 545.0
var slot_i := 0
var att_id := 0                # replicated: unit it is stuck to
var att_frac := 0.0            # replicated: progress of the 1s while stuck
var sneaky := false            # replicated: going for a stealthed enemy (hidden from Ava's team too)
var _stat_t := 0.0


func setup(d: Dictionary) -> void:
	super.setup(d)
	owner_id = int(d.get("owner", 0))
	leash = float(d.get("leash", 545.0))
	separate = false
	base_stats.attack_damage = 0.0
	base_stats.vision = 150.0
	gold_value = 3.0
	follow_recall = true       # Ava's finished recall takes it to the fountain too
	slot_i = randi() % 6
	sprite_info = Content.summon_sprite(char_id, "scarab")
	hooks["sprite_form"] = func(_u: Unit) -> String: return "cling" if att_id != 0 else ""


func _ready() -> void:
	super._ready()
	collision_mask = 0         # flies


func init_server(owner, duration: float, e: Dictionary, ctx: Dictionary) -> void:
	super.init_server(owner, duration, e, ctx)
	cfg = AvaKit.rules(owner).get("scarab", {})
	gold_value = Effects.num(cfg.get("gold"), ctx, 3.0)
	area_damage_taken = Effects.num(cfg.get("area_damage_taken"), ctx, 0.5)
	_refresh_stats()
	recompute_stats()
	hp = stats.max_hp
	state_t = 1.0              # free to pick a target right away
	if AvaKit.is_low(owner):
		state = "follow"
	else:
		_stick(owner)
		state = "perch"


func _ctx(t = null) -> Dictionary:
	var o = owner_unit
	var r := 1
	if o is Champion:
		r = maxi(int(o.ranks.get("r", 1)), 1)
	return {"caster": o, "target": t if t != null else self, "team": team, "rank": r, "src_slot": "r", "ability": display_name,
		"char": char_id, "color": color, "origin": global_position, "pos": global_position}


## Ava's current level, R rank and stats: living scarabs get stronger as she does.
func _refresh_stats() -> void:
	if not is_instance_valid(owner_unit):
		return
	var ctx: Dictionary = _ctx()
	base_stats.max_hp = Effects.num(cfg.get("max_hp", "160 + 190.0 / 12.0 * max(level - 6.0, 0.0) + [0, 100, 250][rank - 1] + 0.2 * bonus_hp"), ctx, 160.0)
	base_stats.armor = Effects.num(cfg.get("armor", "0.5 * armor"), ctx, 0.0)
	base_stats.magic_resist = Effects.num(cfg.get("magic_resist", "0.5 * mr"), ctx, 0.0)
	# Its speed skips the engine's soft cap above 415 (slows still apply): 610 really is 610.
	base_stats.move_speed = 0.0
	base_stats["move_speed_uncapped"] = Effects.num(cfg.get("move_speed", "610 + 0.2 * ap"), ctx, 610.0)
	# A scarab stuck to an enemy doesn't reveal it.
	base_stats.vision = 0.0 if state == "on" else Effects.num(cfg.get("vision", 150.0), ctx, 150.0)
	stats_dirty = true


func _think(delta: float) -> void:
	var o = owner_unit
	if not is_instance_valid(o) or o.dead:
		die(null)
		return
	_stat_t -= delta
	if _stat_t <= 0.0:
		_stat_t = 0.25
		_refresh_stats()
	state_t += delta
	var low: bool = AvaKit.is_low(o)
	# Leash (not while stuck to a target): outside the circle it flies back; 3s outside and it dies.
	if state != "on" and state != "perch" and global_position.distance_to(o.global_position) > leash:
		outside_t += delta
		if outside_t >= Effects.num(cfg.get("wither_time"), {}, 3.0):
			_wither()
			return
		if state == "go":
			target = null
			_set_state("home")
	else:
		outside_t = 0.0
	match state:
		"perch":
			global_position = _perch_pos(o)
			if low:
				_unstick()
				_set_state("follow")
			elif state_t >= Effects.num(cfg.get("stick_time"), {}, 1.0):
				_go(_pick(o.global_position))
		"follow":
			if not low:
				_set_state("home")
			else:
				_go(_pick(o.global_position))
		"go":
			if not _alive(target):
				_go(_pick(global_position), true)          # its target died: judged from its own position
			elif target.global_position.distance_to(o.global_position) > leash:
				_go(_pick(o.global_position), true)        # left the range before it attached: give up
			elif global_position.distance_to(target.global_position) <= radius + target.radius + 4.0:
				_stick(target)
				_set_state("on")
		"on":
			if not _alive(target):
				_unstick()
				_go(_pick(global_position), true)
			else:
				global_position = target.global_position + Vector2(0, -target.radius * 0.6)
				att_frac = clampf(state_t / Effects.num(cfg.get("stick_time"), {}, 1.0), 0.0, 1.0)
				if att_frac >= 1.0:
					_let_go()
		"home":
			if global_position.distance_to(o.global_position) <= radius + o.radius + 6.0:
				_arrive_home(low)


func _act(delta: float) -> void:
	velocity = Vector2.ZERO
	if att_id != 0 or not can_move():
		return
	var o = owner_unit
	var to: Vector2 = global_position
	match state:
		"go":
			if _alive(target):
				to = target.global_position
		"home":
			to = o.global_position
		"follow":
			to = o.global_position + Vector2(-o.facing * (o.radius + 30.0 + slot_i * 9.0), -10.0)
	var d: Vector2 = to - global_position
	if d.length() < 2.0:
		return
	var spd: float = stats.move_speed
	velocity = d / delta if d.length() < spd * delta else d.normalized() * spd
	face(to)


func _alive(u) -> bool:
	return is_instance_valid(u) and u is Unit and not u.dead


func _set_state(s: String) -> void:
	state = s
	state_t = 0.0


## Off to a target, or (none) back to Ava / following her.
func _go(t, keep_carry := false) -> void:
	if t == null:
		if state == "perch":
			return
		var o = owner_unit
		if state == "go" or state == "on" or (carry > 0.0 and keep_carry):
			_set_state("home")
		elif AvaKit.is_low(o):
			_set_state("follow")
		else:
			_set_state("home")
		target = null
		return
	_unstick()
	target = t
	sneaky = t.flags & Unit.F_STEALTH != 0
	if sneaky:
		add_status({"type": "stealth", "time": 1.0e9, "id": "scarab_sneak"}, self, "scarab_sneak")
	_set_state("go")


## Champions first, then minions, then epic monsters, other monsters, and anything else (summons).
## Monsters only while they are in combat. Inside the leash around Ava, at most 3 scarabs per
## target, spread evenly, closest to `from` first among equals.
func _pick(from: Vector2) -> Unit:
	var o = owner_unit
	var tiers: Array = [[], [], [], [], []]
	for u in world.units:
		if u.team == team or u.dead or u.is_structure or u.is_ward or u.flags & (Unit.F_STASIS | Unit.F_UNTARGETABLE):
			continue
		if u.global_position.distance_to(o.global_position) > leash:
			continue
		var tier: int = 4
		if u.is_champion:
			tier = 0
		elif u is Minion:
			tier = 1
		elif u is Monster:
			if u.passive or u.resetting or u.attack_target == null:
				continue   # never monsters that aren't fighting
			tier = 2 if u.epic else 3
		tiers[tier].append(u)
	var cap: int = int(Effects.num(cfg.get("max_per_target"), {}, 3.0))
	for tier in tiers:
		var best: Unit = null
		var best_n: int = cap
		var best_d: float = INF
		for u in tier:
			var n: int = _claims(u)
			if n >= cap:
				continue
			var d: float = u.global_position.distance_to(from)
			if n < best_n or (n == best_n and d < best_d):
				best = u
				best_n = n
				best_d = d
		if best != null:
			return best
	return null


func _claims(u: Unit) -> int:
	var n := 0
	for s in AvaKit.scarabs_of(owner_unit):
		if s != self and s.target == u and (s.state == "go" or s.state == "on"):
			n += 1
	return n


## Stuck to something: can't be harmed, back to full HP.
func _stick(u: Unit) -> void:
	att_id = u.net_id
	att_frac = 0.0
	hp = stats.max_hp
	add_status({"type": "untargetable", "time": 1.0e9, "id": "scarab_stuck"}, self, "scarab_stuck_u")
	add_status({"type": "invulnerable", "time": 1.0e9, "id": "scarab_stuck"}, self, "scarab_stuck_i")


func _unstick() -> void:
	if att_id == 0:
		return
	att_id = 0
	att_frac = 0.0
	remove_status_id("scarab_stuck")


func _roll() -> int:
	return randi() % 3


## Lets go of its target: the damage (its own random roll), then back to Ava.
func _let_go() -> void:
	var o: Champion = owner_unit
	var t = target
	var ctx: Dictionary = _ctx(t)
	var k: int = _roll()
	var m: float = ROLLS[k]
	var hit := {"vfx": ROLL_VFX[k], "col": color, "dir": 0.0, "ability": "r", "aoe": false}
	var dealt := 0.0
	var md: float = Effects.num(cfg.get("magic"), ctx, 0.0) * m
	var td: float = Effects.num(cfg.get("true"), ctx, 0.0) * m
	if t is Monster and cfg.has("monster_cap"):
		# Against monsters a scarab's hit (after the roll) is capped.
		var cap_v: float = Effects.num(cfg.get("monster_cap"), ctx, 1.0e9)
		if md + td > cap_v:
			var f: float = cap_v / (md + td)
			md *= f
			td *= f
	if md > 0.0:
		dealt += t.take_damage(md, o, "magic", hit)
	if td > 0.0 and _alive(t):
		var h2: Dictionary = hit.duplicate()
		h2.vfx = "none"
		dealt += t.take_damage(td, o, "true", h2)
	if dealt > 0.0:
		var full: bool = t.is_champion or (t is Monster and t.epic)
		carry = 1.0 if full else Effects.num(cfg.get("minor_heal"), ctx, 0.25)
	_unstick()
	target = null
	_set_state("home")


## Back at Ava: the heal as it arrives, then 1s on her (unless she is low).
func _arrive_home(low: bool) -> void:
	var o: Champion = owner_unit
	if carry > 0.0:
		var ctx: Dictionary = _ctx(o)
		var k: int = _roll()
		o.heal(Effects.num(cfg.get("heal"), ctx, 0.0) * ROLLS[k] * carry, o, true)
		carry = 0.0
	if sneaky:
		sneaky = false
		remove_status_id("scarab_sneak")
	if low:
		_go(_pick(o.global_position))
		if state != "go":
			_set_state("follow")
	else:
		_stick(o)
		_set_state("perch")


func _perch_pos(o: Unit) -> Vector2:
	return o.global_position + Vector2.from_angle(-PI / 2.0 + (slot_i - 2.5) * 0.45) * (o.radius + 20.0)


## Ava's recall finished: it came along, wherever it was. It lets go and sits on her again.
func on_owner_recalled() -> void:
	var o = owner_unit
	_unstick()
	target = null
	outside_t = 0.0
	if sneaky:
		sneaky = false
		remove_status_id("scarab_sneak")
	if AvaKit.is_low(o):
		_set_state("follow")
	else:
		_stick(o)
		_set_state("perch")


func _wither() -> void:
	world.fx("blast", {"pos": global_position, "radius": radius * 3.0, "color": Color(0.35, 0.42, 0.22), "angle": 360.0,
		"dir": Vector2.RIGHT, "vfx": "smoke", "team": team})
	die(null)


func _on_death() -> void:
	_unstick()
	super._on_death()


# ---------------------------------------------------------------- network ---

func net_state() -> PackedFloat32Array:
	var s: PackedFloat32Array = super.net_state()
	s.append_array([att_id, att_frac, carry, 1.0 if sneaky else 0.0, owner_id, outside_t])
	return s


func apply_net_state(s: PackedFloat32Array) -> void:
	super.apply_net_state(s)
	if s.size() >= NET_BASE + 6:
		att_id = int(s[NET_BASE])
		att_frac = s[NET_BASE + 1]
		carry = s[NET_BASE + 2]
		sneaky = s[NET_BASE + 3] > 0.5
		outside_t = s[NET_BASE + 5]


# ---------------------------------------------------------------- drawing ---

func _hidden_for_me() -> bool:
	return sneaky and world != null and world.local_team == team


func _process(delta: float) -> void:
	super._process(delta)
	if sprite != null and _hidden_for_me():
		sprite.visible = false


func _tint() -> Color:
	var c := super._tint()
	return c.lerp(Color(0.55, 0.65, 0.35), clampf(outside_t / 3.0, 0.0, 1.0) * 0.8) if outside_t > 0.0 else c


## With a sprite: the heal glow and the attach ring around it (the sprite draws the beetle).
func _draw_extra() -> void:
	if sprite == null or dead or _hidden_for_me():
		return
	var r: float = radius
	if carry > 0.0:
		var a := 0.55 if carry >= 1.0 else 0.25
		draw_circle(Vector2.ZERO, r * 2.0, Color(0.6, 1.0, 0.5, a * (0.7 + 0.3 * sin(life * 10.0))))
	if att_id != 0:
		draw_arc(Vector2.ZERO, r + 6.0, -PI / 2, -PI / 2 + TAU * att_frac, 20, Color(0.75, 1.0, 0.55, 0.95), 2.0, true)


func _draw_ground() -> void:
	if _hidden_for_me() or att_id != 0:
		return
	super._draw_ground()


func _draw_body() -> void:
	if _hidden_for_me():
		return
	var c: Color = color.lerp(Color.WHITE, 0.6) if flash > 0.0 else color
	if outside_t > 0.0:
		c = c.lerp(Color(0.45, 0.5, 0.3), clampf(outside_t / 3.0, 0.0, 1.0))
	var r: float = radius
	if carry > 0.0:
		# Carrying a heal back to Ava: glows, brighter from a champion.
		var a := 0.55 if carry >= 1.0 else 0.25
		draw_circle(Vector2.ZERO, r * 2.0, Color(0.6, 1.0, 0.5, a * (0.7 + 0.3 * sin(life * 10.0))))
	var leg: float = sin(life * 30.0) * 2.0
	for i in 3:
		var y: float = (i - 1) * r * 0.5
		draw_line(Vector2(-r * 0.4, y), Vector2(-r * 1.1, y + leg), c.darkened(0.5), 1.5)
		draw_line(Vector2(r * 0.4, y), Vector2(r * 1.1, y - leg), c.darkened(0.5), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.8, 1.0))
	draw_circle(Vector2.ZERO, r, c.darkened(0.2))
	draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(0, -r), Vector2(0, r), c.darkened(0.55), 1.5)
	draw_circle(Vector2(0, -r * 0.9), r * 0.4, c.darkened(0.45))
	if att_id != 0:
		draw_arc(Vector2.ZERO, r + 6.0, -PI / 2, -PI / 2 + TAU * att_frac, 20, Color(0.75, 1.0, 0.55, 0.95), 2.0, true)


func _draw_statuses() -> void:
	if att_id == 0 and not _hidden_for_me():
		super._draw_statuses()


## Health bar only while flying (the only time it can be killed).
func _draw_overlay(n: Node2D) -> void:
	if att_id == 0 and not _hidden_for_me():
		super._draw_overlay(n)
