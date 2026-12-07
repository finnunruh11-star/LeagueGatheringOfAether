class_name Kits
extends RefCounted
## Character kits: engine code for a character whose rules don't fit the JSON effect system
## (for example AvaKit). The core engine never calls a kit by name. It only asks this registry:
##   - custom effect types ("type": "greatshield")   -> effect_type(name)
##   - custom entity kinds (World.spawn("jurgen"))   -> entity_kind(name)
##   - custom fx events (World.fx("ava_vote", ...))  -> fx_kind(name)
##   - custom champion commands (send_command)       -> command(name)
##   - custom projectile looks ("look": "name")      -> look(name)
##   - scoreboard rows under a champion              -> scoreboard_rows(champion)
## and a champion's kit hooks live in Unit.hooks (see install()), so characters without a kit
## pay nothing.
##
## A kit is a script with static functions:
##   static func register() -> void          # add effect types / entities / fx / commands here
##   static func install(ch: Champion) -> void   # add hooks to ch.hooks if its def.rules need them
##   static func scoreboard_rows(ch: Champion) -> Array   # [] if it adds none
## To add a kit, put its class in _kits() below. That's the only line that names it.

static var _effects: Dictionary = {}    # effect type -> Callable(e: Dictionary, ctx: Dictionary)
static var _entities: Dictionary = {}   # entity kind -> Script (must extend Node2D)
static var _fx: Dictionary = {}         # fx kind -> Callable(w: World, d: Dictionary)
static var _commands: Dictionary = {}   # command -> Callable(ch: Champion, args: Array)
static var _looks: Dictionary = {}      # projectile look -> Callable(p: Projectile, n: Node2D, lit: bool), draws it on n
static var _registered := false


static func _kits() -> Array:
	return [AvaKit, GKit, SniffKit, ShadowKit, NadKit, NullKit, RuneFx, TrinketFx, WynnKit, LillyKit, DarkraiKit, LinkKit, ClorindeKit]


static func _ensure() -> void:
	if _registered:
		return
	_registered = true
	for k in _kits():
		k.register()


static func add_effect(type: String, f: Callable) -> void:
	_effects[type] = f


static func add_entity(kind: String, script: Script) -> void:
	_entities[kind] = script


static func add_fx(kind: String, f: Callable) -> void:
	_fx[kind] = f


static func add_command(cmd: String, f: Callable) -> void:
	_commands[cmd] = f


static func add_look(name: String, f: Callable) -> void:
	_looks[name] = f


## How a projectile with "look": `name` is drawn (an invalid Callable if no kit knows it).
static func look(name: String) -> Callable:
	_ensure()
	var f = _looks.get(name)
	return f if f is Callable else Callable()


static func has_effect(type: String) -> bool:
	_ensure()
	return _effects.has(type)


## Runs a custom effect type. Returns false if no kit knows it.
static func run_effect(type: String, e: Dictionary, ctx: Dictionary) -> bool:
	_ensure()
	var f = _effects.get(type)
	if f is Callable:
		f.call(e, ctx)
		return true
	return false


## A new node for a custom entity kind, or null.
static func new_entity(kind: String) -> Node2D:
	_ensure()
	var s = _entities.get(kind)
	if s is Script:
		return s.new() as Node2D
	return null


static func play_fx(w: World, kind: String, d: Dictionary) -> bool:
	_ensure()
	var f = _fx.get(kind)
	if f is Callable:
		f.call(w, d)
		return true
	return false


static func run_command(ch: Champion, cmd: String, args: Array) -> bool:
	_ensure()
	var f = _commands.get(cmd)
	if f is Callable:
		f.call(ch, args)
		return true
	return false


## Champion.setup: every kit adds the hooks this champion's "rules" ask for.
static func install(ch: Champion) -> void:
	_ensure()
	ch.hooks = {}
	for k in _kits():
		k.install(ch)


## Extra scoreboard rows under a champion, for the local player. Each row is a Dictionary:
##   {"text": String, "color": Color, "check": bool (optional: draws a clickable checkbox),
##    "cmd": String, "args": Array}   (clicking the checkbox sends cmd with args + [not check])
static func scoreboard_rows(ch: Champion) -> Array:
	_ensure()
	var out: Array = []
	for k in _kits():
		out.append_array(k.scoreboard_rows(ch))
	return out
