extends Node3D

## Headless menu-navigation assertions for DevTools input injection
## (docs/devtools.md): the real app flow (scenes/app.tscn) driven only
## through injected events — the same routing a keyboard and mouse use, so
## the menu_screen.gd visibility gate and focus rules apply.
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_devtools_ui.tscn

const APP_SCENE := "res://scenes/app.tscn"
## Frames to let a tap's deferred release land and screens swap.
const SETTLE_FRAMES := 8

var _failures := 0
var _checks := 0
var _app: Node


func _ready() -> void:
	DevTools.enable()
	# A stale suspend snapshot moves initial focus to Resume — clear it for a
	# deterministic menu. profile.restore at the end puts the file back.
	SaveManager.consume_run_snapshot()

	_app = (load(APP_SCENE) as PackedScene).instantiate()
	add_child(_app)
	await _settle()

	await _test_menu_visible_and_focused()
	await _test_key_enter_activates_focused_play()
	await _test_click_back_button_reaches_loadout()
	_test_input_validation_errors()

	DevTools.run("profile.restore")
	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _settle() -> void:
	for _i in SETTLE_FRAMES:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		_failures += 1
		print("  FAIL  %s" % label)


func _ui() -> Dictionary:
	return DevTools.run("state.ui")["data"]


func _button_path(suffix: String) -> String:
	for button in _ui()["buttons"]:
		if String(button["path"]).ends_with(suffix):
			return button["path"]
	return ""


func _test_menu_visible_and_focused() -> void:
	var ui := _ui()
	_check(ui["screens"].has("MainMenu"), "app boots to the main menu")
	_check(not _button_path("PlayButton").is_empty(), "state.ui lists the Play button")
	_check(not String(ui["focused"]).is_empty(), "a control holds focus (pad path alive)")


func _test_key_enter_activates_focused_play() -> void:
	# Act: Enter on the focused Play button — the keyboard path end to end.
	var result := DevTools.run("input.key", {"key": "enter"})
	await _settle()

	# Assert
	var ui := _ui()
	_check(result["ok"], "input.key enter injects")
	_check(
		ui["screens"].has("SpendScreen") and not ui["screens"].has("MainMenu"),
		"Enter on Play swaps the menu for the spend screen"
	)


func _test_click_back_button_reaches_loadout() -> void:
	# Arrange: the spend screen's header Back leads to the loadout picker.
	var back := _button_path("BackButton")
	_check(not back.is_empty(), "spend screen lists its Back button")

	# Act: real mouse pipeline — hover, press, release.
	var result := DevTools.run("input.click", {"node": back})
	await _settle()

	# Assert
	_check(
		result["ok"] and _ui()["screens"].has("LoadoutPicker"),
		"clicking Back lands on the loadout picker"
	)


func _test_input_validation_errors() -> void:
	var action := DevTools.run("input.action", {"name": "no_such_action"})
	_check(
		not action["ok"] and String(action["error"]).contains("InputMap"),
		"unknown action error names InputMap"
	)
	var key := DevTools.run("input.key", {"key": "no_such_key"})
	_check(not key["ok"], "unknown key is refused")
	var click := DevTools.run("input.click", {"node": "/root/Nowhere"})
	_check(
		not click["ok"] and String(click["error"]).contains("state.ui"),
		"bad click path points at state.ui"
	)
