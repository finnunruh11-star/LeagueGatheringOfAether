extends Node
## Self-test: for every character, cast each ability at a training dummy and
## report damage dealt and what got spawned. Run with:
##   godot --path . -- --auto=practice --map=arena --selftest [--only=ember] [--speed=4]

const WAIT := 2.6

var world: World


func _ready() -> void:
	await get_tree().create_timer(0.5).timeout
	world = Game.world
	if world == null:
		print("[selftest] no world")
		get_tree().quit(1)
		return
	if Game.cmdline.get("selftest") in ["aram", "mayhem"]:
		_test_aram(Game.cmdline.selftest == "mayhem")
		return
	if Game.cmdline.get("selftest") == "arurf":
		_test_arurf()
		return
	if Game.cmdline.get("selftest") == "mayhem_net":
		await _test_mayhem_net()
		return
	if Game.cmdline.get("selftest") == "balance":
		_test_balance()
		return
	if Game.cmdline.get("selftest") == "windup":
		_test_windup()
		return
	if Game.cmdline.get("selftest") == "runes":
		_test_runes()
		return
	if Game.cmdline.get("selftest") == "abilitytips":
		await _test_ability_tips()
		return
	if Game.cmdline.get("selftest") == "matchfixes":
		await _test_match_fixes()
		return
	if Game.cmdline.get("selftest") == "league_units":
		await _test_league_units()
		return
	if Game.cmdline.get("selftest") == "zeri":
		await _test_zeri()
		return
	if Game.cmdline.get("selftest") == "sion":
		await _test_sion()
		return
	if Game.cmdline.get("selftest") == "rift":
		_test_rift()
		return
	if Game.cmdline.get("selftest") == "classic_items":
		await _test_classic_items()
		return
	if Game.cmdline.get("selftest") == "attack_items":
		_test_attack_items()
		return
	if Game.cmdline.get("selftest") == "colorblind":
		await _test_colorblind()
		return
	if Game.cmdline.get("selftest") == "feedback":
		await _test_feedback()
		return
	if Game.cmdline.get("selftest") == "kits":
		await _test_kits()
		return
	if Game.cmdline.get("selftest") == "nad":
		await _test_nad()
		return
	if Game.cmdline.get("selftest") == "link_engine":
		await _test_link_engine()
		return
	if Game.cmdline.get("selftest") == "link":
		await _test_link()
		return
	if Game.cmdline.get("selftest") == "link_show":
		await _link_show()
		return
	if Game.cmdline.get("selftest") == "clorinde_show":
		await _clorinde_show()
		return
	if Game.cmdline.get("selftest") == "link_net":
		await _test_link_net()
		return
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	var center := world.map.size * 0.5
	var dummy_pos := center + Vector2(100, 0)
	var cast_pos := center - Vector2(350, 0)
	var dummy: Dummy = world.spawn("dummy", {"pos": dummy_pos, "hp": 1000000.0})
	var ally: Dummy = world.spawn("dummy", {"pos": center - Vector2(400, 150), "hp": 1000000.0})
	ally.team = 0
	world.cam_locked = false
	world.edge_pan = false
	world.camera.global_position = center - Vector2(125, 50)
	var only := str(Game.cmdline.get("only", ""))
	var ids := Game.sorted_character_ids()
	print("[selftest] testing %d characters" % ids.size())
	for e in Game.content_errors:
		print("[selftest] CONTENT ERROR: ", e)
	var pid := 1000
	for id in ids:
		if only != "" and id != only:
			continue
		pid += 1
		var c: Champion = world.spawn("champion", {"peer": pid, "team": 0, "character": id, "name": "Test", "pos": cast_pos})
		c.max_ranks()
		var real_local := world.local_champion
		world.local_champion = c
		await get_tree().create_timer(0.3).timeout
		var before := dummy.total_taken
		c.attack_target = dummy
		await get_tree().create_timer(2.5).timeout
		c.attack_target = null
		print("[selftest] %-12s attack   dmg=%6.0f" % [id, dummy.total_taken - before])
		for slot in ["q", "w", "e", "r"]:
			var ab = c.def.abilities.get(slot)
			if ab == null:
				print("[selftest] %-12s %s        (none)" % [id, slot])
				continue
			var start := cast_pos
			if ab.targeting == "self":
				start = dummy.global_position - Vector2(150, 0)
			c.teleport(start)
			c.dead = false
			c.hp = c.stats.max_hp
			c.mana = c.stats.max_mana
			c.cooldowns[slot] = 0.0
			c.statuses.clear()
			before = dummy.total_taken
			var n_before := world.entities.size()
			var target: Unit = dummy
			if ab.targeting == "ally":
				target = ally
			elif ab.targeting == "champion":
				target = c   # any champion: the dummies aren't champions, so the caster picks itself
			world.aim_slot = slot
			world.test_aim = target.global_position
			await get_tree().create_timer(0.35).timeout
			world.aim_slot = ""
			world.test_aim = null
			var ok := c.cast(slot, target.global_position, target.net_id)
			await get_tree().create_timer(0.4).timeout
			var spawned := world.entities.size() - n_before
			await get_tree().create_timer(WAIT - 0.4).timeout
			var moved := c.global_position.distance_to(start)
			print("[selftest] %-12s %s %-18s cast=%s dmg=%6.0f spawned=%d moved=%4.0f shield=%3.0f hp=%4.0f/%4.0f dummy_flags=%d" % [
				id, slot, ab.name.substr(0, 18), str(ok), dummy.total_taken - before, spawned, moved, c.shield, c.hp, c.stats.max_hp, dummy.flags])
		world.local_champion = real_local
		world.despawn(c)
		world.champions.erase(pid)
		for e in world.entities.values():
			if e is Summon or e is Zone or e is Projectile:
				world.despawn(e)
		dummy.teleport(dummy_pos)
		dummy.statuses.clear()
	print("[selftest] done")
	get_tree().quit()


func _test_colorblind() -> void:
	world.hud.open_settings()
	var toggle: CheckButton = world.hud.settings_menu._controls.colorblind_mode
	var player := world.local_champion
	var ally := Unit.new()
	var enemy := Unit.new()
	var neutral := Unit.new()
	# Check the palette from the red side, not just the default blue spawn.
	var old_team := world.local_team
	world.local_team = 1
	ally.team = 1
	enemy.team = 0
	neutral.team = 2
	var units: Array[Unit] = [player, ally, enemy, neutral]
	toggle.button_pressed = false
	var baseline: Array[Color] = []
	for unit in units:
		unit.world = world
		baseline.append(unit.bar_color())
	toggle.button_pressed = true
	var track := Unit.COLORBLIND_HP_TRACK.srgb_to_linear().get_luminance()
	var colors := {}
	var ok := true
	for i in units.size():
		var fill := units[i].bar_color()
		colors[fill] = true
		var contrast := (fill.srgb_to_linear().get_luminance() + 0.05) / (track + 0.05)
		ok = ok and fill != baseline[i] and contrast >= 3.0 and fill == units[i].ring_color()
	ok = ok and colors.size() == units.size()
	ok = ok and ally.bar_color().b > ally.bar_color().r and enemy.bar_color().r > enemy.bar_color().b
	world.local_team = old_team
	await get_tree().process_frame
	toggle.button_pressed = false
	world.local_team = 1
	for i in units.size():
		ok = ok and units[i].bar_color() == baseline[i]
	world.local_team = old_team
	ally.free()
	enemy.free()
	neutral.free()
	if not ok:
		push_error("[colorblind] expected distinct, high-contrast HP colors from the red side and the original palette after disabling")
	print("[colorblind] ", "passed" if ok else "failed")
	get_tree().quit(0 if ok else 1)


func _test_runes() -> void:
	var ok := true
	var player := world.local_champion
	var page := Runes.preset()
	page.major = [8008, 9102, 9107, 8014]
	ok = _check(Runes.valid(page), "historical keystone and legacy minors can coexist") and ok
	var invalid := page.duplicate(true)
	invalid.minor = [8444, 8473]
	ok = _check(not Runes.valid(invalid), "secondary picks from the same row are rejected") and ok
	invalid = page.duplicate(true)
	invalid.shards[0] = 5011
	ok = _check(not Runes.valid(invalid), "out-of-row stat shards are rejected") and ok

	var center := world.map.size * 0.5
	var foe: Champion = world.spawn("champion", {"peer": -98, "team": 1, "character": player.char_id,
		"pos": center + Vector2(90, 0)})
	player.teleport(center)
	player.rune_state = RuneState.new(player, page)
	player.recompute_stats()
	ok = _check(is_equal_approx(player.stats.max_hp, player.base_stats.max_hp + 65.0), "flat health shard is applied") and ok
	var speed: float = player.stats.bonus_attack_speed
	var reach: float = player.stats.attack_range
	var previous_hp: float = foe.hp
	for i in 6:
		foe.take_damage(5.0, player, "true", {"attack": true})
	player.recompute_stats()
	var range_bonus := 75.0 if player.attack_def.ranged else 50.0
	ok = _check(float(player.stats.bonus_attack_speed) > speed and is_equal_approx(player.stats.attack_range, reach + range_bonus) and is_equal_approx(previous_hp - foe.hp, 30.0), "12.19 Lethal Tempo grants range instead of bonus damage at six stacks") and ok
	player.hp = player.stats.max_hp
	player.heal(100.0, player)
	ok = _check(not player.find_status("overheal").is_empty(), "excess healing creates the legacy Overheal shield") and ok

	page = Runes.preset()
	player.rune_state = RuneState.new(player, page)
	for i in 3:
		foe.take_damage(5.0, player, "true", {"attack": true})
	var ally: Champion = world.spawn("champion", {"peer": -97, "team": 0, "character": player.char_id,
		"pos": center - Vector2(90, 0)})
	var allied_hit := foe.take_damage(50.0, ally, "true")
	ok = _check(is_equal_approx(allied_hit, 56.0), "7.23 Press the Attack increases allied damage to the exposed target by 12%") and ok
	foe.remove_status_id("press_the_attack")

	page = {"primary": "Domination", "secondary": "Sorcery", "major": [8112, 8126, 8136, 8132],
		"minor": [8225, 8237], "shards": [5007, 5008, 5011]}
	ok = _check(Runes.valid(page), "restored ward, hunter, and orb runes can be picked together") and ok
	player.rune_state = RuneState.new(player, page)
	var enemy_ward: Summon = world.spawn("summon", {"pos": center, "team": 1, "ward": true, "name": "Test Ward", "stats": {"max_hp": 1}})
	enemy_ward.take_damage(1.0, player, "physical", {"attack": true})
	ok = _check(world.units.any(func(u): return u is Summon and u.team == player.team and u.display_name == "Zombie Ward" and is_equal_approx(u.lifetime, 120.0)), "9.7 Zombie Ward replaces a destroyed enemy ward for 120 seconds") and ok
	player.remove_status_id("overheal")
	player.hp = player.stats.max_hp * 0.31
	player.take_damage(20.0, foe, "true")
	ok = _check(not player.rune_state.timers.has(8225), "12.9 Nullifying Orb does not activate on true damage") and ok
	player.take_damage(20.0, foe, "magic")
	ok = _check(player.rune_state.timers.has(8225) and player.statuses.any(func(s): return s.key == "rune:orb" and s.dtype == "magic"), "12.9 Nullifying Orb grants a magic-only shield") and ok

	page = Runes.preset("mage")
	page.major[0] = 8231
	player.rune_state = RuneState.new(player, page)
	for slot in ["q", "w", "e"]:
		foe.take_damage(1.0, player, "true", {"ability": slot})
	ok = _check(player.rune_state.timers.has(8231), "Phase Rush procs on three distinct hits even without burst damage") and ok
	page.major[0] = 8230
	player.rune_state = RuneState.new(player, page)
	foe.hp = foe.stats.max_hp
	foe.take_damage(foe.stats.max_hp * 0.26, player, "true", {"ability": "q"})
	ok = _check(player.rune_state.timers.has(8230), "Stormraider's Surge procs on burst even with one hit") and ok

	page = {"primary": "Inspiration", "secondary": "Precision", "major": [8360, 8306, 8317, 8347],
		"minor": [9102, 9107], "shards": [5007, 5008, 5011]}
	player.rune_page = page
	player.rune_state = RuneState.new(player, page)
	var editor := RunePageEditor.new()
	add_child(editor)
	editor.open("Rune test", page, func(_chosen): pass)
	ok = _check(editor.fields.get_child_count() == 11, "rune editor offers both paths, six picks and three shards") and ok
	editor.queue_free()
	world.time = 361.0
	player.summoners = ["flash", "ignite"]
	player.sum_cd = [15.0, 60.0]
	player.rune_state.action("spellbook", [1, "heal"])
	ok = _check(player.summoners[1] == "heal" and player.sum_cd[1] == 0.0, "Spellbook equips a ready replacement") and ok
	ok = _check(player.use_summoner(1, player.global_position, player.net_id) and player.summoners[1] == "ignite" and is_equal_approx(player.sum_cd[1], 60.0), "casting the replacement restores the original spell and cooldown") and ok
	player._tick_summoners(0.0)
	ok = _check(player.use_summoner(0, center + Vector2(250, 0), 0) and player.casting != null and player.casting.ctx.hexflash and is_equal_approx(player.sum_cd[0], 15.0), "Hexflash channels without resetting the original Flash cooldown") and ok
	player.command("move", [center])
	ok = _check(player.casting == null, "moving cancels the Hexflash channel") and ok
	print("[runes] ", "passed" if ok else "failed")
	get_tree().quit(0 if ok else 1)


func _test_sion() -> void:
	var c := world.local_champion
	if c == null or c.sion == null or world.map.data.get("name") != "Training Arena":
		push_error("[scion] requires --char=sion --map=arena")
		get_tree().quit(1)
		return
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	var at := Vector2(700, 900)
	c.teleport(at)
	c.rune_state = null
	c.recompute_stats()
	c.ranks.q = 1
	c.ranks.w = 1
	c.ranks.e = 1
	c.ranks.r = 1
	c.summoners = ["flash", "ghost"]
	c.sum_cd = [0.0, 0.0]
	var startup := c.sion.q_startup()
	var t: Dummy = world.spawn("dummy", {"pos": at + Vector2(300, 0), "hp": 1000})
	var off: Dummy = world.spawn("dummy", {"pos": at + Vector2(300, 350), "hp": 1000})
	var foe: Champion = world.spawn("champion", {"peer": 1001, "team": 1, "character": "sion",
		"name": "Target", "pos": at + Vector2(1100, 0)})
	var ok := true
	ok = _check(c.hooks.get("sprite_form") is Callable and c.sion.sprite_form() == "",
		"Sion starts in the normal sprite form") and ok
	if c.def.pack.files.has("sprite.json"):
		var sprite = c.def.get("sprite")
		ok = _check(sprite is Dictionary and sprite.clips.has("cast_q_recast")
			and sprite.clips.get("attack", []).size() == 3 and sprite.get("forms", {}).has("charge")
			and sprite.forms.has("zombie"), "Sion's sheets load with their charge and zombie forms") and ok
	var fired := c.cast("q", t.global_position, 0)
	var in_startup: bool = c.sion.action == SionKit.STARTUP
	c.command("sion_release", [])
	await get_tree().create_timer(startup * 0.5).timeout
	var early := t.total_taken
	await get_tree().create_timer(startup * 0.5 + 0.1).timeout
	print("[scion] tap Q: %.2f damage, slowed %s" % [t.total_taken, t.has_status("slow")])
	ok = _check(fired and (in_startup or startup == 0.0) and (early == 0.0 or startup == 0.0) and is_equal_approx(t.total_taken, 60.6) and not t.has_status("stun"),
		"Sion tap Q waits q_startup, then does minimum damage without stunning (got %.2f)" % t.total_taken) and ok
	ok = _check(c.sion.q_lock > 0.0 and not c.cast("w", at, 0) and not c.can_attack(),
		"0.25 s after the release nothing works, W included (12.8 bug)") and ok
	await get_tree().create_timer(0.3).timeout
	ok = _check(c.sion.q_lock == 0.0 and c.can_attack(), "the Q lockout ends after 0.25 s") and ok
	ok = _check(not c.sion.shield().is_empty(), "W buffered during the Q lock casts after the lock ends") and ok
	c.remove_status_id(SionKit.FURNACE, c)
	c._close_recast("w")
	c.mana = c.stats.max_mana
	# --- Q held ~0.6 s: step 2
	var before := t.total_taken
	c.cooldowns.q = 0.0
	c.cast("q", t.global_position, 0)
	await get_tree().create_timer(startup + 0.6).timeout
	c.command("sion_release", [])
	await get_tree().physics_frame
	print("[scion] Q held 0.6 s: %.2f damage" % (t.total_taken - before))
	ok = _check(is_equal_approx(t.total_taken - before, 85.9), "Q held 0.6 s deals the step-2 damage 85.9 (got %.2f)" % (t.total_taken - before)) and ok
	await get_tree().create_timer(0.3).timeout
	# --- full Q, W and Ghost allowed during the charge, Flash not
	before = t.total_taken
	c.cooldowns.q = 0.0
	c.cooldowns.w = 0.0
	fired = c.cast("q", t.global_position, 0)
	await get_tree().create_timer(startup + 0.2).timeout
	var flash_ok := c.use_summoner(0, at + Vector2(0, 300), 0)
	var ghost_ok := c.use_summoner(1, at, 0)
	var w_ok := c.cast("w", at, 0)
	var e_ok := c.cast("e", t.global_position, 0)
	await get_tree().create_timer(2.0).timeout
	var stun := t.find_status("stun")
	print("[scion] full Q: %.2f damage, stun %.2f s left" % [t.total_taken - before, float(stun.get("time", 0.0))])
	ok = _check(fired and is_equal_approx(t.total_taken - before, 161.8) and not stun.is_empty()
		and off.total_taken == 0.0 and c.cooldowns.q > 9.5,
		"Sion full Q hits only inside the axe hitbox and starts its cooldown on release") and ok
	ok = _check(not flash_ok and ghost_ok and w_ok and not e_ok, "During the Q charge: no Flash or E; Ghost and W work") and ok
	c.remove_status_id(SionKit.FURNACE, c)
	c._close_recast("w")
	await get_tree().create_timer(0.3).timeout
	c.cooldowns.q = 0.0
	c.cast("q", t.global_position, 0)
	await get_tree().create_timer(startup + 0.1).timeout
	c.add_status({"type": "stun", "time": 0.3}, foe)
	ok = _check(c.sion.action == SionKit.IDLE and c.cooldowns.q == 2.0,
		"Interrupting Q cancels it and leaves a 2s cooldown") and ok
	c.cleanse()
	await get_tree().create_timer(0.35).timeout
	# --- attack-move during the charge releases it (12.8)
	before = t.total_taken
	c.cooldowns.q = 0.0
	c.cast("q", t.global_position, 0)
	await get_tree().create_timer(startup + 0.3).timeout
	c.command("amove", [t.global_position])
	ok = _check(c.sion.action == SionKit.IDLE and is_equal_approx(t.total_taken - before, 73.25),
		"Attack-move during the Q charge releases it (step 1: %.2f)" % (t.total_taken - before)) and ok
	c.command("stop", [])
	await get_tree().create_timer(0.35).timeout
	# --- W stacks
	var minion: Minion = world.spawn("minion", {"pos": at + Vector2(250, 0), "team": 1, "type": "melee"})
	minion.die(c)
	var siege: Minion = world.spawn("minion", {"pos": at + Vector2(250, 0), "team": 1, "type": "siege"})
	siege.die(c)
	c.on_takedown(foe, true)
	ok = _check(is_equal_approx(c.stats.max_hp, 579.0), "W stacks +4, +15 and +15 for melee, siege and a champion assist") and ok
	# --- W: the cooldown starts when the shield goes
	c.mana = c.stats.max_mana
	c.cooldowns.w = 0.0
	var blast_radius := float(c.def.abilities.w.recast.effects[0].radius)
	off.teleport(at + Vector2(0, blast_radius + off.radius - 1.0))
	off.home = off.global_position
	before = t.total_taken
	var before_off := off.total_taken
	fired = c.cast("w", at, 0)
	ok = _check(fired and not c.cast("w", at, 0) and is_equal_approx(c.sion.shield().get("amount", 0.0), 117.9),
		"W scales with stacked health and cannot detonate early") and ok
	await get_tree().create_timer(4.0).timeout
	var cd_held: float = c.cooldowns.w
	ok = _check(c.cast("w", at, 0) and is_equal_approx(t.total_taken - before, 140.0) and is_equal_approx(off.total_taken - before_off, 140.0)
		and cd_held == 0.0 and is_equal_approx(c.cooldowns.w, 15.0),
		"W detonates (radius %.0f) for 140; its 15 s cooldown starts at the detonation (cd while held %.2f, after %.2f)" % [blast_radius, cd_held, c.cooldowns.w]) and ok
	c.cooldowns.w = 0.0
	c.cast("w", at, 0)
	await get_tree().create_timer(1.0).timeout
	c.take_damage(125.0, foe, "true")
	await get_tree().physics_frame
	await get_tree().physics_frame
	ok = _check(not c.cast("w", at, 0) and c.active_ability("w") == c.def.abilities.w and c.cooldowns.w > 14.9,
		"A broken shield cannot detonate; the cooldown starts at the break (%.2f)" % c.cooldowns.w) and ok
	c.cooldowns.w = 0.0
	c.mana = c.stats.max_mana
	before = t.total_taken
	c.cast("w", at, 0)
	await get_tree().create_timer(6.1).timeout
	ok = _check(is_equal_approx(t.total_taken - before, 140.0) and c.sion.shield().is_empty() and c.cooldowns.w > 14.8,
		"An unbroken W also detonates automatically when it expires (cooldown %.2f)" % c.cooldowns.w) and ok
	# --- E: first unit, shred, hurled minion stunned; the 12.8 lockout, and Q right after it fires at once
	world.despawn(t)
	var carrier: Minion = world.spawn("minion", {"pos": at + Vector2(250, 0), "team": 1, "type": "melee"})
	carrier.base_stats.move_speed = 0.0
	carrier.recompute_stats()
	foe.base_stats.magic_resist = 0.0
	foe.recompute_stats()
	before = foe.hp
	c.mana = c.stats.max_mana
	fired = c.cast("e", foe.global_position, 0)
	for i in 60:
		await get_tree().physics_frame
		if c.sion.e_lock > 0.0:
			break
	var e_locked := c.sion.e_lock > 0.0 and not c.can_attack()
	c.cooldowns.q = 0.0
	var q_in_lock := c.cast("q", at + Vector2(0, -400), 0)
	var carrier_stun := false
	var q_charging := false
	for i in 30:
		await get_tree().physics_frame
		carrier_stun = carrier_stun or carrier.has_status("stun")
		q_charging = q_charging or c.sion.action == SionKit.SMASH
		if c.sion.e_lock <= 0.0 and c.sion.e_after > 0.0 and c.sion.action == SionKit.SMASH:
			break
	# 12.8 bug: a move command in the 0.25 s after E's lockout ends the Q charge (released).
	var in_window := c.sion.e_after > 0.0
	c.command("move", [c.global_position])
	for i in 3:
		await get_tree().physics_frame
	var q_auto: bool = q_charging and in_window and c.sion.action == SionKit.IDLE and c.cooldowns.q > 9.0
	for i in 20:
		await get_tree().physics_frame
		carrier_stun = carrier_stun or carrier.has_status("stun")
	await get_tree().create_timer(0.6).timeout
	print("[scion] E: champion %.2f damage, armor %.2f, minion at x %.0f" % [before - foe.hp, foe.stats.armor, carrier.global_position.x])
	ok = _check(fired and absf(foe.hp - (before - 65.0)) < 3.0 and foe.has_status("slow")
		and is_equal_approx(foe.stats.armor, 25.6) and carrier.global_position.x > at.x + 450.0 and carrier_stun,
		"E launches (and stuns) the minion beyond E range (damage %.2f, armor %.2f, minion x %.2f)" % [before - foe.hp, foe.stats.armor, carrier.global_position.x]) and ok
	ok = _check(e_locked and q_in_lock and q_auto, "E lockout (no attacks); Q cast in it charges, and a move in the 0.25 s after the lockout ends the charge (12.8 bug)") and ok
	var raptor: Monster = world.spawn("monster", {"kind": "raptor", "pos": at + Vector2(0, 2000)})
	var drake: Monster = world.spawn("monster", {"kind": "dragon", "pos": at + Vector2(400, 2000)})
	ok = _check(SionKit.launchable(raptor) and not SionKit.launchable(drake) and SionKit.launchable(carrier),
		"E hurls minions and small monsters, never dragons") and ok
	world.despawn(raptor)
	world.despawn(drake)
	world.despawn(carrier)
	await get_tree().create_timer(0.4).timeout
	# --- R statics: speed steps, stun tiers
	ok = _check(SionKit.r_speed(345.0, 0.0) == 345.0 and SionKit.r_speed(345.0, 0.09) == 345.0 and SionKit.r_speed(345.0, 0.1) == 385.0
		and SionKit.r_speed(345.0, 1.0) == 745.0 and SionKit.r_speed(345.0, 1.5) == 945.0 and SionKit.r_speed(345.0, 1.6) == 950.0,
		"R speed: +40 every 0.1 s from his speed, up to 950") and ok
	ok = _check(SionKit.r_stun(0.5, false) == 0.25 and SionKit.r_stun(1.2, false) == 0.75 and SionKit.r_stun(2.5, false) == 1.25
		and SionKit.r_stun(3.5, false) == 1.75 and SionKit.r_stun(0.0, true) == 0.75 and is_equal_approx(SionKit.r_stun(1.2, true), 1.0833333)
		and is_equal_approx(SionKit.r_stun(2.5, true), 1.4166667) and SionKit.r_stun(3.2, true) == 1.75,
		"R stun tiers: collisions 0.25/0.75/1.25/1.75, leaps 0.75/1.083/1.417/1.75") and ok
	# --- R into a champion: immediate slam, collision tier, cooldown from the end
	foe.cleanse()
	foe.teleport(at + Vector2(600.0, 0.0))
	world.test_aim = foe.global_position
	c.mana = c.stats.max_mana
	c.cooldowns.r = 0.0
	fired = c.cast("r", foe.global_position, 0)
	c.add_status({"type": "stun", "time": 10.0}, foe)
	c.knockback(Vector2(-100.0, 0.0), 0.5)
	ok = _check(fired and not c.cast("r", at, 0) and not c.has_status("stun") and c.forced == null,
		"R rejects early recast and ignores enemy stuns and knockbacks") and ok
	ok = _check(c.sion.sprite_form() == "charge", "R's charge shows the charge form") and ok
	var impact_stun := false
	var impact_hp := foe.hp
	for i in ceili(1.4 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		impact_stun = impact_stun or foe.has_status("stun")
	ok = _check(c.sion.action == SionKit.IDLE and c.global_position.x > at.x + 300.0 and impact_stun and foe.hp < impact_hp,
		"R impacts champion (action %d, from %s to %s, radii %.0f/%.0f, targetable %s)" % [
			c.sion.action, c.global_position, foe.global_position, c.radius, foe.radius, foe.targetable()]) and ok
	c.teleport(at)
	c.cooldowns.r = 0.0
	c.mana = c.stats.max_mana
	foe.teleport(at + Vector2(0, 2500))
	world.test_aim = at + Vector2(400, -400)
	c.cast("r", at + Vector2(400, 0), 0)
	await get_tree().create_timer(1.15).timeout
	var turned := absf(c.sion.dir.angle())
	var turn_time: float = c.sion.r_channel()
	var cam := world._cam_follow_t
	var from := c.global_position
	var recast := c.cast("r", at, 0)
	var leaping: bool = c.sion.action == SionKit.LEAP and c.crowd_control_immune()
	var leap_held: float = c.sion.r_held
	await get_tree().create_timer(0.6).timeout
	print("[scion] R steering: turned %.2f deg in %.2f s, leap %.1f units, cooldown %.1f" % [rad_to_deg(turned), turn_time, from.distance_to(c.global_position), c.cooldowns.r])
	ok = _check(absf(rad_to_deg(turned) - 8.3 * turn_time) < 0.3 and cam > 0.0 and recast and leaping and c.sion.action == SionKit.IDLE
		and absf(from.distance_to(c.global_position) - 300.0) < 2.0 and c.cooldowns.r > 139.0 and not c.crowd_control_immune()
		and absf(SionKit.r_stun(leap_held, true) - 1.0833333) < 0.001,
		"R steers at 8.3 deg/s (%.2f in %.2f s), the camera follows, the recast leaps 300 units and slams" % [rad_to_deg(turned), turn_time]) and ok
	# --- R then Q within 0.25 s: forced point-blank leap, 0.75 s stun (12.8 bug)
	foe.cleanse()
	c.teleport(at)
	foe.teleport(at + Vector2(330, 0))
	c.cooldowns.r = 0.0
	c.cooldowns.q = 0.0
	c.mana = c.stats.max_mana
	world.test_aim = foe.global_position
	c.cast("r", foe.global_position, 0)
	var rq := c.cast("q", foe.global_position, 0)
	var rq_leap: bool = c.sion.action == SionKit.LEAP
	await get_tree().create_timer(0.53).timeout
	var no_slam_yet := not foe.has_status("stun")
	for i in 30:
		await get_tree().physics_frame
		if foe.has_status("stun"):
			break
	var rq_stun := float(foe.find_status("stun").get("time", 0.0))
	print("[scion] R into Q: stun %.2f" % rq_stun)
	ok = _check(rq and rq_leap and no_slam_yet and absf(rq_stun - 0.75) < 0.04 and c.sion.cam_free and c.cooldowns.q == 0.0,
		"R then Q at once: a forced leap that stuns 0.75 s (12.8 bug), the camera stays free (stun %.2f)" % rq_stun) and ok
	# --- terrain: immediate slam and a 0.5 s self-stun; structures don't stop it
	c.teleport(Vector2(640, 380))
	c.cooldowns.r = 0.0
	c.mana = c.stats.max_mana
	world.test_aim = Vector2(1200, 380)
	c.cast("r", world.test_aim, 0)
	var self_stun := 0.0
	for i in 90:
		await get_tree().physics_frame
		if c.sion.action == SionKit.IDLE:
			self_stun = float(c.find_status("stun").get("time", 0.0))
			break
	print("[scion] R into terrain: stopped at x %.0f, self-stun %.2f" % [c.global_position.x, self_stun])
	ok = _check(c.sion.action == SionKit.IDLE and c.global_position.x < 768.0 and absf(self_stun - 0.5) < 0.04,
		"R collides with terrain: immediate slam, Sion stunned 0.5 s (%.2f)" % self_stun) and ok
	await get_tree().create_timer(0.6).timeout
	var tower: Tower = world.spawn("tower", {"team": 1, "pos": at + Vector2(450, 0)})
	tower.base_stats.attack_damage = 0.0   # a target, not a threat
	tower.recompute_stats()
	c.teleport(at)
	c.cooldowns.r = 0.0
	c.mana = c.stats.max_mana
	foe.teleport(at + Vector2(0, 2500))
	world.test_aim = at + Vector2(1000, 0)
	c.cast("r", world.test_aim, 0)
	await get_tree().create_timer(1.2).timeout
	ok = _check(c.sion.action == SionKit.CHARGE, "R doesn't stop at a turret (pos %s)" % c.global_position) and ok
	c.cast("r", at, 0)
	await get_tree().create_timer(0.7).timeout
	world.test_aim = null
	# --- death: W detonates if he dies with the shield up
	c.teleport(at)
	foe.teleport(at + Vector2(1100, 0))
	var t2: Dummy = world.spawn("dummy", {"pos": at + Vector2(300, 0), "hp": 1000})
	c.cooldowns.w = 0.0
	c.mana = c.stats.max_mana
	c.cast("w", at, 0)
	var deaths := c.deaths
	var kills := foe.kills
	c.die(foe)
	ok = _check(is_equal_approx(t2.total_taken, 140.0), "Dying with W active detonates the shield") and ok
	ok = _check(c.dead and c.sion.form == SionKit.RISING and c.deaths == deaths + 1 and foe.kills == kills + 1
		and c.sion.sprite_form() == "", "Sion's initial death awards exactly one kill") and ok
	await get_tree().create_timer(1.65).timeout
	ok = _check(not c.dead and c.sion.form == SionKit.ZOMBIE and is_equal_approx(c.stats.attack_speed, 1.75)
		and is_equal_approx(c.stats.lifesteal, 1.0) and c.sion.sprite_form() == "zombie",
		"Sion rises at the corpse with empowered attacks") and ok
	tower.base_stats.armor = 0.0
	tower.recompute_stats()
	var tower_before := tower.hp
	c.land_attack(tower, 50.0)
	ok = _check(is_equal_approx(tower_before - tower.hp, 50.0),
		"Zombie attacks deal full pre-12.9 damage to turrets") and ok
	c.hp = c.stats.max_hp - 200.0
	var hp_before := c.hp
	var dummy_before := t2.total_taken
	c.land_attack(t2, 50.0)
	ok = _check(is_equal_approx(t2.total_taken - dummy_before, 125.0)
		and is_equal_approx(c.hp - hp_before, 50.0),
		"Zombie attacks add capped max-health damage without lifestealing from that bonus") and ok
	ok = _check(c.cast("e", at, 0) and not c.cast("q", at, 0), "Death Surge shares one use across all ability slots") and ok
	await get_tree().physics_frame
	var bonus0 := float(c.find_status(SionKit.SURGE).get("add", {}).get("move_speed_bonus", 0.0))
	ok = _check(is_equal_approx(SionKit.surge_bonus(SionKit.SURGE_TIME), 0.67) and is_equal_approx(SionKit.surge_bonus(SionKit.SURGE_TIME - 0.264), 0.59)
		and is_equal_approx(SionKit.surge_bonus(0.1), 0.03) and SionKit.surge_bonus(0.0) == 0.0 and is_equal_approx(bonus0, 0.67),
		"Death Surge: 67%%, minus 8 points every 0.264 s, gone at 2.376 s (live %.2f)" % bonus0) and ok
	ok = _check(SionKit.decay_amount(1, 1) == 2.0 and is_equal_approx(SionKit.decay_amount(1, 2), 3.4)
		and SionKit.decay_amount(18, 1) == 19.0 and is_equal_approx(SionKit.decay_amount(18, 3), 45.6), "Decay 2-19 + 70% per tick") and ok
	var puppet: Champion = world.spawn("champion", {"peer": 1002, "team": 0, "character": "sion",
		"name": "Replica", "pos": at})
	puppet.puppet = true
	puppet.apply_net_state(c.net_state())
	ok = _check(puppet.sion.form == SionKit.ZOMBIE and puppet.sion.surge_used and puppet.sion.bonus_health == 34.0
		and puppet.active_ability("w").name == "Death Surge", "Snapshot restores zombie state and ability UI") and ok
	var old_hp := c.hp
	await get_tree().create_timer(0.5).timeout
	ok = _check(c.hp < old_hp, "Zombie health decays without incoming damage") and ok
	c.die(foe)
	ok = _check(c.dead and c.sion.sprite_form() == "zombie", "The risen Sion's last death keeps the zombie form") and ok
	await get_tree().create_timer(1.0).timeout
	ok = _check(not c.dead and c.sion.form == SionKit.ALIVE and c.deaths == deaths + 1 and foe.kills == kills + 1
		and is_equal_approx(c.stats.max_hp, 579.0) and c.sion.sprite_form() == "",
		"Zombie death awards no second kill; permanent health survives respawn") and ok
	print("[sion] ", "passed" if ok else "failed")
	get_tree().quit(0 if ok else 1)


func _test_zeri() -> void:
	var c := world.local_champion
	if c == null or c.char_id != "zeri" or world.map.data.get("name") != "Training Arena":
		push_error("[zeri] requires --char=zeri --map=arena")
		get_tree().quit(1)
		return
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	var at := Vector2(700, 900)
	c.teleport(at)
	c.rune_state = null  # exact kit numbers: no rune shards or keystones
	c.recompute_stats()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var primary: Dummy = world.spawn("dummy", {"pos": at + Vector2(300, 0), "hp": 1000})
	var secondary: Dummy = world.spawn("dummy", {"pos": at + Vector2(550, 0), "hp": 1000})
	var checks := {"starts with Q learned and a full battery": c.ranks.q == 1 and c.skill_points == 0 and c.zeri_charge == 100.0}
	c.perform_attack(primary, 0.0)
	checks["charged zap does 85 magic damage and consumes charge"] = is_equal_approx(primary.total_taken, 85.0) and c.zeri_charge == 0.0
	var before := primary.total_taken
	var cast_ok := c.cast("q", primary.global_position, 0)
	await get_tree().create_timer(0.7).timeout
	checks["normal burst deals 79.12 physical damage, charges battery, and stops at first target"] = (
		cast_ok and is_equal_approx(primary.total_taken - before, 79.12) and secondary.total_taken == 0.0
		and is_equal_approx(c.zeri_charge, 10.0))
	c.ranks.e = 1
	c.attack_cd = 1.0
	checks["Spark Surge resets zap and Q timers"] = c.cast("e", at + Vector2(900, 0), 0) and c.cooldowns.q == 0.0 and c.attack_cd == 0.0
	await get_tree().create_timer(0.55).timeout
	checks["ground dash travels exactly 300 units"] = is_equal_approx(c.global_position.distance_to(at), 300.0)
	c.teleport(at)
	before = primary.total_taken
	cast_ok = c.cast("q", primary.global_position, 0)
	await get_tree().create_timer(0.7).timeout
	checks["Spark Surge adds 22 magic damage up front and pierces for 80% behind"] = (
		cast_ok and is_equal_approx(primary.total_taken - before, 101.12) and is_equal_approx(secondary.total_taken, 63.296))
	c.teleport(Vector2(724, 380))
	c.cooldowns.e = 0.0
	c.mana = c.stats.max_mana
	cast_ok = c.cast("e", Vector2(1200, 380), 0)
	await get_tree().create_timer(0.55).timeout
	checks["wall dash clears the far edge and lands on open ground"] = (
		cast_ok and c.global_position.x >= 952.0 and not world.map.is_wall(c.global_position))
	c.teleport(Vector2(550, 380))
	primary.home = Vector2(1070, 380)
	primary.teleport(primary.home)
	c.mana = c.stats.max_mana
	c.ranks.w = 1
	before = primary.total_taken
	cast_ok = c.cast("w", primary.global_position, 0)
	await get_tree().create_timer(0.95).timeout
	var waited := primary.total_taken == before
	await get_tree().create_timer(0.95).timeout
	checks["W hitting terrain fires the delayed laser, not the ordinary pulse"] = (
		cast_ok and waited and is_equal_approx(primary.total_taken - before, 86.0))
	world.despawn(secondary)
	var foe: Champion = world.spawn("champion", {"peer": 1001, "team": 1, "character": "zeri", "name": "Target",
		"pos": Vector2(1350, 900)})
	c.teleport(Vector2(1000, 900))
	c.ranks.r = 1
	c.mana = c.stats.max_mana
	cast_ok = c.cast("r", c.global_position, 0)
	await get_tree().create_timer(0.4).timeout
	checks["R on a champion starts Overcharge and adds 30% bonus attack speed"] = (
		cast_ok and not c.find_status(ZeriKit.OVERCHARGE).is_empty() and is_equal_approx(c.stats.attack_speed, 0.8455))
	var chain_target: Dummy = world.spawn("dummy", {"pos": Vector2(1360, 1120), "hp": 1000})
	c.remove_status_id(ZeriKit.LIGHTNING_ROUNDS)
	c.cooldowns.q = 0.0
	var old_e_cd: float = c.cooldowns.e
	var old_r_time: float = c.find_status(ZeriKit.OVERCHARGE).get("time", 0.0)
	cast_ok = c.cast("q", foe.global_position, 0)
	await get_tree().create_timer(0.55).timeout
	checks["overcharged burst chains for 40% AD, adds a stack and refreshes the buff"] = (
		cast_ok and is_equal_approx(chain_target.total_taken, 22.4)
		and c.find_status(ZeriKit.HYPERCHARGE).get("stacks", 0) == 1
		and float(c.find_status(ZeriKit.OVERCHARGE).get("time", 0.0)) > old_r_time - 0.3
		and c.cooldowns.e < old_e_cd - 0.8)
	world.despawn(foe)
	c.remove_status_id(ZeriKit.OVERCHARGE)
	for i in 17:
		c._level_up()
	checks["level 18 uses League growth, with no free AP"] = (
		is_equal_approx(c.stats.max_hp, 2470.0) and is_equal_approx(c.stats.max_mana, 1015.0)
		and is_equal_approx(c.stats.attack_damage, 90.0) and is_equal_approx(c.stats.magic_resist, 51.7)
		and is_equal_approx(c.stats.attack_speed, 0.8705) and c.stats.ability_power == 0.0)
	c.base_stats.bonus_attack_speed = 2.0
	c.base_stats.ability_haste = 100.0
	c.recompute_stats()
	checks["excess attack speed becomes AD, and haste cannot shorten Q"] = (
		is_equal_approx(c.stats.attack_speed, 1.5) and is_equal_approx(c.stats.attack_damage, 129.168)
		and is_equal_approx(c.ability_cooldown(c.def.abilities.q), 2.0 / 3.0))
	var passed := true
	for label in checks:
		if checks[label]:
			print("[zeri] OK: ", label)
		else:
			push_error("[zeri] " + label)
			passed = false
	print("[zeri] ", "passed" if passed else "failed")
	get_tree().quit(0 if passed else 1)


func _test_league_units() -> void:
	var c := world.local_champion
	if c == null or c.char_id != "prism_gauge" or world.map.size.x < 7000.0:
		push_error("[league_units] requires --char=prism_gauge --map=bridge")
		get_tree().quit(1)
		return
	var at := world.map.size * 0.5
	c.teleport(at)
	c.move_goal = at + Vector2(500, 0)
	await get_tree().physics_frame
	var start := c.global_position
	for i in Engine.physics_ticks_per_second:
		await get_tree().physics_frame
	c.move_goal = null
	var walked := c.global_position.distance_to(start)
	var checks := {
		"walked %.2f units in one second (expected 330)" % walked: absf(walked - 330.0) < 0.1,
		"combat radius 65 and terrain/separation radius 35": is_equal_approx(c.radius, 65.0)
			and is_equal_approx(c.pathing_radius(), 35.0) and is_equal_approx((c.collider.shape as CircleShape2D).radius, 35.0),
	}
	c.teleport(at)
	checks["selection picks at 100 units but not at 101"] = (
		world.pick_unit(at + Vector2(100, 0), c.team, false, 0.0) == c
		and world.pick_unit(at + Vector2(101, 0), c.team, false, 0.0) != c)
	var authored_speed: float = c.base_stats.move_speed
	for speeds in [[0.0, 0.0], [200.0, 210.0], [220.0, 220.0], [415.0, 415.0], [450.0, 443.0], [490.0, 475.0], [520.0, 490.0]]:
		c.base_stats.move_speed = speeds[0]
		c.recompute_stats()
		checks["raw speed %.0f becomes %.0f units/s" % speeds] = is_equal_approx(c.stats.move_speed, speeds[1])
	c.base_stats.move_speed = authored_speed
	c.recompute_stats()
	c.max_ranks()
	var dummy: Dummy = world.spawn("dummy", {"pos": at + Vector2(900, 0), "hp": 10000.0})
	checks["basic attack reach is 550 between gameplay edges"] = is_equal_approx(c.attack_reach(dummy) - c.radius - dummy.radius, 550.0)
	for probe in [["q", 1175.0, 70.0, 1200.0], ["w", 1150.0, 110.0, 2400.0]]:
		var projectile_matches := false
		if c.cast(probe[0], at + Vector2(4000, 0), 0):
			for entity in world.entities.values():
				if entity is Projectile and entity.ctx.get("src_slot") == probe[0]:
					projectile_matches = entity.max_dist == probe[1] and entity.radius == probe[2] and entity.speed == probe[3]
					world.despawn(entity)
					break
		checks["%s projectile geometry" % probe[0]] = projectile_matches and world.aim_ability(probe[0]).range == probe[1]
	var before := dummy.total_taken
	dummy.teleport(at + Vector2(1100, 310.0 + dummy.radius - 1.0))
	var outside: Dummy = world.spawn("dummy", {"pos": at + Vector2(1100, -310.0 - dummy.radius - 1.0), "hp": 10000.0})
	checks["E clamps its center to 1100 and hits at the 310-unit boundary"] = (
		c.cast("e", at + Vector2(4000, 0), 0) and dummy.total_taken > before and outside.total_taken == 0.0)
	before = dummy.total_taken
	dummy.teleport(at + Vector2(3340, 100.0 + dummy.radius - 1.0))
	outside.teleport(at + Vector2(3340.0 + 100.0 + outside.radius + 1.0, 0))
	checks["R reaches 3340 with a 200-unit-wide beam"] = (
		c.cast("r", at + Vector2(4000, 0), 0) and dummy.total_taken > before and outside.total_taken == 0.0)
	var passed := true
	for label in checks:
		if checks[label]:
			print("[league_units] OK: ", label)
		else:
			push_error("[league_units] " + label)
			passed = false
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(0 if passed else 1)


## --auto=practice --map=arena --char=clorinde --selftest=abilitytips
func _test_ability_tips() -> void:
	var ch := world.local_champion
	if ch == null or ch.char_id != "clorinde":
		push_error("[abilitytips] requires --char=clorinde")
		get_tree().quit(1)
		return
	var hud := world.hud
	var hover := InputEventMouseMotion.new()
	hover.position = hud.slot_boxes.q.get_global_rect().get_center()
	get_viewport().push_input(hover, true)
	await get_tree().create_timer(0.65).timeout
	var short := hud._ability_tip_text.text
	var short_size := hud._ability_tip.size
	var ok := _tip_check(hud._ability_tip.visible and short.contains("A blinding point-blank shot") and not short.contains("75% AD"), "HUD shows summary")
	_tip_shift(true)
	await get_tree().create_timer(0.1).timeout
	var expanded := hud._ability_tip_text.text
	ok = _tip_check(expanded.contains("75% AD") and expanded.contains("Cooldown: 13 s") and expanded.contains("Range: 300"), "HUD expands without moving the mouse") and ok
	_tip_shift(false)
	await get_tree().create_timer(0.1).timeout
	ok = _tip_check(hud._ability_tip_text.text == short and hud._ability_tip.size.is_equal_approx(short_size), "HUD collapses on Shift release") and ok
	ch.recast_left.e = 1.0
	ok = _tip_check(hud._ability_tip_content(ch, "e", false).begins_with("E - Impale the Night"), "HUD shows the active recast") and ok
	ch.recast_left.e = 0.0

	var lobby := preload("res://scripts/ui/lobby.gd").new()
	add_child(lobby)
	lobby._show_details("clorinde")
	ok = _tip_check(lobby.details.text.contains("Recast - Impale the Night") and not lobby.details.text.contains("10/20/30/40/50"), "champion select shows summaries including recasts") and ok
	_tip_shift(true)
	await get_tree().create_timer(0.1).timeout
	ok = _tip_check(lobby.details.text.contains("10/20/30/40/50") and lobby.details.text.contains("13/12/11/10/9"), "champion select shows scaling and per-rank cooldown on Shift") and ok
	_tip_shift(false)
	await get_tree().create_timer(0.1).timeout
	ok = _tip_check(not lobby.details.text.contains("10/20/30/40/50"), "champion select collapses on Shift release") and ok
	get_tree().quit(0 if ok else 1)


func _tip_shift(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.physical_keycode = KEY_SHIFT
	event.shift_pressed = pressed
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tip_check(condition: bool, label: String) -> bool:
	if condition:
		print("[abilitytips] OK: ", label)
	else:
		push_error("[abilitytips] " + label)
	return condition


func _test_balance() -> void:
	if not world.map.rift_waves:
		_check(false, "balance test requires --map=two_lanes")
		get_tree().quit(1)
		return
	var ok := true
	var base: Tower
	var inhibitor: Tower
	var guards: Array[Tower] = []
	var lane_turrets: Array[Tower] = []
	var route_cannons: Array[Minion] = []
	for team in 2:
		for lane_id in world.map.lane_count():
			var start: Vector2 = world.map.lane(team, lane_id)[0]
			route_cannons.append(world.spawn("minion", {"team": team, "lane": lane_id, "type": "siege", "pos": start}))
	await _frames(105)
	for c in route_cannons:
		var along := c.lane[0].direction_to(c.lane[1]).dot(c.global_position - c.lane[0])
		ok = _check(along > 350.0, "team %d cannon clears the Nexus turret on lane %d" % [c.team, world.map.nearest_lane(c.lane[0])]) and ok
		world.despawn(c)
	for s in world.structures:
		if s.team != 1:
			continue
		if s.is_nexus:
			base = s
		elif s.is_nexus_turret:
			guards.append(s)
		elif s.lane == 0:
			if s.is_inhibitor:
				inhibitor = s
			else:
				lane_turrets.append(s)
	if base == null or inhibitor == null or guards.size() != 2 or lane_turrets.size() != 3:
		_check(false, "missing base structures")
		get_tree().quit(1)
		return
	var lethal := 50000.0
	ok = _check(is_zero_approx(inhibitor.take_damage(lethal, null, "true")), "lane turrets protect inhibitor") and ok
	ok = _check(guards[0].is_protected() and base.is_protected(), "intact inhibitors protect base") and ok
	var test_time := world.time
	world.wave_count = 2
	world.time = world.map.first_wave + 2.0 * world.map.wave_interval
	world.next_wave_at = world.time
	world._waves()
	world.time += 6.0
	world._run_scheduled()
	world.time = test_time
	var cannons := 0
	var wave_units := 0
	for u in world.units:
		if u is Minion:
			wave_units += 1
			if u.minion_type == "siege":
				cannons += 1
	ok = _check(cannons == 4 and wave_units == 28, "third wave spawns three melee, three casters and one cannon per team per lane") and ok
	var minion_radii := {"melee": 48.0, "ranged": 48.0, "siege": 65.0, "super": 65.0}
	for type in minion_radii:
		var minion: Minion = world.spawn("minion", {"team": 0, "type": type, "pos": world.map.lane(0, 0)[0]})
		var shape := minion.collider.shape as CircleShape2D
		ok = _check(is_equal_approx(minion.radius, minion_radii[type])
			and is_equal_approx(shape.radius, float(minion_radii[type]) * 0.6), "%s minion has League's gameplay radius and a smaller collider" % type) and ok
		world.despawn(minion)
	lane_turrets.sort_custom(func(a, b): return a.order < b.order)
	for s in lane_turrets:
		s.take_damage(lethal, null, "true")
	inhibitor.take_damage(lethal, null, "true")
	ok = _check(inhibitor.dead and not guards[0].is_protected() and base.is_protected(), "inhibitor destruction opens only Nexus turrets") and ok
	ok = _check("super" in world._wave_types(0, 0) and "siege" not in world._wave_types(0, 0)
		and "super" not in world._wave_types(0, 1) and "super" not in world._wave_types(1, 0), "supers replace cannons only on the attacking lane") and ok
	guards[0].take_damage(lethal, null, "true")
	ok = _check(base.is_protected(), "one surviving Nexus turret still protects Nexus") and ok
	guards[1].take_damage(lethal, null, "true")
	ok = _check(not base.is_protected(), "Nexus opens with both Nexus turrets and one inhibitor down") and ok
	world.time += 299.0
	world._run_scheduled()
	ok = _check(inhibitor.dead, "inhibitor remains down before five minutes") and ok
	world.time += 1.0
	world._run_scheduled()
	ok = _check(not inhibitor.dead and is_equal_approx(inhibitor.hp, inhibitor.stats.max_hp)
		and base.is_protected() and "super" not in world._wave_types(0, 0), "inhibitor respawn restores protection and stops supers") and ok
	inhibitor.take_damage(lethal, null, "true")
	base.take_damage(lethal, null, "true")
	ok = _check(world.ended and world.winner == 0, "destroying the exposed Nexus wins the match") and ok
	print("[balance] ", "passed" if ok else "failed")
	await get_tree().create_timer(1.0, true, false, true).timeout
	get_tree().quit(0 if ok else 1)


func _check(condition: bool, label: String) -> bool:
	if not condition:
		push_error("[balance] " + label)
	return condition


func _test_arurf() -> void:
	var player := world.local_champion
	var lobby: Dictionary = Game.players[player.peer]
	var cards: Array = lobby.get("champion_cards", [])
	var ember: Champion = world.spawn("champion", {"peer": 999, "team": player.team, "character": "ember",
		"name": "URF test", "pos": player.global_position, "summoners": ["flash", "smite"]})
	ember.rank_up("e")
	ember.mana = 0.0
	var blink := ember.global_position + Vector2(70.0, 0.0)
	var ok := world.urf and not world.aram and world.map.lane_count() == 3 and world.jungle != null
	ok = ok and world.hud.augment_panel == null and cards.size() == 2 and player.char_id in cards
	ok = ok and ember.cast("e", blink, 0) and is_zero_approx(ember.mana)
	ok = ok and is_equal_approx(ember.cooldowns.e, 3.5) and is_equal_approx(ember.summoner_cooldown(0), 75.0)
	ember.items[0] = {"id": "youmuus_ghostblade", "n": 1, "cd": 0.0, "cd_total": 1.0}
	ok = ok and ember.use_item(0, ember.global_position, 0) and is_equal_approx(ember.items[0].cd, 11.25)
	var health_cost: Dictionary = ember.def.abilities.e.duplicate()
	health_cost.cost_type = "health"
	ok = ok and is_equal_approx(ember.ability_cost(health_cost), 60.0)
	if not ok:
		push_error("[arurf] Expected a random draft on Rift, a free 3.5s blink, 75s Flash, 11.25s Wraith Step, and unchanged health costs")
	print("[arurf] ", "passed" if ok else "failed")
	get_tree().quit(0 if ok else 1)


func _test_aram(with_augments: bool) -> void:
	var ch := world.local_champion
	var lobby: Dictionary = Game.players[ch.peer]
	var original: String = lobby.character
	var ok := _mayhem_check(world.aram and world.mayhem == with_augments and ch.level == 3 and ch.gold >= 1400 and not world.cheats_allowed(), "ARAM opening rules")
	var cards: Array = lobby.get("champion_cards", [])
	ok = _mayhem_check(cards.size() == 2 and ch.char_id in cards, "random match character comes from the dealt cards") and ok
	ok = _mayhem_check(ch.summoners.all(func(id): return id not in Game.Mayhem.DISALLOWED_SPELLS), "ARAM excludes Teleport and Smite") and ok
	if with_augments:
		ok = _test_mayhem_augments(ch) and ok
	else:
		_mayhem_raise_level(ch, Game.Mayhem.LEVELS.back())
		world._tick_aram()
		world.apply_command(ch.peer, "augment_pick", [0, 0, "battle_drill"])
		ok = _mayhem_check(world.hud.augment_panel == null and world.champions.values().all(
			func(c): return c.augment_offers.is_empty() and c.augments.is_empty()), "standard ARAM never offers or applies augments, even at level 15") and ok
	var owned := ch.augments.duplicate()
	var home := world.map.spawn_point(ch.team)
	ok = _mayhem_check(ch.can_shop(), "can buy before leaving base") and ok
	ch.teleport(home.lerp(world.map.size * 0.5, 0.4))
	world._tick_aram()
	ch.teleport(home)
	ch.command("recall", [])
	ch.hp *= 0.5
	var hp := ch.hp
	world._fountain(1.0)
	ok = _mayhem_check(not ch.can_shop() and ch.recall_timer == 0.0 and ch.hp == hp, "no shopping on return, recall, or fountain healing") and ok
	ch.take_damage(100000.0, null, "true")
	if ch.sion != null and ch.sion.form == SionKit.ZOMBIE:
		ch.take_damage(100000.0, null, "true")
	ok = _mayhem_check(ch.dead and ch.can_shop(), "shop opens on death") and ok
	ch.respawn()
	ok = _mayhem_check(ch.can_shop() and ch.augments == owned, "respawn reopens shop and preserves any augments") and ok
	world.time = World.RELIC_FIRST
	ch.teleport(world.relic_positions[0])
	ch.hp *= 0.5
	hp = ch.hp
	world._tick_aram()
	var after_pickup := ch.hp
	world.time += 2.0
	world._run_scheduled()
	ok = _mayhem_check(after_pickup > hp and ch.hp > after_pickup and world.relic_ready[0] > world.time, "relic heals on pickup and in an area before going on cooldown") and ok
	var bridge: Dictionary = Game.maps.bridge
	ok = _mayhem_check(not bridge.has("start_level") and bridge.towers.size() == 2 and world.structures.size() == 12, "ARAM structures do not alter Bridge") and ok
	Game.return_to_lobby()
	Game.set_map("bridge")
	ok = _mayhem_check(Game.players[ch.peer].character == original, "switching to Bridge restores the normal champion pick") and ok
	_mayhem_result(ok, "[mayhem]" if with_augments else "[aram]")


func _test_mayhem_augments(ch: Champion) -> bool:
	var ok := _mayhem_check(world.champions.values().any(func(bot): return bot.is_bot and bot.augments.size() == 1), "bot picked its starting augment")
	ok = _mayhem_check(ch.augment_offers.size() == 3 and world.hud.augment_panel.visible, "first augment offered and visible") and ok
	if not ok:
		return false
	var old: Array = ch.augment_offers.duplicate()
	world.send_command("augment_reroll", [0, 0, old[0]])
	var replacement: String = ch.augment_offers[0]
	ok = _mayhem_check(replacement not in old and not world._augment_command(ch, "augment_reroll", [0, 0, replacement]), "reroll is unique and only available once per card") and ok
	ok = _mayhem_check(not world._augment_command(ch, "augment_pick", [0, 0, old[0]]) and not world._augment_command(ch, "augment_pick", [1, 0, replacement]), "rejects stale slot and round requests") and ok
	world.send_command("augment_pick", [0, 0, replacement])
	var tiers := [Game.Mayhem.AUGMENTS[replacement].tier]
	for i in range(1, Game.Mayhem.LEVELS.size()):
		_mayhem_raise_level(ch, Game.Mayhem.LEVELS[i] - 1)
		world._offer_augment(ch)
		ok = _mayhem_check(ch.augment_offers.is_empty(), "does not unlock before level %d" % Game.Mayhem.LEVELS[i]) and ok
		_mayhem_raise_level(ch, Game.Mayhem.LEVELS[i])
		world._offer_augment(ch)
		if not _mayhem_check(ch.augment_offers.size() == 3, "offer unlocks at level %d" % ch.level):
			return false
		var id: String = ch.augment_offers[0]
		tiers.append(ch.augment_tier)
		world.send_command("augment_pick", [i, 0, id])
	ok = _mayhem_check(ch.augments.size() == 4 and tiers.has(0) and tiers.has(1) and tiers.has(2), "four permanent picks across all rarities") and ok
	var owned := ch.augments.duplicate()
	ch.augments.clear()
	ch.recompute_stats()
	var base_health: float = ch.stats.max_hp
	ch.augments = ["living_fortress", "headhunter"]
	ch._rebuild_triggers()
	ch.recompute_stats()
	var gold := ch.gold
	ch.on_takedown(ch, true)
	ok = _mayhem_check(is_equal_approx(ch.stats.max_hp, base_health * 1.22) and is_equal_approx(ch.gold, gold + 175.0), "stat and combat augments apply") and ok
	ch.augments = owned
	ch._rebuild_triggers()
	ch.recompute_stats()
	return ok


func _mayhem_raise_level(ch: Champion, level: int) -> void:
	while ch.level < level:
		ch.gain_xp(ch.xp_to_next())


func _test_mayhem_net() -> void:
	for i in 40:
		if world.local_champion != null:
			break
		await get_tree().create_timer(0.2).timeout
	var ch := world.local_champion
	if not _mayhem_check(ch != null, "local champion did not spawn"):
		get_tree().quit(1)
		return
	if world.is_server:
		for i in 30:
			await get_tree().create_timer(0.2).timeout
			for guest: Champion in world.champions.values():
				if guest.peer > 1 and not guest.augments.is_empty():
					await get_tree().create_timer(0.6).timeout
					_mayhem_result(_mayhem_check(guest.augment_seen.size() == 4 and guest.augments[0] == guest.augment_seen[3]
						and ch.augments.is_empty(), "remote reroll and pick only change the sender"), "[mayhem net host]")
					return
		_mayhem_result(_mayhem_check(false, "host timed out waiting for a remote pick"), "[mayhem net host]")
		return
	for i in 20:
		if ch.augment_offers.size() == 3 and world.hud.augment_panel.visible:
			break
		await get_tree().create_timer(0.1).timeout
	if not _mayhem_check(ch.augment_offers.size() == 3 and world.hud.augment_panel.visible, "guest receives opening offer and renders the panel"):
		get_tree().quit(1)
		return
	var first: String = ch.augment_offers[0]
	world.send_command("augment_reroll", [0, 0, first])
	for i in 30:
		await get_tree().create_timer(0.1).timeout
		if ch.augment_offers[0] != first:
			break
	if not _mayhem_check(ch.augment_rerolled[0], "guest receives rerolled card"):
		get_tree().quit(1)
		return
	var replacement: String = ch.augment_offers[0]
	world.send_command("augment_pick", [0, 0, replacement])
	for i in 30:
		await get_tree().create_timer(0.1).timeout
		if ch.augments == [replacement] and ch.augment_offers.is_empty():
			_mayhem_result(true, "[mayhem net guest]")
			return
	_mayhem_result(_mayhem_check(false, "guest did not receive confirmation"), "[mayhem net guest]")


func _mayhem_check(condition: bool, text: String) -> bool:
	if not condition:
		push_error("[aram] " + text)
	return condition


func _mayhem_result(ok: bool, prefix: String) -> void:
	print(prefix, " passed" if ok else " failed")
	get_tree().quit(0 if ok else 1)


## --auto=practice --map=arena --char=null --selftest=attack_items --autobuy=0 --fog=0
func _test_attack_items() -> void:
	var c := world.local_champion
	if not _check(c.char_id == "null", "attack_items requires --char=null"):
		get_tree().quit(1)
		return
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	c.rune_state = null
	c.items.fill(null)
	c._items_changed()
	c.max_ranks()
	c.base_stats.crit_chance = 1.0
	c.base_stats.crit_damage = 2.0
	c.recompute_stats()
	c.teleport(Vector2(900, 750))
	var target: Dummy = world.spawn("dummy", {"pos": c.global_position + Vector2(200, 0), "hp": 100000.0})
	c.perform_attack(target, 0.0)
	for shot in world.entities.values().filter(func(e): return e is Projectile):
		shot._physics_process(1.0)
	var ok := _check(is_equal_approx(target.total_taken, c.stats.attack_damage * 2.0),
		"Null's guaranteed basic crit deals twice normal damage")
	var numbers := world.fx_layer.get_children().filter(func(e): return e is Fx and e.kind == "num")
	ok = _check(not numbers.is_empty() and numbers[-1].d.text.ends_with("!") and numbers[-1].d.big,
		"basic crit damage has an emphasized critical number") and ok

	c.mana = c.stats.max_mana
	ok = _check(c.cast("w", c.global_position, 0), "Null can cast W for crit tests") and ok
	c.recompute_stats()
	var before := target.total_taken
	c.trigger("attack", target, null, {"crit_hit": true, "onhit": true})
	var w_damage: float = 80.0 + 0.2 * c.stats.ability_power
	ok = _check(is_equal_approx(target.total_taken - before, w_damage * 2.0),
		"Null W inherits the attack crit multiplier exactly once") and ok
	numbers = world.fx_layer.get_children().filter(func(e): return e is Fx and e.kind == "num")
	ok = _check(not numbers.is_empty() and numbers[-1].d.text.ends_with("!"),
		"Null W critical on-hit damage is marked as a crit") and ok
	before = target.total_taken
	c.trigger("attack", target, null, {"crit_hit": false, "onhit": true})
	numbers = world.fx_layer.get_children().filter(func(e): return e is Fx and e.kind == "num")
	ok = _check(is_equal_approx(target.total_taken - before, w_damage) and not numbers[-1].d.text.ends_with("!"),
		"Null W normal on-hit damage is not multiplied or marked critical") and ok
	var mon: Monster = world.spawn("monster", {"kind": "red_brambleback", "pos": c.global_position + Vector2(0, 300),
		"home": c.global_position + Vector2(0, 300), "camp": -1, "level": 11})
	mon.base_stats.magic_resist = 0.0
	mon.recompute_stats()
	mon.hp = mon.stats.max_hp
	before = mon.hp
	c.trigger("attack", mon, null, {"crit_hit": true, "onhit": true})
	ok = _check(is_equal_approx(before - mon.hp, 120.0), "Null W crits still respect the 120 monster cap") and ok
	world.despawn(mon)

	c.statuses.clear()
	c.items[0] = c.new_instance("runaans_hurricane")
	c._items_changed()
	c.recompute_stats()
	var others: Array[Dummy] = []
	for offset in [Vector2(200, 100), Vector2(200, -100), Vector2(300, 0)]:
		others.append(world.spawn("dummy", {"pos": c.global_position + offset, "hp": 100000.0}))
	c.trigger("attack", target, null, {"crit_hit": true, "onhit": true})
	ok = _check(world.entities.values().all(func(e): return not e is Projectile),
		"replaying on-hit effects does not launch Runaan bolts") and ok
	before = target.total_taken
	c.perform_attack(target, 0.0)
	var shots := world.entities.values().filter(func(e): return e is Projectile)
	ok = _check(shots.size() == 3, "one ranged attack launches the main shot and exactly two Runaan bolts") and ok
	for shot in shots:
		shot._physics_process(1.0)
	ok = _check(world.entities.values().all(func(e): return not e is Projectile),
		"Runaan bolt on-hit events never create more bolts") and ok
	ok = _check(is_equal_approx(target.total_taken - before, c.stats.attack_damage * 2.0 + 30.0),
		"the primary target receives its attack and Peck exactly once") and ok
	var bolt_damage: float = 0.4 * c.stats.attack_damage * 2.0 + 30.0
	ok = _check(others.filter(func(u): return is_equal_approx(u.total_taken, bolt_damage)).size() == 2
		and others.filter(func(u): return u.total_taken == 0.0).size() == 1,
		"only two secondary targets receive a critical bolt and Peck once each") and ok
	print("[attack_items] ", "passed" if ok else "failed")
	get_tree().quit(0 if ok else 1)


func _test_classic_items() -> void:
	var player := world.local_champion
	var start := Vector2(900, 750)
	player.teleport(start)
	var enemy: Champion = world.spawn("champion", {"team": 1, "peer": 999, "character": "honk_lord",
		"name": "Enemy", "pos": start + Vector2(150, 0)})
	var cannon: Minion = world.spawn("minion", {"team": 0, "lane": 0, "type": "siege", "pos": start + Vector2(0, 250)})
	var melee: Minion = world.spawn("minion", {"team": 0, "lane": 0, "type": "melee", "pos": start + Vector2(0, -250)})
	var enemy_minion: Minion = world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": start + Vector2(0, 350)})
	var tower: Tower = world.spawn("tower", {"team": 1, "pos": start + Vector2(1000, 0)})
	var structure_hit := tower.take_damage(10.0, player, "true", {"ability": "q"})
	var cannon_hit := cannon.attack_damage_against(tower)
	player.items[0] = player.new_instance("prowlers_claw")
	player.items[1] = player.new_instance("hullbreaker")
	player._items_changed()
	await get_tree().create_timer(0.55).timeout
	var ok := _check(is_equal_approx(tower.take_damage(10.0, player, "true", {"ability": "q"}), structure_hit * 1.2),
		"Hullbreaker amplifies non-attack structure damage")
	ok = _check(is_equal_approx(cannon.attack_damage_against(tower), cannon_hit * 3.0)
		and cannon.stats.armor > cannon.base_stats.armor and is_equal_approx(melee.stats.armor, melee.base_stats.armor),
		"Hullbreaker empowers siege minions but not melee minions") and ok
	ok = _check(not player.use_item(0, enemy_minion.global_position, enemy_minion.net_id), "Sandswipe rejects enemy minions") and ok
	var base_hit := enemy.take_damage(10.0, player, "true")
	ok = _check(player.use_item(0, enemy.global_position, enemy.net_id), "Sandswipe accepts an enemy champion") and ok
	await get_tree().create_timer(0.35).timeout
	ok = _check(player.global_position.x > enemy.global_position.x
		and is_equal_approx(enemy.take_damage(10.0, player, "true"), base_hit * 1.15),
		"Sandswipe lands past its target and amplifies follow-up damage") and ok
	world.spawn("champion", {"team": 0, "peer": 998, "character": "mender",
		"name": "Ally", "pos": player.global_position + Vector2(0, 150)})
	await get_tree().create_timer(0.6).timeout
	ok = _check(is_equal_approx(tower.take_damage(10.0, player, "true", {"ability": "q"}), structure_hit)
		and is_equal_approx(cannon.attack_damage_against(tower), cannon_hit),
		"A nearby ally disables both Hullbreaker bonuses") and ok
	print("[classic_items] ", "passed" if ok else "failed")
	get_tree().quit(0 if ok else 1)


func _test_match_fixes() -> void:
	var player := world.local_champion
	var center := world.map.size * 0.5
	var shop := world.hud.shop
	player.gold = 500.0
	var spawn := player.global_position
	player.teleport(center)
	var ok := _check(player.buy("boots") == player.shop_closed_reason() and not player.has_item("boots")
		and is_equal_approx(player.gold, 500.0), "practice rejects an affordable purchase away from base")
	player.teleport(spawn)
	shop.toggle()
	await get_tree().process_frame
	await get_tree().process_frame
	shop._build.set_ids(["boots"])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = shop._build.get_global_transform_with_canvas() * shop._build.cells[0].r.get_center()
	click.global_position = click.position
	get_viewport().push_input(click, true)
	var purchased = player.item_def(0)
	ok = _check(purchased != null and purchased.id == "boots" and is_equal_approx(player.gold, 200.0),
		"right-clicking the build row at base buys boots exactly once") and ok
	click.pressed = false
	get_viewport().push_input(click, true)
	shop.toggle()
	var focus_button := Button.new()
	world.hud.ui_root.add_child(focus_button)
	focus_button.grab_focus()
	var scoreboard_key := Controls.event_from_code(Controls.code_of("scoreboard").get_slice("|", 0))
	scoreboard_key.pressed = true
	get_viewport().push_input(scoreboard_key)
	await get_tree().process_frame
	await get_tree().process_frame
	var scores := world.hud.scores
	ok = _check(scores.visible and focus_button.has_focus(), "the scoreboard key opens scores without changing GUI focus") and ok
	var motion := InputEventMouseMotion.new()
	motion.position = scores.get_global_transform_with_canvas() * Vector2(486, 72)
	motion.global_position = motion.position
	get_viewport().push_input(motion, true)
	var item_id := scores._get_tooltip(Vector2(486, 72))
	ok = _check(get_viewport().gui_get_hovered_control() == scores and item_id == "boots"
		and scores._get_tooltip(Vector2(522, 72)) == "", "scoreboard receives hover and only occupied slots show items") and ok
	scoreboard_key.pressed = false
	get_viewport().push_input(scoreboard_key)
	ok = _check(not scores.visible, "releasing the scoreboard key closes scores") and ok
	focus_button.queue_free()

	var buff := {"type": "buff", "id": "test_guard", "target": "self", "duration": 3.0, "max_stacks": 3}
	Effects.run(buff, {"caster": player})
	Effects.run(buff, {"caster": player})
	Effects.run({"type": "buff", "id": "test_hidden", "target": "self", "duration": 9.0, "hidden": true}, {"caster": player})
	var buffs := player.hotbar_buffs()
	ok = _check(buffs.size() == 1 and buffs[0][0] == "Test Guard" and buffs[0][2] == 2
		and absf(float(buffs[0][1]) - world.time - 3.0) < 0.01, "only the visible buff appears with its refreshed expiry and stacks") and ok
	world._rpc_hotbar_buffs(buffs)
	player.puppet = true
	ok = _check(player.hotbar_buffs() == buffs, "a guest reads the owner's replicated buff row rather than local statuses") and ok
	player.puppet = false
	player._update_statuses(3.1)
	ok = _check(player.hotbar_buffs().is_empty() and not player.find_status("test_hidden").is_empty(), "expired buffs leave the hotbar") and ok
	player.remove_status_id("test_hidden")

	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	player.teleport(center + Vector2(300, 0))
	var minion: Minion = world.spawn("minion", {"team": 1 - player.team, "pos": center})
	minion._think(1.0)
	ok = _check(minion.attack_target == player, "nearby enemy draws minion aggro") and ok
	minion.teleport(center + Vector2(460, 0))
	player.teleport(center + Vector2(560, 0))
	minion._think(1.0)
	minion._think(1.0)
	ok = _check(minion.attack_target == null and minion.move_goal == center,
		"minion returns to its chase origin even if the champion remains in reach") and ok

	var xp_before := player.xp
	minion.die(player)
	ok = _check(is_equal_approx(player.xp - xp_before, 61.75), "solo melee minion awards 95% of its 65 XP") and ok
	var ally: Champion = world.spawn("champion", {"peer": 999, "team": player.team, "character": player.char_id,
		"name": "Ally", "pos": player.global_position})
	xp_before = player.xp
	var shared: Minion = world.spawn("minion", {"team": 1 - player.team, "pos": center})
	shared.die(player)
	ok = _check(is_equal_approx(player.xp - xp_before, 40.3) and is_equal_approx(ally.xp, 40.3),
		"nearby allies split a 124% minion XP pool") and ok
	world.despawn(ally)
	world.champions.erase(999)
	player.xp = 0.0
	for i in 7:
		var lane_minion: Minion = world.spawn("minion", {"team": 1 - player.team, "pos": center,
			"type": "ranged" if i in [3, 4, 5] else "melee"})
		lane_minion.die(player)
		if i == 5:
			ok = _check(player.level == 1, "one solo wave does not grant level 2") and ok
	ok = _check(player.level == 2, "one solo wave plus one melee minion grants level 2") and ok
	world.camera.global_position = player.global_position
	world.camera.reset_smoothing()
	world.camera.force_update_scroll()
	var inspect_motion := InputEventMouseMotion.new()
	inspect_motion.position = world.get_canvas_transform() * player.global_position
	get_viewport().push_input(inspect_motion, true)
	var inspect_click := InputEventMouseButton.new()
	inspect_click.button_index = MOUSE_BUTTON_LEFT
	inspect_click.pressed = true
	inspect_click.position = inspect_motion.position
	get_viewport().push_input(inspect_click, true)
	ok = _check(world.hud.inspected_unit == player, "left-click selects a champion for inspection") and ok
	world.hud._update_inspection()
	ok = _check(world.hud.inspect_label.text.contains("Radius %.0f" % player.radius), "inspection shows the champion gameplay radius") and ok
	var tower: Tower = world.spawn("tower", {"team": player.team, "pos": center - Vector2(300, 0)})
	var lane_unit: Minion = world.spawn("minion", {"team": player.team, "pos": center - Vector2(150, 0)})
	ok = _check(world.inspect_at(tower.global_position) == tower and world.inspect_at(lane_unit.global_position) == lane_unit,
		"inspection can select structures and lane minions") and ok
	ok = _check(world.inspect_at(center - Vector2(600, 0)) == null and world.hud.inspected_unit == null,
		"clicking empty ground clears inspection") and ok
	print("[matchfixes] ", "passed" if ok else "failed")
	await get_tree().create_timer(1.0, true, false, true).timeout
	get_tree().quit(0 if ok else 1)


func _test_windup() -> void:
	var at := world.map.size * 0.5
	var target: Dummy = world.spawn("dummy", {"pos": at + Vector2(70.0, 0.0)})
	var minion: Minion = world.spawn("minion", {"team": 0, "pos": at})
	var ok := true
	var tick := 1.0 / 60.0
	minion.attack_target = target
	minion._act(tick)
	ok = _check(minion.windup_left >= 0.3 and target.total_taken == 0.0, "melee minion winds up instead of dealing instant damage") and ok
	target.global_position = at + Vector2(minion.attack_reach(target) + 10.0, 0.0)
	minion._act(tick)
	ok = _check(minion.windup_left == 0.0 and target.total_taken == 0.0, "leaving attack reach cancels windup without damage") and ok
	target.global_position = at + Vector2(70.0, 0.0)
	for i in 12:
		minion._act(tick)
	ok = _check(target.total_taken == 0.0, "minion cannot hit during its startup") and ok
	for i in 12:
		minion._act(tick)
	ok = _check(is_equal_approx(target.total_taken, minion.stats.attack_damage), "staying in reach lets exactly one attack release") and ok
	ok = _check(minion.recovery_lock > 0.0 and minion.velocity == Vector2.ZERO, "attack release starts locked recovery") and ok
	minion.recovery_lock = 0.0
	minion.attack_cd = 0.0
	for i in 13:
		minion._act(tick)
	ok = _check(minion.attack_committed(), "the second part of startup commits the attack") and ok
	minion.cancel_attack_windup()
	target.global_position = at + Vector2(minion.attack_reach(target) + 100.0, 0.0)
	for i in 12:
		minion._act(tick)
	ok = _check(minion.recovery_lock > 0.0 and is_equal_approx(target.total_taken, minion.stats.attack_damage),
		"committed attack plays through recovery but misses an out-of-range target") and ok
	var ember := world.local_champion
	if not _check(ember != null and ember.char_id == "ember", "windup test requires --char=ember"):
		get_tree().quit(1)
		return
	ember.max_ranks()
	var before := world.entities.size()
	ok = _check(ember.cast("q", ember.global_position + Vector2.RIGHT * 400.0, 0)
		and ember.windup_left > 0.2 and world.entities.size() == before, "fireball cues before spawning its projectile") and ok
	for i in 12:
		ember._think(tick)
	ok = _check(world.entities.size() == before, "fireball is not released early") and ok
	for i in 13:
		ember._think(tick)
	var fireball: Projectile
	for e in world.entities.values():
		if e is Projectile:
			fireball = e
	ok = _check(ember.windup_left == 0.0 and fireball != null and world.entities.size() == before + 1,
		"fireball launches at the end of startup") and ok
	if fireball != null:
		var origin := fireball.global_position
		fireball._physics_process((fireball.max_dist + 10.0) / fireball.speed)
		ok = _check(fireball.done and is_equal_approx(origin.distance_to(fireball.global_position), 900.0),
			"fireball ends at its authored range instead of overshooting") and ok
	var walk_start := at - Vector2(800, 0)
	ember.teleport(walk_start)
	ember.move_goal = walk_start + Vector2(500, 0)
	await get_tree().physics_frame
	walk_start = ember.global_position
	for i in Engine.physics_ticks_per_second:
		await get_tree().physics_frame
	var distance := ember.global_position.distance_to(walk_start)
	ok = _check(absf(distance - 330.0) <= 0.1, "Ember walks 330 world units in one second (got %.1f)" % distance) and ok
	print("[windup] ", "passed" if ok else "failed")
	await get_tree().create_timer(1.0, true, false, true).timeout
	get_tree().quit(0 if ok else 1)


## Aether Rift: layout invariants, brush vision and the jungle (aggro, leash, rewards, objectives).
##   godot --headless --path . -- --auto=practice --map=rift --char=ember --selftest=rift
func _test_rift() -> void:
	var m := world.map
	var jg := world.jungle
	var blue := world.local_champion
	if not _check(jg != null and m.mirror_mode == "rotate" and blue != null, "rift test requires --map=rift"):
		get_tree().quit(1)
		return
	var ok := true
	var per_team := [0, 0]
	var on_lane := true
	for s in world.structures:
		per_team[s.team] += 1
		if s.lane >= 0:
			on_lane = on_lane and m.nearest_lane(s.global_position) == s.lane
	ok = _check(per_team == [15, 15], "each team has a Nexus, two Nexus turrets, three inhibitors and nine lane turrets") and ok
	ok = _check(m.lane_count() == 3 and on_lane, "three lanes, and every mirrored turret/inhibitor guards the lane it stands on") and ok
	ok = _check(m.spawn_point(1).is_equal_approx(m.size - m.spawn_point(0)), "the red base is the blue base rotated 180 degrees") and ok
	for i in m.lane_count():
		var l: PackedVector2Array = m.lanes[i]
		ok = _check(_reachable(l[0], l[l.size() - 1]), "%s lane connects both bases" % m.lane_name(i)) and ok
	for c in m.camps:
		ok = _check(not m.is_wall(c.pos) and _reachable(m.spawn_point(0), c.pos), "%s camp (side %d) is reachable" % [c.kind, c.side]) and ok
	var alcoves_ok := true
	for rotate in [false, true]:
		var pocket := Vector2(1020, 1010)
		var door_a := Vector2(1290, 3400)
		var door_b := Vector2(3400, 1290)
		if rotate:
			pocket = m.mirror_point(pocket)
			door_a = m.mirror_point(door_a)
			door_b = m.mirror_point(door_b)
		alcoves_ok = alcoves_ok and not m.blocked_at(pocket, 135.0) and m.brush_at(pocket) > 0
		alcoves_ok = alcoves_ok and not m.blocked_at(door_a, 190.0) and not m.blocked_at(door_b, 190.0)
		alcoves_ok = alcoves_ok and _reachable(door_a, pocket) and _reachable(pocket, door_b)
	ok = _check(alcoves_ok, "both alcoves have concealed pockets and two playable exits") and ok

	var first_blue := _camp("blue", 0)
	var saved_time := world.time
	var physics_enabled := world.is_physics_processing()
	world.set_physics_process(false)
	world.time = 64.999
	world._waves()
	ok = _check(world.wave_count == 0, "first wave does not spawn early") and ok
	world.time = 65.0
	world._waves()
	ok = _check(world.wave_count == 1 and world.next_wave_at == 95.0 and world.units.filter(func(u): return u is Minion).size() == 6,
		"first minion spawns on each route at 1:05 without an extra simulation tick") and ok
	world.time = 65.792
	world._run_scheduled()
	ok = _check(world.units.filter(func(u): return u is Minion).size() == 12, "second minion uses the exact wave-relative spawn time") and ok
	world.time = 70.0
	world._run_scheduled()
	for u in world.units.duplicate():
		if u is Minion:
			world.despawn(u)
	world.time = 90.0
	world.hud.show_scores(true)
	await get_tree().process_frame
	await get_tree().process_frame
	ok = _check(world.hud._score_boxes.any(func(b):
		return b[2][1] == first_blue.pos and str(b[2][2]).ends_with("spawns at 1:30")),
		"jungle timer does not report a camp as up before the spawn state arrives") and ok
	world.hud.show_scores(false)
	world.time = saved_time
	world.set_physics_process(physics_enabled)

	# ---- brush
	var usable_brush := true
	for patch in m.brushes:
		var center := Vector2.ZERO
		for p in patch:
			center += p
		center /= patch.size()
		var brush_id := m.brush_at(center)
		usable_brush = usable_brush and brush_id > 0 and _reachable(m.spawn_point(0), center)
		for k in 8:
			var inside := center + Vector2.from_angle(TAU * k / 8.0) * 120.0
			usable_brush = usable_brush and not m.is_wall(inside) and m.brush_at(inside) == brush_id
	ok = _check(usable_brush, "every brush patch is reachable and has room to maneuver while concealed") and ok
	var covered_routes := true
	for p in [Vector2(1030, 3650), Vector2(980, 5300), Vector2(2370, 2080),
			Vector2(11350, 13855), Vector2(10330, 13200), Vector2(6270, 6550),
			Vector2(8060, 8530), Vector2(4270, 6340), Vector2(8050, 10500)]:
		covered_routes = covered_routes and m.brush_at(p) > 0 and m.brush_at(m.size - p) > 0
	ok = _check(covered_routes, "both sides have brush for lane ambushes, jungle entries and river rotations") and ok
	var red: Champion = world.spawn("champion", {"peer": 4242, "team": 1, "character": blue.char_id, "name": "Red", "pos": m.size * 0.5})
	var b: PackedVector2Array = m.brushes[0]
	var spot := Vector2.ZERO
	for p in b:
		spot += p
	spot /= b.size()
	var outside := Vector2.INF
	for k in 16:
		var q := spot + Vector2.from_angle(TAU * k / 16.0) * 450.0
		if m.brush_at(q) == 0 and not m.is_wall(q) and m.sight_clear(q, spot):
			outside = q
			break
	ok = _check(m.brush_at(spot) > 0 and outside != Vector2.INF, "brush has an inside and a clear outside") and ok
	red.teleport(spot)
	blue.teleport(outside)
	_vision()
	ok = _check(not world.can_see(red, 0) and world.can_see(blue, 1), "a champion in brush is hidden from enemies outside, and still sees out") and ok
	var ward: Summon = world.spawn("summon", {"team": 0, "pos": spot + Vector2(0, 20), "ward": true, "stationary": true, "stats": {"vision": 900.0}})
	_vision()
	ok = _check(world.can_see(red, 0), "a ward inside the brush reveals it") and ok
	world.despawn(ward)
	blue.teleport(spot + Vector2(0, -20))
	_vision()
	ok = _check(world.can_see(red, 0), "standing in the same brush reveals who is inside") and ok
	blue.teleport(outside)
	blue.take_damage(20.0, red, "magic", {"ability": "q"})
	red.flags = red._compute_flags()
	_vision()
	ok = _check(not world.can_see(red, 0), "a skillshot from brush does not reveal its caster") and ok
	red.perform_attack(blue, 0.0)
	red.flags = red._compute_flags()
	_vision()
	ok = _check(world.can_see(red, 0), "a basic attack from brush reveals the attacker") and ok
	red._update_statuses(World.COMBAT_REVEAL + 0.1)
	red.flags = red._compute_flags()
	_vision()
	ok = _check(not world.can_see(red, 0), "the brush reveal wears off") and ok
	world.fog.dark = false
	red.teleport(m.spawn_point(1))
	red.add_status({"type": "stealth", "time": 5.0}, red, "test_stealth")
	red.flags = red._compute_flags()
	_vision()
	ok = _check(not world.can_see(red, 0), "with fog of war off, stealth still hides champions outside brush") and ok
	blue.teleport(red.global_position + red.global_position.direction_to(m.size * 0.5) * 350.0)
	red.perform_attack(blue, 0.0)
	red.flags = red._compute_flags()
	_vision()
	ok = _check(m.brush_at(red.global_position) == 0 and world.can_see(red, blue.team) and red.has_status("stealth"),
		"a basic attack in the open reveals a stealthed attacker without removing stealth") and ok
	red._update_statuses(World.COMBAT_REVEAL + 0.1)
	red.flags = red._compute_flags()
	_vision()
	ok = _check(not world.can_see(red, blue.team), "the attacker is hidden again after the reveal wears off") and ok
	red.statuses.clear()
	red.flags = red._compute_flags()
	_vision()
	ok = _check(world.can_see(red, 0), "with fog of war off, champions outside brush are visible") and ok
	world.fog.dark = true
	red.teleport(m.spawn_point(1))
	ok = _test_rift_plants(blue, red) and ok

	# ---- jungle camps
	world.time = 89.999
	jg.tick(0.01)
	ok = _check(jg.camps.all(func(camp): return camp.alive.is_empty()), "no regular camp or objective spawns before 1:30") and ok
	world.time = 90.0
	jg.tick(0.01)
	var bc := _camp("blue", 0)
	var sentinel: Monster = bc.alive[0] if not bc.alive.is_empty() else null
	ok = _check(sentinel != null and sentinel.kind_id == "blue_sentinel", "Blue Sentinel spawns at 1:30") and ok
	if sentinel == null:
		get_tree().quit(1)
		return
	var gromp := _camp("gromp", 0)
	var krugs := _camp("krugs", 0)
	world.time = 101.999
	jg.tick(0.01)
	ok = _check(gromp.alive.is_empty() and krugs.alive.is_empty(), "Gromp and Krugs do not spawn with the other camps") and ok
	world.time = 102.0
	jg.tick(0.01)
	ok = _check(gromp.alive.size() == 1 and krugs.alive.size() == 2, "Gromp and Krugs first spawn at 1:42") and ok
	blue.teleport(sentinel.home + Vector2(0, 250))
	sentinel.take_damage(50.0, blue, "physical", {"attack": true})
	ok = _check(sentinel.attack_target == blue, "a monster fights back when hit") and ok
	blue.teleport(m.nearest_open(sentinel.home + Vector2(0, 2600)))
	sentinel._think(0.3)
	ok = _check(sentinel.resetting, "leaving the leash range makes the monster reset") and ok
	sentinel.global_position = sentinel.home
	sentinel._think(0.1)
	ok = _check(not sentinel.resetting and is_equal_approx(sentinel.hp, sentinel.stats.max_hp), "a reset monster is back at full health") and ok
	var wc := _camp("wolves", 0)
	blue.teleport(wc.pos + Vector2(0, 250))
	wc.alive[0].take_damage(10.0, blue, "physical", {"attack": true})
	ok = _check(wc.alive.size() == 3 and wc.alive.all(func(w): return w.attack_target == blue), "hitting one wolf aggroes the whole camp") and ok
	blue.teleport(sentinel.home + Vector2(0, 250))
	var gold := blue.gold
	var xp := blue.xp + blue.level * 10000.0
	sentinel.take_damage(1.0e6, blue, "true")
	ok = _check(not blue.find_status("crest_of_insight").is_empty(), "killing Blue Sentinel grants Crest of Insight") and ok
	ok = _check(blue.gold - gold >= 89.9 and blue.xp + blue.level * 10000.0 > xp, "monsters give gold and experience to their killer") and ok
	ok = _check(is_equal_approx(float(bc.next), world.time + 300.0), "Blue Sentinel respawns after five minutes") and ok
	var bram: Monster = _camp("red", 0).alive[0]
	blue.summoners = ["flash", "smite"]
	blue.sum_cd = [0.0, 0.0]
	blue.teleport(bram.global_position + Vector2(0, 300))
	_vision()
	var before := bram.hp
	ok = _check(blue.use_summoner(1, bram.global_position, bram.net_id) and before - bram.hp >= 599.0, "Smite deals 600 true damage to a monster") and ok
	bram.take_damage(1.0e6, blue, "true")
	ok = _check(not blue.find_status("crest_of_cinders").is_empty(), "killing Red Brambleback grants Crest of Cinders") and ok
	var wolf: Monster = wc.alive[1]
	blue.teleport(m.spawn_point(0))
	var minion: Minion = world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": wolf.global_position + Vector2(60, 0)})
	ok = _check(minion._find_target() == null, "minions ignore jungle monsters") and ok
	world.despawn(minion)
	red.teleport(blue.global_position + Vector2(120, 0))
	jg.give_buff(red, "blue")
	blue.find_status("crest_of_insight").time = 5.0
	blue.take_damage(1.0e6, red, "true")
	ok = _check(blue.dead and not red.find_status("crest_of_insight").is_empty() and not red.find_status("crest_of_cinders").is_empty(),
		"killing a buff holder takes over their buffs") and ok
	ok = _check(float(red.find_status("crest_of_insight").time) > 100.0, "taking over a shorter buff keeps your own longer one") and ok
	blue.respawn()
	red.teleport(m.spawn_point(1))

	# ---- Rift Scuttler, Drakes, Elder, Baron
	var top_crab := _camp("scuttle", 0)
	var other_crab := _camp("scuttle", 1)
	world.time = 194.999
	jg.tick(0.01)
	ok = _check(top_crab.alive.is_empty() and other_crab.alive.is_empty(), "no Scuttlers before 3:15") and ok
	world.time = 195.0
	jg.tick(0.01)
	if not _check(top_crab.alive.size() == 1 and other_crab.alive.size() == 1, "both initial Scuttlers spawn at 3:15"):
		get_tree().quit(1)
		return
	var crab: Monster = top_crab.alive[0]
	blue.teleport(crab.global_position + Vector2(0, 150))
	crab.take_damage(1.0e6, blue, "true")
	var shrine: Summon = null
	for e in world.entities.values():
		if e is Summon and e.display_name == "Speed Shrine" and e.team == 0:
			shrine = e
	shrine.flags = shrine._compute_flags() if shrine != null else 0
	ok = _check(shrine != null and not shrine.targetable(), "killing the Rift Scuttler leaves an untargetable vision shrine") and ok
	ok = _check(is_inf(float(top_crab.next)) and float(other_crab.next) < 0.0, "first Scuttler death waits for the other river") and ok
	world.time = 200.0
	other_crab.alive[0].take_damage(1.0e6, blue, "true")
	var next_crab: Array = [top_crab, other_crab].filter(func(c): return is_finite(float(c.next)))
	ok = _check(next_crab.size() == 1 and float(next_crab[0].next) == 350.0,
		"only one river is scheduled 2:30 after the second Scuttler dies") and ok
	var replicated := Jungle.new(world)
	replicated.apply_state(jg.state())
	ok = _check(replicated.camps[top_crab.id].next == top_crab.next and replicated.camps[other_crab.id].next == other_crab.next,
		"guest camp timers preserve the scheduled and unscheduled Scuttler states") and ok
	world.time = 300.0
	jg.tick(0.01)
	var ally: Champion = world.spawn("champion", {"peer": 4243, "team": 0, "character": blue.char_id, "name": "Ally", "pos": m.spawn_point(0)})
	ally.take_damage(1.0e6, red, "true")
	var dc := _camp("dragon", -1)
	var taken := []
	for k in 4:
		var d: Monster = dc.alive[0]
		taken.append(d.element)
		blue.teleport(m.nearest_open(d.global_position + Vector2(0, 300)))
		d.take_damage(1.0e6, blue, "true")
		world.time = float(dc.next)
		jg.tick(0.01)
	ok = _check(jg.drakes[0] == taken and jg.soul[0] == taken[3], "four drakes grant the team their Dragon Soul (%s)" % str(taken)) and ok
	ok = _check(int(blue.find_status("drake_" + str(taken[0])).get("stacks", 0)) == taken.count(taken[0]), "drake bonuses stack per element") and ok
	ally.respawn()
	ok = _check(ally.find_status("drake_" + str(taken[0])).get("stacks", 0) == taken.count(taken[0]) and not ally.find_status("dragon_soul").is_empty(),
		"a teammate who was dead during the drakes gets the stacks and Soul on respawn") and ok
	var elder: Monster = dc.alive[0]
	ok = _check(elder.kind_id == "elder_dragon", "the Elder Dragon replaces drakes once a soul is claimed") and ok
	blue.teleport(m.nearest_open(elder.global_position + Vector2(0, 300)))
	elder.take_damage(1.0e6, blue, "true")
	red.teleport(blue.global_position + Vector2(150, 0))
	red.hp = red.stats.max_hp * 0.15
	red.take_damage(5.0, blue, "physical", {"attack": true})
	ok = _check(red.dead, "Aspect of the Elder executes champions below 20% health") and ok
	red.respawn()
	world.time = 1200.0
	jg.tick(0.01)
	var baron: Monster = _camp("baron", -1).alive[0]
	ok = _check(baron.kind_id == "baron", "Baron Nashor spawns at 20:00") and ok
	blue.teleport(m.nearest_open(baron.global_position + Vector2(0, 400)))
	baron.take_damage(1.0e6, blue, "true")
	ok = _check(not blue.find_status("hand_of_baron").is_empty(), "killing Baron grants Hand of Baron") and ok
	blue.start_recall()
	ok = _check(is_equal_approx(blue.recall_timer, 4.0 + Champion.RECALL_STARTUP), "Hand of Baron empowers recall (4s after the startup)") and ok
	blue._cancel_recall()
	var mn: Minion = world.spawn("minion", {"team": 0, "lane": 1, "type": "melee", "pos": blue.global_position + Vector2(80, 0)})
	ok = _check(is_equal_approx(mn.stats.move_speed, 325.0), "late Rift minions retain the same movement speed as the first wave") and ok
	jg._auras()
	ok = _check(mn.statuses.any(func(s): return s.key == "baron_aura"), "Hand of Baron empowers nearby minions") and ok
	var fountain := m.spawn_point(0)
	world.time = 1199.999
	ally.teleport(fountain)
	ally._tick_homeguard()
	ally.teleport(fountain + Vector2(m.fountain_radius + 100.0, 0))
	ally._tick_homeguard()
	ok = _check(ally.find_status("homeguard").is_empty(), "leaving the fountain before 20:00 grants no Homeguard") and ok
	world.time = 1200.0
	ally.teleport(fountain)
	ally._tick_homeguard()
	ally.teleport(fountain + Vector2(m.fountain_radius + 100.0, 0))
	ally._tick_homeguard()
	ally.recompute_stats()
	var departure_speed: float = ally.stats.move_speed
	ally._update_statuses(4.0)
	ally.recompute_stats()
	var midway_speed: float = ally.stats.move_speed
	ally._update_statuses(4.01)
	ally.recompute_stats()
	ok = _check(departure_speed > midway_speed and midway_speed > ally.stats.move_speed and ally.find_status("homeguard").is_empty(),
		"late fountain departure grants Homeguard and it decays to normal") and ok

	var lane_end: Vector2 = m.lane(0, 0)[-1]
	var base: Tower
	var remaining_guard: Tower
	for t: Tower in world.structures:
		if t.team != 1:
			continue
		if t.is_nexus:
			base = t
		elif t.is_nexus_turret and (remaining_guard == null or lane_end.distance_squared_to(t.global_position)
				> lane_end.distance_squared_to(remaining_guard.global_position)):
			remaining_guard = t
	for t: Tower in world.structures:
		if t.team == 1 and t != base and t != remaining_guard:
			t.die()
	remaining_guard.set_physics_process(false)
	var siege: Minion = world.spawn("minion", {"team": 0, "lane": 0, "type": "siege", "pos": lane_end})
	world.next_wave_at = world.time + m.wave_interval
	await _frames(220)
	ok = _check(base.is_protected() and siege.attack_target == remaining_guard and remaining_guard.hp < remaining_guard.stats.max_hp,
		"minions push beyond the lane endpoint and damage the last standing Nexus turret") and ok
	print("[rift] ", "passed" if ok else "failed")
	await get_tree().create_timer(1.0, true, false, true).timeout
	get_tree().quit(0 if ok else 1)


func _camp(kind: String, side: int) -> Dictionary:
	for c in world.jungle.camps:
		if c.kind == kind and (side < 0 or int(c.side) == side):
			return c
	return {}


func _test_rift_plants(blue: Champion, red: Champion) -> bool:
	var m := world.map
	var ok := true
	var saved_time := world.time
	var blue_at := blue.global_position
	var red_at := red.global_position
	var accessible := m.plants.size() == 12 and m.plants.all(func(p):
		return not m.blocked_at(p.pos, 120.0) and _reachable(m.spawn_point(0), p.pos))
	ok = _check(accessible, "all twelve plant sites are accessible") and ok
	world.time = 74.999
	world._run_scheduled()
	ok = _check(not world.units.any(func(u): return u is JunglePlant), "first Blast Cones do not grow before 1:15") and ok
	world.time = 75.0
	world._run_scheduled()
	var cone := _rift_plant("blast_cone")
	if not _check(cone != null, "first Blast Cone grows at 1:15"):
		return false
	var cone_at := cone.global_position
	blue.teleport(cone_at + Vector2(-130, 0))
	_vision()
	ok = _check(cone.take_damage(100.0, blue, "magic", {"spell": true}) == 0.0
		and world.pick_unit(cone_at, blue.team, true, 14.0, true, false, true) == cone
		and not world.query(cone_at, 60.0, blue.team).has(cone), "spells ignore a plant but it can be right-clicked") and ok
	blue.land_attack(cone, 50.0)
	var launched := blue.forced != null and bool(blue.forced.get("phase", false))
	if launched:
		blue._forced_process(0.55)
		world.time = 75.61
		world._run_scheduled()
	ok = _check(cone.dead and launched and blue.global_position.x < 1300.0 and not m.blocked_at(blue.global_position, blue.pathing_radius()),
		"Blast Cone launches the attacker over the jungle wall and onto the lane") and ok
	world.time = 180.0
	world._run_scheduled()
	var bloom := _rift_plant("scryers_bloom")
	if not _check(bloom != null, "Scryer's Bloom grows at 3:00"):
		return false
	blue.teleport(bloom.global_position + Vector2(-230, 230))
	red.teleport(bloom.global_position + Vector2(550, -550))
	blue.land_attack(bloom, 50.0)
	ok = _check(not red.find_status("scryers_bloom_0").is_empty() and world.fog._sights(blue.team).size() >= 3
		and world.fog._sights(red.team).is_empty(), "Scryer's Bloom reveals units and terrain only for the attacker team") and ok
	red.remove_status_id("scryers_bloom_0")
	world.time = 360.0
	world._run_scheduled()
	var honey := _rift_plant("honeyfruit")
	if not _check(honey != null, "Honeyfruit grows at 6:00"):
		return false
	blue.teleport(honey.global_position + Vector2(-180, 0))
	var old_hp := blue.hp
	var old_mana := blue.mana
	blue.hp = blue.stats.max_hp * 0.5
	blue.mana = 0.0
	blue.land_attack(honey, 50.0)
	var fruit := _rift_plant("fruit")
	ok = _check(fruit != null and world.units.filter(func(u): return u is JunglePlant and u.plant_type == "fruit").size() == 5,
		"Honeyfruit drops five pickups") and ok
	if fruit != null:
		blue.teleport(fruit.global_position)
		var hp_before := blue.hp
		fruit._think(0.0)
		ok = _check(not world.entities.has(fruit.net_id) and blue.hp > hp_before and blue.mana > 0.0 and blue.has_status("slow"),
			"walking over a fruit restores health and mana, slows, and consumes it") and ok
	blue.hp = old_hp
	blue.mana = old_mana
	world.time = 375.0
	world._run_scheduled()
	ok = _check(world.units.any(func(u): return u is JunglePlant and u.plant_type == "blast_cone" and u.global_position == cone_at),
		"Blast Cone regrows at its configured site and time") and ok
	world.time = saved_time
	blue.teleport(blue_at)
	red.teleport(red_at)
	return ok


func _rift_plant(type: String) -> JunglePlant:
	for u in world.units:
		if u is JunglePlant and u.plant_type == type:
			return u
	return null


func _reachable(a: Vector2, b: Vector2) -> bool:
	var m := world.map
	return not m.astar.get_id_path(m._nearest_open_cell(m.cell_of(a)), m._nearest_open_cell(m.cell_of(b))).is_empty()


func _vision() -> void:
	for t in 2:
		world.fog._collect(t)
		world.fog._compute(t)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _first_projectile(slot: String) -> Projectile:
	for e in world.entities.values():
		if e is Projectile and e.ctx.get("src_slot") == slot:
			return e
	return null


## Tester feedback (League parity): targeting ranges, walking into range, Flash mid-cast, terrain,
## structures, minions, passive gold, quick buy, item swaps, wards, runes, kill feed, camera...
##   godot --headless --path . -- --auto=practice --map=arena --char=gizmo --selftest=feedback
func _test_feedback() -> void:
	var c := world.local_champion
	if c == null or c.char_id != "gizmo" or world.map.data.get("name") != "Training Arena":
		push_error("[feedback] requires --char=gizmo --map=arena")
		get_tree().quit(1)
		return
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	var checks := {}
	c.rune_state = null
	c.recompute_stats()
	c.max_ranks()
	c.summoners = ["flash", "ignite"]
	c.sum_cd = [0.0, 0.0]
	var center := Vector2(1440, 900)

	# Targeted spells reach their range center to center; further away they walk into range first.
	c.teleport(center)
	var foe: Champion = world.spawn("champion", {"peer": 2001, "team": 1, "character": "honk_lord", "name": "Foe", "pos": center + Vector2(640, 0)})
	foe.rune_state = null
	checks["Ignite (600) no longer reaches 640 units away"] = not c.use_summoner(1, foe.global_position, foe.net_id)
	c.command("summoner", [1, foe.global_position, foe.net_id])
	checks["an out-of-range Ignite walks into range instead of failing"] = c.pending_cast != null and c.move_goal is Vector2
	await _frames(40)
	checks["... and goes off once within 600"] = c.pending_cast == null and c.sum_cd[1] > 0.0 and not foe.find_status("ignite").is_empty() \
		and c.global_position.distance_to(foe.global_position) <= 601.0
	foe.cleanse()
	foe.statuses.clear()

	c.teleport(center)
	c.mana = c.stats.max_mana
	c.cooldowns.w = 0.12
	var spot := center - Vector2(800, 0)
	c.command("cast", ["w", spot, 0])
	checks["a standard ability buffers a press just before its cooldown ends"] = c.pending_cast == null and c._buffered != null
	await _frames(12)
	checks["a buffered trap retains the walk-into-range order"] = c.pending_cast != null and c.cooldowns.w == 0.0
	await _frames(70)
	var trap_ok := false
	for e in world.entities.values():
		if e is Zone and e.global_position.distance_to(spot) < 2.0:
			trap_ok = true
	checks["... the champion walks up and places it at the cursor"] = trap_ok and c.pending_cast == null
	c.command("move", [center])
	checks["a move order cancels a queued cast"] = c.pending_cast == null

	# Flash during a cast: the spell comes out where you land.
	c.teleport(Vector2(600, 1250))
	c.cooldowns.q = 0.0
	c.mana = c.stats.max_mana
	c.sum_cd[0] = 0.0
	var cast_ok := c.cast("q", Vector2(1600, 1250), 0)
	var flashed := c.use_summoner(0, Vector2(600, 1650), 0)
	checks["Flash can be used while Piercing Bolt charges"] = cast_ok and flashed and c.casting != null
	await _frames(24)
	var bolt := _first_projectile("q")
	checks["... and the bolt leaves from where Gizmo landed"] = bolt != null and absf(bolt.global_position.y - c.global_position.y) < 20.0 \
		and c.global_position.y > 1500.0
	if bolt != null:
		world.despawn(bolt)

	# Skillshots and dashes go over terrain (the wall spans x 768-912 at y 312-456).
	c.teleport(Vector2(560, 384))
	c.cooldowns.q = 0.0
	c.cast("q", Vector2(1600, 384), 0)
	await _frames(45)
	bolt = _first_projectile("q")
	checks["Piercing Bolt flies over terrain"] = bolt != null and bolt.global_position.x > 960.0
	if bolt != null:
		world.despawn(bolt)
	c.teleport(Vector2(640, 384))
	Effects.run([{"type": "dash", "to": "aim", "distance": 500, "speed": 2500}],
		{"caster": c, "team": c.team, "pos": Vector2(1100, 384), "dir": Vector2.RIGHT, "origin": c.global_position})
	await _frames(20)
	checks["dashes cross terrain"] = c.global_position.x > 1050.0 and not world.map.is_wall(c.global_position)
	c.teleport(Vector2(640, 384))
	Effects.run([{"type": "dash", "to": "aim", "distance": 500, "speed": 2500}],
		{"caster": c, "team": c.team, "pos": Vector2(840, 384), "dir": Vector2.RIGHT, "origin": c.global_position})
	await _frames(20)
	checks["a dash ending inside terrain lands next to it"] = c.forced == null and not world.map.is_wall(c.global_position)

	# Abilities don't hit structures; basic attacks hit turrets for AD + 60% AP (magic for AP champions, never crits).
	var tower: Tower = world.spawn("tower", {"team": 1, "pos": Vector2(2300, 900)})
	Effects.run([{"type": "area", "radius": 300, "effects": [{"type": "damage", "amount": 100}]}],
		{"caster": c, "team": c.team, "pos": tower.global_position, "origin": tower.global_position, "src_slot": "q"})
	checks["area spells skip turrets"] = is_equal_approx(tower.hp, tower.stats.max_hp)
	c.base_stats.ability_power = 100.0
	c.recompute_stats()
	checks["turret damage is AD + 60% AP, as magic damage when AP beats bonus AD"] = is_equal_approx(c.attack_damage_against(tower),
		c.stats.attack_damage + 60.0) and c.attack_damage_type(tower, c.attack_def) == "magic" and c.attack_damage_type(foe, c.attack_def) == "physical"
	c.base_stats.ability_power = 0.0
	c.base_stats.crit_chance = 1.0
	c.recompute_stats()
	c.teleport(tower.global_position - Vector2(500, 0))
	c.perform_attack(tower, 0.0)
	var shot: Projectile = null
	for e in world.entities.values():
		if e is Projectile and e.mode == "attack":
			shot = e
	checks["basic attacks never crit turrets"] = shot != null and not shot.crit
	c.base_stats.crit_chance = 0.0
	c.recompute_stats()
	for e in world.entities.values():
		if e is Projectile:
			world.despawn(e)
	world.despawn(tower)

	# Turrets that can't be damaged yet can't be targeted.
	var outer: Tower = world.spawn("tower", {"team": 1, "lane": 0, "order": 0, "pos": Vector2(2500, 400)})
	var inner: Tower = world.spawn("tower", {"team": 1, "lane": 0, "order": 1, "pos": Vector2(2500, 1400)})
	c.teleport(inner.global_position - Vector2(400, 0))
	c.command("attack", [inner.net_id])
	checks["clicking a protected turret doesn't attack it"] = inner.is_protected() and c.attack_target != inner
	checks["attack-move and hovering skip protected turrets"] = c.amove_pick(inner.global_position, 40.0) != inner \
		and world.pick_unit(inner.global_position, c.team, true, 14.0, true, false, true) != inner \
		and world.pick_unit(inner.global_position, c.team, true, 14.0, true) == inner
	world.despawn(outer)
	world.despawn(inner)

	# Minions: raised standard HP; other stats and turret shot fractions are unchanged.
	var expect := {"melee": [548.55, 12.0, 48.0, 21.0], "ranged": [340.4, 24.0, 48.0, 14.0], "siege": [1048.8, 41.0, 65.0, 60.0], "super": [1600.0, 230.0, 65.0, 60.0]}
	var stats_ok := true
	for type in expect:
		var m: Minion = world.spawn("minion", {"team": 1, "type": type, "pos": Vector2(2400, 1600)})
		var e: Array = expect[type]
		stats_ok = stats_ok and is_equal_approx(m.stats.max_hp, e[0]) and is_equal_approx(m.stats.attack_damage, e[1]) \
			and is_equal_approx(m.radius, e[2]) and is_equal_approx(m.gold_value, e[3]) and is_equal_approx(m.stats.move_speed, 325.0)
		if type == "melee":
			checks["minions deal half damage to champions"] = is_equal_approx(m.attack_damage_against(c), 6.0)
		world.despawn(m)
	checks["standard minions have 15% more HP with damage, size, gold, speed and super HP unchanged"] = stats_ok
	var late: Minion = world.spawn("minion", {"team": 1, "type": "melee", "pos": Vector2(2400, 1600), "upgrades": 5})
	checks["minions grow every 90 seconds and keep the 15% HP bonus"] = is_equal_approx(late.stats.max_hp, 692.0125)
	var test_turret: Tower = world.spawn("tower", {"team": 0, "pos": Vector2(2600, 1600)})
	checks["turret shots still take 45% of a melee minion's health"] = is_equal_approx(test_turret.attack_damage_against(late), late.stats.max_hp * 0.45)
	world.despawn(test_turret)
	world.despawn(late)

	# Minion targeting: minions first, unless a champion hurts an allied champion (call for help).
	var at := Vector2(2000, 1200)
	var red_minion: Minion = world.spawn("minion", {"team": 1, "type": "melee", "pos": at})
	var blue_minion: Minion = world.spawn("minion", {"team": 0, "type": "melee", "pos": at + Vector2(200, 0)})
	var red_ally: Champion = world.spawn("champion", {"peer": 2002, "team": 1, "character": "honk_lord", "name": "Red ally", "pos": at + Vector2(0, 300)})
	c.teleport(at + Vector2(-150, 200))
	c.aggro_time = -100.0
	red_minion._retarget()
	checks["minions prefer an enemy minion over a nearby champion"] = red_minion.attack_target == blue_minion
	red_ally.take_damage(10.0, c, "magic", {"ability": "q"})
	red_minion._retarget()
	checks["skillshots don't call minions for help"] = red_minion.attack_target == blue_minion
	red_ally.take_damage(10.0, c, "physical", {"attack": true})
	red_minion._retarget()
	checks["hitting an enemy champion draws its minions onto you"] = red_minion.attack_target == c
	world.despawn(red_minion)
	world.despawn(blue_minion)
	world.despawn(red_ally)
	world.champions.erase(2002)

	# Passive gold.
	var old_time := world.time
	world.time = 200.0
	c.gold = 0.0
	world._trickle(1.0)
	checks["passive gold is 16 per 10 seconds"] = is_equal_approx(c.gold, 1.6)
	world.time = 60.0
	c.gold = 0.0
	world._trickle(1.0)
	checks["... and starts at 1:50"] = c.gold == 0.0
	world.time = old_time

	# Quick buy: right-click an item you can't afford to buy the parts that use the most gold.
	c.teleport(world.map.spawn_point(c.team))
	for i in Champion.ITEM_SLOTS:
		c.items[i] = null
	c._items_changed()
	c.gold = 1500.0
	checks["quick buy picks Pickaxe + Cloak (1475) over B.F. Sword (1300)"] = c.quick_buy_plan("infinity_edge") == ["pickaxe", "cloak_of_agility"] \
		or c.quick_buy_plan("infinity_edge") == ["cloak_of_agility", "pickaxe"]
	world.hud.shop._buy("infinity_edge")
	checks["right-click quick buy spends the gold on those parts"] = c.has_item("pickaxe") and c.has_item("cloak_of_agility") and is_equal_approx(c.gold, 25.0)
	c.gold = 1300.0
	checks["... and keeps counting owned parts"] = c.quick_buy_plan("infinity_edge") == ["b_f_sword"]

	# Rearranging items outside the shop (drag one HUD slot onto another).
	var from := -1
	for i in Champion.ITEM_SLOTS:
		if c.items[i] != null and c.items[i].id == "pickaxe":
			from = i
	var drag := {"hud_item": from}
	var dropped_ok: bool = world.hud.item_boxes[5]._can_drop_data(Vector2.ZERO, drag)
	world.hud.item_boxes[5]._drop_data(Vector2.ZERO, drag)
	checks["dragging an item onto another HUD slot swaps them"] = from >= 0 and dropped_ok and c.items[5] != null and c.items[5].id == "pickaxe"

	# Ward trinket.
	c.teleport(center)
	c.trinket_charges = 0
	c.command("recall", [])
	c.command("trinket", [center + Vector2(300, 0)])
	checks["a trinket without a charge does not interrupt recall"] = c.recall_timer > 0.0
	await _frames(2)
	c.trinket_charges = 4
	c.command("trinket", [center + Vector2(300, 0)])
	checks["placing a Stealth Ward uses a charge and interrupts recall immediately"] = c.trinket_charges == 3 \
		and c.recall_timer == 0.0 and int(c.net_state()[5]) & Unit.F_RECALL == 0
	var wards := world.units.filter(func(u): return u is Summon and u.is_ward and u.owner_unit == c)
	checks["the ward has 3 health and 900 sight"] = wards.size() == 1 and is_equal_approx(wards[0].stats.max_hp, 3.0) and is_equal_approx(wards[0].stats.vision, 900.0)
	await _frames(70)
	wards[0].flags = wards[0]._compute_flags()
	checks["the ward turns invisible to enemies after a second"] = wards[0].has_status("stealth") and not world.can_see(wards[0], 1)
	for i in 3:
		c.use_trinket(center + Vector2(300, 100.0 * i))
	checks["a fourth ward replaces the oldest"] = world.units.filter(func(u): return u is Summon and u.is_ward and not u.dead and u.owner_unit == c).size() == 3

	# Oracle Lens and Farsight Alteration (swapped in the shop).
	var hidden: Summon = foe.place_ward(c.global_position + Vector2(200, 0))
	await _frames(70)
	hidden.flags = hidden._compute_flags()
	var hidden_before := world.can_see(hidden, c.team)
	c.teleport(world.map.spawn_point(c.team))
	c.trinket_kind = "ward"
	checks["swapping to Oracle Lens works in the shop"] = c.swap_trinket("oracle") == "" and c.trinket_kind == "oracle" and c.trinket_max() == 1
	c.teleport(center)
	c.trinket_charges = 1
	c.command("recall", [])
	checks["Oracle Lens starts a sweep and interrupts recall"] = c.recall_timer > 0.0 and c.use_trinket(c.global_position) \
		and c.recall_timer == 0.0 and c.trinket_charges == 0 and c.oracle_until > world.time
	await _frames(20)
	hidden.flags = hidden._compute_flags()
	checks["Oracle Lens reveals and blinds hidden enemy wards"] = not hidden_before and world.can_see(hidden, c.team) and hidden.stats.vision == 0.0
	c.teleport(world.map.spawn_point(c.team))
	c.level = 5
	checks["Farsight Alteration needs level 9"] = c.swap_trinket("farsight") != "" and c.trinket_kind == "oracle"
	c.level = 9
	c.swap_trinket("farsight")
	c.trinket_charges = 1
	var far_at := c.global_position + Vector2(2500, 0)
	c.command("recall", [])
	checks["Farsight interrupts recall and places a visible one-hit ward far away"] = c.recall_timer > 0.0 \
		and c.use_trinket(far_at) and c.recall_timer == 0.0 and world.units.any(func(u):
			return u is Summon and not u.dead and u.global_position.distance_to(far_at) < 50.0 \
				and u.display_name == "Farsight Ward" and u.owner_unit == c and is_equal_approx(u.stats.max_hp, 1.0) and not u.has_status("stealth"))
	c.trinket_kind = "ward"

	var ward_slot := c._free_slot()
	c.items[ward_slot] = c.new_instance("control_ward")
	c.command("recall", [])
	checks["placing a Control Ward consumes the item and interrupts recall"] = c.recall_timer > 0.0 \
		and c.use_item(ward_slot, c.global_position + Vector2(250, 0), 0) and c.recall_timer == 0.0 \
		and c.items[ward_slot] == null and world.units.any(func(u):
			return u is Summon and not u.dead and u.owner_unit == c and u.display_name == "Control Ward")

	# Dynamic item suggestions.
	var sugg := ItemAdvisor.suggest(c, 3)
	checks["ItemAdvisor suggests items the champion doesn't own"] = sugg.size() == 3 and sugg.all(func(sg): return not c.has_item(sg.id) and Game.items.has(sg.id))
	checks["every bundled character has a preset build"] = Game.characters.keys().all(func(id): return not BotKit.preset_build(Game.characters[id]).is_empty())

	# Pithing Needle: the chosen enemy's damage can't scale with your non-health stats.
	c.add_gold(300)
	var had_free := c._free_slot() >= 0
	c.buy("pithing_needle")
	var nctx := {"caster": foe, "target": c, "rank": 1}
	var before_more := Effects.dmg_num("100 + t_armor", nctx)
	foe.add_status({"type": "mark", "id": Effects.NEEDLE_MARK, "time": 99999.0}, c, "needle_test")
	checks["Pithing Needle: armor-scaling damage reads 0 armor"] = had_free and c.has_item("pithing_needle") and before_more > 100.0 \
		and is_equal_approx(Effects.dmg_num("100 + t_armor", nctx), 100.0)
	checks["... damage that falls with your stats reads them as 9999"] = Effects.num("500 - 2 * t_stat('lethality')", nctx) <= 0.0 \
		and is_equal_approx(Effects.num("300 / (1 + t_mr / 100)", nctx), 300.0 / 100.99)
	checks["... mixed scalings get the best combination"] = Effects.num("200 + t_armor - t_mr", nctx) <= 200.0 - 9998.0
	checks["... any number or condition, not only damage"] = Effects.num("t_armor > 50", nctx) == 0.0 \
		and is_equal_approx(Effects.num("1 + t_stat('tenacity') * 3", nctx), 1.0) and is_equal_approx(Effects.num("10 * t_level + 5", nctx), 5.0)
	checks["... a target function that doesn't exist yet pins every stat"] = Effects._needle_pins("5 * t_some_future_thing() + 2").has("*") \
		and not Effects._needle_pins("t_has('x') * 0.1 * t_max_hp").size() > 0
	checks["... a mark's holder is protected too (h_stat)"] = is_equal_approx(Effects.num("40 + h_stat('armor')", {"caster": foe, "holder": c, "target": foe}), 40.0)
	var dt := Effects.damage_type("'physical' if t_mr > t_armor else 'magic'", nctx)
	checks["... a damage type picked from your stats is the one you resist best"] = dt == ("physical" if c._mitigation(c.stats.armor, foe, true) <= c._mitigation(c.stats.magic_resist, foe, false) else "magic")
	var mi := {"amount": 100.0}
	Effects.run([{"type": "modify_damage", "mult": "1 - t_armor / 10000"}], {"caster": foe, "target": c, "dmg_info": mi, "_victim": foe})
	var mo := {"amount": 100.0}
	Effects.run([{"type": "modify_damage", "mult": "1 + t_armor / 100"}], {"caster": foe, "target": c, "dmg_info": mo, "_victim": c})
	checks["... their damage reduction against you reads your stats at their worst"] = is_equal_approx(mi.amount, 100.0) and is_equal_approx(mo.amount, 100.0)
	checks["... health-based damage still works"] = is_equal_approx(Effects.dmg_num("0.1 * t_max_hp", nctx), 0.1 * c.stats.max_hp)
	var hp0 := c.hp
	Effects.run([{"type": "damage", "damage_type": "true", "amount": "50 + 10 * t_armor"}], {"caster": foe, "target": c, "rank": 1})
	checks["... and applies to real hits"] = is_equal_approx(hp0 - c.hp, 50.0)
	checks["... other champions are unaffected"] = Effects.dmg_num("100 + t_armor", {"caster": c, "target": foe, "rank": 1}) > 100.0
	c.remove_status_id(Effects.NEEDLE_MARK)
	foe.remove_status_id(Effects.NEEDLE_MARK)
	checks["Anathema's Chains builds from Pithing Needle at the same combine cost"] = Game.items.anathemas_chains.from.has("pithing_needle") \
		and Game.items.anathemas_chains.cost == 2750

	# Runes: AD champions with mana get AD rune pages; keystones are announced and shown on the HUD.
	checks["Gizmo counts as a marksman (not a mage)"] = Champion.role_of(c.def) == "marksman" and Champion.role_of(Game.characters.ember) == "mage"
	c.rune_state = RuneState.new(c, Game.default_runes("gizmo"))
	c.recompute_stats()
	checks["adaptive force gives Gizmo attack damage, not ability power"] = c.stats.ability_power == 0.0 and c.stats.attack_damage > c.base_stats.attack_damage
	for i in 3:
		foe.take_damage(5.0, c, "true", {"attack": true})
	var view: Array = c.rune_state.keystone_view()
	checks["Press the Attack procs and the HUD shows its cooldown"] = view[0] == 8005 and float(view[1]) > 0.0

	# Kill feed: portraits of the killer, the assists and the victim.
	var helper: Champion = world.spawn("champion", {"peer": 2003, "team": 0, "character": "mender", "name": "Helper", "pos": center})
	foe.take_damage(5.0, helper, "true")
	foe.take_damage(100000.0, c, "true")
	var entry: Dictionary = world.hud.feed[world.hud.feed.size() - 1] if not world.hud.feed.is_empty() else {}
	checks["the kill feed shows killer, victim and assists"] = entry.get("kind") == "kill" and int(entry.k) == c.net_id \
		and int(entry.v) == foe.net_id and helper.net_id in entry.a
	checks["characters without a portrait file get one from their idle sprite"] = Hud._sprite_portrait(Game.characters.clorinde.sprite) != null

	# Replication of the new HUD values (CS, wards, keystone, route) to clients.
	c.cs = 7
	c.command("move", [center + Vector2(600, 500)])
	var copy: Champion = world.spawn("champion", {"peer": 2004, "team": 0, "character": "gizmo", "name": "Copy", "pos": center})
	copy.puppet = true
	copy.apply_net_state(c.net_state())
	checks["CS, ward charges, keystone and route reach clients"] = copy.cs == 7 and copy.trinket_charges == c.trinket_charges \
		and copy.rune_keystone == 8005 and copy.nav_target.distance_to(center + Vector2(600, 500)) < 1.0
	world.despawn(copy)
	world.champions.erase(2004)
	await _frames(3)
	await get_tree().process_frame
	checks["the minimap draws your route"] = not world.hud._path.is_empty()

	# Camera and settings.
	world.cam_locked = true
	c.command("stop", [])
	await _frames(2)
	await get_tree().process_frame
	await get_tree().process_frame
	checks["the locked camera sits exactly on the champion"] = not world.camera.position_smoothing_enabled \
		and world.camera.global_position.is_equal_approx(c.global_position)
	Game.prefs.target_champs_mode = "always"
	checks["target champions only can be always on"] = world.target_champions_only()
	Game.prefs.target_champs_mode = "hold"
	checks["fullscreen is a saved setting"] = Game.prefs.has("fullscreen") and Controls.label("trinket") == "4" and Controls.label("item_4") == "5"

	var passed := true
	for label in checks:
		if checks[label]:
			print("[feedback] OK: ", label)
		else:
			push_error("[feedback] " + label)
			passed = false
	print("[feedback] ", "passed" if passed else "failed")
	get_tree().quit(0 if passed else 1)


## godot --headless --path . -- --auto=practice --map=arena --char=g --selftest=kits
func _test_kits() -> void:
	var c := world.local_champion
	if c == null or c.char_id != "g":
		push_error("[kits] requires --char=g")
		get_tree().quit(1)
		return
	c.max_ranks()
	var checks := {}
	c.counters.g_stacks = 49.0
	GKit.tick(c, 0.0)
	checks["no empower choice before 50 stacks"] = c.slot_offers.is_empty() and not GKit.can_empower(c, "q")
	c.counters.g_stacks = 50.0
	GKit.tick(c, 0.0)
	checks["50 stacks offer all four abilities"] = c.slot_offers.size() == 4 and GKit.points(c) == 1
	Game.prefs.move_mode = "click"
	Game.prefs.cast_mode = "quick"
	Controls.bind("ability_q", Controls.to_code("Q"))
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	key.physical_keycode = KEY_Q
	key.pressed = true
	key.alt_pressed = true
	world._unhandled_input(key)
	checks["Alt+Q spends the kit choice without casting"] = GKit.is_empowered(c, "q") and GKit.points(c) == 0 \
		and c.cooldowns.q == 0.0 and c.slot_marks.has("q")
	c.command("empower", ["q"])
	checks["an empowered slot cannot consume another choice"] = GKit.points(c) == 0
	c.counters.g_stacks = 200.0
	GKit.tick(c, 0.0)
	checks["200 stacks leave three distinct choices"] = GKit.points(c) == 3 and c.slot_offers.size() == 3
	checks["G Q uses release casting in quick mode"] = world._casts_on_release("q")
	key.alt_pressed = false
	world._unhandled_input(key)
	checks["holding Q arms its indicator instead of casting"] = world.aim_slot == "q" and c.cooldowns.q == 0.0
	key.pressed = false
	world._unhandled_input(key)
	checks["releasing Q clears its indicator"] = world.aim_slot == ""
	Game.prefs.cast_mode = "normal"
	checks["normal casting keeps click confirmation"] = not world._casts_on_release("q")

	var old_aram := world.aram
	var peer := 3000
	for id in ["g", "ava", "zeri", "sion"]:
		peer += 1
		var host: Champion = world.spawn("champion", {"peer": peer, "team": 0, "character": id, "pos": Vector2(700, 700)})
		peer += 1
		var copy: Champion = world.spawn("champion", {"peer": peer, "team": 0, "character": id, "pos": Vector2(700, 700)})
		copy.puppet = true
		host.cs = 17
		host.trinket_charges = 2
		host.empower_points = 2
		host.empowered.e = true
		host.passive_display = 123.0
		host.aram_shop_locked = true
		for aram in [false, true]:
			world.aram = aram
			copy.apply_net_state(host.net_state())
			checks["%s snapshot preserves HUD and kit fields (ARAM %s)" % [id, aram]] = copy.cs == 17 \
				and copy.trinket_charges == 2 and copy.empower_points == 2 and copy.empowered.e \
				and copy.passive_display == 123.0 and (not aram or copy.aram_shop_locked)
		world.aram = old_aram
		world.despawn(copy)
		world.despawn(host)
		world.champions.erase(peer)
		world.champions.erase(peer - 1)
	var passed := true
	for label in checks:
		if checks[label]:
			print("[kits] OK: ", label)
		else:
			push_error("[kits] " + label)
			passed = false
	await _frames(2)
	print("[kits] ", "passed" if passed else "failed")
	get_tree().quit(0 if passed else 1)


## Nad (characters/nad/TEST.md has the scripted runs): Water's wall slam (terrain and her own wall), the wall
## blocking walking but not attacks, "champion" targeting (herself, an ally, an enemy, never a minion), R's
## cooldown cuts and extensions, spell shields, her passive and what bots read from her kit. Champions without
## rune pages, so the numbers are exact:
##   godot --headless --path . -- --auto=practice --map=arena --char=nad --selftest=nad
func _test_nad() -> void:
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	var checks := {}
	var map := world.map
	var a: Champion = world.spawn("champion", {"peer": 4001, "team": 0, "character": "nad", "name": "Nad", "pos": Vector2(1000, 324)})
	var b: Champion = world.spawn("champion", {"peer": 4002, "team": 1, "character": "honk_lord", "name": "Foe", "pos": Vector2(1300, 324)})
	var m: Champion = world.spawn("champion", {"peer": 4003, "team": 0, "character": "mender", "name": "Ally", "pos": Vector2(700, 1200)})
	for c in [a, b, m]:
		for k in 10:
			c.cheat("level")
		c.max_ranks()
	world.local_champion.teleport(Vector2(300, 1500))
	await _frames(3)
	var magic: float = (80.0 + 0.2 * a.stats.ability_power) * b._mitigation(b.stats.magic_resist, a, false)
	var arm: float = maxf(b.stats.armor, 0.0)
	var slam: float = 0.12 * b.stats.max_hp * (1.0 + arm / 100.0) * (1.0 + arm / 200.0) * b._mitigation(b.stats.armor, a, true)

	# Q into the arena's center wall, then in the open.
	var hp0 := b.hp
	_nad_ready(a)
	checks["Water casts on an enemy"] = a.cast("q", b.global_position, b.net_id)
	await _knocked(b)
	checks["Water into terrain deals magic + slam (%.1f, expected %.1f)" % [hp0 - b.hp, magic + slam]] = absf(hp0 - b.hp - magic - slam) < 5.0
	checks["the slam stops the target at the wall (x %.0f)" % b.global_position.x] = absf(b.global_position.x - 1345.0) < 3.0
	a.teleport(Vector2(900, 750))
	b.teleport(Vector2(1050, 750))
	await _frames(2)
	hp0 = b.hp
	_nad_ready(a)
	a.cast("q", b.global_position, b.net_id)
	await _knocked(b)
	checks["Water in the open: no slam (%.1f)" % (hp0 - b.hp)] = absf(hp0 - b.hp - magic) < 5.0 and b.global_position.x > 1400.0

	# W: blocks pathing and walking, Water slams into it, attacks fly through it, it falls after 4 s.
	b.teleport(Vector2(1050, 750))
	await _frames(2)
	_nad_ready(a)
	checks["Spectral Wall casts at a spot"] = a.cast("w", Vector2(1200, 750), 0)
	var wall_t := world.time
	await _frames(2)
	var cell := map.cell_of(Vector2(1200, 750))
	checks["the wall blocks pathing"] = map.temp_walls.size() == 1 and map.astar.is_point_solid(cell)
	hp0 = b.hp
	_nad_ready(a)
	a.cast("q", b.global_position, b.net_id)
	await _knocked(b)
	checks["Water slams into the wall (%.1f at x %.0f)" % [hp0 - b.hp, b.global_position.x]] = absf(hp0 - b.hp - magic - slam) < 5.0 \
		and absf(b.global_position.x - 1135.0) < 3.0
	b.teleport(Vector2(1400, 750))
	await _frames(2)
	hp0 = b.hp
	a.attack_target = b
	await get_tree().create_timer(1.6).timeout
	a.attack_target = null
	checks["basic attacks fly through the wall"] = b.hp < hp0 - 10.0
	a.teleport(Vector2(900, 750))
	a.move_goal = Vector2(1500, 750)
	await get_tree().create_timer(1.2).timeout
	checks["walking goes around the wall (at %s)" % str(a.global_position.round())] = absf(a.global_position.y - 750.0) > 150.0 \
		and not map.in_temp_wall(a.global_position, a.pathing_radius() - 1.0)
	a.move_goal = null
	await get_tree().create_timer(maxf(4.3 - (world.time - wall_t), 0.1)).timeout
	checks["the wall falls after 4 s and frees its cells"] = map.temp_walls.is_empty() and not map.astar.is_point_solid(cell)
	a.teleport(Vector2(900, 750))
	b.teleport(Vector2(1050, 750))
	await _frames(2)
	_nad_ready(a)
	a.cast("w", b.global_position, 0)
	await _frames(2)
	checks["a wall rising on a unit moves it out to a side (x %.0f)" % b.global_position.x] = \
		absf(b.global_position.x - 1050.0) >= 30.0 + b.pathing_radius() and not map.in_temp_wall(b.global_position, b.pathing_radius() - 1.0)

	# R on herself: her running cooldowns halve (not R's own), enemies are hurt, stunned, slowed and shattered.
	a.teleport(Vector2(900, 750))
	b.teleport(Vector2(1300, 750))
	m.teleport(Vector2(900, 900))
	b.hp = b.stats.max_hp
	await _frames(2)
	_nad_ready(a)
	a.cooldowns.q = 6.0
	b.cooldowns.q = 4.0
	b.cd_total.q = 4.0
	hp0 = b.hp
	checks["R can pick Nad herself"] = a.cast("r", a.global_position, a.net_id)
	var r_full: float = a.cooldowns.r
	await get_tree().create_timer(0.4).timeout
	var r_dmg: float = 350.0 * b._mitigation(b.stats.magic_resist, a, false)
	checks["R on herself: Q cooldown halved (%.2f), R's own not (%.1f of %.1f)" % [a.cooldowns.q, a.cooldowns.r, r_full]] = \
		a.cooldowns.q > 2.5 and a.cooldowns.q < 3.0 and a.cooldowns.r > r_full - 0.5
	checks["R on herself: haste and half cooldowns for 5 s"] = not a.find_status("nad_r_haste").is_empty() and is_equal_approx(a.stats.cooldown_mult, 0.5)
	checks["R hits the enemy (%.1f, expected %.1f)" % [hp0 - b.hp, r_dmg]] = absf(hp0 - b.hp - r_dmg) < 5.0 and b.has_status("stun") \
		and b.has_status("slow") and not b.find_status("nad_r_shattered").is_empty() and is_equal_approx(b.stats.cooldown_mult, 1.5)
	checks["R lengthens the enemy's running cooldowns by 50%% (%.2f, sweep %.2f)" % [b.cooldowns.q, b.cd_total.q]] = \
		b.cooldowns.q > 5.2 and b.cooldowns.q < 5.7 and b.cd_total.q >= b.cooldowns.q

	# R on an ally, on an enemy, through a spell shield, and never on a minion.
	_nad_ready(a)
	b.statuses.clear()
	b.stats_dirty = true
	await _frames(2)
	hp0 = b.hp
	checks["R can pick an ally"] = a.cast("r", m.global_position, m.net_id)
	await get_tree().create_timer(0.4).timeout
	checks["R on an ally: the ally is hasted, the enemy shattered"] = not m.find_status("nad_r_haste").is_empty() \
		and not b.find_status("nad_r_shattered").is_empty() and hp0 - b.hp > 100.0
	_nad_ready(a)
	b.statuses.clear()
	b.cooldowns.q = 4.0
	b.stats_dirty = true
	await _frames(2)
	hp0 = b.hp
	checks["R can pick an enemy"] = a.cast("r", b.global_position, b.net_id)
	await get_tree().create_timer(0.4).timeout
	checks["R on an enemy: it is hasted and its cooldowns halve, unhurt (%.2f)" % b.cooldowns.q] = not b.find_status("nad_r_haste").is_empty() \
		and b.find_status("nad_r_shattered").is_empty() and absf(hp0 - b.hp) < 5.0 and b.cooldowns.q < 2.0
	_nad_ready(a)
	b.statuses.clear()
	b.add_status({"type": "spellshield", "time": 10.0}, b)
	b.cooldowns.q = 4.0
	b.stats_dirty = true
	await _frames(2)
	hp0 = b.hp
	a.cast("r", a.global_position, a.net_id)
	await get_tree().create_timer(0.4).timeout
	checks["a spell shield blocks all of R on that enemy (cooldown %.2f)" % b.cooldowns.q] = not b.has_status("spellshield") \
		and b.find_status("nad_r_shattered").is_empty() and b.cooldowns.q < 3.8 and absf(hp0 - b.hp) < 5.0
	_nad_ready(a)
	var minion = world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": Vector2(1100, 600), "scale": 1.0})
	await _frames(2)
	checks["R can't pick a minion"] = not a.cast("r", minion.global_position, minion.net_id) and a.cooldowns.r == 0.0
	world.despawn(minion)

	# Curse of Greed: more gold from income, items give 90% of their stats.
	var g0 := a.gold
	a.add_gold(100.0)
	checks["+33%% gold from income (%.1f)" % (a.gold - g0)] = is_equal_approx(a.gold - g0, 133.0)
	var old_time := world.time
	world.time = 200.0
	var ga := a.gold
	var gm := m.gold
	world._trickle(1.0)
	world.time = old_time
	checks["+33%% passive gold (%.3f vs %.3f)" % [a.gold - ga, m.gold - gm]] = m.gold > gm and is_equal_approx((a.gold - ga) / (m.gold - gm), 1.33)
	var ap_a: float = a.stats.ability_power
	var ap_m: float = m.stats.ability_power
	for c in [a, m]:
		c.items[0] = c.new_instance("needlessly_large_rod")
		c._items_changed()
		c.recompute_stats()
	checks["items give Nad 90%% of their stats (%.1f vs %.1f AP)" % [a.stats.ability_power - ap_a, m.stats.ability_power - ap_m]] = \
		is_equal_approx(a.stats.ability_power - ap_a, 54.0) and is_equal_approx(m.stats.ability_power - ap_m, 60.0)

	var kit := BotKit.char_kit(a.def)
	checks["bots read W as a wall and R as any-champion targeting"] = str(kit.w.shape) == "wall" and str(kit.r.targeting) == "champion"
	var passed := true
	for label in checks:
		if checks[label]:
			print("[nad] OK: ", label)
		else:
			push_error("[nad] " + label)
			passed = false
	await _frames(2)
	print("[nad] ", "passed" if passed else "failed")
	get_tree().quit(0 if passed else 1)


func _nad_ready(c: Champion) -> void:
	for s in Champion.SLOTS:
		c.cooldowns[s] = 0.0
	c.mana = c.stats.max_mana


## Waits until `u` is knocked back and lands (at most about two seconds).
func _knocked(u: Unit) -> void:
	for i in 60:
		if u.forced != null:
			break
		await get_tree().physics_frame
	for i in 60:
		if u.forced == null:
			break
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Gives champion `c` (only this one) the ability `raw` in `slot`, built like a character.json ability.
func _inject(c: Champion, slot: String, raw: Dictionary, label := "link_engine") -> void:
	var errs := PackedStringArray()
	var d: Dictionary = c.def.duplicate()
	d.abilities = d.abilities.duplicate()
	d.abilities[slot] = Content._ability(raw, slot, d, errs)
	c.def = d
	c.ranks[slot] = maxi(int(c.ranks.get(slot, 0)), 1)
	c._init_select()
	for e in errs:
		push_error("[%s] content: %s" % [label, e])


static func _true_area(amount) -> Array:
	return [{"type": "area", "at": "self", "radius": 600, "effects": [{"type": "damage", "amount": amount, "damage_type": "true"}]}]


## Engine features first used by Link (see characters/MODDING.md): recast chains, charged abilities, "select"
## abilities with one cooldown per variant, the pin status, "while_cc" and "buffer", projectile interception
## and reflection, defender hooks, named sprite clips, hit-stop / arcs, curated builds and "bot_pick". The
## abilities are injected into stock characters, so the checks don't depend on Link's numbers:
##   godot --headless --path . -- --auto=practice --map=arena --char=link --selftest=link_engine
func _test_link_engine() -> void:
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	var checks := {}
	var a: Champion = world.spawn("champion", {"peer": 5001, "team": 0, "character": "gizmo", "name": "A", "pos": Vector2(1000, 1000)})
	var b: Champion = world.spawn("champion", {"peer": 5002, "team": 1, "character": "honk_lord", "name": "B", "pos": Vector2(1350, 1000)})
	var dm: Dummy = world.spawn("dummy", {"pos": Vector2(1150, 1150), "hp": 1.0e7})
	world.local_champion.teleport(Vector2(300, 1500))
	for c in [a, b]:
		for k in 10:
			c.cheat("level")
		c.max_ranks()
	await _frames(3)

	# Recast chains: three casts, each a different entry, then the full cooldown.
	_inject(a, "q", {"name": "Chain 1", "cooldown": 8, "targeting": "self", "auto_rank": false, "effects": _true_area(10),
		"recast": [{"name": "Chain 2", "cooldown": 0.1, "window": 3, "effects": _true_area(20)},
			{"name": "Chain 3", "cooldown": 0.1, "effects": _true_area(30)}]})
	var t0 := dm.total_taken
	checks["chain: the first cast"] = a.cast("q", a.global_position, 0)
	var d1 := dm.total_taken - t0
	checks["chain: then the 2nd entry with 2 recasts left (%s)" % a.active_ability("q").name] = a.active_ability("q").name == "Chain 2" \
		and a.recast_charges.q == 2
	await _wait(0.15)
	t0 = dm.total_taken
	a.cast("q", a.global_position, 0)
	var d2 := dm.total_taken - t0
	checks["chain: then the 3rd entry"] = a.active_ability("q").name == "Chain 3" and a.recast_stage.q == 1
	await _wait(0.15)
	t0 = dm.total_taken
	a.cast("q", a.global_position, 0)
	var d3 := dm.total_taken - t0
	checks["chain: 10 / 20 / 30 damage (%.0f / %.0f / %.0f)" % [d1, d2, d3]] = is_equal_approx(d1, 10.0) and is_equal_approx(d2, 20.0) \
		and is_equal_approx(d3, 30.0)
	checks["chain: after the last entry the full cooldown runs (%.2f)" % a.cooldowns.q] = a.active_ability("q").name == "Chain 1" \
		and a.cooldowns.q > 7.0 and not a.recasts.has("q")

	# Charged abilities.
	_inject(a, "r", {"name": "Charged", "cooldown": 20, "targeting": "direction", "range": "500 + 500 * charge", "auto_rank": false,
		"charge": {"min": 0.3, "max": 1.0, "auto": 2.0, "slow": 0.5, "anim_set": "test", "cancel_refund": 0.75, "interrupt_cooldown": 2},
		"effects": _true_area("100 + 100 * charge")})
	var ms0: float = a.stats.move_speed
	t0 = dm.total_taken
	checks["charge: casting starts a charge"] = a.cast("r", dm.global_position, 0) and a.charging != null and a.charge_slot == "r"
	await _frames(2)
	checks["charge: slowed (%.0f -> %.0f), no attacks, no other ability, its anim set" % [ms0, a.stats.move_speed]] = \
		a.stats.move_speed < ms0 * 0.75 and not a.can_attack() and not a.cast("w", dm.global_position, 0) and a.anim_set == "test"
	checks["charge: nothing fired yet"] = is_equal_approx(dm.total_taken, t0)
	await _wait(0.5)
	a.command("charge_release", ["r", dm.global_position])
	var dmg := dm.total_taken - t0
	await _frames(2)
	checks["charge: a release at ~55%% fires with that charge (%.0f damage, cooldown %.1f)" % [dmg, a.cooldowns.r]] = dmg > 140.0 \
		and dmg < 175.0 and a.charging == null and a.cooldowns.r > 15.0 and a.anim_set == ""
	a.cooldowns.r = 0.0
	t0 = dm.total_taken
	a.cast("r", dm.global_position, 0)
	a.command("charge_release", ["r", dm.global_position])
	checks["charge: a tap waits for the minimum charge"] = a.charging != null
	await _wait(0.45)
	dmg = dm.total_taken - t0
	checks["charge: ... and then fires at the minimum (%.0f)" % dmg] = a.charging == null and dmg >= 128.0 and dmg <= 137.0
	a.cooldowns.r = 0.0
	t0 = dm.total_taken
	a.cast("r", dm.global_position, 0)
	await _wait(2.2)
	dmg = dm.total_taken - t0
	checks["charge: fires by itself after \"auto\" at full charge (%.0f)" % dmg] = a.charging == null and is_equal_approx(dmg, 200.0)
	a.cooldowns.r = 0.0
	a.cast("r", dm.global_position, 0)
	await _frames(2)
	a.command("stop", [])
	checks["charge: Stop cancels it and refunds 75%% of the cooldown (%.2f)" % a.cooldowns.r] = a.charging == null \
		and absf(a.cooldowns.r - 5.0) < 0.1
	a.cooldowns.r = 0.0
	a.cast("r", dm.global_position, 0)
	await _frames(2)
	Effects.run([{"type": "stun", "duration": 0.3}], {"caster": b, "team": 1, "target": a})
	checks["charge: a stun interrupts it (cooldown %.2f)" % a.cooldowns.r] = a.charging == null and absf(a.cooldowns.r - 2.0) < 0.1
	await _wait(0.4)

	# "select" abilities: one cooldown per variant plus a shared lockout.
	_inject(a, "e", {"name": "Pouch", "targeting": "self", "auto_rank": false, "effects": [],
		"select": {"order": ["x", "y", "z"], "default": "x", "lockout": 1.0},
		"variants": {"x": {"name": "X", "cooldown": 10, "effects": _true_area(1)},
			"y": {"name": "Y", "cooldown": 6, "effects": _true_area(2)},
			"z": {"name": "Z", "cooldown": 4, "no_lockout": true, "effects": _true_area(3)}}})
	checks["select: the default variant"] = a.selected.e == "x" and a.active_ability("e").name == "X"
	checks["select: X casts"] = a.cast("e", a.global_position, 0)
	checks["select: X has its own cooldown (%.2f)" % a.cooldowns.e] = absf(a.cooldowns.e - 10.0) < 0.05
	a.command("select_variant", ["e", "y"])
	checks["select: Y waits for the shared lockout (%.2f)" % a.cooldowns.e] = a.selected.e == "y" and a.cooldowns.e > 0.9 \
		and a.cooldowns.e <= 1.0 and not a.cast("e", a.global_position, 0)
	a.command("select_variant", ["e", "z"])
	checks["select: Z ignores the lockout"] = a.cooldowns.e == 0.0 and a.cast("e", a.global_position, 0)
	a.command("select_variant", ["e", "@prev"])
	checks["select: @prev swaps back (%s)" % a.selected.e] = a.selected.e == "y"
	var snap := a._ext_state()
	a.selected.e = "z"
	a._apply_ext_state(snap, 0)
	checks["select: the selection survives a snapshot round trip"] = a.selected.e == "y"
	await _wait(1.05)
	checks["select: Y once the lockout is over"] = a.cast("e", a.global_position, 0)
	a.command("select_variant", ["e", "x"])
	var x_left: float = a.banks.e.x
	a.change_cooldown("e", 2.0, false)
	checks["select: cooldown cuts reach every variant (%.2f -> %.2f)" % [x_left, a.banks.e.x]] = absf(x_left - 2.0 - a.banks.e.x) < 0.05 \
		and absf(a.cooldowns.e - a.banks.e.x) < 0.01
	a.command("select_variant", ["e", "@next"])
	checks["select: @next cycles (%s)" % a.selected.e] = a.selected.e == "y"
	a.cheat("cd")
	checks["select: a reset clears every variant"] = a.banks.e.x == 0.0 and a.banks.e.y == 0.0 and a.lockout.e == 0.0

	# Pin: no walking, dashing, blinking or being pushed; attacks and spells still work.
	var bpos := b.global_position
	Effects.run([{"type": "pin", "duration": 1.0}], {"caster": a, "team": 0, "target": b, "src_slot": "e"})
	b.move_goal = b.global_position + Vector2(300, 0)
	await _wait(0.25)
	checks["pin: can't move but can attack (moved %.1f)" % b.global_position.distance_to(bpos)] = b.has_status("pin") \
		and not b.can_move() and b.can_attack() and b.global_position.distance_to(bpos) < 2.0 and b.flags & Unit.F_ROOT != 0
	Effects.run([{"type": "dash", "to": "direction", "distance": 300}], {"caster": b, "team": 1, "dir": Vector2.RIGHT,
		"pos": b.global_position + Vector2(300, 0)})
	checks["pin: dashes fail"] = b.forced == null
	b.summoners = ["flash", "ignite"]
	b.sum_cd = [0.0, 0.0]
	checks["pin: Flash fails and keeps its cooldown"] = not b.use_summoner(0, b.global_position + Vector2(300, 0), 0) and b.sum_cd[0] == 0.0
	b.knockback(Vector2(200, 0), 0.2)
	checks["pin: knockbacks don't move it"] = b.forced == null
	b.cleanse(true)
	checks["pin: cleanse removes it"] = not b.has_status("pin")
	b.move_goal = null

	# "while_cc" and "buffer".
	_inject(a, "w", {"name": "Free", "cooldown": 1, "targeting": "self", "while_cc": true, "effects": [{"type": "cleanse", "target": "self", "cc_only": true}]})
	Effects.run([{"type": "stun", "duration": 1.0}], {"caster": b, "team": 1, "target": a})
	checks["while_cc: castable while stunned (and it cleanses)"] = a.has_status("stun") and a.cast("w", a.global_position, 0) and not a.has_status("stun")
	a.cooldowns.w = 0.0
	Effects.run([{"type": "stun", "duration": 1.0, "suppress": true}], {"caster": b, "team": 1, "target": a})
	checks["while_cc: not while suppressed"] = a.has_status("stun") and not a.cast("w", a.global_position, 0)
	a.statuses = a.statuses.filter(func(s): return s.type != "stun")
	a.add_status({"type": "no_cast", "time": 1.0}, b)
	checks["while_cc: not under no_cast"] = not a.cast("w", a.global_position, 0)
	a.statuses = a.statuses.filter(func(s): return s.type != "no_cast")
	_inject(a, "w", {"name": "Buffered", "cooldown": 1, "buffer": 0.3, "targeting": "self", "auto_rank": false, "effects": _true_area(5)})
	a.cooldowns.w = 0.0
	a.cast("w", a.global_position, 0)
	await _wait(0.5)
	checks["buffer: a press 0.5s early is not kept"] = not a.cast("w", a.global_position, 0) and a._buffered == null
	await _wait(0.3)
	t0 = dm.total_taken
	checks["buffer: a press 0.2s early is kept"] = not a.cast("w", a.global_position, 0) and a._buffered != null
	await _wait(0.35)
	checks["buffer: ... and cast as soon as it's ready (%.0f)" % (dm.total_taken - t0)] = is_equal_approx(dm.total_taken - t0, 5.0) \
		and a._buffered == null
	_inject(a, "w", {"name": "Buffered Vector", "cooldown": 1, "range": 500, "targeting": "vector", "effects": _true_area(5)})
	a.cooldowns.w = 0.1
	var vector_start := a.global_position + Vector2(100, 0)
	a.command("cast", ["w", vector_start, 0, vector_start + Vector2(0, 150)])
	await _frames(12)
	checks["buffer: retries a vector cast with its original direction"] = world.bot_casts.any(func(c):
		return c.c == a and c.slot == "w" and c.pos.is_equal_approx(vector_start) and c.dir.is_equal_approx(Vector2.DOWN))

	# Projectile interception: a hook that sends everything back.
	b.teleport(Vector2(1400, 1000))
	a.teleport(Vector2(1000, 1000))
	a.base_stats.ability_power = 0.0
	b.base_stats.ability_power = 250.0
	for c in [a, b]:
		c.recompute_stats()
		c.hp = c.stats.max_hp
	await _frames(2)
	a.hooks["intercept"] = func(u: Unit, p: Projectile) -> bool:
		p.reflect(u, -p.dir)
		return true
	var ha := a.hp
	var hb := b.hp
	Effects.run([{"type": "projectile", "speed": 2500, "range": 900, "radius": 20, "on_hit": [{"type": "damage", "amount": "2 * ap", "damage_type": "true"}]}],
		{"caster": b, "team": 1, "origin": b.global_position, "dir": Vector2.LEFT, "pos": a.global_position, "src_slot": "q", "char": b.char_id, "rank": 1, "range": 900})
	await _wait(0.6)
	checks["reflect: the projectile came back with its thrower's numbers (A -%.0f, B -%.0f)" % [ha - a.hp, hb - b.hp]] = \
		ha - a.hp < 0.5 and absf(hb - b.hp - 500.0) < 5.0 and b.last_champion_hit == a
	ha = a.hp
	hb = b.hp
	var shot: Projectile = world.spawn("projectile", {"pos": b.global_position, "dir": Vector2.LEFT, "team": 1, "radius": 6.0, "color": Color.WHITE})
	shot.init_attack(b, a, 80.0, 2500.0)
	await _wait(0.6)
	checks["reflect: a basic attack goes back as damage from the reflector (B -%.0f)" % (hb - b.hp)] = ha - a.hp < 0.5 \
		and hb - b.hp > 20.0 and b.last_champion_hit == a
	a.hooks.erase("intercept")

	# Defender hooks.
	a.hooks["incoming_damage"] = func(_u: Unit, _src, amount: float, _dtype: String, _hit: Dictionary) -> float: return amount * 0.5
	ha = a.hp
	a.take_damage(100.0, b, "true", {})
	checks["incoming_damage: a hook halves a hit (%.0f)" % (ha - a.hp)] = absf(ha - a.hp - 50.0) < 0.5
	a.hooks.erase("incoming_damage")
	a.hooks["incoming_status"] = func(_u: Unit, s: Dictionary, _src) -> bool: return not s.type in ["stun", "knockback"]
	Effects.run([{"type": "stun", "duration": 1.0}, {"type": "knockback", "distance": 200}], {"caster": b, "team": 1, "target": a,
		"origin": b.global_position})
	checks["incoming_status: a hook refuses a stun and a knockback"] = not a.has_status("stun") and a.forced == null
	a.hooks.erase("incoming_status")

	# Named clips, hit-stop and arcs (visual only).
	var k: Champion = world.spawn("champion", {"peer": 5003, "team": 0, "character": "clorinde", "name": "K", "pos": Vector2(700, 600)})
	await _frames(2)
	k.play_clip("cast_e_recast", 0.0, true)
	var ks := k.net_state()
	checks["named clip: plays and is sent as its index"] = k.anim_clip == "cast_e_recast" and k._action_clip() != null \
		and int(ks[25]) == k.sprite_info.names.find("cast_e_recast") + 1 and int(ks[25]) > 0
	var kpos := k.global_position
	world.fx("arc", {"v": k.net_id, "d": 0.4, "h": 100.0})
	world.fx("hitstop", {"v": [k.net_id], "d": 0.1, "p": k.global_position})
	await _wait(0.2)
	checks["arc: the body rises (lift %.0f) but the unit stays put" % k.lift] = k.lift > 80.0 and k.global_position.distance_to(kpos) < 1.0
	await _wait(0.4)
	checks["arc: and lands again (lift %.0f)" % k.lift] = k.lift < 1.0

	# Feel features (opt-in): strike timing, attack feel keys, lean-in, sockets, blade trails, visual turning,
	# no-skate, while_moving, time warp and its slow-motion presentation. Sprite checks use the local Link (on screen).
	var sw := {"hit": 6, "strike": 4, "fps": 24.0}
	var ant := 0.5 - 2.0 / 24.0
	var half_f := Unit.windup_frame(sw, ant * 0.5, 0.5)
	checks["strike: the anticipation coils fast, then creeps (frame %.2f at half time)" % half_f] = half_f > 3.0 and half_f < 4.0
	checks["strike: the swing plays at the clip's speed and ends on the hit"] = is_equal_approx(Unit.windup_frame(sw, ant, 0.5), 4.0) \
		and is_equal_approx(Unit.windup_frame(sw, ant + 1.0 / 24.0, 0.5), 5.0) and is_equal_approx(Unit.windup_frame(sw, 0.5, 0.5), 6.0)
	checks["strike: without a mark the windup is spread evenly"] = is_equal_approx(Unit.windup_frame({"hit": 6, "fps": 24.0}, 0.25, 0.5), 3.0)
	var lk: Champion = world.local_champion
	lk.teleport(Vector2(300, 1500))
	await _frames(3)
	checks["attack feel: windup_ratio and lunge from character.json (stock characters keep theirs)"] = is_equal_approx(lk.attack_windup_ratio(), 0.25) \
		and (lk.attack_def.get("lunge", {}) as Dictionary).has("bite") and is_equal_approx(a.attack_windup_ratio(), 0.32)
	var lp0 := lk.global_position
	lk.lunge(Vector2(40, 0), 0.1, 0.08, 0.1, 0.1)
	await _wait(0.13)
	checks["lunge: the sprite leans in (%.0f px), the unit stays put" % lk.lean.x] = lk.lean.x > 30.0 and lk.global_position.distance_to(lp0) < 0.5
	await _wait(0.35)
	checks["lunge: and springs back (%.1f)" % lk.lean.length()] = lk.lean.length() < 0.5
	lk.hit_react(0.0, 1.0, 20.0)
	checks["knock: a hit shoves the sprite at least that far (%.0f)" % lk.kick.length()] = lk.kick.length() >= 19.9
	var atk: Dictionary = lk.sprite_info.clips.attack[0]
	var tip0 := lk.socket_offset(atk, int(atk.hit), 0, "sword_tip")
	checks["sockets: the blade tip in an attack's hit frame (%s)" % str(tip0)] = tip0 != Vector3.INF and Vector2(tip0.x, tip0.y).length() > 50.0
	checks["sockets: unknown names and characters without sockets give INF"] = lk.socket_offset(atk, 0, 0, "nope") == Vector3.INF \
		and a.socket("sword_tip") == Vector2.INF
	var q1c: Dictionary = lk.sprite_info.clips.q1[0]
	var bp: Array = lk.blade_path(q1c, 0, float(q1c.trail.from), float(q1c.trail.to))
	checks["trail: blade samples over the trail frames (%d)" % bp.size()] = bp.size() >= 4
	lk.play_clip("q1", 0.15)
	await _wait(0.26)
	checks["trail: a swing leaves a ribbon behind the blade (%d points)" % lk._trail.size()] = lk._trail.size() >= 3
	lk.face(lk.global_position + Vector2(100, 0))
	await _wait(0.3)
	lk.face(lk.global_position + Vector2(-100, 0))
	await _frames(1)
	var turning := absf(angle_difference(lk._vis_face, lk.face_angle))
	await _wait(0.25)
	checks["turning: the sprite turns through the rows in between (%.2f rad behind, then %.2f)" % [turning, absf(angle_difference(lk._vis_face, lk.face_angle))]] = \
		turning > 0.2 and absf(angle_difference(lk._vis_face, lk.face_angle)) < 0.01
	lk.set_anim_lock(Unit.ANIM_CAST, 0.25)
	lk.windup_left = 0.0
	lk.velocity = Vector2(300, 0)
	lk._update_anim()
	var skate_ok := lk.anim == Unit.ANIM_WALK and lk.anim_lock <= 0.0
	lk.set_anim_lock(Unit.ANIM_CAST, 0.25)
	lk.windup_left = 0.2
	lk._update_anim()
	checks["no-skate: a finished cast's pose gives way to walking, not during its windup"] = skate_ok and lk.anim == Unit.ANIM_CAST
	lk.windup_left = 0.0
	lk.velocity = Vector2.ZERO
	lk.anim_lock = 0.0
	checks["while_moving: such clips aren't cut by walking"] = not lk._action_cancelled({"while_moving": true, "hit": 2, "land": -1, "fps": 24.0, "frames": 8})
	lk.warp(0.1, 0.0)
	lk.start_arc(0.4, 100.0)
	await _wait(0.5)
	var warped_lift := lk.lift
	checks["warp: the jump arc runs at the warped clock (lift %.0f after 0.5s of a 0.4s arc)" % warped_lift] = warped_lift > 15.0
	checks["warp: the local player gets the slow-motion look (%.2f)" % world.slowmo] = world.slowmo > 0.8 and world._lowpass != null
	lk.warp(1.0, 0.2)
	await _wait(0.9)
	checks["warp: back to normal speed, the arc lands (lift %.0f), the look fades (%.2f)" % [lk.lift, world.slowmo]] = \
		is_equal_approx(lk.time_warp, 1.0) and lk.lift < 1.0 and world.slowmo < 0.01 and world._lowpass == null

	# Curated builds and characters bots don't pick.
	var bd := {"rules": {"builds": {"A": ["boots", "no_such_item", "plated_steelcaps"], "B": ["sorcerers_shoes"]}}}
	var builds := Champion.curated_builds(bd)
	checks["builds: invalid curated builds are rejected"] = not builds.has("A") and builds.has("B")
	checks["builds: a valid curated build can be selected"] = Champion.recommended_build(bd, false, builds.keys().find("B")) == ["sorcerers_shoes"]
	checks["bot_pick: random bots never get Link"] = Game.characters.has("link") and not Game.bot_character_ids().has("link") \
		and Game.bot_character_ids().size() == Game.characters.size() - 1

	var passed := true
	for label in checks:
		if checks[label]:
			print("[link_engine] OK: ", label)
		else:
			push_error("[link_engine] " + label)
			passed = false
	await _frames(2)
	print("[link_engine] ", "passed" if passed else "failed")
	get_tree().quit(0 if passed else 1)


# ------------------------------------------------------------------- Link ---

## Link back to a clean start: full health, nothing on cooldown, no shield, leap, perch or statuses; his
## objects gone. `beams`: false puts him at 85% health so sword beams stay off.
func _lk_ready(c: Champion, beams := true) -> void:
	for e in world.entities.values():
		if (e is LinkBomb or e is LinkBoomerang or e is LinkHookshot or e is LinkShot or e is LinkPillar) and int(e.owner_id) == c.net_id:
			world.despawn(e)
	var st := LinkKit.state(c)
	if int(st.perch) != 0:
		LinkKit._unperch(c, st, false)
	LinkKit.lower_shield(c)
	c.cancel_charge()
	for s in ["q", "w", "e", "r"]:
		if c.recasts.has(s):
			c._close_recast(s)
	c.casting = null
	c.forced = null
	c.statuses = []
	c.stats_dirty = true
	c.recompute_stats()
	c.cheat("cd")
	c.hp = c.stats.max_hp * (1.0 if beams else 0.85)
	c.track_aim = false
	c.attack_target = null
	c.move_goal = null
	st.plunge = {}
	st.zip = {}
	st.focus = {}
	st.focused = false
	st.step = {}
	st.rings = []
	st.flights = []
	c.warp(1.0, 0.0)
	c.command("select_variant", ["e", "bomb"])


## An enemy test champion: placed at `p`, healthy, free of statuses and movement.
func _lk_enemy(u: Champion, p: Vector2) -> void:
	u.forced = null
	u.statuses = []
	u.stats_dirty = true
	u.recompute_stats()
	u.teleport(p)
	u.hp = u.stats.max_hp
	u.attack_target = null
	u.move_goal = null
	u.damage_watchers.clear()


func _lk_count(kind: String, owner_id: int) -> int:
	var n := 0
	for e in world.entities.values():
		if e is LinkShot and e.shot == kind and e.owner_id == owner_id and not e.done:
			n += 1
	return n


func _lk_use(c: Champion, gadget: String, at: Vector2) -> bool:
	c.command("select_variant", ["e", gadget])
	c.lockout.e = 0.0
	c._sync_select_cd("e")
	return c.cast("e", at, 0)


## Link (characters/link, LinkKit): the Master Sword passive, Hero's Blade, the Hylian Shield and its parry,
## every gadget, the Light Arrow and the interactions between them:
##   godot --headless --path . -- --auto=practice --map=arena --char=link --selftest=link
func _test_link() -> void:
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	var checks := {}
	world.local_champion.teleport(Vector2(300, 1650))
	var L: Champion = world.spawn("champion", {"peer": 6001, "team": 0, "character": "link", "name": "Link", "pos": Vector2(1000, 1000)})
	var b: Champion = world.spawn("champion", {"peer": 6002, "team": 1, "character": "gizmo", "name": "B", "pos": Vector2(1500, 1000)})
	var m: Champion = world.spawn("champion", {"peer": 6003, "team": 1, "character": "honk_lord", "name": "M", "pos": Vector2(2400, 1000)})
	for c in [L, b, m]:
		for k in 17:
			c.cheat("level")
		c.max_ranks()
	for c in [b, m]:
		c.base_stats.max_hp = 200000.0
		c.recompute_stats()
		c.hp = c.stats.max_hp
	await _frames(3)
	var st := LinkKit.state(L)
	var home := Vector2(1000, 1000)

	# --- The Master Sword: beams at 90% health or more.
	_lk_ready(L)
	L.teleport(home)
	await _frames(3)
	checks["passive: beams ready at full health (everyone sees it)"] = bool(st.beam) and bool(LinkKit.vis.get(L.net_id, {}).get("b", false))
	L.cast("q", home + Vector2(0, 400), 0)
	await _wait(0.2)
	checks["passive: a strike fires a beam"] = _lk_count("beam", L.net_id) == 1
	_lk_ready(L, false)
	await _frames(3)
	L.cast("q", home + Vector2(0, 400), 0)
	await _wait(0.2)
	checks["passive: no beam below 90% health"] = not bool(st.beam) and _lk_count("beam", L.net_id) == 0
	L.hp = L.stats.max_hp
	await _frames(2)
	checks["passive: beams come back at 90%"] = bool(st.beam)
	# Beams still hit a target at point-blank range: the two strikes' steps forward carry Link right onto it (as in the
	# balance runs). They are drawn from the blade tip but fly from close in front of him. Link on screen, so his
	# sprite animates every frame like a player's: the beam's path must not depend on where his drawn blade is.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(150, 0))
	world.cam_locked = false
	world.edge_pan = false
	world.camera.global_position = home + Vector2(75, 0)
	await _frames(2)
	var beam_hits := [0]
	b.damage_watchers["lk_beam"] = func(_v: Unit, _src, _dealt: float, dt: String, _hit: Dictionary) -> void: beam_hits[0] += 1 if dt == "magic" else 0
	L.cast("q", b.global_position, 0)
	await _wait(0.45)
	L.cast("q", b.global_position, 0)
	await _wait(0.5)
	b.damage_watchers.erase("lk_beam")
	world.cam_locked = true
	checks["passive: both strikes' beams hit a target right in front (%d of 2, Link %.0f px from it)" % [beam_hits[0], L.global_position.distance_to(b.global_position)]] = \
		beam_hits[0] == 2
	checks["basic attack: sword reach (range %.0f), no slash sprite, a snappy windup (%.2f)" % [L.stats.attack_range, L.attack_windup_ratio()]] = \
		is_equal_approx(L.stats.attack_range, 60.0) and str(L.attack_def.get("hit_vfx", "")) == "none" \
		and is_equal_approx(L.attack_windup_ratio(), 0.25) and (L.attack_def.get("lunge", {}) as Dictionary).has("max")

	# --- Hero's Blade: three strikes, stronger each time; the third spins (tap) or charges (hold).
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(240, 0))
	await _frames(2)
	var hb := b.hp
	var p0 := L.global_position
	checks["q1: cast"] = L.cast("q", b.global_position, 0)
	await _wait(0.3)
	var q1 := hb - b.hp
	checks["q1: hits in front (%.0f) after a step forward (%.0f)" % [q1, L.global_position.distance_to(p0)]] = q1 > 50.0 \
		and absf(L.global_position.distance_to(p0) - 60.0) < 15.0
	checks["q1: the next strike is the Reverse Slash"] = L.active_ability("q").name == "Reverse Slash"
	await _wait(0.1)
	hb = b.hp
	L.cast("q", b.global_position, 0)
	await _wait(0.45)
	var q2 := hb - b.hp
	checks["q2: stronger (%.0f vs %.0f) and slows" % [q2, q1]] = q2 > q1 * 1.05 and b.has_status("slow")
	hb = b.hp
	L.cast("q", b.global_position, 0)
	L.command("charge_release", ["q", b.global_position])
	await _wait(0.55)
	var q3 := hb - b.hp
	checks["q3: a tap spins at once (%.0f) and the full cooldown starts (%.1f)" % [q3, L.cooldowns.q]] = q3 > q1 * 1.25 \
		and L.cooldowns.q > 4.0 and not L.recasts.has("q") and L.charging == null
	var sclip = LinkKit._spin_clip(L, false)
	var pass_r := LinkKit._blade_pass(L, sclip, L.sprite_row(0.0), 0.0)
	var pass_l := LinkKit._blade_pass(L, sclip, L.sprite_row(0.0), PI)
	checks["spin: each enemy is hit as the blade sweeps past it (%.2fs right, %.2fs left)" % [pass_r, pass_l]] = \
		absf(pass_r - pass_l) > 0.08 and maxf(pass_r, pass_l) < 0.6
	# A tap pressed a little early (still buffered) is still a tap, not a full charge.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(260, 0))
	await _frames(2)
	L.cast("q", b.global_position, 0)
	await _wait(0.4)
	L.cast("q", b.global_position, 0)
	await _wait(0.05)
	hb = b.hp
	L.cast("q", b.global_position, 0)
	L.command("charge_release", ["q", b.global_position])
	await _wait(0.6)
	checks["q3: an early tap is kept and spins as a tap (%.0f)" % (hb - b.hp)] = L.charging == null and not L.recasts.has("q") \
		and hb - b.hp > q2 and hb - b.hp < q3 * 2.2
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(260, 0))
	await _frames(2)
	L.cast("q", b.global_position, 0)
	await _wait(0.4)
	L.cast("q", b.global_position, 0)
	await _wait(0.45)
	hb = b.hp
	L.cast("q", b.global_position, 0)
	checks["great spin: holding Q charges it"] = L.charging != null and L.charge_slot == "q"
	var sab: Dictionary = L.charging.ab if L.charging != null else {}
	var sr0 := Effects.num(sab.get("effects", [{}])[0].get("radius"), {"caster": L, "rank": 5, "charge": 0.0}, 0.0)
	var sr1 := Effects.num(sab.get("effects", [{}])[0].get("radius"), {"caster": L, "rank": 5, "charge": 1.0}, 0.0)
	checks["great spin: its area grows to 130%% with the charge (%.0f -> %.0f)" % [sr0, sr1]] = sr0 > 50.0 and absf(sr1 / sr0 - 1.3) < 0.01
	await _wait(1.0)
	checks["great spin: still growing after 1s (%.2f)" % L.charge_amount] = L.charging != null and L.charge_amount > 0.6 and L.charge_amount < 0.75
	await _wait(0.52)
	checks["great spin: full after 1.5s, with a pling and a sparkle (%.2f)" % L.charge_amount] = L.charging != null \
		and L.charge_amount >= 0.999 and bool(st.full_sent)
	var gp := b.global_position
	await _wait(0.14)
	checks["great spin: then it goes off by itself"] = L.charging == null and not L.recasts.has("q")
	await _wait(0.5)
	var gs := hb - b.hp
	checks["great spin: much stronger than the tap (%.0f vs %.0f), knocks back (%.0f) as the blade passes" % [gs, q3, b.global_position.distance_to(gp)]] = \
		gs > q3 * 1.3 and b.global_position.distance_to(gp) > 60.0

	# --- Hylian Shield: guard, Perfect Parry, Counter, Shield Bash.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(m, home + Vector2(150, 0))
	_lk_enemy(b, home + Vector2(500, 40))
	await _frames(2)
	L.cast("w", m.global_position, 0)
	await _frames(1)
	checks["shield: raised toward the cursor, Bash ready"] = LinkKit.shielding(L) and LinkKit.has(L, "link_shield") and L.track_aim \
		and L.active_ability("w").name == "Shield Bash"
	var hl := L.hp
	L.take_damage(200.0, m, "physical", {"attack": true, "raw": true})
	checks["parry: a melee hit in the window does nothing (%.0f)" % (hl - L.hp)] = absf(L.hp - hl) < 0.5
	checks["parry: the attacker is staggered"] = m.has_status("stun")
	checks["parry: Counter is ready"] = not L.find_status("link_counter").is_empty()
	Effects.run([{"type": "stun", "duration": 1.0}], {"caster": b, "team": 1, "target": L, "src_slot": "q", "origin": b.global_position})
	checks["parry: enemy crowd control from the front doesn't land"] = not L.has_status("stun")
	hl = L.hp
	L.take_damage(100.0, b, "physical", {"raw": true, "ability": "r", "from": b.global_position})
	checks["parry: an ultimate only meets the guard (%.0f taken)" % (hl - L.hp)] = absf(hl - L.hp - 40.0) < 1.0
	checks["shield: no basic attacks behind it"] = L.attack_cd > 0.0
	await _wait(0.35)
	hl = L.hp
	L.take_damage(100.0, m, "physical", {"attack": true, "raw": true})
	checks["guard: after the window, front hits lose 60%% (%.0f taken)" % (hl - L.hp)] = absf(hl - L.hp - 40.0) < 1.0
	b.teleport(home - Vector2(300, 0))
	hl = L.hp
	L.take_damage(100.0, b, "physical", {"attack": true, "raw": true})
	checks["guard: hits from behind don't (%.0f taken)" % (hl - L.hp)] = absf(hl - L.hp - 100.0) < 1.0
	hl = L.hp
	L.take_damage(100.0, m, "true", {"attack": true})
	checks["guard: true damage goes through (%.0f taken)" % (hl - L.hp)] = absf(hl - L.hp - 100.0) < 1.0
	_lk_enemy(m, L.global_position + Vector2(150, 0))
	var hm := m.hp
	var mp := m.global_position
	L.cast("w", m.global_position, 0)
	await _wait(0.3)
	checks["bash: hits and pushes (%.0f, %.0f)" % [hm - m.hp, m.global_position.distance_to(mp)]] = hm - m.hp > 20.0 \
		and m.global_position.distance_to(mp) > 40.0 and not LinkKit.shielding(L)
	await _frames(3)
	checks["parry: 60%% of the cooldown came back (%.1f of %.1f)" % [L.cooldowns.w, L.cd_total.w]] = L.cooldowns.w < L.cd_total.w * 0.5
	# Counter: the next strike is instant.
	_lk_enemy(m, L.global_position + Vector2(150, 0))
	L.cooldowns.q = 0.0
	L.cast("q", m.global_position, 0)
	checks["counter: the strike after a parry has no windup"] = L.casting == null and L.find_status("link_counter").is_empty()
	# Projectiles come back.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(500, 0))
	_lk_enemy(m, Vector2(2400, 1500))
	await _frames(2)
	L.cast("w", b.global_position, 0)
	await _frames(1)
	hl = L.hp
	hb = b.hp
	Effects.run([{"type": "projectile", "speed": 3000, "range": 900, "radius": 20, "on_hit": [{"type": "damage", "amount": 300, "damage_type": "magic"}]}],
		{"caster": b, "team": 1, "origin": b.global_position, "dir": Vector2.LEFT, "pos": L.global_position, "src_slot": "q", "char": "gizmo",
		"rank": 1, "range": 900})
	await _wait(0.5)
	checks["reflect: a spell projectile flies back at its thrower (Link -%.0f, B -%.0f)" % [hl - L.hp, hb - b.hp]] = hl - L.hp < 0.5 \
		and hb - b.hp > 50.0 and b.last_champion_hit == L
	_lk_ready(L)
	await _frames(1)
	L.cast("w", b.global_position, 0)
	await _frames(1)
	hb = b.hp
	var shot: Projectile = world.spawn("projectile", {"pos": b.global_position, "dir": Vector2.LEFT, "team": 1, "radius": 6.0, "color": Color.WHITE})
	shot.init_attack(b, L, 120.0, 3000.0)
	await _wait(0.5)
	checks["reflect: a basic attack goes back too (B -%.0f)" % (hb - b.hp)] = hb - b.hp > 20.0

	# --- The pouch.
	_lk_ready(L)
	checks["pouch: Bomb first"] = L.selected.e == "bomb"
	L.command("select_variant", ["e", "boomerang"])
	checks["pouch: picking the Boomerang"] = L.selected.e == "boomerang" and L.base_ability("e").name == "Boomerang"
	L.command("select_variant", ["e", "@prev"])
	checks["pouch: a tap goes back to the previous gadget"] = L.selected.e == "bomb"

	# Remote Bomb.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(420, 0))
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(340, 0))
	await _wait(0.2)
	checks["bomb: a real wind-up before it leaves his hand"] = L.casting != null and LinkKit.bombs_of(L).is_empty()
	await _wait(0.15)
	var lobbed := LinkKit.bombs_of(L)
	checks["bomb: thrown from his hand, it arcs through the air (h %.0f)" % (lobbed[0].height if not lobbed.is_empty() else -1.0)] = \
		lobbed.size() == 1 and lobbed[0].phase == LinkBomb.LOB and lobbed[0].height > 20.0
	await _wait(0.55)
	var bombs := LinkKit.bombs_of(L)
	checks["bomb: lobbed and resting"] = bombs.size() == 1 and bombs[0].phase == LinkBomb.REST
	checks["bomb: E becomes Detonate"] = L.active_variant("e") == "detonate" and L.base_ability("e").name == "Detonate"
	checks["bomb: other gadgets wait for the lockout, Detonate doesn't"] = L.lockout.e >= 0.0 and L.cooldowns.e == 0.0
	hb = b.hp
	var bp := b.global_position
	L.cast("e", L.global_position, 0)
	await _wait(0.35)
	checks["bomb: the blast hurts and throws enemies away (%.0f, moved %.0f)" % [hb - b.hp, b.global_position.distance_to(bp)]] = \
		hb - b.hp > 50.0 and b.global_position.distance_to(bp) > 80.0
	checks["bomb: its cooldown starts after the blast (%.1f)" % float(L.banks.e.bomb)] = float(L.banks.e.bomb) > 5.0 and LinkKit.bombs_of(L).is_empty()
	# Slammed into terrain.
	_lk_ready(L, false)
	L.teleport(Vector2(400, 384))
	_lk_enemy(b, Vector2(728, 384))
	await _frames(2)
	_lk_use(L, "bomb", Vector2(610, 384))
	await _wait(0.9)
	L.cast("e", L.global_position, 0)
	await _wait(0.35)
	checks["bomb: an enemy blasted into a wall is stunned"] = b.has_status("stun")
	# Bomb Jump and Shield Jump.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, Vector2(2200, 1500))
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(12, 0))
	await _wait(0.9)
	hl = L.hp
	L.cast("e", L.global_position, 0)
	await _frames(2)
	checks["bomb jump: Link is launched"] = L.forced != null and LinkKit.has(L, "link_air")
	checks["bomb jump: it costs 4%% of his health (%.0f)" % (hl - L.hp)] = absf(hl - L.hp - hl * 0.04) < 2.0
	await _wait(0.8)
	var jump := L.global_position.distance_to(home)
	checks["bomb jump: about 450 away (%.0f)" % jump] = absf(jump - 450.0) < 70.0
	_lk_ready(L)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(40, 0))
	await _wait(0.9)
	L.cast("w", home + Vector2(300, 0), 0)
	await _frames(1)
	hl = L.hp
	L.cast("e", L.global_position, 0)
	await _wait(0.8)
	checks["shield jump: guarding toward the bomb: free and farther (%.0f, -%.0f hp)" % [L.global_position.distance_to(home), hl - L.hp]] = \
		hl - L.hp < 0.5 and L.global_position.distance_to(home) > jump + 60.0

	# Jump Strike: a strike in mid-leap crashes down where he lands.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home - Vector2(450, 0))
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(12, 0))
	await _wait(0.9)
	L.cast("e", L.global_position, 0)
	await _wait(0.1)
	hb = b.hp
	checks["jump strike: Q works in mid-leap"] = L.cast("q", b.global_position, 0) and not (st.plunge as Dictionary).is_empty()
	await _wait(0.7)
	checks["jump strike: it lands on the enemy below (%.0f)" % (hb - b.hp)] = hb - b.hp > 50.0 and (st.plunge as Dictionary).is_empty()

	# Aerial Focus: drawing the bow in mid-leap eases into bullet time (the leap drifts on at a tenth of its speed),
	# holds up to 2s (then the arrow flies by itself), and eases back out after the shot; he lands normally.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(800, 0))
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(12, 0))
	await _wait(0.9)
	L.cast("e", L.global_position, 0)
	await _wait(0.1)
	L.cast("r", b.global_position, 0)
	await _wait(0.05)
	checks["aerial focus: drawing the bow mid-leap starts it, aimed at the ground (%s, %s, '%s', %s)" % [str(st.focus.get("phase", "")),
		str(LinkKit.has(L, "link_airbow")), L.anim_set, str(L.charging_ability().get("targeting", "")) if L.charging != null else "-"]] = \
		str(st.focus.get("phase", "")) == "in" and LinkKit.has(L, "link_airbow") and L.anim_set == "airbow" \
		and L.charging != null and str(L.charging.ab.targeting) == "point"
	var lift0 := L.lift
	var fa := L.global_position
	await _wait(0.1)
	var v_early := L.global_position.distance_to(fa) / 0.1
	await _wait(0.4)
	var fb := L.global_position
	await _wait(0.4)
	var v_slow := L.global_position.distance_to(fb) / 0.4
	checks["aerial focus: the leap eases down to a drift, not a stop (%.0f -> %.0f px/s, warp %.2f)" % [v_early, v_slow, L.time_warp]] = \
		v_early > v_slow * 3.0 and v_slow > 5.0 and L.time_warp < 0.15 and L.forced != null
	checks["aerial focus: he stays up in the air, drifting slowly up or down too (lift %.0f -> %.0f) and charges 2.5x as fast (%.2f)" \
		% [lift0, L.lift, L.charge_amount]] = L.lift > 40.0 and absf(L.lift - lift0) < 40.0 and L.charge_amount >= 0.999
	await _wait(1.2)
	checks["aerial focus: he can hold the shot for up to 2s"] = L.charging != null and L.forced != null and str(st.focus.get("phase", "")) == "hold"
	hb = b.hp
	await _wait(0.35)
	checks["aerial focus: when the time runs out the arrow flies by itself"] = L.charging == null and not LinkKit.has(L, "link_airbow")
	await _wait(0.6)
	checks["aerial focus: it strikes down at the spot and explodes (B -%.0f)" % (hb - b.hp)] = hb - b.hp > 100.0 and _lk_count("arrow", L.net_id) == 0
	await _wait(0.4)
	checks["aerial focus: afterwards time speeds back up and he lands (warp %.2f)" % L.time_warp] = L.forced == null \
		and (st.focus as Dictionary).is_empty() and L.time_warp > 0.99 and not LinkKit.has(L, "link_air")
	# Released early: the leap speeds up again right after the shot.
	_lk_ready(L)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(12, 0))
	await _wait(0.9)
	L.cast("e", L.global_position, 0)
	await _wait(0.1)
	L.cast("r", home + Vector2(800, 0), 0)
	await _wait(0.5)
	L.command("charge_release", ["r", home + Vector2(800, 0)])
	await _wait(0.4)
	checks["aerial focus: after an early shot it eases back out (%s, warp %.2f)" % [str(st.focus.get("phase", "")), L.time_warp]] = \
		L.charging == null and str(st.focus.get("phase", "")) == "out" and L.time_warp > 0.15
	await _wait(1.0)
	checks["aerial focus: ... and he lands"] = L.forced == null and (st.focus as Dictionary).is_empty() and L.time_warp > 0.99

	# Boomerang: out and back, slows, reveals; caught for a refund.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(450, 0))
	await _frames(2)
	hb = b.hp
	_lk_use(L, "boomerang", b.global_position)
	await _wait(0.2)
	checks["boomerang: a real wind-up before it leaves his hand"] = L.casting != null and LinkKit._objects(L, "boomerang").is_empty()
	await _wait(0.55)
	checks["boomerang: hits on the way out (%.0f) and slows" % (hb - b.hp)] = hb - b.hp > 30.0 and b.has_status("slow")
	checks["boomerang: shows the enemy (also in brush)"] = b.flags & (Unit.F_REVEAL0 << L.team) != 0
	await _wait(1.0)
	checks["boomerang: caught again (cooldown %.1f)" % float(L.banks.e.boomerang)] = LinkKit._objects(L, "boomerang").is_empty() \
		and float(L.banks.e.boomerang) < float(L.bank_total.e.boomerang) - 2.0
	checks["boomerang: he reaches out and catches it (%s)" % L.anim_clip] = L.anim_clip.begins_with("boomerang_catch")

	# Boomerang carries the bomb to where it turns.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(800, 0))
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(260, 0))
	await _wait(0.9)
	hb = b.hp
	_lk_use(L, "boomerang", home + Vector2(800, 0))
	await _wait(0.6)
	var carried: bool = not LinkKit.bombs_of(L).is_empty() and LinkKit.bombs_of(L)[0].phase == LinkBomb.CARRIED
	await _wait(0.9)
	checks["boomerang + bomb: picked up (%s) and delivered (%.0f)" % [str(carried), hb - b.hp]] = carried and LinkKit.bombs_of(L).is_empty() and hb - b.hp > 60.0

	# Hookshot: to an enemy (he doesn't move), to terrain.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(600, 0))
	await _frames(2)
	hb = b.hp
	bp = b.global_position
	_lk_use(L, "hookshot", b.global_position)
	await _wait(1.0)
	checks["hookshot: pulls Link to the enemy (%.0f left), who stays put (%.0f)" % [L.global_position.distance_to(b.global_position), b.global_position.distance_to(bp)]] = \
		L.global_position.distance_to(b.global_position) < 200.0 and b.global_position.distance_to(bp) < 10.0 and hb - b.hp > 20.0
	_lk_ready(L, false)
	L.teleport(Vector2(1440, 1000))
	await _frames(2)
	_lk_use(L, "hookshot", Vector2(1440, 1400))
	await _wait(0.85)
	checks["hookshot: grapples terrain (y %.0f)" % L.global_position.y] = L.global_position.y > 1250.0 and L.global_position.y < 1368.0
	_lk_ready(L, false)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "hookshot", home + Vector2(0, -800))
	await _wait(0.85)
	checks["hookshot: a miss refunds 40%% (%.1f of %.1f)" % [float(L.banks.e.hookshot), float(L.bank_total.e.hookshot)]] = \
		float(L.banks.e.hookshot) < float(L.bank_total.e.hookshot) * 0.6

	# Stasis: pinned, stores hits, launched along them; the Hookshot pulls a frozen enemy in.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(400, 0))
	await _frames(2)
	_lk_use(L, "stasis", b.global_position)
	await _wait(0.4)
	checks["stasis: the enemy is pinned but can still attack"] = b.has_status("pin") and not b.can_move() and b.can_attack()
	for i in 3:
		b.take_damage(200.0, L, "physical", {"attack": true, "raw": true})
	await _wait(0.15)
	checks["stasis: hits are stored (%.0f)" % float(LinkKit.stasis.get(b.net_id, {}).get("total", 0.0))] = \
		float(LinkKit.stasis.get(b.net_id, {}).get("total", 0.0)) >= 590.0
	bp = b.global_position
	hb = b.hp
	await _wait(1.9)
	checks["stasis: on release it is launched along the hits (%.0f to the right) and hurt (%.0f)" % [b.global_position.x - bp.x, hb - b.hp]] = \
		b.global_position.x - bp.x > 300.0 and hb - b.hp > 50.0
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(500, 0))
	await _frames(2)
	_lk_use(L, "stasis", b.global_position)
	await _wait(0.4)
	var lp := L.global_position
	_lk_use(L, "hookshot", b.global_position)
	await _wait(0.95)
	checks["hookshot + stasis: the frozen enemy is pulled to Link (%.0f away), Link stays (%.0f)" % [b.global_position.distance_to(L.global_position), L.global_position.distance_to(lp)]] = \
		b.global_position.distance_to(L.global_position) < 200.0 and L.global_position.distance_to(lp) < 20.0

	# Cryonis: a pillar that blocks like terrain, throws enemies aside, breaks after 3 basic attacks.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(450, 0))
	await _frames(2)
	hb = b.hp
	var ice_at := b.global_position
	_lk_use(L, "cryonis", ice_at)
	await _wait(0.42)
	var pls := LinkKit.pillars_of(L)
	checks["cryonis: a pillar rises"] = pls.size() == 1 and world.map.in_temp_wall(ice_at) \
		and world.map.astar.is_point_solid(world.map.cell_of(ice_at))
	await _wait(0.7)
	checks["cryonis: the enemy on the spot is thrown aside and hurt (%.0f)" % (hb - b.hp)] = hb - b.hp > 20.0 and not pls[0].contains(b.global_position)
	pls[0].take_damage(500.0, b, "magic", {})
	checks["cryonis: abilities don't hurt it"] = not pls[0].dead
	for i in 3:
		pls[0].take_damage(10.0, b, "physical", {"attack": true})
	checks["cryonis: 3 basic attacks break it, and the way is free again"] = pls[0].dead and not world.map.in_temp_wall(ice_at)
	await _wait(0.3)
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, Vector2(2200, 1500))
	await _frames(2)
	for at in [home + Vector2(300, -200), home + Vector2(300, 200), home + Vector2(500, 0)]:
		L.cheat("cd")
		_lk_use(L, "cryonis", at)
		await _wait(0.42)
	pls = LinkKit.pillars_of(L)
	checks["cryonis: at most two (%d), the oldest goes" % pls.size()] = pls.size() == 2 and not pls[0].contains(home + Vector2(300, -200))
	L.cheat("cd")
	_lk_use(L, "cryonis", home + Vector2(500, 0))
	await _wait(0.42)
	checks["cryonis: cast on his own pillar it shatters into shards (%d)" % _lk_count("shard", L.net_id)] = _lk_count("shard", L.net_id) == 8 \
		and float(L.banks.e.cryonis) < float(L.bank_total.e.cryonis) * 0.6
	# Cryonis under himself: Vantage; Q leaps down from there.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(350, 0))
	await _frames(2)
	_lk_use(L, "cryonis", home)
	await _wait(0.42)
	checks["vantage: a pillar under Link lifts him on top"] = int(st.perch) != 0 and LinkKit.has(L, "link_perch")
	hb = b.hp
	L.cast("q", b.global_position, 0)
	await _wait(0.8)
	checks["vantage: Q leaps down onto the enemy (%.0f moved, %.0f)" % [L.global_position.distance_to(home), hb - b.hp]] = int(st.perch) == 0 \
		and L.global_position.distance_to(home) > 200.0 and hb - b.hp > 50.0
	# Hookshot onto his pillar: Vantage. Boomerang ricochets off it.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, Vector2(2200, 1500))
	await _frames(2)
	_lk_use(L, "cryonis", home + Vector2(450, 0))
	await _wait(0.42)
	_lk_use(L, "hookshot", home + Vector2(450, 0))
	await _wait(0.9)
	checks["hookshot + cryonis: zips up onto the pillar"] = int(st.perch) != 0 and L.global_position.distance_to(home + Vector2(450, 0)) < 5.0
	_lk_ready(L, false)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "cryonis", home + Vector2(350, 0))
	await _wait(0.42)
	_lk_use(L, "boomerang", home + Vector2(800, 0))
	await _wait(0.6)
	var rang = LinkKit._objects(L, "boomerang")
	checks["boomerang + cryonis: it bounces off the ice"] = not rang.is_empty() and rang[0].vel.x < 0.0 and rang[0].global_position.x < home.x + 330.0
	# Bomb + Cryonis: the blast shatters the pillar into a cone of shards.
	_lk_ready(L, false)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(800, 0))
	await _frames(2)
	_lk_use(L, "cryonis", home + Vector2(450, 0))
	await _wait(0.42)
	_lk_use(L, "bomb", home + Vector2(330, 0))
	await _wait(0.9)
	hb = b.hp
	L.cast("e", L.global_position, 0)
	await _frames(2)
	checks["bomb + cryonis: the pillar shatters into 5 shards (%d)" % _lk_count("shard", L.net_id)] = LinkKit.pillars_of(L).is_empty() \
		and _lk_count("shard", L.net_id) == 5
	await _wait(0.4)
	checks["bomb + cryonis: the shards fly on and hit (%.0f)" % (hb - b.hp)] = hb - b.hp > 20.0 and b.has_status("slow")
	# Hookshot + bomb: zip to it, it goes off under him and vaults him onward without hurting him.
	_lk_ready(L)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(400, 0))
	await _wait(0.9)
	hl = L.hp
	_lk_use(L, "hookshot", home + Vector2(400, 0))
	await _wait(0.76)
	checks["hookshot + bomb: the bomb goes off and he vaults on (%.0f)" % L.global_position.x] = LinkKit.bombs_of(L).is_empty() and L.forced != null \
		and LinkKit.has(L, "link_air")
	await _wait(0.6)
	checks["hookshot + bomb: far past the bomb, no health lost (x %.0f, -%.0f)" % [L.global_position.x, hl - L.hp]] = \
		L.global_position.x > home.x + 750.0 and hl - L.hp < 0.5
	# Sword + bomb: a strike bats it; a beam sets it off from afar.
	_lk_ready(L, false)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(150, 0))
	await _wait(0.9)
	L.cast("q", home + Vector2(400, 0), 0)
	await _wait(0.2)
	bombs = LinkKit.bombs_of(L)
	checks["sword + bomb: a strike bats the bomb away"] = bombs.is_empty() or bombs[0].phase == LinkBomb.FLYING
	_lk_ready(L)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(480, 0))
	await _wait(0.9)
	L.cast("q", home + Vector2(480, 0), 0)
	await _wait(0.45)
	checks["beam + bomb: a sword beam sets it off"] = LinkKit.bombs_of(L).is_empty()
	# Stasis + bomb: frozen, it takes in the strike's push and flies off when Stasis ends.
	_lk_ready(L, false)
	L.teleport(home)
	await _frames(2)
	_lk_use(L, "bomb", home + Vector2(200, 0))
	await _wait(0.9)
	_lk_use(L, "stasis", home + Vector2(200, 0))
	await _wait(0.4)
	bombs = LinkKit.bombs_of(L)
	checks["stasis + bomb: the bomb is frozen"] = bombs.size() == 1 and bombs[0].phase == LinkBomb.FROZEN
	L.cast("q", home + Vector2(200, 0), 0)
	await _wait(0.3)
	checks["stasis + bomb: a strike stores momentum (%.0f)" % (bombs[0].momentum.length() if not bombs.is_empty() else -1.0)] = \
		not bombs.is_empty() and bombs[0].momentum.x > 100.0
	await _wait(3.0)
	checks["stasis + bomb: it flies off when Stasis ends"] = LinkKit.bombs_of(L).is_empty() or LinkKit.bombs_of(L)[0].phase == LinkBomb.FLYING

	# Fairy Bottle: usable while stunned; cleanses and heals.
	_lk_ready(L)
	L.hp = L.stats.max_hp * 0.4
	Effects.run([{"type": "stun", "duration": 2.0}], {"caster": b, "team": 1, "target": L, "src_slot": "q"})
	hl = L.hp
	checks["fairy: usable while stunned"] = L.has_status("stun") and _lk_use(L, "fairy", L.global_position)
	checks["fairy: instant, the bottle doesn't hold him"] = L.casting == null and L.anim_clip == "fairy"
	checks["fairy: cleanses and heals (+%.0f)" % (L.hp - hl)] = not L.has_status("stun") and L.hp - hl > 150.0 and L.has_status("hot")

	# Light Arrow: charge, release, pierce, slow, reveal; cancel and interrupt.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(1200, 0))
	_lk_enemy(m, home + Vector2(600, 0))
	await _frames(2)
	var ms0: float = L.stats.move_speed
	L.cast("r", b.global_position, 0)
	await _frames(2)
	checks["light arrow: drawing slows Link (%.0f -> %.0f)" % [ms0, L.stats.move_speed]] = L.charging != null and L.stats.move_speed < ms0 * 0.75
	await _wait(0.15)
	L.command("charge_release", ["r", b.global_position])
	await _frames(2)
	checks["light arrow: an early release waits for the minimum draw"] = L.charging != null
	hb = b.hp
	hm = m.hp
	await _wait(0.85)
	checks["light arrow: stops at the first champion (M -%.0f, B behind it -%.0f)" % [hm - m.hp, hb - b.hp]] = hm - m.hp > 100.0 and hb - b.hp < 1.0
	checks["light arrow: slows and reveals"] = m.has_status("slow") and m.flags & (Unit.F_REVEAL0 << L.team) != 0
	checks["light arrow: full cooldown (%.0f)" % L.cooldowns.r] = L.cooldowns.r > 50.0
	_lk_ready(L)
	L.cast("r", b.global_position, 0)
	await _wait(0.2)
	L.command("stop", [])
	var r_full := L.ability_cooldown(L.def.abilities.r)
	checks["light arrow: Stop cancels and refunds 75%% (%.1f of %.1f)" % [L.cooldowns.r, r_full]] = L.charging == null \
		and absf(L.cooldowns.r - r_full * 0.25) < 1.0
	_lk_ready(L)
	L.cast("r", b.global_position, 0)
	await _wait(0.2)
	Effects.run([{"type": "stun", "duration": 0.5}], {"caster": b, "team": 1, "target": L, "src_slot": "q"})
	await _frames(2)
	checks["light arrow: a stun interrupts it (cooldown %.1f)" % L.cooldowns.r] = L.charging == null and absf(L.cooldowns.r - 25.0) < 0.5
	# Prism: through his ice pillar the arrow splits in three. It also sets off his bomb.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, Vector2(2200, 1700))
	_lk_enemy(m, Vector2(2400, 1700))
	await _frames(2)
	_lk_use(L, "cryonis", home + Vector2(400, 0))
	await _wait(0.42)
	L.cheat("cd")
	_lk_use(L, "bomb", home + Vector2(200, 160))
	await _wait(0.9)
	L.cast("r", home + Vector2(1500, 0), 0)
	await _wait(0.45)
	L.command("charge_release", ["r", home + Vector2(1500, 0)])
	await _wait(0.25)
	checks["prism: the arrow splits in three at the ice (%d)" % _lk_count("arrow", L.net_id)] = _lk_count("arrow", L.net_id) == 3
	L.cheat("cd")
	L.cast("r", home + Vector2(200, 160), 0)
	await _wait(0.45)
	L.command("charge_release", ["r", home + Vector2(200, 160)])
	await _wait(0.3)
	checks["light arrow + bomb: the arrow sets it off"] = LinkKit.bombs_of(L).is_empty()
	# Fully drawn, the arrow executes a champion it leaves low; a weaker draw doesn't.
	var x: Champion = world.spawn("champion", {"peer": 6004, "team": 1, "character": "gizmo", "name": "X", "pos": home + Vector2(500, 0)})
	await _frames(2)
	_lk_ready(L)
	L.teleport(home)
	x.base_stats.max_hp = 6000.0
	x.recompute_stats()
	x.hp = 1000.0
	await _frames(2)
	L.cast("r", x.global_position, 0)
	await _wait(0.5)
	L.command("charge_release", ["r", x.global_position])
	await _wait(0.5)
	var hx := x.hp
	checks["light arrow: a half-drawn arrow doesn't execute (%.0f left)" % hx] = not x.dead and hx > 1.0
	_lk_ready(L)
	x.hp = 1000.0
	L.cast("r", x.global_position, 0)
	await _wait(1.6)
	L.command("charge_release", ["r", x.global_position])
	await _wait(0.5)
	checks["light arrow: fully drawn, it executes a champion left low"] = x.dead

	# River ice (a test river): a bigger floe Link can step onto.
	_lk_ready(L, false)
	L.teleport(home)
	world.map.rivers.append(PackedVector2Array([home + Vector2(200, -300), home + Vector2(700, -300), home + Vector2(700, 300), home + Vector2(200, 300)]))
	await _frames(2)
	_lk_use(L, "cryonis", home + Vector2(400, 0))
	await _wait(0.42)
	pls = LinkKit.pillars_of(L)
	checks["river: Cryonis makes a bigger floe"] = pls.size() == 1 and pls[0].river and pls[0].half > 70.0
	L.move_goal = home + Vector2(400, 0)
	await _wait(1.0)
	checks["river: Link steps onto it"] = int(st.perch) != 0
	world.map.rivers.pop_back()
	# Death stops everything in progress (no corpse floating on the ice).
	L.take_damage(1.0e7, b, "true", {})
	await _frames(3)
	checks["death: no longer perched or shielded"] = L.dead and int(st.perch) == 0 and not LinkKit.shielding(L) and not LinkKit.has(L, "link_perch")

	var passed := true
	for label in checks:
		if checks[label]:
			print("[link] OK: ", label)
		else:
			push_error("[link] " + label)
			passed = false
	await _frames(2)
	print("[link] ", "passed" if passed else "failed")
	get_tree().quit(0 if passed else 1)


func _snap(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s_%s.png" % [str(Game.cmdline.get("shot", "user://link_show")), label]
	get_viewport().get_texture().get_image().save_png(path)
	print("[link_show] ", path)


## Screenshots of Link's kit in motion, for checking the visuals by eye (needs a window, not --headless):
##   godot --path . -- --auto=practice --map=arena --char=link --selftest=link_show --shot=C:/tmp/show
func _link_show() -> void:
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	var L: Champion = world.local_champion
	var b: Champion = world.spawn("champion", {"peer": 6102, "team": 1, "character": "gizmo", "name": "Gizmo", "pos": Vector2(1560, 900)})
	var m: Champion = world.spawn("champion", {"peer": 6103, "team": 1, "character": "honk_lord", "name": "Honk", "pos": Vector2(1500, 1080)})
	for c in [L, b, m]:
		for k in 17:
			c.cheat("level")
		c.max_ranks()
	for c in [b, m]:
		c.base_stats.max_hp = 200000.0
		c.recompute_stats()
		c.hp = c.stats.max_hp
	world.cam_locked = false
	world.edge_pan = false
	world.camera.global_position = Vector2(1330, 930)
	world.cam_zoom = 1.25
	var home := Vector2(1200, 900)
	_lk_ready(L)
	L.teleport(home)
	L.face(b.global_position)
	await _wait(1.0)
	await _snap("01_idle")
	# A basic attack from the edge of its reach: the lean-in, the blade landing, contact sparks.
	_lk_enemy(b, home + Vector2(178, 0))
	b.attack_target = null
	await _wait(0.2)
	L.command("attack", [b.net_id])
	await _wait(0.12)
	await _snap_burst("02_attack", 8)
	L.attack_target = null
	L.move_goal = null
	await _wait(0.5)
	# Hero's Blade: the two slashes with their trails, then the Great Spin growing (the indicator only Link's
	# player sees), the sparkle at full charge and the spin going off by itself.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, home + Vector2(230, 0))
	await _wait(0.3)
	L.cast("q", b.global_position, 0)
	await _wait(0.05)
	await _snap_burst("03_q1", 6)
	await _wait(0.35)
	L.cast("q", b.global_position, 0)
	await _wait(0.06)
	await _snap_burst("04_q2", 6)
	await _wait(0.4)
	world.aim_slot = "q"
	L.cast("q", b.global_position, 0)
	await _wait(0.35)
	await _snap("05_spin_charge_low")
	await _wait(1.12)
	await _snap("06_spin_charge_full")
	await _wait(0.08)
	await _snap_burst("07_great_spin", 8)
	world.aim_slot = ""
	await _wait(0.8)
	# The shield: raised (its glint during the parry window), then a parried bolt.
	_lk_ready(L)
	_lk_enemy(b, Vector2(1560, 900))
	L.teleport(home)
	L.cast("w", b.global_position, 0)
	Effects.run([{"type": "projectile", "speed": 1600, "range": 900, "radius": 16, "color": Color(1.0, 0.5, 0.3),
		"on_hit": [{"type": "damage", "amount": 100, "damage_type": "magic"}]}],
		{"caster": b, "team": 1, "origin": b.global_position, "dir": Vector2.LEFT, "pos": L.global_position, "src_slot": "q", "char": "gizmo",
		"rank": 1, "range": 900})
	await _wait(0.06)
	await _snap("08_shield_raised")
	await _wait(0.1)
	await _snap("09_shield_parry")
	await _wait(0.9)
	# Throws: the bomb leaving his hand, the boomerang out and caught again, the Slate's rays.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, Vector2(1560, 760))
	await _wait(0.3)
	_lk_use(L, "bomb", Vector2(1480, 1000))
	await _wait(0.2)
	await _snap_burst("10_bomb_throw", 6, 3)
	await _wait(0.6)
	_lk_use(L, "boomerang", Vector2(1900, 1120))
	await _wait(0.22)
	await _snap_burst("11_boomerang_throw", 4, 3)
	for i in 300:
		var rs := LinkKit._objects(L, "boomerang")
		if rs.is_empty() or bool(rs[0]._reached):
			break
		await get_tree().process_frame
	await _snap_burst("12_boomerang_catch", 6, 2)
	await _wait(0.4)
	_lk_use(L, "cryonis", Vector2(1420, 760))
	await _wait(0.3)
	await _snap("13_cryonis")
	await _wait(0.3)
	_lk_use(L, "stasis", b.global_position)
	await _wait(0.3)
	await _snap("14_stasis")
	for i in 3:
		b.take_damage(120.0, L, "physical", {"attack": true})
		await _wait(0.1)
	_lk_use(L, "hookshot", Vector2(1420, 760))
	await _wait(0.4)
	await _snap("15_hookshot")
	await _wait(0.8)
	await _snap("16_vantage")
	L.cast("e", L.global_position, 0)
	await _wait(0.05)
	await _snap("17_bomb_blast")
	await _wait(0.8)
	# Aerial Focus: a Bomb Jump, then the bow in mid-air - bullet time.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, Vector2(1900, 700))
	await _wait(0.3)
	_lk_use(L, "bomb", home + Vector2(-12, 0))
	await _wait(0.9)
	L.cast("e", L.global_position, 0)
	await _wait(0.12)
	L.cast("r", Vector2(1900, 700), 0)
	await _wait(0.15)
	await _snap("18_focus_in")
	await _wait(0.6)
	await _snap("19_focus_hold")
	L.command("charge_release", ["r", Vector2(1900, 700)])
	await _wait(0.1)
	await _snap("20_focus_shot")
	await _wait(0.5)
	await _snap("21_focus_out")
	await _wait(1.0)
	# The Light Arrow from the ground.
	_lk_ready(L)
	L.teleport(home)
	_lk_enemy(b, Vector2(1560, 900))
	L.cast("r", Vector2(1900, 900), 0)
	await _wait(1.6)
	await _snap("22_bow_full")
	L.command("charge_release", ["r", Vector2(1900, 900)])
	await _wait(0.1)
	await _snap("23_light_arrow")
	await _wait(0.6)
	_lk_ready(L)
	L.teleport(home)
	Input.action_press("ability_select")
	world.select_wheel = {"slot": "e", "origin": get_viewport().get_visible_rect().size * 0.5, "t": 0.5}
	await _wait(0.3)
	await _snap("24_pouch_wheel")
	Input.action_release("ability_select")
	world.select_wheel = {}
	L.hp = L.stats.max_hp * 0.5
	_lk_use(L, "fairy", L.global_position)
	await _wait(0.15)
	await _snap("25_fairy_out")
	await _wait(0.6)
	await _snap("26_fairy_spiral")
	print("[link_show] done")
	get_tree().quit(0)


## Screenshots `n` in a row, `gap` frames apart (label_a, label_b...): for moments faster than one shot.
func _snap_burst(label: String, n: int, gap := 2) -> void:
	for i in n:
		await _snap("%s_%s" % [label, "abcdefghijklmnopqrstuvwxyz"[i]])
		for k in gap - 1:
			await get_tree().process_frame


func _cl_ready(c: Champion, b: Champion, home: Vector2, enemy_at: Vector2, bond := 0.0) -> void:
	for s in ["q", "w", "e", "r"]:
		if c.recasts.has(s):
			c._close_recast(s)
	c.casting = null
	c.forced = null
	c.statuses = []
	c.stats_dirty = true
	c.recompute_stats()
	c.cheat("cd")
	c.hp = c.stats.max_hp
	c.set_bond(bond)
	c.attack_target = null
	c.move_goal = null
	c.teleport(home)
	_lk_enemy(b, enemy_at)
	c.face(enemy_at)


## Screenshots of Clorinde's kit in motion, for checking the visuals by eye (needs a window, not --headless):
##   godot --path . -- --auto=practice --map=arena --char=clorinde --selftest=clorinde_show --shot=C:/tmp/show
## --show=q,w,shade,e,lunge,pact,r,run picks the stages (default: all); --show_dir=DEG turns the scene; --models
## shows her 3D model; --shot_size=1280x720 is the size of the shots (the window is held at it).
func _clorinde_show() -> void:
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	# The shots are compared frame by frame: the window keeps one size, whatever the desktop does with new
	# windows (snapping them to half a screen).
	var shot_size := str(Game.cmdline.get("shot_size", "1280x720")).split("x")
	if shot_size.size() == 2 and DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_WINDOWED
		get_window().unresizable = true
		get_window().size = Vector2i(int(shot_size[0]), int(shot_size[1]))
	var c: Champion = world.local_champion
	var b: Champion = world.spawn("champion", {"peer": 6202, "team": 1, "character": "honk_lord", "name": "Honk", "pos": Vector2(1500, 900)})
	for u in [c, b]:
		for k in 17:
			u.cheat("level")
		u.max_ranks()
	b.base_stats.max_hp = 200000.0
	b.recompute_stats()
	c.rune_state = null
	world.cam_locked = false
	world.edge_pan = false
	world.cam_zoom = float(Game.cmdline.get("zoom", "1.25"))
	var home := Vector2(1200, 900)
	var dir := Vector2.from_angle(deg_to_rad(float(Game.cmdline.get("show_dir", "0"))))
	world.camera.global_position = home + dir * 170.0
	var only := str(Game.cmdline.get("show", ""))
	var stages := only.split(",", false) if only != "" else PackedStringArray(["q", "w", "shade", "e", "lunge", "pact", "r", "run"])
	await _wait(1.0)
	if "q" in stages:
		# Dark-Shattering Flame: the draw, the flash and its fan of light, the smoke.
		_cl_ready(c, b, home, home + dir * 230.0)
		await _wait(0.4)
		print("[clorinde_show] q cast: ", c.cast("q", b.global_position, 0))
		await _snap_burst("01_q", 24, 1)
		await _wait(0.6)
	if "w" in stages:
		# Surging Blade: the coil, the cut, the crescent flying through the enemy.
		_cl_ready(c, b, home, home + dir * 380.0)
		await _wait(0.4)
		print("[clorinde_show] w cast: ", c.cast("w", b.global_position, 0))
		await _wait(0.1)
		await _snap_burst("02_w", 24, 1)
		await _wait(0.5)
	if "shade" in stages:
		# The Nightvigil Shade joining a sword attack.
		_cl_ready(c, b, home, home + dir * 200.0)
		var wave: Dictionary = c.def.abilities.w.effects.filter(func(e): return e.type == "projectile")[0]
		Effects.run(wave.on_hit.filter(func(e): return e.type == "buff"), {"caster": c, "team": c.team, "target": b, "rank": 5,
			"char": c.char_id, "color": c.color, "ability": "Surging Blade", "dir": dir, "src_slot": "w"})
		c.counters.blade_rank = 5.0
		c.attack_cd = 0.0
		c.command("attack", [b.net_id])
		await _wait(0.42)
		await _snap_burst("03_shade", 16, 1)
		await _wait(0.4)
	if "e" in stages:
		# Hunter's Vigil: the pistol comes out, then shots with Bond of Life.
		_cl_ready(c, b, home, home + dir * 380.0)
		await _wait(0.4)
		c.cast("e", c.global_position, 0)
		await _snap_burst("04_e", 14, 2)
		c.command("attack", [b.net_id])
		await _wait(0.5)
		await _snap_burst("05_shots", 12, 2)
		# with Bond of Life the shots pierce
		c.set_bond(0.5 * c.stats.max_hp)
		await _wait(0.3)
		await _snap_burst("05_pierce", 12, 1)
		await _wait(0.2)
	if "lunge" in stages:
		# Impale the Night without Bond: wind-up, lunge, landing, back to the stance.
		_cl_ready(c, b, home, home + dir * 150.0)
		c.cast("e", c.global_position, 0)
		await _wait(0.6)
		c.cheat("cd")
		c.set_bond(0.0)
		c.cast("e", c.global_position + dir * 400.0, 0)
		await _snap_burst("06_lunge", 26, 1)
		await _wait(0.5)
	if "pact" in stages:
		# Impale the Night at full Bond: the crimson lunge and its three cuts.
		_cl_ready(c, b, home, home + dir * 170.0)
		c.cast("e", c.global_position, 0)
		await _wait(0.6)
		c.cheat("cd")
		c.set_bond(c.stats.max_hp)
		c.cast("e", c.global_position + dir * 400.0, 0)
		await _snap_burst("07_pact", 26, 2)
		await _wait(0.5)
	if "r" in stages:
		# Last Lightfall: ten flickers and the last bolt.
		_cl_ready(c, b, home, home + dir * 300.0)
		world.camera.global_position = b.global_position
		await _wait(0.4)
		c.cast("r", b.global_position, b.net_id)
		await _snap_burst("08_r", 26, 2)
		await _wait(0.8)
		world.camera.global_position = home + dir * 170.0
	if "run" in stages:
		# Starting and stopping a run, and a turn on the spot.
		_cl_ready(c, b, home - dir * 150.0, home + dir * 600.0)
		await _wait(0.5)
		c.command("move", [home + dir * 150.0])
		await _snap_burst("09_run_start", 12, 2)
		await _wait(0.45)
		await _snap_burst("10_run_stop", 14, 2)
		c.command("move", [c.global_position - dir * 200.0 + dir.orthogonal() * 120.0])
		await _snap_burst("11_turn", 10, 2)
	print("[clorinde_show] done")
	get_tree().quit(0)


# ---------------------------------------------------------------- Link over the network ---

const LN_HOME := Vector2(1000, 1000)
const LN_DUMMY := Vector2(0, 150)      # below him: the sword reaches less far up and down, so his attacks lean in

var _ln := {}                          # link_net client: what this screen saw in each phase


## Link over the network: a client plays Link with real commands (and the real Q key for the Great Spin's charge)
## while the host only sets the scene (levels, ranks, a training dummy, cooldowns and health kept topped up). The
## client checks that the feel reaches its screen: hit-stop, lean-in, the camera punch, blade trails, beams, the
## growing spin indicator, the catch, the fairy and bullet time (warp, staying up, vignette and zoom, landing). The
## host checks that its own screen never slows down. With a window and --shot the client also takes screenshots.
##   host:   godot --headless --path . -- --auto=host --map=arena --char=gizmo --port=7791 --wait_char=link --selftest=link_net
##   client: godot --path . -- --auto=join --char=link --port=7791 --selftest=link_net [--shot=C:/tmp/net]
func _test_link_net() -> void:
	for i in 100:
		if world.local_champion != null and world.started:
			break
		await _wait(0.1)
	if world.local_champion == null:
		push_error("[link_net] no local champion")
		get_tree().quit(1)
		return
	if world.is_server:
		await _link_net_host()
	else:
		await _link_net_client()


func _link_net_host() -> void:
	var L: Champion = null
	for i in 200:
		for ch: Champion in world.champions.values():
			if ch.peer > 1 and ch.char_id == "link":
				L = ch
		if L != null:
			break
		await _wait(0.1)
	if L == null:
		push_error("[link_net host] no client playing Link joined")
		get_tree().quit(1)
		return
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	world.local_champion.teleport(Vector2(300, 1650))
	for k in 17:
		L.cheat("level")
	L.max_ranks()
	L.teleport(LN_HOME)
	var dm: Dummy = world.spawn("dummy", {"pos": LN_HOME + LN_DUMMY, "hp": 1000000.0})
	print("[link_net host] Link (peer %d) is ready" % L.peer)
	# Until the client is done and leaves: his cooldowns and health stay topped up (beams on), the dummy's too.
	var slow := 0.0
	var t := 0.0
	while not multiplayer.get_peers().is_empty() and t < 120.0:
		if is_instance_valid(L) and not L.dead:
			L.cheat("cd")
			L.hp = L.stats.max_hp
		if is_instance_valid(dm):
			dm.hp = dm.stats.max_hp
		slow = maxf(slow, world.slowmo)
		await _wait(0.1)
		t += 0.1
	var checks := {}
	checks["the client played it through and left (%.0fs)" % t] = t < 120.0
	checks["his bullet time never slows the host's own screen (slowmo %.2f)" % slow] = slow < 0.01
	await _ln_report("link_net host", checks)


func _link_net_client() -> void:
	var c: Champion = world.local_champion
	if c.char_id != "link":
		push_error("[link_net client] this client plays %s, not Link" % c.char_id)
		get_tree().quit(1)
		return
	var dm: Unit = null
	for i in 150:
		for e in world.entities.values():
			if e is Dummy and e.global_position.distance_to(LN_HOME + LN_DUMMY) < 40.0:
				dm = e
		if dm != null and c.level >= 18 and c.global_position.distance_to(LN_HOME) < 40.0:
			break
		await _wait(0.1)
	if dm == null or c.level < 18:
		push_error("[link_net client] the host never set the scene (level %d, dummy %s)" % [c.level, str(dm != null)])
		get_tree().quit(1)
		return
	await _wait(0.5)
	var checks := {}
	get_tree().process_frame.connect(_ln_sample)

	# Basic attacks: the hit-stop and lean-in fx reach this screen, and its camera is punched along the hit.
	_ln.phase = "attack"
	world.send_command("attack", [dm.net_id])
	await _wait(1.6)
	world.send_command("stop")
	await _wait(0.3)
	var p := _ln_seen("attack")
	checks["basic attacks: hit-stop, lean-in and a camera punch on this screen (stop %.2f s, lean %.0f px, punch %.0f)" \
		% [float(p.stop), float(p.lean), float(p.punch)]] = float(p.stop) > 0.02 and float(p.lean) > 8.0 and float(p.punch) > 0.0

	# Hero's Blade: both strikes with blade trails, and their sword beams (full health).
	_ln.phase = "q"
	world.send_command("cast", ["q", dm.global_position, 0])
	await _wait(0.45)
	world.send_command("cast", ["q", dm.global_position, 0])
	await _wait(0.15)
	await _ln_snap("q2")
	await _wait(0.35)
	p = _ln_seen("q")
	checks["Hero's Blade: both strikes with blade trails and beams on this screen (trail %d, beams %d, %s)" \
		% [int(p.trail), int(p.beams), str((p.clips as Dictionary).keys())]] = (p.clips as Dictionary).has("q1") \
		and (p.clips as Dictionary).has("q2") and int(p.trail) > 2 and int(p.beams) >= 1

	# The Great Spin, held with the real key: its indicator follows the charge the host sends back.
	_ln.phase = "spin_hold"
	_ln_key(KEY_Q, true)
	await _wait(0.4)
	var held := world.aim_slot == "q" and world._charge_key == "q" and c.charge_slot == "q"
	var a1 := c.charge_amount
	await _wait(0.5)
	var a2 := c.charge_amount
	await _ln_snap("spin_charge")
	_ln.phase = "spin"
	_ln_key(KEY_Q, false)
	await _wait(1.0)
	checks["Great Spin: holding Q shows its indicator, growing with the charge (%.2f -> %.2f)" % [a1, a2]] = \
		held and a2 > a1 + 0.15 and world.aim_slot == "" and c.charge_slot == ""
	p = _ln_seen("spin")
	checks["Great Spin: letting go spins him with circular trails (trail %d, %s)" % [int(p.trail), str((p.clips as Dictionary).keys())]] = \
		(p.clips as Dictionary).has("spin") and int(p.trail) > 2

	# Boomerang: thrown from his hand and caught again.
	_ln.phase = "boomerang"
	world.send_command("select_variant", ["e", "boomerang"])
	await _wait(0.1)
	world.send_command("cast", ["e", c.global_position + Vector2(400, 0), 0])
	await _wait(2.0)
	p = _ln_seen("boomerang")
	checks["Boomerang: thrown and caught on this screen (%s)" % str((p.clips as Dictionary).keys())] = \
		(p.clips as Dictionary).has("boomerang_throw") and ((p.clips as Dictionary).has("boomerang_catch") \
		or (p.clips as Dictionary).has("boomerang_catch_run"))

	# Fairy: it spirals around him, on its own.
	_ln.phase = "fairy"
	world.send_command("select_variant", ["e", "fairy"])
	await _wait(0.1)
	world.send_command("cast", ["e", c.global_position, 0])
	await _wait(0.35)
	await _ln_snap("fairy")
	checks["Fairy: it spirals around Link on this screen"] = \
		LinkVisuals.node(world).fairies.any(func(f: Dictionary) -> bool: return int(f.v) == c.net_id)
	await _wait(0.6)

	# Aerial Focus: a bomb launches him, the bow eases his leap into bullet time, the shot eases it back out.
	_ln.phase = "focus_in"
	world.send_command("select_variant", ["e", "bomb"])
	await _wait(0.1)
	world.send_command("cast", ["e", c.global_position + Vector2(12, 0), 0])
	await _wait(0.9)
	world.send_command("cast", ["e", c.global_position, 0])
	await _wait(0.1)
	var aim := c.global_position + Vector2(800, 0)
	world.send_command("cast", ["r", aim, 0])
	await _wait(0.8)
	_ln.phase = "focus_hold"
	await _wait(0.4)
	await _ln_snap("focus")
	var pin := _ln_seen("focus_in")
	p = _ln_seen("focus_hold")
	checks["Aerial Focus: his leap eases into a drift on this screen and he stays up (warp %.2f, lift %.0f-%.0f, %s)" \
		% [float(p.warp), float(p.lift_min), float(p.lift_max), str((pin.clips as Dictionary).keys())]] = float(p.warp) < 0.15 \
		and float(p.lift_min) > 40.0 and ((pin.clips as Dictionary).has("enter@airbow") or (pin.clips as Dictionary).has("idle@airbow"))
	checks["Aerial Focus: his player's screen slows down with him (slowmo %.2f, zoom x%.3f)" % [float(p.slowmo), float(p.zoom)]] = \
		float(p.slowmo) > 0.6 and float(p.zoom) > 1.03
	_ln.phase = "focus_out"
	world.send_command("charge_release", ["r", aim])
	await _wait(1.8)
	p = _ln_seen("focus_out")
	checks["Aerial Focus: after the shot time speeds back up and he lands (warp %.2f, slowmo %.2f, lift %.0f, %s)" \
		% [c.time_warp, world.slowmo, c.lift, str((p.clips as Dictionary).keys())]] = c.time_warp > 0.99 and world.slowmo < 0.05 \
		and c.lift < 2.0 and (p.clips as Dictionary).has("bow_fire_air") and (p.clips as Dictionary).has("land")

	get_tree().process_frame.disconnect(_ln_sample)
	await _ln_report("link_net client", checks, true)


## Every frame of the client's run: the strongest feel effects this screen showed in the current phase.
func _ln_sample() -> void:
	var c: Champion = world.local_champion if world != null else null
	var ph := str(_ln.get("phase", ""))
	if c == null or not is_instance_valid(c) or ph == "":
		return
	var p := _ln_seen(ph)
	p.stop = maxf(float(p.stop), c._stop)
	p.lean = maxf(float(p.lean), c.lean.length())
	p.trail = maxi(int(p.trail), c._trail.size())
	p.punch = maxf(float(p.punch), world._punch.length() + world._punch_v.length())
	if c.shown_clip is Dictionary:
		(p.clips as Dictionary)[str(c.shown_clip.get("name", ""))] = true
	p.warp = minf(float(p.warp), c.time_warp)
	p.slowmo = maxf(float(p.slowmo), world.slowmo)
	p.zoom = maxf(float(p.zoom), world.camera.zoom.x / maxf(world.cam_zoom, 0.01))
	p.lift_min = minf(float(p.lift_min), c.lift)
	p.lift_max = maxf(float(p.lift_max), c.lift)
	var beams := 0
	for e in world.entities.values():
		if e is LinkShot and e.shot == "beam" and e.owner_id == c.net_id:
			beams += 1
	p.beams = maxi(int(p.beams), beams)


func _ln_seen(phase: String) -> Dictionary:
	if not _ln.has(phase):
		_ln[phase] = {"stop": 0.0, "lean": 0.0, "trail": 0, "punch": 0.0, "clips": {}, "warp": 1.0, "slowmo": 0.0, "zoom": 0.0,
			"lift_min": 1.0e9, "lift_max": 0.0, "beams": 0}
	return _ln[phase]


func _ln_key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _ln_snap(label: String) -> void:
	# A minimized window never draws, so its frame would never come: no screenshot then.
	if Game.cmdline.has("shot") and DisplayServer.get_name() != "headless" and DisplayServer.window_can_draw():
		await _snap("net_" + label)


func _ln_report(prefix: String, checks: Dictionary, leave := false) -> void:
	var passed := true
	for label in checks:
		if checks[label]:
			print("[%s] OK: %s" % [prefix, label])
		else:
			push_error("[%s] %s" % [prefix, label])
			passed = false
	print("[%s] %s" % [prefix, "passed" if passed else "failed"])
	if leave:
		# Leave properly, so the host sees this client go right away.
		Game.leave(false)
	await _wait(0.3)
	get_tree().quit(0 if passed else 1)
