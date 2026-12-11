extends Node

var failed := false
var shots := ""
var world: World


func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error("[loadout_features] " + message)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--feature_shots="):
			shots = arg.trim_prefix("--feature_shots=")
		if arg.begins_with("--feature_width="):
			var width := int(arg.trim_prefix("--feature_width="))
			get_tree().root.size = Vector2i(width, width * 9 / 16)
			get_tree().root.content_scale_size = get_tree().root.size
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline.merge({"auto": "practice", "map": "rift", "char": "sion", "compact": "0"}, true)
	var main_scene: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_scene)
	for i in 36:
		await get_tree().physics_frame
	world = Game.world
	world.started = false
	test_presets()
	test_handicaps()
	test_items()
	test_statuses()
	test_terrain()
	await capture_world()
	world.shutdown()
	main_scene.queue_free()
	await get_tree().process_frame
	Game.cmdline.erase("auto")
	Game.start_practice()
	Game.add_bot(0)
	Game.add_bot(1)
	Game._apply_change(1, "character", "sion")
	var lobby = load("res://scripts/ui/lobby.gd").new()
	add_child(lobby)
	Game._apply_change(1, "handicaps", {"damage_percent": 25.0, "gold_percent": 50.0,
		"start_gold": 1000.0, "stats": {"max_mana": 10000.0, "ability_haste": 500.0}})
	for i in 5:
		await get_tree().process_frame
	check(lobby.size.x <= get_viewport().get_visible_rect().size.x, "champion select fits viewport")
	check(lobby.details.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x,
		"champion preview is not clipped at the viewport edge")
	check(lobby.start_btn.disabled, "match waits for human lock-in")
	Game._apply_change(1, "lock", true)
	check(not lobby.start_btn.disabled, "lock-in enables start")
	await screenshot("champion-select")
	check(lobby.preview_abilities.get_child_count() == 5, "champion preview shows all five authored or generated ability icons")
	var editor := RunePageEditor.new()
	add_child(editor)
	get_tree().root.gui_embed_subwindows = true
	editor.open("Sion", Game.default_runes("sion"), func(_page): pass, "sion")
	for i in 5:
		await get_tree().process_frame
	check(not editor.get_ok_button().disabled, "preset opens as a valid rune page")
	await screenshot("rune-picker")
	for control in editor.find_children("*", "Button", true, false):
		if control.has_meta("rune_row") and int(control.get_meta("rune_row")) == 2 and control.get_meta("rune_key") == "shards":
			check(control.get_global_rect().end.y < editor.description.get_global_rect().position.y,
				"defense shards are visible without scrolling")
	editor._change_tree("primary", "Domination")
	await get_tree().process_frame
	editor._select("major", 0, 6362)
	editor.show_legacy = true
	editor._refresh()
	for i in 3:
		await get_tree().process_frame
	check(Runes.valid(editor.page), "legacy keystone remains legal")
	await screenshot("legacy-rune-picker")
	editor.queue_free()
	await get_tree().process_frame
	lobby._edit_handicaps(1)
	for i in 5:
		await get_tree().process_frame
	await screenshot("positive-bonuses")
	if not shots.is_empty():
		lobby.queue_free()
		await get_tree().process_frame
		var menu: Control = load("res://scripts/ui/menu.gd").new()
		add_child(menu)
		await screenshot("main-menu")
		var settings := SettingsMenu.new()
		add_child(settings)
		await screenshot("settings")
	print("[loadout_features] ", "FAIL" if failed else "PASS", " (", Game.characters.size(), " champions)")
	get_tree().quit(1 if failed else 0)


func test_presets() -> void:
	for profile in ChampionPresets.BUILDS:
		for list in ChampionPresets.BUILDS[profile].values():
			check(ChampionPresets.build_error(list).is_empty(), "valid catalog build for " + str(profile))
	Game.players[-99] = {"name": "Draft bot", "team": 1, "character": "sion", "bot": true, "locked": true}
	Game._deal_champion_cards(-99)
	var drafted: Dictionary = Game.players[-99]
	var definition: Dictionary = Game.characters[drafted.draft_character]
	check(not drafted.locked, "new random cards reset lock-in")
	check(ChampionPresets.runes(definition).values().has(drafted.runes), "random bot uses its drafted champion's rune preset")
	check(ChampionPresets.builds(definition).values().has(drafted.build), "random bot uses its drafted champion's item preset")
	Game.players.erase(-99)
	for cid in Game.characters:
		var d: Dictionary = Game.characters[cid]
		var pages := ChampionPresets.runes(d)
		var builds := ChampionPresets.builds(d)
		check(pages.size() >= 3, cid + " has at least three rune presets")
		check(builds.size() >= 3, cid + " has at least three builds")
		for name in pages:
			check(Runes.valid(pages[name]), cid + ": legal page " + str(name))
		for name in builds:
			check(ChampionPresets.build_error(builds[name]).is_empty(), cid + ": valid items " + str(name))
			check(builds[name].size() == 6, cid + ": full six-item build " + str(name))
			var mythics := 0
			for id in builds[name]:
				mythics += int(Game.items[id].rarity == "mythic")
			check(mythics <= 1, cid + ": no conflicting mythics " + str(name))


func test_handicaps() -> void:
	check(not LobbyHandicaps.can_edit(2, 2, true), "host-only bonuses reject guests")
	check(LobbyHandicaps.can_edit(2, 1, true), "host can edit another human")
	check(LobbyHandicaps.can_edit(2, 2, false), "self editing is allowed")
	check(not LobbyHandicaps.can_edit(2, 3, false), "cannot edit another guest")
	check(not LobbyHandicaps.error({"gold_percent": -1.0}).is_empty(), "negative bonus rejected")
	check(not LobbyHandicaps.error({"stats": {"size": 100.0}}).is_empty(), "non-beneficial stat rejected")
	check(not LobbyHandicaps.error({"start_gold": INF}).is_empty(), "non-finite bonus rejected")
	var saved := Game.players.duplicate(true)
	var was_match := Game.in_match
	Game.in_match = false
	Game.players[2] = {"name": "Guest", "team": 0, "character": "sion", "bot": false}
	Game.settings.handicaps_host_only = true
	Game._apply_change(2, "handicaps", {"start_gold": 100.0}, 2)
	check(not Game.players[2].has("handicaps"), "server rejects guest bonus edits in host-only mode")
	Game._apply_change(2, "handicaps", {"start_gold": 100.0}, 1)
	check(Game.players[2].handicaps.start_gold == 100.0, "host can edit another human server-side")
	Game.players = saved
	Game.in_match = was_match
	Game.settings.handicaps_host_only = false
	var c: Champion = world.spawn("champion", {"peer": 9901, "team": 0, "character": "sion",
		"pos": world.map.spawn_point(0), "handicaps": {"damage_percent": 100.0, "gold_percent": 100.0,
			"stats": {"max_mana": 10000.0, "ability_haste": 500.0, "bonus_attack_speed": 5.0}}})
	var normal := world.local_champion
	check(is_equal_approx(c.stats.max_mana, normal.stats.max_mana + 10000.0), "flat mana applies")
	check(is_equal_approx(c.stats.ability_haste, normal.stats.ability_haste + 500.0), "500 haste is allowed")
	check(c.stats.attack_speed > 2.5, "positive attack speed bonuses can exceed the normal cap")
	check(is_equal_approx(c.stats.damage_mult, normal.stats.damage_mult * 2.0), "damage bonus multiplies once")
	c.add_gold(100.0)
	check(is_equal_approx(c.gold, 200.0), "gold bonus multiplies once")


func test_items() -> void:
	var c := world.local_champion
	var baseline: float = c.stats.attack_damage
	c.gold = 10000.0
	check(c.buy("spiked_bat").is_empty(), "bat buys")
	c.trigger("takedown", c, null, {"amount": 1.0})
	check(c.counters.flesh == 2.0, "bat kills grant two stacks")
	c.trigger("takedown", c, null, {"amount": 0.0})
	check(c.counters.flesh == 3.0, "bat assists grant one stack")
	c.counters.flesh = 10.0
	c.recompute_stats()
	check(is_equal_approx(c.stats.attack_damage, baseline + 35.0), "bat ten stacks grant 35 AD total")
	check(c.buy("mejais_fleshraker").is_empty(), "rake upgrades bat")
	c.recompute_stats()
	check(c.counters.flesh == 10.0, "upgrade preserves AD stacks")
	check(is_equal_approx(c.stats.lethality, c.base_stats.lethality + 20.0), "ten stacks unlock lethality")
	c.trigger("takedown", c, null, {"amount": 1.0})
	check(c.counters.flesh == 14.0, "rake kills grant four stacks")
	c.trigger("takedown", c, null, {"amount": 0.0})
	check(c.counters.flesh == 16.0, "rake assists grant two stacks")
	c.trigger("death", c)
	check(c.counters.flesh == 6.0, "rake death removes ten stacks")
	c.counters.flesh = 9.0
	c.recompute_stats()
	check(is_equal_approx(c.stats.lethality, c.base_stats.lethality), "nine stacks do not unlock lethality")
	check(float(c.counters.get("glory", 0.0)) == 0.0, "AP stacks are independent")


func test_statuses() -> void:
	var c := world.local_champion
	c.add_status({"type": "buff", "id": "custom_power", "time": 10.0, "add": {"ability_power": 50.0}, "mult": {},
		"hidden": true, "description": "A custom champion power."}, c)
	c.add_status({"type": "slow", "id": "chilled", "time": 3.0, "amount": 0.2}, c)
	var rows := c.status_rows()
	check(rows.any(func(row): return row.id == "custom_power" and row.description.contains("Ability Power")),
		"hidden authored buffs have icon descriptors and useful text")
	check(rows.any(func(row): return row.id == "chilled" and row.kind == "slow"), "debuffs included")
	var puppet: Champion = world.spawn("champion", {"peer": 9902, "team": 1, "character": "g",
		"pos": world.map.spawn_point(1)})
	puppet.puppet = true
	world._rpc_status_rows([[puppet.net_id, rows]])
	check(puppet.status_rows().size() == rows.size(), "inspection status replication covers non-owner champions")
	world.time += 20.0
	check(puppet.status_rows().is_empty(), "client status descriptors expire")
	puppet.flags = Unit.F_STUN
	check(puppet.status_rows().any(func(row): return row.kind == "stun"), "short client CC icons use immediate snapshot flags")
	puppet.flags = 0
	check(puppet.status_rows().is_empty(), "snapshot-only CC icons clear immediately")


func test_terrain() -> void:
	var turret: Tower
	for u in world.structures:
		if u is Tower and not u.is_nexus:
			turret = u
			break
	check(turret != null, "Rift has turret")
	if turret == null:
		return
	check(is_equal_approx(turret.radius, Tower.TERRAIN_RADIUS), "classic turret has correct footprint")
	var bases := 0
	for child in world.map.get_children():
		if child is StaticBody2D:
			for shape in child.get_children():
				if shape is CollisionShape2D and shape.shape is CircleShape2D and is_equal_approx(shape.shape.radius, Tower.TERRAIN_RADIUS):
					bases += 1
	check(bases > 0, "turret bases are persistent static terrain")
	turret.die()
	var query := PhysicsPointQueryParameters2D.new()
	query.position = turret.global_position
	query.collision_mask = 1
	check(not world.get_world_2d().direct_space_state.intersect_point(query).is_empty(),
		"destroyed turret base still physically blocks terrain movement")


func capture_world() -> void:
	var c := world.local_champion
	world.hud.center_label.hide()
	world.hud.kill_feed.hide()
	world.hud.banner.hide()
	for u in world.structures:
		if u is Tower and not u.is_nexus and not u.dead and u.team == c.team:
			c.teleport(u.global_position + Vector2(200, 20))
			world.camera.position = u.global_position + Vector2(90, 50)
			break
	world.hud.inspected_unit = c
	c.recompute_stats()
	if not shots.is_empty():
		for i in 4:
			await get_tree().process_frame
		Input.warp_mouse(c.overlay.get_global_transform_with_canvas() * c.status_rect(0).get_center())
	await screenshot("classic-turrets-and-status")
	check(world.hud.bar.get_global_rect().end.x + 8 <= world.hud.minimap.get_global_rect().position.x,
		"HUD does not overlap minimap at native resolution")
	if shots.is_empty():
		return
	world.hud.toggle_shop()
	world.hud.shop._select("infinity_edge")
	await get_tree().process_frame
	var shop_rect := world.hud.shop.get_global_rect()
	var screen := get_viewport().get_visible_rect().size
	check(shop_rect.position.x >= 0 and shop_rect.position.y >= 0 and shop_rect.end.x <= screen.x
		and shop_rect.end.y <= screen.y, "shop is fully on-screen")
	await screenshot("item-shop")
	world.hud.toggle_shop()
	world.hud.inspected_unit = null
	var center: Vector2 = world.map.size * 0.5
	var index := 0
	for cid in Game.characters:
		var at := center + Vector2((index % 5 - 2) * 180, (index / 5) * 220 - 110)
		if cid == "sion":
			c.teleport(at)
		else:
			var champion: Champion = world.spawn("champion", {"peer": 9910 + index, "team": c.team, "character": cid,
				"pos": world.map.nearest_open(at)})
			world.champions[9910 + index] = champion
		index += 1
	world.camera.position = center
	Input.warp_mouse(Vector2(22, 70))
	for i in 20: await get_tree().physics_frame
	await screenshot("champion-lineup")
	var units: Array = world.champions.values().filter(func(unit): return unit != c and unit.team == c.team and not unit.dead)
	if not units.is_empty():
		var target: Champion = units[0]
		world.fx("rune", {"id": 8005, "s": c.net_id, "t": target.net_id, "k": "exposed", "dur": 6})
		world.fx("rune", {"id": 8473, "s": c.net_id, "t": c.net_id, "k": "plates", "stacks": 3, "dur": 3})
		world.fx("hit", {"v": target.net_id, "s": c.net_id, "a": 184.0, "t": "magic", "x": "ability",
			"c": Color("86bbef"), "r": -0.5})
		await screenshot("combat-feedback")


func screenshot(name: String) -> void:
	if shots.is_empty():
		return
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	check(image.save_png(shots.path_join(name + ".png")) == OK, "save visual proof " + name)
