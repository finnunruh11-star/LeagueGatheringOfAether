class_name MinionAttackPreview
extends RefCounted

var champion: Champion
var target: Minion
var health: float
var total := 0.0
var statuses := {}
var counts := {}
var cooldowns := {}
var echoes := []
var echo_order := 0
var echo_time := 0.0
var energy: float
var crit := false
var depth := 0


func _init(c: Champion, t: Minion) -> void:
	champion = c
	target = t
	health = t.hp
	statuses[c] = c.statuses.duplicate(true)
	statuses[t] = t.statuses.duplicate(true)
	counts[c] = c.trigger_counts.duplicate()
	cooldowns[c] = c.trigger_cds.duplicate()
	crit = c.stats.crit_chance >= 1.0
	energy = c.energy


func damage() -> float:
	if target.dead or target.flags & (Unit.F_INVULN | Unit.F_STASIS) \
			or target.has_status("invulnerable") or target.has_status("stasis"):
		return 0.0
	var attack := champion.attack_def
	if champion.hooks.has("attack_preview"):
		var override: Dictionary = champion.hooks.attack_preview.call(champion, target)
		if not override.is_empty():
			attack = attack.duplicate()
			attack.merge(override, true)
	var ctx := _context(champion.attack_ctx(target, attack))
	var amount := champion.attack_damage_against(target)
	if attack.has("damage"):
		amount = _number(attack.damage, ctx, amount)
	amount *= float(attack.get("damage_mult", 1.0))
	if crit:
		amount *= champion.stats.crit_damage
	_event("attack_launch")
	if attack.has("preview_burst"):
		var burst: Dictionary = attack.preview_burst
		for index in int(burst.shots):
			var time := float(burst.time) * index / maxi(int(burst.shots) - 1, 1)
			_queue_echo({"time": time, "burst": burst, "first": index == 0})
	else:
		var execute := TreelineItems.execute_damage(champion, target) if champion.world.treeline != null else 0.0
		_hit(execute if execute > 0.0 else amount, "true" if execute > 0.0 else champion.attack_damage_type(target, attack),
			{"attack": true, "crit": crit})
		_effects(attack.get("on_hit", []), _context(champion.attack_ctx(target, attack)))
		_energize(6.0)
		_event("attack")
		if champion.sion != null and champion.sion.form == SionKit.ZOMBIE and health > 0.0:
			_hit(minf(target.stats.max_hp * 0.1, 75.0), "physical", {"proc": true})
	while not echoes.is_empty() and health > 0.0:
		echoes.sort_custom(func(a, b): return a.time < b.time or (a.time == b.time and a.order < b.order))
		var echo: Dictionary = echoes.pop_front()
		echo_time = echo.time
		if echo.has("burst"):
			_hit(echo.burst.damage.physical, "physical", {"attack": echo.first, "onhit": true, "crit": crit, "ability": "attack"})
			_hit(echo.burst.damage.magic, "magic", {"proc": true})
			_energize(6.0 * float(echo.burst.onhit), float(echo.burst.onhit))
			_event("attack", {"rank_mult": float(echo.burst.onhit)})
		else:
			_effects(echo.effects, echo.ctx)
	return total


func _queue_echo(echo: Dictionary) -> void:
	echo.order = echo_order
	echo_order += 1
	echoes.append(echo)


func _energize(amount: float, scale := 1.0) -> void:
	energy = minf(energy + amount, 100.0)
	if energy >= 100.0 and champion.trig_by_event.has("energized"):
		energy = 0.0
		_event("energized", {"rank_mult": scale})
		if champion.has_item("fulmination") and champion.prismatic_state.get("fulmination", {}).get("previous", 0) != target.net_id:
			energy = 100.0


func _context(ctx: Dictionary) -> Dictionary:
	ctx["_preview_statuses"] = statuses
	ctx["_preview_hp"] = maxf(health, 0.0)
	ctx.crit_hit = crit
	if not ctx.has("onhit"):
		ctx.onhit = true
	return ctx


func _number(value, ctx: Dictionary, fallback := 0.0) -> float:
	if value is String and ("randf" in value or "randi" in value):
		return 0.0
	ctx["_preview_hp"] = maxf(health, 0.0)
	return Effects.num(value, ctx, fallback)


func _event(event: String, extra := {}, exclude := "", source: Champion = null) -> void:
	if health <= 0.0 or depth > 3:
		return
	var actor := source if source != null else champion
	if not counts.has(actor):
		counts[actor] = actor.trigger_counts.duplicate()
		cooldowns[actor] = actor.trigger_cds.duplicate()
		if not statuses.has(actor):
			statuses[actor] = actor.statuses.duplicate(true)
	var actor_counts: Dictionary = counts[actor]
	var actor_cds: Dictionary = cooldowns[actor]
	depth += 1
	if event == "attack":
		for id in actor.prismatic_owned:
			var hit := PrismaticItems.attack_hit_damage(actor, id)
			if not hit.is_empty():
				_hit(hit.amount, hit.dtype, {"proc": true, "ability": "item", "item": id, "source": actor})
	if event == "energized" and actor.has_item("fulmination"):
		_hit(PrismaticItems.fulmination_damage(health, false), "magic",
			{"proc": true, "ability": "item", "item": "fulmination", "source": actor})
	for record in actor.trig_by_event.get(event, []):
		var tr: Dictionary = record.tr
		if record.key == exclude or float(actor_cds.get(record.key, 0.0)) > 0.0:
			continue
		if extra.get("exclude_unique", "") != "" and tr.get("unique") == extra.exclude_unique:
			continue
		if bool(extra.get("is_proc", false)) and event in Champion.PROC_GUARDED and not tr.get("procs", false):
			continue
		var ctx := _context({"caster": actor, "target": target, "team": actor.team,
			"origin": actor.global_position, "pos": target.global_position,
			"dir": (target.global_position - actor.global_position).normalized(),
			"rank": actor.level, "range": 600.0, "i": int(actor_counts.get(record.key, 0)), "proc": true,
			"item": record.src if record.src != "passive" else "", "item_slot": record.slot,
			"src_slot": "item" if record.src != "passive" else "passive", "trigger_key": record.key})
		ctx.merge(extra, true)
		if extra.get("dmg_info") is Dictionary:
			ctx.dmg = float(extra.dmg_info.amount)
		if not _eligible(tr, ctx):
			continue
		if tr.has("every"):
			actor_counts[record.key] = int(actor_counts.get(record.key, 0)) + 1
			ctx.i = actor_counts[record.key]
			if int(ctx.i) % maxi(int(_number(tr.every, ctx, 1.0)), 1) != 0:
				continue
		actor_cds[record.key] = _number(tr.get("cooldown"), ctx)
		_effects(tr.get("effects", []), ctx)
	for s: Dictionary in statuses[actor].duplicate():
		var giver = s.get("source")
		if not is_instance_valid(giver):
			continue
		for index in s.get("triggers", []).size():
			var tr: Dictionary = s.triggers[index]
			if tr.get("on", "") != event:
				continue
			if giver.dead and giver != actor and not tr.get("while_dead", false):
				continue
			var key := Champion.status_trigger_key(s, index)
			if float(actor_cds.get(key, 0.0)) > 0.0:
				continue
			if bool(extra.get("is_proc", false)) and event in Champion.PROC_GUARDED and not tr.get("procs", false):
				continue
			var ctx := _context({"caster": giver, "target": target, "team": giver.team,
				"holder": actor, "origin": actor.global_position, "pos": target.global_position, "range": 600.0,
				"dir": (target.global_position - actor.global_position).normalized(),
				"rank": giver.get_level(), "i": int(s.get("fired", 0)), "proc": true,
				"src_slot": "item" if s.has("item") else "passive", "item": s.get("item", "")})
			ctx.merge(extra, true)
			if extra.get("dmg_info") is Dictionary:
				ctx.dmg = float(extra.dmg_info.amount)
			if not _eligible(tr, ctx):
				continue
			s.fired = int(s.get("fired", 0)) + 1
			if tr.has("every") and int(s.fired) % maxi(int(_number(tr.every, ctx, 1.0)), 1) != 0:
				continue
			actor_cds[key] = _number(tr.get("cooldown"), ctx)
			_effects(tr.get("effects", []), ctx)
			if tr.get("consume", false) or (tr.has("charges") and int(s.fired) >= int(_number(tr.charges, ctx))):
				statuses[actor].erase(s)
				break
	depth -= 1


func _eligible(effect: Dictionary, ctx: Dictionary) -> bool:
	return (not effect.has("chance") or _number(effect.chance, ctx, 1.0) >= 1.0) \
		and (not effect.has("if") or _number(effect["if"], ctx, 1.0) != 0.0)


func _effects(effects: Array, ctx: Dictionary) -> void:
	if int(ctx.get("_depth", 0)) > 16:
		return
	for effect: Dictionary in effects:
		if health <= 0.0 or not _eligible(effect, ctx):
			continue
		var victim = ctx.caster if effect.get("target", "target") == "self" else target
		if effect.get("target") == "holder":
			victim = ctx.get("holder", champion)
		if not statuses.has(victim):
			statuses[victim] = victim.statuses.duplicate(true)
		match str(effect.get("type", "")):
			"damage":
				if victim != target:
					continue
				var amount := _number(effect.get("amount"), ctx, 50.0) * float(ctx.get("rank_mult", 1.0))
				var hit := Effects._hit(effect, ctx, target)
				hit.source = ctx.caster
				if (effect.get("can_crit", false) and ctx.caster.stats.crit_chance >= 1.0) \
						or (effect.has("force_crit") and _number(effect.force_crit, ctx) != 0):
					amount *= ctx.caster.stats.crit_damage
					hit.crit = true
				_hit(amount, Effects.damage_type(effect.get("damage_type"), ctx), hit)
			"mark", "buff":
				var id := str(effect.get("id", ""))
				if id == "":
					continue
				var list: Array = statuses[victim]
				var existing: Dictionary = {}
				var key := Effects._key(effect, ctx)
				for s: Dictionary in list:
					if s.get("key") == key and s.type == effect.type:
						existing = s
						break
				if existing.is_empty():
					existing = {"id": id, "key": key, "type": effect.type, "source": ctx.caster, "stacks": 0}
					list.append(existing)
				existing.stacks = mini(int(existing.get("stacks", 0)) + int(_number(effect.get("stacks"), ctx, 1)),
					int(_number(effect.get("max_stacks"), ctx, 999 if effect.type == "mark" else 1)))
				if effect.has("triggers"):
					existing.triggers = effect.triggers
					existing.trig_sig = str(effect.triggers).hash()
			"remove":
				statuses[victim] = statuses[victim].filter(func(s):
					return s.get("id") != effect.get("id") or (not effect.get("any_source", false) and s.get("source") != ctx.caster))
			"modify_damage":
				if ctx.get("dmg_info") is Dictionary:
					ctx.dmg_info.amount = maxf(float(ctx.dmg_info.amount) * _number(effect.get("mult"), ctx, 1.0)
						+ _number(effect.get("add"), ctx), 0.0)
			"delay":
				# Count attached short echoes, not burns or independent follow-up abilities.
				if _number(effect.get("time"), ctx) <= 0.5:
					_queue_echo({"time": echo_time + _number(effect.get("time"), ctx),
						"effects": effect.get("effects", []), "ctx": Effects.sub(ctx, {"_depth": int(ctx.get("_depth", 0)) + 1})})
			"fire_event":
				_event(str(effect.get("event", "attack")), {"_depth": int(ctx.get("_depth", 0)) + 1},
					str(ctx.get("trigger_key", "")), ctx.caster)
			"area":
				if effect.get("exclude_target", false) or _number(effect.get("delay"), ctx) > 0.0 \
						or effect.get("affects", "enemies") == "allies" or _number(effect.get("scatter"), ctx) > 0.0 \
						or effect.get("sort", "") == "random":
					continue
				var area_ctx := _context(ctx.duplicate())
				if effect.get("aim", "") == "facing":
					area_ctx.dir = Vector2.from_angle(ctx.caster.face_angle)
				var at := Effects._pos(effect.get("at", "pos"), area_ctx)
				at += Vector2(area_ctx.get("dir", Vector2.RIGHT)) * _number(effect.get("offset"), area_ctx)
				var radius := _number(effect.get("arm_length" if effect.get("shape", "") == "cross" else "radius"), area_ctx,
					300.0 if effect.get("shape", "") == "cross" else 150.0)
				if at.distance_to(target.global_position) <= radius + target.radius and Effects.area_matches(target, effect, area_ctx, at):
					_effects(effect.get("effects", []), _context(Effects.sub(area_ctx,
						{"aoe": true, "pos": at, "origin": at, "_depth": int(ctx.get("_depth", 0)) + 1})))
			"lilly_card":
				var rules: Dictionary = LillyKit.rules(champion).get("cards", {})
				var card: Dictionary = rules.get("cards", {}).get(effect.get("card", ""), {})
				var slot := str(rules.get("slot", "w"))
				_effects(card.get("effects", []), _context(Effects.sub(ctx,
					{"rank": maxi(int(champion.ranks.get(slot, 1)), 1), "src_slot": slot, "onhit": false})))


func _target_status(id: String) -> Dictionary:
	for s: Dictionary in statuses[target]:
		if s.get("id", "") == id or s.type == id:
			return s
	return {}


func _hit(amount: float, dtype: String, hit := {}) -> void:
	if health <= 0.0 or amount <= 0.0:
		return
	var actor: Unit = hit.get("source", champion)
	amount = target.damage_before_mitigation(amount, actor, hit, statuses[target])
	var aoe := bool(hit.get("aoe", false))
	var slot := str(hit.get("ability", ""))
	var guard := _target_status("guard")
	if aoe:
		amount *= target.area_damage_taken
	if dtype != "true" and not guard.is_empty():
		amount = maxf(amount - float(guard.get("flat", 0.0)), 0.0)
	if not hit.get("raw", false):
		amount *= actor.stats.get("damage_mult", 1.0) * target.stats.get("damage_taken_mult", 1.0)
		if not _target_status("press_the_attack").is_empty():
			amount *= 1.12
		var before_mit := amount
		if dtype == "physical":
			amount *= target._mitigation(target.stats.armor, actor, true)
		elif dtype == "magic":
			amount *= target._mitigation(target.stats.magic_resist, actor, false)
		var info := {"amount": amount}
		if actor is Champion and actor.rune_state != null:
			info.amount *= actor.rune_state.minion_damage_multiplier(target, hit)
		if not hit.get("proc", false) and actor is Champion and actor.has_item("diamond_tipped_spear"):
			info.amount *= 1.0 + clampf(actor.global_position.distance_to(target.global_position) / 1200.0, 0.0, 1.0) \
				* (0.2 if hit.get("attack", false) else 0.3 if slot in ["q", "w", "e", "r"] else 0.0)
		if actor is Champion:
			var extra := target._hit_vars(hit, amount, dtype, before_mit)
			extra.dmg_info = info
			extra["_victim"] = target
			_event("deal_damage_pre", extra, "", actor)
		amount = maxf(float(info.amount), 0.0)
	if dtype != "true" and not guard.is_empty():
		amount *= float(guard.get("cut", 1.0))
	for s: Dictionary in statuses[target]:
		if s.type == "shield" and str(s.get("dtype", "all")) in ["all", dtype]:
			var absorbed := minf(float(s.amount), amount)
			s.amount -= absorbed
			amount -= absorbed
	total += maxf(amount, 0.0)
	health -= maxf(amount, 0.0)
