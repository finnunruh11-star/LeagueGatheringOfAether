class_name YareliKit
extends RefCounted
## Character kit (see Kits) for Yareli (characters/yareli), a marksman who rides a hover-board, Merulina.
## Every number is in her character.json: the persistent rules under "rules": {"yareli": {...}}, the ability
## numbers on the effects themselves. Drawing and sound live in scripts/vfx/yareli_fx.gd (YareliFx).
##
## "rules": {"yareli": {
##     "flow":     {build, linger, crit, speed}     Critical Flow: `build` seconds of real movement (her position
##                 changing by at least `speed` units/s) give `crit` critical strike chance; it lasts while she keeps
##                 moving and `linger` seconds after she stops
##     "guardian": {attack_speed, duration, heal {minion, siege, monster, large, epic, champion}}   Merulina Guardian:
##                 an enemy carrying her "sea_snare" mark is taken down
##     "charge":   {max, min, decay_after, decay, gain {champion, large, minion, monster, structure}}   Toxocyst charge
##     "board":    {accel [from standstill, at top speed], brake, arrive, overspeed, turn [at standstill, at top
##                 speed] (rad/s), turn_free (rad/s that cost no speed), turn_drag (share of speed lost per radian
##                 beyond that), carve_floor (share of top speed turning never goes below), leash}   how she handles
## }}
## Effect types (usable in her JSON):
##   yareli_hit       {}   her basic attack landing: Toxocyst charge
##   yareli_overdrive {shots_per_charge, fire_rate, duration, damage_mult, shot_speed, ricochet {range, ratio, speed}}
##                    Q: spends the charge on ability shots that replace her basic attacks
##   yareli_mount     {health, health_ratio, redirect, move_speed, cooldown}   W: summons and mounts Merulina
##   yareli_dismount  {}   W again: dismisses her (the cooldown is the ability's own)
##   yareli_bubble    {travel, min_travel, detect, hover, radius, launch_speed, chase_start, chase_accel, chase_speed,
##                    chase_time, leash, on_hit}   E: a YareliBubble
##   yareli_riptide   {radius, end_radius, ease, warn, pull, pull_speed [start, end], rest, effects}   R: a YareliVortex that
##                    contracts from `radius` to `end_radius` while its pull grows; `effects` hit inside `end_radius`
##   yareli_fx        {k, at}   one YareliFx event ("at": "self" / "target" / "pos")
## Hooks it installs: tick, move (the board's momentum and shooting while it glides), command (a move order while
## riding keeps the attack target), cast_slot, absorb_damage (Merulina takes her share), attack_start,
## attack_replace and attack_delivery (shooting), unit_died (Guardian, and her own death), ability_variant (W turns into
## "Dismiss Merulina"), sprite_form ("mounted"), move_clip, show_windup, draw, hud, tip_extra.

const META := "yareli"                 # host: her kit state (see _state)
const MARK := "sea_snare"              # the mark Sea Snares leaves (a "mark" effect with this id)
const RIDE := "merulina_ride"          # buff: the mounted move speed
const OVERDRIVE := "toxocyst_overdrive"
const GUARDIAN := "merulina_guardian"
const FLOW := "critical_flow"
const CHARGE := "yareli_charge"        # counter: her Toxocyst charge (Q's "requires" reads it)
const TOXO_LOOK := "yareli_toxo"
const OVERDRIVE_ON_HIT_EVERY := 8
const WATER := Color("4fd6e8")
const TOXO := Color("ff4f7a")
const FLOW_SLACK := 0.05               # a hitch this short does not count as stopping while Critical Flow builds
const FIRE_SLACK := 150.0              # a shot that is already winding up still leaves if the target got this far out of reach
const AIM_YAW := 30.0                  # degrees the board may be shown yawed off its heading to line a riding shot up
const SYNC_EVERY := 0.1
const BOT_STEP := 0.25

static var _views := {}                # clients: her net id -> the last "y_state" event
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("yareli_hit", func(_e: Dictionary, ctx: Dictionary) -> void: _hit_effect(ctx))
	Kits.add_effect("yareli_overdrive", func(e: Dictionary, ctx: Dictionary) -> void: _overdrive_effect(e, ctx))
	Kits.add_effect("yareli_overdrive_hit", func(e: Dictionary, ctx: Dictionary) -> void: _overdrive_hit(e, ctx))
	Kits.add_effect("yareli_mount", func(e: Dictionary, ctx: Dictionary) -> void: _mount_effect(e, ctx))
	Kits.add_effect("yareli_dismount", func(_e: Dictionary, ctx: Dictionary) -> void: _dismount_effect(ctx))
	Kits.add_effect("yareli_bubble", func(e: Dictionary, ctx: Dictionary) -> void: _bubble_effect(e, ctx))
	Kits.add_effect("yareli_riptide", func(e: Dictionary, ctx: Dictionary) -> void: _riptide_effect(e, ctx))
	Kits.add_effect("yareli_fx", func(e: Dictionary, ctx: Dictionary) -> void: _fx_effect(e, ctx))
	Kits.add_entity("yareli_bubble", YareliBubble)
	Kits.add_entity("yareli_vortex", YareliVortex)
	Kits.add_fx("yfx", func(w: World, d: Dictionary) -> void: YareliFx.play(w, d))
	Kits.add_fx("y_state", func(w: World, d: Dictionary) -> void: _apply_state(w, d))
	Kits.add_look("yareli_shot", func(p: Projectile, n: Node2D, lit: bool) -> void: YareliFx.draw_shot(p, n, lit, "shot"))
	Kits.add_look(TOXO_LOOK, func(p: Projectile, n: Node2D, lit: bool) -> void: YareliFx.draw_shot(p, n, lit, "toxo"))
	Kits.add_look("yareli_rico", func(p: Projectile, n: Node2D, lit: bool) -> void: YareliFx.draw_shot(p, n, lit, "rico"))
	Kits.add_indicator("yareli_snare", func(n: Node2D, c: Champion, ab: Dictionary, ctx: Dictionary, mouse: Vector2, col: Color) -> void:
		YareliFx.draw_snare_indicator(n, c, ab, ctx, mouse, col))


static func install(ch: Champion) -> void:
	if not is_yareli(ch):
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)
	ch.hooks["move"] = func(c: Champion, delta: float) -> bool: return _move(c, delta)
	ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool: return _command(c, cmd, args)
	ch.hooks["cast_slot"] = func(c: Champion, slot: String, aim: Vector2, tid: int) -> int: return _cast_slot(c, slot, aim, tid)
	ch.hooks["absorb_damage"] = func(u: Unit, src, amount: float, dtype: String, hit: Dictionary) -> float:
		return _absorb(u, src, amount, dtype, hit)
	ch.hooks["attack_start"] = func(c: Champion, t: Unit) -> bool: return _start_overdrive_shot(c, t)
	ch.hooks["attack_replace"] = func(c: Champion, t: Unit) -> bool: return _fire_overdrive_shot(c, t)
	ch.hooks["attack_delivery"] = func(c: Champion, t: Unit, _dmg: float, _crit: bool, _a: Dictionary, _pierce: bool) -> bool:
		_shot_fx(c, t, _state(c), false)
		return false
	ch.hooks["unit_died"] = func(c: Champion, u: Unit, killer) -> void: _unit_died(c, u, killer)
	ch.hooks["ability_variant"] = func(c: Champion, slot: String) -> String:
		return "mounted" if slot == "w" and bool(view(c).get("mounted", false)) else ""
	ch.hooks["sprite_form"] = func(u: Unit) -> String: return sprite_form(u)
	ch.hooks["move_clip"] = func(u: Unit) -> String: return YareliFx.move_clip(u)
	ch.hooks["show_windup"] = func(u: Unit) -> bool: return u.anim != Unit.ANIM_ATTACK
	ch.hooks["draw"] = func(c: Champion, n: Node2D) -> void: YareliFx.draw_overlay(c, n)
	ch.hooks["hud"] = func(c: Champion, n: Control) -> void: YareliFx.draw_hud(c, n)
	ch.hooks["tip_extra"] = func(c: Champion, slot: String, _expanded: bool) -> String: return _tip(c, slot)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ helpers ---

static func is_yareli(u) -> bool:
	if not (u is Champion):
		return false
	var r = u.def.get("rules")
	return r is Dictionary and r.get("yareli") is Dictionary


## A number of her rules: "rules": {"yareli": {group: {key: value}}}.
static func _r(ch: Champion, group: String, key: String, fallback: float) -> float:
	var g = ch.def.rules.yareli.get(group)
	if g is Dictionary and (g.get(key) is float or g.get(key) is int):
		return float(g[key])
	return fallback


## A pair of numbers of her rules ([low, high]).
static func _pair(ch: Champion, group: String, key: String, low: float, high: float) -> Vector2:
	var g = ch.def.rules.yareli.get(group)
	if g is Dictionary and g.get(key) is Array and (g[key] as Array).size() >= 2:
		return Vector2(float(g[key][0]), float(g[key][1]))
	return Vector2(low, high)


## Host: everything the kit remembers about her.
static func _state(ch: Champion) -> Dictionary:
	if not ch.has_meta(META):
		ch.set_meta(META, {
			"mounted": false, "mounted_at": -100.0, "board_hp": 0.0, "board_max": 0.0, "ride": {},
			"vel": Vector2.ZERO, "chasing": false, "stuck": 0.0,
			"last_pos": ch.global_position, "move_t": 0.0, "still_t": 0.0, "flow": false,
			"charge": 0.0, "last_hit": -100.0, "serial": 0,
			"shots": 0, "shots_max": 0, "over_until": 0.0, "over": {},
			"guard_until": 0.0, "guards": 0, "guard_seen": {},
			"died_mounted": false, "snared": {},
			"strafe": false, "best": INF, "left_at": -100.0, "aim": Vector2.INF, "aim_tid": 0, "hand": 0, "aim_face": 0.0, "aim_until": -100.0,
			"board_sfx": -100.0, "sync_key": "", "sync_t": -100.0, "bot_t": 0.0,
		})
	return ch.get_meta(META)


static func _key(ch: Unit, id: String) -> String:
	return "%d:%s" % [ch.net_id, id]


## The Yareli a cast or hit belongs to (null for anyone else, so her effects are safe in other characters' JSON).
static func _yareli(ctx: Dictionary) -> Champion:
	var c := Effects._champ(ctx)
	return c if is_yareli(c) else null


static func _fx(ch: Unit, kind: String, extra := {}) -> void:
	if ch.world == null:
		return
	var d := {"k": kind, "c": ch.net_id, "p": ch.global_position, "team": ch.team}
	d.merge(extra, true)
	ch.world.fx("yfx", d)


static func _sound(ch: Unit, sound: String, volume := -10.0, at = null, pitch_var := 0.05) -> void:
	if ch.world == null:
		return
	ch.world.fx("sound", {"char": ch.char_id, "file": "sfx/%s.wav" % sound, "pos": at if at is Vector2 else ch.global_position,
		"volume": volume, "pitch": 1.0, "pitch_var": pitch_var})


## A sound of character `char_id` at a spot (her entities use it: they may outlive her).
static func sound_at(w: World, char_id: String, sound: String, at: Vector2, volume := -10.0, pitch_var := 0.05) -> void:
	if w != null:
		w.fx("sound", {"char": char_id, "file": "sfx/%s.wav" % sound, "pos": at, "volume": volume, "pitch": 1.0, "pitch_var": pitch_var})


# -------------------------------------------------------------- replicated ---

## What every peer knows about a Yareli (the keys are listed in the contract with YareliFx): on the host straight
## from her state, on clients from the last "y_state" event. {} for anyone else.
static func view(u) -> Dictionary:
	if not is_yareli(u) or u.world == null:
		return {}
	var ch: Champion = u
	if not ch.puppet:
		var st := _state(ch)
		return {"mounted": st.mounted, "board_hp": st.board_hp, "board_max": st.board_max,
			"charge": st.charge, "charge_min": _r(ch, "charge", "min", 4.0), "charge_max": _r(ch, "charge", "max", 8.0),
			"shots": st.shots, "shots_max": st.shots_max, "over_until": st.over_until, "guard_until": st.guard_until,
			"flow": st.flow, "flow_build": _flow_build(ch, st), "died_mounted": st.died_mounted, "snared": st.snared}
	_check_world(ch.world)
	var d = _views.get(ch.net_id)
	if not (d is Dictionary):
		return {}
	# The charge drains on its own between events: it is worked out from when it last changed.
	var now: float = ch.world.time
	var drained := _r(ch, "charge", "decay", 1.0) * maxf(now - maxf(float(d.get("cs", 0.0)), float(d.get("ct", 0.0))), 0.0)
	var snared := {}
	var sn = d.get("sn", {})
	if sn is Dictionary:
		for id in sn:
			snared[int(id)] = {"until": float(sn[id][0]), "slow": float(sn[id][1])}
	return {"mounted": bool(d.get("m", false)), "board_hp": float(d.get("bh", 0.0)), "board_max": float(d.get("bm", 0.0)),
		"charge": maxf(float(d.get("ch", 0.0)) - drained, 0.0),
		"charge_min": _r(ch, "charge", "min", 4.0), "charge_max": _r(ch, "charge", "max", 8.0),
		"shots": int(d.get("qs", 0)), "shots_max": int(d.get("qn", 0)), "over_until": float(d.get("ou", 0.0)),
		"guard_until": float(d.get("gu", 0.0)), "flow": bool(d.get("fl", false)), "flow_build": float(d.get("fb", 0.0)),
		"died_mounted": bool(d.get("dm", false)), "snared": snared}


static func _flow_build(ch: Champion, st: Dictionary) -> float:
	if st.flow:
		return 1.0
	return clampf(float(st.move_t) / maxf(_r(ch, "flow", "build", 1.5), 0.01), 0.0, 1.0)


static func _check_world(w: World) -> void:
	var id := w.get_instance_id()
	if id != _world_id:
		_world_id = id
		_views = {}


## Every peer: a "y_state" event.
static func _apply_state(w: World, d: Dictionary) -> void:
	if w == null:
		return
	_check_world(w)
	_views[int(d.get("c", 0))] = d


## Host: tells the clients her state when it changed (at most every SYNC_EVERY seconds unless forced).
static func _sync(ch: Champion, st: Dictionary, force: bool) -> void:
	var w = ch.world
	if w == null:
		return
	var now: float = w.time
	if not force and now - float(st.sync_t) < SYNC_EVERY:
		return
	var snared := {}
	for id in st.snared:
		snared[id] = [snappedf(float(st.snared[id].until), 0.01), snappedf(float(st.snared[id].slow), 0.01)]
	var d := {"c": ch.net_id, "m": st.mounted, "bh": snappedf(float(st.board_hp), 0.5), "bm": snappedf(float(st.board_max), 0.5),
		"qs": st.shots, "qn": st.shots_max, "ou": snappedf(float(st.over_until), 0.01), "gu": snappedf(float(st.guard_until), 0.01),
		"fl": st.flow, "fb": snappedf(_flow_build(ch, st), 0.25), "dm": st.died_mounted, "sn": snared, "always": true}
	# The draining charge is not part of what counts as a change: clients drain it themselves.
	var key := "%s|%d" % [str(d), int(st.serial)]
	if key == str(st.sync_key) and now - float(st.sync_t) < 2.0:
		return
	st.sync_key = key
	st.sync_t = now
	d.ch = snappedf(float(st.charge), 0.01)
	d.ct = now
	d.cs = float(st.last_hit) + _r(ch, "charge", "decay_after", 6.0)
	w.fx("y_state", d)


static func sprite_form(u: Unit) -> String:
	var v := view(u)
	if v.is_empty():
		return ""
	return "mounted" if bool(v.mounted) or (u.dead and bool(v.died_mounted)) else ""


## Live lines under her tooltips.
static func _tip(ch: Champion, slot: String) -> String:
	var v := view(ch)
	if v.is_empty() or ch.world == null:
		return ""
	var now: float = ch.world.time
	match slot:
		"p":
			var lines := PackedStringArray()
			lines.append("Critical Flow: active" if bool(v.flow) else "Critical Flow: %d%%" % roundi(float(v.flow_build) * 100.0))
			if float(v.guard_until) > now:
				lines.append("Merulina Guardian: %.1fs" % (float(v.guard_until) - now))
			return "\n".join(lines)
		"q":
			if int(v.shots) > 0:
				return "Overdrive: %d shots left, %.1fs" % [int(v.shots), maxf(float(v.over_until) - now, 0.0)]
			return "Toxocyst charge: %.1f / %d (needs %d)" % [float(v.charge), int(v.charge_max), int(v.charge_min)]
		"w":
			if bool(v.mounted):
				return "Merulina: %d / %d health" % [ceili(float(v.board_hp)), roundi(float(v.board_max))]
			if float(ch.cooldowns.get("w", 0.0)) > 1.0:
				return "Merulina returns in %ds" % ceili(float(ch.cooldowns.w))
	return ""


# --------------------------------------------------------------------- tick ---

## Host, every physics tick while she is alive.
static func _tick(ch: Champion, delta: float) -> void:
	var st := _state(ch)
	var w = ch.world
	var now: float = w.time
	if st.died_mounted:        # she is back
		st.died_mounted = false
		st.last_pos = ch.global_position
	_tick_flow(ch, st, delta)
	if float(st.charge) > 0.0 and now - float(st.last_hit) > _r(ch, "charge", "decay_after", 6.0):
		st.charge = maxf(float(st.charge) - _r(ch, "charge", "decay", 1.0) * delta, 0.0)
	ch.counters[CHARGE] = float(st.charge)
	if int(st.shots) > 0 and now >= float(st.over_until):
		_end_overdrive(ch, st)
	if float(st.guard_until) > 0.0 and now >= float(st.guard_until):
		st.guard_until = 0.0
	if st.mounted:
		_tick_board(ch, st)
	var snared: Dictionary = st.snared
	for id in snared.keys():
		var u = w.entities.get(id)
		if not (u is Unit) or u.dead or now >= float(snared[id].until):
			snared.erase(id)
	if ch.is_bot:
		_bot(ch, st, delta)
	_sync(ch, st, false)


## Critical Flow. Only real travel counts: her position has to change, by her own doing.
static func _tick_flow(ch: Champion, st: Dictionary, delta: float) -> void:
	var pos := ch.global_position
	var step := pos.distance_to(st.last_pos)
	st.last_pos = pos
	var thrown: bool = ch.forced != null and not bool(ch.forced.get("dash", false))
	# A blink is one huge step, not movement.
	var moving: bool = not thrown and step < 150.0 and step >= _r(ch, "flow", "speed", 60.0) * delta
	if moving:
		st.move_t = float(st.move_t) + delta
		st.still_t = 0.0
	else:
		st.still_t = float(st.still_t) + delta
	var linger := _r(ch, "flow", "linger", 0.5)
	var buff := ch.find_status(FLOW, ch)
	if st.flow:
		if buff.is_empty():        # it ran out `linger` seconds after she stopped
			st.flow = false
			st.move_t = 0.0
			_fx(ch, "flow", {"on": false})
		elif moving:
			buff.time = linger
	else:
		if not moving and float(st.still_t) > FLOW_SLACK:
			st.move_t = 0.0
		if float(st.move_t) >= _r(ch, "flow", "build", 1.5):
			st.flow = true
			ch.add_status({"type": "buff", "id": FLOW, "time": linger, "add": {"crit_chance": _r(ch, "flow", "crit", 0.1)},
				"mult": {}, "hidden": true}, ch, _key(ch, FLOW))
			_fx(ch, "flow", {"on": true})
			_sound(ch, "flow_on", -17.0)


# ----------------------------------------------------------------- Merulina ---

static func _board_max(ch: Champion, st: Dictionary) -> float:
	var ride: Dictionary = st.ride
	var flat := Effects.num(ride.get("health"), {"caster": ch, "target": ch, "rank": maxi(int(ch.ranks.get("w", 1)), 1)}, 250.0)
	return flat + float(ride.get("ratio", 0.1)) * float(ch.stats.max_hp)


static func _ride_buff(ch: Champion, st: Dictionary) -> void:
	ch.add_status({"type": "buff", "id": RIDE, "time": 99999.0, "add": {"move_speed_override": float(st.ride.move_speed)},
		"mult": {}, "hidden": true}, ch, _key(ch, RIDE))


## "yareli_mount" (W): Merulina appears at full health under her.
static func _mount_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _yareli(ctx)
	if ch == null or ch.dead:
		return
	var st := _state(ch)
	if st.mounted:
		return
	st.ride = {"health": e.get("health", 250.0), "ratio": Effects.num(e.get("health_ratio"), ctx, 0.1),
		"redirect": clampf(Effects.num(e.get("redirect"), ctx, 0.5), 0.0, 1.0),
		"move_speed": Effects.num(e.get("move_speed"), ctx, 550.0), "cooldown": Effects.num(e.get("cooldown"), ctx, 45.0)}
	st.mounted = true
	st.mounted_at = ch.world.time
	st.died_mounted = false
	st.vel = Vector2.ZERO
	st.chasing = false
	st.strafe = false
	_ride_buff(ch, st)
	ch.recompute_stats()
	st.board_max = _board_max(ch, st)
	st.board_hp = st.board_max
	if Game.debug_log:
		print("[kit] t=%.2f %s mounts Merulina (%.0f health)" % [ch.world.time, ch.display_name, float(st.board_max)])
	_fx(ch, "mount")
	_sound(ch, "mount", -8.0)
	_sync(ch, st, true)


static func _dismount_effect(ctx: Dictionary) -> void:
	var ch := _yareli(ctx)
	if ch != null:
		_dismount(ch, "recast")


## Merulina is gone: dismissed ("recast": the cooldown is the ability's own), destroyed or lost with her rider.
static func _dismount(ch: Champion, why: String) -> void:
	var st := _state(ch)
	if not st.mounted:
		return
	st.mounted = false
	st.board_hp = 0.0
	st.vel = Vector2.ZERO
	st.chasing = false
	st.strafe = false
	st.left_at = ch.world.time
	ch.remove_status_id(RIDE)
	ch.recompute_stats()
	if why != "recast":
		# Not an ability cooldown: haste does not shorten it and cooldown cuts cannot go below it.
		var cd := float(st.ride.get("cooldown", 45.0))
		ch.cooldowns.w = cd
		ch.cd_total.w = maxf(cd, 0.01)
		ch.cd_floor_end["w"] = ch.world.time + cd
	if why == "death":
		st.died_mounted = true
	elif not ch.dead:
		ch.play_clip("dismount" if why == "recast" else "board_break")
	if Game.debug_log:
		print("[kit] t=%.2f %s leaves Merulina (%s), back in %.0fs" % [ch.world.time, ch.display_name, why, float(ch.cooldowns.w)])
	_fx(ch, "dismount", {"why": why})
	_sound(ch, "dismount" if why == "recast" else "board_break", -7.0)
	_sync(ch, st, true)


## Host, while riding: her maximum follows W's rank and Yareli's health; her own fountain restores her.
static func _tick_board(ch: Champion, st: Dictionary) -> void:
	var w = ch.world
	var mx := _board_max(ch, st)
	if absf(mx - float(st.board_max)) > 0.01:
		if mx > float(st.board_max):
			st.board_hp = float(st.board_hp) + mx - float(st.board_max)
		st.board_max = mx
		st.board_hp = minf(float(st.board_hp), mx)
	if not w.aram and float(st.board_hp) < float(st.board_max) \
			and ch.global_position.distance_to(w.map.spawn_point(ch.team)) <= w.map.fountain_radius:
		var healed: float = float(st.board_max) - float(st.board_hp)
		st.board_hp = st.board_max
		_fx(ch, "board_heal", {"a": healed, "f": 1.0, "why": "fountain"})
	if ch.find_status(RIDE, ch).is_empty():
		_ride_buff(ch, st)
	if ch.forced != null:
		# Thrown, she loses her momentum; a dash of her own turns it the way she dashed.
		var f: Dictionary = ch.forced
		st.vel = (f.vel as Vector2).normalized() * (st.vel as Vector2).length() if bool(f.get("dash", false)) else Vector2.ZERO


## "absorb_damage" hook: after her armor and magic resist, Merulina takes her share of the hit as plain health
## damage. What Merulina cannot take stays with Yareli.
static func _absorb(u: Unit, _src, amount: float, _dtype: String, _hit: Dictionary) -> float:
	var ch: Champion = u
	var st := _state(ch)
	if not st.mounted or float(st.board_hp) <= 0.0:
		return amount
	var taken := minf(amount * float(st.ride.get("redirect", 0.5)), float(st.board_hp))
	if taken <= 0.0:
		return amount
	st.board_hp = float(st.board_hp) - taken
	var left: float = float(st.board_hp) / maxf(float(st.board_max), 1.0)
	_fx(ch, "board_hit", {"a": taken, "f": left})
	var now: float = ch.world.time
	if now - float(st.board_sfx) > 0.12:
		st.board_sfx = now
		_sound(ch, "board_hit", -12.0)
	if float(st.board_hp) <= 0.001:
		_dismount(ch, "destroyed")
	return amount - taken


# ---------------------------------------------------------- Toxocyst charge ---

static func _charge_for(ch: Champion, t: Unit) -> float:
	if t.is_structure or t.is_ward or t is JunglePlant:
		return _r2(ch, "structure", 0.0)
	if t.is_champion or t is Dummy:
		return _r2(ch, "champion", 1.0)
	if t is Monster:
		return _r2(ch, "large", 1.0) if t.large else _r2(ch, "monster", 0.5)
	return _r2(ch, "minion", 0.5)        # lane minions, and pets like them


static func _r2(ch: Champion, key: String, fallback: float) -> float:
	var g = ch.def.rules.yareli.get("charge")
	if g is Dictionary and g.get("gain") is Dictionary and (g.gain.get(key) is float or g.gain.get(key) is int):
		return float(g.gain[key])
	return fallback


## "yareli_hit": one of her basic attacks landed (the attack's on-hit list).
static func _hit_effect(ctx: Dictionary) -> void:
	var ch := _yareli(ctx)
	var t = ctx.get("target")
	if ch == null or not is_instance_valid(t) or not (t is Unit):
		return
	var st := _state(ch)
	_fx(ch, "hit", {"u": t.net_id, "p": t.global_position, "crit": bool(ctx.get("crit_hit", false)),
		"o": ctx.get("origin", ch.global_position)})
	_sound(ch, "hit", -13.0, t.global_position, 0.1)
	if float(ctx.get("dmg", 0.0)) <= 0.0 and not t.is_ward:
		return        # it was blocked: nothing landed
	st.last_hit = ch.world.time
	var gain := _charge_for(ch, t)
	if gain <= 0.0:
		return
	var before: float = st.charge
	var top := _r(ch, "charge", "max", 8.0)
	var need := _r(ch, "charge", "min", 4.0)
	st.charge = minf(before + gain, top)
	st.serial = int(st.serial) + 1
	ch.counters[CHARGE] = float(st.charge)
	if (before < need and float(st.charge) >= need) or (before < top and float(st.charge) >= top):
		_fx(ch, "charge", {"v": st.charge, "ready": true})
		_sound(ch, "charge_ready", -15.0)


## "yareli_overdrive" (Q): each whole point of charge buys a batch of shots.
static func _overdrive_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _yareli(ctx)
	if ch == null or ch.dead:
		return
	var st := _state(ch)
	var shots := floori(float(st.charge) + 0.0001) * roundi(Effects.num(e.get("shots_per_charge"), ctx, 5.0))
	if shots <= 0:
		return
	var duration := Effects.num(e.get("duration"), ctx, 8.0)
	var rico = e.get("ricochet", {})
	st.charge = 0.0
	st.serial = int(st.serial) + 1
	ch.counters[CHARGE] = 0.0
	st.shots = shots
	st.shots_max = shots
	st.over_until = ch.world.time + duration
	st.over = {"damage_mult": Effects.num(e.get("damage_mult"), ctx, 0.2), "shot_speed": Effects.num(e.get("shot_speed"), ctx, 10500.0),
		"fire_rate": maxf(Effects.num(e.get("fire_rate"), ctx, 12.0), 1.0), "ricochet": {}}
	if rico is Dictionary:
		st.over.ricochet = {"range": Effects.num(rico.get("range"), ctx, 450.0), "ratio": Effects.num(rico.get("ratio"), ctx, 0.8),
			"speed": Effects.num(rico.get("speed"), ctx, 9500.0)}
	ch.add_status({"type": "buff", "id": OVERDRIVE, "time": duration, "add": {}, "mult": {}}, ch, _key(ch, OVERDRIVE))
	ch.attack_cd = 0.0
	if Game.debug_log:
		print("[kit] t=%.2f %s: Overdrive, %d shots" % [ch.world.time, ch.display_name, shots])
	_fx(ch, "overdrive", {"on": true, "n": shots})
	_sound(ch, "overdrive_on", -8.0)
	_sync(ch, st, true)


static func _end_overdrive(ch: Champion, st: Dictionary) -> void:
	if int(st.shots) <= 0 and float(st.over_until) <= 0.0:
		return
	st.shots = 0
	st.over_until = 0.0
	ch.remove_status_id(OVERDRIVE)
	_fx(ch, "overdrive", {"on": false, "n": 0})
	_sound(ch, "overdrive_off", -14.0)
	_sync(ch, st, true)


static func _overdrive_target(st: Dictionary, t: Unit) -> bool:
	return int(st.shots) > 0 and not t.is_ward and not (t is JunglePlant)


## Overdrive fires without the basic-attack windup, using the same attack orders on foot or riding.
static func _start_overdrive_shot(ch: Champion, t: Unit) -> bool:
	var st := _state(ch)
	if not _overdrive_target(st, t):
		return false
	var variant := int(st.hand)
	var span := 0.8 / float(st.over.fire_rate)
	if st.mounted:
		var dir := ch.global_position.direction_to(t.global_position)
		if (st.vel as Vector2).length() < 60.0 and not ch.aim_facing:
			ch.face(t.global_position)
		var pick := ride_aim(ch, st, dir, _heading_angle(ch, st))
		variant = int(pick[0])
		if (st.vel as Vector2).length() >= 60.0 and not ch.aim_facing:
			st.aim_face = float(pick[1])
			st.aim_until = ch.world.time + span
			ch.face_angle = float(pick[1])
	ch.set_anim_lock(Unit.ANIM_ATTACK, span)
	ch.start_action(Unit.ANIM_ATTACK, variant, 0.0, span)
	if st.mounted:
		_ride_fire(ch, t, 0.0)
	else:
		ch.perform_attack(t, 0.0)
	return true


## Replaces the basic attack; crit and the on-hit cadence are snapshotted when the shot leaves.
static func _fire_overdrive_shot(ch: Champion, t: Unit) -> bool:
	var st := _state(ch)
	if not _overdrive_target(st, t):
		return false
	var o: Dictionary = st.over
	var from := ch.muzzle()
	var dir := from.direction_to(t.global_position)
	var crit: bool = not t.is_structure and ch.stats.crit_chance > 0.0 and randf() < ch.stats.crit_chance
	var amount := float(ch.stats.attack_damage) * float(o.damage_mult) * (float(ch.stats.crit_damage) if crit else 1.0)
	var onhit := (int(st.shots_max) - int(st.shots)) % OVERDRIVE_ON_HIT_EVERY == 0
	ch.world.combat_reveal(ch, t, true)
	var p: Projectile = ch.world.spawn("projectile", {"pos": from, "dir": dir, "team": ch.team,
		"radius": 2.0, "color": TOXO, "look": TOXO_LOOK, "src": ch.net_id})
	var c := {"caster": ch, "team": ch.team, "target": t, "origin": from, "tracer_from": from, "dir": dir, "src_slot": "q",
		"ability": "Toxocyst Overdrive", "char": ch.char_id, "color": TOXO, "proc": true}
	p.init_ability({"speed": o.shot_speed, "on_hit": [{"type": "yareli_overdrive_hit",
		"amount": amount, "crit": crit, "onhit": onhit, "ricochet": o.ricochet}]}, c, dir, t)
	_shot_fx(ch, t, st, true)
	st.shots = int(st.shots) - 1
	if int(st.shots) == 0:
		ch.attack_cd = 1.0 / maxf(ch.stats.attack_speed, 0.05)
		_end_overdrive(ch, st)
	else:
		# Allow for round-off when the cooldown is an exact multiple of the physics step.
		ch.attack_cd = 1.0 / float(o.fire_rate) - 0.00001
	return true


static func _shot_fx(ch: Champion, t: Unit, st: Dictionary, emp: bool) -> void:
	var hand := shot_hand(ch, bool(st.mounted))
	st.hand = 1 - int(st.hand)
	_fx(ch, "shot", {"m": ch.muzzle(), "to": t.global_position, "u": t.net_id, "emp": emp, "hand": hand})
	_sound(ch, ("toxo_shot_%d" if emp else "shot_%d") % (hand + 1), -9.0 if emp else -11.0, null, 0.07)


static func _overdrive_hit(e: Dictionary, ctx: Dictionary) -> void:
	var t := Effects._unit(e, ctx)
	if t == null or not t.targetable():
		return
	var c := Effects._caster(ctx)
	var primary := not bool(e.get("bounce", false))
	var crit := bool(e.get("crit", false))
	if c != null:
		var distance := t.global_position.distance_to(ctx.tracer_from) if ctx.src_slot == "q" else 120.0
		_fx(c, "tracer", {"u": t.net_id, "p": t.global_position, "dir": ctx.origin.direction_to(t.global_position), "distance": distance})
	if Effects._blocked(t, ctx, true):
		return
	var onhit: bool = c is Champion and not c.dead and ctx.src_slot == "q" and bool(e.get("onhit", false))
	var hit := Effects._hit({"vfx": "none", "onhit": onhit}, ctx, t)
	hit.proc = not onhit
	hit.crit = crit
	var amount := float(e.amount)
	var dealt := t.take_damage(amount, c, "physical", hit)
	if c == null:
		return
	_fx(c, "hit" if primary else "rico_hit", {"u": t.net_id, "p": t.global_position, "emp": true, "crit": crit, "o": ctx.origin})
	sound_at(c.world, c.char_id, "toxo_hit", t.global_position, -13.0 if primary else -14.0, 0.1)
	if dealt <= 0.0:
		return
	if onhit:
		c.on_attack_hit(t, crit)
	var ricochet: Dictionary = e.get("ricochet", {})
	if not ricochet.is_empty():
		_ricochet(c, t, amount, ricochet)


## An Overdrive shot bounces off `primary` to one more enemy near it, champions first: a projectile of its own
## that deals part of the hit as physical damage without another crit roll or any on-hit effects.
static func _ricochet(ch: Unit, primary: Unit, raw: float, r: Dictionary) -> void:
	if raw <= 0.0 or ch.world == null:
		return
	var w = ch.world
	var from := primary.global_position
	var reach := float(r.get("range", 450.0))
	var best: Unit = null
	var best_d := INF
	for u: Unit in w.query(from, reach, ch.team):
		if u == primary or not u.visible_to(ch.team):
			continue
		var d := u.global_position.distance_to(from)
		if best == null or (u.is_champion and not best.is_champion) or (u.is_champion == best.is_champion and d < best_d):
			best = u
			best_d = d
	if best == null:
		return
	var amount := raw * float(r.get("ratio", 0.8))
	var dir := from.direction_to(best.global_position)
	var p: Projectile = w.spawn("projectile", {"pos": from, "dir": dir, "team": ch.team, "radius": 2.0, "color": TOXO,
		"look": "yareli_rico", "src": ch.net_id})
	var c := {"caster": ch, "team": ch.team, "target": best, "pos": best.global_position, "origin": from, "tracer_from": from, "dir": dir,
		"src_slot": "q", "ability": "Toxocyst Overdrive", "char": ch.char_id, "color": TOXO, "proc": true,
		"range": reach}
	p.init_ability({"speed": float(r.get("speed", 9500.0)), "range": reach * 3.0, "on_hit": [
		{"type": "yareli_overdrive_hit", "amount": amount, "bounce": true}]}, c, dir, best)
	if Game.debug_log:
		print("[kit] t=%.2f ricochet: %s -> %s for %.1f" % [w.time, primary.display_name, best.display_name, amount])
	_fx(ch, "rico", {"from": from, "u": best.net_id, "p": best.global_position})
	_sound(ch, "ricochet", -12.0, from, 0.08)


## "yareli_fx": {"k": kind, "at": "self" / "target" / "pos"} sends one YareliFx event.
static func _fx_effect(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null:
		return
	var d := {"p": Effects._pos(e.get("at", "self"), ctx)}
	var t = ctx.get("target")
	if is_instance_valid(t) and t is Unit and t != c:
		d.u = t.net_id
	_fx(c, str(e.get("k", "")), d)


# ----------------------------------------------------------------- Guardian ---

## Which kind of Guardian victim `u` is for her ("" = this death does not count).
static func guardian_kind(ch: Champion, u: Unit, killer) -> String:
	if u.team == ch.team or u.is_structure or u.is_ward or u is JunglePlant or u.find_status(MARK, ch).is_empty():
		return ""
	var credit = Unit._credit_of(killer) if is_instance_valid(killer) and killer is Unit else null
	if u is Champion:
		# A takedown: the kill, or an assist (she damaged it in the last 10 seconds).
		var hurt: bool = u.damagers.has(ch.net_id) and ch.world.time - float(u.damagers[ch.net_id]) < 10.0
		return "champion" if credit == ch or hurt else ""
	if u is Monster:
		# Anyone on her team may finish a monster.
		if not (credit is Unit) or credit.team != ch.team:
			return ""
		return "epic" if u.epic else ("large" if u.large else "monster")
	if credit != ch:
		return ""        # lane minions (and pets) have to be last hit by her
	return "siege" if u is Minion and u.minion_type in ["siege", "super"] else "minion"


## "unit_died" hook: every death of the match, the victim's marks still on it.
static func _unit_died(ch: Champion, u: Unit, killer) -> void:
	var st := _state(ch)
	if u == ch:
		if st.mounted:
			_dismount(ch, "death")
		elif ch.world.time - float(st.left_at) < 0.05:
			st.died_mounted = true        # the hit that broke Merulina also killed her
		_end_overdrive(ch, st)
		st.flow = false
		st.move_t = 0.0
		st.vel = Vector2.ZERO
		_sync(ch, st, true)
		return
	if ch.dead:
		return
	var kind := guardian_kind(ch, u, killer)
	if kind == "":
		return
	# Once for every elimination, whatever else reports the same death.
	var now: float = ch.world.time
	var seen: Dictionary = st.guard_seen
	if seen.has(u.net_id) and now - float(seen[u.net_id]) < 0.5:
		return
	for id in seen.keys():
		if now - float(seen[id]) > 5.0:
			seen.erase(id)
	seen[u.net_id] = now
	st.guards = int(st.guards) + 1
	var duration := _r(ch, "guardian", "duration", 5.0)
	ch.add_status({"type": "buff", "id": GUARDIAN, "time": duration,
		"add": {"bonus_attack_speed": _r(ch, "guardian", "attack_speed", 0.2)}, "mult": {}}, ch, _key(ch, GUARDIAN))
	st.guard_until = now + duration
	var healed := 0.0
	if st.mounted and float(st.board_hp) > 0.0:
		var g = ch.def.rules.yareli.get("guardian")
		var share := float(g.heal.get(kind, 0.0)) if g is Dictionary and g.get("heal") is Dictionary else 0.0
		healed = minf(share * float(st.board_max), float(st.board_max) - float(st.board_hp))
		st.board_hp = float(st.board_hp) + healed
	if Game.debug_log:
		print("[kit] t=%.2f Merulina Guardian (%s: %s), Merulina +%.0f" % [now, kind, u.display_name, healed])
	_fx(ch, "guardian", {"from": u.global_position, "kind": kind, "a": healed, "dur": duration,
		"f": float(st.board_hp) / maxf(float(st.board_max), 1.0)})
	_sound(ch, "guardian", -9.0)
	_sync(ch, st, true)


# --------------------------------------------------------------- Sea Snares ---

## Whether a Sea Snare bubble of `team` may go after `u`.
static func snare_ok(team: int, u) -> bool:
	return is_instance_valid(u) and u is Unit and not u.dead and u.team != team and u.targetable() and not u.is_structure \
		and not u.is_ward and not (u is JunglePlant) and u.visible_to(team)


## "cast_slot" hook: Q explains itself when it has too little charge, E remembers where the player really aimed
## (the cast's own aim is cut off at its range), and a slip of the finger right after mounting does not dismount.
static func _cast_slot(ch: Champion, slot: String, aim: Vector2, tid: int) -> int:
	var st := _state(ch)
	match slot:
		"q":
			var need := _r(ch, "charge", "min", 4.0)
			if int(ch.ranks.get("q", 0)) > 0 and float(ch.cooldowns.get("q", 0.0)) <= 0.0 and float(st.charge) < need and not ch.dead:
				if not ch.is_bot:
					ch.world.fx("notice", {"peer": ch.peer, "text": "Toxocyst Overdrive needs %d charge (%.1f so far)" % [int(need), float(st.charge)]})
				return 0
		"w":
			if st.mounted and ch.world.time - float(st.mounted_at) < 0.6:
				return 0
		"e":
			st.aim = aim
			st.aim_tid = tid
	return -1


## "yareli_bubble" (E): at an enemy under the cursor and in range it goes straight for that enemy; anywhere else
## it flies toward the cursor, comes to a hover and waits for someone to come close.
static func _bubble_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _yareli(ctx)
	if ch == null or ch.world == null:
		return
	var st := _state(ch)
	var w = ch.world
	var reach := float(ctx.get("range", 800.0))
	var aim: Vector2 = st.aim if (st.aim as Vector2).is_finite() else Vector2(ctx.get("pos", ch.global_position))
	var t: Unit = null
	var clicked = w.entities.get(int(st.aim_tid))
	if snare_ok(ch.team, clicked):
		t = clicked
	else:
		var near = w.pick_unit(aim, ch.team, true, 30.0, false)
		if snare_ok(ch.team, near):
			t = near
	if t != null and ch.global_position.distance_to(t.global_position) > reach:
		t = null
	st.aim = Vector2.INF
	st.aim_tid = 0
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	if t != null:
		dir = ch.global_position.direction_to(t.global_position)
	var from: Vector2 = ch.action_point("bubble")
	if not from.is_finite():
		from = ch.global_position + dir * 40.0
	var travel := clampf(ch.global_position.distance_to(aim), Effects.num(e.get("min_travel"), ctx, 160.0), Effects.num(e.get("travel"), ctx, 525.0))
	var b: YareliBubble = w.spawn("yareli_bubble", {"pos": from, "team": ch.team, "owner": ch.net_id, "char": ch.char_id, "dir": dir,
		"to": w.map.clamp_inside(ch.global_position + dir * travel), "target": t.net_id if t != null else 0,
		"radius": Effects.num(e.get("radius"), ctx, 30.0), "detect": Effects.num(e.get("detect"), ctx, YareliBubble.DETECT),
		"hover": Effects.num(e.get("hover"), ctx, 3.5), "launch_speed": Effects.num(e.get("launch_speed"), ctx, 900.0),
		"chase_start": Effects.num(e.get("chase_start"), ctx, 60.0), "chase_accel": Effects.num(e.get("chase_accel"), ctx, 336.0),
		"chase_speed": Effects.num(e.get("chase_speed"), ctx, 900.0), "chase_time": Effects.num(e.get("chase_time"), ctx, 4.0),
		"leash": Effects.num(e.get("leash"), ctx, 1400.0)})
	b.init_server(e, Effects.sub(ctx))
	if Game.debug_log:
		print("[kit] t=%.2f Sea Snares: %s" % [w.time, ("at " + t.display_name) if t != null else "hovering %.0f away" % travel])
	_fx(ch, "snare_cast", {"p": from, "dir": dir, "mode": "lock" if t != null else "aim", "u": t.net_id if t != null else 0})
	_sound(ch, "bubble_cast", -9.0)


## A bubble reached `t` and its effects ran: the mark it left is told to every screen.
static func note_snare(ch: Champion, t: Unit) -> void:
	var st := _state(ch)
	var mark := t.find_status(MARK, ch)
	if mark.is_empty():
		return
	var now: float = ch.world.time
	var slow := 0.0
	for s in t.statuses:
		if s.type == "slow" and s.source == ch:
			slow = maxf(slow, float(s.time))
	st.snared[t.net_id] = {"until": now + float(mark.time), "slow": now + slow}
	_fx(ch, "snare_hit", {"u": t.net_id, "p": t.global_position, "dur": float(mark.time), "slow": slow})
	_sound(ch, "bubble_hit", -7.0, t.global_position)
	_sync(ch, st, true)


## "yareli_riptide" (R): the vortex. Run from the ability's "start_effects": the warning starts with the cast.
static func _riptide_effect(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if c == null or c.world == null:
		return
	var w = c.world
	var at: Vector2 = ctx.get("pos", c.global_position)
	var radius := Effects.num(e.get("radius"), ctx, 300.0)
	var warn := Effects.num(e.get("warn"), ctx, 0.75)
	var pull := Effects.num(e.get("pull"), ctx, 1.0)
	var end_radius := Effects.num(e.get("end_radius"), ctx, radius)
	var speed = e.get("pull_speed")
	var v: YareliVortex = w.spawn("yareli_vortex", {"pos": at, "team": c.team, "owner": c.net_id, "char": c.char_id, "radius": radius,
		"end_radius": end_radius, "ease": Effects.num(e.get("ease"), ctx, 1.6), "warn": warn,
		"pull": pull, "rest": Effects.num(e.get("rest"), ctx, 35.0),
		"pull_from": float(speed[0]) if speed is Array and speed.size() > 1 else 140.0,
		"pull_to": float(speed[1]) if speed is Array and speed.size() > 1 else 750.0})
	v.init_server(e, Effects.sub(ctx, {"pos": at, "origin": at, "aoe": true}))
	# Bots see it coming like any ground warning (the vortex draws its own).
	w.note_bot_warn("telegraph", {"pos": at, "radius": radius, "dur": warn + pull, "team": c.team})
	_fx(c, "riptide", {"p": at, "r": radius, "r1": end_radius, "warn": warn, "pull": pull})
	_sound(c, "riptide_cast", -7.0)
	_sound(c, "riptide_warn", -8.0, at, 0.0)


# ------------------------------------------------------------ riding orders ---

## "command" hook. On Merulina a move order (a click, or steering with the keys) neither drops the target she is
## shooting at nor cancels a shot that is winding up: she keeps firing while she is steered.
static func _command(ch: Champion, cmd: String, args: Array) -> bool:
	if ch.puppet or ch.dead or not ch.has_meta(META):
		return false
	var st := _state(ch)
	if not st.mounted:
		return false
	match cmd:
		"move":
			if args.is_empty() or not (args[0] is Vector2):
				return false
			_drop_hexflash(ch)
			ch.pending_cast = null
			ch.move_goal = ch.world.map.clamp_inside(args[0])
			ch.amove = null
			ch._cancel_recall()
			st.strafe = ch.attack_target != null
			st.best = INF
			return true
		"steer":
			if args.is_empty() or not (args[0] is Vector2):
				return false
			var d: Vector2 = args[0]
			ch.move_dir = d.limit_length(1.0) if d.is_finite() else Vector2.ZERO
			if ch.move_dir != Vector2.ZERO:
				_drop_hexflash(ch)
				ch.move_goal = null
				ch.amove = null
				ch.pending_cast = null
				ch.path = PackedVector2Array()
				ch._cancel_recall()
				if ch.attack_target != null and not st.strafe:
					st.strafe = true
					st.best = INF
			return true
		"attack", "amove", "stop", "recall":
			st.strafe = false
	return false


static func _drop_hexflash(ch: Champion) -> void:
	if ch.casting != null and ch.casting.ctx.get("hexflash", false):
		ch.casting = null
		ch.clear_windup()


## The target she keeps while she is steered elsewhere (a move order, the keys). She shoots at it for as long as
## it is near: coming closer or within reach it stays; once it has been left more than `leash` beyond her reach
## it is let go, and so is one that is out of reach when she arrives where she was sent. She only goes after a
## target on an attack order or an attack-move, which hold her at range like anyone else.
static func _orders(ch: Champion, st: Dictionary) -> void:
	var t = ch.attack_target
	if t == null or not is_instance_valid(t):
		st.strafe = false
		return
	var steered: bool = ch.move_dir != Vector2.ZERO
	var gap: float = ch.global_position.distance_to(t.global_position) - ch.attack_reach(t)
	if ch.amove != null or not (steered or ch.move_goal != null):
		if st.strafe and gap > 0.0 and ch.amove == null:
			ch.cancel_attack_windup()
			ch.attack_target = null
		st.strafe = false
		return
	if not st.strafe:
		if not steered:
			return        # walking into range for a cast: her target is none of this
		st.strafe = true
		st.best = INF
	st.best = minf(float(st.best), gap)
	if gap > _r(ch, "board", "leash", 150.0) and gap > float(st.best) + 60.0:
		ch.cancel_attack_windup()
		ch.attack_target = null
		st.strafe = false


## "move" hook: while she rides, the kit moves her (momentum) and runs her basic attacks, which never stop her.
static func _move(ch: Champion, delta: float) -> bool:
	var st := _state(ch)
	if not st.mounted:
		return false
	# A recall, stasis and channelled summoner spells hold her still like anyone else.
	if ch.recall_timer > 0.0 or ch.has_status("stasis") or (ch.casting != null and ch.casting.has("summoner")):
		st.vel = Vector2.ZERO
		return false
	if ch.is_bot:
		_bot_ride(ch)
	_orders(ch, st)
	_ride_attack(ch, st, delta)
	_glide(ch, st, delta)
	return true


## Which pistol the attack clip shown right now fires: 0 = right, 1 = left. On foot the two clips take turns; of
## the nine riding clips the first and the three aimed to her right use the right pistol, the others the left.
static func shot_hand(u: Unit, mounted: bool) -> int:
	if not mounted:
		return u.anim_variant % 2
	var i := u.anim_variant % 9
	return 0 if i == 0 or (i >= 2 and i <= 4) else 1


## Which of the riding attack clips fits a shot toward `dir`: the upper body turns, the board does not. The list
## is [ahead (right hand), ahead (left hand), 45, 90, 135 degrees to her right, behind, 135, 90, 45 to her left].
static func ride_variant(ch: Unit, st: Dictionary, dir: Vector2) -> int:
	var row := ch.row_angle(ch.sprite_row(ch.face_angle)) if ch.sprite_info != null and int(ch.sprite_info.dirs) > 1 \
		else snappedf(ch.face_angle, PI / 4.0)        # the sheet row that is shown
	var sector := posmod(roundi(angle_difference(row, dir.angle()) / (PI / 4.0)), 8)
	if sector == 0:
		return int(st.hand)
	return sector + 1


## A riding shot toward `dir`: which sheet row to show and which of the nine aim clips, picked together. The board
## may be shown yawed up to AIM_YAW off its heading (it reads as carving to aim), so of the rows near the heading the
## one whose aim clip points closest to the target wins. [clip index, facing to show (radians)].
static func ride_aim(ch: Unit, st: Dictionary, dir: Vector2, heading: float) -> Array:
	if ch.sprite_info == null or int(ch.sprite_info.dirs) <= 1:
		return [ride_variant(ch, st, dir), heading]
	var want := dir.angle()
	var base := ch.sprite_row(heading)
	var best := [ride_variant(ch, st, dir), ch.row_angle(base)]
	var best_err := INF
	for dr in [0, -1, 1, -2, 2]:
		var row_a := ch.row_angle(posmod(base + dr, int(ch.sprite_info.dirs)))
		if absf(angle_difference(heading, row_a)) > deg_to_rad(AIM_YAW) + 0.001:
			continue
		var sector := posmod(roundi(angle_difference(row_a, want) / (PI / 4.0)), 8)
		var err := absf(angle_difference(row_a + sector * PI / 4.0, want))
		if err < best_err - 0.02:
			best_err = err
			best = [int(st.hand) if sector == 0 else sector + 1, row_a]
	return best


## Basic attacks while riding: Unit._act's attack logic without ever touching her velocity.
static func _ride_attack(ch: Champion, st: Dictionary, delta: float) -> void:
	var taunter := ch.taunted_by()
	if taunter != null:
		ch.move_goal = null
		ch.attack_target = taunter if ch.valid_target(taunter) else null
	if not ch.valid_target(ch.attack_target):
		ch.attack_target = null
	if ch.attack_starting:
		var t: Unit = ch.winding_attack
		var ok: bool = ch.valid_target(t) and not t.is_protected()
		var gap: float = ch.global_position.distance_to(t.global_position) - ch.attack_reach(t) if ok else INF
		if not ch.can_attack():
			ch.cancel_attack_windup(true)
		elif ch.attack_committed() or (gap <= 0.0 and t == ch.attack_target):
			if ok:
				ch.windup_dir = ch.global_position.direction_to(t.global_position)
			ch.windup_left -= delta
			if ch.windup_left <= 0.00001:
				var elapsed := ch.windup_duration
				ch.cancel_attack_windup(true)
				ch._begin_attack_recovery(elapsed, t)
				ch.recovery_lock = 0.0
				if gap <= FIRE_SLACK:
					if ok and float(st.aim_until) > ch.world.time:
						# The target moved during the wind-up: the clip and the row follow it on the frame the shot leaves.
						var again: Array = ride_aim(ch, st, ch.windup_dir, _heading_angle(ch, st))
						ch.anim_variant = int(again[0])
						st.aim_face = float(again[1])
						ch.face_angle = float(again[1])
					_ride_fire(ch, t, elapsed)
		else:
			ch.cancel_attack_windup()
		return
	var target = ch.attack_target
	if target == null or ch.casting != null:
		return
	if ch.global_position.distance_to(target.global_position) > ch.attack_reach(target) or ch.attack_cd > 0.0 \
			or not ch.can_attack() or target.is_protected():
		return
	if _start_overdrive_shot(ch, target):
		return
	var dir := ch.global_position.direction_to(target.global_position)
	if (st.vel as Vector2).length() < 60.0 and not ch.aim_facing:
		ch.face(target.global_position)        # hovering: she turns to it; gliding: only her upper body does
	var period := 1.0 / maxf(ch.stats.attack_speed, 0.05)
	var duration := minf(0.45, period * ch.attack_windup_ratio())
	ch.attack_starting = true
	ch.winding_attack = target
	ch.begin_windup(Unit.ANIM_ATTACK, duration, dir)
	var span := minf(0.3, (period - duration) * 0.8)
	var pick: Array = ride_aim(ch, st, dir, _heading_angle(ch, st))
	if (st.vel as Vector2).length() >= 60.0 and not ch.aim_facing:
		st.aim_face = float(pick[1])
		st.aim_until = ch.world.time + duration + span
		ch.face_angle = float(pick[1])
	ch.start_action(Unit.ANIM_ATTACK, int(pick[0]), duration, span)


static func _ride_fire(ch: Champion, t: Unit, elapsed: float) -> void:
	var once := ch.attack_once
	var march = ch.amove
	ch.perform_attack(t, elapsed)
	# Steering with the keys normally ends an attack order after one shot; on the board she keeps firing.
	if not once and ch.attack_target == null and ch.valid_target(t):
		ch.attack_target = t
		ch.amove = march


## The way the board travels (or faces, when it hovers), in radians.
static func _heading_angle(ch: Unit, st: Dictionary) -> float:
	var v: Vector2 = st.vel
	return v.angle() if v.length() >= 60.0 else ch.face_angle


## Where she wants to go this tick: [direction (ZERO = stop), distance left before she has to stand still (INF =
## none), share of her top speed asked for, distance to the point she is steering at (INF = only a direction)].
static func _heading(ch: Champion, st: Dictionary, delta: float) -> Array:
	if ch.move_dir != Vector2.ZERO and ch.taunted_by() == null:
		return [ch.move_dir.normalized(), INF, clampf(ch.move_dir.length(), 0.0, 1.0), INF]
	var pos := ch.global_position
	var goal = null
	var short := 0.0        # how far before the goal she stops
	var chasing := false
	if ch.attack_target != null and (ch.amove != null or ch.move_goal == null):
		# An attack order, or an attack-move that found someone: glide into range, then hold.
		var t: Unit = ch.attack_target
		var reach := ch.attack_reach(t)
		var d := pos.distance_to(t.global_position)
		if d > reach - (45.0 if st.chasing else 5.0):
			goal = t.global_position
			short = reach - 45.0
			chasing = true
	elif ch.move_goal != null:
		goal = ch.move_goal
	elif ch.amove != null:
		goal = ch.amove
	st.chasing = chasing
	if goal == null:
		return [Vector2.ZERO, INF, 1.0, INF]
	ch.path_timer -= delta
	if ch.path.is_empty() or ch.path_goal.distance_to(goal) > (50.0 if chasing else 4.0) or (chasing and ch.path_timer <= 0.0) \
			or float(st.stuck) > 0.4:
		ch.path = PackedVector2Array([ch.world.map.clamp_inside(goal)]) if ch.stats.get("phase_walls", 0.0) > 0.0 \
			else ch.world.map.find_path(pos, goal)
		ch.path_goal = goal
		ch.path_timer = 0.3
		st.stuck = 0.0
	# She rounds corners: a corner counts as passed from further away the faster she goes, once the next leg is clear.
	var round_off := maxf(24.0, (st.vel as Vector2).length() * 0.12)
	while ch.path.size() > 1 and pos.distance_to(ch.path[0]) < round_off and ch.world.map.has_los(pos, ch.path[1]):
		ch.path.remove_at(0)
	var left := INF
	if ch.path.size() == 1:
		left = pos.distance_to(ch.path[0]) - short
		if left < 6.0:
			ch.path = PackedVector2Array()
			st.chasing = false
			if not chasing:
				if ch.move_goal != null:
					ch.move_goal = null
				else:
					ch.amove = null
			return [Vector2.ZERO, INF, 1.0, INF]
	if ch.path.is_empty():
		return [Vector2.ZERO, INF, 1.0, INF]
	return [pos.direction_to(ch.path[0]), left, 1.0, pos.distance_to(ch.path[0])]


## The fastest she can go and still turn onto a point `near` away that lies `off` radians off her heading: her
## turning circle at that speed has to fit between her and the point (for a point behind her: a U-turn at most
## half as wide as the point is far). `turn` is her turn rate [standing, at `ms`].
static func _turn_in(turn: Vector2, ms: float, near: float, off: float) -> float:
	var a := absf(off)
	var tight := sin(a) if a <= PI * 0.5 else a / (PI * 0.5)
	if near == INF or tight < 0.02:
		return INF
	var room := near / (2.0 * tight)
	return room * turn.x / (1.0 + room * maxf(turn.x - turn.y, 0.0) / ms)


## Merulina's handling. She keeps a heading and a speed: she picks up speed smoothly, turns quickly when slow and
## in wider arcs when fast, loses speed in a carve (a reversal costs far more than a shallow turn), and brakes hard
## when asked to stop or when the point she is sent to lies inside her turning circle (she hooks around instead
## of circling it). Terrain takes away the speed that ran into it.
static func _glide(ch: Champion, st: Dictionary, delta: float) -> void:
	var v: Vector2 = st.vel
	var blocked := false
	for i in ch.get_slide_collision_count():
		var n := ch.get_slide_collision(i).get_normal()
		if v.dot(n) < 0.0:
			v = v.slide(n)
			blocked = true
	if not ch.can_move():
		st.vel = Vector2.ZERO
		ch.velocity = Vector2.ZERO
		return
	var want: Array = _heading(ch, st, delta)
	var dir: Vector2 = want[0]
	var ms := maxf(float(ch.stats.move_speed), 1.0)
	var top: float = ms * float(want[2])
	var s := v.length()
	var h := v / s if s > 1.0 else (dir if dir != Vector2.ZERO else Vector2.from_angle(ch.face_angle))
	var brake := _r(ch, "board", "brake", 3200.0)
	if dir == Vector2.ZERO:
		s = maxf(s - brake * delta, 0.0)
		st.stuck = 0.0
	else:
		var left: float = want[1]
		var arrive := _r(ch, "board", "arrive", 2600.0)
		var cap := top if left == INF else minf(top, sqrt(2.0 * arrive * maxf(left, 0.0)))
		var slowing := arrive if left != INF else _r(ch, "board", "overspeed", 2200.0)
		var off := h.angle_to(dir)
		if s < 30.0:
			h = dir
			off = 0.0
		else:
			var turn := _pair(ch, "board", "turn", 15.0, 7.5)
			var rate := lerpf(turn.x, turn.y, clampf(s / ms, 0.0, 1.0))
			var step := clampf(off, -rate * delta, rate * delta)
			h = h.rotated(step)
			off -= step
			# A carve costs speed: what she turns beyond the free rate bleeds it off, down to the carve floor.
			var carved := maxf(absf(step) - _r(ch, "board", "turn_free", 1.0) * delta, 0.0)
			var floor_speed := minf(s, _r(ch, "board", "carve_floor", 0.42) * ms)
			s = maxf(s * exp(-_r(ch, "board", "turn_drag", 0.3) * carved), floor_speed)
			# A point too close to carve onto: she brakes until her turning circle fits and hooks around.
			var fit := _turn_in(turn, ms, float(want[3]), off)
			if fit < cap:
				cap = fit
				slowing = brake
		if s < cap:
			var accel := _pair(ch, "board", "accel", 2400.0, 650.0)
			var push := lerpf(accel.x, accel.y, clampf(s / ms, 0.0, 1.0))
			s = minf(s + push * clampf(cos(off), 0.0, 1.0) * delta, cap)
		elif s > cap:
			s = maxf(s - slowing * delta, cap)
		st.stuck = float(st.stuck) + delta if blocked and s < 40.0 else 0.0
	v = h * s
	st.vel = v
	ch.velocity = v
	if float(st.aim_until) > ch.world.time and not ch.aim_facing:
		ch.face_angle = float(st.aim_face)        # a riding shot: the board is shown yawed toward its aim
	elif s > 40.0 and not ch.aim_facing:
		ch.face(ch.global_position + h * 20.0)


# --------------------------------------------------------------------- bots ---

## Bots can't read her kit effects, so this stands in: ride whenever possible, snare whoever they fight, spend the
## charge on champions and big monsters, and open Riptide on a champion who is hurt or in a crowd.
static func _bot(ch: Champion, st: Dictionary, delta: float) -> void:
	st.bot_t = float(st.bot_t) - delta
	if float(st.bot_t) > 0.0:
		return
	st.bot_t = BOT_STEP
	if ch.dead or ch.casting != null or ch.recall_timer > 0.0 or not ch.can_cast():
		return
	var w = ch.world
	if not st.mounted and _castable(ch, "w"):
		ch.cast("w", ch.global_position, 0)
		return
	var foe: Unit = w.nearest_enemy(ch.global_position, ch.team, 900.0, true)
	var t = ch.attack_target if is_instance_valid(ch.attack_target) else null
	if _castable(ch, "q") and t != null and float(st.charge) >= _r(ch, "charge", "min", 4.0) \
			and (t.is_champion or (t is Monster and t.large) or float(st.charge) >= _r(ch, "charge", "max", 8.0)):
		ch.cast("q", ch.global_position, 0)
	if _castable(ch, "e"):
		var mark: Unit = foe if foe != null and ch.global_position.distance_to(foe.global_position) < 780.0 else null
		if mark == null and t is Monster and t.large:
			mark = t
		if mark != null and mark.find_status(MARK, ch).is_empty():
			ch.cast("e", mark.global_position, mark.net_id)
			return
	if _castable(ch, "r") and foe != null and ch.global_position.distance_to(foe.global_position) < 640.0:
		var crowd := 0
		for c in w.champions.values():
			if c.team != ch.team and not c.dead and c.global_position.distance_to(foe.global_position) < 260.0:
				crowd += 1
		if crowd >= 2 or foe.hp < float(foe.stats.max_hp) * 0.55:
			ch.cast("r", foe.global_position + foe.velocity * 0.5, 0)


## A bot's brain walks between its attacks and stands still for them. On the board she does neither: while it
## sends her somewhere she keeps shooting at what it wants dead, and while it has her attack she keeps gliding
## to where it wants her to stand.
static func _bot_ride(ch: Champion) -> void:
	var brain: BotBrain = ch.brain
	if brain == null or ch.taunted_by() != null:
		return
	var t = brain.atk
	if not (is_instance_valid(t) and ch.valid_target(t) and ch.attackable(t)) \
			or ch.global_position.distance_to(t.global_position) > ch.attack_reach(t):
		return
	if ch.attack_target == null:
		ch.attack_target = t
	elif ch.attack_target == t and ch.move_goal == null and ch.amove == null and ch.move_dir == Vector2.ZERO \
			and brain.stand.is_finite() and brain.stand.distance_to(ch.global_position) > 40.0:
		ch.move_goal = ch.world.map.clamp_inside(brain.stand)


static func _castable(ch: Champion, slot: String) -> bool:
	var ab = ch.active_ability(slot)
	return ab != null and int(ch.ranks.get(slot, 0)) > 0 and float(ch.cooldowns.get(slot, 0.0)) <= 0.0 \
		and not ch.disabled_slots.has(slot) and ch.can_pay(ab)
