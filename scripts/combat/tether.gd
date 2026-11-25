class_name Tether
extends Node2D
## A link between two units (the "tether" effect, e.g. Ava's E drain stream). Host: runs the effect's
## `effects` every `interval` while the target stays within `range`, then `on_complete` (still in
## range when `duration` ends) or `on_break` (got out of range first). Both teams see it; it turns
## red and thin as the target nears the edge of the range.

var world: World
var net_id := 0
var puppet := false
var a_id := 0
var b_id := 0
var max_range := 545.0
var duration := 3.0
var color := Color(0.55, 0.25, 0.8)
var life := 0.0

var effect := {}
var ctx := {}
var caster = null
var target = null
var interval := 0.1
var ticks := 0
var total_ticks := 30
var _tick_t := 0.0


## The "tether" effect: links the caster to the target. Runs `effects` every `interval` while the
## target stays within `range`; `on_complete` when `duration` runs out in range, `on_break` if it
## gets out of range first. Untargetability doesn't break it; death of either side ends it.
static func effect_run(e: Dictionary, c: Dictionary) -> void:
	var w = Game.world
	var from = c.get("caster")
	var to = c.get("target")
	if not (is_instance_valid(from) and from is Unit) or not (is_instance_valid(to) and to is Unit) or to == from or to.dead or from.dead:
		return
	if to.team != from.team and Effects._blocked(to, c):
		return
	var tt = w.spawn("tether", {"a": from.net_id, "b": to.net_id, "range": Effects.num(e.get("range"), c, float(c.get("range", 600.0))),
		"duration": Effects.num(e.get("duration"), c, 3.0), "color": Effects._color(e, c)})
	tt.init_server(e, Effects.sub(c), from, to)


func setup(d: Dictionary) -> void:
	a_id = int(d.get("a", 0))
	b_id = int(d.get("b", 0))
	max_range = float(d.get("range", 545.0))
	duration = maxf(float(d.get("duration", 3.0)), 0.05)
	color = d.get("color", color)
	z_index = 5


func init_server(e: Dictionary, c: Dictionary, from: Unit, to: Unit) -> void:
	effect = e
	ctx = c
	caster = from
	target = to
	interval = maxf(Effects.num(e.get("interval"), c, 0.1), 0.05)
	total_ticks = maxi(int(round(duration / interval)), 1)
	_tick_t = interval


func _in_range() -> bool:
	return caster.global_position.distance_to(target.global_position) <= max_range + target.radius


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended:
		return
	life += delta
	if not is_instance_valid(caster) or not is_instance_valid(target) or caster.dead or target.dead:
		world.despawn(self)
		return
	if not _in_range():
		Effects.run(effect.get("on_break"), Effects.sub(ctx, {"target": target, "pos": target.global_position, "origin": caster.global_position}))
		world.despawn(self)
		return
	_tick_t -= delta
	while _tick_t <= 0.0 and ticks < total_ticks:
		_tick_t += interval
		ticks += 1
		Effects.run(effect.get("effects"), Effects.sub(ctx, {"target": target, "pos": target.global_position, "origin": caster.global_position}))
		if target.dead:
			world.despawn(self)
			return
	if ticks >= total_ticks and life >= duration - 0.001:
		Effects.run(effect.get("on_complete"), Effects.sub(ctx, {"target": target, "pos": target.global_position, "origin": caster.global_position}))
		world.despawn(self)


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
	if world == null:
		return
	var a = world.entities.get(a_id)
	var b = world.entities.get(b_id)
	if not (a is Node2D and b is Node2D):
		return
	var pa: Vector2 = a.global_position - global_position + Vector2(0, -20)
	var pb: Vector2 = b.global_position - global_position + Vector2(0, -20)
	var stretch: float = clampf(pa.distance_to(pb) / maxf(max_range, 1.0), 0.0, 1.0)
	var danger: float = clampf((stretch - 0.6) / 0.4, 0.0, 1.0)
	var col: Color = color.lerp(Color(1.0, 0.25, 0.25), danger)
	var pulse: float = 0.5 + 0.5 * sin(life * 12.0)
	var width: float = lerpf(7.0, 2.0, danger) + pulse
	draw_line(pa, pb, Color(col, 0.25), width + 6.0, true)
	draw_line(pa, pb, col, width, true)
	# Progress toward the final hit: a bead travelling from Ava to the target.
	var prog: float = clampf(life / duration, 0.0, 1.0)
	draw_circle(pa.lerp(pb, prog), 5.0 + 2.0 * pulse, col.lightened(0.4))
