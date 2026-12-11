extends Node

var world: World
var player: Champion
var enemy: Champion
var failed := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[rift_objectives] " + message)


func _ready() -> void:
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline.merge({"auto": "practice", "map": "rift", "char": "wynn", "compact": "0"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	for i in 36:
		await get_tree().physics_frame
	world = Game.world
	world.started = false
	player = world.local_champion
	player.rune_state = null
	player.cancel_attack_windup(true)
	player.recovery_lock = 0.0
	player.stats.damage_mult = 1.0
	enemy = world.spawn("champion", {"peer": 9407, "team": 1, "character": "g", "name": "Enemy", "pos": Vector2(7000, 7000)})
	test_pit()
	test_eye()
	test_siege_rewards()
	test_souls()
	test_baron_reductions()
	test_herald_gaze()
	test_airborne()
	test_descriptors()
	world.shutdown()
	print("[rift_objectives] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_pit() -> void:
	var j := Jungle.new(world)
	world.jungle = j
	var pit: Dictionary = {}
	for camp in j.camps:
		if camp.kind == "baron":
			pit = camp
	check(not pit.is_empty() and float(pit.next) == 360.0, "grubs occupy the Baron pit at six minutes")
	world.time = 360.0
	j._spawn(pit)
	check(pit.alive.size() == 3 and pit.alive[0].kind_id == "void_grub", "first wave contains three grubs")
	var survivor: Monster = pit.alive[1]
	survivor.hp -= 300.0
	var old_hp := survivor.hp
	pit.alive[0].die(player)
	check(survivor.hp > old_hp and survivor.stats.max_hp > survivor.base_stats.max_hp, "a grub death heals survivors with temporary excess health")
	for grub in pit.alive.duplicate():
		grub.die(player)
	check(j.grub_stacks[player.team] == 3 and is_equal_approx(pit.next, 600.0), "grubs give persistent team stacks and one shared respawn timer")
	world.time = 600.0
	j._spawn(pit)
	for grub in pit.alive.duplicate():
		grub.die(player)
	check(j.grub_stacks[player.team] == 6 and is_inf(pit.next), "second wave is the last")
	world.time = 825.0
	j._tick_pit()
	check(j.pit_phase == "herald" and pit.next == 840.0, "Herald replaces grubs at fourteen minutes")
	world.time = 840.0
	j._spawn(pit)
	check(pit.alive.size() == 1 and pit.alive[0].kind_id == "rift_herald", "Herald spawns alone")
	world.time = 1185.0
	j._tick_pit()
	check(j.pit_phase == "baron" and pit.alive.is_empty() and pit.next == 1200.0, "Herald leaves before Baron")
	world.time = 1200.0
	j._spawn(pit)
	check(pit.alive.size() == 1 and pit.alive[0].kind_id == "baron", "Baron occupies the shared pit")


func test_eye() -> void:
	var j := world.jungle
	world.time = 900.0
	player.teleport(Vector2(7000, 7000))
	j.eyes[player.net_id] = 1000.0
	check(j.eye_available(player) and is_equal_approx(j.eye_remaining(player), 100.0), "eye availability tracks its deadline")
	var snapshot := j.state()
	var replica := Jungle.new(world)
	replica.apply_state(snapshot)
	check(replica.eye_available(player) and replica.grub_stacks == j.grub_stacks, "objective state replicates eye and stacks")
	check(not j.use_eye(player, Vector2.INF) and j.eye_available(player), "invalid placement does not consume eye")
	var charges := player.trinket_charges
	player.trinket_charges = 0
	world.started = true
	world._cast("t", player.global_position)
	world.started = false
	player.trinket_charges = charges
	check(j.eye_available(player), "trinket starts the channel without consuming the eye")
	check(j.eye_channel_remaining(player) > 0.0, "channel deadline is visible to the HUD")
	var channel_replica := Jungle.new(world)
	channel_replica.apply_state(j.state())
	check(channel_replica.eye_channel_remaining(player) > 0.0, "channel deadline replicates")
	j.command(player, "move", [player.global_position + Vector2.RIGHT * 100.0])
	check(j.eye_available(player) and j.eye_channel_remaining(player) == 0.0, "movement cancels without consuming the eye")
	check(j.use_eye(player, player.global_position), "eye can be retried after cancellation")
	player.add_status({"type": "stun", "time": 0.5}, enemy, "test_eye_stun")
	j._tick_eye()
	check(j.eye_available(player) and j.eye_channel_remaining(player) == 0.0, "crowd control interrupts the channel")
	player.cleanse(true)
	j.eye_combat[player.net_id] = world.time + 3.0
	check(not j.use_eye(player, player.global_position), "recent non-minion combat prevents casting")
	world.time += 3.0
	check(j.use_eye(player, player.global_position), "eye can channel after combat lockout")
	world.time += Jungle.EYE_CAST_TIME
	j._tick_eye()
	check(not j.eye_available(player) and j.eye_channel_remaining(player) == 0.0, "completed channel consumes the eye")
	var herald_count := 0
	for unit in world.units:
		if unit is SiegeHerald:
			herald_count += 1
	check(herald_count == 0, "Herald is not spawned until the eye finishes opening")
	world.time += Jungle.HERALD_SUMMON_TIME
	world._run_scheduled()
	var herald: SiegeHerald
	for unit in world.units:
		if unit is SiegeHerald and unit.team == player.team:
			herald = unit
	check(herald != null and j.ride(herald, player), "an ally can mount their summoned Herald")
	check(not j.ride(herald, enemy), "enemy cannot ride Herald")
	if herald != null:
		check(herald.command_from(player, "move", [player.global_position + Vector2.UP * 300.0]), "rider can steer")
		herald._finish_charge(false)
		check(not j.riders.has(player.net_id), "ejection releases the rider")
	j.eyes[player.net_id] = world.time + 1.0
	player.dead = true
	world.time += 1.0
	j._tick_eye()
	check(not j.eyes.has(player.net_id), "expiration auto-consumes an eye even while dead")
	player.dead = false
	world.time += Jungle.HERALD_SUMMON_TIME
	world._run_scheduled()
	var fountain_herald := false
	for unit in world.units:
		if unit is SiegeHerald and unit.global_position.distance_to(world.map.spawn_point(player.team)) < 1.0:
			fountain_herald = true
	check(fountain_herald, "expired eye summons at the dead holder's fountain")


func test_souls() -> void:
	var j := world.jungle
	player.teleport(Vector2(7000, 7000))
	enemy.teleport(Vector2(7100, 7000))
	enemy.hp = enemy.stats.max_hp
	j.soul[player.team] = "infernal"
	var before := enemy.hp
	enemy.take_damage(10.0, player, "true", {"attack": true})
	var first := before - enemy.hp
	before = enemy.hp
	enemy.take_damage(10.0, player, "true", {"attack": true})
	check(first > before - enemy.hp + 20.0, "infernal explosion procs once and respects cooldown")
	j.soul[player.team] = "mountain"
	world.time += 10.0
	j._auras()
	check(not player.find_status("mountain_soul_shield").is_empty(), "mountain creates its out-of-combat shield")
	j.soul[player.team] = "ocean"
	enemy.take_damage(1.0, player, "true", {"attack": true})
	check(player.statuses.any(func(s): return str(s.get("key", "")) == "ocean_soul"), "ocean damage grants regeneration")
	j.soul[player.team] = "hextech"
	enemy.take_damage(1.0, player, "true", {"attack": true})
	check(enemy.statuses.any(func(s): return str(s.get("key", "")) == "hextech_soul"), "hextech damage slows enemies")
	j.soul[player.team] = "chemtech"
	player.hp = player.stats.max_hp * 0.4
	j._auras()
	check(player.statuses.any(func(s): return str(s.get("key", "")) == "chemtech_soul"), "chemtech activates at low health")


func test_siege_rewards() -> void:
	var j := world.jungle
	var tower: Tower
	for candidate: Tower in world.structures:
		if candidate.team != player.team and not candidate.dead and not candidate.is_protected() and not candidate.is_inhibitor and not candidate.is_nexus:
			tower = candidate
			break
	check(tower != null, "an exposed enemy turret is available")
	if tower == null:
		return
	tower.take_damage(30.0, player, "physical", {"attack": true})
	var token := "%d:%d" % [player.net_id, tower.net_id]
	check(j.grub_cooldowns.has(token) and j.grub_mites.has(player.net_id), "six stacks schedule structure burn and voidmites")
	var before := tower.hp
	j._grub_tick(player.net_id, tower.net_id, 12.0, token, int(j.grub_cooldowns[token]))
	check(is_equal_approx(tower.hp, before), "turret backdoor protection blocks grub true damage without minions")
	world.spawn("minion", {"team": player.team, "pos": tower.global_position + Vector2(220.0, 0.0), "type": "melee", "lane": tower.lane})
	j._grub_tick(player.net_id, tower.net_id, 12.0, token, int(j.grub_cooldowns[token]))
	check(tower.hp < before, "grub burn damages the turret with an allied minion nearby")
	var count := 0
	for unit in world.units:
		if unit is Summon and unit.display_name == "Voidmite" and unit.team == player.team:
			count += 1
	check(count == 2, "six stacks spawn two allied voidmites")
	j.on_damage(tower, player, {"attack": true})
	var again := 0
	for unit in world.units:
		if unit is Summon and unit.display_name == "Voidmite" and unit.team == player.team:
			again += 1
	check(again == count, "mite spawning respects its cooldown")


func test_baron_reductions() -> void:
	world.time = 1200.0
	world.jungle.soul = ["", ""]
	var melee: Minion = world.spawn("minion", {"team": 1 - player.team, "pos": Vector2(7000, 7000), "type": "melee", "lane": 0})
	var attacker: Minion = world.spawn("minion", {"team": player.team, "pos": Vector2(7000, 7000), "type": "melee", "lane": 0})
	melee.add_status({"type": "buff", "id": "baron_aura", "add": {}, "mult": {}, "time": 10.0}, null, "baron_aura")
	var before := melee.hp
	melee.take_damage(100.0, player, "true")
	check(is_equal_approx(before - melee.hp, 50.0), "Baron melee takes half champion damage at 20 minutes")
	before = melee.hp
	melee.take_damage(100.0, attacker, "true")
	check(is_equal_approx(before - melee.hp, 15.0), "Baron melee reduces minion damage by 85 percent")
	before = melee.hp
	melee.take_damage(100.0, player, "true", {"aoe": true})
	check(is_equal_approx(before - melee.hp, 42.5), "area reduction stacks with champion reduction")
	melee.add_status({"type": "shield", "id": "test_shield", "amount": 20.0, "time": 10.0}, melee, "test_shield")
	before = melee.hp
	melee.take_damage(100.0, player, "true")
	check(is_equal_approx(before - melee.hp, 30.0), "Baron reduction happens before shields")
	melee.remove_status_id("baron_aura")
	before = melee.hp
	melee.take_damage(100.0, player, "true")
	check(is_equal_approx(before - melee.hp, 100.0), "damage returns to normal after aura ends")


func test_herald_gaze() -> void:
	var herald: Monster = world.spawn("monster", {"kind": "rift_herald", "pos": Vector2(7000, 7000), "camp": -1})
	herald.on_attack_hit(player)
	var before := herald.hp
	herald.take_damage(100.0, player, "true")
	check(is_equal_approx(before - herald.hp, 50.0), "Herald Gaze halves the last attacked enemy's damage")
	before = herald.hp
	herald.take_damage(100.0, enemy, "true")
	var other_damage := 100.0 * float(enemy.stats.damage_mult)
	check(is_equal_approx(before - herald.hp, other_damage), "Herald Gaze does not affect other attackers")
	herald.on_attack_hit(enemy)
	before = herald.hp
	herald.take_damage(100.0, enemy, "true")
	check(is_equal_approx(before - herald.hp, other_damage * 0.5), "Herald Gaze halves the new target's damage")
	before = herald.hp
	herald.take_damage(100.0, player, "true")
	check(is_equal_approx(before - herald.hp, 100.0), "Herald Gaze follows the latest attack target")
	herald.start_reset()
	check(herald.gaze_target_id == 0, "reset clears Herald Gaze")


func test_airborne() -> void:
	var herald: SiegeHerald = world.spawn("siege_herald", {"team": player.team, "pos": Vector2(7000, 7000), "owner": player.net_id})
	enemy.teleport(Vector2(7100, 7000))
	enemy.dead = false
	enemy.hp = enemy.stats.max_hp
	enemy.cleanse()
	herald._charge_hit(enemy)
	check(enemy.forced != null and not enemy.forced.dash and (enemy._compute_flags() & Unit.F_AIR) != 0, "ridden Herald applies an airborne state")
	check(not enemy.can_move() and not enemy.can_attack(), "airborne target cannot move or attack")
	enemy.cleanse(true)
	check(enemy.forced != null, "cleanse cannot remove a knockup")
	enemy._end_forced()
	enemy.add_status({"type": "unstoppable", "time": 2.0}, enemy, "test_unstoppable")
	herald._charge_hit(enemy)
	check(enemy.forced == null, "unstoppable prevents the knockup")
	enemy.cleanse()


func test_descriptors() -> void:
	var j := world.jungle
	j.soul[player.team] = "hextech"
	j.grub_stacks[player.team] = 5
	j.give_buff(player, "baron")
	j.eyes[player.net_id] = world.time + 100.0
	var descriptors := j.objective_statuses(player)
	check(descriptors.any(func(d): return d.id == "dragon_soul" and d.icon == "dragon_soul_hextech" and d.remaining == -1.0), "soul descriptor exposes its element and icon key")
	check(descriptors.any(func(d): return d.id == "hand_of_baron" and d.remaining > 0.0), "Baron descriptor exposes its remaining duration")
	check(descriptors.any(func(d): return d.id == "touch_of_the_void" and d.stacks == 5), "grub descriptor exposes stacks")
	check(descriptors.any(func(d): return d.id == "eye_of_the_herald" and d.remaining > 0.0), "eye descriptor exposes its deadline")
