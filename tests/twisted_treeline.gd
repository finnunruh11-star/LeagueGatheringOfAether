extends Node

var world: World
var failed := false
var shots := ""


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[twisted_treeline] " + message)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--treeline_shots="):
			shots = arg.trim_prefix("--treeline_shots=")
	Game.cmdline.merge({"auto": "practice", "map": "twisted_treeline", "char": "sion", "compact": "1" if shots == "" else "0"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null: return
	for i in 2:
		await get_tree().process_frame
	world.started = false
	check(Game.maps.has("twisted_treeline") and world.config.map == "twisted_treeline", "map is discovered and starts from the normal launcher")
	check(not world.hud.top_label.text.contains("Drakes") and world.relic_positions.is_empty(),
		"HUD has no nonexistent Dragon objective or ARAM healing relics")
	test_terrain()
	test_structures()
	test_turret_stats()
	await test_waves()
	test_camps()
	test_monster_stats()
	test_objectives()
	test_items()
	test_native_items()
	test_jungle_bot_start()
	await test_recommended_shop()
	test_level_cap()
	test_respawn_and_roles()
	if shots != "":
		await capture()
	world.shutdown()
	print("[twisted_treeline] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_respawn_and_roles() -> void:
	var old_time := world.time
	world.time = 0.0
	for sample in [[1, 6.0], [6, 16.0], [7, 21.0], [8, 27.5], [18, 52.5]]:
		check(is_equal_approx(world.respawn_time(sample[0]), sample[1]), "historical level death timer " + str(sample[0]))
	world.time = 930.0
	check(is_equal_approx(world.respawn_time(18), 52.5 * 1.00425), "death timer grows after first completed half-minute")
	world.time = 6000.0
	check(is_equal_approx(world.respawn_time(18), 52.5 * 1.5), "historical time factor caps at fifty percent")
	world.time = old_time
	var roles := world._assign_roles({-702: {"team": 0, "bot": true, "position": "adc"},
		-701: {"team": 0, "bot": true, "position": "top"}, -703: {"team": 0, "bot": true, "position": "jungle"}})
	check(roles[-701].lane == 0 and roles[-702].lane == 1 and roles[-703].lane == -1,
		"Treeline honors explicit top, bottom and jungle assignments")


func test_terrain() -> void:
	var map := world.map
	for point in [Vector2(2960, 2840), Vector2(6000, 1440), Vector2(6000, 2800),
			Vector2(6000, 3920), Vector2(4440, 4240), Vector2(3600, 4240),
			Vector2(1400, 2800), Vector2(3280, 1560), Vector2(4750, 3340)]:
		check(map.blocked_at(point), "reference wall/island is solid at " + str(point))
	for point in [Vector2(6000, 800), Vector2(6000, 2080), Vector2(6000, 3240),
			Vector2(6000, 4600), Vector2(5360, 4120), Vector2(4840, 2440)]:
		check(not map.blocked_at(point, Content.CHAMPION_PATH_RADIUS),
			"reference lane/pit/jungle opening is passable at " + str(point))
	for altar in world.treeline.altars:
		for sample in 16:
			check(not map.blocked_at(altar.pos + Vector2.from_angle(TAU * sample / 16.0) * Treeline.ALTAR_RADIUS),
				"altar clearing fits the revised jungle")
	check(not map.blocked_at(world.treeline.relic_pos, 85.0), "Ghost Relic clearing fits the revised jungle")
	for team in 2:
		for lane in map.lane_count():
			var route := map.lane(team, lane)
			check(not map.find_path(map.spawns[team], route[0]).is_empty(), "fountain connects to each lane")
			for i in route.size() - 1:
				for sample in 11:
					check(not map.blocked_at(route[i].lerp(route[i + 1], sample / 10.0), Content.CHAMPION_PATH_RADIUS),
						"lane %d segment %d is clear of terrain" % [lane, i])
		for camp in map.camps:
			check(not map.blocked_at(camp.pos, 160.0), "entire camp clearing is outside terrain")
			for sample in 16:
				var point: Vector2 = camp.pos + Vector2.from_angle(TAU * sample / 16.0) * 160.0
				check(not map.blocked_at(point),
					"%s camp clearing perimeter is outside terrain at %s" % [camp.kind, point])
			check(not map.find_path(map.spawns[team], camp.pos).is_empty(), "both bases can reach every jungle camp")
	check(map.rivers.is_empty() and map.plants.is_empty(), "no river or special plants")
	for i in map.polys.size():
		check(not Geometry2D.triangulate_polygon(map.polys[i]).is_empty(), "wall polygon triangulates for collision and minimap: %d" % i)
	for brush in map.brushes:
		check(not map.blocked_at(GameMap._box(brush).get_center()), "brush is accessible rather than inside terrain")
		for i in brush.size():
			for sample in 9:
				check(not map.blocked_at(brush[i].lerp(brush[(i + 1) % brush.size()], sample / 8.0)),
					"reference brush contour stays outside collision terrain")
	for point in [Vector2(3830, 1660), Vector2(4270, 1810), Vector2(5410, 2390),
			Vector2(4080, 3290), Vector2(5120, 3300), Vector2(3410, 3710),
			Vector2(4020, 3990), Vector2(6000, 4360)]:
		check(map.brush_at(point) > 0 and map.brush_at(map.mirror_point(point)) > 0,
			"image-guided brush placement is present on both teams' sides: " + str(point))
	for point in [Vector2(3520, 1400), Vector2(3720, 4780), Vector2(6000, 4850),
			Vector2(3540, 3000), world.treeline.relic_pos]:
		check(map.brush_at(point) == 0, "old guessed brush does not hide the reference's open ground: " + str(point))
	check(map.brush_at(Vector2(3830, 1660)) != map.brush_at(Vector2(4270, 1810)),
		"the two upper-camp brush clumps are separate visibility zones")
	check(map.brush_at(world.treeline.altars[0].pos) == 0
		and map.brush_at(Vector2(6000, 4360)) > 0,
		"altar pad stays visible while the southern island brush actually hides units")
	for team in 2:
		for point in [Vector2(980, 1720), Vector2(980, 4020), world.treeline.altars[0].pos,
				Vector2(4020, 3990)]:
			var destination: Vector2 = point if team == 0 else map.mirror_point(point)
			check(not map.find_path(map.spawns[team], destination).is_empty(),
				"fountain crescent preserves both exits and jungle access")


func test_structures() -> void:
	for team in 2:
		var turrets := 0
		var inhibitors := 0
		var nexus_turrets := 0
		var nexus: Tower
		for structure: Tower in world.structures:
			if structure.team != team:
				continue
			check(not world.map.blocked_at(structure.global_position), "structure stands outside terrain")
			if structure.is_nexus: nexus = structure
			elif structure.is_inhibitor: inhibitors += 1
			elif structure.is_nexus_turret: nexus_turrets += 1
			else: turrets += 1
		check(turrets == 6 and inhibitors == 2 and nexus_turrets == 1, "three turrets per lane, two inhibitors and one Nexus turret per base")
		check(nexus != null and nexus.is_protected(), "Nexus cannot be backdoored through its living defenses")
	check(world.map.role_lane(0) == 0 and world.map.role_lane(1) == 1 and world.map.role_lane(2) == -1,
		"bots use top, bot and jungle roles")


func test_waves() -> void:
	world.time = 44.99
	world._waves()
	check(world.wave_count == 0, "no wave before 0:45")
	world.time = 45.0
	world._waves()
	check(world.wave_count == 1 and is_equal_approx(world.next_wave_at, 75.0), "first wave and 30-second recurrence")
	for team in 2:
		for lane in 2:
			check(world.entities.values().any(func(entity):
				return entity is Minion and entity.team == team and entity.lane == world.map.lane(team, lane)), "both teams spawn minions into both lanes")
	var melee: Minion = world.entities.values().filter(func(u): return u is Minion and u.minion_type == "melee")[0]
	var caster: Minion = world.spawn("minion", {"team": 0, "type": "ranged", "lane": 0, "pos": world.map.lanes[0][0]})
	check(melee.stats.max_hp == 477.0 and melee.xp_value == 64.0 and melee.gold_value == 20.0,
		"first melee minions have historical HP/XP/gold without the custom health boost")
	check(caster.stats.max_hp == 296.0 and caster.stats.attack_damage == 24.5 and caster.gold_value == 17.0,
		"first caster minions have historical HP/AD/gold")
	for time in [89.99, 90.0]:
		world.time = time
		var cannon: Minion = world.spawn("minion", {"team": 0, "type": "siege", "lane": 0, "pos": world.map.lanes[0][0]})
		check(is_equal_approx(cannon.stats.max_hp, 828.0 if time < 90.0 else 851.0)
			and is_equal_approx(cannon.gold_value, 45.0 if time < 90.0 else 45.35), "cannon health/gold upgrade at the exact 90-second boundary")
	world.time = 65.0
	world.jungle.tick(0.01)
	await get_tree().physics_frame


func test_turret_stats() -> void:
	var saved_time := world.time
	var players: Dictionary = world.config.players
	var profiles := [[900.0, 152.0, 180.0, 0.833], [1100.0, 160.0, 188.0, 0.833],
		[1500.0, 170.0, 250.0, 1.25], [1900.0, 150.0, 250.0, 2.083]]
	for count in [3, 6]:
		world.config.players = {}
		for i in count:
			world.config.players[i + 1] = {"team": 1}
		for role in 4:
			var turret := Tower.new()
			turret.world = world
			turret.setup({"team": 0, "order": role, "kind": "nexus_turret" if role == 3 else "tower", "pos": Vector2.ZERO})
			world.time = 0.0
			turret._last_minion = 0.0
			turret.recompute_stats()
			check(is_equal_approx(turret.stats.max_hp, profiles[role][0] + 250.0 * count),
				"turret HP scales with the actual enemy roster, including six-player teams")
			check(is_equal_approx(turret.stats.attack_speed, profiles[role][3])
				and turret.stats.armor == 100.0 and turret.stats.magic_resist == 100.0, "historical turret speed and base defenses")
			check(is_equal_approx(turret.base_stats.attack_damage, profiles[role][1]), "stored turret AD does not inherit Rift stats")
			for minute in [0, 1, 7, 20, 25, 40]:
				world.time = minute * 60.0
				turret.recompute_stats()
				check(is_equal_approx(turret.stats.attack_damage, minf(profiles[role][1] + 4.0 * minute, profiles[role][2])),
					"turret attack damage increases by minute and stops at its role's cap")
			world.time = 0.0
			turret.recompute_stats()
			turret.hp = turret.stats.max_hp - 20.0
			turret._simulate(2.0)
			check(is_equal_approx(turret.hp, turret.stats.max_hp - (18.0 if role == 3 else 20.0)),
				"only Nexus turrets actually regenerate one HP per second")
			turret.free()
	world.config.players = players
	world.time = saved_time


func test_monster_stats() -> void:
	var me := world.local_champion
	var samples := [["giant_wolf", 2, 1220.0, 40.0, 90.0, 68.0], ["giant_wolf", 12, 2440.0, 92.0, 90.0, 68.0],
		["giant_wolf", 18, 2440.0, 140.0, 90.0, 68.0], ["lesser_wolf", 18, 780.0, 53.0, 30.0, 14.0],
		["wraith", 18, 2300.0, 182.0, 90.0, 70.0], ["lesser_wraith", 18, 460.0, 63.0, 30.0, 12.0],
		["big_golem", 18, 2680.0, 245.0, 120.0, 81.0], ["lesser_golem", 18, 960.0, 116.0, 50.0, 14.0]]
	for sample in samples:
		var monster: Monster = world.spawn("monster", {"kind": sample[0], "level": sample[1], "pos": world.map.camps[0].pos})
		check(is_equal_approx(monster.stats.max_hp, sample[2]) and is_equal_approx(monster.stats.attack_damage, sample[3]),
			"native monster uses the wiki's discrete level stats: " + str(sample[0]))
		var before := me.gold
		var before_xp := me.xp
		var needed := me.xp_to_next()
		var before_level := me.level
		monster.die(me)
		check(is_equal_approx(me.gold - before, sample[5]), "actual monster kill pays its wiki gold bounty")
		check(is_equal_approx(me.xp - before_xp + (needed if me.level > before_level else 0.0), sample[4]),
			"actual monster kill grants native XP without the generic multiplier")


func test_level_cap() -> void:
	var me := world.local_champion
	var gold := {}
	for ch: Champion in world.champions.values():
		gold[ch.net_id] = ch.gold
	var tower: Tower = world.structures.filter(func(t): return t.team == 1 and not t.is_nexus and not t.is_inhibitor)[0]
	world.economy.tower_destroyed(tower, me)
	for ch: Champion in world.champions.values():
		check(is_equal_approx(ch.gold - gold[ch.net_id], 100.0 if ch.team == 0 else 0.0),
			"turret rewards give every winning teammate 100 gold with no extra local bounty")
	me.level = 1
	me.xp = 0.0
	me.gain_xp(299.0)
	check(me.level == 1, "Treeline level two does not unlock early")
	me.gain_xp(1.0)
	check(me.level == 2 and me.xp == 0.0, "Treeline level two requires exactly 300 XP")
	me.gain_xp(11755.0)
	check(me.level == 15 and me.xp == 0.0, "native XP increments produce 12055 cumulative XP at level 15")
	me.gain_xp(1879.0)
	check(me.level == 15, "level 16 requires the full 1880 XP increment")
	me.gain_xp(1.0 + 2355.0 + 2955.0)
	check(me.level == 18 and me.xp == 0.0, "historical XP increments reach level 18")
	me.gain_xp(100000.0)
	me.cheat("level")
	check(me.level == 18, "neither XP nor practice level-up bypasses Treeline's level 18 cap")


func test_camps() -> void:
	var jungle := world.jungle
	check(jungle.camps.size() == 7, "three ordinary camps per side and one Vilemaw")
	for side in 2:
		var wolves: Dictionary = jungle.camps.filter(func(c): return c.kind == "treeline_wolves" and c.side == side)[0]
		var wraiths: Dictionary = jungle.camps.filter(func(c): return c.kind == "treeline_wraiths" and c.side == side)[0]
		var golems: Dictionary = jungle.camps.filter(func(c): return c.kind == "treeline_golems" and c.side == side)[0]
		check(wolves.pos.y < world.map.size.y * 0.5, "wolves occupy the upper jungle clearing on both sides")
		check(wraiths.pos.y > world.treeline.altars[side].pos.y and golems.pos.y > wraiths.pos.y,
			"wraiths are below the altars and golems are farther south")
		check(absf(wraiths.pos.x - world.map.size.x * 0.5) < absf(golems.pos.x - world.map.size.x * 0.5),
			"wraiths occupy the inner lower clearings; golems occupy the outer bottom clearings")
	for camp in jungle.camps:
		if camp.kind == "vilemaw":
			check(camp.alive.is_empty() and is_equal_approx(camp.next, 600.0), "Vilemaw does not spawn before 10:00")
			continue
		check(camp.kind in ["treeline_wolves", "treeline_wraiths", "treeline_golems"], "no epic monsters, buffs or shrine camps")
		check(camp.alive.size() == (2 if camp.kind == "treeline_golems" else 3), "correct camp populations at 1:05")
		for monster: Monster in camp.alive:
			check(not monster.epic and not world.map.blocked_at(monster.global_position, monster.radius), "ordinary monster spawns in open ground")
			for sample in 8:
				check(not world.map.blocked_at(monster.global_position + Vector2.from_angle(TAU * sample / 8.0) * monster.radius),
					"each monster's full spawn footprint is outside terrain")
	var camp: Dictionary = jungle.camps[0]
	var original: Array = camp.alive.duplicate()
	original[0].die(world.local_champion)
	check(camp.next == -1.0, "a surviving camp member prevents respawn")
	for monster in original.slice(1):
		monster.die(world.local_champion)
	check(is_equal_approx(camp.next, 140.0), "cleared camp respawns after 75 seconds")
	world.time = 139.99
	jungle.tick(0.01)
	check(camp.alive.is_empty(), "camp stays empty until deadline")
	world.time = 140.0
	jungle.tick(0.01)
	check(camp.alive.size() == 3, "ordinary camp respawns with no special reward or objective")
	world.time = 600.0
	jungle.tick(0.01)
	check(jungle.camps[-1].alive.size() == 1 and jungle.camps[-1].alive[0].kind_id == "vilemaw",
		"Vilemaw spawns at 10:00 without Baron, Herald or grubs")


func test_objectives() -> void:
	var me := world.local_champion
	var tt := world.treeline
	var enemy: Champion = world.spawn("champion", {"character": "sion", "peer": 987, "name": "Treeline Enemy",
		"team": 1, "pos": world.map.spawn_point(1), "bot": false})
	world.time = 149.0
	me.teleport(tt.altars[0].pos)
	tt.tick(1.0)
	check(float(tt.altars[0].progress) == 0.0, "altar remains sealed before 2:30")
	world.time = 150.0
	tt.tick(2.0)
	check(is_equal_approx(tt.altars[0].progress, 2.0), "solo capture requires nine seconds")
	enemy.teleport(tt.altars[0].pos)
	tt.tick(4.0)
	check(is_equal_approx(tt.altars[0].progress, 2.0), "opposing champions pause a contested altar")
	me.teleport(world.map.spawn_point(0))
	enemy.teleport(world.map.spawn_point(1))
	tt.tick(1.0)
	check(is_equal_approx(tt.altars[0].progress, 1.0), "abandoned progress decays at the capture rate")
	me.teleport(tt.altars[0].pos)
	var before := me.gold
	tt.tick(8.0)
	check(tt.owned(0) == 1 and is_equal_approx(me.gold - before, 80.0), "capture gives every ally 80 gold")
	check(is_equal_approx(tt.altars[0].sealed, 240.0), "captured altar seals for 90 seconds")
	me.recompute_stats()
	check(me.stats.move_speed > me.base_stats.move_speed, "one altar grants movement speed")
	tt.capture(1, 0)
	me.hp = me.stats.max_hp * 0.5
	before = me.hp
	var minion: Minion = world.spawn("minion", {"team": 1, "type": "melee", "lane": 0, "pos": Vector2(6000, 2400)})
	tt.on_kill(me, minion)
	check(me.hp > before, "two altars heal the champion on a minion kill")
	me.hp = 1.0
	me.mana = 0.0
	tt.pickup_relic(me)
	check(me.hp > 1.0 and me.mana > 0.0 and not me.find_status("ghost_relic").is_empty(), "Ghost Relic restores health, mana and decaying speed")
	check(is_equal_approx(tt.relic_ready, world.time + 90.0), "Ghost Relic respawns after 90 seconds")
	var state := tt.state()
	tt.altars[0].owner = -1
	tt.relic_ready = 0.0
	tt.apply_state(state)
	check(tt.owned(0) == 2 and is_equal_approx(tt.relic_ready, state.relic), "objective ownership and relic timer round-trip")
	world.time = 600.0
	var vile: Monster = world.jungle.camps[-1].alive[0]
	check(is_equal_approx(vile.stats.max_hp, 7431.0) and is_equal_approx(vile.stats.armor, 75.0), "Vilemaw has historical minute-scaled health and armor")
	for i in 20:
		vile._vilemaw_shred(enemy, 4)
	check(int(enemy.find_status("vilemaw_corrosion").get("stacks", 0)) == 60, "Vilemaw corrosion caps at 60 stacks")
	vile.die(me)
	check(not me.find_status(Treeline.WRATH).is_empty() and enemy.find_status(Treeline.WRATH).is_empty(), "Vilemaw buffs living allies only")
	check(is_equal_approx(world.jungle.camps[-1].next, 960.0), "Vilemaw respawns six minutes after death")
	var ally: Minion = world.spawn("minion", {"team": 0, "type": "melee", "lane": 0, "pos": me.global_position})
	minion.teleport(me.global_position + Vector2(100, 0))
	tt._minions()
	ally.recompute_stats()
	check(is_equal_approx(ally.stats.attack_damage, ally.base_stats.attack_damage + 15.0), "Wrath grants melee minions 15 AD")
	check(is_equal_approx(ally.stats.attack_speed, ally.base_stats.attack_speed * 1.2)
		and ally.stats.armor == ally.base_stats.armor + 20.0
		and ally.stats.magic_resist == ally.base_stats.magic_resist + 20.0, "Wrath gives the wiki's attack speed and resistance bonuses")
	check(not minion.find_status("vilemaw_fear").is_empty(), "empowered minions fear enemy minions on first contact")
	me.trinket_charges = 1
	me.use_trinket(enemy.global_position)
	check(tt.sweeps.size() == 1 and is_equal_approx(me.trinket_recharge(), 90.0), "Arcane Sweeper replaces wards with a 90-second cooldown")
	check(not me.swap_trinket("ward").is_empty(), "ward trinkets are forbidden")
	me.teleport(world.map.spawn_point(0))
	enemy.teleport(world.map.spawn_point(1))


func test_items() -> void:
	check(Game.items.has(TreelineItems.WOOGLET) and Game.items.has(TreelineItems.PILLAGER),
		"Treeline exclusives remain available alongside the shared catalog")
	check(Game.items.has("prismatic_item_anvil") and Game.items.has("gustwalker_hatchling") \
		and Game.items.has("zhonyas_hourglass"), "normal-mode items are not replaced or removed on Treeline")
	var me := world.local_champion
	me.items.fill(null)
	me.rune_state = null
	me.items[0] = me.new_instance(TreelineItems.WOOGLET)
	me._items_changed()
	me.recompute_stats()
	check(is_equal_approx(me.stats.ability_power, (me.base_stats.ability_power + 100.0) * 1.25), "historical Wooglet has 100 AP with its 25% AP multiplier")
	check(me.use_item(0, me.global_position, me.net_id) and not me.find_status("stasis").is_empty(),
		"historical Wooglet stasis actually works")
	check(Game.items[TreelineItems.MOONFLAIR].stats.tenacity == 0.35, "Moonflair uses original 35% tenacity")
	var raw: Dictionary = Content.parse_json(Game.item_pack.files["_treeline922.json"], "fixture", PackedStringArray())
	for id in TreelineItems.COIN + TreelineItems.RELIC + TreelineItems.TRIBUTE + [
			TreelineItems.WOOGLET, TreelineItems.MOONFLAIR, TreelineItems.PILLAGER]:
		check(Game.items[id].cost == int(raw.items[id].cost), "historical price for " + id)
		check(Game.items[id].from == raw.items[id].from, "historical recipe for " + id)
		check(Game.items[id].rarity != "mythic" and Game.items[id].rarity != "prismatic", "historical exclusives retain their own tiers")
	var errors := PackedStringArray()
	var shared := Content.build_items(Game.item_pack, errors)
	for id in shared:
		if id == TreelineItems.MOONFLAIR:
			continue
		check(Game.items.has(id) and Game.items[id].cost == shared[id].cost and Game.items[id].stats == shared[id].stats
			and Game.items[id].from == shared[id].from and Game.items[id].passives == shared[id].passives,
			"normal items retain their complete original definition: " + id)
	check(errors.is_empty(), "shared catalog validates")


func test_jungle_bot_start() -> void:
	var old_time := world.time
	world.time = 0.0
	var bot: Champion = world.spawn("champion", {"character": "sion", "peer": 989, "team": 0,
		"pos": world.map.spawn_point(0), "bot": true, "lane": -1, "summoners": ["smite", "ghost"]})
	bot.gold = 500.0
	bot.brain = BotBrain.new(bot, "normal")
	for role in ["mage", "bruiser", "marksman"]:
		var start: Array = bot.brain._jungle_start(role)
		check(start.size() == 2 and Game.items.has(start[0]) and Game.items.has(start[1]),
			"Treeline jungle start exists for " + role)
	var expected: String = bot.brain._jungle_start(Champion.role_of(bot.def))[0]
	bot.brain._shop()
	check(bot.has_item(expected) and bot.has_item("health_potion"),
		"Treeline jungle bot actually buys its companion and potion")
	world.champions.erase(bot.peer)
	world.despawn(bot)
	world.time = old_time


func test_recommended_shop() -> void:
	var me := world.local_champion
	var enemy: Champion = world.champions[987]
	var previous_items := me.items.duplicate(true)
	var previous_summoners := me.summoners.duplicate()
	var previous_gold := me.gold
	me.items.fill(null)
	me.summoners = ["smite", "ghost"]
	me.gold = 5000.0
	me._items_changed()
	var groups := ItemAdvisor.shop_groups(me)
	check(not groups.is_empty() and groups[0].title == "Jungle start" and groups[0].items.size() == 3,
		"Smite recommends the three available jungle companions on Treeline")
	for group in groups:
		check(group.items.size() <= 3, "recommendations are grouped in threes")
		for entry in group.items:
			check(Game.items.has(entry.id) and Game.items[entry.id].buyable, "recommended items exist and are buyable")
	for id in ["clorinde", "fih", "g", "hackan", "lilly", "link", "margulon", "sion", "wynn", "yareli"]:
		check(BotKit.CLASSES.has(id) or Game.characters[id].get("rules", {}).has("class"),
			"bundled champion has an item-advisor class: " + id)
	var shop: Shop = world.hud.shop
	if not shop.is_open():
		shop.toggle()
	shop._set_recommended_mode(true)
	shop._poll()
	check(shop._recommended_sections[0].ids.size() == 3 and shop._sections.all(func(s): return not s.visible),
		"recommended tab shows the jungle group instead of the full catalog")
	if shots != "":
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(shots.path_join("treeline-recommended-shop.png")) == OK,
			"save recommended shop")
	shop._set_recommended_mode(false)
	check(shop._sections.any(func(s): return s.visible) and shop._recommended_sections.all(func(s): return not s.visible),
		"all-items tab restores the catalog")
	shop._on_search("mosstomper")
	check(shop._sections.any(func(s): return s.ids.has("mosstomper_seedling")), "search works in the all-items tab")
	shop._clear_filters()
	me.items[0] = me.new_instance("mosstomper_seedling")
	me._items_changed()
	groups = ItemAdvisor.shop_groups(me)
	check(groups.all(func(g): return g.title != "Jungle start"), "owning a jungle companion removes the starter choices")
	me.summoners = ["ghost", "heal"]
	me.items.fill(null)
	me._items_changed()
	groups = ItemAdvisor.shop_groups(me)
	check(groups.all(func(g): return g.title != "Jungle start"), "non-Smite players are not shown jungle starts")
	check(not groups.is_empty() and groups[0].title == "Starting items" and groups[0].items.size() == 3,
		"an empty non-jungler inventory receives class-based starting options")
	var old_ad: float = enemy.stats.attack_damage
	var old_ap: float = enemy.stats.ability_power
	enemy.stats.attack_damage = 1.0
	enemy.stats.ability_power = 500.0
	var magic_scores := ItemAdvisor.suggest(me, 1000).filter(func(e): return e.id == "thornmail")
	enemy.stats.attack_damage = 100000.0
	var physical_scores := ItemAdvisor.suggest(me, 1000).filter(func(e): return e.id == "thornmail")
	check(not magic_scores.is_empty() and not physical_scores.is_empty()
		and physical_scores[0].score > magic_scores[0].score, "armor recommendations respond to enemy damage type")
	enemy.stats.attack_damage = old_ad
	enemy.stats.ability_power = old_ap
	shop.toggle()
	me.items = previous_items
	me.summoners = previous_summoners
	me.gold = previous_gold
	me._items_changed()


func test_native_items() -> void:
	var me := world.local_champion
	var enemy: Champion = world.champions[987]
	var ally: Champion = world.spawn("champion", {"character": "sion", "peer": 988, "name": "Treeline Ally",
		"team": 0, "pos": me.global_position + Vector2(100, 0), "bot": false})
	me.statuses.clear()
	me.items.fill(null)
	me.treeline_item_state.clear()
	ally.rune_state = null
	enemy.rune_state = null
	enemy.statuses.clear()
	me.items[0] = me.new_instance(TreelineItems.RELIC[0])
	me._items_changed()
	me.recompute_stats()
	var minion: Minion = world.spawn("minion", {"team": 1, "type": "melee", "lane": 0, "pos": me.global_position + Vector2(150, 0)})
	minion.hp = 100.0
	check(TreelineItems.execute_damage(me, minion) == 100.0, "Spoils executes a low-health minion with an ally nearby")
	var before := ally.gold
	me.land_attack(minion, 100.0)
	check(minion.dead and int(me.treeline_item_state.relic_charges) == 1 and ally.gold > before,
		"Spoils consumes exactly one charge and pays the ally")
	me.items[0] = me.new_instance(TreelineItems.TRIBUTE[1])
	me._items_changed()
	me.treeline_item_state.clear()
	enemy.teleport(me.global_position + Vector2(250, 0))
	before = me.gold
	var hit := {"is_ability": true, "hit_cast": 37}
	TreelineItems.event(me, "deal_damage", enemy, hit)
	TreelineItems.event(me, "deal_damage", enemy, hit)
	check(is_equal_approx(me.gold - before, 22.0), "one multi-hit spell consumes only one Tribute charge")
	TreelineItems.quest_gold(me, 750.0)
	TreelineItems.tick(me, 0.01)
	check(bool(me.treeline_item_state.get("quest_done", false)), "upgraded Timeworn support item completes its 750-gold quest")
	me.items.fill(null)
	me.items[0] = me.new_instance(TreelineItems.PILLAGER)
	me.items[1] = me.new_instance("bamis_cinder")
	me._items_changed()
	me.recompute_stats()
	world.treeline.altars[0].owner = -1
	enemy.hp = enemy.stats.max_hp
	before = enemy.hp
	TreelineItems.tick(me, 1.0)
	var damage: float = before - enemy.hp
	me.items[0] = null
	me._items_changed()
	enemy.hp = enemy.stats.max_hp
	before = enemy.hp
	TreelineItems.tick(me, 1.0)
	check(is_equal_approx(damage, before - enemy.hp), "inactive Pillager cannot increase Bami's Immolate")
	me.items.fill(null)
	me._items_changed()
	ally.items[0] = ally.new_instance("knights_vow")
	ally._items_changed()
	TreelineItems.event(ally, "item_used", ally, {"cast_slot": "knights_vow", "item_target": me})
	var incoming := {"amount": 100.0}
	TreelineItems.event(me, "take_damage_pre", enemy, {"dmg_info": incoming, "dtype": "physical"})
	check(is_equal_approx(incoming.amount, 100.0), "normal Knight's Vow never also applies a historical damage redirect")
	ally.items.fill(null)
	ally._items_changed()
	check(me.find_status("knights_vow_partner").is_empty(), "selling Knight's Vow releases its partner immediately")
	me.items[0] = me.new_instance("spirit_visage")
	me._items_changed()
	me.recompute_stats()
	me.hp = 50.0
	check(me.heal(100.0, me) > 100.0 and me.stats.heal_received > 0.0,
		"normal Spirit Visage retains its shared healing and shielding stat")
	me.items.fill(null)
	me._items_changed()
	me.summoners = ["smite", "flash"]
	me.sum_cd.fill(0.0)
	me.treeline_item_state.clear()
	me.treeline_item_state.smite_charges = 2
	me.treeline_item_state.smite_next = INF
	world.time = 700.0
	world.fog.enabled = false
	var monster: Monster = world.jungle.camps[0].alive[0]
	monster.teleport(me.global_position + Vector2(100, 0))
	check(me.use_summoner(0, monster.global_position, monster.net_id), "historical Smite casts on an actual visible monster")
	check(int(me.treeline_item_state.smite_charges) == 1 and is_equal_approx(me.sum_cd[0], 15.0)
		and is_equal_approx(me.treeline_item_state.smite_next, 790.0), "Smite spends a charge, starts a fresh 90-second recharge and locks for 15 seconds")
	world.time = 790.0
	world.treeline.tick_smite(me)
	check(int(me.treeline_item_state.smite_charges) == 2 and me.sum_cd[0] == 0.0, "Smite charge recharges at its actual deadline")
	var state := me.net_state()
	ally.apply_net_state(state)
	check(int(ally.treeline_item_state.smite_charges) == 2, "Smite charge count survives champion replication")
	check(world.jungle.objective_statuses(null).is_empty(), "objective HUD safely handles no selected champion")
	enemy.teleport(world.map.spawn_point(1))
	ally.teleport(world.map.spawn_point(0))


func capture() -> void:
	world.time = 960.0
	world.jungle.tick(0.01)
	world.treeline.altars[0].owner = 0
	world.treeline.altars[1].owner = 1
	world.treeline.altars[0].sealed = 1050.0
	world.treeline.altars[1].sealed = 1050.0
	world.treeline.relic_ready = 0.0
	world.treeline.art.queue_redraw()
	world.fog.enabled = false
	world.fog.hide()
	for entity in world.entities.values():
		entity.show()
	world.hud.hide()
	world.indicator.hide()
	world.fx_layer.hide()
	world.cam_locked = false
	world.edge_pan = false
	world.cam_zoom = 0.12
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	world.camera.position = world.map.size * 0.5
	var labels := CanvasLayer.new()
	labels.layer = 100
	add_child(labels)
	var names := DrawNode.new()
	names.draw_func = func(canvas):
		for camp in world.jungle.camps:
			var at: Vector2 = get_viewport().get_canvas_transform() * Vector2(camp.pos)
			canvas.draw_circle(at, 5.0, UiKit.GOLD)
			canvas.draw_rect(Rect2(at + Vector2(8, -27), Vector2(100, 24)), Color("080c17"))
			canvas.draw_string(ThemeDB.fallback_font, at + Vector2(12, -8), str(camp.def.name),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiKit.GOLD)
	labels.add_child(names)
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("twisted-treeline-overview.png")) == OK, "save native map overview")
	names.draw_func = func(canvas):
		var transform := get_viewport().get_canvas_transform()
		for polygon in world.map.polys:
			var outline: PackedVector2Array = transform * polygon
			outline.append(outline[0])
			canvas.draw_polyline(outline, Color("a5b2c8"), 2.0, true)
		for polygon in world.map.brushes:
			var outline: PackedVector2Array = transform * polygon
			canvas.draw_colored_polygon(outline, Color("61e5a466"))
			outline.append(outline[0])
			canvas.draw_polyline(outline, Color("61e5a4"), 2.0, true)
	names.queue_redraw()
	for i in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("treeline-reference-contours.png")) == OK,
		"save actual collision and brush contours over native artwork")
	labels.queue_free()
	world.cam_zoom = 0.6
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	world.camera.position = Vector2(1520, 2800)
	for i in 8: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("treeline-fountain-crescent.png")) == OK,
		"save reference fountain wall with both open exits")
	world.cam_zoom = 0.8
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	world.camera.position = Vector2(4200, 2760)
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("twisted-treeline-jungle.png")) == OK, "save native jungle view")
	world.cam_zoom = 0.6
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	world.camera.position = (world.treeline.altars[0].pos + world.treeline.relic_pos) * 0.5
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("treeline-altar-relic.png")) == OK, "save altar and relic")
	world.cam_zoom = 0.9
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	world.camera.position = world.jungle.camps[-1].pos
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("treeline-vilemaw.png")) == OK, "save Vilemaw pit")
	world.cam_zoom = 1.8
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	for turret: Tower in world.structures:
		if not turret.is_nexus and not turret.is_inhibitor and not turret.is_nexus_turret and turret.order == 0 and turret.lane == 0:
			turret.dead = true
	for team in 2:
		var turret: Tower = world.structures.filter(func(t): return t.team == team and t.order == 1 and t.lane == 0)[0]
		turret.recompute_stats()
		turret.flags = turret._compute_flags()
		check(not turret.is_protected(), "destroying the outer turret exposes the inner turret")
		world.camera.position = turret.global_position + Vector2(0, -125)
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(shots.path_join("treeline-turret-%d.png" % team)) == OK,
			"save native armored turret and correctly aligned crystal glow")
