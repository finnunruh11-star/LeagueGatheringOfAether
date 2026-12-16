class_name ItemAdvisor
extends RefCounted
## Dynamic item recommendations (like League's recommended items): scores every finished item for a
## champion right now - its class (mage, marksman, assassin, bruiser, tank, support), its curated
## core build, what it already owns, and the enemy team (their damage type, healing, tankiness,
## stealth) - and returns the best few with a short reason. Used by the shop's "Suggested" row,
## autobuy (when the recommended build is set to "dynamic") and the bots.

## Gold worth of one point of each stat (from the basic items).
const GOLD := {"attack_damage": 35.0, "ability_power": 21.75, "max_hp": 2.67, "armor": 20.0, "magic_resist": 18.0,
	"bonus_attack_speed": 2500.0, "crit_chance": 4000.0, "crit_damage": 2500.0, "ability_haste": 26.67, "lethality": 30.0,
	"armor_pen": 4000.0, "magic_pen": 31.0, "magic_pen_percent": 4600.0, "max_mana": 1.4, "mana_regen_percent": 500.0,
	"hp_regen_percent": 300.0, "heal_power": 3000.0, "lifesteal": 4000.0, "omnivamp": 5000.0, "move_speed": 12.0,
	"ms_bonus": 3950.0, "move_speed_bonus": 3950.0, "tenacity": 1000.0, "slow_resist": 800.0, "summoner_haste": 10.0,
	"heal_received": 1500.0}
## How much each class wants each stat (unlisted stats count 0.1).
const WANTS := {
	"mage": {"ability_power": 1.0, "magic_pen": 1.0, "magic_pen_percent": 1.0, "ability_haste": 0.7, "max_mana": 0.35,
		"max_hp": 0.35, "mana_regen_percent": 0.3, "ms_bonus": 0.3, "move_speed_bonus": 0.3, "armor": 0.25, "magic_resist": 0.25},
	"marksman": {"attack_damage": 1.0, "crit_chance": 1.1, "crit_damage": 1.0, "bonus_attack_speed": 1.0, "lifesteal": 0.6,
		"armor_pen": 0.8, "lethality": 0.4, "ms_bonus": 0.4, "move_speed_bonus": 0.4, "ability_haste": 0.2},
	"assassin": {"attack_damage": 1.0, "lethality": 1.3, "armor_pen": 0.7, "ability_haste": 0.7, "ms_bonus": 0.5,
		"move_speed_bonus": 0.5, "max_hp": 0.3, "omnivamp": 0.4, "crit_chance": 0.2},
	"assassin_ap": {"ability_power": 1.0, "magic_pen": 1.3, "magic_pen_percent": 0.9, "ability_haste": 0.7, "ms_bonus": 0.5,
		"move_speed_bonus": 0.5, "max_hp": 0.25, "omnivamp": 0.4},
	"bruiser": {"attack_damage": 0.9, "max_hp": 0.8, "ability_haste": 0.7, "armor": 0.5, "magic_resist": 0.5, "omnivamp": 0.8,
		"lifesteal": 0.5, "bonus_attack_speed": 0.4, "tenacity": 0.4, "lethality": 0.3, "armor_pen": 0.4},
	"bruiser_ap": {"ability_power": 0.9, "max_hp": 0.85, "ability_haste": 0.6, "armor": 0.5, "magic_resist": 0.5,
		"omnivamp": 1.0, "magic_pen": 0.5, "magic_pen_percent": 0.5, "tenacity": 0.4, "heal_received": 0.4},
	"tank": {"max_hp": 1.0, "armor": 1.0, "magic_resist": 1.0, "ability_haste": 0.7, "hp_regen_percent": 0.5, "tenacity": 0.5,
		"ms_bonus": 0.3, "move_speed_bonus": 0.3, "heal_received": 0.3},
	"support": {"heal_power": 1.0, "ability_haste": 0.8, "mana_regen_percent": 0.8, "max_hp": 0.5, "ability_power": 0.5,
		"armor": 0.4, "magic_resist": 0.4, "ms_bonus": 0.5, "move_speed_bonus": 0.5},
}
const DEFENSIVE := ["armor", "magic_resist", "max_hp", "tenacity", "heal_received", "hp_regen_percent"]
const JUNGLE_PETS := ["gustwalker_hatchling", "mosstomper_seedling", "scorchclaw_pup"]

static var _grievous := {}     # item id -> true if it applies Grievous Wounds
static var _scanned_items = null


## "mage", "marksman", "assassin", "bruiser", "tank" or "support": def.rules.class overrides the
## bundled table, otherwise it's guessed from Champion.role_of and the base stats.
static func class_of(d: Dictionary) -> String:
	var rr = d.get("rules")
	if rr is Dictionary and str(rr.get("class", "")) in WANTS:
		return str(rr.class)
	var id := str(d.get("id", ""))
	if BotKit.CLASSES.has(id):
		return BotKit.CLASSES[id]
	var role := Champion.role_of(d)
	if role == "bruiser":
		var st = d.get("stats", {})
		if st is Dictionary and float(st.get("max_hp", 0.0)) >= 640.0 and float(st.get("armor", 0.0)) >= 32.0:
			return "tank"
	return role


## The stat-weight profile: AP bruisers and AP assassins use their own.
static func profile(d: Dictionary) -> String:
	var cls := class_of(d)
	var ap := Champion.role_of(d) == "mage"
	if cls == "bruiser" and ap:
		return "bruiser_ap"
	if cls == "assassin" and ap:
		return "assassin_ap"
	return cls


static func _scan() -> void:
	if is_same(_scanned_items, Game.items):
		return
	_scanned_items = Game.items
	_grievous.clear()
	for id in Game.items:
		if JSON.stringify(Game.items[id].passives).contains("grievous") or JSON.stringify(Game.items[id].get("active")).contains("grievous"):
			_grievous[id] = true


static func _num(v) -> float:
	if v is float or v is int:
		return float(v)
	var m := RegEx.create_from_string("^\\s*\\(?\\s*([0-9.]+)").search(str(v))
	return float(m.get_string(1)) if m != null else 0.0


## What the enemy team looks like: {magic: share of magic damage 0..1, heal: names of healers,
## tanky: average bonus durability 0..1, n}.
static func enemy_view(ch: Champion) -> Dictionary:
	var magic := 0.0
	var heal: Array = []
	var hp := 0.0
	var res := 0.0
	var n := 0
	for c in ch.world.champions.values():
		if c.team == ch.team or c.team > 1:
			continue
		n += 1
		magic += BotKit.magic_share(c)
		if BotKit.heals(c):
			heal.append(c.display_name if c.display_name != "" else c.def.get("name", "?"))
		hp += c.stats.max_hp
		res += (c.stats.armor + c.stats.magic_resist) * 0.5
	if n == 0:
		return {"magic": 0.5, "heal": [], "tanky": 0.0, "n": 0}
	var tanky := clampf((hp / n - 1500.0) / 1500.0, 0.0, 1.0) * 0.5 + clampf((res / n - 50.0) / 80.0, 0.0, 1.0) * 0.5
	return {"magic": magic / n, "heal": heal, "tanky": tanky, "n": n}


## The best `count` items to buy next: [{id, score, why}], best first.
static func suggest(ch: Champion, count := 3) -> Array:
	if Game.items.is_empty() or ch == null or ch.world == null:
		return []
	_scan()
	var prof := str(ch.get_meta("item_profile", profile(ch.def)))   # bots can play off-meta (Goofball, E-Kitten)
	var wants: Dictionary = WANTS.get(prof, WANTS.bruiser)
	var core: Array = BotKit.preset_build(ch.def)
	var view := enemy_view(ch)
	var owned := {}
	var has_mythic := false
	var has_boots := false
	var has_grievous := false
	var finished := 0
	for inst in ch.items:
		if inst == null:
			continue
		var it = Game.items.get(inst.id)
		if it == null:
			continue
		owned[inst.id] = true
		has_mythic = has_mythic or it.rarity == "mythic"
		has_boots = has_boots or (it.rarity == "boots" and inst.id != "boots")
		has_grievous = has_grievous or _grievous.has(inst.id)
		if it.rarity in ["legendary", "mythic", "prismatic"]:
			finished += 1
	if finished + int(has_boots) >= 6:
		return []
	var behind := clampf((float(ch.deaths) - float(ch.kills) - 1.0) / 4.0, 0.0, 1.0)
	var out: Array = []
	for id in Game.items:
		var it = Game.items[id]
		if not it.buyable or owned.has(id) or not it.rarity in ["legendary", "mythic", "boots"] or id == "boots":
			continue
		if (it.rarity == "mythic" and has_mythic) or (it.rarity == "boots" and has_boots):
			continue
		if ch.level < int(it.min_level):
			continue
		if not ch.purchase_rules_error(id, ch.price_for(id).uses).is_empty():
			continue
		var why: Array = []
		var value := 0.0
		var def_value := 0.0
		var biggest := ""
		var biggest_v := 0.0
		for k in it.stats:
			var amount := _num(it.stats[k])
			var g := float(GOLD.get(k, 0.0)) * amount
			var w := float(wants.get(k, 0.1))
			if k == "armor":
				w *= 0.4 + 1.2 * (1.0 - float(view.magic))
			elif k == "magic_resist":
				w *= 0.4 + 1.2 * float(view.magic)
			if k in DEFENSIVE:
				w *= 1.0 + 0.6 * behind
				def_value += g * w
			if k in ["armor_pen", "magic_pen_percent"]:
				# Percent penetration pays off later and against tanky teams.
				w *= (0.5 + float(view.tanky)) * (0.6 if finished < 2 else 1.0)
			value += g * w
			if g * w > biggest_v:
				biggest_v = g * w
				biggest = k
		var score := value / maxf(float(it.cost), 300.0)
		var ci := core.find(id)
		if ci >= 0:
			score += 0.45 - 0.04 * ci
			why.append("core build")
		if it.rarity == "mythic" and finished == 0:
			score += 0.3
			why.append("mythic first")
		if it.rarity == "boots" and finished >= 1:
			score += 0.35 + 0.15 * finished
			why.append("boots")
		elif it.rarity == "boots" and finished == 0:
			score -= 0.2
		if _grievous.has(id) and not has_grievous and not view.heal.is_empty() and finished >= 1:
			score += 0.25 + 0.1 * view.heal.size()
			why.append("anti-heal vs %s" % ", ".join(view.heal.slice(0, 2)))
		if def_value > value * 0.35:
			if float(view.magic) > 0.6 and it.stats.has("magic_resist"):
				why.append("vs magic damage")
			elif float(view.magic) < 0.4 and it.stats.has("armor"):
				why.append("vs physical damage")
		if float(view.tanky) > 0.4 and (it.stats.has("armor_pen") or it.stats.has("magic_pen_percent")):
			why.append("vs tanky enemies")
		if why.is_empty() and biggest != "":
			why.append(biggest.replace("_", " ").replace("bonus ", ""))
		out.append({"id": id, "score": score, "why": ", ".join(why)})
	out.sort_custom(func(a, b): return a.score > b.score)
	return out.slice(0, count)


## Shop-only groups: a jungle start for Smite, followed by ranked alternatives in threes.
static func shop_groups(ch: Champion) -> Array:
	if ch == null or ch.world == null:
		return []
	var groups: Array = []
	if ch.summoners.has("smite") and not JUNGLE_PETS.any(func(id): return ch.has_item(id)):
		var pets := JUNGLE_PETS.duplicate()
		if class_of(ch.def) in ["tank", "bruiser"]:
			pets = ["mosstomper_seedling", "gustwalker_hatchling", "scorchclaw_pup"]
		elif class_of(ch.def) == "marksman":
			pets = ["scorchclaw_pup", "gustwalker_hatchling", "mosstomper_seedling"]
		var choices := []
		for id in pets:
			if Game.items.has(id) and Game.items[id].buyable \
					and ch.purchase_rules_error(id, ch.price_for(id).uses).is_empty():
				choices.append({"id": id, "why": "jungle companion for Smite"})
		if not choices.is_empty():
			groups.append({"title": "Jungle start", "items": choices})
	elif not ch.summoners.has("smite") and ch.count_items("") == 0:
		var starters := ["dorans_blade", "dorans_shield", "long_sword"]
		if profile(ch.def) in ["mage", "assassin_ap", "bruiser_ap", "support"]:
			starters = ["dorans_ring", "dark_seal", "corrupting_potion"]
		elif class_of(ch.def) == "tank":
			starters = ["dorans_shield", "dorans_blade", "ruby_crystal"]
		var choices := []
		for id in starters:
			if Game.items.has(id) and Game.items[id].buyable:
				choices.append({"id": id, "why": "starting item for your class"})
		if not choices.is_empty():
			groups.append({"title": "Starting items", "items": choices})
	var ranked := suggest(ch, 9)
	for i in range(0, ranked.size(), 3):
		var titles := ["Top choices", "More choices", "Other options"]
		groups.append({"title": titles[i / 3], "items": ranked.slice(i, i + 3)})
	return groups
