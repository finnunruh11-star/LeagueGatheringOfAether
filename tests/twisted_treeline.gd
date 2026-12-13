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
	for i in 36:
		await get_tree().physics_frame
	world = Game.world
	world.started = false
	check(Game.maps.has("twisted_treeline") and world.config.map == "twisted_treeline", "map is discovered and starts from the normal launcher")
	check(not world.hud.top_label.text.contains("Drakes") and world.relic_positions.is_empty(),
		"HUD has no nonexistent Dragon objective and map has no health relic")
	test_terrain()
	test_structures()
	await test_waves()
	test_camps()
	if shots != "":
		await capture()
	world.shutdown()
	print("[twisted_treeline] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_terrain() -> void:
	var map := world.map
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
	check(jungle.camps.size() == 6, "exactly three ordinary camps per side")
	for camp in jungle.camps:
		check(camp.kind in ["treeline_wolves", "treeline_wraiths", "treeline_golems"], "no epic monsters, buffs or shrine camps")
		check(camp.alive.size() == (2 if camp.kind == "treeline_golems" else 3), "correct camp populations at 1:05")
		for monster: Monster in camp.alive:
			check(not monster.epic and not world.map.blocked_at(monster.global_position, monster.radius), "ordinary monster spawns in open ground")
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
	world.time = 1300.0
	jungle.tick(0.01)
	check(jungle.camps.size() == 6 and jungle.grub_stacks == [0, 0] and jungle.shrines.is_empty(), "late game adds no epic pit or capture shrine")


func capture() -> void:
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
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("twisted-treeline-overview.png")) == OK, "save native map overview")
	world.cam_zoom = 0.8
	world.camera.zoom = Vector2.ONE * world.cam_zoom
	world.camera.position = Vector2(4300, 3300)
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("twisted-treeline-jungle.png")) == OK, "save native jungle view")
