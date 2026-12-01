extends RefCounted
## Genshin-style soft targeting for the Action control scheme (Settings > Controls). Like Genshin
## Impact, an attack or skill goes to the enemy with the best targeting score:
##   (0.7 x closeness + 0.3 x how close it is to where you look) x priority, x1.2 for your current target
## closeness = 1 - distance / the move's targeting zone, and "where you look" is the mouse direction
## (the camera in Genshin). Only units on screen count, and pointing right at a unit picks it.
## Champions count like Genshin's bosses. Skills lead moving targets.
## Runs on the player's own machine: the host just gets the usual attack and cast commands.

const DISTANCE_WEIGHT := 0.7
const ANGLE_WEIGHT := 0.3
const STICKY := 1.2           # the unit you're fighting keeps priority...
const STICKY_TIME := 3.0      # ...until you haven't hit or targeted it for this long
const CHAMPION := 1.5         # enemy champions, like Genshin's bosses
const BIG_CHAMPION := 3.0     # ...and much more for ultimates and summoner spells
const STRUCTURE := 0.8
const WARD := 0.5
const LAST_HIT := 1.25        # basic attacks: a minion or monster one attack kills
const ATTACK_ZONE := 300.0    # basic attacks pick targets this far past their reach (you walk in)
const HOVER_PX := 8.0         # pointing within this many screen pixels of a unit picks it
const MAX_LEAD := 450.0       # longest lead in front of a moving target
const IN_RANGE := 0.95        # while you walk, targets must be this well inside range (you keep moving as the cast travels)


## A candidate's score, or -1 when it is farther than `zone` (edge distance from `from`).
## `look` is a unit vector (or ZERO: distance only).
static func score(from: Vector2, look: Vector2, u: Unit, zone: float) -> float:
	var to := u.global_position - from
	var d := maxf(to.length() - u.radius, 0.0)
	if d > zone:
		return -1.0
	var off := 0.0
	if look != Vector2.ZERO and to.length() > 1.0:
		off = absf(look.angle_to(to)) / PI
	return DISTANCE_WEIGHT * (1.0 - d / maxf(zone, 1.0)) + ANGLE_WEIGHT * (1.0 - off)


## Targeting zone of `c`'s basic attack against `u` (edge distance): its reach plus ATTACK_ZONE.
static func attack_zone(c: Unit, u: Unit) -> float:
	return c.attack_reach(u) - u.radius + ATTACK_ZONE


## The enemy an attack (`attack`: true) or ability of `c` goes for, or null. Options:
##   zone (abilities; attacks use attack_zone), look, view (on-screen rect; empty = anywhere),
##   hover (the unit pointed at), sticky (current target), champs_only, structures, wards,
##   big (champion boost), filter: Callable(u) -> bool, prefer: Callable(u) -> float.
static func pick_enemy(c: Champion, o: Dictionary) -> Unit:
	var attack: bool = o.get("attack", false)
	var view: Rect2 = o.get("view", Rect2())
	var look: Vector2 = o.get("look", Vector2.ZERO)
	var hover = o.get("hover")
	var sticky = o.get("sticky")
	var best: Unit = null
	var best_s := 0.0
	for u in c.world.units:
		if not enemy_ok(c, u, o) or (view.has_area() and not view.has_point(u.global_position)):
			continue
		var s := score(c.global_position, look, u, attack_zone(c, u) if attack else float(o.get("zone", 700.0)))
		if s < 0.0:
			continue
		if is_same(u, hover):
			s += 10.0
		s *= priority(c, u, o)
		if is_same(u, sticky):
			s *= STICKY
		if s > best_s:
			best_s = s
			best = u
	return best


## Whether `c` may auto-target `u` (see pick_enemy for the options). Protected structures
## (that can't be damaged yet) never count.
static func enemy_ok(c: Champion, u: Unit, o: Dictionary) -> bool:
	if u == c or u.dead or u.team == c.team or not u.targetable() or not c.world.can_see(u, c.team):
		return false
	if u.is_structure and (not o.get("structures", false) or u.is_protected()):
		return false
	if u.is_ward and not o.get("wards", false):
		return false
	if o.get("champs_only", false) and not u.is_champion:
		return false
	var f: Callable = o.get("filter", Callable())
	return not f.is_valid() or f.call(u)


static func priority(c: Champion, u: Unit, o: Dictionary) -> float:
	var p := 1.0
	if u.is_champion:
		p = BIG_CHAMPION if o.get("big", false) else CHAMPION
	elif u.is_structure:
		p = STRUCTURE
	elif u.is_ward:
		p = WARD
	elif o.get("attack", false) and u.hp <= c.stats.attack_damage * 3.0 and u.hp <= BotKit.attack_damage(c, u):
		p = LAST_HIT
	var pref: Callable = o.get("prefer", Callable())
	if pref.is_valid():
		p *= float(pref.call(u))
	return p


## An ally for a heal, shield or buff: the one pointed at, else the most wounded allied champion
## on screen whose center is within `zone`, else `c` itself.
static func pick_ally(c: Champion, zone: float, o: Dictionary) -> Unit:
	var hover = o.get("hover_ally")
	if hover is Unit and is_instance_valid(hover) and not hover.dead and hover.team == c.team \
			and c.global_position.distance_to(hover.global_position) <= zone:
		return hover
	var view: Rect2 = o.get("view", Rect2())
	var best: Unit = c
	var best_frac := c.hp / maxf(c.stats.max_hp, 1.0) - 0.05
	for u in c.world.champions.values():
		if u == c or u.dead or u.team != c.team or not u.targetable():
			continue
		if (view.has_area() and not view.has_point(u.global_position)) or c.global_position.distance_to(u.global_position) > zone:
			continue
		var frac: float = u.hp / maxf(u.stats.max_hp, 1.0)
		if frac < best_frac:
			best_frac = frac
			best = u
	return best


## How ability, item active or summoner spell `ab` (what the slot casts right now) is cast for
## `c`: {"aim": Vector2, "tid": int}, or {"fail": text} when there is nothing to use it on.
##   o: look, steer (held movement direction or ZERO), cursor (world point), view, hover,
##      hover_ally, sticky, champs_only, slot (q-r, i0-i5, s0/s1, t), hint (summoner "bot" hint)
## Offensive skills go to the best enemy (leading it; targeted ultimates only to champions), heals
## and shields to the most wounded ally, dashes and blinks where you walk (else where you look),
## wards and Teleport where you point. With no enemy around, skills go where you point. While you
## walk with the keys nothing walks you into range: only targets in range count, and ground
## spells go off right away at most at their range.
static func aim_ability(c: Champion, ab: Dictionary, o: Dictionary) -> Dictionary:
	var pos := c.global_position
	var slot := str(o.get("slot", ""))
	var look: Vector2 = o.get("look", Vector2.ZERO)
	var steer: Vector2 = o.get("steer", Vector2.ZERO)
	var walking := steer != Vector2.ZERO
	var facing := Vector2.from_angle(c.face_angle)
	var forward: Vector2 = steer if walking else (look if look != Vector2.ZERO else facing)
	var cursor: Vector2 = o.get("cursor", pos + forward * 200.0)
	var rng := Effects.num(ab.get("range", 700.0), {"caster": c, "target": c, "rank": maxi(int(c.ranks.get(str(ab.get("slot", "")), 1)), 1)}, 700.0)
	var to_cursor := pos + (cursor - pos).limit_length(rng)
	if slot == "t":
		return {"aim": to_cursor, "tid": 0}
	var targeting := str(ab.get("targeting", "direction"))
	if targeting == "ally" and (bool(ab.get("structures", false)) or rng > 3000.0):
		var dest := _nearest_ally(c, cursor, 350.0)
		if dest == null:
			return {"fail": "Point at an allied turret (or at it on the minimap)"}
		return {"aim": dest.global_position, "tid": dest.net_id}
	var kit := BotKit.analyze(ab)
	if bool(kit.summon.get("ward", false)):
		return {"aim": to_cursor, "tid": 0}  # Control Wards and the like go where you point
	var e := o.duplicate()
	e.zone = rng
	e.big = slot == "r" or slot.begins_with("s")
	e.structures = bool(ab.get("structures", false))
	if ab.has("requires"):
		var req = ab.requires
		e.filter = func(u: Unit) -> bool:
			return Effects.num(req, {"caster": c, "target": u, "team": c.team, "rank": 1, "pos": u.global_position}, 1.0) != 0.0
	if str(o.get("hint", "")) == "smite":
		e.prefer = func(u: Unit) -> float:
			return (3.0 if bool(u.get("epic")) else 2.0) if u is Monster else 1.0
	if targeting == "self":
		e.zone = 900.0
		var near := pick_enemy(c, e)
		return {"aim": near.global_position if near != null else pos + forward * 200.0, "tid": 0}
	var support: bool = kit.support and not kit.damage and not kit.hard and not kit.debuff
	if targeting == "champion":
		# Any champion: the one pointed at (either team), else the ally that needs it most (or you).
		var reach_c := rng * IN_RANGE if walking else rng + 150.0
		for key in ["hover", "hover_ally"]:
			var pointed = o.get(key)
			if pointed is Champion and is_instance_valid(pointed) and not pointed.dead \
					and c.global_position.distance_to(pointed.global_position) <= reach_c:
				return {"aim": pointed.global_position, "tid": pointed.net_id}
		var champs_only := e.duplicate()
		champs_only.erase("hover_ally")   # a pointed-at minion isn't a champion
		var pick := pick_ally(c, reach_c, champs_only)
		return {"aim": pick.global_position, "tid": pick.net_id}
	if targeting == "ally" or (support and targeting != "unit"):
		var reach := rng + float(kit.radius) * 0.5
		if targeting == "ally":
			reach = rng * IN_RANGE if walking else rng + 150.0
		var ally := pick_ally(c, reach, e)
		var spot := ally.global_position
		if walking and targeting == "point":
			spot = pos + (spot - pos).limit_length(rng * IN_RANGE)
		return {"aim": spot, "tid": ally.net_id}
	if kit.mobility and targeting != "unit":
		var dir := forward
		if kit.engage:
			# A dash that hits: into the enemy ahead of where you walk (or that you look at), else
			# where you walk - running away with it never turns you around.
			e.zone = rng + maxf(float(kit.land_radius), 60.0)
			if walking:
				e.look = steer
				e.filter = _ahead(c, steer, e.get("filter", Callable()))
			var t := pick_enemy(c, e)
			if t != null:
				return {"aim": t.global_position, "tid": t.net_id}
		elif kit.dash_back:
			# Rocket-jump style: the dash goes away from the aim, so it follows your walk direction,
			# or blasts the nearest enemy and jumps away from it.
			if walking:
				dir = -steer
			else:
				var t := pick_enemy(c, e)
				if t != null:
					dir = pos.direction_to(t.global_position)
		return {"aim": pos + dir * rng, "tid": 0}
	var extra := 0.0
	match targeting:
		"unit":
			if walking:
				e.filter = _within(c, rng * IN_RANGE, e.get("filter", Callable()))
			else:
				extra = 150.0  # just out of range: walk in, then cast
		"point":
			extra = maxf(float(kit.radius), float(ab.get("indicator_radius", 0.0))) * 0.75
		_:
			extra = float(kit.width) + 30.0
	e.zone = rng + extra
	if targeting == "unit" and slot == "r":
		e.champs_only = true  # a targeted ultimate never goes to a minion by itself
	var target := pick_enemy(c, e)
	if target == null:
		if targeting == "unit":
			return {"fail": "No enemy champion in range - hold right mouse to aim it yourself" if slot == "r" else "No target in range"}
		if targeting == "point":
			return {"aim": to_cursor, "tid": 0}
		return {"aim": pos + (look if look != Vector2.ZERO else forward) * rng, "tid": 0}
	if targeting == "unit":
		return {"aim": target.global_position, "tid": target.net_id}
	var aim := lead(c, target, kit, ab)
	if walking and targeting == "point":
		aim = pos + (aim - pos).limit_length(rng * IN_RANGE)
	return {"aim": aim, "tid": target.net_id}


## Wraps `inner` so only units whose center is within `r` of `c` pass (targeted spells reach
## center to center).
static func _within(c: Champion, r: float, inner: Callable) -> Callable:
	return func(u: Unit) -> bool:
		return c.global_position.distance_to(u.global_position) <= r and (not inner.is_valid() or inner.call(u))


## Wraps `inner` so only units in the half-plane ahead of `dir` pass.
static func _ahead(c: Champion, dir: Vector2, inner: Callable) -> Callable:
	return func(u: Unit) -> bool:
		return (u.global_position - c.global_position).dot(dir) > 0.0 and (not inner.is_valid() or inner.call(u))


## The allied unit (structures, minions and wards included) nearest to `p` within `r`.
static func _nearest_ally(c: Champion, p: Vector2, r: float) -> Unit:
	var best: Unit = null
	var bd := r
	for u in c.world.units:
		if u == c or u.dead or u.team != c.team or not u.targetable():
			continue
		var d: float = u.global_position.distance_to(p) - u.radius
		if d < bd:
			bd = d
			best = u
	return best


## How fast `u` moves right now (the host knows; clients estimate it from the last snapshots).
static func velocity_of(u: Unit) -> Vector2:
	if u.puppet:
		return (u.net_to - u.net_from) / World.SNAP_DT
	return u.velocity


## Where to aim at `t` so a skill of profile `kit` meets it: an intercept for projectiles, the
## predicted spot for areas, beams and zones (after the cast time and any telegraph delay).
static func lead(c: Champion, t: Unit, kit: Dictionary, ab: Dictionary) -> Vector2:
	var v := velocity_of(t)
	var p := t.global_position
	if v.length() < 10.0:
		return p
	var delay := maxf(Effects.num(ab.get("cast_time", 0.0), {"caster": c, "target": c, "rank": maxi(int(c.ranks.get(str(ab.get("slot", "")), 1)), 1)}, 0.0), 0.0)
	match str(kit.get("shape", "")):
		"projectile":
			if not kit.get("homing", false):
				delay += _flight_time(c.global_position, p + v * delay, v, float(kit.get("speed", 900.0)))
		"area", "cone", "beam", "zone", "trap":
			delay += float(kit.get("area_delay", 0.0))
	return c.world.map.clamp_inside(p + (v * delay).limit_length(MAX_LEAD))


## Seconds a projectile from `from` at `speed` needs to meet a target at `at` moving at `v`.
static func _flight_time(from: Vector2, at: Vector2, v: Vector2, speed: float) -> float:
	var d := at - from
	var a := v.dot(v) - speed * speed
	var b := 2.0 * d.dot(v)
	var cc := d.dot(d)
	var tt := d.length() / maxf(speed, 1.0)
	if absf(a) > 0.001:
		var disc := b * b - 4.0 * a * cc
		if disc >= 0.0:
			var s := sqrt(disc)
			var best := INF
			for x in [(-b - s) / (2.0 * a), (-b + s) / (2.0 * a)]:
				if x > 0.0 and x < best:
					best = x
			if best < INF:
				tt = best
	return tt
