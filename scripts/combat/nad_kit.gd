class_name NadKit
extends RefCounted
## Character kit (see Kits) for Nad (characters/nad). It adds one effect type any character can use:
##   {"type": "wall", "length": 500, "thickness": 50, "duration": 4, "color": "#9fd8ff", "at": "pos"}
##       raises a SpectralWall centered on the target spot ("at": "pos" / "target" / "self"), turned to face
##       the caster. Nobody walks through it (paths go around it and knockbacks slam into it, setting off
##       their "on_wall" effects), but projectiles, attacks, abilities and sight pass through.
## Her passive (more gold, weaker item stats) uses the engine rules "gold_gain" and "item_stats" (Champion),
## and her R the "champion" targeting (any champion: an ally, herself or an enemy), so she needs no hooks.


static func register() -> void:
	Kits.add_effect("wall", func(e: Dictionary, ctx: Dictionary) -> void: SpectralWall.effect_run(e, ctx))
	Kits.add_entity("wall", SpectralWall)


static func install(_ch: Champion) -> void:
	pass


static func scoreboard_rows(_ch: Champion) -> Array:
	return []
