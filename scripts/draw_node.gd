class_name DrawNode
extends Node2D
## Node2D that delegates drawing to a callback (overlays, indicators).

var draw_func: Callable


func _draw() -> void:
	if not draw_func.is_valid():
		return
	if not Perf.on:
		draw_func.call(self)
		return
	var t0 := Time.get_ticks_usec()
	draw_func.call(self)
	Perf.draw(&"overlays draw", t0)
