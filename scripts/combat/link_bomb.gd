class_name LinkBomb
extends Node2D
## Link's remote bomb (E: Remote Bomb, characters/link). Lobbed to a spot, it waits there until Link detonates
## it (E again), its fuse runs out, or a sword beam / Light Arrow touches it. A Q strike bats it along the swing;
## the Boomerang carries it and drops it where it turns or hits a champion; Stasis freezes it and stores the
## momentum of every hit it takes, then fires it like a projectile. The blast itself is LinkKit.bomb_blast.
## Host-simulated; clients interpolate the position and draw it.

enum {LOB, REST, CARRIED, FROZEN, FLYING}

const LOB_TIME := 0.45
const LOB_HEIGHT := 90.0
const FUSE := 8.0
const RADIUS := 24.0
const FLY_SPEED := 1500.0

var world: World
var net_id := 0
var puppet := false
var team := 0
var owner_id := 0
var char_id := "link"
var phase := LOB
var height := 0.0
var h0 := 0.0                    # height the current lob starts at (his hand, the Boomerang carrying it)
var fuse := FUSE
var life := 0.0
var from := Vector2.ZERO
var to := Vector2.ZERO
var lob_t := 0.0
var lob_dur := LOB_TIME
var vel := Vector2.ZERO
var fly_left := 0.0
var momentum := Vector2.ZERO     # frozen: the summed pushes it will fly along
var frozen_left := 0.0
var carrier = null               # the LinkBoomerang carrying it
var land_timer := -1.0           # dropped by the Boomerang: explodes this long after landing
var e := {}
var ctx := {}
var done := false

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0


func setup(d: Dictionary) -> void:
	global_position = d.pos
	from = d.pos
	to = d.get("to", d.pos)
	h0 = float(d.get("h0", 0.0))
	height = h0
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	char_id = str(d.get("char", "link"))
	net_from = global_position
	net_to = global_position
	LinkKit.track(owner_id, "bomb", self)


func _exit_tree() -> void:
	LinkKit.untrack(owner_id, "bomb", self)


func init_server(effect: Dictionary, c: Dictionary) -> void:
	e = effect
	ctx = c


func owner() -> Champion:
	var o = world.entities.get(owner_id) if world != null else null
	return o if o is Champion else null


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended or done:
		return
	life += delta
	var ch := owner()
	if ch == null:
		world.despawn(self)
		return
	match phase:
		LOB:
			lob_t += delta
			var k := clampf(lob_t / lob_dur, 0.0, 1.0)
			global_position = from.lerp(to, k)
			height = h0 * (1.0 - k) + 4.0 * LOB_HEIGHT * (lob_dur / LOB_TIME) * k * (1.0 - k)
			if k >= 1.0:
				_land()
		REST:
			fuse -= delta
			if fuse <= 0.0:
				explode()
				return
		CARRIED:
			if is_instance_valid(carrier) and not carrier.done:
				global_position = carrier.global_position
				height = 30.0
			else:
				drop(global_position)
		FROZEN:
			frozen_left -= delta
			if frozen_left <= 0.0:
				if momentum.length() > 1.0:
					# Stasis ends: the stored momentum fires it.
					launch(momentum.normalized(), clampf(momentum.length(), 300.0, 1400.0))
				else:
					phase = REST
		FLYING:
			var step := FLY_SPEED * delta
			var dir := vel.normalized()
			var nxt := global_position + dir * minf(step, fly_left)
			if world.map.is_wall(nxt) or world.map.in_temp_wall(nxt, 4.0):
				explode()
				return
			global_position = nxt
			fly_left -= step
			height = 16.0
			for u in world.query(global_position, RADIUS + 26.0, team):
				if not u.is_structure and not u.is_ward:
					explode()
					return
			if fly_left <= 0.0:
				explode()
				return
	if land_timer > 0.0 and phase == REST:
		land_timer -= delta
		if land_timer <= 0.0:
			explode()


func _land() -> void:
	phase = REST
	height = 0.0
	h0 = 0.0
	if world.map.blocked_at(global_position, 6.0):
		global_position = world.map.nearest_open(global_position)
	var ch := owner()
	if ch != null:
		LinkKit.sfx(ch, "bomb_land", global_position)


## A sword beam or a Light Arrow of Link's touched it: it explodes, or (held in Stasis) takes the push.
func light_touch(d: Vector2) -> void:
	if done:
		return
	if phase == FROZEN:
		push(d, 400.0)
	else:
		explode()


## A Q strike or the Spin Attack hitting it: at rest it flies off along `dir`; frozen it stores the push.
func bat(dir: Vector2, distance := 400.0) -> void:
	if done:
		return
	if phase == FROZEN:
		push(dir, 300.0)
	elif phase == REST:
		launch(dir, distance)


func push(dir: Vector2, amount: float) -> void:
	momentum = (momentum + dir.normalized() * amount).limit_length(1400.0)
	world.fx("link_vfx", {"k": "latch", "p": global_position, "a": dir.angle()})


func launch(dir: Vector2, distance: float) -> void:
	phase = FLYING
	vel = dir.normalized() * FLY_SPEED
	fly_left = distance


func freeze(seconds: float) -> void:
	if done:
		return
	if phase == CARRIED:
		carrier = null
	phase = FROZEN
	frozen_left = seconds
	momentum = Vector2.ZERO
	height = 0.0


func carry(b) -> void:
	if phase == REST:
		phase = CARRIED
		carrier = b


## Put down where the Boomerang let go of it; it explodes `delay` seconds after landing.
func drop(at: Vector2, delay := 0.25) -> void:
	if done:
		return
	carrier = null
	from = global_position
	to = world.map.clamp_inside(at)
	h0 = height
	lob_t = 0.0
	lob_dur = 0.22
	phase = LOB
	land_timer = delay


## `vault`: set off by Link's Hookshot arriving at it (he is vaulted onward instead of blasted).
func explode(vault := false) -> void:
	if done:
		return
	done = true
	var ch := owner()
	if ch != null:
		LinkKit.bomb_blast(ch, global_position, e, ctx, self, vault)
	world.despawn(self)


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([global_position.x, global_position.y, phase, height, fuse, momentum.x, momentum.y])


func apply_net_state(s: PackedFloat32Array) -> void:
	net_from = global_position
	net_to = Vector2(s[0], s[1])
	net_t = 0.0
	if s.size() >= 7:
		phase = int(s[2])
		height = s[3]
		fuse = s[4]
		momentum = Vector2(s[5], s[6])


func _process(delta: float) -> void:
	if puppet:
		life += delta
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	queue_redraw()


func _draw() -> void:
	var up := Vector2(0, -height)
	# Shadow on the ground, smaller while it flies.
	draw_set_transform(Vector2(0, 10), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, RADIUS * (1.0 - clampf(height / 300.0, 0.0, 0.4)), Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO)
	var warn := phase == REST and fuse < 2.0 and fmod(life, 0.25) < 0.12
	var tint := Color(1.6, 0.7, 0.6) if warn else Color.WHITE
	if not LinkVisuals.draw_prop(self, char_id, "bomb", up, life, 0.0, 1.0, tint):
		draw_circle(up + Vector2(0, -RADIUS * 0.6), RADIUS, Color(0.1, 0.12, 0.18))
		draw_arc(up + Vector2(0, -RADIUS * 0.6), RADIUS * 0.7, 0.0, TAU, 24, Color(0.35, 0.85, 1.0, 0.9 if not warn else 0.4), 3.0, true)
		draw_circle(up + Vector2(0, -RADIUS * 0.6), 6.0, Color(1.0, 0.4, 0.3) if warn else Color(0.4, 0.9, 1.0))
	if phase == FROZEN:
		var c := up + Vector2(0, -RADIUS * 0.6)
		draw_arc(c, RADIUS + 10.0, 0.0, TAU, 32, Color(1.0, 0.85, 0.25, 0.85), 3.0, true)
		if momentum.length() > 1.0:
			var k := clampf(momentum.length() / 1400.0, 0.0, 1.0)
			var dir := momentum.normalized()
			var col := Color(1.0, lerpf(0.85, 0.2, k), 0.2)
			draw_line(c + dir * (RADIUS + 8.0), c + dir * (RADIUS + 30.0 + 120.0 * k), col, 5.0, true)
