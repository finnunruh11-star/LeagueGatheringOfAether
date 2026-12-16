class_name YareliBubble
extends Node2D
## Yareli's Sea Snare (E, characters/yareli): a bubble of pressurised water that seeks out one enemy.
## Aimed at the ground it leaves with a little momentum, slows to a hover at its spot and waits `hover_time`
## seconds for the nearest enemy to come within `detect` of it; then it chases that enemy. Aimed at an enemy it
## chases at once. It speeds up as it chases and turns ever tighter the closer it gets, so it arcs but never
## circles. The one enemy it reaches gets the effect's "on_hit" list (YareliKit.note_snare tells every screen).
## Host-simulated; clients interpolate the position. YareliFx.draw_bubble draws it.

const PHASES := ["launch", "hover", "home"]
const DETECT := 412.5
const TURN := 8.0            # radians per second it turns toward its target while far away...
const TURN_NEAR := 2400.0    # ...plus this much divided by the distance, so close up it turns on the spot

var world: World
var net_id := 0
var puppet := false
var team := 0
var owner_id := 0
var char_id := "yareli"
var radius := 30.0
var detect := DETECT
var hover_time := 3.5
var phase := "launch"
var phase_t := 0.0           # seconds in this phase
var life := 0.0
var vel := Vector2.ZERO
var target_id := 0
var from := Vector2.ZERO
var to := Vector2.ZERO
var launch_speed := 900.0
var launch_time := 0.4
var chase_start := 60.0
var chase_accel := 336.0
var chase_speed := 900.0
var chase_time := 4.0
var leash := 1400.0
var e := {}
var ctx := {}
var done := false

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0
var _under: Node2D
var _lit: Node2D


func setup(d: Dictionary) -> void:
	global_position = d.pos
	from = d.pos
	to = d.get("to", d.pos)
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	char_id = str(d.get("char", "yareli"))
	radius = float(d.get("radius", 30.0))
	detect = float(d.get("detect", DETECT))
	hover_time = float(d.get("hover", hover_time))
	launch_speed = maxf(float(d.get("launch_speed", launch_speed)), 50.0)
	chase_start = float(d.get("chase_start", chase_start))
	chase_accel = float(d.get("chase_accel", chase_accel))
	chase_speed = float(d.get("chase_speed", chase_speed))
	chase_time = float(d.get("chase_time", chase_time))
	leash = float(d.get("leash", 1400.0))
	target_id = int(d.get("target", 0))
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	# It leaves at launch_speed and slows evenly, so that it comes to rest exactly at its spot.
	launch_time = maxf(2.0 * from.distance_to(to) / launch_speed, 0.05)
	if target_id != 0:
		phase = "home"
		vel = dir * chase_start
	else:
		vel = dir * launch_speed
	net_from = global_position
	net_to = global_position


func init_server(effect: Dictionary, c: Dictionary) -> void:
	e = effect
	ctx = c


func owner() -> Champion:
	var o = world.entities.get(owner_id) if world != null else null
	return o if o is Champion else null


func _ready() -> void:
	_under = Node2D.new()
	_under.draw.connect(func() -> void: YareliFx.draw_bubble(self, _under, false))
	add_child(_under)
	_lit = Node2D.new()
	_lit.material = Vfx.add_material()
	_lit.draw.connect(func() -> void: YareliFx.draw_bubble(self, _lit, true))
	add_child(_lit)


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended or done:
		return
	life += delta
	phase_t += delta
	match phase:
		"launch":
			var k := minf(phase_t, launch_time)
			var dir := from.direction_to(to)
			global_position = from + dir * (launch_speed * k - 0.5 * launch_speed / launch_time * k * k)
			vel = dir * launch_speed * (1.0 - k / launch_time)
			if phase_t >= launch_time:
				_enter("hover")
				YareliKit.sound_at(world, char_id, "bubble_hover", global_position, -14.0)
		"hover":
			vel = Vector2.ZERO
			var t := _nearest()
			if t != null:
				lock(t)
			elif phase_t >= hover_time:
				pop()
		"home":
			var t = world.entities.get(target_id)
			if not YareliKit.snare_ok(team, t) or phase_t > chase_time or global_position.distance_to(from) > leash:
				pop()
				return
			var gap: Vector2 = t.global_position - global_position
			var d := gap.length()
			var speed := minf(maxf(vel.length(), chase_start) + chase_accel * delta, chase_speed)
			if d <= speed * delta + t.radius + radius * 0.5:
				_reach(t)
				return
			var heading := vel.normalized() if vel.length() > 1.0 else gap / d
			var rate := TURN + TURN_NEAR / maxf(d, 1.0)
			heading = heading.rotated(clampf(heading.angle_to(gap), -rate * delta, rate * delta))
			vel = heading * speed
			global_position += vel * delta


func _enter(next: String) -> void:
	phase = next
	phase_t = 0.0


## The nearest enemy its team can see inside the detection circle.
func _nearest() -> Unit:
	var best: Unit = null
	var best_d := INF
	for u: Unit in world.query(global_position, detect, team):
		if not YareliKit.snare_ok(team, u):
			continue
		var d := u.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = u
	return best


## A hovering bubble found its enemy.
func lock(t: Unit) -> void:
	target_id = t.net_id
	vel = global_position.direction_to(t.global_position) * chase_start
	_enter("home")
	var ch := owner()
	if ch != null:
		YareliKit._fx(ch, "snare_lock", {"p": global_position, "u": t.net_id})
	YareliKit.sound_at(world, char_id, "bubble_lock", global_position, -11.0)


func _reach(t: Unit) -> void:
	done = true
	var ch := owner()
	var c := Effects.sub(ctx, {"target": t, "pos": t.global_position,
		"origin": global_position - (vel.normalized() if vel.length() > 1.0 else Vector2.RIGHT) * 40.0})
	global_position = t.global_position
	if ch == null or Effects._blocked(t, c):
		_burst_fx()
	else:
		Effects.run(e.get("on_hit"), c)
		YareliKit.note_snare(ch, t)
	world.despawn(self)


## It ran out of time or lost its enemy.
func pop() -> void:
	if done:
		return
	done = true
	_burst_fx()
	world.despawn(self)


func _burst_fx() -> void:
	var ch := owner()
	if ch != null:
		YareliKit._fx(ch, "snare_pop", {"p": global_position})
	YareliKit.sound_at(world, char_id, "bubble_pop", global_position, -13.0)


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([global_position.x, global_position.y, PHASES.find(phase), target_id, phase_t, vel.x, vel.y])


func apply_net_state(s: PackedFloat32Array) -> void:
	net_from = global_position
	net_to = Vector2(s[0], s[1])
	net_t = 0.0
	phase = PHASES[clampi(int(s[2]), 0, PHASES.size() - 1)]
	target_id = int(s[3])
	phase_t = s[4]
	vel = Vector2(s[5], s[6])


func _process(delta: float) -> void:
	if puppet:
		life += delta
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	if _under != null:
		_under.queue_redraw()
		_lit.queue_redraw()
