class_name LillyZombie
extends Summon
## One of Lilly's zombies (characters/lilly, passive "Veiled Necromancer"; see LillyKit). Every unit that
## rises becomes the same kind of zombie. It has no timer. Its stats come from the owner's
## "rules.necromancer.zombie" block (expressions see the owner as the caster, so `level`, `ap`, `bonus_ad`,
## `bonus_hp` are hers) and follow her as she grows.
## Behaviour: stays near her; fights what she fights or what comes close; a target is chased until it
## dies unless that takes the zombie more than `leash` from her. Enemies hunted by her E override all of
## that (no leash, champions first, split evenly, faster toward them). Recalls with her.
## Its attacks count as her ability hits (damage source = her, flagged as an ability), apply her item
## on-hit effects at `onhit_scale` strength and may mark the enemy for her passive.

var cfg := {}
var hunting := false            # replicated: chasing a hunted enemy (red eyes)
var _stat_t := 0.0
var _hunt_on := false
var _slot := 0


## Which of the zombie looks (0-2) a zombie wears: the same on every peer, from its net id.
static func variant_of(id: int) -> int:
	return absi(id * 7 + 3) % 3


func setup(d: Dictionary) -> void:
	super.setup(d)
	stock_death_fx = false
	_slot = randi() % 8
	follow_recall = true
	separate = true
	gold_value = 1.0
	xp_value = 0.0
	base_stats.vision = 500.0
	base_stats.attack_range = 90.0
	attack_def.hit_vfx = "none"   # LillyFx draws the zombie rake (the stock claw starburst hid the target)
	sprite_info = Content.summon_sprite(char_id, "zombie_" + ["husk", "ghoul", "brute"][variant_of(net_id)])


func init_server(owner, duration: float, e: Dictionary, ctx: Dictionary) -> void:
	super.init_server(owner, duration, e, ctx)
	attack_def.on_hit = []
	cfg = LillyKit.rules(owner).get("necromancer", {}).get("zombie", {})
	gold_value = Effects.num(cfg.get("gold"), ctx, 1.0)
	_refresh_stats()
	recompute_stats()
	hp = stats.max_hp
	attack_cd = randf() * 0.35   # zombies risen together don't strike on the same frame


func _ctx(t = null) -> Dictionary:
	var o = owner_unit
	return {"caster": o, "target": t if t != null else self, "team": team, "rank": o.level if o is Champion else 1,
		"src_slot": "passive", "ability": "Zombie", "char": char_id, "color": color, "origin": global_position, "pos": global_position}


## Her current level and stats: living zombies grow with her.
func _refresh_stats() -> void:
	var o = owner_unit
	if not is_instance_valid(o):
		return
	var c := _ctx()
	base_stats.max_hp = Effects.num(cfg.get("max_hp", "80 + 20 * level + 0.08 * bonus_hp + 0.25 * ap"), c, 100.0)
	base_stats.attack_damage = Effects.num(cfg.get("attack_damage", "5 + 1.5 * level + 0.1 * bonus_ad + 0.04 * ap"), c, 6.5)
	base_stats.attack_speed = Effects.num(cfg.get("attack_speed", 0.6), c, 0.6)
	base_stats.bonus_attack_speed = maxf(float(o.stats.get("bonus_attack_speed", 0.0)), 0.0) if bool(cfg.get("owner_attack_speed", true)) else 0.0
	base_stats.armor = Effects.num(cfg.get("armor", "5 + 2 * level"), c, 7.0)
	base_stats.magic_resist = Effects.num(cfg.get("magic_resist", "5 + 2 * level"), c, 7.0)
	base_stats.move_speed = Effects.num(cfg.get("move_speed", "300 + 5 * level"), c, 305.0)
	# Toward hunted enemies: + hunt_speed of its speed, on top of the soft cap (slows still apply).
	base_stats["move_speed_uncapped"] = base_stats.move_speed * Effects.num(cfg.get("hunt_speed", 0.25), c, 0.25) if _hunt_on else 0.0
	stats_dirty = true


func _think(delta: float) -> void:
	var o = owner_unit
	if not is_instance_valid(o):
		die(null)
		return
	_stat_t -= delta
	think_t -= delta
	if think_t > 0.0 and not (is_instance_valid(attack_target) and attack_target.dead):
		if _stat_t <= 0.0:
			_stat_t = 0.25
			_refresh_stats()
		return
	think_t = 0.2
	var alive: bool = not o.dead
	var leash: float = Effects.num(cfg.get("leash"), {}, 1500.0)
	# E: hunted enemies first, wherever she is.
	var ht := LillyKit.hunt_target(self)
	hunting = ht != null
	anim_set = "hunt" if hunting else ""   # run@hunt (red-orange eyes baked in), synced with the anim code
	if hunting:
		attack_target = ht
		move_goal = null
	else:
		if attack_target != null and (not valid_target(attack_target) or not alive
				or global_position.distance_to(o.global_position) > leash
				or (attack_target is Monster and attack_target != o.attack_target and attack_target.attack_target == null)):
			attack_target = null
		if attack_target == null and alive:
			attack_target = _pick(o)
		move_goal = null
		if attack_target == null:
			var stay: float = Effects.num(cfg.get("stay"), {}, 260.0)
			if alive and global_position.distance_to(o.global_position) > stay:
				move_goal = o.global_position + Vector2.from_angle(_slot * TAU / 8.0) * 110.0
	var hunt_now: bool = hunting
	if hunt_now != _hunt_on:
		_hunt_on = hunt_now
		_stat_t = 0.0
	if _stat_t <= 0.0:
		_stat_t = 0.25
		_refresh_stats()


## What it fights: her basic-attack target if it is close, else the nearest enemy close to it and to her
## (no structures, no monsters that aren't already fighting).
func _pick(o: Unit) -> Unit:
	var aggro: float = Effects.num(cfg.get("aggro_range"), {}, 600.0)
	var reach: float = Effects.num(cfg.get("reach"), {}, 900.0)
	var ot = o.attack_target
	if is_instance_valid(ot) and ot is Unit and not ot.dead and ot.team != team and valid_target(ot) \
			and global_position.distance_to(ot.global_position) < aggro + 300.0:
		if not ot.is_structure or not ot.is_protected():
			return ot
	var best: Unit = null
	var bd := aggro
	for u in world.units:
		if u.team == team or u.dead or not u.targetable() or u.is_structure or u.is_ward:
			continue
		if u is Monster and (u.passive or u.attack_target == null):
			continue
		if not world.can_see(u, team):
			continue
		if u.global_position.distance_to(o.global_position) > reach:
			continue
		var d: float = u.global_position.distance_to(global_position) - u.radius - (150.0 if u.is_champion else 0.0)
		if d < bd:
			bd = d
			best = u
	return best


## Its hits are her ability hits: she is the damage source (her items, runes and kill credit), with an
## "ability" flag, and "by" names the zombie (towers aggro on the zombie, not on her).
func land_attack(t, dmg: float, crit := false, a = null, _pierce := false, _shot_dir := Vector2.ZERO) -> void:
	if not is_instance_valid(t) or t.dead:
		return
	var o = owner_unit
	var src: Unit = o if is_instance_valid(o) and o is Champion else self
	var dir: Vector2 = t.global_position - global_position
	var ad: Dictionary = a if a is Dictionary else attack_def
	t.take_damage(dmg, src, "physical", {"vfx": attack_hit_style(ad), "col": ad.color, "dir": dir.angle(), "ability": "zombie",
		"spell": true, "by": self})
	if src is Champion and not src.dead and is_instance_valid(t):
		_onhits(src, t)
		var chance: float = Effects.num(cfg.get("mark_chance", "min(0.25 + 0.05 * (level - 1), 1.0)"), _ctx(t), 0.25)
		if not t.dead and randf() < chance:
			var nm: Dictionary = LillyKit.rules(src).get("necromancer", {})
			var mt: float = Effects.num(nm.get("mark_time"), {}, 6.0)
			Effects.run([{"type": "mark", "id": str(nm.get("mark", "lilly_mark")), "duration": mt,
				"max_stacks": 1}], {"caster": src, "team": src.team, "target": t, "src_slot": "passive", "ability": "Veiled Necromancer"})
			world.fx("lilly", {"k": "mark", "p": t.global_position, "u": t.net_id, "c": src.net_id, "dur": mt, "z": net_id, "always": true})


## Her item on-hit effects (the "attack" triggers of her items), at `onhit_scale` strength: damage, heals,
## shields and damage over time are multiplied by it. Buff charges like "your next attack" aren't used up.
func _onhits(o: Champion, t: Unit) -> void:
	var scale: float = Effects.num(cfg.get("onhit_scale"), {}, 0.2)
	var list = o.trig_by_event.get("attack")
	if not (list is Array) or scale <= 0.0:
		return
	for r in list:
		if str(r.src) == "passive" or t.dead:
			continue
		o.trigger("attack", t, null, {"crit_hit": false, "onhit": true, "rank_mult": scale, "zombie": true}, str(r.key))


func _on_death() -> void:
	world.fx("lilly", {"k": "crumble", "p": global_position, "r": radius, "z": net_id, "var": variant_of(net_id),
		"face": facing, "always": true})
	super._on_death()


func on_owner_recalled() -> void:
	attack_target = null
	move_goal = null


# ---------------------------------------------------------------- network ---

func net_state() -> PackedFloat32Array:
	var s: PackedFloat32Array = super.net_state()
	s.append(1.0 if hunting else 0.0)
	return s


func apply_net_state(s: PackedFloat32Array) -> void:
	super.apply_net_state(s)
	if s.size() >= NET_BASE + 1:
		hunting = s[NET_BASE] > 0.5


# ---------------------------------------------------------------- drawing ---

## A hunched, pale-green body with its arms reaching forward; red eyes while it hunts.
func _draw_body() -> void:
	var c: Color = color.lerp(Color.WHITE, 0.6) if flash > 0.0 else color
	var r: float = radius
	var f: float = -1.0 if facing < 0 else 1.0
	var sway: float = sin(life * 5.0 + _slot) * 2.0
	# legs
	draw_line(Vector2(-r * 0.3, r * 0.4), Vector2(-r * 0.4 + sway, r * 1.1), c.darkened(0.45), 3.0)
	draw_line(Vector2(r * 0.3, r * 0.4), Vector2(r * 0.35 - sway, r * 1.1), c.darkened(0.45), 3.0)
	# torso (rags)
	draw_colored_polygon(PackedVector2Array([Vector2(-r * 0.6, -r * 0.5), Vector2(r * 0.6, -r * 0.6), Vector2(r * 0.7, r * 0.6),
		Vector2(r * 0.2, r * 0.45), Vector2(-r * 0.1, r * 0.7), Vector2(-r * 0.7, r * 0.5)]), Color(0.32, 0.22, 0.38))
	# arms reaching forward
	draw_line(Vector2(f * r * 0.3, -r * 0.35), Vector2(f * r * 1.35, -r * 0.45 + sway), c.darkened(0.15), 3.5)
	draw_line(Vector2(f * r * 0.1, -r * 0.1), Vector2(f * r * 1.25, -r * 0.15 - sway), c.darkened(0.25), 3.5)
	# head
	var hp_ := Vector2(f * r * 0.15, -r * 0.95)
	draw_circle(hp_, r * 0.48, c)
	draw_circle(hp_ + Vector2(-f * r * 0.1, r * 0.22), r * 0.16, c.darkened(0.5))
	var eye := Color(1.0, 0.15, 0.1) if hunting else Color(0.75, 1.0, 0.6)
	draw_circle(hp_ + Vector2(f * r * 0.12, -r * 0.08), r * 0.1, eye)
	draw_circle(hp_ + Vector2(f * r * 0.32, -r * 0.08), r * 0.1, eye)
	draw_arc(Vector2.ZERO, r * 1.05, 0, TAU, 20, Color(team_color(), 0.6), 1.5, true)


func bar_width() -> float:
	return 30.0
