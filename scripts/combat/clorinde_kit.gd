class_name ClorindeKit
extends RefCounted
## Character kit (see Kits) for Clorinde (characters/clorinde). Her abilities are plain JSON effects; the kit adds
## her drawn effects and lets the JSON pick a cast's animation and the color of a blade trail. Any character can
## use all three:
##   {"type": "clorinde_vfx", "fx": "flash", "at": "self" | "target" | "pos" | "origin", ...}
##       plays one ClorindeFx effect on every client (the names are listed in scripts/vfx/clorinde_fx.gd).
##       The numbers "r", "ang", "len", "speed", "tier", "i" and "dur" may be expressions. The effect is told where
##       the caster's "muzzle", "sword_tip" and "sword_base" sockets are in the cast's hit frame, so it sits on
##       the weapon rather than somewhere near the body; every screen then works them out again for the way it
##       draws her (from her sheets, or from her 3D model, which turns freely).
##   "rules": {"cast_clips": [{"slot": "e", "clip": "cast_e_recast", "to": "cast_e_pact", "if": "bond >= max_hp"}]}
##       a cast in `slot` that would play `clip` (the ability's "anim") plays `to` instead while `if` is true
##       when the key is pressed. The first entry that fits wins.
##   "rules": {"trail_colors": {"": "#e8dcff", "cast_e_pact": "#ff8fb0"}}
##       the color of the blade trail (a clip's "trail") per clip name, without its "@set" and "#variant" parts;
##       "" is every other clip.
##   "rules": {"quiet_attack_sets": ["vigil"]}
##       no wind-up ring under basic attacks while one of these animation sets is on (her rapid pistol shots).
##   "look": "clorinde_shot" / "clorinde_bolt" on a projectile (or "projectile_look" on an attack)
##       draws it as a tracer of light (ClorindeFx.draw_shot) instead of an orb with a trail.

const NUMBERS := ["r", "ang", "len", "speed", "tier", "i", "dur"]
const SOCKETS := ClorindeFx.SOCKETS      # fx key -> sprite socket

static var _blink_from := {}     # caster net id -> where its last "blink" effect was (the next bolt starts there)


static func register() -> void:
	Kits.add_effect("clorinde_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx("cfx", func(w: World, d: Dictionary) -> void: ClorindeFx.play(w, d))
	Kits.add_look("clorinde_shot", func(p: Projectile, n: Node2D, lit: bool) -> void: ClorindeFx.draw_shot(p, n, false, lit))
	Kits.add_look("clorinde_bolt", func(p: Projectile, n: Node2D, lit: bool) -> void: ClorindeFx.draw_shot(p, n, true, lit))


static func install(ch: Champion) -> void:
	# The "shade" effect is drawn with frames of the caster's sword attack. A character shown from its model has
	# no sheets loaded, so that one is fetched here rather than in the middle of a fight.
	if ModelView.usable(ch.sprite_info) and ch.sprite_info.clips.has("attack") and str(ch.def.get("abilities", {})).contains("\"shade\""):
		var cuts: Array = ch.sprite_info.clips["attack"]
		Content.load_clip_now(ch.sprite_info, cuts[mini(1, cuts.size() - 1)])
	var r = ch.def.get("rules")
	if r is Dictionary and r.get("cast_clips") is Array:
		ch.hooks["cast_clip"] = func(c: Champion, ab: Dictionary, clip: String) -> String: return cast_clip(c, ab, clip)
	if r is Dictionary and r.get("trail_colors") is Dictionary:
		var colors: Dictionary = r.trail_colors
		ch.hooks["trail_color"] = func(_u: Unit, clip: String) -> Color: return trail_color(colors, clip)
	if r is Dictionary and r.get("quiet_attack_sets") is Array:
		var sets: Array = r.quiet_attack_sets
		ch.hooks["show_windup"] = func(u: Unit) -> bool: return u.anim != Unit.ANIM_ATTACK or not (u.anim_set in sets)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func cast_clip(ch: Champion, ab: Dictionary, clip: String) -> String:
	var slot := str(ab.get("slot", ""))
	for rule in ch.def.rules.cast_clips:
		if not (rule is Dictionary) or str(rule.get("clip", "")) != clip or str(rule.get("slot", slot)) != slot:
			continue
		var ctx := {"caster": ch, "target": ch, "team": ch.team, "rank": maxi(int(ch.ranks.get(slot, 1)), 1)}
		if Effects.num(rule.get("if", 1.0), ctx, 1.0) != 0.0:
			return str(rule.get("to", clip))
	return clip


static func trail_color(colors: Dictionary, clip: String) -> Color:
	var key := clip.get_slice("#", 0).get_slice("@", 0)
	var c = colors.get(key, colors.get("", "#ffffff"))
	return Color(Content.parse_color(c, Color.WHITE), 0.85)


static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if w == null or not (c is Unit):
		return
	var t = ctx.get("target")
	var d := {"k": str(e.get("fx", "")), "c": c.net_id, "dir": Vector2(ctx.get("dir", Vector2.RIGHT)), "team": c.team,
		"ch": str(ctx.get("char", c.char_id)), "q": c.anim_seq}
	match str(e.get("at", "self")):
		"target":
			d.p = t.global_position if t is Unit else c.global_position
		"pos":
			d.p = ctx.get("pos", c.global_position)
		"origin":
			d.p = ctx.get("origin", c.global_position)
		_:
			d.p = c.global_position
	if t is Unit and t != c:
		d.u = t.net_id
	# where the hit came from (an attack: the caster; a projectile: just behind where it was), a crit, a shot
	# that goes through (an attack's "pierce": then "pr" is how far)
	if ctx.get("origin") is Vector2:
		d.o = ctx.origin
	if ctx.get("crit_hit", false):
		d.crit = true
	if ctx.get("pierced", false):
		d.pr = float(ctx.get("pierce_range", 350.0))
	for key in NUMBERS:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0)
	for key in SOCKETS:
		var at: Vector2 = c.action_point(SOCKETS[key])
		if at.is_finite():
			d[key] = at
	if d.k == "blink":
		# Each flicker's bolt starts where the last one ended; the first starts where the cast began.
		d.a = ctx.get("origin", c.global_position) if int(d.get("i", 0)) == 0 else _blink_from.get(c.net_id, c.global_position)
		_blink_from[c.net_id] = c.global_position
	w.fx("cfx", d)
