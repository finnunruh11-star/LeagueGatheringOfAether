extends Node

var failed := false
var world: World
var c: Champion


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[prismatic_shop] " + message)


func clear_items() -> void:
	c.items.fill(null)
	c._built.clear()
	c.anvil_offers.clear()
	c.prismatic_state.clear()
	c.statuses.clear()
	c._items_changed()
	c.recompute_stats()
	c.gold = 10000.0


func _ready() -> void:
	get_tree().root.gui_embed_subwindows = true
	Content.wait_for_sprites = true
	var capture := Array(OS.get_cmdline_user_args()).any(func(arg): return arg.begins_with("--prismatic_shot="))
	Game.cmdline.merge({"auto": "practice", "map": "rift", "char": "sion", "compact": "0" if capture else "1"}, true)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 36: await get_tree().physics_frame
	world = Game.world
	world.started = false
	c = world.local_champion
	test_buying()
	test_anvil()
	await test_effects()
	print("[prismatic_shop] ", "FAIL" if failed else "PASS")
	world.shutdown()
	get_tree().quit(1 if failed else 0)


func test_buying() -> void:
	clear_items()
	var deferred_done := []
	c.gold = 350.0
	c.shop_toward(["elixir_of_iron", "long_sword"], deferred_done)
	check(c.has_item("long_sword") and not deferred_done.has("elixir_of_iron"), "level-gated goals defer without blocking legal later purchases")
	clear_items()
	c.items[0] = c.new_instance("everfrost")
	c._items_changed()
	c.gold = 375.0
	var done := []
	var skipped := c.shop_toward(["ludens_tempest", "spiked_bat"], done)
	check(skipped.has("ludens_tempest") and c.has_item("spiked_bat"), "illegal Mythic does not waste gold on its components or block a legal goal")
	clear_items()
	for i in 4: c.items[i] = c.new_instance("ruby_crystal")
	c._items_changed()
	c.gold = Game.items.infinity_edge.cost
	check(c.buy("infinity_edge").is_empty(), "two free slots allow direct purchase of a three-component recipe")
	clear_items()
	c.items[0] = c.new_instance("b_f_sword")
	c.items[1] = c.new_instance("pickaxe")
	for i in range(2, 6): c.items[i] = c.new_instance("ruby_crystal")
	c._items_changed()
	c.gold = c.price_for("infinity_edge").cost
	done.clear()
	c.shop_toward(["wits_end", "infinity_edge"], done)
	check(c.has_item("infinity_edge") and done.has("infinity_edge"), "autobuy combines directly with a completely full inventory")
	clear_items()
	var errors := PackedStringArray()
	var holder := {"id": "items", "pack": {"files": {}}, "textures": {}}
	Game.items["repeat_recipe_test"] = Content._item("repeat_recipe_test", {"name": "Repeated recipe", "cost": 1000,
		"rarity": "legendary", "from": ["long_sword", "long_sword"], "stats": {}}, holder, errors)
	c.items[0] = c.new_instance("long_sword")
	c._items_changed()
	c.gold = Game.items.long_sword.cost
	done.clear()
	c.shop_toward(["repeat_recipe_test"], done)
	check(c.count_items("") == 2 and c.gold == 0.0, "autobuy buys repeated missing components instead of treating one copy as both")
	c.gold = c.price_for("repeat_recipe_test").cost
	c.shop_toward(["repeat_recipe_test"], done)
	check(c.has_item("repeat_recipe_test"), "repeated components combine and consume both copies")
	clear_items()
	Game.items.erase("repeat_recipe_test")
	for id in Game.items:
		if id in PrismaticItems.CATALOG or id == PrismaticAnvil.ID: continue
		check((Game.items[id].rarity == "mythic") == PrismaticItems.MYTHICS_1124.has(id), "11.24 classification: " + id)
	c.items[0] = c.new_instance("kraken_slayer")
	c._items_changed()
	c.gold = 10000
	check(c.buy("infinity_edge").is_empty(), "11.24 Kraken and Infinity Edge can coexist")


func test_anvil() -> void:
	clear_items()
	c.gold = 3999.0
	check(c.buy(PrismaticAnvil.ID).begins_with("Not enough gold") and c.anvil_offers.is_empty(), "anvil needs exactly 4000g")
	c.gold = 4000.0
	c.command("buy", [PrismaticAnvil.ID])
	check(c.gold == 0.0 and c.count_items("") == 0 and c.anvil_offers.size() == 3, "anvil is consumed immediately and offers three choices")
	check(c.shop_undo.is_empty(), "anvil random rolls cannot be undone")
	var serial := c.anvil_serial
	var original := c.anvil_offers.duplicate()
	check(PrismaticAnvil.command(c, "prismatic_reroll", [serial, 0, original[0]]).is_empty(), "refresh offered item once")
	check(c.anvil_offers[0] not in original and c.anvil_offers[1] == original[1] and c.anvil_offers[2] == original[2], "refresh changes only its slot without duplicate offers")
	check(not PrismaticAnvil.command(c, "prismatic_reroll", [serial, 0, c.anvil_offers[0]]).is_empty(), "reject second refresh")
	check(not PrismaticAnvil.command(c, "prismatic_pick", [serial, 0, original[0]]).is_empty(), "reject stale offer")
	check(not PrismaticAnvil.command(c, "prismatic_pick", [serial - 1, 1, c.anvil_offers[1]]).is_empty(), "reject stale transaction")
	var choice: String = c.anvil_offers[1]
	check(PrismaticAnvil.command(c, "prismatic_pick", [serial, 1, choice]).is_empty(), "choose exactly one offered item")
	check(c.has_item(choice) and c.gold == 0.0 and c.anvil_offers.is_empty(), "selection grants item without another charge")
	check(c.buy(choice) != "", "Prismatic cannot be bought directly")
	check(Champion.sell_value(Game.items[choice]) == 2000, "Prismatic resale is 2000g")
	check(not PrismaticAnvil.pool(c).has(choice), "owned Prismatics never appear")
	clear_items()
	c.items[0] = c.new_instance("kraken_slayer")
	c.recompute_stats()
	var before: float = c.stats.bonus_attack_speed
	c.items[1] = c.new_instance("eleisas_miracle")
	c._items_changed()
	c.recompute_stats()
	check(is_equal_approx(c.stats.bonus_attack_speed, before + 0.1), "Prismatic grants one Legendary's Mythic passive bonus")
	clear_items()
	for i in 5: c.items[i] = c.new_instance("ruby_crystal")
	c._items_changed()
	c.gold = 10000.0
	check(c.buy(PrismaticAnvil.ID).is_empty(), "anvil reserves the last free slot")
	check(c.buy("long_sword").begins_with("One item slot"), "other purchases cannot consume reserved slot")
	choice = c.anvil_offers[0]
	check(PrismaticAnvil.command(c, "prismatic_pick", [c.anvil_serial, 0, choice]).is_empty(), "last-slot selection remains deliverable")
	clear_items()
	var count := 0
	for id in Game.items:
		if Game.items[id].rarity == "prismatic": count += 1
	check(count == 25, "complete adjusted pool has 25 non-overlapping, non-round-only Prismatics")
	for id in PrismaticItems.ROUND_ONLY: check(not Game.items.has(id), "round-only exclusion: " + id)
	check(Game.items.divine_sunderer.rarity == "mythic", "overlapping items retain their original version")


func test_effects() -> void:
	var foe: Champion = world.spawn("champion", {"peer": 9903, "team": 1, "character": "sion",
		"pos": c.global_position + Vector2(200, 0)})
	world.champions[9903] = foe
	foe.is_bot = false
	for id in PrismaticItems.CATALOG:
		clear_items()
		c.items[0] = c.new_instance(id)
		c._items_changed()
		c.recompute_stats()
		foe.hp = foe.stats.max_hp
		foe.dead = false
		foe.statuses.clear()
		PrismaticItems.tick(c)
		c.trigger("cast", c, null, {"cast_slot": "q"})
		c.trigger("attack_launch", foe)
		c.trigger("attack", foe, null, {"onhit": true})
		c.trigger("deal_damage", foe, null, {"dmg": 100.0, "dmg_raw": 200.0, "is_attack": true, "crit_hit": true, "is_ability": true})
		c.trigger("cc_applied", foe, null, {"cc": "stun"})
		c.trigger("energized", foe)
		c.trigger("heal_ally", c, null, {"amount": 10.0})
		world.time += 4.0
		PrismaticItems.tick(c)
		for i in 3: await get_tree().physics_frame
	clear_items()
	c.items[0] = c.new_instance("darksteel_talons")
	c._items_changed()
	c.recompute_stats()
	foe.hp = foe.stats.max_hp
	var hp := foe.hp
	c.trigger("attack", foe, null, {"onhit": true})
	check(foe.hp < hp, "Talons deal actual on-hit damage")
	clear_items()
	c.items[0] = c.new_instance("detonation_orb")
	c._items_changed()
	foe.hp = foe.stats.max_hp
	hp = foe.hp
	c.trigger("deal_damage", foe, null, {"dmg": 100.0, "is_ability": true})
	world.time += 3.1
	PrismaticItems.tick(c)
	check(is_equal_approx(foe.hp, hp - 15.0), "Orb stores and detonates actual true damage")
	clear_items()
	c.items[0] = c.new_instance("force_of_entropy")
	c._items_changed()
	c.recompute_stats()
	c.stats.crit_chance = 1.0
	foe.statuses.clear()
	foe.add_status({"type": "stun", "id": "native_cc", "time": 1.0}, c, "native_cc")
	check(is_equal_approx(foe.find_status("native_cc").time, 1.45), "Entropy affects native-kit statuses, not just JSON effects")
	foe.knockback(Vector2(100, 0), 0.4, false, c)
	check(is_equal_approx(foe.forced.time, 0.7), "Entropy extends airborne control without increasing displacement")
	foe.forced = null
	foe.statuses.clear()
	clear_items()
	c.items[0] = c.new_instance("puppeteer")
	c._items_changed()
	var friend: Champion = world.spawn("champion", {"peer": 9904, "team": 1, "character": "sion", "pos": foe.global_position + Vector2(100, 0)})
	world.champions[9904] = friend
	for i in 4: c.trigger("attack", foe, null, {"onhit": true})
	check(foe.berserk_target() == friend and foe.valid_target(friend) and not foe.can_cast(), "Puppeteer forces a real, otherwise-illegal allied attack target and prevents casts")
	var friend_hp := friend.hp
	foe.perform_attack(friend, 0.0)
	check(friend.hp < friend_hp, "Puppeteer's allied attacks deal actual friendly-fire damage")
	friend.dead = true
	foe.statuses.clear()
	c.prismatic_state.clear()
	for i in 4: c.trigger("attack", foe, null, {"onhit": true})
	foe.move_dir = Vector2.LEFT
	foe._act(1.0 / 60.0)
	check(foe.velocity.dot(c.global_position.direction_to(foe.global_position)) > 0.0, "a lone Puppeteer victim actually flees, overriding player steering")
	foe.statuses.clear()
	clear_items()
	c.items[0] = c.new_instance("reverberation")
	c._items_changed()
	c.recompute_stats()
	foe.hp = foe.stats.max_hp
	hp = foe.hp
	c.trigger("attack", foe, null, {"onhit": true})
	var one_hit := hp - foe.hp
	foe.hp = hp
	c.trigger("cc_applied", foe, null, {"cc": "knockback"})
	check(one_hit > 0.0 and is_equal_approx(hp - foe.hp, one_hit * 3.0), "Reverberation applies three actual native on-hits on immobilization")
	c.stats.item_haste = 10000.0
	PrismaticItems.ready(c, "lightning_rod", "minimum_test", 16.0, 6.0)
	check(is_equal_approx(PrismaticItems.state(c, "lightning_rod").minimum_test, world.time + 6.0), "item haste cannot bypass Lightning Rod's six-second minimum")
	clear_items()
	c.items[0] = c.new_instance("moonflair_spellblade")
	c._items_changed()
	c.trigger("cast", c)
	c.trigger("attack_launch", foe)
	check(c.has_status("buff") and not c.find_status("moonflair_speed").is_empty(), "Moonflair retains its boost after the first attack")
	c.trigger("attack_launch", foe)
	check(c.find_status("moonflair_speed").is_empty(), "Moonflair boost expires after exactly two attacks")
	clear_items()
	c.items[0] = c.new_instance("empyrean_promise")
	c._items_changed()
	c.recompute_stats()
	friend.dead = false
	friend.team = c.team
	friend.statuses.clear()
	world._scheduled.clear()
	PrismaticItems.run(c, friend, "empyrean_promise", Game.items.empyrean_promise.active.effects)
	world.time += 0.5
	world._run_scheduled()
	check(c.forced != null and c.forced.dash and c.has_status("shield") and friend.has_status("shield"), "Empyrean's delayed active creates a real dash and both shields")
	c.forced = null
	clear_items()
	c.items[0] = c.new_instance("reality_fracture")
	c._items_changed()
	PrismaticItems.mites(c, foe, 5)
	var mites := 0
	for u in world.units:
		if u is Summon and u.display_name == "Voidmite" and u.locked_target == foe:
			check(u.has_status("untargetable") and u.attack_def.damage_type == "magic", "Voidmites are untargetable magic attackers")
			mites += 1
	check(mites >= 5, "Reality Fracture summons actual target-locked units")
	world.hud.shop._anvil_key = ""
	clear_items()
	c.buy(PrismaticAnvil.ID)
	for i in 3: await get_tree().process_frame
	check(is_instance_valid(world.hud.shop._anvil_dialog) and world.hud.shop._anvil_dialog.visible, "anvil opens real choice UI even while shop is hidden")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--prismatic_shot="):
			for i in 8: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			check(get_viewport().get_texture().get_image().save_png(arg.trim_prefix("--prismatic_shot=")) == OK, "native anvil screenshot saves")
