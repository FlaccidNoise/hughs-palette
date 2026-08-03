extends Node

## Headless assertions for the M1 SaveManager work: profile round-trip,
## corrupt-primary→backup fallback, suspend single-use consume, and the
## KeybindManager per-device-class merge fix.
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_save_system.tscn
## Exit code is the failure count clamped to 1.
##
## Covers docs/save-and-settings.md §1 (save system), §1.6 (versioning,
## checksum), §2 (mid-run suspend), and the KeybindManager merge fix
## (§3.3 blocker).
##
## Integration test: it writes real files under user://. Every managed path
## is snapshotted before the run and restored after (test-standards.md:
## "integration tests must clean up after themselves"), so this never
## clobbers a developer's real save.

const PROFILE_PATH := "user://profile.json"
const SETTINGS_PATH := "user://settings.cfg"
const RUN_SUSPEND_PATH := "user://run_suspend.save"
const KEYBIND_PATH := "user://keybindings.cfg"
const MANAGED_PATHS := [PROFILE_PATH, SETTINGS_PATH, RUN_SUSPEND_PATH, KEYBIND_PATH]

var _failures := 0
var _checks := 0
var _backup: Dictionary = {}


func _ready() -> void:
	_snapshot_user_files()

	_test_profile_round_trip()
	_test_profile_corrupt_primary_falls_back_to_backup()
	_test_suspend_snapshot_is_single_use()
	_test_keybind_merge_preserves_new_pad_defaults_under_old_save()

	_restore_user_files()

	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Profile ------------------------------------------------------------


func _test_profile_round_trip() -> void:
	# Arrange
	SaveManager.reset_profile()
	SaveManager.set_color_balance(742)
	SaveManager.unlock_spell("red_t1_splat_shot")
	SaveManager.set_stat_rank("max_hp", 3)
	SaveManager.set_boss_first_clear("megablob")
	SaveManager.set_boss_best_kill_seconds("megablob", 84.2)
	SaveManager.set_danger_selected(2)
	SaveManager.set_last_loadout(["a", "b", "c", "d"])
	SaveManager.mark_onboarding_prompt_seen("dash_hint")
	SaveManager.increment_statistic("restorations", 214)
	SaveManager.increment_statistic_tally("casts_by_spell", "red_t1_splat_shot", 5)

	# Act
	var wrote := SaveManager.save_profile()
	SaveManager._load_profile()  # force a fresh read, discarding the in-memory copy

	# Assert
	_check(wrote, "save_profile reports success")
	_check(FileAccess.file_exists(PROFILE_PATH), "profile.json exists on disk after save")
	_check(SaveManager.get_color_balance() == 742, "color_balance round-trips (%d)" % SaveManager.get_color_balance())
	_check(SaveManager.is_spell_unlocked("red_t1_splat_shot"), "unlocked_spells round-trips")
	_check(SaveManager.get_stat_rank("max_hp") == 3, "stat_ranks round-trips")
	_check(SaveManager.has_boss_first_clear("megablob"), "boss_ladder first_clears round-trips")
	_check(is_equal_approx(SaveManager.get_boss_best_kill_seconds("megablob"), 84.2), "boss_ladder best_kill_seconds round-trips")
	_check(SaveManager.get_danger_selected() == 2, "danger_selected round-trips")
	_check(SaveManager.get_last_loadout() == ["a", "b", "c", "d"], "last_loadout round-trips")
	_check(SaveManager.has_seen_onboarding_prompt("dash_hint"), "onboarding_prompts_seen round-trips")
	_check(SaveManager.get_statistic("restorations") == 214.0, "statistics round-trips")
	_check(SaveManager.get_statistic_tally("casts_by_spell", "red_t1_splat_shot") == 5, "statistic tally round-trips")
	_check(not SaveManager.was_profile_loaded_from_backup(), "a clean load did not fall back to the backup")
	_check(not SaveManager.is_profile_read_only(), "a current-version load is writable")


func _test_profile_corrupt_primary_falls_back_to_backup() -> void:
	# Arrange: two successive saves put a known value in .bak and a
	# different known value in the primary.
	SaveManager.reset_profile()
	SaveManager.set_color_balance(111)
	SaveManager.save_profile()
	SaveManager.set_color_balance(222)
	SaveManager.save_profile()

	# Act: truncate/corrupt the primary directly, bypassing SaveManager.
	var corrupt_file := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	corrupt_file.store_string("{not valid json")
	corrupt_file.close()
	SaveManager._load_profile()

	# Assert
	_check(SaveManager.get_color_balance() == 111, "a corrupt primary falls back to the .bak value (%d)" % SaveManager.get_color_balance())
	_check(SaveManager.was_profile_loaded_from_backup(), "was_profile_loaded_from_backup reports the fallback")


# --- Suspend --------------------------------------------------------------


func _test_suspend_snapshot_is_single_use() -> void:
	# Arrange
	if FileAccess.file_exists(RUN_SUSPEND_PATH):
		DirAccess.remove_absolute(RUN_SUSPEND_PATH)
	PaintManager.clear_all()
	PaintManager.stamp(Vector3(3.0, 0.0, 0.0), Color.RED, 1.5, PaintManager.PaintColor.RED)
	var expected_grid := PaintManager.grid_to_bytes()
	var state := {"resume_wave": 7, "player": {"hp": 64.0}}

	# Act
	var wrote := SaveManager.save_run_snapshot(state)
	var had_snapshot_after_save := SaveManager.has_run_snapshot()
	var consumed := SaveManager.consume_run_snapshot()
	var has_snapshot_after_consume := SaveManager.has_run_snapshot()
	var second_consume := SaveManager.consume_run_snapshot()

	# Assert
	_check(wrote, "save_run_snapshot reports success")
	_check(had_snapshot_after_save, "has_run_snapshot is true after a save")
	_check(consumed.get("resume_wave", -1) == 7, "consume_run_snapshot returns caller state (resume_wave)")
	_check(consumed.get("player", {}).get("hp", -1.0) == 64.0, "consume_run_snapshot returns nested caller state")
	_check(consumed.get("paint_grid", PackedByteArray()) == expected_grid, "consume_run_snapshot includes the paint grid")
	_check(not has_snapshot_after_consume, "the snapshot file is gone after one consume")
	_check(second_consume.is_empty(), "a second consume returns empty — the slot is single-use")


# --- KeybindManager merge fix -----------------------------------------------


func _test_keybind_merge_preserves_new_pad_defaults_under_old_save() -> void:
	# Arrange: an old (CONFIG_VERSION 1) save that only ever recorded a
	# keyboard rebind for "dash" — as if it predated dash getting a pad
	# default, or the old buggy load already stripped the pad class this
	# session and it got re-saved without it.
	InputMap.load_from_project_settings()
	var old_config := ConfigFile.new()
	old_config.set_value("meta", "version", 1)
	old_config.set_value("keybindings", "dash", {
		"events": [{"type": "key", "physical_keycode": KEY_ENTER}],
		"deadzone": 0.5,
	})
	var write_err := old_config.save(KEYBIND_PATH)
	_check(write_err == OK, "synthetic v1 keybindings.cfg wrote to disk")

	# Act
	KeybindManager._load_and_apply()

	# Assert: the saved kb rebind applied, and the project's pad default —
	# absent from the old save — survived instead of being erased.
	_check(_dash_has_key(KEY_ENTER), "the saved keyboard rebind for dash applied")
	_check(_dash_has_pad_button(JOY_BUTTON_A), "the project's pad default for dash survived merging an old kb-only save")

	var migrated := ConfigFile.new()
	migrated.load(KEYBIND_PATH)
	var new_version: int = migrated.get_value("meta", "version", -1)
	_check(
		new_version == KeybindManager.CONFIG_VERSION,
		"the v1 save was migrated to CONFIG_VERSION %d on load (got %d)" % [KeybindManager.CONFIG_VERSION, new_version]
	)

	InputMap.load_from_project_settings()


func _dash_has_key(code: int) -> bool:
	for event: InputEvent in InputMap.action_get_events("dash"):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == code:
			return true
	return false


func _dash_has_pad_button(button: int) -> bool:
	for event: InputEvent in InputMap.action_get_events("dash"):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


# --- Harness: preserve/restore whatever the dev machine already has --------


func _snapshot_user_files() -> void:
	for path in MANAGED_PATHS:
		for suffix in ["", ".bak"]:
			var p: String = path + suffix
			_backup[p] = FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else null


func _restore_user_files() -> void:
	for path in _backup:
		if _backup[path] == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_backup[path])
			f.close()

	# Sweep any .tmp / .corrupt.* artifacts the test run may have produced.
	var dir := DirAccess.open("user://")
	if dir:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir() and (name.ends_with(".tmp") or ".corrupt." in name):
				DirAccess.remove_absolute("user://" + name)
			name = dir.get_next()
		dir.list_dir_end()


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if passed:
		print("  ok   %s" % label)
	else:
		_failures += 1
		print("  FAIL %s" % label)
