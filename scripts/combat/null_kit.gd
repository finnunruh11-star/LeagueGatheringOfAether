class_name NullKit
extends RefCounted
## Character kit (see Kits) for Null (characters/null): only his visuals. install() adds hooks when the
## character.json "rules" has "visuals":
##   "visuals": {"select": "null_e", "select_hits": "null_e_hits", "buff": "null_w"}
##       the host tells every client which enemy carries his Select mark (`select`, with `select_hits` stacks) and
##       whether his W buff (`buff`) is up; NullFx's overlay draws them, plus his random glitch bursts. Enemy
##       champions he kills get a "404" dissolve.
## The "null_vfx" effect plays one NullFx effect: {"type": "null_vfx", "fx": "q_burst", "at": "pos"|"self"|"target", ...}.

static var _sent := {}
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("null_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx("nfx", func(w: World, d: Dictionary) -> void: NullFx.play(w, d))
	Kits.add_fx("null_state", func(w: World, d: Dictionary) -> void: NullFx.state(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary) or not r.has("visuals") or not (r.visuals is Dictionary) or not r.visuals.has("select"):
		return
	ch.hooks["tick"] = func(c: Champion, _delta: float) -> void: _sync(c)
	ch.hooks["kill"] = func(c: Champion, victim) -> void: _on_kill(c, victim)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c = ctx.get("caster")
	if w == null or not (c is Unit):
		return
	var t = ctx.get("target")
	var d := {"k": str(e.get("fx", "")), "c": c.net_id, "dir": ctx.get("dir", Vector2.RIGHT), "team": c.team, "seed": randi() % 100000}
	match str(e.get("at", "self")):
		"target":
			d.p = t.global_position if t is Unit else c.global_position
		"pos":
			d.p = ctx.get("pos", c.global_position)
		_:
			d.p = c.global_position
	if t is Unit and t != c:
		d.u = t.net_id
	for key in ["r", "ang", "dur"]:
		if e.has(key):
			d[key] = Effects.num(e[key], ctx, 0.0)
	if d.k == "w_blink":
		d.a = ctx.get("origin", c.global_position)
		d.b = c.global_position
	if bool(e.get("always", false)):
		d.always = true
	w.fx("nfx", d)


static func _sync(ch: Champion) -> void:
	var w = Game.world
	if w == null or Engine.get_physics_frames() % 4 != 0:
		return
	var id := w.get_instance_id()
	if id != _world_id:
		_world_id = id
		_sent = {}
	var v: Dictionary = ch.def.rules.visuals
	var sel := 0
	var n := 0
	for u in w.units:
		if not u.dead and u.team != ch.team and not u.find_status(str(v.select), ch).is_empty():
			sel = u.net_id
			n = int(u.find_status(str(v.get("select_hits", "")), ch).get("stacks", 0))
			break
	var d := {"c": ch.net_id, "sel": sel, "n": n, "w": not ch.find_status(str(v.get("buff", ""))).is_empty(), "always": true}
	var key := str(d)
	var last: Array = _sent.get(ch.net_id, ["", 0.0])
	if key != last[0] or w.time - float(last[1]) > 1.0:
		_sent[ch.net_id] = [key, w.time]
		w.fx("null_state", d)


static func _on_kill(ch: Champion, victim) -> void:
	if victim is Champion and victim.team != ch.team and Game.world != null:
		Game.world.fx("nfx", {"k": "dead", "p": victim.global_position, "u": victim.net_id, "team": ch.team, "always": true})
