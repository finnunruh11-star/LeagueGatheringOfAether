class_name PrismaticItems
extends RefCounted

# Names/stats are adapted from Arena; descriptions and artwork are original.
const CATALOG := {
	"cloak_of_starry_night": ["Cloak of Starry Night", "cloak", {"magic_resist": 100, "max_hp": 400}, 0, "Gain 20% total MR. Non-attack, non-true damage is reduced by 5% per 200 MR, up to 30%."],
	"cruelty": ["Cruelty", "hammer", {"ability_power": 80, "armor": 40, "magic_resist": 40}, 0, "Immobilizing a champion calls a comet after 1s: 50-150 + 30% AP + 3% maximum HP magic damage in a 200 radius. 6s per-target cooldown."],
	"darksteel_talons": ["Darksteel Talons", "claw", {"armor": 70, "bonus_attack_speed": 0.5, "move_speed_bonus": 0.05}, 0, "Attacks deal 15-30 + 20% bonus armor true damage on-hit; ranged champions deal half."],
	"detonation_orb": ["Detonation Orb", "orb", {"ability_power": 90, "ability_haste": 20, "max_mana": 400, "magic_pen": 12}, 0, "Ability hits mark champions for 3s, storing 15% of damage dealt (20% against immobilized targets). Ability hits refresh the fuse. Detonates as true damage, immediately if lethal."],
	"diamond_tipped_spear": ["Diamond-Tipped Spear", "spear", {"bonus_attack_speed": 0.4, "attack_range": 75}, 70, "Adaptive: 42 AD or 70 AP. Damage scales with distance: up to 20% for attacks or 30% for abilities, reaching maximum at 1200 units."],
	"eleisas_miracle": ["Eleisa's Miracle", "gem", {"armor": 55, "magic_resist": 55, "ability_haste": 25}, 0, "Gain 2% heal/shield power per 100 missing HP, capped at 40%."],
	"empyrean_promise": ["Empyrean Promise", "wing", {"ability_power": 80, "ability_haste": 25, "mana_regen_percent": 1.25, "heal_power": 0.18}, 0, "Vigilance: after 0.5s, dash to an allied champion within 1500. Both gain a 60-180 + 50% AP + 5% bonus HP shield for 5s. 35s cooldown."],
	"flesheater": ["Flesheater", "axe", {"max_hp": 450, "ability_haste": 20}, 75, "Adaptive: 45 AD or 75 AP. Damage shreds 2 armor/MR for 5s, up to 10 stacks, once per target per second. Your champion takedowns heal you and the nearest ally within 1200 for 12% of the victim's maximum HP."],
	"force_of_entropy": ["Force of Entropy", "hammer", {"max_hp": 750, "ability_haste": 25, "crit_chance": 0.25}, 0, "Immobilizing effects can crit at your crit chance: add 0.2s and 25% duration after ordinary tenacity."],
	"fulmination": ["Fulmination", "bolt", {"attack_damage": 55, "bonus_attack_speed": 0.4, "move_speed_bonus": 0.07}, 0, "Energized attacks deal 8% current HP magic damage (200 cap against non-champions). Switching targets preserves your energy."],
	"hamstringer": ["Hamstringer", "bow", {"attack_damage": 50, "bonus_attack_speed": 0.4, "crit_chance": 0.25}, 0, "Attack crits cause a 2s bleed dealing 20-60 + 15% of the attack's raw damage and slow by 7%."],
	"hemomancers_helm": ["Hemomancer's Helm", "mask", {"attack_damage": 60, "ability_haste": 25, "omnivamp": 0.12}, 0, "At 30% combined life steal and omnivamp, gain 350 HP and heal for 8% of all damage enemy champions within 525 take."],
	"hexbolt_companion": ["Hexbolt Companion", "gear", {"bonus_attack_speed": 0.7, "max_hp": 500, "move_speed_bonus": 0.04}, 0, "Every 10s in range, fire a bolt at an enemy within 650 for 40-80 physical damage and your on-hit effects. Energized attacks also fire a bolt. Lightning Rod hastens automatic bolts."],
	"kinkou_jitte": ["Kinkou Jitte", "dagger", {"max_hp": 400, "ability_haste": 20}, 75, "Adaptive: 45 AD or 75 AP. Weakpoints expose after 4s and last 11.25s. Hit the highlighted side for 2% + 2% per 100 AD + 1.5% per 100 AP maximum HP true damage and 40% move speed for 1.5s."],
	"lightning_rod": ["Lightning Rod", "bolt", {"max_hp": 450, "armor": 35, "magic_resist": 35, "move_speed_bonus": 0.05}, 0, "A storm strikes your marked location after 1.5s: 75-125 + 25% bonus AD + 35% AP + 6% target maximum HP magic damage, 30% slow for 2s. Inside the strike, gain a 10% HP + 50% AP shield for 2s. 16s cooldown, haste-scaled, minimum 6s. Automatic bolts gain haste scaling and -1s cooldown."],
	"mirage_blade": ["Mirage Blade", "dagger", {"bonus_attack_speed": 0.6, "move_speed_bonus": 0.05}, 75, "Adaptive: 45 AD or 75 AP. On-hit reduces remaining dash/blink ability cooldowns by 15% (4% for ultimates), including 15% of Flash."],
	"moonflair_spellblade": ["Moonflair Spellblade", "sword", {"ability_power": 85, "max_hp": 400, "tenacity": 0.25}, 0, "Ability casts reset your attack and give the next two attacks +75% attack speed. Each attack launch removes 0.4s from ability cooldowns."],
	"puppeteer": ["Puppeteer", "chain", {"ability_haste": 30, "bonus_attack_speed": 0.35, "mana_regen_percent": 1.5, "heal_power": 0.15}, 0, "Four champion attack hits within 15s force the victim to attack their nearest teammate for 2s with +50% attack speed/+40% movement. If alone, they flee instead. 25s cooldown; ability heals/shields reduce it by 3s, at most twice per second."],
	"pyromancers_cloak": ["Pyromancer's Cloak", "flame", {"max_hp": 400, "ability_haste": 15}, 75, "Adaptive: 45 AD or 75 AP. Attack/ability hits burn for 60-150 magic damage over 3s (5s cooldown). Champion hits create a 175-radius blaze at your position for 5s: inside, gain 20% movement speed and heal 30-80 per second; enemies take 50 magic damage per second. Other burning items add 20 radius, 15 healing and 20 damage each."],
	"reality_fracture": ["Reality Fracture", "egg", {"ability_power": 80, "bonus_attack_speed": 0.4, "max_hp": 400}, 0, "Attack launches or ability hits summon five untargetable Voidmites for 3s, attacking your target for 5 + 3% AD + 6% AP magic damage each. 12s cooldown. Death summons four."],
	"reverberation": ["Reverberation", "gem", {"armor": 40, "magic_resist": 40, "bonus_attack_speed": 0.45}, 0, "Gain 4 HP per 1% bonus attack speed, capped at 600 HP. On-hit: 10 + 1.5% bonus HP magic damage. Immobilizing a target applies your on-hit effects three times."],
	"sanguine_gift": ["Sanguine Gift", "drop", {"ability_power": 85, "ability_haste": 25, "heal_power": 0.15}, 0, "Store 12% of champion damage dealt. At 333 stored, consume it to heal yourself and the nearest ally within 1200. Stored healing resets on death."],
	"shield_of_molten_stone": ["Shield of Molten Stone", "shield", {"armor": 100, "max_hp": 400}, 0, "Gain 20% total armor. Chance to block incoming attacks: 5% per 200 armor, capped at 30%."],
	"sword_of_the_divine": ["Sword of the Divine", "greatsword", {"crit_chance": 0.4}, 90, "Adaptive: 54 AD or 90 AP. Every 0.25s roll bonus crit damage between zero and 50% of your crit chance."],
	"twin_mask": ["Twin Mask", "mask", {}, 0, "Copy 20% of your nearest living teammate's combat stats within 1400 (30% if they also have Twin Mask). Copies exclude mirrored stats and are capped: 70 AD, 100 AP, 600 HP, 50 armor/MR, 30 haste and 40% attack speed."]
}
const ROUND_ONLY := ["black_hole_gauntlet", "demon_kings_crown", "dragonheart", "decapitator",
	"gamblers_blade", "innervating_locket", "reapers_toll", "regicide", "runecarver",
	"talisman_of_ascension", "twilights_edge"]
const MYTHICS_1124 := ["crown_of_the_shattered_queen", "divine_sunderer", "duskblade_of_draktharr",
	"eclipse", "evenshroud", "everfrost", "frostfire_gauntlet", "galeforce", "goredrinker",
	"hextech_rocketbelt", "immortal_shieldbow", "imperial_mandate", "kraken_slayer",
	"liandrys_anguish", "locket_of_the_iron_solari", "ludens_tempest", "moonstone_renewer",
	"night_harvester", "prowlers_claw", "riftmaker", "shurelyas_battlesong", "stridebreaker",
	"sunfire_aegis", "trinity_force", "turbo_chemtank"]


static func definition(id: String) -> Dictionary:
	var row: Array = CATALOG[id]
	var out := {"name": row[0], "glyph": row[1], "stats": row[2], "description": row[4],
		"cost": 4000, "rarity": "prismatic", "buyable": false, "limit": 1, "color": "#b894f6"}
	if id in ["fulmination", "hexbolt_companion"]:
		out.passives = [{"on": "energized", "effects": []}]
	if id == "empyrean_promise":
		out.active = {"name": "Vigilance", "cooldown": 35, "targeting": "ally", "range": 1500,
			"requires": "t_champion and not t_self", "effects": [
				{"type": "delay", "time": 0.5, "effects": [
					{"type": "dash", "to": "target", "speed": 1800},
					{"type": "shield", "amount": "60 + 120 * (level - 1) / 17 + 0.5 * ap + 0.05 * bonus_hp", "duration": 5},
					{"type": "shield", "target": "self", "amount": "60 + 120 * (level - 1) / 17 + 0.5 * ap + 0.05 * bonus_hp", "duration": 5}]}]}
	return out


static func refresh(c: Champion) -> void:
	c.prismatic_owned.clear()
	for inst in c.items:
		if inst != null and Game.items.has(inst.id) and Game.items[inst.id].rarity == "prismatic" and CATALOG.has(inst.id):
			c.prismatic_owned.append(inst.id)
	for id in c.prismatic_state.keys():
		if not c.prismatic_owned.has(id):
			c.prismatic_state.erase(id)


static func state(c: Champion, id: String) -> Dictionary:
	if not c.prismatic_state.has(id):
		c.prismatic_state[id] = {}
	return c.prismatic_state[id]


static func ready(c: Champion, id: String, key: String, cooldown: float, minimum := 0.0) -> bool:
	var s := state(c, id)
	if float(s.get(key, 0.0)) > c.world.time:
		return false
	s[key] = c.world.time + maxf(minimum, cooldown * 100.0 / (100.0 + c.stats.item_haste))
	return true


static func ally(c: Champion, radius: float) -> Champion:
	var best: Champion
	var distance := radius
	for candidate in c.world.champions.values():
		if candidate == c or candidate.team != c.team or candidate.dead:
			continue
		var next: float = candidate.global_position.distance_to(c.global_position)
		if next < distance:
			distance = next
			best = candidate
	return best


static func extra_stats(c: Champion, st: Dictionary, mult: Dictionary) -> void:
	for id in c.prismatic_owned:
		var adaptive: float = CATALOG[id][3]
		if adaptive > 0.0:
			var ap: bool = Champion.role_of(c.def) == "mage" or c.stats.ability_power > maxf(0.0, c.stats.attack_damage - c.base_stats.attack_damage) * 5.0 / 3.0
			var key := "ability_power" if ap else "attack_damage"
			st[key] += adaptive * (1.0 if ap else 0.6) * c.item_stat_mult
		match id:
			"shield_of_molten_stone": mult.armor = float(mult.get("armor", 1.0)) * 1.2
			"cloak_of_starry_night": mult.magic_resist = float(mult.get("magic_resist", 1.0)) * 1.2
			"eleisas_miracle": st.heal_power += minf(0.4, maxf(0.0, c.stats.max_hp - c.hp) * 0.0002)
			"hemomancers_helm":
				if st.lifesteal + st.omnivamp >= 0.3 - 0.00001: st.max_hp += 350.0
			"reverberation": st.max_hp += minf(600.0, st.bonus_attack_speed * 400.0)
			"sword_of_the_divine": st.crit_damage += float(state(c, id).get("crit", 0.0))
			"twin_mask":
				var friend := ally(c, 1400.0)
				var additions := {}
				if friend != null:
					var fraction := 0.3 if friend.prismatic_owned.has(id) else 0.2
					var caps := {"attack_damage": 70.0, "ability_power": 100.0, "max_hp": 600.0,
						"armor": 50.0, "magic_resist": 50.0, "ability_haste": 30.0, "bonus_attack_speed": 0.4}
					var copied: Dictionary = state(friend, id).get("copied", {})
					for key in caps:
						var value: float = maxf(0.0, float(friend.stats.get(key, 0.0)) - float(copied.get(key, 0.0)))
						additions[key] = minf(caps[key], value * fraction)
						st[key] += additions[key]
				state(c, id).copied = additions


static func damage(c: Champion, target: Unit, value: float, kind := "magic", id := "") -> void:
	if is_instance_valid(target) and not target.dead:
		target.take_damage(value, c, kind, {"proc": true, "item": id, "vfx": "spark", "col": Color("#b894f6")})


static func run(c: Champion, target: Unit, id: String, effects: Array, at := Vector2.INF) -> void:
	var pos: Vector2 = target.global_position if is_instance_valid(target) else c.global_position
	if at.is_finite(): pos = at
	Effects.run(effects, {"caster": c, "team": c.team, "target": target if is_instance_valid(target) else c,
		"pos": pos, "origin": c.global_position, "dir": c.global_position.direction_to(pos),
		"rank": c.level, "proc": true, "src_slot": "item", "item": id, "ability": CATALOG[id][0], "color": Color("#b894f6")})
	ItemFx.emit(c, id, "effect", target)


static func event(c: Champion, event_name: String, target, extra: Dictionary) -> void:
	if c.prismatic_owned.is_empty():
		return
	if c.prismatic_busy and event_name not in ["deal_damage", "deal_damage_pre", "take_damage_pre"] \
			and not (event_name == "attack" and extra.get("prismatic_onhit", false)):
		return
	var was_busy := c.prismatic_busy
	c.prismatic_busy = true
	for id in c.prismatic_owned.duplicate():
		_event(c, id, event_name, target, extra)
	c.prismatic_busy = was_busy


static func attack_hit_damage(c: Champion, id: String) -> Dictionary:
	match id:
		"darksteel_talons":
			return {"amount": (15.0 + 15.0 * (c.level - 1) / 17.0 + 0.2 * maxf(0.0, c.stats.armor - c.base_stats.armor))
				* (0.5 if c.attack_def.get("ranged", false) else 1.0), "dtype": "true"}
		"reverberation":
			return {"amount": 10.0 + 0.015 * maxf(0.0, c.stats.max_hp - c.base_stats.max_hp), "dtype": "magic"}
	return {}


static func fulmination_damage(health: float, champion: bool) -> float:
	return minf(health * 0.08, INF if champion else 200.0)


static func _event(c: Champion, id: String, event_name: String, target, extra: Dictionary) -> void:
	var s := state(c, id)
	var enemy: bool = is_instance_valid(target) and target is Unit and target.team != c.team and not target.is_structure
	if event_name == "take_damage_pre" and extra.has("dmg_info"):
		if id == "cloak_of_starry_night" and not extra.get("is_attack", false) and extra.get("dtype") != "true":
			extra.dmg_info.amount *= 1.0 - minf(0.3, c.stats.magic_resist * 0.00025)
		elif id == "shield_of_molten_stone" and extra.get("is_attack", false) and randf() < minf(0.3, c.stats.armor * 0.00025):
			extra.dmg_info.amount = 0.0
			ItemFx.emit(c, id, "block", c)
		if id == "cloak_of_starry_night":
			ItemFx.emit(c, id, "guard", c)
	if event_name == "deal_damage_pre" and id == "diamond_tipped_spear" and enemy and not extra.get("is_proc", false):
		var scale: float = clampf(c.global_position.distance_to(target.global_position) / 1200.0, 0.0, 1.0)
		extra.dmg_info.amount *= 1.0 + scale * (0.2 if extra.get("is_attack", false) else 0.3 if extra.get("is_ability", false) else 0.0)
	if id == "puppeteer" and event_name in ["heal_ally", "shield_ally"] and not extra.get("is_proc", false):
		support(c)
		ItemFx.emit(c, id, "support", target)
	if id == "eleisas_miracle" and event_name in ["heal_ally", "shield_ally"]:
		ItemFx.emit(c, id, "support", target)
	if event_name == "death":
		if id == "reality_fracture": mites(c, null, 4)
		if id == "sanguine_gift": s.bank = 0.0
	if event_name == "cast" and id == "moonflair_spellblade":
		run(c, c, id, [{"type": "attack_reset"}, {"type": "buff", "target": "self", "id": "moonflair_speed",
			"duration": 5, "add": {"bonus_attack_speed": 0.75}, "triggers": [{"on": "attack_launch", "charges": 2, "effects": []}]}])
	if event_name == "attack_launch" and id == "moonflair_spellblade":
		for key in c.SLOTS: c.cooldowns[key] = maxf(0.0, c.cooldowns[key] - 0.4)
	if event_name == "attack_launch" and id == "reality_fracture" and enemy and ready(c, id, "cd", 12.0):
		mites(c, target, 5)
	if event_name == "takedown" and id == "flesheater" and enemy and target.is_champion:
		heal_pair(c, float(target.stats.max_hp) * 0.12, 1200.0)
	if event_name == "energized" and enemy:
		if id == "fulmination":
			damage(c, target, fulmination_damage(target.hp, target.is_champion), "magic", id)
			if int(s.get("previous", 0)) != target.net_id: c.energy = 100.0
			s.previous = target.net_id
		if id == "hexbolt_companion": bolt(c, target)
	if event_name == "attack" and enemy and not target.dead:
		if id in ["mirage_blade", "moonflair_spellblade"]:
			ItemFx.emit(c, id, "attack", target)
		match id:
			"darksteel_talons":
				var hit := attack_hit_damage(c, id)
				damage(c, target, hit.amount, hit.dtype, id)
			"reverberation":
				var hit := attack_hit_damage(c, id)
				damage(c, target, hit.amount, hit.dtype, id)
			"mirage_blade":
				for key in c.SLOTS:
					if Content._moves_caster(c.def.abilities.get(key, {}).get("effects", [])) or (c.sion != null and key == "r"):
						c.cooldowns[key] *= 0.96 if key == "r" else 0.85
				for i in c.summoners.size():
					if c.summoners[i] == "flash": c.sum_cd[i] *= 0.85
			"puppeteer": puppet_hit(c, target)
	if event_name == "cc_applied" and enemy and extra.get("cc") in ["stun", "root", "taunt", "sleep", "pin", "knock", "knockback", "pull"]:
		if id == "cruelty" and ready(c, id, "target_%d" % target.net_id, 6.0):
			ItemFx.emit(c, id, "comet", target, {"stage": "warn", "dur": 1.0, "radius": 200})
			run(c, target, id, [{"type": "delay", "time": 1.0, "effects": [{"type": "area", "at": "target", "radius": 200,
				"effects": [{"type": "damage", "amount": "50 + 100 * (level - 1) / 17 + 0.3 * ap + 0.03 * max_hp"}]}]}])
		if id == "reverberation":
			for i in 3: c.trigger("attack", target, null, {"onhit": true, "prismatic_onhit": true})
	if event_name != "deal_damage" or not enemy or float(extra.get("dmg", 0.0)) <= 0.0:
		return
	if id == "detonation_orb" and target.is_champion and extra.get("hit_item") != id:
		var key := str(target.net_id)
		if extra.get("is_ability", false) or s.has(key):
			var mark: Dictionary = s.get(key, {"target": target, "stored": 0.0, "end": c.world.time + 3.0})
			mark.stored += float(extra.dmg) * (0.2 if target.has_status("stun") or target.has_status("root") else 0.15)
			if extra.get("is_ability", false): mark.end = c.world.time + 3.0
			s[key] = mark
			ItemFx.emit(c, id, "fuse", target, {"stage": "mark", "dur": maxf(0.01, mark.end - c.world.time)})
			target.add_status({"type": "mark", "id": id, "name": "The Bomb", "description": "Stored damage detonates as true damage.",
				"time": maxf(0.01, mark.end - c.world.time), "amount": mark.stored}, c, id + str(c.net_id))
			if mark.stored >= target.hp: detonate(c, key)
	if id == "sanguine_gift" and target.is_champion:
		s.bank = float(s.get("bank", 0.0)) + float(extra.dmg) * 0.12
		if s.bank >= 333.0:
			var amount: float = s.bank
			s.bank = 0.0
			heal_pair(c, amount, 1200.0)
	if extra.get("is_proc", false):
		return
	if id == "flesheater" and ready(c, id, "target_%d" % target.net_id, 1.0):
		run(c, target, id, [{"type": "buff", "id": "flesheater_shred", "duration": 5, "max_stacks": 10,
			"add": {"armor": -2, "magic_resist": -2}}])
	if id == "hamstringer" and extra.get("is_attack", false) and extra.get("crit_hit", false):
		var total := 20.0 + 40.0 * (c.level - 1) / 17.0 + 0.15 * float(extra.get("dmg_raw", 0.0))
		run(c, target, id, [{"type": "dot", "id": "hamstringer_bleed", "duration": 2, "interval": 0.5, "amount": total / 2, "damage_type": "physical"},
			{"type": "slow", "amount": 0.07, "duration": 2}])
	if id == "reality_fracture" and extra.get("is_ability", false) and ready(c, id, "cd", 12.0): mites(c, target, 5)
	if id == "kinkou_jitte": weakpoint_hit(c, target)
	if id in ["sword_of_the_divine", "hemomancers_helm"] and extra.get("is_attack", false):
		ItemFx.emit(c, id, "attack", target)
	if id == "pyromancers_cloak" and (extra.get("is_attack", false) or extra.get("is_ability", false)) and ready(c, id, "cd", 5.0):
		run(c, target, id, [{"type": "dot", "id": "pyromancer_burn", "duration": 3, "interval": 0.5,
			"amount": 20.0 + 30.0 * (c.level - 1) / 17.0}])
		if target.is_champion:
			s.blaze = {"at": c.global_position, "end": c.world.time + 5.0, "next": c.world.time}
			var burns := 0
			for item in ["liandrys_anguish", "demonic_embrace", "sunfire_aegis"]:
				if c.has_item(item): burns += 1
			ItemFx.emit(c, id, "blaze", c, {"stage": "zone", "fixed": true, "dur": 5.0, "radius": 175.0 + 20.0 * burns})


static func support(c: Champion) -> void:
	if c.prismatic_owned.has("puppeteer") and ready(c, "puppeteer", "support", 0.5, 0.5):
		var s := state(c, "puppeteer")
		s.cd = maxf(c.world.time, float(s.get("cd", 0.0)) - 3.0)


static func cc_duration(caster, target: Unit, duration: float) -> float:
	if caster is Champion and target.is_champion and caster.team != target.team \
			and caster.prismatic_owned.has("force_of_entropy") and randf() < minf(1.0, caster.stats.crit_chance):
		ItemFx.emit(caster, "force_of_entropy", "crit", target)
		return duration * 1.25 + 0.2
	return duration


static func heal_pair(c: Champion, amount: float, radius: float) -> void:
	c.heal(amount * (1.0 + c.stats.heal_power), c)
	var friend := ally(c, radius)
	if friend != null: friend.heal(amount * (1.0 + c.stats.heal_power), c)


static func detonate(c: Champion, key: String) -> void:
	var s := state(c, "detonation_orb")
	var mark: Dictionary = s[key]
	s.erase(key)
	if is_instance_valid(mark.target):
		mark.target.remove_status_id("detonation_orb", c)
		damage(c, mark.target, mark.stored, "true", "detonation_orb")


static func mites(c: Champion, target, count: int) -> void:
	if not is_instance_valid(target):
		target = c.world.nearest_enemy(c.global_position, c.team, 650.0)
	for i in count:
		var at := c.global_position + Vector2.from_angle(TAU * i / count) * 45.0
		var summon: Summon = c.world.spawn("summon", {"pos": c.world.map.nearest_open(at), "team": c.team,
			"name": "Voidmite", "color": Color("#b894f6"), "size": 0.25,
			"stats": {"max_hp": 1, "move_speed": 600, "attack_damage": 5.0 + 0.03 * c.stats.attack_damage + 0.06 * c.stats.ability_power,
				"attack_speed": 1, "attack_range": 75}})
		summon.init_server(c, 3.0, {}, {})
		summon.locked_target = target
		summon.attack_target = target
		summon.attack_def.damage_type = "magic"
		summon.add_status({"type": "untargetable", "time": 3.0}, c, "voidmite")


static func bolt(c: Champion, target: Unit) -> void:
	run(c, target, "hexbolt_companion", [{"type": "projectile", "homing": true, "speed": 1600, "range": 700,
		"radius": 5, "effects": [{"type": "damage", "damage_type": "physical", "amount": "40 + 40 * (level - 1) / 17"},
			{"type": "fire_event", "event": "attack"}]}])


static func weakpoint_hit(c: Champion, target: Unit) -> void:
	var s := state(c, "kinkou_jitte")
	var key := str(target.net_id)
	if not s.has(key): return
	var point: Dictionary = s[key]
	if c.world.time < point.start + 4.0 or Vector2.from_angle(point.angle).dot(target.global_position.direction_to(c.global_position)) < 0.707:
		return
	s.erase(key)
	target.remove_status_id("kinkou_weakpoint", c)
	damage(c, target, target.stats.max_hp * (0.02 + 0.0002 * c.stats.attack_damage + 0.00015 * c.stats.ability_power), "true", "kinkou_jitte")
	run(c, c, "kinkou_jitte", [{"type": "buff", "target": "self", "duration": 1.5, "add": {"move_speed_bonus": 0.4}}])


static func puppet_hit(c: Champion, target: Unit) -> void:
	var s := state(c, "puppeteer")
	if float(s.get("cd", 0.0)) > c.world.time: return
	var mark := target.find_status("puppeteer_stacks", c)
	var stacks := int(mark.get("stacks", 0)) + 1
	target.add_status({"type": "mark", "id": "puppeteer_stacks", "time": 15.0, "stacks": stacks, "max_stacks": 4}, c, "puppeteer" + str(c.net_id))
	ItemFx.emit(c, "puppeteer", "stack", target, {"stage": "mark", "dur": 15.0, "stacks": stacks})
	if stacks < 4: return
	target.remove_status_id("puppeteer_stacks", c)
	s.cd = c.world.time + 25.0 * 100.0 / (100.0 + c.stats.item_haste)
	var friend: Champion
	var distance := INF
	for candidate in c.world.champions.values():
		if candidate == target or candidate.team != target.team or candidate.dead: continue
		var next: float = candidate.global_position.distance_to(target.global_position)
		if next < distance:
			distance = next
			friend = candidate
	target.add_status({"type": "taunt", "id": "puppeteer_berserk", "name": "Puppeteer",
		"description": "Forced to attack a teammate, or flee if alone.", "time": 2.0 * (1.0 - minf(0.9, target.stats.tenacity)),
		"forced_target": friend, "flee": friend == null}, c, "puppeteer_berserk")
	ItemFx.emit(c, "puppeteer", "control", target, {"stage": "puppet", "dur": 2.0, "stacks": 4})
	if friend != null:
		run(c, target, "puppeteer", [{"type": "buff", "id": "puppeteer_frenzy", "duration": 2,
			"add": {"bonus_attack_speed": 0.5, "move_speed_bonus": 0.4}}])


static func tick(c: Champion) -> void:
	if c.is_bot and c.can_shop() and not c.anvil_offers.is_empty():
		var error := PrismaticAnvil.command(c, "prismatic_pick", [c.anvil_serial, 0, c.anvil_offers[0]])
		if not error.is_empty(): c.world.fx("notice", {"peer": c.peer, "text": error})
	for id in c.prismatic_owned:
		var s := state(c, id)
		if id == "twin_mask" and not c.dead and c.world.time >= float(s.get("visual", 0.0)):
			s.visual = c.world.time + 2.0
			var friend := ally(c, 1400.0)
			if friend != null: ItemFx.emit(c, id, "mirror", friend)
		if id == "detonation_orb":
			for key in s.keys():
				if not is_instance_valid(s[key].target) or s[key].target.dead: s.erase(key)
				elif c.world.time >= s[key].end: detonate(c, key)
		if c.dead: continue
		if id == "sword_of_the_divine" and c.world.time >= float(s.get("next", 0.0)):
			s.next = c.world.time + 0.25
			s.crit = randf() * minf(1.0, c.stats.crit_chance) * 0.5
			c.stats_dirty = true
		if id == "hexbolt_companion":
			var foe: Unit = c.world.nearest_enemy(c.global_position, c.team, 650.0)
			var cooldown := 10.0
			if c.prismatic_owned.has("lightning_rod"): cooldown = maxf(3.0, 9.0 * 100.0 / (100.0 + c.stats.ability_haste))
			if foe != null and ready(c, id, "auto", cooldown, 3.0): bolt(c, foe)
		if id == "lightning_rod":
			if s.has("strike") and c.world.time >= s.strike:
				var at: Vector2 = s.at
				s.erase("strike")
				run(c, c, id, [{"type": "area", "at": "pos", "radius": 250, "effects": [
					{"type": "damage", "amount": "75 + 50 * (level - 1) / 17 + 0.25 * bonus_ad + 0.35 * ap + 0.06 * t_max_hp"},
					{"type": "slow", "amount": 0.3, "duration": 2}]}], at)
				if at.distance_to(c.global_position) <= 250.0:
					run(c, c, id, [{"type": "shield", "target": "self", "amount": "0.1 * max_hp + 0.5 * ap", "duration": 2}])
			if c.world.nearest_enemy(c.global_position, c.team, 650.0) != null and ready(c, id, "auto", maxf(6.0, 16.0 * 100.0 / (100.0 + c.stats.ability_haste)), 6.0):
				s.at = c.global_position
				s.strike = c.world.time + 1.5
				ItemFx.emit(c, id, "storm", c, {"stage": "warn", "dur": 1.5, "radius": 250.0, "fixed": true})
		if id == "pyromancers_cloak" and s.has("blaze"):
			var blaze: Dictionary = s.blaze
			if c.world.time >= blaze.end:
				s.erase("blaze")
			elif c.world.time >= blaze.next:
				blaze.next = c.world.time + 1.0
				var burns := 0
				for item in ["liandrys_anguish", "demonic_embrace", "sunfire_aegis"]:
					if c.has_item(item): burns += 1
				var radius := 175.0 + 20.0 * burns
				run(c, c, id, [{"type": "area", "at": "pos", "radius": radius,
					"effects": [{"type": "damage", "amount": 50.0 + 20.0 * burns}]}], blaze.at)
				if c.global_position.distance_to(blaze.at) <= radius:
					c.heal(30.0 + 50.0 * (c.level - 1) / 17.0 + 15.0 * burns, c)
					run(c, c, id, [{"type": "buff", "target": "self", "id": "pyromancer_speed",
						"duration": 1.1, "add": {"move_speed_bonus": 0.2}}])
		if id == "kinkou_jitte":
			for target in c.world.champions.values():
				if target.team == c.team or target.dead or target.global_position.distance_to(c.global_position) > 1000.0: continue
				var key := str(target.net_id)
				if s.has(key) and c.world.time < s[key].start + 15.25: continue
				var angle := (randi() % 4) * PI / 2.0
				s[key] = {"start": c.world.time, "angle": angle}
				ItemFx.emit(c, id, "expose", target, {"stage": "weakpoint", "dur": 15.25, "delay": 4.0, "angle": angle, "radius": target.radius + 16})
				target.add_status({"type": "mark", "id": "kinkou_weakpoint", "name": "Weakpoint", "time": 15.25,
					"angle": angle, "expose": c.world.time + 4.0, "description": "Hit the highlighted side after it exposes."}, c, "kinkou" + str(c.net_id))
