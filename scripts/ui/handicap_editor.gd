class_name HandicapEditor
extends ConfirmationDialog

var values := {}


func open(player_name: String, initial: Dictionary, save: Callable) -> void:
	title = "Positive bonuses - " + player_name
	theme = UiKit.loadout_theme()
	UiKit.skin_window(self)
	ok_button_text = "Apply bonuses"
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(fields)
	var note := UiKit.label(fields, "Self-chosen advantages. Everyone can see them in the lobby.\nNo balance caps; only extreme, non-finite network values are rejected.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for pair in [["damage_percent", "Damage dealt bonus", true], ["gold_percent", "Gold gained bonus", true],
			["start_gold", "Extra starting gold", false]]:
		_field(fields, pair[0], pair[1], pair[2], float(initial.get(pair[0], 0.0)))
	UiKit.label(fields, "FLAT STAT BONUSES")
	for key in LobbyHandicaps.STATS:
		var info: Array = ItemUI.STAT_NAMES.get(key, [key.capitalize(), false])
		_field(fields, key, info[0], info[1], float(initial.get("stats", {}).get(key, 0.0)))
	UiKit.button(fields, "Reset all bonuses", func():
		for input: SpinBox in values.values():
			input.value = 0.0)
	confirmed.connect(func():
		var chosen := {"stats": {}}
		for key in values:
			var amount: float = values[key].value
			if key in LobbyHandicaps.SCALARS:
				chosen[key] = amount
			elif amount > 0.0:
				var percent: bool = ItemUI.STAT_NAMES.get(key, ["", false])[1]
				chosen.stats[key] = amount / 100.0 if percent else amount
		save.call(LobbyHandicaps.canonical(chosen))
		queue_free())
	canceled.connect(queue_free)
	popup_centered(Vector2i(560, 620))


func _field(parent: Control, key: String, label: String, percent: bool, initial: float) -> void:
	var row := UiKit.row(parent)
	UiKit.label(row, label, 270)
	var input := SpinBox.new()
	input.min_value = 0.0
	input.max_value = LobbyHandicaps.SAFE_MAX
	input.allow_greater = true
	input.step = 0.1 if percent else 1.0
	input.suffix = "%" if percent else ""
	input.value = initial * 100.0 if percent and key not in LobbyHandicaps.SCALARS else initial
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if key == "ability_haste":
		input.tooltip_text = "Flat ability haste, not percent CDR. +500 haste is allowed."
	row.add_child(input)
	values[key] = input
