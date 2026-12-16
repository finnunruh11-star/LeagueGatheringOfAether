class_name SiegeHerald
extends Unit

var owner_id := 0
var rider_id := 0
var charge_available := true
var charge_time := 0.0
var charge_dir := Vector2.RIGHT
var desired_dir := Vector2.RIGHT
var struck := {}
var target_tower: Tower
var age := 0.0
var charge_cooldown := 0.0


func setup(d: Dictionary) -> void:
	kind = "siege_herald"
	team = int(d.team)
	owner_id = int(d.get("owner", 0))
	display_name = "Rift Herald"
	color = Color("a967d2")
	base_radius = 100.0
	base_stats.max_hp = 6000.0
	base_stats.attack_damage = 150.0
	base_stats.attack_speed = 0.4
	base_stats.attack_range = 200.0
	base_stats.move_speed = 325.0
	base_stats.armor = 60.0
	base_stats.magic_resist = 50.0
	base_stats.vision = 900.0
	base_stats.hp_regen = 0.0
	attack_def = {"ranged": false, "speed": 0.0, "color": color, "size": 8.0, "sprite": "", "char": "", "on_hit": []}
	global_position = d.pos
	separate = true


func mount(champion: Champion) -> bool:
	if not charge_available or charge_time > 0.0:
		return false
	rider_id = champion.net_id
	champion.command("stop", [])
	champion.move_dir = Vector2.ZERO
	champion.add_status({"type": "untargetable", "time": 15.0}, champion, "herald_rider")
	champion.add_status({"type": "root", "time": 15.0}, champion, "herald_rider")
	champion.add_status({"type": "silence", "time": 15.0}, champion, "herald_rider")
	_start_charge()
	return true


func command_from(champion: Champion, key: String, args: Array) -> bool:
	if champion.net_id != rider_id:
		return false
	if key in ["move", "amove", "steer"] and not args.is_empty() and args[0] is Vector2 and args[0].is_finite():
		var direction: Vector2 = args[0] if key == "steer" else args[0] - global_position
		if direction.length_squared() > 0.001:
			desired_dir = direction.normalized()
		return true
	return key != "ping"


func _start_charge() -> void:
	charge_available = false
	charge_time = 14.0
	struck.clear()
	if is_instance_valid(target_tower):
		charge_dir = global_position.direction_to(target_tower.global_position)
	else:
		charge_dir = Vector2.RIGHT if team == 0 else Vector2.LEFT
	desired_dir = charge_dir
	cancel_attack_windup()
	attack_target = null


func _think(delta: float) -> void:
	age += delta
	charge_cooldown = maxf(charge_cooldown - delta, 0.0)
	if age >= 240.0:
		_finish_charge(false)
		die(null)
		return
	var rider = world.entities.get(rider_id)
	if rider_id != 0:
		if not (rider is Champion) or rider.dead:
			_finish_charge(false)
		else:
			rider.teleport(global_position)
	if is_instance_valid(target_tower) and target_tower.dead:
		target_tower = null
		charge_available = true
		charge_cooldown = 5.0
	if charge_time > 0.0:
		charge_time -= delta
		charge_dir = charge_dir.rotated(clampf(charge_dir.angle_to(desired_dir), -1.5 * delta, 1.5 * delta))
		if rider_id != 0:
			for enemy in world.query(global_position, radius + 80.0, team):
				if not struck.has(enemy.net_id):
					struck[enemy.net_id] = true
					_charge_hit(enemy)
		for tower: Tower in world.structures:
			if tower.team != team and not tower.dead and not tower.is_protected() \
					and global_position.distance_to(tower.global_position) <= radius + tower.radius:
				_impact(tower)
				return
		if charge_time <= 0.0:
			_finish_charge(false, false)
		elif world.map.is_wall(global_position + charge_dir * (radius + 20.0)):
			_finish_charge(false)
		return
	if not is_instance_valid(target_tower):
		var best := INF
		for tower: Tower in world.structures:
			if tower.team == team or tower.dead or tower.is_protected() or tower.is_inhibitor or tower.is_nexus:
				continue
			var distance := global_position.distance_squared_to(tower.global_position)
			if distance < best:
				best = distance
				target_tower = tower
	if is_instance_valid(target_tower):
		if charge_available and charge_cooldown <= 0.0 and global_position.distance_to(target_tower.global_position) < 1000.0:
			_start_charge()
		else:
			attack_target = target_tower if global_position.distance_to(target_tower.global_position) <= attack_reach(target_tower) else null
			move_goal = target_tower.global_position if attack_target == null else null


func _act(delta: float) -> void:
	if charge_time > 0.0:
		var speed := lerpf(150.0, 600.0, clampf((14.0 - charge_time) / 5.0, 0.0, 1.0))
		if is_instance_valid(target_tower) and charge_dir.dot(global_position.direction_to(target_tower.global_position)) > 0.7:
			speed *= 1.75
		velocity = charge_dir * speed
	else:
		super._act(delta)


func _charge_hit(enemy: Unit) -> void:
	enemy.take_damage(250.0, self, "true", {"proc": true})
	if enemy.dead or enemy.has_status("stasis") or enemy.has_status("invulnerable"):
		return
	var previous = enemy.forced
	enemy.knockback(Vector2.ZERO, 1.0, false, self, "herald_charge")
	if enemy.forced != null and not is_same(enemy.forced, previous):
		world.fx("arc", {"v": enemy.net_id, "d": 1.0, "h": 100.0})


func _impact(tower: Tower) -> void:
	var rider = world.entities.get(rider_id)
	tower.take_damage(2000.0 + 750.0 * clampf((world.jungle.average_level() - 1.0) / 17.0, 0.0, 1.0),
		self, "true", {"proc": true})
	if rider is Champion:
		world.jungle.spawn_mites(rider, tower, 5 + int(world.jungle.grub_stacks[team]))
		rider.add_status({"type": "shield", "amount": 200.0, "time": 3.0}, rider, "herald_eject")
	_finish_charge(true)


func _finish_charge(hit_tower: bool, lose_health := true) -> void:
	if charge_time <= 0.0 and rider_id == 0:
		return
	charge_time = 0.0
	if lose_health and not dead:
		hp = maxf(hp * 0.34, 1.0)
	var rider = world.entities.get(rider_id)
	if rider is Champion:
		rider.statuses = rider.statuses.filter(func(s): return str(s.get("key", "")) != "herald_rider")
		rider.stats_dirty = true
		var distance: float = (700.0 if hit_tower else 200.0) + 0.75 * rider.stats.attack_range
		var destination: Vector2 = world.map.clamp_inside(global_position - charge_dir * distance)
		if world.map.is_wall(destination):
			destination = global_position
		rider.teleport(destination)
		world.jungle.riders.erase(rider_id)
		world.sync_jungle()
	rider_id = 0


func _on_death() -> void:
	_finish_charge(false, false)
	world.despawn_later(self, 1.0)


func _draw_body() -> void:
	var c := body_color()
	draw_circle(Vector2.ZERO, radius, c.darkened(0.5))
	draw_circle(Vector2(0, -radius * 0.1), radius * 0.85, c)
	draw_arc(Vector2.ZERO, radius * 0.7, 0.0, TAU, 28, c.lightened(0.4), 5.0)
	draw_circle(Vector2(facing * radius * 0.35, -radius * 0.25), radius * 0.22, Color("d5fa8a"))
	draw_circle(Vector2(facing * radius * 0.4, -radius * 0.25), radius * 0.09, Color("312349"))
