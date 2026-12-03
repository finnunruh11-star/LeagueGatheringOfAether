class_name JunglePlant
extends Unit

const KINDS := {
	"blast_cone": ["Blast Cone", Color("f86f50")],
	"scryers_bloom": ["Scryer's Bloom", Color("6cd8f0")],
	"honeyfruit": ["Honeyfruit", Color("91dd69")],
	"fruit": ["Honeyfruit pickup", Color("b0ed71")],
}
const BLAST_RADIUS := 390.0
const FRUIT_LIFETIME := 20.0

var plant_type := ""
var respawn_delay := 0.0


func setup(d: Dictionary) -> void:
	kind = "jungle_plant"
	team = 2
	plant_type = str(d.plant)
	var info: Array = KINDS[plant_type]
	display_name = info[0]
	color = info[1]
	base_radius = 25.0 if plant_type == "fruit" else 60.0
	base_stats.max_hp = 1.0
	base_stats.vision = 0.0
	global_position = d.pos
	respawn_delay = float(d.get("respawn", 0.0))


func targetable() -> bool:
	return plant_type != "fruit" and super.targetable()


func take_damage(_amount: float, _source = null, _dtype := "physical", _hit := {}) -> float:
	return 0.0


func activate(attacker: Unit) -> void:
	if puppet or not targetable() or not (attacker is Champion):
		return
	dead = true
	var origin := global_position
	var dir := attacker.global_position.direction_to(origin)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT * attacker.facing
	match plant_type:
		"blast_cone":
			for ch: Champion in world.champions.values():
				if not ch.targetable() or ch.global_position.distance_to(origin) > BLAST_RADIUS:
					continue
				Effects.run({"type": "knockback", "distance": 900.0, "duration": 0.55, "arc": 125.0, "over_walls": true},
					{"target": ch, "origin": origin, "dir": dir})
		"scryers_bloom":
			for distance in [400.0, 1000.0, 1600.0]:
				Effects.run({"type": "sight", "radius": 525.0, "duration": 4.0},
					{"pos": origin + dir * distance, "team": attacker.team})
			for u: Unit in world.units:
				var offset := u.global_position - origin
				if not u.dead and u.team != attacker.team and (u.is_champion or u.is_ward) \
						and offset.length() <= 2100.0 and absf(dir.angle_to(offset)) <= PI / 5.0:
					var id := "scryers_bloom_%d" % attacker.team
					u.add_status({"type": "reveal", "id": id, "time": 3.0, "team": attacker.team, "keep_longer": true}, attacker, id)
		"honeyfruit":
			for i in 5:
				var at := origin + dir.rotated(TAU * i / 5.0) * 145.0
				var fruit := world.spawn("jungle_plant", {"plant": "fruit", "pos": world.map.nearest_open(at)})
				world.despawn_later(fruit, FRUIT_LIFETIME)
	world.fx("blast", {"pos": origin, "radius": BLAST_RADIUS if plant_type == "blast_cone" else 125.0, "color": color})
	if respawn_delay > 0.0:
		world.schedule(respawn_delay, world.spawn.bind("jungle_plant", {"plant": plant_type, "pos": origin, "respawn": respawn_delay}))
	world.despawn(self)


func _think(_delta: float) -> void:
	if plant_type != "fruit":
		return
	for ch: Champion in world.champions.values():
		if not ch.targetable() or ch.global_position.distance_to(global_position) > 85.0:
			continue
		ch.heal(maxf(6.0 + 2.0 * ch.level, ch.stats.max_hp * 0.035), null, true, false)
		ch.restore_mana(ch.stats.max_mana * 0.035)
		ch.add_status({"type": "slow", "time": 0.25, "amount": 0.35}, null, "honeyfruit")
		world.despawn(self)
		return


func _draw_body() -> void:
	if plant_type == "fruit":
		draw_circle(Vector2(0, -13), 24.0, Color("253a22"))
		draw_circle(Vector2(0, -16), 19.0, color)
		return
	var bloom := Vector2(0, -52)
	draw_line(Vector2.ZERO, bloom, Color("4a8246"), 15.0, true)
	for side in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(0, -8), Vector2(side * 43.0, -29),
			Vector2(side * 30.0, -39), Vector2(0, -31)]), Color("66ae58"))
	var petals := 5 if plant_type != "blast_cone" else 7
	for i in petals:
		var tip := bloom + Vector2.from_angle(i * TAU / petals) * 24.0
		draw_circle(tip, 17.0, color.darkened(0.35))
		draw_circle(tip + Vector2(0, -4), 12.0, color)
	draw_circle(bloom, 15.0, color.lightened(0.43))


func _draw_overlay(_n: Node2D) -> void:
	pass
