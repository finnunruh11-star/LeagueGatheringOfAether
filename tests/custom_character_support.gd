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
	await test_roster()
	await test_attacks()
	await test_margulon()
	check(Game.content_errors.is_empty(), "casts produce no content errors")
	print("[custom_character_support] ", "FAIL" if failed else "PASS")
	world.shutdown()
	await frames(2)
	get_tree().quit(int(failed))


func test_roster() -> void:
	for id in ["ava", "clorinde", "darkrai", "ember", "fih", "g", "gizmo", "hackan", "honk_lord",
			"leg", "lilly", "link", "margulon", "maul", "mender", "nad", "null", "prism_gauge",
			"shadowsniper", "sion", "sniff", "wynn", "yareli", "zeri"]:
		check(Game.characters.has(id), id + " is selectable")
	if not Game.characters.has("maul") or not Game.characters.has("leg"):
		return
	var maul: Champion = world.spawn("champion", {"peer": 9181, "team": 0, "character": "maul",
		"pos": Vector2(1100, 1100)})
	var leg: Champion = world.spawn("champion", {"peer": 9182, "team": 0, "character": "leg",
		"pos": Vector2(1100, 1200)})
	var enemy: Champion = world.spawn("champion", {"peer": 9183, "team": 1, "character": "honk_lord",
		"pos": Vector2(1100, 1300)})
	maul.rune_state = null
	maul.max_ranks()
	maul.recompute_stats()
	check(maul.stats.size > 1.0 and maul.stats.attack_range > maul.base_stats.attack_range,
		"Maul's stats increase her size and attack range")
	check(maul.cast("w", maul.global_position, 0), "Maul's immunity stance casts")
	await frames(2)
	maul.add_status({"type": "stun", "time": 1.0}, enemy)
	maul.knockback(Vector2(100, 0), 0.5)
	check(not maul.has_status("stun") and maul.forced == null, "Maul's stance blocks stuns and displacement")
	leg.rune_state = null
	var base_hp := float(leg.base_stats.max_hp)
	leg._level_up()
	check(is_equal_approx(leg.base_stats.max_hp, base_hp + float(leg.def.per_level.max_hp)),
		"Leg gains its full linear per-level stats")
	LegKit._set_aura(leg, 60.0)
	leg.recompute_stats()
	leg.add_status({"type": "stun", "time": 1.0}, enemy)
	check(leg.crowd_control_immune() and not leg.has_status("stun"), "Leg's aura grants crowd-control immunity")
	leg.max_ranks()
	LegKit._set_aura(leg, 0.0)
	leg.teleport(Vector2(400, 1450))
	enemy.teleport(Vector2(650, 1450))
	enemy.base_stats.max_hp = 100000.0
	enemy.recompute_stats()
	enemy.hp = enemy.stats.max_hp
	var hp_before := enemy.hp
	check(leg.cast("e", enemy.global_position, enemy.net_id), "Leg's kick casts outside its jump")
	await frames(120)
	check(enemy.hp < hp_before, "Leg's kick damages its target (leg %s, enemy %s, forced %s, casting %s)" % [
		leg.global_position, enemy.global_position, leg.forced, leg.casting])
	leg.teleport(Vector2(400, 1450))
	enemy.teleport(Vector2(650, 1450))
	LegKit._set_aura(leg, 81.0)
	hp_before = enemy.hp
	check(leg.cast("r", enemy.global_position, enemy.net_id), "Leg's beam casts with enough aura")
	await frames(60)
	check(enemy.hp < hp_before, "Leg's beam damages its target")
	for ch in [maul, leg, enemy]:
		world.champions.erase(ch.peer)
		world.despawn(ch)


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
	var enemy: Champion = world.spawn("champion", {"peer": 9901, "team": 1, "character": "honk_lord",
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
