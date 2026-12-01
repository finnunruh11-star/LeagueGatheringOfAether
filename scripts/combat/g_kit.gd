class_name GKit
extends RefCounted
## Character kit (see Kits) for G. (characters/g): what the effect system can't express on its own.
## The engine never calls this file directly: register() adds two generic effect types, and install()
## puts hooks in a champion's Unit.hooks only when its character.json "rules" has the matching key.
## Any character can reuse a part by adding the same keys:
##   "kill_stacks":  {"counter": "g_stacks", "normal": 1, "large": 3}
##       +normal for every enemy unit you kill (not wards), +large for champions, towers, large and epic
##       monsters and cannon/super minions.
##   "stack_stats":  {"counter": "g_stacks", "per_stack": {"attack_damage": 0.5, "max_hp": 2, "move_speed": 0.1}}
##       flat stats per point of the counter (added with the item stats).
##   "empower":      {"counter": "g_stacks", "thresholds": [50, 100, 150, 200], "slots": ["q", "w", "e", "r"],
##                    "prefix": "emp_", "label": "UP", "color": "#ff4a3d", "bot_order": ["w", "q", "r", "e"]}
##       each threshold reached gives one choice; choosing a slot sets counter prefix+slot (e.g. "emp_q") to 1,
##       which the character's JSON reads with counter('emp_q'). The HUD shows "UP" above every slot that can
##       be chosen (Champion.slot_offers) and Ctrl/Alt+key chooses it while a choice is open (instead of
##       levelling up). Empowered slots get a glowing border (Champion.slot_marks).
##   "cooldown_reset_mark": {"r": "g_r_reset"}
##       when you carry your own mark with that id and the slot's recast is over, the slot's cooldown resets
##       and the mark is removed (G.'s R: a takedown during the spin resets R after the spin ends).
##   "badges": {"p": "counter('g_stacks')"}
##       text drawn in a slot's corner (Champion.slot_badges); the value is an expression.
## Effect types it adds (usable by any character):
##   {"type": "knockup", "duration": 0.5}      airborne in place: can't move, attack or cast
##   {"type": "unstoppable", "duration": 4}    enemy stuns, roots, silences, taunts, knockbacks and pulls
##                                             don't land (slows still do). Give it an "id" to remove it early.

static var _sent := {}       # host: champion net_id -> last state sent to clients (as a string)
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("knockup", func(e: Dictionary, ctx: Dictionary) -> void: knockup_effect(e, ctx))
	Kits.add_effect("unstoppable", func(e: Dictionary, ctx: Dictionary) -> void: unstoppable_effect(e, ctx))
	Kits.add_fx("kit_slots", func(w: World, d: Dictionary) -> void: apply_slots_fx(w, d))


static func install(ch: Champion) -> void:
	var r: Dictionary = rules(ch)
	if r.is_empty():
		return
	if r.has("empower") or r.has("cooldown_reset_mark") or r.has("badges"):
		ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	if r.has("empower"):
		ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool: return command(c, cmd, args)
	if r.has("kill_stacks"):
		ch.hooks["kill"] = func(c: Champion, victim) -> void: on_kill(c, victim)
	if r.has("stack_stats"):
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, mult: Dictionary, res: Dictionary) -> void: item_stats(c, st, mult, res)
	if r.has("sprite_spin"):
		ch.hooks["sprite_form"] = func(u: Unit) -> String: return sprite_form(u)
	if r.has("empower"):
		ch.hooks["clip_variant"] = func(u: Unit, clip: String) -> String: return clip_variant(u, clip)


## Host and clients: while the "sprite_spin" slot's recast is open (G.'s R spin) the sprite uses its
## "spin" form ("spin_emp" once that slot is empowered).
static func sprite_form(u: Unit) -> String:
	if not (u is Champion) or u.dead:
		return ""
	var slot := str(rules(u).get("sprite_spin", "r"))
	if float(u.recast_left.get(slot, 0.0)) <= 0.0:
		return ""
	return "spin_emp" if u.slot_marks.has(slot) else "spin"


## Empowered abilities play their "_emp" cast animation ("cast_q" -> "cast_q_emp").
static func clip_variant(u: Unit, clip: String) -> String:
	if u is Champion and clip.begins_with("cast_") and u.slot_marks.has(clip.substr(5)):
		return "_emp"
	return ""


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
		_sent = {}


# ------------------------------------------------------------ effect types ---

static func knockup_effect(e: Dictionary, ctx: Dictionary) -> void:
	var u := Effects._unit(e, ctx)
	if u == null or u.is_structure or u.is_ward or Effects._blocked(u, ctx):
		return
	u.knockback(Vector2.ZERO, maxf(Effects.num(e.get("duration"), ctx, 0.5), 0.05))
	if u.forced != null:
		Effects._cc_event("knockback", u, ctx)
		if Game.debug_log:
			print("[status] t=%.2f %s gets knockup %.2fs" % [Game.world.time, u.display_name, float(u.forced.time)])
		Game.world.fx("text", {"pos": u.global_position + Vector2(0, -70), "text": "Airborne!", "color": Color(1.0, 0.75, 0.4), "size": 16})


static func unstoppable_effect(e: Dictionary, ctx: Dictionary) -> void:
	var u := Effects._unit(e, ctx)
	if u:
		Effects._add(u, {"type": "unstoppable", "time": Effects.num(e.get("duration"), ctx, 1.0)}, e, ctx)


# ------------------------------------------------------------------ stacks ---

## Host: the "kill" hook. Large targets give more.
static func on_kill(ch: Champion, victim) -> void:
	var ks = rules(ch).get("kill_stacks")
	if not (ks is Dictionary) or not is_instance_valid(victim) or not (victim is Unit):
		return
	var v: Unit = victim
	if v.team == ch.team or v.is_ward:
		return
	var large: bool = v.is_champion or v.is_structure
	if v is Monster:
		large = large or v.large or v.epic
	if v is Minion:
		large = large or v.minion_type in ["siege", "super"]
	var add: float = float(ks.get("large", 3)) if large else float(ks.get("normal", 1))
	var id := str(ks.get("counter", "stacks"))
	ch.counters[id] = float(ch.counters.get(id, 0.0)) + add
	ch.stats_dirty = true


## The "item_stats" hook: flat stats per stack.
static func item_stats(ch: Champion, st: Dictionary, _mult: Dictionary, _res: Dictionary) -> void:
	var ss = rules(ch).get("stack_stats")
	if not (ss is Dictionary) or not (ss.get("per_stack") is Dictionary):
		return
	var n: float = float(ch.counters.get(str(ss.get("counter", "stacks")), 0.0))
	if n <= 0.0:
		return
	var per: Dictionary = ss.per_stack
	for k in per:
		st[k] = float(st.get(k, 0.0)) + float(per[k]) * n


# ----------------------------------------------------------------- empower ---

static func _emp(ch: Champion) -> Dictionary:
	var e = rules(ch).get("empower")
	return e if e is Dictionary else {}


static func _slots(e: Dictionary) -> Array:
	var s = e.get("slots", ["q", "w", "e", "r"])
	return s if s is Array else ["q", "w", "e", "r"]


static func is_empowered(ch: Champion, slot: String) -> bool:
	var e := _emp(ch)
	return float(ch.counters.get(str(e.get("prefix", "emp_")) + slot, 0.0)) > 0.0


## Choices earned (thresholds reached) minus choices made.
static func points(ch: Champion) -> int:
	var e := _emp(ch)
	if e.is_empty():
		return 0
	var n: float = float(ch.counters.get(str(e.get("counter", "stacks")), 0.0))
	var earned := 0
	var th = e.get("thresholds", [50, 100, 150, 200])
	if th is Array:
		for t in th:
			if n >= float(t):
				earned += 1
	var used := 0
	for s in _slots(e):
		if is_empowered(ch, str(s)):
			used += 1
	return maxi(earned - used, 0)


static func can_empower(ch: Champion, slot: String) -> bool:
	var e := _emp(ch)
	return not e.is_empty() and slot in _slots(e) and points(ch) > 0 and not is_empowered(ch, slot) \
		and int(ch.ranks.get(slot, 0)) > 0


## Host: empowers a slot. Returns false if it can't be chosen now.
static func empower(ch: Champion, slot: String) -> bool:
	if not can_empower(ch, slot):
		return false
	var e := _emp(ch)
	ch.counters[str(e.get("prefix", "emp_")) + slot] = 1.0
	ch.stats_dirty = true
	var w = Game.world
	if w != null:
		w.fx("text", {"pos": ch.global_position + Vector2(0, -90), "text": "%s empowered!" % slot.to_upper(),
			"color": Content.parse_color(e.get("color"), Color(1.0, 0.3, 0.25)), "size": 22})
		w.fx("ring", {"pos": ch.global_position, "radius": ch.radius + 60.0, "color": Content.parse_color(e.get("color"), Color(1.0, 0.3, 0.25))})
		if Game.debug_log:
			print("[g] t=%.2f %s empowers %s (stacks %.0f, choices left %d)" % [w.time, ch.display_name, slot,
				float(ch.counters.get(str(e.get("counter", "stacks")), 0.0)), points(ch)])
	_refresh(ch)
	return true


## The "command" hook: "slot_offer" (the HUD's UP button) and Ctrl/Alt+key ("rank_up") empower while a
## choice is open. Returns true when it handled the command.
static func command(ch: Champion, cmd: String, args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var slot: String = args[0]
	if cmd in ["slot_offer", "empower"]:
		empower(ch, slot)
		return true
	if cmd == "rank_up" and can_empower(ch, slot):
		return empower(ch, slot)
	return false


# -------------------------------------------------------------------- tick ---

## Host, every frame.
static func tick(ch: Champion, _delta: float) -> void:
	_check_world()
	var r: Dictionary = rules(ch)
	var e := _emp(ch)
	if not e.is_empty() and ch.is_bot and points(ch) > 0:
		var order = e.get("bot_order", _slots(e))
		if order is Array:
			for s in order:
				if empower(ch, str(s)):
					break
	var cr = r.get("cooldown_reset_mark")
	if cr is Dictionary:
		for slot in cr:
			var id := str(cr[slot])
			if not ch.find_status(id, ch).is_empty() and float(ch.recast_left.get(slot, 0.0)) <= 0.0 \
					and float(ch.cooldowns.get(slot, 0.0)) > 0.0:
				ch.cooldowns[slot] = 0.0
				ch.remove_status_id(id, ch)
				if Game.world != null:
					Game.world.fx("text", {"pos": ch.global_position + Vector2(0, -80), "text": "%s reset!" % str(slot).to_upper(),
						"color": Color(1.0, 0.85, 0.3), "size": 20})
	if Engine.get_physics_frames() % 6 == 0:
		_refresh(ch)


## Host: offers, marks and badges for the HUD, sent to clients when they change.
static func _refresh(ch: Champion) -> void:
	var r: Dictionary = rules(ch)
	var e := _emp(ch)
	var offers := {}
	var marks := {}
	if not e.is_empty():
		var col := Content.parse_color(e.get("color"), Color(1.0, 0.3, 0.25))
		for s in _slots(e):
			var slot := str(s)
			if can_empower(ch, slot):
				offers[slot] = str(e.get("label", "UP"))
			if is_empowered(ch, slot):
				marks[slot] = col
	var badges := {}
	var b = r.get("badges")
	if b is Dictionary:
		for slot in b:
			var v: float = Effects.num(b[slot], {"caster": ch, "target": ch, "rank": ch.level}, 0.0)
			badges[str(slot)] = str(roundi(v))
	ch.slot_offers = offers
	ch.slot_marks = marks
	ch.slot_badges = badges
	# Clients need the counters too: tooltips and JSON expressions read counter('emp_q').
	var counters := {}
	for k in ch.counters:
		counters[k] = ch.counters[k]
	var d := {"v": ch.net_id, "o": offers, "m": marks, "b": badges, "c": counters}
	var key := str(d)
	if _sent.get(ch.net_id, "") != key and Game.world != null:
		_sent[ch.net_id] = key
		Game.world.fx("kit_slots", d)


## Host and clients: the "kit_slots" fx event.
static func apply_slots_fx(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var u = w.entities.get(int(d.get("v", 0)))
	if not (u is Champion) or not u.puppet:
		return
	var ch: Champion = u
	ch.slot_offers = d.get("o", {})
	ch.slot_marks = d.get("m", {})
	ch.slot_badges = d.get("b", {})
	var c = d.get("c", {})
	if c is Dictionary:
		for k in c:
			ch.counters[k] = float(c[k])
