class_name ItemFx
extends Node2D
## Cosmetic-only proc events, replicated by World.fx. Marks replace rather than stack.

var data: Dictionary
var age := 0.0
var duration := 0.65
var color := Color.WHITE
var motif := ""
var form := ""
var caster: Unit
var target: Unit
var world: World
var stage := "proc"
var radius := 70.0
var particles := PackedVector2Array()


static func supported(id: String) -> bool:
	return PrismaticItems.CATALOG.has(id) or PrismaticItems.MYTHICS_1124.has(id)


static func emit(c: Champion, id: String, event: String, target = null, options := {}) -> void:
	if not supported(id) or c.world == null or c.puppet:
		return
	var position: Vector2 = target.global_position if is_instance_valid(target) and target is Unit else c.global_position
	var stage_name := str(options.get("stage", "proc"))
	var key := id + ":" + stage_name
	if stage_name == "proc":
		if c.world.time - float(c.item_fx_times.get(key, -100.0)) < 0.2:
			return
		c.item_fx_times[key] = c.world.time
	var packet := {"id": id, "s": c.net_id, "t": target.net_id if is_instance_valid(target) and target is Unit else c.net_id,
		"event": event, "pos": position}
	if id == "sunfire_aegis" and event == "interval":
		packet.merge({"stage": "zone", "fixed": false, "radius": 325.0, "dur": 1.05})
	packet.merge(options, true)
	c.world.fx("item_proc", packet)


static func play(w: World, packet: Dictionary) -> void:
	var id := str(packet.get("id", ""))
	if not supported(id) or w.fx_layer == null:
		return
	var stage_name := str(packet.get("stage", "proc"))
	for previous in w.fx_layer.get_children():
		if previous is ItemFx and previous.data.id == id and previous.data.s == packet.s and previous.data.t == packet.t \
				and previous.stage == stage_name and not previous.is_queued_for_deletion():
			if stage_name == "proc" and previous.age < 0.2:
				return
			previous.queue_free()
	var fx := ItemFx.new()
	fx.world = w
	fx.data = packet
	fx.stage = stage_name
	fx.duration = clampf(float(packet.get("dur", 0.65)), 0.1, 20.0)
	fx.radius = clampf(float(packet.get("radius", 70.0)), 12.0, 650.0)
	var p := ItemArtwork.profile(Game.items[id])
	fx.color = Color(p.color)
	fx.motif = p.motif
	fx.form = p.form
	fx.caster = w.entities.get(int(packet.s))
	fx.target = w.entities.get(int(packet.t))
	fx.position = packet.pos
	var rng := RandomNumberGenerator.new()
	rng.seed = int(packet.s) * 31 + int(packet.t) * 17 + hash(id)
	for i in 12:
		fx.particles.append(Vector2.from_angle(TAU * i / 12.0 + rng.randf_range(-0.15, 0.15)) * rng.randf_range(0.5, 1.0))
	fx.z_index = 6 if stage_name not in ["warn", "zone", "weakpoint"] else 0
	w.fx_layer.add_child(fx)


func _process(delta: float) -> void:
	age += delta
	if age >= duration:
		queue_free()
		return
	var tracked: Unit = target if is_instance_valid(target) else caster
	if stage in ["warn", "zone"] and data.get("fixed", false):
		tracked = caster
	elif is_instance_valid(tracked):
		position = tracked.global_position
	if stage in ["mark", "puppet", "weakpoint"] and age > 0.25:
		var status_id := "kinkou_weakpoint" if stage == "weakpoint" else "puppeteer_berserk" if stage == "puppet" \
			else "detonation_orb" if data.id == "detonation_orb" else "puppeteer_stacks"
		if not is_instance_valid(target) or target.dead or target.find_status(status_id, caster).is_empty():
			queue_free()
			return
	visible = is_instance_valid(tracked) and world.can_see(tracked, world.local_team) and tracked.visible
	if visible:
		queue_redraw()


func _draw() -> void:
	var f := clampf(age / duration, 0.0, 1.0)
	var fade := minf(age * 18.0, 1.0) * minf((duration - age) * 5.0, 1.0)
	var head := Vector2(0, -65)
	if is_instance_valid(target):
		head.y = -target.radius * 1.3
	if stage == "weakpoint":
		var exposed := age >= float(data.get("delay", 4.0))
		var angle := float(data.get("angle", 0.0))
		draw_arc(Vector2.ZERO, radius, angle - 0.65, angle + 0.65, 18, Color(color, fade * (1.0 if exposed else 0.28)), 4.0, true)
		var at := Vector2.from_angle(angle) * (radius + 10)
		draw_colored_polygon(PackedVector2Array([at, at + Vector2.from_angle(angle + 2.5) * 15, at + Vector2.from_angle(angle - 2.5) * 15]), Color(color, fade))
		return
	if stage in ["warn", "zone"]:
		draw_circle(Vector2.ZERO, radius, Color(color, fade * 0.035))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, Color(color, fade * 0.55), 2.0, true)
		var sweep := TAU * f if stage == "warn" else TAU
		draw_arc(Vector2.ZERO, radius - 5, -PI * 0.5, -PI * 0.5 + maxf(0.01, sweep), 64, Color(color.lightened(0.3), fade * 0.8), 2.0, true)
		for i in 10:
			var at := Vector2.from_angle(TAU * i / 10.0 + age * 0.35) * radius * 0.85
			if motif == "flame":
				draw_polyline(PackedVector2Array([at, at + Vector2(4, -15 - sin(age * 4 + i) * 8), at + Vector2(9, 0)]), Color(color, fade * 0.6), 2, true)
			else:
				draw_circle(at, 2.0, Color(color.lightened(0.6), fade * 0.8))
		return
	if stage in ["mark", "puppet"]:
		var pulse := 0.8 + sin(age * 5) * 0.2
		draw_arc(head, 22, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - f), 32, Color(color, fade * pulse), 2.0, true)
		if data.id == "detonation_orb":
			draw_circle(head, 11, Color(color, fade * 0.4))
			draw_arc(head, 14, age, age + PI * 1.5, 20, Color(color.lightened(0.6), fade), 2.0, true)
		else:
			for i in int(data.get("stacks", 4)):
				draw_circle(head + Vector2(-15 + i * 10, 0), 3, Color(color, fade))
		if stage == "puppet" and is_instance_valid(caster) and world.can_see(caster, world.local_team):
			var from := caster.global_position - position + Vector2(0, -45)
			draw_polyline(PackedVector2Array([from, (from + head) * 0.5 + Vector2(0, -22), head]), Color(color, fade * 0.65), 2.0, true)
		return
	var center := head * 0.35
	var impact := sin(f * PI)
	if motif in ["bolt", "rift"]:
		var from := center + Vector2(0, -90 * (1.0 - f))
		var points := PackedVector2Array([from, from + Vector2(12, 30), from + Vector2(-8, 40), center])
		draw_polyline(points, Color(color, fade * 0.22), 8, true)
		draw_polyline(points, Color(color.lightened(0.65), fade), 2, true)
	elif motif in ["flame", "blood"]:
		for i in 6:
			var at := center + Vector2(-25 + i * 10, 14)
			var height := 20 + sin(age * 8 + i) * 12 + impact * 25
			draw_colored_polygon(PackedVector2Array([at - Vector2(7, 0), at + Vector2(4, -height), at + Vector2(9, -8)]),
				Color(color, fade * 0.55))
			draw_line(at, at + Vector2(3, -height * 0.65), Color(color.lightened(0.65), fade), 2, true)
	elif motif in ["shield", "ice"] or form in ["armor", "shield", "gauntlet", "cloak", "crown", "helmet"]:
		var shell := PackedVector2Array()
		for i in 6: shell.append(center + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * (35 + impact * 14))
		draw_colored_polygon(shell, Color(color, fade * 0.08))
		shell.append(shell[0])
		draw_polyline(shell, Color(color, fade * 0.8), 2.0, true)
	elif form in ["sword", "saber", "dagger", "axe", "cleaver", "harpoon", "claw", "greatsword"]:
		for i in 3:
			draw_arc(center + Vector2(i * 6, i * 4), 28 + impact * 25, -PI * 0.8 + f, PI * 0.25 + f, 24,
				Color(color.lightened(i * 0.2), fade * (0.9 - i * 0.2)), 4 - i, true)
	else:
		draw_arc(center, 15 + f * 55, 0, TAU, 32, Color(color, fade * 0.7), 2.0, true)
		for i in 4:
			var at := center + Vector2.from_angle(i * PI * 0.5 + age * 2) * (24 + impact * 18)
			draw_line(at - Vector2(5, 0), at + Vector2(5, 0), Color(color.lightened(0.5), fade), 2, true)
			draw_line(at - Vector2(0, 5), at + Vector2(0, 5), Color(color.lightened(0.5), fade), 2, true)
	for i in particles.size():
		var at := center + particles[i] * (15 + f * 70) + Vector2(0, -f * 20)
		draw_circle(at, 1.5 + (1.0 - f), Color(color.lightened(0.4), fade * (1.0 - f)))
	if is_instance_valid(caster) and is_instance_valid(target) and caster != target and caster.team == target.team \
			and world.can_see(caster, world.local_team):
		var from := caster.global_position - position + Vector2(0, -35)
		draw_polyline(PackedVector2Array([from, (from + center) * 0.5 + Vector2(0, -25), center]), Color(color, fade * 0.55), 2.0, true)
