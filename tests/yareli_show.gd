extends Node
## Stages Yareli's abilities one after the other and saves screenshots of them, to look at her art and effects in
## the running game. Needs a window (the headless build draws nothing):
##   godot --path . --windowed --resolution 1280x720 --position 3000,120 res://tests/yareli_show.tscn -- --shot=C:/some/folder
## `--show=ride,snare` picks stages (foot, mount, ride, aims, shots, overdrive, snare, guardian, riptide, board,
## death).
## Every moment is saved twice: NN_label.png (the whole window, interface included) and NN_label_zoom.png (the
## 480 x 480 pixels around her, doubled). It checks nothing: tests/yareli.tscn does that.

const CENTER := Vector2(1440, 900)
const STAGES := ["foot", "mount", "ride", "aims", "shots", "overdrive", "snare", "guardian", "riptide", "board", "death"]

var world: World
var y: Champion
var st: Dictionary
var out_dir := ""
var count := 0
var made: Array = []


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			out_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--show="):
			only = Array(arg.get_slice("=", 1).split(","))
	if out_dir == "" or DisplayServer.get_name() == "headless":
		print("[yareli_show] needs a window and --shot=FOLDER (see the top of tests/yareli_show.gd)")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "yareli", "compact": "0", "fog": "0"}
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null:
		return
	y = world.local_champion
	y.rune_state = null
	y.level = 18
	y.max_ranks()
	y.skill_points = 0
	y.base_stats.max_mana = 9000.0
	y.base_stats.mana_regen = 0.0
	y.base_stats.attack_speed = 1.1
	y.recompute_stats()
	st = YareliKit._state(y)
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	for stage in STAGES:
		if only.is_empty() or stage in only:
			await reset()
			await call("show_" + stage)
			clear()
	print("[yareli_show] %d screenshots in %s" % [count, out_dir])
	get_tree().quit()


func snap(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	count += 1
	img.save_png("%s/%02d_%s.png" % [out_dir, count, label])
	var at: Vector2 = get_viewport().get_canvas_transform() * y.global_position
	at *= Vector2(img.get_size()) / get_viewport().get_visible_rect().size        # the window may be smaller than the canvas
	var box := Rect2i(Vector2i(at) - Vector2i(240, 260), Vector2i(480, 480)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if box.size.x > 40 and box.size.y > 40:
		var zoom := img.get_region(box)
		zoom.resize(box.size.x * 2, box.size.y * 2, Image.INTERPOLATE_NEAREST)
		zoom.save_png("%s/%02d_%s_zoom.png" % [out_dir, count, label])
	print("[yareli_show] ", label)


func dummy(at: Vector2) -> Dummy:
	var d: Dummy = world.spawn("dummy", {"pos": at, "hp": 1000000.0})
	d.set_physics_process(false)
	made.append(d)
	return d


func minion(type: String, at: Vector2) -> Minion:
	var m: Minion = world.spawn("minion", {"team": 1, "lane": 0, "type": type, "pos": at})
	m.set_physics_process(false)
	made.append(m)
	return m


func clear() -> void:
	for u in made:
		if is_instance_valid(u):
			world.despawn(u)
	made.clear()


func reset(at := CENTER) -> void:
	if y.dead:
		y.respawn()
	if st.mounted:
		YareliKit._dismount(y, "recast")
	for k in y.cooldowns:
		y.cooldowns[k] = 0.0
	y.cd_floor_end.clear()
	y.statuses.clear()
	y.casting = null
	y.cancel_attack_windup(true)
	y.clear_windup()
	y.attack_cd = 0.0
	y.recovery_lock = 0.0
	y.attack_target = null
	y.move_goal = null
	y.amove = null
	y.move_dir = Vector2.ZERO
	y.teleport(at)
	y.recompute_stats()
	y.hp = y.stats.max_hp
	y.mana = y.stats.max_mana
	st.vel = Vector2.ZERO
	st.charge = 0.0
	st.shots = 0
	st.over_until = 0.0
	st.guard_until = 0.0
	st.snared.clear()
	await frames(20)


func mount() -> void:
	y.cooldowns.w = 0.0
	y.cd_floor_end.clear()
	y.cast("w", y.global_position, 0)
	await frames(40)
	st.mounted_at = -100.0


func show_foot() -> void:
	var d := dummy(CENTER + Vector2(380, -60))
	await snap("foot_idle")
	y.command("attack", [d.net_id])
	await frames(11)
	await snap("foot_windup")
	await frames(8)
	await snap("foot_shot")
	await frames(5)
	await snap("foot_hit")
	y.command("stop", [])
	y.command("move", [CENTER + Vector2(-260, 120)])
	await frames(22)
	await snap("foot_run")


func show_mount() -> void:
	y.cast("w", y.global_position, 0)
	await frames(9)
	await snap("mount_summon")
	await frames(9)
	await snap("mount_land")
	await frames(40)
	await snap("ride_idle")
	st.mounted_at = -100.0
	y.cooldowns.w = 0.0
	y.cast("w", y.global_position, 0)
	await frames(6)
	await snap("dismount")


func show_ride() -> void:
	await reset(CENTER + Vector2(-420, 0))
	await mount()
	y.command("move", [CENTER + Vector2(900, 0)])
	await frames(10)
	await snap("ride_accel")
	await frames(50)
	await snap("ride_cruise")
	y.command("move", [y.global_position + Vector2(-160, 520)])
	await frames(9)
	await snap("ride_bank")
	y.command("move", [y.global_position + Vector2(-700, -80)])
	await frames(10)
	await snap("ride_drift")
	await frames(40)
	y.command("stop", [])
	await frames(5)
	await snap("ride_brake")


## One shot for each of the nine riding attack clips, and a few from other headings, each caught as it leaves the
## pistol: the shot has to start at the muzzle of the pistol that is drawn firing. Labels: heading, where the
## target is relative to it (degrees, clockwise = to her right), the clip that was picked.
func show_aims() -> void:
	await mount()
	var cases := []
	for rel in [0.0, 0.0, 45.0, 90.0, 135.0, 180.0, -135.0, -90.0, -45.0]:
		cases.append([0.0, rel])
	cases.append_array([[90.0, 90.0], [90.0, -45.0], [-135.0, 135.0], [180.0, -90.0], [45.0, 180.0], [-45.0, 45.0], [-90.0, 0.0]])
	for c in cases:
		var heading := Vector2.from_angle(deg_to_rad(c[0]))
		var aim := Vector2.from_angle(deg_to_rad(c[0] + c[1]))
		y.command("stop", [])
		y.cancel_attack_windup(true)
		y.teleport(CENTER - heading * 160.0)
		st.vel = heading * y.stats.move_speed
		y.face_angle = heading.angle()
		y.command("steer", [heading])
		await frames(8)
		y.attack_cd = 0.0
		var d := dummy(y.global_position + heading * 70.0 + aim * 330.0)
		y.command("attack", [d.net_id])
		var fired := false
		for i in 60:
			await get_tree().physics_frame
			for e in world.entities.values():
				if e is Projectile and e.source == y and e.mode == "attack":
					fired = true
			if fired:
				break
		Engine.time_scale = 0.02        # hold the moment for the picture
		await snap("aim_h%d_t%d_clip%d" % [int(c[0]), int(c[1]), y.anim_variant % 9])
		Engine.time_scale = 1.0
		y.command("steer", [Vector2.ZERO])
		clear()
		await frames(4)


func show_shots() -> void:
	await reset(CENTER + Vector2(-460, 120))
	await mount()
	var d := dummy(CENTER + Vector2(0, -230))
	y.command("attack", [d.net_id])
	y.command("move", [CENTER + Vector2(700, 120)])
	for i in 5:
		await frames(22)
		await snap("strafe_%d" % (i + 1))


func show_overdrive() -> void:
	await mount()
	var a := dummy(CENTER + Vector2(360, -40))
	dummy(CENTER + Vector2(420, 250))
	dummy(CENTER + Vector2(560, -260))
	st.charge = 6.0
	y.counters[YareliKit.CHARGE] = 6.0
	await frames(3)
	await snap("charge_ready")
	st.charge = 8.0
	y.counters[YareliKit.CHARGE] = 8.0
	y.cast("q", y.global_position, 0)
	await frames(5)
	await snap("overdrive_on")
	y.command("attack", [a.net_id])
	for i in 5:
		await frames(9)
		await snap("overdrive_%d" % (i + 1))


func show_snare() -> void:
	var m := minion("melee", CENTER + Vector2(380, 420))
	y.cast("e", CENTER + Vector2(380, 180), 0)
	await frames(20)
	await snap("snare_launch")
	await frames(28)
	await snap("snare_hover")
	await frames(40)
	await snap("snare_chase_or_hit")
	await frames(30)
	await snap("snare_mark_minion")
	var d := dummy(CENTER + Vector2(420, -140))
	y.cooldowns.e = 0.0
	y.cast("e", d.global_position, d.net_id)
	await frames(24)
	await snap("snare_direct")
	await frames(30)
	await snap("snare_mark_target")
	if is_instance_valid(m):
		pass


func show_guardian() -> void:
	await mount()
	st.board_hp = float(st.board_max) * 0.45
	var m := minion("melee", CENTER + Vector2(300, 60))
	m.add_status({"type": "mark", "id": YareliKit.MARK, "time": 4.0, "max_stacks": 999, "add_stacks": 1}, y, "%d:%s" % [y.net_id, YareliKit.MARK])
	YareliKit.note_snare(y, m)
	await frames(20)
	await snap("guardian_before")
	m.take_damage(9999999.0, y, "true", {"raw": true})
	await frames(5)
	await snap("guardian_1")
	await frames(14)
	await snap("guardian_2")
	await frames(60)
	await snap("guardian_buff")


func show_riptide() -> void:
	await reset(CENTER + Vector2(-260, 0))
	var spot := CENTER + Vector2(220, 0)
	dummy(spot + Vector2(210, 60))
	dummy(spot + Vector2(-120, -200))
	minion("melee", spot + Vector2(-60, 230))
	y.cast("r", spot, 0)
	await frames(26)
	await snap("riptide_warn")
	await frames(40)
	await snap("riptide_pull_1")
	await frames(30)
	await snap("riptide_pull_2")
	await frames(12)
	await snap("riptide_burst_1")
	await frames(8)
	await snap("riptide_burst_2")
	await frames(16)
	await snap("riptide_after")


func show_board() -> void:
	await mount()
	for i in 3:
		y.take_damage(70.0, null, "true")
		await frames(7)
	await snap("board_hit")
	st.board_hp = 6.0
	y.take_damage(120.0, null, "true")
	await frames(5)
	await snap("board_break_1")
	await frames(14)
	await snap("board_break_2")
	await frames(60)
	await snap("board_cooldown")


func show_death() -> void:
	await mount()
	y.take_damage(9999999.0, null, "true", {"raw": true})
	await frames(12)
	await snap("death_1")
	await frames(40)
	await snap("death_2")
