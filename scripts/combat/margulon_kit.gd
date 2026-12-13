class_name MargulonKit
extends RefCounted
## Character kit (see Kits) for Margulon the Archmagus (characters/margulon): a mage whose spells are guns.
## Everything here is generic and driven by character.json, so another character can reuse any part.
##
## Rule (in "rules"), read by install():
##   "burst_attack": {shots 4, ad 0.33, ap 0.05, onhit 0.25, time 0.5, speed 2600, width 7, color}
##       Every basic attack is a burst of `shots` real bullets fired over `time` seconds at the character's base
##       attack speed (shorter with more attack speed; base = stats.attack_speed in character.json). Each bullet is a
##       guided projectile that flies toward the clicked enemy and hits the FIRST enemy it touches: `ad` x AD
##       physical + `ap` x AP magic, can crit on its own, applies on-hit effects at `onhit` strength. The burst can't
##       be cancelled (the attack recovery lasts the whole burst). Structures take `ad` x (AD + 60% AP) per bullet.
## Effect types it adds (usable in any character.json):
##   bouncing_grenade {min_range 200, speed_time, radius, sight, on_explode [...], sight_after 2}
##       a grenade thrown toward the cast point (distance = cursor distance, at least min_range): fast at first,
##       slowing down, bouncing off walls, passing over every unit; explodes when it has travelled the whole
##       distance. `on_explode` runs at the blast (ctx.pos) - put the damage `area` there.
##       Optional: hit_width (the grenade's tiny contact radius, drawn around it; touching the middle `hit_body`
##       (0.25) of an enemy champion's radius pops it at once, `stun` seconds on that champion, fx q_hit),
##       fuse (on landing it hops forward and pops `fuse` s later, fx q_land), bounce_bonus [350, 200, 100, 50, 25]
##       (the distance it travels after each wall bounce, whatever was left of the throw; each bounce also kicks
##       it back up to speed; past the list it stops at the wall).
##   lock_on {duration (0 = no limit), break_range, as_start, as_step, [as_max], slow_start, slow_step, [slow_max],
##            end_time, end_slow}: on a `unit` ability. Locks onto the target and fires bursts at it automatically,
##       ignoring attack range while it stays within break_range; ramps bonus attack speed and a slow on the caster.
##       Other abilities can be cast meanwhile. Recasting the slot ends it with an `end_time` lockout (slowed by
##       end_slow, can't attack or cast). The slot's cooldown starts when the lock ends.
##   rocket {lock_time 0.75, lock_range 160 (cursor to enemy edge), lock_range_max 1300 (Margulon to enemy, checked at
##           lock and at fire; farther = steered shot), radius, end_lag 1.0, max_time 20, max_aim 8,
##           homing {speed 300, accel 1600, max_speed 2200, max_time 4 (then explodes in place)},
##           steer {speed 500, accel 1700, max_speed 1300, drag 0.9}, sight, on_explode [...]}
##       aim (stand still), lock an enemy by keeping the cursor on it for lock_time, recast or click to fire.
##       With a lock: homing rocket (explodes on the target, or the first champion / epic monster in its way;
##       minions only if the target is a minion); end lag starts at once. Without: rocket steered by the cursor
##       for up to max_time (the caster's camera follows it), explodes on any enemy champion, on recast or at the
##       time limit; end lag starts at the explosion. Needs "track_cursor": true. Cooldown starts at the explosion.
##   gunship {radius 900, duration, shots, rate 5, champion_weight 0.5, orbit 0.72, altitude 260, on_shot [...]}
##       a helicopter circling over the cast point; every 1/rate s it shoots the enemy nearest to it inside the
##       area (champions count as champion_weight x their distance). Shots always hit: `on_shot` runs on the target.
##   margulon_vfx {fx, at, ...}: one of MargulonFx's effects.
## FX events (World.fx "mgfx", d.k): see work/lead/FX_EVENTS.md - shot, burst, q_pin, q_throw, q_bounce, q_boom,
##   w_on, w_off, w_end, e_aim, e_fire, e_boom, r_call, r_shot, r_end. State ("mg_state"): W lock, E aim/lock.

const W_META := "mg_w"
const E_META := "mg_e"
const BURST_META := "mg_burst"
const BOT_META := "mg_bot"
const BUF_META := "mg_buf"
const BRASS := Color(1.0, 0.8, 0.35)

static var _sent := {}
static var _inner := false
static var _seen := {}       # every peer: champion net id -> E mode from the last "mg_state" ("idle" / "aim" / "fly")
static var _recover := {}    # every peer: champion net id -> world time until which the steered recovery clip plays
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("bouncing_grenade", func(e: Dictionary, ctx: Dictionary) -> void: _grenade(e, ctx))
	Kits.add_effect("lock_on", func(e: Dictionary, ctx: Dictionary) -> void: _lock_on(e, ctx))
	Kits.add_effect("rocket", func(e: Dictionary, ctx: Dictionary) -> void: _rocket(e, ctx))
	Kits.add_effect("gunship", func(e: Dictionary, ctx: Dictionary) -> void: _gunship(e, ctx))
	Kits.add_effect("margulon_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_entity("mg_ord", MargulonOrd)
	Kits.add_fx("mgfx", func(w: World, d: Dictionary) -> void:
		_seen_fx(w, d)
		MargulonFx.play(w, d))
	Kits.add_fx("mg_state", func(w: World, d: Dictionary) -> void:
		_seen[int(d.get("c", 0))] = str(d.get("e", "idle"))
		MargulonFx.state(w, d))
	MargulonFx.register_looks()


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary):
		return
	var any := false
	if r.get("burst_attack") is Dictionary:
		# The engine runs the windup, attack_launch triggers and runes; "attack_delivery" hands the shot to the kit.
		ch.hooks["attack_delivery"] = func(c: Champion, t: Unit, _dmg: float, _crit: bool, _a: Dictionary, _p: bool) -> bool:
			return _attack(c, t, true)
		# Engines with the older "perform_attack" hook (it replaces the whole launch, so the kit fires the launch
		# triggers itself) and "attack_override" recovery_min.
		ch.hooks["perform_attack"] = func(c: Champion, t: Unit, _el: float) -> bool: return _attack(c, t, false)
		ch.hooks["attack_override"] = func(c: Champion, _t) -> Dictionary: return {"recovery_min": burst_time(c)}
		ch.hooks["attack_preview"] = func(c: Champion, _t) -> Dictionary:
			var cfg := _cfg(c)
			return {"preview_burst": {"shots": maxi(int(_n(cfg, "shots", 4.0)), 1), "time": burst_time(c),
				"damage": bullet_damage(c, c.stats.crit_chance >= 1.0), "onhit": _n(cfg, "onhit", 0.25)}}
		any = true
	# Rank stats themselves come from the generic rules.rank_stats / rank_stats_mult (ShadowKit). With
	# rules.rank_stats_keep_conversions: true, the stat_conversions (and burst_attack.ap) of a stat that a
	# rank_stats_mult boosts are divided by that same factor, so the passive's own scaling stays exactly as it was
	# (Margulon's Q AP bonus doesn't feed his AP -> HP/armor/MR passive or his bullets).
	if bool(r.get("rank_stats_keep_conversions", false)):
		var prev_is = ch.hooks.get("item_stats")
		var base_cv: Array = []
		for cv in ch.stat_conversions:
			base_cv.append(float(cv.ratio))
		ch.set_meta("mg_cv", base_cv)
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, mult: Dictionary, res: Dictionary) -> void:
			if prev_is is Callable:
				prev_is.call(c, st, mult, res)
			_keep_conversions(c)
		any = true
	# The ability states (W lock, E aim/flight) need the tick, move, cast_slot and command hooks whenever the
	# character uses those effect types; they're cheap no-ops otherwise.
	if any or _uses(ch, ["lock_on", "rocket"]):
		var prev_tick = ch.hooks.get("tick")
		ch.hooks["tick"] = func(c: Champion, delta: float) -> void:
			if prev_tick is Callable:
				prev_tick.call(c, delta)
			_tick(c, delta)
		ch.hooks["move"] = func(c: Champion, _delta: float) -> bool: return _rooted(c)
		# Left click while aiming the rocket fires it (runs on the clicking client; the aim stance status is synced).
		# Clients have no statuses, so both hooks read what the kit's fx events told every peer.
		ch.hooks["click_cast"] = func(c: Champion) -> String:
			return "e" if str(_seen.get(c.net_id, "idle")) == "aim" else ""
		# The steered rocket's recovery plays "cast_e_recover" (cast_e itself is drawing the launcher on the press).
		var prev_clip = ch.hooks.get("clip_variant")
		ch.hooks["clip_variant"] = func(c: Unit, k: String) -> String:
			if k == "cast_e" and c.world != null and float(c.world.time) < float(_recover.get(c.net_id, -1.0)):
				return "_recover"
			return str(prev_clip.call(c, k)) if prev_clip is Callable else ""
		ch.hooks["cast_slot"] = func(c: Champion, slot: String, aim: Vector2, tid: int) -> int: return _cast_slot(c, slot, aim, tid)
		# Firing / detonating the rocket that is already out (aiming or flying) costs nothing: the host and every
		# client read the E mode (clients from mg_state).
		var prev_cost = ch.hooks.get("ability_cost")
		ch.hooks["ability_cost"] = func(c: Champion, ab: Dictionary, cost: float) -> float:
			var m := e_mode(c) if c.world != null and c.world.is_server else str(_seen.get(c.net_id, "idle"))
			if m != "idle" and str(ab.get("slot", "")) == str(_e(c).get("slot", "e")):
				return 0.0
			return float(prev_cost.call(c, ab, cost)) if prev_cost is Callable else cost
		var prev_cmd = ch.hooks.get("command")
		ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool:
			if _command(c, cmd, args):
				return true
			return prev_cmd is Callable and bool(prev_cmd.call(c, cmd, args))


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


## True if any of the character's abilities uses one of these effect types (looked at once, on install).
static func _uses(ch: Champion, types: Array) -> bool:
	var text := JSON.stringify(ch.def.get("abilities", {})).replace(" ", "")
	for t in types:
		if text.contains('"type":"%s"' % t):
			return true
	return false


# ------------------------------------------------------------------ helpers ---

static func _cfg(ch: Unit) -> Dictionary:
	var r = ch.def.get("rules") if ch is Champion else null
	if r is Dictionary and r.get("burst_attack") is Dictionary:
		return r.burst_attack
	return {}


static func _n(d: Dictionary, key: String, def: float, ctx := {}) -> float:
	var v = d.get(key)
	if v == null:
		return def
	return Effects.num(v, ctx, def)


static func _add_self(u: Unit, type: String, id: String, time: float, extra := {}) -> void:
	var s := {"type": type, "id": id, "time": time}
	s.merge(extra, true)
	u.add_status(s, u, "%d:%s:%s" % [u.net_id, id, type])


## Every peer: remembers what the hooks above need from the one-shot events.
static func _seen_fx(w: World, d: Dictionary) -> void:
	if w.get_instance_id() != _world_id:
		_world_id = w.get_instance_id()
		_sent = {}
		_seen = {}
		_recover = {}
	if str(d.get("k", "")) in ["e_recover", "e_cancel"]:
		_recover[int(d.get("c", 0))] = float(w.time) + float(d.get("dur", 1.0))


static func _fx(w: World, d: Dictionary) -> void:
	d["always"] = true
	w.fx("mgfx", d)


## Seconds a burst takes now: `time` at the character's base attack speed, shorter with more.
static func burst_time(ch: Unit) -> float:
	var cfg := _cfg(ch)
	var base_as := float(ch.def.get("stats", {}).get("attack_speed", 0.625)) if ch is Champion else 0.625
	return clampf(_n(cfg, "time", 0.5) * base_as / maxf(float(ch.stats.attack_speed), 0.05), 0.08, 2.0)


## Hard crowd control (and enemy disarms) that stop a burst or the W lock from firing. The kit's own disarms
## (they only block the engine's normal attacks) don't count.
static func can_fire(ch: Unit) -> bool:
	if ch.dead or ch.forced != null:
		return false
	for s in ch.statuses:
		var t := str(s.type)
		if t in ["stun", "stasis", "sleep", "taunt", "guard"]:
			return false
		if t == "disarm" and not str(s.get("id", "")).begins_with("mg_"):
			return false
	return true


# ------------------------------------------------------------ burst attack ---

static func _attack(ch: Champion, t: Unit, launched := true) -> bool:
	if not is_instance_valid(t):
		return true
	var d := fire_burst(ch, t, launched)
	# The burst can't be cancelled: the attack recovery lasts the whole burst.
	ch.recovery_lock = maxf(ch.recovery_lock, d)
	ch.set_anim_lock(Unit.ANIM_ATTACK, d)
	# The clip's shot frames (hit .. land) stretch over the burst, so the four muzzle kicks match the bullets at any
	# attack speed; the settle frames after "land" play at the clip's fps and walking cuts them.
	ch.anim_span = d
	return true


## A burst of bullets at `t` (also used by the W lock). Returns the burst's length in seconds.
static func fire_burst(ch: Champion, t: Unit, launched := false, from_w := false) -> float:
	var cfg := _cfg(ch)
	var w: World = ch.world
	var shots := maxi(int(_n(cfg, "shots", 4.0)), 1)
	var d := burst_time(ch)
	var serial := int(ch.get_meta(BURST_META, 0)) + 1
	ch.set_meta(BURST_META, serial)
	var info := {"serial": serial, "landed": false, "target": t, "last": t.global_position, "shots": shots, "w": from_w}
	if not launched:   # W's bursts aren't engine attacks: fire the launch triggers here
		ch.trigger("attack_launch", t, null, {"crit_hit": false})
		if ch.rune_state != null:
			ch.rune_state.launch_attack(t)
	_fx(w, {"k": "burst", "c": ch.net_id, "t": t.net_id, "n": shots, "dur": d})
	if Game.debug_log:
		print("[kit] t=%.2f %s fires a burst of %d at %s over %.2fs" % [w.time, ch.display_name, shots, t.display_name, d])
	for i in shots:
		var at := d * float(i) / float(maxi(shots - 1, 1)) if shots > 1 else 0.0
		if i == 0:
			_bullet(ch, info, 0)
		else:
			w.schedule(at, func() -> void: _bullet(ch, info, i))
	return d


static func _bullet(ch: Champion, info: Dictionary, i: int) -> void:
	if not is_instance_valid(ch) or ch.dead or not can_fire(ch):
		return
	var cfg := _cfg(ch)
	var w: World = ch.world
	var t = info.target
	var aim: Vector2 = info.last
	var guide: Unit = null
	if is_instance_valid(t) and not t.dead:
		aim = t.global_position
		info.last = aim
		guide = t
	ch.face(aim)
	# The bullet flies on the ground (collision, homing) from just in front of him straight to the target; the
	# tracer is drawn lifted: from the barrel tip on the current frame to the target's chest, on one straight line
	# (look_state v0 -> v1 over len), so it never seems to bend out of the gun.
	var mz := muzzle(ch, aim)
	var gdir := ch.global_position.direction_to(aim)
	if gdir == Vector2.ZERO:
		gdir = Vector2(ch.facing, 0)
	var from := ch.global_position + gdir * minf(ch.radius * 0.6, ch.global_position.distance_to(aim) * 0.5)
	var dir := from.direction_to(aim)
	if dir == Vector2.ZERO:
		dir = gdir
	var chest := Vector2(0, -(t.radius * 0.55 if is_instance_valid(t) and t is Unit and not (t.is_structure) else 60.0))
	var col: Color = Color(str(cfg.get("color", "#ffd36a")))
	var p: Projectile = w.spawn("projectile", {"pos": from, "dir": dir, "team": ch.team, "radius": 3.5, "color": col, "look": "mg_bullet",
		"look_state": {"v0": mz - from, "v1": chest, "len": maxf(from.distance_to(aim), 1.0)}})
	p.mode = "ability"
	p.speed = _n(cfg, "speed", 2600.0)
	p.max_dist = from.distance_to(aim) + 350.0
	p.sweep_radius = _n(cfg, "width", 7.0)
	p.pierce = -1
	p.through_walls = true
	p.guide = guide
	var structs: bool = guide != null and (guide.is_structure or guide.is_ward)
	p.hits_structures = structs
	p.swept_hit = func(u: Unit) -> bool: return _bullet_hit(ch, info, u, i)
	_fx(w, {"k": "shot", "c": ch.net_id, "from": mz, "to": aim + chest, "i": i, "n": int(info.shots)})


static func bullet_damage(ch: Champion, crit: bool) -> Dictionary:
	var cfg := _cfg(ch)
	return {"physical": _n(cfg, "ad", 0.33) * ch.stats.attack_damage * (ch.stats.crit_damage if crit else 1.0),
		"magic": _n(cfg, "ap", 0.05) * ch.stats.ability_power * float(ch.get_meta("mg_ap_keep", 1.0))}


static func _bullet_hit(ch: Champion, info: Dictionary, u: Unit, i: int) -> bool:
	if not is_instance_valid(ch):
		return true
	var target = info.target
	# Structures and wards only stop the bullets aimed at them.
	if (u.is_structure or u.is_ward) and u != target:
		return false
	var cfg := _cfg(ch)
	var ap: float = ch.stats.ability_power
	var first := not bool(info.landed)
	info.landed = true
	var col: Color = Color(str(cfg.get("color", "#ffd36a")))
	var hit := {"vfx": "spark", "col": col, "dir": (u.global_position - ch.global_position).angle(), "onhit": true,
		"attack": first, "ability": "attack"}
	var crit := false
	if u.is_structure:
		var dmg := _n(cfg, "ad", 0.33) * ch.attack_damage_against(u)
		u.take_damage(dmg, ch, ch.attack_damage_type(u, ch.attack_def), hit)
	else:
		crit = ch.stats.crit_chance > 0.0 and randf() < ch.stats.crit_chance
		hit.crit = crit
		var amounts := bullet_damage(ch, crit)
		u.take_damage(amounts.physical, ch, "physical", hit)
		# rank_stats_keep_conversions: the AP ratio is divided back by any rank AP multiplier (passive unchanged).
		var mag: float = amounts.magic
		var mhit := {"col": Color(0.7, 0.45, 1.0), "proc": true, "dir": hit.dir}
		# W's bullets (fired by the lock at its target): `w_ap` x AP more, and the magic part also counts as an
		# ability hit and damage over time ("w", dot) for items and runes; the physical part stays the on-hit attack.
		if bool(info.get("w", false)):
			var wl := _w(ch)
			mag += Effects.num(wl.e.get("bullet_ap"), wl.ctx, 0.0) * ap if wl.get("e") is Dictionary else 0.0
			mhit.merge({"ability": str(wl.get("slot", "w")), "spell": true, "dot": true})
		if mag > 0.0 and not u.dead and not u.is_ward:
			# Part of the same bullet: tagged "proc" so runes count each bullet once (four bullets = four on-hits,
			# e.g. Press the Attack stacks from one burst), not twice.
			u.take_damage(mag, ch, "magic", mhit)
	# On-hit effects at `onhit` strength (damage, heals and shields scaled; "every N" counters count each bullet,
	# so four bullets at 25% equal one full set over time).
	var scale := _n(cfg, "onhit", 0.25)
	ch.energy = minf(ch.energy + 6.0 * scale, 100.0)
	if ch.energy >= 100.0 and ch.trig_by_event.has("energized"):
		ch.energy = 0.0
		ch.trigger("energized", u, null, {"crit_hit": crit, "onhit": true, "rank_mult": scale})
	ch.trigger("attack", u, null, {"crit_hit": crit, "onhit": true, "rank_mult": scale})
	var on := "structure" if u.is_structure or u.is_ward else ("champion" if u.is_champion else ("monster" if u is Monster else "minion"))
	_fx(ch.world, {"k": "hit", "c": ch.net_id, "p": u.global_position, "dir": Vector2.from_angle(float(hit.dir)), "u": u.net_id,
		"crit": crit, "i": i, "on": on, "blocked": is_instance_valid(target) and u != target})
	if Game.debug_log:
		print("[kit] t=%.2f bullet %d hits %s%s%s" % [ch.world.time, i + 1, u.display_name, " (CRIT)" if crit else "",
			" (blocked, aimed at %s)" % target.display_name if is_instance_valid(target) and u != target else ""])
	return true


## Where the bullets leave: the minigun muzzle (offset from the body toward the aim, a bit to his right).
static func muzzle(ch: Unit, aim: Vector2) -> Vector2:
	# With sprites: the minigun's barrel tip on the current frame (sockets.json from the animation).
	if ch.sprite != null and ch.sprite_info != null:
		return ch.global_position + MargulonFx.socket(ch, "muzzle")
	var dir := ch.global_position.direction_to(aim)
	if dir == Vector2.ZERO:
		dir = Vector2(ch.facing, 0)
	var right := dir.orthogonal()   # screen: rotated 90 degrees clockwise = his right side when y is down
	return ch.global_position + dir * ch.radius * 0.95 + right * ch.radius * 0.35 + Vector2(0, -ch.radius * 0.35)


## The multiplier the rules' rank_stats_mult puts on `stat` at the current ranks.
static func rank_mult(ch: Champion, stat: String) -> float:
	var rm = ch.def.rules.get("rank_stats_mult")
	var m := 1.0
	if rm is Dictionary:
		for slot in rm:
			var per = rm[slot]
			var rank := int(ch.ranks.get(str(slot), 0))
			if rank > 0 and per is Dictionary and per.has(stat):
				var v = per[stat]
				m *= float(v[mini(rank, v.size()) - 1]) if v is Array else float(v)
	return m


static func _keep_conversions(ch: Champion) -> void:
	var base: Array = ch.get_meta("mg_cv", [])
	for i in mini(base.size(), ch.stat_conversions.size()):
		var cv: Dictionary = ch.stat_conversions[i]
		cv.ratio = float(base[i]) / rank_mult(ch, str(cv.from))
	ch.set_meta("mg_ap_keep", 1.0 / rank_mult(ch, "ability_power"))


# ------------------------------------------------------------- Q: grenade ---

static func _grenade(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var w: World = Game.world
	if c == null or c.dead or w == null:
		return
	# Stunned (or knocked up, asleep, suppressed...) right as the throw comes out: no grenade.
	if c is Champion and (_held(c) or c.has_status("airborne") or c.has_status("knockup")):
		if Game.debug_log:
			print("[kit] t=%.2f %s is held: no grenade" % [w.time, c.display_name])
		return
	var origin: Vector2 = c.global_position
	var to: Vector2 = Vector2(ctx.get("pos", origin)) - origin
	if to.length() <= 1.0:
		to = Vector2(ctx.get("dir", Vector2(c.facing, 0))).normalized()
	var q := q_path(w, origin, origin + to, Effects.num(e.get("min_range"), ctx, 200.0), float(ctx.get("range", 950.0)),
		Effects.num(e.get("speed_time"), ctx, -1.0), bounce_bonus(e))
	var path: Array = q.path
	var dist: float = q.dist
	var dur: float = q.dur
	var dir: Vector2 = q.dir
	var g: MargulonOrd = w.spawn("mg_ord", {"pos": q.pts[0], "kind": "grenade", "team": c.team, "owner": c.net_id, "ang": dir.angle()})
	_fx(w, {"k": "q_throw", "c": c.net_id, "o": g.net_id, "pts": q.pts, "times": q.times, "dur": dur, "r": Effects.num(e.get("radius"), ctx, 300.0),
		"hw": Effects.num(e.get("hit_width"), ctx, 0.0)})
	if Game.debug_log:
		print("[kit] t=%.2f %s throws a grenade %.0f units (%d bounce(s)), %.2fs" % [w.time, c.display_name, dist, path.size() - 2, dur])
	var st := {"g": g, "path": path, "len": dist, "t0": float(w.time), "dur": dur, "e": e, "ctx": Effects.sub(ctx), "sight_t": 0.0,
		"bounce": 1, "legs": q.legs}
	_grenade_step(st)


## Extra distance a wall bounce adds, per bounce: the effect's "bounce_bonus" (default 350, 200, 100, 50, 25, then none).
static func bounce_bonus(e: Dictionary) -> Array:
	var b = e.get("bounce_bonus")
	return b if b is Array else [350.0, 200.0, 100.0, 50.0, 25.0]


## Q's throw from `origin` toward `aim`, the same for gameplay and the aim preview (MargulonFx calls it too):
## {"pts": PackedVector2Array (start, each wall bounce, end), "times": PackedFloat32Array (seconds from the throw
##  at each point), "dur", "dist" (total path length, bounce bonuses included), "dir", "path" (internal
##  [[point, distance]...]), "legs" (one per stretch between bounces: [start time, start distance, length of the
##  virtual throw it eases out over, its duration])}.
## Each wall bounce adds bonus distance (diminishing) and kicks the grenade back up to speed: from every bounce
## it eases out again as if freshly thrown over the distance still left, so it lands (and pops) later.
## speed_time < 0: the default flight time, 0.45 s + 1 s per 1600 units (0.25 s + 1 s per 1600 after a bounce).
static func q_path(w: World, origin: Vector2, aim: Vector2, min_range := 200.0, max_range := 950.0, speed_time := -1.0,
		bonus: Array = []) -> Dictionary:
	var to := aim - origin
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT
	var dist := clampf(to.length(), min_range, max_range)
	var path := _bounce_path(w, origin + dir * 30.0, dir, dist, bonus)
	var total: float = float(path[-1][1])
	var pts := PackedVector2Array()
	var times := PackedFloat32Array()
	var legs: Array = []
	var t := 0.0
	for i in path.size():
		pts.append(path[i][0])
		times.append(t)
		if i == path.size() - 1:
			break
		var s0: float = float(path[i][1])
		var seg: float = float(path[i + 1][1]) - s0
		# The first leg is the plain throw (ease-out over the aimed distance); after a bounce it eases out again
		# over everything still left, bonus included.
		var rem: float = maxf(dist if i == 0 else total - s0, seg)
		var d: float
		if i == 0:
			d = speed_time if speed_time >= 0.0 else 0.45 + rem / 1600.0
		else:
			d = 0.25 + rem / 1600.0
		# Inverse of the ease-out s = rem * (1 - (1 - f)^2): the time this leg takes to cover `seg`.
		var lt := d * (1.0 - sqrt(maxf(1.0 - seg / maxf(rem, 0.001), 0.0)))
		legs.append([t, s0, rem, d])
		t += lt
	times[times.size() - 1] = t
	return {"pts": pts, "times": times, "dur": t, "dist": total, "dir": dir, "path": path, "legs": legs}


## Distance along the path `el` seconds after the throw (the legs from q_path).
static func q_progress(legs: Array, el: float, total: float) -> float:
	for i in range(legs.size() - 1, -1, -1):
		var lg: Array = legs[i]
		if el >= float(lg[0]):
			var f := clampf((el - float(lg[0])) / maxf(float(lg[3]), 0.001), 0.0, 1.0)
			return minf(float(lg[1]) + float(lg[2]) * (1.0 - (1.0 - f) * (1.0 - f)), total)
	return 0.0


## The grenade's path: [[point, distance along the path]...], reflected off walls until `dist` is used up.
static func _bounce_path(w: World, from: Vector2, dir: Vector2, dist: float, bonus: Array = []) -> Array:
	var out: Array = [[from, 0.0]]
	var p := from
	var d := dir
	var left := dist
	var used := 0.0
	var guard := 0
	while left > 0.5 and guard < 8:
		guard += 1
		var hit := w.map.wall_distance(p, d, left)
		if hit == INF or hit >= left:
			p += d * left
			used += left
			out.append([p, used])
			break
		var step := maxf(hit - 6.0, 0.0)
		var at := p + d * step
		d = _glance(w, at, d)
		used += step
		left -= maxf(step, 4.0)
		# Each wall hit sends it on a fixed distance (bounce_bonus: shorter each time, then it stops at the wall),
		# the same however far it was aimed, so bank shots are easy to learn. Without a list it keeps what was left.
		var k := out.size() - 1
		if not bonus.is_empty():
			left = maxf(float(bonus[k]), 0.0) if k < bonus.size() else 0.0
		p = at
		out.append([p, used])
	return out


## A wall hit: the grenade glances off at an angle (mirror about the wall's surface), never straight back.
## The surface normal comes from sampling the walls around the hit point, so diagonal and curved walls work too.
static func _glance(w: World, at: Vector2, d: Vector2) -> Vector2:
	var n := Vector2.ZERO
	for i in 24:
		var o := Vector2.from_angle(TAU * float(i) / 24.0)
		for r in [14.0, 28.0]:
			if w.map.is_wall(at + o * r):
				n -= o
	if n.length() < 0.01:
		n = -d
	n = n.normalized()
	if d.dot(n) > 0.0:
		n = -n
	var out := d - 2.0 * d.dot(n) * n
	# Head-on: still deflect to one side (at least 40 degrees off the way it came) so it never bounces straight back.
	var off := out.angle_to(-d)
	var min_off := deg_to_rad(40.0)
	if absf(off) < min_off:
		var side := 1.0 if off <= 0.0 else -1.0
		if absf(off) < 0.001:
			side = 1.0 if d.orthogonal().dot(n) >= 0.0 else -1.0
		out = (-d).rotated(side * min_off)
		# Keep it out of the wall.
		if out.dot(n) < 0.15:
			out = (out - n * out.dot(n) + n * 0.15).normalized()
	return out.normalized()


static func _path_point(path: Array, s: float) -> Vector2:
	for i in range(1, path.size()):
		var a: Array = path[i - 1]
		var b: Array = path[i]
		if s <= float(b[1]) or i == path.size() - 1:
			var seg := maxf(float(b[1]) - float(a[1]), 0.001)
			return Vector2(a[0]).lerp(Vector2(b[0]), clampf((s - float(a[1])) / seg, 0.0, 1.0))
	return Vector2(path[-1][0])


static func _grenade_step(st: Dictionary) -> void:
	var w: World = Game.world
	var g: MargulonOrd = st.g
	if w == null or not is_instance_valid(g):
		return
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var el := float(w.time) - float(st.t0)
	var f := clampf(el / maxf(float(st.dur), 0.05), 0.0, 1.0)
	var legs: Array = st.legs
	var s := q_progress(legs, el, float(st.len)) if f < 1.0 else float(st.len)   # eases out, kicked back up at each bounce
	var path: Array = st.path
	var p := _path_point(path, s)
	var prev := g.global_position
	g.global_position = p
	if p.distance_to(prev) > 0.5:
		g.ang = (p - prev).angle()
	g.u = f
	# Height: one lob per leg, each lower than the last (the first one big).
	var leg := 0
	for i in legs.size():
		if el >= float(legs[i][0]):
			leg = i
	var l0: float = float(legs[leg][0]) if legs.size() > 0 else 0.0
	var l1: float = float(legs[leg + 1][0]) if leg + 1 < legs.size() else float(st.dur)
	var lf := clampf((el - l0) / maxf(l1 - l0, 0.01), 0.0, 1.0)
	g.z = 70.0 * pow(0.45, leg) * sin(PI * minf(lf * (1.15 if leg + 1 >= legs.size() else 1.0), 1.0))
	var b := int(st.bounce)
	if b < path.size() - 1 and s >= float(path[b][1]) and b < path.size() - 1 and b > 0:
		_fx(w, {"k": "q_bounce", "p": Vector2(path[b][0]), "o": g.net_id})
		st.bounce = b + 1
	elif b == 0:
		st.bounce = 1
	# Vision around the grenade while it flies.
	st.sight_t = float(st.sight_t) - w.get_physics_process_delta_time()
	if float(st.sight_t) <= 0.0:
		st.sight_t = 0.25
		Effects.run([{"type": "sight", "at": "pos", "radius": Effects.num(e.get("sight"), ctx, 350.0), "duration": 0.35}], Effects.sub(ctx, {"pos": p}))
	# Impact: a thin hitbox in flight that only enemy champions trigger. The grenade pops at once and stuns.
	var hw := Effects.num(e.get("hit_width"), ctx, 0.0)
	if hw > 0.0 and f < 1.0 and f > 0.0:
		var hit := _grenade_impact(w, g, prev, p, hw, Effects.num(e.get("hit_body"), ctx, 0.25))
		if hit != null:
			_fx(w, {"k": "q_hit", "p": p, "u": hit.net_id, "o": g.net_id})
			if Game.debug_log:
				print("[kit] t=%.2f the grenade hits %s in flight" % [w.time, hit.display_name])
			var sd := Effects.num(e.get("stun"), ctx, 0.0)
			if sd > 0.0:
				Effects.run([{"type": "stun", "duration": sd}], Effects.sub(ctx, {"target": hit, "pos": p}))
			_grenade_boom(st, p)
			return
	if f >= 1.0:
		var fuse := Effects.num(e.get("fuse"), ctx, 0.0)
		if fuse <= 0.0:
			_grenade_boom(st, p)
			return
		# Landed: one short hop forward along the throw, then it pops.
		var dir: Vector2 = Vector2.from_angle(float(g.ang))
		var hop := 45.0
		var hop_to := p + dir * hop
		if w.map.wall_distance(p, dir, hop + 10.0) != INF:
			hop_to = p
		_fx(w, {"k": "q_land", "p": p, "to": hop_to, "fuse": fuse, "o": g.net_id})
		if Game.debug_log:
			print("[kit] t=%.2f the grenade lands, fuse %.2fs" % [w.time, fuse])
		st.land_t = float(w.time)
		st.land_p = p
		st.hop_to = hop_to
		st.fuse = fuse
		w.schedule(0.0, func() -> void: _grenade_fuse(st))
		return
	w.schedule(0.0, func() -> void: _grenade_step(st))


static func _grenade_impact(w: World, g: MargulonOrd, a: Vector2, b: Vector2, hw: float, body := 0.25) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in w.units:
		if u.dead or u.team == g.team or not u.is_champion or not u.targetable():
			continue
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(u.global_position, a, b)
		var d: float = q.distance_to(u.global_position)
		# Tiny contact: the grenade's own little hitbox (hit_width, the circle drawn around it) against the
		# middle of the champion's body (hit_body of its radius), not the whole gameplay radius.
		if d <= hw + u.radius * body and d < bd:
			bd = d
			best = u
	return best


static func _grenade_fuse(st: Dictionary) -> void:
	var w: World = Game.world
	var g: MargulonOrd = st.g
	if w == null or not is_instance_valid(g):
		return
	var k := clampf((float(w.time) - float(st.land_t)) / maxf(float(st.fuse), 0.01), 0.0, 1.0)
	var p: Vector2 = Vector2(st.land_p).lerp(Vector2(st.hop_to), 1.0 - (1.0 - k) * (1.0 - k))
	g.global_position = p
	g.u = 1.0
	g.z = 18.0 * sin(PI * minf(k * 1.4, 1.0))
	if k >= 1.0:
		_grenade_boom(st, p)
		return
	w.schedule(0.0, func() -> void: _grenade_fuse(st))


static func _grenade_boom(st: Dictionary, p: Vector2) -> void:
	var w: World = Game.world
	var g: MargulonOrd = st.g
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var r := Effects.num(e.get("radius"), ctx, 300.0)
	if is_instance_valid(g):
		w.despawn(g)
	_fx(w, {"k": "q_boom", "p": p, "r": r})
	w.shake_at(p, 10.0)
	Effects.run([{"type": "sight", "at": "pos", "radius": r + 100.0, "duration": Effects.num(e.get("sight_after"), ctx, 2.0)}], Effects.sub(ctx, {"pos": p}))
	if Game.debug_log:
		print("[kit] t=%.2f the grenade explodes at %s (radius %.0f)" % [w.time, str(p.round()), r])
	Effects.run(e.get("on_explode"), Effects.sub(ctx, {"pos": p, "origin": p, "aoe": true}))


# -------------------------------------------------------------- W: lock on ---

static func _w(ch: Champion) -> Dictionary:
	if not ch.has_meta(W_META):
		ch.set_meta(W_META, {"on": false})
	return ch.get_meta(W_META)


static func lock_active(ch: Unit) -> bool:
	return ch is Champion and ch.has_meta(W_META) and bool(ch.get_meta(W_META).get("on", false))


static func _lock_on(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var t = ctx.get("target")
	if not (c is Champion) or c.dead or not (t is Unit) or t == c:
		return
	var ch: Champion = c
	var w: World = ch.world
	var slot := str(ctx.get("src_slot", "w"))
	var st := _w(ch)
	var dur := Effects.num(e.get("duration"), ctx, 4.0)
	st.on = true
	st.slot = slot
	st.t = t
	st.e = e
	st.ctx = Effects.sub(ctx)
	st.start = float(w.time)
	st.until = float(w.time) + dur if dur > 0.0 else INF
	st.next_shot = float(w.time)
	ch.cooldowns[slot] = 0.0
	ch.slot_marks[slot] = Color(1.0, 0.55, 0.15)
	_add_self(ch, "disarm", "mg_w_d", 9999.0)
	_add_self(ch, "buff", "mg_w_as", 9999.0, {"add": {"bonus_attack_speed": 0.0, "attack_speed_cap": Effects.num(e.get("lift_as_cap"), ctx, 97.5)}, "mult": {}, "hidden": true, "anim_set": "w"})
	_add_self(ch, "slow", "mg_w_slow", 9999.0, {"amount": 0.0})
	ch.cancel_attack_windup(true)
	ch.attack_target = null
	_update_w_ramps(ch, st)
	_fx(w, {"k": "w_on", "c": ch.net_id, "t": t.net_id})
	if Game.debug_log:
		print("[kit] t=%.2f %s locks onto %s (%s)" % [w.time, ch.display_name, t.display_name, "%.0fs" % dur if dur > 0.0 else "no time limit"])
	_sync(ch, true)


static func _update_w_ramps(ch: Champion, st: Dictionary) -> void:
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var el := float(ch.world.time) - float(st.start)
	# as_max / slow_max are optional caps: without them both ramps keep growing (the slow tops out at the engine's 99%).
	var bas := Effects.num(e.get("as_start"), ctx, 0.2) + Effects.num(e.get("as_step"), ctx, 0.15) * floorf(el)
	if e.has("as_max"):
		bas = minf(bas, Effects.num(e.as_max, ctx, 0.6))
	var slw := Effects.num(e.get("slow_start"), ctx, 0.1) + Effects.num(e.get("slow_step"), ctx, 0.05) * floorf(el)
	if e.has("slow_max"):
		slw = minf(slw, Effects.num(e.slow_max, ctx, 0.3))
	slw = minf(slw, 0.95)
	st.bonus_as = bas
	st.slow = slw
	var b := ch.find_status("mg_w_as")
	if not b.is_empty() and absf(float(b.add.get("bonus_attack_speed", 0.0)) - bas) > 0.0001:
		b.add["bonus_attack_speed"] = bas
		ch.stats_dirty = true
	var s := ch.find_status("mg_w_slow")
	if not s.is_empty() and absf(float(s.get("amount", 0.0)) - slw) > 0.0001:
		s.amount = slw
		ch.stats_dirty = true


## why: "time", "dead" (target died), "range", "recast", "death" (Margulon died)
static func end_lock(ch: Champion, why: String) -> void:
	var st := _w(ch)
	if not bool(st.get("on", false)):
		return
	var w: World = ch.world
	st.on = false
	var slot := str(st.get("slot", "w"))
	for id in ["mg_w_d", "mg_w_as", "mg_w_slow"]:
		ch.remove_status_id(id)
	ch.stats_dirty = true
	ch.slot_marks.erase(slot)
	ch.slot_badges.erase(slot)
	var ab = ch.base_ability(slot)
	if ab != null:
		var cd := ch.ability_cooldown(ab)
		ch.cooldowns[slot] = cd
		ch.cd_total[slot] = maxf(cd, 0.01)
	var t = st.get("t")
	if why == "recast" and not ch.dead:
		var e: Dictionary = st.e
		var ctx: Dictionary = st.ctx
		var et := Effects.num(e.get("end_time"), ctx, 1.0)
		_add_self(ch, "disarm", "mg_w_end_d", et)
		_add_self(ch, "no_cast", "mg_w_end_c", et)
		_add_self(ch, "slow", "mg_w_end_s", et, {"amount": Effects.num(e.get("end_slow"), ctx, 0.3)})
		_add_self(ch, "buff", "mg_w_end_a", et, {"add": {}, "mult": {}, "hidden": true, "anim_set": "wend"})
		_fx(w, {"k": "w_end", "c": ch.net_id, "dur": et})
	_fx(w, {"k": "w_off", "c": ch.net_id, "t": t.net_id if is_instance_valid(t) else 0, "why": why, "recast": why == "recast"})
	if Game.debug_log:
		print("[kit] t=%.2f %s's lock ends (%s) after %.2fs; cooldown %.1f" % [w.time, ch.display_name, why, float(w.time) - float(st.start),
			ch.cooldowns.get(slot, 0.0)])
	_sync(ch, true)


static func _tick_w(ch: Champion) -> void:
	var st := _w(ch)
	if not bool(st.get("on", false)):
		return
	var w: World = ch.world
	var now := float(w.time)
	if ch.dead:
		end_lock(ch, "death")
		return
	# A stun only pauses the shooting (can_fire); a silence breaks the lock.
	if ch.has_status("silence"):
		end_lock(ch, "silence")
		return
	var t = st.get("t")
	if not is_instance_valid(t) or t.dead:
		end_lock(ch, "dead")
		return
	var e: Dictionary = st.e
	if ch.global_position.distance_to(t.global_position) > Effects.num(e.get("break_range"), st.ctx, 900.0):
		end_lock(ch, "range")
		return
	if now >= float(st.until) - 0.0001:
		end_lock(ch, "time")
		return
	_update_w_ramps(ch, st)
	var left := float(st.until) - now
	ch.slot_badges[str(st.slot)] = "%.1f" % left if left < 1.0e6 else "~"
	# Fire bursts on the attack timer, ignoring attack range. Can't shoot what it can't see or target.
	if now >= float(st.next_shot) and can_fire(ch) and t.targetable() and t.visible_to(ch.team):
		var period := 1.0 / maxf(float(ch.stats.attack_speed), 0.05)
		var d := fire_burst(ch, t, false, true)
		st.next_shot = now + period
		ch.play_action("attack", 0.0)
		ch.anim_windup = 0.001   # W's bursts start at once: skip the clip's wind-up frames
		ch.anim_span = d


# ------------------------------------------------------------- E: rocket ---

static func _e(ch: Champion) -> Dictionary:
	if not ch.has_meta(E_META):
		ch.set_meta(E_META, {"mode": "idle"})
	return ch.get_meta(E_META)


static func e_mode(ch: Unit) -> String:
	return str(ch.get_meta(E_META).get("mode", "idle")) if ch is Champion and ch.has_meta(E_META) else "idle"


static func _rocket(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	if not (c is Champion) or c.dead:
		return
	var ch: Champion = c
	var w: World = ch.world
	var st := _e(ch)
	var slot := str(ctx.get("src_slot", "e"))
	st.mode = "aim"
	st.slot = slot
	st.e = e
	st.ctx = Effects.sub(ctx)
	st.start = float(w.time)
	st.hover = 0
	st.fill = 0.0
	st.lock = 0
	st.rocket = null
	st.release = false
	st.armed_at = float(w.time) + Effects.num(e.get("arm_time"), ctx, 0.0) * as_factor(ch)
	ch.cooldowns[slot] = 0.0
	ch.slot_marks[slot] = Color(0.75, 0.45, 1.0)
	ch.cancel_attack_windup(true)
	ch.attack_target = null
	ch.move_goal = null
	ch.amove = null
	ch.path = PackedVector2Array()
	_add_self(ch, "disarm", "mg_e_d", 9999.0)
	_add_self(ch, "buff", "mg_e_a", 9999.0, {"add": {}, "mult": {}, "hidden": true, "anim_set": "aim"})
	_fx(w, {"k": "e_aim", "c": ch.net_id})
	if Game.debug_log:
		print("[kit] t=%.2f %s aims the rocket launcher" % [w.time, ch.display_name])
	_sync(ch, true)


## The point the player aims at: the cursor; bots aim at their focus.
static func _cursor(ch: Champion) -> Vector2:
	if not ch.is_bot and ch.cursor_pos.is_finite():
		return ch.cursor_pos
	var f = ch.get_meta(BOT_META, {}).get("e_target") if ch.has_meta(BOT_META) else null
	if is_instance_valid(f) and not f.dead:
		return f.global_position
	if is_instance_valid(ch.attack_target):
		return ch.attack_target.global_position
	return ch.global_position + Vector2(ch.facing, 0) * 600.0


## Bonus attack speed shortens E's arm time and end lag: 1 / (1 + bonus AS), at least half.
static func as_factor(ch: Unit) -> float:
	return maxf(1.0 / maxf(1.0 + float(ch.stats.get("bonus_attack_speed", 0.0)), 0.01), 0.5)


## The lock tolerance around the cursor: lock_range + lock_range_grow x (Margulon to cursor).
static func lock_tolerance(ch: Champion, e: Dictionary, ctx: Dictionary, cur: Vector2) -> float:
	return Effects.num(e.get("lock_range"), ctx, 160.0) + Effects.num(e.get("lock_range_grow"), ctx, 0.0) * ch.global_position.distance_to(cur)


## Can't pull the trigger right now (hard CC): the aim and lock stay, a requested shot waits.
static func _held(ch: Champion) -> bool:
	return ch.has_status("stun") or ch.has_status("stasis") or ch.has_status("sleep") or ch.has_status("suppress") or ch.forced != null


## Release / recast / click while aiming: fires once the launcher is armed (an early request waits for it).
static func request_fire(ch: Champion) -> void:
	var st := _e(ch)
	if str(st.get("mode", "")) != "aim":
		return
	if float(ch.world.time) >= float(st.get("armed_at", 0.0)) and not _held(ch):
		fire_rocket(ch)
	else:
		st.release = true


static func _tick_e(ch: Champion, delta: float) -> void:
	var st := _e(ch)
	var mode := str(st.get("mode", "idle"))
	if mode == "idle":
		return
	var w: World = ch.world
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	if mode == "aim":
		# Dead, or the aim stance was stripped from outside (e.g. a test clearing every status): stop aiming.
		if ch.dead or ch.find_status("mg_e_a").is_empty():
			_e_reset(ch)
			return
		# A silence puts the launcher away; a stun only holds the trigger (the aim and lock stay).
		if ch.has_status("silence"):
			abort_aim(ch, "silence")
			return
		var cur := _cursor(ch)
		var lr := lock_tolerance(ch, e, ctx, cur)
		st.tol = lr
		var best: Unit = null
		var bd := INF
		var reach := Effects.num(e.get("lock_range_max"), ctx, 1300.0)
		for u in w.units:
			if u.dead or u.team == ch.team or u.is_structure or u.is_ward or u is Minion or not u.targetable() or not u.visible_to(ch.team):
				continue
			if ch.global_position.distance_to(u.global_position) > reach:
				continue
			var d: float = u.global_position.distance_to(cur) - u.radius
			if d <= lr and d < bd:
				bd = d
				best = u
		var hid := best.net_id if best != null else 0
		if hid != int(st.hover):
			st.hover = hid
			st.fill = 0.0
		if best != null and hid != int(st.lock):
			st.fill = minf(float(st.fill) + delta / maxf(Effects.num(e.get("lock_time"), ctx, 0.75), 0.01), 1.0)
			if float(st.fill) >= 1.0:
				st.lock = hid
				_fx(w, {"k": "e_lock", "c": ch.net_id, "t": hid})
				if Game.debug_log:
					print("[kit] t=%.2f %s locks the rocket onto %s" % [w.time, ch.display_name, best.display_name])
		var lk = w.entities.get(int(st.lock))
		if int(st.lock) != 0 and (not (lk is Unit) or lk.dead or not lk.visible_to(ch.team)):
			st.lock = 0
		# He keeps the launcher on what he's aiming at: the lock, else the enemy being locked, else the cursor.
		if not _held(ch):
			var look: Vector2 = cur
			if int(st.lock) != 0 and lk is Unit:
				look = lk.global_position
			elif best != null:
				look = best.global_position
			ch.face(look)
		var ready := float(w.time) >= float(st.get("armed_at", 0.0)) and not _held(ch)
		# Bots fire once locked (or after a moment without a target in reach).
		if ready and bool(st.get("release", false)):
			fire_rocket(ch)
		elif ready and ch.is_bot and (int(st.lock) != 0 or float(w.time) - float(st.start) > 2.5):
			fire_rocket(ch)
		elif ready and float(w.time) - float(st.start) > Effects.num(e.get("max_aim"), ctx, 8.0):
			fire_rocket(ch)
		if str(st.get("mode", "")) != "aim":
			return
		_sync(ch, false)
	elif mode == "fly":
		_fly(ch, st, delta)
		# While it flies he keeps facing it: the homing target, or the steered rocket itself.
		if str(st.get("mode", "")) == "fly" and not ch.dead and not _held(ch):
			var ft = st.get("target")
			var fr = st.get("rocket")
			if bool(st.get("homing", false)):
				# a homing rocket lets him walk again: only while he stands still does he watch its target
				if is_instance_valid(ft) and not ft.dead and ch.velocity.length() < 5.0 and ch.attack_target == null:
					ch.face(ft.global_position)
			elif is_instance_valid(fr):
				ch.face(fr.global_position)
		_sync(ch, false)


## Recast / click while aiming: fires.
static func fire_rocket(ch: Champion) -> void:
	var st := _e(ch)
	if str(st.get("mode", "")) != "aim":
		return
	var w: World = ch.world
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	# Firing costs extra mana on top of the activation; without it the launcher goes away.
	var fc := Effects.num(e.get("fire_cost"), ctx, 0.0)
	if fc > 0.0 and ch.stats.max_mana > 0.0:
		if ch.mana < fc - 0.001:
			abort_aim(ch, "mana")
			return
		ch.mana -= fc
	var lk = w.entities.get(int(st.lock))
	# A lock only counts while the target is within lock_range of Margulon (centre to centre), at lock and at fire.
	var homing: bool = lk is Unit and not lk.dead and ch.global_position.distance_to(lk.global_position) <= Effects.num(e.get("lock_range_max"), ctx, 1300.0)
	var cur := _cursor(ch)
	var dir: Vector2 = ch.global_position.direction_to(lk.global_position if homing else cur)
	if dir == Vector2.ZERO:
		dir = Vector2(ch.facing, 0)
	ch.face(ch.global_position + dir * 10.0)
	var from := ch.global_position + dir * ch.radius * 0.9 + Vector2(0, -ch.radius * 0.5)
	var hc: Dictionary = e.get("homing", {}) if e.get("homing") is Dictionary else {}
	var sc: Dictionary = e.get("steer", {}) if e.get("steer") is Dictionary else {}
	var r: MargulonOrd = w.spawn("mg_ord", {"pos": from, "kind": "rocket", "team": ch.team, "owner": ch.net_id, "ang": dir.angle(), "steered": not homing})
	r.z = 40.0
	st.mode = "fly"
	st.rocket = r
	st.homing = homing
	st.target = lk if homing else null
	st.last = lk.global_position if homing else cur
	var lc: Dictionary = e.get("launch", {}) if e.get("launch") is Dictionary else {}
	st.drift = Effects.num(lc.get("drift"), ctx, 0.0)
	st.lit = float(st.drift) <= 0.0
	st.dir = dir
	st.vel = dir * (Effects.num(lc.get("speed"), ctx, 700.0) if not bool(st.lit) else Effects.num((hc if homing else sc).get("speed"), ctx, 300.0 if homing else 500.0))
	st.fly_start = float(w.time)
	st.sight_t = 0.0
	st.cam_t = 0.0
	ch.remove_status_id("mg_e_a")
	ch.play_action("cast_e_recast", 0.0)
	_fx(w, {"k": "e_fire", "c": ch.net_id, "o": r.net_id, "from": from, "dir": dir, "homing": homing, "t": lk.net_id if homing else -1})
	if homing:
		# Homing: the end lag starts now; he is free again after it while the rocket flies on.
		var lag := Effects.num(e.get("end_lag"), ctx, 1.0) * as_factor(ch)
		_add_self(ch, "busy", "mg_e_lag", lag)
		ch.remove_status_id("mg_e_d")
	if Game.debug_log:
		print("[kit] t=%.2f %s fires a %s rocket%s" % [w.time, ch.display_name, "homing" if homing else "steered",
			" at " + lk.display_name if homing else ""])
	_sync(ch, true)


static func _fly(ch: Champion, st: Dictionary, delta: float) -> void:
	var w: World = ch.world
	var r = st.get("rocket")
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	if not is_instance_valid(r):
		_e_reset(ch)
		return
	# Margulon dies: the rocket explodes where it is.
	if ch.dead:
		explode_rocket(ch, "death")
		return
	var homing := bool(st.homing)
	var p: Vector2 = r.global_position
	var v: Vector2 = st.vel
	var hc0: Dictionary = e.get("homing", {}) if e.get("homing") is Dictionary else {}
	var sc0: Dictionary = e.get("steer", {}) if e.get("steer") is Dictionary else {}
	var since := float(w.time) - float(st.fly_start)
	if not bool(st.get("lit", true)):
		# Kicked out of the tube: it coasts forward, nearly stops, then the motor ignites.
		var lc: Dictionary = e.get("launch", {}) if e.get("launch") is Dictionary else {}
		var k := clampf(since / maxf(float(st.drift), 0.01), 0.0, 1.0)
		var v0 := Effects.num(lc.get("speed"), ctx, 700.0)
		var v1 := Effects.num(lc.get("min_speed"), ctx, 60.0)
		v = Vector2(st.dir) * lerpf(v0, v1, 1.0 - (1.0 - k) * (1.0 - k))
		if k >= 1.0:
			st.lit = true
			v = Vector2(st.dir) * Effects.num((hc0 if homing else sc0).get("speed"), ctx, 300.0 if homing else 500.0)
			_fx(w, {"k": "e_ignite", "o": r.net_id, "p": p})
			if Game.debug_log:
				print("[kit] t=%.2f the rocket ignites" % w.time)
	elif homing:
		var hc: Dictionary = e.get("homing", {}) if e.get("homing") is Dictionary else {}
		var t = st.get("target")
		if is_instance_valid(t) and not t.dead:
			st.last = t.global_position
		var to: Vector2 = Vector2(st.last) - p
		var spd := minf(v.length() + Effects.num(hc.get("accel"), ctx, 1600.0) * delta, Effects.num(hc.get("max_speed"), ctx, 2200.0))
		v = to.normalized() * spd if to.length() > 1.0 else v
		if to.length() <= spd * delta + 10.0 and not (is_instance_valid(t) and not t.dead):
			r.global_position = Vector2(st.last)
			explode_rocket(ch, "spot")
			return
	else:
		var sc: Dictionary = sc0
		var goal := _cursor(ch)
		var to := goal - p
		if sc.has("turn"):
			# Heading-based: it turns at most `turn` degrees a second and never stops, so it can't pivot on the spot.
			var h := v.angle() if v.length() > 1.0 else Vector2(st.dir).angle()
			if to.length() > 6.0:
				var diff := wrapf(to.angle() - h, -PI, PI)
				var mx := deg_to_rad(Effects.num(sc.get("turn"), ctx, 80.0)) * delta
				h += clampf(diff, -mx, mx)
			var spd := minf(v.length() + Effects.num(sc.get("accel"), ctx, 1500.0) * delta, Effects.num(sc.get("max_speed"), ctx, 1300.0))
			v = Vector2.from_angle(h) * spd
		else:
			if to.length() > 6.0:
				v += to.normalized() * Effects.num(sc.get("accel"), ctx, 1700.0) * delta
			v *= maxf(1.0 - Effects.num(sc.get("drag"), ctx, 0.9) * delta, 0.0)
			v = v.limit_length(Effects.num(sc.get("max_speed"), ctx, 1300.0))
	# The caster's camera follows the rocket for its whole flight (drift, steered or homing), re-sent often so a
	# dropped or early message (before the rocket exists on the client) never leaves the camera behind.
	# Only a steered rocket: an auto-aimed (homing) one flies itself and the camera stays on Margulon.
	st.cam_t = float(st.get("cam_t", 0.0)) - delta
	if not homing and float(st.cam_t) <= 0.0:
		st.cam_t = 0.15
		w.fx("camera", {"v": ch.net_id, "t": r.net_id, "dur": 0.5})
	# Time limits: 20 s for both shots, a homing rocket also gives up after homing.max_time (4 s) and explodes in place.
	var flown := float(w.time) - float(st.fly_start)
	var limit := Effects.num(e.get("max_time"), ctx, 20.0)
	if homing:
		var hm: Dictionary = e.get("homing", {}) if e.get("homing") is Dictionary else {}
		limit = minf(limit, Effects.num(hm.get("max_time"), ctx, 4.0) + float(st.get("drift", 0.0)))
	if flown >= limit:
		explode_rocket(ch, "time")
		return
	var np := w.map.clamp_inside(p + v * delta)
	r.global_position = np
	r.u = v.length()
	if v.length() > 1.0:
		r.ang = v.angle()
	st.vel = v
	# Vision around the rocket.
	# Vision around the rocket, a little ahead of it, refreshed often so it moves smoothly.
	# Snappy: refreshed every 0.08 s with a short life (sight_life), so it sticks to the rocket instead of smearing
	# a trail of old circles behind it.
	st.sight_t = float(st.sight_t) - delta
	if float(st.sight_t) <= 0.0:
		st.sight_t = 0.08
		# One cone: a row of circles from the rocket forward, growing from sight_back at the rocket to `sight` at
		# sight_ahead, so there's no seam between a circle on the rocket and one ahead of it.
		var hd := v.normalized() if v.length() > 1.0 else Vector2(st.dir)
		var far := Effects.num(e.get("sight_ahead"), ctx, 0.0)
		var r1 := Effects.num(e.get("sight"), ctx, 450.0)
		var r0 := Effects.num(e.get("sight_back"), ctx, r1 * 0.45)
		var life := Effects.num(e.get("sight_life"), ctx, 0.16)
		var n := 5
		var seq: Array = []
		for k in n:
			var f := float(k) / float(n - 1)
			seq.append({"type": "sight", "at": "pos", "radius": lerpf(r0, r1, f), "duration": life, "_p": np + hd * far * f})
		for sv in seq:
			Effects.run([sv], Effects.sub(ctx, {"pos": sv._p}))
	# Collisions along the step.
	var t2 = st.get("target")
	var minion_target: bool = homing and is_instance_valid(t2) and t2 is Minion
	for u in w.query_line(p, np, 18.0, ch.team):
		if u.is_ward or u.is_structure:
			continue
		var ok := false
		if homing:
			ok = u == t2 or u.is_champion or (u is Monster and bool(u.epic)) or (minion_target and u is Minion)
		else:
			ok = u.is_champion
		if ok:
			r.global_position = u.global_position
			explode_rocket(ch, "hit " + u.display_name)
			return


static func explode_rocket(ch: Champion, why: String) -> void:
	var st := _e(ch)
	if str(st.get("mode", "")) != "fly":
		return
	var w: World = ch.world
	var r = st.get("rocket")
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var p: Vector2 = r.global_position if is_instance_valid(r) else ch.global_position
	var rad := Effects.num(e.get("radius"), ctx, 350.0)
	var homing := bool(st.homing)
	if is_instance_valid(r):
		w.despawn(r)
	_fx(w, {"k": "e_boom", "p": p, "r": rad, "core": Effects.num(e.get("core"), ctx, 0.0)})
	w.shake_at(p, 16.0)
	if Game.debug_log:
		print("[kit] t=%.2f the rocket explodes (%s) at %s after %.2fs" % [w.time, why, str(p.round()), float(w.time) - float(st.get("fly_start", w.time))])
	Effects.run([{"type": "sight", "at": "pos", "radius": rad + 100.0, "duration": 1.0}], Effects.sub(ctx, {"pos": p}))
	Effects.run(e.get("on_explode"), Effects.sub(ctx, {"pos": p, "origin": p, "aoe": true}))
	if not homing and not ch.dead:
		# Steered: the end lag starts at the explosion.
		var lag := Effects.num(e.get("end_lag"), ctx, 1.0) * as_factor(ch)
		_add_self(ch, "busy", "mg_e_lag", lag)
		ch.play_action("cast_e", 0.0)
		w.fx("camera", {"v": ch.net_id, "t": ch.net_id, "dur": 0.05})
		_fx(w, {"k": "e_recover", "c": ch.net_id, "dur": lag})
	_e_reset(ch)


static func _e_reset(ch: Champion) -> void:
	var st := _e(ch)
	var slot := str(st.get("slot", "e"))
	var was := str(st.get("mode", "idle"))
	st.mode = "idle"
	st.rocket = null
	st.lock = 0
	st.fill = 0.0
	for id in ["mg_e_d", "mg_e_a"]:
		ch.remove_status_id(id)
	ch.slot_marks.erase(slot)
	if was != "idle":
		var ab = ch.base_ability(slot)
		if ab != null:
			var cd := ch.ability_cooldown(ab)
			ch.cooldowns[slot] = cd
			ch.cd_total[slot] = maxf(cd, 0.01)
	_sync(ch, true)


# ----------------------------------------------------------- R: gunship ---

static func _gunship(e: Dictionary, ctx: Dictionary) -> void:
	var c := Effects._caster(ctx)
	var w: World = Game.world
	if c == null or w == null:
		return
	var center: Vector2 = w.map.clamp_inside(Vector2(ctx.get("pos", c.global_position)))
	var rad := Effects.num(e.get("radius"), ctx, 900.0)
	var orbit := rad * Effects.num(e.get("orbit"), ctx, 0.72)
	var a0: float = (c.global_position - center).angle() if c.global_position.distance_to(center) > 1.0 else 0.0
	var h: MargulonOrd = w.spawn("mg_ord", {"pos": center + Vector2.from_angle(a0) * orbit, "kind": "gunship", "team": c.team, "owner": c.net_id,
		"center": center, "radius": rad, "ang": a0 + PI * 0.5})
	h.z = Effects.num(e.get("altitude"), ctx, 260.0)
	var shots := int(Effects.num(e.get("shots"), ctx, 30.0))
	h.u = shots
	var st := {"h": h, "e": e, "ctx": Effects.sub(ctx, {"aoe": false}), "center": center, "r": rad, "orbit": orbit, "a": a0,
		"t0": float(w.time), "until": float(w.time) + Effects.num(e.get("duration"), ctx, 8.0), "shots": shots,
		"next": float(w.time) + 0.6, "sight_t": 0.0, "fired": 0}
	_fx(w, {"k": "r_call", "c": c.net_id, "o": h.net_id, "p": center, "r": rad, "dur": float(st.until) - float(w.time), "shots": shots})
	if Game.debug_log:
		print("[kit] t=%.2f %s calls a gunship over %s (radius %.0f, %d shots, %.0fs)" % [w.time, c.display_name, str(center.round()), rad, shots,
			float(st.until) - float(w.time)])
	_gunship_step(st)


static func _gunship_step(st: Dictionary) -> void:
	var w: World = Game.world
	var h = st.get("h")
	if w == null or not is_instance_valid(h):
		return
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var dt: float = w.get_physics_process_delta_time()
	var now := float(w.time)
	var center: Vector2 = st.center
	var rad := float(st.r)
	# Fly mostly along the outer part of the circle, wobbling in and out a little.
	var speed := Effects.num(e.get("fly_speed"), ctx, 620.0)
	st.a = float(st.a) + speed / maxf(float(st.orbit), 1.0) * dt
	var wob := 1.0 + 0.12 * sin((now - float(st.t0)) * 1.7)
	var pos: Vector2 = center + Vector2.from_angle(float(st.a)) * float(st.orbit) * wob
	if pos.distance_to(h.global_position) > 0.5:
		h.ang = (pos - h.global_position).angle()
	h.global_position = pos
	var team := int(ctx.get("team", 0))
	st.sight_t = float(st.sight_t) - dt
	if float(st.sight_t) <= 0.0:
		st.sight_t = 0.5
		if w.fog != null:
			w.fog.add_sight(team, pos, 600.0, 0.6)
			# The whole area is revealed while the helicopter is up.
			w.fog.add_sight(team, center, Effects.num(e.get("sight"), ctx, rad), 0.6)
	var caster = ctx.get("caster")
	if not is_instance_valid(caster) or int(st.shots) <= 0 or now >= float(st.until):
		_fx(w, {"k": "r_end", "c": int(h.owner_id), "o": h.net_id, "p": pos, "ang": float(h.ang), "z": float(h.z)})
		w.despawn_later(h, 0.05)
		st.h = null
		if Game.debug_log:
			print("[kit] t=%.2f the gunship leaves (%d shots fired)" % [now, int(st.fired)])
		return
	var rate := maxf(Effects.num(e.get("rate"), ctx, 5.0), 0.1)
	# Margulon stunned / knocked up / asleep / suppressed: nobody is on the radio, so the gunship holds fire
	# (the clock keeps running, so a long stun costs shots). "cc_ends": true makes hard CC send it home instead.
	if caster is Champion and (_held(caster) or caster.has_status("airborne") or caster.has_status("knockup")):
		if bool(e.get("cc_ends", false)):
			st.until = now
		else:
			st.next = maxf(float(st.next), now + 1.0 / rate)
			if not bool(st.get("held", false)):
				st.held = true
				_fx(w, {"k": "r_hold", "o": h.net_id, "p": pos})
				if Game.debug_log:
					print("[kit] t=%.2f %s is held: the gunship holds fire" % [now, caster.display_name])
		w.schedule(0.0, func() -> void: _gunship_step(st))
		return
	st.held = false
	while now >= float(st.next) and int(st.shots) > 0:
		st.next = float(st.next) + 1.0 / rate
		var t := _gunship_target(w, pos, center, rad, team, Effects.num(e.get("champion_weight"), ctx, 0.5))
		if t == null:
			continue
		st.shots = int(st.shots) - 1
		st.fired = int(st.fired) + 1
		h.u = float(st.shots)
		_fx(w, {"k": "r_shot", "o": h.net_id, "from": pos, "z": float(h.z), "to": t.global_position, "u": t.net_id})
		Effects.run(e.get("on_shot"), Effects.sub(ctx, {"target": t, "pos": t.global_position, "origin": pos}))
	w.schedule(0.0, func() -> void: _gunship_step(st))


static func _gunship_target(w: World, from: Vector2, center: Vector2, rad: float, team: int, weight: float) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in w.units:
		if u.dead or u.team == team or u.is_structure or u.is_ward or not u.targetable() or not w.can_see(u, team):
			continue
		if u.global_position.distance_to(center) > rad + u.radius:
			continue
		var d: float = u.global_position.distance_to(from) * (weight if u.is_champion else 1.0)
		if d < bd:
			bd = d
			best = u
	return best


# -------------------------------------------------------------- hooks ---

static func _rooted(ch: Champion) -> bool:
	# While aiming or steering the rocket he stands still (Flash still works: it's a summoner spell).
	var m := e_mode(ch)
	if m == "aim" or (m == "fly" and not bool(_e(ch).get("homing", true))):
		ch.velocity = Vector2.ZERO
		return true
	return false


static func _cast_slot(ch: Champion, slot: String, _aim: Vector2, _tid: int) -> int:
	var w := _w(ch)
	if bool(w.get("on", false)) and str(w.get("slot", "")) == slot:
		end_lock(ch, "recast")
		return 1
	var st := _e(ch)
	var m := str(st.get("mode", "idle"))
	if m != "idle" and str(st.get("slot", "")) == slot:
		if m == "aim":
			request_fire(ch)
			return 1
		if m == "fly" and not bool(st.get("homing", true)):
			explode_rocket(ch, "recast")
			return 1
		return 0
	# While aiming or steering, no other abilities.
	if m == "aim" or (m == "fly" and not bool(st.get("homing", true))):
		return 0
	if _inner or not _locked_briefly(ch):
		return -1
	# Inside a short lock window (a burst, the E end lag, the W stop animation) the engine would drop the key press.
	# Remember it and cast on the first free frame, like League's input buffer.
	var ab = ch.base_ability(slot)
	if ab == null or int(ch.ranks.get(slot, 0)) <= 0 or float(ch.cooldowns.get(slot, 0.0)) > 0.0 or not ch.can_pay(ab):
		return -1
	ch.set_meta(BUF_META, {"slot": slot, "aim": _aim, "tid": _tid, "until": float(ch.world.time) + 1.2})
	if Game.debug_log:
		print("[kit] t=%.2f %s buffers %s until the lock window ends" % [ch.world.time, ch.display_name, slot.to_upper()])
	return 1


## A short window in which he can't cast, which the cast buffer waits out: the burst (attack recovery), E's end lag,
## W's stop animation. Hard CC is not buffered.
static func _locked_briefly(ch: Champion) -> bool:
	if ch.dead or ch.has_status("stun") or ch.has_status("silence") or ch.has_status("stasis") or ch.has_status("sleep") \
			or ch.has_status("taunt") or ch.forced != null:
		return false
	return ch.recovery_lock > 0.0 or not ch.find_status("mg_e_lag").is_empty() or not ch.find_status("mg_w_end_c").is_empty()


static func _tick_buffer(ch: Champion) -> void:
	if not ch.has_meta(BUF_META):
		return
	var b: Dictionary = ch.get_meta(BUF_META)
	if ch.dead or float(ch.world.time) > float(b.until):
		ch.remove_meta(BUF_META)
		return
	if _locked_briefly(ch):
		return
	ch.remove_meta(BUF_META)
	_inner = true
	var ok := ch.cast(str(b.slot), Vector2(b.aim), int(b.tid))
	_inner = false
	if Game.debug_log:
		print("[kit] t=%.2f %s casts buffered %s -> %s" % [ch.world.time, ch.display_name, str(b.slot).to_upper(), ok])


static func _command(ch: Champion, cmd: String, args: Array) -> bool:
	# Releasing the E key fires (a "press_cast" ability); left click fires too (hook "click_cast").
	if cmd == "slot_release" and args.size() >= 1:
		var st := _e(ch)
		if str(st.get("mode", "")) == "aim" and str(args[0]) == str(st.get("slot", "e")):
			request_fire(ch)
			return true
		return false
	# Walking, attacking or Stop while aiming puts the launcher away (the order then goes through).
	if e_mode(ch) == "aim" and cmd in ["stop", "move", "attack", "amove"]:
		abort_aim(ch, cmd)
	return false


## Puts the launcher away without firing: E goes on `abort_cooldown` (5 s), the activation mana stays spent and the
## put-away animation plays (`away_time`, he can't act meanwhile). why: "move" / "attack" / "amove" / "stop" /
## "silence" / "mana" (a silence or missing fire mana uses `cancel_cooldown`, 1 s).
static func abort_aim(ch: Champion, why: String) -> void:
	var st := _e(ch)
	if str(st.get("mode", "")) != "aim":
		return
	var e: Dictionary = st.e
	var ctx: Dictionary = st.ctx
	var slot := str(st.get("slot", "e"))
	st.mode = "idle"
	st.release = false
	for id in ["mg_e_d", "mg_e_a"]:
		ch.remove_status_id(id)
	ch.slot_marks.erase(slot)
	var forced := why == "silence" or why == "mana"
	var cd := Effects.num(e.get("cancel_cooldown"), ctx, 1.0) if forced else Effects.num(e.get("abort_cooldown"), ctx, 5.0)
	ch.cooldowns[slot] = cd
	ch.cd_total[slot] = maxf(cd, 0.01)
	var away := Effects.num(e.get("away_time"), ctx, 0.35)
	if not ch.dead and away > 0.0:
		_add_self(ch, "busy", "mg_e_away", away)
		ch.play_action("cast_e", 0.0)
	_fx(ch.world, {"k": "e_cancel", "c": ch.net_id, "why": why, "dur": away})
	if Game.debug_log:
		print("[kit] t=%.2f %s puts the launcher away (%s), cooldown %.1f" % [ch.world.time, ch.display_name, why, cd])
	_sync(ch, true)


## Old name, kept for callers: Stop while aiming.
static func cancel_aim(ch: Champion) -> void:
	abort_aim(ch, "stop")


static func _tick(ch: Champion, delta: float) -> void:
	# rank_stats: re-read the stats when a rank changes
	var rk := str(ch.ranks)
	if rk != str(ch.get_meta("mg_rk", "")):
		ch.set_meta("mg_rk", rk)
		ch.stats_dirty = true
	_tick_buffer(ch)
	_tick_w(ch)
	_tick_e(ch, delta)
	if ch.is_bot and not ch.dead:
		_bot(ch, delta)
	_sync(ch, false)


## Tells every client the W lock and E aim state (for MargulonFx), at most every 4th frame unless forced.
static func _sync(ch: Champion, force: bool) -> void:
	var w: World = ch.world
	if w == null or (not force and Engine.get_physics_frames() % 4 != 0):
		return
	var id := w.get_instance_id()
	if id != _world_id:
		_world_id = id
		_sent = {}
		_seen = {}
		_recover = {}
	var ws := _w(ch)
	var es := _e(ch)
	# w: lock target net id or -1, wr: attack speed ramp 0..1; e: "idle" | "aim" | "fly";
	# ea/et/ef/el while aiming: aiming, candidate or locked target id (-1 none), fill 0..1, locked.
	var d := {"c": ch.net_id, "always": true, "w": -1, "e": str(es.get("mode", "idle")), "ea": false}
	if bool(ws.get("on", false)):
		var t = ws.get("t")
		d.w = t.net_id if is_instance_valid(t) else -1
		d.wb = Effects.num(ws.e.get("break_range"), ws.ctx, 900.0)
		d.wr = snappedf(clampf(float(ws.get("bonus_as", 0.0)) / 1.5, 0.0, 1.0), 0.05)  # VFX intensity only; the ramp itself has no cap
	if d.e == "aim":
		var lk := int(es.get("lock", 0))
		var hv := int(es.get("hover", 0))
		d.ea = true
		d.el = lk > 0
		d.et = lk if lk > 0 else (hv if hv > 0 else -1)
		d.ef = 1.0 if lk > 0 else snappedf(float(es.get("fill", 0.0)), 0.05)
		d.er = snappedf(float(es.get("tol", 0.0)), 10.0)   # lock tolerance around the cursor (grows with distance)
		d.erm = Effects.num(es.e.get("lock_range_max"), es.ctx, 1300.0)
		d.eh = bool(es.get("release", false))       # fire requested, waiting for the arm time / the stun
	var key := str(d)
	var last: Array = _sent.get(ch.net_id, ["", 0.0])
	if key != last[0] or float(w.time) - float(last[1]) > 1.0:
		_sent[ch.net_id] = [key, w.time]
		w.fx("mg_state", d)


# ------------------------------------------------------------------ bots ---

static func _bot(ch: Champion, delta: float) -> void:
	if ch.bot_difficulty == "brick" or ch.casting != null:
		return
	var s: Dictionary = ch.get_meta(BOT_META) if ch.has_meta(BOT_META) else {}
	s.t = float(s.get("t", randf() * 0.3)) - delta
	ch.set_meta(BOT_META, s)
	if float(s.t) > 0.0:
		return
	s.t = 0.3
	var f = ch.brain.focus if ch.brain != null else null
	if not (f is Unit) or not is_instance_valid(f) or f.dead or not ch.valid_target(f):
		f = null
	var mode: String = ch.brain.mode if ch.brain != null else "lane"
	var fighting := mode in ["fight", "trade"]
	if f == null:
		return
	var d: float = ch.global_position.distance_to(f.global_position)
	if e_mode(ch) != "idle":
		return
	if f is Champion and fighting:
		if _ready(ch, "w") and d <= 680.0 and not lock_active(ch):
			ch.cast("w", f.global_position, f.net_id)
			return
		if _ready(ch, "q") and d <= 900.0:
			ch.cast("q", f.global_position + f.velocity * 0.6, 0)
			return
		if _ready(ch, "r") and d <= 1000.0 and (f.hp < f.stats.max_hp * 0.6 or _foes(ch, f.global_position, 700.0) >= 2):
			ch.cast("r", f.global_position, 0)
			return
		if _ready(ch, "e") and d <= 1600.0 and d > 300.0:
			s.e_target = f
			ch.cast("e", f.global_position, 0)
			return
	elif _ready(ch, "q") and d <= 800.0 and ch.mana > ch.stats.max_mana * 0.6 and mode == "lane":
		ch.cast("q", f.global_position, 0)


static func _ready(ch: Champion, slot: String) -> bool:
	var ab = ch.base_ability(slot)
	return ab != null and int(ch.ranks.get(slot, 0)) > 0 and float(ch.cooldowns.get(slot, 0.0)) <= 0.0 and ch.can_pay(ab)


static func _foes(ch: Champion, p: Vector2, r: float) -> int:
	var n := 0
	for c in ch.world.champions.values():
		if c.team != ch.team and not c.dead and c.team <= 1 and c.global_position.distance_to(p) <= r:
			n += 1
	return n


# ------------------------------------------------------------------- vfx ---

## "margulon_vfx" {fx, at}: a one-shot MargulonFx effect at a spot (e.g. the passive's rune flicker).
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w: World = Game.world
	if w == null:
		return
	var at := Effects._pos(e.get("at", "pos"), ctx)
	var d := {"k": str(e.get("fx", "")), "p": at}
	var c = ctx.get("caster")
	if is_instance_valid(c):
		d.c = c.net_id
	for k in ["r", "dur", "n"]:
		if e.has(k):
			d[k] = Effects.num(e[k], ctx, 0.0)
	_fx(w, d)
