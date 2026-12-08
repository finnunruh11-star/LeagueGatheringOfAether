class_name VoiceKit
extends RefCounted
## Champion voice lines, for any character with "voice" in its rules (generic; see MODDING.md "Voice lines"):
##   "voice": {"lines": {slot: ["voice/x.ogg", ...]}, "volume": -2, "chance": {"move": 0.3}, "gap": {"move": 4.0}}
## Slots it plays (all optional): select (first seconds of the game), move / attack (orders, throttled, only the
## owner hears them), q / w / e / r (on cast), kill (champion kill; "laugh" instead with laugh_chance),
## death, recall (recall start), taunt (command "voice" ["taunt"] or ["laugh"]), cough (idle 12-25 s without orders).
## The host decides and sends fx "voice"; every client plays it at the champion (2D falloff).

const META := "voice_state"
const DEF_GAP := {"move": 4.0, "attack": 4.0, "cough": 40.0}
const DEF_CHANCE := {"move": 0.3, "attack": 0.3}
const OWNER_ONLY := ["select", "move", "attack"]


static func register() -> void:
	Kits.add_fx("voice", func(w: World, d: Dictionary) -> void: _play(w, d))
	Kits.add_command("voice", func(ch: Champion, args: Array) -> void:
		var slot := str(args[0]) if args.size() > 0 else "taunt"
		if slot == "taunt" and randf() < 0.3:
			slot = "ban"   # no ban phase in this game: the ban line is a taunt variant
		if slot in ["taunt", "laugh", "ban"]:
			say(ch, slot, true))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary) or not (r.get("voice") is Dictionary):
		return
	var prev_cmd = ch.hooks.get("command")
	ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool:
		if prev_cmd is Callable and bool(prev_cmd.call(c, cmd, args)):
			return true
		_order(c, cmd)
		return false
	var prev_kill = ch.hooks.get("kill")
	ch.hooks["kill"] = func(c: Champion, victim) -> void:
		if prev_kill is Callable:
			prev_kill.call(c, victim)
		if victim is Champion:
			var lc := float(_cfg(c).get("laugh_chance", 0.25))
			say(c, "laugh" if randf() < lc else "kill", true)
	var prev_cast = ch.hooks.get("cast_done")
	ch.hooks["cast_done"] = func(c: Champion, slot: String) -> void:
		if prev_cast is Callable:
			prev_cast.call(c, slot)
		if slot in ["q", "w", "e", "r"]:
			say(c, slot, false)
	var prev_tick = ch.hooks.get("tick")
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void:
		if prev_tick is Callable:
			prev_tick.call(c, delta)
		_tick(c)


static func _cfg(ch: Unit) -> Dictionary:
	return ch.def.rules.voice


static func _st(ch: Champion) -> Dictionary:
	if not ch.has_meta(META):
		ch.set_meta(META, {"last": -99.0, "slot_t": {}, "order_t": 0.0, "dead": false, "recall": false, "selected": false,
			"idle_at": randf_range(12.0, 25.0)})
	return ch.get_meta(META)


## Host: plays one random line of `slot` unless another line is still fresh (`force` ignores the 1.5 s gap and chance).
static func say(ch: Champion, slot: String, force: bool) -> void:
	if ch.puppet or ch.world == null or not ch.world.is_server:
		return
	var cfg := _cfg(ch)
	var lines = cfg.get("lines", {}).get(slot)
	if (not (lines is Array) or lines.is_empty()) and slot == "taunt":
		slot = "ban"
		lines = cfg.get("lines", {}).get(slot)
	if not (lines is Array) or lines.is_empty():
		return
	var st := _st(ch)
	var now := float(ch.world.time)
	if not force:
		if now - float(st.last) < float(cfg.get("min_gap", 1.5)):
			return
		var gap := float(cfg.get("gap", {}).get(slot, DEF_GAP.get(slot, 0.0)))
		if now - float(st.slot_t.get(slot, -99.0)) < gap:
			return
		if randf() >= float(cfg.get("chance", {}).get(slot, DEF_CHANCE.get(slot, 1.0))):
			return
	st.last = now
	st.slot_t[slot] = now
	var d := {"ch": ch.char_id, "v": ch.net_id, "f": str(lines[randi() % lines.size()]), "p": ch.global_position,
		"vol": float(cfg.get("volume", -2.0)), "always": true}
	if slot in OWNER_ONLY:
		d.m = ch.net_id
	if Game.debug_log:
		print("[voice] t=%.2f %s says %s (%s)" % [now, ch.display_name, slot, d.f])
	ch.world.fx("voice", d)


static func _order(ch: Champion, cmd: String) -> void:
	var st := _st(ch)
	st.order_t = float(ch.world.time)
	st.idle_at = randf_range(12.0, 25.0)
	if cmd == "move":
		say(ch, "move", false)
	elif cmd == "attack" or cmd == "amove":
		say(ch, "attack", false)


static func _tick(ch: Champion) -> void:
	if ch.puppet or ch.world == null or not ch.world.is_server:
		return
	var st := _st(ch)
	var now := float(ch.world.time)
	if not bool(st.selected) and now > 1.0:
		st.selected = true
		if not ch.is_bot:
			say(ch, "select", true)
	if ch.dead != bool(st.dead):
		st.dead = ch.dead
		if ch.dead:
			say(ch, "death", true)
		st.order_t = now
	var rec: bool = ch.recall_timer > 0.0
	if rec != bool(st.recall):
		st.recall = rec
		if rec:
			say(ch, "recall", true)
	if not ch.dead and not ch.is_bot and now - float(st.order_t) > float(st.idle_at):
		st.order_t = now
		st.idle_at = randf_range(12.0, 25.0)
		say(ch, "cough", false)


static func _play(w: World, d: Dictionary) -> void:
	if d.has("m") and (w.local_champion == null or w.local_champion.net_id != int(d.m)):
		return
	var u = w.entities.get(int(d.get("v", 0)))
	var pos: Vector2 = u.global_position if u is Node2D else Vector2(d.get("p", Vector2.ZERO))
	w._play_sound({"char": str(d.get("ch", "")), "file": str(d.get("f", "")), "pos": pos, "volume": float(d.get("vol", 0.0))})


static func scoreboard_rows(_ch: Champion) -> Array:
	return []
