extends Node
## Regression suite for Yareli (characters/yareli, scripts/combat/yareli_kit.gd):
##   godot --headless --path . res://tests/yareli.tscn
## Every rule of her kit is checked against the running game: stats, Critical Flow, Toxocyst charge and Overdrive
## (ricochets), Merulina (health, damage redirection, destruction, cooldown, fountain, death), how the board
## handles, shooting and casting while it glides, Sea Snares, Merulina Guardian, Riptide, and what clients are told.
## `--only=flow,ride` (after `--`) runs some groups only.

const CENTER := Vector2(1440, 900)
const Q_MULT := 0.20
const Q_RICO := 0.80
const GROUPS := ["stats", "flow", "charge", "overdrive", "merulina", "ride", "shoot", "snare", "guardian", "riptide", "death", "view"]

var failed := false
var checks := 0
var world: World
var y: Champion
var st: Dictionary
var _peer := 9300


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error("[yareli] " + message)


func near(a: float, b: float, eps := 0.05) -> bool:
	return absf(a - b) <= eps


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func secs(t: float) -> void:
	await frames(ceili(t * 60.0))


func _ready() -> void:
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "yareli", "compact": "0", "fog": "0"}
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null:
		return
	if world.local_champion == null or world.local_champion.char_id != "yareli":
		check(false, "Yareli must be selectable")
		get_tree().quit(1)
		return
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	y = world.local_champion
	y.rune_state = null
	y.recompute_stats()
	for u in world.units.duplicate():
		if u is Dummy:
			world.despawn(u)
	var only: Array = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = Array(arg.get_slice("=", 1).split(","))
	var errors := Game.content_errors.duplicate()
	for i in range(errors.size() - 1, -1, -1):
		if str(errors[i]).contains("sprite.json"):
			errors.remove_at(i)        # the art is checked by tests/yareli_art.tscn
	check(errors.is_empty(), "her data and effects load: %s" % str(errors))
	if only.is_empty() or "stats" in only:
		test_stats()
	y.base_stats.hp_regen = 0.0
	y.base_stats.mana_regen = 0.0
	y.base_stats.max_mana = 5000.0
	y.level = 18
	for slot in ["q", "w", "e"]:
		y.ranks[slot] = 1
	y.ranks.r = 1
	y.skill_points = 0
	y.recompute_stats()
	st = YareliKit._state(y)
	for g in GROUPS:
		if g == "stats" or not (only.is_empty() or g in only):
			continue
		await reset()
		await call("test_" + g)
		print("[yareli] %-9s %s" % [g, "ok" if not failed else "FAILED so far"])
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	print("[yareli] %d checks: %s" % [checks, "FAIL" if failed else "PASS"])
	world.shutdown()
	await frames(2)
	get_tree().quit(int(failed))


# ------------------------------------------------------------------ fixtures ---

func dummy(at: Vector2, armor := 0.0, mr := 0.0) -> Dummy:
	var d: Dummy = world.spawn("dummy", {"pos": at, "hp": 1000000.0, "armor": armor, "mr": mr})
	d.set_physics_process(false)
	return d


func champ(team: int, at: Vector2, character := "fih") -> Champion:
	_peer += 1
	var c: Champion = world.spawn("champion", {"peer": _peer, "team": team, "character": character, "name": "Fixture %d" % _peer, "pos": at})
	c.rune_state = null
	c.set_physics_process(false)
	return c


func minion(type: String, at: Vector2) -> Minion:
	var m: Minion = world.spawn("minion", {"team": 1, "lane": 0, "type": type, "pos": at})
	m.set_physics_process(false)
	return m


func monster(kind: String, at: Vector2) -> Monster:
	var m: Monster = world.spawn("monster", {"kind": kind, "pos": at})
	m.set_physics_process(false)
	return m


func clear(units: Array) -> void:
	for u in units:
		if is_instance_valid(u):
			if u is Champion:
				world.champions.erase(u.peer)
			world.despawn(u)


func snare(u: Unit) -> void:
	u.add_status({"type": "mark", "id": YareliKit.MARK, "time": 4.0, "max_stacks": 999, "add_stacks": 1}, y, "%d:%s" % [y.net_id, YareliKit.MARK])


## Her on foot, healthy, idle, everything off cooldown, at `at`.
func reset(at := CENTER) -> void:
	if st.mounted:
		YareliKit._dismount(y, "recast")
	for k in y.cooldowns:
		y.cooldowns[k] = 0.0
	y.cd_floor_end.clear()
	y.statuses.clear()
	y.casting = null
	y.cancel_attack_windup(true)
	y.clear_windup()
	y.attack_cd = 0.0
	y.recovery_lock = 0.0
	y.attack_target = null
	y.move_goal = null
	y.amove = null
	y.move_dir = Vector2.ZERO
	y.pending_cast = null
	y._buffered = null
	y.forced = null
	y.teleport(at)
	y.velocity = Vector2.ZERO
	y.base_stats.crit_chance = 0.0
	y.base_stats.ability_haste = 0.0
	y.base_stats.ability_power = 0.0
	y.recompute_stats()
	y.hp = y.stats.max_hp
	y.mana = y.stats.max_mana
	st.vel = Vector2.ZERO
	st.charge = 0.0
	st.shots = 0
	st.over_until = 0.0
	st.flow = false
	st.move_t = 0.0
	st.still_t = 0.0
	st.last_pos = at
	st.guard_until = 0.0
	st.strafe = false
	st.snared.clear()
	await frames(2)


func mount() -> void:
	y.cooldowns.w = 0.0
	y.cd_floor_end.clear()
	check(y.cast("w", y.global_position, 0), "W casts")
	await frames(20)
	check(st.mounted, "she is riding Merulina a quarter of a second after casting W")
	st.mounted_at = -100.0


## One basic attack that lands at once (no projectile flight).
func strike(t: Unit, crit := false) -> void:
	y.land_attack(t, y.stats.attack_damage * (y.stats.crit_damage if crit else 1.0), crit, y.attack_def)


func speed_now(before: Vector2) -> float:
	return y.global_position.distance_to(before) * 60.0


# --------------------------------------------------------------------- tests ---

func test_stats() -> void:
	var s: Dictionary = y.base_stats        # what she is at level 1, before items
	check(near(s.max_hp, 590.0) and near(s.attack_damage, 58.0) and near(s.attack_speed, 0.9) and near(s.attack_range, 500.0),
		"base health 590, attack damage 58, attack speed 0.90, range 500 (got %.0f / %.0f / %.2f / %.0f)" % [s.max_hp, s.attack_damage, s.attack_speed, s.attack_range])
	check(near(s.move_speed, 330.0) and near(s.armor, 26.0) and near(s.magic_resist, 30.0) and near(s.max_mana, 340.0),
		"base move speed 330, armor 26, magic resist 30, mana 340")
	var g: Dictionary = y.def.per_level
	check(near(g.max_hp, 100.0) and near(g.attack_damage, 2.6) and near(g.bonus_attack_speed, 0.025) and near(g.armor, 4.2)
		and near(g.magic_resist, 1.3) and near(g.max_mana, 45.0), "growth: +100 health, +2.6 AD, +2.5% attack speed, +4.2 armor, +1.3 MR, +45 mana")
	check(y.attack_def.ranged and str(Champion.role_of(y.def)) == "marksman", "a ranged marksman")
	var ab: Dictionary = y.def.abilities
	check(ab.q.cooldown == [12.0, 11.0, 10.0, 9.0, 8.0] and near(ab.q.cost, 50.0), "Q: cooldown 12-8, 50 mana")
	check(ab.e.cooldown == [16.0, 15.0, 14.0, 13.0, 12.0] and near(ab.e.cost, 60.0) and near(ab.e.range, 800.0), "E: cooldown 16-12, 60 mana, range 800")
	check(ab.r.cooldown == [120.0, 100.0, 80.0] and near(ab.r.cost, 100.0) and near(ab.r.range, 650.0), "R: cooldown 120/100/80, 100 mana, range 650")
	check(near(ab.w.cost, 60.0) and near(ab.w.variants.mounted.cost, 0.0) and near(ab.w.variants.mounted.cooldown, 45.0), "W: 60 mana to summon, free to dismiss, 45 s")


func test_flow() -> void:
	var flow := func() -> bool: return bool(st.flow)
	check(not flow.call() and near(y.stats.crit_chance, 0.0), "no Critical Flow while standing")
	y.command("move", [CENTER + Vector2(700, 0)])
	await secs(1.35)
	check(not flow.call(), "not yet after 1.35 s of movement")
	await secs(0.3)
	check(flow.call() and near(y.stats.crit_chance, 0.10), "10%% critical strike chance after 1.5 s of movement (crit %.2f)" % y.stats.crit_chance)
	check(bool(YareliKit.view(y).flow), "the view says so")
	y.command("stop", [])
	await secs(0.35)
	check(flow.call() and near(y.stats.crit_chance, 0.10), "it lingers after she stops")
	await secs(0.3)
	check(not flow.call() and near(y.stats.crit_chance, 0.0), "and ends 0.5 s after she stopped")
	# Resuming inside the linger keeps it.
	y.command("move", [CENTER + Vector2(-300, 0)])
	await secs(1.7)
	y.command("stop", [])
	await secs(0.3)
	y.command("move", [CENTER + Vector2(300, 0)])
	await secs(0.6)
	check(flow.call(), "moving again within the linger keeps Critical Flow")
	# A move order without movement is not movement.
	await reset()
	y.add_status({"type": "root", "time": 5.0}, null, "test_root")
	y.command("move", [CENTER + Vector2(600, 0)])
	await secs(2.0)
	check(not flow.call() and y.move_goal != null, "a move order that moves nothing builds nothing")
	# On foot an attack stops her, so it never builds while she stands and shoots.
	await reset()
	var d := dummy(CENTER + Vector2(300, 0))
	y.command("attack", [d.net_id])
	await secs(2.2)
	check(not flow.call() and d.total_taken > 0.0, "standing and attacking on foot gives no Critical Flow")
	# Riding, she keeps moving through her attacks.
	await reset(CENTER + Vector2(-500, 150))
	await mount()
	d.teleport(CENTER + Vector2(0, -150))
	var before := d.total_taken
	y.command("attack", [d.net_id])
	y.command("move", [CENTER + Vector2(500, 150)])
	await secs(2.4)
	check(flow.call() and d.total_taken > before, "riding past a target she shoots at keeps Critical Flow")
	clear([d])


func test_charge() -> void:
	var d := dummy(CENTER + Vector2(300, 0))
	var m := minion("melee", CENTER + Vector2(300, 120))
	var small := monster("murk_wolf", CENTER + Vector2(300, -120))
	var big := monster("gromp", CENTER + Vector2(300, 240))
	var epic := monster("dragon", CENTER + Vector2(300, -260))
	strike(d)
	check(near(st.charge, 1.0), "a hit on a champion-like target gives 1 charge (got %.2f)" % st.charge)
	strike(m)
	check(near(st.charge, 1.5), "a lane minion gives 0.5")
	strike(small)
	check(near(st.charge, 2.0), "a small monster gives 0.5")
	strike(big)
	check(near(st.charge, 3.0), "a large monster gives 1")
	strike(epic)
	check(near(st.charge, 4.0), "an epic monster gives 1")
	d.is_structure = true
	check(near(YareliKit._charge_for(y, d), 0.0), "structures give none")
	d.is_structure = false
	for i in 9:
		strike(d)
	check(near(st.charge, 8.0), "the charge stops at 8")
	check(near(float(YareliKit.view(y).charge), 8.0) and near(float(y.counters[YareliKit.CHARGE]), 8.0), "view and counter follow")
	# Decay: nothing for 6 s after the last hit, then 1 per second.
	st.last_hit = world.time - 5.5
	await secs(0.3)
	check(near(st.charge, 8.0), "no decay within 6 s of the last hit")
	st.last_hit = world.time - 6.01
	await secs(1.0)
	check(near(st.charge, 7.0, 0.08), "then 1 charge per second (got %.2f)" % st.charge)
	strike(d)
	var held: float = st.charge
	await secs(0.5)
	check(near(st.charge, held), "landing an attack stops the decay")
	# An attack that is blocked charges nothing.
	st.charge = 2.0
	d.add_status({"type": "invulnerable", "id": "t_inv", "time": 99.0}, null, "t_inv")
	strike(d)
	check(near(st.charge, 2.0), "a blocked attack gives no charge")
	clear([d, m, small, big, epic])


func test_overdrive() -> void:
	var primary := dummy(CENTER + Vector2(350, 0))
	var second := dummy(CENTER + Vector2(350, 300))
	var third := dummy(CENTER + Vector2(350, -330))
	var ad: float = y.stats.attack_damage
	st.charge = 3.5
	y.counters[YareliKit.CHARGE] = 3.5
	var mana := y.mana
	check(not y.cast("q", y.global_position, 0) and near(y.mana, mana) and int(st.shots) == 0, "Q needs 4 charge")
	for rank in [1, 5]:
		await reset()
		y.ranks.q = rank
		st.charge = 5.5
		y.counters[YareliKit.CHARGE] = 5.5
		mana = y.mana
		var speed0: float = y.stats.attack_speed
		var seq := y.anim_seq
		check(y.cast("q", y.global_position, 0), "Q casts at 5.5 charge (rank %d)" % rank)
		check(y.casting == null and y.anim_seq == seq and int(st.shots) == 25, "Q immediately loads 25 shots with no cast animation")
		await frames(2)
		check(near(st.charge, 0.0), "it spends all of the charge")
		check(near(mana - y.mana, 50.0), "50 mana")
		check(near(y.cooldowns.q, [12.0, 11.0, 10.0, 9.0, 8.0][rank - 1], 0.1), "cooldown %.0f s at rank %d" % [y.cooldowns.q, rank])
		check(near(y.stats.attack_speed, speed0, 0.001), "Q does not change basic attack speed at rank %d" % rank)
		check(near(float(st.over_until) - world.time, 8.0, 0.1), "for up to 8 s")
	y.ranks.q = 1
	# One ability shot hits its target and bounces once.
	var t0 := primary.total_taken
	var s0 := second.total_taken
	var h0 := third.total_taken
	y.perform_attack(primary, 0.2)
	check(int(st.shots) == 24, "a shot leaving the pistol uses up one round")
	await frames(4)
	check(near(primary.total_taken - t0, ad * Q_MULT, 0.1), "the fast bullet reaches its target within four frames and deals 20%% AD")
	await frames(3)
	check(near(second.total_taken - s0, ad * Q_MULT * Q_RICO, 0.1), "the ricochet hits the nearest enemy within seven frames for 80%% damage")
	check(near(third.total_taken - h0, 0.0), "only one more enemy is hit and it does not bounce on")
	check(near(st.charge, 0.0), "empowered attacks build no charge")
	# Every bullet can crit, but only the first bullet in each group of eight applies on-hit.
	await reset()
	st.charge = 5.5
	y.counters[YareliKit.CHARGE] = 5.5
	check(y.cast("q", y.global_position, 0), "Q starts a fresh on-hit cadence")
	y.base_stats.crit_chance = 1.0
	y.recompute_stats()
	y.add_status({"type": "buff", "id": "t_onhit", "time": 99.0, "add": {}, "mult": {}, "triggers": [
		{"on": "attack_launch", "effects": [{"type": "damage", "amount": 15, "damage_type": "true"}]},
		{"on": "attack", "effects": [{"type": "damage", "amount": 25, "damage_type": "true"}]}]}, y, "t_onhit")
	var critical := ad * Q_MULT * float(y.stats.crit_damage)
	for shot in range(1, 18):
		t0 = primary.total_taken
		s0 = second.total_taken
		y.perform_attack(primary, 0.2)
		await frames(8)
		var extra := 25.0 if shot in [1, 9, 17] else 0.0
		check(near(primary.total_taken - t0, critical + extra, 0.1), "bullet %d crits and applies on-hit only if scheduled (%.1f damage)" % [shot, primary.total_taken - t0])
		check(near(second.total_taken - s0, critical * Q_RICO, 0.1), "ricochet %d inherits the critical damage but no on-hit" % shot)
	check(near(st.charge, 0.0), "even on-hit bullets do not build Toxocyst charge")
	y.base_stats.crit_chance = 0.0
	y.recompute_stats()
	# Champions first, even when something else is nearer.
	var foe := champ(1, CENTER + Vector2(350, -420))
	var hp := foe.hp
	s0 = second.total_taken
	y.perform_attack(primary, 0.2)
	await secs(0.6)
	check(foe.hp < hp and near(second.total_taken - s0, 0.0), "ricochets go for an enemy champion first")
	var mit := 100.0 / (100.0 + float(foe.stats.armor))
	check(near(hp - foe.hp, ad * Q_MULT * Q_RICO * mit, 0.1), "as physical damage against the second target's armor (%.1f)" % (hp - foe.hp))
	# Nobody in reach: no ricochet.
	clear([foe])
	second.teleport(CENTER + Vector2(350, 520))
	third.teleport(CENTER + Vector2(350, -520))
	s0 = second.total_taken
	y.perform_attack(primary, 0.2)
	await secs(0.6)
	check(near(second.total_taken - s0, 0.0), "no ricochet beyond 450")
	st.shots = 1
	y.perform_attack(primary, 0.2)
	await frames(3)
	check(int(st.shots) == 0 and y.find_status(YareliKit.OVERDRIVE).is_empty(), "Overdrive ends with the last empowered attack")
	await secs(0.5)
	t0 = primary.total_taken
	y.perform_attack(primary, 0.2)
	await secs(0.5)
	check(st.charge > 0.0 and near(primary.total_taken - t0, ad + 40.0, 0.1), "the next attack builds charge and triggers normal launch and on-hit effects")
	# Measure the cadence through actual attack orders, not direct calls to perform_attack.
	for riding in [false, true]:
		await reset()
		if riding:
			await mount()
		st.charge = 8.0
		y.counters[YareliKit.CHARGE] = 8.0
		check(y.cast("q", y.global_position, 0) and int(st.shots) == 40, "a full charge loads 40 shots")
		y.command("attack", [primary.net_id])
		if riding:
			y.command("move", [CENTER + Vector2(600, 120)])
		await frames(60)
		check(int(st.shots) == 28, "12 shots fire in one second while %s (got %d)" % ["riding" if riding else "on foot", 40 - int(st.shots)])
		if riding:
			check(y.global_position.distance_to(CENTER) > 350.0, "the rapid fire does not stop the board")
	# The eight seconds.
	await reset()
	st.charge = 8.0
	y.counters[YareliKit.CHARGE] = 8.0
	check(y.cast("q", y.global_position, 0), "Q casts at full charge")
	await frames(2)
	check(int(st.shots) == 40, "8 charge is 40 shots")
	st.over_until = world.time + 0.1
	await secs(0.3)
	check(int(st.shots) == 0 and y.find_status(YareliKit.OVERDRIVE).is_empty(), "unused empowered attacks are lost when the time is up")
	clear([primary, second, third])


func test_merulina() -> void:
	var mana := y.mana
	for rank in [1, 3, 5]:
		await reset()
		y.ranks.w = rank
		mana = y.mana
		await mount()
		var want: float = [250.0, 300.0, 350.0, 400.0, 450.0][rank - 1] + 0.1 * float(y.stats.max_hp)
		check(near(st.board_max, want, 0.1) and near(st.board_hp, want, 0.1), "rank %d: Merulina has %.0f health (%.0f)" % [rank, want, st.board_max])
		check(near(mana - y.mana, 60.0), "summoning costs 60 mana")
	y.ranks.w = 1
	check(near(y.stats.move_speed, 550.0), "550 move speed while riding (%.0f)" % y.stats.move_speed)
	y.add_status({"type": "buff", "id": "t_speed", "time": 10.0,
		"add": {"move_speed": 45.0, "move_speed_bonus": 0.20, "move_speed_uncapped": 30.0}, "mult": {}}, y, "t_speed")
	y.recompute_stats()
	check(near(y.stats.move_speed, 550.0), "Merulina replaces flat, percent and uncapped move speed bonuses")
	y.remove_status_id("t_speed")
	check(y.active_ability("w").name == "Dismiss Merulina" and YareliKit.sprite_form(y) == "mounted", "W turns into the dismissal, the sprite into its riding form")
	# Half of what she would take after her resistances goes to Merulina.
	var hp := y.hp
	var board: float = st.board_hp
	var mit := 100.0 / (100.0 + float(y.stats.armor))
	var dealt := y.take_damage(100.0, null, "physical")
	check(near(dealt, 100.0 * mit, 0.01), "the attacker dealt the whole hit (%.2f)" % dealt)
	check(near(hp - y.hp, 50.0 * mit, 0.01) and near(board - float(st.board_hp), 50.0 * mit, 0.01),
		"Yareli and Merulina each take half of it after armor (%.2f / %.2f)" % [hp - y.hp, board - float(st.board_hp)])
	hp = y.hp
	board = st.board_hp
	y.take_damage(80.0, null, "true")
	check(near(hp - y.hp, 40.0, 0.01) and near(board - float(st.board_hp), 40.0, 0.01), "true damage is split the same way; Merulina has no resistances")
	# Her own shield only has to take her half.
	y.add_status({"type": "shield", "amount": 30.0, "time": 9.0, "dtype": "all"}, y, "t_shield")
	hp = y.hp
	board = st.board_hp
	y.take_damage(100.0, null, "true")
	check(near(hp - y.hp, 20.0, 0.01) and near(board - float(st.board_hp), 50.0, 0.01), "Merulina's share comes off before Yareli's shields")
	y.statuses = y.statuses.filter(func(s): return s.type != "shield")
	# Fountain: Merulina is restored while she is ridden there, and Yareli heals as usual.
	st.board_hp = 40.0
	y.hp = 100.0
	y.teleport(world.map.spawn_point(0) + Vector2(60, 0))
	st.last_pos = y.global_position
	await secs(0.6)
	check(near(st.board_hp, st.board_max), "her own fountain heals Merulina to full")
	check(y.hp > 100.0, "and Yareli as usual")
	y.teleport(CENTER)
	y.hp = y.stats.max_hp
	await frames(2)
	# What Merulina can't take comes back to Yareli; at zero she is destroyed.
	st.board_hp = 10.0
	hp = y.hp
	y.base_stats.ability_haste = 100.0
	y.recompute_stats()
	y.take_damage(100.0, null, "true")
	check(near(hp - y.hp, 90.0, 0.01), "damage beyond Merulina's health spills over to Yareli (%.1f)" % (hp - y.hp))
	check(not st.mounted and near(st.board_hp, 0.0), "at zero health Merulina is destroyed and Yareli dismounted")
	check(near(y.cooldowns.w, 45.0, 0.05), "45 s until she can be summoned again, whatever the ability haste (%.1f)" % y.cooldowns.w)
	check(near(y.stats.move_speed, 330.0) and YareliKit.sprite_form(y) == "" and y.active_ability("w").name == "Merulina", "she is on foot again")
	y.change_cooldown("w", 30.0, false)
	check(y.cooldowns.w > 44.0, "cooldown cuts do not shorten it either (%.1f)" % y.cooldowns.w)
	check(not y.cast("w", y.global_position, 0), "no summoning during the cooldown")
	hp = y.hp
	y.take_damage(50.0, null, "true")
	check(near(hp - y.hp, 50.0, 0.01), "on foot she takes everything herself")
	# A new summon is at full health.
	await reset()
	await mount()
	check(near(st.board_hp, st.board_max) and st.board_max > 0.0, "a new summon starts at full health")
	# Dismissing: free, and the same 45 s.
	y.base_stats.ability_haste = 100.0
	y.recompute_stats()
	y.cooldowns.w = 0.0
	mana = y.mana
	check(y.cast("w", y.global_position, 0), "W again dismisses her")
	await frames(3)
	check(not st.mounted and near(y.mana, mana) and near(y.cooldowns.w, 45.0, 0.1), "dismissing is free and costs the same 45 s (%.1f)" % y.cooldowns.w)
	# Her maximum follows Yareli's health.
	await reset()
	await mount()
	var before: float = st.board_max
	y.base_stats.max_hp += 500.0
	y.recompute_stats()
	await frames(3)
	check(near(float(st.board_max) - before, 50.0, 0.1) and near(st.board_hp, st.board_max, 0.1), "Merulina's maximum grows with 10%% of Yareli's health")
	y.base_stats.max_hp -= 500.0
	y.recompute_stats()


## How the board handles: smooth start, top speed, a quick stop, speed lost in carves, slow reversals.
func test_ride() -> void:
	await reset(Vector2(700, 900))
	await mount()
	var top: float = y.stats.move_speed
	var east := Vector2(2300, 900)
	y.command("move", [east])
	var prev := y.global_position
	var trace: Array = []
	for i in 72:
		await frames(1)
		trace.append(speed_now(prev))
		prev = y.global_position
	check(trace[5] < top * 0.45, "she does not start at full speed (%.0f after 0.1 s)" % trace[5])
	check(trace[41] >= top * 0.97, "but is at top speed within 0.7 s (%.0f)" % trace[41])
	var smooth := true
	for i in range(1, 40):
		if trace[i] < trace[i - 1] - 1.0:
			smooth = false
	check(smooth, "picking up speed is smooth")
	check(near(trace[71], 550.0, 1.5), "top speed 550 (%.1f)" % trace[71])
	# Stopping.
	var from := y.global_position
	y.command("stop", [])
	var stop_frames := 0
	for i in 40:
		prev = y.global_position
		await frames(1)
		stop_frames += 1
		if speed_now(prev) < 3.0:
			break
	check(stop_frames <= 18 and y.global_position.distance_to(from) < 60.0, "she stops within 0.3 s and 60 units (%.2f s, %.0f)" % [stop_frames / 60.0, y.global_position.distance_to(from)])
	# A click destination: she arrives and stands on it.
	await reset(Vector2(900, 900))
	await mount()
	y.command("move", [Vector2(1500, 900)])
	await secs(3.0)
	check(y.global_position.distance_to(Vector2(1500, 900)) < 10.0 and y.move_goal == null and (st.vel as Vector2).length() < 1.0,
		"she comes to rest on the spot she was sent to (%.1f away)" % y.global_position.distance_to(Vector2(1500, 900)))
	# Turns: a shallow one costs next to nothing, a sharp one costs speed, a reversal costs most and takes longest.
	var results := {}
	for angle in [30.0, 110.0, 180.0]:
		await reset(Vector2(800, 900))
		await mount()
		y.command("move", [Vector2(2400, 900)])
		await secs(1.2)
		var at := y.global_position
		var aim := Vector2.from_angle(deg_to_rad(angle))
		y.command("steer", [aim])
		var slowest := top
		var settle := -1.0
		var drift := 0.0
		for i in 120:
			prev = y.global_position
			await frames(1)
			var v := y.global_position - prev
			var s := v.length() * 60.0
			slowest = minf(slowest, s)
			drift = maxf(drift, (y.global_position - at).dot(Vector2.RIGHT))
			if settle < 0.0 and s >= top * 0.95 and absf(v.angle_to(aim)) < deg_to_rad(4.0):
				settle = (i + 1) / 60.0
				break
		results[angle] = {"slowest": slowest, "settle": settle, "drift": drift}
	print("[yareli] turns (lowest speed / seconds until back at speed / carried on): ", results)
	check(results[30.0].slowest >= top * 0.9, "a shallow turn keeps her speed (lowest %.0f)" % results[30.0].slowest)
	check(results[110.0].slowest < top * 0.88, "a sharp turn costs speed (lowest %.0f)" % results[110.0].slowest)
	check(results[180.0].slowest < results[110.0].slowest and results[180.0].slowest >= top * 0.3,
		"a reversal costs the most, without stalling (lowest %.0f)" % results[180.0].slowest)
	check(results[30.0].settle > 0.0 and results[110.0].settle > results[30.0].settle and results[180.0].settle > results[110.0].settle,
		"the sharper the turn, the longer until she is back at speed (%.2f / %.2f / %.2f s)" % [results[30.0].settle, results[110.0].settle, results[180.0].settle])
	check(results[180.0].settle < 1.4, "a reversal is done in well under a second and a half (%.2f s)" % results[180.0].settle)
	check(results[180.0].drift < 150.0, "she has traction: a reversal carries her no more than 150 further (%.0f)" % results[180.0].drift)
	# A spot close beside her at full speed lies inside her turning circle: she brakes and hooks onto it.
	await reset(Vector2(1300, 900))
	await mount()
	y.command("move", [Vector2(2400, 900)])
	await secs(1.2)
	var spot := y.global_position + Vector2(0, -60)
	y.command("move", [spot])
	var hook_len := 0.0
	var hook_frames := 0
	prev = y.global_position
	for i in 90:
		await frames(1)
		hook_frames += 1
		hook_len += y.global_position.distance_to(prev)
		prev = y.global_position
		if y.move_goal == null and (st.vel as Vector2).length() < 5.0:
			break
	check(hook_frames <= 36 and hook_len < 125.0 and y.global_position.distance_to(spot) < 6.0,
		"a spot 60 beside her at full speed: she hooks onto it instead of circling it (%.2f s, %.0f travelled)" % [hook_frames / 60.0, hook_len])
	# Slowed, she slows down at once instead of coasting.
	await reset(Vector2(800, 900))
	await mount()
	y.command("move", [Vector2(2400, 900)])
	await secs(1.2)
	y.add_status({"type": "slow", "amount": 0.4, "time": 5.0}, null, "t_slow")
	await secs(0.25)
	prev = y.global_position
	await frames(1)
	check(near(speed_now(prev), 330.0, 3.0), "a 40%% slow brings the board to 330 within a quarter second (%.0f)" % speed_now(prev))
	y.statuses.clear()
	y.stats_dirty = true
	# Terrain: she goes around it, never through it.
	await reset(Vector2(640, 384))
	await mount()
	y.command("move", [Vector2(1100, 384)])
	var clean := true
	for i in 240:
		await frames(1)
		if world.map.is_wall(y.global_position):
			clean = false
	check(clean and y.global_position.distance_to(Vector2(1100, 384)) < 12.0, "she steers around a wall and arrives (%.0f away)" % y.global_position.distance_to(Vector2(1100, 384)))
	# A root stops her dead; she is thrown like anyone else.
	await reset(Vector2(800, 900))
	await mount()
	y.command("move", [Vector2(2400, 900)])
	await secs(1.0)
	y.add_status({"type": "root", "time": 1.0}, null, "t_root")
	await frames(2)
	prev = y.global_position
	await frames(3)
	check(y.global_position.distance_to(prev) < 0.5, "a root holds her in place")
	# A dash of her own turns her momentum the way she dashed; being thrown ends it.
	await reset(Vector2(800, 900))
	await mount()
	y.command("move", [Vector2(2400, 900)])
	await secs(1.2)
	y.start_dash(Vector2.RIGHT, 200.0, 1400.0, {}, {})
	for i in 40:
		if y.forced == null:
			break
		await frames(1)
	prev = y.global_position
	await frames(1)
	check(speed_now(prev) > top * 0.9, "she comes out of a dash of her own still at speed (%.0f)" % speed_now(prev))
	y.knockback(Vector2(0, 120), 0.3)
	for i in 40:
		if y.forced == null:
			break
		await frames(1)
	prev = y.global_position
	await frames(1)
	check(speed_now(prev) < top * 0.2, "thrown, she starts over from a standstill (%.0f)" % speed_now(prev))
	# On foot the board's handling is off: she starts and turns like anyone.
	await reset(Vector2(800, 900))
	y.command("move", [Vector2(2400, 900)])
	await frames(3)
	prev = y.global_position
	await frames(1)
	check(near(speed_now(prev), 330.0, 2.0), "on foot she walks at 330 from the first step (%.0f)" % speed_now(prev))


## Attacks and casts never stop the board; on foot they stop her.
func test_shoot() -> void:
	var d := dummy(Vector2(1440, 660))
	await reset(Vector2(700, 900))
	await mount()
	var top: float = y.stats.move_speed
	y.command("attack", [d.net_id])
	y.command("move", [Vector2(2300, 900)])
	check(y.attack_target == d and y.move_goal != null, "a move order while riding keeps her target")
	await secs(1.0)
	var taken := d.total_taken
	var slowest := top
	var prev := y.global_position
	var in_reach := 0
	for i in 96:
		await frames(1)
		slowest = minf(slowest, speed_now(prev))
		prev = y.global_position
		if y.global_position.distance_to(d.global_position) <= y.attack_reach(d):
			in_reach += 1
	var shots := roundi((d.total_taken - taken) / y.stats.attack_damage)
	check(slowest >= top * 0.98, "shooting never slows the board (lowest %.0f)" % slowest)
	check(shots >= int(in_reach / 60.0 * y.stats.attack_speed), "she fires at her full attack speed while gliding past (%d shots in %.1f s in range)" % [shots, in_reach / 60.0])
	await secs(1.2)
	check(y.attack_target == null, "a target left far behind under a move order is let go")
	# Move orders in the middle of a wind-up do not cancel the shot.
	await reset(Vector2(1440, 1000))
	await mount()
	y.command("attack", [d.net_id])
	await frames(3)
	check(y.attack_starting, "a shot winds up")
	y.command("move", [Vector2(1700, 1000)])
	check(y.attack_starting and y.attack_target == d, "a move order leaves the wind-up alone")
	taken = d.total_taken
	await secs(0.6)
	check(d.total_taken > taken and y.global_position.x > 1450.0, "the shot lands while she is already moving")
	# Steering with the keys, the same.
	await reset(Vector2(1000, 1000))
	await mount()
	y.command("attack", [d.net_id])
	y.command("steer", [Vector2.RIGHT])
	taken = d.total_taken
	await secs(2.0)
	check(roundi((d.total_taken - taken) / y.stats.attack_damage) >= 2 and y.global_position.x > 1500.0, "steering with the keys she keeps firing at her target")
	y.command("steer", [Vector2.ZERO])
	# The riding attack clips: the upper body turns to the target, not the board.
	y.face_angle = 0.0
	st.hand = 0
	var got := []
	for deg in [0, 45, 90, 135, 180, -135, -90, -45]:
		got.append(YareliKit.ride_variant(y, st, Vector2.from_angle(deg_to_rad(deg))))
	check(got == [0, 2, 3, 4, 5, 6, 7, 8], "the nine riding attack clips are picked by where the target is relative to the board (%s)" % str(got))
	st.hand = 1
	check(YareliKit.ride_variant(y, st, Vector2.RIGHT) == 1, "straight ahead the pistols take turns")
	# Between two aim clips the board may be shown yawed toward the target, so the drawn pistol stays close to the shot.
	var worst := 0.0
	for deg in range(-180, 180, 5):
		var want := deg_to_rad(float(deg) + 0.5)
		var pick: Array = YareliKit.ride_aim(y, st, Vector2.from_angle(want), 0.0)
		var i := int(pick[0])
		var rel: float = 0.0 if i <= 1 else [45.0, 90.0, 135.0, 180.0, -135.0, -90.0, -45.0][i - 2]
		worst = maxf(worst, absf(rad_to_deg(angle_difference(float(pick[1]) + deg_to_rad(rel), want))))
		if absf(angle_difference(float(pick[1]), 0.0)) > deg_to_rad(YareliKit.AIM_YAW) + 0.01:
			worst = INF
	check(worst <= 12.0, "a riding shot is drawn within 12 degrees of its target in every direction, the board yawed at most 30 (%.1f)" % worst)
	# Casting while riding keeps the board moving; on foot a cast holds her.
	for slot in ["e", "r"]:
		await reset(Vector2(800, 900))
		await mount()
		y.command("move", [Vector2(2400, 900)])
		await secs(1.2)
		check(y.cast(slot, y.global_position + Vector2(300, -200), 0), "%s casts while riding" % slot.to_upper())
		slowest = top
		prev = y.global_position
		var cast_seen := y.casting != null
		for i in 24:
			await frames(1)
			slowest = minf(slowest, speed_now(prev))
			prev = y.global_position
		check(cast_seen and slowest >= top * 0.9, "%s does not slow the board (lowest %.0f)" % [slot.to_upper(), slowest])
		await reset(Vector2(800, 900))
		y.command("move", [Vector2(2400, 900)])
		await secs(0.5)
		check(y.cast(slot, y.global_position + Vector2(300, -200), 0), "%s casts on foot" % slot.to_upper())
		await frames(3)
		prev = y.global_position
		await frames(3)
		check(y.global_position.distance_to(prev) < 0.5, "on foot the %s cast holds her still" % slot.to_upper())
		await secs(2.5)
	# On foot a basic attack stops her as usual.
	await reset(Vector2(1440, 1000))
	y.command("attack", [d.net_id])
	await frames(4)
	prev = y.global_position
	await frames(6)
	check(y.global_position.distance_to(prev) < 0.5 and y.attack_starting, "on foot she stands to shoot")
	clear([d])
	# An attack-move holds her at range like an attack order; she does not ride on to the spot that was clicked.
	await reset(Vector2(700, 1000))
	await mount()
	var far := dummy(Vector2(1900, 1000))
	y.command("amove", [far.global_position, "cursor"])
	await secs(4.0)
	var range_left := y.attack_reach(far) - y.global_position.distance_to(far.global_position)
	check(y.attack_target == far and range_left >= 0.0 and range_left < 80.0 and (st.vel as Vector2).length() < 1.0,
		"an attack-move onto an enemy stops her at range (%.0f inside her reach)" % range_left)
	taken = far.total_taken
	await secs(2.0)
	check(far.total_taken > taken, "and she shoots it from there")
	clear([far])
	# With its target dead she rides on to where she was sent.
	await reset(Vector2(700, 1000))
	await mount()
	var weak := minion("melee", Vector2(1500, 1000))
	weak.hp = 20.0
	y.command("amove", [Vector2(2300, 1000), "cursor"])
	await secs(8.0)
	check((not is_instance_valid(weak) or weak.dead) and y.global_position.distance_to(Vector2(2300, 1000)) < 15.0,
		"an attack-move shoots what is in the way, then goes on to the spot (%.0f away)" % y.global_position.distance_to(Vector2(2300, 1000)))
	clear([weak])
	# A bot's brain walks between attacks and stands for them. On the board she shoots while it repositions her and
	# keeps gliding to its spot while it has her attack. (The brain is kept from deciding anything here.)
	await reset(Vector2(1000, 1000))
	await mount()
	var mark := dummy(Vector2(1400, 700))
	for slot in ["q", "e", "r"]:
		y.cooldowns[slot] = 99.0
	y.bot_difficulty = "brick"
	y.brain = BotBrain.new(y, "brick")
	y.brain.think_t = 1.0e9
	y.brain.atk = mark
	y.brain.stand = Vector2(1700, 1000)
	y.is_bot = true
	y.attack_target = mark        # the brain: attack
	taken = mark.total_taken
	await secs(3.0)
	check(y.global_position.distance_to(Vector2(1700, 1000)) < 45.0 and mark.total_taken - taken >= y.stats.attack_damage * 2.0,
		"a bot told to attack keeps gliding to where its brain wants it, shooting (%.0f from the spot, %.0f damage)" % [y.global_position.distance_to(Vector2(1700, 1000)), mark.total_taken - taken])
	y.brain.stand = Vector2(1100, 1000)
	y.attack_target = null        # the brain: walk
	y.move_goal = Vector2(1100, 1000)
	await frames(2)
	check(y.attack_target == mark, "a bot sent somewhere keeps the target its brain wants dead")
	taken = mark.total_taken
	await secs(2.5)
	check(mark.total_taken > taken and y.global_position.distance_to(Vector2(1100, 1000)) < 15.0,
		"and shoots it on the way (%.0f from the spot)" % y.global_position.distance_to(Vector2(1100, 1000)))
	y.is_bot = false
	y.brain = null
	clear([mark])


func wait_for_bubble(phase: String) -> YareliBubble:
	for i in 60:
		for e in world.entities.values():
			if e is YareliBubble and e.phase == phase:
				return e
		await frames(1)
	return null


func test_snare() -> void:
	var slows := [0.30, 0.325, 0.35, 0.375, 0.40]
	var more := [1.10, 1.12, 1.14, 1.16, 1.18]
	var base := [40.0, 60.0, 80.0, 100.0, 120.0]
	for rank in [1, 5]:
		await reset()
		y.ranks.e = rank
		y.base_stats.ability_power = 100.0
		y.recompute_stats()
		var d := dummy(CENTER + Vector2(520, 0))
		var other := dummy(CENTER + Vector2(520, 150))
		var mana := y.mana
		var cast_at := world.time
		check(y.cast("e", d.global_position, d.net_id), "E casts at an enemy (rank %d)" % rank)
		await secs(0.1)
		check(near(d.total_taken, 0.0), "nothing happens during the cast time")
		if rank == 1:
			var chasing := await wait_for_bubble("home")
			check(chasing != null and chasing.vel.length() <= 90.0, "targeted bubble starts at about 60 units/s")
			await secs(0.2)
			check(is_instance_valid(chasing) and near(chasing.vel.length(), 127.0, 12.0), "targeted bubble is still slow after 0.2 s")
		while world.time < cast_at + 2.0:
			await frames(1)
		check(near(d.total_taken, base[rank - 1] + 35.0, 0.1), "it deals %.0f (+35%% AP) magic damage (got %.1f)" % [base[rank - 1], d.total_taken])
		check(near(other.total_taken, 0.0) and other.find_status(YareliKit.MARK).is_empty(), "only the enemy it was sent to is hit")
		check(near(mana - y.mana, 60.0) and near(y.cooldowns.e, [16.0, 15.0, 14.0, 13.0, 12.0][rank - 1] - 2.0, 0.15), "60 mana, cooldown by rank (%.1f left)" % y.cooldowns.e)
		var slow := {}
		for s in d.statuses:
			if s.type == "slow":
				slow = s
		check(not slow.is_empty() and near(slow.amount, slows[rank - 1], 0.001) and near(slow.time, 3.0, 0.01), "slowed by %.1f%% for 3 s" % (slows[rank - 1] * 100.0))
		var exposed := d.find_status("sea_snare_exposed")
		check(not exposed.is_empty() and near(exposed.time, 3.0, 0.01), "exposed for 3 s")
		var mark := d.find_status(YareliKit.MARK, y)
		check(not mark.is_empty() and near(mark.time, 4.0, 0.01), "marked for 4 s")
		d.recompute_stats()
		var t0 := d.total_taken
		d.take_damage(100.0, null, "true")
		check(near(d.total_taken - t0, 100.0 * more[rank - 1], 0.01), "it takes %d%% more damage from anything (%.1f)" % [roundi((more[rank - 1] - 1.0) * 100.0), d.total_taken - t0])
		var ally := champ(0, CENTER + Vector2(300, 100))
		t0 = d.total_taken
		d.take_damage(100.0, ally, "physical")
		check(near(d.total_taken - t0, 100.0 * more[rank - 1], 0.01), "also from her allies")
		check((YareliKit.view(y).snared as Dictionary).has(d.net_id), "every screen is told who carries the mark")
		clear([d, other, ally])
	y.ranks.e = 1
	await reset(Vector2(900, 900))
	var runner := dummy(Vector2(1550, 900))
	check(y.cast("e", runner.global_position, runner.net_id), "E casts at a retreating target")
	var chase := await wait_for_bubble("home")
	var reached_top := -1.0
	for i in 171:
		if not is_instance_valid(chase):
			break
		if chase.vel.length() >= 899.0:
			reached_top = chase.phase_t
			break
		runner.global_position.x += 5.0
		await frames(1)
	check(near(reached_top, 2.5, 0.05), "the chase first reaches 900 units/s after about 2.5 s (%.2f s)" % reached_top)
	if is_instance_valid(chase):
		chase.pop()
	clear([runner])
	# Both targets are beyond the old detection radius, but within the new one.
	await reset(Vector2(900, 900))
	var near_one := dummy(Vector2(1300, 1250))
	var far_one := dummy(Vector2(1300, 515))
	check(y.cast("e", Vector2(1300, 900), 0), "E casts at the ground")
	await secs(0.3)
	var bubble: YareliBubble = null
	for e in world.entities.values():
		if e is YareliBubble:
			bubble = e
	check(bubble != null and bubble.phase == "launch" and near_one.total_taken == 0.0, "the bubble is on its way and has not picked anyone yet")
	await secs(2.2)
	check(near_one.total_taken > 0.0 and near(far_one.total_taken, 0.0), "at its spot it goes for the nearest enemy in its circle, and only that one")
	clear([near_one, far_one])
	# An enemy can walk into its circle well after the old 1.5 s timeout.
	await reset(Vector2(900, 900))
	check(y.cast("e", Vector2(1900, 900), 0), "E casts into the open")
	await secs(1.45)
	bubble = await wait_for_bubble("hover")
	check(bubble != null and bubble.phase == "hover", "it hovers")
	if bubble != null:
		check(near(bubble.global_position.distance_to(Vector2(900, 900)), 525.0, 45.0), "525 from her at the most (%.0f)" % bubble.global_position.distance_to(Vector2(900, 900)))
		await secs(2.0)
		check(is_instance_valid(bubble) and bubble.phase == "hover", "the bubble is still waiting after two additional seconds")
	if is_instance_valid(bubble):
		var late := dummy(bubble.global_position + Vector2(0, 460))
		await frames(6)
		check(is_instance_valid(bubble) and bubble.phase == "hover", "it does not lock onto an enemy outside the expanded circle")
		late.teleport(bubble.global_position + Vector2(0, 405))
		await wait_for_bubble("home")
		check(is_instance_valid(bubble) and bubble.vel.length() <= 110.0, "a bubble locking from hover also starts slowly")
		await secs(1.6)
		check(late.total_taken > 0.0, "an enemy that walks into its circle while it hovers is caught")
		clear([late])
	await reset(Vector2(900, 900))
	check(y.cast("e", Vector2(1300, 900), 0), "E casts into the open again")
	await secs(0.3)
	bubble = await wait_for_bubble("hover")
	await secs(3.4)
	check(is_instance_valid(bubble) and bubble.phase == "hover" and not bubble.done, "it is still there shortly before its 3.5 s are up")
	await secs(0.2)
	var alive := false
	for e in world.entities.values():
		if e is YareliBubble:
			alive = true
	check(not alive, "and gone after them")
	# An enemy beyond 800 is not a direct target.
	await reset(Vector2(900, 900))
	var out := dummy(Vector2(1900, 900))
	check(y.cast("e", out.global_position, out.net_id), "E casts toward an enemy out of range")
	await secs(3.2)
	check(near(out.total_taken, 0.0), "an enemy beyond 800 is not chased")
	clear([out])


func test_guardian() -> void:
	var foe_kill := func(u: Unit, by) -> void: u.take_damage(9999999.0, by, "true", {"raw": true})
	var ally := champ(0, CENTER + Vector2(-200, 200))
	var enemy := champ(1, CENTER + Vector2(-200, -200))
	await mount()
	var cases := [
		["melee", "minion", y, 0.10], ["siege", "minion", y, 0.12], ["murk_wolf", "monster", ally, 0.10],
		["gromp", "monster", ally, 0.12], ["dragon", "monster", ally, 0.15], ["gromp", "monster", y, 0.12]]
	for c in cases:
		var u: Unit = minion(c[0], CENTER + Vector2(300, 0)) if c[1] == "minion" else monster(c[0], CENTER + Vector2(300, 0))
		st.board_hp = float(st.board_max) * 0.5
		y.remove_status_id(YareliKit.GUARDIAN)
		y.recompute_stats()
		var speed0: float = y.stats.bonus_attack_speed
		var count := int(st.guards)
		snare(u)
		foe_kill.call(u, c[2])
		check(int(st.guards) == count + 1, "%s killed by %s: Guardian triggers once" % [c[0], "her" if c[2] == y else "an ally"])
		check(near(float(st.board_hp) / float(st.board_max), 0.5 + float(c[3]), 0.001), "%s heals Merulina by %d%% of her maximum (%.3f)" % [c[0], roundi(float(c[3]) * 100.0), float(st.board_hp) / float(st.board_max) - 0.5])
		y.recompute_stats()
		check(near(y.stats.bonus_attack_speed - speed0, 0.2, 0.001), "and gives 20% attack speed")
		var buff := y.find_status(YareliKit.GUARDIAN)
		check(not buff.is_empty() and near(buff.time, 5.0, 0.01), "for 5 s")
		clear([u])
	# A second one refreshes, it does not stack.
	var m := minion("melee", CENTER + Vector2(300, 0))
	y.find_status(YareliKit.GUARDIAN).time = 1.0
	snare(m)
	foe_kill.call(m, y)
	y.recompute_stats()
	var stacks := 0
	for s in y.statuses:
		if s.get("id", "") == YareliKit.GUARDIAN:
			stacks += 1
	check(stacks == 1 and near(y.find_status(YareliKit.GUARDIAN).time, 5.0, 0.01), "another one refreshes the 5 s and does not stack")
	clear([m])
	# What does not count.
	var count := int(st.guards)
	m = minion("melee", CENTER + Vector2(300, 0))
	snare(m)
	foe_kill.call(m, ally)
	check(int(st.guards) == count, "a marked lane minion someone else kills does not count")
	m = minion("melee", CENTER + Vector2(300, 0))
	foe_kill.call(m, y)
	check(int(st.guards) == count, "nor a minion she kills that is not marked")
	var wolf := monster("murk_wolf", CENTER + Vector2(300, 0))
	snare(wolf)
	foe_kill.call(wolf, enemy)
	check(int(st.guards) == count, "nor a marked monster the enemy team takes")
	clear([m, wolf])
	# Champions: the kill and the assist both count, 15%.
	for killer in [y, ally]:
		var victim := champ(1, CENTER + Vector2(300, 0))
		st.board_hp = float(st.board_max) * 0.5
		count = int(st.guards)
		snare(victim)
		victim.take_damage(10.0, y, "true")
		foe_kill.call(victim, killer)
		check(int(st.guards) == count + 1 and near(float(st.board_hp) / float(st.board_max), 0.65, 0.001),
			"a champion takedown (%s) triggers once and heals 15%%" % ("her kill" if killer == y else "an assist"))
		clear([victim])
	var bystander := champ(1, CENTER + Vector2(300, 0))
	count = int(st.guards)
	snare(bystander)
	foe_kill.call(bystander, ally)
	check(int(st.guards) == count, "a marked champion she had no part in taking down does not count")
	clear([bystander])
	# Full health: no overheal. On foot: the attack speed, but no Merulina to heal or revive.
	st.board_hp = st.board_max
	m = minion("melee", CENTER + Vector2(300, 0))
	snare(m)
	foe_kill.call(m, y)
	check(near(st.board_hp, st.board_max), "Merulina is not healed past her maximum")
	clear([m])
	st.board_hp = 5.0
	y.take_damage(200.0, null, "true")
	check(not st.mounted, "Merulina destroyed")
	y.remove_status_id(YareliKit.GUARDIAN)
	count = int(st.guards)
	m = minion("melee", CENTER + Vector2(300, 0))
	snare(m)
	foe_kill.call(m, y)
	check(int(st.guards) == count + 1 and not y.find_status(YareliKit.GUARDIAN).is_empty(), "Guardian works on foot")
	check(not st.mounted and near(st.board_hp, 0.0) and y.cooldowns.w > 40.0, "but it neither revives a destroyed Merulina nor shortens her cooldown")
	clear([m, ally, enemy])


func test_riptide() -> void:
	for rank in [1, 3]:
		await reset(Vector2(1000, 900))
		y.ranks.r = rank
		y.base_stats.ability_power = 100.0
		y.recompute_stats()
		var spot := Vector2(1500, 900)
		var inside := dummy(spot + Vector2(220, 0))
		var edge := dummy(spot + Vector2(0, -300))
		var outside := dummy(spot + Vector2(0, 420))
		var mana := y.mana
		check(y.cast("r", spot, 0), "R casts (rank %d)" % rank)
		var vortex: YareliVortex = null
		for e in world.entities.values():
			if e is YareliVortex:
				vortex = e
		check(vortex != null and near(vortex.current_radius(0.0), 300.0) and near(vortex.current_radius(vortex.warn + vortex.pull), 100.0)
			and near(vortex.current_pull(vortex.warn), 140.0) and near(vortex.current_pull(vortex.warn + vortex.pull), 750.0)
			and vortex.current_radius(vortex.warn + 0.5) > 200.0,
			"the vortex contracts from 300 to 100 while its pull grows from 140 to 750, slowly at first")
		await secs(0.7)
		check(near(inside.global_position.distance_to(spot), 220.0, 0.5) and near(inside.total_taken, 0.0), "0.75 s of warning: nothing moves, nothing is hurt")
		check(near(mana - y.mana, 100.0) and near(y.cooldowns.r, [120.0, 100.0, 80.0][rank - 1] - 0.7, 0.2), "100 mana, cooldown by rank")
		await secs(0.3)
		var early := 220.0 - inside.global_position.distance_to(spot)
		check(early > 15.0 and early < 50.0, "the pull starts weak: slower than a champion walks (%.0f in its first quarter second)" % early)
		await secs(0.25)
		var mid := inside.global_position.distance_to(spot)
		check(mid < 180.0 and mid > 40.0 and near(inside.total_taken, 0.0), "enemies inside are dragged toward the middle (%.0f away after half a second)" % mid)
		check(near(outside.global_position.distance_to(spot), 420.0, 0.5), "enemies outside are left alone")
		# Placed where the circle has already passed (late in the pull it is under 150): nobody there is dragged or hit.
		await secs(0.35)
		var late := dummy(spot + Vector2(-200, 0))
		await secs(0.1)
		check(near(late.global_position.distance_to(spot), 200.0, 0.5), "an enemy outside the shrunken circle is free (%.0f)" % late.global_position.distance_to(spot))
		check(near(inside.total_taken, 0.0), "no damage before the pull is over")
		await secs(0.17)
		var want: float = [100.0, 175.0, 250.0][rank - 1] + 70.0
		check(near(inside.total_taken, want, 0.1) and near(edge.total_taken, want, 0.1), "it implodes for %.0f (+70%% AP) magic damage on everyone it pulled in (%.1f)" % [want - 70.0, inside.total_taken])
		check(near(outside.total_taken, 0.0) and near(late.total_taken, 0.0), "only within 100 of its centre")
		check(inside.forced != null and near(float(inside.forced.time), 0.5, 0.02) and not bool(inside.forced.dash), "and knocks them into the air for 0.5 s")
		check(inside.global_position.distance_to(spot) < 60.0 and edge.global_position.distance_to(spot) < 60.0,
			"the strong late pull brought even the rim to the middle (%.0f / %.0f)" % [inside.global_position.distance_to(spot), edge.global_position.distance_to(spot)])
		await secs(1.0)
		var left := false
		for e in world.entities.values():
			if e is YareliVortex:
				left = true
		check(not left, "the vortex is gone afterwards")
		clear([inside, edge, outside, late])
	y.ranks.r = 1


func test_death() -> void:
	await mount()
	y.take_damage(9999999.0, null, "true", {"raw": true})
	check(y.dead and not st.mounted and bool(st.died_mounted), "dying while riding destroys Merulina")
	check(near(y.cooldowns.w, 45.0, 0.1), "with the 45 s cooldown")
	check(YareliKit.sprite_form(y) == "mounted", "her death is shown from the riding form")
	var waited := 0
	while y.dead and waited < 600:
		await frames(1)
		waited += 1
	await frames(3)
	check(not y.dead and not st.mounted and not bool(st.died_mounted) and YareliKit.sprite_form(y) == "", "she respawns on foot")
	check(y.cooldowns.w > 30.0 and y.cooldowns.w < 45.0, "the cooldown ran on while she was dead (%.1f left)" % y.cooldowns.w)
	check(not y.cast("w", y.global_position, 0), "and still holds")
	y.cooldowns.w = 0.0
	y.cd_floor_end.clear()
	await mount()
	check(near(st.board_hp, st.board_max) and st.board_max > 0.0, "after it she summons a fresh Merulina")


## What a client knows: built from one "y_state" event.
func test_view() -> void:
	await mount()
	st.charge = 5.0
	st.last_hit = world.time
	st.serial = int(st.serial) + 1
	var caught := []
	var original: Callable = Kits._fx["y_state"]
	Kits._fx["y_state"] = func(w: World, d: Dictionary) -> void:
		caught.append(d)
		original.call(w, d)
	YareliKit._sync(y, st, true)
	Kits._fx["y_state"] = original
	var sent: Dictionary = caught[-1] if not caught.is_empty() else {}
	check(not sent.is_empty() and bool(sent.get("always", false)), "her state is sent to everyone")
	var twin := champ(0, CENTER + Vector2(0, 300), "yareli")
	twin.puppet = true
	var d := sent.duplicate()
	d.c = twin.net_id
	d.sn = {4242: [world.time + 3.0, world.time + 2.0]}
	YareliKit._apply_state(world, d)
	var v := YareliKit.view(twin)
	check(bool(v.get("mounted", false)) and near(float(v.board_max), float(st.board_max), 0.5) and near(float(v.charge), 5.0, 0.05), "a client sees her riding, Merulina's health and the charge")
	check((v.snared as Dictionary).has(4242), "and who is Sea Snared")
	check(YareliKit.sprite_form(twin) == "mounted" and twin.active_variant("w") == "mounted", "its sprite and W slot follow")
	d.cs = world.time - 2.0
	d.ct = world.time - 2.0
	YareliKit._apply_state(world, d)
	check(near(float(YareliKit.view(twin).charge), 3.0, 0.1), "the charge drains on the client between events")
	twin.puppet = false
	clear([twin])
