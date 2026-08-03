extends Node

## Drives the wave → boss → wave game loop.
## In squad mode (when a wave has a squad_pool), WaveManager owns the spawn
## clock and calls spawner.spawn_squad() directly. The spawner's internal
## _process loop is stopped for the duration to prevent double-spawning.
## Legacy waves without squad_pool fall back to the spawner auto-loop.
## Add as a child of the main scene. Call configure() after level is loaded.
## Design ref: docs/enemy-design.md

signal wave_started(wave_num: int)
signal boss_spawned(boss: Node)
signal boss_defeated
signal wave_completed(wave_num: int)
signal all_waves_completed

enum WaveState { IDLE, SPAWNING, CLEARING, BOSS, VICTORY, NEXT_WAVE }

@export var clear_timeout: float = 5.0
@export var victory_pause: float = 3.0

var _state: WaveState = WaveState.IDLE
var _state_timer: float = 0.0
var _current_wave: int = 0
var _spawner: Node3D
var _player: Node3D
var _boss: Node = null
var _level_bounds: AABB

# Squad spawn clock — only active when current wave has a squad_pool.
var _squad_timer: float = 0.0
var _squad_current_interval: float = 0.0
var _squad_mode: bool = false

## Wave definitions.
## squad_pool: names drawn from EnemySpawner.SQUADS. When present, WaveManager
##   drives spawning via spawn_squad(). When absent, spawner auto-loop runs.
## spawn_interval / min_interval / spawn_acceleration: control squad spawn pacing.
var waves: Array = [
	{
		"duration": 100.0,
		"max_enemies": 15,
		"spawn_interval": 4.0,
		"min_interval": 2.0,
		"spawn_acceleration": 0.95,
		"squad_pool": ["rush", "mixed"],
		"boss_scene": null,
	},
	{
		"duration": 120.0,
		"max_enemies": 20,
		"spawn_interval": 3.0,
		"min_interval": 1.5,
		"spawn_acceleration": 0.93,
		"squad_pool": ["flankers", "skirmish", "mixed"],
		"boss_scene": null,
	},
	{
		"duration": 100.0,
		"max_enemies": 25,
		"spawn_interval": 2.5,
		"min_interval": 1.0,
		"spawn_acceleration": 0.90,
		"squad_pool": ["horde", "ambush", "flankers"],
		"boss_scene": preload("res://scenes/enemies/megablob.tscn"),
	},
]


func _ready() -> void:
	# Wave-end auto-vacuum (docs/thanks-system.md): all live Thanks orbs fly
	# to the player when a wave ends, whatever the reason (cleared, boss down).
	wave_completed.connect(ThanksOrbPool.vacuum_all)


func configure(spawner: Node3D, player: Node3D, bounds: AABB) -> void:
	_spawner = spawner
	_player = player
	_level_bounds = bounds
	start_wave(0)


## Begins the wave at wave_index. Emits all_waves_completed if out of range.
func start_wave(wave_index: int) -> void:
	if wave_index >= waves.size():
		all_waves_completed.emit()
		return

	_current_wave = wave_index
	var wave_def: Dictionary = waves[_current_wave]
	var pool: Array = wave_def.get("squad_pool", [])
	_squad_mode = pool.size() > 0

	_spawner.configure(8.0, 12.0, wave_def["max_enemies"], _level_bounds)

	if _squad_mode:
		# WaveManager owns the spawn clock; keep spawner loop stopped.
		_spawner.stop()
		_squad_current_interval = wave_def["spawn_interval"]
		_squad_timer = 0.0  # Trigger first squad on the next frame.
	else:
		# Legacy: hand off timing to spawner's _process loop.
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

	if _squad_mode:
		_squad_timer -= delta
		if _squad_timer <= 0.0:
			_spawn_next_squad()

	if _state_timer <= 0.0:
		_spawner.stop()
		_state = WaveState.CLEARING
		_state_timer = clear_timeout


func _spawn_next_squad() -> void:
	var wave_def: Dictionary = waves[_current_wave]
	var pool: Array = wave_def.get("squad_pool", [])
	if pool.is_empty():
		return

	var squad_name: String = pool[randi() % pool.size()]
	_spawner.spawn_squad(squad_name)

	_squad_current_interval = maxf(
		_squad_current_interval * wave_def.get("spawn_acceleration", 0.95),
		wave_def.get("min_interval", 1.0)
	)
	_squad_timer = _squad_current_interval


func _process_clearing(delta: float) -> void:
	_state_timer -= delta
	var enemy_count: int = get_tree().get_nodes_in_group("enemies").size()
	if enemy_count == 0 or _state_timer <= 0.0:
		if enemy_count > 0:
			_spawner.clear_all_enemies()
		_spawn_boss()


func _spawn_boss() -> void:
	var wave_def: Dictionary = waves[_current_wave]
	var boss_scene: PackedScene = wave_def.get("boss_scene")
	if not boss_scene:
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)
		return

	_state = WaveState.BOSS

	_boss = boss_scene.instantiate()
	get_tree().current_scene.add_child(_boss)

	var spawn_offset := Vector3(10.0, 0.0, 10.0)
	if _player and is_instance_valid(_player):
		_boss.global_position = _player.global_position + spawn_offset
	_boss.global_position.y = 0.0

	if _level_bounds.size.length() > 0.0:
		_boss.global_position.x = clampf(
			_boss.global_position.x, _level_bounds.position.x + 2.0, _level_bounds.end.x - 2.0
		)
		_boss.global_position.z = clampf(
			_boss.global_position.z, _level_bounds.position.z + 2.0, _level_bounds.end.z - 2.0
		)

	_boss.enemy_restored.connect(_on_boss_died)
	boss_spawned.emit(_boss)


func _on_boss_died(_enemy: CharacterBody3D) -> void:
	_boss = null
	boss_defeated.emit()
	_state = WaveState.VICTORY
	_state_timer = victory_pause
	wave_completed.emit(_current_wave + 1)


func _process_boss(_delta: float) -> void:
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
