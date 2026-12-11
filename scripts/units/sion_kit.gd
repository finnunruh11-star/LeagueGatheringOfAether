class_name SionKit
extends RefCounted

enum { ALIVE, RISING, ZOMBIE }
## action (synced): IDLE, SMASH (Q charging), CHARGE (R running), STARTUP (Q pressed, its charge not begun yet:
## rules.q_startup, optional delay, 0 by default), LEAP (R's end leap: 300 units over 0.55 s, still unstoppable).
enum { IDLE, SMASH, CHARGE, STARTUP, LEAP }

const FURNACE := "sion_furnace"
const SURGE := "sion_death_surge"
const SURGE_ABILITY := {"name": "Death Surge", "slot": "q", "targeting": "self",
	"range": 0.0, "cost": 0.0, "cost_type": "mana", "cooldown": 100.0, "cast_time": 0.0,
	"icon": null, "indicator": {}, "indicator_radius": 0.0, "auto_rank": false, "effects": [],
	"description": "Gain 67% movement speed, losing 8% every 0.26 seconds (gone after 2.4 seconds). 100 second cooldown (once per resurrection).",
	"short_description": "Gain a burst of movement speed. Usable once per resurrection."}
# Q (patch 12.8): up to 2 s of charge in 8 steps of 0.25 s. Hitbox: a 16 degree cone whose apex sits 800 units behind
# Sion's centre; the inner 720 of it is cut away; its far end grows from 500 to 850 units in front of his centre.
const Q_TIME := 2.0
const Q_STEP := 0.25
const Q_STEPS := 8
const Q_BACK := 800.0
const Q_HALF_ANGLE := 0.13962634015954636   # deg_to_rad(8.0)
const Q_INNER := 720.0
const Q_REACH_MIN := 500.0
const Q_REACH_MAX := 850.0
const Q_CONE := 1550.0       # 12.8 castConeDistance: the damage cone ends 1550 from the apex (750 in front of Sion)
const Q_STARTUP := 0.0        # rules.q_startup default (0 = League 12.8: the charge starts on the press)
const ATTACK_COMBAT_LOCK := 0.25   # 12.8 bug: no attacks for 0.25 s after entering champion combat
const RELEASE_WINDUP := 0.05  # cosmetic: seconds from a release/slam to its clip's contact frame
const Q_LOCK := 0.25          # no action at all after the release (12.8: W included)
const Q_INTERRUPT_CD := 2.0
const E_LOCK := 0.25          # 12.8 bug: no attack/move/dash for 0.25 s after E fires
# R (patch 12.8)
const R_DELAY := 0.05
const R_TIME := 8.0
const R_RECAST := 0.5
const R_TURN := 0.14486232791552936           # deg_to_rad(8.3) per second
const R_SPEED_STEP := 0.1
const R_SPEED_GAIN := 40.0
const R_SPEED_CAP := 950.0
const R_FULL := 3.0
const R_LEAP := 300.0
const R_LEAP_TIME := 0.55
const R_HIT_GAP := 1.0        # each unit is hit at most once per second
const R_QE_WINDOW := 0.25     # Q in this window: forced leap; Q or E: the camera stays free for the whole R
const R_STUN_R := 300.0
const R_SLOW_R := 500.0
const R_WALL_STUN := 0.5
const R_STUN := [0.25, 0.75, 1.25, 1.75]                     # collision (champion, terrain, death)
const R_STUN_LEAP := [0.75, 13.0 / 12.0, 17.0 / 12.0, 1.75]  # 12.8 bug: "Unstoppable Onslaught 2" (recast/forced leap)
const R_MINION_MULT := 5.0    # 12.8 data MinionDamagePercent 500
# Passive (patch 12.8)
const ZOMBIE_TIME := 60.0
const DECAY_STEP := 0.264
const SURGE_START := 0.67
const SURGE_DROP := 0.08
const SURGE_TIME := 2.376     # 9 steps of 0.264 s
const IMPACT_COLOR := Color("#eb7653")

var c: Champion
var form := ALIVE
var action := IDLE
var surge_used := false
var bonus_health := 0.0
var rise_left := 0.0
var decay_left := DECAY_STEP
var decay_ticks := 0
var zombie_left := 0.0
var elapsed := 0.0
var dir := Vector2.RIGHT
var steer := Vector2.RIGHT
var release_requested := false
var ctx := {}
var trampled := {}         # R: net id -> world time of its last hit
var q_ready_sent := false
var r_full_sent := false
var crumbled := false      # synced: the zombie form died (the death clip is the zombie crumble)
var startup_left := 0.0    # Q: time left before the charge begins
var q_lock := 0.0          # after a Q release: no action (W included, the 12.8 bug)
var e_lock := 0.0          # after E fires: no attack, move or dash (12.8 bug)
var e_after := 0.0         # the 0.25 s after e_lock ends: a move command ends a Q charge (12.8 bug, fixed 12.14)
var r_ms := 345.0          # R: his move speed at cast
var r_held := 0.0          # R: channel time when the slam was decided
var r_root_left := 0.0     # R cast while rooted (12.8 bug): stands still that long while it ramps
var leap_from := Vector2.ZERO
var leap_to := Vector2.ZERO
var leap_left := 0.0
var cam_free := false      # Q or E pressed in the first 0.25 s of R: no camera lock for this R
var cam_sent := false
var lifesteal_heal := false   # set while an attack lands: the zombie's 0% healing doesn't apply to life steal


func _init(champion: Champion) -> void:
	c = champion


## Kits registry: Sion's VFX layer (scripts/vfx/sion_fx.gd) gets fx kind "sfx" (events listed in
## characters/scion/FX_EVENTS.md); hit events come from GKit's generic rules.fx_events.
static func register() -> void:
	Kits.add_fx("sfx", func(w: World, d: Dictionary) -> void: SionFx.play(w, d))
	SionFx.register_looks()


## Sprite forms: "zombie" while Glory in Death lasts (and for the crumble after it), "charge" during R.
static func install(ch: Champion) -> void:
	if ch.sion != null:
		ch.hooks["sprite_form"] = func(u: Unit) -> String: return (u as Champion).sion.sprite_form()


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


func sprite_form() -> String:
	if form == ZOMBIE or (c.dead and crumbled):
		return "zombie"
	if action == CHARGE and not c.dead:
		return "charge"
	return ""


## Host: one Sion FX event (always sent to every client; see FX_EVENTS.md).
func fx(k: String, d := {}) -> void:
	d.k = k
	d.c = c.net_id
	d.always = true
	if not d.has("p"):
		d.p = c.global_position
	c.world.fx("sfx", d)


# ------------------------------------------------------------------ Q ---

## The Q hitbox after `held` seconds of charge (VFX telegraph and hit test). Distances are from the cone's apex,
## which sits `back` units behind Sion's centre on the aim line; `reach` is measured in front of his centre.
static func q_zone(held: float) -> Dictionary:
	var step := clampi(floori(maxf(held, 0.0) / Q_STEP + 0.0001), 0, Q_STEPS)
	var reach := Q_REACH_MIN + (Q_REACH_MAX - Q_REACH_MIN) * step / float(Q_STEPS)
	return {"back": Q_BACK, "half_angle": Q_HALF_ANGLE, "inner": Q_INNER, "reach": reach, "outer": minf(Q_BACK + reach, Q_CONE), "center_max": Q_BACK + reach,
		"ready": held >= 1.0 - 0.0001, "step": step}


## Whether a unit at `p` with radius `r` is hit by a Q with `zone` (q_zone) cast from `origin` toward `d`:
## its centre is within the charged reach (center_max = 800 + reach from the apex), its edge touches the cone
## between `inner` and `outer` (capped at 1550 from the apex, as in 12.8), and its
## edge does not touch the inner (cut-away) cone.
static func q_hits(zone: Dictionary, origin: Vector2, d: Vector2, p: Vector2, r: float) -> bool:
	var apex: Vector2 = origin - d * float(zone.back)
	if p.distance_to(apex) > float(zone.get("center_max", zone.outer)):
		return false
	var ha := float(zone.half_angle)
	if _sector_distance(p, apex, d, ha, float(zone.inner), float(zone.outer)) > r:
		return false
	return _sector_distance(p, apex, d, ha, 0.0, float(zone.inner)) > r


## Distance from `p` to the ring sector around `axis` (half-angle `ha`, radii r0..r1 from `apex`); 0 inside.
static func _sector_distance(p: Vector2, apex: Vector2, axis: Vector2, ha: float, r0: float, r1: float) -> float:
	var v := p - apex
	var d := v.length()
	var ang := absf(axis.angle_to(v)) if d > 0.001 else 0.0
	if ang <= ha:
		if d < r0:
			return r0 - d
		return maxf(d - r1, 0.0)
	var side := 1.0 if axis.cross(v) >= 0.0 else -1.0
	var u := axis.rotated(ha * side)
	return Geometry2D.get_closest_point_to_segment(p, apex + u * r0, apex + u * r1).distance_to(p)


## Q's damage at rank `rank` for `ad` total attack damage after `held` seconds (stepped every 0.25 s).
static func q_damage(rank: int, ad: float, held: float) -> float:
	var f := float(q_zone(held).step) / float(Q_STEPS)
	var low := 20.0 * rank + 10.0 + (0.375 + 0.075 * rank) * ad
	var high := 65.0 * rank + 5.0 + (1.125 + 0.225 * rank) * ad
	return lerpf(low, high, f)


func q_startup() -> float:
	var rr = c.def.get("rules")
	return maxf(float(rr.get("q_startup", Q_STARTUP)), 0.0) if rr is Dictionary else Q_STARTUP


func start_action(slot: String, cast_ctx: Dictionary) -> void:
	ctx = cast_ctx
	elapsed = 0.0
	dir = ctx.dir
	steer = dir
	release_requested = false
	trampled.clear()
	c.move_goal = null
	c.attack_target = null
	c.amove = null
	c.path = PackedVector2Array()
	c.velocity = Vector2.ZERO
	c.face(c.global_position + dir * 100.0)
	q_ready_sent = false
	r_full_sent = false
	if slot == "q":
		action = STARTUP
		c.cooldowns.q = 0.0
		release_requested = false
		startup_left = q_startup()
		fx("q_press", {"dir": dir, "startup": startup_left})
		if startup_left <= 0.0:
			_begin_charge()
	else:
		action = CHARGE
		# The cooldown starts when the effect ends (see _slam).
		c.cooldowns.r = 0.0
		r_ms = float(c.stats.move_speed)
		var root := c.find_status("root")
		r_root_left = float(root.time) if not root.is_empty() else 0.0
		r_held = 0.0
		cam_free = false
		cam_sent = false
		c.cleanse(true)
		c.recompute_stats()
		c.flags = c._compute_flags()
		fx("r_start", {"dir": dir})


func _begin_charge() -> void:
	action = SMASH
	elapsed = 0.0
	startup_left = 0.0
	c.begin_windup(Unit.ANIM_CAST, Q_TIME, dir)
	c.start_action(Unit.ANIM_CAST, 1, Q_TIME)
	fx("q_charge", {"dir": dir, "range": Q_REACH_MAX, "dur": Q_TIME, "back": Q_BACK, "inner": Q_INNER,
		"half_angle": Q_HALF_ANGLE})
	if release_requested:
		_smash()


func interrupt_smash() -> void:
	if action != SMASH and action != STARTUP:
		return
	action = IDLE
	ctx = {}
	c.clear_windup()
	c.anim_lock = 0.0
	c.cooldowns.q = Q_INTERRUPT_CD
	c.cd_total.q = Q_INTERRUPT_CD
	fx("q_cancel", {"dir": dir})


func release_smash() -> bool:
	if action == STARTUP:
		release_requested = true
		return true
	if action != SMASH:
		return false
	_smash()
	return true


## 12.8 bug (PN 12.14): "unable to attack for 0.25 s shortly after entering champion combat".
func combat_attack_lock() -> bool:
	return c.in_combat() and c.world.time - c.combat_start < ATTACK_COMBAT_LOCK


## A move command while Q charges. 12.8 bug (PN 12.14): for 0.25 s after E's disable wore off, the Q charge's
## movement lock was ignored, and moving then ended the charge early (released here). Returns true if it did.
func move_during_q() -> bool:
	if action in [SMASH, STARTUP] and e_after > 0.0:
		release_smash()
		return true
	return false


func tick_action(delta: float) -> void:
	q_lock = maxf(q_lock - delta, 0.0)
	if e_lock > 0.0:
		e_lock = maxf(e_lock - delta, 0.0)
		if e_lock == 0.0:
			e_after = E_LOCK
	else:
		e_after = maxf(e_after - delta, 0.0)
	if action == STARTUP:
		if c.has_status("silence"):
			interrupt_smash()
			return
		startup_left -= delta
		if startup_left <= 0.00001:
			_begin_charge()
	elif action == SMASH:
		if c.has_status("silence"):
			interrupt_smash()
			return
		elapsed = minf(elapsed + delta, Q_TIME)
		c.windup_left = Q_TIME - elapsed
		if elapsed >= 1.0 - 0.0001 and not q_ready_sent:
			q_ready_sent = true
			fx("q_ready", {"dir": dir})
		if elapsed >= Q_TIME - 0.00001 or release_requested or (c.is_bot and elapsed >= 1.25 - 0.0001):
			_smash()


func _smash() -> void:
	action = IDLE
	var ab: Dictionary = c.def.abilities.q
	c.cooldowns.q = c.ability_cooldown(ab, ctx)
	c.cd_total.q = maxf(c.cooldowns.q, 0.01)
	c.clear_windup()
	q_lock = Q_LOCK
	c.set_anim_lock(Unit.ANIM_CAST, Q_LOCK)
	var held := elapsed
	var zone := q_zone(held)
	var stun: bool = zone.ready
	# Below 1 s a horizontal flail (its own clip if the sprite has it), else the overhead slam.
	var clip := ""
	if not stun and c.sprite_info != null and c.sprite_info.get("clips", {}).has("q_flail"):
		clip = "q_flail"
	# The axe is already raised: the release clip reaches its contact frame almost at once (RELEASE_WINDUP), so
	# the slam on screen lines up with the damage (looks review r2).
	c.start_action(Unit.ANIM_CAST, Unit.ACT_RECAST, RELEASE_WINDUP, 0.0, clip)
	var rank: int = ctx.rank
	var amount := q_damage(rank, float(c.stats.attack_damage), held)
	var origin := c.global_position
	fx("q_smash", {"p": origin, "dir": dir, "range": float(zone.reach), "frac": float(zone.step) / Q_STEPS, "stun": stun,
		"held": held, "step": int(zone.step), "clip": clip if clip != "" else "cast_q_recast"})
	for t: Unit in c.world.query(origin, float(zone.reach) + 200.0, c.team):
		if not q_hits(zone, origin, dir, t.global_position, t.radius):
			continue
		if Effects._blocked(t, ctx):
			continue
		var mult := 0.6 if t is Minion else (1.5 if t is Monster else 1.0)
		t.take_damage(amount * mult, c, "physical", {"ability": "q", "aoe": true, "col": IMPACT_COLOR, "vfx": "none"})
		# Patch 12.8: a slam (1 s or more of charge) knocks up in place for 0.5-1 s and stuns for 1.25-2.25 s
		# (stepped with the charge); a quicker release only slows by 50% for 0.25 s.
		if stun:
			var slam := clampf((int(zone.step) - 4) / 4.0, 0.0, 1.0)
			_airborne(t, Vector2.ZERO, lerpf(1.25, 2.25, slam), ctx, lerpf(0.5, 1.0, slam))
		else:
			Effects.run([{"type": "slow", "duration": 0.25, "amount": 0.5}], Effects.sub(ctx, {"target": t}))
	ctx = {}


func shield() -> Dictionary:
	return c.find_status(FURNACE, c)


func detonate(ab: Dictionary, cast_ctx: Dictionary) -> void:
	c.remove_status_id(FURNACE, c)
	var blast_r := 525.0
	for e in ab.get("effects", []):
		if e is Dictionary and e.get("type") == "area":
			blast_r = float(e.get("radius", blast_r))
	fx("w_boom", {"r": blast_r})
	cast_ctx.origin = c.global_position
	cast_ctx.pos = c.global_position
	Effects.run(ab.effects, cast_ctx)


func roar(ab: Dictionary, cast_ctx: Dictionary) -> void:
	var shot: Dictionary = ab.effects[0]
	# 12.8 bug (fixed in 12.14): for 0.25 s after the missile leaves, no attack, move or dash.
	e_lock = E_LOCK
	fx("e_roar", {"dir": cast_ctx.dir, "range": float(cast_ctx.range)})
	var p := _missile(c.global_position, cast_ctx.dir, float(cast_ctx.range), float(shot.radius), true, "sion_roar")
	p.swept_hit = _roar_first.bind(shot.on_hit, cast_ctx)


## E knocks back minions and non-epic monsters; at 12.8 Rift Herald too (dragons and Baron never).
static func launchable(t: Unit) -> bool:
	if t is Minion:
		return true
	return t is Monster and (not t.epic or str(t.kind_id) in ["rift_herald", "herald"])


func _roar_first(t: Unit, effects: Array, cast_ctx: Dictionary) -> bool:
	if not is_instance_valid(c):
		return true
	if Effects._blocked(t, cast_ctx):
		return true
	var d: Vector2 = cast_ctx.dir
	var at := t.global_position
	var can_launch: bool = launchable(t) and not t.crowd_control_immune()
	_roar_hit(t, effects, cast_ctx)
	if can_launch:
		var distance := 1350.0
		var wall := c.world.map.wall_distance(at, d, distance + t.pathing_radius())
		if wall < INF:
			distance = clampf(wall - t.pathing_radius(), 0.0, distance)
		if not t.dead:
			Effects.run([{"type": "stun", "duration": 0.75}], Effects.sub(cast_ctx, {"target": t}))
		if distance <= 0.0:
			return true
		if not t.dead:
			t.knockback(d * distance, distance / 1800.0)
		fx("e_hurl", {"p": at, "dir": d, "dist": distance, "u": t.net_id, "dur": distance / 1800.0, "stun": 0.75})
		var p := _missile(at, d, distance, float(t.radius), true, "sion_hurl")
		p.hit_ids[t.net_id] = true
		p.pierce = -1
		p.swept_hit = _roar_hit.bind(effects, cast_ctx)
	return true


func _roar_hit(t: Unit, effects: Array, cast_ctx: Dictionary) -> bool:
	if is_instance_valid(c):
		Effects.run(effects, Effects.sub(cast_ctx, {"target": t, "pos": t.global_position}))
	return false


func _missile(at: Vector2, d: Vector2, distance: float, width: float, through_walls: bool, look := "") -> Projectile:
	var spec := {"pos": at, "dir": d, "team": c.team, "radius": minf(width * 0.42, 18.0), "color": IMPACT_COLOR}
	if look != "":
		spec.look = look
		spec.src = c.net_id
	var p: Projectile = c.world.spawn("projectile", spec)
	p.mode = "ability"
	p.speed = 1800.0
	p.max_dist = distance
	p.sweep_radius = width
	p.through_walls = through_walls
	return p


# ------------------------------------------------------------------ R ---

## R's speed after `channel` seconds of running (from his move speed at cast, +40 every 0.1 s, up to 950).
static func r_speed(start_speed: float, channel: float) -> float:
	var steps := floori(maxf(channel, 0.0) / R_SPEED_STEP + 0.0001)
	return minf(start_speed + R_SPEED_GAIN * steps, maxf(R_SPEED_CAP, start_speed))


## R's slam stun after `channel` seconds: by whole seconds, from the collision table or (12.8 bug) the recast
## leap's table.
static func r_stun(channel: float, leap: bool) -> float:
	var table: Array = R_STUN_LEAP if leap else R_STUN
	return float(table[clampi(floori(channel + 0.0001), 0, 3)])


## Seconds of R channel so far (the run starts 0.05 s after the cast).
func r_channel() -> float:
	return maxf(elapsed - R_DELAY, 0.0)


func steer_to(aim: Vector2) -> void:
	if action == CHARGE and aim.is_finite() and aim.distance_squared_to(c.global_position) > 16.0:
		steer = c.global_position.direction_to(aim)


## Q or E pressed during R. In the first 0.25 s the camera stays free for this R; Q then also forces the leap
## at once (the 12.8 "R into Q" point-blank ult, stunned from the leap's bugged table). Returns true if consumed.
func r_key(slot: String) -> bool:
	# 12.8: the window is 0.25 s from the start of the run (after the 0.05 s cast delay).
	if action != CHARGE or r_channel() >= R_QE_WINDOW:
		return false
	cam_free = true
	if cam_sent:
		_camera(false)
	if slot == "q":
		leap("q")
		return true
	return false


## The R recast (allowed 0.5 s after the cast): leap then slam.
func recast_r() -> bool:
	if action != CHARGE or elapsed < R_RECAST:
		return false
	leap("recast")
	return true


func _camera(on: bool) -> void:
	# League locks the owner's camera on Sion during R. Only the owner's client acts on it.
	c.world.fx("cam_follow", {"v": c.net_id, "on": on, "lead": 260.0, "dur": R_TIME + 1.0, "only_team": c.team})


func _bot_rush() -> void:
	var target := c.world.nearest_enemy(c.global_position, c.team, 1800.0, true)
	var ahead := target != null and dir.dot(c.global_position.direction_to(target.global_position)) > 0.3
	if ahead:
		steer_to(target.global_position)
	if elapsed < R_RECAST:
		return
	if target != null and not ahead and c.global_position.distance_to(target.global_position) < 700.0:
		recast_r()
	elif ahead and c.global_position.distance_to(target.global_position) < R_LEAP + c.radius + target.radius \
			and absf(dir.angle_to(c.global_position.direction_to(target.global_position))) > 0.35:
		recast_r()
	elif target == null and elapsed > 3.0:
		recast_r()


func rush(delta: float) -> void:
	elapsed += delta
	if r_channel() >= R_QE_WINDOW - 0.0001 and not cam_sent:
		cam_sent = true
		if not cam_free:
			_camera(true)
	c.set_anim_lock(Unit.ANIM_WALK, 0.06)
	c.velocity = Vector2.ZERO
	var channel := r_channel()
	if channel >= R_FULL and not r_full_sent:
		r_full_sent = true
		fx("r_full", {"dir": dir})
	if elapsed >= R_TIME:
		leap("end")
		return
	if channel <= 0.0:
		return
	if c.is_bot:
		_bot_rush()
		if action != CHARGE:
			return
	dir = dir.rotated(clampf(dir.angle_to(steer), -R_TURN * delta, R_TURN * delta))
	c.face(c.global_position + dir * 100.0)
	if r_root_left > 0.0:
		# 12.8 bug: cast while rooted, he stands still (the charge still ramps) until the root would have ended.
		r_root_left -= delta
		return
	var speed := r_speed(r_ms, channel)
	var from := c.global_position
	var motion := dir * speed * delta
	var step := motion
	var terrain := false
	var col := c.move_and_collide(motion, true)
	if col != null:
		step = col.get_travel()
		if col.get_collider() is Unit:
			# Turrets and other structures don't stop the charge: it slides along them.
			var rest := col.get_remainder().slide(col.get_normal())
			c.global_position = from + step
			var col2 := c.move_and_collide(rest, true)
			c.global_position = from
			if col2 != null:
				step += col2.get_travel()
				terrain = not col2.get_collider() is Unit
			else:
				step += rest
		else:
			terrain = true
	var stop := 1.0
	var champion := false
	var contacts := []
	for t: Unit in c.world.query_line(from, from + step, c.radius, c.team, "enemies", false):
		var offset := t.global_position - from
		var r := c.radius + t.radius
		var along_dir := step.normalized() if step.length() > 0.001 else dir
		var cross := offset.cross(along_dir)
		var distance := maxf(offset.dot(along_dir) - sqrt(maxf(r * r - cross * cross, 0.0)), 0.0)
		var frac := clampf(distance / maxf(step.length(), 0.001), 0.0, 1.0)
		if t.is_champion:
			if frac < stop:
				stop = frac
			champion = true
		else:
			contacts.append([t, frac])
	c.global_position = from + step * stop
	for pair: Array in contacts:
		var t: Unit = pair[0]
		if float(pair[1]) <= stop and not c.dead and _can_hit(t):
			_r_damage(t)
	if action != CHARGE:
		return
	if champion:
		end_rush("champion")
	elif terrain:
		end_rush("wall")


## Ends R with the leap (recast, the 8 s end, or Q in the first 0.25 s): 300 units forward, landing 0.55 s later.
func leap(why := "recast") -> void:
	if action != CHARGE:
		return
	action = LEAP
	r_held = r_channel()
	leap_from = c.global_position
	var distance := R_LEAP
	var wall := c.world.map.wall_distance(leap_from, dir, R_LEAP + c.pathing_radius())
	if wall < INF:
		distance = clampf(wall - c.pathing_radius() - 1.0, 0.0, R_LEAP)
	leap_to = leap_from + dir * distance
	leap_left = R_LEAP_TIME
	c.velocity = Vector2.ZERO
	c.start_action(Unit.ANIM_CAST, Unit.ACT_RECAST + 3, R_LEAP_TIME, 0.0, "cast_r_recast")
	c.set_anim_lock(Unit.ANIM_CAST, R_LEAP_TIME + 0.05)
	c.recompute_stats()
	fx("r_leap", {"from": leap_from, "to": leap_to, "dur": R_LEAP_TIME, "dir": dir, "why": why})
	# The jump itself is cosmetic: the body (sprite) rises on an arc over the 0.55 s with its ground shadow; the
	# unit's position stays on the ground line (gameplay unchanged).
	c.world.fx("arc", {"v": c.net_id, "d": R_LEAP_TIME, "h": 130.0, "always": true})


func leap_tick(delta: float) -> void:
	c.velocity = Vector2.ZERO
	leap_left -= delta
	c.global_position = leap_from.lerp(leap_to, clampf(1.0 - leap_left / R_LEAP_TIME, 0.0, 1.0))
	if leap_left <= 0.0:
		_slam(true, "leap")


## Ends R at once, no leap: a champion collision, terrain (Sion stunned 0.5 s) or his death.
func end_rush(why := "champion") -> void:
	if action == LEAP:
		_slam(true, why)
		return
	if action != CHARGE:
		return
	r_held = r_channel()
	c.start_action(Unit.ANIM_CAST, Unit.ACT_RECAST + 3, RELEASE_WINDUP)
	_slam(false, why)
	if why == "wall":
		fx("r_wall", {"dir": dir, "stun": R_WALL_STUN})
		if not c.dead:
			c.add_status({"type": "stun", "time": R_WALL_STUN}, c, "sion_r_wall")


func _slam(from_leap: bool, why: String) -> void:
	action = IDLE
	if cam_sent and not cam_free:
		_camera(false)
	cam_sent = true
	if ctx.is_empty():
		return
	var ab: Dictionary = c.def.abilities.r
	c.cooldowns.r = c.ability_cooldown(ab, ctx)
	c.cd_total.r = maxf(c.cooldowns.r, 0.01)
	c.recompute_stats()
	c.set_anim_lock(Unit.ANIM_CAST, 0.25)
	var at := c.global_position
	# 12.8 (wiki): crashing into terrain only damages and slows; enemies are not knocked up or stunned.
	var wall := why == "wall"
	var stun := 0.0 if wall else r_stun(r_held, from_leap)
	fx("r_impact", {"dir": dir, "power": _rush_power(), "r": R_SLOW_R, "stun_r": 0.0 if wall else R_STUN_R,
		"stun": stun, "why": why, "held": r_held})
	# The slam also damages turrets ("enemies, including turrets, hit by the slam are dealt the same damage").
	for t: Unit in c.world.query(at, R_SLOW_R, c.team, "enemies", true):
		if t.is_structure and not (t is Tower and not (t as Tower).is_inhibitor and not (t as Tower).is_nexus):
			continue
		if _can_hit(t):
			_r_damage(t)
		if Effects._blocked(t, ctx) or t.dead or t.is_structure:
			continue
		if not wall and at.distance_to(t.global_position) <= R_STUN_R + t.radius:
			# Pulled a little toward the slam point while knocked up (0.5 s), stunned by charge time.
			var pull := (at - t.global_position) * 0.5
			_airborne(t, pull.limit_length(150.0), stun, ctx, 0.5)
		else:
			Effects.run([{"type": "slow", "duration": 3.0, "amount": 0.35 + 0.05 * int(ctx.rank)}],
				Effects.sub(ctx, {"target": t}))
	ctx = {}


func _rush_power() -> float:
	return clampf(r_held / R_FULL if action != CHARGE else r_channel() / R_FULL, 0.0, 1.0)


func _can_hit(t: Unit) -> bool:
	return c.world.time - float(trampled.get(t.net_id, -INF)) >= R_HIT_GAP - 0.0001


func _r_damage(t: Unit) -> void:
	if Effects._blocked(t, ctx) or ctx.is_empty():
		return
	trampled[t.net_id] = c.world.time
	var rank: int = ctx.rank
	var bonus_ad: float = c.stats.attack_damage - c.base_stats.attack_damage
	var power := clampf((r_held if action != CHARGE else r_channel()) / R_FULL, 0.0, 1.0)
	var amount := lerpf(150.0 * rank + 0.4 * bonus_ad, 400.0 * rank + 0.8 * bonus_ad, power)
	var mult := R_MINION_MULT if t is Minion else 1.0
	t.take_damage(amount * mult, c, "physical", {"ability": "r", "aoe": true, "col": IMPACT_COLOR, "vfx": "none"})


static func _airborne(t: Unit, d: Vector2, duration: float, cast_ctx: Dictionary, air := 0.5) -> void:
	if t.dead or t.crowd_control_immune():
		return
	var air_time := minf(air, duration)
	t.knockback(d, air_time)
	var scaled := Effects._cc_time(t, {"duration": duration}, cast_ctx, duration)
	Effects.run([{"type": "stun", "duration": maxf(air_time, scaled), "ignore_tenacity": true}],
		Effects.sub(cast_ctx, {"target": t}))


# ------------------------------------------------------------ passive ---

func gain_health(victim: Unit) -> void:
	if c.ranks.w <= 0 or victim.team == c.team or victim.is_structure or victim.is_ward:
		return
	var big: bool = victim is Champion or (victim is Monster and victim.large) \
		or (victim is Minion and victim.minion_type in ["siege", "super"])
	if not (big or victim is Minion or victim is Monster or victim is Summon):
		return
	bonus_health += 15.0 if big else 4.0
	c.recompute_stats()
	if is_instance_valid(victim):
		fx("w_stack", {"p": victim.global_position, "big": big, "total": bonus_health})


func begin_death() -> void:
	form = RISING
	action = IDLE
	ctx = {}
	startup_left = 0.0
	q_lock = 0.0
	e_lock = 0.0
	e_after = 0.0
	rise_left = 1.5
	crumbled = false
	fx("z_fall", {"dur": 1.5})


func rise() -> void:
	form = ZOMBIE
	c.dead = false
	c.flags = 0
	c.anim = Unit.ANIM_IDLE
	c.anim_lock = 0.0
	c.attack_cd = 0.0
	c.last_champion_hit = null
	c.last_champion_hit_time = -INF
	c.recompute_stats()
	c.hp = c.stats.max_hp
	c.mana = 0.0
	decay_left = DECAY_STEP
	decay_ticks = 0
	zombie_left = ZOMBIE_TIME
	surge_used = false
	c.play_clip("rise")
	fx("z_rise", {"dur": ZOMBIE_TIME})


## The decay's loss on tick `n` (1 = the first): base + (n - 1) x 70% of base, base = level + 1 (2 to 19).
static func decay_amount(level: int, n: int) -> float:
	var base := float(clampi(level, 1, 18) + 1)
	return base + (n - 1) * 0.7 * base


func decay(delta: float) -> void:
	c.respawn_timer = maxf(c.respawn_timer - delta, 0.0)
	zombie_left -= delta
	if zombie_left <= 0.0:
		c.die()
		return
	decay_left -= delta
	while decay_left <= 0.0 and not c.dead:
		decay_left += DECAY_STEP
		decay_ticks += 1
		c.hp -= decay_amount(c.level, decay_ticks)
		if c.hp <= 0.0:
			c.die()


## Death Surge's bonus move speed with `left` seconds of the buff left: 67%, minus 8 points every 0.264 s.
static func surge_bonus(left: float) -> float:
	var steps := floori((SURGE_TIME - left) / DECAY_STEP + 0.0001)
	return maxf(SURGE_START - SURGE_DROP * steps, 0.0)


func death_surge() -> bool:
	if form != ZOMBIE or surge_used or c.dead:
		return false
	var learned := false
	for s in ["q", "w", "e", "r"]:
		learned = learned or int(c.ranks.get(s, 0)) > 0
	if not learned:
		return false
	surge_used = true
	c.add_status({"type": "buff", "id": SURGE, "time": SURGE_TIME,
		"add": {"move_speed_bonus": SURGE_START}, "mult": {}}, c, SURGE)
	fx("z_surge", {"dur": SURGE_TIME, "amount": SURGE_START})
	return true


func draw_body() -> void:
	var facing := Vector2.from_angle(c.face_angle)
	var side := facing.orthogonal()
	var col := c.body_color()
	if form == ZOMBIE:
		col = col.lerp(Color("#6f7880"), 0.55)   # grave-frost grey (no orange in zombie form)
	var r := 48.0 * float(c.stats.size)
	var step := sin(c.life * (19.0 if action == CHARGE else 12.0)) * (r * 0.16) if c.anim == Unit.ANIM_WALK else 0.0
	for sign_dir in [-1.0, 1.0]:
		var foot := side * r * 0.35 * float(sign_dir) + facing * (step * float(sign_dir) - r * 0.5)
		c.draw_circle(foot, r * 0.26, Color("#332328"))
	c.draw_colored_polygon(PackedVector2Array([-facing * r * 0.7 - side * r * 0.51,
		facing * r * 0.24 - side * r, facing * r * 0.5 - side * r * 0.55,
		facing * r * 0.5 + side * r * 0.55, facing * r * 0.24 + side * r,
		-facing * r * 0.7 + side * r * 0.51]), col.darkened(0.32))
	c.draw_circle(facing * r * 0.2, r * 0.45, col.lightened(0.22))
	c.draw_line(facing * r * 0.48 - side * r * 0.2, facing * r * 0.48 + side * r * 0.2, IMPACT_COLOR.lightened(0.4), 4.0, true)
	var arm := side * r * 0.78
	var blade := arm + facing * r * (1.15 if action != SMASH else 0.48)
	c.draw_line(arm - facing * r * 0.45, blade, Color("#5e3931"), 8.0, true)
	c.draw_colored_polygon(PackedVector2Array([blade - side * r * 0.34 - facing * r * 0.25,
		blade - side * r * 0.34 + facing * r * 0.28, blade + side * r * 0.43 + facing * r * 0.24,
		blade + side * r * 0.24 - facing * r * 0.32]), Color("#a5a2a3"))


## The Q cone, its stun-ready border and the R speed lines are drawn by SionFx (scripts/vfx/sion_fx.gd).
func draw_action() -> void:
	pass
