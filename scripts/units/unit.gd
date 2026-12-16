class_name Unit
extends CharacterBody2D
## Base for everything with health: champions, minions, towers, summons, dummies.
## The host simulates units; on clients they are "puppets" that follow snapshots.

enum { ANIM_IDLE, ANIM_WALK, ANIM_ATTACK, ANIM_CAST, ANIM_DEAD }
const ACT_FINISHER := 63    # anim_variant of a basic attack that sets off an "every N attacks" passive
const ACT_CHANNEL := 5      # anim_variant of a channeled summoner spell (Teleport)
const ACT_RECAST := 8       # anim_variant of a Q/W/E/R recast is ACT_RECAST + 0..3 (clips "cast_q_recast"...)

const F_STUN := 1
const F_ROOT := 2
const F_SLOW := 4
const F_SILENCE := 8
const F_INVULN := 16
const F_DEAD := 32
const F_BUFF := 64
const F_DOT := 128
const F_RECALL := 256
const F_CAST := 512
const F_AIR := 1024
const F_HOT := 2048
const F_PROTECTED := 4096
const F_STASIS := 8192
const F_STEALTH := 16384
const F_SPELLSHIELD := 32768
const F_GRIEVOUS := 65536
const F_ENERGIZED := 131072
const F_UNTARGETABLE := 262144
const F_REVEAL0 := 524288     # revealed to team 0 ("reveal" effect); F_REVEAL0 << team
const F_REVEAL1 := 1048576
const F_DEBUFF := 2097152     # a stat buff applied by an enemy (shred, curses, slows of attack speed...)
const F_SLEEP := 4194304      # asleep ("sleep" status): can't move, attack or cast; most damage wakes it
const F_DROWSY := 8388608     # drowsy ("drowsy" status): slowed more and more, then falls asleep
const NET_BASE := 26
const HARD_CC := ["stun", "root", "slow", "silence", "dot", "grievous", "taunt", "drowsy", "sleep", "pin"]
const CC_TYPES := ["stun", "root", "slow", "silence", "taunt", "drowsy", "sleep", "pin"]
const WAKE_GRACE := 0.33     # a unit woken from "sleep" carries a "woke" mark this long (e.g. Darkrai's R may still target it)
const TRANSITIONS := ["run_start", "run_stop", "turn", "turn_ccw"]   # optional one-shot clips around walking
const COMBAT_TIME := 3.0
const BOND_CAP := 2.0       # Bond of Life can't grow past this many times max HP (unless an effect sets "max")
const BOND_COLOR := Color(0.9, 0.18, 0.38)
const COLORBLIND_SELF := Color("f5d451")
const COLORBLIND_ALLY := Color("56b4e9")
const COLORBLIND_ENEMY := Color("ed873d")
const COLORBLIND_NEUTRAL := Color("b3b3bd")
const COLORBLIND_HP_TRACK := Color("24242e")

var world: World
var net_id := 0
var puppet := false
var kind := "unit"
var team := 0
var display_name := ""
var color := Color.WHITE
var char_id := ""
var is_structure := false
var is_champion := false
var separate := false
var xp_value := 0.0
var gold_value := 0.0
var is_ward := false        # wards: take 1 damage per basic attack, ignored by minions/towers
var reveal := false         # reveals stealthed enemies inside its vision (control wards)
var aggro_priority := 0.0   # added to towers' and minions' target score: negative = attacked first (Jürgen)
var area_damage_taken := 1.0   # multiplier on damage from area effects ("aoe" hits), e.g. 0.5 for Ava's scarabs
## How the local player sees this unit's stealth: 0 not stealthed, 1 own team (see-through with an
## outline), 2 a revealed enemy (only a flashing outline).
var stealth_look := 0
var _anim_skipped := 0.0     # animation time not yet applied while off-screen
var _anim_idle_t := 0.0
var _stealth_mat: ShaderMaterial
static var _stealth_shader: Shader
const STEALTH_SHADER := """
shader_type canvas_item;
uniform vec4 line_col : source_color = vec4(0.75, 0.55, 1.0, 1.0);
uniform vec4 fill_col : source_color = vec4(0.55, 0.45, 1.0, 1.0);
uniform float fill = 0.4;
uniform float width = 2.5;
uniform float alpha = 1.0;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE * width;
	float a = 0.0;
	for (int i = 0; i < 12; i++) {
		float an = float(i) * 0.5235988;
		a = max(a, texture(TEXTURE, UV + vec2(cos(an), sin(an)) * px).a);
	}
	float edge = clamp(a - t.a, 0.0, 1.0);
	float band = 0.5 + 0.5 * sin(UV.y * 90.0 - TIME * 7.0 + UV.x * 25.0);
	vec3 body = mix(t.rgb, fill_col.rgb, 0.6) + fill_col.rgb * 0.35 * band;
	vec4 inner = vec4(body, t.a * fill * (0.8 + 0.4 * band));
	COLOR = mix(inner, vec4(line_col.rgb, line_col.a), edge);
	COLOR.a = max(inner.a, edge * line_col.a) * alpha;
}
"""
## Character-kit callbacks (see Kits): hook name -> Callable. Empty for almost every unit.
##   "guard_hit"(unit, src, hit)  a hit landed while a "guard" status was up
##   "ally_damage"(unit, victim, dealt)  this unit (or its summon) damaged its own team
##   "ally_kill"(unit, victim)  this unit's damage killed a teammate (an execution)
##   "tick"(champion, delta), "item_stats"(champion, st, mult, item_totals), "draw"(champion, node)
var hooks: Dictionary = {}
## Host: callbacks told about every hit this unit takes, whoever deals it: key -> Callable(unit, src, dealt,
## dtype, hit). Another unit's kit adds and removes them (Link's Stasis stores the damage as momentum).
var damage_watchers: Dictionary = {}

var base_stats := Content.DEFAULT_STATS.duplicate()
var stats := Content.DEFAULT_STATS.duplicate()
var pre_mult := {}          # stats before multipliers (only filled when some multiplier applies)
var hp := 100.0
var mana := 0.0
var shield := 0.0
var shield_guard := 0.0   # shields that show the "guard" clip and the shield circle (all but "quiet" ones; synced)
var bond := 0.0             # Bond of Life: healing pays this off first instead of restoring HP
var flags := 0
var dead := false
var death_time := -100.0
var supporters := {}
var statuses: Array = []
var stats_dirty := true
var base_radius := 20.0
var base_pathing_radius := Content.CHAMPION_PATH_RADIUS
var base_selection_radius := Content.CHAMPION_SELECTION_RADIUS
var radius := 20.0
var combat_t := -100.0      # last time this unit dealt/took champion damage
var combat_start := -100.0
var hurt_t := -100.0        # last time this unit took any damage
var damagers := {}          # champion net_id -> last time it damaged this unit (assists)
var aggro_target_id := 0    # champions: the enemy last hit by their attack or targeted spell (minion call for help)
var aggro_time := -100.0

var move_goal = null
var attack_target = null
var attack_cd := 0.0
var attack_def := {"ranged": false, "speed": 1000.0, "color": Color.WHITE, "size": 6.0, "sprite": "", "char": "", "on_hit": []}
var own_attack = null       # the unit's own basic attack while a buff's "attack" overrides attack_def
var forced = null
var path := PackedVector2Array()
var path_goal := Vector2.INF
var path_timer := 0.0
var _path_revision := -1
var facing := 1.0
var face_angle := 0.0       # where the unit looks (radians); picks the row of directional sprites
var anim := ANIM_IDLE
var anim_lock := 0.0
var anim_lock_kind := ANIM_IDLE
# The latest attack/cast animation (replicated, see start_action).
var anim_seq := 0
var anim_act := ANIM_IDLE   # ANIM_ATTACK or ANIM_CAST
var anim_variant := 0       # attacks: which swing (or ACT_FINISHER); casts: 1-4 = Q-R, 0 = other, ACT_RECAST + 0-3 = recasts
var anim_set := ""          # sprite animation set from a buff's "anim_set": clips named "<name>@<set>" replace "<name>"
var anim_clip := ""         # casts: a named clip that replaces the cast_<slot> clip (an ability's "anim", play_clip)
var aim_facing := false     # host: walking doesn't turn the unit (it keeps facing where it aims, e.g. a charged shot)
var lift := 0.0             # visual height of the body above its ground spot (jump arcs, standing on something)
var base_lift := 0.0        # resting height (e.g. on top of an ice pillar); arcs add to it
var _arc_t := 0.0
var _arc_dur := 0.0
var _arc_h := 0.0
var _arc_from := -1.0
var _stop := 0.0            # cosmetic hit-stop: the sprite's clock is frozen while this runs
var _walk_was := false
var _walk_since := 0.0
var _turn_ref := 0.0
var _fidget_i := 0
var _vis_face := 0.0        # the direction the sprite shows: turns toward face_angle at sprite_info.turn_rate
var _vis_face_on := false
var _cut := false           # the shown action was just cut short by walking (fades out over sprite_info.blend_out)
var lean := Vector2.ZERO    # cosmetic lean-in of the sprite toward an attack's target (see lunge())
var _lean := {}             # {vec, in, hold, out, t, seq} the lean being played, or {}
var time_warp := 1.0        # cosmetic clock rate of the body's jump arc (bullet time, see warp())
var _warp := {}             # {from, to, t, dur} while time_warp eases toward a new rate
var shown_clip = null       # the sprite clip shown right now (its frame is sprite.frame, its row _row)
var _frame_f := -1.0        # actions: the exact (fractional) frame shown right now; -1 otherwise
var anim_windup := 0.0      # seconds from its start to its hit frame
var anim_span := 0.0        # attacks: the recovery after the hit; casts: the dash it started
var _action_time := -100.0
var _combo := 0
var _last_swing := -100.0
var windup_left := 0.0
var windup_duration := 0.0
var windup_dir := Vector2.ZERO
var winding_attack: Unit
var attack_starting := false
var stock_death_fx := true   # false: the engine's death puff is skipped (the kit draws its own)
var recovery_lock := 0.0
var windup_marker := Vector2.ZERO
var last_champion_hit = null
var last_champion_hit_time := -100.0

var net_from := Vector2.ZERO
var net_to := Vector2.ZERO
var net_t := 1.0

var sprite_info = null
var _sprite_base = null      # sprite_info without a form (sprite_info is swapped to a form's clips)
var _sprite_form := ""
var sprite: AnimatedSprite2D = null
var model_view: ModelView = null   # the character's 3D model, shown in place of the sheet frames (--models)
var _modelled := false      # the clip shown right now is drawn from the model
var _sheets_asked := false
# Sprite player state (every peer runs it from the replicated state).
var _fade: Sprite2D = null  # the previous pose, fading out over the new one
var _fade_t := 0.0
var _fade_len := 1.0
var _presented := false
var _clip_state := ""
var _clip_t := 0.0
var _row := 0
var _seen_seq := 0
var _synced := false
var _act_on := false
var _oneshot := ""          # spawn / hurt / fidget / enter@<set> / exit@<set>
var _shown_set := ""
var _idle_t := 0.0
var _fidget_at := 9.0
static var _visual_rng := RandomNumberGenerator.new()
var _move_phase := 0.0
var _was_dead := false
var _vis_pos := Vector2.INF
var _vis_speed := 0.0
var overlay: DrawNode
var collider: CollisionShape2D
var flash := 0.0
var life := 0.0
var squash := 0.0
var kick := Vector2.ZERO
var pose_hold := 0.0        # cosmetic hit-stop: the sprite's animation clock stands still this many seconds
var hp_ghost := 0.0
var stat_conversions: Array = []   # [{from, to, ratio}]: part of one stat added to another (Null's passive)
var size_from_stats: Dictionary = {}
var size_scales_range := false
var _ghost_hold := 0.0
var _prev_hp := 0.0
var _last_pos := Vector2.INF
var _afterimage_t := 0.0
var _was_shielded := false
var _fx_rules = null        # cached character rules read by the engine visuals (fx_rule); {} for units without any
var _fx_tints = null        # cached rules.tints {status: Color}
var status_fx: CPUParticles2D = null
var _status_fx_color := Color.TRANSPARENT
var _status_fx_falling := false
var _status_fx_strong := false
var _status_fx_radius := -1.0


func setup(_d: Dictionary) -> void:
	pass


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 1 if is_structure else 0
	collision_mask = 1
	collider = CollisionShape2D.new()
	collider.shape = CircleShape2D.new()
	add_child(collider)
	if sprite_info != null:
		if ModelView.usable(sprite_info):
			model_view = ModelView.new()
			if not model_view.setup(sprite_info):
				model_view.free()
				model_view = null
		_modelled = model_view != null
		if not _modelled:
			Content.request_sprite(sprite_info)
		sprite = AnimatedSprite2D.new()
		sprite.sprite_frames = sprite_info.frames
		sprite.animation = sprite_info.clips.idle[0].name + ("/0" if sprite_info.dirs > 1 else "")
		sprite.position = sprite_info.offset
		if sprite_info.linear:
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(sprite)
		if _modelled:
			# The model rides on the sprite (its place, size, tint and visibility), which draws nothing itself.
			sprite.self_modulate.a = 0.0
			sprite.add_child(model_view)
		if sprite_info.blend > 0.0:
			_fade = Sprite2D.new()
			_fade.texture_filter = sprite.texture_filter
			_fade.visible = false
			add_child(_fade)
		_fidget_at = _visual_rng.randf_range(7.0, 12.0)
		if sprite_info.clips.has("spawn"):
			_oneshot = "spawn"
	overlay = DrawNode.new()
	overlay.z_index = 40
	overlay.draw_func = _draw_overlay
	add_child(overlay)
	net_from = global_position
	net_to = global_position
	recompute_stats()
	hp = stats.max_hp
	mana = stats.max_mana


# ------------------------------------------------------------ simulation ---

func _physics_process(delta: float) -> void:
	if puppet or world == null or world.ended or not world.started:
		return
	if not Perf.on:
		_simulate(delta)
		return
	var t0 := Time.get_ticks_usec()
	_simulate(delta)
	var took := Perf.sim(StringName("units." + kind), t0) - t0
	if took > Perf.slow_usec:
		Perf.slow("%s %s" % [kind, display_name], took, "at %.0f, %.0f" % [global_position.x, global_position.y])


func _simulate(delta: float) -> void:
	life += delta
	if dead:
		_dead_process(delta)
		return
	var timed := Perf.on
	var pt := Time.get_ticks_usec() if timed else 0
	_update_statuses(delta)
	if timed:
		pt = Perf.sim(&">statuses", pt)
	if dead:
		return
	if stats_dirty:
		recompute_stats()
	hp = minf(hp + stats.hp_regen * (1.0 + stats.hp_regen_percent) * delta, stats.max_hp)
	if stats.max_mana > 0.0:
		var regen: float = 1.0 + stats.mana_regen_percent
		if self is Champion and world.treeline != null:
			regen *= 1.0 + 0.67 * (1.0 - mana / stats.max_mana)
		mana = minf(mana + stats.mana_regen * regen * delta, stats.max_mana)
	attack_cd = maxf(attack_cd - delta, 0.0)
	recovery_lock = maxf(recovery_lock - delta, 0.0)
	anim_lock = maxf(anim_lock - delta, 0.0)
	_think(delta)
	if timed:
		pt = Perf.sim(&">think", pt)
	if dead:
		return
	if forced != null:
		_forced_process(delta)
	elif not is_structure:
		_act(delta)
		if timed:
			pt = Perf.sim(&">act", pt)
		if separate and windup_left <= 0.0 and recovery_lock <= 0.0:
			_separate()
		if timed:
			pt = Perf.sim(&">separate", pt)
		move_and_slide()
		if timed:
			pt = Perf.sim(&">slide", pt)
	else:
		_act(delta)
	_update_anim()
	flags = _compute_flags()


func _think(_delta: float) -> void:
	pass


func _dead_process(_delta: float) -> void:
	pass


func _act(delta: float) -> void:
	velocity = Vector2.ZERO
	for s in statuses:
		if s.get("id", "") == "puppeteer_berserk" and s.get("flee", false) and is_instance_valid(s.source):
			if can_move():
				velocity = s.source.global_position.direction_to(global_position) * stats.move_speed
				face(global_position + velocity)
			return
	var taunter := taunted_by()
	if taunter != null:
		# Taunted: attack the taunter, nothing else.
		move_goal = null
		attack_target = taunter if valid_target(taunter) else null
	if not valid_target(attack_target):
		attack_target = null
	if recovery_lock > 0.0:
		return
	if attack_starting:
		var t := winding_attack
		var in_reach := valid_target(t) and not t.is_protected() and global_position.distance_to(t.global_position) <= attack_reach(t)
		if not can_attack():
			cancel_attack_windup(true)
		elif attack_committed() or (in_reach and t == attack_target):
			if in_reach:
				face(t.global_position)
				windup_dir = global_position.direction_to(t.global_position)
			windup_left -= delta
			if windup_left <= 0.00001:
				var elapsed := windup_duration
				cancel_attack_windup(true)
				_begin_attack_recovery(elapsed, t)
				if in_reach:
					perform_attack(t, elapsed)
			return
		else:
			cancel_attack_windup()
	if attack_target != null:
		var d := global_position.distance_to(attack_target.global_position)
		if d <= attack_reach(attack_target):
			face(attack_target.global_position)
			if attack_cd <= 0.0 and can_attack() and not attack_target.is_protected():
				if hooks.has("attack_start") and bool(hooks.attack_start.call(self, attack_target)):
					return
				attack_starting = true
				winding_attack = attack_target
				var period := 1.0 / maxf(stats.attack_speed, 0.05)
				var duration := minf(0.45, period * attack_windup_ratio())
				var variant := _attack_variant()
				# An attack_override with "finisher_anim" (Sniff's dagger) plays the "attack_finisher" clip.
				if hooks.has("attack_override"):
					var ov = hooks.attack_override.call(self, attack_target)
					if ov is Dictionary and bool(ov.get("finisher_anim", false)):
						variant = ACT_FINISHER
				begin_windup(ANIM_ATTACK, duration, global_position.direction_to(attack_target.global_position))
				start_action(ANIM_ATTACK, variant, duration, minf(0.3, (period - duration) * 0.8))
				if attack_def.get("lunge") is Dictionary and not attack_def.ranged:
					_send_attack_lunge(attack_target, duration, variant)
			return
		if can_move():
			_move_toward(attack_target.global_position, delta, true)
		return
	if move_goal != null and can_move():
		if _move_toward(move_goal, delta, false):
			move_goal = null


## Moves along a path toward goal. Returns true when arrived.
func _move_toward(goal: Vector2, delta: float, chasing: bool) -> bool:
	path_timer -= delta
	if _path_revision != world.map.path_revision:
		_path_revision = world.map.path_revision
		if stats.get("phase_walls", 0.0) <= 0.0 and not path.is_empty() and (not world.map.has_los(global_position, path[0])
				or not path[-1].is_equal_approx(world.map.nearest_open(goal))):
			path.clear()
	if path.is_empty() or path_goal.distance_to(goal) > (50.0 if chasing else 4.0) or (chasing and path_timer <= 0.0):
		# Stat "phase_walls" above 0: walk straight through terrain (Sniff's Black 9 out of combat).
		path = PackedVector2Array([world.map.clamp_inside(goal)]) if stats.get("phase_walls", 0.0) > 0.0 else world.map.find_path(global_position, goal)
		path_goal = goal
		path_timer = 0.3
	while path.size() > 0 and global_position.distance_to(path[0]) < 6.0:
		path.remove_at(0)
	if path.is_empty():
		return true
	var to := path[0] - global_position
	var spd: float = stats.move_speed
	velocity = to / delta if to.length() < spd * delta else to.normalized() * spd
	if not aim_facing:
		face(path[0])
	return false


func _separate() -> void:
	if stats.get("ghost", 0.0) > 0.0:
		return
	var push := Vector2.ZERO
	var grid: Dictionary = world.separation_grid()
	var my_r := pathing_radius()
	var p := global_position
	var reach: float = my_r + world._sep_max_r
	var c0 := Vector2i(floori((p.x - reach) / world.SEP_CELL), floori((p.y - reach) / world.SEP_CELL))
	var c1 := Vector2i(floori((p.x + reach) / world.SEP_CELL), floori((p.y + reach) / world.SEP_CELL))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			var cell = grid.get(Vector2i(cx, cy))
			if cell == null:
				continue
			for u in cell:
				if u == self:
					continue
				var d: Vector2 = p - u.global_position
				var min_d: float = my_r + u.pathing_radius()
				var l: float = d.length()
				if l < min_d:
					push += (d / l if l > 0.01 else Vector2.from_angle(randf() * TAU)) * (min_d - l)
	velocity += push * 6.0


func attack_reach(t) -> float:
	return stats.attack_range + radius + t.radius


## Host: an attack with "lunge" leans this unit's sprite toward its target just far enough for the weapon to
## meet the target's body in the hit frame (sent to every peer as a "lunge" fx; positions never change).
func _send_attack_lunge(t: Unit, windup: float, variant: int) -> void:
	if sprite_info == null or not is_instance_valid(t):
		return
	var to := t.global_position - global_position
	if to.length() < 1.0:
		return
	var dir := to.normalized()
	var list = _clips("attack_finisher") if variant == ACT_FINISHER else _clips("attack")
	var clip = list[variant % list.size()] if list != null else null
	var need := lean_needed(t, dir, clip, int(clip.hit) if clip != null else 0, attack_def.lunge)
	if need >= 1.0:
		world.fx("lunge", {"v": net_id, "x": dir.x * need, "y": dir.y * need, "at": windup, "r": minf(windup, 0.16),
			"h": 0.06 + float(attack_def.get("hitstop", 0.0)), "b": 0.22, "q": anim_seq})


## How far (px along `dir`) this unit's sprite must lean for the weapon tip ("sword_tip" socket, else about an
## arm and a blade) in `frame` of `clip` to bite into `t`'s body, capped by `spec` {max, max_vertical, bite}.
func lean_needed(t: Unit, dir: Vector2, clip, frame: int, spec: Dictionary) -> float:
	var reach := radius * 1.6
	var tip := socket_offset(clip, frame, sprite_row(dir.angle()), "sword_tip")
	if tip == Vector3.INF:
		tip = socket_offset(clip, frame, sprite_row(dir.angle()), "blade_tip")
	if tip != Vector3.INF:
		reach = maxf(Vector2(tip.x, tip.y).dot(dir), 0.0)
	var near := INF
	for corner in t.body_box():
		near = minf(near, (t.global_position + Vector2(corner) - global_position).dot(dir))
	var mx := float(spec.get("max", 40.0))
	mx = lerpf(mx, float(spec.get("max_vertical", mx)), absf(dir.y))
	return clampf(near + float(spec.get("bite", 10.0)) - reach, 0.0, mx)


## Corners of the unit's visible body relative to its position (about ±0.4 radius wide, from its feet up most
## of its sprite's height; a circle's box for units drawn without sheets).
func body_box() -> Array:
	var hw := radius * 0.4
	if sprite_info == null or _procedural():
		return [Vector2(-hw, -radius * 0.8), Vector2(hw, -radius * 0.8), Vector2(-hw, radius * 0.8), Vector2(hw, radius * 0.8)]
	var feet: float = float(sprite_info.offset.y) * stats.size
	var h: float = float(sprite_info.top) * float(sprite_info.scale) * stats.size * 0.9
	return [Vector2(-hw, feet - h), Vector2(hw, feet - h), Vector2(-hw, feet), Vector2(hw, feet)]


func attack_windup_ratio() -> float:
	# attack "windup_ratio": the share of the attack period spent winding up (a snappier or heavier swing).
	if attack_def.has("windup_ratio"):
		return float(attack_def.windup_ratio)
	return 0.32 if is_champion else 0.40


func valid_target(t) -> bool:
	return is_instance_valid(t) and not t.dead and (t.team != team or berserk_target() == t) and t.targetable() and t.visible_to(team)


func berserk_target() -> Unit:
	for s in statuses:
		if s.get("id", "") == "puppeteer_berserk" and is_instance_valid(s.get("forced_target")):
			return s.forced_target
	return null


func targetable() -> bool:
	return not dead and flags & (F_STASIS | F_UNTARGETABLE) == 0


## Stealthed units (and, with fog of war, unseen ones) can't be clicked or auto-targeted by enemies.
func visible_to(t: int) -> bool:
	if t == team or world == null:
		return true
	return world.can_see(self, t)


func face(p: Vector2) -> void:
	var d := p - global_position
	if absf(d.x) > 2.0:
		facing = signf(d.x)
	if d.length_squared() > 4.0:
		face_angle = d.angle()


func get_level() -> int:
	return 1


func is_protected() -> bool:
	return false


func has_status(t: String) -> bool:
	for s in statuses:
		if s.type == t:
			return true
	return false


func crowd_control_immune() -> bool:
	return false


func cc_immune_to(kind: String) -> bool:
	for s in statuses:
		if s.type == "cc_immunity" and kind in s.get("types", []):
			return true
	return false


## A status applied by an effect with this "id" (optionally only from `src`).
func find_status(id: String, src = null) -> Dictionary:
	for s in statuses:
		if (s.get("id", "") == id or s.type == id) and (src == null or s.source == src):
			return s
	return {}


func remove_status_id(id: String, src = null) -> void:
	var before := statuses.size()
	statuses = statuses.filter(func(s): return not (s.get("id", "") == id and (src == null or s.source == src)))
	if statuses.size() != before:
		stats_dirty = true


## The unit taunting this one (a "taunt" status), or null.
func taunted_by() -> Unit:
	for s in statuses:
		if s.type == "taunt" and s.get("id", "") == "puppeteer_berserk":
			return berserk_target()
		if s.type == "taunt" and is_instance_valid(s.source) and not s.source.dead:
			return s.source
	return null


func can_move() -> bool:
	return not dead and not is_structure and forced == null and stats.move_speed > 0.0 and not has_status("stun") \
		and not has_status("root") and not has_status("stasis") and not has_status("busy") and not has_status("sleep") \
		and not has_status("pin")


func can_attack() -> bool:
	return not dead and forced == null and stats.attack_damage > 0.0 and not has_status("stun") and not has_status("stasis") \
		and not has_status("guard") and not has_status("busy") and not has_status("disarm") and not has_status("sleep")


## `over_attacks`: the ability may interrupt a basic attack that is about to land or recovering.
func can_cast(over_attacks := false, during_dash := false, ignore_guard := false) -> bool:
	return (over_attacks or not attack_action_locked()) and not dead and (forced == null or (during_dash and forced.dash)) and not has_status("stun") and not has_status("silence") \
		and not has_status("stasis") and (ignore_guard or not has_status("guard")) and not has_status("taunt") and not has_status("busy") \
		and not has_status("sleep") and not has_status("no_cast")


func trigger(_event: String, _target = null, _pos = null, _extra := {}, _only := "") -> bool:
	return false


func in_combat() -> bool:
	return world != null and world.time - combat_t < COMBAT_TIME


func enter_combat() -> void:
	if not in_combat():
		combat_start = world.time
	combat_t = world.time


# ---------------------------------------------------------------- attacks ---

func begin_windup(animation: int, duration: float, direction: Vector2, marker := Vector2.ZERO) -> void:
	windup_left = duration
	windup_duration = duration
	windup_dir = direction
	windup_marker = marker
	anim = animation
	set_anim_lock(animation, duration)


func clear_windup() -> void:
	windup_left = 0.0
	anim_lock = 0.0


## Starts an attack or cast animation. Every peer plays it from the replicated anim_* values:
## the clip reaches its "hit" frame after `windup` seconds and stretches over `span` after that
## (an attack's recovery; for casts, set by the dash the cast starts). `clip` names a sprite clip that
## replaces the usual one (an ability's "anim").
func start_action(kind: int, variant: int, windup: float, span := 0.0, clip := "") -> void:
	anim_seq = (anim_seq + 1) % 32768
	anim_act = kind
	anim_variant = variant
	anim_windup = windup
	anim_span = span
	anim_clip = clip
	_action_time = world.time if world != null else 0.0


## Plays a named sprite clip as an action (e.g. "parry"). `hold` keeps walking from cutting it off
## before its committed part (up to "land", else the end) has played. A `windup` (seconds to its "hit"
## frame) holds the cast pose that long. A clip with a "move_variant" plays that clip instead while the
## unit is moving (e.g. a catch over running legs).
func play_clip(clip: String, windup := 0.0, hold := false) -> void:
	if sprite_info != null and sprite_info.clips.has(clip) and velocity.length_squared() > 100.0:
		var mv := str(sprite_info.clips[clip][0].get("move_variant", ""))
		if mv != "" and sprite_info.clips.has(mv):
			clip = mv
	var span := 0.0
	if hold and sprite_info != null and sprite_info.clips.has(clip):
		var c: Dictionary = sprite_info.clips[clip][0]
		var h := maxi(int(c.hit), 0)
		span = float(int(c.land) - h if int(c.land) > int(c.hit) else int(c.frames) - h) / float(c.fps)
	start_action(ANIM_CAST, 0, windup, span, clip)
	if windup > 0.0:
		set_anim_lock(ANIM_CAST, windup + 0.05)


## Cosmetic hit-stop: the sprite freezes (and shivers) for `seconds`; the simulation keeps running. `striker`: this
## unit landed the hit - if its action is a moment short of its hit frame (the sprite clock trails the game clock a
## little), it jumps there first, so the freeze holds the impact pose rather than the swing before it.
func hit_stop(seconds: float, striker := false) -> void:
	_stop = maxf(_stop, seconds)
	if striker and _act_on and anim_windup > 0.0 and _clip_t < anim_windup and anim_windup - _clip_t < 0.12:
		_clip_t = anim_windup


## Cosmetic lean-in: the sprite (never the unit) moves by `vec` px so that it is fully there `at` seconds into the
## action, easing in over the last `rise` seconds before that (with the swing), holds `hold` seconds and eases back
## over `back` seconds. `seq` is the action (anim_seq) it belongs to: it starts with that action's animation on every
## peer, and stops early if another action replaces it or the windup is cancelled.
func lunge(vec: Vector2, at: float, rise: float, hold: float, back: float, seq := -1) -> void:
	_lean = {"vec": vec, "at": maxf(at, 0.0), "rise": clampf(rise, 0.01, maxf(at, 0.01)), "hold": maxf(hold, 0.0),
		"back": maxf(back, 0.01), "t": 0.0, "seq": seq, "on": false, "k": 0.0, "cancelled": false}
	if seq < 0 or (seq == _seen_seq and _act_on):
		_lean.on = true
		_lean.t = _clip_t if seq >= 0 else 0.0


## Lean phases: rise (eased in over `rise` before `at`), hold, back (eased out). Cancelled leans ease back
## from where they got to.
func _tick_lean(dt: float) -> void:
	if _lean.is_empty():
		lean = Vector2.ZERO
		return
	if not bool(_lean.on):
		_lean.t = float(_lean.t) + dt
		if float(_lean.t) > 0.5:      # its action never showed up here
			_lean = {}
			lean = Vector2.ZERO
		return
	var t: float = float(_lean.t) + dt
	_lean.t = t
	if not bool(_lean.cancelled) and t < float(_lean.at) and int(_lean.seq) >= 0 and (int(_lean.seq) != _seen_seq or not _act_on):
		_lean.cancelled = true
		_lean.at = t
		_lean.hold = 0.0
	var at: float = _lean.at
	var k: float
	if t < at:
		var u := clampf((t - (at - float(_lean.rise))) / float(_lean.rise), 0.0, 1.0)
		k = u * u * (3.0 - 2.0 * u)
		_lean.k = k
	else:
		var peak: float = float(_lean.k) if bool(_lean.cancelled) else 1.0
		var u := (t - at - float(_lean.hold)) / float(_lean.back)
		if u <= 0.0:
			k = peak
		elif u < 1.0:
			k = peak * (1.0 - u * u * (3.0 - 2.0 * u))
		else:
			_lean = {}
			lean = Vector2.ZERO
			return
	lean = Vector2(_lean.vec) * k


## Cosmetic bullet time for the body's jump arc: its clock eases to `rate` over `dur` seconds (smoothstep). The host
## slows the real movement by the same time_warp, so every peer sees the same height at the same place.
func warp(rate: float, dur: float) -> void:
	if dur <= 0.0:
		time_warp = rate
		_warp = {}
	else:
		_warp = {"from": time_warp, "to": rate, "t": 0.0, "dur": dur}


func _tick_warp(delta: float) -> void:
	if _warp.is_empty():
		return
	_warp.t = float(_warp.t) + delta
	var u := clampf(float(_warp.t) / float(_warp.dur), 0.0, 1.0)
	time_warp = lerpf(float(_warp.from), float(_warp.to), u * u * (3.0 - 2.0 * u))
	if u >= 1.0:
		_warp = {}


## Cosmetic jump arc: the body rises to `height` above the ground and lands after `seconds`. `from` >= 0
## starts it that high instead (a fall from a hover or a perch), easing down to the resting height.
func start_arc(seconds: float, height: float, from := -1.0) -> void:
	_arc_t = 0.0
	_arc_dur = maxf(seconds, 0.05)
	_arc_h = height
	_arc_from = from


## Stretches the jump arc in progress: from here on it takes `k` times as long (same height and shape).
func stretch_arc(k: float) -> void:
	if _arc_dur > 0.0 and k > 0.0:
		_arc_t *= k
		_arc_dur *= k


## Replays an action animation from an effect: "attack", "cast", "cast_q" ... "cast_r" or "cast_r_recast".
func play_action(action: String, windup := 0.0) -> void:
	if action == "attack":
		start_action(ANIM_ATTACK, _attack_variant(), windup)
		return
	var slot := action.trim_prefix("cast_").trim_suffix("_recast")
	var i := "qwer".find(slot) if slot.length() == 1 else -1
	start_action(ANIM_CAST, ((ACT_RECAST if action.ends_with("_recast") else 1) + i) if i >= 0 else 0, windup)


## Which swing the next basic attack shows: the regular ones take turns, starting over after a pause.
func _attack_variant() -> int:
	if world.time - _last_swing > 2.5:
		_combo = 0
	_last_swing = world.time
	var v := _combo
	_combo = (_combo + 1) % ACT_FINISHER
	return v


func attack_committed() -> bool:
	return attack_starting and windup_left <= windup_duration * 0.45


func attack_action_locked() -> bool:
	return attack_committed() or recovery_lock > 0.0


func cancel_attack_windup(interrupt := false) -> void:
	if not attack_starting or (attack_committed() and not interrupt):
		return
	attack_starting = false
	winding_attack = null
	clear_windup()


func _begin_attack_recovery(elapsed_windup: float, target = null) -> void:
	attack_cd = maxf(0.0, 1.0 / maxf(stats.attack_speed, 0.05) - elapsed_windup)
	var recovery := minf(0.3, attack_cd * 0.8)
	recovery_lock = recovery * 0.45
	if hooks.has("attack_override"):
		var ov = hooks.attack_override.call(self, target)
		if ov is Dictionary:
			recovery_lock = maxf(recovery_lock, float(ov.get("recovery_min", 0.0)))
	set_anim_lock(ANIM_ATTACK, maxf(recovery, recovery_lock))
	kick = windup_dir * 15.0


func perform_attack(t: Unit, _elapsed_windup: float) -> void:
	world.combat_reveal(self, t, true)
	var a: Dictionary = attack_def
	# A character kit can change this one attack ("attack_override" hook: keys to replace, e.g. Sniff's
	# dagger {"ranged": false, "damage_mult": 1.2} against enemies in melee range).
	if hooks.has("attack_override"):
		var ov = hooks.attack_override.call(self, t)
		if ov is Dictionary and not ov.is_empty():
			a = a.duplicate()
			a.merge(ov, true)
	var dmg := attack_damage_against(t)
	if a.has("damage"):
		dmg = maxf(Effects.num(a.damage, attack_ctx(t, a), dmg), 0.0)
	dmg *= float(a.get("damage_mult", 1.0))
	# Decided when the attack starts, like its damage (not when a projectile lands).
	var pierce: bool = a.has("pierce") and Effects.num(a.pierce, attack_ctx(t, a), 0.0) != 0.0
	var crit: bool = stats.crit_chance > 0.0 and not t.is_structure and randf() < stats.crit_chance
	if crit:
		dmg *= stats.crit_damage
	trigger("attack_launch", t, null, {"crit_hit": crit})
	if self is Champion and self.rune_state != null:
		self.rune_state.launch_attack(t)
	if hooks.has("attack_delivery") and bool(hooks.attack_delivery.call(self, t, dmg, crit, a, pierce)):
		return
	if a.ranged:
		var p = world.spawn("projectile", {
			"pos": muzzle(), "dir": (t.global_position - global_position).normalized(), "team": team,
			"radius": a.size * (1.4 if crit else 1.0) * (1.3 if pierce else 1.0), "color": a.color, "sprite": a.sprite, "char": a.char,
			"look": str(a.get("look", "")), "src": net_id, "crit": crit, "pierce": pierce,
		})
		p.init_attack(self, t, dmg, a.speed, crit)
		p.attack = a
		p.attack_pierce = pierce
	elif a.get("leap", false) and global_position.distance_to(t.global_position) > radius + t.radius + 30.0:
		# "leap" (an attack key): a melee attack from further away jumps to the target and lands on arrival.
		var to: Vector2 = t.global_position - global_position
		var length: float = maxf(to.length() - radius - t.radius, 0.0)
		if self is Champion and t is Minion:
			t.note_leap(self)
		start_dash(to.normalized(), length, Effects.num(a.get("leap_speed"), attack_ctx(t, a), 1800.0),
			{"phase_terrain": true, "leap_attack": [t, dmg, crit, a, pierce]}, attack_ctx(t, a))
	else:
		land_attack(t, dmg, crit, a, pierce)


## Where ranged attacks leave from: the sprite's "muzzle" socket in the attack's hit frame if it has one.
func muzzle() -> Vector2:
	var m := action_point("muzzle")
	if m.is_finite():
		return m
	return global_position + Vector2(facing * radius * 0.6, -radius * 0.3)


func attack_damage_against(_t) -> float:
	return stats.attack_damage


## Damage type of a basic attack (`ad`: the attack it was fired with) against `t`.
func attack_damage_type(t, ad: Dictionary) -> String:
	return Effects.damage_type(ad.get("damage_type"), attack_ctx(t, ad), "physical")


## Visual style of this unit's basic-attack hits (see Vfx / World._hit_fx).
func attack_hit_style(a = null) -> String:
	var ad: Dictionary = a if a is Dictionary else attack_def
	var v := str(ad.get("hit_vfx", ""))
	if v != "":
		return v
	if is_structure:
		return "burst"
	if ad.ranged:
		return "twinkle" if is_champion else "spark"
	return "slash" if is_champion or self is Summon else "spark"


## `a` is the attack the hit was fired with (projectiles keep it even if a buff ended meanwhile).
## `shot_dir`: the direction a projectile was flying when it hit (pierce follows it).
func land_attack(t, dmg: float, crit := false, a = null, pierce := false, shot_dir := Vector2.ZERO) -> void:
	if not is_instance_valid(t) or t.dead:
		return
	if t is JunglePlant:
		t.activate(self)
		return
	var ad: Dictionary = a if a is Dictionary else attack_def
	var dir: Vector2 = t.global_position - global_position
	var dtype := attack_damage_type(t, ad)
	if self is Champion and world.treeline != null:
		var execute := TreelineItems.execute_damage(self, t)
		if execute > 0.0:
			dmg = execute
			dtype = "true"
	var hit := {"vfx": attack_hit_style(ad), "col": ad.color, "dir": dir.angle(), "attack": true, "crit": crit}
	if float(ad.get("knock", 0.0)) > 0.0:
		hit.kn = float(ad.knock)
	if str(ad.get("impact", "")) != "":
		hit.im = str(ad.impact)
	var dealt: float = t.take_damage(dmg, self, dtype, hit)
	# "hitstop": attacker and victim freeze for a moment on a landed melee hit (and the attacker's camera punches).
	if dealt > 0.0 and float(ad.get("hitstop", 0.0)) > 0.0 and not ad.ranged:
		world.fx("hitstop", {"v": [net_id, t.net_id], "d": float(ad.hitstop) * (1.35 if crit else 1.0), "p": t.global_position,
			"a": dir.angle(), "s": net_id, "pu": float(ad.get("punch", 0.0)) * (1.4 if crit else 1.0)})
	if pierce:
		_pierce(t, dmg, dtype, ad, crit, shot_dir)
	if not ad.on_hit.is_empty():
		var c := attack_ctx(t, ad)
		c.crit_hit = crit
		c.dmg = dealt
		c.dmg_raw = dmg
		c.onhit = true
		c.pierced = pierce
		if pierce:
			c.pierce_range = Effects.num(ad.get("pierce_range"), c, 350.0)
		Effects.run(ad.on_hit, c)
	on_attack_hit(t, crit)


## A piercing attack also hits every other enemy in a line behind its target, for the same
## damage (without on-hit effects). The line continues the shot's path (`shot_dir`), or for
## melee hits the line from the attacker through the target.
func _pierce(t: Unit, dmg: float, dtype: String, a: Dictionary, crit: bool, shot_dir := Vector2.ZERO) -> void:
	var at: Vector2 = t.global_position
	var dir := shot_dir.normalized() if shot_dir != Vector2.ZERO else (at - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(facing, 0)
	var ctx := attack_ctx(t, a)
	var end := at + dir * Effects.num(a.get("pierce_range"), ctx, 350.0)
	# "pierce_silent": the line is drawn without its sound (the attack brings its own); "pierce_line": false, not at
	# all (the attack's on_hit draws its own, see the "pierced" value of its context).
	if bool(a.get("pierce_line", true)):
		world.fx("beam", {"from": at, "to": end, "color": a.color, "width": 10.0, "team": team, "silent": bool(a.get("pierce_silent", false))})
	for u in world.query_line(at, end, Effects.num(a.get("pierce_width"), ctx, 60.0) * 0.5, team):
		if u != t:
			u.take_damage(dmg, self, dtype, {"vfx": attack_hit_style(a), "col": a.color, "dir": dir.angle(), "crit": crit, "aoe": true})


func attack_ctx(t, a = null) -> Dictionary:
	var tp: Vector2 = t.global_position if is_instance_valid(t) else global_position
	var c := {"caster": self, "team": team, "target": t, "pos": tp, "origin": global_position, "src_slot": "attack",
		"dir": (tp - global_position).normalized(), "ability": "attack", "char": char_id, "color": color, "range": stats.attack_range}
	var ad: Dictionary = a if a is Dictionary else attack_def
	if ad.has("rank"):
		c.rank = ad.rank
	return c


func on_attack_hit(_t, _crit := false) -> void:
	pass


func on_damaged(_amount: float, _src) -> void:
	pass


func on_kill(_victim) -> void:
	pass


# ------------------------------------------------------------ health/CC ---

## Pure target-specific adjustment, shared with read-only attack estimates.
func damage_before_mitigation(amount: float, _source, _hit: Dictionary, _statuses: Array) -> float:
	return amount


## Deals damage after resistances, shields and item/passive hooks. `hit` describes the hit:
## vfx/col/dir (visuals) and flags attack, crit, ability (slot), item, dot, aoe, proc, onhit, raw.
func take_damage(amount: float, source = null, dtype := "physical", hit := {}) -> float:
	if dead or puppet or amount <= 0.0:
		return 0.0
	if flags & (F_STASIS | F_INVULN) or has_status("invulnerable") or has_status("stasis") or is_protected():
		if not is_protected() and is_instance_valid(source) and source != self and source.team != team:
			trigger("blocked", source, null, _hit_vars(hit, amount, dtype))
		return 0.0
	var src = source if is_instance_valid(source) and source != self else null
	amount = damage_before_mitigation(amount, src, hit, statuses)
	# Hitting a stealthed enemy briefly reveals it (as a flashing outline) to the attacker's team.
	if src != null and flags & F_STEALTH and not is_ward and src.team != team and src.team <= 1:
		add_status({"type": "reveal", "time": 1.0, "team": src.team}, src, "hit_reveal_%d" % src.team)
	# Friendly fire (Ava): the attacker gains nothing from hitting its own team.
	var friendly: bool = src != null and _credit_of(src).team == team
	# A character kit may change or negate a hit before anything else (Link's shield and parry).
	if hooks.has("incoming_damage"):
		amount = float(hooks.incoming_damage.call(self, src, amount, dtype, hit))
		if amount <= 0.0 or dead:
			return 0.0
	var raw := bool(hit.get("raw", false))
	if is_ward:
		amount = 1.0 if hit.get("attack", false) else 0.0
		raw = true
	var before_mit := amount
	if hit.get("aoe", false):
		amount *= area_damage_taken
	# "guard" status: minus a flat amount before armor/MR, then only `cut` of the rest (true damage ignores it).
	var guard: Dictionary = find_status("guard") if not statuses.is_empty() else {}
	if not guard.is_empty() and dtype != "true":
		amount = maxf(amount - float(guard.get("flat", 0.0)), 0.0)
	var converted_ratio := 0.0
	if not raw:
		if src != null:
			amount *= src.stats.get("damage_mult", 1.0)
		amount *= stats.get("damage_taken_mult", 1.0)
		if not find_status("press_the_attack").is_empty():
			amount *= 1.12
		before_mit = amount
		var mitigation := 1.0
		if dtype == "physical":
			mitigation = _mitigation(stats.armor, src, true)
		elif dtype == "magic":
			mitigation = _mitigation(stats.magic_resist, src, false)
		if is_champion and src is Champion and src.team != team and src.rune_state != null and src.rune_state.conqueror_active() and not hit.get("proc", false):
			converted_ratio = 0.1 / (0.9 * mitigation + 0.1)
			mitigation = 0.9 * mitigation + 0.1
		amount *= mitigation
		# Item/passive hooks see the damage after armor/MR and may change it.
		var info := {"amount": amount}
		if src is Champion and src.rune_state != null:
			src.rune_state.pre_damage(self, info, hit)
		if self is Champion and self.rune_state != null and src is Unit:
			self.rune_state.defend(src, info, hit, dtype)
		elif self is Champion and self.rune_state != null:
			self.rune_state.check_orb(float(info.amount), dtype)
		if self is Champion and src is Unit:
			RuneState.bond_of_stone(self, src, info, hit)
		var vars := _hit_vars(hit, amount, dtype, before_mit)
		vars["dmg_info"] = info
		vars["_victim"] = self
		if src != null and not friendly:
			src.trigger("deal_damage_pre", self, null, vars)
		vars.dmg = info.amount
		trigger("take_damage_pre", src, null, vars)
		amount = maxf(info.amount, 0.0)
	if not guard.is_empty():
		if dtype != "true":
			amount *= float(guard.get("cut", 1.0))
		if hooks.has("guard_hit"):
			hooks.guard_hit.call(self, src, hit)
	if amount <= 0.0 or dead:
		return 0.0
	var dealt := amount
	# A character kit may take part of a hit elsewhere, after armor/MR and before shields (half of what Yareli
	# takes goes to Merulina). The attacker still dealt all of it; hit.absorbed is what never reached this unit.
	if hooks.has("absorb_damage"):
		amount = clampf(float(hooks.absorb_damage.call(self, src, amount, dtype, hit)), 0.0, dealt)
		if amount < dealt:
			hit = hit.duplicate()
			hit.absorbed = dealt - amount
	for s in statuses:
		if s.type == "shield" and amount > 0.0 and (str(s.get("dtype", "all")) == "all" or s.dtype == dtype or (s.dtype == "true" and converted_ratio > 0.0)):
			var eligible := amount
			if str(s.get("dtype", "all")) != "all" and dtype != "true":
				eligible = amount * (converted_ratio if s.dtype == "true" else 1.0 - converted_ratio)
			var a := minf(s.amount, eligible)
			s.amount -= a
			amount -= a
	hp -= amount
	flash = 0.12
	hurt_t = world.time
	# Sleep: a hit wakes the unit, except damage over time and hits marked "no_wake" (Darkrai's passive).
	if not statuses.is_empty() and not hit.get("dot", false) and not hit.get("no_wake", false) and dealt > 0.0:
		wake(src)
	var credit = src
	if src != null and friendly:
		credit = _credit_of(src)
		if is_champion and credit.hooks.has("ally_damage"):
			credit.hooks.ally_damage.call(credit, self, dealt)
	elif src != null:
		credit = _credit_of(src)
		var vamp: float = src.stats.get("omnivamp", 0.0)
		if credit is Champion and credit.rune_state != null and credit.rune_state.has(8132) and credit.team != team and not is_structure and not is_ward:
			credit.heal(dealt * (0.01 + 0.02 * credit.rune_state.unique.size()) * (1.0 / 3.0 if src is Summon or hit.get("aoe", false) else 1.0), credit, false)
		if converted_ratio > 0.0:
			src.heal(dealt * converted_ratio, src, false)
		if hit.get("attack", false) or hit.get("onhit", false):
			vamp += src.stats.get("lifesteal", 0.0)
		# An ability's own "vamp" (Ava's E): heals at least that much of this hit.
		vamp = maxf(vamp, float(hit.get("vamp", 0.0)))
		if vamp > 0.0 and not is_structure:
			src.heal(dealt * vamp, src, false)
		if credit.is_champion:
			last_champion_hit = credit
			last_champion_hit_time = world.time
			damagers[credit.net_id] = world.time
			if is_champion:
				credit.enter_combat()
				enter_combat()
	world.on_damage(self, dealt, src, dtype, hit)
	if src is Champion and dealt > 0.0 and not str(hit.get("item", "")).is_empty():
		ItemFx.emit(src, str(hit.item), "hit", self)
	if not damage_watchers.is_empty():
		for k in damage_watchers.keys():
			var f = damage_watchers.get(k)
			if f is Callable and f.is_valid():
				f.call(self, src, dealt, dtype, hit)
			else:
				damage_watchers.erase(k)
	var raw_dealt := before_mit
	if src is Champion and src.rune_state != null:
		src.rune_state.dealt(self, dealt, hit)
	if is_champion and src is Champion and src.team != team and hit.get("attack", false) and not statuses.is_empty():
		RuneState.stoneborn_heal(src, self)
	if self is Champion and self.rune_state != null and src is Unit and src.team != team:
		self.rune_state.grasp_combat()
	if self is Champion and self.rune_state != null and src is Champion and src.team != team and hp > 0.0:
		if self.rune_state.has(8444) and not hit.get("proc", false):
			var amount_per_second: float = (6.0 + 0.04 * (stats.max_hp - hp)) / 10.0
			add_status({"type": "hot", "time": 10.0, "tick": 1.0, "interval": 1.0, "amount": amount_per_second}, self, "rune:second_wind")
	if src != null and not friendly:
		src.trigger("deal_damage", self, null, _hit_vars(hit, dealt, dtype, raw_dealt))
		# A character kit's "dealt" hook sees every hit its champion lands (after armor/MR and shields).
		if src.hooks.has("dealt"):
			src.hooks.dealt.call(src, self, dealt, dtype, hit)
	if not dead:
		trigger("take_damage", src, null, _hit_vars(hit, dealt, dtype, raw_dealt))
		if hit.get("attack", false) and src != null:
			trigger("attacked", src, null, _hit_vars(hit, dealt, dtype, raw_dealt))
	if dead:
		return dealt
	if hp <= 0.0 and not _cheat_death():
		die(src)
	elif not dead:
		on_damaged(dealt, src)
	return dealt


## Who gets credit for a unit's damage (summons credit their owner).
static func _credit_of(src: Unit) -> Unit:
	if src is Summon and is_instance_valid(src.owner_unit):
		return src.owner_unit
	return src


## Event values for damage triggers. `before_mit` = the hit before armor/magic resist.
func _hit_vars(hit: Dictionary, amount: float, dtype: String, before_mit := -1.0) -> Dictionary:
	var ab := str(hit.get("ability", ""))
	return {"dmg": amount, "dtype": dtype, "crit_hit": bool(hit.get("crit", false)), "is_attack": bool(hit.get("attack", false)),
		"is_ability": bool(hit.get("spell", ab in ["q", "w", "e", "r"])), "is_dot": bool(hit.get("dot", false)), "is_aoe": bool(hit.get("aoe", false)),
		"is_proc": bool(hit.get("proc", false)), "hit_item": str(hit.get("item", "")), "onhit": bool(hit.get("onhit", false)),
		"exclude_unique": str(hit.get("exclude_unique", "")),
		"hit_ability": ab, "hit_cast": int(hit.get("cast", 0)),
		"dmg_raw": before_mit if before_mit >= 0.0 else amount}


## Damage multiplier from armor / magic resist after the attacker's penetration.
func _mitigation(resist: float, src, physical: bool) -> float:
	var r := resist
	if src != null and r > 0.0:
		if physical:
			r *= 1.0 - clampf(src.stats.get("armor_pen", 0.0), 0.0, 1.0)
			var leth: float = src.stats.get("lethality", 0.0)
			if leth > 0.0:
				r = maxf(r - leth * (0.6 + 0.4 * minf(src.get_level(), 18) / 18.0), 0.0)
		else:
			r *= 1.0 - clampf(src.stats.get("magic_pen_percent", 0.0), 0.0, 1.0)
			r = maxf(r - src.stats.get("magic_pen", 0.0), 0.0)
	return 100.0 / (100.0 + r) if r >= 0.0 else 2.0 - 100.0 / (100.0 - r)


func _cheat_death() -> bool:
	return false


## Heals after healing modifiers (heal_received, grievous wounds). Returns the amount healed.
## Bond of Life soaks up the (already modified) heal before any HP is restored, and while
## heal_to_bond > 0 the heal turns into Bond of Life instead (unless `convert` is false).
func heal(amount: float, _source = null, show := true, convert := true) -> float:
	if dead or puppet or amount <= 0.0:
		return 0.0
	amount *= 1.0 + stats.get("heal_received", 0.0)
	if self is Champion and world.treeline != null and (self as Champion).has_item("spirit_visage"):
		amount *= 1.3
	if _source is Champion and _source.rune_state != null and _source.rune_state.has(6363):
		amount *= 1.1
	if self is Champion and self.rune_state != null and self.rune_state.has(8453):
		amount *= 1.05
	if hp < stats.max_hp * 0.4 and ((self is Champion and self.rune_state != null and self.rune_state.has(8453)) or (_source is Champion and _source.rune_state != null and _source.rune_state.has(8453))):
		amount *= 1.1
	var g := 0.0
	for s in statuses:
		if s.type == "grievous":
			g = maxf(g, s.amount)
	amount *= 1.0 - clampf(g, 0.0, 1.0)
	var conv := clampf(stats.get("heal_to_bond", 0.0), 0.0, 1.0)
	if convert and conv > 0.0:
		if Game.debug_log and amount >= 0.5:
			print("[bond] t=%.2f %s heal %.1f converted to bond" % [world.time, display_name, amount * conv])
		add_bond(amount * conv)
		return 0.0
	if bond > 0.0 and amount > 0.0:
		var paid := minf(bond, amount)
		amount -= paid
		if Game.debug_log:
			print("[bond] t=%.2f %s heal pays off %.1f bond (%.1f left to heal)" % [world.time, display_name, paid, amount])
		set_bond(bond - paid)
	var before := hp
	hp = minf(hp + amount, stats.max_hp)
	if is_champion and hp > before:
		note_support(_source)
	if self is Champion and self.rune_state != null:
		self.rune_state.sustain(hp - before)
	if _source is Champion and _source.rune_state != null and hp > before:
		_source.rune_state.windspeaker(self)
	if self is Champion and self.rune_state != null and self.rune_state.has(9102) and is_instance_valid(_source):
		var excess := maxf(before + amount - float(stats.max_hp), 0.0) * lerpf(0.40, 1.0, self.rune_state.progress())
		if excess > 0.0:
			for s in statuses:
				if s.key == "rune:overheal":
					excess += s.amount
					break
			add_status({"type": "shield", "id": "overheal", "time": 6.0, "amount": minf(excess, 10.0 + stats.max_hp * 0.10)}, self, "rune:overheal")
	if Game.debug_log and hp - before >= 0.5:
		print("[heal] t=%.2f %s +%.1f (raw %.1f)" % [world.time, display_name, hp - before, amount])
	if show and hp - before >= 1.0 and (is_champion or self is Summon):
		world.fx("heal", {"p": global_position, "a": hp - before, "v": net_id, "r": radius,
			"s": _source.net_id if is_instance_valid(_source) and _source is Unit else 0})
	return hp - before


func add_bond(amount: float, cap := -1.0) -> void:
	set_bond(bond + amount, cap)


## Sets Bond of Life (clamped to 0..cap; default cap BOND_CAP x max HP). Paying it off
## completely fires the "bond_cleared" trigger.
func set_bond(value: float, cap := -1.0) -> void:
	if dead or puppet:
		return
	var before := bond
	if value > before:
		var limit: float = cap if cap >= 0.0 else float(stats.max_hp) * BOND_CAP
		bond = maxf(minf(value, limit), before)
	else:
		bond = maxf(value, 0.0)
	if bond < 0.01:
		bond = 0.0
	if Game.debug_log and absf(bond - before) >= 0.5:
		print("[bond] t=%.2f %s bond %.1f -> %.1f (%.0f%% max HP)" % [world.time, display_name, before, bond, 100.0 * bond / maxf(stats.max_hp, 1.0)])
	if before > 0.0 and bond <= 0.0:
		trigger("bond_cleared", self)


func restore_mana(amount: float) -> void:
	if dead or puppet or stats.max_mana <= 0.0:
		return
	mana = clampf(mana + amount, 0.0, stats.max_mana)


## The engine death puff, unless a character rule replaces it: the victim's rules "death_fx", else (not for
## structures) the killer's rules "kill_fx". "none" skips it; any other value names a kit fx kind (Kits.add_fx)
## that gets {"k": "death", "c": the rule owner's net id, "v": victim id, "p", "r", "kind", "col"} instead.
func death_fx(killer = null) -> void:
	var how := str(fx_rule("death_fx", ""))
	var owner_id := net_id
	if how == "" and not is_structure and killer is Unit and is_instance_valid(killer) and killer != self:
		how = str((killer as Unit).fx_rule("kill_fx", ""))
		owner_id = (killer as Unit).net_id
	if how == "" or how == "quiet":
		# "quiet" (victim's own rule): the engine death flash/sparks without the smoke (the death clip + VFX layer carry it).
		var dfx := {"p": global_position, "r": radius, "c": color, "k": kind, "v": net_id}
		if how == "quiet":
			dfx.q = true
		world.fx("death", dfx)
	elif how != "none":
		world.fx(how, {"k": "death", "c": owner_id, "v": net_id, "p": global_position, "r": radius, "kind": kind,
			"col": color})


func die(killer = null) -> void:
	if dead:
		return
	dead = true
	death_time = world.time
	cancel_attack_windup(true)
	recovery_lock = 0.0
	clear_windup()
	hp = 0.0
	forced = null
	attack_target = null
	move_goal = null
	velocity = Vector2.ZERO
	shield = 0.0
	bond = 0.0
	anim = ANIM_DEAD
	flags = F_DEAD
	if is_structure:
		collision_layer = 0
	death_fx(killer)
	# Kill/takedown triggers may still look at the victim's marks; clear them afterwards.
	world.on_unit_died(self, killer if is_instance_valid(killer) else null)
	statuses = statuses.filter(func(s): return s.get("persist", false))
	stats_dirty = true
	damagers.clear()
	_on_death()


func _on_death() -> void:
	pass


func add_status(s: Dictionary, source = null, key := "") -> void:
	if dead or puppet:
		return
	if is_structure and not s.type in ["shield", "buff", "hot", "mark"]:
		return
	if s.type in CC_TYPES and (crowd_control_immune() or has_status("stasis") or has_status("invulnerable")) and source != self:
		if is_instance_valid(source) and source.team != team:
			trigger("blocked", source, null, {"cc": s.type})
		return
	if s.type in CC_TYPES and is_instance_valid(source) and source.team != team and cc_immune_to(s.type):
		return
	# Unstoppable (e.g. G.'s R): enemy stuns, roots, silences and taunts don't land (slows still do).
	if s.type in CC_TYPES and s.type != "slow" and has_status("unstoppable") and is_instance_valid(source) and source.team != team:
		return
	# A character kit may refuse enemy crowd control (Link's parry).
	if s.type in CC_TYPES and hooks.has("incoming_status") and is_instance_valid(source) and source.team != team \
			and not bool(hooks.incoming_status.call(self, s, source)):
		return
	s["source"] = source if is_instance_valid(source) else null
	if is_instance_valid(source) and source is Champion:
		s["_source_team"] = source.team
		s["_source_character"] = source.char_id
	if s.get("id", "") == "puppeteer_berserk":
		cancel_attack_windup(true)
		attack_target = null
		move_goal = null
	if s.type in ["stun", "root", "taunt", "sleep", "pin"]:
		s.time = PrismaticItems.cc_duration(source, self, float(s.time))
	s["key"] = key
	if is_champion and is_instance_valid(source):
		var credit := _credit_of(source)
		if credit is Champion and credit.team != team and s.type in CC_TYPES:
			last_champion_hit = credit
			last_champion_hit_time = world.time
			damagers[credit.net_id] = world.time
			credit.last_champion_damage_at = world.time
			credit.enter_combat()
			enter_combat()
		elif s.type in ["buff", "shield", "hot"]:
			note_support(source)
	if source is Champion and source.rune_state != null and s.type in ["slow", "root", "stun"]:
		source.rune_state.crowd_control(self, s.type in ["root", "stun"], float(s.time))
	if self is Champion and self.rune_state != null and s.type == "shield":
		self.rune_state.sustain(0.0, true)
	if self is Champion and self.rune_state != null and self.rune_state.has(8401) and s.type == "shield":
		self.rune_state.state.bash = s.amount
		self.rune_state.state.bash_end = world.time + float(s.time) + 2.0
	stats_dirty = true
	if key != "":
		for i in statuses.size():
			var old: Dictionary = statuses[i]
			if old.key == key and old.type == s.type:
				if s.has("tick") and old.has("tick"):
					s.tick = minf(s.tick, old.tick)
				if s.get("keep_longer", false):
					s.time = maxf(s.time, old.time)
				if s.has("max_stacks"):
					s.stacks = mini(int(old.get("stacks", 0)) + int(s.get("add_stacks", 1)), int(s.max_stacks))
					_apply_stacks(s)
					if not bool(s.get("refresh", true)):
						s.time = old.time
				statuses[i] = s
				return
	if s.has("max_stacks"):
		s.stacks = mini(int(s.get("add_stacks", 1)), int(s.max_stacks))
		_apply_stacks(s)
	statuses.append(s)
	if s.type == "stun" or s.type == "stasis":
		_interrupted()


func note_support(source) -> void:
	if not is_instance_valid(source) or not (source is Unit):
		return
	var credit := _credit_of(source)
	if credit is Champion and credit != self and credit.team == team:
		supporters[credit.net_id] = world.time


func _apply_stacks(s: Dictionary) -> void:
	if s.type != "buff" or not s.has("per_add"):
		return
	var n := float(s.stacks)
	s.add = {}
	s.mult = {}
	for k in s.per_add:
		s.add[k] = s.per_add[k] * n
	for k in s.per_mult:
		s.mult[k] = 1.0 + (s.per_mult[k] - 1.0) * n


func _interrupted() -> void:
	cancel_attack_windup(true)
	recovery_lock = 0.0


## Ends every "sleep" status at once (a hit landed). Each one's `on_wake` effects run as whoever put the unit
## to sleep, aimed at this unit (e.g. Darkrai's E: bonus damage), and the unit carries a "woke" mark for
## WAKE_GRACE seconds (expressions: t_has_any('woke')).
func wake(by = null) -> void:
	var slept: Array = statuses.filter(func(s): return s.type == "sleep")
	if slept.is_empty():
		return
	statuses = statuses.filter(func(s): return s.type != "sleep")
	stats_dirty = true
	add_status({"type": "mark", "id": "woke", "time": WAKE_GRACE}, by if is_instance_valid(by) else null, "woke")
	if Game.debug_log:
		print("[status] t=%.2f %s wakes up" % [world.time, display_name])
	for s in slept:
		var fx = s.get("on_wake")
		if fx is Array and not fx.is_empty() and s.get("wake_ctx") is Dictionary and is_instance_valid(s.source):
			# Runs after the waking hit has been counted (bonus damage is a hit of its own).
			var c: Dictionary = Effects.sub(s.wake_ctx, {"target": self, "pos": global_position, "origin": global_position})
			world.schedule(0.0, func():
				if not dead:
					Effects.run(fx, c))


func cleanse(cc_only := false) -> void:
	var types: Array = CC_TYPES if cc_only else HARD_CC
	# Suppression (a stun with "suppress") can't be cleansed.
	statuses = statuses.filter(func(s): return not s.type in types or bool(s.get("suppress", false)))
	stats_dirty = true


func _update_statuses(delta: float) -> void:
	if statuses.is_empty():
		shield = 0.0
		shield_guard = 0.0
		return
	for s in statuses.duplicate():
		s.time -= delta
		if s.type == "shield" and s.has("decay"):
			s.amount = maxf(s.amount - s.decay * delta, 0.0)
		elif s.type == "slow" and s.has("decay_from"):
			s.amount = lerpf(float(s.get("decay_to", 0.0)), float(s.decay_from), clampf(s.time / s.total, 0.0, 1.0))
			stats_dirty = true
		elif s.type == "drowsy":
			stats_dirty = true   # its slow grows every frame
			if s.time <= 0.0 and float(s.get("sleep", 0.0)) > 0.0:
				# Drowsy ran out (not removed): the unit falls asleep.
				var sl := {"type": "sleep", "time": float(s.sleep)}
				for k in ["id", "on_wake", "wake_ctx"]:
					if s.has(k):
						sl[k] = s[k]
				add_status(sl, s.source, str(s.key))
		if s.type == "dot" or s.type == "hot":
			s.tick -= delta
			if s.tick <= 0.0:
				s.tick += s.interval
				if s.type == "dot":
					if s.has("live") and is_instance_valid(s.source):
						s.amount = Effects.dmg_num(s.live, Effects.sub(s.live_ctx, {"target": self}), s.amount) if s.type == "dot" else Effects.num(s.live, Effects.sub(s.live_ctx, {"target": self}), s.amount)
					take_damage(s.amount * s.interval, s.source, s.dtype, {"vfx": "dot", "col": s.get("col", Color(1, 0.5, 0.2)),
						"dot": true, "ability": s.get("src_slot", ""), "item": s.get("item", ""), "raw": s.get("raw", false),
						"proc": s.get("proc", false), "vamp": s.get("vamp", 0.0)})
					if dead:
						return
				else:
					heal(s.amount * s.interval, s.source, false)
	var before := statuses.size()
	statuses = statuses.filter(func(s): return s.time > 0.0 and not (s.type == "shield" and s.amount <= 0.0))
	if statuses.size() != before:
		stats_dirty = true
	shield = 0.0
	shield_guard = 0.0
	for s in statuses:
		if s.type == "shield":
			shield += s.amount
			if not s.get("quiet", false):
				shield_guard += s.amount


## Optional hook for subclasses to add flat stats (into st) and multipliers (into mult).
func _extra_stats(_st: Dictionary, _mult: Dictionary) -> void:
	pass


func recompute_stats() -> void:
	var old_max: float = stats.get("max_hp", base_stats.max_hp)
	var old_mana: float = stats.get("max_mana", 0.0)
	var st := base_stats.duplicate()
	var mult := {}
	_extra_stats(st, mult)
	var slow := 0.0
	var slow_add := 0.0   # "additive" slows stack on top of the strongest one (Sniff's extra slow)
	for s in statuses:
		if s.type == "buff":
			for k in s.add:
				st[k] = float(st.get(k, 0.0)) + s.add[k]
	for cv in stat_conversions:   # rules.stat_conversions: e.g. Null's lethality -> AD
		if not bool(cv.get("final", false)):
			st[cv.to] = float(st.get(cv.to, 0.0)) + float(st.get(cv.from, 0.0)) * float(cv.ratio)
	for s in statuses:
		if s.type == "buff":
			for k in s.mult:
				mult[k] = float(mult.get(k, 1.0)) * s.mult[k]
		elif s.type == "slow":
			if s.get("additive", false):
				slow_add += s.amount
			else:
				slow = maxf(slow, s.amount)
		elif s.type == "guard":
			slow = maxf(slow, float(s.get("slow", 0.0)))
		elif s.type == "drowsy":
			# Drowsy: the slow grows from 0 to its full `slow` over the drowsy time.
			slow = maxf(slow, float(s.get("slow", 0.0)) * clampf(1.0 - float(s.time) / maxf(float(s.get("total", 1.0)), 0.01), 0.0, 1.0))
	if not mult.is_empty():
		pre_mult = st.duplicate()
	elif not pre_mult.is_empty():
		pre_mult = {}
	for k in mult:
		st[k] = float(st.get(k, 0.0)) * mult[k]
	if mult.has("attack_speed") and st.has("attack_speed_ratio"):
		st.attack_speed_ratio *= float(mult.attack_speed)
	for cv in stat_conversions:   # "final": true converts the stat after multipliers (Rabadon's AP counts)
		if bool(cv.get("final", false)):
			st[cv.to] = float(st.get(cv.to, 0.0)) + float(st.get(cv.from, 0.0)) * float(cv.ratio)
	for k in size_from_stats:
		st.size = float(st.get("size", 1.0)) + float(st.get(k, 0.0)) * float(size_from_stats[k])
	_finish_attack_speed(st)
	slow = minf(slow + slow_add, 0.99)
	slow *= 1.0 - clampf(st.slow_resist, 0.0, 1.0)
	var ms: float = st.move_speed * maxf(1.0 + st.move_speed_bonus, 0.0) * (1.0 - slow)
	if self is Champion and self.rune_state != null and self.rune_state.has(8234):
		var unslowed: float = st.move_speed * maxf(1.0 + st.move_speed_bonus, 0.0)
		self.rune_state.adaptive(st, maxf(unslowed - base_stats.move_speed, 0.0) * 0.16)
	var fixed_ms := float(st.get("move_speed_override", 0.0))
	if fixed_ms > 0.0:
		ms = fixed_ms * (1.0 - slow)
	elif ms > 490.0:
		ms = 475.0 + (ms - 490.0) * 0.5
	elif ms > 415.0:
		ms = 415.0 + (ms - 415.0) * 0.8
	elif ms > 0.0 and ms < 220.0:
		ms = 110.0 + ms * 0.5
	if fixed_ms <= 0.0:
		ms += float(st.get("move_speed_uncapped", 0.0)) * (1.0 - slow)   # speed that skips the soft cap (slows still apply)
	st.move_speed = maxf(ms, 0.0)
	st.max_hp = maxf(st.max_hp, 1.0)
	st.size = clampf(st.size, 0.2, 6.0)
	if size_scales_range:
		st.attack_range = float(st.attack_range) * st.size
	stats = st
	if st.max_hp > old_max and not dead:
		hp += st.max_hp - old_max
	hp = minf(hp, st.max_hp)
	if st.max_mana > old_mana and not dead:
		mana += st.max_mana - old_mana
	mana = clampf(mana, 0.0, st.max_mana)
	set_radius(base_radius * st.size)
	if not is_structure:
		collision_mask = 0 if st.get("phase_walls", 0.0) > 0.0 else 1
	_refresh_attack()
	stats_dirty = false


func _finish_attack_speed(st: Dictionary) -> void:
	var ratio := float(st.get("attack_speed_ratio", st.attack_speed))
	if self is Champion:
		st.attack_speed_cap += ratio * float(self.handicaps.get("stats", {}).get("bonus_attack_speed", 0.0))
	st.attack_speed = minf(maxf(st.attack_speed + ratio * st.bonus_attack_speed, st.attack_speed * 0.1), st.attack_speed_cap)


## Buffs with an "attack" override replace the basic attack while they last (the newest wins),
## and buffs with an "anim_set" switch the sprite's animation set the same way.
func _refresh_attack() -> void:
	var ov = null
	var aset := ""
	for s in statuses:
		if s.type == "buff" and s.has("attack"):
			ov = s.attack
		if s.type == "buff" and s.has("anim_set"):
			aset = str(s.anim_set)
	anim_set = aset
	if ov == null:
		if own_attack != null:
			attack_def = own_attack
			own_attack = null
		return
	if own_attack == null:
		own_attack = attack_def
	var a: Dictionary = own_attack.duplicate()
	a.merge(ov, true)
	attack_def = a


func pathing_radius() -> float:
	return base_pathing_radius * float(stats.size) if is_champion else radius


func selection_radius() -> float:
	return base_selection_radius if is_champion else radius


func set_radius(r: float) -> void:
	radius = r
	if collider != null:
		(collider.shape as CircleShape2D).radius = pathing_radius() if is_champion else r * (0.9 if is_structure else 0.6)


func _compute_flags() -> int:
	var f := 0
	for s in statuses:
		match s.type:
			"stun": f |= F_STUN
			"root", "pin": f |= F_ROOT
			"slow": f |= F_SLOW
			"silence": f |= F_SILENCE
			"invulnerable": f |= F_INVULN
			"buff":
				# "quiet_fx" buffs (the kit's VFX layer shows them) set no flag: no status particles, here and on guests.
				if not s.get("hidden", false) and not s.get("quiet_fx", false):
					f |= F_DEBUFF if is_instance_valid(s.source) and s.source.team != team else F_BUFF
			"dot": f |= F_DOT
			"hot": f |= F_HOT
			"stasis": f |= F_STASIS | F_INVULN
			"stealth": f |= F_STEALTH
			"spellshield": f |= F_SPELLSHIELD
			"grievous": f |= F_GRIEVOUS
			"untargetable": f |= F_UNTARGETABLE
			"reveal": f |= F_REVEAL0 << clampi(int(s.get("team", 0)), 0, 1)
			"sleep": f |= F_SLEEP
			"drowsy": f |= F_DROWSY
	if forced != null and not forced.dash:
		f |= F_AIR
	if dead:
		f |= F_DEAD
	if is_protected():
		f |= F_PROTECTED
	return f


# -------------------------------------------------------- forced movement ---

## `force`: moves the unit even while it is pinned (the effect that pinned it moving it, e.g. Link's Hookshot).
## `src`: who pushes it (a kit's "incoming_status" hook may refuse enemy knockbacks, e.g. Link's parry);
## `slot`: the ability slot it comes from ("r" for an ultimate), passed on to that hook.
func knockback(vec: Vector2, dur: float, force := false, src = null, slot := "") -> void:
	if dead or puppet or is_structure or has_status("unstoppable") or crowd_control_immune() or cc_immune_to("displacement"):
		return
	if has_status("pin") and not force:
		return
	if src is Unit and src.team != team and hooks.has("incoming_status") \
			and not bool(hooks.incoming_status.call(self, {"type": "knockback", "vec": vec, "time": dur, "src_slot": slot}, src)):
		return
	dur = PrismaticItems.cc_duration(src, self, dur)
	forced = {"vel": vec / dur, "time": dur, "dash": false}
	path = PackedVector2Array()
	_interrupted()


func start_dash(dir: Vector2, length: float, speed: float, e: Dictionary, ctx: Dictionary) -> void:
	if dead:
		return
	cancel_attack_windup(true)
	recovery_lock = 0.0
	forced = {"vel": dir * speed, "time": length / speed, "dash": true, "e": e, "ctx": ctx, "hit": {}}
	path = PackedVector2Array()
	face(global_position + dir)
	if anim_act == ANIM_CAST and world != null and world.time - _action_time <= anim_windup + 0.05:
		anim_span = maxf(length, 0.0) / maxf(speed, 1.0)
	if length <= 0.0:
		_end_forced()


func _forced_process(delta: float) -> void:
	var f: Dictionary = forced
	velocity = f.vel
	# Dashes fly over terrain unless their effect sets "phase_terrain": false; knockbacks don't.
	var phased: bool = f.dash and bool(f.e.get("phase_terrain", true))
	var collided := false
	var walled := false
	if phased or f.get("phase", false):   # "phase": knockbacks with "over_walls"
		global_position += velocity * minf(delta, float(f.time))
	elif f.dash and bool(f.e.get("precise_distance", false)):
		collided = move_and_collide(velocity * minf(delta, float(f.time))) != null
	else:
		move_and_slide()
		collided = get_slide_collision_count() > 0
		if collided and f.has("on_wall"):
			# Terrain and "wall" effects are plain physics bodies; structures (towers) are units.
			for i in get_slide_collision_count():
				if not (get_slide_collision(i).get_collider() is Unit):
					walled = true
	f.time -= delta
	if f.dash and f.e.has("on_hit"):
		var e: Dictionary = f.e
		var hr: float = radius + 10.0
		if e.has("hit_radius"):
			hr = Effects.num(e.hit_radius, f.ctx, hr)
		for u in world.query(global_position, hr, team, str(e.get("affects", "enemies")), bool(e.get("hits_structures", false))):
			if u == self or f.hit.has(u.net_id):
				continue
			f.hit[u.net_id] = true
			Effects.run(e.on_hit, Effects.sub(f.ctx, {"target": u, "pos": u.global_position, "origin": global_position}))
			if not is_same(forced, f):
				return
			if bool(e.get("stop_on_hit", false)) and (str(e.get("stop_on", "")) != "champions" or u.is_champion):
				f.time = 0.0
				break
	if is_same(forced, f) and (f.time <= 0.0 or collided):
		_end_forced()
		if walled and not dead:
			Effects.run(f.on_wall, Effects.sub(f.wall_ctx, {"target": self, "pos": global_position, "origin": global_position}))


func _end_forced() -> void:
	var f = forced
	forced = null
	velocity = Vector2.ZERO
	if f != null and f.dash and bool(f.e.get("phase_terrain", true)):
		_settle_on_open_ground()
	if f != null and f.dash and f.e.has("leap_attack") and not dead and world != null:
		var la: Array = f.e.leap_attack
		land_attack(la[0], la[1], la[2], la[3], la[4])
	if f != null and f.dash and not dead and f.e.has("on_end"):
		Effects.run(f.e.on_end, Effects.sub(f.ctx, {"pos": global_position, "origin": global_position}))


## After crossing terrain, a dash that ended inside a wall or a structure lands on the nearest
## walkable spot instead.
func _settle_on_open_ground() -> void:
	if world == null or world.map == null:
		return
	var p := global_position
	var blocked := world.map.blocked_at(p, pathing_radius())
	if not blocked:
		for s in world.structures:
			if s != self and not s.dead and p.distance_to(s.global_position) < s.radius * 0.9 + pathing_radius():
				blocked = true
				break
	if blocked:
		global_position = world.map.nearest_open(p)


func teleport(p: Vector2) -> void:
	if self is Champion and self.rune_state != null and p.distance_to(global_position) <= 1200.0:
		self.rune_state.state.dash_end = world.time + 4.0
	global_position = p
	path = PackedVector2Array()
	forced = null


func set_anim_lock(a: int, t: float) -> void:
	anim_lock = t
	anim_lock_kind = a


func _update_anim() -> void:
	if dead:
		anim = ANIM_DEAD
	elif anim_lock_kind == ANIM_ATTACK and not attack_starting and recovery_lock <= 0.0 and velocity.length_squared() > 100.0:
		anim_lock = 0.0
		anim = ANIM_WALK
	elif anim_lock_kind == ANIM_CAST and anim_lock > 0.0 and windup_left <= 0.0 and forced == null and velocity.length_squared() > 100.0:
		# A cast that went off doesn't hold its pose while the unit walks away (it would skate): the clip
		# cuts into the walk (see _action_cancelled; clips with a "land" mark finish their committed part).
		anim_lock = 0.0
		anim = ANIM_WALK
	elif anim_lock > 0.0:
		anim = anim_lock_kind
	elif velocity.length() > 10.0:
		anim = ANIM_WALK
	else:
		anim = ANIM_IDLE

# ---------------------------------------------------------------- network ---

func net_state() -> PackedFloat32Array:
	# anim (0-4) and the animation set (index into sprite_info.sets, 0 = none) share one value.
	var set_idx := 0
	var clip_idx := 0
	if sprite_info != null:
		if anim_set != "":
			set_idx = sprite_info.get("sets", []).find(anim_set) + 1
		if anim_clip != "":
			clip_idx = sprite_info.get("names", []).find(anim_clip) + 1
	# A shield made only of "quiet" shields goes out negative, so guests know not to draw the guard pose/circle.
	var net_shield := -shield if shield > 0.0 and shield_guard <= 0.0 else shield
	return PackedFloat32Array([global_position.x, global_position.y, hp, stats.max_hp, net_shield, flags, facing, anim + 8 * set_idx, stats.size, bond,
		windup_left, windup_duration, windup_dir.x, windup_dir.y, windup_marker.x, windup_marker.y,
		stats.attack_damage, stats.armor, stats.magic_resist, stats.move_speed, stats.attack_range,
		face_angle, anim_act + 4 * anim_variant + 256 * anim_seq, anim_windup, anim_span, clip_idx])


func apply_net_state(s: PackedFloat32Array) -> void:
	var p := Vector2(s[0], s[1])
	if p.distance_to(global_position) > 300.0:
		global_position = p
	net_from = global_position
	net_to = p
	net_t = 0.0
	if s[2] < hp - 0.5:
		flash = 0.12
	hp = s[2]
	stats.max_hp = s[3]
	shield = absf(s[4])
	shield_guard = shield if s[4] >= 0.0 else 0.0
	flags = int(s[5])
	facing = s[6]
	anim = int(s[7]) % 8
	var set_idx := int(s[7]) / 8
	var sets: Array = sprite_info.get("sets", []) if sprite_info != null else []
	anim_set = sets[set_idx - 1] if set_idx > 0 and set_idx <= sets.size() else ""
	if absf(stats.size - s[8]) > 0.001:
		stats.size = s[8]
		set_radius(base_radius * s[8])
	bond = s[9]
	windup_left = s[10]
	windup_duration = s[11]
	windup_dir = Vector2(s[12], s[13])
	windup_marker = Vector2(s[14], s[15])
	stats.attack_damage = s[16]
	stats.armor = s[17]
	stats.magic_resist = s[18]
	stats.move_speed = s[19]
	stats.attack_range = s[20]
	face_angle = s[21]
	var code := int(s[22])
	anim_act = code % 4
	anim_variant = (code / 4) % 64
	anim_seq = code / 256
	anim_windup = s[23]
	anim_span = s[24]
	var names: Array = sprite_info.get("names", []) if sprite_info != null else []
	var ci := int(s[25]) if s.size() > 25 else 0
	anim_clip = names[ci - 1] if ci > 0 and ci <= names.size() else ""
	if not _synced:
		_synced = true
		_seen_seq = anim_seq
		_shown_set = anim_set
	dead = flags & F_DEAD != 0


# ---------------------------------------------------------------- visuals ---

## Sockets (sprite.json "sockets"): named points on the character in every frame. Offset of socket `name`
## in frame `frame` of `clip` seen in direction row `row`: x/y in px from the unit's position (sprite offset,
## scale and size applied; lean, kick and lift not included), z = px toward the camera. Vector3.INF if the
## sprite has no such socket. `yaw`: the character has turned that far (radians) from the row's direction about
## its upright axis (a model that doesn't face along a sheet row, see turned()).
func socket_offset(clip, frame: int, row: int, socket_name: String, yaw := 0.0) -> Vector3:
	if sprite_info == null or not (clip is Dictionary):
		return Vector3.INF
	var si = sprite_info.get("socket_index", {}).get(socket_name)
	var sk: Dictionary = clip.get("sockets", {})
	if si == null or sk.is_empty():
		return Vector3.INF
	var d: Array = sk.d
	var arr: PackedFloat32Array = d[clampi(row, 0, d.size() - 1)]
	var i: int = (clampi(frame, 0, int(clip.frames) - 1) * int(sprite_info.socket_names.size()) + int(si)) * 3
	var s: float = sprite_info.scale * stats.size
	var off: Vector2 = sprite_info.offset * stats.size
	var p := turned(Vector3(arr[i], arr[i + 1], arr[i + 2]), yaw)
	return Vector3(off.x + p.x * s, off.y + p.y * s, p.z * s)


## A point of a sheet row (px from the anchor: x to the right, y down, z toward the camera) once the character
## has turned `yaw` radians about its upright axis (clockwise on screen), as that row's camera sees it. The rows
## of a sheet are one pose seen from all around, so a single row holds the sockets for every facing of a model.
func turned(p: Vector3, yaw: float) -> Vector3:
	if yaw == 0.0 or sprite_info == null or not (sprite_info.get("model") is Dictionary):
		return p
	var tilt := deg_to_rad(float(sprite_info.model.tilt))
	var toward := p.z * sin(tilt) + p.y * cos(tilt)      # on the ground, toward the camera
	var up := p.z * cos(tilt) - p.y * sin(tilt)
	var x := p.x * cos(yaw) - toward * sin(yaw)
	toward = p.x * sin(yaw) + toward * cos(yaw)
	return Vector3(x, toward * cos(tilt) - up * sin(tilt), toward * sin(tilt) + up * cos(tilt))


## World position of socket `name` in the frame shown right now (with lean, kick and lift), Vector2.INF if unknown.
## A model is posed between two frames of its sheet: so is the socket.
func socket(socket_name: String) -> Vector2:
	if sprite == null or shown_clip == null:
		return Vector2.INF
	var o := socket_offset(shown_clip, sprite.frame, _row, socket_name, _yaw_shown)
	if o == Vector3.INF:
		return Vector2.INF
	var part := _frame_shown - float(sprite.frame)
	if _modelled and part > 0.0:
		var next := sprite.frame + 1
		if next >= int(shown_clip.frames):
			next = 0 if bool(shown_clip.loop) else int(shown_clip.frames) - 1
		o = o.lerp(socket_offset(shown_clip, next, _row, socket_name, _yaw_shown), minf(part, 1.0))
	return global_position + _body_offset() + Vector2(o.x, o.y).rotated(_aim_shown)


## Where socket `socket_name` is in the hit frame of the action shown right now (else in the frame shown), in world
## space with the sprite's lean and lift; Vector2.INF without sockets. Things released on the hit frame (a thrown
## item, a shot) start there even if the sprite has moved on a frame or two.
func action_socket(socket_name: String) -> Vector2:
	if sprite == null or shown_clip == null:
		return Vector2.INF
	var f: int = int(shown_clip.hit) if _act_on and int(shown_clip.hit) >= 0 else sprite.frame
	var yaw := _yaw_shown
	var turn := _aim_shown
	if _act_on and aims(shown_clip):
		# an aimed clip in full aim: the model turns itself, a sheet's frame is turned as a picture
		yaw = angle_difference(row_angle(_row), aim_yaw(shown_clip, face_angle)) if _modelled else 0.0
		turn = 0.0 if _modelled else aim_turn(shown_clip, _row, face_angle)
	var o := socket_offset(shown_clip, f, _row, socket_name, yaw)
	if o == Vector3.INF:
		return Vector2.INF
	return global_position + _body_offset() + Vector2(o.x, o.y).rotated(turn)


## Where the weapon tip ("sword_tip") is in the hit frame of the action shown right now (else in the frame shown),
## in world space with the sprite's lean; Vector2.INF without sockets.
func weapon_tip() -> Vector2:
	var p := action_socket("sword_tip")
	return p if p != Vector2.INF else action_socket("blade_tip")


## Where socket `socket_name` is in the hit frame of the latest attack / cast (its first frame without a "hit"
## mark), toward the way the unit faces. Worked out from the clip data alone, so the host can use it for where
## a shot leaves a weapon even while its own sprite is off-screen. Vector2.INF without sockets. It is where this
## screen draws it: a unit drawn from its model here turns differently than one drawn from its sheets.
func action_point(socket_name: String) -> Vector2:
	if sprite_info == null or not sprite_info.get("socket_index", {}).has(socket_name):
		return Vector2.INF
	var c = _action_clip()
	if not (c is Dictionary):
		return Vector2.INF
	var hit := maxi(int(c.hit), 0)
	if _from_model(c):
		var yaw := aim_yaw(c, face_angle) if aims(c) else model_yaw(face_angle)
		var near := sprite_row(yaw)
		var m := socket_offset(c, hit, near, socket_name, angle_difference(row_angle(near), yaw))
		return global_position + Vector2(m.x, m.y) if m != Vector3.INF else Vector2.INF
	var row := aim_row(c, face_angle) if aims(c) else sprite_row(face_angle)
	var o := socket_offset(c, hit, row, socket_name)
	if o == Vector3.INF:
		return Vector2.INF
	return global_position + Vector2(o.x, o.y).rotated(aim_turn(c, row, face_angle) if aims(c) else 0.0)


## Whether clip `c` is drawn from the unit's model here (it has one, with an animation for the clip).
func _from_model(c: Dictionary) -> bool:
	return model_view != null and sprite_info.get("model") is Dictionary and model_view.animation_of(c) != ""


## True while this screen draws the unit from its 3D model (see ModelView) rather than from its sheets: effects
## that are painted into the sheets' frames (a muzzle flash) are missing then.
func modelled() -> bool:
	return _modelled


## The direction (radians) sheet row `row` shows.
func row_angle(row: int) -> float:
	return row * TAU / maxi(int(sprite_info.dirs), 1) + float(sprite_info.first_dir)


## How the unit's model is turned to show facing `angle` (radians; 0 = to the right, a quarter turn = toward
## the camera): along the sheet row for it; exactly along it with --models=smooth; and a model with "facing":
## "screen" so that it looks along `angle` as it is seen on screen. The sheets' camera looks down at an angle, which
## flattens every direction but left and right (a model facing 45 degrees looks like 34), while the game
## moves things over the screen undistorted: turned a little further, the model looks where it shoots and walks.
func model_yaw(angle: float) -> float:
	if int(sprite_info.dirs) == 1:
		return PI if facing < 0.0 else 0.0
	var m: Dictionary = sprite_info.model
	if str(m.get("facing", "")) == "screen":
		return atan2(sin(angle), cos(angle) * cos(deg_to_rad(float(m.tilt))))
	return angle if ModelView.turns_freely() else row_angle(sprite_row(angle))


## How the model is turned for aimed clip `c` so that its aim line is seen pointing exactly along `angle`: the
## model's answer to aim_turn() - nothing is turned as a picture, so nothing leans.
func aim_yaw(c: Dictionary, angle: float) -> float:
	var tilt := deg_to_rad(float(sprite_info.model.tilt))
	var ct := cos(tilt)
	var level := atan2(sin(angle), cos(angle) * ct)      # right for a line that is level and straight ahead
	var v := _aim_line(c)
	var a := ct * cos(angle) * v.x + sin(angle) * v.y
	var b := ct * cos(angle) * v.y - sin(angle) * v.x
	var r := Vector2(a, b).length()
	var k := sin(tilt) * v.z * cos(angle)
	if r < 0.0001 or absf(k) > r:
		return level
	# two turns put the line on the screen direction: one of them points it the wrong way along it
	var best := level
	var best_dot := -INF
	for yaw in [asin(k / r) - atan2(b, a), PI - asin(k / r) - atan2(b, a)]:
		var x := v.x * cos(yaw) - v.y * sin(yaw)
		var toward := v.x * sin(yaw) + v.y * cos(yaw)
		var dot := Vector2(x, toward * ct - v.z * sin(tilt)).dot(Vector2.from_angle(angle))
		if dot > best_dot:
			best_dot = dot
			best = yaw
	return best


## The aim line of aimed clip `c` as the model carries it (x: along its facing, y: to its right, z: up), from the
## first socket of its "aim" to the second, over its hit..land frames. Worked out once per clip.
func _aim_line(c: Dictionary) -> Vector3:
	if c.get("aim_line") is Vector3:
		return c.aim_line
	var tilt := deg_to_rad(float(sprite_info.model.tilt))
	var f0 := maxi(int(c.hit), 0)
	var f1: int = clampi(int(c.land), f0, int(c.frames) - 1) if int(c.land) > f0 else f0
	var sum := Vector3.ZERO
	for f in range(f0, f1 + 1):
		var v := socket_offset(c, f, 0, c.aim[1]) - socket_offset(c, f, 0, c.aim[0])      # as row 0's camera sees it
		var along := Vector2(v.x, v.z * sin(tilt) + v.y * cos(tilt)).rotated(-float(sprite_info.first_dir))
		sum += Vector3(along.x, along.y, v.z * cos(tilt) - v.y * sin(tilt)).normalized()
	c.aim_line = sum.normalized()
	return c.aim_line


## Aimed clips (a clip's "aim": two sockets, e.g. a sword's base and tip): a pose drawn in a few directions is
## turned so the line between the two sockets points exactly along the action (face_angle) - a thrust then
## lines up with a dash in any direction. True if `c` is one and the sprite has the sockets for it.
func aims(c) -> bool:
	return c is Dictionary and sprite_info != null and int(sprite_info.dirs) > 1 \
			and (c.get("aim_rows", PackedFloat32Array()) as PackedFloat32Array).size() == int(sprite_info.dirs)


## The row of aimed clip `c` whose line points closest to `angle` on screen (it needs the least turning).
func aim_row(c: Dictionary, angle: float) -> int:
	var rows: PackedFloat32Array = c.aim_rows
	var best := 0
	for r in rows.size():
		if absf(angle_difference(rows[r], angle)) < absf(angle_difference(rows[best], angle)):
			best = r
	return best


## How far (radians) row `row` of aimed clip `c` is turned to point along `angle`.
func aim_turn(c: Dictionary, row: int, angle: float) -> float:
	var rows: PackedFloat32Array = c.aim_rows
	return angle_difference(rows[clampi(row, 0, rows.size() - 1)], angle)


## How much of an aimed clip's turn shows at fractional frame `f`: all of it up to its "land" frame (its "hit"
## without one), then it eases back upright over the frames that are left.
static func aim_weight(c: Dictionary, f: float) -> float:
	var hold := float(c.land) if int(c.land) > int(c.hit) else maxf(float(c.hit), 0.0)
	var last := float(c.frames) - 1.0
	if f <= hold or last <= hold:
		return 1.0
	return 1.0 - smoothstep(hold, last, f)


## The sheet row that shows direction `angle` (radians).
func sprite_row(angle: float) -> int:
	if sprite_info == null or int(sprite_info.dirs) <= 1:
		return 0
	var sector := TAU / int(sprite_info.dirs)
	return posmod(roundi((angle - float(sprite_info.first_dir)) / sector), int(sprite_info.dirs))


## Blade samples of `clip` (its sprite "blade" block) in direction `row` between fractional frames `f0` and `f1`:
## [[time frame, tip Vector3, base Vector3], ...] in the same units as socket_offset (`yaw` as there). [] without
## blade data.
func blade_path(clip, row: int, f0: float, f1: float, yaw := 0.0) -> Array:
	var out := []
	if sprite_info == null or not (clip is Dictionary) or (clip.get("blade", {}) as Dictionary).is_empty():
		return out
	var b: Dictionary = clip.blade
	var d: Array = b.d
	var arr: PackedFloat32Array = d[clampi(row, 0, d.size() - 1)]
	var sub: int = b.sub
	var from := float(b.from)
	var last := (arr.size() / 6) - 1
	var s: float = sprite_info.scale * stats.size
	var off: Vector2 = sprite_info.offset * stats.size
	var i0 := clampi(ceili((maxf(f0, from) - from) * sub), 0, last)
	var i1 := clampi(floori((f1 - from) * sub), -1, last)
	for i in range(i0, i1 + 1):
		var j := i * 6
		var tip := turned(Vector3(arr[j], arr[j + 1], arr[j + 2]), yaw)
		var base := turned(Vector3(arr[j + 3], arr[j + 4], arr[j + 5]), yaw)
		out.append([from + float(i) / sub, Vector3(off.x + tip.x * s, off.y + tip.y * s, tip.z * s),
			Vector3(off.x + base.x * s, off.y + base.y * s, base.z * s)])
	return out


# ----------------------------------------------------------- blade trails ---

var _aim_shown := 0.0           # how far the sprite is turned right now (aimed clips, see aims())
var _yaw_shown := 0.0           # how far the model is turned from the direction of sheet row _row right now
var _frame_shown := 0.0         # the frame the model is posed at (it can lie between two frames of the sheet)
var _trail: Array = []          # blade trail points: {tip, base (world), z, age, fade, seg, col}
var _trail_seg := 0
var _trail_f := -1.0            # the last fractional frame already emitted
var _trail_seq := -1
var _trail_clip = null
var _trail_col := Color(1.0, 1.0, 1.0, 0.85)
var _trail_nodes: Array = []    # [behind the sprite, in front of it] (+ normal-blend bodies for "smear" trails)
var _trail_spec := {}


## Clips with a "trail" spec and "blade" sockets leave a ribbon along the blade over their trail frames.
## Points stay where the blade was (world space) and fade on the unit's own clock (they hold during hit-stop);
## stretches where the blade is behind the body are drawn behind the sprite. Color: the "trail_color" hook
## (asked once per swing, so a swing keeps its color while it fades).
func _tick_trail(ad: float) -> void:
	for p in _trail:
		p.age = float(p.age) + ad
	while not _trail.is_empty() and float(_trail[0].age) >= float(_trail[0].fade):
		_trail.pop_front()
	var c = shown_clip
	if _act_on and c is Dictionary and not (c.get("trail", {}) as Dictionary).is_empty() \
			and not (c.get("blade", {}) as Dictionary).is_empty() and _frame_f >= 0.0 and sprite.visible:
		var tr: Dictionary = c.trail
		if _trail_seq != _seen_seq or not is_same(_trail_clip, c):
			_trail_seq = _seen_seq
			_trail_clip = c
			_trail_seg += 1
			_trail_f = float(tr.from) - 0.001
			_trail_spec = tr
			_trail_col = tr.get("color", Color(1.0, 1.0, 1.0, 0.85))
			var hk = hooks.get("trail_color")
			if hk is Callable:
				_trail_col = hk.call(self, str(c.get("name", "")))
		var f1 := minf(floorf(_frame_f), float(tr.to))
		if f1 >= float(tr.from) and f1 > _trail_f:
			var at := global_position + _body_offset()
			var fade: float = tr.fade
			var w: float = tr.width
			for s in blade_path(c, _row, _trail_f + 0.0001, f1, _yaw_shown):
				var tip: Vector3 = s[1]
				var base: Vector3 = s[2]
				var b2 := Vector2(tip.x, tip.y).lerp(Vector2(base.x, base.y), clampf(w, 0.1, 1.0))
				_trail.append({"tip": at + Vector2(tip.x, tip.y).rotated(_aim_shown), "base": at + b2.rotated(_aim_shown), "z": tip.z, "seg": _trail_seg, "fade": fade,
					"age": maxf((f1 - float(s[0])) / float(c.fps), 0.0), "col": _trail_col, "smear": _trail_spec.get("style", "") == "smear"})
			_trail_f = f1
	if _trail.is_empty() and _trail_nodes.is_empty():
		return
	if _trail_nodes.is_empty():
		for front in [false, true]:
			for body in [true, false]:
				var dn := DrawNode.new()
				if not body:
					dn.material = Vfx.add_material()
				var fr: bool = front
				var bd: bool = body
				dn.draw_func = func(n: Node2D): _draw_trail(n, fr, bd)
				add_child(dn)
				if not front:
					move_child(dn, sprite.get_index())
				_trail_nodes.append(dn)
	for dn in _trail_nodes:
		dn.queue_redraw()


## `body`: the normal-blend pass (only "smear" trails draw one); else the additive pass.
func _draw_trail(n: Node2D, front: bool, body := false) -> void:
	if _trail.size() < 2:
		return
	var o := global_position
	for i in _trail.size() - 1:
		var a: Dictionary = _trail[i]
		var b: Dictionary = _trail[i + 1]
		if int(a.seg) != int(b.seg) or ((float(a.z) + float(b.z)) >= 0.0) != front:
			continue
		var col: Color = a.col
		var ka := pow(clampf(1.0 - float(a.age) / float(a.fade), 0.0, 1.0), 1.6)
		var kb := pow(clampf(1.0 - float(b.age) / float(b.fade), 0.0, 1.0), 1.6)
		if ka <= 0.01 and kb <= 0.01:
			continue
		if a.get("smear", false):
			_draw_smear(n, a, b, ka, kb, o, body)
			continue
		if body:
			continue
		# The ribbon thins toward its tail: its inner edge slides up the blade as a point ages.
		var ta: Vector2 = Vector2(a.tip) - o
		var tb: Vector2 = Vector2(b.tip) - o
		var ba: Vector2 = ta.lerp(Vector2(a.base) - o, 0.25 + 0.75 * ka)
		var bb: Vector2 = tb.lerp(Vector2(b.base) - o, 0.25 + 0.75 * kb)
		var ma := ta.lerp(ba, 0.3)
		var mb := tb.lerp(bb, 0.3)
		var hot := Color(1.0, 1.0, 1.0)
		n.draw_primitive(PackedVector2Array([ta, tb, mb, ma]), PackedColorArray([Color(hot.lerp(col, 0.35), col.a * ka),
			Color(hot.lerp(col, 0.35), col.a * kb), Color(col, col.a * kb * 0.65), Color(col, col.a * ka * 0.65)]), PackedVector2Array())
		n.draw_primitive(PackedVector2Array([ma, mb, bb, ba]), PackedColorArray([Color(col, col.a * ka * 0.65), Color(col, col.a * kb * 0.65),
			Color(col, 0.0), Color(col, 0.0)]), PackedVector2Array())


## One segment of a "smear" trail (see Content._trail_spec): normal-blend body from the cutting edge fading to the
## inner edge (it thins toward the tail as the inner edge slides up the blade); additive rim glow past the edge
## and a white-hot core line on it.
func _draw_smear(n: Node2D, a: Dictionary, b: Dictionary, ka: float, kb: float, o: Vector2, body: bool) -> void:
	var sp := _trail_spec
	var col: Color = a.col
	var ta: Vector2 = Vector2(a.tip) - o
	var tb: Vector2 = Vector2(b.tip) - o
	# the body stays wide for most of its life (sqrt), so a fast swing still reads as a broad sheet of steel
	var wa := sqrt(ka)
	var wb := sqrt(kb)
	var ba: Vector2 = ta.lerp(Vector2(a.base) - o, 0.3 + 0.7 * wa)
	var bb: Vector2 = tb.lerp(Vector2(b.base) - o, 0.3 + 0.7 * wb)
	ka = wa
	kb = wb
	if body:
		var ma := ta.lerp(ba, 0.45)
		var mb := tb.lerp(bb, 0.45)
		n.draw_primitive(PackedVector2Array([ta, tb, mb, ma]), PackedColorArray([Color(col, col.a * ka), Color(col, col.a * kb),
			Color(col, col.a * kb * 0.6), Color(col, col.a * ka * 0.6)]), PackedVector2Array())
		n.draw_primitive(PackedVector2Array([ma, mb, bb, ba]), PackedColorArray([Color(col, col.a * ka * 0.6),
			Color(col, col.a * kb * 0.6), Color(col, 0.0), Color(col, 0.0)]), PackedVector2Array())
		return
	var rim: Color = sp.get("rim", col)
	var core: Color = sp.get("core", Color.WHITE)
	var glow: float = sp.get("glow", 10.0)
	var na := (ta - ba).normalized() if ta.distance_to(ba) > 0.5 else Vector2.UP
	var nb := (tb - bb).normalized() if tb.distance_to(bb) > 0.5 else na
	var oa := ta + na * glow * ka
	var ob := tb + nb * glow * kb
	var ia := ta.lerp(ba, 0.3)
	var ib := tb.lerp(bb, 0.3)
	n.draw_primitive(PackedVector2Array([oa, ob, tb, ta]), PackedColorArray([Color(rim, 0.0), Color(rim, 0.0),
		Color(rim, rim.a * kb), Color(rim, rim.a * ka)]), PackedVector2Array())
	n.draw_primitive(PackedVector2Array([ta, tb, ib, ia]), PackedColorArray([Color(rim, rim.a * ka), Color(rim, rim.a * kb),
		Color(rim, 0.0), Color(rim, 0.0)]), PackedVector2Array())
	var ca := ta.lerp(ba, 0.08)
	var cb := tb.lerp(bb, 0.08)
	n.draw_primitive(PackedVector2Array([ta + na * 1.5, tb + nb * 1.5, cb, ca]), PackedColorArray([Color(core, core.a * ka),
		Color(core, core.a * kb), Color(core, core.a * kb * 0.3), Color(core, core.a * ka * 0.3)]), PackedVector2Array())


func _process(delta: float) -> void:
	var pt := Time.get_ticks_usec() if Perf.on else 0
	if puppet:
		life += delta
		windup_left = maxf(windup_left - delta, 0.0)
		net_t = minf(net_t + delta / World.SNAP_DT, 1.0)
		global_position = net_from.lerp(net_to, net_t)
	flash = maxf(flash - delta, 0.0)
	squash = move_toward(squash, 0.0, delta * 5.0)
	kick = kick.lerp(Vector2.ZERO, minf(14.0 * delta, 1.0))
	_tick_warp(delta)
	if _arc_dur > 0.0:
		_arc_t += delta * time_warp
		var k := clampf(_arc_t / _arc_dur, 0.0, 1.0)
		var floor_h := base_lift if _arc_from < 0.0 else lerpf(_arc_from, base_lift, k * k)
		lift = floor_h + 4.0 * _arc_h * k * (1.0 - k)
		if k >= 1.0:
			_arc_dur = 0.0
	elif lift != base_lift:
		lift = move_toward(lift, base_lift, delta * 700.0 * time_warp)
	var zoom := world.camera.zoom.x if world != null and world.camera != null else 1.0
	overlay.scale = Vector2.ONE / maxf(zoom, 0.05)
	overlay.position.y = -lift + bar_top() * (1.0 - overlay.scale.y)
	_update_ghost_hp(delta)
	var shown := world == null or world.on_screen(global_position, (900.0 if is_structure else 260.0) + radius * 3.0)
	var spells := summoner_visuals()
	if shown:
		_afterimages(delta, "ghost" in spells)
	_update_status_fx(spells)
	_update_stealth_look()
	# Off-screen units pause their sprite animation (it resumes when they come into view).
	if sprite != null and (shown or _anim_idle_t <= 0.0):
		_update_sprite(delta + _anim_skipped)
		_anim_skipped = 0.0
		_anim_idle_t = 0.25
	elif sprite != null:
		_anim_skipped = minf(_anim_skipped + delta, 0.25)
		_anim_idle_t -= delta
	if shown:
		queue_redraw()
		overlay.queue_redraw()
	if Perf.on:
		Perf.draw(&"units animate", pt)


## Visual reaction to a hit (played on every client by the hit FX). `knock`: px the sprite is shoved at least
## (an attack's "knock").
func hit_react(ang: float, amount: float, knock := 0.0) -> void:
	flash = 0.1
	squash = 1.0
	if not is_structure:
		kick = Vector2.from_angle(ang) * maxf(clampf(2.0 + amount / 25.0, 2.0, 9.0), knock)
	# Big hits make an idle character flinch.
	if sprite != null and not dead and anim == ANIM_IDLE and not _act_on and _clips("hurt") != null \
			and amount >= maxf(40.0, stats.max_hp * 0.04) and _oneshot != "spawn":
		_oneshot = "hurt"
		_clip_state = ""


func _bob() -> Vector2:
	if is_structure or dead:
		return Vector2.ZERO
	if anim == ANIM_WALK:
		return Vector2(0, -absf(sin(life * 11.0)) * 3.5)
	return Vector2(0, sin(life * 2.4) * 1.2)


## Animated sprite sheets move on their own; the code only adds hit/attack kicks to them.
func _procedural() -> bool:
	return sprite_info == null or sprite_info.procedural


## True while this unit's sprite sheets are still on their way (see Content.request_sprite): it is drawn as
## its plain body until they arrive.
func _art_loading() -> bool:
	return sprite != null and not _modelled and int(sprite_info.load.pending) > 0


func _body_offset() -> Vector2:
	var up := Vector2(0, -lift)
	if not _procedural():
		return kick + up + lean
	var lean_p := (1.0 - windup_left / windup_duration) * (24.0 if anim == ANIM_CAST else 9.0) if windup_left > 0.0 and not is_structure else 0.0
	return kick + up + lean + _bob() - windup_dir * lean_p


func _squash_scale() -> Vector2:
	if not _procedural():
		return Vector2.ONE
	return Vector2(1.0 + 0.16 * squash, 1.0 - 0.12 * squash)


func _update_ghost_hp(delta: float) -> void:
	if hp_ghost < hp:
		hp_ghost = hp
	elif hp < _prev_hp:
		_ghost_hold = 0.45
	_prev_hp = hp
	_ghost_hold -= delta
	if _ghost_hold <= 0.0:
		hp_ghost = move_toward(hp_ghost, hp, stats.max_hp * 0.9 * delta)
	# Only shields that show (shield_guard; also right on guests): "quiet" shields are drawn by the kit's VFX layer.
	var shielded := shield_guard > 0.0 and not dead
	var seen := visible and modulate.a > 0.5
	if not seen:
		pass
	elif shielded and not _was_shielded and world != null:
		Vfx.flash(world.fx_layer, global_position, Color(0.75, 0.88, 1.0, 0.8), radius * 1.9, 0.35, Vfx.ring(), 1.3)
	elif _was_shielded and not shielded and not dead and world != null:
		Vfx.particles(world.fx_layer, global_position, Color(0.85, 0.93, 1.0), 14, 220.0, 0.4, 3.0)
	_was_shielded = shielded


func _afterimages(delta: float, ghosted := false) -> void:
	var moved := 0.0 if _last_pos == Vector2.INF else global_position.distance_to(_last_pos)
	_last_pos = global_position
	if dead or is_structure or delta <= 0.0 or moved > 150.0 or moved / delta < (180.0 if ghosted else 820.0) or not visible or modulate.a < 0.5:
		return
	# rules "afterimages": false (the kit draws its own motion trail), or a kit FX layer muting them on this unit
	# for a moment (meta "no_afterimage_until" = World.time, e.g. a unit flung by a kit that draws its smoke trail).
	if fx_rule("afterimages", true) == false or (has_meta("no_afterimage_until") and world != null \
			and world.time < float(get_meta("no_afterimage_until"))):
		return
	_afterimage_t -= delta
	if _afterimage_t > 0.0:
		return
	_afterimage_t = 0.10 if ghosted else 0.03
	var trail_color := Color("65e4ff80") if ghosted else Color(color.lightened(0.35), 0.5)
	if sprite != null:
		_ghost(global_position + sprite.position, trail_color, 0.28)
		return
	var dn := DrawNode.new()
	var r := radius
	dn.draw_func = func(n): n.draw_circle(Vector2.ZERO, r, Color.WHITE)
	dn.position = global_position + _body_offset()
	dn.modulate = trail_color
	world.under_layer.add_child(dn)
	var tw := dn.create_tween()
	tw.tween_property(dn, "modulate:a", 0.0, 0.28)
	tw.tween_callback(dn.queue_free)


## The picture the unit is drawn with right now and where it is, for effects that redraw it (sliced, tinted,
## left behind): {tex, scale, offset, flip, rel (from the unit to the picture's middle), centered}, {} without
## a sprite. A unit drawn from its model has no finished frame: the picture goes on following the model.
func frame_snap() -> Dictionary:
	if sprite == null or sprite.sprite_frames == null:
		return {}
	if _modelled:
		return {"tex": model_view.texture, "scale": model_view.global_scale, "offset": Vector2.ZERO, "flip": false,
			"rel": model_view.global_position - global_position, "centered": true}
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return {}
	return {"tex": tex, "scale": sprite.global_scale, "offset": sprite.offset, "flip": sprite.flip_h,
		"rel": sprite.global_position - global_position, "centered": sprite.centered}


## A fading copy of the sprite's current frame at `at` (world position).
func _ghost(at: Vector2, col: Color, life: float) -> void:
	var s := Sprite2D.new()
	s.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	s.texture_filter = sprite.texture_filter
	s.flip_h = sprite.flip_h
	s.scale = sprite.scale
	s.rotation = sprite.rotation
	s.position = at
	if _modelled:
		# A model has no finished frame to leave behind: the copy shows the model as it is posed now.
		s.texture = model_view.texture
		s.material = ModelView.plain
		s.flip_h = false
		s.scale = sprite.scale * model_view.scale
		s.position = at + model_view.position * sprite.scale
	s.modulate = col
	world.under_layer.add_child(s)
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 0.0, life)
	tw.tween_callback(s.queue_free)


## Ambient particles that make ongoing statuses readable at a glance.
func _update_status_fx(spells: Array[String]) -> void:
	var col := Color.TRANSPARENT
	var falling := false
	if not dead:
		if "ignite" in spells:
			col = Color("ff762b")
		elif "ghost" in spells:
			col = Color("65e4ff")
		elif "exhaust" in spells:
			col = Color("edc26e")
			falling = true
		elif "heal_speed" in spells:
			col = Color("92ffb3")
		elif flags & F_DOT:
			col = Color(1.0, 0.45, 0.15)
		elif flags & F_HOT:
			col = Color(0.4, 1.0, 0.45)
		elif flags & F_BUFF:
			col = Color(0.8, 1.0, 0.35)
		elif flags & F_SLOW:
			col = Color(0.45, 0.7, 1.0)
			falling = true
		elif flags & F_DEBUFF:
			col = Color(0.85, 0.3, 0.55)
			falling = true
	if col.a == 0.0:
		if status_fx != null and status_fx.emitting:
			status_fx.emitting = false
		return
	if status_fx == null:
		status_fx = CPUParticles2D.new()
		status_fx.amount = 10
		status_fx.lifetime = 0.8
		status_fx.local_coords = false
		status_fx.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		status_fx.spread = 20.0
		status_fx.initial_velocity_min = 15.0
		status_fx.initial_velocity_max = 45.0
		status_fx.scale_amount_min = 2.5
		status_fx.scale_amount_max = 4.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		status_fx.color_ramp = ramp
		status_fx.material = Vfx.add_material()
		add_child(status_fx)
	var strong := "ignite" in spells or "ghost" in spells
	if radius != _status_fx_radius:
		_status_fx_radius = radius
		status_fx.emission_sphere_radius = radius * 0.8
	if strong != _status_fx_strong:
		_status_fx_strong = strong
		status_fx.amount = 18 if strong else 10
		status_fx.scale_amount_min = 4.0 if strong else 2.5
		status_fx.scale_amount_max = 7.0 if strong else 4.0
	if falling != _status_fx_falling or _status_fx_color.a == 0.0:
		_status_fx_falling = falling
		status_fx.direction = Vector2.DOWN if falling else Vector2.UP
		status_fx.gravity = Vector2(0, 60) if falling else Vector2(0, -60)
	if col != _status_fx_color:
		_status_fx_color = col
		status_fx.color = col
	if not status_fx.emitting:
		status_fx.emitting = true


## The clips named `k` in the current animation set: "k@set" when the sheet has it, else "k" (null if neither).
func _clips(k: String):
	var clips: Dictionary = sprite_info.clips
	if anim_set != "" and clips.has(k + "@" + anim_set):
		return clips[k + "@" + anim_set]
	return clips.get(k)


## Sprite player: picks what to show by priority (death, stun, the latest attack/cast, recall,
## moving, one-shots like spawn/hurt/fidget, guard while shielded, idle), maps attack/cast clips
## onto their windup and dash, and cross-fades from the previous pose whenever the animation or
## direction changes. Runs the same on every peer from the replicated state.
func _update_sprite(delta: float) -> void:
	var hk = hooks.get("sprite_form")
	if hk is Callable:
		_set_sprite_form(str(hk.call(self)))
	if _vis_pos != Vector2.INF and delta > 0.0:
		_vis_speed = lerpf(_vis_speed, global_position.distance_to(_vis_pos) / delta, minf(delta * 15.0, 1.0))
	var prev_pos := _vis_pos
	_vis_pos = global_position
	# Hit-stop: the pose holds still (the clip clock doesn't advance) while it runs.
	var ad := delta
	if _stop > 0.0:
		_stop = maxf(_stop - delta, 0.0)
		ad = 0.0
	if anim_seq != _seen_seq:
		_seen_seq = anim_seq
		var ac = _action_clip()
		_act_on = ac != null
		_clip_state = ""
		if _act_on and ac.afterimage.a > 0.0:
			if _presented and sprite.visible and not dead and prev_pos != Vector2.INF:
				var g: Color = ac.afterimage
				_ghost(prev_pos + sprite.position, Color(g.r * 2.2, g.g * 2.2, g.b * 2.2, g.a), 0.22)    # brightened: reads as a glow
			# A clip that snaps into its pose also snaps to its facing: "turn_rate" doesn't turn it through the rows.
			_vis_face = face_angle
		if _act_on and aims(ac):
			_vis_face = face_angle
		if not _lean.is_empty() and not bool(_lean.on) and int(_lean.seq) == anim_seq:
			_lean.on = true
			_lean.t = 0.0
	_turn_visual(delta)
	_tick_lean(ad)
	if dead != _was_dead:
		_was_dead = dead
		_act_on = false
		_oneshot = "spawn" if not dead and _clips("spawn") != null else ""
		_shown_set = anim_set       # sets change silently across death and respawn
	if anim_set != _shown_set:
		# Leaving an animation set plays "exit@<old set>" once (e.g. holstering a pistol); entering one (also
		# straight from another set) plays "enter@<new set>".
		var was := _shown_set
		_shown_set = anim_set
		if not dead and _oneshot != "spawn":
			if anim_set == "" and was != "" and _clips("exit@" + was) != null:
				_oneshot = "exit@" + was
			elif anim_set != "" and _clips("enter@" + anim_set) != null:
				_oneshot = "enter@" + anim_set
	_transitions(ad)
	var pick := _sprite_state()
	if pick[0] != _clip_state:
		_clip_state = pick[0]
		_clip_t = 0.0
		if _clip_state == "move":
			_move_phase = 0.0
	elif pose_hold > 0.0:
		pose_hold -= delta
	else:
		_clip_t += ad
	var frame := _state_frame(pick[0], pick[1], ad)
	if frame < 0:
		if str(pick[0]).begins_with("act"):
			_act_on = false
		else:
			_oneshot = ""
		pick = _sprite_state()
		_clip_state = pick[0]
		_clip_t = 0.0
		frame = maxi(_state_frame(pick[0], pick[1], 0.0), 0)
	if pick[0] == "idle":
		_idle_t += ad
		if _idle_t >= _fidget_at and _clips("fidget") != null:
			_oneshot = "fidget"
			_fidget_i = _visual_rng.randi()
			_fidget_at = _visual_rng.randf_range(7.0, 12.0)
	else:
		_idle_t = 0.0
	_present(pick[1], frame, delta)
	_tick_trail(ad)


## Optional one-shots around walking: "run_start" when a walk begins, "run_stop" when it ends after a
## while, "turn" on a sharp change of direction (a clockwise pivot on screen; "turn_ccw", if drawn, plays for
## counter-clockwise ones). They play over the real movement (nothing waits for them), only outside animation
## sets that lack their own "<clip>@<set>" version.
func _transitions(delta: float) -> void:
	if not (sprite_info.clips.has("run_start") or sprite_info.clips.has("run_stop") or sprite_info.clips.has("turn")):
		return
	var walking := anim == ANIM_WALK and not dead
	if walking:
		_walk_since += delta
	if walking != _walk_was:
		_walk_was = walking
		if not _act_on and not dead and flags & F_STUN == 0:
			if walking and _set_clip("run_start") != null and _oneshot in ["", "run_stop", "fidget"]:
				_oneshot = "run_start"
				_clip_state = ""
			elif not walking and anim == ANIM_IDLE and _walk_since > 0.3 and _set_clip("run_stop") != null and _oneshot in ["", "run_start", "turn", "turn_ccw"]:
				_oneshot = "run_stop"
				_clip_state = ""
		_walk_since = 0.0
		_turn_ref = face_angle
	elif walking:
		var turn_d := angle_difference(_turn_ref, face_angle)
		if not _act_on and absf(turn_d) > deg_to_rad(100.0) and _set_clip("turn") != null:
			_oneshot = "turn_ccw" if turn_d < 0.0 and _set_clip("turn_ccw") != null else "turn"
			_clip_state = ""
			_vis_face = face_angle      # the turn clip animates the pivot itself, already facing the new way
		_turn_ref = face_angle


## A clip that belongs to the current animation set ("<name>@<set>"), or the plain one outside sets.
func _set_clip(k: String):
	if anim_set != "":
		return sprite_info.clips.get(k + "@" + anim_set)
	return sprite_info.clips.get(k)


## Switches to one of the sprite's "forms" ("" = the normal animations). The pose cross-fades.
func _set_sprite_form(form: String) -> void:
	if form == _sprite_form:
		return
	if _sprite_base == null:
		_sprite_base = sprite_info
	var forms = _sprite_base.get("forms", {})
	if form != "" and not forms.has(form):
		form = ""
	if form == _sprite_form:
		return
	_sprite_form = form
	sprite_info = forms[form] if form != "" else _sprite_base
	_clip_state = ""


## [state name, clip] to show right now.
func _sprite_state() -> Array:
	if dead:
		return ["death", _clips("death")[0]] if _clips("death") != null else ["idle", _clips("idle")[0]]
	var action = _action_clip() if _act_on else null
	if flags & F_STUN and _clips("stun") != null and not (action != null and action.get("ignore_cc", false)):
		_act_on = false
		_oneshot = ""
		return ["stun", _clips("stun")[0]]
	if _act_on:
		var c = action
		if c != null and not _action_cancelled(c):
			_oneshot = ""
			return ["act%d" % _seen_seq, c]
		_act_on = false
	var recall: bool = flags & F_RECALL != 0
	if recall or (anim_act == ANIM_CAST and anim_variant == ACT_CHANNEL and anim == ANIM_CAST):
		var k := "recall" if recall or _clips("channel") == null else "channel"
		if _clips(k) == null:
			k = "channel" if _clips("channel") != null else ""
		if k != "":
			_oneshot = ""
			return [k, _clips(k)[0]]
	# Up in the air with nothing else to show (e.g. after an action ended mid-jump): the "fall" clip. Animation
	# sets (an air stance, standing on something) keep their own clips.
	if lift > 30.0 and base_lift < 1.0 and anim_set == "" and _clips("fall") != null:
		_oneshot = ""
		return ["fall", _clips("fall")[0]]
	if anim == ANIM_WALK:
		if _oneshot in ["run_start", "turn", "turn_ccw"] and _clips(_oneshot) != null:
			return [_oneshot, _clips(_oneshot)[0]]
		var m = _move_clip()
		if m != null:
			_oneshot = ""
			return ["move", m]
	if _oneshot != "" and _clips(_oneshot) != null:
		var list: Array = _clips(_oneshot)
		return [_oneshot, list[_fidget_i % list.size()] if _oneshot == "fidget" else list[0]]
	_oneshot = ""
	if shield_guard > 0.0 and _clips("guard") != null:
		return ["guard", _clips("guard")[0]]
	return ["idle", _clips("idle")[0]]


## Frame of the current state's clip, or -1 when a one-shot is over. Actions also leave their exact
## (fractional) frame in _frame_f, for things that follow the motion between frames (blade trails).
func _state_frame(state: String, c: Dictionary, delta: float) -> int:
	var n: int = c.frames
	if state.begins_with("act"):
		var f := _action_frame(c, _clip_t)
		_frame_f = f
		return int(f) if f >= 0.0 else -1
	_frame_f = -1.0
	if state.begins_with("exit@") or state.begins_with("enter@"):
		var t := int(_clip_t * c.fps)
		return t if t < n else -1
	match state:
		"move":
			var rate := clampf(stats.move_speed / c.speed, 0.5, 2.0) if c.speed > 0.0 else 1.0
			_move_phase = fposmod(_move_phase + delta * c.fps * rate / n, 1.0)
			return int(_move_phase * n) % n
		"death":
			return mini(int(_clip_t * c.fps), n - 1)
		"spawn", "hurt", "fidget", "run_start", "run_stop", "turn", "turn_ccw":
			var f := int(_clip_t * c.fps)
			return f if f < n else -1
	return _loop_frame(c, _clip_t)


## Looping clips play their intro once, then repeat from "loop_from" (back and forth with "pingpong").
func _loop_frame(c: Dictionary, t: float) -> int:
	var n: int = c.frames
	var f := int(t * c.fps)
	if not c.loop:
		return mini(f, n - 1)
	var from: int = c.loop_from
	if f < from:
		return f
	var span := n - from
	var k := int((t - from / c.fps) * c.loop_fps)
	if c.pingpong and span > 1:
		k %= 2 * span - 2
		return from + (k if k < span else 2 * span - 2 - k)
	return from + k % span


## The clip of the latest attack/cast (null if the sprite has none for it).
func _action_clip():
	if anim_act == ANIM_CAST and anim_clip != "" and _clips(anim_clip) != null:
		return _turn(_clips(anim_clip))
	if anim_act == ANIM_ATTACK:
		if anim_variant == ACT_FINISHER and _clips("attack_finisher") != null:
			return _clips("attack_finisher")[0]
		if _clips("attack") != null:
			return _clips("attack")[anim_variant % _clips("attack").size()]
	elif anim_act == ANIM_CAST and anim_variant != ACT_CHANNEL:
		var k: String = "cast_" + "qwer"[anim_variant - 1] if anim_variant >= 1 and anim_variant <= 4 else "cast"
		if anim_variant >= ACT_RECAST and anim_variant < ACT_RECAST + 4:
			k = "cast_" + "qwer"[anim_variant - ACT_RECAST]
			if _clips(k + "_recast") != null:
				return _turn(_clips(k + "_recast"))
		# A kit can pick a variant of the clip (e.g. "cast_q_emp" once G.'s Q is empowered).
		var hk = hooks.get("clip_variant")
		if hk is Callable:
			var kv: String = k + str(hk.call(self, k))
			if kv != k and _clips(kv) != null:
				return _turn(_clips(kv))
		if _clips(k) != null:
			return _turn(_clips(k))
		if _clips("cast") != null:
			return _turn(_clips("cast"))
	return null


## Cast animations given as a list take turns (one per cast).
func _turn(list: Array) -> Dictionary:
	return list[anim_seq % list.size()]


## Frame of an attack/cast clip `t` seconds in: frames before "hit" fill the windup, frames from
## "hit" to "land" (or the end) fill the span, the rest play at the clip's speed. -1 when over.
func _action_frame(c: Dictionary, t: float) -> float:
	var n := float(c.frames)
	var fps: float = c.fps
	if c.hit < 0:
		if anim_act == ANIM_ATTACK and anim_windup + anim_span > 0.0:
			fps = maxf(fps, n / (anim_windup + anim_span))
		var f0 := t * fps
		return f0 if f0 < n else -1.0
	var hit := float(c.hit)
	var land := float(c.land) if c.land > c.hit else n
	if hit > 0.0:
		var wl := anim_windup if anim_windup > 0.0 else hit / fps
		if t < wl:
			return windup_frame(c, t, wl)
		t -= wl
	var sl := anim_span if anim_span > 0.0 else (land - hit) / fps
	if t < sl:
		return hit + (land - hit) * t / sl
	var f := land + (t - sl) * fps
	return f if f < n else -1.0


## Frame `t` seconds into a windup of `wl` seconds. With a "strike" mark the swing (strike to hit) plays at
## the clip's own speed and ends exactly on the hit; the anticipation before it fills the rest of the windup
## eased out: the coil happens fast, then the coiled pose creeps until the swing fires. Without one (or when
## the windup is shorter than the swing) the frames are spread evenly.
static func windup_frame(c: Dictionary, t: float, wl: float) -> float:
	var hit := float(c.hit)
	var s := float(c.get("strike", -1))
	var swing := (hit - s) / float(c.fps)
	if s <= 0.0 or wl <= swing:
		return hit * t / wl
	var ant := wl - swing
	if t < ant:
		var u := 1.0 - t / ant
		return s * (1.0 - u * u * u)
	return minf(s + (t - ant) * float(c.fps), hit)


## Attack/cast animations stop when their windup gets cancelled, or when the unit walks off after
## the committed part (but not while it's still flying through the dash the cast started).
## Clips with "while_moving" (upper-body actions over moving legs) always play to their end.
func _action_cancelled(c: Dictionary) -> bool:
	if bool(c.get("while_moving", false)):
		return false
	if _clip_t < anim_windup - 0.03 and anim != anim_act:
		return true
	if anim != ANIM_WALK or _vis_speed > stats.move_speed * 1.4 + 60.0:
		return false
	if anim_act == ANIM_ATTACK:
		_cut = true
		return true
	var busy := anim_windup + anim_span
	if c.land > c.hit and anim_span <= 0.0:
		busy += float(c.land - maxi(c.hit, 0)) / c.fps
	if _clip_t >= busy:
		_cut = true
		return true
	return false


## Walk or run, whichever was drawn for the speed closest to the current one. A character kit's "move_clip" hook
## may name another clip of the sprite instead (Yareli's board banks, brakes and drifts).
func _move_clip():
	var hk = hooks.get("move_clip")
	if hk is Callable:
		var named = _clips(str(hk.call(self)))
		if named != null:
			return named[0]
	var best = null
	var bd := INF
	for k in ["run", "walk"]:
		if _clips(k) != null:
			var c: Dictionary = _clips(k)[0]
			var d := absf(log(maxf(stats.move_speed, 1.0) / c.speed)) if c.speed > 0.0 else 1.0
			if d < bd:
				bd = d
				best = c
	return best


## Row of a directional sheet for the shown direction (_vis_face). It sticks a little past the boundary
## so walking along a diagonal doesn't flicker between two rows.
func _dir_row(dirs: int) -> int:
	var sector := TAU / dirs
	var a := _vis_face - float(sprite_info.first_dir)
	if absf(angle_difference(_row * sector, a)) > sector * 0.5 + 0.1:
		_row = posmod(roundi(a / sector), dirs)
	return _row


## The shown direction follows face_angle at sprite_info.turn_rate (radians/s; 0 = at once), so a turn
## passes through the rows in between instead of snapping (purely cosmetic: gameplay uses face_angle).
func _turn_visual(delta: float) -> void:
	var rate: float = sprite_info.get("turn_rate", 0.0)
	if rate <= 0.0 or not _vis_face_on or dead:
		_vis_face = face_angle
		_vis_face_on = true
		return
	var d := angle_difference(_vis_face, face_angle)
	var step := rate * delta
	_vis_face = face_angle if absf(d) <= step else _vis_face + signf(d) * step


func _present(c: Dictionary, frame: int, delta: float) -> void:
	var info: Dictionary = sprite_info
	var dirs: int = info.dirs
	var turn := 0.0
	var aimed := _clip_state.begins_with("act") and aims(c)
	if aimed:
		_row = aim_row(c, face_angle)
		# A sheet's frame is turned as a picture; a model turns itself (_present_model) and stays upright.
		if not _from_model(c):
			turn = aim_turn(c, _row, face_angle) * aim_weight(c, _frame_f)
	var anim_name: String = c.name if dirs == 1 else "%s/%d" % [c.name, _row if aimed else _dir_row(dirs)]
	if sprite.animation != StringName(anim_name):
		if _fade != null and sprite.visible and _presented:
			var turn_only: bool = str(sprite.animation).get_slice("/", 0) == c.name
			# An action cut short by walking fades out a bit longer ("blend_out"): it eases into the run.
			var into: float = float(c.get("blend", -1.0))
			var base: float = into if into >= 0.0 else float(info.blend)
			var length: float = float(info.get("blend_out", info.blend)) if _cut else base * (0.6 if turn_only else 1.0)
			if not _modelled:
				_begin_fade(length)
			elif not turn_only and c.afterimage.a <= 0.0:
				# A model moves its bones from the old pose into the new clip instead (a turn needs nothing: it
				# turns as a whole). Clips that snap into their pose ("afterimage") still do.
				model_view.blend(length)
		sprite.animation = anim_name
	_cut = false
	shown_clip = c
	sprite.frame = clampi(frame, 0, c.frames - 1)
	var flip: bool = dirs == 1 and (facing < 0.0) != bool(info.faces_left)
	sprite.flip_h = flip
	var shift: Vector2 = c.shift
	if flip:
		shift.x = -shift.x
	# An aimed clip turns about the unit's position (the point gameplay moves), so its pose stays on the dash's line.
	_aim_shown = turn
	sprite.rotation = turn
	sprite.position = ((info.offset + shift * info.scale) * stats.size).rotated(turn) + _body_offset()
	if _stop > 0.0:
		sprite.position += Vector2(_visual_rng.randf_range(-2.0, 2.0), _visual_rng.randf_range(-1.0, 1.0))
	sprite.scale = Vector2.ONE * info.scale * stats.size * _squash_scale()
	sprite.modulate = _flash_col() if flash > 0.0 else _tint()
	_yaw_shown = 0.0
	_frame_shown = float(sprite.frame)
	if model_view != null:
		_present_model(c, frame, shift, aimed)
	sprite.visible = (not dead or info.clips.has("death")) and not _art_loading()
	_presented = true
	if _fade != null and _fade.visible:
		_fade_t -= delta
		if _fade_t <= 0.0 or not sprite.visible:
			_fade.visible = false
		else:
			_fade.modulate.a = _fade_t / _fade_len


## Poses the 3D model for clip `c` where its sheet frame would be (`shift`: from the frame's anchor to its
## middle). A clip the model has no animation for is drawn from its sheet after all; the sheets are fetched
## the first time that happens.
func _present_model(c: Dictionary, frame: int, shift: Vector2, aimed := false) -> void:
	var dirs: int = sprite_info.dirs
	var has_model: bool = sprite_info.get("model") is Dictionary
	var angle := model_yaw(_vis_face) if has_model else _vis_face
	if has_model and dirs > 1:
		if not ModelView.turns_freely() and str(sprite_info.model.get("facing", "")) != "screen":
			angle = row_angle(_row)      # the row that is shown (it sticks a little, see _dir_row)
		if aimed:
			# An aimed clip turns the model until its aim line is seen along the action, then eases back.
			angle = lerp_angle(angle, aim_yaw(c, face_angle), aim_weight(c, _frame_f))
	var at := _model_frame(c, frame)
	var was := _modelled
	_modelled = has_model and model_view.pose(c, at, angle)
	if _modelled and dirs > 1:
		# Sockets and blade trails are stored per sheet row: they are turned from row _row to where the model faces.
		_yaw_shown = angle_difference(row_angle(_row), angle)
		_frame_shown = at
	if _modelled != was:
		model_view.visible = _modelled
		model_view.material = ModelView.plain
		sprite.material = null
		sprite.self_modulate.a = 0.0 if _modelled else 1.0
	if _modelled:
		model_view.position = model_view.frame_shift - shift
	elif not _sheets_asked:
		_sheets_asked = true
		Content.request_sprite(sprite_info)


## The frame to pose the model at: the sheet frame, or the moment between two frames where the clip's clock
## says so (a model can show what lies between the frames of a sheet).
func _model_frame(c: Dictionary, frame: int) -> float:
	if _frame_f >= 0.0:
		return _frame_f
	if _clip_state == "move":
		return _move_phase * int(c.frames)
	var x: float = _clip_t * c.fps
	if int(x) == frame:
		return x
	var from: int = c.loop_from
	if c.loop and not c.pingpong and frame >= from and (from == 0 or frame < int(c.frames) - 1):
		return frame + fposmod((_clip_t - from / c.fps) * c.loop_fps, 1.0)
	return float(frame)


## Freezes the current pose on top and fades it out over `length` seconds.
func _begin_fade(length: float) -> void:
	if length <= 0.0 or stealth_look != 0 or _modelled:
		return
	_fade.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	_fade.flip_h = sprite.flip_h
	_fade.position = sprite.position
	_fade.rotation = sprite.rotation
	_fade.scale = sprite.scale
	_fade.modulate = sprite.modulate
	_fade.visible = true
	_fade_len = length
	_fade_t = length


func _update_stealth_look() -> void:
	var look := 0
	if world != null and not dead and flags & F_STEALTH:
		look = 1 if team == world.local_team or world.local_team > 1 else 2
	if look != stealth_look and sprite == null:
		queue_redraw()
	stealth_look = look
	if sprite == null:
		return
	var art: CanvasItem = model_view if _modelled else sprite
	var plain: Material = ModelView.plain if _modelled else null
	if look == 0:
		if art.material != plain:
			art.material = plain
		return
	if _stealth_mat == null:
		if _stealth_shader == null:
			_stealth_shader = Shader.new()
			_stealth_shader.code = STEALTH_SHADER
		_stealth_mat = ShaderMaterial.new()
		_stealth_mat.shader = _stealth_shader
	art.material = _stealth_mat
	if _fade != null:
		_fade.visible = false
	var m := _stealth_mat
	m.set_shader_parameter("alpha", modulate.a)
	if look == 1:
		# You and your allies: a see-through violet shimmer with a steady outline.
		m.set_shader_parameter("fill", 0.42)
		m.set_shader_parameter("width", 2.2)
		m.set_shader_parameter("line_col", Color(0.8, 0.6, 1.0, 0.65 + 0.25 * sin(life * 3.0)))
	else:
		# A revealed enemy: no body, only an outline that flashes.
		var pulse := pow(0.5 + 0.5 * sin(life * 11.0), 2.0)
		m.set_shader_parameter("fill", 0.0)
		m.set_shader_parameter("width", 3.0)
		m.set_shader_parameter("line_col", Color(1.0, 0.3 + 0.4 * pulse, 0.85, 0.25 + 0.75 * pulse))


## A character rule read by the engine visuals (character.json "rules"; cached on first use). Units without a
## character definition (minions, monsters) have none.
func fx_rule(key: String, default = null):
	if _fx_rules == null:
		var dd = get("def")
		_fx_rules = dd.rules if dd is Dictionary and dd.get("rules") is Dictionary else {}
	return _fx_rules.get(key, default)


## rules "tints" {"stun": "#c8968c", "slow": ..., "sleep": ..., "dot": ...}: the sprite tint for that status instead
## of the engine's default (a sprite whose colours clash with the default, e.g. pale skin turning sickly under yellow).
func _status_tint(status: String, fallback: Color) -> Color:
	if _fx_tints == null:
		_fx_tints = {}
		var t = fx_rule("tints")
		if t is Dictionary:
			for k in t:
				_fx_tints[str(k)] = Color.from_string(str(t[k]), Color.WHITE)
	return _fx_tints.get(status, fallback)


## The sprite colour while the hit flash runs: rules "hit_flash" (a modulate multiplier, default 2.2) lets a
## character with very light colours keep its shading instead of blowing out to white.
func _flash_col() -> Color:
	var k := _hit_flash()
	return Color(k, k, k)


func _tint() -> Color:
	if flags & F_SLEEP:
		return _status_tint("sleep", Color(0.72, 0.72, 1.05))
	if flags & F_STUN:
		return _status_tint("stun", Color(1, 1, 0.6))
	if flags & F_SLOW:
		return _status_tint("slow", Color(0.7, 0.85, 1.2))
	if flags & F_DOT:
		return _status_tint("dot", Color(1.2, 0.8, 0.6))
	return Color.WHITE


func team_color() -> Color:
	return Game.TEAM_COLORS[clampi(team, 0, 2)]


## Ring color from the local player's point of view: you, allies, enemies.
func ring_color() -> Color:
	if Game.prefs.colorblind_mode:
		return bar_color()
	if world == null:
		return team_color()
	if world.local_champion == self:
		return Color(0.35, 1.0, 0.4)
	if team == 2:
		return Color(1.0, 0.85, 0.3)
	if team == world.local_team:
		return Color(0.35, 0.65, 1.0)
	return Color(1.0, 0.3, 0.25)


func body_color() -> Color:
	var c := color
	if flags & F_SLOW:
		c = c.lerp(Color(0.5, 0.7, 1.0), 0.3)
	return c.lerp(Color.WHITE, clampf(0.7 * (_hit_flash() - 1.0) / 1.2, 0.0, 1.0)) if flash > 0.0 else c


func _draw() -> void:
	if dead and not is_structure:
		return
	var pt := Time.get_ticks_usec() if Perf.on else 0
	_draw_ground()
	draw_set_transform(_body_offset(), 0.0, _squash_scale())
	if sprite == null or _art_loading():
		if stealth_look == 2:
			draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(1.0, 0.45, 0.9, 0.3 + 0.7 * pow(0.5 + 0.5 * sin(life * 11.0), 2.0)), 3.0, true)
		else:
			_draw_body()
	draw_set_transform(_body_offset())
	_draw_statuses()
	draw_set_transform(Vector2.ZERO)
	_draw_windup()
	_draw_extra()
	if Game.cmdline.has("debug_hitboxes"):
		_draw_debug_hitboxes(self)
	if Perf.on:
		Perf.draw(&"units draw", pt)


## The character's rules (empty for units without a definition, e.g. minions).
func _rules() -> Dictionary:
	var dd = get("def")
	return dd.rules if dd is Dictionary and dd.get("rules") is Dictionary else {}


## Brightness of the hit flash (sprite modulate while `flash` runs): 2.2, or the character's rules "hit_flash"
## (1.0 = no flash; dark sprites that the default washes out use ~1.3-1.5). Only read while a flash runs.
func _hit_flash() -> float:
	var v = _rules().get("hit_flash")
	return maxf(float(v), 1.0) if v is float or v is int else 2.2


func _draw_windup() -> void:
	if dead or windup_left <= 0.0:
		return
	# A kit's "show_windup" hook can keep the ring away (an attack whose animation shows the wind-up well enough).
	var hk = hooks.get("show_windup")
	if hk is Callable and not bool(hk.call(self)):
		return
	var progress := clampf(1.0 - windup_left / windup_duration, 0.0, 1.0)
	var col := Color(1.0, 0.42, 0.20, 0.9) if anim == ANIM_CAST else Color(1.0, 0.81, 0.35, 0.9)
	var r := (maxf(radius, Content.CHAMPION_ART_HEIGHT * 0.5 * stats.size) if is_champion else radius) + 9.0
	# A character's rules "windup_style": {"color": "#8fe3c8", "thin": true} draws its cast ring in its own colour, as a thin
	# progress ring without the filled disc (Wynn's 5 s E). The progress stays readable for everyone. With "attacks": true
	# the basic-attack wind-up ring uses it too (otherwise attacks keep the shared yellow ring).
	var ws = _rules().get("windup_style")
	var thin := false
	if ws is Dictionary and (anim == ANIM_CAST or bool(ws.get("attacks", false))):
		col = Color.from_string(str(ws.get("color", "#ff6b33")), col)
		col.a = 0.9
		thin = bool(ws.get("thin", false))
	if anim == ANIM_CAST and not thin:
		draw_circle(Vector2.ZERO, r, Color(col, 0.22))
		draw_arc(Vector2.ZERO, r + 8.0, 0.0, TAU, 40, Color(col, 0.75), 5.0, true)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(col, 0.2 if thin else 0.35), 2.0 if thin else 3.0, true)
	draw_arc(Vector2.ZERO, r, -PI * 0.5, -PI * 0.5 + TAU * progress, 40, col, 3.0 if thin else (7.0 if anim == ANIM_CAST else 4.0), true)
	# "windup_style": {"line": false} leaves the aim line to the character's own telegraph (Lilly's Q X / E chain)
	if anim == ANIM_CAST and windup_dir != Vector2.ZERO and not (ws is Dictionary and ws.get("line", true) == false):
		var tip := windup_marker
		if tip.length() < r + 20.0:
			tip = windup_dir * (r + 20.0)
		var wing := windup_dir.orthogonal() * 13.0
		draw_line(windup_dir * r, tip, Color(col, 0.28), 26.0, true)
		draw_line(windup_dir * r, tip, col, 4.0, true)
		draw_colored_polygon(PackedVector2Array([tip, tip - windup_dir * 14.0 + wing, tip - windup_dir * 14.0 - wing]), col)


func ground_offset() -> Vector2:
	return Vector2(0, radius * 0.75)


## Shadow, team ring and hover highlight (stays on the ground).
func _draw_ground() -> void:
	draw_set_transform(ground_offset(), 0.0, Vector2(1.0, 0.45))
	if (sprite_info == null or sprite_info.shadow or lift > 2.0) and stealth_look != 2:
		# A unit high in the air casts a smaller, fainter shadow on the ground (fainter too while stealthed).
		var high := clampf(lift / 400.0, 0.0, 0.45)
		var alpha := (0.32 if stealth_look == 0 else 0.14) * (1.0 - 0.9375 * high)
		draw_circle(Vector2.ZERO, radius * 1.05 * (1.0 - high), Color(0, 0, 0, alpha))
	if world != null and not dead:
		if not is_structure:
			draw_arc(Vector2.ZERO, radius * 1.22, 0, TAU, 40, Color(ring_color(), 0.7 if is_champion else 0.4), 2.5 if is_champion else 2.0, true)
		if world.hover_unit == self:
			var pulse := 0.5 + 0.5 * sin(life * 10.0)
			draw_arc(Vector2.ZERO, radius * 1.4, 0, TAU, 40, Color(ring_color(), 0.6 + 0.3 * pulse), 3.0, true)
		if world.hud != null and world.hud.inspected_unit == self:
			draw_arc(Vector2.ZERO, radius * 1.27, 0, TAU, 40, Color(1.0, 0.9, 0.5, 0.9), 2.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_body() -> void:
	var c := body_color()
	draw_circle(Vector2.ZERO, radius, c.darkened(0.4))
	draw_circle(Vector2(0, -radius * 0.1), radius * 0.86, c)
	draw_circle(Vector2(-radius * 0.3, -radius * 0.38), radius * 0.28, c.lightened(0.35))


func _draw_extra() -> void:
	pass


func _draw_statuses() -> void:
	var t := life
	var spells := summoner_visuals()
	if "ghost" in spells:
		for i in 3:
			var p := Vector2((i - 1) * 18, radius * 0.5 + sin(t * 8) * 3)
			var points := PackedVector2Array([p + Vector2(-7, 7), p, p + Vector2(7, 7)])
			draw_polyline(points, Color("073a50"), 7.0, true)
			draw_polyline(points, Color("a5f4ff"), 3.5, true)
	if "ignite" in spells:
		for i in 5:
			var p := Vector2((i - 2) * 13, radius * 0.55)
			var height := 23.0 + sin(t * 12 + i * 1.7) * 8.0
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 3), p + Vector2(-6, -height * 0.45),
				p + Vector2(3, -height), p + Vector2(8, 3)]), Color("951d14"))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-5, 1), p + Vector2(2, -height * 0.8),
				p + Vector2(5, 1)]), Color("ff852b"))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-3, 0), p + Vector2(0, -height * 0.45),
				p + Vector2(3, 0)]), Color("fff2a0"))
	if "exhaust" in spells:
		var p := Vector2(0, -radius * 0.5)
		draw_circle(p, 18, Color("251b0ed9"))
		draw_polyline(PackedVector2Array([p + Vector2(-10, -12), p + Vector2(10, -12),
			p + Vector2(-10, 12), p + Vector2(10, 12), p + Vector2(-10, -12)]), Color("ffe3a0"), 3.5, true)
	if "heal_speed" in spells:
		draw_arc(Vector2.ZERO, radius + 14 + sin(t * 9) * 5, 0, TAU, 36, Color("92ffb3"), 4.0, true)
		draw_line(Vector2(-12, -radius * 0.6), Vector2(12, -radius * 0.6), Color("efffed"), 5.0, true)
		draw_line(Vector2(0, -radius * 0.6 - 12), Vector2(0, -radius * 0.6 + 12), Color("efffed"), 5.0, true)
	# Only "quiet" shields (shield_guard 0, e.g. Wynn's W aura): the kit's VFX layer draws them instead of this circle.
	if shield > 0.0 and shield_guard > 0.0:
		var shield_color := Color("ffe295") if "barrier" in spells else Color(0.85, 0.93, 1.0)
		draw_circle(Vector2.ZERO, radius + 8.0, Color(shield_color, 0.20))
		draw_arc(Vector2.ZERO, radius + 8.0, 0, TAU, 40, Color("152b40"), 6.0, true)
		draw_arc(Vector2.ZERO, radius + 8.0, 0, TAU, 40, Color(shield_color, 0.95), 3.5, true)
		draw_arc(Vector2.ZERO, radius + 4.0, -2.4 + sin(t * 2.0) * 0.2, -1.6 + sin(t * 2.0) * 0.2, 10, Color(1, 1, 1, 0.8), 2.0)
	if flags & F_INVULN:
		draw_arc(Vector2.ZERO, radius + 12.0, t * 2.0, t * 2.0 + TAU, 40, Color(1, 0.85, 0.2, 0.9), 3.0, true)
	if flags & F_ROOT:
		for i in 3:
			var a := i * TAU / 3.0 + 0.4
			draw_arc(Vector2(cos(a), sin(a) * 0.4) * radius * 0.6 + Vector2(0, radius * 0.6), radius * 0.5, a, a + 2.4, 10, Color(0.4, 0.8, 0.25, 0.95), 4.0)
	if flags & F_STUN:
		for i in 3:
			var a := t * 5.0 + i * TAU / 3.0
			_star(Vector2(cos(a) * radius * 0.75, -radius - 10.0 + sin(a) * 4.0), 6.0, Color(1, 0.9, 0.25))
	if flags & F_RECALL and self is Champion and self.recall_timer > 8.0:
		# Recall startup: the ring closes in and brightens before the channel starts.
		var k: float = clampf((8.0 + Champion.RECALL_STARTUP - float(self.recall_timer)) / Champion.RECALL_STARTUP, 0.0, 1.0)
		draw_arc(Vector2.ZERO, (radius + 14.0) * (2.2 - 1.2 * k), 0, TAU, 40, Color(0.5, 0.75, 1.0, 0.3 + 0.6 * k), 2.0 + 2.0 * k, true)
		draw_arc(Vector2.ZERO, (radius + 14.0) * (2.2 - 1.2 * k), t * 4.0, t * 4.0 + TAU * k, 30, Color(0.85, 0.95, 1.0, 0.8), 3.0, true)
	elif flags & F_RECALL:
		var pulse := 0.5 + 0.5 * sin(t * 6.0)
		draw_arc(Vector2.ZERO, radius + 14.0, 0, TAU, 40, Color(0.5, 0.75, 1.0, 0.5 + 0.4 * pulse), 3.0, true)
		draw_rect(Rect2(-radius * 0.55, -radius * 3.2, radius * 1.1, radius * 3.2), Color(0.55, 0.75, 1.0, 0.12 + 0.08 * pulse))


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(c + Vector2.from_angle(i * TAU / 8.0 - PI / 2.0) * (r if i % 2 == 0 else r * 0.4))
	draw_colored_polygon(pts, col)


func bar_width() -> float:
	return 64.0


func bar_height() -> float:
	return 9.0


func bar_color() -> Color:
	var colorblind: bool = Game.prefs.colorblind_mode
	if world != null and world.local_champion == self:
		return COLORBLIND_SELF if colorblind else Color(0.35, 0.9, 0.35)
	if team == 2:
		return COLORBLIND_NEUTRAL if colorblind else Color(0.95, 0.8, 0.3)
	if world != null and team == world.local_team:
		return COLORBLIND_ALLY if colorblind else Color(0.3, 0.6, 1.0)
	return COLORBLIND_ENEMY if colorblind else Color(0.95, 0.3, 0.25)


func bar_top() -> float:
	if sprite != null:
		return (sprite_info.offset.y - sprite_info.top * sprite_info.scale) * stats.size - 12.0
	return -radius - 16.0


func icon_y(top: float) -> float:
	return top - 10.0


## Dev-only view (--debug_hitboxes) for tuning hit sizes against the art: the gameplay radius (white), the visible
## body box (cyan), the basic-attack reach (yellow: a body whose radius touches it is in range), the blade path of the
## clip shown and its tip in the hit frame (red), and the area of a cast or charge in progress (magenta: the ability's
## radius; violet: where a champion's center is still hit). Never shown in normal play.
func _draw_debug_hitboxes(n: Node2D) -> void:
	var o := n.to_local(global_position)
	n.draw_arc(o, radius, 0.0, TAU, 40, Color(1, 1, 1, 0.5), 1.0, true)
	var box := body_box()
	n.draw_rect(Rect2(o + Vector2(box[0]), Vector2(box[3]) - Vector2(box[0])), Color(0.3, 1.0, 1.0, 0.6), false, 1.0)
	if is_champion and not bool(attack_def.get("ranged", false)):
		n.draw_arc(o, stats.attack_range + radius, 0.0, TAU, 64, Color(1.0, 0.9, 0.2, 0.55), 1.5, true)
	var c = shown_clip
	if c is Dictionary and not (c.get("blade", {}) as Dictionary).is_empty():
		var at := global_position + _body_offset()
		var pts := PackedVector2Array()
		for s in blade_path(c, _row, -1.0, float(c.frames)):
			var tip: Vector3 = s[1]
			pts.append(n.to_local(at + Vector2(tip.x, tip.y)))
		if pts.size() >= 2:
			n.draw_polyline(pts, Color(1.0, 0.3, 0.25, 0.8), 1.5, true)
	var hit_tip := action_socket("sword_tip")
	if hit_tip.is_finite():
		n.draw_circle(n.to_local(hit_tip), 4.0, Color(1.0, 0.2, 0.2))
	if not (self is Champion):
		return
	var ab = null
	var ctx := {}
	var ch: Champion = self
	if ch.charging != null:
		ab = ch.charging.ab
		ctx = (ch.charging.ctx as Dictionary).duplicate()
		ctx.charge = ch.charge_amount
	elif ch.casting != null and not ch.casting.has("summoner"):
		ab = ch.casting.ab
		ctx = ch.casting.ctx
	if not (ab is Dictionary) or not (ab.get("indicator") is Dictionary):
		return
	var ind: Dictionary = ab.indicator
	var r := Effects.num(ind.get("radius"), ctx, 0.0)
	var dir: Vector2 = ctx.get("dir", Vector2.from_angle(face_angle))
	var col := Color(1.0, 0.3, 1.0, 0.85)
	var far := Color(0.6, 0.35, 1.0, 0.6)
	match str(ind.get("shape", "")):
		"self", "circle":
			var cc := o if str(ind.shape) == "self" else n.to_local(Vector2(ctx.get("pos", global_position)))
			n.draw_arc(cc, r, 0.0, TAU, 64, col, 2.0, true)
			n.draw_arc(cc, r + 65.0, 0.0, TAU, 64, far, 1.0, true)
		"cone":
			var half := deg_to_rad(Effects.num(ind.get("angle"), ctx, 90.0)) * 0.5
			for rr in [r, r + 65.0]:
				n.draw_arc(o, rr, dir.angle() - half, dir.angle() + half, 32, col if rr == r else far, 2.0 if rr == r else 1.0, true)
			for s in [-1.0, 1.0]:
				n.draw_line(o, o + dir.rotated(half * s) * (r + 65.0), far, 1.0, true)


func _draw_overlay(n: Node2D) -> void:
	if dead:
		return
	var w := bar_width()
	var h := bar_height()
	var top := bar_top()
	if is_champion:
		_draw_summoner_statuses(n, top + h + 9)
	var total := maxf(stats.max_hp, hp + shield)
	var x := -w * 0.5
	var colorblind: bool = Game.prefs.colorblind_mode
	var col := Color(0.6, 0.6, 0.6) if flags & F_PROTECTED else bar_color()
	var hw := w * clampf(hp / total, 0.0, 1.0)
	n.draw_rect(Rect2(x, top, w, h).grow(2.0), Color(0.04, 0.04, 0.07))
	n.draw_rect(Rect2(x, top, w, h), COLORBLIND_HP_TRACK if colorblind else Color(0.2, 0.08, 0.08))
	if hp_ghost > hp:
		var ghost_color := Color("757580") if colorblind else Color(1.0, 0.88, 0.55, 0.9)
		n.draw_rect(Rect2(x + hw, top, w * clampf((hp_ghost - hp) / total, 0.0, 1.0), h), ghost_color)
	n.draw_rect(Rect2(x, top, hw, h), col)
	n.draw_rect(Rect2(x, top, hw, maxf(h * 0.35, 1.0)), col.lightened(0.35))
	if shield > 0.0:
		n.draw_rect(Rect2(x + hw, top, w * shield / total, h), Color(0.92, 0.94, 1.0))
	if bond > 0.0:
		_draw_bond(n, Rect2(x, top, w, h))
	if is_champion:
		var step := maxf(100.0, ceilf(total / 20000.0) * 100.0)
		var v := step
		while v < total:
			var tx := x + w * v / total
			if int(v) % 1000 == 0:
				n.draw_line(Vector2(tx, top), Vector2(tx, top + h), Color("06090d"), 3.0)
				n.draw_line(Vector2(tx, top), Vector2(tx, top + h), Color("e5ead3"), 1.25)
			elif w * step / total >= 2.5:
				n.draw_line(Vector2(tx, top), Vector2(tx, top + h * 0.55), Color(0, 0, 0, 0.65), 1.0)
			v += step
	# The local champion's kit can mark an HP value on other units' bars ("bar_mark" hook: Sniff's
	# Assassinate kill line). Only that player sees it.
	var lc = world.local_champion if world != null else null
	if self is Minion and is_instance_valid(lc) and lc.team != team:
		var damage := (self as Minion).last_hit_damage(lc)
		if damage > 0.0:
			var after := clampf((hp - damage) / total, 0.0, 1.0)
			var mark := x + w * after
			var lethal := damage >= hp
			var preview_color := Color("fff2a0") if lethal else Color("f0b866")
			n.draw_rect(Rect2(mark, top, maxf(hw - w * after, 0.0), h), preview_color)
			if world.hud != null and world.hud.inspected_unit == self:
				n.draw_string(ThemeDB.fallback_font, Vector2(-70, top + h + 14), "-%d HP / attack" % roundi(damage),
					HORIZONTAL_ALIGNMENT_CENTER, 140, 11, preview_color)
	if is_instance_valid(lc) and lc != self and lc.hooks.has("bar_mark"):
		var mv := float(lc.hooks.bar_mark.call(lc, self))
		if mv > 0.0:
			var mx := x + w * clampf(mv / total, 0.0, 1.0)
			n.draw_line(Vector2(mx, top - 3), Vector2(mx, top + h + 3), Color(0.0, 0.0, 0.0, 0.9), 4.0)
			n.draw_line(Vector2(mx, top - 3), Vector2(mx, top + h + 3), Color(1.0, 1.0, 1.0), 2.0)
	if flags & F_PROTECTED:
		n.draw_string(ThemeDB.fallback_font, Vector2(x, top - 3), "protected", HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color(0.8, 0.8, 0.8))
	if colorblind and world != null and team != 2 and team != world.local_team:
		var marker := Vector2(w * 0.5 + 6.0, top + h * 0.5)
		var diamond := PackedVector2Array([Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT])
		n.draw_set_transform(marker, 0.0, Vector2(6.0, 6.0))
		n.draw_colored_polygon(diamond, Color("0a0a12"))
		n.draw_set_transform(marker, 0.0, Vector2(4.0, 4.0))
		n.draw_colored_polygon(diamond, COLORBLIND_ENEMY)
		n.draw_set_transform(Vector2.ZERO)
	_draw_status_icons(n, icon_y(top))


## Bond of Life: a crimson strip along the bottom of the health bar (full width = 100% max HP),
## with a brighter line for anything above 100% and a pulsing outline once it reaches 100%.
func _draw_bond(n: CanvasItem, r: Rect2) -> void:
	var frac := bond / maxf(float(stats.max_hp), 1.0)
	var sh := maxf(r.size.y * 0.45, 2.0)
	n.draw_rect(Rect2(r.position.x, r.end.y - sh, r.size.x * minf(frac, 1.0), sh), BOND_COLOR)
	if frac > 1.0:
		n.draw_rect(Rect2(r.position.x, r.end.y - sh, r.size.x * minf(frac - 1.0, 1.0), maxf(sh * 0.4, 1.0)), BOND_COLOR.lightened(0.55))
	if frac >= 1.0:
		var pulse := 0.55 + 0.45 * sin(life * 8.0)
		n.draw_rect(r.grow(1.5), Color(BOND_COLOR.lightened(0.3), pulse), false, 1.5)


const SUMMONER_VISUALS := {
	"ghost": ["GHOST", Color("83eaff")], "ignite": ["IGNITE", Color("ff9854")],
	"exhaust": ["EXHAUST", Color("ffe3a0")], "barrier": ["BARRIER", Color("ffe295")],
	"heal_speed": ["HEAL", Color("92ffb3")]}

var remote_status_rows: Array = []


func summoner_visuals() -> Array[String]:
	var ids: Array[String] = []
	for row: Dictionary in remote_status_rows if puppet else statuses:
		var id := str(row.get("id", ""))
		if not SUMMONER_VISUALS.has(id) or id in ids:
			continue
		if puppet:
			var expiry := float(row.expires_at)
			if expiry >= 0.0 and expiry <= world.time:
				continue
		elif float(row.get("time", -1.0)) == 0.0:
			continue
		ids.append(id)
	return ids


func _draw_summoner_statuses(n: CanvasItem, y: float) -> void:
	var spells := summoner_visuals()
	for i in spells.size():
		var visual: Array = SUMMONER_VISUALS[spells[i]]
		var row := i / 2
		var columns := mini(2, spells.size() - row * 2)
		var rect := Rect2(-columns * 34 + (i % 2) * 68, y + row * 23, 64, 20)
		n.draw_rect(rect, Color("08121def"))
		n.draw_rect(rect, visual[1], false, 1.5)
		n.draw_string(ThemeDB.fallback_font, rect.position + Vector2(3, 14), visual[0],
			HORIZONTAL_ALIGNMENT_CENTER, 58, 11, Color.WHITE)


func status_rows() -> Array:
	if puppet:
		return _flag_status_rows(remote_status_rows.filter(func(row): return float(row.expires_at) < 0.0 or float(row.expires_at) > world.time))
	var out := []
	for s: Dictionary in statuses:
		var remaining := float(s.get("time", -1.0))
		if remaining == 0.0:
			continue
		var id := str(s.get("id", s.get("item", s.get("key", s.type))))
		if id.is_empty():
			id = str(s.type)
		var kind := str(s.type)
		var source = s.get("source")
		var source_team := int(s.get("_source_team", team))
		var source_character := str(s.get("_source_character", ""))
		if is_instance_valid(source) and source is Champion:
			source_team = source.team
			source_character = source.char_id
		if kind == "buff" and source_team != team:
			kind = "debuff"
		var name := str(s.get("name", s.get("label", id.replace("_", " ").capitalize())))
		if Game.items.has(id):
			name = Game.items[id].name
		var details := []
		for key in s.get("add", {}):
			details.append(ItemUI.stat_line(key, s.add[key]))
		for key in s.get("mult", {}):
			var stat: Array = ItemUI.STAT_NAMES.get(key, [str(key).capitalize(), false])
			details.append("%s x%s" % [stat[0], ItemUI._fmt(float(s.mult[key]))])
		if s.has("amount"):
			details.append("Amount: " + ItemUI._fmt(float(s.amount)))
		var desc := str(s.get("description", StatusIcons.DESCRIPTIONS.get(kind, "Active combat effect.")))
		if not details.is_empty():
			desc += "\n" + "\n".join(details)
		out.append({"id": id, "name": name, "kind": kind, "description": desc,
			"expires_at": -1.0 if s.get("persistent", false) or remaining < 0.0 else world.time + remaining,
			"stacks": int(s.get("stacks", 0)), "icon_character": source_character,
			"icon_key": s.get("icon", "") if s.get("icon") is String else ""})
		if id == "kinkou_weakpoint":
			out[-1].weakpoint_angle = float(s.angle)
			out[-1].weakpoint_expose = float(s.expose)
			out[-1].source_id = source.net_id if is_instance_valid(source) else 0
	if self is Champion and world.jungle != null:
		for objective: Dictionary in world.jungle.objective_statuses(self):
			out = out.filter(func(row): return row.id != objective.id)
			out.append({"id": objective.id, "name": objective.get("name", str(objective.id).replace("_", " ").capitalize()),
				"kind": objective.icon, "description": objective.get("description", "Active jungle objective benefit."),
				"stacks": objective.stacks, "expires_at": -1.0 if float(objective.remaining) < 0.0 else world.time + float(objective.remaining)})
	return _flag_status_rows(out)


func _flag_status_rows(rows: Array) -> Array:
	var out := rows.filter(func(row):
		if not row.has("flag"):
			return true
		if int(row.flag) > 0:
			return bool(flags & int(row.flag))
		return shield > 0.0 if row.kind == "shield" else bond > 0.0)
	var icons := []
	for pair in [[F_SLEEP, "sleep"], [F_DROWSY, "drowsy"], [F_STUN, "stun"], [F_ROOT, "root"], [F_SILENCE, "silence"], [F_SLOW, "slow"], [F_DOT, "dot"],
			[F_HOT, "hot"], [F_BUFF, "buff"], [F_DEBUFF, "debuff"], [F_INVULN, "invuln"]]:
		if flags & pair[0]:
			icons.append(pair)
	if shield > 0.0:
		icons.append([0, "shield"])
	if bond > 0.0:
		icons.append([0, "bond"])
	if flags & F_AIR:
		icons.append([F_AIR, "airborne"])
	for pair in icons:
		var ic: String = pair[1]
		if ic in ["buff", "debuff"] and not out.is_empty():
			continue
		if not out.any(func(row): return row.kind == ic):
			out.append({"id": ic, "name": str(ic).capitalize(), "kind": ic,
				"description": StatusIcons.DESCRIPTIONS.get(ic, "Active combat effect."), "expires_at": -1.0, "stacks": 0, "flag": pair[0]})
	return out


func status_rect(index: int) -> Rect2:
	var columns := maxi(1, int(bar_width() / 19.0))
	return Rect2(Vector2(-bar_width() * 0.5 + (index % columns) * 19.0,
		icon_y(bar_top()) - 18.0 - int(index / columns) * 19.0), Vector2(17, 17))


func _draw_status_icons(n: Node2D, _y: float) -> void:
	var rows := status_rows()
	if is_instance_valid(world.local_champion):
		for row in rows:
			if row.id == "kinkou_weakpoint" and row.get("source_id", 0) == world.local_champion.net_id:
				var angle: float = row.weakpoint_angle
				var color := Color("#f7d76a") if world.time >= row.weakpoint_expose else Color("#80758f")
				n.draw_arc(Vector2.ZERO, radius + 14.0, angle - PI / 4.0, angle + PI / 4.0, 16, color, 4.0, true)
	for i in rows.size():
		StatusIcons.draw_entry(n, status_rect(i), rows[i], world.time)


