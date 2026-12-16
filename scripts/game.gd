extends Node
## Global singleton "Game": settings, content registry, lobby and networking.
## The host is authoritative: it owns the lobby, runs the match simulation and
## sends its characters to clients, so only the host needs the character files.

signal lobby_changed
signal lobby_error(text: String)
signal lobby_joined
signal content_changed
signal net_status(text: String)
signal match_started(config: Dictionary)
signal loading_changed
signal back_to_lobby
signal left_game(reason: String)
signal suggestions_changed
signal suggestion_status_changed(text: String)
signal display_settings_changed

const CharacterSuggestions = preload("res://scripts/character_suggestions.gd")
const Mayhem = preload("res://scripts/mayhem.gd")
const ARURF_MAP_ID := "arurf"
const PROTOCOL := 32
const DEFAULT_PORT := 7777
const MAX_APPROVED_SUGGESTIONS := 8
const SUGGESTION_INTERVAL_MS := 3000
const TEAM_NAMES := ["Blue", "Red", "Neutral"]
const TEAM_COLORS := [Color("4d8dff"), Color("ff5a4d"), Color("bbbbbb")]
const SETTINGS_PATH := "user://settings.cfg"
const WINDOW_MODES := ["windowed", "borderless", "exclusive"]
const FPS_LIMITS := [0, 30, 60, 120, 144, 240]
const TEST_HARNESSES := ["selftest", "itemtest", "inputtest", "actiontest", "aitest"]   # scripts/<name>.gd, run with --<name>

var player_name := "Player"
var last_ip := "127.0.0.1"
var port := DEFAULT_PORT

var characters := {}       # id -> built character definition
var character_packs := {}  # id -> {id, files} raw files, sent to clients
var maps := {}             # id -> map dictionary
var items := {}            # id -> item definition
var item_pack := {}        # raw items/ folder, sent to clients
var item_ids: Array = []   # sorted ids; snapshots send items as index + 1
var item_index := {}       # id -> index + 1
var summoners := {}        # id -> summoner spell definition
var summoner_pack := {}    # raw summoners/ folder, sent to clients
var summoner_ids: Array = []   # sorted by name
var content_errors := PackedStringArray()
var using_host_content := false
var pending_suggestions := {} # guest peer -> {pack, preview}
var suggestion_status := ""
var _approved_suggestions := {}
var _last_suggestion_at := {}

var online := false
var in_match := false
var players := {}          # peer id -> {name, team, character, bot}
var settings := {"map": "two_lanes", "fog": true, "handicaps_host_only": false}
var world: Node = null
var match_count := 0
var cmdline := {}
var debug_log := false  # --itemtest prints every damage/heal/proc
## Player preferences, saved in user://settings.cfg (see the Settings menu). Key bindings live in Controls.
var prefs := {
	"move_mode": "click",       # control scheme: "click" (right-click to move), "wasd", or "action" (WASD + Genshin-style auto-targeting)
	"amove_target": "cursor",   # attack-move attacks the enemy closest to the "cursor" or to your "champion"
	"amove_click": true,        # false preserves the old instant attack-move behavior
	"cast_mode": "quick",       # quick, indicator (on release), or normal (click to confirm)
	"edge_pan": true,
	"camera_speed": 1.0,
	"camera_locked": true,      # the camera follows your champion when a match starts
	"colorblind_mode": false,
	"audio_muted": false,
	"master_volume": 1.0,
	"sfx_volume": 1.0,
	"ping_volume": 1.0,
	"announcement_volume": 1.0,
	"fullscreen": false,        # legacy compatibility; mirrors window_mode
	"window_mode": "windowed",
	"fullscreen_mode": "borderless", # mode restored by F11 or Alt+Enter
	"vsync": true,
	"fps_limit": 0,             # 0 = unlimited
	"compact_textures": true,   # character sprite sheets take a quarter of the video memory (see Content.compact)
	"target_champs_mode": "hold", # target-champions-only key: "hold", "toggle", or "always" on
	"autobuy": false,
	"rec_mode": "dynamic",       # recommended build: "dynamic" (suggested from the game) or "preset"
	"summoners": ["flash", "ignite"],
	"runes": {},
	"builds": {},               # character id -> [item ids]: what autobuy buys, in order
	"champion_builds": {},
	"champion_runes": {},
	"selected_runes": {},
	"preferred_builds": {},
	"preferred_runes": {},
	"bot_difficulty": "normal", # difficulty of new bots in the lobby: brick / normal / scripting
}
var _ready_peers := {}
var loading_config := {}
var loading_players := {}
var _next_bot := -1
var _join_t := 0      # --perf: when join() was called and when the host's content began to arrive
var _content_t := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := str(a).trim_prefix("--").split("=", true, 1)
		cmdline[kv[0]] = kv[1] if kv.size() > 1 else "true"
	Perf.setup(get_tree(), cmdline)
	if Perf.on:
		Perf.note("engine and scripts loaded")
	load_settings()
	apply_audio_settings()
	if cmdline.has("wasd"):
		prefs.move_mode = "wasd"
	if cmdline.has("action"):
		prefs.move_mode = "action"
	if not prefs.move_mode in Controls.MODES:
		prefs.move_mode = "click"
	if cmdline.has("autobuy"):
		prefs.autobuy = str(cmdline.autobuy) != "0"
	if cmdline.has("spells"):
		prefs.summoners = Array(str(cmdline.spells).split(",", false))
	if cmdline.has("compact"):
		prefs.compact_textures = str(cmdline.compact) != "0"
	Content.wait_for_sprites = TEST_HARNESSES.any(func(test): return cmdline.has(test))
	Controls.setup(_saved_keys, prefs.move_mode)
	if DisplayServer.get_name() != "headless":
		get_window().focus_entered.connect(_sync_fullscreen_mouse)
		get_window().focus_exited.connect(_sync_fullscreen_mouse)
		get_window().size_changed.connect(_sync_fullscreen_mouse)
	apply_display_settings.call_deferred()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	reload_content()


func is_host() -> bool:
	return multiplayer.is_server()


## True while characters are being sent to a joining guest, or this copy is joining a host and doesn't have
## the host's characters yet.
func exchanging_content() -> bool:
	return not _joining.is_empty() or (online and not is_host() and not _content_ready)


func _process(_delta: float) -> void:
	Content.pump()
	if not _joining.is_empty() or not _download.is_empty():
		# Content moves in small confirmed steps, so it gets several network rounds per frame instead of one.
		for i in SEND_ROUNDS:
			_send_content()
			multiplayer.poll()


func _exit_tree() -> void:
	Content.stop_sprite_loading()
	ModelView.clear()
	Kits.shutdown()


## F11 or Alt+Enter toggle fullscreen from any screen (menus, lobby and matches).
func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_F11 or (k.keycode in [KEY_ENTER, KEY_KP_ENTER] and k.alt_pressed):
		set_fullscreen(not bool(prefs.fullscreen))
		get_viewport().set_input_as_handled()


func set_fullscreen(on: bool) -> void:
	set_window_mode(str(prefs.fullscreen_mode) if on else "windowed")


func set_window_mode(mode: String) -> void:
	if not mode in WINDOW_MODES:
		return
	prefs.window_mode = mode
	prefs.fullscreen = mode != "windowed"
	if prefs.fullscreen:
		prefs.fullscreen_mode = mode
	apply_window_mode()
	save_settings()
	display_settings_changed.emit()


func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	apply_window_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(prefs.vsync) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(prefs.fps_limit)


## Applies the saved window mode.
func apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_WINDOWED
	if prefs.window_mode == "borderless":
		want = DisplayServer.WINDOW_MODE_FULLSCREEN
	elif prefs.window_mode == "exclusive":
		want = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var now := DisplayServer.window_get_mode()
	if now != want:
		DisplayServer.window_set_mode(want)
	_sync_fullscreen_mouse()


func _sync_fullscreen_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.window_get_mode()
	var fullscreen := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED if fullscreen and get_window().has_focus() else Input.MOUSE_MODE_VISIBLE


# ---------------------------------------------------------------- content ---

func reload_content() -> void:
	var pt := Time.get_ticks_usec()
	var began := pt
	Content.cancel_sprite_requests()
	content_errors = PackedStringArray()
	character_packs = Content.read_character_packs(content_errors, true)
	if Perf.on:
		pt = Perf.step("content: read %d character folders" % character_packs.size(), pt, _packs_size(character_packs))
	characters.clear()
	for id in character_packs:
		var def = Content.build_character(character_packs[id], content_errors)
		if def != null:
			characters[id] = def
		if Perf.on:
			pt = Perf.step("content:   built " + id, pt, Perf.take_decode())
	maps = Content.read_maps(content_errors)
	if maps.has("bridge"):
		maps[Mayhem.STANDARD_MAP_ID] = Mayhem.map_variant(maps.bridge, false)
		maps[Mayhem.MAP_ID] = Mayhem.map_variant(maps.bridge, true)
	if maps.has("rift"):
		var arurf: Dictionary = maps.rift.duplicate(true)
		arurf.name = "All Random URF"
		arurf.description = "Aether Rift with a random champion draft, rapid cooldowns and no mana costs."
		maps[ARURF_MAP_ID] = arurf
	item_pack = Content.read_item_pack(content_errors)
	_build_items()
	summoner_pack = Content.read_summoner_pack(content_errors)
	_build_summoners()
	using_host_content = false
	if not maps.has(settings.map) and not maps.is_empty():
		settings.map = "two_lanes" if maps.has("two_lanes") else maps.keys()[0]
	for e in content_errors:
		push_warning("[content] " + e)
	if Perf.on:
		Perf.step("content: maps, items and summoners", pt)
		Perf.step("content: everything", began)
	content_changed.emit()


## "N files, M MB" of the raw files in `packs` (id -> {id, files}).
static func _packs_size(packs: Dictionary) -> String:
	var files := 0
	var bytes := 0
	for id in packs:
		for f in packs[id].files:
			files += 1
			bytes += (packs[id].files[f] as PackedByteArray).size()
	return "%d files, %.1f MB" % [files, bytes / 1048576.0]


# ------------------------------------------------- sending content to guests ---
# A joining guest first gets a list of the host's character files with their sizes and hashes, asks for the
# ones it doesn't already have, and receives those in chunks (a whole character can be far bigger than one
# network message may be). The guest enters the lobby when it has everything.

const FILE_CHUNK := 256 * 1024        # bytes of a file per message
const SEND_WINDOW := 4 * 1024 * 1024  # bytes on their way to one guest and not confirmed yet
const SEND_ROUNDS := 8                # network rounds per frame while content is being sent or received

var _joining := {}    # host: peer -> {name, files: [[cid, file]...], at, offset, sent, acked, done}
var _download := {}   # guest: {list (the host's), have (cid -> {file: bytes}), want (cid -> files left), got, total}
var _content_ready := false   # guest: has the host's content (lobby messages before that are for the others)


## The host's list for a joining guest: character id -> {file: [size, hash]}.
func _content_list() -> Dictionary:
	var began := Time.get_ticks_usec()
	if not Content.hash_packs(character_packs):
		net_status.emit("Could not read shared characters. Reload content before accepting guests.")
		return {}
	var list := {}
	for cid in character_packs:
		var hashes := Content.file_hashes(character_packs[cid])
		var files := {}
		for f in hashes:
			files[f] = [(character_packs[cid].files[f] as PackedByteArray).size(), hashes[f]]
		list[cid] = files
	if Perf.on:
		Perf.step("join: listed the content for a guest", began, _packs_size(character_packs))
	return list


## Host, every frame: sends each joining guest the next chunks of what it asked for, never more than
## SEND_WINDOW ahead of what the guest confirmed.
func _send_content() -> void:
	for id in _joining:
		var s: Dictionary = _joining[id]
		if not s.has("files") or bool(s.done):
			continue
		var budget := 16
		while int(s.at) < s.files.size() and int(s.sent) - int(s.acked) < SEND_WINDOW and budget > 0:
			var cid: String = s.files[s.at][0]
			var file: String = s.files[s.at][1]
			var bytes: PackedByteArray = character_packs[cid].files[file]
			var n := mini(FILE_CHUNK, bytes.size() - int(s.offset))
			_rpc_file_chunk.rpc_id(id, cid, file, int(s.offset), bytes.slice(int(s.offset), int(s.offset) + n))
			s.offset += n
			s.sent += n
			budget -= 1
			if int(s.offset) >= bytes.size():
				s.at += 1
				s.offset = 0
		if int(s.at) >= s.files.size():
			s.done = true
			_rpc_content_end.rpc_id(id)


## Guest: asks the host for the listed files it doesn't have. Characters it already has completely are
## available at once.
@rpc("authority", "call_remote", "reliable")
func _rpc_content_begin(list: Dictionary) -> void:
	Content.cancel_sprite_requests()
	var began := Time.get_ticks_usec()
	var local_packs := character_packs.duplicate()
	var local_defs := characters.duplicate()
	characters.clear()
	character_packs.clear()
	content_errors = PackedStringArray()
	using_host_content = true
	_content_t = began
	_download = {"list": list, "have": {}, "want": {}, "got": 0, "total": 0}
	if not Content.hash_packs(local_packs):
		leave()
		left_game.emit("Local character files changed or could not be read. Content has been reloaded; retry joining.")
		return
	var ask := []
	for cid in list:
		if not (cid is String) or not (list[cid] is Dictionary):
			continue
		var mine = local_packs.get(cid)
		var my_hashes: Dictionary = Content.file_hashes(mine) if mine != null else {}
		var have := {}
		var want := {}
		for f in list[cid]:
			var entry = list[cid][f]
			if not (f is String) or not (entry is Array) or entry.size() != 2 or int(entry[0]) < 0 or int(entry[0]) > Content.MAX_FILE_BYTES:
				continue
			if int(entry[0]) == 0:
				have[f] = PackedByteArray()
			elif my_hashes.get(f, "") == str(entry[1]):
				have[f] = mine.files[f]
			else:
				have[f] = PackedByteArray()
				want[f] = true
				ask.append([cid, f])
				_download.total += int(entry[0])
		_download.have[cid] = have
		if not want.is_empty():
			_download.want[cid] = want
		elif mine != null and local_defs.has(cid) and mine.files.size() == have.size():
			# Exactly the host's files: the character that is already built can be used as it is.
			character_packs[cid] = mine
			characters[cid] = local_defs[cid]
		else:
			_add_host_character(cid)
	if Perf.on:
		Perf.step("join: compared %d characters with the host's" % list.size(), began,
			"%d files to fetch, %.1f MB" % [ask.size(), int(_download.total) / 1048576.0])
		Perf.take_decode()
	_show_download()
	_rpc_request_files.rpc_id(1, ask)


## Host: the files a joining guest is missing.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_files(ask: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or not _joining.has(id) or _joining[id].has("files"):
		return
	var files := []
	var seen := {}
	for e in ask:
		if e is Array and e.size() == 2 and e[0] is String and e[1] is String and character_packs.has(e[0]) \
				and character_packs[e[0]].files.has(e[1]) and not seen.has(e[0] + "\n" + e[1]):
			seen[e[0] + "\n" + e[1]] = true
			files.append(e)
	_joining[id].merge({"files": files, "at": 0, "offset": 0, "sent": 0, "acked": 0, "done": false})


## Guest: the next piece of a file it asked for. Pieces of a file arrive in order.
@rpc("authority", "call_remote", "reliable")
func _rpc_file_chunk(cid: String, file: String, offset: int, bytes: PackedByteArray) -> void:
	if _download.is_empty() or not _download.want.has(cid) or not _download.want[cid].has(file):
		return
	var buf: PackedByteArray = _download.have[cid][file]
	var size := int(_download.list[cid][file][0])
	if offset != buf.size() or offset + bytes.size() > size:
		leave()
		left_game.emit("The host's characters did not arrive intact. Try joining again.")
		return
	buf.append_array(bytes)
	_download.have[cid][file] = buf
	_download.got += bytes.size()
	_rpc_file_ack.rpc_id(1, int(_download.got))
	_show_download()
	if buf.size() == size:
		_download.want[cid].erase(file)
		if _download.want[cid].is_empty():
			_download.want.erase(cid)
			_add_host_character(cid)


## Host: how many bytes a joining guest has received so far.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_file_ack(got: int) -> void:
	var s = _joining.get(multiplayer.get_remote_sender_id())
	if s is Dictionary and s.has("files"):
		s.acked = clampi(got, int(s.acked), int(s.sent))


## Guest: builds a character whose files are all here (its own copies and the fetched ones).
func _add_host_character(cid: String) -> void:
	var pack := {"id": cid, "files": _download.have[cid]}
	character_packs[cid] = pack
	var def = Content.build_character(pack, content_errors)
	if def != null:
		characters[cid] = def


func _show_download() -> void:
	if int(_download.total) > 0:
		net_status.emit("Downloading characters... %d%% (%.0f of %.0f MB)" % [int(100.0 * int(_download.got) / int(_download.total)),
			int(_download.got) / 1048576.0, int(_download.total) / 1048576.0])


## Guest: everything has arrived. The characters are put in the host's order and the host lets us into the lobby.
@rpc("authority", "call_remote", "reliable")
func _rpc_content_end() -> void:
	if _download.is_empty():
		return
	for cid in _download.list:
		if characters.has(cid):
			var def = characters[cid]
			characters.erase(cid)
			characters[cid] = def
		if character_packs.has(cid):
			var pack = character_packs[cid]
			character_packs.erase(cid)
			character_packs[cid] = pack
	if Perf.on:
		Perf.step("join: fetched %.1f MB and built %d characters" % [int(_download.got) / 1048576.0, characters.size()], _content_t,
			_packs_size(character_packs) + "; " + Perf.take_decode())
		Perf.step("join: from Join to having the host's content", _join_t)
	_download = {}
	_content_ready = true
	content_changed.emit()
	net_status.emit("")
	_rpc_content_ready.rpc_id(1)


## Host: a joining guest has all the content and enters the lobby.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_content_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or not _joining.has(id):
		return
	var pname: String = _joining[id].name
	_joining.erase(id)
	if in_match:
		_rpc_kicked.rpc_id(id, "A match is in progress. Try again when it ends.")
		return
	players[id] = {"name": pname, "team": _smaller_team(), "character": default_character(), "bot": false,
		"summoners": valid_summoners([])}
	if characters.has(players[id].character):
		_set_player_presets(id, players[id].character)
	if uses_random_draft(settings.map):
		_deal_champion_cards(id)
	_broadcast_lobby()


func _build_items(map_id := "") -> void:
	items = Content.build_items(item_pack, content_errors)
	if map_id == Treeline.MAP_ID:
		var historical := TreelineItems.build(item_pack, content_errors)
		for id in TreelineItems.COIN + TreelineItems.RELIC + TreelineItems.TRIBUTE + [
				TreelineItems.WOOGLET, TreelineItems.MOONFLAIR, TreelineItems.PILLAGER]:
			if historical.has(id):
				items[id] = historical[id]
	item_ids = items.keys()
	item_ids.sort()
	item_index.clear()
	for i in item_ids.size():
		item_index[item_ids[i]] = i + 1


func _build_summoners() -> void:
	summoners = Content.build_summoners(summoner_pack, content_errors)
	summoner_ids = summoners.keys()
	summoner_ids.sort_custom(func(a, b): return str(summoners[a].name).naturalnocasecmp_to(str(summoners[b].name)) < 0)


## Two different, existing summoner spell ids: `list` with unknown ids replaced.
func valid_summoners(list) -> Array:
	var out := []
	if list is Array:
		for s in list:
			if summoners.has(str(s)) and not out.has(str(s)) and out.size() < 2:
				out.append(str(s))
	for s in ["flash", "ignite", "heal"] + summoner_ids:
		if out.size() >= 2:
			break
		if summoners.has(s) and not out.has(s):
			out.append(s)
	return out


func aram_summoners(list: Array) -> Array:
	return valid_summoners(list.filter(func(id): return id not in Mayhem.DISALLOWED_SPELLS)
		+ ["flash", "mark", "heal"]).filter(func(id): return id not in Mayhem.DISALLOWED_SPELLS)


func uses_random_draft(map_id: String) -> bool:
	return Mayhem.is_aram(map_id) or map_id == ARURF_MAP_ID


## Flash plus a spell that suits the character's role (used for bots and new players).
func default_summoners(cid: String) -> Array:
	var def = characters.get(cid)
	var role := Champion.role_of(def) if def is Dictionary else "bruiser"
	return valid_summoners(["flash", {"mage": "ignite", "marksman": "heal"}.get(role, "ghost")])


func default_runes(cid: String) -> Dictionary:
	var def = characters.get(cid)
	return ChampionPresets.default_runes(def) if def is Dictionary else Runes.preset("bruiser")


func sorted_character_ids() -> Array:
	var ids := characters.keys()
	ids.sort_custom(func(a, b): return str(characters[a].name).naturalnocasecmp_to(str(characters[b].name)) < 0)
	return ids


func default_character() -> String:
	var ids := sorted_character_ids()
	return ids[0] if not ids.is_empty() else ""


## Characters bots may get at random: all except those whose "rules" set "bot_pick": false (characters bots
## can't play, e.g. Link). A bot can still be given one on purpose (--bot_char, the lobby).
func bot_character_ids() -> Array:
	var ids := characters.keys().filter(func(id) -> bool:
		var rules = characters[id].get("rules") if characters[id] is Dictionary else null
		return not (rules is Dictionary and rules.get("bot_pick", true) == false))
	return ids if not ids.is_empty() else characters.keys()


# ---------------------------------------------------------------- session ---

func start_practice() -> void:
	leave()
	_init_lobby()


func host(p: int) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, 8)
	if err != OK:
		return "Could not host on port %d (error %d). Is another game already using it?" % [p, err]
	multiplayer.multiplayer_peer = peer
	online = true
	port = p
	save_settings()
	_init_lobby()
	return ""


func join(ip: String, p: int) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, p)
	if err != OK:
		return "Could not start connection (error %d)" % err
	multiplayer.multiplayer_peer = peer
	online = true
	last_ip = ip
	port = p
	save_settings()
	_join_t = Time.get_ticks_usec()
	net_status.emit("Connecting to %s:%d ..." % [ip, p])
	return ""


func leave(reload := true) -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	in_match = false
	players.clear()
	_ready_peers.clear()
	loading_config.clear()
	loading_players.clear()
	_joining.clear()
	_download = {}
	_content_ready = false
	pending_suggestions.clear()
	_last_suggestion_at.clear()
	suggestion_status = ""
	for id in _approved_suggestions:
		characters.erase(id)
		character_packs.erase(id)
	_approved_suggestions.clear()
	if reload and using_host_content:
		reload_content()


func _init_lobby() -> void:
	players.clear()
	players[1] = {"name": player_name, "team": 0, "character": default_character(), "bot": false,
		"summoners": valid_summoners(prefs.summoners),
		"runes": Runes.canonical(prefs.runes) if Runes.valid(prefs.runes) else {}}
	var cid: String = players[1].character
	if characters.has(cid):
		var builds := ChampionPresets.builds(characters[cid])
		var preferred: String = prefs.preferred_builds.get(cid, "")
		var active = prefs.builds.get(cid, builds.get(preferred, builds.values()[0]))
		players[1].build = active.duplicate() if ChampionPresets.build_error(active).is_empty() else builds.values()[0].duplicate()
		if prefs.selected_runes.has(cid) or prefs.preferred_runes.has(cid) or not Runes.valid(players[1].runes):
			players[1].runes = default_runes(cid)
	if uses_random_draft(settings.map):
		_deal_champion_cards(1)
	lobby_changed.emit()


func _smaller_team() -> int:
	var counts := [0, 0]
	for p in players.values():
		counts[clampi(int(p.team), 0, 1)] += 1
	return 0 if counts[0] <= counts[1] else 1


# ------------------------------------------------------------ connections ---

func _on_peer_connected(_id: int) -> void:
	pass  # Clients register themselves once connected.


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	var pname: String = players.get(id, {}).get("name", "Someone")
	players.erase(id)
	_ready_peers.erase(id)
	if loading_players.has(id):
		loading_players[id].disconnected = true
		_publish_loading()
	_joining.erase(id)
	_last_suggestion_at.erase(id)
	if pending_suggestions.erase(id):
		suggestions_changed.emit()
	if in_match and world != null:
		world.on_peer_left(id, pname)
	_broadcast_lobby()


func _on_connected_to_server() -> void:
	if Perf.on:
		Perf.step("join: connected to the host", _join_t)
	net_status.emit("Connected! Downloading characters...")
	_rpc_register.rpc_id(1, player_name, PROTOCOL)


func _on_connection_failed() -> void:
	leave()
	left_game.emit("Could not connect. Check the IP/port and that the host forwarded the port.")


func _on_server_disconnected() -> void:
	leave()
	left_game.emit("Disconnected from host.")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register(pname: String, protocol: int) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_rpc_kicked.rpc_id(id, "Version mismatch: host has protocol %d, you have %d." % [PROTOCOL, protocol])
		return
	if in_match:
		_rpc_kicked.rpc_id(id, "A match is in progress. Try again when it ends.")
		return
	# The guest enters the lobby once it has the content (see _rpc_content_ready).
	_joining[id] = {"name": pname.substr(0, 20)}
	var list := _content_list()
	if list.is_empty():
		_joining.erase(id)
		_rpc_kicked.rpc_id(id, "The host could not read shared characters. Ask them to reload content and retry.")
		return
	_rpc_item_pack.rpc_id(id, item_pack)
	_rpc_summoner_pack.rpc_id(id, summoner_pack)
	_rpc_content_begin.rpc_id(id, list)


@rpc("authority", "call_remote", "reliable")
func _rpc_kicked(reason: String) -> void:
	leave()
	left_game.emit(reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_character_pack(cid: String, pack: Dictionary) -> void:
	character_packs[cid] = pack
	var def = Content.build_character(pack, content_errors)
	if def != null:
		characters[cid] = def


@rpc("authority", "call_remote", "reliable")
func _rpc_item_pack(pack: Dictionary) -> void:
	item_pack = pack
	_build_items()


@rpc("authority", "call_remote", "reliable")
func _rpc_summoner_pack(pack: Dictionary) -> void:
	summoner_pack = pack
	_build_summoners()


# -------------------------------------------------------- guest suggestions ---

func suggest_character(path: String) -> void:
	if not online or is_host() or in_match or not players.has(multiplayer.get_unique_id()):
		_set_suggestion_status("You can only suggest a character as a guest in an online lobby.")
		return
	var pack := CharacterSuggestions.read_folder(path)
	if pack.has("error"):
		_set_suggestion_status(pack.error)
		return
	var preview := CharacterSuggestions.inspect(pack.id, pack.files)
	if preview.has("error"):
		_set_suggestion_status(preview.error)
		return
	if _has_character_id(pack.id):
		_set_suggestion_status("That character ID is already in the lobby. Use a different folder name.")
		return
	_rpc_suggest_character.rpc_id(1, pack.id, pack.files)
	_set_suggestion_status("Sending suggestion...")


func _has_character_id(id: String) -> bool:
	for current_id in character_packs:
		if id.nocasecmp_to(current_id) == 0:
			return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func _rpc_suggest_character(id: String, files: Dictionary) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not online or not is_host() or peer <= 1 or not players.has(peer):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_suggestion_at.get(peer, -SUGGESTION_INTERVAL_MS)) < SUGGESTION_INTERVAL_MS:
		_rpc_suggestion_status.rpc_id(peer, "Please wait a few seconds before sending another suggestion.")
		return
	_last_suggestion_at[peer] = now
	if in_match:
		_rpc_suggestion_status.rpc_id(peer, "Character suggestions are only accepted in the lobby.")
		return
	if pending_suggestions.has(peer):
		_rpc_suggestion_status.rpc_id(peer, "You already have a suggestion awaiting the host's decision.")
		return
	if _approved_suggestions.size() >= MAX_APPROVED_SUGGESTIONS:
		_rpc_suggestion_status.rpc_id(peer, "This session already has the maximum number of approved characters.")
		return
	if _has_character_id(id):
		_rpc_suggestion_status.rpc_id(peer, "That character ID is already in the lobby. Use a different folder name.")
		return
	var preview := CharacterSuggestions.inspect(id, files)
	if preview.has("error"):
		_rpc_suggestion_status.rpc_id(peer, preview.error)
		return
	pending_suggestions[peer] = {"pack": {"id": id, "files": files}, "preview": preview}
	_rpc_suggestion_status.rpc_id(peer, "Suggestion sent. Waiting for the host to review %s." % preview.name)
	suggestions_changed.emit()


func resolve_character_suggestion(peer: int, approve: bool) -> void:
	if not online or not is_host() or in_match or not pending_suggestions.has(peer):
		return
	var entry: Dictionary = pending_suggestions[peer]
	pending_suggestions.erase(peer)
	var message := "The host declined %s." % entry.preview.name
	if approve:
		var pack: Dictionary = entry.pack
		var id: String = pack.id
		var errors := PackedStringArray()
		if _has_character_id(id):
			errors.append("That character ID is already in the lobby.")
		elif _approved_suggestions.size() >= MAX_APPROVED_SUGGESTIONS:
			errors.append("This session already has the maximum number of approved characters.")
		else:
			var def = CharacterSuggestions.build(pack, errors)
			if def == null and errors.is_empty():
				errors.append("Invalid character definition.")
			if errors.is_empty():
				_approved_suggestions[id] = true
				character_packs[id] = pack
				characters[id] = def
				# Same reliable channel as lobby changes and match start.
				_rpc_approved_character.rpc(id, pack)
				content_changed.emit()
		message = "%s is now available in the roster." % entry.preview.name if errors.is_empty() else \
			"Could not approve %s: %s" % [entry.preview.name, errors[0].left(240)]
	_set_suggestion_status(message)
	_rpc_suggestion_status.rpc_id(peer, message)
	suggestions_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_approved_character(id: String, pack: Dictionary) -> void:
	_rpc_character_pack(id, pack)
	content_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_suggestion_status(text: String) -> void:
	_set_suggestion_status(text)


func _set_suggestion_status(text: String) -> void:
	suggestion_status = text
	suggestion_status_changed.emit(text)


# ------------------------------------------------------------------ lobby ---

func _broadcast_lobby() -> void:
	if online and is_host():
		_rpc_lobby.rpc(players, settings)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby(p: Dictionary, s: Dictionary) -> void:
	if not _content_ready:
		return
	var first := players.is_empty()
	var me := multiplayer.get_unique_id()
	var previous: Dictionary = players.get(me, {})
	var previous_id := str(previous.get("draft_character", previous.get("character", "")))
	players = p
	settings = s
	var mine: Dictionary = players.get(me, {})
	var selected_id := str(mine.get("draft_character", mine.get("character", "")))
	if first:
		lobby_joined.emit()
		request_change("summoners", prefs.summoners)
	if not selected_id.is_empty() and (first or selected_id != previous_id) and characters.has(selected_id):
		request_change("runes", default_runes(selected_id))
	lobby_changed.emit()


## Change your own team/character (or a bot's, if you are the host).
func request_change(key: String, value, who := 0) -> void:
	if is_host():
		_apply_change(who if who != 0 else 1, key, value)
	else:
		_rpc_request_change.rpc_id(1, key, value)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_change(key: String, value) -> void:
	var sender := multiplayer.get_remote_sender_id()
	_apply_change(sender, key, value, sender)


func _apply_change(pid: int, key: String, value, requester := 1) -> void:
	if not players.has(pid) or in_match:
		return
	match key:
		"team":
			players[pid].team = clampi(int(value), 0, 1)
		"character":
			if uses_random_draft(settings.map):
				return
			if characters.has(str(value)):
				players[pid].character = str(value)
				players[pid].locked = false
				_set_player_presets(pid, str(value))
		"draft_character":
			if not uses_random_draft(settings.map) or value not in players[pid].get("champion_cards", []):
				return
			players[pid].draft_character = value
			players[pid].locked = false
			_set_player_presets(pid, str(value))
		"lock":
			if not value is bool:
				return
			players[pid].locked = value
		"build":
			var problem := ChampionPresets.build_error(value)
			if not problem.is_empty():
				_reject_change(requester, problem)
				return
			players[pid].build = value.duplicate()
			players[pid].locked = false
		"handicaps":
			if not LobbyHandicaps.can_edit(pid, requester, bool(settings.get("handicaps_host_only", false))):
				_reject_change(requester, "Only the host can edit lobby bonuses.")
				return
			var problem := LobbyHandicaps.error(value)
			if not problem.is_empty():
				_reject_change(requester, problem)
				return
			players[pid].handicaps = LobbyHandicaps.canonical(value)
		"summoners":
			if value is Array and value.size() == 2 and str(value[0]) != str(value[1]):
				players[pid].summoners = valid_summoners(value)
		"runes":
			if not Runes.valid(value):
				push_warning("Rejected invalid rune page from player %d" % pid)
				return
			players[pid].runes = Runes.canonical(value)
			players[pid].locked = false
		"difficulty":
			if bool(players[pid].get("bot", false)):
				players[pid].difficulty = BotBrain.level_name(value)
		"position":
			if bool(players[pid].get("bot", false)):
				players[pid].position = BotBrain.position_name(value)
	_broadcast_lobby()


func _set_player_presets(pid: int, cid: String) -> void:
	var d: Dictionary = characters[cid]
	var pages := ChampionPresets.runes(d)
	var builds := ChampionPresets.builds(d)
	var bot: bool = players[pid].get("bot", false)
	var index := posmod(-pid, 3) if bot else 0
	players[pid].runes = pages.values()[index].duplicate(true) if bot else default_runes(cid)
	players[pid].build = builds.values()[index].duplicate()


func _reject_change(requester: int, message: String) -> void:
	push_warning("Rejected lobby change from player %d: %s" % [requester, message])
	if online and requester > 1:
		_rpc_lobby_error.rpc_id(requester, message)
	else:
		lobby_error.emit(message)


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby_error(message: String) -> void:
	lobby_error.emit(message)


func set_map(id: String) -> void:
	if is_host() and not in_match and maps.has(id) and id != settings.map:
		var was_draft := uses_random_draft(settings.map)
		settings.map = id
		if uses_random_draft(id):
			_redeal_champion_cards()
		elif was_draft:
			for pid in players:
				players[pid].locked = false
				_set_player_presets(pid, players[pid].character)
		_broadcast_lobby()


## Host-only match options (e.g. "fog").
func set_setting(key: String, value) -> void:
	if is_host() and not in_match:
		settings[key] = value
		_broadcast_lobby()


func add_bot(team: int, difficulty := "") -> void:
	if not is_host() or characters.is_empty():
		return
	var ids := bot_character_ids()
	var cid: String = ids[randi() % ids.size()]
	players[_next_bot] = {"name": "Bot %d" % -_next_bot, "team": team, "character": cid, "bot": true,
		"summoners": default_summoners(cid), "difficulty": BotBrain.level_name(difficulty if difficulty != "" else prefs.bot_difficulty),
		"position": "auto"}
	_set_player_presets(_next_bot, cid)
	if uses_random_draft(settings.map):
		_deal_champion_cards(_next_bot)
	_next_bot -= 1
	_broadcast_lobby()


func remove_bot(pid: int) -> void:
	if is_host() and players.has(pid) and players[pid].bot:
		players.erase(pid)
		_broadcast_lobby()


func _redeal_champion_cards() -> void:
	for p in players.values():
		p.erase("champion_cards")
		p.erase("draft_character")
	for pid in players:
		_deal_champion_cards(pid)


func _deal_champion_cards(pid: int) -> void:
	var pool := bot_character_ids() if players[pid].get("bot", false) else characters.keys()
	if pool.is_empty():
		return
	var available := pool.duplicate()
	for other in players:
		if other != pid:
			for card in players[other].get("champion_cards", []):
				available.erase(card)
	available.shuffle()
	var cards := available.slice(0, 2)
	if cards.size() < 2:
		pool.shuffle()
		for card in pool:
			if card not in cards:
				cards.append(card)
			if cards.size() == 2:
				break
	players[pid].champion_cards = cards
	players[pid].draft_character = cards[0]
	players[pid].locked = false
	_set_player_presets(pid, cards[0])


# ------------------------------------------------------------------ match ---

func start_match(require_lock := false) -> void:
	if not is_host() or in_match or maps.is_empty() or characters.is_empty():
		return
	if require_lock:
		for p in players.values():
			if not bool(p.get("bot", false)) and not bool(p.get("locked", false)):
				_reject_change(1, "Every player must lock in a champion first.")
				return
	var map_id: String = settings.map if maps.has(settings.map) else maps.keys()[0]
	_build_items(map_id)
	var aram := Mayhem.is_aram(map_id)
	var random_draft := uses_random_draft(map_id)
	var match_players := players.duplicate(true)
	for pid in match_players:
		var p: Dictionary = match_players[pid]
		if random_draft:
			if not characters.has(players[pid].get("draft_character", "")):
				_deal_champion_cards(pid)
			p.character = players[pid].draft_character
		elif not characters.has(p.character):
			p.character = default_character()
		var spells: Array = p.get("summoners", [])
		p.summoners = aram_summoners(spells) if aram else valid_summoners(spells)
		if not Runes.valid(p.get("runes")):
			p.runes = default_runes(p.character)
		if not ChampionPresets.build_error(p.get("build")).is_empty():
			p.build = Champion.recommended_build(characters[p.character], bool(p.get("bot", false)))
		p.handicaps = LobbyHandicaps.canonical(p.get("handicaps", {}))
	match_count += 1
	var config := {
		"id": match_count,
		"map": map_id,
		"map_data": maps[map_id],
		"players": match_players,
		"online": online,
		"fog": bool(settings.get("fog", true)),
	}
	in_match = true
	begin_loading(config)
	for id in _joining:
		_rpc_kicked.rpc_id(id, "The match started while you were joining. Try again when it ends.")
	_joining.clear()
	if Perf.on:
		Perf.note("match: start requested")
	if online:
		_rpc_start.rpc(config)
	match_started.emit(config)


@rpc("authority", "call_remote", "reliable")
func _rpc_start(config: Dictionary) -> void:
	_build_items(str(config.map))
	in_match = true
	begin_loading(config)
	match_started.emit(config)


func begin_loading(config: Dictionary) -> void:
	loading_config = config.duplicate(true)
	loading_players.clear()
	_ready_peers.clear()
	for pid in config.players:
		if not bool(config.players[pid].get("bot", false)):
			loading_players[pid] = {"progress": 0.0, "stage": "Preparing", "error": "", "disconnected": false}
	loading_changed.emit()


func report_loading(match_id: int, progress: float, stage: String, error := "") -> void:
	if not in_match or int(loading_config.get("id", -1)) != match_id:
		return
	if is_host():
		_accept_loading(1, match_id, progress, stage, error)
	else:
		_rpc_loading_progress.rpc_id(1, match_id, progress, stage, error)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_loading_progress(match_id: int, progress: float, stage: String, error: String) -> void:
	if is_host():
		_accept_loading(multiplayer.get_remote_sender_id(), match_id, progress, stage, error)


func _accept_loading(peer: int, match_id: int, progress: float, stage: String, error: String) -> void:
	if not in_match or int(loading_config.get("id", -1)) != match_id or not loading_players.has(peer):
		return
	if not is_finite(progress):
		push_warning("[loading] Invalid progress from peer %d" % peer)
		return
	var row: Dictionary = loading_players[peer]
	if bool(row.disconnected):
		return
	row.progress = maxf(float(row.progress), clampf(progress, 0.0, 1.0))
	row.stage = stage.left(96)
	if error != "":
		row.error = error.left(256)
	if row.error != "":
		_ready_peers.erase(peer)
	elif row.progress == 1.0:
		_ready_peers[peer] = true
	_publish_loading()
	if world != null:
		world.check_ready()


func _publish_loading() -> void:
	loading_changed.emit()
	if online and is_host() and not loading_config.is_empty():
		_rpc_loading_state.rpc(int(loading_config.id), loading_players)


@rpc("authority", "call_remote", "reliable")
func _rpc_loading_state(match_id: int, rows: Dictionary) -> void:
	if in_match and int(loading_config.get("id", -1)) == match_id:
		loading_players = rows.duplicate(true)
		loading_changed.emit()


func notify_world_ready() -> void:
	report_loading(int(loading_config.get("id", -1)), 1.0, "Ready")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_world_ready(match_id: int) -> void:
	if is_host():
		_accept_loading(multiplayer.get_remote_sender_id(), match_id, 1.0, "Ready", "")


func all_peers_ready() -> bool:
	if not _ready_peers.has(1):
		return false
	for pid in loading_players:
		if bool(loading_config.get("online", false)) and pid > 1 and not bool(loading_players[pid].disconnected) and not _ready_peers.has(pid):
			return false
	return true


func return_to_lobby() -> void:
	if not is_host():
		return
	if online:
		_rpc_return_to_lobby.rpc()
	_rpc_return_to_lobby()
	if uses_random_draft(settings.map):
		_redeal_champion_cards()
		_broadcast_lobby()


@rpc("authority", "call_remote", "reliable")
func _rpc_return_to_lobby() -> void:
	in_match = false
	world = null
	loading_config.clear()
	loading_players.clear()
	_ready_peers.clear()
	_build_items()
	back_to_lobby.emit()
	lobby_changed.emit()


# --------------------------------------------------------------- settings ---

func apply_audio_settings() -> void:
	for entry in [["Master", "master_volume"], ["SFX", "sfx_volume"],
			["Pings", "ping_volume"], ["Announcements", "announcement_volume"]]:
		var index := AudioServer.get_bus_index(entry[0])
		if index < 0:
			index = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(index, entry[0])
			AudioServer.set_bus_send(index, "Master")
		var volume := clampf(float(prefs[entry[1]]), 0.0, 1.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(index, volume <= 0.0 or (entry[0] == "Master" and bool(prefs.audio_muted)))
	if is_instance_valid(world):
		world._set_muffle(world.slowmo)


var _saved_keys := {}


func load_settings(path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		player_name = str(cfg.get_value("player", "name", player_name))
		last_ip = str(cfg.get_value("net", "ip", last_ip))
		port = int(cfg.get_value("net", "port", port))
		settings.map = str(cfg.get_value("lobby", "map", settings.map))
		for k in prefs:
			var v = cfg.get_value("prefs", k, prefs[k])
			if typeof(v) == typeof(prefs[k]) or (prefs[k] is float and v is int):
				prefs[k] = v
		_load_display_preferences(cfg)
		if cfg.has_section("keys"):
			for k in cfg.get_section_keys("keys"):
				_saved_keys[k] = str(cfg.get_value("keys", k, ""))
	if cmdline.has("auto"):
		prefs.camera_locked = true


func _load_display_preferences(cfg: ConfigFile) -> void:
	var mode = cfg.get_value("prefs", "window_mode", "")
	if not mode is String or not mode in WINDOW_MODES:
		mode = "borderless" if bool(prefs.fullscreen) else "windowed"
	prefs.window_mode = mode
	prefs.fullscreen = mode != "windowed"
	if not prefs.fullscreen_mode in ["borderless", "exclusive"]:
		prefs.fullscreen_mode = "borderless"
	if prefs.fullscreen:
		prefs.fullscreen_mode = mode
	if not prefs.fps_limit in FPS_LIMITS:
		prefs.fps_limit = 0


func save_settings(path: String = SETTINGS_PATH) -> void:
	if cmdline.has("auto"):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("net", "ip", last_ip)
	cfg.set_value("net", "port", port)
	cfg.set_value("lobby", "map", settings.map)
	for k in prefs:
		cfg.set_value("prefs", k, prefs[k])
	var keys := Controls.bindings()
	for k in keys:
		cfg.set_value("keys", k, keys[k])
	var err := cfg.save(path)
	if err != OK:
		push_error("[settings] Failed to save settings to %s (error %d)" % [path, err])
