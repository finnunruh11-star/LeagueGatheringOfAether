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
	world = await TestMatch.ready(self)
	if world == null: return
	a = world.local_champion
	b = world.spawn("champion", {"peer": 9401, "team": 0, "character": "g", "name": "Ally",
		"pos": Vector2(3000, 10000)})
	enemy = world.spawn("champion", {"peer": 9402, "team": 1, "character": "hackan", "name": "Enemy",
		"pos": Vector2(3000, 10000)})
	world.started = false
	test_minion_gold()
	test_preview()
	await test_on_hit_preview()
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


func preview_hit(c: Champion, m: Minion, expected: float, label: String, settle := 0.0) -> void:
	var before := m.hp
	var source_statuses := c.statuses.duplicate(true)
	var target_statuses := m.statuses.duplicate(true)
	var counts := c.trigger_counts.duplicate()
	var cds := c.trigger_cds.duplicate()
	var energy := c.energy
	var predicted := m.last_hit_damage(c)
	close(predicted, expected, label + " predicts damage")
	close(m.last_hit_damage(c), predicted, label + " repeated preview is stable")
	check(c.statuses == source_statuses and m.statuses == target_statuses,
		label + " never consumes marks, charges or shields")
	check(c.trigger_counts == counts and c.trigger_cds == cds and c.energy == energy,
		label + " never advances counters, cooldowns or energy")
	var delivery = c.hooks.get("attack_delivery")
	c.hooks["attack_delivery"] = func(ch, victim, amount, crit, attack, pierce) -> bool:
		if ch.def.get("rules", {}).has("burst_attack"):
			var info := {"target": victim, "landed": false}
			for i in int(ch.def.rules.burst_attack.get("shots", 4)):
				MargulonKit._bullet_hit(ch, info, victim, i)
		else:
			ch.land_attack(victim, amount, crit, attack, pierce)
		return true
	c.perform_attack(m, 0.0)
	if settle > 0.0:
		world.time += settle
		world._run_scheduled()
	if delivery == null:
		c.hooks.erase("attack_delivery")
	else:
		c.hooks["attack_delivery"] = delivery
	close(before - m.hp, predicted, label + " matches an actual launched and landed attack")


func test_on_hit_preview() -> void:
	enemy.teleport(Vector2(7000, 10000))
	var c: Champion = world.spawn("champion", {"peer": 9410, "team": 0, "character": "wynn",
		"name": "On-hit preview", "pos": Vector2(3000, 10000)})
	c.rune_state = null
	c.stats.attack_damage = 100.0
	c.stats.ability_power = 100.0
	c.stats.crit_chance = 0.0
	c.stats.damage_mult = 1.0
	var m := minion()
	m.stats.max_hp = 2000.0
	m.hp = 2000.0
	m.stats.armor = 0.0
	m.stats.magic_resist = 0.0
	c.items[0] = c.new_instance("sheen")
	c._rebuild_triggers()
	preview_hit(c, m, 100.0, "unarmed Sheen")
	c.trigger("cast", c)
	var bonus: float = c.base_stats.attack_damage
	var client := minion()
	client.puppet = true
	client.apply_net_state(m.net_state())
	close(client.last_hit_damage(c), 100.0 + bonus, "guest receives an armed Sheen preview")
	var bot := world.spawn("champion", {"peer": 9414, "team": 0, "character": "g", "bot": true,
		"name": "Preview bot", "pos": Vector2(3000, 10000)})
	bot.is_bot = true
	client.apply_net_state(m.net_state())
	check(not client.attack_previews.has(bot.peer), "bot-only minion previews are omitted from replication")
	world.champions.erase(bot.peer)
	world.despawn(bot)
	world.despawn(client)
	preview_hit(c, m, 100.0 + bonus, "armed Sheen")
	check(c.find_status("spellblade").is_empty(), "only the actual Sheen hit consumes its empowerment")
	c.trigger("cast", c)
	preview_hit(c, m, 100.0, "Sheen still on cooldown")
	c.statuses.clear()
	c.trigger_cds.clear()
	c.items[0] = c.new_instance("nashors_tooth")
	c._rebuild_triggers()
	m.stats.armor = 100.0
	m.stats.magic_resist = 100.0
	m.add_status({"type": "shield", "time": 10.0, "amount": 60.0, "dtype": "all"}, enemy, "mixed_shield")
	m.add_status({"type": "shield", "time": 10.0, "amount": 5.0, "dtype": "magic"}, enemy, "magic_shield")
	preview_hit(c, m, 2.5, "Nashor mixed packets against shared and typed shields")
	m.statuses.clear()
	m.stats.armor = 0.0
	m.stats.magic_resist = 0.0
	c.items[0] = c.new_instance("kraken_slayer")
	c.trigger_counts.clear()
	c._rebuild_triggers()
	preview_hit(c, m, 100.0, "Kraken first hit")
	preview_hit(c, m, 100.0, "Kraken second hit")
	preview_hit(c, m, 260.0, "Kraken third hit")
	c.items[0] = c.new_instance("blade_of_the_ruined_king")
	c.trigger_counts.clear()
	c._rebuild_triggers()
	m.hp = 400.0
	var ranged: bool = c.attack_def.get("ranged", false)
	preview_hit(c, m, 100.0 + 300.0 * (0.09 if ranged else 0.12), "BotRK uses HP left after base attack")
	c.items[0] = c.new_instance("statikk_shiv")
	c._rebuild_triggers()
	m.hp = 1000.0
	c.energy = 93.0
	preview_hit(c, m, 100.0, "unready energized attack")
	c.energy = 94.0
	preview_hit(c, m, 250.0, "next hit reaches energized threshold")
	c.items[0] = c.new_instance("titanic_hydra")
	c._rebuild_triggers()
	preview_hit(c, m, 100.0 + (4.0 + 0.015 * c.stats.max_hp) * (0.75 if ranged else 1.0),
		"Titanic primary hit excludes its secondary cone")
	c.items[0] = c.new_instance("darksteel_talons")
	c._rebuild_triggers()
	c.prismatic_owned = ["darksteel_talons"]
	preview_hit(c, m, 100.0 + float(PrismaticItems.attack_hit_damage(c, "darksteel_talons").amount),
		"prismatic Talons on-hit")
	c.items[0] = c.new_instance("fulmination")
	c._rebuild_triggers()
	c.prismatic_owned = ["fulmination"]
	c.energy = 94.0
	m.hp = 1000.0
	preview_hit(c, m, 172.0, "Fulmination uses remaining HP without spending energy")
	c.items[0] = null
	c.prismatic_owned.clear()
	c._rebuild_triggers()
	c.add_status({"type": "buff", "id": "preview_empower", "time": 10.0, "fired": 2,
		"triggers": [{"on": "attack", "every": 3, "charges": 3, "effects": [
			{"type": "damage", "amount": 50.0, "damage_type": "magic"}]}]}, c, "preview_empower")
	preview_hit(c, m, 150.0, "next third status hit consumes its final charge only on actual attack")
	check(c.find_status("preview_empower").is_empty(), "actual attack exhausts empowered status charges")
	c.add_status({"type": "buff", "id": "preview_area", "time": 10.0,
		"triggers": [{"on": "attack", "effects": [
			{"type": "area", "at": "target", "radius": 200, "filter": "champions", "effects": [
				{"type": "damage", "amount": 1000.0}]},
			{"type": "area", "at": "target", "radius": 200, "effects": [
				{"type": "damage", "amount": 20.0}]}]}]}, c, "preview_area")
	m.area_damage_taken = 0.5
	preview_hit(c, m, 110.0, "area on-hit obeys target filters and AoE mitigation")
	c.statuses.clear()
	b.stats.damage_mult = 2.0
	c.add_status({"type": "buff", "id": "preview_ally", "time": 10.0,
		"triggers": [{"on": "attack", "effects": [{"type": "damage", "amount": 15.0}]}]}, b, "preview_ally")
	preview_hit(c, m, 130.0, "ally-granted on-hit reads the giver's damage multiplier")
	b.stats.damage_mult = 1.0
	c.statuses.clear()
	m.hp = 1000.0
	m.area_damage_taken = 1.0
	c.items[0] = c.new_instance("guinsoos_rageblade")
	c.items[1] = c.new_instance("nashors_tooth")
	c.items[2] = c.new_instance("blade_of_the_ruined_king")
	c._rebuild_triggers()
	c.add_status({"type": "buff", "id": "guinsoos_rageblade_seething", "time": 3.0,
		"add_stacks": 3, "max_stacks": 4, "per_add": {"bonus_attack_speed": 0.08}, "per_mult": {}}, c,
		Effects._key({"id": "guinsoos_rageblade_seething"}, {"caster": c}))
	for record in c.trig_by_event.attack:
		if record.tr.has("every"):
			c.trigger_counts[record.key] = 2
	var remaining := 1000.0 - 100.0 - 30.0 - 35.0
	remaining -= minf(remaining * (0.09 if ranged else 0.12), 60.0)
	remaining -= 30.0 + 35.0
	remaining -= minf(remaining * (0.09 if ranged else 0.12), 60.0)
	preview_hit(c, m, 1000.0 - remaining, "Guinsoo echo runs after all original on-hit packets", 0.2)
	c.items = [null, null, null, null, null, null]
	c._rebuild_triggers()
	c.rune_state = RuneState.new(c, {"major": [8005], "minor": [8317], "shards": []})
	c.rune_state.state.demat_melee = 2
	preview_hit(c, m, 105.0, "Minion Dematerializer's permanent damage bonus matches real mitigation")
	m.statuses.clear()
	m.add_status({"type": "buff", "id": "baron_aura", "time": 180.0}, enemy, "preview_baron")
	world.time = 1200.0
	preview_hit(c, m, 52.5, "Baron champion reduction includes Dematerializer bonus")
	world.time = 2400.0
	preview_hit(c, m, 31.5, "Baron reduction scales with match time")
	c.rune_state = null
	c.items[0] = c.new_instance("darksteel_talons")
	c._rebuild_triggers()
	c.prismatic_owned = ["darksteel_talons"]
	world.time = 1200.0
	var talons: float = PrismaticItems.attack_hit_damage(c, "darksteel_talons").amount
	preview_hit(c, m, 50.0 + talons * 0.5 * 0.85, "Baron proc reduction applies separately to on-hits")
	m.minion_type = "siege"
	preview_hit(c, m, 100.0 + talons * 0.85, "Baron siege minions retain only their proc reduction")
	c.items[0] = null
	c.prismatic_owned.clear()
	c._rebuild_triggers()
	m.statuses.clear()
	m.minion_type = "melee"
	c.add_status({"type": "buff", "id": "preview_random", "time": 10.0,
		"triggers": [{"on": "attack", "chance": 0.0, "effects": [{"type": "damage", "amount": 900.0}]}]},
		c, "preview_random")
	preview_hit(c, m, 100.0, "zero-chance on-hits never create a lethal preview")
	c.statuses.clear()
	var nearby_packet := m.net_state()
	var far := m.global_position + Vector2(Minion.PREVIEW_RANGE + 500.0, 0.0)
	c.global_position = far
	close(m.last_hit_damage(c), 0.0, "distant minions show no local damage preview")
	var remote: Minion = minion()
	remote.puppet = true
	remote.apply_net_state(nearby_packet)
	remote.apply_net_state(m.net_state())
	check(not remote.attack_previews.has(c.peer), "a distant snapshot clears stale peer previews")
	c.global_position = m.global_position
	close(m.last_hit_damage(c), 100.0, "returning nearby restores current attack preview")
	world.despawn(remote)
	world.champions.erase(c.peer)
	world.despawn(c)
	var lilly: Champion = world.spawn("champion", {"peer": 9411, "team": 0, "character": "lilly",
		"name": "Card preview", "pos": Vector2(3000, 10000)})
	lilly.rune_state = null
	lilly.set_physics_process(false)
	lilly.ranks.w = 1
	lilly.stats.attack_damage = 100.0
	lilly.stats.ability_power = 0.0
	lilly.stats.crit_chance = 0.0
	lilly.stats.damage_mult = 1.0
	var state := LillyKit._state(lilly)
	state.phase = "loaded"
	state.card = "murder"
	m.hp = 1000.0
	m.stats.max_hp = 1000.0
	var card: Dictionary = LillyKit.rules(lilly).cards.cards[state.card]
	var card_damage := Effects.num(card.effects[0].amount, {"caster": lilly, "target": m,
		"rank": 1, "_preview_hp": 900.0})
	preview_hit(lilly, m, 100.0 + card_damage, "loaded Lilly card")
	check(state.phase != "loaded", "actual Lilly attack, not its preview, consumes the card")
	await get_tree().physics_frame
	preview_hit(lilly, m, 100.0, "consumed Lilly card no longer contributes")
	world.champions.erase(lilly.peer)
	world.despawn(lilly)
	var vigil: Champion = world.spawn("champion", {"peer": 9412, "team": 0, "character": "clorinde",
		"name": "Vigil preview", "pos": Vector2(3000, 10000)})
	vigil.rune_state = null
	vigil.stats.crit_chance = 0.0
	vigil.stats.ability_power = 0.0
	vigil.stats.damage_mult = 1.0
	Effects.run([vigil.def.abilities.e.effects[0]], {"caster": vigil, "target": vigil,
		"char": vigil.char_id, "rank": 1, "src_slot": "e"})
	vigil._refresh_attack()
	m.hp = 1000.0
	preview_hit(vigil, m, 6.0, "Night Vigil replaces, rather than adds to, the base attack")
	preview_hit(vigil, m, 9.0, "Night Vigil shot is empowered while Bond of Life remains")
	vigil.statuses.clear()
	vigil._refresh_attack()
	check(not vigil.attack_def.has("damage"), "expired Night Vigil restores the normal attack definition")
	preview_hit(vigil, m, vigil.stats.attack_damage, "expired Night Vigil restores normal preview")
	world.champions.erase(vigil.peer)
	world.despawn(vigil)
	var burst: Champion = world.spawn("champion", {"peer": 9413, "team": 0, "character": "margulon",
		"name": "Burst preview", "pos": Vector2(3000, 10000)})
	burst.rune_state = null
	burst.stats.crit_chance = 0.0
	burst.stats.attack_damage = 100.0
	burst.stats.ability_power = 100.0
	burst.stats.damage_mult = 1.0
	burst.items[0] = burst.new_instance("nashors_tooth")
	burst._rebuild_triggers()
	m.hp = 1000.0
	var config: Dictionary = burst.def.rules.burst_attack
	var packet := MargulonKit.bullet_damage(burst, false)
	var expected: float = int(config.get("shots", 4)) * (float(packet.physical) + float(packet.magic)
		+ 35.0 * float(config.get("onhit", 0.25)))
	preview_hit(burst, m, expected, "Margulon's complete burst includes scaled on-hits on each bullet")
	world.champions.erase(burst.peer)
	world.despawn(burst)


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
	a.stats.crit_chance = 0.0
	a.items[0] = a.new_instance("sheen")
	a._rebuild_triggers()
	for armed in [false, true]:
		if armed:
			a.trigger("cast", a)
		caption.text = "%s SHEEN: %.0f damage vs %.0f HP" % ["ARMED" if armed else "UNARMED", m.last_hit_damage(a), m.hp]
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(dir.path_join("minion-preview-sheen-%s.png" % armed)) == OK,
			"save empowered attack preview")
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
