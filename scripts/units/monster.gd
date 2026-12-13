class_name Monster
extends Unit
## Neutral jungle monster (team 2). It waits at its camp until something damages it; then the
## whole camp fights back (see Jungle.provoke). If its target leaves the leash range around the
## camp, or nobody that hit the camp is left, it walks home and resets to full health.
## Stats grow with the average champion level when the camp spawns. The Rift Scuttler never
## fights - it wanders along the river.

const KINDS := {
	"vilemaw": {"name": "Vilemaw", "hp": 5931.0, "ad": 100.0, "as": 0.658, "range": 600.0,
		"armor": 75.0, "mr": 45.0, "ms": 0.0, "radius": 135.0, "gold": 190.0, "xp": 290.0,
		"shape": "spider", "color": "8797bd", "epic": true, "special": "web", "special_cd": 8.0},
	"giant_wolf": {"name": "Giant Wolf", "hp": 1220.0, "ad": 40.0, "as": 0.679, "range": 175.0, "armor": 9.0,
		"mr": 0.0, "ms": 430.0, "radius": 38.0, "gold": 68.0, "xp": 90.0, "shape": "wolf", "color": "737b94", "large": true},
	"lesser_wolf": {"name": "Wolf", "hp": 390.0, "ad": 15.0, "as": 0.658, "range": 150.0, "armor": 6.0,
		"mr": 0.0, "ms": 420.0, "radius": 24.0, "gold": 14.0, "xp": 30.0, "shape": "wolf", "color": "828a9d"},
	"wraith": {"name": "Wraith", "hp": 1150.0, "ad": 52.0, "as": 0.638, "range": 300.0, "ranged": true, "armor": 15.0,
		"mr": 0.0, "ms": 350.0, "radius": 38.0, "gold": 70.0, "xp": 90.0, "shape": "wraith", "color": "70b4c8", "large": true},
	"lesser_wraith": {"name": "Lesser Wraith", "hp": 230.0, "ad": 18.0, "as": 0.638, "range": 300.0, "ranged": true, "armor": 5.0,
		"mr": 0.0, "ms": 350.0, "radius": 24.0, "gold": 12.0, "xp": 30.0, "shape": "wraith", "color": "798aaa"},
	"big_golem": {"name": "Big Golem", "hp": 1340.0, "ad": 70.0, "as": 0.613, "range": 150.0, "armor": 12.0,
		"mr": 0.0, "ms": 300.0, "radius": 48.0, "gold": 81.0, "xp": 120.0, "shape": "golem", "color": "619ea1", "large": true},
	"lesser_golem": {"name": "Golem", "hp": 480.0, "ad": 33.0, "as": 0.613, "range": 150.0, "armor": 12.0,
		"mr": 0.0, "ms": 300.0, "radius": 30.0, "gold": 14.0, "xp": 50.0, "shape": "golem", "color": "778c91"},
	"blue_sentinel": {"name": "Blue Sentinel", "hp": 1800.0, "ad": 42.0, "as": 0.49, "range": 150.0, "armor": 10.0,
		"mr": 0.0, "ms": 330.0, "radius": 52.0, "gold": 90.0, "xp": 95.0, "shape": "golem", "color": "4a7fe0", "large": true},
	"red_brambleback": {"name": "Red Brambleback", "hp": 1800.0, "ad": 42.0, "as": 0.49, "range": 150.0, "armor": 10.0,
		"mr": 0.0, "ms": 330.0, "radius": 52.0, "gold": 90.0, "xp": 95.0, "shape": "golem", "color": "d8503a", "large": true},
	"gromp": {"name": "Gromp", "hp": 1500.0, "ad": 45.0, "as": 0.42, "range": 250.0, "ranged": true, "armor": 0.0, "mr": 0.0,
		"ms": 330.0, "radius": 46.0, "gold": 80.0, "xp": 120.0, "shape": "frog", "color": "7ea84c", "large": true},
	"greater_murk_wolf": {"name": "Greater Murk Wolf", "hp": 1100.0, "ad": 28.0, "as": 0.63, "range": 175.0, "armor": 10.0,
		"mr": 0.0, "ms": 380.0, "radius": 38.0, "gold": 55.0, "xp": 80.0, "shape": "wolf", "color": "6c7088", "large": true},
	"murk_wolf": {"name": "Murk Wolf", "hp": 320.0, "ad": 12.0, "as": 0.63, "range": 150.0, "armor": 0.0, "mr": 0.0,
		"ms": 380.0, "radius": 24.0, "gold": 15.0, "xp": 20.0, "shape": "wolf", "color": "7a7e94"},
	"crimson_raptor": {"name": "Crimson Raptor", "hp": 800.0, "ad": 16.0, "as": 0.67, "range": 300.0, "ranged": true,
		"armor": 15.0, "mr": 0.0, "ms": 350.0, "radius": 34.0, "gold": 35.0, "xp": 30.0, "shape": "bird", "color": "d0583a", "large": true},
	"raptor": {"name": "Raptor", "hp": 250.0, "ad": 7.0, "as": 0.67, "range": 300.0, "ranged": true, "armor": 0.0, "mr": 0.0,
		"ms": 350.0, "radius": 20.0, "gold": 10.0, "xp": 13.0, "shape": "bird", "color": "c87a4a"},
	"ancient_krug": {"name": "Ancient Krug", "hp": 1000.0, "ad": 40.0, "as": 0.61, "range": 150.0, "armor": 15.0, "mr": 0.0,
		"ms": 300.0, "radius": 48.0, "gold": 50.0, "xp": 80.0, "shape": "rock", "color": "8c7c62", "large": true},
	"krug": {"name": "Krug", "hp": 450.0, "ad": 20.0, "as": 0.61, "range": 150.0, "armor": 10.0, "mr": 0.0,
		"ms": 300.0, "radius": 30.0, "gold": 20.0, "xp": 40.0, "shape": "rock", "color": "9a8a70"},
	"rift_scuttler": {"name": "Rift Scuttler", "hp": 900.0, "ad": 0.0, "as": 0.0, "range": 0.0, "armor": 40.0, "mr": 40.0,
		"ms": 200.0, "radius": 36.0, "gold": 70.0, "xp": 115.0, "shape": "crab", "color": "62c0c8", "passive": true},
	"dragon": {"name": "Drake", "hp": 3500.0, "ad": 100.0, "as": 0.5, "range": 500.0, "ranged": true, "dtype": "magic",
		"armor": 21.0, "mr": 30.0, "ms": 330.0, "radius": 80.0, "gold": 0.0, "xp": 300.0, "shape": "drake", "color": "e86a2a",
		"epic": true, "special": "breath", "special_cd": 7.0},
	"elder_dragon": {"name": "Elder Dragon", "hp": 6400.0, "ad": 150.0, "as": 0.5, "range": 500.0, "ranged": true, "dtype": "magic",
		"armor": 120.0, "mr": 70.0, "ms": 330.0, "radius": 90.0, "gold": 0.0, "xp": 450.0, "shape": "drake", "color": "b8a8ff",
		"epic": true, "special": "breath", "special_cd": 6.0},
	"baron": {"name": "Baron Nashor", "hp": 9000.0, "ad": 150.0, "as": 0.75, "range": 650.0, "ranged": true, "dtype": "magic",
		"armor": 120.0, "mr": 70.0, "ms": 0.0, "radius": 110.0, "gold": 0.0, "xp": 800.0, "shape": "baron", "color": "9a4ad8",
		"epic": true, "special": "acid", "special_cd": 6.0},
	"rift_herald": {"name": "Rift Herald", "hp": 7125.0, "ad": 99.5, "as": 0.4, "range": 250.0,
		"armor": 60.0, "mr": 50.0, "ms": 325.0, "radius": 100.0, "gold": 100.0, "xp": 306.0, "shape": "crab", "color": "a65bc7", "epic": true},
	"void_grub": {"name": "Voidgrub", "hp": 1500.0, "ad": 22.5, "as": 0.5, "range": 500.0, "ranged": true,
		"armor": 0.0, "mr": 0.0, "ms": 350.0, "radius": 48.0, "gold": 20.0, "xp": 75.0, "shape": "frog", "color": "a66dd1", "large": true},
	"void_mite": {"name": "Voidmite", "hp": 220.0, "ad": 8.5, "as": 2.0, "range": 125.0,
		"armor": 0.0, "mr": 0.0, "ms": 420.0, "radius": 22.0, "gold": 1.0, "xp": 0.0, "shape": "frog", "color": "c184dc"},
}
const ELEMENT_COLORS := {"infernal": "e8602a", "mountain": "b48c5a", "ocean": "3aa0d8", "cloud": "c8dcef", "hextech": "53aee8", "chemtech": "9dcf4c", "elder": "b8a8ff"}

## Wiki camp tooltips give discrete level tables: health caps at 12, AD keeps growing.
const TREELINE_LEVEL_STATS := {
	"giant_wolf": {
		"hp": [1220, 1220, 1281, 1342, 1403, 1525, 1647, 1769, 1891, 2013, 2135, 2440, 2440, 2440, 2440, 2440, 2440, 2440],
		"ad": [40, 40, 44, 48, 52, 56, 60, 64, 68, 76, 84, 92, 100, 108, 116, 124, 132, 140]},
	"lesser_wolf": {
		"hp": [390, 390, 410, 429, 449, 488, 527, 566, 605, 644, 683, 780, 780, 780, 780, 780, 780, 780],
		"ad": [15, 15, 17, 18, 20, 21, 23, 24, 26, 29, 32, 35, 38, 41, 44, 47, 50, 53]},
	"wraith": {
		"hp": [1150, 1150, 1208, 1265, 1323, 1438, 1553, 1668, 1783, 1898, 2013, 2300, 2300, 2300, 2300, 2300, 2300, 2300],
		"ad": [52, 52, 57, 62, 68, 73, 78, 83, 88, 99, 109, 120, 130, 140, 151, 161, 172, 182]},
	"lesser_wraith": {
		"hp": [230, 230, 242, 253, 265, 288, 311, 334, 357, 380, 403, 460, 460, 460, 460, 460, 460, 460],
		"ad": [18, 18, 20, 22, 23, 25, 27, 29, 31, 34, 38, 41, 45, 49, 52, 56, 59, 63]},
	"big_golem": {
		"hp": [1340, 1340, 1407, 1474, 1541, 1675, 1809, 1944, 2077, 2211, 2345, 2680, 2680, 2680, 2680, 2680, 2680, 2680],
		"ad": [70, 70, 77, 84, 91, 98, 105, 112, 119, 133, 147, 161, 175, 189, 203, 217, 231, 245]},
	"lesser_golem": {
		"hp": [480, 480, 504, 528, 552, 600, 648, 696, 744, 792, 840, 960, 960, 960, 960, 960, 960, 960],
		"ad": [33, 33, 36, 40, 43, 46, 50, 53, 56, 63, 69, 76, 83, 89, 96, 102, 109, 116]}
}

var kind_id := ""
var info := {}
var camp_id := -1
var home := Vector2.ZERO
var leash := 900.0
var element := ""
var resetting := false
var passive := false
var epic := false
var large := false
var think_t := 0.0
var special_t := 3.0
var route := PackedVector2Array()
var route_i := 0
var route_dir := 1
var mite_timer := 12.0
var lifespan := 20.0
var gaze_target_id := 0
var vilemaw_web := false


func setup(d: Dictionary) -> void:
	kind = "monster"
	team = 2
	kind_id = str(d.get("kind", "murk_wolf"))
	info = KINDS.get(kind_id, KINDS.murk_wolf)
	camp_id = int(d.get("camp", -1))
	element = str(d.get("element", ""))
	display_name = str(info.name)
	if element != "" and kind_id == "dragon":
		display_name = "%s Drake" % element.capitalize()
	passive = bool(info.get("passive", false))
	epic = bool(info.get("epic", false))
	large = bool(info.get("large", false)) or epic
	var lvl := maxf(float(d.get("level", 1.0)), 1.0)
	var hp_mult := 1.0 + 0.06 * (lvl - 1.0)
	base_stats.max_hp = float(info.hp) * hp_mult + float(d.get("bonus_hp", 0.0))
	base_stats.attack_damage = float(info.ad) * (1.0 + 0.07 * (lvl - 1.0))
	if kind_id == "void_grub":
		base_stats.max_hp = 250.0 + 250.0 * world.time / 60.0
		base_stats.attack_damage = 10.0 + 2.5 * world.time / 60.0
	elif kind_id == "void_mite":
		base_stats.max_hp = 20.0 + 40.0 * world.time / 60.0
		base_stats.attack_damage = 6.0 + 0.5 * world.time / 60.0
	base_stats.attack_speed = float(info["as"])
	base_stats.attack_range = float(info.range)
	base_stats.armor = float(info.armor)
	base_stats.magic_resist = float(info.mr)
	base_stats.move_speed = float(info.ms)
	base_stats.hp_regen = 0.0
	base_stats.vision = 0.0
	base_radius = float(info.radius)
	gold_value = float(info.gold)
	xp_value = float(info.xp) * 1.25 * (1.0 + 0.08 * (lvl - 1.0))
	if world.treeline != null and TREELINE_LEVEL_STATS.has(kind_id):
		var index := clampi(int(lvl) - 1, 0, 17)
		var native: Dictionary = TREELINE_LEVEL_STATS[kind_id]
		base_stats.max_hp = float(native.hp[index]) + float(d.get("bonus_hp", 0.0))
		base_stats.attack_damage = float(native.ad[index])
		xp_value = float(info.xp)
	if kind_id == "vilemaw":
		base_stats.max_hp = 5931.0 + 150.0 * floorf(world.time / 60.0)
		base_stats.attack_damage = 113.0 + 8.0 * floorf(world.time / 60.0)
		xp_value = 290.0
		attack_def = {}
	if bool(world.map.data.get("historical_economy", false)):
		match kind_id:
			"dragon":
				gold_value = 25.0
				xp_value = 150.0 + 20.0 * clampf(lvl - 6.0, 0.0, 9.0)
			"baron":
				gold_value = 25.0
				xp_value = 800.0
			"elder_dragon":
				gold_value = 100.0
				xp_value = 830.0
	color = Color(ELEMENT_COLORS.get(element, info.color))
	attack_def = {"ranged": bool(info.get("ranged", false)), "speed": 1100.0, "color": color.lightened(0.35), "size": 9.0 if epic else 6.0,
		"sprite": "", "char": "", "on_hit": [], "damage_type": str(info.get("dtype", "physical"))}
	home = d.get("home", d.pos)
	leash = float(d.get("leash", 900.0))
	route = d.get("route", PackedVector2Array())
	global_position = d.pos


func _think(delta: float) -> void:
	if kind_id == "void_mite":
		lifespan -= delta
		if lifespan <= 0.0:
			world.despawn(self)
			return
		if not is_instance_valid(attack_target) or attack_target.dead:
			attack_target = world.nearest_enemy(global_position, team, 1000.0, false, false, false)
		return
	if kind_id == "void_grub" and is_instance_valid(attack_target) and not attack_target.dead:
		mite_timer -= delta
		if mite_timer <= 0.0:
			mite_timer = 12.0
			for i in 4:
				var at := global_position + Vector2.from_angle(TAU * i / 4.0) * 80.0
				var mite: Monster = world.spawn("monster", {"kind": "void_mite", "pos": at, "home": at, "camp": -1, "level": 1.0, "leash": 1000.0})
				mite.attack_target = attack_target
	if passive:
		_wander()
		return
	if resetting:
		attack_target = null
		hp = minf(hp + stats.max_hp * 0.3 * delta, stats.max_hp)
		move_goal = home
		if global_position.distance_to(home) < 30.0:
			_finish_reset()
		return
	if attack_target != null and (not valid_target(attack_target) or global_position.distance_to(home) > leash
			or attack_target.global_position.distance_to(home) > leash + 150.0):
		attack_target = null
		think_t = 0.0
	think_t -= delta
	if think_t <= 0.0:
		think_t = 0.25
		if attack_target == null:
			attack_target = world.jungle.next_target(self)
			if attack_target == null and (hp < stats.max_hp or global_position.distance_to(home) > 60.0):
				start_reset()
				return
	if attack_target == null:
		move_goal = home if global_position.distance_to(home) > 40.0 else null
	elif info.has("special"):
		if kind_id == "vilemaw":
			for enemy: Unit in world.query(global_position, 900.0, team):
				if enemy.targetable() and global_position.distance_squared_to(enemy.global_position) < global_position.distance_squared_to(attack_target.global_position):
					attack_target = enemy
		special_t -= delta
		if special_t <= 0.0 and global_position.distance_to(attack_target.global_position) < 900.0:
			special_t = float(info.special_cd)
			_special(attack_target)


func start_reset() -> void:
	resetting = true
	gaze_target_id = 0
	attack_target = null
	cancel_attack_windup()
	statuses = statuses.filter(func(s): return not s.type in HARD_CC)
	stats_dirty = true
	if world.jungle != null:
		world.jungle.forget(camp_id)


func _finish_reset() -> void:
	resetting = false
	hp = stats.max_hp
	move_goal = null
	special_t = 3.0


## Something damaged the camp: fight it unless it's out of the leash range.
func provoke(src: Unit) -> void:
	if passive or dead or not is_instance_valid(src) or src.team == team:
		return
	if src.global_position.distance_to(home) > leash + 150.0:
		return
	if resetting:
		resetting = false
	if attack_target == null or not valid_target(attack_target):
		attack_target = src


func on_damaged(_amount: float, src) -> void:
	if world.jungle != null and is_instance_valid(src):
		world.jungle.provoke(camp_id, src)


func on_attack_hit(target, _crit := false) -> void:
	if kind_id == "vilemaw" and is_instance_valid(target) and not target.dead:
		_vilemaw_shred(target, 4 if global_position.distance_to(target.global_position) > 250.0 else 1)
	if kind_id == "rift_herald" and target is Unit and target.team != team:
		gaze_target_id = target.net_id


func take_damage(amount: float, source = null, dtype := "physical", hit := {}) -> float:
	if kind_id == "rift_herald" and gaze_target_id != 0 and is_instance_valid(source) \
			and source is Unit and source.net_id == gaze_target_id and not bool(hit.get("raw", false)):
		amount *= 0.5
	return super.take_damage(amount, source, dtype, hit)


## Rift Scuttler: walks back and forth along its river route.
func _wander() -> void:
	if route.size() < 2:
		move_goal = null
		return
	if move_goal == null or global_position.distance_to(route[route_i]) < 40.0:
		var nxt := route_i + route_dir
		if nxt < 0 or nxt >= route.size():
			route_dir = -route_dir
			nxt = route_i + route_dir
		route_i = clampi(nxt, 0, route.size() - 1)
	move_goal = route[route_i]


## Dragon breath (a line) or Baron's acid pool (a circle under the target) - telegraphed first.
func _special(t: Unit) -> void:
	if kind_id == "vilemaw":
		vilemaw_web = not vilemaw_web
		if vilemaw_web:
			world.fx("telegraph", {"pos": global_position, "radius": 900.0, "dur": 1.0, "color": Color("b4c8e6"), "team": team})
			world.schedule(1.0, _vilemaw_pull)
		else:
			var from := global_position
			var to := from + from.direction_to(t.global_position) * 850.0
			world.fx("beam_warn", {"from": from, "to": to, "width": 160.0, "color": color, "dur": 0.8, "team": team})
			world.schedule(0.8, _vilemaw_slam.bind(from, to))
		return
	var lvl := float(world.jungle.average_level()) if world.jungle != null else 1.0
	if info.special == "breath":
		var dir := global_position.direction_to(t.global_position)
		var from := global_position + dir * radius * 0.5
		var to := from + dir * 800.0
		world.fx("beam_warn", {"from": from, "to": to, "width": 180.0, "color": color, "dur": 0.8, "team": team})
		world.schedule(0.8, _breath.bind(from, to, 90.0 + 12.0 * lvl))
	else:
		var at := t.global_position
		world.fx("telegraph", {"pos": at, "radius": 320.0, "color": color, "dur": 0.9, "team": team})
		world.schedule(0.9, _acid.bind(at, 150.0 + 14.0 * lvl))


func _vilemaw_pull() -> void:
	if dead or resetting:
		return
	for u: Unit in world.query(global_position, 900.0, team):
		var offset := global_position - u.global_position
		u.knockback(offset.normalized() * maxf(offset.length() - radius - u.radius, 0.0), 0.5, false, self)
		u.add_status({"type": "stun", "time": 0.5}, self, "vilemaw_web")
		world.fx("beam", {"from": global_position, "to": u.global_position, "color": Color("bdcfe4"), "width": 4.0})


func _vilemaw_slam(from: Vector2, to: Vector2) -> void:
	if dead or resetting:
		return
	world.fx("beam", {"from": from, "to": to, "width": 90.0, "color": color})
	for u: Unit in world.query_line(from, to, 80.0, team):
		u.take_damage(stats.attack_damage, self, "physical", {"aoe": true})
		for i in 3:
			world.schedule(float(i), _vilemaw_shred.bind(u, 5))


func _vilemaw_shred(u: Unit, amount: int) -> void:
	if not is_instance_valid(u) or u.dead:
		return
	var previous := u.find_status("vilemaw_corrosion")
	var stacks := mini(int(previous.get("stacks", 0)) + amount, 60)
	u.add_status({"type": "buff", "id": "vilemaw_corrosion", "name": "Vilemaw Corrosion", "description": "Each stack reduces armor and magic resist by 0.5, up to 60 stacks.",
		"stacks": stacks, "add": {"armor": -0.5 * stacks, "magic_resist": -0.5 * stacks}, "mult": {}, "time": 10.0}, self, "vilemaw_corrosion")


func _breath(from: Vector2, to: Vector2, dmg: float) -> void:
	if dead:
		return
	world.fx("beam", {"from": from, "to": to, "color": color, "width": 60.0})
	for u in world.query_line(from, to, 90.0, team):
		u.take_damage(dmg, self, "magic", {"vfx": "burst", "col": color, "aoe": true})


func _acid(at: Vector2, dmg: float) -> void:
	if dead:
		return
	world.fx("blast", {"pos": at, "radius": 320.0, "color": color})
	for u in world.query(at, 320.0, team):
		u.take_damage(dmg, self, "magic", {"vfx": "burst", "col": color, "aoe": true})
		u.add_status({"type": "slow", "amount": 0.35, "time": 1.5}, self, "baron_acid")


func _on_death() -> void:
	world.despawn_later(self, 1.0)


func bar_width() -> float:
	return 160.0 if epic else (82.0 if large else 50.0)


func bar_height() -> float:
	return 12.0 if epic else super.bar_height()


func bar_top() -> float:
	return -radius * 1.3 - 14.0


# ---------------------------------------------------------------- drawing ---

func _draw_body() -> void:
	var c := body_color()
	var dark := c.darkened(0.45)
	var r := radius
	var f := facing
	match str(info.shape):
		"spider":
			draw_circle(Vector2(0, r * 0.3), r * 1.5, Color(0, 0, 0, 0.3))
			for side in [-1.0, 1.0]:
				for i in 4:
					var start := Vector2(side * r * 0.4, r * (0.3 - 0.25 * i))
					var joint := Vector2(side * r * (1.3 + 0.12 * i), r * (1.05 - 0.7 * i))
					var tip := joint + Vector2(side * r * 0.55, r * (0.45 - 0.3 * i))
					var normal := start.direction_to(joint).orthogonal() * r
					draw_colored_polygon(PackedVector2Array([start + normal * 0.1, start - normal * 0.1,
						joint - normal * 0.055, joint + normal * 0.08]), Color("283046"))
					draw_colored_polygon(PackedVector2Array([start + normal * 0.06, joint + normal * 0.06, joint]), c.lightened(0.08))
					draw_colored_polygon(PackedVector2Array([joint + normal * 0.08, joint - normal * 0.05, tip]), Color("58647c"))
					draw_line(joint + normal * 0.06, tip, Color("bec8d6"), r * 0.016, true)
					draw_colored_polygon(PackedVector2Array([joint, joint + Vector2(side * r * 0.18, -r * 0.18),
						joint + Vector2(side * r * 0.03, r * 0.06)]), Color("c1c9d6"))
					for hair in 3:
						var p := start.lerp(joint, 0.35 + hair * 0.2)
						draw_line(p, p - normal * 0.18 + Vector2(0, -r * 0.08), Color("424b63"), r * 0.014, true)
			var hull := PackedVector2Array()
			for i in 14:
				var angle := TAU * i / 14.0
				hull.append(Vector2(cos(angle) * r * 0.72, sin(angle) * r * 0.92 + r * 0.25))
			draw_colored_polygon(hull, Color("30384f"))
			for i in hull.size():
				draw_colored_polygon(PackedVector2Array([Vector2(-r * 0.12, r * 0.15), hull[i],
					hull[(i + 1) % hull.size()]]), c.darkened(0.12 + 0.28 * float(i) / hull.size()))
			for i in 6:
				var y := r * (-0.25 + i * 0.21)
				var width := r * (0.44 + 0.18 * sin(i * PI / 6.0))
				draw_polyline(PackedVector2Array([Vector2(-width, y), Vector2(-r * 0.1, y + r * 0.12),
					Vector2(width, y)]), Color("374058"), r * 0.06, true)
				draw_line(Vector2(-width, y - r * 0.025), Vector2(-r * 0.1, y + r * 0.085), Color("a4b0c6"), r * 0.02, true)
				for side in [-1.0, 1.0]:
					draw_colored_polygon(PackedVector2Array([Vector2(side * width, y), Vector2(side * (width + r * 0.13), y - r * 0.12),
						Vector2(side * (width - r * 0.06), y + r * 0.1)]), Color("74819b"))
			var head := PackedVector2Array([Vector2(-0.39, -0.48), Vector2(-0.45, -0.8), Vector2(-0.23, -1.07),
				Vector2(0.23, -1.07), Vector2(0.45, -0.8), Vector2(0.39, -0.48), Vector2(0, -0.36)])
			for i in head.size(): head[i] *= r
			draw_colored_polygon(head, Color("40485e"))
			draw_colored_polygon(PackedVector2Array([head[0], head[1], head[2], Vector2(0, -r * 0.66), head[6]]), Color("9ca8b9"))
			draw_colored_polygon(PackedVector2Array([head[2], head[3], head[4], Vector2(0, -r * 0.66)]), Color("78859d"))
			for i in 4:
				var eye := Vector2((i - 1.5) * r * 0.16, -r * 0.75 + absf(i - 1.5) * r * 0.08)
				draw_circle(eye, r * 0.065, Color("25263e"))
				draw_circle(eye, r * 0.035, Color("d88bdd"))
				draw_circle(eye + Vector2(-r * 0.01, -r * 0.01), r * 0.012, Color("fce7ff"))
			for side in [-1.0, 1.0]:
				for i in 2:
					draw_circle(Vector2(side * r * (0.29 + i * 0.07), -r * (0.83 + i * 0.07)), r * 0.02, Color("cb8ed7"))
				var fang := PackedVector2Array([Vector2(side * r * 0.17, -r * 0.99), Vector2(side * r * 0.32, -r * 1.18),
					Vector2(side * r * 0.12, -r * 1.42), Vector2(side * r * 0.18, -r * 1.16)])
				draw_colored_polygon(fang, Color("d5dce7"))
				draw_line(fang[0], fang[1], Color("929fb9"), r * 0.025, true)
			draw_string(ThemeDB.fallback_font, Vector2(-r * 0.6, -r * 1.7), "VILEMAW",
				HORIZONTAL_ALIGNMENT_CENTER, r * 1.2, 18, Color("c9b7e3"))
		"golem":
			draw_circle(Vector2(0, r * 0.1), r, dark)
			draw_circle(Vector2(0, -r * 0.05), r * 0.88, Color(0.42, 0.4, 0.38))
			draw_circle(Vector2(-r * 0.62, r * 0.05), r * 0.36, Color(0.36, 0.34, 0.32))
			draw_circle(Vector2(r * 0.62, r * 0.05), r * 0.36, Color(0.36, 0.34, 0.32))
			draw_circle(Vector2(0, -r * 0.15), r * 0.38, c)
			draw_circle(Vector2(0, -r * 0.15), r * 0.2, c.lightened(0.6))
			draw_circle(Vector2(f * r * 0.25, -r * 0.62), r * 0.09, c.lightened(0.7))
		"frog":
			draw_set_transform(Vector2(0, r * 0.1), 0.0, Vector2(1.2, 0.8))
			draw_circle(Vector2.ZERO, r, dark)
			draw_circle(Vector2(0, -r * 0.08), r * 0.9, c)
			draw_set_transform(Vector2.ZERO)
			for s in [-1.0, 1.0]:
				draw_circle(Vector2(s * r * 0.45, -r * 0.62), r * 0.24, Color(0.95, 0.9, 0.5))
				draw_circle(Vector2(s * r * 0.45 + f * 3.0, -r * 0.62), r * 0.11, Color(0.05, 0.05, 0.05))
			draw_arc(Vector2(f * r * 0.2, r * 0.05), r * 0.5, 0.3, 2.8, 12, dark, 3.0)
		"wolf":
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.25, 0.85))
			draw_circle(Vector2.ZERO, r, dark)
			draw_circle(Vector2(0, -r * 0.08), r * 0.86, c)
			draw_set_transform(Vector2.ZERO)
			var head := Vector2(f * r * 0.85, -r * 0.4)
			draw_circle(head, r * 0.5, c.lightened(0.1))
			for s in [-0.35, 0.35]:
				draw_colored_polygon(PackedVector2Array([head + Vector2(s * r, -r * 0.2), head + Vector2(s * r + 0.18 * r, -r * 0.75),
					head + Vector2(s * r + 0.32 * r, -r * 0.15)]), dark)
			draw_circle(head + Vector2(f * r * 0.18, -r * 0.05), r * 0.09, Color(0.7, 0.85, 1.0))
		"wraith":
			draw_circle(Vector2(0, -r * 0.25), r * 1.3, Color(c, 0.09))
			draw_colored_polygon(PackedVector2Array([Vector2(-r, r * 0.6), Vector2(-r * 0.65, -r * 0.7),
				Vector2(0, -r * 1.3), Vector2(r * 0.65, -r * 0.7), Vector2(r, r * 0.6),
				Vector2(r * 0.4, r * 0.2), Vector2(0, r), Vector2(-r * 0.4, r * 0.2)]), dark)
			draw_circle(Vector2(0, -r * 0.4), r * 0.45, c)
			for side in [-1, 1]:
				draw_line(Vector2(side * r * 0.17, -r * 0.55), Vector2(side * r * 0.32, -r * 0.5),
					Color("d4ffff"), 3.0, true)
				draw_arc(Vector2(0, r * 0.15), r * (0.65 if side == 1 else 0.4), 0.2, 2.9, 16, Color(c, 0.55), 2.0, true)
		"bird":
			draw_circle(Vector2.ZERO, r, dark)
			draw_circle(Vector2(0, -r * 0.1), r * 0.85, c)
			draw_colored_polygon(PackedVector2Array([Vector2(f * r * 0.7, -r * 0.35), Vector2(f * r * 1.45, -r * 0.15),
				Vector2(f * r * 0.7, r * 0.05)]), Color(0.95, 0.8, 0.35))
			for i in 3:
				draw_line(Vector2(-f * r * 0.6, -r * (0.6 - i * 0.25)), Vector2(-f * r * 1.2, -r * (0.95 - i * 0.2)), c.lightened(0.3), 3.0)
			draw_circle(Vector2(f * r * 0.35, -r * 0.4), r * 0.12, Color(0.1, 0.05, 0.02))
		"rock":
			var pts := PackedVector2Array()
			for i in 9:
				var a := TAU * i / 9.0
				pts.append(Vector2.from_angle(a) * r * (0.85 + 0.15 * sin(a * 3.0 + 1.0)))
			draw_colored_polygon(pts, dark)
			var inner := PackedVector2Array()
			for q in pts:
				inner.append(q * 0.86 + Vector2(0, -r * 0.08))
			draw_colored_polygon(inner, c)
			draw_circle(Vector2(f * r * 0.3, -r * 0.3), r * 0.12, Color(1.0, 0.6, 0.2))
			draw_circle(Vector2(f * r * 0.05, -r * 0.3), r * 0.12, Color(1.0, 0.6, 0.2))
		"crab":
			for i in 3:
				for s in [-1.0, 1.0]:
					draw_line(Vector2(s * r * 0.6, r * (0.1 * i)), Vector2(s * r * 1.25, r * (0.25 + 0.2 * i)), dark, 3.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.2, 0.75))
			draw_circle(Vector2.ZERO, r, dark)
			draw_circle(Vector2(0, -r * 0.1), r * 0.88, c)
			draw_circle(Vector2(0, -r * 0.2), r * 0.45, c.lightened(0.35))
			draw_set_transform(Vector2.ZERO)
			draw_circle(Vector2(-r * 0.3, -r * 0.62), r * 0.12, Color(0.05, 0.05, 0.05))
			draw_circle(Vector2(r * 0.3, -r * 0.62), r * 0.12, Color(0.05, 0.05, 0.05))
		"drake":
			for s in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([Vector2(s * r * 0.3, -r * 0.3), Vector2(s * r * 1.6, -r * 1.1),
					Vector2(s * r * 1.3, -r * 0.2), Vector2(s * r * 1.5, r * 0.25), Vector2(s * r * 0.4, r * 0.2)]), c.darkened(0.25))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.9, 1.1))
			draw_circle(Vector2.ZERO, r * 0.7, dark)
			draw_circle(Vector2(0, -r * 0.08), r * 0.62, c)
			draw_set_transform(Vector2.ZERO)
			var head := Vector2(f * r * 0.55, -r * 0.75)
			draw_circle(head, r * 0.32, c.lightened(0.1))
			draw_circle(head + Vector2(f * r * 0.12, -r * 0.05), r * 0.07, Color(1.0, 0.95, 0.6))
			draw_line(Vector2(-f * r * 0.3, r * 0.5), Vector2(-f * r * 1.1, r * 0.9), c.darkened(0.3), 6.0)
		"baron":
			for i in 5:
				var a := -PI * 0.5 + (i - 2) * 0.45
				draw_colored_polygon(PackedVector2Array([Vector2.from_angle(a - 0.12) * r * 0.75, Vector2.from_angle(a) * r * 1.35,
					Vector2.from_angle(a + 0.12) * r * 0.75]), c.lightened(0.3))
			draw_circle(Vector2.ZERO, r, dark)
			draw_circle(Vector2(0, -r * 0.06), r * 0.9, c)
			draw_circle(Vector2(0, -r * 0.1), r * 0.55, c.darkened(0.3))
			draw_circle(Vector2(f * r * 0.25, -r * 0.35), r * 0.12, Color(0.75, 1.0, 0.4))
			draw_circle(Vector2(f * r * -0.05, -r * 0.35), r * 0.12, Color(0.75, 1.0, 0.4))
		_:
			super._draw_body()
