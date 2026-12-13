extends Node

var world: World
var caster: Champion
var target: Champion
var failed := false
var shots := ""
var caption: Label


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[rune_feedback] " + message)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func effects(id: int, kind := "") -> Array:
	return world.fx_layer.get_children().filter(func(node):
		return node is RuneFx and node.id == id and node.k == kind and not node.is_queued_for_deletion())


func select_rune(id: int) -> void:
	caster.rune_state = RuneState.new(caster, {"major": [id], "minor": [], "shards": []})
	caster.recompute_stats()
	target.remove_status_id("press_the_attack")
	target.hp = target.stats.max_hp


func _ready() -> void:
	shots = str(Game.cmdline.get("audit_shots", ""))
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline.merge({"auto": "practice", "map": "arena", "char": "wynn", "compact": "0"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null: return
	caster = world.local_champion
	check(Game.content_errors.is_empty(), "the complete personal roster loads without content errors")
	check(Game.characters.has("wynn") and Game.characters.has("g") and Game.characters.has("hackan"),
		"the caster and both rune targets exist in Finn's actual roster")
	caster.teleport(Vector2(1200, 900))
	caster.command("stop", [])
	caster.ranks.q = 1
	target = world.spawn("champion", {"peer": 9301, "team": 1, "character": "g",
		"name": "Rune target", "pos": Vector2(1600, 900)})
	target.rune_state = null
	target.base_stats.max_hp = 20000.0
	target.base_stats.hp_regen = 0.0
	target.recompute_stats()
	target.hp = target.stats.max_hp
	world.cam_locked = false
	world.edge_pan = false
	world.camera.global_position = Vector2(1450, 850)
	world.cam_zoom = 1.0
	await frames(60)

	select_rune(8005)
	target.take_damage(5.0, caster, "true", {"attack": true})
	var marks := effects(8005, "stack")
	check(marks.size() == 1 and int(marks[0].d.stacks) == 1, "first attack displays one target stack")
	await shot("pta-1", "PRESS THE ATTACK  |  Hit 1 of 3")
	await frames(16)
	target.take_damage(5.0, caster, "true", {"attack": true})
	marks = effects(8005, "stack")
	check(marks.size() == 1 and int(marks[0].d.stacks) == 2, "second attack replaces the marker with two stacks")
	await shot("pta-2", "PRESS THE ATTACK  |  Hit 2 of 3")
	if marks.size() == 1:
		var before := target.hp
		Kits.play_fx(world, "rune", marks[0].d.duplicate(true))
		check(effects(8005, "stack").size() == 1 and is_equal_approx(target.hp, before),
			"client FX playback replaces stack markers without applying gameplay damage")
	await frames(16)
	target.take_damage(5.0, caster, "true", {"attack": true})
	check(effects(8005, "stack").is_empty() and effects(8005, "exposed").size() == 1
		and not target.find_status("press_the_attack").is_empty(), "third hit bursts and exposes the target for six seconds")
	await frames(12)
	await shot("pta-3", "PRESS THE ATTACK  |  Third-hit burst + exposed target")
	await frames(48)
	check(effects(8005, "exposed").size() == 1, "exposed marker persists after the brief proc animation")
	await shot("pta-exposed", "PRESS THE ATTACK  |  Persistent six-second exposure")
	var exposure := effects(8005, "exposed")
	if exposure.size() == 1:
		target.hide()
		exposure[0]._process(0.0)
		check(not exposure[0].visible, "target markers do not reveal a hidden target")
		target.show()
		exposure[0]._process(0.0)
		check(exposure[0].visible, "target markers return when their target becomes visible")
		target.dead = true
		exposure[0]._process(0.0)
		target.dead = false
		check(effects(8005, "exposed").is_empty(), "target death removes its persistent marker")

	var other: Champion = world.spawn("champion", {"peer": 9302, "team": 1, "character": "hackan",
		"name": "Nearby enemy", "pos": target.global_position + Vector2(110, 0)})
	other.rune_state = null
	other.base_stats.max_hp = 20000.0
	other.base_stats.hp_regen = 0.0
	other.recompute_stats()
	other.hp = other.stats.max_hp
	select_rune(8005)
	target.take_damage(5.0, caster, "true", {"attack": true})
	other.take_damage(5.0, caster, "true", {"attack": true})
	marks = effects(8005, "stack")
	check(int(caster.rune_state.state.pta) == 1 and marks.size() == 1 and int(marks[0].d.t) == other.net_id,
		"switching targets resets the count and removes the previous target's stack marker")
	world.time += 4.01
	check(int(caster.rune_state.keystone_view()[3]) == 0, "expired Press the Attack stacks disappear from the HUD")
	for marker in marks:
		marker._process(4.1)
	check(effects(8005, "stack").is_empty(), "expired target markers are removed")

	select_rune(8010)
	for count in range(1, 6):
		target.take_damage(1.0, caster, "true", {"attack": true})
		var conqueror := effects(8010, "stacks")
		check(conqueror.size() == 1 and int(conqueror[0].d.stacks) == count,
			"Conqueror replaces its persistent marker at stack %d" % count)
		await frames(4)
		if count in [2, 5]:
			await shot("conqueror-%d" % count, "CONQUEROR  |  %d of 5 historical stacks" % count)
	await frames(90)
	check(caster.rune_state.conqueror_active() and effects(8010, "stacks").size() == 1,
		"full-stack Conqueror remains visible after the short proc glow ends")
	world.cam_zoom = 0.4
	world.camera.zoom = Vector2.ONE * 0.4
	await frames(2)
	await shot("conqueror-zoomed", "CONQUEROR  |  Screen-readable full-stack marker at zoom 0.4")
	var conqueror := effects(8010, "stacks")
	if conqueror.size() == 1:
		caster.hide()
		conqueror[0]._process(0.0)
		check(not conqueror[0].visible, "Conqueror markers follow their champion's fog visibility")
		caster.show()
		conqueror[0]._process(0.0)
		check(conqueror[0].visible, "Conqueror markers return with their visible champion")
		conqueror[0]._process(float(conqueror[0].dur) + 0.1)
		check(effects(8010, "stacks").is_empty(), "Conqueror markers expire with their stack window")
	world.cam_zoom = 1.0
	world.camera.zoom = Vector2.ONE

	await summoner_visuals()
	if DisplayServer.get_name() != "headless":
		await static_minimap()
	select_rune(6362)
	target.take_damage(1.0, caster, "true", {"attack": true})
	world.time += 4.9
	target.take_damage(1.0, caster, "true", {"ability": "q"})
	world.time += 4.9
	target.take_damage(1.0, caster, "true", {"ability": "w"})
	check(not caster.rune_state.timers.has(6362), "Thunderlord requires three hits inside one five-second window, not a refreshed chain")
	await frames(60)
	select_rune(6362)
	var nearby_hp := other.hp
	target.take_damage(1.0, caster, "true", {"attack": true})
	await frames(16)
	target.take_damage(1.0, caster, "true", {"ability": "q"})
	check(not caster.rune_state.timers.has(6362) and is_equal_approx(other.hp, nearby_hp),
		"Thunderlord does not strike before the third hit")
	await frames(16)
	target.take_damage(1.0, caster, "true", {"ability": "w"})
	check(caster.rune_state.timers.has(6362) and other.hp < nearby_hp and effects(6362).size() == 1,
		"Thunderlord third hit damages nearby enemies and plays its lightning effect")
	await frames(7)
	await shot("thunderlord", "THUNDERLORD'S DECREE  |  Third-hit lightning + area damage")
	nearby_hp = other.hp
	target.take_damage(1.0, caster, "true", {"ability": "e"})
	check(is_equal_approx(other.hp, nearby_hp), "Thunderlord cannot proc again during its shared cooldown")

	var page := Runes.preset("assassin")
	page.major[0] = 6362
	check(Runes.valid(page), "Thunderlord's Decree is available in a valid rune page")
	var editor := RunePageEditor.new()
	add_child(editor)
	editor.open("Legacy rune selection", page, func(_chosen): pass)
	editor.show_legacy = true
	editor._select("major", 0, 8112)
	await frames(1)
	var keystone := find_rune_button(editor.fields, "Thunderlord's Decree")
	check(keystone != null, "Thunderlord's Decree has a selectable icon")
	if keystone != null:
		keystone.pressed.emit()
	await frames(1)
	check(editor.page.major[0] == 6362, "the rune editor actually selects Thunderlord's Decree")
	await shot("thunderlord-selection", "LEGACY RUNES  |  Thunderlord's Decree is selectable")
	editor.queue_free()

	select_rune(8229)
	target.take_damage(1.0, caster, "true", {"ability": "q"})
	await frames(26)
	await shot("comet", "ARCANE COMET  |  Flight from caster to the target's hit position")
	select_rune(8214)
	target.take_damage(1.0, caster, "true", {"attack": true})
	await frames(15)
	await shot("aery", "SUMMON AERY  |  Outbound flight, followed by return")
	await other_runes()
	check(Game.content_errors.is_empty(), "rune casts introduce no content errors")
	print("[rune_feedback] ", "FAIL" if failed else "PASS")
	world.shutdown()
	await frames(2)
	get_tree().quit(1 if failed else 0)


func find_rune_button(node: Node, label: String) -> Button:
	if node is Button and node.text == label:
		return node
	for child in node.get_children():
		var found := find_rune_button(child, label)
		if found != null:
			return found
	return null


func summoner_visuals() -> void:
	caster.rune_state = null
	caster.summoners = ["ghost", "barrier"]
	caster.sum_cd = [0.0, 0.0]
	caster.use_summoner(0, caster.global_position, -1)
	target.summoners = ["ignite", "exhaust"]
	target.sum_cd = [0.0, 0.0]
	target.use_summoner(0, caster.global_position, caster.net_id)
	target.use_summoner(1, caster.global_position, caster.net_id)
	caster.use_summoner(1, caster.global_position, -1)
	check(caster.summoner_visuals().has("ghost") and caster.summoner_visuals().has("ignite")
		and caster.summoner_visuals().has("exhaust") and caster.summoner_visuals().has("barrier"),
		"actual summoner casts expose distinct persistent visual states")
	check(caster.summoner_visuals().count("ignite") == 1, "Ignite's burn/reveal/grievous effects share one visual badge")
	await frames(10)
	await shot("summoner-effects", "GHOST / IGNITE / EXHAUST / BARRIER  |  Distinct persistent cues")
	caster.command("move", [caster.global_position + Vector2(250, 100)])
	await frames(20)
	check(world.under_layer.get_children().any(func(node): return node is Sprite2D),
		"ordinary Ghost movement leaves bounded afterimages without requiring dash speed")
	world.cam_zoom = 0.4
	world.camera.zoom = Vector2.ONE * 0.4
	await frames(2)
	await shot("summoner-effects-zoomed", "SUMMONER SPELLS  |  Labels keep their screen size at zoom 0.4")
	caster.command("stop", [])
	var client: Champion = world.spawn("champion", {"peer": 9303, "team": 0, "character": "sion",
		"name": "Guest status preview", "pos": caster.global_position + Vector2(100, 120)})
	client.puppet = true
	world._rpc_status_rows([[client.net_id, caster.status_rows()]])
	check(client.summoner_visuals().has("ghost") and client.summoner_visuals().has("ignite"),
		"guest visual cues read replicated descriptors, not absent authoritative statuses")
	for row in client.remote_status_rows:
		row.expires_at = world.time - 1.0
	check(client.summoner_visuals().is_empty(), "expired guest spell descriptors cannot leave stale visual cues")
	world.champions.erase(9303)
	world.despawn(client)
	var emitter := caster.status_fx
	check(emitter != null and emitter.amount == 18 and emitter.emitting,
		"Ignite keeps its strong particle emitter running")
	caster.remove_status_id("ignite")
	await get_tree().process_frame
	await get_tree().process_frame
	check(caster.status_fx == emitter and emitter.amount == 18 and emitter.color == Color("65e4ff"),
		"the existing emitter immediately switches from Ignite to Ghost")
	caster.remove_status_id("ghost")
	await get_tree().process_frame
	await get_tree().process_frame
	check(caster.status_fx == emitter and emitter.amount == 10 and emitter.gravity == Vector2(0, 60),
		"the existing emitter switches to weaker falling Exhaust particles: %s amount=%d gravity=%s" % [
			caster.summoner_visuals(), emitter.amount, emitter.gravity])
	for id in ["ghost", "ignite", "exhaust", "barrier"]:
		caster.remove_status_id(id)
	check(caster.summoner_visuals().is_empty(), "spell markers disappear when their actual statuses end")
	target.summoners = ["heal", "exhaust"]
	target.sum_cd = [0.0, 0.0]
	target.use_summoner(0, target.global_position, -1)
	check(target.summoner_visuals().has("heal_speed"), "Heal's actual one-second haste drives its healing cue")
	await frames(8)
	await shot("heal-on-target", "HEAL  |  Distinct healing cross and green pulse")
	target.remove_status_id("heal_speed")
	caster.summoners = ["ignite", "ghost"]
	caster.sum_cd = [0.0, 0.0]
	caster.use_summoner(0, target.global_position, target.net_id)
	world.cam_zoom = 1.0
	world.camera.zoom = Vector2.ONE
	await frames(8)
	await shot("ignite-on-target", "IGNITE  |  Persistent flames without other spell effects")
	world.cam_zoom = 0.4
	world.camera.zoom = Vector2.ONE * 0.4
	await frames(2)
	await shot("ignite-on-target-zoomed", "IGNITE  |  Flame silhouette and readable label at zoom 0.4")
	target.remove_status_id("ignite")
	world.cam_zoom = 1.0
	world.camera.zoom = Vector2.ONE


func static_minimap() -> void:
	var calls := [0]
	var minimap := world.hud.minimap
	var draw := minimap.draw_func
	minimap.draw_func = func(control):
		calls[0] += 1
		draw.call(control)
	minimap.queue_redraw()
	await frames(8)
	check(calls[0] == 1, "static minimap terrain draws once across eight moving frames")
	var size := minimap.size
	minimap.size += Vector2(8, 8)
	await frames(3)
	check(calls[0] == 2, "resizing invalidates and redraws minimap terrain")
	minimap.size = size
	minimap.draw_func = draw


func shot(name: String, title: String) -> void:
	if shots == "":
		return
	if caption == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		caption = Label.new()
		caption.position = Vector2(28, 24)
		caption.add_theme_font_size_override("font_size", 25)
		caption.add_theme_color_override("font_color", Color("#f3d991"))
		caption.add_theme_color_override("font_outline_color", Color("#111c26"))
		caption.add_theme_constant_override("outline_size", 9)
		layer.add_child(caption)
	caption.text = title
	var error := DirAccess.make_dir_recursive_absolute(shots)
	check(error == OK, "screenshot output directory is writable")
	await RenderingServer.frame_post_draw
	error = get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))
	check(error == OK, "screenshot saved: " + name)


func other_runes() -> void:
	await frames(90)
	caster.command("stop", [])
	caster.base_stats.max_hp = 20000.0
	caster.base_stats.hp_regen = 0.0
	caster.recompute_stats()
	caster.hp = caster.stats.max_hp
	select_rune(8473)
	caster.take_damage(100.0, target, "true", {"attack": true})
	var plates := effects(8473, "plates")
	check(plates.size() == 1 and int(plates[0].d.stacks) == 3, "Bone Plating opens with three visible plates on its defender")
	await frames(16)
	await shot("bone-plating-3", "BONE PLATING  |  Three plates protect the defender")
	for count in [2, 1, 0]:
		caster.take_damage(100.0, target, "true", {"attack": true})
		plates = effects(8473, "plates")
		check((count == 0 and plates.is_empty()) or (plates.size() == 1 and int(plates[0].d.stacks) == count),
			"Bone Plating consumes one visible plate per mitigated hit")
		if count > 0:
			await frames(16)
			await shot("bone-plating-%d" % count, "BONE PLATING  |  %d remaining plate(s)" % count)
	select_rune(8473)
	caster.take_damage(100.0, target, "true", {"attack": true})
	var before := int(caster.rune_state.state.plates)
	caster.take_damage(100.0, other_enemy(), "true", {"attack": true})
	check(int(caster.rune_state.state.plates) == before, "a different attacker does not consume the original attacker's plates")
	for marker in effects(8473, "plates"):
		marker._process(5.1)
	check(effects(8473, "plates").is_empty(), "Bone Plating's marker expires with the protection window")

	select_rune(8446)
	var tower: Tower = world.spawn("tower", {"team": 1, "pos": caster.global_position + Vector2(400, 0)})
	tower.base_stats.attack_damage = 0.0
	tower.base_stats.attack_range = 0.0
	tower.base_stats.max_hp = 20000.0
	tower.recompute_stats()
	caster.rune_state.periodic(world.time)
	var charge := effects(8446, "charge")
	check(charge.size() == 1 and int(charge[0].d.t) == tower.net_id, "Demolish begins its visible charge around the nearby tower")
	if charge.size() == 1:
		charge[0]._process(2.0)
	await shot("demolish-charge", "DEMOLISH  |  Tower charge progress")
	var now := world.time
	world.time += 4.01
	caster.rune_state.periodic(world.time)
	tower.take_damage(1.0, caster, "true", {"attack": true})
	var bursts := effects(8446)
	check(caster.rune_state.timers.has(8446) and effects(8446, "charge").is_empty()
		and bursts.size() == 1 and int(bursts[0].d.t) == tower.net_id,
		"Demolish's empowered attack replaces the charge with a burst on the tower, not a previous champion")
	await shot("demolish-proc", "DEMOLISH  |  Empowered hit on the correct tower")
	world.time = now
	select_rune(8446)
	caster.rune_state.periodic(world.time)
	caster.teleport(caster.global_position - Vector2(1000, 0))
	caster.rune_state.periodic(world.time)
	check(effects(8446, "charge").is_empty(), "leaving tower range cancels the Demolish marker")
	world.despawn(tower)
	caster.teleport(Vector2(1200, 900))
	await frames(60)

	for id in RuneFx.DURS:
		var data := {"id": id, "s": caster.net_id, "t": target.net_id, "tp": target.global_position,
			"pos": caster.global_position}
		if id == 8473:
			data.merge({"k": "plates", "t": caster.net_id, "stacks": 3, "dur": 5.0}, true)
		elif id == 8214:
			data.merge({"k": "out", "dur": 0.45}, true)
		Kits.play_fx(world, "rune", data)
		await frames(8)
		await shot("rune-%d" % id, RuneState._name(id).to_upper() + "  |  Dedicated rune renderer")
		for marker in world.fx_layer.get_children():
			if marker is RuneFx:
				marker.queue_free()
	check(Game.content_errors.is_empty(), "every dedicated rune renderer executes in the real game without content errors")


func other_enemy() -> Champion:
	return world.champions.get(9302)
