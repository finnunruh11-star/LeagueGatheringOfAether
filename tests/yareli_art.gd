extends Node
## Checks Yareli's art against what the game expects (clips, forms, sockets, sounds, icons) without playing a match:
##   godot --headless --path . res://tests/yareli_art.tscn
## Prints one line per problem and "[yareli_art] PASS" or "FAIL". Used while the art is being made, and by the
## full suite (tests/yareli.tscn) once it is complete.

const FOOT := ["idle", "run", "attack", "cast_q", "cast_w", "cast_e", "cast_r", "dismount", "board_break", "death", "recall"]
const RIDE := ["idle", "run", "accel", "brake", "bank_l", "bank_r", "drift_l", "drift_r", "attack", "cast_q", "cast_w", "cast_e",
	"cast_r", "death", "recall"]
const GLIDE := ["idle", "run", "accel", "brake", "bank_l", "bank_r", "drift_l", "drift_r"]
const MOVING := {"": ["dismount", "board_break"], "mounted": ["attack", "cast_q", "cast_w", "cast_e", "cast_r"]}
const SOCKETS := ["muzzle", "muzzle_l", "muzzle_r", "chest", "head", "bubble", "board", "board_nose", "board_tail"]
# Sockets the 16-direction sheets add; the effect layer falls back without them, so they are only noted.
const SOCKETS_NEW := ["hand_l", "hand_r", "eyes", "vent_l", "vent_r", "feet"]
const SOUNDS := ["shot_1", "shot_2", "hit", "toxo_shot_1", "toxo_shot_2", "toxo_hit", "ricochet", "overdrive_on", "overdrive_off",
	"charge_ready", "mount", "dismount", "board_break", "board_hit", "board_heal", "board_accel", "board_carve", "board_glide",
	"board_stop", "bubble_cast", "bubble_hover", "bubble_lock", "bubble_hit", "bubble_pop", "guardian", "flow_on", "riptide_cast",
	"riptide_warn", "riptide_pull", "riptide_burst", "death", "spawn"]
const ICONS := ["passive", "q", "w", "w_dismount", "e", "r"]

var problems := 0


func bad(message: String) -> void:
	problems += 1
	print("[yareli_art] ", message)


func _ready() -> void:
	await get_tree().process_frame
	var def = Game.characters.get("yareli")
	if not (def is Dictionary):
		bad("the character did not load")
		_finish()
		return
	for e in Game.content_errors:
		if str(e).to_lower().contains("yareli"):
			bad("content error: " + str(e))
	var info = def.get("sprite")
	if not (info is Dictionary):
		bad("no sprite (characters/yareli/sprite.json)")
	else:
		_check_sprite(info)
	var files: Dictionary = def.pack.files
	for s in SOUNDS:
		if not files.has("sfx/%s.wav" % s):
			bad("missing sound sfx/%s.wav" % s)
	for i in ICONS:
		if not files.has("icons/%s.svg" % i):
			bad("missing icon icons/%s.svg" % i)
	if def.get("portrait") == null:
		bad("missing portrait.png")
	var total := 0
	for f in files:
		total += (files[f] as PackedByteArray).size()
	print("[yareli_art] pack: %d files, %.1f MB" % [files.size(), total / 1048576.0])
	_finish()


func _check_sprite(info: Dictionary) -> void:
	if not (int(info.dirs) in [8, 16]):
		bad("the sprite needs 16 directions (or the old 8; has %d)" % int(info.dirs))
	elif int(info.dirs) == 8:
		print("[yareli_art] note: 8 directions (the old sheets; the new ones have 16)")
	var forms: Dictionary = info.get("forms", {})
	if not forms.has("mounted"):
		bad("the sprite has no \"mounted\" form")
	var sets := {"": info.clips, "mounted": forms.get("mounted", {}).get("clips", {})}
	for form in sets:
		var clips: Dictionary = sets[form]
		var label: String = "on foot" if form == "" else "mounted"
		for k in (FOOT if form == "" else RIDE):
			if not clips.has(k):
				bad("%s: missing clip \"%s\"" % [label, k])
				continue
			if form == "mounted" and is_same(clips[k], info.clips.get(k)):
				bad("mounted: clip \"%s\" is the on-foot one (the form must bring its own)" % k)
				continue
			var list: Array = clips[k]
			for i in list.size():
				var c: Dictionary = list[i]
				var key: String = k if i == 0 else "%s#%d" % [k, i]
				if (c.get("sockets", {}) as Dictionary).is_empty():
					bad("%s: clip \"%s\" has no socket data" % [label, key])
				if k in MOVING[form] and not bool(c.get("while_moving", false)):
					bad("%s: clip \"%s\" needs \"while_moving\": true" % [label, key])
				if k == "attack" and int(c.hit) < 0:
					bad("%s: clip \"%s\" needs a \"hit\" frame" % [label, key])
		if form == "" and clips.has("attack") and (clips.attack as Array).size() != 2:
			bad("on foot: \"attack\" needs 2 variants (right pistol, left pistol), has %d" % (clips.attack as Array).size())
		if form == "mounted" and clips.has("attack") and (clips.attack as Array).size() != 9:
			bad("mounted: \"attack\" needs 9 variants (see the contract), has %d" % (clips.attack as Array).size())
		if form == "mounted":
			# The game keeps one phase across the glide clips: they must all have the same number of frames.
			var glide_frames := -1
			for k in GLIDE:
				if not clips.has(k):
					continue
				if glide_frames < 0:
					glide_frames = int(clips[k][0].frames)
				elif int(clips[k][0].frames) != glide_frames:
					bad("mounted: \"%s\" has %d frames, every glide clip needs %d (like \"%s\")" % [k, int(clips[k][0].frames), glide_frames, GLIDE[0]])
			if clips.has("cast_w") and int(clips.cast_w[0].hit) >= 0:
				bad("mounted: \"cast_w\" (the landing) must not have a \"hit\" frame")
	for name in SOCKETS:
		if not (info.get("socket_index", {}) as Dictionary).has(name):
			bad("sockets.json has no socket \"%s\"" % name)
	if int(info.dirs) == 16:
		for name in SOCKETS_NEW:
			if not (info.get("socket_index", {}) as Dictionary).has(name):
				bad("sockets.json has no socket \"%s\" (the 16-direction sheets bring it)" % name)
	if forms.has("mounted") and is_equal_approx(float(forms.mounted.top), float(info.top)):
		print("[yareli_art] note: the mounted form has the same \"top\" as on foot (health bar height while riding)")


func _finish() -> void:
	print("[yareli_art] ", "PASS" if problems == 0 else "FAIL (%d problems)" % problems)
	get_tree().quit(int(problems > 0))
