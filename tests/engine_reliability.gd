extends Node

var world: World
var failed := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[engine_reliability] " + message)


func _ready() -> void:
	Game.cmdline.merge({"auto": "practice", "map": "rift", "char": "wynn"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null:
		return
	world.started = false
	test_routes()
	test_projectiles()
	test_sight_clock()
	test_audio_rng()
	test_lazy_audio()
	test_summoners()
	await test_status_source_lifetime()
	world.shutdown()
	print("[engine_reliability] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_lazy_audio() -> void:
	var pack: Dictionary = Game.characters.clorinde.pack
	var file := "sfx/cock.wav"
	check(pack.get("deferred", {}).has(file), "unselected character audio starts deferred")
	var sound = world._load_sound("clorinde", file)
	check(sound != null and absf(sound.get_length() - 0.16) < 0.01,
		"deferred character audio loads the complete clip")


func test_status_source_lifetime() -> void:
	var c := world.local_champion
	var source: Champion = world.spawn("champion", {"peer": 9719, "team": 1 - c.team, "character": "sion",
		"pos": c.global_position + Vector2(400, 0)})
	c.add_status({"type": "buff", "id": "source_lifetime_test", "time": 10.0, "add": {}, "mult": {}}, source)
	world.champions.erase(source.peer)
	world.despawn(source)
	await get_tree().process_frame
	var matches := c.status_rows().filter(func(row): return row.id == "source_lifetime_test")
	check(matches.size() == 1 and matches[0].kind == "debuff" and matches[0].icon_character == "sion",
		"status remains readable after its source is freed")
	c.remove_status_id("source_lifetime_test")


func test_summoners() -> void:
	var c := world.local_champion
	var origin := Vector2(2200, 1500)
	c.global_position = origin
	c.summoners = ["ghost", "flash"]
	c.sum_cd = [0.0, 0.0]
	c.add_status({"type": "stun", "time": 5.0, "suppress": true}, null, "test_suppression")
	check(c.use_summoner(0, origin, c.net_id), "Ghost works during suppression")
	check(not c.use_summoner(1, origin + Vector2(200, 0), 0) and c.sum_cd[1] == 0.0,
		"Flash is blocked during suppression without consuming its cooldown")
	var enemy: Champion = world.spawn("champion", {"peer": 9718, "team": 1 - c.team, "character": "sion",
		"pos": origin + Vector2(200, 0)})
	world.fog.enabled = false
	c.summoners[0] = "exhaust"
	c.sum_cd[0] = 0.0
	check(c.use_summoner(0, enemy.global_position, enemy.net_id), "Exhaust works during suppression")
	world.champions.erase(enemy.peer)
	world.despawn(enemy)
	c.summoners[0] = "cleanse"
	c.sum_cd[0] = 0.0
	check(c.use_summoner(0, c.global_position, c.net_id) and c.has_status("stun"),
		"Cleanse can be used during suppression but does not remove it")
	c.statuses.clear()
	c.add_status({"type": "stun", "time": 1.0}, null, "test_stun")
	check(not c.use_summoner(1, origin + Vector2(200, 0), 0), "Flash is also blocked by an ordinary stun")
	c.summoners[0] = "teleport"
	check(not c.can_use_summoner(c.summoner_ability(0), "teleport"), "Teleport cannot start during an ordinary stun")
	c.statuses.clear()
	c.global_position = origin
	c.sum_cd[1] = 0.0
	c.knockback(Vector2(100, 0), 1.0)
	var displacement = c.forced
	check(displacement != null and c.use_summoner(1, origin + Vector2(200, 0), 0), "Flash works during displacement")
	check(c.forced == displacement, "Flash does not cancel the ongoing displacement")
	c.forced = null
	c.summoners[0] = "ghost"
	c.sum_cd[0] = 0.0
	c.recovery_lock = 1.0
	check(c.use_summoner(0, c.global_position, c.net_id), "instant summoners work during attack recovery")
	c.recovery_lock = 0.0
	c.sum_cd[0] = 0.0
	c.add_status({"type": "stasis", "time": 1.0}, c, "test_stasis")
	check(not c.use_summoner(0, c.global_position, c.net_id) and c.sum_cd[0] == 0.0,
		"stasis still blocks summoners without consuming their cooldown")
	c.statuses.clear()
	c.add_status({"type": "no_summoners", "time": 1.0}, c, "test_summoner_lock")
	check(not c.use_summoner(0, c.global_position, c.net_id), "explicit summoner locks still work")
	c.statuses.clear()
	c.summoners = ["teleport", "ghost"]
	c.add_status({"type": "stun", "time": 1.0, "suppress": true}, null, "test_suppression")
	check(not c.can_use_summoner(c.summoner_ability(0)), "channelled summoners cannot begin during suppression")
	c.statuses.clear()
	var sion: Champion = world.spawn("champion", {"peer": 9717, "team": c.team, "character": "sion",
		"pos": origin + Vector2(500, 0)})
	sion.summoners = ["ghost", "heal"]
	sion.sum_cd = [0.0, 0.0]
	sion.sion.action = SionKit.CHARGE
	check(sion.use_summoner(0, sion.global_position, sion.net_id) and sion.sion.action == SionKit.CHARGE,
		"Sion can use instant summoners during his charge without ending it")
	sion.summoners[1] = "flash"
	var sion_pos := sion.global_position
	check(sion.use_summoner(1, sion_pos + Vector2(200, 0), 0) and sion.sion.action == SionKit.CHARGE,
		"Sion can Flash during his charge without ending it")
	world.champions.erase(sion.peer)
	world.despawn(sion)


func check_route(map: GameMap, start: Vector2, route: PackedVector2Array) -> void:
	var previous := start
	for point in route:
		check(map.has_los(previous, point), "every returned path segment stays walkable")
		previous = point


func test_routes() -> void:
	var map := GameMap.new()
	add_child(map)
	map.build({"size": [640, 640], "mirror": false, "walls": [[288, 0, 64, 640]]}, false)
	var start := Vector2(100, 320)
	var goal := Vector2(540, 320)
	var route := map.find_path(start, goal)
	check_route(map, start, route)
	check(route.is_empty() or route[-1] != goal, "a disconnected goal is not substituted into a partial path")
	check(is_equal_approx(map.wall_distance(start, Vector2.RIGHT, 440), 188.0), "terrain sweep finds exact first contact")
	check(map.find_path(Vector2(320, 320), goal).is_empty(),
		"a blocked start never forces an unsafe first path segment")
	map.queue_free()
	map = GameMap.new()
	add_child(map)
	map.build({"size": [640, 640], "mirror": false}, false)
	check(map.find_path(start, goal) == PackedVector2Array([goal]), "open terrain preserves direct movement")
	var wall := map.add_temp_wall(Vector2(320, 320), Vector2.DOWN, Vector2(320, 8))
	route = map.find_path(start, goal)
	check_route(map, start, route)
	check(route.is_empty() or route[-1] != goal, "temporary terrain cannot produce a path through itself")
	check(is_equal_approx(map.wall_distance(start, Vector2.RIGHT, 440), 212.0), "temporary walls block projectile sweeps")
	var original_map := world.map
	var c := world.local_champion
	var original_position := c.global_position
	world.map = map
	c.global_position = start
	c.path = PackedVector2Array([goal])
	c.path_goal = goal
	c._path_revision = map.path_revision - 1
	c._move_toward(goal, 1.0 / 60.0, false)
	check_route(map, start, c.path)
	check(c.path.is_empty() or c.path[-1] != goal, "existing movement reroutes when temporary terrain blocks its next segment")
	map.remove_temp_wall(wall)
	c._move_toward(goal, 1.0 / 60.0, false)
	check(c.path == PackedVector2Array([goal]), "movement recovers its full route after temporary terrain is removed")
	c.global_position = original_position
	c.path.clear()
	world.map = original_map
	check(map.find_path(start, goal) == PackedVector2Array([goal]), "removing temporary terrain restores the route")
	check(is_inf(map.wall_distance(start, Vector2.RIGHT, 440)), "removed temporary walls no longer block shots")
	map.queue_free()
	map = GameMap.new()
	add_child(map)
	map.build({"size": [640, 640], "mirror": false, "walls": [[0, 0, 640, 640]]}, false)
	check(map.find_path(start, goal).is_empty(), "fully blocked maps return no route without an AStar error")
	map.queue_free()


func target_at(pos: Vector2) -> Minion:
	var target: Minion = world.spawn("minion", {"team": 1, "pos": pos, "type": "melee", "lane": 0})
	target.stats.armor = 0.0
	target.hp = 1000.0
	return target


func shot(pierce := 0) -> Projectile:
	var p: Projectile = world.spawn("projectile", {"pos": Vector2(1000, 1000), "radius": 1, "team": 0})
	p.init_ability({"speed": 24000, "range": 1000, "pierce": pierce,
		"on_hit": [{"type": "damage", "amount": 10, "damage_type": "physical"}]},
		{"caster": world.local_champion, "team": 0}, Vector2.RIGHT, null)
	return p


func test_projectiles() -> void:
	var far := target_at(Vector2(1300, 1000))
	var near := target_at(Vector2(1200, 1000))
	var p := shot()
	p._fly(1.0 / 60.0)
	check(near.hp == 990.0 and far.hp == 1000.0, "fast shots hit the nearest contact, not unit insertion order")
	check(p.done and is_equal_approx(p.global_position.x, 1151.0), "non-piercing shots stop at first contact")
	near.hp = 1000.0
	p = shot(1)
	p._fly(1.0 / 60.0)
	check(near.hp == 990.0 and far.hp == 990.0, "piercing shots hit both swept contacts in one tick")
	near.hp = 1000.0
	far.hp = 1000.0
	near.global_position.y = 1060.0
	far.global_position.y = 1060.0
	p = shot()
	p._fly(1.0 / 60.0)
	check(not p.done and near.hp == 1000.0 and far.hp == 1000.0, "sweeping does not expand the projectile hitbox")
	world.despawn(p)
	near.global_position.y = 1000.0
	far.global_position.y = 1000.0
	p = shot()
	p.effect.returns = true
	p._fly(1.0 / 60.0)
	check(p.returning and not p.done and p.global_position.x == 1151.0, "boomerangs turn at their real collision point")
	world.despawn(p)
	near.hp = 1000.0
	near.hooks.intercept = func(u: Unit, projectile: Projectile) -> bool:
		projectile.reflect(u, Vector2.LEFT)
		return true
	p = shot()
	p._fly(1.0 / 60.0)
	check(p.reflected and not p.done and p.team == 1 and near.hp == 1000.0, "a reflected swept shot is not damaged or destroyed")
	world.despawn(p)
	near.hooks.clear()
	p = shot()
	p.sweep_radius = 1.0
	p.swept_hit = func(u: Unit) -> bool:
		u.take_damage(10, world.local_champion, "physical")
		return true
	p._fly(1.0 / 60.0)
	check(p.done and near.hp == 990.0, "scripted swept delivery still uses its custom hit callback")
	world.despawn(near)
	world.despawn(far)
	var caster := world.local_champion
	var before_caster := target_at(caster.global_position + Vector2(130, 0))
	p = shot()
	p.global_position = caster.global_position + Vector2(250, 0)
	p.returning = true
	p._fly(1.0 / 60.0)
	check(p.done and before_caster.hp == 990.0, "returning shots sweep their final segment before reaching their caster")
	world.despawn(before_caster)
	var original_map := world.map
	var map := GameMap.new()
	add_child(map)
	map.build({"size": [640, 640], "mirror": false, "walls": [[288, 0, 1, 640]]}, false)
	world.map = map
	var behind := target_at(Vector2(440, 320))
	p = shot()
	p.global_position = Vector2(100, 320)
	p.through_walls = false
	p._fly(1.0 / 60.0)
	check(p.done and p.global_position.x == 288.0 and behind.hp == 1000.0,
		"a high-speed shot stops at a thin wall before any unit behind it")
	p = shot()
	p.global_position = Vector2(100, 320)
	p.through_walls = false
	p.target = behind
	p._fly(1.0 / 60.0)
	check(p.done and behind.hp == 1000.0, "homing ability shots cannot cross blocking terrain")
	world.map = original_map
	world.despawn(behind)
	map.queue_free()


func test_sight_clock() -> void:
	var fog := world.fog
	fog.sights = [[], []]
	world.time = 100.0
	fog.add_sight(0, Vector2(1000, 1000), 100, 2.0)
	world.time = 101.5
	check(fog._sights(0).size() == 1, "temporary vision lasts for simulation time")
	world.time = 102.0
	check(fog._sights(0).is_empty(), "temporary vision expires at its simulation deadline")


func test_audio_rng() -> void:
	seed(971)
	var expected := randf()
	seed(971)
	Sfx._cache.erase("hit")
	Sfx.stream("hit")
	check(randf() == expected, "synthesizing sound does not consume gameplay randomness")
	seed(971)
	var dummy := Champion.new()
	dummy.world = world
	dummy.puppet = true
	dummy.setup({"peer": 0, "team": 0, "character": "wynn", "pos": world.local_champion.global_position})
	world.unit_layer.add_child(dummy)
	check(randf() == expected, "render-only champion preparation does not consume gameplay randomness")
	dummy.queue_free()
