class_name YareliVortex
extends Node2D
## Yareli's Riptide (R, characters/yareli): a vortex of water on the ground.
## For `warn` seconds it only warns. Then, for `pull` seconds, it contracts: its circle shrinks from `radius` to
## `end_radius` and its current grows from `pull_from` to `pull_to` units/s, both along the same ease-in curve
## (slowly at first, fast at the end). Every enemy inside the circle as it is now is dragged toward the middle - a
## current, not a stun: they can still act, walk out of the weak early pull, and dash out of it - never closer than
## `rest`; whoever is outside the shrinking circle is free. Then it implodes: the effect's "effects" list runs on
## every enemy inside `end_radius` (damage and the knock-up).
## Host-simulated; it never moves, so clients only need its timings (they come with the spawn) and its clock.
## YareliFx.draw_vortex draws it.

const LINGER := 0.7          # seconds it stays after the eruption, for the eruption to be drawn

var world: World
var net_id := 0
var puppet := false
var team := 0
var owner_id := 0
var char_id := "yareli"
var radius := 300.0         # at the start of the pull (and of the warning)
var end_radius := 100.0     # at the end of the pull: the implosion's reach
var curve := 1.6            # the contraction's curve: share of the way done = (time share) ^ curve
var warn := 0.75
var pull := 1.0
var rest := 35.0
var pull_from := 140.0      # units/s the current drags at the start of the pull...
var pull_to := 750.0        # ...and at its end
var life := 0.0
var pulling := false
var burst_done := false
var e := {}
var ctx := {}
var dragged := {}            # host: net ids of the units it has pulled

var _under: Node2D
var _lit: Node2D


func setup(d: Dictionary) -> void:
	global_position = d.pos
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	char_id = str(d.get("char", "yareli"))
	radius = float(d.get("radius", 300.0))
	end_radius = clampf(float(d.get("end_radius", radius)), 0.0, radius)
	curve = maxf(float(d.get("ease", 1.6)), 0.1)
	warn = float(d.get("warn", 0.75))
	pull = float(d.get("pull", 1.0))
	rest = float(d.get("rest", 35.0))
	pull_from = float(d.get("pull_from", 140.0))
	pull_to = float(d.get("pull_to", 750.0))
	z_index = -3             # on the ground, under the units


func init_server(effect: Dictionary, c: Dictionary) -> void:
	e = effect
	ctx = c


func owner() -> Champion:
	var o = world.entities.get(owner_id) if world != null else null
	return o if o is Champion else null


func _ready() -> void:
	_under = Node2D.new()
	_under.draw.connect(func() -> void: YareliFx.draw_vortex(self, _under, false))
	add_child(_under)
	_lit = Node2D.new()
	_lit.material = Vfx.add_material()
	_lit.draw.connect(func() -> void: YareliFx.draw_vortex(self, _lit, true))
	add_child(_lit)


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended:
		return
	life += delta
	if life < warn:
		return
	if burst_done:
		if life > warn + pull + LINGER:
			world.despawn(self)
		return
	if life < warn + pull:
		if not pulling:
			pulling = true
			var ch := owner()
			if ch != null:
				YareliKit._fx(ch, "riptide_pull", {"p": global_position, "r": radius, "r1": end_radius, "pull": pull})
			YareliKit.sound_at(world, char_id, "riptide_pull", global_position, -8.0)
		_drag(delta)
		return
	_erupt()


## How far the contraction has come (0 at the start of the pull, 1 at the implosion), on the ease-in curve.
func contraction(at := -1.0) -> float:
	var t := (life if at < 0.0 else at) - warn
	return pow(clampf(t / maxf(pull, 0.01), 0.0, 1.0), curve)


## The circle's radius now: `radius` through the warning, shrinking to `end_radius` over the pull.
func current_radius(at := -1.0) -> float:
	return lerpf(radius, end_radius, contraction(at))


## How hard the current drags now (units/s).
func current_pull(at := -1.0) -> float:
	return lerpf(pull_from, pull_to, contraction(at))


## Whether the current can move `u` at all.
func drags(u: Unit) -> bool:
	return u.forced == null and not u.crowd_control_immune() and not u.has_status("unstoppable") and not u.has_status("stasis") \
		and not (u is Monster and u.epic) and float(u.stats.get("move_speed", 0.0)) > 0.0


func _drag(delta: float) -> void:
	var speed := current_pull()
	for u: Unit in world.query(global_position, current_radius(), team):
		if not drags(u):
			continue
		var gap: Vector2 = global_position - u.global_position
		var d := gap.length()
		if d <= rest:
			continue
		if not dragged.has(u.net_id):
			dragged[u.net_id] = true
			Effects._cc_event("pull", u, ctx)
			if u is Champion:
				u._cancel_recall()
		u.move_and_collide(gap / d * minf(speed * delta, d - rest))


func _erupt() -> void:
	burst_done = true
	var hit := []
	for u: Unit in world.query(global_position, end_radius, team):
		hit.append(u.net_id)
		var before = u.forced
		Effects.run(e.get("effects"), Effects.sub(ctx, {"target": u, "pos": global_position, "origin": global_position, "aoe": true}))
		if not u.dead and u.forced != null and not is_same(u.forced, before):
			world.fx("arc", {"v": u.net_id, "d": float(u.forced.time), "h": 70.0})      # thrown up
	var ch := owner()
	if ch != null:
		YareliKit._fx(ch, "riptide_burst", {"p": global_position, "r": end_radius, "r0": radius, "v": hit})
	YareliKit.sound_at(world, char_id, "riptide_burst", global_position, -4.0)


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([life, 1.0 if burst_done else 0.0])


func apply_net_state(s: PackedFloat32Array) -> void:
	# The clock runs here too; the host's only corrects it when it has drifted.
	if absf(life - s[0]) > 0.2:
		life = s[0]
	burst_done = s[1] > 0.5


func _process(delta: float) -> void:
	if puppet:
		life += delta
	if _under != null:
		_under.queue_redraw()
		_lit.queue_redraw()
