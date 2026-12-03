class_name LinkShot
extends Projectile
## Link's straight shots (characters/link, LinkKit): Master Sword beams, the Light Arrow and Cryonis ice
## shards. A kit-scripted swept projectile (see Projectile.swept_hit), so a parry can block it but never
## sends it back. On its way it also touches Link's own objects: beams and arrows set off his bombs (or push a
## bomb held in Stasis), and an arrow passing through one of his ice pillars splits in three (Prism).

const SPECS := {
	# visual radius, hit half-width, hit vfx, prop name
	"beam": [13.0, 35.0, "spark", "beam"],
	"arrow": [16.0, 45.0, "spark", "light_arrow"],
	"shard": [7.0, 18.0, "spark", "shard"],
}

var shot := "beam"
var owner_id := 0
var char_id := "link"
var amount := 0.0            # damage to champions and monsters
var minion_mult := 1.0
var dtype := "magic"
var slow := 0.0
var slow_time := 0.0
var reveal_time := 0.0
var execute := 0.0           # a fully drawn Light Arrow: champions it leaves below this health fraction die
var group := {}              # shards of one shatter share this: target net id -> shards that already hit it
var age := 0.0
var _touched := {}           # bombs and pillars this shot already touched
var _vis_off := Vector2.ZERO # where it left the blade / the bow on screen, relative to its start (eases away)

const VIS_EASE := 0.12


func setup(d: Dictionary) -> void:
	super.setup(d)
	shot = str(d.get("shot", "beam"))
	owner_id = int(d.get("owner", 0))
	char_id = str(d.get("char", "link"))
	var spec: Array = SPECS.get(shot, SPECS.beam)
	radius = float(spec[0])
	sweep_radius = float(spec[1])


## Host: aims and arms a freshly spawned shot. `c` is the context its damage is dealt with (caster = Link).
func init_shot(c: Dictionary, d: Vector2, distance: float, spd: float, dmg: float, damage_type: String) -> void:
	mode = "ability"
	ctx = c
	team = int(c.get("team", 0))
	dir = d.normalized()
	rotation = dir.angle()
	max_dist = distance
	speed = spd
	amount = dmg
	dtype = damage_type
	pierce = -1 if shot == "arrow" else 0
	through_walls = shot != "shard"
	reflectable = false
	swept_hit = _hit_unit


func _hit_unit(u: Unit) -> bool:
	var ch = world.entities.get(owner_id)
	if not (ch is Champion):
		return true
	var amt := amount
	if not (u.is_champion or u is Monster):
		amt *= minion_mult
	if shot == "shard":
		var n := int(group.get(u.net_id, 0))
		group[u.net_id] = n + 1
		if n > 0:
			amt *= 0.5
	var spec: Array = SPECS.get(shot, SPECS.beam)
	var list: Array = [{"type": "damage", "amount": amt, "damage_type": dtype, "vfx": spec[2], "color": color}]
	if slow > 0.0:
		list.append({"type": "slow", "amount": slow, "duration": slow_time})
	if reveal_time > 0.0 and u.is_champion:
		list.append({"type": "reveal", "duration": reveal_time})
	Effects.run(list, Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": global_position - dir * 40.0}))
	if shot == "arrow" and u.is_champion:
		world.fx("hitstop", {"v": [u.net_id], "d": 0.1, "p": u.global_position})
		world.fx("link_vfx", {"k": "arrow_hit", "p": u.global_position, "v": ch.net_id})
		LinkKit.sfx(ch, "arrow_hit", u.global_position)
		LinkKit.try_execute(ch, u, execute, ctx)
	elif shot == "beam":
		LinkKit.sfx(ch, "beam_hit", u.global_position)
	# The arrow passes through minions and monsters and stops at the first champion.
	return shot != "arrow" or u.is_champion


func _swept_step(delta: float) -> void:
	var ch = world.entities.get(owner_id)
	if ch is Champion and shot != "shard":
		var a := global_position
		var b := a + dir * minf(speed * delta, max_dist - traveled)
		for bomb in LinkKit.bombs_of(ch):
			if _touched.has(bomb.net_id) or Geometry2D.get_closest_point_to_segment(bomb.global_position, a, b).distance_to(bomb.global_position) > sweep_radius + LinkBomb.RADIUS:
				continue
			_touched[bomb.net_id] = true
			bomb.light_touch(dir)
		if shot == "arrow":
			for p in LinkKit.pillars_of(ch):
				if _touched.has(p.net_id) or p.dead or Geometry2D.get_closest_point_to_segment(p.global_position, a, b).distance_to(p.global_position) > p.half + 10.0:
					continue
				_touched[p.net_id] = true
				_prism(ch, p)
	super._swept_step(delta)


## Light Arrow through an ice pillar: it splits in three (this one plus two at +-20 degrees), each 60%.
func _prism(ch: Champion, p) -> void:
	var f := float(LinkKit.num(ch, "arrow", "prism_mult", 0.6))
	var spread := deg_to_rad(float(LinkKit.num(ch, "arrow", "prism_angle", 20.0)))
	amount *= f
	var left := maxf(max_dist - traveled, 300.0)
	for s in [-1.0, 1.0]:
		var n: LinkShot = LinkKit.spawn_shot(ch, "arrow", p.global_position, dir.rotated(spread * s), left, speed, amount, dtype, ctx)
		n.minion_mult = minion_mult
		n.slow = slow
		n.slow_time = slow_time
		n.reveal_time = reveal_time
		n.execute = execute
		n._touched = _touched.duplicate()
		n.hit_ids = hit_ids.duplicate()
	world.fx("link_vfx", {"k": "prism", "p": p.global_position, "v": ch.net_id})
	LinkKit.sfx(ch, "prism", p.global_position)


func _ready() -> void:
	super._ready()
	match shot:
		"arrow":
			trail.width = 26.0
		"beam":
			trail.width = 18.0
	# Every peer: a beam leaves the blade tip, the arrow the bow, as Link's sprite shows them right now; the
	# drawing eases from there onto the shot's real line.
	var ch = world.entities.get(owner_id) if world != null else null
	if ch is Unit and shot != "shard":
		var p: Vector2 = ch.weapon_tip() if shot == "beam" else ch.socket("bow")
		if p.is_finite() and p.distance_to(global_position) < 180.0:
			_vis_off = p - global_position


func _process(delta: float) -> void:
	age += delta
	super._process(delta)
	queue_redraw()


func _draw() -> void:
	var off := Vector2.ZERO
	if _vis_off != Vector2.ZERO and age < VIS_EASE:
		var k := age / VIS_EASE
		off = (_vis_off * (1.0 - k * k * (3.0 - 2.0 * k))).rotated(-rotation)
	var spec: Array = SPECS.get(shot, SPECS.beam)
	if LinkVisuals.draw_prop(self, char_id, str(spec[3]), off, age, 0.0, 1.0):
		return
	draw_set_transform(off)
	match shot:
		"beam":
			# A crescent of light, convex side forward.
			var r := 34.0
			draw_texture_rect(Vfx.glow(), Rect2(Vector2(-40, -40), Vector2(80, 80)), false, Color(LinkVisuals.COL_BEAM, 0.55))
			draw_arc(Vector2(-r * 0.55, 0), r, -1.05, 1.05, 18, Color(LinkVisuals.COL_BEAM, 0.9), 9.0, true)
			draw_arc(Vector2(-r * 0.55, 0), r - 3.0, -0.9, 0.9, 16, Color(1, 1, 1, 0.95), 3.5, true)
		"arrow":
			draw_texture_rect(Vfx.glow(), Rect2(Vector2(-60, -30), Vector2(120, 60)), false, Color(LinkVisuals.COL_LIGHT, 0.6))
			draw_line(Vector2(-70, 0), Vector2(26, 0), Color(LinkVisuals.COL_LIGHT, 0.85), 7.0, true)
			draw_line(Vector2(-60, 0), Vector2(24, 0), Color(1, 1, 1), 2.5, true)
			draw_colored_polygon(PackedVector2Array([Vector2(40, 0), Vector2(22, -9), Vector2(22, 9)]), Color(1, 1, 0.9))
		"shard":
			draw_colored_polygon(PackedVector2Array([Vector2(14, 0), Vector2(-8, -6), Vector2(-12, 0), Vector2(-8, 6)]), Color(LinkVisuals.COL_ICE, 0.95))
			draw_line(Vector2(-8, 0), Vector2(12, 0), Color(1, 1, 1, 0.9), 1.5, true)
