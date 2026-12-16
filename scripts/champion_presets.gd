class_name ChampionPresets
extends RefCounted

const BUILDS := {
	"mage": {
		"Burn and control": ["liandrys_anguish", "sorcerers_shoes", "rylais_crystal_scepter", "zhonyas_hourglass", "rabadons_deathcap", "void_staff"],
		"Burst picks": ["ludens_tempest", "sorcerers_shoes", "shadowflame", "zhonyas_hourglass", "rabadons_deathcap", "void_staff"],
		"Safe utility": ["everfrost", "ionian_boots_of_lucidity", "cosmic_drive", "banshees_veil", "rabadons_deathcap", "void_staff"]},
	"ap_assassin": {
		"Dive and escape": ["hextech_rocketbelt", "sorcerers_shoes", "shadowflame", "zhonyas_hourglass", "rabadons_deathcap", "void_staff"],
		"Burst snowball": ["night_harvester", "sorcerers_shoes", "mejais_soulstealer", "lich_bane", "rabadons_deathcap", "void_staff"],
		"Sustained skirmish": ["riftmaker", "sorcerers_shoes", "nashors_tooth", "zhonyas_hourglass", "rabadons_deathcap", "void_staff"]},
	"marksman": {
		"Tank shred": ["kraken_slayer", "berserkers_greaves", "phantom_dancer", "infinity_edge", "lord_dominiks_regards", "bloodthirster"],
		"Survive divers": ["immortal_shieldbow", "berserkers_greaves", "phantom_dancer", "infinity_edge", "mortal_reminder", "guardian_angel"],
		"On-hit duelist": ["kraken_slayer", "berserkers_greaves", "blade_of_the_ruined_king", "guinsoos_rageblade", "wits_end", "guardian_angel"]},
	"bruiser": {
		"Sustain brawler": ["goredrinker", "plated_steelcaps", "black_cleaver", "steraks_gage", "deaths_dance", "spirit_visage"],
		"Split-push duelist": ["trinity_force", "mercurys_treads", "blade_of_the_ruined_king", "hullbreaker", "titanic_hydra", "steraks_gage"],
		"Anti-tank fighter": ["divine_sunderer", "plated_steelcaps", "black_cleaver", "titanic_hydra", "wits_end", "guardian_angel"]},
	"tank": {
		"Frontline and siege": ["sunfire_aegis", "plated_steelcaps", "titanic_hydra", "thornmail", "force_of_nature", "hullbreaker"],
		"Scaling juggernaut": ["heartsteel", "mercurys_treads", "titanic_hydra", "sunfire_aegis", "gargoyle_stoneplate", "spirit_visage"],
		"Armor and peel": ["frostfire_gauntlet", "plated_steelcaps", "frozen_heart", "randuins_omen", "thornmail", "force_of_nature"]},
	"support": {
		"Heal and shield": ["moonstone_renewer", "ionian_boots_of_lucidity", "redemption", "staff_of_flowing_water", "ardent_censer", "mikaels_blessing"],
		"Team engage": ["shurelyas_battlesong", "ionian_boots_of_lucidity", "redemption", "staff_of_flowing_water", "chemtech_putrifier", "zhonyas_hourglass"],
		"Poke and control": ["imperial_mandate", "sorcerers_shoes", "rylais_crystal_scepter", "chemtech_putrifier", "redemption", "zhonyas_hourglass"]},
	"assassin": {
		"Pick and escape": ["duskblade_of_draktharr", "ionian_boots_of_lucidity", "youmuus_ghostblade", "edge_of_night", "seryldas_grudge", "guardian_angel"],
		"Snowball hunter": ["prowlers_claw", "boots_of_swiftness", "mejais_fleshraker", "youmuus_ghostblade", "seryldas_grudge", "edge_of_night"],
		"Duel and sustain": ["eclipse", "mercurys_treads", "black_cleaver", "deaths_dance", "seryldas_grudge", "guardian_angel"]}
}
const PAGES := {
	"Poke": ["Sorcery", [8229, 8226, 8210, 8237], "Precision", [8009, 8014], [5008, 5008, 5011]],
	"Aery": ["Sorcery", [8214, 8226, 8210, 8237], "Resolve", [8473, 8453], [5007, 5008, 5011]],
	"Phase Rush": ["Sorcery", [8231, 8275, 8210, 8236], "Precision", [9111, 8299], [5007, 5008, 5001]],
	"Burst": ["Domination", [8112, 8143, 8138, 8106], "Sorcery", [8275, 8237], [5008, 5008, 5011]],
	"Harvest": ["Domination", [8128, 8139, 8138, 8135], "Sorcery", [8233, 8236], [5008, 5008, 5011]],
	"First Strike": ["Inspiration", [8369, 8304, 8345, 8347], "Sorcery", [8226, 8236], [5008, 5008, 5011]],
	"Conqueror": ["Precision", [8010, 9111, 9104, 8299], "Resolve", [8473, 8451], [5005, 5008, 5001]],
	"Press the Attack": ["Precision", [8005, 9111, 9104, 8014], "Resolve", [8473, 8451], [5005, 5008, 5011]],
	"Lethal Tempo": ["Precision", [8008, 8009, 9104, 8017], "Resolve", [8473, 8451], [5005, 5008, 5001]],
	"Fleet": ["Precision", [8021, 8009, 9103, 8014], "Sorcery", [8233, 8236], [5005, 5008, 5011]],
	"Grasp": ["Resolve", [8437, 8446, 8429, 8451], "Precision", [9111, 8299], [5007, 5001, 5001]],
	"Aftershock": ["Resolve", [8439, 8446, 8473, 8451], "Precision", [9111, 9107], [5007, 5001, 5011]],
	"Guardian": ["Resolve", [8465, 8463, 8473, 8453], "Sorcery", [8226, 8210], [5007, 5008, 5011]]
}
const PAGE_PROFILES := {"mage": ["Poke", "Aery", "Phase Rush"], "ap_assassin": ["Burst", "First Strike", "Phase Rush"],
	"marksman": ["Press the Attack", "Lethal Tempo", "Fleet"], "bruiser": ["Conqueror", "Grasp", "Press the Attack"],
	"tank": ["Grasp", "Aftershock", "Phase Rush"], "support": ["Aery", "Guardian", "Phase Rush"],
	"assassin": ["Burst", "Harvest", "First Strike"]}


static func profile(d: Dictionary) -> String:
	var role := Champion.role_of(d)
	var cls := str(d.get("rules", {}).get("class", BotKit.CLASSES.get(d.get("id", ""), role)))
	if cls == "assassin" and role == "mage":
		return "ap_assassin"
	return cls if BUILDS.has(cls) else role


static func builds(d: Dictionary) -> Dictionary:
	var out: Dictionary = BUILDS[profile(d)].duplicate(true)
	if d.get("id") == "sion":
		out["Lethality siege"] = ["prowlers_claw", "boots_of_swiftness", "hullbreaker", "mejais_fleshraker", "titanic_hydra", "seryldas_grudge"]
	if d.get("id") == "link":
		out["Magic blade"] = ["riftmaker", "sorcerers_shoes", "nashors_tooth", "lich_bane", "zhonyas_hourglass", "rabadons_deathcap"]
	for name in d.get("rules", {}).get("builds", {}):
		var list = d.rules.builds[name]
		if list is Array and build_error(list).is_empty():
			out[name] = list.duplicate()
	var custom: Dictionary = Game.prefs.get("champion_builds", {}).get(d.get("id", ""), {})
	for name in custom:
		if build_error(custom[name]).is_empty():
			out["Custom: " + str(name)] = custom[name].duplicate()
	return out


static func runes(d: Dictionary) -> Dictionary:
	var out := {}
	var can_cc := false
	for ab in d.get("abilities", {}).values():
		can_cc = can_cc or Runes.can_immobilize(ab.get("effects", []))
	for name in PAGE_PROFILES[profile(d)]:
		var actual: String = "Conqueror" if name == "Aftershock" and not can_cc and d.get("id") != "sion" else name
		var spec: Array = PAGES[actual]
		var page := {"primary": spec[0], "major": spec[1].duplicate(), "secondary": spec[2],
			"minor": spec[3].duplicate(), "shards": spec[4].duplicate()}
		if float(d.get("stats", {}).get("max_mana", 0.0)) <= 0.0:
			for key in ["major", "minor"]:
				for i in page[key].size():
					if page[key][i] == 8226:
						page[key][i] = 8225
					elif page[key][i] == 8009:
						page[key][i] = 9111
		out[actual] = page
	var custom: Dictionary = Game.prefs.get("champion_runes", {}).get(d.get("id", ""), {})
	for name in custom:
		if Runes.valid(custom[name]):
			out["Custom: " + str(name)] = Runes.canonical(custom[name])
	return out


static func build_error(list) -> String:
	if not list is Array or list.is_empty() or list.size() > 12:
		return "Choose between one and twelve items."
	var seen := {}
	var mythics := 0
	for id in list:
		if not id is String or not Game.items.has(id) or not Game.items[id].buyable:
			return "Build contains an unavailable item: " + str(id)
		if seen.has(id):
			return "Duplicate build item: " + str(id)
		seen[id] = true
		if Game.items[id].rarity == "mythic":
			mythics += 1
			if mythics > 1:
				return "A build can contain only one Mythic item."
	return ""


static func default_runes(d: Dictionary) -> Dictionary:
	var saved = Game.prefs.get("selected_runes", {}).get(d.get("id", ""), {})
	if Runes.valid(saved):
		return Runes.canonical(saved)
	var pages := runes(d)
	var selected: String = Game.prefs.get("preferred_runes", {}).get(d.get("id", ""), "")
	return pages.get(selected, pages.values()[0]).duplicate(true)


static func save_custom(cid: String, name: String, value, rune := false) -> String:
	name = name.strip_edges()
	if name.is_empty() or name.length() > 60:
		return "Give the preset a name of 1-60 characters."
	var problem := "" if rune and Runes.valid(value) else ("Invalid rune page." if rune else build_error(value))
	if not problem.is_empty():
		return problem
	var key := "champion_runes" if rune else "champion_builds"
	if not Game.prefs.has(key):
		Game.prefs[key] = {}
	if not Game.prefs[key].has(cid):
		Game.prefs[key][cid] = {}
	Game.prefs[key][cid][name] = value.duplicate(true)
	Game.save_settings()
	return ""
