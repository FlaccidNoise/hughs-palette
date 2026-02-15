extends Node3D

@export var enemy_scene: PackedScene
@export var ranged_enemy_scene: PackedScene
@export var initial_spawn_interval: float = 3.0
@export var min_spawn_interval: float = 0.5
@export var spawn_acceleration: float = 0.95
@export var min_spawn_distance: float = 12.0
@export var max_spawn_distance: float = 20.0
@export var max_enemies: int = 30
@export var ranged_spawn_chance: float = 0.35  # 35% chance for ranged

var _spawn_timer: float = 0.0
var _current_interval: float
var _player: Node3D
var _active_enemies: int = 0


func _ready() -> void:
	_current_interval = initial_spawn_interval
	_spawn_timer = 5.0
	await get_tree().process_frame
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_player = players[0]


func _process(delta: float) -> void:
	if not _player or not is_instance_valid(_player):
		return
	if "is_dead" in _player and _player.is_dead:
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and _active_enemies < max_enemies:
		_spawn_enemy()
		_current_interval = max(_current_interval * spawn_acceleration, min_spawn_interval)
		_spawn_timer = _current_interval


func _spawn_enemy() -> void:
	var scene: PackedScene
	if ranged_enemy_scene and randf() < ranged_spawn_chance:
		scene = ranged_enemy_scene
	else:
		scene = enemy_scene

	if not scene:
		return

	var enemy := scene.instantiate() as CharacterBody3D
	get_tree().current_scene.add_child(enemy)

	var angle := randf() * TAU
	var dist := randf_range(min_spawn_distance, max_spawn_distance)
	var spawn_pos := _player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	spawn_pos.y = 0.0
	enemy.global_position = spawn_pos

	_active_enemies += 1
	enemy.enemy_died.connect(_on_enemy_died)


func _on_enemy_died(_enemy: CharacterBody3D) -> void:
	_active_enemies -= 1
