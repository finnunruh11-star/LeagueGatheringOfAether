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
		Game.request_change("position", positions[i], peer)
		var definition: Dictionary = Game.players[peer]
		check(definition.difficulty == levels[i] and definition.position == positions[i]
			and not definition.has("personality"), "bots retain selected lane/intelligence without a personality field")
	add_child(load("res://scenes/main.tscn").instantiate())
	Game.start_match()
	for i in 90:
		await get_tree().physics_frame
	var world: World = Game.world
	check(world != null, "the configured bot match starts")
	if world != null:
		for i in peers.size():
			var bot: Champion = world.champions.get(peers[i])
			check(bot != null and bot.bot_difficulty == levels[i] and bot.bot_position == positions[i],
				"lane and intelligence survive lobby-to-match spawning")
			if bot != null:
				check(bot.brain != null and bot.brain.difficulty == levels[i],
					"each intelligence level initializes its actual AI preset")
		world.shutdown()
	print("[bot_configuration] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
