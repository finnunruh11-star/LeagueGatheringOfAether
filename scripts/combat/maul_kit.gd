class_name MaulKit
extends RefCounted
## Character kit (see Kits) for Maul (characters/maul). Every part is generic: any character can use it.
##
## Effect types it adds:
##   {"type": "cc_immunity", "types": ["stun", "slow", "displacement"], "duration": 4, "id": "my_w"}
##       a status: enemy crowd control of the listed types doesn't land while it lasts ("displacement" =
##       knockbacks, knockups and pulls; the others are status types: stun, root, slow, silence, taunt, sleep,
##       drowsy). The holder's own slows (a buff's move_speed multiplier) are not touched. `remove` with the id
##       ends it early. Checked by Unit.cc_immune_to().
##   {"type": "carry", "distance": 600, "speed": 1100, "reach": 90, "on_wall": [...], "on_release": [...]}
##       grab the current target and run on with it: the caster moves `distance` along the line from itself to the
##       target, pushing the target in front. If the target meets a wall first, both stop there and `on_wall` runs on
##       the target; otherwise `on_release` runs when the distance is done. The target must be within the caster's
##       and its own radius + `reach`, and displaceable (no structures, wards, epic monsters, unstoppable or
##       displacement-immune units). Meant for a dash's `on_end` (Maul's R: lunge, then carry).
##   {"type": "maul_vfx", "fx": "q", "at": "self"|"target"|"pos", "r": 200, "r2": 100, "dur": 1, "always": false}
##       one of Maul's drawn and particle effects (MaulFx, scripts/vfx/maul_fx.gd): q (ground smash), splash (the
##       passive's area hit), w_on / w_off (stance), e_jump (take-off), e_land (landing shockwave, `r` and center
##       `r2`), r_grab, r_wall, r_release, daze (stun marker over the target, follows it for `dur`), slowed (dust
##       ripple under a slowed target). Numbers may be expressions.
##
## "rules" keys it reads (characters/maul/character.json):
##   "item_stat_rank_bonus": {"slot": "r", "stats": {"armor": [0.1, 0.15, 0.2]}}
##       while the slot is learned, armor / magic resist from items count that much more (per rank).
##   "visuals": {"stance": "maul_w", "steps": true}
##       the host tells every client when the `stance` buff is up (MaulFx draws the juggernaut aura) and, with
##       `steps`, MaulFx kicks up dust and ground tremors under her feet as she walks (bigger as she grows).
## The engine keys "size_from_stats" and "size_scales_range" (her passive's growth) are read by Champion/Unit.

static var _sent := {}
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("cc_immunity", func(e: Dictionary, ctx: Dictionary) -> void: cc_immunity(e, ctx))
	Kits.add_effect("carry", func(e: Dictionary, ctx: Dictionary) -> void: carry(e, ctx))
	Kits.add_effect("maul_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx("maulfx", func(w: World, d: Dictionary) -> void: MaulFx.play(w, d))
	Kits.add_fx("maul_state", func(w: World, d: Dictionary) -> void: MaulFx.state(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary):
		return
	if r.get("item_stat_rank_bonus") is Dictionary:
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, _mult: Dictionary, res: Dictionary) -> void: item_stats(c, st, res)
	if r.get("visuals") is Dictionary and r.visuals.has("stance"):
		ch.hooks["tick"] = func(c: Champion, _delta: float) -> void: _sync(c)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------ effect types ---

static func cc_immunity(e: Dictionary, ctx: Dictionary) -> void:
	var u := Effects._unit(e, ctx)
	if u == null:
		return
	var types: Array = []
	for t in e.get("types", ["stun", "slow", "displacement"]):
		types.append(str(t))
	Effects._add(u, {"type": "cc_immunity", "time": Effects.num(e.get("duration"), ctx, 1.0), "types": types}, e, ctx)


static func carry(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c := Effects._caster(ctx)
	var t = ctx.get("target")
	if w == null or c == null or c.dead or not (t is Unit) or not is_instance_valid(t) or t == c or t.dead:
		return
	var u: Unit = t
	if u.team == c.team or u.is_structure or u.is_ward or (u is Monster and u.epic) or u.has_status("unstoppable") \
			or u.crowd_control_immune() or u.cc_immune_to("displacement"):
		_log(c, "can't grab %s (not displaceable)" % u.display_name)
		return
	var reach := Effects.num(e.get("reach"), ctx, 90.0)
	if c.global_position.distance_to(u.global_position) > c.radius + u.radius + reach:
		_log(c, "misses the grab on %s" % u.display_name)
		return
	if Effects._blocked(u, ctx):
		return
	var dir: Vector2 = (u.global_position - c.global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	var dist := maxf(Effects.num(e.get("distance"), ctx, 600.0), 0.0)
	var speed := maxf(Effects.num(e.get("speed"), ctx, 1100.0), 50.0)
	# The target stops when its body reaches terrain (its pathing radius), Maul right behind it.
	var pr: float = u.pathing_radius()
	var wd: float = w.map.wall_distance(u.global_position, dir, dist + pr + 4.0)
	var travel := dist
	var walled := false
	if wd != INF:
		travel = clampf(wd - pr - 2.0, 0.0, dist)
		walled = true
	var dur := maxf(travel / speed, 0.06)
	u.knockback(dir * travel, dur)
	if u.forced == null:
		_log(c, "can't move %s" % u.display_name)
		return
	u.forced["carried_by"] = c.net_id
	Effects._cc_event("pull", u, ctx)
	c.start_dash(dir, travel, speed, {"phase_terrain": false, "precise_distance": true}, Effects.sub(ctx))
	c.add_status({"type": "busy", "time": dur, "id": "carry"}, c)
	_log(c, "grabs %s and carries it %.0f%s" % [u.display_name, travel, " into a wall" if walled else ""])
	w.fx("maulfx", {"k": "r_grab", "p": u.global_position, "c": c.net_id, "u": u.net_id, "dir": dir, "len": travel,
		"dur": dur, "team": c.team})
	var key := "on_wall" if walled else "on_release"
	var list = e.get(key, [])
	w.schedule(dur + 0.02, func() -> void:
		if not is_instance_valid(u) or u.dead or not is_instance_valid(c):
			return
		if walled:
			_log(c, "slams %s into the wall" % u.display_name)
		w.fx("maulfx", {"k": "r_wall" if walled else "r_release", "p": u.global_position, "dir": dir, "c": c.net_id,
			"team": c.team, "always": walled})
		if list is Array and not list.is_empty():
			Effects.run(list, Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": c.global_position, "dir": dir})))


static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if w == null or not (c is Unit):
		return
	var t = ctx.get("target")
	var d := {"k": str(e.get("fx", "")), "c": c.net_id, "dir": ctx.get("dir", Vector2.RIGHT), "team": c.team,
		"s": float(c.stats.get("size", 1.0))}
	match str(e.get("at", "self")):
		"target":
			d.p = t.global_position if t is Unit else c.global_position
		"pos":
			d.p = ctx.get("pos", c.global_position)
		_:
			d.p = c.global_position
	if e.has("offset"):   # forward along the aim, like an area's "offset"
		d.p = Vector2(d.p) + Vector2(d.dir).normalized() * Effects.num(e.offset, ctx, 0.0)
	if t is Unit and t != c:
		d.u = t.net_id
	for key in ["r", "r2", "dur"]:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0)
	if d.k == "e_jump":
		# The landing spot (clamped to the range like the dash) and the flight time, so both teams see it coming.
		var to: Vector2 = Vector2(ctx.get("pos", c.global_position)) - c.global_position
		var rng := Effects.num(e.get("range"), ctx, to.length())
		var land: Vector2 = c.global_position + to.limit_length(rng)
		d.to = land
		d.dur = c.global_position.distance_to(land) / maxf(Effects.num(e.get("speed"), ctx, 900.0), 50.0)
		w.fx("telegraph", {"pos": land, "radius": float(d.get("r", 325.0)), "color": Color(1.0, 0.62, 0.25), "dur": d.dur,
			"team": c.team, "cosmetic": false})
	if bool(e.get("always", false)):
		d.always = true
	w.fx("maulfx", d)


# ------------------------------------------------------------------- hooks ---

## The "item_stats" hook: armor / magic resist from items count more while the slot is learned.
static func item_stats(ch: Champion, st: Dictionary, item_res: Dictionary) -> void:
	var b: Dictionary = ch.def.rules.item_stat_rank_bonus
	var rank := int(ch.ranks.get(str(b.get("slot", "r")), 0))
	if rank <= 0:
		return
	var stats = b.get("stats", {})
	if not (stats is Dictionary):
		return
	for k in stats:
		if not item_res.has(k):
			continue
		var v = stats[k]
		var f: float = float(v[clampi(rank - 1, 0, v.size() - 1)]) if v is Array and not v.is_empty() else float(v)
		st[k] = float(st.get(k, 0.0)) + float(item_res[k]) * f


## Host: tells clients when the stance is up (MaulFx draws it), at most every 4 frames or on change.
static func _sync(ch: Champion) -> void:
	var w = Game.world
	if w == null or Engine.get_physics_frames() % 4 != 0:
		return
	var id := w.get_instance_id()
	if id != _world_id:
		_world_id = id
		_sent = {}
	var v: Dictionary = ch.def.rules.visuals
	var d := {"c": ch.net_id, "w": not ch.find_status(str(v.stance), ch).is_empty(), "steps": bool(v.get("steps", true)),
		"always": true}
	var key := str(d)
	var last: Array = _sent.get(ch.net_id, ["", 0.0])
	if key != last[0] or w.time - float(last[1]) > 2.0:
		_sent[ch.net_id] = [key, w.time]
		w.fx("maul_state", d)


static func _log(c: Unit, msg: String) -> void:
	if Game.debug_log and Game.world != null:
		print("[kit] t=%.2f %s %s" % [Game.world.time, c.display_name, msg])
