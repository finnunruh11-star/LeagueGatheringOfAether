class_name World
extends Node2D
## One match. On the host it simulates everything; clients mirror the host via
## spawn/despawn RPCs plus ~20 Hz snapshots, and send their inputs as commands.

const SNAP_EVERY := 3
const SNAP_DT := SNAP_EVERY / 60.0
const SNAP_CHUNK := 300  # floats per snapshot packet (~1.2 KB, under the usual 1392-byte MTU)
const CLOCK_EPSILON := 0.00000001
const XP_RANGE := 1400.0
const CHAMPION_XP_RANGE := 1600.0
const MINION_XP_MULTIPLIER := 0.93          # Patch 11.24 solo / shared minion experience
const SHARED_MINION_XP_MULTIPLIER := 1.16
const KILL_GOLD := 300.0
const ASSIST_GOLD := 150.0
const TOWER_GOLD := 50.0
const PASSIVE_GOLD := 2.04        # League's 20.4 gold per 10 seconds
const PASSIVE_GOLD_START := 110.0 # passive gold starts at 1:50 (maps: "gold_per_second", "gold_start")
const COMBAT_REVEAL := 2.0
const RELIC_FIRST := 75.0
const RELIC_RESPAWN := 90.0
const RELIC_COLOR := Color("78f5a8")
const PINGS := preload("res://scripts/ui/team_pings.gd")
const ActionAim := preload("res://scripts/action_aim.gd")


class BaronMinion extends Minion:
	func damage_before_mitigation(amount: float, source, hit: Dictionary, active_statuses: Array) -> float:
		if not bool(hit.get("raw", false)) and active_statuses.any(func(s): return s.get("id", "") == "baron_aura"):
			if is_instance_valid(source) and source is Unit and source.team != team:
				var credit := Unit._credit_of(source)
				if credit is Champion and minion_type in ["melee", "ranged"]:
					amount *= 1.0 - lerpf(0.5, 0.7, clampf((world.time - 1200.0) / 1200.0, 0.0, 1.0))
				elif source is Minion and minion_type == "melee":
					amount *= 0.15
			if bool(hit.get("aoe", false)) or bool(hit.get("dot", false)) or bool(hit.get("proc", false)):
				amount *= 0.85
		return amount


var config := {}
var online := false
var is_server := true
var aram := false
var mayhem := false
var urf := false
var mayhem_tiers := [0, 1, 1, 2]
var relic_positions := PackedVector2Array()
var relic_ready := PackedFloat32Array()
var relic_art: DrawNode
var map: GameMap
var jungle: Jungle = null
var economy: MatchEconomy
var entities := {}
var units: Array = []
var structures: Array = []
var removed := 0           # how many entities have left the match so far (who keeps lists of units compares it)
var champions := {}
var dematerializer_armed := false
var next_id := 1
var time := 0.0
var started := false
var ended := false
var closing := false
var winner := -1
var kills := [0, 0]
var next_wave_at := 0.0
var wave_count := 0
var _fountain_t := 0.0
var _trickle_t := 0.0
var treeline: Treeline
var _scheduled: Array = []
var _pending_fx: Array = []
var _sent_hotbar_buffs := {}
var _frame := 0
var loaded := false
var render_warmed := false
var _sounds := {}
## Host: what bots can "see" being cast - recent ability/item casts and telegraphed areas/beams
## (read by BotBrain to dodge). Short-lived; old entries are dropped as new ones arrive.
var bot_casts: Array = []   # {id, c, slot, recast, item, pos, dir, from, target, t, ct}
var bot_warns: Array = []   # {id, kind ("circle"/"line"), pos, r | from, to, t (impact time), team}
var _bot_seq := 0

var local_peer := 1
var local_team := 0
var local_champion: Champion = null

var zone_layer: Node2D
var under_layer: Node2D
var unit_layer: Node2D
var proj_layer: Node2D
var fx_layer: Node2D
var fog: FogOfWar
var indicator: DrawNode
var hover_slot := ""   # the ability icon under the mouse (HUD): its range is shown around you and on the minimap
var camera: Camera2D
var hud: Hud

var cam_locked := true
var _cam_focus := 0          # net id of the unit the camera is pointed at by a "camera" effect
var _cam_focus_t := 0.0
var _cam_return := 0.0
var edge_pan := true
var cam_zoom := 0.8
var aim_slot := ""
var amove_armed := false
var rmb_held := false
var rmb_timer := 0.0
var hover_unit: Unit = null
var test_aim = null  # Vector2 override for automated indicator screenshots
var _shake := 0.0
var _punch := Vector2.ZERO         # directional camera punch (spring, see punch())
var _punch_v := Vector2.ZERO
var slowmo := 0.0                  # bullet time for the local player: 0 off .. 1 fully slowed (from its champion's time_warp)
var _lowpass: AudioEffectLowPassFilter = null   # muffles the Master bus during bullet time
var _cursor_attack := false
var _cam_hold := false             # camera_center key held
var _amove_ring := 0.0             # attack-range ring flash after an instant attack-move
var _steer_sent := Vector2.ZERO    # last WASD direction sent to the host
var _press_slot := ""   # a "press_cast" ability whose key is held (its release sends "slot_release")
var _sion_q_held := false
var _sion_steer_timer := 0.0
var _cam_follow_t := 0.0
var _cam_follow_lead := 0.0
var soft_target: Unit = null       # Action controls: the enemy an attack goes for right now (white marker)
var aiming := false                # Action controls: right mouse held - attacks and skills go where you point
var _attack_held := false          # Action controls: left mouse held for attacks
var _sticky: Unit = null           # Action controls: the unit you fight keeps targeting priority for a while
var _sticky_t := -100.0
var _retarget_t := 0.0
var _vec_start := Vector2.INF     # first point of a "vector" ability while its key is held (Wynn's Q)
var _cursor_t := 0.0              # "track_cursor" characters: time until the cursor is sent again
var _cursor_sent := Vector2.INF
var _champs_toggle := false        # target-champions-only switched on (its key, a tap of it, or the HUD button)
var _champs_press_ms := 0
var pings := PINGS.new()
var muted_peers := {}
var _bot_nodes_frame := -1
var _bot_nodes := {}
var _emote_times := {}
var _charge_key := ""              # the ability key held down to charge it (released = fire)
var _aim_send_t := 0.0
var _aim_sent := Vector2.INF       # last cursor position streamed to the host while charging / tracking
var _player_cast_t := -100.0       # when the local player last cast an ability (cursor tracking follows it)
var select_wheel := {}             # the open variant wheel of a "select" ability: {slot, origin (screen), t}


func start(cfg: Dictionary) -> void:
	if closing or not is_inside_tree():
		return
	config = cfg
	aram = Game.Mayhem.is_aram(cfg.map)
	mayhem = cfg.get("map") == Game.Mayhem.MAP_ID
	urf = cfg.map == Game.ARURF_MAP_ID
	Game.world = self
	online = bool(cfg.get("online", false))
	if not online and (Game.loading_config.is_empty() or int(Game.loading_config.get("id", -1)) != int(cfg.id)):
		Game.in_match = true
		Game.begin_loading(cfg)
	is_server = multiplayer.is_server()
	local_peer = multiplayer.get_unique_id()
	var me = cfg.players.get(local_peer)
	local_team = int(me.team) if me != null else 0
	var cast := []
	if me != null:
		cast.append(str(me.character))
	for p in cfg.players.values():
		if not cast.has(str(p.character)):
			cast.append(str(p.character))
	Content.release_sprites(cast)
	Game.report_loading(int(cfg.id), 0.05, "Building terrain and pathfinding")
	await get_tree().process_frame
	if not _loading_alive(): return
	var pt := Time.get_ticks_usec()
	map = GameMap.new()
	map.z_index = -10
	add_child(map)
	map.build(cfg.map_data, false)
	Game.report_loading(int(cfg.id), 0.2, "Growing the forest and building map artwork")
	await get_tree().process_frame
	if not _loading_alive(): return
	var art := MapArt.new()
	map.add_child(art)
	await art.build_async(map)
	if not _loading_alive(): return
	Game.report_loading(int(cfg.id), 0.45, "Preparing battlefield and interface")
	economy = MatchEconomy.new(self)
	if cfg.map == Treeline.MAP_ID:
		treeline = Treeline.new(self)
	if Perf.on:
		pt = Perf.step("match: map built", pt)
	if not map.camps.is_empty():
		jungle = Jungle.new(self)
	zone_layer = _layer(-5, false)
	under_layer = _layer(-4, false)
	if aram:
		for x in [0.24, 0.41, 0.59, 0.76]:
			relic_positions.append(map.nearest_open(map.size * Vector2(x, 0.62 if x < 0.5 else 0.38)))
			relic_ready.append(RELIC_FIRST)
		relic_art = DrawNode.new()
		relic_art.draw_func = _draw_relics
		under_layer.add_child(relic_art)
	unit_layer = _layer(0, true)
	proj_layer = _layer(5, false)
	fog = FogOfWar.new()
	add_child(fog)
	fog.setup(self)
	fx_layer = _layer(20, false)
	indicator = DrawNode.new()
	indicator.z_index = 30
	indicator.draw_func = _draw_indicator
	add_child(indicator)
	camera = Camera2D.new()
	camera.zoom = Vector2.ONE * cam_zoom
	# A locked camera sits exactly on the champion (no trailing); _process moves it after the
	# units moved (see process_priority) and Camera2D applies an unsmoothed move immediately.
	camera.position_smoothing_enabled = false
	process_priority = 100
	camera.limit_left = -300
	camera.limit_top = -300
	camera.limit_right = int(map.size.x) + 300
	camera.limit_bottom = int(map.size.y) + 300
	add_child(camera)
	camera.make_current()
	camera.global_position = map.spawn_point(local_team)
	camera.reset_smoothing()
	cam_locked = bool(Game.prefs.camera_locked) or action_mode()
	hud = Hud.new()
	hud.world = self
	add_child(hud)
	if Perf.on:
		Perf.step("match: fog, layers and HUD", pt)
		Perf.note_after_frame("match: first frame drawn")
	if not await _load_match_assets(cast):
		return
	if not await _warm_match_rendering(cast):
		return
	if not _loading_alive(): return
	Game.report_loading(int(cfg.id), 0.98, "Rendering battlefield")
	await get_tree().process_frame
	if not _loading_alive(): return
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if not _loading_alive(): return
	loaded = true
	Game.notify_world_ready()


func _loading_alive() -> bool:
	return not closing and is_inside_tree() and Game.in_match and int(Game.loading_config.get("id", -1)) == int(config.id)


func _load_match_assets(cast: Array) -> bool:
	var count := 0
	for cid in cast:
		count += Game.characters[cid].pack.get("deferred", {}).size()
	var done := 0
	for cid in cast:
		var def: Dictionary = Game.characters[cid]
		for key in def.pack.get("deferred", {}).keys():
			var bytes := Content.file_bytes(def.pack, str(key))
			if bytes.is_empty():
				Game.report_loading(int(config.id), 0.5, "Loading failed", "Could not read %s/%s. Reload content and retry." % [cid, key])
				return false
			done += 1
			if done % 8 == 0:
				Game.report_loading(int(config.id), 0.5 + 0.1 * done / maxf(count, 1), "Reading " + str(def.name))
				await get_tree().process_frame
				if not _loading_alive(): return false
		for key in def.sheets:
			var rec: Dictionary = def.sheets[key]
			if int(rec.state) == Content.SHEET_IDLE:
				rec.bytes = def.pack.files[key]
				rec.erase("path")
	if not cast.is_empty():
		Content.refresh_sheets(cast)
		for cid in cast:
			var def: Dictionary = Game.characters[cid]
			if not ModelView.prepare(def.get("sprite")):
				Game.report_loading(int(config.id), 0.6, "Loading failed", "Could not load the model for " + str(def.name))
				return false
			Content.request_character(def)
		while true:
			for cid in cast:
				for rec in Game.characters[cid].sheets.values():
					if int(rec.state) == Content.SHEET_FAILED:
						Game.report_loading(int(config.id), 0.65, "Loading failed", "Could not decode %s/%s." % [cid, rec.key])
						return false
			var progress := Content.match_loading_progress(cast)
			Game.report_loading(int(config.id), 0.65 + 0.25 * progress, "Decoding and uploading champion artwork")
			if progress >= 1.0: break
			await get_tree().create_timer(0.1).timeout
			if not _loading_alive(): return false
		for cid in cast:
			if Game.characters[cid].portrait == null:
				Content.sprite_portrait(Game.characters[cid])
		done = 0
		for cid in cast:
			var def: Dictionary = Game.characters[cid]
			for key in def.pack.files:
				if str(key).get_extension().to_lower() in ["png", "webp", "jpg", "jpeg", "bmp", "svg"] and not def.sheets.has(key):
					if Content.texture(def, key) == null:
						Game.report_loading(int(config.id), 0.9, "Loading failed", "Could not decode %s/%s." % [cid, key])
						return false
				if str(key).get_extension().to_lower() in ["wav", "ogg"]:
					var sound = _load_sound(str(cid), str(key))
					if sound == null:
						Game.report_loading(int(config.id), 0.9, "Loading failed", "Could not decode %s/%s." % [cid, key])
						return false
					_sounds["%s/%s" % [cid, key]] = sound
				done += 1
				if done % 16 == 0:
					await get_tree().process_frame
					if not _loading_alive(): return false
		done = 0
		for item in Game.items.values():
			if item.icon == null:
				if ItemArtwork.texture(item) == null:
					Game.report_loading(int(config.id), 0.9, "Loading failed", "Could not prepare item artwork: " + str(item.name))
					return false
			done += 1
			if done % 16 == 0:
				Game.report_loading(int(config.id), 0.9 + 0.05 * done / maxf(Game.items.size(), 1), "Preparing item artwork")
				await get_tree().process_frame
				if not _loading_alive(): return false
	if not Tower.prepare_art(str(config.map)):
		Game.report_loading(int(config.id), 0.95, "Loading failed", "Could not prepare turret artwork.")
		return false
	return true


func _warm_match_rendering(cast: Array) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	Game.report_loading(int(config.id), 0.96, "Warming champion, minion and effect rendering")
	var warm := Node2D.new()
	unit_layer.add_child(warm)
	for cid in cast:
		var c := Champion.new()
		c.world = self
		c.puppet = true
		c.setup({"peer": 0, "team": local_team, "character": cid, "name": "", "pos": camera.global_position})
		warm.add_child(c)
		await get_tree().process_frame
		if not _loading_alive():
			warm.queue_free()
			return false
		c.queue_free()
	for team in 2:
		for kind in Minion.TYPES:
			var m := Minion.new()
			m.world = self
			m.puppet = true
			m.setup({"team": team, "type": kind, "pos": camera.global_position})
			warm.add_child(m)
			await get_tree().process_frame
			if not _loading_alive():
				warm.queue_free()
				return false
			m.queue_free()
	for effect in Vfx.LIB:
		Vfx.play(warm, effect, camera.global_position)
		await get_tree().process_frame
		if not _loading_alive():
			warm.queue_free()
			return false
	Vfx.flash(warm, camera.global_position, Color.WHITE, 32)
	Vfx.flash(warm, camera.global_position, Color.WHITE, 48, 0.25, Vfx.ring())
	Vfx.particles(warm, camera.global_position, Color.WHITE, 2, 20, 0.2, 2, Vector2.ZERO, Vector2.UP, 180, true)
	for sound in Sfx.SOUNDS:
		Sfx.stream(sound)
	await get_tree().process_frame
	if not _loading_alive():
		warm.queue_free()
		return false
	await RenderingServer.frame_post_draw
	if not _loading_alive():
		warm.queue_free()
		return false
	warm.queue_free()
	render_warmed = true
	return true


func _layer(z: int, ysort: bool) -> Node2D:
	var n := Node2D.new()
	n.z_index = z
	n.y_sort_enabled = ysort
	add_child(n)
	return n


func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)
	_set_muffle(0.0)
	if Game.world == self:
		Game.world = null


func shutdown() -> void:
	closing = true
	ended = true
	Input.set_custom_mouse_cursor(null)
	_set_muffle(0.0)
	visible = false
	if map != null:
		for child in map.get_children():
			if child is MapArt:
				child.cancel()
	if not started:
		Content.release_sprites([])
	if hud != null:
		hud.desat.material.set_shader_parameter("amount", 0.0)
		hud.desat.hide()
		hud.visible = false
	if camera != null:
		camera.enabled = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if Game.world == self:
		Game.world = null


func check_ready() -> void:
	if is_server and loaded and not closing and not started and Game.all_peers_ready():
		begin()


func begin() -> void:
	if started or not loaded or not Game.all_peers_ready():
		return
	started = true
	var pt := Time.get_ticks_usec()
	if mayhem:
		mayhem_tiers.shuffle()
	for s in map.structures:
		spawn("tower", s)
	var per_team := [0, 0]
	var start_gold := float(map.data.get("start_gold", 500.0))
	var roles := _assign_roles(config.players)
	for pid in config.players:
		var p: Dictionary = config.players[pid]
		var t := clampi(int(p.team), 0, 1)
		var off := Vector2(0, 70).rotated(per_team[t] * 2.1) if per_team[t] > 0 else Vector2.ZERO
		var gone: bool = online and pid != 1 and not bool(p.get("bot", false)) and not Game.players.has(pid)
		var role: int = roles[pid].lane
		var sums: Array = p.get("summoners", Game.default_summoners(p.character)).duplicate()
		if role < 0 and bool(p.get("bot", false)) and jungle != null and Game.summoners.has("smite") and not "smite" in sums and sums.size() == 2:
			sums[1 if sums[0] == "flash" else 0] = "smite"  # bot junglers take Smite
		var c: Champion = spawn("champion", {"peer": pid, "team": t, "character": p.character, "name": p.name,
			"gold": start_gold + float(p.get("handicaps", {}).get("start_gold", 0.0)), "handicaps": p.get("handicaps", {}), "build": p.get("build", []),
			"bot": bool(p.get("bot", false)) or gone, "difficulty": str(p.get("difficulty", "normal")),
			"pos": map.spawn_point(t) + off, "lane": role, "summoners": sums, "runes": p.get("runes", {}),
			"position": roles[pid].position})
		for k in int(map.data.get("start_level", 1)) - 1:
			c.cheat("level")
		if mayhem:
			_offer_augment(c)
		per_team[t] += 1
	for dpos in map.dummies:
		spawn("dummy", {"pos": dpos})
	for plant in map.plants:
		schedule(float(plant.first), spawn.bind("jungle_plant", plant))
	next_wave_at = map.first_wave
	if jungle != null:
		sync_jungle()
	if online:
		_rpc_begin.rpc()
	if Perf.on:
		Perf.step("match: spawned %d structures and %d champions" % [structures.size(), champions.size()], pt, Perf.take_decode())
		Perf.match_started()


## Lanes for everyone: bots with a lobby position take that role first, everyone else fills the
## map's free roles in "lane_order" (a lane listed twice is the support's). -> pid -> {lane, position}
func _assign_roles(players: Dictionary) -> Dictionary:
	var out := {}
	var order: Array = map.lane_order.duplicate() if not map.lane_order.is_empty() else range(maxi(map.lane_count(), 1))
	var slot_pos := []
	var seen := {}
	for l in order:
		var lane := int(l)
		var name := "jungle" if lane < 0 else map.lane_name(lane).to_lower()
		var p := "jungle" if lane < 0 else ("support" if seen.has(lane) else ("adc" if name.begins_with("bot") else
			("top" if name.begins_with("top") else ("mid" if name.begins_with("mid") else "auto"))))
		seen[lane] = true
		slot_pos.append(p)
	for t in 2:
		var free := range(order.size())
		var team_ids := []
		for pid in players:
			if clampi(int(players[pid].team), 0, 1) == t:
				team_ids.append(pid)
		for pid in team_ids:
			var want := BotBrain.position_name(players[pid].get("position", "auto")) if bool(players[pid].get("bot", false)) else "auto"
			if treeline != null and want in ["mid", "support"]:
				want = "adc"
			if want == "auto":
				continue
			var k := -1
			for i in free:
				if slot_pos[i] == want:
					k = i
					break
			if k < 0 and want != "jungle":
				for i in order.size():
					if slot_pos[i] == want:
						k = i   # taken twice (two bots asked for it): share the lane
						break
			if k < 0:
				continue
			free.erase(k)
			out[pid] = {"lane": int(order[k]), "position": want}
		var n := 0
		for pid in team_ids:
			if out.has(pid):
				continue
			var k: int = free.pop_front() if not free.is_empty() else posmod(n, order.size())
			n += 1
			out[pid] = {"lane": int(order[k]), "position": slot_pos[k]}
	return out


@rpc("authority", "call_remote", "reliable")
func _rpc_begin() -> void:
	started = true
	if Perf.on:
		Perf.match_started()


# ------------------------------------------------------------- entities ---

func spawn(kind: String, data: Dictionary) -> Node:
	var id := next_id
	next_id += 1
	var e := _create(kind, id, data)
	if online:
		_rpc_spawn.rpc(kind, id, data)
	return e


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn(kind: String, id: int, data: Dictionary) -> void:
	if not closing:
		_create(kind, id, data)


func _create(kind: String, id: int, data: Dictionary) -> Node:
	var e: Node
	var layer := unit_layer
	match kind:
		"champion": e = Champion.new()
		"minion": e = BaronMinion.new()
		"tower": e = Tower.new()
		"summon": e = Summon.new()
		"dummy": e = Dummy.new()
		"monster": e = Monster.new()
		"siege_herald": e = SiegeHerald.new()
		"jungle_plant": e = JunglePlant.new()
		"projectile":
			e = Projectile.new()
			layer = proj_layer
		"zone":
			e = Zone.new()
			layer = zone_layer
		"tether":
			e = Tether.new()
			layer = zone_layer
		_:
			e = Kits.new_entity(kind)   # entity kinds a character kit added
			if e == null:
				push_error("Unknown entity kind: " + kind)
				return null
	e.world = self
	e.net_id = id
	e.puppet = not is_server
	e.name = "%s_%d" % [kind, id]
	e.setup(data)
	entities[id] = e
	layer.add_child(e)
	if e is Unit:
		units.append(e)
		if e is Tower:
			structures.append(e)
		if e is Champion:
			champions[e.peer] = e
			if e.peer == local_peer:
				local_champion = e
				send_build.call_deferred()
	return e


func despawn(e: Node) -> void:
	if e == null or not is_instance_valid(e) or not entities.has(e.net_id):
		return
	var id: int = e.net_id
	_remove(id)
	if online:
		_rpc_despawn.rpc(id)


func despawn_later(e: Node, delay: float) -> void:
	schedule(delay, _despawn_id.bind(e.net_id))


func _despawn_id(id: int) -> void:
	if entities.has(id):
		despawn(entities[id])


@rpc("authority", "call_remote", "reliable")
func _rpc_despawn(id: int) -> void:
	_remove(id)


func _remove(id: int) -> void:
	var e = entities.get(id)
	if e == null:
		return
	if e is Projectile and e.target is Minion:
		e.target.pending_attacks.erase(id)
	entities.erase(id)
	if e is Unit:
		units.erase(e)
		structures.erase(e)
	removed += 1
	e.queue_free()


func schedule(delay: float, f: Callable) -> void:
	_scheduled.append([time + delay, f])


func _run_scheduled() -> void:
	if _scheduled.is_empty():
		return
	var due := []
	var keep := []
	for s in _scheduled:
		if s[0] <= time + CLOCK_EPSILON:
			due.append(s)
		else:
			keep.append(s)
	_scheduled = keep
	for s in due:
		s[1].call()


# ----------------------------------------------------------- networking ---

func _build_snapshot() -> PackedFloat32Array:
	var buf := _snapshot_header()
	for id in entities:
		var st: PackedFloat32Array = entities[id].net_state()
		buf.append(id)
		buf.append(st.size())
		buf.append_array(st)
	return buf


func _snapshot_header() -> PackedFloat32Array:
	return PackedFloat32Array([time, kills[0], kills[1], economy.objective_team,
		economy.objective_multiplier, economy.pending_team])


func _send_snapshot() -> void:
	# Split into packets below the network MTU: each one is applied on its own, so a lost
	# packet only delays those entities until the next snapshot.
	var head := _snapshot_header()
	var buf := head.duplicate()
	for id in entities:
		var st: PackedFloat32Array = entities[id].net_state()
		if buf.size() > head.size() and buf.size() + st.size() + 2 > SNAP_CHUNK:
			_rpc_snapshot.rpc(buf)
			buf = head.duplicate()
		buf.append(id)
		buf.append(st.size())
		buf.append_array(st)
	_rpc_snapshot.rpc(buf)
	for peer in champions:
		if peer == local_peer or not Game.players.has(peer):
			continue
		var buffs: Array = champions[peer].hotbar_buffs()
		if buffs != _sent_hotbar_buffs.get(peer, []):
			_sent_hotbar_buffs[peer] = buffs
			_rpc_hotbar_buffs.rpc_id(peer, buffs)
		sync_shop_state(champions[peer])


var _sent_shop_states := {}


func sync_shop_state(c: Champion) -> void:
	if not online or c.peer <= 1 or not Game.players.has(c.peer):
		return
	var state := [c.anvil_serial, c.anvil_offers.duplicate(), c.anvil_rerolled.duplicate(), c.anvil_seen.duplicate()]
	if state != _sent_shop_states.get(c.peer, []):
		_sent_shop_states[c.peer] = state
		_rpc_shop_state.rpc_id(c.peer, c.anvil_serial, c.anvil_offers, c.anvil_rerolled, c.anvil_seen)


@rpc("authority", "call_remote", "reliable")
func _rpc_shop_state(serial: int, offers: Array, refreshed: Array, seen: Array) -> void:
	if not closing and is_instance_valid(local_champion):
		local_champion.anvil_serial = serial
		local_champion.anvil_offers = offers
		local_champion.anvil_rerolled = refreshed
		local_champion.anvil_seen = seen


@rpc("authority", "call_remote", "reliable")
func _rpc_hotbar_buffs(buffs: Array) -> void:
	if not closing and is_instance_valid(local_champion):
		local_champion.remote_hotbar_buffs = buffs


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(buf: PackedFloat32Array) -> void:
	if buf.size() < 6 or closing:
		return
	time = buf[0]
	kills = [int(buf[1]), int(buf[2])]
	economy.objective_team = int(buf[3])
	economy.objective_multiplier = buf[4]
	economy.pending_team = int(buf[5])
	var i := 6
	while i + 1 < buf.size():
		var id := int(buf[i])
		var n := int(buf[i + 1])
		var e = entities.get(id)
		if e != null and i + 2 + n <= buf.size():
			e.apply_net_state(buf.slice(i + 2, i + 2 + n))
		i += 2 + n


func fx(kind: String, data: Dictionary) -> void:
	if is_server and not data.get("cosmetic", false) and (kind == "telegraph" or kind == "beam_warn"):
		_note_warn(kind, data)
	_play_fx(kind, data)
	if online and is_server:
		_pending_fx.append([kind, data])


## Host: remembers an ability cast for the bots (see bot_casts).
func note_cast(c: Champion, slot: String, recast: bool, item: String, ctx: Dictionary, cast_time: float) -> void:
	_bot_seq += 1
	while not bot_casts.is_empty() and (float(bot_casts[0].t) < time - 5.0 or bot_casts.size() > 64):
		bot_casts.pop_front()
	bot_casts.append({"id": _bot_seq, "c": c, "slot": slot, "recast": recast, "item": item, "pos": ctx.get("pos", c.global_position),
		"dir": ctx.get("dir", Vector2.RIGHT), "from": c.global_position, "target": ctx.get("target"), "t": time, "ct": cast_time})


func note_bot_warn(kind: String, data: Dictionary) -> void:
	if is_server:
		_note_warn(kind, data)


func _note_warn(kind: String, data: Dictionary) -> void:
	_bot_seq += 1
	while not bot_warns.is_empty() and (float(bot_warns[0].t) < time or bot_warns.size() > 64):
		bot_warns.pop_front()
	var w := {"id": _bot_seq, "t": time + float(data.get("dur", 0.5)), "team": int(data.get("team", 0))}
	if kind == "telegraph":
		w.merge({"kind": "circle", "pos": data.get("pos", Vector2.ZERO), "r": float(data.get("radius", 100.0))})
	else:
		w.merge({"kind": "line", "from": data.get("from", Vector2.ZERO), "to": data.get("to", Vector2.ZERO), "r": float(data.get("width", 70.0)) * 0.5})
	bot_warns.append(w)


@rpc("authority", "call_remote", "reliable")
func _rpc_fx(list: Array) -> void:
	if closing:
		return
	for f in list:
		_play_fx(f[0], f[1])


func _play_fx(kind: String, data: Dictionary) -> void:
	if not _fx_visible(kind, data):
		return
	if kind == "sound":
		_play_sound(data)
		return
	match kind:
		"notice":
			if int(data.get("peer", 0)) == local_peer:
				hud.notice(str(data.get("text", "")))
				_sfx("error", null, -12.0)
			return
		"gold":
			if int(data.get("peer", 0)) == local_peer:
				var g := Fx.new()
				g.setup("text", {"pos": Vector2(data.p) + Vector2(randf_range(-12, 12), -46), "text": "+%d" % int(data.a),
					"color": Color(1.0, 0.85, 0.25), "size": 18, "dur": 0.9})
				fx_layer.add_child(g)
				_sfx("coin", data.p, -16.0)
			return
		"cam_follow":
			if local_champion != null and int(data.get("v", 0)) == local_champion.net_id:
				_cam_follow_t = float(data.get("dur", 1.0)) if bool(data.get("on", false)) else 0.0
				_cam_follow_lead = float(data.get("lead", 0.0))
			return
		"camera":
			if local_champion != null and int(data.get("v", 0)) == local_champion.net_id:
				_cam_focus = int(data.get("t", 0))
				_cam_focus_t = float(data.get("dur", 1.0))
			return
		"buy", "rankup":
			if local_champion != null and int(data.get("v", 0)) == local_champion.net_id:
				_sfx("buy" if kind == "buy" else "pop", null, -10.0)
				if kind == "rankup":
					hud.flash_slot(str(data.get("s", "")))
			return
	if kind == "announce":
		hud.announce(str(data.text), data.get("color", Color.WHITE))
		var txt := str(data.text)
		if txt.contains("destroyed"):
			_sfx("boom", null, -2.0)
		elif txt.contains("slain") or txt.contains("died"):
			_sfx("death", null, -6.0)
		return
	if FxPlayer.play(self, kind, data):
		return
	var f := Fx.new()
	f.setup(kind, data)
	fx_layer.add_child(f)
	match kind:
		"ring":
			_sfx("pop", data.get("pos"), -16.0)
		"line", "beam":
			if not data.get("silent", false):
				_sfx("zap", data.get("from"), -12.0)
	if kind == "beam":
		Vfx.particles(fx_layer, data.to, Color(data.get("color", Color.WHITE)).lightened(0.3), 10, 260.0, 0.4, 3.0)


## Client-side delayed visual (not part of the simulation).
func schedule_visual(delay: float, f: Callable) -> void:
	get_tree().create_timer(delay, false).timeout.connect(func():
		if not closing:
			f.call()
	)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## A directional camera punch: the view jolts about `px` toward `dir` and springs back (~0.15 s).
func punch(dir: Vector2, px: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	_punch_v += dir.normalized() * px * 60.0     # a spring with w = 30/s, damping 0.6 peaks at ~1/60 of this impulse


## Bullet time for the local player: screen edges, zoom and a muffled mix follow its champion's time_warp.
func _update_slowmo(delta: float) -> void:
	var lc := local_champion
	var target := 0.0
	if lc != null and not ended and not lc.dead:
		target = clampf((1.0 - lc.time_warp) / 0.9, 0.0, 1.0)
	slowmo = move_toward(slowmo, target, delta * 6.0) if absf(slowmo - target) > 0.002 else target
	hud.set_slowmo(slowmo * 0.9)
	_set_muffle(slowmo)


## Muffles every sound (a low-pass on the Master bus, down to ~700 Hz, and a little quieter) by `k` (0-1).
func _set_muffle(k: float) -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	if _lowpass == null:
		if k <= 0.0:
			return
		_lowpass = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(bus, _lowpass)
	var idx := -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == _lowpass:
			idx = i
	if idx < 0:
		return
	if k <= 0.0:
		AudioServer.remove_bus_effect(bus, idx)
		_lowpass = null
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(float(Game.prefs.master_volume), 0.0001)))
		return
	_lowpass.cutoff_hz = lerpf(20000.0, 700.0, k * k * (3.0 - 2.0 * k))
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(float(Game.prefs.master_volume), 0.0001)) - 4.0 * k)


## Shake scaled by how close the event is to what the camera is looking at.
func shake_at(pos: Vector2, amount: float) -> void:
	var d := pos.distance_to(camera.get_screen_center_position())
	if d < 1400.0:
		shake(amount * clampf(1.3 - d / 1000.0, 0.2, 1.0))


func _sfx(sound: String, pos, volume: float, pitch := 1.0) -> void:
	if not Sfx.allow(sound):
		return
	var p: Node
	if pos is Vector2:
		var p2 := AudioStreamPlayer2D.new()
		p2.stream = Sfx.stream(sound)
		p2.volume_db = volume
		p2.pitch_scale = pitch
		p2.max_distance = 2200.0
		p2.position = pos
		p = p2
	else:
		var p1 := AudioStreamPlayer.new()
		p1.stream = Sfx.stream(sound)
		p1.volume_db = volume
		p1.pitch_scale = pitch
		p = p1
	fx_layer.add_child(p)
	p.set("bus", "Pings" if sound == "ping" else ("Announcements"
		if not (pos is Vector2) and sound in ["death", "boom", "victory", "defeat"] else "SFX"))
	p.finished.connect(p.queue_free)
	p.play()


func _play_sound(d: Dictionary) -> void:
	var key := "%s/%s" % [d.get("char", ""), d.get("file", "")]
	if not _sounds.has(key):
		_sounds[key] = _load_sound(str(d.get("char", "")), str(d.get("file", "")))
	var stream = _sounds[key]
	if stream == null:
		return
	var p := AudioStreamPlayer2D.new()
	p.bus = "SFX"
	p.stream = stream
	p.volume_db = float(d.get("volume", 0.0))
	# "pitch" scales playback speed; "pitch_var" adds a random +- fraction so repeated sounds vary.
	var pv := float(d.get("pitch_var", 0.0))
	p.pitch_scale = clampf(float(d.get("pitch", 1.0)) * (1.0 + randf_range(-pv, pv)), 0.1, 4.0)
	p.max_distance = 2500.0
	fx_layer.add_child(p)
	p.global_position = d.get("pos", Vector2.ZERO)
	p.finished.connect(p.queue_free)
	p.play()


func _load_sound(cid: String, file: String):
	var def = Game.characters.get(cid)
	if def == null or not def.pack.files.has(file):
		return null
	var bytes := Content.file_bytes(def.pack, file)
	if bytes.is_empty():
		return null
	match file.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(bytes)
		"wav":
			return AudioStreamWAV.load_from_buffer(bytes)
	return null


func send_command(cmd: String, args: Array = []) -> void:
	if is_server:
		apply_command(local_peer, cmd, args)
	else:
		_rpc_command.rpc_id(1, cmd, args)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_command(cmd: String, args: Array) -> void:
	if is_server:
		apply_command(multiplayer.get_remote_sender_id(), cmd, args)


func apply_command(pid: int, cmd: String, args: Array) -> void:
	var c: Champion = champions.get(pid)
	if c != null and started and not ended:
		if jungle != null and jungle.command(c, cmd, args):
			return
		if cmd == "ping":
			_send_team_ping(pid, c.team, args)
		elif cmd in ["augment_pick", "augment_reroll"]:
			if not _augment_command(c, cmd, args):
				fx("notice", {"peer": pid, "text": "That augment choice is no longer available."})
		else:
			c.command(cmd, args)


func _send_team_ping(pid: int, team: int, args: Array) -> void:
	if not pings.accept(pid, args, map.size, Time.get_ticks_msec()):
		return
	var kind: String = args[0]
	var at: Vector2 = args[1]
	var text: String = str(args[2]) if args.size() > 2 else ""
	var who: String = champions[pid].player_name if champions.has(pid) else ""
	var sender: Champion = champions.get(pid)
	if sender != null and not sender.is_bot:
		for ally: Champion in champions.values():
			if ally.team == team and ally.is_bot and ally.brain != null and not ally.dead:
				ally.brain.receive_ping(kind, at)
	if team == local_team:
		_receive_team_ping(kind, at, text, who, pid)
	if online:
		for peer in multiplayer.get_peers():
			var recipient: Champion = champions.get(peer)
			if recipient != null and recipient.team == team:
				_receive_team_ping.rpc_id(peer, kind, at, text, who, pid)


## A bot (host side) pings its team like a player would (rate limited the same way).
func bot_ping(c: Champion, kind: String, at: Vector2, text := "") -> void:
	if c == null or ended or not started:
		return
	_send_team_ping(c.peer, c.team, [kind, at, text] if text != "" else [kind, at])


@rpc("authority", "call_remote", "reliable")
func _receive_team_ping(kind: String, at: Vector2, text := "", who := "", peer := 0) -> void:
	if not ended and not closing and not muted_peers.has(peer):
		pings.show_ping(kind, at, text)
		_sfx("ping", null, -14.0)
		if text != "" and hud != null:
			hud.announce("%s: %s" % [who, text] if who != "" else text, World.PINGS.color(kind))


func toggle_mute(peer: int) -> void:
	if muted_peers.has(peer):
		muted_peers.erase(peer)
	else:
		muted_peers[peer] = true
	if hud != null:
		hud.notice("Player unmuted" if not muted_peers.has(peer) else "Player pings and emotes muted")


func bot_emote(c: Champion) -> void:
	if c.dead or time < float(_emote_times.get(c.peer, 0.0)):
		return
	_emote_times[c.peer] = time + 12.0
	fx("emote", {"peer": c.peer, "v": c.net_id, "team": c.team,
		"pos": c.global_position + Vector2(0, c.bar_top() - 45), "dur": 1.5, "color": Color("ffe295")})


func bot_threat_nodes() -> Dictionary:
	var frame := Engine.get_physics_frames()
	if frame != _bot_nodes_frame:
		_bot_nodes_frame = frame
		_bot_nodes = {"projectiles": proj_layer.get_children(), "zones": zone_layer.get_children()}
	return _bot_nodes


func _input(event: InputEvent) -> void:
	if not loaded or not started: return
	if _handle_scoreboard_input(event):
		get_viewport().set_input_as_handled()
	elif _handle_select_input(event, get_viewport().get_mouse_position()):
		get_viewport().set_input_as_handled()
	elif _handle_ping_input(event, get_viewport().get_mouse_position()):
		get_viewport().set_input_as_handled()


func _handle_scoreboard_input(event: InputEvent) -> bool:
	if hud == null or closing or Controls.action_of(event, Game.prefs.move_mode) != "scoreboard":
		return false
	if not event.is_pressed() and hud.scores.visible:
		hud.show_scores(false)
		return true
	if not keys_free():
		return false
	if event is InputEventWithModifiers and (event.alt_pressed or event.meta_pressed):
		return false
	if event.is_pressed() and not event.is_echo():
		hud.show_scores(true)
	return true


## The first ability slot of the local champion with a "select" block (its variants: Link's gadgets).
func select_slot() -> String:
	var c := local_champion
	if c == null:
		return ""
	for s in Champion.SLOTS:
		if not c.select_order(s).is_empty():
			return s
	return ""


## The variant wheel: hold the select key to open it at the cursor, flick toward a variant and let go.
## A quick tap swaps back to the previous variant; while it is open the mouse wheel cycles and the
## number keys 1-9 pick directly.
func _handle_select_input(event: InputEvent, mouse: Vector2) -> bool:
	if not started or ended or closing:
		return false
	var action := Controls.action_of(event, Game.prefs.move_mode)
	if select_wheel.is_empty():
		if action != "ability_select" or not event.is_pressed() or event.is_echo() or not keys_free() or hud.shop_open():
			return false
		var slot := select_slot()
		if slot == "":
			return false
		select_wheel = {"slot": slot, "origin": mouse, "t": _now()}
		return true
	var slot: String = select_wheel.slot
	var order := local_champion.select_order(slot) if local_champion != null else []
	if order.is_empty():
		select_wheel = {}
		return false
	if action == "ability_select" and not event.is_pressed():
		var picked := select_wheel_pick(mouse)
		if picked != "":
			send_command("select_variant", [slot, picked])
		elif _now() - float(select_wheel.t) < 0.25:
			send_command("select_variant", [slot, "@prev"])
		select_wheel = {}
		return true
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				send_command("select_variant", [slot, "@back" if event.button_index == MOUSE_BUTTON_WHEEL_UP else "@next"])
				select_wheel.t = -100.0   # used the wheel: letting go doesn't count as a tap
				return true
			MOUSE_BUTTON_RIGHT:
				select_wheel = {}
				return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			select_wheel = {}
			return true
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < mini(order.size(), 9):
			send_command("select_variant", [slot, order[n]])
			select_wheel = {}
			return true
	return event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]


## The variant the cursor points at on the open wheel ("" while it is still near the middle).
func select_wheel_pick(mouse: Vector2) -> String:
	if select_wheel.is_empty() or local_champion == null:
		return ""
	var order := local_champion.select_order(str(select_wheel.slot))
	var offset: Vector2 = mouse - Vector2(select_wheel.origin)
	if order.is_empty() or offset.length_squared() < 28.0 * 28.0:
		return ""
	return order[posmod(roundi((offset.angle() + PI * 0.5) * order.size() / TAU), order.size())]


func _handle_ping_input(event: InputEvent, mouse: Vector2) -> bool:
	if not started or ended or closing:
		return false
	if not keys_free() or hud.shop_open():
		pings.cancel()
		return false
	if event.is_echo():
		return false
	var action := Controls.action_of(event, Game.prefs.move_mode)
	if pings.open_action != "":
		if action == pings.open_action and not event.is_pressed():
			send_command("ping", [pings.selection(mouse), pings.anchor])
			pings.cancel()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			pings.cancel()
			rmb_held = false
		elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			pings.cancel()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pass
		else:
			return false
	elif event.is_pressed() and action in ["ping", "ping_retreat", "ping_vision"]:
		var mm := hud.minimap.get_global_rect()
		var at := (mouse - mm.position) / mm.size * map.size if mm.has_point(mouse) else get_canvas_transform().affine_inverse() * mouse
		if not Rect2(Vector2.ZERO, map.size).has_point(at):
			return false
		if action == "ping_retreat":
			send_command("ping", ["retreat", at])
		else:
			pings.open_action = action
			pings.origin = mouse
			pings.anchor = at
	else:
		return false
	return true


func on_peer_left(id: int, pname: String) -> void:
	_sent_shop_states.erase(id)
	_sent_hotbar_buffs.erase(id)
	if not started:
		check_ready()
		return
	var c = champions.get(id)
	if c != null:
		c.is_bot = true
	fx("announce", {"text": "%s left the game - a bot takes over" % pname, "color": Color(1, 0.8, 0.4)})


func _offer_augment(c: Champion) -> void:
	var round_index := c.augments.size()
	if not is_server or not mayhem or not c.augment_offers.is_empty() \
			or round_index >= Game.Mayhem.LEVELS.size() or c.level < Game.Mayhem.LEVELS[round_index]:
		return
	c.augment_tier = mayhem_tiers[round_index]
	c.augment_offers = Game.Mayhem.draw_augments(c.augment_tier, 3, c.augments)
	c.augment_seen = c.augment_offers.duplicate()
	c.augment_rerolled = [false, false, false]
	if not c.is_bot:
		_sync_augments(c)


func _augment_command(c: Champion, cmd: String, args: Array) -> bool:
	if not mayhem or c.is_bot or args.size() != 3 or not args[0] is int \
			or not args[1] is int or not args[2] is String or args[0] != c.augments.size():
		return false
	var slot: int = args[1]
	if slot < 0 or slot >= c.augment_offers.size() or args[2] != c.augment_offers[slot]:
		return false
	if cmd == "augment_pick":
		_pick_augment(c, c.augment_offers[slot])
		return true
	if c.augment_rerolled[slot]:
		return false
	var draw: Array = Game.Mayhem.draw_augments(c.augment_tier, 1, c.augments + c.augment_seen)
	if draw.is_empty():
		return false
	c.augment_offers[slot] = draw[0]
	c.augment_seen.append(draw[0])
	c.augment_rerolled[slot] = true
	_sync_augments(c)
	return true


func _pick_augment(c: Champion, id: String) -> void:
	c.augments.append(id)
	c.augment_offers.clear()
	c.augment_rerolled.clear()
	c.augment_tier = -1
	c._rebuild_triggers()
	c.recompute_stats()
	_sync_augments(c)
	_offer_augment(c)


func _sync_augments(c: Champion) -> void:
	if online and c.peer > 1 and Game.players.has(c.peer):
		_rpc_augments.rpc_id(c.peer, c.augments, c.augment_offers, c.augment_rerolled, c.augment_tier)


@rpc("authority", "call_remote", "reliable")
func _rpc_augments(chosen: Array, offers: Array, rerolled: Array, tier: int) -> void:
	if mayhem and not closing and local_champion != null:
		local_champion.augments = chosen
		local_champion.augment_offers = offers
		local_champion.augment_rerolled = rerolled
		local_champion.augment_tier = tier


# ------------------------------------------------------------ game rules ---

func _physics_process(delta: float) -> void:
	if not is_server:
		return
	if not Perf.on:
		_simulate(delta)
		return
	var t0 := Time.get_ticks_usec()
	_simulate(delta)
	Perf.sim(&"world rules", t0)


func _simulate(delta: float) -> void:
	if not started:
		return
	if ended:
		return
	time += delta
	_run_scheduled()
	_waves()
	_fountain(delta)
	_trickle(delta)
	economy.tick()
	if aram:
		_tick_aram()
	if jungle != null:
		jungle.tick(delta)
	if treeline != null:
		treeline.tick(delta)
	_frame += 1
	if online and _frame % SNAP_EVERY == 0:
		var pt := Time.get_ticks_usec() if Perf.on else 0
		_send_snapshot()
		if not _pending_fx.is_empty():
			_rpc_fx.rpc(_pending_fx)
			_pending_fx = []
		if Perf.on:
			Perf.sim(&">snapshot", pt)


func _waves() -> void:
	if map.lane_count() == 0 or time + CLOCK_EPSILON < next_wave_at:
		return
	var wave_at := next_wave_at
	wave_count += 1
	next_wave_at = map.first_wave + wave_count * map.wave_interval
	var upgrades := floori((wave_count - 1) / 3.0)
	for team in 2:
		for li in map.lane_count():
			var types := _wave_types(team, li)
			var start: Vector2 = map.lane(team, li)[0]
			for k in types.size():
				var delay := wave_at + k * 0.792 - time
				if delay <= CLOCK_EPSILON:
					_spawn_minion(team, li, types[k], start, upgrades)
				else:
					schedule(delay, _spawn_minion.bind(team, li, types[k], start, upgrades))


func _wave_types(team: int, lane: int) -> Array[String]:
	var types: Array[String] = []
	for k in map.wave_melee:
		types.append("melee")
	if aram or map.rift_waves:
		var down := 0
		var total := 0
		var lane_down := false
		for s in structures:
			if s.team == 1 - team and s.is_inhibitor:
				total += 1
				if s.dead:
					down += 1
					lane_down = lane_down or s.lane == lane
		var siege_every := (3 if time < 480.0 else 2) if aram else (3 if time < 900.0 else (2 if time < 1500.0 else 1))
		if lane_down:
			types.append("super")
			if total > 1 and down == total:
				types.append("super")
		elif wave_count % siege_every == 0:
			types.append("siege")
	for k in map.wave_ranged:
		types.append("ranged")
	return types


func _spawn_minion(team: int, li: int, type: String, pos: Vector2, upgrades: int) -> void:
	if not ended:
		spawn("minion", {"team": team, "lane": li, "type": type, "pos": pos, "upgrades": upgrades})


func _fountain(delta: float) -> void:
	_fountain_t -= delta
	if _fountain_t > 0.0:
		return
	_fountain_t = 0.25
	for c in champions.values():
		if c.dead:
			continue
		for t in 2:
			if c.global_position.distance_to(map.spawn_point(t)) > map.fountain_radius:
				continue
			if c.team == t:
				if not aram and (c.sion == null or c.sion.form != SionKit.ZOMBIE):
					c.heal(c.stats.max_hp * 0.07, null, false)
					c.restore_mana(c.stats.max_mana * 0.07)
			elif map.lane_count() > 0:
				c.take_damage(300.0, null, "true", {"vfx": "star", "col": Game.TEAM_COLORS[t]})
				fx("beam", {"from": map.spawn_point(t), "to": c.global_position, "color": Game.TEAM_COLORS[t], "width": 18.0})


func _trickle(delta: float) -> void:
	_trickle_t += delta
	if _trickle_t >= 1.0:
		_trickle_t -= 1.0
		var g := float(map.data.get("gold_per_second", PASSIVE_GOLD)) if time >= float(map.data.get("gold_start", PASSIVE_GOLD_START)) else 0.0
		for c in champions.values():
			economy.gold_earned(c, g * (1.0 + c.gold_gain), "passive")
			c.gold += g * (1.0 + c.gold_gain)
			if aram:
				c.gain_xp(24.0)


func _tick_aram() -> void:
	for c: Champion in champions.values():
		if not c.dead and not c.aram_shop_locked and not c.in_base_shop_range():
			c.aram_shop_locked = true
		if mayhem:
			_offer_augment(c)
			if c.is_bot and not c.augment_offers.is_empty():
				_pick_augment(c, Game.Mayhem.bot_pick(c.augment_offers, Champion.role_of(c.def)))
	for i in relic_positions.size():
		if time < relic_ready[i]:
			continue
		var pos := relic_positions[i]
		for c: Champion in champions.values():
			if c.dead or c.global_position.distance_to(pos) > 85.0:
				continue
			if c.hp >= c.stats.max_hp and c.mana >= c.stats.max_mana:
				continue
			c.heal(c.stats.max_hp * 0.08)
			c.restore_mana(c.stats.max_mana * 0.08)
			relic_ready[i] = time + RELIC_RESPAWN
			if online:
				_rpc_relic_ready.rpc(i, relic_ready[i])
			fx("telegraph", {"pos": pos, "radius": 460.0, "dur": 2.0, "color": RELIC_COLOR, "cosmetic": true})
			schedule(2.0, _heal_relic.bind(pos))
			break


func _heal_relic(pos: Vector2) -> void:
	for c: Champion in champions.values():
		if not c.dead and c.global_position.distance_to(pos) <= 460.0:
			c.heal((c.stats.max_hp - c.hp) * 0.25)
			c.restore_mana((c.stats.max_mana - c.mana) * 0.25)
	fx("ring", {"pos": pos, "radius": 460.0, "color": RELIC_COLOR})


func _draw_relics(canvas: CanvasItem) -> void:
	for i in relic_positions.size():
		var p := relic_positions[i]
		var active := started and time >= relic_ready[i]
		var c := RELIC_COLOR if active else Color(0.35, 0.45, 0.45, 0.65)
		canvas.draw_circle(p, 32.0, Color(c, 0.25))
		canvas.draw_arc(p, 32.0, 0.0, TAU, 24, c, 3.0, true)
		if active:
			canvas.draw_line(p - Vector2(16, 0), p + Vector2(16, 0), c, 5.0, true)
			canvas.draw_line(p - Vector2(0, 16), p + Vector2(0, 16), c, 5.0, true)


@rpc("authority", "call_remote", "reliable")
func _rpc_relic_ready(index: int, ready_at: float) -> void:
	if not closing and index >= 0 and index < relic_ready.size():
		relic_ready[index] = ready_at


## Practice matches normally allow F1-F4 cheats.
func cheats_allowed() -> bool:
	return not aram and (not online or bool(map.data.get("cheats", false)))


## The world-space area the camera shows this frame; units outside it skip redrawing (see Unit._process).
var _view_frame := -1
var _view_rect := Rect2()


func on_screen(p: Vector2, margin: float) -> bool:
	var f := Engine.get_process_frames()
	if f != _view_frame:
		_view_frame = f
		if camera == null or not is_inside_tree():
			_view_rect = Rect2(-1e9, -1e9, 2e9, 2e9)
		else:
			var size := get_viewport_rect().size / camera.zoom
			_view_rect = Rect2(camera.get_screen_center_position() - size * 0.5, size)
	return _view_rect.grow(margin).has_point(p)


## Units that push each other apart, bucketed into a grid once per physics tick (see Unit._separate).
const SEP_CELL := 128.0
var _sep_frame := -1
var _sep_grid := {}
var _sep_max_r := 0.0


func separation_grid() -> Dictionary:
	var f := Engine.get_physics_frames()
	if f != _sep_frame:
		_sep_frame = f
		_sep_grid.clear()
		_sep_max_r = 0.0
		for u in units:
			if u.dead or not u.separate or u.stats.get("ghost", 0.0) > 0.0:
				continue
			var r: float = u.pathing_radius()
			_sep_max_r = maxf(_sep_max_r, r)
			var c := Vector2i(floori(u.global_position.x / SEP_CELL), floori(u.global_position.y / SEP_CELL))
			if _sep_grid.has(c):
				_sep_grid[c].append(u)
			else:
				_sep_grid[c] = [u]
	return _sep_grid


## Whether `u` can be seen by `viewer_team` (fog of war and stealth).
func can_see(u: Unit, viewer_team: int) -> bool:
	if u.team == viewer_team:
		return true
	if fog != null and fog.enabled:
		return fog.sees(u, viewer_team)
	if viewer_team <= 1 and u.flags & (Unit.F_REVEAL0 << viewer_team):
		return true
	if u.flags & Unit.F_STEALTH and not _revealed(u, viewer_team):
		return false
	return true


## Whether an effect at this spot should be shown to the local player (fog of war).
func _fx_visible(kind: String, data: Dictionary) -> bool:
	if kind == "emote" and muted_peers.has(int(data.get("peer", 0))):
		return false
	# "only_team": only that team sees it (e.g. a stealthed champion's blink). "always": everyone sees it,
	# even through fog of war (Sniff's Bane circle).
	if data.has("only_team") and int(data.only_team) != local_team:
		return false
	if data.get("always", false):
		return true
	if fog == null or not fog.enabled or ended or kind in ["kill", "announce", "notice", "gold", "buy", "rankup", "click"]:
		return true
	if kind == "sight" and int(data.get("team", -1)) == local_team:
		return true
	var attached := false
	var attached_visible := false
	for k in ["s", "v"]:
		var id = data.get(k)
		if (id is int or id is float) and int(id) != 0:
			var e = entities.get(int(id))
			if e is Unit:
				attached = true
				attached_visible = attached_visible or can_see(e, local_team)
	if kind == "emote" and attached and not attached_visible:
		return false
	var any := false
	for k in ["p", "pos", "from", "to"]:
		var v = data.get(k)
		if v is Vector2:
			any = true
			if fog.point_visible(v, local_team):
				return true
	return not any and (attached_visible or not attached)


## Stealthed units are revealed when an enemy champion is very close; stealthed wards only by
## true sight (an enemy Control Ward that sees them).
func _revealed(u: Unit, viewer_team: int) -> bool:
	if u.is_ward:
		for w in units:
			if w.team == viewer_team and w.reveal and not w.dead and w.global_position.distance_to(u.global_position) <= float(w.stats.get("vision", 0.0)) + u.radius:
				return true
		return false
	for c in champions.values():
		if c.team == viewer_team and not c.dead and c.global_position.distance_to(u.global_position) < 250.0:
			return true
	return false


func respawn_time(level: int) -> float:
	if treeline != null:
		var lv := clampi(level, 1, 18)
		var base := 4.0 + 2.0 * lv if lv <= 6 else (21.0 if lv == 7 else 7.5 + 2.5 * lv)
		var factor := minf(maxf(floorf((time - 900.0) / 30.0), 0.0), 30.0) * 0.00425
		factor += minf(maxf(floorf((time - 1800.0) / 30.0), 0.0), 30.0) * 0.003
		factor += maxf(floorf((time - 2700.0) / 30.0), 0.0) * 0.0145
		return base * (1.0 + minf(factor, 0.5))
	return 3.0 if map.lane_count() == 0 else 4.0 + 1.25 * level


## Average champion level of the match (ward trinket timings scale with it, like League).
func average_level() -> float:
	var total := 0.0
	for c in champions.values():
		total += c.level
	return total / maxf(champions.size(), 1.0)


func is_protected(t: Tower) -> bool:
	var has_inhibitors := false
	var down := false
	var nexus_turret_alive := false
	for s in structures:
		if s.team != t.team:
			continue
		if s.is_inhibitor:
			has_inhibitors = true
			down = down or s.dead
		elif s.is_nexus_turret and not s.dead:
			nexus_turret_alive = true
	if t.is_nexus_turret:
		return has_inhibitors and not down
	if t.is_nexus and has_inhibitors:
		return not down or nexus_turret_alive
	if t.is_nexus:
		var lanes_total := {}
		var lanes_alive := {}
		for s in structures:
			if s.team == t.team and not s.is_nexus and not s.is_nexus_turret:
				lanes_total[s.lane] = true
				if not s.dead:
					lanes_alive[s.lane] = true
		for l in lanes_total:
			if not lanes_alive.has(l):
				return false
		return not lanes_total.is_empty()
	for s in structures:
		if s.team == t.team and not s.is_nexus and not s.is_inhibitor and not s.is_nexus_turret and s.lane == t.lane and s.order < t.order and not s.dead:
			return true
	return false


func on_damage(victim: Unit, amount: float, src, dtype: String, hit := {}) -> void:
	if victim.is_champion and amount > 0.0:
		for owner in champions.values():
			if owner.dead or owner.team == victim.team or not owner.prismatic_owned.has("hemomancers_helm"):
				continue
			if owner.stats.lifesteal + owner.stats.omnivamp >= 0.3 - 0.00001 and owner.global_position.distance_to(victim.global_position) <= 525.0:
				owner.heal(amount * 0.08, owner)
	if jungle != null and amount > 0.0:
		jungle.on_damage(victim, src, hit, amount)
	if treeline != null and amount > 0.0:
		TreelineItems.shared_damage(self, victim, src, amount, hit)
	if victim is Minion and is_instance_valid(src) and amount > 0.0:
		var credit := Unit._credit_of(src)
		if credit is Champion:
			victim.note_damage(credit)
	if victim is Tower and amount > 0.0:
		victim.update_plates(Unit._credit_of(src) if is_instance_valid(src) else null)
	if Game.debug_log:
		var fl := PackedStringArray()
		for k in ["attack", "crit", "onhit", "dot", "aoe", "proc", "raw"]:
			if hit.get(k, false):
				fl.append(k)
		if str(hit.get("ability", "")) != "":
			fl.append("ab:" + str(hit.ability))
		if str(hit.get("item", "")) != "":
			fl.append("item:" + str(hit.item))
		print("[dmg] t=%.2f %s -> %s %.1f %s %s" % [time, src.display_name if src != null else "-", victim.display_name, amount, dtype, " ".join(fl)])
	# hit.absorbed: the part of the hit a kit took elsewhere (Yareli's Merulina); the number over the victim is the rest.
	var shown := amount - float(hit.get("absorbed", 0.0))
	if shown >= 1.0:
		var d := {"p": victim.global_position, "v": victim.net_id, "a": shown, "t": dtype, "x": str(hit.get("vfx", "spark")),
			"c": hit.get("col", Color.WHITE), "r": float(hit.get("dir", randf() * TAU)), "s": src.net_id if src != null else 0,
			"crit": bool(hit.get("crit", false))}
		if hit.has("kn"):
			d.kn = float(hit.kn)     # px the victim's sprite is shoved
		if hit.has("im"):
			d.im = str(hit.im)       # impact effect at the point of contact
		fx("hit", d)
	if src is Champion and victim.is_champion:
		if src.team != victim.team:
			src.last_champion_damage_at = time
		# hit.by: the unit that physically landed a hit credited to a champion (Lilly's zombies): towers go for it.
		var body = hit.get("by")
		var culprit: Unit = body if body is Unit and is_instance_valid(body) and not body.dead else src
		for t in structures:
			if t.team == victim.team and t.global_position.distance_to(victim.global_position) < t.stats.attack_range + 300.0:
				t.aggro(culprit)
	# Basic attacks and targeted spells (not skillshots or areas) call nearby minions for help.
	if src != null and src.is_champion and victim.team != src.team and (hit.get("attack", false) or hit.get("targeted", false)):
		src.aggro_target_id = victim.net_id
		src.aggro_time = time


## Basic attacks reveal their attacker to the target's team, even outside brush.
## Champions in brush also give themselves away when attacking neutral units or casting hostile targeted spells.
func combat_reveal(src: Unit, target: Unit, basic_attack := false) -> void:
	if not is_server or src.is_structure or (target != null and target.team == src.team):
		return
	var from_brush := fog != null and fog.enabled and fog.in_brush(src)
	var viewer_team: int
	if basic_attack and target != null and target.team in [0, 1]:
		viewer_team = target.team
	elif from_brush and src.is_champion and src.team in [0, 1]:
		viewer_team = 1 - src.team
	else:
		return
	var duration := float(map.data.get("brush_reveal", COMBAT_REVEAL)) if from_brush else COMBAT_REVEAL
	if duration > 0.0:
		src.add_status({"type": "reveal", "team": viewer_team, "time": duration, "keep_longer": true}, src, "combat_reveal_%d" % viewer_team)


func on_unit_died(u: Unit, killer) -> void:
	# Character kits can watch every death ("unit_died" hook, e.g. Sniff's takedown and mark stacks).
	# The victim's marks and damagers are still there at this point.
	for ch in champions.values():
		if ch.hooks.has("unit_died"):
			ch.hooks.unit_died.call(ch, u, killer)
	if u is Minion or u is Monster:
		for ch in champions.values():
			if ch.team != u.team and not ch.dead and ch.rune_state != null and ch.rune_state.has(8451) and ch.global_position.distance_to(u.global_position) <= 1400:
				ch.rune_state.count("growth")
		var killer_team: int = killer.team if is_instance_valid(killer) and killer is Unit else -1
		for ch in champions.values():
			if ch.team == killer_team and ch.team != u.team and not ch.dead and ch.rune_state != null \
					and ch.rune_state.has(6262) and ch.global_position.distance_to(u.global_position) <= 1400:
				ch.rune_state.strength_of_ages(u)
	var credit = killer
	if is_instance_valid(credit) and credit is Summon and is_instance_valid(credit.owner_unit):
		credit = credit.owner_unit
	if u is Champion:
		var ck = credit if is_instance_valid(credit) and credit is Champion and credit.team != u.team else null
		if ck == null and is_instance_valid(u.last_champion_hit) and time - u.last_champion_hit_time <= MatchEconomy.CREDIT_TIME and u.last_champion_hit.team != u.team:
			ck = u.last_champion_hit
		if ck != null and u.team <= 1:
			kills[1 - u.team] += 1
		var helpers := []
		for id in u.damagers:
			var h = entities.get(id)
			if ck != null and h is Champion and h != ck and h.team != u.team and time - float(u.damagers[id]) <= MatchEconomy.CREDIT_TIME:
				helpers.append(h)
		if ck != null:
			for contributor: Champion in [ck] + helpers.duplicate():
				for id in contributor.supporters:
					var h = entities.get(id)
					if h is Champion and h != ck and h.team == ck.team and not helpers.has(h) \
							and time - float(contributor.supporters[id]) <= MatchEconomy.CREDIT_TIME:
						helpers.append(h)
		# Killed by a teammate's friendly fire (Ava): an execution. Nobody but a recent enemy gets credit.
		var ally_exec = credit if is_instance_valid(credit) and credit is Champion and credit.team == u.team and credit != u else null
		if ally_exec != null and ally_exec.hooks.has("ally_kill"):
			ally_exec.hooks.ally_kill.call(ally_exec, u)
		if ck != null:
			ck.kills += 1
			economy.champion_killed(u, ck, helpers)
			ck.on_kill(u)
			ck.on_takedown(u, false)
			if ck.is_bot:
				bot_emote(ck)
			if jungle != null:
				jungle.transfer_buffs(u, ck)
		for h in helpers:
			h.on_takedown(u, true)
		var killer_kind := ""
		if ck == null and is_instance_valid(killer):
			killer_kind = "tower" if killer is Tower else ("minion" if killer is Minion else ("monster" if killer is Monster else ""))
		fx("kill", {"k": ck.net_id if ck != null else 0, "v": u.net_id, "a": helpers.map(func(h): return h.net_id),
			"kk": "champion" if ck != null else killer_kind, "kt": ck.team if ck != null else (killer.team if is_instance_valid(killer) else 2),
			"x": ally_exec.net_id if ally_exec != null else 0})
		if ck != null or (is_instance_valid(killer) and (killer is Minion or killer is Tower) and killer.team != u.team):
			_give_champion_xp(u, ck, helpers)
	else:
		if u is Minion:
			_minion_gold(u, credit)
		if is_instance_valid(credit) and credit is Champion and credit.team != u.team:
			if u.gold_value > 0.0 and not (u is Minion):
				credit.add_gold(u.gold_value, u.global_position, "farm" if u is Monster else "other")
			credit.on_kill(u)
			if treeline != null:
				treeline.on_kill(credit, u)
				TreelineItems.on_kill(credit, u)
		if u is Monster:
			if is_instance_valid(credit) and credit is Champion and u.xp_value > 0.0:
				if not u.epic:
					credit.gain_xp(u.xp_value)
				elif bool(map.data.get("historical_economy", false)):
					economy.epic_experience(u, credit.team)
				else:
					_give_xp(u.global_position, 1 - credit.team, u.xp_value, credit)
				economy.claim_objective(u, credit.team)
			if jungle != null:
				jungle.on_monster_died(u, credit)
		elif u.xp_value > 0.0:
			_give_xp(u.global_position, u.team, u.xp_value,
				credit if credit is Champion and credit.team != u.team else null, u is Minion)
	if treeline != null:
		treeline.on_death(u, credit)
	if u is Tower:
		fx("announce", {"text": "%s %s destroyed!" % [Game.TEAM_NAMES[u.team], u.display_name], "color": Game.TEAM_COLORS[1 - u.team]})
		if u.is_inhibitor:
			return
		economy.tower_destroyed(u, credit)
		if not u.is_nexus:
			fx("kill", {"k": 0, "v": u.net_id, "tower": true, "t": u.team})
		if u.is_nexus:
			end_match(1 - u.team)


func _give_xp(pos: Vector2, victim_team: int, amount: float, killer, lane_minion := false) -> void:
	var near := []
	for c in champions.values():
		if c.team != victim_team and not c.dead and c.global_position.distance_to(pos) <= XP_RANGE:
			near.append(c)
	if killer != null and not near.has(killer):
		near.append(killer)
	if near.is_empty():
		return
	var total_multiplier := 1.0 + 0.2 * (near.size() - 1)
	if lane_minion:
		total_multiplier = SHARED_MINION_XP_MULTIPLIER if near.size() > 1 else MINION_XP_MULTIPLIER
		if treeline != null:
			total_multiplier = 1.2 if near.size() > 1 else 1.0
	var share := amount * total_multiplier / near.size()
	for c in near:
		c.gain_xp(share)


func _minion_gold(u: Minion, killer) -> void:
	if killer is Champion and killer.team != u.team:
		killer.add_gold(u.gold_value, u.global_position, "farm")
		return
	if treeline != null:
		return
	var assistant := u.assist_candidate()
	if assistant != null:
		assistant.add_gold(u.gold_value * 0.9, u.global_position, "farm")
		return
	var recipients: Array[Champion] = []
	for c: Champion in champions.values():
		var radius := maxf(700.0, float(c.stats.attack_range) + 100.0)
		if c.team == 1 - u.team and not c.dead and c.global_position.distance_to(u.global_position) <= radius:
			recipients.append(c)
	for c in recipients:
		c.add_gold(u.gold_value * 0.5 / recipients.size(), u.global_position, "farm")


func _give_champion_xp(victim: Champion, killer, helpers: Array) -> void:
	var recipients: Array[Champion] = []
	for c: Champion in champions.values():
		if c.team != 1 - victim.team:
			continue
		if c == killer or helpers.has(c) or ((not c.dead or time - c.death_time <= 10.0) \
				and c.global_position.distance_to(victim.global_position) <= CHAMPION_XP_RANGE):
			recipients.append(c)
	var amount: float = MatchEconomy.KILL_XP[clampi(victim.level - 1, 0, 17)]
	var shared := 1.0 if recipients.size() == 1 or victim.level >= 9 else (0.82 if victim.level >= 7 else 0.666)
	var victim_level := victim.level + victim.xp / victim.xp_to_next()
	for c in recipients:
		var difference := victim_level - c.level - c.xp / c.xp_to_next()
		var multiplier := maxf(0.4, 1.0 + difference * 0.16) if absf(difference) >= 1.0 else 1.0
		c.gain_xp(amount * shared * multiplier / recipients.size())


func end_match(win_team: int) -> void:
	if ended:
		return
	_finish(win_team)
	if online:
		_rpc_end.rpc(win_team, _build_snapshot())


## Host: sends camp timers and the Dragon state to the clients (HUD/minimap).
func sync_jungle() -> void:
	if online and is_server and jungle != null:
		_rpc_jungle.rpc(jungle.state())


@rpc("authority", "call_remote", "reliable")
func _rpc_jungle(s: Dictionary) -> void:
	if jungle != null and not closing:
		jungle.apply_state(s)


@rpc("authority", "call_remote", "reliable")
func _rpc_end(t: int, final_state: PackedFloat32Array) -> void:
	if closing:
		return
	_rpc_snapshot(final_state)
	_finish(t)


func _finish(t: int) -> void:
	ended = true
	winner = t
	aim_slot = ""
	hud.show_end(t)


# ---------------------------------------------------------------- queries ---

static func team_matches(team: int, other: int, affects: String) -> bool:
	match affects:
		"allies":
			return other == team
		"all":
			return true
	return other != team


## Units in a circle (abilities). Wards are skipped unless `wards` is true.
func query(center: Vector2, r: float, team: int, affects := "enemies", structs := false, wards := false) -> Array:
	var out := []
	for u in units:
		if u.dead or u is JunglePlant or not u.targetable() or (u.is_structure and not structs) or (u.is_ward and not wards) or not team_matches(team, u.team, affects):
			continue
		if u.global_position.distance_to(center) <= r + u.radius:
			out.append(u)
	return out


func query_line(a: Vector2, b: Vector2, half_w: float, team: int, affects := "enemies", structs := false, wards := false) -> Array:
	var out := []
	for u in units:
		if u.dead or u is JunglePlant or not u.targetable() or (u.is_structure and not structs) or (u.is_ward and not wards) or not team_matches(team, u.team, affects):
			continue
		if Geometry2D.get_closest_point_to_segment(u.global_position, a, b).distance_to(u.global_position) <= half_w + u.radius:
			out.append(u)
	return out


## Closest visible enemy. `neutral` = false skips jungle monsters (pets don't start camps).
func nearest_enemy(pos: Vector2, team: int, max_d: float, champs_only := false, structs := false, neutral := true) -> Unit:
	var best: Unit = null
	var bd := max_d
	for u in units:
		if u.team == team or u.dead or u is JunglePlant or not u.targetable() or (u.is_structure and not structs) or (champs_only and not u.is_champion):
			continue
		if not neutral and u is Monster:
			continue
		if not can_see(u, team):
			continue
		var d: float = u.global_position.distance_to(pos) - u.radius
		if d <= bd:
			bd = d
			best = u
	return best


## Unit under/near a point. enemy=true picks enemies of `team`, otherwise allies. `attack_only`
## skips protected structures and includes jungle plants (direct basic-attack clicks).
func pick_unit(pos: Vector2, team: int, enemy: bool, tolerance: float, structs := true, champs_only := false, attack_only := false) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in units:
		if u.dead or not u.targetable() or (u.is_structure and not structs) or (u.team != team) != enemy or (champs_only and not u.is_champion):
			continue
		if u is JunglePlant and not attack_only:
			continue
		if enemy and not can_see(u, team):
			continue
		if attack_only and u.is_structure and u.is_protected():
			continue
		# Clicks land anywhere on the body: the distance is to a line from the feet up to near the health bar
		# (the sprite stands on its position), not only to the feet.
		var body_top: Vector2 = u.global_position + Vector2(0, minf(u.bar_top() * 0.85, -u.radius * 0.5))
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(pos, u.global_position, body_top)
		var d: float = near.distance_to(pos) - u.selection_radius()
		if d <= tolerance and d < bd:
			bd = d
			best = u
	return best


## The champion under/near a point, of either team: allies (and yourself) always, enemies only while
## `team` can see them ("champion" targeting).
func pick_champion(pos: Vector2, team: int, tolerance: float) -> Unit:
	var best: Unit = null
	var bd := INF
	for c in champions.values():
		if c.dead or not c.targetable() or (c.team != team and not can_see(c, team)):
			continue
		var d: float = c.global_position.distance_to(pos) - c.selection_radius()
		if d <= tolerance and d < bd:
			bd = d
			best = c
	return best


# ------------------------------------------------------- input & camera ---

func _unhandled_input(event: InputEvent) -> void:
	if not loaded or not started: return
	if hud != null and hud.modal_open():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					cam_zoom = clampf(cam_zoom * 1.1, 0.45, 1.8)
				return
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					cam_zoom = clampf(cam_zoom / 1.1, 0.45, 1.8)
				return
			MOUSE_BUTTON_RIGHT:
				if dematerializer_armed and mb.pressed:
					dematerializer_armed = false
					return
				if action_mode():
					# Action controls: hold to aim at the cursor yourself (like Genshin's aim mode).
					if mb.pressed:
						if aim_slot != "":
							aim_slot = ""
						else:
							aiming = true
					return
				rmb_held = mb.pressed
				if mb.pressed:
					if aim_slot != "":
						aim_slot = ""
						return
					amove_armed = false
					_right_click(true)
				return
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					var click_world := get_canvas_transform().affine_inverse() * mb.position
					if dematerializer_armed:
						dematerializer_armed = false
						var target := pick_unit(click_world, local_team, true, 12.0, false)
						if target is Minion:
							send_command("rune", ["dematerialize", target.net_id])
						return
					var cc = local_champion.hooks.get("click_cast") if local_champion != null else null
					var click_slot: String = str(cc.call(local_champion)) if aim_slot == "" and cc is Callable else ""
					if click_slot != "":
						_cast(click_slot, click_world)
					elif aim_slot != "":
						_cast(aim_slot, click_world)
						aim_slot = ""
					elif action_mode() and not amove_armed:
						_action_attack_press(click_world)
					elif amove_armed or Game.prefs.move_mode == "wasd":
						if amove_armed:
							amove_armed = false
							attack_move(click_world)
						else:
							var target := pick_unit(click_world, local_team, true, 14.0, true, target_champions_only(), true)
							if target != null:
								send_command("attack", [target.net_id])
							else:
								inspect_at(click_world)
					else:
						inspect_at(click_world)
				return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			if k.pressed and not k.echo:
				if dematerializer_armed:
					dematerializer_armed = false
				elif aim_slot != "" or amove_armed:
					aim_slot = ""
					amove_armed = false
				elif hud.shop_open():
					hud.toggle_shop()
				else:
					hud.toggle_menu()
			return
		if k.pressed and not k.echo and k.keycode in [KEY_F1, KEY_F2, KEY_F3, KEY_F4]:
			if cheats_allowed():
				send_command("cheat", [["level", "gold", "cd", "ranks"][k.keycode - KEY_F1]])
			return
		if k.echo:
			return
	var act := Controls.action_of(event, Game.prefs.move_mode)
	if act == "" or act in Controls.MOVE_ACTIONS:
		return
	var pressed := event.is_pressed()
	var slot := ""
	if act == "ability_select":
		return   # handled in _input (the variant wheel)
	if act.begins_with("ability_"):
		slot = act.substr(8)
	elif act.begins_with("item_"):
		slot = "i%d" % (int(act.substr(5)) - 1)
	elif act.begins_with("summoner_"):
		slot = "s%d" % (int(act.substr(9)) - 1)
	elif act == "trinket":
		slot = "t"
	if slot != "":
		var wm := event as InputEventWithModifiers
		if pressed and wm != null and wm.alt_pressed and slot in Champion.SLOTS:
			send_command("empower", [slot])
			return
		if pressed and wm != null and wm.ctrl_pressed and slot in Champion.SLOTS:
			send_command("rank_up", [slot])
			return
		if slot == "q" and local_champion != null and local_champion.sion != null:
			if pressed:
				if action_mode() and not aiming:
					_action_cast(slot)
				else:
					_cast(slot)
				_sion_q_held = true
				aim_slot = ""
				amove_armed = false
			elif _sion_q_held:
				_release_sion_q()
			return
		# "press_cast" abilities cast on key press in every cast mode, and releasing the key sends
		# "slot_release" with the cursor (Lilly's W: hold to see two cards, release to pick one).
		if pressed and slot in Champion.SLOTS and aim_ability(slot) != null and bool(aim_ability(slot).get("press_cast", false)):
			aim_slot = ""
			amove_armed = false
			_press_slot = slot
			_cast(slot)
			return
		if not pressed and _press_slot == slot:
			_press_slot = ""
			send_command("slot_release", [slot, get_global_mouse_position()])
			return
		if slot in Champion.SLOTS and local_champion != null and local_champion.sion == null:
			if pressed:
				var cab = aim_ability(slot)
				if cab != null and cab.get("charge") is Dictionary:
					# Charged abilities: pressing starts the charge (in every cast mode), letting go fires it.
					amove_armed = false
					if action_mode() and not aiming:
						_action_cast(slot)
					else:
						_cast(slot)
					_charge_key = slot
					aim_slot = slot
					return
			elif _charge_key == slot:
				_release_charge_key()
				return
		if pressed:
			var ab = aim_ability(slot)
			amove_armed = false
			if action_mode() and not aiming:
				aim_slot = ""
				_action_cast(slot)
				return
			if _is_vector(slot):
				# Two points (like Viktor's E): pressing sets the first one, releasing aims and casts.
				aim_slot = slot
				_vec_start = _vector_start(slot)
				return
			if _casts_on_release(slot) and not channeling(slot):
				aim_slot = slot
				return
			if Game.prefs.cast_mode == "quick" or (ab != null and ab.targeting == "self") or channeling(slot):
				aim_slot = ""
				_cast(slot)
				return
			aim_slot = slot
		elif aim_slot == slot and (Game.prefs.cast_mode == "indicator" or _casts_on_release(slot) or _is_vector(slot)):
			_cast(slot)
			aim_slot = ""
		return
	match act:
		"camera_center":
			_cam_hold = pressed
		"target_champions":
			if pressed and Game.prefs.target_champs_mode == "toggle":
				toggle_champions_only()
			elif Game.prefs.target_champs_mode == "hold":
				# Hold mode: holding works while held; a quick tap switches it on or off for good.
				if pressed:
					_champs_press_ms = Time.get_ticks_msec()
				elif Time.get_ticks_msec() - _champs_press_ms < 250:
					toggle_champions_only()
	if not pressed:
		return
	match act:
		"attack_move":
			aim_slot = ""
			if Game.prefs.amove_click:
				amove_armed = true
				rmb_held = false
			else:
				attack_move()
		"attack_move_click":
			aim_slot = ""
			amove_armed = false
			attack_move()
		"stop":
			send_command("stop")
		"recall":
			send_command("recall")
		"shop":
			hud.toggle_shop()
		"camera_lock":
			cam_locked = not cam_locked


## True for abilities aimed with two points ("targeting": "vector").
func _is_vector(slot: String) -> bool:
	var ab = aim_ability(slot)
	return ab != null and str(ab.get("targeting", "")) == "vector"


## The first point of a vector ability: the cursor, pulled in to the ability's range.
func _vector_start(slot: String) -> Vector2:
	var m: Vector2 = test_aim if test_aim != null else get_global_mouse_position()
	var c := local_champion
	var ab = aim_ability(slot)
	if c == null or ab == null:
		return m
	var rng := Effects.num(ab.range, {"caster": c, "rank": maxi(int(c.ranks.get(slot, 1)), 1)}, 700.0)
	var to := m - c.global_position
	return c.global_position + to.limit_length(rng)


func _casts_on_release(slot: String) -> bool:
	var ab = aim_ability(slot)
	return ab != null and bool(ab.get("cast_on_release", false)) and Game.prefs.cast_mode != "normal"


## The unit a targeted ability would pick under the cursor. Abilities with "allies_too" or "target_if"
## ask the champion (Champion.pick_cast_target), the rest pick the nearest enemy / ally.
func _pick_cast_unit(c: Champion, ab: Dictionary, m: Vector2, tolerance: float, champs_only := false) -> Unit:
	if ab.has("target_if") or bool(ab.get("allies_too", false)):
		return c.pick_cast_target(ab, m, tolerance)
	return pick_unit(m, local_team, ab.targeting == "unit", tolerance, bool(ab.get("structures", false)), champs_only)


## True while clicks and targeted spells should only pick enemy champions (see Settings: held key,
## toggled by its key, or always on).
func target_champions_only() -> bool:
	match str(Game.prefs.target_champs_mode):
		"always":
			return true
		"toggle":
			return _champs_toggle
	return _champs_toggle or (keys_free() and Input.is_action_pressed("target_champions"))


## Switches target-champions-only on or off (its key in "toggle" mode, a tap in "hold" mode, or the HUD button).
func toggle_champions_only() -> void:
	_champs_toggle = not _champs_toggle
	hud.notice("Targeting champions only" if _champs_toggle else "Targeting all units")


## Attack-move at the cursor: the host attacks the enemy in range closest to the cursor (or to
## you - see Settings), otherwise walks there attacking whatever comes into range.
func attack_move(at := Vector2.INF) -> void:
	if local_champion == null or local_champion.dead or ended:
		return
	var m := at if at.is_finite() else get_global_mouse_position()
	send_command("amove", [m, str(Game.prefs.amove_target)])
	_play_fx("click", {"pos": m, "color": Color(1, 0.3, 0.3)})
	_amove_ring = 0.35


# ---------------------------------------------- Action (Genshin-style) controls ---

func action_mode() -> bool:
	return Game.prefs.move_mode == "action"


## Where the player points in the world: the cursor, or that spot of the map while the cursor is
## over the minimap.
func cursor_world() -> Vector2:
	if test_aim != null:
		return test_aim
	var mouse := get_viewport().get_mouse_position()
	var mm := hud.minimap.get_global_rect() if hud != null else Rect2()
	if mm.has_point(mouse):
		return (mouse - mm.position) / mm.size * map.size
	return get_global_mouse_position()


## The direction you look: toward the mouse (the camera in Genshin), or where your champion faces
## while the mouse sits on it.
func look_dir() -> Vector2:
	var c := local_champion
	if c == null:
		return Vector2.ZERO
	var to := cursor_world() - c.global_position
	return to.normalized() if to.length() > 40.0 else Vector2.from_angle(c.face_angle)


## The part of the world on screen (auto-targeting only picks what you can see).
func view_rect() -> Rect2:
	var size := get_viewport_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - size * 0.5, size)


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## Targeting options for ActionAim from the mouse, the movement keys and the screen.
func _aim_opts() -> Dictionary:
	var m := cursor_world()
	var tol := ActionAim.HOVER_PX / maxf(camera.zoom.x, 0.05)
	var champs := target_champions_only()
	if _now() - _sticky_t > ActionAim.STICKY_TIME or not is_instance_valid(_sticky):
		_sticky = null
	var over_ui := test_aim == null and get_viewport().gui_get_hovered_control() != null
	return {"look": look_dir(), "steer": _steer_sent, "cursor": m, "view": view_rect(), "champs_only": champs, "sticky": _sticky,
		"hover": null if over_ui else pick_unit(m, local_team, true, tol, true, champs, true),
		"hover_ally": null if over_ui else pick_unit(m, local_team, false, tol, false)}


## The unit your champion is attacking (null when none, or it can't be attacked any more).
func _attack_target_of(c: Champion) -> Unit:
	var t = c.attack_target if is_server else entities.get(c.target_id)
	if is_instance_valid(t) and t is Unit and not t.dead and t.targetable() and can_see(t, local_team) \
			and not (t.is_structure and t.is_protected()):
		return t
	return null


## The enemy the attack button goes for: the best-scoring one (ActionAim), or while aiming the one
## you point at. With `keep` (button held) the current target stays until it dies, leaves sight
## or - while you walk - the targeting zone, unless you point at another enemy or an enemy
## champion shows up while you hit something else.
func _soft_pick(keep: bool) -> Unit:
	var c := local_champion
	var o := _aim_opts()
	if aiming:
		return pick_unit(o.cursor, local_team, true, 40.0 / maxf(camera.zoom.x, 0.05), true, o.champs_only, true)
	o.attack = true
	o.structures = true
	o.wards = true
	var best := ActionAim.pick_enemy(c, o)
	var cur := _attack_target_of(c) if keep else null
	if cur == null or (_steer_sent != Vector2.ZERO and ActionAim.score(c.global_position, Vector2.ZERO, cur, ActionAim.attack_zone(c, cur)) < 0.0):
		return best
	if best != null and (is_same(best, o.hover) or (best.is_champion and not cur.is_champion)):
		return best
	return cur


func _attack(t: Unit, soft := false) -> void:
	send_command("attack", [t.net_id, soft])
	_sticky = t
	_sticky_t = _now()


## Left mouse went down: attack the marked enemy. The host knows the button state - held keeps
## attacking (also while walking), a tap makes one attack. Nothing to attack: inspect what's there.
func _action_attack_press(click_world: Vector2) -> void:
	var c := local_champion
	if c == null or ended:
		return
	_attack_held = true
	_retarget_t = 0.15
	send_command("hold_attack", [true])
	soft_target = _soft_pick(false)
	if soft_target != null and not c.dead:
		_attack(soft_target)
	else:
		inspect_at(click_world)


## Casts what `slot` holds at the auto-target (see ActionAim.aim_ability).
func _action_cast(slot: String) -> void:
	var c := local_champion
	var ab = aim_ability(slot)
	if c == null or ab == null or ended:
		return
	_player_cast_t = _now()
	if c.dead or channeling(slot) or (c.sion != null and c.sion.form == SionKit.ZOMBIE):
		_cast(slot)
		return
	var o := _aim_opts()
	o.slot = slot
	if slot.begins_with("s"):
		var sp = c.summoner_def(int(slot.substr(1)))
		o.hint = str(sp.bot) if sp != null else ""
	var r := ActionAim.aim_ability(c, ab, o)
	if r.has("fail"):
		if _slot_ready(slot):
			hud.notice(str(r.fail))
		else:
			_cast(slot)  # the usual "not learned" / "on cooldown" / "no charges" handling
		return
	var t = entities.get(int(r.tid))
	if t is Unit and t.team != local_team:
		_sticky = t
		_sticky_t = _now()
	_cast(slot, r.aim, int(r.tid))


func _slot_ready(slot: String) -> bool:
	var c := local_champion
	if slot in Champion.SLOTS:
		return int(c.ranks.get(slot, 0)) > 0 and c.cooldowns.get(slot, 0.0) <= 0.0
	if slot.begins_with("s"):
		var i := int(slot.substr(1))
		return i < c.sum_cd.size() and c.sum_cd[i] <= 0.0
	if slot.begins_with("i"):
		var inst = c.items[int(slot.substr(1))]
		return inst != null and inst.cd <= 0.0
	return true


## Every frame: notices let-go mouse buttons, keeps the camera on you, picks the marked target and,
## while the attack button is held, moves on to the next enemy (or a better one between attacks).
func _action_process(delta: float) -> void:
	if not cam_locked and Controls.code_of("camera_lock") == "":
		cam_locked = true
	if aiming and (not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or not keys_free()):
		aiming = false
	if _attack_held and (not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not keys_free() or hud.shop_open()):
		_attack_held = false
		send_command("hold_attack", [false])
	soft_target = null
	var c := local_champion
	if c == null or c.dead or ended or closing:
		return
	soft_target = _soft_pick(_attack_held)
	var cur := _attack_target_of(c)
	if cur != null and is_same(cur, _sticky):
		_sticky_t = _now()
	_retarget_t -= delta
	if _attack_held and soft_target != null and not is_same(soft_target, cur) and _retarget_t <= 0.0 and c.windup_left <= 0.0:
		_retarget_t = 0.15
		_attack(soft_target, true)


## Genshin's white marker above the enemy your attacks and skills go for; while aiming yourself
## (right mouse), your attack range and a line to the cursor.
func _draw_action(n: Node2D, c: Champion) -> void:
	var t := soft_target
	if aiming:
		n.draw_arc(c.global_position, c.stats.attack_range + c.radius, 0, TAU, 64, Color(1, 0.35, 0.3, 0.35), 2.0, true)
		n.draw_dashed_line(c.global_position, cursor_world(), Color(1, 1, 1, 0.3), 2.0, 10.0)
		return
	if not is_instance_valid(t) or t.dead:
		return
	var tip := t.global_position + Vector2(0, t.bar_top() - 24.0 + 3.0 * sin(_now() * 8.0))
	var arrow := PackedVector2Array([tip, tip + Vector2(-12, -15), tip + Vector2(12, -15)])
	n.draw_colored_polygon(arrow, Color(1, 1, 1, 0.95))
	n.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), Color(0, 0, 0, 0.55), 1.5, true)
	n.draw_set_transform(t.global_position + Vector2(0, t.radius * 0.75), 0.0, Vector2(1.0, 0.45))
	n.draw_arc(Vector2.ZERO, t.radius * 1.45, 0, TAU, 40, Color(1, 1, 1, 0.7), 3.0, true)
	n.draw_set_transform(Vector2.ZERO)


## Sends this player's autobuy setting and build (for the current character) to the host.
func send_build() -> void:
	if local_champion == null or ended:
		return
	var b = Game.prefs.builds.get(local_champion.char_id, local_champion.build)
	send_command("build", [b if b is Array else []])
	send_command("autobuy", [bool(Game.prefs.autobuy), str(Game.prefs.get("rec_mode", "dynamic"))])


## Round trip time to the host in milliseconds (-1 when hosting or offline).
func ping_ms() -> int:
	if is_server or not online:
		return -1
	var p := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var host := p.get_peer(1) if p != null else null
	return int(host.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if host != null else -1


## True while keyboard keys should control the game (not typing in a text box or in a menu).
func keys_free() -> bool:
	var focus := get_window().has_focus() or DisplayServer.get_name() == "headless"
	return focus and not (get_viewport().gui_get_focus_owner() is LineEdit) and not hud.modal_open()


## WASD and Action controls: sends the movement direction to the host whenever it changes.
func _steer() -> void:
	var dir := Vector2.ZERO
	if Controls.walks_with_keys(Game.prefs.move_mode) and local_champion != null and not ended and keys_free():
		dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if not dir.is_equal_approx(_steer_sent):
		_steer_sent = dir
		send_command("steer", [dir])


## True while your champion channels the summoner spell in `slot` ("s0"/"s1"): pressing it again
## cancels the channel. Clients only know that you are casting something; the host checks which.
func channeling(slot: String) -> bool:
	var c := local_champion
	if c == null or not slot.begins_with("s"):
		return false
	var i := int(slot.substr(1))
	if is_server:
		return c.casting != null and int(c.casting.get("summoner", -1)) == i
	var ab = c.summoner_ability(i)
	return c.flags & Unit.F_CAST != 0 and ab != null and Effects.num(ab.cast_time, {"caster": c}, 0.0) > 0.0


## The ability (or item active / summoner spell) bound to an aim slot: q/w/e/r, i0..i5, s0/s1 or
## t (the ward trinket).
func aim_ability(slot: String):
	if local_champion == null:
		return null
	if slot == "t":
		if jungle != null and jungle.eye_available(local_champion):
			return {"name": "Eye of the Herald", "slot": "trinket", "targeting": "point", "range": 600.0, "cast_time": 1.0}
		return local_champion.trinket_def()
	if slot.begins_with("i"):
		var it = local_champion.item_def(int(slot.substr(1)))
		return it.active if it != null else null
	if slot.begins_with("s"):
		return local_champion.summoner_ability(int(slot.substr(1)))
	if local_champion.charge_slot == slot and local_champion.charging_ability() != null:
		return local_champion.charging_ability()
	return local_champion.active_ability(slot)


func _right_click(with_fx: bool) -> void:
	var m := get_global_mouse_position()
	inspect_at(m)
	if local_champion == null or local_champion.dead:
		return
	var inspected := hud.inspected_unit
	if is_instance_valid(inspected) and inspected is SiegeHerald and inspected.team == local_team:
		send_command("ride_herald", [inspected.net_id])
		rmb_held = false
		return
	var t := pick_unit(m, local_team, true, 14.0, true, target_champions_only(), true)
	if t != null:
		send_command("attack", [t.net_id])
		if with_fx:
			_play_fx("click", {"pos": t.global_position, "color": Color(1, 0.3, 0.3)})
		rmb_held = false
	else:
		send_command("move", [m])
		if with_fx:
			_play_fx("click", {"pos": m, "color": Color(0.4, 1, 0.4)})
	rmb_timer = 0.15


## Casts `slot` at `at` (default: the cursor). `tid_override` >= 0 sends that target instead of
## the unit under `at` (Action controls pick their own).
func _cast(slot: String, at := Vector2.INF, tid_override := -1) -> void:
	var c := local_champion
	if c == null or ended:
		return
	_player_cast_t = _now()
	var ab = aim_ability(slot)
	if ab == null or (c.dead and not (not slot in Champion.SLOTS and ab.get("while_dead", false))):
		return
	var m := at if at.is_finite() else (cursor_world() if action_mode() else get_global_mouse_position())
	if c.sion != null and slot in Champion.SLOTS:
		if c.sion.form == SionKit.ZOMBIE or c.sion.action == SionKit.CHARGE:
			send_command("cast", [slot, m, 0])
			return
	var tid := 0
	if tid_override >= 0:
		tid = tid_override
	elif ab.targeting == "champion":
		var tc := pick_champion(m, local_team, 14.0)
		if tc != null:
			tid = tc.net_id
	elif ab.targeting == "unit" or ab.targeting == "ally":
		var t := _pick_cast_unit(c, ab, m, 14.0, target_champions_only())
		if t != null:
			tid = t.net_id
	if slot == "t":
		if jungle != null and jungle.eye_available(c):
			send_command("trinket", [m])
		elif c.trinket_kind == "farsight" and c.level < Champion.FARSIGHT_LEVEL:
			hud.notice("Farsight Alteration unlocks at level %d" % Champion.FARSIGHT_LEVEL)
		elif c.trinket_charges > 0:
			send_command("trinket", [m])
			_sfx("cast", c.global_position, -14.0)
		else:
			hud.notice("%s recharging - ready in %ds" % [c.trinket_def().name, ceili(c.trinket_cd)])
		return
	if slot.begins_with("i"):
		var i := int(slot.substr(1))
		if c.items[i] != null and c.items[i].cd <= 0.0:
			send_command("item", [i, m, tid])
			_sfx("cast", c.global_position, -14.0)
		return
	if slot.begins_with("s"):
		var si := int(slot.substr(1))
		var sp = c.summoner_def(si)
		if sp != null and (c.sum_cd[si] <= 0.0 or ab != sp.active or channeling(slot)):
			send_command("summoner", [si, m, tid])
			_sfx("cast", c.global_position, -14.0)
		elif sp != null:
			hud.notice("%s is on cooldown (%ds)" % [sp.name, ceili(c.sum_cd[si])])
		return
	if int(c.ranks.get(slot, 0)) <= 0:
		hud.notice("%s isn't learned yet - Ctrl+%s (or the + button) to level it up" % [ab.name, Controls.label("ability_" + slot)])
		return
	if c.cooldowns.get(slot, 0.0) <= 0.0 and not c.can_pay(ab):
		hud.notice("Not enough health" if ab.cost_type == "health" else "Not enough mana")
		return
	if ab.targeting == "vector":
		# First point from the key press (else an explicit aim, e.g. Action controls, or the cursor
		# now), second point = the cursor now.
		var start := _vec_start if aim_slot == slot and _vec_start.is_finite() else (m if at.is_finite() else _vector_start(slot))
		_vec_start = Vector2.INF
		send_command("cast", [slot, start, 0, m])
	else:
		send_command("cast", [slot, m, tid])
	if c.cooldowns.get(slot, 0.0) <= 0.0 and bool(ab.get("cast_fx", true)):
		_sfx("cast", c.global_position, -14.0)


func _release_sion_q() -> void:
	_sion_q_held = false
	send_command("sion_release")


## The charge key was let go: fire toward the cursor (Action controls: the marked enemy).
func _release_charge_key() -> void:
	var slot := _charge_key
	_charge_key = ""
	if aim_slot == slot:
		aim_slot = ""
	send_command("charge_release", [slot, _charge_aim(slot)])


## Where a charged (or cursor-tracking) ability points right now.
func _charge_aim(slot := "") -> Vector2:
	var c := local_champion
	if action_mode() and not aiming and c != null and slot != "":
		var ab = aim_ability(slot)
		if ab != null:
			var o := _aim_opts()
			o.slot = slot
			var r := ActionAim.aim_ability(c, ab, o)
			if not r.has("fail"):
				return r.aim
	return cursor_world()


## While the local player holds a charged ability's key (or a kit tracks the cursor, like Link's shield, after
## the player's own cast), the cursor is sent to the host up to 15 times a second so the champion faces and
## aims where you point. Casts the player didn't make (autopilot, scripts) keep their own aim.
func _stream_aim(delta: float) -> void:
	var c := local_champion
	if c == null or ended or c.dead or not (_charge_key != "" or (c.track_aim and _now() - _player_cast_t < 3.0)):
		return
	_aim_send_t -= delta
	if _aim_send_t > 0.0:
		return
	var m := _charge_aim(c.charge_slot if c.charge_slot != "" else _charge_key)
	if m.is_finite() and m.distance_to(_aim_sent) > 4.0:
		_aim_sent = m
		_aim_send_t = 1.0 / 15.0
		send_command("aim", [m])


var _status_rows_t := 0.0


func _send_status_rows() -> void:
	for peer in champions:
		if peer <= 1 or not Game.players.has(peer):
			continue
		var rows := []
		for id in entities:
			var u = entities[id]
			if u is Unit and not u.dead and can_see(u, champions[peer].team):
				rows.append([id, u.status_rows()])
		_rpc_status_rows.rpc_id(peer, rows)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_status_rows(rows: Array) -> void:
	if closing:
		return
	for entry in rows:
		var u = entities.get(int(entry[0]))
		if u is Unit:
			u.remote_status_rows = entry[1]


func _process(delta: float) -> void:
	if not loaded or hud == null or camera == null:
		return
	if online and is_server and started and not closing:
		_status_rows_t -= delta
		if _status_rows_t <= 0.0:
			_status_rows_t = 0.25
			_send_status_rows()
	var perf_t := Time.get_ticks_usec() if Perf.on else 0
	if hud.scores.visible and not keys_free():
		hud.show_scores(false)
	pings.tick(delta)
	if pings.open_action != "" and (not keys_free() or hud.shop_open() or not Input.is_action_pressed(pings.open_action)):
		pings.cancel()
	if relic_art != null:
		relic_art.queue_redraw()
	if treeline != null:
		treeline.art.queue_redraw()
	_update_slowmo(delta)
	# Bullet time leans in a little (6% closer at full slow-down).
	camera.zoom = camera.zoom.lerp(Vector2.ONE * cam_zoom * (1.0 + 0.06 * slowmo), minf(10.0 * delta, 1.0))
	_steer()
	if action_mode():
		_action_process(delta)
	if _sion_q_held and not Input.is_action_pressed("ability_q"):
		_release_sion_q()
	if _charge_key != "" and (ended or not Input.is_action_pressed("ability_" + _charge_key)):
		_release_charge_key()
	_stream_aim(delta)
	if not select_wheel.is_empty() and (not keys_free() or hud.shop_open() or not Input.is_action_pressed("ability_select")):
		select_wheel = {}
	if local_champion != null and local_champion.sion != null and local_champion.sion.action == SionKit.CHARGE and not ended:
		_sion_steer_timer -= delta
		if _sion_steer_timer <= 0.0:
			_sion_steer_timer = 0.1
			var steer_to: Vector2 = test_aim if test_aim != null else get_global_mouse_position()
			if action_mode() and not aiming:
				# Action controls: steer the rush with the keys, else it chases the champion it was
				# cast at (or keeps going straight).
				var sc := local_champion
				if _steer_sent != Vector2.ZERO:
					steer_to = sc.global_position + _steer_sent * 600.0
				elif is_instance_valid(_sticky) and _sticky.is_champion and not _sticky.dead:
					steer_to = _sticky.global_position
				else:
					steer_to = sc.global_position + Vector2.from_angle(sc.face_angle) * 600.0
			send_command("sion_steer", [steer_to])
	else:
		_sion_steer_timer = 0.0
	# Characters with "rules": {"track_cursor": true} (Wynn's R drag) keep the host told where the cursor is.
	if local_champion != null and not ended and local_champion.def.get("rules") is Dictionary \
			and bool(local_champion.def.rules.get("track_cursor", false)):
		_cursor_t -= delta
		if _cursor_t <= 0.0:
			var cm: Vector2 = test_aim if test_aim != null else get_global_mouse_position()
			if cm.distance_to(_cursor_sent) > 8.0:
				_cursor_t = 0.1
				_cursor_sent = cm
				send_command("cursor", [cm])
	_amove_ring = maxf(_amove_ring - delta, 0.0)
	var focus = entities.get(_cam_focus) if _cam_focus_t > 0.0 else null
	hud.minimap_dragging = hud.minimap_dragging and not ended and keys_free() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if hud.minimap_dragging:
		pass # The minimap owns the camera until the button is released.
	elif focus is Node2D:
		# an ability (e.g. Clorinde's R) points the caster's camera at its target for a moment
		_cam_focus_t -= delta
		camera.global_position = camera.global_position.lerp(focus.global_position, minf(16.0 * delta, 1.0))
		_cam_return = 0.3
	elif _cam_follow_t > 0.0 and local_champion != null and not local_champion.dead:
		_cam_follow_t -= delta
		var lead := Vector2.from_angle(local_champion.face_angle) * _cam_follow_lead
		camera.global_position = camera.global_position.lerp(local_champion.global_position + lead, minf(16.0 * delta, 1.0))
		_cam_return = 0.3
	elif (cam_locked or _cam_hold) and local_champion != null:
		_cam_return = maxf(_cam_return - delta, 0.0)
		if _cam_return > 0.0:
			camera.global_position = camera.global_position.lerp(local_champion.global_position, minf(16.0 * delta, 1.0))
		else:
			camera.global_position = local_champion.global_position
	elif not cam_locked:
		var vp := get_viewport().get_visible_rect().size
		var mp := get_viewport().get_mouse_position()
		var edge := edge_pan and bool(Game.prefs.edge_pan) and get_window().has_focus() and Rect2(Vector2.ZERO, vp).has_point(mp)
		var keys := keys_free()
		var pan := Vector2.ZERO
		if (edge and mp.x < 10) or (keys and Input.is_key_pressed(KEY_LEFT)):
			pan.x -= 1
		if (edge and mp.x > vp.x - 10) or (keys and Input.is_key_pressed(KEY_RIGHT)):
			pan.x += 1
		if (edge and mp.y < 10) or (keys and Input.is_key_pressed(KEY_UP)):
			pan.y -= 1
		if (edge and mp.y > vp.y - 10) or (keys and Input.is_key_pressed(KEY_DOWN)):
			pan.y += 1
		camera.global_position += pan * 1000.0 * clampf(float(Game.prefs.camera_speed), 0.1, 5.0) * delta / cam_zoom
		var half := get_viewport_rect().size * 0.5 / camera.zoom
		var lo := Vector2(camera.limit_left, camera.limit_top) + half
		var hi := Vector2(camera.limit_right, camera.limit_bottom) - half
		var cp := camera.global_position
		camera.global_position = Vector2(clampf(cp.x, lo.x, maxf(lo.x, hi.x)), clampf(cp.y, lo.y, maxf(lo.y, hi.y)))
	if rmb_held:
		rmb_timer -= delta
		if rmb_timer <= 0.0:
			_right_click(false)
	# The punch spring (w = 30/s, damping 0.6), on top of the shake. Taken in one step, a frame longer than about
	# 1/27 s makes it swing wider each time until the camera is lost, so long frames are taken in several steps.
	var spring_dt := minf(delta, 0.05)
	var spring_steps := 1 if spring_dt <= 0.02 else ceili(spring_dt * 60.0)
	for k in spring_steps:
		_punch_v += (-900.0 * _punch - 36.0 * _punch_v) * (spring_dt / spring_steps)
		_punch += _punch_v * (spring_dt / spring_steps)
	if (_punch.length_squared() < 0.01 and _punch_v.length_squared() < 1.0) or not _punch.is_finite() or not _punch_v.is_finite():
		_punch = Vector2.ZERO
		_punch_v = Vector2.ZERO
	if _shake > 0.2:
		camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake + _punch
		_shake = lerpf(_shake, 0.0, minf(12.0 * delta, 1.0))
	else:
		_shake = 0.0
		camera.offset = _punch
	hover_unit = null
	if action_mode():
		hover_unit = soft_target if aiming and is_instance_valid(soft_target) else null
	elif local_champion != null and not ended and not closing and get_viewport().gui_get_hovered_control() == null:
		hover_unit = pick_unit(get_global_mouse_position(), local_team, true, 10.0, true, target_champions_only(), true)
	var want_attack := aiming if action_mode() else (hover_unit != null or amove_armed)
	if want_attack != _cursor_attack:
		_cursor_attack = want_attack
		Input.set_custom_mouse_cursor(Cursors.attack() if want_attack else null, Input.CURSOR_ARROW, Vector2(15, 15) if want_attack else Vector2.ZERO)
	indicator.queue_redraw()
	if Perf.on:
		Perf.draw(&"camera and input", perf_t)


func inspect_at(pos: Vector2) -> Unit:
	var enemy := pick_unit(pos, local_team, true, 6.0)
	var ally := pick_unit(pos, local_team, false, 6.0)
	var u := enemy
	if ally != null and (enemy == null or ally.global_position.distance_squared_to(pos) < enemy.global_position.distance_squared_to(pos)):
		u = ally
	hud.inspected_unit = u
	return u


## Range of the ability icon under the mouse (0 when none, or it has no range).
func hover_range() -> float:
	var c := local_champion
	if hover_slot == "" or c == null or c.dead:
		return 0.0
	var ab = aim_ability(hover_slot)
	if ab == null or not ab.has("range"):
		return 0.0
	return Effects.num(ab.range, {"caster": c, "rank": maxi(int(c.ranks.get(hover_slot, 1)), 1)}, 0.0)


func _draw_indicator(n: Node2D) -> void:
	var c := local_champion
	if c == null or c.dead or ended:
		return
	var p := c.global_position
	if amove_armed or _amove_ring > 0.0:
		var a := 0.7 if amove_armed else 0.7 * _amove_ring / 0.35
		n.draw_arc(p, c.stats.attack_range + c.radius, 0, TAU, 64, Color(1, 0.35, 0.3, a), 2.0, true)
	if action_mode():
		_draw_action(n, c)
	var slot := aim_slot
	if slot == "":
		var hovered = aim_ability(hover_slot) if hover_slot != "" else null
		if hovered != null and hovered.get("indicator", {}).has("back"):
			slot = hover_slot
		else:
			var hr := hover_range()
			if hr > 0.0:
				n.draw_circle(p, hr, Color(0.45, 0.82, 1.0, 0.06))
				n.draw_arc(p, hr, 0, TAU, 96, Color(0.45, 0.82, 1.0, 0.6), 2.5, true)
			return
	var ab = aim_ability(slot)
	if ab == null:
		return
	var ind: Dictionary = ab.get("indicator", {})
	# A charged ability's range and indicator size can grow with the charge (the `charge` variable).
	var ictx := {"caster": c, "rank": maxi(int(c.ranks.get(slot, 1)), 1), "charge": c.charge_amount if c.charge_slot == slot else 0.0}
	var rng := Effects.num(ab.range, ictx, 700.0)
	var on_cd: bool = c.cooldowns.get(slot, 0.0) > 0.0 and c.charge_slot != slot
	if slot == "t":
		on_cd = c.trinket_charges <= 0
	elif slot.begins_with("i"):
		on_cd = c.items[int(slot.substr(1))] != null and c.items[int(slot.substr(1))].cd > 0.0
	elif slot.begins_with("s"):
		var spd = c.summoner_def(int(slot.substr(1)))
		on_cd = spd != null and c.sum_cd[int(slot.substr(1))] > 0.0 and ab == spd.active
	var col := Color(0.6, 0.6, 0.6) if on_cd else Color(0.45, 0.82, 1.0)
	var m: Vector2 = cursor_world() if action_mode() else (test_aim if test_aim != null else get_global_mouse_position())
	var to := m - p
	var dir := to.normalized() if to.length() > 1.0 else Vector2(c.facing, 0)
	var end := p + dir * minf(to.length(), rng)
	if ab.targeting != "self":
		n.draw_arc(p, rng, 0, TAU, 96, Color(col, 0.35), 2.0, true)
	if ab.targeting == "vector":
		# Only the caster sees the two points: the first one, and the line toward the cursor.
		var st := _vec_start if _vec_start.is_finite() else end
		var d2 := m - st
		var vd := d2.normalized() if d2.length() > 10.0 else ((st - p).normalized() if (st - p).length() > 1.0 else dir)
		var vctx := {"caster": c, "target": c, "rank": maxi(int(c.ranks.get(slot, 1)), 1)}
		var vlen := Effects.num(ab.get("vector_length", 800.0), vctx, 800.0)
		var vw := Effects.num(ab.get("vector_width", 100.0), vctx, 100.0)
		_draw_lane(n, st, vd, vlen, vw, col)
		_draw_disc(n, st, 24.0, col)
		return
	if str(ind.get("shape", "")) == "custom":
		var f := Kits.indicator(str(ind.get("draw", "")))
		if f.is_valid():
			f.call(n, c, ab, ictx, m, col)
			return
	if ab.targeting in Champion.UNIT_TARGETING:
		var t: Unit = pick_champion(m, local_team, 70.0) if ab.targeting == "champion" else _pick_cast_unit(c, ab, m, 70.0)
		if t != null:
			n.draw_arc(t.global_position, t.radius + 8.0, 0, TAU, 32, col, 4.0, true)
		return
	var r: float = Effects.num(ind.get("radius", ab.indicator_radius), ictx, 0.0)
	match str(ind.get("shape", "")):
		"line":
			var count := clampi(int(Effects.num(ind.get("count"), ictx, 1.0)), 1, 64)
			var spread := deg_to_rad(Effects.num(ind.get("spread"), ictx, 0.0))
			var width := 2.0 * Effects.num(ind.half_width, ictx, 12.0) if ind.has("half_width") else Effects.num(ind.get("width"), ictx, 24.0)
			for k in count:
				var a := 0.0
				if count > 1:
					a = TAU * k / count if spread >= TAU - 0.01 else -spread * 0.5 + spread * k / (count - 1)
				_draw_lane(n, p, dir.rotated(a), rng, maxf(width, 8.0), col)
		"dash":
			var full_len := Effects.num(ind.get("length", 350.0), {"caster": c, "target": c, "rank": maxi(int(c.ranks.get(slot, 1)), 1)}, 350.0)
			var length := full_len if ind.get("full", false) else minf(to.length(), full_len)
			var tip := p + dir * length
			_draw_lane(n, p, dir, length, c.radius * 2.0, col)
			if r > 0.0:
				_draw_disc(n, tip, r, col)
		"cone":
			if ind.has("back"):
				var point := m if bool(ab.get("approach", false)) and to.length() > rng else end
				var center := (p if str(ind.get("at", "pos")) == "self" else point) - dir * Effects.num(ind.back, ictx, 0.0)
				_draw_sector(n, center, dir, r, Effects.num(ind.get("inner"), ictx, 0.0), Effects.num(ind.get("angle"), ictx, 90.0), col)
				return
			var half := deg_to_rad(float(ind.get("angle", 90.0))) * 0.5
			var pts := PackedVector2Array([p])
			for i in 21:
				pts.append(p + dir.rotated(-half + 2.0 * half * i / 20.0) * r)
			n.draw_colored_polygon(pts, Color(col, 0.18))
			pts.append(p)
			n.draw_polyline(pts, Color(col, 0.85), 2.0, true)
			var inner := float(ind.get("inner", 0.0))
			if inner > 0.0:
				# The outer edge (Ava's E): marked in a second color.
				var ring := PackedVector2Array()
				for i in 21:
					ring.append(p + dir.rotated(-half + 2.0 * half * i / 20.0) * inner)
				for i in 21:
					ring.append(p + dir.rotated(half - 2.0 * half * i / 20.0) * r)
				n.draw_colored_polygon(ring, Color(1.0, 0.55, 0.25, 0.22))
		"self":
			_draw_disc(n, p, r, col)
		_:
			if ab.targeting == "self":
				_draw_disc(n, p, r if r > 0.0 else c.radius + 20.0, col)
			elif bool(ab.get("approach", false)) and to.length() > rng:
				# Out of range: the champion walks into range, then casts at the cursor.
				n.draw_dashed_line(end, m, Color(col, 0.6), 2.0, 12.0)
				_draw_disc(n, m, r if r > 0.0 else 40.0, Color(col, 0.75))
			else:
				_draw_disc(n, end, r if r > 0.0 else 40.0, col)


func _draw_sector(n: Node2D, at: Vector2, dir: Vector2, outer: float, inner: float, angle: float, col: Color) -> void:
	var half := deg_to_rad(angle) * 0.5
	var points := PackedVector2Array()
	for i in 33:
		points.append(at + dir.rotated(-half + deg_to_rad(angle) * i / 32.0) * outer)
	if inner > 0.0:
		for i in range(32, -1, -1):
			points.append(at + dir.rotated(-half + deg_to_rad(angle) * i / 32.0) * inner)
	else:
		points.append(at)
	n.draw_colored_polygon(points, Color(col, 0.18))
	points.append(points[0])
	n.draw_polyline(points, Color(col, 0.85), 2.0, true)


func _draw_disc(n: Node2D, at: Vector2, r: float, col: Color) -> void:
	n.draw_circle(at, r, Color(col, 0.15))
	n.draw_arc(at, r, 0, TAU, 64, Color(col, 0.9), 2.5, true)


## Skillshot lane with an arrow head.
func _draw_lane(n: Node2D, from: Vector2, d: Vector2, length: float, w: float, col: Color) -> void:
	var side := d.orthogonal() * w * 0.5
	var tip := from + d * length
	var body := tip - d * minf(w, length * 0.3)
	n.draw_colored_polygon(PackedVector2Array([from + side, body + side, body - side, from - side]), Color(col, 0.16))
	n.draw_colored_polygon(PackedVector2Array([body + side * 1.6, tip, body - side * 1.6]), Color(col, 0.35))
	n.draw_polyline(PackedVector2Array([from + side, body + side, body + side * 1.6, tip, body - side * 1.6, body - side, from - side]), Color(col, 0.85), 2.0, true)
