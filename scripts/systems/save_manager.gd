extends Node

## SaveManager — profile.json, settings.cfg, and the single-slot mid-run
## suspend snapshot, all under user:// (custom dir "HughsPalette").
##
## REGISTRATION REQUIRED: Add this script to Project Settings > Autoload as
## "SaveManager". Path: res://scripts/systems/save_manager.gd
##
## Implements: docs/save-and-settings.md §1 (save system) and §2 (mid-run
## suspend). The settings schema covers §3.1-3.5; UI screens wire the actual
## controls to get_setting()/set_setting() later.
##
## One writer serves all three files (§1.3): write `<path>.tmp`, rotate the
## existing file to `<path>.bak`, then rename the tmp into place. Loading
## tries `<path>`, falls back to `<path>.bak`, and falls back to defaults if
## both are missing or fail validation. Nothing auto-saves — callers decide
## when to call save_profile() / save_settings() (§1.4 lists the triggers).


const PROFILE_PATH := "user://profile.json"
const SETTINGS_PATH := "user://settings.cfg"
const RUN_SUSPEND_PATH := "user://run_suspend.save"

const SAVE_VERSION := 1
const RUN_SUSPEND_VERSION := 1
const BUILD_VERSION_FALLBACK := "0.0.0"

const SETTINGS_SECTIONS := ["video", "audio", "input", "accessibility", "game"]

var _profile: Dictionary = {}
var _profile_read_only := false
var _profile_loaded_from_backup := false

var _settings: Dictionary = {}


func _ready() -> void:
	_load_profile()
	_load_settings()


# ---------------------------------------------------------------------------
# Profile — meta-progression (docs/save-and-settings.md §1.2)
# ---------------------------------------------------------------------------


func _default_profile() -> Dictionary:
	return {
		"color_balance": 0,
		# Starters owned from first launch (spell-system-design.md Unlock Rules).
		"unlocked_spells": [
			"red_t1_splat_shot",
			"blue_t1_frost_spray",
			"green_t1_mending_drop",
			"yellow_t1_static_jolt",
		],
		"stat_ranks": {},
		"boss_ladder": {
			"highest_unlocked": "megablob",
			"first_clears": {},
			"best_kill_seconds": {},
		},
		"danger_max_unlocked": 0,
		"danger_selected": 0,
		"last_loadout": [],
		"onboarding_prompts_seen": [],
		"statistics": {},
	}


func _load_profile() -> void:
	var loaded := _load_with_fallback(PROFILE_PATH, _validate_profile_bytes)
	_profile_loaded_from_backup = loaded.from_backup

	if loaded.data == null:
		if FileAccess.file_exists(PROFILE_PATH) or FileAccess.file_exists(PROFILE_PATH + ".bak"):
			_quarantine_corrupt(PROFILE_PATH)
		_profile = _default_profile()
		_profile_read_only = false
		return

	var wrapper: Dictionary = loaded.data
	var version: int = wrapper.get("save_version", 0)
	if version > SAVE_VERSION:
		push_warning(
			"SaveManager: profile.json save_version %s is newer than this build supports (%s) — loading read-only defaults, refusing to overwrite"
			% [version, SAVE_VERSION]
		)
		_profile = _default_profile()
		_profile_read_only = true
		return

	_profile_read_only = false
	_profile = _merge_with_defaults(wrapper.get("payload", {}))


func _validate_profile_bytes(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty():
		return null
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("payload"):
		return null
	_warn_on_checksum_mismatch(parsed)
	return parsed


## The checksum guards against truncated writes, not cheating (§1.6) — a
## mismatch loads anyway and only warns, so a hand-edited save never bricks.
func _warn_on_checksum_mismatch(wrapper: Dictionary) -> void:
	var payload: Dictionary = wrapper.get("payload", {})
	var expected: String = _payload_checksum(payload)
	var stored: String = wrapper.get("checksum", "")
	if stored != "" and stored != expected:
		push_warning("SaveManager: profile.json checksum mismatch (hand-edited save?) — loading anyway")


## JSON has no distinct int type — parsing "3" back out of a file yields a
## float 3.0, so hashing a freshly-built Dictionary and hashing the same
## Dictionary after one save/load round trip does not agree by construction.
## Routing both sides through one JSON parse first reaches JSON's fixed point
## before hashing, so save-time and load-time always compute the same value.
func _payload_checksum(payload: Dictionary) -> String:
	var normalized: Variant = JSON.parse_string(JSON.stringify(payload))
	return JSON.stringify(normalized).sha256_text()


func _merge_with_defaults(payload: Dictionary) -> Dictionary:
	var merged := _default_profile()
	for key in payload:
		merged[key] = payload[key]
	return merged


## Persists the in-memory profile to profile.json. No-op (returns false) when
## the loaded file was a newer save_version than this build supports — the
## spec forbids overwriting a save from a future build (§1.6).
func save_profile() -> bool:
	if _profile_read_only:
		push_warning("SaveManager: profile is read-only (loaded from a newer save_version) — refusing to overwrite profile.json")
		return false

	var checksum: String = _payload_checksum(_profile)
	var wrapper := {
		"save_version": SAVE_VERSION,
		"build_version": ProjectSettings.get_setting("application/config/version", BUILD_VERSION_FALLBACK),
		"last_played_utc": Time.get_datetime_string_from_system(true) + "Z",
		"checksum": checksum,
		"payload": _profile,
	}
	var ok := _atomic_write(PROFILE_PATH, JSON.stringify(wrapper, "\t").to_utf8_buffer())
	if not ok:
		push_warning("SaveManager: failed to write profile.json")
	return ok


## Resets the in-memory profile to defaults and drops the suspend slot (§1.6
## edge case: "Profile reset while a suspend exists" — the run references
## unlocks that no longer exist). Does not touch settings or keybinds. Caller
## still has to call save_profile() to persist the reset.
func reset_profile() -> void:
	_profile = _default_profile()
	_profile_read_only = false
	if FileAccess.file_exists(RUN_SUSPEND_PATH):
		DirAccess.remove_absolute(RUN_SUSPEND_PATH)


func was_profile_loaded_from_backup() -> bool:
	return _profile_loaded_from_backup


func is_profile_read_only() -> bool:
	return _profile_read_only


func get_color_balance() -> int:
	return _profile.get("color_balance", 0)


func set_color_balance(value: int) -> void:
	_profile["color_balance"] = value


func get_unlocked_spells() -> Array:
	return (_profile.get("unlocked_spells", []) as Array).duplicate()


func is_spell_unlocked(spell_id: String) -> bool:
	return spell_id in _profile.get("unlocked_spells", [])


func unlock_spell(spell_id: String) -> void:
	var spells: Array = _profile.get("unlocked_spells", [])
	if spell_id not in spells:
		spells.append(spell_id)
	_profile["unlocked_spells"] = spells


func get_stat_rank(track: String) -> int:
	return (_profile.get("stat_ranks", {}) as Dictionary).get(track, 0)


func set_stat_rank(track: String, rank: int) -> void:
	var ranks: Dictionary = _profile.get("stat_ranks", {})
	ranks[track] = rank
	_profile["stat_ranks"] = ranks


func get_boss_ladder_highest_unlocked() -> String:
	return (_profile.get("boss_ladder", {}) as Dictionary).get("highest_unlocked", "")


func set_boss_ladder_highest_unlocked(boss_id: String) -> void:
	var ladder: Dictionary = _profile.get("boss_ladder", {})
	ladder["highest_unlocked"] = boss_id
	_profile["boss_ladder"] = ladder


func has_boss_first_clear(boss_id: String) -> bool:
	var ladder: Dictionary = _profile.get("boss_ladder", {})
	return (ladder.get("first_clears", {}) as Dictionary).get(boss_id, false)


func set_boss_first_clear(boss_id: String) -> void:
	var ladder: Dictionary = _profile.get("boss_ladder", {})
	var clears: Dictionary = ladder.get("first_clears", {})
	clears[boss_id] = true
	ladder["first_clears"] = clears
	_profile["boss_ladder"] = ladder


func get_boss_best_kill_seconds(boss_id: String) -> float:
	var ladder: Dictionary = _profile.get("boss_ladder", {})
	return (ladder.get("best_kill_seconds", {}) as Dictionary).get(boss_id, 0.0)


func set_boss_best_kill_seconds(boss_id: String, seconds: float) -> void:
	var ladder: Dictionary = _profile.get("boss_ladder", {})
	var bests: Dictionary = ladder.get("best_kill_seconds", {})
	bests[boss_id] = seconds
	ladder["best_kill_seconds"] = bests
	_profile["boss_ladder"] = ladder


func get_danger_max_unlocked() -> int:
	return _profile.get("danger_max_unlocked", 0)


func set_danger_max_unlocked(value: int) -> void:
	_profile["danger_max_unlocked"] = value


func get_danger_selected() -> int:
	return _profile.get("danger_selected", 0)


func set_danger_selected(value: int) -> void:
	_profile["danger_selected"] = value


func get_last_loadout() -> Array:
	return (_profile.get("last_loadout", []) as Array).duplicate()


func set_last_loadout(loadout: Array) -> void:
	_profile["last_loadout"] = loadout.duplicate()


func has_seen_onboarding_prompt(prompt_id: String) -> bool:
	return prompt_id in _profile.get("onboarding_prompts_seen", [])


func mark_onboarding_prompt_seen(prompt_id: String) -> void:
	var seen: Array = _profile.get("onboarding_prompts_seen", [])
	if prompt_id not in seen:
		seen.append(prompt_id)
	_profile["onboarding_prompts_seen"] = seen


## Generic accessor for the open-ended statistics bag (§1.2: lifetime totals,
## personal bests) — the field list is large and caller-defined, so this
## stays keyed rather than growing one getter/setter per stat.
func get_statistic(key: String, default_value: Variant = 0) -> Variant:
	return (_profile.get("statistics", {}) as Dictionary).get(key, default_value)


func set_statistic(key: String, value: Variant) -> void:
	var stats: Dictionary = _profile.get("statistics", {})
	stats[key] = value
	_profile["statistics"] = stats


func increment_statistic(key: String, amount: float = 1.0) -> void:
	set_statistic(key, get_statistic(key, 0) + amount)


## For the nested tally maps (`deaths_by_source`, `casts_by_spell`).
func get_statistic_tally(bucket: String, key: String) -> int:
	var stats: Dictionary = _profile.get("statistics", {})
	var tally: Dictionary = stats.get(bucket, {})
	return tally.get(key, 0)


func increment_statistic_tally(bucket: String, key: String, amount: int = 1) -> void:
	var stats: Dictionary = _profile.get("statistics", {})
	var tally: Dictionary = stats.get(bucket, {})
	tally[key] = tally.get(key, 0) + amount
	stats[bucket] = tally
	_profile["statistics"] = stats


# ---------------------------------------------------------------------------
# Settings — video/audio/input/accessibility/game (§3.1-3.5)
# ---------------------------------------------------------------------------


func _default_settings() -> Dictionary:
	return {
		"video": {
			"display_mode": "borderless_fullscreen",
			"resolution": "native",
			"render_scale": 1.0,
			"vsync": "on",
			"frame_limit": 60,
			"show_fps": false,
		},
		"audio": {
			"master": 80,
			"music": 70,
			"sfx": 85,
			"mute_when_unfocused": true,
		},
		"input": {
			"aim_assist_strength": 60,
		},
		"accessibility": {
			"colorblind_palette": "default",
			"ground_patterns": false,
			"screen_shake": 100,
			"flash_reduction": false,
			"menu_scale": 100,
			"hud_scale": 100,
		},
		"game": {
			"language": "en",
			"contextual_hints": true,
			"pause_on_focus_loss": true,
			"damage_numbers": true,
		},
	}


func _load_settings() -> void:
	_settings = _default_settings()
	var loaded := _load_with_fallback(SETTINGS_PATH, _validate_settings_bytes)
	if loaded.data == null:
		return
	var config: ConfigFile = loaded.data
	for section in SETTINGS_SECTIONS:
		for key in (_settings[section] as Dictionary):
			if config.has_section_key(section, key):
				_settings[section][key] = config.get_value(section, key)


func _validate_settings_bytes(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty():
		return null
	var config := ConfigFile.new()
	if config.parse(bytes.get_string_from_utf8()) != OK:
		return null
	return config


func save_settings() -> bool:
	var config := ConfigFile.new()
	for section in SETTINGS_SECTIONS:
		for key in (_settings[section] as Dictionary):
			config.set_value(section, key, _settings[section][key])
	var ok := _atomic_write(SETTINGS_PATH, config.encode_to_text().to_utf8_buffer())
	if not ok:
		push_warning("SaveManager: failed to write settings.cfg")
	return ok


## Schema-validated generic accessor. The settings menu (§3) is not built
## yet, so this stays one keyed pair rather than ~20 near-identical typed
## wrappers for controls nobody calls; unknown section/key pairs warn and
## return `default_value` rather than silently reading nothing.
func get_setting(section: String, key: String, default_value: Variant = null) -> Variant:
	if not _settings.has(section) or not (_settings[section] as Dictionary).has(key):
		push_warning("SaveManager: get_setting on unknown key %s/%s" % [section, key])
		return default_value
	return _settings[section][key]


func set_setting(section: String, key: String, value: Variant) -> void:
	if not _settings.has(section) or not (_settings[section] as Dictionary).has(key):
		push_warning("SaveManager: set_setting on unknown key %s/%s" % [section, key])
		return
	_settings[section][key] = value


# ---------------------------------------------------------------------------
# Mid-run suspend — one slot (§2)
# ---------------------------------------------------------------------------


## Writes the single-slot suspend snapshot atomically. The caller assembles
## wave/HP/Thanks/level/cards/loadout in `state`; this adds the paint grid
## and the schema version. Excluded from Steam Auto-Cloud by design (§1.5):
## it is local-machine-only, so a large snapshot never triggers a cloud
## conflict dialog — see docs/save-and-settings.md §1.5 and §2.4.
func save_run_snapshot(state: Dictionary) -> bool:
	var snapshot := state.duplicate()
	snapshot["run_suspend_version"] = RUN_SUSPEND_VERSION
	snapshot["paint_grid"] = PaintManager.grid_to_bytes()
	var ok := _atomic_write(RUN_SUSPEND_PATH, var_to_bytes(snapshot))
	if not ok:
		push_warning("SaveManager: failed to write run_suspend.save")
	return ok


func has_run_snapshot() -> bool:
	return FileAccess.file_exists(RUN_SUSPEND_PATH)


## The suspended wave number for the menu's Resume button, WITHOUT consuming
## the snapshot. Returns 0 when no valid snapshot exists.
func peek_run_snapshot_wave() -> int:
	if not FileAccess.file_exists(RUN_SUSPEND_PATH):
		return 0
	var snapshot: Variant = bytes_to_var(FileAccess.get_file_as_bytes(RUN_SUSPEND_PATH))
	if snapshot is Dictionary:
		return int(snapshot.get("wave", 0))
	return 0


## Returns the snapshot and deletes the file — single-use, per §2.5 ("the
## slot is consumed at run end... it is deleted when the run ends"). A
## missing or unparseable snapshot returns an empty Dictionary rather than
## falling back to `.bak`: a corrupt suspend is discarded outright (§2.5
## edge case), not silently resumed from a stale backup wave.
func consume_run_snapshot() -> Dictionary:
	if not FileAccess.file_exists(RUN_SUSPEND_PATH):
		return {}

	var bytes := FileAccess.get_file_as_bytes(RUN_SUSPEND_PATH)
	DirAccess.remove_absolute(RUN_SUSPEND_PATH)

	var parsed: Variant = bytes_to_var(bytes)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveManager: run_suspend.save failed to parse — discarding")
		return {}

	var snapshot: Dictionary = parsed
	if snapshot.get("run_suspend_version", -1) != RUN_SUSPEND_VERSION:
		push_warning("SaveManager: run_suspend.save version mismatch — discarding")
		return {}

	return snapshot


# ---------------------------------------------------------------------------
# Atomic writer / loader (§1.3) — shared by all three files
# ---------------------------------------------------------------------------


## Write sequence per §1.3: `<path>.tmp`, then rotate `<path>` to `<path>.bak`,
## then rename the tmp into place. Steps never rename onto an existing path,
## so at every instant at least one complete file exists on disk, on every
## platform. Returns false and leaves the live file untouched on any failure.
func _atomic_write(path: String, bytes: PackedByteArray) -> bool:
	var tmp_path := path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: cannot open %s for write (%s)" % [tmp_path, error_string(FileAccess.get_open_error())])
		return false

	# Godot 4.4+ returns bool from store_*; check it and get_error() after
	# close (docs/engine-reference/godot/breaking-changes.md).
	var stored_ok := file.store_buffer(bytes)
	var write_err := file.get_error()
	file.close()
	if not stored_ok or write_err != OK:
		push_warning("SaveManager: write to %s failed (%s)" % [tmp_path, error_string(write_err)])
		DirAccess.remove_absolute(tmp_path)
		return false

	var bak_path := path + ".bak"
	if FileAccess.file_exists(bak_path):
		var remove_err := DirAccess.remove_absolute(bak_path)
		if remove_err != OK:
			push_warning("SaveManager: could not remove stale %s (%s)" % [bak_path, error_string(remove_err)])

	if FileAccess.file_exists(path):
		var bak_err := DirAccess.rename_absolute(path, bak_path)
		if bak_err != OK:
			push_warning("SaveManager: could not back up %s (%s) — aborting write" % [path, error_string(bak_err)])
			DirAccess.remove_absolute(tmp_path)
			return false

	var final_err := DirAccess.rename_absolute(tmp_path, path)
	if final_err != OK:
		push_warning("SaveManager: could not finalize %s (%s)" % [path, error_string(final_err)])
		return false

	return true


## Tries `path`, then `path.bak`, returning the first bytes that pass
## `validate`. `validate` takes the raw bytes and returns the parsed value,
## or null if the bytes are missing/corrupt for that format.
func _load_with_fallback(path: String, validate: Callable) -> Dictionary:
	if FileAccess.file_exists(path):
		var parsed: Variant = validate.call(FileAccess.get_file_as_bytes(path))
		if parsed != null:
			return {"data": parsed, "from_backup": false}

	var bak_path := path + ".bak"
	if FileAccess.file_exists(bak_path):
		var parsed: Variant = validate.call(FileAccess.get_file_as_bytes(bak_path))
		if parsed != null:
			push_warning("SaveManager: %s missing or corrupt, restored from backup" % path)
			return {"data": parsed, "from_backup": true}

	return {"data": null, "from_backup": false}


## Both `path` and `path.bak` failed validation. Renames whichever exist to
## `.corrupt.<unix_time>` and keeps them — corrupt player data is never
## deleted (§1.3, §1.6).
func _quarantine_corrupt(path: String) -> void:
	var stamp := int(Time.get_unix_time_from_system())
	for candidate in [path, path + ".bak"]:
		if FileAccess.file_exists(candidate):
			var dest := "%s.corrupt.%d" % [candidate, stamp]
			var err := DirAccess.rename_absolute(candidate, dest)
			if err != OK:
				push_warning("SaveManager: could not quarantine %s (%s)" % [candidate, error_string(err)])
