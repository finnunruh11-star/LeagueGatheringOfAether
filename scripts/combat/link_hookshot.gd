class_name LinkHookshot
extends Node2D
## Link's Hookshot (E, characters/link). The claw flies straight out and latches onto the first thing it
## meets: terrain or a wall, one of Link's ice pillars or his bomb, or an enemy champion, minion or monster.
## The chain then pulls Link there (the target doesn't move); an enemy held in Stasis is pulled to Link instead.
## Champions and monsters it latches onto are hurt and slowed. A miss reels back and refunds part of the
## cooldown. Host-simulated; every peer draws the chain from Link's arm to the claw.

enum {FLY, HOLD, REEL}

var world: World
var net_id := 0
var puppet := false
var team := 0
var owner_id := 0
var char_id := "link"
var phase := FLY
var dir := Vector2.RIGHT
var speed := 2200.0
var max_dist := 900.0
var flown := 0.0
var done := false
var life := 0.0
var latch_id := 0          # the unit / pillar / bomb it holds on to
var latch_off := Vector2.ZERO
var e := {}
var ctx := {}

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0


func setup(d: Dictionary) -> void:
	global_position = d.pos
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	char_id = str(d.get("char", "link"))
	dir = Vector2(d.get("dir", Vector2.RIGHT))
	net_from = global_position
	net_to = global_position
	LinkKit.track(owner_id, "hook", self)


func _exit_tree() -> void:
	LinkKit.untrack(owner_id, "hook", self)


func init_server(_ch: Champion, effect: Dictionary, c: Dictionary, d: Vector2) -> void:
	e = effect
	ctx = c
	dir = d.normalized()
	speed = Effects.num(e.get("speed"), c, 2200.0)
	max_dist = Effects.num(e.get("range"), c, 900.0)


func owner() -> Champion:
	var o = world.entities.get(owner_id) if world != null else null
	return o if o is Champion else null


func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended or done:
		return
	life += delta
	var ch := owner()
	if ch == null or ch.dead or life > 4.0:
		_end()
		return
	match phase:
		FLY:
			_fly(ch, delta)
		HOLD:
			# Held on while Link (or the pulled enemy) travels; it lets go when the pull is over.
			var t = world.entities.get(latch_id)
			if t is Node2D and is_instance_valid(t):
				global_position = t.global_position + latch_off
			if ch.forced == null and life > 0.1:
				_end()
		REEL:
			var to := ch.global_position - global_position
			if to.length() <= speed * 1.4 * delta + 30.0:
				_end()
				return
			global_position += to.normalized() * speed * 1.4 * delta


func _fly(ch: Champion, delta: float) -> void:
	var step := minf(speed * delta, max_dist - flown)
	var from := global_position
	var n := maxi(int(step / 12.0), 1)
	for i in range(1, n + 1):
		var p := from + dir * step * i / n
		if _latch_at(ch, p):
			return
	global_position = from + dir * step
	flown += step
	if flown >= max_dist - 0.5:
		# A miss: reel in, part of the cooldown back.
		phase = REEL
		var v := "hookshot"
		if ch.banks.has("e") and ch.banks.e.has(v):
			ch.banks.e[v] = float(ch.banks.e[v]) * (1.0 - Effects.num(e.get("miss_refund"), ctx, 0.4))
			ch._sync_select_cd("e")


## Checks what the claw touches at `p`; latches on and starts the pull. True if it caught something.
func _latch_at(ch: Champion, p: Vector2) -> bool:
	for b in LinkKit.bombs_of(ch):
		if b.global_position.distance_to(p) <= LinkBomb.RADIUS + 18.0:
			return _grab(ch, b, "bomb", b.global_position)
	for pl in LinkKit.pillars_of(ch):
		if pl.contains(p, 6.0):
			return _grab(ch, pl, "pillar", pl.global_position)
	for u in world.query(p, 26.0, team):
		if u.is_champion or u is Minion or u is Monster or u is Summon:
			return _grab(ch, u, "unit", u.global_position)
	if world.map.is_wall(p) or world.map.in_temp_wall(p):
		return _grab(ch, null, "wall", p - dir * 4.0)
	return false


func _grab(ch: Champion, t, kind: String, at: Vector2) -> bool:
	global_position = at
	latch_id = t.net_id if t != null else 0
	latch_off = global_position - t.global_position if t is Node2D else Vector2.ZERO
	phase = HOLD
	life = 0.0
	world.fx("link_vfx", {"k": "latch", "p": global_position, "a": dir.angle(), "v": owner_id})
	LinkKit.sfx(ch, "latch", global_position)
	var pull := Effects.num(e.get("pull_speed"), ctx, 1600.0)
	match kind:
		"unit":
			var u: Unit = t
			if u.is_champion or u is Monster:
				Effects.run([{"type": "damage", "amount": Effects.num(e.get("amount"), ctx, 30.0), "damage_type": LinkKit.adaptive(ch), "vfx": "spark"},
					{"type": "slow", "amount": Effects.num(e.get("slow"), ctx, 0.2), "duration": Effects.num(e.get("slow_time"), ctx, 0.5)}],
					Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": ch.global_position}))
			if u.dead:
				phase = REEL
				return true
			if u.has_status("pin"):
				# Held in Stasis: the enemy comes to Link instead (and stays pinned).
				var to := ch.global_position - u.global_position
				var dist := maxf(to.length() - u.radius - ch.radius - 10.0, 0.0)
				if dist > 1.0:
					u.knockback(to.normalized() * dist, dist / pull, true, ch, "e")
					u.path = PackedVector2Array()
				phase = REEL
				LinkKit.sfx(ch, "zip", u.global_position)
				return true
			LinkKit.zip_to(ch, u.global_position, "unit", u.net_id, pull, u.radius + ch.pathing_radius() + 8.0)
		"pillar":
			LinkKit.zip_to(ch, t.global_position, "pillar", t.net_id, pull, 0.0)
		"bomb":
			LinkKit.zip_to(ch, t.global_position, "bomb", t.net_id, pull, 0.0)
		"wall":
			LinkKit.zip_to(ch, at, "wall", 0, pull, ch.pathing_radius() + 6.0)
	if ch.forced == null:
		phase = REEL   # couldn't move (rooted, pinned...)
	return true


func _end() -> void:
	if done:
		return
	done = true
	world.despawn(self)


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([global_position.x, global_position.y, phase])


func apply_net_state(s: PackedFloat32Array) -> void:
	net_from = global_position
	net_to = Vector2(s[0], s[1])
	net_t = 0.0
	if s.size() >= 3:
		phase = int(s[2])


func _process(delta: float) -> void:
	if puppet:
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	queue_redraw()


func _draw() -> void:
	var o = world.entities.get(owner_id) if world != null else null
	var claw := Vector2(0, -36)
	var face := dir
	if o is Unit:
		# The chain runs from the launcher's tip as his sprite shows it (a guess above him without sockets).
		var tip: Vector2 = o.socket("item_tip")
		var hand: Vector2 = to_local(tip) if tip.is_finite() else to_local(o.global_position) + Vector2(0, -40 - o.lift)
		var span := claw - hand
		if span.length() > 2.0:
			face = span.normalized()
			# The chain: links along the line (or a drawn stand-in).
			var p := LinkVisuals.prop(char_id, "chain")
			if not p.is_empty():
				var step := maxf(float(p.fw) * float(p.scale) * 0.9, 6.0)
				var n := int(span.length() / step)
				for i in n:
					LinkVisuals.draw_prop(self, char_id, "chain", hand + face * (step * (i + 0.5)), 0.0, face.angle())
			else:
				draw_line(hand, claw, Color(0.25, 0.25, 0.3), 5.0, true)
				draw_line(hand, claw, Color(0.75, 0.78, 0.85), 2.5, true)
				var n2 := int(span.length() / 14.0)
				for i in n2:
					draw_circle(hand + face * (14.0 * (i + 0.5)), 2.2, Color(0.85, 0.88, 0.95))
	if not LinkVisuals.draw_prop(self, char_id, "hook_head", claw, 0.0, face.angle()):
		var side := face.orthogonal() * 9.0
		draw_colored_polygon(PackedVector2Array([claw + face * 14.0, claw + side, claw - face * 6.0, claw - side]), Color(0.8, 0.82, 0.88))
		draw_line(claw + side, claw + side + face * 10.0 + side * 0.6, Color(0.9, 0.9, 0.95), 3.0, true)
		draw_line(claw - side, claw - side + face * 10.0 - side * 0.6, Color(0.9, 0.9, 0.95), 3.0, true)
