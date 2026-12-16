extends Node
## Prints how Merulina handles with the "board" numbers in characters/yareli/character.json: a report for tuning
## them, not a test - tests/yareli.tscn holds the limits.
##   godot --headless --path . res://tests/yareli_handling.tscn [-- --only=launch,stop,turns,near,hops,drag,zigzag]
##   godot --headless --path . res://tests/yareli_handling.tscn -- --map=rift      routes through terrain
## On foot = someone walking at her top speed, who starts, turns and stops at once.

var world: World
var y: Champion
var st: Dictionary
var top := 550.0
var only: Array = []
var map_id := "arena"


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func secs(t: float) -> void:
	await frames(ceili(t * 60.0))


func wants(group: String) -> bool:
	return only.is_empty() or group in only


func _ready() -> void:
	var rate := 4
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_id = arg.get_slice("=", 1)
		elif arg.begins_with("--only="):
			only = Array(arg.get_slice("=", 1).split(","))
		elif arg.begins_with("--rate="):
			rate = int(arg.get_slice("=", 1))
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline = {"auto": "practice", "map": map_id, "char": "yareli", "compact": "0", "fog": "0"}
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null:
		return
	y = world.local_champion
	Engine.physics_ticks_per_second = 60 * rate
	Engine.time_scale = float(rate)
	y.rune_state = null
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	y.base_stats.hp_regen = 0.0
	y.base_stats.max_mana = 5000.0
	y.level = 18
	for slot in ["q", "w", "e", "r"]:
		y.ranks[slot] = 1
	y.skill_points = 0
	y.recompute_stats()
	y.mana = y.stats.max_mana
	st = YareliKit._state(y)
	y.cast("w", y.global_position, 0)
	await frames(24)
	st.mounted_at = -100.0
	top = y.stats.move_speed
	print("[handling] map %s, mounted %s, top speed %.1f" % [map_id, st.mounted, top])
	if map_id == "arena":
		if wants("launch"):
			await report_launch()
		if wants("stop"):
			await report_stop()
		if wants("turns"):
			await report_turns()
		if wants("near"):
			await report_near()
		if wants("hops"):
			await report_hops()
		if wants("drag"):
			await report_drag()
		if wants("zigzag"):
			await report_zigzag()
	else:
		if wants("route"):
			await report_routes()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	world.shutdown()
	await frames(2)
	get_tree().quit(0)


func place(at: Vector2) -> void:
	y.move_goal = null
	y.amove = null
	y.attack_target = null
	y.move_dir = Vector2.ZERO
	y.pending_cast = null
	y.path = PackedVector2Array()
	y.forced = null
	y.statuses = y.statuses.filter(func(s): return str(s.get("type", "")) == "buff")
	y.teleport(at)
	y.velocity = Vector2.ZERO
	st.vel = Vector2.ZERO
	st.strafe = false
	y.face_angle = 0.0
	await frames(2)


## Top speed heading east through about `at`; returns where she is.
func cruise(at: Vector2) -> Vector2:
	await place(at - Vector2(top, 0.0))
	y.command("move", [Vector2(world.map.size.x - 40.0, at.y)])
	await secs(1.25)
	return y.global_position


func report_launch() -> void:
	await place(Vector2(700, 900))
	y.command("move", [Vector2(2700, 900)])
	var prev := y.global_position
	var marks := {}
	var t50 := -1.0
	var t90 := -1.0
	var t97 := -1.0
	for i in 72:
		await frames(1)
		var s := y.global_position.distance_to(prev) * 60.0
		prev = y.global_position
		var t := (i + 1) / 60.0
		if t50 < 0.0 and s >= top * 0.5:
			t50 = t
		if t90 < 0.0 and s >= top * 0.9:
			t90 = t
		if t97 < 0.0 and s >= top * 0.97:
			t97 = t
		if (i + 1) in [6, 12, 18, 30, 45, 60]:
			marks["%.2f" % t] = "%.0f (foot %.0f)" % [y.global_position.x - 700.0, top * t]
	print("[handling] launch: 50%% at %.2f s, 90%% at %.2f s, 97%% at %.2f s; distance by time %s" % [t50, t90, t97, str(marks)])


func report_stop() -> void:
	var at: Vector2 = await cruise(Vector2(1100, 900))
	y.command("stop", [])
	var prev := y.global_position
	var n := 0
	for i in 60:
		await frames(1)
		n += 1
		if y.global_position.distance_to(prev) * 60.0 < 3.0:
			break
		prev = y.global_position
	print("[handling] stop: %.2f s, %.0f units" % [n / 60.0, y.global_position.distance_to(at)])


func report_turns() -> void:
	print("[handling] turns at top speed (steered): angle | lowest speed | back on course | carried on | swing off the line | lost in 1.2 s")
	for angle: float in [15.0, 30.0, 45.0, 60.0, 90.0, 120.0, 150.0, 180.0]:
		var at: Vector2 = await cruise(Vector2(1640, 900))
		var aim := Vector2.from_angle(deg_to_rad(-angle))
		var side := aim.orthogonal()
		y.command("steer", [aim])
		var prev := y.global_position
		var low := top
		var settle := -1.0
		var carry := 0.0
		var swing := 0.0
		var proj := 0.0
		for i in 80:
			await frames(1)
			var p := y.global_position
			var v := (p - prev) * 60.0
			prev = p
			var s := v.length()
			if i < 72:
				low = minf(low, s)
				carry = maxf(carry, (p - at).dot(Vector2.RIGHT))
				swing = maxf(swing, absf((p - at).dot(side)))
			if settle < 0.0 and s >= top * 0.95 and absf(v.angle_to(aim)) < deg_to_rad(4.0):
				settle = (i + 1) / 60.0
			if i == 71:
				proj = (p - at).dot(aim)
		print("[handling]   %5.0f | %5.0f | %5.2f s | %5.0f | %5.0f | %5.0f" % [angle, low, settle, carry, swing, top * 1.2 - proj])


func report_near() -> void:
	print("[handling] near goals at top speed: distance, angle | time (on foot) | path length | turned | miss")
	for dist: float in [60.0, 120.0, 200.0, 320.0]:
		for angle: float in [0.0, 45.0, 90.0, 135.0, 180.0]:
			var at: Vector2 = await cruise(Vector2(1640, 900))
			var goal := at + Vector2.from_angle(deg_to_rad(-angle)) * dist
			y.command("move", [goal])
			var prev := y.global_position
			var n := 0
			var length := 0.0
			var turned := 0.0
			var last := Vector2.RIGHT
			while n < 300:
				await frames(1)
				n += 1
				var d := y.global_position - prev
				prev = y.global_position
				length += d.length()
				if d.length() > 0.3:
					turned += absf(last.angle_to(d))
					last = d
				if y.move_goal == null and (st.vel as Vector2).length() < 5.0:
					break
			print("[handling]   %4.0f %4.0f | %5.2f s (%4.2f) | %5.0f | %5.0f deg | %4.1f" % [dist, angle, n / 60.0, dist / top, length, rad_to_deg(turned), y.global_position.distance_to(goal)])


func report_hops() -> void:
	print("[handling] hops from rest: distance | time (on foot)")
	for dist: float in [40.0, 80.0, 120.0, 200.0, 400.0]:
		await place(Vector2(1000, 900))
		var goal := Vector2(1000 + dist, 900)
		y.command("move", [goal])
		var n := 0
		while n < 300:
			await frames(1)
			n += 1
			if y.move_goal == null and (st.vel as Vector2).length() < 5.0:
				break
		var reach := -1.0
		print("[handling]   %4.0f | %5.2f s (%4.2f)  miss %.1f" % [dist, n / 60.0, dist / top, y.global_position.distance_to(goal)])
	# A sidestep: from rest, how far is she after 0.25 / 0.4 s?
	await place(Vector2(1000, 900))
	y.command("move", [Vector2(1000, 300)])
	await frames(15)
	var a := y.global_position.distance_to(Vector2(1000, 900))
	await frames(9)
	print("[handling]   sidestep from rest: %.0f units after 0.25 s, %.0f after 0.4 s (on foot %.0f / %.0f)" % [a, y.global_position.distance_to(Vector2(1000, 900)), top * 0.25, top * 0.4])
	# A sidestep at speed: gliding east, ordered straight up; how far off her old line after 0.25 / 0.4 s?
	var at: Vector2 = await cruise(Vector2(1100, 900))
	y.command("move", [at + Vector2(0, -600)])
	await frames(15)
	a = absf(y.global_position.y - at.y)
	await frames(9)
	print("[handling]   sidestep at speed: %.0f units off her line after 0.25 s, %.0f after 0.4 s (on foot %.0f / %.0f)" % [a, absf(y.global_position.y - at.y), top * 0.25, top * 0.4])


func report_drag() -> void:
	# The cursor circles the middle of the map at her top speed; she is sent to it ten times a second.
	var c := Vector2(1440, 900)
	var r := 330.0
	await place(c + Vector2(r, 0))
	var travelled := 0.0
	var prev := y.global_position
	var worst := 0.0
	for i in 360:
		var t := i / 60.0
		var cursor := c + Vector2.from_angle(t * top / r) * r
		if i % 6 == 0:
			y.command("move", [cursor])
		await frames(1)
		travelled += y.global_position.distance_to(prev)
		prev = y.global_position
		if i > 120:
			worst = maxf(worst, y.global_position.distance_to(cursor))
	print("[handling] drag in a circle (r %.0f): average speed %.0f, furthest behind the cursor %.0f" % [r, travelled / 6.0, worst])


func report_zigzag() -> void:
	for period: float in [0.25, 0.4, 0.7]:
		var at: Vector2 = await cruise(Vector2(800, 900))
		var travelled := 0.0
		var prev := y.global_position
		var zig := 1.0
		var n := int(3.6 * 60.0)
		for i in n:
			if i % int(period * 60.0) == 0:
				zig = -zig
				y.command("move", [y.global_position + Vector2.from_angle(deg_to_rad(60.0 * zig)) * 600.0])
			await frames(1)
			travelled += y.global_position.distance_to(prev)
			prev = y.global_position
		print("[handling] zigzag +-60 every %.2f s: average speed %.0f, progress %.0f (on foot %.0f)" % [period, travelled / 3.6, y.global_position.x - at.x, top * 0.5 * 3.6])


func report_routes() -> void:
	var m: GameMap = world.map
	var home := m.spawn_point(y.team)
	var spots: Array = []
	for raw in [[2600, 11900], [4300, 10600], [3300, 9300], [5600, 9700], [6300, 11300], [7700, 11900], [5000, 12500], [2300, 8200], [3500, 7400], [6900, 10100]]:
		spots.append(m.nearest_open(Vector2(raw[0], raw[1])))
	print("[handling] routes: from -> to | corners | path length | on foot | on the board | wall contact | slowest")
	var from: Vector2 = m.nearest_open(home + Vector2(900, -900))
	for to: Vector2 in spots:
		var path := m.find_path(from, to)
		var length := 0.0
		var cur := from
		for p in path:
			length += cur.distance_to(p)
			cur = p
		# On foot, at the same speed.
		var foot := length / top
		await place(from)
		y.command("move", [to])
		var n := 0
		var contact := 0
		var low := top
		var prev := y.global_position
		while n < 3600:
			await frames(1)
			n += 1
			if y.get_slide_collision_count() > 0:
				contact += 1
			var s := y.global_position.distance_to(prev) * 60.0
			prev = y.global_position
			if n > 60 and y.global_position.distance_to(to) > 120.0:
				low = minf(low, s)
			if y.move_goal == null and (st.vel as Vector2).length() < 5.0:
				break
		print("[handling]   (%.0f, %.0f) -> (%.0f, %.0f) | %2d | %5.0f | %5.2f s | %5.2f s (%+.0f%%) | %3d ticks | %3.0f   miss %.0f" % [from.x, from.y, to.x, to.y, path.size(), length, foot, n / 60.0, (n / 60.0 / foot - 1.0) * 100.0, contact, low, y.global_position.distance_to(to)])
		from = to
