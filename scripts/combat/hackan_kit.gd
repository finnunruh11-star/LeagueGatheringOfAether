class_name HackanKit
extends RefCounted
## Character kit (see Kits) for Hackan the Slasher (characters/hackan), a melee sword fighter who pays for his
## abilities with his own health ("cost_type": "health") and wins it back through his passive.
##
## Generic effect types it adds (usable in any character.json):
##   basic_attack {count, interval}: the caster hits the target with `count` full basic attacks, `interval` seconds
##              apart (0 = all at once). Each is a real basic attack: attack damage (or the attack's own "damage"),
##              crit, on-hit effects, lifesteal, "attack" triggers, attack_override hooks. The hit lands at once,
##              melee or ranged. Hackan's Q hits the outer half of its sweep with it.
##   hackan_vfx {fx, at, ...}: one of HackanFx's drawn particle effects (see scripts/vfx/hackan_fx.gd).
##
## install() adds hooks when "rules" has "bloodshed" (his passive; any character can use it):
##   "bloodshed": {
##     "lifesteal":     [at level 1, at level 18]  lifesteal (grows evenly in between, stays at the level 18 value after)
##     "hp_to_ad":      [at level 1, at level 18]  AD gained per point of bonus HP
##     "hp_base":       660   HP that doesn't count as bonus HP (default: the character's level 1 max_hp)
##     "missing_regen": 0.01  healed every `interval` seconds per point of missing HP (1 per 100)
##     "interval":      1.0
##     "boost":         an expression: all three are multiplied by (1 + boost) while it is above 0 (his R)
##     "visuals":       {"w": status id, "r": status id}: HackanFx draws its auras while he has these statuses
##   }
## The lifesteal and the AD are added through the "item_stats" hook (counted as bonus stats, like items), so they
## follow level ups, items and the boost as soon as the stats are recomputed. The regen is a "tick" hook.
## Counters for tooltips and tests: hk_lifesteal, hk_hp_ad, hk_regen (the last heal), hk_boost.

const LAST_STATE := "hk_state_sent"    # meta on the champion: the last state sent to clients


static func register() -> void:
	Kits.add_effect("basic_attack", func(e: Dictionary, ctx: Dictionary) -> void: _basic_attack(e, ctx))
	Kits.add_effect("hackan_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx("hkfx", func(w: World, d: Dictionary) -> void: HackanFx.play(w, d))
	Kits.add_fx("hk_state", func(w: World, d: Dictionary) -> void: HackanFx.state(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary) or not (r.get("bloodshed") is Dictionary):
		return
	ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, _mult: Dictionary, _res: Dictionary) -> void: _stats(c, st)
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ passive ---

static func _rules(ch: Champion) -> Dictionary:
	return ch.def.rules.bloodshed


## A [level 1, level 18] pair at the champion's level (or a plain number / expression).
static func by_level(ch: Champion, v, def: float) -> float:
	if v is Array and v.size() >= 2:
		var f := clampf((float(ch.get_level()) - 1.0) / 17.0, 0.0, 1.0)
		return lerpf(float(v[0]), float(v[1]), f)
	if v == null:
		return def
	return Effects.num(v, {"caster": ch, "target": ch, "rank": maxi(int(ch.ranks.get("r", 1)), 1)}, def)


static func boost(ch: Champion) -> float:
	var v = _rules(ch).get("boost")
	if v == null:
		return 0.0
	return maxf(Effects.num(v, {"caster": ch, "target": ch, "rank": maxi(int(ch.ranks.get("r", 1)), 1)}, 0.0), 0.0)


static func _stats(ch: Champion, st: Dictionary) -> void:
	var r := _rules(ch)
	var m := 1.0 + boost(ch)
	var ls := by_level(ch, r.get("lifesteal"), 0.0) * m
	var base_hp := float(r.get("hp_base", ch.def.get("stats", {}).get("max_hp", 650.0)))
	var bonus_hp := maxf(float(st.get("max_hp", 0.0)) - base_hp, 0.0)
	var ad := by_level(ch, r.get("hp_to_ad"), 0.0) * m * bonus_hp
	st.lifesteal = float(st.get("lifesteal", 0.0)) + ls
	st.attack_damage = float(st.get("attack_damage", 0.0)) + ad
	ch.counters["hk_lifesteal"] = ls
	ch.counters["hk_hp_ad"] = ad
	ch.counters["hk_boost"] = m - 1.0
	# W chase: extra move speed while the W buff is up and he walks toward a visible enemy champion (rules.bloodshed.w_chase).
	var wc: Dictionary = r.get("w_chase", {})
	var chase := 0.0
	if not wc.is_empty() and bool(ch.get_meta("hk_chasing", false)) and not ch.find_status(str(wc.get("buff", "hackan_w"))).is_empty():
		chase = float(wc.get("move_speed_bonus", 0.15))
		st.move_speed_bonus = float(st.get("move_speed_bonus", 0.0)) + chase
	ch.counters["hk_chase"] = chase


static func _tick(ch: Champion, delta: float) -> void:
	var w = ch.world
	if w == null:
		return
	_send_state(ch)
	if ch.dead:
		ch.set_meta("hk_regen_t", 0.0)
		return
	var r := _rules(ch)
	# The boost (R) changes the passive's stats: recompute them when it starts or ends.
	var b := boost(ch)
	if absf(b - float(ch.counters.get("hk_boost", 0.0))) > 0.001:
		ch.stats_dirty = true
	var chasing := _chasing(ch, r.get("w_chase", {}))
	if chasing != bool(ch.get_meta("hk_chasing", false)):
		ch.set_meta("hk_chasing", chasing)
		ch.stats_dirty = true
	var iv := maxf(float(r.get("interval", 1.0)), 0.1)
	var t := float(ch.get_meta("hk_regen_t", 0.0)) + delta
	if t < iv:
		ch.set_meta("hk_regen_t", t)
		return
	ch.set_meta("hk_regen_t", t - iv)
	var missing := maxf(float(ch.stats.max_hp) - ch.hp, 0.0)
	var amt := missing * by_level(ch, r.get("missing_regen"), 0.01) * (1.0 + b)
	ch.counters["hk_regen"] = amt
	if amt <= 0.0:
		return
	var healed := ch.heal(amt, ch, false)
	if healed >= 4.0:
		w.fx("hkfx", {"k": "regen", "u": ch.net_id, "p": ch.global_position, "n": clampi(int(healed / 6.0), 2, 14)})


## True while his W buff is up and he moves toward an enemy champion his team can see within `range`
## (the angle between his movement and the enemy is at most `angle` degrees).
static func _chasing(ch: Champion, wc: Dictionary) -> bool:
	if wc.is_empty() or ch.velocity.length_squared() < 100.0:
		return false
	if ch.find_status(str(wc.get("buff", "hackan_w"))).is_empty():
		return false
	var rng := float(wc.get("range", 1500.0))
	var cos_max := cos(deg_to_rad(float(wc.get("angle", 60.0))))
	var dir := ch.velocity.normalized()
	for u in ch.world.units:
		if not (u is Champion) or u.dead or u.team == ch.team:
			continue
		var to: Vector2 = u.global_position - ch.global_position
		if to.length() > rng or to.length() < 1.0 or not ch.world.can_see(u, ch.team):
			continue
		if dir.dot(to.normalized()) >= cos_max:
			return true
	return false


## Tells every client whether his W and R auras are up (on change, and every 2s for late joiners).
static func _send_state(ch: Champion) -> void:
	var vis = _rules(ch).get("visuals", {})
	if not (vis is Dictionary):
		return
	var st := {"c": ch.net_id, "w": ch.find_status(str(vis.get("w", "hackan_w"))).size() > 0 and not ch.dead,
		"r": ch.find_status(str(vis.get("r", "hackan_r"))).size() > 0 and not ch.dead}
	var last = ch.get_meta(LAST_STATE) if ch.has_meta(LAST_STATE) else {}
	var now: float = ch.world.time
	if last is Dictionary and last.get("w") == st.w and last.get("r") == st.r and now - float(last.get("t", -9.0)) < 2.0:
		return
	st.t = now
	ch.set_meta(LAST_STATE, st)
	ch.world.fx("hk_state", {"c": st.c, "w": st.w, "r": st.r})


# ------------------------------------------------------------- basic_attack ---

static func _basic_attack(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if not (is_instance_valid(c) and c is Unit and is_instance_valid(t) and t is Unit) or c == t:
		return
	var n := clampi(int(Effects.num(e.get("count"), ctx, 1.0)), 0, 20)
	var iv := maxf(Effects.num(e.get("interval"), ctx, 0.0), 0.0)
	var show := str(e.get("fx", ""))
	for k in n:
		if k == 0 or iv <= 0.0:
			strike(c, t, show, k)
		else:
			var kk := k
			c.world.schedule(iv * k, func(): strike(c, t, show, kk))


## One full basic attack of `c` on `t`, landing at once (see basic_attack above).
static func strike(c: Unit, t: Unit, show := "", i := 0) -> void:
	if not is_instance_valid(c) or not is_instance_valid(t) or c.dead or t.dead or c.world == null:
		return
	var a: Dictionary = c.attack_def
	if c.hooks.has("attack_override"):
		var ov = c.hooks.attack_override.call(c, t)
		if ov is Dictionary and not ov.is_empty():
			a = a.duplicate()
			a.merge(ov, true)
	var dmg: float = c.attack_damage_against(t)
	if a.has("damage"):
		dmg = maxf(Effects.num(a.damage, c.attack_ctx(t, a), dmg), 0.0)
	dmg *= float(a.get("damage_mult", 1.0))
	var crit: bool = c.stats.crit_chance > 0.0 and not t.is_structure and randf() < c.stats.crit_chance
	if crit:
		dmg *= c.stats.crit_damage
	c.trigger("attack_launch", t, null, {"crit_hit": crit})
	if c is Champion and c.rune_state != null:
		c.rune_state.launch_attack(t)
	if show != "":
		c.world.fx("hkfx", {"k": show, "p": t.global_position, "u": t.net_id, "from": c.global_position, "i": i, "crit": crit})
	c.land_attack(t, dmg, crit, a)


# --------------------------------------------------------------------- vfx ---

## {"type": "hackan_vfx", "fx": "q_sweep", "at": "self", "aim": "facing", ...}: sends one HackanFx effect to every
## client. Numbers may be expressions. `aim` "facing" points it where the caster looks right now.
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	if w == null:
		return
	var c = ctx.get("caster")
	var at := str(e.get("at", "self"))
	var p := Effects._pos(at, ctx)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	if str(e.get("aim", "")) == "facing" and is_instance_valid(c) and c is Unit:
		dir = Vector2.from_angle(c.face_angle)
	var d := {"k": str(e.get("fx", "")), "p": p, "dir": dir}
	if is_instance_valid(c) and c is Unit:
		d.c = c.net_id
		d.from = c.global_position
	var t = ctx.get("target")
	if at == "target" and is_instance_valid(t) and t is Unit:
		d.u = t.net_id
	elif is_instance_valid(c) and c is Unit:
		d.u = c.net_id
	for k in ["r", "inner", "dur", "len", "w", "n"]:
		if e.has(k):
			d[k] = Effects.num(e[k], ctx, 0.0)
	w.fx("hkfx", d)
