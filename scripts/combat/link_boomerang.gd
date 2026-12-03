class_name LinkBoomerang
extends Node2D
## Link's Boomerang (E, characters/link). It curves out to its range and flies back to Link, hitting every
## enemy once on the way out and once on the way back (weaker), slowing them and showing enemies near its
## path (also inside brush). It turns back early after hitting a champion or terrain; it bounces off Link's
## ice pillars; it picks up his bomb and drops it where it turns or on the first champion it hits; it pushes
## a bomb held in Stasis. Catching it takes part of its cooldown off. Host-simulated; clients interpolate.

const SPEED := 1300.0
const BACK_SPEED := 1500.0
const WIDTH := 34.0          # hit radius
const CURVE := 40.0          # degrees it turns over the outward flight
const MAX_LIFE := 5.0
const FLY_H := 34.0          # flight height (drawn)
const CATCH_R := 24.0        # caught this close to Link
const CATCH_LEAD := 0.2      # he reaches for it when it is this many seconds away
const VIS_EASE := 0.16       # leaving the hand: seconds to settle onto the flight height

var world: World
var net_id := 0
var puppet := false
var team := 0
var owner_id := 0
var char_id := "link"
var vel := Vector2.RIGHT
var flown := 0.0
var max_dist := 800.0
var turn_rate := 0.0
var back := false
var done := false
var life := 0.0
var spin := 0.0
var amount := 0.0
var dtype := "magic"
var e := {}
var ctx := {}
var bomb = null
var _hit_out := {}
var _hit_back := {}
var _touched := {}
var _reveal_t := 0.0
var _reached := false        # host: Link's catch clip has started
var _vis_t := 0.0            # every peer: seconds since it appeared
var _vis_off := Vector2.ZERO # every peer: where it left his hand, relative to its flight spot (eases away)

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0


func setup(d: Dictionary) -> void:
	global_position = d.pos
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	char_id = str(d.get("char", "link"))
	net_from = global_position
	net_to = global_position
	LinkKit.track(owner_id, "boomerang", self)


func _exit_tree() -> void:
	LinkKit.untrack(owner_id, "boomerang", self)


func _ready() -> void:
	# Every peer: it starts in his throwing hand as his sprite shows it, then settles onto its flight height.
	var o = world.entities.get(owner_id) if world != null else null
	if o is Unit:
		var hand: Vector2 = o.action_socket("hand_item")
		if hand.is_finite() and hand.distance_to(global_position) < 160.0:
			_vis_off = hand - global_position - Vector2(0, -FLY_H)


func init_server(ch: Champion, effect: Dictionary, c: Dictionary, dir: Vector2) -> void:
	e = effect
	ctx = c
	max_dist = Effects.num(e.get("range"), c, 800.0)
	amount = Effects.num(e.get("amount"), c, 50.0)
	dtype = LinkKit.adaptive(ch)
	# Left-handed throw: it starts a little to one side and curves back across the aim line.
	var curve := deg_to_rad(Effects.num(e.get("curve"), c, CURVE))
	vel = dir.rotated(-curve * 0.5)
	turn_rate = curve / maxf(max_dist / SPEED, 0.05)


func owner() -> Champion:
	var o = world.entities.get(owner_id) if world != null else null
	return o if o is Champion else null


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended or done:
		return
	life += delta
	var ch := owner()
	if ch == null or ch.dead or life > MAX_LIFE:
		_end()
		return
	if not back:
		vel = vel.rotated(turn_rate * delta)
		var step := minf(SPEED * delta, max_dist - flown)
		var nxt := global_position + vel.normalized() * step
		if world.map.is_wall(nxt):
			_turn()
			return
		for p in LinkKit.pillars_of(ch):
			if _touched.has(p.net_id) or not p.contains(nxt, WIDTH * 0.4):
				continue
			# Ricochet off the ice: mirror the flight on the face it hit, keep the rest of the range.
			_touched[p.net_id] = true
			var rel: Vector2 = global_position - p.global_position
			if absf(rel.x) > absf(rel.y):
				vel.x = -vel.x
			else:
				vel.y = -vel.y
			turn_rate = 0.0
			nxt = global_position
			world.fx("link_vfx", {"k": "latch", "p": global_position, "a": vel.angle(), "v": owner_id})
			LinkKit.sfx(ch, "bounce", global_position)
			break
		global_position = nxt
		flown += step
		if _hits(ch, false):
			return
		_bombs(ch)
		if flown >= max_dist - 0.5:
			_turn()
	else:
		var to := ch.global_position - global_position
		if to.length() <= BACK_SPEED * delta + CATCH_R:
			_caught(ch)
			return
		var eta := (to.length() - CATCH_R) / BACK_SPEED
		if not _reached and eta <= CATCH_LEAD:
			_reach(ch, eta)
		vel = to.normalized()
		global_position += vel * BACK_SPEED * delta
		_hits(ch, true)
		_bombs(ch)
	_reveal_t -= delta
	if _reveal_t <= 0.0:
		_reveal_t = 0.1
		var rr := Effects.num(e.get("reveal"), ctx, 250.0)
		for u in world.units:
			if u.team != team and u.is_champion and not u.dead and u.global_position.distance_to(global_position) <= rr:
				u.add_status({"type": "reveal", "time": Effects.num(e.get("reveal_time"), ctx, 2.0), "team": team}, ch, "link_boomerang")


## True if it turned back (a champion hit on the way out).
func _hits(ch: Champion, returning: bool) -> bool:
	var seen: Dictionary = _hit_back if returning else _hit_out
	for u in world.query(global_position, WIDTH, team):
		if seen.has(u.net_id):
			continue
		seen[u.net_id] = true
		var amt := amount * (Effects.num(e.get("back_mult"), ctx, 0.6) if returning else 1.0)
		if not (u.is_champion or u is Monster):
			amt *= Effects.num(e.get("minion_mult"), ctx, 0.6)
		Effects.run([{"type": "damage", "amount": amt, "damage_type": dtype, "vfx": "spark", "color": Color(0.95, 0.8, 0.45)},
			{"type": "slow", "amount": Effects.num(e.get("slow"), ctx, 0.3), "duration": Effects.num(e.get("slow_time"), ctx, 1.0)}],
			Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": global_position - vel.normalized() * 40.0}))
		LinkKit.sfx(ch, "boomerang_hit", u.global_position)
		if u.is_champion and not returning:
			if bomb != null:
				bomb.drop(u.global_position)
				bomb = null
			_turn()
			return true
	return false


## Picks up his resting bomb (one at a time) and pushes a bomb held in Stasis.
func _bombs(ch: Champion) -> void:
	for b in LinkKit.bombs_of(ch):
		if b == bomb or b.global_position.distance_to(global_position) > WIDTH + LinkBomb.RADIUS:
			continue
		if b.phase == LinkBomb.FROZEN:
			if not _touched.has(b.net_id):
				_touched[b.net_id] = true
				b.push(vel.normalized(), 350.0)
		elif b.phase == LinkBomb.REST and bomb == null and not back:
			b.carry(self)
			bomb = b


func _turn() -> void:
	back = true
	if bomb != null:
		bomb.drop(global_position)
		bomb = null


## Link reaches out for it so his catch clip's catch frame (its "hit") lands as it arrives, `eta` seconds from now:
## facing it if he stands, the running version ("move_variant") if he runs.
func _reach(ch: Champion, eta: float) -> void:
	_reached = true
	if not _hands_free(ch):
		return
	if ch.velocity.length_squared() <= 100.0:
		ch.face(global_position)
	ch.play_clip("boomerang_catch", maxf(eta, 0.05))


## Not while he is busy: casting, charging, attacking, guarding, leaping or perched (it just flies into him then).
static func _hands_free(ch: Champion) -> bool:
	return ch.casting == null and ch.charging == null and not ch.attack_starting and ch.windup_left <= 0.0 and ch.forced == null \
		and not (ch.anim_lock > 0.0 and ch.anim_lock_kind == Unit.ANIM_ATTACK) and not LinkKit.shielding(ch) \
		and int(LinkKit.state(ch).perch) == 0 and ch.lift < 5.0


func _caught(ch: Champion) -> void:
	var v := "boomerang"
	if ch.banks.has("e") and ch.banks.e.has(v):
		ch.banks.e[v] = maxf(float(ch.banks.e[v]) - Effects.num(e.get("catch_refund"), ctx, 1.5), 0.0)
		ch._sync_select_cd("e")
	if not _reached and _hands_free(ch):
		ch.play_clip("boomerang_catch", 0.0)
	world.fx("link_vfx", {"k": "catch", "p": ch.global_position, "v": ch.net_id})
	LinkKit.sfx(ch, "catch")
	_end()


func _end() -> void:
	if done:
		return
	done = true
	if bomb != null and is_instance_valid(bomb):
		bomb.drop(global_position)
		bomb = null
	world.despawn(self)


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([global_position.x, global_position.y, 1.0 if back else 0.0])


func apply_net_state(s: PackedFloat32Array) -> void:
	net_from = global_position
	net_to = Vector2(s[0], s[1])
	net_t = 0.0
	if s.size() >= 3:
		back = s[2] > 0.5


func _process(delta: float) -> void:
	spin += delta * 22.0
	_vis_t += delta
	if puppet:
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	queue_redraw()


## Where it is drawn (local): at flight height; out of his hand at first; on the way back it homes into his
## catching hand over the last stretch.
func _drawn_at() -> Vector2:
	var up := Vector2(0, -FLY_H)
	if _vis_off != Vector2.ZERO and _vis_t < VIS_EASE:
		var k := _vis_t / VIS_EASE
		up += _vis_off * (1.0 - k * k * (3.0 - 2.0 * k))
	var o = world.entities.get(owner_id) if back and world != null else null
	if o is Unit:
		var d: float = o.global_position.distance_to(global_position)
		var k := clampf(1.0 - (d - CATCH_R) / 170.0, 0.0, 1.0)
		if k > 0.0:
			var hand: Vector2 = o.socket("hand_item")
			if not hand.is_finite():
				hand = o.global_position + Vector2(0, -40.0 - o.lift)
			up = up.lerp(to_local(hand), k * k)
	return up


func _draw() -> void:
	draw_set_transform(Vector2(0, 14), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 16.0, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO)
	var up := _drawn_at()
	draw_texture_rect(Vfx.glow(), Rect2(up - Vector2(26, 26), Vector2(52, 52)), false, Color(1.0, 0.85, 0.5, 0.35))
	if LinkVisuals.draw_prop(self, char_id, "boomerang", up, 0.0, spin):
		return
	# Stand-in: a wooden boomerang with a red gem, spinning.
	var a := Vector2.from_angle(spin) * 18.0
	var b := Vector2.from_angle(spin + 2.1) * 18.0
	draw_line(up, up + a, Color(0.72, 0.5, 0.28), 7.0, true)
	draw_line(up, up + b, Color(0.72, 0.5, 0.28), 7.0, true)
	draw_circle(up, 4.0, Color(0.9, 0.2, 0.2))
