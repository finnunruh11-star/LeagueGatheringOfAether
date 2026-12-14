extends Node

var failed := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[display_settings] " + message)


func _ready() -> void:
	# All preference writes are suppressed during this fixture.
	Game.cmdline["auto"] = "true"
	var cfg := ConfigFile.new()
	Game.prefs.fullscreen = true
	Game.prefs.fullscreen_mode = "borderless"
	Game._load_display_preferences(cfg)
	check(Game.prefs.window_mode == "borderless" and Game.prefs.fullscreen,
		"legacy fullscreen migrates to borderless")
	Game.prefs.fullscreen = false
	Game._load_display_preferences(cfg)
	check(Game.prefs.window_mode == "windowed" and not Game.prefs.fullscreen,
		"legacy windowed setting migrates to windowed")
	cfg.set_value("prefs", "window_mode", "exclusive")
	Game._load_display_preferences(cfg)
	check(Game.prefs.window_mode == "exclusive" and Game.prefs.fullscreen
		and Game.prefs.fullscreen_mode == "exclusive", "new mode wins over the legacy flag")
	cfg.set_value("prefs", "window_mode", "invalid")
	Game.prefs.fullscreen = false
	Game.prefs.fullscreen_mode = "invalid"
	Game.prefs.fps_limit = -42
	Game._load_display_preferences(cfg)
	check(Game.prefs.window_mode == "windowed" and Game.prefs.fullscreen_mode == "borderless"
		and Game.prefs.fps_limit == 0, "invalid preferences fall back safely")

	var menu := SettingsMenu.new()
	add_child(menu)
	var option: OptionButton = menu._controls["window_mode"]
	Game.set_window_mode("exclusive")
	check(option.selected == 2 and Game.prefs.fullscreen, "external mode changes refresh the menu")
	Game.set_fullscreen(false)
	check(option.selected == 0 and not Game.prefs.fullscreen, "toggle exits fullscreen")
	Game.set_fullscreen(true)
	check(option.selected == 2 and Game.prefs.window_mode == "exclusive",
		"toggle restores the last fullscreen type")
	option.item_selected.emit(1)
	check(Game.prefs.window_mode == "borderless" and Game.prefs.fullscreen_mode == "borderless",
		"menu choice updates the mode and its legacy flag")
	var key := InputEventKey.new()
	key.keycode = KEY_F11
	key.pressed = true
	Game._input(key)
	check(Game.prefs.window_mode == "windowed" and option.selected == 0, "F11 exits fullscreen and refreshes the menu")
	key.keycode = KEY_ENTER
	key.alt_pressed = true
	Game._input(key)
	check(Game.prefs.window_mode == "borderless" and option.selected == 1, "Alt+Enter restores the selected fullscreen mode")
	var fps: OptionButton = menu._controls["fps_limit"]
	fps.item_selected.emit(3)
	check(Game.prefs.fps_limit == 120, "FPS option stores an integer")
	var serialized := ConfigFile.new()
	for pref in ["window_mode", "fullscreen_mode", "fullscreen", "fps_limit", "vsync"]:
		serialized.set_value("prefs", pref, Game.prefs[pref])
	var parsed := ConfigFile.new()
	check(parsed.parse(serialized.encode_to_text()) == OK and parsed.get_value("prefs", "fps_limit") == 120
		and parsed.get_value("prefs", "window_mode") == "borderless", "display preferences round-trip through ConfigFile")
	var test_path := str(Game.cmdline.get("display-test-settings", ""))
	if not test_path.is_empty():
		check(not FileAccess.file_exists(test_path), "isolated test settings path must not already exist")
		if not FileAccess.file_exists(test_path):
			Game.set_window_mode("exclusive")
			Game.set_fullscreen(false)
			Game.prefs.vsync = false
			Game.prefs.fps_limit = 144
			Game.cmdline.erase("auto")
			Game.save_settings(test_path)
			Game.cmdline["auto"] = "true"
			Game.prefs.fullscreen_mode = "borderless"
			Game.prefs.vsync = true
			Game.prefs.fps_limit = 0
			Game.load_settings(test_path)
			check(Game.prefs.window_mode == "windowed" and not Game.prefs.fullscreen
				and Game.prefs.fullscreen_mode == "exclusive" and not Game.prefs.vsync
				and Game.prefs.fps_limit == 144, "display settings survive actual save and load")
			var legacy := ConfigFile.new()
			legacy.set_value("prefs", "fullscreen", true)
			check(legacy.save(test_path) == OK, "legacy settings fixture saves")
			Game.load_settings(test_path)
			check(Game.prefs.window_mode == "borderless" and Game.prefs.fullscreen_mode == "borderless",
				"actual loading migrates legacy fullscreen to borderless")
			check(DirAccess.remove_absolute(test_path) == OK, "isolated test settings are removed")

	if DisplayServer.get_name() != "headless":
		for entry in [["windowed", DisplayServer.WINDOW_MODE_WINDOWED],
				["borderless", DisplayServer.WINDOW_MODE_FULLSCREEN],
				["exclusive", DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN],
				["windowed", DisplayServer.WINDOW_MODE_WINDOWED]]:
			Game.set_window_mode(entry[0])
			await get_tree().process_frame
			check(DisplayServer.window_get_mode() == entry[1], "native transition to " + entry[0])
		Game.prefs.vsync = false
		Game.prefs.fps_limit = 120
		Game.apply_display_settings()
		check(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED and Engine.max_fps == 120,
			"native VSync and frame limit apply")
		Game.prefs.vsync = true
		Game.prefs.fps_limit = 0
		Game.apply_display_settings()
		check(DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_ENABLED and Engine.max_fps == 0,
			"native VSync and unlimited frame rate restore")
	else:
		var before := Engine.max_fps
		Game.apply_display_settings()
		Game._sync_fullscreen_mouse()
		check(Engine.max_fps == before, "headless display settings are a no-op")
	print("display_settings: " + ("FAIL" if failed else "PASS"))
	get_tree().quit(1 if failed else 0)
