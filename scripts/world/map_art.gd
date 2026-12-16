class_name MapArt
extends Node2D
## Procedural pixel-art look for GameMap (no art assets). Small tileable
## textures are generated once (cached between matches). All static layers are
## rendered once into texel-resolution SubViewports (1 texel = PX world px) and
## shown as a few sprites, so the whole map costs ~1 draw call per tile.
## Only the small fountain effects animate.

const PX := 2.0  # world pixels per texel
const FACE := 40.0  # cliff front-face height (20 texels)
const STRIP := 24.0  # width of the strips a cliff's edges are sorted into (see _strips)
const PAD := 320.0  # baked out-of-bounds margin around the map
const TILE := 4096  # max render-target edge in texels
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

const LAYOUT_DIR := "user://cache/map_art"
const LAYOUT_KEEP := 12  # layouts kept on disk (the oldest go first)
const LAYOUT_PARTS := ["paths", "bands", "plazas", "cliffs", "water", "floors", "flat", "tall", "leaves"]

static var _cache := {}

var map: GameMap
var rng := RandomNumberGenerator.new()
var tex := {}
var macro: ImageTexture
var paths: Array = []  # [polyline, half width]: lanes, base connectors, dummy patches
var bands: Array = []  # [polygons, texture key, modulate], drawn in order
var plazas: Array = []  # [team, rim, floor]
var cliffs: Array = []
var water: Array = []  # merged river polygons
var floors: Array = []  # [polygon, kind]: trampled camp spots and pit floors
var flat: Array = []  # [dest, src, modulate] ground clutter
var tall: Array = []  # bushes, boulders and trees, drawn above the cliffs
var leaves: Array = []  # brush foliage, drawn over the ground (units stand "in" it)
var _path_boxes: Array = []  # for each of `paths`, the box it lies in (with its width)
var _layout_task := -1
var _cancelled := false
var _cancel_mutex := Mutex.new()


func build(m: GameMap) -> void:
	_setup(m)
	_prepare_layout()
	_finish_build()


func build_async(m: GameMap) -> void:
	_setup(m)
	_layout_task = WorkerThreadPool.add_task(_prepare_layout, true, "Map decoration layout")
	while not WorkerThreadPool.is_task_completed(_layout_task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(_layout_task)
	_layout_task = -1
	if is_inside_tree() and not _is_cancelled():
		_finish_build()


func cancel() -> void:
	_cancel_mutex.lock()
	_cancelled = true
	_cancel_mutex.unlock()


func _is_cancelled() -> bool:
	_cancel_mutex.lock()
	var result := _cancelled
	_cancel_mutex.unlock()
	return result


func _exit_tree() -> void:
	cancel()
	if _layout_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_layout_task)
		_layout_task = -1


func _setup(m: GameMap) -> void:
	map = m
	rng.seed = hash(str(m.data.get("name", "")) + str(m.size))
	var key := m.ground.to_html() + m.lane_color.to_html() + m.wall_color.to_html() + str(m.data.get("river_color", "")) \
		+ str(m.data.get("visual_theme", "")) + str(m.data.get("foliage_color", "")) + str(m.data.get("brush_color", ""))
	if not _cache.has(key):
		_cache[key] = _make_textures()
	tex = _cache[key]
	macro = _macro_tex()


func _prepare_layout() -> void:
	var pt := Time.get_ticks_usec()
	# Laying out the cliffs and the decoration takes seconds on a big map, so the result is kept on disk and
	# only made again when the map, or the code that lays it out, has changed.
	var stamp := _layout_stamp()
	var read := _read_layout(stamp)
	if not read:
		_make_shapes()
		_scatter()
		if _is_cancelled():
			return
		tall.sort_custom(func(a, b): return a[0].end.y < b[0].end.y)
		leaves.sort_custom(func(a, b): return a[0].end.y < b[0].end.y)
		_write_layout(stamp)
	if Perf.on:
		Perf.step("match:     art layout " + ("read from disk" if read else "made"), pt,
			"%d cliffs, %d ground sprites, %d tall, %d leaves" % [cliffs.size(), flat.size(), tall.size(), leaves.size()])


func _finish_build() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_layer(self, _draw_far)
	_bake([_draw_ground, _draw_soft, _draw_paths, _draw_sprites.bind(flat), _draw_brush, _draw_cliffs, _draw_cliff_shade, _draw_sprites.bind(tall), _draw_boundary])
	if map.data.get("visual_theme") == "haunted":
		var air := HauntedAir.new()
		air.map_size = map.size
		add_child(air)
	for t in 2:
		var spin := FountainSpin.new()
		var sparks := FountainSparks.new()
		spin.color = Game.TEAM_COLORS[t]
		sparks.color = spin.color
		spin.radius = map.fountain_radius
		spin.position = map.spawns[t]
		sparks.position = map.spawns[t]
		add_child(spin)
		add_child(sparks)


## What the layout depends on, as one hash: this script, the map script, the engine version and the map itself.
## Empty when the scripts can't be read (then nothing is kept on disk).
func _layout_stamp() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for file in ["res://scripts/world/map_art.gd", "res://scripts/world/map.gd"]:
		var source := FileAccess.get_file_as_bytes(file)
		if source.is_empty():
			return ""
		ctx.update(source)
	ctx.update(var_to_bytes([Engine.get_version_info().get("hash", ""), map.data]))
	return ctx.finish().hex_encode()


## Takes the layout from disk if one with this stamp is there. False if not (or if it can't be used).
func _read_layout(stamp: String) -> bool:
	if stamp == "":
		return false
	var f := FileAccess.open_compressed("%s/%s.bin" % [LAYOUT_DIR, stamp.left(32)], FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	var d = f.get_var()
	if not (d is Dictionary) or d.get("stamp") != stamp:
		return false
	for part in LAYOUT_PARTS:
		if not (d.get(part) is Array):
			return false
	for part in LAYOUT_PARTS:
		set(part, d[part])
	return true


func _write_layout(stamp: String) -> void:
	if stamp == "" or DirAccess.make_dir_recursive_absolute(LAYOUT_DIR) != OK:
		return
	var dir := DirAccess.open(LAYOUT_DIR)
	if dir != null:
		var old: Array = Array(dir.get_files()).filter(func(n): return str(n).ends_with(".bin"))
		old.sort_custom(func(a, b): return FileAccess.get_modified_time(LAYOUT_DIR + "/" + a) > FileAccess.get_modified_time(LAYOUT_DIR + "/" + b))
		for i in range(LAYOUT_KEEP - 1, old.size()):
			dir.remove(old[i])
	var f := FileAccess.open_compressed("%s/%s.bin" % [LAYOUT_DIR, stamp.left(32)], FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	var d := {"stamp": stamp}
	for part in LAYOUT_PARTS:
		d[part] = get(part)
	f.store_var(d)


## The part of the map that the render target `c` is baked into covers (everything, for a layer drawn live).
static func _tile(c: CanvasItem) -> Rect2:
	var vp := c.get_viewport()
	if vp is SubViewport:
		return vp.canvas_transform.affine_inverse() * Rect2(Vector2.ZERO, Vector2(vp.size))
	return Rect2(-1e9, -1e9, 2e9, 2e9)


## Whether a cliff reaches into `tile` (with room for its shadow and outlines), so it has to be drawn there.
static func _cliff_in(w: Dictionary, tile: Rect2) -> bool:
	var box: Rect2 = w.rect if w.has("rect") else w.box
	return tile.intersects(box.grow(40.0))


func _layer(parent: Node, fn: Callable) -> ArtLayer:
	var n := ArtLayer.new()
	n.fn = fn
	parent.add_child(n)
	return n


## Renders the static layers once (UPDATE_ONCE) into render targets.
func _bake(fns: Array) -> void:
	var origin := -Vector2(PAD, PAD)
	var full := Vector2i(((map.size + Vector2(PAD, PAD) * 2.0) / PX).ceil())
	for ix in range(0, full.x, TILE):
		for iy in range(0, full.y, TILE):
			var at := origin + Vector2(ix, iy) * PX
			var vp := SubViewport.new()
			vp.size = Vector2i(mini(TILE, full.x - ix), mini(TILE, full.y - iy))
			vp.disable_3d = true
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
			vp.canvas_item_default_texture_repeat = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_REPEAT_ENABLED
			add_child(vp)
			vp.canvas_transform = Transform2D(0.0, Vector2.ONE / PX, 0.0, -at / PX)
			for fn: Callable in fns:
				var l := _layer(vp, fn)
				if fn == _draw_soft or fn == _draw_cliff_shade:
					l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
					l.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			var spr := Sprite2D.new()
			spr.texture = vp.get_texture()
			spr.centered = false
			spr.position = at
			spr.scale = Vector2(PX, PX)
			spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			add_child(spr)


# ---------------------------------------------------------------- shapes ---

func _make_shapes() -> void:
	var bases := map._polys(map.data.get("base_floor"), map.mirror_mode != "")
	for team in bases.size():
		plazas.append([team, _grow(bases[team], 9.0), bases[team]])
	var nexus := [null, null]
	for s in map.structures:
		if s.kind == "nexus":
			nexus[s.team] = s.pos
	for l in map.lanes:
		paths.append([l, map.lane_width])
	for t in 2:
		var sp: Vector2 = map.spawns[t]
		var hub: Vector2 = sp if nexus[t] == null else nexus[t]
		for l in map.lanes:
			var e: Vector2 = l[0] if t == 0 else l[l.size() - 1]
			if hub.distance_to(e) > 4.0:
				paths.append([PackedVector2Array([hub, e]), 62.0])
		var parts: Array = [_circle(sp, clampf(map.fountain_radius * 0.56, 90.0, 160.0), 48)]
		if nexus[t] != null:
			parts.append(_circle(hub, 108.0, 40))
			parts.append_array(_offset_line(PackedVector2Array([sp, hub]), 74.0))
		for p in _union(parts):
			plazas.append([t, _grow(p, 9.0), p])
	var worn := []
	var rim := []
	var fill := []
	for p in paths:
		worn.append_array(_offset_line(p[0], p[1] + 12.0))
		rim.append_array(_offset_line(p[0], p[1]))
		fill.append_array(_offset_line(p[0], p[1] - 6.0))
	for d in map.dummies:  # just a subtle trampled patch, so it doesn't read as an obstacle
		worn.append_array(_offset_line(PackedVector2Array([d, d + Vector2(0.5, 0)]), 40.0))
	bands = [[worn, "grass", Color(1.08, 1.04, 0.89)], [rim, "dirt", Color(0.87, 0.88, 0.84)],
		[fill, "dirt", Color.WHITE], [fill, "paving", Color.WHITE]]
	for r in map.walls:
		cliffs.append(_cliff(r))
	for p in map.polys:
		cliffs.append(_cliff_poly(p))
	water = _union(map.rivers.duplicate())
	for c in map.camps:
		if c.kind == "scuttle":
			continue
		var pit: bool = c.kind in ["dragon", "baron", "elder", "vilemaw"]
		floors.append([_circle(c.pos, 560.0 if pit else 250.0, 40), "pit" if pit else "camp"])


## Cliff = jagged outline (always inside the collision rect) split along a
## jagged lip into a lit top face and a darker front face along the bottom.
func _cliff(r: Rect2) -> Dictionary:
	var outline := _rock_outline(r)
	var inner := _grow(outline, -2.0)
	var cut := r.end.y - minf(FACE, r.size.y * 0.4)
	var lip := PackedVector2Array()
	var x := r.position.x - 20.0
	while x < r.end.x + 36.0:
		lip.append(Vector2(x, cut + roundf(rng.randf_range(-2.0, 2.0)) * 2.0))
		x += 16.0
	var below := lip.duplicate()
	below.append_array(PackedVector2Array([Vector2(x, r.end.y + 20.0), Vector2(r.position.x - 20.0, r.end.y + 20.0)]))
	var above := lip.duplicate()
	above.reverse()
	above.append_array(PackedVector2Array([Vector2(r.position.x - 20.0, r.position.y - 20.0), Vector2(x, r.position.y - 20.0)]))
	return {"outline": outline, "rect": r, "cut": cut, "bottom": r.end.y,
		"face": Geometry2D.intersect_polygons(inner, below),
		"top": Geometry2D.intersect_polygons(inner, above),
		"lip": Geometry2D.intersect_polyline_with_polygon(lip, inner)}


func _rock_outline(r: Rect2) -> PackedVector2Array:
	var rc := minf(14.0, minf(r.size.x, r.size.y) * 0.3)
	var jit := minf(5.0, minf(r.size.x, r.size.y) * 0.12)
	var a := r.position + Vector2(rc, rc)
	var b := r.end - Vector2(rc, rc)
	var ends := [Vector2(b.x, a.y), b, Vector2(a.x, b.y), a]
	var pts := PackedVector2Array()
	for k in 4:
		var n := Vector2.from_angle(-PI / 2.0 + k * PI / 2.0)
		var p0: Vector2 = ends[(k + 3) % 4] + n * rc
		var p1: Vector2 = ends[k] + n * rc
		var steps := maxi(1, int(p0.distance_to(p1) / 22.0))
		for i in steps:
			pts.append(p0.lerp(p1, float(i) / steps) - (n * rng.randf_range(0.0, jit) if i > 0 else Vector2.ZERO))
		for i in 5:
			pts.append(ends[k] + Vector2.from_angle(-PI / 2.0 + (k + i / 5.0) * PI / 2.0) * rc)
	return pts


## Polygon cliff: like _cliff, but the front face is wherever the outline faces down: the lit
## top is the outline intersected with itself raised by FACE, the face is the rest.
func _cliff_poly(p: PackedVector2Array) -> Dictionary:
	var outline := _rock_outline_poly(p)
	if not _drawable(outline):
		outline = p
	var inner := _grow(outline, -2.0)
	var raised := Transform2D(0.0, Vector2(0.0, -FACE)) * inner
	var faces := []
	var strips := _strips(inner)
	for f in _outer(Geometry2D.clip_polygons(inner, raised)):
		var vs := PackedFloat32Array()
		for q in f:
			vs.append(_face_v(q, inner, strips))
		faces.append([f, vs])
	return {"outline": outline, "top": _outer(Geometry2D.intersect_polygons(inner, raised)), "faces": faces, "box": GameMap._box(p)}


## Drawable outer polygons of a clipping result (holes have the opposite winding of the largest
## polygon; thin slivers that can't be triangulated are dropped).
static func _outer(list: Array) -> Array:
	var ref := 0.0
	for q in list:
		if absf(_area(q)) > absf(ref):
			ref = _area(q)
	return list.filter(func(q): return signf(_area(q)) == signf(ref) and _drawable(q))


static func _drawable(p: PackedVector2Array) -> bool:
	return p.size() >= 3 and not Geometry2D.triangulate_polygon(p).is_empty()


## Face texture row at `q`: 0 at the lip, 1 at the foot of the cliff (FACE further down). That is how far the
## cliff goes on straight below `q`: the spots 2, 6, 10 ... below it are tried until one is outside `poly`.
## Only the first is really asked for; the others follow from the edges that cross the line below `q`, which are
## among the few of its strip (see _strips).
static func _face_v(q: Vector2, poly: PackedVector2Array, strips: Dictionary) -> float:
	var from := q.y + 2.0
	if not Geometry2D.is_point_in_polygon(Vector2(q.x, from), poly):
		return 1.0
	var cuts := PackedFloat64Array()    # where the line straight down from there crosses an edge, within FACE
	var n := poly.size()
	for i: int in strips.get(floori(q.x / STRIP), []):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		if (a.x <= q.x) != (b.x <= q.x):
			var y := a.y + (q.x - a.x) / (b.x - a.x) * (b.y - a.y)
			if y > from and y < from + FACE:
				cuts.append(y)
	var d := 4.0
	while d < FACE:
		var crossed := 0
		for y in cuts:
			crossed += int(y < from + d)
		if crossed % 2 == 1:
			break    # an odd number of edges on the way: this spot is outside
		d += 4.0
	return clampf(1.0 - d / FACE, 0.0, 1.0)


## The edges of `poly` (by the index of their first corner) sorted into vertical strips of the map, STRIP wide:
## {strip number: edges that pass through it}. What lies straight above or below a point is then found among
## the few edges of its strip instead of all of them.
static func _strips(poly: PackedVector2Array) -> Dictionary:
	var strips := {}
	var n := poly.size()
	for i in n:
		var x0 := poly[i].x
		var x1 := poly[(i + 1) % n].x
		for s in range(floori(minf(x0, x1) / STRIP), floori(maxf(x0, x1) / STRIP) + 1):
			if not strips.has(s):
				strips[s] = PackedInt32Array()
			strips[s].append(i)
	return strips


## Jagged rock outline a little inside polygon `p` (edges subdivided and nudged inward).
func _rock_outline_poly(p: PackedVector2Array) -> PackedVector2Array:
	var g := Geometry2D.offset_polygon(p, -3.0, Geometry2D.JOIN_ROUND)
	var base: PackedVector2Array = p
	var best := 0.0
	for q in g:
		var a := absf(_area(q))
		if a > best:
			best = a
			base = q
	var sgn := signf(_area(base))
	var pts := PackedVector2Array()
	var n := base.size()
	for i in n:
		var a := base[i]
		var b := base[(i + 1) % n]
		var inward := -(b - a).normalized().orthogonal() * sgn
		var steps := maxi(1, int(a.distance_to(b) / 22.0))
		for k in steps:
			pts.append(a.lerp(b, float(k) / steps) + (inward * rng.randf_range(0.0, 5.0) if k > 0 else Vector2.ZERO))
	return pts


## Shoelace area (positive = clockwise on screen, y down).
static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	var n := p.size()
	for i in n:
		var a := p[i]
		var b := p[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _circle(c: Vector2, r: float, n: int, rot := 0.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		p.append(c + Vector2.from_angle(rot + TAU * i / n) * r)
	return p


static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func _offset_line(line: PackedVector2Array, d: float) -> Array:
	return Geometry2D.offset_polyline(line, d, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)


static func _grow(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var g := Geometry2D.offset_polygon(p, d, Geometry2D.JOIN_ROUND)
	return g[0] if g.size() > 0 else p


static func _union(parts: Array) -> Array:
	var out: Array = []
	for p in parts:
		var merged := false
		for i in out.size():
			var m := Geometry2D.merge_polygons(out[i], p)
			if m.size() == 1:
				out[i] = m[0]
				merged = true
				break
		if not merged:
			out.append(p)
	return out


# ------------------------------------------------------------ decorations ---

func _scatter() -> void:
	var s := map.size
	var step := 54.0
	for gx in int(s.x / step):
		if _is_cancelled():
			return
		for gy in int(s.y / step):
			var p := Vector2(gx + rng.randf(), gy + rng.randf()) * step
			var roll := rng.randf()
			if roll < 0.36 and _free(p, 10.0):
				_add(flat, "pebble" if roll < 0.025 else "tuft", p)
	for k in int(s.x * s.y / 260000.0):
		var c := Vector2(rng.randf_range(0.0, s.x), rng.randf_range(0.0, s.y))
		if not _free(c, 40.0):
			continue
		var kind := "flower%d" % (rng.randi() % 4)
		for j in rng.randi_range(3, 7):
			var p := c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 44.0)
			if _free(p, 10.0):
				_add(flat, kind, p)
	for pth in paths:  # grass creeping along the path edges
		var line: PackedVector2Array = pth[0]
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var seg := a.distance_to(b)
			var n := (b - a).normalized().orthogonal()
			var d := 0.0
			while d < seg:
				for side in [-1.0, 1.0]:
					var p: Vector2 = a.lerp(b, d / seg) + n * side * (pth[1] + rng.randf_range(6.0, 16.0))
					if rng.randf() < 0.5 and _free(p, 2.0):
						_add(flat, "tuft", p)
				d += rng.randf_range(16.0, 30.0)
	for wi in map.walls.size():  # bushes and boulders hugging the cliff bases, a few on top
		var r: Rect2 = map.walls[wi]
		var x := r.position.x + rng.randf_range(4.0, 30.0)
		while x < r.end.x - 4.0:
			_dress(Vector2(x, r.end.y + rng.randf_range(3.0, 9.0)), 0.5)
			x += rng.randf_range(24.0, 52.0)
		for side in [r.position.x - 5.0, r.end.x + 5.0]:
			var y := r.position.y + rng.randf_range(30.0, 60.0)
			while y < r.end.y:
				_dress(Vector2(side + rng.randf_range(-3.0, 3.0), y), 0.35)
				y += rng.randf_range(30.0, 60.0)
		var cut: float = cliffs[wi].cut
		if cut - r.position.y > 60.0 and r.size.x > 80.0:
			for k in int(r.size.x * (cut - r.position.y) / 45000.0):
				var p := Vector2(rng.randf_range(r.position.x + 24.0, r.end.x - 24.0), rng.randf_range(r.position.y + 34.0, cut - 12.0))
				_add(tall, "rock" if rng.randf() < 0.65 else "bush", p)
	for ci in range(map.walls.size(), cliffs.size()):
		_dress_poly(cliffs[ci], map.polys[ci - map.walls.size()])
	_plant_brush()
	_plant_forest()


## Bushes and boulders along a polygon cliff's foot (bottom and side edges), a few on top, and trees on the
## inside of a big one. `wall` is the map polygon the cliff was made from.
func _dress_poly(cl: Dictionary, wall: PackedVector2Array) -> void:
	var o: PackedVector2Array = cl.outline
	var sgn := signf(_area(o))
	var n := o.size()
	var carry := rng.randf_range(4.0, 30.0)
	for i in n:
		var a := o[i]
		var b := o[(i + 1) % n]
		var seg := a.distance_to(b)
		if seg < 0.5:
			continue
		var out := (b - a).normalized().orthogonal() * sgn
		var d := carry
		while d < seg:
			var foot := a.lerp(b, d / seg)
			if out.y > 0.35:
				_dress(foot + out * rng.randf_range(3.0, 9.0), 0.5)
				d += rng.randf_range(24.0, 52.0)
			else:
				if absf(out.x) > 0.6:
					_dress(foot + out * 5.0 + Vector2(0.0, 6.0), 0.35)
				d += rng.randf_range(30.0, 60.0)
		carry = d - seg
	for top: PackedVector2Array in cl.top:
		var box := GameMap._box(top)
		for k in int(absf(_area(top)) / 45000.0):
			var p := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
			if Geometry2D.is_point_in_polygon(p, top) and Geometry2D.is_point_in_polygon(p + Vector2(0.0, -30.0), top):
				_add(tall, "rock" if rng.randf() < 0.65 else "bush", p)
	# Jungle walls are forested: trees fill the interior, away from the cliff edges. Where the interior is, is
	# taken from the wall's own shape (its front face cut off) and not from the jagged rock outline made of it:
	# that has fifty times the corners, and a big map has tens of thousands of spots to check against them.
	for top: PackedVector2Array in _outer(Geometry2D.intersect_polygons(wall, Transform2D(0.0, Vector2(0.0, -FACE)) * wall)):
		for d in Geometry2D.offset_polygon(top, -75.0):
			var dbox := GameMap._box(d)
			var y := dbox.position.y + rng.randf_range(0.0, 40.0)
			while y < dbox.end.y + 60.0:
				var x := dbox.position.x + rng.randf_range(0.0, 60.0)
				while x < dbox.end.x:
					var p := Vector2(x + rng.randf_range(-18.0, 18.0), y + rng.randf_range(-12.0, 12.0))
					if Geometry2D.is_point_in_polygon(p, d) and rng.randf() < 0.8:
						_add(tall, "tree", p, _tree_tint(rng.randf_range(0.78, 1.0)))
					x += rng.randf_range(52.0, 70.0)
				y += rng.randf_range(40.0, 52.0)


## Dense leafy clumps filling every brush.
func _plant_brush() -> void:
	for b in map.brushes:
		var box := GameMap._box(b)
		var step := 24.0
		var y := box.position.y + step * 0.5
		while y < box.end.y + step:
			var x := box.position.x + rng.randf_range(0.0, step)
			while x < box.end.x + step:
				var p := Vector2(x + rng.randf_range(-6.0, 6.0), y + rng.randf_range(-5.0, 5.0))
				if Geometry2D.is_point_in_polygon(p - Vector2(0.0, 8.0), b):
					var k := rng.randf_range(0.82, 1.12)
					_add(leaves, "leafy", p, Color(k, k * rng.randf_range(0.97, 1.05), k * 0.95))
				x += step
			y += step * 0.8


func _dress(p: Vector2, chance: float) -> void:
	if rng.randf() < chance and _free(p, 14.0, false):
		_add(tall, "bush" if rng.randf() < 0.6 else "rock", p)


## Rows of trees just outside the playable area, fading into the dark.
func _plant_forest() -> void:
	var s := map.size
	for row in 5:
		var d := row * 48.0
		var shade := 0.95 - row * 0.13
		var x := -330.0 + rng.randf_range(0.0, 30.0)
		while x < s.x + 330.0:
			_add(tall, "tree", Vector2(x, 14.0 - d + rng.randf_range(-14.0, 8.0)), _tree_tint(shade))
			_add(tall, "tree", Vector2(x + rng.randf_range(-24.0, 24.0), s.y + 52.0 + d + rng.randf_range(-8.0, 14.0)), _tree_tint(shade))
			x += rng.randf_range(40.0, 66.0)
		var y := 30.0 + rng.randf_range(0.0, 30.0)
		while y < s.y + 40.0:
			_add(tall, "tree", Vector2(-18.0 - d + rng.randf_range(-14.0, 8.0), y), _tree_tint(shade))
			_add(tall, "tree", Vector2(s.x + 18.0 + d + rng.randf_range(-8.0, 14.0), y + rng.randf_range(-24.0, 24.0)), _tree_tint(shade))
			y += rng.randf_range(40.0, 66.0)


func _tree_tint(shade: float) -> Color:
	var k := maxf(0.72, shade) * rng.randf_range(0.96, 1.08)
	if map.data.get("visual_theme") == "haunted":
		return Color(k * 0.9, k * 0.95, k * 1.1)
	return Color(k * 0.97, k * 1.08, k * 0.98)


func _free(p: Vector2, m: float, walls := true) -> bool:
	if p.x < m or p.y < m or p.x > map.size.x - m or p.y > map.size.y - m:
		return false
	if walls:
		for r in map.walls:
			if r.grow(m).has_point(p):
				return false
		if not map.polys.is_empty() and _near_wall(p, m):
			return false
	if map.brush_at(p) > 0:
		return false
	for wp in water:
		if Geometry2D.is_point_in_polygon(p, wp):
			return false
	for fl in floors:
		if fl[1] == "pit" and Geometry2D.is_point_in_polygon(p, fl[0]):
			return false
	for t in 2:
		if p.distance_to(map.spawns[t]) < map.fountain_radius + m or p.distance_to(map.shops[t]) < 110.0 + m:
			return false
	for st in map.structures:
		if p.distance_to(st.pos) < (120.0 if st.kind == "nexus" else 60.0) + m:
			return false
	for d in map.dummies:
		if p.distance_to(d) < 44.0 + m:
			return false
	if _path_boxes.size() != paths.size():
		_path_boxes = paths.map(func(pth): return GameMap._box(pth[0]).grow(pth[1]))
	for k in paths.size():
		if not _path_boxes[k].grow(m).has_point(p):
			continue    # nowhere near this path
		var pth: Array = paths[k]
		var line: PackedVector2Array = pth[0]
		for i in line.size() - 1:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])) < pth[1] + m:
				return false
	return true


## Whether a polygon wall is within `m` of `p` (sampled on the map's sight grid).
func _near_wall(p: Vector2, m: float) -> bool:
	for k in 9:
		var q := p if k == 8 else p + Vector2.from_angle(TAU * k / 8.0) * m
		var x := int(q.x / GameMap.SIGHT_CELL)
		var y := int(q.y / GameMap.SIGHT_CELL)
		if x >= 0 and y >= 0 and x < map.sight_cols and y < map.sight_rows and map.sight[y * map.sight_cols + x] == GameMap.SIGHT_WALL:
			return true
	return false


## Sprites are anchored at their bottom centre ("foot"), snapped to the texel grid.
func _add(store: Array, kind: String, foot: Vector2, mod := Color.WHITE) -> void:
	var opts: Array = tex.spr[kind]
	var src: Rect2 = opts[rng.randi() % opts.size()]
	var sz := src.size * PX
	var dest := Rect2((foot - Vector2(sz.x * 0.5, sz.y)).snapped(Vector2(PX, PX)), sz)
	if rng.randf() < 0.5:
		dest.size.x = -dest.size.x  # negative width = horizontal flip
	store.append([dest, src, mod])


# --------------------------------------------------------------- drawing ---

func _tiled(c: CanvasItem, poly: PackedVector2Array, t: Texture2D, col := Color.WHITE) -> void:
	var k := 1.0 / (t.get_width() * PX)
	c.draw_colored_polygon(poly, col, Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO) * poly, t)


## Live (unbaked) dark ground beyond the baked margin, for zoomed-out views.
func _draw_far(c: CanvasItem) -> void:
	var s := map.size
	if bool(map.data.get("bounded_layout", false)):
		c.draw_rect(Rect2(-4096, -4096, s.x + 8192, s.y + 8192), map.ground.darkened(0.65))
		return
	_tiled(c, _rect_poly(Rect2(-4096, -4096, s.x + 8192, s.y + 8192)), tex.grass, Color(0.225, 0.252, 0.27))


func _draw_boundary(c: CanvasItem) -> void:
	if not bool(map.data.get("bounded_layout", false)):
		return
	var bounds := Rect2(Vector2.ZERO, map.size)
	var pad := PAD + 64.0
	var color := map.ground.darkened(0.65)
	for rect in [Rect2(-pad, -pad, map.size.x + pad * 2, pad), Rect2(-pad, map.size.y, map.size.x + pad * 2, pad),
			Rect2(-pad, 0, pad, map.size.y), Rect2(map.size.x, 0, pad, map.size.y)]:
		c.draw_rect(rect, color)
	var borders: Array[PackedVector2Array] = []
	for spec in map.data.get("walls", []):
		if spec is Dictionary and bool(spec.get("boundary", false)):
			borders.append_array(map._polys(spec.get("poly"), map.mirror_mode != ""))
	for poly in borders:
		c.draw_colored_polygon(poly, color)
	for poly in borders:
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var middle := (a + b) * 0.5
			var normal := (b - a).normalized().orthogonal() * 2.0
			var open_a := bounds.has_point(middle + normal) and not borders.any(
				func(p): return Geometry2D.is_point_in_polygon(middle + normal, p))
			var open_b := bounds.has_point(middle - normal) and not borders.any(
				func(p): return Geometry2D.is_point_in_polygon(middle - normal, p))
			if open_a != open_b:
				c.draw_line(a, b, map.wall_color.lerp(map.lane_color, 0.55), 40.0, true)


func _draw_ground(c: CanvasItem) -> void:
	var s := map.size
	_tiled(c, _rect_poly(Rect2(-PAD - 64.0, -PAD - 64.0, s.x + PAD * 2.0 + 128.0, s.y + PAD * 2.0 + 128.0)), tex.grass, Color(0.5, 0.56, 0.6))
	_tiled(c, _rect_poly(Rect2(Vector2.ZERO, s)), tex.grass)


func _draw_soft(c: CanvasItem) -> void:
	var s := map.size
	c.draw_texture_rect(macro, Rect2(Vector2.ZERO, s), false)
	var corners := [Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]
	var out := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var clear := Color(0, 0, 0, 0)
	var rim := Color(0, 0, 0, 0.3)
	var far := Color(0, 0, 0, 0.55)
	var o := 300.0
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var inward: Vector2 = (b - a).normalized().orthogonal() * 60.0
		c.draw_polygon(PackedVector2Array([a, b, b + inward, a + inward]), PackedColorArray([rim, rim, clear, clear]))
		c.draw_polygon(PackedVector2Array([a, b, b + out[(k + 1) % 4] * o, a + out[k] * o]), PackedColorArray([clear, clear, far, far]))
	var big := PAD + 256.0
	c.draw_rect(Rect2(-big, -big, s.x + 2.0 * big, big - o), far)
	c.draw_rect(Rect2(-big, s.y + o, s.x + 2.0 * big, big - o), far)
	c.draw_rect(Rect2(-big, -o, big - o, s.y + 2.0 * o), far)
	c.draw_rect(Rect2(s.x + o, -o, big - o, s.y + 2.0 * o), far)


func _draw_paths(c: CanvasItem) -> void:
	for b in bands:
		for p in b[0]:
			_tiled(c, p, tex[b[1]], b[2])
	_draw_water(c)
	_draw_floors(c)
	var edge := Color(0.17, 0.16, 0.17)
	var curb := Color(0.62, 0.6, 0.56)
	for pl in plazas:
		var tc: Color = Game.TEAM_COLORS[pl[0]]
		c.draw_colored_polygon(pl[1], edge)
		_tiled(c, pl[2], tex.stone, Color(0.95, 0.95, 0.95).lerp(tc, 0.16))
		var loop: PackedVector2Array = pl[2].duplicate()
		loop.append(loop[0])
		c.draw_polyline(loop, curb, 2.0)
	for st in map.structures:
		var tc: Color = Game.TEAM_COLORS[st.team]
		if st.kind == "nexus":
			c.draw_arc(st.pos, 96.0, 0.0, TAU, 64, Color(tc, 0.5), 4.0)
			for i in 6:
				var q: Vector2 = st.pos + Vector2.from_angle(TAU * i / 6.0) * 96.0
				c.draw_colored_polygon(_circle(q, 8.0, 4), Color(tc.lightened(0.35), 0.8))
		else:
			c.draw_colored_polygon(_circle(st.pos, 57.0, 8, PI / 8.0), edge)
			_tiled(c, _circle(st.pos, 53.0, 8, PI / 8.0), tex.stone, Color(0.92, 0.92, 0.92).lerp(tc, 0.12))
	for t in 2:
		var tc: Color = Game.TEAM_COLORS[t]
		var sp: Vector2 = map.spawns[t]
		var rad := map.fountain_radius
		c.draw_circle(sp, rad, Color(tc, 0.07))
		c.draw_arc(sp, rad, 0.0, TAU, 128, Color(tc.darkened(0.35), 0.75), 6.0)
		c.draw_arc(sp, rad - 14.0, 0.0, TAU, 128, Color(tc, 0.3), 2.0)
		c.draw_colored_polygon(_circle(sp, 54.0, 8, PI / 8.0), edge)
		_tiled(c, _circle(sp, 50.0, 8, PI / 8.0), tex.stone, Color(1.1, 1.1, 1.1))
		c.draw_colored_polygon(_circle(sp, 38.0, 8, PI / 8.0), edge)
		c.draw_colored_polygon(_circle(sp, 35.0, 8, PI / 8.0), tc.darkened(0.55))
		if map.shops[t].distance_to(sp) > 60.0:
			_draw_shop(c, map.shops[t], tc)


## River: muddy bank, water, a lighter foam line along the shore.
func _draw_water(c: CanvasItem) -> void:
	var bank := map.lane_color.darkened(0.25)
	for wp: PackedVector2Array in water:
		c.draw_colored_polygon(_grow(wp, 14.0), bank)
	for wp: PackedVector2Array in water:
		_tiled(c, wp, tex.water)
		var loop := _grow(wp, -6.0).duplicate()
		loop.append(loop[0])
		c.draw_polyline(loop, Color(0.75, 0.88, 0.95, 0.35), 3.0)


## Trampled camp spots and the stone floors of the Dragon/Baron pits.
func _draw_floors(c: CanvasItem) -> void:
	for fl in floors:
		if fl[1] == "pit":
			c.draw_colored_polygon(_grow(fl[0], 14.0), map.lane_color.darkened(0.45))
			_tiled(c, fl[0], tex.dirt, Color(0.8, 0.74, 0.68))
			_tiled(c, _grow(fl[0], -180.0), tex.stone, Color(0.68, 0.66, 0.64))
			var ctr := GameMap._box(fl[0]).get_center()
			c.draw_arc(ctr, 380.0, 0.0, TAU, 64, Color(0.95, 0.78, 0.45, 0.22), 6.0)
			c.draw_arc(ctr, 240.0, 0.0, TAU, 48, Color(0.95, 0.78, 0.45, 0.16), 4.0)
		else:
			_tiled(c, fl[0], tex.grass, Color(1.12, 1.06, 0.8))
			_tiled(c, _grow(fl[0], -90.0), tex.dirt, Color(0.92, 0.9, 0.86))


## The item shop: a market stall with a team-coloured awning.
func _draw_shop(c: CanvasItem, at: Vector2, tc: Color) -> void:
	var wood := Color(0.42, 0.29, 0.18)
	var edge := Color(0.12, 0.09, 0.07)
	c.draw_rect(Rect2(at + Vector2(-84, -10), Vector2(168, 60)), edge)
	c.draw_rect(Rect2(at + Vector2(-80, -8), Vector2(160, 54)), wood)
	for i in 4:
		c.draw_rect(Rect2(at + Vector2(-76 + i * 40, -4), Vector2(34, 22)), Color(0.55, 0.4, 0.25))
	c.draw_rect(Rect2(at + Vector2(-90, -70), Vector2(180, 8)), edge)
	for i in 6:
		var col := tc if i % 2 == 0 else Color(0.92, 0.9, 0.84)
		c.draw_colored_polygon(PackedVector2Array([at + Vector2(-90 + i * 30, -64), at + Vector2(-60 + i * 30, -64),
			at + Vector2(-60 + i * 30, -24), at + Vector2(-90 + i * 30, -30)]), col)
	c.draw_rect(Rect2(at + Vector2(-86, -64), Vector2(6, 112)), edge)
	c.draw_rect(Rect2(at + Vector2(80, -64), Vector2(6, 112)), edge)
	c.draw_circle(at + Vector2(-40, 30), 9.0, Color(0.95, 0.8, 0.3))
	c.draw_circle(at + Vector2(-22, 33), 7.0, Color(0.95, 0.85, 0.4))
	c.draw_colored_polygon(_circle(at + Vector2(30, 28), 10.0, 6), Color(0.45, 0.75, 0.95))
	c.draw_rect(Rect2(at + Vector2(-26, -108), Vector2(52, 30)), edge)
	c.draw_rect(Rect2(at + Vector2(-23, -105), Vector2(46, 24)), Color(0.86, 0.74, 0.42))
	c.draw_circle(at + Vector2(0, -93), 7.0, Color(0.95, 0.8, 0.25))


## Brush: a dark, lush patch with dense leafy clumps on top.
func _draw_brush(c: CanvasItem) -> void:
	for b in map.brushes:
		c.draw_colored_polygon(_grow(b, 10.0), Color(0.08, 0.14, 0.08, 0.55))
		_tiled(c, b, tex.grass, Color(0.62, 0.78, 0.55))
	_draw_sprites(c, leaves)


func _draw_cliffs(c: CanvasItem) -> void:
	var tile := _tile(c)
	var here: Array = cliffs.filter(func(w): return _cliff_in(w, tile))
	for w in here:
		if w.has("rect"):
			var r: Rect2 = w.rect.grow(-3.0)
			c.draw_rect(Rect2(r.position + Vector2(8, 10), r.size), Color(0, 0, 0, 0.2))
			c.draw_rect(Rect2(r.position + Vector2(16, 20), r.size), Color(0, 0, 0, 0.13))
		else:
			c.draw_colored_polygon(Transform2D(0.0, Vector2(8, 10)) * w.outline, Color(0, 0, 0, 0.2))
			c.draw_colored_polygon(Transform2D(0.0, Vector2(16, 20)) * w.outline, Color(0, 0, 0, 0.13))
	var top_col := map.wall_color.lightened(0.14)
	var edge := _tone(map.wall_color, -0.7)
	var rim := _tone(top_col, 0.22)
	var lip := _tone(top_col, 0.42)
	for w in here:
		c.draw_colored_polygon(w.outline, edge)
		if w.has("faces"):
			for f in w.faces:
				var uv := PackedVector2Array()
				for i in f[0].size():
					uv.append(Vector2(f[0][i].x / (64.0 * PX), f[1][i]))
				c.draw_colored_polygon(f[0], Color.WHITE, uv, tex.face)
		else:
			var h: float = w.bottom - w.cut
			for p in w.face:
				var uv := PackedVector2Array()
				for v in p:
					uv.append(Vector2(v.x / (64.0 * PX), clampf((v.y - w.cut) / h, 0.0, 1.0)))
				c.draw_colored_polygon(p, Color.WHITE, uv, tex.face)
		for p in w.top:
			_tiled(c, p, tex.rock)
			var loop: PackedVector2Array = p.duplicate()
			loop.append(loop[0])
			c.draw_polyline(loop, rim, 2.0)
		for l in w.get("lip", []):
			c.draw_polyline(l, lip, 2.0)


## Soft light/dark patches over the cliff tops (breaks up the texture tiling).
func _draw_cliff_shade(c: CanvasItem) -> void:
	var k := macro.get_size() / map.size
	var tile := _tile(c)
	for w in cliffs:
		if not _cliff_in(w, tile):
			continue
		if not w.has("rect"):
			for p: PackedVector2Array in w.top:
				var uv := PackedVector2Array()
				for v in p:
					uv.append(v / map.size)
				c.draw_colored_polygon(p, Color(1, 1, 1, 1.6), uv, macro)
			continue
		var r: Rect2 = w.rect
		var top := Rect2(r.position, Vector2(r.size.x, w.cut - r.position.y))
		c.draw_texture_rect_region(macro, top, Rect2(top.position * k, top.size * k), Color(1, 1, 1, 1.6))


func _draw_sprites(c: CanvasItem, list: Array) -> void:
	var atlas: Texture2D = tex.atlas
	for s in list:
		c.draw_texture_rect_region(atlas, s[0], s[1], s[2])


# -------------------------------------------------------------- textures ---

## Pixel-art style shading: light tones drift warm/yellow, dark tones cool/blue.
static func _tone(c: Color, k: float) -> Color:
	return c.lerp(Color(1.0, 0.96, 0.74), k) if k >= 0.0 else c.lerp(Color(0.03, 0.06, 0.14), -k)


static func _at(s: int, x: int, y: int) -> int:
	return posmod(y, s) * s + posmod(x, s)


static func _dither(x: int, y: int) -> float:
	return (BAYER[(y & 3) * 4 + (x & 3)] - 7.5) / 16.0


func _make_textures() -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = 7331
	var d := {
		"grass": _grass_tex(r, map.ground),
		"dirt": _dirt_tex(r, map.lane_color),
		"paving": _paving_tex(r, map.lane_color.lerp(Color("69776c"), 0.48)),
		"rock": _rock_tex(r, map.wall_color.lightened(0.045 if map.data.get("visual_theme") == "haunted" else 0.14)),
		"face": _face_tex(r, map.wall_color),
		"stone": _stone_tex(r, map.wall_color.lerp(map.lane_color, 0.55) if map.data.get("visual_theme") == "haunted" else Color(0.5, 0.49, 0.47)),
		"water": _water_tex(r, Content.parse_color(map.data.get("river_color"), Color("2c6680"))),
	}
	d.merge(_atlas(r))
	return d


## Calm water: soft depth noise with short horizontal glints.
func _water_tex(r: RandomNumberGenerator, c: Color) -> ImageTexture:
	var s := 128
	var a := _noise(r, s, s, 4, 4)
	var b := _noise(r, s, s, 12, 6)
	var image := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var i := y * s + x
			var v: float = (a[i] * 0.85 + b[i] * 0.15) / 255.0
			image.set_pixel(x, y, c.darkened(0.055).lerp(c.lightened(0.02), v))
	for k in 12:
		var x := r.randi() % s
		var y := r.randi() % s
		for j in r.randi_range(2, 5):
			image.set_pixel(posmod(x + j, s), y, c.lightened(0.08))
	return ImageTexture.create_from_image(image)


## Seamless value noise: random cells blown up by a cubic resize of a 3x3
## repeat, keeping only the middle copy (C++ does the heavy lifting).
func _noise(r: RandomNumberGenerator, w: int, h: int, cx: int, cy: int) -> PackedByteArray:
	var src := PackedByteArray()
	src.resize(cx * cy)
	for i in src.size():
		src[i] = r.randi() & 255
	var cell := Image.create_from_data(cx, cy, false, Image.FORMAT_L8, src)
	var big := Image.create_empty(cx * 3, cy * 3, false, Image.FORMAT_L8)
	for i in 3:
		for j in 3:
			big.blit_rect(cell, Rect2i(0, 0, cx, cy), Vector2i(i * cx, j * cy))
	big.resize(w * 3, h * 3, Image.INTERPOLATE_CUBIC)
	return big.get_region(Rect2i(w, h, w, h)).get_data()


## Palette-index buffer -> texture.
func _image(idx: PackedByteArray, w: int, h: int, pal: Array) -> ImageTexture:
	var lut := PackedInt32Array()
	for c: Color in pal:
		var v := c.r8 | (c.g8 << 8) | (c.b8 << 16) | (c.a8 << 24)
		lut.append(v - 0x100000000 if v >= 0x80000000 else v)
	var px := PackedInt32Array()
	px.resize(idx.size())
	for i in idx.size():
		px[i] = lut[idx[i]]
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, px.to_byte_array()))


func _grass_tex(r: RandomNumberGenerator, g: Color) -> ImageTexture:
	var s := 128
	var a := _noise(r, s, s, 4, 4)
	var b := _noise(r, s, s, 16, 16)
	var idx := PackedByteArray()
	idx.resize(s * s)
	for y in s:
		for x in s:
			var i := y * s + x
			var v: float = (a[i] * 0.8 + b[i] * 0.2) / 255.0 + _dither(x, y) * 0.035
			idx[i] = 1 if v < 0.4 else (2 if v < 0.6 else 3)
	for k in 150:  # blades: bright tip, lit stem, dark root
		var x := r.randi() % s
		var y := r.randi() % s
		idx[_at(s, x, y)] = 4 if r.randf() < 0.45 else 3
		idx[_at(s, x, y + 1)] = 3
		idx[_at(s, x, y + 2)] = 1
	for k in 60:
		idx[_at(s, r.randi() % s, r.randi() % s)] = 0
	return _image(idx, s, s, [_tone(g, -0.16), _tone(g, -0.055), g, _tone(g, 0.045), _tone(g, 0.1)])


func _dirt_tex(r: RandomNumberGenerator, c: Color) -> ImageTexture:
	var s := 128
	var a := _noise(r, s, s, 6, 6)
	var b := _noise(r, s, s, 32, 32)
	var idx := PackedByteArray()
	idx.resize(s * s)
	for y in s:
		for x in s:
			var i := y * s + x
			var v: float = (a[i] * 0.8 + b[i] * 0.2) / 255.0 + _dither(x, y) * 0.04
			idx[i] = 1 if v < 0.38 else (2 if v < 0.62 else 3)
	for k in 45:  # pebbles casting a small shadow
		var x := r.randi() % s
		var y := r.randi() % s
		for j in r.randi_range(1, 2):
			idx[_at(s, x + j, y)] = 4
			idx[_at(s, x + j, y + 1)] = 0
	for k in 70:
		idx[_at(s, r.randi() % s, r.randi() % s)] = 1 if r.randf() < 0.6 else 0
	return _image(idx, s, s, [_tone(c, -0.2), _tone(c, -0.08), c, _tone(c, 0.065), _tone(c, 0.13)])


## Embossed noise (lit from the top-left) plus short cracks.
func _rock_tex(r: RandomNumberGenerator, c: Color) -> ImageTexture:
	var s := 128
	var a := _noise(r, s, s, 6, 6)
	var b := _noise(r, s, s, 24, 24)
	var hgt := PackedFloat32Array()
	hgt.resize(s * s)
	for i in s * s:
		hgt[i] = a[i] * 0.6 + b[i] * 0.4
	var idx := PackedByteArray()
	idx.resize(s * s)
	for y in s:
		for x in s:
			var i := y * s + x
			var lit := (hgt[_at(s, x - 1, y - 1)] - hgt[_at(s, x + 1, y + 1)]) / 38.0 + _dither(x, y) * 0.7
			var base := 2 + (1 if hgt[i] > 170.0 else (-1 if hgt[i] < 85.0 else 0))
			idx[i] = clampi(base + roundi(lit), 1, 4)
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	for k in 7:
		var p := Vector2i(r.randi() % s, r.randi() % s)
		var dir: Vector2i = dirs[r.randi() % dirs.size()]
		for j in r.randi_range(4, 9):
			idx[_at(s, p.x, p.y)] = 0
			var hi := _at(s, p.x + 1, p.y + 1)
			if idx[hi] != 0:
				idx[hi] = 4
			p += dir
			if r.randf() < 0.4:
				p += Vector2i(r.randi_range(-1, 1), r.randi_range(-1, 1))
	return _image(idx, s, s, [_tone(c, -0.5), _tone(c, -0.2), c, _tone(c, 0.12), _tone(c, 0.26)])


## 64x20 strip for the cliff front faces: streaky rock lit from the left,
## darkening towards the foot, with a bright lip and a few cracks.
func _face_tex(r: RandomNumberGenerator, c: Color) -> ImageTexture:
	var w := 64
	var h := 20
	var a := _noise(r, w, h, 16, 2)
	var b := _noise(r, w, h, 32, 5)
	var idx := PackedByteArray()
	idx.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			var j := y * w + (x + 1) % w
			var n := a[i] * 0.65 + b[i] * 0.35
			var lit := (n - a[j] * 0.65 - b[j] * 0.35) / 22.0
			var v := 2.9 - 2.6 * y / h + (n - 128.0) / 110.0 + lit + _dither(x, y) * 0.6
			idx[i] = clampi(roundi(v), 0, 3)
	for x in w:
		idx[x] = 4 if idx[x] >= 2 else 3
		idx[(h - 1) * w + x] = 0
	for k in 8:
		var x := r.randi() % w
		var y0 := r.randi_range(2, 7)
		for y in range(y0, mini(h - 2, y0 + r.randi_range(3, 8))):
			idx[y * w + x] = 0
	return _image(idx, w, h, [_tone(c, -0.62), _tone(c, -0.42), _tone(c, -0.22), _tone(c, -0.02), _tone(c, 0.25)])


## Flagstones in running bond with bevelled edges.
func _stone_tex(r: RandomNumberGenerator, c: Color) -> ImageTexture:
	var s := 96
	var rh := 24
	var n := _noise(r, s, s, 24, 24)
	var idx := PackedByteArray()
	idx.resize(s * s)
	var lx := PackedInt32Array()
	var wd := PackedInt32Array()
	var tn := PackedInt32Array()
	lx.resize(s)
	wd.resize(s)
	tn.resize(s)
	for y0 in range(0, s, rh):
		var start := r.randi() % s
		var x := 0
		while x < s:
			var w := r.randi_range(24, 44)
			if s - x - w < 18:
				w = s - x
			var t: int = [1, 2, 2, 3][r.randi() % 4]
			for j in w:
				var xx := (start + x + j) % s
				lx[xx] = j
				wd[xx] = w
				tn[xx] = t
			x += w
		for ly in rh:
			for xx in s:
				var i := (y0 + ly) * s + xx
				var t := tn[xx]
				var v := t
				if ly == 0 or lx[xx] == 0:
					v = 0
				elif ly == 1 or lx[xx] == 1:
					v = mini(t + 1, 4)
				elif ly == rh - 1 or lx[xx] == wd[xx] - 1:
					v = maxi(t - 1, 1)
				elif n[i] > 220:
					v = mini(t + 1, 4)
				elif n[i] < 35:
					v = maxi(t - 1, 1)
				idx[i] = v
	return _image(idx, s, s, [_tone(c, -0.22), _tone(c, -0.075), c, _tone(c, 0.045), _tone(c, 0.1)])


func _paving_tex(r: RandomNumberGenerator, color: Color) -> ImageTexture:
	var image := _stone_tex(r, color).get_image()
	var noise := _noise(r, image.get_width(), image.get_height(), 4, 4)
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			pixel.a = smoothstep(85.0, 155.0, float(noise[y * image.get_width() + x])) * 0.8
			image.set_pixel(x, y, pixel)
	return ImageTexture.create_from_image(image)


## Large soft light/dark patches stretched over the whole map (breaks up tiling).
func _macro_tex() -> ImageTexture:
	var w := int(map.size.x / 32.0) + 1
	var h := int(map.size.y / 32.0) + 1
	var n := _noise(rng, w, h, maxi(2, int(map.size.x / 450.0)), maxi(2, int(map.size.y / 450.0)))
	var out := PackedByteArray()
	out.resize(w * h * 4)
	for i in w * h:
		var v := n[i] / 255.0
		var dark := v < 0.5
		out[i * 4] = 8 if dark else 230
		out[i * 4 + 1] = 16 if dark else 240
		out[i * 4 + 2] = 30 if dark else 140
		out[i * 4 + 3] = int(clampf((0.5 - v) * 0.42 if dark else (v - 0.56) * 0.3, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out))


# ---------------------------------------------------------- sprite atlas ---

func _atlas(r: RandomNumberGenerator) -> Dictionary:
	var haunted: bool = map.data.get("visual_theme") == "haunted"
	var img := Image.create_empty(128, 256 if haunted else 128, false, Image.FORMAT_RGBA8)
	var spr := {}
	var cur := [1, 1, 0]
	var g := Content.parse_color(map.data.get("foliage_color"), map.ground)
	var leaf := [_tone(g, -0.44), _tone(g, -0.16), _tone(g, 0.025), _tone(g, 0.17), _tone(g, 0.3)]
	var bush := [_tone(g, -0.62), _tone(g, -0.22), _tone(g, 0.04), _tone(g, 0.2), _tone(g, 0.36)]
	var wc := map.wall_color.lightened(0.06)
	var stone := [_tone(wc, -0.62), _tone(wc, -0.28), wc, _tone(wc, 0.14), _tone(wc, 0.28)]
	var pc := map.wall_color.lerp(map.lane_color, 0.4)
	var pebble := [_tone(pc, -0.45), _tone(pc, -0.15), pc, _tone(pc, 0.15)]
	for sz in [36, 36, 30]:
		_canopy(img, _slot(spr, "tree", cur, sz, sz), sz, sz, leaf, r, r.randi_range(6, 8), 0.5, 0.42)
	if haunted:
		for sz in [32, 36, 30]:
			_dead_tree(img, _slot(spr, "tree", cur, sz, sz), sz, r)
	for i in 2:
		_canopy(img, _slot(spr, "bush", cur, 14, 13), 14, 13, bush, r, 3, 0.4, 0.62)
	var lush := Content.parse_color(map.data.get("brush_color"), g.lerp(Color(0.16, 0.4, 0.18), 0.45))
	var leafy := [_tone(lush, -0.66), _tone(lush, -0.3), _tone(lush, -0.04), _tone(lush, 0.16), _tone(lush, 0.32)]
	for i in 3:
		_canopy(img, _slot(spr, "leafy", cur, 18, 16), 18, 16, leafy, r, 4, 0.45, 0.6)
	for i in 2:
		_blob(img, _slot(spr, "rock", cur, 12, 10), 12, 10, stone, r)
	for i in 3:
		_tuft(img, _slot(spr, "tuft", cur, 7, 5), 7, 5, [_tone(g, -0.25), _tone(g, 0.14), _tone(g, 0.32)], r)
	var petals := [Color(0.86, 0.85, 0.8), Color(0.95, 0.78, 0.3), Color(0.9, 0.52, 0.64), Color(0.58, 0.62, 0.95)]
	if haunted:
		petals = [Color("748296"), Color("62999e"), Color("9780ad"), Color("708797")]
	for i in petals.size():
		_flowers(img, _slot(spr, "flower%d" % i, cur, 8, 8), petals[i], _tone(g, 0.12), r)
	for i in 2:
		_pebble(img, _slot(spr, "pebble", cur, 5 + i, 4), 5 + i, 4, pebble)
	return {"atlas": ImageTexture.create_from_image(img), "spr": spr}


func _dead_tree(img: Image, at: Vector2i, size: int, random: RandomNumberGenerator) -> void:
	var root := Vector2(size * 0.5, size - 3)
	for branch in 7:
		var bend := Vector2(size * (0.42 + random.randf() * 0.16), size * (0.2 + branch * 0.065))
		var tip := Vector2(size * (0.08 if branch % 2 == 0 else 0.92), size * (0.07 + branch * 0.095))
		for segment in [[root, bend], [bend, tip]]:
			var a: Vector2 = segment[0]
			var b: Vector2 = segment[1]
			for step in int(a.distance_to(b)) + 1:
				var p := Vector2i(a.lerp(b, step / maxf(a.distance_to(b), 1.0)))
				for dx in range(-1, 2):
					var pixel := at + p + Vector2i(dx, 0)
					if Rect2i(at, Vector2i(size, size)).has_point(pixel):
						img.set_pixelv(pixel, Color("4d485d") if dx == -1 else Color("1b1c2a"))


class HauntedAir extends Node2D:
	var map_size := Vector2.ZERO
	var clock := 0.0
	var redraw_time := 0.0

	func _process(delta: float) -> void:
		clock += delta
		redraw_time += delta
		if redraw_time >= 0.1:
			redraw_time = 0.0
			queue_redraw()

	func _draw() -> void:
		for band in 6:
			var points := PackedVector2Array()
			for point in 20:
				var x := map_size.x * point / 19.0
				points.append(Vector2(x, map_size.y * (band + 0.5) / 6.0 + 100.0 * sin(x / 850.0 + clock * 0.12 + band)))
			draw_polyline(points, Color(0.35, 0.4, 0.57, 0.025), 95.0, true)
		for i in 32:
			var p := Vector2(fmod(i * 937.0 + sin(clock * 0.2 + i) * 25.0 + map_size.x, map_size.x),
				fmod(i * 631.0 + cos(clock * 0.15 + i) * 20.0 + map_size.y, map_size.y))
			draw_circle(p, 3.0, Color(0.48, 0.7, 0.78, 0.12 + 0.08 * sin(clock + i)))


func _slot(spr: Dictionary, kind: String, cur: Array, w: int, h: int) -> Vector2i:
	if cur[0] + w + 1 > 128:
		cur[0] = 1
		cur[1] += cur[2] + 2
		cur[2] = 0
	var o := Vector2i(cur[0], cur[1])
	cur[0] += w + 2
	cur[2] = maxi(cur[2], h)
	if not spr.has(kind):
		spr[kind] = []
	spr[kind].append(Rect2(o, Vector2(w, h)))
	return o


static func _shadow(img: Image, o: Vector2i, w: int, h: int, sh: int) -> void:
	var c := Vector2((w - 1) * 0.5, h - sh - 1.0)
	for y in range(h - sh * 2 - 1, h):
		for x in w:
			var q := Vector2((x - c.x) / (w * 0.43), (y - c.y) / (sh + 1.0))
			if q.length_squared() <= 1.0:
				img.set_pixel(o.x + x, o.y + y, Color(0, 0, 0, 0.3))


static func _paint(img: Image, o: Vector2i, tone: Dictionary, pal: Array) -> void:
	for p: Vector2i in tone:
		var edge := not (tone.has(p + Vector2i.LEFT) and tone.has(p + Vector2i.RIGHT) and tone.has(p + Vector2i.UP) and tone.has(p + Vector2i.DOWN))
		img.set_pixel(o.x + p.x, o.y + p.y, pal[0] if edge else pal[tone[p]])


## Foliage seen from above: a cluster of shaded leaf balls (back ones first,
## a big one on top) with dark seams, outline and contact shadow.
func _canopy(img: Image, o: Vector2i, w: int, h: int, pal: Array, r: RandomNumberGenerator, n: int, spread: float, size: float) -> void:
	var sh := maxi(3, int(h * 0.14))
	var bh := h - sh
	_shadow(img, o, w, h, sh)
	var c := Vector2(w - 1, bh - 1) * 0.5
	var rv := Vector2(w, bh) * 0.5
	var balls := []
	var ph := r.randf() * TAU
	for k in n:
		var ang := ph + TAU * k / n + r.randf_range(-0.3, 0.3)
		balls.append([c + Vector2.from_angle(ang) * rv * spread * r.randf_range(0.8, 1.0), minf(rv.x, rv.y) * size * r.randf_range(0.85, 1.1)])
	balls.sort_custom(func(a, b): return a[0].y < b[0].y)
	balls.append([c + Vector2(-0.1, -0.15) * rv, minf(rv.x, rv.y) * size * 1.15])
	var tone := {}
	for bl in balls:
		var bc: Vector2 = bl[0]
		var br: float = bl[1]
		for y in range(maxi(0, floori(bc.y - br)), mini(bh, ceili(bc.y + br) + 1)):
			for x in range(maxi(0, floori(bc.x - br)), mini(w, ceili(bc.x + br) + 1)):
				var dq := (Vector2(x, y) - bc) / br
				var d2 := dq.length_squared()
				if d2 > 1.0:
					continue
				var key := Vector2i(x, y)
				var l := -(dq.x * 0.6 + dq.y * 0.8) + r.randf_range(-0.15, 0.15)
				var t := 1 if l < -0.45 else (2 if l < 0.1 else (3 if l < 0.55 else 4))
				tone[key] = 1 if d2 > 0.78 and tone.has(key) else t
	_paint(img, o, tone, pal)


## Lumpy boulder lit from the top-left.
func _blob(img: Image, o: Vector2i, w: int, h: int, pal: Array, r: RandomNumberGenerator) -> void:
	var sh := 2
	var bh := h - sh
	_shadow(img, o, w, h, sh)
	var c := Vector2(w - 1, bh - 1) * 0.5
	var rv := Vector2(w, bh) * 0.5
	var ph := r.randf() * TAU
	var tone := {}
	for y in bh:
		for x in w:
			var q := Vector2((x - c.x) / rv.x, (y - c.y) / rv.y)
			if q.length() <= 1.0 - 0.1 * (0.5 + 0.5 * sin(q.angle() * 5.0 + ph)):
				var l := -(q.x * 0.55 + q.y * 0.8) + r.randf_range(-0.15, 0.15)
				tone[Vector2i(x, y)] = 1 if l < -0.3 else (2 if l < 0.25 else (3 if l < 0.65 else 4))
	_paint(img, o, tone, pal)


func _tuft(img: Image, o: Vector2i, w: int, h: int, pal: Array, r: RandomNumberGenerator) -> void:
	var x := r.randi_range(0, 1)
	while x < w:
		var bh := r.randi_range(2, h)
		var lean := r.randi_range(-1, 1)
		for j in bh:
			var px := clampi(x + (lean if j >= 2 else 0), 0, w - 1)
			img.set_pixel(o.x + px, o.y + h - 1 - j, pal[2] if j == bh - 1 else (pal[1] if j > 0 else pal[0]))
		x += r.randi_range(1, 2)


## A small patch of round 2x2 blossoms with leaves.
func _flowers(img: Image, o: Vector2i, petal: Color, leaf: Color, r: RandomNumberGenerator) -> void:
	for p: Vector2i in [Vector2i(0, 1), Vector2i(3, 0), Vector2i(6, 2), Vector2i(2, 4), Vector2i(5, 5)]:
		if r.randf() < 0.3:
			continue
		var q := o + p
		img.set_pixel(q.x, q.y + 2, leaf)
		img.set_pixel(q.x + 1, q.y + 2, leaf.darkened(0.3))
		img.set_pixel(q.x, q.y, petal.lightened(0.3))
		img.set_pixel(q.x + 1, q.y, petal)
		img.set_pixel(q.x, q.y + 1, petal)
		img.set_pixel(q.x + 1, q.y + 1, petal.darkened(0.3))


func _pebble(img: Image, o: Vector2i, w: int, h: int, pal: Array) -> void:
	for y in h:
		for x in w:
			var q := Vector2((x - (w - 1) * 0.5) / (w * 0.5), (y - (h - 1) * 0.5) / (h * 0.5))
			if q.length() <= 1.0:
				img.set_pixel(o.x + x, o.y + y, pal[3] if q.y < -0.2 else (pal[2] if q.y < 0.4 else pal[1]))


# ------------------------------------------------------------ node types ---

class ArtLayer extends Node2D:
	var fn: Callable

	func _draw() -> void:
		fn.call(self)


## Rotating rune dashes on the healing boundary plus a pulsing core glow,
## animated via rotation/modulate only, so the drawing stays cached.
class FountainSpin extends Node2D:
	var color := Color.WHITE
	var radius := 250.0
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		rotation = t * 0.15
		modulate.a = 0.75 + 0.25 * sin(t * 2.4)

	func _draw() -> void:
		var light := color.lightened(0.45)
		draw_circle(Vector2.ZERO, 64.0, Color(color, 0.07))
		draw_circle(Vector2.ZERO, 46.0, Color(color, 0.12))
		draw_circle(Vector2.ZERO, 30.0, Color(light, 0.3))
		draw_circle(Vector2.ZERO, 15.0, Color(light.lightened(0.5), 0.6))
		var dash := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			dash.append(Vector2.from_angle(a) * (radius - 7.0))
			dash.append(Vector2.from_angle(a + 0.1) * (radius - 7.0))
		draw_multiline(dash, Color(light, 0.6), 4.0)


## Sparks rising from the fountain: the only per-frame redraw (a few rects).
class FountainSparks extends Node2D:
	var color := Color.WHITE
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		var o := get_global_transform_with_canvas().origin
		var vs := get_viewport_rect().size
		if o.x > -100.0 and o.y > -100.0 and o.x < vs.x + 100.0 and o.y < vs.y + 100.0:
			queue_redraw()

	func _draw() -> void:
		var light := color.lightened(0.6)
		for i in 10:
			var ph := fmod(t * 0.4 + i * 0.37, 1.0)
			var p := Vector2.from_angle(i * 2.4) * (10.0 + 24.0 * fmod(i * 0.618, 1.0)) + Vector2(0, -80.0 * ph)
			draw_rect(Rect2((p - Vector2(2, 2)).round(), Vector2(4, 4)), Color(light, sin(ph * PI) * 0.8))
