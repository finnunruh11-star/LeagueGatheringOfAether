class_name Treeline
extends RefCounted
## Final Treeline objectives. Unpublished collision/combat distances are reconstructed;
## the verified historical rewards, schedules and stat bonuses are not modern Arena rules.

const MAP_ID := "twisted_treeline"
const ALTAR_RADIUS := 250.0
const ALTAR_VISION := 600.0
const MINION_AURA := 1000.0
const WRATH := "crest_of_crushing_wrath"
const SWEEPER := {"name": "Arcane Sweeper", "slot": "trinket", "targeting": "point",
	"range": 800.0, "cast_time": 0.0, "description": "Reveal a 375-radius area for 5 seconds. Enemy champions and traps passing through remain revealed for 3 seconds. 90-second cooldown."}
const XP := [300.0, 400.0, 600.0, 575.0, 650.0, 725.0, 800.0, 875.0, 950.0,
	1025.0, 1115.0, 1205.0, 1305.0, 1530.0, 1880.0, 2355.0, 2955.0]
const SMITE_DAMAGE := [390, 410, 430, 450, 480, 510, 540, 570, 600, 640, 680, 720, 760, 800, 850, 900, 950, 1000]
const MINION_BONUSES := {
	"melee": [15.0, 0.2, 75.0, 20.0], "ranged": [20.0, 0.1, 100.0, 10.0],
	"siege": [50.0, 0.1, 750.0, 30.0], "super": [10.0, 0.1, 0.0, 10.0]}

var world: World
var altars: Array[Dictionary] = []
var relic_pos := Vector2(6000, 4200)
var relic_ready := 150.0
var sweeps: Array[Dictionary] = []
var coins: Array[Dictionary] = []
var ghosts: Array[Dictionary] = []
var feared := {}
var _sync_t := 0.0
var _aura_t := 0.0
var _unlocked := false
var art: DrawNode


func _init(w: World) -> void:
	world = w
	for pos in [Vector2(3850, 4250), Vector2(8150, 4250)]:
		altars.append({"pos": pos, "owner": -1, "sealed": 150.0, "capturing": -1, "progress": 0.0, "rate": 1, "contested": false})
	art = DrawNode.new()
	art.z_index = -3
	art.draw_func = draw
	world.add_child(art)


func owned(team: int) -> int:
	var count := 0
	for a in altars:
		if int(a.owner) == team:
			count += 1
	return count


func tick(delta: float) -> void:
	art.queue_redraw()
	if not _unlocked and world.time >= 150.0:
		_unlocked = true
		world.fx("announce", {"text": "The altars have unlocked", "color": Color("b4cddd")})
	for i in altars.size():
		_tick_altar(i, delta)
	_tick_relic()
	_tick_sweeps()
	_tick_coins()
	_tick_ghosts(delta)
	_aura_t -= delta
	if _aura_t <= 0.0:
		_aura_t = 0.25
		_minions()
	_sync_t += delta
	if _sync_t >= 0.25:
		_sync_t = 0.0
		world.sync_jungle()


func _tick_altar(index: int, delta: float) -> void:
	var a: Dictionary = altars[index]
	if world.time < float(a.sealed):
		if int(a.owner) >= 0:
			world.fog.add_sight(int(a.owner), a.pos, ALTAR_VISION, 0.4)
		return
	var on_pad := [0, 0]
	for ch: Champion in world.champions.values():
		if not ch.dead and ch.team in [0, 1] and ch.global_position.distance_to(a.pos) <= ALTAR_RADIUS:
			on_pad[ch.team] += 1
	a.contested = on_pad[0] > 0 and on_pad[1] > 0
	if bool(a.contested):
		return
	var team := 0 if on_pad[0] > 0 else (1 if on_pad[1] > 0 else -1)
	if team < 0 or team == int(a.owner):
		a.progress = maxf(float(a.progress) - delta * int(a.rate), 0.0)
		if float(a.progress) <= 0.0:
			a.capturing = -1
		return
	if int(a.capturing) != team and float(a.progress) > 0.0:
		a.progress = maxf(float(a.progress) - delta * on_pad[team], 0.0)
		return
	a.capturing = team
	a.rate = on_pad[team]
	a.progress = float(a.progress) + delta * on_pad[team]
	if float(a.progress) >= 9.0:
		capture(index, team)


func capture(index: int, team: int) -> void:
	var a: Dictionary = altars[index]
	a.owner = team
	a.sealed = world.time + 90.0
	a.capturing = -1
	a.progress = 0.0
	for ch: Champion in world.champions.values():
		if ch.team != team:
			continue
		ch.add_gold(80.0, null, "objective")
		ch.stats_dirty = true
		if ch.rune_state != null:
			ch.rune_state.unique["altar_%d" % index] = true
	for ch: Champion in world.champions.values():
		ch.stats_dirty = true
	world.fx("announce", {"text": "%s captured the %s altar" % [Game.TEAM_NAMES[team], "west" if index == 0 else "east"],
		"color": Game.TEAM_COLORS[team]})
	world.fx("ring", {"pos": a.pos, "radius": ALTAR_RADIUS, "color": Game.TEAM_COLORS[team]})
	world.sync_jungle()


func _tick_relic() -> void:
	if world.time < relic_ready:
		return
	for ch: Champion in world.champions.values():
		if ch.dead or ch.global_position.distance_to(relic_pos) > 85.0:
			continue
		pickup_relic(ch)
		break


func pickup_relic(ch: Champion) -> void:
	ch.heal(lerpf(94.0, 315.0, clampf((ch.level - 1.0) / 17.0, 0.0, 1.0)), ch)
	ch.restore_mana(lerpf(90.0, 328.0, clampf((ch.level - 1.0) / 17.0, 0.0, 1.0)))
	ch.add_status({"type": "buff", "id": "ghost_relic", "name": "Ghost Relic", "description": "Restored health and resources. 20% movement speed, decaying over 5 seconds.",
		"add": {}, "mult": {}, "time": 5.0}, ch, "ghost_relic")
	ch.stats_dirty = true
	relic_ready = world.time + 90.0
	world.fx("ring", {"pos": relic_pos, "radius": 150.0, "color": Color("79e4d8")})
	world.sync_jungle()


func extra_stats(ch: Champion, st: Dictionary, _mult: Dictionary) -> void:
	if owned(ch.team) > 0:
		st.move_speed_bonus = float(st.get("move_speed_bonus", 0.0)) + 0.1
	var relic := ch.find_status("ghost_relic")
	if not relic.is_empty():
		st.move_speed_bonus = float(st.get("move_speed_bonus", 0.0)) + 0.2 * clampf(float(relic.time) / 5.0, 0.0, 1.0)
	var remaining := float(ch.jungle_buff_times()[4])
	if remaining > 0.0:
		st.ghost = 1.0
	if ch.rune_state != null and ch.rune_state.has(8135):
		st.omnivamp = float(st.get("omnivamp", 0.0)) + 0.015 + 0.025 * mini(ch.rune_state.unique.size(), 5)


func final_stats(ch: Champion, st: Dictionary) -> void:
	var cdr := float(st.get("cooldown_reduction", 0.0))
	var haste := maxf(float(st.get("ability_haste", 0.0)), 0.0)
	cdr += haste / (100.0 + haste)
	var cap := 0.45 if ch.rune_state != null and ch.rune_state.has(8347) else 0.4
	cdr = clampf(cdr, 0.0, cap)
	st.ability_haste = 100.0 * cdr / (1.0 - cdr)


func summoner(ch: Champion, spell: Dictionary) -> Dictionary:
	if spell.id != "smite":
		return spell
	var out := spell.duplicate(true)
	out.active.cooldown = 90.0
	out.description = "Smite: %d true damage to monsters. Two charges, 90-second recharge and 15-second shared lockout." % SMITE_DAMAGE[clampi(ch.level - 1, 0, 17)]
	var jungle := TreelineItems._jungle(ch)
	var blue := jungle == "stalkers_blade" or jungle.ends_with("_stalker")
	var red := jungle == "skirmishers_sabre" or jungle.ends_with("_skirmisher")
	out.active.requires = "t_monster or t_minion or t_champion" if blue or red else "t_monster or t_minion"
	out.active.effects = [{"type": "damage", "damage_type": "true", "amount": "20+8*level if t_champion else %d" % SMITE_DAMAGE[clampi(ch.level - 1, 0, 17)]}]
	if red:
		out.active.effects = [{"type": "damage", "damage_type": "true", "amount": SMITE_DAMAGE[clampi(ch.level - 1, 0, 17)], "if": "not t_champion"},
			{"type": "mark", "id": "challenging_smite", "duration": 4.0, "if": "t_champion"}]
	if blue:
		out.active.effects.append({"type": "slow", "amount": 0.2, "duration": 2.0, "if": "t_champion"})
		out.active.effects.append({"type": "buff", "target": "self", "duration": 2.0, "add": {"move_speed_bonus": 0.2}, "if": "t_champion"})
	out.active.effects.append({"type": "heal", "target": "self", "amount": "70+max_hp*0.1", "if": "t_monster"})
	return out


func tick_smite(ch: Champion) -> void:
	var slot := ch.summoners.find("smite")
	if slot < 0:
		return
	var state := ch.treeline_item_state
	if not state.has("smite_charges"):
		state.smite_charges = 1
		state.smite_next = 90.0
	if world.time >= float(state.get("smite_next", 90.0)):
		state.smite_charges = mini(int(state.smite_charges) + 1, 2)
		state.smite_next = INF if int(state.smite_charges) == 2 else world.time + 90.0
	if int(state.smite_charges) > 0 and world.time >= float(state.get("smite_lock", 0.0)):
		ch.sum_cd[slot] = 0.0


func smite_used(ch: Champion) -> void:
	var state := ch.treeline_item_state
	if int(state.get("smite_charges", 1)) == 2:
		state.smite_next = world.time + 90.0
	state.smite_charges = maxi(int(state.get("smite_charges", 1)) - 1, 0)
	state.smite_lock = world.time + 15.0
	var slot := ch.summoners.find("smite")
	ch.sum_cd[slot] = 15.0 if int(state.smite_charges) > 0 else maxf(float(state.get("smite_next", 90.0)) - world.time, 15.0)
	ch.sum_cd_total[slot] = ch.sum_cd[slot]


func on_kill(ch: Champion, victim: Unit) -> void:
	if (victim is Minion or victim is Monster) and owned(ch.team) == 2:
		ch.heal(ch.stats.max_hp * 0.01, ch)


func vilemaw_killed(team: int) -> void:
	for ch: Champion in world.champions.values():
		if ch.team == team and not ch.dead:
			ch.add_status({"type": "buff", "id": WRATH, "add": {"ghost": 1.0}, "mult": {}, "time": 180.0,
				"name": "Crest of Crushing Wrath", "description": "Ghosted. Nearby allied minions gain combat stats and frighten enemy minions. Lost on death."}, ch, WRATH)
	world.fx("announce", {"text": "%s has slain Vilemaw!" % Game.TEAM_NAMES[team], "color": Game.TEAM_COLORS[team]})


func _minions() -> void:
	var bearers := [[], []]
	for ch: Champion in world.champions.values():
		if not ch.dead and ch.team in [0, 1] and not ch.find_status(WRATH).is_empty():
			bearers[ch.team].append(ch)
	for u: Unit in world.units:
		if not u is Minion or u.dead or not u.team in [0, 1]:
			continue
		for ch: Champion in bearers[u.team]:
			if ch.global_position.distance_to(u.global_position) > MINION_AURA:
				continue
			var b: Array = MINION_BONUSES[u.minion_type]
			u.add_status({"type": "buff", "id": "vilemaw_minion", "name": "Vilemaw's Minion", "description": "Empowered by nearby Crest of Crushing Wrath.",
				"add": {"attack_damage": b[0], "attack_speed": u.base_stats.attack_speed * b[1], "attack_range": b[2],
					"armor": b[3], "magic_resist": b[3]}, "mult": {}, "time": 0.6}, ch, "vilemaw_minion")
			for enemy: Unit in world.query(u.global_position, 300.0, u.team):
				if enemy is Minion and not feared.has(enemy.net_id):
					feared[enemy.net_id] = true
					enemy.add_status({"type": "fear", "id": "vilemaw_fear", "time": 1.0}, u, "vilemaw_fear")
			break


func empowered(u: Minion) -> bool:
	for ch: Champion in world.champions.values():
		if ch.team == u.team and not ch.dead and float(ch.jungle_buff_times()[4]) > 0.0 \
				and ch.global_position.distance_to(u.global_position) <= MINION_AURA:
			return true
	return false


func sweep(ch: Champion, at: Vector2) -> void:
	sweeps.append({"pos": at, "team": ch.team, "until": world.time + 5.0})
	world.fog.add_sight(ch.team, at, 375.0, 5.0)
	world.fx("sight", {"pos": at, "radius": 375.0, "dur": 5.0, "team": ch.team, "only_team": ch.team})
	world.fx("telegraph", {"pos": at, "radius": 375.0, "dur": 5.0, "color": Color("86c9e6"), "team": ch.team, "only_team": ch.team, "cosmetic": true})
	world.sync_jungle()


func _tick_sweeps() -> void:
	sweeps = sweeps.filter(func(s): return world.time < float(s.until))
	for s in sweeps:
		for u: Unit in world.units:
			if not u.dead and u.team != int(s.team) and (u.is_champion or u.is_ward) and u.global_position.distance_to(s.pos) <= 375.0:
				u.add_status({"type": "reveal", "time": 3.0, "team": int(s.team)}, null, "arcane_sweeper_%d" % int(s.team))


func on_death(victim: Unit, killer) -> void:
	if not is_instance_valid(killer) or not killer is Unit:
		return
	for ch: Champion in world.champions.values():
		var support := TreelineItems._support(ch)
		if ch.dead or support.get("line") != "coin" or victim.team == ch.team or killer.team != ch.team:
			continue
		if victim is Minion:
			if killer == ch or ch.global_position.distance_to(victim.global_position) > 1100.0 or TreelineItems._partner(ch) == null:
				continue
			if victim.minion_type != "siege" and randf() >= 0.5:
				continue
			coins.append({"pos": victim.global_position, "peer": ch.peer, "mana": randf() < 0.25 and ch.mana < ch.stats.max_mana,
				"gold": 28.0 if int(support.tier) == 0 else 50.0, "until": world.time + 60.0})
		elif victim is Champion and bool(ch.treeline_item_state.get("quest_done", false)) \
				and (killer == ch or world.time - float(victim.damagers.get(ch.net_id, -100.0)) <= 10.0):
			var amount := 28.0 if int(support.tier) == 0 else 50.0
			ch.add_gold(amount, null, "item")
			ch.restore_mana(maxf((ch.stats.max_mana - ch.mana) * 0.06, 10.0))
			TreelineItems.quest_gold(ch, amount)


func _tick_coins() -> void:
	for i in range(coins.size() - 1, -1, -1):
		var coin: Dictionary = coins[i]
		var ch = world.champions.get(int(coin.peer))
		if world.time >= float(coin.until):
			coins.remove_at(i)
		elif ch is Champion and not ch.dead and ch.global_position.distance_to(coin.pos) <= 100.0:
			if bool(coin.mana):
				ch.restore_mana(maxf((ch.stats.max_mana - ch.mana) * 0.06, 10.0))
			else:
				ch.add_gold(float(coin.gold), coin.pos, "item")
				TreelineItems.quest_gold(ch, float(coin.gold))
			coins.remove_at(i)


func hunting_ghosts(ch: Champion) -> void:
	var candidates: Array[Champion] = []
	for enemy: Champion in world.champions.values():
		if enemy.team != ch.team and not enemy.dead and enemy.global_position.distance_to(ch.global_position) <= 4500.0:
			candidates.append(enemy)
	candidates.sort_custom(func(a, b): return a.global_position.distance_squared_to(ch.global_position) < b.global_position.distance_squared_to(ch.global_position))
	for i in mini(candidates.size(), 2):
		ghosts.append({"pos": ch.global_position, "origin": ch.global_position, "target": candidates[i].net_id,
			"peer": ch.peer, "team": ch.team, "until": world.time + 6.0})


func _tick_ghosts(delta: float) -> void:
	for i in range(ghosts.size() - 1, -1, -1):
		var ghost: Dictionary = ghosts[i]
		var enemy = world.entities.get(int(ghost.target))
		var owner = world.champions.get(int(ghost.peer))
		if not enemy is Champion or enemy.dead or world.time >= float(ghost.until):
			ghosts.remove_at(i)
			continue
		var offset: Vector2 = enemy.global_position - Vector2(ghost.pos)
		ghost.pos = Vector2(ghost.pos) + offset.limit_length(750.0 * delta)
		if offset.length() <= enemy.radius + 750.0 * delta:
			var duration := 2.0 + 3.0 * clampf(Vector2(ghost.origin).distance_to(enemy.global_position) / 2500.0, 0.0, 1.0)
			enemy.add_status({"type": "reveal", "time": duration, "team": int(ghost.team)}, owner, "hunting_ghost_reveal")
			enemy.add_status({"type": "slow", "amount": 0.4, "time": duration}, owner, "hunting_ghost")
			ghosts.remove_at(i)


func state() -> Dictionary:
	return {"altars": altars.duplicate(true), "relic": relic_ready, "sweeps": sweeps.duplicate(true),
		"coins": coins.duplicate(true), "ghosts": ghosts.duplicate(true)}


func apply_state(s: Dictionary) -> void:
	art.queue_redraw()
	for i in mini(altars.size(), s.get("altars", []).size()):
		altars[i] = s.altars[i].duplicate(true)
	relic_ready = float(s.get("relic", relic_ready))
	sweeps.assign(s.get("sweeps", []))
	coins.assign(s.get("coins", []))
	ghosts.assign(s.get("ghosts", []))
	for a in altars:
		if int(a.owner) >= 0 and world.time < float(a.sealed):
			world.fog.add_sight(int(a.owner), a.pos, ALTAR_VISION, 0.4)


func objective_statuses(ch: Champion) -> Array:
	var out := []
	var count := owned(ch.team)
	if count > 0:
		out.append({"id": "treeline_altars", "icon": "star", "name": "%d Altar%s" % [count, "s" if count > 1 else ""],
			"description": "10% bonus movement speed." + (" Restore 1% maximum health on minion and monster kills." if count == 2 else ""),
			"stacks": count, "remaining": -1.0})
	var remaining := float(ch.jungle_buff_times()[4])
	if remaining > 0.0:
		out.append({"id": WRATH, "icon": "skull", "name": "Crest of Crushing Wrath",
			"description": "Ghosted. Nearby allied minions gain damage, attack speed, range and resists, and fear enemy minions. Lost on death.",
			"stacks": 1, "remaining": remaining})
	return out


func draw(canvas: CanvasItem) -> void:
	for a in altars:
		var p: Vector2 = a.pos
		var col: Color = Game.TEAM_COLORS[int(a.owner)] if int(a.owner) >= 0 else Color("91abb8")
		canvas.draw_circle(p + Vector2(0, 35), 280.0, Color(0, 0, 0, 0.35))
		canvas.draw_circle(p, 260.0, Color("25353f"))
		canvas.draw_arc(p, 250.0, 0, TAU, 64, Color("75838b"), 18.0, true)
		canvas.draw_arc(p, 218.0, 0, TAU, 64, Color(col, 0.65), 5.0, true)
		for i in 8:
			var dir := Vector2.from_angle(i * TAU / 8.0)
			canvas.draw_line(p + dir * 190, p + dir * 232, col, 7.0, true)
			canvas.draw_circle(p + dir * 266, 16.0, Color("566875"))
		var diamond := PackedVector2Array([p + Vector2(0, -88), p + Vector2(75, 0), p + Vector2(0, 88), p + Vector2(-75, 0), p + Vector2(0, -88)])
		canvas.draw_polyline(diamond, col, 14.0, true)
		canvas.draw_circle(p, 38.0, Color(col, 0.35 + 0.15 * sin(world.time * 2.0)))
		if float(a.progress) > 0.0:
			canvas.draw_arc(p, 235.0, -PI / 2, -PI / 2 + TAU * float(a.progress) / 9.0, 64,
				Game.TEAM_COLORS[maxi(int(a.capturing), 0)], 12.0, true)
		var text := "SEALED %ds" % ceili(float(a.sealed) - world.time) if world.time < float(a.sealed) else ("CONTESTED" if bool(a.contested) else "ALTAR")
		canvas.draw_string(ThemeDB.fallback_font, p + Vector2(-80, 305), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
	var active := world.time >= relic_ready
	var rc := Color("79e4d8") if active else Color("4c6067")
	canvas.draw_circle(relic_pos, 70, Color("243c43"))
	canvas.draw_arc(relic_pos, 65, 0, TAU, 32, rc, 6, true)
	if active:
		var p := relic_pos + Vector2(0, -15 + 8 * sin(world.time * 2))
		canvas.draw_circle(p, 35, Color(rc, 0.2))
		canvas.draw_polyline(PackedVector2Array([p + Vector2(-24, -18), p + Vector2(-12, -35), p + Vector2(12, -35),
			p + Vector2(25, -14), p + Vector2(16, 15), p + Vector2(3, 4), p + Vector2(-9, 19), p + Vector2(-24, -18)]), rc, 7, true)
		canvas.draw_circle(p + Vector2(-8, -12), 5, Color("d4fff7"))
		canvas.draw_circle(p + Vector2(10, -12), 5, Color("d4fff7"))
	else:
		canvas.draw_string(ThemeDB.fallback_font, relic_pos + Vector2(-40, 100), "%ds" % ceili(relic_ready - world.time), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, rc)
	for coin in coins:
		var col := Color("8dbbe2") if bool(coin.mana) else Color("e8c46c")
		canvas.draw_circle(coin.pos, 22, Color(col, 0.25))
		canvas.draw_arc(coin.pos, 15, 0, TAU, 24, col, 4, true)
		canvas.draw_line(Vector2(coin.pos) - Vector2(0, 8), Vector2(coin.pos) + Vector2(0, 8), col, 4, true)
	for ghost in ghosts:
		var p: Vector2 = ghost.pos
		canvas.draw_circle(p, 26, Color("c8e4ee"))
		canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(-24, 0), p + Vector2(-16, 40), p + Vector2(0, 18), p + Vector2(20, 42), p + Vector2(26, 0)]), Color("93c2dd"))
		canvas.draw_circle(p + Vector2(-8, -5), 5, Color("203349"))
		canvas.draw_circle(p + Vector2(8, -5), 5, Color("203349"))
