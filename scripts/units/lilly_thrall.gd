class_name LillyThrall
extends Summon
## Lilly's controlled zombie (characters/lilly, R "Reanimate"; see LillyKit): a champion or epic monster that
## died with her R mark. It keeps the stats its body had at death (level, items, no buffs), starts at full
## health, lasts `lifetime` seconds and fights for her. She orders it with R's recast ("lilly_order": attack
## a unit or walk to a spot). Without an order it fights enemies near it and otherwise follows her.
## A champion's body casts one of its learned abilities at random every few seconds while it fights. Only
## abilities whose effects all work without a champion behind them are used (see SAFE).

const SAFE := ["damage", "heal", "shield", "stun", "root", "silence", "slow", "dot", "hot", "buff", "mark", "remove",
	"cleanse", "knockback", "pull", "projectile", "area", "beam", "zone", "trap", "delay", "repeat", "random", "text",
	"sound", "vfx", "reveal", "grievous", "taunt", "disarm", "invulnerable", "untargetable", "spellshield",
	"shield_break", "stasis", "stealth"]

var victim_name := ""
var champ_body := false
var abilities := {}             # host: slot -> ability (only usable ones), from the body's character
var ab_ranks := {}
var order_unit = null
var order_pos := Vector2.INF
var cast_t := 2.0
var cfg := {}


func setup(d: Dictionary) -> void:
	super.setup(d)
	stock_death_fx = false
	champ_body = bool(d.get("champ", false))
	base_radius = float(d.get("radius", base_radius))
	follow_recall = false
	gold_value = 0.0
	xp_value = 0.0
	separate = true
	if champ_body:
		var def = Game.characters.get(char_id)
		if def is Dictionary and def.get("sprite") != null:
			sprite_info = def.sprite
		tex = null


func init_server(owner, duration: float, e: Dictionary, ctx: Dictionary) -> void:
	super.init_server(owner, duration, e, ctx)
	cfg = LillyKit.rules(owner).get("thrall", {})


## Copies the body: its stats without buffs (base + level + items), its basic attack and its abilities.
func copy_from(v: Unit) -> void:
	victim_name = v.display_name
	var st: Dictionary = v.base_stats.duplicate()
	if v is Champion:
		var mult := {}
		v._extra_stats(st, mult)
		for k in mult:
			st[k] = float(st.get(k, 0.0)) * float(mult[k])
		for slot in Champion.SLOTS:
			var ab = v.def.get("abilities", {}).get(slot)
			if ab is Dictionary and int(v.ranks.get(slot, 0)) > 0 and _usable(ab):
				abilities[slot] = ab
				ab_ranks[slot] = int(v.ranks.get(slot, 1))
	base_stats = st
	base_stats.vision = maxf(float(st.get("vision", 1000.0)), 800.0)
	base_stats.hp_regen = 0.0
	var a = v.own_attack if v.own_attack != null else v.attack_def
	attack_def = a.duplicate()
	attack_def.on_hit = []
	recompute_stats()
	hp = stats.max_hp
	mana = stats.max_mana
	cast_t = randf_range(1.0, 2.5)
	if Game.debug_log:
		print("[kit] controlled zombie copies %s: hp %.0f ad %.1f ap %.1f armor %.1f mr %.1f ms %.0f range %.0f abilities %s" % [victim_name,
			stats.max_hp, stats.attack_damage, stats.ability_power, stats.armor, stats.magic_resist, stats.move_speed, stats.attack_range,
			str(abilities.keys())])


static func _usable(ab: Dictionary) -> bool:
	if str(ab.get("targeting", "")) == "ally" or (ab.get("effects", []) as Array).is_empty():
		return false
	return _safe(ab.get("effects", []))


static func _safe(list) -> bool:
	if list is Dictionary:
		list = [list]
	if not (list is Array):
		return true
	for e in list:
		if not (e is Dictionary):
			continue
		if not str(e.get("type", "")) in SAFE:
			return false
		for k in Content.NESTED_KEYS:
			if e.has(k) and not _safe(e[k]):
				return false
	return true


func give_order(u, at: Vector2) -> void:
	order_unit = u
	order_pos = Vector2.INF if u != null else at
	attack_target = u
	move_goal = null if u != null else at


func _think(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		world.fx("lilly", {"k": "crumble", "p": global_position, "r": radius * 1.5})
		die(null)
		return
	var o = owner_unit
	if not is_instance_valid(o):
		die(null)
		return
	cast_t -= delta
	think_t -= delta
	if think_t <= 0.0:
		think_t = 0.2
		if order_unit != null and not (is_instance_valid(order_unit) and valid_target(order_unit)):
			order_unit = null
		if order_unit != null:
			attack_target = order_unit
		elif order_pos.is_finite():
			attack_target = null
			move_goal = order_pos
			if global_position.distance_to(order_pos) < 40.0:
				order_pos = Vector2.INF
				move_goal = null
		else:
			if attack_target != null and not valid_target(attack_target):
				attack_target = null
			if attack_target == null:
				attack_target = world.nearest_enemy(global_position, team, maxf(stats.attack_range + 250.0, 550.0), false, false, false)
			move_goal = null
			if attack_target == null and not o.dead and global_position.distance_to(o.global_position) > 300.0:
				move_goal = o.global_position + Vector2(randf_range(-80, 80), randf_range(-80, 80))
	if cast_t <= 0.0 and is_instance_valid(attack_target) and not attack_target.dead and not abilities.is_empty() and can_cast():
		var every = cfg.get("cast_every", [3.0, 6.0])
		cast_t = randf_range(float(every[0]), float(every[1])) if every is Array and every.size() > 1 else 4.0
		_cast_random(attack_target)


## Casts one of the body's abilities, picked at random, at its target.
func _cast_random(t: Unit) -> void:
	var slots: Array = abilities.keys()
	var slot: String = slots[randi() % slots.size()]
	var ab: Dictionary = abilities[slot]
	var rng: float = Effects.num(ab.get("range", 700.0), {"caster": self, "rank": ab_ranks[slot]}, 700.0)
	var targeting := str(ab.get("targeting", "direction"))
	if targeting != "self" and global_position.distance_to(t.global_position) > rng + 50.0:
		return
	var to: Vector2 = t.global_position - global_position
	var dir: Vector2 = to.normalized() if to.length() > 1.0 else Vector2(facing, 0)
	var ctx := {"caster": self, "team": team, "ability": str(ab.get("name", slot)), "char": char_id, "color": color,
		"origin": global_position, "target": self, "i": 0, "rank": int(ab_ranks[slot]), "src_slot": slot, "tid": t.net_id,
		"range": rng, "dir": dir, "pos": global_position}
	match targeting:
		"self":
			pass
		"unit":
			ctx.target = t
			ctx.pos = t.global_position
			ctx.targeted = true
		_:
			ctx.pos = global_position + dir * minf(to.length(), rng)
	face(t.global_position)
	world.fx("cast", {"p": global_position, "c": color, "v": net_id, "d": dir.angle(), "s": slot})
	world.fx("lilly", {"k": "thrall_cast", "p": global_position, "r": radius})
	if Game.debug_log:
		print("[kit] t=%.2f controlled zombie %s casts %s (%s)" % [world.time, victim_name, slot, str(ab.get("name", slot))])
	Effects.run(ab.get("effects", []), ctx)


func _on_death() -> void:
	super._on_death()


# ---------------------------------------------------------------- drawing ---

## A champion body keeps its sprite (tinted like a corpse); otherwise a dark body. Both get a purple aura.
func _tint() -> Color:
	return super._tint() * Color(0.75, 1.0, 0.8)


func _process(delta: float) -> void:
	super._process(delta)
	if sprite != null:
		sprite.modulate = Color(0.62, 0.85, 0.66, 1.0)


func _draw_ground() -> void:
	super._draw_ground()
	var pulse: float = 0.5 + 0.5 * sin(life * 4.0)
	draw_set_transform(Vector2(0, radius * 0.75), 0.0, Vector2(1.0, 0.45))
	draw_arc(Vector2.ZERO, radius * 1.45, 0, TAU, 40, Color(0.7, 0.35, 1.0, 0.4 + 0.3 * pulse), 4.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_body() -> void:
	var c: Color = color.lerp(Color.WHITE, 0.6) if flash > 0.0 else color
	draw_circle(Vector2.ZERO, radius, Color(0.18, 0.12, 0.22))
	draw_circle(Vector2(0, -radius * 0.1), radius * 0.86, c.darkened(0.2))
	draw_circle(Vector2(-radius * 0.28, -radius * 0.3), radius * 0.12, Color(0.75, 1.0, 0.6))
	draw_circle(Vector2(radius * 0.28, -radius * 0.3), radius * 0.12, Color(0.75, 1.0, 0.6))


func _draw_overlay(n: Node2D) -> void:
	super._draw_overlay(n)
	if dead:
		return
	var font := ThemeDB.fallback_font
	var top := bar_top()
	n.draw_string_outline(font, Vector2(-90, top - 6), display_name, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, 4, Color(0, 0, 0, 0.85))
	n.draw_string(font, Vector2(-90, top - 6), display_name, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color(0.8, 0.6, 1.0))


func bar_width() -> float:
	return 60.0
