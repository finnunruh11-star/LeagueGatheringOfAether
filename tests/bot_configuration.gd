extends Node

var failed := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[bot_configuration] " + message)


func _ready() -> void:
	Game.prefs.compact_textures = false
	Game.start_practice()
	Game.set_map("rift")
	Game._apply_change(1, "character", "sion")
	var levels := ["brick", "normal", "scripting"]
	var positions := ["top", "mid", "jungle"]
	var peers := []
	for i in levels.size():
		var previous := Game.players.keys()
		Game.add_bot(i % 2, levels[i])
		var added := Game.players.keys().filter(func(id): return not previous.has(id))
		check(added.size() == 1, "adding a bot produces one lobby player")
		if added.is_empty():
			continue
		var peer: int = added[0]
		peers.append(peer)
		Game._apply_change(peer, "character", "g" if i == 1 else "sion")
		Game.request_change("position", positions[i], peer)
		var definition: Dictionary = Game.players[peer]
		check(definition.difficulty == levels[i] and definition.position == positions[i]
			and not definition.has("personality"), "bots retain selected lane/intelligence without a personality field")
	add_child(load("res://scenes/main.tscn").instantiate())
	Game.start_match()
	var world: World = await TestMatch.ready(self)
	check(world != null, "the configured bot match starts")
	if world != null:
		await get_tree().physics_frame
		await get_tree().physics_frame
		world.started = false
		for i in peers.size():
			var bot: Champion = world.champions.get(peers[i])
			check(bot != null and bot.bot_difficulty == levels[i] and bot.bot_position == positions[i],
				"lane and intelligence survive lobby-to-match spawning")
			if bot != null:
				check(bot.brain != null and bot.brain.difficulty == levels[i],
					"each intelligence level initializes its actual AI preset")
		var bot: Champion = world.champions.get(peers.back())
		var target: Champion = world.champions.get(peers[1])
		if bot != null and bot.brain != null and target != null:
			bot.brain.cfg = bot.brain.cfg.duplicate(true)
			bot.brain.cfg.dodge = 0.0
			bot.brain.atk = target
			bot.brain.stand = bot.global_position + Vector2(100, 0)
			bot.attack_target = target
			bot.attack_starting = true
			bot.winding_attack = target
			bot.windup_left = 0.2
			bot.brain._micro()
			check(bot.attack_target == target and bot.attack_starting and bot.move_goal == null,
				"micro movement never abandons an attack already winding up")
			bot.brain.atk = null
			bot.brain._apply()
			check(bot.attack_target == target and bot.attack_starting,
				"normal and brick execution preserve an attack when the next decision changes targets")
			bot.cancel_attack_windup(true)
			bot.brain.mode = "lane"
			bot.brain.receive_ping("retreat", bot.global_position)
			bot.brain._follow_team_ping()
			check(bot.brain.mode == "retreat" and bot.brain.atk == null
				and bot.brain.stand == world.map.spawn_point(bot.team), "nearby retreat pings override the bot's movement plan")
		var tower: Tower = world.structures.filter(func(t): return t.team == 0 and not t.is_nexus and not t.is_inhibitor)[0]
		var cannon: Minion = world.spawn("minion", {"team": 0, "pos": tower.global_position - Vector2(150, 0),
			"type": "siege", "lane": 0})
		cannon.lane = PackedVector2Array([tower.global_position, tower.global_position + Vector2(500, 0)])
		cannon.think_t = 100.0
		cannon.teleport(tower.global_position - Vector2(tower.pathing_radius() + cannon.pathing_radius() + 1.0, 0))
		cannon._think(0.01)
		check(cannon.wp == 1, "a cannon advances past a lane waypoint inside an allied tower's collision body")
		cannon.wp = 0
		tower.dead = true
		cannon._think(0.01)
		check(cannon.wp == 1, "a cannon also clears the persistent terrain footprint of a destroyed allied tower")
		tower.dead = false
		var c := world.local_champion
		c.ranks.q = 1
		c.cooldowns.q = 0.0
		c.recovery_lock = 0.6
		var queued_ability: Dictionary = c.active_ability("q").duplicate(true)
		queued_ability.cancels_attacks = false
		queued_ability.buffer = 0.25
		c._buffer_cast(queued_ability, "q", c.global_position, 0, false, false, Vector2.INF)
		check(c._buffered != null and float(c._buffered.until) > world.time + 0.6,
			"an available spell survives an attack recovery longer than the default cast buffer")
		var old_time := world.time
		world.time += 0.65
		c.recovery_lock = 0.0
		c._think(0.0)
		check(c._buffered == null and c.sion.action == SionKit.SMASH,
			"the buffered Sion spell actually executes once its own recovery ends")
		c.sion.interrupt_smash()
		c.sion.q_lock = 0.3
		c.ranks.e = 1
		c.cooldowns.e = 0.0
		check(not c.cast("e", c.global_position + Vector2(100, 0), 0) and c._buffered != null,
			"Sion queues an available E pressed during Q release lock")
		world.time += 0.3
		c.sion.q_lock = 0.0
		c._think(0.0)
		check(c._buffered == null and c.cooldowns.e > 0.0,
			"the E queued during Sion Q lock executes after the lock ends")
		world.time = old_time
		c._buffered = null
		c.cooldowns.q = 10.0
		c._buffer_cast(queued_ability, "q", c.global_position, 0, false, false, Vector2.INF)
		check(c._buffered == null, "long cooldowns are not silently queued for later")
		var old_fog_enabled := world.fog.enabled
		world.fog.enabled = false
		for peer in peers:
			var fighter: Champion = world.champions[peer]
			var victim: Dummy = world.spawn("dummy", {"team": 1 - fighter.team,
				"pos": fighter.global_position + Vector2(80, 0)})
			var before := victim.hp
			fighter.cancel_attack_windup(true)
			fighter.recovery_lock = 0.0
			fighter.attack_cd = 0.0
			fighter.brain.atk = victim
			fighter.brain.stand = fighter.global_position
			if fighter.brain.difficulty == "scripting":
				fighter.brain._micro()
			else:
				fighter.brain._apply()
			fighter._act(0.01)
			fighter._act(fighter.windup_left + 0.01)
			check(victim.hp < before, fighter.char_id + " " + fighter.bot_difficulty + " bot lands a real melee attack")
			fighter.attack_target = null
			fighter.brain.atk = null
			world.despawn(victim)
		var camp_pos: Vector2 = world.jungle.camps[0].pos
		var summon: Summon = world.spawn("summon", {"team": 0, "owner": c.net_id, "pos": camp_pos + Vector2(100, 0)})
		var monster: Monster = world.spawn("monster", {"kind": "murk_wolf", "camp": 0, "pos": camp_pos})
		world.jungle.camps[0].alive.append(monster)
		monster.take_damage(1.0, summon, "true", {"raw": true})
		check(monster.attack_target == summon and world.jungle.next_target(monster) == summon,
			"jungle monsters retaliate against the summon that hit them, not its owner")
		var minion: Minion = world.spawn("minion", {"team": 1, "pos": camp_pos, "type": "melee", "lane": 0})
		minion._think(0.1)
		check(minion._acquirable(summon) and minion.attack_target == summon,
			"enemy minions acquire and attack nearby non-ward summons")
		world.fog.enabled = old_fog_enabled
		world._receive_team_ping("assist", c.global_position, "", "", 8401)
		var markers := world.pings.markers.size()
		world.toggle_mute(8401)
		world._receive_team_ping("assist", c.global_position, "", "", 8401)
		check(world.pings.markers.size() == markers, "muted players cannot add ping markers")
		world.toggle_mute(8401)
		world._receive_team_ping("assist", c.global_position, "", "", 8401)
		check(world.pings.markers.size() == markers + 1, "unmuting restores ping markers")
		world.shutdown()
	print("[bot_configuration] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
