class_name LegKit
extends RefCounted
## Character kit (see Kits) for Son Goku's Third Leg (characters/leg), a deliberately unbalanced joke champion:
## a hopping leg with no resource that gathers "aura" from every hit. NOT FOR COMPETITIVE PLAY.
##
## Rules keys (characters/leg/character.json, "rules"; any character can reuse them):
##   "aura": {counter, max, per_hit, per_champion_hit, rate, rate_other, combat_time, decay, move_speed_per,
##            unstoppable_above}
##       Every hit the champion deals or takes (the "dealt" hook, and an "aura_hit" effect in a "take_damage"
##       trigger) adds per_hit (per_champion_hit when the other side is a champion) to the counter, at most `rate`
##       per second in total and `rate_other` of that from non-champions (a sliding 1s window), up to `max`.
##       After combat_time seconds without dealing or taking damage it loses `decay` per second.
##       Each whole point gives move_speed_per move speed (stat move_speed_uncapped, so the soft cap doesn't eat it),
##       and above unstoppable_above the champion gets stat cc_immune (immune to all crowd control, slows too).
##   "stat_sums": {all_counter, bonus_counter, plain [stats], percent [stats]}
##       The host keeps two counters up to date: the sum of every listed stat (all_counter) and of every stat's
##       bonus over the base value (bonus_counter). `plain` stats count as their number, `percent` stats (fractions
##       like tenacity 0.3) count in percent points (30).
##
## Effect types it adds (usable in any character.json):
##   aura_hit      {}: gather aura for one hit; the effect's target is the other unit of the hit.
##   drag_dash     {distance, speed, grab_radius, push, push_time, wall_mult, effects, on_end}: dash along the aim;
##                 every enemy touched is dragged along (in front of the caster). When the dash ends they are knocked
##                 `push` further and get `effects` (x wall_mult when the knockback hit a wall). `on_end` runs on the
##                 caster where the dash ended. Units immune to crowd control are not moved, only hit.
##   fading_buff   {id, stat, amount, duration}: +amount to a stat, fading evenly to 0 over duration.
##   sky_jump      {wait, warn, auto_back, land}: the caster leaves the map (untargetable, invulnerable, hidden, can't
##                 move, attack or cast Q/E/R) and its camera zooms out. Pair it with a recast that has "status":
##                 "sky_jump" and a "sky_drop" effect. After `wait` seconds it drops back where it jumped.
##   sky_drop      {}: (in the recast) drop at the aimed point: a `warn` seconds warning circle, then the caster lands
##                 there and runs `land` (e.g. an area).
##   spend_tier    {counter, tiers [{cost, effects}], structure_max}: spends the highest tier cost the counter can pay
##                 and runs that tier's effects on the target. Against structures at most structure_max.
##   execute       {no_revive}: the target dies at once (true damage equal to all its health and shields). With
##                 no_revive, "lethal" triggers (Guardian Angel) and Sion's passive can't save it.
##   turning_beam  {duration, width, length, dps, interval, turn_rate, damage_type, color, interrupt}: a channelled
##                 beam from the caster that turns toward the cursor (rule "track_cursor") at turn_rate degrees per
##                 second. duration, length and dps are worked out once at the cast. Every `interval` each enemy in
##                 it takes dps * interval. The caster can't move, attack or cast meanwhile; the listed `interrupt`
##                 statuses (default stun, silence, taunt, sleep, suppress, stasis, knockups) end it.
##   leg_vfx       {fx, ...}: one of LegFx's drawn effects.

const LOG := "leg_aura_log"     # meta: [[time, amount, from_champion]] gathered in the last second (host)
const LAST := "leg_last_hit"    # meta: time of the last hit dealt or taken (host)
const SKY := "leg_sky"          # meta: sky_jump state (host)
const BEAM := "leg_beam"        # meta: turning_beam state (host)
const DRAG := "leg_drag"        # meta: drag_dash state (host)
const SKY_MARK := "sky_jump"    # the status the recast waits on
const BEAM_CUT := ["stun", "silence", "taunt", "sleep", "suppress", "stasis"]

static var _sent := {}
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("aura_hit", func(e: Dictionary, ctx: Dictionary) -> void: _aura_hit(e, ctx))
	Kits.add_effect("drag_dash", func(e: Dictionary, ctx: Dictionary) -> void: _drag_dash(e, ctx))
	Kits.add_effect("fading_buff", func(e: Dictionary, ctx: Dictionary) -> void: _fading_buff_effect(e, ctx))
	Kits.add_effect("sky_jump", func(e: Dictionary, ctx: Dictionary) -> void: _sky_jump(e, ctx))
	Kits.add_effect("sky_drop", func(e: Dictionary, ctx: Dictionary) -> void: _sky_drop(e, ctx))
	Kits.add_effect("spend_tier", func(e: Dictionary, ctx: Dictionary) -> void: _spend_tier(e, ctx))
	Kits.add_effect("execute", func(e: Dictionary, ctx: Dictionary) -> void: _execute(e, ctx))
	Kits.add_effect("turning_beam", func(e: Dictionary, ctx: Dictionary) -> void: _turning_beam(e, ctx))
	Kits.add_effect("leg_vfx", func(e: Dictionary, ctx: Dictionary) -> void: _vfx(e, ctx))
	Kits.add_fx("legfx", func(w: World, d: Dictionary) -> void: LegFx.play(w, d))
	Kits.add_fx("leg_state", func(w: World, d: Dictionary) -> void: LegFx.state(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary):
		return
	if r.get("aura") is Dictionary or r.get("stat_sums") is Dictionary:
		ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)
		ch.hooks["dealt"] = func(c: Champion, victim, _dealt: float, _dtype: String, _hit: Dictionary) -> void: _dealt(c, victim)
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, _mult: Dictionary, _res: Dictionary) -> void: _item_stats(c, st)
		ch.hooks["tip_extra"] = func(c: Champion, slot: String, _expanded: bool) -> String: return _tip_extra(c, slot)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ helpers ---

static func _aura_rules(ch: Unit) -> Dictionary:
	if not (ch is Champion):
		return {}
	var r = ch.def.get("rules")
	if r is Dictionary and r.get("aura") is Dictionary:
		return r.aura
	return {}


static func aura_id(ch: Unit) -> String:
	return str(_aura_rules(ch).get("counter", "aura"))


static func aura(ch: Unit) -> float:
	if not (ch is Champion):
		return 0.0
	return float(ch.counters.get(aura_id(ch), 0.0))


static func _set_aura(ch: Champion, v: float) -> void:
	var ar := _aura_rules(ch)
	var id := aura_id(ch)
	var old := float(ch.counters.get(id, 0.0))
	v = clampf(v, 0.0, float(ar.get("max", 100.0)))
	ch.counters[id] = v
	if floori(old) != floori(v):
		ch.stats_dirty = true
		var above := float(ar.get("unstoppable_above", 1.0e9))
		if (old > above) != (v > above) and ch.world != null:
			ch.world.fx("text", {"pos": ch.global_position + Vector2(0, -95), "text": "UNSTOPPABLE" if v > above else "stoppable again",
				"color": Color(1.0, 0.95, 0.7) if v > above else Color(0.7, 0.7, 0.7), "size": 18})
			if Game.debug_log:
				print("[kit] t=%.2f %s is %s (aura %.0f)" % [ch.world.time, ch.display_name, "unstoppable" if v > above else "no longer unstoppable", v])


static func _add_self(u: Unit, type: String, id: String, time: float, extra := {}) -> void:
	var s := {"type": type, "id": id, "time": time}
	s.merge(extra, true)
	u.add_status(s, u, "%d:%s:%s" % [u.net_id, id, type])


static func _lock(c: Unit, id: String, time: float, slots: Array) -> void:
	_add_self(c, "disarm", id + "_d", time)
	_add_self(c, "buff", id + "_m", time, {"add": {}, "mult": {"move_speed": 0.0, "move_speed_uncapped": 0.0}, "hidden": true})
	_add_self(c, "no_summoners", id + "_s", time)
	if c is Champion:
		for s in slots:
			c.disabled_slots[str(s)] = true
	c.cancel_attack_windup(true)
	c.attack_target = null
	c.move_goal = null
	c.velocity = Vector2.ZERO


static func _unlock(c: Unit, id: String, slots: Array) -> void:
	for x in [id + "_d", id + "_m", id + "_s"]:
		c.remove_status_id(x)
	if c is Champion:
		for s in slots:
			c.disabled_slots.erase(str(s))


# -------------------------------------------------------------- the aura ---

## Host: a hit dealt by the champion (the "dealt" hook).
static func _dealt(ch: Champion, victim) -> void:
	if not (victim is Unit) or victim.is_ward:
		return
	gain(ch, victim.is_champion)


## "aura_hit": in a "take_damage" trigger, the target is whoever hit the champion.
static func _aura_hit(_e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if not (c is Champion) or _aura_rules(c).is_empty():
		return
	var t = ctx.get("target")
	gain(c, t is Champion and t != c)


## Host: one hit dealt or taken. Champions give per_champion_hit, everything else per_hit, within the rate caps.
static func gain(ch: Champion, from_champion: bool) -> void:
	var ar := _aura_rules(ch)
	if ar.is_empty() or ch.dead or ch.world == null:
		return
	var now: float = ch.world.time
	ch.set_meta(LAST, now)
	var log: Array = ch.get_meta(LOG) if ch.has_meta(LOG) else []
	var keep := []
	var total := 0.0
	var other := 0.0
	for x in log:
		if float(x[0]) > now - 1.0:
			keep.append(x)
			total += float(x[1])
			if not bool(x[2]):
				other += float(x[1])
	var amt := float(ar.get("per_champion_hit", 2.0)) if from_champion else float(ar.get("per_hit", 1.0))
	var allow := minf(amt, float(ar.get("rate", 10.0)) - total)
	if not from_champion:
		allow = minf(allow, float(ar.get("rate_other", 5.0)) - other)
	if allow > 0.0:
		keep.append([now, allow, from_champion])
		_set_aura(ch, aura(ch) + allow)
	ch.set_meta(LOG, keep)


static func _item_stats(ch: Champion, st: Dictionary) -> void:
	var ar := _aura_rules(ch)
	if ar.is_empty():
		return
	var a := float(floori(aura(ch)))
	st["move_speed_uncapped"] = float(st.get("move_speed_uncapped", 0.0)) + a * float(ar.get("move_speed_per", 1.0))
	if a > float(ar.get("unstoppable_above", 1.0e9)):
		st["cc_immune"] = 1.0


static func _tick(ch: Champion, delta: float) -> void:
	var w = ch.world
	if w == null or ch.puppet:
		return
	if _world_id != w.get_instance_id():
		_world_id = w.get_instance_id()
		_sent = {}
	var ar := _aura_rules(ch)
	if not ar.is_empty():
		if ch.dead:
			if aura(ch) > 0.0:
				_set_aura(ch, 0.0)
		else:
			var last := float(ch.get_meta(LAST)) if ch.has_meta(LAST) else -1.0e9
			if float(w.time) - last >= float(ar.get("combat_time", 5.0)) and aura(ch) > 0.0:
				_set_aura(ch, aura(ch) - float(ar.get("decay", 3.0)) * delta)
	if not ar.is_empty() and int(ch.get_meta("leg_aura_applied", -1)) != floori(aura(ch)):
		ch.set_meta("leg_aura_applied", floori(aura(ch)))   # the counter also changes from JSON ("counter" effects)
		ch.stats_dirty = true
	_stat_sums(ch)
	_tick_sky(ch)
	_tick_windup(ch)
	_sync(ch)


## Host: "stat_sums" counters (R's damage and Q's empowered attack read them).
static func _stat_sums(ch: Champion) -> void:
	var r = ch.def.rules.get("stat_sums")
	if not (r is Dictionary):
		return
	var all := 0.0
	var bonus := 0.0
	for k in r.get("plain", []):
		var v := float(ch.stats.get(str(k), 0.0))
		all += v
		bonus += maxf(v - float(ch.base_stats.get(str(k), 0.0)), 0.0)
	for k in r.get("percent", []):
		var v := float(ch.stats.get(str(k), 0.0)) * 100.0
		all += v
		bonus += maxf(v - float(ch.base_stats.get(str(k), 0.0)) * 100.0, 0.0)
	ch.counters[str(r.get("all_counter", "stat_sum"))] = snappedf(all, 0.01)
	ch.counters[str(r.get("bonus_counter", "bonus_stat_sum"))] = snappedf(bonus, 0.01)


## Host: W's wind-up. Stuns and knockbacks already cancel a cast time; silence, taunt, sleep and suppression do too
## here (the leg's own player can't cancel it). The cooldown that was set at the cast stays (the full one).
static func _tick_windup(ch: Champion) -> void:
	if ch.casting == null or ch.casting.has("summoner"):
		return
	if not bool(ch.casting.ab.get("cc_interrupts", false)):
		return
	for t in ["silence", "taunt", "sleep", "suppress"]:
		if ch.has_status(t):
			if Game.debug_log:
				print("[kit] t=%.2f %s: %s interrupts the %s wind-up" % [ch.world.time, ch.display_name, t, str(ch.casting.ab.slot).to_upper()])
			ch._interrupted()
			return


## Host: counters and the passive badge for clients (GKit's "kit_slots" fx), and the overlay state.
static func _sync(ch: Champion) -> void:
	var counters := {}
	for k in ch.counters:
		counters[k] = roundf(float(ch.counters[k]))
	var badges := {"p": str(floori(aura(ch)))} if not _aura_rules(ch).is_empty() else {}
	ch.slot_badges = badges
	var d := {"v": ch.net_id, "o": ch.slot_offers, "m": ch.slot_marks, "b": badges, "c": counters}
	var key := str(d)
	if _sent.get(ch.net_id, "") != key and Game.world != null:
		_sent[ch.net_id] = key
		Game.world.fx("kit_slots", d)
	var ar := _aura_rules(ch)
	var st := {"c": ch.net_id, "sky": ch.has_meta(SKY), "unstop": not ar.is_empty() and aura(ch) > float(ar.get("unstoppable_above", 1.0e9))}
	if ch.has_meta(BEAM):
		var b: Dictionary = ch.get_meta(BEAM)
		st.beam = [snappedf(Vector2(b.dir).angle(), 0.01), roundf(float(b.len)), roundf(float(b.width))]
	var skey := "s" + str(st)
	var now: float = ch.world.time
	if st.has("beam") and now - float(ch.get_meta("leg_sync_t", -1.0)) < 0.1 and str(_sent.get(-ch.net_id, "")).contains("beam"):
		return   # while the beam turns, at most 10 updates a second
	if _sent.get(-ch.net_id, "") != skey and Game.world != null:
		ch.set_meta("leg_sync_t", now)
		_sent[-ch.net_id] = skey
		Game.world.fx("leg_state", st)


static func _tip_extra(ch: Champion, slot: String) -> String:
	if slot == "p" and not _aura_rules(ch).is_empty():
		return "Aura: %d / %d" % [floori(aura(ch)), int(_aura_rules(ch).get("max", 100))]
	return ""


# ----------------------------------------------------------- fading buff ---

static func _fading_buff_effect(e: Dictionary, ctx: Dictionary) -> void:
	var u := Effects._unit(e, ctx)
	if u == null:
		return
	fading_buff(u, str(e.get("id", "fading_buff")), str(e.get("stat", "move_speed_bonus")), Effects.num(e.get("amount"), ctx, 0.0),
		Effects.num(e.get("duration"), ctx, 1.0))


## A buff on `u` that adds `from` to `stat` and fades evenly to 0 over `total` seconds.
static func fading_buff(u: Unit, id: String, stat: String, from: float, total: float) -> void:
	if from == 0.0 or total <= 0.0 or u.world == null:
		return
	var serial := int(u.get_meta("leg_fade_" + id)) + 1 if u.has_meta("leg_fade_" + id) else 1
	u.set_meta("leg_fade_" + id, serial)
	_add_self(u, "buff", id, total, {"add": {stat: from}, "mult": {}})
	if Game.debug_log:
		print("[kit] t=%.2f %s gets %s +%s fading over %.2fs" % [u.world.time, u.display_name, stat, str(snappedf(from, 0.01)), total])
	_fade_step(u, id, stat, from, float(u.world.time) + total, total, serial)


static func _fade_step(u: Unit, id: String, stat: String, from: float, end: float, total: float, serial: int) -> void:
	if not is_instance_valid(u) or u.world == null or int(u.get_meta("leg_fade_" + id, 0)) != serial:
		return
	var s := u.find_status(id)
	if s.is_empty() or float(u.world.time) >= end:
		return
	s.add[stat] = from * clampf((end - float(u.world.time)) / total, 0.0, 1.0)
	u.stats_dirty = true
	var unit_id := u.get_instance_id()
	u.world.schedule(0.05, func() -> void: _fade_step(instance_from_id(unit_id) as Unit, id, stat, from, end, total, serial))


# ---------------------------------------------------------------- Q: drag ---

static func _drag_dash(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null or c.dead:
		return
	var dir: Vector2 = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var dist := Effects.num(e.get("distance"), ctx, 400.0)
	var speed := maxf(Effects.num(e.get("speed"), ctx, 1400.0), 50.0)
	c.start_dash(dir, dist, speed, {"phase_terrain": false, "drag": true}, Effects.sub(ctx))
	c.trigger("dash", c, c.global_position + dir * dist)
	var serial := int(c.get_meta(DRAG).get("serial", 0)) + 1 if c.has_meta(DRAG) else 1
	var st := {"serial": serial, "f": c.forced, "dir": dir, "e": e, "ctx": Effects.sub(ctx), "units": {}, "order": []}
	c.set_meta(DRAG, st)
	c.world.fx("legfx", {"k": "q", "c": c.net_id, "p": c.global_position, "dir": dir, "len": dist, "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s dashes %.0f (drags what it touches)" % [c.world.time, c.display_name, dist])
	_drag_step(c, serial)


static func _drag_step(c: Unit, serial: int) -> void:
	if not is_instance_valid(c) or not c.has_meta(DRAG):
		return
	var st: Dictionary = c.get_meta(DRAG)
	if int(st.serial) != serial:
		return
	var w = c.world
	var dir: Vector2 = st.dir
	var e: Dictionary = st.e
	var going: bool = not c.dead and c.forced != null and is_same(c.forced, st.f)
	if going:
		var grab := Effects.num(e.get("grab_radius"), st.ctx, c.radius + 10.0)
		for u in w.query(c.global_position, grab, c.team, "enemies", false, false):
			if u == c or st.units.has(u.net_id):
				continue
			var side: float = (u.global_position - c.global_position).dot(dir.orthogonal())
			st.units[u.net_id] = {"u": u, "side": clampf(side, -c.radius, c.radius)}
			st.order.append(u.net_id)
			if Game.debug_log:
				print("[kit] t=%.2f %s grabs %s" % [w.time, c.display_name, u.display_name])
		for id in st.order:
			var g: Dictionary = st.units[id]
			var u = g.u
			if not is_instance_valid(u) or u.dead or u.crowd_control_immune():
				continue
			u.knockback(Vector2.ZERO, 0.12)   # held: can't move, attack or cast while dragged
			var to: Vector2 = c.global_position + dir * (c.radius + u.radius + 4.0) + dir.orthogonal() * float(g.side)
			if not w.map.is_wall(to):   # pinned against a wall, it stays on this side of it
				u.global_position = to
		var caster_id := c.get_instance_id()
		w.schedule(0.0, func() -> void: _drag_step(instance_from_id(caster_id) as Unit, serial))
		return
	# The dash is over: fling everyone it dragged and hit them.
	c.remove_meta(DRAG)
	var ctx: Dictionary = st.ctx
	ctx.origin = c.global_position
	ctx.pos = c.global_position
	var push := Effects.num(e.get("push"), ctx, 300.0)
	var push_t := maxf(Effects.num(e.get("push_time"), ctx, 0.3), 0.05)
	var wall_mult := Effects.num(e.get("wall_mult"), ctx, 1.5)
	for id in st.order:
		var u = st.units[id].u
		if not is_instance_valid(u) or u.dead:
			continue
		if w.map.is_wall(u.global_position):
			u.global_position = w.map.nearest_open(u.global_position)
		if u.crowd_control_immune() or u.has_status("unstoppable") or c.dead:
			_drag_hit(c, u, e, ctx, 1.0, false)
			continue
		var from: Vector2 = u.global_position
		u.knockback(dir * push, push_t)
		Effects._cc_event("knockback", u, ctx)
		var caster_id := c.get_instance_id()
		var target_id: int = u.get_instance_id()
		w.schedule(push_t + 0.02, func() -> void:
			var target := instance_from_id(target_id) as Unit
			if not is_instance_valid(target) or target.dead:
				return
			var moved: float = target.global_position.distance_to(from)
			var walled: bool = moved < push * 0.85
			_drag_hit(instance_from_id(caster_id) as Unit, target, e, ctx, wall_mult if walled else 1.0, walled))
	if not c.dead:
		Effects.run(e.get("on_end", []), Effects.sub(ctx, {"target": c}))


static func _drag_hit(c: Unit, u: Unit, e: Dictionary, ctx: Dictionary, mult: float, walled: bool) -> void:
	if not is_instance_valid(c):
		return
	if Game.debug_log:
		print("[kit] t=%.2f %s lands%s" % [c.world.time, u.display_name, " in a wall (x%.2f damage)" % mult if walled else ""])
	if walled:
		c.world.fx("legfx", {"k": "wall", "c": c.net_id, "p": u.global_position, "team": c.team, "always": true})
	Effects.run(e.get("effects", []), Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": c.global_position,
		"rank_mult": float(ctx.get("rank_mult", 1.0)) * mult}))


# -------------------------------------------------------------- W: the sky ---

static func in_sky(u: Unit) -> bool:
	return is_instance_valid(u) and u.has_meta(SKY)


static func _sky_jump(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null or c.dead:
		return
	var w = c.world
	var wait := Effects.num(e.get("wait"), ctx, 6.0)
	var serial := int(c.get_meta(SKY).get("serial", 0)) + 1 if c.has_meta(SKY) else 1
	c.set_meta(SKY, {"serial": serial, "origin": c.global_position, "start": float(w.time), "wait": wait, "phase": "up", "e": e,
		"ctx": Effects.sub(ctx)})
	var hold := wait + 2.0
	_add_self(c, "mark", SKY_MARK, wait + 0.5)
	_add_self(c, "untargetable", "leg_sky_u", hold)
	_add_self(c, "invulnerable", "leg_sky_i", hold)
	_add_self(c, "stealth", "leg_sky_s", hold)
	_lock(c, "leg_sky", hold, ["q", "e", "r"])
	w.fx("legfx", {"k": "jump", "c": c.net_id, "p": c.global_position, "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s jumps into the sky (picks a spot within %.1fs)" % [w.time, c.display_name, wait])


static func _tick_sky(ch: Champion) -> void:
	if not ch.has_meta(SKY):
		return
	var st: Dictionary = ch.get_meta(SKY)
	if str(st.phase) != "up":
		return
	var w = ch.world
	var now: float = w.time
	if ch.dead:
		_end_sky(ch)
		return
	if now - float(st.start) >= float(st.wait):
		if Game.debug_log:
			print("[kit] t=%.2f %s picked no spot: drops back where it jumped" % [now, ch.display_name])
		_drop(ch, st.origin)
		return
	# Bots pick a spot after a moment: the nearest enemy champion, else back where they jumped.
	if ch.is_bot and now - float(st.start) >= 0.8:
		var best: Unit = null
		var bd := 1.0e9
		for c in w.champions.values():
			if c.team != ch.team and c.team <= 1 and not c.dead and c.targetable() and c.visible_to(ch.team):
				var d: float = c.global_position.distance_to(Vector2(st.origin))
				if d < bd:
					bd = d
					best = c
		_drop(ch, best.global_position if best != null else Vector2(st.origin))


## "sky_drop" (the recast): drop at the aimed point.
static func _sky_drop(_e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null or not c.has_meta(SKY):
		return
	_drop(c, Vector2(ctx.get("pos", c.global_position)))


static func _drop(c: Unit, at: Vector2) -> void:
	var st: Dictionary = c.get_meta(SKY)
	if str(st.phase) != "up":
		return
	var w = c.world
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var p: Vector2 = w.map.clamp_inside(at)
	if w.map.is_wall(p):
		p = w.map.nearest_open(p)
	st.phase = "down"
	c.remove_status_id(SKY_MARK)
	var warn := Effects.num(e.get("warn"), ctx, 0.4)
	var r := Effects.num(e.get("radius"), ctx, 350.0)
	w.fx("telegraph", {"pos": p, "radius": r, "color": Color(1.0, 0.85, 0.6), "dur": warn, "angle": 360.0, "inner": 0.0,
		"dir": Vector2.RIGHT, "team": c.team, "always": true})
	w.fx("legfx", {"k": "fall", "c": c.net_id, "p": p, "r": r, "dur": warn, "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s falls toward %s (%.0f from the jump), warning %.2fs" % [w.time, c.display_name, str(p.round()),
			p.distance_to(Vector2(st.origin)), warn])
	var serial := int(st.serial)
	var caster_id := c.get_instance_id()
	w.schedule(warn, func() -> void: _land(instance_from_id(caster_id) as Unit, serial, p))


static func _land(c: Unit, serial: int, p: Vector2) -> void:
	if not is_instance_valid(c) or not c.has_meta(SKY):
		return
	var st: Dictionary = c.get_meta(SKY)
	if int(st.serial) != serial:
		return
	var w = c.world
	_end_sky(c)
	if c.dead:
		return
	c.teleport(p)
	c._settle_on_open_ground()
	var ctx: Dictionary = st.ctx
	ctx.pos = c.global_position
	ctx.origin = c.global_position
	w.fx("legfx", {"k": "land", "c": c.net_id, "p": c.global_position, "r": Effects.num(st.e.get("radius"), ctx, 350.0), "team": c.team, "always": true})
	if Game.debug_log:
		print("[kit] t=%.2f %s lands at %s" % [w.time, c.display_name, str(c.global_position.round())])
	Effects.run(st.e.get("land", []), ctx)


static func _end_sky(c: Unit) -> void:
	c.remove_meta(SKY)
	c.remove_status_id(SKY_MARK)
	for x in ["leg_sky_u", "leg_sky_i", "leg_sky_s"]:
		c.remove_status_id(x)
	_unlock(c, "leg_sky", ["q", "e", "r"])


# ---------------------------------------------------------- E: aura tiers ---

static func _spend_tier(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var t = ctx.get("target")
	if not (c is Champion) or not (t is Unit):
		return
	var id := str(e.get("counter", aura_id(c)))
	var have := float(c.counters.get(id, 0.0))
	var can := have
	if t.is_structure and e.has("structure_max"):
		can = minf(can, Effects.num(e.structure_max, ctx, can))
	var best = null
	for tier in e.get("tiers", []):
		if not (tier is Dictionary):
			continue
		var cost := Effects.num(tier.get("cost"), ctx, 0.0)
		if cost <= can + 0.0001 and (best == null or cost > float(best.cost)):
			best = {"cost": cost, "effects": tier.get("effects", [])}
	if best == null:
		return
	var cost: float = best.cost
	if id == aura_id(c):
		_set_aura(c, have - cost)
	else:
		c.counters[id] = have - cost
	if Game.debug_log:
		print("[kit] t=%.2f %s spends %.0f %s (had %.1f) on %s" % [c.world.time, c.display_name, cost, id, have, t.display_name])
	c.world.fx("legfx", {"k": "kick", "c": c.net_id, "p": t.global_position, "n": int(cost), "dir": Vector2(ctx.get("dir", Vector2.RIGHT)),
		"team": c.team, "always": true})
	Effects.run(best.effects, Effects.sub(ctx, {"tier": cost}))


static func _execute(e: Dictionary, ctx: Dictionary) -> void:
	var u := Effects._unit(e, ctx)
	var c := Effects._caster(ctx)
	if u == null or u.is_structure or Effects._blocked(u, ctx):
		return
	var no_revive := bool(e.get("no_revive", false))
	if no_revive:
		u.set_meta("no_revive", true)
	var amount: float = u.hp + u.shield + 1.0
	if Game.debug_log:
		print("[kit] t=%.2f %s is executed%s" % [u.world.time, u.display_name, " (no revive)" if no_revive else ""])
	u.take_damage(amount, c, "true", {"raw": true, "ability": str(ctx.get("src_slot", "")), "vfx": str(e.get("vfx", "slash")),
		"col": Effects._color(e, ctx, Color(1, 1, 1)), "cast": int(ctx.get("cast_id", 0))})
	if is_instance_valid(u) and u.has_meta("no_revive"):
		u.remove_meta("no_revive")


# ----------------------------------------------------------- R: the beam ---

static func _turning_beam(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null or c.dead:
		return
	var w = c.world
	var dur := Effects.num(e.get("duration"), ctx, 2.0)
	if dur <= 0.0:
		return
	var serial := int(c.get_meta(BEAM).get("serial", 0)) + 1 if c.has_meta(BEAM) else 1
	var st := {"serial": serial, "end": float(w.time) + dur, "next": float(w.time), "dir": Vector2(ctx.get("dir", Vector2.RIGHT)).normalized(),
		"len": Effects.num(e.get("length"), ctx, 1000.0), "width": Effects.num(e.get("width"), ctx, 150.0),
		"dps": Effects.num(e.get("dps"), ctx, 100.0), "interval": maxf(Effects.num(e.get("interval"), ctx, 0.25), 0.05),
		"turn": deg_to_rad(Effects.num(e.get("turn_rate"), ctx, 50.0)), "last": float(w.time), "e": e, "ctx": Effects.sub(ctx)}
	c.set_meta(BEAM, st)
	_lock(c, "leg_beam", dur + 0.1, ["q", "w", "e"])
	if Game.debug_log:
		print("[kit] t=%.2f %s fires a beam: %.2fs, length %.0f, width %.0f, %.1f damage per second" % [w.time, c.display_name, dur,
			float(st.len), float(st.width), float(st.dps)])
	_beam_step(c, serial)


static func _beam_aim(c: Unit, st: Dictionary) -> Vector2:
	var p: Vector2 = c.global_position + Vector2(st.dir) * 100.0
	if c is Champion and c.is_bot:
		var best: Unit = null
		var bd := float(st.len) * 1.3
		for u in c.world.champions.values():
			if u.team != c.team and u.team <= 1 and not u.dead and u.targetable() and u.visible_to(c.team):
				var d: float = u.global_position.distance_to(c.global_position)
				if d < bd:
					bd = d
					best = u
		if best != null:
			p = best.global_position
	elif c is Champion and c.cursor_pos.is_finite():
		p = c.cursor_pos
	return p


static func _beam_step(c: Unit, serial: int) -> void:
	if not is_instance_valid(c) or not c.has_meta(BEAM):
		return
	var st: Dictionary = c.get_meta(BEAM)
	if int(st.serial) != serial:
		return
	var w = c.world
	var now: float = w.time
	var e: Dictionary = st.e
	var cut := ""
	for t in e.get("interrupt", BEAM_CUT):
		if c.has_status(str(t)):
			cut = str(t)
	if c.forced != null and not c.forced.dash:
		cut = "knockup"
	if c.dead or cut != "" or now >= float(st.end) - 0.0001:
		c.remove_meta(BEAM)
		_unlock(c, "leg_beam", ["q", "w", "e"])
		if Game.debug_log:
			print("[kit] t=%.2f %s: the beam ends%s" % [now, c.display_name, " (%s)" % cut if cut != "" else ""])
		return
	# Turn slowly toward the cursor.
	var dt := now - float(st.last)
	st.last = now
	var want := (_beam_aim(c, st) - c.global_position)
	if want.length() > 5.0:
		var cur: Vector2 = st.dir
		var diff := cur.angle_to(want)
		var step: float = float(st.turn) * dt
		st.dir = cur.rotated(clampf(diff, -step, step))
	c.face(c.global_position + Vector2(st.dir) * 50.0)
	if now >= float(st.next) - 0.0001:
		st.next = float(st.next) + float(st.interval)
		var from: Vector2 = c.global_position
		var to: Vector2 = from + Vector2(st.dir) * float(st.len)
		var amt: float = float(st.dps) * float(st.interval)
		var ctx: Dictionary = st.ctx
		for u in w.query_line(from, to, float(st.width) * 0.5, c.team, str(e.get("affects", "enemies")), bool(e.get("hits_structures", false))):
			Effects.run([{"type": "damage", "amount": amt, "damage_type": str(e.get("damage_type", "true")), "vfx": "none",
				"color": e.get("color", "#ffffff")}], Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": from, "aoe": true}))
	var caster_id := c.get_instance_id()
	w.schedule(0.0, func() -> void: _beam_step(instance_from_id(caster_id) as Unit, serial))


static func beaming(u: Unit) -> bool:
	return is_instance_valid(u) and u.has_meta(BEAM)


# ------------------------------------------------------------------- vfx ---

static func _vfx(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var w = Game.world
	if w == null:
		return
	var d := {"k": str(e.get("fx", "")), "c": c.net_id if c != null else 0, "p": Effects._pos(e.get("at", "self"), ctx),
		"dir": Vector2(ctx.get("dir", Vector2.RIGHT)), "team": int(ctx.get("team", 0)), "always": true}
	for k in e:
		if not k in ["type", "fx", "at"]:
			d[k] = Effects.num(e[k], ctx, 0.0) if (e[k] is float or e[k] is int or (e[k] is String and not str(e[k]).begins_with("#"))) else e[k]
	w.fx("legfx", d)
