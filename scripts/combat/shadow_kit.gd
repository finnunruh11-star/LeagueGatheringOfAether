class_name ShadowKit
extends RefCounted
## Character kit (see Kits) for XxTheRealShadowSniperKing2(FirstWasTaken)xX (characters/shadowsniper).
## The engine never calls this file directly: install() puts hooks in a champion's Unit.hooks only when
## its character.json "rules" has one of the keys below. Any character can reuse them:
##   "takedown_upgrades": {"counter": "ssk_takedowns", "unlocks": {"q": 3, "w": 6, "e": 9, "r": 12, "p": 15},
##                         "color": "#ff2038"}
##       the passive icon shows "takedowns/next threshold" (slot badge "p"); every unlocked slot gets a glowing
##       border; reaching a threshold shows a floating text. The counter itself grows in the JSON
##       ("takedown" trigger), so the JSON reads it with counter('ssk_takedowns').
##   "rank_stats":      {"q": {"lethality": [5, 8, 11, 14, 17]}}   flat stats by the slot's rank (0 = nothing)
##   "rank_stats_mult": {"r": {"attack_damage": [1.08, 1.14, 1.2]}} stat multipliers by the slot's rank
##   "out_of_combat_stats": {"e": {"move_speed_bonus": [0.08, ...]}} flat stats by rank while out of combat
##   "hunt": {"slot": "e", "mark": "ssk_hunt", "range": [...], "threshold": [...], "speed": [...],
##            "angle": 60, "permanent": "<expression>", "color": "#ff2038"}
##       enemy champions carrying your status `mark` lose it (and its reveal) as soon as their health is
##       above `threshold` (a fraction of max HP, by the slot's rank). While `permanent` is true, every enemy
##       champion within `range` below the threshold carries it all the time. While you move toward a marked
##       champion (within `angle` degrees of your movement), you gain `speed` move speed (a fraction).
##   "kill_reset": {"slot": "r", "if": "<expression>"}
##       killing an enemy champion resets the slot's cooldown while the expression is true (if its recast is
##       still open, the reset happens as soon as the recast ends).
##   "name_tag": {"color": "#ff1a2e"}
##       the champion's name is drawn above its head (everyone sees it), in full.

const HUNT_STEP := 0.1

static var _st := {}          # champion net_id -> per-champion kit state
static var _sent := {}        # host: champion net_id -> last kit_slots state sent
static var _world_id := 0


static func register() -> void:
	# "ssk_vfx" effects in character.json turn into "ssk" fx events; ShadowFx draws them on every client.
	Kits.add_effect("ssk_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	# "ssk_shift": runs its effects with the target point moved `back` units back toward the caster (a crescent of
	# fixed shape centered on the aimed spot: its circle's center sits that far behind it).
	Kits.add_effect("ssk_shift", func(e: Dictionary, ctx: Dictionary) -> void:
		var c2 := ctx.duplicate()
		var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
		c2.pos = Vector2(ctx.get("pos", Vector2.ZERO)) - dir * Effects.num(e.get("back"), ctx, 0.0)
		Effects.run(e.get("effects", []), c2))
	Kits.add_fx("ssk", func(w: World, d: Dictionary) -> void: ShadowFx.play(w, d))
	Kits.add_fx("ssk_state", func(w: World, d: Dictionary) -> void: ShadowFx.state(w, d))


## The "ssk_vfx" effect: {"type": "ssk_vfx", "fx": "<ShadowFx kind>", "at": "self"|"target"|"pos", ...numbers}.
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if w == null or not (c is Unit):
		return
	var t = ctx.get("target")
	var k := str(e.get("fx", ""))
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var d := {"k": k, "c": c.net_id, "dir": dir, "team": c.team, "seed": randi() % 100000}
	match str(e.get("at", "self")):
		"target":
			d.p = t.global_position if t is Unit else c.global_position
		"pos":
			d.p = ctx.get("pos", c.global_position)
		_:
			d.p = c.global_position
	if t is Unit and t != c:
		d.u = t.net_id
	for key in ["r", "r0", "r1", "ang", "n", "dur", "span", "w", "len"]:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0)
	for key in ["x", "up"]:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0) != 0.0
	match k:
		"q":
			d.a = c.global_position
			d.b = c.global_position + dir * float(d.get("len", 425.0))
			d.h = -c.bar_top()
		"r_hit":
			d.from = c.global_position
		"heart":
			d.only_team = c.team      # enemies only see a few falling feathers where he vanished
	if bool(e.get("always", false)):
		d.always = true
	w.fx("ssk", d)


## The "attack_override" hook: R's empowered attack plays the leap-and-drop clip ("attack_finisher").
static func attack_override(ch: Champion, _t) -> Dictionary:
	var v = rules(ch).get("visuals")
	if v is Dictionary and v.has("finisher_status") and not ch.find_status(str(v.finisher_status)).is_empty():
		return {"finisher_anim": true}
	return {}


static func install(ch: Champion) -> void:
	var r: Dictionary = rules(ch)
	if r.is_empty():
		return
	var any := false
	for k in ["takedown_upgrades", "rank_stats", "rank_stats_mult", "out_of_combat_stats", "hunt", "kill_reset", "name_tag", "visuals"]:
		if r.has(k):
			any = true
	if not any:
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	if r.has("rank_stats") or r.has("rank_stats_mult") or r.has("out_of_combat_stats") or r.has("hunt"):
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, mult: Dictionary, res: Dictionary) -> void: item_stats(c, st, mult, res)
	if r.has("kill_reset") or r.has("visuals"):
		ch.hooks["kill"] = func(c: Champion, victim) -> void: on_kill(c, victim)
	if r.has("visuals"):
		ch.hooks["attack_override"] = func(c: Champion, t) -> Dictionary: return attack_override(c, t)
	if r.has("name_tag"):
		ch.hooks["draw"] = func(c: Champion, n: Node2D) -> void: draw_name(c, n)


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


static func _state(ch: Champion) -> Dictionary:
	_check_world()
	if not _st.has(ch.net_id):
		_st[ch.net_id] = {"t": 0.0, "toward": false, "ooc": false, "ranks": "", "pending": "", "seen": -1}
	return _st[ch.net_id]


## A per-rank value for a slot (arrays are indexed by the slot's rank; 0 when the slot isn't learned).
static func _by_rank(ch: Champion, slot: String, v, def := 0.0) -> float:
	var r := int(ch.ranks.get(slot, 0))
	if r <= 0:
		return def
	return Effects.num(v, {"caster": ch, "target": ch, "rank": r}, def)


# ------------------------------------------------------------------- stats ---

## The "item_stats" hook: stats from ability ranks, out of combat and the hunt.
static func item_stats(ch: Champion, st: Dictionary, mult: Dictionary, _res: Dictionary) -> void:
	var r: Dictionary = rules(ch)
	var rs = r.get("rank_stats")
	if rs is Dictionary:
		for slot in rs:
			var per = rs[slot]
			if per is Dictionary:
				for k in per:
					st[k] = float(st.get(k, 0.0)) + _by_rank(ch, str(slot), per[k], 0.0)
	var rm = r.get("rank_stats_mult")
	if rm is Dictionary:
		for slot in rm:
			var per = rm[slot]
			if per is Dictionary:
				for k in per:
					mult[k] = float(mult.get(k, 1.0)) * _by_rank(ch, str(slot), per[k], 1.0)
	var oc = r.get("out_of_combat_stats")
	if oc is Dictionary and not ch.dead and not ch.in_combat():
		for slot in oc:
			var per = oc[slot]
			if per is Dictionary:
				for k in per:
					st[k] = float(st.get(k, 0.0)) + _by_rank(ch, str(slot), per[k], 0.0)
	var h = r.get("hunt")
	if h is Dictionary and bool(_state(ch).get("toward", false)):
		st.move_speed_bonus = float(st.get("move_speed_bonus", 0.0)) + _by_rank(ch, str(h.get("slot", "e")), h.get("speed"), 0.0)


# -------------------------------------------------------------------- tick ---

## Host, every frame.
static func tick(ch: Champion, delta: float) -> void:
	var r: Dictionary = rules(ch)
	var s := _state(ch)
	# Stats that depend on ranks or on combat: recompute when either changes.
	var rk := str(ch.ranks)
	var ooc: bool = not ch.in_combat()
	if rk != str(s.ranks) or ooc != bool(s.ooc):
		s.ranks = rk
		s.ooc = ooc
		ch.stats_dirty = true
	# A kill reset that waited for the recast to end.
	var slot_p := str(s.get("pending", ""))
	if slot_p != "" and float(ch.recast_left.get(slot_p, 0.0)) <= 0.0:
		s.pending = ""
		_reset(ch, slot_p)
	var h = r.get("hunt")
	if h is Dictionary:
		s.t = float(s.t) - delta
		if float(s.t) <= 0.0:
			s.t = HUNT_STEP
			_hunt(ch, h, s)
	var tu = r.get("takedown_upgrades")
	if tu is Dictionary:
		_announce(ch, tu, s)
	if Engine.get_physics_frames() % 6 == 0:
		_refresh(ch)
	if r.has("visuals"):
		_sync_visuals(ch, r.visuals, s)


## Host: tells every client who bleeds from him and who he hunts (ShadowFx's overlay draws the rest).
static func _sync_visuals(ch: Champion, v, s: Dictionary) -> void:
	var w = Game.world
	if w == null or not (v is Dictionary):
		return
	s.vt = float(s.get("vt", 0.0)) - w.get_physics_process_delta_time()
	if Engine.get_physics_frames() % 4 != 0:
		return
	var bleed_id := str(v.get("bleed", "ssk_bleed"))
	var mark := str(rules(ch).get("hunt", {}).get("mark", "ssk_hunt"))
	var b := []
	var h := []
	for u in w.units:
		if u.dead or u.team == ch.team:
			continue
		if not u.find_status(bleed_id, ch).is_empty():
			b.append(u.net_id)
		if u is Champion and not u.find_status(mark, ch).is_empty():
			h.append(u.net_id)
	var tu = rules(ch).get("takedown_upgrades", {})
	var td: int = int(ch.counters.get(str(tu.get("counter", "takedowns")) if tu is Dictionary else "takedowns", 0.0))
	var d := {"c": ch.net_id, "b": b, "h": h, "td": td, "tb": td >= int(v.get("true_bleed_at", 15)), "tw": bool(s.get("toward", false)),
		"always": true}
	var key := str(d)
	if key != str(s.get("vsent", "")) or float(s.vt) <= 0.0:
		s.vsent = key
		s.vt = 1.0
		w.fx("ssk_state", d)


static func _hunt(ch: Champion, h: Dictionary, s: Dictionary) -> void:
	var slot := str(h.get("slot", "e"))
	var id := str(h.get("mark", "hunt"))
	var w = Game.world
	if w == null:
		return
	var learned: bool = int(ch.ranks.get(slot, 0)) > 0
	var thr: float = _by_rank(ch, slot, h.get("threshold"), 0.0)
	var rng: float = _by_rank(ch, slot, h.get("range"), 0.0)
	var permanent: bool = learned and not ch.dead and h.has("permanent") \
		and Effects.num(h.permanent, {"caster": ch, "target": ch, "rank": ch.level}, 0.0) != 0.0
	var col := Content.parse_color(h.get("color"), Color(1.0, 0.12, 0.2))
	var marked: Array = []
	for u in w.units:
		if not (u is Champion) or u.dead or u.team == ch.team:
			continue
		var has_mark: bool = not u.find_status(id, ch).is_empty()
		var low: bool = u.hp <= u.stats.max_hp * thr
		if has_mark and not low:
			# Healed above the threshold: the hunt loses it.
			u.remove_status_id(id, ch)
			has_mark = false
		elif permanent and low and u.global_position.distance_to(ch.global_position) <= rng \
				and float(u.find_status(id, ch).get("time", 0.0)) < 0.3:
			Effects.run([
				{"type": "buff", "id": id, "duration": 0.5, "keep_longer": true, "add": {}},
				{"type": "reveal", "id": id, "duration": 0.5, "keep_longer": true},
			], {"caster": ch, "team": ch.team, "target": u, "src_slot": "passive", "ability": "hunt", "char": ch.char_id, "color": col})
			if not has_mark:
				_eye(w, u, col)
			has_mark = true
		if has_mark:
			marked.append(u)
	# Faster while moving toward a marked champion.
	var toward := false
	if learned and not ch.dead and ch.velocity.length() > 10.0:
		var dir: Vector2 = ch.velocity.normalized()
		var lim: float = cos(deg_to_rad(Effects.num(h.get("angle"), {"caster": ch}, 60.0)))
		for u in marked:
			var to: Vector2 = u.global_position - ch.global_position
			if to.length() > 1.0 and dir.dot(to.normalized()) >= lim:
				toward = true
				break
	if toward != bool(s.toward):
		s.toward = toward
		ch.stats_dirty = true
	# Both teams see the hunted champions: ShadowFx draws a red wolf eye over them (see _sync_visuals).


static func _eye(w: World, u: Unit, col: Color) -> void:
	w.fx("text", {"pos": u.global_position + Vector2(0, -95), "text": "HUNTED", "color": col, "size": 14})


static func _announce(ch: Champion, tu: Dictionary, s: Dictionary) -> void:
	var n: int = int(ch.counters.get(str(tu.get("counter", "takedowns")), 0.0))
	var seen: int = int(s.seen)
	s.seen = n
	if seen < 0 or n <= seen or Game.world == null:
		return
	var un = tu.get("unlocks", {})
	if not (un is Dictionary):
		return
	for slot in un:
		var need := int(un[slot])
		if seen < need and n >= need:
			var label := "PASSIVE" if str(slot) == "p" else str(slot).to_upper()
			Game.world.fx("text", {"pos": ch.global_position + Vector2(0, -110), "text": "%s UPGRADED" % label,
				"color": Content.parse_color(tu.get("color"), Color(1.0, 0.12, 0.2)), "size": 24})
			Game.world.fx("ring", {"pos": ch.global_position, "radius": ch.radius + 70.0,
				"color": Content.parse_color(tu.get("color"), Color(1.0, 0.12, 0.2))})


# ------------------------------------------------------------------- kills ---

## Host: the "kill" hook (before the takedown counter grows for this kill).
static func on_kill(ch: Champion, victim) -> void:
	if rules(ch).has("visuals") and victim is Champion and victim.team != ch.team and Game.world != null:
		# Enemies he kills fall apart into black feathers.
		Game.world.fx("ssk", {"k": "death", "p": victim.global_position, "team": ch.team, "always": true})
	var kr = rules(ch).get("kill_reset")
	if not (kr is Dictionary) or not (victim is Champion) or victim.team == ch.team:
		return
	if kr.has("if") and Effects.num(kr.get("if"), {"caster": ch, "target": victim, "rank": ch.level}, 0.0) == 0.0:
		return
	var slot := str(kr.get("slot", "r"))
	if float(ch.recast_left.get(slot, 0.0)) > 0.0:
		_state(ch).pending = slot   # reset once the recast is over (its end starts the cooldown)
	else:
		_reset(ch, slot)


static func _reset(ch: Champion, slot: String) -> void:
	if float(ch.cooldowns.get(slot, 0.0)) <= 0.0:
		return
	ch.cooldowns[slot] = 0.0
	if Game.world != null:
		Game.world.fx("text", {"pos": ch.global_position + Vector2(0, -80), "text": "%s RESET" % slot.to_upper(),
			"color": Color(1.0, 0.15, 0.2), "size": 22})
		if rules(ch).has("visuals"):
			# The shattered heart pieces itself together and breaks again.
			Game.world.fx("ssk", {"k": "reform", "c": ch.net_id, "p": ch.global_position, "team": ch.team})
		if Game.debug_log:
			print("[kit] t=%.2f %s: %s cooldown reset by a kill" % [Game.world.time, ch.display_name, slot])


# --------------------------------------------------------------------- HUD ---

## Host: badges and marks for the HUD, sent to clients with GKit's "kit_slots" fx when they change.
static func _refresh(ch: Champion) -> void:
	var tu = rules(ch).get("takedown_upgrades")
	var badges := {}
	var marks := {}
	if tu is Dictionary:
		var n: int = int(ch.counters.get(str(tu.get("counter", "takedowns")), 0.0))
		var next := 0
		var un = tu.get("unlocks", {})
		if un is Dictionary:
			var col := Content.parse_color(tu.get("color"), Color(1.0, 0.12, 0.2))
			for slot in un:
				var need := int(un[slot])
				if n >= need:
					marks[str(slot)] = col
				elif next == 0 or need < next:
					next = need
		badges["p"] = "%d/%d" % [n, next] if next > 0 else str(n)
	ch.slot_badges = badges
	ch.slot_marks = marks
	var counters := {}
	for k in ch.counters:
		counters[k] = ch.counters[k]
	var d := {"v": ch.net_id, "o": ch.slot_offers, "m": marks, "b": badges, "c": counters}
	var key := str(d)
	if _sent.get(ch.net_id, "") != key and Game.world != null:
		_sent[ch.net_id] = key
		Game.world.fx("kit_slots", d)


## Host and clients: the "draw" hook. The full name above the head, in its color.
static func draw_name(ch: Champion, n: Node2D) -> void:
	var nt = rules(ch).get("name_tag")
	if not (nt is Dictionary):
		return
	var font := ThemeDB.fallback_font
	var size := int(nt.get("size", 15))
	var text: String = ch.display_name
	var wd: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := Vector2(-wd * 0.5, ch.bar_top() - 24.0)
	n.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.9))
	n.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Content.parse_color(nt.get("color"), Color(1.0, 0.1, 0.18)))
