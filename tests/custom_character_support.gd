extends Node

var failed := false
var world: World
var caster: Champion
var target: Dummy


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[custom_character_support] " + message)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func ordnance(kind: String) -> bool:
	for entity in world.entities.values():
		if entity is MargulonOrd and entity.kind == kind:
			return true
	return false


func _ready() -> void:
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "margulon", "compact": "0"}
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null: return
	caster = world.local_champion
	check(Game.content_errors.is_empty(), "published packs load without unknown effects")
	if caster == null or caster.char_id != "margulon":
		check(false, "Margulon is selectable")
		get_tree().quit(1)
		return
	caster.rune_state = null
	caster.max_ranks()
	caster.teleport(Vector2(1440, 900))
	target = world.spawn("dummy", {"pos": Vector2(1740, 900), "hp": 1000000.0})
	await test_attacks()
	await test_margulon()
	check(Game.content_errors.is_empty(), "casts produce no content errors")
	print("[custom_character_support] ", "FAIL" if failed else "PASS")
	world.shutdown()
	await frames(2)
	get_tree().quit(int(failed))


func test_attacks() -> void:
	for id in ["g", "wynn", "hackan", "margulon", "lilly"]:
		check(Game.characters.has(id), id + " is selectable")
		var ch: Champion = caster if id == "margulon" else world.spawn("champion", {
			"peer": 9200 + world.entities.size(), "team": 0, "character": id, "name": id,
			"pos": Vector2(1640, 900)})
		ch.rune_state = null
		ch.max_ranks()
		ch.recompute_stats()
		var before := target.total_taken
		ch.perform_attack(target, 0.25)
		await frames(75)
		check(target.total_taken > before, id + " basic attack deals damage")
		if ch != caster:
			ch.teleport(Vector2(1100, 1100))
			ch.set_physics_process(false)


func test_margulon() -> void:
	caster.mana = caster.stats.max_mana
	var before := target.total_taken
	check(caster.cast("q", target.global_position, 0), "grenade casts")
	await frames(40)
	check(ordnance("grenade"), "grenade creates its synced entity")
	await frames(130)
	check(target.total_taken > before, "grenade explodes and deals damage")

	caster.mana = caster.stats.max_mana
	var enemy: Champion = world.spawn("champion", {"peer": 9901, "team": 1, "character": "sir_bonk",
		"name": "Lock target", "pos": caster.global_position + Vector2(300, 0)})
	enemy.set_physics_process(false)
	enemy.base_stats.max_hp = 1000000.0
	enemy.recompute_stats()
	enemy.hp = enemy.stats.max_hp
	check(caster.cast("w", enemy.global_position, enemy.net_id), "lock-on casts")
	await frames(60)
	check(enemy.hp < enemy.stats.max_hp, "lock-on fires damaging bursts")
	check(caster.cast("w", enemy.global_position, enemy.net_id), "lock-on can be ended")
	await frames(150)

	caster.mana = caster.stats.max_mana
	check(caster.cast("e", target.global_position, 0), "rocket aim starts")
	await frames(2)
	check(MargulonKit.e_mode(caster) == "aim", "rocket enters aim mode")
	caster.cursor_pos = caster.global_position + Vector2(0, -600)
	world.test_aim = caster.cursor_pos
	check(caster.cast("e", caster.cursor_pos, 0), "rocket launches")
	for i in 120:
		if ordnance("rocket"):
			break
		await frames(1)
	check(ordnance("rocket"), "rocket creates its synced entity")
	check(caster.cast("e", caster.cursor_pos, 0), "steered rocket detonates on recast")
	await frames(100)

	caster.mana = caster.stats.max_mana
	before = target.total_taken
	var enemy_hp := enemy.hp
	check(caster.cast("r", target.global_position, 0), "gunship casts")
	await frames(40)
	check(ordnance("gunship"), "gunship creates its synced entity")
	await frames(90)
	check(enemy.hp < enemy_hp or target.total_taken > before, "gunship fires damaging shots")
