class_name Content
extends RefCounted
## Loads characters and maps from plain folders (characters/, maps/) next to the
## project or the exported executable. Files are read as raw bytes, so the exact
## same code builds characters that a client received from the host.

const ALLOWED_EXT := ["json", "png", "jpg", "jpeg", "webp", "svg", "bmp", "wav", "ogg", "txt"]
const MAX_FILE_BYTES := 8 * 1024 * 1024
const SLOTS := ["q", "w", "e", "r"]
const BASE_RADIUS := 24.0
const CHAMPION_PATH_RADIUS := 35.0
const CHAMPION_GAMEPLAY_RADIUS := 65.0
const CHAMPION_SELECTION_RADIUS := 100.0
const CHAMPION_ART_HEIGHT := 100.0

## Every stat a unit can have. Percent-style stats are fractions (0.3 = 30%).
## Regen values are per second.
const DEFAULT_STATS := {
	"max_hp": 650.0,
	"hp_regen": 1.5,
	"hp_regen_percent": 0.0,     # bonus % of base health regen
	"max_mana": 0.0,             # 0 = manaless (abilities are free)
	"mana_regen": 0.0,
	"mana_regen_percent": 0.0,   # bonus % of base mana regen
	"move_speed": 330.0,         # flat
	"move_speed_bonus": 0.0,     # percent bonus
	"attack_damage": 60.0,
	"ability_power": 0.0,
	"attack_speed": 0.8,         # base attacks per second
	"bonus_attack_speed": 0.0,   # percent bonus; final = attack_speed * (1 + bonus)
	"attack_speed_cap": 2.5,
	"attack_range": 125.0,
	"armor": 20.0,
	"magic_resist": 30.0,
	"crit_chance": 0.0,
	"crit_damage": 1.75,
	"ability_haste": 0.0,
	"lethality": 0.0,            # flat armor pen (scales 60%..100% with your level)
	"armor_pen": 0.0,            # percent armor pen
	"magic_pen": 0.0,            # flat magic pen
	"magic_pen_percent": 0.0,
	"lifesteal": 0.0,            # heals % of basic attack / on-hit damage
	"omnivamp": 0.0,             # heals % of all damage
	"heal_power": 0.0,           # heal & shield power of heals/shields you give
	"heal_received": 0.0,        # bonus healing & shielding you receive
	"heal_to_bond": 0.0,         # fraction of healing received that becomes Bond of Life instead (no HP restored)
	"tenacity": 0.0,             # shortens stuns/roots/silences/slows
	"slow_resist": 0.0,
	"vision": 1350.0,            # sight radius (fog of war)
	"size": 1.0,
	"damage_mult": 1.0,
	"structure_damage_mult": 1.0,
	"damage_taken_mult": 1.0,
	"cooldown_mult": 1.0,
	"summoner_haste": 0.0,       # shortens summoner spell cooldowns like ability haste
	"item_haste": 0.0,
	"ghost": 0.0,                # > 0: walks through other units (Ghost)
}

const DEFAULT_PER_LEVEL := {"max_hp": 100.0, "attack_damage": 3.5, "armor": 2.0, "magic_resist": 1.0, "hp_regen": 0.12,
	"ability_power": 8.0, "bonus_attack_speed": 0.025}

const EFFECT_TYPES := [
	"damage", "heal", "shield", "stun", "root", "silence", "slow", "dot", "hot", "buff",
	"invulnerable", "cleanse", "knockback", "pull", "dash", "teleport", "blink", "swap",
	"projectile", "area", "beam", "zone", "trap", "summon", "delay", "repeat", "random",
	"cooldown", "text", "sound",
	"mana", "gold", "mark", "remove", "counter", "stasis", "stealth", "spellshield", "grievous",
	"untargetable", "modify_damage", "transform", "vfx", "attack_reset", "item_cooldown",
	"shield_break", "fire_event", "passive_cooldown", "reveal", "level_up", "xp", "bond_of_life",
	"empower_point",
	"tether", "taunt", "guard", "disarm",
	"busy", "camera", "animation", "no_summoners", "sight", "pin",
]
const NESTED_KEYS := ["effects", "on_hit", "on_end", "on_expire", "on_death", "options", "on_complete", "on_break", "on_wall"]
## Optional basic-attack keys evaluated when the attack happens (numbers or expressions).
const ATTACK_EXTRA_KEYS := ["damage", "damage_type", "pierce", "pierce_range", "pierce_width", "pierce_silent", "leap", "leap_speed"]
## Optional basic-attack keys for how an attack feels (plain values, see MODDING.md "How a basic attack feels").
const ATTACK_FEEL_KEYS := ["windup_ratio", "lunge", "hitstop", "knock", "impact", "punch"]
const ITEM_RARITIES := ["basic", "epic", "legendary", "mythic", "boots", "starter", "consumable", "jungle", "transform"]


static func root_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://")
	return OS.get_executable_path().get_base_dir() + "/"


static func characters_dir() -> String:
	return root_dir() + "characters"


static func maps_dir() -> String:
	return root_dir() + "maps"


static func items_dir() -> String:
	return root_dir() + "items"


static func summoners_dir() -> String:
	return root_dir() + "summoners"


# ---------------------------------------------------------------- reading ---

static func read_character_packs(errors: PackedStringArray) -> Dictionary:
	var out := {}
	var base := characters_dir()
	var dir := DirAccess.open(base)
	if dir == null:
		errors.append("Characters folder not found: " + base)
		return out
	for sub in dir.get_directories():
		if sub.begins_with(".") or sub.begins_with("_"):
			continue
		var path := base + "/" + sub
		if not FileAccess.file_exists(path + "/character.json"):
			errors.append("%s: missing character.json" % sub)
			continue
		var files := {}
		_collect(path, "", files, errors, sub)
		out[sub] = {"id": sub, "files": files}
	return out


static func _collect(abs_dir: String, rel: String, files: Dictionary, errors: PackedStringArray, label: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		if not ALLOWED_EXT.has(f.get_extension().to_lower()):
			continue
		var bytes := FileAccess.get_file_as_bytes(abs_dir + "/" + f)
		if bytes.size() > MAX_FILE_BYTES:
			errors.append("%s/%s%s: file too big (max 8 MB)" % [label, rel, f])
			continue
		files[rel + f] = bytes
	for sub in d.get_directories():
		if not sub.begins_with("."):
			_collect(abs_dir + "/" + sub, rel + sub + "/", files, errors, label)


static func read_maps(errors: PackedStringArray) -> Dictionary:
	var out := {}
	var base := maps_dir()
	var d := DirAccess.open(base)
	if d == null:
		errors.append("Maps folder not found: " + base)
		return out
	for f in d.get_files():
		if f.get_extension().to_lower() != "json":
			continue
		var m = parse_json(FileAccess.get_file_as_bytes(base + "/" + f), "maps/" + f, errors)
		if m is Dictionary:
			out[f.get_basename()] = m
	return out


## All files of the items/ folder (json + images) as one pack, sent to clients like characters.
static func read_item_pack(errors: PackedStringArray) -> Dictionary:
	var files := {}
	if DirAccess.dir_exists_absolute(items_dir()):
		_collect(items_dir(), "", files, errors, "items")
	return {"id": "items", "files": files}


static func build_items(pack: Dictionary, errors: PackedStringArray) -> Dictionary:
	var out := {}
	var holder := {"id": "items", "pack": pack, "textures": {}}
	for f in pack.files:
		if f.get_extension().to_lower() != "json" or f.get_file().begins_with("_"):
			continue
		var raw = parse_json(pack.files[f], "items/" + f, errors)
		if not (raw is Dictionary):
			continue
		var id := str(f.get_file().get_basename())
		var it := _item(id, raw, holder, errors)
		if not it.is_empty():
			out[id] = it
	for id in out:
		for c in out[id].from:
			if not out.has(c):
				errors.append("items/%s.json: component '%s' does not exist" % [id, c])
		out[id].from = out[id].from.filter(func(c): return out.has(c))
		if out[id].get("transform_into", "") != "" and not out.has(out[id].transform_into):
			errors.append("items/%s.json: transform target '%s' does not exist" % [id, out[id].transform_into])
	# Which items each item builds into (for the shop's recipe view).
	for id in out:
		out[id].into = []
	for id in out:
		for c in out[id].from:
			if not out[c].into.has(id):
				out[c].into.append(id)
	return out


static func _item(id: String, raw: Dictionary, holder: Dictionary, errors: PackedStringArray) -> Dictionary:
	var where := "items/%s.json" % id
	var it := {"id": id}
	it.name = str(raw.get("name", id.capitalize()))
	it.cost = int(raw.get("cost", 0))
	it.from = []
	var fr = raw.get("from", [])
	if fr is Array:
		for c in fr:
			it.from.append(str(c))
	it.rarity = str(raw.get("rarity", "legendary"))
	if not ITEM_RARITIES.has(it.rarity):
		errors.append("%s: unknown rarity '%s'" % [where, it.rarity])
	it.tags = raw.get("tags", []) if raw.get("tags") is Array else []
	it.description = str(raw.get("description", ""))
	it.groups = []
	var g = raw.get("group", [])
	if g is String and g != "":
		it.groups.append(g)
	elif g is Array:
		for x in g:
			it.groups.append(str(x))
	it.limit = int(raw.get("limit", 1 if it.rarity in ["legendary", "mythic", "boots", "jungle"] else 0))
	it.stack = maxi(int(raw.get("stack", 1)), 1)
	it.charges = maxi(int(raw.get("charges", 0)), 0)
	it.refill = bool(raw.get("refill", it.charges > 0))
	it.min_level = int(raw.get("min_level", 0))
	it.display = raw.get("display") if raw.get("display") is String or raw.get("display") is float or raw.get("display") is int else null
	it.consumable = bool(raw.get("consumable", it.rarity == "consumable"))
	it.buyable = bool(raw.get("buyable", it.rarity != "transform"))
	it.transform_into = str(raw.get("transform_into", ""))
	it.color = parse_color(raw.get("color"), _item_color(it))
	it.short = str(raw.get("short", _abbrev(it.name)))
	it.glyph = str(raw.get("glyph", ""))
	it.badge = raw.has("short") and not raw.has("glyph")
	it.stats = {}
	it.stats_mult = {}
	it.mythic_stats = {}
	it.dynamic = false
	for pair in [["stats", it.stats], ["stats_mult", it.stats_mult], ["mythic_stats", it.mythic_stats]]:
		var src = raw.get(pair[0], {})
		if not (src is Dictionary):
			continue
		for k in src:
			var v = src[k]
			if v is float or v is int:
				pair[1][k] = float(v)
			elif v is String:
				pair[1][k] = v
				it.dynamic = true
			else:
				errors.append("%s: %s.%s must be a number or an expression" % [where, pair[0], k])
	it.passives = []
	var ps = raw.get("passives", [])
	if ps is Dictionary:
		ps = [ps]
	if ps is Array:
		for p in ps:
			if p is Dictionary:
				it.passives.append(p)
				_validate(p.get("effects", []), "%s passive '%s'" % [where, p.get("name", "?")], errors)
	it.active = null
	var a = raw.get("active")
	if a is Dictionary:
		var ab := _ability(a, "item", {"id": id, "pack": holder.pack, "textures": holder.textures}, errors)
		ab.cooldown = a.get("cooldown", 60.0)
		ab.consume = bool(a.get("consume", it.consumable))
		it.active = ab
	it.icon = texture(holder, raw.icon) if raw.has("icon") else null
	return it


## All files of the summoners/ folder, sent to clients like the items.
static func read_summoner_pack(errors: PackedStringArray) -> Dictionary:
	var files := {}
	if DirAccess.dir_exists_absolute(summoners_dir()):
		_collect(summoners_dir(), "", files, errors, "summoners")
	return {"id": "summoners", "files": files}


## Summoner spells: one json per spell. The spell itself is an ability (targeting, range,
## cooldown, effects...), plus an optional `recast` ability usable while you have its `status`.
static func build_summoners(pack: Dictionary, errors: PackedStringArray) -> Dictionary:
	var out := {}
	var holder := {"id": "summoners", "pack": pack, "textures": {}}
	for f in pack.files:
		if f.get_extension().to_lower() != "json" or f.get_file().begins_with("_"):
			continue
		var raw = parse_json(pack.files[f], "summoners/" + f, errors)
		if not (raw is Dictionary):
			continue
		var id := str(f.get_file().get_basename())
		var where := "summoners/%s.json" % id
		var a: Dictionary = raw.duplicate(true)
		a.erase("recast")
		var sp := {"id": id}
		sp.name = str(raw.get("name", id.capitalize()))
		sp.description = str(raw.get("description", ""))
		sp.color = parse_color(raw.get("color"), hash_color(id))
		sp.short = str(raw.get("short", _abbrev(sp.name)))
		sp.glyph = str(raw.get("glyph", ""))   # drawn picture (see ItemGlyphs) when there is no icon
		sp.icon = texture(holder, raw.icon) if raw.has("icon") else null
		sp.bot = str(raw.get("bot", ""))
		sp.active = _ability(a, "summoner", {"id": "summoners/" + id, "pack": pack, "textures": holder.textures}, errors)
		sp.active.cooldown = raw.get("cooldown", 300.0)
		sp.recast = null
		if raw.get("recast") is Dictionary:
			var rc := _ability(raw.recast, "summoner", {"id": "summoners/" + id, "pack": pack, "textures": holder.textures}, errors)
			rc.cooldown = raw.recast.get("cooldown", 0.0)
			rc.status = str(raw.recast.get("status", ""))
			if rc.status == "":
				errors.append("%s: the recast needs a \"status\" (it can be cast while you have that status)" % where)
			sp.recast = rc
		elif raw.has("recast"):
			errors.append("%s: \"recast\" must be an ability { ... }" % where)
		out[id] = sp
	return out


static func _item_color(it: Dictionary) -> Color:
	var tags: Array = it.tags
	if tags.has("SpellDamage"):
		return Color(0.55, 0.45, 1.0)
	if tags.has("CriticalStrike") or tags.has("AttackSpeed"):
		return Color(1.0, 0.78, 0.3)
	if tags.has("Damage"):
		return Color(1.0, 0.45, 0.3)
	if tags.has("Armor") or tags.has("SpellBlock"):
		return Color(0.55, 0.8, 0.95)
	if tags.has("Health"):
		return Color(0.45, 0.9, 0.45)
	if tags.has("ManaRegen") or tags.has("Mana"):
		return Color(0.35, 0.6, 1.0)
	return Color(0.75, 0.75, 0.8)


static func _abbrev(n: String) -> String:
	var out := ""
	for w in n.replace("'", "").replace("-", " ").split(" ", false):
		if w.to_lower() in ["of", "the", "s"]:
			continue
		out += w.substr(0, 1).to_upper()
	return out.substr(0, 3)


## Parses JSON with readable errors. Lines starting with // are treated as comments.
static func parse_json(bytes, label: String, errors: PackedStringArray):
	if bytes == null or (bytes is PackedByteArray and bytes.is_empty()):
		errors.append(label + ": file not found or empty")
		return null
	var text: String = bytes.get_string_from_utf8() if bytes is PackedByteArray else str(bytes)
	var lines := text.split("\n")
	for i in lines.size():
		if lines[i].strip_edges().begins_with("//"):
			lines[i] = ""
	var j := JSON.new()
	if j.parse("\n".join(lines)) != OK:
		errors.append("%s: JSON error on line %d: %s" % [label, j.get_error_line(), j.get_error_message()])
		return null
	return j.data


# --------------------------------------------------------------- building ---

static func build_character(pack: Dictionary, errors: PackedStringArray):
	var id: String = pack.id
	var files: Dictionary = pack.files
	var raw = parse_json(files.get("character.json"), id + "/character.json", errors)
	if not (raw is Dictionary):
		if raw != null:
			errors.append(id + "/character.json: top level must be an object { ... }")
		return null
	var def := {"id": id, "pack": pack, "textures": {}}
	def.name = str(raw.get("name", id.capitalize()))
	def.title = str(raw.get("title", ""))
	def.description = str(raw.get("description", ""))
	def.color = parse_color(raw.get("color"), hash_color(id))
	def.gameplay_radius = clampf(_n(raw.get("gameplay_radius"), CHAMPION_GAMEPLAY_RADIUS), 1.0, 200.0)
	def.pathing_radius = clampf(_n(raw.get("pathing_radius"), CHAMPION_PATH_RADIUS), 1.0, 200.0)
	def.selection_radius = clampf(_n(raw.get("selection_radius"), CHAMPION_SELECTION_RADIUS), 1.0, 200.0)

	var stats := DEFAULT_STATS.duplicate()
	var rs = raw.get("stats", {})
	if rs is Dictionary:
		for k in rs:
			if rs[k] is float or rs[k] is int:
				stats[k] = float(rs[k])
			else:
				errors.append("%s: stat '%s' must be a number" % [id, k])
	def.stats = stats

	var per_level := DEFAULT_PER_LEVEL.duplicate()
	var pl = raw.get("per_level", {})
	if pl is Dictionary:
		for k in pl:
			per_level[k] = float(pl[k])
	def.per_level = per_level

	var atk = raw.get("attack", {})
	if not (atk is Dictionary):
		atk = {}
	var ranged := bool(atk.get("ranged", stats.attack_range > 200.0))
	def.attack = {
		"ranged": ranged,
		"speed": float(atk.get("projectile_speed", 1100.0)),
		"color": parse_color(atk.get("projectile_color"), def.color.lightened(0.3)),
		"size": float(atk.get("projectile_size", 7.0)),
		"sprite": str(atk.get("projectile_sprite", "")),
		"hit_vfx": str(atk.get("hit_vfx", "")),
		"on_hit": atk.get("on_hit", []),
		"char": id,
	}
	for k in ATTACK_EXTRA_KEYS:
		if atk.has(k):
			def.attack[k] = atk[k]
	_attack_feel(atk, def.attack, id, errors)
	_validate(def.attack.on_hit, id + " attack.on_hit", errors)

	var passive = raw.get("passive", null)
	if passive is Dictionary:
		var p := {
			"name": str(passive.get("name", "Passive")),
			"description": str(passive.get("description", "")),
			"short_description": str(passive.get("short_description", passive.get("description", ""))),
			"triggers": [],
			"icon": null,
			"display": passive.get("display"),
		}
		var trig = passive.get("triggers", [])
		if trig is Dictionary:
			trig = [trig]
		if trig is Array:
			for t in trig:
				if t is Dictionary:
					p.triggers.append(t)
					_validate(t.get("effects", []), "%s passive (%s)" % [id, t.get("on", "?")], errors)
		if passive.has("icon"):
			p.icon = texture(def, passive.icon)
		def.passive = p
	else:
		def.passive = {"name": "No passive", "description": "", "short_description": "", "triggers": [], "icon": null}

	def.abilities = {}
	var abilities = raw.get("abilities", {})
	if not (abilities is Dictionary):
		abilities = {}
	for slot in SLOTS:
		var a = abilities.get(slot)
		if a is String:
			var fname := "abilities/%s.json" % a
			a = parse_json(files.get(fname), id + "/" + fname, errors)
		if a is Dictionary:
			def.abilities[slot] = _ability(a, slot, def, errors)

	# Engine rules for characters with a kit (see Kits, e.g. AvaKit): read by the kit, ignored otherwise.
	def.rules = raw.get("rules", {}) if raw.get("rules") is Dictionary else {}
	def.portrait = texture(def, raw.get("portrait", "portrait.png"), true)
	var sprite_spec = raw.get("sprite")
	# "sprite": "sprite.json" keeps the sprite block in its own file (written by a render pipeline).
	if sprite_spec is String and sprite_spec.get_extension().to_lower() == "json":
		sprite_spec = parse_json(files.get(sprite_spec), id + "/" + sprite_spec, errors)
	def.sprite = _sprite(sprite_spec, def, errors)
	# Sprites for a character's summons (looked up by Content.summon_sprite).
	def.summon_sprites = {}
	var ss = raw.get("summon_sprites", {})
	if ss is Dictionary:
		for k in ss:
			var info = _sprite(ss[k], def, errors)
			if info != null:
				def.summon_sprites[str(k)] = info
	return def


## The attack "feel" keys (plain values): windup_ratio (share of the attack period spent winding up),
## lunge (a number, or {max, max_vertical, bite}: the sprite leans toward the target so the weapon meets it),
## hitstop (s both sprites freeze on a hit), knock (px the victim's sprite is shoved), impact (vfx style
## at the contact point, e.g. "contact") and punch (px the attacker's camera is punched toward the hit).
static func _attack_feel(raw: Dictionary, out: Dictionary, id: String, errors: PackedStringArray) -> void:
	for k in ["windup_ratio", "hitstop", "knock", "punch"]:
		if raw.has(k):
			if raw[k] is float or raw[k] is int:
				out[k] = maxf(float(raw[k]), 0.0)
			else:
				errors.append("%s attack.%s: must be a number" % [id, k])
	if out.has("windup_ratio"):
		out.windup_ratio = clampf(float(out.windup_ratio), 0.05, 0.9)
	if raw.has("impact"):
		out.impact = str(raw.impact)
	var l = raw.get("lunge")
	if l is float or l is int:
		out.lunge = {"max": maxf(float(l), 0.0), "max_vertical": maxf(float(l), 0.0), "bite": 10.0}
	elif l is Dictionary:
		var mx := maxf(float(l.get("max", 40.0)), 0.0)
		out.lunge = {"max": mx, "max_vertical": maxf(float(l.get("max_vertical", mx)), 0.0), "bite": float(l.get("bite", 10.0))}
	elif l != null:
		errors.append("%s attack.lunge: a number or {max, max_vertical, bite}" % id)


## A buff's "attack" override: the basic-attack keys it sets (same names as a character's
## "attack"), converted to the attack's internal form. Keys it doesn't set keep the unit's own.
static func attack_override(raw: Dictionary, char_id: String) -> Dictionary:
	var out := {}
	for k in raw:
		var v = raw[k]
		match str(k):
			"ranged":
				out.ranged = bool(v)
			"projectile_speed":
				out.speed = float(v)
			"projectile_color":
				out.color = parse_color(v, Color.WHITE)
			"projectile_size":
				out.size = float(v)
			"projectile_sprite":
				out.sprite = str(v)
				out.char = char_id
			"hit_vfx":
				out.hit_vfx = str(v)
			"on_hit":
				out.on_hit = v if v is Array else [v]
			_:
				if str(k) in ATTACK_EXTRA_KEYS:
					out[str(k)] = v
	_attack_feel(raw, out, char_id, PackedStringArray())
	return out


static func _ability(a: Dictionary, slot: String, def: Dictionary, errors: PackedStringArray) -> Dictionary:
	var ab := a.duplicate(true)
	ab.slot = slot
	ab.name = str(a.get("name", slot.to_upper()))
	ab.description = str(a.get("description", ""))
	ab.short_description = str(a.get("short_description", a.get("short", ab.description)))
	ab.cooldown = a.get("cooldown", 6.0)
	ab.targeting = str(a.get("targeting", "direction"))
	ab.range = a.get("range", 700.0)
	ab.cast_time = a.get("cast_time", 0.0)
	ab.cost = a.get("cost", 0.0)
	ab.cost_type = str(a.get("cost_type", "mana"))
	ab.max_rank = int(a.get("max_rank", 3 if slot == "r" else 5))
	var ul = a.get("unlock_levels", [6, 11, 16] if slot == "r" else [1, 3, 5, 7, 9])
	ab.unlock_levels = ul if ul is Array else [1, 3, 5, 7, 9]
	# Abilities without any per-rank values get stronger automatically with rank.
	ab.auto_rank = bool(a.get("auto_rank", not _has_rank_values(a)))
	var effects = a.get("effects", [])
	if effects is Dictionary:
		effects = [effects]
	ab.effects = effects
	ab.icon = texture(def, a.icon) if a.has("icon") else null
	if not ab.targeting in ["direction", "point", "self", "unit", "ally", "champion", "vector"]:
		errors.append("%s %s: unknown targeting '%s' (use direction, point, self, unit, ally, champion or vector)" % [def.id, slot, ab.targeting])
	_validate(effects, "%s %s (%s)" % [def.id, slot.to_upper(), ab.name], errors)
	if a.has("start_effects"):
		var se = a.start_effects
		ab.start_effects = se if se is Array else [se]
		_validate(ab.start_effects, "%s %s (%s) start_effects" % [def.id, slot.to_upper(), ab.name], errors)
	# Indicator hint: radius of the first area/zone effect, if any. An "indicator" object overrides the
	# guess (abilities made of kit effects): {"shape": "line" / "cone" / "circle" / "self" / "dash", "radius", ...}.
	ab.indicator_radius = _find_radius(effects)
	ab.indicator = a.indicator.duplicate(true) if a.get("indicator") is Dictionary else _indicator(effects)
	# Cast out of range: targeted spells and ground-targeted areas walk into range first; skillshots
	# and spells that move the caster (dashes, blinks) go off right away, clamped to their range.
	ab.approach = bool(a.get("approach", ab.targeting in ["unit", "ally", "champion"] or (ab.targeting == "point" and not _moves_caster(effects))))
	# A recast is a second ability on the same slot, usable for a while after casting this one.
	# A list of recasts is a chain: each recast casts the next entry (Link's three-strike Q).
	ab.erase("recast")
	if a.get("recast") is Dictionary and slot in SLOTS:
		var rc := _ability(a.recast, slot, def, errors)
		rc.erase("recast")
		rc.cooldown = a.recast.get("cooldown", 0.5)
		if not a.recast.has("auto_rank"):
			rc.auto_rank = ab.auto_rank
		ab.recast = rc
	elif a.get("recast") is Array and not a.recast.is_empty() and slot in SLOTS:
		var chain := []
		for entry in a.recast:
			if not (entry is Dictionary):
				errors.append("%s %s: every entry of a \"recast\" list must be an ability { ... }" % [def.id, slot])
				continue
			var rc := _ability(entry, slot, def, errors)
			rc.erase("recast")
			rc.cooldown = entry.get("cooldown", 0.5)
			if not entry.has("auto_rank"):
				rc.auto_rank = ab.auto_rank
			chain.append(rc)
		if not chain.is_empty():
			ab.recast = chain[0]
			ab.recast_chain = chain
	elif a.has("recast"):
		errors.append("%s %s: \"recast\" must be an ability { ... } (or a list of them) on q, w, e or r" % [def.id, slot])
	# An empowered version: the same ability with the keys listed under "empowered" replaced.
	ab.erase("empowered")
	if a.get("empowered") is Dictionary and slot in SLOTS:
		var merged := a.duplicate(true)
		merged.erase("empowered")
		merged.merge(a.empowered.duplicate(true), true)
		ab.empowered = _ability(merged, slot, def, errors)
	elif a.has("empowered"):
		errors.append("%s %s: \"empowered\" must be an object { ... } on q, w, e or r" % [def.id, slot])
	# Named variants: the same ability with the listed keys replaced. A character kit's
	# "ability_variant" hook picks one (Sniff's Red and Black versions).
	ab.erase("variants")
	if a.get("variants") is Dictionary and slot in SLOTS:
		var vs := {}
		for vname in a.variants:
			var vd = a.variants[vname]
			if not (vd is Dictionary):
				errors.append("%s %s: variant \"%s\" must be an object { ... }" % [def.id, slot, vname])
				continue
			var mv := a.duplicate(true)
			mv.erase("variants")
			mv.erase("empowered")
			mv.merge(vd.duplicate(true), true)
			vs[str(vname)] = _ability(mv, slot, def, errors)
		ab.variants = vs
	elif a.has("variants"):
		errors.append("%s %s: \"variants\" must be an object {\"name\": { ... }} on q, w, e or r" % [def.id, slot])
	return ab


## True if an ability list moves its caster (dash, blink/teleport, swap), also inside delays/repeats.
static func _moves_caster(list) -> bool:
	if not (list is Array):
		return false
	for e in list:
		if not (e is Dictionary):
			continue
		if str(e.get("type", "")) in ["dash", "teleport", "blink", "swap"] and str(e.get("target", "self")) in ["self", "caster"]:
			return true
		if str(e.get("type", "")) in ["delay", "repeat"] and _moves_caster(e.get("effects")):
			return true
	return false


## True if an ability uses per-rank arrays ([60, 90, 120, ...]) or the `rank` variable anywhere.
static func _has_rank_values(v) -> bool:
	if v is Dictionary:
		for k in v:
			if k in ["color", "offset", "unlock_levels", "short_description"]:
				continue
			if _has_rank_values(v[k]):
				return true
	elif v is Array:
		if not v.is_empty() and (v[0] is float or v[0] is int):
			return true
		for x in v:
			if _has_rank_values(x):
				return true
	elif v is String:
		return v.contains("rank")
	return false


## Describes how to draw the aiming indicator, from the ability's first effect.
static func _indicator(list) -> Dictionary:
	if not (list is Array):
		return {}
	for e in list:
		if not (e is Dictionary):
			continue
		match str(e.get("type", "")):
			"projectile":
				var count := int(_n(e.get("count"), 1.0))
				return {"shape": "line", "width": _n(e.get("hit_radius", e.get("radius")), 12.0) * 2.0, "count": count,
					"spread": _n(e.get("spread"), 0.0 if count == 1 else 30.0)}
			"beam":
				return {"shape": "line", "width": _n(e.get("width"), 70.0), "count": 1, "spread": 0.0}
			"dash":
				return {"shape": "dash", "length": e.get("distance", 350.0), "radius": _find_radius(e.get("on_end")),
					"full": str(e.get("to", "aim")) == "direction"}
			"area":
				var r := _n(e.get("radius"), 150.0) + _n(e.get("scatter"), 0.0)
				if _n(e.get("angle"), 360.0) < 359.0:
					return {"shape": "cone", "radius": r, "angle": _n(e.get("angle"), 90.0), "inner": _n(e.get("inner_radius"), 0.0)}
				return {"shape": "self" if str(e.get("at", "pos")) == "self" else "circle", "radius": r}
			"zone", "trap":
				return {"shape": "circle", "radius": _n(e.get("radius"), 150.0)}
			"teleport", "blink":
				return {"shape": "circle", "radius": 30.0}
			"repeat", "delay":
				var inner := _indicator(e.get("effects"))
				if not inner.is_empty():
					return inner
	return {}


static func _n(v, def: float) -> float:
	if v is Array and not v.is_empty():
		v = v[v.size() - 1]
	return float(v) if v is float or v is int else def


static func _find_radius(list) -> float:
	if not (list is Array):
		return 0.0
	for e in list:
		if e is Dictionary:
			if e.get("type") in ["area", "zone", "trap"] and _n(e.get("radius"), 0.0) > 0.0:
				return _n(e.get("radius"), 0.0)
			for k in ["effects", "on_end"]:
				var r := _find_radius(e.get(k))
				if r > 0.0:
					return r
	return 0.0


static func _validate(list, where: String, errors: PackedStringArray) -> void:
	if list == null:
		return
	if list is Dictionary:
		list = [list]
	if not (list is Array):
		errors.append(where + ": expected a list of effects [ ... ]")
		return
	for e in list:
		if not (e is Dictionary):
			errors.append(where + ": every effect must be an object { \"type\": ... }")
			continue
		var t := str(e.get("type", ""))
		if not EFFECT_TYPES.has(t) and not Kits.has_effect(t):
			errors.append("%s: unknown effect type '%s'" % [where, t])
		if e.get("attack") is Dictionary and e.attack.has("on_hit"):
			_validate(e.attack.on_hit, where + " > attack.on_hit", errors)
		if e.get("triggers") is Array:
			for tr in e.triggers:
				if tr is Dictionary:
					_validate(tr.get("effects", []), where + " > triggers", errors)
		for k in NESTED_KEYS:
			if e.has(k):
				if k == "options" and e[k] is Array:
					for o in e[k]:
						_validate(o, where + " > " + t, errors)
				else:
					_validate(e[k], where + " > " + t, errors)


## Animations that loop unless they say otherwise.
const LOOPING_ANIMS := ["idle", "walk", "run", "guard", "stun", "recall", "fall"]


## Builds a character's sprite: {frames (SpriteFrames), clips {name: [clip, ...]}, scale, offset, ...}.
## A clip is one animation (or one attack variant) and knows its frame count, speed and timing
## marks; with "directions" > 1 it has one SpriteFrames animation per direction ("name/0"...).
static func _sprite(spec, def: Dictionary, errors: PackedStringArray):
	if spec == null:
		if def.pack.files.has("sprite.png"):
			spec = "sprite.png"
		else:
			return null
	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")
	var info := {"frames": frames, "clips": {}, "scale": 1.0, "offset": Vector2.ZERO, "faces_left": false, "dirs": 1,
		"first_dir": 0.0, "blend": 0.0, "linear": false, "procedural": true, "shadow": true, "top": 0.0, "sets": [],
		"turn_rate": 0.0, "blend_out": 0.0, "socket_names": [], "socket_index": {}}
	if spec is String:
		var tex := texture(def, spec)
		if tex == null:
			errors.append("%s: sprite '%s' not found" % [def.id, spec])
			return null
		frames.add_animation("idle")
		frames.add_frame("idle", tex)
		info.clips["idle"] = [_clip_info("idle", {}, tex.get_width(), tex.get_height(), 1, true)]
		info.scale = CHAMPION_ART_HEIGHT / tex.get_height()
		info.top = tex.get_height() * 0.5
		return info
	if not (spec is Dictionary):
		return null
	var dirs := clampi(int(spec.get("directions", 1)), 1, 16)
	info.dirs = dirs
	var anims = spec.get("animations", {"idle": {"row": 0, "frames": 1}})
	if not (anims is Dictionary):
		anims = {}
	for anim_name in anims:
		var list: Array = anims[anim_name] if anims[anim_name] is Array else [anims[anim_name]]
		var built := []
		for a in list:
			if not (a is Dictionary):
				continue
			var key: String = anim_name if built.is_empty() else "%s#%d" % [anim_name, built.size()]
			var clip = _sprite_clip(frames, key, a, spec, dirs, def, errors, anim_name.get_slice("@", 0) in LOOPING_ANIMS)
			if clip != null:
				built.append(clip)
		if not built.is_empty():
			info.clips[anim_name] = built
			var set_name: String = anim_name.get_slice("@", 1) if anim_name.contains("@") else ""
			if set_name != "" and not info.sets.has(set_name):
				info.sets.append(set_name)
	info.sets.sort()
	if not info.clips.has("idle"):
		errors.append(def.id + ": sprite needs at least an 'idle' animation")
		return null
	# Every clip name in a fixed order: a cast's named clip ("anim") is sent to clients as its index here.
	var names: Array = info.clips.keys()
	names.sort()
	info.names = names
	var idle: Dictionary = info.clips.idle[0]
	info.scale = float(spec.get("scale", CHAMPION_ART_HEIGHT / idle.h))
	var off = spec.get("offset", [0, 0])
	if off is Array and off.size() == 2:
		info.offset = Vector2(off[0], off[1])
	info.faces_left = bool(spec.get("faces_left", false))
	info.first_dir = deg_to_rad(float(spec.get("first_direction", 0.0)))
	info.blend = maxf(float(spec.get("blend", 0.0)), 0.0)
	info.linear = str(spec.get("filter", "nearest")) == "linear"
	info.procedural = bool(spec.get("procedural_motion", dirs == 1))
	info.shadow = bool(spec.get("shadow", true))
	info.top = float(spec.get("top", idle.anchor_y))
	# "turn_rate" (degrees/s): the shown direction turns toward the facing at this rate (0 = snaps).
	info.turn_rate = deg_to_rad(maxf(float(spec.get("turn_rate", 0.0)), 0.0))
	# "blend_out": cross-fade when walking cuts an action short (default: "blend").
	info.blend_out = maxf(float(spec.get("blend_out", info.blend)), 0.0)
	if spec.get("sockets") is String:
		_load_sockets(info, def, str(spec.sockets), errors)
	# "forms": alternate animation sets (e.g. a weapon stance) that replace some of the animations
	# while a "sprite_form" hook on the unit names them. Each becomes a full sprite info of its own.
	var forms = spec.get("forms", {})
	if forms is Dictionary and not forms.is_empty():
		info.forms = {}
		for fname in forms:
			if not (forms[fname] is Dictionary):
				continue
			var fclips: Dictionary = info.clips.duplicate()
			_sprite_anims(frames, fclips, forms[fname], spec, dirs, def, errors, str(fname) + ":")
			var finfo: Dictionary = info.duplicate()
			finfo.erase("forms")
			finfo.clips = fclips
			info.forms[str(fname)] = finfo
	return info


## Adds the clips of `anims` ({name: clip or [clips]}) to `clips`; SpriteFrames names get `prefix`.
static func _sprite_anims(frames: SpriteFrames, clips: Dictionary, anims: Dictionary, spec: Dictionary, dirs: int, def: Dictionary,
		errors: PackedStringArray, prefix: String) -> void:
	for anim_name in anims:
		var list: Array = anims[anim_name] if anims[anim_name] is Array else [anims[anim_name]]
		var built := []
		for a in list:
			if not (a is Dictionary):
				continue
			var key: String = prefix + (anim_name if built.is_empty() else "%s#%d" % [anim_name, built.size()])
			var clip = _sprite_clip(frames, key, a, spec, dirs, def, errors, anim_name in LOOPING_ANIMS)
			if clip != null:
				built.append(clip)
		if not built.is_empty():
			clips[anim_name] = built


## A summon's sprite from its character's "summon_sprites" (null if it has none).
static func summon_sprite(char_id: String, name: String):
	var d = Game.characters.get(char_id)
	if d is Dictionary and d.get("summon_sprites") is Dictionary:
		return d.summon_sprites.get(name)
	return null


## "sockets": "sockets.json": 2D points on the character in every frame of every clip and direction (sprite pixels
## relative to the clip's anchor, y down, z toward the camera), see characters/MODDING.md "Sockets". Each clip gets
## "sockets": {"d": [PackedFloat32Array per direction]} and optionally "blade": {"sub", "from", "to", "d": [...]}
## (a dense path of the blade tip and base for trails).
static func _load_sockets(info: Dictionary, def: Dictionary, file: String, errors: PackedStringArray) -> void:
	var raw = parse_json(def.pack.files.get(file), def.id + "/" + file, errors)
	if not (raw is Dictionary):
		return
	if not (raw.get("names") is Array) or not (raw.get("clips") is Dictionary):
		errors.append("%s/%s: needs \"names\" and \"clips\"" % [def.id, file])
		return
	var names: Array = raw.names
	var index := {}
	for i in names.size():
		index[str(names[i])] = i
	var nn := names.size() * 3
	var dirs: int = info.dirs
	for anim_name in info.clips:
		var list: Array = info.clips[anim_name]
		for i in list.size():
			var key: String = anim_name if i == 0 else "%s#%d" % [anim_name, i]
			var s = raw.clips.get(key)
			if not (s is Dictionary):
				continue
			var clip: Dictionary = list[i]
			var d = _socket_dirs(s.get("d"), dirs, clip.frames * nn)
			if d.is_empty():
				errors.append("%s/%s: clip '%s' needs %d arrays of %d values" % [def.id, file, key, dirs, clip.frames * nn])
				continue
			clip.sockets = {"d": d}
			clip.aim_rows = _aim_rows(clip, d, index, names.size())
			if not (clip.aim as Array).is_empty() and clip.aim_rows.is_empty():
				errors.append("%s/%s: clip '%s' aims along sockets it doesn't have (%s)" % [def.id, file, key, ", ".join(clip.aim)])
			var b = s.get("blade")
			if b is Dictionary:
				var sub := maxi(int(b.get("sub", 1)), 1)
				var from := clampi(int(b.get("from", 0)), 0, clip.frames - 1)
				var to := clampi(int(b.get("to", clip.frames - 1)), from, clip.frames - 1)
				var bd = _socket_dirs(b.get("d"), dirs, ((to - from) * sub + 1) * 6)
				if bd.is_empty():
					errors.append("%s/%s: clip '%s' has a malformed \"blade\" block" % [def.id, file, key])
				else:
					clip.blade = {"sub": sub, "from": from, "to": to, "d": bd}
	info.socket_names = names
	info.socket_index = index


## A clip's "aim": [socket, socket] (see characters/MODDING.md "Sockets"): the direction on screen, in radians, of
## the line from the first socket to the second in every row, averaged over the clip's hit..land frames. Empty
## without "aim" or without those sockets.
static func _aim_rows(clip: Dictionary, d: Array, index: Dictionary, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var aim: Array = clip.aim
	if aim.size() != 2 or not index.has(aim[0]) or not index.has(aim[1]):
		return out
	var f0 := maxi(int(clip.hit), 0)
	var f1: int = clampi(int(clip.land), f0, int(clip.frames) - 1) if int(clip.land) > f0 else f0
	for arr in d:
		var sum := Vector2.ZERO
		for f in range(f0, f1 + 1):
			var i: int = (f * count + int(index[aim[0]])) * 3
			var j: int = (f * count + int(index[aim[1]])) * 3
			sum += Vector2(arr[j] - arr[i], arr[j + 1] - arr[i + 1]).normalized()
		if sum.length() < 0.01:
			return PackedFloat32Array()
		out.append(sum.angle())
	return out


## One PackedFloat32Array per direction, each `size` long ([] if the data doesn't fit).
static func _socket_dirs(d, dirs: int, size: int) -> Array:
	if not (d is Array) or d.size() != dirs:
		return []
	var out := []
	for row in d:
		if not (row is Array) or row.size() != size:
			return []
		out.append(PackedFloat32Array(row))
	return out


## One animation of a sprite sheet. Its frames are a row of the sheet ("row", from column
## "start"); with several directions, each direction is the next row.
static func _sprite_clip(frames: SpriteFrames, key: String, a: Dictionary, spec: Dictionary, dirs: int, def: Dictionary,
		errors: PackedStringArray, loops: bool):
	var sheet_name := str(a.get("sheet", spec.get("sheet", "spritesheet.png")))
	var sheet := texture(def, sheet_name)
	if sheet == null:
		errors.append("%s: sprite sheet '%s' not found" % [def.id, sheet_name])
		return null
	var fw := maxi(int(a.get("frame_width", spec.get("frame_width", sheet.get_width()))), 1)
	var fh := maxi(int(a.get("frame_height", spec.get("frame_height", sheet.get_height()))), 1)
	var cols: int = max(1, sheet.get_width() / fw)
	var n := maxi(int(a.get("frames", 1)), 1)
	var row := int(a.get("row", 0))
	var start := int(a.get("start", 0))
	for d in dirs:
		var name := key if dirs == 1 else "%s/%d" % [key, d]
		frames.add_animation(name)
		frames.set_animation_speed(name, float(a.get("fps", 8.0)))
		var first := (row + d) * cols + start
		for i in n:
			var idx := first + i
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.region = Rect2((idx % cols) * fw, (idx / cols) * fh, fw, fh)
			frames.add_frame(name, at)
	return _clip_info(key, a, fw, fh, n, loops)


static func _clip_info(key: String, a: Dictionary, fw: int, fh: int, n: int, loops: bool) -> Dictionary:
	var anchor := Vector2(fw * 0.5, fh * 0.5)
	if a.get("anchor") is Array and a.anchor.size() == 2:
		anchor = Vector2(float(a.anchor[0]), float(a.anchor[1]))
	var fps := maxf(float(a.get("fps", 8.0)), 0.1)
	var hit := mini(int(a.get("hit", -1)), n - 1)
	var strike := int(a.get("strike", -1))
	return {
		"name": key, "frames": n, "fps": fps, "loop": bool(a.get("loop", loops)),
		"loop_from": clampi(int(a.get("loop_from", 0)), 0, n - 1), "loop_fps": maxf(float(a.get("loop_fps", fps)), 0.1),
		"pingpong": bool(a.get("pingpong", false)),
		"ignore_cc": bool(a.get("ignore_cc", false)),
		"hit": hit, "land": mini(int(a.get("land", -1)), n),
		# "strike": first frame of the fast part of the action (see Unit._windup_frame).
		"strike": strike if strike > 0 and strike < hit else -1,
		"trail": _trail_spec(a.get("trail"), n),
		"move_variant": str(a.get("move_variant", "")),
		"while_moving": bool(a.get("while_moving", false)),
		"speed": maxf(float(a.get("speed", 0.0)), 0.0),
		"afterimage": _afterimage_color(a.get("afterimage")),
		"shift": Vector2(fw * 0.5, fh * 0.5) - anchor, "h": fh, "anchor_y": anchor.y,
		"sockets": {}, "blade": {},
		# "aim": two sockets whose line is turned onto the action's direction (see Unit.aim_turn); "aim_rows": where
		# that line points in each row (filled in with the sockets).
		"aim": _aim_spec(a.get("aim")), "aim_rows": PackedFloat32Array(),
	}


static func _aim_spec(v) -> Array:
	if v is Array and v.size() == 2 and v[0] is String and v[1] is String and v[0] != v[1]:
		return [v[0], v[1]]
	return []


## A clip's "trail": {"from", "to", "fade", "width"} (frames the blade trail is drawn over, see BladeTrails).
static func _trail_spec(t, n: int) -> Dictionary:
	if not (t is Dictionary):
		return {}
	var from := clampi(int(t.get("from", 0)), 0, n - 1)
	return {"from": from, "to": clampi(int(t.get("to", n - 1)), from, n - 1), "fade": clampf(float(t.get("fade", 0.12)), 0.02, 2.0),
		"width": clampf(float(t.get("width", 1.0)), 0.1, 4.0)}


static func _afterimage_color(v) -> Color:
	if v is String and Color.html_is_valid(v):
		return Color(Color.html(v), 0.6)
	if v == true:
		return Color(0.78, 0.62, 1.0, 0.6)
	return Color(0, 0, 0, 0)


## Returns a texture from a character's folder (cached). `quiet` skips nothing-found errors.
static func texture(def: Dictionary, rel, _quiet := false) -> Texture2D:
	if def == null or rel == null or str(rel) == "":
		return null
	var key := str(rel)
	if def.textures.has(key):
		return def.textures[key]
	var tex: Texture2D = null
	var bytes = def.pack.files.get(key)
	if bytes is PackedByteArray:
		var img := Image.new()
		var err := ERR_FILE_UNRECOGNIZED
		match key.get_extension().to_lower():
			"png": err = img.load_png_from_buffer(bytes)
			"jpg", "jpeg": err = img.load_jpg_from_buffer(bytes)
			"webp": err = img.load_webp_from_buffer(bytes)
			"bmp": err = img.load_bmp_from_buffer(bytes)
			"svg": err = img.load_svg_from_buffer(bytes)
		if err == OK:
			tex = ImageTexture.create_from_image(img)
	def.textures[key] = tex
	return tex


static func char_texture(char_id: String, rel) -> Texture2D:
	var def = Game.characters.get(char_id)
	if def == null:
		return null
	return texture(def, rel)


static func parse_color(v, fallback: Color) -> Color:
	if v is String and v != "":
		return Color.from_string(v, fallback)
	if v is Array and v.size() >= 3:
		return Color(v[0], v[1], v[2], v[3] if v.size() > 3 else 1.0)
	return fallback


static func hash_color(s: String) -> Color:
	return Color.from_hsv(float(abs(s.hash()) % 360) / 360.0, 0.55, 0.9)
