class_name WynnKit
extends RefCounted
## Character kit (see Kits) for Wynn the Wise (characters/wynn). Everything here is generic: any character
## can use the effect type and the "rules" keys below.
##
## Effect type "channel" (Wynn's W and R): the caster stands still and channels.
##   {"type": "channel", "id": "wynn_calm", "interval": 0.5, "duration": 0, "first_tick": true,
##    "tick_cost": [20, 25, 30, 35, 40], "effects": [...], "on_end": [...],
##    "hold": "status id", "drag": {"speed": 150}, "bot_stop": "<expression>"}
##   - While it runs the caster has a `busy` status with the channel's `id` (can't move, attack or cast), so a
##     recast with "status": id follows it and the ability's cooldown starts when the channel ends.
##   - `effects` run every `interval` seconds with the cast's context (target = the cast's target). With
##     `first_tick` (default true) the first tick happens at once and is paid by the ability's own cost; every
##     later tick costs `tick_cost` mana and the channel ends when the mana runs out.
##   - `duration` 0 = no time limit. Otherwise it ends after duration / interval ticks.
##   - It ends early when the player gives any order (move, attack, stop, cast, item, summoner, ward, recall);
##     casting the channel's own slot again only stops it. Stuns (and suppression), silences, taunts,
##     knockbacks, pulls and knockups end it too, and so does death.
##   - `hold`: ends as soon as the target no longer has the caster's status with that id (or dies).
##   - `drag` {speed}: the target is moved toward the caster's cursor at `speed` units/s (walls stop it).
##     Needs "rules": {"track_cursor": true} so clients send their cursor; bots drag toward themselves.
##   - `bot_stop`: for bots, an expression checked every tick after the first; true ends the channel.
##   - `on_end` runs whenever it ends (`end_reason` tells why: done, mana, order, recast, cc, target, death).
##
## "rules" keys:
##   "ally_speed": {"range": 2000, "angle": 60, "healthy": [0.10, 0.30], "max": [0.50, 1.00], "full_at": 0.33}
##       moving toward an allied champion within `range` (inside `angle` degrees of the movement) gives move
##       speed: `healthy` while the ally is at full health, rising evenly as it loses health to `max` at
##       `full_at` health or below. Pairs are [level 1, level 18], growing evenly with level. Only the best
##       ally counts. The current bonus can be read in expressions as counter('ally_speed') (x100).
##   "bot_skip": ["e"]       bots never cast these slots (Wynn's 5s global teleport)
##   "bot_gate": {"w": "<expression>"}   bots' generic logic may only cast the slot while the expression is true
##                           (character routines in CharBot can still cast it with CharBot.cast_gated)
##   "track_cursor": true    (engine, see World) clients send their cursor; read as Champion.cursor_pos

const STEP := 0.1

static var _st := {}          # champion net_id -> per-champion kit state
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("channel", func(e: Dictionary, ctx: Dictionary) -> void: start_channel(e, ctx))
	# Wynn's VFX layer (scripts/vfx/wynn_fx.gd): fx kind "wfx" from her JSON (kit_fx effects) and "hit" events
	# (rules.fx_events), plus the projectile looks of her basic attack and Q.
	Kits.add_fx("wfx", func(w: World, d: Dictionary) -> void: WynnFx.play(w, d))
	WynnFx.register_looks()


static func install(ch: Champion) -> void:
	var r: Dictionary = rules(ch)
	var channels: bool = str(ch.def.get("abilities", {})).contains("\"channel\"")
	if not (r.has("ally_speed") or r.has("bot_skip") or channels):
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool: return on_command(c, cmd, args)
	ch.hooks["unit_died"] = func(c: Champion, u, _killer) -> void: on_unit_died(c, u)
	if r.has("ally_speed"):
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, _mult: Dictionary, _res: Dictionary) -> void: item_stats(c, st)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func rules(u) -> Dictionary:
	if is_instance_valid(u) and u is Champion:
		var r = u.def.get("rules")
		if r is Dictionary:
			return r
	return {}


static func _check_world() -> void:
	var w = Game.world
	var id: int = w.get_instance_id() if w != null else 0
	if id != _world_id:
		_world_id = id
		_st = {}


static func _state(ch: Champion) -> Dictionary:
	_check_world()
	if not _st.has(ch.net_id):
		_st[ch.net_id] = {"t": 0.0, "speed": 0.0, "ch": {}}
	return _st[ch.net_id]


static func _log(text: String) -> void:
	if Game.debug_log and Game.world != null:
		print("[kit] t=%.2f %s" % [Game.world.time, text])


# ------------------------------------------------------------------- tick ---

## Host, every frame.
static func tick(ch: Champion, delta: float) -> void:
	var r: Dictionary = rules(ch)
	var s := _state(ch)
	if not (s.ch as Dictionary).is_empty():
		_tick_channel(ch, s, delta)
	var sk = r.get("bot_skip")
	if sk is Array:
		for slot in sk:
			if ch.is_bot:
				ch.disabled_slots[str(slot)] = true
			else:
				ch.disabled_slots.erase(str(slot))
	var bg = r.get("bot_gate")
	if bg is Dictionary and ch.is_bot:
		var chan_slot := str((s.ch as Dictionary).get("slot", ""))
		for slot in bg:
			var sl := str(slot)
			var ok := sl == chan_slot or Effects.num(bg[slot], {"caster": ch, "target": ch, "rank": int(ch.ranks.get(sl, 1))}, 1.0) != 0.0
			if ok:
				ch.disabled_slots.erase(sl)
			else:
				ch.disabled_slots[sl] = true
	var a = r.get("ally_speed")
	if a is Dictionary:
		s.t = float(s.t) - delta
		if float(s.t) <= 0.0:
			s.t = STEP
			_ally_speed(ch, a, s)


# -------------------------------------------------------------- passive ---

## A [level 1, level 18] pair (or a plain number) at the champion's level.
static func _by_level(v, ch: Champion, def: float) -> float:
	var f := clampf((ch.level - 1) / 17.0, 0.0, 1.0)
	if v is Array and v.size() >= 2:
		return lerpf(float(v[0]), float(v[1]), f)
	if v is float or v is int:
		return float(v)
	return def


## The move speed bonus for moving toward the best allied champion right now (0 when not moving toward one).
static func ally_speed_bonus(ch: Champion, a: Dictionary) -> float:
	var w = Game.world
	if w == null or ch.dead or ch.velocity.length() < 10.0:
		return 0.0
	var dir: Vector2 = ch.velocity.normalized()
	var lim := cos(deg_to_rad(float(a.get("angle", 60.0))))
	var rng := float(a.get("range", 2000.0))
	var lo := _by_level(a.get("healthy"), ch, 0.1)
	var hi := _by_level(a.get("max"), ch, 0.5)
	var full := clampf(float(a.get("full_at", 0.33)), 0.0, 0.99)
	var best := 0.0
	for u in w.units:
		if not (u is Champion) or u == ch or u.dead or u.team != ch.team:
			continue
		var to: Vector2 = u.global_position - ch.global_position
		if to.length() > rng or to.length() < 1.0 or dir.dot(to.normalized()) < lim:
			continue
		var hpf := clampf(u.hp / maxf(u.stats.max_hp, 1.0), 0.0, 1.0)
		var f := clampf((1.0 - hpf) / (1.0 - full), 0.0, 1.0)
		best = maxf(best, lerpf(lo, hi, f))
	return best


static func _ally_speed(ch: Champion, a: Dictionary, s: Dictionary) -> void:
	var b := ally_speed_bonus(ch, a)
	if absf(b - float(s.speed)) > 0.0005:
		s.speed = b
		ch.stats_dirty = true
		ch.counters["ally_speed"] = roundf(b * 100.0)


## The "item_stats" hook: the passive's move speed.
static func item_stats(ch: Champion, st: Dictionary) -> void:
	var b := float(_state(ch).get("speed", 0.0))
	if b > 0.0 and not ch.dead:
		st.move_speed_bonus = float(st.get("move_speed_bonus", 0.0)) + b


# -------------------------------------------------------------- channel ---

static func start_channel(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var s := _state(c)
	if not (s.ch as Dictionary).is_empty():
		_end(c, s, "replaced")
	var id := str(e.get("id", "channel"))
	var dur := maxf(Effects.num(e.get("duration"), ctx, 0.0), 0.0)
	var iv := maxf(Effects.num(e.get("interval"), ctx, 0.5), 0.05)
	var first := bool(e.get("first_tick", true))
	var cctx := Effects.sub(ctx)
	var chan := {"e": e, "ctx": cctx, "id": id, "iv": iv, "t": iv, "ticks": 0, "paid_first": first,
		"max": roundi(dur / iv) + (1 if first else 0) if dur > 0.0 else 0, "target": ctx.get("target"),
		"hold": str(e.get("hold", "")), "slot": str(ctx.get("src_slot", ""))}
	s.ch = chan
	c.move_goal = null
	c.amove = null
	c.attack_target = null
	c.pending_cast = null
	c.path = PackedVector2Array()
	Effects.run([{"type": "busy", "target": "self", "id": id, "duration": dur + 0.5 if dur > 0.0 else 1.0e6}], ctx)
	_log("%s starts channel %s (%s)" % [c.display_name, id, "until stopped" if dur <= 0.0 else "%.2fs" % dur])
	if first:
		chan.t = 0.0
		_tick_channel(c, s, 0.0)


static func _tick_channel(c: Champion, s: Dictionary, delta: float) -> void:
	var chan: Dictionary = s.ch
	if c.dead:
		_end(c, s, "death")
		return
	if c.find_status(str(chan.id), c).is_empty():
		_end(c, s, "removed")
		return
	if _cc_broken(c):
		_end(c, s, "cc")
		return
	var tgt = chan.target
	if str(chan.hold) != "":
		if not (is_instance_valid(tgt) and tgt is Unit) or tgt.dead or tgt.find_status(str(chan.hold), c).is_empty():
			_end(c, s, "target")
			return
	var e: Dictionary = chan.e
	if e.get("drag") is Dictionary and is_instance_valid(tgt) and tgt is Unit and tgt != c and not tgt.dead:
		_drag(c, tgt, e.drag, chan.ctx, delta)
	chan.t = float(chan.t) - delta
	while float(chan.t) <= 0.0001 and (int(chan.max) == 0 or int(chan.ticks) < int(chan.max)):
		chan.t = float(chan.t) + float(chan.iv)
		if not _tick_once(c, s, chan):
			return
	if int(chan.max) > 0 and int(chan.ticks) >= int(chan.max):
		_end(c, s, "done")


## One tick: pay, maybe let a bot stop, run the effects. False when the channel ended.
static func _tick_once(c: Champion, s: Dictionary, chan: Dictionary) -> bool:
	var e: Dictionary = chan.e
	var ctx: Dictionary = chan.ctx
	var first: bool = int(chan.ticks) == 0 and bool(chan.paid_first)
	if not first:
		if c.is_bot and e.has("bot_stop") and Effects.num(e.bot_stop, ctx, 0.0) != 0.0:
			_end(c, s, "bot")
			return false
		var cost := maxf(Effects.num(e.get("tick_cost"), ctx, 0.0), 0.0)
		if cost > 0.0 and c.uses_mana() and not c.world.urf:
			if c.mana < cost:
				_end(c, s, "mana")
				return false
			c.mana -= cost
	chan.ticks = int(chan.ticks) + 1
	ctx.origin = c.global_position
	if is_same(ctx.get("target"), c):
		ctx.pos = c.global_position
	Effects.run(e.get("effects"), Effects.sub(ctx, {"i": int(chan.ticks) - 1}))
	return not (s.ch as Dictionary).is_empty()


static func _cc_broken(c: Champion) -> bool:
	if c.has_status("stun") or c.has_status("silence") or c.has_status("taunt") or c.has_status("stasis"):
		return true
	return c.forced != null and not bool(c.forced.get("dash", false))


static func _drag(c: Champion, u: Unit, dr: Dictionary, ctx: Dictionary, delta: float) -> void:
	if u.is_structure or u.has_status("unstoppable") or u.crowd_control_immune() or delta <= 0.0:
		return
	var goal: Vector2 = c.cursor_pos if not c.is_bot and c.cursor_pos.is_finite() else c.global_position
	var to: Vector2 = goal - u.global_position
	var step := minf(maxf(Effects.num(dr.get("speed"), ctx, 150.0), 0.0) * delta, to.length())
	if step < 0.05:
		return
	u.move_and_collide(to.normalized() * step)   # terrain stops it (no dragging through walls)


static func _end(c: Champion, s: Dictionary, why: String) -> void:
	var chan: Dictionary = s.ch
	if chan.is_empty():
		return
	s.ch = {}
	c.remove_status_id(str(chan.id), c)
	_log("%s ends channel %s after %d ticks (%s)" % [c.display_name, chan.id, int(chan.ticks), why])
	var e: Dictionary = chan.e
	if e.get("on_end") is Array:
		Effects.run(e.on_end, Effects.sub(chan.ctx, {"end_reason": why}))


## The "command" hook: any order ends a channel. Casting the channel's own slot only stops it.
static func on_command(c: Champion, cmd: String, args: Array) -> bool:
	var s := _state(c)
	var chan: Dictionary = s.ch
	if chan.is_empty():
		return false
	# Bots don't break their own timed channel (Wynn's R) with routine orders; they still flee when low.
	if c.is_bot and int(chan.max) > 0 and cmd in ["move", "attack", "amove", "stop"] and c.hp > c.stats.max_hp * 0.25:
		return true
	match cmd:
		"move", "attack", "amove", "stop", "item", "summoner", "trinket", "recall":
			_end(c, s, "order")
		"steer":
			if args.size() > 0 and args[0] is Vector2 and args[0] != Vector2.ZERO:
				_end(c, s, "order")
		"cast":
			if args.size() > 0 and str(args[0]) == str(chan.slot):
				_end(c, s, "recast")
				return true
			_end(c, s, "order")
	return false


## The "unit_died" hook: the channel ends when its caster dies (its target dying is caught by `hold`).
static func on_unit_died(c: Champion, u) -> void:
	if u == c:
		_end(c, _state(c), "death")
