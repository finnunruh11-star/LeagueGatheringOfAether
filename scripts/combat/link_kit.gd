class_name LinkKit
extends RefCounted
## Character kit (see Kits) for Link, the Hero of Hyrule (characters/link). Installed for champions whose
## character.json "rules" has a "link" block (tuning numbers, sound files); the abilities themselves are JSON
## using the effect types below, so their numbers live in character.json next to their descriptions.
##
## Effect types:
##   link_step   {distance, time}                                             Q1 / Q2 start: the step forward
##   link_strike {stage, amount, radius, angle, slow, slow_time, hitstop}         Q1 / Q2: a sword cone
##   link_spin   {amount, mult, radius, knockback, slow, slow_time, hitstop}      Q3: Spin Attack / Great Spin
##   link_shield {duration, parry, guard, refund, arc}                            W: raise the Hylian Shield
##   link_bash   {amount, radius, angle, knockback, slow, slow_time}              W recast: Shield Bash
##   link_lower                                                                   lowers the shield (Q/E/R casts)
##   link_reset                                                                   on death: stops everything in progress
##   link_bomb, link_detonate, link_boomerang, link_hookshot, link_cryonis, link_stasis, link_fairy   E gadgets
##   link_arrow  {amount, min_mult, speed, width, minion_mult, slow, slow_time, reveal, execute, damage_type (physical)}   R: Light Arrow
##   link_air_arrow  {the same, radius, center}   R from mid-air: shot down at a spot, a blast there (only its center executes)
##   link_land   (internal) the end of one of Link's own leaps
## Entities: link_bomb (LinkBomb), link_boomerang (LinkBoomerang), link_hookshot (LinkHookshot),
## link_pillar (LinkPillar), link_shot (LinkShot: beams, the arrow, ice shards).
## Hooks: tick, ability_variant (Bomb -> Detonate while a bomb is out), incoming_damage / incoming_status /
## intercept (shield, parry, reflection), charge_rate / charge_start / charge_cancel (Great Spin, Light Arrow,
## Aerial Focus), selected (gadget click), draw (LinkVisuals), tip_extra.
## Every peer: fx "link_state" (what the HUD and visuals show), "link_vfx", "link_sfx", "link_stasis".

const COUNTER := "link_counter"   # after a Perfect Parry: the next Q strike is instant and stronger
const AIR := "link_air"           # in one of his own leaps (Bomb Jump, Hookshot zip, vault, perch leap)
const PERCH := "link_perch"       # standing on one of his ice pillars (Vantage)
const PERCH_SORT := Vector2(0, 1) # on a pillar he stands a pixel in front of its center, so he draws over it
const SHIELD := "link_shield"     # the shield is raised (the W recast lives while this does)
const AIRBOW := "link_airbow"     # Aerial Focus: drawing the bow in bullet time (the "airbow" animation set)

## Sound cues: [synthesized stand-in, volume dB, pitch, random pitch +-]. A file for a cue goes in
## rules.link.sounds {"cue": "sfx/file.ogg"} (see characters/link/sfx/README.md).
const CUES := {
	"swing1": ["swish", -9.0, 1.2, 0.06], "swing2": ["swish", -7.0, 0.95, 0.06], "slash_hit": ["hit", -6.0, 0.85, 0.08],
	"spin": ["whoosh", -5.0, 1.15, 0.04], "great_spin": ["whoosh", -2.0, 0.8, 0.0],
	"spin_charge": ["chime", -16.0, 0.7, 0.0], "spin_full": ["pling", -7.0, 1.0, 0.0],
	"plunge": ["boom", -6.0, 1.3, 0.05], "land": ["hit", -14.0, 0.7, 0.1], "launch": ["boom", -8.0, 1.6, 0.05],
	"beam": ["zap", -12.0, 1.5, 0.05], "beam_hit": ["hit", -12.0, 1.3, 0.08],
	"sword_ready": ["chime", -10.0, 1.3, 0.0], "sword_lost": ["clang", -18.0, 0.6, 0.0],
	"shield_up": ["swish", -12.0, 0.6, 0.0], "block": ["clang", -7.0, 1.0, 0.08],
	"parry": ["ping", -3.0, 1.0, 0.03], "reflect": ["ping", -4.0, 1.25, 0.03], "bash": ["clang", -5.0, 0.75, 0.05],
	"bomb_throw": ["whoosh", -12.0, 1.2, 0.05], "bomb_land": ["click", -14.0, 0.7, 0.05], "bomb_blast": ["boom", -2.0, 1.0, 0.06],
	"detonate": ["click", -8.0, 1.4, 0.0], "bat": ["clang", -8.0, 1.3, 0.05], "shield_jump": ["clang", -6.0, 1.4, 0.0],
	"boomerang": ["whoosh", -10.0, 1.4, 0.05], "boomerang_hit": ["hit", -10.0, 1.2, 0.08], "catch": ["click", -10.0, 1.0, 0.0],
	"bounce": ["ice", -10.0, 1.6, 0.05],
	"hookshot": ["whoosh", -8.0, 0.8, 0.04], "latch": ["clang", -8.0, 1.6, 0.05], "zip": ["whoosh", -8.0, 1.3, 0.0],
	"cryonis": ["ice", -5.0, 1.0, 0.05], "shatter": ["ice", -3.0, 0.7, 0.08], "perch": ["ice", -10.0, 1.4, 0.0],
	"stasis": ["zap", -8.0, 0.7, 0.0], "stasis_miss": ["error", -16.0, 1.0, 0.0], "stasis_release": ["boom", -6.0, 0.8, 0.0],
	"fairy": ["fairy", -4.0, 1.0, 0.0], "select": ["click", -14.0, 1.0, 0.0],
	"bow_draw": ["chime", -14.0, 0.6, 0.0], "bow_full": ["ping", -8.0, 0.9, 0.0], "arrow_fire": ["zap", -2.0, 0.7, 0.0],
	"arrow_hit": ["boom", -4.0, 1.4, 0.05], "prism": ["ping", -6.0, 1.7, 0.0], "hover": ["chime", -12.0, 1.1, 0.0],
	"focus_in": ["slow_in", -6.0, 1.0, 0.0], "focus_out": ["slow_out", -8.0, 1.0, 0.0],
}

static var _s := {}       # host: Link net id -> state (see state())
static var vis := {}      # every peer: Link net id -> {b: beams ready, s: shield ends, p: parry ends, pe: perched}
static var stasis := {}   # every peer: target net id -> {until, x, y, total} (the Stasis visuals)
static var _reg := {}     # every peer: Link net id -> {"bomb": [...], "pillar": [...], ...} his live objects
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("link_strike", func(e: Dictionary, ctx: Dictionary) -> void: strike_effect(e, ctx))
	Kits.add_effect("link_spin", func(e: Dictionary, ctx: Dictionary) -> void: spin_effect(e, ctx))
	Kits.add_effect("link_shield", func(e: Dictionary, ctx: Dictionary) -> void: shield_effect(e, ctx))
	Kits.add_effect("link_bash", func(e: Dictionary, ctx: Dictionary) -> void: bash_effect(e, ctx))
	Kits.add_effect("link_lower", func(_e: Dictionary, ctx: Dictionary) -> void: lower_shield(_champ(ctx)))
	Kits.add_effect("link_reset", func(_e: Dictionary, ctx: Dictionary) -> void: reset(_champ(ctx)))
	Kits.add_effect("link_step", func(e: Dictionary, ctx: Dictionary) -> void: step_effect(e, ctx))
	Kits.add_effect("link_bomb", func(e: Dictionary, ctx: Dictionary) -> void: bomb_effect(e, ctx))
	Kits.add_effect("link_detonate", func(_e: Dictionary, ctx: Dictionary) -> void: detonate_effect(ctx))
	Kits.add_effect("link_boomerang", func(e: Dictionary, ctx: Dictionary) -> void: boomerang_effect(e, ctx))
	Kits.add_effect("link_hookshot", func(e: Dictionary, ctx: Dictionary) -> void: hookshot_effect(e, ctx))
	Kits.add_effect("link_cryonis", func(e: Dictionary, ctx: Dictionary) -> void: cryonis_effect(e, ctx))
	Kits.add_effect("link_stasis", func(e: Dictionary, ctx: Dictionary) -> void: stasis_effect(e, ctx))
	Kits.add_effect("link_fairy", func(_e: Dictionary, ctx: Dictionary) -> void: fairy_effect(ctx))
	Kits.add_effect("link_arrow", func(e: Dictionary, ctx: Dictionary) -> void: arrow_effect(e, ctx))
	Kits.add_effect("link_air_arrow", func(e: Dictionary, ctx: Dictionary) -> void: air_arrow_effect(e, ctx))
	Kits.add_effect("link_land", func(e: Dictionary, ctx: Dictionary) -> void: land_effect(e, ctx))
	Kits.add_entity("link_bomb", LinkBomb)
	Kits.add_entity("link_boomerang", LinkBoomerang)
	Kits.add_entity("link_hookshot", LinkHookshot)
	Kits.add_entity("link_pillar", LinkPillar)
	Kits.add_entity("link_shot", LinkShot)
	Kits.add_fx("link_state", func(_w: World, d: Dictionary) -> void: _check_world(); vis[int(d.get("v", 0))] = d)
	Kits.add_fx("link_vfx", func(w: World, d: Dictionary) -> void: LinkVisuals.play(w, d))
	Kits.add_fx("link_sfx", func(w: World, d: Dictionary) -> void: play_sfx(w, d))
	Kits.add_fx("link_stasis", func(w: World, d: Dictionary) -> void: _stasis_fx(w, d))
	# Aerial Focus: his jump arc in progress lasts "k" times as long from here (same height and shape).
	Kits.add_fx("link_arc", func(w: World, d: Dictionary) -> void: _arc_fx(w, d))


static func install(ch: Champion) -> void:
	if rules(ch).is_empty():
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	ch.hooks["ability_variant"] = func(c: Champion, slot: String) -> String: return ability_variant(c, slot)
	ch.hooks["incoming_damage"] = func(u: Unit, src, amount: float, dtype: String, hit: Dictionary) -> float: return incoming_damage(u, src, amount, dtype, hit)
	ch.hooks["incoming_status"] = func(u: Unit, s: Dictionary, src) -> bool: return incoming_status(u, s, src)
	ch.hooks["intercept"] = func(u: Unit, p: Projectile) -> bool: return intercept(u, p)
	ch.hooks["charge_rate"] = func(c: Champion, slot: String) -> float: return charge_rate(c, slot)
	ch.hooks["charge_start"] = func(c: Champion, slot: String, ctx: Dictionary) -> void: charge_start(c, slot, ctx)
	ch.hooks["charge_cancel"] = func(c: Champion, slot: String) -> void: charge_cancel(c, slot)
	ch.hooks["selected"] = func(c: Champion, _slot: String, _v: String) -> void: sfx(c, "select", null, true)
	ch.hooks["draw"] = func(c: Champion, n: Node2D) -> void: LinkVisuals.draw_link(c, n)
	ch.hooks["tip_extra"] = func(c: Champion, slot: String, expanded: bool) -> String: return tip_extra(c, slot, expanded)
	ch.hooks["cast_clip"] = func(c: Champion, ab: Dictionary, clip: String) -> String: return cast_clip(c, ab, clip)
	ch.hooks["trail_color"] = func(u: Unit, clip: String) -> Color: return trail_color(u, clip)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ helpers ---

static func rules(u) -> Dictionary:
	if is_instance_valid(u) and u is Champion:
		var r = u.def.get("rules")
		if r is Dictionary and r.get("link") is Dictionary:
			return r.link
	return {}


## A tuning number from rules.link[group][key] (an expression; `rank` = that slot's rank when given).
static func num(ch: Champion, group: String, key: String, def := 0.0, slot := "") -> float:
	var g = rules(ch).get(group)
	if not (g is Dictionary) or not g.has(key):
		return def
	var r := maxi(int(ch.ranks.get(slot, 1)), 1) if slot != "" else 1
	return Effects.num(g[key], {"caster": ch, "target": ch, "rank": r}, def)


static func _check_world() -> void:
	var w = Game.world
	var id: int = w.get_instance_id() if w != null else 0
	if id != _world_id:
		_world_id = id
		_s = {}
		vis = {}
		stasis = {}
		_reg = {}


static func _champ(ctx: Dictionary) -> Champion:
	var c = ctx.get("caster")
	return c if is_instance_valid(c) and c is Champion else null


## Whether `u` carries a status with this id (Unit.has_status only matches status types).
static func has(u: Unit, id: String) -> bool:
	return not u.find_status(id).is_empty()


static func state(ch: Champion) -> Dictionary:
	_check_world()
	if not _s.has(ch.net_id):
		_s[ch.net_id] = {"beam": false, "shield_to": 0.0, "parry_to": 0.0, "guard": 0.3, "refund": 0.6, "arc": 140.0,
			"refunded": false, "refund_due": false, "parried": {}, "blocked_t": -1.0, "step": {}, "plunge": {}, "zip": {},
			"focus": {}, "focused": false, "perch": 0, "reveal_t": 0.0, "rings": [], "stasis": {}, "flights": [],
			"full_sent": false, "sent": ""}
	return _s[ch.net_id]


## Every peer: Link's objects register themselves here (see track()).
static func track(owner_id: int, kind: String, e: Node) -> void:
	_check_world()
	if not _reg.has(owner_id):
		_reg[owner_id] = {}
	if not _reg[owner_id].has(kind):
		_reg[owner_id][kind] = []
	if not _reg[owner_id][kind].has(e):
		_reg[owner_id][kind].append(e)


static func untrack(owner_id: int, kind: String, e: Node) -> void:
	if _reg.has(owner_id) and _reg[owner_id].has(kind):
		_reg[owner_id][kind].erase(e)


static func _objects(ch, kind: String) -> Array:
	if not is_instance_valid(ch):
		return []
	_check_world()
	var out := []
	for e in _reg.get(ch.net_id, {}).get(kind, []):
		if is_instance_valid(e) and not e.is_queued_for_deletion() and e.get("done") != true and e.get("dead") != true:
			out.append(e)
	return out


static func bombs_of(ch) -> Array:
	return _objects(ch, "bomb")


static func pillars_of(ch) -> Array:
	return _objects(ch, "pillar")


static func _cone(ch: Champion, center: Vector2, dir: Vector2, radius: float, angle: float) -> Array:
	var out := []
	var half := deg_to_rad(angle) * 0.5
	for u in ch.world.query(center, radius, ch.team):
		var to: Vector2 = u.global_position - center
		if angle < 359.0 and to.length() > u.radius and absf(dir.angle_to(to)) > half:
			continue
		out.append(u)
	return out


static func _ctx(ch: Champion, slot: String, ability: String) -> Dictionary:
	return {"caster": ch, "team": ch.team, "char": ch.char_id, "color": ch.color, "rank": maxi(int(ch.ranks.get(slot, 1)), 1),
		"src_slot": slot, "ability": ability, "origin": ch.global_position, "pos": ch.global_position, "target": ch,
		"dir": Vector2.from_angle(ch.face_angle)}


## Damages `u`. Sword hits show no sprite on the victim (`vfx` "none": the blade, its trail and the contact
## sparks tell the story); `feel` adds damage-effect keys such as "knock" (px) and "impact" (contact sparks).
static func _damage(u: Unit, amount: float, dtype: String, ctx: Dictionary, vfx := "none", extra := [], feel := {}) -> void:
	var dmg := {"type": "damage", "amount": amount, "damage_type": dtype, "vfx": vfx}
	dmg.merge(feel, true)
	var list: Array = [dmg]
	list.append_array(extra)
	Effects.run(list, Effects.sub(ctx, {"target": u, "pos": u.global_position}))


## Hit-stop for Link and the units in `ids` (Link's sprite freezes on its impact pose); with `punch` px the camera of
## Link's player (and a little, a hit player's) is kicked along `dir` instead of shaken.
static func _hitstop(ch: Champion, ids: Array, dur: float, dir := Vector2.ZERO, punch := 0.0) -> void:
	var d := {"v": ids, "d": dur, "p": ch.global_position, "s": ch.net_id}
	if punch > 0.0 and dir != Vector2.ZERO:
		d.merge({"a": dir.angle(), "pu": punch})
	ch.world.fx("hitstop", d)


static func spawn_shot(ch: Champion, kind: String, from: Vector2, dir: Vector2, distance: float, speed: float, amount: float,
		dtype: String, ctx: Dictionary) -> LinkShot:
	var col: Color = {"beam": LinkVisuals.COL_BEAM, "arrow": LinkVisuals.COL_LIGHT, "shard": LinkVisuals.COL_ICE}.get(kind, Color.WHITE)
	var p: LinkShot = ch.world.spawn("link_shot", {"pos": from, "dir": dir, "team": ch.team, "color": col, "shot": kind,
		"owner": ch.net_id, "char": ch.char_id})
	p.init_shot(ctx, dir, distance, speed, amount, dtype)
	return p


static func _send_state(ch: Champion, st: Dictionary) -> void:
	var d := {"v": ch.net_id, "b": st.beam, "s": st.shield_to, "p": st.parry_to, "pe": int(st.perch) != 0, "a": float(st.arc),
		"c": has(ch, COUNTER), "ar": air_shot(ch)}
	var key := str(d)
	if key != st.sent:
		st.sent = key
		ch.world.fx("link_state", d)


static func shielding(ch: Champion) -> bool:
	var st = _s.get(ch.net_id)
	return st != null and ch.world != null and ch.world.time < float(st.shield_to)


## Host: is `from` inside the shield's front arc?
static func _frontal(ch: Champion, st: Dictionary, from: Vector2) -> bool:
	var to := from - ch.global_position
	if to.length() < 15.0:
		return false
	return absf(Vector2.from_angle(ch.face_angle).angle_to(to)) <= deg_to_rad(float(st.arc)) * 0.5


# ---------------------------------------------------------------- sounds ---

## Host: plays a sound cue for everyone near `pos` (`mine`: only Link's player hears it).
static func sfx(ch: Champion, cue: String, pos = null, mine := false) -> void:
	if not is_instance_valid(ch) or ch.world == null:
		return
	var d := {"c": cue, "p": pos if pos is Vector2 else ch.global_position, "ch": ch.char_id, "s": ch.net_id}
	if mine:
		d.only_team = ch.team
		d.m = ch.net_id
	ch.world.fx("link_sfx", d)


static func play_sfx(w: World, d: Dictionary) -> void:
	if d.has("m") and (w.local_champion == null or w.local_champion.net_id != int(d.m)):
		return
	var cue := str(d.get("c", ""))
	var spec: Array = CUES.get(cue, ["pop", -12.0, 1.0, 0.0])
	var def = Game.characters.get(str(d.get("ch", "")))
	var file := ""
	if def is Dictionary and def.get("rules") is Dictionary and def.rules.get("link") is Dictionary:
		var snd = def.rules.link.get("sounds", {})
		if snd is Dictionary:
			file = str(snd.get(cue, ""))
	if file != "" and def.pack.files.has(file):
		w._play_sound({"char": str(d.ch), "file": file, "pos": d.get("p", Vector2.ZERO), "volume": float(spec[1]) + 4.0,
			"pitch_var": float(spec[3])})
		return
	var pv := float(spec[3])
	w._sfx(str(spec[0]), d.get("p"), float(spec[1]), float(spec[2]) * (1.0 + randf_range(-pv, pv)))


# ------------------------------------------------------------------- tick ---

## Host, every frame.
static func tick(ch: Champion, delta: float) -> void:
	var st := state(ch)
	var w := ch.world
	var now := w.time
	# The Master Sword: beams while at 90% health or more.
	var ready: bool = not ch.dead and ch.hp >= float(ch.stats.max_hp) * num(ch, "beam", "threshold", 0.9) - 0.5
	if ready != bool(st.beam):
		st.beam = ready
		sfx(ch, "sword_ready" if ready else "sword_lost", null, true)
	# The shield: no basic attacks behind it; it drops when its time is up.
	if float(st.shield_to) > 0.0:
		if now >= float(st.shield_to) or not has(ch, SHIELD) or ch.dead:
			_shield_down(ch, st)
		else:
			ch.attack_cd = maxf(ch.attack_cd, 0.05)
	if bool(st.refund_due) and not ch.recasts.has("w"):
		st.refund_due = false
		ch.cooldowns.w = maxf(float(ch.cooldowns.w) - float(ch.cd_total.w) * float(st.refund), 0.0)
	_tick_step(ch, st, delta)
	# A leap cut short (knocked away, Flash...): no landing will come.
	if ch.forced == null or not ch.forced.dash:
		if has(ch, AIR):
			ch.remove_status_id(AIR, ch)
			st.plunge = {}
			st.zip = {}
	_tick_focus(ch, st, delta)
	_tick_perch(ch, st, delta)
	_tick_rings(ch, st, delta)
	_tick_stasis(ch, st, delta)
	_tick_flights(ch, st)
	# A charge at full: the Great Spin's "pling" and a sparkle on the blade (it goes off on its own a moment later);
	# the bow's chime and the Triforce.
	if ch.charge_slot == "q":
		if ch.charge_amount >= 0.999 and not bool(st.full_sent):
			st.full_sent = true
			sfx(ch, "spin_full")
			w.fx("link_vfx", {"k": "glint", "v": ch.net_id, "p": ch.global_position})
	elif ch.charge_slot == "r":
		if ch.charge_amount >= 0.999 and not bool(st.full_sent):
			st.full_sent = true
			sfx(ch, "bow_full")
			w.fx("link_vfx", {"k": "bow_full", "v": ch.net_id, "p": ch.global_position})
	else:
		st.full_sent = false
	_send_state(ch, st)


## The small step forward of a sword strike (physics, so walls stop it).
static func _tick_step(ch: Champion, st: Dictionary, delta: float) -> void:
	var s: Dictionary = st.step
	if s.is_empty():
		return
	if ch.forced != null or ch.dead or not ch.can_move() or int(st.perch) != 0:
		st.step = {}
		return
	var d := minf(float(s.speed) * delta, float(s.left))
	ch.move_and_collide(Vector2(s.dir) * d)
	s.left = float(s.left) - d
	if float(s.left) <= 0.5:
		st.step = {}


# ------------------------------------------------------------------ hooks ---

## Bomb selected while his bomb is out: E detonates it. In mid-leap (or while drawing that shot) R shoots down at
## the ground ("air").
static func ability_variant(ch: Champion, slot: String) -> String:
	if slot == "e" and str(ch.selected.get("e", "")) == "bomb" and not bombs_of(ch).is_empty():
		return "detonate"
	if slot == "r" and air_shot(ch):
		return "air"
	return ""


## Whether Link's R is his mid-air shot right now: in one of his leaps, or drawing that shot (also after landing).
## Clients go by the host's word (link_state "ar"), so their aiming circle matches.
static func air_shot(ch: Champion) -> bool:
	if ch.world != null and ch.world.is_server:
		if ch.charging != null and str(ch.charging.slot) == "r":
			return str(ch.charging.ab.get("targeting", "")) == "point"
		return has(ch, AIR)
	return bool(vis.get(ch.net_id, {}).get("ar", false))


static func charge_rate(ch: Champion, slot: String) -> float:
	if slot != "r":
		return 1.0
	var st = _s.get(ch.net_id)
	if st != null and str((st.focus as Dictionary).get("phase", "")) in ["in", "hold"]:
		return num(ch, "aerial", "charge_rate", 2.5)
	if st != null and int(st.perch) != 0:
		return num(ch, "vantage", "charge_rate", 1.5)
	return 1.0


static func charge_start(ch: Champion, slot: String, _ctx: Dictionary) -> void:
	var st := state(ch)
	lower_shield(ch)
	st.full_sent = false
	if slot == "q":
		# In the air or on a pillar the third strike can't be held: it becomes a Jump Strike right away.
		if has(ch, AIR) or int(st.perch) != 0:
			ch.release_charge(ch.aim_point)
			return
		sfx(ch, "spin_charge")
	elif slot == "r":
		sfx(ch, "bow_draw")
		# Aerial Focus: drawing the bow during his own leap slows it down to bullet time.
		if has(ch, AIR) and ch.forced != null and ch.forced.dash:
			_start_focus(ch, st)


static func charge_cancel(ch: Champion, slot: String) -> void:
	if slot == "r":
		_end_focus(ch, state(ch), false)


## The clip a cast plays (Champion "cast_clip" hook): the Light Arrow released in mid-air recoils in the air.
static func cast_clip(ch: Champion, ab: Dictionary, clip: String) -> String:
	if str(ab.get("slot", "")) == "r" and clip.begins_with("bow_fire") and has(ch, AIR) and ch.sprite_info != null \
			and ch.sprite_info.clips.has("bow_fire_air"):
		return "bow_fire_air"
	return clip


## Blade trail color (Unit "trail_color" hook, every peer): gold for a Counter strike, Master Sword cyan while
## beams are ready, else white.
static func trail_color(u: Unit, _clip: String) -> Color:
	var v: Dictionary = vis.get(u.net_id, {})
	if v.get("c", false):
		return Color(1.0, 0.84, 0.38, 0.95)
	if v.get("b", false):
		return Color(0.55, 0.92, 1.0, 0.9)
	return Color(0.95, 0.97, 1.0, 0.8)


# ---------------------------------------------------------- Aerial Focus ---

## Aerial Focus (bullet time): drawing the bow during one of his own leaps slows the leap to rules.link.aerial
## "min_speed" over "ease_in" s; he hangs there, drifting, for up to "hold" s while he aims; the arrow flies (or fires
## by itself when the hold runs out) and "linger" s later the leap speeds back up over "ease_out" s. The slow-down is
## Unit.time_warp (the "warp" fx): every peer eases the jump arc with it, and the host scales the leap's speed and clock
## by it. A leap with too little time left is stretched (same landing spot) so the slow-motion fits.
static func _start_focus(ch: Champion, st: Dictionary) -> bool:
	var f = ch.forced
	if f == null or not f.dash:
		return false
	var rem := float(f.time)
	if rem < 0.1:
		return false
	var need := num(ch, "aerial", "leap_time", 0.75)
	var w := ch.world
	if rem < need:
		f.vel = Vector2(f.vel) * (rem / need)
		f.time = need
		# His jump arc keeps going (rising or falling, slowed with the leap), just stretched to match.
		w.fx("link_arc", {"v": ch.net_id, "k": need / rem})
		rem = need
	# The leap may now last far longer than its own "in the air" status was set for.
	var air := ch.find_status(AIR)
	if not air.is_empty():
		air.time = maxf(float(air.time), 10.0)
	st.focus = {"phase": "in", "t": 0.0, "vel": Vector2(f.vel)}
	st.focused = true
	w.fx("warp", {"v": ch.net_id, "to": num(ch, "aerial", "min_speed", 0.05), "dur": num(ch, "aerial", "ease_in", 0.35)})
	ch.add_status({"type": "buff", "id": AIRBOW, "time": 8.0, "add": {}, "mult": {}, "hidden": true, "anim_set": "airbow"}, ch, AIRBOW)
	# The leap's own clip gives way to the draw (as an action: a running action would swallow the set's enter one-shot).
	if ch.sprite_info != null:
		for k in ["enter@airbow", "idle@airbow"]:
			if ch.sprite_info.clips.has(k):
				ch.play_clip(k, 0.0, k.begins_with("enter"))
				break
	sfx(ch, "focus_in")
	return true


static func _arc_fx(w: World, d: Dictionary) -> void:
	var u = w.entities.get(int(d.get("v", 0)))
	if u is Unit:
		u.stretch_arc(float(d.get("k", 1.0)))


static func _tick_focus(ch: Champion, st: Dictionary, delta: float) -> void:
	var fo: Dictionary = st.focus
	if fo.is_empty():
		return
	var f = ch.forced
	if f == null or not f.dash or ch.dead:
		_end_focus(ch, st, true)
		return
	var k := clampf(ch.time_warp, 0.0, 1.0)
	f.vel = Vector2(fo.vel) * k
	f.time = float(f.time) + delta * (1.0 - k)     # the leap's clock runs at time_warp too
	# No run cycle in mid-air (slow-motion movement would read as walking): the airbow set, the shot, then "fall".
	# A cast's own lock (the release) is left alone so its clip isn't cut.
	if ch.anim_lock <= 0.0 or ch.anim_lock_kind != Unit.ANIM_CAST:
		ch.set_anim_lock(Unit.ANIM_IDLE, 0.1)
	fo.t = float(fo.t) + delta
	match str(fo.phase):
		"in", "hold":
			if ch.charging == null:
				fo.phase = "linger"
				fo.t = 0.0
				ch.remove_status_id(AIRBOW, ch)
			elif str(fo.phase) == "in" and float(fo.t) >= num(ch, "aerial", "ease_in", 0.35):
				fo.phase = "hold"
				fo.t = 0.0
			elif str(fo.phase) == "hold" and float(fo.t) >= num(ch, "aerial", "hold", 2.0):
				ch.release_charge(ch.aim_point)    # the hold ran out: the arrow fires itself
		"linger":
			if float(fo.t) >= num(ch, "aerial", "linger", 0.15):
				fo.phase = "out"
				fo.t = 0.0
				ch.world.fx("warp", {"v": ch.net_id, "to": 1.0, "dur": num(ch, "aerial", "ease_out", 0.5)})
				sfx(ch, "focus_out")
		"out":
			if float(fo.t) >= num(ch, "aerial", "ease_out", 0.5) + 0.05:
				st.focus = {}


## The focus ends early (landed, knocked out of the leap, the draw cancelled): time speeds back up.
static func _end_focus(ch: Champion, st: Dictionary, quick: bool) -> void:
	if (st.focus as Dictionary).is_empty():
		return
	var was_out := str(st.focus.get("phase", "")) == "out"
	st.focus = {}
	ch.remove_status_id(AIRBOW, ch)
	if not was_out or quick:
		ch.world.fx("warp", {"v": ch.net_id, "to": 1.0, "dur": 0.15 if quick else num(ch, "aerial", "ease_out", 0.5)})
		if not quick:
			sfx(ch, "focus_out")


static func tip_extra(ch: Champion, slot: String, _expanded: bool) -> String:
	match slot:
		"p":
			return "[Beams ready]" if bool(vis.get(ch.net_id, {}).get("b", false)) else "[Beams lost - heal to 90%]"
		"e":
			return "Combos: bomb near ice shatters it, Stasis + hits launch a bomb, Boomerang carries bombs, " \
				+ "Hookshot to a bomb vaults, to ice perches, to a frozen enemy pulls."
	return ""


# ------------------------------------------------------------ the shield ---

static func shield_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var st := state(ch)
	var now := ch.world.time
	var dur := Effects.num(e.get("duration"), ctx, 1.25)
	st.shield_to = now + dur
	st.parry_to = now + Effects.num(e.get("parry"), ctx, 0.3)
	st.guard = clampf(Effects.num(e.get("guard"), ctx, 0.3), 0.0, 0.95)
	st.refund = Effects.num(e.get("refund"), ctx, 0.6)
	st.arc = Effects.num(e.get("arc"), ctx, 140.0)
	st.refunded = false
	st.parried = {}
	ch.add_status({"type": "buff", "id": SHIELD, "time": dur, "add": {}, "anim_set": "shield",
		"mult": {"move_speed": 1.0 - clampf(Effects.num(e.get("slow"), ctx, 0.35), 0.0, 0.9)}}, ch, SHIELD)
	ch.track_aim = true
	ch.aim_point = ctx.get("pos", ch.global_position)
	ch.face(ch.aim_point)
	ch.cancel_attack_windup(true)
	sfx(ch, "shield_up")
	_send_state(ch, st)


static func lower_shield(ch: Champion) -> void:
	if ch == null:
		return
	var st := state(ch)
	if float(st.shield_to) > 0.0:
		ch.remove_status_id(SHIELD, ch)
		_shield_down(ch, st)


static func _shield_down(ch: Champion, st: Dictionary) -> void:
	st.shield_to = 0.0
	st.parry_to = 0.0
	if ch.charging == null:
		ch.track_aim = false
	_send_state(ch, st)


## Host: Link died (a passive "death" trigger). Everything in progress stops; Stasis still ends normally,
## so it is released right away.
static func reset(ch: Champion) -> void:
	if ch == null:
		return
	var st := state(ch)
	_end_focus(ch, st, true)
	st.focused = false
	st.plunge = {}
	st.zip = {}
	st.step = {}
	st.rings = []
	st.flights = []
	_unperch(ch, st, false)
	_shield_down(ch, st)
	ch.track_aim = false
	ch.world.fx("lift", {"v": ch.net_id, "h": 0.0})
	for id in st.stasis.keys():
		var u = ch.world.entities.get(int(id))
		var info: Dictionary = st.stasis[id]
		st.stasis.erase(id)
		if u is Unit:
			_release(ch, st, u, info)


static func bash_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var r := Effects.num(e.get("radius"), ctx, 200.0)
	var amt := Effects.num(e.get("amount"), ctx, 40.0)
	var c := Effects.sub(ctx, {"origin": ch.global_position, "aoe": true})
	var extra := [{"type": "knockback", "distance": Effects.num(e.get("knockback"), ctx, 80.0), "duration": 0.15, "from": "origin"},
		{"type": "slow", "amount": Effects.num(e.get("slow"), ctx, 0.3), "duration": Effects.num(e.get("slow_time"), ctx, 1.0)}]
	var hit := []
	for u in _cone(ch, ch.global_position, dir, r, Effects.num(e.get("angle"), ctx, 120.0)):
		_damage(u, amt, "physical", c, "none", extra, {"impact": "contact_big"})
		hit.append(u.net_id)
	lower_shield(ch)
	sfx(ch, "bash")
	if not hit.is_empty():
		hit.append(ch.net_id)
		_hitstop(ch, hit, 0.08, dir, 5.0)


## Where a hit on Link comes from: the ability's origin, else the attacker (INF: no direction).
static func _hit_from(ch: Champion, src, hit: Dictionary) -> Vector2:
	var f = hit.get("from")
	if f is Vector2 and f.distance_to(ch.global_position) >= 15.0 and not hit.get("attack", false):
		return f
	if is_instance_valid(src) and src is Node2D:
		return src.global_position
	return Vector2.INF


static func incoming_damage(u: Unit, src, amount: float, dtype: String, hit: Dictionary) -> float:
	var ch := u as Champion
	var st = _s.get(ch.net_id)
	if st == null or ch.world.time >= float(st.shield_to) or dtype == "true" or hit.get("dot", false):
		return amount
	var from := _hit_from(ch, src, hit)
	if not from.is_finite() or not _frontal(ch, st, from):
		return amount
	var ult := str(hit.get("ability", "")) == "r"
	if ch.world.time < float(st.parry_to) and not ult:
		# Perfect Parry: nothing gets through; melee attackers and close casters are staggered.
		_parried(ch, st, src, "parry")
		if src is Unit and src != ch and not src.is_structure:
			var melee: bool = hit.get("attack", false) and not src.attack_def.get("ranged", false)
			var close: bool = not hit.get("attack", false) and src.global_position.distance_to(ch.global_position) <= num(ch, "shield", "melee_range", 400.0)
			if melee or close:
				_stagger(ch, src)
		return 0.0
	# Normal guard: less damage from the front.
	if ch.world.time - float(st.blocked_t) > 0.15:
		st.blocked_t = ch.world.time
		ch.world.fx("link_vfx", {"k": "block", "p": ch.global_position, "a": ch.face_angle, "v": ch.net_id})
		sfx(ch, "block")
	return amount * (1.0 - float(st.guard))


## Enemy crowd control from the front during a Perfect Parry doesn't land (ultimates still do).
static func incoming_status(u: Unit, s: Dictionary, src) -> bool:
	var ch := u as Champion
	var st = _s.get(ch.net_id)
	if st == null or ch.world.time >= float(st.parry_to) or str(s.get("src_slot", "")) == "r":
		return true
	if not (src is Node2D) or not _frontal(ch, st, src.global_position):
		return true
	_parried(ch, st, src, "parry")
	return false


## A projectile reaching Link during a Perfect Parry from the front: reflected back at its thrower (or the
## nearest enemy champion ahead), or blocked if it can't be reflected (kit-scripted shots, turret shots,
## "reflectable": false). Ultimates pass through to the guard.
static func intercept(u: Unit, p: Projectile) -> bool:
	var ch := u as Champion
	var st = _s.get(ch.net_id)
	if st == null or ch.world.time >= float(st.parry_to) or p.done:
		return false
	var back := -p.dir
	if back.length() < 0.1 or absf(Vector2.from_angle(ch.face_angle).angle_to(back)) > deg_to_rad(float(st.arc)) * 0.5:
		return false
	if p.mode == "ability" and str(p.ctx.get("src_slot", "")) == "r":
		return false
	var thrower := p.thrower()
	var ok := p.reflectable and not p.swept_hit.is_valid() and bool(p.effect.get("parry", true)) \
		and not (thrower != null and thrower.is_structure)
	if ok:
		var aim := back
		if thrower != null and not thrower.dead and thrower.team != ch.team:
			aim = thrower.global_position - p.global_position
		else:
			var t := ch.world.nearest_enemy(ch.global_position + back * 400.0, ch.team, 700.0, true)
			if t != null:
				aim = t.global_position - p.global_position
		p.reflect(ch, aim)
		_parried(ch, st, thrower, "reflect")
	else:
		_parried(ch, st, thrower, "parry")
		if p.mode == "attack":
			p.done = true
			ch.world.despawn(p)
		elif not p.swept_hit.is_valid():
			p._finish()
	return true


## The parry's payoff: hit-stop, sparks, sound; against champions and large monsters also Counter (the
## next Q strike is instant and stronger) and part of the W cooldown back (once per shield).
static func _parried(ch: Champion, st: Dictionary, src, how: String) -> void:
	var w := ch.world
	var key: int = src.net_id if src is Unit else 0
	var first: bool = st.parried.is_empty()
	if w.time - float(st.parried.get(key, -9.0)) < 0.25:
		return
	st.parried[key] = w.time
	ch.play_clip("deflect" if how == "reflect" else "parry", 0.0)
	var ids := [ch.net_id]
	if src is Unit:
		ids.append(src.net_id)
	w.fx("hitstop", {"v": ids, "d": 0.12, "p": ch.global_position})
	w.fx("link_vfx", {"k": "parry", "p": ch.global_position, "a": ch.face_angle, "v": ch.net_id, "first": first})
	w.fx("screen_flash", {"v": ch.net_id, "color": Color(1.0, 0.92, 0.6, 0.35), "d": 0.12})
	sfx(ch, "reflect" if how == "reflect" else "parry")
	var worthy: bool = src is Champion or (src is Monster and (src.large or src.epic))
	if worthy:
		ch.add_status({"type": "buff", "id": COUNTER, "time": num(ch, "shield", "counter", 2.0), "add": {}, "mult": {}}, ch, COUNTER)
		if not bool(st.refunded):
			st.refunded = true
			st.refund_due = true


static func _stagger(ch: Champion, src: Unit) -> void:
	if src.forced != null and src.forced.dash:
		# A dash into the shield ends there.
		src.forced = null
		src.velocity = Vector2.ZERO
	var ctx := _ctx(ch, "w", "Perfect Parry")
	ctx.target = src
	Effects.run([{"type": "stun", "duration": num(ch, "shield", "stagger", 0.5)},
		{"type": "knockback", "distance": num(ch, "shield", "stagger_push", 60.0), "duration": 0.12, "from": "origin"}], ctx)


# ---------------------------------------------------------------- the sword ---

static func _take_counter(ch: Champion) -> bool:
	if ch.find_status(COUNTER).is_empty():
		return false
	ch.remove_status_id(COUNTER, ch)
	return true


## A strike's step forward ("start_effects" of Q1 / Q2): slides him `distance` over `time` (the windup), so the
## sword lands from the new spot. Not while rooted, pinned, airborne or on a pillar. With "lean" {clip, radius,
## angle, max, max_vertical, bite} his sprite also leans in toward the nearest enemy in the strike's cone, as far
## as the blade (the clip's "sword_tip" socket in its hit frame) needs to bite into its body (cosmetic).
static func step_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var st := state(ch)
	var dist := Effects.num(e.get("distance"), ctx, 60.0)
	var time := maxf(Effects.num(e.get("time"), ctx, 0.12), 0.03)
	var dir := Vector2(ctx.get("dir", Vector2.RIGHT))
	if dist <= 0.0 or int(st.perch) != 0 or ch.forced != null or ch.has_status("pin") or ch.has_status("root"):
		dist = 0.0
	else:
		st.step = {"dir": dir, "left": dist, "speed": dist / time}
	# Jump Strikes and instant Counter strikes don't lean.
	if e.get("lean") is Dictionary and int(st.perch) == 0 and not has(ch, AIR) and not has(ch, COUNTER):
		_strike_lean(ch, dir, dist, time, e.lean, ctx)


static func _strike_lean(ch: Champion, dir: Vector2, step: float, time: float, spec: Dictionary, ctx: Dictionary) -> void:
	if ch.sprite_info == null:
		return
	var list = ch.sprite_info.clips.get(str(spec.get("clip", "")))
	if not (list is Array) or list.is_empty():
		return
	var clip: Dictionary = list[0]
	var at := ch.global_position + dir * step
	var r := Effects.num(spec.get("radius"), ctx, 150.0)
	var half := deg_to_rad(Effects.num(spec.get("angle"), ctx, 130.0)) * 0.5
	var best: Unit = null
	var bd := INF
	for u in ch.world.query(at, r, ch.team):
		var to: Vector2 = u.global_position - at
		if to.length() > u.radius and absf(dir.angle_to(to)) > half:
			continue
		var d := to.length() - (10000.0 if u.is_champion else 0.0)   # champions first
		if d < bd:
			bd = d
			best = u
	if best == null:
		return
	var raw := ch.lean_needed(best, dir, clip, maxi(int(clip.hit), 0), {"max": 100000.0, "bite": float(spec.get("bite", 12.0))})
	var mx := lerpf(float(spec.get("max", 45.0)), float(spec.get("max_vertical", spec.get("max", 45.0))), absf(dir.y))
	var need := clampf(raw - step, 0.0, mx)
	if need >= 1.0:
		ch.world.fx("lunge", {"v": ch.net_id, "x": dir.x * need, "y": dir.y * need, "at": time, "r": minf(time, 0.1),
			"h": 0.1, "b": 0.24, "q": (ch.anim_seq + 1) % 32768})


## Q1 / Q2: a sword cone in front (sized to the blade plus the lean-in), a beam while at high health.
static func strike_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var st := state(ch)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var stage := int(Effects.num(e.get("stage"), ctx, 1.0))
	var amt := Effects.num(e.get("amount"), ctx, 50.0)
	var counter := _take_counter(ch)
	if counter:
		amt *= 1.0 + num(ch, "shield", "counter_bonus", 0.4)
	if _jump_strike(ch, st, ctx, amt):
		return
	var r := Effects.num(e.get("radius"), ctx, 150.0)
	var extra := []
	if e.has("slow"):
		extra.append({"type": "slow", "amount": Effects.num(e.slow, ctx, 0.25), "duration": Effects.num(e.get("slow_time"), ctx, 0.75)})
	var c := Effects.sub(ctx, {"origin": ch.global_position, "aoe": true})
	var feel := {"knock": Effects.num(e.get("knock"), ctx, 10.0), "impact": "contact_big" if counter else str(e.get("impact", "contact"))}
	var hit := [ch.net_id]
	for u in _cone(ch, ch.global_position, dir, r, Effects.num(e.get("angle"), ctx, 130.0)):
		_damage(u, amt, "physical", c, "none", extra, feel)
		hit.append(u.net_id)
	if hit.size() > 1:
		var k := 1.5 if counter else 1.0
		_hitstop(ch, hit, Effects.num(e.get("hitstop"), ctx, 0.07) * k, dir, Effects.num(e.get("punch"), ctx, 4.0) * k)
		sfx(ch, "slash_hit")
	# The sword bats his bomb along the swing.
	for b in bombs_of(ch):
		var to: Vector2 = b.global_position - ch.global_position
		if to.length() <= r + 40.0 and (to.length() < 40.0 or absf(dir.angle_to(to)) <= deg_to_rad(80.0)):
			b.bat(to.normalized() if to.length() > 1.0 else dir, num(ch, "bomb", "bat", 400.0))
			sfx(ch, "bat", b.global_position)
	if bool(st.beam):
		fire_beam(ch, dir)
	sfx(ch, "swing%d" % clampi(stage, 1, 2))


## Q3: the Spin Attack (tapped) or Great Spin (held: the area grows with the charge, knocks back at full charge).
## Each enemy is hit when the blade sweeps past it (the spin clip's blade samples), not all at once.
static func spin_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var st := state(ch)
	var charge := float(ctx.get("charge", 0.0))
	var full := charge >= 0.999
	var amt := Effects.num(e.get("amount"), ctx, 50.0) * Effects.num(e.get("mult"), ctx, 1.4)
	var counter := _take_counter(ch)
	if counter:
		amt *= 1.0 + num(ch, "shield", "counter_bonus", 0.4)
	if _jump_strike(ch, st, ctx, amt / Effects.num(e.get("mult"), ctx, 1.4)):
		return
	var r := Effects.num(e.get("radius"), ctx, 120.0)
	var extra := [{"type": "slow", "amount": Effects.num(e.get("slow"), ctx, 0.25), "duration": Effects.num(e.get("slow_time"), ctx, 1.0)}]
	if full and e.has("knockback"):
		extra.append({"type": "knockback", "distance": Effects.num(e.knockback, ctx, 120.0), "duration": 0.2, "from": "origin", "arc": 30})
	var spin := {"amt": amt, "r": r, "extra": extra, "ctx": Effects.sub(ctx, {"origin": ch.global_position, "aoe": true}),
		"feel": {"knock": Effects.num(e.get("knock"), ctx, 12.0), "impact": "contact_big" if full or counter else "contact"},
		"stop": Effects.num(e.get("hitstop"), ctx, 0.07), "big": false}
	var clip = _spin_clip(ch, full)
	var row := ch.sprite_row(ch.face_angle)
	var w := ch.world
	var cid := ch.net_id
	for u in w.query(ch.global_position, r, ch.team):
		var delay := _blade_pass(ch, clip, row, (u.global_position - ch.global_position).angle())
		if delay <= 0.02:
			_spin_hit(ch, u, spin)
		else:
			# By net id: the enemy (a minion...) may be gone by then.
			var uid: int = u.net_id
			w.schedule(delay, func() -> void: _spin_hit(w.entities.get(cid), w.entities.get(uid), spin))
	for b in bombs_of(ch):
		var to: Vector2 = b.global_position - ch.global_position
		if to.length() <= r + 40.0:
			b.bat(to.normalized() if to.length() > 1.0 else Vector2.from_angle(ch.face_angle), num(ch, "bomb", "bat", 400.0))
	if bool(st.beam):
		# The Spin releases a ring of light instead of a beam.
		var ring_r := num(ch, "beam", "ring_radius", 600.0) + (num(ch, "beam", "ring_full_bonus", 100.0) if full else 0.0)
		st.rings.append({"c": ch.global_position, "r": 0.0, "max": ring_r, "hit": {}, "bombs": {},
			"amount": beam_amount(ch) * num(ch, "beam", "ring_mult", 1.25), "ctx": _ctx(ch, "q", "Master Sword")})
		ch.world.fx("link_vfx", {"k": "beam_ring", "p": ch.global_position, "r": ring_r, "v": ch.net_id})
		sfx(ch, "beam")
	sfx(ch, "great_spin" if full else "spin")


## One enemy meets the spinning blade: it is hurt (unless it got away meanwhile) and freezes for a moment; Link's
## own pose freezes only on the first champion or large monster, so the spin keeps flowing.
static func _spin_hit(ch: Champion, u: Unit, spin: Dictionary) -> void:
	if not is_instance_valid(ch) or ch.dead or not is_instance_valid(u) or u.dead \
			or u.global_position.distance_to(ch.global_position) > float(spin.r) + u.radius + 40.0:
		return
	_damage(u, float(spin.amt), "physical", spin.ctx, "none", spin.extra, spin.feel)
	var ids := [u.net_id]
	if not bool(spin.big) and (u.is_champion or (u is Monster and (u.large or u.epic))):
		spin.big = true
		ids.append(ch.net_id)
	ch.world.fx("hitstop", {"v": ids, "d": float(spin.stop), "p": u.global_position, "s": ch.net_id})
	sfx(ch, "slash_hit", u.global_position)


static func _spin_clip(ch: Champion, full: bool):
	if ch.sprite_info == null:
		return null
	for k in (["spin_full", "spin"] if full else ["spin"]):
		var list = ch.sprite_info.clips.get(k)
		if list is Array and not list.is_empty():
			return list[0]
	return null


## Seconds after a spin clip starts until its blade tip sweeps past world direction `ang` (0 without blade
## samples). The tip ring is drawn as an ellipse (the camera looks down at an angle); normalizing it by its extents
## turns screen angles back into ground directions. The first pass counts.
static func _blade_pass(ch: Champion, clip, row: int, ang: float) -> float:
	if not (clip is Dictionary):
		return 0.0
	var hit := maxf(float(clip.hit), 0.0)
	var end := float(clip.land) if int(clip.land) > int(clip.hit) else float(clip.frames) - 1.0
	var samples: Array = ch.blade_path(clip, row, hit, end)
	if samples.size() < 4:
		return 0.0
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s in samples:
		var tip: Vector3 = s[1]
		lo = lo.min(Vector2(tip.x, tip.y))
		hi = hi.max(Vector2(tip.x, tip.y))
	var cen := (lo + hi) * 0.5
	var ext := ((hi - lo) * 0.5).max(Vector2(1.0, 1.0))
	var best := hit
	var bd := INF
	for s in samples:
		var tip: Vector3 = s[1]
		var d := absf(angle_difference(((Vector2(tip.x, tip.y) - cen) / ext).angle(), ang))
		if d <= 0.3:
			return float(s[0]) / float(clip.fps)
		if d < bd:
			bd = d
			best = float(s[0])
	return best / float(clip.fps)


## A strike cast in the air (his own leap) or from a pillar becomes a Jump Strike: he plunges down where he
## lands (or leaps from the pillar toward the aim first). True if it took the strike over.
static func _jump_strike(ch: Champion, st: Dictionary, ctx: Dictionary, amount: float) -> bool:
	var perched := int(st.perch) != 0
	if not perched and not (has(ch, AIR) and ch.forced != null):
		return false
	st.plunge = {"amount": amount * num(ch, "plunge", "mult", 1.3)}
	if perched:
		var to: Vector2 = Vector2(ctx.get("pos", ch.global_position)) - ch.global_position
		var dist := clampf(to.length(), 60.0, num(ch, "vantage", "leap", 450.0))
		var dir := to.normalized() if to.length() > 1.0 else Vector2.from_angle(ch.face_angle)
		_unperch(ch, st, false)
		leap(ch, dir, dist, "leap", 0.45, 150.0)
	ch.play_clip("plunge", 0.0, true)
	return true


static func beam_amount(ch: Champion) -> float:
	return num(ch, "beam", "amount", 40.0, "q")


## The Master Sword beam: a crescent of light that flies on and stops at the first enemy. It is drawn leaving the
## blade tip (LinkShot eases from there); its path starts close in front of him, so a target right in front of
## the blade (after the strikes' steps) is still hit.
static func fire_beam(ch: Champion, dir: Vector2) -> void:
	var ctx := _ctx(ch, "q", "Master Sword")
	ctx.dir = dir
	spawn_shot(ch, "beam", ch.global_position + dir * 50.0, dir, num(ch, "beam", "range", 650.0), num(ch, "beam", "speed", 1700.0),
		beam_amount(ch), "magic", ctx)
	sfx(ch, "beam")


## The Spin's ring of light: grows outward, hitting each enemy once and setting off his bombs.
static func _tick_rings(ch: Champion, st: Dictionary, delta: float) -> void:
	if (st.rings as Array).is_empty():
		return
	for ring in st.rings.duplicate():
		ring.r = minf(float(ring.r) + 1800.0 * delta, float(ring.max))
		for u in ch.world.query(ring.c, ring.r, ch.team):
			if ring.hit.has(u.net_id):
				continue
			ring.hit[u.net_id] = true
			_damage(u, float(ring.amount), "magic", Effects.sub(ring.ctx, {"origin": ring.c, "aoe": true}), "spark")
		for b in bombs_of(ch):
			if not ring.bombs.has(b.net_id) and b.global_position.distance_to(ring.c) <= float(ring.r):
				ring.bombs[b.net_id] = true
				b.light_touch((b.global_position - Vector2(ring.c)).normalized())
		if float(ring.r) >= float(ring.max):
			st.rings.erase(ring)


# ------------------------------------------------------------- leaps & air ---

## Host: one of Link's own leaps (Bomb Jump, vault, perch leap, hop): a dash over terrain with an arc, during
## which a Q strike becomes a Jump Strike and drawing the bow holds him in the air.
static func leap(ch: Champion, dir: Vector2, dist: float, how: String, air := 0.55, height := 160.0, clip := "bomb_launch") -> void:
	if ch.dead or ch.has_status("pin") or ch.has_status("stasis"):
		return
	var st := state(ch)
	if int(st.perch) != 0:
		_unperch(ch, st, false)
	var c := _ctx(ch, "e", "Leap")
	c.dir = dir
	ch.start_dash(dir, maxf(dist, 1.0), maxf(dist, 1.0) / air, {"phase_terrain": true, "on_end": [{"type": "link_land", "via": how}]}, c)
	ch.add_status({"type": "buff", "id": AIR, "time": air + 1.5, "add": {}, "mult": {}, "hidden": true}, ch, AIR)
	ch.world.fx("arc", {"v": ch.net_id, "d": air, "h": height, "from_current": true})
	if clip != "":
		ch.play_clip(clip, 0.0, true)
	ch.world.fx("link_vfx", {"k": "launch", "p": ch.global_position, "v": ch.net_id})


static func land_effect(_e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var st := state(ch)
	ch.remove_status_id(AIR, ch)
	_end_focus(ch, st, true)
	# Coming down from bullet time: a proper landing (knees bend, the bow comes down).
	var focused := bool(st.focused)
	st.focused = false
	if focused and not ch.dead and ch.sprite_info != null and ch.sprite_info.clips.has("land"):
		ch.play_clip("land", 0.0, true)
	var zip: Dictionary = st.zip
	st.zip = {}
	if not zip.is_empty():
		var o = ch.world.entities.get(int(zip.get("id", 0)))
		match str(zip.get("kind", "")):
			"pillar":
				if o is LinkPillar and not o.dead:
					_perch(ch, st, o)
			"bomb":
				if o is LinkBomb and not o.done:
					# Hookshot to a bomb: it goes off under him and vaults him onward (no self-damage).
					o.explode(true)
					leap(ch, Vector2(zip.get("dir", Vector2.RIGHT)), num(ch, "bomb", "vault", 500.0), "vault", 0.55, 190.0)
					sfx(ch, "launch")
					return
	if not (st.plunge as Dictionary).is_empty():
		_plunge(ch, st)
	elif int(st.perch) == 0:
		ch.world.fx("link_vfx", {"k": "dust", "p": ch.global_position, "v": ch.net_id})
		sfx(ch, "land")


static func _plunge(ch: Champion, st: Dictionary) -> void:
	var p: Dictionary = st.plunge
	st.plunge = {}
	var r := num(ch, "plunge", "radius", 275.0)
	var c := _ctx(ch, "q", "Jump Strike")
	c.aoe = true
	var extra := [{"type": "slow", "amount": num(ch, "plunge", "slow", 0.3), "duration": num(ch, "plunge", "slow_time", 1.0)}]
	var hit := [ch.net_id]
	for u in ch.world.query(ch.global_position, r, ch.team):
		_damage(u, float(p.amount), "physical", c, "none", extra, {"knock": 10.0, "impact": "contact_big"})
		hit.append(u.net_id)
	if hit.size() > 1:
		_hitstop(ch, hit, 0.09, Vector2.DOWN, 6.0)
	for b in bombs_of(ch):
		if b.global_position.distance_to(ch.global_position) <= r:
			b.bat((b.global_position - ch.global_position).normalized(), num(ch, "bomb", "bat", 400.0))
	if bool(st.beam):
		st.rings.append({"c": ch.global_position, "r": 0.0, "max": num(ch, "beam", "ring_radius", 600.0), "hit": {}, "bombs": {},
			"amount": beam_amount(ch), "ctx": _ctx(ch, "q", "Master Sword")})
		ch.world.fx("link_vfx", {"k": "beam_ring", "p": ch.global_position, "r": num(ch, "beam", "ring_radius", 600.0), "v": ch.net_id})
	ch.world.fx("link_vfx", {"k": "plunge", "p": ch.global_position, "r": r, "v": ch.net_id})
	sfx(ch, "plunge")


# ----------------------------------------------------------------- Vantage ---

static func _perch(ch: Champion, st: Dictionary, p) -> void:
	if ch.dead:
		return
	st.perch = p.net_id
	st.reveal_t = 0.0
	ch.global_position = p.global_position + PERCH_SORT
	ch.path = PackedVector2Array()
	ch.move_goal = null
	ch.velocity = Vector2.ZERO
	ch.add_status({"type": "buff", "id": PERCH, "time": 600.0, "anim_set": "perch",
		"add": {"vision": num(ch, "vantage", "vision", 200.0), "phase_walls": 1.0}, "mult": {}}, ch, PERCH)
	ch.recompute_stats()   # walls stop pushing him right away (phase_walls), not from the next frame
	# His feet (the sprite's offset below his position) go onto the pillar's top face.
	var feet: float = ch.sprite_info.offset.y if ch.sprite_info != null else 0.0
	ch.world.fx("lift", {"v": ch.net_id, "h": p.top() + feet})
	ch.world.fx("link_vfx", {"k": "dust", "p": ch.global_position + Vector2(0, -p.top()), "v": ch.net_id})
	sfx(ch, "perch")
	_send_state(ch, st)


static func _unperch(ch: Champion, st: Dictionary, fall := true) -> void:
	if int(st.perch) == 0:
		return
	st.perch = 0
	ch.remove_status_id(PERCH, ch)
	ch.world.fx("lift", {"v": ch.net_id, "h": 0.0})
	if fall:
		# Dropping down (the ice broke): onto the nearest open ground. Leaps off it start from the top instead.
		ch.world.fx("arc", {"v": ch.net_id, "d": 0.3, "h": 20.0, "from_current": true})
		if not ch.dead and ch.world.map.blocked_at(ch.global_position, ch.pathing_radius()):
			ch.global_position = ch.world.map.nearest_open(ch.global_position)
	_send_state(ch, st)


static func _tick_perch(ch: Champion, st: Dictionary, delta: float) -> void:
	if int(st.perch) == 0:
		# River ice is low enough to step onto: walking into it climbs up.
		if ch.forced == null and not ch.dead and ch.velocity.length() > 10.0:
			for p in pillars_of(ch):
				if p.river and not p.rising() and p.global_position.distance_to(ch.global_position) <= p.half * 1.42 + ch.pathing_radius() + 12.0 \
						and ch.velocity.normalized().dot((p.global_position - ch.global_position).normalized()) > 0.6:
					_perch(ch, st, p)
					break
		return
	var p = ch.world.entities.get(int(st.perch))
	if not (p is LinkPillar) or p.dead or ch.dead:
		_unperch(ch, st)
		return
	if ch.forced != null or ch.global_position.distance_to(p.global_position) > p.half + 20.0:
		_unperch(ch, st, false)   # knocked off, or gone (Flash, recall)
		return
	# Moving (or chasing something out of reach) hops off toward it.
	var goal = null
	if ch.move_dir != Vector2.ZERO:
		goal = ch.global_position + ch.move_dir * 200.0
	elif ch.move_goal is Vector2 and Vector2(ch.move_goal).distance_to(p.global_position) > p.half:
		goal = ch.move_goal
	elif is_instance_valid(ch.attack_target) and not ch.attack_target.dead \
			and ch.global_position.distance_to(ch.attack_target.global_position) > ch.attack_reach(ch.attack_target):
		goal = ch.attack_target.global_position
	if goal != null and ch.can_move() and ch.casting == null and ch.charging == null:
		var to: Vector2 = Vector2(goal) - ch.global_position
		var dir := to.normalized() if to.length() > 1.0 else Vector2.from_angle(ch.face_angle)
		leap(ch, dir, p.half + ch.pathing_radius() + 50.0, "hop", 0.3, 40.0, "")
		return
	ch.global_position = p.global_position + PERCH_SORT
	ch.velocity = Vector2.ZERO
	# Lookout: enemies around are revealed (also in brush).
	st.reveal_t = float(st.reveal_t) - delta
	if float(st.reveal_t) <= 0.0:
		st.reveal_t = 0.25
		var rr := num(ch, "vantage", "reveal", 900.0)
		for u in ch.world.units:
			if u.team != ch.team and u.is_champion and not u.dead and u.global_position.distance_to(ch.global_position) <= rr:
				u.add_status({"type": "reveal", "time": 0.5, "team": ch.team}, ch, "link_vantage")


# --------------------------------------------------------------- gadgets ---

static func bomb_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	for old in bombs_of(ch):
		old.explode()
	var to: Vector2 = ch.world.map.clamp_inside(ctx.get("pos", ch.global_position))
	var dir := (to - ch.global_position).normalized() if to.distance_to(ch.global_position) > 1.0 else Vector2.from_angle(ch.face_angle)
	# It leaves his hand: the lob starts under the hand, at the hand's height (the bomb drawn centered on it).
	var hand := clip_socket(ch, "bomb_throw", "hand_item", dir, Vector2(dir.x * 24.0, -36.0))
	var b: LinkBomb = ch.world.spawn("link_bomb", {"pos": ch.global_position + Vector2(hand.x, 0.0), "to": to,
		"h0": -hand.y - LinkBomb.RADIUS * 0.6, "team": ch.team, "owner": ch.net_id, "char": ch.char_id})
	b.init_server(e, ctx)
	b.fuse = Effects.num(e.get("fuse"), ctx, 8.0)
	sfx(ch, "bomb_throw")


## Where socket `sock` is, relative to Link's position, in the hit frame of `clip_name` drawn facing `dir`: the spot
## a gadget leaves his hand. `fallback` without sockets.
static func clip_socket(ch: Champion, clip_name: String, sock: String, dir: Vector2, fallback: Vector2) -> Vector2:
	if ch.sprite_info == null:
		return fallback
	var list = ch.sprite_info.clips.get(clip_name)
	if not (list is Array) or list.is_empty():
		return fallback
	var clip: Dictionary = list[0]
	var o := ch.socket_offset(clip, maxi(int(clip.hit), 0), ch.sprite_row(dir.angle()), sock)
	return Vector2(o.x, o.y) if o != Vector3.INF else fallback


static func detonate_effect(ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	sfx(ch, "detonate", null, true)
	for b in bombs_of(ch):
		b.explode()


## Host: his bomb goes off at `pos`. Enemies take the blast and are knocked away (stunned against terrain,
## walls or ice); enemy traps are destroyed and wards hit once; his ice pillars shatter into a cone of shards;
## if Link stands in it he is launched (Bomb Jump: costs health unless he guards toward it - Shield Jump).
## `vault`: set off by his Hookshot arriving (he is launched onward by LinkKit instead).
static func bomb_blast(ch: Champion, pos: Vector2, e: Dictionary, ctx: Dictionary, _bomb = null, vault := false) -> void:
	var w := ch.world
	var r := Effects.num(e.get("radius"), ctx, 275.0)
	var c := Effects.sub(ctx, {"pos": pos, "origin": pos, "aoe": true, "src_slot": "e"})
	var extra := [{"type": "knockback", "distance": Effects.num(e.get("knockback"), ctx, 150.0), "duration": 0.25, "from": "origin", "arc": 40,
		"on_wall": [{"type": "stun", "duration": Effects.num(e.get("wall_stun"), ctx, 0.5)},
			{"type": "text", "text": "Slammed!", "color": "#9fe3ff", "size": 18}]}]
	var amt := Effects.num(e.get("amount"), ctx, 70.0)
	var hit := []
	for u in w.query(pos, r, ch.team):
		_damage(u, amt, "magic", c, "burst", extra)
		hit.append(u.net_id)
	if not hit.is_empty():
		w.fx("hitstop", {"v": hit, "d": 0.06, "p": pos})
	for u in w.query(pos, r, ch.team, "enemies", false, true):
		if u.is_ward and not u.dead:
			u.take_damage(1.0, ch, "true", {"attack": true, "proc": true})
	for z in w.entities.values():
		if z is Zone and z.trap and z.team != ch.team and z.global_position.distance_to(pos) <= r + z.radius * 0.5:
			w.despawn(z)
	for p in pillars_of(ch):
		if p.global_position.distance_to(pos) <= r + p.half:
			var away: Vector2 = p.global_position - pos
			p.shatter(away.normalized() if away.length() > 1.0 else Vector2.from_angle(ch.face_angle), 60.0, 5)
	if not vault and not ch.dead and ch.global_position.distance_to(pos) <= r + ch.radius * 0.5:
		var away := ch.global_position - pos
		if away.length() < 5.0:
			away = Vector2.from_angle(ch.face_angle)
		var st := state(ch)
		var shielded := ch.world.time < float(st.shield_to) and _frontal(ch, st, pos)
		var dist := num(ch, "bomb", "jump", 450.0) * (num(ch, "bomb", "shield_jump", 1.3) if shielded else 1.0)
		if shielded:
			sfx(ch, "shield_jump")
		else:
			ch.hp = maxf(ch.hp * (1.0 - num(ch, "bomb", "jump_cost", 0.04)), 1.0)
			ch.flash = 0.12
		leap(ch, away.normalized(), dist, "bomb")
		sfx(ch, "launch")
	w.fx("link_vfx", {"k": "bomb_blast", "p": pos, "r": r, "v": ch.net_id})
	sfx(ch, "bomb_blast", pos)
	var ab = ch.def.abilities.e.get("variants", {}).get("bomb")
	if ab is Dictionary and int(ch.ranks.get("e", 0)) > 0:
		ch.set_variant_cooldown("e", "bomb", ch.ability_cooldown(ab))


static func boomerang_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var b: LinkBoomerang = ch.world.spawn("link_boomerang", {"pos": ch.global_position + dir * 30.0, "team": ch.team, "owner": ch.net_id,
		"char": ch.char_id})
	b.init_server(ch, e, ctx, dir)
	sfx(ch, "boomerang")


static func hookshot_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var h: LinkHookshot = ch.world.spawn("link_hookshot", {"pos": ch.global_position + dir * 30.0, "dir": dir, "team": ch.team,
		"owner": ch.net_id, "char": ch.char_id})
	h.init_server(ch, e, ctx, dir)
	sfx(ch, "hookshot")


## Host: the Hookshot latched onto something; Link is pulled there (`kind`: wall, pillar, bomb or unit).
static func zip_to(ch: Champion, to: Vector2, kind: String, target_id: int, speed: float, stop_short: float) -> void:
	var st := state(ch)
	var d := to - ch.global_position
	var dist := maxf(d.length() - stop_short, 0.0)
	var dir := d.normalized() if d.length() > 1.0 else Vector2.from_angle(ch.face_angle)
	st.zip = {"kind": kind, "id": target_id, "dir": dir}
	leap(ch, dir, maxf(dist, 1.0), "zip", maxf(dist, 1.0) / speed, minf(30.0 + dist * 0.05, 70.0), "hookshot_zip")
	sfx(ch, "zip")


static func cryonis_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var w := ch.world
	var pos: Vector2 = w.map.clamp_inside(ctx.get("pos", ch.global_position))
	# Cast on one of his own pillars: it shatters into a ring of shards (part of the cooldown back).
	for p in pillars_of(ch):
		if p.contains(pos, 12.0):
			p.shatter(Vector2.RIGHT, 360.0, 8)
			var v := "cryonis"
			if ch.banks.has("e") and ch.banks.e.has(v):
				ch.banks.e[v] = float(ch.banks.e[v]) * (1.0 - Effects.num(e.get("shatter_refund"), ctx, 0.5))
				ch._sync_select_cd("e")
			return
	var mine := pillars_of(ch)
	var cap := int(Effects.num(e.get("max"), ctx, 2.0))
	while mine.size() >= cap and not mine.is_empty():
		mine.pop_front().die(null)
	if w.map.is_wall(pos):
		pos = w.map.nearest_open(pos)
	var river := _in_river(w, pos)
	var size := Effects.num(e.get("size"), ctx, 55.0) * (Effects.num(e.get("river_mult"), ctx, 1.4) if river else 1.0)
	var dur := Effects.num(e.get("river_duration") if river else e.get("duration"), ctx, 9.0 if river else 6.0)
	var p: LinkPillar = w.spawn("link_pillar", {"pos": pos, "team": ch.team, "owner": ch.net_id, "char": ch.char_id, "river": river,
		"half": size, "color": LinkVisuals.COL_ICE})
	p.init_pillar(ch, e, ctx, dur)
	w.fx("link_vfx", {"k": "slate_ray", "p": ch.global_position, "to": pos, "v": ch.net_id})
	sfx(ch, "cryonis", pos)


static func _in_river(w: World, pos: Vector2) -> bool:
	for poly in w.map.rivers:
		if Geometry2D.is_point_in_polygon(pos, poly):
			return true
	return false


## Host: a pillar rose under Link himself: he rides it up (Vantage).
static func ride_pillar(ch: Champion, p) -> void:
	var st := state(ch)
	if ch.forced != null or ch.has_status("stasis"):
		return
	_perch(ch, st, p)


## Stasis: a fast lock-on beam. The first enemy, or his bomb or ice pillar, on the line is frozen in time.
static func stasis_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var w := ch.world
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var from := ch.global_position
	var rng := Effects.num(e.get("range"), ctx, 800.0)
	rng = minf(rng, w.map.wall_distance(from, dir, rng))
	var end := from + dir * rng
	var best = null
	var best_d := INF
	for u in w.query_line(from, end, 40.0, ch.team):
		var d: float = (u.global_position - from).dot(dir)
		if d < best_d:
			best_d = d
			best = u
	for b in bombs_of(ch):
		var d: float = (b.global_position - from).dot(dir)
		if d >= 0.0 and d < best_d and Geometry2D.get_closest_point_to_segment(b.global_position, from, end).distance_to(b.global_position) <= 50.0:
			best_d = d
			best = b
	for p in pillars_of(ch):
		var d: float = (p.global_position - from).dot(dir)
		if d >= 0.0 and d < best_d and Geometry2D.get_closest_point_to_segment(p.global_position, from, end).distance_to(p.global_position) <= p.half + 10.0:
			best_d = d
			best = p
	if best == null:
		w.fx("link_vfx", {"k": "stasis_lock", "p": from, "to": end, "v": ch.net_id})
		sfx(ch, "stasis_miss")
		return
	w.fx("link_vfx", {"k": "stasis_lock", "p": from, "to": best.global_position, "v": ch.net_id})
	sfx(ch, "stasis", best.global_position)
	var obj := Effects.num(e.get("object"), ctx, 3.0)
	if best is LinkBomb:
		best.freeze(obj)
		return
	if best is LinkPillar:
		best.frozen_until = w.time + obj
		var pid: int = best.net_id
		w.fx("link_stasis", {"t": pid, "u": w.time + obj, "x": 0.0, "y": 0.0, "n": 0.0})
		# By id: the pillar may be gone by then (a lambda holding a freed object makes Godot complain).
		w.schedule(obj, func(): if w.entities.has(pid): w.fx("link_stasis", {"t": pid, "e": true}))
		return
	var u: Unit = best
	var dur := Effects.num(e.get("duration"), ctx, 1.25)
	if u is Minion or u is Summon or (u is Monster and not u.large and not u.epic):
		dur = Effects.num(e.get("minion"), ctx, 2.5)
	elif u is Monster:
		dur = Effects.num(e.get("epic") if u.epic else e.get("large"), ctx, 0.75 if u.epic else 1.5)
	var c := Effects.sub(ctx, {"target": u, "pos": u.global_position})
	Effects.run([{"type": "pin", "duration": dur}], c)
	if u.find_status("pin", ch).is_empty():
		return   # spell shield, unstoppable...
	var info := {"until": w.time + float(u.find_status("pin", ch).time), "x": 0.0, "y": 0.0, "total": 0.0, "e": e, "ctx": ctx,
		"sent_t": -1.0, "sent_n": 0.0}
	state(ch).stasis[u.net_id] = info
	u.damage_watchers["link_stasis"] = func(v: Unit, src, dealt: float, _dt: String, hit: Dictionary) -> void: _stasis_hit(info, v, src, dealt, hit)
	w.fx("link_stasis", {"t": u.net_id, "u": info.until, "x": 0.0, "y": 0.0, "n": 0.0})


## Every hit on a target in Stasis adds momentum along the hit's direction.
static func _stasis_hit(info: Dictionary, v: Unit, src, dealt: float, hit: Dictionary) -> void:
	var d := Vector2.ZERO
	var f = hit.get("from")
	if f is Vector2 and v.global_position.distance_to(f) > 5.0:
		d = (v.global_position - f).normalized()
	elif src is Node2D and src.global_position.distance_to(v.global_position) > 1.0:
		d = (v.global_position - src.global_position).normalized()
	elif hit.has("dir"):
		d = Vector2.from_angle(float(hit.dir))
	info.x = float(info.x) + d.x * dealt
	info.y = float(info.y) + d.y * dealt
	info.total = float(info.total) + dealt


static func _tick_stasis(ch: Champion, st: Dictionary, _delta: float) -> void:
	if (st.stasis as Dictionary).is_empty():
		return
	var w := ch.world
	for id in st.stasis.keys():
		var info: Dictionary = st.stasis[id]
		var u = w.entities.get(int(id))
		if not (u is Unit) or u.dead:
			st.stasis.erase(id)
			w.fx("link_stasis", {"t": int(id), "e": true})
			continue
		if u.find_status("pin", ch).is_empty() or w.time >= float(info.until) + 0.05:
			st.stasis.erase(id)
			_release(ch, st, u, info)
			continue
		if float(info.total) != float(info.sent_n) and w.time - float(info.sent_t) >= 0.1:
			info.sent_t = w.time
			info.sent_n = info.total
			w.fx("link_stasis", {"t": u.net_id, "u": info.until, "x": info.x, "y": info.y, "n": info.total})


## Stasis ends (or is cleansed): the stored momentum launches the target; slamming into terrain, a wall, ice or
## another enemy champion stuns and hurts (both champions).
static func _release(ch: Champion, st: Dictionary, u: Unit, info: Dictionary) -> void:
	var w := ch.world
	u.damage_watchers.erase("link_stasis")
	w.fx("link_stasis", {"t": u.net_id, "e": true})
	var total := float(info.total)
	var energy := Vector2(float(info.x), float(info.y))
	if total < 1.0 or u.dead:
		return
	var e: Dictionary = info.e
	var ctx: Dictionary = info.ctx
	var dist := minf(total * Effects.num(e.get("per_damage"), ctx, 1.2), Effects.num(e.get("max_distance"), ctx, 650.0))
	var dir := energy.normalized() if energy.length() > 1.0 else Vector2.from_angle(ch.face_angle)
	var c := Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": u.global_position - dir * 10.0})
	var impact := [{"type": "stun", "duration": Effects.num(e.get("stun"), ctx, 0.75)},
		{"type": "damage", "amount": Effects.num(e.get("impact"), ctx, 60.0), "damage_type": "magic", "vfx": "burst"}]
	Effects.run([{"type": "damage", "amount": Effects.num(e.get("amount"), ctx, 30.0) + total * Effects.num(e.get("stored"), ctx, 0.15),
		"damage_type": "magic", "vfx": "burst"}], c)
	if not u.dead and dist > 20.0:
		var dur := clampf(dist / 1400.0, 0.15, 0.5)
		Effects.run([{"type": "knockback", "distance": dist, "duration": dur, "from": "origin", "arc": 50, "on_wall": impact}], c)
		if u.forced != null:
			st.flights.append({"u": u.net_id, "until": w.time + dur, "f": u.forced, "impact": impact, "ctx": ctx})
	w.fx("link_vfx", {"k": "stasis_release", "p": u.global_position, "a": dir.angle(), "v": ch.net_id})
	sfx(ch, "stasis_release", u.global_position)


## A champion launched out of Stasis that flies into another enemy champion: both are stunned and hurt.
static func _tick_flights(ch: Champion, st: Dictionary) -> void:
	if (st.flights as Array).is_empty():
		return
	var w := ch.world
	for f in st.flights.duplicate():
		var u = w.entities.get(int(f.u))
		if not (u is Unit) or u.dead or w.time > float(f.until) or not is_same(u.forced, f.f):
			st.flights.erase(f)
			continue
		for o in w.query(u.global_position, u.radius + 50.0, ch.team):
			if o == u or not o.is_champion:
				continue
			st.flights.erase(f)
			u.forced = null
			u.velocity = Vector2.ZERO
			for v in [u, o]:
				Effects.run(f.impact, Effects.sub(f.ctx, {"target": v, "pos": v.global_position, "origin": u.global_position}))
			w.fx("link_vfx", {"k": "stasis_release", "p": o.global_position, "a": 0.0, "v": ch.net_id})
			break


static func _stasis_fx(w: World, d: Dictionary) -> void:
	_check_world()
	LinkVisuals.node(w)   # the node that draws the chains and the energy arrow
	var id := int(d.get("t", 0))
	if d.get("e", false):
		stasis.erase(id)
	else:
		stasis[id] = {"until": float(d.get("u", 0.0)), "x": float(d.get("x", 0.0)), "y": float(d.get("y", 0.0)), "total": float(d.get("n", 0.0))}


static func fairy_effect(ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	ch.world.fx("link_vfx", {"k": "fairy", "p": ch.global_position, "v": ch.net_id, "d": 3.0})
	sfx(ch, "fairy")


# -------------------------------------------------------------- Light Arrow ---

## The Light Arrow's damage for this draw: `min_mult` at the minimum charge up to the full amount.
static func _arrow_amount(ch: Champion, e: Dictionary, ctx: Dictionary) -> float:
	var charge := float(ctx.get("charge", 1.0))
	var spec = ch.def.abilities.r.get("charge", {})
	var min_frac := 0.0
	if spec is Dictionary:
		min_frac = clampf(float(spec.get("min", 0.4)) / maxf(float(spec.get("max", 1.5)), 0.05), 0.0, 0.99)
	var k := clampf((charge - min_frac) / (1.0 - min_frac), 0.0, 1.0)
	return Effects.num(e.get("amount"), ctx, 200.0) * lerpf(Effects.num(e.get("min_mult"), ctx, 0.6), 1.0, k)


## The health fraction below which a fully drawn arrow executes a champion (0 if not fully drawn).
static func _arrow_execute(e: Dictionary, ctx: Dictionary) -> float:
	return Effects.num(e.get("execute"), ctx, 0.0) if float(ctx.get("charge", 0.0)) >= 0.999 else 0.0


## A fully drawn Light Arrow: a champion it left below `frac` of its health dies.
static func try_execute(ch: Champion, u: Unit, frac: float, ctx: Dictionary) -> void:
	if frac <= 0.0 or not is_instance_valid(u) or u.dead or not u.is_champion or u.hp > u.stats.max_hp * frac:
		return
	u.take_damage(u.hp + 1.0, ch, "true", {"raw": true, "ability": "r", "vfx": "none"})
	ch.world.fx("link_vfx", {"k": "execute", "p": u.global_position, "v": ch.net_id})
	ch.world.fx("hitstop", {"v": [u.net_id, ch.net_id], "d": 0.16, "p": u.global_position, "s": ch.net_id})
	sfx(ch, "arrow_hit", u.global_position)


static func arrow_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var k := clampf(float(ctx.get("charge", 1.0)), 0.0, 1.0)
	var amt := _arrow_amount(ch, e, ctx)
	var rng := float(ctx.get("range", 1500.0))
	var a := spawn_shot(ch, "arrow", ch.global_position + dir * 50.0, dir, rng, Effects.num(e.get("speed"), ctx, 3000.0), amt, str(e.get("damage_type", "physical")), ctx)
	a.minion_mult = Effects.num(e.get("minion_mult"), ctx, 0.4)
	a.slow = Effects.num(e.get("slow"), ctx, 0.4)
	a.slow_time = Effects.num(e.get("slow_time"), ctx, 1.25)
	a.reveal_time = Effects.num(e.get("reveal"), ctx, 3.0)
	a.execute = _arrow_execute(e, ctx)
	ch.world.fx("link_vfx", {"k": "arrow_fire", "p": ch.global_position, "a": dir.angle(), "v": ch.net_id})
	ch.world.fx("screen_flash", {"v": ch.net_id, "color": Color(1.0, 0.98, 0.85, 0.3 + 0.25 * k), "d": 0.15})
	sfx(ch, "arrow_fire")


## The Light Arrow from mid-air (Aerial Focus): shot down at a spot on the ground, where it explodes like an
## Ancient Arrow. Nobody but Link's player sees where it will land (his aiming circle) until it strikes.
static func air_arrow_effect(e: Dictionary, ctx: Dictionary) -> void:
	var ch := _champ(ctx)
	if ch == null:
		return
	var w := ch.world
	var to: Vector2 = ctx.get("pos", ch.global_position)
	var k := clampf(float(ctx.get("charge", 1.0)), 0.0, 1.0)
	var h := ch.lift + 60.0
	var delay := clampf(sqrt(ch.global_position.distance_squared_to(to) + h * h) / Effects.num(e.get("speed"), ctx, 2600.0), 0.12, 0.6)
	var blast := {"amt": _arrow_amount(ch, e, ctx), "dt": str(e.get("damage_type", "physical")), "r": Effects.num(e.get("radius"), ctx, 175.0),
		"center": Effects.num(e.get("center"), ctx, 65.0), "mm": Effects.num(e.get("minion_mult"), ctx, 0.4),
		"slow": Effects.num(e.get("slow"), ctx, 0.4), "slow_time": Effects.num(e.get("slow_time"), ctx, 1.25),
		"reveal": Effects.num(e.get("reveal"), ctx, 3.0), "ex": _arrow_execute(e, ctx)}
	w.fx("link_vfx", {"k": "air_arrow", "p": to, "v": ch.net_id, "d": delay, "a": (to - ch.global_position).angle()})
	w.fx("screen_flash", {"v": ch.net_id, "color": Color(1.0, 0.98, 0.85, 0.3 + 0.25 * k), "d": 0.15})
	sfx(ch, "arrow_fire")
	var cid := ch.net_id
	w.schedule(delay, func() -> void: _air_blast(w.entities.get(cid), to, blast, ctx))


static func _air_blast(ch, at: Vector2, b: Dictionary, ctx: Dictionary) -> void:
	if not (ch is Champion):
		return
	var w: World = ch.world
	var champs := []
	for u in w.query(at, float(b.r), ch.team):
		var extra := []
		if float(b.slow) > 0.0:
			extra.append({"type": "slow", "amount": b.slow, "duration": b.slow_time})
		if float(b.reveal) > 0.0 and u.is_champion:
			extra.append({"type": "reveal", "duration": b.reveal})
		_damage(u, float(b.amt) * (1.0 if (u.is_champion or u is Monster) else float(b.mm)), str(b.dt), ctx, "spark", extra)
		if u.is_champion:
			champs.append(u.net_id)
			# Only the very middle of the blast executes.
			if u.global_position.distance_to(at) <= float(b.center):
				try_execute(ch, u, float(b.ex), ctx)
	for bomb in bombs_of(ch):
		if bomb.global_position.distance_to(at) <= float(b.r) + LinkBomb.RADIUS:
			bomb.light_touch((bomb.global_position - at).normalized())
	w.fx("link_vfx", {"k": "air_blast", "p": at, "v": ch.net_id, "r": float(b.r), "full": float(b.ex) > 0.0})
	if not champs.is_empty():
		w.fx("hitstop", {"v": champs, "d": 0.1, "p": at})
	sfx(ch, "arrow_hit", at)
