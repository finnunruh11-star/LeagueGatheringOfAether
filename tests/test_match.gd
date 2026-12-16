class_name TestMatch
extends RefCounted


static func ready(node: Node) -> World:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if Game.world is World and Game.world.started:
			return Game.world
		await node.get_tree().physics_frame
	push_error("[test] Match did not finish loading within 30 seconds.")
	node.get_tree().quit(1)
	return null
