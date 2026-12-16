extends Node
## Capture harness for Yareli's effect layer (scripts/vfx/yareli_fx.gd, class YareliFx). It checks nothing by
## itself: it stages moments, saves frames and prints numbers. tests/yareli.tscn checks the kit.
## Captures need a window (off-screen) and a fixed clock, so every run shows the same frames:
##   godot --path . --fixed-fps 60 --windowed --resolution 1280x720 --position 3000,120 res://tests/yareli_fx_capture.tscn
##       -- --out=C:/somewhere --tag=after [--only=aa_foot,ride] [--step=3]
## Modes (`--mode=`):
##   yareli (default)  every ability of hers, one stage each (STAGES below); a crop of 640 x 480 screen px around the
##                     action every `--step` frames (3 = 0.05 s), the HUD hidden (stage "hud" shows it)
##   compare           `--char=hackan|lilly|wynn`: the same kinds of moments for another champion (COMPARE)
##   perf              5 Yarelis fighting for `--secs` (20) seconds: frame time, YareliFx's own cost per frame (when
##                     the layer has YareliFx.profile), peak particle records. Run it without --fixed-fps
##   sockets           every socket-driven origin in all 16 sheet rows, on foot and riding: a shot's muzzle flash
##                     (frame of the "shot" event + 2), Overdrive's chamber glow, Guardian's deck ring, the board
##                     shadow, the bubble at E's release; each also as "<stage>_mk" with the engine's sockets marked
##   motion            (headless is fine) the riding motion tracker on scripted paths: which clip shows when, stale
##                     guest samples, jumps, the wake breaking - prints PASS/FAIL lines
## Output: <out>/<tag>/<stage>/fNNN.png and <out>/<tag>/<stage>/index.json ({"t": [seconds of each frame]}).
## tools/yareli_fx/contact.py turns them into contact sheets (and before/after/compare sheets).

const CENTER := Vector2(1440, 900)
const STAGES := ["aa_foot", "aa_ride", "overdrive", "mount", "dismount", "board_break", "ride", "carve", "teleport", "snare",
	"snare_direct", "snare_enemy", "riptide", "riptide_enemy", "geyser", "guardian", "flow", "death_ride", "death_foot", "respawn", "recall", "hud", "cruise", "ride_brake", "ride_circle"]
const COMPARE := ["aa", "q", "w", "e", "r", "death", "recall"]
const CROP := Vector2i(560, 400)

var world: World
var y: Champion
var st: Dictionary = {}
var out_dir := ""
var tag := "now"
var mode := "yareli"
var cid := "yareli"
var step := 3
var only: Array = []
var made: Array = []
var shots := 0
var zoom := 1.0
var mix := "spam"
var nofx := false
var probe := Callable()       # called every recorded frame (the Riptide spin log)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var secs := 20.0
	for arg in OS.get_cmdline_user_args():
		var key := arg.get_slice("=", 0)
		var val := arg.get_slice("=", 1)
		match key:
			"--out": out_dir = val
			"--tag": tag = val
			"--mode": mode = val
			"--char": cid = val
			"--step": step = maxi(int(val), 1)
			"--only": only = Array(val.split(",", false))
			"--secs": secs = float(val)
			"--zoom": zoom = float(val)
			"--mix": mix = val
			"--nofx": nofx = true
			"--mute":
				var fx_m: Script = YareliFx
				var m := {}
				for k in val.split(",", false):
					m[k] = true
				fx_m.set("mute", m)
			"--profile":
				var fx_s: Script = YareliFx
				fx_s.set("profile", true)
				HackanFx.profile = true
	if mode == "net":
		await _net(secs)
		return
	if mode == "compare" and cid == "yareli":
		cid = "hackan"
	if mode != "compare" and not (mode == "perf" and cid in ["wynn", "hackan"]):
		cid = "yareli"
	var headless := DisplayServer.get_name() == "headless"
	if mode in ["yareli", "compare", "sockets"] and (out_dir == "" or headless):
		print("[yfx] captures need a window and --out=FOLDER (see the top of tests/yareli_fx_capture.gd)")
		get_tree().quit(1)
		return
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	Game.prefs.compact_textures = false
	var scheme = Game.prefs.move_mode
	Game.prefs.move_mode = "click"         # action mode keeps the camera on her; restored before quitting
	Content.wait_for_sprites = true
	var cmd := {"auto": "practice", "map": "arena", "char": cid, "compact": "0", "fog": "0"}
	if mode == "perf":
		cmd.merge({"bots_blue": "1", "bots_red": "3", "blue_char": cid, "red_char": cid, "bot_difficulty": "normal"}, true)
	if mode == "crowd":
		cmd.merge({"bots_blue": "2", "bots_red": "2", "blue_char": "hackan,lilly", "red_char": "yareli", "bot_difficulty": "normal"}, true)
	Game.cmdline = cmd
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null:
		return
	y = world.local_champion
	for c in world.champions.values():
		_boost(c)
	if YareliKit.is_yareli(y):
		st = YareliKit._state(y)
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	world.cam_locked = false
	world.edge_pan = false
	world.cam_zoom = zoom
	match mode:
		"perf":
			await _perf(secs)
		"motion":
			await _motion()
		"sockets":
			if world.hud != null:
				world.hud.visible = false
			await _sockets()
			print("[yfx] %d frames in %s/%s" % [shots, out_dir, tag])
		"crowd":
			if world.hud != null:
				world.hud.visible = false
			await _crowd("crowd", false)
			await _crowd("crowd_enemy", true)
			print("[yfx] %d frames in %s/%s" % [shots, out_dir, tag])
		_:
			if world.hud != null:
				world.hud.visible = false
			var fx_t: Script = YareliFx
			fx_t.set("trace", func(d: Dictionary) -> void:
				if str(d.get("k", "")) == "sound":
					print("[yfx] sound %s at %.2f" % [d.get("sound"), world.time]))
			var list: Array = STAGES if mode == "yareli" else COMPARE
			if nofx and mode == "yareli":
				_fx_off()
			for stage in list:
				if only.is_empty() or stage in only:
					await reset()
					await call(("stage_" if mode == "yareli" else "cmp_") + stage)
					clear()
			print("[yfx] %d frames in %s/%s" % [shots, out_dir, tag])
	Game.prefs.move_mode = scheme
	get_tree().quit()


func _boost(c: Champion) -> void:
	c.rune_state = null
	c.level = 18
	c.max_ranks()
	c.skill_points = 0
	c.base_stats.max_mana = 9000.0
	c.base_stats.mana_regen = 50.0
	if YareliKit.is_yareli(c):
		c.base_stats.attack_speed = 1.1
	c.recompute_stats()
	c.hp = c.stats.max_hp
	c.mana = c.stats.max_mana


# ------------------------------------------------------------- recording ---

## Plays `secs` seconds, running `events` ([[seconds, Callable], ...], in order) on time and saving a crop every
## `step` frames. `focus` (Callable -> Vector2) is where the camera looks each frame.
func record(stage: String, secs: float, events: Array, focus: Callable, full := false) -> void:
	var dir := "%s/%s/%s" % [out_dir, tag, stage]
	DirAccess.make_dir_recursive_absolute(dir)
	var times: Array = []
	var ev := events.duplicate()
	var n := int(round(secs * 60.0))
	for f in n + 1:
		var t := f / 60.0
		while not ev.is_empty() and float(ev[0][0]) <= t + 0.0001:
			var e: Array = ev.pop_front()
			(e[1] as Callable).call()
		_look(focus.call())
		if probe.is_valid():
			probe.call(t)
		await RenderingServer.frame_post_draw
		if f % step != 0:
			continue
		var img := get_viewport().get_texture().get_image()
		if not full:
			var sz := img.get_size()
			var cw := mini(CROP.x * sz.x / 1280, sz.x)
			var chh := mini(CROP.y * sz.y / 720, sz.y)
			img = img.get_region(Rect2i((sz.x - cw) / 2, (sz.y - chh) / 2 - 20 * sz.y / 720, cw, chh))
		img.save_png("%s/f%03d.png" % [dir, times.size()])
		times.append(snappedf(t, 0.001))
		shots += 1
	var fh := FileAccess.open(dir + "/index.json", FileAccess.WRITE)
	fh.store_string(JSON.stringify({"stage": stage, "char": cid, "tag": tag, "step": step, "t": times}))
	fh.close()
	var fxs: Script = YareliFx
	if cid == "hackan" and HackanFx.profile:
		var hl := HackanFx.layer(world)
		if hl != null:
			print("[yfx] ", stage, " HackanFx ms/frame: %.2f" % [float(hl.prof[0] + hl.prof[1] + hl.prof[2] + hl.prof[3]) / 1000.0 / float(n + 1)])
			hl.prof = [0, 0, 0, 0]
	var sec = fxs.get("prof_sec")
	if sec is Dictionary and not (sec as Dictionary).is_empty():
		var line := ""
		for k in sec:
			line += "%s %.2f  " % [k, float(sec[k]) / 1000.0 / float(n + 1)]
		print("[yfx] ", stage, " ms/frame: ", line)
		(sec as Dictionary).clear()
	print("[yfx] ", stage, " ", times.size(), " frames")


func _look(at: Vector2) -> void:
	if world.camera == null:
		return
	world.camera.global_position = at
	world.camera.reset_smoothing()


func fixed(at: Vector2) -> Callable:
	return func() -> Vector2: return at


func follow(off := Vector2(0, -40)) -> Callable:
	return func() -> Vector2: return y.global_position + off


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
	if not st.is_empty() and st.mounted:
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
	y.face_angle = 0.0
	y.recompute_stats()
	y.hp = y.stats.max_hp
	y.mana = y.stats.max_mana
	if not st.is_empty():
		st.vel = Vector2.ZERO
		st.charge = 0.0
		y.counters[YareliKit.CHARGE] = 0.0
		st.shots = 0
		st.over_until = 0.0
		st.guard_until = 0.0
		st.snared.clear()
	world.local_team = y.team
	await frames(30)


func mount() -> void:
	y.cooldowns.w = 0.0
	y.cd_floor_end.clear()
	y.cast("w", y.global_position, 0)
	await frames(40)
	st.mounted_at = -100.0


# ---------------------------------------------------------------- Yareli ---

func stage_aa_foot() -> void:
	var d := dummy(CENTER + Vector2(300, -30))
	await record("aa_foot", 1.3, [[0.0, func(): y.command("attack", [d.net_id])]], fixed(CENTER + Vector2(150, -40)))


func stage_aa_ride() -> void:
	await reset(CENTER + Vector2(-420, 150))
	await mount()
	var d := dummy(CENTER + Vector2(0, -170))
	await record("aa_ride", 1.8, [[0.0, func():
		y.command("attack", [d.net_id])
		y.command("move", [CENTER + Vector2(700, 150)])]], fixed(CENTER + Vector2(-60, 0)))


func stage_overdrive() -> void:
	await mount()
	var a := dummy(CENTER + Vector2(340, -40))
	dummy(CENTER + Vector2(400, 230))
	dummy(CENTER + Vector2(540, -240))
	st.charge = 8.0
	y.counters[YareliKit.CHARGE] = 8.0
	await record("overdrive", 2.2, [[0.0, func(): y.cast("q", y.global_position, 0)], [0.25, func(): y.command("attack", [a.net_id])]],
		fixed(CENTER + Vector2(240, -20)))


func stage_mount() -> void:
	await record("mount", 1.0, [[0.0, func(): y.cast("w", y.global_position, 0)]], follow())


func stage_dismount() -> void:
	await mount()
	await frames(20)
	await record("dismount", 0.9, [[0.0, func():
		st.mounted_at = -100.0
		y.cooldowns.w = 0.0
		y.cast("w", y.global_position, 0)]], follow())


func stage_board_break() -> void:
	await mount()
	await frames(20)
	await record("board_break", 1.3, [[0.0, func():
		st.board_hp = 6.0
		y.take_damage(120.0, null, "true", {"vfx": "none"})]], follow())


func stage_ride() -> void:
	await reset(CENTER + Vector2(-520, -160))
	await mount()
	await record("ride", 3.6, [[0.0, func(): y.command("move", [CENTER + Vector2(700, -160)])],
		[1.2, func(): y.command("move", [y.global_position + Vector2(0, 520)])],
		[2.1, func(): y.command("stop", [])],
		[2.7, func(): y.command("move", [y.global_position + Vector2(-420, -300)])]], follow())


func stage_carve() -> void:
	await reset(CENTER + Vector2(-480, 0))
	await mount()
	await record("carve", 2.4, [[0.0, func(): y.command("move", [CENTER + Vector2(900, 0)])],
		[1.1, func(): y.command("move", [y.global_position + Vector2(-900, 60)])]], follow())


func stage_teleport() -> void:
	await reset(CENTER + Vector2(-600, 0))
	await mount()
	await record("teleport", 1.6, [[0.0, func(): y.command("move", [CENTER + Vector2(1400, 0)])],
		[0.9, func(): y.teleport(y.global_position + Vector2(420, 0))]], follow())


func stage_snare() -> void:
	var d := dummy(CENTER + Vector2(760, 120))
	await record("snare", 3.2, [[0.0, func(): y.cast("e", CENTER + Vector2(380, 0), 0)],
		[1.0, func(): d.teleport(CENTER + Vector2(560, 70))]], fixed(CENTER + Vector2(320, -20)))


func stage_snare_direct() -> void:
	var d := dummy(CENTER + Vector2(420, -120))
	await record("snare_direct", 1.8, [[0.0, func(): y.cast("e", d.global_position, d.net_id)]], fixed(CENTER + Vector2(220, -80)))


func _riptide(stage: String, enemy: bool) -> void:
	await reset(CENTER + Vector2(-260, 0))
	var spot := CENTER + Vector2(220, 0)
	dummy(spot + Vector2(210, 60))
	dummy(spot + Vector2(-120, -200))
	minion("melee", spot + Vector2(-60, 230))
	# walkers: physics on, a scripted two-point lane, no retargeting. Free: walks past at 330-360 from the middle
	# (outside the circle all along). Caught: walks across 150 from the middle, inside the circle when the pull starts.
	var free := walker(spot + Vector2(340, -230), spot + Vector2(340, 260))
	var caught := walker(spot + Vector2(-260, 150), spot + Vector2(300, 150))
	if enemy:
		world.local_team = 1 - y.team
	var log: Array = []
	probe = func(t: float) -> void:
		for e in world.entities.values():
			if e is YareliVortex:
				var sf: Vector2 = YareliFx.vortex_spin(e)
				var rb: float = e.current_radius()
				log.append([t, e.life, sf.x, rb, free.global_position.distance_to(spot), caught.global_position.distance_to(spot)])
		for m in [free, caught]:
			if is_instance_valid(m):
				m.think_t = 99.0
				m.attack_target = null
	await record(stage, 2.9, [[0.0, func(): y.cast("r", spot, 0)]], fixed(spot + Vector2(0, -60)))
	probe = Callable()
	world.local_team = y.team
	_spin_report(stage, log)


func walker(from: Vector2, to: Vector2) -> Minion:
	var m: Minion = world.spawn("minion", {"team": 1 - y.team, "lane": 0, "type": "melee", "pos": from})
	m.lane = PackedVector2Array([from, to, to + (to - from) * 0.01])
	m.wp = 1
	m.think_t = 99.0
	made.append(m)
	return m


## The Riptide log: per 0.1 s of the pull, the arms' turn rate as drawn (deg/s: at a fixed share of the live radius,
## and at a fixed screen radius of 60 wu, where the shrinking adds to it), the live radius, and how far the two
## walkers are from the middle (the caught one is dragged in, the free one walks past).
func _spin_report(stage: String, log: Array) -> void:
	if log.size() < 4:
		return
	var wind := 2.5
	var fofs := func(rho: float) -> float: return pow(clampf((0.98 - rho) / 0.9, 0.0, 1.0), 1.0 / 0.85)
	var i := 0
	while i + 6 < log.size():
		var a: Array = log[i]
		var b: Array = log[i + 6]
		var dt: float = float(b[1]) - float(a[1])
		if dt > 0.0 and float(a[1]) >= 0.7 and float(a[1]) <= 1.8:
			var rate := rad_to_deg((float(b[2]) - float(a[2])) / dt)
			var fixed := rad_to_deg(((float(b[2]) - fofs.call(60.0 / float(b[3])) * wind) - (float(a[2]) - fofs.call(60.0 / float(a[3])) * wind)) / dt)
			print("[yfx] %s spin life %.2f-%.2f: arms %4.0f deg/s (share of radius), %4.0f deg/s (60 wu); radius %3.0f; free %3.0f, caught %3.0f from the middle" % [
				stage, float(a[1]), float(b[1]), rate, fixed, float(b[3]), float(b[4]), float(b[5])])
		i += 6


func stage_riptide() -> void:
	await _riptide("riptide", false)


func stage_riptide_enemy() -> void:
	await _riptide("riptide_enemy", true)


func stage_guardian() -> void:
	await mount()
	st.board_hp = float(st.board_max) * 0.45
	var m := minion("melee", CENTER + Vector2(300, 60))
	m.add_status({"type": "mark", "id": YareliKit.MARK, "time": 4.0, "max_stacks": 999, "add_stacks": 1}, y, "%d:%s" % [y.net_id, YareliKit.MARK])
	YareliKit.note_snare(y, m)
	await frames(10)
	await record("guardian", 1.5, [[0.0, func(): m.take_damage(9999999.0, y, "true", {"raw": true})]], fixed(CENTER + Vector2(150, -30)))


func stage_flow() -> void:
	await reset(CENTER + Vector2(-400, 0))
	await record("flow", 2.8, [[0.0, func(): y.command("move", [CENTER + Vector2(600, 0)])],
		[1.7, func(): y.command("move", [y.global_position + Vector2(-200, 300)])]], follow())


func stage_death_ride() -> void:
	await mount()
	await frames(10)
	await record("death_ride", 1.6, [[0.0, func(): y.take_damage(9999999.0, null, "true", {"raw": true, "vfx": "none"})]], follow())


func stage_death_foot() -> void:
	await record("death_foot", 1.6, [[0.0, func(): y.take_damage(9999999.0, null, "true", {"raw": true, "vfx": "none"})]], follow())


func stage_respawn() -> void:
	y.take_damage(9999999.0, null, "true", {"raw": true, "vfx": "none"})
	await frames(30)
	await record("respawn", 1.3, [[0.0, func(): y.respawn()]], follow())


func stage_recall() -> void:
	await record("recall", 2.6, [[0.0, func(): y.start_recall()]], follow())


## A long straight ride: the board's sounds as she launches and cruises (printed: board_accel, then board_glide).
func stage_cruise() -> void:
	await reset(CENTER + Vector2(-900, 60))
	await mount()
	await record("cruise", 4.5, [[0.0, func(): y.command("move", [CENTER + Vector2(1000, 60)])]], follow())


## The eruption alone at an empty spot (no victims): the geyser and spouts as drawn.
func stage_geyser() -> void:
	var at := CENTER + Vector2(200, 60)
	await record("geyser", 1.2, [[0.0, func(): YareliFx.play(world, {"k": "riptide_burst", "c": y.net_id, "p": at, "r": 100.0, "r0": 300.0, "v": []})]],
		fixed(at + Vector2(0, -100)))


func stage_hud() -> void:
	if world.hud != null:
		world.hud.visible = true
	await mount()
	st.charge = 6.0
	y.counters[YareliKit.CHARGE] = 6.0
	st.board_hp = float(st.board_max) * 0.6
	var d := dummy(CENTER + Vector2(300, -40))
	await record("hud", 1.0, [[0.4, func():
		st.charge = 8.0
		y.counters[YareliKit.CHARGE] = 8.0
		y.cast("q", y.global_position, 0)
		y.command("attack", [d.net_id])]], fixed(CENTER), true)
	if world.hud != null:
		world.hud.visible = false


# ------------------------------------------------------------- compare ---

func _cmp_cast(stage: String, slot: String, secs: float) -> void:
	var d := dummy(CENTER + Vector2(280, -20))
	await record(stage, secs, [[0.0, func(): y.cast(slot, d.global_position, d.net_id)],
		[0.05, func(): y.command("attack", [d.net_id])]], fixed(CENTER + Vector2(140, -40)))


func cmp_aa() -> void:
	var d := dummy(CENTER + Vector2(220, -20))
	await record("aa", 1.3, [[0.0, func(): y.command("attack", [d.net_id])]], fixed(CENTER + Vector2(110, -40)))


func cmp_q() -> void:
	await _cmp_cast("q", "q", 1.8)


func cmp_w() -> void:
	await _cmp_cast("w", "w", 1.8)


func cmp_e() -> void:
	await _cmp_cast("e", "e", 1.8)


func cmp_r() -> void:
	await _cmp_cast("r", "r", 2.6)


func cmp_death() -> void:
	await record("death", 1.6, [[0.0, func(): y.take_damage(9999999.0, null, "true", {"raw": true, "vfx": "none"})]], follow())


func cmp_recall() -> void:
	await record("recall", 2.6, [[0.0, func(): y.start_recall()]], follow())


# ------------------------------------------------------------------ perf ---

## Five Yarelis (her and four bots) in one fight around the middle, spending everything as soon as it is up.
func _perf(secs: float) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var ys: Array = []
	for c in world.champions.values():
		if is_instance_valid(c) and c.char_id == cid:
			ys.append(c)
	var i := 0
	for c in ys:
		c.teleport(CENTER + Vector2((-260.0 if c.team == 0 else 260.0) + (i % 2) * 60.0, -200.0 + 110.0 * i))
		i += 1
	_look(CENTER)
	var fxs: Script = YareliFx
	WynnFx.profile = true
	HackanFx.profile = true
	var has_prof := fxs.get("profile") != null
	if has_prof:
		fxs.set("profile", true)
	var frame_ms: Array = []
	var proc_ms: Array = []
	var fx_ms: Array = []
	var peak := 0
	var draw_calls: Array = []
	var prims: Array = []
	var t := 0.0
	var next_cast := 0.5
	var plan: Array = []
	if mix == "real":
		if cid == "yareli":
			plan = await _real_plan(ys)
		else:
			plan = await _real_plan_other(ys)
	if nofx:
		_fx_off()
	var last := Time.get_ticks_usec()
	while t < secs:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000.0
		last = now
		t += dt / 1000.0
		_look(CENTER)
		for c in ys:
			if not is_instance_valid(c):
				continue
			if c.dead:
				c.respawn()
				c.teleport(CENTER + Vector2(randf_range(-300, 300), randf_range(-200, 200)))
			if c.hp < c.stats.max_hp * 0.35:
				c.hp = c.stats.max_hp
		if mix == "real":
			while not plan.is_empty() and float(plan[0][0]) <= t:
				(plan.pop_front()[1] as Callable).call()
		elif t >= next_cast:
			next_cast = t + 0.6
			for c in ys:
				if is_instance_valid(c) and not c.dead:
					if cid == "yareli":
						_spend(c, ys)
					else:
						_spend_other(c, ys)
		if t > 2.0:
			if frame_ms.is_empty() and has_prof and fxs.get("prof_sec") is Dictionary:
				(fxs.get("prof_sec") as Dictionary).clear()
			frame_ms.append(dt)
			proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			if has_prof:
				fx_ms.append(float(fxs.get("prof_ms")) if cid == "yareli" else _other_ms())
				peak = maxi(peak, int(fxs.get("prof_peak")))
	print("[yfx] perf (%s mix): %d Yarelis, %.0f s, %d frames, frames over 16.7 ms: %d" % [mix, ys.size(), secs - 2.0, frame_ms.size(),
		frame_ms.filter(func(x): return x > 16.7).size()])
	print("[yfx] perf frame ms  %s" % _stats(frame_ms))
	print("[yfx] perf process ms %s" % _stats(proc_ms))
	print("[yfx] perf draw calls %s" % _stats(draw_calls))
	print("[yfx] perf primitives %s" % _stats(prims))
	if has_prof:
		print("[yfx] perf YareliFx ms %s  peak records %d" % [_stats(fx_ms), peak])
		var sec = fxs.get("prof_sec")
		if sec is Dictionary:
			var line := ""
			for k in sec:
				line += "%s %.2f  " % [k, float(sec[k]) / 1000.0 / maxf(frame_ms.size(), 1.0)]
			print("[yfx] perf YareliFx ms per frame by section: ", line)


## The realistic mix (reviewer V3): 5 Yarelis, 2 of them riding (strafing round the fight), basic attacks at ~1.5/s,
## each Yareli: Overdrive once, two Sea Snares, Riptide once over the 15 s. Steered by the harness (bots switched off).
## The layer-off switch: YareliFx.off (events ignored, layer hidden), or the calibration champion's layer hidden and
## stopped, so the same fight is measured with and without the effect layer.
func _fx_off() -> void:
	if cid == "yareli":
		var fxs: Script = YareliFx
		fxs.set("off", true)
		return
	var l = HackanFx.layer(world) if cid == "hackan" else WynnFx.layer(world)
	if l == null:
		return
	l.set_process(false)
	l.visible = false
	for key in ["ground", "back", "glow", "body", "ui", "top", "under", "lit"]:
		var c = l.get(key)
		if c is CanvasItem:
			c.visible = false


func _real_plan_other(ys: Array) -> Array:
	var plan: Array = []
	for c in ys:
		c.is_bot = false
		c.base_stats.attack_speed = 1.5
		c.recompute_stats()
	await frames(5)
	var foe := func(c: Champion) -> Unit:
		var best: Unit = null
		var bd := INF
		for o in ys:
			if is_instance_valid(o) and not o.dead and o.team != c.team and c.global_position.distance_to(o.global_position) < bd:
				bd = c.global_position.distance_to(o.global_position)
				best = o
		return best
	for i in ys.size():
		var c: Champion = ys[i]
		for k in 14:
			plan.append([1.0 + k + i * 0.13, func():
				var f: Unit = foe.call(c)
				if f != null and not c.dead:
					c.command("attack", [f.net_id])])
		var casts := [[3.0 + i * 2.0, "q"], [2.5 + i * 2.3, "e"], [9.0 + i * 1.1, "e"], [3.5 + i * 2.4, "r"], [6.0 + i * 1.7, "w"]]
		for cs in casts:
			var slot: String = cs[1]
			plan.append([float(cs[0]), func():
				var f: Unit = foe.call(c)
				if f != null and not c.dead:
					c.cooldowns[slot] = 0.0
					c.cast(slot, f.global_position, f.net_id)])
	plan.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	return plan


func _real_plan(ys: Array) -> Array:
	var plan: Array = []
	for i in ys.size():
		var c: Champion = ys[i]
		c.is_bot = false
		c.base_stats.attack_speed = 1.5
		c.recompute_stats()
		if i < 2:
			c.cooldowns.w = 0.0
			c.cast("w", c.global_position, 0)
	await frames(45)
	var foe := func(c: Champion) -> Unit:
		var best: Unit = null
		var bd := INF
		for o in ys:
			if is_instance_valid(o) and not o.dead and o.team != c.team and c.global_position.distance_to(o.global_position) < bd:
				bd = c.global_position.distance_to(o.global_position)
				best = o
		return best
	for i in ys.size():
		var c: Champion = ys[i]
		for k in 14:
			var at := 1.0 + k + i * 0.13
			plan.append([at, func():
				var f: Unit = foe.call(c)
				if f != null and not c.dead:
					c.command("attack", [f.net_id])
					if i < 2:
						c.command("move", [CENTER + Vector2.from_angle(at * 1.3 + i * PI) * 260.0])
						c.command("attack", [f.net_id])])
		plan.append([3.0 + i * 2.0, func():
			var s := YareliKit._state(c)
			s.charge = 8.0
			c.counters[YareliKit.CHARGE] = 8.0
			c.cooldowns.q = 0.0
			c.cast("q", c.global_position, 0)])
		for at in [2.5 + i * 2.3, 9.0 + i * 1.1]:
			plan.append([at, func():
				var f: Unit = foe.call(c)
				if f != null:
					c.cooldowns.e = 0.0
					c.cast("e", f.global_position, f.net_id)])
		plan.append([3.5 + i * 2.4, func():
			var f: Unit = foe.call(c)
			if f != null:
				c.cooldowns.r = 0.0
				c.cast("r", f.global_position, 0)])
	plan.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	return plan


## Calibration (perf mode with --char=wynn|hackan): the same spam for another champion, measured with its own
## layer's per-frame cost, so a loaded machine can be judged against the signed-off layers.
func _other_ms() -> float:
	if cid == "wynn":
		var l = WynnFx.layer(world)
		return float(l.last_us) / 1000.0 if l != null else 0.0
	var h = HackanFx.layer(world)
	return float(h.last_us) / 1000.0 if h != null else 0.0


func _spend_other(c: Champion, ys: Array) -> void:
	var best: Unit = null
	var bd := INF
	for o in ys:
		if is_instance_valid(o) and not o.dead and o.team != c.team and c.global_position.distance_to(o.global_position) < bd:
			bd = c.global_position.distance_to(o.global_position)
			best = o
	if best == null:
		return
	for k in c.cooldowns:
		c.cooldowns[k] = 0.0
	var slot: String = ["q", "w", "e", "r", "", ""][randi() % 6]
	if slot == "":
		c.command("attack", [best.net_id])
	else:
		c.cast(slot, best.global_position, best.net_id)


func _stats(v: Array) -> String:
	if v.is_empty():
		return "-"
	var s := v.duplicate()
	s.sort()
	var sum := 0.0
	for x in s:
		sum += float(x)
	return "p50 %.2f  p90 %.2f  p99 %.2f  max %.2f  mean %.2f" % [s[s.size() / 2], s[int(s.size() * 0.9)], s[int(s.size() * 0.99)], s[-1], sum / s.size()]


func _spend(c: Champion, ys: Array) -> void:
	var best: Unit = null
	var bd := INF
	for o in ys:
		if is_instance_valid(o) and not o.dead and o.team != c.team:
			var dd: float = c.global_position.distance_to(o.global_position)
			if dd < bd:
				bd = dd
				best = o
	if best == null:
		return
	var s := YareliKit._state(c)
	for k in c.cooldowns:
		c.cooldowns[k] = minf(float(c.cooldowns[k]), 1.0)
	var roll := randf()
	if not s.mounted and roll < 0.5:
		c.cooldowns.w = 0.0
		c.cast("w", c.global_position, 0)
	elif roll < 0.62:
		s.charge = 8.0
		c.counters[YareliKit.CHARGE] = 8.0
		c.cast("q", c.global_position, 0)
	elif roll < 0.74:
		c.cooldowns.e = 0.0
		c.cast("e", best.global_position, best.net_id)
	elif roll < 0.8:
		c.cooldowns.r = 0.0
		c.cast("r", best.global_position, 0)
	elif s.mounted and roll < 0.9:
		c.command("move", [CENTER + Vector2(randf_range(-450, 450), randf_range(-300, 300))])
		c.command("attack", [best.net_id])
	else:
		c.command("attack", [best.net_id])


# ---------------------------------------------------------------- motion ---

## The riding motion tracker on scripted paths. Filled in by _motion_checks (needs YareliFx.motion_probe).
func _motion() -> void:
	var fxs: Script = YareliFx
	var fails := 0
	if not fxs.get_script_method_list().any(func(m): return m.name == "motion_probe"):
		print("[yfx] motion: this YareliFx has no motion_probe (live rides only)")
	else:
		var results: Array = fxs.call("motion_probe")
		for r in results:
			print("[yfx] motion %s: %s" % ["PASS" if r[0] else "FAIL", r[1]])
			if not r[0]:
				fails += 1
	fails += await _motion_live()
	print("[yfx] motion: %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])


## Real rides on the host: what the riding clips do on a 90 degree order from a diagonal course, a reversal, a stop.
func _motion_live() -> int:
	var fails := 0
	# (d) a 90 degree order from a diagonal course, at several distances: never a drift clip
	for far in [160.0, 260.0, 400.0, 700.0]:
		for turn_sign in [1.0, -1.0]:
			await reset(CENTER + Vector2(-500, -300))
			await mount()
			var dia := Vector2(1, 1).normalized()
			y.command("move", [y.global_position + dia * 1400.0])
			await frames(80)
			var side := dia.rotated(turn_sign * PI * 0.5)
			y.command("move", [y.global_position + side * far])
			var seen := {}
			for f in 70:
				await get_tree().physics_frame
				var clip := YareliFx.move_clip(y)
				seen[clip] = int(seen.get(clip, 0)) + 1
			var drift := int(seen.get("drift_l", 0)) + int(seen.get("drift_r", 0))
			var ok := drift == 0
			if not ok:
				fails += 1
			print("[yfx] motion %s: 90 deg order (%s, %d away) from a diagonal course: %s" % ["PASS" if ok else "FAIL",
				"right" if turn_sign > 0 else "left", int(far), str(seen)])
	# a reversal at speed: a drift
	await reset(CENTER + Vector2(-500, 0))
	await mount()
	y.command("move", [CENTER + Vector2(900, 0)])
	await frames(90)
	y.command("move", [y.global_position + Vector2(-900, 40)])
	var seen2 := {}
	for f in 60:
		await get_tree().physics_frame
		var clip := YareliFx.move_clip(y)
		seen2[clip] = int(seen2.get(clip, 0)) + 1
	var ok2 := int(seen2.get("drift_l", 0)) + int(seen2.get("drift_r", 0)) > 0
	if not ok2:
		fails += 1
	print("[yfx] motion %s: a reversal at speed shows a drift: %s" % ["PASS" if ok2 else "FAIL", str(seen2)])
	return fails


# ------------------------------------------------------------------- net ---

## A host + guest loopback match with Yarelis riding and fighting (run two processes: --mode=net --role=host and
## --mode=net --role=join). Both print, every 5 s, what the riding tracker saw of every Yareli on their screen
## (clip changes, restarts, stale guest samples skipped) and quit after --secs.
func _net(secs: float) -> void:
	var role := "host"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.get_slice("=", 1)
	Game.prefs.compact_textures = false
	if role == "host":
		Game.cmdline = {"auto": "host", "map": "arena", "char": "yareli", "fog": "0", "bots_red": "2", "bots_blue": "1",
			"red_char": "yareli", "blue_char": "yareli", "autopilot": "true", "wait": "5", "wait_char": "yareli"}
	else:
		Game.cmdline = {"auto": "join", "char": "yareli", "autopilot": "true"}
	add_child(load("res://scenes/main.tscn").instantiate())
	var t := 0.0
	var next := 5.0
	var clips := {}
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		var w: World = Game.world
		if w == null:
			continue
		for c in w.champions.values():
			if is_instance_valid(c) and YareliKit.is_yareli(c):
				var clip := YareliFx.move_clip(c)
				var key: int = c.net_id
				var rec: Dictionary = clips.get(key, {"last": "", "changes": 0, "frames": {}})
				if clip != rec.last:
					rec.changes = int(rec.changes) + 1
					rec.last = clip
				rec.frames[clip] = int(rec.frames.get(clip, 0)) + 1
				clips[key] = rec
		if t >= next:
			next += 5.0
			var line := ""
			for c in w.champions.values():
				if is_instance_valid(c) and YareliKit.is_yareli(c):
					var m = YareliFx._ride.get(c.get_instance_id())
					line += "[%d %s gen %d stale %d] " % [c.net_id, "puppet" if c.puppet else "local", m.gen if m != null else -1, m.stale if m != null else -1]
			print("[yfx] net %s t=%.0f %s" % [role, t, line])
	for k in clips:
		print("[yfx] net %s clips of %d: %s" % [role, k, str(clips[k].frames)])
	get_tree().quit()


# ----------------------------------------------------------------- crowd ---

## Enemy view of an aimed Sea Snare: the watched circle, the homing, the shell and the mark as the snared team sees them.
func stage_snare_enemy() -> void:
	var d := dummy(CENTER + Vector2(760, 120))
	world.local_team = 1 - y.team
	await record("snare_enemy", 3.2, [[0.0, func(): y.cast("e", CENTER + Vector2(380, 0), 0)],
		[1.0, func(): d.teleport(CENTER + Vector2(560, 70))]], fixed(CENTER + Vector2(320, -20)))
	world.local_team = y.team


## A 5-champion fight (her + Hackan + Lilly against two Yarelis) with 6 minions: Overdrive, E and R from both sides at
## once, two riders per side. `enemy`: the same moment from the red team's screen. Bots are steered by the harness.
func _crowd(stage: String, enemy: bool) -> void:
	var champs: Array = []
	for c in world.champions.values():
		if is_instance_valid(c):
			champs.append(c)
			c.is_bot = false
			if c.dead:
				c.respawn()
			var cst := YareliKit._state(c) if YareliKit.is_yareli(c) else {}
			if not cst.is_empty() and cst.mounted:
				YareliKit._dismount(c, "recast")
			for k in c.cooldowns:
				c.cooldowns[k] = 0.0
			c.cd_floor_end.clear()
			c.statuses.clear()
			c.attack_target = null
			c.move_goal = null
			c.base_stats.max_hp = 30000.0
			c.recompute_stats()
			c.hp = c.stats.max_hp
	var blue: Array = champs.filter(func(c): return c.team == y.team)
	var red: Array = champs.filter(func(c): return c.team != y.team)
	for i in blue.size():
		blue[i].teleport(CENTER + Vector2(-260, -150 + 150 * i))
	for i in red.size():
		red[i].teleport(CENTER + Vector2(260, -90 + 180 * i))
	for i in 3:
		var m0: Minion = world.spawn("minion", {"team": y.team, "lane": 0, "type": "melee", "pos": CENTER + Vector2(-90, -120 + 120 * i)})
		var m1: Minion = world.spawn("minion", {"team": 1 - y.team, "lane": 0, "type": "melee", "pos": CENTER + Vector2(90, -120 + 120 * i)})
		for m in [m0, m1]:
			m.set_physics_process(false)
			made.append(m)
	await frames(10)
	for c in champs:
		if YareliKit.is_yareli(c):
			c.cast("w", c.global_position, 0)
	await frames(40)
	for c in champs:
		if YareliKit.is_yareli(c):
			YareliKit._state(c).mounted_at = -100.0
	var ry: Array = red.filter(func(c): return YareliKit.is_yareli(c))
	var ally: Array = blue.filter(func(c): return c != y)
	if enemy:
		world.local_team = 1 - y.team
	await record(stage, 3.2, [
		[0.0, func():
			st.charge = 8.0
			y.counters[YareliKit.CHARGE] = 8.0
			y.cast("q", y.global_position, 0)
			for c in ally:
				c.command("attack", [ry[0].net_id])
			ry[0].command("attack", [y.net_id])],
		[0.25, func(): y.command("attack", [ry[0].net_id])],
		[0.35, func(): ry[1].cast("e", y.global_position, y.net_id)],
		[0.5, func(): y.cast("e", ry[1].global_position, ry[1].net_id)],
		[0.7, func():
			var s1 := YareliKit._state(ry[0])
			s1.charge = 8.0
			ry[0].counters[YareliKit.CHARGE] = 8.0
			ry[0].cast("q", ry[0].global_position, 0)
			ry[0].command("attack", [y.net_id])],
		[0.9, func(): y.cast("r", (ry[0].global_position + ry[1].global_position) * 0.5, 0)],
		[1.3, func(): ry[1].cast("r", CENTER + Vector2(-220, 0), 0)]], fixed(CENTER + Vector2(0, -20)))
	world.local_team = y.team
	clear()


# ---------------------------------------------------------- the brake ----

## A fast run and a hard stop (then a start), every frame (step forced to 1): which clip the engine shows, whether
## its cross-fade sprite (_fade) is up and the layer's move_clip answer - to tell an engine blend ghost from the layer.
func stage_ride_brake() -> void:
	await reset(CENTER + Vector2(-560, 0))
	await mount()
	var keep := step
	step = 1
	var log: Array = []
	probe = func(t: float) -> void:
		var fade = y.get("_fade")
		var clip := str((y.shown_clip as Dictionary).get("name", "")) if y.shown_clip is Dictionary else ""
		var fv := fade is CanvasItem and (fade as CanvasItem).visible
		log.append("%.3f clip %-8s fade %s %.2f row %d  hook %s  speed %.0f" % [t, clip, "ON " if fv else "off",
			float(y.get("_fade_t")) / maxf(float(y.get("_fade_len")), 0.001) if fv else 0.0, int(y.get("_row")),
			YareliFx.move_clip(y), YareliFx._track(y).speed])
	await record("ride_brake", 1.5, [[0.0, func(): y.command("move", [CENTER + Vector2(700, 0)])],
		[0.75, func(): y.command("stop", [])],
		[1.25, func(): y.command("move", [CENTER + Vector2(-300, 0)])]], follow())
	probe = Callable()
	step = keep
	var fh := FileAccess.open("%s/%s/ride_brake/clips.txt" % [out_dir, tag], FileAccess.WRITE)
	for l in log:
		fh.store_line(l)
	fh.close()


## Riding round a circle (every heading of the 16 rows): the wake from the vents and the board shadow.
func stage_ride_circle() -> void:
	await reset(CENTER + Vector2(0, -180))
	await mount()
	var pts: Array = []
	for i in 17:
		var a := -PI * 0.5 + i * TAU / 16.0
		pts.append(CENTER + Vector2(cos(a) * 260.0, sin(a) * 180.0))
	var ev: Array = []
	for i in 17:
		var p: Vector2 = pts[i]
		ev.append([i * 0.32, func(): y.command("move", [p])])
	await record("ride_circle", 5.6, ev, follow(Vector2(0, -70)))


# ---------------------------------------------------------- the sockets ----

const SOCK_COL := {"muzzle_l": Color(1, 0.2, 0.2), "muzzle_r": Color(1, 0.3, 1), "hand_l": Color(1, 0.85, 0.2),
	"hand_r": Color(1, 0.6, 0.1), "bubble": Color(0.3, 0.5, 1), "board_nose": Color(1, 1, 1), "board_tail": Color(0.6, 0.6, 0.6),
	"vent_l": Color(0.2, 1, 1), "vent_r": Color(0.2, 0.7, 0.7), "chest": Color(0.3, 1, 0.3), "head": Color(1, 0.55, 0.3),
	"board": Color(0.9, 0.9, 0.4)}
var _mk: Node2D


func _marker_node() -> void:
	_mk = Node2D.new()
	_mk.z_index = 200
	_mk.z_as_relative = false
	world.add_child(_mk)
	_mk.draw.connect(func() -> void:
		for k in SOCK_COL:
			var p := y.socket(k)
			var col: Color = SOCK_COL[k]
			if p.is_finite():
				_mk.draw_circle(p, 3.0, Color(0, 0, 0))
				_mk.draw_circle(p, 2.0, col)
			else:
				var q := YareliFx.sock(y, k)
				_mk.draw_arc(q, 4.0, 0.0, TAU, 10, col, 1.2))
	_mk.visible = false


## Saves the crop around her (320 x 320 screen px) as frame `i` of `stage` (and with the sockets marked).
func _snap(stage: String, i: int, times: Dictionary) -> void:
	for st2 in [stage, stage + "_mk"]:
		_mk.visible = st2.ends_with("_mk")
		_mk.queue_redraw()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var sz := img.get_size()
		var cw := 320 * sz.x / 1280
		img = img.get_region(Rect2i((sz.x - cw) / 2, (sz.y - cw) / 2 - 40 * sz.y / 720, cw, cw))
		var dir := "%s/%s/%s" % [out_dir, tag, st2]
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_png("%s/f%03d.png" % [dir, i])
		if not times.has(st2):
			times[st2] = []
		(times[st2] as Array).append(i)
		shots += 1
	_mk.visible = false


func _sockets() -> void:
	_marker_node()
	print("[yfx] size_k on foot %.2f" % YareliFx.size_k(y))
	await mount()
	print("[yfx] size_k riding %.2f, radius %.1f, engine shadow %s" % [YareliFx.size_k(y), y.radius, y.sprite_info.get("shadow")])
	var times := {}
	var got := [false]
	var fx_t: Script = YareliFx
	fx_t.set("trace", func(d: Dictionary) -> void:
		if str(d.get("k", "")) in ["shot", "snare_cast"] and int(YareliFx._num_of(d.get("c"), 0.0)) == y.net_id:
			got[0] = true)
	for riding in [false, true]:
		var form := "ride" if riding else "foot"
		# a shot in every row
		for i in 16:
			await reset()
			if riding:
				await mount()
			var a := i * TAU / 16.0
			var d := dummy(CENTER + Vector2.from_angle(a) * 330.0)
			y.face_angle = a
			await frames(20)
			got[0] = false
			y.command("attack", [d.net_id])
			var n := 0
			while not got[0] and n < 90:
				await get_tree().process_frame
				_look(y.global_position + Vector2(0, -60))
				n += 1
			await get_tree().process_frame
			await get_tree().process_frame
			_look(y.global_position + Vector2(0, -60))
			await _snap("sock_%s_shot" % form, i, times)
			y.attack_target = null
			clear()
		# Overdrive's chambers (and, riding, Guardian's deck ring and the board shadow) in every row, standing
		await reset()
		if riding:
			await mount()
		st.charge = 8.0
		y.counters[YareliKit.CHARGE] = 8.0
		y.cast("q", y.global_position, 0)
		await frames(40)
		if riding:
			st.guard_until = world.time + 60.0
		for i in 16:
			y.face_angle = i * TAU / 16.0
			await frames(14)
			_look(y.global_position + Vector2(0, -60))
			await _snap("sock_%s_od" % form, i, times)
		# E's bubble at its release in every row
		for i in 16:
			await reset()
			if riding:
				await mount()
			var a := i * TAU / 16.0
			y.face_angle = a
			await frames(20)
			got[0] = false
			y.cooldowns.e = 0.0
			y.cast("e", y.global_position + Vector2.from_angle(a) * 400.0, 0)
			var n := 0
			while not got[0] and n < 90:
				await get_tree().process_frame
				_look(y.global_position + Vector2(0, -60))
				n += 1
			await get_tree().process_frame
			_look(y.global_position + Vector2(0, -60))
			await _snap("sock_%s_e" % form, i, times)
	for st2 in times:
		var fh := FileAccess.open("%s/%s/%s/index.json" % [out_dir, tag, st2], FileAccess.WRITE)
		fh.store_string(JSON.stringify({"stage": st2, "char": cid, "tag": tag, "step": 1, "t": times[st2]}))
		fh.close()
