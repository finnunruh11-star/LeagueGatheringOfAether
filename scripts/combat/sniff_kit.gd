class_name SniffKit
extends RefCounted
## Character kit (see Kits) for Sniff (characters/sniff): the passive's nine Red / Black choices, his color,
## charge stacks and the Red / Black abilities. Installed only for characters whose "rules" have a "sniff"
## block. Everything it adds to the engine is generic (hooks and fields documented in characters/MODDING.md).
##
## State that clients need lives in Champion.counters (sent with the "sniff_state" fx event):
##   sniff_stacks   stacks earned (0-9)          sniff_picks   choices made (0-9)
##   sniff_c1..c9   1 = Red picked, 2 = Black     sniff_color   0 base, 1 Red, 2 Black
##   sniff_charge   Red charge stacks             sniff_echarges  Black E (Umbris) charges
##   sniff_ooc      1 while out of combat
## Host-only bookkeeping is a Dictionary in the champion's meta "sniff" (see _st()).

const RED := 1
const BLACK := 2
const CHOICES := [
	["+15 move speed", "+10 AP and +10 AD"],
	["+15 move speed, -30 attack range", "+5% magic penetration, -100 max HP"],
	["first-hit damage (5% AP + 5% AD)", "extra slow (5%)"],
	["+200 gold now", "-200 gold now, +600 gold in 15 minutes"],
	["+5% move speed, +5% attack speed, -100 max mana", "+5% AP, +5% AD, mana costs +10"],
	["first-hit damage again", "extra slow again"],
	["area first-hit damage (5% AP + 5% AD)", "+50 attack range"],
	["+25% crit damage", "+10% omnivamp"],
	["-100 max mana, -90% mana regen, +50% move speed out of combat", "-25 armor, -25 MR, walk through walls out of combat"],
]
const SHORT := [
	["+15 MS", "+10 AP/AD"], ["+15 MS -30 rng", "+5% mpen -100 HP"], ["first hit", "slow"],
	["+200 g", "-200/+600 g"], ["+5% MS/AS", "+5% AP/AD"], ["first hit", "slow"],
	["area hit", "+50 rng"], ["+25% crit", "+10% vamp"], ["OOC speed", "walls"],
]

static var _sent := {}       # host: champion net_id -> last state sent to clients
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("sniff_charge", func(e: Dictionary, ctx: Dictionary) -> void: charge_effect(e, ctx))
	Kits.add_effect("sniff_discharge", func(e: Dictionary, ctx: Dictionary) -> void: discharge_effect(e, ctx))
	Kits.add_effect("sniff_bane", func(e: Dictionary, ctx: Dictionary) -> void: bane_effect(e, ctx))
	Kits.add_effect("sniff_pmv", func(e: Dictionary, ctx: Dictionary) -> void: pmv_effect(e, ctx))
	Kits.add_effect("sniff_umbris", func(e: Dictionary, ctx: Dictionary) -> void: umbris_effect(e, ctx))
	Kits.add_effect("sniff_assassinate", func(e: Dictionary, ctx: Dictionary) -> void: assassinate_effect(e, ctx))
	Kits.add_effect("settle", func(e: Dictionary, ctx: Dictionary) -> void: settle_effect(e, ctx))
	Kits.add_fx("sniff_state", func(w: World, d: Dictionary) -> void: apply_state_fx(w, d))
	Kits.add_command("sniff_pick", func(ch: Champion, args: Array) -> void: pick_command(ch, args))


static func install(ch: Champion) -> void:
	if cfg(ch).is_empty():
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	ch.hooks["dealt"] = func(c: Champion, victim: Unit, dealt: float, dtype: String, hit: Dictionary) -> void: on_dealt(c, victim, dealt, dtype, hit)
	ch.hooks["unit_died"] = func(c: Champion, u: Unit, killer) -> void: on_unit_died(c, u, killer)
	ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, mult: Dictionary, res: Dictionary) -> void: item_stats(c, st, mult, res)
	ch.hooks["ability_variant"] = func(c: Champion, slot: String) -> String: return ability_variant(c, slot)
	ch.hooks["ability_cost"] = func(c: Champion, ab: Dictionary, cost: float) -> float: return ability_cost(c, ab, cost)
	ch.hooks["heal_mult"] = func(c: Champion, ctx: Dictionary) -> float: return heal_mult(c, ctx)
	ch.hooks["attack_override"] = func(c: Champion, t) -> Dictionary: return attack_override(c, t)
	ch.hooks["attack_preview"] = ch.hooks["attack_override"]
	ch.hooks["tip_extra"] = func(c: Champion, slot: String, expanded: bool) -> String: return tip_extra(c, slot, expanded)
	ch.hooks["bar_mark"] = func(c: Champion, u: Unit) -> float: return bar_mark(c, u)
	# Red and Black Sniff use the "red" / "black" sprite forms (host and clients: the color is a synced counter).
	ch.hooks["sprite_form"] = func(u: Unit) -> String: return ["", "red", "black"][clampi(color_of(u), 0, 2)]


static func cfg(u) -> Dictionary:
	if is_instance_valid(u) and u is Champion:
		var r = u.def.get("rules")
		if r is Dictionary and r.get("sniff") is Dictionary:
			return r.sniff
	return {}


static func _st(ch: Champion) -> Dictionary:
	if not ch.has_meta("sniff"):
		ch.set_meta("sniff", {
			"last_dealt": -100.0, "red_cd": 0.0, "ooc": true, "charge_t": -100.0, "casts": {},
			"root_last": {}, "root_cd": {}, "atk_serial": 0, "first_inst": null, "first_id": "", "first_checked": false,
			"gold_due": [], "lvl_stacks": 0, "e_recharge": 0.0, "e_recharge_total": 1.0, "wall_push": -1.0,
		})
	return ch.get_meta("sniff")


static func _check_world() -> void:
	var w = Game.world
	var id: int = w.get_instance_id() if w != null else 0
	if id != _world_id:
		_world_id = id
		_sent = {}


static func cnt(ch: Champion, id: String) -> float:
	return float(ch.counters.get(id, 0.0))


static func color_of(ch: Champion) -> int:
	return int(cnt(ch, "sniff_color"))


## 1 = Red, 2 = Black, 0 = not picked yet.
static func choice(ch: Champion, n: int) -> int:
	return int(cnt(ch, "sniff_c%d" % n))


static func _col(ch: Champion, which: String) -> Color:
	var cols = cfg(ch).get("colors", {})
	var fallback := {"base": Color("#3d7dff"), "red": Color("#c8405e"), "black": Color("#2c3460")}
	return Content.parse_color(cols.get(which) if cols is Dictionary else null, fallback.get(which, Color.WHITE))


static func _num(v, ctx: Dictionary, def: float) -> float:
	return Effects.num(v, ctx, def)


# ------------------------------------------------------------------ hooks ---

static func ability_variant(ch: Champion, _slot: String) -> String:
	match color_of(ch):
		RED:
			return "red"
		BLACK:
			return "black"
	return ""


## Black 5: every mana cost +10.
static func ability_cost(ch: Champion, _ab: Dictionary, cost: float) -> float:
	if choice(ch, 5) == BLACK and cost > 0.0:
		return cost + 10.0
	return cost


## Healing from his first legendary / mythic item is 20% stronger.
static func heal_mult(ch: Champion, ctx: Dictionary) -> float:
	var item := str(ctx.get("item", ""))
	if item == "" or ch.puppet:
		return 1.0
	var s := _st(ch)
	if item == str(s.first_id) and _first_owned(ch):
		return 1.0 + float(cfg(ch).get("first_item_bonus", 0.2))
	return 1.0


static func _first_owned(ch: Champion) -> bool:
	var s := _st(ch)
	if s.first_inst == null:
		return false
	for inst in ch.items:
		if inst != null and is_same(inst, s.first_inst):
			return true
	return false


## Black: a dagger (melee, 10-30% more damage by level) against enemies within 175 range.
static func attack_override(ch: Champion, t) -> Dictionary:
	if color_of(ch) != BLACK or not (is_instance_valid(t) and t is Unit):
		return {}
	var bb: Dictionary = cfg(ch).get("black_bonus", {})
	var edge: float = ch.global_position.distance_to(t.global_position) - ch.radius - t.radius
	if edge > float(bb.get("dagger_range", 175.0)):
		return {}
	var f := clampf((ch.level - 1) / 17.0, 0.0, 1.0)
	var m := lerpf(float(bb.get("dagger_mult_1", 0.1)), float(bb.get("dagger_mult_18", 0.3)), f)
	return {"ranged": false, "damage_mult": 1.0 + m, "hit_vfx": "slash2_c5", "finisher_anim": true}


## The "item_stats" hook: first-item bonus, the picks, the color bonus and charge stacks.
static func item_stats(ch: Champion, st: Dictionary, mult: Dictionary, _res: Dictionary) -> void:
	var c := cfg(ch)
	var s := _st(ch)
	# First legendary or mythic item: +20% of its flat stats ("stats"; multipliers like Rabadon's stay).
	if s.first_inst == null and not bool(s.first_checked):
		for inst in ch.items:
			if inst == null:
				continue
			var it0 = Game.items.get(inst.id)
			if it0 != null and str(it0.rarity) in ["legendary", "mythic"]:
				s.first_inst = inst
				s.first_id = str(inst.id)
				s.first_checked = true
				if Game.debug_log and Game.world != null:
					print("[sniff] t=%.2f first item: %s (+20%% stats)" % [Game.world.time, s.first_id])
				break
	if _first_owned(ch):
		var it = Game.items.get(str(s.first_id))
		if it != null:
			var fb := float(c.get("first_item_bonus", 0.2))
			for k in it.stats:
				var v = it.stats[k]
				var add: float = v if v is float else Effects.num(v, {"caster": ch, "target": ch, "rank": ch.level}, 0.0)
				st[k] = float(st.get(k, 0.0)) + add * fb
	# The nine choices.
	var add_s := func(k: String, v: float) -> void: st[k] = float(st.get(k, 0.0)) + v
	var mul_s := func(k: String, v: float) -> void: mult[k] = float(mult.get(k, 1.0)) * v
	if choice(ch, 1) == RED:
		add_s.call("move_speed", 15.0)
	elif choice(ch, 1) == BLACK:
		add_s.call("ability_power", 10.0)
		add_s.call("attack_damage", 10.0)
	if choice(ch, 2) == RED:
		add_s.call("move_speed", 15.0)
		add_s.call("attack_range", -30.0)
	elif choice(ch, 2) == BLACK:
		add_s.call("magic_pen_percent", 0.05)
		add_s.call("max_hp", -100.0)
	if choice(ch, 5) == RED:
		add_s.call("move_speed_bonus", 0.05)
		mul_s.call("attack_speed", 1.05)
		add_s.call("max_mana", -100.0)
	elif choice(ch, 5) == BLACK:
		mul_s.call("ability_power", 1.05)
		mul_s.call("attack_damage", 1.05)
	if choice(ch, 7) == BLACK:
		add_s.call("attack_range", 50.0)
	if choice(ch, 8) == RED:
		add_s.call("crit_damage", 0.25)
	elif choice(ch, 8) == BLACK:
		add_s.call("omnivamp", 0.10)
	var ooc: bool = bool(s.ooc)
	if choice(ch, 9) == RED:
		add_s.call("max_mana", -100.0)
		# -90% of his own regen; items that give a % of base regen still count from the value before the cut.
		var base_regen: float = float(ch.base_stats.get("mana_regen", 0.0))
		var pct: float = float(st.get("mana_regen_percent", 0.0))
		st.mana_regen = float(st.get("mana_regen", 0.0)) - 0.9 * base_regen / maxf(1.0 + pct, 0.01)
		if ooc:
			add_s.call("move_speed_bonus", 0.5)
	elif choice(ch, 9) == BLACK:
		add_s.call("armor", -25.0)
		add_s.call("magic_resist", -25.0)
		if ooc or float(s.wall_push) > 0.0:
			add_s.call("phase_walls", 1.0)
	# Color bonus.
	match color_of(ch):
		RED:
			add_s.call("bonus_attack_speed", float(c.get("red_bonus", {}).get("bonus_attack_speed", 0.2)))
		BLACK:
			add_s.call("attack_range", float(c.get("black_bonus", {}).get("attack_range", 100.0)))
	# Charge stacks.
	var n := cnt(ch, "sniff_charge")
	if n > 0.0:
		var cc: Dictionary = c.get("charge", {})
		var rr := clampi(int(ch.ranks.get("r", 1)), 1, 3)
		var apad = cc.get("apad", [0.005, 0.01, 0.015])
		var per: float = float(apad[rr - 1]) if apad is Array and apad.size() >= rr else 0.01
		add_s.call("move_speed_bonus", float(cc.get("ms", 0.03)) * n)
		add_s.call("bonus_attack_speed", float(cc.get("as", 0.03)) * n)
		mul_s.call("ability_power", 1.0 + per * n)
		mul_s.call("attack_damage", 1.0 + per * n)
		st.attack_speed_cap = 99.0


## Host: every hit Sniff lands (after armor/MR). Only his attacks and abilities count, never items or runes.
static func on_dealt(ch: Champion, victim: Unit, _dealt: float, dtype: String, hit: Dictionary) -> void:
	if bool(hit.get("sniff_bonus", false)) or not is_instance_valid(victim):
		return
	var w = Game.world
	var s := _st(ch)
	s.last_dealt = w.time
	var is_attack := bool(hit.get("attack", false))
	var slot := str(hit.get("ability", ""))
	var is_ability: bool = slot in ["q", "w", "e", "r"] and str(hit.get("item", "")) == ""
	if not (is_attack or is_ability) or victim.is_structure or victim.is_ward or victim.team == ch.team:
		return
	var is_dot := bool(hit.get("dot", false))
	var cast := int(hit.get("cast", 0))
	var frame := Engine.get_physics_frames()
	var rec: Dictionary = {}
	if is_ability and cast > 0:
		if not s.casts.has(cast):
			s.casts[cast] = {"first": -1, "t": w.time, "champs": {}}
			# Forget casts older than 30 s.
			for k in s.casts.keys():
				if w.time - float(s.casts[k].t) > 30.0:
					s.casts.erase(k)
		rec = s.casts[cast]
	var c := cfg(ch)
	# Charge stacks (Red R): +1 per attack on a champion, +4 per ability that hits one, +2 per further champion.
	var charge := cnt(ch, "sniff_charge")
	if charge > 0.0 and victim.is_champion:
		var cc: Dictionary = c.get("charge", {})
		var gain := 0.0
		if is_attack:
			gain = float(cc.get("per_attack", 1))
		elif not rec.is_empty() and not rec.champs.has(victim.net_id):
			gain = float(cc.get("per_ability", 4)) if rec.champs.is_empty() else float(cc.get("per_extra_champion", 2))
			rec.champs[victim.net_id] = true
		if gain > 0.0:
			_add_charge(ch, gain)
	# First-hit damage (Red 3 / 6) and area first-hit damage (Red 7).
	var r3 := (1 if choice(ch, 3) == RED else 0) + (1 if choice(ch, 6) == RED else 0)
	var r7 := 1 if choice(ch, 7) == RED else 0
	if (r3 > 0 or r7 > 0) and not is_dot:
		var pct := 0.0
		if is_attack:
			pct = 0.05 * (r3 + r7)
		elif not rec.is_empty():
			if int(rec.first) < 0:
				rec.first = frame
				pct = 0.05 * (r3 + r7)
			elif int(rec.first) == frame and r7 > 0:
				pct = 0.05
		if pct > 0.0 and not victim.dead:
			var fh: Dictionary = c.get("first_hit", {})
			var amt: float = pct / 0.05 * (float(fh.get("ap", 0.05)) * ch.stats.ability_power + float(fh.get("ad", 0.05)) * ch.stats.attack_damage)
			if Game.debug_log:
				print("[sniff] t=%.2f first-hit bonus %.0f%% on %s" % [w.time, pct * 100.0, victim.display_name])
			victim.take_damage(amt, ch, dtype, {"sniff_bonus": true, "proc": true, "vfx": "spark", "col": _col(ch, "red")})
	# Red color: once per combat, extra damage on the first hit on a champion.
	if color_of(ch) == RED and victim.is_champion and float(s.red_cd) <= 0.0 and not victim.dead:
		var rb: Dictionary = c.get("red_bonus", {})
		var ctx := {"caster": ch, "target": victim, "rank": ch.level}
		s.red_cd = float(rb.get("cooldown", 20.0))
		if Game.debug_log:
			print("[sniff] t=%.2f red bonus on %s" % [w.time, victim.display_name])
		victim.take_damage(_num(rb.get("magic", "100 + 0.2 * ap"), ctx, 0.0), ch, "magic", {"sniff_bonus": true, "proc": true, "vfx": "fire"})
		if not victim.dead:
			victim.take_damage(_num(rb.get("physical", "0.2 * ad"), ctx, 0.0), ch, "physical", {"sniff_bonus": true, "proc": true, "vfx": "none"})
	if victim.dead:
		return
	# Extra slow (Black 3 / 6): every hit, ticks included, slows 5% each for 1 s on top of other slows.
	var b3 := (1 if choice(ch, 3) == BLACK else 0) + (1 if choice(ch, 6) == BLACK else 0)
	if b3 > 0:
		var es: Dictionary = c.get("extra_slow", {})
		victim.add_status({"type": "slow", "amount": float(es.get("amount", 0.05)) * b3, "time": float(es.get("duration", 1.0)),
			"additive": true, "id": "sniff_slow"}, ch, "%d:sniff_slow" % ch.net_id)
	# Black root: two different attacks / abilities on the same enemy within 2.5 s.
	if color_of(ch) == BLACK and not is_dot:
		var key := ""
		if is_attack:
			s.atk_serial = int(s.atk_serial) + 1
			key = "a%d" % int(s.atk_serial)
		else:
			key = "c%d" % cast
		var bb: Dictionary = c.get("black_bonus", {})
		var vid := victim.net_id
		var last = s.root_last.get(vid)
		if last is Dictionary and str(last.key) != key and w.time - float(last.t) <= float(bb.get("root_window", 2.5)) \
				and w.time >= float(s.root_cd.get(vid, -1.0)):
			var f := clampf((ch.level - 1) / 17.0, 0.0, 1.0)
			s.root_cd[vid] = w.time + lerpf(float(bb.get("root_cd_1", 40.0)), float(bb.get("root_cd_18", 15.0)), f)
			s.root_last.erase(vid)
			Effects.run([{"type": "root", "duration": float(bb.get("root", 1.0))}], {"caster": ch, "team": ch.team, "target": victim,
				"src_slot": "passive", "ability": "Black root"})
		elif not (last is Dictionary and str(last.key) == key):
			s.root_last[vid] = {"key": key, "t": w.time}


## Host: every death in the match. Takedowns, epic monsters, towers and R's mark give stacks.
static func on_unit_died(ch: Champion, u: Unit, killer) -> void:
	if not is_instance_valid(u) or u.team == ch.team:
		return
	var w = Game.world
	var credit = killer
	if is_instance_valid(credit) and credit is Summon and is_instance_valid(credit.owner_unit):
		credit = credit.owner_unit
	var helped: bool = u.damagers.has(ch.net_id) and w.time - float(u.damagers[ch.net_id]) < 10.0
	if u is Champion:
		var mine: bool = credit == ch or helped or (u.last_champion_hit == ch and w.time - u.last_champion_hit_time < 10.0)
		if mine:
			add_stacks(ch, 1, "takedown")
		var rm: Dictionary = cfg(ch).get("r_mark", {})
		if not u.find_status(str(rm.get("id", "sniff_r_mark")), ch).is_empty():
			add_stacks(ch, int(rm.get("stacks", 1)), "marked champion died")
	elif u is Monster and u.epic:
		if credit == ch or (helped and is_instance_valid(credit) and credit is Champion and credit.team == ch.team):
			add_stacks(ch, 1, "epic monster")
	elif u is Tower and not ch.dead:
		# A tower kill or assist: he hit it lately or was close when his team took it.
		var near: bool = ch.global_position.distance_to(u.global_position) <= float(cfg(ch).get("tower_assist_range", 1200.0))
		if credit == ch or helped or near:
			add_stacks(ch, 1, "tower")


static func add_stacks(ch: Champion, n: int, why: String) -> void:
	var mx := int(cfg(ch).get("max_stacks", 9))
	var before := int(cnt(ch, "sniff_stacks"))
	var now := mini(before + n, mx)
	if now == before:
		return
	ch.counters["sniff_stacks"] = float(now)
	var w = Game.world
	if Game.debug_log:
		print("[sniff] t=%.2f %s gains %d stack(s) (%s): %d/%d" % [w.time, ch.display_name, now - before, why, now, mx])
	w.fx("text", {"pos": ch.global_position + Vector2(0, -95), "text": "Stack %d/%d" % [now, mx], "color": Color(0.75, 0.8, 1.0), "size": 18, "team": ch.team, "only_team": ch.team})
	_refresh(ch)


# ------------------------------------------------------------------ picks ---

static func open_choices(ch: Champion) -> int:
	return maxi(int(cnt(ch, "sniff_stacks")) - int(cnt(ch, "sniff_picks")), 0)


## Host: the "sniff_pick" command, args ["red"] or ["black"]. Only in his base.
static func pick_command(ch: Champion, args: Array) -> void:
	if cfg(ch).is_empty() or args.is_empty():
		return
	var side := str(args[0])
	if not side in ["red", "black"]:
		return
	if open_choices(ch) <= 0:
		return
	if not ch.in_base_shop_range():
		ch.world.fx("notice", {"peer": ch.peer, "text": "Sniff can only choose in his base."})
		return
	pick(ch, RED if side == "red" else BLACK)


static func pick(ch: Champion, side: int) -> void:
	var c := cfg(ch)
	var s := _st(ch)
	var w = Game.world
	var n := int(cnt(ch, "sniff_picks")) + 1
	ch.counters["sniff_c%d" % n] = float(side)
	ch.counters["sniff_picks"] = float(n)
	if n == 4:
		if side == RED:
			ch.add_gold(float(c.get("red_gold", 200)), ch.global_position)
		else:
			var bd: Dictionary = c.get("black_debt", {})
			ch.gold += float(bd.get("now", -200))   # may go below zero (debt)
			s.gold_due.append([w.time + float(bd.get("delay", 900)), float(bd.get("later", 600))])
	if Game.debug_log:
		print("[sniff] t=%.2f %s picks %s %d: %s" % [w.time, ch.display_name, "Red" if side == RED else "Black", n, CHOICES[n - 1][side - 1]])
	w.fx("text", {"pos": ch.global_position + Vector2(0, -95), "text": "%s %d" % ["Red" if side == RED else "Black", n],
		"color": _col(ch, "red") if side == RED else _col(ch, "black").lightened(0.4), "size": 20})
	if n >= 9 and color_of(ch) == 0:
		var reds := 0
		for i in range(1, 10):
			if choice(ch, i) == RED:
				reds += 1
		var col := RED if reds >= 5 else BLACK
		ch.counters["sniff_color"] = float(col)
		if col == BLACK:
			ch.counters["sniff_echarges"] = float(int(c.get("umbris", {}).get("charges", 3)))
		ch.color = _mix(ch, col)
		w.fx("text", {"pos": ch.global_position + Vector2(0, -120), "text": "Sniff turns %s!" % ("Red" if col == RED else "Black"),
			"color": _col(ch, "red") if col == RED else Color(0.6, 0.65, 0.9), "size": 26})
		w.fx("ring", {"pos": ch.global_position, "radius": ch.radius + 90.0, "color": ch.color})
		if Game.debug_log:
			print("[sniff] t=%.2f %s's color is %s (%d red picks)" % [w.time, ch.display_name, "Red" if col == RED else "Black", reds])
	ch.stats_dirty = true
	_refresh(ch)


## His body color: blue, or mostly the chosen color with some blue.
static func _mix(ch: Champion, col: int) -> Color:
	var blue := _col(ch, "base")
	if col == RED:
		return _col(ch, "red").lerp(blue, 0.25)
	if col == BLACK:
		return Color(0.08, 0.08, 0.11).lerp(blue, 0.3)
	return blue


# ------------------------------------------------------------------- tick ---

## Host, every frame.
static func tick(ch: Champion, delta: float) -> void:
	_check_world()
	var w = Game.world
	var c := cfg(ch)
	var s := _st(ch)
	# Every third level (3, 6, ... 18) gives a stack.
	var want := mini(int(ch.level / float(int(c.get("level_every", 3)))), int(c.get("level_max_stacks", 6)))
	if want > int(s.lvl_stacks):
		var gain := want - int(s.lvl_stacks)
		s.lvl_stacks = want
		add_stacks(ch, gain, "level %d" % ch.level)
	# Every 30 CS (minions, monsters and pets killed) gives a stack.
	var cs_every := int(c.get("cs_every", 30))
	if cs_every > 0 and int(ch.cs / cs_every) > int(s.get("cs_stacks", 0)):
		var got := int(ch.cs / cs_every) - int(s.get("cs_stacks", 0))
		s.cs_stacks = int(ch.cs / cs_every)
		add_stacks(ch, got, "%d CS" % ch.cs)
	# Out of combat: 5 s without dealing or taking damage.
	var since: float = w.time - maxf(ch.hurt_t, float(s.last_dealt))
	var ooc: bool = since >= float(c.get("out_of_combat", 5.0)) and not ch.dead
	if ooc != bool(s.ooc):
		s.ooc = ooc
		ch.counters["sniff_ooc"] = 1.0 if ooc else 0.0
		ch.stats_dirty = true
		# Black 9: combat starts inside a wall -> 0.25 s left, then pushed out at the closest edge.
		if not ooc and choice(ch, 9) == BLACK and w.map.is_wall(ch.global_position):
			s.wall_push = float(c.get("wall_grace", 0.25))
	if float(s.wall_push) > 0.0:
		s.wall_push = float(s.wall_push) - delta
		if float(s.wall_push) <= 0.0:
			s.wall_push = -1.0
			ch.stats_dirty = true
			if w.map.is_wall(ch.global_position):
				ch.teleport(w.map.nearest_open(ch.global_position))
	if ooc and float(s.red_cd) > 0.0:
		s.red_cd = maxf(float(s.red_cd) - delta, 0.0)
	# Charge stacks end after 6 s without gaining one.
	if cnt(ch, "sniff_charge") > 0.0 and w.time - float(s.charge_t) >= float(c.get("charge", {}).get("timeout", 6.0)):
		ch.counters["sniff_charge"] = 0.0
		ch.stats_dirty = true
		if Game.debug_log:
			print("[sniff] t=%.2f charge stacks lost" % w.time)
	# Black E charges.
	if color_of(ch) == BLACK:
		var mx := int(c.get("umbris", {}).get("charges", 3))
		if int(cnt(ch, "sniff_echarges")) < mx:
			s.e_recharge = float(s.e_recharge) - delta
			if float(s.e_recharge) <= 0.0:
				ch.counters["sniff_echarges"] = cnt(ch, "sniff_echarges") + 1.0
				if int(cnt(ch, "sniff_echarges")) < mx:
					_start_recharge(ch)
				else:
					s.e_recharge = 0.0
		if int(cnt(ch, "sniff_echarges")) <= 0:
			ch.cooldowns["e"] = maxf(float(ch.cooldowns.get("e", 0.0)), float(s.e_recharge))
			ch.cd_total["e"] = maxf(float(s.e_recharge_total), 0.01)
	# Black 4's delayed gold.
	if not s.gold_due.is_empty():
		var keep := []
		for g in s.gold_due:
			if w.time >= float(g[0]):
				ch.add_gold(float(g[1]), ch.global_position)
				if Game.debug_log:
					print("[sniff] t=%.2f Black 4 pays %d gold" % [w.time, int(g[1])])
			else:
				keep.append(g)
		s.gold_due = keep
	# Assassinate's move speed fades over 3 s.
	for st in ch.statuses:
		if st.type == "buff" and str(st.get("id", "")) == "sniff_r_ms":
			var total := maxf(float(st.get("fade_total", 3.0)), 0.01)
			st.add["move_speed_bonus"] = float(st.get("fade_from", 1.0)) * clampf(float(st.time) / total, 0.0, 1.0)
			ch.stats_dirty = true
	# Bots pick when they are in base.
	if ch.is_bot and open_choices(ch) > 0 and ch.in_base_shop_range():
		var prefs = c.get("bot_colors", ["red", "black"])
		var pref := str(prefs[absi(ch.peer) % prefs.size()]) if prefs is Array and not prefs.is_empty() else "red"
		pick(ch, RED if pref == "red" else BLACK)
	if Engine.get_physics_frames() % 6 == 0:
		_refresh(ch)


static func _add_charge(ch: Champion, n: float) -> void:
	ch.counters["sniff_charge"] = cnt(ch, "sniff_charge") + n
	_st(ch).charge_t = Game.world.time
	ch.stats_dirty = true
	if Game.debug_log:
		print("[sniff] t=%.2f charge +%d -> %d" % [Game.world.time, int(n), int(cnt(ch, "sniff_charge"))])


static func _start_recharge(ch: Champion) -> void:
	var s := _st(ch)
	var ue: Dictionary = cfg(ch).get("umbris", {})
	var rc = ue.get("recharge", [30, 28, 26, 24, 22])
	var r := clampi(int(ch.ranks.get("e", 1)), 1, 5)
	var t: float = float(rc[r - 1]) if rc is Array and rc.size() >= r else 26.0
	t *= 100.0 / (100.0 + maxf(float(ch.stats.get("ability_haste", 0.0)), -50.0))
	s.e_recharge = t
	s.e_recharge_total = t


# ---------------------------------------------------------------- effects ---

## Red R: "start" charge stacks at once (only R can start them; hits add more while he has some).
static func charge_effect(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if is_instance_valid(c) and c is Champion and not c.dead:
		_add_charge(c, _num(e.get("start"), ctx, 2.0))


## "settle" (any character): if the caster stands inside a wall (e.g. at the end of a dash across terrain),
## it is moved to the nearest open ground. Put it in a dash's "on_end".
static func settle_effect(_e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var w = Game.world
	if is_instance_valid(c) and c is Unit and not c.dead and w != null and float(c.stats.get("phase_walls", 0.0)) <= 0.0 \
			and w.map.is_wall(c.global_position):
		c.global_position = w.map.nearest_open(c.global_position)


## Red W: charge for 0.8 s (he can move), then a 45 degree chain-lightning cone.
static func discharge_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion):
		return
	var aim: Vector2 = c.global_position + Vector2(ctx.get("dir", Vector2.RIGHT)) * 2000.0
	var col := Content.parse_color(e.get("color"), Color("#c8405e"))
	w.fx("ring", {"pos": c.global_position, "radius": c.radius + 40.0, "color": col})
	w.fx("particles", {"pos": c.global_position, "radius": 60.0, "color": col, "style": "sparks", "team": c.team})
	var c2: Dictionary = Effects.sub(ctx)
	w.schedule(_num(e.get("charge"), ctx, 0.8), func() -> void: _discharge_fire(e, c2, aim))


static func _discharge_fire(e: Dictionary, ctx: Dictionary, aim: Vector2) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var bonus: float = float(cfg(c).get("charge", {}).get("w_range", 10)) * cnt(c, "sniff_charge")
	var from: Vector2 = c.global_position
	var dir: Vector2 = (aim - from).normalized() if aim.distance_to(from) > 5.0 else Vector2(ctx.get("dir", Vector2.RIGHT))
	var rng := _num(e.get("range"), ctx, 1100.0) + bonus
	var half := deg_to_rad(_num(e.get("angle"), ctx, 45.0)) * 0.5
	var col := Content.parse_color(e.get("color"), Color("#c8405e"))
	w.fx("blast", {"pos": from, "radius": rng, "color": col, "angle": rad_to_deg(half * 2.0), "dir": dir, "vfx": "none", "team": c.team})
	var hit := {}
	var order := []    # [unit, from position, arrival direction]
	var first := _cone_targets(from, dir, rng, half, c.team, hit)
	for i in mini(int(_num(e.get("first"), ctx, 3.0)), first.size()):
		var u: Unit = first[i]
		hit[u.net_id] = true
		order.append([u, from, (u.global_position - from).normalized()])
	var crng := _num(e.get("chain_range"), ctx, 367.0) + bonus
	var chalf := deg_to_rad(_num(e.get("chain_angle"), ctx, 135.0)) * 0.5
	var k := 0
	while k < order.size() and k < 200:
		var u: Unit = order[k][0]
		var d: Vector2 = order[k][2]
		var next := _cone_targets(u.global_position, d, crng, chalf, c.team, hit)
		if not next.is_empty():
			var v: Unit = next[0]
			hit[v.net_id] = true
			order.append([v, u.global_position, (v.global_position - u.global_position).normalized()])
		k += 1
	if Game.debug_log:
		print("[sniff] t=%.2f Discharge strikes %d (range %.0f)" % [w.time, order.size(), rng])
	var fx := [{"type": "damage", "damage_type": "magic", "amount": e.get("damage", 100), "vfx": "streaks", "color": col},
		{"type": "stun", "duration": _num(e.get("stun"), ctx, 0.5)}]
	for entry in order:
		w.fx("beam", {"from": entry[1], "to": entry[0].global_position, "color": col, "width": 10.0, "team": c.team})
	for entry in order:
		var u: Unit = entry[0]
		if is_instance_valid(u) and not u.dead:
			Effects.run(fx, Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": entry[1], "aoe": true}))


## Enemies (minions and monsters count like champions) in a cone, closest first.
static func _cone_targets(from: Vector2, dir: Vector2, rng: float, half: float, team: int, skip: Dictionary) -> Array:
	var out := []
	for u in Game.world.query(from, rng, team, "enemies", false):
		if skip.has(u.net_id) or not u.visible_to(team):
			continue
		var to: Vector2 = u.global_position - from
		if to.length() > 1.0 and absf(dir.angle_to(to)) > half:
			continue
		out.append(u)
	out.sort_custom(func(a, b): return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	return out


## Black W: a 325 circle that grows 0.8 s (damage over time, silence after 0.25 s), then pops and stuns.
static func bane_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion):
		return
	var center: Vector2 = ctx.get("pos", c.global_position)
	var radius := _num(e.get("radius"), ctx, 325.0)
	var grow := _num(e.get("grow"), ctx, 0.8)
	var col := Content.parse_color(e.get("color"), Color("#4a5490"))
	# Always visible to enemies (also while Sniff is invisible or in fog).
	w.fx("telegraph", {"pos": center, "radius": radius, "color": col, "dur": grow, "team": c.team, "always": true})
	var ticks := maxi(int(_num(e.get("ticks"), ctx, 8.0)), 1)
	var per := _num(e.get("grow_damage"), ctx, 20.0) / ticks
	var sil_after := _num(e.get("silence_after"), ctx, 0.25)
	var c2: Dictionary = Effects.sub(ctx)
	w.schedule(sil_after, func() -> void: _bane_silence(c2, center, radius, grow - sil_after))
	for i in ticks:
		var t := grow * (i + 1) / ticks
		w.schedule(t, func() -> void: _bane_tick(c2, center, radius, per, grow - t, t >= sil_after))
	var pop := [{"type": "damage", "damage_type": "magic", "amount": e.get("damage", 100), "vfx": "smoke", "color": col},
		{"type": "stun", "duration": _num(e.get("stun"), ctx, 0.75)}]
	w.schedule(grow + 0.001, func() -> void:
		w.fx("blast", {"pos": center, "radius": radius, "color": col, "angle": 360.0, "dir": Vector2.RIGHT, "vfx": "smoke", "team": c2.team, "always": true})
		for u in w.query(center, radius, int(c2.team), "enemies", false):
			Effects.run(pop, Effects.sub(c2, {"target": u, "pos": center, "origin": center, "aoe": true})))


static func _bane_silence(ctx: Dictionary, center: Vector2, radius: float, left: float) -> void:
	for u in Game.world.query(center, radius, int(ctx.team), "enemies", false):
		Effects.run([{"type": "silence", "duration": left + 0.02, "ignore_tenacity": true}], Effects.sub(ctx, {"target": u, "pos": center, "origin": center, "aoe": true}))


static func _bane_tick(ctx: Dictionary, center: Vector2, radius: float, dmg: float, left: float, silence: bool) -> void:
	var c = ctx.get("caster")
	if not is_instance_valid(c):
		return
	for u in Game.world.query(center, radius, int(ctx.team), "enemies", false):
		var list := [{"type": "damage", "damage_type": "magic", "amount": dmg, "vfx": "none"}]
		if silence and left > 0.0:
			list.append({"type": "silence", "duration": left + 0.02, "ignore_tenacity": true})
		Effects.run(list, Effects.sub(ctx, {"target": u, "pos": center, "origin": center, "aoe": true}))


## Red E: up to 3 short dashes, each followed by a strike; after the third hit one last short dash.
static func pmv_effect(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var aim: Vector2 = ctx.get("pos", c.global_position + Vector2(ctx.get("dir", Vector2.RIGHT)) * 250.0)
	# The dashes go toward the cursor: the point he aimed at when casting.
	var far_aim: Vector2 = c.global_position + Vector2(ctx.get("dir", Vector2.RIGHT)) * maxf(c.global_position.distance_to(aim), 600.0)
	_pmv_dash(e, Effects.sub(ctx), far_aim, 0, false)


static func _pmv_dash(e: Dictionary, ctx: Dictionary, aim: Vector2, strikes: int, final: bool) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var length := _num(e.get("dash"), ctx, 250.0) + float(cfg(c).get("charge", {}).get("e_range", 3)) * cnt(c, "sniff_charge")
	if final:
		length *= 0.5
	var dir: Vector2 = (aim - c.global_position).normalized() if aim.distance_to(c.global_position) > 10.0 else Vector2(ctx.get("dir", Vector2.RIGHT))
	ctx.dir = dir
	var speed := _num(e.get("speed"), ctx, 1800.0)
	c.start_dash(dir, length, speed, {}, ctx)
	c.trigger("dash", c, c.global_position + dir * length)
	if final:
		return
	w.schedule(length / speed + 0.02, func() -> void: _pmv_strike(e, ctx, aim, strikes))


static func _pmv_strike(e: Dictionary, ctx: Dictionary, aim: Vector2, strikes: int) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var dmg := _num(e.get("damage"), ctx, 50.0)
	var t := _pmv_target(c, _num(e.get("strike_range"), ctx, 350.0), dmg)
	if t == null:
		if Game.debug_log:
			print("[sniff] t=%.2f Pierce Mind Veil: no target, chain ends after %d strike(s)" % [w.time, strikes])
		return
	var col := Content.parse_color(e.get("color"), Color("#c8405e"))
	w.fx("line", {"from": c.global_position, "to": t.global_position, "color": col, "width": 8.0, "team": c.team})
	var sc: Dictionary = Effects.sub(ctx, {"target": t, "pos": t.global_position, "origin": c.global_position})
	Effects.run([{"type": "damage", "damage_type": "physical", "amount": dmg, "onhit": true, "vfx": "slash2_c2", "color": col}], sc)
	# The strike applies on-hit effects (the attack's own and items'), without crits.
	if is_instance_valid(t) and not t.dead:
		var ah = c.attack_def.get("on_hit", [])
		if ah is Array and not ah.is_empty():
			var oc: Dictionary = c.attack_ctx(t)
			oc.onhit = true
			Effects.run(ah, oc)
		c.trigger("attack", t, null, {"crit_hit": false, "onhit": true})
	strikes += 1
	if Game.debug_log:
		print("[sniff] t=%.2f Pierce Mind Veil strike %d on %s" % [w.time, strikes, t.display_name])
	var total := int(_num(e.get("strikes"), ctx, 3.0))
	if strikes < total:
		w.schedule(_num(e.get("gap"), ctx, 0.05), func() -> void: _pmv_dash(e, ctx, aim, strikes, false))
	else:
		w.schedule(_num(e.get("final_delay"), ctx, 0.4), func() -> void: _pmv_dash(e, ctx, aim, strikes, true))


## Who the strike hits: a champion it kills, the closest champion, anything it kills, the closest anything.
static func _pmv_target(c: Champion, rng: float, dmg: float) -> Unit:
	var cands := []
	for u in Game.world.query(c.global_position, rng + 120.0, c.team, "enemies", false):
		if u.visible_to(c.team) and c.global_position.distance_to(u.global_position) <= rng + u.radius:
			cands.append(u)
	if cands.is_empty():
		return null
	var kills := func(u: Unit) -> bool: return dmg * u._mitigation(u.stats.armor, c, true) >= u.hp + u.shield
	var near := func(list: Array) -> Unit:
		var best: Unit = null
		var bd := INF
		for u in list:
			var d: float = c.global_position.distance_to(u.global_position)
			if d < bd:
				bd = d
				best = u
		return best
	var champs := cands.filter(func(u): return u.is_champion)
	var ck := champs.filter(func(u): return kills.call(u))
	if not ck.is_empty():
		return near.call(ck)
	if not champs.is_empty():
		return near.call(champs)
	var ok := cands.filter(func(u): return kills.call(u))
	if not ok.is_empty():
		return near.call(ok)
	return near.call(cands)


## Black E: blink (3 charges), damage where he lands.
static func umbris_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var mx := int(cfg(c).get("umbris", {}).get("charges", 3))
	var n := int(cnt(c, "sniff_echarges"))
	if n <= 0:
		return
	c.counters["sniff_echarges"] = float(n - 1)
	if n >= mx:
		_start_recharge(c)
	var hidden: bool = c.has_status("stealth")
	var col := Content.parse_color(e.get("color"), Color("#4a5490"))
	var to: Vector2 = w.map.nearest_open(ctx.get("pos", c.global_position))
	var blink := {"from": c.global_position, "to": to, "color": col, "team": c.team}
	if hidden:
		blink["only_team"] = c.team   # enemies see no visuals of E while he is invisible
	w.fx("blink", blink)
	c.teleport(to)
	c.trigger("dash", c, to)
	var area := {"type": "area", "at": "self", "radius": _num(e.get("radius"), ctx, 270.0), "color": col, "show": not hidden,
		"effects": [{"type": "damage", "damage_type": "magic", "amount": e.get("damage", 60), "vfx": "none" if hidden else "smoke"}]}
	if hidden:
		w.fx("blast", {"pos": to, "radius": area.radius, "color": col, "angle": 360.0, "dir": Vector2.RIGHT, "vfx": "smoke", "team": c.team, "only_team": c.team})
	Effects.run([area], Effects.sub(ctx, {"pos": to, "origin": to}))
	if Game.debug_log:
		print("[sniff] t=%.2f Umbris blink, charges left %d" % [w.time, int(cnt(c, "sniff_echarges"))])


## Black R damage on the chosen target, before armor/MR: [physical, magic].
static func assassinate_damage(c: Champion, t: Unit, e: Dictionary, ctx: Dictionary, hp_override := -1.0) -> Array:
	var r := clampi(int(ctx.get("rank", 1)), 1, 3)
	var phys := _num(e.get("physical"), ctx, 150.0)
	var mag := _num(e.get("magic"), ctx, 0.0)
	var mb = e.get("missing_bonus", [0.25, 0.5, 0.75])
	var maxb: float = float(mb[r - 1]) if mb is Array and mb.size() >= r else 0.5
	var full := float(e.get("full_at", 0.33))
	var hp: float = t.hp if hp_override < 0.0 else hp_override
	var missing := 1.0 - clampf(hp / maxf(t.stats.max_hp, 1.0), 0.0, 1.0)
	var f := 1.0 + maxb * clampf(missing / maxf(1.0 - full, 0.01), 0.0, 1.0)
	phys *= f
	mag *= f
	if t is Monster:
		var cap := float(e.get("monster_cap", 500))
		if phys + mag > cap:
			var k := cap / (phys + mag)
			phys *= k
			mag *= k
	return [phys, mag]


## Black R: jump onto one enemy (any unit), damage around and on it, then invisible with fading speed.
static func assassinate_effect(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if not (is_instance_valid(c) and c is Champion) or c.dead or not (is_instance_valid(t) and t is Unit) or t == c:
		return
	var to: Vector2 = t.global_position - c.global_position
	var length := maxf(to.length() - t.radius - c.radius, 0.0)
	var speed := _num(e.get("speed"), ctx, 3000.0)
	c.start_dash(to.normalized(), length, speed, {"phase_terrain": true}, Effects.sub(ctx))
	c.trigger("dash", c, c.global_position + to.normalized() * length)
	var c2: Dictionary = Effects.sub(ctx)
	w.schedule(length / speed + 0.02, func() -> void: _assassinate_land(e, c2, t))


static func _assassinate_land(e: Dictionary, ctx: Dictionary, t) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var col := Content.parse_color(e.get("color"), Color("#4a5490"))
	var at: Vector2 = c.global_position
	var lc: Dictionary = Effects.sub(ctx, {"pos": at, "origin": at})
	if is_instance_valid(t) and t is Unit and not t.dead:
		var dm := assassinate_damage(c, t, e, lc)
		var tc: Dictionary = Effects.sub(lc, {"target": t, "pos": t.global_position})
		Effects.run([{"type": "damage", "damage_type": "physical", "amount": dm[0], "vfx": "slash2_c3", "color": col},
			{"type": "damage", "damage_type": "magic", "amount": dm[1], "vfx": "none"}], tc)
		if Game.debug_log:
			print("[sniff] t=%.2f Assassinate on %s: %.1f physical + %.1f magic before resists" % [w.time, t.display_name, dm[0], dm[1]])
	Effects.run([{"type": "area", "at": "self", "radius": _num(e.get("radius"), lc, 450.0), "color": col, "vfx": "smoke",
		"effects": [{"type": "damage", "damage_type": "magic", "amount": e.get("area_damage", 100)}]}], lc)
	if c.dead:
		return
	var r := clampi(int(ctx.get("rank", 1)), 1, 3)
	var sd = e.get("stealth", [3, 5, 7])
	var dur: float = float(sd[r - 1]) if sd is Array and sd.size() >= r else 5.0
	c.add_status({"type": "stealth", "time": dur, "id": "sniff_stealth"}, c, "%d:sniff_stealth" % c.net_id)
	var ms := _num(e.get("ms"), ctx, 1.0)
	var fade := _num(e.get("ms_fade"), ctx, 3.0)
	c.add_status({"type": "buff", "time": fade, "id": "sniff_r_ms", "add": {"move_speed_bonus": ms}, "mult": {}, "hidden": true,
		"fade_from": ms, "fade_total": fade}, c, "%d:sniff_r_ms" % c.net_id)
	if Game.debug_log:
		print("[sniff] t=%.2f %s is invisible for %.1fs" % [w.time, c.display_name, dur])


# --------------------------------------------------------------------- UI ---

## The kill line on enemy health bars (only Sniff sees it): the HP at which Assassinate kills.
static func bar_mark(ch: Champion, u: Unit) -> float:
	if color_of(ch) != BLACK or int(ch.ranks.get("r", 0)) <= 0 or u.team == ch.team or u.is_structure or u.is_ward or u.dead:
		return 0.0
	var ab = ch.base_ability("r")
	if ab == null or ab.effects.is_empty():
		return 0.0
	var e: Dictionary = ab.effects[0]
	var ctx := {"caster": ch, "target": u, "rank": int(ch.ranks.get("r", 1))}
	var mp: float = u._mitigation(u.stats.armor, ch, true)
	var mm: float = u._mitigation(u.stats.magic_resist, ch, false)
	var area := _num(e.get("area_damage"), ctx, 100.0)
	var lo := 0.0
	var hi: float = u.stats.max_hp
	for i in 18:
		var mid := (lo + hi) * 0.5
		var dm := assassinate_damage(ch, u, e, ctx, mid)
		if (float(dm[0]) * mp + (float(dm[1]) + area) * mm) >= mid:
			lo = mid
		else:
			hi = mid
	return lo


static func _choice_line(ch: Champion, i: int) -> String:
	var p := choice(ch, i + 1)
	var red: String = CHOICES[i][0]
	var black: String = CHOICES[i][1]
	if p == RED:
		return "%d. >> RED: %s <<   (black: %s)" % [i + 1, red, black]
	if p == BLACK:
		return "%d. (red: %s)   >> BLACK: %s <<" % [i + 1, red, black]
	return "%d. Red: %s  |  Black: %s" % [i + 1, red, black]


static func tip_extra(ch: Champion, slot: String, _expanded: bool) -> String:
	var lines := PackedStringArray()
	match slot:
		"p":
			var col: String = ["none yet", "RED", "BLACK"][clampi(color_of(ch), 0, 2)]
			lines.append("Stacks %d/9, choices made %d, color: %s%s" % [int(cnt(ch, "sniff_stacks")), int(cnt(ch, "sniff_picks")), col,
				"  (%d to choose in base)" % open_choices(ch) if open_choices(ch) > 0 else ""])
			for i in 9:
				lines.append(_choice_line(ch, i))
			if color_of(ch) == RED and cnt(ch, "sniff_charge") > 0.0:
				lines.append("Charge stacks: %d" % int(cnt(ch, "sniff_charge")))
		"r":
			if color_of(ch) == RED:
				lines.append("Charge stacks now: %d" % int(cnt(ch, "sniff_charge")))
		"e":
			if color_of(ch) == BLACK:
				lines.append("Charges: %d / %d" % [int(cnt(ch, "sniff_echarges")), int(cfg(ch).get("umbris", {}).get("charges", 3))])
	return "\n".join(lines)


## Scoreboard (Tab), for every player: all nine choices, the picked side highlighted.
static func scoreboard_rows(ch: Champion) -> Array:
	if cfg(ch).is_empty():
		return []
	var red := _col(ch, "red").lightened(0.15)
	var black := Color(0.62, 0.68, 1.0)
	var grey := Color(0.45, 0.45, 0.5)
	var open := Color(0.85, 0.85, 0.9)
	var col_name: String = ["no color yet", "Red", "Black"][clampi(color_of(ch), 0, 2)]
	var rows := [{"text": "Sniff: %d/9 stacks, %s" % [int(cnt(ch, "sniff_stacks")), col_name], "color": Color(0.75, 0.8, 1.0)}]
	for r in 3:
		var parts := []
		for k in 3:
			var i := r * 3 + k
			var p := choice(ch, i + 1)
			parts.append({"text": "%d " % (i + 1), "color": open})
			parts.append({"text": SHORT[i][0], "color": red if p == RED else (grey if p == BLACK else open)})
			parts.append({"text": " / ", "color": grey})
			parts.append({"text": SHORT[i][1], "color": black if p == BLACK else (grey if p == RED else open)})
			parts.append({"text": "     ", "color": grey})
		rows.append({"parts": parts, "color": open})
	return rows


## Host: badges, choice buttons and counters for the HUD, sent to clients when they change.
static func _refresh(ch: Champion) -> void:
	var w = Game.world
	if w == null:
		return
	var badges := {"p": str(int(cnt(ch, "sniff_stacks")))}
	if color_of(ch) == RED and cnt(ch, "sniff_charge") > 0.0:
		badges["r"] = str(int(cnt(ch, "sniff_charge")))
	if color_of(ch) == BLACK:
		badges["e"] = str(int(cnt(ch, "sniff_echarges")))
	ch.slot_badges = badges
	var buttons := []
	var n := int(cnt(ch, "sniff_picks")) + 1
	if open_choices(ch) > 0 and n <= 9:
		var here := ch.in_base_shop_range()
		var tip := "" if here else "Go to your base to choose"
		buttons.append({"text": "Choice %d%s:" % [n, "" if here else " (in base)"], "color": Color(0.8, 0.85, 1.0)})
		buttons.append({"text": "Red: " + CHOICES[n - 1][0], "color": _col(ch, "red").lightened(0.25), "cmd": "sniff_pick", "args": ["red"], "enabled": here, "tip": tip})
		buttons.append({"text": "Black: " + CHOICES[n - 1][1], "color": Color(0.65, 0.7, 1.0), "cmd": "sniff_pick", "args": ["black"], "enabled": here, "tip": tip})
	ch.choice_buttons = buttons
	var counters := {}
	for k in ch.counters:
		if str(k).begins_with("sniff_"):
			counters[k] = ch.counters[k]
	var d := {"v": ch.net_id, "b": badges, "c": counters, "btn": buttons, "col": ch.color}
	var key := str(d)
	if _sent.get(ch.net_id, "") != key:
		_sent[ch.net_id] = key
		w.fx("sniff_state", d)


## Host and clients: the "sniff_state" fx event.
static func apply_state_fx(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var u = w.entities.get(int(d.get("v", 0)))
	if not (u is Champion) or not u.puppet:
		return
	var ch: Champion = u
	ch.slot_badges = d.get("b", {})
	ch.choice_buttons = d.get("btn", [])
	if d.get("col") is Color:
		ch.color = d.col
	var c = d.get("c", {})
	if c is Dictionary:
		for k in c:
			ch.counters[k] = float(c[k])
