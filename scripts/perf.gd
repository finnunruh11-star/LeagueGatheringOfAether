class_name Perf
extends RefCounted
## Opt-in timing for finding slow spots (--perf, or --perf=<seconds between reports>). Off, it costs one
## `Perf.on` check where it is used.
##   [load] lines: how long each step of loading content, joining a host and starting a match took.
##   [tick] lines: what the simulation ("sim", per physics tick) and the visuals ("draw", per drawn frame) cost
##   per system - the average, each system's own worst, what the single slowest tick was spent on, and the
##   average over just the ticks that went over budget ("when over").
##   [slow] lines: single calls that took longer than --perf_slow=<ms> (default 5): which unit, bot or path.
## Names starting with ">" are a part of another entry (">path" runs inside "units.*"), so they aren't
## counted again in the totals. "(other)" is script time in nodes that don't report themselves.

const BUDGET_MS := 1000.0 / 60.0

static var on := false
static var every := 30.0             # seconds of simulation between [tick] reports
static var slow_usec := 5000         # single calls longer than this are reported as [slow] lines
static var decode_usec := 0          # image decoding since the last take_decode()
static var decode_count := 0
static var decode_pixels := 0
static var _sim := _group()
static var _draw := _group()


static func _group() -> Dictionary:
	return {"cur": {}, "sum": {}, "peak": {}, "n": 0, "total": 0, "worst": 0, "worst_parts": {}, "over": 0, "over_sum": {}, "t0": 0}


## Runs after every other node each tick and frame, to see how long all of them took together.
class Tail extends Node:
	var _frame_notes: Array = []   # [text, frames left]: printed once that many frames were drawn

	func _init() -> void:
		name = "PerfTail"
		process_physics_priority = 1000000
		process_priority = 1000000

	func _ready() -> void:
		get_tree().physics_frame.connect(_tick_begins)
		get_tree().process_frame.connect(_frame_begins)

	func _tick_begins() -> void:
		Perf._sim.t0 = Time.get_ticks_usec()

	## Drawing (_draw callbacks) happens after the frame's _process calls, so a frame is closed when the next begins.
	func _frame_begins() -> void:
		Perf._fold(Perf._draw)
		Perf._draw.t0 = Time.get_ticks_usec()

	func _physics_process(_delta: float) -> void:
		Perf._span(Perf._sim)
		Perf._fold(Perf._sim)
		if int(Perf._sim.n) >= int(Perf.every * 60.0):
			Perf.report()

	func _process(_delta: float) -> void:
		Perf._span(Perf._draw)
		for n in _frame_notes:
			n[1] -= 1
			if n[1] < 0:
				Perf.note(n[0])
		_frame_notes = _frame_notes.filter(func(n): return n[1] >= 0)


static var _tail: Tail = null


static func setup(tree: SceneTree, cmdline: Dictionary) -> void:
	if not cmdline.has("perf") or on:
		return
	on = true
	if str(cmdline.perf).is_valid_float():
		every = maxf(float(cmdline.perf), 1.0)
	if str(cmdline.get("perf_slow", "")).is_valid_float():
		slow_usec = int(maxf(float(cmdline.perf_slow), 0.1) * 1000.0)
	_tail = Tail.new()
	tree.root.add_child.call_deferred(_tail)


## Prints `text` as a note() once the frame that is being prepared now has been drawn.
static func note_after_frame(text: String) -> void:
	if _tail != null:
		_tail._frame_notes.append([text, 1])


## Adds the time since `since` (Time.get_ticks_usec()) to `name` for this simulation tick. Returns now.
static func sim(name: StringName, since: int) -> int:
	var now := Time.get_ticks_usec()
	var cur: Dictionary = _sim.cur
	cur[name] = int(cur.get(name, 0)) + now - since
	return now


## Like sim(), for work done once per drawn frame.
static func draw(name: StringName, since: int) -> int:
	var now := Time.get_ticks_usec()
	var cur: Dictionary = _draw.cur
	cur[name] = int(cur.get(name, 0)) + now - since
	return now


## Prints a [slow] line for one call that took `usec` (callers check it against slow_usec first).
static func slow(what: String, usec: int, detail := "") -> void:
	print("[slow] %s: %.1f ms%s" % [what, usec / 1000.0, "" if detail == "" else "  (" + detail + ")"])


## Prints a [load] line for a step that started at `since`. Returns now.
static func step(what: String, since: int, note := "") -> int:
	var now := Time.get_ticks_usec()
	print("[load] %s: %.0f ms%s" % [what, (now - since) / 1000.0, "" if note == "" else "  (" + note + ")"])
	return now


static func note(text: String) -> void:
	print("[load] %s  (%.2f s after engine start; %s)" % [text, Time.get_ticks_msec() / 1000.0, memory()])


## "memory N MB, textures M MB": what the scripts and data hold, and what the textures take on the graphics card.
static func memory() -> String:
	return "memory %.0f MB, textures %.0f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0]


## "decoded N images, M megapixels in T ms" for the images decoded since the last call.
static func take_decode() -> String:
	var s := "decoded %d images, %.0f megapixels in %.0f ms" % [decode_count, decode_pixels / 1000000.0, decode_usec / 1000.0]
	decode_usec = 0
	decode_count = 0
	decode_pixels = 0
	return s


static func _top(cur: Dictionary) -> int:
	var total := 0
	for k in cur:
		if not String(k).begins_with(">"):
			total += int(cur[k])
	return total


## Everything the nodes did since the tick or frame began that no entry accounts for becomes "(other)".
static func _span(g: Dictionary) -> void:
	var cur: Dictionary = g.cur
	if cur.is_empty() or int(g.t0) == 0:
		return
	cur[&"(other)"] = maxi(Time.get_ticks_usec() - int(g.t0) - _top(cur), 0)


static func _fold(g: Dictionary) -> void:
	var cur: Dictionary = g.cur
	if cur.is_empty():
		return
	var sum: Dictionary = g.sum
	var peak: Dictionary = g.peak
	for k in cur:
		var v: int = cur[k]
		sum[k] = int(sum.get(k, 0)) + v
		if v > int(peak.get(k, 0)):
			peak[k] = v
	var total := _top(cur)
	g.n += 1
	g.total += total
	if total > BUDGET_MS * 1000.0:
		g.over += 1
		var over_sum: Dictionary = g.over_sum
		for k in cur:
			over_sum[k] = int(over_sum.get(k, 0)) + int(cur[k])
	if total > int(g.worst):
		g.worst = total
		g.worst_parts = cur.duplicate()
	cur.clear()


## Prints the [tick] tables and starts counting afresh.
static func report() -> void:
	if not on:
		return
	_print_group("sim ", "ticks", _sim)
	_print_group("draw", "frames", _draw)


static func match_started() -> void:
	if not on:
		return
	print("[load] preparation timing follows (includes loading)")
	report()
	_sim.cur.clear()
	_draw.cur.clear()
	var now := Time.get_ticks_usec()
	_sim.t0 = now
	_draw.t0 = now
	note("match: gameplay timing begins (loading excluded)")


static func _print_group(label: String, unit: String, g: Dictionary) -> void:
	var n: int = g.n
	if n > 0:
		print("[tick] %s %s=%d  avg=%.2f ms  worst=%.2f ms  over %.1f ms: %d" % [label, unit, n, g.total / 1000.0 / n,
			g.worst / 1000.0, BUDGET_MS, g.over])
		var names: Array = g.sum.keys()
		names.sort_custom(func(a, b): return int(g.sum[a]) > int(g.sum[b]))
		var over: int = g.over
		for k in names:
			print("[tick]   %-18s avg=%7.3f  own worst=%7.2f  in slowest=%7.2f%s" % [k, int(g.sum[k]) / 1000.0 / n,
				int(g.peak.get(k, 0)) / 1000.0, int(g.worst_parts.get(k, 0)) / 1000.0,
				"" if over == 0 else "  when over=%7.2f" % (int(g.over_sum.get(k, 0)) / 1000.0 / over)])
	g.sum = {}
	g.peak = {}
	g.worst_parts = {}
	g.over_sum = {}
	g.n = 0
	g.total = 0
	g.worst = 0
	g.over = 0
