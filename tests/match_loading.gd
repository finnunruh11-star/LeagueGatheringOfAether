extends Node

var failed := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[match_loading] " + message)


func _ready() -> void:
	var deferred := 0
	for def in Game.characters.values():
		UiKit.placeholder(def)
		for rec in def.sheets.values():
			check(int(rec.state) == Content.SHEET_IDLE, "lobby previews never decode gameplay sheets")
			if rec.has("file_size") and int(rec.file_size) > 8192:
				deferred += 1
				check(rec.bytes.size() <= 8192, "startup retains only image headers, not full gameplay files")
	check(deferred > 0 and Content._compact_jobs.is_empty() and Content._sheet_queue.is_empty() and Game.world == null,
		"startup does not construct a world, queue sprites or compress all champions")
	check(not ResourceLoader.has_cached("res://assets/structures/treeline_sentinel.svg"),
		"Treeline's turret artwork is not loaded at lobby startup")
	var cancelled_swap := {"img": null, "size": Vector2i.ONE, "discard": true, "swap": true,
		"state": Content.SHEET_DECODING}
	Content._finish_sheet(cancelled_swap, false)
	check(int(cancelled_swap.state) == Content.SHEET_LOADED,
		"cancelling a compact texture exchange preserves the already loaded texture")
	test_barrier()
	test_loading_cards()
	Game.leave()
	Game.cmdline = {"auto": "practice", "map": "twisted_treeline", "char": "sion", "compact": "1"}
	add_child(load("res://scenes/main.tscn").instantiate())
	var cancelled: World = Game.world
	Game.return_to_lobby()
	await get_tree().process_frame
	check(cancelled.closing and not Game.in_match and Game.world == null,
		"cancelling before deferred startup cannot resurrect the old match")
	Game.start_match()
	cancelled = Game.world
	var deadline := Time.get_ticks_msec() + 5000
	while (cancelled.map == null or not cancelled.map.get_children().any(func(child): return child is MapArt)) \
			and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	check(not cancelled.loaded, "active preparation is still behind the barrier")
	Game.return_to_lobby()
	await get_tree().process_frame
	check(cancelled.closing and not Game.in_match and Game.world == null,
		"cancelling active preparation stops its worker and does not mark a later match ready")
	if DisplayServer.get_name() != "headless":
		Game.start_match()
		deadline = Time.get_ticks_msec() + 30000
		while str(Game.loading_players[1].stage) != "Warming champion, minion and effect rendering" \
				and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		check(str(Game.loading_players[1].stage) == "Warming champion, minion and effect rendering",
			"native cancellation test reaches render warmup")
		Game.return_to_lobby()
		await get_tree().process_frame
		await get_tree().process_frame
		check(not Game.in_match and Game.world == null,
			"cancelling render warmup cannot release readiness or leave a live world")
	Game.start_match()
	var world := await TestMatch.ready(self)
	if world == null: return
	check(world.loaded and Game.loading_players[1].progress == 1.0, "practice starts only after local preparation reaches ready")
	check(DisplayServer.get_name() == "headless" or world.render_warmed,
		"native rendering is warmed before the loading barrier releases")
	check(world.champions.size() == world.config.players.size(),
		"render-only warmup champions never enter the live match registry")
	check(ResourceLoader.has_cached("res://assets/structures/treeline_sentinel.svg"),
		"selected Treeline turret artwork is prepared before the match starts")
	check(Game.characters.sion.sheets.values().all(func(rec): return int(rec.state) == Content.SHEET_LOADED),
		"all selected gameplay sheets are actually decoded before the match starts")
	check(world.map.data.visual_theme == "haunted" and world.map.ground.get_luminance() < world.map.lane_color.get_luminance(),
		"haunted Treeline retains readable lane contrast")
	var unselected := 0
	for id in Game.characters:
		if id == "sion": continue
		unselected += Game.characters[id].pack.get("deferred", {}).size()
	check(unselected > 0, "starting a match leaves unselected gameplay assets deferred")
	world.local_champion.dead = true
	world.hud._update_effects(1.0, world.local_champion)
	check(world.hud.desat.visible, "the death screen actually activates before returning")
	world.shutdown()
	check(not world.hud.desat.visible and is_zero_approx(float(world.hud.desat.material.get_shader_parameter("amount"))),
		"returning while dead clears the independent grayscale shader layer immediately")
	print("[match_loading] ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func test_barrier() -> void:
	Game.in_match = true
	Game.begin_loading({"id": 910, "online": true, "players": {
		1: {"bot": false}, 2: {"bot": false}, -1: {"bot": true}}})
	Game._accept_loading(1, 910, 0.98, "Rendering", "")
	Game._accept_loading(2, 910, 1.0, "Ready", "")
	check(not Game.all_peers_ready(), "host must finish loading too")
	Game._accept_loading(1, 909, 1.0, "Stale", "")
	check(not Game.all_peers_ready(), "old-match readiness is ignored")
	Game._accept_loading(1, 910, 1.0, "Ready", "")
	check(Game.all_peers_ready(), "bots require no independent client and all connected humans release the barrier")
	Game._accept_loading(2, 910, 1.0, "Failed", "Missing artwork")
	check(not Game.all_peers_ready(), "a loading error never counts as ready")
	Game._accept_loading(2, 910, 1.0, "Late ready message", "")
	check(not Game.all_peers_ready(), "a later message cannot clear a failed loader without returning to select")
	var paused := World.new()
	paused.loaded = true
	paused._simulate(30.0)
	check(not paused.started and paused.time == 0.0, "slow or failed players cannot trigger a timeout start")
	paused.free()
	Game.loading_players[2].disconnected = true
	check(Game.all_peers_ready(), "a disconnected guest no longer blocks the remaining players")
	Game.begin_loading({"id": 911, "online": false, "players": {1: {"bot": false}}})
	Game._accept_loading(1, 910, 1.0, "Old cancelled match", "")
	check(not Game.all_peers_ready(), "returning to select invalidates previous ready messages")


func test_loading_cards() -> void:
	var page := Runes.preset("assassin")
	page.major[3] = 8134
	Game.loading_config = {"map_data": {"name": "Loadout test"}, "players": {
		1: {"name": "A full player name that exceeds a narrow card", "team": 0, "character": "sion",
			"summoners": ["ghost", "ignite"], "runes": page},
		-1: {"name": "Bot", "team": 1, "character": "g", "bot": true, "runes": Game.default_runes("g")}}}
	Game.loading_players = {1: {"progress": 0.5, "stage": "Preparing selected sheets", "error": ""}}
	var loader = load("res://scripts/ui/match_loading.gd").new()
	var preview_world := World.new()
	loader.world = preview_world
	add_child(loader)
	check(loader.rows[1].name.tooltip_text == Game.loading_config.players[1].name,
		"loading preserves full player names even when the card label clips")
	check(loader.rows[1].runes.get_child_count() == 9 and loader.rows[-1].runes.get_child_count() == 9,
		"human and bot loading cards show every selected rune and shard")
	check(loader.rows[1].runes.get_child(3).tooltip_text.contains("Ingenious Hunter")
		and loader.rows[1].runes.get_child(3).tooltip_text.contains("Patch"),
		"loading rune hover resolves historical choices and their detailed patch text")
	check(loader.rows[1].spells.get_child_count() == 2 and loader.rows[1].spells.get_child(0).tooltip_text.begins_with("Ghost"),
		"loading exposes the selected summoner spells and descriptions")
	check(loader.rows[-1].bar.value == 50.0, "expanded bot cards still follow host preparation progress")
	check(Content._sheet_queue.is_empty() and Content._compact_jobs.is_empty(),
		"loading-card rune icons and spell previews do not decode gameplay sheets")
	loader.free()
	preview_world.free()
