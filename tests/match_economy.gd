extends Node

var world: World
var a: Champion
var b: Champion
var enemy: Champion
var failed := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[match_economy] " + message)


func close(actual: float, expected: float, message: String) -> void:
	check(is_equal_approx(actual, expected), "%s: got %.4f, expected %.4f" % [message, actual, expected])


func minion(team := 1, pos := Vector2(3000, 10000)) -> Minion:
	var m: Minion = world.spawn("minion", {"team": team, "pos": pos, "type": "melee", "lane": 0})
	m.base_stats.attack_damage = 0.0
	m.base_stats.hp_regen = 0.0
	m.recompute_stats()
	m.gold_value = 100.0
	return m


func reset() -> void:
	world.economy = MatchEconomy.new(world)
	world.time = 400.0
	for c: Champion in [a, b, enemy]:
		c.gold = 0.0
		c.xp = 0.0
		c.dead = false
		c.forced = null
		c.flags = 0
		c.level = 1
		c.stats.attack_damage = 100.0
		c.stats.attack_range = 550.0
		c.stats.crit_chance = 0.0
		c.stats.damage_mult = 1.0
		c.rune_state = null
		c.damagers.clear()
		c.last_champion_hit = null
		c.last_champion_hit_time = -100.0
		c.last_champion_damage_at = -100.0
		c.supporters.clear()
		c.statuses.clear()
		c.hp = c.stats.max_hp
		c.set_meta("no_revive", true)
		c.teleport(Vector2(3000, 10000))
		world.economy.record(c)


func _ready() -> void:
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline.merge({"auto": "practice", "map": "rift", "char": "wynn", "compact": "0"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	for i in 36:
		await get_tree().physics_frame
	world = Game.world
	a = world.local_champion
	b = world.spawn("champion", {"peer": 9401, "team": 0, "character": "g", "name": "Ally",
		"pos": Vector2(3000, 10000)})
	enemy = world.spawn("champion", {"peer": 9402, "team": 1, "character": "hackan", "name": "Enemy",
		"pos": Vector2(3000, 10000)})
	world.started = false
	test_minion_gold()
	test_preview()
	test_experience()
	test_plates()
	test_bounties()
	test_assist_credit()
	test_objectives()
	await screenshots()
	world.shutdown()
	print("[match_economy] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_minion_gold() -> void:
	reset()
	var m := minion()
	m.take_damage(1.0, a, "true", {"raw": true})
	m.take_damage(1.0, b, "true", {"raw": true})
	world.time += 0.5
	m.die()
	close(a.gold, 0, "older assister does not get gold")
	close(b.gold, 90, "latest damage qualifies at the exact half-second boundary")
	check(a.cs == 0 and b.cs == 0, "assistance does not invent last hits")
	reset()
	m = minion()
	m.take_damage(1.0, b, "true", {"raw": true})
	world.time += 0.501
	m.die()
	close(a.gold, 25, "expired assist falls back to a split pool")
	close(b.gold, 25, "half of the bounty, not half per champion")
	reset()
	m = minion()
	m.take_damage(1.0, b, "true", {"raw": true})
	m.die(a)
	close(a.gold, 100, "actual last hit gets the full bounty")
	m.die(a)
	close(a.gold, 100, "a repeated death callback cannot duplicate gold")
	close(b.gold, 0, "actual last hit suppresses both assist and nearby rewards")
	reset()
	m = minion()
	a.teleport(m.global_position + Vector2(2000, 0))
	var p: Projectile = world.spawn("projectile", {"pos": a.global_position, "team": 0})
	p.init_attack(a, m, 100.0, 100.0)
	world.time += 1.0
	m.die()
	close(a.gold, 90, "an attack in flight qualifies beyond half a second and beyond nearby-gold range")
	close(b.gold, 0, "pending attack suppresses the nearby pool")
	reset()
	m = minion()
	p = world.spawn("projectile", {"pos": a.global_position, "team": 0})
	p.init_attack(a, m, 100.0, 100.0)
	m.take_damage(1.0, b, "true", {"raw": true})
	m.die()
	close(b.gold, 90, "later damage supersedes an earlier projectile")
	reset()
	m = minion()
	p = world.spawn("projectile", {"pos": a.global_position, "team": 0})
	p.init_attack(a, m, 100.0, 100.0)
	p.reflect(enemy, Vector2.LEFT)
	a.teleport(m.global_position + Vector2(701, 0))
	m.die()
	close(a.gold, 0, "reflected attack no longer qualifies and 701 is out of default range")
	close(b.gold, 50, "remaining nearby champion receives only the half pool")
	reset()
	m = minion()
	a.stats.attack_range = 750.0
	a.teleport(m.global_position + Vector2(850, 0))
	b.teleport(m.global_position + Vector2(701, 0))
	m.die()
	close(a.gold, 50, "range expands to attack range plus 100, with an inclusive boundary")
	close(b.gold, 0, "default 700 range is not expanded by minion radius")
	reset()
	m = minion()
	a.dead = true
	m.die()
	close(a.gold, 0, "dead champions cannot soak nearby gold")
	close(b.gold, 50, "nearby pool is divided only between eligible champions")
	reset()
	m = minion()
	a.forced = {"leap_attack": [m, 100.0, false, {}, 0.0]}
	m.note_leap(a)
	world.time += 1.0
	m.die()
	close(a.gold, 90, "a released leap attack also qualifies")
	reset()
	m = minion()
	p = world.spawn("projectile", {"pos": a.global_position, "team": 0})
	p.init_attack(a, m, 100.0, 100.0)
	world.despawn(p)
	check(m.pending_attacks.is_empty(), "despawn removes pending attack records")
	m.die()
	close(a.gold, 25, "a despawned projectile does not claim assistance")


func test_preview() -> void:
	reset()
	var m := minion()
	m.stats.armor = 100.0
	a.stats.crit_damage = 1.75
	a.stats.crit_chance = 0.99
	close(m.last_hit_damage(a), 50, "99 percent crit predicts the non-crit after armor")
	a.stats.crit_chance = 1.0
	close(m.last_hit_damage(a), 87.5, "100 percent crit is guaranteed")
	a.stats.armor_pen = 0.5
	close(m.last_hit_damage(a), 175.0 / 1.5, "armor penetration is included")
	a.stats.armor_pen = 0.0
	a.stats.crit_chance = 0.0
	var before := m.hp
	a.land_attack(m, 100.0)
	close(before - m.hp, m.last_hit_damage(a), "base preview matches real attack damage")
	var override_calls := [0]
	a.hooks["attack_override"] = func(_c, _t) -> Dictionary:
		override_calls[0] += 1
		return {}
	m.last_hit_damage(a)
	check(override_calls[0] == 0, "preview cannot consume Lilly cards or run launch hooks")
	a.hooks.erase("attack_override")
	var state := m.net_state()
	var client := minion()
	client.puppet = true
	client.apply_net_state(state)
	close(client.last_hit_damage(a), m.last_hit_damage(a), "clients receive authoritative per-player previews")
	m.add_status({"type": "shield", "time": 10.0, "amount": 20.0, "dtype": "physical"}, enemy, "preview_shield")
	before = m.hp
	a.land_attack(m, 100.0)
	close(before - m.hp, 30, "typed shield consumes actual attack damage")
	m.add_status({"type": "shield", "time": 10.0, "amount": 20.0, "dtype": "physical"}, enemy, "preview_shield")
	close(m.last_hit_damage(a), 30, "preview subtracts the typed shield without consuming it")
	var sion: Champion = world.spawn("champion", {"peer": 9404, "team": 0, "character": "sion",
		"name": "Preview Sion", "pos": Vector2(3000, 10000)})
	sion.sion.form = SionKit.ZOMBIE
	sion.rune_state = null
	sion.stats.attack_damage = 100.0
	sion.stats.crit_chance = 0.0
	m = minion()
	m.stats.max_hp = 500.0
	m.hp = 500.0
	m.stats.armor = 0.0
	m.add_status({"type": "guard", "time": 10.0, "flat": 10.0, "cut": 0.5}, enemy, "preview_guard")
	m.add_status({"type": "shield", "time": 10.0, "amount": 50.0, "dtype": "all"}, enemy, "preview_shield")
	close(m.last_hit_damage(sion), 15, "Sion's two damage instances each respect guard and share the shield")
	before = m.hp
	sion.land_attack(m, 100.0)
	close(before - m.hp, 15, "Sion zombie preview matches the actual guarded and shielded attack")
	world.champions.erase(sion.peer)
	world.despawn(sion)


func test_experience() -> void:
	reset()
	var pos := Vector2(3000, 10000)
	a.teleport(pos + Vector2(1400, 0))
	b.teleport(pos + Vector2(1401, 0))
	world._give_xp(pos, 1, 65.0, null, true)
	close(a.xp, 60.45, "11.24 melee solo XP inside 1400")
	close(b.xp, 0, "minion XP stops beyond 1400")
	a.xp = 0.0
	b.teleport(pos + Vector2(1400, 0))
	world._give_xp(pos, 1, 65.0, null, true)
	close(a.xp, 37.7, "11.24 shared XP multiplier")
	close(b.xp, 37.7, "shared XP is split equally")
	reset()
	a.teleport(pos + Vector2(3000, 0))
	a.dead = true
	b.teleport(pos + Vector2(1401, 0))
	world._give_xp(pos, 1, 65.0, a, true)
	close(a.xp, 60.45, "last hit guarantees minion XP even when dead and far away")
	reset()
	a.teleport(pos + Vector2(1600, 0))
	b.teleport(pos + Vector2(1601, 0))
	world._give_champion_xp(enemy, null, [])
	close(a.xp, 42, "champion XP has its own 1600 range")
	close(b.xp, 0, "champion XP does not extend past 1600")
	reset()
	a.dead = true
	a.death_time = world.time - 10.0
	b.teleport(pos + Vector2(1601, 0))
	world._give_champion_xp(enemy, null, [])
	close(a.xp, 42, "nearby dead champion retains XP at the ten-second boundary")
	a.xp = 0.0
	a.death_time -= 0.01
	world._give_champion_xp(enemy, null, [])
	close(a.xp, 0, "dead grace does not extend past ten seconds")
	reset()
	enemy.die()
	check(world.kills[0] == 0 and not world.economy.first_blood, "execution is not a team kill or first blood")
	close(a.gold, 0, "execution does not pay a kill bounty")
	reset()
	var m: Monster = world.spawn("monster", {"kind": "murk_wolf", "pos": pos})
	a.teleport(pos + Vector2(4000, 0))
	m.die(a)
	close(a.xp, m.xp_value, "ordinary monster XP is exclusively the killer's regardless of range")
	close(b.xp, 0, "nearby allies do not soak ordinary monster XP")
	reset()
	m = world.spawn("monster", {"kind": "dragon", "pos": pos, "level": 6.0})
	a.teleport(pos + Vector2(1600, 0))
	b.teleport(pos + Vector2(1601, 0))
	m.die(a)
	close(a.xp, 150, "drake XP uses 1600 range")
	close(b.xp, 0, "drake XP does not leak beyond its range")
	reset()
	m = world.spawn("monster", {"kind": "baron", "pos": pos})
	a.level = 18
	b.level = 18
	a.teleport(pos + Vector2(2000, 0))
	b.dead = true
	m.die(a)
	close(a.xp, 1400, "Baron gives 600 global XP and 800 local XP at 2000")
	close(b.xp, 600, "Baron gives global XP to dead teammates")
	world.jungle._epic(m, 0)
	close(a.gold, 325, "Baron gives 25 killer gold plus 300 global gold")
	close(b.gold, 300, "Baron global gold includes dead teammates")


func test_plates() -> void:
	reset()
	var pos := Vector2(5000, 10000)
	a.teleport(pos + Vector2(400, 0))
	b.teleport(pos + Vector2(1201, 0))
	var t: Tower = world.spawn("tower", {"team": 1, "pos": pos, "lane": 1, "order": 0})
	t.hp = 4000.0
	t.damagers[a.net_id] = world.time
	t.update_plates(a)
	close(a.gold, 160, "first plate is worth 160 in 11.24")
	close(b.gold, 0, "tower local reward stops at 1200")
	close(t.stats.armor, 50, "one plate changes base resistance from 15 to 50")
	b.teleport(pos + Vector2(400, 0))
	t.update_plates()
	close(t.stats.armor, 95, "second nearby champion adds 45 Bulwark resistance")
	t.hp = 2000.0
	t.update_plates(a)
	close(a.gold, 320, "multi-plate hit splits the new plate pool")
	close(b.gold, 160, "multi-plate pool is not paid in full to each champion")
	close(t.stats.armor, 255, "three destroyed plates and three Bulwark stacks")
	world.time += 20.0
	t.update_plates()
	close(t.stats.armor, 120, "Bulwark expires while permanent plate resistance remains")
	world.time = 840.0
	t.update_plates()
	close(t.stats.armor, 40, "all plating resistance is removed at 14 minutes")
	check(t.plates_remaining == 0, "plating expires without giving unearned gold")
	var client: Tower = world.spawn("tower", {"team": 1, "pos": pos, "lane": 1, "order": 0})
	client.puppet = true
	client.apply_net_state(t.net_state())
	check(client.plates_remaining == t.plates_remaining, "plate state replicates")
	world.time = 850.0
	a.gold = 0.0
	b.gold = 0.0
	world.economy.tower_destroyed(t, a)
	close(a.gold, 250, "outer tower plus first tower local share and global reward")
	close(b.gold, 250, "first tower bonus is shared locally, not killer-only")
	close(enemy.gold, 0, "defenders get no tower payout")
	reset()
	world.time = 400.0
	t = world.spawn("tower", {"team": 1, "pos": pos, "lane": 1, "order": 0})
	var wave := minion(0, pos + Vector2(200, 0))
	t._think(0.016)
	wave.teleport(pos + Vector2(1000, 0))
	world.time += 2.9
	close(t.take_damage(100, a, "true"), 83, "backdoor grace survives after minions leave without attacking")
	world.time += 0.2
	close(t.take_damage(100, a, "true"), 0, "historical backdoor blocks true damage after three seconds")
	close(t.take_damage(100, a, "physical"), 100.0 / 3.0 * 0.83 / 1.15, "backdoor reduces non-true damage by two thirds")
	reset()
	world.time = 100.0
	t = world.spawn("tower", {"team": 1, "pos": pos, "lane": 1, "order": 0})
	wave = minion(0, pos + Vector2(200, 0))
	close(t.take_damage(100, a, "true"), 41.5, "Top/Mid fortification stacks with ranged plating reduction")
	reset()
	t = world.spawn("tower", {"team": 1, "pos": Vector2(6000, 10000), "lane": 2, "order": 0})
	a.teleport(t.global_position + Vector2(300, 0))
	b.teleport(t.global_position + Vector2(300, 0))
	t.hp = 0.0
	t.update_plates(a)
	close(a.gold, 400, "lethal overflow pays all five plates, including the final plate")
	close(b.gold, 400, "five-plate pool is split exactly once")
	check(t.plates_remaining == 0, "destroyed outer tower has no remaining plates")


func test_bounties() -> void:
	reset()
	world.economy.first_blood = true
	var r := world.economy.record(enemy)
	r.tier = 3
	world.economy.refresh_bounty(enemy)
	world.economy.champion_killed(enemy, a, [b])
	close(a.gold, 600, "three-kill shutdown is 600")
	close(b.gold, 150, "shutdown bonus is not part of assist gold")
	check(int(r.tier) == 0, "shutdown resets the positive streak")
	reset()
	world.economy.champion_killed(enemy, a, [b])
	close(a.gold, 400, "first blood gives an extra 100")
	close(b.gold, 200, "first blood adds 50 to the assist pool")
	world.economy.champion_killed(enemy, a, [])
	close(a.gold, 674, "first unanswered death lowers the next kill to 274")
	reset()
	world.economy.first_blood = true
	r = world.economy.record(enemy)
	r.tier = 9
	world.economy.refresh_bounty(enemy)
	world.economy.champion_killed(enemy, a, [])
	close(a.gold, 1000, "single shutdown is capped at 1000")
	close(float(r.carry), 200, "excess bounty survives to the next death")
	world.economy.champion_killed(enemy, a, [])
	close(a.gold, 1500, "excess is paid on the next death")
	reset()
	r = world.economy.record(a)
	r.tier = -6
	a.add_gold(999.0, null, "farm")
	check(int(r.tier) == -6, "death-spree farming recovery needs 1000")
	a.add_gold(1.0, null, "farm")
	check(int(r.tier) == -5, "1000 farm gold recovers one negative tier")
	reset()
	world.time = 90.0
	world.economy.champion_killed(enemy, a, [b])
	close(b.gold, 100, "early first-blood assist pool is halved")
	reset()
	world.economy.record(enemy).farm = 3000.0
	world.economy.champion_killed(a, enemy, [])
	a.add_gold(3000.0, null, "farm")
	world.economy.refresh_bounty(a)
	close(float(world.economy.record(a).value), 300, "behind-farming death buffer prevents an immediate farming shutdown")
	reset()
	world.economy.record(enemy).tier = 2
	world.economy.refresh_bounty(enemy)
	close(enemy.shutdown_gold, 150, "11.24 displays the two-kill 150g shutdown")
	var copy: Champion = world.spawn("champion", {"peer": 9403, "team": 1, "character": "hackan",
		"name": "Snapshot", "pos": Vector2(1000, 1000)})
	copy.puppet = true
	copy.apply_net_state(enemy.net_state())
	close(copy.shutdown_gold, 150, "shutdown display survives champion replication")
	world.champions.erase(copy.peer)
	world.despawn(copy)


func test_assist_credit() -> void:
	reset()
	enemy.add_status({"type": "root", "time": 1.0}, b, "assist_root")
	enemy.die(a)
	close(b.gold, 200, "crowd control alone earns an assist")
	reset()
	a.hp -= 20.0
	a.heal(10.0, b)
	enemy.die(a)
	close(b.gold, 200, "healing a contributor grants indirect assist credit")
	reset()
	a.add_status({"type": "shield", "time": 1.0, "amount": 10.0}, b, "assist_shield")
	world.time += 15.01
	enemy.die(a)
	close(b.gold, 0, "expired indirect assist credit is not paid")


func test_objectives() -> void:
	reset()
	world.time = 839.0
	world.economy.record(enemy).earned = 10000.0
	world.economy.tick()
	check(world.economy.objective_team == -1, "objective bounties cannot activate before 14 minutes")
	world.time = 840.0
	world.economy.tick()
	check(world.economy.pending_team == 0, "sustained deficit starts the historical activation warning")
	world.time = 854.9
	world.economy.tick()
	check(world.economy.objective_team == -1, "objective warning lasts the full 15 seconds")
	world.time = 855.2
	world.economy.tick()
	check(world.economy.objective_team == 0, "objective bounties activate after the warning")
	var t: Tower = world.spawn("tower", {"team": 1, "pos": Vector2(5000, 10000), "lane": 1, "order": 0})
	a.teleport(Vector2(1000, 1000))
	b.dead = true
	world.economy.claim_objective(t, 0)
	close(a.gold, 200, "maximum outer objective bounty splits 400 globally")
	close(b.gold, 200, "dead teammates receive objective gold")
	var snapshot := world._build_snapshot()
	world.economy.objective_team = -1
	world._rpc_snapshot(snapshot)
	check(world.economy.objective_team == 0, "snapshot preserves objective eligibility for clients")
	world.economy.record(a).earned = 10000.0
	world.economy.record(b).earned = 0.0
	world.time = 860.0
	world.economy.tick()
	world.time = 875.1
	world.economy.tick()
	check(world.economy.objective_team == -1, "objective bounties linger for 15 seconds, without combat refresh")


func screenshots() -> void:
	var dir := str(Game.cmdline.get("audit_shots", ""))
	if dir == "":
		return
	reset()
	for node in world.entities.values().duplicate():
		if node is Minion or node is Monster or node is Projectile \
				or (node is Tower and node.global_position == Vector2(5000, 10000)):
			world.despawn(node)
	for fx in world.fx_layer.get_children():
		fx.queue_free()
	world.started = true
	world.set_physics_process(false)
	for unit: Unit in world.units:
		unit.set_physics_process(false)
	world.time += 20.0
	world.hud.banner.hide()
	world.hud.kill_feed.hide()

	world.cam_locked = false
	world.edge_pan = false
	world.cam_zoom = 1.2
	world.camera.global_position = Vector2(3000, 10000)
	world.fog.enabled = false
	var caption := Label.new()
	caption.position = Vector2(20, 120)
	caption.add_theme_font_size_override("font_size", 24)
	world.hud.add_child(caption)
	var m := minion(1, Vector2(3150, 10000))
	m.set_physics_process(false)
	m.hp = 130.0
	a.teleport(Vector2(2850, 10000))
	b.teleport(Vector2(2700, 10000))
	enemy.teleport(Vector2(4200, 10000))
	for crit in [0.99, 1.0]:
		a.stats.crit_chance = crit
		a.stats.crit_damage = 1.75
		caption.text = "%d%% CRIT: %.0f guaranteed attack damage" % [roundi(crit * 100), m.last_hit_damage(a)]
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		check(image.save_png(dir.path_join("minion-preview-%d.png" % roundi(crit * 100))) == OK, "save minion preview")
	var t: Tower = world.spawn("tower", {"team": 1, "pos": Vector2(3300, 10050), "lane": 1, "order": 0})
	t.set_physics_process(false)
	t.hp = 3000.0
	t.update_plates(a)
	caption.text = "3 plates remain | 160g per plate, shared locally"
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("turret-plates.png")) == OK, "save plate preview")
	world.time = 855.0
	t.update_plates()
	world.economy.objective_team = 0
	world.economy.objective_multiplier = 1.6
	caption.text = "After 14:00 | No plates | +400g global team objective"
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(dir.path_join("turret-objective.png")) == OK, "save objective preview")
