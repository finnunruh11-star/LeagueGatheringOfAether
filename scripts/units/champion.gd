class_name Champion
extends Unit
## A player (or bot) controlled character built from a character definition.
## Also owns everything per-player: ability ranks, mana, gold and items.

const MAX_LEVEL := 21
const SKILL_POINT_LEVELS := 18
const SLOTS := ["q", "w", "e", "r"]
const ITEM_SLOTS := 6
const SELL_RATIO := 0.7
const DEFAULT_CAST_BUFFER := 0.25
## Events that item/passive effects can't set off again (no infinite proc chains) unless the
## trigger has "procs": true.
const PROC_GUARDED := ["deal_damage", "deal_damage_pre", "heal_ally", "shield_ally", "buff_ally"]
const JUNGLE_BUFFS := ["crest_of_insight", "crest_of_cinders", "hand_of_baron", "aspect_of_the_elder", "crest_of_crushing_wrath"]
const HOMEGUARD_DURATION := 8.0
const HOMEGUARD_SPEED := 0.5
## Every champion's free trinket (League's Stealth Ward): 2 charges, placed up to 600 away.
const TRINKET := {"name": "Stealth Ward", "slot": "trinket", "targeting": "point", "range": 600.0, "cast_time": 0.0,
	"cost": 0.0, "cost_type": "mana", "cooldown": 0.0, "approach": true, "effects": [], "indicator": {}, "indicator_radius": 0.0,
	"description": "Place a ward that becomes invisible to enemies after 1 second and sees 900 around it for 90 to 120 seconds (longer at higher average levels). Holds 2 charges that recharge in 210 to 120 seconds. At most 3 wards: a fourth replaces the oldest. Destroyed by 3 basic attacks.",
	"short_description": "Place an invisible ward."}
## The other two trinkets, swapped in the shop (League's Oracle Lens and Farsight Alteration).
const ORACLE := {"name": "Oracle Lens", "slot": "trinket", "targeting": "self", "range": 0.0, "cast_time": 0.0,
	"cost": 0.0, "cost_type": "mana", "cooldown": 0.0, "effects": [], "indicator": {}, "indicator_radius": 0.0,
	"description": "Sweep the area around you for 8 seconds: hidden wards within 600 are revealed and blinded, and stealthed enemies within 600 show as flashing outlines. Recharges in 90 to 60 seconds (shorter at higher average levels).",
	"short_description": "Reveal and disable nearby hidden wards and stealthed enemies."}
const FARSIGHT := {"name": "Farsight Alteration", "slot": "trinket", "targeting": "point", "range": 4000.0, "cast_time": 0.0,
	"cost": 0.0, "cost_type": "mana", "cooldown": 0.0, "effects": [], "indicator": {}, "indicator_radius": 0.0,
	"description": "From level 9: place a visible ward up to 4000 away that sees 500 around it until it is killed (one basic attack). Recharges in 198 to 99 seconds (shorter at higher average levels). At most 3: a fourth replaces the oldest.",
	"short_description": "Place a long-range visible ward."}
const TRINKET_KINDS := ["ward", "oracle", "farsight", "sweeper"]
const TRINKET_CHARGES := 2
const TRINKET_WARD_LIMIT := 3
const ORACLE_TIME := 8.0
const ORACLE_RADIUS := 600.0
const FARSIGHT_LEVEL := 9
const ORACLE_COLOR := Color("ff5a4a")
const FARSIGHT_COLOR := Color("5ab4ff")
const WARD_COLOR := Color("f2d95c")
const TAP_TIME := 0.3          # Action controls: an attack button press shorter than this is a tap (one attack)
## Targeting modes that pick a unit: "unit" (an enemy), "ally" (an ally or you), "champion" (any champion:
## an ally, you, or an enemy you can see).
const UNIT_TARGETING := ["unit", "ally", "champion"]

var peer := 0
var def := {}
var player_name := ""
var is_bot := false
var cooldowns := {"q": 0.0, "w": 0.0, "e": 0.0, "r": 0.0}
var cd_total := {"q": 1.0, "w": 1.0, "e": 1.0, "r": 1.0}
var recasts := {}              # host: slot -> {until, charges (-1 = unlimited), status} while its recast is available
var recast_left := {"q": 0.0, "w": 0.0, "e": 0.0, "r": 0.0}     # seconds the recast stays available (replicated)
var recast_charges := {"q": 0, "w": 0, "e": 0, "r": 0}         # recasts left, -1 = unlimited (replicated)
var ranks := {"q": 0, "w": 0, "e": 0, "r": 0}
var skill_points := 1
var empower_points := 0
var empowered := {"q": false, "w": false, "e": false, "r": false}
var passive_display := 0.0
var level := 1
var xp := 0.0
var xp_frac := 0.0
var kills := 0
var deaths := 0
var assists := 0
var gold := 0.0
var shutdown_gold := 0.0
var energy := 0.0
var treeline_item_state := {}
var items: Array = [null, null, null, null, null, null]  # {id, n, cd, cd_total}
var shop_undo: Array = []     # host: snapshots {items, gold} before each buy/sell while shopping (the shop's Undo)
var prismatic_owned: Array = []
var prismatic_state: Dictionary = {}
var prismatic_busy := false
var item_fx_times: Dictionary = {}
var anvil_offers: Array = []
var anvil_seen: Array = []
var anvil_rerolled: Array = []
var anvil_serial := 0
var _autobuy_issues := {}
var counters := {}
var respawn_timer := 0.0
var recall_timer := 0.0
const RECALL_STARTUP := 0.5
var casting = null
var _dash_buffered = null
var pending_cast = null        # host: a targeted cast waiting until we walk into range {kind, slot, aim, tid, best, stall}
var amove = null
var amove_mode := "cursor"     # attack-move picks the enemy closest to its point ("cursor") or to you ("champion")
var move_dir := Vector2.ZERO   # WASD steering (host): walk this way while it isn't zero
var hold_attack := false       # Action controls (host): attack button held - keep attacking, also while walking
var attack_once := false       # Action controls (host): attack button tapped - one attack, then stop
var _hold_swings := 0          # attacks made since the attack button went down
var _hold_since := 0.0
var _once_until := 0.0
var build: Array = []          # autobuy: the player's build (item ids, in order)
var autobuy := false
var _built := {}               # build items autobuy already finished (not bought again after selling)
var _shop_t := 0.0
var summoners: Array = []      # summoner spell ids (D / F)
var rune_state: RuneState
var rune_page: Dictionary = {}
var rune_biscuits := 0
var rune_hexflash := false
var rune_keystone := 0
var rune_shoes := false
var rune_ks_cd := 0.0          # active keystone: cooldown left / total and stacks (replicated for the HUD)
var rune_ks_cd_total := 1.0
var rune_ks_stacks := 0
var trinket_charges := 1       # Stealth Ward charges (replicated)
var trinket_cd := 0.0          # seconds until the next charge while below TRINKET_CHARGES
var trinket_cd_total := 1.0
var trinket_kind := "ward"      # "ward", "oracle" or "farsight" (replicated with the charges)
var oracle_until := 0.0         # world time the Oracle Lens sweep ends (host)
var _oracle_t := 0.0
var nav_target := Vector2.INF  # where the champion is walking (nav_goal(), replicated for the minimap path)
var sum_cd := [0.0, 0.0]
var sum_cd_total := [1.0, 1.0]
var sum_recast := [false, false]   # the slot casts its recast right now (replicated)
var trig_list: Array = []      # [{tr, key, src, slot, name, color}]
var trig_by_event := {}
var trigger_counts := {}
var trigger_cds := {}
var trigger_cd_total := {}
var slot_keys: Array = [[], [], [], [], [], []]   # item slot -> its trigger keys (passive cooldown display)
var interval_timers := {}
var _trigger_depth := 0
var _dynamic_stats := false
var _dyn_t := 0.0
var _energy_pos := Vector2.INF
var zeri_charge := 0.0
var sion: SionKit
var bot_lane := 0
var bot_plan: Array = []
var rec_mode := "dynamic"       # autobuy without your own build: "dynamic" (ItemAdvisor) or "preset"
var handicaps: Dictionary = {}
var _dyn_goal := ""             # the item dynamic autobuy is working toward
var bot_position := "auto"     # lobby position: top / jungle / mid / adc / support (auto = filled by the map)
var bot_difficulty := "normal"  # brick / normal / scripting (see BotBrain)
var brain: BotBrain = null     # host: the bot AI while is_bot
var disabled_slots: Dictionary = {}   # ability slot -> true: can't be cast (set by a character kit, e.g. Ava's team vote)
var slot_offers: Dictionary = {}      # slot -> button text: the HUD shows a button above it that sends "slot_offer" (G.'s "UP")
var slot_marks: Dictionary = {}       # slot -> Color: the HUD draws a glowing border (e.g. an empowered ability)
var slot_badges: Dictionary = {}      # slot ("p", "q"...) -> short text drawn in the slot's corner (e.g. passive stacks)
var choice_buttons: Array = []        # [{text, color, cmd, args, enabled, tip}]: buttons the HUD shows above the ability bar (a kit's choice, e.g. Sniff's Red / Black)
var cursor_pos := Vector2.INF        # host: the player's cursor, sent by clients with "cursor" while def.rules.track_cursor is on (Wynn's R drag)
var recast_stage := {"q": 0, "w": 0, "e": 0, "r": 0}   # recast chains: which entry the open recast casts (replicated)
var charging = null            # host: a charged ability being held {slot, ab, ctx, t, amount, min, max, auto, release, aim}
var charge_slot := ""          # the slot charging right now (replicated)
var charge_amount := 0.0       # how full the charge is, 0-1 (replicated)
var aim_point := Vector2.INF   # host: the cursor the player streams while charging or while track_aim is on
var track_aim := false         # a kit wants this player's cursor streamed (Link's raised shield follows it) (replicated)
var selected := {}             # "select" abilities: slot -> the variant the player picked (replicated)
var banks := {}                # "select" abilities: slot -> {variant: cooldown left}, one cooldown per variant (replicated)
var bank_total := {}           # slot -> {variant: full cooldown of its last use}
var lockout := {}              # slot -> shared lockout left after any variant was used (replicated)
var lockout_total := {}
var _prev_selected := {}       # slot -> the variant picked before the current one (a tap of the select key swaps back)
var _buffered = null           # host: a cast pressed slightly too early
var _retrying := false
var _cast_serial := 0                 # host: numbers each cast (ctx.cast_id, passed on to its hits as hit.cast)
var cs := 0                    # minions and summons killed (host)
var jungle_times := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])  # clients: replicated JUNGLE_BUFFS timers
var remote_hotbar_buffs: Array = []
var last_champion_damage_at := -100.0
var _was_in_home_fountain := false
var cd_floor_end := {}   # host: slot -> match time before which cooldown cuts stop (abilities with "cooldown_min")
var gold_gain := 0.0     # rules "gold_gain": extra share of all gold income (Nad's Curse of Greed: 0.33 = +33%)
var item_stat_mult := 1.0   # rules "item_stats": items give this share of their stats (Nad: 0.9)
var target_id := 0
var aram_shop_locked := false
var augments: Array = []
var augment_offers: Array = []
var augment_seen: Array = []
var augment_rerolled: Array = []
var augment_tier := -1


func setup(d: Dictionary) -> void:
	kind = "champion"
	is_champion = true
	peer = int(d.peer)
	team = int(d.team)
	char_id = str(d.character)
	player_name = str(d.get("name", "Player"))
	is_bot = bool(d.get("bot", false))
	bot_difficulty = BotBrain.level_name(d.get("difficulty", "normal"))
	bot_lane = int(d.get("lane", 0))
	bot_position = BotBrain.position_name(d.get("position", "auto"))
	def = Game.characters.get(char_id, {})
	if def.is_empty():
		def = {"id": char_id, "name": "???", "color": Color.MAGENTA, "stats": Content.DEFAULT_STATS.duplicate(),
			"per_level": {}, "attack": attack_def, "passive": {"name": "", "description": "", "triggers": [], "icon": null},
			"abilities": {}, "sprite": null, "portrait": null}
	display_name = def.name
	if char_id == "sion" and def.abilities.has("q"):
		sion = SionKit.new(self)
	color = def.color
	base_stats = def.stats.duplicate()
	base_radius = def.get("gameplay_radius", Content.CHAMPION_GAMEPLAY_RADIUS)
	base_pathing_radius = def.get("pathing_radius", Content.CHAMPION_PATH_RADIUS)
	base_selection_radius = def.get("selection_radius", Content.CHAMPION_SELECTION_RADIUS)
	attack_def = def.attack
	sprite_info = def.sprite
	global_position = d.pos
	if char_id == "zeri" and def.abilities.has("q"):
		ranks.q = 1
		skill_points = 0
		zeri_charge = 100.0
	gold = float(d.get("gold", 0.0))
	handicaps = d.get("handicaps", {}).duplicate(true)
	build = d.get("build", []).duplicate()
	if world.treeline != null:
		trinket_kind = "sweeper"
		trinket_charges = 0
		trinket_cd = 30.0
		trinket_cd_total = 30.0
	if is_bot:
		rec_mode = "preset"
		bot_plan = build.duplicate() if not build.is_empty() else recommended_build(def, true)
	if Runes.valid(d.get("runes")):
		rune_page = Runes.canonical(d.runes)
		if world.treeline != null:
			for key in ["major", "minor"]:
				for i in rune_page[key].size():
					rune_page[key][i] = {8136: 8138, 8120: 8138, 8232: 8237}.get(rune_page[key][i], rune_page[key][i])
		if not puppet:
			rune_state = RuneState.new(self, rune_page)
	summoners = []
	for s in d.get("summoners", []):
		if Game.summoners.has(str(s)) and summoners.size() < 2:
			summoners.append(str(s))
	_rebuild_triggers()
	var rr = def.get("rules")
	if rr is Dictionary and rr.get("stat_conversions") is Array:
		for cv in rr.stat_conversions:
			if cv is Dictionary and cv.has("from") and cv.has("to"):
				stat_conversions.append({"from": str(cv.from), "to": str(cv.to), "ratio": float(cv.get("ratio", 1.0)),
					"final": bool(cv.get("final", false))})
	if rr is Dictionary:
		gold_gain = float(rr.get("gold_gain", 0.0))
		item_stat_mult = float(rr.get("item_stats", 1.0))
	gold_gain = (1.0 + gold_gain) * (1.0 + float(handicaps.get("gold_percent", 0.0)) / 100.0) - 1.0
	_init_select()
	Kits.install(self)
	if sion != null:
		hooks["sprite_form"] = func(_u: Unit) -> String: return sion.sprite_form()


## "select" abilities: the picked variant and one cooldown per variant (plus the shared lockout).
func _init_select() -> void:
	selected.clear()
	banks.clear()
	bank_total.clear()
	lockout.clear()
	lockout_total.clear()
	for slot in SLOTS:
		var order := select_order(slot)
		if order.is_empty():
			continue
		var sel = def.abilities[slot].select.get("default", order[0])
		selected[slot] = str(sel) if str(sel) in order else str(order[0])
		_prev_selected[slot] = selected[slot]
		banks[slot] = {}
		bank_total[slot] = {}
		for v in def.abilities[slot].variants:
			banks[slot][v] = 0.0
			bank_total[slot][v] = 1.0
		lockout[slot] = 0.0
		lockout_total[slot] = 1.0


func get_level() -> int:
	return level


func label() -> String:
	return "%s (%s)" % [player_name, display_name]


func uses_mana() -> bool:
	return stats.max_mana > 0.0


# --------------------------------------------------------------- commands ---

func command(cmd: String, args: Array) -> void:
	# A character kit may take over a command first (G.'s kit: Ctrl/Alt+key empowers while a choice is open).
	if hooks.has("command") and bool(hooks.command.call(self, cmd, args)):
		return
	match cmd:
		"sion_release":
			if sion != null and not dead:
				sion.release_smash()
			return
		"sion_steer":
			if sion != null and not args.is_empty() and args[0] is Vector2:
				sion.steer_to(args[0])
			return
		"rune":
			if rune_state == null or args.is_empty() or not args[0] is String or not rune_state.action(args[0], args.slice(1)):
				world.fx("notice", {"peer": peer, "text": "Rune action unavailable for this target or at this time"})
			return
		"rank_up":
			if args.size() > 0 and args[0] is String:
				rank_up(args[0])
			return
		"empower":
			if args.size() > 0 and args[0] is String:
				empower(args[0])
			return
		"select_variant":
			# ["e", "boomerang"] picks a variant of a "select" ability; "@prev" swaps back to the previous one,
			# "@next" / "@back" cycle through them. Works any time (also while crowd-controlled or dead).
			if args.size() > 1 and args[0] is String and args[1] is String:
				select_variant(args[0], args[1])
			return
		"charge_release":
			if args.size() > 1 and args[0] is String and args[1] is Vector2 and charging != null and str(charging.slot) == args[0]:
				release_charge(args[1])
			elif args.size() > 1 and args[0] is String and args[1] is Vector2 and _buffered != null and str(_buffered.slot) == args[0]:
				# Released while the press still waits in the buffer: the charge is let go as soon as it starts.
				_buffered.release = args[1]
			return
		"aim":
			# The player's cursor while charging or while a kit tracks it (track_aim).
			if args.size() > 0 and args[0] is Vector2 and args[0].is_finite():
				aim_point = world.map.clamp_inside(args[0])
			return
		"buy":
			if args.size() > 0 and args[0] is String:
				var snap := _shop_snapshot()
				var err := buy(args[0])
				if err != "":
					world.fx("notice", {"peer": peer, "text": err})
				elif args[0] != PrismaticAnvil.ID:
					_push_undo(snap)
			return
		"prismatic_pick", "prismatic_reroll":
			var error := PrismaticAnvil.command(self, cmd, args)
			if not error.is_empty():
				world.fx("notice", {"peer": peer, "text": error})
			return
		"sell":
			if args.size() > 0 and (args[0] is int or args[0] is float):
				var snap2 := _shop_snapshot()
				var items_before := str(items)
				var err := sell(int(args[0]))
				if err != "":
					world.fx("notice", {"peer": peer, "text": err})
				elif str(items) != items_before:
					_push_undo(snap2)
			return
		"undo":
			# The shop's Undo: the last buy or sell is reverted exactly (items, gold, components) while still shopping.
			if shop_undo.is_empty() or not can_shop():
				world.fx("notice", {"peer": peer, "text": "Nothing to undo"})
				return
			var s0: Dictionary = shop_undo.pop_back()
			items = s0.items
			gold = float(s0.gold)
			_items_changed()
			world.fx("buy", {"v": net_id, "i": ""})
			return
		"swap_items":
			if args.size() > 1 and (args[0] is int or args[0] is float) and (args[1] is int or args[1] is float):
				var a := clampi(int(args[0]), 0, ITEM_SLOTS - 1)
				var b := clampi(int(args[1]), 0, ITEM_SLOTS - 1)
				var tmp = items[a]
				items[a] = items[b]
				items[b] = tmp
				_items_changed()
			return
		"cheat":
			if args.size() > 0 and args[0] is String and world.cheats_allowed():
				cheat(args[0])
			return
		"autopilot":
			is_bot = args.size() > 0 and args[0] is bool and args[0]
			if args.size() > 1 and args[1] is String:
				bot_difficulty = BotBrain.level_name(args[1])
			if not is_bot:
				move_dir = Vector2.ZERO
			hold_attack = false
			attack_once = false
			pending_cast = null
			return
		"hold_attack":
			# Action controls: the attack button went down (true) or up (false). Letting go finishes a
			# swing that is already winding up, and a quick tap still makes its one attack; otherwise
			# letting go stops at once.
			if args.size() > 0 and args[0] is bool:
				hold_attack = args[0]
				attack_once = false
				if hold_attack:
					_hold_swings = 0
					_hold_since = world.time
				elif is_instance_valid(attack_target) and not dead \
						and (attack_starting or (_hold_swings == 0 and world.time - _hold_since < TAP_TIME)):
					attack_once = true
					_once_until = world.time + 1.0 + 1.0 / maxf(stats.attack_speed, 0.25)
				elif attack_target != null and not dead:
					cancel_attack_windup()
					attack_target = null
			return
		"item":
			if args.size() >= 3 and (args[0] is int or args[0] is float) and args[1] is Vector2 and (args[2] is int or args[2] is float):
				var queued = pending_cast
				if use_item(int(args[0]), args[1], int(args[2]), true) and is_same(pending_cast, queued):
					pending_cast = null  # used right away: forget an older walk-in-range order
			return
		"summoner":
			if args.size() >= 3 and (args[0] is int or args[0] is float) and args[1] is Vector2 and (args[2] is int or args[2] is float):
				var queued = pending_cast
				if use_summoner(int(args[0]), args[1], int(args[2]), true) and is_same(pending_cast, queued):
					pending_cast = null
			return
		"trinket_swap":
			if args.size() > 0 and args[0] is String:
				var err := swap_trinket(args[0])
				if err != "":
					world.fx("notice", {"peer": peer, "text": err})
			return
		"trinket":
			if args.size() > 0 and args[0] is Vector2:
				var queued = pending_cast
				if use_trinket(args[0], true) and is_same(pending_cast, queued):
					pending_cast = null
			return
		"quick_buy":
			if args.size() > 0 and args[0] is String:
				var bought := quick_buy(args[0])
				if bought.is_empty():
					var err := check_buy(args[0])
					world.fx("notice", {"peer": peer, "text": err if err != "" else "Nothing to buy toward that item"})
			return
		"cursor":
			# Clients of characters with "rules": {"track_cursor": true} send their cursor a few times a second.
			if args.size() > 0 and args[0] is Vector2 and args[0].is_finite():
				cursor_pos = args[0]
			return
		"steer":
			if args.size() > 0 and args[0] is Vector2:
				var d: Vector2 = args[0]
				move_dir = d.limit_length(1.0) if d.is_finite() else Vector2.ZERO
				if move_dir != Vector2.ZERO and not dead:
					if casting != null and casting.ctx.get("hexflash", false):
						casting = null
						clear_windup()
					if not _kiting():
						cancel_attack_windup()
						attack_target = null
					move_goal = null
					amove = null
					pending_cast = null
					path = PackedVector2Array()
					_cancel_recall()
			return
		"build":
			if args.size() > 0 and args[0] is Array:
				var old := build
				build = []
				for id in args[0]:
					if id is String and Game.items.has(id) and build.size() < 12 and not build.has(id):
						build.append(id)
						if not old.has(id):
							_built.erase(id)  # added (again) to the build: autobuy may buy it again
				_shop_t = 0.0
			return
		"autobuy":
			autobuy = args.size() > 0 and args[0] is bool and args[0]
			if args.size() > 1 and str(args[1]) in ["dynamic", "preset"]:
				rec_mode = str(args[1])
			_shop_t = 0.0
			return
		_:
			if Kits.run_command(self, cmd, args):   # commands a character kit added (e.g. Ava's team vote)
				return
	if dead:
		return
	if cmd == "attack" and args.size() > 1 and args[1] is bool and args[1] and (pending_cast != null or recall_timer > 0.0):
		return  # Action controls re-targeting while the attack button is held: keep a walk-in-range cast or a recall going
	if casting != null and casting.ctx.get("hexflash", false) and cmd in ["move", "attack", "amove", "stop"]:
		casting = null
		clear_windup()
	if cmd in ["move", "attack", "amove", "stop", "recall"]:
		pending_cast = null
	match cmd:
		"move":
			if sion != null:
				sion.move_during_q()
			if args.size() > 0 and args[0] is Vector2:
				cancel_attack_windup()
				move_goal = world.map.clamp_inside(args[0])
				attack_target = null
				amove = null
				_cancel_recall()
		"attack":
			if args.size() > 0 and (args[0] is int or args[0] is float):
				var t = world.entities.get(int(args[0]))
				if t is Unit and valid_target(t) and attackable(t):
					attack_target = t
					move_goal = null
					amove = null
					_cancel_recall()
				elif t is Unit and t.is_structure and valid_target(t):
					world.fx("notice", {"peer": peer, "text": "That structure can't be damaged yet"})
		"amove":
			if sion != null and sion.action in [SionKit.SMASH, SionKit.STARTUP]:
				sion.release_smash()
			if args.size() > 0 and args[0] is Vector2:
				cancel_attack_windup()
				var p: Vector2 = world.map.clamp_inside(args[0])
				amove_mode = "champion" if args.size() > 1 and str(args[1]) == "champion" else "cursor"
				move_goal = null
				_cancel_recall()
				var t := amove_pick(p, 40.0)
				if t != null:
					attack_target = t
					amove = p if move_dir == Vector2.ZERO else null
				elif move_dir == Vector2.ZERO:
					attack_target = null
					amove = p
		"stop":
			cancel_attack_windup()
			move_goal = null
			attack_target = null
			amove = null
			path = PackedVector2Array()
			_buffered = null
			if charging != null:
				# Stop cancels a charge; "cancel_refund" gives back that share of the cooldown.
				var spec: Dictionary = charging.ab.charge
				var slot: String = charging.slot
				cancel_charge(cd_total[slot] * (1.0 - clampf(Effects.num(spec.get("cancel_refund"), charging.ctx, 0.0), 0.0, 1.0)))
		"cast":
			if args.size() >= 3 and args[0] is String and args[1] is Vector2 and (args[2] is int or args[2] is float):
				var queued = pending_cast
				# A 4th argument is the second point of a "vector" ability (it sets the direction).
				var aim2: Vector2 = args[3] if args.size() > 3 and args[3] is Vector2 and args[3].is_finite() else Vector2.INF
				if cast(args[0], args[1], int(args[2]), true, aim2):
					_buffered = null
					if is_same(pending_cast, queued):
						pending_cast = null
		"recall":
			if world.aram:
				world.fx("notice", {"peer": peer, "text": "Recall is disabled in ARAM."})
			else:
				start_recall()


## Whether basic attacks may target `t`: structures that can't be damaged yet (an outer turret
## still stands, the Nexus is closed...) are skipped by clicks and attack-move.
func attackable(t: Unit) -> bool:
	return not (t.is_structure and t.is_protected())


func cast(slot: String, aim: Vector2, tid: int, approach := false, aim2 := Vector2.INF) -> bool:
	if sion != null:
		if dead or not aim.is_finite() or not slot in SLOTS:
			return false
		if sion.form == SionKit.ZOMBIE:
			return can_cast(true) and sion.death_surge()
		if sion.action == SionKit.CHARGE:
			if slot == "r":
				return sion.recast_r()
			if slot in ["q", "e"]:
				return sion.r_key(slot)
		if sion.q_lock > 0.0 or (slot == "r" and sion.e_lock > 0.0):
			var locked_ability = active_ability(slot)
			if locked_ability != null and int(ranks.get(slot, 0)) > 0:
				_buffer_cast(locked_ability, slot, aim, tid, false, approach, aim2)
			return false
		if sion.action != SionKit.IDLE and slot != "w":
			return false
		if slot == "w" and recasts.has(slot):
			var furnace := sion.shield()
			if furnace.is_empty() or furnace.amount <= 0.0:
				_close_recast(slot)
				return false
	# A character kit can run a slot itself ("cast_slot" hook: 1 = cast, 0 = refused, -1 = normal cast), e.g.
	# Lilly's W (pick a card, then load it).
	if hooks.has("cast_slot"):
		var hr := int(hooks.cast_slot.call(self, slot, aim, tid))
		if hr >= 0:
			return hr == 1
	var ab = active_ability(slot)
	# Holding a charged ability: its key (cast again) releases it, and nothing else can be cast meanwhile.
	if charging != null:
		if slot == str(charging.slot) and not dead:
			release_charge(aim)
			return true
		return false
	var is_recast := ab != null and recasts.has(slot) and not is_same(ab, base_ability(slot))
	# A recast with "ignore_cooldown" (Ava's "WEAPON") works while the slot is on cooldown and leaves it running.
	var free: bool = is_recast and bool(ab.get("ignore_cooldown", false))
	if ab == null or int(ranks.get(slot, 0)) <= 0 or dead:
		return false
	if (cooldowns.get(slot, 0.0) > 0.0 and not free) or casting != null:
		_buffer_cast(ab, slot, aim, tid, free, approach, aim2)
		return false
	if char_id == "zeri" and slot == "e" and has_status("root"):
		return false
	var over_attacks := bool(ab.get("cancels_attacks", false))
	# "during_dash": castable while the champion is in one of its own dashes (Link's strike in mid-air).
	var during_dash: bool = (char_id == "zeri" and slot in ["w", "r"] and forced != null \
		and forced.dash and forced.ctx.get("src_slot") == "e") or bool(ab.get("during_dash", false))
	# A recast with "while_guarding" (Ava's W: end the block early) works while a "guard" status is up.
	var while_guarding: bool = is_recast and bool(ab.get("while_guarding", false))
	# "while_cc": castable while stunned, rooted, pinned, silenced, taunted or asleep (see _can_act_through_cc).
	if bool(ab.get("while_cc", false)) and _can_act_through_cc():
		pass
	elif not can_cast(over_attacks, during_dash, while_guarding):
		# Only a basic attack, or an action of the champion's own that buffers casts, was in the way.
		if can_cast(true, during_dash, while_guarding) or _own_action_left() > 0.0:
			_buffer_cast(ab, slot, aim, tid, free, approach, aim2)
		elif _in_own_dash():
			_dash_buffered = {"slot": slot, "aim": aim, "tid": tid, "approach": approach, "aim2": aim2,
				"until": world.time + float(forced.time) + 0.25}
		return false
	if disabled_slots.has(slot):
		return false
	# Pinned (Stasis): abilities that would move the caster (dashes, blinks) can't be used.
	if has_status("pin") and Content._moves_caster(ab.get("effects", [])):
		return false
	if approach and _needs_approach(ab, aim, tid):
		return can_pay(ab) and _queue_cast("cast", slot, aim, tid, ab)
	var ctx := _make_ctx(ab, aim, tid, aim2)
	if ctx.is_empty():
		return false
	# "requires" on an ability: an expression that must be true to cast it (e.g. "not in_combat").
	if ab.has("requires") and Effects.num(ab.requires, ctx, 1.0) == 0.0:
		return false
	var cost := ability_cost(ab, ctx)
	ctx.cost_paid = cost if ab.cost_type != "health" else 0.0  # "amount" in cast triggers = mana spent
	if cost > 0.0:
		if ab.cost_type == "health":
			if hp <= cost:
				return false
			hp -= cost
		else:
			if mana < cost:
				return false
			mana -= cost
	var cd := ability_cooldown(ab, ctx)
	if ab.has("cooldown_delay"):   # the cooldown only starts this many seconds after the cast (Null's W buff)
		cd += maxf(Effects.num(ab.cooldown_delay, ctx, 0.0), 0.0)
	if ab.has("cooldown_min"):
		cd_floor_end[slot] = world.time + cd
	if not free:
		cooldowns[slot] = cd
		cd_total[slot] = maxf(cd, 0.01)
		if banks.has(slot):
			_spend_bank(slot, ab, cd, ctx)
	if is_recast:
		_spend_recast(slot)
	_cancel_recall()
	cancel_attack_windup(over_attacks)
	if over_attacks:
		recovery_lock = 0.0
	# "hide_aim": the caster doesn't turn toward the target spot and no windup arrow points at it (Wynn's E).
	var hide_aim := bool(ab.get("hide_aim", false))
	if (sion == null or sion.action == SionKit.IDLE) and not hide_aim:
		face(ctx.pos)
	if ab.get("charge") is Dictionary:
		if ab.get("start_effects") is Array:
			Effects.run(ab.start_effects, ctx)
		_start_charge(slot, ab, ctx, aim)
		return true
	var ct := Effects.num(ab.cast_time, ctx, 0.0)
	var variant := (ACT_RECAST if is_recast else 1) + SLOTS.find(slot)
	var clip := _cast_clip(ab, ctx)
	world.note_cast(self, slot, is_recast, "", ctx, ct)
	if ab.targeting == "unit" or ab.targeting == "champion":
		world.combat_reveal(self, ctx.target)
	if ab.get("start_effects") is Array:
		Effects.run(ab.start_effects, ctx)
	if ct > 0.0:
		casting = {"ab": ab, "ctx": ctx, "time": ct}
		if bool(ab.get("show_windup", true)):
			var marker: Vector2 = ctx.dir * ctx.range if ab.targeting == "direction" else ctx.pos - global_position
			begin_windup(ANIM_CAST, ct, Vector2.ZERO if ab.targeting == "self" or hide_aim else ctx.dir, Vector2.ZERO if hide_aim else marker)
		else:
			# "show_windup": false - no ring or arrow on the ground during the cast time: the animation carries it.
			casting.quiet = true
			anim = ANIM_CAST
			set_anim_lock(ANIM_CAST, ct)
		start_action(ANIM_CAST, variant, ct, 0.0, clip)
	else:
		set_anim_lock(ANIM_CAST, 0.25)
		start_action(ANIM_CAST, variant, 0.0, 0.0, clip)
		_execute(ab, ctx)
	return true


## Mana (or health) cost at the ability's current rank. Manaless champions pay nothing.
func ability_cost(ab: Dictionary, ctx := {}) -> float:
	if ab.cost_type != "health" and (world.urf or not uses_mana()):
		return 0.0
	if ctx.is_empty():
		ctx = {"caster": self, "rank": maxi(int(ranks.get(ab.slot, 1)), 1)}
	var cost := maxf(Effects.num(ab.cost, ctx, 0.0), 0.0)
	if hooks.has("ability_cost") and ab.cost_type != "health":
		cost = maxf(float(hooks.ability_cost.call(self, ab, cost)), 0.0)
	return cost


static func sell_value(it: Dictionary) -> int:
	if it.has("historical_sell"):
		return int(it.historical_sell)
	if it.rarity == "prismatic":
		return 2000
	return int(floorf(float(it.cost) * SELL_RATIO + 0.001))


## Whether you can afford an ability's mana (or health) cost right now.
func can_pay(ab: Dictionary) -> bool:
	var cost := ability_cost(ab)
	if cost <= 0.0:
		return true
	return hp > cost if ab.cost_type == "health" else mana >= cost


func ability_cooldown(ab: Dictionary, ctx := {}) -> float:
	if sion != null and ab.slot == "w" and is_same(ab, def.abilities.w.get("recast")):
		return 3.0
	var r := maxi(int(ranks.get(ab.slot, 1)), 1)
	if ctx.is_empty():
		ctx = {"caster": self, "rank": r}
	var cd := Effects.num(ab.cooldown, ctx, 6.0)
	if char_id == "zeri" and ab.slot == "q":
		return cd
	if ab.get("auto_rank", false):
		cd *= 1.0 - (0.08 if ab.slot == "r" else 0.05) * (r - 1)
	var haste: float = stats.ability_haste
	if rune_state != null:
		if ab.slot == "r" and rune_state.has(8106): haste += 6 + 5 * rune_state.unique.size()
		if ab.slot != "r" and rune_state.has(9105): haste += mini(floori(int(rune_state.state.get("legend", 0)) / 25.0), 10) * 1.5
		if ab.slot == "r" and rune_state.has(8243): cd *= 0.95 - 0.02 * int(rune_state.state.get("hat", 0))
	var final_cd := maxf(cd * 100.0 / (100.0 + maxf(haste, -50.0)) * stats.cooldown_mult, 0.0)
	if ab.has("cooldown_min"):   # haste can't take it below this (Null's W: 10s)
		final_cd = maxf(final_cd, Effects.num(ab.cooldown_min, ctx, 0.0))
	return final_cd


func _execute(ab: Dictionary, ctx: Dictionary) -> void:
	if dead:
		return
	if char_id != "zeri" or ab.slot != "w":
		ctx.origin = global_position
	# "cast_fx": false - no generic pulse (a ring and rising sparks) when it goes off: the ability draws its own.
	if bool(ab.get("cast_fx", true)):
		world.fx("cast", {"p": global_position, "c": color, "v": net_id, "d": Vector2(ctx.dir).angle(), "s": ab.slot})
	if rune_state != null:
		if rune_state.has(8359):
			rune_state.state.klepto = 1
			rune_state.state.klepto_end = world.time + 10.0
		if rune_state.ready(8226) and uses_mana() and ab.cost_type != "health":
			rune_state.proc(8226, 60.0)
			restore_mana(float(ctx.get("cost_paid", 0.0)))
			restore_mana((stats.max_mana - mana) * 0.08)
		if ab.slot == "r" and rune_state.has(8243): rune_state.count("hat", 1, 5)
		var ally = ctx.get("target")
		if ally is Champion and ally != self and ally.team == team and rune_state.has(8465):
			rune_state.state["guard_%d" % ally.net_id] = world.time + 2.5
	if char_id == "zeri":
		ZeriKit.cast(self, ab, ctx)
	elif sion != null:
		match ab.slot:
			"q", "r": sion.start_action(ab.slot, ctx)
			"e": sion.roar(ab, ctx)
			"w":
				if is_same(ab, def.abilities.w):
					Effects.run(ab.effects, ctx)
					sion.fx("w_on", {"amount": float(sion.shield().get("amount", 0.0)), "dur": 6.0, "ready_in": 3.0})
				else:
					sion.detonate(ab, ctx)
	else:
		Effects.run(ab.effects, ctx)
	trigger("cast", self, ctx.pos, {"cast_slot": ab.slot, "amount": float(ctx.get("cost_paid", 0.0)),
		"exclude_unique": "spellblade_charge" if char_id == "zeri" and ab.slot == "q" else ""})
	if hooks.has("cast_done"):
		hooks.cast_done.call(self, str(ab.slot))
	if ab.get("recast") is Dictionary and not dead and not bool(ab.get("manual_recast", false)) and not (sion != null and ab.slot == "r"):
		_open_recast(ab, ctx)


# ---------------------------------------------------------------- recasts ---

## The ability a slot casts right now: its "recast" while that is available.
func active_ability(slot: String):
	var ab = base_ability(slot)
	if sion != null and ab != null:
		if sion.form == SionKit.ZOMBIE:
			return SionKit.SURGE_ABILITY
		if slot == "r" and sion.action == SionKit.CHARGE:
			return ab.recast
	if ab != null and ab.get("recast") is Dictionary and float(recast_left.get(slot, 0.0)) > 0.0:
		var chain = ab.get("recast_chain")
		if chain is Array and not chain.is_empty():
			return chain[clampi(int(recast_stage.get(slot, 0)), 0, chain.size() - 1)]
		return ab.recast
	return ab


## The slot's ability, or its empowered version once it has been empowered.
func base_ability(slot: String):
	var ab = def.abilities.get(slot)
	if ab != null and empowered.get(slot, false) and ab.get("empowered") is Dictionary:
		return ab.empowered
	# A character kit can switch the slot to one of its "variants" (Sniff's Red / Black abilities); a
	# "select" ability uses the variant the player picked unless the kit says otherwise (Link's Detonate).
	if ab != null and ab.get("variants") is Dictionary:
		var v := active_variant(slot)
		if v != "" and ab.variants.has(v):
			return ab.variants[v]
	return ab


## The variant a slot casts right now: the kit's "ability_variant" hook, else the player's selection
## ("select" abilities), else "" (the plain ability).
func active_variant(slot: String) -> String:
	if hooks.has("ability_variant"):
		var v := str(hooks.ability_variant.call(self, slot))
		if v != "":
			return v
	return str(selected.get(slot, ""))


# ------------------------------------------------------- selectable variants ---

## A "select" ability's variants in the order the player cycles through them ([] if the slot has none).
func select_order(slot: String) -> Array:
	var ab = def.abilities.get(slot)
	if not (ab is Dictionary and ab.get("select") is Dictionary and ab.get("variants") is Dictionary):
		return []
	var out := []
	var order = ab.select.get("order", [])
	if order is Array:
		for v in order:
			if ab.variants.has(str(v)) and not out.has(str(v)):
				out.append(str(v))
	if out.is_empty():
		out = ab.variants.keys()
		out.sort()
	return out


## Picks a variant of a "select" slot: a name from its order, or "@prev" (the previously picked one),
## "@next" / "@back" (cycle). Instant; the slot's cooldown shows that variant's own cooldown.
func select_variant(slot: String, v: String) -> void:
	var order := select_order(slot)
	if order.is_empty() or not selected.has(slot):
		return
	var cur := str(selected[slot])
	var pick := v
	match v:
		"@prev":
			pick = str(_prev_selected.get(slot, cur))
		"@next", "@back":
			pick = order[posmod(order.find(cur) + (1 if v == "@next" else -1), order.size())]
	if not pick in order or pick == cur:
		return
	_prev_selected[slot] = cur
	selected[slot] = pick
	_sync_select_cd(slot)
	if hooks.has("selected"):
		hooks.selected.call(self, slot, pick)


## A "select" slot's cooldown = its active variant's own cooldown, or the shared lockout if that is longer
## (variants with "no_lockout" ignore the lockout, e.g. Link's Detonate).
func _sync_select_cd(slot: String) -> void:
	var v := active_variant(slot)
	var bk: Dictionary = banks[slot]
	var left := float(bk.get(v, 0.0))
	var total := float(bank_total[slot].get(v, 1.0))
	var vab = def.abilities[slot].variants.get(v)
	if not (vab is Dictionary and bool(vab.get("no_lockout", false))) and float(lockout[slot]) > left:
		left = float(lockout[slot])
		total = float(lockout_total[slot])
	cooldowns[slot] = left
	cd_total[slot] = maxf(total, 0.01)


## A variant of a "select" slot was used: its own cooldown starts, and (unless "no_lockout") so does the
## slot's shared "lockout" from the "select" block.
func _spend_bank(slot: String, ab: Dictionary, cd: float, ctx: Dictionary) -> void:
	var v := active_variant(slot)
	banks[slot][v] = cd
	bank_total[slot][v] = maxf(cd, 0.01)
	if not bool(ab.get("no_lockout", false)):
		var l := maxf(Effects.num(def.abilities[slot].select.get("lockout", 0.0), ctx, 0.0), 0.0)
		if l > 0.0:
			lockout[slot] = l
			lockout_total[slot] = l
	_sync_select_cd(slot)


## Sets one variant's cooldown (a kit restarting it, e.g. Link's bomb once it has exploded).
func set_variant_cooldown(slot: String, v: String, seconds: float) -> void:
	if not banks.has(slot) or not banks[slot].has(v):
		return
	banks[slot][v] = maxf(seconds, 0.0)
	bank_total[slot][v] = maxf(seconds, 0.01)
	_sync_select_cd(slot)


func _tick_banks(delta: float) -> void:
	for slot in banks:
		var bk: Dictionary = banks[slot]
		for v in bk:
			if bk[v] > 0.0:
				bk[v] = maxf(bk[v] - delta, 0.0)
		lockout[slot] = maxf(float(lockout[slot]) - delta, 0.0)
		_sync_select_cd(slot)


## After casting an ability with a "recast", the slot casts the recast for `window` seconds
## (or while you have its `status`) up to `charges` times. Its full cooldown waits until then.
func _open_recast(ab: Dictionary, ctx: Dictionary) -> void:
	var rc: Dictionary = ab.recast
	var chain = ab.get("recast_chain")
	var status := str(rc.get("status", ""))
	var window := Effects.num(rc.get("window"), ctx, 1.0e9 if status != "" else 3.0)
	# A recast chain allows one recast per entry unless "charges" says otherwise.
	var charges := int(Effects.num(rc.get("charges"), ctx, float(chain.size()) if chain is Array else 1.0))
	recasts[ab.slot] = {"until": world.time + window, "charges": charges if charges > 0 else -1, "status": status}
	recast_charges[ab.slot] = recasts[ab.slot].charges
	recast_stage[ab.slot] = 0
	var gap := ability_cooldown(rc, ctx)
	cooldowns[ab.slot] = gap
	cd_total[ab.slot] = maxf(gap, 0.01)
	_update_recasts()


func _spend_recast(slot: String) -> void:
	var r: Dictionary = recasts[slot]
	var base = base_ability(slot)
	var chain = base.get("recast_chain") if base is Dictionary else null
	if chain is Array and int(recast_stage[slot]) + 1 < chain.size():
		# The next entry of the chain gets a fresh window ("window" on that entry, else the first one's).
		recast_stage[slot] = int(recast_stage[slot]) + 1
		var nxt: Dictionary = chain[recast_stage[slot]]
		if str(r.status) == "":
			var wctx := {"caster": self, "rank": maxi(int(ranks.get(slot, 1)), 1)}
			r.until = world.time + Effects.num(nxt.get("window", chain[0].get("window", 3.0)), wctx, 3.0)
	if int(r.charges) > 0:
		r.charges = int(r.charges) - 1
		recast_charges[slot] = r.charges
		if int(r.charges) == 0:
			_close_recast(slot)


func _update_recasts() -> void:
	for slot in recasts.keys():
		var r: Dictionary = recasts[slot]
		var left: float = r.until - world.time
		if r.status != "":
			var s := find_status(r.status)
			left = minf(left, float(s.time)) if not s.is_empty() else 0.0
		if left <= 0.0:
			_close_recast(slot)
		else:
			recast_left[slot] = left


# ------------------------------------------------------- charged abilities ---

## An ability with a "charge" block: pressing its key starts charging (slowed, no attacks or other
## abilities, an optional "anim_set"), releasing it fires with `charge` (0-1) set for its formulas.
## It fires on its own after "auto" seconds; a release before "min" fires as soon as "min" is reached.
func _start_charge(slot: String, ab: Dictionary, ctx: Dictionary, aim: Vector2) -> void:
	var spec: Dictionary = ab.charge
	charging = {"slot": slot, "ab": ab, "ctx": ctx, "t": 0.0, "amount": 0.0, "release": false, "aim": aim,
		"min": maxf(Effects.num(spec.get("min"), ctx, 0.0), 0.0),
		"max": maxf(Effects.num(spec.get("max"), ctx, 1.0), 0.05),
		"auto": maxf(Effects.num(spec.get("auto"), ctx, 3.0), 0.1)}
	charge_slot = slot
	charge_amount = 0.0
	aim_point = aim
	var slow := clampf(Effects.num(spec.get("slow"), ctx, 0.0), 0.0, 0.95)
	var buff := {"type": "buff", "id": "_charging", "time": float(charging.auto) + 1.0, "add": {},
		"mult": {"move_speed": 1.0 - slow} if slow > 0.0 else {}, "hidden": true}
	if spec.has("anim_set"):
		buff.anim_set = str(spec.anim_set)
	add_status(buff, self, "_charging")
	if hooks.has("charge_start"):
		hooks.charge_start.call(self, slot, ctx)


func _tick_charge(delta: float) -> void:
	var c: Dictionary = charging
	# Stunned, silenced, knocked up...: the charge is lost (a "charge" block's "interrupt_cooldown").
	if not can_cast(true, true):
		var spec: Dictionary = c.ab.charge
		cancel_charge(Effects.num(spec.get("interrupt_cooldown"), c.ctx, cd_total[c.slot]) if spec.has("interrupt_cooldown") else -1.0)
		return
	var rate := 1.0
	if hooks.has("charge_rate"):
		rate = maxf(float(hooks.charge_rate.call(self, str(c.slot))), 0.0)
	c.t = float(c.t) + delta
	c.amount = minf(float(c.amount) + delta * rate / float(c.max), 1.0)
	charge_amount = c.amount
	if aim_point.is_finite():
		face(aim_point)
	if float(c.t) >= float(c.auto) or (bool(c.release) and float(c.t) >= float(c.min)):
		release_charge(aim_point)


## Fires the charged ability toward `aim` (or as soon as its minimum charge is reached).
func release_charge(aim = null) -> void:
	var c = charging
	if c == null:
		return
	if aim is Vector2 and aim.is_finite():
		aim_point = world.map.clamp_inside(aim)
	if float(c.t) < float(c.min):
		c.release = true
		return
	charging = null
	charge_slot = ""
	remove_status_id("_charging", self)
	var ab: Dictionary = c.ab
	var ctx: Dictionary = c.ctx
	ctx.charge = float(c.amount)
	ctx.charge_time = float(c.t)
	ctx.origin = global_position
	ctx.range = Effects.num(ab.range, ctx, float(ctx.get("range", 700.0)))
	if ab.targeting in ["direction", "point"] and aim_point.is_finite():
		var to := aim_point - global_position
		if to.length() > 1.0:
			ctx.dir = to.normalized()
			ctx.pos = global_position + ctx.dir * minf(to.length(), float(ctx.range))
	elif ab.targeting == "self":
		ctx.pos = global_position
	face(global_position + Vector2(ctx.dir) * 10.0)
	var slot: String = c.slot
	var ct := Effects.num(ab.cast_time, ctx, 0.0)
	var variant := 1 + SLOTS.find(slot)
	var clip := _cast_clip(ab, ctx)
	world.note_cast(self, slot, false, "", ctx, ct)
	if ct > 0.0:
		casting = {"ab": ab, "ctx": ctx, "time": ct}
		begin_windup(ANIM_CAST, ct, Vector2.ZERO if ab.targeting == "self" else ctx.dir, ctx.dir * float(ctx.range))
		start_action(ANIM_CAST, variant, ct, 0.0, clip)
	else:
		set_anim_lock(ANIM_CAST, 0.25)
		start_action(ANIM_CAST, variant, 0.0, 0.0, clip)
		_execute(ab, ctx)
	charge_amount = 0.0


## The ability being charged, also on clients (found from charge_slot: the slot's ability, or the entry
## of its recast chain that has a "charge" block). Null while nothing charges.
func charging_ability():
	if charging != null:
		return charging.ab
	if charge_slot == "":
		return null
	var ab = base_ability(charge_slot)
	if ab is Dictionary and ab.get("charge") is Dictionary:
		return ab
	if ab is Dictionary and ab.get("recast_chain") is Array:
		for rc in ab.recast_chain:
			if rc.get("charge") is Dictionary:
				return rc
	return null


## Drops a charge without firing; `cooldown` >= 0 sets the slot's cooldown (a refund or a penalty).
func cancel_charge(cooldown := -1.0) -> void:
	var c = charging
	if c == null:
		return
	charging = null
	charge_slot = ""
	charge_amount = 0.0
	remove_status_id("_charging", self)
	if cooldown >= 0.0:
		cooldowns[c.slot] = cooldown
		cd_total[c.slot] = maxf(cooldown, 0.01)
	if hooks.has("charge_cancel"):
		hooks.charge_cancel.call(self, str(c.slot))


## The sprite clip an ability's cast plays ("anim": a name, or a list that takes turns); a fully charged
## release plays "<anim>_full" if the sprite has it. A kit's "cast_clip" hook can swap it (e.g. an air version).
func _cast_clip(ab: Dictionary, ctx: Dictionary) -> String:
	var a = ab.get("anim")
	if a is Array and not a.is_empty():
		a = a[_cast_serial % a.size()]
	if not (a is String) or a == "":
		return ""
	var clip: String = a
	if float(ctx.get("charge", 0.0)) >= 0.999 and sprite_info != null and sprite_info.clips.has(clip + "_full"):
		clip += "_full"
	var hk = hooks.get("cast_clip")
	if hk is Callable:
		clip = str(hk.call(self, ab, clip))
	return clip


## "buffer": a press up to that many seconds before the ability is ready (its cooldown, a cast or an
## attack in the way) is kept and cast as soon as possible.
func _buffer_cast(ab: Dictionary, slot: String, aim: Vector2, tid: int, free: bool, approach: bool, aim2: Vector2) -> void:
	if _retrying:
		return
	var b := Effects.num(ab.get("buffer", DEFAULT_CAST_BUFFER), {"caster": self, "rank": maxi(int(ranks.get(slot, 1)), 1)}, 0.0)
	var wait: float = 0.0 if free else float(cooldowns.get(slot, 0.0))
	if b <= 0.0 or wait > b:
		return
	if casting != null:
		wait = maxf(wait, float(casting.time))
	if not bool(ab.get("cancels_attacks", false)):
		wait = maxf(wait, recovery_lock)
		if attack_committed():
			wait = maxf(wait, windup_left)
	wait = maxf(wait, _own_action_left())
	if sion != null:
		wait = maxf(wait, sion.q_lock)
		if slot == "r":
			wait = maxf(wait, sion.e_lock)
	# Keep the latest press through our own animation, but never queue a long cooldown.
	_buffered = {"slot": slot, "aim": aim, "aim2": aim2, "tid": tid, "approach": approach, "until": world.time + wait + b}


## Seconds until an action of the champion's own that buffers casts is over: a dash or a "busy" status whose
## effect has "buffer_casts" (an ability playing itself out, its end lag). 0 when none is running.
func _in_own_dash() -> bool:
	if forced == null or not bool(forced.get("dash", false)):
		return false
	var fc = forced.get("ctx", {})
	return fc is Dictionary and fc.get("caster") == self


func _own_action_left() -> float:
	var left := 0.0
	if forced != null and forced.dash and bool(forced.e.get("buffer_casts", false)):
		left = float(forced.time)
	for s in statuses:
		if s.type == "busy" and bool(s.get("buffer_casts", false)):
			left = maxf(left, float(s.time))
	return left


## "while_cc" abilities can be used through stuns, roots, pins, silences, taunts and sleep, but not while
## airborne, in stasis, busy, suppressed (a stun with "suppress") or barred from casting ("no_cast").
func _can_act_through_cc() -> bool:
	return not dead and forced == null and not has_status("stasis") and not has_status("busy") and not has_status("no_cast") \
		and not statuses.any(func(s): return s.type == "stun" and bool(s.get("suppress", false)))


## The recast is over: the ability's full cooldown starts now.
func _close_recast(slot: String) -> void:
	recasts.erase(slot)
	recast_left[slot] = 0.0
	recast_charges[slot] = 0
	recast_stage[slot] = 0
	var ab = base_ability(slot)
	if ab != null and not (ab.get("recast") is Dictionary and bool(ab.recast.get("ignore_cooldown", false))):
		var cd := ability_cooldown(ab)
		cooldowns[slot] = cd
		cd_total[slot] = maxf(cd, 0.01)


func _make_ctx(ab: Dictionary, aim: Vector2, tid: int, aim2 := Vector2.INF) -> Dictionary:
	var r := maxi(int(ranks.get(ab.slot, 1)), 1)
	_cast_serial += 1
	var ctx := {"caster": self, "team": team, "ability": ab.name, "char": char_id, "color": color,
		"origin": global_position, "target": self, "i": 0, "rank": r, "src_slot": ab.slot, "tid": tid,
		"cast_id": _cast_serial}
	if ab.get("auto_rank", false) and ab.slot in SLOTS:
		ctx.rank_mult = 1.0 + (0.5 if ab.slot == "r" else 0.25) * (r - 1)
	var rng := Effects.num(ab.range, ctx, 700.0)
	ctx.range = rng
	var to := aim - global_position
	var dir := to.normalized() if to.length() > 1.0 else Vector2(facing, 0)
	ctx.dir = dir
	match ab.targeting:
		"self":
			ctx.pos = global_position
		"unit", "ally", "champion":
			# Targeted spells reach `range` from center to center (basic attacks go edge to edge).
			var t := _cast_target(ab, aim, tid)
			if t == null or global_position.distance_to(t.global_position) > rng:
				return {}
			if (ab.has("target_if") or bool(ab.get("allies_too", false))) and not _valid_cast_target(ab, t):
				return {}
			ctx.target = t
			ctx.pos = t.global_position
			ctx.targeted = ab.targeting == "unit" or (ab.targeting == "champion" and t.team != team)
			if t != self:
				ctx.dir = (t.global_position - global_position).normalized()
		"vector":
			# Two points (like Viktor's E): `aim` is the first point (clamped to range), `aim2` only sets the
			# direction from it. Without a usable second point the line runs on away from the caster.
			ctx.pos = global_position + dir * minf(to.length(), rng)
			var d2: Vector2 = aim2 - Vector2(ctx.pos) if aim2.is_finite() else Vector2.ZERO
			ctx.dir = d2.normalized() if d2.length() > 10.0 else dir
		_:
			ctx.pos = global_position + dir * minf(to.length(), rng)
	return ctx


## The unit a targeted ability would hit: the clicked unit `tid` if it's a valid target, else the
## one nearest to `aim`.
func _cast_target(ab: Dictionary, aim: Vector2, tid: int) -> Unit:
	var t = world.entities.get(tid)
	if t is Unit and _valid_cast_target(ab, t):
		return t
	if ab.targeting == "champion":
		return world.pick_champion(aim, team, 100.0)
	if ab.has("target_if") or bool(ab.get("allies_too", false)):
		return pick_cast_target(ab, aim, 100.0)
	return world.pick_unit(aim, team, ab.targeting == "unit", 100.0, bool(ab.get("structures", false)))


## The unit nearest to `aim` (within `tolerance` of its selection circle) that `ab` may target. Used for
## abilities with "allies_too" (a "unit" spell that may also target allies, never yourself) or "target_if"
## (an expression the target must pass, e.g. "t_champion or t_epic").
func pick_cast_target(ab: Dictionary, aim: Vector2, tolerance: float) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in world.units:
		if not _valid_cast_target(ab, u):
			continue
		var d: float = u.global_position.distance_to(aim) - u.selection_radius()
		if d <= tolerance and d < bd:
			bd = d
			best = u
	return best


func _valid_cast_target(ab: Dictionary, t: Unit) -> bool:
	if ab.targeting == "champion":
		return t.is_champion and not t.dead and t.targetable() and t.visible_to(team)
	var enemy: bool = ab.targeting == "unit"
	var ok: bool = _unit_ok(t, enemy) or (bool(ab.get("structures", false)) and t.is_structure and not t.dead and (t.team != team) == enemy)
	# "allies_too": a "unit" ability that can also target allied units (never yourself), e.g. Lilly's R.
	if not ok and enemy and bool(ab.get("allies_too", false)) and t != self:
		ok = _unit_ok(t, false)
	if ok and ab.has("target_if"):
		ok = Effects.num(ab.target_if, {"caster": self, "team": team, "target": t, "rank": maxi(int(ranks.get(str(ab.get("slot", "")), 1)), 1)}, 1.0) != 0.0
	return ok


# -------------------------------------------------------- walk into range ---

## Like League, targeted spells and ground-targeted areas aimed out of range walk you into range
## first and then cast ("approach" on the ability, see Content._ability). Skillshots and movement
## spells (dashes, blinks, Flash) never do: they go off right away, clamped to their range.
func _needs_approach(ab: Dictionary, aim: Vector2, tid: int) -> bool:
	if not bool(ab.get("approach", false)) or not aim.is_finite():
		return false
	var goal := _approach_goal(ab, aim, tid)
	return goal.is_finite() and global_position.distance_to(goal) > _cast_range(ab)


func _cast_range(ab: Dictionary) -> float:
	return Effects.num(ab.range, {"caster": self, "target": self, "rank": maxi(int(ranks.get(ab.slot, 1)), 1)}, 700.0)


## Where an approaching cast is headed: its target unit, or the aimed point (INF: no target).
func _approach_goal(ab: Dictionary, aim: Vector2, tid: int) -> Vector2:
	if ab.targeting in UNIT_TARGETING:
		var t := _cast_target(ab, aim, tid)
		return t.global_position if t != null else Vector2.INF
	return aim


func _queue_cast(kind: String, slot, aim: Vector2, tid: int, ab: Dictionary) -> bool:
	if ab.targeting in UNIT_TARGETING:
		var t := _cast_target(ab, aim, tid)
		if t == null:
			return false
		tid = t.net_id
	pending_cast = {"kind": kind, "slot": slot, "aim": aim, "tid": tid, "best": INF, "stall": 0.0}
	attack_target = null
	amove = null
	cancel_attack_windup()
	_cancel_recall()
	_tick_pending_cast(0.0)
	return true


func _pending_ability(p: Dictionary):
	match str(p.kind):
		"item":
			var it = item_def(int(p.slot))
			return it.active if it != null else null
		"summoner":
			return summoner_ability(int(p.slot))
		"trinket":
			return trinket_def() if trinket_charges > 0 else null
	return active_ability(str(p.slot))


## Walks toward a queued cast and casts it once in range. Gives up when its target is gone (dead,
## out of sight, untargetable) or when walking no longer gets a ground-targeted cast any closer.
func _tick_pending_cast(delta: float) -> void:
	var p = pending_cast
	if p == null:
		return
	var ab = _pending_ability(p)
	if ab == null or dead:
		_drop_pending_cast()
		return
	var goal: Vector2 = p.aim
	var chase: bool = ab.targeting in UNIT_TARGETING
	if chase:
		var t = world.entities.get(int(p.tid))
		if not (t is Unit and _valid_cast_target(ab, t)):
			_drop_pending_cast()
			return
		goal = t.global_position
	var d := global_position.distance_to(goal)
	if d > _cast_range(ab):
		if d < float(p.best) - 1.0:
			p.best = d
			p.stall = 0.0
		elif not chase and casting == null and can_move():
			p.stall = float(p.stall) + delta
			if p.stall > 1.0:
				_drop_pending_cast()
				return
		if not (move_goal is Vector2) or move_goal.distance_to(goal) > 40.0:
			move_goal = goal
		return
	pending_cast = null
	move_goal = null
	path = PackedVector2Array()
	match str(p.kind):
		"item":
			use_item(int(p.slot), p.aim, int(p.tid))
		"summoner":
			use_summoner(int(p.slot), p.aim, int(p.tid))
		"trinket":
			use_trinket(p.aim)
		_:
			cast(str(p.slot), p.aim, int(p.tid))


func _drop_pending_cast() -> void:
	if pending_cast != null:
		pending_cast = null
		move_goal = null
		path = PackedVector2Array()


## Where this champion is walking to (for the path line on the minimap), INF when it isn't.
func nav_goal() -> Vector2:
	if dead or move_dir != Vector2.ZERO:
		return Vector2.INF
	if move_goal is Vector2:
		return move_goal
	if amove is Vector2 and attack_target == null:
		return amove
	if is_instance_valid(attack_target) and not attack_target.dead \
			and global_position.distance_to(attack_target.global_position) > attack_reach(attack_target):
		return attack_target.global_position
	return Vector2.INF


func _unit_ok(t: Unit, enemy: bool) -> bool:
	return not t.dead and not (t is JunglePlant) and t.targetable() and not t.is_structure and (t.team != team) == enemy and t.visible_to(team)


## slot: q/w/e/r, "all" or "basic" (q, w and e). percent: reduce by that fraction of the remaining time.
## A negative amount lengthens running cooldowns (a ready ability stays ready with "percent").
func change_cooldown(slot: String, amount: float, reset: bool, percent := false) -> void:
	for s in SLOTS:
		if slot == "all" or slot == s or (slot == "basic" and s != "r"):
			var before: float = cooldowns[s]
			if reset:
				cooldowns[s] = 0.0
			elif percent:
				cooldowns[s] = maxf(cooldowns[s] * (1.0 - amount), 0.0)
			else:
				cooldowns[s] = maxf(cooldowns[s] - amount, 0.0)
			if not reset and cd_floor_end.has(s):   # "cooldown_min": cuts (Shojin...) can't go below it either
				cooldowns[s] = maxf(cooldowns[s], minf(float(cd_floor_end[s]) - world.time, before))
			if cooldowns[s] > cd_total[s]:
				cd_total[s] = cooldowns[s]   # lengthened: the HUD's sweep starts over from full
			if banks.has(s):
				# "select" abilities: every variant's own cooldown and the shared lockout change the same way.
				var bk: Dictionary = banks[s]
				for v in bk:
					if reset:
						bk[v] = 0.0
					elif percent:
						bk[v] = maxf(bk[v] * (1.0 - amount), 0.0)
					else:
						bk[v] = maxf(bk[v] - amount, 0.0)
					if bk[v] > float(bank_total[s][v]):
						bank_total[s][v] = bk[v]
				if reset:
					lockout[s] = 0.0
				elif percent:
					lockout[s] = maxf(float(lockout[s]) * (1.0 - amount), 0.0)
				else:
					lockout[s] = maxf(float(lockout[s]) - amount, 0.0)
				_sync_select_cd(s)


func change_item_cooldown(item_id: String, amount: float, reset: bool) -> void:
	for inst in items:
		if inst != null and (item_id == "all" or inst.id == item_id):
			inst.cd = 0.0 if reset else maxf(inst.cd - amount, 0.0)


## Puts an item's active on cooldown (shown on its slot).
func set_item_cooldown(item_id: String, amount: float) -> void:
	for inst in items:
		if inst != null and inst.id == item_id:
			inst.cd = maxf(amount, 0.0)
			inst.cd_total = maxf(amount, 0.01)


## Puts a passive trigger on cooldown (item slots show their passives' cooldowns).
func set_trigger_cooldown(key: String, amount: float) -> void:
	if key == "":
		return
	trigger_cds[key] = maxf(amount, 0.0)
	trigger_cd_total[key] = maxf(amount, 0.01)


# ------------------------------------------------------------------ ranks ---

func can_rank_up(slot: String) -> bool:
	var ab = def.abilities.get(slot)
	if ab == null or skill_points <= 0:
		return false
	var r := int(ranks.get(slot, 0))
	if r >= int(ab.max_rank):
		return false
	var ul: Array = ab.unlock_levels
	var need := int(ul[r]) if r < ul.size() else 1
	return level >= need


func rank_up(slot: String) -> bool:
	if not can_rank_up(slot):
		return false
	ranks[slot] += 1
	skill_points -= 1
	world.fx("rankup", {"v": net_id, "s": slot})
	trigger("rank_up", self, null, {"cast_slot": slot})
	return true


func max_ranks() -> void:
	for s in SLOTS:
		var ab = def.abilities.get(s)
		if ab != null:
			ranks[s] = int(ab.max_rank)
	skill_points = 0


# ---------------------------------------------------------------- empower ---

func add_empower_points(n: int) -> void:
	empower_points = maxi(empower_points + n, 0)


## Abilities with an "empowered" version can be switched to it (for good) by spending an
## empower point (Alt+Q/W/E/R).
func can_empower(slot: String) -> bool:
	var ab = def.abilities.get(slot)
	return empower_points > 0 and ab != null and ab.get("empowered") is Dictionary and not empowered.get(slot, false)


func empower(slot: String) -> bool:
	if not can_empower(slot):
		return false
	empower_points -= 1
	empowered[slot] = true
	world.fx("rankup", {"v": net_id, "s": slot})
	world.fx("text", {"pos": global_position + Vector2(0, -90), "text": "%s empowered!" % def.abilities[slot].empowered.name,
		"color": Color(1, 0.8, 0.3), "size": 24})
	trigger("empower", self, null, {"cast_slot": slot})
	return true


# ---------------------------------------------------------------- passive ---

## Collects the character passive's triggers plus every owned item's passives.
## Passives with the same "unique" name (default: item id + index) don't stack.
func _rebuild_triggers() -> void:
	trig_list = []
	slot_keys = [[], [], [], [], [], []]
	var seen := {}
	var ptr: Array = def.passive.triggers
	for i in ptr.size():
		trig_list.append({"tr": ptr[i], "key": "p%d" % i, "src": "passive", "slot": -1, "name": str(def.passive.name), "color": color})
	for id in augments:
		var a: Dictionary = Game.Mayhem.AUGMENTS[id]
		if a.has("trigger"):
			trig_list.append({"tr": a.trigger, "key": "augment:" + id, "src": "passive", "slot": -1,
				"name": a.name, "color": Game.Mayhem.TIER_COLORS[a.tier]})
	for slot in ITEM_SLOTS:
		var inst = items[slot]
		if inst == null:
			continue
		var it = Game.items.get(inst.id)
		if it == null:
			continue
		for j in it.passives.size():
			var p: Dictionary = it.passives[j]
			if not p.has("on"):
				continue
			var key := "%s#%d" % [inst.id, j]
			var u := str(p.get("unique", key))
			if seen.has(u):
				continue
			seen[u] = true
			slot_keys[slot].append(key)
			trig_list.append({"tr": p, "key": key, "src": inst.id, "slot": slot, "name": it.name, "color": it.color})
	trig_by_event = {}
	for r in trig_list:
		var ev := str(r.tr.on)
		if not trig_by_event.has(ev):
			trig_by_event[ev] = []
		trig_by_event[ev].append(r)


func trigger(event: String, target = null, pos = null, extra := {}, only := "") -> bool:
	if puppet or _trigger_depth > 3:
		return false
	if only.is_empty():
		PrismaticItems.event(self, event, target, extra)
		if world.treeline != null:
			TreelineItems.event(self, event, target, extra)
	var list = trig_by_event.get(event)
	if list == null:
		return _status_triggers(event, target, pos, extra) if only == "" else false
	var fired := false
	var excl := str(extra.get("exclude", ""))
	var excl_unique := str(extra.get("exclude_unique", ""))
	for r in list:
		var tr: Dictionary = r.tr
		if (only != "" and r.key != only) or trigger_cds.get(r.key, 0.0) > 0.0 or (excl != "" and r.key == excl):
			continue
		if excl_unique != "" and tr.get("unique") == excl_unique:
			continue
		if extra.get("is_proc", false) and event in PROC_GUARDED and not tr.get("procs", false):
			continue
		if event == "low_health" and hp > stats.max_hp * float(tr.get("threshold", 0.3)):
			continue
		var tgt = target if is_instance_valid(target) else self
		var tpos: Vector2 = pos if pos is Vector2 else tgt.global_position
		var is_item: bool = r.src != "passive"
		var ctx := {"caster": self, "team": team, "ability": r.name, "char": char_id, "color": r.color,
			"origin": global_position, "target": tgt, "pos": tpos, "range": 600.0, "i": int(trigger_counts.get(r.key, 0)),
			"dir": (tpos - global_position).normalized() if tpos.distance_to(global_position) > 1.0 else Vector2(facing, 0),
			"rank": level, "proc": true, "src_slot": "item" if is_item else "passive",
			"item": r.src if is_item else "", "item_slot": r.slot, "trigger_key": r.key}
		ctx.merge(extra, true)
		if extra.has("dmg_info"):
			ctx.dmg = float(extra.dmg_info.amount)
		if tr.has("if") and Effects.num(tr["if"], ctx, 1.0) == 0.0:
			continue
		if tr.has("every"):
			trigger_counts[r.key] = int(trigger_counts.get(r.key, 0)) + 1
			ctx.i = trigger_counts[r.key]
			if int(trigger_counts[r.key]) % maxi(int(Effects.num(tr.every, ctx, 1.0)), 1) != 0:
				continue
		if tr.has("chance") and randf() > Effects.num(tr.chance, ctx, 1.0):
			continue
		trigger_cds[r.key] = Effects.num(tr.get("cooldown", 0.0), ctx, 0.0) * (100.0 / (100.0 + stats.item_haste) if is_item else 1.0)
		if r.src == "guardian_angel" and has_page_rune(8324):
			trigger_cds[r.key] *= 0.85
		trigger_cd_total[r.key] = trigger_cds[r.key]
		if Game.debug_log and event != "interval":
			print("[proc] t=%.2f %s: %s '%s' on %s" % [world.time, display_name, r.key, str(tr.get("name", r.name)), event])
		_trigger_depth += 1
		Effects.run(tr.get("effects"), ctx)
		_trigger_depth -= 1
		if is_item:
			ItemFx.emit(self, r.src, event, tgt)
		fired = true
	if only == "" and _status_triggers(event, target, pos, extra):
		fired = true
	return fired


## Buffs/marks can carry their own "triggers" while they last (e.g. "your next 3 attacks
## stun", Ardent Censer). They run as the status' giver, aimed at the event's target.
func _status_triggers(event: String, target, pos, extra: Dictionary) -> bool:
	var fired := false
	for s in statuses.duplicate():
		var trs = s.get("triggers")
		if not (trs is Array):
			continue
		for j in trs.size():
			var tr = trs[j]
			if not (tr is Dictionary) or str(tr.get("on", "")) != event:
				continue
			var key := "s:%s:%d:%d" % [s.key, int(s.get("trig_sig", 0)), j]
			if trigger_cds.get(key, 0.0) > 0.0:
				continue
			if extra.get("is_proc", false) and event in PROC_GUARDED and not tr.get("procs", false):
				continue
			var giver = s.source if is_instance_valid(s.source) else null
			# "while_dead": the trigger also fires while its giver is dead (Lilly's R revive on an ally).
			if giver == null or (giver.dead and giver != self and not bool(tr.get("while_dead", false))):
				continue
			var tgt = target if is_instance_valid(target) else self
			var tpos: Vector2 = pos if pos is Vector2 else tgt.global_position
			var ctx := {"caster": giver, "team": giver.team, "ability": str(s.get("id", "buff")), "char": giver.char_id,
				"color": giver.color, "origin": global_position, "target": tgt, "pos": tpos, "range": 600.0, "holder": self,
				"dir": (tpos - global_position).normalized() if tpos.distance_to(global_position) > 1.0 else Vector2(facing, 0),
				"rank": giver.get_level(), "proc": true, "src_slot": "item" if s.has("item") else "passive",
				"item": str(s.get("item", "")), "i": int(s.get("fired", 0))}
			ctx.merge(extra, true)
			if extra.has("dmg_info"):
				ctx.dmg = float(extra.dmg_info.amount)
			if tr.has("if") and Effects.num(tr["if"], ctx, 1.0) == 0.0:
				continue
			s.fired = int(s.get("fired", 0)) + 1
			if tr.has("every") and int(s.fired) % maxi(int(Effects.num(tr.every, ctx, 1.0)), 1) != 0:
				continue
			trigger_cds[key] = Effects.num(tr.get("cooldown", 0.0), ctx, 0.0)
			_trigger_depth += 1
			Effects.run(tr.get("effects"), ctx)
			_trigger_depth -= 1
			fired = true
			var charges := int(Effects.num(tr.get("charges", 0), ctx, 0.0))
			if bool(tr.get("consume", false)) or (charges > 0 and int(s.fired) >= charges):
				statuses.erase(s)
				stats_dirty = true
				break
	return fired


func on_attack_hit(t, crit := false) -> void:
	if rune_state != null and rune_state.has(8021):
		rune_state.state.fleet = minf(float(rune_state.state.get("fleet", 0.0)) + 6.0, 100.0)
	energy = minf(energy + 6.0, 100.0)
	if energy >= 100.0 and trig_by_event.has("energized"):
		energy = 0.0
		trigger("energized", t, null, {"crit_hit": crit, "onhit": true})
	trigger("attack", t, null, {"crit_hit": crit, "onhit": true})


func on_damaged(_amount: float, src) -> void:
	_cancel_recall()
	trigger("damaged", src)
	if not dead and hp < stats.max_hp * 0.5:
		trigger("low_health", self)


func on_kill(victim) -> void:
	if sion != null and victim is Unit:
		sion.gain_health(victim)
	if rune_state != null:
		rune_state.on_kill(victim)
	var p: Vector2 = victim.global_position if is_instance_valid(victim) else global_position
	if victim is Minion or victim is Monster or (victim is Summon and not victim.is_ward):
		cs += 1
	trigger("kill", victim, p)
	if hooks.has("kill"):
		hooks.kill.call(self, victim)
	if victim is Champion:
		trigger("champion_kill", victim, p)


func on_takedown(victim, assist: bool) -> void:
	if rune_state != null:
		rune_state.takedown(victim)
	if assist:
		assists += 1
		if sion != null and victim is Champion:
			sion.gain_health(victim)
	trigger("takedown", victim, victim.global_position if is_instance_valid(victim) else global_position, {"amount": 0.0 if assist else 1.0})


func _cheat_death() -> bool:
	if sion != null and sion.form == SionKit.ZOMBIE:
		return false
	if has_meta("no_revive"):
		return false
	if trigger("lethal", self):
		hp = maxf(hp, 1.0)
		return true
	return false


func change_counter(id: String, e: Dictionary, ctx: Dictionary) -> void:
	var v := float(counters.get(id, 0.0))
	if e.has("set"):
		v = Effects.num(e.set, ctx, 0.0)
	v += Effects.num(e.get("add"), ctx, 0.0)
	if e.has("mult"):
		v *= Effects.num(e.mult, ctx, 1.0)
	if e.has("max"):
		v = minf(v, Effects.num(e.max, ctx, v))
	v = maxf(v, Effects.num(e.get("min"), ctx, 0.0))
	counters[id] = v
	stats_dirty = true


# ------------------------------------------------------------------ items ---

func item_def(slot: int):
	if slot < 0 or slot >= ITEM_SLOTS or items[slot] == null:
		return null
	return Game.items.get(items[slot].id)


func has_item(id: String) -> bool:
	for inst in items:
		if inst != null and inst.id == id:
			return true
	return false


func count_items(rarity: String) -> int:
	var n := 0
	for inst in items:
		if inst != null:
			var it = Game.items.get(inst.id)
			if it != null and (rarity == "" or it.rarity == rarity):
				n += 1
	return n


func can_shop() -> bool:
	if sion != null and sion.form == SionKit.ZOMBIE:
		return false
	if world.aram:
		return dead or (not aram_shop_locked and in_base_shop_range())
	if dead or world.map.data.get("shop_anywhere", false):
		return true
	return in_base_shop_range()


func in_base_shop_range() -> bool:
	return global_position.distance_to(world.map.spawn_point(team)) <= world.map.fountain_radius * 1.25


func shop_closed_reason() -> String:
	return "Shop before leaving base or while dead" if world.aram else "You can only shop in your base (or while dead)"


## What buying `id` would cost right now, after the value of owned components
## it would use up. Returns {cost, uses: [item slots consumed]}.
func price_for(id: String) -> Dictionary:
	var it = Game.items.get(id)
	if it == null:
		return {"cost": 999999, "uses": []}
	var used := []
	var discount := _discount(it, used)
	if it.rarity == "boots" and id != "boots" and has_page_rune(8304) and (rune_state.state.get("shoes", false) if rune_state != null else rune_shoes):
		var boots_slot := used.any(func(slot): return items[slot] != null and items[slot].id == "boots")
		if boots_slot: discount += 50
	return {"cost": maxi(it.cost - discount, 0), "uses": used}


func _discount(it: Dictionary, used: Array) -> int:
	var total := 0
	for c in it.from:
		var found := -1
		for s in ITEM_SLOTS:
			if items[s] != null and items[s].id == c and not used.has(s):
				found = s
				break
		if found >= 0:
			used.append(found)
			total += int(Game.items[c].cost)
		elif Game.items.has(c):
			total += _discount(Game.items[c], used)
	return total


## Returns "" if the purchase is allowed, otherwise the reason why not.
func check_buy(id: String) -> String:
	var it = Game.items.get(id)
	if it == null or not it.buyable:
		return "That item can't be bought"
	if not can_shop():
		return shop_closed_reason()
	if level < int(it.min_level):
		return "Requires level %d" % int(it.min_level)
	if id == PrismaticAnvil.ID:
		if not anvil_offers.is_empty():
			return "Choose your pending Prismatic item first."
		if PrismaticAnvil.pool(self).size() < 3:
			return "Fewer than three eligible Prismatic items remain."
	var p := price_for(id)
	var rules := purchase_rules_error(id, p.uses)
	if not rules.is_empty():
		return rules
	if it.rarity == "boots" and has_page_rune(8304) and not (rune_state.state.get("shoes", false) if rune_state != null else rune_shoes):
		return "Magical Footwear: wait for your free boots"
	var fee := 0 if gold >= p.cost else 50
	var credit := 0.0
	if has_page_rune(8323) and world.time >= 120.0:
		credit = 150.0 + 5.0 * floorf(world.time / 60.0)
	if gold + credit + 0.01 < p.cost + (fee if credit > 0.0 and gold >= 0.0 else 0):
		return "Not enough gold (%d needed)" % p.cost
	return ""


func purchase_rules_error(id: String, uses: Array, selecting := false) -> String:
	var it: Dictionary = Game.items[id]
	for s in ITEM_SLOTS:
		var inst = items[s]
		if inst == null or uses.has(s):
			continue
		var other = Game.items.get(inst.id)
		if other == null:
			continue
		if it.rarity == "mythic" and other.rarity == "mythic":
			return "You can only own one Mythic item"
		if not (inst.id == id and it.stack > 1):
			for g in it.groups:
				if world.treeline != null and id != inst.id and id in ["hunters_machete", "hunters_talisman"] \
						and inst.id in ["hunters_machete", "hunters_talisman"]:
					continue
				if other.groups.has(g):
					return "You can only own one %s item" % str(g).replace("_", " ").capitalize()
		if it.rarity == "boots" and other.rarity == "boots":
			return "You can only own one pair of boots"
		if inst.id == id and it.limit > 0 and _count_id(id, uses) >= it.limit:
			return "You can only own %d of that" % it.limit
	if _stack_slot(id) < 0 and _free_slot(uses) < 0:
		return "Your inventory is full"
	if not selecting and not anvil_offers.is_empty() and _stack_slot(id) < 0 and items.count(null) + uses.size() < 2:
		return "One item slot is reserved for your Prismatic selection."
	return ""


func _count_id(id: String, skip: Array) -> int:
	var n := 0
	for s in ITEM_SLOTS:
		if items[s] != null and items[s].id == id and not skip.has(s):
			n += int(items[s].n)
	return n


func _stack_slot(id: String) -> int:
	var it = Game.items.get(id)
	if it == null or it.stack <= 1:
		return -1
	for s in ITEM_SLOTS:
		if items[s] != null and items[s].id == id and int(items[s].n) < it.stack:
			return s
	return -1


func _free_slot(freed: Array = []) -> int:
	for s in ITEM_SLOTS:
		if items[s] == null:
			return s
	return freed[0] if not freed.is_empty() else -1


func buy(id: String) -> String:
	var err := check_buy(id)
	if err != "":
		return err
	var p := price_for(id)
	if gold >= 0.0 and gold < p.cost:
		gold -= 50.0
	gold -= p.cost
	if id == PrismaticAnvil.ID:
		PrismaticAnvil.open(self)
		world.fx("buy", {"v": net_id, "i": id})
		trigger("buy", self, null, {"amount": float(p.cost)})
		return ""
	if rune_state != null and rune_state.has(8321) and Game.items[id].rarity == "legendary":
		add_gold(Game.items[id].cost * 0.08)
	var stack := _stack_slot(id)
	if stack >= 0:
		items[stack].n += 1
	else:
		var freed: Array = p.uses
		freed.sort()
		for s in freed:
			items[s] = null
		var slot: int = freed[0] if not freed.is_empty() else _free_slot()
		items[slot] = new_instance(id)
	_items_changed()
	world.fx("buy", {"v": net_id, "i": id})
	trigger("buy", self, null, {"amount": float(p.cost)})
	return ""


func new_instance(id: String) -> Dictionary:
	var it = Game.items.get(id)
	var n: int = it.charges if it != null and it.charges > 0 else 1
	return {"id": id, "n": n, "cd": 0.0, "cd_total": 1.0}


func sell(slot: int) -> String:
	var it = item_def(slot)
	if it == null:
		return ""
	if not can_shop():
		return shop_closed_reason()
	gold += sell_value(it)
	items[slot].n -= 1
	if items[slot].n <= 0 or it.charges > 0:
		items[slot] = null
	_items_changed()
	return ""


## Replaces an item (e.g. Tear of the Goddess line upgrades, jungle pets evolving).
func transform_item(slot: int, into: String) -> void:
	if slot < 0 or slot >= ITEM_SLOTS or items[slot] == null or not Game.items.has(into):
		return
	items[slot] = new_instance(into)
	_items_changed()
	world.fx("text", {"pos": global_position + Vector2(0, -90), "text": Game.items[into].name + "!", "color": Color(1, 0.85, 0.4), "size": 22})


func _items_changed() -> void:
	PrismaticItems.refresh(self)
	if world.treeline != null:
		TreelineItems.items_changed(self)
	_rebuild_triggers()
	_dynamic_stats = false
	for inst in items:
		if inst != null:
			var it = Game.items.get(inst.id)
			if it != null and it.dynamic:
				_dynamic_stats = true
	stats_dirty = true


func use_item(slot: int, aim: Vector2, tid: int, approach := false) -> bool:
	if sion != null and (sion.action != SionKit.IDLE or sion.q_lock > 0.0):
		return false
	if attack_action_locked():
		return false
	var it = item_def(slot)
	if it == null or it.active == null or has_status("stasis") or (dead and not it.active.get("while_dead", false)):
		return false
	if world.treeline != null and it.id == "timeworn_face_of_the_mountain" and tid in [0, net_id]:
		var chosen: Champion
		for ally: Champion in world.champions.values():
			if ally != self and ally.team == team and not ally.dead and global_position.distance_to(ally.global_position) <= 600.0 \
					and (chosen == null or ally.hp / ally.stats.max_hp < chosen.hp / chosen.stats.max_hp):
				chosen = ally
		if chosen != null:
			tid = chosen.net_id
			aim = chosen.global_position
	if has_status("no_items") and not dead:   # e.g. Darkrai's W shadow form
		return false
	var inst: Dictionary = items[slot]
	if inst.cd > 0.0 or (it.charges > 0 and int(inst.n) <= 0):
		return false
	var ab: Dictionary = it.active
	if approach and not dead and _needs_approach(ab, aim, tid):
		return _queue_cast("item", slot, aim, tid, ab)
	var ctx := _make_ctx(ab, aim, tid)
	if ctx.is_empty():
		return false
	ctx.ability = it.name
	ctx.src_slot = "item"
	ctx.item = inst.id
	ctx.item_slot = slot
	ctx.rank = level
	ctx.color = it.color
	ctx.erase("rank_mult")
	if ab.has("requires") and Effects.num(ab.requires, ctx, 1.0) == 0.0:
		world.fx("notice", {"peer": peer, "text": "%s can't be used on that" % it.name})
		return false
	var cd: float = maxf(Effects.num(ab.cooldown, ctx, 60.0), 0.0) * 100.0 / (100.0 + stats.item_haste)
	if has_page_rune(8324) and inst.id in ["zhonyas_hourglass", "gargoyle_stoneplate"]:
		cd *= 0.85
	inst.cd = cd
	inst.cd_total = maxf(cd, 0.01)
	_cancel_recall()
	if ab.targeting != "self":
		face(ctx.pos)
	world.fx("cast", {"p": global_position, "c": it.color, "v": net_id, "d": Vector2(ctx.dir).angle(), "s": "item"})
	world.note_cast(self, "item", false, str(inst.id), ctx, 0.0)
	if ab.targeting == "unit":
		world.combat_reveal(self, ctx.target)
	Effects.run(ab.effects, ctx)
	ItemFx.emit(self, str(inst.id), "active", ctx.target)
	if rune_state != null and (str(inst.id).ends_with("_potion") or str(inst.id).begins_with("elixir_")):
		rune_state.sustain(0.0, true)
	if ab.get("consume", false) and items[slot] == inst:
		inst.n -= 1
		if inst.n <= 0 and it.charges <= 0:
			items[slot] = null
			_items_changed()
	trigger("item_used", self, ctx.pos, {"cast_slot": ctx.item, "item_target": ctx.get("target", self)})
	return true


func _extra_stats(st: Dictionary, mult: Dictionary) -> void:
	for key in handicaps.get("stats", {}):
		st[key] = float(st.get(key, 0.0)) + float(handicaps.stats[key])
	mult.damage_mult = float(mult.get("damage_mult", 1.0)) * (1.0 + float(handicaps.get("damage_percent", 0.0)) / 100.0)
	if world.urf:
		st.ability_haste += 300.0
		st.summoner_haste += 300.0
		st.item_haste += 300.0
		st.move_speed += 60.0
	var legendary := 0
	var mythic = null
	var item_res := {"armor": 0.0, "magic_resist": 0.0}   # armor/MR from items (Ava's heavy armor)
	for inst in items:
		if inst == null:
			continue
		var it = Game.items.get(inst.id)
		if it == null:
			continue
		if it.rarity in ["legendary", "prismatic"]:
			legendary += 1
		elif it.rarity == "mythic":
			mythic = it
		for k in it.stats:
			var v = it.stats[k]
			var add: float = (v if v is float else Effects.num(v, {"caster": self, "target": self, "rank": level}, 0.0)) * item_stat_mult
			st[k] = float(st.get(k, 0.0)) + add
			if item_res.has(k):
				item_res[k] += add
		for k in it.stats_mult:
			var v = it.stats_mult[k]
			var f: float = v if v is float else Effects.num(v, {"caster": self, "target": self, "rank": level}, 1.0)
			mult[k] = float(mult.get(k, 1.0)) * (1.0 + (f - 1.0) * item_stat_mult)
	PrismaticItems.extra_stats(self, st, mult)
	if mythic != null and legendary > 0:
		for k in mythic.mythic_stats:
			var v = mythic.mythic_stats[k]
			var add: float = legendary * (v if v is float else Effects.num(v, {"caster": self, "target": self, "rank": level}, 0.0)) * item_stat_mult
			st[k] = float(st.get(k, 0.0)) + add
			if item_res.has(k):
				item_res[k] += add
	if rune_state != null:
		rune_state.stats(st, mult)
	if world.treeline != null:
		world.treeline.extra_stats(self, st, mult)
		TreelineItems.extra_stats(self, st)
	if hooks.has("item_stats"):
		hooks.item_stats.call(self, st, mult, item_res)
	for id in augments:
		var a: Dictionary = Game.Mayhem.AUGMENTS[id]
		var bonus: Dictionary = a.get("stats", {})
		for k in bonus:
			if k != "mana_regen" or base_stats.max_mana > 0.0:
				st[k] = float(st.get(k, 0.0)) + bonus[k]
		var multiplier: Dictionary = a.get("mult", {})
		for k in multiplier:
			mult[k] = float(mult.get(k, 1.0)) * multiplier[k]
	if sion != null:
		st.max_hp += sion.bonus_health
		if sion.form == SionKit.ZOMBIE:
			st.lifesteal += 1.0
			st.hp_regen = 0.0
		if sion.form == SionKit.ZOMBIE or sion.action in [SionKit.CHARGE, SionKit.LEAP]:
			st.ghost = 1.0


# -------------------------------------------------------------- summoners ---

func summoner_def(i: int):
	var spell = Game.summoners.get(summoners[i]) if i >= 0 and i < summoners.size() else null
	return world.treeline.summoner(self, spell) if world.treeline != null and spell != null else spell


func has_page_rune(id: int) -> bool:
	return id in rune_page.get("major", []) or id in rune_page.get("minor", [])


## The ability a summoner slot casts right now: its recast while you have the recast's status.
func summoner_ability(i: int):
	var sp = summoner_def(i)
	if sp == null:
		return null
	if sp.id == "flash" and sum_cd[i] > 0.0 and rune_hexflash:
		var hex: Dictionary = sp.active.duplicate()
		hex.name = "Hexflash"
		hex.cast_time = 2.0
		hex.range = 275.0
		return hex
	return sp.recast if sp.recast != null and sum_recast[i] else sp.active


## Cooldown after summoner haste (works like ability haste).
func summoner_cooldown(i: int, ctx := {}) -> float:
	var sp = summoner_def(i)
	if sp == null:
		return 0.0
	if ctx.is_empty():
		ctx = {"caster": self, "target": self, "rank": level}
	var cd := maxf(Effects.num(sp.active.cooldown, ctx, 300.0), 0.0)
	return cd * 100.0 / (100.0 + maxf(stats.get("summoner_haste", 0.0), -50.0))


## Summoner spells work while silenced or rooted - not while stunned (unless "while_cc", e.g.
## Cleanse), dead (unless "while_dead"), knocked up or dashing, in stasis or channeling a summoner
## spell. Instant ones (Flash...) also work while an ability charges or channels: the ability then
## goes off from wherever you end up (see teleport()).
func can_use_summoner(ab: Dictionary) -> bool:
	if has_status("no_summoners") and not dead:
		return false
	if dead:
		return bool(ab.get("while_dead", false))
	if attack_action_locked() or has_status("stasis") or forced != null:
		return false
	if casting != null and (casting.has("summoner") or Effects.num(ab.cast_time, {"caster": self}, 0.0) > 0.0):
		return false
	return not has_status("stun") or bool(ab.get("while_cc", false))


func use_summoner(i: int, aim: Vector2, tid: int, approach := false) -> bool:
	if sion != null and (sion.form != SionKit.ALIVE or not sion.action in [SionKit.IDLE, SionKit.SMASH, SionKit.STARTUP]
			or sion.q_lock > 0.0):
		return false
	var sp = summoner_def(i)
	if sp == null:
		return false
	if casting != null and int(casting.get("summoner", -1)) == i:
		_refund_channel(i)  # pressing a channeling spell again cancels it
		casting = null
		return false
	var ab = summoner_ability(i)
	if sion != null and (sion.action in [SionKit.SMASH, SionKit.STARTUP] or sion.e_lock > 0.0) \
			and (Effects.num(ab.cast_time, {"caster": self}, 0.0) > 0.0 or Content._moves_caster(ab.get("effects", []))):
		return false
	var hex: bool = sp.id == "flash" and sum_cd[i] > 0.0 and rune_hexflash
	if hex and (rune_state == null or not rune_state.ready(8306) or world.time - combat_t < 10):
		return false
	var is_recast: bool = ab != sp.active
	if not can_use_summoner(ab) or (not is_recast and sum_cd[i] > 0.0):
		return false
	# Pinned (Stasis): Flash and other spells that move you don't work (and keep their cooldown).
	if has_status("pin") and Content._moves_caster(ab.get("effects", [])):
		return false
	if approach and not dead and casting == null and _needs_approach(ab, aim, tid):
		return _queue_cast("summoner", i, aim, tid, ab)
	var ctx := _make_ctx(ab, aim, tid)
	if ctx.is_empty():
		return false
	ctx.ability = ab.name
	ctx.src_slot = "summoner"
	ctx.summoner = sp.id
	ctx.summoner_slot = i
	ctx.hexflash = hex
	ctx.rank = level
	ctx.color = sp.color
	ctx.erase("rank_mult")
	if ab.has("requires") and Effects.num(ab.requires, ctx, 1.0) == 0.0:
		world.fx("notice", {"peer": peer, "text": "%s can't be used on that" % ab.name})
		return false
	if not is_recast:
		var cd := summoner_cooldown(i, ctx)
		sum_cd[i] = cd
		sum_cd_total[i] = maxf(cd, 0.01)
	if hex:
		rune_state.proc(8306, 20.0)
	if ab.targeting == "unit":
		world.combat_reveal(self, ctx.target)
	_cancel_recall()
	cancel_attack_windup()
	if ab.targeting != "self" and casting == null and (sion == null or sion.action == SionKit.IDLE):
		face(ctx.pos)
	if ab.get("start_effects") is Array:
		Effects.run(ab.start_effects, ctx)
	var ct := Effects.num(ab.cast_time, ctx, 0.0)
	if ct > 0.0:
		casting = {"ab": ab, "ctx": ctx, "time": ct, "summoner": i}
		set_anim_lock(ANIM_CAST, ct)
		start_action(ANIM_CAST, ACT_CHANNEL, ct)
	else:
		_run_summoner(ab, ctx)
	return true


func _run_summoner(ab: Dictionary, ctx: Dictionary) -> void:
	ctx.origin = global_position
	world.fx("cast", {"p": global_position, "c": ctx.color, "v": net_id, "d": Vector2(ctx.dir).angle(), "s": "summoner"})
	if ctx.summoner == "smite" and world.treeline == null and rune_state != null and rune_state.has(8360) and int(rune_state.state.get("swaps", 0)) >= 2:
		var upgraded: Array = ab.effects.duplicate(true)
		for effect in upgraded:
			if effect.get("type") == "damage": effect.amount = 900
		Effects.run(upgraded, ctx)
	else:
		Effects.run(ab.effects, ctx)
	if ctx.summoner == "smite" and world.treeline != null:
		world.treeline.smite_used(self)
	trigger("summoner", self, ctx.pos, {"cast_slot": str(ctx.summoner)})
	if rune_state != null and not ctx.get("hexflash", false):
		rune_state.used_summoner(int(ctx.summoner_slot))


## A channeled spell (Teleport) is done. It fails if its target died meanwhile.
func _finish_channel(c: Dictionary) -> void:
	var t = c.ctx.get("target")
	if t != self and (not is_instance_valid(t) or (t is Unit and t.dead)):
		_refund_channel(int(c.summoner))
		world.fx("notice", {"peer": peer, "text": "%s was cancelled" % c.ab.name})
		return
	_run_summoner(c.ab, c.ctx)


## An interrupted or cancelled channel gives back half of its cooldown.
func _refund_channel(i: int) -> void:
	if casting != null and casting.ctx.get("hexflash", false):
		return
	if i >= 0 and i < 2:
		sum_cd[i] = minf(sum_cd[i], sum_cd_total[i] * 0.5)


func _tick_summoners(delta: float) -> void:
	rune_hexflash = rune_state != null and rune_state.ready(8306) and world.time - combat_t >= 10.0
	for i in 2:
		if sum_cd[i] > 0.0:
			sum_cd[i] = maxf(sum_cd[i] - delta, 0.0)
		var sp = summoner_def(i)
		sum_recast[i] = sp != null and sp.recast != null and not find_status(sp.recast.status).is_empty()
	if world.treeline != null:
		world.treeline.tick_smite(self)


# ---------------------------------------------------------------- trinket ---

## Stealth Ward recharge: 210 seconds at an average champion level of 1 down to 120 at 18
## (League), shortened by item haste.
func trinket_recharge() -> float:
	if world.treeline != null:
		return 90.0 * 100.0 / (100.0 + maxf(float(stats.get("item_haste", 0.0)), 0.0))
	var base := {"oracle": [90.0, 60.0], "farsight": [198.0, 99.0]}.get(trinket_kind, [210.0, 120.0]) as Array
	return lerpf(base[0], base[1], _average_level_progress()) * 100.0 / (100.0 + maxf(float(stats.get("item_haste", 0.0)), 0.0))


func trinket_def() -> Dictionary:
	if world.treeline != null:
		return Treeline.SWEEPER
	match trinket_kind:
		"oracle":
			return ORACLE
		"farsight":
			return FARSIGHT
	return TRINKET


func trinket_max() -> int:
	return TRINKET_CHARGES if trinket_kind == "ward" else 1


## Switches trinkets (in the shop, like League). The new one starts recharging (at most 60 seconds),
## except in the first 90 seconds of the game. Returns an error text, or "".
func swap_trinket(kind: String) -> String:
	if world.treeline != null:
		return "" if kind == "sweeper" else "Twisted Treeline only allows Arcane Sweeper"
	if kind == "sweeper":
		return "Arcane Sweeper is exclusive to Twisted Treeline"
	if not kind in TRINKET_KINDS or kind == trinket_kind:
		return ""
	if world.aram:
		return "No trinkets here"
	if not can_shop():
		return "Swap trinkets in the shop"
	if kind == "farsight" and level < FARSIGHT_LEVEL:
		return "Farsight Alteration unlocks at level %d" % FARSIGHT_LEVEL
	trinket_kind = kind
	oracle_until = 0.0
	if world.time < 90.0:
		trinket_charges = trinket_max()
		trinket_cd = 0.0
	else:
		trinket_charges = 0
		trinket_cd = minf(trinket_recharge(), 60.0)
		trinket_cd_total = trinket_cd
	return ""


func _average_level_progress() -> float:
	return clampf((world.average_level() - 1.0) / 17.0, 0.0, 1.0)


func _tick_trinket(delta: float) -> void:
	if world.aram:
		trinket_charges = 0  # no wards on ARAM maps, like League's Howling Abyss
		return
	if oracle_until > 0.0:
		_tick_oracle(delta)
	if trinket_charges >= trinket_max():
		trinket_cd = 0.0
		return
	if trinket_cd <= 0.0:
		trinket_cd = trinket_recharge()
		trinket_cd_total = maxf(trinket_cd, 0.01)
	trinket_cd -= delta
	if trinket_cd <= 0.0:
		trinket_charges += 1
		trinket_cd = 0.0


## Places a Stealth Ward at `aim` (up to 600 away; further away we first walk into range).
func use_trinket(aim: Vector2, approach := false) -> bool:
	if dead or trinket_charges <= 0 or not aim.is_finite() or has_status("stasis") or forced != null or attack_action_locked():
		return false
	if sion != null and (sion.action != SionKit.IDLE or sion.q_lock > 0.0):
		return false
	if world.treeline != null:
		if approach and _needs_approach(Treeline.SWEEPER, aim, 0):
			return _queue_cast("trinket", 0, aim, 0, Treeline.SWEEPER)
		var at := world.map.nearest_open(global_position + (aim - global_position).limit_length(800.0))
		trinket_charges -= 1
		_cancel_recall()
		face(at)
		world.treeline.sweep(self, at)
		return true
	if trinket_kind == "oracle":
		trinket_charges -= 1
		_cancel_recall()
		oracle_until = world.time + ORACLE_TIME
		_oracle_t = 0.0
		world.fx("oracle", {"s": net_id, "dur": ORACLE_TIME, "r": ORACLE_RADIUS, "team": team, "only_team": team})
		return true
	if trinket_kind == "farsight":
		if level < FARSIGHT_LEVEL:
			return false
		var spot := world.map.nearest_open(global_position + (aim - global_position).limit_length(float(FARSIGHT.range)))
		trinket_charges -= 1
		_cancel_recall()
		face(spot)
		place_farsight(spot)
		return true
	if approach and _needs_approach(TRINKET, aim, 0):
		return _queue_cast("trinket", 0, aim, 0, TRINKET)
	var at := world.map.nearest_open(global_position + (aim - global_position).limit_length(float(TRINKET.range)))
	trinket_charges -= 1
	_cancel_recall()
	face(at)
	place_ward(at)
	return true


## At most TRINKET_WARD_LIMIT of your Stealth Wards stand at once: a new one replaces the oldest.
## They turn invisible to enemies after a second (only true sight - Control Wards - shows them).
func place_ward(at: Vector2) -> Summon:
	var mine := []
	for u in world.units:
		if u is Summon and not u.dead and u.is_ward and u.owner_unit == self and u.display_name == TRINKET.name:
			mine.append(u)
	while mine.size() >= TRINKET_WARD_LIMIT:
		mine.pop_front().die(null)
	var ward: Summon = world.spawn("summon", {"pos": at, "team": team, "name": TRINKET.name, "ward": true, "stationary": true,
		"stats": {"max_hp": 3.0, "vision": 900.0}, "color": WARD_COLOR})
	ward.init_server(self, lerpf(90.0, 120.0, _average_level_progress()), {}, {})
	ward.gold_value = 10.0
	world.schedule(1.0, func():
		if is_instance_valid(ward) and not ward.dead:
			ward.add_status({"type": "stealth", "time": 9999.0}, ward, "ward_stealth"))
	world.fx("spawn", {"p": at, "c": WARD_COLOR, "r": 18.0, "team": team})
	return ward


## Oracle Lens: every 0.25s, enemy wards within range are revealed and see nothing; stealthed
## enemies within range are revealed to our team (they show as flashing outlines).
func _tick_oracle(delta: float) -> void:
	if dead or world.time >= oracle_until:
		oracle_until = 0.0
		return
	_oracle_t -= delta
	if _oracle_t > 0.0:
		return
	_oracle_t = 0.25
	for u in world.units:
		if u.dead or u.team == team or u.team > 1 or u.global_position.distance_to(global_position) > ORACLE_RADIUS + u.radius:
			continue
		if u.is_ward:
			u.add_status({"type": "reveal", "time": 0.4, "team": team}, self, "oracle_%d" % team)
			u.add_status({"type": "buff", "id": "Oracle Lens", "time": 0.4, "hidden": true, "add": {}, "mult": {"vision": 0.0}}, self, "oracle_blind")
		elif u.flags & F_STEALTH:
			u.add_status({"type": "reveal", "time": 0.4, "team": team}, self, "oracle_%d" % team)


## Farsight Alteration's ward: visible, one hit, sees 500, lasts until killed (at most 3 per player).
func place_farsight(at: Vector2) -> Summon:
	var mine := []
	for u in world.units:
		if u is Summon and not u.dead and u.is_ward and u.owner_unit == self and u.display_name == "Farsight Ward":
			mine.append(u)
	while mine.size() >= TRINKET_WARD_LIMIT:
		mine.pop_front().die(null)
	var ward: Summon = world.spawn("summon", {"pos": at, "team": team, "name": "Farsight Ward", "ward": true, "stationary": true,
		"stats": {"max_hp": 1.0, "vision": 500.0}, "color": FARSIGHT_COLOR})
	ward.init_server(self, 1.0e9, {}, {})
	ward.gold_value = 10.0
	world.fx("spawn", {"p": at, "c": FARSIGHT_COLOR, "r": 18.0, "team": team})
	return ward


# ---------------------------------------------------------------- autobuy ---

## Buys the player's build (or the recommended one) whenever you can shop. Items it already
## finished are not bought again (e.g. after selling them, or components used up by a recipe).
func _autobuy(delta: float) -> void:
	_shop_t -= delta
	if _shop_t > 0.0:
		return
	_shop_t = 0.5
	if Game.items.is_empty() or not can_shop():
		return
	if build.is_empty() and rec_mode == "dynamic":
		_autobuy_dynamic()
		return
	if build.is_empty() and bot_plan.is_empty():
		bot_plan = recommended_build(def)
	var todo := []
	for id in (build if not build.is_empty() else bot_plan):
		if has_item(id) or built_into(id):
			_built[id] = true
		elif not _built.has(id):
			todo.append(id)
	var done := []
	shop_toward(todo, done)
	for id in done:
		_built[id] = true


## Dynamic autobuy: the starting items at the start, then whatever ItemAdvisor suggests first
## (kept as the goal until it's finished, so half-built items aren't abandoned).
func _autobuy_dynamic() -> void:
	if count_items("") == 0 and world.time < 120.0:
		var b = BotKit.BUILDS.get(char_id)
		var start: Array = b.start if b != null else BotKit.ROLE_START.get(role_of(def), [])
		shop_toward(start.filter(func(id): return Game.items.has(id)), [])
		return
	for attempt in 3:
		if _dyn_goal == "" or has_item(_dyn_goal) or not check_buy_rules(_dyn_goal):
			var pick := ItemAdvisor.suggest(self, 1)
			_dyn_goal = pick[0].id if not pick.is_empty() else ""
		if _dyn_goal == "":
			return
		var done := []
		var skip := shop_toward([_dyn_goal], done)
		if not skip.is_empty():
			_dyn_goal = ""
			continue
		if done.is_empty():
			return   # out of gold
		_dyn_goal = ""


## True if an item you own was built from `id` (its recipe used `id` up, e.g. Sheen -> Lich Bane).
func built_into(id: String) -> bool:
	for inst in items:
		if inst != null and _recipe_has(inst.id, id):
			return true
	return false


func _recipe_has(parent: String, id: String) -> bool:
	var it = Game.items.get(parent)
	if it == null:
		return false
	for c in it.from:
		if c == id or _recipe_has(c, id):
			return true
	return false


## Finishes each legal goal directly when affordable; otherwise packs its missing components.
## Permanent rule conflicts are skipped, but gold/slot shortages retain the ordered goal.
## `done` collects plan items bought completely: they aren't picked again in this pass even if a
## later item used them up (Sheen, then Lich Bane).
func shop_toward(plan: Array, done: Array) -> Array:
	var skip := []
	if not anvil_offers.is_empty() or not can_shop():
		return skip
	for value in plan:
		var goal := str(value)
		if has_item(goal) or built_into(goal) or done.has(goal):
			continue
		if not Game.items.has(goal) or not Game.items[goal].buyable:
			_autobuy_problem(goal, "Item is unavailable.")
			skip.append(goal)
			continue
		var rules := purchase_rules_error(goal, price_for(goal).uses)
		if not rules.is_empty() and rules != "Your inventory is full":
			_autobuy_problem(goal, rules)
			skip.append(goal)
			continue
		_autobuy_issues.erase(goal)
		for attempt in ITEM_SLOTS * 2:
			if not anvil_offers.is_empty():
				return skip
			var step := _bot_step(goal)
			if step.is_empty():
				var reason := check_buy(goal)
				if reason == "Your inventory is full" or reason.begins_with("Requires level") or reason.begins_with("Magical Footwear:"):
					break
				return skip
			var err := buy(step)
			if not err.is_empty():
				world.fx("notice", {"peer": peer, "text": "Autobuy: " + err})
				return skip
			if step == goal:
				done.append(goal)
				break
	return skip


func _autobuy_problem(id: String, reason: String) -> void:
	if _autobuy_issues.get(id, "") != reason:
		_autobuy_issues[id] = reason
		var name: String = Game.items[id].name if Game.items.has(id) else id
		world.fx("notice", {"peer": peer, "text": "Autobuy skipped %s: %s" % [name, reason]})


## League's quick buy (right-click an item you can't afford yet): the parts of `id` you can buy
## right now, choosing the combination that spends the most gold and fits your free slots (owned
## components are counted as already built). Returns the item ids to buy, in buying order.
func quick_buy_plan(id: String) -> Array:
	var it = Game.items.get(id)
	if it == null or it.from.is_empty() or not check_buy_rules(id):
		return []
	var root := _missing_parts(id, [])
	var free := items.count(null)
	var best := {"cost": 0, "slots": 0, "items": []}
	for opt in _part_options(root.children, int(floorf(gold + 0.001))):
		if opt.slots <= free and (opt.cost > best.cost or (opt.cost == best.cost and opt.slots < best.slots)):
			best = opt
	# Parts that use up owned components first: they free the slots the others need.
	var order: Array = best.items.duplicate()
	order.sort_custom(func(a, b): return int(a.slots) < int(b.slots))
	return order.map(func(o): return str(o.id))


## Buys quick_buy_plan(id). Returns what was bought.
func quick_buy(id: String) -> Array:
	var bought := []
	for part in quick_buy_plan(id):
		var error := buy(part)
		if not error.is_empty():
			world.fx("notice", {"peer": peer, "text": error})
			break
		bought.append(part)
	return bought


## The recipe tree of `id` without the parts you own: {id, price, slots, children}. `price` is what
## buying it costs now (owned parts subtracted), `slots` the inventory slots it adds (1 minus the
## owned parts it uses up). `used` collects owned slots already counted.
func _missing_parts(id: String, used: Array) -> Dictionary:
	var it: Dictionary = Game.items[id]
	var node := {"id": id, "children": [], "owned_value": 0, "owned_count": 0}
	for c in it.from:
		var slot := -1
		for s in ITEM_SLOTS:
			if items[s] != null and items[s].id == c and not used.has(s):
				slot = s
				break
		if slot >= 0:
			used.append(slot)
			node.owned_value += int(Game.items[c].cost)
			node.owned_count += 1
		elif Game.items.has(c):
			var child := _missing_parts(c, used)
			node.children.append(child)
			node.owned_value += int(child.owned_value)
			node.owned_count += int(child.owned_count)
	node.price = maxi(int(it.cost) - int(node.owned_value), 0)
	node.slots = 1 - int(node.owned_count)
	return node


## Every affordable way to buy parts of `nodes`: [{cost, slots, items: [{id, slots}]}], buying
## nothing included. A part is bought whole or by its own parts, never both.
func _part_options(nodes: Array, budget: int) -> Array:
	var combos := [{"cost": 0, "slots": 0, "items": []}]
	for n in nodes:
		var mine := _part_options(n.children, budget)
		if int(n.price) <= budget and bool(Game.items[n.id].buyable) and check_buy_rules(n.id):
			mine.append({"cost": n.price, "slots": n.slots, "items": [{"id": n.id, "slots": n.slots}]})
		var next := {}
		for a in combos:
			for b in mine:
				var cost: int = int(a.cost) + int(b.cost)
				if cost > budget:
					continue
				var slots: int = int(a.slots) + int(b.slots)
				var key := "%d/%d" % [cost, slots]
				if not next.has(key):
					next[key] = {"cost": cost, "slots": slots, "items": a.items + b.items}
		combos = next.values()
	return combos


## check_buy() without the gold check: whether you could own `id` (level, unique groups...).
func check_buy_rules(id: String) -> bool:
	if not Game.items.has(id) or not Game.items[id].buyable or level < int(Game.items[id].min_level):
		return false
	var err := purchase_rules_error(id, price_for(id).uses)
	return err.is_empty() or err == "Your inventory is full"


## "mage", "marksman" or "bruiser" - for bot builds, the recommended build, default summoners and
## rune pages (and which way adaptive force goes). Mana alone doesn't make a mage: champions whose
## spells scale more with AD than AP (Gizmo, Zeri) count by their attack (marksman or bruiser).
static func role_of(d: Dictionary) -> String:
	var rr = d.get("rules")
	if rr is Dictionary and str(rr.get("role", "")) in ["mage", "marksman", "bruiser"]:
		return str(rr.role)   # "rules": {"role": "bruiser"} overrides the guess (G. uses mana but builds like a bruiser)
	if d.get("id") == "sion":
		return "bruiser"
	var st = d.get("stats", {})
	if st is Dictionary and (float(st.get("ability_power", 0.0)) >= 25.0 or (float(st.get("max_mana", 0.0)) > 0.0 and _ap_scaling(d))):
		return "mage"
	var atk = d.get("attack", {})
	if atk is Dictionary and bool(atk.get("ranged", false)):
		return "marksman"
	return "bruiser"


## True if a character's ability effects use the "ap" variable more often than AD ones.
static func _ap_scaling(d: Dictionary) -> bool:
	var ap := 0
	var ad := 0
	var abilities = d.get("abilities", {})
	if abilities is Dictionary:
		for slot in abilities:
			var ab = abilities[slot]
			if not (ab is Dictionary):
				continue
			var text := JSON.stringify(ab.get("effects", []))
			ap += _count_word(text, "ap")
			ad += _count_word(text, "ad") + _count_word(text, "bonus_ad")
	return ap > ad


static func _count_word(text: String, word: String) -> int:
	var re := RegEx.create_from_string("(?<![A-Za-z0-9_'])%s(?![A-Za-z0-9_'])" % word)
	return re.search_all(text).size()


## A character's curated builds ("rules": {"builds": {"AD": [item ids], "AP": [...]}}), in JSON order.
static func curated_builds(d: Dictionary) -> Dictionary:
	return ChampionPresets.builds(d)


## The character's curated build (`pick`: which of its "builds", in JSON order), else its preset build
## (BotKit.preset_build), else a simple build for its role: boots, a mythic, tier-2 boots, then legendaries.
## Bots `shuffle` the role build for variety; otherwise it's always the same (the shop's recommended build).
static func recommended_build(d: Dictionary, shuffle := false, pick := 0) -> Array:
	var curated := curated_builds(d)
	if Game.items.has(TreelineItems.WOOGLET):
		var names := curated.keys()
		var selected: Array = curated[names[clampi(pick, 0, names.size() - 1)]] if not names.is_empty() else []
		return TreelineItems.plan(d, selected)
	if not curated.is_empty():
		var names := curated.keys()
		if shuffle:
			pick = randi() % mini(3, names.size())
		var list = curated[names[clampi(pick, 0, names.size() - 1)]]
		var out := []
		if list is Array:
			for id in list:
				if Game.items.has(str(id)) and not out.has(str(id)):
					out.append(str(id))
		if not out.is_empty():
			return out
	var preset := BotKit.preset_build(d)
	if not shuffle and not preset.is_empty():
		return preset
	var role := role_of(d)
	var want: String = {"mage": "SpellDamage", "marksman": "CriticalStrike", "bruiser": "Health"}[role]
	var also: String = {"mage": "SpellDamage", "marksman": "AttackSpeed", "bruiser": "Damage"}[role]
	var mythics := []
	var legend := []
	for id in Game.items:
		var it = Game.items[id]
		if not it.buyable or not it.tags.has(want):
			continue
		if it.rarity == "mythic":
			mythics.append(id)
		elif it.rarity == "legendary" and (it.tags.has(also) or role == "mage"):
			legend.append(id)
	for list in [mythics, legend]:
		if shuffle:
			list.shuffle()
		else:
			list.sort_custom(func(a, b): return Game.items[a].cost > Game.items[b].cost or (Game.items[a].cost == Game.items[b].cost and a < b))
	var plan := []
	var boots: String = {"mage": "sorcerers_shoes", "marksman": "berserkers_greaves", "bruiser": "plated_steelcaps"}[role]
	if Game.items.has("boots"):
		plan.append("boots")
	if not mythics.is_empty():
		plan.append(mythics[0])
	if Game.items.has(boots):
		plan.append(boots)
	var groups := {}
	for id in legend:
		var gs: Array = Game.items[id].groups
		var clash := false
		for g in gs:
			if groups.has(g):
				clash = true
		if clash:
			continue
		for g in gs:
			groups[g] = true
		plan.append(id)
		if plan.size() >= 7:
			break
	return plan


# ------------------------------------------------------------------- gold ---

func add_gold(amount: float, at = null, source := "other") -> void:
	if amount == 0.0 or puppet:
		return
	if amount > 0.0:
		amount *= 1.0 + gold_gain
		world.economy.gold_earned(self, amount, source)
	gold = gold + amount if gold < 0.0 and amount >= 0.0 else maxf(gold + amount, 0.0)
	if amount >= 1.0 and at is Vector2:
		world.fx("gold", {"peer": peer, "p": at, "a": amount})


func cheat(what: String) -> void:
	match what:
		"level":
			if level < max_level():
				xp = 0.0
				_level_up()
		"gold":
			gold += 1000.0
		"cd":
			change_cooldown("all", 0.0, true)
			change_item_cooldown("all", 0.0, true)
			sum_cd = [0.0, 0.0]
			mana = stats.max_mana
		"ranks":
			max_ranks()


# ------------------------------------------------------------------ think ---

func _shop_snapshot() -> Dictionary:
	return {"items": items.duplicate(true), "gold": gold}


func _push_undo(snap: Dictionary) -> void:
	shop_undo.append(snap)
	if shop_undo.size() > 30:
		shop_undo.pop_front()


func _think(delta: float) -> void:
	# Leaving the shop (or dying, or getting into a fight away from base) ends the chance to undo.
	if not shop_undo.is_empty() and not can_shop():
		shop_undo.clear()
	if sion != null and sion.form == SionKit.ZOMBIE:
		sion.decay(delta)
		if dead:
			return
		var surge := find_status(SionKit.SURGE)
		if not surge.is_empty():
			surge.add.move_speed_bonus = SionKit.surge_bonus(float(surge.time))
			stats_dirty = true
	else:
		_tick_homeguard()
	if rune_state != null:
		rune_state.tick(delta)
	for s in SLOTS:
		if cooldowns[s] > 0.0:
			cooldowns[s] = maxf(cooldowns[s] - delta, 0.0)
	if not banks.is_empty():
		_tick_banks(delta)
	if hooks.has("tick"):
		hooks.tick.call(self, delta)
	_tick_summoners(delta)
	_tick_trinket(delta)
	if autobuy and not is_bot:
		_autobuy(delta)
	if not recasts.is_empty():
		_update_recasts()
	_tick_items(delta)
	if _energy_pos != Vector2.INF:
		var distance := global_position.distance_to(_energy_pos)
		energy = minf(energy + distance / 24.0, 100.0)
		if char_id == "zeri":
			zeri_charge = minf(zeri_charge + distance / 40.0, 100.0)
	_energy_pos = global_position
	if _dynamic_stats:
		_dyn_t -= delta
		if _dyn_t <= 0.0:
			_dyn_t = 0.25
			stats_dirty = true
	for r in trig_by_event.get("interval", []):
		interval_timers[r.key] = float(interval_timers.get(r.key, 0.0)) + delta
		if interval_timers[r.key] >= maxf(float(r.tr.get("interval", 5.0)), 0.1):
			interval_timers[r.key] = 0.0
			trigger("interval", self, null, {}, r.key)
	if _dash_buffered != null and not _in_own_dash():
		var bc: Dictionary = _dash_buffered
		_dash_buffered = null
		if world.time <= float(bc.until) and not cast(str(bc.slot), bc.aim, int(bc.tid), bool(bc.approach), bc.aim2) \
				and world.time + delta <= float(bc.until):
			_dash_buffered = bc
	if casting != null:
		casting.time -= delta
		if not casting.has("summoner") and not casting.has("quiet"):
			windup_left = casting.time
		if casting.time <= 0.0:
			var c = casting
			casting = null
			if c.has("summoner"):
				_finish_channel(c)
			else:
				clear_windup()
				set_anim_lock(ANIM_CAST, 0.16)
				_execute(c.ab, c.ctx)
	if charging != null:
		_tick_charge(delta)
	aim_facing = (charging != null or track_aim) and aim_point.is_finite()
	if track_aim and charging == null and aim_point.is_finite() and casting == null and not attack_starting:
		face(aim_point)
	if _buffered != null:
		var bc: Dictionary = _buffered
		_buffered = null
		if world.time <= float(bc.until) + 0.00001:
			_retrying = true
			var queued = pending_cast
			if not cast(str(bc.slot), bc.aim, int(bc.tid), bool(bc.approach), bc.aim2):
				_buffered = bc
			else:
				if is_same(pending_cast, queued):
					pending_cast = null
				if bc.has("release") and charging != null and str(charging.slot) == str(bc.slot):
					release_charge(bc.release)
			_retrying = false
	if recall_timer > 0.0:
		recall_timer -= delta
		if recall_timer <= 0.0:
			var from := global_position
			teleport(world.map.spawn_point(team))
			world.fx("blink", {"from": from, "to": global_position, "color": Color(0.5, 0.7, 1.0), "noline": true})
			# Summons with "follow_recall" (Ava's Jürgen and scarabs) go back to the fountain too.
			for u in world.units:
				if u is Summon and not u.dead and u.owner_unit == self and u.follow_recall:
					u.teleport(global_position + Vector2.from_angle(randf() * TAU) * 60.0)
					u.on_owner_recalled()
	if sion != null:
		sion.tick_action(delta)
	if is_bot and sion != null and sion.form == SionKit.ZOMBIE:
		var t := world.nearest_enemy(global_position, team, 1300.0, false, true)
		if t != null:
			attack_target = t
			if global_position.distance_to(t.global_position) > attack_reach(t):
				sion.death_surge()
	elif is_bot and (sion == null or (sion.action == SionKit.IDLE and sion.q_lock <= 0.0)):
		_bot().tick(delta)
	if pending_cast != null:
		_tick_pending_cast(delta)
	if attack_target != null and is_instance_valid(attack_target) and not attackable(attack_target):
		cancel_attack_windup()
		attack_target = null  # e.g. an inhibitor respawned and the Nexus turrets are protected again
	if amove != null:
		if attack_target == null:
			attack_target = amove_pick(amove, 120.0)
		if attack_target == null:
			move_goal = amove
			if global_position.distance_to(amove) < 12.0:
				amove = null
	if attack_once and world.time > _once_until and not attack_starting:
		attack_once = false  # a tapped attack that never got in reach
		attack_target = null


func _tick_items(delta: float) -> void:
	PrismaticItems.tick(self)
	if world.treeline != null:
		TreelineItems.tick(self, delta)
	for k in trigger_cds:
		trigger_cds[k] -= delta
	var home := -1.0
	for inst in items:
		if inst == null:
			continue
		if inst.cd > 0.0:
			inst.cd = maxf(inst.cd - delta, 0.0)
		var it = Game.items.get(inst.id)
		if it != null and it.refill and int(inst.n) < it.charges:
			if home < 0.0:
				home = global_position.distance_to(world.map.spawn_point(team))
			if home <= world.map.fountain_radius * 1.25:
				inst.n = it.charges


func _act(delta: float) -> void:
	if not find_status("puppeteer_berserk").is_empty():
		super._act(delta)
		return
	# A character kit can drive the movement itself: its "move" hook sets velocity and returns true
	# (Darkrai's W: a glide with momentum toward the cursor). Move orders are then ignored.
	if hooks.has("move") and bool(hooks.move.call(self, delta)):
		return
	if sion != null and (sion.action != SionKit.IDLE or sion.q_lock > 0.0 or sion.e_lock > 0.0):
		velocity = Vector2.ZERO
		if sion.action == SionKit.CHARGE:
			sion.rush(delta)
		elif sion.action == SionKit.LEAP:
			sion.leap_tick(delta)
		return
	if (casting != null and not _zeri_nova_casting()) or recall_timer > 0.0 or has_status("stasis"):
		velocity = Vector2.ZERO
		return
	if move_dir != Vector2.ZERO and not attack_starting and not attack_action_locked() and taunted_by() == null \
			and (attack_target == null or (_kiting() and not _swing_ready())):
		velocity = Vector2.ZERO
		if can_move():
			velocity = move_dir * stats.move_speed
			if not aim_facing:
				face(global_position + move_dir * 10.0)
		return
	super._act(delta)


## Action controls: while the attack button is held (or was just tapped), walking with the keys
## attacks whenever an attack is ready and the target is in reach, and keeps walking otherwise.
func _kiting() -> bool:
	return (hold_attack or attack_once) and not is_bot


func _swing_ready() -> bool:
	var t = attack_target
	return valid_target(t) and attackable(t) and not t.is_protected() and attack_cd <= 0.0 and can_attack() \
		and global_position.distance_to(t.global_position) <= attack_reach(t)


## WASD steering: an attack command interrupts it for one attack, then you keep walking. With the
## Action controls the attack button decides: held = keep attacking, tapped = one attack.
func perform_attack(t: Unit, elapsed_windup: float) -> void:
	if char_id == "zeri":
		world.combat_reveal(self, t, true)
		ZeriKit.zap(self, t)
	else:
		super.perform_attack(t, elapsed_windup)
	_hold_swings += 1
	if attack_once or (move_dir != Vector2.ZERO and not hold_attack):
		attack_once = false
		attack_target = null
		amove = null


func _zeri_nova_casting() -> bool:
	return char_id == "zeri" and casting != null and not casting.has("summoner") and casting.ab.slot == "r"


func can_attack() -> bool:
	return (sion == null or (sion.action == SionKit.IDLE and sion.q_lock <= 0.0 and sion.e_lock <= 0.0
		and not sion.combat_attack_lock())) \
		and not _zeri_nova_casting() and charging == null and super.can_attack()


func crowd_control_immune() -> bool:
	return sion != null and sion.action in [SionKit.CHARGE, SionKit.LEAP]


func land_attack(t, dmg: float, crit := false, a = null, pierce := false, shot_dir := Vector2.ZERO) -> void:
	var bonus := 0.0
	if sion != null and sion.form == SionKit.ZOMBIE and is_instance_valid(t) and not t.is_ward \
			and not (t is Tower and not t.is_inhibitor and not t.is_nexus):
		bonus = t.stats.max_hp * 0.10
		bonus = bonus if t.is_champion else minf(bonus, 75.0)
	if sion != null:
		sion.lifesteal_heal = true
	super.land_attack(t, dmg, crit, a, pierce, shot_dir)
	if sion != null:
		sion.lifesteal_heal = false
	if bonus > 0.0 and is_instance_valid(t) and not t.dead:
		t.take_damage(bonus, self, "physical", {"proc": true, "vfx": "none", "col": SionKit.IMPACT_COLOR})


func heal(amount: float, _source = null, show := true, convert := true) -> float:
	if sion != null and sion.form == SionKit.ZOMBIE and not sion.lifesteal_heal:
		var boost := float(stats.get("heal_received", 0.0))
		if world.treeline != null and has_item("spirit_visage"):
			boost += 0.3
		amount *= maxf(boost, 0.0) / maxf(1.0 + boost, 0.01)
	return super.heal(amount, _source, show, convert)


func attack_reach(t) -> float:
	if char_id == "zeri":
		return float(base_stats.attack_range) + radius + t.radius
	return super.attack_reach(t)


## Rift uses the pre-13.10 rule: base AD + max(bonus AD, 60% AP), without crits.
func attack_damage_against(t) -> float:
	var dmg := super.attack_damage_against(t)
	if t is Unit and t.is_structure:
		if world.map.data.get("historical_economy", false):
			dmg = float(base_stats.attack_damage) + maxf(dmg - float(base_stats.attack_damage), 0.6 * float(stats.ability_power))
		else:
			dmg += 0.6 * float(stats.ability_power)
	return dmg


## Conservative, side-effect-free preview: no random crits or item/rune trigger execution.
func minion_attack_damage(t: Minion) -> float:
	if t.dead or t.flags & (F_INVULN | F_STASIS) or t.has_status("invulnerable") or t.has_status("stasis"):
		return 0.0
	var a: Dictionary = attack_def
	var ctx := attack_ctx(t, a)
	var amount := attack_damage_against(t)
	if a.has("damage"):
		amount = maxf(Effects.num(a.damage, ctx, amount), 0.0)
	amount *= float(a.get("damage_mult", 1.0))
	if bool(a.get("aoe", false)):
		amount *= t.area_damage_taken
	if stats.crit_chance >= 1.0:
		amount *= stats.crit_damage
	var dtype := attack_damage_type(t, a)
	amount = _preview_minion_damage(t, amount, dtype)
	var bonus := 0.0
	if sion != null and sion.form == SionKit.ZOMBIE:
		bonus = _preview_minion_damage(t, minf(t.stats.max_hp * 0.1, 75.0), "physical")
	for status in t.statuses:
		if status.type != "shield":
			continue
		var protection := float(status.amount)
		var shield_type := str(status.get("dtype", "all"))
		if shield_type in ["all", dtype]:
			var absorbed := minf(protection, amount)
			amount -= absorbed
			protection -= absorbed
		if shield_type in ["all", "physical"]:
			bonus = maxf(bonus - protection, 0.0)
	return amount + bonus


func _preview_minion_damage(t: Minion, amount: float, dtype: String) -> float:
	var guard := t.find_status("guard")
	if dtype != "true" and not guard.is_empty():
		amount = maxf(amount - float(guard.get("flat", 0.0)), 0.0)
	amount *= float(stats.get("damage_mult", 1.0)) * float(t.stats.get("damage_taken_mult", 1.0))
	if not t.find_status("press_the_attack").is_empty():
		amount *= 1.12
	var mitigation := 1.0
	if dtype == "physical":
		mitigation = t._mitigation(t.stats.armor, self, true)
	elif dtype == "magic":
		mitigation = t._mitigation(t.stats.magic_resist, self, false)
	amount *= mitigation
	if dtype != "true" and not guard.is_empty():
		amount *= float(guard.get("cut", 1.0))
	return maxf(amount, 0.0)


func attack_damage_type(t, ad: Dictionary) -> String:
	if t is Unit and t.is_structure and not ad.has("damage") and not ad.has("damage_type"):
		return "magic" if 0.6 * float(stats.ability_power) > float(stats.attack_damage) - float(base_stats.attack_damage) else "physical"
	return super.attack_damage_type(t, ad)


func attack_windup_ratio() -> float:
	return 0.15625 if char_id == "zeri" else super.attack_windup_ratio()


func _finish_attack_speed(st: Dictionary) -> void:
	if world.treeline != null:
		world.treeline.final_stats(self, st)
	if sion != null and sion.form == SionKit.ZOMBIE:
		st.attack_speed = 1.75
		return
	if char_id == "zeri":
		ZeriKit.finish_attack_speed(st)
	else:
		super._finish_attack_speed(st)


## An attack that will set off an "every N attacks" passive gets its own swing animation.
func _attack_variant() -> int:
	for r in trig_by_event.get("attack", []):
		var tr: Dictionary = r.tr
		if not tr.has("every") or trigger_cds.get(r.key, 0.0) > 0.0:
			continue
		var n := maxi(int(Effects.num(tr.every, {"caster": self, "rank": level}, 1.0)), 1)
		if n > 1 and (int(trigger_counts.get(r.key, 0)) + 1) % n == 0:
			_last_swing = world.time
			return ACT_FINISHER
	return super._attack_variant()


## Attack-move target: a visible enemy within attack range (+ `pad`), the one closest to `p` (or
## to you with amove_mode "champion"). Wards are skipped; towers count.
func amove_pick(p: Vector2, pad: float) -> Unit:
	var best: Unit = null
	var bd := INF
	var from := global_position if amove_mode == "champion" else p
	for u in world.units:
		if u.team == team or u.dead or u.is_ward or u is JunglePlant or not u.targetable() or not u.visible_to(team) or not attackable(u):
			continue
		if global_position.distance_to(u.global_position) > attack_reach(u) + pad:
			continue
		var d: float = from.distance_to(u.global_position) - u.radius
		if d < bd:
			bd = d
			best = u
	return best


func start_recall() -> void:
	if sion != null and (sion.form != SionKit.ALIVE or sion.action != SionKit.IDLE):
		return
	if world.aram or dead or recall_timer > 0.0 or casting != null or charging != null or attack_action_locked():
		return
	cancel_attack_windup()
	# A short startup (RECALL_STARTUP) before the channel itself: the ring forms, then the usual countdown.
	recall_timer = (4.0 if not find_status("hand_of_baron").is_empty() else 8.0) + RECALL_STARTUP
	move_goal = null
	attack_target = null
	amove = null
	path = PackedVector2Array()


func _cancel_recall() -> void:
	recall_timer = 0.0
	flags &= ~F_RECALL


## A blink while an ability charges or channels (Flash mid-cast) carries the cast along: it goes
## off from where you land, aimed the same way, and ground-targeted spells move with you.
func teleport(p: Vector2) -> void:
	var moved := p - global_position
	super.teleport(p)
	if casting == null or casting.has("summoner") or moved.is_zero_approx():
		return
	var ctx: Dictionary = casting.ctx
	var t = ctx.get("target")
	if casting.ab.targeting in UNIT_TARGETING and is_instance_valid(t) and t != self:
		ctx.dir = global_position.direction_to(t.global_position)
		windup_dir = ctx.dir
		windup_marker = t.global_position - global_position
	else:
		ctx.pos = Vector2(ctx.get("pos", global_position)) + moved
	ctx.origin = global_position


func _interrupted() -> void:
	super._interrupted()
	if sion != null:
		sion.interrupt_smash()
	recall_timer = 0.0
	if charging != null:
		var spec: Dictionary = charging.ab.charge
		cancel_charge(Effects.num(spec.get("interrupt_cooldown"), charging.ctx, 0.0) if spec.has("interrupt_cooldown") else -1.0)
	if casting != null:
		if casting.has("summoner"):
			_refund_channel(int(casting.summoner))
		elif bool(casting.ab.get("uninterruptible", false)):
			return   # only death cancels it
		elif casting.ab.has("interrupt_cooldown"):
			# The mana stays spent; the ability goes on this (short) cooldown instead of its full one.
			var slot: String = casting.ab.slot
			cooldowns[slot] = maxf(Effects.num(casting.ab.interrupt_cooldown, casting.ctx, 3.0), 0.0)
			cd_total[slot] = maxf(cooldowns[slot], 0.01)
		casting = null
		clear_windup()


func max_level() -> int:
	return 18 if world != null and world.treeline != null else MAX_LEVEL


func gain_xp(amount: float) -> void:
	if level >= max_level():
		return
	xp += amount
	while level < max_level() and xp >= xp_to_next():
		xp -= xp_to_next()
		_level_up()


func xp_to_next() -> float:
	if world.treeline != null and level <= Treeline.XP.size():
		return Treeline.XP[level - 1]
	return 280.0 + 100.0 * (level - 1)


func _level_up() -> void:
	level += 1
	if level <= SKILL_POINT_LEVELS:
		skill_points += 1
	var growth := 0.65 + 0.035 * level
	if char_id not in ["zeri", "sion"] or level <= 18:
		for k in def.per_level:
			base_stats[k] = float(base_stats.get(k, 0.0)) + def.per_level[k] * growth
	recompute_stats()
	world.fx("levelup", {"p": global_position, "l": level, "v": net_id})
	trigger("level_up", self)


func die(killer = null) -> void:
	if sion != null and sion.form == SionKit.ZOMBIE and not dead:
		# The original death already awarded kill credit and started the respawn timer.
		dead = true
		flags = F_DEAD
		anim = ANIM_DEAD
		hp = 0.0
		shield = 0.0
		velocity = Vector2.ZERO
		forced = null
		attack_target = null
		move_goal = null
		amove = null
		path = PackedVector2Array()
		cancel_attack_windup(true)
		statuses = statuses.filter(func(s): return s.get("persist", false))
		damagers.clear()
		last_champion_hit = null
		sion.form = SionKit.ALIVE
		sion.crumbled = true
		sion.fx("z_crumble")
		death_fx(killer)
		return
	if sion != null and not dead:
		var furnace := sion.shield() if recasts.has("w") else {}
		if not furnace.is_empty() and furnace.amount > 0.0:
			var wab: Dictionary = def.abilities.w.recast
			sion.detonate(wab, _make_ctx(wab, global_position, 0))
		if sion.action in [SionKit.CHARGE, SionKit.LEAP]:
			sion.end_rush("death")
	super.die(killer)


func _update_statuses(delta: float) -> void:
	var furnace := sion.shield() if sion != null and recasts.has("w") else {}
	var expiring: bool = not furnace.is_empty() and furnace.amount > 0.0 and furnace.time <= delta
	super._update_statuses(delta)
	var homeguard := find_status("homeguard")
	if not homeguard.is_empty():
		homeguard.add.move_speed_bonus = HOMEGUARD_SPEED * float(homeguard.time) / HOMEGUARD_DURATION
		stats_dirty = true
	if expiring and not dead and furnace.amount > 0.0 and recasts.has("w"):
		var ab: Dictionary = def.abilities.w.recast
		sion.detonate(ab, _make_ctx(ab, global_position, 0))
		_close_recast("w")
	elif not furnace.is_empty() and furnace.amount <= 0.0 and recasts.has("w"):
		_close_recast("w")
		sion.fx("w_break")


func _tick_homeguard() -> void:
	var starts_at := float(world.map.data.get("homeguard_start", INF))
	if world.time < starts_at:
		return
	var inside := global_position.distance_to(world.map.spawn_point(team)) <= world.map.fountain_radius
	if _was_in_home_fountain and not inside and world.time - maxf(last_champion_hit_time, last_champion_damage_at) >= HOMEGUARD_DURATION:
		add_status({"type": "buff", "id": "homeguard", "time": HOMEGUARD_DURATION,
			"add": {"move_speed_bonus": HOMEGUARD_SPEED}, "mult": {}}, self, "homeguard")
	_was_in_home_fountain = inside


func _on_death() -> void:
	_was_in_home_fountain = false
	deaths += 1
	casting = null
	cancel_charge()
	_buffered = null
	pending_cast = null
	recall_timer = 0.0
	amove = null
	attack_once = false
	energy = 0.0
	zeri_charge = 0.0
	for slot in recasts.keys():
		_close_recast(slot)
	respawn_timer = world.respawn_time(level)
	trigger("death", self)
	if sion != null and not has_meta("no_revive"):
		sion.begin_death()


func _dead_process(delta: float) -> void:
	for s in SLOTS:
		cooldowns[s] = maxf(cooldowns[s] - delta, 0.0)
	if not banks.is_empty():
		_tick_banks(delta)
	_tick_summoners(delta)
	_tick_trinket(delta)
	if autobuy and not is_bot:
		_autobuy(delta)
	_tick_items(delta)
	respawn_timer -= delta
	if sion != null and sion.form == SionKit.RISING:
		sion.rise_left -= delta
		if sion.rise_left <= 0.0:
			sion.rise()
		return
	if is_bot:
		_bot().dead_tick(delta)
	if respawn_timer <= 0.0:
		respawn()


func respawn() -> void:
	dead = false
	if sion != null:
		sion.form = SionKit.ALIVE
		sion.surge_used = false
		recovery_lock = 0.0
	aram_shop_locked = false
	statuses = statuses.filter(func(s): return s.get("persist", false))
	teleport(world.map.spawn_point(team) + Vector2(randf_range(-40, 40), randf_range(-40, 40)))
	if char_id == "zeri":
		zeri_charge = 100.0
	recompute_stats()
	hp = stats.max_hp
	mana = stats.max_mana
	flags = 0
	world.fx("spawn", {"p": global_position, "c": team_color(), "r": radius * 2.0})
	if world.jungle != null:
		world.jungle.sync_team_buffs(self)
	trigger("spawn", self)


# ---------------------------------------------------------------- network ---

const HUD_STATS := ["attack_speed", "armor", "magic_resist", "ability_haste", "crit_chance", "lethality", "armor_pen",
	"magic_pen", "magic_pen_percent", "lifesteal", "omnivamp", "tenacity", "heal_power", "hp_regen", "mana_regen", "crit_damage"]


func net_state() -> PackedFloat32Array:
	var s := super.net_state()
	var f := flags
	if recall_timer > 0.0:
		f |= F_RECALL
	if casting != null or (sion != null and sion.action in [SionKit.SMASH, SionKit.STARTUP]):
		f |= F_CAST
	if energy >= 100.0 and trig_by_event.has("energized"):
		f |= F_ENERGIZED
	s[5] = f
	var tid := 0
	if is_instance_valid(attack_target):
		tid = attack_target.net_id
	s.append_array([level, xp / xp_to_next(), respawn_timer, recall_timer, kills, deaths, tid,
		cooldowns.q, cooldowns.w, cooldowns.e, cooldowns.r, cd_total.q, cd_total.w, cd_total.e, cd_total.r,
		stats.attack_range, stats.move_speed, stats.attack_damage, stats.ability_power,
		mana, stats.max_mana, gold, skill_points, ranks.q, ranks.w, ranks.e, ranks.r, assists, energy])
	for i in ITEM_SLOTS:
		if items[i] == null:
			s.append_array([0, 0, 0, 1])
		else:
			var v := item_view(i)
			s.append_array([Game.item_index.get(items[i].id, 0), v[0], v[1], v[2]])
	for k in HUD_STATS:
		var v: float = stats.get(k, 0.0)
		if k == "hp_regen":
			v *= 1.0 + stats.hp_regen_percent
		elif k == "mana_regen":
			v *= 1.0 + stats.mana_regen_percent
		s.append(v)
	for k in SLOTS:
		s.append_array([recast_left[k], recast_charges[k]])
	s.append_array([sum_cd[0], sum_cd[1], sum_cd_total[0], sum_cd_total[1], 1.0 if sum_recast[0] else 0.0, 1.0 if sum_recast[1] else 0.0])
	s.append_array(jungle_buff_times())
	if char_id == "zeri":
		s.append(zeri_charge)
	if sion != null:
		s.append_array([sion.form, sion.action, float(sion.surge_used), sion.bonus_health, sion.rise_left, sion.elapsed,
			float(sion.crumbled)])
	var spell_codes := Game.summoners.keys()
	spell_codes.sort()
	for i in 2:
		s.append(spell_codes.find(summoners[i]) if i < summoners.size() else -1)
	s.append(float(rune_state.state.get("biscuits", 0)) if rune_state != null else 0.0)
	s.append(1.0 if rune_hexflash else 0.0)
	var keystone_view: Array = rune_state.keystone_view() if rune_state != null else [0, 0.0, 1.0, 0]
	s.append(keystone_view[0])
	s.append(1.0 if rune_state != null and rune_state.state.get("shoes", false) else 0.0)
	var goal := nav_goal()
	s.append_array([keystone_view[1], keystone_view[2], keystone_view[3], cs,
		goal.x if goal.is_finite() else -1.0, goal.y if goal.is_finite() else -1.0,
		trinket_charges + 10 * TRINKET_KINDS.find(trinket_kind), trinket_cd, trinket_cd_total])
	if world.aram:
		s.append(1.0 if aram_shop_locked else 0.0)
	s.append(empower_points)
	for k in SLOTS:
		s.append(1.0 if empowered[k] else 0.0)
	s.append(passive_display)
	s.append(shutdown_gold)
	s.append_array(_ext_state())
	return s


## Names of a "select" slot's variants in a fixed order (how their cooldowns are sent to clients).
func _bank_names(slot: String) -> Array:
	var names: Array = def.abilities[slot].variants.keys()
	names.sort()
	return names


## Replicated state of recast chains, charges, aim tracking and "select" abilities (appended last).
func _ext_state() -> PackedFloat32Array:
	var s := PackedFloat32Array()
	for k in SLOTS:
		s.append(recast_stage[k])
	s.append_array([SLOTS.find(charge_slot) + 1, charge_amount, 1.0 if track_aim else 0.0])
	for slot in SLOTS:
		if not banks.has(slot):
			continue
		var names := _bank_names(slot)
		s.append_array([names.find(selected[slot]), lockout[slot], lockout_total[slot]])
		for v in names:
			s.append_array([banks[slot][v], bank_total[slot][v]])
	if world.treeline != null:
		s.append(float(treeline_item_state.get("smite_charges", 1)))
	return s


func _apply_ext_state(s: PackedFloat32Array, o: int) -> void:
	if o + 7 > s.size():
		return
	for i in 4:
		recast_stage[SLOTS[i]] = int(s[o + i])
	var ci := int(s[o + 4])
	charge_slot = SLOTS[ci - 1] if ci >= 1 and ci <= 4 else ""
	charge_amount = s[o + 5]
	track_aim = s[o + 6] > 0.5
	o += 7
	for slot in SLOTS:
		if not banks.has(slot):
			continue
		var names := _bank_names(slot)
		if o + 3 + names.size() * 2 > s.size():
			return
		var si := int(s[o])
		if si >= 0 and si < names.size():
			selected[slot] = names[si]
		lockout[slot] = s[o + 1]
		lockout_total[slot] = s[o + 2]
		o += 3
		for v in names:
			banks[slot][v] = s[o]
			bank_total[slot][v] = s[o + 1]
			o += 2
	if world.treeline != null and o < s.size():
		treeline_item_state.smite_charges = int(s[o])


## Seconds left on Crest of Insight, Crest of Cinders, Hand of Baron and Aspect of the Elder.
func jungle_buff_times() -> PackedFloat32Array:
	if puppet:
		return jungle_times
	var out := PackedFloat32Array()
	for id in JUNGLE_BUFFS:
		out.append(maxf(float(find_status(id).get("time", 0.0)), 0.0))
	return out


## Compact, owner-only HUD view. Absolute deadlines can be sent only when the list changes.
func hotbar_buffs() -> Array:
	if puppet:
		return remote_hotbar_buffs
	var out := []
	for s in statuses:
		if bool(s.get("hidden", false)) or bool(s.get("persist", false)) or float(s.time) <= 0.0:
			continue
		var type: String = s.type
		if type not in ["buff", "shield", "hot", "stealth", "haste", "unstoppable", "spellshield", "invulnerable", "guard"]:
			continue
		var id: String = s.get("id", "")
		if id in JUNGLE_BUFFS or id.begins_with("drake_") or id == "dragon_soul":
			continue
		var label: String = s.get("item", "")
		if not id.is_empty():
			label = id
		if label.is_empty():
			label = type if type != "hot" else "Regeneration"
		out.append([label.left(36).capitalize(), snappedf(world.time + float(s.time), 0.01), int(s.get("stacks", 0)), type])
		if out.size() == 8:
			break
	return out


## What an item slot shows: [count or stacks, cooldown, cooldown total]. Items without an
## active show their passive's cooldown; items with "display" show that number.
func item_view(i: int) -> Array:
	var inst = items[i]
	if inst == null:
		return [0, 0.0, 1.0]
	if puppet:
		return [inst.n, inst.cd, inst.cd_total]
	var it = Game.items.get(inst.id)
	var n = inst.n
	var cd: float = inst.cd
	var tot: float = inst.cd_total
	if it != null:
		if it.display != null:
			n = int(Effects.num(it.display, {"caster": self, "target": self, "rank": level}, 0.0))
		if it.active == null:
			for k in slot_keys[i]:
				var r: float = trigger_cds.get(k, 0.0)
				if r > cd:
					cd = r
					tot = maxf(trigger_cd_total.get(k, r), 0.01)
	return [n, cd, tot]


func apply_net_state(s: PackedFloat32Array) -> void:
	super.apply_net_state(s)
	var b := NET_BASE
	level = int(s[b])
	xp_frac = s[b + 1]
	respawn_timer = s[b + 2]
	recall_timer = s[b + 3]
	kills = int(s[b + 4])
	deaths = int(s[b + 5])
	target_id = int(s[b + 6])
	for i in 4:
		cooldowns[SLOTS[i]] = s[b + 7 + i]
		cd_total[SLOTS[i]] = s[b + 11 + i]
	stats.attack_range = s[b + 15]
	stats.move_speed = s[b + 16]
	stats.attack_damage = s[b + 17]
	stats.ability_power = s[b + 18]
	mana = s[b + 19]
	stats.max_mana = s[b + 20]
	gold = s[b + 21]
	skill_points = int(s[b + 22])
	for i in 4:
		ranks[SLOTS[i]] = int(s[b + 23 + i])
	assists = int(s[b + 27])
	energy = s[b + 28]
	var o := b + 29
	var changed := false
	for i in ITEM_SLOTS:
		var idx := int(s[o + i * 4])
		var id: String = Game.item_ids[idx - 1] if idx > 0 and idx <= Game.item_ids.size() else ""
		if id == "":
			if items[i] != null:
				changed = true
			items[i] = null
		else:
			if items[i] == null or items[i].id != id:
				changed = true
				items[i] = {"id": id, "n": 1, "cd": 0.0, "cd_total": 1.0}
			items[i].n = int(s[o + i * 4 + 1])
			items[i].cd = s[o + i * 4 + 2]
			items[i].cd_total = s[o + i * 4 + 3]
	o += ITEM_SLOTS * 4
	for i in HUD_STATS.size():
		if o + i < s.size():
			stats[HUD_STATS[i]] = s[o + i]
	o += HUD_STATS.size()
	if o + 8 <= s.size():
		for i in 4:
			recast_left[SLOTS[i]] = s[o + i * 2]
			recast_charges[SLOTS[i]] = int(s[o + i * 2 + 1])
	o += 8
	if o + 6 <= s.size():
		sum_cd = [s[o], s[o + 1]]
		sum_cd_total = [s[o + 2], s[o + 3]]
		sum_recast = [s[o + 4] > 0.5, s[o + 5] > 0.5]
	o += 6
	if o + JUNGLE_BUFFS.size() <= s.size():
		jungle_times = s.slice(o, o + JUNGLE_BUFFS.size())
	if char_id == "zeri" and o + JUNGLE_BUFFS.size() < s.size():
		zeri_charge = s[o + JUNGLE_BUFFS.size()]
	o += JUNGLE_BUFFS.size() + (1 if char_id == "zeri" else 0)
	if sion != null and o + 7 <= s.size():
		sion.form = int(s[o])
		sion.action = int(s[o + 1])
		sion.surge_used = s[o + 2] > 0.5
		sion.bonus_health = s[o + 3]
		sion.rise_left = s[o + 4]
		sion.elapsed = s[o + 5]
		sion.crumbled = s[o + 6] > 0.5
		o += 7
	if o + 6 <= s.size():
		var spell_codes := Game.summoners.keys()
		spell_codes.sort()
		summoners.clear()
		for i in 2:
			var code := int(s[o + i])
			if code >= 0 and code < spell_codes.size():
				summoners.append(spell_codes[code])
		rune_biscuits = int(s[o + 2])
		rune_hexflash = s[o + 3] > 0.5
		rune_keystone = int(s[o + 4])
		rune_shoes = s[o + 5] > 0.5
		if o + 15 <= s.size():
			rune_ks_cd = s[o + 6]
			rune_ks_cd_total = s[o + 7]
			rune_ks_stacks = int(s[o + 8])
			cs = int(s[o + 9])
			nav_target = Vector2(s[o + 10], s[o + 11]) if s[o + 10] >= 0.0 else Vector2.INF
			var tv := int(s[o + 12])
			trinket_charges = tv % 10
			trinket_kind = TRINKET_KINDS[clampi(tv / 10, 0, TRINKET_KINDS.size() - 1)]
			trinket_cd = s[o + 13]
			trinket_cd_total = s[o + 14]
		if world.aram and o + 15 < s.size():
			aram_shop_locked = s[o + 15] > 0.5
	o += 15 + (1 if world.aram else 0)
	if o + 6 <= s.size():
		empower_points = int(s[o])
		for i in 4:
			empowered[SLOTS[i]] = s[o + 1 + i] > 0.5
		passive_display = s[o + 5]
	if o + 6 < s.size():
		shutdown_gold = s[o + 6]
	_apply_ext_state(s, o + 7)
	if changed:
		_rebuild_triggers()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var pt := Time.get_ticks_usec() if Perf.on else 0
	if not puppet:
		xp_frac = xp / xp_to_next()
		var pd = def.passive.get("display")
		if pd != null:
			passive_display = Effects.num(pd, {"caster": self, "target": self, "rank": level}, 0.0)
		if recall_timer > 0.0:
			flags |= F_RECALL
		if energy >= 100.0 and trig_by_event.has("energized"):
			flags |= F_ENERGIZED
		nav_target = nav_goal()
		if rune_state != null:
			var kv := rune_state.keystone_view()
			rune_keystone = kv[0]
			rune_ks_cd = kv[1]
			rune_ks_cd_total = kv[2]
			rune_ks_stacks = kv[3]
	if Perf.on and not puppet:
		Perf.sim(&"units.champion", pt)   # the champion-only part, on top of what Unit timed


# ---------------------------------------------------------------- drawing ---

func _draw_body() -> void:
	if sion != null:
		sion.draw_body()
		return
	var c := body_color()
	var r := Content.CHAMPION_ART_HEIGHT * 0.5 * float(stats.size)
	draw_circle(Vector2.ZERO, r, c.darkened(0.45))
	draw_circle(Vector2(0, -r * 0.08), r * 0.88, c)
	draw_circle(Vector2(-r * 0.32, -r * 0.4), r * 0.3, c.lightened(0.4))
	draw_arc(Vector2.ZERO, r, 0, TAU, 40, team_color().lightened(0.1), 3.0, true)
	var tip := Vector2(facing * r * 1.25, 0)
	draw_colored_polygon(PackedVector2Array([tip, Vector2(facing * r * 0.85, -r * 0.28), Vector2(facing * r * 0.85, r * 0.28)]), team_color().lightened(0.2))
	var initials := display_name.substr(0, 2)
	draw_string(ThemeDB.fallback_font, Vector2(-r, 6.0 * stats.size), initials, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(16 * stats.size), Color(0, 0, 0, 0.7))


func _draw_windup() -> void:
	if sion != null and not dead and sion.action != SionKit.IDLE:
		sion.draw_action()
	else:
		super._draw_windup()


func bar_width() -> float:
	return 100.0


func bar_height() -> float:
	return 12.0


func bar_top() -> float:
	return super.bar_top() if sprite != null else -Content.CHAMPION_ART_HEIGHT * 0.5 * stats.size - 16.0


func icon_y(top: float) -> float:
	return top - 30.0


func _draw_overlay(n: Node2D) -> void:
	super._draw_overlay(n)
	if dead:
		return
	if hooks.has("draw"):
		hooks.draw.call(self, n)
	var top := bar_top()
	var font := ThemeDB.fallback_font
	var w := bar_width()
	if stats.max_mana > 0.0:
		var mr := Rect2(-w * 0.5, top + bar_height() + 1.0, w, 3.0)
		n.draw_rect(mr.grow(1.0), Color(0.04, 0.04, 0.07, 0.9))
		n.draw_rect(Rect2(mr.position, Vector2(w * clampf(mana / stats.max_mana, 0.0, 1.0), mr.size.y)), Color(0.35, 0.6, 1.0))
	if char_id == "zeri":
		var battery := Rect2(-w * 0.5, top + bar_height() + 6.0, w, 3.0)
		n.draw_rect(battery.grow(1.0), Color(0.04, 0.06, 0.04, 0.9))
		battery.size.x *= zeri_charge / 100.0
		n.draw_rect(battery, Color.GREEN_YELLOW if zeri_charge >= 100.0 else Color.DARK_SEA_GREEN)
	if charge_slot != "":
		# A charged ability being held: everyone sees how full it is (gold, flashing white when full).
		var cr := Rect2(-w * 0.5, top + bar_height() + (6.0 if stats.max_mana > 0.0 else 2.0), w, 4.0)
		n.draw_rect(cr.grow(1.0), Color(0.04, 0.04, 0.07, 0.9))
		var col := Color(1.0, 0.78, 0.3)
		if charge_amount >= 0.999:
			col = Color(1.0, 0.95, 0.6).lerp(Color.WHITE, 0.5 + 0.5 * sin(life * 20.0))
		n.draw_rect(Rect2(cr.position, Vector2(w * clampf(charge_amount, 0.0, 1.0), cr.size.y)), col)
	var lx := -w * 0.5 - 20.0
	n.draw_rect(Rect2(lx, top - 3, 17, 15), Color(0.06, 0.06, 0.09, 0.95))
	n.draw_rect(Rect2(lx, top - 3, 17, 15), ring_color(), false, 1.0)
	n.draw_string(font, Vector2(lx, top + 9), str(level), HORIZONTAL_ALIGNMENT_CENTER, 17, 12, Color(1, 0.9, 0.5))
	n.draw_string_outline(font, Vector2(-90, top - 6), player_name, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, 4, Color(0, 0, 0, 0.85))
	n.draw_string(font, Vector2(-90, top - 6), player_name, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, ring_color().lightened(0.55))


# -------------------------------------------------------------------- bot ---

## The bot AI (created on first use, or again when the difficulty changed).
func _bot() -> BotBrain:
	if brain == null or brain.difficulty != bot_difficulty:
		brain = BotBrain.new(self, bot_difficulty)
	return brain


## Next thing to buy toward item `id`: the item itself, or its most expensive affordable component.
func _bot_step(id: String) -> String:
	if check_buy(id).is_empty():
		return id
	var parts := quick_buy_plan(id)
	return str(parts[0]) if not parts.is_empty() else ""
