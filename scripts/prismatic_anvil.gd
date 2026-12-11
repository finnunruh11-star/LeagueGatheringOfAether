class_name PrismaticAnvil
extends RefCounted

const ID := "prismatic_item_anvil"


static func pool(c: Champion, excluded: Array = []) -> Array:
	var out := []
	for id in Game.items:
		var it: Dictionary = Game.items[id]
		if it.rarity != "prismatic" or excluded.has(id) or c.has_item(id):
			continue
		if not c.uses_mana() and float(it.stats.get("max_mana", 0.0)) > 0.0:
			continue
		var rules := c.purchase_rules_error(id, [])
		if rules.is_empty() or rules == "Your inventory is full" or rules.begins_with("One item slot"):
			out.append(id)
	return out


static func draw(c: Champion, count: int, excluded: Array = []) -> Array:
	var candidates := pool(c, excluded)
	var out := []
	var wants: Dictionary = ItemAdvisor.WANTS.get(ItemAdvisor.profile(c.def), ItemAdvisor.WANTS.bruiser)
	while out.size() < count and not candidates.is_empty():
		var weights := []
		var total := 0.0
		for id in candidates:
			var weight := 1.0
			for key in Game.items[id].stats:
				var value = Game.items[id].stats[key]
				if value is float or value is int:
					weight += float(value) * float(ItemAdvisor.GOLD.get(key, 0.0)) * float(wants.get(key, 0.1)) / 2000.0
			weights.append(maxf(0.1, weight))
			total += weights[-1]
		var roll := randf() * total
		var selected := candidates.size() - 1
		for i in weights.size():
			roll -= weights[i]
			if roll <= 0.0:
				selected = i
				break
		out.append(candidates.pop_at(selected))
	return out


static func open(c: Champion) -> void:
	c.anvil_serial += 1
	c.anvil_offers = draw(c, 3)
	c.anvil_seen = c.anvil_offers.duplicate()
	c.anvil_rerolled = [false, false, false]
	c.shop_undo.clear()
	c.world.sync_shop_state(c)


static func command(c: Champion, cmd: String, args: Array) -> String:
	if args.size() != 3 or not args[0] is int or not args[1] is int or not args[2] is String:
		return "Invalid Prismatic selection."
	var slot: int = args[1]
	if args[0] != c.anvil_serial or slot < 0 or slot >= c.anvil_offers.size() or args[2] != c.anvil_offers[slot]:
		return "That Prismatic offer is no longer available."
	if not c.can_shop(): return c.shop_closed_reason()
	if cmd == "prismatic_pick":
		if c.has_item(args[2]): return "You already own that Prismatic item."
		var rules := c.purchase_rules_error(args[2], [], true)
		if not rules.is_empty(): return rules
		c.items[c._free_slot()] = c.new_instance(args[2])
		c.anvil_offers.clear()
		c.anvil_rerolled.clear()
		c.shop_undo.clear()
		c._items_changed()
		c.world.fx("buy", {"v": c.net_id, "i": args[2]})
	else:
		if c.anvil_rerolled[slot]: return "That offer has already been refreshed."
		var next := draw(c, 1, c.anvil_seen)
		if next.is_empty(): return "No other eligible Prismatic items remain."
		c.anvil_offers[slot] = next[0]
		c.anvil_seen.append(next[0])
		c.anvil_rerolled[slot] = true
	c.world.sync_shop_state(c)
	return ""
