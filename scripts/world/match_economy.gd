class_name MatchEconomy
extends RefCounted
## Patch 11.24 rewards. Objective eligibility/bonus scaling uses a documented approximation.

const CREDIT_TIME := 15.0
const LOCAL_RANGE := 1200.0
const PLATE_GOLD := 160.0
const PLATE_END := 840.0
const OBJECTIVE_DELAY := 15.0
const NEGATIVE_GOLD := [300.0, 274.0, 220.0, 176.0, 140.0, 112.0, 100.0]
const KILL_XP := [42.0, 114.0, 186.0, 258.0, 330.0, 402.0, 434.0, 500.0, 515.0,
	590.0, 640.0, 690.0, 740.0, 790.0, 840.0, 890.0, 940.0, 990.0]

var world: World
var records := {}
var first_blood := false
var first_tower := false
var objective_team := -1
var objective_multiplier := 1.0
var pending_team := -1
var pending_at := INF
var linger_at := INF
var towers_taken := [0, 0]
var _tick_at := 0.0
var _sequence := 0


func _init(w: World) -> void:
	world = w


func next_sequence() -> int:
	_sequence += 1
	return _sequence


func record(c: Champion) -> Dictionary:
	if not records.has(c.net_id):
		records[c.net_id] = {"tier": 0, "earned": c.gold, "farm": 0.0, "farm_at_death": 0.0,
			"enemy_at_death": 0.0, "buffer": 0.0, "recovery": 0.0, "carry": 0.0, "value": 300.0}
	return records[c.net_id]


func gold_earned(c: Champion, amount: float, source: String) -> void:
	if amount <= 0.0 or source == "refund":
		return
	var r := record(c)
	r.earned += amount
	if source != "farm":
		return
	r.farm += amount
	if int(r.tier) < 0:
		r.recovery += amount
		while r.recovery >= 1000.0 and int(r.tier) < 0:
			r.recovery -= 1000.0
			r.tier += 1


func enemy_farm(c: Champion) -> float:
	var total := 0.0
	var count := 0
	for enemy: Champion in world.champions.values():
		if enemy.team == 1 - c.team:
			total += float(record(enemy).farm)
			count += 1
	return total / (4.3 if count == 5 else maxf(count, 1.0))


static func tier_value(tier: int) -> float:
	if tier <= 0:
		return NEGATIVE_GOLD[mini(-tier, NEGATIVE_GOLD.size() - 1)]
	if tier == 1:
		return 300.0
	if tier == 2:
		return 450.0
	return 600.0 + 100.0 * (mini(tier, 32) - 3)


func team_gold(team: int) -> float:
	var total := 0.0
	for c: Champion in world.champions.values():
		if c.team == team:
			total += float(record(c).earned)
	return total


func bounty_reduction(team: int) -> float:
	var enemy_gold := team_gold(1 - team)
	var deficit := (enemy_gold - team_gold(team)) / maxf(enemy_gold, 1.0)
	if deficit < 0.03:
		return 1.0
	if deficit <= 0.08:
		return lerpf(0.8, 0.6, (deficit - 0.03) / 0.05)
	return lerpf(0.6, 0.2, clampf((deficit - 0.08) / 0.16, 0.0, 1.0))


func refresh_bounty(c: Champion) -> void:
	var r := record(c)
	var advantage := float(r.farm) - float(r.farm_at_death) \
		- (enemy_farm(c) - float(r.enemy_at_death)) - float(r.buffer)
	var farm_bonus := 50.0 * (1.0 + floorf((advantage - 100.0) / 200.0)) if advantage >= 100.0 else 0.0
	var base := tier_value(int(r.tier))
	var bonus := maxf(base - 300.0, 0.0) + farm_bonus + float(r.carry)
	r.value = minf(base, 300.0) + bonus * bounty_reduction(c.team)
	c.shutdown_gold = snappedf(minf(maxf(float(r.value) - 300.0, 0.0), 700.0), 50.0)
	if float(r.value) < 450.0:
		c.shutdown_gold = 0.0


func champion_killed(victim: Champion, killer: Champion, helpers: Array) -> void:
	var r := record(victim)
	var value := float(r.value)
	var first := not first_blood
	first_blood = true
	killer.add_gold(minf(value, 1000.0) + (100.0 if first else 0.0), victim.global_position, "kill")
	var pool := minf(value, 300.0) * 0.5 + (50.0 if first else 0.0)
	pool *= lerpf(0.5, 1.0, clampf((world.time - 90.0) / 120.0, 0.0, 1.0))
	for helper: Champion in helpers:
		helper.add_gold(pool / helpers.size(), victim.global_position, "assist")
		var hr := record(helper)
		if int(hr.tier) < 0:
			hr.tier += 1
	var kr := record(killer)
	kr.tier = 0 if int(kr.tier) < 0 else mini(int(kr.tier) + 1, 32)
	kr.recovery = 0.0
	r.tier = 0 if int(r.tier) > 0 else maxi(int(r.tier) - 1, -6)
	r.carry = maxf(value - 1000.0, 0.0)
	r.farm_at_death = r.farm
	r.enemy_at_death = enemy_farm(victim)
	r.buffer = maxf(float(r.enemy_at_death) - float(r.farm), 0.0)
	r.value = tier_value(int(r.tier)) + float(r.carry)
	victim.shutdown_gold = 0.0
	if value >= 450.0:
		world.fx("announce", {"text": "%s shut down %s!" % [killer.player_name, victim.player_name],
			"color": killer.team_color()})
	elif first:
		world.fx("announce", {"text": "%s drew first blood!" % killer.player_name, "color": killer.team_color()})


func local_recipients(tower: Tower, killer = null) -> Array[Champion]:
	var result: Array[Champion] = []
	for c: Champion in world.champions.values():
		if c.team != 1 - tower.team:
			continue
		var recent := tower.damagers.has(c.net_id) and world.time - float(tower.damagers[c.net_id]) <= 10.0 \
			and c.global_position.distance_to(tower.global_position) <= 2500.0
		if c == killer or recent or (not c.dead and c.global_position.distance_to(tower.global_position) <= LOCAL_RANGE):
			result.append(c)
	return result


func local_gold(tower: Tower, amount: float, killer = null) -> void:
	var recipients := local_recipients(tower, killer)
	for c in recipients:
		c.add_gold(amount / recipients.size(), tower.global_position, "structure")


func tower_destroyed(tower: Tower, killer = null) -> void:
	var team := 1 - tower.team
	if tower.is_inhibitor or tower.is_nexus:
		return
	if world.treeline != null:
		for ch: Champion in world.champions.values():
			if ch.team == team:
				ch.add_gold(100.0, null, "structure")
		towers_taken[team] += 1
		return
	var local := 50.0
	if not tower.is_nexus_turret:
		local = 250.0 if tower.order == 0 else (300.0 if tower.order == 1 else 50.0)
		if tower.order == 1 and world.map.lane_name(tower.lane).to_lower() in ["top", "bot", "bottom"]:
			local += 250.0
	if not first_tower:
		first_tower = true
		local += 150.0
	local_gold(tower, local, killer)
	for c: Champion in world.champions.values():
		if c.team == team:
			c.add_gold(50.0, null, "structure")
	claim_objective(tower, team)
	towers_taken[team] += 1


func objective_value(u: Unit) -> float:
	if u is Tower:
		if u.is_nexus or u.is_inhibitor:
			return 0.0
		return 250.0 if not u.is_nexus_turret and u.order == 0 else 400.0
	if u is Monster and u.kind_id in ["dragon", "elder_dragon", "baron", "rift_herald"]:
		return 500.0
	return 0.0


func epic_experience(m: Monster, team: int) -> void:
	var global_xp := 600.0 if m.kind_id == "baron" else (500.0 if m.kind_id == "elder_dragon" else 0.0)
	var radius := 2000.0 if m.kind_id == "baron" else 1600.0
	var recipients: Array[Champion] = []
	for c: Champion in world.champions.values():
		if c.team != team:
			continue
		if global_xp > 0.0:
			c.gain_xp(global_xp)
		if not c.dead and c.global_position.distance_to(m.global_position) <= radius:
			recipients.append(c)
	for c in recipients:
		c.gain_xp(m.xp_value / recipients.size())


func claim_objective(u: Unit, team: int) -> void:
	if team != objective_team:
		return
	var amount := objective_value(u) * objective_multiplier
	if amount <= 0.0:
		return
	var recipients: Array[Champion] = []
	for c: Champion in world.champions.values():
		if c.team == team:
			recipients.append(c)
	for c in recipients:
		c.add_gold(amount / recipients.size(), null, "objective")
	world.fx("announce", {"text": "%s claimed an objective bounty: %d gold!" % [Game.TEAM_NAMES[team], roundi(amount)],
		"color": Game.TEAM_COLORS[team]})


func objective_deficit(team: int) -> float:
	var xp := [0.0, 0.0]
	for c: Champion in world.champions.values():
		xp[c.team] += 280.0 * (c.level - 1) + 50.0 * (c.level - 1) * (c.level - 2) + c.xp
	var dragons := 0
	if world.jungle != null:
		dragons = world.jungle.drakes[1 - team].size() - world.jungle.drakes[team].size()
	# Riot's four weights are private. Gold-equivalent weights here are deliberately approximate.
	return team_gold(1 - team) - team_gold(team) + 0.25 * (xp[1 - team] - xp[team]) \
		+ 400.0 * (towers_taken[1 - team] - towers_taken[team]) + 250.0 * dragons


func tick() -> void:
	if world.time < _tick_at:
		return
	_tick_at = world.time + 0.25
	for c: Champion in world.champions.values():
		if world.time - maxf(c.last_champion_hit_time, c.last_champion_damage_at) >= 5.0:
			refresh_bounty(c)
	if not bool(world.map.data.get("historical_economy", false)) or world.time < PLATE_END:
		return
	var threshold := maxf(2000.0, maxf(team_gold(0), team_gold(1)) * 0.1)
	var candidate := -1
	for team in 2:
		if objective_deficit(team) >= threshold:
			candidate = team
	if objective_team >= 0:
		objective_multiplier = 1.0 + 0.6 * clampf((objective_deficit(objective_team) - threshold) / threshold, 0.0, 1.0)
		if candidate == objective_team:
			linger_at = INF
		elif is_inf(linger_at):
			linger_at = world.time + OBJECTIVE_DELAY
		if world.time >= linger_at:
			world.fx("announce", {"text": "Objective bounties have ended.", "color": Game.TEAM_COLORS[objective_team]})
			objective_team = -1
			linger_at = INF
	if objective_team < 0:
		if candidate != pending_team:
			pending_team = candidate
			pending_at = world.time + OBJECTIVE_DELAY
			if candidate >= 0:
				world.fx("announce", {"text": "%s objective bounties activate in 15 seconds." % Game.TEAM_NAMES[candidate],
					"color": Game.TEAM_COLORS[candidate]})
		if candidate >= 0 and world.time >= pending_at:
			objective_team = candidate
			pending_team = -1
			objective_multiplier = 1.0 + 0.6 * clampf((objective_deficit(candidate) - threshold) / threshold, 0.0, 1.0)
			world.fx("announce", {"text": "%s objective bounties are active!" % Game.TEAM_NAMES[candidate],
				"color": Game.TEAM_COLORS[candidate]})
