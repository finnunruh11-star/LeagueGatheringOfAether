class_name LillyKit
extends RefCounted
## Character kit (see Kits) for Lilly of the Veil (characters/lilly). The engine never calls this file by
## name: install() adds hooks only when the character's "rules" has the keys below, so any character can
## reuse them.
##   "necromancer": {...}   Passive. Units carrying your `mark` that die within `rise_range` of you rise as
##                          zombies on your team (LillyZombie, scripts/units/lilly_zombie.gd), up to `max`
##                          (a list by level). At the maximum, the zombie with the lowest health makes room.
##                          `zombie` holds their stats (expressions: `level`, `ap`, `bonus_ad`... are yours),
##                          `hunt` the status id that makes them hunt (E). Epic monsters, structures, wards
##                          and summons never rise.
##   "cards": {...}         W. Pressing the slot draws two different random cards from `list`; releasing the
##                          key picks the one on the side the mouse moved to (left / right of where it was
##                          pressed). The cost is paid then. Casting the slot again loads the card into the
##                          next basic attack for `load_time` seconds. The slot's cooldown starts when the card
##                          is thrown, discarded or lost on death. Each card's `effects` run on the attacked
##                          unit when the card lands (as the slot's ability, rank = the slot's rank), its
##                          `on_kill` effects when that attack killed it.
##   "thrall": {...}        R. A champion or epic monster that dies carrying your `mark` rises as a controlled
##                          zombie (LillyThrall) for `duration` seconds. While it lives you carry the status
##                          `control` and the slot's recast (ability "recast" with "ignore_cooldown") orders it
##                          around with the effect "lilly_order". One at a time.
## Effect types it adds: "lilly_card" (one card's hit), "lilly_saw" (SawInHalf's split), "lilly_bounty"
## (BloodMoney's extra gold on a kill), "lilly_order" (R recast) and "lilly_vfx" (drawn effects, LillyFx).

const CARD_IDS := ["murder", "pox", "smokestax", "bloodmoney", "exsanguinate", "sawinhalf"]
const PHASES := ["", "pick", "held", "loaded"]

static var _st := {}          # champion net_id -> W state {phase, offer, card, press, until}
static var _sent := {}        # host: champion net_id -> last kit_slots data sent
static var _world_id := 0
static var _assign := {}      # host: champion net_id -> {frame, map: zombie net_id -> target}


static func register() -> void:
	Kits.add_entity("lilly_zombie", LillyZombie)
	Kits.add_entity("lilly_thrall", LillyThrall)
	Kits.add_effect("lilly_card", func(e: Dictionary, ctx: Dictionary) -> void: card_hit(e, ctx))
	Kits.add_effect("lilly_saw", func(e: Dictionary, ctx: Dictionary) -> void: saw(e, ctx))
	Kits.add_effect("lilly_bounty", func(e: Dictionary, ctx: Dictionary) -> void: bounty(e, ctx))
	Kits.add_effect("lilly_order", func(e: Dictionary, ctx: Dictionary) -> void: order(e, ctx))
	Kits.add_effect("lilly_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_effect("lilly_hitstop", func(e: Dictionary, ctx: Dictionary) -> void: hitstop(e, ctx))
	Kits.add_fx("lilly", func(w: World, d: Dictionary) -> void: LillyFx.play(w, d))
	LillyFx.register_looks()


static func install(ch: Champion) -> void:
	var r: Dictionary = rules(ch)
	if not (r.has("necromancer") or r.has("cards") or r.has("thrall")):
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	ch.hooks["unit_died"] = func(c: Champion, u: Unit, killer) -> void: unit_died(c, u, killer)
	ch.hooks["draw"] = func(c: Champion, n: Node2D) -> void: draw(c, n)
	if r.has("cards"):
		ch.hooks["cast_slot"] = func(c: Champion, slot: String, aim: Vector2, tid: int) -> int: return cast_slot(c, slot, aim, tid)
		ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool: return command(c, cmd, args)
		ch.hooks["attack_override"] = func(c: Champion, t) -> Dictionary: return attack_override(c, t)
		ch.hooks["attack_preview"] = func(c: Champion, _t) -> Dictionary: return attack_preview(c)
		ch.hooks["ability_cost"] = func(c: Champion, ab: Dictionary, cost: float) -> float: return ability_cost(c, ab, cost)
		ch.hooks["tip_extra"] = func(c: Champion, slot: String, expanded: bool) -> String: return tip_extra(c, slot, expanded)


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
		_sent = {}
		_assign = {}


static func _state(ch: Champion) -> Dictionary:
	_check_world()
	if not _st.has(ch.net_id):
		_st[ch.net_id] = {"phase": "", "offer": [], "card": "", "press": Vector2.ZERO, "until": 0.0, "bot_t": 0.0}
	return _st[ch.net_id]


static func _ctx(ch: Champion, slot: String, target = null) -> Dictionary:
	var rank: int = maxi(int(ch.ranks.get(slot, 1)), 1) if slot in Champion.SLOTS else ch.level
	return {"caster": ch, "team": ch.team, "target": target if target != null else ch, "rank": rank, "src_slot": slot,
		"ability": slot, "char": ch.char_id, "color": ch.color, "origin": ch.global_position,
		"pos": target.global_position if target is Unit else ch.global_position}


static func _log(ch: Champion, text: String) -> void:
	if Game.debug_log and Game.world != null:
		print("[kit] t=%.2f %s: %s" % [Game.world.time, ch.display_name, text])


# ----------------------------------------------------------------- passive ---

## Your living zombies (not the controlled one).
static func zombies_of(ch) -> Array:
	var out := []
	if Game.world == null:
		return out
	for u in Game.world.units:
		if u is LillyZombie and not u.dead and u.owner_unit == ch:
			out.append(u)
	return out


static func thrall_of(ch):
	if Game.world == null:
		return null
	for u in Game.world.units:
		if u is LillyThrall and not u.dead and u.owner_unit == ch:
			return u
	return null


## The zombie maximum at your level (the passive's `max` list; its last entry for higher levels).
static func max_zombies(ch: Champion) -> int:
	var nm = rules(ch).get("necromancer", {})
	var m = nm.get("max", [1]) if nm is Dictionary else [1]
	if m is Array and not m.is_empty():
		return int(m[clampi(ch.level - 1, 0, m.size() - 1)])
	return int(Effects.num(m, {"caster": ch, "rank": ch.level}, 1.0))


## Host: every death in the match (before the victim's marks are cleared).
static func unit_died(ch: Champion, u: Unit, _killer) -> void:
	if u == ch:
		_lose_card(ch, "death")
		return
	if u.team == ch.team or u.is_structure or u.is_ward or u is Summon or ch.dead:
		return
	var r: Dictionary = rules(ch)
	var th = r.get("thrall")
	if th is Dictionary and (u.is_champion or (u is Monster and u.epic)) and not u.find_status(str(th.get("mark", "lilly_r")), ch).is_empty():
		_raise_thrall(ch, u, th)
		return
	var nm = r.get("necromancer")
	if not (nm is Dictionary):
		return
	if u is Monster and u.epic:
		return
	if u.find_status(str(nm.get("mark", "lilly_mark")), ch).is_empty():
		return
	if u.global_position.distance_to(ch.global_position) > Effects.num(nm.get("rise_range"), {"caster": ch}, 1200.0):
		return
	raise_zombie(ch, u.global_position, u.display_name)


## Host: a new zombie rises at `pos`. At the maximum the zombie with the lowest health is destroyed first.
static func raise_zombie(ch: Champion, pos: Vector2, from_name := "") -> Unit:
	var w = Game.world
	var nm: Dictionary = rules(ch).get("necromancer", {})
	var zs: Array = zombies_of(ch)
	var cap: int = max_zombies(ch)
	while zs.size() >= cap and not zs.is_empty():
		var low = zs[0]
		for z in zs:
			if z.hp < low.hp:
				low = z
		_log(ch, "zombie limit %d: destroys the zombie with the lowest health (%.0f hp)" % [cap, low.hp])
		low.die(null)
		zs.erase(low)
	var zc: Dictionary = nm.get("zombie", {})
	var z = w.spawn("lilly_zombie", {"pos": pos, "team": ch.team, "name": str(zc.get("name", "Zombie")),
		"color": Content.parse_color(zc.get("color"), Color(0.55, 0.68, 0.5)), "size": float(zc.get("size", 0.75)),
		"char": ch.char_id, "owner": ch.net_id})
	z.init_server(ch, 1.0e9, {}, _ctx(ch, "passive"))
	w.fx("lilly", {"k": "rise", "p": pos, "r": z.radius, "z": z.net_id, "var": LillyZombie.variant_of(z.net_id), "c": ch.net_id, "team": ch.team})
	_log(ch, "%s rises as a zombie (%d/%d) hp %.0f ad %.1f" % [from_name, zs.size() + 1, cap, z.stats.max_hp, z.stats.attack_damage])
	return z


## Enemies hunted by your E (`necromancer.hunt` status from you), alive and targetable.
static func hunted(ch: Champion) -> Array:
	var out := []
	var nm = rules(ch).get("necromancer", {})
	var id := str(nm.get("hunt", "lilly_hunt")) if nm is Dictionary else "lilly_hunt"
	for u in Game.world.units:
		if u.team != ch.team and not u.dead and u.targetable() and not u.find_status(id, ch).is_empty():
			out.append(u)
	return out


## Host: which hunted enemy a zombie goes for. Champions first; the zombies split up evenly (each takes
## the hunted target with the fewest zombies so far, the nearest one on a tie). Worked out once per frame.
static func hunt_target(z: Unit) -> Unit:
	var ch = z.owner_unit
	if not (ch is Champion) or Game.world == null:
		return null
	_check_world()
	var frame := Engine.get_physics_frames()
	var a = _assign.get(ch.net_id)
	if not (a is Dictionary) or int(a.frame) != frame:
		var targets: Array = hunted(ch)
		var champs: Array = targets.filter(func(u): return u.is_champion)
		if not champs.is_empty():
			targets = champs
		var map := {}
		if not targets.is_empty():
			var count := {}
			for t in targets:
				count[t.net_id] = 0
			var zs: Array = zombies_of(ch)
			zs.sort_custom(func(p, q): return p.net_id < q.net_id)
			for zz in zs:
				var best = null
				var bn := 1 << 30
				var bd := INF
				for t in targets:
					var n: int = int(count[t.net_id])
					var d: float = zz.global_position.distance_to(t.global_position)
					if n < bn or (n == bn and d < bd):
						best = t
						bn = n
						bd = d
				count[best.net_id] = int(count[best.net_id]) + 1
				map[zz.net_id] = best
		a = {"frame": frame, "map": map}
		_assign[ch.net_id] = a
	var t = a.map.get(z.net_id)
	return t if is_instance_valid(t) and not t.dead else null


# --------------------------------------------------------------------- W ---

## The "cast_slot" hook: W is a state machine (pick -> held -> loaded). -1 = let the engine cast it.
static func cast_slot(ch: Champion, slot: String, aim: Vector2, _tid: int) -> int:
	var cr = rules(ch).get("cards")
	if not (cr is Dictionary) or slot != str(cr.get("slot", "w")):
		return -1
	var s := _state(ch)
	var ab = ch.base_ability(slot)
	if ab == null or ch.dead or int(ch.ranks.get(slot, 0)) <= 0 or ch.casting != null or ch.disabled_slots.has(slot):
		return 0
	match str(s.phase):
		"":
			if float(ch.cooldowns.get(slot, 0.0)) > 0.0 or not ch.can_cast():
				return 0
			var cost: float = _pick_cost(ch, ab)
			if ch.mana < cost:
				return 0
			var deck: Array = _deck(cr)
			deck.shuffle()
			var forced := int(ch.counters.get("lilly_force", 0.0))   # tests: this card (1-6) is always the left one
			if forced >= 1 and forced <= CARD_IDS.size() and deck.has(CARD_IDS[forced - 1]):
				deck.erase(CARD_IDS[forced - 1])
				deck.push_front(CARD_IDS[forced - 1])
			s.offer = [deck[0], deck[1] if deck.size() > 1 else deck[0]]
			s.press = aim
			s.phase = "pick"
			ch.play_clip("cast_w")   # draws two cards from the case (cosmetic; walking cuts it)
			_log(ch, "W draws %s (left) and %s (right)" % [s.offer[0], s.offer[1]])
			Game.world.fx("lilly", {"k": "draw", "p": ch.global_position, "v": ch.net_id, "c": ch.net_id, "aim": aim, "offer": s.offer, "only_team": ch.team})
			_sync(ch, true)
			return 1
		"held":
			if not ch.can_cast():
				return 0
			s.phase = "loaded"
			s.until = Game.world.time + Effects.num(cr.get("load_time"), _ctx(ch, slot), 10.0)
			ch.play_clip("cast_w_load", 0.1)   # snaps the card into her throwing hand (0.2 s with recovery)
			_log(ch, "W loads %s into the next attack (%.0fs)" % [s.card, float(s.until) - Game.world.time])
			Game.world.fx("lilly", {"k": "load", "p": ch.global_position, "v": ch.net_id, "c": ch.net_id, "card": s.card, "always": true})
			ch.attack_cd = minf(ch.attack_cd, 0.05)
			_sync(ch, true)
			return 1
	return 0


static func _deck(cr: Dictionary) -> Array:
	var l = cr.get("list", CARD_IDS)
	var out := []
	if l is Array:
		for id in l:
			if cr.get("cards", {}).has(str(id)):
				out.append(str(id))
	return out if not out.is_empty() else ["murder"]


static func _pick_cost(ch: Champion, ab: Dictionary) -> float:
	if ch.world.urf or not ch.uses_mana():
		return 0.0
	return maxf(Effects.num(ab.cost, {"caster": ch, "rank": maxi(int(ch.ranks.get(ab.slot, 1)), 1)}, 0.0), 0.0)


## The "ability_cost" hook: while a card is being picked, held or loaded W costs nothing (it was paid).
static func ability_cost(ch: Champion, ab: Dictionary, cost: float) -> float:
	var cr = rules(ch).get("cards")
	if cr is Dictionary and str(ab.get("slot", "")) == str(cr.get("slot", "w")) and _phase(ch) != "":
		return 0.0
	return cost


## W's phase on host and clients (clients read the synced counter).
static func _phase(ch: Champion) -> String:
	if ch.puppet:
		return PHASES[clampi(int(ch.counters.get("lilly_phase", 0.0)), 0, 3)]
	return str(_state(ch).phase)


## The "command" hook: releasing W ("slot_release" with the cursor) picks a card.
static func command(ch: Champion, cmd: String, args: Array) -> bool:
	if cmd != "slot_release" or args.size() < 2 or not (args[1] is Vector2):
		return false
	var cr = rules(ch).get("cards")
	if not (cr is Dictionary) or str(args[0]) != str(cr.get("slot", "w")):
		return false
	var s := _state(ch)
	if s.phase != "pick":
		return true
	var to: Vector2 = args[1]
	pick(ch, 0 if to.x < Vector2(s.press).x else 1)
	return true


## Host: picks offer `side` (0 = left, 1 = right) and pays W's cost.
static func pick(ch: Champion, side: int) -> void:
	var s := _state(ch)
	if s.phase != "pick" or s.offer.is_empty():
		return
	var cr: Dictionary = rules(ch).get("cards", {})
	var ab = ch.base_ability(str(cr.get("slot", "w")))
	var cost: float = _pick_cost(ch, ab) if ab != null else 0.0
	ch.mana = maxf(ch.mana - cost, 0.0)
	s.card = str(s.offer[clampi(side, 0, 1)])
	s.offer = []
	s.phase = "held"
	_log(ch, "W picks %s (%s), pays %.0f mana" % [s.card, "left" if side == 0 else "right", cost])
	Game.world.fx("lilly", {"k": "pick", "p": ch.global_position, "v": ch.net_id, "c": ch.net_id, "card": s.card, "always": true})
	_sync(ch, true)


## The held or loaded card is gone: W's cooldown starts.
static func _lose_card(ch: Champion, why: String) -> void:
	var s := _state(ch)
	if s.phase == "":
		return
	var cr: Dictionary = rules(ch).get("cards", {})
	var slot := str(cr.get("slot", "w"))
	_log(ch, "W card %s ends (%s)" % [str(s.card) if s.card != "" else "-", why])
	if why == "discard" and Game.world != null:
		Game.world.fx("lilly", {"k": "discard", "p": ch.global_position, "v": ch.net_id, "c": ch.net_id, "card": s.card, "always": true})
	s.phase = ""
	s.card = ""
	s.offer = []
	var ab = ch.base_ability(slot)
	if ab != null:
		var cd: float = ch.ability_cooldown(ab)
		ch.cooldowns[slot] = cd
		ch.cd_total[slot] = maxf(cd, 0.01)
	_sync(ch, true)


## The "attack_override" hook: a loaded card turns this attack into the thrown card (and is used up).
static func attack_preview(ch: Champion) -> Dictionary:
	var s: Dictionary = _st.get(ch.net_id, {})
	if s.get("phase", "") != "loaded":
		return {}
	var on_hit: Array = ch.attack_def.get("on_hit", []).duplicate()
	on_hit.append({"type": "lilly_card", "card": str(s.card)})
	return {"on_hit": on_hit}


static func attack_override(ch: Champion, _t) -> Dictionary:
	var s := _state(ch)
	# Unit asks twice when an attack lands (_begin_attack_recovery, then perform_attack, same frame): the
	# first call uses the card up, so both get the same answer (VFX worker fix: the card was lost before the throw).
	var fr := Engine.get_physics_frames()
	if int(s.get("ov_frame", -1)) == fr and s.get("ov") is Dictionary:
		return s.ov
	# The engine also asks while an attack winds up (for its animation): only the launch uses the card.
	if s.phase != "loaded":
		return {}
	if ch.attack_starting:
		return {"finisher_anim": true}   # the card-throw clip ("attack_finisher" in the sprite block)
	var cr: Dictionary = rules(ch).get("cards", {})
	var card := str(s.card)
	var cd: Dictionary = cr.get("cards", {}).get(card, {})
	var oh: Array = []
	var base = ch.attack_def.get("on_hit", [])
	if base is Array:
		oh.append_array(base)
	oh.append({"type": "lilly_card", "card": card})
	_lose_card(ch, "thrown")
	Game.world.fx("lilly", {"k": "throw", "p": ch.global_position, "v": ch.net_id, "c": ch.net_id, "card": card,
		"u": _t.net_id if _t is Unit else 0, "always": true})
	s.ov_frame = fr
	s.ov = {"on_hit": oh, "sprite": "cards/float/%s.webp" % card, "look": str(cr.get("look", "")), "card": card, "char": ch.char_id, "size": float(cr.get("projectile_size", 13.0)),
		"color": Content.parse_color(cd.get("color"), Color(0.8, 0.6, 1.0)), "speed": float(cr.get("projectile_speed", 1500.0)),
		"hit_vfx": str(cd.get("vfx", "none")), "ranged": true}   # LillyFx draws the card impacts
	return s.ov


## The "lilly_card" effect (in the thrown card's on_hit): runs the card's effects on the target as W.
static func card_hit(e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var cr: Dictionary = rules(ch).get("cards", {})
	var slot := str(cr.get("slot", "w"))
	var card := str(e.get("card", ""))
	var cd = cr.get("cards", {}).get(card)
	if not (cd is Dictionary):
		return
	var t = ctx.get("target")
	if not (t is Unit):
		return
	var c := Effects.sub(ctx, {"src_slot": slot, "ability": str(cd.get("name", card)), "rank": maxi(int(ch.ranks.get(slot, 1)), 1),
		"onhit": false, "color": Content.parse_color(cd.get("color"), ch.color), "card": card})
	c.erase("rank_mult")
	if not t.dead:
		_log(ch, "card %s hits %s" % [card, t.display_name])
		Effects.run(cd.get("effects", []), c)
	# "on_kill": the attack killed it (its basic-attack part or the card's damage).
	if t.dead:
		_log(ch, "card %s: %s died to this attack" % [card, t.display_name])
		Effects.run(cd.get("on_kill", []), c)


## The "lilly_saw" effect (SawInHalf): from the target, `split` cards fly to the nearest enemies not hit yet
## within `range1` for `mult1` of `amount`, then `split` more from each of those within `range2` for `mult2`.
static func saw(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var first = ctx.get("target")
	if not (first is Unit) or w == null:
		return
	var amount: float = Effects.num(e.get("amount"), ctx, 0.0)
	var split: int = int(Effects.num(e.get("split"), ctx, 2.0))
	var hit := [first]
	var wave := [first]
	var steps := [[Effects.num(e.get("range1"), ctx, 275.0), Effects.num(e.get("mult1"), ctx, 0.5)],
		[Effects.num(e.get("range2"), ctx, 137.0), Effects.num(e.get("mult2"), ctx, 0.25)]]
	var col := Content.parse_color(e.get("color"), Color(0.8, 0.65, 1.0))
	var delay := 0.0
	for st in steps:
		var next := []
		delay += 0.12
		for from in wave:
			if not is_instance_valid(from):
				continue
			var near: Array = w.query(from.global_position, float(st[0]), int(ctx.get("team", 0)))
			near = near.filter(func(u): return not hit.has(u) and u != from)
			near.sort_custom(func(p, q): return p.global_position.distance_squared_to(from.global_position) < q.global_position.distance_squared_to(from.global_position))
			for i in mini(split, near.size()):
				var u = near[i]
				hit.append(u)
				next.append(u)
				var dmg: float = amount * float(st[1])
				var fp: Vector2 = from.global_position
				w.fx("lilly", {"k": "saw", "a": fp, "b": u.global_position, "col": col, "dur": 0.12, "u": u.net_id, "c": int(ctx.caster.net_id) if ctx.get("caster") is Unit else 0})
				var c2 := Effects.sub(ctx, {"target": u, "origin": fp, "pos": u.global_position, "aoe": true})
				w.schedule(delay, func():
					if is_instance_valid(u) and not u.dead:
						Effects.run([{"type": "damage", "damage_type": "magic", "amount": dmg, "vfx": "none", "color": col}], c2))
		wave = next
	if Game.debug_log:
		print("[kit] t=%.2f SawInHalf splits to %d more enemies" % [w.time, hit.size() - 1])


## The "lilly_bounty" effect (BloodMoney's "on_kill"): extra gold for the dead target. `champion`, `large`
## (cannon / super minions, large monsters) and `small`.
static func bounty(e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	var t = ctx.get("target")
	if not (ch is Champion) or not (t is Unit) or not t.dead:
		return
	var g := 0.0
	if t.is_champion:
		g = Effects.num(e.get("champion"), ctx, 50.0)
	elif (t is Minion and t.minion_type in ["siege", "super"]) or (t is Monster and t.large):
		g = Effects.num(e.get("large"), ctx, 10.0)
	elif t is Minion or t is Monster:
		g = Effects.num(e.get("small"), ctx, 5.0)
	if g > 0.0:
		ch.add_gold(g, t.global_position)
		_log(ch, "BloodMoney kill on %s: +%.0f gold" % [t.display_name, g])


## Host: the "tick" hook.
static func tick(ch: Champion, _delta: float) -> void:
	var s := _state(ch)
	var w = Game.world
	if s.phase == "loaded" and w.time >= float(s.until):
		_lose_card(ch, "discard")
	if ch.is_bot and not ch.dead:
		_bot(ch, s)
	_tick_thrall(ch)
	if Engine.get_physics_frames() % 6 == 0:
		_sync(ch, false)


## Bots: draw when they fight, take a random card, load it against a nearby enemy.
static func _bot(ch: Champion, s: Dictionary) -> void:
	var cr = rules(ch).get("cards")
	if not (cr is Dictionary):
		return
	var slot := str(cr.get("slot", "w"))
	var t = ch.attack_target
	var fighting: bool = is_instance_valid(t) and t is Unit and not t.dead and t.team != ch.team \
		and ch.global_position.distance_to(t.global_position) < ch.stats.attack_range + 300.0
	match str(s.phase):
		"":
			if fighting and float(ch.cooldowns.get(slot, 0.0)) <= 0.0 and int(ch.ranks.get(slot, 0)) > 0:
				cast_slot(ch, slot, ch.global_position, 0)
		"pick":
			pick(ch, randi() % 2)
		"held":
			if fighting and (t.is_champion or randf() < 0.02):
				cast_slot(ch, slot, ch.global_position, 0)


## Host: sends W's state and the passive's zombie count to clients (GKit's "kit_slots" event).
static func _sync(ch: Champion, now: bool) -> void:
	var s := _state(ch)
	var r: Dictionary = rules(ch)
	ch.counters["lilly_phase"] = float(PHASES.find(str(s.phase)))
	ch.counters["lilly_card"] = float(CARD_IDS.find(str(s.card)) + 1)
	ch.counters["lilly_offer_a"] = float(CARD_IDS.find(str(s.offer[0])) + 1) if s.offer.size() > 0 else 0.0
	ch.counters["lilly_offer_b"] = float(CARD_IDS.find(str(s.offer[1])) + 1) if s.offer.size() > 1 else 0.0
	ch.counters["lilly_px"] = Vector2(s.press).x
	ch.counters["lilly_py"] = Vector2(s.press).y
	ch.counters["lilly_load_left"] = snappedf(maxf(float(s.until) - Game.world.time, 0.0), 0.1) if s.phase == "loaded" else 0.0
	var badges := {}
	var marks := {}
	if r.has("necromancer"):
		badges["p"] = "%d/%d" % [zombies_of(ch).size(), max_zombies(ch)]
	var cr = r.get("cards")
	if cr is Dictionary and s.card != "":
		var cd: Dictionary = cr.get("cards", {}).get(str(s.card), {})
		badges[str(cr.get("slot", "w"))] = str(cd.get("short", str(s.card).substr(0, 3).to_upper()))
		if s.phase == "loaded":
			marks[str(cr.get("slot", "w"))] = Content.parse_color(cd.get("color"), Color(0.8, 0.6, 1.0))
	ch.slot_badges = badges
	ch.slot_marks = marks
	var counters := {}
	for k in ch.counters:
		counters[k] = ch.counters[k]
	var d := {"v": ch.net_id, "o": ch.slot_offers, "m": marks, "b": badges, "c": counters}
	var key := str([marks, badges, s.phase, s.card, s.offer])
	if now or _sent.get(ch.net_id, "") != key:
		_sent[ch.net_id] = key
		Game.world.fx("kit_slots", d)


## The "tip_extra" hook: W's tooltip names the card she holds.
static func tip_extra(ch: Champion, slot: String, _expanded: bool) -> String:
	var cr = rules(ch).get("cards")
	if not (cr is Dictionary) or slot != str(cr.get("slot", "w")):
		return ""
	var i := int(ch.counters.get("lilly_card", 0.0))
	if i <= 0 or i > CARD_IDS.size():
		return ""
	var cd: Dictionary = cr.get("cards", {}).get(CARD_IDS[i - 1], {})
	var verb := "Loaded" if _phase(ch) == "loaded" else "Holding"
	return "%s: %s - %s" % [verb, str(cd.get("name", CARD_IDS[i - 1])), Effects.fill_text(str(cd.get("tip", "")), _ctx(ch, slot))]


# --------------------------------------------------------------------- R ---

static func _raise_thrall(ch: Champion, victim: Unit, th: Dictionary) -> void:
	var w = Game.world
	var old = thrall_of(ch)
	if old != null:
		old.die(null)
	var slot := str(th.get("slot", "r"))
	var ctx := _ctx(ch, slot, victim)
	var dur: float = Effects.num(th.get("duration"), ctx, 45.0)
	var data := {"pos": victim.global_position, "team": ch.team, "name": "Zombie " + victim.display_name,
		"color": victim.color.lerp(Color(0.5, 0.75, 0.45), 0.45), "char": victim.char_id, "owner": ch.net_id,
		"radius": victim.base_radius, "champ": victim.is_champion}
	var t = w.spawn("lilly_thrall", data)
	t.init_server(ch, dur, {}, ctx)
	t.copy_from(victim)
	var ctl := str(th.get("control", "lilly_thrall"))
	Effects.run([{"type": "mark", "id": ctl, "duration": dur, "max_stacks": 1, "persist": true}], _ctx(ch, slot))
	_open_control(ch, slot, ctl, dur)
	w.fx("lilly", {"k": "thrall", "p": victim.global_position, "r": victim.radius, "u": t.net_id, "c": ch.net_id, "dur": dur, "always": true})
	if not LillyFx.DRAWS_CARD_UI:   # LillyFx draws the thrall rise; the stock text only without it
		w.fx("text", {"pos": victim.global_position + Vector2(0, -110), "text": "REANIMATED", "color": Color(0.75, 0.45, 1.0), "size": 24})
	_log(ch, "%s rises as a controlled zombie for %.0fs (hp %.0f ad %.0f)" % [victim.display_name, dur, t.stats.max_hp, t.stats.attack_damage])


## R's recast ("Command") stays open while you carry the control status; R's own cooldown keeps running.
static func _open_control(ch: Champion, slot: String, ctl: String, dur: float) -> void:
	var ab = ch.base_ability(slot)
	if ab == null or not (ab.get("recast") is Dictionary) or ch.dead:
		return
	ch.recasts[slot] = {"until": Game.world.time + dur + 1.0, "charges": -1, "status": ctl}
	ch.recast_charges[slot] = -1
	ch.recast_left[slot] = dur


## Host: reopens the recast after a respawn while the zombie still stands; the status ends with it.
static func _tick_thrall(ch: Champion) -> void:
	var th = rules(ch).get("thrall")
	if not (th is Dictionary) or ch.dead or Engine.get_physics_frames() % 10 != 0:
		return
	var slot := str(th.get("slot", "r"))
	var ctl := str(th.get("control", "lilly_thrall"))
	var t = thrall_of(ch)
	if t == null:
		if not ch.find_status(ctl).is_empty():
			ch.remove_status_id(ctl)
		return
	if not ch.recasts.has(slot):
		if ch.find_status(ctl).is_empty():
			Effects.run([{"type": "mark", "id": ctl, "duration": t.lifetime, "max_stacks": 1, "persist": true}], _ctx(ch, slot))
		_open_control(ch, slot, ctl, t.lifetime)


## The "lilly_order" effect (R recast): the controlled zombie attacks the enemy at the aimed point (within
## `pick` units), or walks there.
static func order(e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	var t = thrall_of(ch)
	if t == null:
		return
	var at: Vector2 = ctx.get("pos", ch.global_position)
	var foe = Game.world.entities.get(int(ctx.get("tid", 0)))
	if not (foe is Unit and foe.team != ch.team and not foe.dead):
		foe = null
		var bd: float = Effects.num(e.get("pick"), ctx, 120.0)
		for u in Game.world.units:
			if u.team == ch.team or u.dead or not u.targetable() or u.is_ward:
				continue
			if u.is_structure and u.is_protected():
				continue
			var d: float = u.global_position.distance_to(at) - u.selection_radius()
			if d < bd:
				bd = d
				foe = u
	t.give_order(foe, at)
	Game.world.fx("lilly", {"k": "order", "p": foe.global_position if foe != null else at, "attack": foe != null, "u": foe.net_id if foe != null else 0,
		"z": t.net_id, "c": ch.net_id, "only_team": ch.team})
	_log(ch, "orders the zombie to %s" % ("attack " + foe.display_name if foe != null else "move to " + str(at.round())))


# -------------------------------------------------------------------- vfx ---

## The "lilly_vfx" effect: {"type": "lilly_vfx", "fx": "x" | "hunt_line" | "r_mark" | ..., numbers}.
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if w == null or not (c is Unit):
		return
	var d := {"k": str(e.get("fx", "")), "dir": Vector2(ctx.get("dir", Vector2.RIGHT)), "team": c.team, "c": c.net_id,
		"col": Content.parse_color(e.get("color"), c.color), "slot": str(ctx.get("src_slot", ctx.get("slot", "")))}
	match str(e.get("at", "pos")):
		"self":
			d.p = c.global_position
		"target":
			var t = ctx.get("target")
			d.p = t.global_position if t is Unit else c.global_position
			if t is Unit:
				d.u = t.net_id
		_:
			d.p = ctx.get("pos", c.global_position)
	for key in ["len", "w", "r", "dur", "rot"]:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0)
	if bool(e.get("always", false)):
		d.always = true
	w.fx("lilly", d)
	_bot_warn(w, d)


## The "lilly_hitstop" effect: a cosmetic freeze + camera punch for her and the target when it is a champion
## (Q's centre stun: her Q damage is a DoT, and DoT ticks never hit-stop). {"d": seconds, "punch": px}.
static func hitstop(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if Game.world == null or not (c is Unit) or not (t is Unit) or not t.is_champion:
		return
	Game.world.fx("g_hitstop", {"v": [c.net_id, t.net_id], "d": Effects.num(e.get("d"), ctx, 0.06), "p": t.global_position,
		"s": c.net_id, "pu": Effects.num(e.get("punch"), ctx, 4.0), "a": (t.global_position - c.global_position).angle()})


## Host: Lilly draws her own telegraphs (LillyFx), so the bots get matching invisible warns to dodge.
static func _bot_warn(w, d: Dictionary) -> void:
	var p: Vector2 = d.get("p", Vector2.ZERO)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var ln: float = float(d.get("len", 0.0))
	var wd: float = float(d.get("w", 100.0))
	var dur: float = float(d.get("dur", 0.5))
	match str(d.get("k", "")):
		"x_warn":
			for a in [deg_to_rad(float(d.get("rot", 45.0))), deg_to_rad(float(d.get("rot", 45.0)) + 90.0)]:
				var arm: Vector2 = dir.rotated(a)
				w.note_bot_warn("line", {"from": p - arm * ln, "to": p + arm * ln, "width": wd, "team": int(d.get("team", 0)), "dur": dur})
		"e_line":
			w.note_bot_warn("line", {"from": p, "to": p + dir * ln, "width": wd, "team": int(d.get("team", 0)), "dur": dur})


# --------------------------------------------------------------- drawing ---

static func _tex(ch: Champion, card: String) -> Texture2D:
	if card == "":
		return null
	return Content.char_texture(ch.char_id, "cards/%s.webp" % card)


static func _card_at(i: int) -> String:
	return CARD_IDS[i - 1] if i >= 1 and i <= CARD_IDS.size() else ""


## Host and clients: the "draw" hook. Everyone sees the card above her head; only she sees the two cards
## to pick from (at the spot where W was pressed; the one on the mouse's side is raised and lit).
static func draw(ch: Champion, n: Node2D) -> void:
	# LillyFx draws the floating card, the loaded hand card and the pick UI now (scripts/vfx/lilly_fx.gd, ui canvas).
	if LillyFx.DRAWS_CARD_UI:
		return
	var w = Game.world
	if w == null:
		return
	var phase := int(ch.counters.get("lilly_phase", 0.0))
	var top: float = ch.bar_top()
	if phase >= 2:
		var tex := _tex(ch, _card_at(int(ch.counters.get("lilly_card", 0.0))))
		if tex != null:
			var sz := Vector2(30, 45)
			var bob := sin(ch.life * 3.0) * 3.0
			var r := Rect2(Vector2(-sz.x * 0.5, top - 64.0 + bob), sz)
			if phase == 3:
				var pulse := 0.5 + 0.5 * sin(ch.life * 9.0)
				n.draw_rect(r.grow(4.0 + pulse * 2.0), Color(0.85, 0.55, 1.0, 0.35 + 0.3 * pulse))
				var left: float = float(ch.counters.get("lilly_load_left", 0.0)) / 10.0
				n.draw_rect(Rect2(r.position.x, r.end.y + 3.0, r.size.x, 3.0), Color(0, 0, 0, 0.7))
				n.draw_rect(Rect2(r.position.x, r.end.y + 3.0, r.size.x * clampf(left, 0.0, 1.0), 3.0), Color(0.85, 0.6, 1.0))
			n.draw_texture_rect(tex, r, false)
	if phase == 1 and ch == w.local_champion:
		var press := Vector2(float(ch.counters.get("lilly_px", 0.0)), float(ch.counters.get("lilly_py", 0.0)))
		var mouse: Vector2 = n.get_global_mouse_position()
		var right: bool = mouse.x >= press.x
		var base: Vector2 = n.to_local(press)
		for i in 2:
			var tex := _tex(ch, _card_at(int(ch.counters.get("lilly_offer_a" if i == 0 else "lilly_offer_b", 0.0))))
			if tex == null:
				continue
			var chosen: bool = (i == 1) == right
			var sz := Vector2(72, 108) * (1.12 if chosen else 0.92)
			var c := base + Vector2(-58.0 if i == 0 else 58.0, -70.0 - (14.0 if chosen else 0.0))
			var r := Rect2(c - sz * 0.5, sz)
			if chosen:
				n.draw_rect(r.grow(6.0), Color(1.0, 0.85, 0.45, 0.55))
			n.draw_texture_rect(tex, r, false, Color.WHITE if chosen else Color(0.6, 0.6, 0.65))
		var font := ThemeDB.fallback_font
		n.draw_string_outline(font, base + Vector2(-100, 8), "move left / right, release W", HORIZONTAL_ALIGNMENT_CENTER, 200, 13, 4, Color(0, 0, 0, 0.9))
		n.draw_string(font, base + Vector2(-100, 8), "move left / right, release W", HORIZONTAL_ALIGNMENT_CENTER, 200, 13, Color(1.0, 0.9, 0.7))
