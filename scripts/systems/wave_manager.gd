extends Node

## Drives the wave → boss → wave game loop.
## Add as a child of the main scene. Call configure() after level is loaded.

signal wave_started(wave_num: int)
signal boss_spawned(boss: Node)
signal boss_defeated
signal wave_completed(wave_num: int)
signal all_waves_completed

enum WaveState { IDLE, SPAWNING, CLEARING, BOSS, VICTORY, NEXT_WAVE }

@export var clear_timeout: float = 5.0  # seconds before force-killing stragglers
@export var victory_pause: float = 3.0  # seconds to collect orbs after boss

var _state: WaveState = WaveState.IDLE
var _state_timer: float = 0.0
var _current_wave: int = 0
var _spawner: Node3D
var _player: Node3D
var _boss: Node = null
var _level_bounds: AABB

var waves := [
	{
		"duration": 120.0,
		"max_enemies": 15,
		"spawn_interval": 3.0,
		"min_interval": 0.8,
		"spawn_acceleration": 0.95,
		"boss_scene": preload("res://scenes/enemies/megablob.tscn"),
	},
	{
		"duration": 120.0,
		"max_enemies": 20,
		"spawn_interval": 2.5,
		"min_interval": 0.6,
		"spawn_acceleration": 0.93,
		"boss_scene": null,  # placeholder for future bosses
	},
]


func configure(spawner: Node3D, player: Node3D, bounds: AABB) -> void:
	_spawner = spawner
	_player = player
	_level_bounds = bounds
	start_wave(0)


func start_wave(wave_index: int) -> void:
	if wave_index >= waves.size():
		all_waves_completed.emit()
		return

	_current_wave = wave_index
	var wave_def: Dictionary = waves[_current_wave]

	# Configure and start spawner
	_spawner.configure(8.0, 12.0, wave_def["max_enemies"], _level_bounds)
	_spawner.initial_spawn_interval = wave_def["spawn_interval"]
	_spawner.min_spawn_interval = wave_def["min_interval"]
	_spawner.spawn_acceleration = wave_def["spawn_acceleration"]
	_spawner.start()

	_state = WaveState.SPAWNING
	_state_timer = wave_def["duration"]
	wave_started.emit(_current_wave + 1)


func get_current_wave() -> int:
	return _current_wave + 1


func get_state() -> WaveState:
	return _state


func get_time_remaining() -> float:
	if _state == WaveState.SPAWNING:
		return maxf(_state_timer, 0.0)
	return 0.0


func _process(delta: float) -> void:
	match _state:
		WaveState.SPAWNING:
			_process_spawning(delta)
		WaveState.CLEARING:
			_process_clearing(delta)
		WaveState.BOSS:
			_process_boss(delta)
		WaveState.VICTORY:
			_process_victory(delta)
		WaveState.NEXT_WAVE:
			_advance_wave()


func _process_spawning(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_spawner.stop()
		_state = WaveState.CLEARING
		_state_timer = clear_timeout


func _process_clearing(delta: float) -> void:
	_state_timer -= delta
	var enemy_count := get_tree().get_nodes_in_group("enemies").size()
	if enemy_count == 0 or _state_timer <= 0.0:
		# Force clear any remaining
		if enemy_count > 0:
			_spawner.clear_all_enemies()
		_spawn_boss()


func _spawn_boss() -> void:
	var wave_def: Dictionary = waves[_current_wave]
	var boss_scene: PackedScene = wave_def.get("boss_scene")
	if not boss_scene:
		# No boss for this wave, skip to victory
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)
		return

	_state = WaveState.BOSS

	_boss = boss_scene.instantiate()
	get_tree().current_scene.add_child(_boss)

	# Spawn boss at a distance from the player
	var spawn_offset := Vector3(10.0, 0.0, 10.0)
	if _player and is_instance_valid(_player):
		_boss.global_position = _player.global_position + spawn_offset
	_boss.global_position.y = 0.0

	# Clamp to level bounds
	if _level_bounds.size.length() > 0.0:
		_boss.global_position.x = clampf(
			_boss.global_position.x, _level_bounds.position.x + 2.0, _level_bounds.end.x - 2.0
		)
		_boss.global_position.z = clampf(
			_boss.global_position.z, _level_bounds.position.z + 2.0, _level_bounds.end.z - 2.0
		)

	_boss.enemy_died.connect(_on_boss_died)
	boss_spawned.emit(_boss)


func _on_boss_died(_enemy: CharacterBody3D) -> void:
	_boss = null
	boss_defeated.emit()
	_state = WaveState.VICTORY
	_state_timer = victory_pause
	wave_completed.emit(_current_wave + 1)


func _process_boss(_delta: float) -> void:
	# Just wait for boss_died signal
	if _boss and not is_instance_valid(_boss):
		_boss = null
		boss_defeated.emit()
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)


func _process_victory(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state = WaveState.NEXT_WAVE


func _advance_wave() -> void:
	start_wave(_current_wave + 1)
