class_name SpectralWall
extends Node2D
## A temporary wall (the "wall" effect, e.g. Nad's Spectral Wall). Nobody can walk through it: units collide
## with it like terrain, paths go around it, and knockbacks slam into it (their "on_wall" effects go off).
## Projectiles, basic attacks, abilities and sight pass through it. Units standing where it rises are moved
## out to the side they were on. Everyone sees it (like terrain); it flickers out over its last half second.

const FADE := 0.5
const RISE := 0.15
const HEIGHT := 80.0   # how tall the shimmering curtain is drawn above its footprint

var world: World
var net_id := 0
var puppet := false
var team := 0
var axis := Vector2.RIGHT   # along the wall's length
var length := 500.0
var thickness := 50.0
var duration := 4.0
var color := Color(0.62, 0.85, 1.0)
var life := 0.0
var _wall_id := 0


## The "wall" effect: raises a wall centered on the target spot ("at", default "pos"), turned to face the
## caster (it runs across the line from the caster to that spot).
static func effect_run(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c := Effects._caster(ctx)
	if w == null or c == null:
		return
	var center := Effects._pos(e.get("at", "pos"), ctx)
	var facing: Vector2 = center - c.global_position
	if facing.length() < 1.0:
		facing = ctx.get("dir", Vector2.RIGHT)
	w.spawn("wall", {"pos": center, "axis": facing.normalized().orthogonal(), "team": int(ctx.get("team", 0)),
		"color": Effects._color(e, ctx, Color(0.62, 0.85, 1.0)),
		"length": maxf(Effects.num(e.get("length"), ctx, 500.0), 10.0),
		"thickness": maxf(Effects.num(e.get("thickness"), ctx, 50.0), 10.0),
		"duration": maxf(Effects.num(e.get("duration"), ctx, 4.0), 0.1)})


func setup(d: Dictionary) -> void:
	global_position = d.pos
	axis = Vector2(d.get("axis", Vector2.RIGHT)).normalized()
	team = int(d.get("team", 0))
	length = float(d.get("length", length))
	thickness = float(d.get("thickness", thickness))
	duration = float(d.get("duration", duration))
	color = d.get("color", color)
	if world == null or world.map == null:
		return
	# Every machine routes paths around it (the HUD's path line); only the host simulates collisions.
	_wall_id = world.map.add_temp_wall(global_position, axis, Vector2(length, thickness) * 0.5)
	if not puppet:
		_build_body()
		_clear_way()
		_repath()


func _build_body() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(length, thickness)
	cs.shape = sh
	cs.rotation = axis.angle()
	body.add_child(cs)
	add_child(body)


## Host: units standing where the wall rises are moved out to the side they were on (dashes fly over it,
## and units that ignore terrain ignore it too).
func _clear_way() -> void:
	var n := axis.orthogonal()
	var half := Vector2(length, thickness) * 0.5
	for u in world.units:
		if u.dead or u.is_structure or u.is_ward or u.collision_mask == 0 or (u.forced != null and u.forced.dash):
			continue
		var rel: Vector2 = u.global_position - global_position
		var r: float = u.pathing_radius()
		var side := rel.dot(n)
		if absf(rel.dot(axis)) > half.x + r * 0.7 or absf(side) >= half.y + r:
			continue
		var to: Vector2 = u.global_position + n * ((half.y + r + 2.0) * (1.0 if side >= 0.0 else -1.0) - side)
		if world.map.is_wall(to):
			to = world.map.nearest_open(to)
		u.global_position = to
		u.path = PackedVector2Array()


## Host: walking units plan their routes again (around the new wall, or through where it stood).
func _repath() -> void:
	for u in world.units:
		if is_instance_valid(u) and not u.is_structure:
			u.path = PackedVector2Array()


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended:
		return
	life += delta
	if life >= duration:
		world.despawn(self)


func _exit_tree() -> void:
	if _wall_id == 0 or world == null or not is_instance_valid(world.map):
		return
	world.map.remove_temp_wall(_wall_id)
	_wall_id = 0
	if not puppet and not world.ended:
		_repath()


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([life])


func apply_net_state(s: PackedFloat32Array) -> void:
	if s.size() > 0:
		life = s[0]


func _process(delta: float) -> void:
	if puppet:
		life += delta
	queue_redraw()


func _draw() -> void:
	var rise := clampf(life / RISE, 0.0, 1.0)
	var fade := clampf((duration - life) / FADE, 0.0, 1.0)
	var a := fade * (1.0 if fade >= 1.0 else 0.7 + 0.3 * sin(life * 40.0))
	if a <= 0.0:
		return
	var hl := length * 0.5 * (0.3 + 0.7 * rise)
	var ht := thickness * 0.5
	var foot := GameMap.rect_poly(Vector2.ZERO, axis, Vector2(hl, ht))
	draw_colored_polygon(foot, Color(color, 0.38 * a))
	var outline := foot.duplicate()
	outline.append(foot[0])
	draw_polyline(outline, Color(color.lightened(0.4), 0.9 * a), 2.0, true)
	var p1 := -axis * hl
	var p2 := axis * hl
	# The curtain rises from the center line; a wall running up and down the screen is seen edge-on (none).
	var lift := absf(axis.x)
	var up := Vector2(0, -HEIGHT * rise * lift)
	if lift * hl * HEIGHT > 400.0:
		draw_polygon(PackedVector2Array([p1, p2, p2 + up, p1 + up]),
			PackedColorArray([Color(color, 0.3 * a), Color(color, 0.3 * a), Color(color, 0.0), Color(color, 0.0)]))
		var streaks := maxi(int(length / 45.0), 3)
		for i in streaks:
			var f := fposmod(float(i) / streaks + life * 0.12, 1.0)
			var base := p1.lerp(p2, f)
			draw_line(base, base + up * (0.45 + 0.4 * sin(life * 3.0 + i * 1.7)), Color(color.lightened(0.5), 0.45 * a), 2.0, true)
		draw_line(p1 + up, p2 + up, Color(color.lightened(0.3), 0.3 * a), 2.0, true)
	draw_line(p1, p2, Color(1, 1, 1, 0.75 * a), 3.0, true)
	for p in [p1, p2]:
		draw_circle(p, ht * 0.6, Color(color.lightened(0.3), 0.6 * a))
