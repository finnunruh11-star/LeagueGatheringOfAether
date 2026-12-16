class_name LobbyHandicaps
extends RefCounted

const SAFE_MAX := 1.0e12
const STATS := ["max_hp", "max_mana", "hp_regen", "mana_regen", "attack_damage", "ability_power",
	"armor", "magic_resist", "ability_haste", "attack_range", "move_speed", "bonus_attack_speed",
	"crit_chance", "crit_damage", "lethality", "armor_pen", "magic_pen", "magic_pen_percent",
	"lifesteal", "omnivamp", "tenacity", "slow_resist", "heal_power", "summoner_haste", "item_haste", "ultimate_haste", "vision"]
const SCALARS := ["damage_percent", "gold_percent", "start_gold"]


static func error(value) -> String:
	if not value is Dictionary:
		return "Bonuses must be a positive-stat selection."
	for key in value:
		if key not in SCALARS and key != "stats":
			return "Unknown bonus: " + str(key)
	for key in SCALARS:
		if not _safe(value.get(key, 0.0)):
			return "Bonuses must be non-negative, finite and safe for network calculations (up to 10^12)."
	var stats = value.get("stats", {})
	if not stats is Dictionary:
		return "Flat stats must be a dictionary."
	for key in stats:
		if key not in STATS or not _safe(stats[key]):
			return "Invalid positive stat: " + str(key)
	return ""


static func _safe(value) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) >= 0.0 and float(value) <= SAFE_MAX


static func canonical(value: Dictionary) -> Dictionary:
	var out := {"damage_percent": float(value.get("damage_percent", 0.0)),
		"gold_percent": float(value.get("gold_percent", 0.0)), "start_gold": float(value.get("start_gold", 0.0)), "stats": {}}
	for key in value.get("stats", {}):
		if float(value.stats[key]) > 0.0:
			out.stats[key] = float(value.stats[key])
	return out


static func active(value: Dictionary) -> bool:
	for key in SCALARS:
		if float(value.get(key, 0.0)) > 0.0:
			return true
	return not value.get("stats", {}).is_empty()


static func can_edit(player: int, requester: int, host_only: bool) -> bool:
	return requester == 1 or (player == requester and not host_only)


static func summary(value: Dictionary) -> String:
	var lines := []
	for pair in [["damage_percent", "damage dealt", "%"], ["gold_percent", "gold gained", "%"], ["start_gold", "starting gold", ""]]:
		var amount := float(value.get(pair[0], 0.0))
		if amount > 0.0:
			lines.append("+%s%s %s" % [ItemUI._fmt(amount), pair[2], pair[1]])
	for key in value.get("stats", {}):
		lines.append(ItemUI.stat_line(key, value.stats[key]))
	return "\n".join(lines) if not lines.is_empty() else "No bonuses"
