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
	await test_waves()
	test_camps()
	test_objectives()
	test_items()
	test_native_items()
	if shots != "":
		await capture()
	world.shutdown()
	print("[twisted_treeline] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_terrain() -> void:
	var map := world.map
	for point in [Vector2(2960, 2840), Vector2(6000, 1440), Vector2(6000, 2800),
			Vector2(6000, 3920), Vector2(4440, 4240), Vector2(3600, 4040)]:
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
				check(not map.blocked_at(camp.pos + Vector2.from_angle(TAU * sample / 16.0) * 160.0),
					"camp clearing perimeter is outside terrain")
			check(not map.find_path(map.spawns[team], camp.pos).is_empty(), "both bases can reach every jungle camp")
	check(map.rivers.is_empty() and map.plants.is_empty(), "no river or special plants")
	for brush in map.brushes:
		check(not map.blocked_at(GameMap._box(brush).get_center()), "brush is accessible rather than inside terrain")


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
	world.time = 65.0
	world.jungle.tick(0.01)
	await get_tree().physics_frame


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
	check(not minion.find_status("vilemaw_fear").is_empty(), "empowered minions fear enemy minions on first contact")
	me.trinket_charges = 1
	me.use_trinket(enemy.global_position)
	check(tt.sweeps.size() == 1 and is_equal_approx(me.trinket_recharge(), 90.0), "Arcane Sweeper replaces wards with a 90-second cooldown")
	check(not me.swap_trinket("ward").is_empty(), "ward trinkets are forbidden")
	me.teleport(world.map.spawn_point(0))
	enemy.teleport(world.map.spawn_point(1))


func test_items() -> void:
	check(Game.items.size() == 161 and Game.items.has(TreelineItems.WOOGLET) and Game.items.has(TreelineItems.PILLAGER),
		"full map-scoped historical catalog and exclusives are available")
	check(not Game.items.has("prismatic_item_anvil") and not Game.items.has("gustwalker_hatchling") \
		and not Game.items.has("zhonyas_hourglass"), "modern Arena, jungle pets and replaced items are absent")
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
	for id in Game.items:
		check(Game.items[id].cost == int(raw.items[id].cost), "historical price for " + id)
		check(Game.items[id].from == raw.items[id].from, "historical recipe for " + id)
		check(Game.items[id].rarity != "mythic" and Game.items[id].rarity != "prismatic", "no modern item tiers")
	var errors := PackedStringArray()
	check(Content.build_items(Game.item_pack, errors).has("prismatic_item_anvil") and errors.is_empty(),
		"other maps retain their original catalog")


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
	check(is_equal_approx(incoming.amount, 88.0), "bound Knight's Vow redirects 12% of melee partner damage")
	ally.items.fill(null)
	ally._items_changed()
	check(me.find_status("knights_vow_partner").is_empty(), "selling Knight's Vow releases its partner immediately")
	me.items[0] = me.new_instance("spirit_visage")
	me._items_changed()
	me.recompute_stats()
	me.hp = 50.0
	check(is_equal_approx(me.heal(100.0, me), 130.0) and me.stats.heal_received == 0.0,
		"old Spirit Visage increases healing without increasing shields")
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
	labels.queue_free()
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
