class_name ModelView
extends Sprite2D
## Shows a unit as its character's 3D model instead of its sprite sheets (run the game with --models).
##
## The model stands in a small viewport of its own, seen by the camera its sheets were rendered with, and this
## sprite shows that viewport where the sheet frame would be. Poses come from the model's animations - one per
## sheet, with the same frames - at the frame the unit's sprite logic asks for, so timing, hit frames and
## wind-ups stay those of the sheets. What a character's folder needs is in characters/MODDING.md ("Models").

const SHARPEST := 4.0   # most viewport pixels per sprite pixel (the viewport follows the size the unit has on screen)
const FINER := 2.0      # viewport pixels per screen pixel: fine outlines come out as soft as in the rendered sheets
## The one material of every model. What a face looks like is in its corners (written by the exporter, see
## characters/MODDING.md "Models"): its colour, how it takes the rim light and the highlight, and whether it is
## shaded, glows, or belongs to the outline. One material means one mesh is skinned and drawn in one go.
##
## Shaded faces get flat colours in soft bands, as the sheets have them: the side away from the light is mixed
## with a cool violet version of the colour, the lit rim of the silhouette catches a pale light, and shiny
## faces get a highlight band. The light keeps its place while the model turns under it. The outline is a
## slightly bigger copy of each part turned inside out, of which only the far side is drawn.
##
## The colours are mixed in linear light, as the sheets' renderer does, whatever the game's renderer works in
## (Compatibility hands a shader its colours as they are on screen, the others in linear light).
const SHADE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 shadow_tint = vec3(0.1812, 0.1384, 0.3916);   // in linear light, like rim_tint
uniform vec3 rim_tint = vec3(0.6724, 0.5776, 1.0);
uniform vec3 to_light = vec3(-0.2693, 0.8829, 0.3846);
uniform float dark = 0.55;      // how much of the plain colour is left in the shade
uniform float lit_at = 0.184;   // facing the light by this much (cosine) is fully lit

vec3 shown(vec3 c) {
	c = clamp(c, 0.0, 1.0);
	return OUTPUT_IS_SRGB ? mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)) : c;
}

void fragment() {
	// the mesh carries its colours as they are on screen
	vec3 base = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	float kind = UV2.x;
	if (kind > 1.5) {
		if (FRONT_FACING == false) {
			discard;
		}
		ALBEDO = shown(base);
	} else if (kind > 0.5) {
		ALBEDO = shown(base * UV2.y);
	} else {
		vec3 n = normalize(NORMAL);
		vec3 l = normalize(mat3(VIEW_MATRIX) * to_light);
		vec3 v = vec3(0.0, 0.0, 1.0);       // the camera is orthographic
		float band = mix(dark, 1.0, smoothstep(0.0, lit_at, dot(n, l)));
		vec3 col = mix(base * shadow_tint, base, band);
		float nv = abs(dot(n, v));
		float edge = clamp((1.0 - pow(nv, 0.7) - 0.62) / 0.16, 0.0, 1.0) * UV.x * band;
		col = mix(col, 1.0 - (1.0 - col) * (1.0 - rim_tint), edge);
		float nh = dot(n, normalize(l + v));
		float den = 1.0 - 0.993853 * nh * nh;
		float shine = 0.22 + 0.6 * 0.006147 / (3.14159 * den * den * max(nv, 0.1));
		col += vec3(0.75, 0.75, 0.8) * clamp((shine - 0.45) / 0.15, 0.0, 1.0) * UV.y;
		ALBEDO = shown(col);
	}
}
"""
## How the viewport's picture is put on screen. Its edges come mixed with the empty background, which blending
## it over the map would do a second time (dark fringes): this takes that mix out again.
const PLAIN := """
shader_type canvas_item;

void fragment() {
	float a = texture(TEXTURE, UV).a;
	if (a > 0.0) {
		COLOR.rgb /= a;
	}
}
"""
## The shadow on the ground is the model's own outline once more, soft, dark and laid flat (see SHADOW_LIE).
const SHADOW := """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.153, 0.098, 0.224, 0.36);
varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	float a = 0.0;
	for (int i = -2; i <= 2; i++) {
		for (int j = -2; j <= 2; j++) {
			a += texture(TEXTURE, UV + vec2(float(i), float(j)) * 0.006).a;
		}
	}
	COLOR = vec4(tint.rgb, tint.a * fade * a / 25.0);
}
"""
## Where a point one pixel above the feet throws its shadow: a little to the left and below them. That is the sun
## the sheets' shadows are rendered with (high up, behind her on the right), seen by the tilted camera.
const SHADOW_LIE := Vector2(0.281, -0.225)
static var _templates := {}   # character id -> {bytes, scene}: its model as a scene to copy (null if unreadable)
static var _shaders := {}
static var plain: ShaderMaterial   # the material every model view is drawn with unless it gets another (stealth)
static var _shadow_material: ShaderMaterial

var model: Dictionary             # the "model" entry of the unit's sprite (see Content._model)
var frame_shift := Vector2.ZERO   # from the feet to the middle of the frame, in sprite pixels
var viewport: SubViewport
var pivot: Node3D                 # turns the model to the unit's facing
var player: AnimationPlayer
var skeleton: Skeleton3D
var shadow: Sprite2D
var _pistol: Array = []
var _holster: Array = []
var _names := {}                  # a clip's sheet -> the model's animation for it ("" if it has none)
var _anim := ""                   # the pose asked for: animation, frame and facing
var _frame := 0.0
var _angle := 0.0
var _playing := ""
var _blend_next := 0.0            # seconds the next change of animation is blended over (asked for by the unit)
var _blend_len := 0.0
var _blend_t := 0.0
var _delta := 0.0
var _from_pos := PackedVector3Array()   # the pose a blend starts from, bone by bone (empty: no blend is running)
var _from_rot: Array = []
var _from_scale := PackedVector3Array()
var _sharp := 0.0                 # viewport pixels per sprite pixel right now
var _too_sharp := 0.0             # seconds the viewport has been bigger than the screen needs


static func enabled() -> bool:
	return Game.cmdline.has("models")


## --models=smooth: the model faces exactly where the unit does instead of along one of the sheet's directions.
static func turns_freely() -> bool:
	return str(Game.cmdline.get("models", "")) == "smooth"


## Whether a unit with this sprite is to be drawn from a model.
static func usable(sprite_info) -> bool:
	return enabled() and sprite_info is Dictionary and sprite_info.get("model") is Dictionary


static func prepare(sprite_info) -> bool:
	return not usable(sprite_info) or _template(sprite_info.model) != null


## Frees the models read so far (they are kept outside the scene tree).
static func clear() -> void:
	for key in _templates:
		if _templates[key].scene != null:
			_templates[key].scene.free()
	_templates.clear()
	_shaders.clear()
	plain = null
	_shadow_material = null


## Builds the viewport with the camera and a copy of the model. False if the model can't be read.
func setup(sprite_info: Dictionary) -> bool:
	model = sprite_info.model
	var template = _template(model)
	if template == null:
		return false
	var px := int(model.frame)
	frame_shift = Vector2(px, px) * 0.5 - Vector2(model.anchor)
	viewport = SubViewport.new()
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	# The sheets' camera: orthographic, tilted from straight down, looking at the character's middle.
	var cam := Camera3D.new()
	var tilt := deg_to_rad(float(model.tilt))
	var target := Vector3(0.0, float(model.target), 0.0)
	var from := target + Vector3(0.0, cos(tilt), sin(tilt)) * 10.0
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(model.ortho)
	cam.near = 0.5
	cam.far = 30.0
	cam.transform = Transform3D(Basis.looking_at(target - from, Vector3.UP), from)
	viewport.add_child(cam)
	pivot = Node3D.new()
	viewport.add_child(pivot)
	var copy: Node3D = template.duplicate()
	pivot.add_child(copy)
	for n in copy.find_children("*", "AnimationPlayer", true, false):
		player = n
	for n in copy.find_children("*", "Skeleton3D", true, false):
		skeleton = n
	for n in copy.find_children("*", "MeshInstance3D", true, false):
		if model.pistol.has(str(n.name)):
			_pistol.append(n)
		elif model.holster.has(str(n.name)):
			_holster.append(n)
	texture = viewport.get_texture()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if plain == null:
		plain = ShaderMaterial.new()
		plain.shader = _shader("plain", PLAIN)
		_shadow_material = ShaderMaterial.new()
		_shadow_material.shader = _shader("shadow", SHADOW)
	material = plain
	shadow = Sprite2D.new()
	shadow.texture = texture
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shadow.show_behind_parent = true
	shadow.material = _shadow_material
	add_child(shadow)
	_sharpen(1.0)
	return player != null


## Asks for frame `frame` (may lie between two frames) of the animation that goes with sprite clip `clip`, facing
## `angle` (as on screen: 0 is right, a quarter turn is down). False if the model has no such animation.
func pose(clip: Dictionary, frame: float, angle: float) -> bool:
	var anim := animation_of(clip)
	if anim == "":
		return false
	_anim = anim
	_frame = frame
	_angle = angle
	return true


## Asks for the change of animation that comes with this frame's pose to be blended: the bones move from the
## pose they are in to the new animation over `seconds`, instead of jumping there. It is to a model what the
## cross-fade between two frames is to sheets, only that nothing is seen twice.
func blend(seconds: float) -> void:
	_blend_next = seconds


## How far the blend into the animation shown has come: 0 at its start, 1 once the animation plays as it is.
func blend_weight() -> float:
	return 1.0 if _from_rot.is_empty() else smoothstep(0.0, 1.0, _blend_t / maxf(_blend_len, 0.001))


## The model's animation for sprite clip `clip` (named like the clip's sheet), "" if it has none.
func animation_of(clip: Dictionary) -> String:
	var sheet := str(clip.get("sheet", ""))
	if not _names.has(sheet):
		var anim := sheet.get_file().get_basename()
		_names[sheet] = anim if player != null and player.has_animation(anim) else ""
	return _names[sheet]


## Runs after the unit has chosen the pose: the model is posed and drawn only while it can be seen, with as
## many pixels as it covers on screen.
func _process(delta: float) -> void:
	_delta = delta
	var on := is_visible_in_tree() and _anim != ""
	if on:
		var xf := get_global_transform_with_canvas()
		var shown := xf.get_scale().x * _sharp      # canvas pixels per sprite pixel
		on = get_viewport_rect().grow(float(model.frame) * shown).has_point(xf.origin)
		if on:
			var want := clampf(ceilf(shown * get_viewport().get_stretch_transform().get_scale().x * FINER * 2.0 - 0.2) * 0.5, 0.5, SHARPEST)
			# Growing is done at once; shrinking waits, so a zoom or a squash doesn't rebuild the viewport every frame.
			_too_sharp = _too_sharp + delta if want < _sharp else 0.0
			if want > _sharp or _too_sharp > 0.5:
				_sharpen(want)
	shadow.visible = material == plain      # none while the unit is shown as a stealth shimmer
	var mode := SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if viewport.render_target_update_mode != mode:
		viewport.render_target_update_mode = mode
	if on:
		_apply()
	else:
		_from_rot.clear()
	_blend_next = 0.0


func _sharpen(to: float) -> void:
	_sharp = to
	_too_sharp = 0.0
	var px := int(model.frame)
	viewport.size = Vector2i(roundi(px * to), roundi(px * to))
	scale = Vector2.ONE / to
	# The shadow turns about the feet: they stay where they are, everything above them is laid down.
	var feet := -frame_shift * to
	var lie := Transform2D(Vector2.RIGHT, SHADOW_LIE, Vector2.ZERO)
	shadow.transform = Transform2D(Vector2.RIGHT, SHADOW_LIE, feet - lie * feet)


func _apply() -> void:
	if _anim != _playing:
		_from_rot.clear()
		if _blend_next > 0.0 and _playing != "" and skeleton != null:
			# the pose the bones are in right now (itself part-way through a blend, if one was running)
			_blend_len = _blend_next
			_blend_t = 0.0
			var bones := skeleton.get_bone_count()
			_from_pos.resize(bones)
			_from_scale.resize(bones)
			for i in bones:
				_from_pos[i] = skeleton.get_bone_pose_position(i)
				_from_rot.append(skeleton.get_bone_pose_rotation(i))
				_from_scale[i] = skeleton.get_bone_pose_scale(i)
		_playing = _anim
		player.play(_anim)
		player.pause()
	player.seek(_frame / float(model.keys_per_second), true)
	if not _from_rot.is_empty():
		_blend_t += _delta
		var w := blend_weight()
		if w >= 1.0:
			_from_rot.clear()
		else:
			for i in _from_rot.size():
				skeleton.set_bone_pose_position(i, _from_pos[i].lerp(skeleton.get_bone_pose_position(i), w))
				skeleton.set_bone_pose_rotation(i, (_from_rot[i] as Quaternion).slerp(skeleton.get_bone_pose_rotation(i), w))
				skeleton.set_bone_pose_scale(i, _from_scale[i].lerp(skeleton.get_bone_pose_scale(i), w))
	pivot.rotation.y = -_angle
	var data = model.clips.get(_anim)
	var drawn := false
	var hidden := false
	if data is Dictionary:
		var f := int(_frame)
		drawn = data.get("pistol") is Array and f < data.pistol.size() and int(data.pistol[f]) != 0
		hidden = data.get("hidden") is Array and f < data.hidden.size() and int(data.hidden[f]) != 0
	for n in _pistol:
		n.visible = drawn
	for n in _holster:
		n.visible = not drawn
	pivot.visible = not hidden


## The character's model as a scene, read from its folder once and copied for every unit.
static func _template(m: Dictionary):
	var key := str(m.char)
	var def = Game.characters.get(key)
	if not (def is Dictionary):
		return null
	var bytes := Content.file_bytes(def.pack, str(m.glb))
	# A reloaded character brings new files: the scene is kept with the bytes it was made from.
	if _templates.has(key) and _templates[key].bytes == bytes:
		return _templates[key].scene
	var scene: Node3D = null
	if bytes is PackedByteArray:
		var t0 := Time.get_ticks_usec()
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_buffer(bytes, "", state) == OK:
			scene = doc.generate_scene(state) as Node3D
		if scene != null:
			_dress(scene)
			if Perf.on:
				Perf.step("model: read %s" % key, t0, "%.1f MB" % (bytes.size() / 1048576.0))
	if scene == null:
		push_warning("[model] %s: could not read %s" % [key, m.glb])
	if _templates.has(key) and _templates[key].scene != null:
		_templates[key].scene.free()
	_templates[key] = {"bytes": bytes, "scene": scene}
	return scene


## Gives every surface the game's own material (SHADE).
static func _dress(scene: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _shader("shade", SHADE)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, mat)


static func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = code
		_shaders[key] = sh
	return _shaders[key]