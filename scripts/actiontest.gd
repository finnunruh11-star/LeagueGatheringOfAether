extends Node
## Action controls test (Settings > Controls > Action, Genshin-style): auto-targeting, hold to
## attack and kite, auto-aimed skills, Flash where you walk, aiming yourself with right mouse.
## Feeds fake key/mouse events through Godot's input pipeline. Run with:
##   godot --headless --path . -- --auto=practice --map=arena --char=gizmo --action --fog=0 --bots_red=1 --actiontest
## or as a network client of an arena host (--auto=join --action --actiontest) for the client part.

const ActionAim := preload("res://scripts/action_aim.gd")

var world: World
var c: Champion
var fails := 0


func _ready() -> void:
	get_tree().create_timer(120.0, true, false, true).timeout.connect(func():
		print("[actiontest] TIMEOUT")
		get_tree().quit(1))
	await get_tree().create_timer(0.5).timeout
	world = Game.world
	while world == null or world.local_champion == null or not world.started:
		await get_tree().create_timer(0.1).timeout
		world = Game.world
	await get_tree().create_timer(0.5).timeout
	c = world.local_champion
	Game.prefs.move_mode = "action"
	var keys := Controls.defaults("action")
	for k in keys:
		Controls.bind(k, keys[k])
	print("[actiontest] running as %s with %s" % ["host" if world.is_server else "client", c.char_id])
	_check("Action keys: skills E R F, ultimate Q, summoners Shift / Space", Controls.label("ability_q") == "E" and Controls.label("ability_w") == "R"
		and Controls.label("ability_e") == "F" and Controls.label("ability_r") == "Q" and Controls.label("summoner_1") == "Shift" and Controls.label("summoner_2") == "Space")
	_check("no attack-move or camera lock keys", Controls.code_of("attack_move") == "" and Controls.code_of("camera_lock") == "")
	world.cam_locked = false
	await _frames(2)
	_check("the camera stays on your champion", world.cam_locked)
	if world.is_server:
		await _host_checks()
	else:
		await _client_checks()
	print("[actiontest] done, %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _host_checks() -> void:
	# A clean spot: no training dummies, the enemy bot switched off and parked far away.
	_clear()
	var bot: Champion = null
	for ch in world.champions.values():
		if ch != c:
			bot = ch
	if bot != null:
		bot.is_bot = false
		_park(bot, Vector2(2300, 900))
	c.teleport(Vector2(700, 900))
	world.send_command("cheat", ["ranks"])
	await _frames(3)
	var p := c.global_position

	# Genshin's targeting score: distance counts 70%, where you look 30%; pointing at a unit picks it.
	var near := _dummy(p + Vector2(250, 0))
	var far := _dummy(p + Vector2(520, 0))
	var left := _dummy(p + Vector2(-300, 0))
	world.test_aim = p + Vector2(700, 40)
	await _frames(2)
	_check("looking right marks the closest enemy on the right", world.soft_target == near)
	world.test_aim = p + Vector2(-700, -40)
	await _frames(2)
	_check("looking left marks the enemy on the left", world.soft_target == left)
	world.test_aim = far.global_position
	await _frames(2)
	_check("pointing right at an enemy marks it", world.soft_target == far)
	world.despawn(near)
	world.despawn(far)
	var right := _dummy(p + Vector2(300, 0))
	world.test_aim = p + Vector2(0, -600)
	world._sticky = right
	world._sticky_t = World._now()
	await _frames(2)
	var sticky_right := world.soft_target == right
	world._sticky = left
	world._sticky_t = World._now()
	await _frames(2)
	_check("between equal enemies the one you fight keeps priority (x1.2)", sticky_right and world.soft_target == left)
	world._sticky = null
	world.despawn(left)
	world.despawn(right)
	var view := world.view_rect()
	var beside := _dummy(Vector2(view.end.x + 80.0, p.y))
	await _frames(2)
	var o := {"zone": 1400.0, "look": Vector2.RIGHT, "view": view}
	_check("enemies off screen are never auto-targeted", not view.has_point(beside.global_position)
		and ActionAim.pick_enemy(c, o) == null and ActionAim.pick_enemy(c, {"zone": 1400.0}) == beside)
	world.despawn(beside)
	if bot != null:
		_park(bot, p + Vector2(380, 0))
		var minion_like := _dummy(p + Vector2(250, 20))
		world.test_aim = p + Vector2(700, 0)
		await _frames(2)
		_check("an enemy champion outranks a closer non-champion", world.soft_target == bot)
		world.despawn(minion_like)
		_park(bot, Vector2(2300, 900))

	# Left mouse: attack the marked enemy - held keeps attacking, a tap makes one attack.
	var foe := _dummy(p + Vector2(260, 0))
	world.test_aim = p + Vector2(700, 0)
	await _frames(2)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	_check("left mouse attacks the marked enemy without clicking on it", c.attack_target == foe and c.hold_attack)
	await _wait(2.6)
	var swings := c._hold_swings
	_check("holding keeps attacking (%d attacks in 2.6 s)" % swings, swings >= 2)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _frames(2)
	swings = c._hold_swings
	await _wait(1.5)
	_check("letting go stops attacking", c._hold_swings <= swings + 1 and c.attack_target == null)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _frames(1)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(2.5)
	_check("a tap makes exactly one attack (%d)" % c._hold_swings, c._hold_swings == 1 and c.attack_target == null)
	var next := _dummy(p + Vector2(-260, 0))
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _wait(0.4)
	var first = c.attack_target
	world.despawn(first)
	await _wait(0.5)
	_check("holding moves on to the next enemy when the target is gone", first == foe and c.attack_target == next)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(1.2)

	# Kiting: hold S and left mouse - attack whenever ready and in reach, keep walking otherwise.
	_clear()
	c.teleport(Vector2(600, 700))
	await _frames(2)
	var start := c.global_position
	var kite := _dummy(start + Vector2(200, 0))
	world.test_aim = kite.global_position
	await _wait(1.2)
	_key(KEY_S, true)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _wait(2.4)
	swings = c._hold_swings
	var walked := c.global_position.y - start.y
	_key(KEY_S, false)
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check("walking with left mouse held attacks on the way (%d attacks, walked %d)" % [swings, int(walked)], swings >= 2 and walked > 250.0)
	await _wait(1.2)

	# A long hold that never reached its target is no tap: letting go stops right away.
	_clear()
	c.teleport(Vector2(1000, 900))
	await _frames(2)
	var away := _dummy(c.global_position + Vector2(c.stats.attack_range + c.radius + 26.0 + 100.0, 0))
	world.test_aim = away.global_position
	await _frames(2)
	_key(KEY_A, true)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _wait(0.7)
	var held_on = c.attack_target
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _frames(3)
	_key(KEY_A, false)
	_check("letting go after a long hold that never got in reach stops at once", held_on == away and c._hold_swings == 0
		and not c.attack_once and c.attack_target == null)

	# Skills go to the marked enemy (leading it); with right mouse held they go where you point.
	_clear()
	c.teleport(Vector2(700, 900))
	world.send_command("cheat", ["cd"])
	await _frames(2)
	p = c.global_position
	var target := _dummy(p + Vector2(0, -350))
	world.test_aim = p + Vector2(500, 120)
	await _frames(2)
	var before := _projectiles("q")
	_key(KEY_E, true)
	_key(KEY_E, false)
	await _wait(0.45)
	var bolt := _newest(_projectiles("q"), before)
	_check("E casts the first skill at the marked enemy, not at the mouse", bolt != null and bolt.dir.dot(Vector2.UP) > 0.95)
	world.send_command("cheat", ["cd"])
	await _wait(0.3)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _frames(2)
	before = _projectiles("q")
	_key(KEY_E, true)
	_key(KEY_E, false)
	await _wait(0.45)
	var aimed := _newest(_projectiles("q"), before)
	_check("holding right mouse aims it yourself", world.aiming and aimed != null and aimed.dir.dot((world.test_aim - p).normalized()) > 0.95)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _frames(2)
	_check("letting go of right mouse ends aiming", not world.aiming)
	var runner := _dummy(p + Vector2(-400, -200))
	runner.velocity = Vector2(0, 300)
	var ab: Dictionary = c.active_ability("q")
	var lead := ActionAim.lead(c, runner, BotKit.analyze(ab), ab)
	_check("skillshots lead a moving target", lead.y > runner.global_position.y + 40.0)
	world.despawn(runner)
	world.despawn(target)

	# Summoner spells: Flash blinks where you walk; Ignite needs an enemy champion.
	var fl := c.summoners.find("flash")
	if fl >= 0:
		world.test_aim = p + Vector2(500, 0)
		var at := c.global_position
		_key(KEY_W, true)
		await _frames(3)
		_press(Controls.code_of("summoner_%d" % (fl + 1)))
		await _wait(0.15)
		_key(KEY_W, false)
		var moved := c.global_position - at
		_check("Flash blinks where you walk, not toward the mouse (moved %s)" % str(moved.round()), moved.y < -330.0 and absf(moved.x) < 60.0)
	var ig := c.summoners.find("ignite")
	if ig >= 0 and bot != null:
		var dummy := _dummy(c.global_position + Vector2(200, 0))
		await _frames(2)
		var ult := {"slot": "r", "targeting": "unit", "range": 600.0, "effects": [{"type": "damage", "amount": 100}]}
		var ult_opts := {"slot": "r", "view": world.view_rect()}
		var alone := ActionAim.aim_ability(c, ult, ult_opts)
		_press(Controls.code_of("summoner_%d" % (ig + 1)))
		await _frames(3)
		_check("Ignite with no enemy champion around isn't wasted", c.sum_cd[ig] <= 0.0 and world.hud.notice_label.text.begins_with("No target"))
		_park(bot, c.global_position + Vector2(-660, 0))
		await _frames(2)
		var ig_ab: Dictionary = c.summoner_ability(ig)
		var walk_opts := {"slot": "s%d" % ig, "view": world.view_rect(), "steer": Vector2.DOWN}
		var still_opts := {"slot": "s%d" % ig, "view": world.view_rect()}
		_check("while walking, targeted spells only pick targets already in range", ActionAim.aim_ability(c, ig_ab, walk_opts).has("fail")
			and int(ActionAim.aim_ability(c, ig_ab, still_opts).get("tid", 0)) == bot.net_id)
		_park(bot, c.global_position + Vector2(-300, 0))
		await _frames(2)
		_check("a targeted ultimate skips minions and goes to the enemy champion", alone.has("fail")
			and int(ActionAim.aim_ability(c, ult, ult_opts).get("tid", 0)) == bot.net_id)
		_press(Controls.code_of("summoner_%d" % (ig + 1)))
		await _frames(3)
		_check("Ignite goes to the enemy champion", c.sum_cd[ig] > 0.0 and bot.has_status("dot"))
		world.despawn(dummy)
	var spot := c.global_position + Vector2(0, 300)
	var by_ward := _dummy(c.global_position + Vector2(250, 0))
	await _frames(2)
	var ward_aim = ActionAim.aim_ability(c, Game.items.control_ward.active, {"slot": "i0", "cursor": spot, "view": world.view_rect()}).get("aim")
	_check("a Control Ward goes where you point, not under an enemy", ward_aim is Vector2 and ward_aim.distance_to(spot) < 1.0)
	world.despawn(by_ward)

	# Settings: the Action controls explain themselves and grey out what they don't use.
	world.hud.open_settings()
	await _frames(2)
	var menu: SettingsMenu = world.hud.settings_menu
	_check("Settings explains the Action controls", menu._mode_hint.visible and menu._controls.amove_target.disabled)
	Game.prefs.move_mode = "wasd"
	menu._on_move_mode("wasd")
	_check("switching to WASD brings back its keys", Controls.label("ability_w") == "E" and Controls.label("attack_move") == "X"
		and not menu._mode_hint.visible and not menu._controls.amove_target.disabled)
	Game.prefs.move_mode = "action"
	menu._on_move_mode("action")
	_check("and back to Action", Controls.label("ability_q") == "E" and menu._mode_hint.visible)
	menu._close()
	await _frames(2)


## As a network client: walk to the nearest training dummy with the keys, hold left mouse, let go.
func _client_checks() -> void:
	var d := _nearest_dummy()
	if d == null:
		_check("client: the arena has training dummies", false)
		return
	var key := KEY_D if d.global_position.x > c.global_position.x else KEY_A
	_key(key, true)
	var t := 0.0
	while _nearest_dummy().global_position.distance_to(c.global_position) > 420.0 and t < 8.0:
		await _wait(0.1)
		t += 0.1
	_key(key, false)
	await _wait(0.4)
	d = _nearest_dummy()
	world.test_aim = d.global_position
	await _frames(2)
	_check("client: the nearest dummy is marked", world.soft_target == d)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _wait(2.0)
	_check("client: holding left mouse attacks it through the host", c.target_id == d.net_id and d.dps > 0.0)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(1.5)
	_check("client: letting go stops attacking", c.target_id == 0)


func _nearest_dummy() -> Unit:
	var best: Unit = null
	for u in world.units:
		if u is Dummy and (best == null or u.global_position.distance_to(c.global_position) < best.global_position.distance_to(c.global_position)):
			best = u
	return best


func _dummy(at: Vector2) -> Unit:
	return world.spawn("dummy", {"pos": at, "hp": 100000.0})


func _park(u: Unit, at: Vector2) -> void:
	u.teleport(at)
	u.move_goal = null
	u.attack_target = null
	u.path = PackedVector2Array()


func _clear() -> void:
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	world.send_command("stop")


func _projectiles(slot: String) -> Array:
	var out := []
	for e in world.entities.values():
		if e is Projectile and e.ctx.get("src_slot") == slot and e.ctx.get("caster") == c:
			out.append(e)
	return out


func _newest(now: Array, before: Array) -> Projectile:
	for e in now:
		if not before.has(e):
			return e
	return null


func _press(code: String) -> void:
	var k := int(code.substr(4)) as Key
	_key(k, true)
	_key(k, false)


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _mouse(button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = get_viewport().get_visible_rect().size * 0.5
	e.global_position = e.position
	Input.parse_input_event(e)


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, ok: bool) -> void:
	print("[actiontest] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
