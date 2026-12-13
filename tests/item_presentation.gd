extends Node

var world: World
var champion: Champion
var failed := false
var shots := ""


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[item_presentation] " + message)


func frames(count: int) -> void:
	for i in count: await get_tree().physics_frame


func _ready() -> void:
	shots = str(Game.cmdline.get("item_shots", ""))
	Content.wait_for_sprites = true
	Game.cmdline.merge({"auto": "practice", "map": "rift", "char": "sion", "compact": "1" if shots.is_empty() else "0"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null: return
	champion = world.local_champion
	world.started = false
	check(Game.content_errors.is_empty(), "roster loads without errors")
	test_ratios()
	test_icons()
	await test_effects()
	if not shots.is_empty():
		await capture_icons()
		await capture_effects()
	print("[item_presentation] %s (%d item illustrations)" % ["FAIL" if failed else "PASS", Game.items.size()])
	get_tree().quit(1 if failed else 0)


func test_ratios() -> void:
	for id in Game.characters:
		var definition: Dictionary = Game.characters[id]
		check(is_equal_approx(definition.stats.attack_speed_ratio, definition.stats.attack_speed),
			"base-AS placeholder preserves current scaling: " + id)
	check(is_equal_approx(Game.characters.sion.stats.attack_speed_ratio, 0.679), "League Sion ratio")
	var stats := champion.base_stats.duplicate()
	stats.attack_speed = 0.8
	stats.attack_speed_ratio = 0.6
	stats.bonus_attack_speed = 0.5
	champion._finish_attack_speed(stats)
	check(is_equal_approx(stats.attack_speed, 1.1), "bonus AS scales by ratio independently of base AS")
	stats.attack_speed = 0.8
	stats.bonus_attack_speed = 10.0
	champion._finish_attack_speed(stats)
	check(is_equal_approx(stats.attack_speed, 2.5), "ratio respects ordinary AS cap")
	stats.attack_speed = 0.8
	stats.bonus_attack_speed = 0.5
	champion.handicaps = {"stats": {"bonus_attack_speed": 0.5}}
	champion._finish_attack_speed(stats)
	check(is_equal_approx(stats.attack_speed_cap, 2.8), "positive lobby AS cap allowance uses the ratio")
	champion.handicaps = {}
	stats.attack_speed = 0.8
	champion.sion.form = SionKit.ZOMBIE
	champion._finish_attack_speed(stats)
	check(is_equal_approx(stats.attack_speed, 1.75), "Sion's zombie AS is unchanged")
	champion.sion.form = SionKit.ALIVE
	var base := champion.base_stats.duplicate()
	var runes := champion.rune_state
	champion.rune_state = null
	champion.base_stats.attack_speed = 0.8
	champion.base_stats.attack_speed_ratio = 0.6
	champion.base_stats.bonus_attack_speed = 0.5
	champion.add_status({"type": "buff", "id": "ratio_fixture", "time": 1.0,
		"add": {}, "mult": {"attack_speed": 2.0}}, champion, "ratio_fixture")
	champion.recompute_stats()
	check(is_equal_approx(champion.stats.attack_speed, 2.2), "total-AS multipliers apply to base and ratio scaling")
	champion.remove_status_id("ratio_fixture")
	champion.base_stats = base
	champion.rune_state = runes
	champion.recompute_stats()


func test_icons() -> void:
	var hashes := {}
	var images := {}
	for id in Game.items:
		var item: Dictionary = Game.items[id]
		if item.get("icon") != null: continue
		var texture := ItemArtwork.texture(item)
		check(texture != null, "valid original artwork: " + id)
		if texture == null: continue
		var image := texture.get_image()
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(image.get_data())
		var key := digest.finish().hex_encode()
		check(not hashes.has(key), "no duplicate illustrations: %s / %s" % [id, hashes.get(key, "")])
		hashes[key] = id
		image.resize(24, 24, Image.INTERPOLATE_LANCZOS)
		images[id] = image
	var smallest := 1.0
	var closest := ""
	var nearest: Array = []
	var ids := images.keys()
	for i in ids.size():
		for j in range(i):
			var distance := 0.0
			for y in range(4, 21):
				for x in range(4, 21):
					var a: Color = images[ids[i]].get_pixel(x, y)
					var b: Color = images[ids[j]].get_pixel(x, y)
					distance += absf(a.get_luminance() - b.get_luminance())
			distance /= 17.0 * 17.0
			if distance < 0.035: nearest.append([distance, ids[i], ids[j]])
			if distance < smallest:
				smallest = distance
				closest = "%s / %s" % [ids[i], ids[j]]
	if not nearest.is_empty():
		nearest.sort_custom(func(a, b): return a[0] < b[0])
		print("[item_presentation] close silhouettes: ", nearest.slice(0, 8))
	check(smallest >= 0.035, "artwork must differ in grayscale, not just hue: %.4f (%s)" % [smallest, closest])


func test_effects() -> void:
	var target: Champion = world.spawn("champion", {"peer": 9850, "team": 1, "character": "g",
		"pos": champion.global_position + Vector2(180, 0)})
	world.fog._collect(world.local_team)
	world.fog._compute(world.local_team)
	for id in PrismaticItems.MYTHICS_1124 + PrismaticItems.CATALOG.keys():
		var before := target.hp
		ItemFx.emit(champion, id, "fixture", target)
		check(world.fx_layer.get_children().any(func(node): return node is ItemFx and node.data.id == id),
			"Mythic/Prismatic proc is rendered: " + id)
		check(is_equal_approx(before, target.hp), "cosmetic playback cannot damage units: " + id)
	await frames(2)
	var first: ItemFx = world.fx_layer.get_children().filter(func(node): return node is ItemFx)[0]
	target.hide()
	first._process(0.0)
	check(not first.visible, "hidden target cannot be revealed by item feedback")
	target.show()
	await frames(42)
	champion.item_fx_times.clear()
	champion.items[0] = champion.new_instance("kraken_slayer")
	champion._items_changed()
	for i in 3: champion.trigger("attack", target)
	check(world.fx_layer.get_children().any(func(node): return node is ItemFx and node.data.id == "kraken_slayer"),
		"actual Kraken third-hit passive produces item-specific feedback")
	champion.items[0] = null
	champion._items_changed()
	target.add_status({"type": "mark", "id": "detonation_orb", "time": 3.0}, champion, "fixture")
	ItemFx.emit(champion, "detonation_orb", "fuse", target, {"stage": "mark", "dur": 3.0})
	await frames(18)
	target.remove_status_id("detonation_orb", champion)
	await frames(2)
	var marker_active := world.fx_layer.get_children().any(func(node):
		return node is ItemFx and node.data.id == "detonation_orb" and node.stage == "mark" and not node.is_queued_for_deletion())
	check(not marker_active, "item marker ends with its actual status")
	world.despawn(target)
	await frames(2)


class Atlas extends Control:
	var ids: Array
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("07131c"))
		for i in ids.size():
			var at := Vector2(24 + i % 10 * 124, 24 + i / 10 * 126)
			ItemUI.draw_icon(self, Rect2(at, Vector2(88, 88)), Game.items[ids[i]])
			draw_string(ThemeDB.fallback_font, at + Vector2(-9, 106), Game.items[ids[i]].name,
				HORIZONTAL_ALIGNMENT_CENTER, 108, 11, Color("e8dfc8"))


func capture_icons() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1264, ceili(Game.items.size() / 10.0) * 126 + 40)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(viewport)
	var atlas := Atlas.new()
	atlas.ids = Game.items.keys()
	atlas.ids.sort()
	atlas.size = viewport.size
	viewport.add_child(atlas)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(viewport.get_texture().get_image().save_png(shots.path_join("all-item-icons.png")) == OK, "save full item icon atlas")
	viewport.queue_free()


func capture_effects() -> void:
	world.hud.center_label.hide()
	world.indicator.hide()
	champion.item_fx_times.clear()
	for node in world.fx_layer.get_children():
		node.queue_free()
	world.cam_locked = false
	world.edge_pan = false
	var center := champion.global_position
	world.camera.position = center + Vector2(280, 40)
	var ids := ["lightning_rod", "kinkou_jitte", "detonation_orb", "puppeteer", "sunfire_aegis", "liandrys_anguish", "kraken_slayer", "moonstone_renewer"]
	for i in ids.size():
		var target: Champion = world.spawn("champion", {"peer": 9860 + i, "team": champion.team,
			"character": "sion", "pos": center + Vector2((i % 4) * 180, (i / 4) * 240 - 160)})
		var id: String = ids[i]
		target.player_name = Game.items[id].name
		var options := {}
		if id == "lightning_rod": options = {"stage": "warn", "radius": 250, "dur": 1.5}
		if id == "sunfire_aegis": options = {"stage": "zone", "radius": 325, "dur": 1.05}
		if id == "kinkou_jitte":
			target.add_status({"type": "mark", "id": "kinkou_weakpoint", "time": 15.25,
				"angle": -PI * 0.5, "expose": world.time}, champion, "fixture")
			options = {"stage": "weakpoint", "radius": 90, "dur": 15.25, "delay": 0, "angle": -PI * 0.5}
		if id == "detonation_orb":
			target.add_status({"type": "mark", "id": id, "time": 3}, champion, "fixture")
			options = {"stage": "mark", "dur": 3}
		if id == "puppeteer":
			target.add_status({"type": "mark", "id": "puppeteer_berserk", "time": 2}, champion, "fixture")
			options = {"stage": "puppet", "dur": 2}
		ItemFx.emit(champion, id, "fixture", target, options)
	await frames(12)
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(shots.path_join("item-effect-showcase.png")) == OK, "save native effect showcase")
