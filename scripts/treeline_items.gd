class_name TreelineItems
extends RefCounted

const COIN := ["timeworn_ancient_coin", "timeworn_nomads_medallion", "timeworn_talisman_of_ascension"]
const RELIC := ["timeworn_relic_shield", "timeworn_targons_brace", "timeworn_face_of_the_mountain"]
const TRIBUTE := ["timeworn_spellthiefs_edge", "timeworn_frostfang", "timeworn_frost_queens_claim"]
const PILLAGER := "lord_van_damms_pillager"
const MOONFLAIR := "moonflair_spellblade"
const WOOGLET := "wooglets_witchcap"


static func build(pack: Dictionary, errors: PackedStringArray) -> Dictionary:
	var raw = Content.parse_json(pack.files.get("_treeline922.json", PackedByteArray()),
		"items/_treeline922.json", errors)
	if not raw is Dictionary or not raw.get("items") is Dictionary:
		errors.append("Missing patch 9.22 Treeline item catalog")
		return {}
	var definitions := {}
	for id in raw.items:
		var fact: Dictionary = raw.items[id]
		var base := {}
		if pack.files.has(id + ".json"):
			var parsed = Content.parse_json(pack.files[id + ".json"], "items/" + id + ".json", errors)
			if parsed is Dictionary:
				base = parsed.duplicate(true)
		for key in ["name", "cost", "from", "stats", "rarity", "buyable", "group", "tags"]:
			if fact.has(key):
				base[key] = fact[key]
		base.erase("mythic_stats")
		base.erase("stats_mult")
		base.erase("transform_into")
		base.description = "Patch 9.22 Twisted Treeline."
		_historical(id, base)
		definitions[id + ".json"] = JSON.stringify(base).to_utf8_buffer()
	var out := Content.build_items({"id": "items", "files": definitions}, errors, false)
	for id in out:
		out[id].historical_sell = int(raw.items[id].sell)
	return out


static func _historical(id: String, d: Dictionary) -> void:
	match id:
		WOOGLET:
			d.glyph = "hat"
			d.stats_mult = {"ability_power": 1.25}
			d.description = "100 AP, 45 armor and 25% increased AP. Stasis for 2.5 seconds; 120-second cooldown."
			d.active = {"name": "Stasis", "targeting": "self", "cooldown": 120.0, "cast_time": 0.0,
				"effects": [{"type": "stasis", "target": "self", "duration": 2.5}]}
		MOONFLAIR:
			d.glyph = "sword"
			d.description = "50 AP, 50 armor, 50 magic resist and 35% tenacity. The original Treeline item, not the Arena Prismatic."
		PILLAGER:
			d.glyph = "axe"
			d.description = "Own your home altar: 26-43 magic damage per second nearby, 50% more against minions/monsters. Own the enemy altar: attacks burn for 12-114 true damage over 3 seconds."
		"sunfire_aegis":
			d.passives = []
			d.description = "Immolate: 26-43 magic damage per second nearby; 50% more against minions and monsters."
		"bamis_cinder":
			d.passives = []
		"liandrys_anguish", "haunting_guise":
			d.passives = []
			d.description = "Madness: gain 2% damage per second fighting champions, up to 10%." + (" Spells burn for 1.5% max HP per second for 3 seconds, or 2.5% against movement-impaired targets." if id == "liandrys_anguish" else "")
		"ludens_tempest":
			d.passives = []
			d.description = "Movement and spellcasts charge Echo. At 100 charges, the next spell deals 100 + 10% AP bonus magic damage to up to four enemies."
		"infinity_edge":
			d.stats.crit_damage = 0.25
		"last_whisper": d.stats.armor_pen_percent = 0.2
		"lord_dominiks_regards":
			d.stats.armor_pen_percent = 0.35
			d.passives = []
		"mortal_reminder":
			d.stats.armor_pen_percent = 0.25
			d.passives = [{"name": "Executioner", "on": "deal_damage", "if": "dtype == 'physical' and t_champion",
				"effects": [{"type": "grievous", "target": "target", "duration": 5.0, "amount": 0.4}]}]
		"archangels_staff", "manamune", "tear_of_the_goddess":
			d.passives = []
			d.group = ["tear"]
			d.display = "counter('treeline_mana')"
			d.description = "Quick-charge mana stacking, up to 750 mana. Three charges replenish every 12 seconds."
		"seraphs_embrace":
			d.passives = []
			d.group = ["tear"]
			d.active = {"name": "Mana Shield", "targeting": "self", "cooldown": 120.0, "cast_time": 0.0,
				"effects": [{"type": "shield", "target": "self", "duration": 2.0, "amount": "150 + mana*0.15"},
					{"type": "mana", "target": "self", "amount": "-mana*0.15"}]}
		"muramana":
			d.passives = []
			d.group = ["tear"]
		"rod_of_ages":
			d.passives = []
			d.description = "Every 40 seconds: +20 HP, +10 mana and +4 AP, up to 10 stacks. Champion damage restores mana; spending mana restores health."
		"hextech_revolver":
			d.passives = [{"name": "Magic Bolt", "on": "attack", "if": "t_champion", "cooldown": 40.0,
				"effects": [{"type": "damage", "target": "target", "damage_type": "magic", "amount": "50 + (level-1)*75/17"}]}]
		"bilgewater_cutlass":
			d.active = {"name": "Drain", "targeting": "unit", "range": 550.0, "cooldown": 90.0, "cast_time": 0.0,
				"effects": [{"type": "damage", "damage_type": "magic", "amount": 100.0},
					{"type": "slow", "amount": 0.25, "duration": 2.0}]}
		"jaurims_fist":
			d.description = "Kills grant 5 permanent maximum health per stack, up to 30 stacks while owned."
		"raptor_cloak":
			d.description = "Gain 20% movement speed near any turret, including destroyed turrets."
		"boots_of_mobility":
			d.description = "After five seconds out of combat, the boots' movement-speed bonus increases from 25 to 115."
		"trinity_force":
			d.passives = d.get("passives", []).filter(func(p): return p.get("name") == "Spellblade")
		"essence_reaver":
			d.passives = [{"name": "Essence Flare", "on": "attack",
				"effects": [{"type": "mana", "target": "self", "amount": "(max_mana-mana)*0.015"}]}]
		"deaths_dance":
			d.stats.omnivamp = 0.15
			d.passives = [{"name": "Ignore Pain", "on": "take_damage_pre", "if": "dtype != 'true'",
				"effects": [{"type": "dot", "target": "self", "id": "deaths_dance_bleed", "stack": true,
					"amount": "dmg*(0.15+0.15*melee)/3", "duration": 3.0, "interval": 0.5, "damage_type": "true", "raw": true},
					{"type": "modify_damage", "mult": "0.85-0.15*melee"}]}]
		"black_cleaver", "phantom_dancer", "guinsoos_rageblade", "steraks_gage", "maw_of_malmortius", \
		"spellbinder", "adaptive_helm", "athenes_unholy_grail", "spear_of_shojin", "zekes_convergence", "knights_vow":
			d.passives = []
			if id == "guinsoos_rageblade":
				d.stats.armor_pen_percent = 0.15
				d.stats.magic_pen_percent = 0.15
			if id in ["knights_vow", "zekes_convergence"]:
				d.active = {"name": "Bind Ally", "targeting": "ally", "range": 1000.0, "cooldown": 90.0 if id == "knights_vow" else 0.0,
					"requires": "t_champion and not t_self and not t_has_any('%s_partner')" % id, "cast_time": 0.0, "effects": []}
			if id == "spellbinder":
				d.display = "counter('spellbinder')"
				d.active = {"name": "Spellburst", "targeting": "self", "cooldown": 60.0, "cast_time": 0.0, "effects": []}
		"frozen_mallet":
			d.passives = [{"name": "Icy", "on": "attack", "effects": [{"type": "slow", "duration": 1.5, "amount": "0.4 if melee else 0.2"}]}]
		"frozen_heart":
			d.passives = [{"name": "Frozen Heart", "on": "interval", "interval": 0.5,
				"effects": [{"type": "area", "at": "self", "radius": 700.0, "show": false,
					"effects": [{"type": "buff", "id": "frozen_heart_chill", "duration": 1.0, "multiply": {"attack_speed": 0.85}}]}]}]
		"wardens_mail", "randuins_omen", "thornmail":
			d.passives = [{"name": "Cold Steel", "on": "attacked",
				"effects": [{"type": "buff", "id": "cold_steel", "duration": 1.0, "multiply": {"attack_speed": 0.85}}]}]
			if id == "randuins_omen":
				d.passives.append({"name": "Critical Resilience", "on": "take_damage_pre", "if": "is_attack and crit_hit",
					"effects": [{"type": "modify_damage", "mult": 0.8}]})
			if id == "thornmail":
				d.passives.append({"name": "Thorns", "on": "attacked", "effects": [
					{"type": "damage", "damage_type": "magic", "amount": "25+bonus_armor*0.1"},
					{"type": "grievous", "duration": 3.0, "amount": 0.4}]})
		"spirit_visage":
			d.passives = []
			d.stats.erase("heal_received")
		"warmogs_armor":
			d.passives = []
			d.description = "With at least 3000 maximum health, restore 5% maximum health each second after six seconds without damage (three after minion/monster damage)."
		"runaans_hurricane":
			d.passives = d.get("passives", []).filter(func(p): return p.get("name") != "Peck")
		"statikk_shiv", "rapid_firecannon", "stormrazor", "kircheis_shard":
			var amount := "(60+(level-1)*80/17) * (1.35 if has_item('stormrazor') else 1)"
			if id == "stormrazor":
				amount = "67.5"
			elif id == "kircheis_shard":
				amount = "50"
			d.passives = [{"name": "Energized", "on": "energized", "effects": [
				{"type": "damage", "damage_type": "magic", "amount": amount, "can_crit": id == "statikk_shiv"}]}]
			if id == "statikk_shiv":
				d.passives[0].effects.append({"type": "area", "at": "target", "radius": 450.0, "exclude_target": true,
					"max_targets": 4, "show": false, "effects": [{"type": "damage", "damage_type": "magic", "amount": amount, "can_crit": true}]})
			if id == "rapid_firecannon":
				d.passives.append({"name": "Sharpshooter", "on": "interval", "interval": 0.05, "if": "energy >= 100",
					"effects": [{"type": "buff", "target": "self", "id": "rapid_firecannon_range", "duration": 0.1,
						"add": {"attack_range": "min(base('attack_range')*0.35,150)"}}]})
			if id == "stormrazor":
				d.passives[0].effects.append({"type": "slow", "amount": 0.4, "duration": 1.5, "decay": true})
		"blade_of_the_ruined_king":
			d.passives = [{"name": "Ruin", "on": "attack",
				"effects": [{"type": "damage", "damage_type": "physical", "amount": "min(max(t_hp*0.08,15),60) if t_monster or t_minion else max(t_hp*0.08,15)", "lifesteal": true}]}]
			d.active = {"name": "Drain", "targeting": "unit", "range": 550.0, "cooldown": 90.0, "cast_time": 0.0,
				"effects": [{"type": "damage", "damage_type": "magic", "amount": 100.0},
					{"type": "slow", "amount": 0.25, "duration": 3.0},
					{"type": "buff", "target": "self", "duration": 3.0, "add": {"move_speed": "t_ms*0.25"}}]}
		"righteous_glory":
			d.active = {"name": "Glory", "targeting": "self", "cooldown": 90.0, "cast_time": 0.0, "effects": []}
		"duskblade_of_draktharr":
			d.passives = []
			d.stats.lethality = 21.0
			d.description = "After one second unseen, your next champion attack deals 30-150 bonus physical damage. Melee hits also briefly slow. Ward detection is irrelevant on ward-free Treeline."
		"wits_end":
			d.passives = []
		"tiamat", "ravenous_hydra":
			d.passives = [{"name": "Cleave", "on": "attack", "if": "melee", "effects": [
				{"type": "area", "at": "target", "radius": 385.0, "exclude_target": true, "show": false,
					"effects": [{"type": "damage", "damage_type": "physical", "amount": "ad*clamp(0.6-dist/770,0.1,0.6)"}]}]}]
			d.active = {"name": "Crescent", "targeting": "self", "requires": "melee", "cooldown": 10.0, "cast_time": 0.0,
				"effects": [{"type": "area", "at": "self", "radius": 385.0, "effects": [
					{"type": "damage", "damage_type": "physical", "amount": "ad*clamp(1-dist/962.5,0.6,1)"}]}]}
		"titanic_hydra":
			d.passives = [{"name": "Cleave", "on": "attack", "if": "melee", "effects": [
				{"type": "damage", "damage_type": "physical", "amount": "5+max_hp*0.01"},
				{"type": "area", "at": "self", "shape": "cone", "angle": 45.0, "radius": 500.0,
					"exclude_target": true, "show": false, "effects": [{"type": "damage", "damage_type": "physical", "amount": "40+max_hp*0.025"}]}]}]
			d.active = {"name": "Crescent", "targeting": "self", "requires": "melee", "cooldown": 20.0, "cast_time": 0.0, "effects": []}
		"hextech_gunblade":
			d.stats.omnivamp = 0.15
			d.active = {"name": "Lightning Bolt", "targeting": "unit", "range": 700.0, "cooldown": 40.0, "cast_time": 0.0,
				"effects": [{"type": "damage", "target": "target", "damage_type": "magic", "amount": "175 + (level-1)*78/17 + ap*0.3"},
					{"type": "slow", "target": "target", "amount": 0.4, "duration": 2.0}]}
		"hextech_glp_800":
			d.active = {"name": "Frost Bolt", "targeting": "direction", "range": 800.0, "cooldown": 40.0, "cast_time": 0.0,
				"effects": [{"type": "projectile", "range": 800.0, "speed": 1200.0, "width": 70.0, "count": 5, "spread": 35.0,
					"color": "#80cbe5", "on_hit": [{"type": "damage", "target": "target", "damage_type": "magic", "amount": "100+(level-1)*100/17+ap*0.2"},
						{"type": "slow", "target": "target", "amount": 0.65, "duration": 2.0}]}]}
		"timeworn_talisman_of_ascension":
			d.active = {"name": "Ascension", "targeting": "self", "cooldown": 60.0, "cast_time": 0.0,
				"effects": [{"type": "area", "center": "caster", "radius": 600.0, "filter": "allies", "include_self": true,
					"effects": [{"type": "buff", "duration": 3.0, "add": {"move_speed_bonus": 0.4}}]}]}
		"timeworn_face_of_the_mountain":
			d.active = {"name": "Deadly Phalanx", "targeting": "ally", "range": 600.0, "cooldown": 60.0, "cast_time": 0.0,
				"effects": [{"type": "shield", "target": "self", "amount": "max_hp*0.1", "duration": 4.0},
					{"type": "shield", "target": "target", "amount": "max_hp*0.1", "duration": 4.0},
					{"type": "delay", "duration": 4.0, "effects": [{"type": "area", "center": "target", "radius": 300.0,
						"effects": [{"type": "slow", "amount": 0.4, "duration": 2.0}]},
						{"type": "area", "at": "self", "radius": 300.0, "effects": [{"type": "slow", "amount": 0.4, "duration": 2.0}]}]}]}
		"timeworn_frost_queens_claim", "twin_shadows":
			d.active = {"name": "Hunting Ghosts", "targeting": "self", "cooldown": 90.0, "cast_time": 0.0, "effects": []}
	if id in COIN + RELIC + TRIBUTE:
		d.group = ["income"]
		d.description = "Timeworn support income. Earn 750 gold through its passive to complete the quest."
		d.display = "counter('treeline_quest')"


static func _count(c: Champion, id: String) -> int:
	if not Game.items.has(id) or not Game.items[id].has("historical_sell"):
		return 0
	var n := 0
	for inst in c.items:
		if inst != null and inst.id == id:
			n += 1
	return n


static func _owns(c: Champion, id: String) -> bool:
	return _count(c, id) > 0


static func plan(d: Dictionary, selected: Array) -> Array:
	var role := Champion.role_of(d)
	var defaults: Array = {
		"mage": ["boots", "ludens_tempest", "sorcerers_shoes", WOOGLET, "void_staff", "morellonomicon", "rylais_crystal_scepter"],
		"marksman": ["boots", "infinity_edge", "berserkers_greaves", "runaans_hurricane", "bloodthirster", "phantom_dancer", "guardian_angel"],
		"bruiser": ["boots", "trinity_force", "plated_steelcaps", "steraks_gage", "black_cleaver", "titanic_hydra", "guardian_angel"]}[role]
	var out := []
	for id in selected:
		var mapped: String = {"zhonyas_hourglass": WOOGLET, "rabadons_deathcap": WOOGLET,
			"hextech_alternator": "hextech_revolver"}.get(str(id), str(id))
		if Game.items.has(mapped) and Game.items[mapped].buyable and not out.has(mapped):
			out.append(mapped)
	if out.is_empty():
		return defaults.duplicate()
	var finals := 0
	for id in out:
		if Game.items[id].rarity in ["legendary", "boots", "jungle"]:
			finals += 1
	for id in defaults:
		if finals >= 6:
			break
		if not Game.items.has(id) or out.has(id):
			continue
		if Game.items[id].rarity == "boots" and out.any(func(existing): return Game.items[existing].rarity == "boots"):
			continue
		out.append(id)
		if Game.items[id].rarity in ["legendary", "boots", "jungle"]:
			finals += 1
	return out


static func extra_stats(c: Champion, st: Dictionary) -> void:
	if _owns(c, "boots_of_mobility") and c.world.time - c.combat_t >= 5.0:
		st.move_speed += 90.0
	if _owns(c, "jaurims_fist"):
		st.max_hp += 5.0 * float(c.counters.get("jaurims_fist", 0.0))
	if _owns(c, "raptor_cloak"):
		for tower: Tower in c.world.structures:
			if not tower.is_nexus and not tower.is_inhibitor and c.global_position.distance_to(tower.global_position) <= 900.0:
				st.move_speed_bonus += 0.2
				break
	var mana := float(st.max_mana) + float(c.counters.get("treeline_mana", 0.0))
	if _count(c, "manamune") + _count(c, "muramana") > 0:
		st.attack_damage += mana * 0.02
	if _count(c, "archangels_staff") > 0:
		st.ability_power += mana * 0.01
	if _count(c, "seraphs_embrace") > 0:
		st.ability_power += mana * 0.03
	if _count(c, "tear_of_the_goddess") + _count(c, "archangels_staff") + _count(c, "manamune") > 0:
		st.max_mana += float(c.counters.get("treeline_mana", 0.0))
	if _count(c, "rod_of_ages") > 0:
		var stacks := clampf(floorf((c.world.time - float(c.treeline_item_state.get("rod_bought", c.world.time))) / 40.0), 0.0, 10.0)
		st.max_hp += stacks * 20.0
		st.max_mana += stacks * 10.0
		st.ability_power += stacks * 4.0
	if _count(c, "liandrys_anguish") + _count(c, "haunting_guise") > 0:
		st.damage_mult *= 1.0 + 0.02 * clampf(c.world.time - float(c.treeline_item_state.get("madness", c.world.time)), 0.0, 5.0) \
			if c.world.time - c.combat_t < 3.0 else 1.0
	if _owns(c, "steraks_gage"):
		st.attack_damage += c.base_stats.attack_damage * 0.5
	if _owns(c, "athenes_unholy_grail"):
		st.ability_power += float(st.get("mana_regen_percent", 0.0)) * 20.0
	if _owns(c, "guinsoos_rageblade"):
		st.bonus_attack_speed += 0.08 * int(c.treeline_item_state.get("rage_stacks", 0))
	if _owns(c, "cinderhulk_stalker") or _owns(c, "cinderhulk_skirmisher"):
		st.max_hp += maxf(st.max_hp - c.base_stats.max_hp, 0.0) * 0.15
	if c.world.time < float(c.treeline_item_state.get("shojin_awake", 0.0)):
		st.bonus_attack_speed += 0.5
	if c.world.time < float(c.treeline_item_state.get("spellburst", 0.0)):
		var charge := float(c.treeline_item_state.get("spellburst_charges", 0.0))
		st.ability_power += 0.8 * charge
		st.move_speed_bonus += 0.005 * charge * (float(c.treeline_item_state.spellburst) - c.world.time) / 4.0
	if c.world.time < float(c.treeline_item_state.get("glory_until", 0.0)) and c.move_goal is Vector2:
		for enemy: Unit in c.world.query(c.global_position, 2000.0, c.team):
			if (enemy.is_champion or enemy.is_structure) and c.global_position.direction_to(c.move_goal).dot(c.global_position.direction_to(enemy.global_position)) > 0.5:
				st.move_speed_bonus += 0.75
				break
	var partner = c.world.entities.get(int(c.treeline_item_state.get("knights_vow", 0)))
	if _owns(c, "knights_vow") and partner is Champion and not partner.dead and c.global_position.distance_to(partner.global_position) <= 1000.0:
		st.armor += 20.0
		if c.move_goal is Vector2 and c.global_position.direction_to(c.move_goal).dot(c.global_position.direction_to(partner.global_position)) > 0.5:
			st.move_speed_bonus += 0.15


static func tick(c: Champion, delta: float) -> void:
	if not c.items.any(func(inst): return inst != null and _owns(c, str(inst.id))):
		return
	var state := c.treeline_item_state
	if _count(c, "rod_of_ages") > 0 and not state.has("rod_bought"):
		state.rod_bought = c.world.time
	if _count(c, "rod_of_ages") == 0:
		state.erase("rod_bought")
	if c.world.time - c.combat_t >= 3.0:
		state.erase("madness")
		c.remove_status_id("lifegrip")
	if c.world.time >= float(state.get("rage_until", 0.0)):
		state.rage_stacks = 0
		state.rage_hits = 0
	if _owns(c, "warmogs_armor") and c.stats.max_hp >= 3000.0 \
			and c.world.time - float(state.get("warmog_hit", -100.0)) >= float(state.get("warmog_delay", 6.0)):
		c.heal(c.stats.max_hp * 0.05 * delta, c)
	var last: Vector2 = state.get("last_pos", c.global_position)
	var distance := last.distance_to(c.global_position)
	state.last_pos = c.global_position
	if distance < 500.0:
		state.echo = minf(float(state.get("echo", 0.0)) + distance / 24.0, 100.0)
		if _owns(c, "rapid_firecannon"):
			c.energy = minf(c.energy + distance / 96.0, 100.0)
	if _owns(c, "duskblade_of_draktharr"):
		if not c.world.can_see(c, 1 - c.team):
			if not state.has("night_unseen"): state.night_unseen = c.world.time
			if c.world.time - float(state.night_unseen) >= 1.0: state.night_ready = c.world.time + 5.0
		else:
			state.erase("night_unseen")
	if float(state.get("glory_until", 0.0)) > 0.0 and (c.world.time >= float(state.glory_until) \
			or c.world.query(c.global_position, 450.0, c.team).any(func(u): return u.is_champion)):
		state.glory_until = 0.0
		for enemy: Unit in c.world.query(c.global_position, 450.0, c.team):
			enemy.add_status({"type": "slow", "id": "glory_shockwave", "amount": 0.75, "time": 2.0}, c, "glory_shockwave")
	if _jungle(c) != "":
		if (c.global_position.x > 2400.0 and c.global_position.x < 9600.0 and c.global_position.y > 2400.0 and c.global_position.y < 5500.0) \
				or c.global_position.distance_to(Vector2(6000, 950)) < 1000.0:
			c.restore_mana(8.0 * (1.0 - c.mana / maxf(c.stats.max_mana, 1.0)) * delta)
	if c.world.time < float(state.get("zeke_until", 0.0)):
		state.zeke_t = float(state.get("zeke_t", 0.0)) - delta
		if float(state.zeke_t) <= 0.0:
			state.zeke_t = 0.5
			for enemy: Unit in c.world.query(c.global_position, 300.0, c.team):
				var burning := not enemy.find_status("zekes_burn").is_empty()
				enemy.add_status({"type": "slow", "id": "zekes_storm", "amount": 0.4 if burning else 0.2, "time": 0.6}, c, "zekes_storm")
				if burning: enemy.take_damage(20.0, c, "magic", {"proc": true, "item": "zekes_convergence"})
	var support := _support(c)
	if not support.is_empty():
		var tier: int = support.tier
		if support.line == "relic":
			_recharge(c, "relic", delta, [40.0, 30.0, 20.0][tier], tier + 2)
		elif support.line == "tribute" and c.world.time >= float(state.get("tribute_paused", 0.0)):
			_recharge(c, "tribute", delta, 10.0, 3)
		state.income_t = float(state.get("income_t", 0.0)) + delta
		if float(state.income_t) >= 1.0:
			state.income_t = float(state.income_t) - 1.0
			if c.world.time >= float(state.get("tribute_paused", 0.0)) or support.line != "tribute":
				c.add_gold(0.4 if support.line == "relic" and tier > 0 else 0.2, null, "item")
		if float(c.counters.get("treeline_quest", 0.0)) >= 750.0 and tier > 0:
			state.quest_done = true
		if bool(state.get("quest_done", false)):
			if support.line == "relic" and c.world.time - c.combat_t >= 5.0:
				var cap := 250.0 + 5.0 * c.level
				var shield := c.find_status("shield_battery")
				c.add_status({"type": "shield", "id": "shield_battery", "amount": minf(float(shield.get("amount", 0.0)) + cap * delta * 0.1, cap),
					"time": 1.0e9, "name": "Shield Battery", "description": "Permanent quest shield. Regenerates outside combat and on Spoils of War kills."}, c, "shield_battery")
			if support.line == "coin":
				for ally: Champion in c.world.champions.values():
					if ally == c or ally.dead or ally.team != c.team or ally.global_position.distance_to(c.global_position) > 1000.0 or ally.move_goal == null:
						continue
					if ally.global_position.direction_to(ally.move_goal).dot(ally.global_position.direction_to(c.global_position)) > 0.7:
						ally.add_status({"type": "buff", "add": {"move_speed_bonus": 0.08}, "mult": {}, "time": 0.3}, c, "emperors_favor")
	var pillager := _owns(c, PILLAGER) and int(c.world.treeline.altars[c.team].owner) == c.team
	var cinder := _jungle(c).begins_with("cinderhulk") and c.world.time < float(state.get("jungle_combat", 0.0))
	var burns := _owns(c, "sunfire_aegis") or _owns(c, "bamis_cinder") or pillager or cinder
	if burns:
		state.burn_t = float(state.get("burn_t", 0.0)) + delta
		if float(state.burn_t) >= 1.0:
			state.burn_t = float(state.burn_t) - 1.0
			for target: Unit in c.world.query(c.global_position, 325.0, c.team):
				var base := float(25 + c.level) if _owns(c, "sunfire_aegis") or pillager else (float(6 + c.level) if _owns(c, "bamis_cinder") else 0.0)
				var amount := base * (1.5 if target is Minion or target is Monster else 1.0)
				if cinder:
					amount = maxf(amount, float(11 + c.level) * (4.0 if target is Minion or target is Monster else 1.0))
				target.take_damage(amount, c, "magic", {"proc": true, "dot": true, "item": PILLAGER if pillager else ("cinderhulk" if cinder else "sunfire_aegis")})


static func _recharge(c: Champion, key: String, delta: float, interval: float, maximum: int) -> void:
	var state := c.treeline_item_state
	if not state.has(key + "_charges"):
		state[key + "_charges"] = maximum
	if int(state[key + "_charges"]) >= maximum:
		state[key + "_t"] = 0.0
		return
	state[key + "_t"] = float(state.get(key + "_t", 0.0)) + delta
	if float(state[key + "_t"]) >= interval:
		state[key + "_t"] = float(state[key + "_t"]) - interval
		state[key + "_charges"] = int(state[key + "_charges"]) + 1


static func _support(c: Champion) -> Dictionary:
	for entry in [["coin", COIN], ["relic", RELIC], ["tribute", TRIBUTE]]:
		for i in 3:
			if _count(c, entry[1][i]) > 0:
				return {"line": entry[0], "tier": i, "id": entry[1][i]}
	return {}


static func _partner(c: Champion) -> Champion:
	var closest: Champion
	var distance := 1050.0
	for ally: Champion in c.world.champions.values():
		if ally == c or ally.dead or ally.team != c.team:
			continue
		var d := c.global_position.distance_to(ally.global_position)
		if d <= distance:
			distance = d
			closest = ally
	return closest


static func execute_damage(c: Champion, target: Unit) -> float:
	var support := _support(c)
	if not target is Minion or bool(c.attack_def.ranged) or support.get("line") != "relic" or _partner(c) == null:
		return 0.0
	var tier: int = support.tier
	var charges := int(c.treeline_item_state.get("relic_charges", tier + 2))
	var threshold: float = [195.0 + 5.0 * c.level, 200.0 + 10.0 * c.level, 320.0 + 20.0 * c.level][tier] + c.stats.attack_damage
	return target.hp if charges > 0 and target.hp <= threshold else 0.0


static func on_kill(c: Champion, target: Unit) -> void:
	if _owns(c, "trinity_force") or _owns(c, "black_cleaver") or _owns(c, "phage"):
		c.add_status({"type": "buff", "id": "treeline_rage", "add": {"move_speed": 30.0 if bool(c.attack_def.ranged) else 60.0},
			"mult": {}, "time": 2.0}, c, "treeline_rage")
	var support := _support(c)
	if support.get("line") == "tribute" and (target is Minion or (target is Monster and not target.epic)) and not bool(c.treeline_item_state.get("quest_done", false)):
		c.treeline_item_state.tribute_paused = maxf(c.world.time, float(c.treeline_item_state.get("tribute_paused", 0.0))) + 12.0
	if not target is Minion or support.get("line") != "relic":
		return
	var ally := _partner(c)
	var tier: int = support.tier
	var charges := int(c.treeline_item_state.get("relic_charges", tier + 2))
	if ally == null or charges <= 0:
		return
	c.treeline_item_state.relic_charges = charges - 1
	for recipient: Champion in [c, ally]:
		var amount: float = (5.0 + 25.0 * (1.0 - recipient.hp / recipient.stats.max_hp)) * (tier + 1) * (0.5 if bool(c.attack_def.ranged) else 1.0)
		recipient.heal(amount, c)
	ally.add_gold(target.gold_value, target.global_position, "item")
	quest_gold(c, target.gold_value)
	if bool(c.treeline_item_state.get("quest_done", false)):
		var shield := c.find_status("shield_battery")
		var cap := 250.0 + 5.0 * c.level
		c.add_status({"type": "shield", "id": "shield_battery", "amount": minf(float(shield.get("amount", 0.0)) + cap * 0.25, cap), "time": 1.0e9}, c, "shield_battery")


static func quest_gold(c: Champion, gold: float) -> void:
	c.counters.treeline_quest = minf(float(c.counters.get("treeline_quest", 0.0)) + gold, 750.0)


static func event(c: Champion, event_name: String, target, extra: Dictionary) -> void:
	var state := c.treeline_item_state
	if bool(state.get("event_busy", false)):
		return
	state.event_busy = true
	if event_name == "kill" and _owns(c, "jaurims_fist"):
		c.counters.jaurims_fist = minf(float(c.counters.get("jaurims_fist", 0.0)) + 1.0, 30.0)
		c.stats_dirty = true
	if event_name == "take_damage_pre":
		_defend(c, target, extra)
	if event_name == "deal_damage" and not extra.get("is_proc", false):
		state.jungle_combat = c.world.time + 3.0
	if event_name == "cast":
		for owner: Champion in c.world.champions.values():
			if _owns(owner, "spellbinder") and owner.global_position.distance_to(c.global_position) <= 1200.0:
				owner.counters.spellbinder = minf(float(owner.counters.get("spellbinder", 0.0)) + 1.0, 100.0)
		if str(extra.get("cast_slot", "")) == "r" and _owns(c, "spear_of_shojin") and c.world.time >= float(state.get("shojin_cd", 0.0)):
			state.shojin_ready = c.world.time + 10.0
		if str(extra.get("cast_slot", "")) == "r" and _owns(c, "zekes_convergence") and c.world.time >= float(state.get("zeke_cd", 0.0)):
			var partner = c.world.entities.get(int(state.get("zekes_convergence", 0)))
			if partner is Champion and not partner.dead and c.global_position.distance_to(partner.global_position) <= 1000.0:
				state.zeke_until = c.world.time + 10.0
				state.zeke_cd = c.world.time + 45.0
				c.add_status({"type": "buff", "id": "zekes_convergence", "add": {}, "mult": {}, "time": 10.0,
					"name": "Zeke's Convergence", "description": "Frost storm slows nearby enemies. Your linked ally's attacks burn enemies."}, c, "zekes_convergence")
				c.world.fx("ring", {"pos": c.global_position, "radius": 300.0, "color": Color("8dbbd9")})
		var spent := float(extra.get("amount", 0.0))
		if spent > 0.0:
			_mana_charge(c, false)
			var refund := 0.25 if _count(c, "archangels_staff") + _count(c, "seraphs_embrace") > 0 else (0.15 if _count(c, "manamune") + _count(c, "muramana") > 0 else 0.1)
			if _count(c, "tear_of_the_goddess") + _count(c, "manamune") + _count(c, "muramana") + _count(c, "archangels_staff") + _count(c, "seraphs_embrace") > 0:
				c.restore_mana(spent * refund)
			if _count(c, "rod_of_ages") > 0:
				c.heal(minf(spent * 0.2, 25.0), c)
		state.echo = minf(float(state.get("echo", 0.0)) + 10.0, 100.0)
	if event_name == "attack":
		_onhit(c, target)
		if _owns(c, "phantom_dancer") and is_instance_valid(target) and target.is_champion:
			c.add_status({"type": "buff", "id": "spectral_waltz", "add": {"ghost": 1.0, "move_speed_bonus": 0.07},
				"mult": {}, "time": 2.0}, c, "spectral_waltz")
		if bool(state.get("titanic_attack", false)) and is_instance_valid(target) and not target.dead:
			state.titanic_attack = false
			target.take_damage(40.0 + c.stats.max_hp * 0.1, c, "physical", {"proc": true, "item": "titanic_hydra"})
		if _owns(c, "guinsoos_rageblade"):
			var stacks := int(state.get("rage_stacks", 0))
			state.rage_stacks = 6 if not bool(c.attack_def.ranged) and stacks >= 3 else mini(stacks + 1, 6)
			state.rage_until = c.world.time + 5.0
			if int(state.rage_stacks) == 6:
				state.rage_hits = int(state.get("rage_hits", 0)) + 1
				if int(state.rage_hits) % 3 == 0 and is_instance_valid(target) and not target.dead:
					_onhit(c, target)
					c.trigger("attack", target, null, {"onhit": true, "is_proc": true})
		if _owns(c, "trinity_force") or _owns(c, "phage"):
			c.add_status({"type": "buff", "id": "treeline_rage", "add": {"move_speed": 10.0 if bool(c.attack_def.ranged) else 20.0},
				"mult": {}, "time": 2.0}, c, "treeline_rage")
		if c.world.time < float(state.get("shojin_ready", 0.0)):
			state.shojin_ready = 0.0
			state.shojin_awake = c.world.time + 6.0
			state.shojin_cd = c.world.time + 30.0
		if c.world.time < float(state.get("shojin_awake", 0.0)):
			for slot in ["q", "w", "e"]:
				c.cooldowns[slot] *= 0.8
		if is_instance_valid(target) and target.is_champion and not target.dead and c.world.time < float(state.get("night_ready", 0.0)):
			state.night_ready = 0.0
			target.take_damage(30.0 + 120.0 * (c.level - 1) / 17.0, c, "physical", {"proc": true, "item": "duskblade_of_draktharr"})
			if not bool(c.attack_def.ranged):
				target.add_status({"type": "slow", "amount": 0.99, "time": 0.25}, c, "nightstalker")
		_mana_charge(c, true)
		if is_instance_valid(target) and not target.dead and _count(c, PILLAGER) > 0 and int(c.world.treeline.altars[1 - c.team].owner) == c.team:
			target.add_status({"type": "dot", "id": "pillager_burn", "amount": (6.0 + 6.0 * c.level) / 3.0, "interval": 1.0, "tick": 1.0, "proc": true, "dtype": "true", "time": 3.0,
				"name": "Ashes to Ashes", "description": "Burning from Lord Van Damm's Pillager."}, c, "pillager_burn")
	if event_name == "take_damage" and _count(c, "rod_of_ages") > 0 and is_instance_valid(target) and target.is_champion:
		c.restore_mana(float(extra.get("dmg", 0.0)) * 0.15)
	if event_name == "deal_damage" and is_instance_valid(target) and not target.dead and not extra.get("is_proc", false):
		if _owns(c, "athenes_unholy_grail") and target.is_champion:
			state.blood = minf(float(state.get("blood", 0.0)) + float(extra.get("dmg_raw", extra.get("dmg", 0.0))) * 0.35, 100.0 + 150.0 * (c.level - 1) / 17.0)
		if _owns(c, "black_cleaver") and str(extra.get("dtype", "")) == "physical":
			var shred: Dictionary = target.find_status("treeline_cleaver")
			var stacks := mini(int(shred.get("stacks", 0)) + 1, 6)
			target.add_status({"type": "buff", "id": "treeline_cleaver", "stacks": stacks, "add": {},
				"mult": {"armor": 1.0 - 0.04 * stacks}, "time": 6.0}, c, "treeline_cleaver")
			c.add_status({"type": "buff", "id": "treeline_rage", "add": {"move_speed": 10.0 if bool(c.attack_def.ranged) else 20.0},
				"mult": {}, "time": 2.0}, c, "treeline_rage")
		_hunt(c, target, extra)
		if target.is_champion and not state.has("madness"):
			state.madness = c.world.time
		if extra.get("is_ability", false):
			if _count(c, "liandrys_anguish") > 0:
				var impaired: bool = target.has_status("slow") or target.has_status("root") or target.has_status("stun")
				target.add_status({"type": "dot", "id": "treeline_torment", "amount": target.stats.max_hp * (0.025 if impaired else 0.015), "interval": 1.0, "tick": 1.0, "proc": true,
					"dtype": "magic", "time": 3.0, "name": "Liandry's Torment"}, c, "treeline_torment")
			if (_owns(c, "ludens_tempest") or _jungle(c).begins_with("runic_echoes")) and float(state.get("echo", 0.0)) >= 100.0:
				state.echo = 0.0
				var victims: Array[Unit] = [target]
				for other: Unit in c.world.query(target.global_position, 450.0, c.team):
					if other != target and victims.size() < 4:
						victims.append(other)
				for victim in victims:
					var amount: float = (100.0 if _owns(c, "ludens_tempest") else 60.0) + c.stats.ability_power * 0.1
					if not _owns(c, "ludens_tempest") and victim is Monster and victim.large:
						amount *= 2.5
						c.restore_mana((c.stats.max_mana - c.mana) * 0.25)
					victim.take_damage(amount, c, "magic", {"proc": true, "item": "ludens_tempest"})
		_tribute(c, target, extra)
		if _count(c, "muramana") > 0 and target.is_champion and c.mana > c.stats.max_mana * 0.2 and (extra.get("is_attack", false) or (extra.get("is_ability", false) and not extra.get("is_aoe", false))):
			var cost := c.mana * 0.03
			c.mana -= cost
			target.take_damage(cost * 2.0, c, "physical", {"proc": true, "item": "muramana"})
	if event_name == "item_used" and str(extra.get("cast_slot", "")) in ["timeworn_frost_queens_claim", "twin_shadows"]:
		c.world.treeline.hunting_ghosts(c)
	if event_name == "item_used" and _owns(c, str(extra.get("cast_slot", ""))):
		match str(extra.get("cast_slot", "")):
			"spellbinder":
				state.spellburst_charges = float(c.counters.get("spellbinder", 0.0))
				c.counters.spellbinder = 0.0
				state.spellburst = c.world.time + 4.0
			"righteous_glory": state.glory_until = c.world.time + 4.0
			"titanic_hydra":
				state.titanic_attack = true
				c.attack_cd = 0.0
			"knights_vow", "zekes_convergence":
				var ally = extra.get("item_target")
				if ally is Champion and ally.team == c.team and ally != c:
					var previous = c.world.entities.get(int(state.get(str(extra.cast_slot), 0)))
					if previous is Champion: previous.remove_status_id(str(extra.cast_slot) + "_partner", c)
					state[str(extra.cast_slot)] = ally.net_id
					ally.add_status({"type": "buff", "id": str(extra.cast_slot) + "_partner", "add": {}, "mult": {}, "time": 1.0e9,
						"name": "Bound Partner", "description": "Linked to %s through %s." % [c.player_name, str(extra.cast_slot).replace("_", " ")]},
						c, str(extra.cast_slot) + "_partner")
	if event_name in ["heal", "shield"] and _owns(c, "athenes_unholy_grail") and target is Champion and target != c:
		var amount := minf(float(state.get("blood", 0.0)), float(extra.get("amount", 0.0)))
		state.blood = float(state.get("blood", 0.0)) - amount
		target.heal(amount, c)
	state.event_busy = false


static func _jungle(c: Champion) -> String:
	for inst in c.items:
		if inst != null and _owns(c, str(inst.id)) and (inst.id in ["hunters_machete", "hunters_talisman", "stalkers_blade", "skirmishers_sabre"] \
				or str(inst.id).ends_with("_stalker") or str(inst.id).ends_with("_skirmisher")):
			return str(inst.id)
	return ""


static func _onhit(c: Champion, target) -> void:
	if not is_instance_valid(target) or target.dead:
		return
	if _owns(c, "guinsoos_rageblade"):
		target.take_damage(15.0, c, "magic", {"proc": true, "item": "guinsoos_rageblade"})
	var jungle := _jungle(c)
	if target is Monster and jungle != "" and jungle != "hunters_talisman":
		var dealt: float = target.take_damage(35.0 if jungle == "hunters_machete" else 40.0, c, "physical", {"proc": true, "item": jungle})
		c.heal(dealt * 0.1, c)
	if jungle.begins_with("bloodrazor"):
		target.take_damage(minf(target.stats.max_hp * 0.04, 75.0) if target is Minion or target is Monster else target.stats.max_hp * 0.04,
			c, "physical", {"proc": true, "item": jungle})
	if _owns(c, "wits_end"):
		var dealt: float = target.take_damage(15.0 + 65.0 * (c.level - 1) / 17.0, c, "magic", {"proc": true, "item": "wits_end"})
		if c.hp < c.stats.max_hp * 0.5:
			c.heal(dealt * (1.0 if not bool(c.attack_def.ranged) else 0.33), c)
	if not target.find_status("challenging_smite", c).is_empty():
		target.add_status({"type": "dot", "id": "challenging_smite_burn", "amount": (48.0 + 4.5 * (c.level - 1)) / 2.5,
			"interval": 0.5, "tick": 0.5, "time": 2.5, "dtype": "true", "proc": true}, c, "challenging_smite_burn_%d" % c.net_id)
	for owner: Champion in c.world.champions.values():
		if _owns(owner, "zekes_convergence") and int(owner.treeline_item_state.get("zekes_convergence", 0)) == c.net_id \
				and c.world.time < float(owner.treeline_item_state.get("zeke_until", 0.0)) and owner.global_position.distance_to(c.global_position) <= 1000.0:
			target.add_status({"type": "dot", "id": "zekes_burn", "amount": c.stats.attack_damage * 0.15, "interval": 0.5,
				"tick": 0.5, "time": 2.0, "dtype": "magic", "proc": true}, c, "zekes_burn_%d" % owner.net_id)


static func _hunt(c: Champion, target: Unit, extra: Dictionary) -> void:
	var jungle := _jungle(c)
	if not target is Monster or jungle == "":
		return
	if extra.get("is_attack", false):
		c.heal(float(extra.get("dmg", 0.0)) * 0.1, c)
	if jungle != "hunters_machete":
		target.add_status({"type": "dot", "id": "hunter_tooth", "amount": 12.0 if jungle == "hunters_talisman" else 16.0,
			"interval": 1.0, "tick": 1.0, "time": 5.0, "dtype": "magic", "proc": true}, c, "hunter_tooth_%d" % c.net_id)
		c.add_status({"type": "hot", "id": "hunter_tooth_heal", "amount": 6.0, "interval": 1.0, "tick": 1.0, "time": 5.0}, c, "hunter_tooth_heal_%d" % target.net_id)


static func _defend(c: Champion, attacker, extra: Dictionary) -> void:
	if not extra.get("dmg_info") is Dictionary:
		return
	var info: Dictionary = extra.dmg_info
	var state := c.treeline_item_state
	if str(extra.get("dtype", "")) != "true" and is_instance_valid(attacker) and not attacker.find_status("challenging_smite", c).is_empty():
		info.amount *= 0.8
	if float(info.amount) > 0.0:
		state.warmog_hit = c.world.time
		state.warmog_delay = 3.0 if attacker is Minion or attacker is Monster else 6.0
		state.jungle_combat = c.world.time + 3.0
	if str(extra.get("dtype", "")) != "true" and attacker is Champion and attacker.team != c.team and str(extra.get("hit_item", "")) != "knights_vow":
		for owner: Champion in c.world.champions.values():
			if owner == c or owner.dead or not _owns(owner, "knights_vow") or int(owner.treeline_item_state.get("knights_vow", 0)) != c.net_id \
					or owner.global_position.distance_to(c.global_position) > 1000.0:
				continue
			var redirected: float = float(info.amount) * (0.06 if bool(owner.attack_def.ranged) else 0.12)
			info.amount -= redirected
			owner.take_damage(redirected, attacker, "true", {"proc": true, "raw": true, "item": "knights_vow"})
			break
	if _owns(c, "adaptive_helm") and str(extra.get("dtype")) == "magic":
		var key := "%s:%s:%s" % [attacker.net_id if is_instance_valid(attacker) else 0, extra.get("hit_ability", ""), extra.get("hit_item", "")]
		var repeats: Dictionary = state.get("adaptive_hits", {})
		if c.world.time < float(repeats.get(key, 0.0)):
			info.amount *= 0.8
		repeats[key] = c.world.time + 4.0
		state.adaptive_hits = repeats
	if c.world.time < float(state.get("lifeline_cd", 0.0)):
		return
	var amount: float = float(info.amount)
	var shield := 0.0
	var duration := 2.0
	var magic := false
	if _owns(c, "phantom_dancer") and c.hp - amount <= c.stats.max_hp * 0.3:
		shield = 240.0 + 360.0 * (c.level - 1) / 17.0
		state.lifeline_cd = c.world.time + 90.0
	elif _owns(c, "maw_of_malmortius") and str(extra.get("dtype")) == "magic" and c.hp - amount <= c.stats.max_hp * 0.3:
		shield = 350.0
		duration = 5.0
		magic = true
		state.lifeline_cd = c.world.time + 90.0
		c.add_status({"type": "buff", "id": "lifegrip", "add": {"attack_damage": 20.0, "omnivamp": 0.1, "lifesteal": 0.1},
			"mult": {}, "time": 1.0e9}, c, "lifegrip")
	elif _owns(c, "steraks_gage"):
		var damage: Array = state.get("sterak_damage", [])
		damage = damage.filter(func(hit): return c.world.time - float(hit[0]) <= 5.0)
		damage.append([c.world.time, amount])
		state.sterak_damage = damage
		var total := 0.0
		for hit in damage: total += float(hit[1])
		if total >= 400.0 + 1400.0 * (c.level - 1) / 17.0:
			shield = 0.75 * maxf(c.stats.max_hp - c.base_stats.max_hp, 0.0)
			duration = 3.75
			state.lifeline_cd = c.world.time + 60.0
			c.add_status({"type": "buff", "id": "steraks_fury", "add": {"tenacity": 0.3}, "mult": {"size": 1.3}, "time": 8.0}, c, "steraks_fury")
			c.world.schedule(0.75, func():
				var s := c.find_status("treeline_lifeline")
				if not s.is_empty(): s.decay = shield / 3.0)
	if shield > 0.0:
		c.add_status({"type": "shield", "id": "treeline_lifeline", "amount": shield, "time": duration,
			"dtype": "magic" if magic else "all", "name": "Lifeline"}, c, "treeline_lifeline")


static func shared_damage(world: World, victim: Unit, source, amount: float, hit: Dictionary) -> void:
	if not source is Champion or not victim.is_champion or source.team == victim.team or str(hit.get("item", "")) == "knights_vow":
		return
	for owner: Champion in world.champions.values():
		if not owner.dead and _owns(owner, "knights_vow") and int(owner.treeline_item_state.get("knights_vow", 0)) == source.net_id \
				and owner.global_position.distance_to(source.global_position) <= 1000.0:
			owner.heal(amount * (0.06 if bool(owner.attack_def.ranged) else 0.12), owner)


static func items_changed(c: Champion) -> void:
	if not _owns(c, "jaurims_fist"):
		c.counters.erase("jaurims_fist")
	for id in ["knights_vow", "zekes_convergence"]:
		if _owns(c, id) or not c.treeline_item_state.has(id):
			continue
		var partner = c.world.entities.get(int(c.treeline_item_state[id]))
		if partner is Champion:
			partner.remove_status_id(id + "_partner", c)
		c.treeline_item_state.erase(id)


static func _mana_charge(c: Champion, attack: bool) -> void:
	var manamune := _count(c, "manamune") > 0
	if attack and not manamune:
		return
	var amount := 6.0 if manamune or _count(c, "tear_of_the_goddess") > 0 else (12.0 if _count(c, "archangels_staff") > 0 else 0.0)
	if amount <= 0.0:
		return
	var state := c.treeline_item_state
	if c.world.time >= float(state.get("mana_window", 0.0)):
		state.mana_window = c.world.time + 12.0
		state.mana_charges = 3
	if int(state.get("mana_charges", 0)) <= 0:
		return
	state.mana_charges = int(state.mana_charges) - 1
	c.counters.treeline_mana = minf(float(c.counters.get("treeline_mana", 0.0)) + amount, 750.0)
	c.stats_dirty = true
	if float(c.counters.treeline_mana) >= 750.0:
		for slot in c.items.size():
			if c.items[slot] != null and c.items[slot].id in ["archangels_staff", "manamune"]:
				c.transform_item(slot, "muramana" if c.items[slot].id == "manamune" else "seraphs_embrace")


static func _tribute(c: Champion, target: Unit, extra: Dictionary) -> void:
	var support := _support(c)
	if support.get("line") != "tribute" or not (target.is_champion or target.is_structure):
		return
	var state := c.treeline_item_state
	if c.world.time < float(state.get("tribute_paused", 0.0)) or int(state.get("tribute_charges", 3)) <= 0:
		return
	if not extra.get("is_attack", false) and not extra.get("is_ability", false):
		return
	if extra.get("is_ability", false):
		var cast := int(extra.get("hit_cast", 0))
		if cast <= 0:
			cast = c._cast_serial
		var seen: Dictionary = state.get("tribute_spells", {})
		if seen.has(cast):
			return
		seen[cast] = true
		if seen.size() > 64:
			seen.erase(seen.keys()[0])
		state.tribute_spells = seen
	state.tribute_charges = int(state.get("tribute_charges", 3)) - 1
	target.take_damage(13.0 if int(support.tier) == 0 else 18.0, c, "magic", {"proc": true, "item": str(support.id)})
	if _partner(c) != null:
		var gold := 11.0 if int(support.tier) == 0 else 22.0
		c.add_gold(gold, null, "item")
		quest_gold(c, gold)
	if bool(state.get("quest_done", false)):
		c.add_status({"type": "buff", "add": {"move_speed_bonus": 0.5}, "mult": {}, "time": 1.0}, c, "queens_tribute")
