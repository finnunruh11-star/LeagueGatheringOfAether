extends Node

var failed := false
var world: World
var ch: Champion
var target: Dummy
var enemy: Champion
var center := Vector2(1440, 900)


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[shadowsniper_rework] " + message)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func ready_cast() -> void:
	ShadowKit._cancel_strike(ch)
	ch.attack_target = null
	ch.cancel_attack_windup(true)
	ch.recovery_lock = 0.0
	ch.mana = ch.stats.max_mana
	for slot in ch.cooldowns:
		ch.cooldowns[slot] = 0.0


func reset_target(offset := Vector2(100, 0)) -> void:
	target.statuses.clear()
	target.teleport(ch.global_position + offset)
	target.home = target.global_position
	target.total_taken = 0.0
	target.hp = target.stats.max_hp
	ch.stats.crit_chance = 0.0


func strike() -> Dictionary:
	return ShadowKit._state(ch).get("strike", {})


func phase(name: String) -> void:
	for i in 180:
		if strike().get("phase", "") == name:
			return
		await frames(1)
	check(false, "committed strike reaches " + name)


func begin_strike(victim: Unit = null) -> void:
	await frames(2)
	ch.attack_cd = 0.0
	ch.attack_target = victim if victim != null else target
	await phase("draw")
	ch.attack_target = null


func impact() -> void:
	for i in 180:
		if strike().get("hit", false):
			return
		await frames(1)
	check(false, "committed strike reaches its tear-out impact")


func finish_strike() -> void:
	for i in 180:
		if strike().is_empty():
			return
		await frames(1)
	check(false, "committed strike completes its recovery")


func _ready() -> void:
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "shadowsniper"}
	add_child(load("res://scenes/main.tscn").instantiate())
	world = await TestMatch.ready(self)
	if world == null: return
	ch = world.local_champion
	ch.rune_state = null
	ch.max_ranks()
	ch.recompute_stats()
	ch.teleport(center)
	target = world.spawn("dummy", {"pos": center + Vector2(100, 0), "hp": 1000000.0})
	enemy = world.spawn("champion", {"peer": 9101, "team": 1, "character": "honk_lord", "name": "Hunt target", "pos": center + Vector2(400, 0)})
	enemy.set_physics_process(false)
	enemy.base_stats.max_hp = 1000000.0
	enemy.recompute_stats()
	enemy.hp = enemy.stats.max_hp
	await test_q_and_r()
	await test_committed_strikes()
	await test_w()
	await test_e()
	await test_passive()
	check(Game.content_errors.is_empty(), "all content and expressions load")
	print("[shadowsniper_rework] ", "FAIL" if failed else "PASS")
	get_tree().quit(int(failed))


func test_q_and_r() -> void:
	ch.counters.ssk_takedowns = 2.0
	ready_cast()
	reset_target(Vector2(200, 0))
	check(ch.cast("q", target.global_position, target.net_id), "Q casts at two takedowns")
	await frames(12)
	check(not ch.find_status("ssk_q_attack").is_empty(), "Q stores the upgraded attack after the dash")
	check(ch.forced == null and ch.recovery_lock > 0.0, "Q's slower dash ends in recovery")
	await frames(14)
	var q := ch.find_status("ssk_q_attack")
	var time_before := float(q.time)
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	check(ch.statuses.filter(func(s): return s.get("id") == "ssk_q_attack").size() == 1 \
		and float(ch.find_status("ssk_q_attack").time) > time_before, "another Q refreshes one charge, not a stack")
	ch.recompute_stats()
	check(is_equal_approx(ch.stats.attack_range, 137.5), "Q adds exactly 25 attack range")

	reset_target()
	ch.attack_def.on_hit = [{"type": "damage", "amount": 30, "damage_type": "true", "onhit": true}]
	ch.base_stats.crit_chance = 1.0
	ch.recompute_stats()
	var ad := float(ch.stats.attack_damage)
	var crit := float(ch.stats.crit_damage)
	await begin_strike()
	check(target.total_taken == 0.0, "Q draws the back sword before flying")
	await phase("flight")
	check(is_equal_approx(ch.attack_cd, maxf(0.0, 1.0 / ch.stats.attack_speed - float(strike().startup))), "draw time counts toward the ordinary attack cooldown")
	await phase("tear")
	check(target.total_taken == 0.0, "Q embeds the sword before dealing damage")
	await impact()
	check(is_equal_approx(target.total_taken, ad * crit * 1.5 + 45.0), "Q adds 50% to the crit attack and on-hit damage")
	check(ch.find_status("ssk_q_attack").is_empty(), "Q charge is consumed by its flight")
	await finish_strike()
	ch.attack_def.on_hit = []
	ch.base_stats.crit_chance = 0.0
	ch.recompute_stats()

	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	ready_cast()
	check(ch.cast("r", ch.global_position, 0), "R begins its fade")
	check(ch.find_status("ssk_r_stealth").is_empty(), "R is not instantly invisible")
	await frames(30)
	check(not ch.find_status("ssk_r_stealth").is_empty(), "R grants stealth after its delay")
	ch.recompute_stats()
	check(is_equal_approx(ch.stats.attack_range, 400.0), "R range overrides rather than stacks with Q")
	reset_target()
	var base_as: float = ch.base_stats.attack_speed
	ch.base_stats.attack_speed = 5.0
	ch.recompute_stats()
	ad = ch.stats.attack_damage
	var q_left := float(ch.find_status("ssk_q_attack").time)
	await begin_strike()
	await frames(12)
	check(strike().get("phase") == "draw" and target.total_taken == 0.0, "R draws for 0.5s even at high attack speed")
	check(not ch.find_status("ssk_r_stealth").is_empty(), "R attack stays invisible during startup")
	await phase("flight")
	check(ch.find_status("ssk_r_stealth").is_empty(), "R attack reveals only when flight starts")
	await phase("tear")
	await frames(6)
	check(target.total_taken == 0.0, "R damage waits for the tear-out, not arrival")
	await impact()
	check(is_equal_approx(target.total_taken, ad * 1.5), "R attack is 150% AD, not multiplied again by Q")
	check(ch.find_status("ssk_r_attack").is_empty() and not ch.find_status("ssk_q_attack").is_empty(), "R consumes only its own attack")
	await phase("recover")
	check(ch.recovery_lock > 0.0 and ch.anim_clip == "strike_sheath", "R has animated resheathing recovery")
	check(float(ch.find_status("ssk_q_attack").time) < q_left, "Q's timer keeps ticking while R is held/used")
	await finish_strike()
	ch.recompute_stats()
	reset_target()
	ad = ch.stats.attack_damage
	await begin_strike()
	await impact()
	check(is_equal_approx(target.total_taken, ad * 1.5) and ch.find_status("ssk_q_attack").is_empty(), "stored Q is next after R")
	await finish_strike()
	ch.base_stats.attack_speed = base_as
	ch.recompute_stats()
	ch.teleport(center)
	enemy.teleport(center + Vector2(2000, 0))
	ready_cast()
	var before := ch.global_position
	check(ch.cast("r", center + Vector2(1000, 0), 0), "R recast begins")
	await frames(15)
	check(ch.global_position == before, "R recast waits for its startup")
	await frames(27)
	check(is_equal_approx(ch.global_position.distance_to(before), 360.0), "R recast dashes 360 units")
	check(ch.recovery_lock > 0.0, "R recast has recovery even on a miss")
	await frames(24)
	for slot in ch.recasts.keys():
		ch._close_recast(slot)
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	await frames(306)
	check(ch.find_status("ssk_q_attack").is_empty(), "Q expires after five seconds")


func test_committed_strikes() -> void:
	ready_cast()
	ch.teleport(center)
	reset_target()
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	ch.add_status({"type": "stun", "id": "test_cc", "time": 3.0}, enemy)
	ch.attack_target = target
	await frames(3)
	check(strike().is_empty() and target.total_taken == 0.0, "cannot initiate an empowered attack while stunned")
	ch.attack_target = null
	ch.remove_status_id("test_cc")
	target.add_status({"type": "untargetable", "id": "test_untargetable", "time": 3.0}, target)
	await frames(2)
	ch.attack_target = target
	await frames(3)
	check(strike().is_empty(), "cannot initiate against an already untargetable target")
	reset_target()
	await begin_strike()
	ch.add_status({"type": "stun", "id": "test_cc", "time": 3.0}, enemy)
	ch.command("stop", [])
	ch.command("move", [center - Vector2(200, 0)])
	ch.move_dir = Vector2.RIGHT
	ch.hold_attack = true
	ch.command("steer", [Vector2.ZERO])
	ch.command("hold_attack", [false])
	check(ch.move_dir == Vector2.ZERO and not ch.hold_attack, "Action-control releases are not swallowed during a strike")
	target.add_status({"type": "stealth", "time": 3.0}, target)
	target.teleport(center + Vector2(800, 0))
	target.home = target.global_position
	await phase("flight")
	await frames(4)
	check(ch.anim_clip == "strike_flight" and str(ch._sprite_state()[0]).begins_with("act"), "stun does not replace the committed flight animation")
	await impact()
	check(target.total_taken > 0.0 and ch.global_position.distance_to(target.global_position) < 60.0, "committed attack follows movement and stealth despite stun, Stop and move")
	await finish_strike()
	check(ch.has_status("stun") and not ch.can_attack(), "ordinary stun remains in force after the committed action")
	ch.remove_status_id("test_cc")

	ch.teleport(center)
	reset_target()
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	ch.counters.strike_onhit_probe = 0.0
	ch.attack_def.on_hit = [{"type": "counter", "id": "strike_onhit_probe", "add": 1}]
	await begin_strike()
	await phase("flight")
	target.add_status({"type": "untargetable", "time": 3.0}, target)
	target.teleport(center + Vector2(500, 0))
	target.home = target.global_position
	await impact()
	check(target.total_taken == 0.0 and ch.counters.strike_onhit_probe == 0.0 \
		and ch.global_position.distance_to(target.global_position) < 60.0, "follows untargetability without damage or on-hits")
	await finish_strike()
	ch.attack_def.on_hit = []

	ch.teleport(center)
	reset_target()
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	await begin_strike()
	await phase("flight")
	target.global_position = ch.global_position + Vector2(2100, 0)
	target.home = target.global_position
	await frames(2)
	check(strike().is_empty() and target.total_taken == 0.0, "target over 2000 units away cancels the committed attack")

	for interruption in ["suppression", "knockup", "knockback"]:
		ready_cast()
		ch.teleport(center)
		reset_target()
		Effects.run([{"type": "ssk_charge"}], {"caster": ch})
		await begin_strike()
		await phase("flight")
		if interruption == "suppression":
			ch.add_status({"type": "stun", "id": "test_cc", "time": 0.3, "suppress": true}, enemy)
		else:
			ch.knockback(Vector2.ZERO if interruption == "knockup" else Vector2(100, 0), 0.3)
		await frames(2)
		check(strike().is_empty() and target.total_taken == 0.0, interruption + " cancels the committed attack")
		await frames(20)

	ready_cast()
	ch.teleport(center)
	var victim: Champion = world.spawn("champion", {"peer": 9102, "team": 1, "character": "honk_lord", "pos": center + Vector2(100, 0)})
	victim.set_physics_process(false)
	victim.hp = 1.0
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	await begin_strike(victim)
	await impact()
	check(victim.dead and not strike().is_empty(), "a killing tear-out retains its follow-through")
	await phase("recover")
	await frames(10)
	check(not strike().is_empty() and ch.recovery_lock > 0.0, "a kill does not skip resheathing endlag")
	await finish_strike()


func test_w() -> void:
	ch.teleport(center)
	enemy.teleport(center + Vector2(400, 0))
	ch.counters.ssk_takedowns = 0.0
	ready_cast()
	reset_target(Vector2(400, 0))
	target.add_status({"type": "shield", "time": 5.0, "amount": 500.0, "dtype": "all"}, ch, "test")
	var ad: float = ch.stats.attack_damage - ch.base_stats.attack_damage
	ch.base_stats.ability_power = 100.0
	ch.recompute_stats()
	check(ch.cast("w", target.global_position, 0), "base W casts")
	await frames(16)
	check(ch.global_position.distance_to(center) > 30.0 and target.total_taken == 0.0, "W backflip starts before its sweep")
	await frames(9)
	check(target.has_status("grievous") and target.has_status("slow") and not target.has_status("silence"), "base W applies debuffs without the upgrade")
	check(not target.has_status("shield"), "base W breaks shields")
	check(is_equal_approx(target.total_taken, 210.0 + 0.7 * ad + 60.0), "W initial hit has 60% AP scaling")
	await frames(12)
	check(ch.forced == null and ch.recovery_lock > 0.0, "W lands into recovery after the earlier dash")
	await frames(23)
	reset_target()
	check(ch.cast("w", target.global_position, 0), "base W recasts")
	await frames(45)
	check(target.has_status("stun"), "base W recast still stuns")
	check(is_equal_approx(target.total_taken, 240.0 + 0.8 * ad + 100.0), "W recast has 100% AP scaling")
	await frames(30)
	ch.teleport(center)
	ch.counters.ssk_takedowns = 4.0
	ready_cast()
	reset_target(Vector2(900, 0))
	check(ch.cast("w", target.global_position, 0), "upgraded W reaches 900 units without approaching")
	await frames(23)
	check(target.has_status("silence"), "upgraded sweep silences")
	var slow := target.find_status("ssk_w_decay", ch)
	check(not slow.is_empty() and float(slow.amount) > 0.8, "upgraded W starts near a 90% slow")
	await frames(30)
	slow = target.find_status("ssk_w_decay", ch)
	check(not slow.is_empty() and float(slow.amount) > 0.45 and float(slow.amount) < 0.65, "slow decays toward 25%, not zero")
	await frames(37)
	check(target.find_status("ssk_w_decay", ch).is_empty() and not target.find_status("ssk_w_slow", ch).is_empty(), "25% slow remains after the first second")
	await frames(125)


func test_e() -> void:
	ch.teleport(center)
	ch.counters.ssk_takedowns = 0.0
	enemy.teleport(center + Vector2(900, 0))
	enemy.hp = enemy.stats.max_hp * 0.5
	await frames(8)
	check(ShadowFx.feedback(world, ch.net_id).get("eligible", []).has(enemy.display_name), "E identifies eligible enemies before casting")
	var start_hunt := func() -> void:
		ready_cast()
		ch.enter_combat()
		check(ch.cast("e", ch.global_position, 0), "E casts in combat")
	start_hunt.call()
	check(ShadowFx.feedback(world, ch.net_id).get("warn", []).has(enemy.net_id), "eligible enemy is warned immediately")
	await frames(2)
	check(ch.has_status("stealth") and not ch.can_attack() and ch.can_move(), "E is invisible/disarmed but movable")
	check(ch.find_status("ssk_e_channel").mult.move_speed == 0.7, "E moves at 70% speed")
	ch.command("cast", ["e", center, 0])
	check(ch.find_status("ssk_e_stealth").is_empty() and ch.cooldowns.e > 0.0, "recasting E cancels and retains cooldown")
	await frames(125)
	check(enemy.find_status("ssk_hunt", ch).is_empty(), "cancelled E never completes later")
	start_hunt.call()
	await frames(10)
	ch.command("attack", [enemy.net_id])
	check(ch.find_status("ssk_e_channel").is_empty(), "attacking cancels E")
	ch.attack_target = null
	start_hunt.call()
	ch.add_status({"type": "silence", "time": 0.2}, enemy)
	await frames(2)
	check(ch.find_status("ssk_e_channel").is_empty(), "silence cancels E and stealth")
	await frames(15)
	start_hunt.call()
	ch.move_goal = center + Vector2(100, 0)
	await frames(60)
	check(not ch.find_status("ssk_e_channel").is_empty() and enemy.find_status("ssk_hunt", ch).is_empty(), "E has not completed after one second")
	check(ch.global_position.distance_to(center) >= 90.0, "E allows actual movement while channeling")
	await frames(65)
	check(not enemy.find_status("ssk_hunt", ch).is_empty() and ch.find_status("ssk_e_stealth").is_empty(), "E marks warned targets only after two seconds")
	ch.move_goal = null
	enemy.remove_status_id("ssk_hunt", ch)
	enemy.hp = enemy.stats.max_hp
	start_hunt.call()
	enemy.hp = enemy.stats.max_hp * 0.5
	await frames(125)
	check(enemy.find_status("ssk_hunt", ch).is_empty(), "enemies becoming eligible mid-channel cannot be marked without the initial warning")
	ch.counters.ssk_takedowns = 6.0
	enemy.remove_status_id("ssk_hunt", ch)
	await frames(8)
	check(not enemy.find_status("ssk_hunt", ch).is_empty(), "automatic hunts unlock at six takedowns")
	ch.counters.ssk_takedowns = 8.0
	ch.cooldowns.r = 10.0
	ShadowKit.on_kill(ch, enemy)
	check(ch.cooldowns.r == 0.0, "R kill reset unlocks at eight takedowns")


func test_passive() -> void:
	ready_cast()
	ch.counters.ssk_takedowns = 0.0
	var dot: Dictionary = ch.def.passive.triggers[1].effects[0]
	var monster: Monster = world.spawn("monster", {"kind": "gromp", "pos": center + Vector2(1000, 0)})
	monster.set_physics_process(false)
	ch.level = 1
	ch.recompute_stats()
	ch.stats.ability_power = 100.0
	var context := {"caster": ch, "team": ch.team, "target": monster, "rank": 1}
	var full: float = 10.0 + 0.25 * ch.stats.attack_damage + 60.0
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full * 0.5), "level-one bleed includes 60% AP and halves monster damage")
	monster.hp = monster.stats.max_hp * 0.1
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full * 1.5), "bleed reaches 3x at 10% health")
	ch.level = 18
	ch.recompute_stats()
	monster.hp = monster.stats.max_hp
	full = 30.0 + 0.25 * ch.stats.attack_damage + 0.6 * ch.stats.ability_power
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full), "monster damage penalty is gone at level 18")
	ch.counters.ssk_takedowns = 10.0
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full * 2.0) \
		and Effects.damage_type(dot.damage_type, context) == "true", "ten takedowns doubles bleed as true damage")
	ch.counters.ssk_takedowns = 0.0
	ch.level = 21
	monster.hp = 200.0
	monster.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	monster.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(monster.dead, "flat execute threshold reaches 250 at level 21")
	var epic: Monster = world.spawn("monster", {"kind": "baron", "pos": center + Vector2(1500, 0)})
	epic.set_physics_process(false)
	epic.hp = 20.0
	epic.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	epic.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(not epic.dead, "epic monsters cannot be executed")
	var large: Monster = world.spawn("monster", {"kind": "gromp", "bonus_hp": 10000, "pos": center + Vector2(1800, 0)})
	large.set_physics_process(false)
	large.hp = 300.0
	large.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	large.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(large.dead, "5% max HP wins when higher than the flat execute threshold")
	enemy.hp = 10.0
	enemy.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	enemy.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(not enemy.dead, "champions cannot be executed")
