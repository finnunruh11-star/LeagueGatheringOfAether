class_name Jungle
extends RefCounted
## Jungle camps of maps with "camps" (see maps/rift.json). The host spawns and respawns them,
## shares aggro inside a camp and hands out the rewards:
## - Blue Sentinel / Red Brambleback: the killer gets Crest of Insight / Crest of Cinders (2 min,
##   taken over by whoever kills the holder).
## - Drakes: a permanent, stacking team bonus by element; the 4th drake of a team grants its
##   Dragon Soul, after which the Elder Dragon spawns instead (Aspect of the Elder: burn + execute).
## - Baron Nashor: Hand of Baron for the living team (AD/AP, 4s recall, empowered nearby minions).
## - Rift Scuttler: a speed shrine with vision for the killer's team.
## Clients only receive camp timers and the Dragon state (World._rpc_jungle) for the HUD.

const CAMPS := {
	"vilemaw": {"monsters": [["vilemaw", Vector2.ZERO]], "first": 600.0, "respawn": 360.0, "leash": 1100.0, "epic": true, "name": "Vilemaw"},
	"treeline_wolves": {"name": "Wolves", "monsters": [["giant_wolf", Vector2(0, -30)], ["lesser_wolf", Vector2(-120, 60)], ["lesser_wolf", Vector2(120, 60)]],
		"first": 65.0, "respawn": 75.0, "leash": 800.0},
	"treeline_wraiths": {"name": "Wraiths", "monsters": [["wraith", Vector2.ZERO], ["lesser_wraith", Vector2(-120, 80)], ["lesser_wraith", Vector2(120, 80)]],
		"first": 65.0, "respawn": 75.0, "leash": 800.0},
	"treeline_golems": {"name": "Golems", "monsters": [["big_golem", Vector2(-65, 0)], ["lesser_golem", Vector2(110, 60)]],
		"first": 65.0, "respawn": 75.0, "leash": 800.0},
	"blue": {"monsters": [["blue_sentinel", Vector2.ZERO]], "first": 90.0, "respawn": 300.0, "leash": 900.0},
	"red": {"monsters": [["red_brambleback", Vector2.ZERO]], "first": 90.0, "respawn": 300.0, "leash": 900.0},
	"gromp": {"monsters": [["gromp", Vector2.ZERO]], "first": 90.0, "respawn": 135.0, "leash": 800.0},
	"wolves": {"monsters": [["greater_murk_wolf", Vector2(0, -30)], ["murk_wolf", Vector2(-120, 60)], ["murk_wolf", Vector2(120, 60)]],
		"first": 90.0, "respawn": 135.0, "leash": 800.0},
	"raptors": {"monsters": [["crimson_raptor", Vector2.ZERO], ["raptor", Vector2(-130, -70)], ["raptor", Vector2(130, -70)],
		["raptor", Vector2(-160, 60)], ["raptor", Vector2(160, 60)], ["raptor", Vector2(0, 140)]], "first": 90.0, "respawn": 135.0, "leash": 800.0},
	"krugs": {"monsters": [["ancient_krug", Vector2(-40, 0)], ["krug", Vector2(100, 60)]], "first": 90.0, "respawn": 135.0, "leash": 800.0},
	"scuttle": {"monsters": [["rift_scuttler", Vector2.ZERO]], "first": 210.0, "respawn": 150.0, "leash": 100000.0},
	"dragon": {"monsters": [["dragon", Vector2.ZERO]], "first": 300.0, "respawn": 300.0, "leash": 1100.0, "epic": true},
	"baron": {"monsters": [["baron", Vector2.ZERO]], "first": 1200.0, "respawn": 360.0, "leash": 1200.0, "epic": true},
}
const DRAKES := ["infernal", "mountain", "ocean", "cloud", "hextech", "chemtech"]
const SOUL_AT := 4
const ELDER_RESPAWN := 360.0
const SHRINE_TIME := 90.0
const SHRINE_RADIUS := 500.0
const DRAKE_GOLD := 50.0
const ELDER_GOLD := 100.0
const BARON_GOLD := 300.0
const EYE_CAST_TIME := 1.0
const HERALD_SUMMON_TIME := 5.0
const DRAKE_DESCRIPTIONS := {
	"infernal": "Each stack increases attack damage and ability power by 6%.",
	"mountain": "Each stack increases armor and magic resistance by 6%.",
	"ocean": "Each stack restores 0.5% of missing health per second.",
	"cloud": "Each stack grants 3.5% bonus movement speed and 5% slow resistance.",
	"hextech": "Each stack grants 5 ability haste and 5% bonus attack speed.",
	"chemtech": "Each stack grants 6% tenacity and heal and shield power.",
}
const SOUL_DESCRIPTIONS := {
	"infernal": "Damaging an enemy causes an explosion that scales with bonus attack damage, ability power and bonus health. 3 second cooldown.",
	"mountain": "After 5 seconds without taking damage, gain a shield that scales with bonus attack damage, ability power and bonus health.",
	"ocean": "Damaging enemies restores health and mana over 4 seconds, with reduced restoration against non-champions.",
	"cloud": "Gain 10% bonus movement speed. Casting your ultimate grants another 50% for 6 seconds. 30 second cooldown.",
	"hextech": "Damaging an enemy deals bonus true damage and slows them and up to 3 nearby enemies for 2 seconds. 8 second cooldown.",
	"chemtech": "Below 50% health, deal 11% more damage and take 11% less damage.",
}
const OBJECTIVE_BUFF_DESCRIPTIONS := [
	{"id": "crest_of_insight", "name": "Crest of Insight", "description": "Grants 10 ability haste and mana regeneration."},
	{"id": "crest_of_cinders", "name": "Crest of Cinders", "description": "Grants health regeneration. Attacks against non-structures burn for true damage and slow."},
	{"id": "hand_of_baron", "name": "Hand of Baron", "description": "Grants bonus attack damage and ability power, a faster recall, and empowers nearby allied minions."},
	{"id": "aspect_of_the_elder", "name": "Aspect of the Elder", "description": "Damaging champions burns them for true damage and executes them below 20% health."},
]
const BUFFS := {
	"blue": {"type": "buff", "id": "crest_of_insight", "target": "self", "duration": 120.0,
		"add": {"ability_haste": 10.0, "mana_regen": "5 + 0.01 * max_mana"}},
	"red": {"type": "buff", "id": "crest_of_cinders", "target": "self", "duration": 120.0, "add": {"hp_regen": "2 + 0.004 * max_hp"},
		"triggers": [{"on": "attack", "if": "not t_structure", "effects": [
			{"type": "dot", "id": "cinders_burn", "amount": "(8 + 2 * level) / 3", "interval": 1.0, "duration": 3.0,
				"damage_type": "true", "color": "#ff7a3a"},
			{"type": "slow", "id": "cinders_slow", "amount": "0.1 + 0.005 * level", "duration": 1.5}]}]},
	"elder": {"type": "buff", "id": "aspect_of_the_elder", "target": "self", "duration": 150.0, "triggers": [
		{"on": "deal_damage", "if": "t_champion and t_hp > 0 and t_hp < 0.2 * t_max_hp", "effects": [
			{"type": "damage", "amount": "t_hp + 50", "damage_type": "true", "raw": true, "vfx": "burst", "color": "#d8ccff"},
			{"type": "text", "text": "Executed!", "color": "#d8ccff"}]},
		{"on": "deal_damage", "if": "t_champion", "cooldown": 1.0, "effects": [
			{"type": "dot", "id": "elder_burn", "amount": "(45 + 5 * level) / 3", "interval": 0.5, "duration": 3.0,
				"damage_type": "true", "color": "#c8b8ff"}]}]},
}
const BUFF_IDS := {"blue": "crest_of_insight", "red": "crest_of_cinders", "baron": "hand_of_baron", "elder": "aspect_of_the_elder"}

var world: World
var camps: Array = []      # {id, kind, def, pos, side, route, next (spawn time, -1 = up, INF = unscheduled), respawn, alive, hits}
var _scuttlers: Array[Dictionary] = []
var drakes := [[], []]     # team -> elements taken, in order
var soul := ["", ""]       # team -> Dragon Soul element
var next_drake := ""
var shrines: Array = []    # {team, pos, until}
var calls := [{}, {}]      # team -> {"m": Monster, "until": time}: bots gather to take this objective
var _t := 0.0
var grub_stacks := [0, 0]
var pit_phase := "grubs"
var grub_waves := 0
var eyes := {}             # champion net id -> expiry
var eye_channels := {}     # champion net id -> cast deadline, origin and destination
var eye_combat := {}
var dropped_eye := {}      # team, pos, expiry
var riders := {}           # champion net id -> herald net id
var herald_recalls := {}
var pending_recalls := {}
var soul_cooldowns := {}
var grub_cooldowns := {}
var grub_mites := {}
var drake_count := 0
var rift_drake := ""
var first_drake := ""


func _init(w: World) -> void:
	world = w
	for c in w.map.camps:
		var def: Dictionary = CAMPS.get(c.kind, {})
		if def.is_empty():
			push_warning("Unknown jungle camp kind: %s" % c.kind)
			continue
		camps.append({"id": camps.size(), "kind": c.kind, "def": def, "pos": c.pos, "side": c.side, "route": c.path,
			"next": float(c.first) if float(c.first) >= 0.0 else float(def.first),
			"respawn": float(c.respawn) if float(c.respawn) >= 0.0 else float(def.respawn), "alive": [], "hits": {}})
		if c.kind == "scuttle" and bool(w.map.data.get("single_scuttle_respawn", false)):
			_scuttlers.append(camps.back())
		if c.kind == "baron":
			camps.back().next = 360.0
	next_drake = DRAKES[randi() % DRAKES.size()]


func average_level() -> float:
	var n := 0
	var s := 0.0
	for c in world.champions.values():
		n += 1
		s += c.level
	return s / n if n > 0 else 1.0


func elder_time() -> bool:
	return soul[0] != "" or soul[1] != ""


# ------------------------------------------------------------------- host ---

func tick(delta: float) -> void:
	var changed := false
	_tick_pit()
	_tick_eye()
	for c in camps:
		if float(c.next) >= 0.0 and world.time + World.CLOCK_EPSILON >= float(c.next):
			_spawn(c)
			changed = true
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		_auras()
	if changed:
		world.sync_jungle()


func _spawn(c: Dictionary) -> void:
	c.next = -1.0
	c.alive = []
	c.hits = {}
	var lvl := average_level()
	var flip := world.map.mirror_mode != "" and int(c.side) == 1
	var monsters: Array = c.def.monsters
	if c.kind == "baron" and pit_phase == "grubs":
		monsters = [["void_grub", Vector2(-110, 0)], ["void_grub", Vector2(110, 0)], ["void_grub", Vector2(0, 130)]]
		grub_waves += 1
	elif c.kind == "baron" and pit_phase == "herald":
		monsters = [["rift_herald", Vector2.ZERO]]
	for m in monsters:
		var off: Vector2 = m[1]
		if flip:
			off = -off if world.map.mirror_mode == "rotate" else Vector2(-off.x, off.y)
		var at: Vector2 = c.pos + off
		var d := {"kind": m[0], "pos": at, "home": at, "camp": int(c.id), "level": lvl, "leash": float(c.def.leash)}
		if c.kind == "dragon":
			d.kind = "elder_dragon" if elder_time() else "dragon"
			d.element = "elder" if elder_time() else next_drake
		elif c.kind == "baron" and pit_phase == "baron":
			d.bonus_hp = 180.0 * maxf(0.0, (world.time - 1200.0) / 60.0)
		if not c.route.is_empty():
			d.route = c.route
		c.alive.append(world.spawn("monster", d))
	if c.def.get("epic", false) and not c.alive.is_empty():
		var mon = c.alive[0]
		world.fx("announce", {"text": "%s has spawned!" % mon.display_name, "color": mon.color.lightened(0.3)})


## Something hit a monster of camp `id`: the whole camp turns on it.
func provoke(id: int, src: Unit) -> void:
	if id < 0 or id >= camps.size() or src.team > 1:
		return
	var c: Dictionary = camps[id]
	c.hits[src.net_id] = world.time
	for m in c.alive:
		if is_instance_valid(m) and not m.dead:
			m.provoke(src)


## The closest unit that hit the camp recently and is still inside `m`'s leash range.
func next_target(m: Monster) -> Unit:
	if m.camp_id < 0 or m.camp_id >= camps.size():
		return null
	var best: Unit = null
	var bd := INF
	var hits: Dictionary = camps[m.camp_id].hits
	for id in hits.keys():
		var u = world.entities.get(id)
		if world.time - float(hits[id]) > 8.0 or not (u is Unit) or u.dead or not u.targetable():
			hits.erase(id)
			continue
		if u.global_position.distance_to(m.home) > m.leash:
			continue
		var d: float = u.global_position.distance_to(m.global_position)
		if d < bd:
			bd = d
			best = u
	return best


func forget(id: int) -> void:
	if id >= 0 and id < camps.size():
		camps[id].hits.clear()


func on_monster_died(m: Monster, credit) -> void:
	if m.camp_id < 0 or m.camp_id >= camps.size():
		return
	var c: Dictionary = camps[m.camp_id]
	c.alive.erase(m)
	var champ: Champion = credit if is_instance_valid(credit) and credit is Champion else null
	if champ != null:
		match m.kind_id:
			"vilemaw":
				if world.treeline != null:
					world.treeline.vilemaw_killed(champ.team)
			"blue_sentinel":
				give_buff(champ, "blue")
			"red_brambleback":
				give_buff(champ, "red")
			"rift_scuttler":
				_shrine(champ.team, m.global_position)
			"dragon", "elder_dragon", "baron":
				_epic(m, champ.team)
			"void_grub":
				grub_stacks[champ.team] += 1
				for ally: Champion in world.champions.values():
					if ally.team == champ.team:
						ally.add_gold(10.0, ally.global_position if not ally.dead else null, "farm")
				for other in c.alive:
					if is_instance_valid(other) and not other.dead and other.kind_id == "void_grub":
						var heal_amount: float = 0.3 * (other.stats.max_hp + other.stats.max_hp - other.hp)
						var excess: float = maxf(heal_amount - (other.stats.max_hp - other.hp), 0.0)
						if excess > 0.0:
							other.add_status({"type": "buff", "add": {"max_hp": excess}, "mult": {}, "time": 10.0}, other, "grub_health_%d" % m.net_id)
							other.recompute_stats()
						other.heal(heal_amount - excess, other, false)
						for i in range(1, 21):
							world.schedule(i * 0.5, _grub_decay.bind(other.net_id, heal_amount / 20.0))
				world.sync_jungle()
			"rift_herald":
				for id in m.damagers:
					var helper = world.entities.get(int(id))
					if helper is Champion and helper.team == champ.team:
						herald_recalls[helper.net_id] = true
				herald_recalls[champ.net_id] = true
				var marker: Summon = world.spawn("summon", {"team": champ.team, "pos": m.global_position,
					"name": "Eye of the Herald", "ward": true, "color": Color("c57cff"), "size": 0.6,
					"stats": {"max_hp": 999.0, "vision": 0.0}})
				marker.init_server(null, 20.0, {}, {})
				marker.add_status({"type": "untargetable", "time": 20.0}, marker, "herald_eye")
				dropped_eye = {"team": champ.team, "pos": m.global_position, "until": world.time + 20.0, "marker": marker.net_id}
				world.sync_jungle()
	var left: Array = c.alive.filter(func(x): return is_instance_valid(x) and not x.dead)
	if left.is_empty():
		if c.kind == "scuttle" and not _scuttlers.is_empty():
			c.next = INF
			if _scuttlers.all(func(crab): return is_inf(float(crab.next))):
				var next: Dictionary = _scuttlers.pick_random()
				next.next = world.time + float(next.respawn)
		elif c.kind == "baron" and pit_phase == "grubs":
			c.next = world.time + 240.0 if grub_waves < 2 and world.time + 240.0 < 825.0 else INF
		elif c.kind == "baron" and pit_phase == "herald":
			c.next = INF
		else:
			c.next = world.time + (ELDER_RESPAWN if c.kind == "dragon" and elder_time() else float(c.respawn))
		world.sync_jungle()


func give_buff(ch: Champion, which: String, time := -1.0) -> void:
	var e: Dictionary
	if which == "baron":
		var mins := world.time / 60.0
		var ad := clampf(24.0 + 1.2 * (mins - 20.0), 24.0, 48.0)
		e = {"type": "buff", "id": "hand_of_baron", "target": "self", "duration": 180.0,
			"add": {"attack_damage": ad, "ability_power": ad * 1.6}}
	else:
		e = BUFFS[which].duplicate(true)
	if time > 0.0:
		e.duration = time
		e.keep_longer = true  # taking over a buff never shortens the one you already have
	Effects.run([e], {"caster": ch, "team": ch.team, "target": ch, "rank": ch.level, "ability": "Jungle", "color": ch.color})


## Killing a buff holder takes over the rest of their Blue/Red buff.
func transfer_buffs(victim: Champion, killer: Champion) -> void:
	for which in ["blue", "red"]:
		var s := victim.find_status(BUFF_IDS[which])
		if not s.is_empty() and float(s.time) > 1.0:
			give_buff(killer, which, float(s.time))


func _epic(m: Monster, team: int) -> void:
	var tname: String = Game.TEAM_NAMES[team]
	var col: Color = Game.TEAM_COLORS[team]
	match m.kind_id:
		"dragon":
			var elem := m.element if m.element in DRAKES else next_drake
			drakes[team].append(elem)
			if drakes[team].size() >= SOUL_AT and not elder_time():
				soul[team] = elem
			for ch in world.champions.values():
				if ch.team == team:
					sync_team_buffs(ch)
					if not bool(world.map.data.get("historical_economy", false)):
						ch.add_gold(DRAKE_GOLD, ch.global_position if not ch.dead else null)
			world.fx("announce", {"text": "%s team slew the %s!" % [tname, m.display_name], "color": col})
			if soul[team] == elem and drakes[team].size() == SOUL_AT:
				world.fx("announce", {"text": "%s team claimed the %s Dragon Soul!" % [tname, elem.capitalize()], "color": col})
			drake_count += 1
			if drake_count == 1:
				first_drake = elem
				var others := DRAKES.filter(func(x): return x != elem)
				next_drake = others[randi() % others.size()]
			elif drake_count == 2:
				var others := DRAKES.filter(func(x): return x != elem and x != first_drake)
				rift_drake = others[randi() % others.size()]
				next_drake = rift_drake
		"elder_dragon":
			for ch in world.champions.values():
				if ch.team == team:
					if not ch.dead:
						give_buff(ch, "elder")
					ch.add_gold(250.0 if bool(world.map.data.get("historical_economy", false)) else ELDER_GOLD,
						ch.global_position if not ch.dead else null, "farm")
			world.fx("announce", {"text": "%s team slew the Elder Dragon!" % tname, "color": col})
		"baron":
			for ch in world.champions.values():
				if ch.team == team:
					if not ch.dead:
						give_buff(ch, "baron")
					ch.add_gold(BARON_GOLD, ch.global_position if not ch.dead else null, "farm")
			world.fx("announce", {"text": "%s team slew Baron Nashor!" % tname, "color": col})
	world.sync_jungle()


## Gives `ch` any drake stacks and Dragon Soul its team has but it lacks (it was dead when they
## were taken - dead units can't receive statuses). Called on kills and on respawn.
func sync_team_buffs(ch: Champion) -> void:
	if ch.dead or ch.team > 1:
		return
	for elem in DRAKES:
		var have := int(ch.find_status("drake_" + elem).get("stacks", 0))
		for k in drakes[ch.team].count(elem) - have:
			_drake_buff(ch, elem)
	if soul[ch.team] != "" and ch.find_status("dragon_soul").is_empty():
		_soul_buff(ch, soul[ch.team])


## Permanent, stacking drake bonus (kept through deaths).
func _drake_buff(ch: Champion, elem: String) -> void:
	var e := {"type": "buff", "id": "drake_" + elem, "target": "self", "duration": 1.0e9, "persist": true, "hidden": true,
		"max_stacks": 9, "stacks": 1}
	match elem:
		"infernal":
			e.multiply = {"attack_damage": 1.06, "ability_power": 1.06}
		"mountain":
			e.multiply = {"armor": 1.06, "magic_resist": 1.06}
		"cloud":
			e.add = {"move_speed_bonus": 0.035, "slow_resist": 0.05}
		"ocean":
			e.add = {"hp_regen": 0.0}  # healing over time: see _auras
		"hextech":
			e.add = {"ability_haste": 5.0, "bonus_attack_speed": 0.05}
		"chemtech":
			e.add = {"tenacity": 0.06, "heal_power": 0.06}
	Effects.run([e], {"caster": ch, "team": ch.team, "target": ch, "rank": ch.level, "ability": "Drake"})


func _soul_buff(ch: Champion, elem: String) -> void:
	var e := {"type": "buff", "id": "dragon_soul", "target": "self", "duration": 1.0e9, "persist": true, "hidden": true}
	if elem == "cloud":
		e.add = {"move_speed_bonus": 0.1}
		e.triggers = [{"on": "cast", "if": "cast_slot == 'r'", "cooldown": 30.0, "effects": [
			{"type": "buff", "target": "self", "id": "cloud_soul_speed", "duration": 6.0, "add": {"move_speed_bonus": 0.5}}]}]
	Effects.run([e], {"caster": ch, "team": ch.team, "target": ch, "rank": ch.level, "ability": "Dragon Soul"})


func _tick_pit() -> void:
	for c in camps:
		if c.kind != "baron":
			continue
		if pit_phase == "grubs" and world.time >= 825.0:
			var fighting := false
			for m in c.alive:
				if is_instance_valid(m) and not m.dead and m.attack_target != null:
					fighting = true
			if fighting and world.time < 835.0:
				continue
			for m in c.alive:
				if is_instance_valid(m):
					world.despawn(m)
			c.alive = []
			c.next = 840.0
			pit_phase = "herald"
			world.sync_jungle()
		if pit_phase == "herald" and world.time >= 1185.0:
			var fighting := false
			for m in c.alive:
				if is_instance_valid(m) and not m.dead and m.attack_target != null:
					fighting = true
			if fighting and world.time < 1195.0:
				continue
			for m in c.alive:
				if is_instance_valid(m):
					world.despawn(m)
			c.alive = []
			c.next = 1200.0
			pit_phase = "baron"
			world.sync_jungle()
		return


func _tick_eye() -> void:
	for id in eye_channels.keys():
		var ch = world.entities.get(int(id))
		var cast: Dictionary = eye_channels[id]
		if not (ch is Champion) or ch.dead or not eyes.has(id) \
				or ch.global_position.distance_to(cast.origin) > 1.0 or ch.forced != null \
				or ch.casting != null or ch.charging != null \
				or (ch.sion != null and (ch.sion.form != SionKit.ALIVE or ch.sion.action != SionKit.IDLE)) \
				or ch.has_status("stun") or ch.has_status("silence") or ch.has_status("sleep") \
				or ch.has_status("taunt") or ch.has_status("stasis"):
			_cancel_eye_channel(int(id))
		elif world.time >= float(eyes[id]):
			_cancel_eye_channel(int(id))
		elif world.time + World.CLOCK_EPSILON >= float(cast.until):
			var destination: Vector2 = cast.pos
			_cancel_eye_channel(int(id))
			_summon_herald(ch, destination)
	for id in pending_recalls.keys():
		var recalling = world.entities.get(int(id))
		if not (recalling is Champion) or recalling.dead:
			pending_recalls.erase(id)
		elif recalling.recall_timer <= 0.0:
			if world.time + World.CLOCK_EPSILON >= float(pending_recalls[id]) \
					and recalling.global_position.distance_to(world.map.spawn_point(recalling.team)) < 800.0:
				herald_recalls.erase(id)
				world.sync_jungle()
			pending_recalls.erase(id)
	if not dropped_eye.is_empty():
		if world.time >= float(dropped_eye.until):
			dropped_eye = {}
			world.sync_jungle()
		else:
			for ch: Champion in world.champions.values():
				if not ch.dead and ch.team == int(dropped_eye.team) and ch.global_position.distance_to(dropped_eye.pos) <= 150.0:
					eyes[ch.net_id] = world.time + 240.0
					var marker = world.entities.get(int(dropped_eye.get("marker", 0)))
					if is_instance_valid(marker):
						world.despawn(marker)
					dropped_eye = {}
					world.sync_jungle()
					break
	for id in eyes.keys():
		if world.time >= float(eyes[id]):
			var ch = world.entities.get(int(id))
			if ch is Champion:
				_summon_herald(ch, world.map.spawn_point(ch.team) if ch.dead else ch.global_position)
			else:
				eyes.erase(id)
				world.sync_jungle()


func eye_available(champion: Champion) -> bool:
	return champion != null and eyes.has(champion.net_id) and world.time < float(eyes[champion.net_id])


func eye_remaining(champion: Champion) -> float:
	return maxf(float(eyes.get(champion.net_id, 0.0)) - world.time, 0.0) if champion != null else 0.0


func eye_channel_remaining(champion: Champion) -> float:
	if champion == null or not eye_channels.has(champion.net_id):
		return 0.0
	return maxf(float(eye_channels[champion.net_id].until) - world.time, 0.0)


## Owner HUD descriptors; remaining == -1 denotes a permanent team reward.
func objective_statuses(champion: Champion) -> Array:
	if champion == null or champion.team < 0 or champion.team > 1:
		return []
	var out: Array = world.treeline.objective_statuses(champion) if world.treeline != null else []
	var team: int = champion.team
	for elem in DRAKES:
		var stacks: int = drakes[team].count(elem)
		if stacks > 0:
			out.append({"id": "drake_" + elem, "icon": "drake_" + elem, "name": elem.capitalize() + " Drake",
				"description": DRAKE_DESCRIPTIONS[elem], "element": elem, "stacks": stacks, "remaining": -1.0})
	if soul[team] != "":
		var elem: String = soul[team]
		out.append({"id": "dragon_soul", "icon": "dragon_soul_" + elem, "name": elem.capitalize() + " Dragon Soul",
			"description": SOUL_DESCRIPTIONS.get(elem, ""), "element": elem, "stacks": 1, "remaining": -1.0})
	if int(grub_stacks[team]) > 0:
		out.append({"id": "touch_of_the_void", "icon": "touch_of_the_void", "name": "Touch of the Void",
			"description": "Attacks burn structures for true damage over 4 seconds. At 5 stacks, attacking structures summons a Voidmite; at 6, summons two. 15 second summon cooldown.",
			"element": "", "stacks": int(grub_stacks[team]), "remaining": -1.0})
	var buffs := champion.jungle_buff_times()
	for i in mini(buffs.size(), OBJECTIVE_BUFF_DESCRIPTIONS.size()):
		if buffs[i] > 0.0:
			var data: Dictionary = OBJECTIVE_BUFF_DESCRIPTIONS[i]
			out.append({"id": data.id, "icon": data.id, "name": data.name, "description": data.description,
				"element": "", "stacks": 1, "remaining": float(buffs[i])})
	if eye_available(champion):
		out.append({"id": "eye_of_the_herald", "icon": "eye_of_the_herald", "name": "Eye of the Herald",
			"description": "Use the trinket key to channel for 1 second and summon an allied Rift Herald after 5 seconds. Summons automatically on expiry.",
			"element": "", "stacks": 1, "remaining": eye_remaining(champion)})
	if herald_recalls.has(champion.net_id):
		out.append({"id": "herald_recall", "icon": "herald_recall", "name": "Herald Empowered Recall",
			"description": "Your next completed recall channels in 4 seconds.", "element": "", "stacks": 1, "remaining": -1.0})
	return out


func use_eye(champion: Champion, pos: Vector2) -> bool:
	if not world.is_server or not eye_available(champion) or champion.dead or not pos.is_finite() \
			or champion.global_position.distance_to(pos) > 600.0 or world.map.is_wall(pos) \
			or eye_channels.has(champion.net_id) or world.time < float(eye_combat.get(champion.net_id, 0.0)) \
			or champion.forced != null or champion.casting != null or champion.charging != null \
			or champion.recall_timer > 0.0 or champion.attack_action_locked() \
			or champion.has_status("stun") or champion.has_status("silence") or champion.has_status("stasis") \
			or (champion.sion != null and (champion.sion.form != SionKit.ALIVE or champion.sion.action != SionKit.IDLE)):
		return false
	champion.command("stop", [])
	champion.move_dir = Vector2.ZERO
	champion.hold_attack = false
	champion.attack_once = false
	champion.pending_cast = null
	champion.add_status({"type": "root", "id": "herald_eye_channel", "time": EYE_CAST_TIME + 0.1}, champion, "herald_eye_channel")
	eye_channels[champion.net_id] = {"until": world.time + EYE_CAST_TIME, "pos": pos, "origin": champion.global_position}
	world.sync_jungle()
	return true


func _cancel_eye_channel(id: int) -> void:
	if not eye_channels.has(id):
		return
	eye_channels.erase(id)
	var ch = world.entities.get(id)
	if ch is Champion:
		ch.remove_status_id("herald_eye_channel")
	world.sync_jungle()


func _summon_herald(champion: Champion, pos: Vector2) -> void:
	eyes.erase(champion.net_id)
	var marker: Summon = world.spawn("summon", {"team": champion.team, "pos": pos, "name": "Herald's Call",
		"ward": true, "color": Color("c57cff"), "size": 0.8, "stats": {"max_hp": 999.0, "vision": 0.0}})
	marker.init_server(null, HERALD_SUMMON_TIME + 1.0, {}, {})
	marker.add_status({"type": "untargetable", "time": HERALD_SUMMON_TIME + 1.0}, marker, "herald_call")
	world.schedule(HERALD_SUMMON_TIME, _finish_herald_summon.bind(champion.team, champion.net_id, pos, marker.net_id))
	world.sync_jungle()


func _finish_herald_summon(team: int, owner_id: int, pos: Vector2, marker_id: int) -> void:
	var marker = world.entities.get(marker_id)
	if is_instance_valid(marker):
		world.despawn(marker)
	world.spawn("siege_herald", {"team": team, "pos": pos, "owner": owner_id})


func ride(herald, champion: Champion) -> bool:
	if not world.is_server or not (herald is SiegeHerald) or champion == null or champion.dead \
			or herald.dead or herald.team != champion.team or herald.rider_id != 0 \
			or riders.has(champion.net_id) or champion.global_position.distance_to(herald.global_position) > 250.0 \
			or champion.forced != null or champion.casting != null or champion.charging != null or champion.recall_timer > 0.0 \
			or champion.has_status("stun") or champion.has_status("root") or champion.has_status("silence") or champion.has_status("stasis") \
			or (champion.sion != null and (champion.sion.form != SionKit.ALIVE or champion.sion.action != SionKit.IDLE)):
		return false
	if not herald.mount(champion):
		return false
	riders[champion.net_id] = herald.net_id
	world.sync_jungle()
	return true


func command(champion: Champion, key: String, args: Array) -> bool:
	if eye_channels.has(champion.net_id):
		if key == "trinket":
			return true
		if key in ["move", "amove", "attack", "stop", "cast", "item", "summoner", "recall", "sion_release", "charge_release"] \
				or key == "ride_herald" \
				or (key == "hold_attack" and not args.is_empty() and args[0] == true) \
				or (key == "steer" and not args.is_empty() and args[0] is Vector2 and args[0] != Vector2.ZERO):
			_cancel_eye_channel(champion.net_id)
	if key == "ride_herald":
		if args.is_empty() or not (args[0] is int or args[0] is float) \
				or not ride(world.entities.get(int(args[0])), champion):
			world.fx("notice", {"peer": champion.peer, "text": "Cannot ride that Herald."})
		return true
	if riders.has(champion.net_id):
		var herald = world.entities.get(int(riders[champion.net_id]))
		if herald is SiegeHerald and herald.command_from(champion, key, args):
			return true
	if key == "recall" and herald_recalls.has(champion.net_id) and champion.find_status("hand_of_baron").is_empty():
		if champion.recall_timer > 0.0:
			return true
		champion.start_recall()
		if champion.recall_timer > 0.0:
			champion.recall_timer = 4.0 + Champion.RECALL_STARTUP
			pending_recalls[champion.net_id] = world.time + champion.recall_timer
		return true
	if key == "trinket" and eye_available(champion):
		if args.is_empty() or not (args[0] is Vector2) or not use_eye(champion, args[0]):
			world.fx("notice", {"peer": champion.peer, "text": "Cannot summon Herald there."})
		return true
	if key == "trinket_swap" and eye_available(champion):
		world.fx("notice", {"peer": champion.peer, "text": "Use the Eye before swapping trinkets."})
		return true
	return false


func on_damage(victim: Unit, source, hit: Dictionary, amount := 0.0) -> void:
	if is_instance_valid(source) and source is Unit and source.team != victim.team:
		if victim is Champion and not (source is Minion):
			eye_combat[victim.net_id] = world.time + 3.0
		if source is Champion and not (victim is Minion):
			eye_combat[source.net_id] = world.time + 3.0
	if source is Minion and source.minion_type == "siege" and not source.find_status("baron_aura").is_empty() \
			and bool(hit.get("attack", false)) and not bool(hit.get("proc", false)):
		for enemy in world.query(victim.global_position, 200.0, source.team, "enemies", true):
			if enemy != victim:
				enemy.take_damage(amount, source, "physical", {"proc": true, "aoe": true})
	if not (source is Champion) or source.team > 1 or source.team == victim.team or bool(hit.get("proc", false)):
		return
	var ch: Champion = source
	if victim.is_structure:
		if bool(hit.get("attack", false)) and grub_stacks[ch.team] > 0:
			var damage := float(grub_stacks[ch.team]) * (2.0 if bool(ch.attack_def.ranged) else 4.0)
			var token := "%d:%d" % [ch.net_id, victim.net_id]
			grub_cooldowns[token] = int(grub_cooldowns.get(token, 0)) + 1
			for i in range(1, 9):
				world.schedule(i * 0.5, _grub_tick.bind(ch.net_id, victim.net_id, damage, token, grub_cooldowns[token]))
			if grub_stacks[ch.team] >= 5 and world.time >= float(grub_mites.get(ch.net_id, 0.0)):
				grub_mites[ch.net_id] = world.time + 15.0
				spawn_mites(ch, victim, 2 if grub_stacks[ch.team] >= 6 else 1)
		return
	var elem: String = soul[ch.team]
	var key := "%d:%s" % [ch.net_id, elem]
	if elem == "infernal" and world.time >= float(soul_cooldowns.get(key, 0.0)):
		soul_cooldowns[key] = world.time + 3.0
		var damage: float = 80.0 + 0.225 * maxf(ch.stats.attack_damage - ch.base_stats.attack_damage, 0.0) + 0.135 * ch.stats.ability_power + 0.0275 * maxf(ch.stats.max_hp - ch.base_stats.max_hp, 0.0)
		for enemy in world.query(victim.global_position, 250.0, ch.team):
			enemy.take_damage(damage, ch, "physical" if ch.stats.attack_damage >= ch.stats.ability_power else "magic", {"proc": true, "aoe": true})
	elif elem == "hextech" and world.time >= float(soul_cooldowns.get(key, 0.0)):
		soul_cooldowns[key] = world.time + 8.0
		var targets: Array = [victim]
		for enemy in world.query(victim.global_position, 500.0, ch.team):
			if enemy != victim and targets.size() < 4:
				targets.append(enemy)
		for enemy in targets:
			enemy.take_damage(25.0 + 25.0 * (ch.level - 1.0) / 17.0, ch, "true", {"proc": true})
			enemy.add_status({"type": "slow", "amount": 0.35 if bool(ch.attack_def.ranged) else 0.45, "time": 2.0}, ch, "hextech_soul")
	elif elem == "ocean":
		var scale := 1.0 if victim.is_champion else 0.3
		var heal: float = (160.0 + 0.36 * maxf(ch.stats.attack_damage - ch.base_stats.attack_damage, 0.0) + 0.225 * ch.stats.ability_power + 0.09 * maxf(ch.stats.max_hp - ch.base_stats.max_hp, 0.0)) * scale
		ch.add_status({"type": "hot", "amount": heal / 4.0, "interval": 1.0, "tick": 1.0, "time": 4.0}, ch, "ocean_soul")
		ch.add_status({"type": "buff", "add": {"mana_regen": (80.0 + 0.035 * ch.stats.max_mana) * scale / 4.0}, "mult": {}, "time": 4.0}, ch, "ocean_soul_mana")


func _grub_tick(source_id: int, target_id: int, damage: float, key: String, token: int) -> void:
	var source = world.entities.get(source_id)
	var target = world.entities.get(target_id)
	if int(grub_cooldowns.get(key, 0)) == token and source is Champion and target is Unit and not target.dead:
		target.take_damage(damage, source, "true", {"proc": true, "dot": true})


func _grub_decay(id: int, amount: float) -> void:
	var grub = world.entities.get(id)
	if grub is Monster and not grub.dead and grub.kind_id == "void_grub":
		grub.hp = maxf(grub.hp - amount, 1.0)


func spawn_mites(owner: Champion, target: Unit, count: int) -> void:
	var grown := Minion.league_stats("melee", int(world.time / 90.0))
	for i in count:
		var mite: Summon = world.spawn("summon", {"team": owner.team, "pos": target.global_position + Vector2.from_angle(TAU * i / maxf(count, 1)) * 150.0,
			"name": "Voidmite", "color": Color("a66dd1"), "size": 0.5, "stats": {"max_hp": grown.max_hp * 0.6,
			"attack_damage": grown.attack_damage, "attack_speed": 1.25, "attack_range": 110.0, "move_speed": 487.5}})
		mite.init_server(owner, 20.0, {}, {})
		mite.attack_target = target


## Rift Scuttler reward: a shrine that reveals the area and speeds up allies passing through.
func _shrine(team: int, at: Vector2) -> void:
	var s = world.spawn("summon", {"team": team, "pos": at, "name": "Speed Shrine", "ward": true, "stationary": true,
		"color": Color(0.45, 0.9, 1.0), "size": 0.7, "stats": {"vision": 900.0, "max_hp": 999.0}})
	s.init_server(null, SHRINE_TIME, {}, {})
	s.add_status({"type": "untargetable", "time": SHRINE_TIME}, null, "shrine")
	shrines.append({"team": team, "pos": at, "until": world.time + SHRINE_TIME})


## Every 0.25s: ocean drake healing, shrine speed, Baron-empowered minions.
func _auras() -> void:
	shrines = shrines.filter(func(s): return world.time < float(s.until))
	var barons := [[], []]
	for ch in world.champions.values():
		if ch.dead or ch.team > 1:
			continue
		var oceans := float(drakes[ch.team].count("ocean"))
		if oceans > 0.0 and ch.hp < ch.stats.max_hp:
			ch.heal((ch.stats.max_hp - ch.hp) * 0.005 * oceans * 0.25, ch, false)
		for s in shrines:
			if int(s.team) == ch.team and ch.global_position.distance_to(s.pos) < SHRINE_RADIUS:
				ch.add_status({"type": "buff", "add": {"move_speed_bonus": 0.3}, "mult": {}, "time": 1.5, "hidden": true}, null, "speed_shrine")
		if not ch.find_status("hand_of_baron").is_empty():
			barons[ch.team].append(ch)
		if soul[ch.team] == "mountain" and world.time - ch.hurt_t >= 5.0 and ch.find_status("mountain_soul_shield").is_empty():
			var amount: float = 200.0 + 0.18 * maxf(ch.stats.attack_damage - ch.base_stats.attack_damage, 0.0) + 0.13 * ch.stats.ability_power + 0.13 * maxf(ch.stats.max_hp - ch.base_stats.max_hp, 0.0)
			ch.add_status({"type": "shield", "id": "mountain_soul_shield", "amount": amount, "time": 1.0e9}, ch, "mountain_soul_shield")
		if soul[ch.team] == "chemtech" and ch.hp < ch.stats.max_hp * 0.5:
			ch.add_status({"type": "buff", "add": {}, "mult": {"damage_mult": 1.11, "damage_taken_mult": 0.89}, "time": 0.5, "hidden": true}, ch, "chemtech_soul")
	for u in world.units:
		if not (u is Minion) or u.dead or u.team > 1 or barons[u.team].is_empty():
			continue
		for bearer in barons[u.team]:
			if u.global_position.distance_to(bearer.global_position) < 1100.0:
				var add := {"move_speed": maxf(minf(bearer.stats.move_speed * 0.925, 500.0) - u.base_stats.move_speed, 0.0)}
				var mult := {}
				match u.minion_type:
					"melee": add.attack_range = 75.0
					"ranged":
						add.attack_range = 100.0
						add.attack_damage = 20.0
					"siege":
						add.attack_range = 750.0
						add.attack_damage = 50.0
						mult = {"attack_speed": 0.5, "structure_damage_mult": 2.0}
					"super": mult = {"attack_speed": 1.25}
				if u.minion_type in ["melee", "super"] and not world.query(u.global_position, 500.0 if u.minion_type == "melee" else 800.0, u.team, "enemies", true).is_empty():
					mult.move_speed = 1.5
				u.add_status({"type": "buff", "id": "baron_aura", "add": add, "mult": mult, "time": 1.0}, null, "baron_aura")
				break


# ------------------------------------------------------------ replication ---

func state() -> Dictionary:
	var nexts := PackedFloat32Array()
	for c in camps:
		nexts.append(float(c.next))
	return {"next": nexts, "drakes": drakes, "soul": soul, "drake": next_drake, "grubs": grub_stacks, "herald_recalls": herald_recalls, "eye_channels": eye_channels,
		"eyes": eyes, "dropped_eye": dropped_eye, "riders": riders, "pit_phase": pit_phase,
		"treeline": world.treeline.state() if world.treeline != null else {}}


func apply_state(s: Dictionary) -> void:
	var nexts: PackedFloat32Array = s.get("next", PackedFloat32Array())
	for i in mini(nexts.size(), camps.size()):
		camps[i].next = nexts[i]
	drakes = s.get("drakes", drakes)
	soul = s.get("soul", soul)
	next_drake = str(s.get("drake", next_drake))
	grub_stacks = s.get("grubs", grub_stacks)
	eyes = s.get("eyes", eyes)
	dropped_eye = s.get("dropped_eye", dropped_eye)
	riders = s.get("riders", riders)
	herald_recalls = s.get("herald_recalls", herald_recalls)
	eye_channels = s.get("eye_channels", eye_channels)
	pit_phase = str(s.get("pit_phase", pit_phase))
	if world.treeline != null and s.get("treeline") is Dictionary:
		world.treeline.apply_state(s.treeline)


## Seconds until camp `i` spawns (0 while it's up).
func respawn_in(i: int) -> float:
	var n := float(camps[i].next)
	return maxf(n - world.time, 0.0) if n >= 0.0 else 0.0
