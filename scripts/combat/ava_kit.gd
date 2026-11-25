class_name AvaKit
extends RefCounted
## Engine rules for Ava (characters/ava) that the effect system can't express on its own:
## Jürgen (the bat pet, see jurgen.gd), the scarabs (scarab.gd), friendly fire with the team vote,
## heavy armor, the greatshield block / "WEAPON" form and the low-HP rule. Everything reads the
## character's "rules" block, so another character can reuse a part just by adding the same keys:
##   "team_vote":   {"slots": ["q"], "hp_fraction": 0.5, "window": 30}
##   "heavy_armor": {"item_resist_bonus": 0.3, "ms_loss_per_100": 0.065, "ms_loss_max": 0.3}
##   "low_hp":      {"enter": 0.25, "exit": 0.30}
##   "greatshield": {...}  (W: block, parry, "WEAPON" form)
##   "jurgen":      {...}  (see Jurgen)
##   "scarab":      {...}  (see Scarab)

static var votes := {}       # Ava net_id -> {open, yes: {voter net_id: true}, need, dis}  (host and clients)
static var _ally_log := {}   # host: Ava net_id -> {ally net_id: [[time, damage], ...]}
static var _low := {}        # champion net_id -> currently "low" (hysteresis)
static var _w := {}          # host: Ava net_id -> W state {phase: "block"/"weapon", parried, t0, dur, stunned}
static var _items := {}      # host: champion net_id -> armor + MR from items (before the heavy-armor bonus)
static var vis := {}         # host and clients: Ava net_id -> {block_to, weapon_from, weapon_to, parried} for drawing
static var _world_id := 0


## Per-match state lives in static dictionaries keyed by net id: clear it when a new match starts.
static func _check_world() -> void:
	var w = Game.world
	var id: int = w.get_instance_id() if w != null else 0
	if id != _world_id:
		_world_id = id
		votes = {}
		_ally_log = {}
		_low = {}
		_w = {}
		_items = {}
		vis = {}


static func rules(u) -> Dictionary:
	if is_instance_valid(u) and u is Champion:
		var r = u.def.get("rules")
		if r is Dictionary:
			return r
	return {}


## Host, every frame from Champion._think.
static func tick(ch: Champion, _delta: float) -> void:
	var r := rules(ch)
	if r.is_empty():
		return
	_check_world()
	if r.has("low_hp"):
		is_low(ch)
	if r.has("team_vote") and votes.has(ch.net_id) and Engine.get_physics_frames() % 30 == 0:
		_recount(ch)   # teammates may have joined or left
	if r.has("greatshield"):
		_tick_greatshield(ch)


# ------------------------------------------------------------ low HP rule ---

## "Low" from below `enter` (25%) until back above `exit` (30%). Works on host and clients.
static func is_low(ch) -> bool:
	var r = rules(ch).get("low_hp")
	if not (r is Dictionary):
		return false
	_check_world()
	var low: bool = _low.get(ch.net_id, false)
	var f: float = ch.hp / maxf(float(ch.stats.max_hp), 1.0)
	if ch.dead:
		low = false
	elif low and f > float(r.get("exit", 0.30)):
		low = false
	elif not low and f < float(r.get("enter", 0.25)):
		low = true
	_low[ch.net_id] = low
	return low


## Marker on the health bar: the 25% point while not low, the 30% point while low.
static func draw_overlay(ch: Champion, n: Node2D) -> void:
	_draw_greatshield(ch, n)
	var r = rules(ch).get("low_hp")
	if not (r is Dictionary) or ch.dead:
		return
	var low := is_low(ch)
	var frac: float = float(r.get("exit", 0.30)) if low else float(r.get("enter", 0.25))
	var w := ch.bar_width()
	var h := ch.bar_height()
	var top := ch.bar_top()
	var total := maxf(ch.stats.max_hp, ch.hp + ch.shield)
	var x: float = -w * 0.5 + w * frac * ch.stats.max_hp / total
	var col := Color(0.75, 0.35, 1.0) if not low else Color(1.0, 0.85, 0.3)
	n.draw_line(Vector2(x, top - 3), Vector2(x, top + h + 3), Color.BLACK, 3.0)
	n.draw_line(Vector2(x, top - 3), Vector2(x, top + h + 3), col, 1.5)


# ------------------------------------------------------------ heavy armor ---

## Champion._extra_stats: items' armor/MR get the bonus, and their total slows her down.
static func item_stats(ch: Champion, st: Dictionary, mult: Dictionary, item_armor: float, item_mr: float) -> void:
	var r = rules(ch).get("heavy_armor")
	if not (r is Dictionary):
		return
	var bonus := float(r.get("item_resist_bonus", 0.3))
	_check_world()
	_items[ch.net_id] = maxf(item_armor + item_mr, 0.0)
	# "WEAPON" form: items give 70% of their armor/MR instead of 130%.
	var weapon := _weapon_on(ch)
	var g: Dictionary = rules(ch).get("greatshield", {})
	if weapon:
		bonus = float(g.get("weapon_item_resist", 0.7)) - 1.0
	st.armor = float(st.get("armor", 0.0)) + item_armor * bonus
	st.magic_resist = float(st.get("magic_resist", 0.0)) + item_mr * bonus
	var total := maxf(item_armor + item_mr, 0.0) * (1.0 + bonus)
	var loss := minf(total / 100.0 * float(r.get("ms_loss_per_100", 0.065)), float(r.get("ms_loss_max", 0.3)))
	if loss > 0.0:
		# move_speed is the flat value (boots included); multiplying it scales her total speed.
		mult["move_speed"] = float(mult.get("move_speed", 1.0)) * (1.0 - loss)
	if weapon:
		# Bonus speed per point of armor + MR lost. It is part of her total speed (the penalty applies),
		# but skips the engine's soft cap so the spec's ~1200 speed after a parry is reachable.
		var lost := lost_resists(ch)
		var stt: Dictionary = _w.get(ch.net_id, {})
		var per := float(g.get("speed_per_point", 1.6))
		if bool(stt.get("parried", false)):
			var k := clampf((Game.world.time - float(stt.get("t0", 0.0))) / maxf(float(stt.get("dur", 4.5)), 0.01), 0.0, 1.0)
			per = lerpf(float(g.get("speed_per_point_parry", 3.2)), per, k)
		st["move_speed_uncapped"] = float(st.get("move_speed_uncapped", 0.0)) + per * lost * (1.0 - loss)


# ------------------------------------------------- friendly fire and vote ---

static func _vote(ava: Champion) -> Dictionary:
	_check_world()
	if not votes.has(ava.net_id):
		votes[ava.net_id] = {"open": false, "yes": {}, "need": 1, "dis": false, "count": 0}
	return votes[ava.net_id]


static func slot_disabled(ch, slot: String) -> bool:
	if not (is_instance_valid(ch) and ch is Champion):
		return false
	var r = rules(ch).get("team_vote")
	if not (r is Dictionary) or not (slot in r.get("slots", ["q", "r"])):
		return false
	_check_world()
	var v = votes.get(ch.net_id)
	return v is Dictionary and bool(v.get("dis", false))


## Host, from Unit.take_damage: `ava` damaged an allied champion (friendly fire).
static func on_ally_damage(ava: Champion, victim: Unit, dealt: float) -> void:
	var r = rules(ava).get("team_vote")
	if not (r is Dictionary) or victim == ava or dealt <= 0.0:
		return
	_check_world()
	var now: float = Game.world.time
	var window := float(r.get("window", 30.0))
	if not _ally_log.has(ava.net_id):
		_ally_log[ava.net_id] = {}
	var per_ally: Dictionary = _ally_log[ava.net_id]
	var list: Array = per_ally.get(victim.net_id, [])
	list.append([now, dealt])
	list = list.filter(func(x): return now - float(x[0]) <= window)
	per_ally[victim.net_id] = list
	var sum := 0.0
	for x in list:
		sum += float(x[1])
	if sum >= float(r.get("hp_fraction", 0.5)) * victim.stats.max_hp:
		open_vote(ava, victim)


## Host, from World.on_unit_died: `ava`'s damage killed an allied champion.
static func on_ally_killed(ava: Champion, victim: Unit) -> void:
	if rules(ava).get("team_vote") is Dictionary:
		open_vote(ava, victim)


static func open_vote(ava: Champion, cause: Unit) -> void:
	var v := _vote(ava)
	v.open = true   # no pop-up: the vote only shows on the scoreboard (Tab)
	# Bots can't click checkboxes: a bot that Ava hurt this badly votes yes. Humans decide for themselves.
	if cause is Champion and cause.is_bot and cause.team == ava.team and cause != ava:
		v.yes[cause.net_id] = true
	_recount(ava)


## Host, from Champion.command("ava_vote"): a teammate checks or unchecks their box.
static func set_vote(ava, voter: Champion, yes: bool) -> void:
	if not (is_instance_valid(ava) and ava is Champion) or not (rules(ava).get("team_vote") is Dictionary):
		return
	if voter == ava or voter.team != ava.team:
		return
	var v := _vote(ava)
	if not v.open:
		return
	if yes:
		v.yes[voter.net_id] = true
	else:
		v.yes.erase(voter.net_id)
	_recount(ava)


## Majority of Ava's teammates (more than half, not counting her). Re-enabling resets the tracked damage.
static func _recount(ava: Champion) -> void:
	var v := _vote(ava)
	var mates := 0
	var count := 0
	for c in Game.world.champions.values():
		if c == ava or c.team != ava.team:
			continue
		mates += 1
		if v.yes.get(c.net_id, false):
			count += 1
	var need := mates / 2 + 1
	var dis: bool = mates > 0 and count >= need
	var changed: bool = dis != bool(v.dis) or need != int(v.need) or count != int(v.get("count", -1))
	if bool(v.dis) and not dis:
		_ally_log.erase(ava.net_id)   # re-enabled: the tracked ally damage starts over
	v.need = need
	v.dis = dis
	v.count = count
	if changed or not v.has("sent"):
		v.sent = true
		Game.world.fx("ava_vote", {"v": ava.net_id, "open": v.open, "yes": v.yes.keys(), "need": need, "dis": dis, "team": ava.team})


## Clients: the host's vote state (sent with the "ava_vote" event).
static func apply_vote_fx(d: Dictionary) -> void:
	if Game.world == null or Game.world.is_server:
		return
	_check_world()
	var yes := {}
	for id in d.get("yes", []):
		yes[int(id)] = true
	votes[int(d.get("v", 0))] = {"open": bool(d.get("open", false)), "yes": yes, "need": int(d.get("need", 1)),
		"dis": bool(d.get("dis", false)), "count": yes.size()}


# ----------------------------------------------------------------- Jürgen ---

static func jurgen_of(owner) -> Jurgen:
	if Game.world == null:
		return null
	for u in Game.world.units:
		if u is Jurgen and not u.dead and u.owner_unit == owner:
			return u
	return null


## The "jurgen" effect (Q): summons Jürgen at the target point, or onto Ava when she targets
## herself. With Jürgen alive (the recast, "order": true) it gives him an order instead: the
## unit under the cursor (follow it; an allied Ava = sit on her shoulder) or the ground.
static func jurgen_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var pos: Vector2 = ctx.get("pos", c.global_position)
	var j := jurgen_of(c)
	var t := _order_target(ctx, j)
	if j == null:
		if bool(e.get("order", false)):
			return
		var cfg: Dictionary = rules(c).get("jurgen", {})
		var on_self: bool = t == c or pos.distance_to(c.global_position) <= c.radius + float(cfg.get("self_cast_radius", 60.0))
		var at: Vector2 = c.global_position if on_self else w.map.clamp_inside(pos)
		var s = w.spawn("jurgen", {
			"pos": at, "team": c.team, "name": str(cfg.get("name", "Jürgen")), "color": Content.parse_color(cfg.get("color"), Color(0.45, 0.2, 0.6)),
			"size": float(cfg.get("size", 0.74)), "sprite": str(cfg.get("sprite", "")), "char": c.char_id, "owner": c.net_id,
			"aura_radius": Effects.num(cfg.get("aura_radius"), ctx, 394.0), "leash": Effects.num(cfg.get("leash"), ctx, 545.0),
		})
		s.init_server(c, 1.0e9, e, Effects.sub(ctx))
		# Q's recast ("status": "jurgen_alive") lasts while he lives; his death starts Q's cooldown.
		c.add_status({"type": "mark", "time": 1.0e9, "id": "jurgen_alive", "max_stacks": 1, "add_stacks": 1}, c, "%d:jurgen_alive" % c.net_id)
		if on_self:
			s.mount_now(c)
		else:
			s.order_ground(at)
		w.fx("spawn", {"p": s.global_position, "c": s.color, "r": s.radius * 2.0})
		return
	if t is Champion and t.team == c.team and rules(t).has("jurgen"):
		j.order_mount(t)
	elif t != null and t != j:
		j.order_follow(t)
	else:
		j.order_ground(w.map.clamp_inside(pos))
	w.fx("ring", {"pos": t.global_position if t != null else pos, "radius": 40.0, "color": j.color, "team": c.team})


## The unit an order names: the one under the cursor when the ability was cast (any team,
## structures and plants too), else one right at the target point.
static func _order_target(ctx: Dictionary, j) -> Unit:
	var w = Game.world
	var c: Champion = ctx.caster
	var ent = w.entities.get(int(ctx.get("tid", 0)))
	if ent is Unit and ent != j and not ent.dead and not ent.is_ward and (ent.team == c.team or (ent.targetable() and ent.visible_to(c.team))):
		return ent
	var pos: Vector2 = ctx.get("pos", c.global_position)
	var best: Unit = null
	var bd := 40.0
	for u in w.units:
		if u == j or u.dead or u.is_ward or u is Jurgen or (u.team != c.team and not (u.targetable() and u.visible_to(c.team))):
			continue
		var d: float = u.global_position.distance_to(pos) - u.radius
		if d < bd:
			bd = d
			best = u
	return best


# ----------------------------------------------------------------- tether ---

## The "tether" effect (W): links you to the target. Runs `effects` every `interval` while the
## target stays within `range`; `on_complete` when `duration` runs out in range, `on_break` if it
## gets out of range first. Untargetability doesn't break it; death of either side ends it.
static func tether_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if not (is_instance_valid(c) and c is Unit) or not (is_instance_valid(t) and t is Unit) or t == c or t.dead or c.dead:
		return
	if t.team != c.team and Effects._blocked(t, ctx):
		return
	var tt = w.spawn("tether", {"a": c.net_id, "b": t.net_id, "range": Effects.num(e.get("range"), ctx, float(ctx.get("range", 600.0))),
		"duration": Effects.num(e.get("duration"), ctx, 3.0), "color": Effects._color(e, ctx)})
	tt.init_server(e, Effects.sub(ctx), c, t)


# ------------------------------------------------- W: greatshield / WEAPON ---

static func _weapon_on(ch) -> bool:
	return ch is Champion and not ch.find_status("ava_weapon").is_empty()


## Armor + MR she loses in the "WEAPON" form (both together): items at 70% instead of 130%.
static func lost_resists(ch: Champion) -> float:
	var g: Dictionary = rules(ch).get("greatshield", {})
	var h: Dictionary = rules(ch).get("heavy_armor", {})
	return float(_items.get(ch.net_id, 0.0)) * (1.0 + float(h.get("item_resist_bonus", 0.3)) - float(g.get("weapon_item_resist", 0.7)))


## The "greatshield" effect (W): raise the shield for `block_time`. Damage taken (except true damage)
## loses a flat amount before resistances and is cut to a third after them; can't attack or cast,
## slowed. Catching an enemy champion's hit is a parry (see block_post).
static func greatshield_effect(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	_check_world()
	var dur := Effects.num(e.get("block_time"), ctx, 1.0)
	c.add_status({"type": "block", "time": dur, "flat": Effects.num(e.get("flat"), ctx, 25.0),
		"cut": Effects.num(e.get("taken"), ctx, 1.0 / 3.0), "slow": Effects.num(e.get("slow"), ctx, 0.65),
		"parry_end": Effects.num(e.get("parry_end"), ctx, 0.35), "stun_range": Effects.num(e.get("stun_range"), ctx, 790.0),
		"stun": Effects.num(e.get("stun"), ctx, 1.0), "parried": false}, c, "%d:ava_block" % c.net_id)
	_w[c.net_id] = {"phase": "block", "parried": false, "stunned": {}, "rank": int(ctx.get("rank", 1))}
	_send_state(c, {"block_to": Game.world.time + dur})


## Unit.take_damage, before armor/MR: the flat reduction.
static func block_pre(u: Unit, amount: float, dtype: String) -> float:
	var b := u.find_status("block")
	if b.is_empty() or dtype == "true":
		return amount
	return maxf(amount - float(b.get("flat", 0.0)), 0.0)


## Unit.take_damage, after armor/MR: the cut to a third, and parries.
static func block_post(u: Unit, amount: float, src, dtype: String, hit: Dictionary) -> float:
	var b := u.find_status("block")
	if b.is_empty():
		return amount
	if dtype != "true":
		amount *= float(b.get("cut", 1.0 / 3.0))
	# A parry: a hit (not damage over time) straight from an enemy champion.
	if is_instance_valid(src) and src is Champion and src.team != u.team and not hit.get("dot", false) and u is Champion:
		var stt: Dictionary = _w.get(u.net_id, {})
		if not bool(b.parried):
			b.parried = true
			b.time = minf(float(b.time), float(b.get("parry_end", 0.35)))
			stt.parried = true
			Game.world.fx("blast", {"pos": u.global_position, "radius": 120.0, "color": Color(1.0, 0.95, 0.6), "angle": 360.0,
				"dir": Vector2.RIGHT, "vfx": "star", "team": u.team})
			_send_state(u, {"block_to": Game.world.time + float(b.time), "parry": true})
		var stunned: Dictionary = stt.get("stunned", {})
		if not stunned.has(src.net_id) and src.global_position.distance_to(u.global_position) <= float(b.get("stun_range", 790.0)):
			stunned[src.net_id] = true
			stt.stunned = stunned
			Effects.run([{"type": "stun", "duration": float(b.get("stun", 1.0))}], {"caster": u, "team": u.team, "target": src,
				"src_slot": "w", "ability": "Parry", "char": u.char_id, "color": Color(1, 0.95, 0.6), "origin": u.global_position,
				"pos": src.global_position, "rank": int(stt.get("rank", 1))})
			Game.world.fx("line", {"from": src.global_position, "to": u.global_position, "color": Color(1.0, 0.95, 0.6), "team": u.team})
	return amount


static func _tick_greatshield(ch: Champion) -> void:
	var stt = _w.get(ch.net_id)
	if not (stt is Dictionary):
		return
	if ch.dead:
		_w.erase(ch.net_id)
		_send_state(ch, {})
		return
	if stt.phase == "block" and not ch.has_status("block"):
		_end_block(ch, stt)
	elif stt.phase == "weapon":
		if _weapon_on(ch):
			ch.stats_dirty = true   # the bonus speed changes over the form
		else:
			_w.erase(ch.net_id)
			ch.stats_dirty = true
			_send_state(ch, {})


## The block is over: W's cooldown starts (40% shorter after a parry) and the "WEAPON" form begins.
static func _end_block(ch: Champion, stt: Dictionary) -> void:
	var g: Dictionary = rules(ch).get("greatshield", {})
	var ab = ch.def.abilities.get("w")
	if ab != null:
		var cd := ch.ability_cooldown(ab)
		if bool(stt.parried):
			cd *= 1.0 - float(g.get("parry_cooldown_cut", 0.4))
		ch.cooldowns.w = cd
		ch.cd_total.w = maxf(cd, 0.01)
	var dur := float(g.get("weapon_time", 4.5))
	stt.phase = "weapon"
	stt.t0 = Game.world.time
	stt.dur = dur
	ch.counters["ava_lost"] = lost_resists(ch)
	var ctx := {"caster": ch, "team": ch.team, "target": ch, "rank": maxi(int(ch.ranks.get("w", 1)), 1), "src_slot": "w",
		"ability": "WEAPON", "char": ch.char_id, "color": ch.color, "origin": ch.global_position, "pos": ch.global_position}
	Effects.run(g.get("weapon_effects", []), ctx)
	ch.stats_dirty = true
	# W turns into its recast ("WEAPON": end the form early) while the form lasts, even though W is on cooldown.
	if ab != null and ab.get("recast") is Dictionary:
		ch.recasts["w"] = {"until": Game.world.time + dur + 1.0, "charges": 1, "status": "ava_weapon"}
		ch.recast_charges["w"] = 1
		ch.recast_left["w"] = dur
	_send_state(ch, {"weapon_from": Game.world.time, "weapon_to": Game.world.time + dur, "parry": bool(stt.parried)})


static func _send_state(ch: Unit, d: Dictionary) -> void:
	var data := d.duplicate()
	data.v = ch.net_id
	Game.world.fx("ava_state", data)


## Host and clients: what to draw for W (sent as the "ava_state" event).
static func apply_state_fx(d: Dictionary) -> void:
	_check_world()
	var id := int(d.get("v", 0))
	var old: Dictionary = vis.get(id, {})
	if d.get("parry", false) and not old.get("parry", false) and d.has("block_to") and Game.world != null:
		var u = Game.world.entities.get(id)
		if u is Node2D:
			Game.world._sfx("boom", u.global_position, -2.0)
	var nv := d.duplicate()
	nv.erase("v")
	vis[id] = nv


## Both teams: the glowing shield during the block, the sword and a timer bar during "WEAPON".
## Only Ava's player: the 790 stun range during the block.
static func _draw_greatshield(ch: Champion, n: Node2D) -> void:
	if ch.dead or not rules(ch).has("greatshield") or Game.world == null:
		return
	var v: Dictionary = vis.get(ch.net_id, {})
	if v.is_empty():
		return
	var now: float = Game.world.time
	var f := Vector2(ch.facing, 0)
	if now < float(v.get("block_to", -1.0)):
		var glow := 0.6 + 0.4 * sin(now * 18.0)
		var c := Color(1.0, 0.9, 0.55, 0.85 * glow) if v.get("parry", false) else Color(0.7, 0.8, 1.0, 0.8 * glow)
		var p := f * (ch.radius + 14.0)
		var side := Vector2(0, 1)
		n.draw_colored_polygon(PackedVector2Array([p + side * -34.0, p + f * 6.0 + side * -30.0, p + f * 8.0 + side * 18.0,
			p + side * 30.0, p - f * 4.0 + side * 18.0, p - f * 4.0 + side * -30.0]), Color(0.35, 0.38, 0.5, 0.95))
		n.draw_polyline(PackedVector2Array([p + side * -34.0, p + f * 8.0 + side * 18.0, p + side * 30.0]), c, 4.0, true)
		if Game.world.local_champion == ch:
			n.draw_arc(Vector2.ZERO, float(rules(ch).get("greatshield", {}).get("stun_range", 790.0)), 0, TAU, 96, Color(1.0, 0.9, 0.5, 0.35), 2.0, true)
	var wt := float(v.get("weapon_to", -1.0))
	if now < wt:
		var wf := float(v.get("weapon_from", now))
		var left := clampf((wt - now) / maxf(wt - wf, 0.01), 0.0, 1.0)
		var tip := f * (ch.radius + 58.0) + Vector2(0, -10)
		n.draw_line(f * (ch.radius + 4.0) + Vector2(0, -10), tip, Color(0.9, 0.92, 1.0), 5.0, true)
		n.draw_line(f * (ch.radius + 10.0) + Vector2(0, -20), f * (ch.radius + 10.0), Color(0.8, 0.65, 0.3), 4.0)
		# Speed trail: strong after a parry, fading with the bonus.
		var trail := (0.6 * left + 0.4) if v.get("parry", false) else 0.4
		for i in 4:
			n.draw_line(-f * (ch.radius + 6.0 + i * 12.0) + Vector2(0, -8 + i * 6), -f * (ch.radius + 30.0 + i * 12.0) + Vector2(0, -8 + i * 6),
				Color(0.85, 0.7, 1.0, trail * (1.0 - i * 0.2)), 3.0)
		var w := ch.bar_width()
		var y := ch.bar_top() + ch.bar_height() + 6.0
		n.draw_rect(Rect2(-w * 0.5, y, w, 3.0), Color(0, 0, 0, 0.8))
		n.draw_rect(Rect2(-w * 0.5, y, w * left, 3.0), Color(0.9, 0.75, 1.0))


# ------------------------------------------------------------- R: scarabs ---

static func scarabs_of(owner) -> Array:
	var out := []
	if Game.world == null:
		return out
	for u in Game.world.units:
		if u is Scarab and not u.dead and u.owner_unit == owner:
			out.append(u)
	return out


## The "scarabs" effect (R): summon `count` scarabs, never going above `max` alive.
static func scarabs_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var cfg: Dictionary = rules(c).get("scarab", {})
	var have := scarabs_of(c).size()
	var n := mini(int(Effects.num(e.get("count"), ctx, 5.0)), int(Effects.num(e.get("max"), ctx, 6.0)) - have)
	for i in maxi(n, 0):
		var s = w.spawn("scarab", {"pos": c.global_position, "team": c.team, "name": str(cfg.get("name", "Scarab")),
			"color": Content.parse_color(cfg.get("color"), Color(0.35, 0.6, 0.3)), "size": float(cfg.get("size", 0.46)),
			"char": c.char_id, "owner": c.net_id, "leash": Effects.num(cfg.get("leash"), ctx, 545.0)})
		s.init_server(c, 1.0e9, e, Effects.sub(ctx))
	w.fx("spawn", {"p": c.global_position, "c": Content.parse_color(cfg.get("color"), Color(0.35, 0.6, 0.3)), "r": c.radius * 2.0})
