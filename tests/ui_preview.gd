extends Control

## Visual harness for the M1 UI screens. Headless assertions cannot see layout,
## so this exists to look at.
##
## Interactive:
##   Godot --path . res://tests/ui_preview.tscn
##   1-9 switch screens, R replays the run summary reveal.
##
## Capture every screen to PNG and exit:
##   Godot --path . res://tests/ui_preview.tscn -- shoot /some/output/dir

const SAMPLE := preload("res://tests/ui_sample_data.gd")

const SCREENS: Array[Dictionary] = [
	{"name": "card_select", "scene": "res://scenes/ui/card_select.tscn"},
	{"name": "run_summary_death", "scene": "res://scenes/ui/run_summary.tscn"},
	{"name": "run_summary_victory", "scene": "res://scenes/ui/run_summary.tscn"},
	{"name": "loadout_picker", "scene": "res://scenes/ui/loadout_picker.tscn"},
	{"name": "main_menu", "scene": "res://scenes/ui/main_menu.tscn"},
	{"name": "pause_menu", "scene": "res://scenes/ui/pause_menu.tscn"},
	{"name": "spend_screen", "scene": "res://scenes/ui/spend_screen.tscn"},
	{"name": "settings_panel", "scene": "res://scenes/ui/settings_panel.tscn"},
]

var _host: Control
var _hint: Label
var _current: Control = null
var _current_index: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_host = Control.new()
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_host)

	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override(&"font_color", Color(1, 1, 0.4))
	add_child(_hint)

	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "shoot":
		await _capture_all(args[1])
		get_tree().quit()
		return
	_show(0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.keycode == KEY_R and _current is RunSummaryScreen:
		(_current as RunSummaryScreen).play_reveal()
		return
	var index := key.keycode - KEY_1
	if index >= 0 and index < SCREENS.size():
		_show(index)


func _show(index: int) -> void:
	if _current != null:
		_host.remove_child(_current)
		_current.queue_free()
		_current = null
	get_tree().paused = false

	_current_index = index
	var entry := SCREENS[index]
	_current = (load(entry["scene"]) as PackedScene).instantiate()
	_host.add_child(_current)
	_populate(entry["name"], _current)
	_hint.text = "[%d] %s      1-%d switch screen, R replays the summary reveal" % [
		index + 1, entry["name"], SCREENS.size()]


func _populate(screen_name: String, screen: Control) -> void:
	match screen_name:
		"card_select":
			(screen as CardSelectScreen).populate(SAMPLE.cards(), 1, 1, 6)
		"run_summary_death":
			var death := screen as RunSummaryScreen
			death.populate(SAMPLE.run_summary(RunSummaryData.Variant.DEATH))
			death.play_reveal()
		"run_summary_victory":
			var victory := screen as RunSummaryScreen
			victory.populate(SAMPLE.run_summary(RunSummaryData.Variant.VICTORY))
			victory.play_reveal()
		"loadout_picker":
			(screen as LoadoutPickerScreen).populate(
				SAMPLE.spell_entries(240, SAMPLE.starter_owned()))
		"main_menu":
			var menu := screen as MainMenuScreen
			menu.set_lifetime_restorations(1482)
			menu.set_resume_available(7)
		"pause_menu":
			var pause := screen as PauseMenuScreen
			pause.set_run_status(7, 512.4, 214, 288)
			pause.set_resume_wave(7)
			pause.set_run_active(true)
		"spend_screen":
			(screen as SpendScreen).populate(240,
				SAMPLE.spell_entries(240, SAMPLE.starter_owned()), SAMPLE.stat_ranks())
		"settings_panel":
			(screen as SettingsPanelScreen).populate({})


func _capture_all(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	for index in SCREENS.size():
		_show(index)
		# Counters and fades need a moment to settle before the frame is worth
		# looking at.
		for _i in 20:
			await get_tree().process_frame
		if _current is RunSummaryScreen:
			(_current as RunSummaryScreen).skip_reveal()
			await get_tree().process_frame
		_hint.visible = false
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [out_dir, SCREENS[index]["name"]]
		var error := image.save_png(path)
		print("%s %s" % ["SHOT" if error == OK else "SHOT-FAILED", path])
		_hint.visible = true
