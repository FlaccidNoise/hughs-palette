extends Node

## Drives the wave → boss → run-complete loop from data/waves.json.
## WaveManager owns the spawn clock: each wave has a total enemy budget spread
## across its duration via squad spawns. Per-wave HP/damage scaling multipliers
## are pushed to the spawner (docs/combat-math.md wave scaling formulas).
## Add as a child of the main scene. Call configure() after the arena is ready.
## Design ref: docs/combat-math.md (run/wave math), docs/enemy-design.md

signal wave_started(wave_num: int)
signal boss_spawned(boss: Node)
signal boss_defeated
signal wave_completed(wave_num: int)
signal all_waves_completed

enum WaveState { IDLE, SPAWNING, CLEARING, BOSS, VICTORY, NEXT_WAVE }

const WAVES_PATH := "res://data/waves.json"
## Average squad size used to plan the spawn cadence (SQUADS average ≈ 3.2).
const AVG_SQUAD_SIZE := 3.0
## Front-load factor: budget finishes before the wave timer does.
const SPAWN_PACE_FACTOR := 0.85

const BOSS_SCENES: Dictionary = {
	"megablob": preload("res://scenes/enemies/megablob.tscn"),
}

var clear_timeout: float = 5.0
var victory_pause: float = 3.0

var _config: Dictionary = {}
var _waves: Array = []
var _state: WaveState = WaveState.IDLE
var _state_timer: float = 0.0
var _current_wave: int = 0
var _spawner: Node3D
var _player: Node3D
var _boss: Node = null
var _level_bounds: AABB

var _squad_timer: float = 0.0
var _squad_interval: float = 0.0
var _budget_remaining: int = 0


func _ready() -> void:
	_load_config()
	# Wave-end auto-vacuum (docs/thanks-system.md): all live Thanks orbs fly
	# to the player when a wave ends, whatever the reason (cleared, boss down).
	wave_completed.connect(func(_wave_num: int) -> void: ThanksOrbPool.vacuum_all())


func _load_config() -> void:
	var f := FileAccess.open(WAVES_PATH, FileAccess.READ)
	if not f:
		push_error("WaveManager: cannot open %s — fix the file path or restore the file" % WAVES_PATH)
		return
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK:
		push_error("WaveManager: bad JSON in %s line %d: %s" % [WAVES_PATH, json.get_error_line(), json.get_error_message()])
		return
	_config = json.data
	_waves = _config.get("waves", [])
	clear_timeout = _config.get("clear_timeout", 5.0)
	victory_pause = _config.get("victory_pause", 3.0)


func configure(spawner: Node3D, player: Node3D, bounds: AABB, start_index: int = 0) -> void:
	_spawner = spawner
	_player = player
	_level_bounds = bounds
	start_wave(start_index)


## Begins the wave at wave_index. Emits all_waves_completed if out of range.
func start_wave(wave_index: int) -> void:
	if wave_index >= _waves.size():
		all_waves_completed.emit()
		return

	_current_wave = wave_index
	var wave_def: Dictionary = _waves[_current_wave]

	var cap: int = int(_config.get("concurrent_cap", 25))
	_spawner.configure(8.0, 12.0, cap, _level_bounds)
	_spawner.set_wave_scaling(
		pow(_config.get("hp_scale_per_wave", 1.12), _current_wave),
		pow(_config.get("damage_scale_per_wave", 1.05), _current_wave)
	)
	_spawner.stop()  # WaveManager owns the spawn clock.

	_budget_remaining = int(wave_def.get("enemy_count", 0))
	var duration: float = wave_def.get("duration", 60.0)
	var planned_squads: float = maxf(_budget_remaining / AVG_SQUAD_SIZE, 1.0)
	_squad_interval = duration * SPAWN_PACE_FACTOR / planned_squads
	_squad_timer = 0.0  # First squad on the next frame.

	_state = WaveState.SPAWNING
	_state_timer = duration
	wave_started.emit(_current_wave + 1)


func get_current_wave() -> int:
	return _current_wave + 1


func get_wave_count() -> int:
	return _waves.size()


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

	if _budget_remaining > 0:
		_squad_timer -= delta
		if _squad_timer <= 0.0:
			_spawn_next_squad()

	# Wave ends when the timer runs out OR the budget is spent and cleared.
	var budget_done := _budget_remaining <= 0 and get_tree().get_nodes_in_group("enemies").is_empty()
	if _state_timer <= 0.0 or budget_done:
		_state = WaveState.CLEARING
		_state_timer = clear_timeout


func _spawn_next_squad() -> void:
	var wave_def: Dictionary = _waves[_current_wave]
	var pool: Array = wave_def.get("squad_pool", [])
	if pool.is_empty():
		_budget_remaining = 0
		return

	var squad_name: String = pool[randi() % pool.size()]
	var spawned: int = _spawner.spawn_squad(squad_name)
	_budget_remaining -= spawned
	_squad_timer = _squad_interval


func _process_clearing(delta: float) -> void:
	_state_timer -= delta
	var enemy_count: int = get_tree().get_nodes_in_group("enemies").size()
	if enemy_count == 0 or _state_timer <= 0.0:
		if enemy_count > 0:
			_spawner.clear_all_enemies()
		_spawn_boss()


func _spawn_boss() -> void:
	var wave_def: Dictionary = _waves[_current_wave]
	var boss_key: String = wave_def.get("boss", "")
	if boss_key.is_empty():
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)
		return

	if not BOSS_SCENES.has(boss_key):
		push_error("WaveManager: unknown boss '%s' in %s — add it to BOSS_SCENES" % [boss_key, WAVES_PATH])
		_state = WaveState.VICTORY
		_state_timer = victory_pause
		wave_completed.emit(_current_wave + 1)
		return

	_state = WaveState.BOSS

	_boss = BOSS_SCENES[boss_key].instantiate()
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

	_boss.enemy_restored.connect(_on_boss_restored)
	boss_spawned.emit(_boss)


func _on_boss_restored(_enemy: CharacterBody3D) -> void:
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
