class_name Content
extends RefCounted
## Loads characters and maps from plain folders (characters/, maps/) next to the
## project or the exported executable. Files are read as raw bytes, so the exact
## same code builds characters that a client received from the host.

const ALLOWED_EXT := ["json", "png", "jpg", "jpeg", "webp", "svg", "bmp", "wav", "ogg", "txt", "glb"]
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
	"bonus_attack_speed": 0.0,   # percent bonus; champions scale it by attack_speed_ratio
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
	"projectile", "area", "beam", "zone", "refresh_zone", "trap", "summon", "delay", "repeat", "random",
	"cooldown", "text", "sound",
	"mana", "gold", "mark", "remove", "counter", "stasis", "stealth", "spellshield", "grievous",
	"untargetable", "modify_damage", "transform", "vfx", "attack_reset", "item_cooldown",
	"shield_break", "fire_event", "passive_cooldown", "reveal", "level_up", "xp", "bond_of_life",
	"empower_point",
	"tether", "taunt", "guard", "disarm",
	"busy", "camera", "animation", "no_summoners", "sight", "pin",
]
const NESTED_KEYS := ["effects", "on_hit", "on_end", "on_tick", "on_expire", "on_death", "options", "on_complete", "on_break", "on_wall"]
## Optional basic-attack keys evaluated when the attack happens (numbers or expressions).
const ATTACK_EXTRA_KEYS := ["damage", "damage_type", "pierce", "pierce_range", "pierce_width", "pierce_silent", "pierce_line", "leap", "leap_speed", "look"]
## Optional basic-attack keys for how an attack feels (plain values, see MODDING.md "How a basic attack feels").
const ATTACK_FEEL_KEYS := ["windup_ratio", "lunge", "hitstop", "knock", "impact", "punch"]
const ITEM_RARITIES := ["basic", "epic", "legendary", "mythic", "prismatic", "boots", "starter", "consumable", "jungle", "transform"]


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

static func read_character_packs(errors: PackedStringArray, metadata_only := false) -> Dictionary:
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
		var deferred := {}
		_collect(path, "", files, errors, sub, deferred, metadata_only)
		out[sub] = {"id": sub, "files": files, "deferred": deferred}
	return out


static func _collect(abs_dir: String, rel: String, files: Dictionary, errors: PackedStringArray, label: String,
		deferred := {}, metadata_only := false) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		if not ALLOWED_EXT.has(f.get_extension().to_lower()):
			continue
		var path := abs_dir + "/" + f
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("%s: could not read %s" % [label, rel + f])
			continue
		var size := file.get_length()
		if size > MAX_FILE_BYTES:
			errors.append("%s/%s%s: file too big (max 8 MB)" % [label, rel, f])
			continue
		var lazy := metadata_only and f.get_extension().to_lower() in ["png", "webp", "jpg", "jpeg", "bmp", "wav", "ogg", "glb"]
		files[rel + f] = file.get_buffer(mini(size, 8192) if lazy else size)
		if lazy:
			deferred[rel + f] = {"path": path, "size": size}
	for sub in d.get_directories():
		if not sub.begins_with("."):
			_collect(abs_dir + "/" + sub, rel + sub + "/", files, errors, label, deferred, metadata_only)


static func file_bytes(pack: Dictionary, key: String) -> PackedByteArray:
	var deferred: Dictionary = pack.get("deferred", {})
	if deferred.has(key):
		var entry: Dictionary = deferred[key]
		var bytes := FileAccess.get_file_as_bytes(str(entry.path))
		if bytes.size() != int(entry.size):
			push_error("[content] %s/%s changed or could not be read; reload content." % [pack.id, key])
			return PackedByteArray()
		pack.files[key] = bytes
		deferred.erase(key)
	return pack.files.get(key, PackedByteArray())


static func materialize_pack(pack: Dictionary) -> bool:
	for key in pack.get("deferred", {}).keys():
		if file_bytes(pack, str(key)).is_empty():
			return false
	return true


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


static func build_items(pack: Dictionary, errors: PackedStringArray, prismatics := true) -> Dictionary:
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
	for id in PrismaticItems.CATALOG:
		if prismatics and not out.has(id):
			out[id] = _item(id, PrismaticItems.definition(id), holder, errors)
			out[id].dynamic = true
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
	it.limit = int(raw.get("limit", 1 if it.rarity in ["legendary", "mythic", "prismatic", "boots", "jungle"] else 0))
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
	var def := {"id": id, "pack": pack, "textures": {}, "sheets": {}}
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
	if not stats.has("attack_speed_ratio"):
		stats.attack_speed_ratio = stats.attack_speed
	if stats.attack_speed_ratio <= 0.0:
		errors.append("%s: attack_speed_ratio must be positive" % id)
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
		"look": str(atk.get("projectile_look", "")),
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
			"projectile_look":
				out.look = str(v)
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
	# "icon_marked": shown instead of "icon" while the slot carries a kit mark (Champion.slot_marks, e.g. empowered).
	ab.icon_marked = texture(def, a.icon_marked) if a.has("icon_marked") else null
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
	# A cross's central sweet spot is a separate effect, not the spell's full footprint.
	for e in list:
		if e is Dictionary and e.get("type") == "area" and e.get("shape") == "cross":
			return {"shape": "cross", "length": e.get("arm_length", 300.0), "width": e.get("arm_width", 120.0),
				"rotation": e.get("rotation", 45.0), "arms": e.get("arms", 4), "taper": e.get("taper", true),
				"radius": 0.0, "center_radius": _find_radius(list)}
	for e in list:
		if not (e is Dictionary):
			continue
		match str(e.get("type", "")):
			"projectile":
				var count = e.get("count", 1)
				return {"shape": "line", "half_width": e.get("hit_radius", e.get("radius", 12.0)), "count": count,
					"spread": e.get("spread", 0.0 if count is int and count == 1 else 30.0)}
			"beam":
				return {"shape": "line", "width": e.get("width", 70.0), "count": 1, "spread": 0.0}
			"dash":
				return {"shape": "dash", "length": e.get("distance", 350.0), "radius": _find_radius(e.get("on_end")),
					"hit_radius": e.get("hit_radius", 0.0),
					"full": str(e.get("to", "aim")) == "direction"}
			"area":
				var r = e.get("radius", 150.0)
				if _n(e.get("angle"), 360.0) < 359.0:
					return {"shape": "cone", "radius": r, "angle": e.get("angle", 90.0),
						"inner": e.get("inner_radius", 0.0), "at": e.get("at", "pos")}
				return {"shape": "self" if str(e.get("at", "pos")) == "self" else "circle", "radius": r,
					"offset": e.get("offset", 0.0), "scatter": e.get("scatter", 0.0)}
			"grow_area":
				return {"shape": "self" if str(e.get("from", "self")) == "self" else "circle",
					"radius": e.get("radius", 300.0), "offset": e.get("offset", 0.0), "center_radius": e.get("center_radius", 0.0)}
			"zone", "trap":
				return {"shape": "circle", "radius": _n(e.get("radius"), 150.0)}
			"teleport", "blink":
				return {"shape": "circle", "radius": 30.0}
			"ssk_shift":
				var inner := _indicator(e.get("effects"))
				if not inner.is_empty():
					inner["back"] = e.get("back", 0.0)
					return inner
			"repeat", "delay":
				var inner := _indicator(e.get("effects"))
				if not inner.is_empty():
					return inner
			"rise":
				var inner := _indicator(e.get("on_end"))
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
	# The sheets this sprite draws from (file names) and how many of them aren't loaded yet (shared by its forms).
	var loading := {"pending": 0, "char": def.id, "sheets": []}
	frames.set_meta("load", loading)
	var info := {"frames": frames, "clips": {}, "scale": 1.0, "offset": Vector2.ZERO, "faces_left": false, "dirs": 1,
		"first_dir": 0.0, "blend": 0.0, "linear": false, "procedural": true, "shadow": true, "top": 0.0, "sets": [],
		"turn_rate": 0.0, "blend_out": 0.0, "socket_names": [], "socket_index": {}, "load": loading}
	if spec is String:
		var rec = _sheet(def, spec)
		if rec == null:
			errors.append("%s: sprite '%s' not found" % [def.id, spec])
			return null
		frames.add_animation("idle")
		var frame := AtlasTexture.new()
		frame.atlas = rec.tex
		frame.region = Rect2(Vector2.ZERO, Vector2(rec.size))
		frames.add_frame("idle", frame)
		info.clips["idle"] = [_clip_info("idle", {}, rec.size.x, rec.size.y, 1, true)]
		info.clips.idle[0].sheet = spec
		loading.sheets.append(spec)
		if int(rec.state) != SHEET_LOADED:
			loading.pending += 1
		rec.users.append(loading)
		info.scale = CHAMPION_ART_HEIGHT / rec.size.y
		info.top = rec.size.y * 0.5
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
	var socket_clips := {}
	if spec.get("sockets") is String:
		socket_clips = _load_sockets(info, def, str(spec.sockets), errors)
	# A rigged glTF model of the character that can be drawn live in place of the sheets (see ModelView): the
	# file "model.json" in its folder, or the one "model" names. The sheets stay the fallback, and their clips
	# still say how an animation is timed.
	var model_file := str(spec.get("model", "model.json"))
	if spec.has("model") or def.pack.files.has(model_file):
		var m = _model(def, model_file, errors)
		if m != null:
			info.model = m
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
			# A form may say how tall it stands ("top": health bar height), e.g. a rider on a mount.
			var ftop = forms[fname].get("top")
			if ftop is float or ftop is int:
				finfo.top = float(ftop)
			# The form's own clips find their sockets under "<form>:<clip>" in the socket file.
			if not socket_clips.is_empty():
				var own := {}
				for k in forms[fname]:
					if fclips.has(k) and not is_same(fclips[k], info.clips.get(k)):
						own[k] = fclips[k]
				_clip_sockets(own, socket_clips, str(fname) + ":", info, def, str(spec.sockets), errors)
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


## A sprite's model: the description file of a glTF model (see characters/MODDING.md "Models"): which file, the
## camera the sheets were rendered with, where the feet are in the frame, and for each animation (named like
## its sheet) how many frames it has. Null with an error if something is missing.
static func _model(def: Dictionary, file: String, errors: PackedStringArray):
	if not def.pack.files.has(file):
		errors.append("%s: model '%s' not found" % [def.id, file])
		return null
	var raw = parse_json(def.pack.files.get(file), def.id + "/" + file, errors)
	if not (raw is Dictionary):
		return null
	var glb := file.get_base_dir().path_join(str(raw.get("file", "model.glb")))
	if not (def.pack.files.get(glb) is PackedByteArray):
		errors.append("%s/%s: model file '%s' not found" % [def.id, file, glb])
		return null
	var px := maxi(int(raw.get("frame", 320)), 16)
	var anchor = raw.get("anchor")
	return {
		"char": def.id, "glb": glb,
		"keys_per_second": maxf(_n(raw.get("keys_per_second"), 30.0), 1.0),
		"frame": px,
		"ortho": maxf(_n(raw.get("ortho"), 4.0), 0.01),
		"tilt": clampf(_n(raw.get("tilt"), 48.0), 0.0, 89.0),
		"target": _n(raw.get("target"), 0.85),
		"anchor": Vector2(float(anchor[0]), float(anchor[1])) if anchor is Array and anchor.size() == 2 else Vector2(px, px) * 0.5,
		# "facing": "screen": the model always turns freely, and so that it looks along the unit's facing as seen
		# on screen (see Unit.model_yaw); its sockets follow it.
		"facing": str(raw.get("facing", "")),
		"pistol": raw.get("pistol") if raw.get("pistol") is Array else [],
		"holster": raw.get("holster") if raw.get("holster") is Array else [],
		"clips": raw.get("clips") if raw.get("clips") is Dictionary else {},
	}


## "sockets": "sockets.json": 2D points on the character in every frame of every clip and direction (sprite pixels
## relative to the clip's anchor, y down, z toward the camera), see characters/MODDING.md "Sockets". Each clip gets
## "sockets": {"d": [PackedFloat32Array per direction]} and optionally "blade": {"sub", "from", "to", "d": [...]}
## (a dense path of the blade tip and base for trails). Returns the file's "clips" (for the sprite's forms).
static func _load_sockets(info: Dictionary, def: Dictionary, file: String, errors: PackedStringArray) -> Dictionary:
	var raw = parse_json(def.pack.files.get(file), def.id + "/" + file, errors)
	if not (raw is Dictionary):
		return {}
	if not (raw.get("names") is Array) or not (raw.get("clips") is Dictionary):
		errors.append("%s/%s: needs \"names\" and \"clips\"" % [def.id, file])
		return {}
	var names: Array = raw.names
	var index := {}
	for i in names.size():
		index[str(names[i])] = i
	info.socket_names = names
	info.socket_index = index
	_clip_sockets(info.clips, raw.clips, "", info, def, file, errors)
	return raw.clips


## Gives `clips` their socket data from `raw` (the socket file's "clips"), looked up as `prefix` + the clip's key:
## a form's own clips are stored there as "<form>:<clip>".
static func _clip_sockets(clips: Dictionary, raw: Dictionary, prefix: String, info: Dictionary, def: Dictionary, file: String,
		errors: PackedStringArray) -> void:
	var names: Array = info.socket_names
	var index: Dictionary = info.socket_index
	var nn := names.size() * 3
	var dirs: int = info.dirs
	for anim_name in clips:
		var list: Array = clips[anim_name]
		for i in list.size():
			var key: String = prefix + (anim_name if i == 0 else "%s#%d" % [anim_name, i])
			var s = raw.get(key)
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
## "start"); with several directions, each direction is the next row. The sheet itself is only decoded when
## it is asked for (see request_sprite): here just its size is read from the file's header.
static func _sprite_clip(frames: SpriteFrames, key: String, a: Dictionary, spec: Dictionary, dirs: int, def: Dictionary,
		errors: PackedStringArray, loops: bool):
	var sheet_name := str(a.get("sheet", spec.get("sheet", "spritesheet.png")))
	var sheet = _sheet(def, sheet_name)
	if sheet == null:
		errors.append("%s: sprite sheet '%s' not found" % [def.id, sheet_name])
		return null
	var loading: Dictionary = frames.get_meta("load")
	if not loading.sheets.has(sheet_name):
		loading.sheets.append(sheet_name)
		sheet.users.append(loading)
		if int(sheet.state) != SHEET_LOADED:
			loading.pending += 1
	var size: Vector2i = sheet.size
	var fw := maxi(int(a.get("frame_width", spec.get("frame_width", size.x))), 1)
	var fh := maxi(int(a.get("frame_height", spec.get("frame_height", size.y))), 1)
	var cols: int = max(1, size.x / fw)
	var n := maxi(int(a.get("frames", 1)), 1)
	var row := int(a.get("row", 0))
	var start := int(a.get("start", 0))
	# "directions": 1 on a clip: one row serves every facing (e.g. a spin whose body angle follows time, not
	# facing), so turning never pops. Its sockets still list one array per direction.
	var one_row: bool = dirs > 1 and int(a.get("directions", dirs)) == 1
	for d in dirs:
		var name := key if dirs == 1 else "%s/%d" % [key, d]
		frames.add_animation(name)
		frames.set_animation_speed(name, float(a.get("fps", 8.0)))
		var first := (row + (0 if one_row else d)) * cols + start
		for i in n:
			var idx := first + i
			var at := AtlasTexture.new()
			at.atlas = sheet.tex
			at.region = Rect2((idx % cols) * fw, (idx / cols) * fh, fw, fh)
			frames.add_frame(name, at)
	var clip := _clip_info(key, a, fw, fh, n, loops)
	clip.sheet = sheet_name
	return clip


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
		# "blend": the cross-fade into this clip (seconds; -1 = the sprite's own `blend`).
		"blend": float(a.get("blend", -1.0)) if (a.get("blend") is float or a.get("blend") is int) else -1.0,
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
	var out := {"from": from, "to": clampi(int(t.get("to", n - 1)), from, n - 1), "fade": clampf(float(t.get("fade", 0.12)), 0.02, 2.0),
		"width": clampf(float(t.get("width", 1.0)), 0.1, 4.0)}
	# "style": "smear" - a heavy weapon smear: an opaque body fading to the inner edge, a colored rim and glow past the
	# blade's path, a white-hot cutting edge ("color", "rim", "core": colors; "glow": px of glow beyond the edge).
	if str(t.get("style", "")) == "smear":
		out.style = "smear"
		out.color = parse_color(t.get("color"), Color(0.84, 0.86, 0.9, 0.85))
		out.rim = parse_color(t.get("rim"), Color(1.0, 0.54, 0.23, 0.9))
		out.core = parse_color(t.get("core"), Color(1.0, 0.98, 0.94, 1.0))
		out.glow = clampf(float(t.get("glow", 10.0)), 0.0, 60.0)
	return out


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
	if def.get("sheets") is Dictionary and def.sheets.has(key):
		# Also one of the character's sprite sheets: the same texture, loaded right now if it isn't yet.
		load_sheet_now(def, key)
		return def.sheets[key].tex
	var tex: Texture2D = null
	var bytes = file_bytes(def.pack, key)
	if bytes is PackedByteArray and not bytes.is_empty():
		var t0 := Time.get_ticks_usec()
		var img := Image.new()
		if _decode(img, key, bytes) == OK:
			tex = ImageTexture.create_from_image(img)
			if Perf.on:
				Perf.decode_usec += Time.get_ticks_usec() - t0
				Perf.decode_count += 1
				Perf.decode_pixels += img.get_width() * img.get_height()
	def.textures[key] = tex
	return tex


static func sprite_portrait(def: Dictionary) -> Texture2D:
	var info = def.get("sprite")
	if not info is Dictionary or not info.clips.has("idle") or info.clips.idle.is_empty():
		return null
	var sheet_name: String = info.clips.idle[0].get("sheet", "")
	var rec = def.get("sheets", {}).get(sheet_name)
	var stamp := str(rec.get("preview_stamp", "")) if rec != null else str(def.id)
	var cache_path := "user://cache/portraits/" + (stamp + str(info.clips.idle[0])).sha256_text() + ".png"
	if rec != null and int(rec.state) != SHEET_LOADED:
		if FileAccess.file_exists(cache_path):
			var cached := Image.new()
			if cached.load(cache_path) == OK:
				return ImageTexture.create_from_image(cached)
			push_warning("[content] Could not read cached portrait: " + cache_path)
		return null
	var frames: SpriteFrames = info.frames
	var animation := "idle/2" if frames.has_animation("idle/2") else "idle"
	if not frames.has_animation(animation) or frames.get_frame_count(animation) == 0:
		return null
	var frame := frames.get_frame_texture(animation, 0)
	if not frame is AtlasTexture:
		return frame
	var file: String = info.clips.idle[0].get("sheet", "")
	if not def.pack.files.has(file):
		return null
	var pose := frame_image(frame)
	if pose == null or pose.is_empty():
		return null
	var used := pose.get_used_rect()
	if not used.has_area():
		return null
	pose = pose.get_region(used)
	var scale := 176.0 / maxf(pose.get_width(), pose.get_height())
	pose.resize(maxi(1, int(pose.get_width() * scale)), maxi(1, int(pose.get_height() * scale)), Image.INTERPOLATE_LANCZOS)
	var portrait := Image.create(192, 192, false, Image.FORMAT_RGBA8)
	for y in 192:
		for x in 192:
			var light := maxf(0.0, 1.0 - Vector2(x - 82, y - 72).length() / 140.0)
			portrait.set_pixel(x, y, Color("07131c").lerp(def.color.lerp(Color("325768"), 0.6), light * 0.38))
	portrait.blend_rect(pose, Rect2i(Vector2i.ZERO, pose.get_size()), (portrait.get_size() - pose.get_size()) / 2)
	if DirAccess.make_dir_recursive_absolute("user://cache/portraits") == OK:
		if portrait.save_png(cache_path) != OK:
			push_warning("[content] Could not cache portrait: " + cache_path)
	return ImageTexture.create_from_image(portrait)


static func _decode(img: Image, file: String, bytes: PackedByteArray) -> Error:
	match file.get_extension().to_lower():
		"png": return img.load_png_from_buffer(bytes)
		"jpg", "jpeg": return img.load_jpg_from_buffer(bytes)
		"webp": return img.load_webp_from_buffer(bytes)
		"bmp": return img.load_bmp_from_buffer(bytes)
		"svg": return img.load_svg_from_buffer(bytes)
	return ERR_FILE_UNRECOGNIZED


## A hash of every file of a character pack ({file: hex}), computed once and kept in the pack. Host and guest
## compare these so that a guest only fetches the files it doesn't have.
static func file_hashes(pack: Dictionary) -> Dictionary:
	if not (pack.get("hashes") is Dictionary):
		if not hash_packs({pack.id: pack}):
			return {}
	return pack.hashes


## Fills in file_hashes() for all of `packs` (id -> pack) that lack them, on the worker threads.
static func hash_packs(packs: Dictionary) -> bool:
	_hash_jobs = []
	for id in packs:
		if not materialize_pack(packs[id]):
			push_error("[content] Could not prepare character pack for transfer: " + str(id))
			_hash_jobs.clear()
			return false
		if packs[id].get("hashes") is Dictionary:
			continue
		for f in packs[id].files:
			_hash_jobs.append({"pack": id, "file": f, "bytes": packs[id].files[f], "hash": ""})
	if _hash_jobs.is_empty():
		return true
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_hash_job, _hash_jobs.size(), -1, true, "File hashes"))
	for job in _hash_jobs:
		var pack: Dictionary = packs[job.pack]
		if not (pack.get("hashes") is Dictionary):
			pack.hashes = {}
		pack.hashes[job.file] = job.hash
	for id in packs:
		if not (packs[id].get("hashes") is Dictionary):
			packs[id].hashes = {}   # a pack without files
	_hash_jobs = []
	return true


static var _hash_jobs: Array = []


## Worker thread: hashes job `i`. Each job is only touched by the one thread that has it.
static func _hash_job(i: int) -> void:
	var job: Dictionary = _hash_jobs[i]
	var bytes: PackedByteArray = job.bytes
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		ctx.update(bytes)
	job.hash = ctx.finish().hex_encode()


# ----------------------------------------------------------- sprite sheets ---
# Sprite sheets are big (a rendered character is 150-500 megapixels), so building a character doesn't decode
# them: _sheet() only reads their size. request_character() / request_sprite() queue them, and pump() - called
# every frame by Game - decodes them on worker threads and hands the images to their textures a few per frame.
# Units show their plain body while their sheets are on the way (Unit._art_loading).
#
# A sheet as it comes out of its file takes four bytes of video memory a pixel, and the characters of one match
# can need more of it than a graphics card has. So sheets are also kept in the card's own compressed format
# (BPTC: one byte a pixel, close to the original) - see "compact copies" below. A sheet that has such a copy is
# loaded from it, which is also much quicker than decoding its file; one that has none yet is loaded as before.

const SHEET_IDLE := 0       # not loaded and not asked for
const SHEET_QUEUED := 1
const SHEET_DECODING := 2   # with the worker threads right now
const SHEET_LOADED := 3
const SHEET_FAILED := 4
const SHEET_BUSY_PIXELS := 128 * 1000 * 1000   # about 512 MB of concurrent decoded images
const SHEET_UPLOAD_USEC := 2000

static var _sheet_queue: Array = []
static var _sheet_busy: Array = []   # with the worker threads, or decoded and waiting for their turn below
static var _sheet_busy_pixels := 0
static var _sheet_pixels := 0        # asked for since loading began / done, for loading_progress()
static var _sheet_pixels_done := 0
static var _sheet_began := 0
static var _sheet_compact := 0       # of the sheets loaded since loading began, those that came from compact copies
## Sheets are loaded by the time request_sprite() returns (the worker threads still do the work). The test
## harnesses set it: their checks look at what a unit shows, which is its plain body while its art is on the way.
static var wait_for_sprites := false


## The record of a sprite sheet in the character's folder (null if there is no such file):
## {char, key, bytes, tex, size, state (SHEET_*), deferred, users (the "load" entries of the sprites drawing from it)}.
## A sprite's "load" entry names its sheets instead of holding these records, so the two don't keep each other alive.
static func _sheet(def: Dictionary, file: String):
	var sheets: Dictionary = def.sheets
	if sheets.has(file):
		return sheets[file]
	var bytes = def.pack.files.get(file)
	if not (bytes is PackedByteArray):
		return null
	var rec := {"char": def.id, "key": file, "bytes": bytes, "tex": null, "size": image_size(bytes, file.get_extension().to_lower()),
		"state": SHEET_IDLE, "deferred": true, "users": []}
	if def.pack.get("deferred", {}).has(file):
		rec.path = def.pack.deferred[file].path
		rec.file_size = def.pack.deferred[file].size
		rec.preview_stamp = def.id + file + str(rec.file_size) + str(FileAccess.get_modified_time(rec.path))
	else:
		rec.preview_stamp = def.id + file + str(hash(bytes))
	if rec.size.x > 0 and rec.size.y > 0:
		rec.tex = ImageTexture.new()
	else:
		# Not a PNG or WebP (or a header this code can't read): decode it now to learn its size, as before.
		var tex := texture(def, file)
		if tex == null:
			return null
		def.textures.erase(file)
		rec.tex = tex
		rec.size = Vector2i(tex.get_size())
		rec.state = SHEET_LOADED
		rec.deferred = false
	sheets[file] = rec
	return rec


## Width and height of a PNG or WebP image from its header, without decoding it (zero if it can't be read).
static func image_size(bytes: PackedByteArray, ext: String) -> Vector2i:
	if ext in ["jpg", "jpeg"] and bytes.size() >= 4:
		var offset := 2
		while offset + 8 < bytes.size():
			if bytes[offset] != 255: break
			var marker := int(bytes[offset + 1])
			var length := (int(bytes[offset + 2]) << 8) | int(bytes[offset + 3])
			if marker in [192, 193, 194, 195, 197, 198, 199, 201, 202, 203, 205, 206, 207]:
				return Vector2i((int(bytes[offset + 7]) << 8) | int(bytes[offset + 8]),
					(int(bytes[offset + 5]) << 8) | int(bytes[offset + 6]))
			if length < 2: break
			offset += length + 2
		return Vector2i.ZERO
	if ext == "bmp" and bytes.size() >= 26 and bytes.slice(0, 2).get_string_from_ascii() == "BM":
		return Vector2i(absi(bytes.decode_s32(18)), absi(bytes.decode_s32(22)))
	if ext == "png":
		if bytes.size() < 24 or bytes.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) \
				or bytes.slice(12, 16).get_string_from_ascii() != "IHDR":
			return Vector2i.ZERO
		return Vector2i(_big_endian_32(bytes, 16), _big_endian_32(bytes, 20))
	if ext != "webp" or bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" \
			or bytes.slice(8, 12).get_string_from_ascii() != "WEBP":
		return Vector2i.ZERO
	match bytes.slice(12, 16).get_string_from_ascii():
		"VP8 ":
			if bytes.size() >= 30 and bytes.slice(23, 26) == PackedByteArray([157, 1, 42]):
				return Vector2i(bytes.decode_u16(26) & 0x3fff, bytes.decode_u16(28) & 0x3fff)
		"VP8L":
			if bytes.size() >= 25 and bytes[20] == 0x2f:
				var bits := bytes.decode_u32(21)
				return Vector2i((bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1)
		"VP8X":
			if bytes.size() >= 30 and not (bytes[20] & 2): # No animated WebP.
				return Vector2i(1 + (bytes.decode_u32(24) & 0xffffff), 1 + (bytes.decode_u16(27) | (bytes[29] << 16)))
	return Vector2i.ZERO


static func _big_endian_32(bytes: PackedByteArray, offset: int) -> int:
	return (bytes[offset] << 24) | (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3]


## Asks for the sheets of a sprite (a character's "sprite" or one of its "summon_sprites"). Cheap to call again.
static func request_sprite(info) -> void:
	if not (info is Dictionary) or not (info.get("load") is Dictionary) or int(info.load.pending) == 0:
		return
	var def = Game.characters.get(info.load.char)
	if not (def is Dictionary) or not (def.get("sheets") is Dictionary):
		return
	for file in info.load.sheets:
		var rec = def.sheets.get(file)
		if rec != null:
			rec.erase("discard")
		if rec != null and int(rec.state) == SHEET_IDLE:
			_queue_sheet(rec)
			_sheet_pixels += int(rec.size.x) * int(rec.size.y)
	if wait_for_sprites:
		finish_sprite_loading()


## Returns once every sheet that has been asked for is loaded.
static func finish_sprite_loading() -> void:
	while not _sheet_queue.is_empty() or not _sheet_busy.is_empty():
		pump(1000000)
		OS.delay_msec(1)


static func _queue_sheet(rec: Dictionary) -> void:
	if _sheet_queue.is_empty() and _sheet_busy.is_empty():
		_sheet_pixels = 0
		_sheet_pixels_done = 0
		_sheet_compact = 0
		_sheet_began = Time.get_ticks_usec()
		if Perf.on:
			Perf.take_decode()
	rec.state = SHEET_QUEUED
	_sheet_queue.append(rec)


## Asks for everything a character is drawn with: its own sprite and those of its summons. A character that
## is drawn from its 3D model (ModelView) doesn't need its own sheets.
static func request_character(def) -> void:
	if not (def is Dictionary):
		return
	if not ModelView.usable(def.get("sprite")):
		request_sprite(def.get("sprite"))
	if def.get("summon_sprites") is Dictionary:
		for s in def.summon_sprites.values():
			request_sprite(s)


## Frees the sheet textures of every character whose id isn't in `keep` (they load again when asked for), so
## the graphics card only holds the characters of the current match.
static func release_sprites(keep: Array) -> void:
	var blank: Image = null
	for id in Game.characters:
		var def = Game.characters[id]
		if id in keep or not (def is Dictionary) or not (def.get("sheets") is Dictionary):
			continue
		for rec in def.sheets.values():
			if int(rec.state) == SHEET_DECODING:
				rec.discard = true
			if int(rec.state) == SHEET_QUEUED:
				_sheet_queue.erase(rec)
				if rec.erase("swap"):
					rec.state = SHEET_LOADED   # it was only being exchanged: its texture is there, and goes below
				else:
					_sheet_pixels -= int(rec.size.x) * int(rec.size.y)
					rec.state = SHEET_IDLE
			if int(rec.state) == SHEET_LOADED and bool(rec.deferred):
				if blank == null:
					blank = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
				rec.tex.set_image(blank)
				rec.state = SHEET_IDLE
				for u in rec.users:
					u.pending += 1


## Forgets the sheets that are waiting (the content they belong to is being replaced).
static func cancel_sprite_requests() -> void:
	for rec in _sheet_queue:
		rec.state = SHEET_LOADED if rec.erase("swap") else SHEET_IDLE
	_sheet_queue.clear()
	_compact_jobs.clear()


## How much of the requested sprite sheets is loaded: 0..1, and 1 when nothing is on the way.
static func loading_progress() -> float:
	var waiting := func(rec): return not rec.has("swap")    # an exchange has its old texture to show meanwhile
	if not _sheet_queue.any(waiting) and not _sheet_busy.any(waiting):
		return 1.0
	return clampf(float(_sheet_pixels_done) / maxf(float(_sheet_pixels), 1.0), 0.0, 0.99)


static func match_loading_progress(ids: Array) -> float:
	var total := 0.0
	var done := 0.0
	for id in ids:
		var def: Dictionary = Game.characters[id]
		var sprites: Array = def.summon_sprites.values()
		if not ModelView.usable(def.sprite):
			sprites.append(def.sprite)
		var files := {}
		for info in sprites:
			if info is Dictionary:
				for file in info.get("load", {}).get("sheets", []):
					files[file] = true
		for file in files:
			var rec: Dictionary = def.sheets[file]
			var pixels: float = maxi(rec.size.x * rec.size.y, 1)
			total += pixels
			if int(rec.state) == SHEET_LOADED:
				done += pixels
	return done / total if total > 0.0 else 1.0


## Loads one sheet of a character right now, on the calling (main) thread. For the rare spot that needs the
## pixels at once (a portrait cut from the idle sheet). False while the worker threads have it.
static func load_sheet_now(def: Dictionary, file: String) -> bool:
	var rec = def.sheets.get(file) if def.get("sheets") is Dictionary else null
	return rec != null and _load_now(rec)


## The record of the sheet that a clip of this sprite is on (null for a sprite made of a single image).
static func _clip_sheet(info: Dictionary, clip: Dictionary):
	if not clip.has("sheet") or not (info.get("load") is Dictionary):
		return null
	var def = Game.characters.get(info.load.char)
	return def.sheets.get(clip.sheet) if def is Dictionary and def.get("sheets") is Dictionary else null


## Like load_sheet_now, for the sheet of one clip of a sprite. True when its pixels can be read now.
static func load_clip_now(info: Dictionary, clip: Dictionary) -> bool:
	var rec = _clip_sheet(info, clip)
	return _load_now(rec) if rec != null else not clip.has("sheet")


## True while the worker threads are decoding the sheet of this clip (so load_clip_now can't have it yet).
static func clip_busy(info: Dictionary, clip: Dictionary) -> bool:
	var rec = _clip_sheet(info, clip)
	return rec != null and int(rec.state) == SHEET_DECODING


static func _load_now(rec: Dictionary) -> bool:
	if int(rec.state) == SHEET_FAILED or int(rec.state) == SHEET_DECODING:
		return false
	if int(rec.state) == SHEET_LOADED:
		return true
	if int(rec.state) == SHEET_QUEUED:
		_sheet_queue.erase(rec)
		if not rec.has("swap"):
			_sheet_pixels -= int(rec.size.x) * int(rec.size.y)
	rec.want_compact = compact()
	rec.img = _sheet_image(rec)
	_finish_sheet(rec, false)
	return int(rec.state) == SHEET_LOADED


## Waits for the worker threads to finish the sheets they have (the game is quitting).
static func stop_sprite_loading() -> void:
	stop_compacting()
	_sheet_queue.clear()
	for rec in _sheet_busy:
		WorkerThreadPool.wait_for_task_completion(int(rec.task))
	_sheet_busy.clear()
	_sheet_busy_pixels = 0


## Call every frame. Hands queued sheets to the worker threads (as many as there are processors to spare and
## memory allows) and gives the finished images to their textures, for at most `budget_usec` per call so that
## frames stay short.
static func pump(budget_usec := SHEET_UPLOAD_USEC) -> void:
	var threads := maxi(OS.get_processor_count() / 2, 2)
	while not _sheet_queue.is_empty() and _sheet_busy.size() < threads \
			and (_sheet_busy_pixels < SHEET_BUSY_PIXELS or _sheet_busy.is_empty()):
		var next: Dictionary = _sheet_queue[0]
		if not _sheet_busy.is_empty() and _sheet_busy_pixels + int(next.size.x) * int(next.size.y) > SHEET_BUSY_PIXELS:
			break
		var rec: Dictionary = _sheet_queue.pop_front()
		rec.state = SHEET_DECODING
		rec.want_compact = compact()
		rec.task = WorkerThreadPool.add_task(_decode_sheet.bind(rec), true, "Sprite sheet")
		_sheet_busy.append(rec)
		_sheet_busy_pixels += int(rec.size.x) * int(rec.size.y)
	_pump_compact()
	if _sheet_busy.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var i := 0
	while i < _sheet_busy.size() and Time.get_ticks_usec() - t0 < budget_usec:
		var rec: Dictionary = _sheet_busy[i]
		if not WorkerThreadPool.is_task_completed(int(rec.task)):
			i += 1
			continue
		WorkerThreadPool.wait_for_task_completion(int(rec.task))
		_sheet_busy.remove_at(i)
		_sheet_busy_pixels -= int(rec.size.x) * int(rec.size.y)
		_finish_sheet(rec, true)
	if _sheet_busy.is_empty() and _sheet_queue.is_empty() and Perf.on:
		Perf.step("sprites: loaded the requested sheets", _sheet_began, "%s, %d of them compact copies; %s" % [Perf.take_decode(), _sheet_compact, Perf.memory()])


## Worker thread: gets the image of one sheet. Its record is only touched by this thread until the task is done.
static func _decode_sheet(rec: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	rec.img = _sheet_image(rec)
	rec.usec = Time.get_ticks_usec() - t0


## The image for a sheet's texture: its compact copy if one is wanted (rec.want_compact) and there, else the
## file decoded. Leaves the outcome in rec.err and rec.compact. Any thread.
static func _sheet_image(rec: Dictionary) -> Image:
	rec.compact = false
	if rec.has("path"):
		rec.bytes = FileAccess.get_file_as_bytes(str(rec.path))
		if rec.bytes.size() != int(rec.file_size):
			rec.err = ERR_FILE_CANT_READ
			return Image.new()
		rec.erase("path")
	if bool(rec.want_compact):
		if not rec.has("copy"):
			rec.copy = _compact_path(rec.bytes)
		var copy := _read_compact(str(rec.copy))
		if copy != null:
			rec.compact = true
			rec.err = OK
			return copy
	var img := Image.new()
	rec.err = _decode(img, rec.key, rec.bytes)
	return img

## Main thread: gives a decoded sheet to its texture and tells the sprites that were waiting for it.
static func _finish_sheet(rec: Dictionary, counted: bool) -> void:
	var img: Image = rec.img
	rec.erase("img")
	var px := int(rec.size.x) * int(rec.size.y)
	if counted and not rec.has("swap"):
		_sheet_pixels_done += px
	if rec.erase("discard"):
		rec.state = SHEET_LOADED if rec.erase("swap") else SHEET_IDLE
		return
	if int(rec.err) != OK or img == null or img.is_empty():
		if rec.erase("swap"):
			rec.state = SHEET_LOADED    # the exchange failed: the texture it has stays
			return
		# The sprites keep waiting, so their units keep showing the plain body instead of nothing.
		rec.state = SHEET_FAILED
		push_warning("[content] %s: could not decode sprite sheet '%s'" % [rec.char, rec.key])
		return
	rec.tex.set_image(img)
	rec.state = SHEET_LOADED
	if bool(rec.compact):
		_sheet_compact += 1
	if not rec.erase("swap"):
		for u in rec.users:
			u.pending = maxi(int(u.pending) - 1, 0)
	if Perf.on:
		Perf.decode_usec += int(rec.get("usec", 0))
		Perf.decode_count += 1
		Perf.decode_pixels += px


## The pixels of one frame of a sprite (a region of its sheet), whatever form the sheet's texture is in.
static func frame_image(frame: Texture2D) -> Image:
	var at := frame as AtlasTexture
	var img: Image = at.atlas.get_image() if at != null and at.atlas != null else (frame.get_image() if frame != null else null)
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	return img.get_region(Rect2i(at.region)) if at != null else img


# ---------------------------------------------------------- compact copies ---
# The copies of the sheets in the graphics card's compressed format (see "sprite sheets" above). They are kept
# in user://cache/sheets, each named after the content of the file it was made from, so a changed file gets a
# new copy and an unchanged one is never compressed twice. Making one takes about as long as twenty sheets
# take to load, so it is done in the background, a sheet at a time, while no match is running.

const COMPACT_DIR := "user://cache/sheets"
const COMPACT_VERSION := 1
const COMPACT_KEEP := 3 << 30      # bytes of copies kept on disk; beyond that the oldest go

static var _compact_card := -1     # whether the graphics card shows BPTC textures (-1: not asked yet)
static var _compact_jobs: Array = []    # sheet records still to be looked at
static var _compact_job = null     # the one a worker thread has: {rec, key, bytes, task}, filled in by the thread
static var _compact_count := 0     # how many there were to look at, for compacting_progress()
static var _compact_made := 0
static var _compact_unavailable := false   # this build of the engine has no compressor


## Whether sheets are loaded from compact copies: the player's choice (Settings), on a card that can show them.
## Never without a window (--headless: tests, tools), where there is no video memory to save.
static func compact() -> bool:
	if _compact_card < 0:
		_compact_card = int(RenderingServer.has_os_feature("bptc") and DisplayServer.get_name() != "headless")
	return _compact_card == 1 and bool(Game.prefs.get("compact_textures", true))


## Has every sheet of the loaded characters looked at, and a compact copy made of those that lack one: pump()
## does it a sheet at a time. Call when the content has changed.
static func compress_sheets() -> void:
	_compact_jobs.clear()
	for id in Game.characters:
		var def = Game.characters[id]
		if def is Dictionary and def.get("sheets") is Dictionary:
			for rec in def.sheets.values():
				if bool(rec.deferred) and not rec.has("copied"):
					_compact_jobs.append(rec)
	_compact_count = _compact_jobs.size()


## How far compress_sheets() has got: 0..1, and 1 when nothing is left to do (or nothing can be done).
static func compacting_progress() -> float:
	if _compact_jobs.is_empty() or _compact_unavailable or not compact():
		return 1.0
	return clampf(1.0 - float(_compact_jobs.size()) / maxf(float(_compact_count), 1.0), 0.0, 0.99)


## Does all of compress_sheets() right now, on the calling thread, with a line of progress now and then
## (--compact_now). It doesn't matter here whether this machine's card can show the copies.
static func compress_sheets_now() -> void:
	compress_sheets()
	var n := _compact_jobs.size()
	var began := Time.get_ticks_msec()
	for i in n:
		if _compact_jobs[i].has("path"):
			_compact_jobs[i].bytes = FileAccess.get_file_as_bytes(str(_compact_jobs[i].path))
			_compact_jobs[i].erase("path")
		var job := {"key": _compact_jobs[i].key, "bytes": _compact_jobs[i].bytes}
		_compact_sheet(job)
		if job.has("unavailable"):
			print("[textures] this build of the engine cannot compress textures")
			break
		_compact_made += int(job.has("made"))
		if (i + 1) % maxi(n / 10, 1) == 0 or i == n - 1:
			print("[textures] %d of %d sheets looked at, %d compact copies made  (%.0f s)" % [i + 1, n, _compact_made, (Time.get_ticks_msec() - began) / 1000.0])
	_compact_jobs.clear()
	_trim_compact()


## Loads again the sheets of these characters that are not in the form wanted now: as they came out of their
## files although a compact copy exists by now, or compact although that was switched off. The texture a sheet
## has stays on screen until the other one is there.
static func refresh_sheets(ids: Array) -> void:
	var want := compact()
	for id in ids:
		var def = Game.characters.get(id)
		if not (def is Dictionary) or not (def.get("sheets") is Dictionary):
			continue
		for rec in def.sheets.values():
			if int(rec.state) != SHEET_LOADED or not bool(rec.deferred) or bool(rec.get("compact", false)) == want:
				continue
			if want and not (rec.has("copy") and FileAccess.file_exists(str(rec.copy))):
				continue
			rec.swap = true
			_queue_sheet(rec)


## Called by pump(): takes the finished copy from its worker thread and gives it the next sheet - unless a match
## is running, sheets are being loaded or characters are being sent to or fetched from another player, all of
## which the compressor (it uses every processor) would slow down.
static func _pump_compact() -> void:
	if _compact_job != null:
		if not WorkerThreadPool.is_task_completed(int(_compact_job.task)):
			return
		WorkerThreadPool.wait_for_task_completion(int(_compact_job.task))
		var job: Dictionary = _compact_job
		_compact_job = null
		if job.has("unavailable"):
			_compact_unavailable = true
			_compact_jobs.clear()
			return
		job.rec.copy = job.copy
		job.rec.copied = true
		_compact_made += int(job.has("made"))
		if _compact_jobs.is_empty():
			if _compact_made > 0:
				WorkerThreadPool.add_task(_trim_compact, false, "Compact sprite sheets: tidy up")
			if Perf.on:
				Perf.note("sprites: no sheet left to look at for a compact copy (%d made in this run)" % _compact_made)
	if _compact_jobs.is_empty() or _compact_unavailable or Game.in_match or Game.exchanging_content() \
			or not _sheet_queue.is_empty() or not _sheet_busy.is_empty() or not compact():
		return
	# The characters picked in the lobby come first: theirs are the sheets the next match loads.
	var picked := Game.players.values().map(func(p): return str(p.get("character", "")))
	var at := _compact_jobs.size() - 1
	for i in _compact_jobs.size():
		if _compact_jobs[i].char in picked:
			at = i
			break
	var rec: Dictionary = _compact_jobs.pop_at(at)
	_compact_job = {"rec": rec, "key": rec.key, "bytes": rec.bytes}
	_compact_job.task = WorkerThreadPool.add_task(_compact_sheet.bind(_compact_job), false, "Compact sprite sheet")


## Waits for the copy that is being made (the game is quitting).
static func stop_compacting() -> void:
	_compact_jobs.clear()
	if _compact_job != null:
		WorkerThreadPool.wait_for_task_completion(int(_compact_job.task))
		_compact_job = null


## Any thread: makes the compact copy of one sheet file unless it is there already. Only `job` is touched:
## {key (the file's name), bytes} in; copy (its path), made (if it was made now), unavailable (if this engine
## can't compress) out.
static func _compact_sheet(job: Dictionary) -> void:
	job.copy = _compact_path(job.bytes)
	if FileAccess.file_exists(job.copy):
		return
	var img := Image.new()
	if _decode(img, job.key, job.bytes) != OK or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	# The format is made of blocks of 4 x 4 pixels: a sheet that doesn't end on one gets empty pixels added
	# (the frames keep their places).
	var w := (img.get_width() + 3) & ~3
	var h := (img.get_height() + 3) & ~3
	if w != img.get_width() or h != img.get_height():
		img.crop(w, h)
	if img.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGBA) != OK or img.get_format() != Image.FORMAT_BPTC_RGBA:
		job.unavailable = true
		return
	# The file: width, height and the size of the texture data (4 bytes each), then that data packed with zstd
	# (the empty parts of a sheet pack to almost nothing).
	DirAccess.make_dir_recursive_absolute(COMPACT_DIR)
	var tmp := "%s.%d.tmp" % [job.copy, OS.get_process_id()]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	var data := img.get_data()
	f.store_32(w)
	f.store_32(h)
	f.store_32(data.size())
	f.store_buffer(data.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
	# Another copy of the game may have made the same file meanwhile: then that one stays.
	if DirAccess.rename_absolute(tmp, job.copy) == OK:
		job.made = true
	else:
		DirAccess.remove_absolute(tmp)


## Where the compact copy of a file with this content is kept.
static func _compact_path(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		ctx.update(bytes)
	return "%s/%s.bptc%d" % [COMPACT_DIR, ctx.finish().hex_encode().substr(0, 40), COMPACT_VERSION]


## Any thread: the image in a compact copy, null if the file isn't there or isn't what it should be.
static func _read_compact(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 13:
		return null
	var w := bytes.decode_u32(0)
	var h := bytes.decode_u32(4)
	var n := bytes.decode_u32(8)
	# A block of 4 x 4 pixels takes 16 bytes: a byte a pixel.
	if w <= 0 or h <= 0 or w % 4 != 0 or h % 4 != 0 or n != w * h:
		return null
	var data := bytes.slice(12).decompress(n, FileAccess.COMPRESSION_ZSTD)
	return Image.create_from_data(w, h, false, Image.FORMAT_BPTC_RGBA, data) if data.size() == n else null


## Any thread: removes the oldest copies once all of them together take more than COMPACT_KEEP, and what an
## interrupted run left behind.
static func _trim_compact() -> void:
	if not DirAccess.dir_exists_absolute(COMPACT_DIR):
		return
	var files := []
	var total := 0
	for name in DirAccess.get_files_at(COMPACT_DIR):
		var path := COMPACT_DIR + "/" + name
		var age := Time.get_unix_time_from_system() - FileAccess.get_modified_time(path)
		if name.ends_with(".tmp"):
			if age > 3600.0:
				DirAccess.remove_absolute(path)
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		files.append([age, path, f.get_length()])
		total += f.get_length()
	files.sort_custom(func(a, b): return a[0] > b[0])
	for entry in files:
		if total <= COMPACT_KEEP:
			break
		DirAccess.remove_absolute(entry[1])
		total -= int(entry[2])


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
