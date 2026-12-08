class_name MargulonOrd
extends Node2D
## A thrown or flying piece of ordnance from MargulonKit, synced to every client: a "grenade" (bouncing, lobbed),
## a "rocket" (homing or steered) or a "gunship" (the helicopter circling over an area). The host moves it (the kit
## sets position, `ang`, `z` and `u` every frame); clients interpolate. It draws nothing itself: MargulonFx.draw_ord
## and MargulonFx.tick_ord draw it and its trails, so the look can be restyled without touching gameplay.
## Kind "camera" focus works on it (World points a camera at any Node2D entity).

var world: World
var net_id := 0
var puppet := false
var kind := "grenade"          # grenade | rocket | gunship
var team := 0
var owner_id := 0              # net id of the champion who made it
var ang := 0.0                 # heading in radians (rocket nose, helicopter body)
var z := 0.0                   # height above the ground in world units (grenade arc, helicopter altitude)
var u := 0.0                   # kind-specific: grenade flight progress 0..1, rocket speed, gunship shots left
var center := Vector2.ZERO     # gunship: the area's center (for the area ring)
var radius := 0.0              # gunship: the area's radius
var steered := false           # rocket: steered by the cursor (false = homing)
var life := 0.0
var fx_state := {}             # free scratch space for MargulonFx (particle accumulators...)

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0


func setup(d: Dictionary) -> void:
	global_position = d.get("pos", Vector2.ZERO)
	kind = str(d.get("kind", "grenade"))
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	ang = float(d.get("ang", 0.0))
	center = d.get("center", global_position)
	radius = float(d.get("radius", 0.0))
	steered = bool(d.get("steered", false))
	net_from = global_position
	net_to = global_position
	z_index = 3 if kind == "gunship" else 1


func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([global_position.x, global_position.y, ang, z, u])


func apply_net_state(s: PackedFloat32Array) -> void:
	if s.size() < 5:
		return
	net_from = global_position
	net_to = Vector2(s[0], s[1])
	net_t = 0.0
	ang = s[2]
	z = s[3]
	u = s[4]


func _process(delta: float) -> void:
	life += delta
	if puppet:
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	MargulonFx.tick_ord(self, delta)
	queue_redraw()


func _draw() -> void:
	MargulonFx.draw_ord(self)
