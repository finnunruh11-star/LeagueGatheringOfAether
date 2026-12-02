class_name TrinketFx
extends Node2D
## Oracle Lens sweep (World.fx("oracle", {s, dur, r})): a red radar ring that follows the champion
## with a rotating sweep line, for its team only. Registered like a kit (see Kits._kits).

var d := {}
var t := 0.0
var dur := 8.0
var glow: Node2D


static func register() -> void:
	Kits.add_fx("oracle", func(w: World, data: Dictionary) -> void:
		if w == null or w.fx_layer == null:
			return
		var f := TrinketFx.new()
		f.d = data
		f.dur = float(data.get("dur", 8.0))
		w.fx_layer.add_child(f))


static func install(_ch: Champion) -> void:
	pass


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


func _ready() -> void:
	z_index = 2
	glow = Node2D.new()
	glow.material = RuneFx.add_mat()
	glow.draw.connect(_draw_glow)
	add_child(glow)


func _process(delta: float) -> void:
	t += delta
	var u := RuneFx.unit(d.get("s"))
	if t >= dur or u == null or u.dead:
		queue_free()
		return
	global_position = u.global_position
	glow.queue_redraw()


func _draw_glow() -> void:
	var r := float(d.get("r", 600.0))
	var col := Champion.ORACLE_COLOR
	var fade := minf(t / 0.3, 1.0) * minf((dur - t) / 0.5, 1.0)
	glow.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
	glow.draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(col, 0.55 * fade), 3.0, true)
	glow.draw_arc(Vector2.ZERO, r * 0.66, 0.0, TAU, 72, Color(col, 0.15 * fade), 1.5, true)
	var a := t * 2.6
	for i in 18:
		var k := i / 18.0
		glow.draw_line(Vector2.ZERO, Vector2.from_angle(a - k * 0.9) * r, Color(col, 0.22 * (1.0 - k) * fade), 6.0, true)
	glow.draw_line(Vector2.ZERO, Vector2.from_angle(a) * r, Color(1.0, 0.75, 0.7, 0.8 * fade), 2.5, true)
	# An expanding pulse every second.
	var p := fmod(t, 1.0)
	glow.draw_arc(Vector2.ZERO, r * p, 0.0, TAU, 72, Color(col, 0.35 * (1.0 - p) * fade), 3.0, true)
	glow.draw_set_transform(Vector2.ZERO)
