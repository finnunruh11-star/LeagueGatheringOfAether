extends Node
## Item test harness. Gives a champion items and runs a scripted scenario against an
## enemy champion, printing every damage/heal/status/proc event. Example:
##   godot --headless --path . -- --auto=practice --map=arena --itemtest=kraken_slayer,trinity_force
##       [--char=gizmo] [--enemy=honk_lord] [--ally=mender] [--level=11] [--enemy_items=thornmail]
##       [--steps=attack:4,cast:q,item:0,hurt:300,wait:2,stats]
## Steps (comma separated, "name:value"):
##   attack:S       A basic-attacks the enemy for S seconds      enemy_attack:S  the enemy attacks A
##   cast:q         A casts q at the enemy (cooldown/mana reset)  enemy_cast:q    the enemy casts q at A
##   cast_now:q     like cast, without waiting afterwards         heal:X          A is healed for X (no source)
##   try:q          A casts q without resetting its cooldown (prints whether it worked)   pos   print A's and B's positions
##   side:D         A jumps D units sideways (perpendicular to the line to the enemy)
##   behind         spawn a training dummy behind the enemy (seen from A)
##   net            print what clients would see of A (its network snapshot applied to a copy)
##   aim:q          show A's aiming indicator for q toward the enemy (aim: hides it) - for screenshots
##   item:N         A uses item slot N on the enemy              item_ally:N / item_self:N
##   hurt:X / hurtm:X / hurtt:X   A takes X physical (attack) / magic (ability) / true damage from the enemy
##   ally           spawn an allied champion at 50% HP next to A   heal_ally:X  A heals the ally for X
##   shield_ally:X  A shields the ally                            ally_attack:S   the ally attacks the enemy
##   minion         spawn an enemy minion next to the enemy        kill_minion     A last-hits a fresh minion
##   cc:stun        A stuns (or slows/roots/silences) the enemy    kill            A kills the enemy
##   self_cc:stun   the enemy stuns (slows/roots/silences) A
##   assist         A damages the enemy, then the enemy dies to something else
##   level:N        A gains N levels       hp:F / ehp:F / mana:F   set A's / enemy's HP or A's mana fraction
##   far:D          put the enemy D units away    move:D   A walks D units right    wait:S    stats
##   buy:id         A buys id with infinite gold  sell:N   A sells slot N  combat_reset   A leaves combat
##   home           teleport A to its fountain     back     teleport A back to the test spot
##   feed:N         A gets credit for N minion kills (kill triggers)   empower:q   A spends an empower point on q
##   sum:N          A uses summoner spell N (0/1) on the enemy (cooldown reset first); sum_self:N, sum_ally:N,
##                  sum_tower:N (A's farthest allied tower), sum_try:N (no cooldown reset)   [--summoners=flash,ignite]
##   steer:DEG      A steers (WASD) toward DEG degrees (0 = right, 90 = down); steer:off stops
##   amove:D        A attack-moves to a point D units past the enemy (closest to that point)
##   cmd:NAME       A runs a champion command without arguments (e.g. cmd:stop)
##   monster:KIND   spawn a jungle monster (e.g. red_brambleback) where B stands; B steps 3000 units away
##   mcast:q / mattack:S   A casts q at / basic-attacks the monster     mhp   print the monster's HP
##   time:S         set the match clock to S seconds     ally_minion   spawn an allied minion 500 units behind A
##   sum_minion:N   A uses summoner N on that allied minion        kill_ally_minion   it dies
##   summons        list A's living summons (kind, HP, distance to A, statuses)
##   counter:ID=V   set A's counter ID to V (e.g. counter:g_stacks=50)   cmdarg:NAME=ARG   A runs a command with ARG (several: "A/B")
##   kit            print A's counters and the HUD's kit state (slot_offers, slot_marks, slot_badges)
##   release:SLOT/DX   A releases a "press_cast" key with the cursor DX units right of the enemy (negative = left)
##   minions:N      spawn N enemy melee minions in a ring 120 units around the enemy   kill_minions   they die (A's credit)
##   cast_ally:q    A casts q at the ally (cooldown/mana reset)   kill_ally   the enemy deals the ally lethal damage
##   ally_hp        print the ally's HP, statuses and whether it is dead
##   aim_at:SLOT/X/Y   A casts SLOT at A + (X, Y) (cooldown/mana reset unless the slot's recast is open)
##   kill_tower     the closest enemy tower dies with A's credit   cs:N   set A's creep score to N
##   eface:DEG      the enemy turns to look toward DEG degrees (0 = right, 180 = left)
##   eshield:X      the enemy shields itself for X (3s)         estat   print the enemy's statuses
##   tp:X/Y / etp:X/Y   teleport A / the enemy to map point (X, Y) (e.g. next to a wall)   wall   print whether A stands in a wall
##   tips           print A's tooltips as the HUD fills them in (short and Shift versions, recasts too)
##   bar_mark       print the HP mark A's kit draws on B's health bar (Sniff's Assassinate kill line)
##   cast_self:r / cast_ally:r   A casts on itself / on the ally ("ally" step first) - "ally" or "champion" targeting
##   cast_beyond:w=D   A casts w at the spot D units past the enemy, seen from A (negative: in front of it)
##   walls          list the temporary walls ("wall" effect) standing right now
##   vcast:q/DEG    A casts a "vector" ability: first point on the enemy, second point toward DEG degrees from it
##   cast_at:e/DX/DY   A casts at the point A + (DX, DY) (cooldown/mana reset)    cursor:DX/DY   A's cursor = A + (DX, DY)
##   ally_at:DX/DY  move the ally (spawned with "ally") to A + (DX, DY)     ahp:F   set the ally's HP fraction
##   walk:DX/DY/S   A walks toward A + (DX, DY) for S seconds, printing its move speed every 0.5 s
##   astat          print A's statuses, recasts, cooldowns and mana     vis:DX/DY   does A's team see A + (DX, DY)

## Steps added for Darkrai (any character can use them):
##   cursor:X/Y     A's cursor (Champion.cursor_pos, "track_cursor") is at A's position + (X, Y); cursor:off clears it
##   ecursor:X/Y    A's cursor at the enemy's position + (X, Y)
##   astat          A's statuses, speed, position, targetable / seen by the enemy team, distance to the enemy
##   eact:S         the enemy walks back and forth for S seconds (to check that sleep stops it)
##   ehit:X         the enemy takes X magic damage from A (an ability hit: it wakes a sleeping enemy)

var world: World
var a: Champion
var b: Champion
var ally: Champion = null
var ally_minion: Unit = null
var mon: Unit = null
var spot := Vector2(900, 750)


func _ready() -> void:
	Game.debug_log = true
	# Never hang: quit after 90 real seconds no matter what.
	get_tree().create_timer(90.0, true, false, true).timeout.connect(func():
		print("[itemtest] TIMEOUT - a step crashed or took too long")
		get_tree().quit(1))
	await get_tree().create_timer(0.3).timeout
	world = Game.world
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	for e in Game.content_errors:
		print("[itemtest] CONTENT ERROR: ", e)
	var lvl := int(Game.cmdline.get("level", "11"))
	a = world.local_champion
	a.teleport(spot)
	b = world.spawn("champion", {"peer": 999, "team": 1, "character": str(Game.cmdline.get("enemy", "honk_lord")),
		"name": "Enemy", "pos": spot + Vector2(150, 0), "gold": 0.0})
	for c in [a, b]:
		for k in lvl - 1:
			c.cheat("level")
		c.max_ranks()
	_give(a, str(Game.cmdline.get("itemtest", "")))
	if Game.cmdline.has("summoners"):
		a.summoners = Array(str(Game.cmdline.summoners).split(",", false)).filter(func(s): return Game.summoners.has(s))
		print("[itemtest] A summoners: ", a.summoners)
	_give(b, str(Game.cmdline.get("enemy_items", "")))
	await get_tree().create_timer(0.3).timeout
	a.hp = a.stats.max_hp
	a.mana = a.stats.max_mana
	b.hp = b.stats.max_hp
	_print_stats("A", a)
	_print_stats("B", b)
	var steps := str(Game.cmdline.get("steps", "attack:4,cast:q,cast:w,cast:e,cast:r,item:0,hurt:300,hurtm:300,wait:1,stats"))
	for step in steps.split(",", false):
		var kv := step.split(":")
		var what := kv[0]
		var arg := kv[1] if kv.size() > 1 else ""
		var v := float(arg) if arg.is_valid_float() else 0.0
		print("[itemtest] --- step %s (t=%.2f) A hp=%d/%d mana=%d shield=%d bond=%d  B hp=%d/%d" % [step, world.time, a.hp, a.stats.max_hp, a.mana, a.shield, a.bond, b.hp, b.stats.max_hp])
		if b.dead:
			b.respawn()
			b.teleport(a.global_position + Vector2(150, 0))
		match what:
			"attack":
				a.attack_target = b
				await _wait(v)
				a.attack_target = null
			"cast", "cast_now":
				a.cooldowns[arg] = 0.0
				a.mana = a.stats.max_mana
				print("[itemtest] cast %s -> %s" % [arg, str(a.cast(arg, b.global_position, b.net_id))])
				await _wait(1.5 if what == "cast" else 0.05)
			"cast_self", "cast_ally":
				var who2: Champion = ally if what == "cast_ally" and ally != null else a
				a.cooldowns[arg] = 0.0
				a.mana = a.stats.max_mana
				print("[itemtest] cast %s on %s -> %s" % [arg, who2.display_name, str(a.cast(arg, who2.global_position, who2.net_id))])
				await _wait(1.5)
			"cast_beyond":
				var kv4 := arg.split("=")
				var at2: Vector2 = b.global_position + (b.global_position - a.global_position).normalized() * (float(kv4[1]) if kv4.size() > 1 else 0.0)
				a.cooldowns[kv4[0]] = 0.0
				a.mana = a.stats.max_mana
				print("[itemtest] cast %s at %s -> %s" % [kv4[0], str(at2.round()), str(a.cast(kv4[0], at2, 0))])
				await _wait(0.1)
			"walls":
				for wid in world.map.temp_walls:
					var tw: Dictionary = world.map.temp_walls[wid]
					print("[itemtest] wall %d center %s axis %s size %s cells %d" % [wid, str(Vector2(tw.center).round()), str(Vector2(tw.axis).snapped(Vector2(0.01, 0.01))),
						str(Vector2(tw.half) * 2.0), tw.cells.size()])
				print("[itemtest] walls: %d" % world.map.temp_walls.size())
			"monster":
				var at := b.global_position
				b.teleport(at + Vector2(0, 3000))
				mon = world.spawn("monster", {"kind": arg, "pos": at, "home": at, "camp": -1, "level": a.level, "leash": 99999.0})
				mon.passive = true   # a target that doesn't fight back (the arena has no jungle to run its camp)
				print("[itemtest] monster %s hp %.0f armor %.1f mr %.1f" % [arg, mon.hp, mon.stats.armor, mon.stats.magic_resist])
				await _wait(0.1)
			"mcast":
				if is_instance_valid(mon) and not mon.dead:
					a.cooldowns[arg] = 0.0
					a.mana = a.stats.max_mana
					print("[itemtest] cast %s at monster -> %s" % [arg, str(a.cast(arg, mon.global_position, mon.net_id))])
					await _wait(1.5)
			"mattack":
				if is_instance_valid(mon) and not mon.dead:
					a.attack_target = mon
					await _wait(v)
					a.attack_target = null
			"mhp":
				if is_instance_valid(mon):
					print("[itemtest] monster hp %.1f/%.0f dead=%s" % [mon.hp, mon.stats.max_hp, str(mon.dead)])
			"try":
				print("[itemtest] try %s (cooldown %.2f) -> %s" % [arg, a.cooldowns.get(arg, 0.0), str(a.cast(arg, b.global_position, b.net_id))])
				await _wait(0.05)
			"pos":
				print("[itemtest] pos A=%s B=%s dist=%.0f" % [str(a.global_position.round()), str(b.global_position.round()), a.global_position.distance_to(b.global_position)])
			"side":
				a.teleport(a.global_position + (b.global_position - a.global_position).normalized().orthogonal() * v)
			"heal":
				print("[itemtest] A is healed for %d -> healed %.1f" % [int(v), a.heal(v, null, true)])
				await _wait(0.1)
			"net":
				# What a client would see: apply A's snapshot to a fresh puppet copy.
				var p := Champion.new()
				p.puppet = true
				p.world = world
				p.setup({"peer": a.peer, "team": a.team, "character": a.char_id, "pos": a.global_position})
				p.apply_net_state(a.net_state())
				print("[itemtest] net: hp %d/%d bond %.0f (host %.0f) level %d cds %s recast %s charges %s (host %s %s)" % [p.hp, p.stats.max_hp,
					p.bond, a.bond, p.level, str(p.cooldowns.values().map(func(x): return snappedf(x, 0.1))),
					str(p.recast_left.values().map(func(x): return snappedf(x, 0.1))), str(p.recast_charges.values()),
					str(a.recast_left.values().map(func(x): return snappedf(x, 0.1))), str(a.recast_charges.values())])
				p.free()
			"behind":
				var d = world.spawn("dummy", {"pos": b.global_position + (b.global_position - a.global_position).normalized() * 120.0, "hp": 100000.0})
				print("[itemtest] dummy %d spawned behind the enemy" % d.net_id)
				await _wait(0.1)
			"aim":
				world.aim_slot = arg
				world.test_aim = b.global_position if arg != "" else null
			"enemy_cast":
				b.cooldowns[arg] = 0.0
				b.mana = b.stats.max_mana
				print("[itemtest] enemy cast %s -> %s" % [arg, str(b.cast(arg, a.global_position, a.net_id))])
				await _wait(1.5)
			"item", "item_ally", "item_self":
				var i := int(v)
				if a.items[i] != null:
					a.items[i].cd = 0.0
				var t: Unit = b
				if what == "item_ally" and ally != null:
					t = ally
				elif what == "item_self":
					t = a
				print("[itemtest] use item %d (%s) on %s -> %s" % [i, a.items[i].id if a.items[i] != null else "-", t.display_name,
					str(a.use_item(i, t.global_position, t.net_id))])
				await _wait(1.0)
			"hurt":
				a.take_damage(v, b, "physical", {"attack": true, "vfx": "slash"})
				await _wait(0.3)
			"hurtm":
				a.take_damage(v, b, "magic", {"ability": "q", "vfx": "ability"})
				await _wait(0.3)
			"hurtt":
				a.take_damage(v, b, "true", {"ability": "q", "vfx": "ability"})
				await _wait(0.3)
			"enemy_attack":
				b.attack_target = a
				await _wait(v)
				b.attack_target = null
			"ally":
				if ally == null:
					ally = world.spawn("champion", {"peer": 998, "team": 0, "character": str(Game.cmdline.get("ally", "mender")),
						"name": "Ally", "pos": a.global_position + Vector2(0, 120), "gold": 0.0})
					for k in a.level - 1:
						ally.cheat("level")
					ally.max_ranks()
					await _wait(0.2)
				ally.hp = ally.stats.max_hp * 0.5
				print("[itemtest] ally %s hp=%d/%d" % [ally.char_id, ally.hp, ally.stats.max_hp])
			"heal_ally":
				if ally != null:
					Effects.run([{"type": "heal", "amount": v}], {"caster": a, "team": a.team, "target": ally, "src_slot": "q", "ability": "test"})
					await _wait(0.3)
			"shield_ally":
				if ally != null:
					Effects.run([{"type": "shield", "amount": v, "duration": 3}], {"caster": a, "team": a.team, "target": ally, "src_slot": "q", "ability": "test"})
					await _wait(0.3)
			"ally_attack":
				if ally != null:
					ally.attack_target = b
					await _wait(v)
					ally.attack_target = null
			"minion":
				world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": b.global_position + Vector2(60, 40), "scale": 1.0})
				await _wait(0.2)
			"kill_minion":
				var m = world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": a.global_position + Vector2(80, -60), "scale": 1.0})
				await _wait(0.1)
				m.take_damage(m.hp - 1.0, null, "true", {"raw": true})
				a.attack_target = m
				await _wait(1.6)
				a.attack_target = null
				print("[itemtest] minion dead=%s gold=%.0f" % [str(not is_instance_valid(m) or m.dead), a.gold])
			"cc":
				var kind := arg if arg != "" else "stun"
				Effects.run([{"type": kind, "duration": 1.0, "amount": 0.4}], {"caster": a, "team": a.team, "target": b, "src_slot": "q", "ability": "test"})
				await _wait(0.2)
			"self_cc":
				var kind2 := arg if arg != "" else "stun"
				Effects.run([{"type": kind2, "duration": 1.5, "amount": 0.4}], {"caster": b, "team": b.team, "target": a, "src_slot": "q", "ability": "test"})
				await _wait(0.2)
			"kill":
				b.take_damage(99999.0, a, "true", {"ability": "q"})
				await _wait(0.5)
			"kill_tower":
				# The closest enemy tower dies with A's credit.
				var tw: Unit = null
				for s in world.structures:
					if s.team != a.team and s is Tower and not s.dead and (tw == null or s.global_position.distance_to(a.global_position) < tw.global_position.distance_to(a.global_position)):
						tw = s
				if tw != null:
					tw.take_damage(999999.0, a, "true", {"raw": true})
				print("[itemtest] tower killed: %s" % (tw.display_name if tw != null else "none"))
				await _wait(0.3)
			"cs":
				a.cs = int(v)
				await _wait(0.2)
				print("[itemtest] cs = %d" % a.cs)
			"assist":
				b.take_damage(50.0, a, "true", {"ability": "q"})
				b.last_champion_hit = null
				b.take_damage(99999.0, null, "true", {})
				await _wait(0.5)
			"level":
				for k in maxi(int(v), 1):
					a.cheat("level")
				await _wait(0.1)
			"hp":
				a.hp = a.stats.max_hp * v
			"ehp":
				b.hp = b.stats.max_hp * v
			"mana":
				a.mana = a.stats.max_mana * v
			"far":
				b.teleport(a.global_position + Vector2(v, 0))
			"sum", "sum_self", "sum_ally", "sum_tower", "sum_try":
				var si := int(v)
				if what != "sum_try":
					a.sum_cd[si] = 0.0
				var st: Unit = b
				if what == "sum_self":
					st = a
				elif what == "sum_ally" and ally != null:
					st = ally
				elif what == "sum_tower":
					for s in world.structures:
						if s.team == a.team and not s.dead and not s.is_nexus and (st == b or s.global_position.distance_to(a.global_position) > st.global_position.distance_to(a.global_position)):
							st = s
				var sab = a.summoner_ability(si)
				print("[itemtest] summoner %d (%s) on %s -> %s  cd=%.1f" % [si, sab.name if sab != null else "-", st.display_name,
					str(a.use_summoner(si, st.global_position, st.net_id)), a.sum_cd[si]])
				await _wait(1.0)
			"steer":
				var dir := Vector2.ZERO if arg == "off" else Vector2.from_angle(deg_to_rad(v))
				a.command("steer", [dir])
				print("[itemtest] steer %s from %s" % [str(dir.snapped(Vector2(0.01, 0.01))), str(a.global_position.round())])
			"amove":
				var to := b.global_position + (b.global_position - a.global_position).normalized() * v
				a.command("amove", [to, "cursor"])
				await _wait(0.1)
				print("[itemtest] amove -> target %s amove %s" % [a.attack_target.display_name if is_instance_valid(a.attack_target) else "none", str(a.amove)])
			"cmd":
				a.command(arg, [])
			"time":
				world.time = v
			"ally_minion":
				ally_minion = world.spawn("minion", {"team": a.team, "lane": 0, "type": "melee", "pos": a.global_position + Vector2(-500, 0), "scale": 1.0})
				await _wait(0.2)
			"sum_minion":
				a.sum_cd[int(v)] = 0.0
				print("[itemtest] summoner %d on the allied minion -> %s" % [int(v), str(a.use_summoner(int(v), ally_minion.global_position, ally_minion.net_id))])
			"kill_ally_minion":
				ally_minion.take_damage(99999.0, b, "true", {"raw": true})
				print("[itemtest] allied minion killed")
			"move":
				a.move_goal = a.global_position + Vector2(v, 0)
				await _wait(absf(v) / maxf(a.stats.move_speed, 1.0) + 0.2)
			"summons":
				var n := 0
				for u in world.units:
					if u is Summon and not u.dead and u.owner_unit == a:
						n += 1
						print("[itemtest] summon %s %s hp %d/%d dist to A %.0f statuses %s" % [u.kind, u.display_name, u.hp, u.stats.max_hp,
							u.global_position.distance_to(a.global_position), str(u.statuses.map(func(x): return x.get("id", x.type)))])
						print("[itemtest]   ad %.1f as %.2f armor %.1f mr %.1f ms %.0f target %s" % [u.stats.attack_damage, u.stats.attack_speed,
							u.stats.armor, u.stats.magic_resist, u.stats.move_speed, u.attack_target.display_name if is_instance_valid(u.attack_target) else "-"])
				print("[itemtest] summons: %d" % n)
			"counter":
				var kv2 := arg.split("=")
				a.counters[kv2[0]] = float(kv2[1]) if kv2.size() > 1 else 0.0
				a.stats_dirty = true
				await _wait(0.15)
				print("[itemtest] counter %s = %s" % [kv2[0], str(a.counters[kv2[0]])])
			"cmdarg":
				var kv3 := arg.split("=")
				# Several arguments are separated by "/" (e.g. "select_variant=e/boomerang").
				a.command(kv3[0], Array(kv3[1].split("/")) if kv3.size() > 1 and kv3[1].contains("/") else [kv3[1] if kv3.size() > 1 else ""])
				await _wait(0.15)
			"bar_mark":
				# The HP mark A's kit draws on B's health bar (e.g. Sniff's Assassinate kill line).
				var bm = a.hooks.get("bar_mark")
				print("[itemtest] bar_mark on B: %s (B hp %.0f/%.0f)" % [str(snappedf(float(bm.call(a, b)), 0.1)) if bm is Callable else "none", b.hp, b.stats.max_hp])
			"release":
				var rl := arg.split("/")
				var rdx := float(rl[1]) if rl.size() > 1 else 0.0
				a.command("slot_release", [rl[0], b.global_position + Vector2(rdx, 0)])
				print("[itemtest] release %s at enemy %+.0f" % [rl[0], rdx])
				await _wait(0.1)
			"minions":
				for k in maxi(int(v), 1):
					var ang := TAU * k / maxf(v, 1.0)
					world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": b.global_position + Vector2.from_angle(ang) * 120.0, "scale": 1.0})
				await _wait(0.2)
			"kill_minions":
				var nk := 0
				for u in world.units.duplicate():
					if u is Minion and u.team != a.team and not u.dead:
						u.take_damage(99999.0, a, "true", {"raw": true})
						nk += 1
				print("[itemtest] killed %d enemy minions" % nk)
				await _wait(0.2)
			"cast_ally":
				if ally != null:
					a.cooldowns[arg] = 0.0
					a.mana = a.stats.max_mana
					print("[itemtest] cast %s at the ally -> %s" % [arg, str(a.cast(arg, ally.global_position, ally.net_id))])
					await _wait(0.1)
			"kill_ally":
				if ally != null:
					ally.take_damage(99999.0, b, "true", {"raw": true})
					print("[itemtest] ally takes lethal damage: dead=%s hp %.0f" % [str(ally.dead), ally.hp])
					await _wait(0.1)
			"ally_hp":
				if ally != null:
					print("[itemtest] ally hp %.1f/%.0f dead=%s statuses %s" % [ally.hp, ally.stats.max_hp, str(ally.dead),
						str(ally.statuses.map(func(x): return "%s%s(%.1fs)" % [x.type, (":" + str(x.id)) if x.has("id") else "", x.time]))])
			"aim_at":
				var al := arg.split("/")
				var ap := a.global_position + Vector2(float(al[1]) if al.size() > 1 else 0.0, float(al[2]) if al.size() > 2 else 0.0)
				if not a.recasts.has(al[0]):   # like cast: cooldown and mana reset (a recast keeps the slot's cooldown)
					a.cooldowns[al[0]] = 0.0
					a.mana = a.stats.max_mana
				print("[itemtest] cast %s at %s -> %s" % [al[0], str(ap.round()), str(a.cast(al[0], ap, 0))])
				await _wait(0.1)
			"kit":
				print("[itemtest] kit counters=%s offers=%s marks=%s badges=%s ranks=%s skill_points=%d" % [str(a.counters), str(a.slot_offers),
					str(a.slot_marks.keys()), str(a.slot_badges), str(a.ranks), a.skill_points])
			"cursor", "ecursor":
				# test_aim stands in for the mouse, so the client's "cursor" updates send the same point.
				if arg == "off":
					a.cursor_pos = Vector2.INF
					world.test_aim = null
				else:
					var cxy := arg.split("/")
					var base_p: Vector2 = a.global_position if what == "cursor" else b.global_position
					a.cursor_pos = base_p + Vector2(float(cxy[0]), float(cxy[1]) if cxy.size() > 1 else 0.0)
					world.test_aim = a.cursor_pos
				print("[itemtest] A's cursor at %s" % str(a.cursor_pos.round()))
			"astat":
				print("[itemtest] A statuses %s pos %s speed %.0f ms %.0f targetable %s seen_by_enemy %s dist %.0f cds %s mana %.1f" % [
					str(a.statuses.map(func(x): return "%s%s(%.1fs)" % [x.type, (":" + str(x.id)) if x.has("id") else "", x.time])),
					str(a.global_position.round()), a.velocity.length(), a.stats.move_speed, str(a.targetable()), str(world.can_see(a, b.team)),
					a.global_position.distance_to(b.global_position), str(a.cooldowns.values().map(func(x): return snappedf(x, 0.1))), a.mana])
			"ehit":
				b.take_damage(v, a, "magic", {"ability": "q", "vfx": "ability"})
				await _wait(0.05)
			"eact":
				var from_p := b.global_position
				var t_end := world.time + v
				var dirn := 1.0
				while world.time < t_end:
					b.move_goal = from_p + Vector2(0, 200.0 * dirn)
					dirn = -dirn
					await _wait(0.5)
				b.move_goal = null
				print("[itemtest] enemy moved %.0f units from where it stood" % b.global_position.distance_to(from_p))
			"eface":
				b.face(b.global_position + Vector2.from_angle(deg_to_rad(v)) * 100.0)
				print("[itemtest] enemy faces %d degrees" % int(v))
			"eshield":
				Effects.run([{"type": "shield", "amount": v, "duration": 3}], {"caster": b, "team": b.team, "target": b, "src_slot": "q", "ability": "test"})
				await _wait(0.05)
				print("[itemtest] enemy shield %.0f" % b.shield)
			"tp", "etp":
				var xy := arg.split("/")
				var who: Champion = a if what == "tp" else b
				who.teleport(Vector2(float(xy[0]), float(xy[1]) if xy.size() > 1 else 0.0))
				await _wait(0.05)
			"wall":
				print("[itemtest] A at %s in a wall: %s" % [str(a.global_position.round()), str(world.map.is_wall(a.global_position))])
			"tips":
				var pctx := {"caster": a, "rank": 1}
				print("[tip] P short: " + Effects.fill_text(a.def.passive.short_description, pctx).replace("\n", " / "))
				print("[tip] P shift: " + Effects.fill_text(a.def.passive.description, pctx).replace("\n", " / "))
				for sl in ["q", "w", "e", "r"]:
					var tab = a.base_ability(sl)
					if tab == null:
						continue
					var tctx := {"caster": a, "rank": maxi(int(a.ranks.get(sl, 0)), 1)}
					for part in [tab, tab.get("recast")]:
						if part is Dictionary:
							print("[tip] %s %s short: %s" % [sl.to_upper(), part.name, Effects.fill_text(part.short_description, tctx).replace("\n", " / ")])
							print("[tip] %s %s shift: %s" % [sl.to_upper(), part.name, Effects.fill_text(part.description, tctx).replace("\n", " / ")])
			"vcast":
				var vp := arg.split("/")
				var vs := vp[0]
				var vang := float(vp[1]) if vp.size() > 1 else 0.0
				a.cooldowns[vs] = 0.0
				a.mana = a.stats.max_mana
				var p2: Vector2 = b.global_position + Vector2.from_angle(deg_to_rad(vang)) * 200.0
				print("[itemtest] vcast %s from %s toward %.0f deg -> %s" % [vs, str(b.global_position.round()), vang, str(a.cast(vs, b.global_position, 0, false, p2))])
				await _wait(1.5)
			"cast_at":
				var cp := arg.split("/")
				var cpos: Vector2 = a.global_position + Vector2(float(cp[1]) if cp.size() > 1 else 0.0, float(cp[2]) if cp.size() > 2 else 0.0)
				a.cooldowns[cp[0]] = 0.0
				a.mana = a.stats.max_mana
				print("[itemtest] cast %s at %s -> %s" % [cp[0], str(cpos.round()), str(a.cast(cp[0], cpos, 0))])
				await _wait(0.05)
			"cursor":
				var up := arg.split("/")
				a.cursor_pos = a.global_position + Vector2(float(up[0]), float(up[1]) if up.size() > 1 else 0.0)
				print("[itemtest] A cursor at %s" % str(a.cursor_pos.round()))
			"ally_at":
				if ally != null:
					var ap := arg.split("/")
					ally.teleport(a.global_position + Vector2(float(ap[0]), float(ap[1]) if ap.size() > 1 else 0.0))
					print("[itemtest] ally at %s" % str(ally.global_position.round()))
			"ahp":
				if ally != null:
					ally.hp = ally.stats.max_hp * v
					print("[itemtest] ally hp=%d/%d" % [ally.hp, ally.stats.max_hp])
			"walk":
				var wp := arg.split("/")
				var goal: Vector2 = a.global_position + Vector2(float(wp[0]), float(wp[1]) if wp.size() > 1 else 0.0)
				var secs := float(wp[2]) if wp.size() > 2 else 1.0
				a.command("move", [goal])
				var tw := 0.0
				while tw < secs - 0.01:
					await _wait(minf(0.5, secs - tw))
					tw += 0.5
					print("[itemtest] walking: A at %s ms %.0f (move_speed_bonus %.3f) speed now %.0f" % [str(a.global_position.round()), a.stats.move_speed,
						a.stats.get("move_speed_bonus", 0.0), a.velocity.length()])
				a.command("stop", [])
			"astat":
				print("[itemtest] A statuses %s busy %s casting %s recast_left %s cooldowns %s mana %.1f" % [str(a.statuses.map(func(x): return "%s%s(%.1fs)" % [x.type, (":" + str(x.id)) if x.has("id") else "", x.time])),
					str(a.has_status("busy")), str(a.casting != null), str(a.recast_left), str(a.cooldowns), a.mana])
			"vis":
				var vv := arg.split("/")
				var vpt: Vector2 = a.global_position + Vector2(float(vv[0]), float(vv[1]) if vv.size() > 1 else 0.0)
				print("[itemtest] A's team sees %s: %s" % [str(vpt.round()), str(world.fog.point_visible(vpt, a.team) if world.fog != null else true)])
			"estat":
				print("[itemtest] enemy statuses %s hp %.0f/%.0f ms %.0f visible_to_A %s" % [str(b.statuses.map(func(x): return "%s%s(%.1fs)" % [x.type, (":" + str(x.id)) if x.has("id") else "", x.time])),
					b.hp, b.stats.max_hp, b.stats.move_speed, str(b.visible_to(a.team))])
			"wait":
				await _wait(v)
			"stats":
				_print_stats("A", a)
				_print_stats("B", b)
				if ally != null:
					_print_stats("Ally", ally)
			"buy":
				a.gold = 99999.0
				print("[itemtest] buy %s -> '%s'" % [arg, a.buy(arg)])
			"sell":
				print("[itemtest] sell %d -> '%s'" % [int(v), a.sell(int(v))])
			"combat_reset":
				a.combat_t = -100.0
				a.hurt_t = -100.0
			"home":
				a.teleport(world.map.spawn_point(a.team))
				await _wait(0.3)
			"back":
				a.teleport(spot)
				b.teleport(spot + Vector2(150, 0))
			"feed":
				var fm = world.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": a.global_position + Vector2(0, 300), "scale": 1.0})
				for k in maxi(int(v), 1):
					a.on_kill(fm)
				world.despawn(fm)
				await _wait(0.1)
				print("[itemtest] fed %d kills: counters=%s empower_points=%d" % [int(v), str(a.counters), a.empower_points])
			"empower":
				a.command("empower", [arg])
				await _wait(0.1)
				print("[itemtest] empower %s: points left %d counters=%s empowered=%s" % [arg, a.empower_points, str(a.counters), str(a.empowered)])
			_:
				print("[itemtest] UNKNOWN STEP ", what)
	print("[itemtest] done")
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(maxf(t, 0.05)).timeout


func _give(c: Champion, list: String) -> void:
	var slot := 0
	for id in list.split(",", false):
		if not Game.items.has(id):
			print("[itemtest] UNKNOWN ITEM ", id)
			continue
		c.items[slot] = c.new_instance(id)
		if Game.items[id].stack > 1:
			c.items[slot].n = Game.items[id].stack
		slot += 1
	c._items_changed()
	c.recompute_stats()


func _print_stats(label: String, c: Champion) -> void:
	var s: Dictionary = c.stats
	var ids := []
	for i in Champion.ITEM_SLOTS:
		if c.items[i] != null:
			var view := c.item_view(i)
			ids.append("%s(n=%s cd=%.1f)" % [c.items[i].id, str(view[0]), view[1]])
	print("[itemtest] %s %s lvl %d gold %d items=%s" % [label, c.char_id, c.level, c.gold, str(ids)])
	print("[itemtest]   hp %d/%d mana %d/%d ad %.1f ap %.1f as %.2f armor %.1f mr %.1f ms %.0f crit %.2f critdmg %.2f ah %.0f leth %.0f arpen %.2f mpen %.0f/%.2f ls %.2f omni %.2f hsp %.2f ten %.2f range %.0f" % [
		c.hp, s.max_hp, c.mana, s.max_mana, s.attack_damage, s.ability_power, s.attack_speed, s.armor, s.magic_resist, s.move_speed,
		s.crit_chance, s.crit_damage, s.ability_haste, s.lethality, s.armor_pen, s.magic_pen, s.magic_pen_percent, s.lifesteal, s.omnivamp,
		s.heal_power, s.tenacity, s.attack_range])
	var sts := []
	for st in c.statuses:
		sts.append("%s%s(%.1fs%s%s)" % [st.type, (":" + st.id) if st.has("id") else "", st.time, (" x%d" % st.stacks) if st.has("stacks") else "",
			(" amt=%.0f" % st.amount) if st.has("amount") and st.amount is float else ""])
	print("[itemtest]   statuses=%s counters=%s shield=%.0f bond=%.0f energy=%.0f cds=%s" % [str(sts), str(c.counters), c.shield, c.bond, c.energy,
		str(c.cooldowns.values().map(func(x): return snappedf(x, 0.1)))])
