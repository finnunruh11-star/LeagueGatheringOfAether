extends Node

const CENTER := Vector2(1440, 900)
const JELLY := "lantern_jelly"

var failed := false
var world: World
var fih: Champion
var ally: Champion
var edge: Champion
var foe: Dummy


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[fih] " + message)


func near(a: float, b: float) -> bool:
	return absf(a - b) <= 0.05


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "fih", "compact": "0", "fog": "0"}
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null:
		return
	if world.local_champion == null or world.local_champion.char_id != "fih":
		check(false, "Fih must be selectable")
		get_tree().quit(1)
		return
	fih = world.local_champion
	fih.max_ranks()
	fih.rune_state = null
	fih.base_stats.ability_power = 100.0
	fih.base_stats.hp_regen = 0.0
	fih.recompute_stats()
	fih.teleport(CENTER)
	ally = champion(9201, 0, CENTER + Vector2(150, 45))
	edge = champion(9202, 0, CENTER + Vector2(0, 300))
	foe = world.spawn("dummy", {"pos": CENTER + Vector2(285, 0), "hp": 10000.0})
	foe.set_physics_process(false)
	check(Game.content_errors.is_empty(), "character art and effects load: %s" % str(Game.content_errors))
	check(fih.sprite_info.clips.has_all(["idle", "run", "attack", "cast"]), "baked movement and action clips are available")
	var tex := Content.char_texture("fih", "projectile.png")
	check(tex != null and tex.get_size() == Vector2(1536, 112), "the projectile has twelve baked swim frames")
	check(fih.stats.crit_chance == -1.0 and near(fih.stats.heal_power, 0.2), "passive gives -100 percentage points crit and +20% heal power")
	check(near(BotKit.attack_damage(fih, foe), fih.stats.attack_damage), "bots do not read negative crit as an attack damage penalty")

	await test_jelly_and_tide()
	await test_q_and_e()
	print("[fih] ", "FAIL" if failed else "PASS")
	world.shutdown()
	await frames(2)
	get_tree().quit(int(failed))


func champion(peer: int, team: int, at: Vector2) -> Champion:
	var c: Champion = world.spawn("champion", {"peer": peer, "team": team, "character": "fih", "name": "Fih fixture", "pos": at})
	c.rune_state = null
	c.max_ranks()
	c.base_stats.max_hp = 3000.0
	c.recompute_stats()
	c.hp = c.stats.max_hp
	c.set_physics_process(false)
	return c


func test_jelly_and_tide() -> void:
	var spot := CENTER + Vector2(30, 0)
	fih.hp = 200.0
	ally.hp = 200.0
	edge.hp = 200.0
	foe.teleport(CENTER + Vector2(164, -30))
	fih.mana = fih.stats.max_mana
	check(fih.cast("w", spot, 0), "W casts at the chosen position")
	await frames(25)
	var jelly := Zone.owned(world, fih, JELLY)
	check(jelly != null, "W creates a stationary jellyfish")
	if jelly == null:
		return
	jelly.set_physics_process(false)
	var first := (380.0 + 0.34 * float(fih.stats.max_hp)) * 1.2
	var small := (200.0 + 0.17 * float(fih.stats.max_hp)) * 1.2
	var opening := 70.0 + 0.14 * float(fih.stats.ability_power)
	var pulse := 14.0 + 0.045 * float(fih.stats.ability_power)
	check(jelly.global_position.is_equal_approx(spot) and jelly.tex != null, "the jellyfish marker is centered on the cast point")
	check(near(foe.total_taken, opening), "opening wave deals its rank 5 base damage plus 14%% AP (got %.2f, expected %.2f)" % [foe.total_taken, opening])
	check(near(ally.hp, 200.0 + first) and near(edge.hp, ally.hp), "opening wave heals champions out to its larger radius")
	jelly._physics_process(1.0)
	check(near(foe.total_taken, opening), "no periodic damage before the first two-second interval")
	jelly._physics_process(1.0)
	check(near(foe.total_taken, opening + pulse), "small wave deals its rank 5 base damage plus 4.5%% AP (got %.2f, expected %.2f)" % [foe.total_taken, opening + pulse])
	check(near(ally.hp, 200.0 + first + small) and near(edge.hp, 200.0 + first), "small wave heals within its smaller radius")

	var other_ctx := ally._make_ctx(ally.base_ability("w"), CENTER + Vector2(0, 620), 0)
	Effects.run(ally.base_ability("w").effects, other_ctx)
	var other := Zone.owned(world, ally, JELLY)
	check(other != null and other != jelly, "two Fih players each own their own jellyfish")
	if other != null:
		other.life = 6.75
		other.set_physics_process(false)
	jelly.life = 8.0
	var remaining_tick := jelly.tick
	var before := foe.total_taken
	var ally_before := ally.hp
	check(fih.cast("r", CENTER, 0), "R casts with an active jellyfish")
	await frames(24)
	check(jelly.global_position.is_equal_approx(spot) and near(jelly.life, 0.0), "R refreshes the original jellyfish in place")
	check(near(jelly.tick, remaining_tick) and near(foe.total_taken, before) and near(ally.hp, ally_before), "R preserves pulse cadence without repeating the opening wave")
	check(other != null and near(other.life, 6.75), "R does not refresh another player's jellyfish")
	var replica := Zone.new()
	replica.setup({"pos": spot, "team": 0, "id": JELLY})
	replica.life = 8.0
	replica.apply_net_state(jelly.net_state())
	check(near(replica.life, 0.0), "the refreshed duration reaches a replica")
	replica.free()

	jelly._physics_process(remaining_tick + 0.01)
	check(near(foe.total_taken, before + pulse), "the refreshed jellyfish keeps pulsing using W's stats")
	jelly._physics_process(8.5 - jelly.life + 0.01)
	check(Zone.owned(world, fih, JELLY) == null, "the jellyfish expires after the refreshed duration")
	if other != null:
		world.despawn(other)

	edge.teleport(CENTER + Vector2(0, 505))
	foe.teleport(CENTER + Vector2(425, 0))
	fih.hp = 200.0
	ally.hp = 200.0
	edge.hp = 200.0
	var tide_heal := (110.0 + 0.12 * float(fih.stats.max_hp)) * 1.2
	before = foe.total_taken
	fih.perform_attack(foe, 0.2)
	var fish: Projectile
	for entity in world.entities.values():
		if entity is Projectile and entity.source == fih:
			fish = entity
	check(fish != null and fish.look.is_valid() and fish.tex != null and fish.radius == 17.0, "R launches an empowered water fish")
	# An attack fired during High Tide stays empowered while it travels.
	fih._update_statuses(8.01)
	fih.recompute_stats()
	await frames(30)
	check(near(foe.total_taken - before, fih.stats.attack_damage + 0.022 * fih.stats.max_hp), "empowered attack adds 2.2% max HP as damage")
	check(near(fih.hp, 200.0 + tide_heal) and near(ally.hp, fih.hp) and near(edge.hp, 200.0), "empowered hits heal Fih and nearby allies only")
	before = foe.total_taken
	ally_before = ally.hp
	fih.perform_attack(foe, 0.2)
	await frames(30)
	check(near(foe.total_taken - before, fih.stats.attack_damage) and near(ally.hp, ally_before), "attacks launched after High Tide are normal")

	fih.cooldowns.r = 0.0
	fih.mana = fih.stats.max_mana
	check(fih.cast("r", CENTER, 0), "R can also be cast without W")
	await frames(24)
	check(Zone.owned(world, fih, JELLY) == null, "R does not recreate an expired jellyfish")
	foe.add_status({"type": "invulnerable", "id": "test_invulnerable", "time": 2.0}, null, "test_invulnerable")
	ally_before = ally.hp
	fih.perform_attack(foe, 0.2)
	await frames(30)
	check(near(ally.hp, ally_before), "a blocked attack does not heal allies")
	foe.remove_status_id("test_invulnerable")
	fih._update_statuses(8.01)
	fih.recompute_stats()

	var w: Dictionary = fih.base_ability("w")
	Effects.run(w.effects, fih._make_ctx(w, spot, 0))
	var old := Zone.owned(world, fih, JELLY)
	var new_spot := CENTER - Vector2(250, 0)
	Effects.run(w.effects, fih._make_ctx(w, new_spot, 0))
	var replacement := Zone.owned(world, fih, JELLY)
	check(old != null and old.is_queued_for_deletion() and replacement != null and replacement.global_position.is_equal_approx(new_spot),
		"recasting W replaces the original jellyfish instead of stacking zones")
	world.despawn(replacement)


func test_q_and_e() -> void:
	var blocker := champion(9203, 1, CENTER + Vector2(320, 0))
	blocker.base_stats.magic_resist = 0.0
	blocker.recompute_stats()
	foe.teleport(CENTER + Vector2(520, 0))
	var hp := blocker.hp
	var gone := foe.total_taken
	fih.mana = fih.stats.max_mana
	check(fih.cast("q", foe.global_position, 0), "Q casts down a line")
	await frames(30)
	var ap: float = fih.stats.ability_power
	check(near(hp - blocker.hp, 1500.0 + 4.5 * ap), "Q deals 1500 base damage plus 450%% AP at rank 5 (got %.2f)" % (hp - blocker.hp))
	check(blocker.has_status("slow") and near(foe.total_taken, gone), "Q slows the first champion and stops there")
	ally.teleport(CENTER + Vector2(340, 100))
	edge.teleport(CENTER + Vector2(350, -100))
	ally.hp = 100.0
	edge.hp = 300.0
	var start := fih.global_position
	check(fih.cast("e", start + Vector2(240, 0), 0), "E casts toward the cursor")
	await frames(24)
	ally._update_statuses(0.0)
	edge._update_statuses(0.0)
	check(near(fih.global_position.distance_to(start), 240.0), "E moves exactly 240 units on open ground")
	check(near(fih.shield, (70.0 + 0.15 * ap) * 1.2) and near(ally.shield, (105.0 + 0.22 * ap) * 1.2) and near(edge.shield, 0.0),
		"E shields Fih and the lowest-health ally, using heal and shield power (got %.2f / %.2f / %.2f)" % [fih.shield, ally.shield, edge.shield])
