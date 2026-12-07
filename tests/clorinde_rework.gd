extends Node
## Clorinde's reworked kit: Q flashbang (smaller cone, shorter stun, no hitbox visual), W Surging Blade and its
## Nightvigil Shade, E's start and end lag, lunge distances, kept orders and buffered presses, R's speed, and
## that her effects, shots and sounds are tied to her sprite (sockets, blade trails, sound files).
##   godot --headless --path . res://tests/clorinde_rework.tscn

var failed := false
var world: World
var ch: Champion
var target: Dummy
var hits: Array = []
var center := Vector2(1440, 900)


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[clorinde_rework] " + message)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func near(a: float, b: float, tolerance := 0.5) -> bool:
	return absf(a - b) <= tolerance


func reset() -> void:
	ch.attack_target = null
	ch.move_goal = null
	ch.cancel_attack_windup(true)
	ch.recovery_lock = 0.0
	ch.casting = null
	ch.clear_windup()
	ch.forced = null
	ch._buffered = null
	ch.statuses.clear()
	for slot in ch.recasts.keys():
		ch._close_recast(slot)
	for slot in ch.cooldowns:
		ch.cooldowns[slot] = 0.0
	ch.base_stats.ability_power = 0.0
	ch.base_stats.attack_speed = 0.7
	ch.recompute_stats()
	ch.set_bond(0.0)
	ch.hp = ch.stats.max_hp
	ch.attack_cd = 0.0
	ch.teleport(center)
	place(target, Vector2(300, 0))
	await frames(2)


func place(u: Dummy, offset: Vector2) -> void:
	u.statuses.clear()
	u.teleport(center + offset)
	u.home = u.global_position
	u.total_taken = 0.0
	u.hp = u.stats.max_hp
	hits.clear()


func lunge_base() -> float:
	return 50.0 + maxf(0.45 * float(ch.stats.attack_damage), 0.7 * float(ch.stats.ability_power))


func _ready() -> void:
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "clorinde"}
	add_child(load("res://scenes/main.tscn").instantiate())
	await frames(36)
	world = Game.world
	ch = world.local_champion
	ch.rune_state = null
	ch.max_ranks()
	ch.recompute_stats()
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	target = world.spawn("dummy", {"pos": center + Vector2(300, 0), "hp": 1000000.0})
	target.damage_watchers["test"] = func(_u: Unit, _src, dealt: float, dtype: String, hit: Dictionary) -> void:
		hits.append({"t": world.time, "dealt": dealt, "type": dtype, "proc": bool(hit.get("proc", false)), "attack": bool(hit.get("attack", false)),
			"dir": float(hit.get("dir", 0.0))})
	await test_q()
	await test_w()
	await test_e()
	await test_lunge()
	await test_r()
	await test_anchors()
	await test_aim()
	test_sounds()
	check(Game.content_errors.is_empty(), "all content and expressions load: %s" % str(Game.content_errors))
	print("[clorinde_rework] ", "FAIL" if failed else "PASS")
	get_tree().quit(int(failed))


func test_q() -> void:
	await reset()
	var ad := float(ch.stats.attack_damage)
	var wide: Dummy = world.spawn("dummy", {"pos": center + Vector2.from_angle(deg_to_rad(33.0)) * 250.0, "hp": 1000000.0})
	var far: Dummy = world.spawn("dummy", {"pos": center + Vector2(400, 0), "hp": 1000000.0})
	check(ch.cast("q", center + Vector2(500, 0), 0), "Q casts")
	await frames(5)
	check(target.total_taken == 0.0 and not target.has_status("stun"), "Q has a wind-up before the flash")
	await frames(5)
	check(near(target.total_taken, 205.0 + 0.75 * ad), "Q deals 205 + 75%% AD at rank 5 (%.1f)" % target.total_taken)
	var stun := target.find_status("stun")
	check(not stun.is_empty() and float(stun.time) <= 0.35 and float(stun.time) > 0.25, "Q stuns for 0.35s")
	check(wide.total_taken == 0.0, "Q's cone is 60 degrees wide: 33 degrees off the aim is safe")
	check(far.total_taken == 0.0, "Q reaches 300: an enemy 400 away is safe")
	var blast := false
	var flash := false
	for n in world.fx_layer.get_children():
		blast = blast or (n is Fx and n.kind == "blast")
		flash = flash or (n is ClorindeFx and n.k == "flash")
	check(flash and not blast, "Q shows its flash and no hitbox")
	world.despawn(wide)
	world.despawn(far)


func test_w() -> void:
	await reset()
	var ad := float(ch.stats.attack_damage)
	var ap := float(ch.stats.ability_power)
	check(ch.cast("w", target.global_position, 0), "W casts")
	await frames(10)
	check(target.total_taken == 0.0, "W has a wind-up before the blade leaves")
	await frames(20)
	check(hits.size() == 1 and near(float(hits[0].dealt), 180.0 + 0.8 * ad + 0.3 * ap) and hits[0].type == "physical",
		"W's blade deals 180 + 80% AD + 30% AP, physical on an AD build")
	check(target.has_status("slow"), "W slows")
	check(not ch.find_status("nightvigil_shade").is_empty(), "a hit calls the Nightvigil Shade")
	hits.clear()
	ch.base_stats.attack_speed = 2.5
	ch.recompute_stats()
	ch.teleport(target.global_position - Vector2(150, 0))
	ch.attack_target = target
	await frames(150)
	ch.attack_target = null
	var shade := hits.filter(func(h): return h.proc)
	var swings := hits.filter(func(h): return h.attack)
	check(swings.size() >= 4 and shade.size() == 3, "the Shade joins exactly 3 attacks (%d of %d)" % [shade.size(), swings.size()])
	check(not shade.is_empty() and near(float(shade[0].dealt), 43.0 + 0.3 * ad + 0.15 * ap), "a Shade strike deals 43 + 30% AD + 15% AP")
	check(ch.find_status("nightvigil_shade").is_empty(), "the Shade leaves after its third strike")

	await reset()
	ch.base_stats.ability_power = 600.0
	ch.recompute_stats()
	ap = float(ch.stats.ability_power)
	ch.cast("w", target.global_position, 0)
	await frames(30)
	check(hits.size() == 1 and hits[0].type == "magic" and near(float(hits[0].dealt), 180.0 + 0.8 * ad + 0.3 * ap),
		"W turns magic once its AP part is the larger one")

	await reset()
	ch.cast("e", ch.global_position, 0)
	await frames(14)
	ch.cooldowns.w = 0.0
	ch.cast("w", target.global_position, 0)
	await frames(30)
	hits.clear()
	ch.attack_target = target
	await frames(60)
	ch.attack_target = null
	check(hits.filter(func(h): return h.proc).size() == 3, "the Shade joins pistol shots too")


func test_e() -> void:
	await reset()
	check(ch.cast("e", ch.global_position, 0), "E casts")
	await frames(8)
	check(ch.find_status("night_vigil").is_empty(), "Night Vigil waits for the pistol to be drawn")
	await frames(6)
	var vigil := ch.find_status("night_vigil")
	check(not vigil.is_empty() and float(vigil.time) > 7.8, "Night Vigil lasts 8s")
	ch.recompute_stats()
	check(near(float(ch.stats.attack_range), 450.0), "pistol shots reach 450")
	check(ch.active_ability("e").name == "Impale the Night", "E turns into the lunge")


func enter_vigil(bond: float) -> void:
	await reset()
	ch.cast("e", ch.global_position, 0)
	await frames(14)
	ch.cooldowns.e = 0.0
	ch.set_bond(bond)


func test_lunge() -> void:
	# No Bond: start lag, 220 units, end lag that keeps the attack order.
	await enter_vigil(0.0)
	place(target, Vector2(110, 0))
	var from := ch.global_position
	ch.attack_target = target
	await frames(1)
	check(ch.cast("e", from + Vector2(500, 0), 0), "the lunge casts")
	check(ch.anim_clip == "cast_e_recast", "a plain lunge plays the lunge clip")
	await frames(5)
	check(ch.global_position.distance_to(from) < 1.0, "the lunge has start lag")
	await frames(13)
	check(near(ch.global_position.distance_to(from), 220.0, 2.0), "without Bond the lunge travels 220 (%.0f)" % ch.global_position.distance_to(from))
	check(ch.has_status("busy"), "the lunge has end lag")
	check(ch.attack_target == target, "end lag keeps the attack order")
	check(hits.size() == 1 and near(float(hits[0].dealt), 0.5 * lunge_base()), "without Bond the lunge deals 50%")
	check(near(float(ch.cooldowns.e), 0.8 - 19.0 / 60.0, 0.05), "lunges are 0.8s apart")
	await frames(40)
	check(hits.filter(func(h): return h.attack).size() >= 1, "she goes back to shooting after the lunge")

	# Some Bond: 300 units, 70%, heals.
	await enter_vigil(0.5 * float(ch.stats.max_hp))
	place(target, Vector2(110, 0))
	ch.hp = 0.5 * float(ch.stats.max_hp)
	from = ch.global_position
	ch.cast("e", from + Vector2(500, 0), 0)
	await frames(28)
	check(near(ch.global_position.distance_to(from), 300.0, 2.0), "with Bond the lunge travels 300 (%.0f)" % ch.global_position.distance_to(from))
	check(hits.size() == 1 and near(float(hits[0].dealt), 0.7 * lunge_base()), "with Bond the lunge deals 70%")
	check(ch.bond == 0.0 and ch.hp > 0.54 * float(ch.stats.max_hp), "the lunge pays the Bond off and heals the rest")

	# Full Bond (Pact): its own clip, 340 units, three cuts, a press during it is buffered.
	await enter_vigil(float(ch.stats.max_hp))
	place(target, Vector2(110, 0))
	from = ch.global_position
	ch.cast("e", from + Vector2(500, 0), 0)
	check(ch.anim_clip == "cast_e_pact", "at full Bond the lunge plays the Pact clip")
	await frames(14)
	check(ch.forced != null and not ch.cast("q", ch.global_position + Vector2(-200, 0), 0), "Q can't be cast in mid-lunge")
	await frames(16)
	check(near(ch.global_position.distance_to(from), 340.0, 2.0), "at full Bond the lunge travels 340 (%.0f)" % ch.global_position.distance_to(from))
	await frames(18)
	var cuts := hits.filter(func(h): return not h.attack and near(float(h.dealt), 0.6 * lunge_base()))
	check(cuts.size() == 3 and near(float(cuts[0].dealt), 0.6 * lunge_base()), "Pact cuts three times for 60%% (%d)" % cuts.size())
	check(cuts.size() == 3 and near(float(cuts[2].t) - float(cuts[0].t), 0.24, 0.04), "the cuts are 0.12s apart")
	check(float(ch.cooldowns.q) > 0.0, "the Q pressed in mid-lunge was buffered and went off after the end lag")


func test_r() -> void:
	await reset()
	ch.attack_target = target
	await frames(1)
	var t0 := world.time
	check(ch.cast("r", target.global_position, target.net_id), "R casts")
	check(ch.attack_target == target, "R keeps the attack order")
	await frames(30)
	check(ch.has_status("busy") and ch.has_status("invulnerable"), "R still plays out after 0.5s")
	await frames(8)
	var shots := hits.filter(func(h): return not h.attack)
	check(shots.size() == 10, "R fires 10 shots (%d)" % shots.size())
	check(shots.size() == 10 and float(shots[9].t) - t0 <= 0.56, "all 10 shots land within 0.55s (%.2f)" % (float(shots[-1].t) - t0 if not shots.is_empty() else -1.0))
	check(not ch.has_status("busy") and not ch.has_status("invulnerable"), "R is over after 0.6s")


func in_front(point: Vector2, dir: Vector2) -> bool:
	var off := point - ch.global_position
	return point.is_finite() and off.dot(dir) > 20.0 and off.length() < 140.0


func projectile_of(slot: String) -> Projectile:
	for e in world.entities.values():
		if e is Projectile and e.mode == "ability" and e.ctx.get("src_slot") == slot:
			return e
	return null


## Effects and shots start on her weapons (her sprite's sockets), not at a fixed spot near her body.
func test_anchors() -> void:
	await reset()
	var info: Dictionary = ch.sprite_info
	for socket in ["muzzle", "sword_tip", "sword_base"]:
		check(info.socket_index.has(socket), "her sprite has a %s socket" % socket)
	for clip in ["attack", "cast_w", "cast_e_recast", "cast_e_pact"]:
		check(info.clips.has(clip) and not info.clips[clip][0].trail.is_empty() and not info.clips[clip][0].blade.is_empty(),
			"%s draws its sword trail from the blade's path" % clip)
	check(ch.hooks.has("trail_color") and ch.hooks.trail_color.call(ch, "cast_e_pact@vigil").r > ch.hooks.trail_color.call(ch, "cast_w").r - 0.2
		and ch.hooks.trail_color.call(ch, "cast_e_pact").b < ch.hooks.trail_color.call(ch, "cast_w").b, "the Pact lunge's trail is crimson")

	# Q: the flash is drawn at the pistol's muzzle in the hit frame.
	var dir := Vector2.RIGHT
	ch.cast("q", center + dir * 300.0, 0)
	await frames(10)
	var flash: ClorindeFx = null
	for n in world.fx_layer.get_children():
		if n is ClorindeFx and n.k == "flash":
			flash = n
	check(flash != null and flash.d.get("m") is Vector2 and in_front(flash.d.m, dir), "Q's flash sits on the muzzle")
	check(flash != null and flash.d.get("m") is Vector2 and flash.d.m.is_equal_approx(ch.action_point("muzzle")), "the muzzle is the cast clip's hit frame")

	# W: the crescent is released in front of her, and the release effect knows the blade.
	await reset()
	dir = Vector2.DOWN
	place(target, dir * 500.0)
	ch.cast("w", center + dir * 500.0, 0)
	var wave: Projectile = null
	for i in 20:
		await frames(1)
		wave = projectile_of("w")
		if wave != null:
			break
	var ahead := (wave.global_position - ch.global_position).dot(dir) if wave != null else -1.0
	check(wave != null and ahead >= 46.0 and ahead <= 46.0 + 1750.0 * 3.0 / 60.0, "W's crescent starts 46 ahead of her (%.0f)" % ahead)
	var release: ClorindeFx = null
	for n in world.fx_layer.get_children():
		if n is ClorindeFx and n.k == "release":
			release = n
	check(release != null and release.d.get("b") is Vector2 and release.d.get("h") is Vector2, "W's release effect is given the blade")

	# Pistol shots and R's shots leave from the muzzle.
	await reset()
	dir = Vector2.RIGHT
	ch.cast("e", ch.global_position, 0)
	await frames(14)
	ch.attack_target = target
	var shot: Projectile = null
	for i in 40:
		await frames(1)
		for e in world.entities.values():
			if e is Projectile and e.mode == "attack" and e.source == ch:
				shot = e
		if shot != null:
			break
	ch.attack_target = null
	check(shot != null and in_front(ch.action_point("muzzle"), dir) and ch.muzzle().is_equal_approx(ch.action_point("muzzle")),
		"a pistol shot leaves from the muzzle of the shot's pose")
	await reset()
	ch.cast("r", target.global_position, target.net_id)
	var bolt := projectile_of("r")
	check(bolt != null and bolt.global_position.is_equal_approx(ch.action_point("muzzle")) and bolt.global_position.distance_to(ch.global_position) > 25.0,
		"R's shots leave from the muzzle too")
	await frames(40)


## The lunge is one stroke at any angle: her sprite is drawn in 8 directions, so it is turned until the blade lies
## on the dash's line, and the streak behind her hand runs along that same line.
func test_aim() -> void:
	var clip: Dictionary = ch.sprite_info.clips["cast_e_recast"][0]
	check(ch.aims(clip) and ch.aims(ch.sprite_info.clips["cast_e_pact"][0]), "both lunge clips aim along the blade")
	check(not ch.aims(ch.sprite_info.clips["cast_w"][0]) and not ch.aims(ch.sprite_info.clips["attack"][0]), "standing poses are not turned")
	var worst_data := 0.0
	var worst_drawn := 0.0
	var worst_fx := 0.0
	var worst_turn := 0.0
	var unturned := 0.0
	var seen := 0
	for deg in [0, 20, 45, 62, 90, 118, 160, 200, 250, 290, 337]:
		await enter_vigil(0.0)
		place(target, Vector2(0, -700))
		var dir := Vector2.from_angle(deg_to_rad(float(deg)))
		ch.cast("e", ch.global_position + dir * 500.0, 0)
		await frames(12)        # in mid-flight
		var row := ch.aim_row(clip, dir.angle())
		worst_turn = maxf(worst_turn, absf(rad_to_deg(ch.aim_turn(clip, row, dir.angle()))))
		unturned = maxf(unturned, absf(rad_to_deg(angle_difference(float(clip.aim_rows[ch.sprite_row(dir.angle())]), dir.angle()))))
		var blade := ch.action_point("sword_tip") - ch.action_point("sword_base")
		worst_data = maxf(worst_data, absf(rad_to_deg(angle_difference(blade.angle(), dir.angle()))))
		if ch.forced != null and is_same(ch.shown_clip, clip):
			seen += 1
			var drawn := ch.socket("sword_tip") - ch.socket("sword_base")
			worst_drawn = maxf(worst_drawn, absf(rad_to_deg(angle_difference(drawn.angle(), dir.angle()))))
			check(near(ch.sprite.rotation, ch.aim_turn(clip, row, dir.angle()), 0.001), "the sprite itself is turned (%d degrees)" % deg)
			for n in world.fx_layer.get_children():
				if n is ClorindeFx and n.k == "lunge" and n.run > 4.0:
					worst_fx = maxf(worst_fx, absf(rad_to_deg(angle_difference(n.blade.angle(), dir.angle()))))
					check(n.head.distance_to(ch.socket("sword_base")) < 40.0, "the streak ends in her hand (%d degrees)" % deg)
		await frames(40)
		check(ch.sprite.rotation == 0.0, "she stands upright again after the lunge (%d degrees)" % deg)
	check(seen >= 9, "the lunge is on screen in mid-flight (%d of 11)" % seen)
	# A victim she only grazes is still cut along the dash, not sideways away from her.
	for side in [-70.0, 70.0]:
		await enter_vigil(0.0)
		var dir := Vector2.from_angle(deg_to_rad(62.0))
		place(target, dir * 120.0 + dir.orthogonal() * side)
		ch.cast("e", ch.global_position + dir * 500.0, 0)
		await frames(24)
		check(hits.size() == 1 and absf(angle_difference(float(hits[0].dir), dir.angle())) < 0.01,
			"a grazing lunge hit is drawn along the dash (%s)" % ("%.0f degrees off" % rad_to_deg(angle_difference(float(hits[0].dir), dir.angle())) if hits.size() == 1 else "no hit"))
		await frames(30)
	await reset()
	var aim := Vector2.from_angle(deg_to_rad(200.0))
	place(target, aim * 300.0 + aim.orthogonal() * 60.0)
	ch.cast("w", ch.global_position + aim * 500.0, 0)
	await frames(40)
	var wave_hits := hits.filter(func(h): return not h.attack)
	check(wave_hits.size() == 1 and absf(angle_difference(float(wave_hits[0].dir), aim.angle())) < 0.01, "a grazing Surging Blade hit is drawn along its flight")
	check(worst_data < 0.5, "the blade lies on the dash's line at any angle (off by %.2f degrees)" % worst_data)
	check(worst_drawn < 0.5 and worst_fx < 0.5, "... as drawn, with its streak (off by %.2f and %.2f degrees)" % [worst_drawn, worst_fx])
	check(unturned > 25.0 and worst_turn < 30.0, "it would be off by up to %.0f degrees unturned; no pose turns more than 30 (%.0f)" % [unturned, worst_turn])


## Every sound her abilities play is a file in her folder that loads, and none of her files is unused.
func test_sounds() -> void:
	var def: Dictionary = Game.characters.clorinde
	var used := {}
	_sounds_in(def.abilities, used)
	_sounds_in(def.passive.triggers, used)
	check(used.size() >= 14, "her abilities play their own sounds (%d files)" % used.size())
	for file in used:
		var stream = world._load_sound("clorinde", file)
		check(stream is AudioStream and stream.get_length() > 0.05, "%s loads" % file)
	for file in def.pack.files:
		if str(file).begins_with("sfx/"):
			check(used.has(file), "%s is played by something" % file)


func _sounds_in(v, used: Dictionary) -> void:
	if v is Dictionary:
		if str(v.get("type", "")) == "sound":
			used[str(v.get("file", ""))] = true
		for k in v:
			_sounds_in(v[k], used)
	elif v is Array:
		for x in v:
			_sounds_in(x, used)
