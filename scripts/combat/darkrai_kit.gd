class_name DarkraiKit
extends RefCounted
## Character kit (see Kits) for Darkrai (characters/darkrai), a melee assassin who puts enemies to sleep.
##
## Generic effect types it adds (usable in any character.json; the "drowsy"/"sleep" statuses themselves are
## engine statuses in Unit, see characters/MODDING.md):
##   drowsy     {duration, slow, sleep, on_wake}: the target is slowed more and more (up to `slow`) for `duration`,
##              then falls asleep for `sleep` seconds. `on_wake` effects run (as the caster) on the hit that wakes it.
##   sleep      {duration, on_wake}: asleep right away.
##   no_items   {duration}: can't use item actives.     no_cast {duration}: can't cast abilities (not crowd control).
##   rise       {duration, add {stat: value}, on_end}: the caster channels while moving (it can't attack or cast);
##              stuns, silences, taunts, sleep, stasis and knockbacks cancel it. `on_end` runs where the caster is
##              when the time is up (aimed the same way as the cast).
##   grow_area  {offset, radius, grow_time, center_radius, effects, center_effects}: a circle `offset` ahead of the
##              caster (along the aim) grows from 0 to `radius` in `grow_time`; each enemy is hit once as the edge
##              passes it. Enemies within `center_radius` of the middle get `center_effects` instead of `effects`.
##   dream_eater {appear_delay, hit_delay, wait_max, hit, heal_ratio, speed, speed_time}: on a `unit` ability:
##              the caster vanishes (untargetable, hidden), appears next to the target once it sleeps (at once if it
##              is asleep or just woke), `hit_delay` later runs `hit` on it (it always lands) and heals for
##              heal_ratio of the HP it took. Then +`speed` move speed fading over `speed_time`.
##   darkrai_vfx {fx, at, ...}: one of DarkraiFx's drawn effects.
##
## install() adds hooks when "rules" has "shadow_travel" (his W, a whole state machine):
##   cast_slot  the W slot starts / ends Shadow Travel; Q/E/R pressed during it are queued (cast 0.5s later)
##   move       the glide: pulled toward the cursor (rule "track_cursor") with momentum
##   tick       mana drain, time limits, the shadow's visibility, resurfacing, the out-of-combat W reset
## Rules keys (numbers may be expressions with `rank` = W's rank):
##   "shadow_travel": {slot, tick, tick_cost, combat_time, near_range, near_time, accel, top_bonus, queue_time,
##                     resurface_time, coast_time, ooc_action, ooc_hurt, ooc_reset, act_counter, hurt_counter}

const W_STATE := "darkrai_w"      # meta on the champion: Shadow Travel state (host)
const RISE := "dk_rise"           # meta on a unit: an active "rise" channel (host)
const VANISH := "dk_vanish"       # meta: an active "dream_eater" (host)
const FADE := "dk_fades"          # meta: decaying speed buffs {id: [stat, from, end, total]}
const CANCEL_RISE := ["stun", "silence", "taunt", "sleep", "stasis", "knockup", "suppress"]

static var _sent := {}
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("drowsy", func(e: Dictionary, ctx: Dictionary) -> void: _drowsy(e, ctx, false))
	Kits.add_effect("sleep", func(e: Dictionary, ctx: Dictionary) -> void: _drowsy(e, ctx, true))
	Kits.add_effect("no_items", func(e: Dictionary, ctx: Dictionary) -> void: _self_status("no_items", e, ctx))
	Kits.add_effect("no_cast", func(e: Dictionary, ctx: Dictionary) -> void: _self_status("no_cast", e, ctx))
	Kits.add_effect("rise", func(e: Dictionary, ctx: Dictionary) -> void: _rise(e, ctx))
	Kits.add_effect("grow_area", func(e: Dictionary, ctx: Dictionary) -> void: _grow_area(e, ctx))
	Kits.add_effect("dream_eater", func(e: Dictionary, ctx: Dictionary) -> void: _dream_eater(e, ctx))
	Kits.add_effect("darkrai_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx("dkfx", func(w: World, d: Dictionary) -> void: DarkraiFx.play(w, d))
	Kits.add_fx("dk_state", func(w: World, d: Dictionary) -> void: DarkraiFx.state(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary):
		return
	if r.get("shadow_travel") is Dictionary:
		ch.hooks["cast_slot"] = func(c: Champion, slot: String, aim: Vector2, tid: int) -> int: return _cast_slot(c, slot, aim, tid)
		ch.hooks["move"] = func(c: Champion, delta: float) -> bool: return _move(c, delta)
		ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ helpers ---

static func _rules(ch: Champion) -> Dictionary:
	return ch.def.rules.shadow_travel


static func _num(ch: Champion, key: String, def: float, slot := "w") -> float:
	var v = _rules(ch).get(key)
	if v == null:
		return def
	return Effects.num(v, {"caster": ch, "target": ch, "rank": maxi(int(ch.ranks.get(slot, 1)), 1)}, def)


static func _state(ch: Champion) -> Dictionary:
	if not ch.has_meta(W_STATE):
		ch.set_meta(W_STATE, {"mode": "idle"})
	return ch.get_meta(W_STATE)


static func shadow_active(ch: Unit) -> bool:
	return ch is Champion and ch.has_meta(W_STATE) and str(ch.get_meta(W_STATE).get("mode", "")) == "active"


static func _counter(ch: Champion, key: String, def_id: String) -> float:
	var id := str(_rules(ch).get(key, def_id))
	return float(ch.counters.get(id, -100.0))


## Seconds he has been out of combat (Evelynn-style: no attack or non-W cast for `ooc_action` s and no damage
## from an enemy champion or turret for `ooc_hurt` s). Negative while in combat.
static func out_of_combat_for(ch: Champion) -> float:
	var w = ch.world
	var act := _counter(ch, "act_counter", "dk_act") + _num(ch, "ooc_action", 4.0)
	var hurt := _counter(ch, "hurt_counter", "dk_hurt") + _num(ch, "ooc_hurt", 1.5)
	return float(w.time) - maxf(act, hurt)


static func _enemy_champ_near(ch: Unit, r: float) -> bool:
	for c in ch.world.champions.values():
		if c.team != ch.team and not c.dead and c.team <= 1 and c.global_position.distance_to(ch.global_position) <= r:
			return true
	return false


static func _add_self(u: Unit, type: String, id: String, time: float, extra := {}) -> void:
	var s := {"type": type, "id": id, "time": time}
	s.merge(extra, true)
	u.add_status(s, u, "%d:%s:%s" % [u.net_id, id, type])


static func _remove_self(u: Unit, id: String) -> void:
	u.remove_status_id(id)


## A buff on `u` that adds `from` to `stat` and fades to 0 over `total` seconds (W's leftover speed, R's speed).
static func fade_buff(u: Unit, id: String, stat: String, from: float, total: float) -> void:
	if from <= 0.0 or total <= 0.0:
		return
	_add_self(u, "buff", id, total, {"add": {stat: from}, "mult": {}, "hidden": false})
	var f: Dictionary = u.get_meta(FADE) if u.has_meta(FADE) else {}
	f[id] = [stat, from, float(u.world.time) + total, total]
	u.set_meta(FADE, f)


static func _tick_fades(u: Unit) -> void:
	if not u.has_meta(FADE):
		return
	var f: Dictionary = u.get_meta(FADE)
	if f.is_empty():
		return
	var now: float = u.world.time
	for id in f.keys():
		var e: Array = f[id]
		var s := u.find_status(str(id))
		if s.is_empty() or now >= float(e[2]):
			f.erase(id)
			continue
		s.add[str(e[0])] = float(e[1]) * clampf((float(e[2]) - now) / float(e[3]), 0.0, 1.0)
		u.stats_dirty = true


# ------------------------------------------------------- generic effects ---

## "drowsy" / "sleep" effects: engine statuses (Unit: "drowsy" slows and then falls asleep, "sleep" can't act and
## wakes on a hit). The on_wake effects keep the cast's context (rank, AP at the time of the hit that wakes).
static func _drowsy(e: Dictionary, ctx: Dictionary, now_asleep: bool) -> void:
	var u := Effects._unit(e, ctx)
	if u == null or u.is_structure or Effects._blocked(u, ctx):
		return
	var ten := 0.0
	if u.team != int(ctx.get("team", -99)) and not bool(e.get("ignore_tenacity", false)):
		ten = clampf(float(u.stats.get("tenacity", 0.0)), 0.0, 0.9)
	var s := {}
	if now_asleep:
		s = {"type": "sleep", "time": Effects.num(e.get("duration"), ctx, 1.5) * (1.0 - ten)}
	else:
		var dur := Effects.num(e.get("duration"), ctx, 1.4)
		s = {"type": "drowsy", "time": dur, "total": maxf(dur, 0.05), "slow": clampf(Effects.num(e.get("slow"), ctx, 0.2), 0.0, 0.99),
			"sleep": Effects.num(e.get("sleep"), ctx, 2.25) * (1.0 - ten)}
	if e.get("on_wake") is Array:
		s.on_wake = e.on_wake
		s.wake_ctx = Effects.sub(ctx)
	Effects._add(u, s, e, ctx)
	Effects._cc_event(s.type, u, ctx)


static func _self_status(type: String, e: Dictionary, ctx: Dictionary) -> void:
	var u := Effects._unit(e, ctx)
	if u != null:
		Effects._add(u, {"type": type, "time": Effects.num(e.get("duration"), ctx, 1.0)}, e, ctx)


## "rise": a channel the caster moves during (Darkrai's E). Host state in the unit's meta, run by world.schedule.
static func _rise(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null or c.dead:
		return
	var dur := Effects.num(e.get("duration"), ctx, 1.0)
	var add := {}
	var ra = e.get("add", {})
	if ra is Dictionary:
		for k in ra:
			add[k] = Effects.num(ra[k], ctx, 0.0)
	var id := str(e.get("id", RISE))
	_add_self(c, "buff", id, dur + 0.05, {"add": add, "mult": {}})
	_add_self(c, "disarm", id + "_d", dur + 0.05)
	_add_self(c, "no_cast", id + "_c", dur + 0.05)
	c.cancel_attack_windup(true)
	c.attack_target = null
	var serial := int(c.get_meta(RISE).get("serial", 0)) + 1 if c.has_meta(RISE) else 1
	c.set_meta(RISE, {"serial": serial, "end": float(c.world.time) + dur, "id": id, "on_end": e.get("on_end", []), "ctx": Effects.sub(ctx)})
	if Game.debug_log:
		print("[kit] t=%.2f %s rises for %.2fs" % [c.world.time, c.display_name, dur])
	_rise_step(c, serial)


static func _rise_step(c: Unit, serial: int) -> void:
	if not is_instance_valid(c) or not c.has_meta(RISE):
		return
	var st: Dictionary = c.get_meta(RISE)
	if int(st.serial) != serial:
		return
	var id := str(st.id)
	var cancel: bool = c.dead or (c.forced != null and not c.forced.dash)
	for t in CANCEL_RISE:
		if c.has_status(t):
			cancel = true
	if cancel:
		c.remove_meta(RISE)
		for x in [id, id + "_d", id + "_c"]:
			_remove_self(c, x)
		c._settle_on_open_ground()
		if Game.debug_log:
			print("[kit] t=%.2f %s: the rise is interrupted (no circle)" % [c.world.time, c.display_name])
		c.world.fx("dkfx", {"k": "rise_cut", "c": c.net_id, "p": c.global_position, "team": c.team})
		return
	if float(c.world.time) >= float(st.end) - 0.0001:
		c.remove_meta(RISE)
		for x in [id, id + "_d", id + "_c"]:
			_remove_self(c, x)
		c._settle_on_open_ground()
		var ctx: Dictionary = st.ctx
		ctx.origin = c.global_position
		ctx.pos = c.global_position
		Effects.run(st.on_end, ctx)
		return
	c.world.schedule(0.0, func() -> void: _rise_step(c, serial))


static func rising(u: Unit) -> bool:
	return is_instance_valid(u) and u.has_meta(RISE)


## "grow_area": a circle that grows quickly and hits each enemy once as its edge passes (Darkrai's E).
static func _grow_area(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var w = Game.world
	if c == null or w == null:
		return
	var dir: Vector2 = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	var from: Vector2 = c.global_position if str(e.get("from", "self")) == "self" else Vector2(ctx.get("pos", c.global_position))
	var center := from + dir * Effects.num(e.get("offset"), ctx, 0.0)
	var radius := Effects.num(e.get("radius"), ctx, 300.0)
	var grow := maxf(Effects.num(e.get("grow_time"), ctx, 0.15), 0.0)
	var mid := Effects.num(e.get("center_radius"), ctx, 0.0)
	w.fx("dkfx", {"k": str(e.get("fx", "void")), "c": c.net_id, "p": center, "r": radius, "g": grow, "m": mid, "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f circle at %s (%.0f ahead), radius %.0f, center %.0f" % [w.time, str(center.round()), center.distance_to(from), radius, mid])
	var hit := {}
	_grow_step(e, Effects.sub(ctx, {"pos": center, "origin": center, "aoe": true}), center, radius, grow, mid, float(w.time), hit)


static func _grow_step(e: Dictionary, ctx: Dictionary, center: Vector2, radius: float, grow: float, mid: float, t0: float, hit: Dictionary) -> void:
	var w = Game.world
	if w == null:
		return
	var f := 1.0 if grow <= 0.0 else clampf((float(w.time) - t0) / grow, 0.0, 1.0)
	var r_now := radius * f
	for u in w.query(center, r_now, int(ctx.get("team", 0)), str(e.get("affects", "enemies")), false, false):
		if hit.has(u.net_id):
			continue
		hit[u.net_id] = true
		var in_mid: bool = mid > 0.0 and u.global_position.distance_to(center) <= mid
		var list = e.get("center_effects") if in_mid and e.has("center_effects") else e.get("effects")
		if Game.debug_log:
			print("[kit] t=%.2f circle hits %s%s (%.0f from the middle)" % [w.time, u.display_name, " in the center" if in_mid else "", u.global_position.distance_to(center)])
		Effects.run(list, Effects.sub(ctx, {"target": u}))
	if f < 1.0:
		w.schedule(0.0, func() -> void: _grow_step(e, ctx, center, radius, grow, mid, t0, hit))


## "dream_eater" (Darkrai's R). Host state in the caster's meta, run by world.schedule every frame.
static func _dream_eater(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var t = ctx.get("target")
	var w = Game.world
	if c == null or c.dead or not (t is Unit) or w == null:
		return
	var serial := int(c.get_meta(VANISH).get("serial", 0)) + 1 if c.has_meta(VANISH) else 1
	var st := {"serial": serial, "e": e, "ctx": Effects.sub(ctx), "t": t, "last": t.global_position, "phase": "gone",
		"start": float(w.time), "appear": -1.0, "hit": -1.0, "from": c.global_position}
	c.set_meta(VANISH, st)
	_add_self(c, "untargetable", "dk_vanish", 30.0)
	_add_self(c, "stealth", "dk_vanish_s", 30.0)
	_add_self(c, "busy", "dk_vanish_b", 30.0)
	c.cancel_attack_windup(true)
	c.attack_target = null
	c.move_goal = null
	c.velocity = Vector2.ZERO
	w.fx("dkfx", {"k": "vanish", "c": c.net_id, "p": c.global_position, "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s vanishes (target %s: %s)" % [w.time, c.display_name, t.display_name, _sleep_word(t)])
	_dream_step(c, serial)


static func _sleep_word(t: Unit) -> String:
	if t.has_status("sleep"):
		return "asleep"
	if t.has_status("drowsy"):
		return "drowsy"
	if not t.find_status("woke").is_empty():
		return "just woke"
	return "awake"


static func vanished(u: Unit) -> bool:
	return is_instance_valid(u) and u.has_meta(VANISH) and str(u.get_meta(VANISH).get("phase", "")) == "gone"


static func _dream_step(c: Unit, serial: int) -> void:
	if not is_instance_valid(c) or not c.has_meta(VANISH):
		return
	var st: Dictionary = c.get_meta(VANISH)
	if int(st.serial) != serial:
		return
	var w = c.world
	var now: float = w.time
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var t = st.t
	var alive: bool = is_instance_valid(t) and not t.dead
	if alive:
		st.last = t.global_position
	if c.dead:
		c.remove_meta(VANISH)
		for x in ["dk_vanish", "dk_vanish_s", "dk_vanish_b"]:
			_remove_self(c, x)
		return
	if st.phase == "gone":
		if not alive:
			# The target died meanwhile: he appears where it died. Nothing is refunded.
			_appear(c, st, st.last, null)
			c.remove_meta(VANISH)
			_remove_self(c, "dk_vanish_b")
			return
		var drowsy: bool = t.has_status("drowsy")
		if float(st.appear) < 0.0 and not drowsy:
			# Asleep, just woken (or the drowsiness was removed): he appears `appear_delay` later.
			var ad := Effects.num(e.get("appear_delay"), ctx, 0.25)
			# At the cast: `appear_delay` later. After waiting for a drowsy target: at once.
			st.appear = now + (ad if float(now) - float(st.start) < 0.001 else 0.0)
		if float(st.appear) < 0.0 and now - float(st.start) > Effects.num(e.get("wait_max"), ctx, 5.0):
			st.appear = now
		if float(st.appear) >= 0.0 and now >= float(st.appear) - 0.0001:
			_appear(c, st, t.global_position, t)
			st.phase = "strike"
			st.hit = now + Effects.num(e.get("hit_delay"), ctx, 0.25)
	elif st.phase == "strike":
		if not alive:
			c.remove_meta(VANISH)
			_remove_self(c, "dk_vanish_b")
			return
		if now >= float(st.hit) - 0.0001:
			c.remove_meta(VANISH)
			_remove_self(c, "dk_vanish_b")
			_strike(c, t, e, ctx)
			return
	w.schedule(0.0, func() -> void: _dream_step(c, serial))


static func _appear(c: Unit, st: Dictionary, at: Vector2, t) -> void:
	var w = c.world
	var from: Vector2 = st.from
	var side := (from - at).normalized() if from.distance_to(at) > 1.0 else Vector2.LEFT
	var gap: float = (t.radius if t is Unit else 0.0) + c.radius * 0.6 + 10.0
	var p: Vector2 = w.map.clamp_inside(at + side * gap)
	var origin := c.global_position
	c.teleport(p)
	c._settle_on_open_ground()
	if t is Unit:
		c.face(t.global_position)
	_remove_self(c, "dk_vanish")
	_remove_self(c, "dk_vanish_s")
	w.fx("dkfx", {"k": "appear", "c": c.net_id, "p": c.global_position, "a": origin, "u": t.net_id if t is Unit else 0, "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s appears next to %s (%s)" % [w.time, c.display_name, t.display_name if t is Unit else "where it died",
			_sleep_word(t) if t is Unit else "dead"])


static func _strike(c: Unit, t: Unit, e: Dictionary, ctx: Dictionary) -> void:
	var w = c.world
	c.face(t.global_position)
	c.play_action("cast_r", 0.0)
	w.fx("dkfx", {"k": "strike", "c": c.net_id, "p": t.global_position, "u": t.net_id, "team": c.team, "always": true})
	var before: float = t.hp
	Effects.run(e.get("hit", []), Effects.sub(ctx, {"target": t, "pos": t.global_position, "origin": c.global_position}))
	var took := maxf(before - (t.hp if not t.dead else 0.0), 0.0)
	var ratio := Effects.num(e.get("heal_ratio"), ctx, 0.5)
	if took > 0.0 and ratio > 0.0 and not c.dead:
		var healed := c.heal(took * ratio, c, true)
		if Game.debug_log:
			print("[kit] t=%.2f Dream Eater took %.1f HP from %s: heals %.1f (healed %.1f)" % [w.time, took, t.display_name, took * ratio, healed])
	var spd := Effects.num(e.get("speed"), ctx, 0.0)
	if spd > 0.0 and not c.dead:
		fade_buff(c, "dk_r_speed", "move_speed_bonus", spd, Effects.num(e.get("speed_time"), ctx, 1.5))


## "darkrai_vfx": plays one of DarkraiFx's effects on every client.
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if w == null or not (c is Unit):
		return
	var t = ctx.get("target")
	var d := {"k": str(e.get("fx", "")), "c": c.net_id, "dir": ctx.get("dir", Vector2.RIGHT), "team": c.team}
	match str(e.get("at", "self")):
		"target":
			d.p = t.global_position if t is Unit else c.global_position
		"pos":
			d.p = ctx.get("pos", c.global_position)
		_:
			d.p = c.global_position
	if t is Unit and t != c:
		d.u = t.net_id
	for key in ["r", "ang", "dur", "len"]:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0)
	if bool(e.get("always", false)):
		d.always = true
	w.fx("dkfx", d)


# ---------------------------------------------------------- W: Shadow Travel ---

static func _w_slot(ch: Champion) -> String:
	return str(_rules(ch).get("slot", "w"))


## Runs before every cast. 1 = handled, 0 = refused, -1 = normal cast.
static func _cast_slot(ch: Champion, slot: String, aim: Vector2, tid: int) -> int:
	var st := _state(ch)
	var ws := _w_slot(ch)
	match str(st.mode):
		"active":
			if slot == ws:
				_end_w(ch, "recast")
				return 1
			if not slot in ["q", "e", "r"] or st.get("queued") != null:
				return 0
			var ab = ch.active_ability(slot)
			if ab == null or int(ch.ranks.get(slot, 0)) <= 0 or float(ch.cooldowns.get(slot, 0.0)) > 0.0 or ch.disabled_slots.has(slot) or not ch.can_pay(ab):
				return 0
			var qt := _num(ch, "queue_time", 0.5)
			st.queued = {"slot": slot, "aim": aim, "tid": tid, "at": float(ch.world.time) + qt}
			if Game.debug_log:
				print("[kit] t=%.2f %s queues %s out of Shadow Travel (cast in %.2fs)" % [ch.world.time, ch.display_name, slot.to_upper(), qt])
			ch.world.fx("dkfx", {"k": "queue", "c": ch.net_id, "p": ch.global_position, "s": slot, "team": ch.team})
			return 1
		"resurface":
			return 0
	if rising(ch) or vanished(ch):
		return 0
	if slot == ws:
		return 1 if _start_w(ch) else 0
	return -1


static func _start_w(ch: Champion) -> bool:
	var ws := _w_slot(ch)
	var ab = ch.base_ability(ws)
	if ab == null or ch.dead or int(ch.ranks.get(ws, 0)) <= 0 or float(ch.cooldowns.get(ws, 0.0)) > 0.0 or ch.casting != null:
		return false
	if not ch.can_cast() or ch.has_status("root") or ch.has_status("grounded") or ch.disabled_slots.has(ws) or ch.forced != null:
		return false
	if not ch.can_pay(ab):
		return false
	var cost := ch.ability_cost(ab)
	ch.mana = maxf(ch.mana - cost, 0.0)
	var w = ch.world
	var empowered := out_of_combat_for(ch) >= 0.0
	var st := _state(ch)
	st.mode = "active"
	st.start = float(w.time)
	st.vel = ch.velocity if ch.velocity.length() > 1.0 else Vector2.ZERO
	st.base_speed = float(ch.stats.move_speed)
	st.limit = INF if empowered else float(w.time) + _num(ch, "combat_time", 2.0)
	st.near_end = INF
	st.empowered = empowered
	st.tick_t = _num(ch, "tick", 0.25)
	st.queued = null
	st.paid = cost
	ch.cooldowns[ws] = 0.0
	_add_self(ch, "untargetable", "dk_w", 9999.0)
	_add_self(ch, "disarm", "dk_w_d", 9999.0)
	_add_self(ch, "no_items", "dk_w_i", 9999.0)
	_add_self(ch, "buff", "dk_w_b", 9999.0, {"add": {"phase_walls": 1.0, "ghost": 1.0}, "mult": {}, "hidden": true})
	ch.cancel_attack_windup(true)
	ch.attack_target = null
	ch.move_goal = null
	ch.amove = null
	ch.pending_cast = null
	ch.path = PackedVector2Array()
	ch._cancel_recall()
	ch.slot_marks[ws] = Color(0.85, 0.15, 0.2)
	w.note_cast(ch, ws, false, "", {"pos": ch.global_position, "dir": st.vel.normalized() if st.vel != Vector2.ZERO else Vector2.RIGHT}, 0.0)
	ch.play_action("cast_w", 0.0)
	w.fx("dkfx", {"k": "w_in", "c": ch.net_id, "p": ch.global_position, "team": ch.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s: Shadow Travel (%s), mana -%.0f, start speed %.0f, top speed %.0f" % [w.time, ch.display_name,
			"out of combat: no time limit" if empowered else "in combat: 2s", cost, st.vel.length(), _top_speed(ch)])
	_sync(ch, true)
	return true


static func _top_speed(ch: Champion) -> float:
	var st := _state(ch)
	return float(st.get("base_speed", ch.stats.move_speed)) * (1.0 + _num(ch, "top_bonus", 0.8))


## The point he is pulled toward: the player's cursor; bots use their move goal or target.
static func _pull_point(ch: Champion) -> Vector2:
	if not ch.is_bot and ch.cursor_pos.is_finite():
		return ch.cursor_pos
	if ch.move_goal is Vector2:
		return ch.move_goal
	if is_instance_valid(ch.attack_target):
		return ch.attack_target.global_position
	var st := _state(ch)
	var v: Vector2 = st.get("vel", Vector2.ZERO)
	return ch.global_position + (v.normalized() * 300.0 if v.length() > 1.0 else Vector2.ZERO)


## The glide: velocity gains `accel` per second toward the cursor, capped at the top speed. No turning on the spot.
static func _move(ch: Champion, delta: float) -> bool:
	var st := _state(ch)
	if str(st.mode) != "active":
		return false
	var v: Vector2 = st.vel
	var to := _pull_point(ch) - ch.global_position
	if to.length() > 4.0:
		v += to.normalized() * _num(ch, "accel", 300.0) * delta
	v = v.limit_length(_top_speed(ch))
	# Stay on the map (walls are passable, the map's edge isn't).
	var nxt := ch.global_position + v * delta
	var inside: Vector2 = ch.world.map.clamp_inside(nxt)
	if inside.distance_to(nxt) > 0.5:
		v = (inside - ch.global_position) / maxf(delta, 0.001)
	st.vel = v
	ch.velocity = v
	if v.length() > 5.0:
		ch.face(ch.global_position + v)
	return true


static func _tick(ch: Champion, _delta: float) -> void:
	_tick_fades(ch)
	var st := _state(ch)
	var w = ch.world
	var now: float = w.time
	var ws := _w_slot(ch)
	if ch.dead:
		if str(st.mode) != "idle":
			_end_w(ch, "death")
		return
	match str(st.mode):
		"active":
			# Mana: paid in ticks (4 per second).
			st.tick_t = float(st.tick_t) - _delta
			if float(st.tick_t) <= 0.0:
				st.tick_t = float(st.tick_t) + _num(ch, "tick", 0.25)
				var c := _num(ch, "tick_cost", 12.5) if ch.uses_mana() and not w.urf else 0.0
				if ch.mana + 0.001 < c:
					_end_w(ch, "mana")
					return
				ch.mana -= c
			var near := _enemy_champ_near(ch, _num(ch, "near_range", 1000.0))
			# Half invisible: enemies within near_range see the shadow, others don't see him at all.
			if near:
				_remove_self(ch, "dk_w_s")
			elif ch.find_status("dk_w_s").is_empty():
				_add_self(ch, "stealth", "dk_w_s", 9999.0)
			if near and float(st.near_end) == INF and float(st.limit) == INF:
				st.near_end = now + _num(ch, "near_time", 2.0)
				if Game.debug_log:
					print("[kit] t=%.2f an enemy champion is within %.0f: Shadow Travel ends in %.1fs" % [now, _num(ch, "near_range", 1000.0), _num(ch, "near_time", 2.0)])
			var q = st.get("queued")
			if q != null and now >= float(q.at) - 0.0001:
				_end_w(ch, "queue")
				return
			if now >= minf(float(st.limit), float(st.near_end)) - 0.0001:
				_end_w(ch, "time")
				return
			# Bots don't aim with a cursor: they end it once they are close to where they wanted to go.
			if ch.is_bot and now - float(st.start) > 0.8 and (ch.move_goal == null or ch.global_position.distance_to(ch.move_goal) < 250.0 or now - float(st.start) > 1.6):
				_end_w(ch, "recast")
				return
			ch.slot_badges[ws] = "%.1f" % maxf(minf(float(st.limit), float(st.near_end)) - now, 0.0) if minf(float(st.limit), float(st.near_end)) < INF else "~"
		"resurface":
			if now >= float(st.until) - 0.0001:
				st.mode = "idle"
				var q2 = st.get("queued")
				st.queued = null
				if q2 != null:
					_cast_queued(ch, q2)
		_:
			# Out of combat for `ooc_reset` s: W's cooldown drops to 0.
			if float(ch.cooldowns.get(ws, 0.0)) > 0.0 and int(ch.ranks.get(ws, 0)) > 0 and out_of_combat_for(ch) >= _num(ch, "ooc_reset", 2.0):
				ch.cooldowns[ws] = 0.0
				if Game.debug_log:
					print("[kit] t=%.2f %s is out of combat: Shadow Travel's cooldown resets" % [now, ch.display_name])
	_sync(ch, false)


## W ends: by "recast", "time", "mana", "queue" (a queued ability pops him out), or "death".
static func _end_w(ch: Champion, why: String) -> void:
	var st := _state(ch)
	if str(st.mode) != "active":
		if why == "death":
			st.mode = "idle"
			st.queued = null
		return
	var w = ch.world
	var ws := _w_slot(ch)
	var v: Vector2 = st.get("vel", Vector2.ZERO)
	for x in ["dk_w", "dk_w_d", "dk_w_i", "dk_w_b", "dk_w_s"]:
		_remove_self(ch, x)
	ch.recompute_stats()
	ch._settle_on_open_ground()
	ch.velocity = Vector2.ZERO
	ch.move_goal = null
	ch.slot_marks.erase(ws)
	ch.slot_badges.erase(ws)
	# The cooldown starts when he resurfaces (always the full one).
	var ab = ch.base_ability(ws)
	if ab != null:
		var cd := ch.ability_cooldown(ab)
		ch.cooldowns[ws] = cd
		ch.cd_total[ws] = maxf(cd, 0.01)
	var q = st.get("queued")
	st.mode = "idle"
	if why == "death":
		st.queued = null
		return
	# Cooling off: the speed above his normal speed fades over coast_time.
	var normal: float = ch.stats.move_speed
	var extra := v.length() - normal
	if extra > 1.0:
		fade_buff(ch, "dk_w_coast", "move_speed_uncapped", extra, _num(ch, "coast_time", 1.5))
	var now: float = w.time
	if why == "queue":
		st.queued = null
		if Game.debug_log:
			print("[kit] t=%.2f %s pops out of Shadow Travel (%.0f speed) and casts %s" % [now, ch.display_name, v.length(), str(q.slot).to_upper()])
		w.fx("dkfx", {"k": "w_out", "c": ch.net_id, "p": ch.global_position, "team": ch.team, "always": true})
		_cast_queued(ch, q)
		return
	# Resurfacing: can move, can't attack, cast or use items. With a queued ability that was cut short
	# (time / mana ran out), the delay lasts until the queued cast is due.
	var rt := _num(ch, "resurface_time", 0.5)
	var until := now + rt
	if q != null:
		until = maxf(float(q.at), now)
	st.mode = "resurface"
	st.until = until
	st.queued = q
	_add_self(ch, "disarm", "dk_w_rd", until - now + 0.001)
	_add_self(ch, "no_items", "dk_w_ri", until - now + 0.001)
	w.fx("dkfx", {"k": "w_out", "c": ch.net_id, "p": ch.global_position, "team": ch.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s resurfaces (%s) at %.0f speed after %.2fs; can't act for %.2fs; W cooldown %.1f" % [now, ch.display_name, why,
			v.length(), now - float(st.get("start", now)), until - now, ch.cooldowns[ws]])
	_sync(ch, true)


## Casts a queued ability, aimed at the cursor now (not where it was when the key was pressed).
static func _cast_queued(ch: Champion, q: Dictionary) -> void:
	var aim: Vector2 = q.aim
	var tid := int(q.tid)
	if not ch.is_bot and ch.cursor_pos.is_finite():
		aim = ch.cursor_pos
		tid = 0
	var ok := ch.cast(str(q.slot), aim, tid, false)
	if Game.debug_log:
		print("[kit] t=%.2f queued %s cast at %s -> %s" % [ch.world.time, str(q.slot).to_upper(), str(aim.round()), str(ok)])


## Tells every client Darkrai's state for DarkraiFx (shadow form, vanish), at most every 4th frame unless forced.
static func _sync(ch: Champion, force: bool) -> void:
	var w = ch.world
	if w == null or (not force and Engine.get_physics_frames() % 4 != 0):
		return
	var id := w.get_instance_id()
	if id != _world_id:
		_world_id = id
		_sent = {}
	var st := _state(ch)
	var d := {"c": ch.net_id, "w": str(st.mode) == "active", "rs": str(st.mode) == "resurface", "rise": rising(ch), "van": vanished(ch),
		"always": true}
	var key := str(d)
	var last: Array = _sent.get(ch.net_id, ["", 0.0])
	if key != last[0] or float(w.time) - float(last[1]) > 1.0:
		_sent[ch.net_id] = [key, w.time]
		w.fx("dk_state", d)
