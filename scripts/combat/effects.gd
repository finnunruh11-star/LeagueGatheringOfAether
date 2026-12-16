class_name Effects
extends RefCounted
## Runs effect lists from character and item JSON. Host-only (clients just see results).
##
## Context ("ctx") keys: caster, team, target, pos, origin, dir, ability (display name),
## src_slot (q/w/e/r, passive, item, attack), rank, item, item_slot, char, color, range, i,
## plus event values (dmg, dtype, crit_hit, is_attack, ..., dmg_info, amount, cast_slot).
## Any number may be an expression ("60 + 0.8 * ap") or a per-rank array ([60, 90, 120]).
## Expressions can also call the helper functions in Env (has('x'), stacks('x'), ...).

const VARS := [
	"ad", "ap", "level", "hp", "max_hp", "missing_hp", "armor", "speed", "size",
	"t_hp", "t_max_hp", "t_missing_hp", "t_armor", "dist", "i", "time", "ally",
	"rank", "mana", "max_mana", "mr", "ms", "as", "bonus_as", "crit", "ah", "lethality",
	"bonus_ad", "base_ad", "bonus_hp", "base_hp", "bonus_armor", "bonus_mr", "ranged", "melee",
	"t_mr", "t_mana", "t_max_mana", "t_champion", "t_minion", "t_structure", "t_ranged", "t_level", "t_bonus_hp", "t_ms",
	"dmg", "dtype", "crit_hit", "is_attack", "is_ability", "is_dot", "is_aoe", "slot", "amount",
	"in_combat", "combat_time", "since_hit", "since_combat", "gold", "kills", "deaths", "assists", "energy", "legendaries", "moving",
	"cc", "t_self", "at_base", "t_summon", "dmg_raw", "shield", "t_shield", "t_ward", "bond", "t_bond",
	"t_monster", "t_large_monster", "t_epic", "cast_dist",
	"charge",
]
const DAMAGE_TYPES := ["physical", "magic", "true"]
const FORMULA_WORDS := [
	"and", "or", "not", "true", "false", "if", "else",
	"abs", "min", "max", "clamp", "floor", "ceil", "round", "sqrt", "pow", "sign", "int", "float",
	"sin", "cos", "tan", "asin", "acos", "atan", "atan2", "log", "exp", "lerp", "inverse_lerp",
	"fmod", "fposmod", "posmod", "snapped", "smoothstep", "PI", "TAU", "randf", "randf_range", "randi_range",
	"has", "t_has", "t_has_any", "stacks", "t_stacks", "counter", "stat", "t_stat", "base", "bonus",
	"near_allies", "near_enemies", "near_units", "iff", "cd", "cd_total", "pre", "h_stat", "h_hp",
	"h_dist", "has_item", "item_count", "empowered", "rank_of", "hurt_allies",
	"t_facing_away",
]


## Functions usable inside expressions, e.g. "has('spellblade')" or "30 * t_stacks('kraken')".
class Env extends RefCounted:
	var ctx: Dictionary = {}

	func _status(u: Unit, id: String, source = null) -> Dictionary:
		if ctx.has("_preview_statuses") and ctx._preview_statuses.has(u):
			for s: Dictionary in ctx._preview_statuses[u]:
				if (s.get("id", "") == id or s.type == id) and (source == null or s.get("source") == source):
					return s
			return {}
		return u.find_status(id, source)

	func _u(k: String) -> Unit:
		var u = ctx.get(k)
		return u if is_instance_valid(u) and u is Unit else null

	func has(id: String) -> bool:
		var c := _u("caster")
		return c != null and not _status(c, id).is_empty()

	func t_has(id: String) -> bool:
		var t := _u("target")
		return t != null and (not _status(t, id, _u("caster")).is_empty() \
			or (not ctx.has("_preview_statuses") and t.has_status(id)))

	func t_has_any(id: String) -> bool:
		var t := _u("target")
		return t != null and not _status(t, id).is_empty()

	func stacks(id: String) -> float:
		var c := _u("caster")
		if c == null:
			return 0.0
		var s := _status(c, id)
		return float(s.get("stacks", 1)) if not s.is_empty() else 0.0

	func t_stacks(id: String) -> float:
		var t := _u("target")
		if t == null:
			return 0.0
		var s := _status(t, id, _u("caster"))
		return float(s.get("stacks", 1)) if not s.is_empty() else 0.0

	func counter(id: String) -> float:
		var c := _u("caster")
		return float(c.counters.get(id, 0.0)) if c is Champion else 0.0

	func empowered(slot: String) -> bool:
		var c := _u("caster")
		return c is Champion and bool(c.empowered.get(slot, false))

	func stat(n: String) -> float:
		var c := _u("caster")
		return float(c.stats.get(n, 0.0)) if c != null else 0.0

	func t_stat(n: String) -> float:
		var t := _u("target")
		return float(t.stats.get(n, 0.0)) if t != null else 0.0

	func base(n: String) -> float:
		var c := _u("caster")
		return float(c.base_stats.get(n, 0.0)) if c != null else 0.0

	func bonus(n: String) -> float:
		var c := _u("caster")
		return float(c.stats.get(n, 0.0)) - float(c.base_stats.get(n, 0.0)) if c != null else 0.0

	## Allied champions near the caster (not counting the caster).
	func near_allies(r: float) -> int:
		return _count(r, true, true)

	## Enemy champions near the caster (optionally not counting ones carrying your mark `without`).
	func near_enemies(r: float, without := "") -> int:
		return _count(r, false, true, without)

	func hurt_allies(r: float, frac: float) -> int:
		var c := _u("caster")
		if c == null or Game.world == null:
			return 0
		var n := 0
		for u in Game.world.units:
			if u == c or u.dead or not u.is_champion or u.team != c.team:
				continue
			if u.global_position.distance_to(c.global_position) <= r and u.hp < u.stats.max_hp * frac:
				n += 1
		return n

	## Enemy units (champions, minions, summons) near the caster. Jungle monsters don't count.
	func near_units(r: float) -> int:
		return _count(r, false, false)

	func _count(r: float, allies: bool, champs: bool, without := "") -> int:
		var c := _u("caster")
		if c == null or Game.world == null:
			return 0
		var n := 0
		for u in Game.world.units:
			if u == c or u.dead or u.is_structure or (champs and not u.is_champion) or (u.team == c.team) != allies or u is Monster:
				continue
			if without != "" and not u.find_status(without, c).is_empty():
				continue
			if u.global_position.distance_to(c.global_position) <= r:
				n += 1
		return n

	## Expression stand-in for "a if c else b" (see Effects._ternary).
	func iff(c, a, b):
		return a if c else b

	func cd(slot: String) -> float:
		var c := _u("caster")
		return float(c.cooldowns.get(slot, 0.0)) if c is Champion else 0.0

	## Full cooldown of the slot's last cast (for "refund X% of the ultimate's cooldown").
	func cd_total(slot: String) -> float:
		var c := _u("caster")
		return float(c.cd_total.get(slot, 0.0)) if c is Champion else 0.0

	## A stat before multipliers (stats_mult / buff multiply) were applied, e.g. Guinsoo's crit conversion.
	func pre(n: String) -> float:
		var c := _u("caster")
		return float(c.pre_mult.get(n, c.stats.get(n, 0.0))) if c != null else 0.0

	## The unit carrying the buff/mark whose trigger is running.
	func h_stat(n: String) -> float:
		var h := _u("holder")
		return float(h.stats.get(n, 0.0)) if h != null else 0.0

	func h_hp() -> float:
		var h := _u("holder")
		return h.hp if h != null else 0.0

	## Distance between the buff's holder and the one who gave it.
	func h_dist() -> float:
		var h := _u("holder")
		var c := _u("caster")
		return h.global_position.distance_to(c.global_position) if h != null and c != null else 0.0

	func has_item(id: String) -> bool:
		var c := _u("caster")
		return c is Champion and c.has_item(id)

	func item_count(rarity: String) -> int:
		var c := _u("caster")
		return c.count_items(rarity) if c is Champion else 0

	## Your current rank in an ability ("q"... "r"), e.g. inside passive triggers where `rank` is your level.
	func rank_of(slot: String) -> float:
		var c := _u("caster")
		return float(c.ranks.get(slot, 0)) if c is Champion else 0.0

	## True if the target looks away from you (you are behind it), e.g. a dash crit from behind.
	func t_facing_away() -> bool:
		var c := _u("caster")
		var t := _u("target")
		if c == null or t == null:
			return false
		var away: Vector2 = t.global_position - c.global_position
		if away.length() < 20.0:
			away = Vector2(ctx.get("dir", Vector2.RIGHT))
		return Vector2.from_angle(t.face_angle).dot(away.normalized()) > 0.0


static var _cache := {}
static var _bad := {}
static var _failed := {}
static var _env: Env = null
static var _formula_token: RegEx


static func num(v, ctx: Dictionary, def := 0.0) -> float:
	if v == null:
		return def
	if v is float or v is int:
		return float(v)
	if v is bool:
		return 1.0 if v else 0.0
	if v is Array:
		if v.is_empty():
			return def
		return num(v[clampi(int(ctx.get("rank", 1)) - 1, 0, v.size() - 1)], ctx, def)
	if v is String:
		if v.is_valid_float():
			return v.to_float()
		var pinned = _needle_num(v, ctx)
		if pinned != null:
			return pinned
		var r = _eval(v, ctx)
		if r is bool:
			return 1.0 if r else 0.0
		if r is float or r is int:
			return float(r)
	return def


## Pithing Needle (and Anathema's Chains): the chosen enemy's formulas can't scale with the holder's stats.
## This works for every number any effect computes (damage, durations, slows, conditions, damage types...),
## including characters and items that don't exist yet: whenever a formula with the chosen enemy as caster
## and the holder as target (or as the "holder" of a mark/buff) reads something about the holder, each
## thing it reads is tried at 0 and at 9999 and the value best for the holder is used (normally the
## lowest). Nothing has to be marked up by whoever writes the formula. What it reads is found from the
## formula's text:
##   - every target variable "t_..." (also ones added to VARS later) except NEEDLE_KEEP_VARS,
##   - every stat named in a call like t_stat('lethality') / h_stat('tenacity') except NEEDLE_KEEP_STATS,
##   - any other function starting with "t_" or "h_" (except NEEDLE_KEEP_FUNCS): then all of the
##     holder's stats are pinned together, since we can't know which one it reads.
## Stats are pinned by swapping the holder's whole stats dictionary for the evaluation, so every way of
## reading them is caught. Health (and shields) and what kind of unit the holder is still count.
const NEEDLE_MARK := "pithing_needle_mark"
const NEEDLE_LOW := 0.0
const NEEDLE_HIGH := 9999.0
const NEEDLE_KEEP_VARS := ["t_hp", "t_max_hp", "t_missing_hp", "t_bonus_hp", "t_shield", "t_bond", "t_champion",
	"t_minion", "t_structure", "t_ranged", "t_self", "t_summon", "t_ward", "t_monster", "t_large_monster", "t_epic"]
const NEEDLE_KEEP_STATS := ["max_hp", "hp_regen", "hp_regen_percent"]
const NEEDLE_KEEP_FUNCS := ["t_has", "t_has_any", "t_stacks", "t_facing_away", "h_hp", "h_dist"]
## Target variables that are really stats: pinned through the stats swap.
const NEEDLE_STAT_VARS := {"t_armor": "armor", "t_mr": "magic_resist", "t_ms": "move_speed", "t_max_mana": "max_mana"}
const NEEDLE_MAX_KEYS := 8
static var _needle_keys := {}      # formula -> Array of pins it needs ("t_level", "stat:armor", "*")
static var _needle_frame := -1
static var _needle_any := false
static var _ident_re: RegEx
static var _statarg_re: RegEx


## Whether `c`'s formulas against `t` fall under t's Pithing Needle (t chose c with it). Summons count as
## their owner.
static func needled(c, t) -> bool:
	if not (is_instance_valid(c) and c is Unit and is_instance_valid(t) and t is Champion and c != t):
		return false
	var f := Engine.get_physics_frames()
	if f != _needle_frame:
		# Cheap early-out: nobody owns the item, nothing to do.
		_needle_frame = f
		_needle_any = Game.world != null and Game.world.champions.values().any(func(ch): return is_instance_valid(ch) \
			and (ch.has_item("pithing_needle") or ch.has_item("anathemas_chains")))
	if not _needle_any:
		return false
	var src: Unit = c
	if c is Summon and is_instance_valid(c.owner_unit):
		src = c.owner_unit
	return not src.find_status(NEEDLE_MARK, t).is_empty() and (t.has_item("pithing_needle") or t.has_item("anathemas_chains"))


## The holder a formula in `ctx` must be protected from reading, or null.
static func _needle_unit(ctx: Dictionary) -> Unit:
	if ctx.has("_needle"):
		return null   # already pinning (no nesting)
	var c = ctx.get("caster")
	for k in ["target", "holder"]:
		var u = ctx.get(k)
		if needled(c, u):
			return u
	return null


## What a formula reads about its target/holder (cached per formula text).
static func _needle_pins(v: String) -> Array:
	if _needle_keys.has(v):
		return _needle_keys[v]
	if _ident_re == null:
		_ident_re = RegEx.create_from_string("(?<![A-Za-z0-9_'\"])([th]_[A-Za-z0-9_]+)\\s*(\\()?")
		_statarg_re = RegEx.create_from_string("(?<![A-Za-z0-9_])([th]_[A-Za-z0-9_]+)\\s*\\(\\s*['\"]([A-Za-z0-9_]+)['\"]")
	var keys: Array = []
	for m in _ident_re.search_all(v):
		var id := m.get_string(1)
		var call := m.get_string(2) != ""
		var key := ""
		if call:
			if id in ["t_stat", "h_stat"] or id in NEEDLE_KEEP_FUNCS:
				continue
			key = "*"   # an unknown function about the holder: pin everything
		elif id in VARS and not id in NEEDLE_KEEP_VARS:
			key = "stat:" + NEEDLE_STAT_VARS[id] if NEEDLE_STAT_VARS.has(id) else id
		if key != "" and not keys.has(key):
			keys.append(key)
	for m in _statarg_re.search_all(v):
		var n := m.get_string(2)
		if m.get_string(1) in NEEDLE_KEEP_FUNCS:
			continue   # status ids (t_has('x')) aren't stats
		if not n in NEEDLE_KEEP_STATS and not keys.has("stat:" + n):
			keys.append("stat:" + n)
	if keys.size() > NEEDLE_MAX_KEYS:
		keys = keys.slice(0, NEEDLE_MAX_KEYS - 1) + ["*"]
	_needle_keys[v] = keys
	return keys


## Runs formula `v` once for every combination of 0 / 9999 for what it reads about `u`.
## Returns the raw results (null ones dropped).
static func _needle_runs(v: String, ctx: Dictionary, u: Unit, keys: Array) -> Array:
	var real: Dictionary = u.stats
	var out: Array = []
	for mask in 1 << keys.size():
		var pin := {}
		for i in keys.size():
			pin[keys[i]] = NEEDLE_HIGH if mask & (1 << i) else NEEDLE_LOW
		var fake := real.duplicate()
		for k in fake:
			if k in NEEDLE_KEEP_STATS or not (fake[k] is float or fake[k] is int):
				continue
			if pin.has("stat:" + k):
				fake[k] = pin["stat:" + k]
			elif pin.has("*"):
				fake[k] = pin["*"]
		ctx["_needle"] = pin
		ctx["_needle_u"] = u
		u.stats = fake
		var r = _eval(v, ctx)
		u.stats = real
		ctx.erase("_needle")
		ctx.erase("_needle_u")
		if r != null:
			out.append(r)
	return out


## num() under a Pithing Needle: the lowest value (or the highest where ctx._needle_dir < 0, e.g. the
## enemy's own damage reduction when the holder hits them). Returns null if no pin applies.
static func _needle_num(v: String, ctx: Dictionary):
	var u := _needle_unit(ctx)
	if u == null:
		return null
	var keys := _needle_pins(v)
	if keys.is_empty():
		return null
	var best = null
	var lowest := float(ctx.get("_needle_dir", 1)) >= 0.0
	for r in _needle_runs(v, ctx, u, keys):
		var f := (1.0 if r else 0.0) if r is bool else (float(r) if r is float or r is int else NAN)
		if is_nan(f):
			continue
		if best == null or (f < best if lowest else f > best):
			best = f
	return best


## Kept for callers of the first version: every num() is protected now.
static func dmg_num(v, ctx: Dictionary, def := 0.0) -> float:
	return num(v, ctx, def)


## Tooltip text with live numbers: every {expression} is replaced by its value for `ctx`
## (caster, rank), e.g. "deals {40 + 0.4 * ap} magic damage". Text without braces is unchanged.
static func fill_text(text: String, ctx: Dictionary) -> String:
	if text.find("{") < 0:
		return text
	# {?condition}text{/?}: the text is only shown while the condition is true (e.g. an unlocked upgrade).
	if text.find("{?") >= 0:
		var cond := RegEx.create_from_string("(?s)\\{\\?([^{}]*)\\}(.*?)\\{/\\?\\}")
		for m in cond.search_all(text):
			text = text.replace(m.get_string(0), m.get_string(2) if num(m.get_string(1), ctx, 0.0) != 0.0 else "")
	var re := RegEx.create_from_string("\\{([^{}]*)\\}")
	var out: String = text
	for m in re.search_all(text):
		var v: float = num(m.get_string(1), ctx, 0.0)
		var shown: String = str(roundi(v)) if absf(v - roundf(v)) < 0.05 or absf(v) >= 20.0 else "%.1f" % v
		out = out.replace(m.get_string(0), shown)
	return out


## A damage type: "physical" / "magic" / "true", or an expression returning one of them,
## e.g. "'physical' if ad > ap else 'magic'".
static func damage_type(v, ctx: Dictionary, def := "magic") -> String:
	if v == null:
		return def
	var s := str(v)
	if s in DAMAGE_TYPES:
		return s
	var nu := _needle_unit(ctx)
	if nu != null and not _needle_pins(s).is_empty():
		# Under a Pithing Needle a damage type picked from the holder's stats is the one they resist best.
		var best := ""
		var bm := INF
		for r2 in _needle_runs(s, ctx, nu, _needle_pins(s)):
			var t2 := str(r2)
			if not t2 in DAMAGE_TYPES:
				continue
			var src: Unit = ctx.get("caster")
			var m := 1.0 if t2 == "true" else nu._mitigation(nu.stats.armor if t2 == "physical" else nu.stats.magic_resist, src, t2 == "physical")
			if m < bm:
				bm = m
				best = t2
		if best != "":
			return best
	var r = _eval(s, ctx)
	var out := str(r) if r is String or r is StringName else ""
	return out if out in DAMAGE_TYPES else def


## Runs an expression (parsed once, then cached) and returns its raw result, or null if it
## is invalid or fails.
static func _eval(v: String, ctx: Dictionary):
	if _bad.has(v):
		return null
	var e: Expression = _cache.get(v)
	if e == null:
		if not _valid_formula(v):
			_bad[v] = true
			push_warning("Unsupported formula syntax: " + v.left(120))
			return null
		e = Expression.new()
		if e.parse(_ternary(v), VARS) != OK:
			_bad[v] = true
			push_warning("Bad expression \"%s\": %s" % [v, e.get_error_text()])
			return null
		_cache[v] = e
	if _env == null:
		_env = Env.new()
	var prev := _env.ctx
	_env.ctx = ctx
	var r = e.execute(_values(ctx), _env, false)
	_env.ctx = prev
	if e.has_execute_failed():
		if not _failed.has(v):
			_failed[v] = true
			push_warning("Expression failed \"%s\": %s" % [v, e.get_error_text()])
		return null
	return r


## Expression can call methods on its base instance; allow only formula tokens and our helpers.
static func _valid_formula(text: String) -> bool:
	if text.length() > 4096:
		return false
	if _formula_token == null:
		_formula_token = RegEx.create_from_string(r"""\s+|[A-Za-z_][A-Za-z_0-9]*|(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?|'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|==|!=|<=|>=|&&|\|\||[-+*/%(),\[\]<>!]""")
	var end := 0
	for token in _formula_token.search_all(text):
		if token.get_start() != end:
			return false
		end = token.get_end()
		var word := token.get_string()
		if word.is_valid_ascii_identifier() and not word in VARS and not word in FORMULA_WORDS:
			return false
	return end == text.length()


## Godot's Expression has no "a if c else b": rewrite it to iff(c, a, b) before parsing.
## Works inside brackets and function arguments and chains like "1 if x else 2 if y else 3".
static func _ternary(s: String) -> String:
	if s.find(" if ") < 0:
		return s
	var parts := PackedStringArray()
	for p in _split_top(s):
		parts.append(_ternary_one(p))
	return ",".join(parts)


static func _ternary_one(s: String) -> String:
	var out := ""
	var i := 0
	while i < s.length():
		var ch := s[i]
		if ch == "(" or ch == "[":
			var close := _match_close(s, i)
			if close < 0:
				return s
			out += ch + _ternary(s.substr(i + 1, close - i - 1)) + s[close]
			i = close + 1
		elif ch == "'" or ch == "\"":
			var q := s.find(ch, i + 1)
			if q < 0:
				q = s.length() - 1
			out += s.substr(i, q - i + 1)
			i = q + 1
		else:
			out += ch
			i += 1
	var ip := _find_word(out, "if", 0)
	if ip < 0:
		return out
	var ep := _find_word(out, "else", ip + 2)
	if ep < 0:
		return out
	return "iff(%s, %s, %s)" % [out.substr(ip + 2, ep - ip - 2).strip_edges(), out.substr(0, ip).strip_edges(),
		_ternary_one(out.substr(ep + 4)).strip_edges()]


## Splits at commas that are not inside brackets or quotes.
static func _split_top(s: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var quote := ""
	var start := 0
	for i in s.length():
		var ch := s[i]
		if quote != "":
			if ch == quote:
				quote = ""
		elif ch == "'" or ch == "\"":
			quote = ch
		elif ch == "(" or ch == "[" or ch == "{":
			depth += 1
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
		elif ch == "," and depth == 0:
			parts.append(s.substr(start, i - start))
			start = i + 1
	parts.append(s.substr(start))
	return parts


static func _match_close(s: String, open: int) -> int:
	var depth := 0
	var quote := ""
	for i in range(open, s.length()):
		var ch := s[i]
		if quote != "":
			if ch == quote:
				quote = ""
		elif ch == "'" or ch == "\"":
			quote = ch
		elif ch == "(" or ch == "[" or ch == "{":
			depth += 1
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
			if depth == 0:
				return i
	return -1


## Index of the keyword `w` outside brackets/quotes, as a whole word, or -1.
static func _find_word(s: String, w: String, from: int) -> int:
	var depth := 0
	var quote := ""
	for i in range(from, s.length()):
		var ch := s[i]
		if quote != "":
			if ch == quote:
				quote = ""
		elif ch == "'" or ch == "\"":
			quote = ch
		elif ch == "(" or ch == "[" or ch == "{":
			depth += 1
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
		elif depth == 0 and s.substr(i, w.length()) == w:
			var before := s[i - 1] if i > 0 else " "
			var after := s[i + w.length()] if i + w.length() < s.length() else " "
			if not _word_char(before) and not _word_char(after):
				return i
	return -1


static func _word_char(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")


static func _values(ctx: Dictionary) -> Array:
	# "stats_from": whose stats the formulas read (a reflected projectile keeps its thrower's numbers).
	var c = ctx.get("stats_from") if is_instance_valid(ctx.get("stats_from")) else ctx.get("caster")
	var t = ctx.get("target")
	var cv: bool = is_instance_valid(c) and c is Unit
	var tv: bool = is_instance_valid(t) and t is Unit
	var vals := []
	vals.resize(VARS.size())
	vals.fill(0.0)
	if cv:
		var s: Dictionary = c.stats
		var b: Dictionary = c.base_stats
		vals[0] = s.attack_damage
		vals[1] = s.ability_power
		vals[2] = float(c.get_level())
		vals[3] = c.hp
		vals[4] = s.max_hp
		vals[5] = s.max_hp - c.hp
		vals[6] = s.armor
		vals[7] = s.move_speed
		vals[8] = s.size
		vals[18] = c.mana
		vals[19] = s.max_mana
		vals[20] = s.magic_resist
		vals[21] = s.move_speed
		vals[22] = s.attack_speed
		vals[23] = s.bonus_attack_speed
		vals[24] = s.crit_chance
		vals[25] = s.ability_haste
		vals[26] = s.lethality
		vals[27] = s.attack_damage - b.attack_damage
		vals[28] = b.attack_damage
		vals[29] = s.max_hp - b.max_hp
		vals[30] = b.max_hp
		vals[31] = s.armor - b.armor
		vals[32] = s.magic_resist - b.magic_resist
		var rng: bool = c.attack_def.get("ranged", false)
		vals[33] = 1.0 if rng else 0.0
		vals[34] = 0.0 if rng else 1.0
		var now: float = Game.world.time if Game.world != null else 0.0
		vals[54] = 1.0 if c.in_combat() else 0.0
		vals[55] = now - c.combat_start if c.in_combat() else 0.0
		vals[56] = now - c.hurt_t
		vals[57] = now - c.combat_t
		if c is Champion:
			vals[58] = c.gold
			vals[59] = float(c.kills)
			vals[60] = float(c.deaths)
			vals[61] = float(c.assists)
			vals[62] = c.energy
			vals[63] = float(c.count_items("legendary") + c.count_items("prismatic"))
		vals[64] = 1.0 if c.velocity.length() > 20.0 else 0.0
	else:
		vals[2] = 1.0
		vals[4] = 1.0
		vals[8] = 1.0
	if tv:
		vals[9] = float(ctx.get("_preview_hp", t.hp))
		vals[10] = t.stats.max_hp
		vals[11] = t.stats.max_hp - float(vals[9])
		vals[12] = t.stats.armor
		vals[35] = t.stats.magic_resist
		vals[36] = t.mana
		vals[37] = t.stats.max_mana
		vals[38] = 1.0 if t.is_champion else 0.0
		vals[39] = 1.0 if t is Minion else 0.0
		vals[40] = 1.0 if t.is_structure else 0.0
		vals[41] = 1.0 if t.attack_def.get("ranged", false) else 0.0
		vals[42] = float(t.get_level())
		vals[43] = t.stats.max_hp - t.base_stats.max_hp
		vals[44] = t.stats.move_speed
	else:
		vals[10] = 1.0
	vals[13] = c.global_position.distance_to(t.global_position) if cv and tv else 0.0
	vals[14] = float(ctx.get("i", 0))
	vals[15] = Game.world.time if Game.world != null else 0.0
	vals[16] = 1.0 if tv and int(t.team) == int(ctx.get("team", -1)) else 0.0
	vals[17] = float(ctx.get("rank", 1))
	vals[45] = float(ctx.get("dmg", 0.0))
	vals[46] = str(ctx.get("dtype", ""))
	vals[47] = 1.0 if ctx.get("crit_hit", false) else 0.0
	vals[48] = 1.0 if ctx.get("is_attack", false) else 0.0
	vals[49] = 1.0 if ctx.get("is_ability", false) else 0.0
	vals[50] = 1.0 if ctx.get("is_dot", false) else 0.0
	vals[51] = 1.0 if ctx.get("is_aoe", false) else 0.0
	vals[52] = str(ctx.get("cast_slot", ""))
	vals[53] = float(ctx.get("amount", 0.0))
	vals[65] = str(ctx.get("cc", ""))
	vals[66] = 1.0 if cv and tv and c == t else 0.0
	if cv and Game.world != null and Game.world.map != null:
		vals[67] = 1.0 if c.global_position.distance_to(Game.world.map.spawn_point(c.team)) <= Game.world.map.fountain_radius * 1.25 else 0.0
	vals[68] = 1.0 if tv and t is Summon else 0.0
	vals[69] = float(ctx.get("dmg_raw", ctx.get("dmg", 0.0)))
	vals[70] = c.shield if cv else 0.0
	vals[71] = t.shield if tv else 0.0
	vals[72] = 1.0 if tv and t.is_ward else 0.0
	vals[73] = c.bond if cv else 0.0
	vals[74] = t.bond if tv else 0.0
	if tv and t is Monster:
		vals[75] = 1.0
		vals[76] = 1.0 if t.large else 0.0
		vals[77] = 1.0 if t.epic else 0.0
	# cast_dist: from the caster to the aimed point (ground-targeted abilities, e.g. a crescent at that distance).
	if cv and ctx.get("pos") is Vector2:
		vals[78] = c.global_position.distance_to(ctx.pos)
	vals[79] = float(ctx.get("charge", 0.0))
	var pin = ctx.get("_needle")
	if pin is Dictionary and ctx.get("_needle_u") == t:
		for k in pin:
			var vi := VARS.find(k)
			if vi >= 0:
				vals[vi] = float(pin[k])
	return vals


static func run(list, ctx: Dictionary) -> void:
	if list == null or Game.world == null:
		return
	if list is Dictionary:
		list = [list]
	if not (list is Array):
		return
	if int(ctx.get("_depth", 0)) > 16:
		return
	for e in list:
		if e is Dictionary:
			_one(e, ctx)


static func sub(ctx: Dictionary, changes := {}) -> Dictionary:
	var c := ctx.duplicate()
	c["_depth"] = int(ctx.get("_depth", 0)) + 1
	c.merge(changes, true)
	return c


static func _one(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	if e.has("chance") and randf() > num(e["chance"], ctx, 1.0):
		return
	if e.has("if") and num(e["if"], ctx, 1.0) == 0.0:
		return
	var type := str(e.get("type", ""))
	var rmult := float(ctx.get("rank_mult", 1.0))
	match type:
		"damage":
			var u := _unit(e, ctx)
			if u and not _blocked(u, ctx, bool(e.get("spellshieldable", false))):
				var amt := dmg_num(e.get("amount"), ctx, 50.0) * rmult
				var hit := _hit(e, ctx, u)
				hit.cast = int(ctx.get("cast_id", 0))   # shared by every hit of one ability cast (kits' "dealt" hook)
				var c := _caster(ctx)
				if bool(e.get("can_crit", false)) and c and randf() < c.stats.crit_chance:
					amt *= c.stats.crit_damage
					hit.crit = true
				# "force_crit": an expression; while true the hit always crits (your crit damage).
				if e.has("force_crit") and c and not hit.get("crit", false) and num(e.force_crit, ctx, 0.0) != 0.0:
					amt *= c.stats.crit_damage
					hit.crit = true
				if e.has("vamp"):
					hit.vamp = num(e.vamp, ctx, 0.0)
				if bool(e.get("dot", false)):
					hit.dot = true
				if bool(e.get("no_wake", false)):   # doesn't wake a sleeping target (Darkrai's passive)
					hit.no_wake = true
				var dealt := u.take_damage(amt, c, damage_type(e.get("damage_type"), ctx), hit)
				# "hitstop": a short cosmetic freeze of the attacker and the victim on a landed hit.
				if dealt > 0.0 and e.has("hitstop") and c:
					w.fx("hitstop", {"v": [c.net_id, u.net_id], "d": num(e.hitstop, ctx, 0.05), "p": u.global_position})
		"heal":
			var u := _unit(e, ctx)
			if u:
				var c := _caster(ctx)
				var amt := num(e.get("amount"), ctx, 50.0) * rmult
				if c:
					amt *= 1.0 + c.stats.get("heal_power", 0.0)
					if c.hooks.has("heal_mult"):
						amt *= float(c.hooks.heal_mult.call(c, ctx))
					if c is Champion and c.rune_state != null and c.rune_state.has(8224) and ctx.get("src_slot") == "r":
						amt *= 1.14
				var healed := u.heal(amt, c, bool(e.get("show", true)), bool(e.get("convert", true)))
				if c is Champion and u.is_champion and healed > 0.0 and not ctx.get("proc", false):
					PrismaticItems.support(c)
				if c and u != c and u.is_champion and healed > 0.0:
					c.trigger("heal_ally", u, null, {"amount": healed, "is_proc": bool(ctx.get("proc", false))})
					if c is Champion and c.rune_state != null: c.rune_state.support(u)
		"bond_of_life":
			var u := _unit(e, ctx)
			if u and (u.team == int(ctx.get("team", -1)) or not _blocked(u, ctx)):
				var cap := num(e.get("max"), ctx, float(u.stats.max_hp) * Unit.BOND_CAP)
				if e.has("set"):
					u.set_bond(num(e.get("set"), ctx, 0.0), cap)
				else:
					u.add_bond(num(e.get("amount"), ctx, 0.0), cap)
		"shield":
			var u := _unit(e, ctx)
			if u:
				var c := _caster(ctx)
				var amt: float = num(e.get("amount"), ctx, 100.0) * rmult * (1.0 + u.stats.get("heal_received", 0.0))
				if c:
					amt *= 1.0 + c.stats.get("heal_power", 0.0)
					if c is Champion and c.rune_state != null and c.rune_state.has(6363):
						amt *= 1.1
					if c is Champion and c.rune_state != null and c.rune_state.has(8224) and ctx.get("src_slot") == "r":
						amt *= 1.14
				if u is Champion and u != c and u.rune_state != null and u.rune_state.has(8453):
					amt *= 1.05
				if u.hp < u.stats.max_hp * 0.4 and ((u is Champion and u.rune_state != null and u.rune_state.has(8453)) or (c is Champion and c.rune_state != null and c.rune_state.has(8453))):
					amt *= 1.1
				for s in u.statuses:
					if s.type == "shield_break":
						amt *= 1.0 - clampf(s.amount, 0.0, 1.0)
				var dur := num(e.get("duration"), ctx, 3.0)
				var sh := {"type": "shield", "amount": amt, "time": dur, "dtype": str(e.get("damage_type", "all"))}
				if bool(e.get("quiet", false)):
					sh.quiet = true
				if bool(e.get("decay", false)):
					sh.decay = amt / maxf(dur, 0.1)
				_add(u, sh, e, ctx)
				if c is Champion and u.is_champion and amt > 0.0 and not ctx.get("proc", false):
					PrismaticItems.support(c)
				if c and u != c and u.is_champion:
					c.trigger("shield_ally", u, null, {"amount": amt, "is_proc": bool(ctx.get("proc", false))})
					if c is Champion and c.rune_state != null: c.rune_state.support(u)
		"shield_break":
			var u := _unit(e, ctx)
			if u:
				var f := clampf(num(e.get("amount"), ctx, 0.5), 0.0, 1.0)
				for s in u.statuses:
					if s.type == "shield":
						s.amount *= 1.0 - f
				var d := num(e.get("duration"), ctx, 0.0)
				if d > 0.0:
					_add(u, {"type": "shield_break", "amount": f, "time": d}, e, ctx)
		"fire_event":
			var c := _caster(ctx)
			var t = ctx.get("target")
			if c and is_instance_valid(t) and t is Unit and not t.dead:
				var ex := {"crit_hit": bool(ctx.get("crit_hit", false)), "onhit": true, "exclude": str(ctx.get("trigger_key", ""))}
				c.trigger(str(e.get("event", "attack")), t, null, ex)
		"stun", "root", "silence", "pin":
			var u := _unit(e, ctx)
			if u and not _blocked(u, ctx):
				var cc := {"type": type, "time": _cc_time(u, e, ctx, 1.0)}
				if type == "stun" and bool(e.get("suppress", false)):
					# Suppression (Wynn's R): a stun that ignores tenacity and that cleanses don't remove.
					cc.time = num(e.get("duration"), ctx, 1.0)
					cc.suppress = true
				_add(u, cc, e, ctx)
				_cc_event(type, u, ctx)
				if type == "pin":
					u.path = PackedVector2Array()
		"invulnerable", "stasis", "stealth", "untargetable", "busy", "no_summoners":
			var u := _unit(e, ctx)
			if u:
				var st := {"type": type, "time": num(e.get("duration"), ctx, 1.0)}
				# "buffer_casts" (on "busy"): ability keys pressed meanwhile are buffered instead of dropped.
				if type == "busy" and bool(e.get("buffer_casts", false)):
					st.buffer_casts = true
				_add(u, st, e, ctx)
				# "keep_orders" (on "busy"): the move / attack order survives and resumes afterwards (end lag).
				if (type == "stasis" or type == "busy") and not bool(e.get("keep_orders", false)):
					u.attack_target = null
					u.move_goal = null
		"spellshield":
			var u := _unit(e, ctx)
			if u:
				_add(u, {"type": "spellshield", "time": num(e.get("duration"), ctx, 9999.0)}, e, ctx)
		"grievous":
			var u := _unit(e, ctx)
			if u and not _blocked(u, ctx):
				_add(u, {"type": "grievous", "amount": clampf(num(e.get("amount"), ctx, 0.4), 0.0, 1.0),
					"time": num(e.get("duration"), ctx, 3.0)}, e, ctx)
		"slow":
			var u := _unit(e, ctx)
			if u and not _blocked(u, ctx):
				var sl := {"type": "slow", "amount": clampf(num(e.get("amount"), ctx, 0.3), 0.0, 1.0), "time": _cc_time(u, e, ctx, 2.0)}
				if bool(e.get("decay", false)):
					sl.decay_from = sl.amount
					sl.decay_to = clampf(num(e.get("decay_to"), ctx, 0.0), 0.0, 1.0)
					sl.total = maxf(sl.time, 0.05)
				if bool(e.get("additive", false)):
					sl.additive = true
				_add(u, sl, e, ctx)
				_cc_event(type, u, ctx)
		"dot", "hot":
			var u := _unit(e, ctx)
			if u and (type == "hot" or not _blocked(u, ctx)):
				var iv := maxf(num(e.get("interval"), ctx, 0.5), 0.1)
				var amount := (dmg_num(e.get("amount"), ctx, 20.0) if type == "dot" else num(e.get("amount"), ctx, 20.0)) * rmult
				var hc := _caster(ctx)
				if type == "hot" and hc and hc.hooks.has("heal_mult"):
					amount *= float(hc.hooks.heal_mult.call(hc, ctx))
				var duration := num(e.get("duration"), ctx, 3.0)
				var ds := {"type": type, "amount": amount, "interval": iv, "tick": iv,
					"time": duration, "dtype": damage_type(e.get("damage_type"), ctx, "magic"), "col": _color(e, ctx),
					"src_slot": str(ctx.get("src_slot", "")), "item": str(ctx.get("item", "")), "raw": bool(e.get("raw", false)),
					"proc": bool(ctx.get("proc", false)), "vamp": num(e.get("vamp"), ctx, 0.0)}
				if bool(e.get("live", false)):
					# "live": the amount is worked out again on every tick (e.g. from the target's health right then).
					ds.live = e.get("amount")
					ds.live_ctx = ctx
				_add(u, ds, e, ctx)
		"buff":
			var u := _unit(e, ctx)
			if u and not _blocked(u, ctx, bool(e.get("spellshieldable", false))):
				var add := {}
				var mult := {}
				var ra = e.get("add", {})
				var rm = e.get("multiply", {})
				if ra is Dictionary:
					for k in ra:
						add[k] = num(ra[k], ctx, 0.0)
				if rm is Dictionary:
					for k in rm:
						mult[k] = num(rm[k], ctx, 1.0)
				var s := {"type": "buff", "add": add, "mult": mult, "time": num(e.get("duration"), ctx, 4.0)}
				if e.has("max_stacks"):
					s.per_add = add
					s.per_mult = mult
					s.max_stacks = int(num(e.max_stacks, ctx, 1.0))
					s.add_stacks = int(num(e.get("stacks"), ctx, 1.0))
					s.refresh = bool(e.get("refresh", true))
				if e.get("triggers") is Array:
					s.triggers = e.triggers
				if e.get("attack") is Dictionary:
					s.attack = Content.attack_override(e.attack, str(ctx.get("char", "")))
					s.attack.rank = int(ctx.get("rank", 1))
				if e.has("anim_set"):
					s.anim_set = str(e.anim_set)
				if bool(e.get("quiet_fx", false)):
					s.quiet_fx = true
				_add(u, s, e, ctx)
				var c := _caster(ctx)
				if c and u != c and u.is_champion and u.team == c.team:
					c.trigger("buff_ally", u, null, {"is_proc": bool(ctx.get("proc", false))})
		"mark":
			var u := _unit(e, ctx)
			if u:
				var s := {"type": "mark", "time": num(e.get("duration"), ctx, 5.0)}
				s.max_stacks = int(num(e.get("max_stacks"), ctx, 999.0))
				s.add_stacks = int(num(e.get("stacks"), ctx, 1.0))
				s.refresh = bool(e.get("refresh", true))
				if e.get("triggers") is Array:
					s.triggers = e.triggers
				var em := e.duplicate()
				if not em.has("id"):
					em.id = "mark"
				_add(u, s, em, ctx)
		"remove":
			var u := _unit(e, ctx)
			if u:
				if e.has("status"):
					var st := str(e.status)
					u.statuses = u.statuses.filter(func(s): return s.type != st)
					u.stats_dirty = true
				else:
					u.remove_status_id(str(e.get("id", "")), null if bool(e.get("any_source", false)) else _caster(ctx))
		"counter":
			var who = ctx.get("target") if str(e.get("target", "self")) == "target" else ctx.get("caster")
			if is_instance_valid(who) and who is Champion:
				who.change_counter(str(e.get("id", "counter")), e, ctx)
		"empower_point":
			var ch := _champ(ctx)
			if ch:
				ch.add_empower_points(int(num(e.get("amount"), ctx, 1.0)))
		"mana":
			var u := _unit(e, ctx)
			if u:
				u.restore_mana(num(e.get("amount"), ctx, 50.0))
		"gold":
			var ch := _champ(ctx)
			if ch:
				ch.add_gold(num(e.get("amount"), ctx, 10.0), _pos(e.get("at", "target"), ctx))
		"modify_damage":
			var info = ctx.get("dmg_info")
			if info is Dictionary:
				# Under a Pithing Needle, a chosen enemy changing damage they take reads the holder's stats as
				# whatever makes that damage highest.
				var flip: bool = ctx.get("_victim") != null and ctx.get("_victim") == ctx.get("caster")
				if flip:
					ctx["_needle_dir"] = -1
				info.amount = maxf(float(info.amount) * num(e.get("mult"), ctx, 1.0) + num(e.get("add"), ctx, 0.0), 0.0)
				if flip:
					ctx.erase("_needle_dir")
		"transform":
			var c := _caster(ctx)
			if c is Champion:
				c.transform_item(int(ctx.get("item_slot", -1)), str(e.get("into", "")))
		"attack_reset":
			var c := _caster(ctx)
			if c:
				c.attack_cd = 0.0
		"cleanse":
			var u := _unit(e, ctx)
			if u:
				u.cleanse(bool(e.get("cc_only", false)))
		"knockback", "pull":
			_knockback(type, e, ctx)
		"dash":
			_dash(e, ctx)
		"teleport", "blink":
			_teleport(e, ctx)
		"animation":
			var c := _caster(ctx)
			if c and not c.dead:
				if str(e.get("face", "")) == "aim":
					if ctx.get("dir") is Vector2 and (ctx.dir as Vector2).length_squared() > 0.01:
						c.face(c.global_position + (ctx.dir as Vector2) * 100.0)
					elif ctx.get("pos") is Vector2 and (ctx.pos as Vector2).distance_to(c.global_position) > 5.0:
						c.face(ctx.pos)
				if e.has("clip"):
					c.play_clip(str(e.clip), num(e.get("windup"), ctx, 0.0), bool(e.get("hold", false)))
				else:
					c.play_action(str(e.get("action", "attack")), num(e.get("windup"), ctx, 0.0))
		"camera":
			var c := _caster(ctx)
			var u = ctx.get("target") if str(e.get("focus", "target")) == "target" else c
			if c and is_instance_valid(u) and u is Unit:
				w.fx("camera", {"v": c.net_id, "t": u.net_id, "dur": num(e.get("duration"), ctx, 1.0)})
		"swap":
			var c := _caster(ctx)
			var u := _unit(e, ctx)
			if c and u and u != c and not u.is_structure and not c.dead:
				var a := c.global_position
				c.teleport(u.global_position)
				u.teleport(a)
				w.fx("line", {"from": a, "to": c.global_position, "color": _color(e, ctx)})
		"projectile":
			_projectile(e, ctx)
		"area":
			var center := _pos(e.get("at", "pos"), ctx)
			var fwd := num(e.get("offset"), ctx, 0.0)
			if fwd != 0.0:
				center += Vector2(ctx.get("dir", Vector2.RIGHT)) * fwd
			var scatter := num(e.get("scatter"), ctx, 0.0)
			if scatter > 0.0:
				center += Vector2.from_angle(randf() * TAU) * sqrt(randf()) * scatter
			var radius := num(e.get("radius"), ctx, 150.0)
			if str(e.get("shape", "")) == "cross":
				radius = num(e.get("arm_length"), ctx, 300.0)
			var delay := num(e.get("delay"), ctx, 0.0)
			var col := _color(e, ctx)
			if str(e.get("aim", "")) == "facing" and _caster(ctx):
				ctx = sub(ctx, {"dir": Vector2.from_angle(_caster(ctx).face_angle)})
			if delay > 0.0:
				w.fx("telegraph", {"pos": center, "radius": radius, "color": col, "dur": delay, "team": int(ctx.get("team", 0))})
				var c2 := sub(ctx)
				w.schedule(delay, func(): _area_now(e, c2, center, radius, col))
			else:
				_area_now(e, ctx, center, radius, col)
		"beam":
			var start := _pos(e.get("from", "caster"), ctx)
			var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
			var length := num(e.get("length"), ctx, num(ctx.get("range"), ctx, 800.0))
			var width := num(e.get("width"), ctx, 70.0)
			var delay := num(e.get("delay"), ctx, 0.0)
			var col := _color(e, ctx)
			var end := start + dir * length
			if delay > 0.0:
				w.fx("beam_warn", {"from": start, "to": end, "width": width, "color": col, "dur": delay, "team": int(ctx.get("team", 0))})
				var c2 := sub(ctx)
				w.schedule(delay, func(): _beam_now(e, c2, start, end, width, col))
			else:
				_beam_now(e, ctx, start, end, width, col)
		"zone", "trap":
			var trap := type == "trap"
			var id := "" if trap else str(e.get("id", ""))
			var caster := _caster(ctx)
			var previous := Zone.owned(w, caster, id)
			if previous != null:
				w.despawn(previous)
			var z: Zone = w.spawn("zone", {
				"pos": _pos(e.get("at", "pos"), ctx), "team": int(ctx.get("team", 0)),
				"radius": num(e.get("radius"), ctx, 60.0 if trap else 160.0), "color": _color(e, ctx),
				"trap": trap, "hidden": bool(e.get("hidden", trap)),
				"duration": num(e.get("duration"), ctx, 30.0 if trap else 4.0),
				"id": id, "sprite": str(e.get("sprite", "")), "char": str(ctx.get("char", "")),
				"sprite_size": num(e.get("sprite_size"), ctx, 0.0),
			})
			z.init_server(e, sub(ctx))
		"refresh_zone":
			var z := Zone.owned(w, _caster(ctx), str(e.get("id", "")))
			if z != null:
				z.life = 0.0
				run(e.get("effects"), sub(ctx, {"pos": z.global_position, "origin": z.global_position, "target": null}))
		"summon":
			_summon(e, ctx)
		"guard":
			# Raised guard (like Ava's W block): damage minus `flat` before armor/MR, then only `cut` of the rest
			# (true damage ignores both); can't attack or cast; slowed by `slow`.
			var u := _unit(e, ctx)
			if u:
				_add(u, {"type": "guard", "time": num(e.get("duration"), ctx, 1.0), "flat": num(e.get("flat"), ctx, 0.0),
					"cut": num(e.get("cut"), ctx, 1.0), "slow": num(e.get("slow"), ctx, 0.0)}, e, ctx)
		"taunt":
			# Forced to attack the caster (can't move otherwise or cast) for `duration`.
			var u := _unit(e, ctx)
			var c := _caster(ctx)
			if u and c and u != c and not u.is_structure and u.team != c.team and not _blocked(u, ctx):
				_add(u, {"type": "taunt", "time": _cc_time(u, e, ctx, 0.5)}, e, ctx)
				_cc_event("taunt", u, ctx)
				w.fx("text", {"pos": u.global_position + Vector2(0, -60), "text": "Taunted!", "color": Color(1.0, 0.45, 0.35), "size": 18})
		"tether":
			Tether.effect_run(e, ctx)
		"disarm":
			# Can't basic attack for `duration` (moving and casting still work). Give it an "id" to remove it early.
			var u := _unit(e, ctx)
			if u:
				_add(u, {"type": "disarm", "time": num(e.get("duration"), ctx, 1.0)}, e, ctx)
		"delay":
			var c2 := sub(ctx)
			w.schedule(num(e.get("time", e.get("duration")), ctx, 1.0), func(): run(e.get("effects"), c2))
		"repeat":
			var n := clampi(int(num(e.get("count"), ctx, 3.0)), 1, 200)
			var iv := num(e.get("interval"), ctx, 0.25)
			for k in n:
				var c2 := sub(ctx, {"i": k})
				if k == 0 or iv <= 0.0:
					run(e.get("effects"), c2)
				else:
					w.schedule(iv * k, func(): run(e.get("effects"), c2))
		"random":
			var opts = e.get("options", [])
			if opts is Array and not opts.is_empty():
				run(opts[randi() % opts.size()], sub(ctx))
		"cooldown":
			# Your cooldowns, or with "target" ("target" / "self") that champion's (enemy spell shields block it).
			var c = _caster(ctx) if not e.has("target") else _unit(e, ctx)
			if c is Champion and (c == _caster(ctx) or not _blocked(c, ctx)):
				c.change_cooldown(str(e.get("slot", "all")), num(e.get("amount"), ctx, 1.0), bool(e.get("reset", false)), bool(e.get("percent", false)))
		"item_cooldown":
			var c := _caster(ctx)
			if c is Champion:
				if e.has("set"):
					c.set_item_cooldown(str(e.get("item", ctx.get("item", ""))), num(e.get("set"), ctx, 0.0))
				else:
					c.change_item_cooldown(str(e.get("item", "all")), num(e.get("amount"), ctx, 1.0), bool(e.get("reset", false)))
		"passive_cooldown":
			var c := _caster(ctx)
			if c is Champion:
				var key := str(ctx.get("trigger_key", ""))
				if e.has("passive") and str(ctx.get("item", "")) != "":
					key = "%s#%d" % [ctx.item, int(e.passive)]
				c.set_trigger_cooldown(key, num(e.get("amount"), ctx, 0.0))
		"reveal":
			var u := _unit(e, ctx)
			if u:
				_add(u, {"type": "reveal", "time": num(e.get("duration"), ctx, 2.0), "team": int(ctx.get("team", 0))}, e, ctx)
		"level_up":
			var u := _unit(e, ctx)
			if u is Champion:
				u.gain_xp(maxf(u.xp_to_next() - u.xp, 0.0) + 0.01)
		"xp":
			var u := _unit(e, ctx)
			if u is Champion:
				u.gain_xp(num(e.get("amount"), ctx, 50.0))
		"text":
			w.fx("text", {"pos": _pos(e.get("at", "target"), ctx) + Vector2(0, -50), "text": str(e.get("text", "!")),
				"color": _color(e, ctx, Color.WHITE), "size": int(num(e.get("size"), ctx, 28.0)), "team": int(ctx.get("team", 0))})
		"sound":
			w.fx("sound", {"char": str(ctx.get("char", "")), "file": str(e.get("file", "")),
				"pos": _pos(e.get("at", "self"), ctx), "volume": num(e.get("volume"), ctx, 0.0),
				"pitch": num(e.get("pitch"), ctx, 1.0), "pitch_var": num(e.get("pitch_var"), ctx, 0.0)})
		"vfx":
			_vfx(e, ctx)
		"sight":
			# The caster's team sees a circle of `radius` around `at` for `duration` seconds (Wynn's E).
			var team := int(ctx.get("team", 0))
			var at := _pos(e.get("at", "pos"), ctx)
			var r := num(e.get("radius"), ctx, 1350.0)
			var dur := num(e.get("duration"), ctx, 2.0)
			if w.fog != null:
				w.fog.add_sight(team, at, r, dur)
			w.fx("sight", {"pos": at, "radius": r, "dur": dur, "team": team, "only_team": team})
		_:
			if not Kits.run_effect(type, e, ctx):   # effect types a character kit added
				push_warning("Unknown effect type '%s'" % type)


# ----------------------------------------------------------------- helpers ---

static func _unit(e: Dictionary, ctx: Dictionary) -> Unit:
	var who := str(e.get("target", "target"))
	var u = ctx.get("target")
	if who == "self" or who == "caster":
		u = ctx.get("caster")
	elif who == "holder":
		u = ctx.get("holder", ctx.get("caster"))
	if is_instance_valid(u) and u is Unit and not u.dead:
		return u
	return null


static func _caster(ctx: Dictionary) -> Unit:
	var c = ctx.get("caster")
	if is_instance_valid(c) and c is Unit:
		return c
	return null


## The champion that gets credit for the caster (summons credit their owner).
static func _champ(ctx: Dictionary) -> Champion:
	var c := _caster(ctx)
	if c is Summon and is_instance_valid(c.owner_unit):
		c = c.owner_unit
	return c if c is Champion else null


static func _add(u: Unit, s: Dictionary, e: Dictionary, ctx: Dictionary) -> void:
	if e.has("id"):
		s.id = str(e.id)
	if bool(e.get("hidden", false)):
		s.hidden = true
	if bool(e.get("keep_longer", false)):
		s.keep_longer = true
	if str(ctx.get("item", "")) != "":
		s.item = str(ctx.item)
		var caster := _caster(ctx)
		if u == caster and caster is Champion and caster.rune_state != null and caster.rune_state.has(8352) and s.type in ["hot", "buff"]:
			if s.item.ends_with("_potion") or s.item.begins_with("elixir_"):
				s.time *= 1.20
				caster.rune_state.buff(8352, float(s.time), {"move_speed_bonus": 0.05})
	if bool(e.get("persist", false)):
		s.persist = true
	if s.has("triggers"):
		s.trig_sig = str(s.triggers).hash()
	# Which ability slot it came from (kits' "incoming_status" hook: Link's parry lets ultimates through).
	if not s.has("src_slot") and ctx.has("src_slot"):
		s.src_slot = str(ctx.src_slot)
	u.add_status(s, _caster(ctx), _key(e, ctx))
	if Game.debug_log and s.type != "dot" and s.type != "hot":
		print("[status] t=%.2f %s gets %s%s %.2fs %s" % [Game.world.time, u.display_name, s.type, (":" + s.id) if s.has("id") else "",
			s.get("time", 0.0), str(s.get("amount", "")) if s.has("amount") else str(s.get("add", "")) + str(s.get("mult", ""))])


static func _hit(e: Dictionary, ctx: Dictionary, u: Unit) -> Dictionary:
	var from: Vector2 = ctx.get("origin", u.global_position)
	var ang: float = (u.global_position - from).angle() if from.distance_to(u.global_position) > 1.0 else Vector2(ctx.get("dir", Vector2.RIGHT)).angle()
	# "hit_dir": "aim": the hit goes the way the cast was aimed, not away from where it came from (a dash that cuts
	# through its victims: its hit effect, sparks and the victim's flinch run along the dash).
	if str(e.get("hit_dir", "")) == "aim" and ctx.get("dir") is Vector2 and Vector2(ctx.dir).length() > 0.01:
		ang = Vector2(ctx.dir).angle()
	var hit := {"vfx": str(e.get("vfx", "ability")), "col": _color(e, ctx), "dir": ang,
		"ability": str(ctx.get("src_slot", "")), "item": str(ctx.get("item", "")), "aoe": bool(ctx.get("aoe", false)),
		"proc": bool(ctx.get("proc", false)), "onhit": bool(e.get("onhit", ctx.get("onhit", false))),
		"attack": bool(e.get("attack", false)), "raw": bool(e.get("raw", false)), "targeted": bool(ctx.get("targeted", false)),
		"unblockable": bool(ctx.get("unblockable", false)), "from": from}
	# "knock" (px the victim's sprite is shoved) and "impact" (an effect where the hit lands), as on basic attacks.
	if e.has("knock"):
		hit.kn = num(e.knock, ctx, 0.0)
	if e.has("impact"):
		hit.im = str(e.impact)
	return hit


static func _cc_time(u: Unit, e: Dictionary, ctx: Dictionary, def: float) -> float:
	var d := num(e.get("duration"), ctx, def)
	if u.team != int(ctx.get("team", -99)) and not bool(e.get("ignore_tenacity", false)):
		d *= 1.0 - clampf(u.stats.get("tenacity", 0.0), 0.0, 0.9)
		if str(e.get("type", "")) == "stun":
			d *= 1.0 - clampf(u.stats.get("stun_tenacity", 0.0), 0.0, 0.9)
	return d


static func _cc_event(type: String, u: Unit, ctx: Dictionary) -> void:
	var c := _caster(ctx)
	if c and u.is_champion and u.team != c.team and not u.crowd_control_immune():
		c.trigger("cc_applied", u, null, {"cc": type})
		u.trigger("cc_received", c, null, {"cc": type})


## Spell shields block the first enemy ability effect (and the rest of that hit).
static func _blocked(u: Unit, ctx: Dictionary, spellshieldable := false) -> bool:
	if u.team == int(ctx.get("team", -99)):
		return false
	var key := "_blocked_%d" % u.net_id
	if ctx.has(key):
		return ctx[key]
	var blocked := false
	if (spellshieldable or str(ctx.get("src_slot", "")) in ["q", "w", "e", "r", "reflect"]) and u.has_status("spellshield"):
		u.statuses = u.statuses.filter(func(s): return s.type != "spellshield")
		Game.world.fx("text", {"pos": u.global_position + Vector2(0, -60), "text": "Blocked!", "color": Color(0.8, 0.65, 1.0), "size": 22})
		Game.world.fx("ring", {"pos": u.global_position, "radius": u.radius + 30.0, "color": Color(0.8, 0.65, 1.0)})
		u.trigger("spellshield_pop", _caster(ctx))
		blocked = true
	ctx[key] = blocked
	return blocked


static func _pos(spec, ctx: Dictionary) -> Vector2:
	var s := str(spec)
	if s == "self" or s == "caster":
		var c = ctx.get("caster")
		if is_instance_valid(c):
			return c.global_position
		return ctx.get("origin", Vector2.ZERO)
	if s == "target":
		var t = ctx.get("target")
		if is_instance_valid(t):
			return t.global_position
	if s == "holder":
		var h = ctx.get("holder")
		if is_instance_valid(h):
			return h.global_position
	if s == "origin":
		return ctx.get("origin", Vector2.ZERO)
	return ctx.get("pos", ctx.get("origin", Vector2.ZERO))


static func _key(e: Dictionary, ctx: Dictionary) -> String:
	if bool(e.get("stack", false)):
		return ""
	var c = ctx.get("caster")
	var cid: int = c.net_id if is_instance_valid(c) else 0
	if e.has("id"):
		return "%d:%s" % [cid, e.id]
	return "%d:%s:%s" % [cid, ctx.get("ability", ""), e.get("type", "")]


static func _color(e: Dictionary, ctx: Dictionary, fallback := Color(1, 0.6, 0.2)) -> Color:
	return Content.parse_color(e.get("color"), ctx.get("color", fallback))


static func _vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var col := _color(e, ctx)
	var kind := str(e.get("kind", "ring"))
	match kind:
		"line", "beam":
			w.fx(kind, {"from": _pos(e.get("from", "caster"), ctx), "to": _pos(e.get("to", "target"), ctx), "color": col,
				"width": num(e.get("width"), ctx, 14.0), "vfx": str(e.get("vfx", "")), "team": int(ctx.get("team", 0))})
		"blast":
			w.fx("blast", {"pos": _pos(e.get("at", "target"), ctx), "radius": num(e.get("radius"), ctx, 100.0), "color": col,
				"angle": 360.0, "dir": Vector2.RIGHT, "vfx": str(e.get("vfx", "")), "team": int(ctx.get("team", 0))})
		"line_warn":
			# A line on the ground that both teams (and bots) see for "dur" seconds: from the caster along the
			# aim, "length" long and "width" wide (e.g. in "start_effects" of a line cast after a channel).
			var lf := _pos(e.get("from", "caster"), ctx)
			w.fx("beam_warn", {"from": lf, "to": lf + Vector2(ctx.get("dir", Vector2.RIGHT)) * num(e.get("length"), ctx, num(ctx.get("range"), ctx, 800.0)),
				"width": num(e.get("width"), ctx, 70.0), "color": col, "dur": num(e.get("dur"), ctx, 0.5), "team": int(ctx.get("team", 0))})
		"particles":
			# Particle bursts only: "style" is "sparks", "embers", "debris" or several joined with "+".
			w.fx("particles", {"pos": _pos(e.get("at", "self"), ctx), "radius": num(e.get("radius"), ctx, 80.0), "color": col,
				"style": str(e.get("style", "sparks")), "team": int(ctx.get("team", 0))})
		"telegraph":
			# A warning both teams see: circle, or cone with "angle" (plus an "inner" ring), for "dur" seconds.
			# "follow": true keeps it centered on the caster while he moves.
			var tg := {"pos": _pos(e.get("at", "self"), ctx), "radius": num(e.get("radius"), ctx, 100.0), "color": col,
				"dur": num(e.get("dur"), ctx, 0.5), "angle": num(e.get("angle"), ctx, 360.0), "inner": num(e.get("inner"), ctx, 0.0),
				"dir": Vector2(ctx.get("dir", Vector2.RIGHT)), "team": int(ctx.get("team", 0))}
			var fc := _caster(ctx)
			if bool(e.get("follow", false)) and fc != null:
				tg.follow = fc.net_id
			w.fx("telegraph", tg)
		_:
			w.fx("ring", {"pos": _pos(e.get("at", "target"), ctx), "radius": num(e.get("radius"), ctx, 80.0), "color": col, "team": int(ctx.get("team", 0))})


static func _area_now(e: Dictionary, ctx: Dictionary, center: Vector2, radius: float, col: Color) -> void:
	var w = Game.world
	if w == null:
		return
	var angle := num(e.get("angle"), ctx, 360.0)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var cross: bool = str(e.get("shape", "")) == "cross"
	if bool(e.get("show", true)):
		if cross:
			for k in int(num(e.get("arms"), ctx, 4.0)):
				var arm: Vector2 = dir.rotated(deg_to_rad(num(e.get("rotation"), ctx, 45.0)) + TAU * k / maxf(num(e.get("arms"), ctx, 4.0), 1.0))
				w.fx("beam", {"from": center, "to": center + arm * radius, "width": num(e.get("arm_width"), ctx, 120.0) * 0.5, "color": col,
					"vfx": "", "team": int(ctx.get("team", 0))})
		else:
			w.fx("blast", {"pos": center, "radius": radius, "color": col, "angle": angle, "dir": dir, "vfx": str(e.get("vfx", "")),
				"team": int(ctx.get("team", 0))})
	var targets := []
	for u in w.query(center, radius, int(ctx.get("team", 0)), str(e.get("affects", "enemies")), bool(e.get("hits_structures", false)),
			bool(e.get("wards", false))):
		if not area_matches(u, e, ctx, center):
			continue
		targets.append(u)
	var max_t := int(num(e.get("max_targets"), ctx, 0.0))
	match str(e.get("sort", "")):
		"nearest":
			targets.sort_custom(func(a, b): return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center))
		"farthest":
			targets.sort_custom(func(a, b): return a.global_position.distance_squared_to(center) > b.global_position.distance_squared_to(center))
		"lowest_hp":
			targets.sort_custom(func(a, b): return a.hp < b.hp)
		"lowest_hp_percent":
			targets.sort_custom(func(a, b): return a.hp / a.stats.max_hp < b.hp / b.stats.max_hp)
		"champions_first":
			targets.sort_custom(func(a, b): return int(a.is_champion) > int(b.is_champion))
		"champions_lowest_hp":
			targets.sort_custom(func(a, b): return int(a.is_champion) > int(b.is_champion) or (a.is_champion == b.is_champion and a.hp < b.hp))
		"random":
			targets.shuffle()
	if max_t > 0 and targets.size() > max_t:
		targets.resize(max_t)
	for u in targets:
		run(e.get("effects"), sub(ctx, {"target": u, "pos": center, "origin": center, "aoe": true}))


static func area_matches(u: Unit, e: Dictionary, ctx: Dictionary, center: Vector2) -> bool:
	if (e.get("exclude_target", false) and u == ctx.get("target")) \
			or (e.get("exclude_self", false) and u == ctx.get("caster")):
		return false
	var distance := u.global_position.distance_to(center)
	if e.has("inner_radius") and distance < num(e.inner_radius, ctx):
		return false
	if e.has("outer_cut") and distance >= num(e.outer_cut, ctx, INF):
		return false
	var angle := num(e.get("angle"), ctx, 360.0)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	if angle < 359.0 and distance > u.radius and absf(dir.angle_to(u.global_position - center)) > deg_to_rad(angle) * 0.5:
		return false
	if e.get("shape", "") == "cross" and not _in_cross(u, center, dir, e, ctx):
		return false
	match str(e.get("filter", "")):
		"champions": return u.is_champion
		"minions": return u is Minion
		"large_minions": return u is Minion and u.minion_type in ["siege", "super"]
		"non_champions": return not u.is_champion
		"summons": return u is Summon
	return true


## "shape": "cross" areas: `arms` (4) arms from the center, turned `rotation` degrees from the aim (45 = an X),
## each `arm_length` (300) long and `arm_width` (120) wide at the center; with `taper` (default true) they thin
## out to a point at the tip. A unit is inside when its hitbox touches an arm.
static func _in_cross(u: Unit, center: Vector2, dir: Vector2, e: Dictionary, ctx: Dictionary) -> bool:
	var length := num(e.get("arm_length"), ctx, 300.0)
	var half := num(e.get("arm_width"), ctx, 120.0) * 0.5
	var arms := maxi(int(num(e.get("arms"), ctx, 4.0)), 1)
	var rot := deg_to_rad(num(e.get("rotation"), ctx, 45.0))
	var taper := bool(e.get("taper", true))
	var to: Vector2 = u.global_position - center
	if to.length() <= u.radius + half:
		return true
	for k in arms:
		var arm: Vector2 = dir.rotated(rot + TAU * k / arms)
		var along: float = to.dot(arm)
		if along < 0.0 or along > length + u.radius:
			continue
		var w_here: float = half * (1.0 - clampf(along / maxf(length, 1.0), 0.0, 1.0)) if taper else half
		if absf(to.cross(arm)) <= w_here + u.radius:
			return true
	return false


static func _beam_now(e: Dictionary, ctx: Dictionary, start: Vector2, end: Vector2, width: float, col: Color) -> void:
	var w = Game.world
	if w == null:
		return
	if bool(e.get("show", true)):
		w.fx("beam", {"from": start, "to": end, "width": width, "color": col, "vfx": str(e.get("vfx", "")), "team": int(ctx.get("team", 0))})
	for u in w.query_line(start, end, width * 0.5, int(ctx.get("team", 0)), str(e.get("affects", "enemies")), bool(e.get("hits_structures", false)),
			bool(e.get("wards", false))):
		run(e.get("effects"), sub(ctx, {"target": u, "pos": u.global_position, "origin": start, "aoe": true}))


static func _knockback(type: String, e: Dictionary, ctx: Dictionary) -> void:
	var u := _unit(e, ctx)
	if u == null or u.is_structure or u.is_ward or _blocked(u, ctx):
		return
	var c := _caster(ctx)
	var dist := num(e.get("distance"), ctx, 220.0)
	var dur := maxf(num(e.get("duration"), ctx, 0.25), 0.05)
	var dir: Vector2
	if type == "pull":
		var to: Vector2 = (c.global_position if c else _pos("origin", ctx)) - u.global_position
		dir = to.normalized()
		var max_d := maxf(to.length() - u.radius - (c.radius if c else 0.0) - 4.0, 0.0)
		dist = minf(dist if e.has("distance") else INF, max_d)
	elif str(e.get("from", "origin")) == "aim":
		# Along the ability's aim (a projectile's flight direction), not away from a point (Wynn's Q).
		dir = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	else:
		dir = (u.global_position - _pos(e.get("from", "origin"), ctx)).normalized()
		if dir == Vector2.ZERO:
			dir = ctx.get("dir", Vector2.RIGHT)
	if dist > 0.0:
		var prev = u.forced
		u.knockback(dir * dist, dur, false, c, str(ctx.get("src_slot", "")))
		if u.forced != null and not is_same(u.forced, prev):
			dur = float(u.forced.time)
		if e.has("arc") and u.forced != null and not is_same(u.forced, prev):
			Game.world.fx("arc", {"v": u.net_id, "d": dur, "h": num(e.arc, ctx, 80.0)})
		if bool(e.get("over_walls", false)) and u.forced != null:
			# Carried over terrain; whoever ends inside a wall is put on the nearest open ground.
			u.forced["phase"] = true
			Game.world.schedule(dur + 0.05, func(): if is_instance_valid(u) and not u.dead and Game.world.map.blocked_at(u.global_position, u.pathing_radius()): u.global_position = Game.world.map.nearest_open(u.global_position))
		elif e.get("on_wall") is Array and u.forced != null and not is_same(u.forced, prev):
			# "on_wall": effects on the unit if it slams into terrain (or a "wall" effect's wall) on the way.
			u.forced["on_wall"] = e.on_wall
			u.forced["wall_ctx"] = sub(ctx, {"target": u})
		if c is Champion and c.rune_state != null:
			c.rune_state.crowd_control(u, true, dur)
		_cc_event(type, u, ctx)


static func _dash(e: Dictionary, ctx: Dictionary) -> void:
	var c := _caster(ctx)
	if c == null or c.dead or c.is_structure or c.has_status("pin"):
		return
	var dist := num(e.get("distance"), ctx, 350.0)
	var speed := maxf(num(e.get("speed"), ctx, 1400.0), 50.0)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var length := dist
	match str(e.get("to", "aim")):
		"aim", "cursor", "pos":
			var to: Vector2 = ctx.get("pos", c.global_position) - c.global_position
			if to.length() > 5.0:
				dir = to.normalized()
				length = clampf(to.length(), minf(num(e.get("min_distance"), ctx, 0.0), dist), dist)
				if bool(e.get("stop_short", false)):
					var end := c.global_position + dir * length
					var blocker: Unit = Game.world.nearest_enemy(end, c.team, c.radius + 80.0)
					if blocker != null and end.distance_to(blocker.global_position) < c.radius + blocker.radius:
						var along: float = (blocker.global_position - c.global_position).dot(dir)
						length = clampf(along - c.radius - blocker.radius, 0.0, length)
		"back", "backward", "backwards":
			dir = -dir
		"target", "behind_target":
			var t = ctx.get("target")
			if is_instance_valid(t) and t != c:
				var to2: Vector2 = t.global_position - c.global_position
				if str(e.to) == "behind_target":
					if not to2.is_zero_approx():
						dir = to2.normalized()
					length = to2.length() + dist
				else:
					dir = to2.normalized()
					length = maxf(to2.length() - t.radius - c.radius, 0.0)
	c.start_dash(dir, length, speed, e, sub(ctx))
	if e.has("arc"):
		Game.world.fx("arc", {"v": c.net_id, "d": length / speed, "h": num(e.arc, ctx, 80.0)})
	c.trigger("dash", c, c.global_position + dir * length)


static func _teleport(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var c := _caster(ctx)
	if c == null or c.dead or (c.has_status("pin") and str(e.get("to", "pos")) != "home"):
		return
	var to: Vector2 = ctx.get("pos", c.global_position)
	var t = ctx.get("target")
	var around := str(e.get("to", "pos")) == "around_target"
	match str(e.get("to", "pos")):
		"target":
			if is_instance_valid(t) and t != c:
				var d: Vector2 = (t.global_position - c.global_position).normalized()
				to = t.global_position + d * (t.radius + c.radius + 6.0)
		"around_target":
			# a random spot around the target, on a different side than now
			if is_instance_valid(t) and t != c:
				var cur: float = (c.global_position - t.global_position).angle()
				var lo := num(e.get("min_distance"), ctx, 120.0)
				var dist := randf_range(lo, maxf(num(e.get("distance"), ctx, 220.0), lo))
				to = t.global_position + Vector2.from_angle(cur + randf_range(0.7, TAU - 0.7)) * (t.radius + dist)
		"home", "base", "spawn":
			to = w.map.spawn_point(c.team)
	to = w.map.nearest_open(to)
	if bool(e.get("show", true)):
		w.fx("blink", {"from": c.global_position, "to": to, "color": _color(e, ctx), "team": c.team})
	c.teleport(to)
	if around and is_instance_valid(t):
		c.face(t.global_position)
	c.trigger("dash", c, to)


static func _projectile(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var count := clampi(int(num(e.get("count"), ctx, 1.0)), 1, 64)
	var spread := deg_to_rad(num(e.get("spread"), ctx, 0.0 if count == 1 else 30.0))
	var start := _pos(e.get("from", "caster"), ctx)
	var base_dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	# "from_socket": it leaves from that socket of the caster's sprite (a gun's "muzzle") in its action's hit frame.
	if e.has("from_socket"):
		var fc := _caster(ctx)
		var sp: Vector2 = fc.action_point(str(e.from_socket)) if fc != null else Vector2.INF
		if sp.is_finite():
			start = sp
	# "offset": it starts this far ahead along the aim (released in front of the caster, not inside it).
	start += base_dir * num(e.get("offset"), ctx, 0.0)
	var homing_target = null
	if bool(e.get("homing", false)):
		var t = ctx.get("target")
		if is_instance_valid(t) and t is Unit and t != ctx.get("caster") and not t.dead:
			homing_target = t
			if count == 1:
				base_dir = (t.global_position - start).normalized()
		else:
			homing_target = w.nearest_enemy(ctx.get("pos", start), int(ctx.get("team", 0)), 400.0)
	for k in count:
		var ang := 0.0
		if count > 1:
			if spread >= TAU - 0.01:
				ang = TAU * k / count
			else:
				ang = -spread * 0.5 + spread * k / (count - 1)
		var d := base_dir.rotated(ang)
		var p = w.spawn("projectile", {
			"pos": start, "dir": d, "radius": num(e.get("radius"), ctx, 12.0), "color": _color(e, ctx), "team": int(ctx.get("team", 0)),
			"sprite": str(e.get("sprite", "")), "char": str(ctx.get("char", "")),
			"sprite_size": num(e.get("sprite_size"), ctx, 0.0), "spin": num(e.get("spin"), ctx, 0.0),
			"plain": bool(e.get("plain", false)), "look": str(e.get("look", "")), "src": _caster(ctx).net_id if _caster(ctx) != null else 0,
		})
		p.init_ability(e, sub(ctx, {"aoe": false}), d, homing_target)


static func _summon(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	var count := clampi(int(num(e.get("count"), ctx, 1.0)), 1, 20)
	var limit := int(num(e.get("limit"), ctx, 0.0))
	if limit > 0:
		# Keep at most `limit` of this summon per owner: the oldest ones disappear.
		var mine := []
		for u in w.units:
			if u is Summon and not u.dead and u.owner_unit == _caster(ctx) and u.display_name == str(e.get("name", "Summon")):
				mine.append(u)
		while mine.size() + count > limit and not mine.is_empty():
			mine.pop_front().die(null)
	var st := {}
	var raw_stats = e.get("stats", {})
	if raw_stats is Dictionary:
		for k in raw_stats:
			st[k] = num(raw_stats[k], ctx, 0.0)
	var center := _pos(e.get("at", "pos"), ctx)
	for k in count:
		var at := center
		if count > 1:
			at += Vector2.from_angle(TAU * k / count) * 45.0
		var caster := _caster(ctx)
		var duration := num(e.get("duration"), ctx, 10.0)
		if bool(e.get("ward", false)) and caster is Champion and caster.rune_state != null and caster.rune_state.has(8141):
			var in_river: bool = caster.rune_state.river(at)
			if (in_river and caster.level >= 9) or (not in_river and at.distance_to(w.map.spawn_point(1 - caster.team)) < at.distance_to(w.map.spawn_point(caster.team))):
				st.max_hp = float(st.get("max_hp", 4.0)) + 1.0
				duration += 30.0 + 15.0 * caster.rune_state.progress()
		var s = w.spawn("summon", {
			"pos": w.map.nearest_open(at), "team": int(ctx.get("team", 0)), "name": str(e.get("name", "Summon")),
			"color": _color(e, ctx), "stats": st, "ranged": bool(e.get("ranged", false)),
			"size": num(e.get("size"), ctx, 0.7), "sprite": str(e.get("sprite", "")),
			"char": str(ctx.get("char", "")), "stationary": bool(e.get("stationary", false)),
			"ward": bool(e.get("ward", false)), "reveal": bool(e.get("reveal", false)),
		})
		s.init_server(caster, duration, e, sub(ctx))
		w.fx("spawn", {"p": s.global_position, "c": s.color, "r": s.radius})
