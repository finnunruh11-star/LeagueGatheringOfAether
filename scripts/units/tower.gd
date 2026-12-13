class_name Tower
extends Unit
## Defensive tower or Nexus. Towers shoot minions first, champions last
## (unless a champion attacks an allied champion nearby). Destroy the enemy Nexus to win.

const TURRET_ART := preload("res://assets/structures/classic_guardian.svg")
const NEXUS_ART := preload("res://assets/structures/nexus.svg")
const CRYSTAL_ART := preload("res://assets/structures/crystal.svg")
const TURRET_ART_SIZE := Vector2(200, 300)
const TURRET_ART_SCALE := 1.0
const TREELINE_ART_SIZE := Vector2(240, 360)
const TREELINE_ART_ORIGIN := Vector2(-120, -334)
const TERRAIN_RADIUS := 88.4
const NEXUS_ART_SIZE := Vector2(208, 146)
const NEXUS_CORE_Y := -77.0
static var _treeline_art: Texture2D


var is_nexus := false
var is_inhibitor := false
var is_nexus_turret := false
var lane := 0
var order := 0
var think_t := 0.0
var ramp := 0
var last_target_id := 0
var target_id := 0
var glow: Sprite2D
var plates_remaining := 0
var _plate_base_armor := 40.0
var _plate_base_mr := 40.0
var _plate_bonus := 0.0
var _bulwark_stacks := 0
var _bulwark_until := 0.0
var _last_minion := -100.0


static func prepare_art(map_id: String) -> bool:
	if map_id != "twisted_treeline" or _treeline_art != null:
		return true
	var art := load("res://assets/structures/treeline_sentinel.svg")
	if art is Texture2D:
		_treeline_art = art
		return true
	push_error("Could not load Twisted Treeline turret artwork.")
	return false


func setup(d: Dictionary) -> void:
	kind = "tower"
	is_structure = true
	team = int(d.team)
	is_nexus = str(d.get("kind", "tower")) == "nexus"
	is_inhibitor = d.get("kind") == "inhibitor"
	is_nexus_turret = d.get("kind") == "nexus_turret"
	lane = int(d.get("lane", 0))
	order = int(d.get("order", 0))
	base_stats.hp_regen = 0.0
	base_stats.move_speed = 0.0
	base_stats.vision = 1095.0
	if is_nexus:
		base_stats.max_hp = 5500.0
		base_stats.hp_regen = 20.0
		base_stats.armor = 20.0
		base_stats.magic_resist = 0.0
		base_stats.attack_damage = 0.0
		base_radius = 62.0
		display_name = "Nexus"
	elif is_inhibitor:
		base_stats.max_hp = 4000.0
		base_stats.hp_regen = 15.0
		base_stats.armor = 20.0
		base_stats.magic_resist = 0.0
		base_stats.attack_damage = 0.0
		base_radius = 38.0
		gold_value = 50.0
		display_name = "Inhibitor"
	else:
		base_stats.max_hp = 2700.0 if is_nexus_turret else (5000.0 if order == 0 else (3600.0 if order == 1 else 3300.0))
		base_stats.armor = 40.0 if order == 0 and not is_nexus_turret else 55.0
		base_stats.magic_resist = base_stats.armor
		base_stats.attack_damage = 182.0 if order == 0 and not is_nexus_turret else 195.0
		base_stats.attack_speed = 0.833
		base_stats.attack_range = 750.0
		base_radius = TERRAIN_RADIUS
		display_name = "Nexus Turret" if is_nexus_turret else "Turret"
	var stat_key := "nexus_stats" if is_nexus else ("inhibitor_stats" if is_inhibitor else "tower_stats")
	var ov = world.map.data.get(stat_key, {})
	if ov is Dictionary:
		for k in ov:
			base_stats[k] = float(ov[k])
	if world.treeline != null and not is_nexus and not is_inhibitor:
		var enemies := 0
		for p in world.config.players.values():
			if int(p.team) != team:
				enemies += 1
		base_stats.max_hp = (1900.0 if is_nexus_turret else [900.0, 1100.0, 1500.0][clampi(order, 0, 2)]) + 250.0 * enemies
		base_stats.attack_damage = 150.0 if is_nexus_turret else [152.0, 160.0, 170.0][clampi(order, 0, 2)]
		base_stats.armor = 100.0
		base_stats.magic_resist = 100.0
		base_stats.attack_speed = 2.083 if is_nexus_turret else (1.25 if order == 2 else 0.833)
		base_stats.hp_regen = 1.0 if is_nexus_turret else 0.0
		display_name = "Nexus Turret" if is_nexus_turret else ["Outer Turret", "Inner Turret", "Inhibitor Turret"][clampi(order, 0, 2)]
	if bool(world.map.data.get("historical_economy", false)) and not is_nexus and not is_inhibitor \
			and not is_nexus_turret and order == 0 and world.time < MatchEconomy.PLATE_END:
		plates_remaining = 5
		_plate_base_armor = base_stats.armor
		_plate_base_mr = base_stats.magic_resist
		_plate_bonus = -25.0
		base_stats.armor += _plate_bonus
		base_stats.magic_resist += _plate_bonus
	color = Game.TEAM_COLORS[team]
	attack_def = {"ranged": true, "speed": 1300.0, "color": (_energy_color() if world.treeline != null else color).lightened(0.5), "size": 10.0, "sprite": "", "char": "", "on_hit": []}
	global_position = d.pos


func is_protected() -> bool:
	return world != null and world.is_protected(self)


func muzzle() -> Vector2:
	return global_position + _turret_core()


func _think(delta: float) -> void:
	if world.treeline != null and not is_nexus and not is_inhibitor:
		_refresh_minion_presence()
		stats_dirty = true
	if bool(world.map.data.get("historical_economy", false)) and not is_nexus and not is_inhibitor:
		_refresh_minion_presence()
	update_plates()
	if is_nexus or is_inhibitor:
		attack_target = null
		return
	if attack_target != null and (not valid_target(attack_target) or global_position.distance_to(attack_target.global_position) > attack_reach(attack_target)):
		attack_target = null
	think_t -= delta
	if attack_target == null and think_t <= 0.0:
		think_t = 0.2
		attack_target = _pick()
	target_id = attack_target.net_id if attack_target != null else 0
	if attack_target == null:
		last_target_id = 0
		ramp = 0


func _extra_stats(st: Dictionary, _mult: Dictionary) -> void:
	if world.treeline == null or is_nexus or is_inhibitor:
		return
	var base: float = base_stats.attack_damage
	var cap: float = 250.0 if is_nexus_turret or order == 2 else base + 28.0
	st.attack_damage = minf(base + 4.0 * floorf(world.time / 60.0), cap)
	if world.time - _last_minion > 3.0:
		st.armor += 200.0
		st.magic_resist += 200.0


func update_plates(killer = null) -> void:
	if puppet or not bool(world.map.data.get("historical_economy", false)) or is_nexus or is_inhibitor or is_nexus_turret or order != 0:
		return
	var bonus := 0.0
	if world.time < MatchEconomy.PLATE_END:
		var remaining := clampi(ceili(maxf(hp, 0.0) / (stats.max_hp / 5.0)), 0, 5)
		if remaining < plates_remaining:
			var broken := plates_remaining - remaining
			plates_remaining = remaining
			_bulwark_stacks = mini(_bulwark_stacks + broken, 4)
			_bulwark_until = world.time + 20.0
			world.economy.local_gold(self, MatchEconomy.PLATE_GOLD * broken, killer)
		if world.time >= _bulwark_until:
			_bulwark_stacks = 0
		var enemies := 0
		for c: Champion in world.champions.values():
			if c.team != team and not c.dead and c.global_position.distance_to(global_position) <= 850.0 + c.radius:
				enemies += 1
		bonus = -25.0 + 35.0 * (5 - plates_remaining) + 45.0 * maxi(enemies - 1, 0) * _bulwark_stacks
	else:
		plates_remaining = 0
		_bulwark_stacks = 0
	if not is_equal_approx(bonus, _plate_bonus):
		_plate_bonus = bonus
		base_stats.armor = _plate_base_armor + bonus
		base_stats.magic_resist = _plate_base_mr + bonus
		recompute_stats()


func take_damage(amount: float, source = null, dtype := "physical", hit := {}) -> float:
	if bool(world.map.data.get("historical_economy", false)) and not is_inhibitor and not is_nexus:
		update_plates()
		_refresh_minion_presence()
		if world.time - _last_minion > 3.0:
			amount = 0.0 if dtype == "true" else amount / 3.0
		if plates_remaining > 0:
			if source is Minion or (source is Champion and bool(source.attack_def.get("ranged", false))):
				amount *= 0.83
			if world.time < 300.0 and world.map.lane_name(lane).to_lower() in ["top", "mid"]:
				amount *= 0.5
	return super.take_damage(amount, source, dtype, hit)


func _refresh_minion_presence() -> void:
	for u: Unit in world.units:
		if u is Minion and not u.dead and u.team != team and u.global_position.distance_to(global_position) <= 900.0:
			_last_minion = world.time
			return


func _pick() -> Unit:
	var best: Unit = null
	var best_score := INF
	for u in world.units:
		if u.team == team or u.team > 1 or u.dead or u.is_structure or u.is_ward or not u.targetable() or not u.visible_to(team):
			continue
		var d := global_position.distance_to(u.global_position)
		if d > attack_reach(u):
			continue
		var score: float = d + (2000.0 if u.is_champion else 0.0) + u.aggro_priority
		if score < best_score:
			best_score = score
			best = u
	return best


func aggro(attacker: Unit) -> void:
	if not is_nexus and not is_inhibitor and not dead and valid_target(attacker) and global_position.distance_to(attacker.global_position) <= attack_reach(attacker):
		attack_target = attacker


func attack_damage_against(t) -> float:
	ramp = ramp + 1 if t.net_id == last_target_id else 0
	last_target_id = t.net_id
	if t is Minion:
		var fraction: float = {"melee": 0.45, "ranged": 0.70, "siege": 0.14, "super": 0.07}[t.minion_type]
		return t.stats.max_hp * fraction * (1.0 + t.stats.armor / 100.0)
	if not t.is_champion:
		return maxf(stats.attack_damage, t.stats.max_hp * 0.45)
	return stats.attack_damage * (1.0 + 0.3 * mini(ramp, 5))


func net_state() -> PackedFloat32Array:
	var s := super.net_state()
	s.append(target_id)
	s.append_array([plates_remaining, _bulwark_until])
	return s


func apply_net_state(s: PackedFloat32Array) -> void:
	var was_dead := dead
	super.apply_net_state(s)
	if dead != was_dead:
		collision_layer = 0 if dead else 1
	target_id = int(s[NET_BASE])
	plates_remaining = int(s[NET_BASE + 1])
	_bulwark_until = s[NET_BASE + 2]


func _draw_overlay(n: Node2D) -> void:
	super._draw_overlay(n)
	if dead:
		return
	var w := bar_width()
	if world.treeline != null and not is_nexus and not is_inhibitor:
		n.draw_rect(Rect2(-w * 0.5, bar_top(), w, bar_height()).grow(1.0), Color("b39760"), false, 1.0)
	if plates_remaining > 0:
		for i in range(1, 5):
			var x := -w * 0.5 + w * i / 5.0
			n.draw_line(Vector2(x, bar_top()), Vector2(x, bar_top() + bar_height()), Color("14141a"), 3.0)
			n.draw_line(Vector2(x, bar_top()), Vector2(x, bar_top() + bar_height()), Color("e9d2a4"), 1.0)
	if world.economy.objective_team == 1 - team and world.economy.objective_value(self) > 0.0:
		var gold := roundi(world.economy.objective_value(self) * world.economy.objective_multiplier)
		n.draw_rect(Rect2(-w * 0.5, bar_top(), w, bar_height()).grow(3), Color("f0c45d"), false, 2.0)
		n.draw_string(ThemeDB.fallback_font, Vector2(-w * 0.5, bar_top() - 5), "+%dg objective" % gold,
			HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color("f0c45d"))


func _on_death() -> void:
	if is_inhibitor:
		world.schedule(300.0, _restore_inhibitor)


func _restore_inhibitor() -> void:
	dead = false
	flags = 0
	anim = ANIM_IDLE
	hp = stats.max_hp
	collision_layer = 1
	world.fx("announce", {"text": "%s Inhibitor respawned!" % Game.TEAM_NAMES[team], "color": team_color()})


func bar_width() -> float:
	return 156.0 if is_nexus else (90.0 if is_inhibitor else 106.0)


func ground_offset() -> Vector2:
	if world.treeline != null and not is_nexus and not is_inhibitor:
		return Vector2.ZERO
	return super.ground_offset()


func bar_height() -> float:
	return 12.0


func bar_top() -> float:
	if is_inhibitor:
		return -radius * 2.35 - 10.0
	return -(142.0 if is_nexus else (294.0 if world.treeline != null else 278.0)) * _art_scale() - 10.0


func _art_scale() -> float:
	return radius / 62.0 if is_nexus else radius / TERRAIN_RADIUS


func _turret_core() -> Vector2:
	if world.treeline != null and not is_nexus and not is_inhibitor:
		return Vector2(-78, -268) * _art_scale()
	return Vector2(36, -105) * _art_scale()


func _energy_color() -> Color:
	if world.treeline != null and not is_nexus and not is_inhibitor:
		return Color("68aef2") if team == 0 else Color("bf64ed")
	return team_color()


func _ready() -> void:
	super._ready()
	if not is_inhibitor:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	glow = Sprite2D.new()
	glow.texture = Vfx.glow()
	glow.material = Vfx.add_material()
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if is_nexus:
		glow.position = _nexus_core()
	elif is_inhibitor:
		glow.position = Vector2(0, -radius * 1.75)
	else:
		glow.position = _turret_core()
	add_child(glow)


func _process(delta: float) -> void:
	super._process(delta)
	glow.visible = not dead
	var pulse := 0.5 + 0.5 * sin(life * (2.0 if is_nexus else 3.0))
	glow.modulate = Color(_energy_color().lightened(0.2), 0.45 + 0.25 * pulse)
	var glow_size := 3.2 if is_nexus else (1.9 if is_inhibitor else 1.9 * TURRET_ART_SCALE)
	glow.scale = Vector2.ONE * radius * glow_size / 64.0 * (0.9 + 0.15 * pulse)
	if is_nexus:
		glow.position.y = _nexus_core().y


func _draw_body() -> void:
	var tc := _energy_color()
	var r := radius
	if dead:
		for st in [[Vector2(-0.4, 0.2), 0.45], [Vector2(0.35, 0.3), 0.4], [Vector2(0, -0.1), 0.5], [Vector2(0.5, -0.25), 0.3]]:
			draw_circle(st[0] * r, st[1] * r, Color(0.32, 0.32, 0.35))
			draw_circle(st[0] * r + Vector2(-2, -3), st[1] * r * 0.6, Color(0.42, 0.42, 0.45))
		return
	var c := tc.lerp(Color.WHITE, 0.55) if flash > 0.0 else tc
	var stone := Color(0.42, 0.42, 0.47) if flash <= 0.0 else Color(0.8, 0.8, 0.85)
	if is_nexus:
		_draw_nexus_art(c)
	elif is_inhibitor:
		draw_circle(Vector2(0, r * 0.15), r * 1.05, stone.darkened(0.35))
		draw_circle(Vector2.ZERO, r * 0.95, stone)
		draw_arc(Vector2.ZERO, r * 0.78, life * 0.6, life * 0.6 + TAU, 48, Color(c, 0.7), 3.0, true)
		for i in 6:
			var a := i * TAU / 6.0 + life * 0.6
			draw_circle(Vector2.from_angle(a) * r * 0.78, 4.0, c.lightened(0.4))
		var h := r * (1.25 + 0.06 * sin(life * 2.0))
		var crystal := PackedVector2Array([Vector2(0, -h), Vector2(r * 0.42, -r * 0.2), Vector2(0, r * 0.35), Vector2(-r * 0.42, -r * 0.2)])
		draw_colored_polygon(crystal, c.darkened(0.15))
		draw_colored_polygon(PackedVector2Array([Vector2(0, -h), Vector2(r * 0.42, -r * 0.2), Vector2(0, -r * 0.05)]), c.lightened(0.35))
	else:
		_draw_turret_art(c)


func _draw_turret_art(c: Color) -> void:
	var s := _art_scale()
	var core := _turret_core()
	var stone_tint := Color(1.15, 1.15, 1.15) if flash > 0.0 else Color.WHITE
	if world.treeline != null:
		draw_texture_rect(_treeline_art, Rect2(TREELINE_ART_ORIGIN * s, TREELINE_ART_SIZE * s), false,
			stone_tint.lerp(c, 0.12))
		var energy := c.lightened(0.35 if target_id != 0 else 0.18)
		_draw_crystal(core, Vector2(38, 98) * s, energy)
		draw_arc(core, 29 * s, life * 0.35, life * 0.35 + PI * 1.4, 32, Color(energy, 0.6), 2.0 * s, true)
		for side in [-1.0, 1.0]:
			draw_line(Vector2(7 + side * 7, -232) * s, Vector2(7 + side * 15, -234) * s, Color(energy, 0.6), 1.5 * s)
		return
	draw_texture_rect(TURRET_ART, Rect2(Vector2(-100, -278) * s, TURRET_ART_SIZE * s), false, stone_tint)
	var energy := c.lightened(0.35 if target_id != 0 else 0.18)
	draw_arc(core, 17 * s, 0.0, TAU, 32, Color(energy, 0.8), 2.0 * s, true)
	_draw_crystal(core, Vector2(22, 42) * s, energy)
	draw_line(Vector2(-21, -201) * s, Vector2(-12, -199) * s, energy, 2.0 * s)
	draw_line(Vector2(7, -199) * s, Vector2(17, -201) * s, energy, 2.0 * s)


func _nexus_core() -> Vector2:
	return Vector2(0, NEXUS_CORE_Y + sin(life * 1.9) * 5.0) * _art_scale()


func _draw_nexus_art(c: Color) -> void:
	var s := _art_scale()
	var core := _nexus_core()
	var stone_tint := Color(1.15, 1.15, 1.15) if flash > 0.0 else Color.WHITE
	draw_texture_rect(NEXUS_ART, Rect2(Vector2(-104, -101) * s, NEXUS_ART_SIZE * s), false, stone_tint)
	var orbit := core + Vector2(0, 14) * s
	_draw_nexus_orbit(orbit, c, false)
	_draw_crystal(core, Vector2(73, 110) * s, c.lightened(0.28))
	_draw_nexus_orbit(orbit, c, true)
	_draw_crystal(Vector2(0, 15) * s, Vector2(15, 20) * s, c.lightened(0.35))
	for side in [-1.0, 1.0]:
		_draw_crystal(Vector2(82 * side, -57) * s, Vector2(12, 16) * s, c)


func _draw_crystal(center: Vector2, dimensions: Vector2, tint: Color) -> void:
	draw_texture_rect(CRYSTAL_ART, Rect2(center - dimensions * 0.5, dimensions), false, tint)


func _draw_nexus_orbit(center: Vector2, c: Color, front: bool) -> void:
	var radii := Vector2(58, 18) * _art_scale()
	var start := 0.0 if front else PI
	var color := Color(c.lightened(0.5), 0.75 if front else 0.42)
	var points := PackedVector2Array()
	for i in 25:
		points.append(center + Vector2.from_angle(start + PI * i / 24.0) * radii)
	draw_polyline(points, color, 2.0 * _art_scale(), true)
	for i in 3:
		var offset := Vector2.from_angle(fposmod(life * 0.9 + TAU * i / 3.0, TAU)) * radii
		if (offset.y >= 0.0) == front:
			_draw_crystal(center + offset, Vector2(11, 15) * _art_scale(), c.lightened(0.5))


## Range warning and targeting line (not affected by hit squash).
func _draw_extra() -> void:
	var lc = world.local_champion if world != null else null
	if dead or is_nexus or is_inhibitor or lc == null or lc.dead or team == lc.team:
		return
	var reach := attack_reach(lc)
	var d := global_position.distance_to(lc.global_position)
	if d > reach + 350.0:
		return
	var hot: bool = target_id != 0 and target_id == lc.net_id
	var pulse := 0.5 + 0.5 * sin(life * 12.0)
	var col := Color(1, 0.22, 0.18, 0.55 + 0.4 * pulse) if hot else Color(team_color(), 0.18 + 0.4 * clampf(1.0 - (d - reach) / 350.0, 0.0, 1.0))
	draw_arc(Vector2.ZERO, reach, 0, TAU, 96, col, 4.0 if hot else 2.0, true)
	if hot:
		var from := _turret_core()
		var to: Vector2 = lc.global_position - global_position
		draw_line(from, to, Color(1, 0.2, 0.15, 0.35 + 0.35 * pulse), 6.0)
		draw_line(from, to, Color(1, 0.75, 0.7, 0.8), 2.0)
