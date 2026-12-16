class_name FxPlayer
extends RefCounted
## Turns gameplay FX events (sent by the host) into visuals on every client.

const DIRECTIONAL := ["burst", "claw", "streaks", "fire", "claw_red", "streaks_red", "wave", "magic"]
const COL_PHYSICAL := Color(1.0, 0.74, 0.32)
const COL_MAGIC := Color("69baff")
const COL_HURT := Color(1.0, 0.32, 0.26)
const COL_HEAL := Color(0.45, 1.0, 0.45)


## Returns true if the event kind was handled here.
static func play(w: World, kind: String, d: Dictionary) -> bool:
	match kind:
		"item_proc": ItemFx.play(w, d)
		"hit": hit(w, d)
		"heal": heal(w, d)
		"death": death(w, d)
		"cast": cast(w, d)
		"levelup": levelup(w, d)
		"spawn": spawn(w, d)
		"blink": blink(w, d)
		"blast": blast(w, d)
		"kill": kill(w, d)
		"particles": particles(w, d)
		"sight":   # vision of a spot for one team ("sight" effect); the host already added it
			if not w.is_server and w.fog != null:
				w.fog.add_sight(int(d.get("team", 0)), d.get("pos", Vector2.ZERO), float(d.get("radius", 0.0)), float(d.get("dur", 0.0)))
		"hitstop": hitstop(w, d)
		"arc":
			var u = _unit(w, d)
			if u is Unit:
				# "from_current": the arc starts at the body's present height (falling from a hover).
				u.start_arc(float(d.get("d", 0.4)), float(d.get("h", 80.0)), u.lift if d.get("from_current", false) else -1.0)
		"lift":
			var u = _unit(w, d)
			if u is Unit:
				if d.get("hold", false):
					# Stay at the present height (hovering mid-jump) until the next "lift" / "arc".
					u._arc_dur = 0.0
					u.base_lift = u.lift
				else:
					u.base_lift = float(d.get("h", 0.0))
		"screen_flash":
			if w.local_champion != null and int(d.get("v", -1)) == w.local_champion.net_id:
				w.hud.screen_flash(d.get("color", Color.WHITE), float(d.get("d", 0.15)))
		"lunge":
			# A sprite leaning in toward its target (Unit.lunge): {v, x, y, at, r, h, b, q}.
			var u = _unit(w, d)
			if u is Unit:
				u.lunge(Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0))), float(d.get("at", 0.0)), float(d.get("r", 0.12)),
					float(d.get("h", 0.08)), float(d.get("b", 0.2)), int(d.get("q", -1)))
		"warp":
			# Bullet time for a body's jump arc (Unit.warp): {v, to (clock rate), dur (seconds to ease there)}.
			var u = _unit(w, d)
			if u is Unit:
				u.warp(float(d.get("to", 1.0)), float(d.get("dur", 0.0)))
		_: return Kits.play_fx(w, kind, d)   # fx kinds a character kit added
	return true


## Cosmetic hit-stop: the units in "v" (net ids) hold their pose for "d" seconds; the camera kicks a little
## (more for the local player's own hits). "s": the unit that struck (its action jumps to its hit frame first).
## With "pu" (px) and "a" (the hit's direction) the camera of the attacker is punched along the hit instead of
## shaken, and the victim's a little.
static func hitstop(w: World, d: Dictionary) -> void:
	var dur := float(d.get("d", 0.05))
	var ids = d.get("v", [])
	var striker := int(d.get("s", -1))
	var mine := false
	for id in (ids if ids is Array else [ids]):
		var u = w.entities.get(int(id))
		if u is Unit:
			u.hit_stop(dur, u.net_id == striker)
			mine = mine or u == w.local_champion
	var pu := float(d.get("pu", 0.0))
	if pu > 0.0 and d.has("a"):
		if mine:
			var lc = w.local_champion
			var attacker: bool = lc != null and int(d.get("s", 0)) == lc.net_id
			w.punch(Vector2.from_angle(float(d.a)), pu * (1.0 if attacker else 0.7))
		if d.get("p") is Vector2:
			w.shake_at(d.p, clampf(dur * 70.0, 1.5, 9.0) * (0.35 if mine else 0.5))
	elif d.get("p") is Vector2:
		w.shake_at(d.p, clampf(dur * 70.0, 1.5, 9.0) * (1.3 if mine else 0.8))


static func kill(w: World, d: Dictionary) -> void:
	if d.get("tower", false):
		var ours: bool = int(d.get("t", -1)) == w.local_team
		w.hud.show_banner("TOWER LOST" if ours else "TOWER DESTROYED!", Color(1, 0.4, 0.35) if ours else Color(1, 0.85, 0.3))
		return
	var killer = w.entities.get(int(d.get("k", 0)))
	var victim = w.entities.get(int(d.get("v", 0)))
	if victim is Champion:
		var ex = w.entities.get(int(d.get("x", 0)))
		if ex is Champion:   # friendly-fire execution: the ally who landed it shows as the killer
			w.hud.announce_kill(ex.net_id, victim.net_id, [], "champion", ex.team)
		else:
			w.hud.announce_kill(int(d.get("k", 0)), victim.net_id, d.get("a", []), str(d.get("kk", "champion" if killer is Champion else "")),
				int(d.get("kt", killer.team if killer is Unit else 2)))
	w._sfx("death", null, -6.0)
	var lc = w.local_champion
	if lc != null and int(d.get("k", 0)) == lc.net_id:
		w.hud.show_banner("ENEMY SLAIN!", Color(1, 0.85, 0.3))
		w._sfx("level", null, -10.0)


static func _unit(w: World, d: Dictionary):
	var u = w.entities.get(int(d.get("v", -1)))
	return u if is_instance_valid(u) else null


## Plays a library effect; directional ones spray away from `pos` along `ang`.
static func sprite(w: World, style: String, pos: Vector2, ang: float, scale: float, col: Color) -> void:
	var tint := col.lightened(0.25) if Vfx.tintable(style) else Color.WHITE
	if style in DIRECTIONAL:
		Vfx.play(w.fx_layer, style, pos + Vector2.from_angle(ang) * 46.0 * scale, ang, scale, tint)
	else:
		Vfx.play(w.fx_layer, style, pos, randf() * TAU, scale, tint)


## Particle bursts that can be added to any vfx style with "+", e.g. "slash2_c2+sparks+embers".
## `k` scales the amount and reach; `spread` is in degrees around `ang`.
static func extra(lay: Node, kind: String, pos: Vector2, ang: float, k: float, col: Color, spread := 60.0) -> void:
	var dir := Vector2.from_angle(ang)
	match kind:
		"sparks":
			Vfx.particles(lay, pos, Color(1.0, 0.86, 0.5), int(22 * k), 620.0 * k, 0.35, 3.0, Vector2(0, 520), dir, spread, true)
			Vfx.particles(lay, pos, Color(1.0, 0.5, 0.2), int(12 * k), 380.0 * k, 0.45, 2.5, Vector2(0, 420), dir, spread * 1.4, true)
		"embers":
			Vfx.particles(lay, pos, col.lightened(0.3), int(18 * k), 240.0 * k, 1.0, 3.5, Vector2(0, -150), Vector2.UP, 180.0, true)
			Vfx.particles(lay, pos, Color(1.0, 0.7, 0.3), int(10 * k), 160.0 * k, 1.2, 2.5, Vector2(0, -110), Vector2.UP, 180.0, true)
		"debris":
			Vfx.particles(lay, pos, Color(0.42, 0.37, 0.33), int(16 * k), 460.0 * k, 0.7, 5.0, Vector2(0, 820), Vector2.UP, 75.0)
			Vfx.particles(lay, pos, Color(0.6, 0.55, 0.5, 0.6), int(10 * k), 300.0 * k, 0.6, 7.0, Vector2.ZERO, dir, 180.0)


## A "particles" vfx effect: only the extra bursts, no sprite.
static func particles(w: World, d: Dictionary) -> void:
	var k := clampf(float(d.get("radius", 80.0)) / 120.0, 0.5, 3.5)
	for s in str(d.get("style", "sparks")).split("+"):
		extra(w.fx_layer, s, d.pos, -PI / 2.0, k, d.get("color", Color.WHITE), 180.0)


static func hit(w: World, d: Dictionary) -> void:
	var victim = _unit(w, d)
	var pos: Vector2 = victim.global_position if victim else d.p
	var rad: float = victim.radius if victim else 20.0
	var col: Color = d.get("c", Color.WHITE)
	var ang: float = d.get("r", 0.0)
	var amt: float = d.get("a", 0.0)
	var parts := str(d.get("x", "spark")).split("+")
	var style := parts[0]
	var lay := w.fx_layer
	var sc := clampf(rad / 24.0, 0.7, 2.2) * 1.1
	var at := pos + Vector2(randf_range(-0.3, 0.3), randf_range(-0.6, 0.0)) * rad
	for i in range(1, parts.size()):
		extra(lay, parts[i], at, ang, sc / 1.5, col)
	match style:
		"slash":
			Vfx.play(lay, Vfx.slash_for(col), at, ang, sc * 0.7)
			Vfx.play(lay, "spark", at, ang, sc * 0.5, Color(1, 1, 1, 0.9))
		"dot":
			Vfx.play(lay, "twinkle", at, randf() * TAU, sc * 0.4, col.lightened(0.35))
		"ability":
			Vfx.play(lay, "star", at, randf() * TAU, sc * 0.9, col.lightened(0.3))
			Vfx.particles(lay, at, col.lightened(0.35), 10, 300.0, 0.4, 3.5)
		"none":
			pass
		_:
			if Vfx.has(style):
				sprite(w, style, at, ang, sc * (0.55 if style in DIRECTIONAL else 0.85), col)
			else:
				Vfx.play(lay, "spark", at, ang, sc * 0.7, col.lightened(0.25))
	if victim != null:
		victim.hit_react(ang, amt, float(d.get("kn", 0.0)))
	if d.has("im"):
		impact(w, str(d.im), victim, w.entities.get(int(d.get("s", 0))), ang, pos)
	var lc = w.local_champion
	var on_me: bool = lc != null and victim == lc
	var mine: bool = lc != null and int(d.get("s", 0)) == lc.net_id
	var important: bool = victim != null and (victim.is_champion or victim is Dummy)
	if amt >= 1.0 and (important or mine or on_me):
		var c := COL_HURT if on_me else (Color.WHITE if d.get("t") == "true" else (COL_PHYSICAL if d.get("t") == "physical" else COL_MAGIC))
		var mk := _merge_key(w, d, "d")
		if mk == "" or not _merge(mk, amt, ""):
			number(w, pos + Vector2(randf_range(-16, 16), -rad - 46), str(int(round(amt))), c, amt, style == "dot", bool(d.get("crit", false)), mk)
	if on_me and style != "dot":
		w.shake(clampf(amt / 30.0, 2.0, 9.0))
		w.hud.hurt(amt / maxf(lc.stats.max_hp, 1.0))
	if (on_me or mine) and style != "dot":
		w._sfx("hit", pos, -13.0)


## A hit's impact where the weapon meets the victim (a basic attack's or damage effect's "impact"):
## "contact" = a white-hot pinpoint flash and a short spray of sparks along the swing; "contact_big" for heavy
## strikes. Any vfx library style also works (played at the contact point).
static func impact(w: World, style: String, victim, src, ang: float, fallback: Vector2) -> void:
	var at := contact_point(victim, src, ang, fallback)
	var dir := Vector2.from_angle(ang)
	var lay := w.fx_layer
	match style:
		"contact", "contact_big":
			var k := 1.6 if style == "contact_big" else 1.0
			Vfx.flash(lay, at, Color(1.0, 0.98, 0.92, 1.0), 15.0 * k, 0.08, null, 1.7)
			Vfx.flash(lay, at, Color(1.0, 0.86, 0.55, 0.75), 30.0 * k, 0.13, Vfx.ring(), 1.6)
			Vfx.particles(lay, at, Color(1.0, 0.94, 0.75), int(8 * k), 560.0 * k, 0.2, 2.4, Vector2(0, 650), dir, 34.0, true)
			Vfx.particles(lay, at, Color(1.0, 0.62, 0.3), int(5 * k), 340.0 * k, 0.28, 2.0, Vector2(0, 750), dir, 70.0, true)
		_:
			if Vfx.has(style):
				sprite(w, style, at, ang, 0.7, Color.WHITE)


## Where a weapon meets `victim`: the attacker's weapon tip (its "sword_tip" socket in the hit frame) pulled into
## the victim's visible body when it is near it, else the side of the body facing the hit (a spin's blade can be
## anywhere around the attacker when the hit lands).
static func contact_point(victim, src, ang: float, fallback: Vector2) -> Vector2:
	if not (victim is Unit):
		return fallback
	var box: Array = victim.body_box()
	var lo: Vector2 = victim.global_position + Vector2(box[0])
	var hi: Vector2 = victim.global_position + Vector2(box[3])
	if src is Unit:
		var tip: Vector2 = src.weapon_tip()
		if tip.is_finite():
			var cp := Vector2(clampf(tip.x, lo.x, hi.x), clampf(tip.y, lo.y, hi.y))
			if cp.distance_to(tip) <= victim.radius + 40.0:
				return cp
	var dir := Vector2.from_angle(ang)
	var mid := Vector2(victim.global_position.x, (lo.y + hi.y) * 0.5)
	return mid - dir * victim.radius * 0.35


static var _merged := {}   # merge key -> [Fx, total, first msec]: numbers merged for "merge_numbers" sources
static var _recent_nums: Array = []   # [pos, msec] of the last damage numbers, so quick repeats don't overlap

## A source whose character rules have "merge_numbers": true (Wynn's W ticks) shows one growing number per
## victim and kind for up to a second instead of a new number on every tick.
static func _merge_key(w: World, d: Dictionary, kind: String) -> String:
	var src = w.entities.get(int(d.get("s", 0)))
	if not (src is Champion) or not bool(src.def.get("rules", {}).get("merge_numbers", false)):
		return ""
	return "%s:%d:%d" % [kind, int(d.get("s", 0)), int(d.get("v", 0))]


## Game time (so merging follows --speed and captures), wall clock outside a world.
static func _num_clock() -> float:
	return Game.world.time if Game.world != null else Time.get_ticks_msec() / 1000.0


static func _merge(key: String, amt: float, prefix: String) -> bool:
	var m = _merged.get(key)
	if not (m is Array) or not is_instance_valid(m[0]) or _num_clock() - float(m[2]) > 1.0:
		return false
	m[1] = float(m[1]) + amt
	var f: Fx = m[0]
	f.d.text = prefix + str(int(round(float(m[1]))))
	f.t = minf(f.t, 0.12)
	return true


static func number(w: World, pos: Vector2, text: String, col: Color, amt: float, small := false, crit := false, merge_key := "") -> void:
	# A number spawned within 0.3 s near another one (double hits) is stacked above it instead of on top.
	var now := Time.get_ticks_msec()
	var near := 0
	var keep: Array = []
	for r in _recent_nums:
		if now - int(r[1]) < 300:
			keep.append(r)
			if Vector2(r[0]).distance_to(pos) < 24.0:
				near += 1
	_recent_nums = keep
	_recent_nums.append([pos, now])
	pos += Vector2(near * 10.0, -18.0 * near)
	var f := Fx.new()
	var size := 13 if small else int(15 + clampf(amt / 14.0, 0.0, 17.0))
	if crit:
		size += 4
	f.setup("num", {"pos": pos, "text": text + ("!" if crit else ""), "color": col, "size": size, "big": crit or (amt >= 150.0 and not small),
		"drift": randf_range(-30, 30), "dur": 0.7 if small else 0.95})
	w.fx_layer.add_child(f)
	if merge_key != "":
		_merged[merge_key] = [f, amt, _num_clock()]


static func heal(w: World, d: Dictionary) -> void:
	var u = _unit(w, d)
	var pos: Vector2 = u.global_position if u else d.p
	var rad: float = d.get("r", 24.0)
	Vfx.flash(w.fx_layer, pos, Color(0.35, 1.0, 0.45, 0.55), rad * 1.8, 0.4)
	Vfx.particles(w.fx_layer, pos, Color(0.55, 1.0, 0.55), 10, 90.0, 0.8, 3.0, Vector2(0, -140), Vector2.UP, 70.0, true)
	var mk := _merge_key(w, d, "h")
	if mk == "" or not _merge(mk, float(d.get("a", 0)), "+"):
		number(w, pos + Vector2(randf_range(-12, 12), -rad - 34), "+%d" % int(d.get("a", 0)), COL_HEAL, float(d.get("a", 0)), false, false, mk)


static func death(w: World, d: Dictionary) -> void:
	var pos: Vector2 = d.p
	var rad: float = d.get("r", 20.0)
	var col: Color = d.get("c", Color.WHITE)
	var kind := str(d.get("k", ""))
	var lay := w.fx_layer
	match kind:
		"tower":
			for i in 7:
				var a := TAU * i / 7.0 + randf() * 0.4
				w.schedule_visual(i * 0.06, func(): Vfx.play(lay, "fire", pos + Vector2.from_angle(a) * rad * 0.8, a, 1.4))
			Vfx.play(lay, "smoke", pos, 0.0, rad / 28.0, Color(1.3, 1.3, 1.3))
			Vfx.flash(lay, pos, Color(1, 0.8, 0.5, 0.9), rad * 5.0, 0.5)
			Vfx.flash(lay, pos, Color(1, 0.9, 0.7, 0.8), rad * 6.0, 0.6, Vfx.ring(), 1.6)
			Vfx.particles(lay, pos, Color(0.55, 0.55, 0.6), 40, 520.0, 1.0, 6.0, Vector2(0, 300))
			Vfx.particles(lay, pos, col.lightened(0.3), 24, 420.0, 0.8, 4.0, Vector2.ZERO, Vector2.UP, 180.0, true)
			w.shake_at(pos, 16.0)
		"champion":
			if not bool(d.get("q", false)):
				Vfx.play(lay, "smoke", pos, 0.0, rad / 30.0, Color(1.2, 1.2, 1.2))
			Vfx.flash(lay, pos, Color(1, 1, 1, 0.8), rad * 3.0, 0.35)
			Vfx.particles(lay, pos, col, 26, 380.0, 0.8, 5.0, Vector2(0, 260))
			Vfx.particles(lay, pos, Color(0.85, 0.9, 1.0), 12, 80.0, 1.2, 3.0, Vector2(0, -90), Vector2.UP, 40.0, true)
			var me = w.local_champion
			w.shake_at(pos, 12.0 if me != null and int(d.get("v", -1)) == me.net_id else 6.0)
		_:
			# A unit with stock_death_fx = false (e.g. Lilly's zombies and thralls) draws its own death in its kit's fx layer.
			var du = _unit(w, d)
			if du is Unit and not du.stock_death_fx:
				return
			Vfx.play(lay, "smoke", pos, 0.0, maxf(rad / 34.0, 0.35), Color(1.25, 1.25, 1.25))
			Vfx.particles(lay, pos, col, 10, 240.0, 0.5, 3.5, Vector2(0, 260))


static func cast(w: World, d: Dictionary) -> void:
	var u = _unit(w, d)
	var pos: Vector2 = u.global_position if u else d.p
	var col: Color = d.get("c", Color.WHITE)
	Vfx.flash(w.fx_layer, pos + Vector2(0, 14), Color(col, 0.75), 46.0, 0.35, Vfx.ring(), 1.7)
	Vfx.particles(w.fx_layer, pos, col.lightened(0.4), 8, 160.0, 0.45, 3.0, Vector2(0, -60), Vector2.UP, 180.0, true)


static func levelup(w: World, d: Dictionary) -> void:
	var u = _unit(w, d)
	var pos: Vector2 = u.global_position if u else d.p
	var gold := Color(1.0, 0.84, 0.3)
	Vfx.flash(w.fx_layer, pos, Color(gold, 0.9), 70.0, 0.6, Vfx.ring(), 1.9)
	Vfx.flash(w.fx_layer, pos, Color(gold, 0.6), 60.0, 0.5)
	Vfx.particles(w.fx_layer, pos, gold, 24, 140.0, 1.0, 3.5, Vector2(0, -200), Vector2.UP, 40.0, true)
	var f := Fx.new()
	f.setup("num", {"pos": pos + Vector2(0, -78), "text": "LEVEL UP!", "color": gold, "size": 24, "big": true, "drift": 0.0, "dur": 1.3})
	w.fx_layer.add_child(f)
	w._sfx("level", pos, -8.0)


static func spawn(w: World, d: Dictionary) -> void:
	var pos: Vector2 = d.p
	var rad: float = d.get("r", 20.0)
	var col: Color = d.get("c", Color.WHITE)
	Vfx.play(w.fx_layer, "smoke", pos, 0.0, maxf(rad / 32.0, 0.5), Color(1.3, 1.3, 1.3))
	Vfx.flash(w.fx_layer, pos, Color(col, 0.8), rad * 2.2, 0.4, Vfx.ring(), 1.6)
	Vfx.particles(w.fx_layer, pos, col.lightened(0.3), 12, 200.0, 0.5, 3.0, Vector2.ZERO, Vector2.UP, 180.0, true)


static func blink(w: World, d: Dictionary) -> void:
	var col: Color = d.get("color", Color(0.6, 0.6, 1.0))
	for p in [d.from, d.to]:
		Vfx.play(w.fx_layer, "smoke", p, 0.0, 0.6, Color(1.3, 1.3, 1.3))
		Vfx.particles(w.fx_layer, p, col.lightened(0.3), 12, 220.0, 0.45, 3.0, Vector2.ZERO, Vector2.UP, 180.0, true)
	Vfx.flash(w.fx_layer, d.to, Color(col, 0.85), 60.0, 0.4, Vfx.ring(), 1.6)
	if not d.get("noline", false):
		var f := Fx.new()
		f.setup("line", {"from": d.from, "to": d.to, "color": Color(col, 0.6), "dur": 0.25})
		w.fx_layer.add_child(f)
	w._sfx("zap", d.to, -12.0)


static func blast(w: World, d: Dictionary) -> void:
	var pos: Vector2 = d.pos
	var r: float = d.get("radius", 100.0)
	var col: Color = d.get("color", Color.WHITE)
	var angle: float = d.get("angle", 360.0)
	var dir: Vector2 = d.get("dir", Vector2.RIGHT)
	var parts := str(d.get("vfx", "")).split("+")
	var style := parts[0]
	var lay := w.fx_layer
	var f := Fx.new()
	f.setup("blast", d)
	lay.add_child(f)
	for i in range(1, parts.size()):
		extra(lay, parts[i], pos, dir.angle() if angle < 359.0 else -PI / 2.0, clampf(r / 120.0, 0.5, 3.5), col,
			angle * 0.5 if angle < 359.0 else 180.0)
	if angle >= 359.0:
		Vfx.flash(lay, pos, Color(col.lightened(0.3), 0.7), r * 0.9, 0.3)
		Vfx.flash(lay, pos, Color(col.lightened(0.4), 0.9), r, 0.4, Vfx.ring(), 1.25)
	if style != "" and Vfx.has(style):
		var sc := r / 40.0
		if style in DIRECTIONAL:
			var n := clampi(int(r / 50.0), 3, 8)
			for i in n:
				var a := TAU * i / n + randf() * 0.4
				sprite(w, style, pos, a, sc * 0.45, col)
		else:
			sprite(w, style, pos, 0.0, sc * 0.8, col)
	elif angle < 359.0:
		var half := deg_to_rad(angle) * 0.5
		for i in 4:
			var a := dir.angle() + randf_range(-half, half)
			Vfx.play(lay, "streaks", pos + Vector2.from_angle(a) * r * 0.45, a, r / 160.0, col.lightened(0.3))
	else:
		var n := clampi(int(r / 45.0), 3, 8)
		for i in n:
			var a := TAU * i / n + randf() * 0.5
			Vfx.play(lay, "burst", pos + Vector2.from_angle(a) * (46.0 * r / 150.0 + r * 0.15), a, r / 150.0, col.lightened(0.25))
		Vfx.play(lay, "star", pos, randf() * TAU, r / 45.0, col.lightened(0.45))
	Vfx.particles(lay, pos, col.lightened(0.2), clampi(int(r / 7.0), 8, 40), r * 2.6, 0.55, 4.0, Vector2.ZERO,
		dir if angle < 359.0 else Vector2.UP, angle * 0.5 if angle < 359.0 else 180.0)
	if r >= 160.0:
		w.shake_at(pos, r / 45.0)
	w._sfx("boom", pos, -14.0 + clampf(r / 40.0, 0.0, 7.0))
