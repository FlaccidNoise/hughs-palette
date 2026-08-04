extends Node3D

## Headless assertions for the DevTools command registry (docs/devtools.md).
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_devtools.tscn
## Runs as a scene because every command reads the autoloads. Exit code is
## the failure count clamped to 1.
##
## The suite calls DevTools.run() in-process — the exact entry point the TCP
## bridge forwards to — so command coverage here is bridge coverage.

const PLAYER_SCENE := "res://scenes/player/player.tscn"

var _failures := 0
var _checks := 0
var _player: CharacterBody3D
var _level_system: LevelSystem
var _seen_hp := -1.0


func _ready() -> void:
	# Deterministic droplet/brush randomness, per the house suite pattern.
	seed(1234)

	_test_disabled_registry_refuses()

	DevTools.enable()

	_player = (load(PLAYER_SCENE) as PackedScene).instantiate()
	add_child(_player)
	_player.global_position = Vector3.ZERO
	_player.set_physics_process(false)

	_level_system = LevelSystem.new()
	add_child(_level_system)
	_level_system.configure(_player)

	_test_help_lists_commands()
	_test_unknown_command_points_at_help()
	_test_enemy_spawn_and_list()
	_test_enemy_kill_enters_restoration()
	_test_player_teleport()
	_test_player_hp_set_emits_signal()
	_test_player_god_blocks_damage()
	_test_grant_thanks()
	_test_grant_levels()
	_test_grant_color_and_profile_restore()
	_test_paint_splat_query_corrupt_erase()
	_test_state_paint_counts_and_clear()
	_test_time_scale()
	_test_state_player_and_app()
	_test_cast_at_resolves_through_cast_context()

	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		_failures += 1
		print("  FAIL  %s" % label)


func _on_hp(current: float, _maximum: float) -> void:
	_seen_hp = current


func _test_disabled_registry_refuses() -> void:
	# Arrange: DevTools boots disabled (no env var in a plain test run).
	# Act
	var result := DevTools.run("help")

	# Assert
	_check(
		not result["ok"] and String(result["error"]).contains("HUGH_DEVTOOLS"),
		"disabled registry refuses and names the enable switch"
	)


func _test_help_lists_commands() -> void:
	var result := DevTools.run("help")
	var commands: Dictionary = result["data"]["commands"]
	_check(result["ok"] and commands.size() >= 25, "help lists the command surface (%d)" % commands.size())
	_check(commands.has("paint.splat") and commands.has("state.wave"), "help includes paint.splat and state.wave")


func _test_unknown_command_points_at_help() -> void:
	var result := DevTools.run("nope.bogus")
	_check(
		not result["ok"] and String(result["error"]).contains("help"),
		"unknown command error points at help"
	)


func _test_enemy_spawn_and_list() -> void:
	# Act: one blob relative to the player (actors drift — rel is the pattern).
	var spawn := DevTools.run("enemy.spawn", {"type": "blob", "rel": [3, 0]})
	var listing := DevTools.run("enemy.list")

	# Assert
	_check(spawn["ok"] and spawn["data"]["spawned"].size() == 1, "enemy.spawn spawns one blob")
	_check(listing["data"]["count"] == 1, "enemy.list sees it")
	var entry: Dictionary = listing["data"]["enemies"][0]
	_check(entry["type"] == "blob" and entry["lifecycle"] == "CORRUPTED", "listed as corrupted blob")

	# Act: three more in one call.
	DevTools.run("enemy.spawn", {"type": "blob", "rel": [-3, 0], "count": 3})
	_check(DevTools.run("enemy.list")["data"]["count"] == 4, "count spawns a batch")


func _test_enemy_kill_enters_restoration() -> void:
	# Act
	var result := DevTools.run("enemy.kill", {"all": true})

	# Assert: kill goes through take_damage, so every enemy leaves CORRUPTED
	# into the restoration lifecycle — never queue_free.
	_check(result["ok"] and result["data"]["killed"] == 4, "enemy.kill all hits every enemy")
	var all_restoring := true
	for entry in DevTools.run("enemy.list")["data"]["enemies"]:
		if entry["lifecycle"] == "CORRUPTED":
			all_restoring = false
	_check(all_restoring, "killed enemies are in the restoration lifecycle")


func _test_player_teleport() -> void:
	var result := DevTools.run("player.teleport", {"pos": [5, 5]})
	_check(
		result["ok"] and _player.global_position.is_equal_approx(Vector3(5, 0, 5)),
		"player.teleport moves the player"
	)


func _test_player_hp_set_emits_signal() -> void:
	# Arrange
	_player.health_changed.connect(_on_hp)
	_seen_hp = -1.0

	# Act
	var result := DevTools.run("player.hp", {"value": 40})

	# Assert: the HUD listens to health_changed — a silent set would desync it.
	_check(result["ok"] and is_equal_approx(_player.hp, 40.0), "player.hp sets HP")
	_check(is_equal_approx(_seen_hp, 40.0), "player.hp emits health_changed")
	_player.health_changed.disconnect(_on_hp)


func _test_player_god_blocks_damage() -> void:
	# Arrange
	DevTools.run("player.god", {"on": true})

	# Act
	_player.take_damage(35.0)

	# Assert
	_check(is_equal_approx(_player.hp, 40.0), "godmode blocks take_damage")
	DevTools.run("player.god", {"on": false})
	_player.take_damage(5.0)
	_check(is_equal_approx(_player.hp, 35.0), "godmode off restores damage")
	DevTools.run("player.hp", {"value": _player.max_hp})


func _test_grant_thanks() -> void:
	var result := DevTools.run("grant.thanks", {"amount": 3})
	_check(
		result["ok"] and _level_system.get_total_thanks() == 3,
		"grant.thanks credits the level system"
	)


func _test_grant_levels() -> void:
	# Arrange
	var before := _level_system.get_level()

	# Act
	var result := DevTools.run("grant.levels", {"count": 2})

	# Assert
	_check(
		result["ok"] and _level_system.get_level() == before + 2,
		"grant.levels grants exactly 2 levels (%d -> %d)" % [before, _level_system.get_level()]
	)


func _test_grant_color_and_profile_restore() -> void:
	# Arrange: DevTools.enable() snapshotted the profile before any cheating.
	var before := SaveManager.get_color_balance()

	# Act
	DevTools.run("grant.color", {"amount": 100})
	var granted := SaveManager.get_color_balance()
	var restore := DevTools.run("profile.restore")

	# Assert
	_check(granted == before + 100, "grant.color adds to the balance")
	_check(
		restore["ok"] and SaveManager.get_color_balance() == before,
		"profile.restore reverts the cheat (%d -> %d)" % [granted, SaveManager.get_color_balance()]
	)


func _test_paint_splat_query_corrupt_erase() -> void:
	var pos := [2, 2]

	# Act + assert each transition through the grid — the gameplay authority.
	DevTools.run("paint.splat", {"pos": pos, "color": "green", "radius": 2.0})
	var painted := DevTools.run("paint.query", {"pos": pos})
	_check(painted["data"]["color"] == "green", "paint.splat writes the logical grid")

	DevTools.run("paint.corrupt", {"pos": pos, "radius": 2.0})
	var corrupted := DevTools.run("paint.query", {"pos": pos})
	_check(
		corrupted["data"]["corrupted"] and corrupted["data"]["color"] == "green",
		"paint.corrupt sets the bit, color survives"
	)

	DevTools.run("paint.erase", {"pos": pos, "radius": 3.0})
	var erased := DevTools.run("paint.query", {"pos": pos})
	_check(erased["data"]["color"] == "none", "paint.erase clears the cell")


func _test_state_paint_counts_and_clear() -> void:
	# Arrange
	DevTools.run("paint.splat", {"pos": [-4, -4], "color": "blue", "radius": 2.0})

	# Act
	var state := DevTools.run("state.paint")

	# Assert
	_check(
		state["data"]["painted_cells"] > 0 and state["data"]["by_color"]["blue"] > 0,
		"state.paint counts painted cells by color"
	)
	DevTools.run("paint.clear")
	_check(
		DevTools.run("state.paint")["data"]["painted_cells"] == 0,
		"paint.clear empties the grid"
	)


func _test_time_scale() -> void:
	var result := DevTools.run("time.scale", {"value": 2.0})
	_check(result["ok"] and is_equal_approx(Engine.time_scale, 2.0), "time.scale sets Engine.time_scale")
	DevTools.run("time.scale", {"value": 1.0})
	_check(is_equal_approx(Engine.time_scale, 1.0), "time.scale resets")


func _test_state_player_and_app() -> void:
	var player_state := DevTools.run("state.player")
	var app_state := DevTools.run("state.app")
	_check(
		player_state["ok"] and player_state["data"].has_all(["pos", "hp", "max_hp", "god", "speed"]),
		"state.player has the observation fields"
	)
	_check(
		app_state["ok"] and app_state["data"]["headless"] and not app_state["data"]["in_run"],
		"state.app reports headless and no active run"
	)


func _test_cast_at_resolves_through_cast_context() -> void:
	# Arrange: slot 1 is Splat Shot (max_range 10) in the canon starter loadout.
	var sm: Node = _player.get_node(^"SkillManager")
	var targeting: Node3D = _player.get_node(^"TargetingSystem")
	var origin: Vector3 = _player.global_position

	# Act + assert: bad slot refused.
	var bad := DevTools.run("cast.at", {"slot": 9, "rel": [1, 0]})
	_check(not bad["ok"] and String(bad["error"]).contains("1-4"), "cast.at refuses a bad slot")

	# Act: cast slot 1 three units east of the player.
	var cast := DevTools.run("cast.at", {"slot": 1, "rel": [3, 0]})

	# Assert: resolved through fill_context — exact target, unit aim, cooldown.
	_check(cast["ok"], "cast.at casts a ready slot")
	var d: Dictionary = cast["data"]
	var target := Vector3(d["target"][0], d["target"][1], d["target"][2])
	_check(target.is_equal_approx(origin + Vector3(3, 0, 0)), "in-range point resolves verbatim")
	var aim := Vector3(d["aim_dir"][0], d["aim_dir"][1], d["aim_dir"][2])
	_check(aim.is_equal_approx(Vector3(1, 0, 0)), "aim_dir points at the target")
	_check(float(d["cooldown"]) > 0.0, "cast.at starts the real cooldown")
	_check(targeting.dev_aim_override == null, "aim override is cleared after the cast")

	# Act + assert: a second cast bounces off that cooldown.
	var blocked := DevTools.run("cast.at", {"slot": 1, "rel": [3, 0]})
	_check(
		not blocked["ok"] and String(blocked["error"]).contains("cooling down"),
		"cast.at refuses a cooling slot with time left"
	)

	# Act: burn the cooldown, aim far beyond Splat Shot's 10-unit range.
	sm.cooldown_timers[0] = 0.0
	var clamped := DevTools.run("cast.at", {"slot": 1, "rel": [50, 0]})

	# Assert: the range clamp pulled the target onto the max_range ring.
	var far := Vector3(clamped["data"]["target"][0], 0.0, clamped["data"]["target"][2])
	_check(
		clamped["ok"] and is_equal_approx(far.distance_to(origin), 10.0),
		"out-of-range point clamps to max_range"
	)
